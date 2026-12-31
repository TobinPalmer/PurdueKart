extends Node3D
## Trackside supporter stands along every race course. Each stand bakes its
## terraces into one mesh, its crowd into two MultiMeshes and its pennants into
## one more, so a course lined with stands costs a handful of draws. The local
## racing position drives cheering.

const CourseRoute := preload("res://map/course_route.gd")
const MeshLods := preload("res://map/mesh_lods.gd")
const PENNANT := preload("res://race_day/stand_pennant.gdshader")
const CHEER_PATH := "res://race_day/grandstand.wav"
## Stand sites per course: Vector3(race metres from the start line, side with +1
## on the driver's left, metres from the route centre line). Every site keeps
## clear of the lane, the chase camera path, buildings, rooms, race-day event
## stands and set pieces: the start straight first, then the longest open
## straights or the open lawns the course views flag.
const COURSE_SITES := {
	8: [Vector3(39, -1, 9.5), Vector3(82, 1, 9.5), Vector3(253, -1, 9.5), Vector3(394, 1, 9.5), Vector3(-6.0, 1, 9.5), Vector3(4.0, -1, 9.5), Vector3(785.0, -1, 10.5), Vector3(1018.0, 1, 9.5)],
	9: [Vector3(114, 1, 9.5), Vector3(174, 1, 9.5), Vector3(262, -1, 9.5)],
	10: [Vector3(43, -1, 9.5), Vector3(82, 1, 9.5), Vector3(244, 1, 9.5)],
	11: [Vector3(45, -1, 9.5), Vector3(112, 1, 9.5), Vector3(549, -1, 9.5)],
	12: [Vector3(48, 1, 9.5), Vector3(232, 1, 9.5), Vector3(367, 1, 9.5)],
	13: [Vector3(41, -1, 9.5), Vector3(89, -1, 9.5), Vector3(173, -1, 9.5)],
	0: [Vector3(-9.0, -1, 9.5), Vector3(186.0, -1, 9.5), Vector3(474.0, -1, 9.5), Vector3(857.0, -1, 11.5)],
	1: [Vector3(0.5, -1, 9.5), Vector3(268.0, -1, 9.5), Vector3(372.0, -1, 9.5), Vector3(532.0, -1, 9.5)],
	5: [Vector3(-6.0, -1, 9.5), Vector3(4.0, 1, 9.5), Vector3(212.0, 1, 9.5), Vector3(255.0, 1, 9.5)],
	6: [Vector3(-8.0, -1, 9.5), Vector3(64.0, 1, 9.5), Vector3(200.0, -1, 9.5), Vector3(266.0, 1, 9.5)],
	7: [Vector3(-4.0, -1, 9.5), Vector3(4.0, 1, 9.5), Vector3(184.0, -1, 9.5), Vector3(232.0, 1, 9.5)],
}
## Stands this close to the start line carry the canopy.
const CANOPY_REACH := 30.0
const STAND_LENGTH := 10.9
## Plan footprint in stand metres (+z faces the road), roof, rails and pennants included.
const FOOTPRINT := Rect2(-5.55, -2.65, 11.1, 4.92)
const STRUCTURE_RANGE := 600.0
## Stand origin height: the base plate sinks just below the campus lawn.
const GROUND_SEAT := -0.04
const CROWD_RANGE := 220.0
const DETAIL_RANGE := 160.0
const GOLD := Color("#d9ad52")
const CREAM := Color("#f3ddad")
const STEEL := Color("#353330")
const PLANK := Color("#a27b4d")
const INK := Color("#252323")
const JERSEYS := [Color("#e5b548"), Color("#2a2728"), Color("#f3dfb7"), Color("#977747"),
	Color("#db9833"), Color("#3d3833"), Color("#e8cca5"), Color("#6a4a4d")]
const SKIN := [Color("#ecc298"), Color("#b67852"), Color("#82513b"), Color("#f2cfb0"),
	Color("#c88e64"), Color("#8f583e")]
