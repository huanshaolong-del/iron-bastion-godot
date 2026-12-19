extends RefCounted
class_name WorldBuilder

const WALL_HEIGHT := 9.5
const TOWER_X := 32.0
const TOWER_DECK_Y := 12.2
const REAR_WALL_Z := -28.0
const RING_WALKWAY_X := 20.4
const RING_WALKWAY_W := 3.8

const LADDERS := [
	{"id": "center", "side": "front", "x": 0.0, "width": 2.4, "lanes": 2, "foot_z": 11.4, "top_z": 0.45, "top_y": 9.48, "dir_z": 1.0, "wall_z": -1.6},
]

const REAR_LADDER := {
	"id": "rear_center", "side": "rear", "x": 0.0, "width": 2.6, "lanes": 2,
	"foot_z": -41.6, "top_z": -30.6, "top_y": 9.48, "dir_z": -1.0, "wall_z": -28.6,
}

const INNER_STAIRS := [
	{"id": "west_inner", "x": -11.5, "width": 2.4, "top_z": -4.5, "bot_z": -14.8, "top_y": WALL_HEIGHT},
	{"id": "east_inner", "x":  11.5, "width": 2.4, "top_z": -4.5, "bot_z": -14.8, "top_y": WALL_HEIGHT},
]

var dual_front_active: bool = false
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var brazier_lights: Array[Dictionary] = []
var flame_meshes: Array[Dictionary] = []
var embers_node: GPUParticles3D
var gate_node: Node3D
var gate_iron: MeshInstance3D
var gate_door_body: StaticBody3D
var gate_door_col: CollisionShape3D
var gate_marks_root: Node3D
var gate_scars: Array[Node3D] = []
var gate_outer_z: float = -0.56
var _gate_base_pos: Vector3 = Vector3.ZERO
var _gate_shake_t: float = 0.0
var _gate_stage_cracks: int = 0
var _scar_gouge_mesh: QuadMesh
var _scar_gouge_mat: StandardMaterial3D
var _scar_blood_mesh: QuadMesh
var _scar_blood_mat: StandardMaterial3D
const MAX_GATE_SCARS := 42
var iron_clean: ArrayMesh
var iron_original: Mesh
var host := preload("res://scripts/marching_host.gd").new()
var rear_host = null
var ram_node: Node3D = null
var terrain_node: Node3D
var physics_root: StaticBody3D
var _tent_spots: Array[Vector4] = []
var _pav_spots: Array[Vector3] = []
var _rear_tent_spots: Array[Vector4] = []
var _rear_pav_spots: Array[Vector3] = []
var ram_base_pos: Vector3 = Vector3(0.0, 0.0, 3.58)
var ram_prev_phase: float = 0.0
var ram_struck_this_frame: bool = false

func get_active_ladders() -> Array:
	if dual_front_active:
		return [LADDERS[0], REAR_LADDER]
	return [LADDERS[0]]

func build_world(parent: Node3D, pbr: PBRMaterials) -> void:
	dual_front_active = GameSettings.is_dual_front()
	_setup_atmosphere(parent)
	_build_terrain(parent, pbr)
	_build_fortress(parent, pbr)
	_build_siege_works(parent, pbr)
	_build_nature_and_props(parent, pbr)
	_build_braziers_and_banners(parent, pbr)
	_build_physics_colliders(parent)

func _setup_atmosphere(parent: Node3D) -> void:
	# 1. Real 32-bit Floating-Point Poly Haven HDRI Sky + Cinematic ACES + SSAO + Volumetric Fog + Glow!
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/sky_siege_2k.hdr") as Texture2D
	sky_mat.energy_multiplier = 1.05
	sky.sky_material = sky_mat
	env.sky = sky
	env.sky_rotation = Vector3(0.0, -0.55, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.88
	env.ambient_light_energy = 0.88
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic Bannerlord Color Grading (rich shadow contrast, crisp metallic gleam & clear facial readability)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.tonemap_white = 6.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 1.04

	# Crisp brighter lighting & tighter near shadows always ON; heavy SSAO + Glow + Volumetric Fog + 4-Split Shadows
	# toggleable in Settings ("高画质") so Balanced keeps silky 60-70 FPS on RX 590!
	env.ssao_enabled = false
	env.ssao_radius = 1.05
	env.ssao_intensity = 1.28
	env.ssao_power = 1.40

	env.glow_enabled = false
	env.glow_intensity = 0.42
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.18

	# Atmospheric Northern Calradian Valley Mist (crisp foreground clarity + moody northern-blue mountain depth!)
	env.fog_enabled = true
	env.fog_light_color = Color(0.43, 0.51, 0.62)
	env.fog_sun_scatter = 0.36
	env.fog_density = 0.0021
	env.fog_aerial_perspective = 0.46
	env.fog_sky_affect = 0.20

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

	# 2. Warm Golden-Amber Breaking Late-Afternoon Sunlight with Tight Near-Split Shadows (2x sharper close-up face/armor shadows at 0 extra pass cost!)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.light_color = Color(1.0, 0.85, 0.65)
	sun_light.light_energy = 2.38
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_split_1 = 0.14
	sun_light.directional_shadow_max_distance = 86.0
	sun_light.shadow_bias = 0.028
	sun_light.shadow_normal_bias = 0.90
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
		sun_light.directional_shadow_split_1 = 0.09 if high else 0.14
		sun_light.directional_shadow_max_distance = 135.0 if high else 86.0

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
	terrain_node = _spawn_glb(parent, "res://assets/models/env/siege_valley.glb", pbr, true, false)
	terrain_node.name = "SiegeValley"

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

	# Measure exact outer wooden gate surface Z for millimeter-flush chop & blood-streak scars!
	if gate_node:
		_gate_base_pos = gate_node.position
		if gate_node is MeshInstance3D and (gate_node as MeshInstance3D).mesh:
			var aabb := (gate_node as MeshInstance3D).mesh.get_aabb()
			gate_outer_z = gate_node.position.z + aabb.position.z + aabb.size.z + 0.015
	gate_marks_root = Node3D.new()
	gate_marks_root.name = "GateChopScars"
	parent.add_child(gate_marks_root)
	_init_gate_scar_assets()

	# Monumental Carved Stone Direwolf Heraldic Crests anchoring Upper Gatehouse Hall & Inner Citadel Keep (or Rear Ring-Wall)!
	var crest_mounts := [
		[Vector3(0.0, 12.60,  -3.90), Vector3(1.16, 1.16, 1.00), 0.0],
	]
	if dual_front_active:
		crest_mounts.append([Vector3(0.0, 6.20, -25.25), Vector3(1.24, 1.24, 1.00), 0.0])
		_strip_keep_and_open_ring_junctions(fort)
		_build_ring_wall_extension(fort, pbr)
	else:
		crest_mounts.append([Vector3(0.0, 10.60, -17.80), Vector3(1.42, 1.42, 1.00), 0.0])
	for cm in crest_mounts:
		var crest := _spawn_glb(fort, "res://assets/models/props/gate_stone_crest.glb", pbr, true, true)
		crest.position = cm[0]
		crest.scale = cm[1]
		crest.rotation.y = float(cm[2])

func _strip_mesh_tris(mi: MeshInstance3D, drop_pred: Callable) -> void:
	if not mi or not mi.mesh:
		return
	var orig := mi.mesh
	var new_mesh := ArrayMesh.new()
	var kept_any := false
	for s in range(orig.get_surface_count()):
		var arrays := orig.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		if indices == null or (indices as PackedInt32Array).is_empty():
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, orig.surface_get_material(s))
			kept_any = true
			continue
		var idx_arr: PackedInt32Array = indices
		var keep := PackedInt32Array()
		for i in range(0, idx_arr.size(), 3):
			var mid := (vertices[idx_arr[i]] + vertices[idx_arr[i + 1]] + vertices[idx_arr[i + 2]]) / 3.0
			if bool(drop_pred.call(mid)):
				continue
			keep.append(idx_arr[i])
			keep.append(idx_arr[i + 1])
			keep.append(idx_arr[i + 2])
		if not keep.is_empty():
			arrays[Mesh.ARRAY_INDEX] = keep
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var dst_s := new_mesh.get_surface_count() - 1
			new_mesh.surface_set_material(dst_s, orig.surface_get_material(s))
			kept_any = true
	if kept_any:
		var saved_ovr: Array = []
		for s in range(orig.get_surface_count()):
			saved_ovr.append(mi.get_surface_override_material(s))
		mi.mesh = new_mesh
		for s in range(mini(saved_ovr.size(), new_mesh.get_surface_count())):
			if saved_ovr[s] != null:
				mi.set_surface_override_material(s, saved_ovr[s])

