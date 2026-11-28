extends Node
## Adaptive score and a screen-relative mix for the local and nearby karts.

const SILENT := -72.0
const MAX_KARTS := 6
const MAX_CUES := 10
const FINAL_LAP_RATE := 1.12
const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemRole := ItemCatalog.Role
const ItemKind := preload("res://racing/item_field.gd").Kind
const LEGACY_CUES := {
	440: &"countdown", 660: &"turbo", 784: &"lap",
	880: &"go", 990: &"pickup", 1047: &"finish",
}
const SCORE := [
	preload("res://sound/score.ogg"),
	preload("res://sound/drive.ogg"),
	preload("res://sound/rush.ogg"),
]
const VEHICLE := {
	&"low": preload("res://sound/engine_low.wav"),
	&"load": preload("res://sound/engine_load.wav"),
	&"road": preload("res://sound/road.wav"),
	&"gravel": preload("res://sound/gravel.wav"),
	&"tire": preload("res://sound/tire.wav"),
	&"jet": preload("res://sound/jet.wav"),
}
const CUES := {
	&"countdown": preload("res://sound/countdown.wav"),
	&"go": preload("res://sound/go.wav"),
	&"lap": preload("res://sound/lap.wav"),
	&"final_lap": preload("res://sound/final_lap.wav"),
	&"finish": preload("res://sound/finish.wav"),
	&"pickup": preload("res://sound/pickup.wav"),
	&"turbo": preload("res://sound/boost.wav"),
	&"boost": preload("res://sound/boost.wav"),
	&"grip": preload("res://sound/grip.wav"),
	&"slipstream": preload("res://sound/slipstream.wav"),
	&"recover": preload("res://sound/recover.wav"),
	&"menu_move": preload("res://sound/menu_move.wav"),
	&"menu_confirm": preload("res://sound/menu_confirm.wav"),
	&"pause": preload("res://sound/pause.wav"),
	&"resume": preload("res://sound/resume.wav"),
	&"coin": preload("res://sound/items/coin.wav"),
	&"trick": preload("res://sound/items/trick.wav"),
	&"item_warning": preload("res://sound/items/warning.wav"),
}
const ITEM_USES := {
	ItemRole.BOOST: preload("res://sound/boost.wav"),
	ItemRole.BOOST_RELAY: preload("res://sound/items/boost_relay.wav"),
	ItemRole.SLIPSTREAM: preload("res://sound/slipstream.wav"),
	ItemRole.GRIP: preload("res://sound/grip.wav"),
	ItemRole.TRAP: preload("res://sound/items/drop.wav"),
	ItemRole.RICOCHET: preload("res://sound/items/shell.wav"),
	ItemRole.SEEKER: preload("res://sound/items/seeker.wav"),
	ItemRole.LEADER_SEEKER: preload("res://sound/items/spiny.wav"),
	ItemRole.BLAST: preload("res://sound/items/fuse.wav"),
	ItemRole.AUTOPILOT: preload("res://sound/items/rocket.wav"),
	ItemRole.OBSCURE: preload("res://sound/items/ink.wav"),
	ItemRole.GLOBAL_SLOW: preload("res://sound/items/lightning.wav"),
	ItemRole.IMMUNITY: preload("res://sound/items/star.wav"),
	ItemRole.RAPID_FIRE: preload("res://sound/items/fire.wav"),
	ItemRole.RETURN_THROW: preload("res://sound/items/boomerang.wav"),
	ItemRole.BITE: preload("res://sound/items/snap.wav"),
	ItemRole.SWEEP: preload("res://sound/items/horn.wav"),
	ItemRole.KIT: preload("res://sound/items/kit.wav"),
	ItemRole.TOKEN: CUES[&"coin"],
	ItemRole.STEAL: preload("res://sound/items/ghost.wav"),
	ItemRole.HOP: preload("res://sound/items/hop.wav"),
}
const ITEM_IMPACTS := {
	ItemKind.STRAIGHT: preload("res://sound/items/scorch.wav"),
	ItemKind.LEADER_SEEKER: preload("res://sound/items/blast.wav"),
	ItemKind.TRAP: preload("res://sound/items/slip.wav"),
	ItemKind.TIMED_BLAST: preload("res://sound/items/blast.wav"),
	ItemKind.RADIUS_SWEEP: preload("res://sound/items/horn.wav"),
}
const ITEM_IMPACT := preload("res://sound/items/impact.wav")
const ITEM_GUARD := preload("res://sound/items/guard.wav")
const CONTACTS := [
	preload("res://sound/contact_0.wav"),
	preload("res://sound/contact_1.wav"),
	preload("res://sound/contact_2.wav"),
]
const SCENE_MIXES := {
	&"menu": Vector3(-3, -14, -38),
	&"grid": Vector3(-6, -17, -32),
	&"race": Vector3(-4, -5, -17),
	&"final_lap": Vector3(-2, 0, 1),
	&"paused": Vector3(-13, -28, -40),
	&"results": Vector3(-5, -18, -23),
}
const CUE_LEVELS := {
	&"countdown": -13.0, &"go": -10.0, &"finish": -10.0,
	&"lap": -16.0, &"final_lap": -12.0, &"pickup": -18.0, &"grip": -17.0, &"slipstream": -15.0,
	&"boost": -15.0, &"turbo": -15.0, &"recover": -17.0,
	&"menu_move": -23.0, &"menu_confirm": -18.0, &"pause": -19.0, &"resume": -19.0,
	&"coin": -15.0, &"trick": -13.5, &"item_warning": -11.0,
}


