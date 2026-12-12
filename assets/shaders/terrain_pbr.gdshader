shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mud_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_orm : filter_linear_mipmap, repeat_enable;

uniform sampler2D trail_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D trail_orm : filter_linear_mipmap, repeat_enable;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_orm : filter_linear_mipmap, repeat_enable;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_orm : filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 1.65;
varying vec3 v_world_pos;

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

	vec3 c_mud   = texture(mud_albedo, uv1).rgb * vec3(0.66, 0.61, 0.54);
	vec3 c_trail = texture(trail_albedo, uv1 * 0.92).rgb * vec3(0.70, 0.66, 0.60);
	vec3 c_grass = texture(grass_albedo, uv1 * 0.72).rgb * vec3(0.56, 0.68, 0.48);
	vec3 c_cliff = texture(cliff_albedo, uv1 * 0.65).rgb * vec3(0.60, 0.62, 0.66);

	vec3 n_mud   = texture(mud_normal, uv1).rgb;
	vec3 n_trail = texture(trail_normal, uv1 * 0.92).rgb;
	vec3 n_grass = texture(grass_normal, uv1 * 0.72).rgb;
	vec3 n_cliff = texture(cliff_normal, uv1 * 0.65).rgb;

	vec3 o_mud   = texture(mud_orm, uv1).rgb;
	vec3 o_trail = texture(trail_orm, uv1 * 0.92).rgb;
	vec3 o_grass = texture(grass_orm, uv1 * 0.72).rgb;
	vec3 o_cliff = texture(cliff_orm, uv1 * 0.65).rgb;

	vec3 col = c_mud * w.r + c_trail * w.g + c_grass * w.b + c_cliff * w.a;
	vec3 nrm = n_mud * w.r + n_trail * w.g + n_grass * w.b + n_cliff * w.a;
	vec3 orm = o_mud * w.r + o_trail * w.g + o_grass * w.b + o_cliff * w.a;

	// Break up distant repetition with organic large-scale Calradian moisture & soil variation
	float macro1 = sin(uv_macro.x * 3.1 + cos(uv_macro.y * 2.7)) * 0.14;
	float macro2 = cos(uv_macro.x * 7.3 - uv_macro.y * 6.4) * 0.10;
	float wetness = smoothstep(32.0, 2.0, v_world_pos.z) * smoothstep(26.0, 4.0, abs(v_world_pos.x)) * w.r;

	// The worn approaches blend into wetter grass in the margins.
	float lane = min(abs(v_world_pos.x), abs(abs(v_world_pos.x)-15.5));
	float verge = smoothstep(2.0, 6.5, lane + 0.86*sin(v_world_pos.z*0.58));
	float cover = verge * smoothstep(2.0, 11.0, v_world_pos.z) * (1.0-w.a);
	col = mix(col, c_grass * vec3(.8,.92,.72), cover * .54);
	col *= mix(1.0,.76,smoothstep(43.,49.,v_world_pos.z)*(1.0-smoothstep(63.,68.,v_world_pos.z)));
	ALBEDO = col * clamp(0.86 + macro1 + macro2 - wetness * 0.16, 0.48, 1.05);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.04;
	AO = clamp(orm.r, 0.30, 1.0);
	ROUGHNESS = clamp(orm.g * (1.0 - wetness * 0.38), 0.36, 0.98);
	METALLIC = 0.0;
}
