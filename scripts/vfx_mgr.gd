extends Node3D
class_name VFXManager

const MAX_BLOOD_DROPS := 180
const MAX_SPARKS := 120
const MAX_SPLINTERS := 64
const MAX_DECALS := 48
const MAX_SLASHES := 20
const MAX_OIL_PLUMES := 72
const MAX_SMOKE := 44
const MAX_FIRE_BITS := 110
const GRAVITY := 18.5

var blood_drops: Array[Dictionary] = []
var blood_mists: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var splinters: Array[Dictionary] = []
var fire_bits: Array[Dictionary] = []
var oil_plumes: Array[Dictionary] = []
var smoke_puffs: Array[Dictionary] = []
var slashes: Array[Dictionary] = []
var decals: Array[MeshInstance3D] = []

var _drop_mm: MultiMesh
var _spark_mm: MultiMesh
var _splinter_mm: MultiMesh
var _fire_bit_mm: MultiMesh

var drop_mesh: SphereMesh
var drop_mat: StandardMaterial3D
var mist_mesh: QuadMesh
var mist_tex: Texture2D
var spark_mesh: BoxMesh
var spark_mat: StandardMaterial3D
var splinter_mesh: BoxMesh
var splinter_mat: StandardMaterial3D
var fire_mat: StandardMaterial3D
var plume_mesh: QuadMesh
var oil_light: OmniLight3D
var oil_light_energy: float = 0.0
var slash_mesh: QuadMesh
var steel_arc_mesh: ArrayMesh
var decal_mesh: QuadMesh
var decal_mat: StandardMaterial3D

