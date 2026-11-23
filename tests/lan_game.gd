extends SceneTree
## Run one host and one client in separate processes with tests/lan_game.sh.

const Race = preload("res://main.tscn")
const TIMEOUT_MS := 45000

var _game

class CountdownAudio extends "res://audio.gd":
	var starting_cues: Array[String] = []

	func cue(event: Variant, strength: float = 1.0) -> void:
		if event == &"countdown":
			starting_cues.append(str(ceili(get_parent().countdown)))
		elif event == &"go":
			starting_cues.append("GO")
		super.cue(event, strength)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1 or arguments[0] not in ["host", "client"]:
		_fail("Pass host or client after --")
		return
	_game = Race.instantiate()
	_game.audio.free()
	_game.audio = CountdownAudio.new()
	_game.records_path = ""
	root.add_child(_game)
	await process_frame
	if _game.state != "menu":
		_fail("Game did not open its main menu")
		return
	if arguments[0] == "host":
		await _host()
	else:
		await _client()


func _host() -> void:
	_game.ui.host_requested.emit(1)
	if not _game.lan.is_host:
		_fail("LAN host could not open its game port")
		return
	print("LAN game host listening")
	if not await _wait_until(func(): return _game.state == "race" or (_game.state == "grid" and _game.lan.remote_controls()[0] > 0.9)):
		_fail("The host never reached the starting grid")
		return
	if _game.state != "grid":
		_fail("The host never received the accelerator held on the grid")
		return
	if not _check_minimap_driver(0):
		return
	if _game.elapsed != 0 or _game.karts[1].speed != 0:
		_fail("Holding the accelerator moved the client before the start")
		return
	if not await _wait_until(func(): return _game.state == "race"):
		_fail("The host never reached the race after joining")
		return
	await physics_frame
	if _game.audio.starting_cues != ["3", "2", "1", "GO"]:
		_fail("Host countdown cues: %s" % str(_game.audio.starting_cues))
		return
	if _game.karts[1].speed <= 0:
		_fail("The client missed the first driving tick despite holding the accelerator")
		return
	if not await _wait_until(func(): return _game.karts[1].speed > 8.0 and _game.karts[1].progress > 1.0):
		_fail("Remote input did not move the kart in the authoritative host simulation")
		return
	if not is_zero_approx(_game.karts[0].speed):
		_fail("Remote input moved the host kart")
		return
	var pause := InputEventAction.new()
	pause.action = "ui_cancel"
	pause.pressed = true
	_game._input(pause)
	var paused_time: float = _game.elapsed
	var paused_position: Vector3 = _game.karts[1].position
	await create_timer(0.8).timeout
	if _game.state != "paused" or _game.elapsed != paused_time or _game.karts[1].position != paused_position:
		_fail("Host pause did not freeze the authoritative clock and driver")
		return
	_game.ui.resume_requested.emit()
	if not await _wait_until(func(): return _game.karts[1].position.distance_to(paused_position) > 1.0):
		_fail("Remote kart failed to resume movement on the host")
		return
	if not await _wait_until(func(): return _game.lan.remote_controls()[0] == 0.0):
		_fail("The client did not release the accelerator after resuming")
		return
	# Finish both drivers on the same tick through the normal race classification.
	_game.karts[0].finished = true
	_game.karts[1].finished = true
	if not await _wait_until(func(): return _game.state == "results"):
		_fail("Host failed to classify both drivers")
		return
	# The client sends an item press to acknowledge its results assertions.
	if not await _wait_until(func(): return _game.lan.remote_controls()[3]):
		_fail("Client failed to acknowledge the results")
		return
	_game.ui.restart_requested.emit()
	if _game.state != "grid" or not _game.finish_times.is_empty() or _game.elapsed != 0:
		_fail("Host replay retained the previous classification or clock")
		return
	if not await _wait_until(func(): return not _game.lan.connected and _game.state == "network"):
		_fail("Client exit did not update host connection state")
		return
	if not await _wait_until(func(): return _game.state == "grid" and _game.lan.remote_controls()[3]):
		_fail("The returning client did not open its menu on the new grid")
		return
	_game.ui.menu_requested.emit()
	if _game.state != "menu" or not _game.karts.is_empty():
		_fail("Host could not return to a clean menu")
		return
	await _pass("host")


