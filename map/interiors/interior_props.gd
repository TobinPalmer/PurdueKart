extends Node3D
## Shared batched dressing for the campus interiors. Each room script extends
## this helper, lays out its props in authored room coordinates and calls
## `_finish()`. Every part is one instance in a MultiMesh per kind, floor inlays
## share one mesh, and nothing adds collision or lights. Placement keeps props
## clear of the actual lane quads of the course being built.

const CourseRoute := preload("res://map/course_route.gd")
const SOLID_SHADER := preload("res://map/interiors/interior_props.gdshader")
const PRINT_SHADER := preload("res://map/interiors/interior_prints.gdshader")
const INLAY_SHADER := preload("res://map/interiors/interior_inlay.gdshader")
const SIGN_FONT := preload("res://ui/fonts/Nunito.ttf")

enum Kind { BOX, ROUND, ROD, PRINT, GLASS, FINE_BOX, FINE_ROUND, FINE_ROD }
enum Finish { PAINT, METAL, LEAF, STONE, FABRIC, GLOSS }
enum Shape { BANNER, PENNANT, SWALLOWTAIL, PANEL, POSTER, BOARD, LIT_BOARD, ART, LANE, SCREEN }
enum Pose { STAND, CHEER, SEATED, SIGN, PHONE, POINT }

const KIND_NAMES := [
	"Interior boxes", "Interior rounds", "Interior rods", "Interior prints", "Interior glass",
	"Interior fine boxes", "Interior fine rounds", "Interior fine rods",
]
# Batch visibility range in world metres.
const RANGE := 110.0
# Hanging dressing near the lanes keeps its lowest point above this height,
# well over the chase camera.
const HANG_FLOOR := 4.15
# Sign titles: Nunito at this size, whose capitals stand this share of it.
const SIGN_SIZE := 96
const CAP_RATIO := 0.705
# Fine parts shrink away between these camera distances in world metres.
const FINE_FADE := Vector2(54.0, 70.0)
# Props keep this far beyond the lane edge, plus their own radius.
const CLEARANCE := 0.8
const CLAIM_CELL := 4.0
const LANE_CELL := 8.0
const LANE_REACH := 10.0
# Floor inlay heights above the room floor. Lane bands and lines stay under
# the 0.11 race deck; rugs sit just above it, over the shell's floor strips.
const RUG_LIFT := 0.022
const BAND_LIFT := 0.016
const LINE_LIFT := 0.019

const SKIN := ["#f1c7a5", "#d9a07a", "#b97850", "#8d5a3b", "#5f3b26", "#e8b896"]
const OUTFITS := [
	"#cfb991", "#1d1d1f", "#efe7d4", "#c28e3a", "#3b5f8a", "#a23b3b", "#4f7b4a", "#d9d2c3", "#6b4f7a", "#2f6f73",
	"#cfb991", "#1d1d1f", "#e07a3f", "#5c8fb8",
]
const TROUSERS := ["#25262b", "#3a4250", "#5b4a3a", "#2b3b52", "#6e6a60", "#3d3a36"]
const HAIR := ["#1f1712", "#3b2618", "#6b4a2b", "#a07a48", "#d8c08a", "#2a2a2a", "#8a3b22"]
const GOODS := ["#e8643c", "#f2c14e", "#5aa9e6", "#7bc67e", "#f4f1de", "#c06c84", "#cfb991", "#1d1d1f"]
const SIGNS := ["#cfb991", "#f4f1de", "#f2c14e", "#e8643c", "#5aa9e6", "#ffffff"]
const LEAVES := ["#3f7643", "#568447", "#638c42", "#477550", "#2f5d33"]
const BLOOMS := ["#e8643c", "#f2c14e", "#f4f1de", "#c06c84", "#b06ad0"]
const GOLD := "#cfb991"
const DEEP_GOLD := "#b08d57"
const INK := "#1d1d1f"
const CREAM := "#efe7d4"
const BRASS := "#b59050"
const IRON := "#2a2622"
const WOOD := "#8a6646"
const DARK_WOOD := "#5a3f2c"

var census := {"props": 0, "parts": 0, "batches": 0, "labels": 0, "skipped": 0}

var _route := PackedVector3Array()
var _widths := PackedFloat32Array()
var _sides := PackedVector3Array()
var _area := Rect2()
var _floor := 0.0
var _centre := Vector3()
var _seed := 0
var _blocked: Array[Rect2] = []
var _claims: Dictionary = {}
var _quads: Array[PackedVector2Array] = []
var _lane_grid: Dictionary = {}
# Each chain is a run of route samples through the room: points, half widths,
# right-hand sides and arc lengths.
var _chains: Array[Dictionary] = []
var _rows: Array = []
var _counts := PackedInt32Array()
var _bounds: Array[AABB] = []
var _meshes: Array[Mesh] = []
var _hop := Vector2.ZERO
var _inlay := SurfaceTool.new()
var _inlay_used := false
var _random := RandomNumberGenerator.new()
var _sign_font: FontVariation


# --- Setup -------------------------------------------------------------------

## Reads the authored route from `campus` and indexes the lane inside `area`.
## Returns false when the campus has no route to dress against.
func _begin(campus: Node, area: Rect2, floor_height: float, room_seed: int) -> bool:
	if campus == null or not ("route" in campus) or not ("route_widths" in campus):
		return false
	_route = campus.route
	_widths = campus.route_widths
	if _route.size() < 3 or _widths.size() != _route.size():
		return false
	_sides = CourseRoute.road_sides(_route)
	_area = area
	_floor = floor_height
	_seed = room_seed
	_centre = Vector3(area.get_center().x, floor_height, area.get_center().y)
	for kind in Kind.size():
		_rows.append([])
		_bounds.append(AABB())
	_counts.resize(Kind.size())
	_index_lane()
	_index_chains()
	_inlay.begin(Mesh.PRIMITIVE_TRIANGLES)
	return true


func _index_lane() -> void:
	var reach := _area.grow(LANE_REACH + 6.0)
	var count := _route.size()
	for i in count:
		var j := (i + 1) % count
		var a := _route[i]
		var b := _route[j]
		if not reach.has_point(Vector2(a.x, a.z)) and not reach.has_point(Vector2(b.x, b.z)):
			continue
		var quad := PackedVector2Array([
			_plan(a + _sides[i] * _widths[i]), _plan(b + _sides[j] * _widths[j]),
			_plan(b - _sides[j] * _widths[j]), _plan(a - _sides[i] * _widths[i]),
		])
		var index := _quads.size()
		_quads.append(quad)
		var low := quad[0]
		var high := quad[0]
		for corner in quad:
			low = low.min(corner)
			high = high.max(corner)
		low -= Vector2.ONE * LANE_REACH
		high += Vector2.ONE * LANE_REACH
		for z in range(floori(low.y / LANE_CELL), floori(high.y / LANE_CELL) + 1):
			for x in range(floori(low.x / LANE_CELL), floori(high.x / LANE_CELL) + 1):
				var key := Vector2i(x, z)
				if not _lane_grid.has(key):
					_lane_grid[key] = []
				_lane_grid[key].append(index)


func _index_chains() -> void:
	var count := _route.size()
	var inside := []
	var start := -1
	for i in count:
		var hit := _area.grow(4.0).has_point(_plan(_route[i]))
		inside.append(hit)
		if not hit and start < 0:
			start = i
	if start < 0:
		start = 0
	var run: Array[int] = []
	for step in count + 1:
		var i := (start + step) % count
		if inside[i] and step < count:
			run.append(i)
			continue
		if run.is_empty():
			continue
		var first := posmod(run[0] - 1, count)
		var last := (run[run.size() - 1] + 1) % count
		var indices: Array[int] = [first]
		indices.append_array(run)
		indices.append(last)
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var sides := PackedVector3Array()
		var lengths := PackedFloat32Array()
		var total := 0.0
		for n in indices.size():
			var k := indices[n]
			if n > 0:
				total += _plan(_route[k]).distance_to(_plan(_route[indices[n - 1]]))
			points.append(_route[k])
			widths.append(_widths[k])
			sides.append(_sides[k])
			lengths.append(total)
		_chains.append({"points": points, "widths": widths, "sides": sides, "lengths": lengths, "length": total})
		run.clear()


