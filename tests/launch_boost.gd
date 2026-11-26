extends SceneTree

const EngineClass := preload("res://racing/engine_class.gd")
const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.handling_path = ""
	root.add_child(game)
	game.set_physics_process(false)

	game.start_race(0, 2)
	_key(KEY_W, true)
	_advance_until(game, 2)
	_key(KEY_UP, true)
	_advance_until(game, 1)
	_check(game.karts[1].speed == 0.0 and game.karts[1].boost_time == 0.0,
		"Racers stay stationary before GO")
	_advance_until(game, 0)
	_check(game.karts[0].boost_time == 0.0 and game.karts[0].speed == 0.0,
		"Holding accelerate during 3 does not earn a boost")
	_check(game.karts[1].boost_time > 0.0 and is_equal_approx(game.karts[1].speed, 7.5),
		"Only the player who starts holding accelerate during 2 boosts at GO")
	for kart in game.karts.slice(2):
		var expert: bool = kart.bot_skill == Kart.BotSkill.EXPERT
		_check((kart.boost_time > 0.0) == expert, "Only Expert CPUs earn the automatic boost")
		if expert:
			_check(is_equal_approx(kart.speed, 7.5) and is_equal_approx(kart.boost_time, 0.48),
				"Experts use the same modest launch boost as players")
	_key(KEY_W, false)
	_key(KEY_UP, false)

	game.restart()
	_advance_until(game, 2)
	_key(KEY_UP, true)
	game._physics_process(STEP)
	_key(KEY_UP, false)
	_advance_until(game, 1)
	_key(KEY_W, true)
	_advance_until(game, 0)
	_check(game.karts[0].boost_time == 0.0 and game.karts[1].boost_time == 0.0,
		"Late presses and releasing before GO do not boost after replay")
	_key(KEY_W, false)

	game.start_time_trial(0)
	_advance_until(game, 2)
	_key(KEY_W, true)
	_advance_until(game, 0)
	_check(game.karts[0].boost_time > 0.0 and is_equal_approx(game.karts[0].speed, 7.5)
		and game.karts[0].item_name == "Turbo", "Time Trial launch does not spend an item")
	_key(KEY_W, false)
	game.set_engine_class(EngineClass.DEFAULT_CC)
	_check_grid_traffic(game, 1, 42, 3.5)
	_check_grid_traffic(game, 2, 11, 4.5)
	game.queue_free()
	await create_timer(0.4).timeout
	if _errors == 0:
		print("Launch boost checks passed")
	quit(int(_errors > 0))


func _check_grid_traffic(game: Node, player_count: int, race_seed: int, seconds: float) -> void:
	for course in game.campus.titles.size():
		seed(race_seed)
		game.start_race(course, player_count)
		var title: String = game.campus.titles[course]
		for i in game.karts.size():
			var kart = game.karts[i]
			_check(absf(kart._bot_offset) < kart._corridor_radius(kart.progress), title + " grid stays inside the road")
			for j in range(i + 1, game.karts.size()):
				_check(Kart._contact_displacement(kart, game.karts[j]).is_zero_approx(), title + " grid slots do not overlap")
		_advance_until(game, 0)
		# The front players deliberately stay off the throttle.
		for frame in roundi(seconds / STEP):
			game._physics_process(STEP)
		var slowest_progress := INF
		for kart in game.karts.slice(player_count):
			slowest_progress = minf(slowest_progress, kart.progress)
		_check(slowest_progress > 3.0, "%s: all CPUs clear %d stopped players in %.1f s (last at %.1f m)"
			% [title, player_count, seconds, slowest_progress])
		print("%s with %d stopped players: last CPU %.1f m past the line" % [title, player_count, slowest_progress])


func _advance_until(game: Node, display: int) -> void:
	for frame in 200:
		if (display == 0 and game.state == "race") or (display > 0 and ceili(game.countdown) == display):
			return
		game._physics_process(STEP)
	_check(false, "Countdown did not reach %d" % display)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
