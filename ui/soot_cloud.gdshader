shader_type canvas_item;
render_mode unshaded;

uniform float coverage : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

const vec2 MAIN_IMPACT = vec2(0.392, 0.423);
const vec2 SIDE_IMPACT = vec2(0.695, 0.495);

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

float deposit(vec2 p, vec2 center, vec2 radius) {
	return (length((p - center) / radius) - 1.0) * min(radius.x, radius.y);
}

float blend_deposits(float a, float b, float width) {
	float overlap = max(width - abs(a - b), 0.0) / width;
	return min(a, b) - overlap * overlap * width * 0.25;
}

float streak(vec2 p, vec2 from, vec2 to, float near_width, float far_width) {
	vec2 axis = to - from;
	float along = clamp(dot(p - from, axis) / dot(axis, axis), 0.0, 1.0);
	float width = mix(near_width, far_width, smoothstep(0.18, 0.94, along));
	return length(p - from - axis * along) - width;
}

float main_deposit(vec2 p) {
	float field = deposit(p, MAIN_IMPACT, vec2(0.177, 0.215));
	field = blend_deposits(field, deposit(p, vec2(0.300, 0.387), vec2(0.112, 0.202)), 0.047);
	field = blend_deposits(field, deposit(p, vec2(0.450, 0.320), vec2(0.114, 0.150)), 0.042);
	field = blend_deposits(field, streak(p, vec2(0.292, 0.383), vec2(0.165, 0.277), 0.039, 0.010), 0.022);
	field = blend_deposits(field, streak(p, vec2(0.330, 0.336), vec2(0.300, 0.163), 0.044, 0.016), 0.030);
	field = blend_deposits(field, streak(p, vec2(0.434, 0.266), vec2(0.468, 0.138), 0.031, 0.011), 0.022);
	field = blend_deposits(field, streak(p, vec2(0.482, 0.392), vec2(0.582, 0.320), 0.036, 0.009), 0.024);
	field = blend_deposits(field, streak(p, vec2(0.295, 0.496), vec2(0.195, 0.666), 0.046, 0.015), 0.031);
	field = blend_deposits(field, streak(p, vec2(0.372, 0.533), vec2(0.371, 0.719), 0.042, 0.015), 0.026);
	return field;
}

float side_deposit(vec2 p) {
	float field = deposit(p, SIDE_IMPACT, vec2(0.128, 0.192));
	field = blend_deposits(field, deposit(p, vec2(0.655, 0.446), vec2(0.093, 0.138)), 0.033);
	field = blend_deposits(field, deposit(p, vec2(0.761, 0.554), vec2(0.083, 0.144)), 0.035);
	field = blend_deposits(field, streak(p, vec2(0.658, 0.425), vec2(0.623, 0.265), 0.037, 0.013), 0.025);
	field = blend_deposits(field, streak(p, vec2(0.738, 0.442), vec2(0.811, 0.341), 0.034, 0.013), 0.023);
	field = blend_deposits(field, streak(p, vec2(0.773, 0.513), vec2(0.865, 0.502), 0.025, 0.009), 0.024);
	field = blend_deposits(field, streak(p, vec2(0.739, 0.607), vec2(0.768, 0.753), 0.041, 0.010), 0.026);
	field = blend_deposits(field, streak(p, vec2(0.662, 0.589), vec2(0.616, 0.713), 0.029, 0.009), 0.026);
	return field;
}

void fragment() {
	// Expansion is brief. Once deposited, the soot stays fixed relative to the visor.
	float main_scale = mix(0.10, 1.0, smoothstep(0.0, 0.84, coverage));
	float side_scale = mix(0.06, 1.0, smoothstep(0.16, 1.0, coverage));
	vec2 main_p = MAIN_IMPACT + (UV - MAIN_IMPACT) / main_scale;
	vec2 side_p = SIDE_IMPACT + (UV - SIDE_IMPACT) / side_scale;
	float main_field = main_deposit(main_p) + (noise(main_p * vec2(45.0, 28.0)) - 0.5) * 0.021;
	float side_field = side_deposit(side_p) + (noise(side_p * vec2(52.0, 30.0) + 5.0) - 0.5) * 0.021;
	float field = min(main_field * main_scale, side_field * side_scale);

	// A few isolated flecks suggest the direction of the hit.
	float grit = deposit(main_p, vec2(0.183, 0.214), vec2(0.012, 0.018));
	grit = min(grit, deposit(main_p, vec2(0.256, 0.748), vec2(0.010, 0.014)));
	grit = min(grit, deposit(main_p, vec2(0.532, 0.150), vec2(0.012, 0.019)));
	float side_grit = deposit(side_p, vec2(0.846, 0.386), vec2(0.009, 0.017));
	side_grit = min(side_grit, deposit(side_p, vec2(0.841, 0.665), vec2(0.010, 0.020)));
	side_grit = min(side_grit, deposit(side_p, vec2(0.705, 0.787), vec2(0.009, 0.015)));
	field = min(field, min(grit * main_scale, side_grit * side_scale));

	float pixel = max(fwidth(field) * 0.80, 0.00035);
	float alpha = (1.0 - smoothstep(-pixel, pixel, field))
		* smoothstep(0.0, 0.17, coverage) * opacity;
	float powder = noise(UV * vec2(155.0, 115.0));
	float grain = mix(0.08, 0.38, smoothstep(0.0, 0.024, -field)) * powder;
	vec3 pigment = mix(vec3(0.013, 0.012, 0.011), vec3(0.047, 0.038, 0.030), grain);
	COLOR = vec4(pigment, alpha);
}
