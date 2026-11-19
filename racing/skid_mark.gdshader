shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

void fragment() {
	float edge = smoothstep(0.0, 0.23, UV.x) * smoothstep(0.0, 0.23, 1.0 - UV.x);
	float ends = smoothstep(0.0, 0.26, UV.y) * smoothstep(0.0, 0.26, 1.0 - UV.y);
	float grain = 0.68 + 0.32 * step(0.31, fract(sin(dot(floor(UV * vec2(11.0, 13.0)), vec2(12.9898, 78.233))) * 43758.5453));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * edge * ends * grain;
}
