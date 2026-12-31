extends Node3D
## The Engineering Mall plaza widens into a closed loop during the race festival.

const SURFACE := preload("res://map/campus_surface.gdshader")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")
const FOLIAGE := preload("res://map/foliage_cards.gdshader")
const WATER := preload("res://map/fountain_water.gdshader")
const BANNER := preload("res://map/course_banner.gdshader")
const CourseRoute := preload("res://map/course_route.gd")
const GrassCover := preload("res://map/grass_cover.gd")
const ArenaDressing := preload("res://map/dressing/arena_dressing.gd")
const TRACK_PAINT_FINISH := 9
const KERB_FINISH := 10
const TITLE := "Engineering Mall Showdown"
const _MALL_OFFSET := Vector2(7.0, 99.0)
# These campus_layout footprints enclose the north, east, and south approaches.
const _MALL_CONTEXT := [2, 12, 18, 24, 26, 49, 52, 56, 102, 122, 123]
const ROAD_HALF_WIDTH := 9.0 + CourseRoute.ROAD_HALF_WIDTH_GAIN
const CAMERA_COLLISION_MASK := 1 << 2
const _TURN_RADIUS := 27.0
const _STRAIGHT_HALF_LENGTH := 20.0
const _TURN_STEPS := 18
const _STRAIGHT_STEPS := 10
const _GAP_START := 2
const _GAP_END := 8
const _TRENCH_START := 25
const _TRENCH_END := 42
const _TRENCH_LEFT := -38.0
const _TRENCH_RIGHT := -15.0
const _GRADE := -0.09
# The flanking halls' shift from their place on campus. The others keep theirs.
const _LANDMARK_OFFSETS: Dictionary[String, Vector3] = {
	"hovde_hall": Vector3(-34.0, 0.0, 0.0), "mechanical_engineering": Vector3(25.0, 0.0, 0.0),
	"walc": Vector3(0.0, 0.0, 14.0), "potter_engineering": Vector3.ZERO, "bell_tower": Vector3.ZERO,
}
const _CHECKPOINT_SAMPLES := [10, 14, 23, 33, 42, 51]

var route := PackedVector3Array()
var route_widths := PackedFloat32Array()
var course_devices: Array[Vector2i] = [Vector2i(1, 2), Vector2i(18, 1), Vector2i(39, 0), Vector2i(47, 3)]
var glide_span := 30.0 * CourseRoute.WORLD_SCALE
var checkpoint_positions := PackedVector3Array()
var checkpoint_directions := PackedVector3Array()
var collection_positions := PackedVector3Array()
var item_positions := PackedVector3Array()

var _checkpoint_markers: Node3D
var _collection_markers: Node3D


## Build from authored coordinates, then publish the scaled layout for gameplay.
## The arena is mounted at the shared world's origin.
func build(show_checkpoints: bool = false, show_collection: bool = false) -> void:
	if route.is_empty():
		_build_layout()
		_build_deck()
		_build_facilities()
		_build_track_features()
		_build_markers()
		_publish_scaled_layout()
	_checkpoint_markers.visible = show_checkpoints
	_collection_markers.visible = show_collection


func checkpoint_half_width(index: int) -> float:
	return route_widths[_CHECKPOINT_SAMPLES[index]]


func _publish_scaled_layout() -> void:
	scale = Vector3.ONE * CourseRoute.WORLD_SCALE
	route = transform * route
	checkpoint_positions = transform * checkpoint_positions
	collection_positions = transform * collection_positions
	item_positions = transform * item_positions
	for i in route_widths.size():
		route_widths[i] *= CourseRoute.WORLD_SCALE


func _build_layout() -> void:
	for side: float in [1.0, -1.0]:
		for i in _STRAIGHT_STEPS:
			var z := lerpf(-_STRAIGHT_HALF_LENGTH, _STRAIGHT_HALF_LENGTH, float(i) / _STRAIGHT_STEPS)
			route.append(Vector3(_TURN_RADIUS * side, 0.0, z * side))
		for i in _TURN_STEPS:
			var angle := PI * float(i) / _TURN_STEPS
			route.append(Vector3(cos(angle) * _TURN_RADIUS * side, 0.0,
				(_STRAIGHT_HALF_LENGTH + sin(angle) * _TURN_RADIUS) * side))
	route_widths.resize(route.size())
	route_widths.fill(ROAD_HALF_WIDTH)
	_set_profile(0, [0.7, 1.7, 2.65, 2.45, 2.18, 1.86, 1.52, 1.10, 0.52, 0.22, 0.0],
		[8.65, 8.75, 8.85, 8.90, 8.95, 9.0, 9.0, 9.0, 9.0, 9.0, 9.0])
	_set_profile(25, [0.0, -0.09, -0.74, -1.72, -2.69, -3.54, -4.04, -4.16, -4.16,
		-4.16, -4.08, -3.76, -2.91, -1.89, -0.93, -0.22, 0.0, 0.0],
		[8.85, 8.65, 8.45, 8.18, 7.83, 7.60, 7.40, 7.40, 7.40, 7.40, 7.48, 7.63, 7.81,
			8.02, 8.22, 8.49, 8.76, 9.0])
	_set_profile(45, [0.0, 0.46, 1.54, 1.45, 0.93, 0.28, 0.0],
		[9.0, 9.0, 8.94, 8.90, 8.92, 8.98, 9.0])
	# Match the approaching grid ramp across the wrap seam.
	_set_profile(54, [0.0, 0.22], [8.95, 8.78])
	for index: int in _CHECKPOINT_SAMPLES:
		checkpoint_positions.append(route[index])
		checkpoint_directions.append(Vector3.UP.cross(_edge_at(index)).normalized())
	for index: int in [11, 17, 25, 36, 45, 53]:
		var edge := _edge_at(index)
		collection_positions.append(route[index] - edge * 4.5)
		collection_positions.append(route[index] + edge * 4.5)
	for index: int in [12, 13, 22, 30, 40, 52]:
		var edge := _edge_at(index)
		for lane: float in [-3.0, 0.0, 3.0]:
			item_positions.append(route[index] + edge * lane)