# Pre-allocated shared alpha material banks (ZERO per-particle Material.new() -> ZERO D3D12 descriptor churn!)
var _blood_mist_mats: Array[StandardMaterial3D] = []
var _slash_mats: Array[StandardMaterial3D] = []
var _oil_hot_mats: Array[StandardMaterial3D] = []
var _oil_orange_mats: Array[StandardMaterial3D] = []
var _smoke_mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	drop_mesh = SphereMesh.new()
	drop_mesh.radius = 0.011
	drop_mesh.height = 0.042
	drop_mesh.radial_segments = 5
	drop_mesh.rings = 3
	drop_mat = StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.30, 0.012, 0.012)
	drop_mat.roughness = 0.24
	drop_mat.metallic = 0.04

	mist_tex = load("res://assets/textures/blood_mist.webp") as Texture2D
	mist_mesh = QuadMesh.new()
	mist_mesh.size = Vector2(0.72, 0.72)

	spark_mesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.011, 0.011, 0.092)
	spark_mat = StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.94, 0.72)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.78, 0.34)
	spark_mat.emission_energy_multiplier = 3.1

	splinter_mesh = BoxMesh.new()
	splinter_mesh.size = Vector3(0.009, 0.006, 0.082)
	splinter_mat = StandardMaterial3D.new()
	splinter_mat.albedo_texture = load("res://assets/textures/oak_planks_albedo.jpg") as Texture2D
	splinter_mat.albedo_color = Color(0.62, 0.46, 0.30)
	splinter_mat.roughness = 0.88
	splinter_mat.metallic = 0.0

	steel_arc_mesh = _build_steel_arc_mesh()

	fire_mat = StandardMaterial3D.new()
	fire_mat.albedo_color = Color(1.0, 0.56, 0.14)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.42, 0.06)
	fire_mat.emission_energy_multiplier = 5.2

	plume_mesh = QuadMesh.new()
	plume_mesh.size = Vector2(1.45, 1.45)

	oil_light = OmniLight3D.new()
	oil_light.position = Vector3(0.0, 8.8, 3.8)
	oil_light.light_color = Color(1.0, 0.48, 0.12)
	oil_light.light_energy = 0.0
	oil_light.omni_range = 34.0
	oil_light.shadow_enabled = false
	oil_light.visible = false
	add_child(oil_light)

	slash_mesh = QuadMesh.new()
	slash_mesh.size = Vector2(1.45, 0.28)

	decal_mesh = QuadMesh.new()
	decal_mesh.size = Vector2(1.15, 1.15)
	decal_mat = StandardMaterial3D.new()
	decal_mat.albedo_texture = mist_tex
	decal_mat.albedo_color = Color(0.28, 0.015, 0.015, 0.78)
	decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	decal_mat.roughness = 0.28
	decal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_drop_mm = _make_mm(drop_mesh, drop_mat, MAX_BLOOD_DROPS)
	_spark_mm = _make_mm(spark_mesh, spark_mat, MAX_SPARKS)
	_splinter_mm = _make_mm(splinter_mesh, splinter_mat, MAX_SPLINTERS)
	_fire_bit_mm = _make_mm(drop_mesh, fire_mat, MAX_FIRE_BITS)

	# Pre-allocate shared particle alpha banks once at startup (eliminates 100% of runtime D3D12 uniform set churn!)
	for bi in range(8):
		var u := float(bi) / 7.0
		var bm := StandardMaterial3D.new()
		bm.albedo_texture = mist_tex
		bm.albedo_color = Color(0.36, 0.018, 0.018, lerpf(0.08, 0.76, u))
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood_mist_mats.append(bm)

		var oh := StandardMaterial3D.new()
		oh.albedo_texture = mist_tex
		oh.albedo_color = Color(1.0, 0.78, 0.24, lerpf(0.10, 0.92, u))
		oh.emission_enabled = true
		oh.emission = Color(1.0, 0.62, 0.12)
		oh.emission_energy_multiplier = 4.6
		oh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		oh.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		oh.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		oh.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		oh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_oil_hot_mats.append(oh)

		var oo := StandardMaterial3D.new()
		oo.albedo_texture = mist_tex
		oo.albedo_color = Color(1.0, 0.38, 0.06, lerpf(0.10, 0.88, u))
		oo.emission_enabled = true
		oo.emission = Color(1.0, 0.34, 0.05)
		oo.emission_energy_multiplier = 3.8
		oo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		oo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		oo.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		oo.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		oo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_oil_orange_mats.append(oo)

		var sk := StandardMaterial3D.new()
		sk.albedo_texture = mist_tex
		sk.albedo_color = Color(0.12, 0.11, 0.10, lerpf(0.06, 0.54, u))
		sk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sk.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sk.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mats.append(sk)

	for si in range(6):
		var su := float(si) / 5.0
		var slm := StandardMaterial3D.new()
		slm.vertex_color_use_as_albedo = true
		slm.albedo_color = Color(0.92, 0.95, 1.0, lerpf(0.03, 0.30, su))
		slm.emission_enabled = true
		slm.emission = Color(0.82, 0.88, 0.96)
		slm.emission_energy_multiplier = lerpf(0.28, 0.55, su)
		slm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		slm.cull_mode = BaseMaterial3D.CULL_DISABLED
		slm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		slm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_slash_mats.append(slm)

