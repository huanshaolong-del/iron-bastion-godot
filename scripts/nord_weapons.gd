extends RefCounted
class_name NordWeapons

## Single Source of Truth + Shared Material/Mesh Cache for Sculpted Blender 5.2.5 Nordic Weapons
## (nord_sword.gltf, nord_arrow.gltf, and upgraded dark-oak/iron war-shield).
## Shares 1 cached set of materials & procedural shield meshes across 40+ warriors for 60 FPS scalability!
## Call NordWeapons.clear_cache() on scene _exit_tree() after detach_materials() for 0 ObjectDB leaks.

const SWORD_PS := preload("res://assets/nord52/nord_sword.gltf")
const ARROW_PS := preload("res://assets/nord52/nord_arrow.gltf")
const SHIELD_PS := preload("res://assets/models/weapons/war_shield.glb")
const GLOVE_ALB := preload("res://assets/nord52/nord_glove_albedo_2k.jpg")
const GLOVE_NRM := preload("res://assets/nord52/nord_glove_normal_2k.jpg")
const STEEL_ALB := preload("res://assets/textures/armor_steel_albedo.jpg")
const STEEL_NRM := preload("res://assets/textures/armor_steel_normal.jpg")
const STEEL_ORM := preload("res://assets/textures/armor_steel_orm.jpg")
const CLOTH_ALB := preload("res://assets/textures/gambeson_cloth_albedo.jpg")
const CLOTH_NRM := preload("res://assets/textures/gambeson_cloth_normal.jpg")

static var _mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}

static func clear_cache() -> void:
	_mat_cache.clear()
	_mesh_cache.clear()

static func cache_stats() -> Dictionary:
	return {"mats": _mat_cache.size(), "meshes": _mesh_cache.size()}

