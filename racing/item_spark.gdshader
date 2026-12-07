shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Camera-facing additive flare for fuse sparks and fireball halos. The quad keeps the node's scale.
uniform vec4 color : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.82, 1.0);
uniform float energy = 1.6;
// Star points; zero draws a round glow.
uniform float rays = 4.0;
uniform float flicker_rate = 12.0;

varying float seed;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size.x, INV_VIEW_MATRIX[1] * size.y,
		INV_VIEW_MATRIX[2] * size.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	seed = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.731, 0.457, 0.919)));
}

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float beat = floor(TIME * flicker_rate);
	float jitter = hash(beat);
	float spin = hash(beat + 17.0) * TAU;
	float points = rays > 0.5 ? pow(abs(cos((atan(p.y, p.x) + spin) * rays * 0.5)), 10.0) : 1.0;
	float reach = rays > 0.5 ? 0.32 + points * (0.55 + 0.13 * jitter) : 0.78 + 0.18 * jitter;
	float shape = 1.0 - smoothstep(reach * 0.35, reach, r);
	float heart = 1.0 - smoothstep(0.0, 0.42, r);
	float strength = clamp(shape * (0.72 + 0.28 * jitter) + heart * 0.5, 0.0, 1.0);
	ALBEDO = mix(color.rgb, core.rgb, heart) * energy;
	ALPHA = strength;
}
