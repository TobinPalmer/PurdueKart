extends RefCounted
## Roadside interpretations of the existing context footprints. Dimensions are in game metres.

enum Finish { BRICK, STONE, GLASS, METAL, ROOF, TILE }

# These indices correspond to the immutable building order in campus_layout.json.
const BUILDINGS := {
	17: "Grissom Hall",
	41: "St. Thomas Aquinas",
	44: "Krannert Building",
	46: "Materials and Electrical Engineering",
	207: "Physics Skywalk",
}
# Eave heights of the interpreted buildings, which replace their layout heights.
# Keep these in step with the builders below.
const EAVES := {17: 9.2, 41: 4.6, 44: 14.7, 46: 8.55, 207: 7.96}
# Undersides of the upper floors that bridge open ground.
const SOFFITS := {207: 5.45}
# Entrance bays as (first outline corner, last outline corner, half width). Each
# opening is centred between the two corners and dressing keeps clear of it.
const ENTRANCES := {
	17: [Vector3(5, 6, 4.0), Vector3(13, 14, 4.0)],
	41: [Vector3(2, 3, 3.6)],
	44: [Vector3(30, 31, 3.4)],
	46: [Vector3(4, 6, 3.6)],
}
const LIMESTONE := Color("#cab89a")
const BRONZE := Color("#393932")
const BLUE_GLASS := Color("#466876")
const DARK_GLASS := Color("#314a50")
const COPPER := Color("#394f4e")
const ROOF_GRAY := Color("#514c44")
const GRADE := -0.08

var _parent: Node3D
var _materials: Array[Material]
var _shell: Dictionary
var _detail: Dictionary
var _origin: Vector2
var _along: Vector2
var _outward: Vector2
var _width: float


func _init(parent: Node3D, materials: Array[Material]) -> void:
	_parent = parent
	_materials = materials


func build(index: int, outline: PackedVector2Array) -> void:
	_shell.clear()
	_detail.clear()
	match index:
		17: _grissom(outline)
		41: _church(outline)
		44: _krannert(outline)
		46: _msee(outline)
		207: _skywalk(outline)

	# One mesh per building and level of detail. Only fine frames and fittings
	# drop out at distance. The wall, window recesses and silhouette stay intact.
	_commit(_shell, BUILDINGS[index])
	_commit(_detail, BUILDINGS[index] + " fittings", 100.0)


func _commit(surfaces: Dictionary, label: String, distance := 0.0) -> void:
	if surfaces.is_empty():
		return
	var mesh := ArrayMesh.new()
	for finish: int in surfaces:
		var surface: SurfaceTool = surfaces[finish]
		surface.index()
		surface.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[finish])
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	if distance > 0.0:
		instance.visibility_range_end = distance
		instance.visibility_range_end_margin = 8.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(instance)


func _surface(finish: Finish, color: Color, detail: bool) -> SurfaceTool:
	var surfaces := _detail if detail else _shell
	if not surfaces.has(finish):
		var created := SurfaceTool.new()
		created.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[finish] = created
	var surface: SurfaceTool = surfaces[finish]
	surface.set_color(color.srgb_to_linear())
	return surface


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	for point in [a, b, c]:
		surface.set_normal(normal)
		surface.add_vertex(point)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		_triangle(surface, a, c, b, -normal)
		_triangle(surface, a, d, c, -normal)
	else:
		_triangle(surface, a, b, c, normal)
		_triangle(surface, a, c, d, normal)


func _face(outline: PackedVector2Array, edge: int) -> void:
	_origin = outline[edge]
	var end := outline[(edge + 1) % outline.size()]
	_along = _origin.direction_to(end)
	_width = _origin.distance_to(end)
	_outward = Vector2(_along.y, -_along.x)
	if Geometry2D.is_polygon_clockwise(outline):
		_outward = -_outward


func _vertex(x: float, y: float, depth: float) -> Vector3:
	var point := _origin + _along * x + _outward * depth
	return Vector3(point.x, y, point.y)


