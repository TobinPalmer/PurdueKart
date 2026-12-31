extends RefCounted

const CourseRoute := preload("res://map/course_route.gd")

enum Quality { PERFORMANCE, BALANCED, HIGH, ULTRA, KYLE, RETRO }

const RETRO_SHADER := preload("res://race_day/retro_arcade.gdshader")
const RetroRayContacts := preload("res://race_day/retro_ray_contacts.gd")
const SpeedLines := preload("res://racing/speed_lines.gd")

const PIXEL_VIEW_SIZE := Vector2(640, 360)
## 3D resolution in a browser or on a phone, whose dense screen hides the difference.
const COMPACT_3D_SCALE := 0.74
const SPLIT_3D_SCALE := 0.82

const DAYLIGHT_PANORAMA := "res://art/lighting/kloofendal-daylight.hdr"
const PANORAMA_SUN_AZIMUTH := TAU * 0.594727
const PANORAMA_SUN_ELEVATION := -90.0 + 180.0 * 0.233398
const CAMERA_CLEARANCE := 0.28

# Use a sky shader so the same cloud layer stays continuous across all race cameras.
const SKY_SHADER := """
shader_type sky;

uniform bool linear_sky = false;
uniform bool simple_sky = false;
uniform bool reflect_clouds = false;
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
	if (!simple_sky && (!AT_CUBEMAP_PASS || reflect_clouds) && EYEDIR.y > 0.005) {
		vec2 p = EYEDIR.xz / (0.18 + elevation) * 4.1;
		vec2 drift = AT_CUBEMAP_PASS ? vec2(0.0) : vec2(cloud_time * 0.025, -cloud_time * 0.003);
		p = p * vec2(1.0, 1.65) + drift;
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

var _world: Node3D
var _sun: DirectionalLight3D
var _environment: Environment
var _sky_material: ShaderMaterial
var _panorama_material: PanoramaSkyMaterial
var _retro_material: ShaderMaterial
var _retro_contacts: RetroRayContacts
var _retro_compositor: Compositor
var _forward_plus: bool
var _compatibility: bool
var _quality: int = Quality.BALANCED
var _features: Dictionary = {}
var _world_quality := -1
var _world_split := false
var _union := false
var _course_style := 0
const UNION_DUSK := 5
const COURSE_LIGHT := [
	[Color("#b3ced2"), Color("#a8c3c8"), Color("#fff0d2"), Vector3(0.13, 0.35, 0.51), Vector3(0.67, 0.82, 0.83), 0.85],
	[Color("#dfc6b3"), Color("#bba394"), Color("#ffd0a0"), Vector3(0.20, 0.26, 0.37), Vector3(0.86, 0.66, 0.53), 0.76],
	[Color("#cfd8ee"), Color("#c3b8bd"), Color("#ffe2b0"), Vector3(0.17, 0.32, 0.55), Vector3(0.81, 0.70, 0.59), 0.89],
	[Color("#bdd1f4"), Color("#a3a7c8"), Color("#ffd1a2"), Vector3(0.09, 0.16, 0.39), Vector3(0.84, 0.57, 0.55), 0.76],
]
var _registered_views: Array[WeakRef] = []
var _view_refresh_pending := false
var _camera_query := PhysicsShapeQueryParameters3D.new()
var _cloud_time_last := -INF
const CLOUD_UPDATE_INTERVAL := 1.0 / 30.0


func _init() -> void:
	var probe := SphereShape3D.new()
	probe.radius = CAMERA_CLEARANCE * CourseRoute.WORLD_SCALE
	_camera_query.shape = probe


func setup(world: Node3D, sun: DirectionalLight3D, environment: Environment) -> void:
	_world = world
	_sun = sun
	_environment = environment
	var renderer := RenderingServer.get_current_rendering_method()
	_forward_plus = renderer == &"forward_plus"
	_compatibility = renderer == &"gl_compatibility"
	_features = get_feature_defaults(_quality)
	sun.directional_shadow_fade_start = 0.72
	sun.directional_shadow_blend_splits = true
	var shader := Shader.new()
	shader.code = SKY_SHADER
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = shader
	_retro_material = ShaderMaterial.new()
	_retro_material.shader = RETRO_SHADER
	if RetroRayContacts.is_supported():
		_retro_contacts = RetroRayContacts.new()
		_retro_contacts.enabled = false
		_retro_compositor = Compositor.new()
		_retro_compositor.compositor_effects = [_retro_contacts]
	_sky_material.set_shader_parameter("linear_sky", not _compatibility)
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = _sky_material
	# Clouds only animate in the background. A shader global keeps the
	# high-quality reflection map cached while the cloud phase changes.
	RenderingServer.frame_pre_draw.connect(_update_cloud_time)
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.fog_light_energy = 0.75
	environment.fog_sky_affect = 0.0
	environment.sdfgi_cascades = 4
	environment.sdfgi_min_cell_size = 0.28
	environment.sdfgi_use_occlusion = true
	environment.sdfgi_bounce_feedback = 0.36
	environment.sdfgi_read_sky_light = true
	environment.sdfgi_energy = 0.78
	environment.sdfgi_normal_bias = 1.0
	environment.volumetric_fog_length = 90.0
	environment.volumetric_fog_detail_spread = 2.3
	environment.volumetric_fog_anisotropy = 0.46
	environment.volumetric_fog_ambient_inject = 0.14
	environment.volumetric_fog_gi_inject = 0.28
	environment.volumetric_fog_temporal_reprojection_amount = 0.75
	environment.volumetric_fog_sky_affect = 0.0
	if _forward_plus:
		RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES)
	world.get_world_3d().environment = environment
	set_course_lighting(0)
	_apply_world_quality(false)


func set_course_lighting(course_index: int) -> void:
	var union := course_index == 1
	_union = union
	_course_style = course_index
	_environment.ambient_light_color = Color("#d6e2ef") if union else Color("#d4dce8")
	_environment.fog_light_color = Color("#b4c6d7") if union else Color("#c5bcb4")
	_environment.volumetric_fog_albedo = Color("#e3edf7") if union else Color("#f6ebdf")
	_environment.volumetric_fog_density = 0.0008 if union else 0.0012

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
	if _course_style >= 2 and _course_style - 2 < COURSE_LIGHT.size():
		var palette: Array = COURSE_LIGHT[_course_style - 2]
		_environment.ambient_light_color = palette[0]
		_environment.fog_light_color = palette[1]
		_environment.volumetric_fog_albedo = palette[0]
		_sky_material.set_shader_parameter("zenith_color", palette[3])
		_sky_material.set_shader_parameter("horizon_color", palette[4])
	_apply_daylight()


func _apply_daylight() -> void:
	var pixelated := _quality == Quality.KYLE
	var course_fog := 0.0011 if _union else (0.0018 if _course_style == 0 else 0.0013)
	_environment.fog_density = course_fog * (0.79 if _quality == Quality.RETRO else 1.0)
	if _features.photographic_sky and _panorama_material == null and ResourceLoader.exists(DAYLIGHT_PANORAMA):
		var panorama := load(DAYLIGHT_PANORAMA) as Texture2D
		if panorama != null:
			_panorama_material = PanoramaSkyMaterial.new()
			_panorama_material.panorama = panorama
	var photographic: bool = _features.photographic_sky and _panorama_material != null and _course_style != UNION_DUSK
	_sun.rotation_degrees = Vector3(PANORAMA_SUN_ELEVATION if photographic else (-48.0 if _union else -28.0), -48.0, 0.0)
	if _course_style == UNION_DUSK:
		_sun.rotation_degrees.x = -15.0
	elif _quality == Quality.RETRO:
		_sun.rotation_degrees = Vector3(-24.0, -64.0, 0.0)
	_sun.light_color = Color("#fff4e7") if _union else (Color("#ffead7") if photographic else Color("#ffe2c5"))
	_sun.light_energy = (1.66 if photographic else 1.62) if _forward_plus else (0.89 if photographic else 0.77)
	if _course_style >= 2 and _course_style - 2 < COURSE_LIGHT.size():
		_sun.light_color = COURSE_LIGHT[_course_style - 2][2]
		_sun.light_energy *= float(COURSE_LIGHT[_course_style - 2][5])
	if photographic:
		_panorama_material.energy_multiplier = 0.73 if _union else 0.67
		_environment.sky.sky_material = _panorama_material
		# The sky texture uses atan2(x, -z) for azimuth. Match its sun to the shadow direction.
		var sun_direction := _sun.basis.z
		var azimuth := fposmod(atan2(sun_direction.x, -sun_direction.z), TAU)
		_environment.sky_rotation = Vector3(0.0, PANORAMA_SUN_AZIMUTH - azimuth, 0.0)
	else:
		_environment.sky.sky_material = _sky_material
		_environment.sky_rotation = Vector3.ZERO
	_environment.ambient_light_sky_contribution = 0.7 if photographic else (0.5 if _quality == Quality.ULTRA else 0.42)
	if _quality == Quality.RETRO:
		_sun.light_color = _sun.light_color.lerp(Color("#ffc28b"), 0.34)
		_environment.ambient_light_energy = 0.52 if _forward_plus else 0.62
	elif pixelated:
		# A broad fill keeps the simplified surfaces readable without bounced lighting.
		_environment.ambient_light_energy = 0.75
	elif not _forward_plus:
		_environment.ambient_light_energy = 0.46
	elif photographic:
		_environment.ambient_light_energy = 0.52 if _union else 0.46
	elif _quality == Quality.ULTRA:
		_environment.ambient_light_energy = 0.60 if _union else 0.54
	else:
		_environment.ambient_light_energy = 0.65 if _union else 0.58


func _update_cloud_time() -> void:
	if _quality == Quality.KYLE:
		return
	var now := Time.get_ticks_usec() * 0.000001
	if now - _cloud_time_last < CLOUD_UPDATE_INTERVAL:
		return
	_cloud_time_last = now
	RenderingServer.global_shader_parameter_set(&"cloud_time", now)


## World-space distance from the camera to the nearest building edge.
func building_range() -> float:
	return scenery_range(_quality, _features.high_geometry)


static func scenery_range(quality: int, high_geometry: bool) -> float:
	if not high_geometry:
		return 75.0 if quality == Quality.KYLE else 115.0
	return [155.0, 190.0, 260.0, 340.0, 75.0, 175.0][quality]


func get_feature_defaults(quality: int) -> Dictionary:
	var pixelated := quality == Quality.KYLE
	var performance := quality == Quality.PERFORMANCE or pixelated
	var ultra := quality == Quality.ULTRA
	var retro := quality == Quality.RETRO
	var low_cost := pixelated or (performance and OS.has_feature("web"))
	return {
		"shadows": not low_cost,
		"local_shadows": ultra or retro,
		"soft_shadows": not performance,
		"global_illumination": ultra or retro,
		"screen_indirect": not performance,
		"reflections": ultra or retro,
		"ambient_occlusion": not performance,
		"volumetric_fog": ultra or retro,
		"distance_haze": true,
		"glow": not performance,
		"photographic_sky": ultra,
		"photo_materials": quality in [Quality.HIGH, Quality.ULTRA],
		"temporal_aa": ultra,
		"spatial_aa": not low_cost,
		"film_tonemap": not pixelated,
		"anisotropy": not pixelated and not retro,
		"full_resolution": not performance and not retro,
		"high_geometry": not performance,
	}


func supports_feature(key: String) -> bool:
	match key:
		"ray_traced_contacts":
			return _retro_contacts != null
		"soft_shadows", "global_illumination", "screen_indirect", "volumetric_fog", "temporal_aa":
			return _forward_plus
		"ambient_occlusion":
			return _forward_plus or _compatibility
		"photographic_sky":
			return ResourceLoader.exists(DAYLIGHT_PANORAMA)
		_:
			return _features.has(key)


func set_quality(value: int, views: Array[Camera3D], overrides: Dictionary = {}) -> void:
	_quality = clampi(value, Quality.PERFORMANCE, Quality.RETRO)
	var features := get_feature_defaults(_quality)
	for key in features:
		if _quality != Quality.KYLE and overrides.get(key) is bool:
			features[key] = overrides[key]
	if _features != features:
		_features = features
		_world_quality = -1
	var active: Array[SubViewport] = []
	for camera in views:
		if is_instance_valid(camera) and camera.is_inside_tree():
			var view := camera.get_viewport() as SubViewport
			if view != null:
				active.append(view)
	_apply_quality(active)


func configure_camera(camera: Camera3D) -> void:
	if _retro_compositor != null:
		camera.compositor = _retro_compositor


func update_retro_racers(karts: Array) -> void:
	if _retro_contacts == null or not _retro_contacts.enabled:
		return
	var transforms: Array[Transform3D] = []
	for kart: Node3D in karts:
		transforms.append(kart.global_transform)
	_retro_contacts.set_karts(transforms)


# A kart close to a view's camera fades out of that view between NEAR_FADE_FAR and
# NEAR_FADE_NEAR, so a chase or finish camera brushing past a rival never fills the
# frame with its shell. Distances run from the lens to the nearest point of KART_BOX,
# the shell-space bounds of every chassis with its driver, not to the kart's origin.
const NEAR_FADE_FAR := 2.2
const NEAR_FADE_NEAR := 1.2
const KART_BOX := AABB(Vector3(-0.96, 0.0, -1.36), Vector3(1.92, 1.78, 2.94))
# Transparency is shared by every view. While another view sees the kart from further
# off, the near view hides it on a render layer of its own instead, from NEAR_HIDE until
# it is back past NEAR_FADE_FAR, so one player's camera never thins a kart out of the
# other player's view. A mesh on some of ONLY_VIEW_LAYERS draws in those views alone, and one on
# NO_VIEW_LAYER in no view, though it still casts its shadow.
const NEAR_HIDE := 1.7
const ONLY_VIEW_LAYERS: Array[int] = [1 << 18, 1 << 19, 1 << 15, 1 << 16]
const NO_VIEW_LAYER := 1 << 17
const VIEW_CULL_MASK := 0xFFFFF
# Once a view has seen a faded kart, its bounding sphere must clear the frustum by this
# much more before the view stops counting it, so a kart on the edge of one view does
# not flip how the other view draws it from frame to frame.
const SEEN_SLACK := 1.2
const SEEN_PAD := 0.3

# Karts the fade has touched, by instance id: the views hiding and seeing each, and the
# layers and transparency each of its meshes had before, by mesh instance id.
var _near_karts := {}


## Fades karts out of each view whose camera comes near them. `followed[v]` is the
## index in `karts` of the kart view `v` follows, which never fades from that view.
## Call once a frame after the cameras move; restore_near_karts() undoes it all.
func fade_near_karts(karts: Array, cameras: Array[Camera3D], followed: PackedInt32Array) -> void:
	var views := mini(cameras.size(), ONLY_VIEW_LAYERS.size())
	var eyes := PackedVector3Array()
	var frustums: Array = []
	for v in views:
		var camera := cameras[v]
		var ready := is_instance_valid(camera) and camera.is_inside_tree()
		if ready:
			var mask := VIEW_CULL_MASK & ~NO_VIEW_LAYER
			for other in ONLY_VIEW_LAYERS.size():
				if other != v:
					mask &= ~ONLY_VIEW_LAYERS[other]
			if camera.cull_mask != mask:
				camera.cull_mask = mask
		eyes.append(camera.global_position if ready else Vector3.INF)
		frustums.append(camera.get_frustum() if ready else [])
	var kept := {}
	var none: Array[bool] = [false, false, false, false]
	for k in karts.size():
		if not is_instance_valid(karts[k]):
			continue
		var kart := karts[k] as Node3D
		if kart == null or not kart.is_inside_tree():
			continue
		var id := kart.get_instance_id()
		var entry: Dictionary = _near_karts.get(id, {})
		var was_hidden: Array = entry.get(&"hidden", none)
		var was_seen: Array = entry.get(&"seen", none)
		var shell := kart.get(&"_shell") as Node3D
		var box := (shell if shell != null else kart).global_transform
		var to_box := box.affine_inverse()
		var center := box * KART_BOX.get_center()
		var radius := KART_BOX.size.length() * 0.5 * box.basis.get_scale().abs().x
		var near: Array[float] = [INF, INF, INF, INF]
		var shown: Array[float] = [1.0, 1.0, 1.0, 1.0]
		var sees: Array[bool] = [false, false, false, false]
		var hidden: Array[bool] = [false, false, false, false]
		for v in views:
			if not eyes[v].is_finite():
				continue
			if v < followed.size() and followed[v] == k:
				sees[v] = true
				continue
			near[v] = eyes[v].distance_to(box * (to_box * eyes[v]).clamp(KART_BOX.position, KART_BOX.end))
			shown[v] = smoothstep(NEAR_FADE_NEAR, NEAR_FADE_FAR, near[v])
			sees[v] = _in_frustum(frustums[v], center, radius * SEEN_SLACK + SEEN_PAD if was_seen[v] else radius)
			# A view that hid the kart keeps it hidden until it is clear again.
			hidden[v] = was_hidden[v] and near[v] < NEAR_FADE_FAR
		# The shared opacity serves the view that sees the kart best, and a view that
		# wants it fainter than that hides it instead. A kart no view sees takes the
		# faintest opacity any view wants.
		var opacity := -1.0
		var faintest := 1.0
		for v in views:
			if not hidden[v]:
				faintest = minf(faintest, shown[v])
				if sees[v]:
					opacity = maxf(opacity, shown[v])
		if opacity < 0.0:
			opacity = faintest
		if not _forward_plus:
			# Only Forward+ draws GeometryInstance3D.transparency; elsewhere views hide it.
			opacity = 1.0
		for v in views:
			if not hidden[v] and sees[v] and shown[v] < opacity and near[v] < NEAR_HIDE:
				hidden[v] = true
		var hides := hidden.count(true)
		var layer := 0
		if opacity <= 0.0 or (views > 0 and hides >= views):
			# Gone from every view: taken off their layers rather than drawn invisible.
			layer = NO_VIEW_LAYER
			opacity = 1.0
		elif hides > 0:
			for v in views:
				if not hidden[v]:
					layer |= ONLY_VIEW_LAYERS[v]
		if layer == 0 and opacity >= 1.0:
			if not entry.is_empty():
				_restore_near_kart(entry)
				_near_karts.erase(id)
			continue
		if entry.is_empty():
			entry = {&"meshes": {}}
			_near_karts[id] = entry
		# Only a view's own hide sticks; a kart that faded to nothing fades back in.
		entry[&"hidden"] = hidden
		entry[&"seen"] = sees
		_fade_near_kart(entry, kart, layer, 1.0 - opacity)
		kept[id] = true
	for id in _near_karts.keys():
		if not kept.has(id):
			_restore_near_kart(_near_karts[id])
			_near_karts.erase(id)


## Puts every kart the near-camera fade touched back as it was.
func restore_near_karts() -> void:
	for entry: Dictionary in _near_karts.values():
		_restore_near_kart(entry)
	_near_karts.clear()


func _fade_near_kart(entry: Dictionary, kart: Node3D, layer: int, transparency: float) -> void:
	var meshes: Dictionary = entry[&"meshes"]
	var current := {}
	var found: Array[GeometryInstance3D] = []
	for mesh in _kart_meshes(kart, found):
		var id := mesh.get_instance_id()
		current[id] = true
		if not meshes.has(id):
			meshes[id] = [mesh, mesh.layers, mesh.transparency]
		var original: Array = meshes[id]
		var layers: int = original[1] if layer == 0 else layer
		if mesh.layers != layers:
			mesh.layers = layers
		var faded := maxf(original[2], transparency)
		if mesh.transparency != faded:
			mesh.transparency = faded
	# Parts that left the kart, such as a thrown item, go back to how they were.
	for id in meshes.keys():
		if not current.has(id):
			_restore_mesh(meshes[id])
			meshes.erase(id)


func _restore_near_kart(entry: Dictionary) -> void:
	var meshes: Dictionary = entry[&"meshes"]
	for original: Array in meshes.values():
		_restore_mesh(original)
	meshes.clear()


func _restore_mesh(original: Array) -> void:
	if is_instance_valid(original[0]):
		var mesh := original[0] as GeometryInstance3D
		mesh.layers = original[1]
		mesh.transparency = original[2]


# Every GeometryInstance3D on the kart, leaving out top-level effects such as its skid
# marks and sparks, which lie along the road rather than on the kart.
func _kart_meshes(node: Node, found: Array[GeometryInstance3D]) -> Array[GeometryInstance3D]:
	for child in node.get_children():
		if child is Node3D and (child as Node3D).top_level:
			continue
		if child is GeometryInstance3D:
			found.append(child)
		_kart_meshes(child, found)
	return found


static func _in_frustum(planes: Array, center: Vector3, radius: float) -> bool:
	for plane: Plane in planes:
		if plane.distance_to(center) > radius:
			return false
	return true


func configure_view(view: SubViewport) -> void:
	_registered_views.append(weakref(view))
	if view.is_node_ready():
		_queue_view_refresh()
	else:
		view.ready.connect(_queue_view_refresh, CONNECT_ONE_SHOT)


func _queue_view_refresh() -> void:
	if not _view_refresh_pending:
		_view_refresh_pending = true
		_refresh_views.call_deferred()


func _refresh_views() -> void:
	_view_refresh_pending = false
	var active: Array[SubViewport] = []
	for index in range(_registered_views.size() - 1, -1, -1):
		var view := _registered_views[index].get_ref() as SubViewport
		if view == null or view.is_queued_for_deletion():
			_registered_views.remove_at(index)
		elif view.is_inside_tree():
			active.append(view)
	# Both split-screen views share the environment. Apply it once, after the
	# race has mounted every view.
	_apply_quality(active)


func _apply_quality(views: Array[SubViewport]) -> void:
	var split := views.size() > 1
	if _world_quality != _quality or _world_split != split:
		_apply_world_quality(split)
	for node in _world.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		light.shadow_enabled = _features.local_shadows
		light.light_size = 0.20 if _forward_plus and _features.soft_shadows else 0.0
		# Retain fixtures at a distance while reserving shadow maps for nearby lights.
		light.distance_fade_enabled = _features.local_shadows
		light.distance_fade_begin = 85.0
		light.distance_fade_shadow = 28.0
		light.distance_fade_length = 12.0
	for view in views:
		_apply_view_quality(view, split)


func _apply_view_quality(view: SubViewport, split: bool) -> void:
	var container := view.get_parent() as SubViewportContainer
	if container != null:
		_apply_view_output(container)
		var resize := _apply_view_output.bind(container)
		if not container.resized.is_connected(resize):
			container.resized.connect(resize)
	var performance := _quality == Quality.PERFORMANCE
	# WebGL, phones and split-screen strain the GPU most with 3D pixels. Keep
	# the UI at native resolution and lower only the 3D render target in those modes.
	# KYLE and RETRO already have their own pixel-budget path below.
	var compact_budget := (OS.has_feature("web") or OS.has_feature("mobile")) and _quality not in [Quality.KYLE, Quality.RETRO]
	var split_budget := split and _quality in [Quality.BALANCED, Quality.HIGH]
	var scaled: bool = (not _features.full_resolution or compact_budget or split_budget) \
		and _quality not in [Quality.KYLE, Quality.RETRO]
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scaled and _forward_plus else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = COMPACT_3D_SCALE if compact_budget else (SPLIT_3D_SCALE if split_budget else (0.8 if scaled else 1.0))
	view.positional_shadow_atlas_size = (2048 if split else 4096) if _features.local_shadows else 0
	view.fsr_sharpness = 0.7
	view.use_taa = _features.temporal_aa and _forward_plus
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.msaa_3d = Viewport.MSAA_DISABLED
	if _features.spatial_aa:
		if performance and _forward_plus:
			view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		elif _quality in [Quality.HIGH, Quality.ULTRA] and not split and not view.use_taa:
			view.msaa_3d = Viewport.MSAA_4X
		else:
			view.msaa_3d = Viewport.MSAA_2X
	view.anisotropic_filtering_level = [
		Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X, Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_8X,
	][_quality] if _features.anisotropy else Viewport.ANISOTROPY_DISABLED
	view.mesh_lod_threshold = 2.4 if _quality == Quality.KYLE else 1.55
	if _features.high_geometry:
		view.mesh_lod_threshold = [1.0, 1.0, 0.78, 0.0, 2.4, 0.74][_quality]


func _apply_view_output(container: SubViewportContainer) -> void:
	var pixelated := _quality == Quality.KYLE or (_quality == Quality.RETRO and not bool(_features.full_resolution))
	container.material = _retro_material if _quality == Quality.RETRO else null
	var size := container.get_viewport_rect().size
	var ratio := maxf(size.x / PIXEL_VIEW_SIZE.x, size.y / PIXEL_VIEW_SIZE.y)
	container.stretch_shrink = maxi(2, ceili(ratio)) if pixelated else 1
	container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixelated else CanvasItem.TEXTURE_FILTER_PARENT_NODE


func _apply_world_quality(split: bool) -> void:
	_world_quality = _quality
	_world_split = split
	var pixelated := _quality == Quality.KYLE
	var performance := _quality == Quality.PERFORMANCE or pixelated
	var retro := _quality == Quality.RETRO
	if _retro_contacts != null:
		_retro_contacts.enabled = retro and _features.shadows
		if not _retro_contacts.enabled:
			_retro_contacts.set_karts([])
	var high := _quality in [Quality.HIGH, Quality.ULTRA, Quality.RETRO]
	var ultra := _quality == Quality.ULTRA
	var photo_detail := (1.0 if ultra else 0.65) if _features.photo_materials else 0.0
	RenderingServer.global_shader_parameter_set(&"campus_photo_quality", photo_detail)
	RenderingServer.global_shader_parameter_set(&"retro_arcade_finish", 1.0 if retro else 0.0)
	_sky_material.set_shader_parameter("simple_sky", pixelated)
	_sky_material.set_shader_parameter("reflect_clouds", high and _features.reflections)
	_environment.sky.radiance_size = Sky.RADIANCE_SIZE_256 if ultra else (Sky.RADIANCE_SIZE_128 if high else Sky.RADIANCE_SIZE_64)
	_apply_daylight()

	var near_shadows := split or performance
	_sun.shadow_enabled = _features.shadows
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if near_shadows else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var shadow_ranges := [62.0, 95.0, 110.0, 130.0] if split else [78.0, 115.0, 140.0, 170.0]
	_sun.directional_shadow_max_distance = shadow_ranges[Quality.HIGH if retro else (Quality.PERFORMANCE if pixelated else _quality)]
	_sun.directional_shadow_split_1 = 0.17 if split else (0.135 if performance else 0.075)
	_sun.shadow_bias = 0.035 if high else 0.055
	_sun.shadow_normal_bias = 0.65 if high else 0.94
	var soft_shadows: bool = _forward_plus and _features.soft_shadows
	# The shared low-cost filter still softens shadows without PCSS in split-screen.
	_sun.light_angular_distance = 0.53 if soft_shadows and not split else 0.0
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if _forward_plus and not pixelated else Environment.AMBIENT_SOURCE_COLOR
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if _features.reflections else Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.tonemap_exposure = 1.0
	if _features.film_tonemap:
		_environment.tonemap_mode = Environment.TONE_MAPPER_AGX if ultra or retro else Environment.TONE_MAPPER_FILMIC
		_environment.tonemap_exposure = (1.08 if ultra else 1.05) if _forward_plus else 0.89
	if retro and _forward_plus:
		_environment.tonemap_exposure = 1.14
	_environment.tonemap_white = 1.75 if _forward_plus else 1.0
	_environment.tonemap_agx_white = 8.0
	_environment.tonemap_agx_contrast = 1.08

	_environment.fog_enabled = _features.distance_haze
	_environment.fog_sun_scatter = 0.16 if retro else (0.12 if ultra else 0.0)
	_environment.volumetric_fog_enabled = _forward_plus and _features.volumetric_fog
	_environment.sdfgi_enabled = _forward_plus and _features.global_illumination
	_environment.ssao_enabled = supports_feature("ambient_occlusion") and _features.ambient_occlusion
	_environment.ssao_radius = 0.88 if ultra else 0.68
	_environment.ssao_intensity = 1.42 if ultra else 1.22
	_environment.ssao_detail = 0.72 if ultra else 0.55
	_environment.ssao_light_affect = 0.0 if ultra else 0.09
	_environment.ssao_ao_channel_affect = 0.25
	_environment.ssil_enabled = _forward_plus and _features.screen_indirect
	_environment.ssil_radius = 2.85 if ultra else 2.3
	_environment.ssil_intensity = 0.57 if ultra else 0.43
	_environment.ssil_sharpness = 0.88
	_environment.ssr_enabled = _forward_plus and _features.reflections
	_environment.ssr_max_steps = 80 if (ultra or retro) and not split else 48
	# Blend long screen-space rays toward the cached sky to soften camera-dependent changes.
	_environment.ssr_fade_out = 2.8
	_environment.ssr_depth_tolerance = 0.22
	_environment.glow_enabled = _features.glow
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_environment.glow_intensity = 0.20 if retro else (0.10 if ultra else 0.13)
	_environment.glow_hdr_threshold = 1.45
	if _forward_plus:
		var full_effect_buffers := ultra and not split
		RenderingServer.environment_set_sdfgi_ray_count(
			RenderingServer.ENV_SDFGI_RAY_COUNT_32 if split else RenderingServer.ENV_SDFGI_RAY_COUNT_64)
		var atlas_size := 2048 if performance else (8192 if ultra and not split else 4096)
		RenderingServer.directional_shadow_atlas_set_size(atlas_size if _features.shadows else 0, not high)
		var shadow_filter := RenderingServer.SHADOW_QUALITY_HARD
		if soft_shadows:
			shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_HIGH if full_effect_buffers else RenderingServer.SHADOW_QUALITY_SOFT_LOW
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow_filter)
		RenderingServer.positional_soft_shadow_filter_set_quality(shadow_filter)
		RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_HIGH if high else RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
			not full_effect_buffers, 0.5, 2, 45.0 if ultra else 50.0, 200.0 if ultra else 300.0)
		RenderingServer.environment_set_ssil_quality(
			RenderingServer.ENV_SSIL_QUALITY_HIGH if ultra else RenderingServer.ENV_SSIL_QUALITY_MEDIUM,
			not full_effect_buffers, 0.5, 4, 40.0 if ultra else 50.0, 160.0 if ultra else 300.0)


# Chase rig sizes are in course metres before WORLD_SCALE. The rig holds a fixed
# distance behind the kart and smooths yaw, height and lens, so the kart keeps the
# same size near the bottom of the view at any speed.
const CHASE_DISTANCE := 5.55
const CHASE_HEIGHT := 2.25
const CHASE_FOV := 50.0
const CHASE_PACE_FOV := 5.0
# Split panes are wide, so their lens is narrower and the rig sits farther back and lower.
const CHASE_SPLIT_DISTANCE := 6.4
const CHASE_SPLIT_HEIGHT := 1.95
const CHASE_SPLIT_LENS := 0.65
# The kart's rear tyres sit this far down the half-view below the centre (88% of the height).
const CHASE_BASE_LINE := 0.76
const CHASE_BASE_SETBACK := 0.8
# Underpasses keep the open-road framing. A full view pulls the rig in a little and
# widens the lens to hold the kart's size, split panes keep their rig, and the sweep
# in follow() keeps the camera under the ceiling.
const TUNNEL_REACH := 0.72
const TUNNEL_RISE := 0.84
const TUNNEL_LENS := 12.0
const TUNNEL_BASE_LINE := 0.7
# Union Run drops 5 m over 8 m into its underpass, steeper than the rig's sight line.
# In tunnels the rig keeps its distance along the kart's own track behind it, so it
# comes in over the drop and follows the kart down. It rides at least this share of
# its height above that track rather than sinking into the ramp, and high enough that
# its sight line down to CREST_SIGHT above the kart clears the track in between by
# CREST_CLEARANCE metres, so the crest never hides the kart.
const TUNNEL_TRACK_CLEARANCE := 0.4
const CREST_SIGHT := 0.3
const CREST_CLEARANCE := 0.15
# Past that crest the rig has to sit well above the kart, so follow() also reads the
# route ahead of the kart and starts rising above it early enough to make that height,
# by up to TUNNEL_CLIMB metres for each metre the kart travels. route_ahead() samples
# the route every TUNNEL_AHEAD_STEP metres for TUNNEL_AHEAD metres, far enough to rise
# to any height the drop needs from the open-road rig.
const TUNNEL_CLIMB := 0.2
const TUNNEL_AHEAD := 16.0
const TUNNEL_AHEAD_STEP := 0.5
# A solo pane comes in closer over the drop rather than climb that high: no further
# back than lets it see past the crest from TUNNEL_DROP_RISE times the open-road chase
# height above the kart. Split panes are too short to frame the kart from closer in.
# Either rig closes in by up to TUNNEL_PULL metres per metre the kart travels, starting
# early enough from the route ahead, and past the drop falls back and settles down by
# up to TUNNEL_SETTLE.
const TUNNEL_DROP_RISE := 1.25
const TUNNEL_PULL := 0.18
const TUNNEL_SETTLE := 0.13
# Metres of the kart's recent path kept for that, enough for the longest rig.
const TRAIL_LENGTH := 7.5
# Once a player crosses the line, finish_view() swings their camera round the kart to
# its front over FINISH_SWING seconds: FINISH_AHEAD in front and FINISH_SIDE to one
# side at FINISH_HEIGHT, looking at the driver's helmet (FINISH_LOOK_HEIGHT; split
# panes look a little lower so the wheels stay in the wide view). It then drifts
# round at FINISH_DRIFT rad/s and dollies in at FINISH_DOLLY m/s, each easing out
# before its limit, so it stays on the driver however long the results run.
const FINISH_SWING := 1.2
const FINISH_AHEAD := 3.4
const FINISH_SIDE := 1.0
const FINISH_HEIGHT := 1.05
const FINISH_LOOK_HEIGHT := 1.09
const FINISH_SPLIT_LOOK_HEIGHT := 0.78
const FINISH_FOV := 55.0
const FINISH_DRIFT := 0.096
const FINISH_DRIFT_LIMIT := 0.9
const FINISH_DOLLY := 0.12
const FINISH_DOLLY_LIMIT := 0.5
# Where the view goes while scenery blocks the front: angle from the kart's nose,
# distance and height, high over the nose at three quarters, looking down at the kart.
const FINISH_COVER := Vector3(0.7, 2.8, 2.3)
const FINISH_COVER_LOOK_HEIGHT := 0.6


## Starts the finish view on `camera` as its player's kart crosses the line. follow()
## then swings round to the front of the kart and stays there, through the results,
## until it follows a kart that has not finished: a new race, the menu or a spectator
## target.
func finish_view(camera: Camera3D) -> void:
	var rig: Dictionary = camera.get_meta(&"chase_rig", {})
	rig[&"finish"] = {&"time": 0.0}
	camera.set_meta(&"chase_rig", rig)


## The route ahead of `kart`, from route distance `progress`, that follow() reads in
## underpasses, moved across so it passes through the kart. The points sit at fixed
## distances along the route, so the crests they trace hold still from frame to frame.
func route_ahead(kart: Node3D, progress: float) -> PackedVector3Array:
	var shift: Vector3 = kart.position - kart.sample_route(progress)
	var points := PackedVector3Array()
	var at := (floorf(progress / TUNNEL_AHEAD_STEP) + 1.0) * TUNNEL_AHEAD_STEP
	while at <= progress + TUNNEL_AHEAD:
		points.append(kart.sample_route(at) + shift)
		at += TUNNEL_AHEAD_STEP
	return points


func follow(camera: Camera3D, kart_position: Vector3, heading: float, speed: float,
		boost_time: float, drifting: bool, delta: float, collision_mask: int, rear_view := false,
		tunnel_weight := 0.0, split := false, finished := false, ahead := PackedVector3Array()) -> void:
	var rig: Dictionary = camera.get_meta(&"chase_rig", {})
	var anchor: Vector3 = rig.get(&"anchor", kart_position)
	var snap := delta >= 0.5 or rig.is_empty() or anchor.distance_squared_to(kart_position) > 235.0
	var step := INF if snap else delta
	# Estimate the travel direction from motion so LAN guests get the same drift framing.
	var travel: float = rig.get(&"travel", heading)
	var moved := Vector2(kart_position.x - anchor.x, kart_position.z - anchor.z)
	var direction := atan2(moved.x, moved.y)
	if snap or moved.length_squared() < 0.0004 or absf(angle_difference(heading, direction)) > 1.0:
		direction = heading
	travel = lerp_angle(travel, direction, _approach(14.0, step))
	var drift_look := lerpf(rig.get(&"drift", 0.0), 1.0 if drifting and not rear_view else 0.0, _approach(4.0, step))
	var target_yaw := lerp_angle(heading, travel, 0.6 * drift_look) + (PI if rear_view else 0.0)
	var yaw := lerp_angle(rig.get(&"yaw", target_yaw), target_yaw, _approach(lerpf(8.5, 31.0, tunnel_weight), step))
	var pace := lerpf(rig.get(&"pace", 0.0), clampf(absf(speed) / 39.0, 0.0, 1.0), _approach(3.0, step))
	# Kick the lens on ignition, harder for longer boosts, and let it settle after the boost.
	var peak: float = rig.get(&"peak", 0.0)
	if boost_time > float(rig.get(&"boost", 0.0)) + 0.05 or (snap and boost_time > 0.0):
		peak = boost_time
	var kick_target := lerpf(5.0, 9.0, clampf((peak - 0.46) / 1.44, 0.0, 1.0)) if boost_time > 0.0 else 0.0
	var kick: float = rig.get(&"kick", 0.0)
	kick = lerpf(kick, kick_target, _approach(16.0 if kick_target > kick else 2.9, step))
	# The finish view runs from finish_view() for as long as the kart stays finished.
	var finish: Dictionary = rig.get(&"finish", {}) if finished else {}
	var look := Vector3(sin(yaw), 0.0, cos(yaw))
	# Split panes keep their open-road rig and lens in underpasses too.
	var reframe := 0.0 if split else tunnel_weight
	var distance := ((CHASE_SPLIT_DISTANCE if split else CHASE_DISTANCE)
		* lerpf(1.0, TUNNEL_REACH, reframe) + 0.35 * kick / 9.0) * CourseRoute.WORLD_SCALE
	var height := (CHASE_SPLIT_HEIGHT if split else CHASE_HEIGHT) \
		* lerpf(1.0, TUNNEL_RISE, reframe) * CourseRoute.WORLD_SCALE
	# Carry the rig with the kart through the underpass grade so height damping cannot
	# leave it above the descending road and outside the tunnel mouth.
	var rig_y: float = rig.get(&"y", kart_position.y + height) + (kart_position.y - anchor.y) * tunnel_weight
	rig_y = lerpf(rig_y, kart_position.y + height, _approach(lerpf(9.0, 31.0, tunnel_weight), step))
	var pivot := kart_position + Vector3.UP * (lerpf(1.5, 2.0, tunnel_weight) * CourseRoute.WORLD_SCALE)
	var trail := _trail_push(PackedVector3Array() if snap else rig.get(&"trail", PackedVector3Array()), kart_position)
	var tunnel := tunnel_weight > 0.0 and not rear_view
	var reach := distance
	var near := INF
	var lift := -INF
	if tunnel:
		var sight := CREST_SIGHT * CourseRoute.WORLD_SCALE
		var clearance := height * TUNNEL_TRACK_CLEARANCE
		var top: float = TUNNEL_DROP_RISE * CHASE_HEIGHT * CourseRoute.WORLD_SCALE if reframe > 0.0 else INF
		near = _trail_pull(trail, sight, top, clearance, trail.size(), _trail_reach(trail, reach, trail.size()))
		# Wherever the kart will be along the route ahead, the rig must already be close
		# enough to the height it will need there to climb the rest in time, riding down
		# with the kart and rising above it by no more than TUNNEL_CLIMB per metre the
		# kart travels, and near enough to close in the rest by TUNNEL_PULL per metre.
		var path := trail + ahead
		var along := 0.0
		for end in range(trail.size() + 1, path.size() + 1):
			along += Vector2(path[end - 1].x - path[end - 2].x, path[end - 1].z - path[end - 2].z).length()
			var back := _trail_pull(path, sight, top, clearance, end, _trail_reach(path, reach, end))
			near = minf(near, back + TUNNEL_PULL * along)
			lift = maxf(lift, _trail_floor(path, path[end - 1].y + sight, lerpf(reach, back, tunnel_weight), clearance,
				end) - path[end - 1].y - TUNNEL_CLIMB * along)
		if not snap:
			near = minf(near, float(rig.get(&"near", INF)) + TUNNEL_SETTLE * moved.length())
		distance = lerpf(reach, near, tunnel_weight)
		lift = maxf(lift, _trail_floor(trail, kart_position.y + sight, distance, clearance, trail.size()) - kart_position.y)
		if not snap:
			lift = maxf(lift, float(rig.get(&"lift", -INF)) - TUNNEL_SETTLE * moved.length())
	var candidate := Vector3(kart_position.x, rig_y, kart_position.z) - look * distance
	if tunnel:
		candidate.y = lerpf(candidate.y, maxf(candidate.y, kart_position.y + lift), tunnel_weight)
	# Sweep from above the kart so the rig cannot pass through a wall or ceiling.
	camera.global_position = pivot + (candidate - pivot) * _sweep(camera, pivot, candidate, collision_mask)
	var lens := CHASE_FOV + TUNNEL_LENS * reframe + CHASE_PACE_FOV * pace
	var narrow := CHASE_SPLIT_LENS if split else 1.0
	var fov := _chase_lens(lens + kick, narrow)
	camera.fov = fov
	# Speed lines race out to the view edges while the boost kick holds the lens open.
	var lines := camera.get_node_or_null(^"SpeedLines") as SpeedLines
	if lines == null:
		lines = SpeedLines.new()
		camera.add_child(lines)
	var lines_off := rear_view or not finish.is_empty()
	lines.set_strength(0.0 if lines_off else clampf(kick / 5.0, 0.0, 1.0), boost_time > 0.0 and not lines_off,
		INF if lines_off else step)
	# Pitch so the rear tyres land on the base line whatever the lens and height. Only
	# half the boost kick is framed out, so the kart still drops back into the view.
	var framed := tan(deg_to_rad(_chase_lens(lens + kick * 0.5, narrow)) * 0.5)
	var to_kart := kart_position - camera.global_position
	var flat := Vector3(to_kart.x, 0.0, to_kart.z)
	flat = flat.normalized() if flat.length_squared() > 0.01 else look
	var base := kart_position - flat * CHASE_BASE_SETBACK - camera.global_position
	var pitch := atan2(-base.y, Vector2(base.x, base.z).length()) \
		- atan(lerpf(CHASE_BASE_LINE, TUNNEL_BASE_LINE, reframe) * framed)
	var aim := flat * cos(pitch) + Vector3.DOWN * sin(pitch)
	# Roll a little into sustained turns, more while drifting.
	var bank_target := clampf(-angle_difference(yaw, target_yaw) * (0.25 if drifting else 0.1), -0.05, 0.05)
	var bank := lerpf(rig.get(&"bank", 0.0), bank_target, _approach(10.0, step))
	camera.look_at(camera.global_position + aim, Vector3.UP.rotated(look, bank))
	if not finish.is_empty():
		# The finish view poses itself from the kart's heading, so looking behind does not turn it.
		_follow_finish(camera, finish, kart_position, yaw + (PI if rear_view else 0.0), delta, collision_mask, split)
	camera.set_meta(&"chase_rig", {&"anchor": kart_position, &"travel": travel, &"drift": drift_look,
		&"yaw": yaw, &"pace": pace, &"peak": peak if boost_time > 0.0 else 0.0, &"boost": boost_time,
		&"kick": kick, &"y": rig_y, &"bank": bank, &"trail": trail, &"near": near, &"lift": lift, &"finish": finish})


# The finish view, posed about the kart from its smoothed heading `yaw`: an angle from
# the kart's nose toward the chosen side, a distance and a height. The swing eases
# those from the chase pose the camera has just taken to the front pose, so the view
# circles the kart instead of cutting through it, and the aim and lens ease with it.
func _follow_finish(camera: Camera3D, finish: Dictionary, kart_position: Vector3, yaw: float, delta: float,
		collision_mask: int, split: bool) -> void:
	var scale := CourseRoute.WORLD_SCALE
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var across := Vector3(forward.z, 0.0, -forward.x)
	var pivot := kart_position + Vector3.UP * (FINISH_LOOK_HEIGHT * scale)
	var front := Vector3(atan2(FINISH_SIDE, FINISH_AHEAD), Vector2(FINISH_AHEAD, FINISH_SIDE).length(), FINISH_HEIGHT) \
		* Vector3(1.0, scale, scale)
	if not finish.has(&"from"):
		# End on the side of the driver's free arm, which waves to the camera, unless only
		# the other side has room for the front pose. Swing there the shorter way round.
		var side := 1.0
		if _sweep(camera, pivot, _finish_point(kart_position, forward, across, front), collision_mask) < 1.0 \
				and _sweep(camera, pivot, _finish_point(kart_position, forward, -across, front), collision_mask) >= 1.0:
			side = -1.0
		var offset := camera.global_position - kart_position
		var angle := front.x + wrapf(atan2(offset.dot(across) * side, offset.dot(forward)) - front.x, -PI, PI)
		var target := camera.global_position - camera.global_basis.z * offset.length() - kart_position
		finish[&"side"] = side
		finish[&"from"] = Vector3(angle, Vector2(offset.x, offset.z).length(), offset.y)
		finish[&"aim"] = Vector3(target.dot(forward), target.y, target.dot(across) * side)
		finish[&"fov"] = camera.fov
	var time: float = finish[&"time"] + minf(delta, 0.1)
	finish[&"time"] = time
	var side: float = finish[&"side"]
	var beside := across * side
	var swing := smoothstep(0.0, FINISH_SWING, time)
	# The drift and dolly pick up gently after the swing and ease out before their limits.
	var held := maxf(time - FINISH_SWING, 0.0)
	var ramp := held - (1.0 - exp(-4.0 * held)) / 4.0
	var drift := FINISH_DRIFT_LIMIT * tanh(FINISH_DRIFT * ramp / FINISH_DRIFT_LIMIT)
	var dolly := FINISH_DOLLY_LIMIT * tanh(FINISH_DOLLY * ramp / FINISH_DOLLY_LIMIT) * scale
	var orbit: Vector3 = (finish[&"from"] as Vector3).lerp(front, swing) - Vector3(drift, dolly, 0.0)
	# Rise over the nose while scenery blocks the front pose, and come back once it clears.
	var clear := _sweep(camera, pivot, _finish_point(kart_position, forward, beside, orbit), collision_mask) >= 1.0
	var cover: float = lerpf(finish.get(&"cover", 0.0), 0.0 if clear else 1.0, _approach(4.0, minf(delta, 0.1)))
	finish[&"cover"] = cover
	var candidate := _finish_point(kart_position, forward, beside,
		orbit.lerp(FINISH_COVER * Vector3(1.0, scale, scale), cover))
	camera.global_position = pivot + (candidate - pivot) * _sweep(camera, pivot, candidate, collision_mask)
	var narrow := CHASE_SPLIT_LENS if split else 1.0
	camera.fov = lerpf(finish[&"fov"], _chase_lens(FINISH_FOV, narrow), swing)
	var aim: Vector3 = finish[&"aim"]
	var look_height := lerpf(FINISH_SPLIT_LOOK_HEIGHT if split else FINISH_LOOK_HEIGHT, FINISH_COVER_LOOK_HEIGHT, cover)
	var target := (kart_position + forward * aim.x + Vector3.UP * aim.y + beside * aim.z).lerp(
		kart_position + Vector3.UP * (look_height * scale), swing)
	if camera.global_position.distance_squared_to(target) > 0.01:
		camera.look_at(target, Vector3.UP)


# A point posed about the kart: `pose` is the angle from its nose toward `beside`, the
# distance on the ground plane and the height above the kart.
func _finish_point(kart_position: Vector3, forward: Vector3, beside: Vector3, pose: Vector3) -> Vector3:
	return kart_position + (forward * cos(pose.x) + beside * sin(pose.x)) * pose.y + Vector3.UP * pose.z


# The start gantry's sign, trims included, as Campus._track_markings builds it in
# course metres about the start of the route: half its width, its bottom and top
# edges above the road and half its depth along the route.
const START_SIGN_HALF_WIDTH := 5.55
const START_SIGN_BOTTOM := 4.105
const START_SIGN_TOP := 5.055
const START_SIGN_HALF_DEPTH := 0.295
# Through the countdown frame_start_banner() fits that whole sign into the chase view
# over the kart, as broadcasts frame the start banner over the grid: its top under
# START_SIGN_TOP_LINE and its ends inside START_SIGN_SIDE_LINE of the half-view,
# with the kart's rear tyres still above START_BASE_LINE. It stays as close to the
# chase view as that allows: the least pull-back, up to START_PULL metres and rising
# START_PULL_RISE for each metre, then the smallest turn, up to START_TURN rad, and
# the tilt nearest the chase pitch. Karts up to START_REACH metres behind the line
# get it, and after the start the view lets go by the time its kart is START_LET_GO
# metres past the line, should the release still be running then.
const START_SIGN_TOP_LINE := 0.9
const START_SIGN_SIDE_LINE := 0.94
const START_BASE_LINE := 0.88
const START_PULL := 3.0
const START_PULL_RISE := 0.3
const START_TURN := 0.25
const START_REACH := 30.0
const START_LET_GO := 14.0


## Frames the start gantry's sign over the kart. Call it after follow() with `weight`
## 1 through the countdown, easing to 0 after the start: on the grid it finds the
## least pull-back, turn and tilt from the chase view that fit the sign and the kart,
## and after the start it eases those off again. `route` starts at the line.
func frame_start_banner(camera: Camera3D, kart_position: Vector3, route: PackedVector3Array, weight: float,
		collision_mask: int) -> void:
	if weight <= 0.0 or route.size() < 2:
		return
	var scale := CourseRoute.WORLD_SCALE
	var forward := (route[1] - route[0]).slide(Vector3.UP).normalized()
	var look := -camera.global_basis.z
	var flat := Vector3(look.x, 0.0, look.z).normalized()
	var pitch := asin(clampf(-look.y, -1.0, 1.0))
	if weight >= 1.0 or not camera.has_meta(&"start_banner"):
		camera.set_meta(&"start_banner", _start_banner_pose(camera, kart_position, route[0], forward, flat, pitch))
	# Only while the view looks down the straight, and never far past the line.
	var past := (kart_position - route[0]).dot(forward)
	weight *= smoothstep(0.5, 0.8, flat.dot(forward)) \
		* (1.0 - smoothstep(0.5 * START_LET_GO * scale, START_LET_GO * scale, past))
	var pose: Vector3 = camera.get_meta(&"start_banner")
	if weight <= 0.0 or pose == Vector3.ZERO:
		return
	var pivot := kart_position + Vector3.UP * (1.5 * scale)
	var target := camera.global_position + (Vector3.UP * START_PULL_RISE - flat) * (pose.x * weight)
	camera.global_position = pivot + (target - pivot) * _sweep(camera, pivot, target, collision_mask)
	var aim := flat.rotated(Vector3.UP, -pose.y * weight)
	pitch += pose.z * weight
	var bank: float = (camera.get_meta(&"chase_rig", {}) as Dictionary).get(&"bank", 0.0)
	camera.look_at(camera.global_position + aim * cos(pitch) + Vector3.DOWN * sin(pitch),
		Vector3.UP.rotated(aim, bank))


# The pull-back, the turn to the right and the tilt down from `pitch` that frame the
# sign from the chase view looking along `flat`, or zero away from the grid.
func _start_banner_pose(camera: Camera3D, kart_position: Vector3, start: Vector3, forward: Vector3,
		flat: Vector3, pitch: float) -> Vector3:
	var scale := CourseRoute.WORLD_SCALE
	var side := forward.cross(Vector3.UP)
	var offset := kart_position - start
	if offset.dot(forward) > scale or offset.dot(forward) < -START_REACH * scale \
			or absf(offset.dot(side)) > (START_SIGN_HALF_WIDTH + 2.0) * scale or flat.dot(forward) < 0.5:
		return Vector3.ZERO
	var eye := camera.global_position
	var corners := PackedVector3Array()
	for across: float in [-START_SIGN_HALF_WIDTH, START_SIGN_HALF_WIDTH]:
		for up: float in [START_SIGN_BOTTOM, START_SIGN_TOP]:
			for along: float in [-START_SIGN_HALF_DEPTH, START_SIGN_HALF_DEPTH]:
				var corner := start + (side * across + Vector3.UP * up + forward * along) * scale
				if (corner - eye).dot(flat) < 0.5:
					return Vector3.ZERO
				corners.append(corner)
	var size := camera.get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(camera.fov) * 0.5)
	var wide := tall * size.x / maxf(size.y, 1.0)
	var pull := 0.0
	var fit := _start_banner_fit(eye, flat, kart_position, corners, tall, wide, pull)
	if fit.z <= 0.0:
		# Back off the least distance that fits, or as far as the rig goes.
		var near := 0.0
		pull = START_PULL * scale
		fit = _start_banner_fit(eye, flat, kart_position, corners, tall, wide, pull)
		if fit.z > 0.0:
			for i in 12:
				var middle := (near + pull) * 0.5
				var trial := _start_banner_fit(eye, flat, kart_position, corners, tall, wide, middle)
				if trial.z > 0.0:
					pull = middle
					fit = trial
				else:
					near = middle
	return Vector3(pull, fit.x, fit.y - pitch)


# From `pull` metres back along the view: x the turn and y the pitch nearest the
# chase view that keep the sign's `corners` and the kart in frame, z 1 if they fit.
# A point `e` rad above the turned view's level line sits tan(e + pitch) / tall up
# the half-view whatever its bearing, so the pitch window is exact. The turn window
# solves each corner's side line for its bearing at that pitch, so the two passes
# settle on a pose that holds both.
func _start_banner_fit(eye: Vector3, flat: Vector3, kart_position: Vector3, corners: PackedVector3Array,
		tall: float, wide: float, pull: float) -> Vector3:
	var from := eye + (Vector3.UP * START_PULL_RISE - flat) * pull
	var right := flat.cross(Vector3.UP)
	var base := kart_position - flat * CHASE_BASE_SETBACK - from
	var chase := atan2(-base.y, Vector2(base.x, base.z).length()) - atan(CHASE_BASE_LINE * tall)
	var side_line := START_SIGN_SIDE_LINE * wide
	var pitch := chase
	var turn := 0.0
	var turns := Vector2(-INF, INF)
	var pitches := Vector2(-INF, INF)
	for pass_index in 2:
		var spread := side_line * cos(pitch)
		turns = Vector2(-INF, INF)
		for corner in corners:
			var to := corner - from
			var ahead := to.dot(flat)
			var across := to.dot(right)
			var bearing := atan2(across, ahead)
			var limit := atan(spread) + asin(clampf(-side_line * to.y * sin(pitch)
				/ (Vector2(ahead, across).length() * sqrt(1.0 + spread * spread)), -1.0, 1.0))
			turns = Vector2(maxf(turns.x, bearing - limit), minf(turns.y, bearing + limit))
		turn = clampf(clampf(0.0, turns.x, turns.y), -START_TURN, START_TURN)
		var aim := flat.rotated(Vector3.UP, -turn)
		pitches = Vector2(-atan(START_BASE_LINE * tall) - atan2(base.y, base.dot(aim)), INF)
		for corner in corners:
			var to := corner - from
			pitches.y = minf(pitches.y, atan(START_SIGN_TOP_LINE * tall) - atan2(to.y, to.dot(aim)))
		pitch = maxf(minf(chase, pitches.y), pitches.x)
	var fits := turns.x <= turns.y and absf(clampf(0.0, turns.x, turns.y)) <= START_TURN and pitches.x <= pitches.y
	return Vector3(turn, pitch, 1.0 if fits else 0.0)


# How far from `from` toward `to` the camera's sphere gets before it meets scenery.
func _sweep(camera: Camera3D, from: Vector3, to: Vector3, collision_mask: int) -> float:
	_camera_query.transform.origin = from
	_camera_query.motion = to - from
	_camera_query.collision_mask = collision_mask
	var hit := camera.get_world_3d().direct_space_state.cast_motion(_camera_query)
	return hit[0] if not hit.is_empty() else 1.0


# Append the kart's position to its recent path and drop points past TRAIL_LENGTH.
func _trail_push(trail: PackedVector3Array, point: Vector3) -> PackedVector3Array:
	if not trail.is_empty() and Vector2(point.x - trail[-1].x, point.z - trail[-1].z).length_squared() < 0.0025:
		return trail
	trail.append(point)
	var length := 0.0
	for i in range(trail.size() - 1, 0, -1):
		length += Vector2(trail[i].x - trail[i - 1].x, trail[i].z - trail[i - 1].z).length()
		if length > TRAIL_LENGTH:
			return trail.slice(i - 1)
	return trail


# Ground-plane distance behind the point before `end` on a path that lies `reach` metres
# back along it, climbs and drops included, so less than `reach` on a grade. Past the
# start of the path it carries on level.
func _trail_reach(trail: PackedVector3Array, reach: float, end: int) -> float:
	var flat := 0.0
	var path := 0.0
	for i in range(end - 1, 0, -1):
		var step := trail[i] - trail[i - 1]
		var span := Vector2(step.x, step.z).length()
		var length := step.length()
		if path + length >= reach:
			return flat + span * (reach - path) / maxf(length, 0.001)
		path += length
		flat += span
	return flat + reach - path


# How far back, up to `back` on the ground plane, a camera `top` above the point before
# `end` on a path can sit: still `clearance` above the path below it, with its sight
# line down to `sight` above that point clearing every point of the path in between by
# CREST_CLEARANCE. That is as far back as _trail_floor() stays within `top`.
func _trail_pull(trail: PackedVector3Array, sight: float, top: float, clearance: float, end: int,
		back: float) -> float:
	if is_inf(top):
		return back
	var base := trail[end - 1].y
	var low := base + top - clearance
	var length := 0.0
	for i in range(end - 1, 0, -1):
		var span := Vector2(trail[i].x - trail[i - 1].x, trail[i].z - trail[i - 1].z).length()
		if trail[i - 1].y > low:
			return minf(back, length + span * (low - trail[i].y) / (trail[i - 1].y - trail[i].y))
		length += span
		if length >= back:
			return back
		var rise := trail[i - 1].y + CREST_CLEARANCE - base - sight
		if rise > 0.0:
			back = minf(back, maxf(length, (top - sight) * length / rise))
	return back


# Lowest camera height `back` metres (on the ground plane) behind the point before `end`
# on a path: `clearance` above the path there, with the sight line down to `sight_y`
# clearing every point of the path in between by CREST_CLEARANCE.
func _trail_floor(trail: PackedVector3Array, sight_y: float, back: float, clearance: float, end: int) -> float:
	var lowest := -INF
	var length := 0.0
	for i in range(end - 1, 0, -1):
		var span := Vector2(trail[i].x - trail[i - 1].x, trail[i].z - trail[i - 1].z).length()
		if length + span >= back:
			return maxf(lowest, lerpf(trail[i].y, trail[i - 1].y, (back - length) / maxf(span, 0.001)) + clearance)
		length += span
		lowest = maxf(lowest, sight_y + (trail[i - 1].y + CREST_CLEARANCE - sight_y) * back / length)
	return maxf(lowest, trail[0].y + clearance)


# Fraction of the remaining gap closed this frame; an infinite step snaps.
func _approach(rate: float, step: float) -> float:
	return 1.0 - exp(-rate * step)


# Narrow (or keep, at 1.0) a vertical lens by scaling its half-angle tangent.
func _chase_lens(fov: float, narrow: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * narrow))
