shader_type spatial;
render_mode cull_disabled;
uniform sampler2D wool : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float flutter = 0.0;
uniform float stride = 0.0;
void vertex() {
	float hem = UV.y * UV.y;
	VERTEX.z -= hem * (stride * 0.24 + 0.07 * sin(flutter + 5.0 * UV.y + 3.8 * UV.x));
	VERTEX.x += 0.06 * hem * sin(flutter * 0.75 + UV.y * 4.0);
}
void fragment() {
	vec2 p = UV - vec2(.5,.44);
	p.x = abs(p.x);
	float edge = min(.5-p.x, 1.0-UV.y);
	float braid = (step(.030,edge)-step(.053,edge)) + (step(.071,edge)-step(.078,edge));
	float knot = abs(p.x * 1.28 + abs(p.y)*.90 - .14);
	float motif = 1.0-smoothstep(.013,.023,knot);
	motif = max(motif,step(p.x,.018)*step(abs(p.y),.215));
	float gold = max(motif,braid);
	vec3 cloth = mix(vec3(.32,.009,.018),vec3(.92,.49,.092),gold);
	ALBEDO = cloth * (0.60 + texture(wool,UV*vec2(1.5,2.5)).rgb*.78);
	ROUGHNESS = mix(.94,.52,gold);
	METALLIC = gold * .32;
}
