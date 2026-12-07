extends RefCounted
## Dresses the underpass trench on Bell Tower Circuit and Union Run. Dressed
## stone pilasters stand on the barrier, coping and an iron railing finish the
## open walls, and posters or banners, lantern plates, festoons and portal piers
## break up the long masonry runs. Bell Tower Circuit adds twin steam pipes with
## valve wheels; Union Run hangs bronze plaques. Everything merges into four
## meshes with no lights or collision. Parts keep to the walls, outside the
## kart corridor and clear of the low tunnel camera rig: within the camera's
## height band nothing stands more than CAMERA_DEPTH off the wall.

const BAY := 5.0
const WALL_TOP := 0.10
const ROOF := -0.36
# The track barrier and its cap rise 0.74 m above the road at the wall foot.
const BARRIER := 0.75
const PILASTER := Vector2(0.52, 0.15)
# The tunnel camera rides 2.0-4.4 m over the road on the grades. Its probe keeps
# 0.28 m off the road edge, which sits 0.06 m inside the wall line.
const CAMERA_CEILING := 4.4
const CAMERA_DEPTH := 0.2
# The pipes hang above the camera, so they only run where the floor is level.
const PIPE_HEIGHTS: Array[float] = [-1.1, -0.74]
const PIPE_RADII: Array[float] = [0.11, 0.08]
const PIPE_INSET := 0.31
const RAIL_HEIGHT := 1.0
const POSTERS := [
	["#cfb991", "#1d1d1f", "#9c6b12"],
	["#2f6f73", "#ebd99f", "#e8a33d"],
	["#a4482b", "#f1e6c8", "#1d1d1f"],
	["#24324f", "#daaa00", "#ebd99f"],
	["#4c7a3a", "#f3ead0", "#cf8f2e"],
]
const BANNERS := [["#1d1d1f", "#cfb991"], ["#cfb991", "#1d1d1f"], ["#8e6f3e", "#ebd99f"]]
const PENNANTS := ["#daaa00", "#1d1d1f", "#ebd99f", "#f4f1e8"]
const FRAME := Color("#2b2a2e")
const IRON := Color("#24292b")
const ROPE := Color("#3a3530")
const VALVE := Color("#a8322a")
const BRONZE := Color("#8a6a3a")

var census := {"pilasters": 0, "posters": 0, "banners": 0, "lanterns": 0, "plaques": 0, "festoons": 0,
	"valves": 0, "railing_posts": 0}

var _campus
var _route: PackedVector3Array
var _widths: PackedFloat32Array
var _trench := Vector4i(-1, -1, -1, -1)
var _course := 0
var _stone: SurfaceTool
var _paint: SurfaceTool
var _metal: SurfaceTool
var _glow: SurfaceTool
var _used := {}


func build(campus, trench: Vector4i, course: int, stone: Material) -> Array[MeshInstance3D]:
	_campus = campus
	_route = campus.route
	_widths = campus.route_widths
	_trench = trench
	_course = course
	_stone = _begin()
	_paint = _begin()
	_metal = _begin()
	_glow = _begin()
	for sign_value: float in [-1.0, 1.0]:
		var wall := _wall(sign_value)
		var pipes := _pipe_span(wall) if course == 0 and sign_value > 0.0 else Vector2(-1.0, -1.0)
		_dress_wall(wall, pipes)
		_coping_and_railing(wall)
		if pipes.x >= 0.0:
			_steam_pipes(wall, pipes)
	_portals()
	var nodes: Array[MeshInstance3D] = []
	_attach(nodes, _stone, stone, "Underpass pilasters and coping")
	_attach(nodes, _paint, _paint_material(), "Underpass posters and ironwork")
	_attach(nodes, _metal, _metal_material(), "Underpass steam pipes")
	_attach(nodes, _glow, campus._material("Underpass lantern glass", Color("#ffd897"), 1.8), "Underpass lanterns")
	return nodes


func _begin() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _attach(nodes: Array[MeshInstance3D], surface: SurfaceTool, material: Material, label: String) -> void:
	if not _used.has(surface):
		return
	var node: MeshInstance3D = _campus._mesh_node(surface.commit(), material)
	node.name = label
	nodes.append(node)


func _paint_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "Underpass paint"
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.82
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _metal_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = "Underpass pipe jacket"
	material.albedo_color = Color("#a3a8a4")
	material.metallic = 0.25
	material.roughness = 0.5
	return material


# --- Wall frames --------------------------------------------------------------