func _strip_keep_and_open_ring_junctions(fort: Node3D) -> void:
	# Surgically remove the rear Norman Keep (z < -15.8), old thin outer side walls behind watchtowers (z < -8.25, |x| > 25),
	# and Front Wall rear oak balustrade bars directly inside the West/East Ring Walkway doorways (|x| in [18.0, 22.8])!
	var drop_keep_and_sides := func(mid: Vector3) -> bool:
		# Cleanly strip entire Norman Keep + all 4 corner turrets & conical roofs (z <= -14.4, |x| <= 14.9);
		# Front Gatehouse ends at z = -10.7 so z < -12.6 leaves 100% of Gatehouse intact with zero courtyard pillars!
		if mid.z < -12.6 and absf(mid.x) < 16.8:
			return true
		if mid.z < -8.25 and absf(mid.x) > 25.0:
			return true
		return false
	for nm in ["Fortress_stone", "Fortress_trim", "Fortress_slate"]:
		var node := fort.find_child(nm, true, false) as MeshInstance3D
		if node:
			_strip_mesh_tris(node, drop_keep_and_sides)
	var oak_node := fort.find_child("Fortress_oak", true, false) as MeshInstance3D
	if oak_node:
		_strip_mesh_tris(oak_node, func(mid: Vector3) -> bool:
			if mid.z < -8.25 and absf(mid.x) > 25.0:
				return true
			# Strip the continuous 60m rear oak balustrade rails & posts (rebuilt cleanly segmented around stairs & walkways!)
			if mid.y > WALL_HEIGHT + 0.04 and mid.y < WALL_HEIGHT + 2.0 and mid.z < -4.85 and mid.z > -5.90:
				return true
			return false
		)

func _st_add_world_box(st: SurfaceTool, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, uv_sc: float) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(sx, sy, sz)
	var arr := bm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var center := Vector3(cx, cy, cz)
	for ii in idxs:
		var p: Vector3 = verts[ii] + center
		var n: Vector3 = norms[ii]
		var ax := absf(n.x)
		var ay := absf(n.y)
		var az := absf(n.z)
		var uv: Vector2
		if az >= ax and az >= ay:
			uv = Vector2(p.x * uv_sc, p.y * uv_sc)
		elif ax >= ay and ax >= az:
			uv = Vector2(p.z * uv_sc, p.y * uv_sc)
		else:
			uv = Vector2(p.x * uv_sc, p.z * uv_sc)
		st.set_normal(n)
		st.set_uv(uv)
		st.add_vertex(p)

