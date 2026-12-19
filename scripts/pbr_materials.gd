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
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
		m.ao_light_affect = 0.68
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

func _make_stone_shader(prefix: String, tint: Color, uv_sc: float, n_depth: float, rough_mul: float, weather_h: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/fortress_stone.gdshader") as Shader
	sm.set_shader_parameter("albedo_tex", _load_tex(prefix + "_albedo.jpg"))
	sm.set_shader_parameter("normal_tex", _load_tex(prefix + "_normal.jpg"))
	sm.set_shader_parameter("orm_tex", _load_tex(prefix + "_orm.jpg"))
	sm.set_shader_parameter("tint_color", tint)
	sm.set_shader_parameter("uv_scale", uv_sc)
	sm.set_shader_parameter("normal_depth", n_depth)
	sm.set_shader_parameter("roughness_mul", rough_mul)
	sm.set_shader_parameter("base_weather_height", weather_h)
	return sm

func _build_all() -> void:
	# 1. Architectural Fortress & Siege Engine Full 2K Poly Haven PBR Materials (Anisotropic + Anti-Tiling Weathering!)
	mats["Mat_StoneWall"] = _make_stone_shader("stone_wall", Color(0.86, 0.85, 0.82), 0.90, 1.50, 0.95, 2.6)
	mats["Mat_StoneTrim"] = _make_stone_shader("stone_trim", Color(0.72, 0.74, 0.78), 0.92, 1.48, 0.92, 2.0)
	mats["Mat_SlateRoof"] = _make_pbr("roof_slate", Color(0.70, 0.74, 0.80), 0.76, 0.06, 1.32)
	mats["Mat_OakPlank"]  = _make_pbr("oak_planks", Color(0.84, 0.78, 0.70), 0.92, 0.0, 1.32)
	mats["Mat_GateWood"]  = _make_pbr("gate_wood",  Color(0.76, 0.70, 0.64), 0.88, 0.08, 1.38)
	mats["Mat_DarkIron"]  = _make_pbr("forged_iron", Color(0.68, 0.70, 0.75), 0.54, 0.78, 1.15)

	# Forged Satin Weapon Steel, Antique Tarnished Brass & Bespoke Riveted FP Archer Vambrace!
	var steel := StandardMaterial3D.new()
	steel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	steel.albedo_texture = _load_tex("armor_steel_albedo.jpg")
	steel.albedo_color = Color(1.22, 1.25, 1.30)
	steel.normal_enabled = true
	steel.normal_texture = _load_tex("armor_steel_normal.jpg")
	steel.normal_scale = 0.95
	steel.metallic = 0.66
	steel.roughness = 0.44
	steel.uv1_scale = Vector3(2.0, 2.0, 2.0)
	mats["Mat_Steel"] = steel

	var brass := StandardMaterial3D.new()
	brass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	brass.albedo_color = Color(0.52, 0.39, 0.19)
	brass.normal_enabled = true
	brass.normal_texture = _load_tex("armor_steel_normal.jpg")
	brass.normal_scale = 0.85
	brass.metallic = 0.72
	brass.roughness = 0.44
	brass.uv1_scale = Vector3(2.2, 2.2, 2.2)
	mats["Mat_BrassTrim"] = brass

	var fp_vambrace := ShaderMaterial.new()
	fp_vambrace.shader = load("res://assets/shaders/fp_vambrace.gdshader") as Shader
	fp_vambrace.set_shader_parameter("albedo_tex", _load_tex("fp_vambrace_albedo.jpg"))
	fp_vambrace.set_shader_parameter("steel_normal", _load_tex("armor_steel_normal.jpg"))
	fp_vambrace.set_shader_parameter("leather_normal", _load_tex("archer_leather_normal.jpg"))
	mats["Mat_FPVambrace"] = fp_vambrace

	# Oiled Yew/Walnut Bow Wood, Grained Archer Leather, Quilted Gambeson Wool & Weathered Striped War Pavilions!
	mats["Mat_YewWood"]  = _make_pbr("yew_wood", Color(1.0, 0.76, 0.48), 0.56, 0.0, 0.95, Vector3(1.8, 1.8, 1.8))
	mats["Mat_Leather"]  = _make_pbr("archer_leather", Color(0.72, 0.50, 0.34), 0.74, 0.0, 1.35, Vector3(2.2, 2.2, 2.2))
	mats["Mat_Gambeson"] = _make_pbr("gambeson_cloth", Color(0.36, 0.44, 0.56), 0.94, 0.0, 1.35, Vector3(3.0, 3.0, 3.0))
	mats["Mat_Rawhide"]  = _make_pbr("archer_leather", Color(0.66, 0.52, 0.36), 0.90, 0.0, 1.15, Vector3(1.5, 1.5, 1.5))

	var tent := ShaderMaterial.new()
	tent.shader = load("res://assets/shaders/tent_pavilion.gdshader") as Shader
	tent.set_shader_parameter("linen_albedo", _load_tex("tent_linen_albedo.jpg"))
	tent.set_shader_parameter("linen_normal", _load_tex("tent_linen_normal.jpg"))
	tent.set_shader_parameter("linen_orm", _load_tex("tent_linen_orm.jpg"))
	mats["Mat_TentCanvas"] = tent

	var horn := StandardMaterial3D.new()
	horn.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	horn.albedo_color = Color(0.84, 0.77, 0.62)
	horn.normal_enabled = true
	horn.normal_texture = _load_tex("yew_wood_normal.jpg")
	horn.normal_scale = 0.28
	horn.roughness = 0.36
	mats["Mat_Horn"] = horn

	var linen := StandardMaterial3D.new()
	linen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	linen.albedo_texture = _load_tex("tent_linen_albedo.jpg")
	linen.albedo_color = Color(0.84, 0.78, 0.66)
	linen.roughness = 0.90
	mats["Mat_Linen"] = linen

	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color(0.95, 0.35, 0.08)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.42, 0.08)
	ember.emission_energy_multiplier = 3.2
	mats["Mat_EmberCoal"] = ember

	# Alpine Spruce Real Scanned Bark & Botanical Alpha-Cutout Conifer Boughs (lightweight distant shader for RX 590 60+ FPS!)
	mats["Mat_FirBark"] = _make_pbr("fir_bark", Color(0.88, 0.84, 0.80), 0.94, 0.0, 1.25)
	var fol := StandardMaterial3D.new()
	fol.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	fol.albedo_texture = _load_tex("spruce_bough_alpha.png")
	fol.albedo_color = Color(0.95, 0.99, 0.92)
	fol.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fol.alpha_scissor_threshold = 0.42
	fol.cull_mode = BaseMaterial3D.CULL_DISABLED
	fol.roughness = 0.88
	fol.metallic_specular = 0.06
	mats["Mat_SpruceFoliage"] = fol

	# Battle-Scarred Heraldic War-Shields (Blue Nord & Crimson Imperial) with Oak Grain Roughness & Crevice AO!
	var sh_orm := _load_tex("oak_planks_orm.jpg")
	shield_blue_mat = StandardMaterial3D.new()
	shield_blue_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	shield_blue_mat.albedo_texture = _load_tex("shield_blue.webp")
	shield_blue_mat.normal_enabled = true
	shield_blue_mat.normal_texture = _load_tex("shield_blue_normal.webp")
	shield_blue_mat.normal_scale = 1.65
	shield_blue_mat.roughness_texture = sh_orm
	shield_blue_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	shield_blue_mat.ao_enabled = true
	shield_blue_mat.ao_texture = sh_orm
	shield_blue_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	shield_blue_mat.ao_light_affect = 0.55
	shield_blue_mat.roughness = 0.72
	shield_blue_mat.metallic = 0.14

	shield_enemy_mat = StandardMaterial3D.new()
	shield_enemy_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	shield_enemy_mat.albedo_texture = _load_tex("shield_enemy.webp")
	shield_enemy_mat.normal_enabled = true
	shield_enemy_mat.normal_texture = _load_tex("shield_enemy_normal.webp")
	shield_enemy_mat.normal_scale = 1.65
	shield_enemy_mat.roughness_texture = sh_orm
	shield_enemy_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	shield_enemy_mat.ao_enabled = true
	shield_enemy_mat.ao_texture = sh_orm
	shield_enemy_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	shield_enemy_mat.ao_light_affect = 0.55
	shield_enemy_mat.roughness = 0.72
	shield_enemy_mat.metallic = 0.14

	# 5-Layer 2K Poly Haven Anisotropic PBR Valley & Courtyard Cobblestone Terrain Shader Material!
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
	terrain_shader_mat.set_shader_parameter("cobble_albedo", _load_tex("courtyard_cobble_albedo.jpg"))
	terrain_shader_mat.set_shader_parameter("cobble_normal", _load_tex("courtyard_cobble_normal.jpg"))
	terrain_shader_mat.set_shader_parameter("cobble_orm", _load_tex("courtyard_cobble_orm.jpg"))
	mats["Mat_SiegeValleyTerrain"] = terrain_shader_mat

	# Wind-Waving Museum-Grade Embroidered Medieval War Banners & Lord's Mantle!
	var b_shader := load("res://assets/shaders/banner_wind.gdshader") as Shader
	var weave_n := _load_tex("gambeson_cloth_normal.jpg")
	banner_blue_mat = ShaderMaterial.new()
	banner_blue_mat.shader = b_shader
	banner_blue_mat.set_shader_parameter("cloth_tex", _load_tex("banner_royal_albedo.jpg"))
	banner_blue_mat.set_shader_parameter("weave_normal", weave_n)
	banner_blue_mat.set_shader_parameter("banner_color", Color(1.24, 1.26, 1.32))
	banner_blue_mat.set_shader_parameter("trim_color", Color(1.16, 1.05, 0.82))

	banner_red_mat = ShaderMaterial.new()
	banner_red_mat.shader = b_shader
	banner_red_mat.set_shader_parameter("cloth_tex", _load_tex("banner_imperial_albedo.jpg"))
	banner_red_mat.set_shader_parameter("weave_normal", weave_n)
	banner_red_mat.set_shader_parameter("banner_color", Color(1.14, 1.10, 1.08))
	banner_red_mat.set_shader_parameter("trim_color", Color(1.14, 1.02, 0.78))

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
				elif smat is StandardMaterial3D:
					var std := smat as StandardMaterial3D
					if std.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
						var dup := std.duplicate() as StandardMaterial3D
						dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
						mi.set_surface_override_material(s, dup)
	for c in root.get_children():
		apply_to_tree(c, cast_shadows)
