extends Node3D
## World-space tire marks, sparks, and smoke from the two rear contact patches.

const MAX_MARKS := 200
const MAX_SPARKS := 96
const MAX_PUFFS := 32
const SPRAY_INTERVAL := 0.032
const PUFF_INTERVAL := 0.085
const PUFF_LIFETIME := 0.52
const MARK_LIFETIME := 2.8
const RAIL_INTERVAL := 0.20
const RAIL_TINT := Color("#efbd79")
const BOOST_TINT := Color("#43c7f7")
const BOOST_CORE := Color("#ffd679")
const MARK_SHADER := preload("res://racing/skid_mark.gdshader")
const SMOKE_SHADER := preload("res://racing/drift_smoke.gdshader")

var _marks: MultiMesh
class Puff:
	var position: Vector3
	var velocity: Vector3
	var strength := 1.0
	var age := 0.0

var _sparks: MultiMesh
var _smoke: MultiMesh
var _puffs: Array[Puff] = []
var _mark_transforms: Array[Transform3D] = []
var _mark_expiry: Array[float] = []
var _spark_points: Array[Vector3] = []
var _spark_velocity: Array[Vector3] = []
var _spark_life: Array[float] = []
var _spark_colors: PackedColorArray = []
var _left := Vector3.ZERO
var _right := Vector3.ZERO
var _has_contacts := false
var _time := 0.0
var _spray_timer := 0.0
var _puff_timer := 0.0
var _rail_timer := 0.0
var _jet_timer := 0.0
var _serial := 0


func drive(dt: float, ground: Transform3D, skidding: bool, charge: float, tint: Color, contact: Vector3,
		burnout: bool, boosting := false) -> void:
	# Contact holds signed shoulder load, rail impact strength, and a one-tick landing strength.
	if not skidding and not burnout and not boosting and contact.is_zero_approx() and _marks == null:
		return
	if _marks == null:
		_build_batches()
	_time += dt
	_spray_timer -= dt
	_puff_timer -= dt
	_rail_timer -= dt
	_jet_timer -= dt

	var lateral := ground.basis.x.normalized()
	var forward := ground.basis.z.normalized()
	var up := ground.basis.y.normalized()
	var left := ground * Vector3(-0.79, -0.024, -0.81)
	var right := ground * Vector3(0.79, -0.024, -0.81)

	if boosting and _jet_timer <= 0.0:
		_jet_timer = 0.045
		var tail := ground * Vector3(0.0, 0.34, -1.28)
		_emit_sparks(tail - lateral * 0.19, -lateral * 0.25, forward, 0.0, BOOST_TINT)
		_emit_sparks(tail + lateral * 0.19, lateral * 0.25, forward, 0.0, BOOST_CORE)
	if skidding:
		var travel := maxf(_left.distance_squared_to(left), _right.distance_squared_to(right))
		if not _has_contacts:
			_left = left
			_right = right
			_has_contacts = true
		elif travel > 0.07:
			_add_mark(_left, left, up)
			_add_mark(_right, right, up)
			_left = left
			_right = right

		if _spray_timer <= 0.0 and travel > 0.008:
			_spray_timer = SPRAY_INTERVAL
			_emit_sparks(left, -lateral, forward, charge, tint)
			_emit_sparks(right, lateral, forward, charge, tint)
		if _puff_timer <= 0.0 and travel > 0.008:
			_puff_timer = PUFF_INTERVAL
			_emit_puff(left, -lateral, forward)
			_emit_puff(right, lateral, forward)
	else:
		_has_contacts = false
		if burnout and _puff_timer <= 0.0:
			_puff_timer = PUFF_INTERVAL
			_emit_puff(left, -lateral, forward, 0.8)
			_emit_puff(right, lateral, forward, 0.8)

	var outside := left if contact.x < 0.0 else right
	var outward := lateral * signf(contact.x)
	if absf(contact.x) > 0.35 and not skidding and _puff_timer <= 0.0:
		_puff_timer = PUFF_INTERVAL * 1.5
		_emit_puff(outside, outward, forward, absf(contact.x) * 0.46)
	if contact.y > 0.32 and _rail_timer <= 0.0:
		_rail_timer = RAIL_INTERVAL
		_emit_sparks(outside + outward * 0.16 + up * 0.16, -outward, forward, contact.y * 0.5, RAIL_TINT)
	if contact.z > 0.0:
		_emit_puff(left, -lateral, forward, contact.z * 0.72)
		_emit_puff(right, lateral, forward, contact.z * 0.72)
	_update_batches(dt)


