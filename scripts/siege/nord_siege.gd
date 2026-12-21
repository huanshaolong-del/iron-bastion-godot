extends Node3D

## Thin Modular Top-Level Coordinator for NordSiege (Parallel Skyrim-Grade Castle-Wall Siege).
## Reuses frozen WorldBuilder / PBRMaterials / AudioManager / VFXManager + full Nord52 stack.
## Zero modifications to frozen main_siege.gd or IronBastion3D.pck!

const FLAME_SHADER := preload("res://assets/nord52/fire_flame.gdshader")

var pbr: PBRMaterials
var world: WorldBuilder
var world_nav: WorldNavigation
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire

var player: SiegePlayer
var arrows: SiegeArrows
var director: SiegeDirector
var loot: SiegeLoot

var sim_time: float = 0.0
var paused: bool = false
var hud_tips_visible: bool = true
var freecam_active: bool = false
var freecam: Camera3D
var _fc_yaw: float = 0.0
var _fc_pitch: float = -0.22
var cinema_hud_hidden: bool = false
var last_target_unit: SiegeUnit
var last_target_timer: float = 0.0
var wall_flames: Array[ShaderMaterial] = []
var keep_flames: Array[ShaderMaterial] = []
var keep_torch_light: OmniLight3D

# Minimal Skyrim HUD & Esc Pause Menu Controls
var ui_layer: CanvasLayer
var overhead_ctl: Control
var reticle_ctl: Control
var damage_vignette: ColorRect
var top_banner_lbl: Label
var target_panel: PanelContainer
var target_hp_fill: ColorRect
var target_lbl: Label
var toast_lbl: Label
var downed_panel: PanelContainer
var downed_lbl: Label
var downed_bar_bg: ColorRect
var downed_bar_fill: ColorRect
var hp_fill: ColorRect
var stam_fill: ColorRect
var shield_fill: ColorRect
var vitals_lbl: Label
var tips_lbl: Label
var interact_panel: PanelContainer
var interact_lbl: Label
var kill_feed_lbls: Array[Label] = []
var _dmg_pops: Array[Dictionary] = []
var _los_cache: Dictionary = {} # instance_id -> bool (staggered 10Hz Layer-1 LOS cull so bars never bleed through stone walls!)
var _los_tick: int = 0
var _hud_text_cd: float = 0.0
var pause_overlay: ColorRect
var summary_overlay: ColorRect
var summary_title_lbl: Label
var summary_body_lbl: Label
var _summary_shown: bool = false

func _ready() -> void:
	randomize()
	GameSettings.ensure_initialized()

	pbr = PBRMaterials.new()
	world = WorldBuilder.new()
	world.build_world(self, pbr)
	GameSettings.apply_graphics(world)

	world_nav = WorldNavigation.new()
	world_nav.name = "WorldNavigation"
	add_child(world_nav)
	world_nav.setup_and_bake()

	_build_inner_stairs()
	_build_inner_keep_flag()
	_upgrade_wall_braziers()

	audio = AudioManager.new()
	add_child(audio)
	vfx = VFXManager.new()
	add_child(vfx)
	fire_fx = NordFire.new()
	add_child(fire_fx)

	arrows = SiegeArrows.new()
	arrows.name = "SiegeArrows"
	add_child(arrows)
	arrows.setup(world, pbr, audio, vfx, fire_fx)

	loot = SiegeLoot.new()
	loot.name = "SiegeLoot"
	add_child(loot)
	loot.setup(pbr, fire_fx)

	player = SiegePlayer.new()
	player.name = "SiegePlayer"
	add_child(player)
	player.setup(world, pbr, audio, vfx, fire_fx)
	player.on_fire_arrow = _on_player_fire_arrow
	player.on_melee_strike = _on_player_melee_strike
	player.on_parry = _on_player_parry
	player.on_empty_quiver = _on_empty_quiver
	player.on_downed = _on_player_downed
	player.on_revived = _on_player_revived

	director = SiegeDirector.new()
	director.name = "SiegeDirector"
	add_child(director)
	director.setup(world, pbr, audio, vfx, fire_fx, arrows, player, world_nav)
	director.on_ram_impact = _on_ram_impact
	director.on_unit_died = _on_unit_died_drop

	_build_skyrim_hud()
	_build_pause_menu()
	_build_summary_modal()

	freecam = Camera3D.new()
	freecam.name = "SpectatorFreeCam"
	freecam.fov = 58.0
	freecam.near = 0.12
	freecam.far = 340.0
	freecam.current = false
	add_child(freecam)

	director.start_battle()

func _build_inner_stairs() -> void:
	# Two weathered-oak inner defense staircases (visual timber meshes; Jolt ramp colliders live in WorldBuilder!).
	var stairs_root := Node3D.new()
	stairs_root.name = "InnerCourtyardStairs"
	add_child(stairs_root)
	var oak_m: Material = pbr.mats["Mat_OakPlank"]
	var iron_m: Material = pbr.mats["Mat_DarkIron"]

	for st in WorldBuilder.INNER_STAIRS:
		var sx: float = float(st["x"])
		var sw: float = float(st["width"])
		var tz: float = float(st["top_z"])
		var bz: float = float(st["bot_z"])
		var ty: float = float(st["top_y"])
		var dz := tz - bz
		var length := sqrt(dz * dz + ty * ty)
		var tilt := atan2(ty, dz)

		# Twin heavy oak stringer beams
		for side in [-1.0, 1.0]:
			var beam := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.18, 0.34, length)
			beam.mesh = bm
			beam.material_override = oak_m
			beam.position = Vector3(sx + side * (sw * 0.46), ty * 0.5 - 0.14, (tz + bz) * 0.5)
			beam.rotation = Vector3(-tilt, 0.0, 0.0)
			stairs_root.add_child(beam)

		# 18 solid horizontal oak stair treads + iron handrail posts
		var steps := 18
		var tread_m := BoxMesh.new()
		tread_m.size = Vector3(sw, 0.12, 0.62)
		for k in range(steps):
			var u := (float(k) + 0.5) / float(steps)
			var tr := MeshInstance3D.new()
			tr.mesh = tread_m
			tr.material_override = oak_m
			tr.position = Vector3(sx, ty * u - 0.06, lerpf(bz, tz, u))
			stairs_root.add_child(tr)

		for pk in [0.25, 0.55, 0.85]:
			var py: float = ty * float(pk)
			var pz: float = lerpf(bz, tz, float(pk))
			for side in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.16, py, 0.16)
				post.mesh = pm
				post.material_override = iron_m if pk > 0.7 else oak_m
				post.position = Vector3(sx + side * (sw * 0.46), py * 0.5, pz)
				stairs_root.add_child(post)

func _build_inner_keep_flag() -> void:
	# Royal Defender Keep Banner in the center of the inner courtyard (defended once gate is breached!)
	var flag_root := Node3D.new()
	flag_root.name = "InnerKeepFlag"
	flag_root.position = Vector3(0.0, 0.0, -11.5)
	add_child(flag_root)

	var pole := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.055
	pc.bottom_radius = 0.085
	pc.height = 5.6
	pole.mesh = pc
	pole.position = Vector3(0.0, 2.8, 0.0)
	pole.material_override = pbr.mats["Mat_OakPlank"]
	flag_root.add_child(pole)

	var cross := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(1.65, 0.07, 0.07)
	cross.mesh = cb
	cross.position = Vector3(0.0, 5.15, 0.0)
	cross.material_override = pbr.mats["Mat_BrassTrim"]
	flag_root.add_child(cross)

	var cloth := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.orientation = PlaneMesh.FACE_Z
	pl.size = Vector2(1.45, 3.2)
	pl.subdivide_width = 6
	pl.subdivide_depth = 12
	cloth.mesh = pl
	cloth.position = Vector3(0.0, 3.50, 0.08)
	cloth.material_override = pbr.banner_blue_mat
	flag_root.add_child(cloth)

	# Flanking Carved Stone Pedestal Fire Braziers & Shared Warm Firelight framing the Royal Keep Last Stand!
	var ember_m: Material = pbr.mats["Mat_EmberCoal"]
	var braz_ps := load("res://assets/models/props/stone_brazier_hero.glb") as PackedScene
	var qm := QuadMesh.new()
	qm.size = Vector2(0.88, 1.24)
	for side in [-1.0, 1.0]:
		var bz := Node3D.new()
		bz.position = Vector3(side * 3.05, 0.0, 0.85)
		flag_root.add_child(bz)
		if braz_ps:
			var sb := braz_ps.instantiate() as Node3D
			bz.add_child(sb)
			pbr.apply_to_tree(sb, true)
		var coals := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.28
		cm.bottom_radius = 0.24
		cm.height = 0.06
		cm.radial_segments = 10
		coals.mesh = cm
		coals.position = Vector3(0.0, 0.95, 0.0)
		coals.material_override = ember_m
		bz.add_child(coals)
		var fsm := ShaderMaterial.new()
		fsm.shader = FLAME_SHADER
		fsm.set_shader_parameter("offset", 1.7 if side > 0.0 else 4.3)
		fsm.set_shader_parameter("intensity", 1.02)
		keep_flames.append(fsm)
		var fl := MeshInstance3D.new()
		fl.mesh = qm
		fl.material_override = fsm
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.position = Vector3(0.0, 1.62, 0.0)
		bz.add_child(fl)
		# Garrison weapon rack tucked neatly beside the inner keep flank masonry
		var wr_ps := load("res://assets/models/props/weapon_rack_hero.glb") as PackedScene
		if wr_ps:
			var wr := wr_ps.instantiate() as Node3D
			wr.position = Vector3(side * 6.8, 0.0, -3.6)
			wr.rotation.y = side * -0.45
			flag_root.add_child(wr)
			pbr.apply_to_tree(wr, true)

	keep_torch_light = OmniLight3D.new()
	keep_torch_light.light_color = Color(1.0, 0.56, 0.20)
	keep_torch_light.light_energy = 3.2
	keep_torch_light.omni_range = 13.5
	keep_torch_light.shadow_enabled = false
	keep_torch_light.position = Vector3(0.0, 2.35, 0.9)
	flag_root.add_child(keep_torch_light)

