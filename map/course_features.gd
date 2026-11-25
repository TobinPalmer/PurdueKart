extends RefCounted
## Course samples keep the authored campus centerline. Heights and widths are
## applied in metres to the same samples so the roads and karts share a profile.

enum Device { BOOST, BOUNCE, GLIDER, HILL }

const FLIGHTS := [Vector2i(21, 32), Vector2i(51, 61)]
# Bell's first station is beyond the longest boosted jump from its bounce pad.
const PICKUP_FRACTIONS := [[0.315, 0.65], [0.28, 0.65]]
# First descent sample, first roof sample, last roof sample, top of ascent.
const UNDERPASSES := [Vector4i(96, 102, 110, 116), Vector4i(5, 10, 19, 25)]
const ROLLING_GRADES := [
	[Vector2i(147, 163), Vector2i(174, 185)],
	[Vector2i(35, 43), Vector2i(122, 132)],
]
const DEVICES := [
	[Vector2i(21, Device.GLIDER), Vector2i(39, Device.BOUNCE),
		Vector2i(70, Device.HILL), Vector2i(105, Device.BOOST), Vector2i(179, Device.BOOST)],
	[Vector2i(13, Device.BOOST), Vector2i(33, Device.BOOST),
		Vector2i(51, Device.GLIDER), Vector2i(125, Device.BOUNCE), Vector2i(140, Device.HILL)],
]
const _HEIGHTS := [
	[Vector2(16, 0.0), Vector2(22, 3.9), Vector2(32, 1.35), Vector2(36, 0.0),
		Vector2(66, 0.0), Vector2(70, 2.3), Vector2(74, 0.0),
		Vector2(96, 0.0), Vector2(102, -5.8), Vector2(110, -5.8), Vector2(116, 0.0),
		Vector2(147, 0.0), Vector2(151, 1.65), Vector2(154, 2.35), Vector2(163, 0.0),
		Vector2(174, 0.0), Vector2(179, 1.6), Vector2(185, 0.0)],
	[Vector2(5, 0.0), Vector2(10, -5.8), Vector2(19, -5.8), Vector2(25, 0.0),
		Vector2(35, 0.0), Vector2(39, 1.45),
		Vector2(43, 0.0), Vector2(52, 3.85), Vector2(61, 1.2), Vector2(65, 0.0),
		Vector2(122, 0.0), Vector2(125, 2.35), Vector2(132, 0.0),
		Vector2(135, 0.0), Vector2(140, 2.2), Vector2(146, 0.0)],
]
const _WIDTHS := [
	[Vector2(0, 4.75), Vector2(16, 4.75), Vector2(21, 5.65), Vector2(32, 5.65),
		Vector2(40, 5.30), Vector2(47, 4.75), Vector2(96, 4.75), Vector2(102, 4.05),
		Vector2(110, 4.05), Vector2(119, 4.75), Vector2(128, 3.95), Vector2(139, 3.95),
		Vector2(149, 4.85), Vector2(158, 5.25), Vector2(170, 4.45), Vector2(180, 4.20),
		Vector2(189, 3.95), Vector2(196, 3.95), Vector2(207, 4.75)],
	[Vector2(0, 4.75), Vector2(4, 4.75), Vector2(10, 4.10), Vector2(19, 4.10),
		Vector2(27, 4.75), Vector2(39, 4.75), Vector2(52, 5.60), Vector2(61, 5.60),
		Vector2(66, 4.75), Vector2(74, 4.35), Vector2(81, 3.95), Vector2(90, 4.75),
		Vector2(111, 4.75), Vector2(116, 4.10), Vector2(122, 4.25), Vector2(129, 4.75),
		Vector2(139, 5.35), Vector2(148, 4.75), Vector2(159, 3.95), Vector2(167, 4.15),
		Vector2(178, 4.75)],
]


static func apply(course: int, route: PackedVector3Array) -> PackedFloat32Array:
	var distances := PackedFloat32Array([0.0])
	for index in range(1, route.size()):
		distances.append(distances[-1] + route[index - 1].distance_to(route[index]))
	var widths := PackedFloat32Array()
	for index in route.size():
		var point := route[index]
		point.y = _profile(_HEIGHTS[course], index, distances, 0.0)
		route[index] = point
		widths.append(_profile(_WIDTHS[course], index, distances, 4.75))
	return widths


static func devices(course: int) -> Array[Vector2i]:
	var entries: Array[Vector2i] = []
	entries.assign(DEVICES[course])
	return entries


static func gap_at(course: int, segment: int) -> bool:
	var flight: Vector2i = FLIGHTS[course]
	return segment > flight.x and segment < flight.y


static func _profile(keys: Array, index: int, distances: PackedFloat32Array, fallback: float) -> float:
	if index < int(keys[0].x) or index > int(keys[-1].x):
		return fallback
	for i in range(1, keys.size()):
		var end: Vector2 = keys[i]
		if index > int(end.x):
			continue
		var start: Vector2 = keys[i - 1]
		var at := distances[index]
		var blend := smoothstep(distances[int(start.x)], distances[int(end.x)], at)
		return lerpf(start.y, end.y, blend)
	return fallback
