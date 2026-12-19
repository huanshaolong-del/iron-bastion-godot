shader_type spatial;
uniform float march = 0.0;
varying vec3 tone;
void vertex() {
	float phase = INSTANCE_CUSTOM.r * 6.283 + march * 6.6;
	float gait = sin(phase);
	VERTEX.y += 0.046 * abs(gait);
	VERTEX.z += 0.23 * gait * (1.0 - smoothstep(0.03,0.82,VERTEX.y)) * sign(VERTEX.x);
	VERTEX.x += 0.036 * gait * VERTEX.y;
	tone = COLOR.rgb * (0.68 + INSTANCE_CUSTOM.g * 0.54);
}
void fragment() {
	ALBEDO = tone;
	float is_metal = smoothstep(0.06, 0.14, min(tone.r, min(tone.g, tone.b)));
	METALLIC = is_metal * 0.65;
	ROUGHNESS = mix(0.86, 0.42, is_metal);
}