static func _get_blade_mat() -> StandardMaterial3D:
	if _mat_cache.has("blade"):
		return _mat_cache["blade"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = STEEL_ALB
	m.normal_enabled = true
	m.normal_texture = STEEL_NRM
	m.normal_scale = 0.82
	m.roughness_texture = STEEL_ORM
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = STEEL_ORM
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.52
	m.albedo_color = Color(0.96, 0.98, 1.04)
	m.metallic = 0.96
	m.roughness = 0.25
	m.uv1_scale = Vector3(1.5, 2.8, 1.0)
	_mat_cache["blade"] = m
	return m

static func _get_iron_mat() -> StandardMaterial3D:
	if _mat_cache.has("iron"):
		return _mat_cache["iron"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = STEEL_ALB
	m.normal_enabled = true
	m.normal_texture = STEEL_NRM
	m.normal_scale = 1.45
	m.roughness_texture = STEEL_ORM
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = STEEL_ORM
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.65
	m.albedo_color = Color(0.50, 0.53, 0.58)
	m.metallic = 0.90
	m.roughness = 0.42
	_mat_cache["iron"] = m
	return m

static func _get_brass_mat() -> StandardMaterial3D:
	if _mat_cache.has("brass"):
		return _mat_cache["brass"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.normal_enabled = true
	m.normal_texture = STEEL_NRM
	m.normal_scale = 0.72
	m.roughness_texture = STEEL_ORM
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.albedo_color = Color(0.92, 0.72, 0.30)
	m.metallic = 0.94
	m.roughness = 0.28
	_mat_cache["brass"] = m
	return m

static func _get_leather_mat() -> StandardMaterial3D:
	if _mat_cache.has("leather"):
		return _mat_cache["leather"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = GLOVE_ALB
	m.normal_enabled = true
	m.normal_texture = GLOVE_NRM
	m.normal_scale = 1.45
	m.albedo_color = Color(0.80, 0.68, 0.56)
	m.roughness = 0.78
	_mat_cache["leather"] = m
	return m

static func _get_oak_inner_mat(pbr: PBRMaterials) -> StandardMaterial3D:
	if _mat_cache.has("oak_inner"):
		return _mat_cache["oak_inner"] as StandardMaterial3D
	var oak_m := (pbr.mats["Mat_OakPlank"] as StandardMaterial3D).duplicate() as StandardMaterial3D
	oak_m.albedo_color = Color(0.50, 0.39, 0.29)
	oak_m.roughness = 0.88
	_mat_cache["oak_inner"] = oak_m
	return oak_m

static func _get_arrow_head_mat() -> StandardMaterial3D:
	if _mat_cache.has("arrow_head"):
		return _mat_cache["arrow_head"] as StandardMaterial3D
	var m := _get_blade_mat().duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.68, 0.71, 0.76)
	m.roughness = 0.38
	_mat_cache["arrow_head"] = m
	return m

static func _get_fletch_mat(crimson: bool) -> StandardMaterial3D:
	var key := "fletch_red" if crimson else "fletch_dark"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = CLOTH_ALB
	m.normal_enabled = true
	m.normal_texture = CLOTH_NRM
	m.albedo_color = Color(0.68, 0.22, 0.16) if crimson else Color(0.42, 0.39, 0.36)
	m.roughness = 0.88
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = m
	return m

static func _ensure_shield_meshes() -> void:
	if _mesh_cache.has("sh_disc"):
		return
	var disc := CylinderMesh.new()
	disc.top_radius = 0.402
	disc.bottom_radius = 0.402
	disc.height = 0.018
	disc.radial_segments = 24
	_mesh_cache["sh_disc"] = disc

	var sb := BoxMesh.new()
	sb.size = Vector3(0.64, 0.036, 0.012)
	_mesh_cache["sh_strap"] = sb

	var rc := CylinderMesh.new()
	rc.top_radius = 0.011
	rc.bottom_radius = 0.011
	rc.height = 0.014
	rc.radial_segments = 8
	_mesh_cache["sh_rivet"] = rc

	var hc := CapsuleMesh.new()
	hc.radius = 0.0185
	hc.height = 0.21
	hc.radial_segments = 12
	hc.rings = 4
	_mesh_cache["sh_handle"] = hc

	var bb := BoxMesh.new()
	bb.size = Vector3(0.028, 0.020, 0.048)
	_mesh_cache["sh_bracket"] = bb

# Local +Z is the arrowhead. The wider (+Y) end of the streak follows the
# shaft, with a fine tail along the chord to a previous point on the arc.
static func update_flight_visual(node: Node3D, trail: MeshInstance3D, velocity: Vector3, age: float, fire: bool, scale_factor: float, gravity: float) -> void:
	var speed := velocity.length()
	if speed < 0.01:
		trail.visible = false
		return
	var forward := velocity / speed
	var frame := Basis.looking_at(forward, Vector3.UP if absf(forward.y) < 0.96 else Vector3.RIGHT, true)
	node.basis = frame.scaled(Vector3.ONE * scale_factor)
	var history := minf(age, 0.10 if fire else 0.068)
	var length_m := minf(speed * history, 2.55 if fire else 1.78)
	trail.visible = length_m > 0.14
	if not trail.visible:
		return
	var past := minf(history, length_m / speed)
	var axis := (frame.inverse() * (velocity + Vector3.UP * (0.5 * gravity * past))).normalized()
	var width := 1.16 if fire else 1.0
	var local_length := length_m / scale_factor
	var aligned := Basis(Quaternion(Vector3.UP, axis))
	trail.transform = Transform3D(aligned * Basis.from_scale(Vector3(width, local_length, width)), Vector3(0, 0, -0.30) - axis * (0.5 * local_length))

static func build_nord_sword(cast_shadow := true) -> Node3D:
	var sw := SWORD_PS.instantiate() as Node3D
	var blade_m := _get_blade_mat()
	var iron_m := _get_iron_mat()
	var brass_m := _get_brass_mat()
	var leath_m := _get_leather_mat()
	for ch in sw.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var nm := mi.name.to_lower()
		if "steel" in nm or "blade" in nm:
			mi.material_override = blade_m
		elif "iron" in nm:
			mi.material_override = iron_m
		elif "brass" in nm:
			mi.material_override = brass_m
		elif "leather" in nm:
			mi.material_override = leath_m
	return sw

static func build_nord_shield(pbr: PBRMaterials, is_fp := false) -> Node3D:
	_ensure_shield_meshes()
	var sh := SHIELD_PS.instantiate() as Node3D
	pbr.apply_to_tree(sh, not is_fp)
	var face := sh.find_child("Shield_Face", true, false) as MeshInstance3D
	if face:
		face.set_surface_override_material(0, pbr.shield_blue_mat)
	var iron_m := _get_iron_mat()
	var leath_m := _get_leather_mat()
	var oak_m := _get_oak_inner_mat(pbr)

	var boss := sh.find_child("Shield_Boss", true, false) as MeshInstance3D
	if boss:
		if is_fp:
			boss.visible = false
		else:
			boss.material_override = iron_m

	var inner_oak := MeshInstance3D.new()
	inner_oak.mesh = _mesh_cache["sh_disc"] as Mesh
	inner_oak.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	inner_oak.position = Vector3(0.0, 0.0, -0.022)
	inner_oak.material_override = oak_m
	sh.add_child(inner_oak)

	for sy in [-0.18, 0.18]:
		var strap := MeshInstance3D.new()
		strap.mesh = _mesh_cache["sh_strap"] as Mesh
		strap.position = Vector3(0.0, sy, -0.033)
		strap.material_override = iron_m
		sh.add_child(strap)
		for rx in [-0.25, 0.0, 0.25]:
			var riv := MeshInstance3D.new()
			riv.mesh = _mesh_cache["sh_rivet"] as Mesh
			riv.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			riv.position = Vector3(rx, sy, -0.038)
			riv.material_override = pbr.mats["Mat_BrassTrim"]
			sh.add_child(riv)

	var handle := MeshInstance3D.new()
	handle.mesh = _mesh_cache["sh_handle"] as Mesh
	handle.position = Vector3(0.0, 0.0, -0.072 if is_fp else -0.056)
	handle.material_override = leath_m
	sh.add_child(handle)
	if is_fp:
		for hy in [-0.095, 0.095]:
			var br := MeshInstance3D.new()
			br.mesh = _mesh_cache["sh_bracket"] as Mesh
			br.position = Vector3(0.0, hy, -0.048)
			br.material_override = iron_m
			sh.add_child(br)

	if is_fp:
		for ch in sh.find_children("*", "MeshInstance3D", true, false):
			(ch as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sh

static func style_nord_arrow(arr: Node3D, pbr: PBRMaterials, crimson := true, cast_shadow := false) -> void:
	var head_m := _get_arrow_head_mat()
	var fl_m := _get_fletch_mat(crimson)
	for ch in arr.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var nm := mi.name.to_lower()
		if "fletch" in nm:
			mi.material_override = fl_m
		elif "head" in nm:
			mi.material_override = head_m
		elif "wood" in nm:
			mi.material_override = pbr.mats["Mat_YewWood"]

static func swap_bow_arrow(bow: SoldierBow, pbr: PBRMaterials, cast_shadow := false) -> Node3D:
	if bow == null:
		return null
	bow.flame_node = null
	if bow.nocked_arrow and is_instance_valid(bow.nocked_arrow):
		var old := bow.nocked_arrow
		bow.nocked_arrow = null
		BenchmarkSoldier.detach_materials(old)
		if old.get_parent():
			old.get_parent().remove_child(old)
		old.free()
	var arr := ARROW_PS.instantiate() as Node3D
	style_nord_arrow(arr, pbr, true, cast_shadow)
	bow.add_child(arr)
	bow.nocked_arrow = arr
	bow.update_draw_local(0.0, true, 0.0)
	return arr
