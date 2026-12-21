extends RefCounted
## Batched prop kit for arena and course dressing. Recipes build lamps with
## banners, benches, students, bike racks, picnic tables, planters, hedges,
## railings, market tents, kiosks, flag pairs, bleachers, wall posters,
## windows and trees from a few shared primitives. Every part is one instance
## in a MultiMesh per kind (and per spatial cell when `cell` or `cells` is
## set), so a few hundred props cost a handful of draw calls and add no
## physics bodies.
## Recipes work in a local frame whose -Z faces the road; people face -Z.

const DRESSING_SHADER := preload("res://map/dressing.gdshader")
const BANNER_SHADER := preload("res://map/dressing_banner.gdshader")
const SURFACE_SHADER := preload("res://map/campus_surface.gdshader")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")

## FINE parts and the FAR tree kinds never cast shadows.
enum Kind { BOX, BALL, ROOF, CLOTH, FINE_BOX, FINE_BALL, TRUNK, CROWN, FAR_TRUNK, FAR_CROWN }
enum Finish { PAINT, METAL, LEAF, STONE }

const KIND_NAMES := [
	"Kit boxes", "Kit rounds", "Kit roofs", "Kit banners", "Kit fine parts", "Kit fine rounds", "Kit trunks",
	"Kit crowns", "Kit far trunks", "Kit far crowns",
]
const KIND_SHADOW := [true, true, true, false, false, false, true, true, false, false]
const KIND_COLORS := [true, true, true, true, true, true, false, true, false, true]
const KIND_CUSTOM := [true, true, true, true, true, true, false, false, false, false]
# Campus surface finishes for the tree materials (campus.gd Finish).
const OAK_FINISH := 7
const FOLIAGE_FINISH := 6

const SKIN := ["#f1c7a5", "#d9a07a", "#b97850", "#8d5a3b", "#5f3b26", "#e8b896"]
const OUTFITS := [
	"#cfb991", "#1d1d1f", "#efe7d4", "#c28e3a", "#3b5f8a", "#a23b3b", "#4f7b4a", "#d9d2c3", "#6b4f7a", "#2f6f73",
]
const TROUSERS := ["#25262b", "#3a4250", "#5b4a3a", "#2b3b52", "#6e6a60"]
const HAIR := ["#1f1712", "#3b2618", "#6b4a2b", "#a07a48", "#d8c08a", "#2a2a2a"]
const HEDGES := ["#2f5d33", "#36693a", "#3e6d34"]
const LEAVES := ["#3f7643", "#568447", "#638c42", "#477550", "#728b48"]
const GOODS := ["#e8643c", "#f2c14e", "#5aa9e6", "#7bc67e", "#f4f1de", "#c06c84"]
const WOOD := "#8a6646"
const GLASS := "#3f5866"
const LIT_GLASS := "#ffd9a0"

## Palette with the course_dressing.gd STYLES keys: fields, trims, iron, brass,
## stone, lamp, glow, canvas and dusk.
var style: Dictionary
## Batch cell edge in the parent's units. Zero keeps one batch per kind.
var cell := 0.0
## Batch visibility range end in world metres. Zero keeps batches at any distance.
var reach := 0.0
## Optional per-kind overrides of `cell` and `reach`, indexed by Kind, so
## small parts can batch in small cells that drop out with distance while
## sparse kinds keep a few large batches.
var cells: Array = []
var ranges: Array = []
var census := {"props": 0, "parts": {}, "batches": 0}
## Clearance tests set `auditing` to collect every part as [kind, transform,
## mesh bounds] in the flush parent's space, since a headless MultiMesh keeps
## no transforms.
static var auditing := false
static var audit: Array = []

var _meshes: Array[Mesh] = []
var _mesh_bounds: Array[AABB] = []
var _materials: Array[Material] = []
var _batches := {}
var _counts := {}
var _bounds := {}


func _init(palette: Dictionary, batch_cell := 0.0, batch_reach := 0.0, fine_fade := Vector2.ZERO) -> void:
	style = palette
	cell = batch_cell
	reach = batch_reach
	_prepare(fine_fade)


