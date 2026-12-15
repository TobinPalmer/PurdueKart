extends Node
## One remote driver per LAN session. Peer 1 owns all race state.

signal connection_changed(connected: bool, message: String)
signal race_started(course: int)
signal grand_prix_round_started(course: int, lineup: Array, prior_results: Array)
signal host_found(address: String)
signal snapshot_received(state: String, elapsed: float, countdown: float, go_timer: float, finish_times: Dictionary, karts: Array)
signal item_field_received(effects: PackedVector4Array)
signal coin_state_received(available: PackedByteArray, counts: PackedByteArray)
signal feedback_received(contacts: PackedVector4Array, recovered: bool)
signal race_cue_received(cue: int, slot: int, point: Vector3, item: String, impact: int, effect_id: int)
signal remote_driver_selected(driver: int)
signal driver_grid_received(driver_ids: PackedInt32Array, loadouts: Vector4i)

const EngineClass := preload("res://racing/engine_class.gd")
const Kart := preload("res://racing/kart.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const ItemField := preload("res://racing/item_field.gd")
const DEFAULT_PORT := 24680
## A waiting host announces itself here so a guest's Join sheet can fill in its address.
const DISCOVERY_PORT := DEFAULT_PORT + 1
const DISCOVERY_INTERVAL := 1.0
# Both peers must resolve the same numeric course IDs to the same route.
const COURSE_ROSTER_VERSION := "campus-circuit/central-campus-3"
const JOIN_TIMEOUT_MS := 8000
const SNAPSHOT_INTERVAL := 1.0 / 40.0
const COIN_STATE_INTERVAL := 0.10
const RECOVERY_REPEAT_TIME := 4.0 * SNAPSHOT_INTERVAL
const CONTROL_TIMEOUT_MS := 500
const ROWS_PER_PACKET := 4
const MAX_SNAPSHOT_PARTS := 6
const MAX_PENDING_SNAPSHOTS := 4
const MAX_CONTACTS_PER_SNAPSHOT := 24
enum RaceCue { ITEM_READY, ITEM_USED, ITEM_IMPACT, COIN, TRACK_BOOST, ITEM_DETONATED, ITEM_BLOCKED }

var race_cc := EngineClass.DEFAULT_CC
var is_host := false
var is_client := false
var connected := false
var local_driver := DriverRoster.BUILTIN_COUNT
var remote_driver := -1
var local_loadout := Vector2i(KartCatalog.TEAM_KART, KartCatalog.TEAM_PAINT)
var remote_loadout := Vector2i(KartCatalog.TEAM_KART, KartCatalog.TEAM_PAINT)

var _remote_peer := 0
var _join_deadline_ms := 0
var _race_id := 0
var _snapshot_sequence := 0
var _snapshot_timer := 0.0
var _beacon: PacketPeerUDP
var _beacon_timer := 0.0
var _listener: PacketPeerUDP
var _snapshot_parts: Dictionary[int, Array] = {}
var _published_state := ""
var _coin_send_timer := 0.0
var _sent_coin_availability := PackedByteArray()
var _sent_coin_counts := PackedByteArray()
var _pending_contacts := PackedVector4Array()
var _recovery_time := -1.0
var _played_recovery_time := -1.0
var _has_remote_controls := false
var _last_input_ticks := 0
var _remote_axes := Vector2.ZERO
var _remote_drift := false
var _remote_item := false
var _remote_item_rearward := false
var _remote_item_held := false
var _remote_cancel_item := false
var _sent_item_held := false
var _sent_cancel_item := false
var remote_handling := Vector3.ONE
var _remote_trick := false


func _ready() -> void:
	set_process(false)
	var scene_multiplayer := multiplayer as SceneMultiplayer
	scene_multiplayer.auth_callback = _check_course_roster
	scene_multiplayer.auth_timeout = 3.0
	scene_multiplayer.peer_authenticating.connect(_send_course_roster)
	scene_multiplayer.peer_authentication_failed.connect(_on_course_roster_failed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if _join_deadline_ms > 0 and Time.get_ticks_msec() >= _join_deadline_ms:
		close()
		connection_changed.emit(false, "Host did not respond. Check the address and try again.")
	if _beacon and not connected:
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = DISCOVERY_INTERVAL
			_beacon.put_packet(COURSE_ROSTER_VERSION.to_utf8_buffer())
	while _listener and _listener.get_available_packet_count() > 0:
		# Only a host on the same build answers, so the guest can always join what it finds.
		if _listener.get_packet().get_string_from_utf8() == COURSE_ROSTER_VERSION:
			host_found.emit(_listener.get_packet_ip())


## Listens for hosts on the local network until the next host, join or close.
func discover_hosts() -> void:
	if _listener or is_host or is_client:
		return
	_listener = PacketPeerUDP.new()
	if _listener.bind(DISCOVERY_PORT) != OK:
		_listener = null
		return
	set_process(true)


## The guest's round trip to the host in milliseconds, or 0 when it has none.
func round_trip_ms() -> int:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var host := peer.get_peer(1) if peer and is_client and connected else null
	return int(host.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if host else 0


func host_game(port: int = DEFAULT_PORT) -> Error:
	close()
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, 1, 3)
	if error == OK:
		is_host = true
		multiplayer.multiplayer_peer = peer
		_beacon = PacketPeerUDP.new()
		_beacon.set_broadcast_enabled(true)
		_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_beacon_timer = 0.0
		set_process(true)
	return error


func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	close()
	if address.strip_edges().is_empty() or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address.strip_edges(), port, 3)
	if error == OK:
		is_client = true
		_join_deadline_ms = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
		set_process(true)
		multiplayer.multiplayer_peer = peer
	return error


func close() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	_join_deadline_ms = 0
	set_process(false)
	for udp: PacketPeerUDP in [_beacon, _listener]:
		if udp:
			udp.close()
	_beacon = null
	_listener = null
	is_host = false
	is_client = false
	connected = false
	_remote_peer = 0
	remote_driver = -1
	remote_loadout = Vector2i(KartCatalog.TEAM_KART, KartCatalog.TEAM_PAINT)
	_race_id = 0
	race_cc = EngineClass.DEFAULT_CC
	_reset_race_streams()
	if peer:
		multiplayer.multiplayer_peer = null
		peer.close()


func start_race(course: int, lineup: Array = [], prior_results: Array = [], cc := EngineClass.DEFAULT_CC) -> void:
	if not is_host or not connected or not EngineClass.PACE.has(cc):
		return
	race_cc = cc
	_race_id += 1
	_reset_race_streams()
	_receive_race.rpc_id(_remote_peer, _race_id, course, lineup, prior_results, cc)


func send_driver_grid(driver_ids: PackedInt32Array, loadouts: Vector4i) -> void:
	if is_host and connected and _race_id > 0:
		_receive_driver_grid.rpc_id(_remote_peer, _race_id, driver_ids, loadouts)


func publish_coins(dt: float, available: PackedByteArray, karts: Array) -> void:
	if not is_host or not connected or _race_id == 0:
		return
	_coin_send_timer -= dt
	if _coin_send_timer > 0.0:
		return
	_coin_send_timer = COIN_STATE_INTERVAL
	var counts := PackedByteArray()
	for kart in karts:
		counts.append(kart.coins)
	if available == _sent_coin_availability and counts == _sent_coin_counts:
		return
	_sent_coin_availability = available
	_sent_coin_counts = counts
	_receive_coin_state.rpc_id(_remote_peer, _race_id, available, counts)


func remote_grid_ready() -> bool:
	return _has_remote_controls


func _controls_current() -> bool:
	return connected and _has_remote_controls and Time.get_ticks_msec() - _last_input_ticks <= CONTROL_TIMEOUT_MS


func remote_throttle() -> float:
	return _remote_axes.x if _controls_current() else 0.0


func remote_controls() -> Array:
	var current := _controls_current()
	if not current:
		_remote_axes = Vector2.ZERO
		_remote_drift = false
	var controls := [_remote_axes.x, _remote_axes.y, _remote_drift, _remote_item, false,
		_remote_trick, _remote_item_rearward, _remote_item_held, not current or _remote_cancel_item]
	_remote_item = false
	_remote_item_rearward = false
	_remote_trick = false
	return controls


func send_controls(controls: Array, handling := Vector3.ONE) -> void:
	if not is_client or not connected or _race_id == 0:
		return
	_receive_controls.rpc_id(1, _race_id, Vector2(controls[0], controls[1]), bool(controls[2]), handling)
	var trick := controls.size() > 5 and bool(controls[5])
	var held := controls.size() > 7 and bool(controls[7])
	var cancel := controls.size() > 8 and bool(controls[8])
	if controls[3] or trick or held != _sent_item_held or cancel != _sent_cancel_item:
		var rearward := controls.size() > 6 and bool(controls[6])
		_receive_actions.rpc_id(1, _race_id, bool(controls[3]), trick, rearward, held, cancel)
		_sent_item_held = held
		_sent_cancel_item = cancel


func queue_contact(point: Vector3, strength: float) -> void:
	if _pending_contacts.size() < MAX_CONTACTS_PER_SNAPSHOT:
		_pending_contacts.append(Vector4(point.x, point.y, point.z, strength))


func queue_recovery(elapsed: float) -> void:
	_recovery_time = elapsed


func send_race_cue(cue: int, slot: int, point: Vector3, item: String, impact: int, effect_id := 0) -> void:
	if is_host and connected and _race_id > 0 and _published_state == "race":
		_receive_race_cue.rpc_id(_remote_peer, _race_id, cue, slot, point, item, impact, effect_id)


func clear_feedback() -> void:
	_pending_contacts.clear()
	_recovery_time = -1.0


func publish(dt: float, state: String, elapsed: float, countdown: float, go_timer: float, finish_times: Dictionary, karts: Array, effects := PackedVector4Array()) -> void:
	if not is_host or not connected or _race_id == 0:
		return
	_snapshot_timer -= dt
	var transition := state != _published_state
	if _snapshot_timer > 0.0 and not transition:
		return
	_snapshot_timer = SNAPSHOT_INTERVAL + maxf(_snapshot_timer, -dt)
	_published_state = state
	_snapshot_sequence += 1
	var rows := []
	for kart in karts:
		var row := [kart.position, kart.heading, kart.speed, kart.progress, kart.lap, kart.finished,
			kart.item_name, kart.boost_time, kart.drifting, kart.slipstream_target, kart.slipstream_time,
			kart.drift_charge, kart.reserve_item_name, kart.item_charges,
			Vector4(kart.item_guard, kart.item_obscured, kart.item_stagger, kart.item_hop),
			kart.get_contact_snapshot(), kart.airborne_snapshot(), kart.draft_target, kart.spinout_duration, kart.draft_charge]
		var timers: Vector4 = kart.item_timers_snapshot()
		if kart.launch_bog_time > 0.0 or timers != Vector4.ZERO or kart.lightning_time > 0.0 or kart.item_trailed:
			row.append(kart.launch_bog_time)
		if timers != Vector4.ZERO or kart.lightning_time > 0.0 or kart.item_trailed:
			row.append(timers)
		if kart.lightning_time > 0.0 or kart.item_trailed:
			row.append(kart.lightning_time)
		if kart.item_trailed:
			row.append(true)
		rows.append(row)
	if transition:
		clear_feedback()
		_receive_transition.rpc_id(_remote_peer, _race_id, _snapshot_sequence, state, elapsed, countdown, go_timer, finish_times, rows, effects)
	else:
		# Contacts are transient. Repeat a recent recovery to survive a dropped snapshot.
		var recovery_time := _recovery_time if elapsed - _recovery_time <= RECOVERY_REPEAT_TIME else -1.0
		_send_snapshot_parts([state, elapsed, countdown, go_timer, finish_times, _pending_contacts, recovery_time],
			rows, effects)
		_pending_contacts.clear()


func _send_snapshot_parts(header: Array, rows: Array, effects: PackedVector4Array) -> void:
	# Keep the unreliable packets below the ENet MTU. Publish a snapshot
	# only after the guest has every part of that same sequence.
	var parts: Array = [header]
	for first in range(0, rows.size(), ROWS_PER_PACKET):
		parts.append(rows.slice(first, first + ROWS_PER_PACKET))
	parts.append(effects)
	for i in parts.size():
		_receive_snapshot_part.rpc_id(_remote_peer, _race_id, _snapshot_sequence, i, parts.size(), parts[i])


@rpc("authority", "call_remote", "reliable", 0)
func _receive_race(race_id: int, course: int, lineup: Array, prior_results: Array, cc: int) -> void:
	if not is_client or race_id <= _race_id or not EngineClass.PACE.has(cc):
		return
	_race_id = race_id
	race_cc = cc
	_reset_race_streams()
	if lineup.is_empty():
		race_started.emit(course)
	else:
		grand_prix_round_started.emit(course, lineup, prior_results)


@rpc("authority", "call_remote", "reliable", 0)
func _receive_driver_grid(race_id: int, driver_ids: PackedInt32Array, loadouts: Vector4i) -> void:
	if not is_client or race_id != _race_id or driver_ids.size() != Kart.RACE_GRID_SIZE:
		return
	for slot in 2:
		if not KartCatalog.valid_chassis(loadouts[2 * slot]) or not KartCatalog.valid_paint(loadouts[2 * slot + 1]):
			return
	for driver in driver_ids:
		if driver < 0 or driver >= DriverRoster.TOTAL:
			return
	driver_grid_received.emit(driver_ids, loadouts)


@rpc("authority", "call_remote", "reliable", 0)
func _receive_coin_state(race_id: int, available: PackedByteArray, counts: PackedByteArray) -> void:
	if is_client and race_id == _race_id:
		coin_state_received.emit(available, counts)


@rpc("authority", "call_remote", "reliable", 0)
func _receive_race_cue(race_id: int, cue: int, slot: int, point: Vector3, item: String, impact: int,
		effect_id: int) -> void:
	if not is_client or race_id != _race_id or cue < 0 or cue >= RaceCue.size():
		return
	if slot < 0 or slot >= Kart.RACE_GRID_SIZE or not point.is_finite() or effect_id < 0 or effect_id > ItemField.MAX_ID:
		return
	if (cue == RaceCue.ITEM_READY or cue == RaceCue.ITEM_USED) and not Kart.ItemCatalog.ITEMS.has(item):
		return
	if cue == RaceCue.ITEM_DETONATED and not ItemField.is_explosive(impact):
		return
	if cue == RaceCue.ITEM_BLOCKED and (effect_id == 0 or not ItemField.is_blockable_projectile(impact)):
		return
	race_cue_received.emit(cue, slot, point, item, impact, effect_id)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_controls(race_id: int, axes: Vector2, drift: bool, handling: Vector3) -> void:
	if not _accept_driver(race_id) or not axes.is_finite() or not handling.is_finite():
		return
	_remote_axes = axes.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))
	_remote_drift = drift
	remote_handling = handling.clampf(Kart.MIN_HANDLING_SCALE, Kart.MAX_HANDLING_SCALE)
	_has_remote_controls = true
	_last_input_ticks = Time.get_ticks_msec()


