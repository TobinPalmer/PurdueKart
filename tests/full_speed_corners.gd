extends SceneTree
## Find road bends and verify each has a full-throttle drift line at normal top speed.

const Campus = preload("res://map/campus.gd")
const Kart = preload("res://racing/kart.gd")
const DT := 1.0 / 60.0
const ENTRY_SPEED := Kart.TOP_SPEED + Kart.COIN_SPEED * Kart.MAX_COINS
const MIN_CORNER_SPEED := 20.0
const BEND_SAMPLE_INTERVAL := 2.0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	var failures := 0
	var tested := 0
	campus.build(0)
	for course in campus.titles.size():
		if not Campus.is_course_selectable(course):
			continue
		if course != 0:
			campus.build(course)
		var kart := Kart.new()
		kart.scale = Vector3.ONE * Kart.RACE_BODY_SCALE
		root.add_child(kart)
		kart.setup(campus.route, 0, Color.WHITE, false)
		# Check the road itself before introducing boost strips, hazards, or rivals.
		kart.configure_course(campus.route_widths, [], -1, 1.0, campus.course_banks)
		kart.pickups_enabled = false
		var corners := find_corners(kart)
		if corners.is_empty():
			push_error("%s: no bends detected" % campus.titles[course])
			failures += 1
		var passes := 0
		for corner in corners:
			if solve(kart, corner):
				passes += 1
			else:
				push_error("%s: no full-throttle drift line in the bend at %.0f–%.0f m" %
					[campus.titles[course], corner.x, corner.y])
		print("%s: %d/%d bends cleared" % [campus.titles[course], passes, corners.size()])
		failures += corners.size() - passes
		tested += corners.size()
		kart.free()
		await process_frame
	campus.free()
	print("%d bends checked, %d failures" % [tested, failures])
	quit(int(failures > 0))


func find_corners(kart: Kart) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var side := 0.0
	var start := 0.0
	var last := 0.0
	for index in ceili(kart._length / BEND_SAMPLE_INTERVAL) + 1:
		var at := index * BEND_SAMPLE_INTERVAL
		var bend := angle_difference(kart._route_heading(at - 4.0), kart._route_heading(at + 4.0))
		var next_side := signf(bend) if absf(bend) > 0.115 else 0.0
		if next_side != 0.0 and (side == next_side or side == 0.0):
			if side == 0.0:
				start = at
				side = next_side
			last = at
		elif next_side == -side or at - last > 5.0:
			if side != 0.0:
				positions.append(Vector3(start, last, side))
			side = next_side
			start = at
			last = at
	if side != 0.0:
		positions.append(Vector3(start, last, side))
	if positions.size() >= 2 and positions[0].x < 4.0 and positions[-1].y > kart._length - 4.0 \
			and positions[0].z == positions[-1].z:
		var tail: Vector3 = positions.pop_back()
		positions[0].x = tail.x - kart._length
	return positions.filter(func(corner): return absf(total_turn(kart, corner)) >= 0.40)


func total_turn(kart: Kart, corner: Vector3) -> float:
	var result := 0.0
	for at in range(floori(corner.x - 3.0), ceili(corner.y + 4.0)):
		result += angle_difference(kart._route_heading(at), kart._route_heading(at + 1.0))
	return result


func solve(kart: Kart, corner: Vector3) -> bool:
	# Wider entry and earlier turn-in are viable alternatives to the default line.
	for entry_offset: float in [0.25, 0.68, -0.30, 0.0]:
		for anticipation: float in [0.0, 3.0, 6.0, -2.0, 9.0]:
			for lookahead: float in [5.5, 8.0, 11.0, 14.0, 18.0]:
				for target_offset: float in [0.34, 0.60, 0.0, -0.34]:
					if trial(kart, corner, entry_offset, anticipation, lookahead, target_offset):
						return true
	return false


func trial(kart: Kart, corner: Vector3, entry_offset: float, anticipation: float, lookahead: float,
		target_offset: float) -> bool:
	var at := corner.x - 12.0
	kart._recovery_progress = at
	kart._recover()
	kart._place_on_route(at, -corner.z * entry_offset * kart._corridor_radius(at))
	kart.speed = ENTRY_SPEED
	kart.coins = Kart.MAX_COINS
	kart.launch_bog_time = 0.0
	kart.finished = false
	kart.lap = 1
	var final := corner.y + 5.0
	var drift_used := false
	for tick in ceili((final - at) * 60.0 / 17.0) + 20:
		var distance: float = kart.progress
		var target_at := minf(distance + lookahead, final + 2.0)
		var direction: float = kart._route_heading(target_at)
		var offset := Vector3(cos(direction), 0.0, -sin(direction))
		var target: Vector3 = kart.sample_route(target_at) + offset * (target_offset * corner.z * kart._corridor_radius(target_at))
		var toward := atan2(target.x - kart.position.x, target.z - kart.position.z)
		var drift := distance >= corner.x - anticipation and distance < corner.y and (
			not drift_used or kart.drifting)
		var steer := clampf(angle_difference(kart.heading, toward) * 2.6, -1.0, 1.0)
		if drift and not kart.drifting:
			steer = corner.z
		elif drift:
			var travel_error := angle_difference(kart._travel_heading, toward)
			var current_error := angle_difference(kart._travel_heading, kart.heading) - corner.z * Kart.DRIFT_SLIP_ANGLE
			var steering_goal := travel_error * 2.65 - current_error * 4.2
			steer = clampf((steering_goal / 1.45 - corner.z * Kart.DRIFT_STEER_BIAS) / Kart.DRIFT_STEER_SCALE, -1.0, 1.0)
		kart.step(DT, 1.0, steer, drift, false, false)
		drift_used = drift_used or kart.drifting
		if kart.wall_impact > 0.01 or kart.speed < MIN_CORNER_SPEED:
			return false
		if kart.progress >= final:
			return drift_used
	return false
