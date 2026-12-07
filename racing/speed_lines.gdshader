shader_type canvas_item;
render_mode unshaded;

// Thin white speed lines at the edges of one race view while a boost holds the lens
// open. Each line is a slim wedge racing outward, about the same pixel width at any
// view size, and nothing draws in the centre third of the view, where the kart and
// the road ahead sit.
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
// The lines fan out from just below the view centre, where the chase camera puts the kart.
uniform vec2 focus = vec2(0.5, 0.56);
// Width in pixels at a line's outer end in a 360-pixel-tall view. Taller views widen it to match.
uniform float thickness = 1.6;

const float LANES = 150.0;

// An integer hash keeps every lane's seed exact, however many lanes there are.
float hash(uint n) {
	n = (n ^ 61u) ^ (n >> 16u);
	n *= 9u;
	n = n ^ (n >> 4u);
	n *= 668265261u;
	n = n ^ (n >> 15u);
	return float(n) * (1.0 / 4294967296.0);
}

void fragment() {
	vec2 p = (UV - focus) * vec2(aspect, 1.0);
	float radius = max(length(p), 0.0001);
	float turn = (atan(p.y, p.x) / TAU + 0.5) * LANES;
	uint id = uint(mod(floor(turn), LANES));
	float seed = hash(id);
	float place = hash(id + 7919u);
	float pace = hash(id + 15887u);
	// Dashes race outward, fading in at the inner end and out at the outer end.
	float travel = fract(radius * mix(0.8, 1.4, place) - TIME * mix(1.6, 3.0, pace) + seed * 7.0);
	float dash = smoothstep(0.0, 0.18, travel) * (1.0 - smoothstep(0.24, 0.42, travel));
	// Measure across the line in pixels, so it stays thin near the edges of the view,
	// and narrow each dash toward its inner end.
	float height = 1.0 / SCREEN_PIXEL_SIZE.y;
	float lane_pixels = TAU * radius * height / LANES;
	float offset = abs(fract(turn) - mix(0.3, 0.7, place)) * lane_pixels;
	float half_width = 0.5 * thickness * max(height / 360.0, 1.0) * mix(0.75, 1.25, pace)
		* mix(0.45, 1.0, clamp(travel / 0.42, 0.0, 1.0));
	float line = 1.0 - smoothstep(half_width - 0.5, half_width + 0.5, offset);
	// Only the outer lanes draw, they strengthen toward the view edge, and the centre
	// third of the view stays clear.
	float edge = smoothstep(0.55 + 0.12 * seed, 0.95, radius);
	float side = smoothstep(1.0 / 6.0, 1.0 / 6.0 + 0.12, abs(UV.x - 0.5));
	float lit = step(0.5, seed);
	COLOR = vec4(1.0, 1.0, 1.0, amount * line * dash * edge * side * lit);
}
