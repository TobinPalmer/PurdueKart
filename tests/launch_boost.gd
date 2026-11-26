extends SceneTree

const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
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
	game.queue_free()
	await create_timer(0.4).timeout
	if _errors == 0:
		print("Launch boost checks passed")
	quit(int(_errors > 0))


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
