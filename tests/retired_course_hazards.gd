extends SceneTree
## Checks for the hazards of the retired Foundry Shift and Observatory Ridge courses. Neither course is in
## the game, so this fails until they come back or their leftover files go.

const Campus := preload("res://map/campus.gd")
const CourseObstacles := preload("res://map/course_obstacles.gd")
const Kart := preload("res://racing/kart.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	var kart := Kart.new()
	root.add_child(kart)
	var obstacles := CourseObstacles.new()
	root.add_child(obstacles)
	const OBSERVATORY_RIDGE := Campus.CAMPUS_COURSE_COUNT + 2
	campus.build(OBSERVATORY_RIDGE)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, campus.crossing_sample, OBSERVATORY_RIDGE, campus.dynamic_sample, campus.survey_sample)
	_check_radar_sweep(obstacles, kart, campus.survey_sample)

	const FOUNDRY_SHIFT := Campus.CAMPUS_COURSE_COUNT + 1
	campus.build(FOUNDRY_SHIFT)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, campus.crossing_sample, FOUNDRY_SHIFT, campus.dynamic_sample,
		campus.survey_sample, campus.traffic_span, campus.arc_sample)
	_check_arc_vent(obstacles, kart, campus.arc_sample)
	await process_frame
	print("Retired course hazard check failures: ", _failures)
	quit(int(_failures > 0))


func _check_radar_sweep(obstacles: Node3D, kart: Node3D, sample: int) -> void:
	if obstacles._survey_arm == null or sample < 0:
		_check(false, "Observatory Ridge builds the radar sweep from the authored anchor")
		return
	var closed_time: float = obstacles.SURVEY_PERIOD * 0.5
	obstacles.animate(closed_time)
	var closed: Transform3D = obstacles._survey_arm.global_transform
	_check(obstacles._survey_label.text.contains("KEEP RIGHT"), "The closed radar sweep shows where to pass")
	var contact: Vector3 = closed * Vector3(obstacles._survey_hitbox.get_center().x, -obstacles.SURVEY_HEIGHT + 0.04, 0.0)
	obstacles.animate(0.0)
	_check(obstacles._survey_label.text.contains("CLEAR") and not closed.is_equal_approx(obstacles._survey_arm.global_transform),
		"The same race clock opens the boom and changes its approach signal")
	kart.position = contact
	kart.item_stagger = 0.0
	obstacles.advance(closed_time, [kart], PackedVector3Array([contact]))
	_check(kart.item_stagger > 0.0, "A rotating padded boom hits a stationary kart as it sweeps through")
	kart.item_stagger = 0.0
	obstacles.advance(closed_time + 0.01, [kart], PackedVector3Array([contact]))
	_check(kart.item_stagger == 0.0, "An already overlapping kart is not caught in a continuous hit loop")
	obstacles.animate(closed_time + obstacles.SURVEY_PERIOD)
	_check(closed.is_equal_approx(obstacles._survey_arm.global_transform),
		"Replicated race time reconstructs the same hazard pose on every full cycle")

	var at: float = kart._device_distance(sample)
	kart.progress = at - 4.0
	kart._place_on_route(kart.progress, -1.9)
	kart.speed = kart.TOP_SPEED
	for step in 20:
		var before := PackedVector3Array([kart.position])
		kart.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
		obstacles.advance(closed_time + float(step) / 60.0, [kart], before)
	_check(kart.progress > at + 2.0 and kart.speed >= kart.TOP_SPEED - 0.05 and kart.item_stagger == 0.0,
		"The marked outside lane clears the active boom at full throttle")


func _check_arc_vent(obstacles: Node3D, kart: Node3D, sample: int) -> void:
	if obstacles._arc_strip == null or sample < 0:
		_check(false, "Foundry Shift builds the arc vent from its outdoor detector")
		return
	var at: float = kart._device_distance(sample)
	var live_time: float = obstacles.ARC_START + 0.08
	kart.position = obstacles._arc_strip.position + Vector3.UP * 0.04
	kart.item_stagger = 0.0
	var previous := PackedVector3Array([kart.position])
	obstacles.advance(obstacles.ARC_WARN + 0.1, [kart], previous)
	_check(kart.item_stagger == 0.0 and obstacles._arc_label.text.contains("CHARGING"),
		"The approach sign telegraphs the arc before the vent can hit")
	obstacles.advance(live_time, [kart], previous)
	_check(kart.item_stagger > 0.0 and obstacles._arc_label.text.contains("LIVE"),
		"The contact window opens with the visible discharge")
	kart.item_stagger = 0.0
	obstacles.advance(obstacles.ARC_END + 0.01, [kart], previous)
	obstacles.advance(live_time + obstacles.ARC_PERIOD, [kart], previous)
	_check(kart.item_stagger > 0.0, "Leaving the active window resets contacts for the next periodic discharge")

	kart.item_stagger = 0.0
	kart.progress = at - 3.5
	kart._place_on_route(kart.progress, 1.6)
	kart.speed = kart.TOP_SPEED
	for step in 20:
		var before := PackedVector3Array([kart.position])
		kart.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
		obstacles.advance(live_time + float(step) / 60.0, [kart], before)
	_check(kart.progress > at + 2.0 and kart.speed >= kart.TOP_SPEED - 0.05 and kart.item_stagger == 0.0,
		"The left lane clears a live discharge at full throttle")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
