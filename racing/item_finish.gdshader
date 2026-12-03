shader_type spatial;

uniform vec4 tint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float roughness = 0.45;
uniform vec4 glow_ink : source_color = vec4(0.0);
uniform float glow_energy = 0.0;
uniform bool vertex_ink = false;
global uniform float retro_arcade_finish;

varying vec3 local_surface;
varying vec3 local_normal;

void vertex() {
	local_surface = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local_normal = NORMAL;
}

float pixel_enamel(vec2 uv) {
	vec2 cells = floor(uv);
	float tile = mod(cells.x + cells.y, 2.0);
	float spark = step(0.65, fract(dot(cells, vec2(0.231, 0.173))));
	float wear = tile * 0.20 + spark * 0.10 - 0.14;
	vec2 pixel_width = fwidth(uv);
	return wear * (1.0 - smoothstep(0.46, 1.2, max(pixel_width.x, pixel_width.y)));
}

void fragment() {
	vec3 base = tint.rgb * (vertex_ink ? COLOR.rgb : vec3(1.0));
	ALBEDO = base;
	METALLIC = metal;
	ROUGHNESS = roughness;
	EMISSION = glow_ink.rgb * glow_energy;
	if (retro_arcade_finish > 0.0) {
		vec3 tile_uv = local_surface * 14.0;
		vec3 face = pow(abs(normalize(local_normal)), vec3(4.0)) + 0.0001;
		face /= dot(face, vec3(1.0));
		float grain = dot(face, vec3(pixel_enamel(tile_uv.yz), pixel_enamel(tile_uv.xz),
			pixel_enamel(tile_uv.xy)));
		float luminance = dot(base, vec3(0.2126, 0.7152, 0.0722));
		vec3 enamel = max(vec3(0.0), mix(vec3(luminance), base, 1.18));
		ALBEDO = enamel * (1.07 + grain);
		ROUGHNESS = clamp(roughness - 0.05 + grain * 0.71, 0.16, 1.0);
		EMISSION += enamel * (0.07 + max(grain, 0.0));
	}
}
