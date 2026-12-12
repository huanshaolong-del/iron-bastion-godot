extends RefCounted
class_name WorldBuilder

const WALL_HEIGHT := 9.5
const TOWER_X := 32.0
const TOWER_DECK_Y := 12.2

const LADDERS := [
	{"id": "west",   "x": -15.5, "width": 2.0, "lanes": 1, "foot_z": 10.6, "top_z": 0.45, "top_y": 9.48},
	{"id": "center", "x": 0.0,   "width": 3.4, "lanes": 2, "foot_z": 11.0, "top_z": 0.45, "top_y": 9.48},
	{"id": "east",   "x": 15.5,  "width": 2.0, "lanes": 1, "foot_z": 10.6, "top_z": 0.45, "top_y": 9.48},
]

var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var brazier_lights: Array[Dictionary] = []
var flame_meshes: Array[Dictionary] = []
var embers_node: GPUParticles3D
var gate_node: Node3D
var gate_iron: MeshInstance3D
var iron_clean: ArrayMesh
var iron_original: Mesh
var host := preload("res://scripts/marching_host.gd").new()
var ram_node: Node3D
var ram_base_pos: Vector3 = Vector3(0.0, 0.0, 3.58)
var ram_prev_phase: float = 0.0
var ram_struck_this_frame: bool = false

func build_world(parent: Node3D, pbr: PBRMaterials) -> void:
	_setup_atmosphere(parent)
	_build_terrain(parent, pbr)
	_build_fortress(parent, pbr)
	_build_siege_works(parent, pbr)
	_build_nature_and_props(parent, pbr)
	_build_braziers_and_banners(parent, pbr)

func _setup_atmosphere(parent: Node3D) -> void:
	# 1. Real 32-bit Floating-Point Poly Haven HDRI Sky + Cinematic ACES + SSAO + Volumetric Fog + Glow!
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/sky_siege_1k.hdr") as Texture2D
	sky_mat.energy_multiplier = 1.05
	sky.sky_material = sky_mat
	env.sky = sky
	env.sky_rotation = Vector3(0.0, -0.55, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.92
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic Bannerlord Color Grading
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.91
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.13
	env.adjustment_saturation = 0.96

	# SSAO, Glow & Volumetric Fog default OFF at boot for instant 960 smoothness (1-click toggleable to Movie Quality!)
	env.ssao_enabled = false
	env.ssao_radius = 1.08
	env.ssao_intensity = 1.32
	env.ssao_power = 1.45

	env.glow_enabled = false
	env.glow_intensity = 0.42
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.20

	# Atmospheric Northern Calradian Valley Mist (fast depth fog always ON; heavy volumetric fog toggled with High preset)
	env.fog_enabled = true
	env.fog_light_color = Color(0.47, 0.54, 0.63)
	env.fog_sun_scatter = 0.30
	env.fog_density = 0.0032
	env.fog_aerial_perspective = 0.58
	env.fog_sky_affect = 0.24

	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0040
	env.volumetric_fog_albedo = Color(0.58, 0.61, 0.66)
	env.volumetric_fog_emission = Color(0.02, 0.02, 0.03)
	env.volumetric_fog_anisotropy = 0.58
	env.volumetric_fog_length = 120.0

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)

	# 2. Warm Golden-Amber Breaking Late-Afternoon Sunlight with 2-Split Shadows (4-Split in High preset!)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.85, 0.66)
	sun_light.light_energy = 2.20
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 96.0
	sun_light.shadow_bias = 0.05
	sun_light.shadow_normal_bias = 1.4
	sun_light.look_at_from_position(Vector3(-42.0, 46.0, 38.0), Vector3(0.0, 6.0, 0.0))
	parent.add_child(sun_light)

func set_graphics_preset(high: bool) -> void:
	if not world_env or not world_env.environment:
		return
	var env := world_env.environment
	env.ssao_enabled = high
	env.volumetric_fog_enabled = high
	env.glow_enabled = high
	if sun_light:
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun_light.directional_shadow_max_distance = 135.0 if high else 96.0

