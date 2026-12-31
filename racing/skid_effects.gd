extends Node3D
## World-space tire marks, sparks, and smoke from the two rear contact patches.

const MAX_MARKS := 200
const MAX_SPARKS := 192
const MAX_PUFFS := 48
const SPRAY_INTERVAL := 0.032
const PUFF_INTERVAL := 0.05
const PUFF_LIFETIME := 0.8
## Drift smoke is a cool grey that grows from 0.6 to 1.4 m across its life. It fades in
## over its first few hundredths of a second and out over the last 60% of its life.
const SMOKE_TINT := Color(0.70, 0.71, 0.74)
const SMOKE_ALPHA := 0.7
const SMOKE_SIZE := Vector2(0.6, 1.4)
const SMOKE_FADE_IN := 0.06
const MARK_LIFETIME := 2.8
const RAIL_INTERVAL := 0.20
const RAIL_TINT := Color("#efbd79")
## A boost sheds one ember from alternate exhaust pipes this often.
const EMBER_INTERVAL := 0.09
const EMBER_TINT := Color("#ffb347")
## Sparks keep most of the kart's motion, so they spray from the tyres instead of
## streaking down the road behind it.
const SPARK_CARRY := 0.9
const SPARK_GRAVITY := 12.0
## Spark and flare tints stay at or below 1.0, a little more saturated than the tier
## colour, so tonemapping and glow keep their hue; their white cores do the blooming.
const SPARK_RIM := 0.85
const SPARK_SATURATION := 1.15
## Light added over the road drifts toward the tint's linear-light hue (blues toward
## violet, oranges toward red), so rims start this share of that drift on the other side.
## The faint flare halos drift further than the bright sparks. The orange tier's tint
## already sits at the red end of orange, so its lead is capped to keep the rims at 24-30
## degrees rather than yellowing them.
const SPARK_HUE_LEAD := 0.35
const TIER_SPARK_LEAD: Array[float] = [0.35, 0.35, 0.2, 0.35]
const TIER_FLARE_LEAD: Array[float] = [0.6, 0.6, 0.27, 0.6]
## Mini-turbo sparks per tyre per spray and flare size in wheel-rig units, by charge tier.
const TIER_SPARKS: Array[int] = [0, 6, 9, 10]
const TIER_FLARE: Array[float] = [0.0, 0.85, 1.2, 1.35]
const TIER_PULSE_TIME := 0.12
## Sparks per tyre in the fan a new boost tier throws.
const BURST_SPARKS := 12
const MARK_SHADER := preload("res://racing/skid_mark.gdshader")
const SMOKE_SHADER := preload("res://racing/drift_smoke.gdshader")
const GLOW_SHADER := preload("res://racing/drift_glow.gdshader")
const SPARK_SHADER := preload("res://racing/drift_spark.gdshader")

var _marks: MultiMesh
class Puff:
	var position: Vector3
	var velocity: Vector3
	var strength := 1.0
	var age := 0.0

var _sparks: MultiMesh
var _smoke: MultiMesh
var _flares: MultiMesh
var _puffs: Array[Puff] = []
var _mark_transforms: Array[Transform3D] = []
var _mark_expiry: Array[float] = []
# Set when marks join or leave, which shifts their places in the batch.
var _marks_moved := false
var _spark_points: Array[Vector3] = []
var _spark_velocity: Array[Vector3] = []
var _spark_life: Array[float] = []
var _spark_colors: PackedColorArray = []
## Drift sparks live in the kart's frame (metres, unscaled) so they stay on the tyre.
var _spark_local: Array[bool] = []
var _frame := Transform3D.IDENTITY
var _left := Vector3.ZERO
var _right := Vector3.ZERO
var _has_contacts := false
var _time := 0.0
var _spray_timer := 0.0
var _puff_timer := 0.0
var _rail_timer := 0.0
var _ember_timer := 0.0
var _ember_side := 1.0
var _serial := 0
var _origin := Vector3.ZERO
var _velocity := Vector3.ZERO
var _tracking := false
var _flare_size := 0.0
var _pulse := 0.0
var _burst := false


