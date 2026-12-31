extends Node3D

const Match = preload("res://racing/battle_match.gd")
const Arena = preload("res://map/battle_arena.gd")
const CourseRoute := preload("res://map/course_route.gd")
const TITLES := ["Pennant Survival", "Checkpoint Sprint", "Token Rally"]
const DURATION := 75.0
const ITEM_RESPAWN := 5.0
const TOKEN_RESPAWN := 7.0
const ITEM_REACH := 1.7 * CourseRoute.WORLD_SCALE
const TOKEN_REACH := 2.05 * CourseRoute.WORLD_SCALE

var arena := Arena.new()
var rules := Match.new()
var _items: Array[MeshInstance3D] = []
var _tokens: Array[MeshInstance3D] = []
var _item_time := PackedFloat32Array()
var _token_time := PackedFloat32Array()
var _token_ids := PackedInt32Array()
var _next_token_id := 0
var _checkpoints := PackedInt32Array()
var _shields := PackedInt32Array()


func _ready() -> void:
	add_child(arena)
	hide()


func start(mode: int, driver_count: int) -> bool:
	if mode < 0 or mode >= TITLES.size():
		return false
	arena.build(mode == Match.Mode.CHECKPOINT, mode == Match.Mode.COLLECTION)
	if not rules.start(mode, range(driver_count), DURATION, arena.checkpoint_positions.size()):
		return false
	if _items.is_empty():
		_items = _make_markers(arena.item_positions, Color("#79efe0"), false)
		_tokens = _make_markers(arena.collection_positions, Color("#ffca66"), true)
		_item_time.resize(_items.size())
		_token_time.resize(_tokens.size())
		_token_ids.resize(_tokens.size())
	_item_time.fill(0.0)
	_token_time.fill(0.0)
	_next_token_id = _tokens.size()
	_checkpoints.resize(driver_count)
	_checkpoints.fill(0)
	_shields.resize(driver_count)
	_shields.fill(3)
	for i in _tokens.size():
		_token_ids[i] = i
		_tokens[i].visible = mode == Match.Mode.COLLECTION
	for marker in _items:
		marker.show()
	show()
	return true


func reset() -> void:
	rules.reset()
	hide()


## Drops the built arena so a race doesn't keep it in memory. The next battle rebuilds it.
func release_arena() -> void:
	if arena.route.is_empty():
		return
	remove_child(arena)
	arena.queue_free()
	arena = Arena.new()
	add_child(arena)


func register_hit(attacker: int, target: int) -> bool:
	if not rules.report_hit(attacker, target):
		return false
	_shields[target] -= 1
	return _shields[target] == 0


func step(dt: float, karts: Array, previous: PackedVector3Array) -> void:
	if not rules.is_active():
		return
	_tick_markers(dt, _items, _item_time, false)
	if rules.get_mode() == Match.Mode.COLLECTION:
		_tick_markers(dt, _tokens, _token_time, true)
	for i in karts.size():
		var kart = karts[i]
		if kart.finished or not previous[i].is_finite():
			continue
		var from := previous[i]
		var to: Vector3 = kart.global_position
		for j in _items.size():
			if _item_time[j] <= 0.0 and _touches(arena.item_positions[j], from, to, ITEM_REACH) and kart.give_item():
				_consume(_items[j], _item_time, j, ITEM_RESPAWN)
		match rules.get_mode():
			Match.Mode.CHECKPOINT:
				_advance_checkpoint(i, from, to)
			Match.Mode.COLLECTION:
				for j in _tokens.size():
					if _token_time[j] <= 0.0 and _touches(arena.collection_positions[j], from, to, TOKEN_REACH):
						if rules.collect(i, _token_ids[j]):
							_consume(_tokens[j], _token_time, j, TOKEN_RESPAWN)
	rules.advance_time(dt)


func _advance_checkpoint(driver: int, from: Vector3, to: Vector3) -> void:
	var index := _checkpoints[driver]
	var point: Vector3 = arena.checkpoint_positions[index]
	var forward: Vector3 = arena.checkpoint_directions[index]
	var start := (from - point).dot(forward)
	var stop := (to - point).dot(forward)
	if start > 0.0 or stop <= 0.0:
		return
	var crossing := from.lerp(to, -start / (stop - start))
	if crossing.distance_to(point) <= arena.checkpoint_half_width(index) and rules.reach_checkpoint(driver, index):
		_checkpoints[driver] = (index + 1) % arena.checkpoint_positions.size()


static func _touches(point: Vector3, from: Vector3, to: Vector3, radius: float) -> bool:
	var closest := Geometry3D.get_closest_point_to_segment(point, from, to)
	return closest.distance_squared_to(point) < radius * radius


func _tick_markers(dt: float, markers: Array[MeshInstance3D], times: PackedFloat32Array, tokens: bool) -> void:
	for i in markers.size():
		if times[i] > 0.0:
			times[i] = maxf(0.0, times[i] - dt)
			if times[i] <= 0.0:
				markers[i].show()
				if tokens:
					_token_ids[i] = _next_token_id
					_next_token_id += 1
		else:
			markers[i].rotation.y += dt * (3.2 if tokens else 1.6)


static func _consume(marker: MeshInstance3D, times: PackedFloat32Array, index: int, seconds: float) -> void:
	times[index] = seconds
	marker.hide()


func _make_markers(points: PackedVector3Array, tint: Color, tokens: bool) -> Array[MeshInstance3D]:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.32
	material.metallic = 0.32
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 0.4
	var mesh: Mesh
	if tokens:
		var token := CylinderMesh.new()
		token.top_radius = 0.38
		token.bottom_radius = 0.38
		token.height = 0.12
		token.radial_segments = 16
		mesh = token
	else:
		var marker := BoxMesh.new()
		marker.size = Vector3(0.61, 0.61, 0.61)
		mesh = marker
	mesh.material = material
	var markers: Array[MeshInstance3D] = []
	for point in points:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = point + Vector3.UP * (0.66 * CourseRoute.WORLD_SCALE)
		node.rotation.x = PI * (0.5 if tokens else 0.17)
		node.scale = Vector3.ONE * CourseRoute.WORLD_SCALE
		add_child(node)
		markers.append(node)
	return markers
