extends SceneTree
## Run with godot --headless --path . --script racing/test_kart.gd.

const Kart = preload("res://racing/kart.gd")
const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const Pickups = preload("res://racing/pickups.gd")
const STEP := 1.0 / 60.0
const RACE_FRAMES := 180 * 60


func _initialize() -> void:
	call_deferred("_run")


func _check_pickup_rows(route: PackedVector3Array, course: int) -> bool:
	var passed := true
	var markers := Pickups.new()
	markers.build(route)
	if markers.get_child_count() != Kart.PICKUP_FRACTIONS.size():
		markers.free()
		return _check(false, "Each pickup station should have one row of item boxes")
	var driver := Kart.new()
	root.add_child(driver)
	for station in Kart.PICKUP_FRACTIONS.size():
		var row := markers.get_child(station) as Node3D
		passed = _check(row.get_child_count() >= 4 and row.get_child_count() <= 6,
			"Course %d station %d should float four to six item boxes" % [course, station]) and passed
		var forward := row.transform.basis.z
		for box in row.get_child_count():
			driver.setup(route, 0, Color.ORANGE, false)
			var distance: float = driver.get_route_length() * Kart.PICKUP_FRACTIONS[station]
			var at := row.transform * (row.get_child(box) as Node3D).position
			var approach := at - forward * 1.2 + Vector3.UP * 0.04
			driver.progress = driver._track_projection(approach, distance).w
			driver._place_on_route(driver.progress, 0.0)
			driver.position = approach
			driver.speed = 8.0
			for frame in 24:
				driver.step(STEP, 1.0, 0.0, false, false, false)
				if not driver.item_name.is_empty():
					break
			var offset := driver.position.distance_to(at)
			passed = _check(not driver.item_name.is_empty() and offset < 0.5,
				"Course %d station %d box %d should award an item under the box (offset %.2f m)" %
				[course, station, box, offset]) and passed
			driver.item_name = ""
	driver.free()
	markers.free()
	return passed


func _stage_kart(kart: Kart, distance: float, offset: float, speed: float) -> void:
	kart.progress = distance
	kart._recovery_progress = distance
	kart._place_on_route(distance, offset)
	kart.speed = speed


func _check_item_spinout() -> bool:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150),
		Vector3(130, 0, 150), Vector3(130, 0, 0)])
	var host := Kart.new()
	var guest := Kart.new()
	for kart in [host, guest]:
		root.add_child(kart)
		kart.setup(route, 0, Color.ORANGE, false)
		_stage_kart(kart, 25.0, 0.0, 24.0)
	host.drift_charge = 0.4
	host.boost_time = 0.5
	host.store_item("Turbo")
	var passed := _check(host.receive_item_hit(0.95, 0.49, true)
		and not host._stopped_by_hit() and host.speed > 10.0
		and host.drift_charge == 0.0 and host.boost_time == 0.0,
		"A shell cancels boost and drift charge while preserving forward momentum")
	var start_heading := host.heading
	for frame in 14:
		host.step(STEP, 1.0, 1.0, true, true, false, true)
	passed = _check(host.progress > 27.0 and host.speed > 9.0
		and is_equal_approx(host.heading, start_heading) and host.item_name == "Turbo",
		"A spinning kart coasts down the route while active driving and item inputs are locked") and passed
	passed = _check(absf(host._shell.basis.z.x) > 0.5 and host._shell.position.y > 0.25
		and absf(host._shell.basis.y.x) > 0.05 and absf(host._shell.basis.y.z) > 0.05
		and host._wheel_rig.transform.is_equal_approx(host._shell.transform),
		"The spin lifts, yaws, pitches and rolls the entire kart together") and passed

	# LAN applies the host's stagger, spin duration, pose inputs, and transform.
	guest.position = host.position
	guest.progress = host.progress
	guest.speed = host.speed
	guest.heading = host.heading
	guest.rotation.y = guest.heading
	guest.item_stagger = host.item_stagger
	guest.apply_contact_snapshot(host.get_contact_snapshot())
	guest.apply_spinout_snapshot(guest.item_stagger, host.spinout_duration)
	guest.animate_remote(0.0)
	passed = _check(is_equal_approx(host._spinout_phase(), guest._spinout_phase())
		and host._shell.basis.is_equal_approx(guest._shell.basis)
		and absf(host._shell.position.y - guest._shell.position.y) < 0.06,
		"The host spinout snapshot recreates the guest's matching animated pose") and passed

	for frame in 23:
		host.step(STEP, 1.0, 0.0, false, false, false)
	var coast_speed := host.speed
	for frame in 14:
		host.step(STEP, 1.0, 0.3, false, false, false)
	passed = _check(host.item_stagger > 0.0 and host.speed > coast_speed
		and absf(angle_difference(start_heading, host.heading)) > 0.02,
		"Steering and acceleration return before the spinout finishes") and passed
	for frame in 7:
		host.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(host.item_stagger == 0.0 and host.spinout_duration == 0.0
		and host._shell.basis.z.z > 0.998 and absf(host._shell.position.y) < 0.08,
		"The recovered kart settles facing its direction of travel") and passed

	host.receive_item_hit(0.95, 0.49, true)
	var crash_progress := host.progress
	passed = _check(host.receive_obstacle_hit(0.6) and host._stopped_by_hit()
		and host.speed == 0.0 and host.spinout_duration == 0.0,
		"A hard obstacle can stop a kart that is already spinning") and passed
	host.step(STEP, 1.0, 1.0, true, false, false)
	passed = _check(is_equal_approx(host.progress, crash_progress),
		"A hard stop holds the kart in place while the driver recovers") and passed
	host.free()
	guest.free()
	return passed


