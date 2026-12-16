shader_type spatial;
render_mode cull_disabled;
uniform vec4 floor_tint : source_color;
uniform vec4 stripe : source_color;
uniform int theme;
varying vec2 plan;

void vertex() {
	plan = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	bool boards = theme == 0 || theme == 4;
	vec2 tiles = plan * (boards ? vec2(3.5, 0.42) : vec2(1.25));
	tiles.y += boards ? mod(floor(tiles.x), 3.0) / 3.0 : 0.0;
	vec2 seam = abs(fract(tiles + 0.5) - 0.5);
	vec2 aa = max(fwidth(tiles), vec2(0.001));
	vec2 grout = smoothstep(vec2(0.0), aa + 0.014, seam);
	float variation = fract(dot(floor(tiles), vec2(0.329, 0.751)));
	float edge = min(UV.x, 1.0 - UV.x);
	float paint = 1.0 - smoothstep(0.006, 0.009 + fwidth(edge), abs(edge - 0.063));
	vec3 base = floor_tint.rgb * (0.88 + variation * 0.16);
	base *= mix(0.72, 1.0, min(grout.x, grout.y));
	if (theme == 1 || theme == 2) {
		float lane = abs(fract(UV.x * 4.0 + 0.5) - 0.5);
		paint = max(paint, 0.54 * (1.0 - smoothstep(0.013, 0.018 + fwidth(lane), lane)));
	}
	base = mix(base, vec3(0.055, 0.082, 0.12), 1.0 - smoothstep(0.04, 0.045, edge));
	ALBEDO = mix(base, vec3(0.96, 0.94, 0.84), paint);
	EMISSION = ALBEDO * 0.22 + stripe.rgb * (1.0 - smoothstep(0.012, 0.021, edge));
	ROUGHNESS = theme == 1 ? 0.78 : 0.36;
}