const HAIR := [Color("#322620"), Color("#493327"), Color("#301f1a"), Color("#bd8e56")]
## Crowd parts: the first PARTS live in the sphere batch, the signs in the box batch.
enum Part { SHIRT, HEAD, HAIR, BRIM, LEFT_LEG, RIGHT_LEG, LEFT_SHOE, RIGHT_SHOE,
	LEFT_SLEEVE, RIGHT_SLEEVE, LEFT_HAND, RIGHT_HAND, SIGN, SIGN_INK }
const PARTS := 12

class Fan:
	var feet: Vector3
	var size: float
	var phase: float
	var seated: bool
	var color: Color
	var skin: Color
	var hat_color: Color
	var cap: bool
	var sign_color: Color

class Stand:
	var root: Node3D
	var figures: Array[Fan] = []
	var bodies: MultiMesh
	var signs: MultiMesh
	var sound: AudioStreamPlayer2D
	var lively := true
	var armed := true
	var energy := 0.0

var _stands: Array[Stand] = []
var _structures := {}
var _surface: StandardMaterial3D
var _cloth: ShaderMaterial
var _sphere: ArrayMesh
var _card: BoxMesh
var _flag: ArrayMesh
var _cheer: AudioStreamWAV
var _clock := 0.0
var _next_animation := 0.0
var _listener := Vector3.ZERO
var _travel := Vector3.ZERO
var _active := false


## Stand sites for a course, in the COURSE_SITES layout. Campus dressing and the
## set pieces read the same list to keep their props off the stands.
static func sites_for(course: int) -> Array:
	return COURSE_SITES.get(course, [])


## Unit-scale stand frame `offset` metres to one side of the route at `arc`
## (+1 = driver's left), facing the road with +z.
static func site_frame(route: PackedVector3Array, distances: PackedFloat32Array, arc: float,
		side: float, offset: float) -> Transform3D:
	var origin := _route_point(route, distances, arc)
	var tangent := _route_point(route, distances, arc + 2.5) - _route_point(route, distances, arc - 2.5)
	tangent.y = 0.0
	tangent = tangent.normalized()
	var outward := Vector3(tangent.z, 0.0, -tangent.x) * side
	return Transform3D(Basis.looking_at(-outward, Vector3.UP, true), origin + outward * offset)


static func _route_point(route: PackedVector3Array, distances: PackedFloat32Array, arc: float) -> Vector3:
	var d := fposmod(arc, distances[-1])
	for i in route.size():
		if distances[i + 1] >= d:
			var span: float = distances[i + 1] - distances[i]
			var t := (d - distances[i]) / span if span > 0.0 else 0.0
			return route[i].lerp(route[(i + 1) % route.size()], t)
	return route[0]


func build(route: PackedVector3Array, course: int) -> void:
	clear()
	if route.size() < 3:
		return
	var random := RandomNumberGenerator.new()
	random.seed = 1869 + course
	var distances := CourseRoute.distances(route)
	var sites := sites_for(course)
	for i in sites.size():
		var site: Vector3 = sites[i]
		var frame := site_frame(route, distances, site.x * CourseRoute.WORLD_SCALE, site.y,
			site.z * CourseRoute.WORLD_SCALE)
		frame.basis = frame.basis.scaled(Vector3.ONE * CourseRoute.WORLD_SCALE)
		# Stands sit on the lawn, not on the road surface, so raised floors leave no gap.
		frame.origin.y = GROUND_SEAT
		var canopy := absf(site.x) < CANOPY_REACH
		var stand := add_stand(frame, STAND_LENGTH, canopy, "BOILER UP" if canopy else "CAMPUS CIRCUIT", random)
		stand.root.name = "%s %d" % ["Start Straight Grandstand" if canopy else "Campus Supporters Stand", i + 1]


func clear() -> void:
	for stand in _stands:
		remove_child(stand.root)
		stand.root.queue_free()
	_stands.clear()
	_travel = Vector3.ZERO
	_active = false