func _check_drafting() -> bool:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150),
		Vector3(130, 0, 150), Vector3(130, 0, 0)])
	var player := Kart.new()
	var rival := Kart.new()
	root.add_child(player)
	root.add_child(rival)
	player.setup(route, 0, Color.ORANGE, false)
	rival.setup(route, 1, Color.BLUE, false)
	_stage_kart(player, 50.0, 0.0, 20.0)
	_stage_kart(rival, 58.0, 0.3, 20.0)
	var pack := [player, rival]
	Kart.resolve_drafting(pack, 0.6)
	var passed := _check(player.draft_target == 1 and rival.draft_target == -1 and player.boost_time == 0.0
		and is_equal_approx(player.draft_charge, 0.6),
		"Following a moving kart visibly charges the wake from behind")
	_stage_kart(player, 50.0, 3.0, 20.0)
	Kart.resolve_drafting(pack, 0.04)
	passed = _check(player.draft_target == -1 and is_equal_approx(player.draft_charge, 0.5),
		"Briefly slipping sideways breaks contact and drains only part of the charge") and passed
	_stage_kart(player, 50.0, 0.0, 20.0)
	Kart.resolve_drafting(pack, 0.3)
	passed = _check(player.boost_time == Kart.DRAFT_BOOST_TIME and player.speed > 20.0
		and rival.speed == 20.0 and player.item_name.is_empty(),
		"Regaining a wake grants a passing boost without slowing the leader") and passed
	Kart.resolve_drafting(pack, 1.0)
	passed = _check(player.draft_target == -1 and player.speed == 20.0 + Kart.DRAFT_SPEED_KICK,
		"Drafting cannot recharge during a boost") and passed

	player.boost_time = 0.0
	_stage_kart(rival, 65.0, 0.0, 20.0)
	_stage_kart(player, 50.0, 2.2, 20.0)
	Kart.resolve_drafting(pack, 0.6)
	passed = _check(player.draft_target == 1 and player.draft_charge > 0.0 and player.draft_charge < 0.5,
		"The distant wake is wider and charges more slowly") and passed
	rival.position.y += 4.0
	Kart.resolve_drafting(pack, 0.4)
	passed = _check(player.draft_target == -1 and player.draft_charge == 0.0,
		"An overpass cannot supply a wake and the old charge expires") and passed
	player.free()
	rival.free()
	return passed