func _vector(direction: Vector2) -> Vector3:
	return Vector3(direction.x, 0.0, direction.y)


func _panel(finish: Finish, color: Color, rect: Rect2, depth := 0.0, detail := false) -> void:
	if not rect.has_area():
		return
	var surface := _surface(finish, color, detail)
	_quad(surface, _vertex(rect.position.x, rect.position.y, depth), _vertex(rect.end.x, rect.position.y, depth),
		_vertex(rect.end.x, rect.end.y, depth), _vertex(rect.position.x, rect.end.y, depth), _vector(_outward))


func _returns(surface: SurfaceTool, rect: Rect2, back: float, front: float, direction: float) -> void:
	var left := rect.position.x
	var right := rect.end.x
	var low := rect.position.y
	var high := rect.end.y
	_quad(surface, _vertex(left, low, back), _vertex(left, low, front),
		_vertex(left, high, front), _vertex(left, high, back), -_vector(_along) * direction)
	_quad(surface, _vertex(right, low, back), _vertex(right, low, front),
		_vertex(right, high, front), _vertex(right, high, back), _vector(_along) * direction)
	_quad(surface, _vertex(left, high, back), _vertex(left, high, front),
		_vertex(right, high, front), _vertex(right, high, back), Vector3.UP * direction)
	_quad(surface, _vertex(left, low, back), _vertex(left, low, front),
		_vertex(right, low, front), _vertex(right, low, back), Vector3.DOWN * direction)


func _trim(finish: Finish, color: Color, rect: Rect2, back: float, front: float, detail := false) -> void:
	_panel(finish, color, rect, front, detail)
	_returns(_surface(finish, color, detail), rect, back, front, 1.0)


func _roof(outline: PackedVector2Array, elevation: float, color: Color, normal := Vector3.UP) -> void:
	var surface := _surface(Finish.ROOF, color, false)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for i in range(0, triangles.size(), 3):
		var a := _at(outline[triangles[i]], elevation)
		var b := _at(outline[triangles[i + 1]], elevation)
		var c := _at(outline[triangles[i + 2]], elevation)
		if normal == Vector3.UP:
			_triangle(surface, a, b, c, normal)
		else:
			_triangle(surface, a, c, b, normal)


func _at(point: Vector2, elevation: float) -> Vector3:
	return Vector3(point.x, elevation, point.y)


func _band(finish: Finish, color: Color, low: float, high: float, depth: float) -> void:
	_trim(finish, color, Rect2(0, low, _width, high - low), -0.035, depth)


func _solid_row(finish: Finish, color: Color, low: float, high: float) -> void:
	_panel(finish, color, Rect2(0, low, _width, high - low))


func _window(rect: Rect2, glass: Color, reveal: Color, depth: float, lights: int, rails: int) -> void:
	# There is no wall face across the opening. The four jamb faces run back
	# to the glass and catch daylight independently at an oblique approach.
	_panel(Finish.GLASS, glass, rect, -depth)
	_returns(_surface(Finish.STONE, reveal, false), rect, -depth, 0.0, -1.0)
	for i in range(1, lights):
		var x := rect.position.x + rect.size.x * i / lights
		_trim(Finish.METAL, BRONZE, Rect2(x - 0.032, rect.position.y, 0.064, rect.size.y), -depth, -depth + 0.08, true)
	for i in range(1, rails):
		var y := rect.position.y + rect.size.y * i / rails
		_trim(Finish.METAL, BRONZE, Rect2(rect.position.x, y - 0.034, rect.size.x, 0.068), -depth, -depth + 0.06, true)