## Adds one stand at `frame` (+z toward the road, scale included). `length` runs
## along the road; quiet stands pose their crowd once and never animate or cheer.
func add_stand(frame: Transform3D, length := STAND_LENGTH, canopy := false, title := "CAMPUS CIRCUIT",
		random: RandomNumberGenerator = null, lively := true) -> Stand:
	_prepare()
	if random == null:
		random = RandomNumberGenerator.new()
		random.seed = 1869 + _stands.size()
	var stand := Stand.new()
	stand.lively = lively
	stand.root = Node3D.new()
	add_child(stand.root)
	stand.root.transform = frame
	var structure := MeshInstance3D.new()
	structure.name = "Structure"
	structure.mesh = _structure(length, canopy)
	structure.material_override = _surface
	structure.visibility_range_end = STRUCTURE_RANGE
	structure.visibility_range_end_margin = 20.0
	stand.root.add_child(structure)
	_build_banner(stand.root, title, canopy)
	_build_pennants(stand.root, length, canopy)
	_build_fans(stand, random, length, canopy)
	if lively:
		stand.sound = AudioStreamPlayer2D.new()
		stand.sound.attenuation = 0.0
		stand.sound.max_distance = 5000.0
		stand.sound.panning_strength = 1.3
		stand.sound.volume_db = -42.0
		stand.sound.stream = _cheer
		stand.root.add_child(stand.sound)
	_stands.append(stand)
	_animate_fans(stand, 0.0)
	return stand


func update_listener(position: Vector3, active: bool) -> void:
	var movement := position - _listener
	movement.y = 0.0
	if active and _active and movement.length_squared() > 0.0004 and movement.length_squared() < 25.0:
		_travel = _travel.lerp(movement.normalized(), 0.4).normalized()
	_listener = position
	_active = active
	if not active:
		_travel = Vector3.ZERO


func _prepare() -> void:
	if _surface:
		return
	_surface = StandardMaterial3D.new()
	_surface.vertex_color_use_as_albedo = true
	_surface.roughness = 0.88
	_cloth = ShaderMaterial.new()
	_cloth.shader = PENNANT
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	_sphere = MeshLods.build(ball)
	_card = BoxMesh.new()
	_card.size = Vector3.ONE
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in 7:
		var u := step / 7.0
		var v := (step + 1) / 7.0
		for uv: Vector2 in [Vector2(u, 0), Vector2(v, 0), Vector2(v, 1), Vector2(u, 0), Vector2(v, 1), Vector2(u, 1)]:
			cloth.set_uv(uv)
			cloth.set_normal(Vector3.BACK)
			cloth.add_vertex(Vector3(uv.x * 0.71, (uv.y - 0.5) * 0.38 * (1.0 - uv.x * 0.81), 0.0))
	_flag = cloth.commit()
	_cheer = load(CHEER_PATH) as AudioStreamWAV


