extends Node3D
## Two trackside supporter stands. The local racing position drives cheering.

const CourseRoute := preload("res://map/course_route.gd")
const PENNANT := preload("res://race_day/pennant.gdshader")
const CHEER_PATH := "res://race_day/grandstand.wav"
const SITES := [[Vector2(14.5, -1), Vector2(210, 1)], [Vector2(18.5, 1), Vector2(440, 1)]]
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
	var pieces: Dictionary
	var sound: AudioStreamPlayer2D
	var armed := true
	var energy := 0.0

var _stands: Array[Stand] = []
var _materials := {}
var _sphere: SphereMesh
var _cheer: AudioStreamWAV
var _clock := 0.0
var _next_animation := 0.0
var _listener := Vector3.ZERO
var _travel := Vector3.ZERO
var _active := false


func build(route: PackedVector3Array, index: int, use_stands := true) -> void:
	for stand in _stands:
		remove_child(stand.root)
		stand.root.queue_free()
	_stands.clear()
	_travel = Vector3.ZERO
	_active = false
	if not use_stands or route.size() < 3:
		return
	_prepare_mesh()
	_cheer = load(CHEER_PATH) as AudioStreamWAV
	var random := RandomNumberGenerator.new()
	random.seed = 1869 + index
	var choices: Array = SITES[posmod(index, SITES.size())]
	for i in choices.size():
		var site: Vector2 = choices[i]
		var distance := site.x * CourseRoute.WORLD_SCALE
		var origin := _sample(route, distance)
		var tangent := (_sample(route, distance + 2.5) - _sample(route, distance - 2.5)).normalized()
		var side := Vector3(tangent.z, 0.0, -tangent.x) * site.y
		var stand := Stand.new()
		stand.root = Node3D.new()
		stand.root.name = "Start Straight Grandstand" if i == 0 else "Campus Supporters Stand"
		add_child(stand.root)
		stand.root.position = origin + side * (9.50 * CourseRoute.WORLD_SCALE)
		stand.root.look_at(global_transform * origin, Vector3.UP, true)
		stand.root.scale = Vector3.ONE * CourseRoute.WORLD_SCALE
		_build_structure(stand.root, i == 0)
		_build_fans(stand, random, i == 0)
		stand.sound = AudioStreamPlayer2D.new()
		stand.sound.attenuation = 0.0
		stand.sound.max_distance = 5000.0
		stand.sound.panning_strength = 1.3
		stand.sound.volume_db = -42.0
		stand.sound.stream = _cheer
		stand.root.add_child(stand.sound)
		_stands.append(stand)
		_animate_fans(stand, 0.0)


func update_listener(position: Vector3, active: bool) -> void:
	var movement := position - _listener
	movement.y = 0.0
	if active and _active and movement.length_squared() > 0.0004 and movement.length_squared() < 25.0:
		_travel = _travel.lerp(movement.normalized(), 0.4).normalized()
	_listener = position
	_active = active
	if not active:
		_travel = Vector3.ZERO


func _sample(route: PackedVector3Array, arc: float) -> Vector3:
	var length := 0.0
	for i in route.size():
		length += route[i].distance_to(route[(i + 1) % route.size()])
	var distance := fposmod(arc, length)
	for i in route.size():
		var begin := route[i]
		var finish := route[(i + 1) % route.size()]
		var segment := begin.distance_to(finish)
		if distance <= segment:
			return begin.move_toward(finish, distance)
		distance -= segment
	return route[0]


func _prepare_mesh() -> void:
	if _sphere:
		return
	_sphere = SphereMesh.new()
	_sphere.radial_segments = 10
	_sphere.rings = 5
	_sphere.radius = 0.5
	_sphere.height = 1.0


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.88
		_materials[color] = material
	return _materials[color]


