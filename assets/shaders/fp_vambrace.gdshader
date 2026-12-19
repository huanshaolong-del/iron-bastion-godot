shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leather_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;

	// Classify material zones directly from the bespoke bracer albedo:
	// 1. Stitched dark-brown leather straps (warm brownish, low blue, darker luminance)
	float warmth = col.r - col.b;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float is_leather = smoothstep(0.055, 0.12, warmth) * (1.0 - smoothstep(0.26, 0.42, luma));
	// 2. Tarnished antique bronze buckles & rivets (warm olive/gold, medium luminance)
	float is_brass = smoothstep(0.05, 0.14, (col.r * 0.65 + col.g * 0.45) - col.b * 1.15) * smoothstep(0.18, 0.34, luma) * (1.0 - is_leather);
	// 3. Hammered brushed steel plate & wrought-iron cuffs
	float is_steel = clamp(1.0 - is_leather - is_brass, 0.0, 1.0);

	// Blend authentic micro-normal maps per surface zone (steel hammer grain vs leather pores)
	vec3 n_steel = texture(steel_normal, UV * vec2(2.0, 2.0)).rgb;
	vec3 n_leath = texture(leather_normal, UV * vec2(4.0, 4.0)).rgb;
	vec3 n_mix = mix(n_steel, n_leath, is_leather);

	// Slight lift so satin forged steel never crushes to pitch black in shaded rampart angles
	ALBEDO = col * mix(vec3(1.08, 1.10, 1.13), vec3(1.18, 1.10, 1.02), is_leather + is_brass * 0.5);
	NORMAL_MAP = n_mix;
	NORMAL_MAP_DEPTH = mix(0.95, 1.35, is_leather);
	ROUGHNESS = clamp(is_steel * 0.44 + is_brass * 0.38 + is_leather * 0.78, 0.32, 0.90);
	METALLIC = clamp(is_steel * 0.56 + is_brass * 0.72, 0.0, 0.78);
}