## Raised timber terraces with independent side steps and an open front, baked
## into one vertex-coloured mesh per length and roof.
func _structure(length: float, canopy: bool) -> ArrayMesh:
	var key := "%.2f/%s" % [length, canopy]
	if _structures.has(key):
		return _structures[key]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := length * 0.5
	_box(mesh, Vector3(0, 0.02, -0.10), Vector3(length, 0.16, 4.73), Color("#645a4b"))
	for row in 3:
		var top := 0.27 + row * 0.52
		var z := 1.35 - row * 1.20
		_box(mesh, Vector3(0, top * 0.5, z), Vector3(length - 1.66, top, 1.24), STEEL.lerp(PLANK, 0.33))
		_box(mesh, Vector3(0, top, z), Vector3(length - 1.49, 0.10, 1.25), PLANK)
		_box(mesh, Vector3(0, top + 0.41, z - 0.40), Vector3(length - 1.47, 0.12, 0.33), PLANK.lightened(0.15))
		_box(mesh, Vector3(0, top - 0.035, z + 0.63), Vector3(length - 1.50, 0.055, 0.045), GOLD.darkened(0.11))
		for side: float in [-1.0, 1.0]:
			_box(mesh, Vector3(side * (half - 0.45), top * 0.5, z + 0.30), Vector3(0.79, top, 0.59), STEEL)
			_box(mesh, Vector3(side * (half - 0.45), maxf(0.03, top * 0.5 - 0.13), z - 0.30),
				Vector3(0.79, maxf(0.06, top - 0.26), 0.59), STEEL)
	_box(mesh, Vector3(0, 0.16, 2.04), Vector3(length - 1.5, 0.25, 0.11), INK)
	var dashes := roundi((length - 1.5) / 1.06)
	for i in dashes:
		_box(mesh, Vector3((i - (dashes - 1) * 0.5) * 1.06, 0.17, 2.107), Vector3(0.35, 0.085, 0.024), GOLD)
	for side: float in [-1.0, 1.0]:
		_box(mesh, Vector3(side * (half + 0.02), 0.57, 0.04), Vector3(0.09, 0.10, 4.32), GOLD, -0.29)
		for row in 3:
			_pole(mesh, side * (half + 0.02), 1.7 - 1.64 * row, 0.79 + row * 0.46)
	var height := 3.66 if canopy else 3.18
	var span := length - 1.56
	var bays := maxi(1, ceili(span / 9.5))
	for i in bays + 1:
		_pole(mesh, -span * 0.5 + span * i / bays, -2.34, height)
	_box(mesh, Vector3(0, height - 0.14, -2.34), Vector3(length - 1.35, 0.11, 0.12), STEEL)
	if canopy:
		_box(mesh, Vector3(0, 3.74, -1.49), Vector3(length - 1.24, 0.13, 2.28), GOLD, -0.07)
		_box(mesh, Vector3(0, 3.59, -0.36), Vector3(length - 1.24, 0.29, 0.14), STEEL)
		var stripes := roundi((length - 1.24) / 0.805)
		for i in stripes:
			_box(mesh, Vector3((i - (stripes - 1) * 0.5) * 0.80, 3.81, -1.49), Vector3(0.35, 0.025, 2.24), CREAM, -0.07)
	else:
		# The name board stands on two posts above the back rail, clear of the back row's heads.
		_box(mesh, Vector3(0, 3.62, -2.33), Vector3(4.66, 0.43, 0.11), INK)
		for side: float in [-1.0, 1.0]:
			_box(mesh, Vector3(side * 1.9, 3.3, -2.33), Vector3(0.08, 0.5, 0.08), STEEL)
	var flags := _pennant_count(length)
	for i in flags:
		var at := _pennant_point(i, flags, canopy)
		_pole(mesh, at.x, at.z - 0.01, at.y + 0.17)
	var baked := mesh.commit()
	_structures[key] = baked
	return baked


func _pennant_count(length: float) -> int:
	return maxi(2, roundi((length - 0.4) / 1.75))


## Where pennant `index` hangs from its pole top, in stand metres.
func _pennant_point(index: int, count: int, canopy: bool) -> Vector3:
	var x := (index - (count - 1) * 0.5) * 1.75
	var y := (4.35 if canopy else 3.32) - sin(index * PI / (count - 1)) * 0.24
	return Vector3(x - 0.38, y - 0.15, (-2.30 if canopy else -2.28) + 0.01)


func _pole(mesh: SurfaceTool, x: float, z: float, high: float) -> void:
	_box(mesh, Vector3(x, high * 0.5, z), Vector3(0.10, high, 0.10), STEEL)
	_box(mesh, Vector3(x, high, z), Vector3(0.16, 0.12, 0.16), GOLD)


