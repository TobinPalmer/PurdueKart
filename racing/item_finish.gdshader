shader_type spatial;

uniform vec4 tint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float roughness = 0.45;
uniform vec4 glow_ink : source_color = vec4(0.0);
uniform float glow_energy = 0.0;
uniform bool vertex_ink = false;
// Item props: vertex alpha picks the finish
// (1.0 gloss, 0.9 lit gloss, 0.8 satin, 0.6 matte, 0.4 gold metal, 0.2 glow).
uniform bool vertex_finish = false;
uniform float rim_light = 0.0;
// The least a prop glows of its own colour. Small props that must read at a glance set it.
uniform float self_light = 0.0;
// Wing props swing about the mesh's local Z axis through the origin.
uniform float flap_rate = 0.0;
uniform float flap_angle = 0.0;
global uniform float retro_arcade_finish;

varying vec3 local_surface;
varying vec3 local_normal;

void vertex() {
	if (flap_rate > 0.0) {
		float swing = flap_angle * sin(TIME * flap_rate * TAU);
		mat2 turn = mat2(vec2(cos(swing), sin(swing)), vec2(-sin(swing), cos(swing)));
		VERTEX.xy = turn * VERTEX.xy;
		NORMAL.xy = turn * NORMAL.xy;
	}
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
	float rough = roughness;
	float metallic = metal;
	vec3 glow = glow_ink.rgb * glow_energy;
	float glowing = 0.0;
	if (vertex_finish) {
		float code = COLOR.a;
		glowing = 1.0 - step(0.3, code);
		float gold = step(0.3, code) * (1.0 - step(0.5, code));
		float matte = step(0.5, code) * (1.0 - step(0.7, code));
		float satin = step(0.7, code) * (1.0 - step(0.85, code));
		float lit = step(0.85, code) * (1.0 - step(0.95, code));
		float gloss = step(0.95, code);
		rough = gloss * 0.2 + lit * 0.18 + satin * 0.3 + matte * 0.62 + gold * 0.24 + glowing * 0.5;
		// Cartoon gold: metal enough that the sky it reflects is tinted gold, with a little glow of its own to
		// keep it bright under a dim sky without washing the body out to cream.
		metallic = gold * 0.8;
		SPECULAR = 0.6;
		// Lit and glow parts read as lit from inside.
		glow += base * (gold * 0.15 + lit * 0.6 + glowing * 1.35);
	}
	glow = max(glow, base * self_light);
	// A rim light outlines the shape. Parts that glow from inside need none.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	glow += mix(base, vec3(1.0), 0.3) * rim_light * pow(1.0 - facing, 3.0) * (1.0 - glowing);
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = rough;
	EMISSION = glow;
	if (retro_arcade_finish > 0.0) {
		vec3 tile_uv = local_surface * 14.0;
		vec3 face = pow(abs(normalize(local_normal)), vec3(4.0)) + 0.0001;
		face /= dot(face, vec3(1.0));
		float grain = dot(face, vec3(pixel_enamel(tile_uv.yz), pixel_enamel(tile_uv.xz),
			pixel_enamel(tile_uv.xy)));
		float luminance = dot(base, vec3(0.2126, 0.7152, 0.0722));
		vec3 enamel = max(vec3(0.0), mix(vec3(luminance), base, 1.18));
		ALBEDO = enamel * (1.07 + grain);
		ROUGHNESS = clamp(rough - 0.05 + grain * 0.71, 0.16, 1.0);
		EMISSION += enamel * (0.07 + max(grain, 0.0));
	}
}
