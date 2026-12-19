shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 banner_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 trim_color : source_color = vec4(0.86, 0.72, 0.34, 1.0);
uniform sampler2D cloth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wind_speed = 3.2;
uniform float wind_strength = 0.24;

void vertex() {
	// UV.y = 0 at top bar/shoulders (pinned), UV.y = 1 at bottom tattered hem (flutters freely!)
	float sway = clamp(UV.y, 0.0, 1.0);
	float phase = TIME * wind_speed + VERTEX.x * 2.1 + VERTEX.y * 1.4;
	float wave = sin(phase) * 0.65 + sin(phase * 2.3 + 1.1) * 0.35;
	VERTEX.z += wave * wind_strength * sway * sway;
	VERTEX.x += cos(phase * 0.8) * wind_strength * 0.22 * sway;
}

void fragment() {
	vec3 tex_col = texture(cloth_tex, UV).rgb;
	// Detect gold/bronze embroidered thread pixels (warm high R+G vs lower B) for authentic metallic sheen!
	float gold_chroma = (tex_col.r * 0.72 + tex_col.g * 0.48) - tex_col.b * 1.35;
	float gold_luma = max(tex_col.r, tex_col.g);
	float gold_mask = smoothstep(0.06, 0.22, gold_chroma) * smoothstep(0.24, 0.48, gold_luma);

	// Gentle tint compatibility + subtle bottom wear shadow
	vec3 col = tex_col * mix(banner_color.rgb, trim_color.rgb, gold_mask * 0.25);
	float hem_shade = mix(1.02, 0.86, UV.y * UV.y);

	ALBEDO = col * hem_shade;
	NORMAL_MAP = texture(weave_normal, UV * vec2(2.4, 4.4)).rgb;
	NORMAL_MAP_DEPTH = mix(0.85, 1.25, gold_mask);
	ROUGHNESS = mix(0.90, 0.44, gold_mask);
	METALLIC = gold_mask * 0.45;
}