# --- Lane queries ------------------------------------------------------------

## Distance from `p` to the nearest lane edge in authored metres, negative
## inside the lane, or LANE_REACH when no lane is near.
func lane_gap(p: Vector2) -> float:
	var best := LANE_REACH
	var key := Vector2i(floori(p.x / LANE_CELL), floori(p.y / LANE_CELL))
	for index: int in _lane_grid.get(key, []):
		var quad := _quads[index]
		# Two triangles: the ray-cast polygon test can miscount through a vertex.
		if Geometry2D.point_is_inside_triangle(p, quad[0], quad[1], quad[2]) \
				or Geometry2D.point_is_inside_triangle(p, quad[0], quad[2], quad[3]):
			return -1.0
		for n in 4:
			var closest := Geometry2D.get_closest_point_to_segment(p, quad[n], quad[(n + 1) % 4])
			best = minf(best, p.distance_to(closest))
	return best


## True when a prop of `radius` fits at `p` inside the room, `margin` beyond
## the lane edge, outside fixed room features and earlier props.
func fits(p: Vector2, radius: float, margin := CLEARANCE) -> bool:
	return _area.grow(-radius).has_point(p) and _clear(p, radius, margin)


func _clear(p: Vector2, radius: float, margin: float) -> bool:
	if lane_gap(p) < margin + radius:
		return false
	for rect in _blocked:
		if rect.grow(radius).has_point(p):
			return false
	return unclaimed(p, radius)


## True when no earlier prop claims ground within `radius` of `p`. Fixed room
## features are not checked, so props can sit on the shell's own benches.
func unclaimed(p: Vector2, radius: float) -> bool:
	for item: Vector3 in _claims.get(Vector2i(floori(p.x / CLAIM_CELL), floori(p.y / CLAIM_CELL)), []):
		var gap := item.z + radius
		if p.distance_squared_to(Vector2(item.x, item.y)) < gap * gap:
			return false
	return true


## Claims a `size` footprint centred on `frame`, frame X by frame Z, when all
## of it fits, as a row of circles along its long side. Set pieces stay whole:
## one that does not fit is skipped, never cut.
func take_rect(frame: Transform3D, size: Vector2, margin := CLEARANCE) -> bool:
	var along := _plan(_flat(frame.basis.x))
	var across := _plan(_flat(frame.basis.z))
	var origin := _plan(frame.origin)
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		if not _area.has_point(origin + along * corner.x * size.x + across * corner.y * size.y):
			census.skipped += 1
			return false
	var axis := along if size.x >= size.y else across
	var length := maxf(size.x, size.y)
	var short := maxf(minf(size.x, size.y), 0.05)
	var count := maxi(1, ceili(length / short - 0.01))
	var step := length / count
	var radius := sqrt(short * short + step * step) * 0.5
	var spots: Array[Vector2] = []
	for n in count:
		spots.append(origin + axis * (-length * 0.5 + step * (n + 0.5)))
	for p in spots:
		if not _clear(p, radius, margin):
			census.skipped += 1
			return false
	for p in spots:
		claim(p, radius)
	return true


func claim(p: Vector2, radius: float) -> void:
	for z in range(floori((p.y - radius - 1.5) / CLAIM_CELL), floori((p.y + radius + 1.5) / CLAIM_CELL) + 1):
		for x in range(floori((p.x - radius - 1.5) / CLAIM_CELL), floori((p.x + radius + 1.5) / CLAIM_CELL) + 1):
			var key := Vector2i(x, z)
			if not _claims.has(key):
				_claims[key] = []
			_claims[key].append(Vector3(p.x, p.y, radius))


## Claims the spot when it fits. Counts misses in the census.
func take(p: Vector2, radius: float, margin := CLEARANCE) -> bool:
	if not fits(p, radius, margin):
		census.skipped += 1
		return false
	claim(p, radius)
	return true


func block(rect: Rect2) -> void:
	_blocked.append(rect)


## A floor frame at `p` whose -Z faces along `yaw`.
func spot(p: Vector2, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, _floor, p.y))


## The yaw that turns a frame's -Z from `from` toward `to`.
static func aim(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)


## The Label3D heading that turns its readable face along the frame's -Z.
static func facing(frame: Transform3D) -> float:
	var ahead := -frame.basis.z
	return atan2(ahead.x, ahead.z)


## Chain sample at arc length `s`: x = segment index, y = blend.
func _locate(chain: Dictionary, s: float) -> Vector2:
	var lengths: PackedFloat32Array = chain.lengths
	var low := 0
	var high := lengths.size() - 2
	while low < high:
		var middle := (low + high + 1) >> 1
		if lengths[middle] <= s:
			low = middle
		else:
			high = middle - 1
	var span := maxf(lengths[low + 1] - lengths[low], 0.001)
	return Vector2(low, clampf((s - lengths[low]) / span, 0.0, 1.0))


## A floor frame `depth` beyond the lane edge on `side` (+1 right of travel).
## -Z faces the lane; +X runs with travel on the right side.
func lane_frame(chain: Dictionary, s: float, side: float, depth: float) -> Transform3D:
	var at := _locate(chain, s)
	var i := int(at.x)
	var points: PackedVector3Array = chain.points
	var widths: PackedFloat32Array = chain.widths
	var forward := _flat(points[i + 1] - points[i])
	var right := forward.cross(Vector3.UP)
	var centre := points[i].lerp(points[i + 1], at.y)
	var origin := centre + right * side * (lerpf(widths[i], widths[i + 1], at.y) + depth)
	origin.y = _floor
	return Transform3D(Basis.looking_at(-right * side), origin)


## The lane centre and travel direction nearest to `p`, as a frame whose -Z
## runs with travel. The frame's x scale is the local half width.
func lane_cross(p: Vector2) -> Transform3D:
	var best := INF
	var result := Transform3D()
	for chain in _chains:
		var points: PackedVector3Array = chain.points
		var widths: PackedFloat32Array = chain.widths
		for i in points.size() - 1:
			var a := _plan(points[i])
			var b := _plan(points[i + 1])
			var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
			var gap := p.distance_to(closest)
			if gap < best:
				best = gap
				var t := 0.0 if a.distance_to(b) < 0.001 else a.distance_to(closest) / a.distance_to(b)
				var forward := _flat(points[i + 1] - points[i])
				var half := lerpf(widths[i], widths[i + 1], t)
				result = Transform3D(Basis.looking_at(forward).scaled_local(Vector3(half, 1.0, 1.0)),
					Vector3(closest.x, _floor, closest.y))
	return result


# --- Parts -------------------------------------------------------------------

func part(kind: Kind, frame: Transform3D, offset: Vector3, size: Vector3, color: Color,
		finish := Finish.PAINT, glow := 0.0, turn := Basis.IDENTITY) -> void:
	_emit(kind, Transform3D(frame.basis * turn * Basis.from_scale(size), frame * offset), color,
		Color(float(finish), glow, _hop.x, _hop.y))


## A round rod of `thickness` from `a` to `b` in frame space.
func rod(kind: Kind, frame: Transform3D, a: Vector3, b: Vector3, thickness: float, color: Color,
		finish := Finish.METAL, glow := 0.0) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.001:
		return
	var direction := span / length
	var turn := Basis.IDENTITY
	if direction.dot(Vector3.UP) < -0.9999:
		turn = Basis(Vector3.RIGHT, PI)
	elif direction.dot(Vector3.UP) < 0.9999:
		turn = Basis(Quaternion(Vector3.UP, direction))
	part(kind, frame, (a + b) * 0.5, Vector3(thickness, length, thickness), color, finish, glow, turn)


## A ring of rods around `centre` in the plane of `turn`'s X and Y axes, in
## frame space. Segments overlap a little so the joints stay closed.
func hoop(kind: Kind, frame: Transform3D, centre: Vector3, radius: float, thickness: float, color: Color,
		turn := Basis.IDENTITY, segments := 18, finish := Finish.METAL, glow := 0.0) -> void:
	for n in segments:
		var a := TAU * n / segments
		var b := TAU * (n + 1) / segments
		var p := centre + turn * (Vector3(cos(a), sin(a), 0.0) * radius)
		var q := centre + turn * (Vector3(cos(b), sin(b), 0.0) * radius)
		var middle := (p + q) * 0.5
		rod(kind, frame, middle + (p - middle) * 1.08, middle + (q - middle) * 1.08, thickness, color, finish, glow)


