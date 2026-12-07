extends SceneTree
## Fixed-step checks exercise the normal game scene and keyboard input path.

const EngineClass := preload("res://racing/engine_class.gd")
const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0
const RACE_TICKS := 250 * 60
var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if (args.size() < 2 or args.size() > 3 or not args[1].is_valid_int()
			or (args.size() == 3 and (not args[2].is_valid_int() or not EngineClass.PACE.has(args[2].to_int())))):
		push_error("Expected a JSON report path, integer seed, and optional engine class")
		quit(2)
		return
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	# Every kart is a CPU here, so a round must not end at the players' finish.
	game.prix_ends_with_players = false
	root.add_child(game)
	game.set_physics_process(false)
	var cc := args[2].to_int() if args.size() == 3 else EngineClass.DEFAULT_CC
	game.set_engine_class(cc)
	var runs := []
	for course in game.campus.titles.size():
		if not game.campus.is_course_selectable(course):
			continue
		var first_failure := failures.size()
		var title: String = game.campus.titles[course]
		print("Auditing ", title, " (seed ", args[1], ")")
		seed(args[1].to_int())
		# Use Grand Prix rules so all 12 karts can finish. Repeat the selected
		# course in an internal lineup to keep the audit independent.
		if not game._championship.start([course, course], range(Kart.RACE_GRID_SIZE), game.campus.titles.size()):
			check(false, title, "could not create the audit race")
			continue
		game._grand_prix_seed = maxi(1, randi())
		game._start_grand_prix_round(2)
		check(game.course == course, title, "the audit opened a different course")
		var controls := probe_controls(game, title)
		game.restart()
		var race := drive_race(game, title)
		runs.append({"track": title, "controls": controls, "race": race, "failures": failures.slice(first_failure)})
		game.open_menu()
		await process_frame
	game.queue_free()
	await create_timer(0.3).timeout
	var report := FileAccess.open(args[0], FileAccess.WRITE)
	if report == null:
		push_error("Could not write audit report: " + args[0])
		quit(2)
		return
	report.store_string(JSON.stringify({"seed": args[1].to_int(), "cc": cc, "tracks": runs, "failures": failures}, "\t") + "\n")
	report.close()
	print("Track audit: ", runs.size(), " courses, ", failures.size(), " failures")
	quit(int(not failures.is_empty()))


func probe_controls(game: Node, title: String) -> Dictionary:
	var kart: Node3D = game.karts[0]
	var at := straight_sample(kart)
	check(at >= 0.0, title, "no clear straight for the control probe")
	if at < 0.0:
		return {}
	stage(kart, at, 0.0)
	key(KEY_W, true)
	for tick in 30:
		step_player(game)
	var speed := float(kart.speed)
	check(speed >= 6.0 and speed <= 7.0, title, "half-second acceleration outside 6–7 m/s (%.2f)" % speed)

	stage(kart, at, 16.0)
	var from := float(kart.heading)
	key(KEY_A, true)
	for tick in 8:
		step_player(game)
	var turn := rad_to_deg(absf(angle_difference(from, kart.heading)))
	from = kart.heading
	key(KEY_A, false)
	for tick in 8:
		step_player(game)
	var release := rad_to_deg(absf(angle_difference(from, kart.heading)))
	check(turn >= 4.8 and turn <= 6.8, title, "steering outside 4.8–6.8° per eight ticks (%.2f)" % turn)
	check(release < 5.0 and absf(kart._steer_response) < 0.01, title, "steering stays engaged after release")
	key(KEY_W, false)

	stage(kart, at, 17.0)
	key(KEY_SPACE, true)
	key(KEY_A, true)
	step_player(game)
	var drift_sign: float = kart._drift_sign
	from = kart._travel_heading
	key(KEY_A, false)
	key(KEY_D, true)
	for tick in 16:
		step_player(game)
	var drift := rad_to_deg(angle_difference(from, kart._travel_heading) * drift_sign)
	check(kart.drifting and drift >= 2.0 and drift <= 16.0,
		title, "countersteer travel angle outside 2–16° (%.2f)" % drift)
	key(KEY_D, false)
	key(KEY_SPACE, false)
	step_player(game)
	check(not kart.drifting and kart.boost_time == 0.0, title, "straight-line drift release gives a boost")
	return {"speed_after_500ms_mps": speed, "steering_deg_8_ticks": turn,
		"release_deg_8_ticks": release, "countersteer_drift_deg_16_ticks": drift}


func straight_sample(kart: Node3D) -> float:
	for sample in range(12, floori(kart.get_route_length()) - 18, 3):
		var at := float(sample)
		var tangent: float = kart._route_heading(at)
		if absf(kart.sample_route(at + 10.0).y - kart.sample_route(at).y) > 0.15:
			continue
		var clear := true
		for offset in [-3.0, 3.0, 6.0, 10.0]:
			if absf(angle_difference(tangent, kart._route_heading(at + offset))) > 0.035:
				clear = false
		for device: Vector2i in kart._course_devices:
			if absf(kart._device_distance(device.x) - at) < 15.0:
				clear = false
		if clear:
			return at
	return -1.0


