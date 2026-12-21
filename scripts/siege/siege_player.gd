extends CharacterBody3D
class_name SiegePlayer

const CombatAction := preload("res://scripts/combat_action.gd")
const BowAction := preload("res://scripts/bow_action.gd")

## Modular Skyrim-Grade Player Controller for NordSiege (Genuine Jolt CharacterBody3D + 1P/3P!).
## Owns Jolt physics capsule, universal wall/stair/ladder/door collision, 3P spring-arm camera,
## stamina, delayed-apex melee hit detection, shield blocking/parrying, bow charging & Hit-Stop.

var world: WorldBuilder
var pbr: PBRMaterials
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire

var cam: Camera3D
var soldier: BenchmarkSoldier
var fp_rig: NordFPRig
var _col_shape: CollisionShape3D
var _was_on_floor: bool = true

var cam_mode: String = "fp" # "fp" | "tp"
var tp_dist: float = 2.35
var _cur_tp_dist: float = 2.35
var yaw: float = PI         # Facing +Z out over the siege valley!
var pitch: float = -0.14
var mouse_captured: bool = false
var fire_arrows_on: bool = true

var hp: float = 220.0
var max_hp: float = 220.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var dead: bool = false
var downed: bool = false
var spectate_wall_cam: bool = false
var _spectate_cam_snapped: bool = false
var bleedout_t: float = 0.0
const MAX_BLEEDOUT := 30.0
var revive_progress: float = 0.0
var revive_source: String = ""
var is_actively_reviving: bool = false
var _ally_revive_active_t: float = 0.0
var _invuln_t: float = 0.0
var revive_count: int = 0
var _regen_delay: float = 0.0
var _stamina_delay: float = 0.0

# Mount & Blade Simple Quiver & Battlefield Gear Swap State (zero bloated RPG menus!)
var arrows_left: int = 24
var max_arrows: int = 24
var sword_name: String = "铁壁制式钢剑"
var sword_dmg_light: float = 44.0
var sword_dmg_heavy: float = 78.0
var bow_name: String = "北方反曲战弓"
var bow_dmg_bonus: float = 0.0
var bow_draw_speed: float = 1.45
var shield_name: String = "铁边橡木盾"
var loot_pickups: int = 0
var on_empty_quiver: Callable

# Smooth 1P/3P combat animation, Skyrim locomotion, stair smoothing & feel state
var _h_vel := Vector3.ZERO
var _strafe_input: float = 0.0
var _strafe_roll: float = 0.0
var _coyote_t: float = 0.0
var _jump_buf_t: float = 0.0
var _stride_phase: float = 0.0
var _last_step_half: int = 0
var footstep_count: int = 0
var _smooth_eye_world_y: float = 0.0
var _eye_world_y_init: bool = false
var _walk: float = 0.0
var _fp_dip: float = 0.0
var _lag := Vector2.ZERO
var _release: float = 0.0
var _nock: float = 1.0
var _held: float = 0.0
var _hitstop_t: float = 0.0
var _cam_shake: float = 0.0
var _fov_punch: float = 0.0
var _hitmarker_t: float = 0.0
var _hitmarker_kill: bool = false
var _hitmarker_blocked := false
var _damage_flash: float = 0.0
var _parry_window: float = 0.0
var parry_count: int = 0
var hit_indicators: Array[Dictionary] = []

# Unified Combat Action State Machine (single source of truth for 1P/3P timing, contact & cancel!)
# Siege timed parry window is 240ms (vs 280ms training tolerance in CharacterGym).
const SIEGE_PARRY_WINDOW := 0.24
var combat_action := CombatAction.new()
var bow_action := BowAction.new()
var _melee_pending: bool = false
var _attack_cd: float = 0.0
# Skyrim Hold-LMB Power Attack, 180ms Combo Buffer, Forward Lunge & Stamina Exhaustion Feedback
var _lmb_held: bool = false
var _lmb_hold_t: float = 0.0
var _lmb_hold_upgraded: bool = false
var _attack_buf_t: float = 0.0
var _attack_buf_bash: bool = false
var _lunge_vel := Vector3.ZERO
var _lunge_t: float = 0.0
var _stamina_warn_t: float = 0.0
# Skyrim Archery Eagle Eye Steady-Aim Zoom & Full-Draw Lock-In Gleam
var eagle_eye_active: bool = false
var _eagle_eye_w: float = 0.0
var _full_draw_flash_t: float = 0.0
var _was_full_draw: bool = false
var _hit_flinch_rot := Vector3.ZERO

# Arrow shield sync (mirrors stuck 3P shield arrows onto 1P shield inner face!)
var _shield_copies: Array[Node3D] = []
var _copy_source: Node3D

# Callbacks injected by NordSiege coordinator
var on_fire_arrow: Callable
var on_melee_strike: Callable
var on_parry: Callable
var on_downed: Callable
var on_revived: Callable

const GRAVITY := 20.5
const JUMP_SPEED := 6.35

func setup(w: WorldBuilder, p: PBRMaterials, a: AudioManager, v: VFXManager, fx: NordFire) -> void:
	world = w
	pbr = p
	audio = a
	vfx = v
	fire_fx = fx

	# Genuine Jolt CharacterBody3D capsule colliding cleanly with ALL Layer-1 static world geometry!
	collision_layer = 4 # Living Characters layer (soft separation with units prevents ladder deadlocks)
	collision_mask = 1  # Static World layer (terrain, walls, parapets, stairs, ladders, closed gate, tents)
	floor_max_angle = deg_to_rad(52.0) # Natively climbs 42-45 deg siege ladders, oak stairs & watchtower ramps!
	floor_snap_length = 0.72
	floor_stop_on_slope = true
	floor_constant_speed = true
	wall_min_slide_angle = deg_to_rad(15.0)

	_col_shape = CollisionShape3D.new()
	_col_shape.name = "PlayerCapsule"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.89, 0.0)
	add_child(_col_shape)

	cam = Camera3D.new()
	cam.name = "PlayerCamera"
	cam.fov = 68.0
	cam.near = 0.032
	cam.far = 280.0
	cam.current = true
	add_child(cam)

	fp_rig = NordFPRig.new()
	fp_rig.build(pbr, fire_fx)
	fp_rig.scale = Vector3.ONE * NordFPRig.FP_VIEWMODEL_SCALE
	fp_rig.fire_arrows_on = fire_arrows_on
	fp_rig.apply_archetype_style("captain")
	cam.add_child(fp_rig)

	soldier = BenchmarkSoldier.new()
	soldier.external_physics = true
	soldier.fire_fx = fire_fx
	soldier.fire_arrows_enabled = fire_arrows_on
	soldier.allow_lethal = true
	add_child(soldier)
	soldier.setup(pbr, "captain")
	reset_on_wall()

func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_h_vel = Vector3.ZERO
	_was_on_floor = true
	_coyote_t = 0.11
	_jump_buf_t = 0.0
	_smooth_eye_world_y = pos.y + (0.68 if downed else 1.72)
	_eye_world_y_init = true
	if soldier:
		soldier.feet_pos = pos
		soldier.ground_y = pos.y
		soldier.snap_grounded_state()
		soldier.position = Vector3.ZERO

