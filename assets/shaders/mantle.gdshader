shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D wool : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wool_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float flutter = 0.0;
uniform float stride = 0.0;

void vertex() {
	float hem = UV.y * UV.y;
	VERTEX.z -= hem * (stride * 0.24 + 0.07 * sin(flutter + 5.0 * UV.y + 3.8 * UV.x));
	VERTEX.x += 0.06 * hem * sin(flutter * 0.75 + UV.y * 4.0);
}

void fragment() {
	vec3 tex_col = texture(wool, UV).rgb;
	float gold_chroma = (tex_col.r * 0.72 + tex_col.g * 0.48) - tex_col.b * 1.35;
	float gold_luma = max(tex_col.r, tex_col.g);
	float gold = smoothstep(0.08, 0.24, gold_chroma) * smoothstep(0.26, 0.48, gold_luma);

	ALBEDO = tex_col * mix(0.96, 0.78, UV.y * UV.y);
	NORMAL_MAP = texture(wool_normal, UV * vec2(2.4, 4.0)).rgb;
	NORMAL_MAP_DEPTH = mix(0.95, 1.30, gold);
	ROUGHNESS = mix(0.92, 0.42, gold);
	METALLIC = gold * 0.48;
}
