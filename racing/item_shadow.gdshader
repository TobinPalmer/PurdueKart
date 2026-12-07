shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_back, shadows_disabled;

// Soft round contact shadow laid on the road under item boxes and thrown items.
uniform float strength : hint_range(0.0, 1.0) = 0.36;

void fragment() {
	float blob = 1.0 - smoothstep(0.2, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = vec3(0.02, 0.025, 0.04);
	ALPHA = blob * blob * strength;
}
