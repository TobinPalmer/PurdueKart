shader_type spatial;
render_mode cull_disabled;
// Batched grandstand pennants. The instance color is the cloth, and
// INSTANCE_CUSTOM carries the trim (rgb) and the flutter phase (a), so every
// pennant on a stand shares one draw. The motion matches pennant.gdshader.

varying vec3 trim;

void vertex() {
	// The left edge stays attached to the pole.
	float phase = INSTANCE_CUSTOM.a;
	VERTEX.z += UV.x * (0.12 * sin(TIME * 4.4 + UV.x * 7.4 + phase)
		+ 0.05 * cos(TIME * 6.8 - UV.y * 5.0 + phase));
	trim = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float edges = min(UV.y, 1.0 - UV.y);
	float rail = 1.0 - smoothstep(0.045, 0.08, edges);
	float stripe = 1.0 - smoothstep(0.08, 0.12, abs(UV.x + UV.y * 0.25 - 0.47));
	ALBEDO = mix(COLOR.rgb, trim, max(rail, stripe));
	ROUGHNESS = 0.92;
}
