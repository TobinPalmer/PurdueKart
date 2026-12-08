shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, shadows_disabled;

// Iridescent glass for item boxes. The mesh is a rounded cube centred on its origin.
// A gold, cream and smoky-black film slides across the faces every two seconds, and the bevelled edges glow
// cream.
uniform float half_size = 0.525;
uniform float edge_width = 0.085;
uniform float opacity : hint_range(0.0, 1.0) = 0.45;
// The inner walls seen through the box draw dimmer than the faces toward the camera.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float hue_period = 2.0;
uniform vec3 film_gold = vec3(0.85, 0.42, 0.03);
uniform vec3 film_cream = vec3(1.0, 0.8, 0.5);
uniform vec3 film_smoke = vec3(0.06, 0.05, 0.04);
uniform vec3 edge_glow = vec3(1.0, 0.92, 0.72);

varying vec3 local_position;
varying float phase;

void vertex() {
	local_position = VERTEX;
	phase = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.137, 0.071, 0.113)));
}

// One loop of the film: gold, cream, gold, smoke, and back to gold.
vec3 film_band(float t) {
	float x = fract(t);
	vec3 c = mix(film_gold, film_cream, smoothstep(0.0, 0.25, x));
	c = mix(c, film_gold, smoothstep(0.25, 0.5, x));
	c = mix(c, film_smoke, smoothstep(0.55, 0.75, x));
	return mix(c, film_gold, smoothstep(0.8, 1.0, x));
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
	vec3 film = film_band(hue);
	ALBEDO = mix(film, edge_glow, edge);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = (film * (0.14 + 0.7 * fresnel) + edge_glow * 0.75 * edge) * strength;
	// Faces toward the camera stay clear enough to show the gear; grazing faces turn milky.
	ALPHA = clamp((opacity * (0.5 + 0.9 * fresnel) + 0.5 * edge) * strength, 0.0, 1.0);
}