# A horizontal wall course with an evenly spaced opening schedule.
func _bays(finish: Finish, wall: Color, bottom: float, top: float, sill: float, head: float,
		pitch: float, fraction: float, depth: float, glass: Color, trim: Color,
		slips: bool, lights := 2, rails := 1) -> void:
	if _width < 3.1:
		_solid_row(finish, wall, bottom, top)
		return
	var count := maxi(1, roundi(_width / pitch))
	var spacing := _width / count
	var pane := spacing * fraction
	_solid_row(finish, wall, bottom, sill)
	_solid_row(finish, wall, head, top)
	var last := 0.0
	for i in count:
		var left := (i + 0.5) * spacing - pane * 0.5
		_panel(finish, wall, Rect2(last, sill, left - last, head - sill))
		_window(Rect2(left, sill, pane, head - sill), glass.lightened((i % 5) * 0.035), trim.darkened(0.36), depth, lights, rails)
		if slips:
			_trim(Finish.STONE, trim, Rect2(left - 0.13, sill - 0.14, pane + 0.26, 0.16), -0.03, 0.27)
			_trim(Finish.STONE, trim, Rect2(left - 0.08, head - 0.015, pane + 0.16, 0.15), -0.01, 0.12)
		last = left + pane
	_panel(finish, wall, Rect2(last, sill, _width - last, head - sill))


func _portal(wall: Color, width: float, top: float, depth: float) -> void:
	var left := (_width - width) * 0.5
	var right := left + width
	_panel(Finish.BRICK, wall, Rect2(0, GRADE, left, top - GRADE))
	_panel(Finish.BRICK, wall, Rect2(right, GRADE, left, top - GRADE))
	_window(Rect2(left, 0.12, width, top - 0.44), DARK_GLASS, LIMESTONE.darkened(0.22), depth, 4, 2)
	_trim(Finish.STONE, LIMESTONE, Rect2(left - 0.23, 0.0, 0.25, top - 0.2), -0.03, 0.20)
	_trim(Finish.STONE, LIMESTONE, Rect2(right - 0.02, 0.0, 0.25, top - 0.2), -0.03, 0.20)
	_trim(Finish.STONE, LIMESTONE, Rect2(left - 0.27, top - 0.32, width + 0.54, 0.32), -0.03, 0.29)
	_trim(Finish.STONE, LIMESTONE.darkened(0.18), Rect2(left - 0.34, GRADE, width + 0.68, 0.19), -depth, 0.94)
	_trim(Finish.STONE, LIMESTONE, Rect2(left - 0.31, 0.11, width + 0.62, 0.14), -depth, 0.65)
	for x in [_width * 0.5 - 0.14, _width * 0.5 + 0.14]:
		_trim(Finish.METAL, Color("#b09a69"), Rect2(x - 0.03, 0.96, 0.06, 0.32), -depth + 0.02, -depth + 0.15, true)


func _grissom(outline: PackedVector2Array) -> void:
	const EAVE := 9.2
	var brick := Color("#8f4c3b")
	_roof(outline, EAVE, ROOF_GRAY)
	for edge in outline.size():
		_face(outline, edge)
		if edge == 5 or edge == 13:
			_portal(brick, 4.4, 2.86, 0.42)
			# Paired stone pilasters and a deep entablature read as a campus
			# entrance from both the Bell Tower straight and the Union bend.
			for offset: float in [-2.9, 2.9]:
				var x := _width * 0.5 + offset
				_trim(Finish.STONE, LIMESTONE, Rect2(x - 0.18, 0.0, 0.36, 5.42), 0.71, 1.06)
				for y in [0.0, 5.13]:
					_trim(Finish.STONE, LIMESTONE.lightened(0.12), Rect2(x - 0.30, y, 0.6, 0.27), 0.65, 1.16)
			var x := _width * 0.5 - 3.5
			_trim(Finish.STONE, LIMESTONE, Rect2(x, 5.42, 7.0, 0.34), -0.04, 1.16)
			_trim(Finish.STONE, LIMESTONE.lightened(0.12), Rect2(x - 0.14, 5.76, 7.28, 0.16), -0.04, 1.25)
		else:
			_bays(Finish.BRICK, brick, GRADE, 2.86, 0.71, 2.45, 3.4, 0.56, 0.23, BLUE_GLASS, LIMESTONE, true, 2, 2)
			_band(Finish.STONE, LIMESTONE.darkened(0.22), GRADE, 0.42, 0.1)
		_bays(Finish.BRICK, brick, 2.86, 5.93, 3.27, 5.23, 3.4, 0.56, 0.31, BLUE_GLASS, LIMESTONE, true, 2, 2)
		_bays(Finish.BRICK, brick, 5.93, EAVE, 6.44, 8.02, 3.4, 0.52, 0.25, BLUE_GLASS, LIMESTONE, true, 2, 2)
		_band(Finish.STONE, LIMESTONE, 2.90, 3.13, 0.19)
		_band(Finish.STONE, LIMESTONE.darkened(0.11), 5.97, 6.11, 0.14)
		_band(Finish.STONE, LIMESTONE, 8.65, 9.01, 0.22)
		_band(Finish.STONE, LIMESTONE.lightened(0.13), 9.01, 9.25, 0.39)