## A flat print facing the frame's -Z, `size` wide and tall.
func print_part(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, shape: Shape,
		phase := 0.0, turn := Basis.IDENTITY) -> void:
	var linear := trim.srgb_to_linear()
	_emit(Kind.PRINT, Transform3D(frame.basis * turn * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(size.x, size.y, 1.0)),
		frame * offset), field, Color(linear.r, linear.g, linear.b, float(shape) * 8.0 + clampf(phase, 0.0, 7.9)))


func _emit(kind: Kind, xform: Transform3D, color: Color, custom: Color) -> void:
	var b := xform.basis
	var o := xform.origin - _centre
	var data: Array = _rows[kind]
	var linear := color.srgb_to_linear()
	data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		linear.r, linear.g, linear.b, color.a, custom.r, custom.g, custom.b, custom.a])
	var box := Transform3D(b, o) * AABB(Vector3.ONE * -0.5, Vector3.ONE)
	_bounds[kind] = _bounds[kind].merge(box) if _counts[kind] > 0 else box
	_counts[kind] += 1


func label(text: String, at: Vector3, heading: float, pixel: float, tint: Color, font_size := 41,
		outline := Color(0, 0, 0, 0)) -> Label3D:
	var sign := Label3D.new()
	sign.font = _font()
	sign.text = text
	sign.position = at
	sign.rotation.y = heading
	sign.font_size = font_size
	sign.pixel_size = pixel
	sign.modulate = tint
	sign.double_sided = false
	sign.outline_size = 0
	if outline.a > 0.0:
		sign.outline_size = 8
		sign.outline_modulate = outline
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign.visibility_range_end = RANGE
	add_child(sign)
	census.labels += 1
	return sign


func _font() -> FontVariation:
	if _sign_font == null:
		_sign_font = FontVariation.new()
		_sign_font.base_font = SIGN_FONT
		_sign_font.variation_opentype = {"weight": 800}
	return _sign_font


func _prop() -> void:
	census.props += 1


func rng(a: int, b := 0, c := 0) -> RandomNumberGenerator:
	_random.seed = hash(Vector4i(_seed, a, b, c))
	return _random


static func pick(colors: Array, random: RandomNumberGenerator) -> Color:
	return Color(colors[random.randi() % colors.size()])


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _plan(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# --- Floor inlays ------------------------------------------------------------

## One up-facing inlay triangle at `lift` above the floor. Finish 0 rug,
## 0.5 terrazzo, 1 brass.
func inlay_tri(a: Vector2, b: Vector2, c: Vector2, color: Color, finish: float, lift: float) -> void:
	# Godot front faces wind clockwise seen from the front, here from above.
	var cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	var corners := PackedVector2Array([a, b, c] if cross > 0.0 else [a, c, b])
	var linear := color.srgb_to_linear()
	for corner in corners:
		_inlay.set_color(Color(linear.r, linear.g, linear.b, finish))
		_inlay.set_normal(Vector3.UP)
		_inlay.add_vertex(Vector3(corner.x, _floor + lift, corner.y) - _centre)
	_inlay_used = true


func inlay_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color, finish: float, lift: float) -> void:
	inlay_tri(a, b, c, color, finish, lift)
	inlay_tri(a, c, d, color, finish, lift)


func inlay_rect(centre: Vector2, size: Vector2, yaw: float, color: Color, finish: float, lift: float) -> void:
	var x := Vector2(cos(yaw), -sin(yaw)) * size.x * 0.5
	var z := Vector2(sin(yaw), cos(yaw)) * size.y * 0.5
	inlay_quad(centre - x - z, centre + x - z, centre + x + z, centre - x + z, color, finish, lift)


## A ring between `inner` and `outer` radii, or a disc when inner is zero.
func inlay_ring(centre: Vector2, inner: float, outer: float, color: Color, finish: float, lift: float,
		segments := 32) -> void:
	for n in segments:
		var a0 := TAU * n / segments
		var a1 := TAU * (n + 1) / segments
		var u0 := Vector2(cos(a0), sin(a0))
		var u1 := Vector2(cos(a1), sin(a1))
		if inner <= 0.0:
			inlay_tri(centre, centre + u0 * outer, centre + u1 * outer, color, finish, lift)
		else:
			inlay_quad(centre + u0 * inner, centre + u0 * outer, centre + u1 * outer, centre + u1 * inner,
				color, finish, lift)


## A border band along a chain edge, from `near` to `far` beyond the lane edge.
## Quads that would touch the lane or leave the room are skipped.
func inlay_lane_band(chain: Dictionary, side: float, near: float, far: float, color: Color, finish: float,
		lift: float, step := 1.3) -> void:
	var total: float = chain.length
	var count := maxi(1, ceili(total / step))
	var previous: Array[Vector2] = []
	for n in count + 1:
		var s := total * n / count
		var inner := _plan(lane_frame(chain, s, side, near).origin)
		var outer := _plan(lane_frame(chain, s, side, far).origin)
		var current: Array[Vector2] = [inner, outer]
		if not previous.is_empty():
			var ok := true
			for corner: Vector2 in [previous[0], previous[1], inner, outer]:
				if not _area.has_point(corner) or lane_gap(corner) < near * 0.6:
					ok = false
					break
				for rect in _blocked:
					if rect.has_point(corner):
						ok = false
						break
			if ok:
				inlay_quad(previous[0], previous[1], outer, inner, color, finish, lift)
		previous = current


# --- Flush -------------------------------------------------------------------

func _finish() -> void:
	var box := BoxMesh.new()
	var round := SphereMesh.new()
	round.radial_segments = 12
	round.rings = 6
	var bar := CylinderMesh.new()
	bar.top_radius = 0.5
	bar.bottom_radius = 0.5
	bar.height = 1.0
	bar.radial_segments = 10
	bar.rings = 0
	var cloth := PlaneMesh.new()
	cloth.size = Vector2.ONE
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 2
	cloth.subdivide_depth = 5
	var fine_round := SphereMesh.new()
	fine_round.radial_segments = 8
	fine_round.rings = 4
	var fine_bar := CylinderMesh.new()
	fine_bar.top_radius = 0.5
	fine_bar.bottom_radius = 0.5
	fine_bar.height = 1.0
	fine_bar.radial_segments = 6
	fine_bar.rings = 0
	_meshes = [box, round, bar, cloth, box, box, fine_round, fine_bar]
	var world_floor := (_world_transform() * Vector3(0.0, _floor, 0.0)).y
	var solid := ShaderMaterial.new()
	solid.resource_name = "Interior dressing paint"
	solid.shader = SOLID_SHADER
	solid.set_shader_parameter("floor_height", world_floor)
	var fine := ShaderMaterial.new()
	fine.resource_name = "Interior dressing fine paint"
	fine.shader = SOLID_SHADER
	fine.set_shader_parameter("floor_height", world_floor)
	fine.set_shader_parameter("fade_start", FINE_FADE.x)
	fine.set_shader_parameter("fade_end", FINE_FADE.y)
	var prints := ShaderMaterial.new()
	prints.resource_name = "Interior dressing prints"
	prints.shader = PRINT_SHADER
	var glass := StandardMaterial3D.new()
	glass.resource_name = "Interior dressing glass"
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.vertex_color_use_as_albedo = true
	glass.roughness = 0.08
	glass.metallic_specular = 0.75
	var materials: Array[Material] = [solid, solid, solid, prints, glass, fine, fine, fine]
	for kind in Kind.size():
		if _counts[kind] == 0:
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = _counts[kind]
		multimesh.buffer = PackedFloat32Array(_rows[kind])
		multimesh.custom_aabb = _bounds[kind].grow(0.25)
		var node := MultiMeshInstance3D.new()
		node.name = KIND_NAMES[kind]
		node.multimesh = multimesh
		node.material_override = materials[kind]
		node.position = _centre
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = RANGE
		add_child(node)
		census.parts += _counts[kind]
		census.batches += 1
	if _inlay_used:
		var inlay := ShaderMaterial.new()
		inlay.resource_name = "Interior floor inlays"
		inlay.shader = INLAY_SHADER
		var floor_node := MeshInstance3D.new()
		floor_node.name = "Interior floor inlays"
		floor_node.mesh = _inlay.commit()
		floor_node.material_override = inlay
		floor_node.position = _centre
		floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		floor_node.visibility_range_end = RANGE
		add_child(floor_node)
		census.batches += 1
	_rows.clear()


