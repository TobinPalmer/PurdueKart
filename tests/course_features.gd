extends SceneTree

const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const Kart := preload("res://racing/kart.gd")
const CourseFeatures := preload("res://map/course_features.gd")
const CampusExtensions := preload("res://map/campus_extensions.gd")
const STEP := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	check_motion_catalog()
	for course in game.campus.titles.size():
		if not Campus.is_course_selectable(course):
			continue
		game.start_race(course, 1)
		# Each build resets the gantry; the countdown lights it from the next frame.
		check(game.campus.start_light_stage == 0, "Start lights begin each race dark")
		var indoor: bool = course >= Campus.FEATURED_COURSE_START and course < Campus.BOILERMAKER_COURSE_START
		check_course(game, game.campus.route, game.campus.route_widths, game.campus.course_devices, indoor)
		var length_targets := {0: 980.0, 1: 810.0}
		var exhibits: Node = game.campus.find_child("Student demonstration stands", true, false)
		check(exhibits != null and exhibits.get_child_count() > 0, "Long approaches have route-side student exhibits")
		if length_targets.has(course):
			check(game.karts[0].get_route_length() > length_targets[course] * CourseRoute.WORLD_SCALE,
				"Course %s meets its lap target" % game.campus.titles[course])
		var first: int = game.campus._course_data.get("start_sample", 0)
		var start: Vector3 = game.campus._course_data.route[first]
		check(game.campus.route[0].is_equal_approx(game.campus.to_global(start))
			and is_equal_approx(game.campus.route_widths[0], game.campus._course_data.widths[first] * CourseRoute.WORLD_SCALE),
			"Course world samples and rails match compact geometry")
		check_launch_straight(game.karts[0], game.campus.titles[course])
		if indoor:
			check_alternating_lanes(game)
		else:
			check_banks_and_boost_lane(game)
			check_service_crossing(game)
		if course < 2:
			check_rolling_grades(game, course)
		if course == 0:
			check_bounce_pickup(game)
		check_pickup_stations(game)
		await physics_frame
		check_finish_stripe(game.campus)
		game._update_start_lights()
		check(game.campus.start_light_stage == 1, "The countdown lights the first red column")
		check_start_lights(game.campus)
		check_dressing_clearance(game.campus, game.campus.titles[course])
		if course == 0:
			var facades: Dictionary = game.campus.dressing.census.get("facades", {})
			check(facades.get("brackets", 0) >= 8 and facades.get("festoons", 0) >= 1
				and facades.get("lantern strings", 0) >= 1 and facades.get("bridge fascias", 0) >= 1,
				"Bell Tower Circuit dresses its facades and skywalk: %s" % facades)
		await process_frame
	game.start_battle(0, 1)
	check_course(game, game.battle.arena.route, game.battle.arena.route_widths, game.battle.arena.course_devices)
	check_wall_impact(game.karts[0])
	game.queue_free()
	await create_timer(0.35).timeout
	print("Course feature check failures: ", failures)
	quit(int(failures > 0))


func check_finish_stripe(campus: Node3D) -> void:
	var start: Vector3 = campus.route[0]
	var forward: Vector3 = (campus.route[1] - start).slide(Vector3.UP).normalized()
	var across := forward.cross(Vector3.UP)
	var width: float = campus.route_widths[0]
	var max_offset := 0.0
	var min_clearance := INF
	var sampled := false
	for tile in campus._content.get_children():
		if not tile is MeshInstance3D or not tile.material_override \
				or tile.material_override.resource_name not in ["white checker", "black checker"]:
			continue
		var vertices: PackedVector3Array = tile.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if tile.mesh is BoxMesh and vertex.y < 0.0:
				continue
			var point: Vector3 = tile.to_global(vertex)
			var offset := absf((point - start).dot(across))
			max_offset = maxf(max_offset, offset)
			if offset >= width - 0.45:
				continue
			var hit := campus.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN, 1))
			if hit.has("position"):
				sampled = true
				min_clearance = minf(min_clearance, point.y - hit.position.y)
	check(sampled and min_clearance > 0.005, "The finish stripe stays above the asphalt")
	check(max_offset > width - 0.2, "The finish stripe reaches both shoulders")


