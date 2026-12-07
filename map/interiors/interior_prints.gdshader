shader_type spatial;
render_mode cull_disabled;
// Batched banners, pennants, posters and boards for the campus interiors. The
// instance color is the field. INSTANCE_CUSTOM.rgb carries the linear trim and
// .a the shape * 8 plus a phase below 8. Shapes: 0 banner, 1 pennant,
// 2 swallowtail, 3 wall panel, 4 poster, 5 board, 6 lit board, 7 artwork,
// 8 lane board, 9 race screen. The first three sway; the rest hang still.

uniform float glow_energy = 1.0;

varying flat vec3 trim;
varying flat float shape;
varying flat float phase;
// Print width over height, from the instance scale.
varying flat float aspect;

float box(vec2 p, vec2 low, vec2 high) {
	return step(low.x, p.x) * step(p.x, high.x) * step(low.y, p.y) * step(p.y, high.y);
}

float cell(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	trim = INSTANCE_CUSTOM.rgb;
	shape = floor(INSTANCE_CUSTOM.a / 8.0 + 0.001);
	phase = INSTANCE_CUSTOM.a - shape * 8.0;
	aspect = length(MODEL_MATRIX[0].xyz) / max(length(MODEL_MATRIX[1].xyz), 0.0001);
	if (shape < 2.5) {
		float falloff = pow(UV.y, 1.5);
		VERTEX.z += sin(UV.x * 5.0 - TIME * 2.1 + UV.y * 6.0 + phase) * falloff * 0.07;
		VERTEX.x += sin(TIME * 1.3 + phase) * falloff * 0.035;
	}
}

