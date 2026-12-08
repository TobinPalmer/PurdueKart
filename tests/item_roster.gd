extends SceneTree

const Catalog = preload("res://racing/item_catalog.gd")
const Field = preload("res://racing/item_field.gd")
const Kart = preload("res://racing/kart.gd")
const Rules = preload("res://racing/item_rules.gd")
const Held := preload("res://racing/held_item.gd")
const ItemModel := preload("res://racing/item_model.gd")
const StarSparkles := preload("res://racing/star_sparkles.gd")
const Kind = Field.Kind
const TICK := 1.0 / 60.0
const RaceWeights := preload("res://racing/race_item_weights.gd")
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
	_field_availability()
	_projectiles()
	_forward_toss_clears_thrower()
	_hit_reactions()
	_rearward_aim()
	_status_items()
	_timed_items()
	_charge_and_reserve()
	_pit_kit()
	_soot_uses()
	_soot_fades_on_boost_or_trick()
	_counterplay()
	_steal_and_hop()
	_item_art()
	_track_hound()
	_chalk_cloud()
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


func _item_art() -> void:
	var held := Held.new()
	root.add_child(held)
	var icon_cells := {}
	for item: String in Catalog.ITEMS:
		var role := Catalog.get_role(item)
		var icon := Held.icon_for(role, item)
		_expect(icon != null and not icon_cells.has(icon.region) and icon.atlas.get_size().x >= icon.region.end.x
			and icon.atlas.get_size().y >= icon.region.end.y, item + " has its own HUD atlas cell")
		if icon != null:
			icon_cells[icon.region] = true
		held.show_item(item, Catalog.get_charges(item))
		_expect(held.visible and not held.find_children("*", "MeshInstance3D", true, false).is_empty(),
			item + " has a 3D hand prop")
	# A gold prop's glints are small and pale gold and ride along with it, so none is left on the road as a flare.
	# GLINT_SIZE 0.25 draws about 17 px at 720p; past about 0.35 a glint would pass the 24 px cap.
	for item: String in ["Turbo Relay", "Medallion"]:
		held.show_item(item, Catalog.get_charges(item))
		var glints := held.find_children("Glints", "CPUParticles3D", true, false)
		var glint := glints[0] as CPUParticles3D if not glints.is_empty() else null
		_expect(glint != null and glint.local_coords and (glint.mesh as QuadMesh).size.x < 0.3
			and glint.color.is_equal_approx(ItemModel.GLINT_TINT.srgb_to_linear()),
			item + "'s glints are small, pale gold and ride along with the prop")
	held.show_item("Bank Trio", 2)
	_expect(held._model.get_child_count() == 2, "The number of shells in a hand prop follows remaining charges")
	held.show_item("")
	_expect(not held.visible and held.get_child_count() == 0, "Using the last item removes the hand prop")
	held.free()


## A Track Hound's head lunges about PLANT_LUNGE forward within BITE_LUNGE of each bite and snaps its jaw shut as it
## gets there. Everything follows the kart's plant_time, so a LAN guest's head bites with the host's.
func _track_hound() -> void:
	var body := Node3D.new()
	root.add_child(body)
	var held := Held.new()
	body.add_child(held)
	held.show_item("", 1, body)
	held.plant(Held.PLANT_TIME - Held.BITE_EVERY)
	var model := held._plant.get_child(0) as Node3D
	var head := model.get_node_or_null(^"Hound") as MeshInstance3D
	var jaw := model.get_node_or_null(^"Hound/HoundJaw") as Node3D
	_expect(head != null and jaw != null, "A Track Hound's head has a hinged jaw")
	if head == null or jaw == null:
		body.free()
		return
	var rest := _hound_head(held, head, 0.5)
	var early := _hound_head(held, head, 0.06)
	_hound_head(held, head, Held.BITE_LUNGE - 0.06)
	var open := jaw.rotation.x
	var peak := _hound_head(held, head, Held.BITE_LUNGE)
	var shut := jaw.rotation.x
	var lunge := (peak - rest).z
	_expect(lunge >= Held.PLANT_LUNGE - 0.04 and lunge <= Held.PLANT_LUNGE + 0.1 and (early - rest).z < lunge * 0.8,
		"A Track Hound's head lunges about PLANT_LUNGE forward over BITE_LUNGE (%.2f m)" % lunge)
	_expect(jaw.has_meta(&"driven") and open > ItemModel.JAW_OPEN * 0.5 and shut < ItemModel.JAW_OPEN * 0.1,
		"A Track Hound's jaw hangs open into the lunge and is shut at full reach")
	body.free()


