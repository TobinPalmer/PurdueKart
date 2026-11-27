extends SceneTree

const Session := preload("res://net/session.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lan := Session.new()
	root.add_child(lan)
	_check_interleaved_frames(lan)
	await _check_join_timeout(lan)
	lan.queue_free()
	await process_frame
	print("LAN transport failures: ", _failures)
	quit(int(_failures > 0))


func _check_interleaved_frames(lan: Node) -> void:
	var received: Array[int] = []
	var record := func(_state: String, elapsed: float, _countdown: float, _go: float,
			_finishes: Dictionary, rows: Array) -> void:
		if rows == [[roundi(elapsed)]]:
			received.append(roundi(elapsed))
	lan.snapshot_received.connect(record)
	lan.is_client = true
	lan._race_id = 1
	_part(lan, 1, 0)
	_part(lan, 2, 0)
	_part(lan, 1, 2)
	_part(lan, 1, 1)
	_check(received == [1], "An incomplete newer frame does not erase a complete older frame")
	_part(lan, 2, 1)
	_part(lan, 2, 2)
	_part(lan, 3, 0)
	for index in 3:
		_part(lan, 4, index)
	_part(lan, 3, 1)
	_part(lan, 3, 2)
	_check(received == [1, 2, 4], "Complete updates apply in order and late frames cannot rewind the view")
	lan.snapshot_received.disconnect(record)
	lan.close()


func _part(lan: Node, sequence: int, index: int) -> void:
	var parts := [
		["race", float(sequence), 0.0, 0.0, {}, PackedVector4Array(), -1.0],
		[[sequence]], PackedVector4Array(),
	]
	lan._receive_snapshot_part(1, sequence, index, parts.size(), parts[index])


func _check_join_timeout(lan: Node) -> void:
	# An open UDP socket can receive packets but never replies to the ENet handshake.
	var silent_host := PacketPeerUDP.new()
	if silent_host.bind(0, "127.0.0.1") != OK:
		_check(false, "Open a silent loopback endpoint for the join test")
		return
	var port := silent_host.get_local_port()
	var errors: Array[String] = []
	var record := func(connected: bool, message: String) -> void:
		if not connected:
			errors.append(message)
	lan.connection_changed.connect(record)
	_check(lan.join_game("127.0.0.1", port) == OK, "A silent endpoint begins a pending join")
	await create_timer(8.25).timeout
	_check(errors.size() == 1 and errors[0].begins_with("Host did not respond")
		and not lan.is_client and not lan.connected,
		"A silent host yields one failure and releases the pending peer within eight seconds")
	_check(lan.join_game("127.0.0.1", port) == OK, "A timed-out connection can be retried")
	lan.close()
	silent_host.close()
	lan.connection_changed.disconnect(record)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