func _build_ring_wall_extension(fort: Node3D, pbr: PBRMaterials) -> void:
	# "口字形" Ring-Wall Castle Extension batched into 3 crisp PBR ArrayMeshes (0 extra VRAM, 3 draw calls total!):
	# West/East Connecting Walkways at x = +-20.4 (clear of Watchtower ramps at |x|=22.85..26.70!) + Rear Wall at z = -28.0!
	var st_stone := SurfaceTool.new()
	var st_trim := SurfaceTool.new()
	var st_oak := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. West & East Connecting Stone Curtain Walls + Elevated Walkways (x = +-20.4, z = -4.5 .. -25.5)
	for side in [-1.0, 1.0]:
		var wx: float = side * RING_WALKWAY_X
		_st_add_world_box(st_stone, wx, 4.10, -15.0, 4.4, 10.2, 21.0, 0.26)
		_st_add_world_box(st_oak, wx, WALL_HEIGHT - 0.16, -15.1, RING_WALKWAY_W + 0.04, 0.32, 21.6, 0.45)
		# Horizontal architectural trim bands + outer buttresses
		for sy in [3.65, 8.95]:
			_st_add_world_box(st_trim, wx + side * 2.24, sy, -15.0, 0.24, 0.36, 21.2, 0.34)
			_st_add_world_box(st_trim, wx - side * 2.24, sy, -15.0, 0.22, 0.34, 20.6, 0.34)
		for bz in [-9.5, -15.0, -20.5]:
			_st_add_world_box(st_trim, wx + side * 2.48, 4.4, bz, 0.66, 9.2, 1.35, 0.34)
		# Outer waist-high jumpable stone parapet (h=0.78m) + coping + merlons
		var ox: float = side * 22.26
		_st_add_world_box(st_stone, ox, WALL_HEIGHT + 0.36, -15.3, 0.62, 0.72, 20.2, 0.26)
		_st_add_world_box(st_trim, ox, WALL_HEIGHT + 0.76, -15.3, 0.72, 0.12, 20.3, 0.34)
		for mz in [-7.8, -11.4, -15.0, -18.6, -22.2]:
			_st_add_world_box(st_stone, ox, WALL_HEIGHT + 1.32, mz, 0.64, 1.02, 1.44, 0.26)
			_st_add_world_box(st_trim, ox, WALL_HEIGHT + 1.88, mz, 0.76, 0.16, 1.62, 0.34)
		# Inner courtyard waist-high jumpable stone parapet (h=0.78m) + coping
		var ix: float = side * 18.54
		_st_add_world_box(st_stone, ix, WALL_HEIGHT + 0.36, -15.3, 0.52, 0.72, 20.2, 0.26)
		_st_add_world_box(st_trim, ix, WALL_HEIGHT + 0.76, -15.3, 0.62, 0.12, 20.3, 0.34)
		# Rear corner outer parapet end-caps closing West/East ends of Rear Wall cleanly!
		_st_add_world_box(st_stone, side * 22.35, WALL_HEIGHT + 0.36, REAR_WALL_Z, 0.64, 0.72, 5.2, 0.26)
		_st_add_world_box(st_trim, side * 22.35, WALL_HEIGHT + 0.76, REAR_WALL_Z, 0.74, 0.12, 5.3, 0.34)
		_st_add_world_box(st_stone, side * 22.35, WALL_HEIGHT + 1.32, REAR_WALL_Z, 0.66, 1.02, 1.60, 0.26)
		_st_add_world_box(st_trim, side * 22.35, WALL_HEIGHT + 1.88, REAR_WALL_Z, 0.78, 0.16, 1.76, 0.34)

	# 2. Simplified Rear Battlement Curtain Wall (z = -28.0, x = -22.8 .. +22.8, depth = 5.2m)
	_st_add_world_box(st_stone, 0.0, 4.10, REAR_WALL_Z, 45.6, 10.2, 5.2, 0.26)
	_st_add_world_box(st_oak, 0.0, WALL_HEIGHT - 0.16, REAR_WALL_Z, 44.8, 0.32, 5.0, 0.45)
	# Outer (-Z) battered stone plinths flanking rear ladder breach (clear around x = -2..+2!)
	_st_add_world_box(st_stone, -12.6, 1.2, -31.0, 20.8, 4.4, 0.9, 0.26)
	_st_add_world_box(st_stone,  12.6, 1.2, -31.0, 20.8, 4.4, 0.9, 0.26)
	# Trim stringcourses & outer buttresses along Rear Wall
	for sy in [3.65, 8.95]:
		_st_add_world_box(st_trim, 0.0, sy, -30.72, 45.8, 0.36, 0.36, 0.34)
		_st_add_world_box(st_trim, 0.0, sy, -25.28, 37.0, 0.34, 0.32, 0.34)
	for bx in [-20.4, -13.5, -6.5, 6.5, 13.5, 20.4]:
		_st_add_world_box(st_trim, bx, 4.4, -30.98, 1.38, 9.2, 0.72, 0.34)

	# Outer (North, -Z) jumpable stone parapet (h=0.76m) split around the 2.6m rear ladder breach (x in [-1.55, +1.55])!
	_st_add_world_box(st_stone, -12.075, WALL_HEIGHT + 0.36, -30.32, 21.05, 0.72, 0.72, 0.26)
	_st_add_world_box(st_trim,  -12.075, WALL_HEIGHT + 0.76, -30.32, 21.15, 0.12, 0.82, 0.34)
	_st_add_world_box(st_stone,  12.075, WALL_HEIGHT + 0.36, -30.32, 21.05, 0.72, 0.72, 0.26)
	_st_add_world_box(st_trim,   12.075, WALL_HEIGHT + 0.76, -30.32, 21.15, 0.12, 0.82, 0.34)
	# Low threshold stone sill across rear ladder breach
	_st_add_world_box(st_trim, 0.0, WALL_HEIGHT + 0.12, -30.32, 3.10, 0.24, 0.78, 0.34)
	# Rear merlons + capstones
	for mx in [-21.0, -17.6, -14.2, -10.8, -7.4, -4.0, 4.0, 7.4, 10.8, 14.2, 17.6, 21.0]:
		_st_add_world_box(st_stone, mx, WALL_HEIGHT + 1.32, -30.32, 1.48, 1.02, 0.74, 0.26)
		_st_add_world_box(st_trim,  mx, WALL_HEIGHT + 1.88, -30.32, 1.66, 0.16, 0.86, 0.34)

	# Inner (South, courtyard-facing) jumpable stone parapet (x in [-18.30, +18.30] -> leaves West/East walkways 4.0m wide open!)
	_st_add_world_box(st_stone, 0.0, WALL_HEIGHT + 0.36, -25.60, 36.60, 0.72, 0.56, 0.26)
	_st_add_world_box(st_trim,  0.0, WALL_HEIGHT + 0.76, -25.60, 36.70, 0.12, 0.66, 0.34)

	# 3. Cleanly segmented Front Wall rear timber balustrade (open at BOTH inner oak stairs & West/East Ring Walkways!)
	for rseg in [[-28.4, -22.5], [-18.3, -13.2], [-9.8, -7.2], [7.2, 9.8], [13.2, 18.3], [22.5, 28.4]]:
		var rx0: float = float(rseg[0])
		var rx1: float = float(rseg[1])
		var rcx := (rx0 + rx1) * 0.5
		var rw := rx1 - rx0
		_st_add_world_box(st_oak, rcx, WALL_HEIGHT + 0.96, -5.25, rw, 0.16, 0.20, 0.45)
		_st_add_world_box(st_oak, rcx, WALL_HEIGHT + 0.48, -5.25, rw, 0.14, 0.16, 0.45)
		_st_add_world_box(st_oak, rx0 + 0.12, WALL_HEIGHT + 0.54, -5.25, 0.22, 1.08, 0.22, 0.45)
		_st_add_world_box(st_oak, rx1 - 0.12, WALL_HEIGHT + 0.54, -5.25, 0.22, 1.08, 0.22, 0.45)
		if rw > 4.2:
			_st_add_world_box(st_oak, rcx, WALL_HEIGHT + 0.54, -5.25, 0.22, 1.08, 0.22, 0.45)

	var ring_root := Node3D.new()
	ring_root.name = "RingWallExtension"
	fort.add_child(ring_root)
	var batch_defs := [
		["RingWall_Stone", st_stone, pbr.mats["Mat_StoneWall"]],
		["RingWall_Trim",  st_trim,  pbr.mats["Mat_StoneTrim"]],
		["RingWall_Oak",   st_oak,   pbr.mats["Mat_OakPlank"]],
	]
	for bd in batch_defs:
		var st_cur: SurfaceTool = bd[1]
		st_cur.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = String(bd[0])
		mi.mesh = st_cur.commit()
		mi.material_override = bd[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		ring_root.add_child(mi)

	# Rear Wall Wrought-Iron Braziers & Royal Blue Flagpoles (lightweight geometry reusing Mat_DarkIron / Mat_OakPlank!)
	var iron_m: Material = pbr.mats["Mat_DarkIron"]
	var oak_m: Material = pbr.mats["Mat_OakPlank"]
	var ember_m: Material = pbr.mats["Mat_EmberCoal"]
	for bx in [-16.5, -6.5, 6.5, 16.5]:
		var b_stand := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.24
		sc.bottom_radius = 0.34
		sc.height = 1.10
		sc.radial_segments = 8
		b_stand.mesh = sc
		b_stand.position = Vector3(bx, WALL_HEIGHT + 0.55, -29.90)
		b_stand.material_override = iron_m
		ring_root.add_child(b_stand)
		var b_bowl := MeshInstance3D.new()
		var bc := CylinderMesh.new()
		bc.top_radius = 0.48
		bc.bottom_radius = 0.28
		bc.height = 0.42
		bc.radial_segments = 8
		b_bowl.mesh = bc
		b_bowl.position = Vector3(bx, WALL_HEIGHT + 1.22, -29.90)
		b_bowl.material_override = iron_m
		ring_root.add_child(b_bowl)
		var b_coal := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.36
		cc.bottom_radius = 0.24
		cc.height = 0.14
		cc.radial_segments = 8
		b_coal.mesh = cc
		b_coal.position = Vector3(bx, WALL_HEIGHT + 1.40, -29.90)
		b_coal.material_override = ember_m
		ring_root.add_child(b_coal)
	for fx in [-9.5, 9.5]:
		var fp := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.055
		pc.bottom_radius = 0.08
		pc.height = 6.6
		pc.radial_segments = 6
		fp.mesh = pc
		fp.position = Vector3(fx, WALL_HEIGHT + 3.3, -29.85)
		fp.material_override = oak_m
		ring_root.add_child(fp)
		var arm := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(1.35, 0.07, 0.07)
		arm.mesh = ab
		arm.position = Vector3(fx + 0.65, WALL_HEIGHT + 6.35, -29.85)
		arm.material_override = oak_m
		ring_root.add_child(arm)

func _init_gate_scar_assets() -> void:
	# Generate organic tapered sword/axe timber gash + crimson blood-streak decal texture (ZERO boxy sticks!)
	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in range(h):
		var vn := (float(y) + 0.5) / float(h) * 2.0 - 1.0 # -1..1
		for x in range(w):
			var un := (float(x) + 0.5) / float(w) * 2.0 - 1.0 # -1..1
			var taper := maxf(0.0, 1.0 - un * un)
			if taper <= 0.001:
				continue
			# Jagged organic axe-cut centerline offset
			var jag := sin(un * 13.0) * 0.055 + cos(un * 27.0) * 0.028
			var dy := absf(vn - jag)
			var cut_w := 0.075 * pow(taper, 0.72)
			var lip_w := 0.165 * pow(taper, 0.65)
			var blood_w := 0.58 * pow(taper, 0.55) + 0.14 * sin(un * 9.0 + vn * 6.0)
			if dy < cut_w:
				# Deep dark split-timber slash core
				var k := 1.0 - (dy / maxf(0.001, cut_w))
				img.set_pixel(x, y, Color(0.07, 0.025, 0.015, clampf(0.95 * pow(taper, 0.35), 0.0, 0.96)))
			elif dy < lip_w:
				# Splintered pale oak interior edge stained with fresh crimson blood
				var lk := 1.0 - (dy - cut_w) / maxf(0.001, lip_w - cut_w)
				var col := Color(0.46, 0.24, 0.12).lerp(Color(0.36, 0.022, 0.016), 0.45)
				img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf(lk * 0.88 * pow(taper, 0.4), 0.0, 0.90)))
			elif dy < blood_w:
				# Organic arterial blood-streak & dark battle smear tapering softly outward
				var bk := clampf(1.0 - (dy - lip_w) / maxf(0.001, blood_w - lip_w), 0.0, 1.0)
				var n_pat := 0.65 + 0.35 * sin(un * 19.0 + 1.4) * cos(vn * 15.0 - 0.8)
				var ba := clampf(pow(bk, 1.55) * n_pat * 0.76 * pow(taper, 0.45), 0.0, 0.80)
				if ba > 0.02:
					img.set_pixel(x, y, Color(0.38, 0.018, 0.014, ba))
	var scar_tex := ImageTexture.create_from_image(img)

	_scar_gouge_mesh = QuadMesh.new()
	_scar_gouge_mesh.size = Vector2(0.84, 0.42)
	_scar_gouge_mat = StandardMaterial3D.new()
	_scar_gouge_mat.albedo_texture = scar_tex
	_scar_gouge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scar_gouge_mat.roughness = 0.38
	_scar_gouge_mat.metallic = 0.0
	_scar_gouge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_scar_gouge_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var btex := load("res://assets/textures/blood_mist.webp") as Texture2D
	_scar_blood_mesh = QuadMesh.new()
	_scar_blood_mesh.size = Vector2(0.68, 0.68)
	_scar_blood_mat = StandardMaterial3D.new()
	_scar_blood_mat.albedo_texture = btex
	_scar_blood_mat.albedo_color = Color(0.44, 0.020, 0.016, 0.72)
	_scar_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scar_blood_mat.roughness = 0.24
	_scar_blood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_scar_blood_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