## Poses a Track Hound phase seconds into its second bite and returns the head's centre in the kart's space.
func _hound_head(held: Held, head: MeshInstance3D, phase: float) -> Vector3:
	var age := Held.BITE_EVERY * 2.0 + phase
	held._plant_target = age
	held._plant_age = age
	held._animate_plant(0.0)
	return held.get_parent().to_local(head.global_transform * head.mesh.get_aabb().get_center())


## A Chalk Cloud puffs out of the hand and its cloud streaks CHALK_REACH ahead of the kart within CHALK_FLIGHT, with no
## rival needed, then fades and goes. It keeps up with the kart as it drives on, so the chase camera sees it go off
## ahead rather than blow back through the view.
func _chalk_cloud() -> void:
	var kart := Node3D.new()
	root.add_child(kart)
	kart.rotation.y = 0.6
	kart.scale = Vector3.ONE * 0.82
	var body := Node3D.new()
	kart.add_child(body)
	var held := Held.new()
	body.add_child(held)
	held.position = Vector3(0.5, 1.1, 0.2)
	held.show_item("", 1, body)
	held.launch_chalk(kart)
	var chalk: Node3D = held._chalk
	_expect(is_instance_valid(chalk) and chalk.top_level and held.is_processing()
		and chalk.find_children("*", "CPUParticles3D", true, false).size() == 3,
		"A Chalk Cloud puffs chalk dust out of the hand and sends a cloud off")
	if not is_instance_valid(chalk):
		kart.free()
		return
	var hand := _kart_spot(kart, held.global_position)
	_expect(_kart_spot(kart, held._chalk_cloud.global_position).distance_to(hand) < 0.01,
		"The chalk cloud sets off from the hand")
	var forward := Vector3(sin(0.6), 0.0, cos(0.6))
	var steps := 30
	var early := Vector3.ZERO
	for step in steps:
		kart.position += forward * 25.0 * Held.CHALK_FLIGHT / steps
		held._process(Held.CHALK_FLIGHT / steps)
		if step == roundi(steps * 0.8) - 1:
			early = _kart_spot(kart, held._chalk_cloud.global_position)
	var arrived := _kart_spot(kart, held._chalk_cloud.global_position)
	_expect(early.z > Held.CHALK_REACH * 0.85 and absf(arrived.z - Held.CHALK_REACH) < 0.1 and absf(arrived.x) < 0.1
		and arrived.y > hand.y + Held.CHALK_RISE - 0.1,
		"The chalk cloud streaks CHALK_REACH ahead and up within CHALK_FLIGHT as the kart drives on (%.1f m by 0.4 s)"
			% early.z)
	held._process(Held.CHALK_FADE + 0.01)
	_expect(held._chalk == null and chalk.is_queued_for_deletion() and not held._busy(), "The chalk cloud fades and goes")
	kart.free()


## A point in the space of a kart's place on the road, without its scale.
func _kart_spot(kart: Node3D, point: Vector3) -> Vector3:
	return Transform3D(Basis(Vector3.UP, kart.rotation.y), kart.global_position).affine_inverse() * point