@rpc("any_peer", "call_remote", "reliable", 0)
func _receive_actions(race_id: int, item: bool, trick: bool, rearward: bool, held: bool, cancel: bool) -> void:
	if not _accept_driver(race_id):
		return
	if item and not _remote_item:
		_remote_item = true
		_remote_item_rearward = rearward
	elif _remote_item_held and not held and not _remote_item:
		_remote_item_rearward = rearward
	_remote_item_held = held
	_remote_cancel_item = cancel
	_remote_trick = _remote_trick or trick


@rpc("authority", "call_remote", "reliable", 0)
func _receive_transition(race_id: int, sequence: int, state: String, elapsed: float, countdown: float, go_timer: float, finish_times: Dictionary, rows: Array, effects: PackedVector4Array) -> void:
	_apply_snapshot(race_id, sequence, state, elapsed, countdown, go_timer, finish_times, rows, effects)


@rpc("authority", "call_remote", "unreliable", 2)
func _receive_snapshot_part(race_id: int, sequence: int, index: int, count: int, payload: Variant) -> void:
	if not is_client or race_id != _race_id or sequence <= _snapshot_sequence:
		return
	if count < 2 or count > MAX_SNAPSHOT_PARTS or index < 0 or index >= count:
		return
	# A part of the next frame can arrive before this frame's final part.
	if not _snapshot_parts.has(sequence):
		if _snapshot_parts.size() >= MAX_PENDING_SNAPSHOTS:
			var oldest: int = _snapshot_parts.keys().min()
			if sequence < oldest:
				return
			_snapshot_parts.erase(oldest)
		var pending := []
		pending.resize(count)
		_snapshot_parts[sequence] = pending
	var parts := _snapshot_parts[sequence]
	if count != parts.size():
		return
	parts[index] = payload
	if parts.has(null):
		return
	var header: Array = parts[0]
	var effects: PackedVector4Array = parts.back()
	var rows := []
	for part in range(1, count - 1):
		rows.append_array(parts[part])
	if not _apply_snapshot(race_id, sequence, header[0], header[1], header[2], header[3], header[4], rows, effects):
		return
	if header[0] != "race":
		return
	var contacts: PackedVector4Array = header[5]
	var recovery_time: float = header[6]
	var recovered := recovery_time > _played_recovery_time
	if recovered:
		_played_recovery_time = recovery_time
	if recovered or not contacts.is_empty():
		feedback_received.emit(contacts, recovered)