# The retaining wall line on one side at road level, with the inward normal and
# the arc length along that wall.
func _wall(sign_value: float) -> Dictionary:
	var points := PackedVector3Array()
	var inward := PackedVector3Array()
	var arc := PackedFloat32Array()
	var total := 0.0
	for i in range(_trench.x, _trench.w + 1):
		var side: Vector3 = _campus._track_side(i)
		var flat := Vector3(side.x, 0.0, side.z)
		var point := _route[i] + flat * (_widths[i] + 0.06) * sign_value
		point.y = _route[i].y
		if not points.is_empty():
			var last := points[points.size() - 1]
			total += Vector2(point.x - last.x, point.z - last.z).length()
		points.append(point)
		inward.append(-flat.normalized() * sign_value)
		arc.append(total)
	return {"points": points, "inward": inward, "arc": arc, "length": total, "sign": sign_value}


func _at(wall: Dictionary, s: float) -> Dictionary:
	var arc: PackedFloat32Array = wall.arc
	var points: PackedVector3Array = wall.points
	var inwards: PackedVector3Array = wall.inward
	var k := clampi(arc.bsearch(s) - 1, 0, arc.size() - 2)
	var span := arc[k + 1] - arc[k]
	var t := clampf((s - arc[k]) / span, 0.0, 1.0) if span > 0.001 else 0.0
	var point := points[k].lerp(points[k + 1], t)
	var inward := inwards[k].lerp(inwards[k + 1], t).normalized()
	var along := (points[k + 1] - points[k]).slide(Vector3.UP)
	along = (along - inward * along.dot(inward)).normalized()
	var covered := _trench.x + k >= _trench.y and _trench.x + k < _trench.z
	return {"point": point, "inward": inward, "along": along, "floor": point.y, "covered": covered,
		"top": ROOF if covered else WALL_TOP}


func _anchor(frame: Dictionary, depth: float, height: float, offset := 0.0) -> Vector3:
	var point: Vector3 = frame.point
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	return Vector3(point.x, height, point.z) + inward * depth + along * offset


# --- Walls --------------------------------------------------------------------

func _dress_wall(wall: Dictionary, pipes: Vector2) -> void:
	var length: float = wall.length
	var count := int(length / BAY)
	if count < 1:
		return
	var offset := (length - float(count) * BAY) * 0.5
	var side := 1 if float(wall.sign) > 0.0 else 0
	for n in count + 1:
		var s := offset + float(n) * BAY
		var frame := _at(wall, s)
		var piped := s >= pipes.x and s <= pipes.y
		if float(frame.top) - float(frame.floor) - BARRIER >= 0.9:
			_pilaster(frame, n + side, piped)
		if n > 0:
			_bay(wall, s - BAY, s, n * 2 + side, pipes)


func _pilaster(frame: Dictionary, index: int, piped: bool) -> void:
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	var floor_y: float = frame.floor
	var base := floor_y + BARRIER
	var top: float = frame.top
	census.pilasters += 1
	# The shaft sinks 3 cm into the wall so curved runs leave no gap.
	_block(_stone, _anchor(frame, PILASTER.y * 0.5 - 0.03, (base + top) * 0.5), along, inward,
		Vector3(PILASTER.x, top - base, PILASTER.y + 0.06))
	_block(_stone, _anchor(frame, 0.085, base + 0.12), along, inward, Vector3(PILASTER.x + 0.12, 0.24, 0.2))
	_block(_stone, _anchor(frame, 0.085, top - 0.08), along, inward, Vector3(PILASTER.x + 0.14, 0.16, 0.2))
	if piped:
		# Pipe brackets: a strut on the pilaster face with an arm under each pipe.
		var low := PIPE_HEIGHTS[0] - PIPE_RADII[0] - 0.05
		var high := PIPE_HEIGHTS[1] + PIPE_RADII[1] + 0.08
		_block(_paint, _anchor(frame, PILASTER.y + 0.015, (low + high) * 0.5), along, inward,
			Vector3(0.08, high - low, 0.03), IRON)
		for p in 2:
			var reach := PIPE_INSET + PIPE_RADII[p] - PILASTER.y
			_block(_paint, _anchor(frame, PILASTER.y + reach * 0.5, PIPE_HEIGHTS[p] - PIPE_RADII[p] - 0.03),
				along, inward, Vector3(0.06, 0.05, reach), IRON)
	var lamp := minf(floor_y + 3.0, top - 0.7)
	var lamp_clear := lamp > base + 1.0 and (not piped or lamp + 0.35 < PIPE_HEIGHTS[0] - PIPE_RADII[0] - 0.1)
	if index % 2 == 0 and lamp_clear:
		_lantern(frame, lamp)
	elif _course == 1 and floor_y + 2.0 < top:
		census.plaques += 1
		_block(_paint, _anchor(frame, PILASTER.y + 0.015, floor_y + 1.7), along, inward,
			Vector3(0.36, 0.48, 0.03), BRONZE)
		_block(_paint, _anchor(frame, PILASTER.y + 0.035, floor_y + 1.7), along, inward,
			Vector3(0.28, 0.06, 0.012), Color("#d9c08a"))