func stage(kart: Node3D, at: float, speed: float) -> void:
	kart._recovery_progress = at
	kart._recover()
	kart.speed = speed


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func step_player(game: Node) -> void:
	var input: Array = game.controls(0)
	game.karts[0].step(STEP, input[0], input[1], input[2], input[3], false, input[5])


func drive_race(game: Node, title: String) -> Dictionary:
	var drivers: Array[Dictionary] = []
	var length: float = game.karts[0].get_route_length()
	for kart in game.karts:
		kart._bot = true
		drivers.append({"progress_m": kart.progress, "last_advance_s": 0.0,
			"lap": kart.lap, "skipped_lap": false, "glider": false, "air_time_s": 0.0,
			"hard_rail_hits": 0, "touching_rail": false, "coins_peak": 0, "item_pickup": false,
			"stall_at_m": null, "invalid_state": false})
	for tick in ceili(RACE_TICKS / game.race_pace):
		game._physics_process(STEP)
		if game.state == "results":
			break
		if game.state != "race":
			continue
		for i in game.karts.size():
			sample_driver(game.karts[i], drivers[i], game.elapsed * game.race_pace)

	var times := PackedFloat64Array()
	var has_glider: bool = game.campus.course_devices.any(func(device): return device.y == Kart.CourseDevice.GLIDER)
	for i in drivers.size():
		var kart: Node3D = game.karts[i]
		var row := drivers[i]
		var crossing: float = game.finish_times.get(i, 0.0)
		row.finish_s = crossing
		row.bot_skill = Kart.BotSkill.keys()[kart.bot_skill]
		row.tricks = kart._trick_sequences.x + kart._trick_sequences.y
		row.laps = kart.lap if kart.finished else maxi(0, kart.lap - 1)
		if crossing > 0.0:
			times.append(crossing)
		var label := "kart %d" % (i + 1)
		check(not row.invalid_state, title, label + " develops non-finite state")
		if row.stall_at_m != null:
			check(false, title, "%s stalls over 8s near %.1f m" % [label, row.stall_at_m])
		check(not row.skipped_lap and row.laps == Kart.RACE_LAPS and crossing > 0.0,
			title, label + " fails to finish and register every lap")
		check(not has_glider or row.glider, title, label + " misses the glider")
		check(row.hard_rail_hits <= 12, title, label + " exceeds 12 hard rail contacts")
		for field in ["touching_rail", "lap", "last_advance_s"]:
			row.erase(field)
	check(game.state == "results", title, "race does not reach results")
	check(drivers.any(func(row): return row.item_pickup), title, "no kart reaches an item pickup")
	check(drivers.any(func(row): return row.coins_peak > 0), title, "no kart collects a coin")
	times.sort()
	var fastest := times[0] if not times.is_empty() else 0.0
	var slowest := times[-1] if not times.is_empty() else 0.0
	var pace := length * Kart.RACE_LAPS / fastest if fastest > 0.0 else 0.0
	var normalized_pace: float = pace / game.race_pace
	check(normalized_pace >= 13.0 and normalized_pace <= 29.0, title,
		"winner's class-adjusted pace outside 13–29 m/s (%.2f)" % normalized_pace)
	print("  %.0f m/lap | %d/%d finished | %.1f–%.1fs | %.1f m/s winning pace" %
		[length, times.size(), drivers.size(), fastest, slowest, pace])
	return {"lap_length_m": length, "finish_count": times.size(), "fastest_finish_s": fastest,
		"slowest_finish_s": slowest, "winning_pace_mps": pace, "drivers": drivers}


func sample_driver(kart: Node3D, row: Dictionary, elapsed: float) -> void:
	if not kart.position.is_finite() or not is_finite(kart.progress) or not is_finite(kart.speed):
		row.invalid_state = true
		return
	if kart.finished:
		return
	if kart.progress > row.progress_m + 0.25:
		row.progress_m = kart.progress
		row.last_advance_s = elapsed
	elif elapsed - row.last_advance_s > 8.0 and row.stall_at_m == null:
		row.stall_at_m = kart.progress
	if kart.lap != row.lap:
		row.skipped_lap = row.skipped_lap or kart.lap != row.lap + 1
		row.lap = kart.lap
	row.glider = row.glider or kart._gliding
	row.air_time_s += STEP if kart._airborne() else 0.0
	var hard_hit: bool = kart.wall_impact >= 0.55
	row.hard_rail_hits += int(hard_hit and not row.touching_rail)
	row.touching_rail = hard_hit
	row.coins_peak = maxi(row.coins_peak, kart.coins)
	row.item_pickup = row.item_pickup or kart._last_pickup >= 0


func check(ok: bool, title: String, problem: String) -> void:
	if not ok:
		var message := title + ": " + problem
		failures.append(message)
		push_error(message)