func _world_transform() -> Transform3D:
	var xform := Transform3D.IDENTITY
	var node: Node = self
	while node is Node3D:
		xform = (node as Node3D).transform * xform
		node = node.get_parent()
	return xform


# --- Shared props ------------------------------------------------------------

## A visitor standing or sitting at `at` in `frame`, facing the frame's -Z
## turned by `yaw`. `accent` colors held signs and caps.
func person(frame: Transform3D, at: Vector3, yaw: float, pose: Pose, random: RandomNumberGenerator,
		accent := Color(GOLD)) -> void:
	var kid := pose != Pose.SEATED and random.randf() < 0.1
	var size := random.randf_range(0.92, 1.06) * (0.72 if kid else 1.0)
	var body := Transform3D(frame.basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), frame * at)
	var skin := pick(SKIN, random)
	var outfit := pick(OUTFITS, random)
	var trousers := pick(TROUSERS, random)
	var hair := pick(HAIR, random)
	var shoes := Color("#2b2522") if random.randf() < 0.7 else Color(CREAM)
	if pose == Pose.CHEER or pose == Pose.SIGN:
		_hop = Vector2(random.randf_range(0.05, 0.1) * size, random.randf() * TAU)
	if pose == Pose.SEATED:
		part(Kind.FINE_BOX, body, Vector3(0, 0.56, -0.16), Vector3(0.34, 0.16, 0.46), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.27, -0.38), Vector3(0.3, 0.48, 0.14), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.04, -0.45), Vector3(0.3, 0.08, 0.24), shoes)
		part(Kind.FINE_BOX, body, Vector3(0, 0.94, 0.04), Vector3(0.42, 0.6, 0.24), outfit, Finish.FABRIC)
		part(Kind.FINE_ROUND, body, Vector3(0, 1.38, 0.04), Vector3(0.23, 0.26, 0.24), skin)
		part(Kind.FINE_ROUND, body, Vector3(0, 1.46, 0.06), Vector3(0.25, 0.15, 0.26), hair)
		for x: float in [-0.25, 0.25]:
			part(Kind.FINE_BOX, body, Vector3(x, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.FABRIC, 0.0,
				Basis(Vector3.RIGHT, 0.5))
		return
	for x: float in [-0.085, 0.085]:
		part(Kind.FINE_BOX, body, Vector3(x, 0.42, 0), Vector3(0.13, 0.8, 0.17), trousers, Finish.FABRIC)
	part(Kind.FINE_BOX, body, Vector3(0, 0.035, -0.03), Vector3(0.32, 0.07, 0.26), shoes)
	part(Kind.FINE_BOX, body, Vector3(0, 1.12, 0), Vector3(0.4, 0.6, 0.23), outfit, Finish.FABRIC)
	part(Kind.FINE_ROUND, body, Vector3(0, 1.57, 0), Vector3(0.22, 0.25, 0.23), skin)
	part(Kind.FINE_ROUND, body, Vector3(0, 1.645, 0.02), Vector3(0.24, 0.15, 0.25), hair)
	if random.randf() < 0.2:
		part(Kind.FINE_BOX, body, Vector3(0, 1.15, 0.17), Vector3(0.3, 0.38, 0.13), pick(GOODS, random), Finish.FABRIC)
	if random.randf() < 0.12:
		part(Kind.FINE_BOX, body, Vector3(0, 1.71, -0.04), Vector3(0.25, 0.06, 0.31), accent)
	match pose:
		Pose.CHEER:
			for x: float in [-0.3, 0.3]:
				part(Kind.FINE_BOX, body, Vector3(x, 1.6, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.FABRIC, 0.0,
					Basis(Vector3.BACK, -signf(x) * 0.35))
		Pose.SIGN:
			for x: float in [-0.13, 0.13]:
				part(Kind.FINE_BOX, body, Vector3(x, 1.64, -0.04), Vector3(0.09, 0.56, 0.1), outfit)
			part(Kind.FINE_BOX, body, Vector3(0, 2.02, -0.07), Vector3(0.66, 0.42, 0.02), Color(CREAM))
			part(Kind.FINE_BOX, body, Vector3(0, 2.02, -0.085), Vector3(0.56, 0.32, 0.02), accent)
		Pose.PHONE:
			part(Kind.FINE_BOX, body, Vector3(-0.255, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.FABRIC)
			part(Kind.FINE_BOX, body, Vector3(0.24, 1.2, -0.08), Vector3(0.09, 0.4, 0.1), outfit, Finish.FABRIC, 0.0,
				Basis(Vector3.RIGHT, 0.9))
			part(Kind.FINE_BOX, body, Vector3(0.2, 1.38, -0.24), Vector3(0.07, 0.13, 0.015), Color("#9fd3ff"),
				Finish.GLOSS, 0.7)
		Pose.POINT:
			part(Kind.FINE_BOX, body, Vector3(-0.255, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.FABRIC)
			part(Kind.FINE_BOX, body, Vector3(0.26, 1.36, -0.22), Vector3(0.09, 0.56, 0.1), outfit, Finish.FABRIC, 0.0,
				Basis(Vector3.RIGHT, 1.35))
		_:
			for x: float in [-0.255, 0.255]:
				part(Kind.FINE_BOX, body, Vector3(x, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.FABRIC)
	_hop = Vector2.ZERO


## A lively spectator pose: mostly standing, cheering and phone filming.
static func crowd_pose(random: RandomNumberGenerator, signs := 0.12) -> Pose:
	var roll := random.randf()
	if roll < signs:
		return Pose.SIGN
	if roll < signs + 0.3:
		return Pose.CHEER
	if roll < signs + 0.48:
		return Pose.PHONE
	if roll < signs + 0.53:
		return Pose.POINT
	return Pose.STAND


## Two to four visitors chatting in a ring around `centre`, each where it
## fits. Returns how many found room.
func chat_group(centre: Vector2, count: int, random: RandomNumberGenerator, margin := CLEARANCE) -> int:
	var placed := 0
	var start := random.randf() * TAU
	for n in count:
		var angle := start + TAU * n / count + random.randf_range(-0.25, 0.25)
		var p := centre + Vector2.from_angle(angle) * random.randf_range(0.42, 0.6)
		var roll := random.randf()
		if not take(p, 0.27, margin):
			continue
		var pose := Pose.PHONE if roll < 0.25 else (Pose.POINT if roll < 0.35 else Pose.STAND)
		person(spot(p, aim(p, centre) + random.randf_range(-0.25, 0.25)), Vector3.ZERO, 0.0, pose, random)
		placed += 1
	if placed > 0:
		_prop()
	return placed


## A brass stanchion post at the frame origin.
func stanchion(frame: Transform3D) -> void:
	part(Kind.ROD, frame, Vector3(0, 0.02, 0), Vector3(0.32, 0.04, 0.32), Color(IRON), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.48, 0), Vector3(0.05, 0.92, 0.05), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROUND, frame, Vector3(0, 0.96, 0), Vector3(0.09, 0.09, 0.09), Color(BRASS), Finish.METAL)


## A sagging velvet rope between two stanchion tops in room space.
func rope(a: Vector3, b: Vector3, color: Color) -> void:
	var middle := (a + b) * 0.5 + Vector3.DOWN * 0.1
	rod(Kind.FINE_ROD, Transform3D.IDENTITY, a, middle, 0.035, color, Finish.FABRIC)
	rod(Kind.FINE_ROD, Transform3D.IDENTITY, middle, b, 0.035, color, Finish.FABRIC)


## A low printed board on feet between floor points `a` and `b` in room space,
## facing away from `away`, with chevrons running along `travel`. Its top
## stays under the stanchion ropes so the posts keep their rhythm.
func lane_board(a: Vector3, b: Vector3, away: Vector3, travel: Vector3, field: Color, trim: Color) -> void:
	var long := Vector2(b.x - a.x, b.z - a.z).length() - 0.2
	if long < 0.6:
		return
	_prop()
	var along := _flat(b - a)
	if along.cross(Vector3.UP).dot(away) < 0.0:
		along = -along
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (a + b) * 0.5)
	var phase := 4.5 if travel.dot(along) > 0.0 else 0.5
	part(Kind.BOX, frame, Vector3(0, 0.41, 0.035), Vector3(long + 0.06, 0.62, 0.05), Color(IRON), Finish.METAL)
	print_part(frame, Vector3(0, 0.41, 0), Vector2(long, 0.54), field, trim, Shape.LANE, phase)
	for x: float in [-long * 0.5 + 0.2, long * 0.5 - 0.2]:
		part(Kind.BOX, frame, Vector3(x, 0.05, 0), Vector3(0.08, 0.1, 0.36), Color(IRON), Finish.METAL)


func planter(frame: Transform3D, random: RandomNumberGenerator, long := 1.6) -> void:
	_prop()
	var green := pick(LEAVES, random)
	part(Kind.BOX, frame, Vector3(0, 0.3, 0), Vector3(long, 0.6, 0.62), Color(DARK_WOOD), Finish.PAINT)
	part(Kind.BOX, frame, Vector3(0, 0.61, 0), Vector3(long + 0.06, 0.04, 0.68), Color(BRASS), Finish.METAL)
	var lobes := maxi(2, roundi(long / 0.5))
	for n in lobes:
		var x := (n - (lobes - 1) * 0.5) * (long / lobes)
		var size := random.randf_range(0.45, 0.6)
		part(Kind.ROUND, frame, Vector3(x, 0.72 + size * 0.3, random.randf_range(-0.08, 0.08)),
			Vector3(size, size * 0.9, size), green.lightened(random.randf_range(0.0, 0.12)), Finish.LEAF)
	for n in 3:
		part(Kind.FINE_ROUND, frame, Vector3(random.randf_range(-long * 0.4, long * 0.4), 1.02, random.randf_range(-0.2, 0.2)),
			Vector3(0.12, 0.12, 0.12), pick(BLOOMS, random))


func potted_tree(frame: Transform3D, random: RandomNumberGenerator, height := 2.6) -> void:
	_prop()
	var green := pick(LEAVES, random)
	part(Kind.ROD, frame, Vector3(0, 0.3, 0), Vector3(0.62, 0.6, 0.62), Color("#e9e2d2"), Finish.STONE)
	part(Kind.ROD, frame, Vector3(0, 0.61, 0), Vector3(0.66, 0.04, 0.66), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.6 + height * 0.3, 0), Vector3(0.07, height * 0.6, 0.07), Color("#6b5340"))
	for n in 4:
		var angle := TAU * n / 4.0 + random.randf() * 0.6
		var reach := random.randf_range(0.18, 0.32)
		var size := random.randf_range(0.6, 0.85)
		part(Kind.ROUND, frame, Vector3(cos(angle) * reach, height * 0.78 + random.randf_range(-0.2, 0.25), sin(angle) * reach),
			Vector3(size, size * 0.85, size), green.lightened(random.randf_range(0.0, 0.14)), Finish.LEAF)


func bench(frame: Transform3D, random: RandomNumberGenerator, seated := 0, long := 1.8) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.45, 0), Vector3(long, 0.07, 0.48), Color(WOOD))
	part(Kind.BOX, frame, Vector3(0, 0.74, 0.25), Vector3(long, 0.34, 0.06), Color(WOOD), Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, 0.16))
	for x: float in [-long * 0.44, long * 0.44]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.22, 0.02), Vector3(0.06, 0.44, 0.44), Color(IRON), Finish.METAL)
	for n in seated:
		person(frame, Vector3(-long * 0.25 + n * long * 0.5, 0, 0.06), 0.0, Pose.SEATED, random)


