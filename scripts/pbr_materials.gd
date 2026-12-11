extends RefCounted
class_name PBRMaterials

var mats: Dictionary = {}
var terrain_shader_mat: ShaderMaterial
var banner_blue_mat: ShaderMaterial
var banner_red_mat: ShaderMaterial
var shield_blue_mat: StandardMaterial3D
var shield_enemy_mat: StandardMaterial3D

func _init() -> void:
	_build_all()

func _load_tex(rel_path: String) -> Texture2D:
	return load("res://assets/textures/" + rel_path) as Texture2D

func _make_pbr(prefix: String, tint := Color.WHITE, rough_mul := 1.0, metal := 0.0, normal_scale := 1.15, uv_scale := Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = _load_tex(prefix + "_albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = _load_tex(prefix + "_normal.jpg")
	m.normal_scale = normal_scale
	var orm := _load_tex(prefix + "_orm.jpg")
	if orm:
		m.ao_enabled = true
		m.ao_texture = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.65
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = rough_mul
		if metal > 0.01:
			m.metallic = metal
			m.metallic_texture = orm
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	else:
		m.roughness = rough_mul
		m.metallic = metal
	m.uv1_scale = uv_scale
	return m

func _build_all() -> void:
	# 1. Architectural Fortress & Siege Engine Full Poly Haven PBR Materials!
	mats["Mat_StoneWall"] = _make_pbr("stone_wall", Color(0.84, 0.84, 0.82), 0.94, 0.0, 1.40)
	mats["Mat_StoneTrim"] = _make_pbr("stone_wall", Color(0.60, 0.62, 0.65), 0.88, 0.0, 1.30, Vector3(1.35, 1.35, 1.35))
	mats["Mat_SlateRoof"] = _make_pbr("roof_slate", Color(0.68, 0.72, 0.78), 0.76, 0.06, 1.25)
	mats["Mat_OakPlank"]  = _make_pbr("oak_planks", Color(0.84, 0.78, 0.70), 0.92, 0.0, 1.25)
	mats["Mat_GateWood"]  = _make_pbr("gate_wood",  Color(0.74, 0.68, 0.62), 0.88, 0.08, 1.30)
	mats["Mat_DarkIron"]  = _make_pbr("forged_iron", Color(0.68, 0.70, 0.74), 0.52, 0.88, 1.05)

	# Forged Polished Weapon Steel
	var steel := StandardMaterial3D.new()
	steel.albedo_texture = _load_tex("steel.webp")
	steel.normal_enabled = true
	steel.normal_texture = _load_tex("steel_normal.webp")
	steel.normal_scale = 0.85
	steel.albedo_color = Color(0.86, 0.89, 0.93)
	steel.metallic = 0.92
	steel.roughness = 0.26
	mats["Mat_Steel"] = steel

	# Oiled Yew Bow Wood, Rawhide, Leather, Horn, Tent Canvas
	var yew := _make_pbr("oak_planks", Color(0.76, 0.50, 0.28), 0.62, 0.0, 0.75)
	mats["Mat_YewWood"] = yew

	var leather := StandardMaterial3D.new()
	leather.albedo_texture = _load_tex("cloth.webp")
	leather.albedo_color = Color(0.28, 0.19, 0.12)
	leather.roughness = 0.86
	mats["Mat_Leather"] = leather
	mats["Mat_Rawhide"] = _make_pbr("mud_siege", Color(0.46, 0.34, 0.24), 0.92, 0.0, 0.85)

	var tent := StandardMaterial3D.new()
	tent.albedo_texture = _load_tex("cloth.webp")
	tent.albedo_color = Color(0.72, 0.65, 0.54)
	tent.roughness = 0.94
	tent.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["Mat_TentCanvas"] = tent

	var horn := StandardMaterial3D.new()
	horn.albedo_color = Color(0.82, 0.75, 0.60)
	horn.roughness = 0.42
	mats["Mat_Horn"] = horn

	var linen := StandardMaterial3D.new()
	linen.albedo_color = Color(0.82, 0.78, 0.68)
	linen.roughness = 0.92
	mats["Mat_Linen"] = linen

	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color(0.95, 0.35, 0.08)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.42, 0.08)
	ember.emission_energy_multiplier = 3.2
	mats["Mat_EmberCoal"] = ember

	# Alpine Spruce Real Scanned Bark & Alpha-Cutout Conifer Boughs!
	mats["Mat_FirBark"] = _make_pbr("fir_bark", Color(0.88, 0.84, 0.80), 0.94, 0.0, 1.20)
	var fol := StandardMaterial3D.new()
	fol.albedo_texture = _load_tex("spruce_bough_alpha.png")
	fol.albedo_color = Color(0.88, 0.94, 0.86)
	fol.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fol.alpha_scissor_threshold = 0.45
	fol.cull_mode = BaseMaterial3D.CULL_DISABLED
	fol.roughness = 0.86
	fol.backlight_enabled = true
	fol.backlight = Color(0.18, 0.28, 0.14)
	mats["Mat_SpruceFoliage"] = fol

	# Battle-Scarred Heraldic War-Shields (Blue Nord & Crimson Imperial)
	shield_blue_mat = StandardMaterial3D.new()
	shield_blue_mat.albedo_texture = _load_tex("shield_blue.webp")
	shield_blue_mat.normal_enabled = true
	shield_blue_mat.normal_texture = _load_tex("shield_blue_normal.webp")
	shield_blue_mat.normal_scale = 1.35
	shield_blue_mat.roughness = 0.78
	shield_blue_mat.metallic = 0.08

	shield_enemy_mat = StandardMaterial3D.new()
	shield_enemy_mat.albedo_texture = _load_tex("shield_enemy.webp")
	shield_enemy_mat.normal_enabled = true
	shield_enemy_mat.normal_texture = _load_tex("shield_enemy_normal.webp")
	shield_enemy_mat.normal_scale = 1.35
	shield_enemy_mat.roughness = 0.78
	shield_enemy_mat.metallic = 0.08

	# 4-Layer Poly Haven PBR Valley Terrain Shader Material!
	var t_shader := load("res://assets/shaders/terrain_pbr.gdshader") as Shader
	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = t_shader
	terrain_shader_mat.set_shader_parameter("mud_albedo", _load_tex("mud_siege_albedo.jpg"))
	terrain_shader_mat.set_shader_parameter("mud_normal", _load_tex("mud_siege_normal.jpg"))
	terrain_shader_mat.set_shader_parameter("mud_orm", _load_tex("mud_siege_orm.jpg"))
	terrain_shader_mat.set_shader_parameter("trail_albedo", _load_tex("gravel_trail_albedo.jpg"))
	terrain_shader_mat.set_shader_parameter("trail_normal", _load_tex("gravel_trail_normal.jpg"))
	terrain_shader_mat.set_shader_parameter("trail_orm", _load_tex("gravel_trail_orm.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_albedo", _load_tex("alpine_grass_albedo.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_normal", _load_tex("alpine_grass_normal.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_orm", _load_tex("alpine_grass_orm.jpg"))
	terrain_shader_mat.set_shader_parameter("cliff_albedo", _load_tex("cliff_rock_albedo.jpg"))
	terrain_shader_mat.set_shader_parameter("cliff_normal", _load_tex("cliff_rock_normal.jpg"))
	terrain_shader_mat.set_shader_parameter("cliff_orm", _load_tex("cliff_rock_orm.jpg"))
	mats["Mat_SiegeValleyTerrain"] = terrain_shader_mat

	# Wind-Waving Medieval War Banners!
	var b_shader := load("res://assets/shaders/banner_wind.gdshader") as Shader
	var cloth_t := _load_tex("cloth.webp")
	banner_blue_mat = ShaderMaterial.new()
	banner_blue_mat.shader = b_shader
	banner_blue_mat.set_shader_parameter("cloth_tex", cloth_t)
	banner_blue_mat.set_shader_parameter("banner_color", Color(0.14, 0.28, 0.54))
	banner_blue_mat.set_shader_parameter("trim_color", Color(0.78, 0.62, 0.26))

	banner_red_mat = ShaderMaterial.new()
	banner_red_mat.shader = b_shader
	banner_red_mat.set_shader_parameter("cloth_tex", cloth_t)
	banner_red_mat.set_shader_parameter("banner_color", Color(0.56, 0.12, 0.11))
	banner_red_mat.set_shader_parameter("trim_color", Color(0.80, 0.64, 0.28))

func apply_to_tree(root: Node, cast_shadows := true) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := mi.mesh
		if mesh:
			for s in range(mesh.get_surface_count()):
				var smat := mesh.surface_get_material(s)
				if smat and mats.has(smat.resource_name):
					mi.set_surface_override_material(s, mats[smat.resource_name])
	for c in root.get_children():
		apply_to_tree(c, cast_shadows)
