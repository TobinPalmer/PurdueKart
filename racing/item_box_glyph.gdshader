shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The question mark inside each item box. The quad always faces the camera and keeps the node's scale.
uniform vec4 fill_top : source_color = vec4(1.0, 0.86, 0.24, 1.0);
uniform vec4 fill_bottom : source_color = vec4(1.0, 0.5, 0.03, 1.0);
uniform vec4 ink : source_color = vec4(0.3, 0.11, 0.02, 1.0);
uniform float outline = 0.045;
uniform float glow = 1.2;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size.x, INV_VIEW_MATRIX[1] * size.y,
		INV_VIEW_MATRIX[2] * size.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// Signed distance to a rounded question mark drawn in a unit square centred on the origin.
float mark(vec2 p) {
	// The hook sweeps 285 degrees, from left of centre over the top and down into the stem.
	vec2 hook = p - vec2(0.0, 0.135);
	float c = cos(0.6545);
	float s = sin(0.6545);
	hook = vec2(c * hook.x - s * hook.y, s * hook.x + c * hook.y);
	hook.x = abs(hook.x);
	vec2 aperture = vec2(0.6088, -0.7934);
	float arc = aperture.y * hook.x > aperture.x * hook.y ? length(hook - aperture * 0.165)
		: abs(length(hook) - 0.165);
	float stem = segment(p, vec2(0.0, -0.03), vec2(0.0, -0.115));
	float point = length(p - vec2(0.0, -0.35)) - 0.072;
	return min(min(arc, stem) - 0.07, point);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y);
	float d = mark(p);
	float aa = max(fwidth(d), 0.002);
	float body = 1.0 - smoothstep(-aa, aa, d);
	float shape = 1.0 - smoothstep(outline - aa, outline + aa, d);
	// Light from the upper left lifts one side of every stroke.
	float lift = clamp((mark(p + vec2(-0.02, 0.024)) - d) * 22.0, -1.0, 1.0);
	vec3 fill = mix(fill_bottom.rgb, fill_top.rgb, smoothstep(-0.42, 0.38, p.y)) * (1.0 + 0.28 * lift);
	ALBEDO = mix(ink.rgb, fill * glow, body);
	ALPHA = shape;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