## A lit display case with a showpiece; `item` 0 trophy, 1 model, 2 books, 3 gear.
func display_case(frame: Transform3D, random: RandomNumberGenerator, item: int) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.45, 0), Vector3(1.3, 0.9, 0.7), Color(DARK_WOOD))
	part(Kind.BOX, frame, Vector3(0, 0.915, 0), Vector3(1.34, 0.03, 0.74), Color(BRASS), Finish.METAL)
	part(Kind.GLASS, frame, Vector3(0, 1.36, 0), Vector3(1.24, 0.86, 0.64), Color(0.82, 0.92, 0.95, 0.16))
	part(Kind.BOX, frame, Vector3(0, 1.8, 0), Vector3(1.3, 0.05, 0.7), Color(DARK_WOOD))
	part(Kind.BOX, frame, Vector3(0, 1.77, 0), Vector3(1.0, 0.02, 0.4), Color("#fff3d6"), Finish.PAINT, 0.9)
	var gold := Color(GOLD)
	match item:
		0:
			part(Kind.ROD, frame, Vector3(0, 1.0, 0), Vector3(0.26, 0.14, 0.26), Color(INK), Finish.GLOSS)
			part(Kind.FINE_ROD, frame, Vector3(0, 1.17, 0), Vector3(0.05, 0.22, 0.05), gold, Finish.METAL)
			part(Kind.ROUND, frame, Vector3(0, 1.38, 0), Vector3(0.3, 0.26, 0.3), gold, Finish.METAL)
			for x: float in [-0.17, 0.17]:
				part(Kind.FINE_ROD, frame, Vector3(x, 1.4, 0), Vector3(0.04, 0.16, 0.04), gold, Finish.METAL)
		1:
			# A small original kart model.
			part(Kind.BOX, frame, Vector3(0, 1.04, 0), Vector3(0.62, 0.1, 0.3), pick(GOODS, random), Finish.GLOSS)
			part(Kind.BOX, frame, Vector3(0.08, 1.12, 0), Vector3(0.18, 0.1, 0.22), Color(INK), Finish.GLOSS)
			for x: float in [-0.22, 0.22]:
				for z: float in [-0.17, 0.17]:
					part(Kind.FINE_ROD, frame, Vector3(x, 1.03, z), Vector3(0.12, 0.05, 0.12), Color(INK), Finish.PAINT, 0.0,
						Basis(Vector3.RIGHT, PI * 0.5))
		2:
			for n in 5:
				part(Kind.FINE_BOX, frame, Vector3(-0.4 + n * 0.2, 1.08, 0), Vector3(0.14, 0.3 + 0.04 * (n % 3), 0.22),
					pick(GOODS, random))
		_:
			part(Kind.ROD, frame, Vector3(0, 1.25, 0), Vector3(0.56, 0.08, 0.56), Color(BRASS), Finish.METAL, 0.0,
				Basis(Vector3.RIGHT, PI * 0.5))
			for n in 8:
				var turn := Basis(Vector3.BACK, TAU * n / 8.0)
				part(Kind.FINE_BOX, frame, Vector3(0, 1.25, 0) + turn * Vector3(0, 0.31, 0), Vector3(0.1, 0.1, 0.07),
					Color(BRASS), Finish.METAL, 0.0, turn)
	part(Kind.FINE_BOX, frame, Vector3(0, 0.62, -0.36), Vector3(0.5, 0.14, 0.02), Color(CREAM), Finish.PAINT, 0.25)


## A lit information kiosk with a screen facing -Z.
func kiosk(frame: Transform3D, screen: Color) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.06, 0), Vector3(0.7, 0.12, 0.5), Color(IRON), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 0.95, 0.04), Vector3(0.56, 1.7, 0.2), Color("#3a3f45"), Finish.GLOSS)
	part(Kind.BOX, frame, Vector3(0, 1.22, -0.065), Vector3(0.46, 0.78, 0.02), screen, Finish.GLOSS, 1.1)
	part(Kind.BOX, frame, Vector3(0, 1.75, 0.04), Vector3(0.58, 0.16, 0.22), Color(GOLD), Finish.PAINT, 0.35)