func _apply_snapshot(race_id: int, sequence: int, state: String, elapsed: float, countdown: float, go_timer: float, finish_times: Dictionary, rows: Array, effects: PackedVector4Array) -> bool:
	if not is_client or race_id != _race_id or sequence <= _snapshot_sequence:
		return false
	_snapshot_sequence = sequence
	for pending in _snapshot_parts.keys():
		if pending <= sequence:
			_snapshot_parts.erase(pending)
	item_field_received.emit(effects)
	snapshot_received.emit(state, elapsed, countdown, go_timer, finish_times, rows)
	return true


@rpc("any_peer", "call_remote", "reliable", 0)
func _receive_driver_selection(driver: int, loadout: Vector2i) -> void:
	if (not is_host or not connected or multiplayer.get_remote_sender_id() != _remote_peer
			or remote_driver >= 0 or driver < 0 or driver >= DriverRoster.TOTAL
			or not KartCatalog.valid_chassis(loadout.x) or not KartCatalog.valid_paint(loadout.y)):
		return
	remote_driver = driver
	remote_loadout = loadout
	remote_driver_selected.emit(driver)


func _accept_driver(race_id: int) -> bool:
	return is_host and connected and race_id > 0 and race_id == _race_id and multiplayer.get_remote_sender_id() == _remote_peer


