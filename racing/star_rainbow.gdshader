shader_type spatial;
render_mode cull_disabled;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float phase = dot(world_position, vec3(0.025, 0.85, 0.018)) - TIME * 1.25;
	vec3 hue = clamp(abs(fract(phase + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	ALBEDO = mix(vec3(0.16), hue, 0.9);
	EMISSION = ALBEDO * 0.28;
	ROUGHNESS = 0.32;
}
