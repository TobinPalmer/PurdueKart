shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// A spark streak: a camera-facing ribbon from a white-hot head back to a tinted tail.
// Each instance sits at the streak midpoint with its basis z running head to tail and
// its basis y as wide as the streak. The instance colour stays at or below 1.0, so tier
// colours keep their hue through tonemapping; only the core runs hot enough to bloom.
// The tinted body hides most of the road under it rather than adding to it, so a rim
// keeps its colour on light asphalt; the core still adds its light on top.
uniform float core_gain = 1.6;
uniform float cover = 0.85;

varying vec4 spark_tint;
varying vec2 ribbon;
varying float streak_length;
varying float streak_radius;

void vertex() {
	spark_tint = COLOR;
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 axis = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	float width = length((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float span = length(axis);
	vec3 along = span > 0.00001 ? axis / span : vec3(0.0, -1.0, 0.0);
	// Widen across the view, so the ribbon faces this view's camera in split screen too.
	vec3 across = cross(along, center);
	float across_length = length(across);
	across = across_length > 0.000001 ? across / across_length : vec3(1.0, 0.0, 0.0);
	float radius = width * 0.5;
	// The plane's z runs -0.5 at the head to 0.5 at the tail; pad the head for a round cap.
	float back = (VERTEX.z + 0.5) * (span + radius) - radius;
	float side = VERTEX.y * width;
	VERTEX = center + along * (back - span * 0.5) + across * side;
	ribbon = vec2(side, back);
	streak_length = max(span, 0.0001);
	streak_radius = max(radius, 0.0001);
}

void fragment() {
	float along = clamp(ribbon.y / streak_length, 0.0, 1.0);
	float radius = streak_radius * mix(1.0, 0.4, along);
	float dist = ribbon.y < 0.0 ? length(ribbon) : abs(ribbon.x);
	float edge = dist / radius;
	float body = (1.0 - smoothstep(0.5, 1.0, edge)) * (1.0 - smoothstep(0.3, 1.0, along));
	float core = (1.0 - smoothstep(0.0, 0.25, edge)) * (1.0 - smoothstep(0.0, 0.30, along));
	float fade = clamp(spark_tint.a, 0.0, 1.0);
	ALBEDO = (spark_tint.rgb * body + vec3(1.0, 0.97, 0.92) * core * core_gain) * fade;
	ALPHA = cover * body * fade;
}
