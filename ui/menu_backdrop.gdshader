shader_type canvas_item;
render_mode unshaded;

// Front-end backdrop: a diagonal gradient with a slowly drifting lattice of faint original
// emblems (a five-spoke wheel and a "PC" monogram) and a large checkered band that fades up
// from the bottom edge. purple crossfades from the blue palette to the course-select palette.

uniform vec4 blue_light : source_color = vec4(0.102, 0.549, 1.0, 1.0);
uniform vec4 blue_deep : source_color = vec4(0.0, 0.349, 0.839, 1.0);
uniform vec4 purple_light : source_color = vec4(0.690, 0.235, 1.0, 1.0);
uniform vec4 purple_deep : source_color = vec4(0.478, 0.122, 0.839, 1.0);
uniform float purple : hint_range(0.0, 1.0) = 0.0;
// Size of the backdrop in canvas units and canvas units per menu pixel.
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform float unit = 1.0;
uniform float emblem_alpha = 0.075;
uniform float cell = 156.0;
uniform float drift_speed = 9.0;
uniform float band_height = 132.0;
uniform float band_square = 40.0;

float sd_box(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float sd_ring(vec2 p, float radius, float half_width) {
	return abs(length(p) - radius) - half_width;
}

// A tyre with five spokes and a hub, in cell units around the origin.
float wheel(vec2 p) {
	float r = length(p);
	float d = sd_ring(p, 0.29, 0.055);
	d = min(d, r - 0.07);
	float sector = TAU / 5.0;
	float a = atan(p.y, p.x) + 0.3;
	float local_angle = mod(a + sector * 0.5, sector) - sector * 0.5;
	vec2 q = vec2(cos(local_angle), sin(local_angle)) * r;
	d = min(d, sd_box(q - vec2(0.165, 0.0), vec2(0.115, 0.022)));
	return d;
}

// The "PC" monogram, in cell units around the origin. y grows downward.
float monogram(vec2 p) {
	vec2 a = p - vec2(-0.215, 0.0);
	float stem = sd_box(a - vec2(-0.075, 0.0), vec2(0.04, 0.21));
	vec2 b = a - vec2(-0.035, -0.075);
	float bowl = max(sd_ring(b, 0.095, 0.04), -b.x);
	vec2 c = p - vec2(0.115, 0.0);
	float ring = sd_ring(c, 0.17, 0.045);
	ring = max(ring, -sd_box(c - vec2(0.2, 0.0), vec2(0.14, 0.085)));
	return min(min(stem, bowl), ring);
}

void fragment() {
	vec2 uv = UV;
	vec2 px = uv * rect_size / max(unit, 0.01);
	float diagonal = clamp((uv.x * rect_size.x + uv.y * rect_size.y) / (rect_size.x + rect_size.y), 0.0, 1.0);
	vec3 light = mix(blue_light.rgb, purple_light.rgb, purple);
	vec3 deep = mix(blue_deep.rgb, purple_deep.rgb, purple);
	vec3 color = mix(light, deep, smoothstep(0.0, 1.0, diagonal));
	float aspect = rect_size.x / max(rect_size.y, 1.0);
	float glow = 1.0 - smoothstep(0.0, 0.95, length((uv - vec2(0.2, 0.08)) * vec2(aspect, 1.0)) / max(aspect, 1.0));
	color += vec3(0.07, 0.08, 0.1) * glow;

	vec2 drift = vec2(TIME * drift_speed, TIME * drift_speed * 0.5);
	vec2 q = px + drift;
	float turn = -0.26;
	q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q;
	vec2 id = floor(q / cell);
	vec2 local_p = fract(q / cell) - 0.5;
	float d = mod(id.x + id.y, 2.0) < 0.5 ? wheel(local_p) : monogram(local_p * 1.2) / 1.2;
	float edge = max(fwidth(d), 0.0005);
	float emblem = 1.0 - smoothstep(-edge, edge, d);
	color = mix(color, vec3(1.0), emblem * emblem_alpha);

	float from_bottom = (1.0 - uv.y) * rect_size.y / max(unit, 0.01);
	float band_fade = 1.0 - smoothstep(0.0, band_height, from_bottom);
	vec2 square = floor(vec2(px.x - TIME * drift_speed * 1.5, from_bottom) / band_square);
	vec2 cell_uv = fract(vec2(px.x - TIME * drift_speed * 1.5, from_bottom) / band_square);
	vec2 edge_px = fwidth(cell_uv);
	vec2 inside = smoothstep(vec2(0.0), edge_px, cell_uv) * (1.0 - smoothstep(1.0 - edge_px, vec2(1.0), cell_uv));
	float checker = mod(square.x + square.y, 2.0) * inside.x * inside.y;
	color = mix(color, vec3(1.0), checker * band_fade * 0.13);
	color = mix(color, vec3(0.0, 0.03, 0.18), (1.0 - checker) * band_fade * 0.07);

	float vignette = smoothstep(0.45, 1.25, length((uv - 0.5) * vec2(1.0, 1.15)) * 1.5);
	color *= 1.0 - vignette * 0.2;
	COLOR = vec4(color, 1.0);
}
