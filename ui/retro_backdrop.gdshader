shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 p = floor(UV * vec2(320.0, 180.0));
	vec2 uv = p / vec2(320.0, 180.0);
	float light = 1.0 - smoothstep(0.06, 0.92, length((uv - vec2(0.80, 0.35)) * vec2(1.0, 1.2)));
	vec3 night = mix(vec3(0.032, 0.049, 0.10), vec3(0.14, 0.24, 0.40), floor(light * 11.0) / 11.0);
	float grid = max(step(mod(p.x, 16.0), 0.1), step(mod(p.y, 16.0), 0.1));
	float check = mod(floor(p.x / 16.0) + floor(p.y / 16.0), 2.0);
	float scan = step(mod(p.y, 2.0), 0.1);
	float dots = step(mod(p.x, 4.0), 0.1) * step(mod(p.y, 4.0), 0.1);
	night += vec3(0.08, 0.18, 0.23) * (check * 0.09 + grid * 0.11 * light + dots * 0.13);
	COLOR = vec4(night * (1.0 - scan * 0.08), 0.98);
}
