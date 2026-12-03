extends RefCounted
## Race routes in the north residential blocks and at Ross–Ade Stadium.
## Each guide stores its plan position, elevation, and planar driving heading.

const CourseFeatures := preload("res://map/course_features.gd")
const Scenery := preload("res://map/north_campus_scenery.gd")

const TITLES := ["Wiley Hall Block Party", "Ross–Ade Stadium"]
const WILEY := 0
const ROSS_ADE := 1
const STADIUM_ORIGIN := Vector2(-262.0, -520.0)
const STADIUM_ROTATION := -0.16
const STADIUM_BOWL := Rect2(-51.0, -83.0, 102.0, 165.0)
const STADIUM_ENTRY := Vector2(13.5, 82.0)
const STADIUM_EXIT := Vector2(-13.5, 82.0)
const _STEP := 3.5

const _WILEY_GUIDES := [
	# North up Martin Jischke Drive, past the Wiley and Tarkington dorms.
	Vector4(-433.5, -205, 0.14, -90), Vector4(-433.5, -264, 0.14, -90),
	Vector4(-425, -287, 0.14, -41), Vector4(-401, -294, 0.14, 0),
	Vector4(-371, -294, 0.14, 0), Vector4(-348, -284, 0.14, 55),
	# Tarkington Drive and the student organization booths.
	Vector4(-341, -260, 0.14, 90), Vector4(-341, -212, 1.56, 90),
	Vector4(-341, -172, 0.13, 90), Vector4(-341, -110, 0.13, 90),
	Vector4(-349, -87, 0.13, 135), Vector4(-372, -78, 0.13, 180),
	Vector4(-408, -78, 0.13, 180),
	# Wiley dining plaza, front lawn stage, and a wide arc toward the grid.
	Vector4(-444, -69, 0.13, 162), Vector4(-477, -76, 0.13, -135),
	Vector4(-491, -110, 1.15, -90), Vector4(-477, -140, 1.15, -38),
	Vector4(-453, -149, 0.45, -13), Vector4(-433.5, -178, 0.14, -90),
]
const _STADIUM_GUIDES := [
	# Tailgate straight, practice fields, and the exterior stadium walk.
	Vector4(-87, 28, 0.14, -90), Vector4(-87, -71, 0.14, -90),
	Vector4(-72, -103, 0.14, -43), Vector4(-39, -116, 1.26, 0),
	Vector4(39, -116, 0.14, 0), Vector4(75, -101, 0.14, 45),
	Vector4(89, -68, 0.14, 90), Vector4(88, 56, 0.14, 92),
	Vector4(71, 94, 0.14, 134), Vector4(36, 109, 0.14, 180),
	Vector4(19, 100, 0.75, -134), Vector4(13.5, 81, 2.35, -90),
	# On the seating ring, race the east, north, west, and both south stands.
	Vector4(16, 61, 3.65, -24), Vector4(33, 58, 3.65, -30),
	Vector4(43, 34, 3.65, -90), Vector4(43, -47, 3.65, -90),
	Vector4(34, -65, 3.65, -135), Vector4(17, -73, 3.65, 180),
	Vector4(-17, -73, 3.65, 180), Vector4(-34, -65, 3.65, 135),
	Vector4(-43, -47, 3.65, 90), Vector4(-43, 34, 3.65, 90),
	Vector4(-33, 58, 3.65, 30), Vector4(-16, 61, 3.65, 24),
	Vector4(-13.5, 81, 2.35, 90), Vector4(-20, 101, 0.75, 128),
	Vector4(-44, 113, 0.14, 180), Vector4(-74, 98, 0.14, -134),
	Vector4(-87, 63, 0.14, -90),
]
const _PICKUPS := [[0.19, 0.43, 0.61, 0.83], [0.19, 0.37, 0.59, 0.77, 0.91]]


static func stadium_point(point: Vector2) -> Vector2:
	return STADIUM_ORIGIN + point.rotated(STADIUM_ROTATION)


static func stadium_plan(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - STADIUM_ORIGIN).rotated(-STADIUM_ROTATION)


