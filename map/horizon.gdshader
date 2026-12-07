shader_type spatial;
// Distant campus silhouettes beyond the ground plot. COLOR is the paint, with
// the MultiMesh tint multiplied in for trees. COLOR.a picks a finish: below
// 0.25 plain, below 0.75 foliage, otherwise a windowed facade. Facade UVs run
// along the wall and up from its base in authored units.

uniform float glow = 0.0;
uniform vec3 window_light : source_color = vec3(1.0, 0.84, 0.58);
// Bay width and floor height in authored units.
uniform vec2 window_grid = vec2(3.4, 3.8);

varying vec3 world_position;
varying float world_up;

float hash2(vec2 p) {
	p = fract(p * vec2(0.3183099, 0.3678794) + vec2(0.71, 0.113));
	p *= 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// Coverage of [low, high] within one cell, softened by the pixel footprint.
float band(float x, float low, float high, float width) {
	float w = max(width, 0.0001);
	return clamp(min(x - low, high - x) / w + 0.5, 0.0, 1.0);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float roughness = 0.94;
	vec3 emission = vec3(0.0);
	if (COLOR.a > 0.75) {
		vec2 cell = UV / window_grid;
		vec2 f = fract(cell);
		vec2 width = fwidth(cell);
		float pane = band(f.x, 0.2, 0.8, width.x) * band(f.y, 0.32, 0.84, width.y);
		// Once a window spans about a pixel the grid blurs into its average,
		// so distant facades do not shimmer.
		float blur = smoothstep(0.3, 0.8, max(width.x, width.y));
		pane = mix(pane, 0.31, blur);
		paint = mix(paint, paint * 0.3 + vec3(0.05, 0.065, 0.085), pane);
		roughness = mix(0.92, 0.4, pane);
		float lit = step(0.58, hash2(floor(cell) + floor(world_position.xz * 0.02) * 7.0));
		emission = window_light * glow * pane * mix(lit, 0.42, blur);
	} else if (COLOR.a > 0.25) {
		float detail = 1.0 - smoothstep(0.25, 0.9, length(fwidth(world_position)));
		float leaves = noise3(world_position * 0.8) * 0.6 + noise3(world_position * 2.3) * 0.4;
		paint *= mix(0.94, 0.72 + 0.45 * leaves, detail) * mix(0.78, 1.12, world_up * 0.5 + 0.5);
	}
	ALBEDO = paint;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	EMISSION = emission;
}
