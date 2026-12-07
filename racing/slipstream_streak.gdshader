shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

// One air strand of a slipstream wake: a thin pale ribbon sliding back along a
// streamline that bows out around the kart's flank. The instance transform mirrors
// the streamline to its side of the kart, scales how far out it runs and lifts it to
// its height. INSTANCE_CUSTOM holds the head's place along the kart, the strand
// length, its width and a wave phase, in shell units. COLOR.rgb scales the brightness
// and COLOR.a holds the opacity. A strand never draws thinner than min_pixels, so it
// still reads in a 640x360 view, and a widened strand fades to keep the same weight.
uniform float min_pixels = 1.25;
uniform vec3 tint : source_color = vec3(0.94, 0.97, 1.0);
// The streamline runs clearance out from the kart's centre line far ahead and
// behind, and bows bow further out around bow_center, over about bow_spread either way.
uniform float clearance = 0.72;
uniform float bow = 0.52;
uniform float bow_center = 0.1;
uniform float bow_spread = 1.3;
// A gentle rise and fall along the strand, so it reads as moving air.
uniform float wave = 0.04;
// Strands fade in from fade_front and out by fade_back along the kart.
uniform float fade_front = 2.4;
uniform float fade_back = -2.8;

varying vec4 strand_tint;
varying vec3 ribbon;

vec3 streamline(float z, float phase) {
	float d = (z - bow_center) / bow_spread;
	return vec3(clearance + bow * exp(-d * d), wave * sin(z * 2.2 + phase), z);
}

void vertex() {
	// The ribbon's z runs from -0.5 at the head to 0.5 at the tail, and its y across.
	float u = VERTEX.z + 0.5;
	float z = INSTANCE_CUSTOM.x + u * INSTANCE_CUSTOM.y;
	vec3 here = (MODELVIEW_MATRIX * vec4(streamline(z, INSTANCE_CUSTOM.w), 1.0)).xyz;
	vec3 ahead = (MODELVIEW_MATRIX * vec4(streamline(z + 0.05, INSTANCE_CUSTOM.w), 1.0)).xyz;
	vec3 along = ahead - here;
	along = length(along) > 0.000001 ? normalize(along) : vec3(0.0, 0.0, 1.0);
	// Widen across the view, so the strand faces this view's camera in split screen too.
	vec3 across = cross(along, here);
	across = length(across) > 0.000001 ? normalize(across) : vec3(1.0, 0.0, 0.0);
	// One pixel of this view spans this much view space at the strand's depth.
	float pixel = 2.0 * max(-here.z, 0.05) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	// Thickest through the middle of the strand, tapering toward both ends.
	float width = INSTANCE_CUSTOM.z * mix(0.4, 1.0, sin(PI * u));
	float drawn = max(width, min_pixels * pixel);
	strand_tint = vec4(COLOR.rgb, COLOR.a * width / drawn);
	ribbon = vec3(VERTEX.y * 2.0, u, (1.0 - smoothstep(fade_front - 0.8, fade_front, z)) * smoothstep(fade_back, fade_back + 0.8, z));
	VERTEX = here + across * (VERTEX.y * drawn);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float body = 1.0 - smoothstep(0.3, 1.0, abs(ribbon.x));
	// A soft cap at the head and a longer fade back along the tail.
	float ends = smoothstep(0.0, 0.15, ribbon.y) * (1.0 - smoothstep(0.55, 1.0, ribbon.y));
	ALBEDO = tint * strand_tint.rgb;
	ALPHA = clamp(strand_tint.a * body * ends * ribbon.z, 0.0, 1.0);
}