func _ranked_pickups() -> void:
	var rocket := RaceWeights.ITEMS.find("Pace Car")
	var coin := RaceWeights.ITEMS.find("Medallion")
	var bomb := RaceWeights.ITEMS.find("Time Charge")
	var cloud := RaceWeights.ITEMS.find("Chalk Cloud")
	var gated_items := ["Chalk Cloud", "Lead Signal", "Pace Car", "Grid Surge", "Turbo Relay", "Pit Kit"]
	var checked_gates := {}
	for group in RaceWeights.WEIGHTS.size():
		var rank: int = RaceWeights.RANK_STARTS.back()[group]
		for bucket in RaceWeights.WEIGHTS[group].size():
			var gap := (float(RaceWeights.GAP_THRESHOLDS[bucket]) + 0.01) / Catalog.GAP_UNITS_PER_METRE
			var before := Catalog.race_weights(rank, 12, gap, 29.99)
			var after := Catalog.race_weights(rank, 12, gap, 30.0)
			var source := PackedFloat64Array(RaceWeights.WEIGHTS[group][bucket])
			_expect(after == source, "Every item uses its full reference weight at 30 seconds")
			for index in after.size():
				var item: String = RaceWeights.ITEMS[index]
				if item in gated_items:
					_expect(before[index] == 0.0, "%s is blocked before 30 seconds" % item)
					if source[index] > 0.0:
						checked_gates[item] = true
				else:
					_expect(before[index] == after[index], "%s has no 30-second gate" % item)
	_expect(checked_gates.size() == gated_items.size(), "All six gated items have tested eligible rows")
	_expect(Catalog.race_weights(1, 12, 0.0, 100.0)[coin] > 0.69
		and Catalog.race_weights(1, 12, 500.0, 100.0)[rocket] == 0.0,
		"The leader uses the front-runner row regardless of the gap")
	_expect(Catalog.race_weights(1, 12, 0.0, 19.99)[bomb] == 0.0
		and Catalog.race_weights(1, 12, 0.0, 20.0)[bomb] > 0.0,
		"Bob-omb unlocks at twenty seconds")
	_expect(Catalog.race_weights(12, 12, 700.0, 29.99)[rocket] == 0.0
		and Catalog.race_weights(12, 12, 700.0, 30.0)[rocket] > 0.0,
		"Bullet Bill requires thirty seconds and a qualifying rank and gap")
	_expect(Catalog.race_weights(12, 12, 50.0, 100.0)[rocket] == 0.0
		and Catalog.race_weights(12, 12, 700.0, 100.0, "Pace Car")[rocket] == 0.0,
		"Nearby and duplicate Bullet Bills are excluded")
	_expect(Catalog.race_weights(8, 12, 320.0, 100.0, "", {"Chalk Cloud": 105.0})[cloud] == 0.0
		and Catalog.race_weights(8, 12, 320.0, 106.0)[cloud] > 0.0,
		"The race-wide item cooldown reroutes that weight until it expires")
	_expect(Catalog._race_group(0, 12) == 0 and Catalog._race_group(99, 12) == 4
		and Catalog._race_group(2, 2) == 2, "The reference rank groups support smaller fields")
	_expect(Catalog.race_weights(12, 12, 189.49, 100.0)[rocket] == 0.0
		and Catalog.race_weights(12, 12, 189.51, 100.0)[rocket] > 0.0,
		"At the same rank, the gap to first crosses the calculator's Bullet Bill threshold")
	var rocket_on_first := false
	for seed in range(1, 65):
		var first := Catalog.roll(12, 12, 11, 0, false, seed, 700.0, 30.0)
		rocket_on_first = rocket_on_first or first == "Pace Car"
	_expect(rocket_on_first, "A qualifying first pickup can give Bullet Bill at 30 seconds")
	var different_seed := false
	for draw in 32:
		var item := Catalog.roll(1, 12, 0, draw, false, 84)
		_expect(item == Catalog.roll(1, 12, 0, draw, false, 84), "Race draws replay from the same seed")
		different_seed = different_seed or item != Catalog.roll(1, 12, 0, draw, false, 42)
	_expect(different_seed, "Different race seeds change the pickup rolls")
	var battle_deck := []
	for draw in Catalog.BATTLE_POOL.size():
		var item := Catalog.roll(1, 12, 0, draw, true, 532422)
		_expect(item == Catalog.roll(12, 12, 0, draw, true, 532422), "Battle loot ignores rank")
		battle_deck.append(item)
	battle_deck.sort()
	var battle_pool := Catalog.BATTLE_POOL.duplicate()
	battle_pool.sort()
	_expect(battle_deck == battle_pool, "Battle deck preserves its original weights")


