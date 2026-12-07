extends SceneTree

const Session = preload("res://net/session.gd")
const Kart = preload("res://racing/kart.gd")
const Kind = preload("res://racing/item_field.gd").Kind
const EXPECTED_STATES := ["grid", "race", "paused", "race", "results"]
const CONTACT_POSE := Vector4(0.6, 0.8, 0.65, 0.14)
# The host listens before the client process starts, and a cold boot on a
# loaded machine can take well over 30 s. The wait for the peer is therefore
# separate from the exchange, which a quiet run finishes in about 5 s.
const CONNECT_WAIT := 180.0
const EXCHANGE_WAIT := 30.0
var _effects := PackedVector4Array([
	Vector4(3.0, 0.0, 7.0, 1.0), Vector4(Kind.TRAP, 0.0, 0.25, -1.0),
	Vector4(5.0, 0.0, 9.0, 2.0), Vector4(Kind.FORWARD_SEEKER, 0.0, 0.25, -68.0),
	Vector4(2.0, 0.0, 4.0, 3.0), Vector4(Kind.LEADER_SEEKER, 0.0, 0.5, 1.0),
	Vector4(7.0, 0.0, 5.0, 4.0), Vector4(Kind.RICOCHET, 0.0, 0.5, -67.0),
])
var _received_effects := PackedVector4Array()

var _lan = Session.new()
var _kart = Kart.new()
var _server := false
var _accumulated := 0.0
var _connected_at := -1.0
var _race_announced := false
var _state_index := 0
var _state_age := 0.0
var _axes_received := false
var _item_count := 0
var _rearward_item_count := 0
var _held_received := false
var _release_received := false
var _reset_count := 0
var _trick_count := 0
var _previous_state := ""
var _sent_actions := false
var _sent_release := false
var _passed := false


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 2:
		_fail("Expected host or client and a port number")
		return
	_server = arguments[0] == "host"
	_lan.name = "LanSession"
	root.add_child(_lan)
	root.add_child(_kart)
	_kart.position = Vector3(2.0, 0.04, 5.0)
	_kart.heading = 1.0
	_kart.speed = 10.0
	_kart.progress = 42.0
	_kart.lap = 2
	_kart.item_name = "Bank Trio"
	_kart.reserve_item_name = "Grip"
	_kart.item_charges = 3
	_kart.item_guard = 1.25
	_kart.item_stagger = 0.3
	_kart.apply_spinout_snapshot(0.3, 0.95)
	_kart.slipstream_target = 2
	_kart.slipstream_time = 0.5
	_kart.draft_target = 3
	_kart.draft_charge = 0.35
	_kart.drift_charge = 0.625
	_kart.launch_bog_time = 0.26
	_kart.apply_contact_snapshot(CONTACT_POSE)
	_kart.apply_airborne_snapshot(Vector3(1.25, 2.5, 0.4))
	_lan.connection_changed.connect(_connection_changed)
	_lan.race_started.connect(_start_race)
	_lan.snapshot_received.connect(_snapshot)
	_lan.item_field_received.connect(func(effects: PackedVector4Array): _received_effects = effects)
	var port := int(arguments[1])
	var error: Error = _lan.host_game(port) if _server else _lan.join_game("127.0.0.1", port)
	if error != OK:
		_fail(error_string(error))
		return
	if _server:
		print("LAN host listening")


func _physics_process(delta: float) -> bool:
	_accumulated += delta
	if not _passed and _connected_at < 0.0 and _accumulated > CONNECT_WAIT:
		_fail("Timed out waiting for the LAN peer to connect")
		return false
	if not _passed and _connected_at >= 0.0 and _accumulated - _connected_at > EXCHANGE_WAIT:
		_fail("Timed out waiting for LAN packets")
		return false
	if not _server or not _race_announced or _passed:
		return false
	_state_age += delta
	var state: String = EXPECTED_STATES[_state_index]
	if state == "race":
		var input: Array = _lan.remote_controls()
		_axes_received = _axes_received or (is_equal_approx(input[0], 0.75) and is_equal_approx(input[1], -0.25) and input[2]
			and _lan.remote_handling.is_equal_approx(Vector3(0.6, 1.2, 1.4)))
		_item_count += int(input[3])
		_rearward_item_count += int(input[3] and input[6])
		_kart.item_trailed = input[7] and not input[8]
		_held_received = _held_received or _kart.item_trailed
		_release_received = _release_received or (_held_received and not input[7] and input[6] and not input[8])
		_reset_count += int(input[4])
		_trick_count += int(input[5])
	if _state_age >= 0.17 and _state_index < EXPECTED_STATES.size() - 1:
		if _state_index != 1 or (_axes_received and _item_count > 0 and _trick_count > 0 and _release_received):
			_state_index += 1
			_state_age = 0.0
			state = EXPECTED_STATES[_state_index]
	var finishes := {0: 83.5} if state == "results" else {}
	_lan.publish(delta, state, 83.5, 2.0, 0.3, finishes, [_kart], _effects)
	return false


