extends RefCounted
## Three independently authored off-campus circuits. Each is built from a closed
## sequence of tangent straights and rounded bends, sampled by the shared road builder.

const Scenery := preload("res://map/new_course_scenery.gd")
const TITLES := ["Wabash Floodway", "Foundry Shift", "Observatory Ridge"]
const WABASH_SERVICE_LINE := Vector3i(43, 48, 52)
const WABASH_SERVICE_LANE := Vector2(3.0, 0.65)
const _ORIGIN := Vector2(925.0, -50.0)
const _SAMPLE_STEP := 4.5
const _MIN_APEX_RADIUS := 33.0
const _WABASH_FINAL_RADIUS := 39.0
const _KNOTS := [
	[Vector2(0, 0), Vector2(145, 0), Vector2(200, 35), Vector2(200, 155),
		Vector2(150, 195), Vector2(105, 150), Vector2(35, 150), Vector2(-10, 229),
		Vector2(-130, 229), Vector2(-191, 162), Vector2(-170, 90), Vector2(-115, 75),
		Vector2(-115, 0)],
	[Vector2(0, 0), Vector2(134, 0), Vector2(191, -52), Vector2(191, -135),
		Vector2(145, -187), Vector2(86, -187), Vector2(48, -115), Vector2(-70, -115),
		Vector2(-110, -185), Vector2(-232, -185), Vector2(-290, -124), Vector2(-274, -52),
		Vector2(-206, 20), Vector2(-139, 0)],
	[Vector2(0, 0), Vector2(151, 0), Vector2(206, 47), Vector2(221, 129),
		Vector2(146, 201), Vector2(72, 173), Vector2(51, 107), Vector2(-45, 97),
		Vector2(-86, 160), Vector2(-180, 185), Vector2(-228, 122), Vector2(-196, 53),
		Vector2(-142, 0)],
]
# Flight and tunnel locations are on long tangent sections. The four tunnel
# markers define the start of descent, roof entry, roof exit and top of ascent.
const _FLIGHT_STRAIGHT := [7, 6, 0]
const _TUNNEL_STRAIGHT := [2, 8, 12]
const _JUMP_STRAIGHTS := [Vector2i(10, 5), Vector2i(2, 11), Vector2i(9, 4)]
const _BOOST_STRAIGHTS := [[0, 2, 8, 11], [0, 4, 8, 12], [3, 6, 8, 11]]
const _BANK_CORNERS := [[3, 7, 9], [2, 5, 8, 12], [2, 4, 8, 10]]
const _GROUND := [Color("#465b3e"), Color("#55593f"), Color("#465448")]
const _TUNNEL := ["FLOOD CONTROL GALLERY", "CASTING TUNNEL", "INSTRUMENT SERVICE VAULT"]
const _PICKUPS := [
	[0.16, 0.38, 0.63, 0.78], [0.25, 0.37, 0.62, 0.88], [0.22, 0.43, 0.63, 0.82],
]


