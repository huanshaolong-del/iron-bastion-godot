extends Node3D
class_name SiegeArrows

## Unified GPU-Batched MultiMesh + Hero Player Arrow & Fire-Arrow Ballistics System for NordSiege.
## Renders up to 700 simultaneous AI/Volley arrows across ~5 GPU MultiMesh draw calls (shaft/head/fletch,
## standard trails, fire trails, coal cores, animated teardrop flames) while keeping direct player arrows
## as hero Node3D+OmniLight3D instances for 100% visual & QA compatibility.
## Handles continuous anti-tunneling collision, frontal shield mitigation + stuck shield arrows,
## headshots, fire bursts, ground fire, Bannerlord spatial+2D impacts, and near-camera Doppler flybys!

var world: WorldBuilder
var pbr: PBRMaterials
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire

var arrows: Array[Dictionary] = []
var trail_mesh: CylinderMesh
var trail_mat: StandardMaterial3D
var fire_trail_mat: StandardMaterial3D

# Pre-allocated GPU MultiMesh batches for 700-arrow "万箭天幕" storms (ZERO per-arrow Node3D allocation!)
var _batched_arrow_mesh: ArrayMesh
var _arrow_mm: MultiMesh
var _arrow_mmi: MultiMeshInstance3D
var _trail_mm: MultiMesh
var _trail_mmi: MultiMeshInstance3D
var _fire_trail_mm: MultiMesh
var _fire_trail_mmi: MultiMeshInstance3D
var _flame_core_mesh: SphereMesh
var _flame_core_mat: StandardMaterial3D
var _flame_core_mm: MultiMesh
var _flame_core_mmi: MultiMeshInstance3D
var _flame_tip_mesh: QuadMesh
var _flame_tip_mat: ShaderMaterial
var _flame_tip_mm: MultiMesh
var _flame_tip_mmi: MultiMeshInstance3D

const GRAVITY := 7.2
const MAX_ACTIVE := 700
const ARROW_SCALE := 1.12
const FLAME_SCALE := 0.30
const FLYBY_RADIUS := 5.5
const FLYBY_MIN_SPEED := 14.0
const BATCH_CULL_AABB := AABB(Vector3(-150.0, -30.0, -150.0), Vector3(300.0, 150.0, 300.0))

var _wake_tick: int = 0
var _clear_epoch: int = 0
var _sim_time: float = 0.0
var _flame_core_basis: Basis = Basis.IDENTITY
var _flame_tip_basis: Basis = Basis.IDENTITY

func setup(w: WorldBuilder, p: PBRMaterials, a: AudioManager, v: VFXManager, fx: NordFire) -> void:
	world = w
	pbr = p
	audio = a
	vfx = v
	fire_fx = fx

	trail_mesh = CylinderMesh.new()
	trail_mesh.top_radius = 0.016
	trail_mesh.bottom_radius = 0.001
	trail_mesh.height = 1.0
	trail_mesh.radial_segments = 5

	trail_mat = StandardMaterial3D.new()
	trail_mat.albedo_color = Color(1.0, 0.94, 0.78, 0.68)
	trail_mat.emission_enabled = true
	trail_mat.emission = Color(1.0, 0.90, 0.66)
	trail_mat.emission_energy_multiplier = 1.55
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	fire_trail_mat = StandardMaterial3D.new()
	fire_trail_mat.albedo_color = Color(1.0, 0.52, 0.10, 0.78)
	fire_trail_mat.emission_enabled = true
	fire_trail_mat.emission = Color(1.0, 0.42, 0.05)
	fire_trail_mat.emission_energy_multiplier = 3.6
	fire_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fire_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_setup_multimesh_batches()