func check_start_lights(campus: Node3D) -> void:
	# The countdown lights the gantry columns from the driver's left, then all green.
	var start: Vector3 = campus.route[0]
	var forward: Vector3 = (campus.route[1] - start).slide(Vector3.UP).normalized()
	var across := forward.cross(Vector3.UP)
	var lamps: Array[MeshInstance3D] = []
	var previous := -INF
	var ordered := true
	for column in 3:
		var lamp := campus._content.find_child("Start lamp %d" % (column + 1), false, false) as MeshInstance3D
		if lamp == null:
			check(false, "The start gantry has lamp column %d" % (column + 1))
			return
		lamps.append(lamp)
		# The overhead lenses (not the leg repeaters) step across the road left to right.
		var lateral := 0.0
		var count := 0
		for vertex: Vector3 in lamp.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var point := lamp.to_global(vertex)
			if point.y - start.y > 3.2:
				lateral += (point - start).dot(across)
				count += 1
		lateral /= maxf(count, 1.0)
		ordered = ordered and count > 0 and lateral > previous + 0.5
		previous = lateral
	check(ordered, "Start lamp columns run left to right over the grid")
	for stage in 5:
		campus.set_start_lights(stage)
		var shown: Array[String] = []
		var wanted: Array[String] = []
		for column in 3:
			shown.append(lamp_finish(lamps[column]))
			wanted.append("green" if stage == 4 else ("red" if column < stage else "dark"))
		check(shown == wanted and campus.start_light_stage == stage, "Start light stage %d shows %s" % [stage, wanted])
	campus.set_start_lights(0)


func check_dressing_clearance(campus: Node3D, course_name: String) -> void:
	# Trackside dressing has no collision. Whatever reaches inside the camera
	# boundary has to hang clear of the chase camera above the road.
	var dressing: Node3D = campus.dressing
	if dressing == null:
		return
	var route: PackedVector3Array = campus.route
	var widths: PackedFloat32Array = campus.route_widths
	var clearance := 3.6 * CourseRoute.WORLD_SCALE
	var cells := corridor_cells(route, widths)
	var space := campus.get_world_3d().direct_space_state
	var lowest := INF
	var where := ""
	var overhead := 0
	for batch in dressing.get_children():
		if not batch is MultiMeshInstance3D:
			continue
		var multimesh: MultiMesh = batch.multimesh
		var bounds := multimesh.mesh.get_aabb()
		# Read the buffer itself: headless servers answer instance queries with identities.
		var data := multimesh.buffer
		var stride := 12 + (4 if multimesh.use_colors else 0) + (4 if multimesh.use_custom_data else 0)
		for n in mini(multimesh.instance_count, data.size() / stride):
			var base := n * stride
			var xform: Transform3D = batch.global_transform * Transform3D(Vector3(data[base], data[base + 4], data[base + 8]),
				Vector3(data[base + 1], data[base + 5], data[base + 9]), Vector3(data[base + 2], data[base + 6], data[base + 10]),
				Vector3(data[base + 3], data[base + 7], data[base + 11]))
			var segments := corridor_segments(cells, route, widths, xform * bounds)
			if segments.is_empty():
				continue
			var steps := Vector3i(
				clampi(ceili((xform.basis.x * bounds.size.x).length() / 0.5), 1, 16),
				clampi(ceili((xform.basis.y * bounds.size.y).length() / 0.5), 1, 16),
				clampi(ceili((xform.basis.z * bounds.size.z).length() / 0.5), 1, 16))
			var inside := false
			for x in steps.x + 1:
				for y in steps.y + 1:
					for z in steps.z + 1:
						var unit := Vector3(float(x) / steps.x, float(y) / steps.y, float(z) / steps.z)
						var point := xform * (bounds.position + bounds.size * unit)
						var road := corridor_road(route, widths, segments, point)
						if is_nan(road) or point.y < road - 1.0:
							continue
						inside = true
						if point.y - road > clearance + 1.5:
							continue
						# Measure from the asphalt under the point, which follows banks.
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 6.0, 1))
						if hit.has("position") and absf(hit.position.y - road) < 1.5:
							road = hit.position.y
						if point.y - road < lowest:
							lowest = point.y - road
							where = "%s near %s" % [batch.name, point.snapped(Vector3.ONE * 0.1)]
			if inside:
				overhead += 1
	check(lowest >= clearance, "Trackside dressing on %s clears the chase camera over the road (%d parts reach in, lowest %.2f m %s)"
		% [course_name, overhead, lowest, where])