func _check_player_steering_and_contacts() -> bool:
	var route := PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, 150),
		Vector3(130, 0, 150), Vector3(130, 0, 0)])
	var player := Kart.new()
	var rival := Kart.new()
	root.add_child(player)
	root.add_child(rival)
	player.setup(route, 0, Color.ORANGE, false)
	rival.setup(route, 1, Color.BLUE, false)

	_stage_kart(player, 20.0, 0.0, 18.0)
	var start_heading := player.heading
	player.step(STEP, 1.0, 1.0, false, false, false)
	var tap := absf(angle_difference(start_heading, player.heading))
	for frame in 8:
		player.step(STEP, 1.0, 1.0, false, false, false)
	var held := absf(player._steer_response)
	var passed := _check(tap > 0.002 and tap < 0.009 and held > 0.95,
		"Keyboard taps should trim the line and a held key should quickly reach full lock")
	var release_heading := player.heading
	for frame in 8:
		player.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(is_zero_approx(player._steer_response)
		and absf(angle_difference(release_heading, player.heading)) < 0.07,
		"Releasing the steering should return to neutral without a long yaw tail") and passed
	_stage_kart(player, 30.0, 0.0, 15.0)
	player.step(STEP, 1.0, 0.25, false, false, false)
	passed = _check(player._steer_response > 0.11 and player._steer_response < 0.16,
		"Small stick inputs should stay proportional with extra precision near center") and passed
	player.step(STEP, 1.0, -1.0, true, false, false)
	passed = _check(player._steer_response < 0.0 and player.drifting and player._drift_sign < 0.0,
		"Countersteer should respond quickly and drift entry should use the current input") and passed

	_stage_kart(player, 40.0, 0.0, 14.0)
	player._steer_response = 1.0
	player.step(STEP, 1.0, 1.0, false, false, false)
	var slow_yaw := absf(player.heading)
	_stage_kart(player, 40.0, 0.0, 30.0)
	player.boost_time = 1.0
	player.step(STEP, 1.0, 1.0, false, false, false)
	passed = _check(absf(player.heading) < slow_yaw * 0.85,
		"High-speed steering should land smaller adjustments than mid-speed steering") and passed

	_stage_kart(player, 50.0, 0.0, 18.0)
	_stage_kart(rival, 50.0, 1.9, 0.0)
	player.animate_remote(0.0)
	passed = _check(Kart._contact_displacement(player, rival).is_zero_approx(),
		"Parallel karts spaced beyond their wheel tracks should not overlap") and passed
	rival.heading += PI * 0.5
	passed = _check(not Kart._contact_displacement(player, rival).is_zero_approx(),
		"A rotated kart nose should enter an adjacent kart's contact footprint") and passed

	_stage_kart(rival, 52.0, 0.0, 0.0)
	var impacts: Array[float] = []
	var on_contact := func(_point: Vector3, strength: float) -> void: impacts.append(strength)
	player.item_hop = 0.325
	player.animate_remote(0.0)
	Kart.resolve_contacts([player, rival], on_contact)
	passed = _check(impacts.is_empty() and is_zero_approx(rival.speed),
		"A fully airborne kart should clear grounded body contact") and passed
	player.item_hop = 0.0
	player.animate_remote(0.0)
	player.drifting = true
	player.drift_charge = 0.4
	Kart.resolve_contacts([player, rival], on_contact)
	passed = _check(impacts.size() == 1 and player.speed > 16.0 and player.speed < 18.0 and rival.speed > 2.0
		and player.item_stagger == 0.0 and rival.item_stagger == 0.0
		and player.drifting and is_equal_approx(player.drift_charge, 0.4),
		"Rear contact transfers momentum without stopping either kart or erasing a drift") and passed
	var reaction := rival.get_contact_snapshot()
	player.apply_contact_snapshot(reaction)
	player.animate_remote(STEP)
	passed = _check(reaction.w > 0.0 and absf(player._shell.rotation.x) > 0.025
		and player._shell.position.z > 0.02,
		"Replicated contact should shove and pitch the chassis on the guest") and passed
	player.animate_remote(Kart.CONTACT_DURATION)
	passed = _check(is_zero_approx(player.get_contact_snapshot().w) and is_zero_approx(player._shell.position.z),
		"The visual reaction should settle after the spring animation") and passed

	_stage_kart(player, 60.0, -1.85, 17.0)
	_stage_kart(rival, 60.0, 0.0, 0.0)
	player.heading = PI * 0.5
	player._travel_heading = player.heading
	rival.apply_contact_snapshot(Vector4.ZERO)
	rival.animate_remote(Kart.CONTACT_DURATION)
	Kart.resolve_contacts([player, rival], on_contact)
	rival.animate_remote(STEP)
	passed = _check(impacts.size() == 2 and rival._contact_velocity.x > 2.0 and rival._shell.rotation.z < -0.02,
		"T-boning a kart should move it sideways and roll its chassis about the contact axis") and passed
	_stage_kart(rival, 75.0, rival._corridor_radius() - 0.01, 17.0)
	rival._apply_contact_impulse(Vector3.RIGHT, 3.3, 0.64)
	rival.step(STEP, 1.0, -1.0, false, false, false)
	passed = _check(rival.wall_impact == 0.0 and rival.item_stagger == 0.0
		and rival.heading < 0.0 and rival.speed > 17.0,
		"A side shove into the curb should preserve steering and acceleration") and passed
	player.scale = Vector3.ONE * Kart.RACE_BODY_SCALE
	rival.scale = player.scale
	_stage_kart(player, 82.0, -1.2, 0.0)
	_stage_kart(rival, 84.15, 0.0, 0.0)
	for frame in 105:
		player.step(STEP, 1.0, 0.0, false, false, false)
		rival.step(STEP, 0.0, 0.0, false, false, false)
		Kart.resolve_contacts([player, rival])
	passed = _check(player.progress > rival.progress + 4.0 and player.speed > 12.0
		and not player._stopped_by_hit() and not rival._stopped_by_hit(),
		"An offset bumper hit should let a launching kart glide past a stopped neighbor") and passed

	var shoved: Array[float] = []
	for models in [[4, 2], [2, 4]]:
		player.setup(route, 0, Color.ORANGE, false, 0, 0, models[0])
		rival.setup(route, 1, Color.BLUE, false, 0, 0, models[1])
		_stage_kart(player, 90.0, -1.55, 16.0)
		_stage_kart(rival, 90.0, 0.0, 16.0)
		player.heading = PI * 0.5
		player._travel_heading = player.heading
		Kart.resolve_contacts([player, rival])
		shoved.append(rival._contact_velocity.x)
	passed = _check(shoved[1] > 1.5 and shoved[0] > shoved[1] * 1.35 and is_equal_approx(rival.speed, 16.0),
		"Light drivers should move farther sideways than heavy drivers without losing their forward speed") and passed

	player.setup(route, 0, Color.ORANGE, false)
	rival.setup(route, 1, Color.BLUE, false)
	_stage_kart(player, 60.0, 0.0, 23.0)
	_stage_kart(rival, 63.0, 0.0, 13.0)
	rival.heading = PI
	rival._travel_heading = PI
	var slowest := INF
	for frame in 22:
		player.step(STEP, 1.0, 0.0, false, false, false)
		rival.step(STEP, 1.0, 0.0, false, false, false)
		Kart.resolve_contacts([player, rival])
		slowest = minf(slowest, rival.speed)
	passed = _check(slowest > 7.0 and player.progress > rival.progress + 2.0
		and not rival._stopped_by_hit(), "Head-on karts should deflect and pass without locking together (slowest %.1f m/s)" % slowest) and passed
	player.free()
	rival.free()
	return passed


