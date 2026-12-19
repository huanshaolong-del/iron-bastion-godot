shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Skyrim (The Elder Scrolls V) Zoned Character PBR Upgrade Shader
// Preserves the character GLB's own BaseColor / Normal / ORM (G=Roughness, B=Metallic)
// while injecting 2K micro-detail steel grain (on metal zones) and 2K woven cloth/leather
// micro-normal (on non-metal zones) so 768px character textures read crisp up close!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D detail_steel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_steel_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_cloth_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 albedo_tint : source_color = vec3(1.0, 0.99, 0.97);
uniform float contrast_boost : hint_range(0.8, 1.35) = 1.09;
uniform float saturation_boost : hint_range(0.7, 1.3) = 0.96;
uniform float steel_detail_scale : hint_range(2.0, 16.0) = 7.5;
uniform float cloth_detail_scale : hint_range(2.0, 20.0) = 10.5;
uniform float steel_detail_strength : hint_range(0.0, 1.0) = 0.42;
uniform float cloth_detail_strength : hint_range(0.0, 1.0) = 0.24;
uniform float metal_rough_min : hint_range(0.12, 0.50) = 0.22;
uniform float metal_rough_max : hint_range(0.30, 0.75) = 0.48;
uniform float nonmetal_rough_min : hint_range(0.55, 0.90) = 0.66;
uniform float nonmetal_rough_max : hint_range(0.75, 1.00) = 0.94;
uniform float rim_strength : hint_range(0.0, 0.5) = 0.14;
uniform vec3 rim_color : source_color = vec3(0.62, 0.72, 0.85);

vec3 unpack_nrm(vec3 enc) {
	vec2 xy = enc.xy * 2.0 - 1.0;
	float z = sqrt(max(0.001, 1.0 - dot(xy, xy)));
	return vec3(xy, z);
}

vec3 blend_rnm(vec3 n1, vec3 n2, float w) {
	vec3 d = normalize(mix(vec3(0.0, 0.0, 1.0), n2, w));
	// Reoriented Normal Mapping (crisp high-frequency detail without flattening base normal!)
	vec3 t = n1 + vec3(0.0, 0.0, 1.0);
	vec3 u = d * vec3(-1.0, -1.0, 1.0);
	return normalize(t * dot(t, u) - u * t.z);
}

void fragment() {
	vec3 base_col = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 base_n = unpack_nrm(texture(normal_tex, UV).rgb);

	// glTF 2.0 ORM packing: G = roughness, B = metallic
	float raw_rough = orm.g;
	float raw_metal = orm.b;
	float m_mask = smoothstep(0.28, 0.62, raw_metal);

	// 2K High-Frequency Micro-Detail Overlay (hammered cold steel vs tactile leather/cloth weave)
	vec3 st_n = unpack_nrm(texture(detail_steel_normal, UV * steel_detail_scale).rgb);
	float st_r = texture(detail_steel_orm, UV * steel_detail_scale).g;
	vec3 cl_n = unpack_nrm(texture(detail_cloth_normal, UV * cloth_detail_scale).rgb);

	// Reduce cloth detail on warm flesh/skin tones so faces stay clean and realistic!
	float skin_hint = smoothstep(0.08, 0.22, base_col.r - base_col.b) * smoothstep(0.22, 0.55, base_col.r) * (1.0 - m_mask);
	float cloth_w = cloth_detail_strength * (1.0 - skin_hint * 0.78);

	vec3 n_metal = blend_rnm(base_n, st_n, steel_detail_strength);
	vec3 n_nonmetal = blend_rnm(base_n, cl_n, cloth_w);
	vec3 final_n = normalize(mix(n_nonmetal, n_metal, m_mask));

	// Subtle Skyrim grounded color grading (crisp armor edges, zero oversaturated toy colors)
	float lum = dot(base_col, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(vec3(lum), base_col, saturation_boost);
	graded = clamp((graded - 0.5) * contrast_boost + 0.5, vec3(0.0), vec3(1.0));
	// Micro-wear brightness variation on steel plate
	float steel_wear = mix(0.92, 1.10, 1.0 - st_r);
	graded *= mix(1.0, steel_wear, m_mask * 0.55);
	graded *= albedo_tint;

	// True PBR Metallic & Roughness separation (gleaming weathered steel vs matte wool/oiled leather)
	float r_metal = clamp(mix(metal_rough_min, metal_rough_max, clamp(raw_rough * 0.55 + st_r * 0.45, 0.0, 1.0)), 0.16, 0.55);
	float r_nonmetal = clamp(mix(nonmetal_rough_min, nonmetal_rough_max, raw_rough), 0.56, 0.96);

	ALBEDO = graded;
	METALLIC = mix(0.02, clamp(raw_metal * 1.12, 0.72, 0.95), m_mask);
	ROUGHNESS = mix(r_nonmetal, r_metal, m_mask);
	SPECULAR = mix(0.42, 0.64, m_mask);
	NORMAL_MAP = final_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.15;

	// Subtle Skyrim northern sky grazing rim on armor edges & shoulders
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.6);
	EMISSION = rim_color * fresnel * rim_strength * mix(0.35, 1.0, m_mask);
}