func _reset_race_streams() -> void:
	_snapshot_sequence = 0
	_snapshot_parts.clear()
	_snapshot_timer = 0.0
	_published_state = ""
	_coin_send_timer = 0.0
	_sent_coin_availability.clear()
	_sent_coin_counts.clear()
	remote_handling = Vector3.ONE
	clear_feedback()
	_played_recovery_time = -1.0
	_has_remote_controls = false
	_last_input_ticks = 0
	_remote_axes = Vector2.ZERO
	_remote_drift = false
	_remote_item = false
	_remote_item_rearward = false
	_remote_item_held = false
	_remote_cancel_item = false
	_sent_item_held = false
	_sent_cancel_item = false
	_remote_trick = false


func _send_course_roster(peer_id: int) -> void:
	var scene_multiplayer := multiplayer as SceneMultiplayer
	scene_multiplayer.send_auth(peer_id, COURSE_ROSTER_VERSION.to_utf8_buffer())


func _check_course_roster(peer_id: int, data: PackedByteArray) -> void:
	var scene_multiplayer := multiplayer as SceneMultiplayer
	if data == COURSE_ROSTER_VERSION.to_utf8_buffer():
		scene_multiplayer.complete_auth(peer_id)
	else:
		scene_multiplayer.disconnect_peer(peer_id)
		_on_course_roster_failed(peer_id)