func corridor_cells(route: PackedVector3Array, widths: PackedFloat32Array) -> Dictionary:
	# Route segment indices filed by the 8 m plan cells their road corridor touches.
	var cells := {}
	for i in route.size():
		var j := (i + 1) % route.size()
		var box := Rect2(Vector2(route[i].x, route[i].z), Vector2.ZERO).expand(Vector2(route[j].x, route[j].z)) \
			.grow(maxf(widths[i], widths[j]) + 1.0)
		for x in range(floori(box.position.x / 8.0), floori(box.end.x / 8.0) + 1):
			for y in range(floori(box.position.y / 8.0), floori(box.end.y / 8.0) + 1):
				var key := Vector2i(x, y)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(i)
	return cells


func corridor_segments(cells: Dictionary, route: PackedVector3Array, widths: PackedFloat32Array, box: AABB) -> Array[int]:
	# Segments whose corridor may reach the plan footprint of a box.
	var found: Array[int] = []
	var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	var centre := rect.get_center()
	var radius := rect.size.length() * 0.5
	for x in range(floori(rect.position.x / 8.0), floori(rect.end.x / 8.0) + 1):
		for y in range(floori(rect.position.y / 8.0), floori(rect.end.y / 8.0) + 1):
			for i: int in cells.get(Vector2i(x, y), []):
				if found.has(i):
					continue
				var j := (i + 1) % route.size()
				var near := Geometry2D.get_closest_point_to_segment(centre, Vector2(route[i].x, route[i].z),
					Vector2(route[j].x, route[j].z))
				if centre.distance_to(near) - radius < maxf(widths[i], widths[j]):
					found.append(i)
	return found


func corridor_road(route: PackedVector3Array, widths: PackedFloat32Array, segments: Array[int], point: Vector3) -> float:
	# Centre line height beside a point inside the road corridor, or NAN outside it.
	var plan := Vector2(point.x, point.z)
	var best := INF
	var road := NAN
	for i in segments:
		var j := (i + 1) % route.size()
		var a := Vector2(route[i].x, route[i].z)
		var b := Vector2(route[j].x, route[j].z)
		var near := Geometry2D.get_closest_point_to_segment(plan, a, b)
		var t := a.distance_to(near) / maxf(a.distance_to(b), 0.001)
		var lateral := plan.distance_to(near)
		if lateral < lerpf(widths[i], widths[j], t) and lateral < best:
			best = lateral
			road = lerpf(route[i].y, route[j].y, t)
	return road


func lamp_finish(lamp: MeshInstance3D) -> String:
	var material := lamp.material_override as BaseMaterial3D
	if material == null or not material.emission_enabled:
		return "dark"
	return "green" if material.albedo_color.g > material.albedo_color.r else "red"


func check_launch_straight(kart: Node3D, course_name: String) -> void:
	var heading: float = kart._route_heading(0.0)
	var worst := 0.0
	# Start at the rearmost kart's center and include the approach to the first bend.
	var tail := Kart.START_FRONT_DISTANCE - Kart.START_ROW_SPACING - (Kart.START_SLOTS_PER_ROW - 1) * Kart.START_SLOT_SPACING
	for metre in range(ceili(25.0 - tail) + 1):
		worst = maxf(worst, rad_to_deg(absf(angle_difference(heading, kart._route_heading(tail + metre)))))
	check(worst <= 12.0, "%s grid and launch stay straight (%.1f° deviation)" % [course_name, worst])


