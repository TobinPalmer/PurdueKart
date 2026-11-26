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

void fragment() {
	float t = TIME * 0.48;
	vec2 flow = UV * vec2(5.1, 3.6);
	float billow = noise(flow + vec2(t * 0.21, t * 0.36));
	float folds = noise(flow * 1.9 + vec2(9.0 - t * 0.17, 4.0 + t * 0.24));
	float soot = mix(billow, folds, 0.32);
	vec2 warped = UV + vec2(billow - 0.5, folds - 0.5) * vec2(0.083, 0.11);
	warped += vec2(sin(t), cos(t * 0.8)) * vec2(0.016, 0.022);

	// Separate blotches leave open space between them, including near the road center.
	float left = plume(warped, vec2(0.29, 0.53), vec2(0.145, 0.205));
	float lower = plume(warped, vec2(0.55, 0.70), vec2(0.132, 0.166));
	float right = plume(warped, vec2(0.74, 0.47), vec2(0.135, 0.175));
	float upper = plume(warped, vec2(0.48, 0.31), vec2(0.073, 0.100));
	float field = max(max(left, lower * 0.95), max(right * 0.91, upper * 0.80));
	float edge = field + (soot - 0.5) * 0.05 - mix(1.15, 0.13, coverage);
	// Antialias the contour, with opaque pigment throughout the interior.
	float pixel = max(fwidth(edge), 0.001);
	float alpha = smoothstep(-pixel, pixel, edge);
	float density = smoothstep(0.04, 0.84, field);
	vec3 pigment = mix(vec3(0.011, 0.013, 0.017), vec3(0.092, 0.101, 0.114),
		(1.0 - density * 0.85) * soot);
	COLOR = vec4(pigment, alpha);
}
