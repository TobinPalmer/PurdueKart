extends Node3D
## Short world-space bursts mark pickups, launches and airborne tricks.

const CAPACITY := 192
const GRAVITY := Vector3(0.0, -4.5, 0.0)

class Spark:
	var point: Vector3
	var velocity: Vector3
	var tint: Color
	var life: float
	var duration: float
	var size: float
	var roll: float

var _batch := MultiMesh.new()
var _sparks: Array[Spark] = []
var _phase := 0.0


func _ready() -> void:
	var gem := SphereMesh.new()
	gem.radial_segments = 4
	gem.rings = 1
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gem.material = material
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.mesh = gem
	_batch.instance_count = CAPACITY
	var instances := MultiMeshInstance3D.new()
	instances.multimesh = _batch
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)
	clear()


func clear() -> void:
	_sparks.clear()
	_batch.visible_instance_count = 0
	set_process(false)


func burst(at: Vector3, tint: Color, count: int, strength := 1.0) -> void:
	_phase += 1.62
	for i in mini(count, CAPACITY - _sparks.size()):
		var turn := TAU * float(i) / count + _phase
		var spread := fposmod(i * 0.618034 + _phase, 1.0)
		var away := Vector3(cos(turn), 0.0, sin(turn))
		var mote := Spark.new()
		mote.point = at + away * (0.27 + spread * 0.18)
		mote.velocity = (away * (1.5 + spread * 2.4) + Vector3.UP * (0.6 + spread * 2.5)) * strength
		mote.tint = tint.lerp(Color.WHITE, spread * 0.7).srgb_to_linear()
		mote.duration = 0.34 + spread * 0.35
		mote.life = mote.duration
		mote.size = (0.09 + spread * 0.13) * strength
		mote.roll = turn
		_sparks.append(mote)
	set_process(true)


func _process(dt: float) -> void:
	for i in range(_sparks.size() - 1, -1, -1):
		var mote := _sparks[i]
		mote.life -= dt
		if mote.life <= 0.0:
			_sparks.remove_at(i)
			continue
		mote.point += mote.velocity * dt
		mote.velocity += GRAVITY * dt
	_batch.visible_instance_count = _sparks.size()
	for i in _sparks.size():
		var mote := _sparks[i]
		var remaining := mote.life / mote.duration
		var scale := Vector3(0.64, 1.50, 0.64) * mote.size * lerpf(0.28, 1.0, remaining)
		var spin := Basis.from_euler(Vector3(mote.roll * 1.5, mote.roll + mote.life * 5.0, mote.roll))
		_batch.set_instance_transform(i, Transform3D(spin.scaled_local(scale), mote.point))
		_batch.set_instance_color(i, Color(mote.tint, smoothstep(0.0, 0.5, remaining)))
	if _sparks.is_empty():
		set_process(false)