func _make_mm(mesh: Mesh, mat: Material, capacity: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 48.0
	add_child(mmi)
	return mm

func spawn_blood(pos: Vector3, hit_vel: Vector3, is_headshot: bool) -> void:
	var dir := hit_vel.normalized() if hit_vel.length_squared() > 0.01 else Vector3(0, 0.2, 1)
	# 1. Translucent arterial blood-mist burst (visceral Warband headshot spray!)
	var mist_n := 3 if is_headshot else 1
	for k in range(mist_n):
		if blood_mists.size() >= 36 or _blood_mist_mats.is_empty():
			break
		var q := MeshInstance3D.new()
		q.mesh = mist_mesh
		var max_idx := 7 if is_headshot else 5
		q.material_override = _blood_mist_mats[max_idx]
		q.position = pos + dir * (0.08 * float(k)) + Vector3(randf_range(-0.1, 0.1), randf_range(-0.08, 0.12), randf_range(-0.1, 0.1))
		var init_sc := 0.42 if is_headshot else 0.28
		q.scale = Vector3.ONE * init_sc
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		blood_mists.append({
			"mesh": q, "max_idx": max_idx,
			"vel": dir * randf_range(0.8, 2.2) + Vector3(randf_range(-0.4, 0.4), randf_range(0.2, 0.9), randf_range(-0.4, 0.4)),
			"life": 0.36 if is_headshot else 0.26,
			"max_life": 0.36 if is_headshot else 0.26,
			"grow": 2.6 if is_headshot else 1.7,
		})

	# 2. Fine fast-flying arterial spray droplets (MultiMesh batched — ZERO node churn!)
	var count := 16 if is_headshot else 7
	for i in range(count):
		if blood_drops.size() >= MAX_BLOOD_DROPS:
			break
		var p := pos + Vector3(randf_range(-0.08, 0.08), randf_range(-0.08, 0.08), randf_range(-0.08, 0.08))
		var v := dir * randf_range(2.6, 6.8) + Vector3(randf_range(-2.0, 2.0), randf_range(0.6, 3.4), randf_range(-2.0, 2.0))
		var sc := randf_range(0.65, 1.15) if is_headshot else randf_range(0.45, 0.85)
		blood_drops.append({"pos": p, "vel": v, "sc": Vector3(sc, sc * 1.1, sc), "life": randf_range(0.26, 0.56)})

func spawn_sparks(pos: Vector3, count := 10) -> void:
	for i in range(count):
		if sparks.size() >= MAX_SPARKS:
			break
		var v := Vector3(randf_range(-3.6, 3.6), randf_range(1.2, 4.4), randf_range(-3.6, 3.6))
		sparks.append({"pos": pos, "vel": v, "sc": Vector3.ONE, "life": randf_range(0.14, 0.28)})

func spawn_guard_break_flash(pos: Vector3) -> void:
	# Crisp high-contrast white-gold shock sparks distinguishing parry / guard-break cleanly without UI!
	var n := 14
	for i in range(n):
		if sparks.size() >= MAX_SPARKS:
			break
		var ang := (float(i) / float(n)) * TAU + randf_range(-0.12, 0.12)
		var v := Vector3(cos(ang) * randf_range(3.8, 5.4), randf_range(0.8, 3.2), sin(ang) * randf_range(3.8, 5.4))
		sparks.append({"pos": pos, "vel": v, "sc": Vector3(1.1, 1.1, 1.35), "life": randf_range(0.18, 0.30)})

func _build_steel_arc_mesh() -> ArrayMesh:
	# Thin curved cold-steel motion-blur crescent (restrained realistic steel smear, zero neon glow!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var r_in := 0.56
	var r_out := 0.94
	var sweep := deg_to_rad(108.0)
	var start_a := -sweep * 0.5
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := start_a + sweep * u0
		var a1 := start_a + sweep * u1
		# Taper radial thickness at tail & tip, strongest toward leading blade edge (u -> 1)
		var taper0 := sin(u0 * PI) * (0.35 + 0.65 * u0)
		var taper1 := sin(u1 * PI) * (0.35 + 0.65 * u1)
		var ri0 := lerpf(r_out, r_in, taper0)
		var ri1 := lerpf(r_out, r_in, taper1)
		var p_in0 := Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
		var p_out0 := Vector3(sin(a0) * r_out, 0.0, cos(a0) * r_out)
		var p_in1 := Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)
		var p_out1 := Vector3(sin(a1) * r_out, 0.0, cos(a1) * r_out)
		var c_in0 := Color(0.84, 0.88, 0.94, 0.0)
		var c_out0 := Color(0.94, 0.96, 1.0, pow(u0, 1.35) * sin(u0 * PI) * 0.85)
		var c_in1 := Color(0.84, 0.88, 0.94, 0.0)
		var c_out1 := Color(0.94, 0.96, 1.0, pow(u1, 1.35) * sin(u1 * PI) * 0.85)
		st.set_color(c_in0); st.add_vertex(p_in0)
		st.set_color(c_out0); st.add_vertex(p_out0)
		st.set_color(c_out1); st.add_vertex(p_out1)
		st.set_color(c_in0); st.add_vertex(p_in0)
		st.set_color(c_out1); st.add_vertex(p_out1)
		st.set_color(c_in1); st.add_vertex(p_in1)
	return st.commit()

