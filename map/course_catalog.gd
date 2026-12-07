extends RefCounted
## Assemble each authored course once and share its resolved samples between
## previews, road meshes, scenery, and the authoritative race route.

const CampusExtensions := preload("res://map/campus_extensions.gd")
const CourseFeatures := preload("res://map/course_features.gd")
const CourseRoute := preload("res://map/course_route.gd")
const FeaturedCourses := preload("res://map/interiors/featured_courses.gd")
const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const NewCourses := preload("res://map/new_courses.gd")
# Authored outdoor sections with room for six rows and a straight launch.
const CAMPUS_START_SAMPLES := [70, 147]
const CAMPUS_COURSE_COUNT := 2
# Lap fractions measured from the starting grid. Four handoffs per route, away
# from ramps, service crossings, and the tightest part of corners.
const BULLET_EXITS := [
	[0.165, 0.415, 0.655, 0.900], # Bell Tower Circuit
	[0.025, 0.270, 0.520, 0.780], # Union Run
	[0.000, 0.245, 0.495, 0.755], # Wabash Floodway
	[0.005, 0.255, 0.505, 0.755], # Foundry Shift
	[0.225, 0.500, 0.775, 0.995], # Observatory Ridge
	[0.240, 0.490, 0.740, 0.990], # Atrium Dash
	[0.155, 0.450, 0.700, 0.955], # Stewart Switchback
	[0.210, 0.450, 0.685, 0.945], # Union After Hours
]
const HIDDEN_COURSES := [CAMPUS_COURSE_COUNT]  # Wabash Floodway
const CAMPUS_PICKUP_FRACTIONS := [[0.18, 0.41, 0.77], [0.23, 0.48, 0.76]]
const UNION_TRANSIT_SPAN := Vector2i(94, 101)
const FEATURED_COURSE_START := InteriorRoutes.FEATURED_COURSE_START
# Segment ranges for the inside kerb, from turn-in through the opening of the exit.
const CORNER_SPANS := [
	[Vector3i(6, 16, -1), Vector3i(47, 66, -1), Vector3i(81, 92, -1),
		Vector3i(123, 145, -1), Vector3i(164, 174, -1), Vector3i(186, 196, 1),
		Vector3i(197, 206, -1)],
	[Vector3i(25, 35, -1), Vector3i(72, 82, -1), Vector3i(111, 122, -1),
		Vector3i(150, 169, -1)],
]

var _layout: Dictionary
var _campus_bases: Dictionary[int, Dictionary] = {}
var _courses: Dictionary[int, Dictionary] = {}
var _previews: Array = []


func _init(layout: Dictionary) -> void:
	_layout = layout


static func titles() -> Array[String]:
	var result: Array[String] = []
	result.assign(["Bell Tower Circuit", "Union Run"] + NewCourses.TITLES + FeaturedCourses.TITLES)
	return result


func course(index: int) -> Dictionary:
	if not _courses.has(index):
		var data: Dictionary
		if index >= FEATURED_COURSE_START:
			data = FeaturedCourses.make(index - FEATURED_COURSE_START, _campus_base(0), _campus_base(1))
		elif index >= CAMPUS_COURSE_COUNT:
			data = _regional_course(index - CAMPUS_COURSE_COUNT)
		else:
			data = _campus_base(index).duplicate()
		_resolve_profile(index, data)
		_courses[index] = data
	return _courses[index]


func previews() -> Array:
	if _previews.is_empty():
		for i in titles().size():
			var data := course(i)
			var points: PackedVector3Array = data.route
			var first: int = data.get("start_sample", 0)
			var outline := []
			for offset in points.size():
				var point := points[(first + offset) % points.size()]
				outline.append([point.x, point.z])
			_previews.append(outline)
	return _previews


static func _resolve_profile(index: int, data: Dictionary) -> void:
	var points: PackedVector3Array = data.route.duplicate()
	var widths: PackedFloat32Array = data.widths.duplicate()
	var banks := CourseRoute.bank_profile(points.size(), data.bank_spans)
	var width_gains := PackedFloat32Array()
	var rooms: Array[Rect2] = []
	for room: InteriorRoutes.Room in InteriorRoutes.ROOMS:
		if InteriorRoutes.active(index, room):
			var box: AABB = InteriorRoutes.ROOMS[room]
			rooms.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	for i in points.size():
		var width_gain := CourseRoute.ROAD_HALF_WIDTH_GAIN
		var point := Vector2(points[i].x, points[i].z)
		for room in rooms:
			var distance := point.distance_to(point.clamp(room.position, room.end))
			width_gain = minf(width_gain, lerpf(CourseRoute.INDOOR_HALF_WIDTH_GAIN,
				CourseRoute.ROAD_HALF_WIDTH_GAIN, smoothstep(0.0, 9.0, distance)))
		widths[i] += width_gain
		width_gains.append(width_gain)
		# Raise the centre enough to keep the low edge clear of the turf.
		points[i].y += tan(absf(banks[i])) * widths[i] * 1.10
	data.widths = widths
	data.route = points
	data.banks = banks
	data.sides = CourseRoute.road_sides(points)
	data.width_gains = width_gains


