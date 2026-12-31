extends SceneTree

const STEP := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The headless window opens square, which would crop the 1280 x 720 layout.
	root.size = Vector2i(1280, 720)
	var game = preload("res://main.tscn").instantiate()
	game.records_path = ""
	game.drivers_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.ui._choose_players(4)
	game.ui.set_four_player_ready(false)
	_check(game.ui._four_player_launch.disabled, "Four-player setup asks for two controllers")
	game.ui.set_four_player_ready(true)
	_check(not game.ui._four_player_launch.disabled, "Connecting the controllers enables the race")
	game.ui._show_drivers(0)
	var selection = game.ui._overlay.get_node("RacerSelect")
	_check(selection._tabs.size() == 4, "All four racers have a loadout tab")
	game.set_driver_selection(2, 2)
	game.set_driver_selection(3, 3)
	game.ui.hide_pause()
	game.ui._start()
	await process_frame
	_check(game.state == "grid" and game.players == 4 and game.cameras.size() == 4
		and game.karts[2].get_driver_model() == 2 and game.karts[3].get_driver_model() == 3,
		"Launching from the menu builds a four-driver grid with their loadouts")

	for row in game.screens.get_children():
		_check(row is HBoxContainer and row.get_child_count() == 2, "The split-screen rows each hold two views")
	for slot in game.cameras.size():
		var view: SubViewport = game.cameras[slot].get_viewport()
		var effects: Control = game.ui._hud[slot].effects
		_check(view.world_3d == game.race_world and game.ui._minimaps[slot].local_index == slot
			and effects.position == Vector2((slot % 2) * 640.0, (slot / 2) * 360.0)
			and effects.size == Vector2(640.0, 360.0), "Each quadrant follows its own driver and HUD")

	var pads: Array[int] = [3, 9]
	game._assign_pads(pads)
	_axis(3, 0.4)
	_axis(9, 0.7)
	_check(game.controls(0, false)[0] == 0.0 and game.controls(1, false)[0] == 0.0
		and is_equal_approx(game.controls(2, false)[0], 0.4)
		and is_equal_approx(game.controls(3, false)[0], 0.7), "Each controller drives only its own kart")
	_key(KEY_W, true)
	_check(game.controls(0, false)[0] == 1.0 and game.controls(1, false)[0] == 0.0,
		"WASD controls Player 1")
	_key(KEY_W, false)
	_key(KEY_UP, true)
	_check(game.controls(0, false)[0] == 0.0 and game.controls(1, false)[0] == 1.0,
		"The arrow keys control Player 2")
	_key(KEY_UP, false)
	pads.erase(3)
	game._assign_pads(pads)
	_check(game.driver_pads[2] == -1 and game.driver_pads[3] == 9,
		"Disconnecting one controller leaves the other driver's assigned seat intact")
	pads.append(3)
	game._assign_pads(pads)

	game.countdown = 0.001
	game._physics_process(STEP)
	_check(game.state == "race" and game.audio._listener_ids == PackedInt32Array([0, 1, 2, 3]),
		"Countdown hands off to a race with four independent audio perspectives")
	for slot in 4:
		game.karts[slot].store_item("Turbo")
	var item := InputEventJoypadButton.new()
	item.device = 9
	item.button_index = game.ITEM_BUTTON
	item.pressed = true
	game._buffer_race_press(item)
	game._physics_process(STEP)
	_check(game.karts[3].item_name.is_empty() and game.karts[2].item_name == "Turbo"
		and game.karts[1].item_name == "Turbo" and game.karts[0].item_name == "Turbo",
		"Buffered item input reaches only the driver holding that controller")

	for slot in 3:
		game.finish_times[slot] = 1.0 + slot
		game.karts[slot].finished = true
	game._physics_process(STEP)
	_check(game.state == "race", "Results wait for the fourth local driver's finish")
	game.finish_times[3] = 4.0
	game.karts[3].finished = true
	# Every finish celebration has played out.
	game.elapsed = 4.0 + game.FINISH_HOLD
	game._physics_process(STEP)
	_check(game.state == "results", "All four finishes produce the normal race results")
	_axis(3, 0.0)
	_axis(9, 0.0)
	game.restart()
	_check(game.state == "grid" and game.players == 4 and game.cameras.size() == 4,
		"Replay preserves the four-player mode")
	game.open_menu()
	game.start_race(0, 2)
	_check(game.cameras.size() == 2 and game.screens.get_child(0) is SubViewportContainer,
		"Leaving four-player restores the stacked two-player views")
	game.queue_free()
	await process_frame
	print("Four-player race failures: ", failures)
	quit(int(failures > 0))


func _axis(device: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = JOY_AXIS_TRIGGER_RIGHT
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