## A double-sided easel or poster board, `size` wide and tall, facing -Z.
func poster_stand(frame: Transform3D, random: RandomNumberGenerator, size := Vector2(1.1, 1.4), field := Color(),
		trim := Color()) -> void:
	_prop()
	if field.a == 0.0:
		field = pick(SIGNS, random)
	if trim.a == 0.0:
		trim = pick(GOODS, random)
	var top := 0.75 + size.y
	for x: float in [-size.x * 0.5 - 0.03, size.x * 0.5 + 0.03]:
		part(Kind.FINE_BOX, frame, Vector3(x, top * 0.5, 0), Vector3(0.05, top, 0.05), Color(IRON), Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 0.02, 0), Vector3(0.08, 0.04, 0.5), Color(IRON), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 0.75 + size.y * 0.5, 0), Vector3(size.x, size.y, 0.025), Color("#e8e2d4"))
	for face: float in [-1.0, 1.0]:
		print_part(frame, Vector3(0, 0.75 + size.y * 0.5, face * 0.016), size * 0.94, field, trim, Shape.POSTER,
			random.randf() * 7.9, Basis(Vector3.UP, 0.0 if face < 0.0 else PI))


## A roll-up banner on a foot, facing -Z.
func rollup(frame: Transform3D, random: RandomNumberGenerator, field: Color, trim: Color) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.05, 0), Vector3(0.86, 0.1, 0.24), Color("#c9c4bb"), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0.0, 1.05, 0.06), Vector3(0.03, 2.0, 0.03), Color("#c9c4bb"), Finish.METAL)
	print_part(frame, Vector3(0, 1.1, 0), Vector2(0.8, 1.95), field, trim, Shape.PANEL, random.randf() * 7.9)


func bin_pair(frame: Transform3D) -> void:
	_prop()
	var colors := [Color("#2f4a3a"), Color("#2b4e7a")]
	for n in 2:
		var x := -0.28 + n * 0.56
		part(Kind.ROD, frame, Vector3(x, 0.45, 0), Vector3(0.46, 0.9, 0.46), colors[n], Finish.GLOSS)
		part(Kind.ROD, frame, Vector3(x, 0.92, 0), Vector3(0.48, 0.05, 0.48), Color("#c9c4bb"), Finish.METAL)


## A small round café table with chairs and, sometimes, guests.
func cafe_set(frame: Transform3D, random: RandomNumberGenerator, guests: int) -> void:
	_prop()
	part(Kind.ROD, frame, Vector3(0, 0.74, 0), Vector3(0.9, 0.04, 0.9), Color(CREAM), Finish.STONE)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.37, 0), Vector3(0.07, 0.72, 0.07), Color(IRON), Finish.METAL)
	part(Kind.ROD, frame, Vector3(0, 0.02, 0), Vector3(0.5, 0.04, 0.5), Color(IRON), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0.12, 0.83, 0.05), Vector3(0.09, 0.14, 0.09), Color("#f4f1de"), Finish.GLOSS)
	part(Kind.FINE_ROUND, frame, Vector3(-0.15, 0.8, -0.1), Vector3(0.18, 0.1, 0.18), pick(BLOOMS, random))
	var seats := 3
	var turn0 := random.randf() * TAU
	for n in seats:
		var angle := turn0 + TAU * n / seats
		var chair := Transform3D(frame.basis * Basis(Vector3.UP, angle), frame * (Basis(Vector3.UP, angle) * Vector3(0, 0, 0.78)))
		part(Kind.BOX, chair, Vector3(0, 0.46, 0), Vector3(0.42, 0.05, 0.42), Color(DEEP_GOLD))
		part(Kind.BOX, chair, Vector3(0, 0.72, 0.19), Vector3(0.42, 0.46, 0.04), Color(DEEP_GOLD))
		for x: float in [-0.18, 0.18]:
			for z: float in [-0.18, 0.18]:
				part(Kind.FINE_BOX, chair, Vector3(x, 0.22, z), Vector3(0.035, 0.44, 0.035), Color(IRON), Finish.METAL)
		if n < guests:
			person(chair, Vector3(0, 0, 0.04), 0.0, Pose.SEATED, random)


## A pendant lamp hanging from the ceiling to `drop` above the floor.
func pendant(at: Vector2, ceiling: float, drop: float, shade: Color, size := 0.42) -> void:
	_prop()
	var top := Vector3(at.x, ceiling, at.y)
	var bottom := Vector3(at.x, _floor + drop, at.y)
	rod(Kind.FINE_ROD, Transform3D.IDENTITY, top, bottom + Vector3.UP * size * 0.4, 0.02, Color(IRON))
	part(Kind.ROUND, Transform3D.IDENTITY, bottom, Vector3(size, size * 0.86, size), shade, Finish.GLOSS, 1.2)
	part(Kind.ROD, Transform3D.IDENTITY, bottom + Vector3.UP * size * 0.46, Vector3(size * 0.4, 0.06, size * 0.4),
		Color(BRASS), Finish.METAL)


## A ceiling-hung banner, `size` wide and tall, with its top bar at `top`.
func hanging_banner(at: Vector2, yaw: float, top: float, size: Vector2, field: Color, trim: Color,
		ceiling: float, shape := Shape.BANNER, phase := 0.0) -> void:
	_prop()
	var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, top, at.y))
	part(Kind.FINE_ROD, frame, Vector3.ZERO, Vector3(0.04, size.x + 0.12, 0.04), Color(BRASS), Finish.METAL, 0.0,
		Basis(Vector3.BACK, PI * 0.5))
	for x: float in [-size.x * 0.42, size.x * 0.42]:
		rod(Kind.FINE_ROD, frame, Vector3(x, 0.0, 0), Vector3(x, ceiling - top, 0), 0.012, Color(IRON))
	print_part(frame, Vector3(0, -size.y * 0.5 - 0.02, 0), size, field, trim, shape, phase)


## Pennants strung from `a` to `b` in room space with `sag`. Pennants are
## skipped where they would hang low over the lane.
func pennant_string(a: Vector3, b: Vector3, sag: float, spacing: float, size: Vector2, colors: Array,
		trim: Color, low_limit: float) -> void:
	var span := Vector2(b.x - a.x, b.z - a.z).length()
	var count := maxi(2, ceili(span / spacing))
	var yaw := atan2(-(b.z - a.z), b.x - a.x)
	var previous := a
	for n in count + 1:
		var t := float(n) / count
		var point := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		if n > 0 and n % 3 == 0 or n == count:
			rod(Kind.FINE_ROD, Transform3D.IDENTITY, previous, point, 0.015, Color("#d8d0bf"), Finish.PAINT)
			previous = point
		if n == count:
			break
		var frame := Transform3D(Basis(Vector3.UP, yaw), point)
		if point.y - size.y < low_limit:
			continue
		var p := Vector2(point.x, point.z)
		if lane_gap(p) < 0.6 and not _crosses_lane(p, b - a):
			continue
		print_part(frame, Vector3(0, -size.y * 0.5, 0), size, Color(colors[n % colors.size()]), trim, Shape.PENNANT,
			fmod(n * 0.73, 7.9))
	_prop()


# True when a string with `direction` crosses the lane near `p` instead of
# running along it.
func _crosses_lane(p: Vector2, direction: Vector3) -> bool:
	var lane := lane_cross(p)
	var forward := -lane.basis.z.normalized()
	var flat := _flat(direction)
	return absf(forward.dot(flat)) < 0.6


## A painted sign board with a metal rim, its face toward the frame's -Z.
func sign_board(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color) -> void:
	part(Kind.BOX, frame, offset + Vector3(0, 0, 0.03), Vector3(size.x + 0.12, size.y + 0.12, 0.05), trim, Finish.METAL)
	part(Kind.BOX, frame, offset, Vector3(size.x, size.y, 0.03), field)