static func make(slot: int) -> Dictionary:
	var stadium := slot == ROSS_ADE
	var guides: Array = _STADIUM_GUIDES if stadium else _WILEY_GUIDES
	var route := _sample_route(guides, stadium)
	var widths := PackedFloat32Array()
	var corner_spans: Array[Vector3i] = []
	var bank_spans: Array[Vector3] = []
	var rolling_grades: Array[Vector2i] = []
	var corner_start := -1
	var corner_direction := 0
	for index in route.size():
		var previous := route[posmod(index - 1, route.size())]
		var next := route[(index + 1) % route.size()]
		var before := route[index] - previous
		var after := next - route[index]
		var angle := Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
		var turn := int(signf(angle)) if absf(angle) > 0.055 else 0
		if turn != corner_direction:
			if corner_start >= 0 and index - corner_start >= 3:
				corner_spans.append(Vector3i(corner_start, index - 1, corner_direction))
			corner_start = index if turn != 0 else -1
			corner_direction = turn
		var narrow := stadium and route[index].y > 3.0
		widths.append(4.68 if narrow else 5.15 + smoothstep(0.02, 0.13, absf(angle)) * 0.64)
	if stadium:
		_add_bank(bank_spans, route, Vector2(88, 64), Vector2(37, 108), 8.0, true)
		_add_bank(bank_spans, route, Vector2(36, -64), Vector2(8, -73), -9.0, true)
		_add_bank(bank_spans, route, Vector2(-41, -52), Vector2(-43, -26), -7.0, true)
		_add_grade(rolling_grades, route, Vector2(32, 108), Vector2(33, 58), true)
		_add_grade(rolling_grades, route, Vector2(-33, 58), Vector2(-45, 113), true)
		_add_grade(rolling_grades, route, Vector2(-72, -103), Vector2(39, -116), true)
	else:
		_add_bank(bank_spans, route, Vector2(-423, -289), Vector2(-380, -294), 9.0, false)
		_add_bank(bank_spans, route, Vector2(-343, -115), Vector2(-367, -79), 8.0, false)
		_add_bank(bank_spans, route, Vector2(-478, -77), Vector2(-484, -132), 11.0, false)
		_add_grade(rolling_grades, route, Vector2(-341, -265), Vector2(-341, -176), false)
		_add_grade(rolling_grades, route, Vector2(-471, -73), Vector2(-438, -148), false)

	var boost_locations := [Vector2(-87, -38), Vector2(78, -95), Vector2(43, -30), Vector2(-43, -6)] if stadium else [
		Vector2(-433.5, -245), Vector2(-341, -147), Vector2(-398, -78)]
	var devices: Array[Vector2i] = []
	var lane_boosts := {}
	for index in boost_locations.size():
		var boost := _nearest_segment(route, boost_locations[index], stadium)
		devices.append(Vector2i(boost, CourseFeatures.Device.BOOST))
		lane_boosts[boost] = Vector2(-2.15 if index % 2 == 0 else 2.15, 1.0)
	var hill := Vector2(-51, -113) if stadium else Vector2(-341, -219)
	devices.append(Vector2i(_nearest_segment(route, hill, stadium), CourseFeatures.Device.HILL))
	if not stadium:
		devices.append(Vector2i(_nearest_segment(route, Vector2(-490, -108), false), CourseFeatures.Device.BOUNCE))
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return {
		"route": route, "widths": widths, "devices": devices,
		"flight": Vector2i(-1, -1), "underpass": Vector4i(-1, -1, -1, -1),
		"lane_boosts": lane_boosts, "rolling_grades": rolling_grades, "corner_spans": corner_spans,
		"bank_spans": bank_spans, "pickup_fractions": _PICKUPS[slot],
		"ground_bounds": Rect2(-585, -730, 1105, 1225) if stadium else Rect2(-615, -445, 1135, 940),
		"ground_color": Color("#46683d") if stadium else Color("#45683c"),
		"crossing": _nearest_segment(route, Vector2(89, 16) if stadium else Vector2(-341, -237), stadium),
		"dynamic_sample": _nearest_segment(route, Vector2(43, 12) if stadium else Vector2(-341, -189), stadium),
	}


static func decorate(slot: int, data: Dictionary, parent: Node3D) -> Array[Rect2]:
	var scenery := Scenery.new()
	scenery.name = "North campus race festival"
	parent.add_child(scenery)
	return scenery.build(slot, data, STADIUM_ORIGIN, STADIUM_ROTATION)


static func _sample_route(guides: Array, stadium: bool) -> PackedVector3Array:
	var route := PackedVector3Array()
	for index in guides.size():
		var guide: Vector4 = guides[index]
		var end: Vector4 = guides[(index + 1) % guides.size()]
		var point := Vector2(guide.x, guide.y)
		var finish := Vector2(end.x, end.y)
		var out := Vector2.from_angle(deg_to_rad(guide.w))
		var into := Vector2.from_angle(deg_to_rad(end.w))
		var distance := point.distance_to(finish)
		var arc_weight := cos(out.angle_to(into) * 0.25)
		var reach := distance / (3.0 * arc_weight * arc_weight)
		var count := maxi(2, ceili(distance / _STEP))
		for sample in count:
			var weight := float(sample) / count
			var plan := point.bezier_interpolate(point + out * reach, finish - into * reach, finish, weight)
			if stadium:
				plan = stadium_point(plan)
			route.append(Vector3(plan.x, lerpf(guide.z, end.z, smoothstep(0.0, 1.0, weight)), plan.y))
	return route


static func _nearest_segment(route: PackedVector3Array, target: Vector2, stadium: bool) -> int:
	var point := stadium_point(target) if stadium else target
	var nearest := 0
	var best := INF
	for index in route.size() - 1:
		var middle := route[index].lerp(route[index + 1], 0.5)
		var distance := point.distance_squared_to(Vector2(middle.x, middle.z))
		if distance < best:
			best = distance
			nearest = index
	return nearest


static func _add_bank(spans: Array[Vector3], route: PackedVector3Array, first: Vector2,
		last: Vector2, degrees: float, stadium: bool) -> void:
	spans.append(Vector3(_nearest_segment(route, first, stadium), _nearest_segment(route, last, stadium), degrees))


static func _add_grade(spans: Array[Vector2i], route: PackedVector3Array, first: Vector2,
		last: Vector2, stadium: bool) -> void:
	spans.append(Vector2i(_nearest_segment(route, first, stadium), _nearest_segment(route, last, stadium)))
