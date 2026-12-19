extends Node3D
class_name NordFire
## Isolated Fire Arrow VFX, Ember Sparks, Burning Impacts & Ignited Target Flames for Nord52 / NordSiege.
## Uses dedicated scale-aware teardrop fire_flame.gdshader (zero rectangular edges, zero main-game edits).

const FLAME_SHADER := preload("res://assets/nord52/fire_flame.gdshader")
const MIST_TEX := preload("res://assets/textures/blood_mist.webp")
const MAX_EMBERS := 420
const MAX_PLUMES := 64
const MAX_SMOKE := 52
const MAX_GROUND_ARROWS := 26

var _spark_mesh: CylinderMesh
var _spark_mat: StandardMaterial3D
var _ember_mm: MultiMesh
var _ember_mmi: MultiMeshInstance3D
var _plume_mesh: QuadMesh
var _smoke_mesh: QuadMesh
var _core_mesh: SphereMesh
var _core_mat: StandardMaterial3D
var _arrow_flame_quad: QuadMesh

var _shared_flame_mats: Array[ShaderMaterial] = []
var _shared_smoke_mats: Array[StandardMaterial3D] = []
var _flame_bank_cursor: int = 0
var _embers: Array[Dictionary] = []
var _plumes: Array[Dictionary] = []
var _smokes: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _ground_arrows: Array[Dictionary] = []
var _sim_t := 0.0

func _ready() -> void:
	# Sleek needle-like velocity-aligned hot fire sparks rendered in ONE single MultiMesh draw call!
	_spark_mesh = CylinderMesh.new()
	_spark_mesh.top_radius = 0.0018
	_spark_mesh.bottom_radius = 0.0048
	_spark_mesh.height = 0.055
	_spark_mesh.radial_segments = 4

	_spark_mat = StandardMaterial3D.new()
	_spark_mat.albedo_color = Color(1.0, 0.62, 0.16)
	_spark_mat.emission_enabled = true
	_spark_mat.emission = Color(1.0, 0.44, 0.06)
	_spark_mat.emission_energy_multiplier = 4.6
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ember_mm = MultiMesh.new()
	_ember_mm.transform_format = MultiMesh.TRANSFORM_3D
	_ember_mm.mesh = _spark_mesh
	_ember_mm.instance_count = MAX_EMBERS
	_ember_mm.visible_instance_count = 0
	_ember_mmi = MultiMeshInstance3D.new()
	_ember_mmi.multimesh = _ember_mm
	_ember_mmi.material_override = _spark_mat
	_ember_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ember_mmi.extra_cull_margin = 48.0
	add_child(_ember_mmi)

	# Compact glowing pitch-soaked arrowhead coal core
	_core_mesh = SphereMesh.new()
	_core_mesh.radius = 0.017
	_core_mesh.height = 0.034
	_core_mesh.radial_segments = 6
	_core_mesh.rings = 4

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 0.80, 0.32)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.45, 0.06)
	_core_mat.emission_energy_multiplier = 4.8
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_arrow_flame_quad = QuadMesh.new()
	_arrow_flame_quad.size = Vector2(0.92, 1.55)

	_plume_mesh = QuadMesh.new()
	_plume_mesh.size = Vector2(0.36, 0.54)

	_smoke_mesh = QuadMesh.new()
	_smoke_mesh.size = Vector2(0.55, 0.55)

	# Fixed 6-material staggered flame shader bank (ZERO ShaderMaterial leak across 1000+ volley arrows!)
	for i in range(6):
		var sm := ShaderMaterial.new()
		sm.shader = FLAME_SHADER
		sm.set_shader_parameter("offset", float(i) * 2.33)
		sm.set_shader_parameter("time_s", 0.0)
		sm.set_shader_parameter("intensity", 0.94)
		_shared_flame_mats.append(sm)

	# Fixed 8-step shared alpha smoke material bank (ZERO D3D12 descriptor churn in endless battles!)
	for si in range(8):
		var s_mat := StandardMaterial3D.new()
		s_mat.albedo_texture = MIST_TEX
		s_mat.albedo_color = Color(0.12, 0.10, 0.10, lerpf(0.05, 0.44, float(si) / 7.0))
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		s_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_smoke_mats.append(s_mat)