func _church(outline: PackedVector2Array) -> void:
	var brick := Color("#986047")
	var cream := Color("#d0c4a8")
	const EAVE := 4.6
	_roof(outline, EAVE, ROOF_GRAY)
	for edge in outline.size():
		_face(outline, edge)
		match edge:
			2:
				_portal(brick, 4.3, 2.75, 0.52)
				_bays(Finish.BRICK, brick, 2.75, EAVE, 3.43, 4.22, 2.0, 0.81, 0.34,
					BLUE_GLASS, cream, false, 2)
				_trim(Finish.STONE, cream, Rect2(1.12, 2.43, _width - 2.24, 0.24), -0.06, 1.26)
			4, 5, 7, 11, 19, 23:
				_bays(Finish.BRICK, brick, GRADE, EAVE, 3.48, 4.22, 2.1, 0.86, 0.26,
					BLUE_GLASS, cream, false, 2)
			14, 16, 17, 18:
				_bays(Finish.BRICK, brick.darkened(0.1), GRADE, EAVE, 0.77, 3.49, 3.14, 0.38,
					0.31, Color("#526d6f"), cream, true, 1, 3)
			_:
				_solid_row(Finish.BRICK, brick, GRADE, EAVE)
		_band(Finish.METAL, COPPER, 4.41, 4.69, 0.18)
	# Sanctuary ridge and the square bell tower are inset on the existing plan.
	var nave := PackedVector2Array([Vector2(5.0, 253), Vector2(24.1, 253),
		Vector2(24.1, 269), Vector2(5.0, 269)])
	_hip_roof(nave, EAVE, 8.1, 1.7, Color("#5d6260"))
	var tower := PackedVector2Array([Vector2(5.7, 249.1), Vector2(9.8, 249.1),
		Vector2(9.8, 253.2), Vector2(5.7, 253.2)])
	for edge in tower.size():
		_face(tower, edge)
		_bays(Finish.BRICK, brick.darkened(0.16), EAVE, 12.3, 8.85, 11.63, 6.0, 0.46, 0.32,
			Color("#303f40"), cream, true, 3, 3)
		_band(Finish.STONE, cream, 12.02, 12.30, 0.20)
	_roof(tower, 12.3, COPPER)
	_face(tower, 0)
	_trim(Finish.METAL, BRONZE, Rect2(1.97, 12.30, 0.16, 1.56), -2.15, -1.97)
	_trim(Finish.METAL, BRONZE, Rect2(1.48, 13.27, 1.14, 0.15), -2.15, -1.97)


