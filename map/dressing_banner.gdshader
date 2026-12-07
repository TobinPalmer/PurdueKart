shader_type spatial;
render_mode cull_disabled;
// Batched lamp-post banners and flags. The instance color is the field and its
// alpha scales the flutter, so flat banners can hang close to a wall.
// INSTANCE_CUSTOM carries the linear trim color in rgb and the wave phase in a.

varying flat vec3 trim;

void vertex() {
	trim = INSTANCE_CUSTOM.rgb;
	float phase = INSTANCE_CUSTOM.a;
	float falloff = pow(UV.y, 1.65) * COLOR.a;
	float ripple = sin(UV.x * 6.0 - TIME * 2.4 + UV.y * 7.0 + phase);
	VERTEX.z += ripple * falloff * 0.13;
	VERTEX.x += sin(TIME * 1.6 + phase) * falloff * 0.07;
}

void fragment() {
	vec2 p = UV;
	float x = p.x;
	if (!FRONT_FACING) {
		x = 1.0 - x;
	}
	if (p.y > 0.87 + abs(x - 0.5) * 0.20) {
		discard;
	}
	float hem = step(0.042, x) * step(x, 0.958) * step(0.042, p.y);
	float diagonal = x + p.y * 0.74;
	float slashes = step(0.98, diagonal) * step(diagonal, 1.06) + step(1.12, diagonal) * step(diagonal, 1.16);
	vec2 symbol = vec2(x + p.y * 0.15, p.y);
	float stem = step(0.35, symbol.x) * step(symbol.x, 0.45) * step(0.23, symbol.y) * step(symbol.y, 0.63);
	float cap = step(0.35, symbol.x) * step(symbol.x, 0.77) * step(0.23, symbol.y) * step(symbol.y, 0.48);
	float cutout = step(0.45, symbol.x) * step(symbol.x, 0.65) * step(0.30, symbol.y) * step(symbol.y, 0.40);
	float badge = max(stem, cap) - cutout;
	float weave = 0.95 + 0.05 * sin(p.x * 120.0) * sin(p.y * 170.0);
	ALBEDO = mix(COLOR.rgb, trim, max(1.0 - hem, max(slashes * 0.56, badge))) * weave;
	ROUGHNESS = 0.94;
}
