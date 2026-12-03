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

# Widened race platforms are carried by the two residence wings.
const WILEY_ROOFS := [
	Rect2(-372.1, -263.5, 20.2, 66.2), # East Tarkington wing
	Rect2(-422.1, -184.5, 20.2, 66.2), # West Wiley wing
]
const _WILEY_GUIDES := [
	# Martin Jischke Drive, between Rankin and the residence entrances.
	Vector4(-433, -205, 0.14, -84), Vector4(-432.5, -226, 0.14, -89),
	Vector4(-429, -250, 0.14, -95), Vector4(-434, -273, 3.10, -77),
	# Banked switchback onto the east wing of Tarkington.
	Vector4(-417, -292, 7.70, -30), Vector4(-390, -297, 11.25, 4),
	Vector4(-367, -285, 11.25, 51), Vector4(-362, -264, 11.25, 84),
	Vector4(-360.5, -246, 11.25, 95), Vector4(-364, -229, 11.25, 111),
	# The elevated courtyard crossing leads to the opposite Wiley wing.
	Vector4(-374, -212, 11.25, 131), Vector4(-393, -199, 11.25, 145),
	Vector4(-408, -184, 11.25, 112), Vector4(-413, -166, 11.25, 89),
	Vector4(-409.5, -149, 11.25, 79), Vector4(-409, -133, 11.25, 100),
	Vector4(-416, -119, 11.25, 125), Vector4(-434, -104, 8.65, 150),
	# Step down into the dining plaza and the front lawn stage.
	Vector4(-455, -91, 5.80, 161), Vector4(-479, -89, 2.40, -154),
	Vector4(-491, -111, 0.14, -86), Vector4(-477, -140, 0.14, -38),
	Vector4(-453, -149, 0.14, -23), Vector4(-437.3, -174, 0.14, -80),
]
const _STADIUM_GUIDES := [
	# The grid runs straight into a sweep through the west tailgate lots.
	Vector4(-87, 28, 0.14, -90), Vector4(-88, 14, 0.14, -98),
	Vector4(-90.65, -2, 0.14, -100), Vector4(-92, -15, 0.14, -85),
	Vector4(-86, -35, 0.14, -69),
	Vector4(-84, -52, 0.14, -90), Vector4(-86, -72, 0.14, -73),
	# A rise behind the scoreboard feeds into the ticket plaza and east walk.
	Vector4(-72, -103, 0.14, -43), Vector4(-39, -116, 1.26, -6),
	Vector4(-13, -119, 0.35, 2), Vector4(11, -115, 0.14, 17),
	Vector4(34, -111, 0.14, 2), Vector4(56, -110, 0.14, 9),
	Vector4(75, -101, 0.14, 45), Vector4(88, -76, 0.14, 80),
	Vector4(91, -54, 0.14, 86), Vector4(86, -29, 0.14, 105),
	Vector4(86, -10, 0.14, 70), Vector4(92, 15, 0.14, 92),
	Vector4(85, 35, 0.14, 100), Vector4(89, 51, 0.14, 79),
	Vector4(88, 67, 0.14, 109),
	Vector4(71, 94, 0.14, 134), Vector4(36, 109, 0.14, 180),
	Vector4(19, 100, 0.75, -134), Vector4(13.5, 81, 2.35, -90),
	# The seating ring winds between the lower rows and the main concourse.
	Vector4(16, 61, 3.65, -24), Vector4(33, 58, 3.65, -30),
	Vector4(43, 34, 3.65, -90), Vector4(42, 16, 3.65, -104),
	Vector4(39, 0, 3.65, -90), Vector4(44, -20, 3.65, -76),
	Vector4(46, -39, 3.65, -90), Vector4(43, -47, 3.65, -114),
	Vector4(34, -65, 3.65, -135), Vector4(17, -73, 3.65, 180),
	Vector4(-17, -73, 3.65, 180), Vector4(-34, -65, 3.65, 135),
	Vector4(-43, -47, 3.65, 90), Vector4(-46, -30, 3.65, 90),
	Vector4(-43, -12, 3.65, 75), Vector4(-39, 7, 3.65, 90),
	Vector4(-42, 23, 3.65, 106), Vector4(-43, 34, 3.65, 89),
	Vector4(-33, 58, 3.65, 30), Vector4(-16, 61, 3.65, 24),
	Vector4(-13.5, 81, 2.35, 90), Vector4(-20, 101, 0.75, 128),
	Vector4(-44, 113, 0.14, 180), Vector4(-74, 98, 0.14, -134),
	Vector4(-89, 76, 0.14, -111), Vector4(-91.2, 58, 0.14, -80),
	Vector4(-88.4, 43, 0.14, -80),
]
const _PICKUPS := [[0.13, 0.34, 0.52, 0.69, 0.90], [0.19, 0.37, 0.59, 0.77, 0.91]]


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
		_add_bank(bank_spans, route, Vector2(-44, -48), Vector2(-46, -31), -7.0, true)
		_add_grade(rolling_grades, route, Vector2(32, 108), Vector2(33, 58), true)
		_add_grade(rolling_grades, route, Vector2(-33, 58), Vector2(-45, 113), true)
		_add_grade(rolling_grades, route, Vector2(-72, -103), Vector2(39, -116), true)
	else:
		_add_bank(bank_spans, route, Vector2(-434, -273), Vector2(-378, -295), 9.0, false)
		_add_bank(bank_spans, route, Vector2(-369, -285), Vector2(-362, -261), 8.0, false)
		_add_bank(bank_spans, route, Vector2(-397, -197), Vector2(-412, -176), -7.0, false)
		_add_bank(bank_spans, route, Vector2(-463, -88), Vector2(-489, -105), 11.0, false)

	var boost_locations := [Vector2(-88, -35), Vector2(78, -95), Vector2(46, -30), Vector2(-42, -8)] if stadium else [
		Vector2(-431, -253), Vector2(-409, -295), Vector2(-382, -206), Vector2(-465, -88)]
	var devices: Array[Vector2i] = []
	var lane_boosts := {}
	for index in boost_locations.size():
		var boost := _nearest_segment(route, boost_locations[index], stadium)
		devices.append(Vector2i(boost, CourseFeatures.Device.BOOST))
		# Both Wiley climb boosts span the road so any racing line can reach the roof.
		if stadium or index >= 2:
			lane_boosts[boost] = Vector2(-2.15 if index % 2 == 0 else 2.15, 1.0)
	var hill := Vector2(-51, -113) if stadium else Vector2(-367, -284)
	devices.append(Vector2i(_nearest_segment(route, hill, stadium), CourseFeatures.Device.HILL))
	if not stadium:
		devices.append(Vector2i(_nearest_segment(route, Vector2(-481, -92), false), CourseFeatures.Device.BOUNCE))
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return {
		"route": route, "widths": widths, "devices": devices,
		"flight": Vector2i(-1, -1), "underpass": Vector4i(-1, -1, -1, -1),
		"lane_boosts": lane_boosts, "rolling_grades": rolling_grades, "corner_spans": corner_spans,
		"bank_spans": bank_spans, "pickup_fractions": _PICKUPS[slot],
		"ground_bounds": Rect2(-585, -730, 1105, 1225) if stadium else Rect2(-615, -445, 1135, 940),
		"ground_color": Color("#46683d") if stadium else Color("#45683c"),
		"crossing": _nearest_segment(route, Vector2(92, 16) if stadium else Vector2(-466, -145), stadium),
		"dynamic_sample": _nearest_segment(route, Vector2(40, 13) if stadium else Vector2(-410, -147), stadium),
		"roof_sections": [] if stadium else WILEY_ROOFS,
		"viaduct_spans": [] if stadium else [Vector2i(
			_nearest_segment(route, Vector2(-429, -250), false),
			_nearest_segment(route, Vector2(-491, -111), false) + 1)],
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