class VehicleVoice:
	var low: AudioStreamPlayer2D
	var load: AudioStreamPlayer2D
	var surface: AudioStreamPlayer2D
	var gain := SILENT
	var pan := 0.0
	var speed := 0.0
	var throttle := 0.0
	var last_speed := 0.0
	var gear := 0
	var shift := 0.0
	var applied_load := 0.0
	var boosting := false
	var texture: StringName = &"road"
	var playing_texture: StringName = &"road"
	var texture_mix := 0.0
	var tire_feedback := Vector4(0.0, 0.0, 1.0, 0.0)
	var drifting := false
	var landing := false


var music_enabled := true
@onready var _music := AudioStreamPlayer.new()
var _score := AudioStreamSynchronized.new()
var _landing_sound: AudioStreamWAV
var _scene: StringName = &"menu"
var _final_lap_score := false
var _duck := 0.0
var _speed := 0.0
var _mix := Vector3(-3, -14, -38)
var _voices: Array[VehicleVoice] = []
var _cue_players: Array[AudioStreamPlayer] = []
var _positioned_players: Array[AudioStreamPlayer2D] = []
var _cue_index := 0
var _positioned_index := 0
var _contact_index := 0
var _last_contact := -1.0
var _last_boost := -1.0
var _last_menu_cue := -1.0
var _item_variant := 0
var _focused_button: Button
var _time := 0.0
var _listener_positions := PackedVector3Array()
var _listener_rights := PackedVector3Array()
var _listener_ids := PackedInt32Array()


func _ready() -> void:
	_landing_sound = _build_landing_sound()
	_score.stream_count = SCORE.size()
	for i in SCORE.size():
		SCORE[i].loop = true
		_score.set_sync_stream(i, SCORE[i])
		_score.set_sync_stream_volume(i, _mix[i])
	_music.stream = _score
	_music.volume_db = SILENT
	add_child(_music)
	_music.play()

	for stream: AudioStreamWAV in VEHICLE.values():
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	for i in MAX_KARTS:
		var voice := VehicleVoice.new()
		voice.low = _new_positional_player()
		voice.load = _new_positional_player()
		voice.surface = _new_positional_player()
		voice.low.stream = VEHICLE[&"low"]
		voice.load.stream = VEHICLE[&"load"]
		voice.surface.stream = VEHICLE[&"road"]
		_voices.append(voice)

	for i in MAX_CUES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_cue_players.append(player)
		_positioned_players.append(_new_positional_player())

	get_viewport().gui_focus_changed.connect(_on_menu_focus_changed)
	get_tree().node_added.connect(_on_interface_node_added)


func _on_interface_node_added(node: Node) -> void:
	if node is Button and node.get_viewport() == get_viewport():
		node.pressed.connect(_on_menu_pressed)


func _on_menu_pressed() -> void:
	_last_menu_cue = _time
	cue(&"menu_confirm")


func _on_menu_focus_changed(control: Control) -> void:
	var button := control as Button
	var continued := is_instance_valid(_focused_button) and _focused_button.is_visible_in_tree()
	if button == null or button.disabled:
		_focused_button = null
		return
	var changed := button != _focused_button
	_focused_button = button
	if changed and continued and _time - _last_menu_cue >= 0.14:
		_last_menu_cue = _time
		cue(&"menu_move")


func _new_positional_player() -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.attenuation = 0.0
	player.max_distance = 10000.0
	player.panning_strength = 1.65
	player.volume_db = SILENT
	add_child(player)
	return player


