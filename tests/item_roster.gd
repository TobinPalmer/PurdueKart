extends SceneTree

const Catalog = preload("res://racing/item_catalog.gd")
const Field = preload("res://racing/item_field.gd")
const Kart = preload("res://racing/kart.gd")
const Rules = preload("res://racing/item_rules.gd")
const Kind = Field.Kind
const TICK := 1.0 / 60.0
const PROJECTILE_ITEMS := {
	"Marker": Kind.TRAP,
	"Marker Trio": Kind.TRAP,
	"Bank Shot": Kind.RICOCHET,
	"Bank Trio": Kind.RICOCHET,
	"Route Finder": Kind.FORWARD_SEEKER,
	"Finder Trio": Kind.FORWARD_SEEKER,
	"Lead Signal": Kind.LEADER_SEEKER,
	"Time Charge": Kind.TIMED_BLAST,
	"Rally Volley": Kind.STRAIGHT,
	"Return Disc": Kind.RETURN_DISC,
	"Bell Burst": Kind.RADIUS_SWEEP,
}

var _field: Field
var _karts: Array[Kart] = []
var _used := {}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_field = Field.new()
	root.add_child(_field)
	_field.hit.connect(_field_hit)
	_ranked_pickups()
	_projectiles()
	_status_items()
	_charge_and_reserve()
	_pit_kit()
	_counterplay()
	_steal_and_hop()
	for item in Catalog.ITEMS:
		_expect(_used.has(item), "Roster entry exercised: " + item)
		_expect(not Catalog.get_display_name(item).is_empty() and not Catalog.get_description(item).is_empty()
			and not Catalog.get_symbol(item).is_empty() and Catalog.get_tint(item).a == 1.0,
			"Roster entry has readable HUD metadata: " + item)
	_expect(Catalog.get_display_name("").is_empty() and Catalog.get_description("unknown").is_empty()
		and Catalog.get_symbol("unknown").is_empty(), "Empty and unknown items have safe HUD metadata")
	if _failures == 0:
		print("Item roster checks passed for %d items" % _used.size())
	quit(0 if _failures == 0 else 1)


func _ranked_pickups() -> void:
	var pools := [Catalog.LEAD_POOL, Catalog.CHASE_POOL, Catalog.REAR_POOL, Catalog.BATTLE_POOL]
	for pool_index in pools.size():
		var pool: Array = pools[pool_index]
		var battle := pool_index == 3
		var place := 1 if battle else 2 * pool_index + 1
		var seen := {}
		for seed in range(1, 65):
			for draw in 6:
				seen[Catalog.roll(place, 6, 0, draw, battle, seed)] = true
		var deck := []
		for draw in pool.size():
			var item := Catalog.roll(place, 6, 0, draw, battle, 532422)
			_expect(item == Catalog.roll(place, 6, 0, draw + pool.size(), battle, 532422),
				"Seeded deck repeats deterministically over a full cycle")
			deck.append(item)
		deck.sort()
		var expected := pool.duplicate()
		expected.sort()
		_expect(deck == expected, "Seeded deck preserves item weighting")
		for item in pool:
			_expect(seen.has(item), "Grid slot zero can draw %s from pool %d in its first six pickups" % [item, pool_index])


func _projectiles() -> void:
	for item in PROJECTILE_ITEMS:
		_reset()
		var kart = _karts[0]
		_expect(kart.store_item(item) and _press(0), "Launch " + item)
		var kind: int = PROJECTILE_ITEMS[item]
		if kind == Kind.LEADER_SEEKER:
			_field.advance(TICK, _karts)
			_expect(_field.is_warned(2) and not _field.is_warned(0), "Lead Signal warns the highest-progress rival")
		var rows: PackedVector4Array = _field.presentation_snapshot()
		_expect(rows.size() == 2 and int(rows[1].x) == kind, "Field kind for " + item)
		_expect_charge(kart, item)