## A sign board titled with `text` in capitals up to `cap` tall, shrunk to fit
## the board.
func titled_board(frame: Transform3D, offset: Vector3, size: Vector2, text: String, cap: float,
		ink := Color(GOLD), field := Color(INK), trim := Color(GOLD)) -> Label3D:
	_prop()
	sign_board(frame, offset, size, field, trim)
	var pixel := cap / (CAP_RATIO * SIGN_SIZE)
	var wide := _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_SIZE).x
	if wide > 0.0:
		pixel = minf(pixel, (size.x - 0.3) / wide)
	return label(text, frame * (offset + Vector3(0, 0, -0.03)), facing(frame), pixel, ink, SIGN_SIZE)


## A titled board hung on two rods from the ceiling, its top at `top`.
func hanging_sign(at: Vector2, yaw: float, top: float, size: Vector2, text: String, cap: float, ceiling: float,
		ink := Color(GOLD), field := Color(INK), trim := Color(GOLD)) -> Label3D:
	var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, top, at.y))
	for x: float in [-size.x * 0.42, size.x * 0.42]:
		rod(Kind.FINE_ROD, frame, Vector3(x, 0.0, 0.03), Vector3(x, ceiling - top, 0.03), 0.012, Color(IRON))
	return titled_board(frame, Vector3(0, -size.y * 0.5 - 0.06, 0), size, text, cap, ink, field, trim)


## A sofa facing -Z with optional seated guests.
func sofa(frame: Transform3D, random: RandomNumberGenerator, color: Color, long := 2.2, guests := 0) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.24, 0), Vector3(long, 0.34, 0.86), color.darkened(0.15), Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.46, -0.04), Vector3(long - 0.3, 0.12, 0.72), color, Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.7, 0.34), Vector3(long, 0.56, 0.2), color.darkened(0.08), Finish.FABRIC)
	for x: float in [-long * 0.5 + 0.1, long * 0.5 - 0.1]:
		part(Kind.BOX, frame, Vector3(x, 0.52, 0), Vector3(0.2, 0.36, 0.86), color.darkened(0.12), Finish.FABRIC)
	for n in guests:
		person(frame, Vector3(-long * 0.22 + n * long * 0.44, 0, 0.0), 0.0, Pose.SEATED, random)


func floor_lamp(frame: Transform3D) -> void:
	_prop()
	part(Kind.ROD, frame, Vector3(0, 0.02, 0), Vector3(0.36, 0.04, 0.36), Color(IRON), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.8, 0), Vector3(0.035, 1.56, 0.035), Color(BRASS), Finish.METAL)
	part(Kind.ROD, frame, Vector3(0, 1.66, 0), Vector3(0.44, 0.3, 0.44), Color("#f6e7c8"), Finish.FABRIC, 0.9)


## A wall print with a frame, its face toward the frame's -Z.
func wall_print(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, shape: Shape,
		phase := 0.0, border := Color(DARK_WOOD)) -> void:
	_prop()
	part(Kind.BOX, frame, offset + Vector3(0, 0, 0.012), Vector3(size.x + 0.08, size.y + 0.08, 0.02), border)
	print_part(frame, offset, size, field, trim, shape, phase)


## An upholstered armchair facing -Z, sometimes with a reader.
func armchair(frame: Transform3D, random: RandomNumberGenerator, color: Color, guest := false) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.22, 0), Vector3(0.84, 0.3, 0.8), color.darkened(0.15), Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.42, -0.05), Vector3(0.58, 0.12, 0.66), color, Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.7, 0.32), Vector3(0.84, 0.66, 0.18), color.darkened(0.08), Finish.FABRIC)
	for x: float in [-0.36, 0.36]:
		part(Kind.BOX, frame, Vector3(x, 0.5, 0), Vector3(0.14, 0.34, 0.8), color.darkened(0.12), Finish.FABRIC)
	if guest:
		person(frame, Vector3(0, 0, 0.04), 0.0, Pose.SEATED, random)


## A low table with a few books and cups on top, its long side along X.
func coffee_table(frame: Transform3D, random: RandomNumberGenerator, size := Vector2(1.1, 0.6)) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.4, 0), Vector3(size.x, 0.05, size.y), Color(DARK_WOOD))
	for x: float in [-size.x * 0.42, size.x * 0.42]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.19, 0), Vector3(0.06, 0.38, size.y * 0.8), Color(IRON), Finish.METAL)
	for n in 3:
		var turn := Basis(Vector3.UP, random.randf_range(-0.4, 0.4))
		part(Kind.FINE_BOX, frame, Vector3(-size.x * 0.25, 0.445 + n * 0.04, 0.02), Vector3(0.3, 0.04, 0.22),
			pick(GOODS, random), Finish.PAINT, 0.0, turn)
	part(Kind.FINE_ROD, frame, Vector3(size.x * 0.22, 0.48, -0.06), Vector3(0.08, 0.11, 0.08), Color(CREAM), Finish.GLOSS)


## A woven rug inlay with a border, a diamond and a centre square.
func rug(centre: Vector2, size: Vector2, yaw: float, field: Color, border: Color, motif: Color) -> void:
	inlay_rect(centre, size, yaw, border, 0.0, RUG_LIFT)
	inlay_rect(centre, size - Vector2(0.32, 0.32), yaw, field, 0.0, RUG_LIFT + 0.002)
	var x := Vector2(cos(yaw), -sin(yaw)) * (size.x * 0.5 - 0.5)
	var z := Vector2(sin(yaw), cos(yaw)) * (size.y * 0.5 - 0.5)
	inlay_quad(centre - x, centre - z, centre + x, centre + z, motif, 0.0, RUG_LIFT + 0.004)
	inlay_rect(centre, Vector2(0.56, 0.56), yaw + PI * 0.25, border, 0.0, RUG_LIFT + 0.006)


## A cup trophy `height` tall standing at `at` in frame space.
func trophy(frame: Transform3D, at: Vector3, height: float, metal: Color) -> void:
	var s := height
	part(Kind.FINE_BOX, frame, at + Vector3(0, s * 0.08, 0), Vector3(s * 0.42, s * 0.16, s * 0.42), Color(INK), Finish.GLOSS)
	part(Kind.FINE_ROD, frame, at + Vector3(0, s * 0.3, 0), Vector3(s * 0.09, s * 0.3, s * 0.09), metal, Finish.METAL)
	part(Kind.FINE_ROUND, frame, at + Vector3(0, s * 0.62, 0), Vector3(s * 0.46, s * 0.5, s * 0.46), metal, Finish.METAL)
	part(Kind.FINE_ROD, frame, at + Vector3(0, s * 0.86, 0), Vector3(s * 0.48, s * 0.05, s * 0.48), metal, Finish.METAL)
	for x: float in [-0.27, 0.27]:
		part(Kind.FINE_ROUND, frame, at + Vector3(x * s, s * 0.66, 0), Vector3(s * 0.08, s * 0.26, s * 0.18), metal,
			Finish.METAL)


## A lit, glazed trophy cabinet `long` wide against a wall, facing -Z.
func trophy_cabinet(frame: Transform3D, random: RandomNumberGenerator, long := 3.0) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.42, 0), Vector3(long, 0.84, 0.5), Color(DARK_WOOD))
	part(Kind.BOX, frame, Vector3(0, 0.6, -0.255), Vector3(long - 0.3, 0.1, 0.02), Color(GOLD), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 1.5, 0.22), Vector3(long, 1.32, 0.06), Color("#2c2a33"), Finish.FABRIC)
	part(Kind.GLASS, frame, Vector3(0, 1.5, -0.02), Vector3(long - 0.06, 1.32, 0.44), Color(0.82, 0.92, 0.95, 0.14))
	part(Kind.BOX, frame, Vector3(0, 2.21, 0), Vector3(long + 0.06, 0.1, 0.54), Color(DARK_WOOD))
	part(Kind.BOX, frame, Vector3(0, 2.15, -0.04), Vector3(long - 0.2, 0.02, 0.28), Color("#fff3d6"), Finish.PAINT, 1.0)
	var bays := maxi(1, roundi(long / 1.0))
	for n in bays + 1:
		part(Kind.BOX, frame, Vector3(-long * 0.5 + n * long / bays, 1.5, 0), Vector3(0.05, 1.32, 0.5), Color(DARK_WOOD))
	var colors := [Color(GOLD), Color("#d9dadc"), Color("#c98b4f"), Color(GOLD)]
	for level in 2:
		var y := 0.84 + level * 0.66
		if level > 0:
			part(Kind.BOX, frame, Vector3(0, y, 0), Vector3(long - 0.1, 0.025, 0.42), Color("#dfe9ea"), Finish.GLOSS)
		var count := maxi(2, floori(long / 0.42))
		for n in count:
			var x := -long * 0.5 + (n + 0.5) * long / count
			trophy(frame, Vector3(x, y + 0.013, 0.02), random.randf_range(0.3, 0.5), pick(colors, random))
	for n in bays:
		part(Kind.FINE_BOX, frame, Vector3(-long * 0.5 + (n + 0.5) * long / bays, 0.36, -0.255), Vector3(0.36, 0.12, 0.02),
			Color(BRASS), Finish.METAL)


