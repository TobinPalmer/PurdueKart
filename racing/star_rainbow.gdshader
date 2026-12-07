shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

// The Safety Flag's rainbow sheen. It is laid over the kart and driver as a material_overlay, so their own
// livery still reads underneath. Bands of hue climb the model `cycles` times a second. `strength` is the sheen
// added everywhere and `emission` the extra that builds toward the silhouette, so the outline crosses the glow
// threshold and the kart shines without turning into one flat colour.
uniform float strength = 0.5;
uniform float emission = 0.6;
uniform float cycles = 4.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float phase = dot(world_position, vec3(0.06, 0.85, 0.04)) - TIME * cycles;
	vec3 hue = clamp(abs(fract(phase + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = hue * (strength + emission * rim * rim);
}
