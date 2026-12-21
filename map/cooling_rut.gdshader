shader_type spatial;
render_mode cull_disabled, shadows_disabled;

void fragment() {
	float broken_edge = abs(UV.x - 0.5) + 0.065 * sin(UV.y * 16.0);
	float hollow = 1.0 - smoothstep(0.24, 0.47, broken_edge);
	float slick = smoothstep(0.17, 0.80, cos(UV.y * 7.6 + UV.x * 2.6) * 0.5 + 0.5);
	ALBEDO = mix(vec3(0.052, 0.060, 0.050), vec3(0.13, 0.19, 0.20), slick);
	ROUGHNESS = mix(0.55, 0.16, slick);
	METALLIC = slick * 0.30;
	ALPHA = hollow * (0.55 + 0.24 * slick);
}
