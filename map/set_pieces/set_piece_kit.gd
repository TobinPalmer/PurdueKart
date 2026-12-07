extends Node3D
## Batched prop kit for the hand-placed set pieces. A piece adds its parts in
## campus content metres and flush() packs each kind into one MultiMesh under
## this node, so a festival of stalls, people and trees costs a handful of
## draws. Small parts cast no shadow and shrink away with distance, and lamps
## glow through their finish instead of adding lights.

const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const DRESSING_SHADER := preload("res://map/dressing.gdshader")
const BANNER_SHADER := preload("res://map/dressing_banner.gdshader")

enum Kind { BOX, BALL, ROOF, CLOTH, FINE_BOX, FINE_BALL, TRUNK, CROWN }
## The dressing shader's finishes, carried in INSTANCE_CUSTOM.r.
enum Finish { PAINT, METAL, LEAF, STONE }
const KIND_NAMES := ["Boxes", "Balls", "Roofs", "Cloth", "Fine boxes", "Fine balls", "Trunks", "Crowns"]
## Visibility ranges in world metres, as for the trackside dressing.
const KIND_RANGE := [430.0, 400.0, 430.0, 330.0, 205.0, 195.0, 470.0, 470.0]
const KIND_SHADOW := [true, true, true, false, false, false, true, true]
const KIND_COLORS := [true, true, true, true, true, true, false, true]
const KIND_CUSTOM := [true, true, true, true, true, true, false, false]
## Fine parts shrink away between these camera distances in metres.
const FINE_FADE := Vector2(105.0, 135.0)
const GROUND := -0.08
const LABEL_RANGE := 160.0
## Campus surface finishes for the shared tree materials.
const FOLIAGE_FINISH := 6
const OAK_FINISH := 7

const SKIN := ["#efc4a0", "#d69e78", "#b4754e", "#8a573a", "#5c3a25", "#e6b592"]
const OUTFITS := ["#d9a93f", "#2b2a2e", "#f0e3c4", "#3e6f9e", "#b8483b", "#5f8f5a", "#8d6bb0",
	"#e07a3a", "#3b8f8c", "#c8c2b4"]
const TROUSERS := ["#24252a", "#384152", "#594836", "#2a3a51", "#6b675d"]
const HAIR := ["#1e1611", "#3a2517", "#69482a", "#9e7746", "#d5bd88", "#292929"]
const LEAVES := ["#3d7442", "#548346", "#618b41", "#45744f", "#6f8a47"]
const HEDGES := ["#2e5c32", "#356839", "#3d6c33"]
const IRON := "#2f3033"
const WOOD := "#8b6747"
const STONE := "#b9b0a1"

var census := {"props": 0, "people": 0, "trees": 0, "parts": {}, "batches": 0, "skipped": 0}
## The footprints this kit reserved, for the QA plans.
var reserved: Array[Rect2] = []
var _campus
var _reservations: Array[Rect2] = []
var _rooms: Array[Rect2] = []
var _claims := PackedVector3Array()
var _data: Array[PackedFloat32Array] = []
var _counts := PackedInt32Array()
var _bounds: Array[AABB] = []
var _meshes: Array[Mesh] = []
var _mesh_bounds: Array[AABB] = []
var _materials: Array[Material] = []
var _labels: Array[Label3D] = []


## Prepares an empty kit for `course` whose parts are stored relative to
## `origin` (content metres). `reservations` is the campus list the trees,
## beds and dressing plan around.
func setup(campus, course: int, reservations: Array[Rect2], origin: Vector3) -> void:
	_campus = campus
	_reservations = reservations
	position = Vector3(origin.x, 0.0, origin.z)
	for room: InteriorRoutes.Room in InteriorRoutes.ROOMS:
		if InteriorRoutes.active(course, room):
			var box: AABB = InteriorRoutes.ROOMS[room]
			_rooms.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	_prepare()


# --- Placement ---------------------------------------------------------------

