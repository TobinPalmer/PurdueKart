extends RefCounted

# Use a sky shader so the same cloud layer stays continuous across all race cameras.
const SKY_SHADER := """
shader_type sky;

uniform bool linear_sky = false;
uniform vec3 zenith_color;
uniform vec3 horizon_color;
uniform vec3 sunward_color;
uniform vec3 cloud_sun_color;
uniform vec3 sun_glow_color;
global uniform float cloud_time;

float hash(vec2 p) {
	uvec2 cell = uvec2(ivec2(p));
	uint value = cell.x * 1237011649u + cell.y * 1402946737u;
	value = (value ^ (value >> 16u)) * 2246822519u;
	value = (value ^ (value >> 13u)) * 3266489917u;
	return float(value ^ (value >> 16u)) * (1.0 / 4294967296.0);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), blend.x), blend.y);
}

float cloud_field(vec2 p) {
	return noise(p) * 0.58 + noise(p * 2.04) * 0.26
		+ noise(p * 4.13) * 0.11 + noise(p * 8.34) * 0.05;
}

void sky() {
	float elevation = max(0.0, EYEDIR.y);
	vec3 gradient = mix(horizon_color, zenith_color, pow(elevation, 0.52));
	float sunward = max(0.0, dot(EYEDIR, LIGHT0_DIRECTION));
	gradient = mix(gradient, sunward_color, pow(sunward, 6.0) * 0.48);
	if (!AT_CUBEMAP_PASS && EYEDIR.y > 0.005) {
		vec2 p = EYEDIR.xz / (0.18 + elevation) * 4.1;
		p = p * vec2(1.0, 1.65) + vec2(cloud_time * 0.025, -cloud_time * 0.003);
		float cloud = cloud_field(p);
		float cover = smoothstep(0.50, 0.64, cloud) * smoothstep(0.014, 0.22, elevation);
		float lit = smoothstep(0.46, 0.71, cloud_field(p - vec2(0.15, 0.22)));
		vec3 cloud_color = mix(vec3(0.48, 0.60, 0.74), vec3(0.96, 0.96, 0.91), lit);
		cloud_color = mix(cloud_color, cloud_sun_color, pow(sunward, 4.0) * 0.38);
		gradient = mix(gradient, cloud_color, cover * 0.94);
	}
	float disc = smoothstep(0.9996, 0.99985, sunward);
	gradient += sun_glow_color * (pow(sunward, 60.0) * 0.19 + disc * 0.85);
	gradient = mix(gradient, vec3(0.53, 0.65, 0.67), smoothstep(0.0, 0.29, -EYEDIR.y));
	COLOR = linear_sky ? pow((gradient + vec3(0.055)) / 1.055, vec3(2.4)) : gradient;
}
"""

var _sun: DirectionalLight3D
var _environment: Environment
var _sky_material: ShaderMaterial
var _forward_plus: bool


func setup(world: Node3D, sun: DirectionalLight3D, environment: Environment) -> void:
	_sun = sun
	_environment = environment
	var renderer := RenderingServer.get_current_rendering_method()
	_forward_plus = renderer == &"forward_plus"
	sun.light_energy = 0.77
	sun.shadow_enabled = true
	sun.shadow_bias = 0.075
	sun.shadow_normal_bias = 1.35
	sun.directional_shadow_fade_start = 0.72
	sun.directional_shadow_blend_splits = true
	var shader := Shader.new()
	shader.code = SKY_SHADER
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = shader
	_sky_material.set_shader_parameter("linear_sky", renderer != &"gl_compatibility")
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = _sky_material
	# Clouds only animate in the background. A shader global keeps the
	# high-quality reflection map cached while the cloud phase changes.
	RenderingServer.frame_pre_draw.connect(_update_cloud_time)
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy = 0.46
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.89
	environment.fog_enabled = true
	environment.fog_light_energy = 0.75
	environment.fog_sky_affect = 0.0
	if _forward_plus:
		_tune_forward_plus(sun, environment)
	world.get_world_3d().environment = environment