func _prepare(fine_fade: Vector2) -> void:
	var box := BoxMesh.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 8
	ball.rings = 4
	var cloth := PlaneMesh.new()
	cloth.size = Vector2.ONE
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 3
	cloth.subdivide_depth = 6
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.10
	trunk.bottom_radius = 0.18
	trunk.radial_segments = 6
	trunk.rings = 0
	trunk.height = 1.0
	# The crown hides the trunk's top and the ground its foot.
	trunk.cap_top = false
	trunk.cap_bottom = false
	var crown := SphereMesh.new()
	crown.radial_segments = 8
	crown.rings = 4
	# Heads, knobs and far crowns are small on screen, where an icosahedron
	# reads as round for under half a sphere's triangles.
	var small_round := icosahedron(0.56)
	_meshes = [box, ball, pyramid(), cloth, box, small_round, trunk, crown, trunk, small_round]
	for mesh in _meshes:
		_mesh_bounds.append(mesh.get_aabb())
	_mesh_bounds[Kind.CLOTH] = _mesh_bounds[Kind.CLOTH].grow(0.2)
	var solid := ShaderMaterial.new()
	solid.shader = DRESSING_SHADER
	solid.set_shader_parameter("glow_energy", float(style.get("glow", 0.9)))
	var fine := solid
	if fine_fade.y > 0.0:
		fine = ShaderMaterial.new()
		fine.shader = DRESSING_SHADER
		fine.set_shader_parameter("glow_energy", float(style.get("glow", 0.9)))
		fine.set_shader_parameter("fade_start", fine_fade.x)
		fine.set_shader_parameter("fade_end", fine_fade.y)
	var banner := ShaderMaterial.new()
	banner.shader = BANNER_SHADER
	var bark := _surface("Kit tree bark", Color("#604935"), OAK_FINISH)
	var leaves := _surface("Kit tree leaves", Color.WHITE, FOLIAGE_FINISH, true)
	_materials = [solid, solid, solid, banner, fine, fine, bark, leaves, bark, leaves]


static func _surface(title: String, ink: Color, finish: int, tinted := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = SURFACE_SHADER
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("tint_vertices", tinted)
	material.set_shader_parameter("campus_detail", CAMPUS_DETAIL)
	return material


## A unit square pyramid with its base on y = 0 and the apex at y = 1.
static func pyramid() -> ArrayMesh:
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


## A smooth-shaded icosahedron centred on the origin with its corners
## `radius` out: 20 triangles that stand in for a sphere at a distance.
static func icosahedron(radius: float) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var corners: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	const FACES := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
		[7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10],
		[8, 6, 7], [9, 8, 1],
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in FACES:
		var a := corners[face[0]].normalized()
		var b := corners[face[1]].normalized()
		var c := corners[face[2]].normalized()
		# Godot's front faces wind clockwise as seen from outside.
		var order := [a, c, b] if (b - a).cross(c - a).dot(a + b + c) > 0.0 else [a, b, c]
		for corner: Vector3 in order:
			surface.set_normal(corner)
			surface.add_vertex(corner * radius)
	return surface.commit()


# --- Parts -------------------------------------------------------------------

func part(kind: Kind, frame: Transform3D, offset: Vector3, size: Vector3, color: Color,
		finish := Finish.PAINT, glow := 0.0, turn := Basis.IDENTITY) -> void:
	emit(kind, Transform3D(frame.basis * turn * Basis.from_scale(size), frame * offset), color,
		Color(float(finish), glow, 0.0, 0.0))


## A banner hung across the frame's X axis with its free edge toward -Z, like
## course_dressing.gd's lamp banners. `flutter` scales the wave; flat wall
## banners pass `facing` so the cloth faces -Z and use a low flutter.
func cloth(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, phase: float,
		flutter := 1.0, facing := false) -> void:
	var linear := trim.srgb_to_linear()
	var turn := Basis(Vector3.UP, PI) if facing else Basis(Vector3.UP, PI * 0.5)
	var paint := Color(field.r, field.g, field.b, flutter)
	emit(Kind.CLOTH, Transform3D(frame.basis * turn * Basis.from_scale(Vector3(size.x, size.y, 1.0)), frame * offset),
		paint, Color(linear.r, linear.g, linear.b, phase))


func emit(kind: Kind, xform: Transform3D, color: Color, custom: Color) -> void:
	var size := _kind_cell(kind)
	var key := Vector3i(0, 0, kind)
	if size > 0.0:
		key = Vector3i(floori(xform.origin.x / size), floori(xform.origin.z / size), kind)
	if not _batches.has(key):
		_batches[key] = []
		_counts[key] = 0
	var centre := _cell_centre(key)
	var b := xform.basis
	var o := xform.origin - centre
	var data: Array = _batches[key]
	data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
	if KIND_COLORS[kind]:
		var linear := color.srgb_to_linear()
		data.append_array([linear.r, linear.g, linear.b, color.a])
	if KIND_CUSTOM[kind]:
		data.append_array([custom.r, custom.g, custom.b, custom.a])
	var box := Transform3D(b, o) * _mesh_bounds[kind]
	_bounds[key] = _bounds[key].merge(box) if _counts[key] > 0 else box
	_counts[key] += 1
	if auditing:
		audit.append([kind, xform, _mesh_bounds[kind]])


func _cell_centre(key: Vector3i) -> Vector3:
	var size := _kind_cell(key.z)
	if size <= 0.0:
		return Vector3.ZERO
	return Vector3((key.x + 0.5) * size, 0.0, (key.y + 0.5) * size)


func _kind_cell(kind: int) -> float:
	return float(cells[kind]) if kind < cells.size() else cell


func _kind_reach(kind: int) -> float:
	return float(ranges[kind]) if kind < ranges.size() else reach


## Adds one MultiMesh node per batch under `parent` and clears the batches.
func flush(parent: Node3D) -> void:
	var keys := _batches.keys()
	keys.sort()
	var parts: Dictionary = census.parts
	for key: Vector3i in keys:
		var kind := key.z
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = KIND_COLORS[kind]
		multimesh.use_custom_data = KIND_CUSTOM[kind]
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = _counts[key]
		multimesh.buffer = PackedFloat32Array(_batches[key])
		multimesh.custom_aabb = _bounds[key]
		var node := MultiMeshInstance3D.new()
		node.name = "%s %d %d" % [KIND_NAMES[kind], key.x, key.y] if _kind_cell(kind) > 0.0 else str(KIND_NAMES[kind])
		node.multimesh = multimesh
		node.material_override = _materials[kind]
		node.position = _cell_centre(key)
		if not KIND_SHADOW[kind]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var limit := _kind_reach(kind)
		if limit > 0.0:
			node.visibility_range_end = limit
		parent.add_child(node)
		parts[KIND_NAMES[kind]] = int(parts.get(KIND_NAMES[kind], 0)) + _counts[key]
	census.batches = int(census.batches) + keys.size()
	_batches.clear()
	_counts.clear()
	_bounds.clear()


static func pick(colors: Array, rng: RandomNumberGenerator) -> Color:
	return Color(colors[rng.randi() % colors.size()])


## A frame on the ground at `at` whose -Z points along `toward` (flattened).
static func facing_frame(at: Vector3, toward: Vector3) -> Transform3D:
	var flat := Vector3(toward.x, 0.0, toward.z).normalized()
	return Transform3D(Basis.looking_at(flat), at)


## A frame centred between `a` and `b` with +X running from `a` to `b`.
static func span_frame(a: Vector3, b: Vector3) -> Transform3D:
	var x := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), (a + b) * 0.5)


