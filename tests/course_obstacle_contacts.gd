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

	const OBSERVATORY_RIDGE := Campus.CAMPUS_COURSE_COUNT + 2
	campus.build(OBSERVATORY_RIDGE)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, campus.crossing_sample, OBSERVATORY_RIDGE, campus.dynamic_sample, campus.survey_sample)
	_check_radar_sweep(obstacles, kart, campus.survey_sample)

	campus.build(1)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, campus.crossing_sample, 1, campus.dynamic_sample, campus.survey_sample, campus.traffic_span)
	_check_utility_traffic(obstacles, kart)

	const FOUNDRY_SHIFT := Campus.CAMPUS_COURSE_COUNT + 1
	campus.build(FOUNDRY_SHIFT)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	obstacles.build(kart, campus.crossing_sample, FOUNDRY_SHIFT, campus.dynamic_sample,
		campus.survey_sample, campus.traffic_span, campus.arc_sample)
	_check_arc_vent(obstacles, kart, campus.arc_sample)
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


func _check_utility_traffic(obstacles: Node3D, kart: Node3D) -> void:
	if obstacles._traffic == null:
		_check(false, "Union Run builds the utility shuttle from its authored transit span")
		return
	_check(obstacles._survey_arm == null, "New courses clear the previous course's radar sweep")
	var at: float = (obstacles._traffic_start + obstacles._traffic_end) * 0.5
	var time: float = obstacles.TRAFFIC_PERIOD * 0.25
	obstacles.animate(time)
	var passing: Transform3D = obstacles._traffic.global_transform
	obstacles.animate(time + obstacles.TRAFFIC_PERIOD)
	_check(passing.is_equal_approx(obstacles._traffic.global_transform),
		"Traffic loops reproducibly at the same point in the race clock")

	var before := passing * Vector3(0.0, 0.03, 2.25)
	kart.position = before
	kart.item_stagger = 0.0
	obstacles.advance(time + 0.17, [kart], PackedVector3Array([before]))
	_check(kart.item_stagger > 0.0, "A utility shuttle can contact a stationary kart as it approaches")
	kart.item_stagger = 0.0
	obstacles.advance(time + 0.18, [kart], PackedVector3Array([before]))
	_check(kart.item_stagger == 0.0, "Shuttle contact does not repeatedly hit while overlapping")

	obstacles.animate(time)
	kart.progress = at - 5.0
	kart._place_on_route(kart.progress, -1.55)
	kart.speed = kart.TOP_SPEED
	for step in 40:
		var previous := PackedVector3Array([kart.position])
		kart.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
		obstacles.advance(time + float(step) / 60.0, [kart], previous)
	_check(kart.progress > at + 9.0 and kart.speed >= kart.TOP_SPEED - 0.05 and kart.item_stagger == 0.0,
		"Union Run's opposite lane allows a full-speed overtake of longitudinal traffic")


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