static func make(slot: int) -> Dictionary:
	var points: Array = _KNOTS[slot]
	var route := PackedVector3Array([_point(points[0])])
	var incoming := PackedVector2Array()
	var outgoing := PackedVector2Array()
	var arc_angles := PackedFloat32Array()
	for k in points.size():
		var previous: Vector2 = points[posmod(k - 1, points.size())]
		var here: Vector2 = points[k]
		var after: Vector2 = points[(k + 1) % points.size()]
		var trim := minf(31.0, minf(here.distance_to(previous), here.distance_to(after)) * 0.33) if k > 0 else 0.0
		var angle := (here - previous).angle_to(after - here)
		var half_angle := absf(angle) * 0.5
		var min_radius := _WABASH_FINAL_RADIUS if slot == 0 and k == points.size() - 1 else _MIN_APEX_RADIUS
		# A quadratic pinches in the middle. Replace tight ones with tangent arcs
		# and use more of each approach if the older trim cannot fit the radius.
		var use_arc := k > 0 and half_angle > 0.001 and trim * pow(cos(half_angle), 2.0) < min_radius * sin(half_angle)
		if use_arc:
			trim = maxf(trim, min_radius * tan(half_angle))
		incoming.append(here.move_toward(previous, trim))
		outgoing.append(here.move_toward(after, trim))
		arc_angles.append(angle if use_arc else 0.0)

	var straights: Array[Vector2i] = []
	var corners: Array[Vector3i] = []
	var bank_spans: Array[Vector3] = []
	var widened_corners: Array[Vector2i] = []
	for k in points.size():
		var next := (k + 1) % points.size()
		var first := route.size() - 1
		var straight_steps := maxi(1, ceili(outgoing[k].distance_to(incoming[next]) / _SAMPLE_STEP))
		for step in range(1, straight_steps + 1):
			if next == 0 and step == straight_steps:
				break
			route.append(_point(outgoing[k].lerp(incoming[next], float(step) / straight_steps)))
		straights.append(Vector2i(first, route.size() - 1))
		if next == 0:
			break
		var turn_in := route.size() - 1
		var knot: Vector2 = points[next]
		var angle := arc_angles[next]
		if angle != 0.0:
			_append_arc(route, incoming[next], knot, outgoing[next], angle)
			if next not in _BANK_CORNERS[slot]:
				widened_corners.append(Vector2i(turn_in, route.size() - 1))
		else:
			var steps := maxi(3, ceili((incoming[next].distance_to(knot) + outgoing[next].distance_to(knot)) / _SAMPLE_STEP))
			for step in range(1, steps + 1):
				var phase := float(step) / steps
				var left := incoming[next].lerp(knot, phase)
				var right := knot.lerp(outgoing[next], phase)
				route.append(_point(left.lerp(right, phase)))
		var side := int(signf((knot - incoming[next]).cross(outgoing[next] - knot)))
		if side != 0:
			corners.append(Vector3i(turn_in, route.size() - 2, side))
			if next in _BANK_CORNERS[slot]:
				bank_spans.append(Vector3(turn_in - 2, route.size(), side * [10.0, 12.0, 15.0][slot]))

	var flight_straight := straights[_FLIGHT_STRAIGHT[slot]]
	var flight := Vector2i(_sample(flight_straight, 0.30), _sample(flight_straight, 0.79))
	var tunnel_straight := straights[_TUNNEL_STRAIGHT[slot]]
	var tunnel := Vector4i(_sample(tunnel_straight, 0.03), _sample(tunnel_straight, 0.31),
		_sample(tunnel_straight, 0.65), _sample(tunnel_straight, 0.97))
	var jumps: Vector2i = _JUMP_STRAIGHTS[slot]
	var bounce_straight := straights[jumps.x]
	var hill_straight := straights[jumps.y]
	var bounce := _sample(bounce_straight, 0.40)
	var crest := _sample(hill_straight, 0.52)
	var grades: Array[Vector2i] = [Vector2i(hill_straight.x, hill_straight.y),
		Vector2i(bounce_straight.x, bounce_straight.y)]
	var widths := PackedFloat32Array()
	for i in route.size():
		widths.append([5.15, 4.75, 4.90][slot])
		var point := route[i]
		point.y = _envelope(i, flight_straight.x, flight.x + 1, flight.y, flight_straight.y,
			4.8 + slot * 1.4, 1.6)
		point.y += _envelope(i, tunnel.x, tunnel.y, tunnel.z, tunnel.w, -5.8, -5.8)
		point.y += _envelope(i, hill_straight.x, crest, crest + 1, hill_straight.y, 1.9 + slot * 0.45, 1.6)
		point.y += _envelope(i, bounce_straight.x, bounce, bounce + 1, bounce_straight.y, 1.6, 1.25)
		route[i] = point
		widths[i] += _envelope(i, flight_straight.x, flight.x, flight.y, flight_straight.y, 0.68, 0.68)
		widths[i] -= _envelope(i, tunnel.x, tunnel.y, tunnel.z, tunnel.w, 0.65, 0.65)
	for k in _BANK_CORNERS[slot]:
		var before := straights[k - 1].y
		var after := straights[k].x
		var peak := (before + after) / 2
		for i in range(before - 2, after + 2):
			widths[i] += _envelope(i, before - 2, peak, peak + 1, after + 2, 0.55, 0.55)
	for bend in widened_corners:
		for i in range(bend.x - 2, bend.y + 2):
			widths[i] += _envelope(i, bend.x - 2, bend.x + 2, bend.y - 2, bend.y + 2, 0.5, 0.5)

	var devices: Array[Vector2i] = [Vector2i(flight.x, 2), Vector2i(bounce, 1), Vector2i(crest, 3)]
	for k: int in _BOOST_STRAIGHTS[slot]:
		var fraction := 0.68 if k == 0 else 0.44
		devices.append(Vector2i(_sample(straights[k], fraction), 0))
	var lane_boosts := {}
	if slot == 0:
		devices.append(Vector2i(WABASH_SERVICE_LINE.y, 0))
		lane_boosts[WABASH_SERVICE_LINE.y] = WABASH_SERVICE_LANE
	elif slot == 2:
		# The narrow ridge-side ramp leaves a parallel ground line through the bend.
		var ramp := _sample(straights[3], 0.72)
		devices.append(Vector2i(ramp, 1))
		lane_boosts[ramp] = Vector2(-2.75, 0.95)
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var bounds := Rect2(Vector2(route[0].x, route[0].z), Vector2.ZERO)
	for point in route:
		bounds = bounds.expand(Vector2(point.x, point.z))
	return {"route": route, "widths": widths, "devices": devices, "flight": flight, "underpass": tunnel, "lane_boosts": lane_boosts,
		"rolling_grades": grades, "corner_spans": corners, "bank_spans": bank_spans,
		"pickup_fractions": _PICKUPS[slot], "ground_bounds": bounds.grow(185.0),
		"ground_color": _GROUND[slot], "tunnel_name": _TUNNEL[slot], "straights": straights,
		"arc_sample": _sample(straights[10], 0.56) if slot == 1 else -1,
		"survey_sample": _sample(straights[7], 0.60) if slot == 2 else -1}