# --- Recipes -----------------------------------------------------------------

func lamp(frame: Transform3D, index: int, banner := true) -> void:
	var iron := Color(style.iron)
	var brass := Color(style.brass)
	var turned := Basis(Vector3.UP, PI * 0.25)
	census.props += 1
	part(Kind.BOX, frame, Vector3(0, 0.18, 0), Vector3(0.34, 0.36, 0.34), Color(style.stone), Finish.STONE)
	part(Kind.BOX, frame, Vector3(0, 2.46, 0), Vector3(0.11, 4.2, 0.11), iron, Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 4.6, 0), Vector3(0.2, 0.12, 0.2), brass, Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 4.82, 0), Vector3(0.24, 0.3, 0.24), Color(style.lamp), Finish.PAINT, 1.0, turned)
	part(Kind.ROOF, frame, Vector3(0, 4.97, 0), Vector3(0.36, 0.22, 0.36), iron, Finish.METAL, 0.0, turned)
	if not banner:
		return
	for y: float in [4.05, 2.05]:
		part(Kind.FINE_BOX, frame, Vector3(0, y, -0.42), Vector3(0.05, 0.05, 0.84), brass, Finish.METAL)
	var fields: Array = style.fields
	var trims: Array = style.trims
	cloth(frame, Vector3(0, 3.05, -0.45), Vector2(0.78, 1.95), Color(fields[index % fields.size()]),
		Color(trims[index % trims.size()]), index * 0.61)


## Small trackside amenities, as in course_dressing.gd: 0-1 bench and bin,
## 2-3 a group of students, 4 bike rack, 5 planter pair, 6 picnic table,
## 7 bench with students, 8 notice board with a reader.
func amenity(frame: Transform3D, roll: int, rng: RandomNumberGenerator) -> void:
	census.props += 1
	match roll:
		0, 1:
			bench(frame)
			part(Kind.BOX, frame, Vector3(1.3, 0.42, 0), Vector3(0.46, 0.84, 0.46), Color("#2f4a3a"))
			part(Kind.FINE_BOX, frame, Vector3(1.3, 0.87, 0), Vector3(0.5, 0.06, 0.5), Color(style.iron), Finish.METAL)
		2, 3:
			crowd(frame, rng.randi_range(3, 5), rng)
		4:
			bike_rack(frame, rng)
		5:
			for x: float in [-1.0, 1.0]:
				planter(frame, Vector3(x, 0, 0), rng)
		6:
			picnic_table(frame, rng)
		7:
			bench(frame)
			for n in rng.randi_range(1, 2):
				person(frame, Vector3(-0.45 + n * 0.9, 0, 0.06), 0.0, 2, rng)
		8:
			for x: float in [-0.55, 0.55]:
				part(Kind.FINE_BOX, frame, Vector3(x, 0.95, 0), Vector3(0.08, 1.9, 0.08), Color(style.iron), Finish.METAL)
			var fields: Array = style.fields
			var trims: Array = style.trims
			part(Kind.BOX, frame, Vector3(0, 1.45, 0), Vector3(1.3, 0.85, 0.06), Color(fields[0]))
			part(Kind.BOX, frame, Vector3(0, 1.93, 0), Vector3(1.36, 0.12, 0.08), Color(trims[1]))
			person(frame, Vector3(rng.randf_range(-0.3, 0.3), 0, -0.95), PI, 0, rng)