func _spawn_glb(parent: Node3D, path: String, pbr: PBRMaterials, apply_pbr := true, cast_shadows := true) -> Node3D:
	var ps := load(path) as PackedScene
	if not ps:
		push_warning("Missing GLB: " + path)
		return Node3D.new()
	var inst := ps.instantiate() as Node3D
	parent.add_child(inst)
	if apply_pbr:
		pbr.apply_to_tree(inst, cast_shadows)
	return inst

func _build_terrain(parent: Node3D, pbr: PBRMaterials) -> void:
	var terr := _spawn_glb(parent, "res://assets/models/env/siege_valley.glb", pbr, true, false)
	terr.name = "SiegeValley"

func _build_fortress(parent: Node3D, pbr: PBRMaterials) -> void:
	var fort := _spawn_glb(parent, "res://assets/models/fortress/iron_bastion_fortress.glb", pbr, true, true)
	fort.name = "IronBastionFortress"
	gate_node = fort.find_child("Fortress_gate",true,false)
	gate_iron = fort.find_child("Fortress_iron",true,false)
	# The original gate straps were merged into the castle metalwork. Preserve the upper grille.
	iron_original = gate_iron.mesh
	var arrays := iron_original.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for i in range(0,indices.size(),3):
		var mid := (vertices[indices[i]]+vertices[indices[i+1]]+vertices[indices[i+2]])/3.0
		if absf(mid.x)<2.62 and mid.y<5.78 and mid.z < -0.58 and mid.z > -0.96: continue
		keep.append_array(indices.slice(i,i+3))
	arrays[Mesh.ARRAY_INDEX] = keep
	iron_clean = ArrayMesh.new()
	iron_clean.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	iron_clean.surface_set_material(0,iron_original.surface_get_material(0))

func reset_gate() -> void:
	gate_node.visible = true
	if gate_iron.mesh != iron_original: gate_iron.mesh = iron_original
	ram_prev_phase = 0.0
	ram_node.position = ram_base_pos

func open_gate() -> void:
	gate_node.visible = false
	gate_iron.mesh = iron_clean

func update_host(t: float, count: int) -> void:
	if host.multimesh: host.update(t,count)