func add_gate_chop_scar(hit_pos: Vector3, is_heavy: bool, hp_ratio: float) -> void:
	if not gate_marks_root or not gate_node or not gate_node.visible:
		return
	_gate_shake_t = 0.16 if is_heavy else 0.10
	var gx := clampf(hit_pos.x + randf_range(-0.22, 0.22), -2.18, 2.18)
	var gy := clampf(hit_pos.y + randf_range(-0.18, 0.24), 0.60, 2.65)
	_spawn_single_gate_scar(gx, gy, randf_range(-0.82, 0.82), (1.30 if is_heavy else 0.92) * randf_range(0.85, 1.18), true)

	# Progressive deep structural fissures & heavy battle-blood streaks as gate durability collapses!
	var want_stage := 3 if hp_ratio <= 0.20 else (2 if hp_ratio <= 0.45 else (1 if hp_ratio <= 0.72 else 0))
	while _gate_stage_cracks < want_stage:
		_gate_stage_cracks += 1
		var sx := -1.15 if _gate_stage_cracks == 1 else (1.10 if _gate_stage_cracks == 2 else 0.05)
		var sy := 1.55 if _gate_stage_cracks < 3 else 1.85
		_spawn_single_gate_scar(sx, sy, PI * 0.48 + randf_range(-0.14, 0.14), 2.10, true)
		_spawn_single_gate_scar(sx + randf_range(-0.4, 0.4), sy - 0.35, randf_range(-0.6, 0.6), 1.55, true)