func _get_shared_flame_mat() -> ShaderMaterial:
	if _shared_flame_mats.is_empty():
		return make_flame_mat(-1.0, 0.94)
	_flame_bank_cursor = (_flame_bank_cursor + 1) % _shared_flame_mats.size()
	return _shared_flame_mats[_flame_bank_cursor]

func make_flame_mat(phase_offset := -1.0, intensity := 1.0) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FLAME_SHADER
	sm.set_shader_parameter("offset", randf() * 14.0 if phase_offset < 0.0 else phase_offset)
	sm.set_shader_parameter("time_s", _sim_t)
	sm.set_shader_parameter("intensity", intensity)
	return sm

func attach_arrow_flame(parent_node: Node3D, local_pos := Vector3(0.0, 0.0, 0.35), flame_scale := 0.24, with_light := false) -> Node3D:
	var holder := Node3D.new()
	holder.name = "FireTipFX"
	holder.position = local_pos
	parent_node.add_child(holder)

	# Glowing pitch-soaked wrap core behind the broadhead
	var core := MeshInstance3D.new()
	core.mesh = _core_mesh
	core.material_override = _core_mat
	core.scale = Vector3.ONE * clampf(flame_scale * 3.4, 0.50, 1.15)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(core)

	# Sleek teardrop flame tongue using pooled shared QuadMesh + shared ShaderMaterial bank!
	var q := MeshInstance3D.new()
	q.mesh = _arrow_flame_quad
	q.scale = Vector3(flame_scale, flame_scale, flame_scale)
	q.material_override = _get_shared_flame_mat()
	q.position = Vector3(0.0, flame_scale * 0.54, 0.0)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(q)

	if with_light:
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.48, 0.12)
		lt.light_energy = 2.4
		lt.omni_range = 4.0
		lt.shadow_enabled = false
		holder.add_child(lt)
	return holder

func create_body_burn_rig(parent_node: Node3D, is_dummy := false) -> Node3D:
	var rig := Node3D.new()
	rig.name = "BodyBurnFX"
	parent_node.add_child(rig)
	var specs := [
		[Vector3( 0.00, 1.30, -0.31), Vector2(0.38, 0.62)],
		[Vector3(-0.28, 1.34, -0.10), Vector2(0.32, 0.56)],
		[Vector3( 0.28, 1.28, -0.10), Vector2(0.32, 0.54)],
		[Vector3( 0.00, 1.62,  0.00), Vector2(0.36, 0.58)],
	] if is_dummy else [
		[Vector3(-0.18, 1.36, 0.09), Vector2(0.34, 0.56)],
		[Vector3( 0.16, 1.14, 0.14), Vector2(0.34, 0.56)],
	]
	for sp in specs:
		var q := MeshInstance3D.new()
		q.mesh = _arrow_flame_quad
		var sz: Vector2 = sp[1]
		q.scale = Vector3(sz.x / 0.92, sz.y / 1.55, 1.0)
		q.material_override = _get_shared_flame_mat()
		q.position = sp[0]
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(q)
	if is_dummy:
		var lt := OmniLight3D.new()
		lt.position = Vector3(0.0, 1.28, -0.35)
		lt.light_color = Color(1.0, 0.46, 0.10)
		lt.light_energy = 3.0
		lt.omni_range = 4.8
		lt.shadow_enabled = false
		rig.add_child(lt)
	rig.visible = false
	return rig

