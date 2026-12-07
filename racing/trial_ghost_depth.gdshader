shader_type spatial;
// The Time Trial ghost's first pass. It draws no colour, only the depth of the ghost's
// nearest surfaces, just after the opaque scene. The translucent shell in the next pass
// then shows only its front-most surface instead of stacking overlapping parts.
render_mode unshaded, blend_mix, depth_draw_always, cull_back;

void fragment() {
	// ALPHA starts at 1 - GeometryInstance3D.transparency. While the near-camera fade
	// thins the ghost, this pass stands aside, so effects behind the ghost stay visible.
	if (ALPHA < 0.999) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
