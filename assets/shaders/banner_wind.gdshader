shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 banner_color : source_color = vec4(0.14, 0.28, 0.52, 1.0);
uniform vec4 trim_color : source_color = vec4(0.76, 0.60, 0.25, 1.0);
uniform sampler2D cloth_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float wind_speed = 3.2;
uniform float wind_strength = 0.24;

void vertex() {
	// UV.y = 0 at top bar (pinned), UV.y = 1 at bottom tattered hem (flutters freely!)
	float sway = clamp(UV.y, 0.0, 1.0);
	float phase = TIME * wind_speed + VERTEX.x * 2.1 + VERTEX.y * 1.4;
	float wave = sin(phase) * 0.65 + sin(phase * 2.3 + 1.1) * 0.35;
	VERTEX.z += wave * wind_strength * sway * sway;
	VERTEX.x += cos(phase * 0.8) * wind_strength * 0.22 * sway;
}

void fragment() {
	vec3 weave = texture(cloth_tex, UV * vec2(2.0, 4.0)).rgb;
	// Subtle gold border trim along left/right edges & medieval heraldic cross!
	float edge = step(UV.x, 0.08) + step(0.92, UV.x);
	float cross_v = (1.0 - step(0.10, abs(UV.x - 0.5))) * step(0.18, UV.y) * step(UV.y, 0.72);
	float cross_h = (1.0 - step(0.055, abs(UV.y - 0.38))) * step(0.24, UV.x) * step(UV.x, 0.76);
	float gold_mask = clamp(edge + max(cross_v, cross_h), 0.0, 1.0);
	vec3 base = mix(banner_color.rgb, trim_color.rgb, gold_mask * 0.88);
	// Gritty bottom smoke & dirt gradient
	float grime = mix(1.0, 0.68, UV.y * UV.y);
	ALBEDO = base * mix(vec3(0.85), weave * 1.25, 0.55) * grime;
	ROUGHNESS = 0.88;
	METALLIC = gold_mask * 0.25;
}
