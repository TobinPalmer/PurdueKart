extends SceneTree
## Drive the chase camera across both ends of each campus underpass.

const Main := preload("res://main.tscn")
const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const Presentation := preload("res://presentation.gd")

const STEP := 1.0 / 60.0
# From DROP_START to DROP_END metres past the mouth, where Union Run drops into its
# underpass, the camera may hang no more than DROP_RISE times the chase height above
# the kart, and the kart must fill at least DROP_WIDTH of the view's width.
const DROP_START := 2.0
const DROP_END := 9.5
const DROP_RISE := 1.3
const DROP_WIDTH := 0.17

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	var game = Main.instantiate()
	game.audio.music_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	for course in [1, 0]:
		game.start_race(course, 1)
		await physics_frame
		await physics_frame
		for speed: float in [25.0, 39.0, 51.0]:
			_drive_tunnel(game, speed)
		if course == 1:
			_drive_results(game, 39.0)
	await create_timer(0.45).timeout
	game.queue_free()
	await create_timer(0.40).timeout
	quit(int(_failures > 0))


func _drive_tunnel(game, speed: float) -> void:
	var kart = game.karts[0]
	var camera: Camera3D = game.cameras[0]
	var mouth: float = game.campus._tunnel_camera_start
	var start: float = mouth - 27.0
	var end: float = start + game.campus._tunnel_camera_length + 54.0
	var distance := start
	kart.speed = speed
	kart.progress = distance
	kart._place_on_route(distance, 0.0)
	game.update_camera(0, 1.0)
	var previous := camera.position
	var max_step := 0.0
	var min_trail := INF
	var overlaps := 0
	var probe := SphereShape3D.new()
	probe.radius = 0.22 * CourseRoute.WORLD_SCALE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.collision_mask = Campus.CAMERA_COLLISION_MASK
	var world := camera.get_world_3d().direct_space_state
	var box := _kart_box(kart)
	var max_rise := 0.0
	var min_width := INF
	while distance < end:
		distance += speed * STEP
		kart.progress = distance
		kart._place_on_route(distance, 0.0)
		game.update_camera(0, STEP)
		var at := camera.position
		max_step = maxf(max_step, at.distance_to(previous))
		var forward := Vector3(sin(kart.heading), 0.0, cos(kart.heading))
		min_trail = minf(min_trail, (kart.position - at).dot(forward))
		query.transform.origin = at
		if not world.intersect_shape(query, 1).is_empty():
			overlaps += 1
		if distance >= mouth + DROP_START and distance <= mouth + DROP_END:
			max_rise = maxf(max_rise, at.y - kart.position.y)
			min_width = minf(min_width, _framed_width(camera, kart._shell, box))
		previous = at
	print("%s at %.0f m/s: max camera step %.2f m, min trail %.2f m, overlaps %d, past the mouth: rise %.2f m, kart width %.0f%%"
		% [game.campus.titles[game.course], speed, max_step, min_trail, overlaps, max_rise, min_width * 100.0])
	_check(max_step < speed * STEP + 0.55, "The chase camera eases through the tunnel portal")
	_check(min_trail > 0.8, "Tunnel framing keeps the kart in front of the camera")
	_check(overlaps == 0, "The camera stays clear of the tunnel floor, walls and ceiling")
	_check(max_rise <= DROP_RISE * Presentation.CHASE_HEIGHT * CourseRoute.WORLD_SCALE,
		"The camera rides down into the underpass instead of hanging high over the kart")
	_check(min_width >= DROP_WIDTH, "The kart stays large in the frame as it drops into the underpass")


# Behind the results board every kart drives on along the route while its scored
# progress holds where the race left it. The camera must follow that drive through
# the underpass just as it would in the race.
func _drive_results(game, speed: float) -> void:
	var kart = game.karts[0]
	var camera: Camera3D = game.cameras[0]
	var mouth: float = game.campus._tunnel_camera_start
	var start: float = mouth - 27.0
	var end: float = mouth + 20.0
	var race_path := PackedVector3Array()
	var worst := 0.0
	kart.speed = speed
	for results: bool in [false, true]:
		game.state = "results" if results else "race"
		game._results_route = PackedFloat64Array()
		game._results_route.resize(game.karts.size())
		var distance := start
		var frame := 0
		while distance < end:
			kart.progress = start if results else distance
			game._results_route[0] = distance
			kart._place_on_route(distance, 0.0)
			game.update_camera(0, 1.0 if frame == 0 else STEP)
			if results:
				worst = maxf(worst, camera.global_position.distance_to(race_path[frame]))
			else:
				race_path.append(camera.global_position)
			frame += 1
			distance += speed * STEP
	game.state = "race"
	game._results_route.clear()
	print("%s behind the results board at %.0f m/s: camera strays %.3f m from its race path"
		% [game.campus.titles[game.course], speed, worst])
	_check(worst < 0.001, "Behind the results board the camera rides through the underpass as it does in the race")


# The kart's body and driver as a box in its shell's space.
func _kart_box(kart) -> AABB:
	var shell: Node3D = kart._shell
	var box := AABB()
	var first := true
	for node in shell.find_children("*", "GeometryInstance3D", true, false):
		var mesh := node as GeometryInstance3D
		if mesh.is_visible_in_tree():
			var bounds: AABB = shell.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			box = bounds if first else box.merge(bounds)
			first = false
	return box


# The share of a solo window's width that `box`, posed on the kart's shell, spans.
# Measured in camera space for the project's window shape, since a headless run
# renders into a small square viewport.
func _framed_width(camera: Camera3D, shell: Node3D, box: AABB) -> float:
	var aspect: float = float(ProjectSettings.get_setting("display/window/size/viewport_width")) \
		/ float(ProjectSettings.get_setting("display/window/size/viewport_height"))
	var half := tan(deg_to_rad(camera.fov) * 0.5) * aspect
	var view := camera.global_transform.affine_inverse()
	var left := INF
	var right := -INF
	for corner in 8:
		var point: Vector3 = view * (shell.global_transform * box.get_endpoint(corner))
		if point.z > -0.01:
			return 0.0
		var x := point.x / (-point.z * half)
		left = minf(left, x)
		right = maxf(right, x)
	return (clampf(right, -1.0, 1.0) - clampf(left, -1.0, 1.0)) * 0.5
