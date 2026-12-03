extends SceneTree
## Verify road topology, landmarks, and a complete grid on both north campus courses.

const Campus := preload("res://map/campus.gd")
const CourseFeatures := preload("res://map/course_features.gd")
const CourseRoute := preload("res://map/course_route.gd")
const NorthCourses := preload("res://map/north_campus_courses.gd")
const Kart := preload("res://racing/kart.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		push_error(description)
		failures += 1


func run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	var titles := campus.titles
	check(titles.size() == 8 and not Campus.is_course_selectable(2)
		and titles.slice(3, 5) == NorthCourses.TITLES, "North Campus Cup keeps the existing central course IDs")
	check(Campus.prix_lineup(3, titles.size()) == [3, 4], "The north campus venues race as a two-course cup")
	for slot in NorthCourses.TITLES.size():
		var course := Campus.NORTH_COURSE_START + slot
		campus.build(course)
		var scenery := campus.find_child("North campus race festival", true, false)
		check(scenery != null, "Build the correct course-side district")
		if scenery != null:
			check(scenery.find_children("*", "MultiMeshInstance3D", false, false).size() > 12,
				"The district has batched material and crowd detail")
			var signs := scenery.find_children("*", "Label3D", true, false)
			var words := []
			for sign_node in signs:
				words.append(sign_node.text)
			if slot == NorthCourses.WILEY:
				check(["WILEY HALL", "TARKINGTON HALL", "WILEY LIVE", "OWEN HALL", "RANKIN TRACK & FIELD"].all(
					func(title): return title in words), "Residence halls, athletic grounds and the outdoor music stage are present")
			else:
				check(["BOWL ENTRY  •  GATE A", "EXIT  •  GATE B", "PURDUE FOOTBALL",
					"MACKEY ARENA", "DRIVING PRACTICE"].all(func(title): return title in words),
					"Ross–Ade has identifiable bowl gates, a home scoreboard, and stadium district landmarks")
				check_grandstand(campus, scenery.stadium_spectators)
		check(campus.crossing_sample >= 0 and campus.dynamic_sample >= 0 and campus.course_devices.size() >= 5,
			"Each district has both live hazards and racing devices")
		check_plan(campus.route, campus.route_widths)
		check_straightaways(campus.route)
		if slot == NorthCourses.WILEY:
			check_rooftops(campus)
		else:
			check_stadium(campus.route)
		await physics_frame
		check_surface(campus)
		if slot == NorthCourses.WILEY:
			check_roof_recovery(campus)
		var finish := drive_grid(campus)
		print("%s, %dm/lap, %d samples, grid finished %s" %
			[titles[course], CourseRoute.distances(campus.route)[-1], campus.route.size(), finish])
		await process_frame
	campus.free()
	quit(int(failures > 0))


func check_plan(route: PackedVector3Array, widths: PackedFloat32Array) -> void:
	check(route.size() > 150 and widths.size() == route.size(), "Enough samples to align the road, rails and kart route")
	var plan := PackedVector2Array()
	var grade := 0.0
	var largest_gap := 0.0
	for index in route.size():
		var point := route[index]
		var next := route[(index + 1) % route.size()]
		var length := point.distance_to(next)
		plan.append(Vector2(point.x, point.z))
		grade = maxf(grade, absf(point.y - next.y) / length)
		largest_gap = maxf(largest_gap, length)
	check(grade < 0.32 and largest_gap < 4.8, "New courses keep drivable and continuous grades (%.2f, %.2f)" % [grade, largest_gap])
	for index in plan.size():
		for other in range(index + 2, plan.size()):
			if index == 0 and other == plan.size() - 1:
				continue
			var intersection = Geometry2D.segment_intersects_segment(plan[index], plan[(index + 1) % plan.size()],
				plan[other], plan[(other + 1) % plan.size()])
			check(intersection == null, "Course centerline crosses itself at %d and %d" % [index, other])


func check_straightaways(route: PackedVector3Array) -> void:
	var anchor := Vector2.ZERO
	var length := 0.0
	var longest := 0.0
	# Pass the start stripe twice so a straight that wraps the lap is counted.
	for sample in route.size() * 2:
		var index := sample % route.size()
		var edge := route[(index + 1) % route.size()] - route[index]
		var plan := Vector2(edge.x, edge.z)
		if anchor == Vector2.ZERO or absf(anchor.angle_to(plan)) > deg_to_rad(10.0):
			anchor = plan
			length = 0.0
		length += plan.length()
		longest = maxf(length, longest)
	check(longest < 48.0, "North Campus breaks up long straights (longest straight %.1f m)" % longest)


func check_rooftops(campus: Campus) -> void:
	var data: Dictionary = campus._course_data
	var route: PackedVector3Array = data.route
	var roof_sections: Array = data.roof_sections
	check(roof_sections.size() == 2 and not data.viaduct_spans.is_empty()
		and campus.find_child("Viaduct deck", true, false) != null, "The elevated track has two residence roofs and a skybridge")
	for roof: Rect2 in roof_sections:
		var distance := 0.0
		for index in route.size():
			var a := route[index]
			var b := route[(index + 1) % route.size()]
			var mid := a.lerp(b, 0.5)
			if mid.y > 10.5 and roof.has_point(Vector2(mid.x, mid.z)):
				distance += a.distance_to(b) * CourseRoute.WORLD_SCALE
		check(distance > 24.0, "A substantial driveable section runs on each residence roof")
	var climb_boosts := 0
	for device: Vector2i in data.devices:
		if device.y != CourseFeatures.Device.BOOST or data.lane_boosts.has(device.x):
			continue
		var after := route[mini(route.size() - 1, device.x + 5)]
		if after.y - route[device.x].y > 1.0:
			climb_boosts += 1
	check(climb_boosts >= 2, "Two full-width boost pads feed the rooftop approach")


func check_roof_recovery(campus: Campus) -> void:
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(campus.route, 0, Color.GOLD, false)
	kart.configure_course(campus.route_widths, campus.course_devices, -1, 0.0, campus.course_banks, campus.lane_boosts)
	for roof: Rect2 in campus._course_data.roof_sections:
		var roof_center := roof.get_center() * CourseRoute.WORLD_SCALE
		var best := INF
		var sample := -1
		for i in campus.route.size():
			var at := campus.route[i]
			var distance := Vector2(at.x, at.z).distance_squared_to(roof_center)
			if at.y > 9.4 and distance < best:
				sample = i
				best = distance
		check(sample >= 0, "A roof has a valid recovery sample")
		if sample < 0:
			continue
		kart._recovery_progress = kart._distances[sample]
		kart._recover()
		var at := kart.position / CourseRoute.WORLD_SCALE
		check(at.y > 10.5 and roof.has_point(Vector2(at.x, at.z)), "Recovery on the roof stays on the elevated track")
	kart.free()


func check_stadium(route: PackedVector3Array) -> void:
	var sides := [false, false, false, false]
	var visited := [false, false]
	var inside_count := 0
	var outside_count := 0
	for world in route:
		var point := NorthCourses.stadium_plan(world / CourseRoute.WORLD_SCALE)
		if NorthCourses.STADIUM_BOWL.has_point(point):
			inside_count += 1
			sides[0] = sides[0] or (point.x > 36 and absf(point.y) < 27)
			sides[1] = sides[1] or (point.y < -68 and absf(point.x) < 17)
			sides[2] = sides[2] or (point.x < -36 and absf(point.y) < 27)
			sides[3] = sides[3] or (point.y > 55 and absf(point.x) < 30)
		else:
			outside_count += 1
		visited[0] = visited[0] or point.distance_to(NorthCourses.STADIUM_ENTRY) < 3.5
		visited[1] = visited[1] or point.distance_to(NorthCourses.STADIUM_EXIT) < 3.5
	check(sides.all(func(side): return side) and visited.all(func(gate): return gate)
		and inside_count > 80 and outside_count > 100,
		"One lap visits all four inside stands, separate gates, and a substantial outdoor section")


func check_grandstand(campus: Node3D, spectators: PackedVector3Array) -> void:
	var scale_factor := CourseRoute.WORLD_SCALE
	check(spectators.size() > 1000, "Keep a full stadium crowd outside the route")
	var route: PackedVector3Array = campus.route
	var widths: PackedFloat32Array = campus.route_widths
	for spectator in spectators:
		var plan := Vector2(spectator.x, spectator.z) * scale_factor
		for index in route.size():
			var next := (index + 1) % route.size()
			var a := Vector2(route[index].x, route[index].z)
			var b := Vector2(route[next].x, route[next].z)
			var closest := Geometry2D.get_closest_point_to_segment(plan, a, b)
			var radius := maxf(widths[index], widths[next]) + 0.50
			if plan.distance_squared_to(closest) < radius * radius:
				check(false, "Keep every grandstand spectator behind the lane rail")
				return


func check_surface(campus: Node3D) -> void:
	var space := campus.get_world_3d().direct_space_state
	var scale_factor := CourseRoute.WORLD_SCALE
	var data: Dictionary = campus._course_data
	for i in campus.route.size():
		var next: int = (i + 1) % campus.route.size()
		var at: Vector3 = campus.route[i].lerp(campus.route[next], 0.5)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, 1)
		var hit := space.intersect_ray(query)
		check(hit.has("position") and absf(hit.position.y - at.y) < 0.045,
			"Each course centerline matches its collision surface at %d" % i)
	check(is_equal_approx(data.widths[0] * scale_factor, campus.route_widths[0]),
		"World simulation and authored rails use the same width")


func drive_grid(campus: Node3D) -> Array[float]:
	var field := Node3D.new()
	root.add_child(field)
	var karts: Array[Kart] = []
	for i in range(Kart.RACE_GRID_SIZE):
		var kart := Kart.new()
		field.add_child(kart)
		kart.setup(campus.route, i, Color("#ffcc86"), true)
		kart.configure_course(campus.route_widths, campus.course_devices, -1, 0.0, campus.course_banks, campus.lane_boosts)
		kart.pickup_fractions = campus.pickup_fractions
		karts.append(kart)
	var completed: Array[float] = []
	for frame in 240 * 60:
		for kart in karts:
			if not kart.finished:
				kart.step(1.0 / 60.0, 0.0, 0.0, false, false, false)
				if kart.finished:
					completed.append(frame / 60.0)
		Kart.resolve_contacts(karts)
		if completed.size() == karts.size():
			break
	check(completed.size() == karts.size(), "Every kart finishes under the limit")
	field.free()
	return completed
