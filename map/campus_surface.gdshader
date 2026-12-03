shader_type spatial;
render_mode cull_disabled;

uniform vec4 ink : source_color = vec4(1.0);
uniform vec4 brick_mortar_ink : source_color = vec4(0.58, 0.52, 0.45, 1.0);
uniform int finish = 0;
uniform bool tint_vertices = false;
uniform sampler2D verge_finish : filter_linear_mipmap, repeat_enable;
uniform bool baked_verge = false;
uniform int barrier_profile = 0;
uniform sampler2D campus_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float photo_weight : hint_range(0.0, 1.0) = 1.0;
uniform float source_roughness : hint_range(0.0, 1.0) = 0.87;
uniform float source_metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 source_emission : source_color = vec4(0.0);
uniform vec4 race_cut_min = vec4(0.0);
uniform vec4 race_cut_max = vec4(0.0);
global uniform float campus_photo_quality;
global uniform float retro_arcade_finish;

varying vec3 position_world;
varying vec3 normal_world;

float hash_cell(vec2 cell) {
	uvec2 index = uvec2(ivec2(cell));
	uint value = index.x * 1237011649u + index.y * 1402946737u;
	value = (value ^ (value >> 16u)) * 2246822519u;
	return float(value ^ (value >> 13u)) * (1.0 / 4294967296.0);
}

float noise_field(vec2 point) {
	vec2 cell = floor(point);
	vec2 p = fract(point);
	p = p * p * (3.0 - 2.0 * p);
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), p.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + 1.0), p.x), p.y);
}

float detail_visibility(vec2 footprint) {
	return 1.0 - smoothstep(0.23, 0.75, max(footprint.x, footprint.y));
}

float filtered_noise(vec2 point, vec2 footprint) {
	return (noise_field(point) - 0.5) * detail_visibility(footprint);
}

// Packed photographic diffuse and displacement detail. All channels are data,
// including sandstone in alpha, so this sampler stays in linear space.
vec4 ground_photo(vec2 uv, float variation, float quality) {
	vec4 grain = texture(campus_detail, uv);
	if (quality > 0.75) {
		// Break up repeated details without stretching the photographed aggregate.
		vec2 alternate = vec2(-uv.y, uv.x) + vec2(0.37, 0.73);
		grain = mix(grain, texture(campus_detail, alternate), 0.16 + variation * 0.29);
	}
	return grain - 0.5;
}

float brick_photo(vec2 tiles, vec2 tile_dx, vec2 tile_dy) {
	float selection = floor(hash_cell(floor(tiles) + 37.0) * 4.0);
	vec2 quadrant = vec2(mod(selection, 2.0), floor(selection * 0.5));
	vec2 uv = (quadrant + mix(vec2(0.025), vec2(0.975), fract(tiles))) * 0.5;
	// Use the unwrapped coordinates to choose a mip at brick boundaries.
	return textureGrad(campus_detail, uv, tile_dx * 0.475, tile_dy * 0.475).b - 0.5;
}

float joint(vec2 tiles, vec2 footprint) {
	vec2 edge = min(fract(tiles), 1.0 - fract(tiles));
	vec2 aa = min(footprint * 0.5, vec2(0.25));
	vec2 coverage = smoothstep(vec2(0.022) - aa, vec2(0.045) + aa, edge);
	return mix(0.87, coverage.x * coverage.y, detail_visibility(footprint));
}

