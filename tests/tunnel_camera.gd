extends SceneTree
## Drive the chase camera across both ends of each campus underpass.

const Main := preload("res://main.tscn")
const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")

const STEP := 1.0 / 60.0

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
	await create_timer(0.45).timeout
	game.queue_free()
	await create_timer(0.40).timeout
	quit(int(_failures > 0))


func _drive_tunnel(game, speed: float) -> void:
	var kart = game.karts[0]
	var camera: Camera3D = game.cameras[0]
	var start: float = game.campus._tunnel_camera_start - 27.0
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
		previous = at
	print("%s at %.0f m/s: max camera step %.2f m, min trail %.2f m, overlaps %d"
		% [game.campus.titles[game.course], speed, max_step, min_trail, overlaps])
	_check(max_step < speed * STEP + 0.55, "The chase camera eases through the tunnel portal")
	_check(min_trail > 0.8, "Tunnel framing keeps the kart in front of the camera")
	_check(overlaps == 0, "The camera stays clear of the tunnel floor, walls and ceiling")
