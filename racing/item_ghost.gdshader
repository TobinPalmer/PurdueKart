shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;

// The Decoy Pennant (art/items/source/author_items.py pennant()). Vertex RGB is the colour. Vertex alpha 1 marks
// the solid staff, and any lower alpha marks the see-through cloth, which waves and brightens at its silhouette.
uniform float opacity = 0.55;
uniform float edge_opacity = 0.4;
uniform vec4 edge_color : source_color = vec4(0.93, 0.88, 1.0, 1.0);
// The cloth glows this much of its own colour, so it reads from the chase camera against any backdrop.
uniform float body_glow = 0.4;
// Where the cloth leaves the staff, the level direction it runs in and how far, in the prop's own space
// (author_items.py PENNANT_ROOT, PENNANT_SWEEP and PENNANT_LENGTH).
uniform vec3 cloth_root = vec3(-0.30, 0.0, 0.17);
uniform vec3 cloth_axis = vec3(0.866025, 0.0, -0.5);
uniform float cloth_length = 0.70;
// Waves per second, the swing at the tail (none at the staff) and how many waves span the cloth.
uniform float wave_rate = 3.0;
uniform float wave_amplitude = 0.07;
uniform float wave_count = 1.1;

varying float cloth;

void vertex() {
	cloth = step(COLOR.a, 0.99);
	vec3 across = normalize(cross(cloth_axis, vec3(0.0, 1.0, 0.0)));
	float u = clamp(dot(VERTEX - cloth_root, cloth_axis) / cloth_length, 0.0, 1.0);
	float phase = TAU * (wave_rate * TIME - wave_count * u);
	VERTEX += across * (wave_amplitude * u * sqrt(u) * sin(phase) * cloth);
	// Tip the normal by the wave's slope so the light and the rim ride the ripples.
	float slope = wave_amplitude / cloth_length
			* (1.5 * sqrt(u) * sin(phase) - u * sqrt(u) * TAU * wave_count * cos(phase));
	NORMAL = normalize(NORMAL - dot(NORMAL, across) * slope * cloth * cloth_axis);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	// The staff glows less than the cloth and stays solid.
	EMISSION = COLOR.rgb * body_glow * mix(0.3, 1.0, cloth) + edge_color.rgb * rim * mix(0.4, 0.85, cloth);
	ALPHA = mix(1.0, clamp(opacity + rim * edge_opacity, 0.0, 1.0), cloth);
}