func spawn_wood_splinters(pos: Vector3, hit_dir: Vector3, count := 8, burst_heavy := false) -> void:
	var n_dir := (-hit_dir).normalized() if hit_dir.length_squared() > 0.01 else Vector3(0.0, 0.4, 1.0)
	var lat := Vector3(n_dir.z, 0.0, -n_dir.x).normalized()
	for i in range(count):
		if splinters.size() >= MAX_SPLINTERS:
			break
		var p := pos + Vector3(randf_range(-0.10, 0.10), randf_range(-0.10, 0.10), randf_range(-0.10, 0.10))
		var rot := Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var sc := randf_range(0.55, 0.98) if burst_heavy else randf_range(0.45, 0.78)
		var sv := Vector3(sc * randf_range(0.7, 1.15), sc, sc * randf_range(0.75, 1.2))
		# Bias splinters sideways & downward so oak chips NEVER fly straight across the 1P camera lens!
		var side_sign := 1.0 if (i % 2 == 0) else -1.0
		var spd := randf_range(2.2, 4.4) if burst_heavy else randf_range(1.6, 3.4)
		var vel := n_dir * (spd * 0.32) + lat * (side_sign * randf_range(1.4, 3.4)) + Vector3(0.0, randf_range(0.6, 2.4), 0.0)
		splinters.append({
			"pos": p,
			"rot": rot,
			"sc": sv,
			"vel": vel,
			"rot_vel": Vector3(randf_range(-14.0, 14.0), randf_range(-14.0, 14.0), randf_range(-14.0, 14.0)),
			"life": randf_range(0.32, 0.62),
		})

func spawn_steel_arc(origin: Vector3, forward: Vector3, slash_kind := 0, is_heavy := false) -> void:
	if slashes.size() >= MAX_SLASHES or steel_arc_mesh == null or _slash_mats.is_empty():
		return
	var fwd := Vector3(forward.x, forward.y * 0.45, forward.z).normalized()
	if fwd.length_squared() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	var m := MeshInstance3D.new()
	m.mesh = steel_arc_mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var max_idx := 5 if is_heavy else 3
	m.material_override = _slash_mats[max_idx]
	m.position = origin + fwd * 0.28
	var yaw := atan2(fwd.x, fwd.z)
	var pitch := -asin(clampf(fwd.y, -0.75, 0.75))
	# Orient crescent plane cleanly to match slash_kind: 0=R->L diag, 1=L->R backhand, 2=heavy overhead, 3=L->R rising
	var roll := -0.34 if slash_kind == 0 else (0.28 if slash_kind == 1 else (1.42 if slash_kind == 2 else -0.58))
	var flip_x := -1.0 if (slash_kind == 1 or slash_kind == 3) else 1.0
	m.rotation_order = EULER_ORDER_YXZ
	m.rotation = Vector3(pitch, yaw, roll)
	var sc := 1.24 if is_heavy else 1.02
	m.scale = Vector3(sc * flip_x, sc, sc)
	add_child(m)
	var dur := 0.16 if is_heavy else 0.12
	slashes.append({"mesh": m, "max_idx": max_idx, "life": dur, "max_life": dur, "spin": (4.8 if flip_x > 0.0 else -4.8)})

func spawn_slash(pos: Vector3, yaw: float, is_heavy := false) -> void:
	spawn_steel_arc(pos + Vector3(0.0, 1.25, 0.0), Vector3(sin(yaw), 0.0, cos(yaw)), 2 if is_heavy else 0, is_heavy)

