extends Node3D
## Printed boards along the road face of the course barriers: 2.8 x 0.45 m
## panels every 6 m in the course colours, each with a border and a simple
## graphic. Boards stand 0.01 m off the barrier face under its cap and skip
## flight gaps, indoor lanes, corner kerbs, tight bends and the start gantry.
## They are part of the barrier rather than trackside dressing, so they live
## beside the dressing node, batch into one MultiMesh per cell and have no
## collision or shadows.

const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const DRESSING_SHADER := preload("res://map/dressing.gdshader")

const BOARD := Vector2(2.8, 0.45)
const STEP := 6.0
## Board centre above the barrier foot. The wall stands 0.73 m with a cap that
## overhangs its face by 0.075 m.
const CENTRE := 0.37
## Gap between the barrier face and the back of a board, and the board depth.
const PROUD := 0.01
const DEPTH := 0.012
## Graphics stand this far in front of the board face.
const INK := 0.007
## Largest plan and height gaps between a board and the barrier behind it.
const BEND := 0.04
const RISE := 0.08
## Boards keep this far along the barrier from the start gantry.
const GANTRY := 6.0
const CELL := 160.0
const RANGE := 150.0
## Instance custom data for painted parts (dressing.gdshader finish 0).
const PAINT := 0.0

var census := {"boards": 0, "parts": 0, "batches": 0}

var _batches := {}
var _counts := {}
var _bounds := {}
var _box_bounds := AABB()
## Base and ink colours of the three board designs.
var _bases: Array[Color] = []
var _inks: Array[Color] = []
var _glow := 0.0


## Lines the barriers of `campus`, which must already have its route, banks
## and course data, in the colours of `style` (a course_dressing.gd STYLES
## entry). Runs during the course build, while the route still has its
## authored samples and scale.
func build(campus, course: int, style: Dictionary) -> void:
	var canvas: Array = style.canvas
	var fields: Array = style.fields
	var trims: Array = style.trims
	_bases = [Color(canvas[0]), Color(fields[0]), Color(trims[0])]
	_inks = [Color(fields[0]), Color(canvas[0]), Color(trims[1])]
	_glow = 0.25 if style.get("dusk", false) else 0.0
	var box := BoxMesh.new()
	_box_bounds = box.get_aabb()
	var route: PackedVector3Array = campus.route
	var widths: PackedFloat32Array = campus.route_widths
	var count := route.size()
	if count < 3:
		return
	var data: Dictionary = campus._course_data
	var gantry := _plan(route[int(data.get("start_sample", 0)) % count])
	for edge: float in [-1.0, 1.0]:
		# The barrier foot line and whether each segment carries a full wall.
		var line := PackedVector3Array()
		var walled: Array[bool] = []
		for i in count:
			line.append(route[i] + campus._road_side(i) * (edge * widths[i]))
			var next := (i + 1) % count
			walled.append(not campus._flight_gap(i) and not campus._corner_kerb(i, edge)
				and InteriorRoutes.room_at(course, route[i].lerp(route[next], 0.5)) == InteriorRoutes.Room.NONE)
		var lengths := PackedFloat32Array()
		lengths.append(0.0)
		for i in count:
			lengths.append(lengths[i] + line[i].distance_to(line[(i + 1) % count]))
		var lap := lengths[count]
		var boards := floori(lap / STEP)
		for n in boards:
			var middle := (n + 0.5) * STEP + (0.0 if edge > 0.0 else STEP * 0.5)
			_board(line, walled, lengths, route, edge, middle, n, gantry)
	var material := ShaderMaterial.new()
	material.shader = DRESSING_SHADER
	material.set_shader_parameter("glow_energy", float(style.get("glow", 0.9)))
	var keys := _batches.keys()
	keys.sort()
	for key: Vector2i in keys:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = box
		multimesh.instance_count = _counts[key]
		multimesh.buffer = PackedFloat32Array(_batches[key])
		multimesh.custom_aabb = _bounds[key]
		var node := MultiMeshInstance3D.new()
		node.name = "Kerb boards %d %d" % [key.x, key.y]
		node.multimesh = multimesh
		node.material_override = material
		node.position = _cell_centre(key)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = RANGE
		add_child(node)
		census.parts += _counts[key]
	census.batches = keys.size()
	_batches.clear()


