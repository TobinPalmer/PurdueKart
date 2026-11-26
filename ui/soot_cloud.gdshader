shader_type canvas_item;
render_mode unshaded;

uniform float coverage : hint_range(0.0, 1.0) = 0.0;

float hash_cell(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), f.x), f.y);
}

float plume(vec2 p, vec2 center, vec2 radius) {
	vec2 edge = (p - center) / radius;
	return 1.0 - smoothstep(0.22, 1.0, dot(edge, edge));
}

// Round the joins where two billows overlap.
float merge_plumes(float a, float b) {
	float overlap = max(0.14 - abs(a - b), 0.0) / 0.14;
	return max(a, b) + overlap * overlap * 0.035;
}

void fragment() {
	float t = TIME * 0.48;
	vec2 flow = UV * vec2(5.1, 3.6);
	float billow = noise(flow + vec2(t * 0.21, t * 0.36));
	float folds = noise(flow * 1.9 + vec2(9.0 - t * 0.17, 4.0 + t * 0.24));
	float soot = mix(billow, folds, 0.32);
	vec2 warped = UV + vec2(billow - 0.5, folds - 0.5) * vec2(0.12, 0.16);
	warped += vec2(sin(t), cos(t * 0.8)) * vec2(0.016, 0.022);

	float center = plume(warped, vec2(0.50, 0.49), vec2(0.37, 0.34));
	float left = plume(warped, vec2(0.31, 0.61), vec2(0.31, 0.30));
	float right = plume(warped, vec2(0.64, 0.67), vec2(0.33, 0.30));
	float trail = plume(warped, vec2(0.73, 0.37), vec2(0.27, 0.23));
	float field = merge_plumes(merge_plumes(center, left * 0.91), merge_plumes(right * 0.92, trail * 0.63));
	float edge = field + (soot - 0.5) * 0.09 - mix(1.15, 0.13, coverage);
	// Antialias the contour, with opaque pigment throughout the interior.
	float pixel = max(fwidth(edge), 0.001);
	float alpha = smoothstep(-pixel, pixel, edge);
	float density = smoothstep(0.04, 0.84, field);
	vec3 pigment = mix(vec3(0.011, 0.013, 0.017), vec3(0.092, 0.101, 0.114),
		(1.0 - density * 0.85) * soot);
	COLOR = vec4(pigment, alpha);
}
