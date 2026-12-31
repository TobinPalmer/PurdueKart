extends Node3D
## Shared race pickups. The host owns collection and respawns; all screens draw the same field.

signal collected(slot: int, point: Vector3)

const ItemFinish := preload("res://racing/item_finish.gd")
const Kart := preload("res://racing/kart.gd")
const RESPAWN_SECONDS := 24.0
const GROUP_SPACING := 100.0
const COIN_SPACING := 4.3
const REACH := 0.85
const FLOAT_HEIGHT := 0.57

var _positions := PackedVector3Array()
var _cooldowns := PackedFloat32Array()
var _available := PackedByteArray()
var _instances := MultiMeshInstance3D.new()
var _age := 0.0
var _drawn_at := -1.0
var _air_start := 0


func _ready() -> void:
	_instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_instances)
	set_process(false)


func clear() -> void:
	_positions.clear()
	_cooldowns.clear()
	_available.clear()
	_instances.multimesh = null
	_age = 0.0
	_drawn_at = -1.0
	_air_start = 0
	set_process(false)


func build(kart: Node3D) -> void:
	clear()
	var length: float = kart.get_route_length()
	var group := 0
	var distance := 27.0
	while distance + 20.0 < length:
		var lane: float = -0.72 if group % 2 == 0 else 0.72
		for coin in 2:
			var at := distance + coin * COIN_SPACING
			if not _can_place(kart, at):
				continue
			var center: Vector3 = kart.sample_route(at)
			var along: float = kart._route_heading(at)
			var side := Vector3(cos(along), 0.0, -sin(along))
			var offset: Vector3 = side * (lane * kart._corridor_radius(at))
			var height: float = FLOAT_HEIGHT + kart._bank_height(at, offset)
			_positions.append(center + offset + Vector3.UP * height)
		group += 1
		distance += GROUP_SPACING
	_air_start = _positions.size()
	for device: Vector2i in kart._course_devices:
		if device.y == Kart.CourseDevice.GLIDER:
			var start: float = kart._device_distance(device.x)
			for fraction: float in [0.23, 0.38, 0.53, 0.68, 0.83]:
				var at: float = start + kart._glide_span * fraction
				_positions.append(kart.sample_route(at) + Vector3.UP * (FLOAT_HEIGHT + Kart.glide_height(fraction)))
	if _positions.is_empty():
		return
	_cooldowns.resize(_positions.size())
	_available.resize(ceili(_positions.size() / 8.0))
	_available.fill(255)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _make_coin()
	batch.instance_count = _positions.size()
	_instances.multimesh = batch
	_draw()
	set_process(true)


func _can_place(kart: Node3D, at: float) -> bool:
	for device: Vector2i in kart._course_devices:
		var launch: float = kart._device_distance(device.x)
		var clear_after := 3.5
		match device.y:
			Kart.CourseDevice.GLIDER: clear_after += kart._glide_span
			Kart.CourseDevice.BOUNCE: clear_after += 28.0
			Kart.CourseDevice.HILL: clear_after += 18.0
		if at >= launch - 4.0 and at <= launch + clear_after:
			return false
	if kart.pickups_enabled:
		for fraction: float in kart.pickup_fractions:
			if absf(at - fraction * kart.get_route_length()) < 6.0:
				return false
	return true


func is_available(index: int) -> bool:
	return (_available[index >> 3] & (1 << (index & 7))) != 0


func availability() -> PackedByteArray:
	return _available.duplicate()


func apply_availability(snapshot: PackedByteArray) -> void:
	if snapshot.size() == _available.size() and snapshot != _available:
		_available = snapshot
		_draw()


func advance(dt: float, karts: Array, previous: PackedVector3Array) -> void:
	# Every coin tests the same sweeps, so read the karts once.
	var racing: Array[int] = []
	var airborne: Array[bool] = []
	var starts := PackedVector3Array()
	var finishes := PackedVector3Array()
	for slot in karts.size():
		var kart = karts[slot]
		if not kart.finished:
			racing.append(slot)
			airborne.append(kart._airborne())
			starts.append(previous[slot] + Vector3.UP * FLOAT_HEIGHT)
			finishes.append(kart.global_position + Vector3.UP * FLOAT_HEIGHT)
	for index in _positions.size():
		if not is_available(index):
			_cooldowns[index] = maxf(0.0, _cooldowns[index] - dt)
			if _cooldowns[index] > 0.0:
				continue
			_set_available(index, true)
		var center := _positions[index]
		var collector := -1
		var soonest := INF
		for entrant in racing.size():
			if airborne[entrant] != (index >= _air_start):
				continue
			var entry := _pickup_entry(starts[entrant], finishes[entrant], center)
			if entry < soonest:
				soonest = entry
				collector = racing[entrant]
		if collector >= 0:
			var kart = karts[collector]
			kart.add_coins(1)
			var cruising_limit: float = Kart.TOP_SPEED + kart.coins * Kart.COIN_SPEED
			if not kart.drifting and kart.speed > 0.0 and kart.speed < cruising_limit:
				kart.speed = minf(cruising_limit, kart.speed + 0.30)
			_cooldowns[index] = RESPAWN_SECONDS
			_set_available(index, false)
			collected.emit(collector, center)


