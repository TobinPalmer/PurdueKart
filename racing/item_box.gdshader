shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, shadows_disabled;

// Iridescent glass for item boxes. The mesh is a rounded cube centred on its origin.
// The faces cycle through the rainbow every two seconds, and the bevelled edges glow white.
uniform float half_size = 0.525;
uniform float edge_width = 0.085;
uniform float opacity : hint_range(0.0, 1.0) = 0.45;
// The inner walls seen through the box draw dimmer than the faces toward the camera.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float hue_period = 2.0;

varying vec3 local_position;
varying float phase;

void vertex() {
	local_position = VERTEX;
	phase = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.137, 0.071, 0.113)));
}

vec3 rainbow(float hue) {
	return clamp(abs(fract(hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	vec3 inset = half_size - abs(local_position);
	float nearest = min(inset.x, min(inset.y, inset.z));
	float farthest = max(inset.x, max(inset.y, inset.z));
	// Bevels and edges sit close to two faces at once.
	float second = inset.x + inset.y + inset.z - nearest - farthest;
	float edge = 1.0 - smoothstep(edge_width * 0.55, edge_width, second);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.0);
	float hue = TIME / hue_period + phase + fresnel * 0.45 + dot(local_position, vec3(0.55, 0.85, 0.35));
	vec3 film = mix(vec3(1.0), rainbow(hue), 0.7);
	ALBEDO = mix(film, vec3(1.0), edge);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = (film * (0.14 + 0.7 * fresnel) + vec3(0.75) * edge) * strength;
	// Faces toward the camera stay clear enough to show the question mark; grazing faces turn milky.
	ALPHA = clamp((opacity * (0.5 + 0.9 * fresnel) + 0.5 * edge) * strength, 0.0, 1.0);
}