# A slim lantern set into the pilaster face; it stands only 4 cm proud so the
# camera can pass it on the grades.
func _lantern(frame: Dictionary, height: float) -> void:
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	var face := PILASTER.y
	census.lanterns += 1
	_block(_paint, _anchor(frame, face + 0.012, height), along, inward, Vector3(0.24, 0.6, 0.024), IRON)
	_block(_glow, _anchor(frame, face + 0.03, height - 0.02), along, inward, Vector3(0.15, 0.44, 0.02))
	_block(_paint, _anchor(frame, face + 0.03, height + 0.25), along, inward, Vector3(0.28, 0.05, 0.02), IRON)
	_block(_paint, _anchor(frame, face + 0.03, height - 0.02), along, inward, Vector3(0.016, 0.44, 0.024), IRON)


func _bay(wall: Dictionary, left: float, right: float, index: int, pipes: Vector2) -> void:
	var middle := (left + right) * 0.5
	var frame := _at(wall, middle)
	var floor_y: float = frame.floor
	var top: float = frame.top
	var piped := right > pipes.x and left < pipes.y
	var festoon := not bool(frame.covered) and not piped and top - floor_y >= 2.6
	var ceiling := top - (1.25 if festoon else 0.4)
	if piped:
		ceiling = minf(ceiling, PIPE_HEIGHTS[0] - PIPE_RADII[0] - 0.2)
	if festoon:
		_festoon(wall, left, right, top, index)
	if piped and index % 3 == 1 and middle > pipes.x + 0.6 and middle < pipes.y - 0.6:
		_valve(frame)
	if (index * 7 + _course * 3) % 5 == 3:
		return
	if _course == 1:
		if floor_y + 3.6 < ceiling:
			_banners(frame, floor_y, index)
	elif floor_y + 3.07 < ceiling:
		_poster(frame, floor_y + 2.25, index)


func _poster(frame: Dictionary, height: float, index: int) -> void:
	var palette: Array = POSTERS[index % POSTERS.size()]
	var ground := Color(palette[0])
	var band := Color(palette[1])
	var accent := Color(palette[2])
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	census.posters += 1
	_block(_paint, _anchor(frame, 0.03, height), along, inward, Vector3(2.72, 1.6, 0.06), FRAME)
	_block(_paint, _anchor(frame, 0.068, height), along, inward, Vector3(2.52, 1.4, 0.016), ground)
	var art := func(u: float, v: float, w: float, h: float, color: Color) -> void:
		_block(_paint, _anchor(frame, 0.08, height + v, u), along, inward, Vector3(w, h, 0.012), color)
	match (index / 2) % 4:
		0:
			_disc(_anchor(frame, 0.08, height + 0.18), along, inward, 0.36, accent)
			art.call(0.0, -0.38, 2.52, 0.2, band)
			art.call(0.0, -0.58, 2.52, 0.06, accent)
		1:
			art.call(-0.66, -0.39, 0.42, 0.62, band)
			art.call(0.0, -0.21, 0.42, 0.98, band)
			art.call(0.66, -0.3, 0.42, 0.8, band)
			art.call(-0.92, 0.44, 0.26, 0.26, accent)
		2:
			art.call(-0.63, 0.0, 1.26, 1.4, band)
			_disc(_anchor(frame, 0.08, height + 0.15, 0.63), along, inward, 0.3, accent)
			art.call(0.63, -0.38, 0.9, 0.05, band)
		_:
			art.call(0.0, 0.56, 2.24, 0.06, band)
			art.call(0.0, -0.56, 2.24, 0.06, band)
			art.call(-1.09, 0.0, 0.06, 1.18, band)
			art.call(1.09, 0.0, 0.06, 1.18, band)
			art.call(0.0, 0.06, 0.52, 0.52, accent)
			art.call(0.0, -0.36, 1.4, 0.1, accent)