## A loose row of standing students facing the road, some waving or holding signs.
func crowd(frame: Transform3D, count: int, rng: RandomNumberGenerator) -> void:
	for n in count:
		var at := Vector3((n - (count - 1) * 0.5) * 0.62, 0, rng.randf_range(-0.25, 0.25))
		person(frame, at, rng.randf_range(-0.3, 0.3), 1 if rng.randf() < 0.45 else 0, rng)


func planter(frame: Transform3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	part(Kind.BOX, frame, at + Vector3(0, 0.275, 0), Vector3(0.9, 0.55, 0.9), Color(style.stone), Finish.STONE)
	part(Kind.BALL, frame, at + Vector3(0, 0.85, 0), Vector3(0.95, 0.8, 0.95), pick(LEAVES, rng), Finish.LEAF)
	if rng.randf() < 0.5:
		part(Kind.FINE_BALL, frame, at + Vector3(0.18, 1.2, -0.12), Vector3(0.22, 0.2, 0.22), pick(GOODS, rng))


func bench(frame: Transform3D) -> void:
	var wood := Color(WOOD)
	var iron := Color(style.iron)
	part(Kind.BOX, frame, Vector3(0, 0.45, 0), Vector3(1.8, 0.07, 0.48), wood)
	part(Kind.BOX, frame, Vector3(0, 0.74, 0.27), Vector3(1.8, 0.36, 0.06), wood, Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, 0.18))
	for x: float in [-0.82, 0.82]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.22, 0.02), Vector3(0.06, 0.44, 0.44), iron, Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x * 1.05, 0.64, 0.0), Vector3(0.06, 0.05, 0.46), iron, Finish.METAL)


func bike_rack(frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var iron := Color(style.iron)
	for x: float in [-0.9, 0.0, 0.9]:
		for z: float in [-0.3, 0.3]:
			part(Kind.FINE_BOX, frame, Vector3(x, 0.4, z), Vector3(0.05, 0.8, 0.05), iron, Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 0.8, 0), Vector3(0.05, 0.05, 0.65), iron, Finish.METAL)
	for x: float in [-0.45, 0.45]:
		var paint := pick(GOODS, rng)
		for z: float in [-0.5, 0.5]:
			part(Kind.FINE_BALL, frame, Vector3(x, 0.31, z), Vector3(0.05, 0.62, 0.62), Color("#1c1c1e"))
		part(Kind.FINE_BOX, frame, Vector3(x, 0.55, 0), Vector3(0.05, 0.05, 0.92), paint, Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 0.66, 0.24), Vector3(0.05, 0.3, 0.05), paint, Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 0.84, 0.24), Vector3(0.12, 0.05, 0.22), Color("#1c1c1e"))
		part(Kind.FINE_BOX, frame, Vector3(x, 0.86, -0.42), Vector3(0.42, 0.04, 0.04), Color("#1c1c1e"), Finish.METAL)


func picnic_table(frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var wood := Color(WOOD)
	part(Kind.BOX, frame, Vector3(0, 0.74, 0), Vector3(1.6, 0.06, 0.8), wood)
	for z: float in [-0.58, 0.58]:
		part(Kind.BOX, frame, Vector3(0, 0.45, z), Vector3(1.6, 0.05, 0.3), wood)
	for x: float in [-0.65, 0.65]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.37, 0), Vector3(0.06, 0.72, 1.36), wood)
	var count := rng.randi_range(1, 3)
	for n in count:
		var far := n % 2 == 0
		var at := Vector3(-0.4 + (n >> 1) * 0.8, 0, 0.68 if far else -0.68)
		person(frame, at, 0.0 if far else PI, 2, rng)


