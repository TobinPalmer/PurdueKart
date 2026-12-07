extends SceneTree
## Run one host and one client in separate processes with tests/lan_game.sh.

const Race = preload("res://main.tscn")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const ItemRules := preload("res://racing/item_rules.gd")
const ItemField := preload("res://racing/item_field.gd")
const TIMEOUT_MS := 45000
# The guest process starts only after the host listens. On a busy machine its cold start can
# take most of a minute, so the first join and grid get a longer wait than later steps.
const JOIN_WAIT_MS := 180000
const CONTACT_PROGRESS := 10.0
const HOST_DRIVER := 10
const GUEST_DRIVER := DriverRoster.PETE
const HOST_CHASSIS := 4
const GUEST_CHASSIS := KartCatalog.BOILERMAKER
const HOST_PAINT := 3
const GUEST_PAINT := 2
const GUEST_HANDLING := Vector3(0.8, 1.2, 1.3)

var _game

class RaceAudio extends "res://audio.gd":
	var starting_cues: Array[String] = []
	var recoveries: Array[float] = []
	var contacts: Array[Vector4] = []
	var played_contacts := 0
	var item_uses: Array[String] = []
	var local_pad_cues := 0
	var local_lightning_hits := 0
	var bomb_bursts := 0

	func cue(event: Variant, strength: float = 1.0) -> void:
		if event == &"countdown":
			starting_cues.append(str(ceili(get_parent().countdown)))
		elif event == &"go":
			starting_cues.append("GO")
		elif event == &"recover":
			recoveries.append(strength)
		super.cue(event, strength)

	func contact(point: Vector3, strength: float) -> void:
		var previous := _contact_index
		super.contact(point, strength)
		contacts.append(Vector4(point.x, point.y, point.z, strength))
		played_contacts += int(_contact_index != previous)

	func item_used(item: String, point: Vector3, local: bool) -> void:
		if local:
			item_uses.append(item)
		super.item_used(item, point, local)

	func track_boost(slot: int, point: Vector3, local: bool) -> void:
		local_pad_cues += int(local)
		super.track_boost(slot, point, local)

	func item_impact(kind: int, point: Vector3, local: bool) -> void:
		if local and kind == ItemField.LIGHTNING_HIT:
			local_lightning_hits += 1
		elif kind == ItemField.Kind.TIMED_BLAST:
			var game := get_parent()
			var field: Node3D = game.guest_item_field if game.lan.is_client else game.item_field
			var visuals := field.get_node_or_null("ItemExplosions")
			if visuals != null and visuals.get_child_count() > 0 and visuals.get_child(-1).global_position.is_equal_approx(point):
				bomb_bursts += 1
		super.item_impact(kind, point, local)