func reset_on_wall() -> void:
	dead = false
	downed = false
	spectate_wall_cam = false
	_spectate_cam_snapped = false
	bleedout_t = 0.0
	revive_progress = 0.0
	revive_source = ""
	is_actively_reviving = false
	_ally_revive_active_t = 0.0
	_invuln_t = 0.0
	revive_count = 0
	hp = max_hp
	stamina = max_stamina
	_regen_delay = 0.0
	_stamina_delay = 0.0
	_hitstop_t = 0.0
	_cam_shake = 0.0
	_fov_punch = 0.0
	_hitmarker_t = 0.0
	_damage_flash = 0.0
	_parry_window = 0.0
	parry_count = 0
	hit_indicators.clear()
	combat_action.cancel(true)
	_melee_pending = false
	_attack_cd = 0.0
	_lmb_held = false
	_lmb_hold_t = 0.0
	_lmb_hold_upgraded = false
	_attack_buf_t = 0.0
	_lunge_vel = Vector3.ZERO
	_lunge_t = 0.0
	_stamina_warn_t = 0.0
	eagle_eye_active = false
	_eagle_eye_w = 0.0
	_full_draw_flash_t = 0.0
	_was_full_draw = false
	_hit_flinch_rot = Vector3.ZERO
	max_arrows = 60 if GameSettings.is_arrow_storm() else 24
	arrows_left = max_arrows
	sword_name = GameSettings.t("铁壁制式钢剑", "Bastion Steel Sword")
	sword_dmg_light = 44.0
	sword_dmg_heavy = 78.0
	bow_name = GameSettings.t("北方反曲战弓", "Northern Recurve Bow")
	bow_dmg_bonus = 0.0
	bow_draw_speed = 1.45
	shield_name = GameSettings.t("铁边橡木盾", "Ironbound Oak Shield")
	loot_pickups = 0
	yaw = PI
	pitch = -0.14
	if _col_shape:
		_col_shape.disabled = false
	soldier.reset_full()
	soldier.external_physics = true
	soldier.hp = max_hp
	soldier.max_hp = max_hp
	soldier.max_shield_hp = 260.0
	soldier.shield_hp = 260.0
	soldier.allow_lethal = true
	soldier.facing_yaw = 0.0
	soldier.rotation.y = 0.0
	soldier.set_weapon_stance("shield")
	soldier.set_fire_arrows_enabled(fire_arrows_on)
	fp_rig.fire_arrows_on = fire_arrows_on
	bow_action.reset(arrows_left, true)
	teleport_to(Vector3(1.6, WorldBuilder.WALL_HEIGHT + 0.04, -2.0))
	set_cam_mode(GameSettings.default_cam)

func reset_bow_ready() -> void:
	bow_action.reset(arrows_left, true)
	if soldier:
		soldier.set_bow_draw(false, 0.0)
		soldier.bow_has_arrow = bow_action.show_arrow(arrows_left)
		soldier._bow_nock_t = bow_action.nock_progress

func refill_arrows(amount := 24) -> int:
	var before := arrows_left
	arrows_left = mini(max_arrows, arrows_left + amount)
	bow_action.on_refill(arrows_left)
	audio.play_2d("arrow_nock", -3.0, 1.08)
	return arrows_left - before

func equip_sword(new_name: String, light_dmg: float, heavy_dmg: float) -> void:
	sword_name = new_name
	sword_dmg_light = light_dmg
	sword_dmg_heavy = heavy_dmg
	loot_pickups += 1
	if soldier.weapon_stance != "shield":
		combat_action.cancel(true)
		soldier.set_weapon_stance("shield")
		fp_rig.set_stance("shield", soldier.can_use_shield())
	combat_action.start("equip_shield")
	audio.play_2d("sword_clash", -3.5, 1.18)

func equip_shield(new_name: String, new_hp: float) -> void:
	shield_name = new_name
	soldier.max_shield_hp = maxf(soldier.max_shield_hp, new_hp)
	soldier.shield_hp = new_hp
	if soldier.shield_node:
		soldier.shield_node.visible = true
	for a in soldier.stuck_shield_arrows:
		if is_instance_valid(a):
			a.queue_free()
	soldier.stuck_shield_arrows.clear()
	loot_pickups += 1
	fp_rig.set_stance(soldier.weapon_stance, true)
	audio.play_2d("shield_thunk", -2.5, 1.10)

func equip_bow(new_name: String, dmg_bonus: float, draw_spd: float, bonus_arrows := 12) -> void:
	bow_name = new_name
	bow_dmg_bonus = dmg_bonus
	bow_draw_speed = draw_spd
	arrows_left = mini(max_arrows, arrows_left + bonus_arrows)
	bow_action.on_refill(arrows_left)
	loot_pickups += 1
	audio.play_2d("bow_draw", -3.5, 1.12)

func heal_rations(hp_amt := 75.0, stam_amt := 45.0) -> void:
	hp = minf(max_hp, hp + hp_amt)
	soldier.hp = hp
	stamina = minf(max_stamina, stamina + stam_amt)
	loot_pickups += 1
	audio.play_2d("arrow_nock", -4.0, 0.88)

func set_cam_mode(cm: String) -> void:
	cam_mode = cm
	if cm == "fp":
		soldier.visible = false
		fp_rig.visible = (not dead and not downed)
		fp_rig.set_stance(soldier.weapon_stance, soldier.can_use_shield())
		fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), combat_action.active)
	else:
		soldier.visible = true
		fp_rig.visible = false

func toggle_perspective() -> void:
	set_cam_mode("tp" if cam_mode == "fp" else "fp")

func toggle_weapon() -> void:
	if dead or downed:
		return
	# Explicitly cancel any in-flight melee attack so swapped weapons NEVER produce ghost hits!
	var was_attack := combat_action.is_attack_active()
	combat_action.cancel(true)
	_melee_pending = false
	if was_attack:
		soldier.cancel_active_motion()
	var next_st := "bow" if soldier.weapon_stance == "shield" else "shield"
	if next_st == "bow":
		bow_action.on_enter_bow_stance(arrows_left)
	else:
		bow_action.on_leave_bow_stance()
	soldier.set_weapon_stance(next_st)
	soldier.bow_has_arrow = bow_action.show_arrow(arrows_left)
	soldier._bow_nock_t = bow_action.nock_progress
	fp_rig.set_stance(next_st, soldier.can_use_shield())
	combat_action.start("equip_bow" if next_st == "bow" else "equip_shield")
	fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
	if next_st == "shield":
		audio.play_2d("unsheathe_steel", -4.5, randf_range(0.96, 1.05))
	else:
		audio.play_2d("bow_equip", -4.0, randf_range(0.96, 1.05))

func toggle_fire_arrows() -> void:
	fire_arrows_on = not fire_arrows_on
	fp_rig.fire_arrows_on = fire_arrows_on
	soldier.set_fire_arrows_enabled(fire_arrows_on)

func ignite_fire_arrows_for_volley() -> bool:
	if fire_arrows_on:
		return false
	fire_arrows_on = true
	if fp_rig:
		fp_rig.fire_arrows_on = true
	if soldier:
		soldier.set_fire_arrows_enabled(true)
	return true

func get_aim_forward() -> Vector3:
	return (-cam.global_transform.basis.z).normalized()

func get_chest_pos() -> Vector3:
	return global_position + Vector3(0.0, 1.25, 0.0)

