shader_type spatial;
// Floor inlays for the campus interiors: rugs, terrazzo bands, medallions and
// brass lines laid a few millimetres above the room floor. The vertex color is
// the paint and its alpha the finish: 0 rug pile, 0.5 terrazzo, 1 brass.

varying vec3 world_position;

float speckle(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float roughness = 0.5;
	float metallic = 0.0;
	if (COLOR.a > 0.75) {
		metallic = 0.7;
		roughness = 0.33;
	} else if (COLOR.a > 0.25) {
		vec2 chip = world_position.xz * 150.0;
		float grain = speckle(floor(chip));
		float sharpness = 1.0 - smoothstep(0.35, 1.2, length(fwidth(chip)));
		paint = mix(paint, paint * 1.7 + vec3(0.04), step(0.85, grain) * sharpness * 0.55);
		roughness = 0.4;
	} else {
		float pile = speckle(floor(world_position.xz * 85.0));
		float sharpness = 1.0 - smoothstep(0.35, 1.2, length(fwidth(world_position.xz * 85.0)));
		paint *= 0.93 + 0.12 * pile * sharpness;
		roughness = 0.97;
	}
	ALBEDO = paint;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