func _set_profile(start: int, heights: Array, widths: Array) -> void:
	for i in heights.size():
		var point := route[start + i]
		point.y = heights[i]
		route[start + i] = point
		route_widths[start + i] = widths[i] + CourseRoute.ROAD_HALF_WIDTH_GAIN


func _edge_at(index: int) -> Vector3:
	var current := route[index]
	var incoming := current - route[posmod(index - 1, route.size())]
	var outgoing := route[(index + 1) % route.size()] - current
	incoming.y = 0.0
	outgoing.y = 0.0
	incoming = incoming.normalized()
	outgoing = outgoing.normalized()
	var bisector := (incoming + outgoing).normalized().cross(Vector3.UP)
	return bisector / maxf(bisector.dot(outgoing.cross(Vector3.UP)), 0.72)


func _build_deck() -> void:
	var asphalt := _surface()
	var camera_wall := _surface()
	var footing := _surface()
	var curb := _surface()
	var rail := _surface()
	var paint := _surface()
	var grate := _surface()
	var posts := _surface()
	var retaining := _surface()
	var ground := _surface()
	for i in route.size():
		var gap := i >= _GAP_START and i < _GAP_END
		var j := (i + 1) % route.size()
		var a := route[i]
		var b := route[j]
		var edge_a := _edge_at(i)
		var edge_b := _edge_at(j)
		var width_a := route_widths[i]
		var width_b := route_widths[j]
		if not gap:
			_strip(asphalt, a, b, edge_a, edge_b, -width_a, width_a, 0.0, Vector2(-width_b, width_b))
		for side: float in [-1.0, 1.0]:
			var edge_start := a + edge_a * width_a * side
			var edge_end := b + edge_b * width_b * side
			_wall(camera_wall, edge_start, edge_end, -4.0, 12.0, side)
			if gap:
				continue
			_strip(curb, edge_start, edge_end, edge_a, edge_b, -side * 0.33, side * 0.22, 0.012)
			_strip(paint, edge_start, edge_end, edge_a, edge_b, -side * 0.70, -side * 0.55, 0.014)
			_wall(footing, edge_start, edge_end, 0.0, 0.21, side)
			_strip(footing, edge_start, edge_end, edge_a, edge_b, 0.0, side * 0.34, 0.21)
			_wall(rail, edge_start, edge_end, 0.44, 0.70, side)
			_wall(rail, edge_start - edge_a * side * 0.037, edge_end - edge_b * side * 0.037, 0.52, 0.61, side)
			_strip(rail, edge_start, edge_end, edge_a, edge_b, -side * 0.015, side * 0.12, 0.70)
			_box(posts, edge_start + edge_a * side * 0.12 + Vector3.UP * 0.45, Vector3(0.12, 0.53, 0.12))
			if i % 3 == 0:
				_strip(grate, edge_start.lerp(edge_end, 0.35), edge_start.lerp(edge_end, 0.5),
					edge_a, edge_b, -side * 0.42, -side * 0.12, 0.019)
			if i >= _TRENCH_START and i < _TRENCH_END:
				_trench_side(retaining, ground, edge_start, edge_end, side)
		if not gap and i % 2 == 0:
			_strip(paint, a.lerp(b, 0.17), a.lerp(b, 0.64), edge_a, edge_b, -0.068, 0.068, 0.016)
	_mesh(self, asphalt, _campus_finish("Weathered mall race asphalt", Color("#535961"), 1))
	_mesh(self, footing, _campus_finish("Cast retaining ledge", Color("#9f9584"), 4))
	_mesh(self, curb, _campus_finish("Concrete drain apron", Color("#877f71"), KERB_FINISH))
	_mesh(self, rail, _material("Galvanized steel guardrails", Color("#7e8b8f"), 0.55, 0.50))
	_mesh(self, paint, _campus_finish("Worn lane paint", Color("#d8d2be"), TRACK_PAINT_FINISH))
	_mesh(self, grate, _material("Storm drains", Color("#323b3e"), 0.5, 0.72))
	_mesh(self, posts, _material("Steel guardrail posts", Color("#555f63"), 0.48, 0.63))
	_mesh(self, retaining, _campus_finish("Mall utility trench retaining walls", Color("#9e9589"), 4))
	var trench_near := route[_TRENCH_START].z
	var trench_far := route[_TRENCH_END].z
	_grade_tile(ground, -600.0, _TRENCH_LEFT, -600.0, 600.0)
	_grade_tile(ground, _TRENCH_RIGHT, 600.0, -600.0, 600.0)
	_grade_tile(ground, _TRENCH_LEFT, _TRENCH_RIGHT, -600.0, trench_far)
	_grade_tile(ground, _TRENCH_LEFT, _TRENCH_RIGHT, trench_near, 600.0)
	var turf := Color("#567044")
	_mesh(self, ground, _campus_finish("Engineering Mall lawn", turf, 0))
	var grass_edges := PackedVector3Array()
	for i in route.size():
		grass_edges.append(_edge_at(i) * (route_widths[i] + 0.48))
	var cutout := Rect2(_TRENCH_LEFT, trench_far, _TRENCH_RIGHT - _TRENCH_LEFT, trench_near - trench_far)
	var cutouts: Array[PackedVector2Array] = [GrassCover.rectangle(cutout)]
	cutouts.append_array(ArenaDressing.lawn_cutouts())
	GrassCover.build(self, route, grass_edges, Rect2(-600, -600, 1200, 1200), _GRADE + 0.003,
		turf, cutouts)
	_camera_collision(camera_wall)
	_camera_collision(asphalt, CourseRoute.BATTLE_WHEEL_SURFACE_LAYER)


