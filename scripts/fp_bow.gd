extends Node3D
class_name FirstPersonBow

var bow_pivot: Node3D
var bow_mesh: Node3D
var upper_str: MeshInstance3D
var lower_str: MeshInstance3D
var nocked_arrow: Node3D
var arrow_flame_node: Node3D
var fire_arrows_on: bool = false
var gauntlet_mesh: Node3D

var base_pos := Vector3(-0.202, -0.156, -0.57)
var draw_pos := Vector3(-0.12, -0.089, -0.54)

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
	var p_box := CapsuleMesh.new()
	p_box.radius = 0.048
	p_box.height = 0.138
	palm.mesh = p_box
	palm.material_override = leather_mat
	palm.position = Vector3(-0.022, -0.015, 0.012)
	palm.rotation = Vector3(0.12, 0.18, -0.28)
	gauntlet_mesh.add_child(palm)

	for fi in range(4):
		var finger := MeshInstance3D.new()
		var fc := CapsuleMesh.new()
		fc.radius = 0.014
		fc.height = 0.076
		finger.mesh = fc
		finger.material_override = leather_mat
		finger.rotation = Vector3(0.0, 0.0, PI * 0.5 - 0.28)
		finger.position = Vector3(0.008, 0.028 - float(fi) * 0.027, 0.040)
		gauntlet_mesh.add_child(finger)
	var wrist := Vector3(-.045,-.046,.055)
	var sleeve := Vector3(-.34,-.43,.48)
	cuff.position = (wrist+sleeve)*.5
	cuff.quaternion = Quaternion(Vector3.UP,(wrist-sleeve).normalized())
	c_cyl.height = wrist.distance_to(sleeve)
	c_cyl.top_radius = .062
	c_cyl.bottom_radius = .098
	for fraction in [.12,.21,.78,.90]:
		var band := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = .066 + .036*fraction
		ring.bottom_radius = ring.top_radius+.002
		ring.height = .028
		band.mesh = ring
		band.material_override = leather_mat
		band.quaternion = cuff.quaternion
		band.position = wrist.lerp(sleeve,fraction)
		gauntlet_mesh.add_child(band)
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
			fl.visible = false
			_make_fletching()
		var shaft := nocked_arrow.find_child("Arrow_Wood",true,false) as MeshInstance3D
		if shaft: shaft.material_override = pbr.mats.Mat_YewWood
		nocked_arrow.rotation = Vector3(0.0, PI, 0.0)
		bow_pivot.add_child(nocked_arrow)

		# Sculpted flickering fire-tip cluster on the broadhead when Flaming Arrows (F) is toggled ON!
		arrow_flame_node = Node3D.new()
		arrow_flame_node.position = Vector3(0.0, 0.0, 0.44)
		arrow_flame_node.visible = false
		var f_outer := MeshInstance3D.new()
		var c1 := CylinderMesh.new()
		c1.top_radius = 0.004
		c1.bottom_radius = 0.038
		c1.height = 0.14
		c1.radial_segments = 6
		f_outer.mesh = c1
		f_outer.position = Vector3(0.0, 0.055, 0.0)
		var m1 := StandardMaterial3D.new()
		m1.albedo_color = Color(1.0, 0.42, 0.06, 0.85)
		m1.emission_enabled = true
		m1.emission = Color(1.0, 0.38, 0.05)
		m1.emission_energy_multiplier = 5.0
		m1.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m1.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		f_outer.material_override = m1
		arrow_flame_node.add_child(f_outer)

		var f_core := MeshInstance3D.new()
		var c2 := SphereMesh.new()
		c2.radius = 0.028
		c2.height = 0.06
		f_core.mesh = c2
		var m2 := StandardMaterial3D.new()
		m2.albedo_color = Color(1.0, 0.90, 0.42)
		m2.emission_enabled = true
		m2.emission = Color(1.0, 0.82, 0.25)
		m2.emission_energy_multiplier = 6.2
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		f_core.material_override = m2
		arrow_flame_node.add_child(f_core)
		nocked_arrow.add_child(arrow_flame_node)

func _make_fletching() -> void:
	# Three curved vanes with a pale barred tip, individually notched along the edge.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fin in range(3):
		var axis := Vector3.RIGHT.rotated(Vector3.BACK,float(fin)*TAU/3.0+0.41)
		for j in range(25):
			var t := j/24.0
			var height := .006+pow(sin(t*PI),.5)*(.032-.019*t)
			if j%4 == 0: height *= .91
			var base := Vector3(.0,0,-.43+.14*t)
			var shade := Color(.16,.012,.006) if j not in [3,4,5,19,20] else Color(.56,.40,.25)
			st.set_color(shade)
			st.set_normal(axis.cross(Vector3.BACK))
			st.add_vertex(base+axis*.005)
			st.set_color(shade.lightened(.035 if j%2==0 else .008))
			st.add_vertex(base+axis*height+Vector3.FORWARD*.008)
			if j>0:
				var idx := fin*50+j*2
				for k in [idx-2,idx,idx-1,idx-1,idx,idx+1]: st.add_index(k)
	var feather := StandardMaterial3D.new()
	feather.vertex_color_use_as_albedo = true
	feather.roughness = 0.93
	feather.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(feather)
	var vanes := MeshInstance3D.new()
	vanes.mesh = st.commit()
	vanes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nocked_arrow.add_child(vanes)

func set_fire_arrows(enabled: bool) -> void:
	fire_arrows_on = enabled
	if arrow_flame_node:
		arrow_flame_node.visible = enabled

func update_state(charge: float, recoil: float, nock: float, fatigue: float, walk_bob: float, t: float, lag: Vector2, fov: float) -> void:
	if not bow_pivot or not bow_mesh:
		return
	var bob_x := sin(t * 7.5) * 0.008 * walk_bob
	var bob_y := absf(cos(t * 7.5)) * 0.009 * walk_bob
	var trem_x := sin(t * 31.0) * 0.007 * fatigue
	var trem_y := cos(t * 27.0) * 0.007 * fatigue
	var nock_dip := sin(clampf(1.0 - nock, 0.0, 1.0) * PI) * 0.10

	bow_pivot.position = base_pos.lerp(draw_pos, charge) + Vector3(bob_x + trem_x, bob_y + trem_y - nock_dip + recoil * 0.02, recoil * 0.05)
	var zoom := clampf((62.0-fov)/36.0,0.0,1.0)
	bow_pivot.position.x += 0.052*zoom - lag.x*0.20
	bow_pivot.position.y += 0.048*zoom + lag.y*0.18 + sin(t*1.72)*0.004*(1.0-charge)
	bow_pivot.position.z -= 0.045*zoom
	bow_pivot.rotation = Vector3(recoil*0.105-nock_dip*1.48,-0.08*charge,0.021*sin(t*2.0)+lag.x*0.65+0.10*charge)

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
			var tail := nock_pt + (1.0-slide)*Vector3(.18,-.12,0)
			var forward := Vector3(.11,.085,-1).normalized()
			nocked_arrow.position = tail+forward*.44
			nocked_arrow.basis = Basis.looking_at(forward,Vector3.UP,true)
			if arrow_flame_node and fire_arrows_on:
				arrow_flame_node.visible = true
				var flk := 0.86 + 0.24 * sin(t * 28.0) + 0.10 * cos(t * 47.0)
				arrow_flame_node.scale = Vector3(flk, flk * 1.25, flk)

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
	mesh_node.basis = Basis(x_ax, dir*length, z_ax)
