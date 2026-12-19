extends Node3D
class_name SoldierBow

# Smooth 24-segment sculpted composite recurve warbow + live 2-segment dynamic linen bowstring
# + live nocked war arrow that tracks cleanly from the archer's right drawing hand across the left bow grip!
# Shared by the 3rd-person Hero (PlayerAvatar) AND every Ally/Enemy Archer (WarriorUnit).

static var _bow_mesh_cache: ArrayMesh
static var _str_mesh_cache: CylinderMesh
static var _arrow_scene_cache: PackedScene

var bow_mesh_node: MeshInstance3D
var upper_str: MeshInstance3D
var lower_str: MeshInstance3D
var nocked_arrow: Node3D
var flame_node: Node3D
var fire_enabled := false
var fp_right_shelf := false

const TIP_TOP := Vector3(0.0, 0.64, -0.20)
const TIP_BOT := Vector3(0.0, -0.64, -0.20)
const BRACE_NOCK := Vector3(0.0, 0.015, -0.205)
const SHELF_PT := Vector3(0.022, 0.048, 0.015)
const SHELF_PT_FP := Vector3(0.028, 0.044, 0.018) # Authentic Skyrim LEFT-side arrow rest above left thumb/fist so arrow angles cleanly up-left into crosshair!

func build(pbr: PBRMaterials, with_flame := false) -> void:
	name = "SoldierWarbow"
	if not _bow_mesh_cache:
		_bow_mesh_cache = _create_smooth_recurve_mesh(pbr)
	if not _str_mesh_cache:
		_str_mesh_cache = CylinderMesh.new()
		_str_mesh_cache.top_radius = 0.0030
		_str_mesh_cache.bottom_radius = 0.0030
		_str_mesh_cache.height = 1.0
		_str_mesh_cache.radial_segments = 5
	if not _arrow_scene_cache:
		_arrow_scene_cache = load("res://assets/models/weapons/war_arrow.glb") as PackedScene

	bow_mesh_node = MeshInstance3D.new()
	bow_mesh_node.name = "RecurveBowBody"
	bow_mesh_node.mesh = _bow_mesh_cache
	bow_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(bow_mesh_node)

	upper_str = MeshInstance3D.new()
	upper_str.mesh = _str_mesh_cache
	upper_str.material_override = pbr.mats["Mat_Linen"]
	upper_str.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(upper_str)

	lower_str = MeshInstance3D.new()
	lower_str.mesh = _str_mesh_cache
	lower_str.material_override = pbr.mats["Mat_Linen"]
	lower_str.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lower_str)

	if _arrow_scene_cache:
		nocked_arrow = _arrow_scene_cache.instantiate() as Node3D
		pbr.apply_to_tree(nocked_arrow, false)
		var shaft := nocked_arrow.find_child("Arrow_Wood", true, false) as MeshInstance3D
		if shaft:
			shaft.material_override = pbr.mats["Mat_YewWood"]
		add_child(nocked_arrow)

		if with_flame:
			flame_node = Node3D.new()
			flame_node.position = Vector3(0.0, 0.0, 0.45)
			flame_node.visible = false
			var f_out := MeshInstance3D.new()
			var c1 := CylinderMesh.new()
			c1.top_radius = 0.004
			c1.bottom_radius = 0.032
			c1.height = 0.12
			c1.radial_segments = 6
			f_out.mesh = c1
			f_out.position = Vector3(0.0, 0.048, 0.0)
			var m1 := StandardMaterial3D.new()
			m1.albedo_color = Color(1.0, 0.42, 0.06, 0.85)
			m1.emission_enabled = true
			m1.emission = Color(1.0, 0.38, 0.05)
			m1.emission_energy_multiplier = 4.8
			m1.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m1.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			f_out.material_override = m1
			flame_node.add_child(f_out)

			var f_core := MeshInstance3D.new()
			var c2 := SphereMesh.new()
			c2.radius = 0.022
			c2.height = 0.052
			f_core.mesh = c2
			var m2 := StandardMaterial3D.new()
			m2.albedo_color = Color(1.0, 0.90, 0.44)
			m2.emission_enabled = true
			m2.emission = Color(1.0, 0.82, 0.25)
			m2.emission_energy_multiplier = 6.0
			m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			f_core.material_override = m2
			flame_node.add_child(f_core)
			nocked_arrow.add_child(flame_node)

	update_draw_local(0.0, true, 0.0)