func _camera_collision(surface: SurfaceTool, extra_layer := 0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = CAMERA_COLLISION_MASK | extra_layer
	body.collision_mask = 0
	var shape := surface.commit().create_trimesh_shape()
	shape.backface_collision = true
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _grade_tile(surface: SurfaceTool, left: float, right: float, near: float, far: float) -> void:
	_box(surface, Vector3((left + right) * 0.5, _GRADE - 0.1, (near + far) * 0.5),
		Vector3(right - left, 0.20, far - near))


func _trench_side(walls: SurfaceTool, ground: SurfaceTool, a: Vector3, b: Vector3, side: float) -> void:
	var top_a := Vector3(a.x, _GRADE, a.z)
	var top_b := Vector3(b.x, _GRADE, b.z)
	if minf(a.y, b.y) < _GRADE:
		var wall_a := Vector3(a.x, minf(a.y, _GRADE), a.z)
		var wall_b := Vector3(b.x, minf(b.y, _GRADE), b.z)
		if side < 0.0:
			_quad(walls, wall_b, wall_a, top_a, top_b)
		else:
			_quad(walls, wall_a, wall_b, top_b, top_a)
	var outer := _TRENCH_RIGHT if side > 0.0 else _TRENCH_LEFT
	var outer_a := Vector3(outer, _GRADE, a.z)
	var outer_b := Vector3(outer, _GRADE, b.z)
	if side < 0.0:
		_quad(ground, top_a, outer_a, outer_b, top_b)
	else:
		_quad(ground, outer_a, top_a, top_b, outer_b)


func _build_track_features() -> void:
	var plates := _surface()
	var frames := _surface()
	var concrete := _surface()
	var pipes := _surface()
	var lamps := _surface()
	var water := _surface()
	var panels: Array[SurfaceTool] = [_surface(), _surface(), _surface(), _surface()]
	var colors := [Color("#92ef71"), Color("#ffbd56"), Color("#68d9fa"), Color("#f7e4ac")]
	var captions := ["BOOST", "BOUNCE", "GLIDE", "CREST"]
	for device in course_devices:
		var a := route[device.x]
		var b := route[device.x + 1]
		var right := _edge_at(device.x).lerp(_edge_at(device.x + 1), 0.5).normalized()
		var up_track := a.direction_to(b)
		var at := a.lerp(b, 0.5)
		var half_width := minf(route_widths[device.x], route_widths[device.x + 1]) - 0.62
		var half_length := minf(1.45, a.distance_to(b) * 0.43)
		_strip(plates, at - up_track * half_length, at + up_track * half_length, right, right,
			-half_width, half_width, 0.031)
		var paint_at := at + Vector3.UP * 0.046
		for lane in range(-3, 4):
			var center := paint_at + right * (float(lane) * half_width / 3.6)
			_arrow(panels[device.y], center, right, up_track, 0.64, 0.74)
			if device.y == 2:
				_arrow(panels[device.y], center - up_track * 0.69, right, up_track, 0.46, 0.40)
		var yaw := atan2(up_track.x, up_track.z)
		for side: float in [-1.0, 1.0]:
			var post := at + right * side * (half_width + 0.79)
			_box(frames, post + Vector3.UP * 1.06, Vector3(0.13, 2.12, 0.13))
			_box(panels[device.y], post + Vector3.UP * 0.65, Vector3(0.17, 0.65, 0.17))
			_sign(self, captions[device.y], post - up_track * 0.16 + Vector3.UP * 1.86, yaw + PI, 0.26, colors[device.y])
	# A visible launch lip and a catch deck bracket the water gap.
	for index: int in [_GAP_START, _GAP_END]:
		var point := route[index]
		var side := _edge_at(index)
		var deck_width := route_widths[index]
		_beam(frames, point - side * deck_width + Vector3.DOWN * 0.14,
			point + side * deck_width + Vector3.DOWN * 0.14, 0.28)
		for signum: float in [-1.0, 1.0]:
			var anchor := point + side * signum * (deck_width - 0.47)
			_beam(frames, Vector3(anchor.x, _GRADE, anchor.z + (1.2 if index == _GAP_END else -1.2)),
				anchor + Vector3.DOWN * 0.14, 0.22)
	var pool_center := Vector3(27.0, -0.05, 0.0)
	_box(water, pool_center, Vector3(17.8, 0.03, 24.5))
	for edge: float in [-1.0, 1.0]:
		_box(concrete, pool_center + Vector3(edge * 9.07, 0.09, 0), Vector3(0.38, 0.29, 25.1))
		for span in 5:
			_box(lamps, pool_center + Vector3(edge * 8.9, 0.19, -9.0 + float(span) * 4.5), Vector3(0.24, 0.07, 0.63))
	# The covered part of the trench is a ribbed service gallery under the verge.
	var ceiling_center := Vector3(-27.0, 0.10, 0.0)
	var ceiling_size := Vector3(16.2, 0.38, 13.2)
	_box(concrete, ceiling_center, ceiling_size)
	var camera_ceiling := _surface()
	_box(camera_ceiling, ceiling_center, ceiling_size)
	_camera_collision(camera_ceiling)
	for z: float in [-6.5, -3.25, 0.0, 3.25, 6.5]:
		_box(frames, Vector3(-27.0, -0.28, z), Vector3(16.1, 0.28, 0.19))
		for edge: float in [-1.0, 1.0]:
			var x := -27.0 + edge * 7.54
			_box(frames, Vector3(x, -2.07, z), Vector3(0.19, 3.65, 0.19))
			_box(lamps, Vector3(x - edge * 0.18, -1.26, z), Vector3(0.22, 0.13, 1.10))
	for edge: float in [-1.0, 1.0]:
		var x := -27.0 + edge * 7.43
		_beam(pipes, Vector3(x, -0.71, -6.6), Vector3(x, -0.71, 6.6), 0.21)
		_beam(pipes, Vector3(x, -0.99, -6.6), Vector3(x, -0.99, 6.6), 0.11)
		_box(frames, Vector3(-27.0 + edge * 5.1, 0.60, 0), Vector3(0.89, 0.77, 1.8))
		_box(concrete, Vector3(-27.0 + edge * 5.1, 1.03, 0), Vector3(1.09, 0.19, 2.0))
	for z: float in [-3.4, 3.4]:
		var light := OmniLight3D.new()
		light.position = Vector3(-27.0, -0.76, z)
		light.light_color = Color("#ffdcb0")
		light.light_energy = 1.65
		light.omni_range = 8.8
		add_child(light)
	# The name sits on the slab's fascia, above the chase cameras' path in.
	_box(frames, Vector3(-27.0, 0.10, 6.615), Vector3(3.2, 0.34, 0.03))
	var gallery_sign := _label("UTILITY GALLERY", Vector3(-27.0, 0.10, 6.64), 0.0, 0.24, Color("#ffe5b0"))
	gallery_sign.visibility_range_begin = 3.0
	gallery_sign.visibility_range_begin_margin = 1.0
	gallery_sign.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(gallery_sign)
	_mesh(self, plates, _material("Traction device grille", Color("#243335"), 0.46, 0.63))
	_mesh(self, frames, _material("Track feature structural steel", Color("#454948"), 0.53, 0.48), true)
	_mesh(self, concrete, _campus_finish("Utility gallery cast concrete", Color("#8e887c"), 4), true)
	_mesh(self, pipes, _material("Gallery service conduits", Color("#936343"), 0.54, 0.56))
	var pool := ShaderMaterial.new()
	pool.shader = WATER
	_mesh(self, water, pool)
	_mesh(self, lamps, _emissive_material("Approach and utility lamps", Color("#ffe0aa")))
	for index in panels.size():
		_mesh(self, panels[index], _emissive_material("Track device " + captions[index], colors[index]))


func _arrow(surface: SurfaceTool, at: Vector3, across: Vector3, forward: Vector3, width: float, length: float) -> void:
	var nose := at + forward * length
	var base := at - forward * length * 0.71
	_tri(surface, nose, base - across * width, at + forward * 0.11)
	_tri(surface, nose, at + forward * 0.11, base + across * width)


func _emissive_material(title: String, color: Color) -> StandardMaterial3D:
	var material := _material(title, color, 0.17, 0.43)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.4
	return material


func _build_facilities() -> void:
	_build_engineering_landmarks()
	_build_mall_context()
	_build_engineering_fountain()
	_build_mall_festival()
	_build_surroundings()


## Festival dressing on the lawns around the loop and out to the horizon, and
## the utility trench's wall kit.
func _build_surroundings() -> void:
	var edges := PackedVector3Array()
	for i in route.size():
		edges.append(_edge_at(i) * route_widths[i])
	var surroundings := ArenaDressing.new()
	surroundings.name = "ArenaSurroundings"
	add_child(surroundings)
	surroundings.build(route, edges, Vector2i(_TRENCH_START, _TRENCH_END))


func _build_engineering_landmarks() -> void:
	var landmarks := Node3D.new()
	landmarks.name = "EngineeringMallLandmarks"
	# Center this copy of the campus on the fountain. The flanking halls
	# step back from the real plaza to make room for the wide battle loop.
	landmarks.position = Vector3(_MALL_OFFSET.x, 0.0, _MALL_OFFSET.y)
	for building: String in _LANDMARK_OFFSETS:
		var scene := load("res://map/landmarks/%s.glb" % building) as PackedScene
		if scene:
			var landmark := scene.instantiate() as Node3D
			landmark.position = _LANDMARK_OFFSETS[building]
			landmarks.add_child(landmark)
	add_child(landmarks)


func _build_mall_context() -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://map/campus_layout.json"))
	if not layout is Dictionary:
		return
	var walls := _surface()
	var windows := _surface()
	var stone := _surface()
	var roofs := _surface()
	for id: int in _MALL_CONTEXT:
		var building: Array = layout.buildings[id]
		var height: float = building[0] * 1.43
		var footprint := PackedVector2Array()
		for vertex: Array in building.slice(1):
			var at := Vector2(vertex[0], vertex[1]) + _MALL_OFFSET
			if id == 2:
				at.y -= 13.0
			footprint.append(at)
		var triangles := Geometry2D.triangulate_polygon(footprint)
		for index in range(0, triangles.size(), 3):
			var a := footprint[triangles[index]]
			var b := footprint[triangles[index + 1]]
			var c := footprint[triangles[index + 2]]
			_tri(roofs, Vector3(a.x, height, a.y), Vector3(b.x, height, b.y), Vector3(c.x, height, c.y))
		var clockwise := Geometry2D.is_polygon_clockwise(footprint)
		for index in footprint.size():
			var a := footprint[index]
			var b := footprint[(index + 1) % footprint.size()]
			_context_wall(walls, windows, stone, a, b, height, clockwise)
	_mesh(self, walls, _campus_finish("Engineering district brickwork", Color("#ab7f67"), 3))
	_mesh(self, stone, _campus_finish("Engineering district cornices", Color("#9f9687"), 4))
	_mesh(self, windows, _campus_finish("Engineering district windows", Color("#697e89"), 5))
	_mesh(self, roofs, _campus_finish("Engineering district roofs", Color("#666462"), 2))


func _context_wall(walls: SurfaceTool, windows: SurfaceTool, stone: SurfaceTool, a: Vector2,
		b: Vector2, height: float, clockwise: bool) -> void:
	var vector := b - a
	var length := vector.length()
	if length < 0.01:
		return
	var p := Vector3(a.x, _GRADE, a.y)
	var q := Vector3(b.x, _GRADE, b.y)
	var top := Vector3.UP * height
	var facing := Vector2(vector.y, -vector.x).normalized() * (-1.0 if clockwise else 1.0)
	var trim := Vector3(facing.x, 0.0, facing.y) * 0.18
	var tangent := Vector3(vector.x, 0.0, vector.y) / length
	_quad(walls, p, q, q + top, p + top)
	_quad(stone, p + top + trim - Vector3.UP * 0.46, q + top + trim - Vector3.UP * 0.46,
		q + top + trim, p + top + trim)
	var columns := floori(length / 3.55)
	for column in columns:
		var step := length / float(columns)
		var center := p + tangent * (column + 0.5) * step + trim
		var left := center - tangent * minf(0.98, step * 0.27)
		var right := center + tangent * minf(0.98, step * 0.27)
		for floor in floori((height - 0.90) / 3.44):
			var bottom := Vector3.UP * (1.11 + floor * 3.44)
			var window_top := bottom + Vector3.UP * 1.82
			_quad(windows, left + bottom, right + bottom, right + window_top, left + window_top)


func _build_engineering_fountain() -> void:
	var fountain := Node3D.new()
	fountain.name = "EngineeringFountain"
	add_child(fountain)
	var stone := _surface()
	var grate := _surface()
	var paving := _surface()
	_box(paving, Vector3(0.0, -0.065, 0.0), Vector3(29.5, 0.16, 55.0))
	# Four curved concrete fins enclose the jet. Water falls back to a floor
	# grate, with the original low peripheral fins framing the plaza.
	for side in 4:
		var face := Basis(Vector3.UP, PI * 0.25 + TAU * side / 4.0)
		_fountain_fin(stone, face, 1.3, 7.2, 11.6, 0.85, 0.64)
		_fountain_fin(stone, face, 10.2, 8.0, 2.8, 0.30, 0.52)
		for row in 15:
			var near := 1.9 + (7.0 - 1.9) * float(row) / 15.0
			var along := face.x * near
			_box(stone, along + Vector3.UP * (0.21 + (15.0 - float(row)) * 0.125),
				Vector3(0.20, 0.24, 0.63), face)
		var bench := face.x * 8.77 + face.z * 2.05
		_box(stone, bench + Vector3.UP * 0.13, Vector3(2.40, 0.26, 0.62), face)
		_box(stone, bench + Vector3.UP * 0.48, Vector3(3.50, 0.27, 0.87), face)
	for offset in range(-8, 9):
		_box(grate, Vector3(float(offset) * 0.29, 0.035, 0.0), Vector3(0.20, 0.032, 5.13))
	_mesh(fountain, stone, _campus_finish("Fountain cast concrete", Color("#d8c8ad"), 4), true)
	_mesh(fountain, grate, _material("Fountain drainage grate", Color("#565752"), 0.47, 0.46))
	_mesh(fountain, paving, _campus_finish("Engineering Mall herringbone paving", Color("#a78b74"), 2))

	var column := CylinderMesh.new()
	column.top_radius = 0.15
	column.bottom_radius = 0.27
	column.height = 10.75
	column.radial_segments = 12
	var streaks := ShaderMaterial.new()
	streaks.shader = WATER
	streaks.set_shader_parameter("jet", true)
	var jet := MeshInstance3D.new()
	jet.mesh = column
	jet.material_override = streaks
	jet.position.y = column.height * 0.5
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fountain.add_child(jet)

	var drops := GPUParticles3D.new()
	drops.name = "FountainSpray"
	drops.amount = 90
	drops.lifetime = 2.4
	drops.preprocess = 2.4
	drops.position.y = 9.6
	drops.visibility_aabb = AABB(Vector3(-4.0, -10.0, -4.0), Vector3(8.0, 15.0, 8.0))
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 65.0
	motion.initial_velocity_min = 1.2
	motion.initial_velocity_max = 3.25
	motion.gravity = Vector3(0.0, -5.0, 0.0)
	drops.process_material = motion
	var drop := SphereMesh.new()
	drop.radial_segments = 5
	drop.rings = 2
	drop.height = 0.21
	drop.radius = 0.057
	drop.material = _emissive_material("Fountain spray", Color("#afedfe"))
	drops.draw_pass_1 = drop
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fountain.add_child(drops)


func _fountain_fin(stone: SurfaceTool, face: Basis, inner: float, reach: float,
	height: float, tip: float, thickness: float) -> void:
	for step in 12:
		var a := float(step) / 12.0
		var b := float(step + 1) / 12.0
		var top_a := face * Vector3(inner + reach * a, lerpf(height, tip, pow(a, 0.53)), thickness * 0.5)
		var top_b := face * Vector3(inner + reach * b, lerpf(height, tip, pow(b, 0.53)), thickness * 0.5)
		var bottom_a := Vector3(top_a.x, 0.04, top_a.z)
		var bottom_b := Vector3(top_b.x, 0.04, top_b.z)
		var depth := -face.z * thickness
		_quad(stone, bottom_a, bottom_b, top_b, top_a)
		_quad(stone, bottom_b + depth, bottom_a + depth, top_a + depth, top_b + depth)
		_quad(stone, top_a, top_b, top_b + depth, top_a + depth)
		if step == 0:
			_quad(stone, bottom_a + depth, bottom_a, top_a, top_a + depth)
		elif step == 11:
			_quad(stone, bottom_b, bottom_b + depth, top_b + depth, top_b)


func _build_mall_festival() -> void:
	var festival := Node3D.new()
	festival.name = "EngineeringMallFestival"
	add_child(festival)
	var truss := _surface()
	var gold := _surface()
	var teal := _surface()
	var coral := _surface()
	var skin := _surface()
	var foliage := _surface()
	var leaf_dark := _surface()
	var bark := _surface()
	var leaf_cards: Array[Transform3D] = []
	var colors: Array[SurfaceTool] = [gold, teal, coral]
	for stand in 4:
		var side := 1.0 if stand < 2 else -1.0
		var z := 22.5 if stand % 2 == 0 else -23.0
		var at := Vector3(side * 10.1, 0.0, z)
		for post_x: float in [-1.80, 1.80]:
			for post_z: float in [-1.28, 1.28]:
				_box(truss, at + Vector3(post_x, 1.36, post_z), Vector3(0.14, 2.72, 0.14))
		var awning := colors[stand % colors.size()]
		_quad(awning, at + Vector3(-2.12, 2.57, -1.57), at + Vector3(2.12, 2.57, -1.57),
			at + Vector3(2.12, 3.30, 1.57), at + Vector3(-2.12, 3.30, 1.57))
		_box(awning, at + Vector3.UP * 0.98, Vector3(3.55, 0.19, 1.28))
		_box(truss, at + Vector3.UP * 0.42, Vector3(3.40, 0.84, 1.10))
		for spectator in 6:
			var row := Vector3(side * (11.3 + float(spectator % 3) * 0.57), 0.03,
				z + 2.3 + float(spectator / 3) * 1.0)
			var shirt := colors[(stand + spectator) % colors.size()]
			_box(truss, row + Vector3.UP * 0.40, Vector3(0.34, 0.80, 0.21))
			_box(shirt, row + Vector3.UP * 1.06, Vector3(0.56, 0.57, 0.27))
			_box(skin, row + Vector3.UP * 1.49, Vector3(0.32, 0.33, 0.31))
			if spectator % 2 == 0:
				_beam(shirt, row + Vector3(0.20, 1.10, 0.0), row + Vector3(0.44, 1.54, 0.0), 0.15)
		var title: String = ["ROBOTICS", "ELECTRIC KARTS", "DESIGN EXPO", "BOILERMAKER CREW"][stand]
		_sign(festival, title, at + Vector3(0.0, 2.44, 1.62), 0.0, 0.30, Color("#fff4d2"))
		_festival_flag(festival, at + Vector3(side * 2.28, 3.45, 0.26), stand)
		_box(truss, at + Vector3(side * 2.28, 2.17, 0.26), Vector3(0.09, 4.34, 0.09))

	for at: Vector3 in [Vector3(11, -0.05, -33), Vector3(-11, -0.05, -33),
		Vector3(11, -0.05, 33), Vector3(-11, -0.05, 33)]:
		_tree(bark, foliage, leaf_dark, leaf_cards, at, 5.5 + absf(at.x) * 0.06)
	_mesh(festival, bark, _material("Mall trees", Color("#6d5440"), 0.0, 0.82))
	_mesh(festival, foliage, _campus_finish("Mall sunlit canopy", Color("#658449"), 6))
	_mesh(festival, leaf_dark, _campus_finish("Mall shaded canopy", Color("#456139"), 6))
	_build_leaf_cards(leaf_cards)

	var gate_at := Vector3(0.0, 0.0, -63.5)
	_box(truss, gate_at + Vector3.UP * 4.2, Vector3(29.5, 1.34, 0.60))
	for side: float in [-1.0, 1.0]:
		_box(truss, gate_at + Vector3(side * 14.38, 2.0, 0.0), Vector3(0.74, 4.0, 0.74))
		_box(gold, gate_at + Vector3(side * 11.85, 4.73, 0.34), Vector3(3.65, 0.18, 0.09))
	_sign(festival, "ENGINEERING  MALL", gate_at + Vector3(0.0, 4.22, 0.33), 0.0, 0.74, Color("#fff0bb"))
	var landing_at := Vector3(27.0, 0.0, 14.25)
	_box(truss, landing_at + Vector3.UP * 6.80, Vector3(22.05, 1.48, 0.65))
	for side: float in [-1.0, 1.0]:
		_box(truss, landing_at + Vector3(side * 10.76, 3.1, 0.0), Vector3(0.53, 6.2, 0.65))
		_box(gold, landing_at + Vector3(side * 7.60, 7.35, -0.38), Vector3(5.75, 0.19, 0.10))
		_box(teal, landing_at + Vector3(side * 10.76, 4.0, -0.36), Vector3(0.26, 2.90, 0.10))
	_sign(festival, "ENGINEERING  MALL", landing_at + Vector3(0.0, 6.75, -0.38), PI, 0.87, Color("#fff0bb"))
	_mesh(festival, truss, _material("Festival frame", Color("#27333c"), 0.40, 0.58), true)
	_mesh(festival, gold, _material("Gold pennants", Color("#e7b95e"), 0.05, 0.70))
	_mesh(festival, teal, _material("Teal club tents", Color("#36979c"), 0.08, 0.74))
	_mesh(festival, coral, _material("Coral club tents", Color("#bd6550"), 0.06, 0.74))
	_mesh(festival, skin, _material("Crowd detail", Color("#c69068"), 0.0, 0.84))


func _festival_flag(parent: Node3D, at: Vector3, index: int) -> void:
	var flag := PlaneMesh.new()
	flag.size = Vector2(1.15, 1.43)
	flag.orientation = PlaneMesh.FACE_Z
	flag.subdivide_width = 6
	flag.subdivide_depth = 8
	var fabric := ShaderMaterial.new()
	fabric.shader = BANNER
	fabric.set_shader_parameter("field", [Color("#233548"), Color("#75513f"), Color("#225653")][index % 3])
	fabric.set_shader_parameter("phase", float(index) * 1.15)
	var instance := MeshInstance3D.new()
	instance.mesh = flag
	instance.material_override = fabric
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = at
	parent.add_child(instance)


func _tree(bark: SurfaceTool, leaves: SurfaceTool, shade: SurfaceTool,
	leaf_cards: Array[Transform3D], at: Vector3, height: float) -> void:
	_beam(bark, at, at + Vector3.UP * height * 0.68, height * 0.043)
	for branch in 6:
		var angle := float(branch) * 2.40 + at.x * 0.04
		var reach := height * (0.19 + float(branch % 3) * 0.025)
		var tip := at + Vector3(cos(angle) * reach, height * (0.58 + float(branch % 3) * 0.13),
			sin(angle) * reach)
		_beam(bark, at + Vector3.UP * height * (0.35 + float(branch) * 0.03), tip, height * 0.023)
		_crown(shade if branch < 3 else leaves, tip, Vector3(height * 0.18, height * 0.18, height * 0.17))
		var phase := PI * 0.5 - angle
		for direction: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, phase + direction * 0.66) * Basis(Vector3.RIGHT, direction * 0.42)
			var dimensions := Vector3(height * 0.56, height * 0.50, 1.0)
			var offset := tip + Vector3(cos(angle), direction * 0.48, sin(angle)) * height * 0.11
			leaf_cards.append(Transform3D(turn.scaled_local(dimensions), offset))
	_crown(leaves, at + Vector3.UP * height * 0.92, Vector3(height * 0.18, height * 0.20, height * 0.17))