func set_course_lighting(course_index: int) -> void:
	var union := course_index == 1
	_sun.rotation_degrees = Vector3(-48 if union else -28, -48, 0)
	_sun.light_color = Color("#fff4e7") if union else Color("#ffe2c5")
	_environment.ambient_light_color = Color("#d6e2ef") if union else Color("#d4dce8")
	if _forward_plus:
		_environment.ambient_light_energy = 0.65 if union else 0.58
	_environment.fog_light_color = Color("#b4c6d7") if union else Color("#c5bcb4")
	_environment.fog_density = 0.0011 if union else 0.0018

	# The shader converts these sRGB values after blending on linear renderers.
	_sky_material.set_shader_parameter("zenith_color",
		Vector3(0.10, 0.37, 0.65) if union else Vector3(0.15, 0.34, 0.56))
	_sky_material.set_shader_parameter("horizon_color",
		Vector3(0.65, 0.79, 0.91) if union else Vector3(0.78, 0.79, 0.81))
	_sky_material.set_shader_parameter("sunward_color",
		Vector3(0.85, 0.91, 0.96) if union else Vector3(0.98, 0.79, 0.60))
	_sky_material.set_shader_parameter("cloud_sun_color",
		Vector3(0.99, 0.99, 0.96) if union else Vector3(1.02, 0.89, 0.73))
	_sky_material.set_shader_parameter("sun_glow_color",
		Vector3(0.75, 0.72, 0.67) if union else Vector3(0.91, 0.63, 0.36))


func _update_cloud_time() -> void:
	RenderingServer.global_shader_parameter_set(&"cloud_time", Time.get_ticks_usec() * 0.000001)


func _tune_forward_plus(sun: DirectionalLight3D, environment: Environment) -> void:
	sun.light_energy = 1.66
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.42
	environment.tonemap_exposure = 1.12
	environment.tonemap_white = 1.75
	environment.ssao_enabled = true
	environment.ssao_radius = 0.88
	environment.ssao_intensity = 1.25
	environment.ssao_detail = 0.55
	environment.ssao_light_affect = 0.09
	environment.ssao_ao_channel_affect = 0.25
	environment.ssil_radius = 2.3
	environment.ssil_intensity = 0.43
	environment.ssil_sharpness = 0.88
	environment.glow_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.glow_intensity = 0.13
	environment.glow_hdr_threshold = 1.45


func configure_view(view: SubViewport) -> void:
	view.msaa_3d = Viewport.MSAA_2X
	# Count the view containers after the race has added all of them.
	view.ready.connect(_configure_view_quality.bind(view), CONNECT_DEFERRED | CONNECT_ONE_SHOT)


func _configure_view_quality(view: SubViewport) -> void:
	if not view.is_inside_tree():
		return
	var split := view.get_parent().get_parent().get_child_count() > 1
	_sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if split
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	_sun.directional_shadow_max_distance = 95.0 if split else 115.0
	_sun.directional_shadow_split_1 = 0.135 if split else 0.09
	if _forward_plus:
		# Each viewport renders its own shadows and screen-space lighting.
		# Keep near-field occlusion in split-screen and reserve PCSS and SSIL for one view.
		_sun.light_angular_distance = 0.0 if split else 0.53
		_environment.ssil_enabled = not split


func follow(camera: Camera3D, kart_position: Vector3, heading: float, speed: float,
		boost_time: float, drifting: bool, delta: float) -> void:
	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var pace := clampf(absf(speed) / 39.0, 0.0, 1.0)
	var boost := clampf(boost_time * 5.0, 0.0, 1.0)
	var distance := 6.4 + pace * 0.5 + boost * 1.0
	var height := 3.18 + pace * 0.20
	var target := kart_position - forward * distance + Vector3.UP * height
	var ahead_of_kart := (camera.position - kart_position).dot(forward) > 0.0
	var snap := ahead_of_kart or delta >= 0.5 or camera.position.distance_squared_to(target) > 235.0
	var blend := 1.0 if snap else 1.0 - exp(-11.0 * delta)
	camera.position = camera.position.lerp(target, blend)
	var aim := kart_position + Vector3.UP * 1.50 + forward * (6.0 + pace * 2.1)
	var lateral := (camera.position - target).dot(forward.cross(Vector3.UP))
	var bank := clampf(lateral * (0.024 if drifting else 0.009), -0.045, 0.045)
	camera.look_at(aim, Vector3.UP.rotated(forward, bank))
	camera.fov = lerpf(camera.fov, 63.0 + pace * 11.0 + boost * 7.0,
		1.0 if snap else 1.0 - exp(-6.0 * delta))
