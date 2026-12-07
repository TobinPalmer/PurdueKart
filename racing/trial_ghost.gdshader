shader_type spatial;
// The Time Trial ghost's visible pass: a lit, pale blue-white translucent shell with a
// soft fresnel rim. The ghost material's first pass has already laid down the depth of
// the ghost's nearest surfaces, so this pass draws only the front-most surface at each
// pixel, and the ghost's overlapping parts never stack into a bright blob.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.74, 0.88, 1.0);
// Opacity of a surface facing the camera, and the extra opacity at a grazing rim.
uniform float body_alpha : hint_range(0.0, 1.0) = 0.36;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.46;
// How tightly the rim hugs the silhouette, and how brightly it glows.
uniform float rim_power : hint_range(0.5, 8.0) = 2.4;
uniform vec3 rim_tint : source_color = vec3(0.86, 0.96, 1.0);
uniform float rim_glow : hint_range(0.0, 2.0) = 0.6;
// A little self light, so the ghost stays pale in shade.
uniform float lift : hint_range(0.0, 1.0) = 0.16;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	ALBEDO = tint;
	ROUGHNESS = 0.45;
	SPECULAR = 0.35;
	EMISSION = tint * lift + rim_tint * rim * rim_glow;
	// ALPHA starts at 1 - GeometryInstance3D.transparency, so the near-camera fade still
	// thins the ghost.
	ALPHA *= clamp(body_alpha + rim_alpha * rim, 0.0, 1.0);
}