func _build_leaf_cards(cards: Array[Transform3D]) -> void:
	var path := "res://art/foliage.png"
	if not ResourceLoader.exists(path):
		return
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE
	material.set_shader_parameter("canopy", load(path) as Texture2D)
	var card := QuadMesh.new()
	card.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = card
	batch.instance_count = cards.size()
	for i in cards.size():
		batch.set_instance_transform(i, cards[i])
	var crowns := MultiMeshInstance3D.new()
	crowns.multimesh = batch
	crowns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowns)


func _crown(surface: SurfaceTool, at: Vector3, radius: Vector3) -> void:
	var top := at + Vector3.UP * radius.y
	var bottom := at - Vector3.UP * radius.y * 0.74
	for segment in 7:
		var a := TAU * float(segment) / 7.0
		var b := TAU * float(segment + 1) / 7.0
		var left := at + Vector3(cos(a) * radius.x, sin(a * 3.0) * radius.y * 0.20, sin(a) * radius.z)
		var right := at + Vector3(cos(b) * radius.x, sin(b * 3.0) * radius.y * 0.20, sin(b) * radius.z)
		_tri(surface, top, left, right)
		_tri(surface, bottom, right, left)


func _build_markers() -> void:
	var item_paint := _surface()
	for point in item_positions:
		_ring(item_paint, point, 0.92, 1.07, 0.026)
		_ring(item_paint, point, 0.17, 0.31, 0.026)
	_mesh(self, item_paint, _material("Equipment station enamel", Color("#639d9a"), 0.05, 0.76))

	_collection_markers = Node3D.new()
	_collection_markers.name = "SurveyTokenStations"
	add_child(_collection_markers)
	var survey_paint := _surface()
	for point in collection_positions:
		_ring(survey_paint, point, 0.82, 1.0, 0.029)
	_mesh(_collection_markers, survey_paint, _material("Survey station enamel", Color("#d1a752"), 0.04, 0.80))

	_checkpoint_markers = Node3D.new()
	_checkpoint_markers.name = "SectorGates"
	add_child(_checkpoint_markers)
	var sectors := _surface()
	var supports := _surface()
	var boards := _surface()
	var gold := _material("Sector gate panels", Color("#e5b555"), 0.15, 0.72)
	for i in checkpoint_positions.size():
		var point := checkpoint_positions[i]
		var index: int = _CHECKPOINT_SAMPLES[i]
		var right := _edge_at(index).normalized()
		var forward := checkpoint_directions[i]
		var width := route_widths[index]
		_strip(sectors, point - forward * 0.38, point + forward * 0.38, right, right,
			-width + 0.40, width - 0.40, 0.021)
		for side: float in [-1.0, 1.0]:
			var edge := point + right * side * (width + 0.42)
			_box(supports, edge + Vector3.UP * 1.53, Vector3(0.12, 3.10, 0.12))
			var a := edge + right * 0.41
			var b := edge - right * 0.41
			_quad(boards, a + Vector3.UP * 2.3, b + Vector3.UP * 2.3,
				b + Vector3.UP * 3.18, a + Vector3.UP * 3.18)
			var facing := atan2(forward.x, forward.z)
			_sign(_checkpoint_markers, "%02d" % (i + 1), edge - forward * 0.032 + Vector3.UP * 2.75,
				facing + PI, 0.32, Color("#231f18"))
			_sign(_checkpoint_markers, "%02d" % (i + 1), edge + forward * 0.032 + Vector3.UP * 2.75,
				facing, 0.32, Color("#231f18"))
	_mesh(_checkpoint_markers, sectors, gold)
	_mesh(_checkpoint_markers, boards, gold)
	_mesh(_checkpoint_markers, supports, _material("Sector gate posts", Color("#404945"), 0.40, 0.55))