func check_rolling_grades(game: Node, course: int) -> void:
	for span: Vector2i in CourseFeatures.ROLLING_GRADES[course]:
		# Stewart Center replaced this exposed crest with an indoor deck.
		if course == 1 and span.x == 35:
			continue
		var crest := 0.0
		var first := CampusExtensions.remap(course, span.x)
		var last := CampusExtensions.remap(course, span.y)
		var authored: PackedVector3Array = game.campus._course_data.route
		for index in range(first, last):
			crest = maxf(crest, authored[index].y)
		check(crest >= 1.4 and is_zero_approx(authored[first].y)
			and is_zero_approx(authored[last].y), "Campus crests taper back to grade")


func check_pickup_stations(game: Node) -> void:
	var kart: Node3D = game.karts[0]
	var length: float = kart.get_route_length()
	var previous := 0.0
	for i in kart.pickup_fractions.size():
		var distance: float = kart.pickup_fractions[i] * length
		var marker := game.pads.get_child(i) as Node3D
		check(distance - previous >= (60.0 if i == 0 else 30.0),
			"Pickup stations leave room off the grid and between rows")
		check(marker.position.is_equal_approx(kart.sample_route(distance)),
			"Pickup marker matches its simulation trigger")
		stage(kart, distance - 0.1, 0.0, 15.0)
		kart.item_name = ""
		kart.reserve_item_name = ""
		kart._last_pickup = -1
		kart.step(STEP, 1.0, 0.0, false, false, false)
		check(not kart.item_name.is_empty(), "Passing a relocated station awards an item")
		previous = distance


func check_bounce_pickup(game: Node) -> void:
	var kart: Node3D = game.karts[0]
	var bounce := -1
	for device: Vector2i in game.campus.course_devices:
		if device.y == Kart.CourseDevice.BOUNCE:
			bounce = device.x
			break
	check(bounce >= 0, "Bell Tower has a bounce on the pickup approach")
	if bounce < 0:
		return
	var trigger: float = kart._device_distance(bounce)
	var length: float = kart.get_route_length()
	var pickup_distance: float = length * kart.pickup_fractions[0]
	if pickup_distance < trigger:
		pickup_distance += length
	for entry_speed: float in [14.0, Kart.BOOST_SPEED]:
		stage(kart, trigger - 0.08, 0.0, entry_speed)
		kart.lap = 1
		kart.item_name = ""
		kart.reserve_item_name = ""
		kart._last_pickup = -1
		if entry_speed == Kart.BOOST_SPEED:
			kart.boost_time = 2.0
		kart.step(STEP, 1.0, 0.0, false, false, false)
		check(kart._airborne(), "The pickup approach crosses the bounce pad")
		for frame in 240:
			kart.step(STEP, 1.0, 0.0, false, false, false)
			if not kart._airborne():
				break
		check(not kart._airborne() and kart.progress < pickup_distance,
			"Bell Tower lands before the next pickup after a %.0f m/s bounce" % entry_speed)


