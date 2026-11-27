extends RefCounted
## Each new circuit keeps its building's tested portal alignment and has a
## separate outdoor return. Coordinates match the campus model in authored metres.

const Devices := preload("res://map/course_features.gd")
const TITLES := ["Atrium Dash", "Stewart Switchback", "Union After Hours"]
const _STEP := 3.0
const _HALF_WIDTHS := [4.55, 4.50, 4.55]
const _STARTS := [Vector2(65, 100), Vector2(35, 276.5), Vector2(88, 97)]
const _LANE_TARGETS := [Vector2(8, 4.5), Vector2(25, 190), Vector2(160.55, 183)]
const _SPEED_TARGETS := [
	[Vector2(52, 41), Vector2(57, 100)],
	[Vector2(35, 285)],
	[Vector2(160.55, 151), Vector2(80, 97)],
]
const _PICKUPS := [
	[0.22, 0.37, 0.54, 0.75], [0.25, 0.53, 0.70], [0.39, 0.54, 0.69, 0.89],
]
# Each return guide stores x, z and heading in degrees (+x is zero). The
# existing routes supply the indoor path and both approaches to the portals.
const _RETURN_GUIDES := [
	[Vector3(88.0, 40.8, 0), Vector3(117.6, 70.4, 90), Vector3(88.0, 100.0, 180),
		Vector3(25.0, 100.0, 180), Vector3(-4.0, 71.0, -90), Vector3(-4.0, 65.0, -90),
		Vector3(-15.0, 41.0, -135), Vector3(-49.0, 4.0, -164), Vector3(-62.0, -11.0, -90),
		Vector3(-40.0, -33.0, 0), Vector3(-18.0, -11.0, 90)],
	[Vector3(64.0, 243.0, 35), Vector3(78.0, 253.0, 48),
		Vector3(86.0, 272.0, 90), Vector3(86.0, 299.0, 90), Vector3(60.5, 324.5, 180),
		Vector3(35.0, 299.0, -90), Vector3(35.0, 254.0, -90),
		Vector3(31.5, 240.0, -119)],
	[Vector3(160.55, 124.0, -90), Vector3(133.55, 97.0, 180),
		Vector3(31.0, 97.0, 180), Vector3(4.0, 124.0, 90),
		Vector3(4.0, 211.0, 90), Vector3(31.0, 238.0, 0),
		Vector3(79.0, 243.0, 0), Vector3(135.55, 243.0, 0), Vector3(160.55, 218.0, -90)],
]


static func make(slot: int, bell: Dictionary, union: Dictionary) -> Dictionary:
	var source: PackedVector3Array = bell.route if slot == 0 else union.route
	var bounds: Vector2i = [Vector2i(4, 30), Vector2i(33, 47), Vector2i(91, 103)][slot]
	var guides := source.slice(bounds.x, bounds.y + 1)
	var tangents := PackedVector3Array()
	for index in range(bounds.x, bounds.y + 1):
		if slot == 0 and index >= 19:
			# Replace the legacy glider launch and landing grades with a
			# continuous outdoor rise beyond the atrium threshold.
			var point := guides[index - bounds.x]
			point.y = 0.0
			guides[index - bounds.x] = point
		var before := source[posmod(index - 1, source.size())].direction_to(source[index])
		var after := source[index].direction_to(source[index + 1])
		tangents.append(Vector3(before.x + after.x, 0, before.z + after.z).normalized())
	for guide: Vector3 in _RETURN_GUIDES[slot]:
		guides.append(Vector3(guide.x, 0.0, guide.y))
		var angle := deg_to_rad(guide.z)
		tangents.append(Vector3(cos(angle), 0.0, sin(angle)))

	var closed := _sample_loop(guides, tangents)
	var first := _nearest_segment(closed, _STARTS[slot])
	var route := closed.slice(first)
	route.append_array(closed.slice(0, first))
	var widths := PackedFloat32Array()
	widths.resize(route.size())
	widths.fill(_HALF_WIDTHS[slot])
	if slot == 0:
		for index in route.size():
			var point := route[index]
			# Squeeze gently between the Bell Tower and the atrium wall.
			var approach := (1.0 - smoothstep(0.0, 9.0, absf(point.x + 12.35)))
			widths[index] -= 0.27 * approach * (1.0 - smoothstep(-10.0, 3.5, point.z))
	var devices: Array[Vector2i] = []
	for target: Vector2 in _SPEED_TARGETS[slot]:
		devices.append(Vector2i(_nearest_segment(route, target), Devices.Device.BOOST))
	var grades: Array[Vector2i] = []
	var banks: Array[Vector3] = []
	if slot == 0:
		grades.append(_raise_grade(route, Vector2(49, 41), Vector2(97, 41), 1.35))
		_add_bank(banks, route, Vector2(94, 41), Vector2(115, 82), 7.0)
	elif slot == 1:
		_add_bank(banks, route, Vector2(84, 308), Vector2(37, 308), 7.0)
	else:
		_add_bank(banks, route, Vector2(12, 105), Vector2(4, 132), 8.0)
		grades.append(_raise_grade(route, Vector2(80, 243), Vector2(119, 243), 1.05))
		devices.append(Vector2i(_nearest_segment(route, Vector2(101, 243)), Devices.Device.HILL))
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return {"route": route, "widths": widths, "devices": devices,
		"flight": Vector2i(-1, -1), "underpass": Vector4i(-1, -1, -1, -1),
		"rolling_grades": grades, "corner_spans": _corners(route), "bank_spans": banks,
		"pickup_fractions": _PICKUPS[slot], "crossing": -1,
		"dynamic_sample": _nearest_segment(route, _LANE_TARGETS[slot])}