func spawn_blood_decal(pos: Vector3, size := 1.0) -> void:
	var m := MeshInstance3D.new()
	m.mesh = decal_mesh
	m.material_override = decal_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(pos.x + randf_range(-0.22, 0.22), pos.y + 0.035, pos.z + randf_range(-0.22, 0.22))
	m.rotation = Vector3(-PI * 0.5, randf() * TAU, 0.0)
	var s := size * randf_range(0.75, 1.35)
	m.scale = Vector3(s, s * randf_range(0.85, 1.2), 1.0)
	add_child(m)
	decals.append(m)
	if decals.size() > MAX_DECALS:
		var old: MeshInstance3D = decals.pop_front()
		old.queue_free()

func spawn_oil_flame(pos: Vector3) -> void:
	# Dramatic roaring liquid-fire torrent + billowing smoke + blazing ember cascade!
	oil_light_energy = maxf(oil_light_energy, 9.5)
	if oil_plumes.size() < MAX_OIL_PLUMES and not _oil_hot_mats.is_empty():
		var q := MeshInstance3D.new()
		q.mesh = plume_mesh
		var hot := randf() < 0.42
		q.material_override = _oil_hot_mats[7] if hot else _oil_orange_mats[7]
		q.position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.15, 0.25), randf_range(-0.2, 0.2))
		q.scale = Vector3.ONE * randf_range(0.75, 1.35)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		var life := randf_range(0.45, 0.82)
		oil_plumes.append({
			"mesh": q, "hot": hot,
			"vel": Vector3(randf_range(-0.9, 0.9), randf_range(2.2, 5.0), randf_range(0.3, 1.8)),
			"life": life, "max_life": life, "grow": randf_range(1.4, 2.5),
		})

	if smoke_puffs.size() < MAX_SMOKE and randf() < 0.55 and not _smoke_mats.is_empty():
		var sq := MeshInstance3D.new()
		sq.mesh = plume_mesh
		sq.material_override = _smoke_mats[7]
		sq.position = pos + Vector3(randf_range(-0.45, 0.45), 0.45, randf_range(-0.3, 0.3))
		sq.scale = Vector3.ONE * randf_range(0.9, 1.4)
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sq)
		var slife := randf_range(0.85, 1.35)
		smoke_puffs.append({
			"mesh": sq, "max_idx": 7,
			"vel": Vector3(randf_range(-0.8, 0.8), randf_range(2.6, 4.4), randf_range(-0.4, 0.8)),
			"life": slife, "max_life": slife, "grow": 2.4,
		})

	for _k in range(2):
		if fire_bits.size() >= MAX_FIRE_BITS:
			break
		var fp := pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.3), randf_range(-0.25, 0.25))
		fire_bits.append({"pos": fp, "sc": randf_range(6.5, 13.0), "vel": Vector3(randf_range(-1.8, 1.8), randf_range(1.5, 5.8), randf_range(0.5, 2.8)), "life": randf_range(0.38, 0.78)})

func spawn_fire_impact(pos: Vector3) -> void:
	spawn_sparks(pos, 7)
	if oil_plumes.size() < MAX_OIL_PLUMES and not _oil_orange_mats.is_empty():
		var q := MeshInstance3D.new()
		q.mesh = plume_mesh
		q.material_override = _oil_orange_mats[7]
		q.position = pos
		q.scale = Vector3.ONE * 0.48
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		oil_plumes.append({
			"mesh": q, "hot": false,
			"vel": Vector3(randf_range(-0.4, 0.4), randf_range(1.2, 2.4), randf_range(-0.4, 0.4)),
			"life": 0.32, "max_life": 0.32, "grow": 1.6,
		})

func spawn_ram_impact(pos: Vector3) -> void:
	spawn_sparks(pos, 10)
	spawn_wood_splinters(pos, Vector3(0.0, -0.2, 1.0), 14, true)
	for _k in range(3):
		if smoke_puffs.size() >= MAX_SMOKE or _smoke_mats.is_empty():
			break
		var sq := MeshInstance3D.new()
		sq.mesh = plume_mesh
		sq.material_override = _smoke_mats[6]
		sq.position = pos + Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 1.0), randf_range(-0.5, 0.5))
		sq.scale = Vector3.ONE * randf_range(1.1, 1.8)
		sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sq)
		smoke_puffs.append({
			"mesh": sq, "max_idx": 6,
			"vel": Vector3(randf_range(-1.4, 1.4), randf_range(1.2, 2.6), randf_range(0.3, 1.2)),
			"life": 0.95, "max_life": 0.95, "grow": 2.2,
		})