func _check_committed_drifts() -> bool:
	var straight := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150),
		Vector3(110, 0, 150), Vector3(110, 0, 0)])
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(straight, 0, Color.ORANGE, false)
	_stage_kart(kart, 35.0, 0.0, 17.0)
	var entry_heading := kart._travel_heading
	kart.step(STEP, 1.0, 0.35, true, false, false)
	var passed := _check(kart.drifting and is_equal_approx(kart._travel_heading, entry_heading)
		and not is_equal_approx(kart.heading, entry_heading) and kart.speed < 17.0,
		"Drift entry should yaw the chassis while carrying the previous direction and speed")

	for direction: float in [-1.0, 1.0]:
		kart.setup(straight, 0, Color.ORANGE, false)
		_stage_kart(kart, 35.0, 0.0, 17.0)
		kart.step(STEP, 1.0, direction, true, false, false)
		var held_direction := true
		var wide_turn := 0.0
		var start_position := kart.position
		for frame in 45:
			var previous_heading := kart.heading
			var previous_travel := kart._travel_heading
			kart.step(STEP, 1.0, -direction, true, false, false)
			wide_turn = direction * angle_difference(previous_heading, kart.heading)
			held_direction = (held_direction and kart.drifting and kart._drift_sign == direction
				and wide_turn > 0.0
				and direction * angle_difference(previous_travel, kart._travel_heading) > 0.0)
		passed = _check(held_direction and direction * (kart.position.x - start_position.x) > 0.6
			and kart.drift_charge == 0.0,
			"Full countersteer must curve the travel path in both directions without charging on a straight") and passed
		for frame in 8:
			kart.step(STEP, 1.0, direction, true, false, false)
		var previous_heading := kart.heading
		kart.step(STEP, 1.0, direction, true, false, false)
		var tight_turn := direction * angle_difference(previous_heading, kart.heading)
		passed = _check(held_direction and kart.drifting and tight_turn > wide_turn + 0.01,
			"Countersteering should widen the drift arc and steering into it should tighten the same arc") and passed
		passed = _check(tight_turn / STEP < deg_to_rad(90.0),
			"Full inward drift steering should stay under 90 degrees per second") and passed
		kart.step(STEP, 1.0, -direction, false, false, false)
		passed = _check(kart.boost_time == 0.0, "Drifting on a straight must not award a boost") and passed
		kart.step(STEP, 1.0, -direction, true, false, false)
		passed = _check(kart.drifting and kart._drift_sign == -direction,
			"Starting a new drift should let the kart choose the opposite direction") and passed

	var curve := PackedVector3Array()
	for sample in 128:
		var angle := TAU * float(sample) / 128.0
		curve.append(Vector3(22.0 * (1.0 - cos(angle)), 0.0, 22.0 * sin(angle)))
	kart.setup(curve, 0, Color.ORANGE, false)
	_stage_kart(kart, 12.0, 0.0, 16.5)
	for frame in 68:
		var target := kart._route_heading(kart.progress + 1.4) + Kart.DRIFT_SLIP_ANGLE
		var steer := clampf(angle_difference(kart.heading, target) * 2.0, -0.45, 0.45)
		kart.step(STEP, 1.0, steer, true, false, false)
	var clean_charge := kart.drift_charge
	kart.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(clean_charge >= Kart.MIN_DRIFT_CHARGE and kart.boost_time > 0.0,
		"A clean slide through a genuine corner should still reward release (charge %.2f)" % clean_charge) and passed
	kart._apply_contact_impulse(Vector3.RIGHT, 2.0, 0.5)
	passed = _check(kart.boost_time > 0.0, "A kart bump on the release tick should preserve the drift reward") and passed

	# A long clean slide keeps charging into the pink tier and stops there.
	kart.setup(curve, 0, Color.ORANGE, false)
	_stage_kart(kart, 12.0, 0.0, 16.5)
	var peak_charge := 0.0
	var ultra_frames := 0
	for frame in 420:
		var target := kart._route_heading(kart.progress + 1.4) + Kart.DRIFT_SLIP_ANGLE
		var steer := clampf(angle_difference(kart.heading, target) * 2.0, -0.45, 0.45)
		kart.step(STEP, 1.0, steer, true, false, false)
		peak_charge = maxf(peak_charge, kart.drift_charge)
		if kart.drift_charge >= Kart.MAX_DRIFT_CHARGE:
			ultra_frames += 1
			if ultra_frames >= 20:
				break
	var ultra_tier := kart._drift_tier
	kart.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(ultra_frames >= 20 and peak_charge <= Kart.MAX_DRIFT_CHARGE and ultra_tier == 3,
		"A long clean drift should reach the pink tier and hold its charge at the cap (peak %.2f, tier %d)"
			% [peak_charge, ultra_tier]) and passed
	passed = _check(kart.boost_time >= 1.4 and Kart._mini_turbo_tier(kart.boost_time) == 3
		and kart._flames._tier_tint.a > 0.0,
		"Releasing a pink-tier drift should pay the long mini-turbo in its tier colour (boost %.2f)"
			% kart.boost_time) and passed
	# A Turbo used just after a drift ends burns plain orange. Only the drift's own payout wears the tier
	# colour, even when a LAN guest sees it a snapshot late.
	kart._release_window = Kart.MINI_TURBO_WINDOW
	kart._flame_boost = 0.0
	kart.boost_time = 1.55
	kart._animate_boost(STEP, true)
	var turbo_tint: Color = kart._flames._tier_tint
	kart._release_window = Kart.MINI_TURBO_WINDOW
	kart._flame_boost = 0.0
	kart.boost_time = Kart.MINI_TURBO_PAYOUTS[2] - 0.03
	kart._animate_boost(STEP, true)
	passed = _check(turbo_tint.a == 0.0 and kart._flames._tier_tint.a > 0.0
		and Kart._mini_turbo_tier(1.15) == 0 and Kart._mini_turbo_tier(1.9) == 0,
		"A Turbo lit just after a drift should burn plain, while a late-seen orange payout keeps its tint") and passed

	kart.setup(straight, 0, Color.ORANGE, false)
	_stage_kart(kart, 35.0, 0.0, 18.0)
	kart.drifting = true
	kart.drift_charge = Kart.MAX_DRIFT_CHARGE
	kart.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(kart.boost_time > Kart._drift_boost_duration(Kart.FULL_DRIFT_CHARGE),
		"Releasing the third drift tier earns a longer boost") and passed

	kart.setup(straight, 0, Color.ORANGE, false)
	_stage_kart(kart, 35.0, 0.0, 18.0)
	passed = _check(kart.assisted_steering(0.25) == Vector2(0.25, 0.0), "Rail assist leaves the clear racing line alone") and passed
	_stage_kart(kart, 35.0, kart._corridor_radius() * 0.6, 18.0)
	kart.heading += 0.33
	kart._travel_heading = kart.heading
	passed = _check(kart.assisted_steering(0.25).x < -0.6, "Rail assist nudges a projected wall hit back toward the road") and passed

	kart.setup(straight, 0, Color.ORANGE, false)
	_stage_kart(kart, 35.0, kart._corridor_radius() - 0.02, 17.0)
	kart.heading = PI / 3.0
	kart._travel_heading = kart.heading
	kart.drifting = true
	kart.drift_charge = Kart.FULL_DRIFT_CHARGE
	kart.step(STEP, 1.0, 0.0, false, false, false)
	passed = _check(kart.wall_impact > 0.0 and kart.boost_time == 0.0 and kart.drift_charge == 0.0,
		"Hitting the rail on the release tick should wipe a fully charged drift") and passed
	kart.free()
	return passed


