shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The blur of a fast-spinning return disc, drawn on a flat plane in the disc's spin plane. The arms smear
// into a blue band and the white tips into a rim. Swooshes sweep the same way as the spin, brightest at
// their leading edge. The plane must not spin with the disc, or the swooshes would strobe.
uniform vec4 band : source_color = vec4(0.17, 0.45, 0.95, 1.0);
uniform vec4 rim : source_color = vec4(0.98, 0.98, 0.97, 1.0);
uniform float opacity = 0.5;
// Normalised radii the arms sweep between, and where the white tips begin.
uniform float hub = 0.3;
uniform float tips = 0.78;
uniform float swooshes = 2.0;
uniform float sweep_rate = 3.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// UV runs along +X and +Z, and a positive turn about +Y lowers this angle.
	float a = atan(p.y, p.x);
	float disc = smoothstep(hub - 0.08, hub + 0.06, r) * (1.0 - smoothstep(0.9, 1.0, r));
	float sweep = fract(a / TAU * swooshes + TIME * sweep_rate);
	float swoosh = mix(0.4, 1.0, pow(1.0 - sweep, 2.5));
	ALBEDO = mix(band.rgb, rim.rgb, smoothstep(tips - 0.04, tips + 0.04, r));
	ALPHA = disc * swoosh * opacity;
}
