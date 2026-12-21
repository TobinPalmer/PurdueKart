extends Node3D
## Distant campus silhouettes around the course plot: a turf skirt, layered
## tree belts, midrise districts with a stadium, water towers, a utility stack
## and a domed courthouse, and a wooded rise behind them. The ring stays within
## REACH of the plot edge, so racing cameras keep it inside their far plane.
## Each side of the plot merges into one mesh and one tree MultiMesh with no
## collision, shadows or GI, so the whole ring costs a handful of draw calls.

const HORIZON_SHADER := preload("res://map/horizon.gdshader")

## Finish codes carried in vertex alpha. See horizon.gdshader.
const PLAIN := 0.0
const FOLIAGE := 0.5
const FACADE := 1.0

enum Side { NORTH, EAST, SOUTH, WEST }
const SIDE_NAMES := ["north", "east", "south", "west"]

## The outermost geometry stays this far beyond the plot edge, in authored
## units. From the far corner of any course this keeps it under the 1100 m
## camera far plane.
const REACH := 216.0
const SKIRT := 232.0
const ARC_STEPS := 10
const SEED := 40427

## Per course: the haze that far layers lean toward and the dusk window light.
const STYLES := {
	0: {"haze": "#cfcac2", "glow": 0.0},
	1: {"haze": "#bccddd", "glow": 0.0},
	5: {"haze": "#cfcac2", "glow": 0.0},
	6: {"haze": "#bccddd", "glow": 0.0},
	7: {"haze": "#9a9cb6", "glow": 2.5},
	8: {"haze": "#c4ccd6", "glow": 0.0},
}

const GREENS := ["#3f7643", "#568447", "#638c42", "#477550", "#4c6f3c", "#5e7f45"]
const RIDGE := "#4f6f48"
const BRICKS := ["#9b5444", "#8a4a3b", "#a8614b", "#7f4636"]
const STONES := ["#cbbb98", "#d6cab0", "#bdb3a0"]
const CONCRETE := ["#aaa69d", "#92938f", "#b8b2a6"]
const GLASS := ["#71818e", "#617181"]
const ROOFS := ["#5d5a57", "#6b6762", "#4f4c4a"]

## Building districts: side, span along it as fractions of the edge (west to
## east, or north to south), depth beyond the edge, height range and paints.
const DISTRICTS := [
	{"side": Side.NORTH, "span": Vector2(0.03, 0.24), "depth": Vector2(84.0, 160.0), "height": Vector2(16.0, 26.0), "wide": true},
	{"side": Side.NORTH, "span": Vector2(0.64, 0.96), "depth": Vector2(78.0, 170.0), "height": Vector2(24.0, 48.0)},
	{"side": Side.EAST, "span": Vector2(0.3, 0.78), "depth": Vector2(82.0, 172.0), "height": Vector2(18.0, 50.0)},
	{"side": Side.SOUTH, "span": Vector2(0.28, 0.7), "depth": Vector2(80.0, 150.0), "height": Vector2(14.0, 28.0)},
	{"side": Side.WEST, "span": Vector2(0.08, 0.46), "depth": Vector2(80.0, 172.0), "height": Vector2(28.0, 56.0), "slabs": true},
	{"side": Side.WEST, "span": Vector2(0.54, 0.74), "depth": Vector2(80.0, 150.0), "height": Vector2(20.0, 36.0)},
]

var census := {"trees": 0, "buildings": 0, "vertices": 0, "triangles": 0}

var _campus
var _plot: Rect2
var _ground := -0.08
var _haze := Color.WHITE
var _random := RandomNumberGenerator.new()
var _sheets: Array[Sheet] = []
# Footprints already taken, as plan rects, so districts and landmarks do not
# overlap and trees keep out of them.
var _taken: Array[Rect2] = []