// Surface gradient in view space. The height is in metres and the projection
// works on procedural meshes without tangents or UVs.
vec3 relief_normal(vec3 normal, vec3 position, float height) {
	vec3 dx = dFdx(position);
	vec3 dy = dFdy(position);
	vec3 across = cross(dy, normal);
	vec3 down = cross(normal, dx);
	float area = dot(dx, across);
	vec3 gradient = dFdx(height) * across + dFdy(height) * down;
	return normalize(normal - sign(area) * gradient / max(abs(area), 0.00001));
}

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (race_cut_min.w > 0.0 && all(greaterThan(position_world, race_cut_min.xyz))
		&& all(lessThan(position_world, race_cut_max.xyz))) {
		discard;
	}
	vec3 base = ink.rgb;
	if (tint_vertices) {
		base *= COLOR.rgb;
	}
	vec2 ground = position_world.xz;
	vec2 ground_footprint = fwidth(ground);
	float photo = campus_photo_quality * photo_weight;
	float relief = 0.0;
	float occlusion = 1.0;
	ROUGHNESS = source_roughness;
	METALLIC = source_metallic;
	EMISSION = source_emission.rgb;
	if (finish == 0) {
		float patch = noise_field(ground * 0.20);
		float clumps = filtered_noise(ground * 2.7, ground_footprint * 2.7);
		float stripe = sin(ground.x * 0.41 + ground.y * 0.22) * (0.3 + patch * 0.7);
		vec2 blade_scale = vec2(16.0, 11.0);
		float tips = filtered_noise(ground * blade_scale, ground_footprint * blade_scale);
		base *= 0.91 + patch * 0.23 + clumps * 0.21 + stripe * 0.018 + tips * 0.32;
		base *= mix(vec3(0.86, 1.02, 0.95), vec3(1.12, 1.01, 0.83), patch);
		ROUGHNESS = 0.89 + patch * 0.08 + tips * 0.06;
		SPECULAR = 0.26;
		relief = clumps * 0.007 + tips * 0.004;
		if (photo > 0.0) {
			float grass = ground_photo(ground * 0.65, patch, photo).g * photo;
			float dry = smoothstep(0.37, 0.75, noise_field(ground * 0.062) * 0.66 + patch * 0.34);
			vec3 turf_mix = mix(vec3(0.90, 1.02, 0.99), vec3(1.66, 1.12, 0.63), dry);
			base *= mix(vec3(1.0), turf_mix, photo);
			base *= 1.0 + grass * vec3(1.64, 1.31, 0.94);
			ROUGHNESS = mix(ROUGHNESS - grass * 0.14, 0.93, dry * photo);
			relief += grass * 0.028;
			occlusion = 1.0 + min(0.0, grass) * 0.44;
		}
	} else if (finish == 1) {
		float grain = filtered_noise(ground * 23.0, ground_footprint * 23.0);
		float aggregate = filtered_noise(ground * 6.0, ground_footprint * 6.0);
		float wear = noise_field(ground * 0.39);
		float tire = 1.0 - smoothstep(0.023, 0.063, abs(abs(UV.x - 0.5) - 0.207));
		float edge = smoothstep(0.43, 0.50, abs(UV.x - 0.5));
		vec2 repair_uv = vec2(ground.x + ground.y * 0.44, ground.y - ground.x * 0.44) * vec2(0.25, 0.18);
		vec2 repair_cell = floor(repair_uv);
		vec2 center = vec2(hash_cell(repair_cell + 19.0), hash_cell(repair_cell + 61.0)) * 0.26 + 0.37;
		vec2 offset = abs(fract(repair_uv) - center);
		float boundary = max(offset.x, offset.y * 0.83) + aggregate * 0.035;
		float antialias = max(0.003, length(fwidth(repair_uv)));
		float repaired = step(0.76, hash_cell(repair_cell + 83.0));
		float patch = repaired * (1.0 - smoothstep(0.20 - antialias, 0.20 + antialias, boundary));
		float seam = repaired * (1.0 - smoothstep(0.003, 0.012 + antialias, abs(boundary - 0.20)))
			* detail_visibility(fwidth(repair_uv) * 8.0);
		base *= 0.96 + wear * 0.13 + grain * 0.29 + aggregate * 0.13 - tire * 0.10 - patch * 0.15 - seam * 0.09;
		float grit = edge * (0.13 + wear * 0.21 + max(aggregate, 0.0) * 0.22);
		base = mix(base, base * vec3(1.52, 1.22, 0.90), grit);
		ROUGHNESS = 0.90 - wear * 0.10 - tire * 0.06 + grain * 0.09;
		ROUGHNESS += grit * 0.11 - patch * 0.11;
		SPECULAR = 0.29;
		relief = (grain * 0.0017 + aggregate * 0.0025) * (1.0 - tire * 0.24);
		occlusion = 1.0 - edge * 0.13;
		if (photo > 0.0) {
			float pavement = ground_photo(ground * 0.5, wear, photo).r * photo;
			base *= 1.0 + pavement * (1.88 - tire * 0.31);
			ROUGHNESS -= pavement * 0.19;
			relief += pavement * (0.012 - tire * 0.004);
			occlusion *= 1.0 + min(0.0, pavement) * 0.28;
		}

	} else if (finish == 2) {
		vec2 tiles = ground / 1.05;
		vec2 footprint = ground_footprint / 1.05;
		float slab = joint(tiles, footprint);
		float shade = (hash_cell(floor(tiles)) - 0.5) * detail_visibility(footprint);
		float sand = filtered_noise(ground * 12.0, ground_footprint * 12.0);
		base *= 0.95 + slab * 0.10 + shade * 0.09 + sand * 0.13;
		ROUGHNESS = 0.87 - slab * 0.10 + sand * 0.10;
		SPECULAR = 0.35;
		relief = (slab - 0.87) * 0.003 + sand * 0.0014;
		occlusion = mix(0.86, 1.0, slab);
		if (photo > 0.0) {
			float stone = ground_photo(ground / vec2(1.31, 0.44), shade + 0.5, photo).a * photo * slab;
			base *= 1.0 + stone * 1.52;
			ROUGHNESS -= stone * 0.17;
			relief += stone * 0.008;
		}
	} else if (finish == 3 || finish == 4 || finish == 7) {
		float horizontal = abs(normal_world.x) > abs(normal_world.z) ? position_world.z : position_world.x;
		vec2 p = vec2(horizontal, position_world.y);
		if (abs(normal_world.y) > 0.75) {
			p = ground;
		}
		vec2 scale = vec2(0.53, 0.21);
		if (finish == 3 && photo > 0.0) {
			scale = vec2(0.24, 0.080);
		} else if (finish == 4) {
			scale = vec2(1.14, 0.55);
		} else if (finish == 7) {
			scale = vec2(0.80, 0.16);
		}
		vec2 tiles = p / scale;
		vec2 tile_dx = dFdx(tiles);
		vec2 tile_dy = dFdy(tiles);
		vec2 footprint = fwidth(tiles);
		tiles.x += mod(floor(tiles.y), 2.0) * 0.5;
		float face = joint(tiles, footprint);
		float shade = (hash_cell(floor(tiles)) - 0.5) * detail_visibility(footprint);
		float patina = noise_field(p * 0.64);
		if (finish == 7) {
			vec2 grain_scale = vec2(4.0, 25.0);
			float grain = filtered_noise(p * grain_scale, fwidth(p) * grain_scale);
			base *= 0.88 + patina * 0.20 + face * 0.05 + shade * 0.12 + grain * 0.30;
			ROUGHNESS = 0.58 + patina * 0.14 + grain * 0.08;
			SPECULAR = 0.40;
			relief = grain * 0.0008;
		} else {
			float pores = filtered_noise(p * 18.0, fwidth(p) * 18.0);
			if (finish == 3) {
				base *= 0.94 + shade * 0.21 + patina * 0.11 + pores * 0.18 * face;
				vec3 mortar = mix(ink.rgb * 0.80, brick_mortar_ink.rgb, 0.30);
				if (tint_vertices) {
					mortar *= COLOR.rgb;
				}
				base = mix(mortar, base, face);
				ROUGHNESS = mix(0.96, 0.77 + patina * 0.13 + pores * 0.09, face);
				relief = (face - 0.87) * 0.0035 + pores * face * 0.0021;
				if (photo > 0.0) {
					float brick = brick_photo(tiles, tile_dx, tile_dy) * photo * face * detail_visibility(footprint);
					base *= 1.0 + brick * 1.35;
					ROUGHNESS -= brick * 0.17;
					relief += brick * 0.004;
				}
			} else {
				base *= 0.92 + shade * 0.13 + patina * 0.14 + pores * 0.15 * face;
				base *= mix(0.75, 1.0, face);
				ROUGHNESS = mix(0.94, 0.67 + patina * 0.17 + pores * 0.12, face);
				relief = (face - 0.87) * 0.0036 + pores * face * 0.0016;
				if (photo > 0.0) {
					float stone = ground_photo(p / vec2(1.31, 0.44), patina, photo).a * photo * face;
					base *= 1.0 + stone * 1.40;
					ROUGHNESS -= stone * 0.13;
					relief += stone * 0.006;
				}
			}
			SPECULAR = 0.35;
			occlusion = mix(0.75, 1.0, face);
		}
	} else if (finish == 5) {
		float panel = noise_field(position_world.xz * 0.84 + position_world.y * 0.41);
		base *= mix(0.58, 0.74, panel);
		ROUGHNESS = mix(0.12, 0.22, panel);
		SPECULAR = 0.50;
	} else if (finish == 6) {
		float leaf = noise_field(position_world.xz * 8.5 + position_world.y * 3.6);
		base *= 0.73 + leaf * 0.38 + max(normal_world.y, 0.0) * 0.22;
		ROUGHNESS = 0.96;
	} else if (finish == 9 || finish == 10) {
		float wear = noise_field(ground * 2.9);
		float grit = filtered_noise(ground * 31.0, ground_footprint * 31.0);
		float worn = smoothstep(0.61, 0.89, wear + grit * 0.42);
		if (finish == 9) {
			base *= 0.97 + grit * 0.12 - worn * 0.50;
			relief = grit * 0.0006;
		} else {
			base *= mix(vec3(1.04, 1.00, 0.93), vec3(0.57, 0.55, 0.54), worn * 0.66);
			base *= 0.98 + grit * 0.29;
			relief = grit * 0.0017;
		}
		ROUGHNESS = 0.79 + worn * 0.13 + grit * 0.08;
	}
	if (baked_verge) {
		// Red is limestone pores, green is brushed enamel. Project onto the face
		// so the finish has the same scale on mouldings, terraces and long rails.
		vec3 weights = abs(normal_world);
		weights /= max(dot(weights, vec3(1.0)), 0.001);
		vec2 finish_sample = texture(verge_finish, position_world.zy * 0.83).rg * weights.x
			+ texture(verge_finish, ground * 0.83).rg * weights.y
			+ texture(verge_finish, position_world.xy * 0.83).rg * weights.z;
		if (finish == 8) {
			base *= 0.78 + finish_sample.g * 0.36;
			ROUGHNESS = 0.37 + finish_sample.g * 0.14;
		} else {
			base *= 0.75 + finish_sample.r * 0.39;
			ROUGHNESS += (0.5 - finish_sample.r) * 0.12;
			relief += (finish_sample.r - 0.5) * 0.0019;
		}
	}
	if (finish == 8) {
		if (!baked_verge) {
			ROUGHNESS = 0.44;
		}
		SPECULAR = 0.41;
	}
	if (barrier_profile == 1) {
		float footing = 1.0 - smoothstep(0.08, 0.16, position_world.y);
		base *= 1.0 - footing * 0.22;
		occlusion *= 1.0 - footing * 0.25;
	} else if (barrier_profile == 2) {
		float plinth = 1.0 - smoothstep(0.12, 0.15, position_world.y);
		float bead = 1.0 - smoothstep(0.012, 0.022, abs(position_world.y - 0.55));
		float recess = 1.0 - smoothstep(0.027, 0.045, abs(position_world.y - 0.61));
		base *= 1.0 - max(plinth, recess) * 0.41;
		base = mix(base, vec3(0.38, 0.26, 0.13), bead * 0.83);
		occlusion *= 1.0 - max(plinth, recess) * 0.30;
		ROUGHNESS = mix(ROUGHNESS, 0.52, bead);
	}
	if (retro_arcade_finish > 0.0) {
		// Larger hand-tiled marks survive the low-resolution world view.
		vec2 pixel_uv = ground * vec2(3.0, 2.0);
		float vertical = 1.0 - abs(normal_world.y);
		pixel_uv.y = mix(pixel_uv.y, position_world.y * 3.0, vertical);
		pixel_uv.x = mix(pixel_uv.x, position_world.z * 3.0, abs(normal_world.x));
		float visibility = detail_visibility(fwidth(pixel_uv));
		vec2 tile = floor(pixel_uv);
		float speckle = floor(hash_cell(tile) * 5.0) * 0.25 - 0.5;
		base *= 1.0 + speckle * visibility * (finish == 0 ? 0.33 : 0.19);
		if (finish == 1) {
			// Polished racing line picks up lamps and scenery in screen-space rays.
			float line = 1.0 - smoothstep(0.06, 0.46, abs(UV.x - 0.5));
			base *= mix(vec3(0.99, 1.02, 1.11), vec3(0.91, 0.98, 1.12), line);
			ROUGHNESS = mix(ROUGHNESS, 0.35, line * 0.82);
			SPECULAR = mix(SPECULAR, 0.48, line);
		}
	}
	if (finish != 5 && finish != 6 && finish != 8) {
		NORMAL = relief_normal(normalize(NORMAL), VERTEX, relief);
	}
	ROUGHNESS = clamp(ROUGHNESS, 0.0, 1.0);
	AO = occlusion;
	ALBEDO = base;
}