func _client() -> void:
	_game.ui.join_requested.emit("127.0.0.1")
	if not await _wait_until(func(): return _game.state == "grid"):
		_fail("Client did not receive the starting grid")
		return
	if _game.course != 1 or _game.local_index != 1 or _game.cameras.size() != 1 or _game.karts.size() != 6:
		_fail("Client did not render the host course with the remote driver view")
		return
	if not _check_minimap_driver(1):
		return
	var start_position: Vector3 = _game.karts[1].position
	_accelerate(true)
	if not await _wait_until(func(): return _game.karts[1].speed > 5.0 and _game.karts[1].position.distance_to(start_position) > 1.0):
		_fail("The client did not render authoritative movement")
		return
	if _game.audio.starting_cues != ["3", "2", "1", "GO"]:
		_fail("Client countdown cues: %s" % str(_game.audio.starting_cues))
		return
	if not await _wait_until(func(): return _game.state == "paused"):
		_fail("Host pause did not reach the client")
		return
	var paused_time: float = _game.elapsed
	await create_timer(0.2).timeout
	if _game.state != "paused" or _game.elapsed != paused_time:
		_fail("The remote clock advanced while the host was paused")
		return
	if not await _wait_until(func(): return _game.state == "race" and _game.elapsed > paused_time + 0.22):
		_fail("The client did not resume from the host pause")
		return
	_open_client_menu()
	if not _game.client_overlay or _game.state != "race":
		_fail("The client's menu should leave the host race running")
		return
	if not await _wait_until(func(): return _game.state == "results"):
		_fail("The client did not reach results")
		return
	_accelerate(false)
	if _game.client_overlay or _game.ui._overlay != null:
		_fail("Race results must dismiss the client's driving menu")
		return
	if not _game.finish_times.has(0) or not _game.finish_times.has(1) or _game.finish_times[0] != _game.finish_times[1]:
		_fail("The client did not receive both same-tick finish times")
		return
	_game.ui.restart_requested.emit()
	if _game.state != "results":
		_fail("Client replay bypassed host authority")
		return
	_game.lan.send_controls([0, 0, false, true, false])
	if not await _wait_until(func(): return _game.state == "grid"):
		_fail("The client did not receive the host replay")
		return
	if not _game.finish_times.is_empty() or _game.elapsed != 0 or _game.karts[1].finished or _game.course != 1:
		_fail("Client replay did not start a fresh grid on the host course")
		return
	if not await _wait_until(func(): return _game.state == "race"):
		_fail("The replay countdown never reached the race")
		return
	_game.ui.menu_requested.emit()
	if _game.state != "menu" or _game.lan.connected or not _game.karts.is_empty():
		_fail("Client failed to disconnect and return to the menu")
		return
	_game.ui.join_requested.emit("127.0.0.1")
	if not await _wait_until(func(): return _game.state == "grid"):
		_fail("Client could not rejoin the waiting host")
		return
	_open_client_menu()
	_game.lan.send_controls([0, 0, false, true, false])
	if not await _wait_until(func(): return _game.state == "network"):
		_fail("Host departure did not reach the client's driving menu")
		return
	if _game.client_overlay or _game.ui._overlay == null or _game.audio._scene != &"menu":
		_fail("Connection loss must replace the driving menu and leave the race soundtrack")
		return
	_game.ui.cancel_network_requested.emit()
	if _game.state != "menu" or not _game.karts.is_empty():
		_fail("Client could not return to the menu after the host left")
		return
	await _pass("client")


func _check_minimap_driver(expected: int) -> bool:
	var minimaps: Array = _game.ui._minimaps
	if minimaps.size() == 1 and minimaps[0].local_index == expected and minimaps[0].human_count == 2:
		return true
	_fail("LAN minimap did not identify player %d as the local driver" % (expected + 1))
	return false


func _open_client_menu() -> void:
	var pause := InputEventAction.new()
	pause.action = "ui_cancel"
	pause.pressed = true
	root.push_input(pause)


func _pass(role: String) -> void:
	_game.queue_free()
	await create_timer(0.3).timeout
	print("LAN game %s passed" % role)
	quit()


func _wait_until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await physics_frame
	return false


func _accelerate(holding: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = holding
	Input.parse_input_event(key)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