func check_course(game: Node, route: PackedVector3Array, widths: PackedFloat32Array, devices: Array[Vector2i], indoor := false) -> void:
	var kart: Node3D = game.karts[0]
	var lowest := INF
	var highest := -INF
	for point in route:
		lowest = minf(lowest, point.y)
		highest = maxf(highest, point.y)
	if not indoor:
		check(lowest < -3.0 and highest > 1.0, "Course descends below campus and climbs")
	var ordered_widths := widths.duplicate()
	ordered_widths.sort()
	check(widths.size() == route.size() and (indoor or ordered_widths[-1] - ordered_widths[0] > 0.6), "Rail widths vary with the course")
	if not indoor and widths.size() == route.size():
		var narrow := widths.find(ordered_widths[0])
		var wide := widths.find(ordered_widths[-1])
		check(kart._corridor_radius(kart._distances[wide]) > kart._corridor_radius(kart._distances[narrow]),
			"Driving corridor follows the visible width")
	var types := []
	for device in devices:
		if device.y in types:
			continue
		types.append(device.y)
		var trigger: float = kart._device_distance(device.x)
		var lane: Vector2 = kart._lane_boosts.get(device.x, Vector2.ZERO)
		stage(kart, trigger - 0.08, -lane.x, 14.0)
		kart.step(STEP, 1.0, 0.0, false, false, false)
		if device.y == Kart.CourseDevice.BOOST:
			check(kart.speed >= 25.0 and kart.boost_time > 0.0, "Boost pad accelerates the kart")
			continue
		check(kart._airborne(), "Bounce, hill and glide trigger a takeoff")
		check(kart._gliding == (device.y == Kart.CourseDevice.GLIDER), "Only a glider pad deploys a glider")
		space(true)
		var input: Array = game.controls(0)
		kart.step(STEP, 1.0, 0.0, input[2], false, false, input[5])
		check(not game.controls(0)[5], "Holding Space sends only one trick input")
		space(false)
		game.controls(0)
		check(kart._trick_pose > 0.0 and (kart.boost_time > 0.0) == kart._gliding,
			"Glider tricks boost immediately while ground ramp tricks wait for landing")
		var previous_boost := 0.0
		for frame in 210:
			var steer := 0.0
			if not kart._gliding:
				var heading: float = kart._route_heading(kart.progress + 3.0)
				steer = clampf(angle_difference(kart.heading, heading) * 3.0, -1.0, 1.0)
			previous_boost = kart.boost_time
			kart.step(STEP, 1.0, steer, false, false, false)
			if not kart._airborne():
				break
		var landing_reward: bool = kart.boost_time > previous_boost
		check(not kart._airborne() and landing_reward == (device.y != Kart.CourseDevice.GLIDER),
			"Ground ramp tricks award a landing boost; glider tricks award it once at launch")
		if device.y == Kart.CourseDevice.GLIDER:
			check(kart.progress >= trigger + kart._glide_span, "Glider flies all the way to the landing")
			check_glider_trick(game, kart, trigger)
			stage(kart, trigger - 0.08, 0.0, 14.0)
			kart.step(STEP, 1.0, 0.0, false, false, false)
			kart.step(STEP, 1.0, 0.0, false, false, true)
			check(not kart._airborne() and kart.progress < trigger, "Air recovery returns to the launch side")
			kart.speed = 14.0
			kart.step(STEP, 1.0, 0.0, false, false, false)
			check(kart._gliding, "Recovered kart can take the glider again")
	types.sort()
	if indoor:
		check(Kart.CourseDevice.BOOST in types, "Indoor course has a usable boost strip")
	else:
		check(types == [0, 1, 2, 3], "All four course devices are usable")


func check_banks_and_boost_lane(game: Node) -> void:
	var kart: Node3D = game.karts[0]
	var peak := 0
	for i in game.campus.course_banks.size():
		if absf(game.campus.course_banks[i]) > absf(game.campus.course_banks[peak]):
			peak = i
	var at: float = kart._distances[peak]
	stage(kart, at, 1.2, 15.0)
	var right_height := kart.position.y
	stage(kart, at, -1.2, 15.0)
	check(absf(kart.position.y - right_height) > 0.3 and kart._on_magnetic_bank(),
		"Kart placement follows the bank surface on both sides")
	stage(kart, at, 0.0, 17.0)
	var rival: Node3D = game.karts[1]
	stage(rival, at + 1.65, 0.0, 8.0)
	Kart.resolve_contacts([kart, rival])
	check(kart.boost_time > 0.0 and rival.boost_time > 0.0, "Magnetic contact boosts both karts")

	for segment: int in game.campus.lane_boosts:
		var lane: Vector2 = game.campus.lane_boosts[segment]
		var trigger: float = kart._device_distance(segment)
		stage(kart, trigger - 0.07, 0.0, 17.0)
		kart.step(STEP, 1.0, 0.0, false, false, false)
		check(kart.boost_time == 0.0, "The center line bypasses the offset boost strip")
		stage(kart, trigger - 0.07, -lane.x, 17.0)
		kart.step(STEP, 1.0, 0.0, false, false, false)
		check(kart.boost_time > 0.0, "The offset lane rewards a deliberate approach")


