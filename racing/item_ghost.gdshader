shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;

// Translucent ghost props: vertex RGB is the body colour; the silhouette brightens and thickens.
uniform float opacity = 0.55;
uniform float edge_opacity = 0.4;
uniform vec4 edge_color : source_color = vec4(0.80, 0.88, 1.0, 1.0);
// The sheet glows this much of its own colour, so it reads from the chase camera against any backdrop.
uniform float body_glow = 0.4;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	EMISSION = COLOR.rgb * body_glow + edge_color.rgb * rim * 0.85;
	ALPHA = clamp(opacity + rim * edge_opacity, 0.0, 1.0);
}
