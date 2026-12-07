// The dome of an item blast: a lumpy sphere, white-hot where it faces the camera and cooling to its rim
// colour at the edge, that burns away through noise as it ends. shell = 1 keeps only the rim, for a
// shockwave bubble that the world shows through.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec4 col_core : source_color = vec4(1.0, 0.97, 0.8, 1.0);
uniform vec4 col_hot : source_color = vec4(1.0, 0.68, 0.16, 1.0);
uniform vec4 col_edge : source_color = vec4(0.92, 0.27, 0.05, 1.0);
uniform float energy = 1.5;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// 0 = solid, 1 = burnt away.
uniform float burn : hint_range(0.0, 1.0) = 0.0;
// Height of the lumps on the surface as a share of the radius.
uniform float lumps = 0.14;
uniform float shell : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float time = 0.0;

varying vec3 v_dir;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	v_dir = normalize(VERTEX);
	// Billows: a few broad lumps and finer ones that roll as the blast grows.
	float lump = value_noise(v_dir * 2.2 + vec3(seed, seed * 0.61, time * 0.8)) * 0.7
		+ value_noise(v_dir * 4.7 + vec3(seed * 1.7, time * 1.3, seed)) * 0.3;
	VERTEX += v_dir * (lump - 0.45) * 2.0 * lumps;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grain = value_noise(v_dir * 6.0 + vec3(seed, time * 2.0, 0.0));
	float heat = facing * (0.8 + 0.4 * grain) * (1.0 - 0.6 * burn);
	// Mostly hot colour, a cooler rim, and a small white-hot heart where the ball faces the camera.
	vec3 color = mix(col_edge.rgb, col_hot.rgb, smoothstep(0.22, 0.58, heat));
	color = mix(color, col_core.rgb, smoothstep(0.84, 0.98, heat));
	float a = alpha * mix(1.0, pow(1.0 - facing, 2.0), shell);
	// The dome burns away in holes with bright edges.
	float n = value_noise(v_dir * 3.4 + vec3(seed * 2.1, -time * 0.5, seed));
	float cut = burn * 1.15 - 0.05;
	float hole = smoothstep(cut, cut + 0.08, n);
	float rim = (1.0 - smoothstep(cut + 0.03, cut + 0.14, n)) * step(0.001, burn);
	color = mix(color, col_core.rgb, rim * 0.8);
	ALBEDO = color * energy;
	ALPHA = clamp(a * hole, 0.0, 1.0);
}