func _upgrade_wall_braziers() -> void:
	# Hide WorldBuilder's 6 legacy 6-sided cone flames & replace with clean teardrop fire_flame.gdshader!
	for fm in world.flame_meshes:
		var m := fm["mesh"] as MeshInstance3D
		if is_instance_valid(m):
			m.visible = false
	var fx := find_child("CastleFX", true, false) as Node3D
	if not fx:
		return
	var spots := [
		[Vector3(-7.2, WorldBuilder.WALL_HEIGHT + 1.42, -0.35), false],
		[Vector3(7.2,  WorldBuilder.WALL_HEIGHT + 1.42, -0.35), false],
		[Vector3(-20.0, WorldBuilder.WALL_HEIGHT + 1.42, -0.35), false],
		[Vector3(20.0,  WorldBuilder.WALL_HEIGHT + 1.42, -0.35), false],
		[Vector3(-29.2, WorldBuilder.TOWER_DECK_Y + 1.42, 0.8), false],
		[Vector3(29.2,  WorldBuilder.TOWER_DECK_Y + 1.42, 0.8), false],
		[Vector3(-16.5, 0.88, 31.0), true],
		[Vector3(15.5,  0.88, 31.5), true],
		[Vector3(0.0,   0.98, 39.0), true],
	]
	if world and world.dual_front_active:
		for rx in [-16.5, -6.5, 6.5, 16.5]:
			spots.append([Vector3(rx, WorldBuilder.WALL_HEIGHT + 1.42, -29.90), false])
	var qm := QuadMesh.new()
	qm.size = Vector2(0.88, 1.24)
	var camp_qm := QuadMesh.new()
	camp_qm.size = Vector2(1.45, 1.95)
	for i in range(spots.size()):
		var is_camp: bool = bool(spots[i][1])
		var sm := ShaderMaterial.new()
		sm.shader = FLAME_SHADER
		sm.set_shader_parameter("offset", float(i) * 1.93)
		sm.set_shader_parameter("intensity", 1.08 if is_camp else 0.96)
		wall_flames.append(sm)
		var mi := MeshInstance3D.new()
		mi.mesh = camp_qm if is_camp else qm
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = spots[i][0]
		fx.add_child(mi)

func _on_ram_impact() -> void:
	if player:
		player._cam_shake = maxf(player._cam_shake, 0.015)

func _on_empty_quiver() -> void:
	if director:
		director.announce(GameSettings.t(
			"🏹 箭袋已空！前往城墙橡木箭桶按 [E] 补满箭袋，或按 X 拔剑！",
			"Quiver empty! Refill at an Oak Arrow Barrel [E] or press [X] to draw sword!"
		), 2.8)

func _on_player_downed() -> void:
	# If ALL wall defenders are already dead in Phase 1, immediately transition to Phase 2 Inner Courtyard Last Stand!
	if director and director.siege_phase == "wall" and director.count_alive("defender") == 0:
		director.start_inner_courtyard_stand()
		return
	# Dedicated downed_panel displays clean countdown & rescue status; avoid duplicating long toast banner!
	if audio:
		audio.play_commander("evt_downed", 3500, true)
	if director:
		director.status_toast_t = 0.0

func _on_player_revived(src_label: String) -> void:
	if director:
		director.announce(GameSettings.t(
			"✨ 已被【%s】救起！重整战姿，继续死守铁壁！",
			"Revived by %s! Back on your feet — hold the Bastion!"
		) % src_label, 3.6)

func _spawn_dmg_pop(world_pos: Vector3, text: String, col: Color) -> void:
	_dmg_pops.append({
		"pos": world_pos + Vector3(randf_range(-0.18, 0.18), 0.12, randf_range(-0.18, 0.18)),
		"text": text,
		"color": col,
		"age": 0.0,
		"max_age": 0.82,
	})
	if _dmg_pops.size() > 20:
		_dmg_pops.pop_front()

func _on_unit_died_drop(u: SiegeUnit) -> void:
	if loot and u and u.team == "attacker":
		loot.spawn_drop_from_unit(u)

func set_paused(p: bool) -> void:
	paused = p
	if pause_overlay:
		pause_overlay.visible = p
	if p:
		if player:
			player.release_all_held_inputs()
			player.mouse_captured = false
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		if DisplayServer.get_name() != "headless":
			if director and director.battle_result == "":
				player.mouse_captured = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if player:
			player.release_all_held_inputs()

func toggle_freecam(force_state := -1) -> void:
	if freecam == null or player == null:
		return
	var next_on := (not freecam_active) if force_state < 0 else (force_state > 0)
	if next_on == freecam_active:
		return
	freecam_active = next_on
	if freecam_active:
		player.release_all_held_inputs()
		var base_cam := player.cam if player.cam != null else get_viewport().get_camera_3d()
		var start_pos := (base_cam.global_position if base_cam != null else player.global_position) + Vector3(0.0, 2.2, 0.0)
		var min_fc_z := -74.0 if (world and world.dual_front_active) else -26.0
		freecam.global_position = Vector3(clampf(start_pos.x, -44.0, 44.0), clampf(start_pos.y, 1.8, 42.0), clampf(start_pos.z, min_fc_z, 48.0))
		_fc_yaw = player.yaw
		_fc_pitch = clampf(player.pitch - 0.14, -1.35, 1.15)
		freecam.rotation = Vector3(_fc_pitch, _fc_yaw, 0.0)
		freecam.fov = 58.0
		freecam.current = true
		if player.fp_rig:
			player.fp_rig.visible = false
		if player.soldier:
			player.soldier.visible = true
		if director:
			director.announce(GameSettings.t(
				"🎥 上帝自由观战视角 — WASD 飞行 · Space上升/Ctrl下降 · Shift加速 · 滚轮变焦 · F万箭齐发 · F1隐UI · 再按 C 返回",
				"FREE-CAM SPECTATOR — WASD Fly · Space/Ctrl Elev · Shift Turbo · Wheel Zoom · F Volley · F1 Clean Cinema · Press C to return"
			), 4.8)
	else:
		freecam.current = false
		if player.cam:
			player.cam.current = true
		player.set_cam_mode(player.cam_mode)
		if director:
			director.announce(GameSettings.t("⚔ 已返回指挥官视角", "Returned to Commander View"), 2.0)

func toggle_cinema_hud(force_hidden := -1) -> void:
	cinema_hud_hidden = (not cinema_hud_hidden) if force_hidden < 0 else (force_hidden > 0)
	_apply_cinema_hud_visibility()

func _apply_cinema_hud_visibility() -> void:
	if not ui_layer or not is_instance_valid(ui_layer):
		return
	for ch in ui_layer.get_children():
		if ch == pause_overlay or ch == summary_overlay:
			continue
		if ch is CanvasItem:
			(ch as CanvasItem).visible = not cinema_hud_hidden
	if not cinema_hud_hidden:
		_hud_text_cd = 0.0
		_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("siege_pause"):
			set_paused(not paused)
			return
		if paused:
			return
		if event.is_action_pressed("siege_hide_hud"):
			toggle_cinema_hud()
			return
		if event.is_action_pressed("siege_freecam"):
			toggle_freecam()
			return
		if event.is_action_pressed("siege_jump") and director and director.wall_spectate and not freecam_active:
			director.start_inner_courtyard_stand()
			return
		if event.is_action_pressed("siege_volley"):
			if freecam_active or not player.downed:
				director.trigger_all_wall_volley()
		elif event.is_action_pressed("siege_oil"):
			if freecam_active or not player.downed:
				director.trigger_boiling_oil()
		elif event.is_action_pressed("siege_interact"):
			if loot and not player.downed and not freecam_active:
				loot.try_interact(player, director)
		elif event.is_action_pressed("siege_cmd_hold"):
			director.set_garrison_order("hold")
		elif event.is_action_pressed("siege_cmd_follow"):
			director.set_garrison_order("follow")
		elif event.is_action_pressed("siege_cmd_courtyard"):
			director.set_garrison_order("courtyard")
		elif event.is_action_pressed("siege_restart"):
			_restart_battle()
		elif event.is_action_pressed("siege_clear_straggler"):
			if director:
				if not director.force_clear_stragglers(false):
					director.announce(GameSettings.t("ℹ 仅在最后剩余 1–3 名残敌时可用 [K] 强制肃清", "[K] straggler-clear is available when 1–3 final enemies remain"), 2.2)
		elif event.is_action_pressed("siege_tips"):
			hud_tips_visible = not hud_tips_visible
			if tips_lbl:
				tips_lbl.visible = hud_tips_visible
	if not paused and (director == null or director.battle_result == ""):
		if freecam_active:
			if event is InputEventMouseMotion and player and player.mouse_captured:
				var sens := 0.0024 * GameSettings.mouse_sensitivity
				_fc_yaw -= event.relative.x * sens
				_fc_pitch = clampf(_fc_pitch - event.relative.y * sens, -1.42, 1.25)
			elif event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					freecam.fov = clampf(freecam.fov - 4.0, 32.0, 78.0)
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					freecam.fov = clampf(freecam.fov + 4.0, 32.0, 78.0)
				elif event.button_index == MOUSE_BUTTON_LEFT and player and not player.mouse_captured and DisplayServer.get_name() != "headless":
					player.mouse_captured = true
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			player.handle_input(event)

func _on_player_fire_arrow(orig: Vector3, vel: Vector3, dmg: float, is_fire: bool) -> void:
	arrows.spawn_arrow(orig, vel, dmg, "defender", is_fire, true)