func _initialize() -> void:
	# Headless runs are otherwise uncapped. Under load, Godot's audio mixer thread has crashed
	# reading playback bus details that the main thread had already freed, and an idle uncapped
	# loop replaces those details far more often than the game does. Run at a normal frame rate.
	Engine.max_fps = 60
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1 or arguments[0] not in ["host", "client"]:
		_fail("Pass host or client after --")
		return
	_game = Race.instantiate()
	_game.audio.free()
	_game.audio = RaceAudio.new()
	_game.records_path = ""
	_game.drivers_path = ""
	_game.handling_path = ""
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
	_game.set_driver_selection(0, HOST_DRIVER)
	_game.set_kart_selection(0, HOST_CHASSIS)
	_game.set_paint_selection(0, HOST_PAINT)
	_game.ui.host_requested.emit(1)
	if not _game.lan.is_host:
		_fail("LAN host could not open its game port")
		return
	print("LAN game host listening")
	if not await _wait_until(func(): return _game.lan.connected, JOIN_WAIT_MS):
		_fail("The guest never joined the host")
		return
	if not await _wait_until(func(): return _game.state == "grid"):
		_fail("The host never built its grid")
		return
	await create_timer(0.65).timeout
	if _game.state != "grid" or not is_equal_approx(_game.countdown, 3.0) or _game.lan.remote_grid_ready():
		_fail("The host counted down before the guest could drive")
		return
	if not await _wait_until(func(): return _game.state == "race" or (_game.state == "grid" and _game.lan.remote_controls()[0] > 0.9)):
		_fail("The host never reached the starting grid")
		return
	if _game.state != "grid":
		_fail("The host never received the accelerator held on the grid")
		return
	if not await _wait_until(_check_lan_driver_models):
		_fail("The host did not mount both selected drivers")
		return
	if not _check_minimap_driver(0):
		return
	if _game.elapsed != 0 or _game.karts[1].speed != 0:
		_fail("Holding the accelerator moved the client before the start")
		return
	_game.karts[1].add_coins(6)
	_game.coin_field._set_available(0, false)
	_game.coin_field._cooldowns[0] = 30.0
	# Keep the initial grid intact until GO, then give the input fixture clear road.
	for i in range(2, _game.karts.size()):
		_game.karts[i]._bot = false
	if not await _wait_until(func(): return _game.state == "race"):
		_fail("The host never reached the race after joining")
		return
	var host_kart = _game.karts[0]
	host_kart.progress = -40.0
	host_kart._place_on_route(host_kart.progress, 0.0)
	for i in range(2, _game.karts.size()):
		var kart = _game.karts[i]
		kart.progress = 45.0 + i * 3.0
		kart._place_on_route(kart.progress, 0.0)
	await physics_frame
	if _game.audio.starting_cues != ["3", "2", "1", "GO"]:
		_fail("Host countdown cues: %s" % str(_game.audio.starting_cues))
		return
	if _game.karts[1].speed <= 0:
		_fail("The client missed the first driving tick despite holding the accelerator")
		return
	if _game.karts[1].boost_time > 0.0 or _game.karts[1].launch_bog_time <= 0.0:
		_fail("Holding the accelerator from 3 should bog down the guest")
		return
	if not await _wait_until(func(): return _game.karts[1].speed > 8.0 and _game.karts[1].progress > 1.0):
		_fail("Remote input did not move the kart in the authoritative host simulation")
		return
	if not _game.karts[1].handling.is_equal_approx(GUEST_HANDLING) or _game.karts[0].handling != Vector3.ONE:
		_fail("The host did not apply handling settings per driver")
		return
	if not is_zero_approx(_game.karts[0].speed):
		_fail("Remote input moved the host kart")
		return
	# Isolate the two drivers for the contact fixtures after pause.
	for i in range(2, _game.karts.size()):
		_game.karts[i].finished = true
	_game.lan.queue_contact(Vector3(123.0, 456.0, 789.0), 1.0)
	_game.lan.queue_recovery(_game.elapsed)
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
	if not await _wait_until(func(): return _game.lan.remote_controls()[1] < -0.9):
		_fail("The host did not receive the guest's new steering while paused")
		return
	_game.ui.resume_requested.emit()
	if not await _wait_until(func(): return _game.karts[1].position.distance_to(paused_position) > 1.0):
		_fail("Remote kart failed to resume movement on the host")
		return
	if not await _wait_until(func(): return _game.lan.remote_controls()[0] == 0.0):
		_fail("The client did not release the accelerator after resuming")
		return
	var guest_kart = _game.karts[1]
	if not guest_kart.store_item("Bell Burst") or not ItemRules.release(_game.item_field, _game.karts, 1, _game._apply_item_hit):
		_fail("The host could not stage a guest Super Horn")
		return
	if _game.item_field.spawn(ItemField.Kind.TIMED_BLAST, 0, host_kart.sample_route(-115.0)) == 0:
		_fail("The host could not stage an isolated bomb")
		return
	_set_key(KEY_R, true)
	await create_timer(0.22).timeout
	_set_key(KEY_R, false)
	if not _game.audio.recoveries.is_empty():
		_fail("The old host reset key still triggered recovery")
		return
	if not await _force_contacts():
		return
	if not host_kart.store_item("Safety Flag") or not ItemRules.release(_game.item_field, _game.karts, 0, _game._apply_item_hit):
		_fail("The host could not activate a Super Star for the remote visual check")
		return
	# The star's boost would drive the idle host into the guest or a wall while the
	# guest checks its two staged contacts. Keep only the star timer the guest looks for.
	host_kart.boost_time = 0.0
	host_kart.speed = 0.0
	guest_kart.apply_track_boost()
	guest_kart._coin_loss_timer = 2.0 # The earlier wall impact owns this fixture's coin loss.
	_game._apply_item_hit(0, 1, 1.8, 0.58, ItemField.LIGHTNING_HIT)
	# Wait for the guest to acknowledge the contacts and disabled reset key.
	if not await _wait_until(func(): return _game.lan._remote_item):
		_fail("Client failed to acknowledge the contact and recovery cues")
		return
	_game.lan.remote_controls()
	if not _game.audio.recoveries.is_empty():
		_fail("Guest recovery played on the host")
		return
	# Park the guest behind the Pace Car's start. The rocket shoves every unfinished
	# rival it reaches, so a late client acknowledgement would add a third contact.
	guest_kart.progress = -70.0
	guest_kart._place_on_route(guest_kart.progress, 0.0)
	guest_kart.speed = 0.0
	guest_kart.boost_time = 0.0
	host_kart.progress = -45.0
	host_kart._place_on_route(host_kart.progress, 0.0)
	if not host_kart.store_item("Pace Car") or not ItemRules.release(_game.item_field, _game.karts, 0, _game._apply_item_hit):
		_fail("The host could not start Bullet Bill")
		return
	if not await _wait_until(func(): return _game.lan._remote_item):
		_fail("Client failed to acknowledge the Bullet Bill transformation")
		return
	_game.lan.remote_controls()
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
	# Only staged contacts belong in this replay/feedback fixture. Normal
	# Expert launch contact is covered by the full-field race audit.
	for kart in _game.karts.slice(2):
		kart._bot = false
	if not await _wait_until(func(): return _game.state == "race"):
		_fail("The replay countdown did not reach GO")
		return
	if _game.karts[1].boost_time <= 0.0 or _game.karts[1].speed < 5.0 or _game.karts[0].boost_time > 0.0:
		_fail("The host did not award the timed launch to only the guest")
		return
	# Leave the guest's boosted path clear until the stale-feedback assertion.
	for kart in _game.karts:
		if kart == _game.karts[1]:
			continue
		kart.progress = 45.0 + kart._grid * 3.0
		kart._place_on_route(kart.progress, 0.0)
	if not await _wait_until(func(): return not _game.lan.connected and _game.state == "network"):
		_fail("Client exit did not update host connection state")
		return
	if not _game.audio.recoveries.is_empty():
		_fail("Replay recovery played on the host")
		return
	if not await _wait_until(func(): return _game.state == "grid" and _game.lan.remote_controls()[3]):
		_fail("The returning client did not open its menu on the new grid")
		return
	_game.ui.menu_requested.emit()
	if _game.state != "menu" or not _game.karts.is_empty():
		_fail("Host could not return to a clean menu")
		return
	await _pass("host")