static func _regional_course(slot: int) -> Dictionary:
	var data := NewCourses.make(slot)
	var crossing: Vector2i = data.straights[[11, 9, 11][slot]]
	data.crossing = roundi(lerpf(crossing.x, crossing.y, 0.53))
	# Convert the first speed strip to an optional offset line.
	for device: Vector2i in data.devices:
		if device.y == CourseFeatures.Device.BOOST:
			data.lane_boosts[device.x] = Vector2(-1.9 if slot == 1 else 1.9, 0.87)
			break
	return data


func _campus_base(index: int) -> Dictionary:
	if not _campus_bases.has(index):
		_campus_bases[index] = _campus_course(index)
	return _campus_bases[index]


func _campus_course(index: int) -> Dictionary:
	var original := PackedVector3Array()
	for point: Array in _layout["routes"][index]:
		original.append(Vector3(float(point[0]), 0.0, float(point[1])))
	InteriorRoutes.reroute(index, original)
	var points := CampusExtensions.extend(index, original)
	var old_widths := CourseFeatures.apply(index, original)
	InteriorRoutes.grade(index, original)
	var widths := PackedFloat32Array()
	widths.resize(points.size())
	var splice: Vector2i = CampusExtensions.SPLICES[index]
	for i in original.size():
		if i > splice.x and i < splice.y:
			continue
		var next := CampusExtensions.remap(index, i)
		points[next] = original[i]
		widths[next] = old_widths[i]
	var last := CampusExtensions.remap(index, splice.y)
	var elevations: Array = CampusExtensions.ELEVATIONS[index].duplicate()
	var widened: Array = CampusExtensions.WIDTHS[index].duplicate()
	elevations[0] = Vector2(splice.x, original[splice.x].y)
	elevations[-1] = Vector2(last, original[splice.y].y)
	widened[0] = Vector2(splice.x, old_widths[splice.x])
	widened[-1] = Vector2(last, old_widths[splice.y])
	var distances := CourseRoute.distances(points)
	for i in range(splice.x + 1, last):
		points[i].y = CourseFeatures._profile(elevations, i, distances, 0.0)
		widths[i] = CourseFeatures._profile(widened, i, distances, 4.75)

	var devices: Array[Vector2i] = []
	for device: Vector2i in CourseFeatures.DEVICES[index]:
		devices.append(Vector2i(CampusExtensions.remap(index, device.x), device.y))
	var lane: Vector2 = CampusExtensions.LANE_BOOST[index]
	devices.append(Vector2i(int(lane.x), CourseFeatures.Device.BOOST))
	devices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var flight_indices: Vector2i = CourseFeatures.FLIGHTS[index]
	var trench: Vector4i = CourseFeatures.UNDERPASSES[index]
	var grades: Array[Vector2i] = []
	for span: Vector2i in CourseFeatures.ROLLING_GRADES[index]:
		grades.append(Vector2i(CampusExtensions.remap(index, span.x), CampusExtensions.remap(index, span.y)))
	grades.append_array(CampusExtensions.GRADES[index])
	var corners: Array[Vector3i] = []
	for span: Vector3i in CORNER_SPANS[index]:
		if span.x >= splice.x and span.y < splice.y:
			continue
		corners.append(Vector3i(CampusExtensions.remap(index, span.x), CampusExtensions.remap(index, span.y), span.z))
	corners.append_array(CampusExtensions.CORNERS[index])
	corners.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x < b.x)
	return {"route": points, "widths": widths, "devices": devices,
		"flight": Vector2i(CampusExtensions.remap(index, flight_indices.x), CampusExtensions.remap(index, flight_indices.y)),
		"underpass": Vector4i(CampusExtensions.remap(index, trench.x), CampusExtensions.remap(index, trench.y),
			CampusExtensions.remap(index, trench.z), CampusExtensions.remap(index, trench.w)),
		"rolling_grades": grades, "corner_spans": corners, "bank_spans": CampusExtensions.BANKS[index],
		"start_sample": CAMPUS_START_SAMPLES[index],
		"lane_boosts": {int(lane.x): Vector2(lane.y, 0.9)}, "pickup_fractions": CAMPUS_PICKUP_FRACTIONS[index],
		"crossing": [106, 181][index],
		"traffic_span": UNION_TRANSIT_SPAN if index == 1 else Vector2i(-1, -1),
		"tunnel_name": "STEAM SERVICE TUNNEL" if index == 0 else "UNION UNDERPASS"}