func _build_landing_sound() -> AudioStreamWAV:
	const RATE := 22050
	var frame_count := roundi(RATE * 0.20)
	var samples := PackedByteArray()
	samples.resize(frame_count * 2)
	for i in frame_count:
		var time := float(i) / RATE
		# The tire compresses first, then the chassis gives a short, higher rebound.
		var attack := minf(time * 480.0, 1.0)
		var thump := sin(TAU * (47.0 * time + 1.1 * (1.0 - exp(-32.0 * time)))) * exp(-29.0 * time)
		var rattle := sin(TAU * 144.0 * time) * exp(-45.0 * time)
		var sample := attack * (0.65 * thump + 0.15 * rattle)
		samples.encode_s16(i * 2, roundi(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = samples
	return stream


func music_scene(scene: StringName) -> void:
	if not SCENE_MIXES.has(scene):
		return
	# A shared score keeps its tempo when either split-screen driver reaches the final lap.
	if scene == &"race" and _final_lap_score:
		scene = &"final_lap"
	_scene = scene
	if scene != &"paused":
		_final_lap_score = scene == &"final_lap"


func engine(speed: float, active: bool) -> void:
	# The original two-argument entry point remains available for simple callers.
	if _voices.is_empty():
		return
	_speed = absf(speed) if active else 0.0
	if active:
		var voice := _voices[0]
		voice.speed = _speed
		voice.throttle = clampf(_speed / 18.0, 0.0, 1.0)
		voice.gain = 0.0
		voice.pan = 0.0
		voice.texture = &"road"
		voice.tire_feedback = Vector4(0.0, 0.0, 1.0, 0.0)
		return
	for voice in _voices:
		voice.gain = SILENT
		voice.throttle = 0.0
	_listener_positions.clear()
	_listener_rights.clear()
	_listener_ids.clear()


func drive(karts: Array, listeners: Array, loads: Array = []) -> void:
	_listener_positions.clear()
	_listener_rights.clear()
	_listener_ids.clear()
	for index: int in listeners:
		if index < 0 or index >= karts.size():
			continue
		var kart = karts[index]
		_listener_positions.append(kart.position)
		_listener_rights.append(Vector3(-cos(kart.heading), 0.0, sin(kart.heading)))
		_listener_ids.append(index)
	if _listener_ids.is_empty():
		engine(0.0, false)
		return
	_speed = 0.0
	var listener_count := _listener_ids.size()
	for i in _voices.size():
		var voice := _voices[i]
		if i >= karts.size() or karts[i].finished:
			voice.gain = SILENT
			voice.boosting = false
			voice.landing = false
			continue
		var kart = karts[i]
		var listener := _listener_ids.find(i)
		var placement := _spatial_mix(kart.position) if listener < 0 else Vector2(
			_split_pan(listener),
			-3.0 if listener_count > 1 else 0.0
		)
		voice.pan = placement.x
		voice.gain = placement.y
		voice.speed = absf(kart.speed)
		var estimated_load := clampf((voice.speed - voice.last_speed) * 8.0 + voice.speed * 0.027, 0.0, 1.0)
		voice.throttle = clampf(float(loads[i]), 0.0, 1.0) if i < loads.size() and loads[i] != null else estimated_load
		voice.last_speed = voice.speed
		var boosting: bool = kart.boost_time > 0.0
		var tires: Vector4 = kart.tire_feedback()
		var tire_gate := 0.69 if voice.texture == &"tire" else 0.86
		var shoulder_gate := 0.14 if voice.texture == &"gravel" else 0.28
		voice.tire_feedback = tires
		voice.drifting = kart.drifting
		voice.texture = &"road"
		if boosting:
			voice.texture = &"jet"
			voice.throttle = 1.0
		elif tires.z > 0.0 and kart.drifting:
			voice.texture = &"tire"
		elif tires.z > 0.0 and tires.y > shoulder_gate:
			voice.texture = &"gravel"
		elif tires.z > 0.0 and tires.x > tire_gate:
			voice.texture = &"tire"
		if boosting and not voice.boosting and voice.gain > -33.0 and _time - _last_boost >= 0.08:
			_last_boost = _time
			_play_positioned(CUES[&"boost"], voice.pan, -13.0 + voice.gain, 1.05 - i * 0.018)
		voice.boosting = boosting
		if tires.w > 0.0 and not voice.landing and voice.gain > -32.0:
			var landing_gain := voice.gain - 17.0 + linear_to_db(tires.w)
			_play_positioned(_landing_sound, voice.pan, landing_gain, lerpf(1.11, 0.83, tires.w))
		voice.landing = tires.w > 0.0
		if listener >= 0:
			_speed += voice.speed / listener_count


func _split_pan(listener: int) -> float:
	if _listener_ids.size() <= 1:
		return 0.0
	return lerpf(-0.37, 0.37, float(listener) / float(_listener_ids.size() - 1))


func _spatial_mix(point: Vector3) -> Vector2:
	var closest := INF
	var pan := 0.0
	for i in _listener_positions.size():
		var offset := point - _listener_positions[i]
		offset.y = 0.0
		var distance := offset.length()
		if distance < closest:
			closest = distance
			var lateral := offset.dot(_listener_rights[i])
			pan = clampf(_split_pan(i) + lateral / maxf(6.0, distance) * 0.58, -0.87, 0.87)
	var gain := -9.0 - 24.0 * log(1.0 + closest * 0.14) / log(10.0)
	if closest > 33.0:
		gain -= (closest - 33.0) * 2.7
	return Vector2(pan, maxf(SILENT, gain))


func cue(event: Variant, strength: float = 1.0) -> void:
	var key: StringName = LEGACY_CUES.get(event, &"") if event is int else StringName(event)
	if key == &"contact":
		_play_cue(_next_contact(), -19.0 + linear_to_db(clampf(strength, 0.08, 1.0)))
		return
	if not CUES.has(key):
		return
	# The moving kart already supplies the Turbo sound in its world position.
	if key == &"turbo" and _time - _last_boost < 0.12:
		return
	if key in [&"turbo", &"boost", &"slipstream"]:
		_last_boost = _time
	_play_cue(CUES[key], float(CUE_LEVELS[key]) + linear_to_db(clampf(strength, 0.08, 1.0)))
	if key in [&"go", &"finish", &"final_lap"]:
		_duck = 6.0
	elif key == &"item_warning":
		_duck = maxf(_duck, 2.0)


func item_ready(item: String) -> void:
	if not item.is_empty():
		cue(&"pickup")


func item_used(item: String, point: Vector3, local: bool) -> void:
	var role := ItemCatalog.get_role(item)
	var stream: AudioStream = ITEM_USES.get(role)
	if stream == null:
		return
	if role == ItemRole.BOOST:
		# A moving kart can register the same boost when the engine mix updates next.
		if _time - _last_boost < 0.12:
			return
		_last_boost = _time
	_play_item(stream, point, local, -12.0)


func item_impact(kind: int, point: Vector3, local: bool) -> void:
	var stream: AudioStream = ITEM_GUARD if kind == -2 else ITEM_IMPACTS.get(kind, ITEM_IMPACT)
	_play_item(stream, point, local, -10.0 if kind in [ItemKind.LEADER_SEEKER, ItemKind.TIMED_BLAST] else -13.0)


func _play_item(stream: AudioStream, point: Vector3, local: bool, level: float) -> void:
	var placement := _spatial_mix(point)
	if not local and placement.y <= -34.0:
		return
	# Reserve distance attenuation for rivals and keep the local driver's cues audible.
	var gain := -3.0 if _listener_ids.size() > 1 else 0.0
	if not local:
		gain = placement.y + 3.0
	var variation := 0.97 + _item_variant * 0.028
	_item_variant = (_item_variant + 1) % 3
	_play_positioned(stream, placement.x, level + gain, variation)


func contact(point: Vector3, strength: float) -> void:
	if _time - _last_contact < 0.105 or strength <= 0.0:
		return
	var placement := _spatial_mix(point)
	if placement.y < -42.0:
		return
	_last_contact = _time
	var severity := clampf(strength, 0.0, 1.0)
	var gain := placement.y - 7.0 + linear_to_db(lerpf(0.38, 1.0, severity))
	_play_positioned(_next_contact(), placement.x, gain, lerpf(1.13, 0.87, severity))


func _next_contact() -> AudioStream:
	var sample: AudioStream = CONTACTS[_contact_index]
	_contact_index = (_contact_index + 1) % CONTACTS.size()
	return sample


func _play_cue(stream: AudioStream, level: float) -> void:
	var player := _cue_players[_cue_index]
	_cue_index = (_cue_index + 1) % _cue_players.size()
	player.stream = stream
	player.volume_db = level
	player.play()


func _play_positioned(stream: AudioStream, pan: float, level: float, pitch: float = 1.0) -> void:
	if level < -60.0:
		return
	var player := _positioned_players[_positioned_index]
	_positioned_index = (_positioned_index + 1) % _positioned_players.size()
	player.stream = stream
	player.volume_db = level
	player.pitch_scale = pitch
	player.position = _position_for_pan(pan)
	player.play()


func _position_for_pan(pan: float) -> Vector2:
	var rect := get_viewport().get_visible_rect()
	return rect.get_center() + Vector2(pan * rect.size.x * 0.43, 0.0)


func _process(delta: float) -> void:
	_time += delta
	_update_music(delta)
	for i in _voices.size():
		_update_vehicle(_voices[i], i, delta)


func _update_music(delta: float) -> void:
	var destination: Vector3 = SCENE_MIXES[_scene]
	if _scene == &"race":
		destination.y += clampf(_speed / 24.0, 0.0, 1.0) * 3.0
		destination.z += clampf((_speed - 7.0) / 22.0, 0.0, 1.0) * 6.0
	_mix = _mix.lerp(destination, 1.0 - exp(-2.1 * delta))
	for i in SCORE.size():
		_score.set_sync_stream_volume(i, _mix[i])
	_duck = move_toward(_duck, 0.0, 7.5 * delta)
	_music.volume_db = lerpf(_music.volume_db, -1.0 - _duck if music_enabled else SILENT, 1.0 - exp(-11.0 * delta))
	var tempo := FINAL_LAP_RATE if _final_lap_score else 1.0
	_music.pitch_scale = move_toward(_music.pitch_scale, tempo, 0.25 * delta)
	if music_enabled and not _music.playing:
		_music.play()
	elif not music_enabled and _music.volume_db < -69.0:
		_music.stream_paused = true
	if music_enabled and _music.stream_paused:
		_music.stream_paused = false


func _update_vehicle(voice: VehicleVoice, index: int, delta: float) -> void:
	var smoothing := 1.0 - exp(-9.0 * delta)
	voice.applied_load = lerpf(voice.applied_load, voice.throttle, smoothing)
	voice.shift = move_toward(voice.shift, 0.0, delta * 4.0)
	var upward := 8.0 + voice.gear * 7.0
	var downward := 6.6 + (voice.gear - 1) * 7.0
	if voice.speed > upward and voice.gear < 3:
		voice.gear += 1
		voice.shift = 1.0
	elif voice.speed < downward and voice.gear > 0:
		voice.gear -= 1
	var speed_in_gear := maxf(0.0, voice.speed - voice.gear * 6.5)
	var rpm := (0.78 + speed_in_gear * 0.081 + voice.gear * 0.33 + voice.applied_load * 0.13)
	rpm *= (1.0 + index * 0.028) * (1.0 - voice.shift * 0.108)
	var pan_position := _position_for_pan(voice.pan)
	voice.low.position = pan_position
	voice.load.position = pan_position
	voice.surface.position = pan_position
	_update_loop(voice.low, voice.gain - 25.0 + voice.applied_load * 5.0, rpm, smoothing)
	_update_loop(voice.load, voice.gain - 40.0 + voice.applied_load * 17.0, rpm, smoothing)
	if voice.texture != voice.playing_texture:
		voice.texture_mix = move_toward(voice.texture_mix, 0.0, delta * 15.0)
		if voice.texture_mix <= 0.0:
			voice.surface.stop()
			voice.surface.volume_db = SILENT
			voice.surface.stream = VEHICLE[voice.texture]
			voice.playing_texture = voice.texture
	else:
		voice.texture_mix = move_toward(voice.texture_mix, 1.0, delta * 7.0)
	var texture_level := -43.0
	var texture_pitch := 0.79 + voice.speed * 0.019
	var tire_load := voice.tire_feedback.x
	var shoulder_load := voice.tire_feedback.y
	match voice.playing_texture:
		&"road": texture_level += tire_load * 10.0
		&"tire":
			texture_level = -18.0 if voice.drifting else lerpf(-36.0, -29.0, tire_load)
			texture_pitch += tire_load * 0.13
		&"gravel":
			texture_level = lerpf(-42.0, -27.0, shoulder_load)
			texture_pitch -= 0.12
		&"jet": texture_level = -21.0
	var tire_speed := clampf((voice.speed - 1.0) / 20.0, 0.001, 1.0)
	texture_level += linear_to_db(maxf(0.001, tire_speed * voice.texture_mix))
	if voice.tire_feedback.z == 0.0 and voice.playing_texture != &"jet":
		texture_level -= 20.0
	_update_loop(voice.surface, texture_level + voice.gain, texture_pitch, smoothing)


func _update_loop(player: AudioStreamPlayer2D, level: float, pitch: float, weight: float) -> void:
	player.volume_db = lerpf(player.volume_db, maxf(SILENT, level), weight)
	player.pitch_scale = lerpf(player.pitch_scale, pitch, weight)
	if level > -61.0 and not player.playing:
		player.play()
	elif level <= -61.0 and player.volume_db < -64.0 and player.playing:
		player.stop()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		music_enabled = not music_enabled