func _on_player_melee_strike(is_heavy: bool, is_bash: bool) -> void:
	var p_pos := player.get_chest_pos()
	var eye_pos := player.cam.global_position if player.cam != null else (p_pos + Vector3(0.0, 0.42, 0.0))
	var aim_fwd := player.get_aim_forward()
	var fwd_xz := Vector3(aim_fwd.x, 0.0, aim_fwd.z).normalized()
	var reach := 2.45 if is_bash else (2.95 if is_heavy else 2.75)
	var dmg := 20.0 if is_bash else (player.sword_dmg_heavy if is_heavy else player.sword_dmg_light)

	# True 3D Crosshair-Priority + Pitch-Aware Cleave Targeting (never phantom-hits enemies when looking up at the sky or 60 deg away!)
	var best: SiegeUnit = null
	var best_score := 999.0
	var best_hit_pt := Vector3.ZERO
	for u in director.units:
		if u.dead or u.team != "attacker":
			continue
		var u_chest := u.get_chest_pos()
		var delta := u_chest - p_pos
		if absf(delta.y) > 2.2:
			continue
		var flat := Vector3(delta.x, 0.0, delta.z)
		var d := flat.length()
		if d > reach:
			continue
		var dot_xz := fwd_xz.dot(flat.normalized()) if d > 0.05 else 1.0
		if dot_xz < 0.52:
			continue
		# Exact 3D closest point from eye crosshair ray onto enemy vertical capsule [feet+0.25 .. feet+1.82]
		var t_ray := clampf((u_chest - eye_pos).dot(aim_fwd), 0.25, reach + 0.4)
		var ray_pt := eye_pos + aim_fwd * t_ray
		var cap_y := clampf(ray_pt.y, u.global_position.y + 0.25, u.global_position.y + 1.82)
		var cap_pt := Vector3(u.global_position.x, cap_y, u.global_position.z)
		var ray_err := ray_pt.distance_to(cap_pt)
		var to_cap_3d := (cap_pt - eye_pos).normalized()
		var dot_3d := aim_fwd.dot(to_cap_3d)
		# Accept either direct crosshair hit (ray_err <= 0.56m) OR clean 3D blade sweep cone (dot_3d >= 0.72, ~+-44 deg in 3D)
		if ray_err > 0.56 and dot_3d < 0.72:
			continue
		var score := ray_err * 2.2 + d * 0.45 - dot_3d * 0.9
		if score < best_score:
			best_score = score
			best = u
			best_hit_pt = cap_pt - to_cap_3d * 0.26

	if best == null:
		return

	var hit_dir := (best.get_chest_pos() - p_pos).normalized()
	var res := best.apply_melee_hit(dmg, hit_dir, is_heavy, is_bash)
	var hit_pt := best_hit_pt if best_hit_pt.length_squared() > 0.001 else (best.get_chest_pos() - hit_dir * 0.25)
	last_target_unit = best
	last_target_timer = 4.5

	if bool(res["blocked"]):
		if bool(res["broken"]):
			vfx.spawn_guard_break_flash(hit_pt)
			vfx.spawn_wood_splinters(hit_pt, hit_dir, 9, true)
			if audio.has_method("play_melee_clash"):
				audio.play_melee_clash(hit_pt, true, false, false)
			else:
				audio.play_2d("sword_clash", -0.8, 0.80)
			_spawn_dmg_pop(hit_pt + Vector3(0.0, 0.45, 0.0), GameSettings.t("破防 -%d", "BREAK -%d") % int(roundf(float(res["dmg"]))), Color(1.0, 0.84, 0.30))
			director.announce(GameSettings.t("💥 重劈震开敌盾！趁敌硬直立刻追斩！", "GUARD BROKEN! Enemy staggered — strike now!"), 2.0)
		else:
			vfx.spawn_sparks(hit_pt, 8)
			vfx.spawn_wood_splinters(hit_pt, hit_dir, 4, false)
			if audio.has_method("play_melee_clash"):
				audio.play_melee_clash(hit_pt, true, false, false)
			else:
				audio.play_2d("sword_clash", -1.4, randf_range(0.95, 1.08))
			_spawn_dmg_pop(hit_pt + Vector3(0.0, 0.42, 0.0), GameSettings.t("格挡 -%d", "BLOCK -%d") % int(roundf(float(res["dmg"]))), Color(0.76, 0.86, 1.0))
	else:
		vfx.spawn_blood(hit_pt, hit_dir * 5.0, is_heavy)
		if is_bash:
			vfx.spawn_guard_break_flash(hit_pt)
			if audio.has_method("play_melee_clash"):
				audio.play_melee_clash(hit_pt, true, false, true)
			else:
				audio.play_2d("shield_thunk", -1.0, 0.78)
			_spawn_dmg_pop(hit_pt + Vector3(0.0, 0.45, 0.0), GameSettings.t("盾击 -%d", "BASH -%d") % int(roundf(float(res["dmg"]))), Color(1.0, 0.88, 0.36))
			director.announce(GameSettings.t("🛡 盾击破防！敌人进入失衡硬直！", "SHIELD BASH! Enemy staggered!"), 1.8)
		else:
			if audio.has_method("play_melee_hit"):
				audio.play_melee_hit(hit_pt, true, is_heavy)
			else:
				audio.play_2d("flesh_hit", -1.2, 0.86 if is_heavy else 1.05)
			audio.call_out("hurt", hit_pt, randf_range(0.86, 1.04))
			_spawn_dmg_pop(
				hit_pt + Vector3(0.0, 0.45, 0.0),
				("-%d!" if is_heavy else "-%d") % int(roundf(float(res["dmg"]))),
				Color(1.0, 0.34, 0.24) if is_heavy else Color(1.0, 0.94, 0.72)
			)

	var killed := bool(res["killed"])
	player.notify_hit(killed, is_heavy, is_bash, bool(res["blocked"]))
	if not is_bash and player.fp_rig.visible:
		player.fp_rig.blade_contact(bool(res["blocked"]), is_heavy)
	if killed:
		director.kills += 1
		director.player_kills += 1
		director.push_kill_feed(GameSettings.t("⚔ 你 斩杀了 %s", "You slew %s") % best.display_name, Color(1.0, 0.88, 0.42))
		if loot:
			loot.spawn_drop_from_unit(best)
		director.announce(GameSettings.t("⚔ 斩杀 %s！（本局个人击杀 %d）", "Slain %s! (Personal Kills: %d)") % [best.display_name, director.player_kills], 2.2)

func _on_player_parry(attacker) -> void:
	director.parry_count += 1
	var p_pt := player.get_chest_pos() + player.get_aim_forward() * 0.72
	vfx.spawn_guard_break_flash(p_pt)
	vfx.spawn_wood_splinters(p_pt, -player.get_aim_forward(), 4, false)
	if audio:
		audio.play_commander("evt_parry", 4800, false)
	var nm := String(attacker.display_name) if (attacker != null and is_instance_valid(attacker)) else GameSettings.t("敌军", "Enemy")
	director.announce(GameSettings.t("✨ 完美弹反 %s！敌人失衡破防，趁机重劈反杀！", "PERFECT PARRY on %s! Counter-attack now!") % nm, 2.4)

func _on_arrow_event(kind: String, u: SiegeUnit, res: Dictionary, from_player: bool, is_head: bool, is_fire: bool) -> void:
	if kind != "arrow_hit":
		return
	var src := String(res.get("source_kind", "player" if from_player else "ally"))
	if src == "player" and u.team == "attacker":
		last_target_unit = u
		last_target_timer = 4.5
		var tot_d := int(roundf(float(res.get("dmg", 0.0)) + float(res.get("fire_dmg", 0.0))))
		var pop_p := u.get_chest_pos() + Vector3(0.0, 0.65 if is_head else 0.42, 0.0)
		if bool(res.get("blocked", false)):
			_spawn_dmg_pop(pop_p, GameSettings.t("盾挡 -%d", "SHIELD -%d") % tot_d, Color(0.76, 0.86, 1.0))
		elif is_head:
			_spawn_dmg_pop(pop_p, GameSettings.t("爆头 -%d!", "HEADSHOT -%d!") % tot_d, Color(1.0, 0.30, 0.20))
		else:
			_spawn_dmg_pop(pop_p, "-%d" % tot_d, Color(1.0, 0.76, 0.30) if is_fire else Color(1.0, 0.94, 0.74))
	if bool(res.get("killed", false)):
		if u.team == "attacker":
			director.kills += 1
			if loot:
				loot.spawn_drop_from_unit(u)
			if src == "player":
				director.player_kills += 1
				if is_head:
					director.headshot_kills += 1
				var tag := GameSettings.t("🎯 爆头狙杀", "HEADSHOT") if is_head else (GameSettings.t("🔥 火箭烧杀", "FIRE KILL") if is_fire else GameSettings.t("🏹 射杀", "SHOT"))
				director.push_kill_feed(GameSettings.t("%s 你 → %s", "%s You -> %s") % [tag, u.display_name], Color(1.0, 0.90, 0.44))
				director.announce(GameSettings.t("%s %s！（个人击杀 %d）", "%s %s! (Personal Kills: %d)") % [tag, u.display_name, director.player_kills], 2.4)
			elif src == "volley":
				director.volley_kills += 1
				director.push_kill_feed(GameSettings.t("🔥 齐射箭雨 射杀了 %s", "Volley Rain slew %s") % u.display_name, Color(1.0, 0.72, 0.34))
			else:
				director.ally_kills += 1
				director.push_kill_feed(GameSettings.t("🏹 守城弓手 射杀了 %s", "Blue Archer slew %s") % u.display_name, Color(0.56, 0.94, 0.62))
		else:
			director.push_kill_feed(GameSettings.t("💀 %s 阵亡于 攻城弓手", "%s slain by Siege Archer") % u.display_name, Color(0.98, 0.42, 0.36))

func _process(raw_dt: float) -> void:
	if paused:
		return
	_hud_text_cd = maxf(0.0, _hud_text_cd - minf(raw_dt, 0.05))
	_update_hud()

func _physics_process(raw_dt: float) -> void:
	step_simulation(raw_dt, Vector2.ZERO, false, false)

