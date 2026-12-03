shader_type canvas_item;
render_mode unshaded;

varying vec4 modulation;

void vertex() {
	modulation = COLOR;
}

// A two-by-two threshold matrix stays anchored to the game pixels as cameras move.
float dither_threshold(vec2 pixel) {
	vec2 cell = mod(pixel, 2.0);
	return (cell.x * 2.0 + cell.y - cell.x * cell.y * 2.0 - 1.5) * 0.25;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec3 ink = source.rgb;
	float light = dot(ink, vec3(0.2126, 0.7152, 0.0722));
	// Cool shadow ink and warm lights retain the course's own color identity.
	vec3 chroma = (ink - light) * 1.25;
	vec3 shadows = vec3(-0.023, -0.011, 0.039) * (1.0 - smoothstep(0.04, 0.65, light));
	vec3 highlights = vec3(0.055, 0.023, -0.023) * smoothstep(0.43, 0.96, light);
	float contrast = light + (light - 0.5) * 0.25 * sin(light * 3.14159);
	vec3 graded = clamp(vec3(contrast) + chroma + shadows + highlights, 0.0, 1.0);
	vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE);
	float dither = dither_threshold(pixel);
	vec3 quantized = floor(graded * 23.0 + 0.5 + dither * 0.54) / 23.0;
	// Let bright lamps and reflections retain their luminous rolloff.
	float pixel_mix = mix(0.80, 0.36, smoothstep(0.40, 0.92, light));
	COLOR = vec4(mix(graded, quantized, pixel_mix), source.a) * modulation;
}