class Sheet:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var trees := PackedFloat32Array()
	var tree_count := 0

	## A planar quad wound clockwise as seen from the front: a, b, c, d.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
			uv_a := Vector2.ZERO, uv_c := Vector2.ZERO) -> void:
		var normal := (c - a).cross(b - a).normalized()
		var base := vertices.size()
		vertices.append_array([a, b, c, d])
		normals.append_array([normal, normal, normal, normal])
		colors.append_array([color, color, color, color])
		uvs.append_array([uv_a, Vector2(uv_a.x, uv_c.y), uv_c, Vector2(uv_c.x, uv_a.y)])
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	## A quad with its own normal at each corner.
	func smooth_quad(points: Array[Vector3], corner_normals: Array[Vector3], color: Color) -> void:
		var base := vertices.size()
		for n in 4:
			vertices.append(points[n])
			normals.append(corner_normals[n])
			colors.append(color)
			uvs.append(Vector2.ZERO)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	## A triangle with its own normal at each corner.
	func smooth_triangle(points: Array[Vector3], corner_normals: Array[Vector3], color: Color) -> void:
		var base := vertices.size()
		for n in 3:
			vertices.append(points[n])
			normals.append(corner_normals[n])
			colors.append(color)
			uvs.append(Vector2.ZERO)
		indices.append_array([base, base + 1, base + 2])

	func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
		var normal := (c - a).cross(b - a).normalized()
		var base := vertices.size()
		vertices.append_array([a, b, c])
		normals.append_array([normal, normal, normal])
		colors.append_array([color, color, color])
		uvs.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		indices.append_array([base, base + 1, base + 2])

	func tree(xform: Transform3D, color: Color) -> void:
		var b := xform.basis
		var o := xform.origin
		trees.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			color.r, color.g, color.b, color.a])
		tree_count += 1


## Builds the ring around `plot` for `course`. `campus` answers clearance
## queries so belt trees keep off the roads that run out of the plot.
func build(campus, course: int, plot: Rect2, ground: float, turf: Color) -> void:
	_campus = campus
	_plot = plot
	_ground = ground
	var style: Dictionary = STYLES.get(course, STYLES[0])
	_haze = Color(style.haze)
	_random.seed = SEED
	_sheets.clear()
	_taken.clear()
	for _side_index in 4:
		_sheets.append(Sheet.new())
	_skirt(turf)
	_landmarks()
	for district: Dictionary in DISTRICTS:
		_district(district)
	_belts()
	_ridge()
	_flush(float(style.glow))


# --- Ring geometry -------------------------------------------------------------

## A point `offset` beyond the plot edge at `fraction` of the way round, with
## the outward direction: x, z, outward x, outward z. The ring starts at the
## north-west corner and runs clockwise seen from above (east first).
func _ring(fraction: float, offset: float) -> Vector4:
	var w := _plot.size.x
	var h := _plot.size.y
	var arc := PI * 0.5 * offset
	var length := 2.0 * (w + h) + 4.0 * arc
	var s := fposmod(fraction, 1.0) * length
	var corners := [_plot.position, Vector2(_plot.end.x, _plot.position.y), _plot.end,
		Vector2(_plot.position.x, _plot.end.y)]
	var edges := [w, h, w, h]
	var directions := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	var outwards := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	for n in 4:
		var edge: float = edges[n]
		var outward: Vector2 = outwards[n]
		if s <= edge:
			var at: Vector2 = corners[n] + directions[n] * s + outward * offset
			return Vector4(at.x, at.y, outward.x, outward.y)
		s -= edge
		if s <= arc:
			var angle := outward.angle() + (s / maxf(arc, 0.001)) * PI * 0.5
			var turn := Vector2.from_angle(angle)
			var corner: Vector2 = corners[(n + 1) % 4]
			var at := corner + turn * offset
			return Vector4(at.x, at.y, turn.x, turn.y)
		s -= arc
	return Vector4(_plot.position.x, _plot.position.y - offset, 0.0, -1.0)


func _ring_length(offset: float) -> float:
	return 2.0 * (_plot.size.x + _plot.size.y) + TAU * offset


## Which side of the plot a point beyond it belongs to.
func _side(point: Vector2) -> int:
	var dx := maxf(_plot.position.x - point.x, point.x - _plot.end.x)
	var dz := maxf(_plot.position.y - point.y, point.y - _plot.end.y)
	if dx > dz:
		return Side.EAST if point.x > _plot.get_center().x else Side.WEST
	return Side.SOUTH if point.y > _plot.get_center().y else Side.NORTH


## A point `offset` beyond `side` at `fraction` along it, west to east or north
## to south.
func _side_point(side: int, fraction: float, offset: float) -> Vector2:
	match side:
		Side.NORTH:
			return Vector2(lerpf(_plot.position.x, _plot.end.x, fraction), _plot.position.y - offset)
		Side.SOUTH:
			return Vector2(lerpf(_plot.position.x, _plot.end.x, fraction), _plot.end.y + offset)
		Side.WEST:
			return Vector2(_plot.position.x - offset, lerpf(_plot.position.y, _plot.end.y, fraction))
	return Vector2(_plot.end.x + offset, lerpf(_plot.position.y, _plot.end.y, fraction))