func step_simulation(raw_dt: float, player_override_input := Vector2.ZERO, force_self_revive := false, refresh_hud := true) -> void:
	if paused:
		return
	var ui_dt := minf(raw_dt, 0.05)
	var ts := player.compute_time_scale(ui_dt)
	var dt := ui_dt * ts
	sim_time += dt

	world.update_fx(sim_time)
	world.update_host(sim_time, maxi(40, director.wave_remaining_to_spawn * 12))
	for wf in wall_flames:
		wf.set_shader_parameter("time_s", sim_time)
	for kf in keep_flames:
		kf.set_shader_parameter("time_s", sim_time)
	if keep_torch_light and is_instance_valid(keep_torch_light):
		keep_torch_light.visible = (player.global_position.y < 5.5 or director.siege_phase == "courtyard")
		if keep_torch_light.visible:
			keep_torch_light.light_energy = 3.2 * (0.90 + 0.14 * sin(sim_time * 12.5))
	if audio and director:
		var intensity := (0.35 * float(director.wave - 1)) + (0.45 if director.siege_phase == "courtyard" else 0.0) + (0.20 if director.boss_spawned else 0.0)
		audio.set_battle_intensity(intensity)

	# Freeze combat simulation immediately once battle concludes so summary numbers NEVER mutate after victory/defeat!
	if director.battle_result != "":
		if player:
			player.release_all_held_inputs()
		if refresh_hud:
			_hud_text_cd = 0.0
			_update_hud()
		return

	if freecam_active and freecam != null:
		freecam.rotation_order = EULER_ORDER_YXZ
		freecam.rotation = Vector3(_fc_pitch, _fc_yaw, 0.0)
		var f_fwd := -freecam.global_transform.basis.z
		var f_rgt := freecam.global_transform.basis.x
		var move_fc := Vector3.ZERO
		if Input.is_action_pressed("siege_forward"): move_fc += f_fwd
		if Input.is_action_pressed("siege_back"):    move_fc -= f_fwd
		if Input.is_action_pressed("siege_right"):   move_fc += f_rgt
		if Input.is_action_pressed("siege_left"):    move_fc -= f_rgt
		if Input.is_action_pressed("siege_jump"):    move_fc += Vector3.UP
		if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q): move_fc -= Vector3.UP
		if move_fc.length_squared() > 0.001:
			var f_spd := 26.0 if Input.is_action_pressed("siege_sprint") else 12.0
			var np := freecam.global_position + move_fc.normalized() * f_spd * ui_dt
			var min_z_fc := -74.0 if (world and world.dual_front_active) else -28.0
			freecam.global_position = Vector3(clampf(np.x, -46.0, 46.0), clampf(np.y, 1.2, 46.0), clampf(np.z, min_z_fc, 54.0))
		player.step(dt, ui_dt, sim_time, false, Vector2.ZERO, false)
	else:
		player.step(dt, ui_dt, sim_time, true, player_override_input, force_self_revive)
	if loot and player.downed:
		loot.check_downed_auto_revive(player, director)
	director.step(dt, ui_dt)
	arrows.step(dt, director.units, player, _on_arrow_event, director.grid)
	if loot:
		loot.step(dt, director.oil_cd)
	vfx.step(dt)
	fire_fx.step(dt, sim_time)

	for pi in range(_dmg_pops.size() - 1, -1, -1):
		_dmg_pops[pi]["age"] = float(_dmg_pops[pi]["age"]) + ui_dt
		if float(_dmg_pops[pi]["age"]) >= float(_dmg_pops[pi]["max_age"]):
			_dmg_pops.remove_at(pi)
	if last_target_timer > 0.0:
		last_target_timer = maxf(0.0, last_target_timer - ui_dt)
	if refresh_hud:
		_hud_text_cd = 0.0
		_update_hud()

# --- Minimalist Skyrim HUD & Esc Pause Menu ---
func _build_skyrim_hud() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	damage_vignette = ColorRect.new()
	damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_vignette.color = Color(0.65, 0.05, 0.04, 0.0)
	ui_layer.add_child(damage_vignette)

	# 2D Screen-Projected Overhead Team Chevrons, Floating Health Bars, Damage Pops & Medkit Beacons (<0.1ms!)
	overhead_ctl = Control.new()
	overhead_ctl.name = "OverheadCombatUI"
	overhead_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	overhead_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overhead_ctl.draw.connect(_draw_overhead_ui)
	ui_layer.add_child(overhead_ctl)

	reticle_ctl = Control.new()
	reticle_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle_ctl.draw.connect(_draw_reticle)
	ui_layer.add_child(reticle_ctl)

	var top_p := PanelContainer.new()
	top_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_p.anchor_left = 0.5
	top_p.anchor_right = 0.5
	top_p.offset_left = -440
	top_p.offset_right = 440
	top_p.offset_top = 12
	top_p.offset_bottom = 44
	top_p.add_theme_stylebox_override("panel", _hud_box())
	ui_layer.add_child(top_p)

	top_banner_lbl = Label.new()
	top_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_banner_lbl.add_theme_font_size_override("font_size", 14)
	top_banner_lbl.add_theme_color_override("font_color", Color(0.97, 0.87, 0.54))
	top_p.add_child(top_banner_lbl)

	target_panel = PanelContainer.new()
	target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_panel.anchor_left = 0.5
	target_panel.anchor_right = 0.5
	target_panel.offset_left = -160
	target_panel.offset_right = 160
	target_panel.offset_top = 50
	target_panel.offset_bottom = 90
	target_panel.visible = false
	target_panel.add_theme_stylebox_override("panel", _hud_box())
	ui_layer.add_child(target_panel)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 3)
	target_panel.add_child(tvb)
	target_lbl = Label.new()
	target_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_lbl.add_theme_font_size_override("font_size", 12)
	target_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	tvb.add_child(target_lbl)
	var tbg := ColorRect.new()
	tbg.custom_minimum_size = Vector2(296, 7)
	tbg.color = Color(0.14, 0.08, 0.08, 0.92)
	tvb.add_child(tbg)
	target_hp_fill = ColorRect.new()
	target_hp_fill.position = Vector2(1, 1)
	target_hp_fill.size = Vector2(294, 5)
	target_hp_fill.color = Color(0.78, 0.16, 0.12, 0.96)
	tbg.add_child(target_hp_fill)

	toast_lbl = Label.new()
	toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_lbl.anchor_left = 0.5
	toast_lbl.anchor_right = 0.5
	toast_lbl.offset_left = -380
	toast_lbl.offset_right = 380
	toast_lbl.offset_top = 98
	toast_lbl.offset_bottom = 128
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.add_theme_font_size_override("font_size", 15)
	toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	toast_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	toast_lbl.add_theme_constant_override("shadow_offset_x", 1)
	toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	ui_layer.add_child(toast_lbl)

	var vp := PanelContainer.new()
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.anchor_top = 1.0
	vp.anchor_bottom = 1.0
	vp.offset_left = 18
	vp.offset_right = 316
	vp.offset_top = -94
	vp.offset_bottom = -16
	vp.add_theme_stylebox_override("panel", _hud_box())
	ui_layer.add_child(vp)

	var vvb := VBoxContainer.new()
	vvb.add_theme_constant_override("separation", 5)
	vp.add_child(vvb)
	vitals_lbl = Label.new()
	vitals_lbl.add_theme_font_size_override("font_size", 12)
	vitals_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.80))
	vvb.add_child(vitals_lbl)

	hp_fill = _make_bar(vvb, Color(0.76, 0.14, 0.12, 0.96), 8)
	stam_fill = _make_bar(vvb, Color(0.22, 0.66, 0.30, 0.96), 6)
	shield_fill = _make_bar(vvb, Color(0.26, 0.56, 0.86, 0.96), 5)

	tips_lbl = Label.new()
	tips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tips_lbl.anchor_left = 1.0
	tips_lbl.anchor_right = 1.0
	tips_lbl.anchor_top = 1.0
	tips_lbl.anchor_bottom = 1.0
	tips_lbl.offset_left = -820
	tips_lbl.offset_right = -18
	tips_lbl.offset_top = -38
	tips_lbl.offset_bottom = -14
	tips_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tips_lbl.add_theme_font_size_override("font_size", 12)
	tips_lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.80, 0.88))
	tips_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	tips_lbl.add_theme_constant_override("shadow_offset_x", 1)
	tips_lbl.add_theme_constant_override("shadow_offset_y", 1)
	ui_layer.add_child(tips_lbl)

	# Mount & Blade Center-Lower [E] Interact Prompt Pill (weapons/shields/rations/arrow barrels/oil cauldron!)
	interact_panel = PanelContainer.new()
	interact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_panel.anchor_left = 0.5
	interact_panel.anchor_right = 0.5
	interact_panel.anchor_top = 0.81
	interact_panel.anchor_bottom = 0.81
	interact_panel.offset_left = -210
	interact_panel.offset_right = 210
	interact_panel.offset_top = -18
	interact_panel.offset_bottom = 18
	interact_panel.visible = false
	interact_panel.add_theme_stylebox_override("panel", _hud_box())
	ui_layer.add_child(interact_panel)
	interact_lbl = Label.new()
	interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_lbl.add_theme_font_size_override("font_size", 14)
	interact_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56))
	interact_panel.add_child(interact_lbl)

	# Downed / Crawl / Ally Rescue / Medkit Auto-Revive Banner (bottom-center, zero view obstruction!)
	downed_panel = PanelContainer.new()
	downed_panel.name = "DownedRevivePanel"
	downed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	downed_panel.anchor_left = 0.5
	downed_panel.anchor_right = 0.5
	downed_panel.anchor_top = 0.74
	downed_panel.anchor_bottom = 0.74
	downed_panel.offset_left = -310
	downed_panel.offset_right = 310
	downed_panel.offset_top = -34
	downed_panel.offset_bottom = 34
	downed_panel.visible = false
	var d_box := _hud_box()
	d_box.border_color = Color(0.95, 0.28, 0.24, 0.88)
	d_box.bg_color = Color(0.10, 0.03, 0.03, 0.88)
	downed_panel.add_theme_stylebox_override("panel", d_box)
	ui_layer.add_child(downed_panel)
	var dvb := VBoxContainer.new()
	dvb.add_theme_constant_override("separation", 6)
	downed_panel.add_child(dvb)
	downed_lbl = Label.new()
	downed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	downed_lbl.add_theme_font_size_override("font_size", 14)
	downed_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.78))
	dvb.add_child(downed_lbl)
	downed_bar_bg = ColorRect.new()
	downed_bar_bg.custom_minimum_size = Vector2(580, 10)
	downed_bar_bg.color = Color(0.14, 0.06, 0.06, 0.94)
	dvb.add_child(downed_bar_bg)
	downed_bar_fill = ColorRect.new()
	downed_bar_fill.position = Vector2(1, 1)
	downed_bar_fill.size = Vector2(578, 8)
	downed_bar_fill.color = Color(0.26, 0.88, 0.44, 0.96)
	downed_bar_bg.add_child(downed_bar_fill)

	# Mount & Blade Top-Right Compact Kill Feed (5 lines, subtle shadow, zero clutter!)
	var kf_box := VBoxContainer.new()
	kf_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kf_box.anchor_left = 1.0
	kf_box.anchor_right = 1.0
	kf_box.offset_left = -350
	kf_box.offset_right = -16
	kf_box.offset_top = 52
	kf_box.offset_bottom = 185
	kf_box.add_theme_constant_override("separation", 3)
	ui_layer.add_child(kf_box)
	kill_feed_lbls.clear()
	for _kfi in range(5):
		var kl := Label.new()
		kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		kl.add_theme_font_size_override("font_size", 13)
		kl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
		kl.add_theme_constant_override("shadow_offset_x", 1)
		kl.add_theme_constant_override("shadow_offset_y", 1)
		kl.visible = false
		kf_box.add_child(kl)
		kill_feed_lbls.append(kl)