static func _sample_loop(guides: PackedVector3Array, tangents: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for index in guides.size():
		var next := (index + 1) % guides.size()
		var start := guides[index]
		var finish := guides[next]
		var distance := start.distance_to(finish)
		var turn := tangents[index].angle_to(tangents[next])
		# Match the handles of a cubic circular arc when the guide tangents
		# describe a constant-radius turn. Straight spans keep their usual third.
		var arc_weight := cos(turn * 0.25)
		var reach := distance / (3.0 * arc_weight * arc_weight)
		var steps := maxi(1, ceili(distance / _STEP))
		for step in steps:
			var phase := float(step) / steps
			var point := start.bezier_interpolate(start + tangents[index] * reach,
				finish - tangents[next] * reach, finish, phase)
			point.y = lerpf(start.y, finish.y, smoothstep(0.0, 1.0, phase))
			result.append(point)
	return result


static func _nearest_segment(route: PackedVector3Array, target: Vector2) -> int:
	var nearest := 0
	var best := INF
	for index in route.size() - 1:
		var middle := route[index].lerp(route[index + 1], 0.5)
		var distance := target.distance_squared_to(Vector2(middle.x, middle.z))
		if distance < best:
			best = distance
			nearest = index
	return nearest


static func _corners(route: PackedVector3Array) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	var start := 0
	var side := 0
	for index in range(1, route.size()):
		var turn := _turn_at(route, index)
		var direction := int(signf(turn)) if absf(turn) >= deg_to_rad(4.0) and index < route.size() - 1 else 0
		if direction != side:
			if side != 0:
				result.append(Vector3i(start, index - 1, side))
			start = index
			side = direction
	return result


static func _turn_at(route: PackedVector3Array, index: int) -> float:
	var before := route[index] - route[posmod(index - 1, route.size())]
	var after := route[(index + 1) % route.size()] - route[index]
	return Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))


static func _add_bank(banks: Array[Vector3], route: PackedVector3Array, start: Vector2, finish: Vector2,
		degrees: float) -> void:
	var first := _nearest_segment(route, start)
	var last := _nearest_segment(route, finish)
	var side := signf(_turn_at(route, (first + last) / 2))
	banks.append(Vector3(first, last, side * degrees))


static func _raise_grade(route: PackedVector3Array, start: Vector2, finish: Vector2, height: float) -> Vector2i:
	var first := _nearest_segment(route, start)
	var last := _nearest_segment(route, finish)
	var distances := PackedFloat32Array([0.0])
	for index in range(first + 1, last + 1):
		distances.append(distances[-1] + route[index - 1].distance_to(route[index]))
	for index in range(first, last + 1):
		var phase := distances[index - first] / distances[-1]
		route[index].y += height * pow(sin(PI * phase), 2.0)
	return Vector2i(first, last)
