extends RefCounted
## Coordinates are in the same authored metres as the campus routes and buildings.

enum Room { NONE, WALC, STEWART, UNION }

const FEATURED_COURSE_START := 5

const ROOMS := {
	Room.WALC: AABB(Vector3(-8.8, -0.2, -3.85), Vector3(50.9, 6.4, 35.6)),
	Room.STEWART: AABB(Vector3(10.9, -0.2, 147.9), Vector3(65.2, 5.6, 56.3)),
	Room.UNION: AABB(Vector3(149.6, -0.12, 141.7), Vector3(21.9, 5.34, 72.6)),
}
const LANDMARKS := {"walc": Room.WALC, "stewart_center": Room.STEWART, "purdue_memorial_union": Room.UNION}

const _WALC_GUIDES := [
	Vector3(-12.35, -7.5, 90), Vector3(-4.5, 4.5, 0), Vector3(17.0, 4.5, 0),
	Vector3(30.5, 15.5, 90), Vector3(30.5, 28.0, 90), Vector3(34.0, 36.8, 38),
]
const _STEWART_GUIDES := [
	Vector3(0.0, 240.0, 64), Vector3(14.0, 241.0, -12), Vector3(25.0, 216.0, -90),
	Vector3(25.0, 190.0, -90), Vector3(29.0, 167.0, -44),
	Vector3(40.0, 162.0, 0), Vector3(51.0, 168.0, 51),
	Vector3(56.0, 186.0, 90), Vector3(56.0, 224.0, 90),
]


static func room_at(course: int, point: Vector3) -> Room:
	for room: Room in ROOMS:
		var box: AABB = ROOMS[room]
		if active(course, room) and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).has_point(Vector2(point.x, point.z)):
			return room
	return Room.NONE


static func active(course: int, room: Room) -> bool:
	match room:
		Room.WALC:
			return course == 0 or course == FEATURED_COURSE_START
		Room.STEWART:
			return course == 1 or course == FEATURED_COURSE_START + 1
		Room.UNION:
			return course == 1 or course == FEATURED_COURSE_START + 2
		_:
			return false


static func reroute(course: int, route: PackedVector3Array) -> void:
	if course == 0:
		_replace(route, 0, 21, _WALC_GUIDES)
	else:
		_replace(route, 26, 50, _STEWART_GUIDES)


static func grade(course: int, route: PackedVector3Array) -> void:
	# Keep each indoor deck level with its threshold. Preserve the existing
	# runway to the Bell glider and the Union flight after the Stewart exit.
	if course == 0:
		for index in range(0, 21):
			var p := route[index]
			p.y = lerpf(0.11, p.y, smoothstep(31.6, 40.95, p.z)) * smoothstep(-19.0, -6.0, p.z)
			route[index] = p
	else:
		for index in range(27, 50):
			var p := route[index]
			p.y = 0.11 * (1.0 - smoothstep(209.0, 231.0, p.z))
			route[index] = p


static func _replace(route: PackedVector3Array, first: int, last: int, interior: Array) -> void:
	var enter := route[first] - route[posmod(first - 1, route.size())]
	var exit := route[(last + 1) % route.size()] - route[last]
	var guides := [Vector3(route[first].x, route[first].z, rad_to_deg(atan2(enter.z, enter.x)))]
	guides.append_array(interior)
	guides.append(Vector3(route[last].x, route[last].z, rad_to_deg(atan2(exit.z, exit.x))))
	var dense := PackedVector3Array([route[first]])
	var lengths := PackedFloat32Array([0.0])
	for i in guides.size() - 1:
		var start: Vector3 = guides[i]
		var finish: Vector3 = guides[i + 1]
		var a := Vector3(start.x, 0, start.y)
		var b := Vector3(finish.x, 0, finish.y)
		var reach := a.distance_to(b) / 3.0
		var heading_a := deg_to_rad(start.z)
		var heading_b := deg_to_rad(finish.z)
		var handle_a := a + Vector3(cos(heading_a), 0, sin(heading_a)) * reach
		var handle_b := b - Vector3(cos(heading_b), 0, sin(heading_b)) * reach
		for step in range(1, 33):
			var next := a.bezier_interpolate(handle_a, handle_b, b, step / 32.0)
			lengths.append(lengths[-1] + dense[-1].distance_to(next))
			dense.append(next)
	var cursor := 0
	for i in range(first + 1, last):
		var distance := lengths[-1] * float(i - first) / (last - first)
		while lengths[cursor + 1] < distance:
			cursor += 1
		route[i] = dense[cursor].lerp(dense[cursor + 1], inverse_lerp(lengths[cursor], lengths[cursor + 1], distance))