func _spawn_spark(pos: Vector3, vel: Vector3, life: float, scale_mul := 1.0) -> void:
	if _embers.size() >= MAX_EMBERS:
		return
	_embers.append({
		"pos": pos,
		"vel": vel,
		"life": life,
		"sc": Vector3(scale_mul, scale_mul * randf_range(0.85, 1.55), scale_mul),
	})

func _spark_basis(vel: Vector3, sc: Vector3) -> Basis:
	if vel.length_squared() < 0.04:
		return Basis.from_scale(sc)
	var d := vel.normalized()
	var up := Vector3.UP if absf(d.y) < 0.96 else Vector3.RIGHT
	var x := up.cross(d).normalized()
	var z := d.cross(x).normalized()
	return Basis(x * sc.x, d * sc.y, z * sc.z)

func emit_flight_wake(pos: Vector3, vel: Vector3) -> void:
	var back := -vel.normalized() if vel.length_squared() > 0.1 else Vector3.UP
	for _k in range(2):
		var sp_pos := pos + Vector3(randf_range(-0.025, 0.025), randf_range(-0.025, 0.025), randf_range(-0.025, 0.025))
		var ev := back * randf_range(1.6, 4.2) + Vector3(randf_range(-0.65, 0.65), randf_range(0.35, 1.6), randf_range(-0.65, 0.65))
		_spawn_spark(sp_pos, ev, randf_range(0.18, 0.42), randf_range(0.8, 1.25))

	if _smokes.size() < MAX_SMOKE and randf() < 0.55 and not _shared_smoke_mats.is_empty():
		var sq := MeshInstance3D.new()
		sq.mesh = _smoke_mesh
		sq.material_override = _shared_smoke_mats[5]
		sq.position = pos
		sq.scale = Vector3.ONE * randf_range(0.22, 0.36)
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sq)
		_smokes.append({
			"mesh": sq, "max_idx": 5,
			"vel": back * 0.7 + Vector3(randf_range(-0.25, 0.25), randf_range(0.65, 1.35), randf_range(-0.25, 0.25)),
			"life": 0.48, "max_life": 0.48, "grow": 1.15,
		})

func emit_burn_embers(world_pos: Vector3) -> void:
	if randf() < 0.65:
		var p := world_pos + Vector3(randf_range(-0.20, 0.20), randf_range(-0.05, 0.32), randf_range(-0.20, 0.20))
		var v := Vector3(randf_range(-0.55, 0.55), randf_range(1.6, 3.3), randf_range(-0.55, 0.55))
		_spawn_spark(p, v, randf_range(0.28, 0.62), randf_range(0.75, 1.15))
	if _smokes.size() < MAX_SMOKE and randf() < 0.20 and not _shared_smoke_mats.is_empty():
		var sq := MeshInstance3D.new()
		sq.mesh = _smoke_mesh
		sq.material_override = _shared_smoke_mats[5]
		sq.position = world_pos + Vector3(randf_range(-0.14, 0.14), 0.32, randf_range(-0.14, 0.14))
		sq.scale = Vector3.ONE * 0.38
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sq)
		_smokes.append({"mesh": sq, "max_idx": 5, "vel": Vector3(randf_range(-0.22, 0.22), randf_range(1.2, 2.0), randf_range(-0.22, 0.22)), "life": 0.68, "max_life": 0.68, "grow": 1.15})