func _field_availability() -> void:
	_reset()
	_karts[0].store_item("Grid Surge")
	_karts[0].store_item("Pace Car")
	_karts[1].store_item("Pace Car")
	_karts[1].store_item("Grid Surge")
	_karts[2].store_item("Grid Surge")
	_karts[2].store_item("Pit Kit")
	_karts[2].item_autopilot = 1.0
	var excluded := Catalog.race_field_exclusions(_karts)
	_expect(excluded == ["Chalk Cloud", "Pace Car", "Grid Surge"],
		"Live limits account for front and reserve items, Crazy Eight, and active Bullet Bills")
	var weights := Catalog.race_weights(12, 12, 700.0, 100.0, "", {}, excluded)
	_expect(weights[RaceWeights.ITEMS.find("Pace Car")] == 0.0
		and weights[RaceWeights.ITEMS.find("Grid Surge")] == 0.0,
		"Unavailable Bullet Bill and Lightning are removed before drawing")
	var blooper := RaceWeights.ITEMS.find("Chalk Cloud")
	_expect(Catalog.race_weights(8, 12, 320.0, 100.0)[blooper] > 0.0
		and Catalog.race_weights(8, 12, 320.0, 100.0, "", {}, excluded)[blooper] == 0.0,
		"A reserved Crazy Eight blocks an otherwise eligible Blooper")
	_karts[2].item_autopilot = 0.0
	_karts[2].consume_item()
	_karts[2].item_charges = 1
	_expect(Catalog.race_field_exclusions(_karts).is_empty(),
		"Availability updates when the active effect and held charges are gone")


func _projectiles() -> void:
	for item in PROJECTILE_ITEMS:
		_reset()
		var kart = _karts[0]
		_expect(kart.store_item(item) and _press(0), "Launch " + item)
		var kind: int = PROJECTILE_ITEMS[item]
		if kind == Kind.LEADER_SEEKER:
			_field.advance(TICK, _karts)
			_expect(_field.warning_kind(2) == Kind.LEADER_SEEKER
				and _field.warning_kind(0) == -1, "Lead Signal warns the highest-progress rival")
		var rows: PackedVector4Array = _field.presentation_snapshot()
		_expect(rows.size() == 2 and int(rows[1].x) == kind, "Field kind for " + item)
		_expect_charge(kart, item)


func _hit_reactions() -> void:
	for item in PROJECTILE_ITEMS:
		_reset()
		var target := _karts[1]
		var spins: bool = item in ["Marker", "Marker Trio", "Bank Shot", "Bank Trio",
			"Route Finder", "Finder Trio", "Lead Signal"]
		_field_hit(0, PROJECTILE_ITEMS[item], 0, 1, target.position)
		_expect(target.item_stagger > 0.0 and (target.spinout_duration > 0.0) == spins,
			"Expected hit reaction for " + item)
		var before := target.progress
		var entry_heading := target.heading
		for frame in 9:
			target.step(TICK, 1.0, 1.0, false, false, false)
		_expect(target.speed > 0.0 and target.progress > before
			and (absf(angle_difference(entry_heading, target.heading)) < 0.001 if spins
				else absf(angle_difference(entry_heading, target.heading)) > 0.05),
			"Expected forward momentum and steering response during hit from " + item)
		if spins:
			for frame in 42:
				target.step(TICK, 1.0, 0.6, false, false, false)
			_expect(target.item_stagger > 0.0 and absf(angle_difference(entry_heading, target.heading)) > 0.02,
				"Steering eases back in before recovery is complete for " + item)


