extends SceneTree

const CoinField := preload("res://racing/coin_field.gd")
const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150),
		Vector3(150, 0, 150), Vector3(150, 0, 0)])
	var kart := Kart.new()
	var rival := Kart.new()
	var field := CoinField.new()
	root.add_child(kart)
	root.add_child(rival)
	root.add_child(field)
	kart.setup(route, 0, Color.ORANGE, false)
	rival.setup(route, 1, Color.BLUE, false)
	field.build(kart)
	var start := field._positions[0] - Vector3.UP * CoinField.FLOAT_HEIGHT
	var full := field.availability()
	kart.position = Vector3(0, 0, 40)
	field.advance(STEP, [kart], PackedVector3Array([Vector3(0, 0, 20)]))
	_expect(kart.coins == 0 and field.is_available(0), "Following the center line misses the first ground coin pair")
	kart.position = start + Vector3(0, 0, 1.5)
	rival.position = start + Vector3(0, 6, 1.5)
	var approach := PackedVector3Array([start - Vector3(0, 0, 1.5), rival.position])
	field.advance(STEP, [kart, rival], approach)
	_expect(kart.coins == 1 and rival.coins == 0 and not field.is_available(0),
		"Swept contact collects the coin exactly once at track level")
	var collected := field.availability()
	_expect(collected != full, "Availability bitmap changes after collection")
	field.advance(STEP, [kart, rival], approach)
	_expect(kart.coins == 1, "An unavailable coin does not pay out again")
	kart.position = Vector3.ZERO
	field.advance(CoinField.RESPAWN_SECONDS, [kart, rival], PackedVector3Array([kart.position, rival.position]))
	_expect(field.is_available(0), "Coins respawn on the race clock")
	field.apply_availability(collected)
	_expect(not field.is_available(0), "Guest can apply the authoritative field bitmap")
	field.apply_availability(full)

	var earlier := start - Vector3(0, 0, 1.4)
	var later := start - Vector3(0, 0, 1.8)
	kart.position = start
	rival.position = start
	field.advance(STEP, [rival, kart], PackedVector3Array([later, earlier]))
	_expect(kart.coins == 2 and rival.coins == 0, "The earliest swept contact wins when two karts reach one coin")

	kart.add_coins(20)
	_expect(kart.coins == Kart.MAX_COINS, "Coin inventory is capped at ten")
	kart._place_on_route(28.0, 0.0)
	kart.progress = 28.0
	kart.speed = Kart.TOP_SPEED
	for tick in 120:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	_expect(is_equal_approx(kart.speed, Kart.TOP_SPEED + Kart.MAX_COINS * Kart.COIN_SPEED),
		"Coins raise normal top speed and survive ordinary elapsed time")
	kart.item_guard = 2.0
	_expect(not kart.receive_item_hit(1.0, 0.5, true) and kart.coins == 10, "Guarded hits keep coins")
	kart.item_guard = 0.0
	kart.item_requested = true
	_expect(kart.receive_item_hit(1.0, 0.5, true) and kart.coins == 7 and not kart.item_requested,
		"A damaging hit removes three coins and cancels a pending attack")
	_expect(not kart.receive_item_hit(1.0, 0.5, true) and kart.coins == 7, "The same stagger cannot keep removing coins")
	var impact_progress := kart.progress
	kart.store_item("Turbo")
	for tick in 30:
		kart.step(STEP, 1.0, 1.0, true, true, false)
	_expect(kart.speed > 8.0 and kart.progress > impact_progress + 4.0 and kart.boost_time == 0.0
		and kart.item_name == "Turbo", "A recovering kart keeps coasting and cannot cut the spin short with an item")
	_expect(kart._shell.basis.z.dot(Vector3.BACK) < -0.6
		and kart._wheel_rig.transform.is_equal_approx(kart._shell.transform),
		"The chassis and wheels spin together as the kart moves forward")
	var coast_speed := kart.speed
	for tick in 35:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	_expect(kart.item_stagger == 0.0 and kart.speed > coast_speed and kart.progress > impact_progress + 8.0,
		"After recovery, throttle accelerates the moving kart")
	kart._coin_loss_timer = 0.0
	kart.progress = 28.0
	kart._place_on_route(kart.progress, kart._corridor_radius() - 0.05)
	kart.speed = Kart.TOP_SPEED
	kart.heading += PI / 2.0
	kart._travel_heading = kart.heading
	kart.step(STEP, 1.0, 0.0, false, false, false)
	_expect(kart.wall_impact > 0.56 and kart.coins == 4 and kart.speed == 0.0 and kart.item_stagger > 0.0
		and kart.spinout_duration == 0.0, "A hard wall hit removes coins and stops the kart without a spin")
	kart._coin_loss_timer = 0.0
	kart._recover()
	_expect(kart.coins == 1, "Recovery removes coins")
	kart.setup(route, 0, Color.ORANGE, false)
	_expect(kart.coins == 0, "A new race begins with an empty coin count")
	field.clear()
	_expect(field.availability().is_empty(), "Course teardown clears the visible field")
	kart.configure_course(PackedFloat32Array([4.75, 4.75, 4.75, 4.75]), [Vector2i(0, Kart.CourseDevice.GLIDER)])
	field.build(kart)
	var air_coin := field._air_start
	_expect(field._positions.size() == air_coin + 5, "A glider launch has five coins along its flight arc")
	if air_coin < field._positions.size():
		kart.position = field._positions[air_coin] - Vector3.UP * CoinField.FLOAT_HEIGHT
		field.advance(STEP, [kart], PackedVector3Array([kart.position]))
		_expect(field.is_available(air_coin), "A grounded kart cannot claim the airborne line")
		kart._gliding = true
		field.advance(STEP, [kart], PackedVector3Array([kart.position]))
		_expect(kart.coins == 1 and not field.is_available(air_coin), "A glider collects an aerial coin using the shared field bitmap")
	field.free()
	rival.free()
	kart.free()
	print("Race coin failures: ", _failures)
	quit(int(_failures > 0))


func _expect(passed: bool, message: String) -> void:
	if not passed:
		_failures += 1
		push_error(message)