func _build_siege_works(parent: Node3D, pbr: PBRMaterials) -> void:
	var siege_root := Node3D.new()
	siege_root.name = "SiegeWorks"
	parent.add_child(siege_root)

	# 1. 3 Heavy Iron-Hooked Siege Ladders aligned millimeter-exact to climb paths!
	for lad in LADDERS:
		var l_node := _spawn_glb(siege_root, "res://assets/models/siege/siege_ladder.glb", pbr, true, true)
		var dz: float = float(lad["foot_z"]) - float(lad["top_z"])
		var dy: float = float(lad["top_y"])
		var length := sqrt(dz * dz + dy * dy)
		var tilt := atan2(dz, dy)
		l_node.position = Vector3(float(lad["x"]), 0.0, float(lad["foot_z"]))
		l_node.rotation = Vector3(-tilt, 0.0, 0.0)
		l_node.scale = Vector3(float(lad["width"]), length / 10.0, 1.05)

	# 2. Towering 11.5m Wheeled Timber Siege Tower & Roofed Battering Ram!
	var tower := _spawn_glb(siege_root, "res://assets/models/siege/siege_tower.glb", pbr, true, true)
	tower.position = Vector3(24.5, 0.0, 19.5)
	tower.rotation.y = -0.14
	tower.scale = Vector3(1.12, 1.08, 1.12)

	ram_node = _spawn_glb(siege_root, "res://assets/models/siege/battering_ram.glb", pbr, true, true)
	ram_base_pos = Vector3(0.0, 0.0, 3.58)
	ram_node.position = ram_base_pos
	ram_node.rotation.y = 0.0
	siege_root.add_child(host)
	if DisplayServer.get_name() != "headless": host.build(_sample_valley_y)

	# 3. Authentic Medieval Draped War Pavilions on the Siege Encampment Slope!
	var tent_spots := [
		Vector4(-22.0, 0.2, 34.0, 0.35),
		Vector4(-12.5, 0.3, 39.5, -0.20),
		Vector4(10.5,  0.3, 37.5, 0.28),
		Vector4(21.5,  0.2, 33.0, -0.42),
		Vector4(0.5,   0.4, 44.5, 0.08),
		Vector4(-29.0, 0.8, 28.0, 0.65),
	]
	for t in tent_spots:
		var tent := _spawn_glb(siege_root, "res://assets/models/siege/siege_tent.glb", pbr, true, true)
		tent.position = Vector3(t.x, t.y, t.z)
		tent.rotation.y = t.w

	# 4. Battle-Scarred Timber Archer Pavise Mantlets & Iron-Tipped Stakes!
	var pav_spots := [
		Vector3(-21.0, 0.0, 19.0), Vector3(-11.0, 0.0, 22.5), Vector3(-4.5, 0.0, 26.5),
		Vector3(6.5, 0.0, 23.0),   Vector3(14.5, 0.0, 25.5),  Vector3(21.5, 0.0, 17.5),
		Vector3(-17.0, 0.0, 29.0), Vector3(18.0, 0.0, 29.5),
	]
	for idx in range(pav_spots.size()):
		var p := _spawn_glb(siege_root, "res://assets/models/siege/pavise_barricade.glb", pbr, true, true)
		p.position = pav_spots[idx]
		p.rotation.y = randf_range(-0.28, 0.28)

	var stake_spots := [
		Vector3(-23.5, 0.0, 12.5), Vector3(-8.5, 0.0, 11.2), Vector3(8.5, 0.0, 11.2),
		Vector3(23.5, 0.0, 12.5),  Vector3(-19.5, 0.0, 15.5), Vector3(19.5, 0.0, 15.5),
	]
	for s in stake_spots:
		var st := _spawn_glb(siege_root, "res://assets/models/siege/chevaux_stakes.glb", pbr, true, true)
		st.position = s
		st.rotation.y = randf_range(-0.22, 0.22)

func _sample_valley_y(x: float, z: float) -> float:
	# Matches sculpt_siege_and_weapons.py ridged alpine heightfield so every tree & boulder sits grounded!
	var dx_arena := maxf(0.0, absf(x) - 36.0)
	var dz_front := maxf(0.0, z - 46.0)
	var dz_back := maxf(0.0, -48.0 - z)
	var arena_dist := sqrt((dx_arena * 0.90) * (dx_arena * 0.90) + pow(maxf(dz_front * 0.68, dz_back * 0.62), 2.0))
	var ridge_base := maxf(0.0, (arena_dist - 4.0) * 0.34)
	var ridge_pow := minf(34.0, pow(ridge_base, 1.15) * 0.85)
	var r1 := 1.0 - absf(sin(x * 0.026 + z * 0.019 + 0.8))
	var r2 := 1.0 - absf(cos(x * 0.055 - z * 0.044 - 0.3))
	var r3 := sin(x * 0.11 + z * 0.085) * 0.5 + 0.5
	var r4 := cos(x * 0.21 - z * 0.17) * 0.22
	var fbm := 0.52 * r1 + 0.30 * r2 + 0.18 * r3
	var mountain := ridge_pow * (0.55 + 0.68 * fbm) + maxf(0.0, arena_dist - 12.0) * 0.11 * r4
	var flat_x := clampf((absf(x) - 36.0) / 12.0, 0.0, 1.0)
	var flat_z := clampf((z - 12.5) / 8.0, 0.0, 1.0) if z > 0.0 else clampf((-44.0 - z) / 14.0, 0.0, 1.0)
	return mountain * maxf(flat_x, flat_z)

