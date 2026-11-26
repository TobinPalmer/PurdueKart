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
	vec2 flow = UV * vec2(7.0, 4.6) + vec2(TIME * 0.26, TIME * 0.43);
	float billow = noise(flow);
	float folds = noise(flow * 2.05 + vec2(9.0, 4.0));
	float wisps = noise(flow * 4.1 + vec2(1.0, 11.0));
	float soot = billow * 0.57 + folds * 0.29 + wisps * 0.14;
	vec2 warped = UV + vec2(billow - 0.5, folds - 0.5) * vec2(0.21, 0.28);

	float center = plume(warped, vec2(0.50, 0.49), vec2(0.37, 0.34));
	float left = plume(warped, vec2(0.31, 0.61), vec2(0.31, 0.30));
	float right = plume(warped, vec2(0.64, 0.67), vec2(0.33, 0.30));
	float trail = plume(warped, vec2(0.73, 0.37), vec2(0.27, 0.23));
	float field = max(center, max(left * 0.91, max(right * 0.92, trail * 0.63)));
	float mask = field + (soot - 0.48) * 0.25;
	// Expand and contract the silhouette. Covered pixels always hide the road.
	if (mask < mix(1.15, 0.13, coverage)) {
		discard;
	}
	float density = smoothstep(0.04, 0.84, mask);
	vec3 pigment = mix(vec3(0.011, 0.013, 0.017), vec3(0.092, 0.101, 0.114),
		(1.0 - density * 0.85) * soot);
	COLOR = vec4(pigment, 1.0);
}