func _spawn_single_gate_scar(gx: float, gy: float, roll: float, scale_k: float, with_blood: bool) -> void:
	if gate_scars.size() >= MAX_GATE_SCARS:
		var old := gate_scars.pop_front() as Node3D
		if is_instance_valid(old):
			old.queue_free()
	var holder := Node3D.new()
	holder.position = Vector3(gx, gy, gate_outer_z + 0.008 + float(gate_scars.size() % 11) * 0.0018)
	holder.rotation.z = roll
	holder.scale = Vector3(scale_k, scale_k, 1.0)

	var gouge := MeshInstance3D.new()
	gouge.mesh = _scar_gouge_mesh
	gouge.material_override = _scar_gouge_mat
	gouge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(gouge)

	if with_blood and randf() < 0.70:
		var blot := MeshInstance3D.new()
		blot.mesh = _scar_blood_mesh
		blot.material_override = _scar_blood_mat
		blot.position = Vector3(randf_range(-0.12, 0.12), randf_range(-0.16, 0.04), 0.004)
		blot.rotation.z = randf_range(-1.4, 1.4)
		blot.scale = Vector3(randf_range(0.75, 1.35), randf_range(0.85, 1.45), 1.0)
		blot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(blot)

	gate_marks_root.add_child(holder)
	gate_scars.append(holder)

func clear_gate_scars() -> void:
	for s in gate_scars:
		if is_instance_valid(s):
			s.queue_free()
	gate_scars.clear()
	_gate_stage_cracks = 0
	_gate_shake_t = 0.0
	if gate_node:
		gate_node.position = _gate_base_pos

func reset_gate() -> void:
	gate_node.visible = true
	if gate_iron.mesh != iron_original: gate_iron.mesh = iron_original
	if gate_door_col: gate_door_col.disabled = false
	if gate_door_body:
		gate_door_body.collision_layer = 1
		if not gate_door_body.is_in_group("nav_world"):
			gate_door_body.add_to_group("nav_world")
	clear_gate_scars()
	if gate_marks_root:
		gate_marks_root.visible = true
	ram_prev_phase = 0.0
	ram_struck_this_frame = false
	if ram_node:
		ram_node.position = ram_base_pos

func open_gate() -> void:
	gate_node.visible = false
	gate_iron.mesh = iron_clean
	if gate_marks_root:
		gate_marks_root.visible = false
	if gate_door_col: gate_door_col.disabled = true
	if gate_door_body:
		gate_door_body.collision_layer = 0
		if gate_door_body.is_in_group("nav_world"):
			gate_door_body.remove_from_group("nav_world")

func update_host(t: float, count: int) -> void:
	if host.multimesh: host.update(t,count)
	if rear_host and rear_host.multimesh:
		rear_host.update(t, mini(200, maxi(60, int(count * 0.65))))