# Mini-turbo sparks stay in a tight cone at the rear tyres: 6-10 per tyre per spray,
# denser at each tier, short lived, never more than 0.6 m from the tyre or one tyre
# width past its outer edge, and a new tier's 12-spark burst keeps to the same bounds.
func _check_drift_sparks() -> bool:
	var passed := true
	var rear := Vector3(0.79, -0.024, -0.81) * Kart.RACE_BODY_SCALE
	# The rear tyre's outer face sits 0.163 outboard of its contact patch and the tyre is
	# 0.327 wide, both in wheel-rig units.
	var tyre_limit := (0.79 + 0.163 + 0.327) * Kart.RACE_BODY_SCALE
	var previous_spray := 0
	for tier: int in [1, 2, 3]:
		var skids := Kart.SkidEffects.new()
		root.add_child(skids)
		var sprays := []
		var burst := 0
		var reach := 0.0
		var outboard := 0.0
		var longest := 0.0
		for frame in 90:
			if frame == 45:
				skids.pulse_tier()
			var serial: int = skids._serial
			var ground := Transform3D(Basis.from_scale(Vector3.ONE * Kart.RACE_BODY_SCALE), Vector3(0.0, 0.0, 20.0 * STEP * frame))
			skids.drive(STEP, ground, true, tier, Kart._tier_tint(tier), Vector3.ZERO, false)
			var emitted: int = skids._serial - serial
			if frame == 45:
				burst = emitted
			elif emitted > 0:
				sprays.append(emitted)
			for index in skids._spark_points.size():
				var point: Vector3 = skids._spark_points[index]
				reach = maxf(reach, minf(point.distance_to(rear), point.distance_to(rear * Vector3(-1.0, 1.0, 1.0))))
				outboard = maxf(outboard, absf(point.x))
				# Every spark has already aged one tick when it is read here.
				longest = maxf(longest, skids._spark_life[index] + STEP)
		skids.free()
		var spray: int = sprays.min() if not sprays.is_empty() else 0
		passed = _check(spray >= 12 and sprays.max() <= 20 and spray > previous_spray,
			"Tier %d drift sprays should throw 6-10 sparks from each rear tyre, more than the tier below (%d-%d from both)"
			% [tier, spray, sprays.max() if not sprays.is_empty() else 0]) and passed
		passed = _check(burst >= 2 * Kart.SkidEffects.BURST_SPARKS,
			"A new tier %d should burst %d sparks from each rear tyre (%d)" % [tier, Kart.SkidEffects.BURST_SPARKS, burst]) and passed
		passed = _check(reach <= 0.6 and outboard <= tyre_limit and longest <= 0.181,
			"Tier %d sparks should stay within 0.6 m of the tyre and one tyre width outboard, living at most 0.18 s (%.2f m, %.2f/%.2f m, %.2f s)"
			% [tier, reach, outboard, tyre_limit, longest]) and passed
		previous_spray = spray
	return passed


