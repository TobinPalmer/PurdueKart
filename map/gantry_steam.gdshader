shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never, cull_disabled;

instance uniform float phase = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float billows = sin(p.x * 11.0 + phase * 12.0) * cos(p.y * 13.0 - phase * 7.0);
	float edge = 1.0 - smoothstep(0.14, 0.97, length(p) + 0.15 * billows);
	float life = smoothstep(0.0, 0.13, phase) * (1.0 - smoothstep(0.40, 1.0, phase));
	ALBEDO = mix(vec3(0.38, 0.48, 0.48), vec3(0.87, 0.81, 0.73), edge);
	ALPHA = edge * edge * life * 0.88;
}
