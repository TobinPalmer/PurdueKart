shader_type spatial;
// Batched props for the campus interiors. The instance color is the paint.
// INSTANCE_CUSTOM.r picks a finish: 0 paint, 1 metal, 2 foliage, 3 stone,
// 4 fabric, 5 gloss. INSTANCE_CUSTOM.g makes screens and lamps glow, .b is a
// cheering hop height in world metres and .a its phase.

uniform float glow_energy = 1.0;
// Small parts shrink to nothing between these camera distances in metres.
uniform float fade_start = 0.0;
uniform float fade_end = 0.0;
// World height of the room floor, for the contact shade.
uniform float floor_height = 0.0;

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
	if (INSTANCE_CUSTOM.b > 0.0) {
		float bounce = abs(sin(TIME * 3.4 + INSTANCE_CUSTOM.a));
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0.0, INSTANCE_CUSTOM.b * bounce, 0.0);
	}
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
	float roughness = 0.74;
	float metallic = 0.0;
	float specular = 0.5;
	// A cheap contact shade grounds the props without screen-space occlusion.
	float contact = mix(0.66, 1.0, smoothstep(floor_height - 0.05, floor_height + 0.42, world_position.y));
	if (dressing.x > 4.5) {
		roughness = 0.2;
		specular = 0.62;
	} else if (dressing.x > 3.5) {
		float weave = sin(world_position.x * 92.0 + world_position.z * 92.0) * sin(world_position.y * 97.0);
		paint *= 0.94 + 0.06 * weave + 0.08 * noise3(world_position * 9.0);
		roughness = 0.95;
		specular = 0.3;
	} else if (dressing.x > 2.5) {
		paint *= 0.9 + 0.18 * noise3(world_position * 3.3);
		roughness = 0.86;
	} else if (dressing.x > 1.5) {
		float leaves = noise3(world_position * 3.1) * 0.6 + noise3(world_position * 8.3) * 0.4;
		paint *= (0.72 + 0.44 * leaves) * mix(0.8, 1.14, world_up * 0.5 + 0.5);
		roughness = 0.88;
	} else if (dressing.x > 0.5) {
		metallic = 0.62;
		roughness = 0.34;
	}
	ALBEDO = paint * contact;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	EMISSION = COLOR.rgb * dressing.y * glow_energy;
}
