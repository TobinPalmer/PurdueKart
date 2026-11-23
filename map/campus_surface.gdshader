shader_type spatial;
render_mode cull_disabled;

uniform vec4 ink : source_color = vec4(1.0);
uniform int finish = 0;
uniform bool tint_vertices = false;
uniform sampler2D verge_finish : filter_linear_mipmap, repeat_enable;
uniform bool baked_verge = false;
uniform int barrier_profile = 0;

varying vec3 position_world;
varying vec3 normal_world;

float hash_cell(vec2 cell) {
	return fract(sin(dot(cell, vec2(27.41, 81.27))) * 43758.54);
}

float noise_field(vec2 point) {
	vec2 cell = floor(point);
	vec2 p = fract(point);
	p = p * p * (3.0 - 2.0 * p);
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), p.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + 1.0), p.x), p.y);
}

float joint(vec2 tiles) {
	vec2 edge = min(fract(tiles), 1.0 - fract(tiles));
	vec2 aa = max(fwidth(tiles), vec2(0.008));
	vec2 coverage = smoothstep(vec2(0.025) - aa, vec2(0.035) + aa, edge);
	return coverage.x * coverage.y;
}

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 base = ink.rgb;
	if (tint_vertices) {
		base *= COLOR.rgb;
	}
	vec2 ground = position_world.xz;
	ROUGHNESS = 0.87;
	if (finish == 0) {
		float turf = noise_field(ground * 0.21) * 0.28 + noise_field(ground * 2.8) * 0.12;
		float stripe = smoothstep(-0.58, 0.58, sin(ground.x * 0.41 + ground.y * 0.22));
		base *= 0.71 + turf + stripe * 0.09;
		base += vec3(0.024, 0.015, 0.0) * noise_field(ground * 0.078);
		float clover = smoothstep(0.53, 0.91, noise_field(ground * 0.58));
		float grass_tips = noise_field(ground * 10.6) * (1.0 - smoothstep(0.04, 0.26, length(fwidth(ground))));
		base = mix(base, base * vec3(0.77, 1.06, 0.91), clover * 0.38);
		base += vec3(0.046, 0.052, 0.022) * grass_tips;
	} else if (finish == 1) {
		float grain = (noise_field(ground * 22.0) - 0.5) * (1.0 - smoothstep(0.025, 0.10, length(fwidth(ground))));
		float wear = noise_field(ground * 0.43);
		float tire = 1.0 - smoothstep(0.023, 0.063, abs(abs(UV.x - 0.5) - 0.207));
		float edge = smoothstep(0.43, 0.50, abs(UV.x - 0.5));
		base *= 0.92 + wear * 0.17 + grain * 0.21 - tire * (0.08 + wear * 0.10) - edge * 0.15;
		if (abs(ground.x - 160.55) < 5.5 && ground.y > 144.5 && ground.y < 212.5) {
			float enter = smoothstep(144.5, 151.0, ground.y) * (1.0 - smoothstep(205.0, 212.5, ground.y));
			vec3 terrazzo = vec3(0.35, 0.225, 0.15) * (0.79 + grain * 0.65 + joint(ground / 1.75) * 0.20 - tire * 0.10);
			base = mix(base, terrazzo, enter);
		}
	} else if (finish == 2) {
		vec2 tiles = ground / 1.05;
		float slab = noise_field(ground * 3.0);
		base *= 0.79 + slab * 0.08 + joint(tiles) * 0.18 + hash_cell(floor(tiles)) * 0.11;
	} else if (finish == 3 || finish == 4 || finish == 7) {
		float horizontal = abs(normal_world.x) > abs(normal_world.z) ? position_world.z : position_world.x;
		vec2 p = vec2(horizontal, position_world.y);
		if (abs(normal_world.y) > 0.75) {
			p = ground;
		}
		vec2 scale = vec2(0.53, 0.21);
		if (finish == 4) {
			scale = vec2(1.14, 0.55);
		} else if (finish == 7) {
			scale = vec2(0.80, 0.16);
		}
		vec2 tiles = p / scale;
		tiles.x += mod(floor(tiles.y), 2.0) * 0.5;
		float stone = joint(tiles);
		float shade = hash_cell(floor(tiles));
		float patina = noise_field(p * 0.64);
		base *= 0.79 + shade * (finish == 3 ? 0.27 : 0.13) + patina * 0.13;
		vec3 mortar = finish == 3 ? mix(base, vec3(0.55, 0.43, 0.34), 0.31) : base * 0.64;
		base = mix(mortar, base, stone);
	} else if (finish == 5) {
		vec3 look = normalize(CAMERA_POSITION_WORLD - position_world);
		float reflection = 1.0 - abs(dot(normal_world, look));
		vec3 reflected = reflect(-look, normal_world);
		float sky = smoothstep(-0.28, 0.28, reflected.y);
		float panel = noise_field(position_world.xz * 0.84 + position_world.y * 0.41);
		vec2 clouds = reflected.xz * 3.9 + reflected.y * vec2(2.1, 9.7) + position_world.xz * 0.021;
		float cloud_form = noise_field(clouds) * 0.69 + noise_field(clouds * 2.5) * 0.31;
		float cloud = smoothstep(0.51, 0.76, cloud_form) * sky;
		base = mix(base * 0.42, base * vec3(1.00, 1.19, 1.29), sky) * (0.83 + panel * 0.28);
		base += reflection * vec3(0.042, 0.074, 0.095) + cloud * vec3(0.135, 0.153, 0.169);
		EMISSION = base * (0.045 + sky * 0.07);
		ROUGHNESS = 0.22;
		SPECULAR = 0.52;
	} else if (finish == 6) {
		float leaf = noise_field(position_world.xz * 8.5 + position_world.y * 3.6);
		base *= 0.73 + leaf * 0.38 + max(normal_world.y, 0.0) * 0.22;
		ROUGHNESS = 0.96;
	}
	if (baked_verge) {
		// Red is limestone pores, green is brushed enamel. Project onto the face
		// so the finish has the same scale on mouldings, terraces and long rails.
		vec3 weights = abs(normal_world);
		weights /= max(dot(weights, vec3(1.0)), 0.001);
		vec2 finish_sample = texture(verge_finish, position_world.zy * 0.83).rg * weights.x
			+ texture(verge_finish, ground * 0.83).rg * weights.y
			+ texture(verge_finish, position_world.xy * 0.83).rg * weights.z;
		base *= finish == 8 ? 0.66 + finish_sample.g * 0.48 : 0.57 + finish_sample.r * 0.61;
	}
	if (finish == 8) {
		ROUGHNESS = 0.42;
		SPECULAR = 0.41;
	}
	if (barrier_profile == 1) {
		float footing = 1.0 - smoothstep(0.08, 0.16, position_world.y);
		base = mix(base, base * 0.65, footing);
	} else if (barrier_profile == 2) {
		float plinth = 1.0 - smoothstep(0.12, 0.15, position_world.y);
		float bead = 1.0 - smoothstep(0.012, 0.022, abs(position_world.y - 0.55));
		float recess = 1.0 - smoothstep(0.027, 0.045, abs(position_world.y - 0.61));
		base = mix(base, base * 0.51, max(plinth, recess));
		base = mix(base, vec3(0.38, 0.26, 0.13), bead * 0.83);
	}
	ALBEDO = base;
}