static func decorate(slot: int, data: Dictionary, parent: Node3D) -> void:
	var scenery := Scenery.new()
	scenery.name = TITLES[slot] + " scenery"
	parent.add_child(scenery)
	scenery.build(slot, data)


static func _point(source: Vector2) -> Vector3:
	return Vector3(source.x + _ORIGIN.x, 0.0, source.y + _ORIGIN.y)


static func _append_arc(route: PackedVector3Array, entry: Vector2, knot: Vector2, exit: Vector2, angle: float) -> void:
	var tangent := entry.direction_to(knot)
	var radius := entry.distance_to(knot) / tan(absf(angle) * 0.5)
	var center := entry + Vector2(-tangent.y, tangent.x) * signf(angle) * radius
	var steps := maxi(4, ceili(absf(angle) * radius / _SAMPLE_STEP))
	for step in range(1, steps):
		route.append(_point(center + (entry - center).rotated(angle * float(step) / steps)))
	route.append(_point(exit))


static func _sample(span: Vector2i, fraction: float) -> int:
	return roundi(lerpf(span.x, span.y, fraction))


static func _envelope(index: int, start: int, first: int, last: int, end: int, high: float, low: float) -> float:
	if index < start or index > end:
		return 0.0
	if index <= first:
		return high * smoothstep(float(start), float(first), float(index))
	if index <= last:
		return lerpf(high, low, smoothstep(float(first), float(last), float(index)))
	return low * (1.0 - smoothstep(float(last), float(end), float(index)))
