shader_type spatial;
render_mode unshaded, shadows_disabled;

void fragment() {
	float angle = max(0.0, dot(NORMAL, VIEW));
	float rim = pow(1.0 - angle, 1.6);
	ALBEDO = mix(vec3(0.30, 0.76, 0.79), vec3(0.83, 0.97, 0.95), rim);
	ALPHA = 0.12 + rim * 0.60;
}