func _side_length(side: int) -> float:
	return _plot.size.x if side == Side.NORTH or side == Side.SOUTH else _plot.size.y


func _paint(hex: String, haze: float = 0.0) -> Color:
	return Color(hex).lerp(_haze, haze).srgb_to_linear()


func _pick(colors: Array) -> String:
	return colors[_random.randi() % colors.size()]


# --- Ground ----------------------------------------------------------------------

func _skirt(turf: Color) -> void:
	# Turf from the plot edge to beyond the ridge, a shade darker than the
	# plot so the seam reads as the shade of the belt trees.
	var color := turf.darkened(0.12).srgb_to_linear()
	color.a = FOLIAGE
	var y := _ground - 0.01
	var corners := [_plot.position, Vector2(_plot.end.x, _plot.position.y), _plot.end,
		Vector2(_plot.position.x, _plot.end.y)]
	var outwards := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	for n in 4:
		var a: Vector2 = corners[n]
		var b: Vector2 = corners[(n + 1) % 4]
		var outward: Vector2 = outwards[n]
		var sheet := _sheets[n]
		# Wound clockwise from above: inner edge, then the outer edge back.
		sheet.quad(_at(a, y), _at(a + outward * SKIRT, y), _at(b + outward * SKIRT, y), _at(b, y), color)
		# The rounded corner after edge n, split between the two sides.
		var start := outward.angle()
		for step in ARC_STEPS:
			var p := b + Vector2.from_angle(start + PI * 0.5 * step / ARC_STEPS) * SKIRT
			var q := b + Vector2.from_angle(start + PI * 0.5 * (step + 1) / ARC_STEPS) * SKIRT
			var holder := n if step * 2 < ARC_STEPS else (n + 1) % 4
			_sheets[holder].triangle(_at(b, y), _at(p, y), _at(q, y), color)


func _at(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x, y, point.y)


# --- Buildings -------------------------------------------------------------------

## A prism over a convex `outline` from `base` to `top`. Walls take the facade
## finish when `windows` is set. The roof is a flat cap in `roof`.
func _prism(outline: PackedVector2Array, base: float, top: float, wall: Color, roof: Color,
		windows: bool) -> void:
	var centre := Vector2.ZERO
	for point in outline:
		centre += point
	centre /= float(outline.size())
	var sheet := _sheets[_side(centre)]
	var paint := wall
	paint.a = FACADE if windows else PLAIN
	var count := outline.size()
	for n in count:
		var p := outline[n]
		var q := outline[(n + 1) % count]
		var middle := (p + q) * 0.5
		var along := q - p
		var outward := Vector2(along.y, -along.x).normalized()
		if outward.dot(middle - centre) < 0.0:
			outward = -outward
		# Seen from outside, the wall's right is up x outward.
		var right := Vector2(outward.y, -outward.x)
		var left_point := p
		var right_point := q
		if (q - p).dot(right) < 0.0:
			left_point = q
			right_point = p
		var span := left_point.distance_to(right_point)
		sheet.quad(_at(left_point, base), _at(left_point, top), _at(right_point, top), _at(right_point, base),
			paint, Vector2(0.0, 0.0), Vector2(span, top - base))
	var cap := roof
	cap.a = PLAIN
	for n in range(1, count - 1):
		var a := _at(outline[0], top)
		var b := _at(outline[n], top)
		var c := _at(outline[n + 1], top)
		if (c - a).cross(b - a).y < 0.0:
			sheet.triangle(a, c, b, cap)
		else:
			sheet.triangle(a, b, c, cap)


func _rect_outline(centre: Vector2, size: Vector2, yaw: float) -> PackedVector2Array:
	var x := Vector2.from_angle(yaw) * size.x * 0.5
	var z := Vector2.from_angle(yaw + PI * 0.5) * size.y * 0.5
	return PackedVector2Array([centre - x - z, centre + x - z, centre + x + z, centre - x + z])