func _ring(surface: SurfaceTool, point: Vector3, inner: float, outer: float, elevation: float) -> void:
	var center := point + Vector3.UP * elevation
	for i in 16:
		var a := TAU * float(i) / 16.0
		var b := TAU * float(i + 1) / 16.0
		var first := Vector3(cos(a), 0.0, sin(a))
		var second := Vector3(cos(b), 0.0, sin(b))
		_quad(surface, center + first * inner, center + first * outer,
			center + second * outer, center + second * inner)


func _sign(parent: Node3D, title: String, at: Vector3, heading: float, height: float,
	ink: Color = Color("#eee4ce")) -> void:
	parent.add_child(_label(title, at, heading, height, ink))


func _label(title: String, at: Vector3, heading: float, height: float, ink: Color) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.font_size = 64
	label.pixel_size = height / float(label.font_size)
	label.outline_size = 0
	label.modulate = ink
	label.no_depth_test = false
	label.position = at
	label.rotation.y = heading
	return label


func _strip(surface: SurfaceTool, a: Vector3, b: Vector3, edge_a: Vector3, edge_b: Vector3,
	left: float, right: float, height: float, far_offsets := Vector2.INF) -> void:
	var lift := Vector3.UP * height
	var p := a + edge_a * left + lift
	var q := a + edge_a * right + lift
	var far := far_offsets if far_offsets.is_finite() else Vector2(left, right)
	var r := b + edge_b * far.y + lift
	var s := b + edge_b * far.x + lift
	if left <= right:
		_quad(surface, q, p, s, r)
	else:
		_quad(surface, p, q, r, s)