func _build_siege_works(parent: Node3D, pbr: PBRMaterials) -> void:
	var siege_root := Node3D.new()
	siege_root.name = "SiegeWorks"
	parent.add_child(siege_root)

	# 1. Heavy Iron-Hooked Siege Ladders aligned millimeter-exact to climb paths (Front + Rear in Dual-Front mode!)
	for lad in get_active_ladders():
		var l_node := _spawn_glb(siege_root, "res://assets/models/siege/siege_ladder.glb", pbr, true, true)
		var dz: float = absf(float(lad["foot_z"]) - float(lad["top_z"]))
		var dy: float = float(lad["top_y"])
		var length := sqrt(dz * dz + dy * dy)
		var tilt := atan2(dz, dy)
		var is_rear := (String(lad.get("side", "front")) == "rear")
		l_node.position = Vector3(float(lad["x"]), 0.0, float(lad["foot_z"]))
		l_node.rotation = Vector3(-tilt, PI if is_rear else 0.0, 0.0)
		l_node.scale = Vector3(float(lad["width"]), length / 10.0, 1.05)

	# 2. Wheeled siege vehicles (battering ram & siege tower) removed: only human warriors assault ladders!
	ram_node = null
	siege_root.add_child(host)
	if DisplayServer.get_name() != "headless": host.build(_sample_valley_y)

	_rear_tent_spots.clear()
	_rear_pav_spots.clear()
	if dual_front_active:
		# Lightweight 200-man Rear Silhouette Host at z = -56..-68 facing +Z toward Rear Wall (0 new shaders/meshes!)
		rear_host = preload("res://scripts/marching_host.gd").new()
		rear_host.name = "RearMarchingHost"
		rear_host.position = Vector3(0.0, 0.0, -10.0)
		rear_host.rotation.y = PI
		siege_root.add_child(rear_host)
		if DisplayServer.get_name() != "headless":
			rear_host.build(func(lx: float, lz: float) -> float: return _sample_valley_y(-lx, -10.0 - lz))
			rear_host.update(0.0, 200)

		_rear_tent_spots = [
			Vector4(-18.5, 0.2, -52.0, -0.35),
			Vector4( 18.5, 0.2, -52.5,  0.40),
			Vector4(-11.0, 0.3, -57.5,  0.22),
			Vector4( 11.5, 0.3, -57.0, -0.25),
		]
		for rt in _rear_tent_spots:
			var r_tent := _spawn_glb(siege_root, "res://assets/models/siege/siege_tent.glb", pbr, true, true)
			r_tent.position = Vector3(rt.x, _sample_valley_y(rt.x, rt.z), rt.z)
			r_tent.rotation.y = rt.w

		_rear_pav_spots = [
			Vector3(-15.5, 0.0, -45.0),
			Vector3( -7.5, 0.0, -47.0),
			Vector3(  7.5, 0.0, -47.0),
			Vector3( 15.5, 0.0, -45.0),
		]
		for rp in _rear_pav_spots:
			var r_pav := _spawn_glb(siege_root, "res://assets/models/siege/pavise_barricade.glb", pbr, true, true)
			r_pav.position = Vector3(rp.x, _sample_valley_y(rp.x, rp.z), rp.z)
			r_pav.rotation.y = randf_range(-0.24, 0.24)

	# 3. Authentic Medieval Draped War Pavilions on the Siege Encampment Slope!
	_tent_spots = [
		Vector4(-22.0, 0.2, 34.0, 0.35),
		Vector4(-12.5, 0.3, 39.5, -0.20),
		Vector4(10.5,  0.3, 37.5, 0.28),
		Vector4(21.5,  0.2, 33.0, -0.42),
		Vector4(0.5,   0.4, 44.5, 0.08),
		Vector4(-29.0, 0.8, 28.0, 0.65),
	]
	for t in _tent_spots:
		var tent := _spawn_glb(siege_root, "res://assets/models/siege/siege_tent.glb", pbr, true, true)
		tent.position = Vector3(t.x, t.y, t.z)
		tent.rotation.y = t.w

	# 4. Battle-Scarred Timber Archer Pavise Mantlets & Iron-Tipped Stakes!
	_pav_spots = [
		Vector3(-21.0, 0.0, 19.0), Vector3(-11.0, 0.0, 22.5), Vector3(-4.5, 0.0, 26.5),
		Vector3(6.5, 0.0, 23.0),   Vector3(14.5, 0.0, 25.5),  Vector3(21.5, 0.0, 17.5),
		Vector3(-17.0, 0.0, 29.0), Vector3(18.0, 0.0, 29.5),
	]
	for idx in range(_pav_spots.size()):
		var p := _spawn_glb(siege_root, "res://assets/models/siege/pavise_barricade.glb", pbr, true, true)
		p.position = _pav_spots[idx]
		p.rotation.y = PI + randf_range(-0.28, 0.28)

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
			if dual_front_active and absf(tx) < 38.0 and tz > -76.0 and tz <= -42.0:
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
		_add_fire_light(nat, fp + Vector3(0, 0.55, 0), 2.5, 11.5, fi < 2)

	# 5. Medieval Wooden Siege Supply Carts framing Valley Camp & Inner Courtyard Keep (clear of all paths!)
	var cart_defs := [
		[Vector3(-17.8, 0.18, 35.8), 0.72],
		[Vector3( 16.4, 0.18, 35.0), -0.85],
		[Vector3(-14.2 if dual_front_active else -18.0, 0.0, -16.5 if dual_front_active else -15.5), 0.38],
	]
	for sc_def in cart_defs:
		var cart := _spawn_glb(nat, "res://assets/models/props/supply_cart_hero.glb", pbr, true, true)
		cart.position = sc_def[0]
		cart.rotation.y = float(sc_def[1])

	if dual_front_active:
		for i in range(4):
			var rx := (float(i) - 1.5) * 9.5
			var rz := -56.5 - absf(rx) * 0.08
			var rfoot := Vector3(rx, _sample_valley_y(rx, rz), rz)
			var rshaft := MeshInstance3D.new()
			rshaft.mesh = post
			rshaft.position = rfoot + Vector3.UP * 2.65
			rshaft.material_override = pbr.mats.Mat_OakPlank
			nat.add_child(rshaft)
			var rflag := MeshInstance3D.new()
			rflag.mesh = ensign
			rflag.position = rfoot + Vector3(0.65, 3.94, 0.0)
			rflag.rotation.y = rng.randf_range(-0.35, 0.35)
			rflag.material_override = pbr.banner_red_mat
			nat.add_child(rflag)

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
		if absf(x) < 4.8 and z < 38: continue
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
	if dual_front_active:
		for rbp in [
			[Vector3(-6.5,  WALL_HEIGHT + 1.32, -29.90), true],
			[Vector3( 6.5,  WALL_HEIGHT + 1.32, -29.90), true],
			[Vector3(-16.5, WALL_HEIGHT + 1.32, -29.90), false],
			[Vector3( 16.5, WALL_HEIGHT + 1.32, -29.90), false],
		]:
			_add_fire_light(fx, rbp[0], 3.8, 16.0, rbp[1])

	# 6 Wind-Waving Heraldic Royal Blue Banners on Flagpoles (+2 on Rear Wall in Dual-Front!)
	var cloth_plane := PlaneMesh.new()
	cloth_plane.size = Vector2(1.25, 3.6)
	cloth_plane.subdivide_width = 6
	cloth_plane.subdivide_depth = 12
	cloth_plane.orientation = PlaneMesh.FACE_Z

	var flag_spots := [
		Vector3(-10.35, WALL_HEIGHT + 4.6, -0.5),
		Vector3(11.65, WALL_HEIGHT + 4.6, -0.5),
		Vector3(-31.35, TOWER_DECK_Y + 4.8, 2.0),
		Vector3(32.65, TOWER_DECK_Y + 4.8, 2.0),
		Vector3(-4.95, 19.4, -3.1),
		Vector3(6.25, 19.4, -3.1),
	]
	if dual_front_active:
		flag_spots.append(Vector3(-8.85, WALL_HEIGHT + 4.5, -29.85))
		flag_spots.append(Vector3(10.15, WALL_HEIGHT + 4.5, -29.85))
	for fpos in flag_spots:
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
	if _gate_shake_t > 0.0 and gate_node and gate_node.visible:
		_gate_shake_t = maxf(0.0, _gate_shake_t - 0.016)
		var sh := sin(t * 78.0) * _gate_shake_t * 0.24
		gate_node.position = _gate_base_pos + Vector3(sh * 0.4, 0.0, -absf(sh))
		if gate_marks_root:
			gate_marks_root.position = Vector3(sh * 0.4, 0.0, -absf(sh))
	elif gate_node:
		gate_node.position = _gate_base_pos
		if gate_marks_root:
			gate_marks_root.position = Vector3.ZERO