## A student. Pose 0 stands, 1 waves or holds up a sign, 2 sits on a seat about
## 0.48 high. People face -Z.
func person(frame: Transform3D, at: Vector3, yaw: float, pose: int, rng: RandomNumberGenerator,
		outfit_colors: Array = OUTFITS) -> void:
	var size := rng.randf_range(0.9, 1.06)
	var body := Transform3D(frame.basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), frame * at)
	var skin := pick(SKIN, rng)
	var outfit := pick(outfit_colors, rng)
	var trousers := pick(TROUSERS, rng)
	var hair := pick(HAIR, rng)
	if pose == 2:
		part(Kind.FINE_BOX, body, Vector3(0, 0.56, -0.16), Vector3(0.34, 0.16, 0.46), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.27, -0.38), Vector3(0.3, 0.48, 0.14), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.94, 0.04), Vector3(0.42, 0.6, 0.24), outfit)
		part(Kind.FINE_BALL, body, Vector3(0, 1.38, 0.04), Vector3(0.23, 0.26, 0.24), skin)
		part(Kind.FINE_BALL, body, Vector3(0, 1.46, 0.06), Vector3(0.25, 0.15, 0.26), hair)
		for x: float in [-0.26, 0.26]:
			part(Kind.FINE_BOX, body, Vector3(x, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.PAINT, 0.0,
				Basis(Vector3.RIGHT, 0.5))
		return
	part(Kind.FINE_BOX, body, Vector3(0, 0.41, 0), Vector3(0.32, 0.82, 0.2), trousers)
	part(Kind.FINE_BOX, body, Vector3(0, 1.13, 0), Vector3(0.42, 0.62, 0.24), outfit)
	part(Kind.FINE_BALL, body, Vector3(0, 1.58, 0), Vector3(0.23, 0.26, 0.24), skin)
	part(Kind.FINE_BALL, body, Vector3(0, 1.66, 0.02), Vector3(0.25, 0.15, 0.26), hair)
	if pose == 0:
		for x: float in [-0.26, 0.26]:
			part(Kind.FINE_BOX, body, Vector3(x, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)
		return
	if rng.randf() < 0.3:
		for x: float in [-0.12, 0.12]:
			part(Kind.FINE_BOX, body, Vector3(x, 1.66, -0.04), Vector3(0.09, 0.56, 0.1), outfit)
		var fields: Array = style.fields
		part(Kind.FINE_BOX, body, Vector3(0, 2.02, -0.06), Vector3(0.62, 0.4, 0.03),
			Color(fields[rng.randi() % fields.size()]))
		return
	for x: float in [-0.3, 0.3]:
		part(Kind.FINE_BOX, body, Vector3(x, 1.62, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.PAINT, 0.0,
			Basis(Vector3.BACK, -signf(x) * 0.35))


## A clipped hedge from `a` to `b` on the ground.
func hedge(a: Vector3, b: Vector3, height: float, green: Color, knob: bool) -> void:
	var frame := span_frame(a, b)
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	part(Kind.BOX, frame, Vector3(0, height * 0.5, 0), Vector3(length + 0.06, height, 0.95), green, Finish.LEAF)
	part(Kind.BALL, frame, Vector3(0, height, 0), Vector3(length + 0.12, 0.34, 1.0), green, Finish.LEAF)
	if knob:
		part(Kind.BALL, frame, Vector3(-length * 0.5, height + 0.38, 0), Vector3(0.95, 0.95, 0.95),
			green.lightened(0.06), Finish.LEAF)


## A stone-footed iron railing from `a` to `b` on the ground.
func railing(a: Vector3, b: Vector3, continues: bool) -> void:
	var frame := span_frame(a, b)
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var stone := Color(style.stone)
	var iron := Color(style.iron)
	part(Kind.BOX, frame, Vector3(0, 0.11, 0), Vector3(length, 0.22, 0.32), stone, Finish.STONE)
	var ends: Array[float] = [-length * 0.5]
	if not continues:
		ends.append(length * 0.5)
	for x in ends:
		part(Kind.BOX, frame, Vector3(x, 0.575, 0), Vector3(0.3, 1.15, 0.3), stone, Finish.STONE)
		part(Kind.ROOF, frame, Vector3(x, 1.15, 0), Vector3(0.36, 0.2, 0.36), stone, Finish.STONE)
	for y: float in [0.62, 1.08]:
		part(Kind.FINE_BOX, frame, Vector3(0, y, 0), Vector3(length, 0.045, 0.045), iron, Finish.METAL)
	var pickets := maxi(1, floori((length - 0.3) / 0.42))
	for n in pickets:
		var x := -length * 0.5 + 0.15 + (n + 0.5) * (length - 0.3) / pickets
		part(Kind.FINE_BOX, frame, Vector3(x, 0.65, 0), Vector3(0.035, 0.86, 0.035), iron, Finish.METAL)


## A limestone seat wall from `a` to `b` with students sitting on it facing -Z
## of the span frame (pass the ends so that -Z faces the road).
func seat_wall(a: Vector3, b: Vector3, rng: RandomNumberGenerator, sitters := 0.5) -> void:
	var frame := span_frame(a, b)
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var stone := Color(style.stone)
	census.props += 1
	part(Kind.BOX, frame, Vector3(0, 0.24, 0), Vector3(length, 0.48, 0.45), stone, Finish.STONE)
	part(Kind.BOX, frame, Vector3(0, 0.5, 0), Vector3(length + 0.06, 0.05, 0.53), stone.lightened(0.08), Finish.STONE)
	var seats := floori(length / 0.75)
	for n in seats:
		if rng.randf() > sitters:
			continue
		var x := -length * 0.5 + (n + 0.5) * length / seats + rng.randf_range(-0.08, 0.08)
		person(frame, Vector3(x, 0.02, 0.12), rng.randf_range(-0.15, 0.15), 2, rng)


func tent(frame: Transform3D, index: int, rng: RandomNumberGenerator) -> void:
	census.props += 1
	var canvas: Array = style.canvas
	var trims: Array = style.trims
	var iron := Color(style.iron)
	var dusk: bool = style.get("dusk", false)
	var roof := Color(canvas[index % canvas.size()])
	var trim := Color(trims[index % trims.size()])
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			part(Kind.FINE_BOX, frame, Vector3(x, 1.15, z), Vector3(0.07, 2.3, 0.07), iron, Finish.METAL)
	part(Kind.ROOF, frame, Vector3(0, 2.3, 0), Vector3(3.45, 1.05, 3.45), roof)
	for quarter in 4:
		var turn := Basis(Vector3.UP, quarter * PI * 0.5)
		part(Kind.BOX, frame, turn * Vector3(0, 2.15, -1.7), Vector3(3.45, 0.3, 0.04), trim, Finish.PAINT,
			0.6 if dusk else 0.0, turn)
	part(Kind.BOX, frame, Vector3(0, 1.15, 1.66), Vector3(3.3, 2.3, 0.04), Color(canvas[(index + 1) % canvas.size()]))
	part(Kind.BOX, frame, Vector3(0, 0.45, -1.05), Vector3(2.6, 0.9, 0.5), trim)
	part(Kind.BOX, frame, Vector3(0, 0.93, -1.05), Vector3(2.7, 0.06, 0.6), Color(WOOD))
	for n in 4:
		part(Kind.FINE_BOX, frame, Vector3(-0.95 + n * 0.63, 1.06, -1.05), Vector3(0.36, 0.2, 0.3), pick(GOODS, rng))
	person(frame, Vector3(rng.randf_range(-0.6, 0.6), 0, -0.35), 0.0, 0, rng)
	for n in rng.randi_range(1, 2):
		person(frame, Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-2.5, -2.0)), PI + rng.randf_range(-0.4, 0.4),
			0, rng)
	if dusk:
		part(Kind.BALL, frame, Vector3(0, 2.0, 0), Vector3(0.3, 0.3, 0.3), Color(style.lamp), Finish.PAINT, 1.2)


func kiosk(frame: Transform3D, slot: int, rng: RandomNumberGenerator) -> void:
	census.props += 1
	var fields: Array = style.fields
	var trims: Array = style.trims
	var canvas: Array = style.canvas
	var body := Color(canvas[slot % canvas.size()])
	var field := Color(fields[slot % fields.size()])
	part(Kind.BOX, frame, Vector3(0, 1.2, 0), Vector3(2.2, 2.4, 1.8), body)
	# A kick band and a back poster so the kiosk reads from behind too.
	part(Kind.BOX, frame, Vector3(0, 0.25, 0), Vector3(2.26, 0.5, 1.86), field)
	part(Kind.BOX, frame, Vector3(0, 1.45, 0.91), Vector3(1.4, 1.1, 0.04), Color(trims[slot % trims.size()]))
	part(Kind.BOX, frame, Vector3(0, 1.45, 0.94), Vector3(1.1, 0.8, 0.03), Color(canvas[(slot + 1) % canvas.size()]))
	part(Kind.BOX, frame, Vector3(0, 1.35, -0.91), Vector3(1.5, 0.8, 0.04), Color(style.lamp), Finish.PAINT, 0.7)
	part(Kind.BOX, frame, Vector3(0, 2.47, 0), Vector3(2.6, 0.14, 2.2), Color(style.iron), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 2.0, -1.28), Vector3(2.4, 0.06, 0.9), field, Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, -0.32))
	part(Kind.BOX, frame, Vector3(0, 2.86, -0.4), Vector3(1.8, 0.45, 0.08), Color(trims[(slot + 1) % trims.size()]))
	part(Kind.BOX, frame, Vector3(0, 0.95, -1.05), Vector3(1.7, 0.06, 0.3), Color(WOOD))
	for n in rng.randi_range(2, 3):
		person(frame, Vector3(rng.randf_range(-0.2, 0.2), 0, -1.7 - 0.75 * n), PI, 0, rng)


