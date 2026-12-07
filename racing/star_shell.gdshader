shader_type spatial;
render_mode blend_add, unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// A faint rainbow glow round a starred kart, drawn after the star sheen on every part it covers. Each part is
// drawn again `grow` metres out along its normals, back faces only, so the kart hides the shell wherever it
// covers it and the rest shows as a glow round the outline. The glow is brightest against the kart and fades
// out toward the shell's edge, where the shell turns side-on to the camera.
uniform float grow = 0.1;
uniform float strength = 0.3;
uniform float cycles = 4.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + normal * grow;
	NORMAL = normal;
}

void fragment() {
	float phase = dot(world_position, vec3(0.06, 0.85, 0.04)) - TIME * cycles;
	vec3 hue = clamp(abs(fract(phase + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	float facing = smoothstep(0.0, 0.5, abs(dot(NORMAL, VIEW)));
	ALBEDO = mix(vec3(1.0), hue, 0.65) * strength * facing;
}
