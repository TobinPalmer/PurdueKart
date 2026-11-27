extends SceneTree

const STEP := 1.0 / 60.0
const EngineClass := preload("res://racing/engine_class.gd")
var errors := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.handling_path = ""
	game.graphics_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	var previous_distance := 0.0
	for cc: int in EngineClass.PACE:
		game.ui._pick_engine_class(cc)
		game.start_time_trial(2)
		game._physics_process(3.01)
		check(game.state == "race" and game.race_cc == cc, "Menu engine class starts the selected race")
		var kart: Node3D = game.karts[0]
		var start: float = kart.progress
		kart.boost_time = 2.0
		key(true)
		for tick in 60:
			game._physics_process(STEP)
		key(false)
		var distance: float = kart.progress - start
		check(distance > previous_distance, "Higher cc moves the kart farther in one second")
		check(is_equal_approx(game.elapsed, 1.0), "Race results count real seconds")
		check(is_equal_approx(kart.boost_time, 2.0 - EngineClass.multiplier(cc)), "Boost timers follow the class pace")
		previous_distance = distance
		game.finish_times[0] = 100.0
		game._show_trial_results()
		check(game.records.has_section_key(game._trial_record_section(), game._record_key()), "Trial stores a class-specific record")
		game.open_menu()
	check(game.records.get_section_keys(game._trial_record_section()).size() == EngineClass.PACE.size(),
		"Each class has an independent record")
	game.queue_free()
	await create_timer(0.3).timeout
	print("Engine class failures: ", errors)
	quit(int(errors != 0))


func key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)