func _rearward_aim() -> void:
	for item in ["Bank Shot", "Route Finder", "Rally Volley", "Return Disc", "Marker"]:
		_reset()
		var shooter := _karts[1]
		_expect(shooter.store_item(item) and Rules.release(_field, _karts, 1, _apply_hit, true),
			"Release with rearward aim: " + item)
		var rows := _field.presentation_snapshot()
		if rows.size() == 2:
			_expect(rows[0].z < shooter.position.z and (item == "Marker" or cos(rows[1].y) < -0.99),
				"Rearward action sends the item behind its driver")
		else:
			_expect(false, "Rearward release produces a visible item")
		_expect_charge(shooter, item)
		if item == "Bank Shot":
			for frame in 15:
				_field.advance(TICK, _karts)
			_expect(_karts[0].spinout_duration > 0.0 and _karts[2].spinout_duration == 0.0,
				"A rearward shell hits the trailing rival and spares the leader")


func _status_items() -> void:
	for item in ["Turbo", "Turbo Trio", "Turbo Relay", "Grip", "Slipstream", "Pace Car",
			"Chalk Cloud", "Grid Surge", "Safety Flag", "Track Hound", "Medallion"]:
		_reset()
		var kart = _karts[0]
		var rival = _karts[1]
		var leader = _karts[2]
		if item == "Chalk Cloud":
			kart._bot = true
			kart.total_time = Rules.SOOT_EARLIEST_USE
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
				_expect(kart.star_time > 0.0 and kart.item_guard == kart.star_time and kart.boost_time == kart.star_time,
					"Safety Flag grants immunity and speed for the full Star timer")
			"Track Hound":
				_expect(rival.item_stagger > 0.0 and leader.item_stagger == 0.0 and kart.boost_time > 0.0,
					"Track Hound hits the nearby rival ahead and boosts its owner")
			"Medallion":
				_expect(kart.coins == 1, "Medallion grants one coin")
		_expect_charge(kart, item)


func _timed_items() -> void:
	for item in ["Turbo Relay", "Rally Volley", "Return Disc"]:
		_reset()
		var kart := _karts[0]
		_expect(kart.store_item(item) and kart.store_item("Grip") and kart.item_use_time == 0.0,
			"Holding %s leaves its timer dormant" % item)
		_expect(_press(0), "Initial use of %s succeeds" % item)
		var duration: float = Catalog.USE_WINDOWS[Catalog.get_role(item)]
		_expect(kart.item_use_time == duration, "Initial use of %s starts the full timer" % item)
		kart.item_cooldown = 0.0
		_expect(_press(0) and kart.item_use_time < duration and kart.item_name == item,
			"Repeating %s leaves the original expiry in place" % item)
		if item == "Turbo Relay":
			kart.item_use_time = 0.3
			for use in 6:
				kart.item_cooldown = 0.0
				_expect(_press(0) and kart.item_name == item, "Golden Mushroom allows more than five boosts")
		kart.item_use_time = TICK * 0.5
		kart.step(TICK, 0.0, 0.0, false, false, false)
		_expect(kart.item_name == "Grip" and kart.item_use_time == 0.0,
			"Expiry of %s promotes the reserve" % item)

	_reset()
	var kart := _karts[0]
	var guest := _karts[1]
	var part := guest._wheel_rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var original := part.material_override
	var original_overlay := part.material_overlay
	_expect(kart.store_item("Safety Flag") and _press(0), "Activate a Star to test remote visuals")
	guest.apply_item_timers_snapshot(kart.item_timers_snapshot())
	guest.animate_remote(TICK)
	var sparkles := guest._shell.get_node_or_null(^"StarSparkles") as CPUParticles3D
	_expect(part.material_overlay == Kart._star_material and part.material_override == original
		and guest._star_original_materials.size() > guest._tires.size() and sparkles != null and sparkles.emitting,
		"Star sheens the wheels and the rest of the model over their own livery from the authoritative timer")
	var box := StarSparkles._bounds(guest._shell, guest._star_original_materials.keys())
	var from_rear := sparkles != null and sparkles.emission_shape == CPUParticles3D.EMISSION_SHAPE_POINTS \
		and not sparkles.emission_points.is_empty() and sparkles.direction.z < 0.0
	for point in (sparkles.emission_points if sparkles != null else PackedVector3Array()):
		from_rear = from_rear and point.z < box.get_center().z - box.size.z * 0.4
	_expect(from_rear and (sparkles.mesh as QuadMesh).size.x > 0.44 and sparkles.amount / sparkles.lifetime >= 20.0,
		"Star sparkles, 0.45 m across and at least twenty a second, stream back off the kart's rear corners")
	guest.apply_item_timers_snapshot(Vector4.ZERO)
	guest.animate_remote(TICK)
	_expect(part.material_overlay == original_overlay and part.material_override == original
		and guest._star_original_materials.is_empty() and sparkles != null and not sparkles.emitting,
		"Star expiry clears the sheen and leaves the model's own materials")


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
	_expect(kart.coins == 1 and kart.item_guard > 0.0 and kart.boost_time > 0.0
		and _karts[1].item_obscured > 0.0, "Crazy Eight applies its boosts, coins, protection, and Blooper")


