shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float time_s = 0.0;
uniform float offset = 0.0;
uniform float intensity = 1.0;

float h21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 v = fract(sin(dot(i, vec2(127.1, 311.7)) + vec4(0.0, 127.1, 311.7, 438.8)) * 43758.5453);
	return mix(mix(v.x, v.y, f.x), mix(v.z, v.w, f.x), f.y);
}

float fbm(vec2 p) {
	return h21(p) * 0.56 + h21(p * 2.07 + 1.3) * 0.29 + h21(p * 4.19 + 2.7) * 0.15;
}

void vertex() {
	// Cylindrical Y-upright billboard that PRESERVES node scale!
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 fwd = vec3(cam_fwd.x, 0.0, cam_fwd.z);
	if (dot(fwd, fwd) < 0.0001) {
		fwd = vec3(0.0, 0.0, 1.0);
	} else {
		fwd = normalize(fwd);
	}
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	vec3 up = vec3(0.0, 1.0, 0.0);
	mat4 bb = mat4(
		vec4(right * sx, 0.0),
		vec4(up * sy, 0.0),
		vec4(fwd, 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	float y = 1.0 - UV.y; // 0 = base of flame, 1 = flame tip
	float x = UV.x - 0.5;
	float t = time_s + offset;

	// Rising turbulent flame noise
	vec2 n_uv = vec2(x * 5.2, y * 3.4 - t * 3.4);
	float turb = fbm(n_uv);
	float sway = 0.11 * y * sin(y * 6.8 - t * 6.2) + 0.10 * (turb - 0.5) * (0.35 + y);

	// Narrowing teardrop silhouette: wider near base, sharply tapered wispy licks at top
	float width = mix(0.26, 0.04, pow(y, 0.85));
	float dx = abs(x + sway) / max(0.02, width);
	float core_shape = 1.0 - dx * dx - y * 0.58 + (turb - 0.45) * (0.52 + 0.85 * y);

	// Strict smooth border masks on ALL 4 sides -> ZERO visible quad box ever!
	float mask_x = 1.0 - smoothstep(0.28, 0.48, abs(x));
	float mask_y = smoothstep(0.0, 0.14, y) * (1.0 - smoothstep(0.74, 0.98, y));
	float radial = 1.0 - smoothstep(0.18, 0.48, length(vec2(x * 1.15, (y - 0.24) * 0.72)));

	float flame = smoothstep(0.05, 0.55, core_shape) * mask_x * mask_y;
	float ember_halo = radial * 0.22 * (1.0 - y * 0.75) * mask_x * mask_y;

	// Natural medieval torch / fire-arrow palette (crimson edge -> rich orange -> bright golden core)
	vec3 col_outer = vec3(1.05, 0.15, 0.015);
	vec3 col_mid   = vec3(1.85, 0.62, 0.06);
	vec3 col_core  = vec3(2.35, 1.55, 0.48);
	vec3 col = mix(col_outer, col_mid, smoothstep(0.10, 0.52, core_shape));
	col = mix(col, col_core, smoothstep(0.56, 0.98, core_shape) * (1.0 - y * 0.75));

	float alpha = clamp((flame * 0.92 + ember_halo) * intensity, 0.0, 1.0);
	ALBEDO = col * intensity;
	ALPHA = alpha;
}
