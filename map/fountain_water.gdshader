shader_type spatial;
render_mode cull_disabled;

uniform bool jet = false;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (jet) {
		float bead = smoothstep(0.18, 0.92, sin(UV.y * 117.0 - TIME * 20.0 + sin(UV.x * 18.85)));
		ALBEDO = mix(vec3(0.22, 0.49, 0.54), vec3(0.66, 0.86, 0.95), bead);
		EMISSION = ALBEDO * 0.13;
		ROUGHNESS = 0.18;
	} else {
		vec2 p = world_position.xz;
		float wave = sin(p.x * 5.0 + p.y * 3.0 + TIME * 2.8) * sin(p.y * 7.0 - TIME * 3.9);
		float shimmer = smoothstep(0.18, 0.88, wave);
		ALBEDO = mix(vec3(0.055, 0.22, 0.27), vec3(0.18, 0.42, 0.46), shimmer);
		ROUGHNESS = 0.17;
		NORMAL = normalize(NORMAL + vec3(wave, wave * 0.43, 0.0) * 0.13);
	}
	SPECULAR = 0.7;
}