func _soot_uses() -> void:
	_reset()
	var cpu := _karts[1]
	var other_cpu := _karts[0]
	var target := _karts[2]
	cpu._bot = true
	other_cpu._bot = true
	_expect(not Rules.release(_field, _karts, 1, _apply_hit), "An empty CPU slot cannot release soot")
	_expect(cpu.store_item("Turbo Trio") and cpu.store_item("Chalk Cloud")
		and Rules.release(_field, _karts, 1, _apply_hit) and target.item_obscured == 0.0,
		"Soot in the reserve slot does not obscure rivals")
	cpu.consume_item()
	_expect(not Rules.release(_field, _karts, 1, _apply_hit) and cpu.item_name == "Chalk Cloud"
		and target.item_obscured == 0.0, "A CPU cannot release soot in the opening seconds")
	cpu.total_time = Rules.SOOT_EARLIEST_USE
	other_cpu.total_time = Rules.SOOT_EARLIEST_USE
	_expect(target.item_obscured == 0.0 and Rules.release(_field, _karts, 1, _apply_hit)
		and target.item_obscured == Kart.SOOT_DURATION and cpu.item_name.is_empty(),
		"Releasing an active CPU Soot Cloud consumes it and obscures a rival")
	target.step(0.1, 0.0, 0.0, false, false, false)
	var remaining := target.item_obscured
	_expect(other_cpu.store_item("Chalk Cloud") and Rules.release(_field, _karts, 0, _apply_hit)
		and target.item_obscured == remaining, "Overlapping soot cannot extend the effect")
	# Soot runs on wall time: 0.5 s is left here, where race time would already have cleared it.
	for tick in roundi((Kart.SOOT_DURATION - 0.6) / TICK):
		target.step(TICK * 1.30, 0.0, 0.0, false, false, false, false, TICK)
	_expect(target.item_obscured > 0.0, "Uncleared soot lasts almost its full duration in a faster engine class")
	for tick in 36:
		target.step(TICK, 0.0, 0.0, false, false, false)
	_expect(cpu.store_item("Chalk Cloud") and Rules.release(_field, _karts, 1, _apply_hit)
		and target.item_obscured == 0.0, "The view stays clear immediately after the cloud clears")
	for tick in 480:
		target.step(TICK, 0.0, 0.0, false, false, false)
	_expect(cpu.store_item("Chalk Cloud") and Rules.release(_field, _karts, 1, _apply_hit)
		and target.item_obscured == Kart.SOOT_DURATION, "A new held cloud works after the clear interval")
	_reset()
	var human := _karts[0]
	human.total_time = Rules.SOOT_EARLIEST_USE
	human.ranked_items = true
	human.pickup_place = 8
	human.pickup_field_size = Kart.RACE_GRID_SIZE
	var drew_blooper := false
	human.pickup_gap = 320.0
	human.pickup_elapsed = 45.0
	for draw in 64:
		_expect(human.give_item(), "Fill the human driver's slot from the chase group")
		drew_blooper = drew_blooper or human.item_name == "Chalk Cloud"
		human.consume_item()
	_expect(drew_blooper, "A human can draw Blooper")
	_expect(_karts[1].store_item("Chalk Cloud") and Rules.release(_field, _karts, 1, _apply_hit)
		and human.item_obscured == 0.0 and _karts[2].item_obscured > 0.0, "Blooper obscures only the rival ahead")