## True when a circle of `radius` at `at` keeps `margin` metres off the road
## verge and clear of buildings, indoor rooms, reserved ground, blocked circles
## and this kit's earlier claims. Stalls and people may stand on paths and
## plazas; trees and hedges pass `paving = false` to keep off them.
func fits(at: Vector3, radius: float, margin := 0.8, paving := true) -> bool:
	var plan := Vector2(at.x, at.z)
	if not _campus._landscape_clear(at, radius + margin):
		return false
	if not _campus._context_clear(plan, radius, not paving):
		return false
	for room in _rooms:
		if room.grow(radius).has_point(plan):
			return false
	for area in _reservations:
		if area.grow(radius).has_point(plan):
			return false
	for circle: Vector3 in _campus._dressing_blocked:
		var gap := circle.z + radius
		if plan.distance_squared_to(Vector2(circle.x, circle.y)) < gap * gap:
			return false
	return not claimed(plan, radius)


## True when a circle of `radius` overlaps a prop this kit already placed.
func claimed(plan: Vector2, radius: float) -> bool:
	for circle in _claims:
		var gap := circle.z + radius
		if plan.distance_squared_to(Vector2(circle.x, circle.y)) < gap * gap:
			return true
	return false


func claim(at: Vector3, radius: float) -> void:
	_claims.append(Vector3(at.x, at.z, radius))


## Keeps GIS trees, beds and dressing out of `area` (content plan metres).
func reserve(area: Rect2) -> void:
	_reservations.append(area)
	reserved.append(area)


## Hands every claimed circle to the trackside dressing and the landscape so
## they keep off the piece.
func block_dressing() -> void:
	for circle in _claims:
		_campus._block_dressing(Vector3(circle.x, 0.0, circle.y), circle.z)


## Counts a part of the piece that did not fit; `what` names it for the census.
func skip(what := "") -> void:
	census.skipped += 1
	if not what.is_empty():
		(census.get_or_add("skips", []) as Array).append(what)


static func ground_frame(x: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, GROUND, z))


## The plan bounds, in content metres, of a rectangle given in a frame's
## local x and z.
static func plan_rect(frame: Transform3D, area: Rect2) -> Rect2:
	var corners: Array[Vector2] = [area.position, Vector2(area.end.x, area.position.y), area.end,
		Vector2(area.position.x, area.end.y)]
	var first := frame * Vector3(corners[0].x, 0.0, corners[0].y)
	var plan := Rect2(first.x, first.z, 0.0, 0.0)
	for corner in corners:
		var at := frame * Vector3(corner.x, 0.0, corner.y)
		plan = plan.expand(Vector2(at.x, at.z))
	return plan


## A frame at `at` whose -z faces `target` on the ground plane.
static func facing(at: Vector3, target: Vector3) -> Transform3D:
	var look := Vector3(target.x - at.x, 0.0, target.z - at.z)
	if look.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY, Vector3(at.x, GROUND, at.z))
	return Transform3D(Basis.looking_at(look.normalized()), Vector3(at.x, GROUND, at.z))


# --- Props -------------------------------------------------------------------

## A standing, cheering, seated or flag-waving figure with its feet at
## `frame * at`, facing the frame's -z turned by `yaw`.
enum Pose { STANDING, CHEERING, SEATED, WAVING, STRIDING }

