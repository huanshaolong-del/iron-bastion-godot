extends MultiMeshInstance3D

# Distant, uncommitted reserves only. Count down as real warriors deploy, never award kills here.
const MAX_RANKS := 320
var clock := -1.0
var homes: Array[Vector3] = []
var ground: Callable
var shapes := SurfaceTool.new()

func _part(size: Vector3, pos: Vector3, shade: Color) -> void:
	var primitive: PrimitiveMesh
	if size.y < 0.20 or size.x < 0.07:
		var box := BoxMesh.new()
		box.size = size
		primitive = box
	else:
		var body := CylinderMesh.new()
		body.radial_segments = 7
		body.rings = 0
		body.top_radius = 0.84 if size.y > .40 else .64
		body.bottom_radius = 1.0
		body.height = 2.0
		primitive = body
	var data := primitive.get_mesh_arrays()
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	for index in data[Mesh.ARRAY_INDEX]:
		shapes.set_color(shade)
		shapes.set_normal(normals[index])
		var point := vertices[index]
		if primitive is CylinderMesh:
			if size.z < .15: point = Vector3(point.x,point.z,point.y)
			point *= size*.5
		shapes.add_vertex(point+pos)

func build(sample: Callable) -> void:
	ground = sample
	shapes.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Linear-space deep iron, oxblood crimson & weathered oak palette (kills washed-out pastel pegs at 55m!)
	_part(Vector3(.64,.88,.44),Vector3(0,1.06,0),Color(.078,.014,.012))  # Dark crimson surcoat & cloak
	_part(Vector3(.72,.24,.46),Vector3(0,1.40,0),Color(.055,.058,.066))  # Dark forged steel pauldrons/gorget
	_part(Vector3(.28,.30,.28),Vector3(0,1.62,0),Color(.11,.082,.064))   # Shaded face under helm
	_part(Vector3(.38,.25,.38),Vector3(0,1.76,0),Color(.072,.076,.088))  # Dark blackened steel helmet
	for side in [-1.0,1.0]:
		_part(Vector3(.17,.74,.22),Vector3(.15*side,.37,0),Color(.028,.022,.020)) # Dark boots & greaves
	_part(Vector3(.71,.75,.09),Vector3(.25,1.06,-.30),Color(.062,.054,.044))  # Dark iron-bound shield rim
	_part(Vector3(.62,.66,.096),Vector3(.25,1.06,-.31),Color(.095,.014,.011)) # Deep crimson imperial shield face
	_part(Vector3(.13,.14,.10),Vector3(.25,1.06,-.38),Color(.18,.15,.11))     # Burnished iron/bronze boss
	_part(Vector3(.046,2.85,.046),Vector3(-.34,1.52,0),Color(.042,.024,.014)) # Dark ashwood spear shaft
	_part(Vector3(.065,.34,.035),Vector3(-.34,3.02,0),Color(.16,.17,.19))     # Glinting steel spearhead!
	var mm := MultiMesh.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/ranks.gdshader")
	shapes.set_material(material)
	mm.mesh = shapes.commit()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = MAX_RANKS
	var rng := RandomNumberGenerator.new()
	rng.seed = 451
	for i in range(MAX_RANKS):
		var column := i%32
		var x := (column-15.5)*1.26 + (floori(column/8.0)-1.5)*3.4
		homes.append(Vector3(x+rng.randf_range(-.21,.21),rng.randf_range(.91,1.07),floorf(i/32.0)*1.83+rng.randf_range(-.2,.2)))
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),0.0,1.0))
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = mm
	update(0,MAX_RANKS)

func update(t: float, count: int) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("march",t)
	multimesh.visible_instance_count = clampi(count,0,MAX_RANKS)
	if t >= clock and t-clock < 0.10: return
	clock = t
	for i in range(multimesh.visible_instance_count):
		var h := homes[i]
		var z := 46.0+fposmod(h.z-t*0.68,18.3)+absf(h.x)*0.085
		var y: float = ground.call(h.x,z)
		var factor := h.y*clampf((z-46.0-absf(h.x)*.085)*1.4,.18,1.0)
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(h.y,factor,h.y)),Vector3(h.x,y,z)))