## A tower block: facade walls, a roof and, often, a plant room on top.
func _block(centre: Vector2, size: Vector2, yaw: float, height: float, wall: String) -> void:
	_prism(_rect_outline(centre, size, yaw), _ground, _ground + height, _paint(wall, 0.12),
		_paint(_pick(ROOFS), 0.12), true)
	if _random.randf() < 0.55:
		var plant := Vector2(size.x * _random.randf_range(0.3, 0.5), size.y * _random.randf_range(0.3, 0.55))
		var shift := Vector2(_random.randf_range(-0.2, 0.2) * size.x, _random.randf_range(-0.15, 0.15) * size.y)
		var top := _ground + height
		_prism(_rect_outline(centre + shift.rotated(yaw), plant, yaw), top, top + _random.randf_range(2.6, 4.6),
			_paint(_pick(CONCRETE), 0.12), _paint(_pick(ROOFS), 0.12), false)
	census.buildings += 1


## A frustum from radius `r0` at `y0` to `r1` at `y1`, with smooth sides.
## `turn` rotates the corners, for square spires over square towers.
func _frustum(centre: Vector2, r0: float, r1: float, y0: float, y1: float, segments: int, color: Color,
		cap := false, turn := 0.0) -> void:
	var sheet := _sheets[_side(centre)]
	var slope := (r0 - r1) / maxf(y1 - y0, 0.001)
	for n in segments:
		var a0 := turn + TAU * n / segments
		var a1 := turn + TAU * (n + 1) / segments
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		var n0 := Vector3(d0.x, slope, d0.y).normalized()
		var n1 := Vector3(d1.x, slope, d1.y).normalized()
		# Angles run clockwise from above in x/z, so d0 is on the right seen
		# from outside.
		var points: Array[Vector3] = [_at(centre + d1 * r0, y0), _at(centre + d1 * r1, y1),
			_at(centre + d0 * r1, y1), _at(centre + d0 * r0, y0)]
		var corner_normals: Array[Vector3] = [n1, n1, n0, n0]
		sheet.smooth_quad(points, corner_normals, color)
	if cap and r1 > 0.01:
		for n in segments:
			var p := _at(centre + Vector2.from_angle(turn + TAU * n / segments) * r1, y1)
			var q := _at(centre + Vector2.from_angle(turn + TAU * (n + 1) / segments) * r1, y1)
			var middle := _at(centre, y1)
			if (q - middle).cross(p - middle).y < 0.0:
				sheet.triangle(middle, q, p, color)
			else:
				sheet.triangle(middle, p, q, color)


func _district(district: Dictionary) -> void:
	var side: int = district.side
	var span: Vector2 = district.span
	var depth: Vector2 = district.depth
	var heights: Vector2 = district.height
	var wide: bool = district.get("wide", false)
	var slabs: bool = district.get("slabs", false)
	var edge := _side_length(side)
	var cell := Vector2(52.0, 44.0) if not slabs else Vector2(74.0, 40.0)
	var columns := maxi(1, floori((span.y - span.x) * edge / cell.x))
	var rows := maxi(1, floori((depth.y - depth.x) / cell.y))
	var along_axis := Vector2(1, 0) if side == Side.NORTH or side == Side.SOUTH else Vector2(0, 1)
	var yaw := along_axis.angle()
	for row in rows:
		for column in columns:
			if _random.randf() < 0.22:
				continue
			var fraction := span.x + (column + 0.5) / columns * (span.y - span.x)
			fraction += _random.randf_range(-0.18, 0.18) * cell.x / edge
			var offset := depth.x + (row + 0.5) * cell.y + _random.randf_range(-0.15, 0.15) * cell.y
			var centre := _side_point(side, fraction, offset)
			var size := Vector2(_random.randf_range(0.5, 0.8) * cell.x, _random.randf_range(0.42, 0.7) * cell.y)
			if slabs:
				size = Vector2(_random.randf_range(0.62, 0.86) * cell.x, _random.randf_range(0.34, 0.46) * cell.y)
			var turn := yaw + _random.randf_range(-0.12, 0.12)
			if not _claim(_rect_outline(centre, size, turn)):
				continue
			# Taller blocks gather toward the middle of the district.
			var middle := 1.0 - absf((fraction - (span.x + span.y) * 0.5) / maxf(span.y - span.x, 0.01)) * 2.0
			var height := lerpf(heights.x, heights.y, clampf(_random.randf() * 0.7 + middle * 0.3, 0.0, 1.0))
			var paints: Array = BRICKS + STONES if not wide else CONCRETE + BRICKS
			if not wide and not slabs and _random.randf() < 0.25:
				paints = GLASS + CONCRETE
			if wide:
				size *= Vector2(1.25, 1.2)
			_block(centre, size, turn, height, _pick(paints))
	# A few trees between the blocks.
	for n in roundi((span.y - span.x) * edge / 28.0):
		var centre := _side_point(side, _random.randf_range(span.x, span.y), _random.randf_range(depth.x, depth.y))
		if _blocked(centre, 6.0):
			continue
		_tree(centre, _random.randf_range(12.0, 19.0))


