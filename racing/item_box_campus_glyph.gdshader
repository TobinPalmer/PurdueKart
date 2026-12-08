shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The campus gear inside each item box: a gold cog turning slowly around a dark hub with a cream four-point
// spark. The quad always faces the camera and keeps the node's scale.
uniform vec4 fill_top : source_color = vec4(1.0, 0.9, 0.56, 1.0);
uniform vec4 fill_bottom : source_color = vec4(0.88, 0.55, 0.06, 1.0);
uniform vec4 spark_color : source_color = vec4(1.0, 0.96, 0.84, 1.0);
uniform vec4 ink : source_color = vec4(0.09, 0.07, 0.05, 1.0);
uniform float outline = 0.045;
uniform float glow = 1.2;
// Radians a second the cog turns, clockwise as seen.
uniform float spin_rate = 0.8;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size.x, INV_VIEW_MATRIX[1] * size.y,
		INV_VIEW_MATRIX[2] * size.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - radius;
}

// Signed distance to an eight-tooth cog drawn in a unit square centred on the origin.
float cog(vec2 p) {
	float sector = TAU / 8.0;
	float a = mod(atan(p.y, p.x) + sector * 0.5, sector) - sector * 0.5;
	vec2 q = vec2(cos(a), sin(a)) * length(p);
	float tooth = rounded_box(q - vec2(0.315, 0.0), vec2(0.08, 0.06), 0.022);
	return min(length(p) - 0.285, tooth);
}

// Signed distance to a slim rhombus with half-diagonals b (after Inigo Quilez).
float rhombus(vec2 p, vec2 b) {
	p = abs(p);
	float h = clamp((b.x * (b.x - 2.0 * p.x) - b.y * (b.y - 2.0 * p.y)) / dot(b, b), -1.0, 1.0);
	float d = length(p - 0.5 * b * vec2(1.0 - h, 1.0 + h));
	return d * sign(p.x * b.y + p.y * b.x - b.x * b.y);
}

// The spark in the hub: two crossed rhombi make a four-point star.
float spark(vec2 p) {
	return min(rhombus(p, vec2(0.105, 0.032)), rhombus(p, vec2(0.032, 0.105)));
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y);
	// The cog's frame turns counter-clockwise, so the cog itself turns clockwise on screen.
	float turn = TIME * spin_rate;
	vec2 cp = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float d = cog(cp);
	float aa = max(fwidth(d), 0.002);
	float body = 1.0 - smoothstep(-aa, aa, d);
	float shape = 1.0 - smoothstep(outline - aa, outline + aa, d);
	float hub = 1.0 - smoothstep(-aa, aa, length(p) - 0.15);
	float star = 1.0 - smoothstep(-aa, aa, spark(p));
	// Light from the upper left lifts one side of every tooth.
	float lift = clamp((cog(cp + mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)))
		* vec2(-0.02, 0.024)) - d) * 22.0, -1.0, 1.0);
	vec3 fill = mix(fill_bottom.rgb, fill_top.rgb, smoothstep(-0.42, 0.38, p.y)) * (1.0 + 0.28 * lift);
	vec3 color = mix(ink.rgb, fill * glow, body * (1.0 - hub));
	ALBEDO = mix(color, spark_color.rgb * glow, star);
	ALPHA = shape;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
