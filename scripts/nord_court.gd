extends Node3D
## Self-contained practice courtyard. Shared art is instantiated, never edited.
var world := WorldBuilder.new()
var fires: Array[ShaderMaterial] = []
func build(pbr: PBRMaterials) -> void:
	world.host.free() # The isolated court never builds a distant army.
	var keep := world._spawn_glb(self,"res://assets/models/fortress/iron_bastion_fortress.glb",pbr)
	keep.position = Vector3(0,-.12,-20)
	for side in [-1,1]:
		var wall := world._spawn_glb(self,"res://assets/models/fortress/iron_bastion_fortress.glb",pbr)
		wall.scale = Vector3(.70,.62,.74)
		wall.rotation.y = side * -PI/2
		wall.position = Vector3(19*side,-.2,0)
		for k in range(2):
			var cliff := world._spawn_glb(self,"res://assets/models/props/coastal_cliff_01.glb",pbr,false,false)
			cliff.position=Vector3(side*(42 if k==0 else 70),-5,59-k*86)
			cliff.rotation.y=-side*(.66+1.2*k)
			cliff.scale=Vector3(.85,1.5,1)
		for v in [Vector3(side*5.6,0,-6.1),Vector3(side*9.8,0,7.4)]:
			var pole := CylinderMesh.new()
			pole.height = 4.25
			pole.top_radius = .035
			pole.bottom_radius = .058
			_mesh(pole,pbr.mats["Mat_OakPlank"],v+Vector3.UP*2.11)
			var flag := PlaneMesh.new()
			flag.orientation = PlaneMesh.FACE_Z
			flag.size = Vector2(1.18,2.34)
			flag.subdivide_width=6
			flag.subdivide_depth=16
			_mesh(flag,pbr.banner_blue_mat,v+Vector3(-.61*side,2.95,0))
			var crossbar := BoxMesh.new()
			crossbar.size=Vector3(1.38,.048,.048)
			_mesh(crossbar,pbr.mats["Mat_OakPlank"],v+Vector3(-.61*side,4.12,0))
			var base: Vector3 = v+Vector3(-side*.75,0,.8)
			var braz_ps := load("res://assets/models/props/stone_brazier_hero.glb") as PackedScene
			if braz_ps:
				var sb := braz_ps.instantiate() as Node3D
				sb.position = base
				add_child(sb)
				pbr.apply_to_tree(sb, true)
			else:
				var basket := CylinderMesh.new()
				basket.top_radius = .27
				basket.bottom_radius = .13
				basket.height = .85
				var b_mat := StandardMaterial3D.new()
				b_mat.albedo_texture = preload("res://assets/textures/armor_steel_albedo.jpg")
				b_mat.normal_enabled = true
				b_mat.normal_texture = preload("res://assets/textures/armor_steel_normal.jpg")
				b_mat.albedo_color = Color(0.42, 0.43, 0.47)
				b_mat.metallic = 0.84
				b_mat.roughness = 0.56
				_mesh(basket,b_mat,base+Vector3.UP*.43)
			var coals := CylinderMesh.new()
			coals.top_radius = .28
			coals.bottom_radius = .24
			coals.height = .045
			var c_mat := StandardMaterial3D.new()
			c_mat.albedo_color = Color(0.95, 0.32, 0.04)
			c_mat.emission_enabled = true
			c_mat.emission = Color(1.0, 0.36, 0.04)
			c_mat.emission_energy_multiplier = 2.8
			c_mat.roughness = 0.92
			_mesh(coals, c_mat, base + Vector3.UP * .94)
			_brazier(base + Vector3.UP * 0.14)
		# Medieval garrison weapon racks framing the practice courtyard cleanly away from sparring lane!
		var wr := world._spawn_glb(self, "res://assets/models/props/weapon_rack_hero.glb", pbr, true, true)
		wr.position = Vector3(side * 7.6, 0.0, -3.6)
		wr.rotation.y = side * -0.55
		for i in range(3):
			var prop := world._spawn_glb(self,"res://assets/models/props/"+("wooden_crate_01" if i==0 else "wooden_barrels_01")+".glb",pbr,false)
			prop.position=Vector3(side*(6.2+i),.01,-6.75+sin(i))
			prop.rotation.y=i*1.13
	var rear := world._spawn_glb(self,"res://assets/models/fortress/iron_bastion_fortress.glb",pbr)
	rear.scale=Vector3(.83,.61,.83)
	rear.position=Vector3(2,-.24,22.)
	rear.rotation.y=PI

func _brazier(base: Vector3) -> void:
	var light:=OmniLight3D.new()
	light.position=base+Vector3.UP*1.15
	light.light_color=Color(1.,.45,.12)
	light.omni_range=5.
	light.light_energy=3.6
	add_child(light)
	var phase:=2.34*fires.size()
	world.brazier_lights.append({"light": light, "base":3.6, "phase":phase})
	var fire:=ShaderMaterial.new()
	fire.shader=preload("res://assets/nord52/fire_flame.gdshader")
	fire.set_shader_parameter("offset",phase)
	fire.set_shader_parameter("intensity",0.92)
	fires.append(fire)
	var mesh:=QuadMesh.new()
	mesh.size=Vector2(0.82,1.12)
	_mesh(mesh,fire,base+Vector3.UP*1.32)

func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=mat
	part.position=pos
	add_child(part)

func step(t: float) -> void:
	world.update_fx(t)
	for fire in fires: fire.set_shader_parameter("time_s",t)

