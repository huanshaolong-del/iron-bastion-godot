shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint_color : source_color = vec4(0.84, 0.83, 0.80, 1.0);
uniform float uv_scale = 1.0;
uniform float normal_depth = 1.55;
uniform float roughness_mul = 0.92;
uniform float base_weather_height = 2.6;
uniform float macro_variation = 0.20;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_a = UV * uv_scale;
	// Subtle low-frequency world-space breakup kills obvious masonry tiling across 60m walls!
	vec2 w_coord = vec2(v_world_pos.x + v_world_pos.z * 0.73, v_world_pos.y * 1.15);
	float n_big = vnoise(w_coord * 0.17);
	float n_mid = vnoise(w_coord * 0.52 + vec2(13.7, -7.1));
	float n_fine = vnoise(w_coord * 1.45 + vec2(-5.2, 19.4));
	float patch_mix = smoothstep(0.35, 0.78, n_big * 0.65 + n_mid * 0.35);

	// Dual-offset stone lookup breaks repeating stone silhouettes without blurring mortar seams
	vec2 uv_b = uv_a * 0.62 + vec2(0.37, 0.61);
	vec3 col_a = texture(albedo_tex, uv_a).rgb;
	vec3 col_b = texture(albedo_tex, uv_b).rgb;
	vec3 nrm_a = texture(normal_tex, uv_a).rgb;
	vec3 orm_a = texture(orm_tex, uv_a).rgb;

	// Preserve crisp primary bricks while injecting subtle macro stone variation
	vec3 base_col = mix(col_a, col_a * (0.78 + col_b * 0.48), patch_mix * 0.52) * tint_color.rgb;

	// Warm/cool aged stone patina & vertical rainwater streaks
	float streak = vnoise(vec2((v_world_pos.x + v_world_pos.z) * 0.85, v_world_pos.y * 0.11));
	float streak_dark = smoothstep(0.55, 0.92, streak) * (1.0 - abs(v_world_nrm.y)) * 0.16;
	vec3 stone_shift = mix(vec3(0.95, 0.97, 1.02), vec3(1.04, 1.00, 0.94), n_mid);
	float tone = 1.0 + (n_big - 0.5) * macro_variation * 2.0 + (n_fine - 0.5) * 0.08 - streak_dark;
	base_col *= stone_shift * tone;

	// Authentic ground-contact damp moss & siege mud splash near castle/courtyard base (y < 2.6m)
	float h_ground = smoothstep(base_weather_height, 0.15, v_world_pos.y + (n_mid - 0.5) * 1.1);
	float moss_mask = h_ground * smoothstep(0.32, 0.75, n_mid * 0.6 + n_fine * 0.4) * (1.0 - max(0.0, v_world_nrm.y) * 0.5);
	vec3 damp_mud = vec3(0.19, 0.21, 0.15);
	base_col = mix(base_col, base_col * 0.52 + damp_mud * 0.35, moss_mask * 0.62);

	// Top horizontal coping / rampart deck slight weathered grit & edge brightening
	float top_wear = smoothstep(0.65, 0.95, v_world_nrm.y);
	base_col = mix(base_col, base_col * vec3(0.92, 0.91, 0.87), top_wear * 0.30);

	ALBEDO = clamp(base_col, vec3(0.02), vec3(0.95));
	NORMAL_MAP = nrm_a;
	NORMAL_MAP_DEPTH = normal_depth;
	AO = clamp(orm_a.r * mix(1.0, 0.74, h_ground * 0.55), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.76;
	ROUGHNESS = clamp(orm_a.g * roughness_mul * mix(1.0, 0.70, moss_mask), 0.34, 0.96);
	SPECULAR = 0.42;
	METALLIC = 0.0;
}