func drive(dt: float, ground: Transform3D, skidding: bool, tier: int, tint: Color, contact: Vector3,
		burnout: bool, boosting := false) -> void:
	# Contact holds signed shoulder load, rail impact strength, and a one-tick landing strength.
	if not skidding and not burnout and not boosting and contact.is_zero_approx() and _marks == null:
		return
	if _marks == null:
		_build_batches()
	_track(dt, ground.origin)
	_frame = Transform3D(ground.basis.orthonormalized(), ground.origin)
	_time += dt
	_spray_timer -= dt
	_puff_timer -= dt
	_rail_timer -= dt
	_ember_timer -= dt
	_pulse = maxf(0.0, _pulse - dt)
	tier = clampi(tier, 0, TIER_SPARKS.size() - 1)

	var lateral := ground.basis.x.normalized()
	var forward := ground.basis.z.normalized()
	var up := ground.basis.y.normalized()
	var left := ground * Vector3(-0.79, -0.024, -0.81)
	var right := ground * Vector3(0.79, -0.024, -0.81)

	if boosting and _ember_timer <= 0.0:
		_ember_timer = EMBER_INTERVAL
		_ember_side = -_ember_side
		var pipe := ground * Vector3(0.23 * _ember_side, 0.4, -1.3)
		_emit_sparks(pipe, lateral * (0.15 * _ember_side), forward, 1, 0.55, EMBER_TINT)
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

		var to_frame := _frame.affine_inverse()
		var rim := _spark_rim(tint, TIER_SPARK_LEAD[tier])
		if _spray_timer <= 0.0 and travel > 0.008:
			_spray_timer = SPRAY_INTERVAL
			_emit_drift_sparks(to_frame * left, TIER_SPARKS[tier], rim)
			_emit_drift_sparks(to_frame * right, TIER_SPARKS[tier], rim)
		if _burst and tier > 0:
			_emit_burst(to_frame * left, rim)
			_emit_burst(to_frame * right, rim)
		if _puff_timer <= 0.0 and travel > 0.008:
			# Carry the overshoot, so a drift puffs every PUFF_INTERVAL on average at any tick rate.
			_puff_timer = maxf(_puff_timer, -dt) + PUFF_INTERVAL
			_emit_puff(left, -lateral, forward)
			_emit_puff(right, lateral, forward)
	else:
		_has_contacts = false
		if burnout and _puff_timer <= 0.0:
			_puff_timer = PUFF_INTERVAL
			_emit_puff(left, -lateral, forward, 0.8)
			_emit_puff(right, lateral, forward, 0.8)
	_burst = false

	var outside := left if contact.x < 0.0 else right
	var outward := lateral * signf(contact.x)
	if absf(contact.x) > 0.35 and not skidding and _puff_timer <= 0.0:
		_puff_timer = PUFF_INTERVAL * 1.5
		_emit_puff(outside, outward, forward, absf(contact.x) * 0.46)
	if contact.y > 0.32 and _rail_timer <= 0.0:
		_rail_timer = RAIL_INTERVAL
		var scrape := contact.y * 0.5
		_emit_sparks(outside + outward * 0.16 + up * 0.16, -outward, forward, 4 + roundi(clampf(scrape, 0.0, 1.0) * 3.0),
			1.0 + minf(scrape, 1.2) * 0.35, RAIL_TINT)
	if contact.z > 0.0:
		_emit_puff(left, -lateral, forward, contact.z * 0.72)
		_emit_puff(right, lateral, forward, contact.z * 0.72)
	var flare_target: float = TIER_FLARE[tier] if skidding else 0.0
	_flare_size = move_toward(_flare_size, flare_target, dt * (7.0 if flare_target > _flare_size else 12.0))
	_update_flares(ground, tint, tier)
	_update_batches(dt)


## Flash the tyre flares and throw a fan of sparks when the drift reaches a new boost tier.
func pulse_tier() -> void:
	_pulse = TIER_PULSE_TIME
	_burst = true


func _track(dt: float, origin: Vector3) -> void:
	# Recover the kart's motion from the contact frame, so guests and hosts match.
	if not _tracking or dt <= 0.0 or origin.distance_squared_to(_origin) > 25.0:
		if _tracking and dt > 0.0:
			_velocity = Vector3.ZERO
		_tracking = true
		_origin = origin
		return
	_velocity = _velocity.lerp((origin - _origin) / dt, 1.0 - exp(-dt * 25.0))
	_origin = origin


func _build_batches() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY

	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE
	var mark_material := ShaderMaterial.new()
	mark_material.shader = MARK_SHADER
	_marks = _batch(plate, mark_material, MAX_MARKS)

	# Each spark is a camera-facing streak along its motion; the shader builds it from a
	# unit plane whose z runs head to tail.
	var ribbon := PlaneMesh.new()
	ribbon.size = Vector2.ONE
	ribbon.orientation = PlaneMesh.FACE_X
	var glitter := ShaderMaterial.new()
	glitter.shader = SPARK_SHADER
	_sparks = _batch(ribbon, glitter, MAX_SPARKS)
	var smoke := ShaderMaterial.new()
	smoke.shader = SMOKE_SHADER
	smoke.render_priority = -1
	var quad := QuadMesh.new()
	_smoke = _batch(quad, smoke, MAX_PUFFS)
	var glow := ShaderMaterial.new()
	glow.shader = GLOW_SHADER
	glow.render_priority = 1
	_flares = _batch(QuadMesh.new(), glow, 2, true)


