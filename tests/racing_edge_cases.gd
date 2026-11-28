extends SceneTree

const Kart := preload("res://racing/kart.gd")
const Field := preload("res://racing/item_field.gd")
const Rules := preload("res://racing/item_rules.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var route := PackedVector3Array([
		Vector3.ZERO, Vector3(0.0, 0.0, 120.0),
		Vector3(24.0, 0.0, 120.0), Vector3(24.0, 0.0, 0.0),
	])
	var attacker := Kart.new()
	var rival := Kart.new()
	var field := Field.new()
	root.add_child(attacker)
	root.add_child(rival)
	root.add_child(field)
	attacker.setup(route, 0, Color.GOLD, false)
	rival.setup(route, 1, Color.BLUE, false)
	field.configure_route(route)
	_check_airborne_trap(attacker, rival, field)
	_check_slipstream_decks(attacker, rival)
	_check_glider_slowdown(attacker, rival, field)
	attacker.queue_free()
	rival.queue_free()
	field.queue_free()
	await process_frame
	print("Racing edge-case check failures: ", _failures)
	quit(int(_failures > 0))


func _check_airborne_trap(attacker: Kart, rival: Kart, field: Node3D) -> void:
	_stage(attacker, 30.0, 18.0)
	attacker._air_height = 3.25
	attacker.position.y += attacker._air_height
	_stage(rival, 27.9, 14.0)
	var victims: Array[int] = []
	field.hit.connect(func(_id: int, _kind: int, _owner: int, target: int, _point: Vector3) -> void:
		victims.append(target))
	attacker.store_item("Marker")
	_check(Rules.release(field, [attacker, rival], 0, Callable()), "A flying driver can drop a marker")
	field.advance(Field.TRAP_ARM_TIME + STEP, [attacker, rival])
	_check(victims == [1], "A marker dropped in flight lands at road height and can hit a grounded rival")
	field.clear()
	attacker._clear_flight()


func _check_slipstream_decks(attacker: Kart, rival: Kart) -> void:
	_stage(attacker, 30.0, 18.0)
	_stage(rival, 39.0, 20.0)
	rival.position.y += 3.25
	attacker.store_item("Slipstream")
	attacker.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([attacker, rival])
	_check(attacker.item_name == "Slipstream" and is_equal_approx(rival.speed, 20.0),
		"Slipstream stays in the item slot when the only rival ahead is above the driving lane")
	rival._place_on_route(rival.progress, 0.0)
	attacker.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([attacker, rival])
	_check(attacker.item_name.is_empty() and rival.speed < 20.0,
		"Slipstream works normally when the rival is back on the same deck")


func _check_glider_slowdown(attacker: Kart, rival: Kart, field: Node3D) -> void:
	_stage(rival, 30.0, 24.0)
	rival._gliding = true
	rival._glide_start = 29.0
	rival._glide_span = 100.0
	attacker.store_item("Grid Surge")
	var affect := func(_owner: int, target: int, duration: float, scale: float, _kind := -1) -> void:
		if target == 1:
			rival.receive_item_hit(duration, scale)
	_check(Rules.release(field, [attacker, rival], 0, affect), "Release Grid Surge during a rival's glide")
	for frame in 75:
		rival.step(STEP, 1.0, 0.0, false, false, false)
	_check(rival._gliding and rival.item_stagger > 0.0 and rival.speed < 17.2,
		"A glider stays speed-limited until Grid Surge wears off")
	for frame in 55:
		rival.step(STEP, 1.0, 0.0, false, false, false)
	_check(rival._gliding and rival.item_stagger == 0.0 and rival.speed > 18.0,
		"The glider accelerates normally once the slowdown clears")


func _stage(kart: Kart, distance: float, speed: float) -> void:
	kart.progress = distance
	kart._place_on_route(distance, 0.0)
	kart.speed = speed
	kart.boost_time = 0.0
	kart.item_cooldown = 0.0


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
