shader_type spatial;
render_mode cull_disabled;

uniform vec4 cloth : source_color;
uniform vec4 trim : source_color;
uniform float phase;

void vertex() {
	// The left edge stays attached to the pole.
	VERTEX.z += UV.x * (0.12 * sin(TIME * 4.4 + UV.x * 7.4 + phase)
		+ 0.05 * cos(TIME * 6.8 - UV.y * 5.0 + phase));
}

void fragment() {
	float edges = min(UV.y, 1.0 - UV.y);
	float rail = 1.0 - smoothstep(0.045, 0.08, edges);
	float stripe = 1.0 - smoothstep(0.08, 0.12, abs(UV.x + UV.y * 0.25 - 0.47));
	ALBEDO = mix(cloth.rgb, trim.rgb, max(rail, stripe));
	ROUGHNESS = 0.92;
}
