extends SceneTree
## A kart that loses coins to a hit spills them, and a LAN guest, which learns the coin
## count and the stagger on separate channels in either order, spills the same coins.
## Nothing spills for a wall knock, a fall, a restart or a battle, and spent coins hide.

const CoinSpill := preload("res://racing/coin_spill.gd")
const Kart := preload("res://racing/kart.gd")
const TICK := 1.0 / 60.0

var _failures := 0


class StubKart extends Node3D:
	var coins := 0
	var item_stagger := 0.0
	var battle_mode := false
	var heading := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_check(CoinSpill.COIN_LOSS == Kart.COIN_LOSS, "The spill matches the most coins a hit takes")
	_host_hit()
	_guest_orders()
	_no_spill()
	_flight()
	_capacity()
	_real_kart()
	await process_frame
	quit(int(_failures > 0))


## A world with one stub kart already watched once with [param coins] and no stagger.
func _world(coins: int, now := 0.0) -> StubKart:
	var world := Node3D.new()
	root.add_child(world)
	var kart := StubKart.new()
	world.add_child(kart)
	kart.coins = coins
	CoinSpill.watch([kart], now)
	return kart


func _spill_of(kart: Node3D) -> CoinSpill:
	return kart.get_parent().get_node_or_null(^"CoinSpill") as CoinSpill


func _coins_flying(kart: Node3D) -> int:
	var spill := _spill_of(kart)
	return spill.multimesh.visible_instance_count if spill != null and spill.visible else 0


func _host_hit() -> void:
	var kart := _world(5)
	kart.coins = 2
	kart.item_stagger = 0.9
	CoinSpill.watch([kart], TICK)
	var spill := _spill_of(kart)
	_check(spill != null and spill.active_spills() == 1 and _coins_flying(kart) == 3,
		"A hit that takes three coins spills three")
	_check(spill.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and spill.multimesh.mesh.get_surface_count() == 1,
		"Spilled coins use the race coin and cast no shadow")
	kart.item_stagger -= TICK
	CoinSpill.watch([kart], TICK * 2.0)
	_check(spill.active_spills() == 1, "One hit spills once")
	kart.get_parent().free()

	kart = _world(2)
	kart.coins = 0
	kart.item_stagger = 0.7
	CoinSpill.watch([kart], TICK)
	_check(_coins_flying(kart) == 2, "A hit spills only the coins the kart had")
	kart.get_parent().free()


func _guest_orders() -> void:
	# The stagger arrives in a snapshot first and the coin count a moment later.
	var kart := _world(6)
	kart.item_stagger = 0.85
	CoinSpill.watch([kart], 0.05)
	_check(_spill_of(kart) == null, "A stagger alone spills nothing yet")
	kart.item_stagger = 0.8
	CoinSpill.watch([kart], 0.1)
	kart.coins = 3
	kart.item_stagger = 0.72
	CoinSpill.watch([kart], 0.18)
	_check(_coins_flying(kart) == 3, "The coin count that follows its stagger spills the coins")
	kart.get_parent().free()

	# The coin count arrives first and the stagger a moment later.
	kart = _world(4)
	kart.coins = 1
	CoinSpill.watch([kart], 0.05)
	_check(_spill_of(kart) == null, "A coin drop alone spills nothing yet")
	CoinSpill.watch([kart], 0.15)
	kart.item_stagger = 0.8
	CoinSpill.watch([kart], 0.25)
	_check(_coins_flying(kart) == 3, "The stagger that follows a coin drop spills the coins")
	kart.item_stagger = 0.75
	CoinSpill.watch([kart], 0.3)
	_check(_spill_of(kart).active_spills() == 1, "A guest spills each hit once")
	kart.get_parent().free()

	# Too far apart to be one hit.
	kart = _world(4)
	kart.coins = 1
	CoinSpill.watch([kart], 0.05)
	CoinSpill.watch([kart], 0.3)
	kart.item_stagger = 0.8
	CoinSpill.watch([kart], 0.05 + CoinSpill.MATCH_WINDOW + 0.1)
	_check(_spill_of(kart) == null, "A coin drop and a stagger far apart spill nothing")
	kart.get_parent().free()


func _no_spill() -> void:
	# A wall knock takes coins with no stagger.
	var kart := _world(5)
	kart.coins = 2
	for tick in 30:
		CoinSpill.watch([kart], TICK * (tick + 1))
	_check(_spill_of(kart) == null, "A wall knock spills nothing")
	kart.get_parent().free()

	# A restart empties the purse and ends the stagger together.
	kart = _world(3)
	kart.item_stagger = 0.6
	CoinSpill.watch([kart], 0.1)
	kart.coins = 3
	CoinSpill.watch([kart], 0.6)
	kart.coins = 0
	kart.item_stagger = 0.0
	CoinSpill.watch([kart], 0.7)
	_check(_spill_of(kart) == null, "A restart spills nothing")
	kart.get_parent().free()

	# A reset that clears more coins than any hit takes.
	kart = _world(8)
	kart.coins = 0
	kart.item_stagger = 0.5
	CoinSpill.watch([kart], 0.1)
	_check(_spill_of(kart) == null, "A larger fall than a hit takes is a reset")
	kart.get_parent().free()

	# A guest's fall recovery takes coins while a stale snapshot still shows the
	# stagger from a hit long before.
	kart = _world(5)
	kart.item_stagger = 1.6
	CoinSpill.watch([kart], 0.1)
	kart.item_stagger = 1.0
	CoinSpill.watch([kart], 0.7)
	kart.coins = 2
	CoinSpill.watch([kart], 0.8)
	CoinSpill.watch([kart], 1.2)
	_check(_spill_of(kart) == null, "A drop long after the stagger began spills nothing")
	kart.get_parent().free()

	# Battle balloons, not coins.
	kart = _world(5)
	kart.battle_mode = true
	kart.coins = 2
	kart.item_stagger = 0.9
	CoinSpill.watch([kart], TICK)
	_check(_spill_of(kart) == null, "A battle spills nothing")
	kart.get_parent().free()


