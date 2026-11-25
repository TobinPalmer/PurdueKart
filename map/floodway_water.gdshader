shader_type spatial;
render_mode cull_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float wide = sin(p.x * 0.18 + p.y * 0.34 - TIME * 0.73);
	float cross_wave = sin(p.x * 0.43 - p.y * 0.23 - TIME * 0.47);
	float ripples = sin(p.x * 1.62 + p.y * 0.63 + TIME * 0.95);
	float ripple_fade = 1.0 - smoothstep(60.0, 150.0, length(VERTEX));
	float pattern = wide * 0.15 + cross_wave * 0.10 + ripples * 0.022 * ripple_fade + 0.45;
	ALBEDO = mix(vec3(0.075, 0.18, 0.195), vec3(0.21, 0.405, 0.40), pattern);
	NORMAL_MAP = vec3(0.5 + wide * 0.055 + ripples * 0.028 * ripple_fade,
		0.5 + cross_wave * 0.055, 1.0);
	NORMAL_MAP_DEPTH = 0.65;
	ROUGHNESS = 0.26 + cross_wave * 0.055;
	METALLIC = 0.26;
}