func flag_pair(frame: Transform3D, slot: int, rng: RandomNumberGenerator) -> void:
	census.props += 1
	var fields: Array = style.fields
	var trims: Array = style.trims
	for n in 2:
		var x := -1.6 + n * 3.2
		part(Kind.BOX, frame, Vector3(x, 0.15, 0), Vector3(0.4, 0.3, 0.4), Color(style.stone), Finish.STONE)
		part(Kind.BOX, frame, Vector3(x, 3.05, 0), Vector3(0.09, 5.5, 0.09), Color(style.iron), Finish.METAL)
		part(Kind.BALL, frame, Vector3(x, 5.86, 0), Vector3(0.16, 0.16, 0.16), Color(style.brass), Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 5.25, -0.6), Vector3(0.04, 0.04, 1.2), Color(style.iron), Finish.METAL)
		cloth(frame, Vector3(x, 4.1, -0.6), Vector2(1.0, 2.3), Color(fields[(slot + n) % fields.size()]),
			Color(trims[(slot + n) % trims.size()]), rng.randf() * TAU)


## Open bleachers `length` long with `rows` tiers rising away from the road
## (+Z), a back rail with a banner band and seated fans facing -Z.
func bleacher(frame: Transform3D, length: float, rows: int, rng: RandomNumberGenerator, jerseys: Array,
		fill := 0.75) -> void:
	census.props += 1
	var iron := Color(style.iron)
	var plank := Color(WOOD)
	var stone := Color(style.stone)
	var fields: Array = style.fields
	var trims: Array = style.trims
	var tread := 0.9
	var rise := 0.45
	var depth := rows * tread
	# Front wall, stepped tiers and a closed back so the stand reads from behind.
	part(Kind.BOX, frame, Vector3(0, 0.35, 0.0), Vector3(length, 0.7, 0.2), stone, Finish.STONE)
	for row in rows:
		var z := (row + 0.5) * tread
		var top := 0.3 + (row + 1) * rise
		part(Kind.BOX, frame, Vector3(0, top * 0.5, z), Vector3(length, top, tread), Color(style.stone).darkened(0.18 + row * 0.02),
			Finish.STONE)
		part(Kind.BOX, frame, Vector3(0, top + 0.03, z + 0.12), Vector3(length - 0.1, 0.07, 0.42),
			plank if row % 2 == 0 else plank.lightened(0.1))
	var back := 0.3 + rows * rise
	for x in range(0, int(length / 2.4) + 1):
		var px := -length * 0.5 + x * length / maxf(1.0, floorf(length / 2.4))
		part(Kind.FINE_BOX, frame, Vector3(px, back + 0.55, depth - 0.1), Vector3(0.06, 1.1, 0.06), iron, Finish.METAL)
	part(Kind.FINE_BOX, frame, Vector3(0, back + 1.08, depth - 0.1), Vector3(length, 0.06, 0.06), iron, Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, back + 0.55, depth - 0.06), Vector3(length, 0.62, 0.05), Color(fields[1 % fields.size()]))
	part(Kind.BOX, frame, Vector3(0, back + 0.55, depth - 0.09), Vector3(length - 0.4, 0.2, 0.03), Color(trims[1 % trims.size()]))
	# Ends.
	for side: float in [-1.0, 1.0]:
		part(Kind.BOX, frame, Vector3(side * (length * 0.5 + 0.1), back * 0.5 + 0.2, depth * 0.5),
			Vector3(0.2, back + 0.4, depth + 0.2), stone, Finish.STONE)
	var seats := floori(length / 0.62)
	for row in rows:
		var z := (row + 0.5) * tread + 0.12
		var top := 0.3 + (row + 1) * rise
		for n in seats:
			if rng.randf() > fill:
				continue
			var x := -length * 0.5 + (n + 0.5) * length / seats + rng.randf_range(-0.06, 0.06)
			var pose := 2 if rng.randf() < 0.7 else 1
			var at := Vector3(x, top - 0.45 if pose == 2 else top + 0.04, z + (0.0 if pose == 2 else -0.05))
			person(frame, at, rng.randf_range(-0.2, 0.2), pose, rng, jerseys)


