extends SceneTree

const Campus := preload("res://map/campus.gd")
const CourseObstacles := preload("res://map/course_obstacles.gd")
const Kart := preload("res://racing/kart.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	campus.build(0)
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	var obstacles := CourseObstacles.new()
	root.add_child(obstacles)
	obstacles.build(kart, campus.crossing_sample, 0)
	_check_cart_contact(obstacles, kart)

	campus.build(Campus.FEATURED_COURSE_START)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, -1, Campus.FEATURED_COURSE_START, campus.dynamic_sample)
	_check_boost_strip(obstacles, kart)
	await process_frame
	print("Course obstacle contact check failures: ", _failures)
	quit(int(_failures > 0))


func _check_cart_contact(obstacles: Node3D, kart: Node3D) -> void:
	var midpoint_time: float = obstacles.CROSSING_PERIOD * (1.25 - obstacles._phase / TAU)
	obstacles.animate(midpoint_time)
	var before: Vector3 = obstacles._cart.position
	obstacles.animate(midpoint_time + 1.0 / 60.0)
	var step: Vector3 = obstacles._cart.position - before
	kart.position = before + step.normalized() * 1.4 + step * 0.5
	kart.speed = 0.0
	obstacles.animate(midpoint_time)
	obstacles.advance(midpoint_time + 1.0 / 60.0, [kart], PackedVector3Array([kart.position]))
	_check(kart.item_stagger > 0.0, "A moving service cart hits a stationary kart as its bumper reaches it")
	kart.item_stagger = 0.0
	obstacles.advance(midpoint_time + 2.0 / 60.0, [kart], PackedVector3Array([kart.position]))
	_check(kart.item_stagger == 0.0, "An already-overlapping stationary kart isn't repeatedly hit")
	obstacles.animate(midpoint_time - obstacles.CROSSING_PERIOD * 0.25)
	kart.position = obstacles._left.lerp(obstacles._right, 0.5)
	obstacles.advance(midpoint_time + obstacles.CROSSING_PERIOD * 0.25, [kart], PackedVector3Array([kart.position]))
	_check(kart.item_stagger > 0.0, "Service cart contact tests travel between its previous and current positions")


func _check_boost_strip(obstacles: Node3D, kart: Node3D) -> void:
	var at: Vector3 = obstacles._lane_origin
	var side: Vector3 = obstacles._lane_side
	var forward: Vector3 = obstacles._lane_forward
	var marker: float = obstacles._lane_distance
	var previous := at + forward * 0.1 + side * 0.1
	kart.position = at + forward * 0.45 - side * 0.7
	kart.progress = marker + 0.45
	kart.speed = 17.0
	obstacles.advance(1.0, [kart], PackedVector3Array([previous]))
	_check(kart.boost_time > 0.0, "Entering the lit side beyond the centerline still rewards the strip")
	kart.boost_time = 0.0
	obstacles.advance(1.1, [kart], PackedVector3Array([previous]))
	_check(kart.boost_time == 0.0, "The lit strip still awards only one boost per lap")

	kart.progress += kart.get_route_length()
	obstacles.advance(1.2, [kart], PackedVector3Array([kart.position + forward * 0.5]))
	_check(kart.boost_time == 0.0, "The strip does not award a boost while driving backwards")
	obstacles.advance(1.3, [kart], PackedVector3Array([previous]))
	_check(kart.boost_time > 0.0, "The strip rewards a forward pass again on the next lap")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