func _batch(mesh: Mesh, material: Material, capacity: int, custom := false) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom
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
	_marks_moved = true


func _emit_sparks(contact: Vector3, away: Vector3, forward: Vector3, count: int, energy: float, tint: Color) -> void:
	var color := _spark_rim(tint)
	for i in count:
		if _spark_points.size() == MAX_SPARKS:
			break
		_serial += 1
		var mix := fposmod(_serial * 0.618034, 1.0)
		var scatter := fposmod(_serial * 0.414214, 1.0)
		var spray := -forward * (1.6 + 2.8 * mix) + away * (0.5 + 2.0 * scatter) + Vector3.UP * (1.3 + 2.0 * scatter)
		_add_spark(contact - forward * (scatter * 0.14) + away * (mix * 0.1) + Vector3.UP * (0.07 + 0.06 * scatter),
			_velocity * SPARK_CARRY + spray * energy, 0.14 + 0.12 * mix, color, false)


## Mini-turbo sparks leave a rear contact patch (in the kart frame) in a tight cone:
## mostly backward and up, from 6 degrees inboard to 21 degrees outboard, and short
## lived, so none lands more than about 0.55 m from the tyre. The colour is already a rim.
func _emit_drift_sparks(contact: Vector3, count: int, color: Color) -> void:
	var side := signf(contact.x)
	for i in count:
		if _spark_points.size() == MAX_SPARKS:
			break
		_serial += 1
		var mix := fposmod(_serial * 0.618034, 1.0)
		var scatter := fposmod(_serial * 0.414214, 1.0)
		var spread := fposmod(_serial * 0.754878, 1.0)
		var back := 1.4 + 1.1 * mix
		var spray := Vector3(side * back * (-0.1 + 0.48 * spread), 0.9 + 0.8 * scatter, -back)
		_add_spark(contact + Vector3(side * 0.03 * spread, 0.04 + 0.04 * scatter, -0.03 - 0.05 * scatter), spray,
			0.10 + 0.08 * mix, color, true)


## A new boost tier throws a fan of sparks from each rear contact patch: steeper and
## denser than the spray, from 10 degrees inboard to 29 outboard and 20 to 72 degrees
## up, so it flashes above the tyre without landing more than 0.6 m from it.
func _emit_burst(contact: Vector3, color: Color) -> void:
	var side := signf(contact.x)
	for i in BURST_SPARKS:
		if _spark_points.size() == MAX_SPARKS:
			break
		_serial += 1
		var mix := fposmod(_serial * 0.618034, 1.0)
		var fan := (i + 0.5) / BURST_SPARKS
		var pitch := lerpf(0.35, 1.25, fan)
		var yaw := side * lerpf(-0.17, 0.5, fposmod(fan * 5.0 + mix * 0.3, 1.0))
		var speed := 2.5 + 0.7 * mix
		var flat := cos(pitch) * speed
		_add_spark(contact + Vector3(0.0, 0.06, -0.04), Vector3(sin(yaw) * flat, sin(pitch) * speed, -cos(yaw) * flat),
			0.12 + 0.04 * mix, color, true)


func _add_spark(point: Vector3, velocity: Vector3, life: float, color: Color, local: bool) -> void:
	_spark_points.append(point)
	_spark_velocity.append(velocity)
	_spark_life.append(life)
	_spark_colors.append(color)
	_spark_local.append(local)


func _spark_rim(tint: Color, lead := SPARK_HUE_LEAD) -> Color:
	var vivid := Color.from_hsv(tint.h, minf(tint.s * SPARK_SATURATION, 1.0), tint.v)
	var drift := wrapf(vivid.srgb_to_linear().h - vivid.h, -0.5, 0.5)
	var rim := Color.from_hsv(fposmod(vivid.h - drift * lead, 1.0), vivid.s, vivid.v).srgb_to_linear()
	return Color(rim.r * SPARK_RIM, rim.g * SPARK_RIM, rim.b * SPARK_RIM)


func _emit_puff(contact: Vector3, away: Vector3, forward: Vector3, strength := 1.0) -> void:
	if _puffs.size() >= MAX_PUFFS:
		return
	var puff := Puff.new()
	puff.position = contact + Vector3.UP * 0.17
	puff.velocity = -forward * 2.9 + away * 0.65 + Vector3.UP * 0.55
	puff.strength = strength
	_puffs.append(puff)