## Takes a footprint unless it overlaps one already taken.
func _claim(outline: PackedVector2Array) -> bool:
	var bounds := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		bounds = bounds.expand(point)
	bounds = bounds.grow(3.0)
	for taken in _taken:
		if taken.intersects(bounds):
			return false
	_taken.append(bounds)
	return true


func _blocked(point: Vector2, radius: float) -> bool:
	for taken in _taken:
		if taken.grow(radius).has_point(point):
			return true
	return false


func _landmarks() -> void:
	_stadium(_side_point(Side.NORTH, 0.4, 122.0))
	_water_tower(_side_point(Side.SOUTH, 0.83, 112.0), 44.0)
	_water_tower(_side_point(Side.EAST, 0.1, 104.0), 38.0)
	_utility_plant(_side_point(Side.WEST, 0.87, 112.0))
	_courthouse(_side_point(Side.EAST, 0.56, 132.0))
	_spire(_side_point(Side.EAST, 0.4, 100.0))


func _stadium(centre: Vector2) -> void:
	# A long brick bowl with a press box on the west stand and four light towers.
	var size := Vector2(150.0, 86.0)
	var outline := PackedVector2Array()
	for n in 16:
		var angle := TAU * n / 16.0
		var direction := Vector2.from_angle(angle)
		# A rounded rectangle: stretch a circle into the stadium plan.
		var squash := Vector2(signf(direction.x) * pow(absf(direction.x), 0.55),
			signf(direction.y) * pow(absf(direction.y), 0.55))
		outline.append(centre + squash * size * 0.5)
	_taken.append(Rect2(centre - size * 0.5, size).grow(4.0))
	var wall := _paint("#8f5a48", 0.12)
	_prism(outline, _ground, _ground + 15.0, wall, _paint("#6d6a66", 0.12), false)
	_prism(_rect_outline(centre + Vector2(-size.x * 0.5 - 2.0, 0.0), Vector2(12.0, 58.0), 0.0),
		_ground, _ground + 25.0, _paint("#c9c3b6", 0.12), _paint("#5d5a57", 0.12), true)
	var pole := _paint("#8d8f92", 0.12)
	var lamps := _paint("#ecebe4", 0.08)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := centre + corner * (size * 0.5 + Vector2(6.0, 6.0))
		_frustum(at, 1.1, 0.8, _ground, _ground + 47.0, 6, pole)
		var facing := (centre - at).angle()
		_prism(_rect_outline(at, Vector2(3.0, 11.0), facing), _ground + 45.0, _ground + 52.0, lamps,
			_paint("#5d5a57", 0.12), false)
	census.buildings += 1


func _water_tower(centre: Vector2, height: float) -> void:
	_taken.append(Rect2(centre - Vector2(14.0, 14.0), Vector2(28.0, 28.0)))
	var steel := _paint("#a3a39d", 0.1)
	var tank := _paint("#e7e3d8", 0.06)
	var band := _paint("#cfb991", 0.06)
	var deck := height * 0.68
	for n in 4:
		var leg := centre + Vector2.from_angle(TAU * n / 4.0 + PI * 0.25) * 7.0
		_frustum(leg, 0.9, 0.7, _ground, _ground + deck, 5, steel)
	_frustum(centre, 1.5, 1.5, _ground, _ground + deck, 6, steel)
	var r := 9.0
	_frustum(centre, 1.6, r, _ground + deck - 4.5, _ground + deck, 14, tank)
	var body := height - deck - 5.0
	_frustum(centre, r, r, _ground + deck, _ground + deck + body * 0.4, 14, tank)
	_frustum(centre, r, r, _ground + deck + body * 0.4, _ground + deck + body * 0.7, 14, band)
	_frustum(centre, r, r, _ground + deck + body * 0.7, _ground + deck + body, 14, tank)
	_frustum(centre, r, 1.0, _ground + deck + body, _ground + height, 14, tank, true)
	census.buildings += 1


