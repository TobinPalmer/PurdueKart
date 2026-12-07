shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Camera-facing flame puff for fireball trails and the rocket's exhaust. The puff flickers through eight
// outlines a cycle, licks upward on screen, and its heat (1 at the source, 0 at the tail) cools it from a
// white-hot heart to an orange-red edge. Its light adds to what lies behind it, and it hides some of it too,
// so the fire stays orange on grey asphalt. The quad keeps the node's scale.
uniform vec4 hot : source_color = vec4(1.0, 0.94, 0.66, 1.0);
uniform vec4 warm : source_color = vec4(1.0, 0.50, 0.12, 1.0);
uniform vec4 cool : source_color = vec4(1.0, 0.30, 0.05, 1.0);
uniform float energy = 1.0;
uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float cover : hint_range(0.0, 1.0) = 0.45;
// Offsets this puff's flicker frames from its neighbours.
uniform float phase = 0.0;
uniform float frame_rate = 24.0;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size.x, INV_VIEW_MATRIX[1] * size.y,
		INV_VIEW_MATRIX[2] * size.z, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Screen-up is -y in UV space. The upper half stretches into a tongue of flame.
	p.y *= p.y < 0.0 ? 0.78 : 1.12;
	float frame = mod(floor(TIME * frame_rate) + phase * 8.0, 8.0);
	float a = atan(p.y, p.x);
	float lumps = 0.10 * sin(a * 3.0 + frame * 2.39) + 0.07 * sin(a * 5.0 - frame * 1.71)
		+ 0.04 * sin(a * 8.0 + frame * 4.13);
	float r = length(p);
	float body = 1.0 - smoothstep(0.42, 0.96, r + lumps);
	// Only the hottest puffs keep a white heart, so a trail of them reads as one tongue of flame.
	float heart = (1.0 - smoothstep(0.0, 0.62, r / mix(0.45, 1.0, heat))) * heat * heat;
	vec3 tint = mix(mix(cool.rgb, warm.rgb, heat), hot.rgb, heart);
	float alpha = clamp(body * (0.3 + 0.7 * heat) + heart * 0.4, 0.0, 1.0);
	ALBEDO = tint * energy * alpha;
	ALPHA = alpha * cover;
}