func check_alternating_lanes(game: Node) -> void:
	var crossing = game.course_obstacles
	var kart: Node3D = game.karts[0]
	var at: float = crossing._lane_distance
	var offset: float = crossing._lane_radius * 0.6
	stage(kart, at - 18.0, 0.0, 18.0)
	crossing.animate(2.8)
	check(crossing._active_lane == 0 and crossing.upcoming_lane(kart, 2.8) == Vector2i(1, 16),
		"The approach cue forecasts a lane change before the kart reaches the pad")
	check(crossing.upcoming_lane(kart, 2.55) == Vector2i(0, 16),
		"The cue forecasts at the leading edge before a phase change in the middle of the pad")
	game.state = "race"
	game.elapsed = 2.8 / game.race_pace
	game.refresh_hud()
	var cue: Dictionary = game.ui._hud[0]
	check(cue.lane_panel.visible and cue.lane_label.text.begins_with("◀"),
		"The HUD points left when the upcoming boost is on the left")
	stage(kart, at - 18.0, 0.0, 5.0)
	game.refresh_hud()
	check(not cue.lane_panel.visible, "The cue clears when the kart is too slow to predict arrival")
	stage(kart, at + 1.0, 0.0, 18.0)
	check(crossing.upcoming_lane(kart, 2.8).x == -1, "The cue clears after reaching the pad")
	game.state = "grid"
	for lane in range(2):
		stage(kart, at + 0.1, offset, 17.0)
		var previous := kart.position - 0.5 * Vector3(crossing._lane_forward)
		crossing.advance(lane * crossing.LANE_PHASE_DURATION + 0.01, [kart], PackedVector3Array([previous]))
		check((kart.boost_time > 0.0) == (lane == 1), "Only the lit side of the indoor boost lane awards a boost")


func check_service_crossing(game: Node) -> void:
	var crossing = game.course_obstacles
	var kart: Node3D = game.karts[0]
	var left_time: float = -crossing._phase / TAU * crossing.CROSSING_PERIOD
	crossing.animate(left_time)
	var left: Vector3 = crossing._cart.position
	crossing.animate(left_time + crossing.CROSSING_PERIOD * 0.5)
	var right: Vector3 = crossing._cart.position
	check(left.distance_to(right) > 2.0, "The marked service vehicle crosses between lanes")
	crossing.animate(0.5)
	var center: Vector3 = crossing._cart.position
	kart.position = center + Vector3(0.3, 0.0, 0.0)
	kart.speed = 15.0
	kart.coins = 4
	kart.item_stagger = 0.0
	crossing.advance(0.5, [kart], PackedVector3Array([center - Vector3(0.3, 0.0, 0.0)]))
	check(kart.item_stagger > 0.0 and kart.coins == 1 and kart.speed == 0.0 and kart.spinout_duration == 0.0,
		"Crossing contact stops the kart and costs coins")


func check_motion_catalog() -> void:
	var motion = Kart.KartMotion
	var spin_axes := [0, 2, 1]
	for i in motion.GROUND.size():
		var clip: String = motion.GROUND[i]
		var pose: Array = motion.sample(clip, 0.58)
		check(absf(pose[spin_axes[i]]) > PI, "Each ground trick completes its own axis rotation: " + clip)
	for clip in motion.GLIDE:
		var pose: Array = motion.sample(clip, 0.38)
		check(Vector3(pose[0], pose[1], pose[2]).length() > 0.28 and pose[3] > 0.10,
			"Each glider trick has an authored pose: " + clip)
	check(motion.sample("landing", 0.19)[3] < -0.10, "Landing motion compresses the kart")
	check(motion.sample("launch", 0.25)[0] < -0.14, "Launch motion raises the nose")
	check(absf(motion.sample("finish", 0.21)[5]) > 0.35, "Finish motion celebrates with the driver")