func _check_bot_tactics() -> bool:
	# Two long straights connected by constant-radius turns.
	const STRAIGHT := 72.0
	const RADIUS := 16.0
	var route := PackedVector3Array([Vector3.ZERO])
	for end in 2:
		for point in 25:
			var angle := PI * float(point) / 24.0 + PI * end
			route.append(Vector3(RADIUS * (1.0 - cos(angle)), 0.0,
				(STRAIGHT if end == 0 else 0.0) + RADIUS * sin(angle)))
	var bot := Kart.new()
	var rival := Kart.new()
	root.add_child(bot)
	root.add_child(rival)
	rival.setup(route, 1, Color.BLUE, false)

	var passed := true
	var first_finish := Vector3.ZERO
	for attempt in 2:
		bot.setup(route, 0, Color.ORANGE, true)
		_stage_kart(bot, STRAIGHT - 14.0, -1.5, 17.0)
		var closest := INF
		var touched_rail := false
		for frame in 180:
			_stage_kart(rival, STRAIGHT - 5.0 + frame * STEP * 8.0, -1.5, 8.0)
			bot.step(STEP, 0.0, 0.0, false, false, false)
			closest = minf(closest, bot.position.distance_to(rival.position))
			touched_rail = touched_rail or bot.wall_impact > 0.0
			Kart.resolve_contacts([bot, rival])
		passed = _check(bot.progress > rival.progress + 3.0 and closest > 1.8 and not touched_rail,
			"A bot should pass a slower same-line rival through a bend (lead %.2f m, closest %.2f m)" %
			[bot.progress - rival.progress, closest]) and passed
		if attempt == 0:
			first_finish = bot.position
		else:
			passed = _check(bot.position.is_equal_approx(first_finish),
				"The same traffic setup should produce the same pass") and passed

	rival.finished = true
	bot.setup(route, 0, Color.ORANGE, true)
	_stage_kart(bot, STRAIGHT - 13.0, -1.5, 17.0)
	bot.item_name = "Turbo"
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name == "Turbo" and bot.boost_time == 0.0,
		"A bot should save Turbo when a bend lies ahead of an aligned straight approach") and passed
	_stage_kart(bot, 10.0, -1.5, 17.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name.is_empty() and bot.boost_time > 0.0,
		"A bot should use Turbo with a clear straight ahead") and passed

	bot.boost_time = 0.0
	bot.item_name = "Grip"
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name == "Grip", "A bot should save Grip on a straight") and passed
	_stage_kart(bot, STRAIGHT - 6.0, -1.5, 17.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.item_name.is_empty() and bot._grip_time > 0.0,
		"A bot should use Grip on the approach to a bend") and passed

	bot.boost_time = 0.0
	bot._grip_time = 0.0
	bot.item_name = "Slipstream"
	rival.finished = false
	_stage_kart(bot, 10.0, -1.5, 17.0)
	_stage_kart(rival, 4.0, -1.5, 16.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(not bot._slipstream_requested, "A bot should wait for a viable Slipstream target") and passed
	_stage_kart(rival, 20.0, -1.5, 16.0)
	bot.step(STEP, 0.0, 0.0, false, false, false)
	Kart.resolve_items([bot, rival])
	passed = _check(bot.item_name.is_empty() and bot.slipstream_target == 1,
		"A bot should use Slipstream when a moving rival is within reach on a straight") and passed

	rival.finished = true
	bot.setup(route, 0, Color.ORANGE, true)
	_stage_kart(bot, STRAIGHT - 8.0, -1.5, 17.0)
	var saw_drift := false
	var exit_boost := false
	for frame in 240:
		var was_drifting := bot.drifting
		bot.step(STEP, 0.0, 0.0, false, false, false)
		saw_drift = saw_drift or bot.drifting
		exit_boost = exit_boost or (was_drifting and not bot.drifting and bot.boost_time > 0.0)
	passed = _check(saw_drift and exit_boost and bot.progress > STRAIGHT + PI * RADIUS,
		"A bot should take a sustained bend in a drift and earn a boost on release") and passed
	var before_recovery := bot.progress
	bot.step(STEP, 0.0, 0.0, false, false, true)
	for frame in 60:
		bot.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(bot.progress > before_recovery + 3.0, "A recovered bot should resume forward progress") and passed
	bot.free()
	rival.free()
	return passed


func _check_bot_draft_pass() -> bool:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 160),
		Vector3(160, 0, 160), Vector3(160, 0, 0)])
	var bot := Kart.new()
	var rival := Kart.new()
	var blocker := Kart.new()
	var pack := [bot, rival, blocker]
	for kart in pack:
		root.add_child(kart)
	var passed := true
	for skill in [Kart.BotSkill.STANDARD, Kart.BotSkill.EXPERT]:
		bot.setup(route, 0, Color.ORANGE, true)
		rival.setup(route, 1, Color.BLUE, false)
		blocker.setup(route, 2, Color.SALMON, false)
		bot.bot_skill = skill
		blocker.finished = skill != Kart.BotSkill.EXPERT
		_stage_kart(bot, 30.0, 0.0, 23.0)
		_stage_kart(rival, 37.0, 0.0, 22.7)
		_stage_kart(blocker, 30.9, -1.85, 23.6)
		var closest := INF
		var used_wake := false
		var chose_open_side := false
		var touched_rail := false
		# The obstructed pass takes longer at the shared boost speed.
		for tick in 155:
			var time := float(tick + 1) * STEP
			_stage_kart(rival, 37.0 + time * 22.7, 0.0, 22.7)
			_stage_kart(blocker, 30.9 + time * 23.6, -1.85, 23.6)
			bot.step(STEP, 0.0, 0.0, false, false, false)
			Kart.resolve_drafting(pack, STEP)
			Kart.resolve_contacts(pack)
			used_wake = used_wake or bot.boost_time > 0.0
			chose_open_side = chose_open_side or (bot.boost_time > 0.0 and bot._bot_lane == 1)
			touched_rail = touched_rail or bot.wall_impact > 0.0
			closest = minf(closest, bot.position.distance_to(rival.position))
			if not blocker.finished:
				closest = minf(closest, bot.position.distance_to(blocker.position))
		passed = _check(used_wake and bot.progress > rival.progress and not touched_rail,
			"Standard and Expert CPUs use a wake to overtake on a straight") and passed
		if skill == Kart.BotSkill.STANDARD:
			passed = _check(closest > 2.2, "A Standard CPU leaves room while using its passing boost") and passed
		else:
			passed = _check(chose_open_side and closest > 1.9, "An Expert CPU uses the open side of an obstructed pass") and passed
	for kart in pack:
		kart.free()
	return passed


func _check_bot_skill() -> bool:
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150),
		Vector3(130, 0, 150), Vector3(130, 0, 0)])
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(route, 2, Color.ORANGE, true)
	var speed_limit := kart._power_speed_limit()
	var tricks := []
	var passed := true
	for skill in Kart.BotSkill.values():
		kart.bot_skill = skill
		passed = _check(kart._power_speed_limit() == speed_limit, "AI skill leaves the chassis speed limit alone") and passed
		var attempts := 0
		for device in Kart.BotSkill.size():
			kart._clear_flight()
			kart._last_device = device
			kart._air_height = 1.1
			kart._update_airborne(STEP, kart.progress, false, 0.0)
			attempts += int(kart._trick_pose > 0.0)
		tricks.append(attempts)
	passed = _check(tricks == [1, 2, 3], "AI tiers take different numbers of clean trick opportunities") and passed
	kart.free()
	return passed


func _check_tire_clearance(kart: Kart, label: String) -> bool:
	var minimum := INF
	var maximum := -INF
	var space := kart.get_world_3d().direct_space_state
	for tire in kart._tires:
		var tread := tire.get_child(0) as MeshInstance3D
		var center := tire.global_position
		var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.35, center - Vector3.UP * 0.75)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return _check(false, "%s has pavement below every tire" % label)
		var normal: Vector3 = hit.normal
		var road: Vector3 = hit.position
		var clearance := INF
		for vertex in tread.mesh.get_faces():
			clearance = minf(clearance, normal.dot(tread.global_transform * vertex - road))
		minimum = minf(minimum, clearance)
		maximum = maxf(maximum, clearance)
	return _check(minimum >= -0.002 and maximum < 0.03,
		"%s seats tread against pavement (clearance %.3f–%.3f m)" % [label, minimum, maximum])