func handle_input(event: InputEvent) -> void:
	if dead:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mouse_captured or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			# Skyrim surgical bow-draw & Eagle Eye sensitivity softening (1.0x -> 0.80x full draw -> 0.54x Eagle Eye!)
			var aim_sens_mul := 1.0
			if soldier and soldier.weapon_stance == "bow" and soldier._smooth_draw > 0.05:
				aim_sens_mul = lerpf(1.0, 0.80, clampf(soldier._smooth_draw, 0.0, 1.0))
				aim_sens_mul = lerpf(aim_sens_mul, 0.54, _eagle_eye_w)
			var sens := 0.0028 * GameSettings.mouse_sensitivity * aim_sens_mul
			_lag = (_lag + mm.relative * (0.0022 * aim_sens_mul)).limit_length(0.18)
			yaw -= mm.relative.x * sens
			pitch = clampf(pitch - mm.relative.y * sens, -1.25, 0.95)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			# Skyrim Mouse-Wheel Zoom In: smoothly pull 3P closer or snap cleanly into 1P!
			if cam_mode == "tp":
				if tp_dist <= 2.45:
					set_cam_mode("fp")
				else:
					tp_dist = maxf(2.35, tp_dist - 0.65)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			# Skyrim Mouse-Wheel Zoom Out: 1P -> 3P right-shoulder, further scroll zooms out smoothly!
			if cam_mode == "fp":
				tp_dist = 2.35
				set_cam_mode("tp")
			else:
				tp_dist = minf(3.85, tp_dist + 0.55)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if downed:
				return
			if soldier.can_use_shield():
				if mb.pressed and not soldier.raising_shield:
					_parry_window = SIEGE_PARRY_WINDOW # 240ms Skyrim/M&B timed parry window!
					# Skyrim recovery-to-block cancel: after strike contact, RMB snaps shield up immediately!
					if combat_action.active and combat_action.can_block_cancel():
						combat_action.cancel(false)
						_melee_pending = false
						_attack_buf_t = 0.0
						soldier.cancel_active_motion()
				soldier.raising_shield = mb.pressed
			elif soldier.weapon_stance == "shield":
				# Broken shield cannot be raised!
				soldier.raising_shield = false
			elif soldier.weapon_stance == "bow" and mb.pressed and bow_action.is_drawing():
				# Classic Skyrim/M&B Right-Click cancels a drawn bow safely without wasting an arrow!
				if bow_action.cancel_draw(arrows_left):
					soldier.set_bow_draw(false, 0.0)
					_held = 0.0
					audio.play_2d("arrow_nock", -9.0, 0.82)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if downed:
				return
			if mb.pressed:
				if not mouse_captured and DisplayServer.get_name() != "headless":
					mouse_captured = true
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				_lmb_held = true
				_lmb_hold_t = 0.0
				_lmb_hold_upgraded = false
				_handle_primary_press()
			else:
				_lmb_held = false
				_lmb_hold_t = 0.0
				_lmb_hold_upgraded = false
				_handle_primary_release()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("siege_cam"):
			toggle_perspective()
		elif event.is_action_pressed("siege_weapon"):
			toggle_weapon()
		elif event.is_action_pressed("siege_fire"):
			toggle_fire_arrows()
		elif event.is_action_pressed("siege_jump"):
			if not downed:
				# Responsive 110ms jump input buffer (fires immediately on Frame 1 or upon touchdown!)
				_jump_buf_t = 0.12
		elif event.keycode == KEY_TAB:
			mouse_captured = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _handle_primary_press() -> void:
	if soldier.weapon_stance == "bow":
		var bres := bow_action.press_draw(arrows_left)
		if bool(bres["empty_click"]):
			audio.play_2d("knock", -6.0, 1.35)
			if on_empty_quiver.is_valid():
				on_empty_quiver.call()
			return
		if bool(bres["started_draw"]):
			soldier.set_bow_draw(true, bow_action.draw_charge)
			audio.play_2d("arrow_nock", -7.0, 1.0)
			audio.play_2d("bow_draw", -5.5, 1.0)
		return
	if not combat_action.can_start_attack():
		# Skyrim 180ms responsive melee combo buffer (early LMB clicks chain fluidly instead of getting dropped!)
		_attack_buf_t = 0.18
		_attack_buf_bash = (soldier.raising_shield and soldier.can_use_shield())
		return
	_start_melee_attack(soldier.raising_shield and soldier.can_use_shield())

func _apply_attack_lunge(speed: float, dur: float) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	_lunge_vel = fwd * speed
	_lunge_t = dur

func _start_melee_attack(want_bash: bool) -> void:
	_attack_buf_t = 0.0
	_lmb_hold_t = 0.0
	_lmb_hold_upgraded = false
	if want_bash and soldier.can_use_shield():
		if stamina < 16.0:
			_stamina_warn_t = 0.45
			audio.play_2d("stamina_low", -6.0, 1.0, 0.05, 320)
			return
		stamina -= 16.0
		_stamina_delay = 0.9
		var sp := combat_action.start("bash")
		_melee_pending = true
		_apply_attack_lunge(1.85, 0.12)
		soldier.trigger_action_clip(String(sp["tp_clip"]), float(sp["tp_rate"]))
		fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
		audio.play_2d("shield_thunk", -2.0, 0.84)
		audio.call_out("push", get_chest_pos(), 0.96)
	else:
		# Broken/absent shield falls back cleanly to sword strike (never shieldless bash!)
		if not soldier.can_use_shield():
			soldier.raising_shield = false
		var is_spr := Input.is_action_pressed("siege_sprint")
		var is_hvy := is_spr and stamina >= 24.0
		if is_spr and not is_hvy:
			_stamina_warn_t = 0.40
			audio.play_2d("stamina_low", -6.5, 1.0, 0.05, 320)
		stamina = maxf(0.0, stamina - (24.0 if is_hvy else 10.0))
		_stamina_delay = 0.85 if is_hvy else 0.55
		var kind := "heavy" if is_hvy else ("sprint_slash" if is_spr else combat_action.next_light_combo_kind())
		var sp := combat_action.start(kind)
		_melee_pending = true
		if is_hvy:
			_apply_attack_lunge(4.35, 0.24)
			audio.call_out("push", get_chest_pos(), 0.92)
		elif kind == "sprint_slash":
			_apply_attack_lunge(2.50, 0.14)
		soldier.trigger_action_clip(String(sp["tp_clip"]), float(sp["tp_rate"]))
		fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)

func _compute_arrow_aim_point(cam_pos: Vector3, cam_fwd: Vector3) -> Vector3:
	# Raycast BOTH static world (Layer 1) AND living units (Layer 4) so close targets converge dead-on!
	var w3d := get_world_3d()
	var aim_dist := 36.0
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(cam_pos + cam_fwd * 1.15, cam_pos + cam_fwd * 120.0, 1 | 4)
		q.exclude = [get_rid()]
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hd := cam_pos.distance_to(hit["position"] as Vector3)
			aim_dist = clampf(hd, 3.5, 95.0)
	return cam_pos + cam_fwd * aim_dist