func _status_items() -> void:
	for item in ["Turbo", "Turbo Trio", "Turbo Relay", "Grip", "Slipstream", "Pace Car",
			"Chalk Cloud", "Grid Surge", "Safety Flag", "Track Hound", "Medallion"]:
		_reset()
		var kart = _karts[0]
		var rival = _karts[1]
		var leader = _karts[2]
		_expect(kart.store_item(item) and _press(0), "Use " + item)
		match item:
			"Turbo", "Turbo Trio", "Turbo Relay":
				_expect(kart.boost_time > 0.0, item + " grants a boost")
			"Grip":
				_expect(kart._grip_time > 0.0, "Grip grants handling time")
			"Slipstream":
				_expect(kart.slipstream_target == 1 and rival.speed < 15.0, "Slipstream takes pace from a close rival")
			"Pace Car":
				_expect(kart.item_autopilot > 0.0 and kart.item_guard > 0.0, "Pace Car engages protected autopilot")
			"Chalk Cloud":
				_expect(rival.item_obscured > 0.0 and leader.item_obscured > 0.0 and kart.item_obscured == 0.0,
					"Chalk Cloud obscures rivals only")
			"Grid Surge":
				_expect(rival.item_stagger > 0.0 and leader.item_stagger > 0.0 and kart.item_stagger == 0.0,
					"Grid Surge slows rivals only")
			"Safety Flag":
				_expect(kart.item_guard > 0.0, "Safety Flag grants immunity")
			"Track Hound":
				_expect(rival.item_stagger > 0.0 and leader.item_stagger == 0.0 and kart.boost_time > 0.0,
					"Track Hound hits the nearby rival ahead and boosts its owner")
			"Medallion":
				_expect(kart.medallions == 1, "Medallion grants one token")
		_expect_charge(kart, item)


func _charge_and_reserve() -> void:
	_reset()
	var kart = _karts[0]
	_expect(kart.store_item("Bank Trio") and kart.store_item("Turbo Trio"), "Both slots accept charged items")
	_expect(not kart.store_item("Safety Flag"), "Full inventory rejects a third item")
	_expect(_press(0) and kart.item_name == "Bank Trio" and kart.item_charges == 2, "First use retains two charges")
	_expect(not _press(0) and kart.item_charges == 2, "Cooldown preserves charges")
	kart.item_cooldown = 0.0
	_expect(_press(0) and kart.item_charges == 1 and kart.reserve_item_name == "Turbo Trio", "Second use preserves reserve")
	kart.item_cooldown = 0.0
	_expect(_press(0) and kart.item_name == "Turbo Trio" and kart.item_charges == 3 and kart.reserve_item_name.is_empty(),
		"Last charge promotes the reserve with its full charges")

	_reset()
	kart = _karts[0]
	for index in Field.MAX_EFFECTS:
		_field.spawn(Kind.TRAP, 1, Vector3(index, 0.0, 90.0))
	_expect(kart.store_item("Marker Trio") and not _press(0) and kart.item_charges == 3,
		"A rejected field spawn preserves the active item and all charges")


func _pit_kit() -> void:
	_reset()
	var kart = _karts[0]
	_expect(kart.store_item("Pit Kit") and kart.store_item("Grip"), "Pit Kit occupies one slot")
	for index in 8:
		kart.item_cooldown = 0.0
		var item := Catalog.kit_item(index)
		_expect(_press(0), "Pit Kit releases " + item)
		if index < 7:
			_expect(kart.item_name == "Pit Kit" and kart.item_charges == 7 - index, "Pit Kit spends one charge per use")
	_expect(kart.item_name == "Grip" and kart.item_charges == 1 and kart.reserve_item_name.is_empty(),
		"Pit Kit promotes the reserve after eight uses")
	_expect(kart.medallions == 1 and kart.item_guard > 0.0 and _karts[1].item_obscured > 0.0,
		"Pit Kit applies its token, protection, and visibility effects")


