extends SceneTree
## A waiting host's beacon reaches a guest searching on the same machine.

const Session = preload("res://net/session.gd")
const WAIT_MS := 5000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host = Session.new()
	var guest = Session.new()
	root.add_child(host)
	root.add_child(guest)
	var found := []
	guest.host_found.connect(func(address: String) -> void: found.append(address))
	guest.discover_hosts()
	if host.host_game(Session.DEFAULT_PORT + 7) != OK:
		_fail("Host could not open its port")
		return
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while found.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if found.is_empty():
		_fail("The guest never heard the host's beacon")
		return
	host.close()
	guest.close()
	print("LAN discovery passed: ", found[0])
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