func _utility_plant(centre: Vector2) -> void:
	var outline := _rect_outline(centre, Vector2(40.0, 66.0), 0.0)
	_taken.append(Rect2(centre - Vector2(30.0, 40.0), Vector2(60.0, 80.0)))
	_prism(outline, _ground, _ground + 22.0, _paint("#8a4a3b", 0.12), _paint("#5d5a57", 0.12), true)
	_prism(_rect_outline(centre + Vector2(4.0, -40.0), Vector2(30.0, 18.0), 0.0), _ground, _ground + 14.0,
		_paint("#a9a69e", 0.12), _paint("#5d5a57", 0.12), false)
	for stack: Vector4 in [Vector4(-8.0, 20.0, 4.8, 76.0), Vector4(10.0, 24.0, 3.8, 60.0)]:
		var at := centre + Vector2(stack.x, stack.y)
		var r := stack.z
		var height := stack.w
		_frustum(at, r, r * 0.74, _ground, _ground + height * 0.8, 12, _paint("#b5aa98", 0.12))
		_frustum(at, r * 0.74, r * 0.7, _ground + height * 0.8, _ground + height * 0.88, 12, _paint("#c8452f", 0.1))
		_frustum(at, r * 0.7, r * 0.66, _ground + height * 0.88, _ground + height * 0.95, 12, _paint("#eceae4", 0.1))
		_frustum(at, r * 0.66, r * 0.64, _ground + height * 0.95, _ground + height, 12, _paint("#3a3836", 0.1), true)
	census.buildings += 1


func _courthouse(centre: Vector2) -> void:
	# A limestone block with a drum, dome, lantern and finial.
	_taken.append(Rect2(centre - Vector2(24.0, 24.0), Vector2(48.0, 48.0)))
	var stone := _paint("#d3c6a8", 0.12)
	_prism(_rect_outline(centre, Vector2(38.0, 38.0), 0.0), _ground, _ground + 21.0, stone,
		_paint("#77736c", 0.12), true)
	_frustum(centre, 9.0, 9.0, _ground + 21.0, _ground + 29.0, 14, stone)
	var copper := _paint("#6f9d8a", 0.1)
	var last := Vector2(9.6, _ground + 29.0)
	for step in range(1, 6):
		var angle := PI * 0.5 * step / 5.0
		var point := Vector2(cos(angle) * 9.6, _ground + 29.0 + sin(angle) * 10.0)
		_frustum(centre, last.x, maxf(point.x, 1.4), last.y, point.y, 14, copper)
		last = point
	_frustum(centre, 1.6, 1.6, last.y, last.y + 3.5, 8, stone)
	_frustum(centre, 1.8, 0.0, last.y + 3.5, last.y + 8.0, 8, copper)
	census.buildings += 1


func _spire(centre: Vector2) -> void:
	_taken.append(Rect2(centre - Vector2(16.0, 26.0), Vector2(32.0, 52.0)))
	var stone := _paint("#b9ab90", 0.12)
	_prism(_rect_outline(centre + Vector2(0.0, 10.0), Vector2(18.0, 34.0), 0.0), _ground, _ground + 17.0, stone,
		_paint("#5f5650", 0.12), false)
	_prism(_rect_outline(centre - Vector2(0.0, 12.0), Vector2(9.0, 9.0), 0.0), _ground, _ground + 30.0, stone,
		stone, false)
	# A square spire whose corners sit on the tower's corners.
	_frustum(centre - Vector2(0.0, 12.0), 4.5 * sqrt(2.0), 0.0, _ground + 30.0, _ground + 50.0, 4,
		_paint("#4f5458", 0.1), false, PI * 0.25)
	census.buildings += 1


# --- Trees -----------------------------------------------------------------------

func _tree(at: Vector2, height: float) -> void:
	var spread := height * _random.randf_range(0.82, 1.08)
	var frame := Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(spread, height, spread))
	var color := _paint(_pick(GREENS), 0.04)
	color = color * _random.randf_range(0.82, 1.0)
	color.a = 1.0
	_sheets[_side(at)].tree(Transform3D(frame, _at(at, _ground - 0.3)), color)
	census.trees += 1