func _box(parent: Node3D, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var node := MeshInstance3D.new()
	node.mesh = box
	node.material_override = _material(color)
	parent.add_child(node)
	node.position = center
	return node


func _pole(parent: Node3D, x: float, z: float, high: float) -> void:
	_box(parent, Vector3(x, high * 0.5, z), Vector3(0.10, high, 0.10), STEEL)
	_box(parent, Vector3(x, high, z), Vector3(0.16, 0.12, 0.16), GOLD)


func _build_structure(parent: Node3D, canopy: bool) -> void:
	# Raised timber terraces with independent side steps and an open front.
	_box(parent, Vector3(0, 0.02, -0.10), Vector3(10.90, 0.16, 4.73), Color("#645a4b"))
	for row in 3:
		var top := 0.27 + row * 0.52
		var z := 1.35 - row * 1.20
		_box(parent, Vector3(0, top * 0.5, z), Vector3(9.24, top, 1.24), STEEL.lerp(PLANK, 0.33))
		_box(parent, Vector3(0, top, z), Vector3(9.41, 0.10, 1.25), PLANK)
		_box(parent, Vector3(0, top + 0.41, z - 0.40), Vector3(9.43, 0.12, 0.33), PLANK.lightened(0.15))
		_box(parent, Vector3(0, top - 0.035, z + 0.63), Vector3(9.40, 0.055, 0.045), GOLD.darkened(0.11))
		for side: float in [-1.0, 1.0]:
			_box(parent, Vector3(side * 5.0, top * 0.5, z + 0.30), Vector3(0.79, top, 0.59), STEEL)
			_box(parent, Vector3(side * 5.0, maxf(0.03, top * 0.5 - 0.13), z - 0.30),
				Vector3(0.79, maxf(0.06, top - 0.26), 0.59), STEEL)
	_box(parent, Vector3(0, 0.16, 2.04), Vector3(9.4, 0.25, 0.11), INK)
	for i in 9:
		_box(parent, Vector3((i - 4) * 1.06, 0.17, 2.107), Vector3(0.35, 0.085, 0.024), GOLD)
	for side: float in [-1.0, 1.0]:
		_box(parent, Vector3(side * 5.47, 0.57, 0.04), Vector3(0.09, 0.10, 4.32), GOLD).rotation.x = -0.29
		for row in 3:
			_pole(parent, side * 5.47, 1.7 - 1.64 * row, 0.79 + row * 0.46)
	var height := 3.66 if canopy else 3.18
	for x: float in [-4.67, 4.67]:
		_pole(parent, x, -2.34, height)
	_box(parent, Vector3(0, height - 0.14, -2.34), Vector3(9.55, 0.11, 0.12), STEEL)
	if canopy:
		_box(parent, Vector3(0, 3.74, -1.49), Vector3(9.66, 0.13, 2.28), GOLD).rotation.x = -0.07
		_box(parent, Vector3(0, 3.59, -0.36), Vector3(9.66, 0.29, 0.14), STEEL)
		for i in 12:
			_box(parent, Vector3((i - 5.5) * 0.80, 3.81, -1.49), Vector3(0.35, 0.025, 2.24), CREAM).rotation.x = -0.07
		_sign(parent, "BOILER UP", Vector3(0, 3.59, -0.274), 0.009)
	else:
		_box(parent, Vector3(0, 3.03, -2.33), Vector3(4.66, 0.43, 0.11), INK)
		_sign(parent, "CAMPUS CIRCUIT", Vector3(0, 3.04, -2.267), 0.011)
	for i in 6:
		var x := (i - 2.5) * 1.75
		var y := (4.35 if canopy else 3.32) - sin(i * PI / 5) * 0.24
		var z := -2.30 if canopy else -2.28
		_pole(parent, x - 0.38, z, y + 0.02)
		_pennant(parent, Vector3(x - 0.38, y - 0.15, z + 0.01), i)


func _sign(parent: Node3D, title: String, point: Vector3, pixels: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.font_size = 30
	label.pixel_size = pixels
	label.outline_size = 2
	label.modulate = CREAM
	label.outline_modulate = INK
	parent.add_child(label)
	label.position = point


func _pennant(parent: Node3D, position: Vector3, index: int) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in 7:
		var u := step / 7.0
		var v := (step + 1) / 7.0
		var points := [Vector2(u, 0), Vector2(v, 0), Vector2(v, 1), Vector2(u, 0), Vector2(v, 1), Vector2(u, 1)]
		for uv: Vector2 in points:
			cloth.set_uv(uv)
			cloth.set_normal(Vector3.BACK)
			cloth.add_vertex(Vector3(uv.x * 0.71, (uv.y - 0.5) * 0.38 * (1.0 - uv.x * 0.81), 0.0))
	var material := ShaderMaterial.new()
	material.shader = PENNANT
	material.set_shader_parameter("cloth", GOLD if index % 2 == 0 else INK)
	material.set_shader_parameter("trim", INK if index % 2 == 0 else CREAM)
	material.set_shader_parameter("phase", index * 0.87)
	var flag := MeshInstance3D.new()
	flag.mesh = cloth.commit()
	flag.material_override = material
	parent.add_child(flag)
	flag.position = position
	flag.rotation.y = (index % 3 - 1) * 0.31


func _build_fans(stand: Stand, random: RandomNumberGenerator, roof: bool) -> void:
	for row in 3:
		for column in 12:
			if (column + 3 * row) % 13 == 11 or (not roof and (column + row * 3) % 7 == 0):
				continue
			var fan := Fan.new()
			fan.feet = Vector3((column - 5.5) * 0.76 + random.randf_range(-0.11, 0.11) + row * 0.11,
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
	stand.pieces = {}
	var sign_mesh := BoxMesh.new()
	sign_mesh.size = Vector3.ONE
	for label: StringName in [&"shirt", &"head", &"hair", &"brim", &"left_leg", &"right_leg",
			&"left_shoe", &"right_shoe", &"left_sleeve", &"right_sleeve", &"left_hand", &"right_hand", &"sign", &"sign_ink"]:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = sign_mesh if label in [&"sign", &"sign_ink"] else _sphere
		batch.instance_count = stand.figures.size()
		batch.custom_aabb = AABB(Vector3(-5.0, 0.0, -2.05), Vector3(10.0, 4.0, 4.6))
		var mesh := MultiMeshInstance3D.new()
		mesh.name = String(label).capitalize()
		mesh.multimesh = batch
		mesh.material_override = _material(Color.WHITE)
		mesh.material_override.vertex_color_use_as_albedo = true
		stand.root.add_child(mesh)
		stand.pieces[label] = batch
	for i in stand.figures.size():
		var fan := stand.figures[i]
		var pants := Color("#393632").lightened(0.14 * (i % 3))
		for label in [&"left_leg", &"right_leg"]:
			_tint(stand, label, i, pants)
		for label in [&"left_shoe", &"right_shoe", &"sign_ink"]:
			_tint(stand, label, i, INK)
		for label in [&"head", &"left_hand", &"right_hand"]:
			_tint(stand, label, i, fan.skin)
		for label in [&"shirt", &"left_sleeve", &"right_sleeve"]:
			_tint(stand, label, i, fan.color)
		for label in [&"hair", &"brim"]:
			_tint(stand, label, i, fan.hat_color)
		_tint(stand, &"sign", i, fan.sign_color.lightened(0.06 * (i % 3)))


func _tint(stand: Stand, label: StringName, index: int, color: Color) -> void:
	var batch: MultiMesh = stand.pieces[label]
	batch.set_instance_color(index, color.srgb_to_linear())


func _shape(stand: Stand, label: StringName, index: int, at: Vector3, size: Vector3,
		basis: Basis = Basis.IDENTITY) -> void:
	var batch: MultiMesh = stand.pieces[label]
	batch.set_instance_transform(index, Transform3D(basis * Basis.from_scale(size), at))


func _limb(stand: Stand, label: StringName, index: int, a: Vector3, b: Vector3, width: float) -> void:
	var axis := a.direction_to(b)
	var right := axis.cross(Vector3.BACK).normalized()
	var normal := right.cross(axis)
	_shape(stand, label, index, (a + b) * 0.5,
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
		_shape(stand, &"shirt", i, chest, Vector3(0.49, 0.60, 0.36) * s)
		_shape(stand, &"head", i, head, Vector3(0.34, 0.39, 0.33) * s)
		_shape(stand, &"hair", i, head + Vector3(0, 0.105, -0.032) * s,
			Vector3(0.36, 0.25 if fan.cap else 0.29, 0.36) * s)
		_shape(stand, &"brim", i, head + Vector3(0, 0.083, 0.12) * s,
			Vector3(0.30, 0.057, 0.27) * s if fan.cap else Vector3.ZERO)
		for side: int in [-1, 1]:
			var left := side < 0
			var leg := feet + Vector3(side * 0.104, 0.092, 0.31 if fan.seated else 0.07) * s
			var hip := waist + Vector3(side * 0.13, -0.035, 0) * s
			_limb(stand, &"left_leg" if left else &"right_leg", i, leg, hip, 0.166 * s)
			_shape(stand, &"left_shoe" if left else &"right_shoe", i, leg + Vector3(0, -0.038, 0.052) * s,
				Vector3(0.18, 0.13, 0.32) * s)
			var reach := clampf(energy * (0.75 + 0.25 * beat) + 0.12 * sin(sway + side), 0.0, 1.0)
			var shoulder := chest + Vector3(side * 0.185, 0.10, 0) * s
			var hand := chest + Vector3(side * (0.27 + reach * 0.26), -0.20 + reach * 0.87, 0.17 + reach * 0.14) * s
			if i % 3 == 0:
				hand.x = chest.x + side * (0.16 + reach * 0.45) * s
				hand.y = chest.y + (-0.11 + reach * 0.52) * s
			_limb(stand, &"left_sleeve" if left else &"right_sleeve", i, shoulder, hand, 0.127 * s)
			_shape(stand, &"left_hand" if left else &"right_hand", i, hand, Vector3(0.135, 0.16, 0.15) * s)
		var sign_at := chest + Vector3(0.03 * beat, 0.04 + 0.74 * energy, 0.31) * s
		var held := 1.0 if fan.sign_color.a > 0.0 else 0.0
		var tilt := Basis(Vector3.BACK, 0.13 * sin(sway))
		_shape(stand, &"sign", i, sign_at, Vector3(0.39, 0.23, 0.047) * s * held, tilt)
		_shape(stand, &"sign_ink", i, sign_at + Vector3(0, 0, 0.025 * s),
			Vector3(0.27, 0.045, 0.009) * s * held, tilt.rotated(Vector3.BACK, 0.10))


func _process(delta: float) -> void:
	_clock += delta
	var animate := _clock >= _next_animation
	if animate:
		_next_animation = _clock + 0.065
	for stand in _stands:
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
