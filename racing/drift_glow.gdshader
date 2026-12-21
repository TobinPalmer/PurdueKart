shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Mini-turbo flare at a rear tyre: a hot core, a tinted halo and turning rays.
// The tint stays at or below 1.0 so the tier colour keeps its hue; only the white core
// runs hot enough to bloom, brighter while a new tier pulses (INSTANCE_CUSTOM.x).
// The halo and rays hide some of the road under them as well as adding their tint, so
// the tier colour holds on light asphalt.
uniform float cover = 0.55;
varying vec4 glow_tint;
varying float spin;
varying float pulse;

void vertex() {
	glow_tint = COLOR;
	pulse = INSTANCE_CUSTOM.x;
	spin = TIME * 7.0 + float(INSTANCE_ID) * 2.1;
	// Use this view's camera, so the same world-space flare works in split screen.
	mat4 view = MODELVIEW_MATRIX;
	view[0].xyz = vec3(length(view[0].xyz), 0.0, 0.0);
	view[1].xyz = vec3(0.0, length(view[1].xyz), 0.0);
	view[2].xyz = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = view;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float fade = 1.0 - smoothstep(0.55, 1.0, radius);
	float core = exp(-radius * radius * 30.0);
	float halo = exp(-radius * radius * 6.0) * 0.6;
	float rays = pow(max(0.0, cos(angle * 3.0 + spin)), 10.0) * (1.0 - smoothstep(0.0, 0.95, radius));
	rays += 0.7 * pow(max(0.0, cos(angle * 2.0 - spin * 1.3)), 16.0) * (1.0 - smoothstep(0.0, 0.8, radius));
	float shine = min(halo + rays * 0.8, 1.0);
	vec3 color = glow_tint.rgb * shine + vec3(1.0, 0.97, 0.9) * core * (2.2 + 1.8 * pulse);
	float strength = clamp(glow_tint.a, 0.0, 1.0) * fade;
	ALBEDO = color * strength;
	ALPHA = cover * shine * strength;
}