func _flight() -> void:
	var kart := _world(5)
	kart.position = Vector3(10.0, 0.0, -4.0)
	kart.coins = 2
	kart.item_stagger = 0.9
	CoinSpill.watch([kart], TICK)
	var spill := _spill_of(kart)
	_check(spill.is_processing() and spill.multimesh.instance_count == CoinSpill.COIN_LOSS * CoinSpill.MAX_SPILLS,
		"A spill animates from one shared multimesh")
	_check(spill._spills[0].origin.is_equal_approx(kart.position), "A spill starts at its kart")
	# The headless renderer keeps no multimesh transforms, so check the placement itself.
	var low := INF
	var near := INF
	var small := INF
	for i in 3:
		var placed := CoinSpill.coin_transform(kart.position, 0.4, 3, i, 0.25)
		low = minf(low, placed.origin.y)
		near = minf(near, Vector2(placed.origin.x - kart.position.x, placed.origin.z - kart.position.z).length())
		small = minf(small, placed.basis.get_scale().x)
	_check(low > CoinSpill.LAUNCH_HEIGHT and near > 0.5 and small > 0.8 * CoinSpill.COIN_SCALE,
		"Coins arc up and out of the kart at full size")
	_check(CoinSpill.coin_transform(kart.position, 0.4, 3, 0, 0.0).basis.get_scale().x < 0.01
		and CoinSpill.coin_transform(kart.position, 0.4, 3, 0, CoinSpill.LIFETIME).basis.get_scale().x < 0.01,
		"A coin pops in from nothing and shrinks away to nothing")
	# The coins fan over the kart's sides and nose, never back into the chase camera.
	var behind := 0.0
	var both_sides := true
	for heading: float in [0.0, 1.3, -2.4]:
		var forward := Vector3(sin(heading), 0.0, cos(heading))
		var side := Vector3(cos(heading), 0.0, -sin(heading))
		for count in range(1, CoinSpill.COIN_LOSS + 1):
			var first := Vector3.ZERO
			var last := Vector3.ZERO
			for i in count:
				var out := CoinSpill.coin_transform(Vector3.ZERO, -heading, count, i, 0.3).origin * Vector3(1.0, 0.0, 1.0)
				behind = maxf(behind, -out.normalized().dot(forward))
				if i == 0:
					first = out
				last = out
			if count > 1 and first.dot(side) * last.dot(side) >= 0.0:
				both_sides = false
	_check(behind < 0.3 and both_sides, "Spilled coins fan out to both sides and ahead, never back at the camera")
	spill.advance(0.25)
	kart.position += Vector3(3.0, 0.0, 0.0)
	spill.advance(0.0)
	_check(spill._spills[0].origin.is_equal_approx(kart.position), "Spilled coins keep up with the kart")
	spill.advance(CoinSpill.LIFETIME)
	_check(spill.active_spills() == 0 and not spill.visible and spill.multimesh.visible_instance_count == 0
		and not spill.is_processing(), "Spent coins hide and stop updating")
	kart.get_parent().free()


func _capacity() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var karts: Array = []
	for i in CoinSpill.MAX_SPILLS + 2:
		var kart := StubKart.new()
		world.add_child(kart)
		kart.position = Vector3(i * 4.0, 0.0, 0.0)
		kart.coins = 5
		karts.append(kart)
	CoinSpill.watch(karts, 0.0)
	for kart in karts:
		kart.coins = 2
		kart.item_stagger = 0.9
	CoinSpill.watch(karts, TICK)
	var spill := world.get_node(^"CoinSpill") as CoinSpill
	_check(spill.active_spills() == CoinSpill.MAX_SPILLS
		and spill.multimesh.visible_instance_count <= spill.multimesh.instance_count,
		"Spills beyond the cap retire the oldest")
	var spills := 0
	for child in world.get_children():
		spills += int(child is CoinSpill)
	_check(spills == 1, "Every spill shares one node")
	world.free()


func _real_kart() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150), Vector3(150, 0, 150), Vector3(150, 0, 0)])
	var kart := Kart.new()
	var rival := Kart.new()
	world.add_child(kart)
	world.add_child(rival)
	kart.setup(route, 0, Color.ORANGE, false)
	rival.setup(route, 1, Color.BLUE, false)
	kart.coins = 5
	Kart.update_item_visuals([kart, rival])
	_check(kart.receive_item_hit(0.9, 0.5, true) and kart.coins == 2, "A real hit takes three coins")
	Kart.update_item_visuals([kart, rival])
	var spill := world.get_node_or_null(^"CoinSpill") as CoinSpill
	_check(spill != null and spill.active_spills() == 1 and spill.multimesh.visible_instance_count == 3,
		"The kart's item visuals spill the coins from a real hit")
	spill.advance(CoinSpill.LIFETIME)
	kart.item_stagger = 0.0
	kart._coin_loss_timer = 0.0
	kart.lose_coins()
	Kart.update_item_visuals([kart, rival])
	_check(kart.coins == 0 and spill.active_spills() == 0, "A real wall knock spills nothing")
	world.free()