func _banners(frame: Dictionary, floor_y: float, index: int) -> void:
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	var rod := floor_y + 3.5
	for offset: float in [-0.75, 0.75]:
		var colors: Array = BANNERS[(index + int(offset > 0.0)) % BANNERS.size()]
		var field := Color(colors[0])
		var trim := Color(colors[1])
		census.banners += 1
		_block(_paint, _anchor(frame, 0.1, rod, offset), along, inward, Vector3(1.0, 0.04, 0.04), IRON)
		_block(_paint, _anchor(frame, 0.05, rod, offset), along, inward, Vector3(0.05, 0.05, 0.1), IRON)
		_block(_paint, _anchor(frame, 0.1, rod - 1.12, offset), along, inward, Vector3(0.84, 2.2, 0.02), field)
		_block(_paint, _anchor(frame, 0.112, rod - 0.42, offset), along, inward, Vector3(0.84, 0.12, 0.008), trim)
		_block(_paint, _anchor(frame, 0.112, rod - 1.86, offset), along, inward, Vector3(0.84, 0.08, 0.008), trim)
		_disc(_anchor(frame, 0.112, rod - 1.08, offset), along, inward, 0.22, trim)


func _festoon(wall: Dictionary, left: float, right: float, top: float, index: int) -> void:
	var path := PackedVector3Array()
	var steps := 8
	census.festoons += 1
	for k in steps + 1:
		var t := float(k) / float(steps)
		var frame := _at(wall, lerpf(left, right, t))
		path.append(_anchor(frame, CAMERA_DEPTH - 0.03, top - 0.3 - 0.45 * 4.0 * t * (1.0 - t)))
	_tube(_paint, path, 0.012, 4, ROPE)
	var span := right - left
	var count := int(span / 0.5)
	for k in range(1, count):
		var t := float(k) / float(count)
		var frame := _at(wall, lerpf(left, right, t))
		var along: Vector3 = frame.along
		var inward: Vector3 = frame.inward
		var hang := _anchor(frame, CAMERA_DEPTH - 0.025, top - 0.3 - 0.45 * 4.0 * t * (1.0 - t))
		var color := Color(PENNANTS[(k + index) % PENNANTS.size()])
		_tri(_paint, hang - along * 0.15, hang + along * 0.15, hang + Vector3.DOWN * 0.38, inward, color)


func _coping_and_railing(wall: Dictionary) -> void:
	var points: PackedVector3Array = wall.points
	var inwards: PackedVector3Array = wall.inward
	var arc: PackedFloat32Array = wall.arc
	var run := PackedFloat32Array()
	for k in points.size() - 1:
		var open := _trench.x + k < _trench.y or _trench.x + k >= _trench.z
		var depth := WALL_TOP - maxf(points[k].y, points[k + 1].y)
		if open and depth >= 0.9:
			var a := points[k]
			var b := points[k + 1]
			var inward := (inwards[k] + inwards[k + 1]).normalized()
			var along := (b - a).slide(Vector3.UP)
			var length := along.length()
			along = (along - inward * along.dot(inward)).normalized()
			var middle := Vector3((a.x + b.x) * 0.5, WALL_TOP + 0.07, (a.z + b.z) * 0.5) - inward * 0.1
			_block(_stone, middle, along, inward, Vector3(length + 0.06, 0.14, 0.36))
		if open and depth >= 1.4:
			if run.is_empty():
				run.append(arc[k])
			run.append(arc[k + 1])
		elif not run.is_empty():
			_railing(wall, run)
			run = PackedFloat32Array()
	if not run.is_empty():
		_railing(wall, run)


func _railing(wall: Dictionary, run: PackedFloat32Array) -> void:
	if run.size() < 2:
		return
	var start := run[0]
	var finish := run[run.size() - 1]
	var posts := maxi(1, ceili((finish - start) / 1.7))
	for k in posts + 1:
		var frame := _at(wall, lerpf(start, finish, float(k) / float(posts)))
		census.railing_posts += 1
		_block(_paint, _anchor(frame, -0.08, WALL_TOP + 0.14 + RAIL_HEIGHT * 0.5), frame.along, frame.inward,
			Vector3(0.05, RAIL_HEIGHT, 0.05), IRON)
	for rail: Vector2 in [Vector2(RAIL_HEIGHT + 0.12, 0.03), Vector2(0.62, 0.018)]:
		var path := PackedVector3Array()
		for s in run:
			path.append(_anchor(_at(wall, s), -0.08, WALL_TOP + rail.x))
		_tube(_paint, path, rail.y, 6, IRON)