func _wall(surface: SurfaceTool, a: Vector3, b: Vector3, bottom: float, top: float, side: float) -> void:
	if side < 0.0:
		_wall(surface, b, a, bottom, top, 1.0)
		return
	_quad(surface, a + Vector3.UP * bottom, b + Vector3.UP * bottom,
		b + Vector3.UP * top, a + Vector3.UP * top)


func _beam(surface: SurfaceTool, start: Vector3, end: Vector3, width: float) -> void:
	var y := start.direction_to(end)
	var x := y.cross(Vector3.UP).normalized() if absf(y.y) < 0.98 else Vector3.RIGHT
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	_box(surface, (start + end) * 0.5, Vector3(width, start.distance_to(end), width), Basis(x, y, z))


func _box(surface: SurfaceTool, center: Vector3, dimensions: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var x := basis.x * dimensions.x * 0.5
	var y := basis.y * dimensions.y * 0.5
	var z := basis.z * dimensions.z * 0.5
	var a := center - x - y - z
	var b := center + x - y - z
	var c := center + x + y - z
	var d := center - x + y - z
	var e := center - x - y + z
	var f := center + x - y + z
	var g := center + x + y + z
	var h := center - x + y + z
	_quad(surface, a, b, c, d)
	_quad(surface, f, e, h, g)
	_quad(surface, e, a, d, h)
	_quad(surface, b, f, g, c)
	_quad(surface, d, c, g, h)
	_quad(surface, e, f, b, a)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, b, normal, Vector2.RIGHT)
	_vertex(surface, c, normal, Vector2.ONE)
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, c, normal, Vector2.ONE)
	_vertex(surface, d, normal, Vector2.DOWN)


func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, b, normal, Vector2.RIGHT)
	_vertex(surface, c, normal, Vector2.DOWN)


func _vertex(surface: SurfaceTool, point: Vector3, normal: Vector3, uv: Vector2) -> void:
	surface.set_normal(normal)
	surface.set_uv(uv)
	surface.add_vertex(point)


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _mesh(parent: Node3D, surface: SurfaceTool, material: Material, casts_shadow: bool = false) -> void:
	surface.index()
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = material
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _campus_finish(title: String, ink: Color, finish: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = SURFACE
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("campus_detail", CAMPUS_DETAIL)
	return material


func _material(title: String, ink: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = title
	material.albedo_color = ink
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