static func _create_smooth_recurve_mesh(pbr: PBRMaterials) -> ArrayMesh:
	var st_wood := SurfaceTool.new()
	var st_grip := SurfaceTool.new()
	var st_brass := SurfaceTool.new()
	var st_horn := SurfaceTool.new()
	for st in [st_wood, st_grip, st_brass, st_horn]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var slices := 24
	var segs := 8
	var rings: Array[Dictionary] = []
	for i in range(slices + 1):
		var u := (float(i) / float(slices)) * 2.0 - 1.0
		var au := absf(u)
		var y := u * 0.64
		# Authentic Turkish/Nordic composite recurve S-profile (+Z belly forward, tips recurve to -0.20 Z)
		var z_c := -0.20 * pow(au, 1.85) + 0.036 * sin(au * PI)
		var hw := lerpf(0.020, 0.008, pow(au, 1.25))
		var hd := lerpf(0.023, 0.009, pow(au, 1.2))
		if au < 0.18:
			hw *= 1.15
			hd *= 1.18
		var pts: Array = []
		for j in range(segs + 1):
			var a := (float(j) / float(segs)) * TAU
			var nx := cos(a)
			var nz := sin(a)
			var nrm := Vector3(nx / maxf(0.004, hw), 0.0, nz / maxf(0.004, hd)).normalized()
			pts.append({
				"pos": Vector3(nx * hw, y, z_c + nz * hd),
				"nrm": nrm,
				"uv": Vector2(float(j) / float(segs) * 2.0, (u + 1.0) * 2.5),
			})
		rings.append({"au": au, "pts": pts})

	for i in range(slices):
		var r0: Array = rings[i]["pts"]
		var r1: Array = rings[i + 1]["pts"]
		var mid_au: float = (float(rings[i]["au"]) + float(rings[i + 1]["au"])) * 0.5
		var target_st: SurfaceTool
		if mid_au < 0.16:
			target_st = st_grip
		elif mid_au < 0.21 or (mid_au > 0.84 and mid_au <= 0.90):
			target_st = st_brass
		elif mid_au > 0.90:
			target_st = st_horn
		else:
			target_st = st_wood
		for j in range(segs):
			var p00: Dictionary = r0[j]
			var p01: Dictionary = r0[j + 1]
			var p10: Dictionary = r1[j]
			var p11: Dictionary = r1[j + 1]
			for p in [p00, p01, p10, p01, p11, p10]:
				target_st.set_normal(p["nrm"])
				target_st.set_uv(p["uv"])
				target_st.add_vertex(p["pos"])

	var mesh := ArrayMesh.new()
	var pairs := [
		[st_wood, pbr.mats["Mat_YewWood"]],
		[st_grip, pbr.mats["Mat_Leather"]],
		[st_brass, pbr.mats["Mat_BrassTrim"]],
		[st_horn, pbr.mats["Mat_Horn"]],
	]
	for pair in pairs:
		var st: SurfaceTool = pair[0]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, pair[1])
	return mesh

func set_fire_enabled(enabled: bool) -> void:
	fire_enabled = enabled
	if flame_node:
		flame_node.visible = enabled

func update_draw_world(right_hand_world: Vector3, draw_amt: float, show_arrow: bool, t: float) -> void:
	# Pulls the dynamic bowstring directly toward the archer's right drawing hand (clamped to authentic draw geometry)!
	if not is_inside_tree():
		return
	var nock_local := BRACE_NOCK
	if draw_amt > 0.02:
		var rh_loc := to_local(right_hand_world)
		# Clamp local hand target into physically valid rear draw cone (-Z behind bow) so string never kinks
		var pull_z := clampf(rh_loc.z, -0.72, BRACE_NOCK.z)
		var pull_x := clampf(rh_loc.x, -0.14, 0.14)
		var pull_y := clampf(rh_loc.y, -0.14, 0.16)
		var target_nock := Vector3(pull_x, pull_y, pull_z)
		nock_local = BRACE_NOCK.lerp(target_nock, clampf(draw_amt, 0.0, 1.0))
	_apply_string_and_arrow(nock_local, show_arrow, t)

func update_draw_local(draw_amt: float, show_arrow: bool, t: float) -> void:
	var pull := clampf(draw_amt, 0.0, 1.0)
	var nock_local := BRACE_NOCK + Vector3(0.0, 0.0, -0.44 * pull)
	_apply_string_and_arrow(nock_local, show_arrow, t)