func person(frame: Transform3D, at: Vector3, yaw: float, pose: Pose, rng: RandomNumberGenerator,
		flag := Color(0, 0, 0, 0)) -> void:
	census.people += 1
	var size := rng.randf_range(0.9, 1.06)
	var body := Transform3D(frame.basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), frame * at)
	var skin := _pick(SKIN, rng)
	var outfit := _pick(OUTFITS, rng)
	var trousers := _pick(TROUSERS, rng)
	var hair := _pick(HAIR, rng)
	if pose == Pose.SEATED:
		part(Kind.FINE_BOX, body, Vector3(0, 0.56, -0.16), Vector3(0.34, 0.16, 0.46), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.27, -0.38), Vector3(0.3, 0.48, 0.14), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.94, 0.04), Vector3(0.42, 0.6, 0.24), outfit)
		part(Kind.FINE_BALL, body, Vector3(0, 1.38, 0.04), Vector3(0.23, 0.26, 0.24), skin)
		part(Kind.FINE_BALL, body, Vector3(0, 1.46, 0.06), Vector3(0.25, 0.15, 0.26), hair)
		for x: float in [-0.26, 0.26]:
			part(Kind.FINE_BOX, body, Vector3(x, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.PAINT, 0.0,
				Basis(Vector3.RIGHT, 0.5))
		return
	if pose == Pose.STRIDING:
		for x: float in [-0.09, 0.09]:
			part(Kind.FINE_BOX, body, Vector3(x, 0.41, 0), Vector3(0.14, 0.84, 0.18), trousers, Finish.PAINT, 0.0,
				Basis(Vector3.RIGHT, signf(x) * 0.28))
	else:
		part(Kind.FINE_BOX, body, Vector3(0, 0.41, 0), Vector3(0.32, 0.82, 0.2), trousers)
	part(Kind.FINE_BOX, body, Vector3(0, 1.13, 0), Vector3(0.42, 0.62, 0.24), outfit)
	part(Kind.FINE_BALL, body, Vector3(0, 1.58, 0), Vector3(0.23, 0.26, 0.24), skin)
	part(Kind.FINE_BALL, body, Vector3(0, 1.66, 0.02), Vector3(0.25, 0.15, 0.26), hair)
	match pose:
		Pose.CHEERING:
			for x: float in [-0.3, 0.3]:
				part(Kind.FINE_BOX, body, Vector3(x, 1.62, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.PAINT, 0.0,
					Basis(Vector3.BACK, -signf(x) * 0.35))
		Pose.WAVING:
			part(Kind.FINE_BOX, body, Vector3(-0.26, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)
			part(Kind.FINE_BOX, body, Vector3(0.3, 1.6, 0), Vector3(0.1, 0.56, 0.11), outfit, Finish.PAINT, 0.0,
				Basis(Vector3.BACK, -0.3))
			part(Kind.FINE_BOX, body, Vector3(0.42, 2.1, 0), Vector3(0.03, 1.1, 0.03), Color(IRON), Finish.METAL)
			var field := flag if flag.a > 0.0 else _pick(OUTFITS, rng)
			part(Kind.FINE_BOX, body, Vector3(0.72, 2.42, 0), Vector3(0.58, 0.4, 0.02), field)
		_:
			for x: float in [-0.26, 0.26]:
				part(Kind.FINE_BOX, body, Vector3(x, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)


## A group of `count` people standing in a loose ring around `centre`, chatting.
func group(centre: Vector3, count: int, rng: RandomNumberGenerator, seated := false) -> void:
	census.props += 1
	var phase := rng.randf() * TAU
	var frame := Transform3D(Basis.IDENTITY, Vector3(centre.x, GROUND, centre.z))
	for n in count:
		var angle := phase + TAU * float(n) / count + rng.randf_range(-0.3, 0.3)
		var reach := rng.randf_range(0.55, 0.85) if count > 2 else 0.45
		var at := Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
		# Face the middle of the group.
		var yaw := atan2(at.x, at.z)
		var pose: Pose = Pose.SEATED if seated else (Pose.STANDING if rng.randf() < 0.7 else Pose.CHEERING)
		person(frame, at, yaw, pose, rng)


## A broadleaf tree with its root at `at`.
func tree(at: Vector3, height: float, spread: float, lobes: int, tree_seed: int) -> void:
	census.trees += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var green := _pick(LEAVES, rng)
	var root := Vector3(at.x, GROUND, at.z)
	var crown := root + Vector3.UP * height
	_emit(Kind.TRUNK, Transform3D(Basis.from_scale(Vector3(spread * 0.52, height, spread * 0.52)),
		root + Vector3.UP * height * 0.5), Color.WHITE, Color())
	_emit(Kind.CROWN, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(spread, spread * 0.83, spread)),
		crown), green.darkened(0.12), Color())
	var phase := rng.randf() * TAU
	for i in lobes:
		var angle := phase + TAU * float(i) / lobes
		var reach := spread * rng.randf_range(0.28, 0.47)
		var offset := Vector3(cos(angle) * reach, rng.randf_range(0.22, 1.5), sin(angle) * reach)
		var size := spread * rng.randf_range(0.51, 0.78)
		_emit(Kind.CROWN, Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(size, size * 0.94, size)), crown + offset),
			green.lightened(rng.randf_range(0.03, 0.19)), Color())


