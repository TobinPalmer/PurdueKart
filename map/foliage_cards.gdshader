shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D canopy : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

varying vec3 leaf_light;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = (1.0 - UV.y) * (1.0 - UV.y);
	float wind = sin(TIME * 1.65 + world.x * 0.21 + world.z * 0.15);
	VERTEX.x += wind * bend * 0.038;
	VERTEX.z += sin(TIME * 2.38 + world.x * 0.34) * bend * 0.09;
	vec3 up_local = normalize(inverse(MODEL_NORMAL_MATRIX) * vec3(0.0, 1.0, 0.0));
	NORMAL = normalize(NORMAL * 0.38 + up_local * 0.82);
	leaf_light = vec3(0.71) + (wind * 0.02 + UV.y * 0.17);
}

void fragment() {
	vec4 leaf = texture(canopy, UV);
	vec3 tint = mix(vec3(1.0), COLOR.rgb, 0.37);
	ALBEDO = leaf.rgb * tint * leaf_light;
	EMISSION = leaf.rgb * tint * 0.10;
	ROUGHNESS = 0.91;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