# --- Bell Tower Circuit steam pipes ------------------------------------------

func _pipe_span(wall: Dictionary) -> Vector2:
	var points: PackedVector3Array = wall.points
	var arc: PackedFloat32Array = wall.arc
	var first := -1
	var last := -1
	for k in points.size():
		if points[k].y <= PIPE_HEIGHTS[0] - CAMERA_CEILING - 0.25:
			if first < 0:
				first = k
			last = k
	if first < 0 or arc[last] - arc[first] < 6.0:
		return Vector2(-1.0, -1.0)
	return Vector2(arc[first], arc[last])


func _steam_pipes(wall: Dictionary, span: Vector2) -> void:
	var arc: PackedFloat32Array = wall.arc
	for p in 2:
		var height := PIPE_HEIGHTS[p]
		var start := _at(wall, span.x)
		var finish := _at(wall, span.y)
		var path := PackedVector3Array()
		# Each run leaves the wall with a short elbow and returns into it.
		path.append(_anchor(start, -0.25, height))
		path.append(_anchor(start, PIPE_INSET - 0.14, height))
		path.append(_anchor(_at(wall, span.x + 0.14), PIPE_INSET, height))
		for s in arc:
			if s > span.x + 0.6 and s < span.y - 0.6:
				path.append(_anchor(_at(wall, s), PIPE_INSET, height))
		path.append(_anchor(_at(wall, span.y - 0.14), PIPE_INSET, height))
		path.append(_anchor(finish, PIPE_INSET - 0.14, height))
		path.append(_anchor(finish, -0.25, height))
		_tube(_metal, path, PIPE_RADII[p], 10, Color.WHITE)


func _valve(frame: Dictionary) -> void:
	var inward: Vector3 = frame.inward
	var along: Vector3 = frame.along
	var height := PIPE_HEIGHTS[0]
	var radius := PIPE_RADII[0]
	census.valves += 1
	_block(_metal, _anchor(frame, PIPE_INSET, height), along, inward, Vector3(0.3, 0.3, 0.3))
	_block(_paint, _anchor(frame, PIPE_INSET + radius + 0.1, height), along, inward, Vector3(0.05, 0.05, 0.16), IRON)
	var centre := _anchor(frame, PIPE_INSET + radius + 0.18, height)
	var ring := PackedVector3Array()
	for k in 12:
		var angle := TAU * float(k) / 12.0
		ring.append(centre + along * cos(angle) * 0.19 + Vector3.UP * sin(angle) * 0.19)
	_tube(_paint, ring, 0.022, 5, VALVE, true)
	_block(_paint, centre, along, inward, Vector3(0.38, 0.03, 0.03), VALVE)
	_block(_paint, centre, along, inward, Vector3(0.03, 0.38, 0.03), VALVE)


# --- Portals ------------------------------------------------------------------

func _portals() -> void:
	for sample: int in [_trench.y, _trench.z]:
		var side: Vector3 = _campus._track_side(sample)
		var flat := Vector3(side.x, 0.0, side.z)
		var forward := (_route[sample + 1] - _route[sample - 1]).slide(Vector3.UP).normalized()
		for sign_value: float in [-1.0, 1.0]:
			var inward := -flat.normalized() * sign_value
			var along := (forward - inward * forward.dot(inward)).normalized()
			var wall := _route[sample] + flat * (_widths[sample] + 0.06) * sign_value
			var base := _route[sample].y + BARRIER
			var top := 0.72
			var centre := Vector3(wall.x, (base + top) * 0.5, wall.z) - inward * 0.02
			_block(_stone, centre, along, inward, Vector3(1.1, top - base, (CAMERA_DEPTH + 0.02) * 2.0))
			_block(_stone, Vector3(wall.x, top + 0.07, wall.z) - inward * 0.02, along, inward, Vector3(1.26, 0.14, 0.7))
			_block(_stone, Vector3(wall.x, top + 0.24, wall.z) - inward * 0.02, along, inward, Vector3(0.6, 0.2, 0.4))
	# The exit mouth gets a dressed stone header to match the entry lintel.
	var exit := _route[_trench.z]
	var exit_side: Vector3 = _campus._track_side(_trench.z)
	var exit_flat := Vector3(exit_side.x, 0.0, exit_side.z)
	var exit_forward := (_route[_trench.z + 1] - _route[_trench.z - 1]).slide(Vector3.UP).normalized()
	var across := exit_flat.normalized()
	exit_forward = (exit_forward - across * exit_forward.dot(across)).normalized()
	var span := exit_flat.length() * (_widths[_trench.z] + 0.06) * 2.0 + 0.7
	_block(_stone, Vector3(exit.x, -0.15, exit.z), across, exit_forward, Vector3(span, 0.6, 0.45))