func _handle_primary_release() -> void:
	if soldier.weapon_stance == "bow":
		var rres := bow_action.release_draw(arrows_left)
		if not bool(rres["fired"]):
			return
		var charge := float(rres["charge"])
		arrows_left = maxi(0, arrows_left - 1)
		soldier.trigger_bow_release()
		soldier.bow_has_arrow = false
		_release = bow_action.get_release_pulse()
		_nock = 0.0
		_cam_shake = maxf(_cam_shake, 0.008)
		_fov_punch = minf(_fov_punch, -1.1)
		var cam_pos := cam.global_position
		var cam_fwd := get_aim_forward()
		var cam_right := cam.global_transform.basis.x.normalized()
		var cam_up := cam.global_transform.basis.y.normalized()
		var aim_pt := _compute_arrow_aim_point(cam_pos, cam_fwd)
		# Zero horizontal parallax in 1P (dead-center optical axis) + tight shoulder convergence in 3P!
		var orig := (cam_pos + cam_fwd * 0.50 - cam_up * 0.014) if cam_mode == "fp" else (global_position + Vector3(0.0, 1.58, 0.0) + cam_right * 0.22 + cam_fwd * 0.65)
		var d_vec := aim_pt - orig
		var aim_d := maxf(1.5, d_vec.length())
		var launch_dir := d_vec / aim_d
		# Exact world-UP gravity zeroing up to 28m (0.000m hit error at all distances 2.5..28m, level or steep downward, any draw charge!)
		var spd := lerpf(38.0, 76.0, clampf(charge, 0.20, 1.0))
		var zero_dist := clampf(aim_d, 2.5, 28.0)
		var zero_t := zero_dist / maxf(24.0, spd)
		var zero_up := Vector3.UP * (0.5 * SiegeArrows.GRAVITY * zero_t)
		var dmg := roundf(lerpf(36.0, 86.0, clampf(charge, 0.18, 1.0)) + bow_dmg_bonus)
		if on_fire_arrow.is_valid():
			on_fire_arrow.call(orig, launch_dir * spd + zero_up, dmg, fire_arrows_on)
		if audio.has_method("play_arrow_release"):
			audio.play_arrow_release(global_position, true)
		else:
			audio.play_2d("bow_release", -2.0, randf_range(0.96, 1.06))

func notify_hit(killed: bool, is_heavy: bool, is_bash: bool, blocked := false) -> void:
	_hitmarker_blocked = blocked and not killed
	_hitmarker_t = 0.28 if killed else 0.22
	_hitmarker_kill = killed
	_hitstop_t = 0.048 if (is_heavy or killed) else (0.036 if is_bash else 0.028)
	_cam_shake = maxf(_cam_shake, 0.024 if is_heavy else (0.018 if is_bash else 0.012))
	_fov_punch = minf(_fov_punch, -2.6 if (is_heavy or killed) else (-1.8 if is_bash else -1.0))

func trigger_timed_parry_guard() -> void:
	if soldier.can_use_shield():
		soldier.raising_shield = true
		_parry_window = SIEGE_PARRY_WINDOW

func release_all_held_inputs() -> void:
	# Clears any held mouse/guard/bow-draw/combo-buffer state cleanly on Pause, Window Focus Loss, Downed or Battle End!
	_parry_window = 0.0
	_lmb_held = false
	_lmb_hold_t = 0.0
	_lmb_hold_upgraded = false
	_attack_buf_t = 0.0
	_lunge_t = 0.0
	_lunge_vel = Vector3.ZERO
	eagle_eye_active = false
	_eagle_eye_w = 0.0
	if soldier:
		soldier.raising_shield = false
		soldier.set_bow_draw(false, 0.0)
	bow_action.cancel_draw(arrows_left)

func respawn_in_courtyard() -> void:
	# Heroic Phase 2 Respawn at the Inner Courtyard Royal Keep Banner after the outer battlements fall!
	dead = false
	downed = false
	spectate_wall_cam = false
	_spectate_cam_snapped = false
	bleedout_t = 0.0
	revive_progress = 0.0
	revive_source = ""
	is_actively_reviving = false
	_ally_revive_active_t = 0.0
	_invuln_t = 3.0
	hp = max_hp
	stamina = max_stamina
	_regen_delay = 0.0
	_stamina_delay = 0.0
	_damage_flash = 0.0
	_parry_window = 0.0
	hit_indicators.clear()
	combat_action.cancel(true)
	release_all_held_inputs()
	_melee_pending = false
	_attack_cd = 0.0
	max_arrows = 60 if GameSettings.is_arrow_storm() else 24
	arrows_left = max_arrows
	yaw = 0.0
	pitch = -0.04
	if _col_shape:
		_col_shape.disabled = false
	soldier.reset_full()
	soldier.external_physics = true
	soldier.hp = max_hp
	soldier.max_hp = max_hp
	soldier.shield_hp = soldier.max_shield_hp
	soldier.allow_lethal = true
	soldier.downed_pose = false
	soldier.facing_yaw = PI
	soldier.rotation.y = PI
	soldier.set_weapon_stance("shield")
	soldier.set_fire_arrows_enabled(fire_arrows_on)
	fp_rig.fire_arrows_on = fire_arrows_on
	bow_action.reset(arrows_left, true)
	teleport_to(Vector3(0.0, 0.1, -8.2))
	set_cam_mode(cam_mode)

func _enter_downed_state() -> void:
	if downed or dead:
		return
	downed = true
	hp = 0.0
	soldier.hp = 0.0
	bleedout_t = MAX_BLEEDOUT
	revive_progress = 0.0
	revive_source = ""
	is_actively_reviving = false
	_ally_revive_active_t = 0.0
	combat_action.cancel(true)
	release_all_held_inputs()
	_melee_pending = false
	soldier.downed_pose = true
	soldier.cancel_active_motion()
	fp_rig.visible = false
	audio.call_out("hurt", get_chest_pos(), 0.78)
	if on_downed.is_valid():
		on_downed.call()

func advance_ally_revive(dt: float, ally_name: String) -> void:
	if not downed or dead:
		return
	_ally_revive_active_t = 0.28
	is_actively_reviving = true
	revive_source = ally_name
	revive_progress = minf(1.0, revive_progress + dt / 3.0)
	if revive_progress >= 1.0:
		revive_from_downed(ally_name, 0.65)

func revive_from_downed(source_label: String, hp_ratio := 0.65) -> void:
	if not downed or dead:
		return
	downed = false
	bleedout_t = 0.0
	revive_progress = 0.0
	revive_source = ""
	is_actively_reviving = false
	_ally_revive_active_t = 0.0
	_invuln_t = 2.2
	revive_count += 1
	hp = roundf(max_hp * clampf(hp_ratio, 0.35, 1.0))
	soldier.hp = hp
	soldier.downed_pose = false
	stamina = maxf(stamina, max_stamina * 0.65)
	_regen_delay = 1.5
	soldier.position = Vector3.ZERO
	if soldier.model_root:
		soldier.model_root.rotation = Vector3.ZERO
	soldier.set_weapon_stance(soldier.weapon_stance)
	set_cam_mode(cam_mode)
	audio.play_2d("warhorn", -4.5, 1.12)
	if on_revived.is_valid():
		on_revived.call(source_label)

