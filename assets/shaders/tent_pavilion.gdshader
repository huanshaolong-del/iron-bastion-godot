shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D linen_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D linen_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D linen_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 cream_color : source_color = vec4(0.54, 0.47, 0.36, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.32, 0.10, 0.09, 1.0);
uniform float uv_scale = 2.8;

varying vec3 v_local_pos;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_t = UV * uv_scale;
	vec3 weave_col = texture(linen_albedo, uv_t).rgb;
	vec3 weave_nrm = texture(linen_normal, uv_t).rgb;
	vec3 weave_orm = texture(linen_orm, uv_t).rgb;

	// Broad weathered medieval war pavilion panels: unbleached ochre canvas with muted imperial burgundy bands!
	float stripe_coord = v_local_pos.z * 0.56 + 0.15;
	float cell = fract(stripe_coord);
	float stripe_mask = smoothstep(0.62, 0.67, cell) * (1.0 - smoothstep(0.95, 1.0, cell));
	// Hand-stitched canvas bolt seams every panel
	float seam = smoothstep(0.028, 0.0, abs(cell - 0.64)) + smoothstep(0.028, 0.0, min(cell, 1.0 - cell));
	// Weathered burgundy eave valence & lower hem trim
	float eave_trim = smoothstep(1.58, 1.66, v_local_pos.y) * (1.0 - smoothstep(1.88, 1.96, v_local_pos.y));

	vec3 cloth_base = mix(cream_color.rgb, stripe_color.rgb, max(stripe_mask * 0.88, eave_trim * 0.85));
	float weave_luma = dot(weave_col, vec3(0.333));
	float weave_detail = clamp(0.74 + (weave_luma - 0.42) * 1.18, 0.56, 1.24);
	vec3 col = cloth_base * weave_detail;

	// Rain streaks dripping down roof pitch + sun-bleached blotches
	float stain = vnoise(v_world_pos.xz * 0.55 + vec2(v_local_pos.y * 0.35, 0.0));
	float rain_streak = vnoise(vec2(v_local_pos.z * 3.8 + v_world_pos.x * 0.4, v_local_pos.y * 0.65));
	col *= (1.0 - seam * 0.28) * (0.80 + stain * 0.24) * (0.88 + rain_streak * 0.14);

	// Ground mud splash & siege grime darkening along lower tent skirts (local y < 1.2m)
	float mud_h = smoothstep(1.25, 0.05, v_local_pos.y + (stain - 0.5) * 0.50);
	col = mix(col, vec3(0.21, 0.17, 0.12), mud_h * 0.72);

	ALBEDO = col;
	NORMAL_MAP = weave_nrm;
	NORMAL_MAP_DEPTH = 1.25;
	AO = clamp(weave_orm.r * (1.0 - seam * 0.38), 0.32, 1.0);
	ROUGHNESS = clamp(weave_orm.g * 0.98, 0.76, 0.99);
	METALLIC = 0.0;
}
