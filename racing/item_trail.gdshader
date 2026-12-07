shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// A ribbon through a thrown item's recent path that turns to face each camera. Every vertex sits on the
// path, with the path's direction there in NORMAL and its edge (0 or 1) in UV.y. UV.x runs from 0 at the
// item to 1 at the end of the trail, which narrows and fades away. The ribbon tints what lies behind it, so
// it reads against a bright sky as well as the road, and its core glows on top.
uniform vec4 color : source_color = vec4(0.36, 0.62, 1.0, 1.0);
uniform vec4 core : source_color = vec4(0.92, 0.97, 1.0, 1.0);
uniform float width = 0.8;
uniform float energy = 1.0;
uniform float opacity = 0.8;
uniform float glow = 0.6;
// Wind streaks draw two lines along the edges over a faint fill.
uniform bool streaks = false;

varying float edge;

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = cross(along, centre);
	float reach = length(side);
	side = reach > 0.000001 ? side / reach : vec3(0.0, 1.0, 0.0);
	edge = UV.y * 2.0 - 1.0;
	VERTEX = centre + side * edge * width * 0.5 * mix(1.0, 0.3, UV.x);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float across = abs(edge);
	float fade = 1.0 - UV.x;
	float band;
	float heart;
	if (streaks) {
		float line = smoothstep(0.56, 0.74, across) * (1.0 - smoothstep(0.84, 0.98, across));
		band = 0.18 * (1.0 - across) + line;
		heart = line;
	} else {
		band = 1.0 - smoothstep(0.3, 1.0, across);
		heart = 1.0 - smoothstep(0.0, 0.42, across);
	}
	float tail = fade * fade;
	float cover = clamp(band * tail * opacity, 0.0, 1.0);
	ALBEDO = (color.rgb * cover + core.rgb * heart * tail * opacity * glow) * energy;
	ALPHA = cover;
}