## Appends a box, optionally tilted about its own x axis, with flat normals.
func _box(mesh: SurfaceTool, center: Vector3, size: Vector3, color: Color, tilt := 0.0) -> void:
	var basis := Basis(Vector3.RIGHT, tilt)
	var half := size * 0.5
	var linear := color.srgb_to_linear()
	for axis in 3:
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		u[(axis + 1) % 3] = half[(axis + 1) % 3]
		v[(axis + 2) % 3] = half[(axis + 2) % 3]
		for sign: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = sign
			var face := normal * half[axis]
			var corners := [face - u - v, face + u - v, face + u + v, face - u + v]
			# Clockwise from outside, matching Godot's front faces.
			var order := [0, 2, 1, 0, 3, 2] if sign > 0.0 else [0, 1, 2, 0, 2, 3]
			for k: int in order:
				mesh.set_color(linear)
				mesh.set_normal(basis * normal)
				mesh.add_vertex(center + basis * (corners[k] as Vector3))


func _build_banner(parent: Node3D, title: String, canopy: bool) -> void:
	var label := Label3D.new()
	label.text = title
	label.font_size = 30
	label.pixel_size = 0.009 if canopy else 0.011
	label.outline_size = 2
	label.modulate = CREAM
	label.outline_modulate = INK
	label.visibility_range_end = DETAIL_RANGE
	parent.add_child(label)
	label.position = Vector3(0, 3.59, -0.274) if canopy else Vector3(0, 3.63, -2.267)


## Gold and ink pennants above the back rail in one batch; the shader flutters them.
func _build_pennants(parent: Node3D, length: float, canopy: bool) -> void:
	var count := _pennant_count(length)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = _flag
	batch.instance_count = count
	batch.custom_aabb = AABB(Vector3(-length * 0.5 - 1.0, 2.6, -3.1), Vector3(length + 2.0, 2.4, 1.6))
	for i in count:
		var cloth := GOLD if i % 2 == 0 else INK
		var trim := INK if i % 2 == 0 else CREAM
		batch.set_instance_transform(i, Transform3D(Basis(Vector3.UP, (i % 3 - 1) * 0.31),
			_pennant_point(i, count, canopy)))
		batch.set_instance_color(i, cloth.srgb_to_linear())
		var edge := trim.srgb_to_linear()
		batch.set_instance_custom_data(i, Color(edge.r, edge.g, edge.b, i * 0.87))
	var flags := MultiMeshInstance3D.new()
	flags.name = "Pennants"
	flags.multimesh = batch
	flags.material_override = _cloth
	flags.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flags.visibility_range_end = DETAIL_RANGE
	parent.add_child(flags)


func _build_fans(stand: Stand, random: RandomNumberGenerator, length: float, roof: bool) -> void:
	var columns := maxi(4, roundi((length - 1.78) / 0.76))
	for row in 3:
		for column in columns:
			if (column + 3 * row) % 13 == 11 or (not roof and (column + row * 3) % 7 == 0):
				continue
			var fan := Fan.new()
			fan.feet = Vector3((column - (columns - 1) * 0.5) * 0.76 + random.randf_range(-0.11, 0.11) + row * 0.11,
				0.29 + row * 0.52, 1.37 - row * 1.20 + random.randf_range(-0.11, 0.14))
			fan.phase = random.randf() * TAU
			fan.size = random.randf_range(0.84, 1.13)
			fan.seated = row != 0 and random.randf() < 0.59
			fan.color = JERSEYS[(column + row * 3 + random.randi_range(0, 5)) % JERSEYS.size()]
			fan.skin = SKIN[random.randi_range(0, SKIN.size() - 1)]
			fan.cap = random.randf() < 0.61
			fan.hat_color = (GOLD if column % 3 == 1 else INK) if fan.cap else HAIR[random.randi_range(0, HAIR.size() - 1)]
			fan.sign_color = CREAM if column % 5 == 0 else Color.TRANSPARENT
			stand.figures.append(fan)
	var bounds := AABB(Vector3(-length * 0.5 + 0.45, 0.0, -2.05), Vector3(length - 0.9, 4.0, 4.6))
	stand.bodies = _crowd_batch(stand.root, "Crowd", _sphere, stand.figures.size() * PARTS, bounds)
	stand.signs = _crowd_batch(stand.root, "Crowd signs", _card, stand.figures.size() * 2, bounds)
	for i in stand.figures.size():
		var fan := stand.figures[i]
		var pants := Color("#393632").lightened(0.14 * (i % 3))
		for part: int in [Part.LEFT_LEG, Part.RIGHT_LEG]:
			_tint(stand, part, i, pants)
		for part: int in [Part.LEFT_SHOE, Part.RIGHT_SHOE, Part.SIGN_INK]:
			_tint(stand, part, i, INK)
		for part: int in [Part.HEAD, Part.LEFT_HAND, Part.RIGHT_HAND]:
			_tint(stand, part, i, fan.skin)
		for part: int in [Part.SHIRT, Part.LEFT_SLEEVE, Part.RIGHT_SLEEVE]:
			_tint(stand, part, i, fan.color)
		for part: int in [Part.HAIR, Part.BRIM]:
			_tint(stand, part, i, fan.hat_color)
		_tint(stand, Part.SIGN, i, fan.sign_color.lightened(0.06 * (i % 3)))


