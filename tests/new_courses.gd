extends SceneTree
## Standalone layout, scenery, and full-field driving smoke for the three new courses.

const NewCourses := preload("res://map/new_courses.gd")
const Kart := preload("res://racing/kart.gd")
var failures := 0


func _initialize():
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		push_error(description)
		failures += 1


func run():
	for slot in 3:
		var scenery := Node3D.new()
		root.add_child(scenery)
		var data := NewCourses.make(slot)
		NewCourses.decorate(slot, data, scenery)
		var batches := scenery.find_children("*", "MultiMeshInstance3D", true, false).size()
		check(batches > 6, "Expect themed scenery")
		var route: PackedVector3Array = data.route
		var widths: PackedFloat32Array = data.widths
		var distances := PackedFloat32Array([0.0])
		var minimum := INF
		var maximum := -INF
		var grade := 0.0
		var plan := PackedVector2Array()
		for i in route.size():
			var next := (i + 1) % route.size()
			var segment := route[i].distance_to(route[next])
			distances.append(distances[-1] + segment)
			plan.append(Vector2(route[i].x, route[i].z))
			minimum = minf(minimum, route[i].y)
			maximum = maxf(maximum, route[i].y)
			grade = maxf(grade, absf(route[next].y - route[i].y) / segment)
		check(widths.size() == route.size(), "Each road sample needs a width")
		check(distances[-1] > 1000.0, "New lap should be at least a kilometer")
		check(minimum <= -5.79 and maximum > 4.5 and grade < 0.46, "Course should use distinct but drivable vertical profiles")
		check(data.devices.size() == (7 if slot == 1 else 8) and data.bank_spans.size() >= 3, "Course should have varied racing features")
		if slot == 2:
			_check_jump_line(data)
		for i in plan.size():
			for j in range(i + 2, plan.size()):
				if i == 0 and j == plan.size() - 1:
					continue
				var intersection = Geometry2D.segment_intersects_segment(plan[i], plan[(i + 1) % plan.size()], plan[j], plan[(j + 1) % plan.size()])
				check(intersection == null, "New route centerline should not cross itself")
		var field := Node3D.new()
		root.add_child(field)
		var karts: Array[Kart] = []
		for i in 6:
			var kart := Kart.new()
			field.add_child(kart)
			kart.setup(route, i, Color("#ffcc86"), true)
			kart.configure_course(widths, data.devices, data.flight.y, 40.0, PackedFloat32Array(), data.lane_boosts)
			kart.pickup_fractions = data.pickup_fractions
			karts.append(kart)
		var glided := {}
		var hit_count := 0
		var completed := 0
		var snapshots: Array[float] = []
		for frame in 240 * 60:
			for kart in karts:
				if kart.finished:
					continue
				kart.step(1.0 / 60.0, 0.0, 0.0, false, false, false)
				if kart._gliding:
					glided[kart] = true
				hit_count += int(kart.wall_impact > 0.25)
				if kart.finished:
					completed += 1
					snapshots.append(frame / 60.0)
			Kart.resolve_contacts(karts)
			if completed == 6:
				break
		print("%s %dm/lap %d samples, %d scenery batches, grade %.0f%%, %d finished %s, %d gliders, %d severe hits" %
			[NewCourses.TITLES[slot], distances[-1], route.size(), batches, grade * 100.0, completed, snapshots, glided.size(), hit_count])
		check(completed == 6 and glided.size() == 6, "Every kart finishes under the limit and hits its glider")
		field.free()
		scenery.free()
	quit(int(failures > 0))


func _check_jump_line(data: Dictionary) -> void:
	var kart := Kart.new()
	root.add_child(kart)
	var segment := -1
	for device: Vector2i in data.devices:
		if device.y == Kart.CourseDevice.BOUNCE and data.lane_boosts.has(device.x):
			segment = device.x
			break
	check(segment >= 0, "The ridge has an optional side ramp")
	if segment >= 0:
		var lane: Vector2 = data.lane_boosts[segment]
		for use_ramp: bool in [false, true]:
			kart.setup(data.route, 0, Color.WHITE, false)
			kart.configure_course(data.widths, data.devices, data.flight.y, 40.0, PackedFloat32Array(), data.lane_boosts)
			kart.progress = kart._device_distance(segment) - 1.2
			kart._place_on_route(kart.progress, -lane.x if use_ramp else 0.0)
			kart.speed = Kart.TOP_SPEED
			for tick in 6:
				kart.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
			check(kart._airborne() == use_ramp, "Only the marked ridge-side line triggers the optional ramp")
	kart.free()
