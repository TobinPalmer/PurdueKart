shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A white four-point glint that twinkles on a gold prop. Each particle faces the camera from just in front of
// the prop's surface: it is drawn `lift` prop-scaled metres nearer the camera than where it was emitted, so a
// glint born inside the prop still shows on the side facing the camera. It flashes open and shut in the first
// `open` of its life and stays dark for the rest, so the emitter sets the rate and this sets the length. A
// particle colour tints it, so an emitter's colour ramp can carry it from white to gold.
uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float energy = 2.2;
uniform float lift = 0.42;
uniform float open = 0.5;

varying float shine;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	at += normalize(-at) * lift * scale;
	MODELVIEW_MATRIX = mat4(vec4(scale, 0.0, 0.0, 0.0), vec4(0.0, scale, 0.0, 0.0), vec4(0.0, 0.0, scale, 0.0),
		vec4(at, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
	// Particles carry their age as a fraction of their life in INSTANCE_CUSTOM.y.
	shine = INSTANCE_CUSTOM.y < open ? sin(INSTANCE_CUSTOM.y / open * PI) : 0.0;
}

// A ray along u that tapers from its widest at the heart to a point at the quad's edge.
float ray(float u, float v) {
	float half_width = max(1.0 - u, 0.0) * 0.16;
	return clamp(1.0 - v / max(half_width, 0.0001), 0.0, 1.0);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0) / max(shine, 0.001);
	float rays = max(ray(p.x, p.y), ray(p.y, p.x));
	float heart = exp(-dot(p, p) * 14.0);
	ALBEDO = color.rgb * COLOR.rgb * energy;
	ALPHA = clamp((rays + heart) * step(0.001, shine), 0.0, 1.0);
}