func _on_battle_language_changed() -> void:
	if director:
		for u in director.units:
			if is_instance_valid(u):
				u.refresh_display_name()
	if player:
		if player.sword_name in ["铁壁制式钢剑", "Bastion Steel Sword"]:
			player.sword_name = GameSettings.t("铁壁制式钢剑", "Bastion Steel Sword")
		if player.bow_name in ["北方反曲战弓", "Northern Recurve Bow"]:
			player.bow_name = GameSettings.t("北方反曲战弓", "Northern Recurve Bow")
	var was_p := paused
	if pause_overlay and is_instance_valid(pause_overlay):
		pause_overlay.queue_free()
	if summary_overlay and is_instance_valid(summary_overlay):
		summary_overlay.queue_free()
	_build_pause_menu()
	_build_summary_modal()
	if pause_overlay:
		pause_overlay.visible = was_p
	_hud_text_cd = 0.0
	_update_hud()

func _build_pause_menu() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.color = Color(0.02, 0.03, 0.04, 0.62)
	pause_overlay.visible = false
	ui_layer.add_child(pause_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(cc)

	var panel := PanelContainer.new()
	GameSettings.style_skyrim_panel(panel)
	cc.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := Label.new()
	title.text = GameSettings.t("铁 壁 孤 城  ·  暂 停 菜 单", "IRON BASTION  ·  PAUSED")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	vb.add_child(title)

	var b_resume := GameSettings.make_skyrim_button(GameSettings.t("▶  继续守城战 (Esc)", "▶  Resume Siege (Esc)"), true)
	b_resume.pressed.connect(func(): set_paused(false))
	vb.add_child(b_resume)

	GameSettings.populate_settings_box(vb, func(): GameSettings.apply_graphics(world), _on_battle_language_changed)

	var b_restart := GameSettings.make_skyrim_button(GameSettings.t("↻  重新开始本局", "↻  Restart Battle"))
	b_restart.pressed.connect(func():
		set_paused(false)
		_restart_battle()
	)
	vb.add_child(b_restart)

	var b_menu := GameSettings.make_skyrim_button(GameSettings.t("返回主菜单", "Return to Main Menu"))
	b_menu.pressed.connect(func():
		paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/nord_menu.tscn")
	)
	vb.add_child(b_menu)

func _build_summary_modal() -> void:
	summary_overlay = ColorRect.new()
	summary_overlay.name = "BattleSummaryOverlay"
	summary_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	summary_overlay.color = Color(0.02, 0.025, 0.035, 0.72)
	summary_overlay.visible = false
	ui_layer.add_child(summary_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	summary_overlay.add_child(cc)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	GameSettings.style_skyrim_panel(panel)
	cc.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 11)
	panel.add_child(vb)

	summary_title_lbl = Label.new()
	summary_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_title_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(summary_title_lbl)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(380, 1)
	sep.color = Color(0.84, 0.70, 0.38, 0.60)
	vb.add_child(sep)

	summary_body_lbl = Label.new()
	summary_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_body_lbl.add_theme_font_size_override("font_size", 14)
	summary_body_lbl.add_theme_color_override("font_color", Color(0.94, 0.91, 0.84))
	vb.add_child(summary_body_lbl)

	var b_again := GameSettings.make_skyrim_button(GameSettings.t("▶  再守一局 (R)", "▶  Play Again (R)"), true)
	b_again.custom_minimum_size = Vector2(340, 42)
	b_again.pressed.connect(_restart_battle)
	vb.add_child(b_again)

	if GameSettings.STEAM_STORE_URL != "":
		var b_wish := GameSettings.make_skyrim_button(GameSettings.t("★  喜欢试玩版？加入 Steam 愿望单", "★  Enjoying the Demo? Wishlist on Steam"))
		b_wish.custom_minimum_size = Vector2(340, 38)
		b_wish.pressed.connect(func():
			if DisplayServer.get_name() != "headless":
				OS.shell_open(GameSettings.STEAM_STORE_URL)
		)
		vb.add_child(b_wish)

	var b_home := GameSettings.make_skyrim_button(GameSettings.t("返回主菜单", "Main Menu"))
	b_home.custom_minimum_size = Vector2(340, 38)
	b_home.pressed.connect(func():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/nord_menu.tscn")
	)
	vb.add_child(b_home)

func _restart_battle() -> void:
	if freecam_active:
		toggle_freecam(0)
	_summary_shown = false
	_dmg_pops.clear()
	_los_cache.clear()
	if summary_overlay:
		summary_overlay.visible = false
	if loot:
		loot.clear_drops()
	director.start_battle()

func show_battle_summary() -> void:
	if _summary_shown or not summary_overlay:
		return
	_summary_shown = true
	player.mouse_captured = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var is_win := (director.battle_result == "victory")
	summary_title_lbl.text = GameSettings.t("铁 壁 大 捷  ·  守 城 胜 利", "VICTORY  ·  IRON BASTION HOLDS") if is_win else GameSettings.t("孤 城 陷 落  ·  战 败", "DEFEAT  ·  THE BASTION HAS FALLEN")
	summary_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42) if is_win else Color(0.94, 0.32, 0.26))
	var mins := int(director.battle_elapsed) / 60
	var secs := int(director.battle_elapsed) % 60
	var phase_s := GameSettings.t("内城守卫战（绝地翻盘）", "Inner Keep Last Stand (Comeback)") if (is_win and director.siege_phase == "courtyard") else (GameSettings.t("城墙血战（完胜）", "Battlements (Flawless)") if is_win else (GameSettings.t("内城守卫战", "Inner Keep Last Stand") if director.siege_phase == "courtyard" else GameSettings.t("城墙血战", "Battlements")))
	var cause_s := (GameSettings.t("战果：击退攻城大军，守住铁壁孤城\n", "Outcome: Siege repelled — Iron Bastion stands!\n") if is_win else (GameSettings.t("战败原因：%s\n", "Cause of Defeat: %s\n") % director.defeat_reason))
	var diff_tag := GameSettings.t("【老兵硬核】", "[Veteran]") if GameSettings.is_veteran() else GameSettings.t("【标准守城】", "[Standard]")
	if GameSettings.custom_army_enabled:
		diff_tag += GameSettings.t(" · 自定义沙盒", " · Custom Sandbox")
	elif director.arrow_storm_mode:
		diff_tag += GameSettings.t(" · 箭雨死守", " · Arrow Storm")
	elif director.dual_front_mode:
		diff_tag += GameSettings.t(" · 双面环形%d", " · Dual-Front %d") % GameSettings.dual_front_tier
	summary_body_lbl.text = GameSettings.t(
		"%s模式：%s   ·   终局阶段：%s\n全军歼敌：%d 名（个人 %d · 号令 %d · 友军 %d）\n爆头狙杀：%d 次   ·   完美弹反：%d 次   ·   守城耗时：%02d:%02d",
		"%sMode: %s   ·   Final Phase: %s\nTotal Kills: %d (You %d · Volley %d · Allies %d)\nHeadshots: %d   ·   Perfect Parries: %d   ·   Time: %02d:%02d"
	) % [
		cause_s, diff_tag, phase_s, director.kills, director.player_kills,
		director.volley_kills, director.ally_kills,
		director.headshot_kills, director.parry_count, mins, secs
	]
	summary_overlay.visible = true

func _hud_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.055, 0.075, 0.82)
	sb.border_color = Color(0.82, 0.68, 0.36, 0.68)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _make_bar(parent: VBoxContainer, col: Color, h: int) -> ColorRect:
	var bg := ColorRect.new()
	bg.custom_minimum_size = Vector2(246, h)
	bg.color = Color(0.10, 0.11, 0.13, 0.92)
	parent.add_child(bg)
	var fill := ColorRect.new()
	fill.position = Vector2(1, 1)
	fill.size = Vector2(244, h - 2)
	fill.color = col
	bg.add_child(fill)
	return fill