func _krannert(outline: PackedVector2Array) -> void:
	const EAVE := 14.7
	var brick := Color("#754c40")
	var precast := Color("#d2c7b0")
	_roof(outline, EAVE, ROOF_GRAY)
	for edge in outline.size():
		_face(outline, edge)
		if edge == 30:
			_portal(brick, 3.9, 2.75, 0.48)
			_band(Finish.STONE, precast, 2.73, 2.99, 1.15)
		else:
			_bays(Finish.BRICK, brick, GRADE, 2.75, 0.3, 2.55, 3.25, 0.74, 0.48,
				DARK_GLASS, precast, false, 2, 2)
		_bays(Finish.STONE, precast, 2.75, EAVE, 3.04, 14.1, 2.20, 0.43, 0.42,
			Color("#3a5054"), precast, false, 1, 5)
		_band(Finish.STONE, precast.darkened(0.17), 2.75, 2.99, 0.18)
		_band(Finish.STONE, precast.lightened(0.11), 14.17, 14.76, 0.23)
	var penthouse := PackedVector2Array([Vector2(138.4, 259.7), Vector2(172.2, 259.7),
		Vector2(172.2, 267.0), Vector2(138.4, 267.0)])
	for edge in penthouse.size():
		_face(penthouse, edge)
		_solid_row(Finish.METAL, ROOF_GRAY, EAVE, 15.92)
		_band(Finish.STONE, precast, 15.81, 16.04, 0.14)
	_roof(penthouse, 16.04, ROOF_GRAY)


func _msee(outline: PackedVector2Array) -> void:
	const EAVE := 8.55
	var brick := Color("#985f43")
	# Two collinear segments form the long mall frontage. Join that seam
	# so the atrium has one continuous opening at the centre of the wall.
	outline = outline.duplicate()
	outline.remove_at(5)
	for edge in outline.size():
		_face(outline, edge)
		if edge == 4:
			_atrium(brick)
		else:
			_bays(Finish.BRICK, brick, GRADE, 4.99, 0.68, 4.48, 4.2, 0.65, 0.37,
				BLUE_GLASS, LIMESTONE, true, 2, 2)
			_band(Finish.STONE, LIMESTONE, 2.88, 3.13, 0.19)
			_band(Finish.STONE, LIMESTONE.darkened(0.17), GRADE, 0.45, 0.14)
		_bays(Finish.BRICK, brick, 4.99, EAVE, 5.91, 7.57, 3.15, 0.43, 0.29,
			DARK_GLASS, LIMESTONE, true)
		_band(Finish.STONE, LIMESTONE, 4.82, 5.07, 0.24)
		_band(Finish.STONE, LIMESTONE.darkened(0.08), 8.23, EAVE, 0.27)
	_roof(outline, EAVE, ROOF_GRAY)
	var eaves := PackedVector2Array([outline[4], outline[5], outline[9], outline[0]])
	_hip_roof(eaves, EAVE, 11.1, 8.7, Color("#854c37"))