func _crowd_batch(parent: Node3D, title: String, mesh: Mesh, count: int, bounds: AABB) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = bounds
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = batch
	node.material_override = _surface
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = CROWD_RANGE
	node.visibility_range_end_margin = 10.0
	parent.add_child(node)
	return batch


func _tint(stand: Stand, part: int, index: int, color: Color) -> void:
	if part < PARTS:
		stand.bodies.set_instance_color(index * PARTS + part, color.srgb_to_linear())
	else:
		stand.signs.set_instance_color(index * 2 + part - PARTS, color.srgb_to_linear())


func _shape(stand: Stand, part: int, index: int, at: Vector3, size: Vector3,
		basis: Basis = Basis.IDENTITY) -> void:
	var placed := Transform3D(basis * Basis.from_scale(size), at)
	if part < PARTS:
		stand.bodies.set_instance_transform(index * PARTS + part, placed)
	else:
		stand.signs.set_instance_transform(index * 2 + part - PARTS, placed)


func _limb(stand: Stand, part: int, index: int, a: Vector3, b: Vector3, width: float) -> void:
	var axis := a.direction_to(b)
	var right := axis.cross(Vector3.BACK).normalized()
	var normal := right.cross(axis)
	_shape(stand, part, index, (a + b) * 0.5,
		Vector3(width, a.distance_to(b) + width * 0.24, width), Basis(right, axis, normal))


