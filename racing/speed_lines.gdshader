shader_type canvas_item;
render_mode unshaded;

// White speed lines racing out to the edges of one race view during a boost.
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
// The streaks fan out from just below the view centre, where the chase camera puts the kart.
uniform vec2 focus = vec2(0.5, 0.56);

float hash(float n) {
	return fract(sin(n * 12.9898 + 4.1414) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - focus) * vec2(aspect, 1.0);
	float radius = length(p);
	float turn = atan(p.y, p.x) / 6.2831853 + 0.5;
	float lanes = 96.0;
	float lane = floor(turn * lanes);
	float seed = hash(lane);
	float across = abs(fract(turn * lanes) - 0.5) * 2.0;
	float line = 1.0 - smoothstep(0.08, 0.3 + 0.2 * seed, across);
	float travel = fract(radius * (0.7 + 0.5 * seed) - TIME * (1.8 + 1.6 * seed) + seed * 7.0);
	float dash = smoothstep(0.0, 0.1, travel) * (1.0 - smoothstep(0.32, 0.6, travel));
	float edge = smoothstep(0.48 + 0.12 * seed, 0.95, radius);
	float lit = step(0.45, seed);
	COLOR = vec4(1.0, 1.0, 1.0, amount * line * dash * edge * lit);
}
