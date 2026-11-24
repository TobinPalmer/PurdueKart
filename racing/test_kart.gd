extends SceneTree
## Run with godot --headless --path . --script racing/test_kart.gd.

const Kart = preload("res://racing/kart.gd")
const Pickups = preload("res://racing/pickups.gd")
const STEP := 1.0 / 60.0
const RACE_FRAMES := 180 * 60


func _initialize() -> void:
	call_deferred("_run")


func _check_pickup_rows(route: PackedVector3Array, course: int) -> bool:
	var passed := true
	var markers := Pickups.new()
	markers.build(route)
	if markers.get_child_count() != Kart.PICKUP_FRACTIONS.size() * 3:
		markers.free()
		return _check(false, "Each pickup station should have three marked lanes")
	var driver := Kart.new()
	root.add_child(driver)
	for lane in 3:
		driver.setup(route, 0, Color.ORANGE, false)
		for station in Kart.PICKUP_FRACTIONS.size():
			var stand := markers.get_child(station * 3 + lane) as Node3D
			var forward := stand.transform.basis.z
			var distance: float = driver.get_route_length() * Kart.PICKUP_FRACTIONS[station]
			var approach := stand.position - forward * 1.2 + Vector3.UP * 0.04
			driver.progress = driver._track_projection(approach, distance).w
			driver._place_on_route(driver.progress, 0.0)
			driver.position = approach
			driver.speed = 8.0
			for frame in 24:
				driver.step(STEP, 1.0, 0.0, false, false, false)
				if not driver.item_name.is_empty():
					break
			var offset := driver.position.distance_to(stand.position)
			passed = _check(not driver.item_name.is_empty() and offset < 0.5,
				"Course %d station %d lane %d should award an item at the medallion (offset %.2f m)" %
				[course, station, lane, offset]) and passed
			driver.item_name = ""
	driver.free()
	markers.free()
	return passed


func _stage_kart(kart: Kart, distance: float, offset: float, speed: float) -> void:
	kart.progress = distance
	kart._recovery_progress = distance
	kart._place_on_route(distance, offset)
	kart.speed = speed


