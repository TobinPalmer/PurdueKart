extends RefCounted
## Position and heading sampled on the same wall clock as the Time Trial record.

const INTERVAL := 0.10
const MAX_SAMPLES := 9001

var _recording := PackedVector4Array()
var _previous := Vector4.ZERO
var _previous_time := 0.0
var _reference := PackedVector4Array()


func begin(pose: Vector4) -> void:
	_recording = PackedVector4Array([pose])
	_previous = pose
	_previous_time = 0.0
	_reference = PackedVector4Array()


func capture(time: float, pose: Vector4) -> void:
	if time <= _previous_time:
		return
	while _recording.size() < MAX_SAMPLES and _recording.size() * INTERVAL <= time:
		var at := _recording.size() * INTERVAL
		_recording.append(_interpolate(_previous, pose, inverse_lerp(_previous_time, time, at)))
	_previous = pose
	_previous_time = time


func record(signature: int, finish: float) -> Dictionary:
	if not _matches_time(_recording, finish):
		return {}
	return {"layout": signature, "frames": _recording}


func load_reference(value: Variant, signature: int, finish: float) -> bool:
	_reference = PackedVector4Array()
	if not value is Dictionary or value.get("layout") != signature:
		return false
	var frames: Variant = value.get("frames")
	if not frames is PackedVector4Array or not _matches_time(frames, finish):
		return false
	for pose: Vector4 in frames:
		if not pose.is_finite():
			return false
	_reference = frames
	return true


func pose_at(time: float) -> Vector4:
	var sample := clampf(time / INTERVAL, 0.0, _reference.size() - 1)
	var first := floori(sample)
	return _interpolate(_reference[first], _reference[mini(first + 1, _reference.size() - 1)], sample - first)


func _matches_time(frames: PackedVector4Array, finish: float) -> bool:
	if not is_finite(finish) or frames.size() < 2 or frames.size() > MAX_SAMPLES:
		return false
	var tail := finish - (frames.size() - 1) * INTERVAL
	return tail >= -0.0001 and tail < INTERVAL + 0.0001


func _interpolate(a: Vector4, b: Vector4, weight: float) -> Vector4:
	var pose := a.lerp(b, weight)
	pose.w = lerp_angle(a.w, b.w, weight)
	return pose