# --- Mesh helpers -------------------------------------------------------------

func _block(surface: SurfaceTool, centre: Vector3, along: Vector3, inward: Vector3, size: Vector3,
		color := Color.WHITE) -> void:
	var x := along * (size.x * 0.5)
	var y := Vector3.UP * (size.y * 0.5)
	var z := inward * (size.z * 0.5)
	_box_face(surface, centre + x, x, y, z, color)
	_box_face(surface, centre - x, -x, y, z, color)
	_box_face(surface, centre + y, y, z, x, color)
	_box_face(surface, centre - y, -y, z, x, color)
	_box_face(surface, centre + z, z, x, y, color)
	_box_face(surface, centre - z, -z, x, y, color)


func _box_face(surface: SurfaceTool, centre: Vector3, outward: Vector3, u: Vector3, v: Vector3, color: Color) -> void:
	_face(surface, centre - u - v, centre + u - v, centre + u + v, centre - u + v, outward, color)


func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3,
		color: Color) -> void:
	if (c - a).cross(b - a).dot(outward) < 0.0:
		var swap := b
		b = d
		d = swap
	_used[surface] = true
	surface.set_color(color)
	surface.set_normal(outward.normalized())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(d)


func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
	_used[surface] = true
	surface.set_color(color)
	surface.set_normal(outward.normalized())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _disc(centre: Vector3, along: Vector3, inward: Vector3, radius: float, color: Color) -> void:
	var sides := 12
	var front := centre + inward * 0.006
	var back := centre - inward * 0.006
	for k in sides:
		var a := TAU * float(k) / float(sides)
		var b := TAU * float(k + 1) / float(sides)
		var rim_a := (along * cos(a) + Vector3.UP * sin(a)) * radius
		var rim_b := (along * cos(b) + Vector3.UP * sin(b)) * radius
		_tri(_paint, front, front + rim_a, front + rim_b, inward, color)
		_face(_paint, back + rim_a, front + rim_a, front + rim_b, back + rim_b, rim_a + rim_b, color)


func _tube(surface: SurfaceTool, path: PackedVector3Array, radius: float, sides: int, color: Color,
		closed := false) -> void:
	var count := path.size()
	if count < 2:
		return
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var reference := Vector3.ZERO
	for k in count:
		var before := path[(k - 1 + count) % count] if closed or k > 0 else path[k]
		var after := path[(k + 1) % count] if closed or k < count - 1 else path[k]
		var tangent := (after - before).normalized()
		if reference == Vector3.ZERO:
			reference = tangent.cross(Vector3.UP)
			if reference.length_squared() < 0.001:
				reference = tangent.cross(Vector3.RIGHT)
		reference = (reference - tangent * reference.dot(tangent)).normalized()
		var binormal := tangent.cross(reference)
		var ring := PackedVector3Array()
		var directions := PackedVector3Array()
		for j in sides:
			var angle := TAU * float(j) / float(sides)
			var direction := reference * cos(angle) + binormal * sin(angle)
			directions.append(direction)
			ring.append(path[k] + direction * radius)
		rings.append(ring)
		normals.append(directions)
	var spans := count if closed else count - 1
	_used[surface] = true
	surface.set_color(color)
	for k in spans:
		var next := (k + 1) % count
		for j in sides:
			var j2 := (j + 1) % sides
			_smooth_quad(surface, rings[k][j], rings[k][j2], rings[next][j2], rings[next][j],
				normals[k][j], normals[k][j2], normals[next][j2], normals[next][j])


func _smooth_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	if (c - a).cross(b - a).dot(na + nb + nc + nd) < 0.0:
		var swap := b
		b = d
		d = swap
		var swap_normal := nb
		nb = nd
		nd = swap_normal
	_vertex(surface, a, na)
	_vertex(surface, b, nb)
	_vertex(surface, c, nc)
	_vertex(surface, a, na)
	_vertex(surface, c, nc)
	_vertex(surface, d, nd)


func _vertex(surface: SurfaceTool, point: Vector3, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.add_vertex(point)
