extends Node3D
## Batched prop kit for the Boilermaker Cup route festivals. A festival adds
## parts in campus content metres and flush() packs each kind into one
## MultiMesh under this node, so a stretch of stalls, people and trees costs a
## handful of draws. Small parts cast no shadow and shrink away with distance,
## and lamps glow through their finish instead of adding lights. Adapted from
## the mk-setpieces kit (8d4490e): kits along one route share their meshes and
## materials, crowds can use a lighter figure, and parts are written straight
## into each kind's instance buffer so a lap of festival builds quickly.

const DRESSING_SHADER := preload("res://map/dressing.gdshader")
const BANNER_SHADER := preload("res://map/dressing_banner.gdshader")

enum Kind { BOX, BALL, ROOF, CLOTH, FINE_BOX, FINE_BALL, TRUNK, CROWN }
## The dressing shader's finishes, carried in INSTANCE_CUSTOM.r.
enum Finish { PAINT, METAL, LEAF, STONE }
enum Pose { STANDING, CHEERING, SEATED, WAVING, STRIDING }
const KIND_NAMES := ["Boxes", "Balls", "Roofs", "Cloth", "Fine boxes", "Fine balls", "Trunks", "Crowns"]
## Visibility ranges in world metres, as for the trackside dressing.
const KIND_RANGE := [430.0, 400.0, 430.0, 330.0, 205.0, 195.0, 470.0, 470.0]
## Only canopy roofs and tree crowns are big enough to cast shadows.
const KIND_SHADOW := [false, false, true, false, false, false, false, true]
const KIND_COLORS := [true, true, true, true, true, true, false, true]
const KIND_CUSTOM := [true, true, true, true, true, true, false, false]
## Floats per instance: a 3x4 transform, then the colour and custom data the
## kind carries.
const KIND_STRIDE: Array[int] = [20, 20, 20, 20, 20, 20, 12, 16]
## Bounds are padded this far around the part origins; no part reaches further.
const REACH := 5.0
## Fine parts shrink away between these camera distances in metres.
const FINE_FADE := Vector2(105.0, 135.0)
const GROUND := -0.08
## Campus surface finishes for the shared tree materials.
const FOLIAGE_FINISH := 6
const OAK_FINISH := 7

const SKIN: Array[Color] = [Color("#efc4a0"), Color("#d69e78"), Color("#b4754e"), Color("#8a573a"),
	Color("#5c3a25"), Color("#e6b592")]
const OUTFITS: Array[Color] = [Color("#d9a93f"), Color("#2b2a2e"), Color("#f0e3c4"), Color("#3e6f9e"),
	Color("#b8483b"), Color("#5f8f5a"), Color("#8d6bb0"), Color("#e07a3a"), Color("#3b8f8c"), Color("#c8c2b4")]
const TROUSERS: Array[Color] = [Color("#24252a"), Color("#384152"), Color("#594836"), Color("#2a3a51"),
	Color("#6b675d")]
const HAIR: Array[Color] = [Color("#1e1611"), Color("#3a2517"), Color("#69482a"), Color("#9e7746"),
	Color("#d5bd88"), Color("#292929")]
const LEAVES: Array[Color] = [Color("#3d7442"), Color("#548346"), Color("#618b41"), Color("#45744f"),
	Color("#6f8a47")]
const HEDGES: Array[Color] = [Color("#2e5c32"), Color("#356839"), Color("#3d6c33")]
const IRON := Color("#2f3033")
const WOOD := Color("#8b6747")
const STONE := Color("#b9b0a1")
const BRASS := Color("#c9a44e")

const SEATED_ARM := Basis(Vector3.RIGHT, 0.5)
const STRIDE_LEFT := Basis(Vector3.RIGHT, -0.28)
const STRIDE_RIGHT := Basis(Vector3.RIGHT, 0.28)
const CHEER_LEFT := Basis(Vector3.BACK, 0.35)
const CHEER_RIGHT := Basis(Vector3.BACK, -0.35)
const WAVE_ARM := Basis(Vector3.BACK, -0.3)
const QUARTER := Basis(Vector3.UP, PI * 0.5)
const PENNANT := Basis(Vector3.BACK, PI * 0.25)