func _atrium(brick: Color) -> void:
	var half_span := 2.55
	var center := _width * 0.5
	var left := center - half_span
	var right := center + half_span
	const SPRING := 2.65
	const DEPTH := 0.51
	var trim := LIMESTONE
	for span in [Vector2(0.0, left), Vector2(right, _width)]:
		var saved_origin := _origin
		var saved_width := _width
		_origin += _along * span.x
		_width = span.y - span.x
		_bays(Finish.BRICK, brick, GRADE, 4.99, 0.71, 3.85, 3.7, 0.64, 0.32,
			BLUE_GLASS, trim, true, 2, 2)
		_band(Finish.STONE, trim.darkened(0.14), GRADE, 0.49, 0.13)
		_origin = saved_origin
		_width = saved_width
	_window(Rect2(left, 0.18, right - left, SPRING - 0.18), DARK_GLASS, trim, DEPTH, 5, 2)
	_trim(Finish.STONE, trim.darkened(0.12), Rect2(left - 0.14, GRADE, right - left + 0.28, 0.26), -DEPTH, 0.31)
	var mortar := _surface(Finish.BRICK, brick, false)
	var glass := _surface(Finish.GLASS, BLUE_GLASS, false)
	for segment in 10:
		var a := PI * segment / 10.0
		var b := PI * (segment + 1) / 10.0
		var inner_a := Vector2(center + cos(a) * half_span, SPRING + sin(a) * 1.78)
		var inner_b := Vector2(center + cos(b) * half_span, SPRING + sin(b) * 1.78)
		var outer_a := Vector2(center + cos(a) * half_span, SPRING + sin(a) * 2.03)
		var outer_b := Vector2(center + cos(b) * half_span, SPRING + sin(b) * 2.03)
		var face_a := _vertex(inner_a.x, inner_a.y, 0)
		var face_b := _vertex(inner_b.x, inner_b.y, 0)
		var glass_a := _vertex(inner_a.x, inner_a.y, -DEPTH)
		var glass_b := _vertex(inner_b.x, inner_b.y, -DEPTH)
		var hub := _vertex(center, SPRING, -DEPTH)
		var outward := _vector(_outward)
		if (glass_b - hub).cross(glass_a - hub).dot(outward) > 0.0:
			_triangle(glass, hub, glass_a, glass_b, outward)
		else:
			_triangle(glass, hub, glass_b, glass_a, outward)
		_quad(mortar, _vertex(outer_a.x, outer_a.y, 0), _vertex(outer_b.x, outer_b.y, 0),
			_vertex(outer_b.x, 4.99, 0), _vertex(outer_a.x, 4.99, 0), _vector(_outward))
		var stone := _surface(Finish.STONE, trim.darkened((segment % 3) * 0.07), false)
		_quad(stone, face_a, face_b, glass_b, glass_a, Vector3.DOWN)
		_quad(stone, face_a, face_b, _vertex(outer_b.x, outer_b.y, 0), _vertex(outer_a.x, outer_a.y, 0), _vector(_outward))
		if segment > 0:
			var mullion := _surface(Finish.METAL, BRONZE, true)
			var half_bar := _vector(_along) * 0.038
			var bar_base := hub + outward * 0.08
			var bar_top := glass_a + outward * 0.08
			_quad(mullion, bar_base - half_bar, bar_top - half_bar, bar_top + half_bar, bar_base + half_bar, outward)
	_trim(Finish.METAL, BRONZE, Rect2(left, SPRING - 0.05, right - left, 0.10), -DEPTH, -DEPTH + 0.08, true)


func _hip_roof(corners: PackedVector2Array, eave: float, ridge: float, end_inset: float, color: Color) -> void:
	var surface := _surface(Finish.TILE, color, false)
	var end_a := corners[0].lerp(corners[3], 0.5)
	var end_b := corners[1].lerp(corners[2], 0.5)
	var along := end_a.direction_to(end_b)
	var peak_a := _at(end_a + along * end_inset, ridge)
	var peak_b := _at(end_b - along * end_inset, ridge)
	var a := _at(corners[0], eave)
	var b := _at(corners[1], eave)
	var c := _at(corners[2], eave)
	var d := _at(corners[3], eave)
	_quad(surface, a, b, peak_b, peak_a, Vector3.UP)
	_quad(surface, c, d, peak_a, peak_b, Vector3.UP)
	for triangle in [[a, peak_a, d], [b, c, peak_b]]:
		var normal: Vector3 = (triangle[2] - triangle[0]).cross(triangle[1] - triangle[0]).normalized()
		if normal.y < 0.0:
			_triangle(surface, triangle[0], triangle[2], triangle[1], -normal)
		else:
			_triangle(surface, triangle[0], triangle[1], triangle[2], normal)


func _skywalk(outline: PackedVector2Array) -> void:
	const SOFFIT := 5.45
	const EAVE := 7.96
	var brick := Color("#85513d")
	_roof(outline, SOFFIT, ROOF_GRAY, Vector3.DOWN)
	_roof(outline, EAVE, ROOF_GRAY)
	for edge in outline.size():
		_face(outline, edge)
		_bays(Finish.BRICK, brick, SOFFIT, EAVE, 5.98, 7.44, 1.8, 0.83, 0.23,
			BLUE_GLASS, LIMESTONE, false, 2, 1)
		_band(Finish.STONE, LIMESTONE.darkened(0.09), SOFFIT, 5.76, 0.12)
		_band(Finish.METAL, COPPER, 7.72, EAVE, 0.15)