func spawn_fire_burst(pos: Vector3, heavy := true) -> void:
	# 1. Focused flame burst using pooled shared ShaderMaterial bank (ZERO per-impact material allocation!)
	var n_plumes := 3 if heavy else 2
	for _i in range(n_plumes):
		if _plumes.size() >= MAX_PLUMES:
			break
		var q := MeshInstance3D.new()
		q.mesh = _plume_mesh
		q.material_override = _get_shared_flame_mat()
		q.position = pos + Vector3(randf_range(-0.12, 0.12), randf_range(-0.04, 0.12), randf_range(-0.12, 0.12))
		q.scale = Vector3.ONE * (randf_range(0.62, 0.96) if heavy else randf_range(0.42, 0.68))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		var life := randf_range(0.26, 0.44)
		_plumes.append({
			"mesh": q,
			"vel": Vector3(randf_range(-0.55, 0.55), randf_range(1.0, 2.1), randf_range(-0.55, 0.55)),
			"life": life, "max_life": life, "base_scale": q.scale.x, "grow": 0.85 if heavy else 0.55,
		})

	# 2. Crisp shower of velocity-aligned hot needle sparks!
	var n_emb := 22 if heavy else 12
	for _i in range(n_emb):
		var p := pos + Vector3(randf_range(-0.06, 0.06), randf_range(-0.06, 0.06), randf_range(-0.06, 0.06))
		var v := Vector3(randf_range(-3.8, 3.8), randf_range(1.2, 5.2), randf_range(-3.8, 3.8))
		_spawn_spark(p, v, randf_range(0.28, 0.68), randf_range(0.85, 1.35))

	# 3. Impact puff of dark curling smoke (shared alpha bank — ZERO D3D12 descriptor churn!)
	for _i in range(2 if heavy else 1):
		if _smokes.size() >= MAX_SMOKE or _shared_smoke_mats.is_empty():
			break
		var sq := MeshInstance3D.new()
		sq.mesh = _smoke_mesh
		sq.material_override = _shared_smoke_mats[7]
		sq.position = pos + Vector3(0.0, 0.14, 0.0)
		sq.scale = Vector3.ONE * (0.48 if heavy else 0.34)
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sq)
		_smokes.append({"mesh": sq, "max_idx": 7, "vel": Vector3(randf_range(-0.4, 0.4), randf_range(1.3, 2.2), randf_range(-0.4, 0.4)), "life": 0.72, "max_life": 0.72, "grow": 1.35})

	# 4. Warm impact flash OmniLight3D
	if _flashes.size() < 4:
		var lt := OmniLight3D.new()
		lt.position = pos + Vector3(0.0, 0.15, 0.0)
		lt.light_color = Color(1.0, 0.48, 0.12)
		lt.light_energy = 5.2 if heavy else 3.0
		lt.omni_range = 5.5
		lt.shadow_enabled = false
		add_child(lt)
		_flashes.append({"light": lt, "life": 0.28, "max_life": 0.28, "peak": lt.light_energy})

func plant_ground_fire_arrow(arrow_ps: PackedScene, soldier_ref, pos: Vector3, vel: Vector3, is_fire: bool) -> void:
	var arr := arrow_ps.instantiate() as Node3D
	soldier_ref.style_mark(arr)
	var d := vel.normalized() if vel.length_squared() > 0.05 else Vector3(0.0, -1.0, 0.0)
	add_child(arr)
	arr.position = pos - d * 0.16
	var up := Vector3.UP if absf(d.y) < 0.96 else Vector3.RIGHT
	arr.look_at(arr.position + d, up)
	arr.rotate_object_local(Vector3.UP, PI)
	if is_fire:
		attach_arrow_flame(arr, Vector3(0.0, 0.0, 0.30), 0.26, _ground_arrows.size() < 4)
		spawn_fire_burst(pos, false)
	_ground_arrows.append({"node": arr, "pos": pos, "fire": is_fire, "life": 7.5 if is_fire else 5.0})
	if _ground_arrows.size() > MAX_GROUND_ARROWS:
		var old: Dictionary = _ground_arrows.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node3D).queue_free()

func clear_all() -> void:
	_embers.clear()
	if _ember_mm:
		_ember_mm.visible_instance_count = 0
	for arr in [_plumes, _smokes]:
		for it in arr:
			if is_instance_valid(it["mesh"]):
				(it["mesh"] as Node3D).queue_free()
		arr.clear()
	for fl in _flashes:
		if is_instance_valid(fl["light"]):
			(fl["light"] as Node3D).queue_free()
	_flashes.clear()
	for ga in _ground_arrows:
		if is_instance_valid(ga["node"]):
			(ga["node"] as Node3D).queue_free()
	_ground_arrows.clear()