## A clipped hedge run from `a` to `b`.
func hedge(a: Vector3, b: Vector3, height: float, green: Color, knobs := false) -> void:
	census.props += 1
	var frame := _span_frame(a, b)
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	part(Kind.BOX, frame, Vector3(0, height * 0.5, 0), Vector3(length + 0.06, height, 0.9), green, Finish.LEAF)
	part(Kind.BALL, frame, Vector3(0, height, 0), Vector3(length + 0.12, 0.32, 0.95), green, Finish.LEAF)
	if knobs:
		part(Kind.BALL, frame, Vector3(0, height + 0.36, 0), Vector3(0.9, 0.9, 0.9), green.lightened(0.06), Finish.LEAF)


## A low hedge ring of `radius` around `centre` with gaps at the given angles.
func hedge_ring(centre: Vector3, radius: float, height: float, green: Color, segments: int,
		gaps: PackedFloat32Array = PackedFloat32Array()) -> void:
	for n in segments:
		var a0 := TAU * float(n) / segments
		var a1 := TAU * float(n + 1) / segments
		var middle := (a0 + a1) * 0.5
		var open := false
		for gap in gaps:
			if absf(angle_difference(middle, gap)) < PI / segments + 0.01:
				open = true
		if open:
			continue
		hedge(centre + Vector3(cos(a0), 0, sin(a0)) * radius, centre + Vector3(cos(a1), 0, sin(a1)) * radius,
			height, green, n % 3 == 0)


## A market stall facing the frame's -z: four poles, a peaked canvas roof with
## valances, a back wall, a counter with goods, a vendor and customers.
func stall(frame: Transform3D, canvas: Color, trim: Color, back: Color, rng: RandomNumberGenerator,
		customers := 2) -> void:
	census.props += 1
	var iron := Color(IRON)
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			part(Kind.FINE_BOX, frame, Vector3(x, 1.15, z), Vector3(0.07, 2.3, 0.07), iron, Finish.METAL)
	part(Kind.ROOF, frame, Vector3(0, 2.3, 0), Vector3(3.45, 1.05, 3.45), canvas)
	for quarter in 4:
		var turn := Basis(Vector3.UP, quarter * PI * 0.5)
		part(Kind.BOX, frame, turn * Vector3(0, 2.15, -1.7), Vector3(3.45, 0.3, 0.04), trim, Finish.PAINT, 0.0, turn)
	part(Kind.BOX, frame, Vector3(0, 1.15, 1.66), Vector3(3.3, 2.3, 0.04), back)
	part(Kind.BOX, frame, Vector3(0, 0.45, -1.05), Vector3(2.6, 0.9, 0.5), trim)
	part(Kind.BOX, frame, Vector3(0, 0.93, -1.05), Vector3(2.7, 0.06, 0.6), Color(WOOD))
	for n in 4:
		part(Kind.FINE_BOX, frame, Vector3(-0.95 + n * 0.63, 1.06, -1.05), Vector3(0.36, 0.2, 0.3),
			_pick(OUTFITS, rng))
	person(frame, Vector3(rng.randf_range(-0.6, 0.6), 0, -0.35), 0.0, Pose.STANDING, rng)
	for n in customers:
		person(frame, Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-2.6, -2.0)), PI + rng.randf_range(-0.4, 0.4),
			Pose.STANDING, rng)


## A banner pole: a stone foot, a mast `height` tall, an arm and a hanging
## banner on the frame's -z side.
func banner_pole(frame: Transform3D, offset: Vector3, height: float, field: Color, trim: Color, phase: float) -> void:
	census.props += 1
	part(Kind.BOX, frame, offset + Vector3(0, 0.15, 0), Vector3(0.4, 0.3, 0.4), Color(STONE), Finish.STONE)
	part(Kind.BOX, frame, offset + Vector3(0, height * 0.5 + 0.3, 0), Vector3(0.09, height, 0.09), Color(IRON), Finish.METAL)
	part(Kind.BALL, frame, offset + Vector3(0, height + 0.36, 0), Vector3(0.16, 0.16, 0.16), Color("#c9a44e"), Finish.METAL)
	part(Kind.FINE_BOX, frame, offset + Vector3(0, height - 0.25, -0.6), Vector3(0.04, 0.04, 1.2), Color(IRON), Finish.METAL)
	banner(frame, offset + Vector3(0, height - 1.4, -0.6), Vector2(1.0, 2.3), field, trim, phase, 1.0,
		Basis(Vector3.UP, PI * 0.5))


