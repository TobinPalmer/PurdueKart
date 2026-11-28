extends SceneTree
## Exercise input and projectile timing together on the race authority.

const Race := preload("res://main.tscn")
const Field := preload("res://racing/item_field.gd")
const Kind := Field.Kind
const TICK := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Race.instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(0, 1)
	game.state = "race"
	game.item_field.configure_route(PackedVector3Array())
	for rival in game.karts.slice(1):
		rival._bot = false
	var driver = game.karts[0]

	driver.reserve_item_name = "Turbo"
	_arrive_this_tick(game, "Safety Flag")
	_check(driver.item_guard > 0.0 and driver.item_stagger == 0.0
		and driver.item_name == "Turbo" and driver.reserve_item_name.is_empty(),
		"Safety Flag blocks a shot on the same tick and moves the reserve into the front slot")
	_arrive_this_tick(game, "Pit Kit", 1)
	_check(driver.item_guard > 0.0 and driver.item_stagger == 0.0
		and driver.item_name.is_empty(), "The final Pit Kit charge can shield on the same tick")
	_arrive_this_tick(game, "Bell Burst")
	var rows: PackedVector4Array = game.item_field.presentation_snapshot()
	_check(driver.item_stagger == 0.0 and driver.item_name.is_empty()
		and rows.size() == 2 and int(rows[1].x) == Kind.RADIUS_SWEEP,
		"Bell Burst clears the incoming projectile before contact and keeps the pulse")
	_check_spiny_shell(game)
	_arrive_this_tick(game, "")
	_check(driver.item_stagger > 0.0 and driver.spinout_duration > 0.0,
		"The same shot causes a spinout without a defense")

	game.queue_free()
	await process_frame
	if _failures == 0:
		print("Same-tick item defense checks passed")
	quit(0 if _failures == 0 else 1)


func _check_spiny_shell(game: Node) -> void:
	var driver = game.karts[0]
	game.item_field.clear()
	driver.item_guard = 0.0
	driver.item_cooldown = 0.0
	driver.store_item("Turbo")
	_check(game.item_field.spawn(Kind.LEADER_SEEKER, 1, driver.global_position) > 0,
		"Stage an incoming Spiny Shell")
	game.item_field.advance(Field.LEADER_IMPACT_TIME - TICK * 0.5, game.karts)
	_item_key(true)
	game._step_race(TICK, TICK)
	_item_key(false)
	game.controls(0)
	_check(driver.item_stagger == 0.0 and driver.item_name.is_empty()
		and driver.boost_time > 0.0 and game.item_field.presentation_snapshot().is_empty(),
		"Using a Mushroom on the impact tick dodges the Spiny Shell")


func _arrive_this_tick(game: Node, item: String, charges := 1) -> void:
	game.item_field.clear()
	var driver = game.karts[0]
	driver.item_name = item
	driver.item_charges = charges if not item.is_empty() else 0
	driver.item_guard = 0.0
	driver.item_cooldown = 0.0
	driver.boost_time = 0.0
	_check(game.item_field.spawn(Kind.FORWARD_SEEKER, 1,
		driver.global_position + Vector3.RIGHT, Vector3.LEFT) > 0, "Stage an incoming shot")
	if not item.is_empty():
		_item_key(true)
	game._step_race(TICK, TICK)
	_item_key(false)
	game.controls(0)


func _item_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