static func _pickup_entry(start: Vector3, finish: Vector3, center: Vector3) -> float:
	var offset := start - center
	var radius := offset.length_squared() - REACH * REACH
	if radius <= 0.0:
		return 0.0
	var sweep := finish - start
	var square_speed := sweep.length_squared()
	var approach := sweep.dot(offset)
	if square_speed < 0.00001 or approach >= 0.0:
		return INF
	var discriminant := approach * approach - square_speed * radius
	if discriminant < 0.0:
		return INF
	var entry := (-approach - sqrt(discriminant)) / square_speed
	return entry if entry <= 1.0 else INF


func _set_available(index: int, active: bool) -> void:
	var slot := index >> 3
	var mask := 1 << (index & 7)
	_available[slot] = (_available[slot] | mask) if active else (_available[slot] & ~mask)


func _process(dt: float) -> void:
	_age += dt
	if _age - _drawn_at >= 1.0 / 30.0:
		_draw()


func _draw() -> void:
	var batch := _instances.multimesh
	if batch == null:
		return
	_drawn_at = _age
	for index in _positions.size():
		var stage := _age + float(index % 4) * 0.24
		var center := _positions[index] + Vector3.UP * (sin(stage * 4.0) * 0.065)
		var spin := Basis(Vector3.UP, stage * 2.4) if is_available(index) else Basis.IDENTITY.scaled(Vector3.ZERO)
		batch.set_instance_transform(index, Transform3D(spin, center))


static func _make_coin() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(ItemFinish.make(Color.WHITE, 0.45, 0.38, Color("#f5bd35"), 0.24, true))
	var gold := Color("#e8a525")
	var rim := Color("#fff0a2")
	var relief := Color("#fff8dc")
	for i in 20:
		var left := Vector2.from_angle(TAU * float(i) / 20.0)
		var right := Vector2.from_angle(TAU * float(i + 1) / 20.0)
		var a := left * 0.34
		var b := right * 0.34
		var inner_a := left * 0.265
		var inner_b := right * 0.265
		_triangle(builder, Vector3(a.x, a.y, -0.052), Vector3(a.x, a.y, 0.052), Vector3(b.x, b.y, 0.052), gold)
		_triangle(builder, Vector3(a.x, a.y, -0.052), Vector3(b.x, b.y, 0.052), Vector3(b.x, b.y, -0.052), gold)
		for side: float in [-1.0, 1.0]:
			_face_triangle(builder, a, b, inner_b, side, 0.052, rim)
			_face_triangle(builder, a, inner_b, inner_a, side, 0.052, rim)
			_face_triangle(builder, inner_a, inner_b, Vector2.ZERO, side, 0.052, gold)
	for i in 10:
		var a := Vector2.from_angle(PI * 0.5 + TAU * float(i) / 10.0) * (0.205 if i % 2 == 0 else 0.092)
		var next := (i + 1) % 10
		var b := Vector2.from_angle(PI * 0.5 + TAU * float(next) / 10.0) * (0.205 if next % 2 == 0 else 0.092)
		for side: float in [-1.0, 1.0]:
			_face_triangle(builder, a, b, Vector2.ZERO, side, 0.055, relief)
	builder.generate_normals()
	return builder.commit()


static func _face_triangle(builder: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, side: float, depth: float, color: Color) -> void:
	var first := Vector3(a.x, a.y, depth * side)
	var second := Vector3(b.x, b.y, depth * side)
	var third := Vector3(c.x, c.y, depth * side)
	if side > 0.0:
		_triangle(builder, first, third, second, color)
	else:
		_triangle(builder, first, second, third, color)


static func _triangle(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	builder.set_color(color)
	builder.add_vertex(a)
	builder.add_vertex(b)
	builder.add_vertex(c)
