extends Node3D
class_name FirstPersonBow

var bow_pivot: Node3D
var bow_mesh: Node3D
var upper_str: MeshInstance3D
var lower_str: MeshInstance3D
var nocked_arrow: Node3D
var gauntlet_mesh: Node3D

var base_pos := Vector3(-0.26, -0.22, -0.52)
var draw_pos := Vector3(-0.15, -0.15, -0.46)

func build(pbr: PBRMaterials) -> void:
	bow_pivot = Node3D.new()
	bow_pivot.position = base_pos
	bow_pivot.scale = Vector3.ONE * 0.42
	add_child(bow_pivot)

	# 1. Sculpted Laminated Yew Composite Recurve Warbow!
	var bow_ps := load("res://assets/models/weapons/warbow.glb") as PackedScene
	if bow_ps:
		bow_mesh = bow_ps.instantiate() as Node3D
		pbr.apply_to_tree(bow_mesh, false)
		var static_str := bow_mesh.find_child("Bow_String", true, false) as Node3D
		if static_str:
			static_str.visible = false
		bow_mesh.rotation = Vector3(0.0, PI, -0.28)
		bow_pivot.add_child(bow_mesh)

	# 2. Sleek Leather-Wrapped Bow Grip + Articulated Forged-Steel Archer Vambrace & Fingers!
	gauntlet_mesh = Node3D.new()
	var steel_mat: Material = pbr.mats["Mat_Steel"]
	var leather_mat: Material = pbr.mats["Mat_Leather"]

	# Wrapped dark leather bow riser grip around center of warbow
	var riser := MeshInstance3D.new()
	var r_cyl := CylinderMesh.new()
	r_cyl.top_radius = 0.025
	r_cyl.bottom_radius = 0.026
	r_cyl.height = 0.16
	riser.mesh = r_cyl
	riser.material_override = leather_mat
	riser.rotation = Vector3(0.0, 0.0, -0.28)
	gauntlet_mesh.add_child(riser)

	# Forged-steel bracer forearm angled naturally down-left out of camera corner
	var cuff := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = 0.036
	c_cyl.bottom_radius = 0.050
	c_cyl.height = 0.34
	cuff.mesh = c_cyl
	cuff.material_override = steel_mat
	cuff.rotation = Vector3(1.22, 0.32, -0.24)
	cuff.position = Vector3(-0.075, -0.15, 0.15)
	gauntlet_mesh.add_child(cuff)

	# Dark leather archer shooting glove palm & 4 curled fingers hugging bow riser cleanly
	var palm := MeshInstance3D.new()
	var p_box := BoxMesh.new()
	p_box.size = Vector3(0.048, 0.095, 0.062)
	palm.mesh = p_box
	palm.material_override = leather_mat
	palm.position = Vector3(-0.022, -0.015, 0.012)
	palm.rotation = Vector3(0.12, 0.18, -0.28)
	gauntlet_mesh.add_child(palm)

	for fi in range(4):
		var finger := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.011
		fc.bottom_radius = 0.012
		fc.height = 0.056
		finger.mesh = fc
		finger.material_override = leather_mat
		finger.rotation = Vector3(0.0, 0.0, PI * 0.5 - 0.28)
		finger.position = Vector3(0.008, 0.030 - float(fi) * 0.021, -0.012)
		gauntlet_mesh.add_child(finger)
	bow_pivot.add_child(gauntlet_mesh)

	# 3. Crisp Thin 2-Segment V-Flexing Linen Bowstring!
	var str_mat: Material = pbr.mats["Mat_Linen"]
	var str_cyl := CylinderMesh.new()
	str_cyl.top_radius = 0.0022
	str_cyl.bottom_radius = 0.0022
	str_cyl.height = 1.0
	upper_str = MeshInstance3D.new()
	upper_str.mesh = str_cyl
	upper_str.material_override = str_mat
	bow_pivot.add_child(upper_str)

	lower_str = MeshInstance3D.new()
	lower_str.mesh = str_cyl
	lower_str.material_override = str_mat
	bow_pivot.add_child(lower_str)

	# 4. Nocked Steel-Broadhead Crimson-Fletched War Arrow!
	var arr_ps := load("res://assets/models/weapons/war_arrow.glb") as PackedScene
	if arr_ps:
		nocked_arrow = arr_ps.instantiate() as Node3D
		pbr.apply_to_tree(nocked_arrow, false)
		var fl := nocked_arrow.find_child("Arrow_Fletch", true, false) as MeshInstance3D
		if fl:
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = Color(0.76, 0.16, 0.14)
			rmat.roughness = 0.88
			fl.set_surface_override_material(0, rmat)
		nocked_arrow.rotation = Vector3(0.0, PI, 0.0)
		bow_pivot.add_child(nocked_arrow)

func update_state(charge: float, recoil: float, nock: float, fatigue: float, walk_bob: float, t: float) -> void:
	if not bow_pivot or not bow_mesh:
		return
	var bob_x := sin(t * 7.5) * 0.008 * walk_bob
	var bob_y := absf(cos(t * 7.5)) * 0.009 * walk_bob
	var trem_x := sin(t * 31.0) * 0.007 * fatigue
	var trem_y := cos(t * 27.0) * 0.007 * fatigue
	var nock_dip := sin(clampf(1.0 - nock, 0.0, 1.0) * PI) * 0.10

	bow_pivot.position = base_pos.lerp(draw_pos, charge) + Vector3(bob_x + trem_x, bob_y + trem_y - nock_dip + recoil * 0.02, recoil * 0.05)
	bow_pivot.rotation = Vector3(recoil * 0.14 - nock_dip * 1.2, -0.08 * charge, 0.03 * sin(t * 2.0))

	# Compute exact upper & lower horn nock tips directly from bow_mesh.transform so bowstring stays millimeter-glued!
	var top_tip: Vector3 = bow_mesh.transform * Vector3(0.0, 0.61, -0.22)
	var bot_tip: Vector3 = bow_mesh.transform * Vector3(0.0, -0.61, -0.22)
	var mid_str: Vector3 = (top_tip + bot_tip) * 0.5
	var twang := sin(recoil * 42.0) * recoil * 0.035
	var pull_z := mid_str.z + charge * 0.34 + twang
	var nock_pt := Vector3(mid_str.x + 0.024, mid_str.y + 0.014, pull_z)

	_align_string(upper_str, top_tip, nock_pt)
	_align_string(lower_str, bot_tip, nock_pt)

	if nocked_arrow:
		nocked_arrow.visible = nock >= 0.35 and recoil < 0.22
		if nocked_arrow.visible:
			var slide := clampf((nock - 0.35) / 0.65, 0.0, 1.0)
			nocked_arrow.position = Vector3(nock_pt.x + (1.0 - slide) * 0.18, nock_pt.y + 0.008 - (1.0 - slide) * 0.12, pull_z - 0.44)

func _align_string(mesh_node: MeshInstance3D, p0: Vector3, p1: Vector3) -> void:
	if not mesh_node:
		return
	var diff := p1 - p0
	var length := maxf(0.01, diff.length())
	mesh_node.position = (p0 + p1) * 0.5
	var dir := diff / length
	var ref := Vector3.RIGHT if absf(dir.y) > 0.96 else Vector3.UP
	var x_ax := dir.cross(ref).normalized()
	var z_ax := x_ax.cross(dir).normalized()
	mesh_node.basis = Basis(x_ax, dir, z_ax).scaled(Vector3(1.0, length, 1.0))
