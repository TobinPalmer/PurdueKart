shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// A drift smoke puff that faces the camera. It thins out as it comes within 2.5 m of
// the camera, so a puff the chase camera drives through never fills its view.
varying vec4 puff_tint;

void vertex() {
	puff_tint = COLOR;
	// Use this view's camera, so the same world-space trail works in split screen.
	mat4 view = MODELVIEW_MATRIX;
	view[0].xyz = vec3(length(view[0].xyz), 0.0, 0.0);
	view[1].xyz = vec3(0.0, length(view[1].xyz), 0.0);
	view[2].xyz = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = view;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float left = 1.0 - smoothstep(0.1, 0.74, length(p + vec2(0.28, 0.05)));
	float right = 1.0 - smoothstep(0.12, 0.70, length(p - vec2(0.27, 0.08)));
	float top = 1.0 - smoothstep(0.08, 0.67, length(p + vec2(-0.05, 0.23)));
	float cloud = max(max(left, right), top);
	float near = smoothstep(0.8, 2.5, -VERTEX.z);
	ALBEDO = puff_tint.rgb * mix(0.64, 1.0, cloud);
	ALPHA = puff_tint.a * cloud * near;
}