## A tall bookcase against a wall facing -Z, stocked with spines.
func bookcase(frame: Transform3D, random: RandomNumberGenerator, long := 1.8, height := 2.1) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, height * 0.5, 0.17), Vector3(long, height, 0.04), Color(DARK_WOOD))
	for x: float in [-long * 0.5, long * 0.5]:
		part(Kind.BOX, frame, Vector3(x, height * 0.5, 0), Vector3(0.05, height, 0.38), Color(WOOD))
	var shelves := maxi(3, floori(height / 0.42))
	for level in shelves + 1:
		var y := 0.06 + level * (height - 0.1) / shelves
		part(Kind.BOX, frame, Vector3(0, y, 0), Vector3(long, 0.04, 0.38), Color(WOOD))
		if level == shelves:
			break
		var x := -long * 0.5 + 0.05
		while x < long * 0.5 - 0.12:
			var width := random.randf_range(0.1, 0.3)
			width = minf(width, long * 0.5 - 0.05 - x)
			var tall := random.randf_range(0.22, 0.32)
			part(Kind.FINE_BOX, frame, Vector3(x + width * 0.5, y + 0.02 + tall * 0.5, 0.02), Vector3(width - 0.01, tall, 0.26),
				pick(GOODS, random).darkened(random.randf_range(0.1, 0.4)), Finish.FABRIC)
			x += width + random.randf_range(0.0, 0.08)


## A staffed information desk facing -Z with a stone top, a lit fascia and
## brochure racks.
func info_desk(frame: Transform3D, random: RandomNumberGenerator, long := 2.6, staff := 1) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.52, 0), Vector3(long, 1.04, 0.6), Color(DARK_WOOD))
	part(Kind.BOX, frame, Vector3(0, 0.78, -0.305), Vector3(long, 0.08, 0.02), Color(GOLD), Finish.PAINT, 0.6)
	part(Kind.BOX, frame, Vector3(0, 1.065, -0.02), Vector3(long + 0.12, 0.05, 0.72), Color(CREAM), Finish.STONE)
	for x: float in [-long * 0.5, long * 0.5]:
		part(Kind.BOX, frame, Vector3(x, 0.52, 0), Vector3(0.08, 1.04, 0.64), Color(BRASS), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 0.38, 1.0), Vector3(long - 0.2, 0.76, 0.4), Color("#3a3f45"))
	for n in 2:
		var x := (n - 0.5) * long * 0.5
		part(Kind.BOX, frame, Vector3(x, 1.28, 0.12), Vector3(0.5, 0.32, 0.04), Color(INK), Finish.GLOSS)
		part(Kind.FINE_BOX, frame, Vector3(x, 1.28, 0.098), Vector3(0.44, 0.26, 0.01), Color("#9fd3ff"), Finish.GLOSS, 0.8)
		part(Kind.FINE_BOX, frame, Vector3(x, 1.12, 0.14), Vector3(0.06, 0.1, 0.06), Color(INK))
	for n in 4:
		var turn := Basis(Vector3.RIGHT, -0.3)
		part(Kind.FINE_BOX, frame, Vector3(-long * 0.42 + n * 0.16, 1.16, -0.24), Vector3(0.13, 0.18, 0.03), pick(SIGNS, random),
			Finish.PAINT, 0.0, turn)
	for n in staff:
		person(frame, Vector3((n - (staff - 1) * 0.5) * long * 0.45, 0, 0.55), random.randf_range(-0.2, 0.2),
			Pose.STAND, random, Color(GOLD))


## A coffee cart facing -Z: counter, espresso machine, cups, a striped awning,
## a menu board, lit or titled, and a barista behind.
func coffee_cart(frame: Transform3D, random: RandomNumberGenerator, field: Color, trim: Color, title := "") -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.62, 0), Vector3(2.0, 0.84, 0.9), field, Finish.GLOSS)
	part(Kind.BOX, frame, Vector3(0, 0.66, -0.455), Vector3(2.0, 0.14, 0.02), trim, Finish.PAINT, 0.35)
	part(Kind.BOX, frame, Vector3(0, 1.065, 0), Vector3(2.12, 0.05, 1.02), Color(DARK_WOOD))
	for x: float in [-0.74, 0.74]:
		part(Kind.ROD, frame, Vector3(x, 0.18, -0.3), Vector3(0.36, 0.1, 0.36), Color(INK), Finish.PAINT, 0.0,
			Basis(Vector3.BACK, PI * 0.5))
		part(Kind.FINE_ROD, frame, Vector3(x, 0.18, -0.36), Vector3(0.16, 0.03, 0.16), Color("#c9c4bb"), Finish.METAL, 0.0,
			Basis(Vector3.RIGHT, PI * 0.5))
	part(Kind.BOX, frame, Vector3(-0.45, 1.32, 0.12), Vector3(0.62, 0.46, 0.44), Color("#c9c4bb"), Finish.METAL)
	part(Kind.BOX, frame, Vector3(-0.45, 1.57, 0.12), Vector3(0.64, 0.04, 0.46), Color(INK), Finish.GLOSS)
	for x: float in [-0.6, -0.3]:
		part(Kind.FINE_ROD, frame, Vector3(x, 1.12, -0.14), Vector3(0.05, 0.12, 0.05), Color(INK), Finish.METAL)
	for n in 5:
		part(Kind.FINE_ROD, frame, Vector3(0.12 + n * 0.14, 1.15, -0.26), Vector3(0.08, 0.12, 0.08),
			Color(CREAM) if n % 2 == 0 else trim, Finish.GLOSS)
	part(Kind.FINE_BOX, frame, Vector3(0.62, 1.2, 0.18), Vector3(0.32, 0.24, 0.3), Color("#f4f1de"), Finish.GLOSS)
	for x: float in [-1.0, 1.0]:
		rod(Kind.FINE_ROD, frame, Vector3(x, 1.09, 0.42), Vector3(x, 2.34, 0.42), 0.05, Color(IRON))
	for n in 6:
		var x := -1.1 + (n + 0.5) * 2.2 / 6.0
		var stripe := trim if n % 2 == 0 else Color(CREAM)
		part(Kind.BOX, frame, Vector3(x, 2.28, -0.05), Vector3(2.2 / 6.0 + 0.01, 0.04, 1.34), stripe, Finish.FABRIC, 0.0,
			Basis(Vector3.RIGHT, -0.22))
		part(Kind.FINE_BOX, frame, Vector3(x, 2.07, -0.72), Vector3(2.2 / 6.0 - 0.02, 0.2, 0.02), stripe, Finish.FABRIC)
	var menu := random.randf() * 7.9
	if title.is_empty():
		print_part(frame, Vector3(0, 2.72, 0.42), Vector2(1.7, 0.56), Color(INK), trim, Shape.LIT_BOARD, menu)
		part(Kind.BOX, frame, Vector3(0, 2.72, 0.44), Vector3(1.78, 0.64, 0.03), Color(IRON), Finish.METAL)
	else:
		titled_board(frame, Vector3(0, 2.72, 0.42), Vector2(1.7, 0.56), title, 0.3, Color(CREAM), Color(INK), trim)
	person(frame, Vector3(0.35, 0, 0.78), 0.0, Pose.STAND, random, trim)
