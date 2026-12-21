shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// One tongue of a boost flame: a white-hot heart inside a ragged, licking edge.
// COLOR holds the linear outer tint and opacity. INSTANCE_CUSTOM holds heat,
// seed, how far the heart takes a pale tint of the drift tier, and the HDR gain.
// Premultiplied blending lets the body hide some of the road behind it, so the
// orange keeps its saturation on light asphalt and overlapping tongues no longer
// add up to white. The heart is HDR, so it still blooms.
varying vec4 flame_tint;
varying vec4 flame_data;

// How much of what lies behind it a tongue's body hides.
uniform float cover = 0.75;

// An integer hash gives neighbouring noise cells matching corners. The old sin()
// hash lost precision with the large seed offsets and showed as square blocks.
float hash(vec2 p) {
	uvec2 cell = uvec2(ivec2(p));
	uint value = cell.x * 1237011649u + cell.y * 1402946737u;
	value = (value ^ (value >> 16u)) * 2246822519u;
	value = (value ^ (value >> 13u)) * 3266489917u;
	return float(value ^ (value >> 16u)) * (1.0 / 4294967296.0);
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
	// A round window fades every lick out before the square edge of its quad.
	float window = 1.0 - smoothstep(0.7, 1.0, length(p));
	float body = (1.0 - smoothstep(0.3, 0.95, radius)) * window;
	float heart = (1.0 - smoothstep(0.0, 0.6, radius)) * flame_data.x;
	// #fff1b0 for a normal boost, a pale tint of the tongue's colour while it wears a drift tier.
	vec3 core = mix(vec3(1.0, 0.88, 0.434), mix(flame_tint.rgb, vec3(1.0), 0.4), flame_data.z);
	// Halfway from the tier colour to orange the heart flares white-hot #fff1d6, the
	// same flare boost_flames.gd works out from the tier.
	float flare = max(sin(PI * smoothstep(0.0, 1.0, 1.0 - flame_data.z)), 0.0);
	core = mix(core, vec3(1.0, 0.88, 0.672), flare);
	vec3 color = mix(flame_tint.rgb, core * 1.6, heart);
	float alpha = clamp(flame_tint.a, 0.0, 1.0) * body;
	ALBEDO = color * flame_data.w * alpha;
	ALPHA = cover * alpha;
}