func _update_flares(ground: Transform3D, tint: Color, tier: int) -> void:
	if _flare_size <= 0.01:
		_flares.visible_instance_count = 0
		return
	_flares.visible_instance_count = 2
	var span := ground.basis.x.length()
	var pulse := _pulse / TIER_PULSE_TIME
	var color := _spark_rim(tint, TIER_FLARE_LEAD[tier])
	for side in 2:
		var flicker := 0.09 * sin(_time * 47.0 + side * 2.4) + 0.05 * sin(_time * 83.0 + side * 1.3)
		var diameter := _flare_size * span * (1.0 + flicker) * (1.0 + 0.6 * pulse)
		# A glow puff low on the back of each rear tyre, just clear of the tread.
		var center := ground * Vector3(0.82 if side == 1 else -0.82, 0.2, -1.12)
		_flares.set_instance_transform(side, Transform3D(Basis.from_scale(Vector3.ONE * diameter), center))
		_flares.set_instance_color(side, Color(color.r, color.g, color.b, 0.82 + flicker))
		_flares.set_instance_custom_data(side, Color(pulse, 0.0, 0.0, 0.0))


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
		_smoke.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * _puff_diameter(puff)), puff.position))
		_smoke.set_instance_color(index, _puff_color(puff))


## A puff grows from 0.6 to 1.4 m over its life, and a weaker puff stays smaller.
func _puff_diameter(puff: Puff) -> float:
	return lerpf(SMOKE_SIZE.x, SMOKE_SIZE.y, puff.age / PUFF_LIFETIME) * lerpf(0.54, 1.0, puff.strength)


## The smoke tint, fading in over its first SMOKE_FADE_IN and out over the last 60% of its life.
func _puff_color(puff: Puff) -> Color:
	var fade := minf(puff.age / SMOKE_FADE_IN, 1.0) * (1.0 - smoothstep(0.4, 1.0, puff.age / PUFF_LIFETIME))
	return Color(SMOKE_TINT.r, SMOKE_TINT.g, SMOKE_TINT.b, puff.strength * SMOKE_ALPHA * fade)


func _update_batches(dt: float) -> void:
	while not _mark_expiry.is_empty() and _mark_expiry[0] <= _time:
		_mark_transforms.pop_front()
		_mark_expiry.pop_front()
		_marks_moved = true
	_marks.visible_instance_count = _mark_transforms.size()
	# Marks lie still, so only a new or expired one moves the rest along the batch.
	# Otherwise just the oldest change, as they fade out.
	for index in _mark_transforms.size():
		var alpha := minf((_mark_expiry[index] - _time) / 1.1, 1.0)
		if _marks_moved:
			_marks.set_instance_transform(index, _mark_transforms[index])
		elif alpha >= 1.0:
			break
		_marks.set_instance_color(index, Color(0.015, 0.011, 0.013, alpha * 0.39))
	_marks_moved = false

	for index in range(_spark_points.size() - 1, -1, -1):
		_spark_life[index] -= dt
		# Drift sparks fall along the kart's own up axis, which is close enough for their short lives.
		_spark_velocity[index].y -= SPARK_GRAVITY * dt
		_spark_points[index] += _spark_velocity[index] * dt
		if _spark_life[index] <= 0.0:
			_spark_points.remove_at(index)
			_spark_velocity.remove_at(index)
			_spark_life.remove_at(index)
			_spark_colors.remove_at(index)
			_spark_local.remove_at(index)
	_sparks.visible_instance_count = _spark_points.size()
	for index in _spark_points.size():
		# Streak back along the motion seen from the kart, which the chase camera shares.
		var head := _spark_points[index]
		var apparent := _spark_velocity[index] - _velocity
		if _spark_local[index]:
			head = _frame * head
			apparent = _frame.basis * _spark_velocity[index]
		var speed := apparent.length()
		var direction := apparent / speed if speed > 0.01 else Vector3.UP
		var trail := direction * -clampf(speed * 0.085, 0.07, 0.3)
		var across := direction.cross(Vector3.UP if absf(direction.y) < 0.98 else Vector3.BACK).normalized()
		var basis := Basis(across * 0.055, direction.cross(across) * 0.055, trail)
		_sparks.set_instance_transform(index, Transform3D(basis, head + trail * 0.5))
		var tint := _spark_colors[index]
		_sparks.set_instance_color(index, Color(tint.r, tint.g, tint.b, minf(_spark_life[index] * 14.0, 1.0)))
	_update_smoke(dt)
