extends RefCounted
## A separate air layer keeps wind continuous through surface changes and landings.

const Airflow := preload("res://sound/vehicle/airflow.wav")
const SILENT := -72.0
# RPM multiplier and load harmonic level in dB, in chassis catalog order.
const MOTOR_VOICING := [
	Vector2(1.0, 0.0), Vector2(1.08, -1.2), Vector2(0.92, 1.6),
	Vector2(0.99, 2.1), Vector2(1.17, -2.4), Vector2(1.05, 1.1),
	Vector2(0.84, 2.7),
]

var _player: AudioStreamPlayer2D
var _level := SILENT
var _pitch := 1.0


func _init(player: AudioStreamPlayer2D) -> void:
	_player = player
	var stream: AudioStreamWAV = Airflow
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_player.stream = stream


static func motor_voicing(chassis: int) -> Vector2:
	return MOTOR_VOICING[chassis] if chassis >= 0 and chassis < MOTOR_VOICING.size() else Vector2(1.0, 0.0)


func sample(kart: Node3D, local: bool) -> void:
	var speed := absf(float(kart.speed))
	var moving := smoothstep(4.0, 26.0, speed)
	if moving <= 0.0:
		clear()
		return
	var airborne: bool = kart._airborne()
	var boosting: bool = kart.boost_time > 0.0
	var draft := clampf(float(kart.draft_charge) / kart.DRAFT_CHARGE_TIME, 0.0, 1.0) if local else 0.0
	if not local and not (boosting or airborne):
		clear()
		return
	_level = -32.0 + linear_to_db(moving)
	_level += 8.0 * float(airborne) + 5.0 * float(boosting) + 5.0 * draft
	_pitch = lerpf(0.76, 1.12, moving) + 0.08 * float(airborne) + 0.14 * float(boosting)


func clear() -> void:
	_level = SILENT


func mix(pan_position: Vector2, gain: float, delta: float) -> void:
	_player.position = pan_position
	var destination := maxf(SILENT, _level + gain)
	var rate := 7.0 if destination < _player.volume_db else 14.0
	_player.volume_db = lerpf(_player.volume_db, destination, 1.0 - exp(-rate * delta))
	_player.pitch_scale = lerpf(_player.pitch_scale, _pitch, 1.0 - exp(-9.0 * delta))
	if destination > -57.0 and not _player.playing:
		_player.play()
	elif destination <= -57.0 and _player.volume_db < -64.0 and _player.playing:
		_player.stop()
