shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// The rocket's exhaust flame, added to whatever lies behind it. As a tongue, the quad turns about the node's
// -Z axis to face the camera and runs from the nozzle (UV.y 0) to the tip (UV.y 1): white-hot at the nozzle,
// then gold, then orange, licking out to nothing. The node's x scale is the tongue's half width and its z scale
// its length. As a glow, the quad faces the camera with the node's x scale as its radius, so the flame still
// reads end-on from the chase camera. Both turn to each view's camera, so they work in split screen.
uniform bool glow = false;
uniform vec4 heart : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.824, 0.478, 1.0);
uniform vec4 flame : source_color = vec4(1.0, 0.478, 0.102, 1.0);
uniform float energy = 1.6;
// Offsets the licks of one flame from its neighbours'.
uniform float seed = 0.0;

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

// White to gold to orange as the flame cools from 0 to 1.
vec3 cooling(float t) {
	vec3 colour = mix(heart.rgb, gold.rgb, smoothstep(0.0, 0.32, t));
	return mix(colour, flame.rgb, smoothstep(0.32, 0.7, t));
}

void vertex() {
	vec3 origin = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float across = UV.x * 2.0 - 1.0;
	float half_width = length(MODELVIEW_MATRIX[0].xyz);
	if (glow) {
		VERTEX = origin + vec3(across, 1.0 - UV.y * 2.0, 0.0) * half_width;
	} else {
		vec3 axis = (MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz;
		vec3 centre = origin + axis * UV.y;
		vec3 side = cross(axis, centre);
		// Seen straight down the axis the tongue has no width; the glow covers that view.
		side = length(side) > 0.00001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
		VERTEX = centre + side * across * half_width;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (glow) {
		float r = length(p);
		float shine = 1.0 - smoothstep(0.0, 1.0, r);
		shine *= shine;
		ALBEDO = cooling(1.0 - shine) * energy;
		ALPHA = clamp(shine * 1.3, 0.0, 1.0);
	} else {
		float along = UV.y;
		float across = abs(p.x);
		float lick = noise(vec2(p.x * 2.5 + seed, along * 5.0 - TIME * 14.0)) - 0.5;
		lick += 0.5 * (noise(vec2(p.x * 6.0 - seed * 1.7, along * 11.0 - TIME * 23.0)) - 0.5);
		// The tongue narrows from the nozzle's full width to a point, its edge licking as it goes.
		float width = (1.0 - along * 0.82) * (1.0 + lick * 0.45);
		float body = 1.0 - smoothstep(width * 0.3, width, across);
		float cool = clamp(along * 1.05 + across * 0.3 + lick * 0.18, 0.0, 1.0);
		float fade = 1.0 - smoothstep(0.6, 1.0, cool);
		ALBEDO = cooling(cool) * energy;
		ALPHA = clamp(body * fade, 0.0, 1.0);
	}
}