func step(dt: float, sim_time: float) -> void:
	_sim_t = sim_time
	for sm in _shared_flame_mats:
		sm.set_shader_parameter("time_s", sim_time)

	var keep_n := 0
	for i in range(_embers.size()):
		var e: Dictionary = _embers[i]
		var life := float(e["life"]) - dt
		var v: Vector3 = e["vel"]
		v.y -= 8.5 * dt
		var pos: Vector3 = (e["pos"] as Vector3) + v * dt
		if life <= 0.0 or pos.y < 0.02:
			continue
		var sc: Vector3 = (e["sc"] as Vector3) * maxf(0.84, 1.0 - dt * 1.3)
		e["life"] = life
		e["vel"] = v
		e["pos"] = pos
		e["sc"] = sc
		if keep_n != i:
			_embers[keep_n] = e
		if _ember_mm:
			_ember_mm.set_instance_transform(keep_n, Transform3D(_spark_basis(v, sc), pos))
		keep_n += 1
	if keep_n < _embers.size():
		_embers.resize(keep_n)
	if _ember_mm:
		_ember_mm.visible_instance_count = keep_n

	for i in range(_plumes.size() - 1, -1, -1):
		var p := _plumes[i]
		p["life"] = float(p["life"]) - dt
		var m: MeshInstance3D = p["mesh"]
		if not is_instance_valid(m):
			_plumes.remove_at(i)
			continue
		m.position += (p["vel"] as Vector3) * dt
		var frac := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var env_sc := sin(frac * PI) * 0.75 + frac * 0.35
		var sc := float(p["base_scale"]) * (1.0 + (1.0 - frac) * float(p["grow"])) * maxf(0.08, env_sc)
		m.scale = Vector3(sc, sc * (1.0 + (1.0 - frac) * 0.35), sc)
		if float(p["life"]) <= 0.0:
			m.queue_free()
			_plumes.remove_at(i)

	for i in range(_smokes.size() - 1, -1, -1):
		var s := _smokes[i]
		s["life"] = float(s["life"]) - dt
		var m: MeshInstance3D = s["mesh"]
		if not is_instance_valid(m):
			_smokes.remove_at(i)
			continue
		m.position += (s["vel"] as Vector3) * dt
		m.scale += Vector3.ONE * (float(s["grow"]) * dt)
		var frac := clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		if not _shared_smoke_mats.is_empty():
			var s_idx := clampi(int(roundf(frac * float(int(s.get("max_idx", 6))))), 0, _shared_smoke_mats.size() - 1)
			m.material_override = _shared_smoke_mats[s_idx]
		if float(s["life"]) <= 0.0:
			m.queue_free()
			_smokes.remove_at(i)

	for i in range(_flashes.size() - 1, -1, -1):
		var fl := _flashes[i]
		fl["life"] = float(fl["life"]) - dt
		var lt: OmniLight3D = fl["light"]
		if not is_instance_valid(lt):
			_flashes.remove_at(i)
			continue
		var frac := clampf(float(fl["life"]) / float(fl["max_life"]), 0.0, 1.0)
		lt.light_energy = float(fl["peak"]) * frac * randf_range(0.88, 1.12)
		if float(fl["life"]) <= 0.0:
			lt.queue_free()
			_flashes.remove_at(i)

	for i in range(_ground_arrows.size() - 1, -1, -1):
		var ga := _ground_arrows[i]
		ga["life"] = float(ga["life"]) - dt
		if bool(ga["fire"]) and randf() < dt * 7.5:
			emit_burn_embers(ga["pos"])
		if float(ga["life"]) <= 0.0:
			if is_instance_valid(ga["node"]):
				(ga["node"] as Node3D).queue_free()
			_ground_arrows.remove_at(i)