## A fluttering cloth `size` metres facing the frame's +z (turned by `turn`).
## `flutter` scales the wave, so banners can hang flat against a wall.
func banner(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, phase: float,
		flutter := 1.0, turn := Basis.IDENTITY) -> void:
	var linear := trim.srgb_to_linear()
	field.a = flutter
	_emit(Kind.CLOTH, Transform3D(frame.basis * turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), frame * offset),
		field, Color(linear.r, linear.g, linear.b, phase))


## A string of small pennants hanging from `a` to `b` with `sag` metres of droop.
func pennants(a: Vector3, b: Vector3, sag: float, colors: Array, count: int) -> void:
	census.props += 1
	var previous := a
	for n in range(1, count + 1):
		var t := float(n) / count
		var point := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_line(previous, point, 0.025, Color(IRON))
		var middle := previous.lerp(point, 0.5)
		var along := Vector3(point.x - previous.x, 0.0, point.z - previous.z)
		var frame := Transform3D(Basis(Vector3.UP, atan2(along.x, along.z) + PI * 0.5), middle)
		var color := Color(colors[n % colors.size()])
		# A downward triangle: a thin box tipped into a diamond reads as a pennant.
		part(Kind.FINE_BOX, frame, Vector3(0, -0.2, 0), Vector3(0.3, 0.3, 0.02), color, Finish.PAINT, 0.0,
			Basis(Vector3.BACK, PI * 0.25))
		previous = point


## A thin bar between two points.
func _line(a: Vector3, b: Vector3, thickness: float, color: Color, kind := Kind.FINE_BOX) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.01:
		return
	var y := span / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_emit(kind, Transform3D(Basis(x * thickness, y * length, z * thickness), (a + b) * 0.5), color, Color(1, 0, 0, 0))


## A bar between two points with a finish, for trusses and frames.
func beam(a: Vector3, b: Vector3, thickness: float, color: Color, finish := Finish.METAL, fine := false) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.01:
		return
	var y := span / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_emit(Kind.FINE_BOX if fine else Kind.BOX, Transform3D(Basis(x * thickness, y * length, z * thickness), (a + b) * 0.5),
		color, Color(float(finish), 0.0, 0.0, 0.0))


## A Label3D sign; the text reads toward the frame's +z.
func label(text: String, frame: Transform3D, offset: Vector3, pixel: float, color: Color, outline: Color) -> Label3D:
	var board := Label3D.new()
	board.text = text
	board.pixel_size = pixel
	board.font_size = 96
	board.outline_size = 18
	board.modulate = color
	board.outline_modulate = outline
	board.double_sided = false
	board.visibility_range_end = LABEL_RANGE
	board.transform = Transform3D(frame.basis, frame * offset).translated(-position)
	board.name = text.capitalize()
	add_child(board)
	_labels.append(board)
	return board


# --- Batching ----------------------------------------------------------------

func _prepare() -> void:
	var box := BoxMesh.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	var cloth := PlaneMesh.new()
	cloth.size = Vector2.ONE
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 3
	cloth.subdivide_depth = 6
	var fine_ball := SphereMesh.new()
	fine_ball.radial_segments = 8
	fine_ball.rings = 4
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.10
	trunk.bottom_radius = 0.18
	trunk.radial_segments = 6
	trunk.rings = 0
	trunk.height = 1.0
	var crown := SphereMesh.new()
	crown.radial_segments = 10
	crown.rings = 6
	_meshes = [box, ball, _pyramid(), cloth, box, fine_ball, trunk, crown]
	_mesh_bounds.clear()
	for mesh in _meshes:
		_mesh_bounds.append(mesh.get_aabb())
	_mesh_bounds[Kind.CLOTH] = _mesh_bounds[Kind.CLOTH].grow(0.2)
	var solid := ShaderMaterial.new()
	solid.shader = DRESSING_SHADER
	solid.set_shader_parameter("glow_energy", 0.9)
	var fine := ShaderMaterial.new()
	fine.shader = DRESSING_SHADER
	fine.set_shader_parameter("glow_energy", 0.9)
	fine.set_shader_parameter("fade_start", FINE_FADE.x)
	fine.set_shader_parameter("fade_end", FINE_FADE.y)
	var cloth_material := ShaderMaterial.new()
	cloth_material.shader = BANNER_SHADER
	var bark: Material = _campus._surface_material("Campus tree bark", Color("#604935"), OAK_FINISH)
	var leaves: Material = _campus._surface_material("Campus tree leaves", Color.WHITE, FOLIAGE_FINISH, true)
	_materials = [solid, solid, solid, cloth_material, fine, fine, bark, leaves]
	_data.clear()
	_bounds.clear()
	_counts.resize(Kind.size())
	_counts.fill(0)
	for kind in Kind.size():
		_data.append(PackedFloat32Array())
		_bounds.append(AABB())


