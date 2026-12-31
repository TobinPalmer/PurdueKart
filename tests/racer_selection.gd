extends SceneTree
## Verify saved racer choices reach the local grid and affect the physics.

const Race := preload("res://main.tscn")
const Kart := preload("res://racing/kart.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const TEST_ROUTE := [Vector3.ZERO, Vector3(0, 0, 300), Vector3(300, 0, 300), Vector3(300, 0, 0)]
const STEP := 1.0 / 60.0
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := "user://racer_selection_%d.cfg" % OS.get_process_id()
	var legacy := ConfigFile.new()
	legacy.set_value("drivers", "player_1", 7)
	legacy.set_value("drivers", "player_2", 9)
	_check(legacy.save(path) == OK, "Create an old driver-only save")
	var game = _open_game(path)
	_check(game._selected_drivers.slice(0, 2) == PackedInt32Array([7, 9])
		and game._selected_drivers.size() == 4 and game._selected_karts[0] == KartCatalog.TEAM_KART,
		"Old driver IDs stay equipped with the default chassis")
	game.ui.driver_selection_requested.emit(0, DriverRoster.PETE)
	game.ui.kart_selection_requested.emit(0, KartCatalog.BOILERMAKER)
	game.ui.paint_selection_requested.emit(0, 2)
	game.ui.kart_selection_requested.emit(1, 4)
	game.ui.paint_selection_requested.emit(1, 5)
	game.ui.driver_selection_requested.emit(2, 10)
	game.ui.kart_selection_requested.emit(3, 1)
	game.ui.kart_selection_requested.emit(0, 99)
	game.start_race(0, 2)
	_check(game.karts[0].get_driver_model() == DriverRoster.PETE and game.karts[1].get_driver_model() == 9,
		"Only the selected player's driver changes")
	_check(game.karts[0].get_chassis() == KartCatalog.BOILERMAKER and game.karts[1].get_chassis() == 4,
		"Each player's selected chassis reaches the split-screen grid")
	_check(game.karts[0]._chassis_color == KartCatalog.PAINTS[2] and game.karts[1]._chassis_color == KartCatalog.PAINTS[5],
		"Each player's paint reaches their race kart")
	_check(DriverRoster.WEIGHTS[DriverRoster.PETE] == DriverRoster.Weight.MIDDLE,
		"Purdue Pete is a middleweight driver")
	game.queue_free()
	await process_frame
	game = _open_game(path)
	_check(game._selected_drivers.slice(0, 3) == PackedInt32Array([DriverRoster.PETE, 9, 10])
		and game._selected_karts == PackedInt32Array([KartCatalog.BOILERMAKER, 4, KartCatalog.TEAM_KART, 1])
		and game._selected_paints.slice(0, 2) == PackedInt32Array([2, 5]), "Four-slot loadouts survive reloading the save")
	game.queue_free()
	await process_frame
	_check_physics()
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "Clean up the test profile")
	await create_timer(0.3).timeout
	if _errors == 0:
		print("Racer selection and driving stats passed")
	quit(int(_errors > 0))


func _open_game(path: String) -> Node:
	var game = Race.instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = path
	root.add_child(game)
	game.set_physics_process(false)
	return game


func _check_physics() -> void:
	var kart := Kart.new()
	root.add_child(kart)
	const LIGHT_DRIVER := 6
	const HEAVY_DRIVER := 8
	kart.setup(PackedVector3Array(TEST_ROUTE), 0, Color.GOLD, false, 0, 0, LIGHT_DRIVER, 1)
	kart._place_on_route(10.0, 0.0)
	for tick in 30:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	var light_speed := kart.speed
	kart.set_driver_model(HEAVY_DRIVER)
	kart.speed = 0.0
	for tick in 30:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	_check(light_speed > kart.speed, "Driver weight changes acceleration in an equipped chassis")
	kart.set_chassis(KartCatalog.BOILERMAKER, Color.GOLD)
	kart.set_driver_model(DriverRoster.PETE)
	for tick in 140:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	var expected := Kart.TOP_SPEED * KartCatalog.stats_for(KartCatalog.BOILERMAKER, DriverRoster.PETE).x
	_check(is_equal_approx(kart.speed, expected), "The Boilermaker uses its catalog top speed in the untouched physics loop")
	var special := KartCatalog.stats_for(KartCatalog.BOILERMAKER, DriverRoster.PETE)
	for chassis in KartCatalog.NAMES.size():
		for driver in DriverRoster.TOTAL:
			var other := KartCatalog.stats_for(chassis, driver)
			_check(special.max(other) == special, "No pairing beats Purdue Pete in the Boilermaker Xtra Special")
			_check(other != special or (chassis == KartCatalog.BOILERMAKER and driver == DriverRoster.PETE),
				"Only Purdue Pete unlocks the Boilermaker's hidden stats")
	kart.queue_free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
