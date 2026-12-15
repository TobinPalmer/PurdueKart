extends SceneTree
## Run a host and a guest in separate processes with tests/grand_prix_lan.sh.

const Kart := preload("res://racing/kart.gd")
const Race := preload("res://main.tscn")
const FIRST_ORDER := [1, 0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const FINAL_ORDER := [0, 1, 3, 2, 4, 5, 6, 7, 8, 9, 10, 11]
const REPLAY_ORDER := [1, 2, 0, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const TIMEOUT_MS := 45000
# The guest process starts only after the host listens. On a busy machine its cold start can
# take most of a minute, so the first join and grid get a longer wait than later steps.
const JOIN_WAIT_MS := 180000
const TEST_PORT := 24721

class TestSession extends "res://net/session.gd":
	func host_game(_port: int = DEFAULT_PORT) -> Error:
		return super.host_game(TEST_PORT)

	func join_game(address: String, _port: int = DEFAULT_PORT) -> Error:
		return super.join_game(address, TEST_PORT)

var _game


func _initialize() -> void:
	# Headless runs are otherwise uncapped. Under load, Godot's audio mixer thread has crashed
	# reading playback bus details that the main thread had already freed, and an idle uncapped
	# loop replaces those details far more often than the game does. Run at a normal frame rate.
	Engine.max_fps = 60
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.is_empty() or arguments.size() > 2 or arguments[0] not in ["host", "client"]:
		_fail("Pass host or client [address] after --")
		return
	_game = Race.instantiate()
	_game.lan.free()
	_game.lan = TestSession.new()
	_game.records_path = ""
	_game.records.set_value("best_time", "1", 0.75)
	root.add_child(_game)
	if arguments[0] == "host":
		if not await _host():
			return
	else:
		if not await _guest(arguments[1] if arguments.size() == 2 else "127.0.0.1"):
			return
	_game.queue_free()
	await create_timer(0.3).timeout
	print("LAN Grand Prix %s passed" % arguments[0])
	quit()


func _host() -> bool:
	_game.set_engine_class(250)
	_game.ui.host_grand_prix_requested.emit(1)
	if not _check(_game.state == "network" and _game.lan.is_host, "Host Grand Prix menu opens the server"):
		return false
	print("LAN Grand Prix host listening")
	if not await _wait_for(func(): return _game.lan.connected, "Guest joins the Grand Prix host", JOIN_WAIT_MS):
		return false
	if not await _wait_for(func(): return _game.state == "grid", "Host receives the starting grid"):
		return false
	for i in range(2, _game.karts.size()):
		_game.karts[i]._bot = false
	if not await _wait_for(func(): return _game.state == "race", "Host launches the first race"):
		return false
	var host_kart = _game.karts[0]
	host_kart.progress = 100.0
	host_kart._place_on_route(host_kart.progress, 0.0)
	for i in range(2, _game.karts.size()):
		var kart = _game.karts[i]
		kart.progress = 45.0 + i * 3.0
		kart._place_on_route(kart.progress, 0.0)
	if not await _wait_for(func(): return _game.karts.size() == 12 and _game.karts[1].speed > 5.0,
			"Guest acceleration moves its own kart on the host"):
		return false
	if not _check(_game.state == "race" and _game.karts[0].speed == 0.0, "Guest input does not move the host kart"):
		return false
	_stage_finish(FIRST_ORDER, 1)
	if not await _wait_for(func(): return _game.lan.remote_controls()[3], "Guest confirms spectator selection"):
		return false
	if not _check(_game.state == "race" and _game.finish_times.size() == 1, "Host continues racing while the guest watches"):
		return false
	for place in range(2, FIRST_ORDER.size()):
		var kart = _game.karts[FIRST_ORDER[place]]
		var progress := 40.0 - float(place) * 6.0
		kart._place_on_route(progress, 0.0)
		kart.progress = progress
	_stage_finish(FIRST_ORDER, 2)
	if not await _wait_for(func(): return _game._spectator_targets[0] >= 2, "Host can watch a CPU before advancing"):
		return false
	_game.ui.championship_advance_requested.emit()
	if not _check_round(0, 1, [FIRST_ORDER]):
		return false

	if not await _wait_for(func(): return _game.state == "race", "Second race starts"):
		return false
	for driver in 2:
		var kart = _game.karts[driver]
		var progress: float = 2.0 * kart.get_route_length() + 30.0 - 10.0 * driver
		kart._place_on_route(progress, 0.0)
		kart.progress = progress
		kart.lap = 3
	_game.refresh_hud()
	if not _check_projection(0, 1, 23):
		return false
	if not await _wait_for(func(): return _game.lan.remote_controls()[3], "Guest checks its final-lap cup projection"):
		return false
	_stage_finish(FINAL_ORDER, FINAL_ORDER.size())
	if not await _host_results([FIRST_ORDER, FINAL_ORDER], true, [0, 1, 3, 2, 4, 5, 6, 7, 8, 9, 10, 11], [23, 23, 19, 19, 16, 14, 12, 10, 8, 6, 4, 2]):
		return false
	_game.ui.restart_requested.emit()
	if not _check_round(0, 1, [FIRST_ORDER]):
		return false

	if not await _wait_for(func(): return _game.state == "race", "Replayed final race starts"):
		return false
	_stage_finish(REPLAY_ORDER, 4)
	_game.karts[4]._place_on_route(30.0, 0.0)
	_game.karts[4].progress = 30.0
	_game.karts[5]._place_on_route(12.0, 0.0)
	_game.karts[5].progress = 12.0
	_game.ui.championship_advance_requested.emit()
	if not await _host_results([FIRST_ORDER, REPLAY_ORDER], true, [1, 2, 0, 3, 4, 5, 6, 7, 8, 9, 10, 11], [24, 21, 21, 18, 16, 14, 12, 10, 8, 6, 4, 2], 4):
		return false
	_game.ui.championship_restart_requested.emit()
	if not _check_round(1, 0, []):
		return false
	if not await _wait_for(func(): return _game.lan.remote_controls()[3], "Guest receives the new series grid"):
		return false
	_game.ui.menu_requested.emit()
	return _check(_game.state == "menu" and not _game.lan.connected
		and _game._championship.get_race_index() == -1 and _game.karts.is_empty(), "Host exits without stale series state")


func _guest(address: String) -> bool:
	_game.ui.join_requested.emit(address)
	if not await _wait_for(func(): return _game.state == "grid", "Guest receives Grand Prix grid", JOIN_WAIT_MS):
		return false
	if not _check_round(1, 0, []):
		return false
	var accelerate := InputEventKey.new()
	accelerate.keycode = KEY_W
	accelerate.pressed = true
	Input.parse_input_event(accelerate)
	# The guest predicts its own kart, so wait for the host's snapshot speed rather than the local one.
	var moved := await _wait_for(func(): return _game.rows.size() > 1 and _game.rows[1][2] > 5.0,
		"Guest receives authoritative movement")
	accelerate = InputEventKey.new()
	accelerate.keycode = KEY_W
	Input.parse_input_event(accelerate)
	if not moved:
		return false

	if not await _wait_for(func(): return _game._spectator_targets[0] == 0, "Guest follows the still-racing host"):
		return false
	_game.ui.spectator_cycle_requested.emit(0, 1)
	_game.ui.championship_advance_requested.emit()
	if not _check(_game._spectator_targets[0] == 2 and _game.state == "race"
		and _game.ui._hud[0].spectator.bar.extra_label.is_empty(), "Guest can follow a CPU but cannot advance"):
		return false
	_acknowledge()
	if not await _guest_round(0, 1, [FIRST_ORDER]):
		return false
	if not _check(_game._spectator_targets[0] == -1 and _game.records.get_value(_game._race_record_section(), "1_250cc", INF) == 1.0
		and _game.records.get_value("best_time", "1") == 0.75,
		"Guest receives the closed round and resets the spectator camera for the new grid"):
		return false
	if not await _wait_for(func(): return _game.state == "race" and _game.karts[1].lap >= Kart.RACE_LAPS,
			"Guest reaches the final lap of the second race"):
		return false
	if not _check_projection(1, 2, 23):
		return false
	_acknowledge()
	if not await _guest_results([FIRST_ORDER, FINAL_ORDER], true, [0, 1, 3, 2, 4, 5, 6, 7, 8, 9, 10, 11], [23, 23, 19, 19, 16, 14, 12, 10, 8, 6, 4, 2]):
		return false
	if not await _guest_round(0, 1, [FIRST_ORDER]):
		return false
	if not await _guest_results([FIRST_ORDER, REPLAY_ORDER], true, [1, 2, 0, 3, 4, 5, 6, 7, 8, 9, 10, 11], [24, 21, 21, 18, 16, 14, 12, 10, 8, 6, 4, 2], 4):
		return false
	if not await _guest_round(1, 0, []):
		return false
	_acknowledge()
	if not await _wait_for(func(): return _game.state == "network" and not _game.lan.connected,
			"Host departure reaches guest"):
		return false
	if not _check(_game._championship.get_race_index() == -1 and _game._championship.get_round_results().is_empty(),
			"Disconnect clears guest series progress"):
		return false
	_game.ui.cancel_network_requested.emit()
	return _check(_game.state == "menu" and _game.karts.is_empty(), "Guest returns to a clean menu")


func _stage_finish(order: Array, count: int) -> void:
	# Stage crossing times on the authority to exercise real result publication
	# and Grand Prix transitions without waiting through three full lap sets.
	for place in count:
		var driver: int = order[place]
		_game.karts[driver].finished = true
		_game.finish_times[driver] = 1.0 + float(place) * 0.14


func _check_round(course: int, round_index: int, prior_results: Array) -> bool:
	if not _check(_game.state == "grid" and _game.course == course
		and _game.race_cc == 250 and is_equal_approx(_game.race_pace, 1.30)
		and _game._championship.get_race_index() == round_index and _game._championship.get_lineup() == [1, 0]
		and _game._championship.get_round_results() == prior_results and _game.finish_times.is_empty()
		and is_zero_approx(_game.elapsed), "Grid restores only earlier rounds (%s)" % [prior_results]):
		return false
	if prior_results.is_empty():
		return _check(_game.race_place(0) == 1 and _game.race_place(1) == 2,
			"The first Grand Prix grid puts both human drivers at the front")
	for grid_slot in FIRST_ORDER.size():
		var kart = _game.karts[FIRST_ORDER[grid_slot]]
		var column := grid_slot % 6
		var distance := -1.5 - 11.1 * floorf(grid_slot / 6.0) - 2.15 * column
		var expected_side := (1.0 - column * 0.4) * minf(3.05, kart._corridor_radius(distance) * 0.92)
		var offset: Vector3 = kart.position - kart.sample_route(distance)
		var side := offset.dot(Vector3(cos(kart.heading), 0.0, -sin(kart.heading)))
		if not _check(is_equal_approx(kart.progress, distance) and is_equal_approx(side, expected_side),
			"Grid slot %d follows the prior finishing order" % grid_slot):
			return false
	return true


## The live cup projection ranks a driver mid-race without scoring the round.
func _check_projection(driver: int, rank: int, points: int) -> bool:
	var entry := {}
	for standing: Dictionary in _game._championship.projected_standings(_game._race_order()):
		if standing.driver_id == driver:
			entry = standing
	return _check(entry.get("rank", 0) == rank and entry.get("points", 0) == points
		and _game._championship.get_round_results() == [FIRST_ORDER],
		"Cup projection ranks P%d %d with %d points without scoring the round" % [driver + 1, rank, points])


func _guest_round(course: int, round_index: int, prior_results: Array) -> bool:
	if not await _wait_for(func(): return _game.state == "grid", "Host opens next grid"):
		return false
	return _check_round(course, round_index, prior_results)


func _host_results(history: Array, final: bool, order: Array, points: Array, finish_count := 12) -> bool:
	if not await _results(history, final, order, points, finish_count):
		return false
	return await _wait_for(func(): return _game.lan.remote_controls()[3], "Guest confirms the same standings")


func _guest_results(history: Array, final: bool, order: Array, points: Array, finish_count := 12) -> bool:
	if not await _results(history, final, order, points, finish_count):
		return false
	_game.ui.championship_advance_requested.emit()
	_game.ui.restart_requested.emit()
	_game.ui.championship_restart_requested.emit()
	if not _check(_game.state == "results" and _game._championship.get_round_results() == history, "Guest cannot change the series"):
		return false
	_acknowledge()
	return true


func _results(history: Array, final: bool, order: Array, points: Array, finish_count: int) -> bool:
	if not await _wait_for(func(): return _game.state == "results", "Result screen opens"):
		return false
	if not _check(_game.ui._page == "results" and _game._championship.get_round_results() == history
		and _game._championship.is_complete() == final and _game.finish_times.size() == finish_count,
		"Correct round history, completion state, and finish count on results"):
		return false
	var standings: Array = _game._championship.get_standings()
	for index in standings.size():
		var entry: Dictionary = standings[index]
		if not _check(entry.driver_id == order[index] and entry.points == points[index], "Standings match expected driver order and points"):
			return false
	print("Standings %s: %s %s" % [history, order, points])
	return true


func _acknowledge() -> void:
	# Use a real reliable action packet. There is no item processing on results.
	_game.lan.send_controls([0.0, 0.0, false, true, false])


func _wait_for(condition: Callable, message: String, timeout_ms := TIMEOUT_MS) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	# One long frame, such as a course build on a busy machine, can end past the deadline.
	if condition.call():
		return true
	_fail(message)
	return false


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
