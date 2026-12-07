shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Camera-facing hit sprites drawn in one batch. INSTANCE_CUSTOM.r picks the shape: below 0.5 a star burst that
// adds light, otherwise a soft puff of dust that covers what is behind it. INSTANCE_CUSTOM.g spins the sprite,
// and INSTANCE_CUSTOM.b slides it that many metres toward the camera at the same apparent size, so the kart
// that was hit does not cut through it. COLOR carries the tint, and its alpha fades the sprite out.
varying vec2 sprite;

void vertex() {
	sprite = INSTANCE_CUSTOM.rg;
	float spin = INSTANCE_CUSTOM.g;
	VERTEX.xy = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * VERTEX.xy;
	mat4 facing = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float view_distance = max(length(facing[3].xyz), 0.001);
	float keep = 1.0 - min(INSTANCE_CUSTOM.b, view_distance * 0.5) / view_distance;
	facing[3] = vec4(facing[3].xyz * keep, 1.0);
	MODELVIEW_MATRIX = facing * mat4(
		vec4(length(MODEL_MATRIX[0].xyz) * keep, 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz) * keep, 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	if (sprite.x < 0.5) {
		// Eight sharp rays, every other one longer, around a white-hot core.
		float ray = pow(abs(cos(a * 4.0)), 12.0);
		float tip = mix(0.66, 1.0, 0.5 + 0.5 * cos(a * 4.0));
		float reach = mix(0.30, 0.98 * tip, ray);
		float burst = 1.0 - smoothstep(reach - 0.10, reach, r);
		float core = 1.0 - smoothstep(0.0, 0.42, r);
		vec3 light = mix(COLOR.rgb, vec3(1.0), core * 0.85) * (burst * 1.3 + core * 0.9);
		ALBEDO = light * COLOR.a;
		ALPHA = 0.0;
	} else {
		// A lumpy dust puff that thins out as it grows.
		float lumps = 0.09 * sin(a * 5.0 + sprite.y * 3.0) + 0.05 * sin(a * 9.0 - sprite.y * 5.0);
		float cover = (1.0 - smoothstep(0.30, 0.92, r + lumps)) * COLOR.a;
		ALBEDO = COLOR.rgb * cover;
		ALPHA = cover;
	}
}