void fragment() {
	vec2 p = UV;
	if (!FRONT_FACING) {
		p.x = 1.0 - p.x;
	}
	vec3 field = COLOR.rgb;
	vec3 ink = field;
	float glow = 0.0;
	float roughness = 0.9;
	int kind = int(shape + 0.5);
	float hem = 1.0 - box(p, vec2(0.05, 0.035), vec2(0.95, 0.965));
	if (kind == 1) {
		if (abs(p.x - 0.5) > (1.0 - p.y) * 0.5) {
			discard;
		}
		ink = mix(field, trim, step(p.y, 0.14));
	} else if (kind == 0 || kind == 2 || kind == 3) {
		if (kind == 2 && p.y > 1.0 - 0.16 * (1.0 - 2.0 * abs(p.x - 0.5))) {
			discard;
		}
		// Banded field with a checkered racing band and an original wheel emblem.
		float band = box(p, vec2(0.0, 0.10), vec2(1.0, 0.17)) + box(p, vec2(0.0, 0.76), vec2(1.0, 0.80));
		vec2 check = floor(vec2(p.x * 8.0, (p.y - 0.10) * 28.0));
		float checker = box(p, vec2(0.0, 0.10), vec2(1.0, 0.17)) * mod(check.x + check.y, 2.0);
		vec2 c = (p - vec2(0.5, 0.45)) * vec2(1.0, clamp(1.0 / aspect, 1.0, 4.0));
		float r = length(c);
		float wheel = step(0.26, r) * step(r, 0.33) + step(r, 0.08);
		float spokes = step(r, 0.27) * step(abs(sin(atan(c.y, c.x) * 3.0)), 0.18);
		ink = mix(field, trim, clamp(hem + band - checker + wheel + spokes, 0.0, 1.0));
		ink = mix(ink, field * 0.25, checker);
	} else if (kind == 4) {
		// Event poster: title strip, a bold graphic and rows of small type.
		float title = box(p, vec2(0.08, 0.06), vec2(0.92, 0.2));
		vec2 c = p - vec2(0.5 + 0.12 * sin(phase * 3.0), 0.45);
		float disc = step(length(c * vec2(1.0, 1.35)), 0.2 + 0.05 * fract(phase));
		float stripe = box(p, vec2(0.0, 0.58), vec2(1.0, 0.62)) * step(0.5, fract(phase * 1.7));
		float rows = box(p, vec2(0.12, 0.7), vec2(0.88, 0.92)) * step(0.55, fract(p.y * 18.0))
			* step(0.25, cell(floor(vec2(p.x * 9.0, p.y * 18.0)) + phase));
		ink = mix(field, trim, clamp(title + disc + stripe + hem, 0.0, 1.0));
		ink = mix(ink, vec3(0.92, 0.9, 0.85), rows * 0.85);
		roughness = 0.55;
	} else if (kind == 5 || kind == 6) {
		// Menu and notice boards: a header band over rows of light text.
		float header = box(p, vec2(0.0, 0.0), vec2(1.0, 0.2));
		float rows = box(p, vec2(0.08, 0.28), vec2(0.92, 0.94)) * step(0.5, fract(p.y * 11.0))
			* step(0.3, cell(floor(vec2(p.x * 7.0, p.y * 11.0)) + phase));
		float price = box(p, vec2(0.76, 0.28), vec2(0.9, 0.94)) * step(0.5, fract(p.y * 11.0));
		ink = mix(field, trim, max(header, hem));
		ink = mix(ink, vec3(0.95, 0.92, 0.84), max(rows, price) * 0.9);
		if (kind == 6) {
			glow = 0.85;
		}
		roughness = 0.5;
	} else if (kind == 8) {
		// Lane board: chevrons running with travel between checkered ends,
		// measured in board heights so every length keeps square checks.
		float u = p.x * aspect;
		float run = phase < 4.0 ? u : aspect - u;
		float chevron = step(0.5, fract((run + abs(p.y - 0.5)) * 0.8));
		float end = min(u, aspect - u);
		float ends = 1.0 - step(0.5, end);
		float checker = mod(floor(end * 4.0) + floor(p.y * 4.0), 2.0);
		float band = 1.0 - box(p, vec2(0.0, 0.1), vec2(1.0, 0.9));
		ink = mix(field, trim, max(chevron, band));
		ink = mix(ink, mix(vec3(0.07), vec3(0.94, 0.91, 0.85), checker), ends);
		roughness = 0.5;
	} else if (kind == 9) {
		// Race broadcast: sky over a stand, grass and a winding track with karts
		// looping on TIME, a scrolling ticker in the field color and a trim badge.
		float horizon = 0.4 + 0.025 * sin(p.x * 9.0 + phase);
		ink = mix(vec3(0.42, 0.66, 0.92), vec3(0.82, 0.9, 0.98), clamp(p.y / horizon, 0.0, 1.0));
		float stand = box(p, vec2(0.0, horizon - 0.11), vec2(1.0, horizon)) * step(0.22, fract(p.x * 5.0 + phase));
		vec3 seats = mix(trim, vec3(0.92, 0.9, 0.86), step(0.55, cell(floor(vec2(p.x * 60.0, p.y * 40.0)))));
		ink = mix(ink, seats, stand);
		float ground = step(horizon, p.y);
		ink = mix(ink, vec3(0.27, 0.56, 0.24) * (0.9 + 0.1 * step(0.5, fract(p.x * 7.0))), ground);
		float lane_y = 0.66 + 0.09 * sin(p.x * 6.2832 + 0.6);
		float d = abs(p.y - lane_y);
		ink = mix(ink, vec3(0.36, 0.37, 0.4), step(d, 0.065) * ground);
		ink = mix(ink, vec3(0.96), step(0.065, d) * step(d, 0.082) * ground);
		for (int i = 0; i < 4; i++) {
			float kx = fract(TIME * 0.07 + phase * 0.13 + float(i) * 0.19);
			float ky = 0.66 + 0.09 * sin(kx * 6.2832 + 0.6) + (float(i % 2) - 0.5) * 0.05;
			vec2 k = (p - vec2(kx, ky)) * vec2(aspect, 1.0);
			vec3 paint = i == 0 ? vec3(0.95, 0.74, 0.22) : (i == 1 ? vec3(0.9, 0.2, 0.16)
				: (i == 2 ? vec3(0.2, 0.42, 0.92) : vec3(0.22, 0.78, 0.32)));
			ink = mix(ink, paint, box(k, vec2(-0.075, -0.032), vec2(0.075, 0.032)));
			ink = mix(ink, vec3(0.08), box(k, vec2(-0.02, -0.07), vec2(0.03, -0.032)));
		}
		float ticker = step(0.87, p.y);
		float words = box(p, vec2(0.0, 0.9), vec2(1.0, 0.96))
			* step(0.35, cell(vec2(floor((p.x + TIME * 0.05) * 30.0), phase)));
		ink = mix(ink, field, ticker);
		ink = mix(ink, vec3(0.97, 0.95, 0.9), words * 0.9);
		ink = mix(ink, trim, box(p, vec2(0.03, 0.05), vec2(0.2, 0.15)));
		ink = mix(ink, vec3(0.06), box(p, vec2(0.05, 0.08), vec2(0.18, 0.12)) * step(0.5, fract(p.x * 30.0)));
		glow = 0.9;
		roughness = 0.3;
	} else {
		// Original abstract artwork in the field and trim colors.
		vec2 q = floor(p * vec2(3.0 + floor(phase), 4.0));
		float pick = cell(q + phase);
		vec3 tone = mix(field, trim, step(0.5, pick));
		tone = mix(tone, vec3(0.93, 0.89, 0.8), step(0.86, pick));
		float sweep = step(abs(p.y - 0.5 - 0.25 * sin(p.x * 6.0 + phase)), 0.05);
		ink = mix(tone, trim * 0.4, sweep);
		ink = mix(ink, vec3(0.16, 0.13, 0.1), hem);
		roughness = 0.7;
	}
	float weave = 0.96 + 0.04 * sin(p.x * 140.0) * sin(p.y * 170.0);
	ALBEDO = ink * weave;
	ROUGHNESS = roughness;
	EMISSION = ink * glow * glow_energy;
}
