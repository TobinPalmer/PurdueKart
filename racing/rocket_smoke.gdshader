shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A grey smoke puff behind the Pace Car. Each particle's quad faces the camera and turns by its own spin
// (INSTANCE_CUSTOM.x), which also seeds its lumps; its age runs 0 to 1 in INSTANCE_CUSTOM.y and its colour
// ramp arrives in COLOR. Lumps of noise break the disc into a cloud that fills the quad and boils as it ages,
// lit a little from above so it reads round, and it thins out close to the camera.
uniform vec4 shade : source_color = vec4(0.541, 0.541, 0.541, 1.0);
uniform float near_fade = 0.8;
uniform float far_fade = 2.5;

varying vec4 tint;
varying vec2 seed;
varying float age;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	float spin = INSTANCE_CUSTOM.x;
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]),
		MODEL_MATRIX[3]);
	facing = facing * mat4(vec4(cos(spin), -sin(spin), 0.0, 0.0), vec4(sin(spin), cos(spin), 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(vec4(size, 0.0, 0.0, 0.0), vec4(0.0, size, 0.0, 0.0),
		vec4(0.0, 0.0, size, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	tint = COLOR;
	seed = vec2(spin * 3.1, spin * 1.7);
	age = INSTANCE_CUSTOM.y;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float lumps = noise(p * 2.2 + seed) * 0.6 + noise(p * 4.7 - seed + age * 1.6) * 0.4;
	// The cloud's ragged edge wanders between 70 % and 100 % of the quad's radius.
	float edge = 0.7 + 0.3 * lumps;
	float body = 1.0 - smoothstep(edge - 0.35, edge, length(p));
	// UV.y runs down the quad, so the top of the puff catches the light.
	float light = 0.85 + 0.35 * (1.0 - UV.y) + 0.12 * (lumps - 0.5);
	float near = smoothstep(near_fade, far_fade, -VERTEX.z);
	ALBEDO = shade.rgb * tint.rgb * light;
	ALPHA = clamp(body * tint.a * near, 0.0, 1.0);
}