func receive_damage(raw_dmg: float, hit_vel: Vector3, is_arrow: bool, is_fire: bool, arrow_ps: PackedScene = null, attacker = null) -> Dictionary:
	if dead or downed or _invuln_t > 0.0:
		return {"blocked": false, "parried": false, "dmg": 0.0}
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var incoming := Vector3(-hit_vel.x, 0.0, -hit_vel.z).normalized() if hit_vel.length_squared() > 0.01 else fwd
	var front_dot := fwd.dot(incoming)
	var blocked := (soldier.can_use_shield() and soldier.raising_shield and front_dot > 0.25)
	if blocked:
		if not is_arrow and _parry_window > 0.0:
			_parry_window = 0.0
			parry_count += 1
			_hitstop_t = 0.055
			_cam_shake = maxf(_cam_shake, 0.020)
			_fov_punch = minf(_fov_punch, -3.2)
			_hitmarker_t = 0.26
			_hitmarker_kill = false
			_hitmarker_blocked = true
			combat_action.start("parry")
			if audio.has_method("play_melee_clash"):
				audio.play_melee_clash(get_chest_pos(), true, true, false)
			else:
				audio.play_2d("sword_clash", -0.8, randf_range(1.12, 1.24))
				audio.play_2d("parry_ring", -1.8, randf_range(0.97, 1.05))
			if attacker != null and is_instance_valid(attacker) and attacker.has_method("apply_parry_stagger"):
				attacker.apply_parry_stagger()
			if on_parry.is_valid():
				on_parry.call(attacker)
			return {"blocked": true, "parried": true, "dmg": 0.0}
		var mit := roundf(raw_dmg * 0.15)
		var sh_cost := raw_dmg * 0.55
		soldier.shield_hp = maxf(0.0, soldier.shield_hp - sh_cost)
		stamina = maxf(0.0, stamina - 10.0)
		_stamina_delay = 0.8
		hp = maxf(1.0, hp - mit)
		_cam_shake = maxf(_cam_shake, 0.016)
		if soldier.shield_hp <= 0.0:
			soldier.raising_shield = false
			if combat_action.is_bash:
				combat_action.cancel(false)
			fp_rig.set_stance(soldier.weapon_stance, false)
		elif not combat_action.is_attack_active():
			combat_action.start("block_hit")
		if is_arrow and arrow_ps and soldier.shield_node and soldier.shield_hp > 0.0:
			var pt := Vector3(randf_range(-0.22, 0.22), randf_range(-0.22, 0.22), 0.0)
			soldier.place_shield_mark(pt, arrow_ps, is_fire)
		if is_arrow:
			if audio.has_method("play_player_arrow_struck"):
				audio.play_player_arrow_struck(true)
			else:
				audio.play_2d("shield_thunk", -0.8, randf_range(0.88, 1.08))
		elif audio.has_method("play_melee_clash"):
			audio.play_melee_clash(get_chest_pos(), true, false, true)
		else:
			audio.play_2d("sword_clash", -1.5, randf_range(0.88, 1.08))
		return {"blocked": true, "parried": false, "dmg": mit}
	hit_indicators.append({"dir": incoming, "timer": 0.90, "max_t": 0.90})
	if hit_indicators.size() > 6:
		hit_indicators.pop_front()
	var final_dmg := raw_dmg + (14.0 if is_fire else 0.0)
	hp = maxf(0.0, hp - final_dmg)
	soldier.hp = hp
	_regen_delay = 4.5
	_damage_flash = minf(1.0, _damage_flash + 0.65)
	_cam_shake = maxf(_cam_shake, 0.028)
	# Skyrim directional camera hit-flinch (hit from left kicks roll right, front hit pitches chin up!)
	var rgt_v := Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()
	var side_dot := rgt_v.dot(incoming)
	var flinch_mag := clampf(final_dmg / 45.0, 0.45, 1.15)
	_hit_flinch_rot += Vector3(0.052 * clampf(front_dot, -0.5, 1.0), -0.022 * side_dot, 0.068 * side_dot) * flinch_mag
	_hit_flinch_rot = Vector3(clampf(_hit_flinch_rot.x, -0.09, 0.11), clampf(_hit_flinch_rot.y, -0.06, 0.06), clampf(_hit_flinch_rot.z, -0.11, 0.11))
	var interrupt_thresh := 42.0 if combat_action.is_heavy else 24.0
	var attack_interrupted := false
	if not is_arrow and final_dmg >= interrupt_thresh and combat_action.is_attack_active() and not combat_action.hit_consumed:
		combat_action.cancel(false)
		_melee_pending = false
		soldier.cancel_active_motion()
		attack_interrupted = true
	# Only play full-body 3P stagger (reel) when idle or when the attack WAS interrupted — never contradict an uninterrupted strike!
	if attack_interrupted or not combat_action.is_attack_active():
		soldier.trigger_stagger(false)
	else:
		soldier._impact_recoil = maxf(soldier._impact_recoil, 0.16)
		soldier._impact_lean = 0.06
	if is_arrow:
		if audio.has_method("play_player_arrow_struck"):
			audio.play_player_arrow_struck(false)
		else:
			audio.play_2d("flesh_hit", -0.8, randf_range(0.92, 1.05))
	elif audio.has_method("play_melee_hit"):
		audio.play_melee_hit(get_chest_pos(), true, final_dmg >= 35.0)
	else:
		audio.play_2d("flesh_hit", -1.5, randf_range(0.92, 1.05))
	if hp <= 0.0:
		_enter_downed_state()
	return {"blocked": false, "parried": false, "dmg": final_dmg}

func compute_time_scale(ui_dt: float) -> float:
	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - ui_dt)
		return 0.09
	return 1.0