func _counterplay() -> void:
	_reset()
	var kart = _karts[0]
	var rival = _karts[1]
	_expect(rival.store_item("Safety Flag") and _press(1), "Rival arms protection")
	_expect(kart.store_item("Route Finder") and _press(0), "Launch a seeker at the protected rival")
	for _frame in 15:
		_field.advance(TICK, _karts)
	_expect(rival.item_stagger == 0.0 and _field.presentation_snapshot().is_empty(),
		"Protection blocks the seeker impact")
	_expect(kart.store_item("Grid Surge") and kart.store_item("Chalk Cloud"), "Load field effects")
	kart.item_cooldown = 0.0
	_expect(_press(0) and _press(0), "Use field effects against protected and exposed rivals")
	_expect(rival.item_stagger == 0.0 and rival.item_obscured == 0.0
		and _karts[2].item_stagger > 0.0 and _karts[2].item_obscured > 0.0, "Protection blocks slowdown and obscuring")
	_expect(not _karts[2].receive_item_hit(2.0, 0.3), "Existing stagger blocks a repeated hit")

	_reset()
	kart = _karts[0]
	var near := _field.spawn(Kind.TRAP, 1, kart.position + Vector3(1, 0, 1))
	var far := _field.spawn(Kind.TRAP, 1, kart.position + Vector3(0, 0, 30))
	_expect(near > 0 and far > 0 and kart.store_item("Bell Burst") and _press(0), "Use Bell Burst next to a trap")
	var rows: PackedVector4Array = _field.presentation_snapshot()
	_expect(rows.size() == 4 and int(rows[0].w) == far and int(rows[3].x) == Kind.RADIUS_SWEEP,
		"Bell Burst clears the near trap and preserves the far trap")


func _steal_and_hop() -> void:
	_reset()
	var kart = _karts[0]
	var rival = _karts[1]
	var leader = _karts[2]
	_expect(kart.store_item("Decoy Pennant") and kart.store_item("Grip"), "Load a steal and a reserve")
	_expect(not _press(0) and kart.item_name == "Decoy Pennant", "Steal is retained without a target")
	_expect(rival.store_item("Turbo") and leader.store_item("Bank Trio") and leader.store_item("Marker"), "Load potential targets")
	rival.item_guard = 3.0
	leader.use_item_charge()
	leader.step(TICK, 0.5, 0.0, false, true, false)
	_expect(leader.item_requested, "The victim requests an item on the same tick")
	_expect(_press(0), "Steal bypasses the nearer protected rival")
	_expect(kart.item_name == "Bank Trio" and kart.item_charges == 2 and kart.reserve_item_name == "Grip"
		and leader.item_name == "Marker" and leader.item_charges == 1 and rival.item_name == "Turbo",
		"Steal preserves remaining charges and both karts’ reserve behavior")
	_expect(not leader.item_requested, "The victim's pending use cannot discharge the promoted reserve")

	_reset()
	kart = _karts[0]
	_expect(kart.store_item("Vault") and not _press(0) and kart.item_hop == 0.0, "Vault cannot activate in a race")
	kart.battle_mode = true
	_expect(_press(0) and kart.item_hop > 0.0 and kart.item_guard > 0.0 and kart.item_name.is_empty(),
		"Battle Vault grants a protected hop and spends its charge")


func _reset() -> void:
	_field.clear()
	for kart in _karts:
		kart.free()
	_karts.clear()
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 100),
		Vector3(35, 0, 100), Vector3(35, 0, 0)])
	for i in 3:
		var kart := Kart.new()
		root.add_child(kart)
		kart.setup(route, i, Color.WHITE, false)
		kart.progress = 20.0 + 5.0 * i
		kart._place_on_route(kart.progress, 0.0)
		kart.speed = 15.0
		_karts.append(kart)


# Match the authoritative game order for an item input with stationary rivals.
func _press(slot: int) -> bool:
	var kart = _karts[slot]
	var previous: String = kart.item_name
	var charges: int = kart.item_charges
	kart.step(TICK, 0.5, 0.0, false, true, false)
	Kart.resolve_items(_karts)
	if kart.item_requested:
		Rules.release(_field, _karts, slot, _apply_hit)
	var used: bool = previous != kart.item_name or charges != kart.item_charges
	if used:
		_used[previous] = true
	return used


func _apply_hit(_owner: int, target: int, duration: float, speed_scale: float) -> void:
	_karts[target].receive_item_hit(duration, speed_scale)


func _field_hit(_id: int, _kind: int, owner: int, target: int, _point: Vector3) -> void:
	_apply_hit(owner, target, 0.95, 0.49)


func _expect_charge(kart: Kart, item: String) -> void:
	var remaining := Catalog.get_charges(item) - 1
	_expect(kart.item_charges == remaining and kart.item_name == (item if remaining > 0 else ""),
		"Using one charge updates the active slot for " + item)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