func _animate_fans(stand: Stand, energy: float) -> void:
	for i in stand.figures.size():
		var fan := stand.figures[i]
		var s := fan.size
		var sway := _clock * (1.9 + (i % 5) * 0.16) + fan.phase
		var beat := sin(sway * 2.4)
		var feet := fan.feet
		var waist := feet + Vector3(0.055 * sin(sway), 0.45 if fan.seated else 0.63 + energy * 0.05 * absf(beat), 0.0) * s
		var chest := waist + Vector3(0.037 * sin(sway), 0.28, 0.027 * cos(sway)) * s
		var head := chest + Vector3(0.024 * sin(sway), 0.31, 0.046) * s
		_shape(stand, Part.SHIRT, i, chest, Vector3(0.49, 0.60, 0.36) * s)
		_shape(stand, Part.HEAD, i, head, Vector3(0.34, 0.39, 0.33) * s)
		_shape(stand, Part.HAIR, i, head + Vector3(0, 0.105, -0.032) * s,
			Vector3(0.36, 0.25 if fan.cap else 0.29, 0.36) * s)
		_shape(stand, Part.BRIM, i, head + Vector3(0, 0.083, 0.12) * s,
			Vector3(0.30, 0.057, 0.27) * s if fan.cap else Vector3.ZERO)
		for side: int in [-1, 1]:
			var left := side < 0
			var leg := feet + Vector3(side * 0.104, 0.092, 0.31 if fan.seated else 0.07) * s
			var hip := waist + Vector3(side * 0.13, -0.035, 0) * s
			_limb(stand, Part.LEFT_LEG if left else Part.RIGHT_LEG, i, leg, hip, 0.166 * s)
			_shape(stand, Part.LEFT_SHOE if left else Part.RIGHT_SHOE, i, leg + Vector3(0, -0.038, 0.052) * s,
				Vector3(0.18, 0.13, 0.32) * s)
			var reach := clampf(energy * (0.75 + 0.25 * beat) + 0.12 * sin(sway + side), 0.0, 1.0)
			var shoulder := chest + Vector3(side * 0.185, 0.10, 0) * s
			var hand := chest + Vector3(side * (0.27 + reach * 0.26), -0.20 + reach * 0.87, 0.17 + reach * 0.14) * s
			if i % 3 == 0:
				hand.x = chest.x + side * (0.16 + reach * 0.45) * s
				hand.y = chest.y + (-0.11 + reach * 0.52) * s
			_limb(stand, Part.LEFT_SLEEVE if left else Part.RIGHT_SLEEVE, i, shoulder, hand, 0.127 * s)
			_shape(stand, Part.LEFT_HAND if left else Part.RIGHT_HAND, i, hand, Vector3(0.135, 0.16, 0.15) * s)
		var sign_at := chest + Vector3(0.03 * beat, 0.04 + 0.74 * energy, 0.31) * s
		var held := 1.0 if fan.sign_color.a > 0.0 else 0.0
		var tilt := Basis(Vector3.BACK, 0.13 * sin(sway))
		_shape(stand, Part.SIGN, i, sign_at, Vector3(0.39, 0.23, 0.047) * s * held, tilt)
		_shape(stand, Part.SIGN_INK, i, sign_at + Vector3(0, 0, 0.025 * s),
			Vector3(0.27, 0.045, 0.009) * s * held, tilt.rotated(Vector3.BACK, 0.10))


func _process(delta: float) -> void:
	_clock += delta
	var animate := _clock >= _next_animation
	if animate:
		_next_animation = _clock + 0.065
	for stand in _stands:
		if not stand.lively:
			continue
		var offset := stand.root.global_position - _listener
		offset.y = 0.0
		var distance := offset.length()
		var goal := 0.0
		if _active:
			if distance > 31.0:
				stand.armed = true
			if distance < 21.0 and stand.armed and _travel.length_squared() > 0.1 and offset.dot(_travel) > -2.0:
				stand.armed = false
				stand.sound.pitch_scale = 0.96 if stand == _stands[0] else 1.032
				if stand.sound.stream:
					stand.sound.volume_db = -25.0 - maxf(distance - 6.5, 0.0) * 0.92
					stand.sound.play()
			goal = 0.90 * (1.0 - smoothstep(9.0, 27.0, distance))
		stand.energy = lerpf(stand.energy, goal, 1.0 - exp(-4.0 * delta))
		if animate and (distance < 49.0 or stand.energy > 0.04):
			_animate_fans(stand, stand.energy)
		if stand.sound.playing:
			var target := -19.0 - maxf(distance - 6.5, 0.0) * 0.92 if _active else -70.0
			stand.sound.volume_db = lerpf(stand.sound.volume_db, target, 1.0 - exp(-18.0 * delta))
			var rect := get_viewport().get_visible_rect()
			var right := Vector3(-_travel.z, 0.0, _travel.x)
			var pan := clampf(right.dot(offset) / maxf(distance, 4.0), -0.85, 0.85)
			stand.sound.position = rect.get_center() + Vector2(pan * rect.size.x * 0.40, 0.0)
			if stand.sound.volume_db < -60.0:
				stand.sound.stop()