func check_glider_trick(game: Node, kart: Node3D, trigger: float) -> void:
	var previous_style: int = kart._trick_style
	var next_style: int = posmod(kart._grid + kart._trick_sequences.y, Kart.KartMotion.GLIDE.size())
	stage(kart, trigger - 2.0, 0.0, 14.0)
	space(true)
	var command: Array = game.controls(0)
	kart.step(STEP, 1.0, 0.0, command[2], false, false, command[5])
	space(false)
	game.controls(0)
	check(not kart._airborne() and kart._trick_pose == 0.0, "An early tap queues the trick while on the ramp")
	for frame in 30:
		kart.step(STEP, 1.0, 0.0, false, false, false)
		if kart._gliding:
			break
	check(kart._gliding and kart._trick_pose > 0.0 and kart.boost_time > 0.0 and kart.speed >= Kart.GLIDER_TRICK_SPEED,
		"The queued trick animates and immediately accelerates the kart at glider takeoff")
	check(kart._trick_style == next_style and kart._trick_style != previous_style,
		"Consecutive tricks choose distinct clips")
	for frame in 8:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	var pose: Array = Kart.KartMotion.sample(Kart.KartMotion.GLIDE[next_style], 1.0 - kart._trick_pose / Kart.TRICK_DURATION)
	var rotation := Basis.from_euler(Vector3(pose[0], pose[1], pose[2]))
	check(kart._air_visual.transform.is_equal_approx(kart._shell.transform)
		and kart._shell.basis.is_equal_approx(kart._contact_shell.basis * rotation),
		"The wing and shell use the selected trick clip while contact uses the base pose")
	var snapshot: Vector3 = kart.airborne_snapshot()
	var guest := Kart.new()
	guest.apply_airborne_snapshot(snapshot)
	check(guest._gliding and guest._trick_style == next_style and guest._trick_pose == snapshot.z,
		"The airborne snapshot preserves the host-selected trick style")
	guest.free()
	var previous_boost := 0.0
	for frame in 210:
		previous_boost = kart.boost_time
		kart.step(STEP, 1.0, 0.0, false, false, false)
		if not kart._airborne():
			break
	check(not kart._airborne() and kart.boost_time <= previous_boost, "A glider trick does not grant a second boost on landing")
	check(is_equal_approx(kart._landing_motion, Kart.LANDING_MOTION), "Glider touchdown starts the landing clip")

	stage(kart, trigger - 0.4, 0.0, 0.0)
	kart.step(STEP, 0.0, 0.0, false, false, false, true)
	for frame in 30:
		kart.step(STEP, 0.0, 0.0, false, false, false)
	kart.speed = 14.0
	for frame in 6:
		kart.step(STEP, 1.0, 0.0, false, false, false)
	check(kart._gliding and kart._trick_pose == 0.0, "An old trick tap expires before takeoff")


func space(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func check_wall_impact(kart: Node3D) -> void:
	const DISTANCE := 10.0
	stage(kart, DISTANCE, kart._corridor_radius(DISTANCE) - 0.03, 24.0)
	kart.heading += PI * 0.5
	kart._travel_heading = kart.heading
	kart.boost_time = 1.0
	kart.step(STEP, 1.0, 0.0, false, false, false)
	check(kart.wall_impact > 0.55 and kart.speed == 0.0 and kart.boost_time == 0.0 and kart.item_stagger > 0.0
		and kart.spinout_duration == 0.0, "A head-on wall hit knocks out the boost and stops the kart without a spin")
	stage(kart, DISTANCE, kart._corridor_radius(DISTANCE) - 0.03, 23.0)
	kart.heading += 0.16
	kart._travel_heading = kart.heading
	kart.step(STEP, 1.0, 0.0, false, false, false)
	check(kart.wall_impact > 0.0 and kart.speed > 20.0,
		"A light scrape preserves most of the kart's speed")


func stage(kart: Node3D, distance: float, lateral: float, speed: float) -> void:
	kart._clear_flight()
	kart.item_stagger = 0.0
	kart._last_device = -1
	kart.progress = distance
	kart._recovery_progress = distance
	kart._place_on_route(distance, lateral)
	kart.speed = speed
	kart.boost_time = 0.0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