func _check_bot_tactics() -> bool:
	# Two long straights connected by constant-radius turns.
	const STRAIGHT := 72.0
	const RADIUS := 16.0
	var route := PackedVector3Array([Vector3.ZERO])
	for end in 2:
		for point in 25:
			var angle := PI * float(point) / 24.0 + PI * end
			route.append(Vector3(RADIUS * (1.0 - cos(angle)), 0.0,
				(STRAIGHT if end == 0 else 0.0) + RADIUS * sin(angle)))
	var bot := Kart.new()
	var rival := Kart.new()
	root.add_child(bot)
	root.add_child(rival)
	rival.setup(route, 1, Color.BLUE, false)

	var passed := true
	var first_finish := Vector3.ZERO
	for attempt in 2:
		bot.setup(route, 0, Color.ORANGE, true)
		_stage_kart(bot, STRAIGHT - 14.0, -1.5, 17.0)
		var closest := INF
		var touched_rail := false
		for frame in 180:
			_stage_kart(rival, STRAIGHT - 5.0 + frame * STEP * 8.0, -1.5, 8.0)
			bot.step(STEP, 0.0, 0.0, false, false, false)
			closest = minf(closest, bot.position.distance_to(rival.position))
			touched_rail = touched_rail or bot.wall_impact > 0.0
			Kart.resolve_contacts([bot, rival])
		passed = _check(bot.progress > rival.progress + 3.0 and closest > 1.8 and not touched_rail,
			"A bot should pass a slower same-line rival through a bend (lead %.2f m, closest %.2f m)" %
			[bot.progress - rival.progress, closest]) and passed
		if attempt == 0:
			first_finish = bot.position
		else:
			passed = _check(bot.position.is_equal_approx(first_finish),
				"The same traffic setup should produce the same pass") and passed

	rival.finished = true
	bot.setup(route, 0, Color.ORANGE, true)
	_stage_kart(bot, STRAIGHT - 13.0, -1.5, 17.0)
	bot.item_name = "Turbo"
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name == "Turbo" and bot.boost_time == 0.0,
		"A bot should save Turbo when a bend lies ahead of an aligned straight approach") and passed
	_stage_kart(bot, 10.0, -1.5, 17.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name.is_empty() and bot.boost_time > 0.0,
		"A bot should use Turbo with a clear straight ahead") and passed

	bot.boost_time = 0.0
	bot.item_name = "Grip"
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name == "Grip", "A bot should save Grip on a straight") and passed
	_stage_kart(bot, STRAIGHT - 6.0, -1.5, 17.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name.is_empty() and bot._grip_time > 0.0,
		"A bot should use Grip on the approach to a bend") and passed

	bot.boost_time = 0.0
	bot._grip_time = 0.0
	bot.item_name = "Slipstream"
	rival.finished = false
	_stage_kart(bot, 10.0, -1.5, 17.0)
	_stage_kart(rival, 4.0, -1.5, 16.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(not bot._slipstream_requested, "A bot should wait for a viable Slipstream target") and passed
	_stage_kart(rival, 20.0, -1.5, 16.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	Kart.resolve_items([bot, rival])
	passed = _check(bot.item_name.is_empty() and bot.slipstream_target == 1,
		"A bot should use Slipstream when a moving rival is within reach on a straight") and passed

	rival.finished = true
	bot.setup(route, 0, Color.ORANGE, true)
	_stage_kart(bot, STRAIGHT - 8.0, -1.5, 17.0)
	var saw_drift := false
	var exit_boost := false
	for frame in 240:
		var was_drifting := bot.drifting
		bot.step(STEP, 0.0, 0.0, false, false, false)
		saw_drift = saw_drift or bot.drifting
		exit_boost = exit_boost or (was_drifting and not bot.drifting and bot.boost_time > 0.0)
	passed = _check(saw_drift and exit_boost and bot.progress > STRAIGHT + PI * RADIUS,
		"A bot should take a sustained bend in a drift and earn a boost on release") and passed
	var before_recovery := bot.progress
	bot.step(STEP, 0.0, 0.0, false, false, true)
	for frame in 60:
		bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.progress > before_recovery + 3.0, "A recovered bot should resume forward progress") and passed
	bot.free()
	rival.free()
	return passed


func _run() -> void:
	var passed := _check_bot_tactics()
	var campus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/campus_layout.json"))
	for course in campus["routes"].size():
		var course_route := PackedVector3Array()
		for point in campus["routes"][course]:
			course_route.append(Vector3(point[0], 0.0, point[1]))
		passed = _check_pickup_rows(course_route, course) and passed
		var driver := Kart.new()
		root.add_child(driver)
		driver.setup(course_route, 0, Color.ORANGE, false)
		for frame in RACE_FRAMES:
			driver.step(STEP, 1.0, 0.0, false, false, false)
			if driver.finished:
				break
		passed = _check(not driver.finished, "Throttle alone should not finish course %d (progress %.1f m)" % [course, driver.progress]) and passed
		driver.free()
		var karts: Array = []
		var ai_used_slipstream := false
		var ai_drift_boosts := 0
		var ai_rail_impacts := 0
		for grid in 6:
			var kart := Kart.new()
			root.add_child(kart)
			kart.setup(course_route, grid, Color.ORANGE, true)
			karts.append(kart)
		for frame in RACE_FRAMES:
			var all_finished := true
			for kart in karts:
				if kart.finished:
					continue
				var was_drifting: bool = kart.drifting
				kart.step(STEP, 0.0, 0.0, false, false, false)
				all_finished = all_finished and kart.finished
				ai_used_slipstream = ai_used_slipstream or kart.slipstream_time > 0.0
				ai_drift_boosts += int(was_drifting and not kart.drifting and kart.boost_time > 0.0)
				ai_rail_impacts += int(kart.wall_impact >= 0.22)
			Kart.resolve_contacts(karts)
			Kart.resolve_items(karts)
			if all_finished:
				break
		for grid in karts.size():
			var kart = karts[grid]
			passed = _check(
				kart.finished and kart.lap == 3 and kart.best_lap > 0.0,
				"AI grid %d should finish course %d (progress %.1f)" % [grid, course, kart.progress]
			) and passed
			kart.free()
		passed = _check(ai_used_slipstream, "At least one AI should use Slipstream on course %d" % course) and passed
		passed = _check(ai_drift_boosts >= 6, "AI should earn drift boosts on course %d" % course) and passed
		passed = _check(ai_rail_impacts < 25,
			"AI should rarely hit the rails on course %d (%d impact frames)" % [course, ai_rail_impacts]) and passed

	var route := PackedVector3Array()
	for i in 80:
		var angle := float(i) / 80.0 * TAU
		route.append(Vector3(58.0 * sin(angle), 0.0, 23.0 * (1.0 - cos(angle))))

	var player := Kart.new()
	root.add_child(player)
	player.setup(route, 0, Color.ORANGE, false)
	for frame in 90:
		player.step(STEP, 1.0, 0.0, false, false, false)
	var previous_progress := player.progress
	var elapsed_before_reset := player.total_time
	var lap_before_reset := player.lap_time
	player.position += Vector3(0.0, 0.0, -20.0)
	player.step(STEP, 0.0, 0.0, false, false, true)
	passed = _check(player.on_road and is_zero_approx(player.speed), "Reset should stop the kart on the road") and passed
	passed = _check(is_equal_approx(player.progress, previous_progress), "Reset should return to the last safe progress") and passed
	passed = _check(is_equal_approx(player.total_time, elapsed_before_reset + STEP) and is_equal_approx(player.lap_time, lap_before_reset + STEP), "Recovery should count toward the race and lap clocks") and passed
	passed = _check(player.give_item(), "An empty inventory should accept a pickup") and passed
	passed = _check(player.give_item() and player.reserve_item_name == "Slipstream",
		"A second pickup should fill the reserve") and passed
	passed = _check(not player.give_item() and player.item_name == "Turbo"
		and player.reserve_item_name == "Slipstream", "A full inventory should retain both items") and passed
	player.step(STEP, 1.0, 0.0, false, true, false)
	passed = _check(player.boost_time > 0.0 and player.item_name == "Slipstream"
		and player.reserve_item_name.is_empty(), "Using Turbo should boost and promote the reserve") and passed
	var opponent := Kart.new()
	root.add_child(opponent)
	opponent.setup(route, 1, Color.BLUE, true)
	opponent.position = player.position
	for frame in 10:
		Kart.resolve_contacts([player, opponent])
	passed = _check(player.position.distance_to(opponent.position) > 1.6, "Overlapping karts should separate") and passed
	opponent.position = player.position + Vector3(sin(player.heading), 0.0, cos(player.heading))
	player.speed = 18.0
	var impacts: Array[float] = []
	Kart.resolve_contacts([player, opponent], func(_position: Vector3, magnitude: float): impacts.append(magnitude))
	passed = _check(impacts.size() == 1 and impacts[0] > 0.0 and impacts[0] <= 1.0, "Closing karts should report one normalized impact") and passed
	player.setup(route, 0, Color.ORANGE, false)
	player.progress = 10.0
	player._place_on_route(player.progress, 0.0)
	player.speed = 15.0
	player.item_name = "Slipstream"
	opponent.progress = 4.0
	opponent._place_on_route(opponent.progress, 0.0)
	opponent.speed = 16.0
	player.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([player, opponent])
	passed = _check(player.item_name == "Slipstream", "Slipstream should be held when no rival is ahead") and passed
	opponent.progress = 17.0
	opponent._place_on_route(opponent.progress, -0.15)
	player.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([player, opponent])
	Kart.update_item_visuals([player, opponent])
	passed = _check(player.item_name.is_empty() and player.slipstream_target == 1 and player.speed > 18.0 and opponent.speed < 13.0, "Slipstream should take speed from the next rival") and passed
	passed = _check(player._draft_streaks[0].visible, "A successful Slipstream should render a wake between karts") and passed
	player.slipstream_time = 0.0
	Kart.update_item_visuals([player, opponent])
	passed = _check(not player._draft_streaks[0].visible, "Slipstream wake should disappear when it expires") and passed
	opponent.free()

	player.setup(route, 0, Color.ORANGE, false)
	player.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(is_zero_approx(player.lap_time), "The first lap clock starts at the line") and passed
	for frame in 60:
		player.step(STEP, 1.0, 0.0, false, false, false)
	var lap_before_reverse := player.lap_time
	for frame in 240:
		player.step(STEP, -1.0, 0.0, false, false, false)
	passed = _check(player.progress < 0.0 and is_equal_approx(player.lap_time, lap_before_reverse + 240 * STEP), "Reversing behind the start line should keep the lap clock running") and passed

	for side in [-1, 1]:
		player.setup(route, 0, Color.ORANGE, false)
		var center := player.sample_route(0.0)
		var width: float = player.road_half_width - Kart.RAIL_MARKER_DEPTH - Kart.KART_RADIUS
		player.position = center + Vector3(0.0, 0.04, side * (width - 0.3))
		player.heading = 0.0 if side > 0 else PI
		player._travel_heading = player.heading
		var impact_heading := player.heading
		player.speed = 26.0
		player.step(0.27, 1.0, 0.0, false, false, false)
		passed = _check(player.wall_impact > 0.3, "Swept high-speed movement should report a wall collision") and passed
		passed = _check(player.speed < Kart.TOP_SPEED, "A nose-in wall collision should slow the kart") and passed
		var bounded := true
		var after_impact: float = player.progress
		for frame in 240:
			player.step(STEP, 1.0, 0.0, false, false, false)
			var projection := player._track_projection(player.position, player.progress)
			var lateral := Vector2(player.position.x - projection.x, player.position.z - projection.z)
			bounded = bounded and lateral.length() <= width + 0.03
		passed = _check(bounded, "Kart center should stay inside both physical rail boundaries") and passed
		passed = _check(is_zero_approx(angle_difference(impact_heading, player.heading)) and player.progress < after_impact + 2.0,
			"A nose-in wall impact should leave heading under player control and stall forward progress") and passed
		var before_steering := player.progress
		var escape_heading := PI * 0.5 + float(side) * 0.35
		for frame in 180:
			if absf(angle_difference(player.heading, escape_heading)) < 0.04:
				break
			player.step(STEP, 1.0, float(side), false, false, false)
		for frame in 24:
			player.step(STEP, 1.0, 0.0, false, false, false)
		var projection := player._track_projection(player.position, player.progress)
		var lateral := Vector2(player.position.x - projection.x, player.position.z - projection.z)
		passed = _check(lateral.length() < width - 0.5 and player.progress > before_steering + 2.0,
			"Steering inward under throttle should let the kart leave either rail and resume progress") and passed
	player.free()
	if passed:
		print("Kart tests passed.")
	quit(0 if passed else 1)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
	return condition
