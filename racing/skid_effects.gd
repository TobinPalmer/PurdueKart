extends Node3D
## World-space tire marks and short-lived sparks from the two rear contact patches.

const MAX_MARKS := 200
const MAX_SPARKS := 56
const MARK_LIFETIME := 2.8
const MARK_SHADER := preload("res://racing/skid_mark.gdshader")

var _marks: MultiMesh
var _sparks: MultiMesh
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
var _serial := 0


func drive(dt: float, center: Vector3, forward: Vector3, skidding: bool, charge: float, tint: Color, body_scale := 1.0) -> void:
	if not skidding and _marks == null:
		return
	if _marks == null:
		_build_batches()
	_time += dt
	_spray_timer -= dt

	if skidding:
		var lateral := Vector3(forward.z, 0.0, -forward.x)
		var rear := center - forward * (0.81 * body_scale) - Vector3.UP * 0.024
		var left := rear - lateral * (0.79 * body_scale)
		var right := rear + lateral * (0.79 * body_scale)
		var travel := maxf(_left.distance_squared_to(left), _right.distance_squared_to(right))
		if not _has_contacts:
			_left = left
			_right = right
			_has_contacts = true
		elif travel > 0.07:
			_add_mark(_left, left)
			_add_mark(_right, right)
			_left = left
			_right = right

		if _spray_timer <= 0.0 and travel > 0.008:
			_spray_timer = 0.042
			_emit_sparks(left, -lateral, forward, charge, tint)
			_emit_sparks(right, lateral, forward, charge, tint)
	else:
		_has_contacts = false

	_update_batches(dt)


func _build_batches() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY

	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE
	var mark_material := ShaderMaterial.new()
	mark_material.shader = MARK_SHADER
	_marks = _batch(plate, mark_material, MAX_MARKS)

	var chip := SphereMesh.new()
	chip.radius = 1.0
	chip.height = 2.0
	chip.radial_segments = 6
	chip.rings = 3
	var glitter := StandardMaterial3D.new()
	glitter.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glitter.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glitter.vertex_color_use_as_albedo = true
	_sparks = _batch(chip, glitter, MAX_SPARKS)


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


func _add_mark(from: Vector3, to: Vector3) -> void:
	var displacement := to - from
	var length := displacement.length()
	if length < 0.06 or length > 1.45:
		return
	if _mark_transforms.size() == MAX_MARKS:
		_mark_transforms.pop_front()
		_mark_expiry.pop_front()
	var basis := Basis.looking_at(displacement, Vector3.UP).scaled_local(Vector3(0.18, 1.0, length + 0.14))
	_mark_transforms.append(Transform3D(basis, from.lerp(to, 0.5)))
	_mark_expiry.append(_time + MARK_LIFETIME)


func _emit_sparks(contact: Vector3, away: Vector3, forward: Vector3, charge: float, tint: Color) -> void:
	for i in 3:
		if _spark_points.size() == MAX_SPARKS:
			break
		_serial += 1
		var mix := fposmod(_serial * 0.618034, 1.0)
		var intensity := 1.0 + minf(charge, 1.2) * 0.35
		var velocity := -forward * (2.0 + 4.2 * mix) + away * (0.8 + 2.9 * (1.0 - mix))
		_spark_points.append(contact + Vector3.UP * 0.095)
		_spark_velocity.append((velocity + Vector3.UP * (1.0 + mix * 2.35)) * intensity)
		_spark_life.append(0.17 + 0.13 * mix)
		_spark_colors.append(tint.srgb_to_linear())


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
		if _spark_life[index] <= 0.0 or _spark_points[index].y < 0.025:
			_spark_points.remove_at(index)
			_spark_velocity.remove_at(index)
			_spark_life.remove_at(index)
			_spark_colors.remove_at(index)
	_sparks.visible_instance_count = _spark_points.size()
	for index in _spark_points.size():
		var life := _spark_life[index]
		var axis := Basis.looking_at(_spark_velocity[index], Vector3.UP).scaled_local(Vector3(0.020, 0.020, 0.062 + life * 0.43))
		_sparks.set_instance_transform(index, Transform3D(axis, _spark_points[index]))
		var tint := _spark_colors[index].lerp(Color.WHITE, life * 1.5)
		tint.a = minf(life * 12.0, 1.0)
		_sparks.set_instance_color(index, tint)