func _apply_string_and_arrow(nock_local: Vector3, show_arrow: bool, t: float) -> void:
	_align_seg(upper_str, TIP_TOP, nock_local)
	_align_seg(lower_str, TIP_BOT, nock_local)
	if nocked_arrow:
		nocked_arrow.visible = show_arrow
		if show_arrow:
			var shelf := SHELF_PT_FP if fp_right_shelf else SHELF_PT
			var aim_dir := (shelf - nock_local).normalized()
			if aim_dir.length_squared() < 0.01:
				aim_dir = Vector3(0.0, 0.0, 1.0)
			# war_arrow.glb tail is at local z = -0.46 -> place tail millimeter-exact on the bowstring nock!
			nocked_arrow.position = nock_local + aim_dir * 0.462
			nocked_arrow.basis = Basis.looking_at(aim_dir, Vector3.UP, true)
			if flame_node:
				flame_node.visible = fire_enabled
				if fire_enabled:
					var flk := 0.85 + 0.25 * sin(t * 28.0)
					flame_node.scale = Vector3.ONE * flk

func _align_seg(mesh_node: MeshInstance3D, p0: Vector3, p1: Vector3) -> void:
	if not mesh_node:
		return
	var diff := p1 - p0
	var length := maxf(0.01, diff.length())
	mesh_node.position = (p0 + p1) * 0.5
	var dir := diff / length
	var ref := Vector3.RIGHT if absf(dir.y) > 0.96 else Vector3.UP
	var x_ax := dir.cross(ref).normalized()
	var z_ax := x_ax.cross(dir).normalized()
	mesh_node.basis = Basis(x_ax, dir * length, z_ax)

# Runtime archer skeleton posture corrector!
# Fixes two universal issues in the baked bow_draw clip across all 9 character GLBs:
#   1. RightHand pulled 16cm behind the skull instead of anchoring cleanly at the right cheekbone/jaw.
#   2. LeftHand sat open palm-forward through the bow instead of gripping cleanly from the side.
static func apply_archer_pose_correction(skeleton: Skeleton3D, draw_amt: float, aim_pitch := 0.0) -> void:
	if not skeleton:
		return
	var b_lhand := skeleton.find_bone("LeftHand")
	var b_rarm := skeleton.find_bone("RightArm")
	var b_rfore := skeleton.find_bone("RightForeArm")
	var b_rhand := skeleton.find_bone("RightHand")

	# 1. Roll LeftHand inward slightly so fingers cradle the bow riser instead of slicing flat through it
	if b_lhand >= 0:
		var q_lh := skeleton.get_bone_pose_rotation(b_lhand)
		skeleton.set_bone_pose_rotation(b_lhand, (q_lh * Quaternion.from_euler(Vector3(0.08, 0.22, -0.32))).normalized())

	# 2. Bring RightArm & RightForeArm forward & level so RightHand anchors right on the bowstring nock at the cheekbone!
	if b_rarm >= 0 and b_rfore >= 0:
		var w := clampf(draw_amt, 0.0, 1.0)
		var q_ra := skeleton.get_bone_pose_rotation(b_rarm)
		var q_rf := skeleton.get_bone_pose_rotation(b_rfore)
		if w > 0.05:
			skeleton.set_bone_pose_rotation(b_rarm, (q_ra * Quaternion.from_euler(Vector3(0.14 * w, 0.36 * w, -0.10 * w))).normalized())
			skeleton.set_bone_pose_rotation(b_rfore, (q_rf * Quaternion.from_euler(Vector3(0.14 * w, 0.24 * w, 0.0))).normalized())
			if b_rhand >= 0:
				var q_rh := skeleton.get_bone_pose_rotation(b_rhand)
				skeleton.set_bone_pose_rotation(b_rhand, (q_rh * Quaternion.from_euler(Vector3(0.0, -0.25 * w, 0.18 * w))).normalized())
		else:
			# Relaxed low-ready stance when holding bow at rest (RightHand relaxed by bowstring/hip instead of raised by shoulder!)
			skeleton.set_bone_pose_rotation(b_rarm, (q_ra * Quaternion.from_euler(Vector3(0.28, 0.18, 0.24))).normalized())
			skeleton.set_bone_pose_rotation(b_rfore, (q_rf * Quaternion.from_euler(Vector3(0.16, 0.20, 0.0))).normalized())

	# 3. Optional subtle aim pitch on LeftArm when Hero aims down steeply at siege ladders
	if absf(aim_pitch) > 0.01:
		var b_larm := skeleton.find_bone("LeftArm")
		if b_larm >= 0:
			var q_la := skeleton.get_bone_pose_rotation(b_larm)
			skeleton.set_bone_pose_rotation(b_larm, (q_la * Quaternion.from_euler(Vector3(clampf(-aim_pitch * 0.28, -0.32, 0.25), 0.0, 0.0))).normalized())
