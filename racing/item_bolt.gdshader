shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// A lightning bolt: ribbons through a jagged path that turn to face each camera, a white-hot core inside a broad
// yellow glow. Every vertex sits on the path, with the path's direction there in NORMAL and its edge (0 or 1) in
// UV.y. UV.x runs along each ribbon. COLOR.r scales the width, COLOR.g the brightness, and COLOR.b how far the
// point may jump as the bolt crackles (0 where it must stay joined). `life` runs from 1 down to 0 as the strike
// fades, and the crackle steps with it, so a paused race holds the bolt still.
uniform vec4 glow : source_color = vec4(1.0, 0.882, 0.29, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform float width = 1.0;
uniform float energy = 1.0;
uniform float jitter = 0.12;
uniform float life : hint_range(0.0, 1.0) = 1.0;

varying float edge;
varying float shine;

float wobble(float along, float phase) {
	return fract(sin(along * 91.7 + phase * 37.3) * 43758.5453) * 2.0 - 1.0;
}

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = cross(along, centre);
	float reach = length(side);
	side = reach > 0.000001 ? side / reach : vec3(0.0, 1.0, 0.0);
	edge = UV.y * 2.0 - 1.0;
	float phase = floor((1.0 - life) * 10.0);
	centre += side * wobble(UV.x + COLOR.r * 0.37, phase) * jitter * COLOR.b;
	VERTEX = centre + side * edge * width * 0.5 * COLOR.r;
	NORMAL = vec3(0.0, 0.0, 1.0);
	shine = COLOR.g;
}

void fragment() {
	float across = abs(edge);
	// A white-hot core about a fifth of the ribbon wide, inside a solid yellow body about half as wide as the ribbon
	// that hides a bright sky behind it, inside a soft glow out to the ribbon's edges.
	float heart = 1.0 - smoothstep(0.12, 0.26, across);
	float body = 1.0 - smoothstep(0.26, 0.52, across);
	float halo = (1.0 - across) * (1.0 - across);
	// Full strength over the first third of the strike, then gone by its end.
	float strength = clamp(life * 1.5, 0.0, 1.0) * shine;
	float cover = clamp(max(body * 0.92, halo * 0.5) * strength, 0.0, 1.0);
	// The yellow stays under the tonemap's highlight roll-off, so filmic and AgX alike keep it saturated, while
	// the core goes well past white and blooms.
	ALBEDO = (glow.rgb * cover * 1.15 + core.rgb * heart * strength * 2.4) * energy;
	ALPHA = cover;
}