func _connection_changed(success: bool, message: String) -> void:
	if success and _connected_at < 0.0:
		_connected_at = _accumulated
	if _server and success:
		_lan.start_race(1)
		_race_announced = true
	elif _server and not success and _state_index == EXPECTED_STATES.size() - 1:
		if not _axes_received or _item_count != 1 or _rearward_item_count != 1 or _reset_count != 0 or _trick_count != 1:
			_fail("Expected continuous input, no reset edge, and one rearward item edge and one trick edge")
			return
		if not _held_received or not _release_received:
			_fail("Expected a continuous hold, its replicated snapshot, and the rearward release")
			return
		_pass()
	elif not success and not _passed:
		_fail(message)


func _start_race(course: int) -> void:
	if course != 1:
		_fail("Race-start course differed from the host")
	_race_announced = true


func _snapshot(state: String, elapsed: float, countdown: float, go_timer: float, finish_times: Dictionary, karts: Array) -> void:
	if _passed:
		return
	if not _race_announced or karts.size() != 1 or karts[0].size() not in [21, 24]:
		_fail("Expected course announcement before receiving kart snapshots")
		return
	if karts[0][0].distance_to(Vector3(2.0, 0.04, 5.0)) > 0.001 or karts[0][6] != "Bank Trio" or karts[0][9] != 2 or not is_equal_approx(karts[0][10], 0.5):
		_fail("Received wrong kart transform, inventory or slipstream effect")
		return
	if not is_equal_approx(karts[0][11], 0.625):
		_fail("Received wrong drift charge")
		return
	if karts[0][12] != "Grip" or karts[0][13] != 3 or karts[0][14] != Vector4(1.25, 0.0, 0.3, 0.0):
		_fail("Received wrong reserve item, charge count or item status")
		return
	if not karts[0][15].is_equal_approx(CONTACT_POSE):
		_fail("Received wrong kart contact pose")
		return
	if not karts[0][16].is_equal_approx(Vector3(1.25, 2.5, 0.4)):
		_fail("Received wrong glider, trick style or pose")
		return
	if karts[0][17] != 3 or not is_equal_approx(karts[0][19], 0.35):
		_fail("Received wrong wake target or charge")
		return
	if not is_equal_approx(karts[0][18], 0.95):
		_fail("Received wrong spinout duration")
		return
	if not is_equal_approx(karts[0][20], 0.26):
		_fail("Received wrong launch bog time")
		return
	if _received_effects != _effects:
		_fail("Received wrong item field presentation")
		return
	if not is_equal_approx(elapsed, 83.5) or not is_equal_approx(countdown, 2.0) or not is_equal_approx(go_timer, 0.3):
		_fail("Received wrong race timing")
		return
	if state != _previous_state:
		if _state_index >= EXPECTED_STATES.size() or state != EXPECTED_STATES[_state_index]:
			_fail("Unexpected race state %s" % state)
			return
		_state_index += 1
		_previous_state = state
	if state == "race":
		if karts[0].size() > 23 and karts[0][23]:
			_sent_release = true
		_lan.send_controls([0.75, -0.25, true, not _sent_actions, not _sent_actions, not _sent_actions,
			true, not _sent_release], Vector3(0.3, 1.2, 1.8))
		_sent_actions = true
	if state == "results":
		if not is_equal_approx(finish_times.get(0, -1.0), 83.5):
			_fail("Finish timestamp was missing from results")
			return
		_pass()
		_lan.close()


func _pass() -> void:
	_passed = true
	print("LAN %s test passed" % ("host" if _server else "client"))
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
