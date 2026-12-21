extends RefCounted
## Boilermaker Cup circuits follow real campus streets past the finished
## PurdueMap buildings. Every table stores plan positions in authored metres, so
## each feature resolves to the nearest sample of the 3 m featured spacing.

const CourseFeatures := preload("res://map/course_features.gd")
const CourseRoute := preload("res://map/course_route.gd")
const FeaturedCourses := preload("res://map/interiors/featured_courses.gd")

const TITLES := ["Skywalk Sprint"]
const TUNNEL_NAMES := ["UNIVERSITY STREET UNDERPASS"]
const HALF_WIDTH := 4.75
const UNDERPASS_DEPTH := -5.8
const GLIDER_PEAK := 3.9
const GLIDER_LANDING := 1.35
const _STARTS := [Vector2(-112.0, -288.0)]
# Each guide stores x, z and heading in degrees (+x is zero). Skywalk Sprint
# runs west on Stadium Avenue, down the west streets, east on Third Street,
# north beside Heine Pharmacy, back across the Engineering Mall, through the
# Physics skywalk passage, and up the diagonal past Wang Hall.
const _GUIDES := [
	[Vector3(-212.284, -289.947, -179.098), Vector3(-234.630, -267.866, 89.782),
		Vector3(-234.572, -252.654, 89.782), Vector3(-241.806, -229.559, 125.0),
		Vector3(-262.516, -199.981, 125.0), Vector3(-269.750, -176.814, 89.680),
		Vector3(-269.242, -85.839, 89.680), Vector3(-248.848, -64.965, 1.653),
		Vector3(-191.135, -63.299, 1.653), Vector3(-168.5, -85.290, -90.0),
		Vector3(-168.5, -223.958, -90.0), Vector3(-161.727, -239.837, -43.8),
		Vector3(-145.579, -245.939, 2.4), Vector3(-129.998, -238.507, 48.6),
		Vector3(-29.055, -124.011, 48.6), Vector3(-4.490, -123.029, -44.019),
		Vector3(20.534, -147.211, -44.019), Vector3(27.228, -153.124, -38.9),
		Vector3(53.672, -174.462, -38.9), Vector3(55.971, -197.091, -129.5),
		Vector3(-10.707, -277.978, -129.5), Vector3(-29.604, -287.072, -179.098)],
]
# Half-width keys hold x, z and the authored half width. The trench and the
# skywalk passage narrow; the glider plaza and the Wang Hall diagonal open up.
const _WIDTHS := [
	[Vector3(-168.5, -94.1, 4.75), Vector3(-168.5, -126.6, 4.1), Vector3(-168.5, -153.1, 4.1),
		Vector3(-168.5, -191.5, 4.75), Vector3(-128.0, -236.3, 4.75), Vector3(-116.1, -222.8, 5.65),
		Vector3(-68.6, -168.9, 5.65), Vector3(-56.8, -155.4, 5.3), Vector3(-42.0, -138.6, 4.75),
		Vector3(3.717, -130.555, 4.4), Vector3(22.318, -148.906, 3.9), Vector3(51.766, -172.924, 3.9),
		Vector3(54.0, -200.0, 4.75), Vector3(30.0, -232.0, 5.1), Vector3(-20.0, -284.0, 5.0),
		Vector3(-60.0, -287.5, 4.75)],
]
# First descent sample, first roof sample, last roof sample, top of ascent.
const _UNDERPASSES := [
	[Vector2(-168.5, -94.1), Vector2(-168.5, -126.6), Vector2(-168.5, -153.1), Vector2(-168.5, -185.6)],
]
# Ramp foot, launch pad (the crest is one sample later), landing, and run-out.
const _GLIDERS := [
	[Vector2(-128.0, -236.3), Vector2(-110.2, -216.1), Vector2(-68.6, -168.9), Vector2(-56.8, -155.4)],
]
# Approach foot, crest with its trick pad, and far foot of the jump hill.
const _HILLS := [[Vector2(44.5, -211.0), Vector2(27.4, -231.8), Vector2(14.1, -247.9)]]
const _HILL_HEIGHTS := [2.2]
# Landscaped rises: start, finish, and crest height.
const _GRADES := [[[Vector2(-146.5, -288.9), Vector2(-200.3, -289.8), 1.5]]]
# Banked corners: turn-in, exit, and degrees.
const _BANKS := [
	[[Vector2(-168.3, -226.9), Vector2(-132.9, -239.7), 8.0],
		[Vector2(-269.2, -85.8), Vector2(-248.8, -65.0), 6.0]],
]
const _BOOSTS := [[Vector2(-168.5, -132.5), Vector2(50.3, -204.0)]]
const _BOUNCES := [[Vector2(-237.3, -64.6)]]
# Offset boost strips: x, z, and lateral offset to the driver's right.
const _LANE_BOOSTS := [Vector3(-269.7, -170.9, 1.6)]
const _CROSSINGS := [Vector2(-269.5, -138.7)]
const _PICKUPS := [[0.13, 0.36, 0.675, 0.885]]


