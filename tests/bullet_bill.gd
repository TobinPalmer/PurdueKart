extends SceneTree

const Kart := preload("res://racing/kart.gd")
const ItemRules := preload("res://racing/item_rules.gd")
const ItemField := preload("res://racing/item_field.gd")
const Campus := preload("res://map/campus.gd")
const PaceRocket := preload("res://racing/pace_rocket.gd")
const STEP := 1.0 / 60.0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_straight_and_shove()
	_check_exit_selection()
	_check_student_courses()
	if _failures == 0:
		print("Bullet Bill transformation, speed, duration, shove, snapshots and routes passed")
	quit(int(_failures > 0))


func _check_straight_and_shove() -> void:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 600),
		Vector3(100, 0, 600), Vector3(100, 0, 0)])
	var kart := _kart(route, 0, 60.0, 2.5)
	kart.bullet_exits = PackedFloat64Array([130.0 / kart.get_route_length(), 0.43, 0.64, 0.84])
	var rival := _kart(route, 1, 66.0, 0.0)
	var guest := _kart(route, 0, 60.0, 2.5)
	var field := ItemField.new()
	root.add_child(field)
	kart.speed = 18.0
	kart.store_item("Pace Car")
	_check(ItemRules.release(field, [kart, rival], 0, Callable()), "Release Bullet Bill from inventory")
	guest.apply_item_timers_snapshot(kart.item_timers_snapshot())
	for racer in [kart, guest]:
		_check(racer._pace_rocket.visible and not racer._shell.visible and not racer._wheel_rig.visible
			and not racer._air_visual.visible, "The full rocket replaces the model on host and guest")
	var smoke := kart._pace_rocket.get_node(^"Smoke") as CPUParticles3D
	# The gap between puffs where they leave the trail fastest, at the end of their life.
	var gap := (smoke.initial_velocity_max + smoke.linear_accel_max * smoke.lifetime) * smoke.lifetime / smoke.amount
	_check(gap < PaceRocket.SMOKE_END * 0.8 and smoke.color_ramp.sample(0.3).a < 0.36,
		"The rocket's smoke puffs overlap into one see-through trail")
	var current := 0.0
	var maximum := 0.0
	var shoved := false
	var largest_travel := 0.0
	while kart.item_autopilot > 0.0 and current < 13.0:
		var previous := PackedVector3Array([kart.position, rival.position])
		kart.step(STEP, -1.0, 1.0, true, true, false)
		rival.step(STEP, 0.0, 0.0, false, false, false)
		Kart.resolve_contacts([kart, rival], Callable(), previous)
		shoved = shoved or (rival.item_stagger > 0.0 and absf(rival._contact_velocity.x) > 7.0)
		largest_travel = maxf(largest_travel, kart.position.distance_to(previous[0]))
		maximum = maxf(maximum, kart.speed)
		if kart.item_autopilot > 0.0:
			_check(not kart.receive_obstacle_hit(STEP) and not kart.receive_item_hit(STEP, 0.0),
				"Items and obstacles cannot interrupt the rocket")
		current += STEP
	_check(shoved and absf(rival.position.x) > 0.6, "A swept contact shoves the rival toward the available side")
	_check(current < 3.0 and is_equal_approx(maximum, Kart.BULLET_SPEED)
		and absf(kart.progress - 130.0) < 0.001 and largest_travel < 0.72,
		"The rocket follows the route at its speed cap and hands control back at the next exit")
	guest.apply_item_timers_snapshot(kart.item_timers_snapshot())
	for racer in [kart, guest]:
		_check(not racer._pace_rocket.visible and racer._shell.visible and racer._wheel_rig.visible
			and not racer._air_visual.visible,
			"The original equipped kart returns at handover")
	_check(kart.speed - kart._normal_speed_limit() < 1.0, "The rocket eases back to the garage speed cap")
	field.free()
	for racer in [kart, rival, guest]:
		racer.free()


func _check_exit_selection() -> void:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 60),
		Vector3(60, 0, 60), Vector3(60, 0, 0)])
	var kart := _kart(route, 0, 230.0, 0.0)
	kart.bullet_exits = PackedFloat64Array([0.05, 0.28, 0.53, 0.77])
	kart.start_bullet_bill()
	_check(absf(kart._bullet_exit_progress - 252.0) < 0.001, "The next exit wraps across the lap line")
	for tick in 180:
		if kart.item_autopilot <= 0.0:
			break
		kart.step(STEP * 0.7, 0.0, 0.0, false, false, false, false, STEP)
	_check(absf(kart.progress - 252.0) < 0.001, "A slower engine class uses the same physical handoff")
	kart.progress = kart.get_route_length() * Kart.RACE_LAPS - 8.0
	kart._place_on_route(kart.progress, 0.0)
	kart.lap = Kart.RACE_LAPS
	kart.start_bullet_bill()
	_check(absf(kart._bullet_exit_progress - kart.get_route_length() * Kart.RACE_LAPS) < 0.001,
		"The race finish ends the rocket before a next-lap exit")
	kart.free()


func _check_student_courses() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	for index in campus.titles.size():
		campus.build(index)
		var kart := _kart(campus.route, 0, 10.0, 0.0)
		kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
			40.0, campus.course_banks, campus.lane_boosts)
		kart.bullet_exits = campus.bullet_exits
		_check(kart.bullet_exits.size() == 4, "%s has four handoff points" % campus.titles[index])
		for i in kart.bullet_exits.size():
			var entry := kart.bullet_exits[i] + 0.01
			var next_exit := kart.bullet_exits[(i + 1) % kart.bullet_exits.size()] + float(i == 3)
			var length := kart.get_route_length()
			kart.progress = length * entry
			kart._place_on_route(kart.progress, 0.0)
			kart.start_bullet_bill()
			var speed_peak := 0.0
			var time := 0.0
			while kart.item_autopilot > 0.0 and time < 13.0:
				var before := kart.progress
				kart.step(STEP, -1.0, -1.0, true, true, false, false, STEP)
				_check(kart.position.is_finite() and kart.progress > before and kart.wall_impact == 0.0,
					"%s follows its authored road through the item" % campus.titles[index])
				speed_peak = maxf(speed_peak, kart.speed)
				time += STEP
			_check(time < 8.0 and is_equal_approx(speed_peak, Kart.BULLET_SPEED)
				and absf(kart.progress - next_exit * length) < 0.002 and not kart._airborne(),
				"%s hands back control on the expected authored exit in under eight seconds" % campus.titles[index])
		kart.free()
	campus.free()


func _kart(route: PackedVector3Array, slot: int, progress: float, lane: float) -> Kart:
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(route, slot, Color.GOLD, false)
	kart.pickups_enabled = false
	kart.progress = progress
	kart._place_on_route(progress, lane)
	return kart


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