func _build_nature_and_props(parent: Node3D, pbr: PBRMaterials) -> void:
	var nat := Node3D.new()
	nat.name = "NatureAndProps"
	parent.add_child(nat)

	# 1. Real Poly Haven Photogrammetry Rock Cliffs (92m native span!) framing distant valley flanks cleanly!
	var cliff_spots := [
		[Vector3(-68.0, 2.5, 22.0),  Vector3(0.0, 1.48, 0.0),  Vector3(0.65, 1.45, 0.85)],
		[Vector3(68.0,  2.5, 22.0),  Vector3(0.0, -1.48, 0.0), Vector3(0.65, 1.45, 0.85)],
		[Vector3(-56.0, 5.5, 76.0),  Vector3(0.0, 0.75, 0.0),  Vector3(0.75, 1.65, 0.90)],
		[Vector3(56.0,  5.5, 76.0),  Vector3(0.0, -0.75, 0.0), Vector3(0.75, 1.65, 0.90)],
	]
	for cs in cliff_spots:
		var cl := _spawn_glb(nat, "res://assets/models/props/coastal_cliff_01.glb", pbr, false, true)
		cl.position = cs[0]
		cl.rotation = cs[1]
		cl.scale = cs[2]

	# 2. Real Poly Haven Photogrammetry Mossy Boulders (decimated ~2.2k tris, no heavy distant shadow pass!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(20):
		var side := -1.0 if i % 2 == 0 else 1.0
		var bx := side * rng.randf_range(26.0, 68.0) if i < 14 else rng.randf_range(-42.0, 42.0)
		var bz := rng.randf_range(-10.0, 74.0) if i < 14 else rng.randf_range(46.0, 82.0)
		var by := _sample_valley_y(bx, bz) - 0.35
		var src := "res://assets/models/props/boulder_01.glb" if i % 2 == 0 else "res://assets/models/props/rock_moss_set_01.glb"
		var rk := _spawn_glb(nat, src, pbr, false, false)
		rk.position = Vector3(bx, by, bz)
		rk.rotation.y = rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(1.6, 3.6) if i % 2 == 0 else rng.randf_range(2.2, 4.4)
		rk.scale = Vector3(sc, sc * rng.randf_range(0.75, 1.15), sc)

	# 3. 320 GPU-Instanced Northern Alpine Spruce Forest carpeting surrounding ridges & rear foothills (2 Draw Calls total!)
	var tree_ps := load("res://assets/models/props/alpine_spruce.glb") as PackedScene
	if tree_ps:
		var tmp_tree := tree_ps.instantiate()
		pbr.apply_to_tree(tmp_tree, true)
		var tree_meshes: Array[MeshInstance3D] = []
		_collect_meshes(tmp_tree, tree_meshes)

		var transforms: Array[Transform3D] = []
		var attempts := 0
		while transforms.size() < 552 and attempts < 4000:
			attempts += 1
			var tx := rng.randf_range(-122.0, 122.0)
			var tz := rng.randf_range(-98.0, 114.0)
			# Keep fortress courtyard & central siege approach corridor cleanly open!
			if absf(tx) < 40.0 and tz > -42.0 and tz < 50.0:
				continue
			if absf(tx) < 33.0 and tz >= 50.0 and tz < 69.0:
				continue
			var ty := _sample_valley_y(tx, tz) - 0.25
			var sc := rng.randf_range(0.68, 1.16)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(0.0, TAU), rng.randf_range(-0.04, 0.04)))
			b = b.scaled(Vector3(sc*1.18, sc * rng.randf_range(0.88, 1.15), sc*1.18))
			transforms.append(Transform3D(b, Vector3(tx, ty, tz)))

		for mi in tree_meshes:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mi.mesh
			var pine := mi.name == "Spruce_Foliage"
			mm.instance_count = transforms.size() * (2 if pine else 1)
			for idx in range(transforms.size()):
				var tree := transforms[idx]
				mm.set_instance_transform(idx,tree)
				if pine:
					tree.basis *= Basis(Vector3.UP,0.92).scaled(Vector3(0.88,0.936,0.88))
					mm.set_instance_transform(idx+transforms.size(),tree)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = pbr.mats["Mat_SpruceFoliage" if mi.name == "Spruce_Foliage" else "Mat_FirBark"]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nat.add_child(mmi)
		tmp_tree.queue_free()
	_build_field_cover(nat,rng)
	# Dark red standards above each approaching block.
	var ensign := PlaneMesh.new()
	ensign.size = Vector2(1.5,2.6)
	ensign.subdivide_depth = 8
	ensign.orientation = PlaneMesh.FACE_Z
	var post := CylinderMesh.new()
	post.height = 5.3
	post.radial_segments = 6
	post.top_radius = 0.044
	post.bottom_radius = 0.065
	for i in range(8):
		var x := (i-3.5)*6.4
		var z := 48.5+absf(x)*.086
		var foot := Vector3(x,_sample_valley_y(x,z),z)
		var shaft := MeshInstance3D.new()
		shaft.mesh = post
		shaft.position = foot + Vector3.UP*2.65
		shaft.material_override = pbr.mats.Mat_OakPlank
		nat.add_child(shaft)
		var flag := MeshInstance3D.new()
		flag.mesh = ensign
		flag.position = foot+Vector3(.65,3.94,0)
		flag.rotation.y = PI + rng.randf_range(-0.4,.4)
		flag.material_override = pbr.banner_red_mat
		nat.add_child(flag)

	# 4. Real Poly Haven Photogrammetry Barrels, Crates & Stone Fire Pits on Ramparts & Siege Camp!
	var barrel_spots := [
		Vector3(-9.5, WALL_HEIGHT, -4.2), Vector3(9.5, WALL_HEIGHT, -4.2),
		Vector3(-23.5, WALL_HEIGHT, -4.1), Vector3(23.5, WALL_HEIGHT, -4.1),
		Vector3(-32.2, TOWER_DECK_Y, -4.2), Vector3(32.2, TOWER_DECK_Y, -4.2),
	]
	for bp in barrel_spots:
		var br := _spawn_glb(nat, "res://assets/models/props/wooden_barrels_01.glb", pbr, false, false)
		br.position = bp
		br.rotation.y = rng.randf_range(0.0, TAU)
		br.scale = Vector3.ONE * 1.18

	var crate_spots := [
		Vector3(-5.5, WALL_HEIGHT, -4.3), Vector3(5.5, WALL_HEIGHT, -4.3),
		Vector3(-13.2, WALL_HEIGHT, -4.3), Vector3(13.2, WALL_HEIGHT, -4.3),
		Vector3(-15.5, 0.2, 36.0), Vector3(13.5, 0.2, 35.5),
	]
	for cp in crate_spots:
		var cr := _spawn_glb(nat, "res://assets/models/props/wooden_crate_01.glb", pbr, false, false)
		cr.position = cp
		cr.rotation.y = rng.randf_range(0.0, TAU)
		cr.scale = Vector3.ONE * 1.35

	var fire_pits := [Vector3(-16.5, 0.2, 31.0), Vector3(15.5, 0.2, 31.5), Vector3(0.0, 0.3, 39.0)]
	for fi in range(fire_pits.size()):
		var fp: Vector3 = fire_pits[fi]
		var pit := _spawn_glb(nat, "res://assets/models/props/stone_fire_pit.glb", pbr, false, false)
		pit.position = fp
		pit.scale = Vector3.ONE * 1.65
		_add_fire_light(nat, fp + Vector3(0, 0.55, 0), 3.4, 13.0, fi < 2)