func _soot_fades_on_boost_or_trick() -> void:
	_reset()
	var target := _karts[0]
	target.receive_soot()
	_expect(target.store_item("Turbo Trio") and _press(0)
		and target.boost_time > 0.0 and target.item_obscured > Kart.SOOT_DURATION - 0.1,
		"An item boost does not wipe soot at once")
	var calm := _karts[1]
	calm.receive_soot()
	for tick in 30:
		target.step(TICK, 0.0, 0.0, false, false, false)
		calm.step(TICK, 0.0, 0.0, false, false, false)
	_expect(target.boost_time > 0.0 and target.item_obscured > 0.0
		and target.item_obscured < calm.item_obscured - 1.0, "Boosting wipes soot faster than plain driving")
	var airborne := _karts[2]
	airborne.receive_soot()
	airborne._air_height = 1.0
	airborne.step(TICK, 0.0, 0.0, false, false, false, true)
	_expect(airborne._tricked and airborne.boost_time == 0.0
		and absf(airborne.item_obscured - (Kart.SOOT_DURATION - Kart.SOOT_TRICK_WIPE - TICK)) < 0.01,
		"An aerial trick shakes off part of the soot before the landing boost")


func _forward_toss_clears_thrower() -> void:
	_reset()
	var thrower := _karts[0]
	thrower.speed = 30.0
	var forward := Vector3(sin(thrower.heading), 0.0, cos(thrower.heading))
	var start := thrower.global_position
	_expect(thrower.store_item("Marker") and Rules.release(_field, _karts, 0, _apply_hit, false, true),
		"A banana can be tossed forward")
	var landing: Vector3 = _field._effects.back().landing_point
	_expect((landing - start).dot(forward) >= thrower.speed * Field.TRAP_LOB_TIME + 10.0,
		"A forward toss lands well ahead of where the thrower will be at touchdown")
	var slots := [thrower]
	for tick in roundi((Field.TRAP_LOB_TIME + 0.15) / TICK):
		var previous := Field.capture_positions(slots)
		thrower.global_position += forward * thrower.speed * TICK
		_field.advance(TICK, slots, previous)
	_expect(thrower.item_stagger == 0.0 and _field.presentation_snapshot().size() == 2,
		"A thrower at full speed does not run over its own forward toss as it lands")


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
	_expect(_press(0), "Use slowdown against protected and exposed rivals")
	kart._bot = true
	kart.total_time = Rules.SOOT_EARLIEST_USE
	_expect(_press(0), "Use soot against protected and exposed rivals")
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
	_expect(_press(0) and kart.item_name == "Turbo" and kart.item_guard > 0.0,
		"Boo brings a Mushroom and grants protection when nobody has an item")
	_reset()
	kart = _karts[0]
	rival = _karts[1]
	leader = _karts[2]
	_expect(kart.store_item("Decoy Pennant") and kart.store_item("Grip"), "Load a steal and a reserve")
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
	var released := false
	if kart.item_requested:
		released = Rules.release(_field, _karts, slot, _apply_hit)
	var used: bool = released or previous != kart.item_name or charges != kart.item_charges
	if used:
		_used[previous] = true
	return used


func _apply_hit(_owner: int, target: int, duration: float, speed_scale: float, _kind := -1) -> void:
	_karts[target].receive_item_hit(duration, speed_scale)


func _field_hit(_id: int, kind: int, _owner: int, target: int, _point: Vector3) -> void:
	_karts[target].receive_item_hit(0.95, 0.49, Rules.causes_spinout(kind))


func _expect_charge(kart: Kart, item: String) -> void:
	var remaining := Catalog.get_charges(item) - int(item != "Turbo Relay")
	_expect(kart.item_charges == remaining and kart.item_name == (item if remaining > 0 else ""),
		"Using one charge updates the active slot for " + item)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)
