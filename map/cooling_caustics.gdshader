shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz * 1.31;
	float a = sin(p.x + sin(p.y * 1.43 + TIME * 0.82) * 1.34 + TIME * 0.8);
	float b = sin(p.y * 0.84 + sin(p.x * 1.89 - TIME * 0.51) * 1.14 - TIME * 0.61);
	float web = pow(max(0.0, 1.0 - abs(a + b)), 4.0);
	ALBEDO = vec3(0.30, 0.61, 0.62);
	ALPHA = web * 0.11;
}