static func make(slot: int) -> Dictionary:
	var guides := PackedVector3Array()
	var tangents := PackedVector3Array()
	for guide: Vector3 in _GUIDES[slot]:
		guides.append(Vector3(guide.x, 0.0, guide.y))
		var angle := deg_to_rad(guide.z)
		tangents.append(Vector3(cos(angle), 0.0, sin(angle)))
	var closed := FeaturedCourses._sample_loop(guides, tangents)
	var first := FeaturedCourses._nearest_segment(closed, _STARTS[slot])
	var route := closed.slice(first)
	route.append_array(closed.slice(0, first))
	var distances := CourseRoute.distances(route)

	var width_keys: Array[Vector2] = []
	for key: Vector3 in _WIDTHS[slot]:
		width_keys.append(Vector2(_nearest_sample(route, Vector2(key.x, key.y)), key.z))
	var widths := PackedFloat32Array()
	widths.resize(route.size())
	_apply_profile(widths, width_keys, distances, HALF_WIDTH)

	var trench := Vector4i(-1, -1, -1, -1)
	var trench_points: Array = _UNDERPASSES[slot]
	for corner in 4:
		trench[corner] = _nearest_sample(route, trench_points[corner])
	var glider: Array = _GLIDERS[slot]
	var launch := _nearest_sample(route, glider[1])
	var flight := Vector2i(launch, _nearest_sample(route, glider[2]))
	var hill: Array = _HILLS[slot]
	var hill_span := Vector2i(_nearest_sample(route, hill[0]), _nearest_sample(route, hill[2]))
	var crest := _nearest_sample(route, hill[1])
	var height_keys: Array[Vector2] = [
		Vector2(trench.x, 0.0), Vector2(trench.y, UNDERPASS_DEPTH),
		Vector2(trench.z, UNDERPASS_DEPTH), Vector2(trench.w, 0.0),
		Vector2(_nearest_sample(route, glider[0]), 0.0), Vector2(launch + 1, GLIDER_PEAK),
		Vector2(flight.y, GLIDER_LANDING), Vector2(_nearest_sample(route, glider[3]), 0.0),
		Vector2(hill_span.x, 0.0), Vector2(crest, _HILL_HEIGHTS[slot]), Vector2(hill_span.y, 0.0)]
	var heights := PackedFloat32Array()
	heights.resize(route.size())
	_apply_profile(heights, height_keys, distances, 0.0)
	for index in route.size():
		route[index].y = heights[index]

	var grades: Array[Vector2i] = []
	for grade: Array in _GRADES[slot]:
		grades.append(FeaturedCourses._raise_grade(route, grade[0], grade[1], grade[2]))
	# The trick crest keeps landscaped banks rather than a masonry deck.
	grades.append(hill_span)
	var banks: Array[Vector3] = []
	for bank: Array in _BANKS[slot]:
		FeaturedCourses._add_bank(banks, route, bank[0], bank[1], bank[2])

	var devices: Array[Vector2i] = [Vector2i(launch, CourseFeatures.Device.GLIDER),
		Vector2i(crest, CourseFeatures.Device.HILL)]
	for at: Vector2 in _BOOSTS[slot]:
		devices.append(Vector2i(_nearest_sample(route, at), CourseFeatures.Device.BOOST))
	for at: Vector2 in _BOUNCES[slot]:
		devices.append(Vector2i(_nearest_sample(route, at), CourseFeatures.Device.BOUNCE))
	var lane: Vector3 = _LANE_BOOSTS[slot]
	var lane_sample := _nearest_sample(route, Vector2(lane.x, lane.y))
	devices.append(Vector2i(lane_sample, CourseFeatures.Device.BOOST))
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return {"route": route, "widths": widths, "devices": devices, "flight": flight, "underpass": trench,
		"rolling_grades": grades, "corner_spans": FeaturedCourses._corners(route), "bank_spans": banks,
		"pickup_fractions": _PICKUPS[slot], "crossing": _nearest_sample(route, _CROSSINGS[slot]),
		"lane_boosts": {lane_sample: Vector2(lane.z, 0.9)}, "tunnel_name": TUNNEL_NAMES[slot]}


## Blend sorted (sample, value) keys along the lap like the campus profiles.
static func _apply_profile(values: PackedFloat32Array, keys: Array[Vector2], distances: PackedFloat32Array,
		fallback: float) -> void:
	keys.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for index in values.size():
		values[index] = CourseFeatures._profile(keys, index, distances, fallback)


static func _nearest_sample(route: PackedVector3Array, target: Vector2) -> int:
	var nearest := 0
	var best := INF
	for index in route.size():
		var distance := target.distance_squared_to(Vector2(route[index].x, route[index].z))
		if distance < best:
			best = distance
			nearest = index
	return nearest
