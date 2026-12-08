extends SceneTree
## Exercise recording and replay through the actual Time Trial lifecycle.

const Game := preload("res://main.tscn")
const Ghost := preload("res://racing/trial_ghost.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const STEP := 1.0 / 60.0

var _failures := 0
var _records_path := "user://trial-ghost-test-%d.cfg" % OS.get_process_id()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := _build_game()
	game.start_time_trial(2)
	_check(not is_instance_valid(game._ghost_kart), "A first trial starts without a ghost")
	game.karts[0]._bot = true
	for tick in 14400:
		game._physics_process(STEP)
		if game.state == "results":
			break
	_check(game.state == "results", "The reference trial completes on the regular race clock")
	var section: String = game._trial_ghost_section()
	var key: String = game._record_key()
	var saved := ConfigFile.new()
	_check(saved.load(_records_path) == OK and saved.has_section_key(section, key),
		"Completing a new personal best saves the ghost with the race time")
	var recorded: Dictionary = saved.get_value(section, key, {})
	var splits: PackedFloat64Array = recorded.get("splits", PackedFloat64Array())
	_check(splits.size() == 3 and is_equal_approx(splits[-1], game.finish_times[0]),
		"The three saved cumulative splits include the race finish")
	game.queue_free()
	await create_timer(0.35).timeout

	game = _build_game()
	game.start_time_trial(2)
	var ghost: Node3D = game._ghost_kart
	_check(is_instance_valid(ghost) and game.karts.size() == 1,
		"A fresh game loads the ghost outside the physics field")
	if is_instance_valid(ghost):
		_check(not ghost.visible, "The ghost stays hidden on the grid")
		game.elapsed = 1.5
		game._update_trial_ghost()
		_check(ghost.visible and ghost.position.distance_to(game.karts[0].position) > 1.5,
			"The personal best advances even when the player stays parked")
		var before_pause := ghost.position
		game.state = "paused"
		game._physics_process(0.5)
		_check(is_equal_approx(game.elapsed, 1.5) and ghost.position == before_pause,
			"Pausing freezes the reference alongside the race clock")
		game.elapsed = game._ghost_finish + 0.1
		game._update_trial_ghost()
		_check(not ghost.visible, "The ghost disappears after its finish")
	if splits.size() == 3:
		var clock: RaceHud.RaceClock = game.ui._hud[0].trial_split
		_cross_lap(game, 1, splits[0] - 1.0)
		_check(clock.split_text == "−1.000" and clock._split_color == RaceHud.AHEAD,
			"A faster split appears in green alongside the live clock, as \"−1.000\" not \"%s\"" % clock.split_text)
		_cross_lap(game, 2, splits[1] + 0.65)
		_check(clock.split_text == "+0.650" and clock._split_color == RaceHud.BEHIND,
			"The next split replaces the previous comparison, in red as \"+0.650\" not \"%s\"" % clock.split_text)
	var best: float = game.records.get_value(game._trial_record_section(), key)
	# Beating the best names the new record on the HUD once FINISH! clears; a slower run does not.
	var banner: RaceHud.RaceBanner = game.ui._hud[0].banner
	for faster: bool in [false, true]:
		game.finish_times[0] = best + (-1.0 if faster else 1.0)
		game._start_finish_view(0, 0)
		var named: bool = RaceHud.RaceBanner.Kind.RECORD in [banner.kind, banner._queued]
		_check(named == faster, "A %s finish %s a new record" % ["faster" if faster else "slower", "names" if faster else "never names"])
		banner.reset()
		game.ui._hud[0].finished = false
	game.finish_times[0] = best + 1.0
	game._show_trial_results()
	if splits.size() == 3:
		var results: Array = game.ui._content.find_children("*", "Label", true, false)
		_check(results.any(func(label): return label.text == "−1.000")
			and results.any(func(label): return label.text == "+0.650"),
			"Results retain the gaps from the completed lap crossings")
	_check(game.records.get_value(game._trial_record_section(), key) == best
		and game.records.get_value(section, key) == saved.get_value(section, key),
		"A slower result preserves both the personal best and its ghost")
	game.restart()
	await create_timer(0.35).timeout
	_check(is_instance_valid(game._ghost_kart) and game.ui._hud[0].trial_split.split_text.is_empty(),
		"Replay keeps the reference and clears the current split display")
	game.open_menu()
	game.set_engine_class(200)
	game.start_time_trial(2)
	_check(not is_instance_valid(game._ghost_kart), "A different engine class has its own ghost")
	game.open_menu()
	game.set_engine_class(150)
	game.records.set_value("time_trial_v4", "1", 140.0)
	game.start_time_trial(1)
	await create_timer(0.35).timeout
	_check(not is_instance_valid(game._ghost_kart)
		and not game.records.has_section_key(game._trial_record_section(), game._record_key())
		and game.records.get_value("time_trial_v4", "1") == 140.0,
		"An old course best stays saved and does not become the new layout's target")
	game.start_time_trial(2)
	await create_timer(0.35).timeout
	_check(is_instance_valid(game._ghost_kart), "Returning to the same course restores its ghost")
	game.start_race(2, 2)
	_check(not is_instance_valid(game._ghost_kart) and game.karts.size() == 12,
		"Starting a split-screen race clears the solo ghost")
	game.queue_free()
	await create_timer(0.35).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_records_path))

	var tape := Ghost.new()
	tape.begin(Vector4(0.0, 0.0, 0.0, deg_to_rad(175.0)))
	tape.capture(0.2, Vector4(2.0, 0.0, 0.0, deg_to_rad(-175.0)))
	var record := tape.record(42, 0.2)
	_check(not tape.load_reference(record, 12, 0.2), "A changed route invalidates the recording")
	_check(tape.load_reference(record, 42, 0.2), "A matching route loads the recording")
	_check(is_inf(tape.split_delta(0, 0.15)), "Legacy ghosts can replay without split metadata")
	record.splits = PackedFloat64Array([0.1, 0.08, 0.2])
	_check(tape.load_reference(record, 42, 0.2) and is_inf(tape.split_delta(0, 0.15)),
		"Malformed split metadata does not invalidate the ghost or yield a gap")
	record.splits = PackedFloat64Array([0.1, 0.15, 0.2])
	_check(tape.load_reference(record, 42, 0.2) and is_equal_approx(tape.split_delta(1, 0.17), 0.02),
		"A split delta compares elapsed time from GO rather than individual lap duration")
	var pose := tape.pose_at(0.1)
	_check(is_equal_approx(pose.x, 1.0) and cos(pose.w) < -0.99,
		"The ghost interpolates position and takes the short path across the heading seam")
	print("Time Trial ghost failures: ", _failures)
	quit(int(_failures > 0))


func _cross_lap(game: Node, lap: int, time: float) -> void:
	var kart: Node3D = game.karts[0]
	kart.lap = lap
	kart.progress = kart.get_route_length() * lap - 0.10
	kart._place_on_route(kart.progress, 0.0)
	kart.speed = 20.0
	game.state = "race"
	game.elapsed = time - STEP
	game._physics_process(STEP)


func _build_game() -> Node:
	var game := Game.instantiate()
	game.records_path = _records_path
	game.graphics_path = ""
	game.handling_path = ""
	root.add_child(game)
	game.set_engine_class(150)
	game.set_physics_process(false)
	return game


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