func _build_field_cover(parent: Node3D,rng: RandomNumberGenerator) -> void:
	# A single instanced grass draw. Leave the trampled paths to all three ladders clear.
	var tuft := SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(14):
		var p := Vector3(rng.randf_range(-.27,.27),0,rng.randf_range(-.27,.27))
		var width := Vector3(.025,0,0).rotated(Vector3.UP,rng.randf()*TAU)
		var tip := p + Vector3(p.x*.42,rng.randf_range(.10,.38),p.z*.42)
		tuft.set_normal(Vector3.UP)
		tuft.set_color(Color(.035,.041,.012))
		tuft.add_vertex(p-width)
		tuft.add_vertex(p+width)
		tuft.set_color(Color(.31,.29,.093))
		tuft.add_vertex(tip)
	var grass := StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo = true
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.roughness = .96
	tuft.set_material(grass)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft.commit()
	mm.instance_count = 5100
	var n := 0
	for i in range(880):
		var x := rng.randf_range(-43,43)
		var z := rng.randf_range(4,54)
		if minf(absf(x),absf(absf(x)-15.5)) < 3.4 and z<37: continue
		for k in range(10):
			if n >= mm.instance_count: break
			var dx := x+rng.randf_range(-1.4,1.4)
			var dz := z+rng.randf_range(-1.4,1.4)
			var scale := rng.randf_range(.55,1.35)
			var foot := Vector3(dx,_sample_valley_y(dx,dz)-.03,dz)
			mm.set_instance_transform(n,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale),foot))
			mm.set_instance_color(n,Color(rng.randf_range(.43,.89),rng.randf_range(.55,.82),.73))
			n += 1
	mm.visible_instance_count = n
	var clumps := MultiMeshInstance3D.new()
	clumps.multimesh = mm
	clumps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(clumps)

