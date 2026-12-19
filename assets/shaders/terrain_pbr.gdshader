shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D trail_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_orm : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float uv_scale = 2.05;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = UV * uv_scale;
	vec2 uv_macro = v_world_pos.xz * 0.018;

	// Normalize 4-channel vertex-color terrain splat weights (R=mud, G=gravel trail, B=alpine grass, A=steep cliff)
	vec4 w = COLOR;
	float sum = max(0.0001, w.r + w.g + w.b + w.a);
	w /= sum;

	// Organic anti-tiling macro modulation (cheap value noise, zero blur)
	float n_large = vnoise(v_world_pos.xz * 0.055);
	float n_med   = vnoise(v_world_pos.xz * 0.22 + vec2(9.1, -4.3));

	vec3 c_mud   = texture(mud_albedo, uv1).rgb * vec3(0.68, 0.62, 0.55);
	vec3 c_trail = texture(trail_albedo, uv1 * 0.92).rgb * vec3(0.72, 0.68, 0.62);
	vec3 c_grass = texture(grass_albedo, uv1 * 0.78).rgb * vec3(0.56, 0.69, 0.47);
	vec3 c_cliff = texture(cliff_albedo, uv1 * 0.62).rgb * vec3(0.62, 0.64, 0.68);

	vec3 n_mud   = texture(mud_normal, uv1).rgb;
	vec3 n_trail = texture(trail_normal, uv1 * 0.92).rgb;
	vec3 n_grass = texture(grass_normal, uv1 * 0.78).rgb;
	vec3 n_cliff = texture(cliff_normal, uv1 * 0.62).rgb;

	vec3 o_mud   = texture(mud_orm, uv1).rgb;
	vec3 o_trail = texture(trail_orm, uv1 * 0.92).rgb;
	vec3 o_grass = texture(grass_orm, uv1 * 0.78).rgb;
	vec3 o_cliff = texture(cliff_orm, uv1 * 0.62).rgb;

	vec3 col = c_mud * w.r + c_trail * w.g + c_grass * w.b + c_cliff * w.a;
	vec3 nrm = n_mud * w.r + n_trail * w.g + n_grass * w.b + n_cliff * w.a;
	vec3 orm = o_mud * w.r + o_trail * w.g + o_grass * w.b + o_cliff * w.a;

	// Break up distant repetition with organic large-scale Calradian moisture & soil variation
	float macro1 = sin(uv_macro.x * 3.1 + cos(uv_macro.y * 2.7)) * 0.13;
	float macro2 = (n_large - 0.5) * 0.22 + (n_med - 0.5) * 0.10;
	float wetness = smoothstep(32.0, 2.0, v_world_pos.z) * smoothstep(26.0, 4.0, abs(v_world_pos.x)) * w.r;

	// The worn approaches blend into wetter grass in the margins.
	float lane = min(abs(v_world_pos.x), abs(abs(v_world_pos.x) - 15.5));
	float verge = smoothstep(2.0, 6.5, lane + 0.86 * sin(v_world_pos.z * 0.58));
	float cover = verge * smoothstep(2.0, 11.0, v_world_pos.z) * (1.0 - w.a);
	col = mix(col, c_grass * vec3(0.82, 0.93, 0.72), cover * 0.54);
	nrm = mix(nrm, n_grass, cover * 0.45);
	col *= mix(1.0, 0.76, smoothstep(43.0, 49.0, v_world_pos.z) * (1.0 - smoothstep(63.0, 68.0, v_world_pos.z)));

	// 5th Layer: Authentic Worn Medieval Stone Cobblestone inside the Castle Courtyard (z < -0.5) & Gatehouse Causeway!
	float in_court_z = smoothstep(0.8, -1.6, v_world_pos.z) * smoothstep(-36.0, -26.0, v_world_pos.z);
	float in_court_x = smoothstep(34.5, 29.5, abs(v_world_pos.x));
	float in_gate_road = smoothstep(6.2, 2.2, abs(v_world_pos.x)) * smoothstep(7.5, 1.5, v_world_pos.z) * smoothstep(-3.0, 0.5, v_world_pos.z);
	float cobble_zone = clamp(in_court_z * in_court_x + in_gate_road * 0.85, 0.0, 1.0);
	// Patchy dirt & mud drift partially covering courtyard flagstones for grounded realism
	float cobble_mask = cobble_zone * smoothstep(0.22, 0.68, 0.42 + n_med * 0.58) * (1.0 - w.a);
	if (cobble_mask > 0.005) {
		vec2 uv_cob = v_world_pos.xz * 0.34;
		vec3 c_cob = texture(cobble_albedo, uv_cob).rgb * vec3(0.76, 0.75, 0.72);
		vec3 n_cob = texture(cobble_normal, uv_cob).rgb;
		vec3 o_cob = texture(cobble_orm, uv_cob).rgb;
		col = mix(col, c_cob, cobble_mask);
		nrm = mix(nrm, n_cob, cobble_mask);
		orm = mix(orm, o_cob, cobble_mask);
		wetness *= (1.0 - cobble_mask * 0.7);
	}

	ALBEDO = col * clamp(0.88 + macro1 + macro2 - wetness * 0.16, 0.48, 1.08);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.24;
	AO = clamp(orm.r, 0.30, 1.0);
	ROUGHNESS = clamp(orm.g * (1.0 - wetness * 0.38), 0.36, 0.98);
	METALLIC = 0.0;
}
