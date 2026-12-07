shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

// Additive fresnel glow wrapped around a prop: a dim core lets the prop show through, the rim burns bright.
uniform vec4 color : source_color = vec4(1.0, 0.16, 0.07, 1.0);
uniform float strength : hint_range(0.0, 4.0) = 1.0;
uniform float core : hint_range(0.0, 1.0) = 0.06;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = color.rgb;
	ALPHA = clamp(strength * mix(core, 1.0, rim), 0.0, 1.0);
}
