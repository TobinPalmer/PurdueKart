shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 turf : source_color = vec4(0.20, 0.31, 0.13, 1.0);
varying float plant_tone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float distance_to_view = length(root - CAMERA_POSITION_WORLD);
	float cover = 1.0 - smoothstep(13.0, 23.5, distance_to_view);
	float sway = sin(TIME * 2.0 + root.x * 0.31 + root.z * 0.52);
	VERTEX *= cover;
	VERTEX.x += sway * UV.y * UV.y * 0.022 * cover;
	plant_tone = 0.87 + 0.24 * fract(root.x * 1.924 + root.z * 2.103)
		+ 0.09 * sin(root.x * 0.43 + root.z * 0.37);
}

void fragment() {
	float tip = UV.y;
	ALBEDO = turf.rgb * plant_tone * mix(vec3(0.57, 0.63, 0.44), vec3(1.31, 1.20, 0.84), tip);
	ROUGHNESS = 0.94;
	AO = mix(0.76, 1.0, tip);
}