var census := {"props": 0, "people": 0, "trees": 0, "parts": {}, "batches": 0}
var _campus
var _origin := Vector3.ZERO
var _people := 0
var _trees := 0
var _props := 0
var _data: Array[PackedFloat32Array] = []
var _fill := PackedInt32Array()
var _low: Array[Vector3] = []
var _high: Array[Vector3] = []
var _meshes: Array[Mesh] = []
var _materials: Array[Material] = []


## Prepares an empty kit whose parts are stored relative to `origin` (content
## metres). A `share` kit lends its meshes and materials, so kits batched along
## one route keep a single set.
func setup(campus, origin: Vector3, share: Node3D = null) -> void:
	_campus = campus
	_origin = Vector3(origin.x, 0.0, origin.z)
	position = _origin
	_prepare(share)


# --- Props -------------------------------------------------------------------

## A standing, cheering, seated or flag-waving figure with its feet at
## `frame * at`, facing the frame's -z turned by `yaw`.
func person(frame: Transform3D, at: Vector3, yaw: float, pose: Pose, rng: RandomNumberGenerator,
		flag := Color(0, 0, 0, 0), dress := Color(0, 0, 0, 0)) -> void:
	_people += 1
	var size := rng.randf_range(0.9, 1.06)
	var body := Transform3D(frame.basis * Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), frame * at)
	var skin := SKIN[rng.randi() % SKIN.size()]
	var outfit := dress if dress.a > 0.0 else OUTFITS[rng.randi() % OUTFITS.size()]
	var trousers := TROUSERS[rng.randi() % TROUSERS.size()]
	var hair := HAIR[rng.randi() % HAIR.size()]
	if pose == Pose.SEATED:
		part(Kind.FINE_BOX, body, Vector3(0, 0.56, -0.16), Vector3(0.34, 0.16, 0.46), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.27, -0.38), Vector3(0.3, 0.48, 0.14), trousers)
		part(Kind.FINE_BOX, body, Vector3(0, 0.94, 0.04), Vector3(0.42, 0.6, 0.24), outfit)
		part(Kind.FINE_BALL, body, Vector3(0, 1.38, 0.04), Vector3(0.23, 0.26, 0.24), skin)
		part(Kind.FINE_BALL, body, Vector3(0, 1.46, 0.06), Vector3(0.25, 0.15, 0.26), hair)
		part(Kind.FINE_BOX, body, Vector3(-0.26, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.PAINT, 0.0,
			SEATED_ARM)
		part(Kind.FINE_BOX, body, Vector3(0.26, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.PAINT, 0.0,
			SEATED_ARM)
		return
	if pose == Pose.STRIDING:
		part(Kind.FINE_BOX, body, Vector3(-0.09, 0.41, 0), Vector3(0.14, 0.84, 0.18), trousers, Finish.PAINT, 0.0,
			STRIDE_LEFT)
		part(Kind.FINE_BOX, body, Vector3(0.09, 0.41, 0), Vector3(0.14, 0.84, 0.18), trousers, Finish.PAINT, 0.0,
			STRIDE_RIGHT)
	else:
		part(Kind.FINE_BOX, body, Vector3(0, 0.41, 0), Vector3(0.32, 0.82, 0.2), trousers)
	part(Kind.FINE_BOX, body, Vector3(0, 1.13, 0), Vector3(0.42, 0.62, 0.24), outfit)
	part(Kind.FINE_BALL, body, Vector3(0, 1.58, 0), Vector3(0.23, 0.26, 0.24), skin)
	part(Kind.FINE_BALL, body, Vector3(0, 1.66, 0.02), Vector3(0.25, 0.15, 0.26), hair)
	match pose:
		Pose.CHEERING:
			part(Kind.FINE_BOX, body, Vector3(-0.3, 1.62, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.PAINT, 0.0,
				CHEER_LEFT)
			part(Kind.FINE_BOX, body, Vector3(0.3, 1.62, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.PAINT, 0.0,
				CHEER_RIGHT)
		Pose.WAVING:
			part(Kind.FINE_BOX, body, Vector3(-0.26, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)
			part(Kind.FINE_BOX, body, Vector3(0.3, 1.6, 0), Vector3(0.1, 0.56, 0.11), outfit, Finish.PAINT, 0.0,
				WAVE_ARM)
			part(Kind.FINE_BOX, body, Vector3(0.42, 2.1, 0), Vector3(0.03, 1.1, 0.03), IRON, Finish.METAL)
			var field := flag if flag.a > 0.0 else OUTFITS[rng.randi() % OUTFITS.size()]
			part(Kind.FINE_BOX, body, Vector3(0.72, 2.42, 0), Vector3(0.58, 0.4, 0.02), field)
		_:
			part(Kind.FINE_BOX, body, Vector3(-0.26, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)
			part(Kind.FINE_BOX, body, Vector3(0.26, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)


## A four-part standing figure for crowds seen from the road: legs, a torso
## with the arms folded in, a head and hair. `dress` overrides the outfit.
func figure(frame: Transform3D, at: Vector3, rng: RandomNumberGenerator, dress := Color(0, 0, 0, 0)) -> void:
	_people += 1
	var body := Transform3D(frame.basis.scaled_local(Vector3.ONE * rng.randf_range(0.9, 1.06)), frame * at)
	var outfit := dress if dress.a > 0.0 else OUTFITS[rng.randi() % OUTFITS.size()]
	part(Kind.FINE_BOX, body, Vector3(0, 0.41, 0), Vector3(0.32, 0.82, 0.2), TROUSERS[rng.randi() % TROUSERS.size()])
	part(Kind.FINE_BOX, body, Vector3(0, 1.13, 0), Vector3(0.52, 0.62, 0.24), outfit)
	part(Kind.FINE_BALL, body, Vector3(0, 1.58, 0), Vector3(0.23, 0.26, 0.24), SKIN[rng.randi() % SKIN.size()])
	part(Kind.FINE_BALL, body, Vector3(0, 1.66, 0.02), Vector3(0.25, 0.15, 0.26), HAIR[rng.randi() % HAIR.size()])


## A broadleaf tree with its root at `at`.
func tree(at: Vector3, height: float, spread: float, lobes: int, tree_seed: int) -> void:
	_trees += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var green := LEAVES[rng.randi() % LEAVES.size()]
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


## A market stall facing the frame's -z: four poles, a peaked canvas roof with
## valances, a back wall, a counter with goods, a vendor and customers.
func stall(frame: Transform3D, canvas: Color, trim: Color, back: Color, rng: RandomNumberGenerator,
		customers := 2) -> void:
	_props += 1
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			part(Kind.FINE_BOX, frame, Vector3(x, 1.15, z), Vector3(0.07, 2.3, 0.07), IRON, Finish.METAL)
	part(Kind.ROOF, frame, Vector3(0, 2.3, 0), Vector3(3.45, 1.05, 3.45), canvas)
	for quarter in 4:
		var turn := Basis(Vector3.UP, quarter * PI * 0.5)
		part(Kind.BOX, frame, turn * Vector3(0, 2.15, -1.7), Vector3(3.45, 0.3, 0.04), trim, Finish.PAINT, 0.0, turn)
	part(Kind.BOX, frame, Vector3(0, 1.15, 1.66), Vector3(3.3, 2.3, 0.04), back)
	part(Kind.BOX, frame, Vector3(0, 0.45, -1.05), Vector3(2.6, 0.9, 0.5), trim)
	part(Kind.BOX, frame, Vector3(0, 0.93, -1.05), Vector3(2.7, 0.06, 0.6), WOOD)
	for n in 4:
		part(Kind.FINE_BOX, frame, Vector3(-0.95 + n * 0.63, 1.06, -1.05), Vector3(0.36, 0.2, 0.3),
			OUTFITS[rng.randi() % OUTFITS.size()])
	person(frame, Vector3(rng.randf_range(-0.6, 0.6), 0, -0.35), 0.0, Pose.STANDING, rng)
	for n in customers:
		figure(frame, Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-2.6, -2.0)), rng)


## A banner pole: a stone foot, a mast `height` tall, an arm and a hanging
## banner on the frame's -z side.
func banner_pole(frame: Transform3D, offset: Vector3, height: float, field: Color, trim: Color, phase: float) -> void:
	_props += 1
	part(Kind.BOX, frame, offset + Vector3(0, 0.15, 0), Vector3(0.4, 0.3, 0.4), STONE, Finish.STONE)
	part(Kind.BOX, frame, offset + Vector3(0, height * 0.5 + 0.3, 0), Vector3(0.09, height, 0.09), IRON, Finish.METAL)
	part(Kind.BALL, frame, offset + Vector3(0, height + 0.36, 0), Vector3(0.16, 0.16, 0.16), BRASS, Finish.METAL)
	part(Kind.FINE_BOX, frame, offset + Vector3(0, height - 0.25, -0.6), Vector3(0.04, 0.04, 1.2), IRON, Finish.METAL)
	banner(frame, offset + Vector3(0, height - 1.4, -0.6), Vector2(1.0, 2.3), field, trim, phase, 1.0, QUARTER)


## A fluttering cloth `size` metres facing the frame's +z (turned by `turn`).
## `flutter` scales the wave, so banners can hang flat against a wall.
func banner(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, phase: float,
		flutter := 1.0, turn := Basis.IDENTITY) -> void:
	var linear := trim.srgb_to_linear()
	field.a = flutter
	_emit(Kind.CLOTH, Transform3D((frame.basis * turn).scaled_local(Vector3(size.x, size.y, 1.0)), frame * offset),
		field, Color(linear.r, linear.g, linear.b, phase))


## A string of small pennants hanging from `a` to `b` with `sag` metres of droop.
func pennants(a: Vector3, b: Vector3, sag: float, colors: PackedColorArray, count: int) -> void:
	_props += 1
	var previous := a
	for n in range(1, count + 1):
		var t := float(n) / count
		var point := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_line(previous, point, 0.025, IRON)
		var middle := previous.lerp(point, 0.5)
		var along := Vector3(point.x - previous.x, 0.0, point.z - previous.z)
		var frame := Transform3D(Basis(Vector3.UP, atan2(along.x, along.z) + PI * 0.5), middle)
		# A downward triangle: a thin box tipped into a diamond reads as a pennant.
		part(Kind.FINE_BOX, frame, Vector3(0, -0.2, 0), Vector3(0.3, 0.3, 0.02), colors[n % colors.size()],
			Finish.PAINT, 0.0, PENNANT)
		previous = point


## A thin bar between two points.
func _line(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.01:
		return
	var y := span / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	_emit(Kind.FINE_BOX, Transform3D(Basis(x * thickness, y * length, z * thickness), (a + b) * 0.5), color,
		Color(1, 0, 0, 0))


# --- Batching ----------------------------------------------------------------

func _prepare(share: Node3D = null) -> void:
	if share != null:
		_meshes = share._meshes
		_materials = share._materials
		_reset()
		return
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
	_reset()


func _reset() -> void:
	_data.clear()
	_low.clear()
	_high.clear()
	_fill.resize(Kind.size())
	_fill.fill(0)
	for kind in Kind.size():
		_data.append(PackedFloat32Array())
		_low.append(Vector3.INF)
		_high.append(-Vector3.INF)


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


## Adds a `size` part of `kind` at `frame * offset`, turned by `turn` in the
## frame. This is the hot path of a festival build, so it writes the
## instance straight into the kind's buffer.
func part(kind: Kind, frame: Transform3D, offset: Vector3, size: Vector3, color: Color,
		finish := Finish.PAINT, glow := 0.0, turn := Basis.IDENTITY) -> void:
	var b := (frame.basis * turn).scaled_local(size)
	var o := frame * offset - _origin
	var c := color.srgb_to_linear()
	# Take the buffer out of the list while it is written, so writing does not
	# copy a shared array.
	var data := _data[kind]
	_data[kind] = PackedFloat32Array()
	var n := _fill[kind]
	if n + 20 > data.size():
		data.resize(maxi(4096, data.size() * 2))
	data[n] = b.x.x
	data[n + 1] = b.y.x
	data[n + 2] = b.z.x
	data[n + 3] = o.x
	data[n + 4] = b.x.y
	data[n + 5] = b.y.y
	data[n + 6] = b.z.y
	data[n + 7] = o.y
	data[n + 8] = b.x.z
	data[n + 9] = b.y.z
	data[n + 10] = b.z.z
	data[n + 11] = o.z
	data[n + 12] = c.r
	data[n + 13] = c.g
	data[n + 14] = c.b
	data[n + 15] = c.a
	data[n + 16] = float(finish)
	data[n + 17] = glow
	data[n + 18] = 0.0
	data[n + 19] = 0.0
	_data[kind] = data
	_fill[kind] = n + 20
	_low[kind] = _low[kind].min(o)
	_high[kind] = _high[kind].max(o)


## Adds one instance of any kind with a ready transform; kinds without colour
## or custom data drop them.
func _emit(kind: Kind, xform: Transform3D, color: Color, custom: Color) -> void:
	var b := xform.basis
	var o := xform.origin - _origin
	var stride: int = KIND_STRIDE[kind]
	var data := _data[kind]
	_data[kind] = PackedFloat32Array()
	var n := _fill[kind]
	if n + stride > data.size():
		data.resize(maxi(4096, data.size() * 2))
	data[n] = b.x.x
	data[n + 1] = b.y.x
	data[n + 2] = b.z.x
	data[n + 3] = o.x
	data[n + 4] = b.x.y
	data[n + 5] = b.y.y
	data[n + 6] = b.z.y
	data[n + 7] = o.y
	data[n + 8] = b.x.z
	data[n + 9] = b.y.z
	data[n + 10] = b.z.z
	data[n + 11] = o.z
	if stride > 12:
		var c := color.srgb_to_linear()
		data[n + 12] = c.r
		data[n + 13] = c.g
		data[n + 14] = c.b
		data[n + 15] = c.a
	if stride > 16:
		data[n + 16] = custom.r
		data[n + 17] = custom.g
		data[n + 18] = custom.b
		data[n + 19] = custom.a
	_data[kind] = data
	_fill[kind] = n + stride
	_low[kind] = _low[kind].min(o)
	_high[kind] = _high[kind].max(o)


## Packs every kind into one MultiMesh child and frees the staging buffers.
func flush() -> void:
	var parts := {}
	var batches := 0
	for kind in Kind.size():
		var count := roundi(float(_fill[kind]) / float(KIND_STRIDE[kind]))
		if count == 0:
			continue
		var data := _data[kind]
		data.resize(_fill[kind])
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = KIND_COLORS[kind]
		multimesh.use_custom_data = KIND_CUSTOM[kind]
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = count
		multimesh.buffer = data
		multimesh.custom_aabb = AABB(_low[kind], _high[kind] - _low[kind]).grow(REACH)
		var node := MultiMeshInstance3D.new()
		node.name = KIND_NAMES[kind]
		node.multimesh = multimesh
		node.material_override = _materials[kind]
		if not KIND_SHADOW[kind]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = KIND_RANGE[kind]
		add_child(node)
		parts[KIND_NAMES[kind]] = count
		batches += 1
	census.parts = parts
	census.batches = batches
	census.people = _people
	census.trees = _trees
	census.props = _props
	_data.clear()