func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)

func _add_fire_light(parent: Node3D, pos: Vector3, energy: float, rng_dist: float, with_light := true) -> void:
	if with_light:
		var light := OmniLight3D.new()
		light.position = pos + Vector3(0.0, 0.35, 0.0)
		light.light_color = Color(1.0, 0.50, 0.14)
		light.light_energy = energy
		light.omni_range = rng_dist
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 42.0
		light.distance_fade_length = 18.0
		parent.add_child(light)
		brazier_lights.append({"light": light, "base": energy, "phase": randf() * TAU})

	# Sculpted multi-tongue roaring medieval flame cluster (tapered dancing tongues, NO oval egg!)
	var cluster := Node3D.new()
	cluster.position = pos
	parent.add_child(cluster)

	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = Color(1.0, 0.36, 0.05, 0.72)
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(1.0, 0.32, 0.04)
	outer_mat.emission_energy_multiplier = 3.6
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color(1.0, 0.86, 0.36, 0.86)
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(1.0, 0.72, 0.18)
	inner_mat.emission_energy_multiplier = 4.4
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var tongues := [
		[Vector3(0.0, 0.24, 0.0),    0.16, 0.56, Vector3(0.04, 0.0, -0.04), inner_mat],
		[Vector3(-0.10, 0.20, 0.06), 0.13, 0.48, Vector3(0.16, 0.4, 0.18),  outer_mat],
		[Vector3(0.11, 0.19, -0.05), 0.13, 0.46, Vector3(-0.14, 1.2, -0.16), outer_mat],
		[Vector3(-0.04, 0.18, -0.10),0.11, 0.42, Vector3(-0.18, 2.1, 0.12), outer_mat],
		[Vector3(0.06, 0.17, 0.09),  0.11, 0.40, Vector3(0.14, 3.0, -0.15), outer_mat],
	]
	for td in tongues:
		var fm := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.008
		cone.bottom_radius = float(td[1])
		cone.height = float(td[2])
		cone.radial_segments = 6
		fm.mesh = cone
		fm.material_override = td[4]
		fm.position = td[0]
		fm.rotation = td[3]
		cluster.add_child(fm)
		flame_meshes.append({"mesh": fm, "phase": randf() * TAU})