func _draw_overhead_ui() -> void:
	if not overhead_ctl or not player or not director or paused or _summary_shown or cinema_hud_hidden:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		cam = player.cam
	if cam == null:
		return
	var cam_pos := cam.global_position
	var vp_sz := overhead_ctl.size
	var fnt := ThemeDB.fallback_font
	var w3d := get_world_3d()
	_los_tick += 1

	# 1. Red Team vs Blue Team Chevrons & Floating Overhead HP Bars (LOS-culled against stone walls at <0.1ms!)
	for ui_idx in range(director.units.size()):
		var u: SiegeUnit = director.units[ui_idx]
		if not is_instance_valid(u) or u.dead:
			continue
		if ("off_front_dormant" in u) and bool(u.get("off_front_dormant")):
			continue
		var head_pt := u.global_position + Vector3(0.0, 2.26 if u.role == "boss" else 2.04, 0.0)
		if cam.is_position_behind(head_pt):
			continue
		var dist := cam_pos.distance_to(head_pt)
		if dist > 42.0:
			continue
		var scr := cam.unproject_position(head_pt)
		if scr.x < -60.0 or scr.x > vp_sz.x + 60.0 or scr.y < -40.0 or scr.y > vp_sz.y + 40.0:
			continue

		# Staggered 5Hz Layer-1 line-of-sight check to chest so HP bars NEVER bleed through stone walls or towers!
		var uid := u.get_instance_id()
		if not _los_cache.has(uid) or ((_los_tick + ui_idx) % 12 == 0):
			var los_hit := WorldNavigation.raycast_world(w3d, cam_pos, u.get_chest_pos()) if w3d != null else {}
			_los_cache[uid] = los_hit.is_empty()
		if not bool(_los_cache[uid]) and not (u.rescuing_player and player.downed):
			continue

		var is_red := (u.team == "attacker")
		var alpha := clampf(1.0 - maxf(0.0, dist - 28.0) / 14.0, 0.25, 0.96)
		var team_col := Color(1.0, 0.28, 0.22, alpha) if is_red else Color(0.28, 0.68, 1.0, alpha)
		var dark_col := Color(0.03, 0.04, 0.06, 0.88 * alpha)

		var s := u.soldier
		var hp_ratio := clampf(s.hp / maxf(1.0, s.max_hp), 0.0, 1.0)
		var is_damaged := (s.hp < s.max_hp - 0.5)
		var show_bar := is_damaged or u.recent_hit_t > 0.05 or u == last_target_unit or u.role == "boss" or (dist < 13.5)

		# Team Chevron (inverted triangle above head — Blue Defender vs Red Attacker!)
		var chev_y := scr.y - (13.0 if show_bar else 5.0)
		var cw := 6.5 if u.role == "boss" else clampf(5.5 - dist * 0.05, 3.6, 5.5)
		var ch := cw * 1.08
		var tri_out := PackedVector2Array([
			Vector2(scr.x, chev_y + ch + 1.5),
			Vector2(scr.x - cw - 1.5, chev_y - 1.2),
			Vector2(scr.x + cw + 1.5, chev_y - 1.2),
		])
		var tri_in := PackedVector2Array([
			Vector2(scr.x, chev_y + ch),
			Vector2(scr.x - cw, chev_y),
			Vector2(scr.x + cw, chev_y),
		])
		overhead_ctl.draw_colored_polygon(tri_out, dark_col)
		overhead_ctl.draw_colored_polygon(tri_in, Color(1.0, 0.78, 0.22, alpha) if u.role == "boss" else team_col)

		if u.rescuing_player and player.downed and fnt:
			overhead_ctl.draw_string(fnt, Vector2(scr.x - 42.0, chev_y - 6.0), GameSettings.t("+ 蓝队救援", "+ RESCUING"), HORIZONTAL_ALIGNMENT_CENTER, 84.0, 12, Color(0.32, 1.0, 0.56, 0.98))

		if show_bar:
			var bw := 62.0 if u.role == "boss" else clampf(48.0 - dist * 0.35, 32.0, 48.0)
			var bh := 6.0 if u.role == "boss" else 5.0
			var bx := scr.x - bw * 0.5
			var by := scr.y - 6.0
			overhead_ctl.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), dark_col, true)
			overhead_ctl.draw_rect(Rect2(bx, by, bw, bh), Color(0.12, 0.09, 0.09, 0.85 * alpha), true)
			var fill_col := Color(1.0, 0.56, 0.14, alpha) if s.burn_timer > 0.05 else (Color(0.94, 0.20, 0.16, alpha) if is_red else Color(0.22, 0.62, 1.0, alpha))
			overhead_ctl.draw_rect(Rect2(bx, by, bw * hp_ratio, bh), fill_col, true)
			# Thin steel-cyan shield bar beneath HP when actively holding shield!
			if s.weapon_stance == "shield" and s.shield_hp > 0.5 and dist < 18.0:
				var sh_r := clampf(s.shield_hp / maxf(1.0, s.max_shield_hp), 0.0, 1.0)
				overhead_ctl.draw_rect(Rect2(bx, by + bh + 1.0, bw * sh_r, 2.0), Color(0.68, 0.84, 1.0, 0.85 * alpha), true)

	# 2. Pulsing Green Medkit / Rations Auto-Revive Waypoints while Player is Downed!
	if player.downed and loot and fnt:
		var pulse := 0.72 + 0.28 * sin(sim_time * 6.5)
		var beacon_pts: Array[Vector3] = []
		for f in loot.facilities:
			if String(f["kind"]) == "medkit" and float(f.get("cooldown", 0.0)) <= 0.05:
				beacon_pts.append(f["pos"] as Vector3)
		for d in loot.drops:
			if String(d["kind"]) == "rations":
				beacon_pts.append(d["pos"] as Vector3)
		for bp in beacon_pts:
			var wp := bp + Vector3(0.0, 0.55, 0.0)
			if cam.is_position_behind(wp):
				continue
			var bdist := player.global_position.distance_to(bp)
			if bdist > 34.0:
				continue
			var bscr := cam.unproject_position(wp)
			var bcol := Color(0.26, 1.0, 0.48, pulse)
			overhead_ctl.draw_circle(bscr, 9.0, Color(0.04, 0.12, 0.06, 0.86))
			overhead_ctl.draw_rect(Rect2(bscr.x - 5.5, bscr.y - 1.8, 11.0, 3.6), bcol, true)
			overhead_ctl.draw_rect(Rect2(bscr.x - 1.8, bscr.y - 5.5, 3.6, 11.0), bcol, true)
			overhead_ctl.draw_string(fnt, Vector2(bscr.x - 52.0, bscr.y - 12.0), GameSettings.t("急救血包 %.0fm", "Medkit %.0fm") % bdist, HORIZONTAL_ALIGNMENT_CENTER, 104.0, 12, bcol)

	# 2.5 Pulsing Crimson Tracker Beacon over the Final 1..3 Remaining Attackers (visible even behind cover!)
	var last_strags := director.get_last_stragglers()
	if not last_strags.is_empty() and fnt:
		var pulse_s := 0.72 + 0.28 * sin(sim_time * 7.2)
		var vp_s := overhead_ctl.size
		for su in last_strags:
			var wp := su.global_position + Vector3(0.0, 2.25, 0.0)
			var sdist := cam_pos.distance_to(su.global_position)
			var behind := cam.is_position_behind(wp)
			var raw_scr := cam.unproject_position(wp)
			var scr_s: Vector2
			if behind:
				var to_u := (wp - cam_pos).normalized()
				var side_x := to_u.dot(cam.global_transform.basis.x)
				scr_s = Vector2(vp_s.x - 56.0 if side_x >= 0.0 else 56.0, clampf(vp_s.y - 90.0, 80.0, vp_s.y - 80.0))
			else:
				scr_s = Vector2(clampf(raw_scr.x, 48.0, vp_s.x - 48.0), clampf(raw_scr.y, 72.0, vp_s.y - 72.0))
			var col_s := Color(1.0, 0.24, 0.18, pulse_s)
			var d_pts := PackedVector2Array([
				scr_s + Vector2(0.0, -10.0), scr_s + Vector2(9.0, 0.0),
				scr_s + Vector2(0.0, 10.0), scr_s + Vector2(-9.0, 0.0),
			])
			overhead_ctl.draw_colored_polygon(d_pts, Color(0.06, 0.02, 0.02, 0.85))
			var d_in := PackedVector2Array([
				scr_s + Vector2(0.0, -7.0), scr_s + Vector2(6.5, 0.0),
				scr_s + Vector2(0.0, 7.0), scr_s + Vector2(-6.5, 0.0),
			])
			overhead_ctl.draw_colored_polygon(d_in, col_s)
			var lbl_s := GameSettings.t("🎯 残敌 %.0fm", "TARGET %.0fm") % sdist
			overhead_ctl.draw_string(fnt, Vector2(scr_s.x - 58.0 + 1.0, scr_s.y - 13.0 + 1.0), lbl_s, HORIZONTAL_ALIGNMENT_CENTER, 116.0, 13, Color(0.0, 0.0, 0.0, 0.90))
			overhead_ctl.draw_string(fnt, Vector2(scr_s.x - 58.0, scr_s.y - 13.0), lbl_s, HORIZONTAL_ALIGNMENT_CENTER, 116.0, 13, Color(1.0, 0.86, 0.42, 0.98))
		if director.straggler_stall_t >= 2.0:
			var rem_auto := maxi(1, int(ceil(18.0 - director.straggler_stall_t)))
			var hint_s := GameSettings.t(
				"🎯 剩余 %d 名残敌（红菱已标出位置 · 按 [K] 立即肃清 · %ds 无交战自动溃逃）",
				"%d final straggler(s) marked — Press [K] to clear now (auto-routs in %ds)"
			) % [last_strags.size(), rem_auto]
			overhead_ctl.draw_string(fnt, Vector2(vp_s.x * 0.5 - 320.0 + 1.0, 86.0 + 1.0), hint_s, HORIZONTAL_ALIGNMENT_CENTER, 640.0, 14, Color(0.0, 0.0, 0.0, 0.92))
			overhead_ctl.draw_string(fnt, Vector2(vp_s.x * 0.5 - 320.0, 86.0), hint_s, HORIZONTAL_ALIGNMENT_CENTER, 640.0, 14, Color(1.0, 0.84, 0.36, 0.98))

	# 3. Crisp Floating Hit Damage Pop Numbers!
	if fnt:
		for pop in _dmg_pops:
			var age: float = float(pop["age"])
			var max_age: float = float(pop["max_age"])
			var u_t := clampf(age / maxf(0.01, max_age), 0.0, 1.0)
			var wp: Vector3 = (pop["pos"] as Vector3) + Vector3(0.0, u_t * 0.82, 0.0)
			if cam.is_position_behind(wp):
				continue
			var pscr := cam.unproject_position(wp)
			var pcol: Color = pop["color"]
			pcol.a = clampf(1.0 - maxf(0.0, u_t - 0.50) * 2.0, 0.0, 1.0)
			var sh_c := Color(0.0, 0.0, 0.0, 0.85 * pcol.a)
			var txt: String = String(pop["text"])
			overhead_ctl.draw_string(fnt, Vector2(pscr.x - 44.0 + 1.0, pscr.y + 1.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 15, sh_c)
			overhead_ctl.draw_string(fnt, Vector2(pscr.x - 44.0, pscr.y), txt, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 15, pcol)

func _draw_reticle() -> void:
	if not reticle_ctl or not player or player.dead or player.downed or paused or freecam_active or cinema_hud_hidden:
		return
	var c := reticle_ctl.size * 0.5
	var shadow := Color(0.0, 0.0, 0.0, 0.48)
	var ink := Color(0.96, 0.93, 0.85, 0.84)

	# Subtle Skyrim Eagle Eye peripheral focus framing arcs when zoomed in!
	var eagle_w := clampf(player._eagle_eye_w, 0.0, 1.0)
	if eagle_w > 0.04 and player.soldier.weapon_stance == "bow":
		var ec := Color(0.96, 0.88, 0.58, 0.34 * eagle_w)
		var er := lerpf(36.0, 24.0, eagle_w)
		reticle_ctl.draw_arc(c, er, -0.45, 0.45, 12, ec, 1.4, true)
		reticle_ctl.draw_arc(c, er, PI - 0.45, PI + 0.45, 12, ec, 1.4, true)

	if player.soldier.weapon_stance == "bow":
		var draw_w := clampf(player.soldier._smooth_draw, 0.0, 1.0)
		var gap := lerpf(16.0, lerpf(4.5, 2.8, eagle_w), draw_w)
		var ln := lerpf(7.5, lerpf(9.5, 11.5, eagle_w), draw_w)
		var gleam := clampf(player._full_draw_flash_t / 0.24, 0.0, 1.0)
		var b_ink := ink.lerp(Color(1.0, 0.88, 0.42, 0.96), maxf(gleam, eagle_w * 0.45))
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var p0: Vector2 = c + d * gap
			var p1: Vector2 = c + d * (gap + ln)
			reticle_ctl.draw_line(p0 + Vector2(1, 1), p1 + Vector2(1, 1), shadow, 1.8, true)
			reticle_ctl.draw_line(p0, p1, b_ink, 1.45, true)
		reticle_ctl.draw_circle(c, 1.6 + gleam * 0.8, b_ink)
		if gleam > 0.05:
			var gr := 5.5 + (1.0 - gleam) * 7.5
			var gpts := PackedVector2Array([
				c + Vector2(0.0, -gr), c + Vector2(gr, 0.0),
				c + Vector2(0.0, gr), c + Vector2(-gr, 0.0), c + Vector2(0.0, -gr),
			])
			reticle_ctl.draw_polyline(gpts, Color(1.0, 0.86, 0.36, 0.85 * gleam), 1.6, true)
	else:
		var hold_u := clampf(player._lmb_hold_t / 0.175, 0.0, 1.0) if (player._lmb_held and not player._lmb_hold_upgraded and player.combat_action.can_upgrade_to_heavy()) else 0.0
		var parry_hot := (player._parry_window > 0.02 and player.soldier.raising_shield)
		var col := Color(1.0, 0.94, 0.62, 0.96) if parry_hot else (Color(0.98, 0.82, 0.42, 0.88) if player.soldier.raising_shield else ink.lerp(Color(1.0, 0.62, 0.24, 0.95), hold_u))
		var r := (6.4 if parry_hot else 5.5) if player.soldier.raising_shield else (4.0 + hold_u * 2.8)
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r), c + Vector2(r, 0.0),
			c + Vector2(0.0, r), c + Vector2(-r, 0.0), c + Vector2(0.0, -r),
		])
		reticle_ctl.draw_polyline(pts, shadow, 2.2, true)
		reticle_ctl.draw_polyline(pts, col, 1.45 if (parry_hot or hold_u > 0.2) else 1.3, true)
		reticle_ctl.draw_circle(c, 1.5, col)
		if hold_u > 0.18:
			reticle_ctl.draw_arc(c, r + 4.5, -PI * 0.5, -PI * 0.5 + TAU * hold_u, 18, Color(1.0, 0.68, 0.26, 0.85 * hold_u), 1.8, true)

	if player._hitmarker_t > 0.005:
		var a := clampf(player._hitmarker_t / 0.24, 0.0, 1.0)
		var hm := Color(1.0, 0.26, 0.20, 0.96 * a) if player._hitmarker_kill else Color(1.0, 0.82, 0.28, 0.92 * a)
		if player._hitmarker_blocked:
			hm = Color(0.58, 0.84, 1.0, 0.96 * a)
		var inner := 6.0 + (1.0 - a) * 3.5
		var outer := inner + (10.5 if player._hitmarker_kill else 8.0)
		for diag: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var dn: Vector2 = diag.normalized()
			reticle_ctl.draw_line(c + dn * inner, c + dn * outer, hm, 2.4 if player._hitmarker_kill else 2.0, true)
			if player._hitmarker_kill:
				reticle_ctl.draw_line(c + dn * (outer + 3.0), c + dn * (outer + 6.5), Color(1.0, 0.84, 0.34, 0.85 * a), 1.6, true)

	# Directional Hit-Indicator Crimson Arcs around reticle (Skyrim / Mount & Blade spatial feedback!)
	if not player.hit_indicators.is_empty():
		var cam_fwd := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw)).normalized()
		var cam_rgt := Vector3(cos(player.yaw), 0.0, -sin(player.yaw)).normalized()
		for ind in player.hit_indicators:
			var idir: Vector3 = ind["dir"]
			var alpha := clampf(float(ind["timer"]) / maxf(0.01, float(ind["max_t"])), 0.0, 1.0)
			var f_dot := cam_fwd.dot(idir)
			var r_dot := cam_rgt.dot(idir)
			# Screen angle: -PI/2 = top (front), 0 = right, +PI/2 = bottom (rear), PI = left
			var ang := atan2(-f_dot, r_dot)
			var col := Color(0.95, 0.16, 0.12, 0.85 * alpha)
			reticle_ctl.draw_arc(c, 56.0, ang - 0.34, ang + 0.34, 16, col, 4.6, true)