func _board(line: PackedVector3Array, walled: Array[bool], lengths: PackedFloat32Array, route: PackedVector3Array,
		edge: float, middle: float, index: int, gantry: Vector2) -> void:
	var count := line.size()
	var lap := lengths[count]
	var from := middle - BOARD.x * 0.5
	var to := middle + BOARD.x * 0.5
	if from < 0.0 or to > lap:
		return
	var first := _segment(lengths, from)
	var last := _segment(lengths, to)
	for i in range(first, last + 1):
		if not walled[i % count]:
			return
	var a := _point(line, lengths, from)
	var b := _point(line, lengths, to)
	var centre := (a + b) * 0.5
	if _plan(centre).distance_to(gantry) < GANTRY:
		return
	var along := b - a
	var flat := Vector3(along.x, 0.0, along.z)
	if flat.length() < BOARD.x * 0.9:
		return
	# The face normal points from the barrier toward the road centre line.
	var normal := flat.normalized().cross(Vector3.UP)
	var inward := route[first] - line[first]
	if Vector3(inward.x, 0.0, inward.z).dot(normal) < 0.0:
		normal = -normal
	# Corners the board spans may bulge toward the road; stand off them.
	var lift := 0.0
	for i in range(first + 1, last + 1):
		var corner := line[i % count]
		var t := clampf((corner - a).dot(along) / along.length_squared(), 0.0, 1.0)
		var offset := corner - a.lerp(b, t)
		var bulge := Vector3(offset.x, 0.0, offset.z).dot(normal)
		if absf(bulge) > BEND or absf(offset.y) > RISE:
			return
		lift = maxf(lift, bulge)
	# Sheared so the board's edges stay vertical in the barrier's plane.
	var face := Basis(along / along.length(), Vector3.UP, normal)
	var origin := centre + Vector3.UP * CENTRE + normal * (PROUD + lift + DEPTH * 0.5)
	var frame := Transform3D(face, origin)
	var design := index % 3
	var base := _bases[design]
	var ink := _inks[design]
	census.boards += 1
	_part(frame, Vector3.ZERO, Vector3(BOARD.x, BOARD.y, DEPTH), base, 0.0)
	var front := DEPTH * 0.5 + INK * 0.5 - 0.001
	for y: float in [-1.0, 1.0]:
		_part(frame, Vector3(0, y * 0.2, front), Vector3(BOARD.x, 0.045, INK), ink, _glow)
	match design:
		0:
			# A bold block with two lines of type beside it.
			_part(frame, Vector3(-0.82, 0, front), Vector3(0.78, 0.24, INK), ink, _glow)
			_part(frame, Vector3(0.36, 0.055, front), Vector3(1.2, 0.075, INK), ink, _glow)
			_part(frame, Vector3(0.11, -0.065, front), Vector3(0.7, 0.05, INK), ink, _glow)
		1:
			# Speed slashes ahead of a long bar.
			for n in 3:
				_part(frame, Vector3(-1.08 + n * 0.2, 0, front), Vector3(0.075, 0.3, INK), ink, _glow,
					Basis(Vector3.BACK, -0.45))
			_part(frame, Vector3(0.34, 0, front), Vector3(1.3, 0.09, INK), ink, _glow)
		_:
			# A diamond at each end of a centre band.
			for x: float in [-1.06, 1.06]:
				_part(frame, Vector3(x, 0, front), Vector3(0.19, 0.19, INK), ink, _glow, Basis(Vector3.BACK, PI * 0.25))
			_part(frame, Vector3(0, 0, front), Vector3(1.5, 0.1, INK), ink, _glow)


func _part(frame: Transform3D, offset: Vector3, size: Vector3, color: Color, glow: float,
		turn := Basis.IDENTITY) -> void:
	var xform := Transform3D(frame.basis * turn * Basis.from_scale(size), frame * offset)
	var key := Vector2i(floori(xform.origin.x / CELL), floori(xform.origin.z / CELL))
	if not _batches.has(key):
		_batches[key] = []
		_counts[key] = 0
	var b := xform.basis
	var o := xform.origin - _cell_centre(key)
	var linear := color.srgb_to_linear()
	var data: Array = _batches[key]
	data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		linear.r, linear.g, linear.b, 1.0, PAINT, glow, 0.0, 0.0])
	var box := Transform3D(b, o) * _box_bounds
	_bounds[key] = _bounds[key].merge(box) if _counts[key] > 0 else box
	_counts[key] += 1


func _cell_centre(key: Vector2i) -> Vector3:
	return Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)


## The segment of the barrier line that holds arc length `at`.
static func _segment(lengths: PackedFloat32Array, at: float) -> int:
	var low := 0
	var high := lengths.size() - 2
	while low < high:
		var middle := (low + high + 1) >> 1
		if lengths[middle] <= at:
			low = middle
		else:
			high = middle - 1
	return low


static func _point(line: PackedVector3Array, lengths: PackedFloat32Array, at: float) -> Vector3:
	var i := _segment(lengths, at)
	var span := maxf(lengths[i + 1] - lengths[i], 0.0001)
	return line[i].lerp(line[(i + 1) % line.size()], clampf((at - lengths[i]) / span, 0.0, 1.0))


static func _plan(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
