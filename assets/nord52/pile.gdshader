shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;

uniform float fibre_count = 26.0;
uniform float is_beard = 1.0;

float hash1(float p) {
	return fract(sin(p * 11.389) * 438.191);
}

float value1(float u) {
	float fl = floor(u);
	return mix(hash1(fl), hash1(fl + 1.0), smoothstep(0.05, 0.95, fract(u)));
}

void fragment() {
	float t = clamp(UV.y, 0.0, 1.0);
	float seed = COLOR.r * 179.0 + COLOR.g * 97.0 + COLOR.b * 43.0;
	// Subtle organic lock wave so strands never look like rigid ruler stripes
	float wave = (0.055 * sin(t * 5.2 + seed) + 0.022 * sin(t * 11.5 - seed * 0.7)) * t;
	float x = UV.x + wave;
	float u = x * fibre_count;

	// 3-octave multi-scale hair/fur strands (clump + primary strand + fine micro-hairs)
	float clump = value1(u * 0.42 + seed * 0.13);
	float fine1 = value1(u);
	float fine2 = value1(u * 2.15 + 7.3);
	float fine3 = value1(u * 4.40 + 19.1);
	float strand = clump * 0.24 + fine1 * 0.40 + fine2 * 0.24 + fine3 * 0.12;

	float w = smoothstep(0.75, 2.5, fwidth(u));
	float grain = mix(strand, 0.54, w);

	// Organic wispy tip tapering per strand (eliminates blunt square-cut beard/fur ends!)
	float edge = abs(x - 0.5) * 2.0;
	float strand_len = 0.62 + 0.38 * clamp(fine1 * 0.65 + clump * 0.35, 0.0, 1.0);
	float tip_start = mix(0.24, 0.32, is_beard);
	float tip = smoothstep(tip_start, strand_len, t) * (0.78 + 0.52 * (1.0 - strand));
	float root_fade = mix(0.86 + 0.14 * smoothstep(0.0, 0.14, t), 1.0 - smoothstep(0.0, 0.10, t) * 0.08, is_beard);
	float coverage = 1.0 - smoothstep(0.26, 1.08, edge * 0.88 + tip + (0.52 - grain) * 0.92);

	ALPHA = coverage * root_fade;
	ALPHA_SCISSOR_THRESHOLD = 0.42;

	// Rich root-to-tip lighting depth without pitch-black collar seam + weathered guard-hair micro-tints
	float root_ao = mix(0.84 + 0.30 * smoothstep(0.0, 0.72, t), 0.66 + 0.48 * smoothstep(0.0, 0.82, t), is_beard);
	float guard_tip = smoothstep(0.62, 0.96, grain) * smoothstep(0.30, 0.95, t) * mix(0.22, 0.12, is_beard);
	vec3 base_col = COLOR.rgb * (0.50 + 0.96 * grain) * root_ao;
	vec3 guard_col = mix(COLOR.rgb * 1.35 + vec3(0.05), vec3(0.78, 0.75, 0.70), 0.35);

	// Soft anisotropic hair rim scatter in skylight / torchlight
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float sheen = fresnel * (0.14 + 0.18 * grain) * smoothstep(0.08, 0.70, t);

	ALBEDO = mix(base_col, guard_col, guard_tip) + COLOR.rgb * sheen;
	ROUGHNESS = clamp(mix(0.74, 0.68, is_beard) + (0.55 - grain) * 0.20 - sheen * 0.25, 0.46, 0.92);
	SPECULAR = mix(0.26, 0.32, is_beard);
	NORMAL_MAP = vec3(0.5 + (fine1 - 0.5) * 0.52 + (fine2 - 0.5) * 0.26, 0.5 + (t - 0.45) * 0.24, 1.0);
	NORMAL_MAP_DEPTH = 1.05;
}