func _update_hud() -> void:
	if cinema_hud_hidden:
		if director.battle_result != "" and not _summary_shown:
			show_battle_summary()
		return
	if overhead_ctl:
		overhead_ctl.queue_redraw()
	if reticle_ctl:
		reticle_ctl.queue_redraw()
	if damage_vignette:
		var hp_ratio := player.hp / maxf(1.0, player.max_hp)
		var low_hp_pulse := (0.07 + 0.045 * sin(sim_time * 6.2)) * clampf((0.32 - hp_ratio) / 0.32, 0.0, 1.0) if (not player.downed and not player.dead and hp_ratio < 0.32) else 0.0
		var down_v := (0.14 + 0.04 * sin(sim_time * 4.5)) if player.downed else 0.0
		damage_vignette.color.a = clampf(maxf(maxf(player._damage_flash * 0.24, down_v), low_hp_pulse), 0.0, 0.28)

	if director.battle_result != "" and not _summary_shown:
		show_battle_summary()

	if downed_panel:
		var show_spect := (director.wall_spectate and not paused and not _summary_shown)
		var show_down := (player.downed and not player.dead and not paused and not _summary_shown)
		downed_panel.visible = show_down or show_spect
		if show_spect:
			var rem_def := director.count_alive("defender")
			downed_lbl.text = GameSettings.t(
				"💀 你已在城头力战阵亡 · 城墙尚有 %d 名蓝队将士死战 — 全灭自动转入【内城守卫战】 · 按 [Space] 立即转入内城",
				"Slain on Battlements · %d Blue defenders holding — Auto-transitions on fall · Press [Space] for Inner Keep"
			) % rem_def
			downed_bar_fill.color = Color(0.95, 0.56, 0.16, 0.95)
			downed_bar_fill.size.x = 578.0 * clampf(float(rem_def) / maxf(1.0, float(director.active_max_defenders)), 0.0, 1.0)
		elif show_down:
			if player.is_actively_reviving and player.revive_source != "":
				downed_lbl.text = GameSettings.t(
					"🩹 【%s】正在救治你… %d%%（流血已暂停）",
					"[%s] Reviving... %d%% (Bleedout Paused)"
				) % [player.revive_source, int(roundf(player.revive_progress * 100.0))]
				downed_bar_fill.color = Color(0.24, 0.94, 0.46, 0.98)
				downed_bar_fill.size.x = 578.0 * clampf(player.revive_progress, 0.0, 1.0)
			else:
				var rescue_hint := (GameSettings.t(" · %s 正赶来救你", " · %s inbound to revive") % director.active_rescuer.display_name) if (director.active_rescuer != null and is_instance_valid(director.active_rescuer) and not director.active_rescuer.dead) else ""
				var pct_s := (GameSettings.t("（自救进度 %d%% 衰减中）", " (Revive %d%% decaying)") % int(roundf(player.revive_progress * 100.0))) if player.revive_progress > 0.02 else ""
				downed_lbl.text = GameSettings.t(
					"🩸 重伤倒地（剩余 %.1fs）%s — WASD 爬向绿色血包%s · 长按 [E] 自救",
					"DOWNED (%.1fs left)%s — Crawl to Medkit%s · Hold [E] Self-Revive"
				) % [player.bleedout_t, pct_s, rescue_hint]
				downed_bar_fill.color = Color(0.92, 0.22, 0.18, 0.95)
				downed_bar_fill.size.x = 578.0 * clampf(player.bleedout_t / SiegePlayer.MAX_BLEEDOUT, 0.0, 1.0)
	if tips_lbl:
		tips_lbl.visible = hud_tips_visible and not player.downed and not director.wall_spectate and not _summary_shown

	if _hud_text_cd <= 0.0:
		_hud_text_cd = 0.10
		var def_cnt := director.count_alive("defender") + (0 if player.dead else 1)
		var def_res_s := "+∞" if director.def_endless else ("+%d" % director.def_remaining_to_spawn if director.def_remaining_to_spawn > 0 else "")
		var atk_live := director.count_alive("attacker")
		var atk_str := ("%d+∞" % atk_live) if director.atk_endless else ("%d" % (atk_live + director.wave_remaining_to_spawn))
		var ord_str := GameSettings.t("随行", "Follow") if director.garrison_order == "follow" else (GameSettings.t("守旗", "Keep") if director.garrison_order == "courtyard" else GameSettings.t("守墙", "Wall"))
		var d_badge := GameSettings.t("[老兵] ", "[VET] ") if GameSettings.is_veteran() else ""
		if director.siege_phase == "courtyard":
			var keep_str := (GameSettings.t("⚠王旗陷落中 %d%%", "BANNER FALLING %d%%") % int(director.keep_capture)) if director.keep_capture > 1.0 else GameSettings.t("🚩死守王旗", "HOLD THE BANNER")
			top_banner_lbl.text = GameSettings.t(
				"%s🔥内城守卫战 | 🔵禁卫 %d%s vs 🔴攻军 %s | %s | 斩杀 %d(个%d/令%d) · %d FPS",
				"%sINNER KEEP STAND | BLUE %d%s vs RED %s | %s | KILLS %d (You %d / Vol %d) · %d FPS"
			) % [
				d_badge, def_cnt, def_res_s, atk_str, keep_str, director.kills, director.player_kills, director.volley_kills, int(Engine.get_frames_per_second())
			]
		elif director.dual_front_mode:
			var dfs := director.get_dual_front_stats()
			var f_act := (String(dfs["active_front"]) == "front")
			var f_tag := GameSettings.t("激战", "LIVE") if f_act else GameSettings.t("省电后台", "DORMANT")
			var r_tag := GameSettings.t("省电后台", "DORMANT") if f_act else GameSettings.t("激战", "LIVE")
			top_banner_lbl.text = GameSettings.t(
				"%s第 %d/%d 波 · 环形双面%d | 南墙 %dv%d[%s] | 北墙 %dv%d[%s] | 斩杀 %d · %d FPS",
				"%sWAVE %d/%d · DUAL %d | SOUTH %dv%d[%s] | NORTH %dv%d[%s] | KILLS %d · %d FPS"
			) % [
				d_badge, director.wave, director.max_waves, int(dfs["tier"]),
				int(dfs["front_blue"]), int(dfs["front_red"]), f_tag,
				int(dfs["rear_blue"]), int(dfs["rear_red"]), r_tag,
				director.kills, int(Engine.get_frames_per_second())
			]
		elif director.arrow_storm_mode:
			var air_n := arrows.arrows.size() if arrows else 0
			var air_s := (GameSettings.t(" | 箭幕:%d", " | ARROWS:%d") % air_n) if air_n >= 8 else ""
			top_banner_lbl.text = GameSettings.t(
				"%s🏹箭雨死守 · 第 %d/%d 波 | 🔵蓝守 %d%s vs 🔴狂潮 %s%s | 斩杀 %d(令%d) · %d FPS",
				"%sARROW STORM · WAVE %d/%d | BLUE %d%s vs HORDE %s%s | KILLS %d(Vol %d) · %d FPS"
			) % [
				d_badge, director.wave, director.max_waves, def_cnt, def_res_s, atk_str, air_s,
				director.kills, director.volley_kills, int(Engine.get_frames_per_second())
			]
		elif director.atk_endless:
			top_banner_lbl.text = GameSettings.t(
				"%s∞ 无尽攻城 · 城墙血战 | 🔵蓝守 %d%s vs 🔴红攻 %s | 号令:%s | 斩杀 %d(个%d/令%d) · %d FPS",
				"%sENDLESS · WALL SIEGE | BLUE %d%s vs RED %s | ORDER:%s | KILLS %d (You %d / Vol %d) · %d FPS"
			) % [
				d_badge, def_cnt, def_res_s, atk_str, ord_str, director.kills, director.player_kills, director.volley_kills, int(Engine.get_frames_per_second())
			]
		else:
			top_banner_lbl.text = GameSettings.t(
				"%s第 %d/%d 波 · 城墙血战 | 🔵蓝守 %d%s vs 🔴红攻 %s | 号令:%s | 斩杀 %d(个%d/令%d) · %d FPS",
				"%sWAVE %d/%d · WALL SIEGE | BLUE %d%s vs RED %s | ORDER:%s | KILLS %d (You %d / Vol %d) · %d FPS"
			) % [
				d_badge, director.wave, director.max_waves, def_cnt, def_res_s, atk_str, ord_str, director.kills, director.player_kills, director.volley_kills, int(Engine.get_frames_per_second())
			]
		var keep_alert := (director.keep_capture > 1.0)
		top_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.28) if keep_alert else (Color(1.0, 0.72, 0.32) if director.siege_phase == "courtyard" else Color(0.97, 0.87, 0.54)))

		if interact_panel and loot:
			var pr := loot.get_prompt(player, director)
			interact_panel.visible = (pr != "" and not paused and not _summary_shown)
			if interact_panel.visible:
				interact_lbl.text = pr

		if tips_lbl and tips_lbl.visible:
			var v_cd := GameSettings.t("就绪", "RDY") if director.volley_cd <= 0.05 else "%ds" % ceili(director.volley_cd)
			if director.siege_phase == "courtyard":
				tips_lbl.text = GameSettings.t(
					"左键轻斩/长按重劈 · 右键举盾弹反 · 弓+Shift鹰眼 · V切视角 · X换弓剑 · E拾换 · F齐射(%s) · C上帝视角 · F1净屏",
					"LMB Slash/Hold Heavy · RMB Parry · Bow+Shift Zoom · V Cam · X Weapon · E Loot · F Volley(%s) · C FreeCam · F1 Clean"
				) % v_cd
			else:
				var o_cd := GameSettings.t("就绪", "RDY") if director.oil_cd <= 0.05 else "%ds" % ceili(director.oil_cd)
				tips_lbl.text = GameSettings.t(
					"左键轻斩/长按重劈 · 右键弹反 · 弓+Shift鹰眼 · X换弓剑 · F齐射(%s) · G滚油(%s) · C上帝观战 · F1净屏",
					"LMB Slash/Heavy · RMB Parry · Bow+Shift Zoom · X Weapon · F Volley(%s) · G Oil(%s) · C FreeCam · F1 Clean"
				) % [v_cd, o_cd]

	toast_lbl.visible = director.status_toast_t > 0.05
	if toast_lbl.visible:
		toast_lbl.text = director.status_toast

	for i in range(kill_feed_lbls.size()):
		var kl := kill_feed_lbls[i]
		if i < director.kill_feed.size():
			var kf: Dictionary = director.kill_feed[i]
			var a := clampf(float(kf["timer"]) / 1.2, 0.0, 1.0)
			var c: Color = kf["color"]
			c.a = a
			kl.text = String(kf["text"])
			kl.add_theme_color_override("font_color", c)
			kl.visible = true
		else:
			kl.visible = false

	var show_tgt := (last_target_timer > 0.05 and last_target_unit != null and is_instance_valid(last_target_unit))
	target_panel.visible = show_tgt
	if show_tgt:
		var ts := last_target_unit.soldier
		var ratio := clampf(ts.hp / maxf(1.0, ts.max_hp), 0.0, 1.0)
		target_hp_fill.size.x = 294.0 * ratio
		var burn_s := GameSettings.t(" 🔥灼烧", " [BURN]") if ts.burn_timer > 0.05 else ""
		var dead_s := GameSettings.t(" · 已斩杀", " · SLAIN") if last_target_unit.dead else ""
		target_lbl.text = "%s · %d / %d%s%s" % [last_target_unit.display_name, int(ts.hp), int(ts.max_hp), burn_s, dead_s]

	var gear_lbl := (GameSettings.t("🏹%s %d/%d", "%s %d/%d") % [player.bow_name, player.arrows_left, player.max_arrows]) if player.soldier.weapon_stance == "bow" else (GameSettings.t("🛡%s · 箭%d", "%s · Arr %d") % [player.sword_name, player.arrows_left])
	vitals_lbl.text = GameSettings.t("%s  血%d  体%d", "%s  HP %d  ST %d") % [gear_lbl, int(player.hp), int(player.stamina)]
	hp_fill.size.x = 244.0 * clampf(player.hp / player.max_hp, 0.0, 1.0)
	stam_fill.size.x = 244.0 * clampf(player.stamina / player.max_stamina, 0.0, 1.0)
	if player._stamina_warn_t > 0.02:
		var pulse_w := 0.5 + 0.5 * sin(sim_time * 38.0)
		stam_fill.color = Color(0.22, 0.66, 0.30, 0.96).lerp(Color(1.0, 0.78, 0.24, 0.98), pulse_w)
	else:
		stam_fill.color = Color(0.28, 0.78, 0.82, 0.96) if player.eagle_eye_active else Color(0.22, 0.66, 0.30, 0.96)
	shield_fill.size.x = 244.0 * clampf(player.soldier.shield_hp / maxf(1.0, player.soldier.max_shield_hp), 0.0, 1.0)

func _exit_tree() -> void:
	if director:
		for u in director.units:
			if is_instance_valid(u):
				u.cleanup_before_free()
	wall_flames.clear()
	BenchmarkSoldier.detach_materials(self)
	BenchmarkSoldier.clear_shared_caches()