func _force_contacts() -> bool:
	await physics_frame
	var host_kart = _game.karts[0]
	var guest_kart = _game.karts[1]
	_game.audio.contacts.clear()
	host_kart.progress = -10.0
	host_kart._place_on_route(host_kart.progress, 0.0)
	guest_kart.progress = CONTACT_PROGRESS
	guest_kart._place_on_route(guest_kart.progress, guest_kart._corridor_radius())
	guest_kart.heading += PI / 2.0
	guest_kart._travel_heading = guest_kart.heading
	guest_kart.speed = 17.0
	await physics_frame
	guest_kart.speed = 0.0
	if guest_kart.wall_impact < 0.22 or _game.audio.contacts.size() != 1:
		_fail("The host fixture did not produce one wall impact")
		return false
	await create_timer(0.25).timeout
	await physics_frame
	host_kart.progress = CONTACT_PROGRESS
	host_kart._place_on_route(host_kart.progress, 0.0)
	guest_kart.progress = CONTACT_PROGRESS + 2.0
	guest_kart._place_on_route(guest_kart.progress, 0.0)
	host_kart.speed = 14.0
	await physics_frame
	host_kart.speed = 0.0
	if host_kart.wall_impact >= 0.22 or guest_kart.wall_impact >= 0.22 or _game.audio.contacts.size() != 2:
		_fail("The host fixture did not produce one kart impact: %s" % str(_game.audio.contacts))
		return false
	return true


