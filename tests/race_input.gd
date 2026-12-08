extends SceneTree

const STEP := 1.0 / 60.0
const ItemField := preload("res://racing/item_field.gd")
const ItemCatalog := preload("res://racing/item_catalog.gd")
const ResultsBoard := preload("res://ui/results_board.gd")
const TouchControls := preload("res://ui/touch_controls.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(0, 2)
	game.state = "race"

	_key(KEY_C, true)
	_tap(KEY_U)
	_key(KEY_C, false)
	_tap(KEY_CTRL)
	var first: Array = game.controls(0)
	var second: Array = game.controls(1)
	_check(first[3] and first[6] and not first[5], "A quick rearward item tap preserves its direction")
	_check(second[5] and not second[3], "A quick Player 2 trick tap reaches only its own driver")
	first = game.controls(0)
	second = game.controls(1)
	_check(not first[3] and not second[5], "Buffered presses fire only once")

	game.karts[0].store_item("Turbo")
	_tap(KEY_E)
	game._physics_process(STEP)
	_check(game.karts[0].item_name == "Turbo" and game.karts[0].boost_time == 0.0,
		"The old E binding leaves the item equipped")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(game.karts[0].item_name.is_empty() and game.karts[0].boost_time > 0.0,
		"A complete tap between ticks uses the held item in the actual race loop")

	game.karts[1].store_item("Bank Shot")
	_key(KEY_ENTER, true)
	game._physics_process(STEP)
	_check(game.karts[1].item_trailed and not game.karts[0].item_trailed,
		"Holding Player 2's item key trails only Player 2's item")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_key(KEY_ENTER, false)
	game.resume_race()
	game._physics_process(STEP)
	_check(not game.karts[1].item_trailed and game.karts[1].item_name == "Bank Shot",
		"Pausing cancels a held item without spending it on release")

	_tap(KEY_U)
	var race_time: float = game.elapsed
	root.focus_exited.emit()
	game._physics_process(STEP)
	_check(game.state == "paused" and game.elapsed == race_time, "Losing focus pauses a local race")
	game.resume_race()
	first = game.controls(0)
	_check(game.state == "race" and not first[3], "Resuming clears an item tap from before the pause")

	game.networked = true
	root.focus_exited.emit()
	_check(game.state == "race", "Losing focus leaves the other LAN driver's race running")
	game.networked = false
	_check_triple_items(game)
	_check_threat_hud(game)

	game.finish_times = {0: 45.0, 1: 46.0}
	game.end_race()
	var results: Array[Node] = game.ui._content.find_children("*", "Label", true, false)
	# Each row's time is its last label. Karts still short of a lap show none at all.
	var times: Array[String] = []
	for plate: Node in game.ui._content.find_children("*", "Control", true, false):
		if plate is ResultsBoard.RowPlate:
			var labels: Array[Node] = plate.find_children("*", "Label", true, false)
			times.append((labels.back() as Label).text if not labels.is_empty() else "?")
	_check(times.size() == game.karts.size() and times[0] == "0:45.000" and times[1] == "0:46.000"
		and times.slice(2).all(func(time: String): return time.is_empty())
		and not results.any(func(label: Label): return label.text.contains("--") or label.text.begins_with("Racing ·")),
		"Results leave the time blank for karts still on the course: %s" % [times])
	game.queue_free()
	await create_timer(0.3).timeout
	_check_tilt_orientations()
	await _check_touch_controls()
	print("Race input and results verification failures: ", _failures)
	quit(int(_failures > 0))


func _check_triple_items(game: Node) -> void:
	for i in game.karts.size():
		var kart = game.karts[i]
		kart._bot = false
		kart.progress = 20.0 + 22.0 * i
		kart._place_on_route(kart.progress, 0.0)
	var player = game.karts[0]
	for item in ["Turbo Trio", "Marker Trio", "Bank Trio", "Finder Trio"]:
		player.consume_item()
		player.item_cooldown = 0.0
		game.item_field.clear()
		_key(KEY_U, true)
		game._step_race(STEP, STEP)
		player.store_item(item)
		game._step_race(STEP, STEP)
		_check(player.item_trailed and player.item_charges == 3 and player._held_item._model.get_child_count() == 3,
			"Holding U before equipping %s shows all three charges behind the kart" % item)
		var camera: Camera3D = game.cameras[0]
		var separation := camera.get_viewport().get_visible_rect().size.x * 0.025
		var previous := Vector2(-INF, -INF)
		for prop in player._held_item._model.get_children():
			var screen := camera.unproject_position(prop.global_position)
			_check(camera.is_position_in_frustum(prop.global_position) and screen.distance_to(previous) > separation,
				"%s has separated trail props in the normal chase view" % item)
			previous = screen
		_key(KEY_U, false)
		game._step_race(STEP, STEP)
		_check(not player.item_trailed and player.item_charges == 2, "Releasing U spends one charge of %s" % item)
	game.item_field.clear()


func _check_threat_hud(game: Node) -> void:
	var first: Vector3 = game.karts[0].position
	game.item_field.configure_route(PackedVector3Array())
	game.item_field.spawn(ItemField.Kind.RICOCHET, 1, first + Vector3.FORWARD * 12.0, Vector3.BACK)
	game.item_field.advance(STEP, [])
	game.item_field.show_explosion(first, ItemField.Kind.TIMED_BLAST)
	game.karts[1].item_autopilot = 1.0
	game.refresh_hud()
	_check(game.ui._hud[0].shell_alert.visible and not game.ui._hud[1].shell_alert.visible
		and game.ui._minimaps[0].warned and not game.ui._minimaps[1].warned,
		"The shell warning and driver ring appear only in the threatened player's pane")
	for map in game.ui._minimaps:
		_check(map.items.size() == 1 and int(map.items[0].w) == ItemCatalog.Role.RICOCHET and map.blasts.size() == 1
			and map.kart_items[1] == ItemCatalog.Role.AUTOPILOT,
			"All minimaps show the active shell and the Bullet Bill racer")
	game.item_field.clear()
	game.karts[1].item_autopilot = 0.0
	game.refresh_hud()
	_check(not game.ui._hud[0].shell_alert.visible and game.ui._minimaps[0].items.is_empty()
		and game.ui._minimaps[0].blasts.is_empty() and game.ui._minimaps[0].kart_items[1] == ItemCatalog.Role.NONE,
		"The badge and item markers disappear when the threats expire")


## Gravity in screen coordinates for a landscape phone rolled clockwise by angle.
func _screen_gravity(angle: float) -> Vector3:
	return Vector3(sin(angle), -cos(angle), -0.3).normalized() * 9.8


## The same reading as some devices report it, in the portrait (natural) frame.
func _natural_gravity(angle: float, frame: int) -> Vector3:
	var screen := _screen_gravity(angle)
	if frame == TouchControls.SensorFrame.NATURAL_LANDSCAPE:
		return Vector3(screen.y, -screen.x, screen.z)
	return Vector3(-screen.y, screen.x, screen.z)


func _check_tilt_orientations() -> void:
	var tilt := 0.35
	for frame: int in [TouchControls.SensorFrame.SCREEN, TouchControls.SensorFrame.NATURAL_LANDSCAPE,
			TouchControls.SensorFrame.NATURAL_REVERSE_LANDSCAPE]:
		var name: String = TouchControls.SensorFrame.keys()[frame]
		var level := _screen_gravity(0.0) if frame == TouchControls.SensorFrame.SCREEN else _natural_gravity(0.0, frame)
		_check(TouchControls.detect_frame(level, TouchControls.SensorFrame.SCREEN) == frame,
			"A level landscape reading identifies the %s sensor frame" % name)
		for side: float in [1.0, -1.0]:
			var raw := _screen_gravity(tilt * side) if frame == TouchControls.SensorFrame.SCREEN \
				else _natural_gravity(tilt * side, frame)
			var steer := TouchControls.tilt_to_steer(
				TouchControls.tilt_angle(TouchControls.screen_gravity(raw, frame)), 0.0, 1.0, 0.08)
			_check(signf(steer) == side and absf(steer) > 0.5,
				"Tilting %s in the %s frame steers %s" % ["right" if side > 0 else "left", name, "right" if side > 0 else "left"])
	# Turning the phone around mid-race keeps right as right.
	var touch := TouchControls.new()
	touch.tilt_hardware = true
	touch.sample_tilt(_natural_gravity(0.0, TouchControls.SensorFrame.NATURAL_LANDSCAPE), 1.0)
	touch.sample_tilt(_natural_gravity(tilt, TouchControls.SensorFrame.NATURAL_LANDSCAPE), 1.0)
	var before: float = touch.tilt_steer()
	touch.sample_tilt(_natural_gravity(0.0, TouchControls.SensorFrame.NATURAL_REVERSE_LANDSCAPE), 1.0)
	touch.sample_tilt(_natural_gravity(tilt, TouchControls.SensorFrame.NATURAL_REVERSE_LANDSCAPE), 1.0)
	_check(before > 0.5 and touch.tilt_steer() > 0.5, "Rotating into the other landscape keeps the tilt direction")
	# Centering makes the held angle straight; smoothing damps a single jolt.
	touch.sample_tilt(_screen_gravity(0.2), 1.0)
	touch.center_tilt()
	touch.sample_tilt(_screen_gravity(0.2), 1.0)
	_check(is_zero_approx(touch.tilt_steer()), "Center tilt treats the current angle as straight")
	touch.sample_tilt(_screen_gravity(0.2 + tilt), STEP)
	_check(touch.tilt_steer() > 0.0 and touch.tilt_steer() < 0.5, "Tilt smoothing eases toward a sudden change")
	touch.free()


func _check_touch_controls() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	game.controls_path = "user://race_input_controls.cfg"
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(0, 1)
	game.state = "race"
	game._sync_touch()
	var touch = game.touch
	touch.touch_seen = false
	touch._refresh()
	_check(not touch.is_driving(), "The touch overlay stays hidden without a touchscreen")
	game.set_touch_settings({"steering": TouchControls.STEERING_STICK})

	_key(KEY_W, true)
	_key(KEY_D, true)
	_key(KEY_SPACE, true)
	var keys: Array = game.controls(0, false)
	for code: Key in [KEY_W, KEY_D, KEY_SPACE]:
		_key(code, false)
	var layout: Dictionary = touch._layout()
	_touch(9, Vector2.ONE, true)
	_touch(9, Vector2.ONE, false)
	_check(touch.is_driving() and touch.visible, "A touch shows the overlay during a solo race")
	_touch(0, layout.accelerate.center, true)
	_touch(1, layout.drift.center, true)
	_touch(2, layout.stick_home, true)
	_drag(2, layout.stick_home + Vector2(TouchControls.STICK_RADIUS * layout.scale * 1.5, 0.0))
	var touched: Array = game.controls(0, false)
	_check(touched.slice(0, 3) == keys.slice(0, 3),
		"Touch gas, drift and a full stick push match W, Space and D: %s vs %s" % [touched.slice(0, 3), keys.slice(0, 3)])
	for index in 3:
		_touch(index, Vector2.ZERO, false)
	_check(game.controls(0, false).slice(0, 3) == [0.0, -0.0, false], "Lifting every finger releases the controls")

	game.controls(0)
	_key(KEY_U, true)
	var key_item: Array = game.controls(0)
	_key(KEY_U, false)
	game.controls(0)
	_touch(0, layout.item.center, true)
	var touch_item: Array = game.controls(0)
	_touch(0, Vector2.ZERO, false)
	game.controls(0)
	_check(touch_item[3] == key_item[3] and touch_item[7] == key_item[7] and touch_item[3],
		"The touch item button presses and holds like U")
	_touch(0, layout.look_behind.center, true)
	_touch(1, layout.item.center, true)
	_touch(1, Vector2.ZERO, false)
	var rear: Array = game.controls(0)
	_check(rear[3] and rear[6] and game._look_behind_pressed(0), "Look behind with an item tap throws backward")
	_touch(0, Vector2.ZERO, false)
	_touch(0, layout.trick.center, true)
	_touch(0, Vector2.ZERO, false)
	_check(game.controls(0)[5], "A quick trick tap between ticks still counts")

	game.karts[0].store_item("Bank Shot")
	_touch(0, layout.item.center, true)
	game._physics_process(STEP)
	_check(game.karts[0].item_trailed, "Holding the touch item button trails the item")
	_touch(0, Vector2.ZERO, false)
	game._physics_process(STEP)
	_check(not game.karts[0].item_trailed and game.karts[0].item_name.is_empty(), "Releasing the item button throws it")

	touch.tilt_hardware = true
	game.set_touch_settings({"steering": TouchControls.STEERING_TILT, "tilt_center": 0.0})
	touch.sample_tilt(_screen_gravity(0.6), 1.0)
	_key(KEY_D, true)
	var right_key: Array = game.controls(0, false)
	_key(KEY_D, false)
	_touch(9, Vector2.ONE, true)
	_touch(9, Vector2.ONE, false)
	_check(game.controls(0, false)[1] == right_key[1], "A full right tilt steers like D")
	touch.sample_tilt(_screen_gravity(0.02), 1.0)
	_check(game.controls(0, false)[1] == 0.0, "Tilts inside the dead zone drive straight")

	_touch(0, layout.pause.center, true)
	_touch(0, layout.pause.center, false)
	_check(game.state == "paused" and not touch.visible, "The touch pause button pauses and hides the overlay")
	_check(game.ui._overlay.find_child("PauseControls", true, false) is Button,
		"The pause menu offers touch controls settings on touch devices")
	game.resume_race()
	game._sync_touch()
	_check(touch.visible, "Resuming brings the overlay back")
	_key(KEY_W, true)
	_key(KEY_W, false)
	_check(not touch.is_driving() and not touch.visible, "Using the keyboard hides the touch overlay")

	game.open_menu()
	game.ui.set_touch_settings(touch.settings, true, true)
	game.ui._menu_go("options")
	var entry := game.ui._content.find_child("MenuControls", true, false) as Button
	_check(entry != null, "Touch devices open touch steering settings from Options > Controls")
	if entry:
		entry.pressed.emit()
		for button_name: String in ["TouchStick", "Raisetilt_sensitivity", "Raisetilt_dead_zone"]:
			(game.ui._overlay.find_child(button_name, true, false) as Button).pressed.emit()
		_check(touch.settings.steering == TouchControls.STEERING_STICK and touch.settings.tilt_sensitivity == 1.25
			and is_equal_approx(touch.settings.tilt_dead_zone, 0.1), "The Controls dialog changes steering and tilt settings")
		(game.ui._overlay.find_child("TouchBack", true, false) as Button).pressed.emit()
	var saved := ConfigFile.new()
	_check(saved.load(game.controls_path) == OK and saved.get_value("touch", "steering") == TouchControls.STEERING_STICK
		and saved.get_value("touch", "tilt_sensitivity") == 1.25, "Touch settings are saved with the other settings")
	DirAccess.remove_absolute(game.controls_path)
	game.queue_free()
	await create_timer(0.3).timeout


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = root.get_final_transform() * at
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = root.get_final_transform() * at
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