## A framed graphic poster flat on a wall: the frame's -Z faces out of the
## wall and `at` is the poster centre on the wall face.
func poster(frame: Transform3D, at: Vector3, size: Vector2, slot: int, glow := 0.0) -> void:
	census.props += 1
	var fields: Array = style.fields
	var trims: Array = style.trims
	var canvas: Array = style.canvas
	# The field colour steps on every fourth slot, so designs and colours pair up 16 ways.
	var field := Color(fields[(slot + int(slot / 4.0)) % fields.size()])
	var accent := _contrast(trims, slot + 1, field)
	var paper := _contrast(canvas, slot, field)
	part(Kind.BOX, frame, at + Vector3(0, 0, -0.02), Vector3(size.x + 0.14, size.y + 0.14, 0.04), Color(style.iron), Finish.METAL)
	part(Kind.BOX, frame, at + Vector3(0, 0, -0.05), Vector3(size.x, size.y, 0.03), field, Finish.PAINT, glow)
	match slot % 4:
		0:
			# A bold disc over a band.
			part(Kind.FINE_BOX, frame, at + Vector3(0, -size.y * 0.28, -0.07), Vector3(size.x * 0.86, size.y * 0.16, 0.02),
				accent, Finish.PAINT, glow)
			part(Kind.FINE_BALL, frame, at + Vector3(0, size.y * 0.1, -0.07), Vector3(size.y * 0.46, size.y * 0.46, 0.03),
				paper, Finish.PAINT, glow)
		1:
			# Diagonal chevrons.
			for n in 3:
				part(Kind.FINE_BOX, frame, at + Vector3((n - 1) * size.x * 0.24, 0, -0.07),
					Vector3(size.x * 0.1, size.y * 0.8, 0.02), accent if n != 1 else paper, Finish.PAINT, glow,
					Basis(Vector3.BACK, 0.42))
		2:
			# A kart-shaped block with two wheels.
			part(Kind.FINE_BOX, frame, at + Vector3(0, -size.y * 0.05, -0.07), Vector3(size.x * 0.56, size.y * 0.2, 0.02),
				paper, Finish.PAINT, glow)
			for x: float in [-0.2, 0.2]:
				part(Kind.FINE_BALL, frame, at + Vector3(x * size.x, -size.y * 0.2, -0.075),
					Vector3(size.y * 0.18, size.y * 0.18, 0.02), accent, Finish.PAINT, glow)
			part(Kind.FINE_BOX, frame, at + Vector3(0, size.y * 0.3, -0.07), Vector3(size.x * 0.8, size.y * 0.08, 0.02),
				accent, Finish.PAINT, glow)
		_:
			# Stacked stripes.
			for n in 3:
				part(Kind.FINE_BOX, frame, at + Vector3(0, (n - 1) * size.y * 0.26, -0.07),
					Vector3(size.x * (0.8 - n * 0.16), size.y * 0.12, 0.02), paper if n % 2 == 0 else accent,
					Finish.PAINT, glow)


