shader_type spatial;
// Shared finish for the batched trackside dressing. The instance color is the
// paint. INSTANCE_CUSTOM.r picks a finish: 0 paint, 1 metal, 2 clipped foliage,
// 3 stone. INSTANCE_CUSTOM.g makes lanterns and windows glow.

uniform float glow_energy = 1.0;
// Small parts shrink to nothing between these camera distances in metres, so
// distant rails and people drop out without an alpha pass. Zero keeps them.
uniform float fade_start = 0.0;
uniform float fade_end = 0.0;

varying flat vec2 dressing;
varying vec3 world_position;
varying float world_up;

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

void vertex() {
	if (fade_end > 0.0) {
		vec3 anchor = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		VERTEX *= 1.0 - smoothstep(fade_start, fade_end, length(anchor));
	}
	dressing = INSTANCE_CUSTOM.rg;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float roughness = 0.78;
	float metallic = 0.0;
	// A cheap contact shade grounds the props without screen-space occlusion.
	float contact = mix(0.62, 1.0, smoothstep(-0.1, 0.45, world_position.y));
	if (dressing.x > 2.5) {
		paint *= 0.9 + 0.18 * noise3(world_position * 3.3);
		roughness = 0.9;
	} else if (dressing.x > 1.5) {
		float leaves = noise3(world_position * 2.6) * 0.65 + noise3(world_position * 7.3) * 0.35;
		paint *= (0.74 + 0.42 * leaves) * mix(0.82, 1.14, world_up * 0.5 + 0.5);
		roughness = 0.88;
	} else if (dressing.x > 0.5) {
		metallic = 0.55;
		roughness = 0.38;
	}
	ALBEDO = paint * contact;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = COLOR.rgb * dressing.y * glow_energy;
}