static func _pyramid() -> ArrayMesh:
	# A unit square pyramid with its base on y = 0 and the apex at y = 1.
	var corners: Array[Vector3] = [
		Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5),
	]
	var apex := Vector3.UP
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var outward := Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5)
		var normal := (b - a).cross(apex - a).normalized()
		var outward_facing := normal.dot(outward) > 0.0
		# Godot's front faces wind clockwise as seen from outside.
		var order := [a, apex, b] if outward_facing else [a, b, apex]
		var shade := normal if outward_facing else -normal
		for vertex: Vector3 in order:
			surface.set_normal(shade)
			surface.add_vertex(vertex)
	for triangle: Array in [[0, 2, 1], [0, 3, 2]]:
		for index: int in triangle:
			surface.set_normal(Vector3.DOWN)
			surface.add_vertex(corners[index])
	return surface.commit()


func part(kind: Kind, frame: Transform3D, offset: Vector3, size: Vector3, color: Color,
		finish := Finish.PAINT, glow := 0.0, turn := Basis.IDENTITY) -> void:
	_emit(kind, Transform3D(frame.basis * turn * Basis.from_scale(size), frame * offset), color,
		Color(float(finish), glow, 0.0, 0.0))


func _emit(kind: Kind, xform: Transform3D, color: Color, custom: Color) -> void:
	var b := xform.basis
	var o := xform.origin - position
	# Take the buffer out of the list while it grows, so appending does not
	# copy a shared array every time.
	var data := _data[kind]
	_data[kind] = PackedFloat32Array()
	data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
	if KIND_COLORS[kind]:
		var linear := color.srgb_to_linear()
		data.append_array([linear.r, linear.g, linear.b, linear.a])
	if KIND_CUSTOM[kind]:
		data.append_array([custom.r, custom.g, custom.b, custom.a])
	_data[kind] = data
	var box := Transform3D(b, o) * _mesh_bounds[kind]
	_bounds[kind] = _bounds[kind].merge(box) if _counts[kind] > 0 else box
	_counts[kind] += 1


## Packs every kind into one MultiMesh child and frees the staging buffers.
func flush() -> void:
	var parts := {}
	var batches := 0
	for kind in Kind.size():
		if _counts[kind] == 0:
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = KIND_COLORS[kind]
		multimesh.use_custom_data = KIND_CUSTOM[kind]
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = _counts[kind]
		multimesh.buffer = _data[kind]
		multimesh.custom_aabb = _bounds[kind]
		var node := MultiMeshInstance3D.new()
		node.name = KIND_NAMES[kind]
		node.multimesh = multimesh
		node.material_override = _materials[kind]
		if not KIND_SHADOW[kind]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = KIND_RANGE[kind]
		add_child(node)
		parts[KIND_NAMES[kind]] = _counts[kind]
		batches += 1
	census.parts = parts
	census.batches = batches
	census.labels = _labels.size()
	_data.clear()


static func _span_frame(a: Vector3, b: Vector3) -> Transform3D:
	var x := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3((a.x + b.x) * 0.5, GROUND, (a.z + b.z) * 0.5))


static func _pick(colors: Array, rng: RandomNumberGenerator) -> Color:
	return Color(colors[rng.randi() % colors.size()])