func _check_tread_across_crest(kart: Kart) -> bool:
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = CourseRoute.CAMPUS_WHEEL_SURFACE_LAYER
	query.hit_back_faces = false
	var space := kart.get_world_3d().direct_space_state
	var minimum := INF
	for lane: float in [-2.5, 2.5]:
		for distance: float in [356.48, 356.88, 357.28]:
			kart._place_on_route(distance, lane)
			kart.progress = distance
			kart.animate_stopped(STEP)
			for tire in kart._tires:
				var tread := tire.get_child(0) as MeshInstance3D
				for vertex in tread.mesh.get_faces():
					var point := tread.global_transform * vertex
					if point.y > tire.global_position.y - 0.10:
						continue
					query.from = point + Vector3.UP * 0.55
					query.to = point - Vector3.UP * 0.60
					var hit := space.intersect_ray(query)
					if not hit.is_empty():
						minimum = minf(minimum, point.y - hit.position.y)
	return _check(is_finite(minimum) and minimum >= -0.002,
		"Union crest tread is clear across road triangles (minimum %.3f m)" % minimum)


func _check_grounded_tires() -> bool:
	var campus := Campus.new()
	root.add_child(campus)
	campus.build(1)
	await physics_frame
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, campus.flight.y,
		40.0, campus.course_banks, campus.lane_boosts)
	kart.scale = Vector3.ONE * Kart.RACE_BODY_SCALE
	_stage_kart(kart, 20.0, 0.0, 0.0)
	kart.animate_stopped(STEP)
	var passed := _check_tire_clearance(kart, "Flat Union pavement")
	passed = _check_tread_across_crest(kart) and passed
	_stage_kart(kart, 356.0, -2.0, 0.0)
	kart.heading += PI * 0.5
	kart.rotation.y = kart.heading
	kart.animate_stopped(STEP)
	passed = _check_tire_clearance(kart, "Crosswise on the Union crest") and passed

	# Airborne wheels follow the trick pose instead of extending to the road.
	kart.item_hop = 0.325
	kart.animate_stopped(STEP)
	passed = _check(kart._wheel_rig.transform.is_equal_approx(kart._shell.transform)
		and is_equal_approx(kart._tires[0].get_parent().position.y, Kart.TIRE_RADIUS),
		"Airborne pose restores the wheel mounting positions") and passed
	kart.item_hop = 0.0
	kart._recover()
	kart.animate_stopped(STEP)
	passed = _check_tire_clearance(kart, "Recovery on the Union crest") and passed
	kart.free()
	campus.free()
	return passed