func step(dt: float, ui_dt: float, sim_time: float, allow_input := true, override_input := Vector2.ZERO, force_self_revive := false) -> void:
	_hitmarker_t = maxf(0.0, _hitmarker_t - ui_dt)
	_cam_shake = maxf(0.0, _cam_shake - ui_dt * 0.14)
	_fov_punch = lerpf(_fov_punch, 0.0, minf(1.0, ui_dt * 15.0))
	_damage_flash = maxf(0.0, _damage_flash - ui_dt * 1.8)
	_parry_window = maxf(0.0, _parry_window - ui_dt)
	_invuln_t = maxf(0.0, _invuln_t - ui_dt)
	_ally_revive_active_t = maxf(0.0, _ally_revive_active_t - dt)
	for i in range(hit_indicators.size() - 1, -1, -1):
		hit_indicators[i]["timer"] = float(hit_indicators[i]["timer"]) - ui_dt
		if float(hit_indicators[i]["timer"]) <= 0.0:
			hit_indicators.remove_at(i)
	_attack_cd = maxf(0.0, _attack_cd - dt)
	_stamina_warn_t = maxf(0.0, _stamina_warn_t - ui_dt)
	_full_draw_flash_t = maxf(0.0, _full_draw_flash_t - ui_dt)
	_hit_flinch_rot = _hit_flinch_rot.lerp(Vector3.ZERO, 1.0 - exp(-ui_dt * 11.5))
	_lag = _lag.lerp(Vector2.ZERO, 1.0 - exp(-dt * 13.0))

	# Skyrim Native Hold-LMB Power Attack upgrade + 180ms Combo Buffer!
	if not dead and not downed and soldier.weapon_stance != "bow":
		if _lmb_held and not _lmb_hold_upgraded and combat_action.can_upgrade_to_heavy():
			_lmb_hold_t += dt
			if _lmb_hold_t >= 0.175:
				_lmb_hold_upgraded = true
				if stamina >= 14.0:
					stamina = maxf(0.0, stamina - 14.0)
					_stamina_delay = 0.90
					var hsp := combat_action.upgrade_to_heavy()
					if not hsp.is_empty():
						_apply_attack_lunge(4.35, 0.24)
						soldier.trigger_action_clip(String(hsp["tp_clip"]), float(hsp["tp_rate"]))
						fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), true)
						audio.call_out("push", get_chest_pos(), 0.90)
				else:
					_stamina_warn_t = 0.45
					audio.play_2d("stamina_low", -6.0, 1.0, 0.05, 320)
		if _attack_buf_t > 0.0:
			_attack_buf_t = maxf(0.0, _attack_buf_t - dt)
			if combat_action.can_start_attack():
				var want_b := _attack_buf_bash and soldier.raising_shield and soldier.can_use_shield()
				_start_melee_attack(want_b)
	else:
		_attack_buf_t = 0.0
	var bev := bow_action.step(dt, arrows_left, bow_draw_speed, not dead and not downed and soldier.weapon_stance == "bow")
	if bool(bev["nock_click"]):
		audio.play_2d("arrow_nock", -9.0, randf_range(0.96, 1.05))
	if bool(bev["started_draw"]):
		audio.play_2d("arrow_nock", -7.0, 1.0)
		audio.play_2d("bow_draw", -5.5, 1.0)
	if bool(bev["strain_peak"]):
		audio.play_2d("bow_strain", -8.0, 1.0)
	_release = bow_action.get_release_pulse()
	_nock = bow_action.nock_progress
	_held = bow_action.hold_time
	soldier.bow_has_arrow = bow_action.show_arrow(arrows_left)
	soldier._bow_nock_t = bow_action.nock_progress
	if soldier.weapon_stance == "bow":
		soldier.set_bow_draw(bow_action.is_drawing(), bow_action.draw_charge)
		var is_full_d := bow_action.is_drawing() and bow_action.draw_charge >= 0.96
		if is_full_d and not _was_full_draw:
			_full_draw_flash_t = 0.24
		_was_full_draw = is_full_d
		# Skyrim "Eagle Eye" Steady-Aim Zoom: hold Shift while drawing bow (zooms FOV 56->41.5 deg, damps sway 76%!)
		var can_eagle := (not dead and not downed and allow_input and bow_action.is_drawing() and bow_action.draw_charge >= 0.35 and Input.is_action_pressed("siege_sprint"))
		if can_eagle and (stamina > (3.0 if eagle_eye_active else 8.0)):
			if not eagle_eye_active:
				audio.play_2d("eagle_breath", -8.5, randf_range(0.96, 1.04), 0.03, 400)
			eagle_eye_active = true
			stamina = maxf(0.0, stamina - dt * 13.5)
			_stamina_delay = 0.65
		else:
			if can_eagle and not eagle_eye_active and stamina <= 8.0:
				_stamina_warn_t = 0.40
			eagle_eye_active = false
	else:
		_was_full_draw = false
		eagle_eye_active = false
	_eagle_eye_w = lerpf(_eagle_eye_w, 1.0 if eagle_eye_active else 0.0, 1.0 - exp(-ui_dt * 15.5))

	if downed and not dead:
		var holding_self := force_self_revive or (allow_input and Input.is_action_pressed("siege_interact"))
		is_actively_reviving = (_ally_revive_active_t > 0.0) or holding_self
		if _ally_revive_active_t > 0.0:
			pass # Ally rescue pauses bleedout and advances revive_progress!
		elif holding_self:
			revive_source = GameSettings.t("紧急绷带自救", "Field Bandage")
			revive_progress = minf(1.0, revive_progress + dt / 4.5)
			if revive_progress >= 1.0:
				revive_from_downed(GameSettings.t("紧急自救", "Self-Revive"), 0.50)
		else:
			revive_progress = maxf(0.0, revive_progress - dt * 0.45)
			if revive_progress <= 0.01:
				revive_source = ""
			bleedout_t = maxf(0.0, bleedout_t - dt)
			if bleedout_t <= 0.0:
				downed = false
				is_actively_reviving = false
				dead = true
				soldier.dead = true
				audio.call_out("cry", get_chest_pos(), 0.82)
	else:
		is_actively_reviving = false
	if not downed and not dead:
		if _stamina_delay > 0.0:
			_stamina_delay -= dt
		else:
			stamina = minf(max_stamina, stamina + dt * (11.0 if soldier.raising_shield else 24.0))
		if _regen_delay > 0.0:
			_regen_delay -= dt
		elif hp < max_hp:
			hp = minf(max_hp, hp + dt * 5.0)
			soldier.hp = hp

	var move_mode := "idle"
	var desired_h_vel := Vector3.ZERO
	var sprinting := false
	var raw_strafe := 0.0
	if not dead and allow_input and dt > 0.0:
		var ax := override_input if override_input.length_squared() > 0.001 else Input.get_vector("siege_left", "siege_right", "siege_back", "siege_forward")
		if ax.length_squared() > 0.01:
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var rgt := Vector3(cos(yaw), 0.0, -sin(yaw))
			var dir := (fwd * ax.y + rgt * ax.x).normalized()
			raw_strafe = clampf(ax.x, -1.0, 1.0)
			if downed:
				# Wounded crawl toward nearby medkit/rations pack or Blue allies!
				move_mode = "walk"
				desired_h_vel = dir * 1.70
			else:
				# Authentic Skyrim directional sprint: only forward-ish travel sprints (no backward sprinting!)
				var forward_intent := ax.y > 0.15
				sprinting = forward_intent and Input.is_action_pressed("siege_sprint") and not soldier.raising_shield and not soldier._bow_drawing and stamina > 4.0
				if sprinting:
					stamina = maxf(0.0, stamina - dt * 12.0)
					_stamina_delay = 0.5
				# Grounded Skyrim directional speed weighting: Forward 100%, Strafe 88%, Backpedal 76%!
				var ax_n := ax.normalized()
				var dir_mul := 1.0
				if ax_n.y < 0.0:
					dir_mul = lerpf(0.88, 0.76, -ax_n.y)
				else:
					dir_mul = lerpf(0.88, 1.00, ax_n.y)
				var base_spd := 4.65 if sprinting else (2.35 if (soldier.raising_shield or soldier._bow_drawing) else 3.55)
				move_mode = "sprint" if sprinting else "run"
				desired_h_vel = dir * (base_spd * dir_mul)

	# Weighty Skyrim horizontal inertia: responsive ground acceleration, crisp stop, gentle air steering!
	_strafe_input = lerpf(_strafe_input, raw_strafe, minf(1.0, dt * 11.0))
	var grounded_now := is_on_floor()
	if grounded_now:
		_coyote_t = 0.11
	else:
		_coyote_t = maxf(0.0, _coyote_t - dt)
	if _jump_buf_t > 0.0:
		_jump_buf_t = maxf(0.0, _jump_buf_t - dt)

	var accel_rate := (15.5 if desired_h_vel.length_squared() > 0.01 else 18.5) if grounded_now else 4.8
	_h_vel = _h_vel.lerp(desired_h_vel, 1.0 - exp(-dt * accel_rate))
	if desired_h_vel.length_squared() < 0.001 and _h_vel.length_squared() < 0.004:
		_h_vel = Vector3.ZERO

	# Frame-1 Skyrim instant jump with coyote time & jump buffer (eliminates 233ms 3P takeoff delay!)
	var just_jumped := false
	if not dead and not downed and _jump_buf_t > 0.0 and (_coyote_t > 0.0 or grounded_now) and stamina >= 12.0:
		_jump_buf_t = 0.0
		_coyote_t = 0.0
		stamina -= 12.0
		_stamina_delay = 0.65
		velocity.y = JUMP_SPEED
		_was_on_floor = false
		grounded_now = false
		just_jumped = true
		soldier.trigger_instant_jump(JUMP_SPEED)
		audio.play_2d("step_stone", -9.5, 0.86, 0.05, 40)
	elif soldier.jump_launch_pending:
		soldier.jump_launch_pending = false
		velocity.y = JUMP_SPEED
		_was_on_floor = false
		grounded_now = false
		just_jumped = true

	if grounded_now and velocity.y <= 0.0:
		# Firm downward slope stickiness keeps player smoothly glued down 42-deg inner oak stairs without airborne pop!
		velocity.y = -2.6 if _h_vel.length_squared() > 0.2 else -0.45
	else:
		velocity.y = maxf(-28.0, velocity.y - GRAVITY * dt)
	# Forward attack lunge impulse (Skyrim Power Attack / Sprint Slash / Shield Bash forward step-in!)
	var eff_h_vel := _h_vel
	if _lunge_t > 0.0 and not dead and not downed:
		var lu := clampf(_lunge_t / 0.24, 0.0, 1.0)
		eff_h_vel += _lunge_vel * lu
		_lunge_t = maxf(0.0, _lunge_t - dt)
	velocity.x = eff_h_vel.x
	velocity.z = eff_h_vel.z

	# Genuine Jolt CharacterBody3D swept-capsule collision against ALL Layer-1 world colliders!
	var prev_pos := global_position
	var was_floor_before := _was_on_floor
	var pre_vy := velocity.y
	var glued_to_stair := false
	if dt > 0.00001:
		var move_dt := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
		var ts := clampf(dt / maxf(move_dt, 0.0001), 0.01, 2.0)
		var saved_v := velocity
		velocity = saved_v * ts
		move_and_slide()
		if was_floor_before and not is_on_floor() and not just_jumped and saved_v.y <= 0.1:
			velocity.y = 0.0
			apply_floor_snap()
			# Down-slope Skyrim stair glue: if stepping over a convex oak-stair lip (<0.56m above a walkable ramp), stay smoothly grounded!
			if not is_on_floor() and get_world_3d() != null:
				var st_hit := WorldNavigation.raycast_world(get_world_3d(), global_position + Vector3(0.0, 0.14, 0.0), global_position - Vector3(0.0, 0.60, 0.0))
				if not st_hit.is_empty():
					var sn: Vector3 = st_hit["normal"]
					var sy: float = (st_hit["position"] as Vector3).y
					var gap_y := global_position.y - sy
					if sn.y >= 0.60 and gap_y >= -0.05 and gap_y <= 0.56:
						global_position.y = sy + 0.005
						velocity.y = 0.0
						glued_to_stair = true
		if is_on_floor() or glued_to_stair:
			velocity.y = 0.0
		elif ts > 0.01:
			velocity.y = velocity.y / ts

	var now_floor := is_on_floor() or glued_to_stair
	_was_on_floor = now_floor

	# Grounded landing thud audio + subtle 1P arm compression jolt!
	if now_floor and not was_floor_before and pre_vy < -2.4:
		var impact_u := clampf((-pre_vy - 2.4) / 7.5, 0.22, 1.0)
		if fp_rig:
			fp_rig.trigger_landing_jolt(impact_u)
		audio.play_2d("step_land", lerpf(-10.5, -3.5, impact_u), lerpf(1.08, 0.88, impact_u), 0.06, 120)

	# Distance-coupled Skyrim stride cadence & synced 1P stone footstep audio (silent when blocked by wall!)
	var actual_hspd := Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length() / maxf(dt, 0.0001)
	if now_floor and not dead and not downed and actual_hspd > 0.45:
		var step_gain := 2.28 if sprinting else 2.52
		_stride_phase += actual_hspd * dt * step_gain
		var half_idx := int(floor(_stride_phase / PI))
		if half_idx != _last_step_half:
			_last_step_half = half_idx
			footstep_count += 1
			var step_db := -7.0 if sprinting else (-13.5 if (soldier.raising_shield or soldier._bow_drawing) else -10.5)
			var step_pitch := randf_range(1.02, 1.12) if sprinting else randf_range(0.92, 1.04)
			audio.play_2d("step_stone", step_db, step_pitch, 0.05, 160)
	elif actual_hspd <= 0.25:
		# Softly settle stride phase toward neutral rest when standing still
		_last_step_half = int(floor(_stride_phase / PI))

	# Sync true world displacement speed back into _h_vel when running straight into a stone wall
	if dt > 0.0001 and actual_hspd < 0.25 and desired_h_vel.length_squared() < 0.01:
		_h_vel = Vector3.ZERO

	# Auto-detect steep outer siege ladder climb in 3P from real Jolt floor surface normal!
	if now_floor and get_floor_normal().y < 0.80 and _h_vel.length_squared() > 0.25 and global_position.z > 0.25 and not _melee_pending:
		var climb_dot := Vector2(_h_vel.x, _h_vel.z).normalized().dot(Vector2(0.0, -1.0))
		if climb_dot > 0.45:
			move_mode = "climb"

	# Sync world coordinates & unified grounding state (decouples exit-airborne from heavy landing dip!)
	soldier.feet_pos = global_position
	soldier.vel_y = velocity.y
	soldier.ground_y = global_position.y if now_floor else WorldNavigation.sample_ground_y(get_world_3d(), global_position.x, global_position.z, global_position.y + 0.5, 0.0)
	soldier.sync_external_ground(now_floor, pre_vy, dt, move_mode == "climb")

	# Enforce unified shield truth every tick & advance CombatAction state machine!
	if not soldier.can_use_shield():
		soldier.raising_shield = false
		if combat_action.active and combat_action.is_bash:
			combat_action.cancel(false)

	var act_ev := combat_action.step(dt)
	_melee_pending = combat_action.is_attack_active() and not combat_action.hit_consumed
	if bool(act_ev["swoosh"]) and not dead:
		if not bool(act_ev["bash"]):
			if audio.has_method("play_melee_swing"):
				audio.play_melee_swing(get_chest_pos(), true, bool(act_ev["heavy"]))
			else:
				audio.play_2d("sword_swing", -2.0, 0.88 if bool(act_ev["heavy"]) else randf_range(0.96, 1.08))
			if vfx and cam_mode != "fp":
				vfx.spawn_steel_arc(get_chest_pos() + Vector3(0.0, 0.16, 0.0), get_aim_forward(), int(act_ev["fp_kind"]), bool(act_ev["heavy"]))
	if bool(act_ev["hit"]) and not dead:
		if on_melee_strike.is_valid():
			on_melee_strike.call(bool(act_ev["heavy"]), bool(act_ev["bash"]))

	soldier.step(dt, move_mode, yaw + PI, pitch)
	_update_camera(ui_dt, dt, sim_time, move_mode != "idle", move_mode == "sprint")