func _belts() -> void:
	# Three staggered rows. Gaps in the front row let the rows behind and the
	# districts show through.
	for row: Vector4 in [Vector4(10.0, 26.0, 12.5, 11.0), Vector4(28.0, 46.0, 10.5, 13.0),
			Vector4(48.0, 66.0, 10.0, 15.0)]:
		var length := _ring_length((row.x + row.y) * 0.5)
		var s := _random.randf() * row.z
		var phase := _random.randf() * 100.0
		while s < length:
			var fraction := s / length
			s += row.z * _random.randf_range(0.7, 1.3)
			var clump := sin(fraction * TAU * 23.0 + phase) * 0.5 + sin(fraction * TAU * 57.0 + phase * 1.7) * 0.5
			if row.x < 20.0 and clump < -0.35:
				continue
			var offset := _random.randf_range(row.x, row.y)
			var ring := _ring(fraction, offset)
			var at := Vector2(ring.x, ring.y)
			if _blocked(at, 5.0) or not _campus._context_clear(at, 3.0):
				continue
			_tree(at, row.w * _random.randf_range(0.85, 1.35))


# --- Ridge -----------------------------------------------------------------------

func _ridge() -> void:
	# A wooded rise that closes the sky band: a lumpy crest of crowns facing
	# the campus, leaning toward the haze so it reads as the farthest layer.
	var front := 184.0
	var length := _ring_length(front)
	var step := 4.0
	var count := ceili(length / step)
	var phases := Vector3(_random.randf() * TAU, _random.randf() * TAU, _random.randf() * TAU)
	var bumps := PackedFloat32Array()
	bumps.resize(count + 1)
	# Crowns: rounded bumps of random width along the crest.
	var s := 0.0
	while s < length:
		var radius := _random.randf_range(4.0, 8.5)
		var lift := _random.randf_range(1.6, 4.8)
		var middle := s + radius
		for n in range(maxi(0, floori((middle - radius) / step)), mini(count, ceili((middle + radius) / step)) + 1):
			var d := (n * step - middle) / radius
			if absf(d) < 1.0:
				bumps[n] = maxf(bumps[n], lift * sqrt(1.0 - d * d))
		s += radius * _random.randf_range(1.1, 1.7)
	var paint := _paint(RIDGE, 0.42)
	paint.a = FOLIAGE
	var top_paint := _paint(RIDGE, 0.5)
	top_paint.a = FOLIAGE
	var previous := PackedVector3Array()
	var previous_normals := PackedVector3Array()
	for n in count + 1:
		var fraction := float(n) / count
		var wave := sin(fraction * TAU * 7.0 + phases.x) * 7.0 + sin(fraction * TAU * 19.0 + phases.y) * 4.0 \
			+ sin(fraction * TAU * 41.0 + phases.z) * 2.0
		var crest := 38.0 + wave + bumps[n]
		var foot := _ring(fraction, front)
		var outward := Vector2(foot.z, foot.w)
		var base := Vector2(foot.x, foot.y)
		var crest_point := base + outward * 11.0
		var back_point := base + outward * 30.0
		var points := PackedVector3Array([_at(base, _ground - 0.3), _at(crest_point, _ground + crest),
			_at(back_point, _ground + crest * 0.8)])
		var face := Vector3(-outward.x * crest, 11.0, -outward.y * crest).normalized()
		var normals := PackedVector3Array([face, (face + Vector3.UP).normalized(), Vector3.UP])
		if n > 0:
			var sheet := _sheets[_side(base)]
			# Seen from the campus the ring runs left to right, so the previous
			# station is on the left.
			var front_quad: Array[Vector3] = [previous[0], previous[1], points[1], points[0]]
			var front_normals: Array[Vector3] = [previous_normals[0], previous_normals[1], normals[1], normals[0]]
			sheet.smooth_quad(front_quad, front_normals, paint)
			var top_quad: Array[Vector3] = [previous[1], previous[2], points[2], points[1]]
			var top_normals: Array[Vector3] = [previous_normals[1], previous_normals[2], normals[2], normals[1]]
			sheet.smooth_quad(top_quad, top_normals, top_paint)
		previous = points
		previous_normals = normals


# --- Output ----------------------------------------------------------------------