func _client() -> void:
	_game.set_driver_selection(0, GUEST_DRIVER)
	_game.set_kart_selection(0, GUEST_CHASSIS)
	_game.set_paint_selection(0, GUEST_PAINT)
	_game.set_handling(GUEST_HANDLING)
	_game.set_physics_process(false)
	_game.ui.join_requested.emit("127.0.0.1")
	if not await _wait_until(func(): return _game.state == "grid", JOIN_WAIT_MS):
		_fail("Client did not receive the starting grid")
		return
	if _game.course != 1 or _game.local_index != 1 or _game.cameras.size() != 1 or _game.karts.size() != 12:
		_fail("Client did not render the host course with the remote driver view")
		return
	if not await _wait_until(_check_lan_driver_models):
		_fail("The guest did not receive both selected drivers")
		return
	if not _check_minimap_driver(1):
		return
	var start_position: Vector3 = _game.karts[1].position
	_set_key(KEY_W, true)
	await create_timer(3.2).timeout
	_game.set_physics_process(true)
	if not await _wait_until(func(): return _game.karts[1].speed > 5.0 and _game.karts[1].position.distance_to(start_position) > 1.0):
		_fail("The client did not render authoritative movement")
		return
	if not await _wait_until(func(): return _game.karts[1].coins == 6 and not _game.coin_field.is_available(0)):
		_fail("Guest did not receive the coin count and consumed pickup from the host")
		return
	if _game.ui._hud[0].coins.coin_text != "06":
		_fail("The guest HUD did not display the authoritative coin count")
		return
	if _game.audio.starting_cues != ["3", "2", "1", "GO"]:
		_fail("Client countdown cues: %s" % str(_game.audio.starting_cues))
		return
	if not await _wait_until(func(): return _game.state == "paused"):
		_fail("Host pause did not reach the client")
		return
	_game.audio.contacts.clear()
	_game.audio.played_contacts = 0
	var paused_time: float = _game.elapsed
	_set_key(KEY_D, true)
	await create_timer(0.2).timeout
	if _game.state != "paused" or _game.elapsed != paused_time:
		_fail("The remote clock advanced while the host was paused")
		return
	if not await _wait_until(func(): return _game.state == "race" and _game.elapsed > paused_time + 0.22):
		_fail("The client did not resume from the host pause")
		return
	_set_key(KEY_D, false)
	_set_key(KEY_W, false)
	if not await _wait_until(func(): return "Bell Burst" in _game.audio.item_uses):
		_fail("The authoritative Super Horn did not play as the guest's local item cue")
		return
	if not await _wait_until(func(): return _game.audio.bomb_bursts == 1):
		_fail("The isolated host bomb did not create a guest blast at the authoritative point")
		return
	if not await _wait_until(func(): return _game.audio.contacts.size() >= 2):
		_fail("The guest did not receive both the wall and kart impacts")
		return
	var kart = _game.karts[1]
	if not await _wait_until(func(): return kart.coins == 3):
		_fail("Guest did not lose three coins after the authoritative wall hit")
		return
	var wall: Vector4 = _game.audio.contacts[0]
	var bump: Vector4 = _game.audio.contacts[1]
	var center: Vector3 = kart.sample_route(CONTACT_PROGRESS)
	var wall_distance := Vector3(wall.x, wall.y, wall.z).distance_to(center)
	var bump_distance := Vector3(bump.x, bump.y, bump.z).distance_to(center)
	if absf(wall_distance - kart._corridor_radius()) > 0.25 or wall.w < 0.22 or bump_distance > 1.5 or bump.w < 0.16 or _game.audio.played_contacts != 2:
		_fail("Guest impacts did not play through the spatial mixer at the expected points: %s" % str(_game.audio.contacts))
		return
	if not _game.audio.recoveries.is_empty():
		_fail("The guest heard the host recovery or a recovery queued before pause")
		return
	if not await _check_no_guest_reset():
		return
	if _game.audio.contacts.size() != 2:
		_fail("Guest received a duplicate or paused contact")
		return
	if _game.audio.bomb_bursts != 1:
		_fail("The guest received the same detonation more than once")
		return
	if not await _wait_until(func(): return _game.audio.local_pad_cues == 1):
		_fail("The guest did not receive the pad cue once for its own kart")
		return
	if not await _wait_until(func(): return _game.audio.local_lightning_hits == 1 and kart._shell.scale.x < 0.8 and _game.audio._lightning_mix > 0.5):
		_fail("The guest did not receive its Lightning cue, shrink state, and soundtrack effect")
		return
	var host_driver = _game.karts[0]
	if not await _wait_until(func(): return host_driver.star_time > 0.0 and not host_driver._star_original_materials.is_empty()):
		_fail("The guest did not apply the authoritative Super Star timer and rainbow material")
		return
	_open_client_menu()
	if not _game.client_overlay or _game.state != "race":
		_fail("The client's menu should leave the host race running")
		return
	_game.lan.send_controls([0, 0, false, true, false])
	if not await _wait_until(func(): return (host_driver.item_autopilot > 0.0 and host_driver.has_node("PaceRocket")
			and not host_driver._shell.visible and host_driver.get_node("PaceRocket").visible)):
		_fail("The guest still shows the host kart during Bullet Bill")
		return
	_game.lan.send_controls([0, 0, false, true, false])
	if not await _wait_until(func(): return _game.state == "results"):
		_fail("The client did not reach results")
		return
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
	if not await _wait_until(func(): return _game.state == "grid" and ceili(_game.countdown) == 2):
		_fail("Client did not see 2 on the replay grid")
		return
	_set_key(KEY_W, true)
	if not await _wait_until(func(): return _game.state == "grid" and _game.audio._voices[1].throttle > 0.0):
		_fail("The guest did not get its countdown rev before GO")
		return
	if not await _wait_until(func(): return _game.state == "race" and _check_lan_driver_models()):
		_fail("Replay did not reach the race with both selected drivers")
		return
	_set_key(KEY_W, false)
	if _game.karts[1].boost_time <= 0.0 or _game.karts[1].speed < 5.0 or _game.karts[1].launch_bog_time > 0.0:
		_fail("The client did not receive its authoritative launch boost")
		return
	if _game.karts[1].coins != 0 or not _game.coin_field.is_available(0):
		_fail("The guest's replay retained coin state from the previous race")
		return
	await create_timer(0.22).timeout
	if not _game.audio.recoveries.is_empty() or _game.audio.contacts.size() != 2:
		_fail("Replay played feedback from the previous race")
		return
	if not await _check_no_guest_reset():
		return
	_game.ui.menu_requested.emit()
	if _game.state != "menu" or _game.lan.connected or not _game.karts.is_empty():
		_fail("Client failed to disconnect and return to the menu")
		return
	_game.ui.join_requested.emit("127.0.0.1")
	if not await _wait_until(func(): return _game.state == "grid"):
		_fail("Client could not rejoin the waiting host")
		return
	if not _game.audio.recoveries.is_empty():
		_fail("Reconnect replayed an old recovery")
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


func _check_lan_driver_models() -> bool:
	return (_game.karts.size() == 12 and _game.karts[0].get_driver_model() == HOST_DRIVER
		and _game.karts[1].get_driver_model() == GUEST_DRIVER
		and _game.karts[0].get_chassis() == HOST_CHASSIS and _game.karts[1].get_chassis() == GUEST_CHASSIS
		and _game.karts[0]._chassis_color == KartCatalog.PAINTS[HOST_PAINT]
		and _game.karts[1]._chassis_color == KartCatalog.PAINTS[GUEST_PAINT]
		and _game.karts[1]._chassis_stats == KartCatalog.stats_for(GUEST_CHASSIS, GUEST_DRIVER))


func _check_no_guest_reset() -> bool:
	_set_key(KEY_R, true)
	await create_timer(0.22).timeout
	_set_key(KEY_R, false)
	if _game.audio.recoveries.is_empty():
		return true
	_fail("The old guest reset key still triggered recovery")
	return false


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


func _wait_until(condition: Callable, timeout_ms := TIMEOUT_MS) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await physics_frame
	# One long frame, such as a course build on a busy machine, can end past the deadline.
	return bool(condition.call())


func _set_key(code: Key, holding: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = holding
	Input.parse_input_event(key)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
