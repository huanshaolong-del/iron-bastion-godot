extends Node3D
class_name VFXManager

const MAX_BLOOD_DROPS := 180
const MAX_SPARKS := 110
const MAX_DECALS := 45
const MAX_SLASHES := 20
const GRAVITY := 18.5

var blood_drops: Array[Dictionary] = []
var blood_mists: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var fire_bits: Array[Dictionary] = []
var slashes: Array[Dictionary] = []
var decals: Array[MeshInstance3D] = []

var drop_mesh: SphereMesh
var drop_mat: StandardMaterial3D
var mist_mesh: QuadMesh
var mist_tex: Texture2D
var spark_mesh: BoxMesh
var spark_mat: StandardMaterial3D
var fire_mat: StandardMaterial3D
var slash_mesh: QuadMesh
var decal_mesh: QuadMesh
var decal_mat: StandardMaterial3D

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
	spark_mesh.size = Vector3(0.018, 0.018, 0.16)
	spark_mat = StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.92, 0.65)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.72, 0.22)
	spark_mat.emission_energy_multiplier = 5.5

	fire_mat = StandardMaterial3D.new()
	fire_mat.albedo_color = Color(1.0, 0.48, 0.10)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.36, 0.05)
	fire_mat.emission_energy_multiplier = 4.2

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

func spawn_blood(pos: Vector3, hit_vel: Vector3, is_headshot: bool) -> void:
	var dir := hit_vel.normalized() if hit_vel.length_squared() > 0.01 else Vector3(0, 0.2, 1)
	# 1. Translucent arterial blood-mist burst (visceral Warband headshot spray!)
	var mist_n := 3 if is_headshot else 1
	for k in range(mist_n):
		if blood_mists.size() >= 36:
			break
		var q := MeshInstance3D.new()
		q.mesh = mist_mesh
		var mm := StandardMaterial3D.new()
		mm.albedo_texture = mist_tex
		mm.albedo_color = Color(0.36, 0.018, 0.018, 0.76 if is_headshot else 0.56)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		q.material_override = mm
		q.position = pos + dir * (0.08 * float(k)) + Vector3(randf_range(-0.1, 0.1), randf_range(-0.08, 0.12), randf_range(-0.1, 0.1))
		var init_sc := 0.42 if is_headshot else 0.28
		q.scale = Vector3.ONE * init_sc
		add_child(q)
		blood_mists.append({
			"mesh": q, "mat": mm,
			"vel": dir * randf_range(0.8, 2.2) + Vector3(randf_range(-0.4, 0.4), randf_range(0.2, 0.9), randf_range(-0.4, 0.4)),
			"life": 0.36 if is_headshot else 0.26,
			"max_life": 0.36 if is_headshot else 0.26,
			"grow": 2.6 if is_headshot else 1.7,
		})

	# 2. Fine fast-flying arterial spray droplets
	var count := 16 if is_headshot else 7
	for i in range(count):
		if blood_drops.size() >= MAX_BLOOD_DROPS:
			break
		var m := MeshInstance3D.new()
		m.mesh = drop_mesh
		m.material_override = drop_mat
		m.position = pos + Vector3(randf_range(-0.08, 0.08), randf_range(-0.08, 0.08), randf_range(-0.08, 0.08))
		var v := dir * randf_range(2.6, 6.8) + Vector3(randf_range(-2.0, 2.0), randf_range(0.6, 3.4), randf_range(-2.0, 2.0))
		var sc := randf_range(0.65, 1.15) if is_headshot else randf_range(0.45, 0.85)
		m.scale = Vector3(sc, sc * 1.1, sc)
		add_child(m)
		blood_drops.append({"mesh": m, "vel": v, "life": randf_range(0.26, 0.56)})

func spawn_sparks(pos: Vector3, count := 10) -> void:
	for i in range(count):
		if sparks.size() >= MAX_SPARKS:
			break
		var m := MeshInstance3D.new()
		m.mesh = spark_mesh
		m.material_override = spark_mat
		m.position = pos
		var v := Vector3(randf_range(-4.5, 4.5), randf_range(1.5, 5.6), randf_range(-4.5, 4.5))
		add_child(m)
		sparks.append({"mesh": m, "vel": v, "life": randf_range(0.18, 0.38)})

