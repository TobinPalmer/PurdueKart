extends SceneTree

const Race := preload("res://main.tscn")
const Kart := preload("res://racing/kart.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const STEP := 1.0 / 60.0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_garage_physics()
	_check_ten_second_gap()
	await _check_race_grid()
	print("CPU pace verification failures: ", _failures)
	quit(int(_failures > 0))


func _kart(cpu: bool, chassis: int) -> Kart:
	var lane := Node3D.new()
	root.add_child(lane)
	var kart := Kart.new()
	lane.add_child(kart)
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 600),
		Vector3(150, 0, 600), Vector3(150, 0, 0)])
	kart.setup(route, 0, Color.GOLD, cpu, 0, 0, DriverRoster.PETE, chassis)
	kart.progress = 45.0
	kart._place_on_route(kart.progress, -2.0)
	kart.bot_skill = Kart.BotSkill.ROOKIE
	return kart


func _check_garage_physics() -> void:
	var player := _kart(false, 5)
	var rookie := _kart(true, 5)
	var lightweight := _kart(true, 4)
	player.coins = 4
	rookie.coins = 4
	var limit := Kart.TOP_SPEED * KartCatalog.stats_for(5, DriverRoster.PETE).x + 4 * Kart.COIN_SPEED
	_check(is_equal_approx(player._power_speed_limit(), limit) and is_equal_approx(rookie._power_speed_limit(), limit)
		and lightweight._power_speed_limit() < limit, "Player and CPU share the garage and coin speed limits")
	for i in 30:
		_step(player)
		_step(rookie)
		_step(lightweight)
	_check(is_equal_approx(player.speed, rookie.speed) and lightweight.speed > rookie.speed,
		"Launch acceleration uses the chassis stats regardless of CPU skill")
	for i in 360:
		_step(player)
		_step(rookie)
		_step(lightweight)
	_check(is_equal_approx(player.speed, limit) and rookie.speed > limit * 0.94
		and rookie.speed <= limit and rookie.speed > lightweight.speed,
		"CPU karts can approach the same catalog top speed with their normal driving inputs")
	player.boost_time = 1.0
	rookie.boost_time = 1.0
	_check(player._power_speed_limit() == Kart.BOOST_SPEED and rookie._power_speed_limit() == Kart.BOOST_SPEED,
		"CPU skill and grid position leave the shared boost cap alone")
	for kart in [player, rookie, lightweight]:
		kart.get_parent().queue_free()


func _check_ten_second_gap() -> void:
	var control := _kart(true, 5)
	var chasing := _kart(true, 5)
	var largest_step := 0.0
	for i in 600:
		var before := chasing.progress
		chasing.update_bot_catchup(65.0, STEP)
		_step(chasing)
		_step(control)
		largest_step = maxf(largest_step, chasing.progress - before)
	var extra := chasing.progress - control.progress
	print("Ten-second chase gained %.2f m" % extra)
	_check(extra > 2.0 and extra < 15.0 and largest_step <= chasing._power_speed_limit() * STEP + 0.01,
		"A ten-second chase makes up a small amount of ground through normal motion (%.2f m)" % extra)
	var high := chasing._bot_catchup
	chasing.update_bot_catchup(0.0, STEP)
	_check(high > 0.95 and chasing._bot_catchup < high and chasing._bot_catchup > 0.95,
		"Catch-up tapers smoothly when the gap closes")
	control.get_parent().queue_free()
	chasing.get_parent().queue_free()


func _check_race_grid() -> void:
	var game := Race.instantiate()
	game.records_path = ""
	game.drivers_path = ""
	game.handling_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_kart_selection(0, 5)
	game.set_kart_selection(1, 4)
	game.start_race(0, 2)
	var first: Kart = game.karts[0]
	var second: Kart = game.karts[1]
	var chasing: Kart = game.karts[2]
	var leading: Kart = game.karts[3]
	_check(first.get_chassis() == 5 and second.get_chassis() == 4 and chasing.get_chassis() == 2
		and chasing._chassis_stats == KartCatalog.stats_for(chasing.get_chassis(), chasing.get_driver_model()),
		"The real split-screen grid equips both players and the CPUs with catalog stats")
	first.progress = 90.0
	second.progress = 40.0
	chasing.progress = 20.0
	leading.progress = 95.0
	game._update_bot_catchup(STEP)
	_check(chasing._bot_catchup == 0.0, "The initial grid gap never triggers the assist")
	game.elapsed = 10.0
	for i in 120:
		game._update_bot_catchup(STEP)
	_check(chasing._bot_catchup > 0.95 and leading._bot_catchup == 0.0 and first._bot_catchup == 0.0,
		"Only CPUs behind the leading active human receive assistance")
	first.finished = true
	second.finished = true
	for i in 120:
		game._update_bot_catchup(STEP)
	_check(chasing._bot_catchup == 0.0, "The assist fades when humans have finished")
	game.queue_free()
	await create_timer(0.3).timeout


func _step(kart: Kart) -> void:
	kart.step(STEP, 1.0, 0.0, false, false, false)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