func _update_camera(ui_dt: float, dt: float, sim_time: float, moving: bool, sprinting := false) -> void:
	if dead and spectate_wall_cam:
		# High unobstructed exterior tactical overlook watching all 3 ladders, intact gate & remaining Blue wall defenders!
		fp_rig.visible = false
		soldier.visible = true
		cam.fov = lerpf(cam.fov, 58.0, minf(1.0, ui_dt * 6.0))
		var target_pos := Vector3(sin(sim_time * 0.22) * 13.5, WorldBuilder.WALL_HEIGHT + 9.2, 16.5)
		if not _spectate_cam_snapped:
			cam.global_position = target_pos
			_spectate_cam_snapped = true
		else:
			cam.global_position = cam.global_position.lerp(target_pos, minf(1.0, ui_dt * 4.0))
		cam.look_at(Vector3(0.0, WorldBuilder.WALL_HEIGHT + 0.3, -1.0), Vector3.UP)
		return
	_spectate_cam_snapped = false
	var sh := Vector3(sin(sim_time * 92.0) * _cam_shake, cos(sim_time * 79.0) * _cam_shake * 0.7, 0.0) if _cam_shake > 0.0005 else Vector3.ZERO
	_cur_tp_dist = lerpf(_cur_tp_dist, tp_dist, minf(1.0, ui_dt * 12.0))
	var spr_fov := 3.8 if (sprinting and not soldier._bow_drawing) else 0.0
	if cam_mode == "tp":
		var tp_bow_fov := lerpf(60.0 + spr_fov, lerpf(47.0, 38.0, _eagle_eye_w), soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0)
		var tp_zoom := tp_bow_fov + _fov_punch
		cam.fov = lerpf(cam.fov, tp_zoom, minf(1.0, ui_dt * 12.0))
		var b := Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ)
		var fwd := -b.z
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var shoulder_x := lerpf(0.56, 0.30, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0)
		var eff_tp_dist := lerpf(_cur_tp_dist, minf(_cur_tp_dist, 1.85), soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0)
		var pivot_y := 0.92 if downed else 1.66
		var world_pivot := global_position + Vector3(0.0, pivot_y, 0.0) + right * shoulder_x
		var desired_cam := world_pivot - fwd * eff_tp_dist
		# Jolt Layer-1 spring-arm raycast so 3P camera NEVER clips inside castle walls or towers!
		var hit := WorldNavigation.raycast_world(get_world_3d(), world_pivot, desired_cam)
		if not hit.is_empty():
			var hp_pt: Vector3 = hit["position"]
			desired_cam = hp_pt + fwd * 0.24
		desired_cam.y = maxf(desired_cam.y, soldier.ground_y + 0.45)
		cam.global_position = desired_cam
		cam.rotation_order = EULER_ORDER_YXZ
		cam.rotation = Vector3(pitch, yaw, 0.0) + sh
	else:
		var guard_fov := -3.5 if (soldier.raising_shield and soldier.can_use_shield()) else 0.0
		var bow_target_fov := lerpf(56.0, 41.5, _eagle_eye_w)
		var target_fov := lerpf(68.0 + spr_fov + guard_fov, bow_target_fov, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0) + _fov_punch
		cam.fov = lerpf(cam.fov, target_fov, minf(1.0, ui_dt * 16.0))
		fp_rig.visible = (not dead and not downed)
		fp_rig.set_stance(soldier.weapon_stance, soldier.can_use_shield())
		fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), combat_action.active)
		_sync_shield_marks()
		var moving_now := moving and _was_on_floor and _h_vel.length_squared() > 0.12
		_walk = lerpf(_walk, 1.0 if moving_now else 0.0, 1.0 - exp(-dt * 12.0))
		_fp_dip = lerpf(_fp_dip, soldier.land_dip * 0.48, 1.0 - exp(-dt * 20.0))

		# World-space stair/ramp vertical smoothing (silky smooth across stair treads & convex oak-stair lips!)
		var raw_world_eye_y := global_position.y + (0.68 if downed else 1.72)
		if not _eye_world_y_init:
			_smooth_eye_world_y = raw_world_eye_y
			_eye_world_y_init = true
		else:
			var stair_smooth_mode := _was_on_floor or (_coyote_t > 0.0 and velocity.y <= 1.0 and velocity.y > -3.6)
			var eye_k := 13.5 if stair_smooth_mode else 30.0
			var next_y := lerpf(_smooth_eye_world_y, raw_world_eye_y, 1.0 - exp(-ui_dt * eye_k))
			if stair_smooth_mode:
				next_y = _smooth_eye_world_y + clampf(next_y - _smooth_eye_world_y, -0.042, 0.042)
			_smooth_eye_world_y = next_y

		var aim_bob_mul := 0.28 if soldier._bow_drawing else (0.55 if soldier.raising_shield else (1.35 if sprinting else 1.0))
		var bob_y := (0.025 * _walk * sin(sim_time * 7.5)) if downed else (-absf(sin(_stride_phase)) * 0.022 * _walk * aim_bob_mul)
		var bob_x := 0.0 if downed else (cos(_stride_phase) * 0.011 * _walk * aim_bob_mul)
		cam.position.y = (_smooth_eye_world_y - global_position.y) - _fp_dip + bob_y
		cam.position.x = bob_x
		cam.position.z = 0.0
		cam.rotation_order = EULER_ORDER_YXZ
		var target_strafe_roll := 0.0 if (downed or soldier._bow_drawing) else (-_strafe_input * 0.017)
		_strafe_roll = lerpf(_strafe_roll, target_strafe_roll, minf(1.0, ui_dt * 10.0))
		if downed:
			cam.rotation = Vector3(pitch, yaw, 0.08 + 0.04 * _walk * cos(sim_time * 7.5)) + sh
		else:
			var hold_chg := clampf(_lmb_hold_t / 0.175, 0.0, 1.0) if (_lmb_held and not _lmb_hold_upgraded and combat_action.can_upgrade_to_heavy()) else 0.0
			if soldier.weapon_stance == "bow":
				var bow_aim_d := 26.0
				if soldier._bow_drawing and cam != null:
					var ap_live := _compute_arrow_aim_point(cam.global_position, get_aim_forward())
					bow_aim_d = clampf(cam.global_position.distance_to(ap_live), 6.0, 35.0)
				fp_rig.update_bow_state(soldier._smooth_draw, _release, _nock, smoothstep(3.0, 8.0, _held), _walk, sim_time, _lag, dt, sprinting, bow_action.show_arrow(arrows_left), _strafe_input, velocity.y, _stride_phase, _eagle_eye_w, bow_aim_d)
			else:
				fp_rig.update_shield_state(soldier.raising_shield, _walk, sim_time, _lag, dt, sprinting, _strafe_input, velocity.y, _stride_phase, hold_chg)
			cam.rotation = Vector3(pitch, yaw, _strafe_roll) + sh + fp_rig.get_camera_rot_offset() + _hit_flinch_rot

func _sync_shield_marks() -> void:
	var src := soldier.stuck_shield_arrows
	var latest: Node3D = null if src.is_empty() else src.back()
	if latest == _copy_source and src.size() == _shield_copies.size():
		return
	_copy_source = latest
	for a in _shield_copies:
		if is_instance_valid(a):
			BenchmarkSoldier.detach_materials(a)
			a.queue_free()
	_shield_copies.clear()
	for a in src:
		var copy := NordWeapons.ARROW_PS.instantiate() as Node3D
		NordWeapons.style_nord_arrow(copy, pbr, true, false)
		fp_rig.shield_node.add_child(copy)
		# Keep stuck 1P shield arrows deeply seated in the oak planks so shafts point outward & never cross center view!
		copy.position = Vector3(a.position.x * 0.72, a.position.y * 0.72, 0.14)
		copy.rotation = a.rotation
		copy.scale = Vector3.ONE * 0.62
		if bool(a.get_meta("fire", false)) and fire_fx:
			fire_fx.attach_arrow_flame(copy, Vector3(0.0, 0.0, 0.24), 0.12, false)
		_shield_copies.append(copy)
