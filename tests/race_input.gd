extends SceneTree

const STEP := 1.0 / 60.0
const ItemField := preload("res://racing/item_field.gd")
const ItemCatalog := preload("res://racing/item_catalog.gd")
const ResultsBoard := preload("res://ui/results_board.gd")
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