func _flush(glow: float) -> void:
	var material := ShaderMaterial.new()
	material.resource_name = "Campus horizon"
	material.shader = HORIZON_SHADER
	material.set_shader_parameter("glow", glow)
	var crown := _tree_mesh()
	for side in 4:
		var sheet := _sheets[side]
		if not sheet.vertices.is_empty():
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = sheet.vertices
			arrays[Mesh.ARRAY_NORMAL] = sheet.normals
			arrays[Mesh.ARRAY_COLOR] = sheet.colors
			arrays[Mesh.ARRAY_TEX_UV] = sheet.uvs
			arrays[Mesh.ARRAY_INDEX] = sheet.indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var node := MeshInstance3D.new()
			node.name = "Horizon %s" % SIDE_NAMES[side]
			node.mesh = mesh
			node.material_override = material
			_quiet(node)
			add_child(node)
			census.vertices += sheet.vertices.size()
			census.triangles += int(sheet.indices.size() / 3.0)
		if sheet.tree_count > 0:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_colors = true
			multimesh.mesh = crown
			multimesh.instance_count = sheet.tree_count
			multimesh.buffer = sheet.trees
			var trees := MultiMeshInstance3D.new()
			trees.name = "Horizon %s trees" % SIDE_NAMES[side]
			trees.multimesh = multimesh
			trees.material_override = material
			_quiet(trees)
			add_child(trees)
			census.triangles += sheet.tree_count * int(crown.get_faces().size() / 3.0)
	_sheets.clear()


func _quiet(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## One unit-tall tree: a short trunk under three leafy lobes. The trunk keeps
## a bark tone that the instance green darkens.
func _tree_mesh() -> ArrayMesh:
	var sheet := Sheet.new()
	var bark := Color(0.5, 0.36, 0.26)
	bark.a = PLAIN
	for n in 4:
		var a := Vector2.from_angle(TAU * n / 4.0) * 0.045
		var b := Vector2.from_angle(TAU * (n + 1) / 4.0) * 0.045
		var points: Array[Vector3] = [Vector3(b.x, 0.0, b.y), Vector3(b.x, 0.42, b.y), Vector3(a.x, 0.42, a.y),
			Vector3(a.x, 0.0, a.y)]
		var na := Vector3(a.x, 0.0, a.y).normalized()
		var nb := Vector3(b.x, 0.0, b.y).normalized()
		var corner_normals: Array[Vector3] = [nb, nb, na, na]
		sheet.smooth_quad(points, corner_normals, bark)
	var leaf := Color.WHITE
	leaf.a = FOLIAGE
	# Lobes: centre and radius.
	for lobe: Vector4 in [Vector4(0.0, 0.66, 0.0, 0.31), Vector4(0.16, 0.56, 0.1, 0.22),
			Vector4(-0.15, 0.58, -0.08, 0.23)]:
		_lobe(sheet, Vector3(lobe.x, lobe.y, lobe.z), lobe.w, leaf)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = sheet.vertices
	arrays[Mesh.ARRAY_NORMAL] = sheet.normals
	arrays[Mesh.ARRAY_COLOR] = sheet.colors
	arrays[Mesh.ARRAY_TEX_UV] = sheet.uvs
	arrays[Mesh.ARRAY_INDEX] = sheet.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A low-poly ellipsoid lobe, slightly flattened, with smooth normals. The
## rings at the poles close with triangles.
func _lobe(sheet: Sheet, centre: Vector3, radius: float, color: Color) -> void:
	var segments := 6
	var rings := 4
	var stretch := Vector3(radius, radius * 0.86, radius)
	for ring in rings:
		var t0 := PI * ring / rings
		var t1 := PI * (ring + 1) / rings
		for n in segments:
			var a0 := TAU * n / segments
			var a1 := TAU * (n + 1) / segments
			var directions: Array[Vector3] = [_sphere(t1, a1), _sphere(t0, a1), _sphere(t0, a0), _sphere(t1, a0)]
			var points: Array[Vector3] = []
			var corner_normals: Array[Vector3] = []
			for direction in directions:
				points.append(centre + direction * stretch)
				corner_normals.append((direction / stretch).normalized())
			if ring == 0:
				points.remove_at(1)
				corner_normals.remove_at(1)
				sheet.smooth_triangle(points, corner_normals, color)
			elif ring == rings - 1:
				points.remove_at(3)
				corner_normals.remove_at(3)
				sheet.smooth_triangle(points, corner_normals, color)
			else:
				sheet.smooth_quad(points, corner_normals, color)


func _sphere(polar: float, azimuth: float) -> Vector3:
	return Vector3(sin(polar) * cos(azimuth), cos(polar), sin(polar) * sin(azimuth))
