shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz * 1.15;
	float wave = sin(p.x * 0.61 + p.y * 0.48 - TIME * 1.8);
	float shallow = sin(p.x * 1.85 - p.y * 0.7 + TIME * 0.6);
	float ripples = pow(0.5 + 0.5 * sin(p.y * 1.55 + 1.4 * wave + 0.48 * shallow - TIME * 1.25), 9.0);
	float near_wall = 1.0 - smoothstep(0.006, 0.034, min(UV.x, 1.0 - UV.x));
	float foam = near_wall * (0.12 + 0.50 * ripples);
	float grazing = pow(1.0 - abs(dot(normalize(VIEW), NORMAL)), 2.1);
	vec3 body = mix(vec3(0.035, 0.20, 0.24), vec3(0.13, 0.46, 0.50), 0.26 + 0.16 * wave + 0.30 * ripples);
	ALBEDO = mix(body, vec3(0.41, 0.75, 0.71), foam * 0.55 + grazing * ripples * 0.10);
	ALPHA = (0.31 + 0.12 * grazing + 0.07 * ripples + 0.15 * foam) * (FRONT_FACING ? 1.0 : 0.68);
}
