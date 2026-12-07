shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// One tongue of a boost flame: a white-hot heart inside a ragged, licking edge.
// COLOR holds the linear outer tint and opacity. INSTANCE_CUSTOM holds heat,
// seed, how far the heart cools toward blue-white, and the HDR gain.
varying vec4 flame_tint;
varying vec4 flame_data;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	flame_tint = COLOR;
	flame_data = INSTANCE_CUSTOM;
	// Use this view's camera, so the same flames work in split screen.
	mat4 view = MODELVIEW_MATRIX;
	view[0].xyz = vec3(length(view[0].xyz), 0.0, 0.0);
	view[1].xyz = vec3(0.0, length(view[1].xyz), 0.0);
	view[2].xyz = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = view;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float seed = flame_data.y * 53.0;
	float lick = noise(p * 2.4 + vec2(seed, seed * 0.7 - TIME * 13.0)) - 0.5;
	lick += 0.5 * (noise(p * 5.1 + vec2(seed * 1.3 + TIME * 7.0, seed)) - 0.5);
	float radius = length(p) + lick * 0.5;
	float body = 1.0 - smoothstep(0.3, 0.95, radius);
	float heart = (1.0 - smoothstep(0.0, 0.6, radius)) * flame_data.x;
	// #fff1b0 for a normal boost, blue-white #d8ecff while the flame wears the drift tier.
	vec3 core = mix(vec3(1.0, 0.88, 0.434), vec3(0.687, 0.838, 1.0), flame_data.z);
	vec3 color = mix(flame_tint.rgb, core * 1.6, heart);
	ALBEDO = color * body * flame_data.w;
	ALPHA = clamp(flame_tint.a, 0.0, 1.0);
}