func _setup_multimesh_batches() -> void:
	_batched_arrow_mesh = _build_batched_arrow_mesh()

	_arrow_mm = MultiMesh.new()
	_arrow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_arrow_mm.mesh = _batched_arrow_mesh
	_arrow_mm.instance_count = MAX_ACTIVE
	_arrow_mm.visible_instance_count = 0
	_arrow_mmi = _make_mmi("BatchedArrowsMMI", _arrow_mm, null)

	_trail_mm = MultiMesh.new()
	_trail_mm.transform_format = MultiMesh.TRANSFORM_3D
	_trail_mm.mesh = trail_mesh
	_trail_mm.instance_count = MAX_ACTIVE
	_trail_mm.visible_instance_count = 0
	_trail_mmi = _make_mmi("BatchedTrailsMMI", _trail_mm, trail_mat)

	_fire_trail_mm = MultiMesh.new()
	_fire_trail_mm.transform_format = MultiMesh.TRANSFORM_3D
	_fire_trail_mm.mesh = trail_mesh
	_fire_trail_mm.instance_count = MAX_ACTIVE
	_fire_trail_mm.visible_instance_count = 0
	_fire_trail_mmi = _make_mmi("BatchedFireTrailsMMI", _fire_trail_mm, fire_trail_mat)

	_flame_core_mesh = SphereMesh.new()
	_flame_core_mesh.radius = 0.017
	_flame_core_mesh.height = 0.034
	_flame_core_mesh.radial_segments = 6
	_flame_core_mesh.rings = 4

	_flame_core_mat = StandardMaterial3D.new()
	_flame_core_mat.albedo_color = Color(1.0, 0.80, 0.32)
	_flame_core_mat.emission_enabled = true
	_flame_core_mat.emission = Color(1.0, 0.45, 0.06)
	_flame_core_mat.emission_energy_multiplier = 4.8
	_flame_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var core_s := clampf(FLAME_SCALE * 3.4, 0.50, 1.15) * ARROW_SCALE
	_flame_core_basis = Basis.from_scale(Vector3(core_s, core_s, core_s))

	_flame_core_mm = MultiMesh.new()
	_flame_core_mm.transform_format = MultiMesh.TRANSFORM_3D
	_flame_core_mm.mesh = _flame_core_mesh
	_flame_core_mm.instance_count = MAX_ACTIVE
	_flame_core_mm.visible_instance_count = 0
	_flame_core_mmi = _make_mmi("BatchedFlameCoresMMI", _flame_core_mm, _flame_core_mat)

	_flame_tip_mesh = QuadMesh.new()
	_flame_tip_mesh.size = Vector2(0.92, 1.55)

	_flame_tip_mat = ShaderMaterial.new()
	_flame_tip_mat.shader = NordFire.FLAME_SHADER
	_flame_tip_mat.set_shader_parameter("offset", 1.7)
	_flame_tip_mat.set_shader_parameter("time_s", 0.0)
	_flame_tip_mat.set_shader_parameter("intensity", 0.96)

	var tip_s := FLAME_SCALE * ARROW_SCALE
	_flame_tip_basis = Basis.from_scale(Vector3(tip_s, tip_s, tip_s))

	_flame_tip_mm = MultiMesh.new()
	_flame_tip_mm.transform_format = MultiMesh.TRANSFORM_3D
	_flame_tip_mm.mesh = _flame_tip_mesh
	_flame_tip_mm.instance_count = MAX_ACTIVE
	_flame_tip_mm.visible_instance_count = 0
	_flame_tip_mmi = _make_mmi("BatchedFlameTipsMMI", _flame_tip_mm, _flame_tip_mat)

func _make_mmi(mmi_name: String, mm: MultiMesh, mat: Material) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mmi_name
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = BATCH_CULL_AABB
	add_child(mmi)
	return mmi

func _build_batched_arrow_mesh() -> ArrayMesh:
	var combined := ArrayMesh.new()
	var sample := NordWeapons.ARROW_PS.instantiate() as Node3D
	NordWeapons.style_nord_arrow(sample, pbr, true, false)
	var surf_idx := 0
	for ch in sample.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel_xf := _relative_transform(sample, mi)
		for s in range(mi.mesh.get_surface_count()):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.append_from(mi.mesh, s, rel_xf)
			st.commit(combined)
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat != null:
				combined.surface_set_material(surf_idx, mat)
			surf_idx += 1
	BenchmarkSoldier.detach_materials(sample)
	sample.free()
	return combined