func _build_physics_colliders(parent: Node3D) -> void:
	# Genuine Jolt Physics Static World Colliders so falling ragdolls & clattering shields collide
	# realistically with castle battlements, sloped siege ladders, battering ram roof, and valley hills!
	physics_root = StaticBody3D.new()
	physics_root.name = "WorldPhysicsColliders"
	physics_root.collision_layer = 1
	physics_root.collision_mask = 0
	physics_root.add_to_group("nav_world")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.78
	pm.bounce = 0.14
	physics_root.physics_material_override = pm
	parent.add_child(physics_root)

	# 1. Exact Jolt Triangle Mesh Collider from siege_valley.glb (1:1 match with hills, trenches & courtyard!)
	if terrain_node:
		var tmeshes: Array[MeshInstance3D] = []
		_collect_meshes(terrain_node, tmeshes)
		for mi in tmeshes:
			if mi.mesh:
				var shape := mi.mesh.create_trimesh_shape()
				if shape:
					var col := CollisionShape3D.new()
					col.shape = shape
					col.transform = mi.transform
					physics_root.add_child(col)

	# 2. Fortress Curtain Walls (leaving exact 5.1m gate archway clear), Rampart Deck & Segmented Parapets!
	_add_phys_box(Vector3(-19.2, 4.75, -2.2), Vector3(33.2, 9.5, 5.2)) # x: -35.8 .. -2.6
	_add_phys_box(Vector3( 19.2, 4.75, -2.2), Vector3(33.2, 9.5, 5.2)) # x: +2.6 .. +35.8
	_add_phys_box(Vector3(0.0, 7.65, -2.2), Vector3(5.6, 3.7, 5.2))     # Upper gatehouse lintel (y: 5.8 .. 9.5)
	_add_phys_box(Vector3(0.0, -0.06, -2.0), Vector3(6.0, 0.12, 8.0))   # Flat cobblestone gatehouse threshold slab
	_add_phys_box(Vector3(0.0, WALL_HEIGHT - 0.15, -2.2), Vector3(57.2, 0.30, 5.4)) # Main rampart deck (y=9.5)

	# Breakable Wooden Gate Door as an independent sibling StaticBody3D (toggling "nav_world" + layer 1->0 opens BOTH Jolt & NavMesh!)
	gate_door_body = StaticBody3D.new()
	gate_door_body.name = "BreakableGateDoorBody"
	gate_door_body.collision_layer = 1
	gate_door_body.collision_mask = 0
	gate_door_body.add_to_group("nav_world")
	parent.add_child(gate_door_body)
	gate_door_col = CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(5.3, 5.8, 0.55)
	gate_door_col.shape = gbox
	gate_door_col.position = Vector3(0.0, 2.9, -0.75)
	gate_door_body.add_child(gate_door_col)

	# Front Stone Parapet split cleanly around the SINGLE narrow 2.4m central siege choke (x: -1.46 .. +1.46)!
	# Flush 0.76m stone parapet blocks walking through/off cleanly while staying jumpable (Space+W) AND letting archers fire steeply downward!
	_add_phys_box(Vector3(-14.93, WALL_HEIGHT + 0.38, 0.16), Vector3(26.94, 0.76, 0.74)) # x: -28.40 .. -1.46
	_add_phys_box(Vector3( 14.93, WALL_HEIGHT + 0.38, 0.16), Vector3(26.94, 0.76, 0.74)) # x: +1.46  .. +28.40

	# Rear Timber Balustrade & Gatehouse Hall/Turrets (blocks walk-through 100%, jumpable over 0.80m rear railing into courtyard, 3.4m stair openings clear!)
	if dual_front_active:
		# Split outer rear railing cleanly around West/East Ring Walkway openings (|x| in [18.30, 22.50] -> 4.2m unobstructed junction!)
		_add_phys_box(Vector3(-25.45, WALL_HEIGHT + 0.40, -5.25), Vector3( 5.90, 0.80, 0.42)) # x: -28.40 .. -22.50
		_add_phys_box(Vector3(-15.75, WALL_HEIGHT + 0.40, -5.25), Vector3( 5.10, 0.80, 0.42)) # x: -18.30 .. -13.20
		_add_phys_box(Vector3( -8.50, WALL_HEIGHT + 0.40, -5.25), Vector3( 2.60, 0.80, 0.42)) # x:  -9.80 ..  -7.20
		_add_phys_box(Vector3(  8.50, WALL_HEIGHT + 0.40, -5.25), Vector3( 2.60, 0.80, 0.42)) # x:  +7.20 ..  +9.80
		_add_phys_box(Vector3( 15.75, WALL_HEIGHT + 0.40, -5.25), Vector3( 5.10, 0.80, 0.42)) # x: +13.20 .. +18.30
		_add_phys_box(Vector3( 25.45, WALL_HEIGHT + 0.40, -5.25), Vector3( 5.90, 0.80, 0.42)) # x: +22.50 .. +28.40
	else:
		_add_phys_box(Vector3(-20.80, WALL_HEIGHT + 0.40, -5.25), Vector3(15.20, 0.80, 0.42)) # x: -28.40 .. -13.20
		_add_phys_box(Vector3( -8.50, WALL_HEIGHT + 0.40, -5.25), Vector3( 2.60, 0.80, 0.42)) # x: -9.80  .. -7.20
		_add_phys_box(Vector3(  8.50, WALL_HEIGHT + 0.40, -5.25), Vector3( 2.60, 0.80, 0.42)) # x: +7.20  .. +9.80
		_add_phys_box(Vector3( 20.80, WALL_HEIGHT + 0.40, -5.25), Vector3(15.20, 0.80, 0.42)) # x: +13.20 .. +28.40
	# Solid Twin Gatehouse Cylindrical Turrets (r=1.68 at z=-4.55 -> exact 1:1 stone fit, wide 2.66m walkway z=-2.87..-0.21!) & Upper Gatehouse Stone Hall!
	for t_side in [-1.0, 1.0]:
		var gt_col := CollisionShape3D.new()
		var gt_cyl := CylinderShape3D.new()
		gt_cyl.radius = 1.68
		gt_cyl.height = 14.0
		gt_col.shape = gt_cyl
		gt_col.position = Vector3(t_side * 5.60, 7.00, -4.55)
		physics_root.add_child(gt_col)
	_add_phys_box(Vector3( 0.00, 12.20, -6.80), Vector3(12.6, 6.4, 5.8))

	# 3. Flanking Octagonal Watchtowers (X = +-32m, Z = -2.0m, Y = 12.2m) + 9-Face Perimeter Stone Parapets + Seamless 35-deg Ramps!
	for side in [-1.0, 1.0]:
		var tx: float = side * TOWER_X
		var t_col := CollisionShape3D.new()
		var t_cyl := CylinderShape3D.new()
		t_cyl.radius = 5.30
		t_cyl.height = TOWER_DECK_Y
		t_col.shape = t_cyl
		t_col.position = Vector3(tx, TOWER_DECK_Y * 0.5, -2.0)
		physics_root.add_child(t_col)
		# 9-sided jumpable waist parapet ring (0.78m tall) around tower deck, leaving ONLY the ramp-entry face open!
		var skip_k := 0 if side < 0.0 else 5
		for k in range(10):
			if k == skip_k:
				continue
			var ang := (float(k) / 10.0) * TAU
			var mx := tx + cos(ang) * 4.98
			var mz := -2.0 + sin(ang) * 4.98
			_add_phys_box(Vector3(mx, TOWER_DECK_Y + 0.39, mz), Vector3(3.32, 0.78, 0.72), Vector3(0.0, -ang + PI * 0.5, 0.0))
	# Exact flush 35-deg watchtower ramps: top surface hits (|x|=22.85, y=9.48) -> (|x|=26.70, y=12.20) with 0.000m lip!
	var tw_x0 := 22.85
	var tw_x1 := 26.70
	var tw_y0 := WALL_HEIGHT - 0.02
	var tw_y1 := TOWER_DECK_Y
	var tw_dx := tw_x1 - tw_x0
	var tw_dy := tw_y1 - tw_y0
	var tw_len := sqrt(tw_dx * tw_dx + tw_dy * tw_dy)
	var tw_ang := atan2(tw_dy, tw_dx)
	var tw_half_h := 0.12
	var tw_cx := (tw_x0 + tw_x1) * 0.5 + tw_half_h * sin(tw_ang)
	var tw_cy := (tw_y0 + tw_y1) * 0.5 - tw_half_h * cos(tw_ang)
	_add_phys_box(Vector3(-tw_cx, tw_cy, -2.0), Vector3(tw_len, tw_half_h * 2.0, 3.6), Vector3(0.0, 0.0, -tw_ang))
	_add_phys_box(Vector3( tw_cx, tw_cy, -2.0), Vector3(tw_len, tw_half_h * 2.0, 3.6), Vector3(0.0, 0.0,  tw_ang))

	# 4. Outer Sloped Siege Ladders (Front + Rear in Dual-Front mode! Seamless overlap -> zero ladder-rail snag!)
	for lad in get_active_ladders():
		var is_rear := (String(lad.get("side", "front")) == "rear")
		var dz: float = absf(float(lad["foot_z"]) - float(lad["top_z"]))
		var dy: float = float(lad["top_y"])
		var length := sqrt(dz * dz + dy * dy) + (0.60 if is_rear else 1.05)
		var tilt := atan2(dz, dy)
		var mid_z := (float(lad["foot_z"]) + float(lad["top_z"])) * 0.5 + (-0.22 if is_rear else 0.08)
		var mid_y := dy * 0.5 - (0.24 if is_rear else 0.10)
		var mid := Vector3(float(lad["x"]), mid_y, mid_z)
		_add_phys_box(mid, Vector3(float(lad["width"]) * 1.14, length, 0.34), Vector3(tilt if is_rear else -tilt, 0.0, 0.0))

	# 5. 2 Inner Courtyard Defense Oak Staircases (flush with rampart deck at top_z=-4.5 -> zero protruding side lip!)
	for st in INNER_STAIRS:
		var sx: float = float(st["x"])
		var sw: float = float(st["width"])
		var tz: float = float(st["top_z"])
		var bz: float = float(st["bot_z"])
		var ty: float = float(st["top_y"])
		var dz_s := tz - bz
		var len_s := sqrt(dz_s * dz_s + ty * ty) + 0.30
		var tilt_s := atan2(ty, dz_s)
		_add_phys_box(Vector3(sx, ty * 0.5 - 0.04, (tz + bz) * 0.5), Vector3(sw * 1.04, 0.28, len_s), Vector3(-tilt_s, 0.0, 0.0))

	# 6. Siege Camp Tents & Archer Pavises (gate approach completely open for human gate-choppers!)
	for ts in _tent_spots:
		_add_phys_box(Vector3(ts.x, ts.y + 1.6, ts.z), Vector3(4.2, 3.2, 4.6), Vector3(0.0, ts.w, 0.0))
	for ps in _pav_spots:
		_add_phys_box(Vector3(ps.x, ps.y + 0.9, ps.z), Vector3(2.2, 1.8, 0.45))

	# 6.5 Solid Inner Citadel Keep & Courtyard Flank Stone Walls (OR Full "口字形" Ring-Wall Extension in Dual-Front mode!)
	if dual_front_active:
		# West & East Connecting Stone Walkways (x = +-20.4, flush deck y = WALL_HEIGHT, 3.15m clear sprint width!)
		for side in [-1.0, 1.0]:
			var wx: float = side * RING_WALKWAY_X
			_add_phys_box(Vector3(wx, 4.65, -15.0), Vector3(4.2, 9.30, 21.0))
			_add_phys_box(Vector3(wx, WALL_HEIGHT - 0.15, -15.15), Vector3(4.0, 0.30, 21.5)) # Seamless overlap with front & rear decks!
			_add_phys_box(Vector3(side * 22.26, WALL_HEIGHT + 0.39, -15.3), Vector3(0.64, 0.78, 20.2)) # Outer jumpable parapet
			_add_phys_box(Vector3(side * 18.54, WALL_HEIGHT + 0.39, -15.3), Vector3(0.54, 0.78, 20.2)) # Inner jumpable parapet
			_add_phys_box(Vector3(side * 22.35, WALL_HEIGHT + 0.39, REAR_WALL_Z), Vector3(0.64, 0.78, 5.2)) # Rear outer corner cap
		# Rear Battlement Curtain Wall + Deck + Split Outer Parapet (2.6m Rear Breach at x=0) + Inner Parapet (open at walkways!)
		_add_phys_box(Vector3(0.0, 4.65, REAR_WALL_Z), Vector3(45.6, 9.30, 5.2))
		_add_phys_box(Vector3(0.0, WALL_HEIGHT - 0.15, REAR_WALL_Z), Vector3(45.2, 0.30, 5.4))
		_add_phys_box(Vector3(-12.075, WALL_HEIGHT + 0.38, -30.32), Vector3(21.05, 0.76, 0.72)) # Outer West of rear breach
		_add_phys_box(Vector3( 12.075, WALL_HEIGHT + 0.38, -30.32), Vector3(21.05, 0.76, 0.72)) # Outer East of rear breach
		_add_phys_box(Vector3(0.0, WALL_HEIGHT + 0.39, -25.60), Vector3(36.60, 0.78, 0.56))     # Inner South parapet (x: -18.3..+18.3)
		# Rear Battlefield Tents & Pavises
		for rts in _rear_tent_spots:
			var rty := _sample_valley_y(rts.x, rts.z)
			_add_phys_box(Vector3(rts.x, rty + 1.6, rts.z), Vector3(4.2, 3.2, 4.6), Vector3(0.0, rts.w, 0.0))
		for rps in _rear_pav_spots:
			var rpy := _sample_valley_y(rps.x, rps.z)
			_add_phys_box(Vector3(rps.x, rpy + 0.9, rps.z), Vector3(2.2, 1.8, 0.45))

		# 7. Extended Dual-Front Arena Perimeter Bounds (z: -72.0 .. +46.5)
		_add_phys_box(Vector3(-40.5, 8.0, -12.5), Vector3(1.0, 24.0, 122.0))
		_add_phys_box(Vector3( 40.5, 8.0, -12.5), Vector3(1.0, 24.0, 122.0))
		_add_phys_box(Vector3(0.0, 8.0, -72.0), Vector3(82.0, 24.0, 1.0))
		_add_phys_box(Vector3(0.0, 8.0,  46.5), Vector3(82.0, 24.0, 1.0))
	else:
		_add_phys_box(Vector3(  0.0, 10.0, -26.0), Vector3(24.6, 20.0, 18.8)) # Keep front stone face at z = -16.6
		_add_phys_box(Vector3(-32.0,  6.0, -16.0), Vector3( 4.4, 12.0, 26.0)) # West courtyard wall inner face at x = -29.8
		_add_phys_box(Vector3( 32.0,  6.0, -16.0), Vector3( 4.4, 12.0, 26.0)) # East courtyard wall inner face at x = +29.8

		# 7. Clean Arena Perimeter Bounds (stops anyone falling off the terrain edge)
		_add_phys_box(Vector3(-40.5, 8.0, 10.0), Vector3(1.0, 24.0, 74.0))
		_add_phys_box(Vector3( 40.5, 8.0, 10.0), Vector3(1.0, 24.0, 74.0))
		_add_phys_box(Vector3(0.0, 8.0, -23.5), Vector3(82.0, 24.0, 1.0))
		_add_phys_box(Vector3(0.0, 8.0,  46.5), Vector3(82.0, 24.0, 1.0))

func _add_phys_box(pos: Vector3, sz: Vector3, rot := Vector3.ZERO) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	col.position = pos
	col.rotation = rot
	physics_root.add_child(col)
	return col