func clear_all() -> void:
	blood_drops.clear()
	sparks.clear()
	splinters.clear()
	fire_bits.clear()
	for mm in [_drop_mm, _spark_mm, _splinter_mm, _fire_bit_mm]:
		if mm:
			mm.visible_instance_count = 0
	for arr in [blood_mists, oil_plumes, smoke_puffs, slashes]:
		for item in arr:
			if is_instance_valid(item["mesh"]):
				item["mesh"].queue_free()
		arr.clear()
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	decals.clear()
	oil_light_energy = 0.0
	if oil_light:
		oil_light.visible = false

func step(dt: float) -> void:
	var n_drop := 0
	for i in range(blood_drops.size()):
		var b: Dictionary = blood_drops[i]
		var life := float(b["life"]) - dt
		var v: Vector3 = b["vel"]
		v.y -= GRAVITY * 0.92 * dt
		var p: Vector3 = (b["pos"] as Vector3) + v * dt
		if life <= 0.0 or p.y < 0.04:
			continue
		b["life"] = life; b["vel"] = v; b["pos"] = p
		if n_drop != i:
			blood_drops[n_drop] = b
		if _drop_mm:
			_drop_mm.set_instance_transform(n_drop, Transform3D(Basis.from_scale(b["sc"] as Vector3), p))
		n_drop += 1
	if n_drop < blood_drops.size():
		blood_drops.resize(n_drop)
	if _drop_mm:
		_drop_mm.visible_instance_count = n_drop

	for i in range(blood_mists.size() - 1, -1, -1):
		var bm := blood_mists[i]
		bm["life"] -= dt
		var m: MeshInstance3D = bm["mesh"]
		m.position += (bm["vel"] as Vector3) * dt
		m.scale += Vector3.ONE * (float(bm["grow"]) * dt)
		var frac := clampf(float(bm["life"]) / float(bm["max_life"]), 0.0, 1.0)
		if not _blood_mist_mats.is_empty():
			var b_idx := clampi(int(roundf(frac * float(int(bm.get("max_idx", 6))))), 0, _blood_mist_mats.size() - 1)
			m.material_override = _blood_mist_mats[b_idx]
		if bm["life"] <= 0.0:
			m.queue_free()
			blood_mists.remove_at(i)

	var n_sp := 0
	for i in range(sparks.size()):
		var sp: Dictionary = sparks[i]
		var life := float(sp["life"]) - dt
		var v: Vector3 = sp["vel"]
		v.y -= GRAVITY * 0.85 * dt
		var p: Vector3 = (sp["pos"] as Vector3) + v * dt
		if life <= 0.0:
			continue
		sp["life"] = life; sp["vel"] = v; sp["pos"] = p
		if n_sp != i:
			sparks[n_sp] = sp
		if _spark_mm:
			var sc: Vector3 = sp["sc"]
			var bas := Basis.from_scale(sc)
			if v.length_squared() > 0.04:
				var vn := v.normalized()
				var up := Vector3.UP if absf(vn.y) < 0.96 else Vector3.RIGHT
				bas = Basis.looking_at(vn, up).scaled_local(sc)
			_spark_mm.set_instance_transform(n_sp, Transform3D(bas, p))
		n_sp += 1
	if n_sp < sparks.size():
		sparks.resize(n_sp)
	if _spark_mm:
		_spark_mm.visible_instance_count = n_sp

	var n_spl := 0
	for i in range(splinters.size()):
		var spw: Dictionary = splinters[i]
		var life := float(spw["life"]) - dt
		var vw: Vector3 = spw["vel"]
		vw.y -= GRAVITY * 0.95 * dt
		var p: Vector3 = (spw["pos"] as Vector3) + vw * dt
		if life <= 0.0 or p.y < 0.03:
			continue
		var rot: Vector3 = (spw["rot"] as Vector3) + (spw["rot_vel"] as Vector3) * dt
		spw["life"] = life; spw["vel"] = vw; spw["pos"] = p; spw["rot"] = rot
		if n_spl != i:
			splinters[n_spl] = spw
		if _splinter_mm:
			_splinter_mm.set_instance_transform(n_spl, Transform3D(Basis.from_euler(rot).scaled_local(spw["sc"] as Vector3), p))
		n_spl += 1
	if n_spl < splinters.size():
		splinters.resize(n_spl)
	if _splinter_mm:
		_splinter_mm.visible_instance_count = n_spl

	for i in range(slashes.size() - 1, -1, -1):
		var sl := slashes[i]
		sl["life"] -= dt
		var frac := clampf(sl["life"] / sl["max_life"], 0.0, 1.0)
		var m_sl: MeshInstance3D = sl["mesh"]
		if not _slash_mats.is_empty():
			var s_idx := clampi(int(roundf(frac * frac * float(int(sl.get("max_idx", 4))))), 0, _slash_mats.size() - 1)
			m_sl.material_override = _slash_mats[s_idx]
		var spin := float(sl.get("spin", 0.0))
		if absf(spin) > 0.01:
			m_sl.rotate_object_local(Vector3.UP, spin * dt)
		if sl["life"] <= 0.0:
			m_sl.queue_free()
			slashes.remove_at(i)

	var n_fb := 0
	for i in range(fire_bits.size()):
		var f: Dictionary = fire_bits[i]
		var life := float(f["life"]) - dt
		var p: Vector3 = (f["pos"] as Vector3) + (f["vel"] as Vector3) * dt
		if life <= 0.0:
			continue
		var sc := float(f["sc"]) * maxf(0.85, 1.0 - dt * 1.9)
		f["life"] = life; f["pos"] = p; f["sc"] = sc
		if n_fb != i:
			fire_bits[n_fb] = f
		if _fire_bit_mm:
			_fire_bit_mm.set_instance_transform(n_fb, Transform3D(Basis.from_scale(Vector3.ONE * sc), p))
		n_fb += 1
	if n_fb < fire_bits.size():
		fire_bits.resize(n_fb)
	if _fire_bit_mm:
		_fire_bit_mm.visible_instance_count = n_fb

	for i in range(oil_plumes.size() - 1, -1, -1):
		var p := oil_plumes[i]
		p["life"] -= dt
		var m: MeshInstance3D = p["mesh"]
		m.position += (p["vel"] as Vector3) * dt
		m.scale += Vector3.ONE * (float(p["grow"]) * dt)
		var frac := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var bank := _oil_hot_mats if bool(p.get("hot", false)) else _oil_orange_mats
		if not bank.is_empty():
			m.material_override = bank[clampi(int(roundf(frac * 7.0)), 0, bank.size() - 1)]
		if p["life"] <= 0.0:
			m.queue_free()
			oil_plumes.remove_at(i)

	for i in range(smoke_puffs.size() - 1, -1, -1):
		var sp := smoke_puffs[i]
		sp["life"] -= dt
		var m: MeshInstance3D = sp["mesh"]
		m.position += (sp["vel"] as Vector3) * dt
		m.scale += Vector3.ONE * (float(sp["grow"]) * dt)
		var frac := clampf(float(sp["life"]) / float(sp["max_life"]), 0.0, 1.0)
		if not _smoke_mats.is_empty():
			var sm_idx := clampi(int(roundf(frac * float(int(sp.get("max_idx", 7))))), 0, _smoke_mats.size() - 1)
			m.material_override = _smoke_mats[sm_idx]
		if sp["life"] <= 0.0:
			m.queue_free()
			smoke_puffs.remove_at(i)

	if oil_light:
		if oil_light_energy > 0.05:
			oil_light.visible = true
			oil_light_energy = maxf(0.0, oil_light_energy - dt * 4.2)
			oil_light.light_energy = oil_light_energy * randf_range(0.84, 1.16)
		else:
			oil_light.visible = false