func _build_braziers_and_banners(parent: Node3D, pbr: PBRMaterials) -> void:
	var fx := Node3D.new()
	fx.name = "CastleFX"
	parent.add_child(fx)

	# Warm Flickering Firelight on Rampart & Watchtower Braziers (4 real OmniLights + 6 visual flames for 960 & GL3!)
	var braziers := [
		[Vector3(-7.2, WALL_HEIGHT + 1.32, -0.35), true],
		[Vector3(7.2, WALL_HEIGHT + 1.32, -0.35), true],
		[Vector3(-20.0, WALL_HEIGHT + 1.32, -0.35), false],
		[Vector3(20.0, WALL_HEIGHT + 1.32, -0.35), false],
		[Vector3(-29.2, TOWER_DECK_Y + 1.32, 0.8), true],
		[Vector3(29.2, TOWER_DECK_Y + 1.32, 0.8), true],
	]
	for bp in braziers:
		_add_fire_light(fx, bp[0], 4.0, 16.0, bp[1])

	# 6 Wind-Waving Heraldic Royal Blue Banners on Flagpoles!
	var cloth_plane := PlaneMesh.new()
	cloth_plane.size = Vector2(1.25, 3.6)
	cloth_plane.subdivide_width = 6
	cloth_plane.subdivide_depth = 12
	cloth_plane.orientation = PlaneMesh.FACE_Z

	for fpos in [
		Vector3(-10.35, WALL_HEIGHT + 4.6, -0.5),
		Vector3(11.65, WALL_HEIGHT + 4.6, -0.5),
		Vector3(-31.35, TOWER_DECK_Y + 4.8, 2.0),
		Vector3(32.65, TOWER_DECK_Y + 4.8, 2.0),
		Vector3(-4.55, 19.4, -0.2),
		Vector3(5.85, 19.4, -0.2),
	]:
		var b := MeshInstance3D.new()
		b.mesh = cloth_plane
		b.material_override = pbr.banner_blue_mat
		b.position = fpos
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fx.add_child(b)

	# Floating Battlefield Ash & Glowing Embers GPUParticles3D!
	embers_node = GPUParticles3D.new()
	embers_node.amount = 140
	embers_node.lifetime = 5.5
	embers_node.position = Vector3(0.0, WALL_HEIGHT + 1.5, 4.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(30.0, 2.0, 14.0)
	pm.direction = Vector3(0.15, 1.0, 0.12)
	pm.spread = 28.0
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.3, 0.2, 0.2)
	pm.scale_min = 0.04
	pm.scale_max = 0.09
	embers_node.process_material = pm
	var em_mesh := SphereMesh.new()
	em_mesh.radius = 0.5
	em_mesh.height = 1.0
	var em_mat := StandardMaterial3D.new()
	em_mat.albedo_color = Color(1.0, 0.62, 0.18)
	em_mat.emission_enabled = true
	em_mat.emission = Color(1.0, 0.45, 0.10)
	em_mat.emission_energy_multiplier = 4.0
	em_mesh.material = em_mat
	embers_node.draw_pass_1 = em_mesh
	fx.add_child(embers_node)

func update_fx(t: float) -> void:
	for bl in brazier_lights:
		var l: OmniLight3D = bl["light"]
		var base: float = bl["base"]
		var ph: float = bl["phase"]
		l.light_energy = base * (0.86 + 0.16 * sin(t * 11.0 + ph) + 0.08 * sin(t * 23.0 + ph * 2.0))
	for fm in flame_meshes:
		var m: MeshInstance3D = fm["mesh"]
		var ph: float = fm["phase"]
		var s := 0.92 + 0.18 * sin(t * 15.0 + ph)
		m.scale = Vector3(s, s * 1.15, s)
	ram_struck_this_frame = false
	if ram_node and not gate_node.visible:
		ram_node.position = ram_base_pos
	if ram_node and gate_node.visible:
		# Periodic siege ram recoil & forward slam cycle (every 5.2s)
		var cyc := fmod(t, 5.2) / 5.2
		var offset_z := 0.0
		if cyc < 0.72:
			offset_z = lerpf(0.0, 0.72, cyc / 0.72)
		elif cyc < 0.84:
			var lunge := (cyc - 0.72) / 0.12
			offset_z = lerpf(0.72, -0.55, lunge * lunge)
		else:
			offset_z = lerpf(-0.55, 0.0, (cyc - 0.84) / 0.16)
		if ram_prev_phase < 0.84 and cyc >= 0.84:
			ram_struck_this_frame = true
		ram_prev_phase = cyc
		var fwd_dir := Vector3(-sin(ram_node.rotation.y), 0.0, -cos(ram_node.rotation.y))
		ram_node.position = ram_base_pos - fwd_dir * offset_z