func _build_batches() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY

	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE
	var mark_material := ShaderMaterial.new()
	mark_material.shader = MARK_SHADER
	_marks = _batch(plate, mark_material, MAX_MARKS)

	# An elongated low-poly chip reads as a streak even without glow enabled.
	var chip := BoxMesh.new()
	chip.size = Vector3(2.0, 2.0, 2.0)
	var glitter := StandardMaterial3D.new()
	glitter.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glitter.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glitter.vertex_color_use_as_albedo = true
	_sparks = _batch(chip, glitter, MAX_SPARKS)
	var smoke := ShaderMaterial.new()
	smoke.shader = SMOKE_SHADER
	smoke.render_priority = -1
	var quad := QuadMesh.new()
	_smoke = _batch(quad, smoke, MAX_PUFFS)


func _batch(mesh: Mesh, material: Material, capacity: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return batch


func _add_mark(from: Vector3, to: Vector3, normal: Vector3) -> void:
	var displacement := to - from
	var length := displacement.length()
	if length < 0.06 or length > 1.45:
		return
	if _mark_transforms.size() == MAX_MARKS:
		_mark_transforms.pop_front()
		_mark_expiry.pop_front()
	var basis := Basis.looking_at(displacement, normal).scaled_local(Vector3(0.18, 1.0, length + 0.14))
	_mark_transforms.append(Transform3D(basis, from.lerp(to, 0.5)))
	_mark_expiry.append(_time + MARK_LIFETIME)


func _emit_sparks(contact: Vector3, away: Vector3, forward: Vector3, charge: float, tint: Color) -> void:
	for i in (4 + roundi(clampf(charge, 0.0, 1.0) * 3.0)):
		if _spark_points.size() == MAX_SPARKS:
			break
		_serial += 1
		var mix := fposmod(_serial * 0.618034, 1.0)
		var intensity := 1.0 + minf(charge, 1.2) * 0.35
		var scatter := fposmod(_serial * 0.414214, 1.0)
		var velocity := -forward * (3.5 + 5.0 * mix) + away * (0.55 + 2.7 * scatter)
		_spark_points.append(contact - forward * (scatter * 0.28) + away * (mix * 0.13)
			+ Vector3.UP * (0.09 + 0.08 * scatter))
		_spark_velocity.append((velocity + Vector3.UP * (1.55 + scatter * 2.55)) * intensity)
		_spark_life.append(0.22 + 0.16 * mix)
		_spark_colors.append(tint.srgb_to_linear())


func _emit_puff(contact: Vector3, away: Vector3, forward: Vector3, strength := 1.0) -> void:
	if _puffs.size() >= MAX_PUFFS:
		return
	var puff := Puff.new()
	puff.position = contact + Vector3.UP * 0.17
	puff.velocity = -forward * 2.9 + away * 0.65 + Vector3.UP * 0.55
	puff.strength = strength
	_puffs.append(puff)


func _update_smoke(dt: float) -> void:
	for index in range(_puffs.size() - 1, -1, -1):
		var puff := _puffs[index]
		puff.age += dt
		if puff.age >= PUFF_LIFETIME:
			_puffs.remove_at(index)
			continue
		puff.position += puff.velocity * dt
		puff.velocity *= exp(-1.6 * dt)
	_smoke.visible_instance_count = _puffs.size()
	for index in _puffs.size():
		var puff := _puffs[index]
		var phase := puff.age / PUFF_LIFETIME
		var diameter := lerpf(0.48, 1.12, phase) * lerpf(0.54, 1.0, puff.strength)
		_smoke.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * diameter), puff.position))
		_smoke.set_instance_color(index, Color(0.64, 0.60, 0.54, puff.strength * 0.54 * (1.0 - phase)))


func _update_batches(dt: float) -> void:
	while not _mark_expiry.is_empty() and _mark_expiry[0] <= _time:
		_mark_transforms.pop_front()
		_mark_expiry.pop_front()
	_marks.visible_instance_count = _mark_transforms.size()
	for index in _mark_transforms.size():
		var alpha := minf((_mark_expiry[index] - _time) / 1.1, 1.0)
		_marks.set_instance_transform(index, _mark_transforms[index])
		_marks.set_instance_color(index, Color(0.015, 0.011, 0.013, alpha * 0.39))

	for index in range(_spark_points.size() - 1, -1, -1):
		_spark_life[index] -= dt
		_spark_velocity[index].y -= 12.0 * dt
		_spark_points[index] += _spark_velocity[index] * dt
		if _spark_life[index] <= 0.0:
			_spark_points.remove_at(index)
			_spark_velocity.remove_at(index)
			_spark_life.remove_at(index)
			_spark_colors.remove_at(index)
	_sparks.visible_instance_count = _spark_points.size()
	for index in _spark_points.size():
		var life := _spark_life[index]
		var axis := Basis.looking_at(_spark_velocity[index], Vector3.UP).scaled_local(Vector3(0.026, 0.026, 0.074 + life * 0.49))
		_sparks.set_instance_transform(index, Transform3D(axis, _spark_points[index]))
		var tint := _spark_colors[index].lerp(Color.WHITE, life * 1.5)
		tint.a = minf(life * 12.0, 1.0)
		_sparks.set_instance_color(index, tint)
	_update_smoke(dt)