func _run() -> void:
	var passed := await _check_grounded_tires()
	passed = _check_player_steering_and_contacts() and passed
	passed = _check_item_spinout() and passed
	passed = _check_drafting() and passed
	passed = _check_committed_drifts() and passed
	passed = _check_drift_sparks() and passed
	passed = _check_bot_tactics() and passed
	passed = _check_bot_draft_pass() and passed
	passed = _check_bot_skill() and passed
	var campus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://map/campus_layout.json"))
	for course in campus["routes"].size():
		var course_route := PackedVector3Array()
		for point in campus["routes"][course]:
			course_route.append(Vector3(point[0], 0.0, point[1]))
		passed = _check_pickup_rows(course_route, course) and passed
		var driver := Kart.new()
		root.add_child(driver)
		driver.setup(course_route, 0, Color.ORANGE, false)
		for frame in RACE_FRAMES:
			driver.step(STEP, 1.0, 0.0, false, false, false)
			if driver.finished:
				break
		passed = _check(not driver.finished, "Throttle alone should not finish course %d (progress %.1f m)" % [course, driver.progress]) and passed
		driver.free()
		var karts: Array = []
		var ai_used_slipstream := false
		var ai_drift_boosts := 0
		var ai_rail_impacts := 0
		for grid in 6:
			var kart := Kart.new()
			root.add_child(kart)
			kart.setup(course_route, grid, Color.ORANGE, true)
			karts.append(kart)
		for frame in RACE_FRAMES:
			var all_finished := true
			for kart in karts:
				if kart.finished:
					continue
				var was_drifting: bool = kart.drifting
				kart.step(STEP, 0.0, 0.0, false, false, false)
				all_finished = all_finished and kart.finished
				ai_used_slipstream = ai_used_slipstream or kart.slipstream_time > 0.0
				ai_drift_boosts += int(was_drifting and not kart.drifting and kart.boost_time > 0.0)
				ai_rail_impacts += int(kart.wall_impact >= 0.22)
			Kart.resolve_contacts(karts)
			Kart.resolve_items(karts)
			if all_finished:
				break
		for grid in karts.size():
			var kart = karts[grid]
			passed = _check(
				kart.finished and kart.lap == 3 and kart.best_lap > 0.0,
				"AI grid %d should finish course %d (progress %.1f)" % [grid, course, kart.progress]
			) and passed
			kart.free()
		passed = _check(ai_used_slipstream, "At least one AI should use Slipstream on course %d" % course) and passed
		passed = _check(ai_drift_boosts >= 6, "AI should earn drift boosts on course %d" % course) and passed
		passed = _check(ai_rail_impacts < 25,
			"AI should rarely hit the rails on course %d (%d impact frames)" % [course, ai_rail_impacts]) and passed

	var route := PackedVector3Array()
	for i in 80:
		var angle := float(i) / 80.0 * TAU
		route.append(Vector3(58.0 * sin(angle), 0.0, 23.0 * (1.0 - cos(angle))))

	var player := Kart.new()
	root.add_child(player)
	player.setup(route, 0, Color.ORANGE, false)
	for frame in 90:
		player.step(STEP, 1.0, 0.0, false, false, false)
	var previous_progress := player.progress
	var elapsed_before_reset := player.total_time
	var lap_before_reset := player.lap_time
	player.position += Vector3(0.0, 0.0, -20.0)
	player.step(STEP, 0.0, 0.0, false, false, true)
	passed = _check(player.on_road and is_zero_approx(player.speed), "Reset should stop the kart on the road") and passed
	passed = _check(is_equal_approx(player.progress, previous_progress), "Reset should return to the last safe progress") and passed
	passed = _check(is_equal_approx(player.total_time, elapsed_before_reset + STEP) and is_equal_approx(player.lap_time, lap_before_reset + STEP), "Recovery should count toward the race and lap clocks") and passed
	passed = _check(player.give_item(), "An empty inventory should accept a pickup") and passed
	passed = _check(player.give_item() and player.reserve_item_name == "Slipstream",
		"A second pickup should fill the reserve") and passed
	passed = _check(not player.give_item() and player.item_name == "Turbo"
		and player.reserve_item_name == "Slipstream", "A full inventory should retain both items") and passed
	player.step(STEP, 1.0, 0.0, false, true, false)
	passed = _check(player.boost_time == 0.0 and player.item_name == "Turbo",
		"A pickup should stay unusable while its roulette rolls") and passed
	for frame in ceili(Kart.ITEM_ROULETTE_TIME / STEP):
		player.step(STEP, 0.0, 0.0, false, false, false)
	player.step(STEP, 1.0, 0.0, false, true, false)
	passed = _check(player.boost_time > 0.0 and player.item_name == "Slipstream"
		and player.reserve_item_name.is_empty(), "Using Turbo should boost and promote the reserve") and passed
	var opponent := Kart.new()
	root.add_child(opponent)
	opponent.setup(route, 1, Color.BLUE, true)
	opponent.position = player.position
	for frame in 10:
		Kart.resolve_contacts([player, opponent])
	passed = _check(player.position.distance_to(opponent.position) > 1.6, "Overlapping karts should separate") and passed
	opponent.position = player.position + Vector3(sin(player.heading), 0.0, cos(player.heading))
	player.speed = 18.0
	var impacts: Array[float] = []
	Kart.resolve_contacts([player, opponent], func(_position: Vector3, magnitude: float): impacts.append(magnitude))
	passed = _check(impacts.size() == 1 and impacts[0] > 0.0 and impacts[0] <= 1.0, "Closing karts should report one normalized impact") and passed
	player.setup(route, 0, Color.ORANGE, false)
	player.progress = 10.0
	player._place_on_route(player.progress, 0.0)
	player.speed = 15.0
	player.item_name = "Slipstream"
	opponent.progress = 4.0
	opponent._place_on_route(opponent.progress, 0.0)
	opponent.speed = 16.0
	player.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([player, opponent])
	passed = _check(player.item_name == "Slipstream", "Slipstream should be held when no rival is ahead") and passed
	opponent.progress = 17.0
	opponent._place_on_route(opponent.progress, -0.15)
	player.step(STEP, 1.0, 0.0, false, true, false)
	Kart.resolve_items([player, opponent])
	Kart.update_item_visuals([player, opponent])
	passed = _check(player.item_name.is_empty() and player.slipstream_target == 1 and player.speed > 18.0 and opponent.speed < 13.0, "Slipstream should take speed from the next rival") and passed
	passed = _check(player._draft_streaks[0].visible, "A successful Slipstream should render a wake between karts") and passed
	player.slipstream_time = 0.0
	Kart.update_item_visuals([player, opponent])
	passed = _check(not player._draft_streaks[0].visible, "Slipstream wake should disappear when it expires") and passed
	opponent.free()

	player.setup(route, 0, Color.ORANGE, false)
	player.step(STEP, 0.0, 0.0, false, false, false)
	passed = _check(is_zero_approx(player.lap_time), "The first lap clock starts at the line") and passed
	for frame in 60:
		player.step(STEP, 1.0, 0.0, false, false, false)
	var lap_before_reverse := player.lap_time
	for frame in 240:
		player.step(STEP, -1.0, 0.0, false, false, false)
	passed = _check(player.progress < 0.0 and is_equal_approx(player.lap_time, lap_before_reverse + 240 * STEP), "Reversing behind the start line should keep the lap clock running") and passed

	for side in [-1, 1]:
		player.setup(route, 0, Color.ORANGE, false)
		var center := player.sample_route(0.0)
		var width: float = player.road_half_width - Kart.RAIL_MARKER_DEPTH - Kart.KART_RADIUS
		player.position = center + Vector3(0.0, 0.04, side * (width - 0.3))
		player.heading = 0.0 if side > 0 else PI
		player._travel_heading = player.heading
		var impact_heading := player.heading
		player.speed = 26.0
		player.step(0.27, 1.0, 0.0, false, false, false)
		passed = _check(player.wall_impact > 0.3, "Swept high-speed movement should report a wall collision") and passed
		passed = _check(player.speed < Kart.TOP_SPEED, "A nose-in wall collision should slow the kart") and passed
		var bounded := true
		var after_impact: float = player.progress
		for frame in 240:
			player.step(STEP, 1.0, 0.0, false, false, false)
			var projection := player._track_projection(player.position, player.progress)
			var lateral := Vector2(player.position.x - projection.x, player.position.z - projection.z)
			bounded = bounded and lateral.length() <= width + 0.03
		passed = _check(bounded, "Kart center should stay inside both physical rail boundaries") and passed
		passed = _check(is_zero_approx(angle_difference(impact_heading, player.heading)) and player.progress < after_impact + 2.0,
			"A nose-in wall impact should leave heading under player control and stall forward progress") and passed
		var before_steering := player.progress
		var escape_heading := PI * 0.5 + float(side) * 0.35
		for frame in 180:
			if absf(angle_difference(player.heading, escape_heading)) < 0.04:
				break
			player.step(STEP, 1.0, float(side), false, false, false)
		for frame in 24:
			player.step(STEP, 1.0, 0.0, false, false, false)
		var projection := player._track_projection(player.position, player.progress)
		var lateral := Vector2(player.position.x - projection.x, player.position.z - projection.z)
		passed = _check(lateral.length() < width - 0.5 and player.progress > before_steering + 2.0,
			"Steering inward under throttle should let the kart leave either rail and resume progress") and passed
	player.free()
	if passed:
		print("Kart tests passed.")
	quit(0 if passed else 1)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
	return condition