func _on_course_roster_failed(_peer_id: int) -> void:
	if is_client:
		close()
		connection_changed.emit(false, "Incompatible course roster. Use the same build as the host.")
	elif is_host:
		connection_changed.emit(false, "Player 2 needs the same build as the host.")


func _on_peer_connected(peer_id: int) -> void:
	if is_host:
		_remote_peer = peer_id
		connected = true
		connection_changed.emit(true, "Player 2 joined")


func _on_peer_disconnected(peer_id: int) -> void:
	if is_host and peer_id == _remote_peer:
		_remote_peer = 0
		remote_driver = -1
		remote_loadout = Vector2i(KartCatalog.TEAM_KART, KartCatalog.TEAM_PAINT)
		connected = false
		_reset_race_streams()
		connection_changed.emit(false, "Player 2 disconnected")


func _on_connected_to_server() -> void:
	if is_client:
		_join_deadline_ms = 0
		set_process(false)
		connected = true
		_receive_driver_selection.rpc_id(1, local_driver, local_loadout)
		connection_changed.emit(true, "Connected to host")


func _on_connection_failed() -> void:
	if is_client:
		close()
		connection_changed.emit(false, "Could not connect to host")


func _on_server_disconnected() -> void:
	if is_client:
		close()
		connection_changed.emit(false, "Host disconnected")