static func _relative_transform(root_node: Node3D, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _zero_multimesh_counts() -> void:
	if _arrow_mm:
		_arrow_mm.visible_instance_count = 0
	if _trail_mm:
		_trail_mm.visible_instance_count = 0
	if _fire_trail_mm:
		_fire_trail_mm.visible_instance_count = 0
	if _flame_core_mm:
		_flame_core_mm.visible_instance_count = 0
	if _flame_tip_mm:
		_flame_tip_mm.visible_instance_count = 0

func clear_all() -> void:
	_clear_epoch += 1
	for a in arrows:
		var nd: Node3D = a.get("node", null) as Node3D
		if nd != null and is_instance_valid(nd):
			BenchmarkSoldier.detach_materials(nd)
			nd.queue_free()
	arrows.clear()
	_zero_multimesh_counts()

func _exit_tree() -> void:
	clear_all()
	for mmi in [_arrow_mmi, _trail_mmi, _fire_trail_mmi, _flame_core_mmi, _flame_tip_mmi]:
		if mmi != null and is_instance_valid(mmi):
			mmi.material_override = null
			mmi.multimesh = null
	if _batched_arrow_mesh != null:
		for s in range(_batched_arrow_mesh.get_surface_count()):
			_batched_arrow_mesh.surface_set_material(s, null)
	_batched_arrow_mesh = null
	_arrow_mm = null
	_trail_mm = null
	_fire_trail_mm = null
	_flame_core_mm = null
	_flame_tip_mm = null
	trail_mesh = null
	trail_mat = null
	fire_trail_mat = null
	_flame_core_mesh = null
	_flame_core_mat = null
	_flame_tip_mesh = null
	_flame_tip_mat = null

func spawn_arrow(orig: Vector3, vel: Vector3, dmg: float, team: String, is_fire: bool, from_player := false, source_kind := "") -> void:
	var src := source_kind if source_kind != "" else ("player" if from_player else ("enemy" if team == "attacker" else "ally"))
	var is_direct_player := (src == "player")
	if arrows.size() >= MAX_ACTIVE:
		var old: Dictionary = arrows.pop_front()
		var ond: Node3D = old.get("node", null) as Node3D
		if ond != null and is_instance_valid(ond):
			BenchmarkSoldier.detach_materials(ond)
			ond.queue_free()

	if is_direct_player:
		# Hero Node3D arrow for direct player shots (preserves OmniLight3D + full QA node/trail inspection!)
		var node := NordWeapons.ARROW_PS.instantiate() as Node3D
		NordWeapons.style_nord_arrow(node, pbr, team != "attacker", false)
		node.scale = Vector3.ONE * ARROW_SCALE
		var tr := MeshInstance3D.new()
		tr.mesh = trail_mesh
		tr.material_override = fire_trail_mat if is_fire else trail_mat
		node.add_child(tr)
		if is_fire and fire_fx:
			fire_fx.attach_arrow_flame(node, Vector3(0.0, 0.0, 0.36), FLAME_SCALE, true)
		add_child(node)
		node.position = orig
		NordWeapons.update_flight_visual(node, tr, vel, 0.0, is_fire, ARROW_SCALE, GRAVITY)

		arrows.append({
			"node": node, "trail": tr, "batched": false,
			"pos": orig,
			"vel": vel,
			"dmg": dmg,
			"team": team,
			"fire": is_fire,
			"from_player": true,
			"source": src,
			"age": 0.0,
			"flyby_played": true,
		})
	else:
		# Pure GPU-batched MultiMesh arrow (ZERO Node3D instantiation, ZERO queue_free!)
		arrows.append({
			"node": null, "trail": null, "batched": true,
			"pos": orig,
			"vel": vel,
			"dmg": dmg,
			"team": team,
			"fire": is_fire,
			"from_player": false,
			"source": src,
			"age": 0.0,
			"flyby_played": false,
		})
		# Immediately write initial instance transform so arrow appears on spawn frame (before first step)
		if _arrow_mm != null and _arrow_mm.visible_instance_count < MAX_ACTIVE:
			var spd0 := vel.length()
			if spd0 >= 0.01:
				var fwd0 := vel / spd0
				var frm0 := Basis.looking_at(fwd0, Vector3.UP if absf(fwd0.y) < 0.96 else Vector3.RIGHT, true)
				var idx0 := _arrow_mm.visible_instance_count
				_arrow_mm.set_instance_transform(idx0, Transform3D(frm0.scaled(Vector3.ONE * ARROW_SCALE), orig))
				_arrow_mm.visible_instance_count = idx0 + 1
				if is_fire and _flame_core_mm != null and _flame_core_mm.visible_instance_count < MAX_ACTIVE:
					var fidx0 := _flame_core_mm.visible_instance_count
					var tip0 := orig + fwd0 * (0.36 * ARROW_SCALE)
					_flame_core_mm.set_instance_transform(fidx0, Transform3D(_flame_core_basis, tip0))
					_flame_core_mm.visible_instance_count = fidx0 + 1
					if _flame_tip_mm != null and fidx0 < MAX_ACTIVE:
						_flame_tip_mm.set_instance_transform(fidx0, Transform3D(_flame_tip_basis, tip0 + Vector3(0.0, FLAME_SCALE * 0.54 * ARROW_SCALE, 0.0)))
						_flame_tip_mm.visible_instance_count = fidx0 + 1

	if is_fire and fire_fx and (is_direct_player or arrows.size() <= 96 or (arrows.size() % 3 == 0)):
		fire_fx.emit_flight_wake(orig, vel)

var _seg_candidates: Array = []

func step(dt: float, units: Array, player: SiegePlayer, on_event: Callable, grid: SiegeSpatialGrid = null) -> void:
	_wake_tick += 1
	_sim_time += dt
	if _flame_tip_mat != null:
		_flame_tip_mat.set_shader_parameter("time_s", _sim_time)

	var epoch := _clear_epoch
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos: Vector3 = cam.global_position if cam != null else Vector3.INF
	var has_cam := cam_pos.is_finite()
	var flyby_r2 := FLYBY_RADIUS * FLYBY_RADIUS
	var has_flyby := audio != null and audio.has_method("play_arrow_flyby")
	var has_impact := audio != null and audio.has_method("play_arrow_impact")
	var has_surface := audio != null and audio.has_method("play_arrow_surface")
	var total_n := arrows.size()
	var wake_stride := 2 if total_n <= 45 else (4 if total_n <= 140 else 8)

	for i in range(arrows.size() - 1, -1, -1):
		if _clear_epoch != epoch:
			return
		if i >= arrows.size():
			continue
		var a: Dictionary = arrows[i]
		var age: float = float(a["age"]) + dt
		a["age"] = age
		var prev: Vector3 = a["pos"]
		var vel: Vector3 = a["vel"]
		var is_fire: bool = bool(a["fire"])
		var from_player: bool = bool(a["from_player"])
		var is_batched: bool = bool(a.get("batched", false))
		var src: String = String(a.get("source", "player" if from_player else "ally"))
		var team: String = String(a["team"])

		var pos: Vector3 = prev + vel * dt - Vector3.UP * (0.5 * GRAVITY * dt * dt)
		vel.y -= GRAVITY * dt
		a["pos"] = pos
		a["vel"] = vel

		var node: Node3D = null
		if not is_batched:
			node = a["node"] as Node3D
			if not is_instance_valid(node):
				arrows.remove_at(i)
				continue
			node.position = pos
			NordWeapons.update_flight_visual(node, a["trail"], vel, age, is_fire, ARROW_SCALE, GRAVITY)

		if is_fire and fire_fx and (from_player or ((_wake_tick + i) % wake_stride == 0)):
			fire_fx.emit_flight_wake(pos, vel)

		# Near-camera physical Doppler arrow flyby (< 5.5m & speed > 14 m/s, once per arrow!)
		if has_cam and has_flyby and age > 0.04 and not bool(a.get("flyby_played", false)):
			var spd_now := vel.length()
			if spd_now > FLYBY_MIN_SPEED and _seg_dist_sq(prev, pos, cam_pos) < flyby_r2:
				a["flyby_played"] = true
				audio.play_arrow_flyby(pos, spd_now)

		var hit := false

		# 1. Enemy arrows vs Player! (Skip when player is already downed so crawling isn't sniped immediately)
		if team == "attacker" and player and not player.dead and not player.downed:
			var p_chest := player.get_chest_pos()
			if _seg_dist_sq(prev, pos, p_chest) < 0.44 * 0.44:
				var pres := player.receive_damage(float(a["dmg"]), vel, true, is_fire, NordWeapons.ARROW_PS)
				if _clear_epoch != epoch:
					return
				if bool(pres["blocked"]):
					vfx.spawn_sparks(p_chest, 10)
					if is_fire:
						fire_fx.spawn_fire_burst(p_chest, false)
				else:
					vfx.spawn_blood(p_chest, vel, false)
					if is_fire:
						fire_fx.spawn_fire_burst(p_chest, true)
				hit = true

		# 2. Arrows vs Opposite-Team SiegeUnits (O(1) SpatialGrid candidate filter -> shield check -> skeleton/capsule hit!)
		if not hit:
			var cand_units: Array = grid.query_segment_candidates(prev, pos, 1.25, _seg_candidates) if grid != null else units
			for u in cand_units:
				if not is_instance_valid(u) or u.dead or u.team == team:
					continue
				var center: Vector3 = u.get_chest_pos()
				# Quick broadphase reject before exact bone/shield trace
				if _seg_dist_sq(prev, pos, center) > 1.15 * 1.15:
					continue
				var s: BenchmarkSoldier = u.soldier
				var surface: Vector3 = s.test_shield(prev, pos)
				if not surface.is_finite() and GameSettings.is_arrow_storm() and s.is_battlefield_ai and s.raising_shield and s.weapon_stance == "shield" and s.shield_hp > 0.0 and s.shield_node != null and s.shield_node.visible:
					# Arrow-Storm Mount & Blade shield catch: catch steep plunging arrows grazing the 3D shield volume!
					var sh_pos := s.shield_node.global_position
					if _seg_dist_sq(prev, pos, sh_pos) < 0.44 * 0.44:
						var u_fwd := Vector3(sin(s.rotation.y), 0.0, cos(s.rotation.y)).normalized()
						var flat_inc := Vector3(-vel.x, 0.0, -vel.z)
						if flat_inc.length_squared() > 0.001 and u_fwd.dot(flat_inc.normalized()) >= 0.24:
							var closest_w := Geometry3D.get_closest_point_to_segment(sh_pos, prev, pos)
							var loc_s := s.shield_node.to_local(closest_w)
							var r2d := Vector2(loc_s.x, loc_s.y)
							if r2d.length() > 0.34:
								r2d = r2d.normalized() * randf_range(0.12, 0.34)
							surface = Vector3(r2d.x, r2d.y, 0.0)
				var hit_head := false
				var hit_body := false
				var hit_pos := pos
				var hit_part := "Spine01"

				if surface.is_finite():
					hit_pos = s.shield_node.to_global(surface)
					hit_body = true
				else:
					var sample: Dictionary = s.marks.trace(prev, pos)
					if not sample.is_empty():
						hit_part = String(sample.get("part", "Spine01"))
						hit_head = (hit_part == "Head")
						hit_pos = sample["pos"]
						hit_body = true
					elif _seg_dist_sq(prev, pos, center) < 0.40 * 0.40:
						# Resolve the first entry into the fallback volume, not the end
						# of the physics tick. Keep the mark on the visible surface.
						var entry := Geometry3D.segment_intersects_sphere(prev, pos, center, 0.40)
						hit_pos = entry[0] if not entry.is_empty() else Geometry3D.get_closest_point_to_segment(center, prev, pos)
						hit_head = (pos.y > u.soldier.feet_pos.y + 1.48)
						hit_part = "Head" if hit_head else "Spine01"
						hit_body = true

				if hit_body:
					var res: Dictionary = u.apply_arrow_hit(vel, hit_pos, float(a["dmg"]), hit_head, hit_part, surface, is_fire)
					res["source_kind"] = src
					var quiet_dormant: bool = u.off_front_dormant and (src != "player")
					if not quiet_dormant:
						var is_pl_shot := (src == "player")
						var is_vol_storm := (src == "volley")
						if bool(res["blocked"]):
							vfx.spawn_sparks(hit_pos, 10)
							if is_fire:
								fire_fx.spawn_fire_burst(hit_pos, false)
							if has_impact:
								audio.play_arrow_impact("shield", hit_pos, is_pl_shot, is_vol_storm)
							else:
								audio.play_3d("shield_thunk", hit_pos, -4.0, randf_range(0.90, 1.08), 0.08, 60)
						else:
							vfx.spawn_blood(hit_pos, vel, hit_head)
							if is_fire:
								fire_fx.spawn_fire_burst(hit_pos, true)
							if hit_head:
								if has_impact:
									audio.play_arrow_impact("headshot", hit_pos, is_pl_shot, is_vol_storm)
								else:
									audio.play_3d("headshot", hit_pos, -2.0, randf_range(0.95, 1.08), 0.08, 60)
									if is_pl_shot:
										audio.play_2d("headshot", -3.0, 1.02)
							else:
								if has_impact:
									audio.play_arrow_impact("flesh", hit_pos, is_pl_shot, is_vol_storm)
								else:
									audio.play_3d("flesh_hit", hit_pos, -3.5, 1.0, 0.08, 60)
							audio.call_out("hurt", hit_pos, randf_range(0.86, 1.04))
					# STRICT ATTRIBUTION: ONLY direct player arrows trigger player hitstop/hitmarker!
					if src == "player" and player:
						player.notify_hit(bool(res["killed"]), hit_head, false, bool(res["blocked"]))
					if on_event.is_valid():
						on_event.call("arrow_hit", u, res, src == "player", hit_head, is_fire)
						if _clear_epoch != epoch:
							return
					hit = true
					break

		# 3. Genuine Jolt Physics Layer-1 World Raycast (skip sky-high arc apexes > 16.5m for free CPU savings!)
		if not hit and (prev.y <= 16.5 or pos.y <= 16.5):
			var w_hit := WorldNavigation.raycast_world(get_world_3d(), prev, pos)
			if not w_hit.is_empty():
				var hit_pt: Vector3 = w_hit["position"]
				if from_player:
					vfx.spawn_sparks(hit_pt + w_hit["normal"] * 0.025, 5)
				if has_surface:
					audio.play_arrow_surface("stone" if hit_pt.y > 2.2 else "dirt", hit_pt)
				elif from_player:
					audio.play_3d("shield_thunk", hit_pt, -10.0, 1.16, 0.06, 50)
				if is_fire and fire_fx and player and (from_player or (src == "volley" and randf() < 0.25)):
					fire_fx.plant_ground_fire_arrow(NordWeapons.ARROW_PS, player.soldier, hit_pt, vel, true)
				hit = true

		if _clear_epoch != epoch:
			return
		if hit or age > 7.8:
			if node != null and is_instance_valid(node):
				BenchmarkSoldier.detach_materials(node)
				node.queue_free()
			if i < arrows.size():
				arrows.remove_at(i)

	if _clear_epoch != epoch:
		return
	_upload_multimesh_batches()

func _upload_multimesh_batches() -> void:
	if _arrow_mm == null:
		return
	var arrow_n := 0
	var trail_n := 0
	var ftrail_n := 0
	var ftip_n := 0
	var tip_y_off := Vector3(0.0, FLAME_SCALE * 0.54 * ARROW_SCALE, 0.0)

	for a in arrows:
		if not bool(a.get("batched", false)):
			continue
		if arrow_n >= MAX_ACTIVE:
			break
		var pos: Vector3 = a["pos"]
		var vel: Vector3 = a["vel"]
		var speed := vel.length()
		if speed < 0.01:
			continue
		var forward := vel / speed
		var frame := Basis.looking_at(forward, Vector3.UP if absf(forward.y) < 0.96 else Vector3.RIGHT, true)
		_arrow_mm.set_instance_transform(arrow_n, Transform3D(frame.scaled(Vector3.ONE * ARROW_SCALE), pos))
		arrow_n += 1

		var is_fire: bool = bool(a["fire"])
		var age: float = float(a["age"])
		var history := minf(age, 0.10 if is_fire else 0.068)
		var length_m := minf(speed * history, 2.55 if is_fire else 1.78)
		if length_m > 0.14:
			var past := minf(history, length_m / speed)
			var axis := (vel + Vector3.UP * (0.5 * GRAVITY * past)).normalized()
			var width := (1.16 if is_fire else 1.0) * ARROW_SCALE
			var tr_origin := pos - forward * (0.30 * ARROW_SCALE) - axis * (0.5 * length_m)
			var tr_xf := Transform3D(_trail_basis(axis, width, length_m), tr_origin)
			if is_fire:
				if ftrail_n < MAX_ACTIVE:
					_fire_trail_mm.set_instance_transform(ftrail_n, tr_xf)
					ftrail_n += 1
			else:
				if trail_n < MAX_ACTIVE:
					_trail_mm.set_instance_transform(trail_n, tr_xf)
					trail_n += 1

		if is_fire and ftip_n < MAX_ACTIVE:
			var tip_pos := pos + forward * (0.36 * ARROW_SCALE)
			_flame_core_mm.set_instance_transform(ftip_n, Transform3D(_flame_core_basis, tip_pos))
			_flame_tip_mm.set_instance_transform(ftip_n, Transform3D(_flame_tip_basis, tip_pos + tip_y_off))
			ftip_n += 1

	_arrow_mm.visible_instance_count = arrow_n
	_trail_mm.visible_instance_count = trail_n
	_fire_trail_mm.visible_instance_count = ftrail_n
	_flame_core_mm.visible_instance_count = ftip_n
	_flame_tip_mm.visible_instance_count = ftip_n

static func _trail_basis(axis: Vector3, width: float, length_m: float) -> Basis:
	var up := Vector3.RIGHT if absf(axis.y) > 0.96 else Vector3.UP
	var x := up.cross(axis).normalized()
	var z := axis.cross(x).normalized()
	return Basis(x * width, axis * length_m, z * width)

static func _seg_dist_sq(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var lsq := ab.length_squared()
	if lsq < 1e-6:
		return a.distance_squared_to(c)
	var t := clampf((c - a).dot(ab) / lsq, 0.0, 1.0)
	return (a + ab * t).distance_squared_to(c)