func spawn_slash(pos: Vector3, yaw: float, is_heavy := false) -> void:
	if slashes.size() >= MAX_SLASHES:
		return
	var m := MeshInstance3D.new()
	m.mesh = slash_mesh
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = mist_tex
	sm.albedo_color = Color(0.95, 0.97, 1.0, 0.26)
	sm.emission_enabled = true
	sm.emission = Color(0.90, 0.94, 1.0)
	sm.emission_energy_multiplier = 1.15
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.material_override = sm
	m.position = pos + Vector3(0.0, 1.35 if is_heavy else 1.15, 0.0) + Vector3(sin(yaw), 0.0, cos(yaw)) * 0.85
	m.rotation = Vector3(randf_range(-0.35, 0.35), yaw, randf_range(0.9, 1.4) if is_heavy else randf_range(-0.4, 0.5))
	var sc := 1.45 if is_heavy else 0.95
	m.scale = Vector3(sc * 1.15, sc * 0.65, sc)
	add_child(m)
	slashes.append({"mesh": m, "mat": sm, "life": 0.16, "max_life": 0.16})

func spawn_blood_decal(pos: Vector3, size := 1.0) -> void:
	var m := MeshInstance3D.new()
	m.mesh = decal_mesh
	m.material_override = decal_mat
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
	if fire_bits.size() > 95:
		return
	var m := MeshInstance3D.new()
	m.mesh = drop_mesh
	m.material_override = fire_mat
	m.position = pos
	m.scale = Vector3.ONE * randf_range(5.5, 10.5)
	add_child(m)
	fire_bits.append({"mesh": m, "vel": Vector3(randf_range(-1.0, 1.0), randf_range(2.4, 5.2), randf_range(-1.0, 1.0)), "life": randf_range(0.35, 0.68)})

func clear_all() -> void:
	for arr in [blood_drops, blood_mists, sparks, fire_bits, slashes]:
		for item in arr:
			item["mesh"].queue_free()
		arr.clear()
	for d in decals:
		d.queue_free()
	decals.clear()

func step(dt: float) -> void:
	for i in range(blood_drops.size() - 1, -1, -1):
		var b := blood_drops[i]
		b["life"] -= dt
		var v: Vector3 = b["vel"]
		v.y -= GRAVITY * 0.92 * dt
		b["vel"] = v
		var m: MeshInstance3D = b["mesh"]
		m.position += v * dt
		if b["life"] <= 0.0 or m.position.y < 0.04:
			m.queue_free()
			blood_drops.remove_at(i)

	for i in range(blood_mists.size() - 1, -1, -1):
		var bm := blood_mists[i]
		bm["life"] -= dt
		var m: MeshInstance3D = bm["mesh"]
		m.position += (bm["vel"] as Vector3) * dt
		m.scale += Vector3.ONE * (float(bm["grow"]) * dt)
		var frac := clampf(float(bm["life"]) / float(bm["max_life"]), 0.0, 1.0)
		(bm["mat"] as StandardMaterial3D).albedo_color.a = frac * 0.72
		if bm["life"] <= 0.0:
			m.queue_free()
			blood_mists.remove_at(i)

	for i in range(sparks.size() - 1, -1, -1):
		var sp := sparks[i]
		sp["life"] -= dt
		var v: Vector3 = sp["vel"]
		v.y -= GRAVITY * 0.85 * dt
		sp["vel"] = v
		var m: MeshInstance3D = sp["mesh"]
		m.position += v * dt
		if v.length_squared() > 0.04:
			m.look_at(m.global_position + v, Vector3.UP)
		if sp["life"] <= 0.0:
			m.queue_free()
			sparks.remove_at(i)

	for i in range(slashes.size() - 1, -1, -1):
		var sl := slashes[i]
		sl["life"] -= dt
		var frac := clampf(sl["life"] / sl["max_life"], 0.0, 1.0)
		var sm: StandardMaterial3D = sl["mat"]
		sm.albedo_color.a = frac * 0.34
		if sl["life"] <= 0.0:
			sl["mesh"].queue_free()
			slashes.remove_at(i)

	for i in range(fire_bits.size() - 1, -1, -1):
		var f := fire_bits[i]
		f["life"] -= dt
		var m: MeshInstance3D = f["mesh"]
		m.position += f["vel"] * dt
		m.scale *= maxf(0.85, 1.0 - dt * 2.2)
		if f["life"] <= 0.0:
			m.queue_free()
			fire_bits.remove_at(i)
