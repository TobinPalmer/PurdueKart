extends SceneTree

const Kart := preload("res://racing/kart.gd")
const Field := preload("res://racing/item_field.gd")
const Rules := preload("res://racing/item_rules.gd")
const STEP := 1.0 / 60.0
const ROUTE := [
	Vector3.ZERO, Vector3(0.0, 0.0, 120.0),
	Vector3(24.0, 0.0, 120.0), Vector3(24.0, 0.0, 0.0),
]

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := Field.new()
	var driver := Kart.new()
	var rival := Kart.new()
	for node in [field, driver, rival]:
		root.add_child(node)
	field.configure_route(PackedVector3Array(ROUTE))
	_reset(driver, rival, field)
	_check_rail_release(driver, rival, field)
	_reset(driver, rival, field)
	_check_sweep_at_capacity(driver, field)
	_reset(driver, rival, field)
	_check_promoted_cooldown(driver, field)
	for node in [field, driver, rival]:
		node.queue_free()
	await process_frame
	print("Item release edge-case failures: ", _failures)
	quit(int(_failures > 0))


func _reset(driver: Kart, rival: Kart, field: Node3D) -> void:
	var route := PackedVector3Array(ROUTE)
	field.clear()
	driver.setup(route, 0, Color.GOLD, false)
	rival.setup(route, 1, Color.BLUE, false)
	driver.progress = 30.0
	rival.progress = 30.0
	driver._place_on_route(driver.progress, 0.0)
	rival._place_on_route(rival.progress, 0.0)


func _check_rail_release(driver: Kart, rival: Kart, field: Node3D) -> void:
	driver._place_on_route(driver.progress, driver._corridor_radius() - 0.01)
	driver.heading = PI * 0.5
	driver.store_item("Bank Shot")
	var victims: Array[int] = []
	field.hit.connect(func(_id: int, _kind: int, _owner: int, target: int, _point: Vector3) -> void:
		victims.append(target))
	_check(Rules.release(field, [driver, rival], 0, Callable()), "Bank Shot releases next to the rail")
	field.advance(0.22, [driver, rival])
	_check(victims == [1], "An outward Bank Shot next to the rail bounces back onto the track")
	field.clear()
	driver.heading = -PI * 0.5
	driver.store_item("Marker")
	_check(Rules.release(field, [driver, rival], 0, Callable()), "A driver can drop a Marker beside the rail")
	var rows: PackedVector4Array = field.presentation_snapshot()
	_check(rows.size() == 2 and rows[0].x > driver.position.x and rows[0].x < 4.75,
		"The Marker stays just inside the rail if the rear bumper points outside")


func _check_sweep_at_capacity(driver: Kart, field: Node3D) -> void:
	for slot in Field.MAX_EFFECTS - 1:
		field.spawn(Field.Kind.TRAP, 1, Vector3(0.0, 0.0, 65.0 + slot))
	var nearby: int = field.spawn(Field.Kind.TRAP, 1, driver.position + Vector3.FORWARD)
	driver.store_item("Bell Burst")
	var used := Rules.release(field, [driver], 0, Callable())
	var rows: PackedVector4Array = field.presentation_snapshot()
	var nearby_left := false
	for index in range(0, rows.size(), 2):
		nearby_left = nearby_left or int(rows[index].w) == nearby
	_check(used and driver.item_name.is_empty() and not nearby_left and rows.size() == 2 * Field.MAX_EFFECTS
		and int(rows[-1].x) == Field.Kind.RADIUS_SWEEP,
		"Bell Burst clears a nearby hazard and uses the freed slot even when the field is full")
	field.clear()
	for slot in Field.MAX_EFFECTS:
		field.spawn(Field.Kind.TRAP, 1, Vector3(0.0, 0.0, 65.0 + slot))
	var original: PackedVector4Array = field.presentation_snapshot()
	driver.store_item("Bell Burst")
	_check(not Rules.release(field, [driver], 0, Callable()) and driver.item_name == "Bell Burst"
		and field.presentation_snapshot() == original, "A full field of distant hazards preserves the item and field")
	field.clear()
	_check(Rules.release(field, [driver], 0, Callable()) and field.presentation_snapshot().size() == 2,
		"Bell Burst still launches normally on an empty field")


func _check_promoted_cooldown(driver: Kart, field: Node3D) -> void:
	driver.store_item("Marker")
	driver.store_item("Turbo")
	_check(Rules.release(field, [driver], 0, Callable()) and driver.item_cooldown > 0.0,
		"Using a Marker promotes the reserve while the release cooldown is active")
	driver.step(STEP, 1.0, 0.0, false, true, false)
	_check(driver.item_name == "Turbo" and driver.boost_time == 0.0,
		"A promoted Turbo cannot bypass the active release cooldown")
	for frame in 38:
		driver.step(STEP, 1.0, 0.0, false, false, false)
	driver.step(STEP, 1.0, 0.0, false, true, false)
	_check(driver.item_name.is_empty() and driver.boost_time > 0.0,
		"The promoted Turbo activates normally after the cooldown")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