## The first of `colors` from `start` on that differs from `field`.
static func _contrast(colors: Array, start: int, field: Color) -> Color:
	for n in colors.size():
		if not Color(colors[(start + n) % colors.size()]).is_equal_approx(field):
			return Color(colors[(start + n) % colors.size()])
	return Color(colors[start % colors.size()])


## A window on a wall: stone surround, glass and a sill. `at` is the centre on
## the wall face and the frame's -Z faces out of the wall.
func window(frame: Transform3D, at: Vector3, size: Vector2, lit: bool) -> void:
	var stone := Color(style.stone)
	part(Kind.BOX, frame, at + Vector3(0, 0, -0.04), Vector3(size.x + 0.3, size.y + 0.3, 0.08), stone, Finish.STONE)
	part(Kind.BOX, frame, at + Vector3(0, 0, -0.07), Vector3(size.x, size.y, 0.06),
		Color(LIT_GLASS) if lit else Color(GLASS), Finish.PAINT if lit else Finish.METAL, 0.45 if lit else 0.0)
	part(Kind.BOX, frame, at + Vector3(0, -size.y * 0.5 - 0.15, -0.12), Vector3(size.x + 0.45, 0.1, 0.24), stone.lightened(0.06),
		Finish.STONE)
	part(Kind.FINE_BOX, frame, at + Vector3(0, 0, -0.1), Vector3(0.06, size.y, 0.04), Color(style.iron), Finish.METAL)
	part(Kind.FINE_BOX, frame, at + Vector3(0, size.y * 0.12, -0.1), Vector3(size.x, 0.05, 0.04), Color(style.iron), Finish.METAL)


## A tree whose crown centre stands `height` above `at`, `spread` across. Trees
## without `shade` go to the FAR kinds and cast no shadow.
func tree(at: Vector3, height: float, spread: float, lobes: int, tree_seed: int, trunk := 0.52,
		shade := true) -> void:
	census.props += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var green := pick(LEAVES, rng)
	var crown := at + Vector3.UP * height
	var crown_kind := Kind.CROWN if shade else Kind.FAR_CROWN
	emit(Kind.TRUNK if shade else Kind.FAR_TRUNK, Transform3D(Basis.from_scale(Vector3(spread * trunk, height,
		spread * trunk)), at + Vector3.UP * height * 0.5), Color.WHITE, Color())
	emit(crown_kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(spread, spread * 0.83, spread)),
		crown), green.darkened(0.12), Color())
	var phase := rng.randf() * TAU
	for i in lobes:
		var angle := phase + TAU * float(i) / lobes
		var lobe_reach := spread * rng.randf_range(0.28, 0.47)
		var offset := Vector3(cos(angle) * lobe_reach, rng.randf_range(0.22, 1.5), sin(angle) * lobe_reach)
		var size := spread * rng.randf_range(0.51, 0.78)
		emit(crown_kind, Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(size, size * 0.94, size)), crown + offset),
			green.lightened(rng.randf_range(0.03, 0.19)), Color())
