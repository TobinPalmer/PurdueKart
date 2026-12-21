extends Node
## Adaptive score and a screen-relative mix for the local and nearby karts.

const SILENT := -72.0
const MAX_KARTS := 6
const MAX_CUES := 12
const VehicleAudio := preload("res://racing/vehicle_audio.gd")
const Kart := preload("res://racing/kart.gd")
const FINAL_LAP_RATE := 1.12
const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemRole := ItemCatalog.Role
const ItemField := preload("res://racing/item_field.gd")
const ItemKind := ItemField.Kind
## The HUD item slot, whose roulette the reel sound follows.
const ItemRing := preload("res://ui/race_hud.gd").ItemRing
## The reel's tick loop drops in pitch for its second pass as the roulette slows.
const ROULETTE_SLOWDOWN := 0.88
const LEGACY_CUES := {
	440: &"countdown", 660: &"turbo", 784: &"lap",
	880: &"go", 990: &"pickup", 1047: &"finish",
}
const SCORE := [
	preload("res://sound/score.ogg"),
	preload("res://sound/drive.ogg"),
	preload("res://sound/rush.ogg"),
]
const RETRO_SCORE := [
	preload("res://sound/retro/score.ogg"),
	preload("res://sound/retro/drive.ogg"),
	preload("res://sound/retro/rush.ogg"),
]
const RETRO_CUES := {
	&"menu_move": preload("res://sound/retro/move.wav"),
	&"menu_confirm": preload("res://sound/retro/confirm.wav"),
	&"menu_back": preload("res://sound/retro/back.wav"),
	&"countdown": preload("res://sound/retro/countdown.wav"),
	&"go": preload("res://sound/retro/go.wav"),
	&"lap": preload("res://sound/retro/lap.wav"),
	&"final_lap": preload("res://sound/retro/last_lap.wav"),
	&"finish": preload("res://sound/retro/finish.wav"),
	&"finish_win": preload("res://sound/retro/win.wav"),
	&"finish_podium": preload("res://sound/retro/podium.wav"),
	&"finish_field": preload("res://sound/retro/field.wav"),
	&"battle_win": preload("res://sound/retro/win.wav"),
	&"pickup": preload("res://sound/retro/item.wav"),
	&"item_ready": preload("res://sound/retro/item.wav"),
	&"coin": preload("res://sound/retro/coin.wav"),
}
const VEHICLE := {
	&"low": preload("res://sound/engine_low.wav"),
	&"load": preload("res://sound/engine_load.wav"),
	&"road": preload("res://sound/road.wav"),
	&"gravel": preload("res://sound/gravel.wav"),
	&"tire": preload("res://sound/tire.wav"),
	&"jet": preload("res://sound/jet.wav"),
}
const CUES := {
	&"roulette": preload("res://sound/race/roulette.wav"),
	&"item_ready": preload("res://sound/race/item_ready.wav"),
	&"drift_ready": preload("res://sound/race/drift_ready.wav"),
	&"drift_full": preload("res://sound/race/drift_full.wav"),
	&"drift_max": preload("res://sound/race/drift_max.wav"),
	&"drift_release": preload("res://sound/race/drift_release.wav"),
	&"boost_pad": preload("res://sound/race/boost_pad.wav"),
	&"takeoff": preload("res://sound/race/takeoff.wav"),
	&"glider_open": preload("res://sound/race/glider_open.wav"),
	&"hard_landing": preload("res://sound/race/hard_landing.wav"),
	&"hard_landing_alt": preload("res://sound/race/hard_landing_alt.wav"),
	&"offroad": preload("res://sound/race/offroad.wav"),
	&"low_count": preload("res://sound/race/low_count.wav"),
	&"finish_win": preload("res://sound/race/finish_win.wav"),
	&"finish_podium": preload("res://sound/race/finish_podium.wav"),
	&"finish_field": preload("res://sound/race/finish_field.wav"),
	&"wrong_way": preload("res://sound/race/wrong_way.wav"),
	&"battle_hit": preload("res://sound/race/battle_hit.wav"),
	&"battle_hit_alt": preload("res://sound/race/battle_hit_alt.wav"),
	&"battle_win": preload("res://sound/race/battle_win.wav"),
	&"menu_back": preload("res://sound/race/menu_back.wav"),
	&"splash": preload("res://sound/race/splash.wav"),

	&"countdown": preload("res://sound/countdown.wav"),
	&"go": preload("res://sound/go.wav"),
	&"lap": preload("res://sound/lap.wav"),
	&"final_lap": preload("res://sound/race/last_lap.wav"),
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
const LIGHTNING_IMPACT := preload("res://sound/items/lightning.wav")
const ITEM_IMPACT := preload("res://sound/items/impact.wav")
const ITEM_GUARD := preload("res://sound/race/item_block.wav")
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
	&"roulette": -18.0,
	&"item_ready": -13.0,
	&"drift_ready": -19.0,
	&"drift_full": -17.0,
	&"drift_max": -15.0,
	&"drift_release": -13.0,
	&"boost_pad": -12.0,
	&"takeoff": -19.0,
	&"glider_open": -16.0,
	&"hard_landing": -14.0,
	&"hard_landing_alt": -14.0,
	&"offroad": -22.0,
	&"low_count": -13.0,
	&"finish_win": -11.0,
	&"finish_podium": -12.0,
	&"finish_field": -13.0,
	&"wrong_way": -11.0,
	&"battle_hit": -15.0,
	&"battle_hit_alt": -15.0,
	&"battle_win": -11.0,
	&"menu_back": -18.0,
	&"splash": -17.0,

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
	var track_boost_at := -INF
	var texture: StringName = &"road"
	var playing_texture: StringName = &"road"
	var texture_mix := 0.0
	var tire_feedback := Vector4(0.0, 0.0, 1.0, 0.0)
	var drifting := false
	var landing := false
	var airflow: VehicleAudio
	var motor := Vector2(1.0, 0.0)
	var feedback_live := false
	var charge := 0.0
	var airborne := false
	var wet := false
	var gravel := false
	var wrong_way_since := -1.0
	var wrong_way_warned := false


var music_enabled := true
var _retro_soundtrack := false
@onready var _music := AudioStreamPlayer.new()
var _score: AudioStreamSynchronized
var _landing_sound: AudioStreamWAV
@onready var _priority := AudioStreamPlayer.new()
## Per local view: when the item roulette lands and chimes, and when its tick loop
## plays its slower second pass, or -1.
var _ready_at := PackedFloat64Array([-1.0, -1.0])
var _roulette_again := PackedFloat64Array([-1.0, -1.0])
var _roulettes: Array[AudioStreamPlayer] = []
var _battle_second := -1
var _max_drift_charge := INF
var _scene: StringName = &"menu"
var _final_lap_score := false
var _lightning_mix := 0.0
var _local_lightning := 0.0
var _music_bus: StringName
var _music_filter := AudioEffectLowPassFilter.new()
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
	var kart_script: Script = Kart
	_max_drift_charge = float(kart_script.get_script_constant_map().get("MAX_DRIFT_CHARGE", INF))
	_landing_sound = _build_landing_sound()
	add_child(_priority)
	_music_bus = StringName("RaceMusic%d" % get_instance_id())
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, _music_bus)
	_music_filter.cutoff_hz = 20500.0
	AudioServer.add_bus_effect(bus, _music_filter)
	_music.bus = _music_bus
	add_child(_music)
	_load_score()

	for stream: AudioStreamWAV in VEHICLE.values():
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	for i in MAX_KARTS:
		var voice := VehicleVoice.new()
		voice.low = _new_positional_player()
		voice.load = _new_positional_player()
		voice.surface = _new_positional_player()
		voice.airflow = VehicleAudio.new(_new_positional_player())
		voice.low.stream = VEHICLE[&"low"]
		voice.load.stream = VEHICLE[&"load"]
		voice.surface.stream = VEHICLE[&"road"]
		_voices.append(voice)

	for i in MAX_CUES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_cue_players.append(player)
		_positioned_players.append(_new_positional_player())
	for i in _ready_at.size():
		var reel := AudioStreamPlayer.new()
		reel.stream = CUES[&"roulette"]
		add_child(reel)
		_roulettes.append(reel)

	get_viewport().gui_focus_changed.connect(_on_menu_focus_changed)
	get_tree().node_added.connect(_on_interface_node_added)


func _exit_tree() -> void:
	_music.stop()
	_music.stream = null
	var bus := AudioServer.get_bus_index(_music_bus)
	if bus >= 0:
		AudioServer.remove_bus(bus)


func _on_interface_node_added(node: Node) -> void:
	if node is Button and node.get_viewport() == get_viewport():
		# Buttons that close or leave a screen carry MenuKit.BACK_SOUND; the labels cover older buttons.
		var back: bool = node.get_meta(&"menu_back", node.text.to_upper() in ["BACK", "CANCEL", "MAIN MENU",
			"RETURN TO LOBBY"])
		node.pressed.connect(_on_menu_pressed.bind(back))


func _on_menu_pressed(back: bool) -> void:
	_last_menu_cue = _time
	cue(&"menu_back" if back else &"menu_confirm")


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


func set_retro_soundtrack(enabled: bool) -> void:
	if _retro_soundtrack == enabled:
		return
	_retro_soundtrack = enabled
	if is_node_ready():
		_load_score()


func _load_score() -> void:
	var streams := RETRO_SCORE if _retro_soundtrack else SCORE
	_score = AudioStreamSynchronized.new()
	_score.stream_count = streams.size()
	for i in streams.size():
		var stream: AudioStreamOggVorbis = streams[i]
		stream.loop = true
		_score.set_sync_stream(i, stream)
		_score.set_sync_stream_volume(i, _mix[i])
	_music.stop()
	_music.stream_paused = false
	_music.stream = _score
	_music.volume_db = SILENT


func music_scene(scene: StringName) -> void:
	if not SCENE_MIXES.has(scene):
		return
	# A shared score keeps its tempo when either split-screen driver reaches the final lap.
	if scene == &"race" and _final_lap_score:
		scene = &"final_lap"
	if scene in [&"menu", &"grid"]:
		_priority.stop()
	if scene not in [&"race", &"final_lap"]:
		_cancel_roulettes()
		_battle_second = -1
	if scene in [&"grid", &"menu", &"results"]:
		_local_lightning = 0.0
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
		voice.feedback_live = false
		voice.track_boost_at = -INF
		voice.airflow.clear()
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
	_local_lightning = 0.0
	for index in _listener_ids:
		if not karts[index].finished:
			_local_lightning = maxf(_local_lightning, karts[index].lightning_time)
	var listener_count := _listener_ids.size()
	for i in _voices.size():
		var voice := _voices[i]
		if i >= karts.size() or karts[i].finished:
			voice.gain = SILENT
			voice.boosting = false
			voice.landing = false
			voice.feedback_live = false
			voice.airflow.clear()
			continue
		var kart = karts[i]
		var listener := _listener_ids.find(i)
		var placement := _spatial_mix(kart.position) if listener < 0 else Vector2(
			_split_pan(listener),
			_local_mix_gain()
		)
		voice.airflow.sample(kart, listener >= 0)
		voice.motor = VehicleAudio.motor_voicing(kart.get_chassis())
		voice.pan = placement.x
		voice.gain = placement.y
		voice.speed = absf(kart.speed)
		var estimated_load := clampf((voice.speed - voice.last_speed) * 8.0 + voice.speed * 0.027, 0.0, 1.0)
		voice.throttle = clampf(float(loads[i]), 0.0, 1.0) if i < loads.size() and loads[i] != null else estimated_load
		voice.last_speed = voice.speed
		var boosting: bool = kart.boost_time > 0.0 or kart.item_autopilot > 0.0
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
		_drive_feedback(voice, kart, listener >= 0, boosting, tires)
		if listener >= 0:
			_speed += voice.speed / listener_count


func _drive_feedback(voice: VehicleVoice, kart, local: bool, boosting: bool, tires: Vector4) -> void:
	var racing := _scene in [&"race", &"final_lap"]
	var airborne: bool = kart._airborne()
	var wet: bool = kart.has_method("water_depth") and kart.water_depth() > 0.08
	var charge: float = kart.drift_charge
	if racing and voice.feedback_live and voice.gain > -32.0:
		var released := voice.charge >= Kart.MIN_DRIFT_CHARGE and charge == 0.0 and boosting and not voice.boosting
		if released:
			_last_boost = _time
			_vehicle_cue(voice, &"drift_release")
		elif boosting and not voice.boosting and _time - maxf(_last_boost, voice.track_boost_at) >= 0.12:
			_last_boost = _time
			_vehicle_cue(voice, &"boost")
		if local and charge > voice.charge:
			if charge >= _max_drift_charge and voice.charge < _max_drift_charge:
				_vehicle_cue(voice, &"drift_max")
			elif charge >= Kart.FULL_DRIFT_CHARGE and voice.charge < Kart.FULL_DRIFT_CHARGE:
				_vehicle_cue(voice, &"drift_full")
			elif charge >= Kart.MIN_DRIFT_CHARGE and voice.charge < Kart.MIN_DRIFT_CHARGE:
				_vehicle_cue(voice, &"drift_ready")
		if airborne and not voice.airborne:
			_vehicle_cue(voice, &"glider_open" if kart._gliding else &"takeoff")
		if wet and not voice.wet:
			_vehicle_cue(voice, &"splash")
		if tires.w > 0.0 and not voice.landing:
			if tires.w >= 0.68:
				var key := &"hard_landing" if _item_variant % 2 == 0 else &"hard_landing_alt"
				_item_variant += 1
				_vehicle_cue(voice, key)
			else:
				_play_positioned(_landing_sound, voice.pan, voice.gain - 18.0 + linear_to_db(tires.w))
		if voice.texture == &"gravel" and not voice.gravel:
			_vehicle_cue(voice, &"offroad")
	voice.gravel = voice.texture == &"gravel"
	voice.boosting = boosting
	voice.landing = tires.w > 0.0
	voice.airborne = airborne
	voice.wet = wet
	voice.charge = charge
	voice.feedback_live = racing
	_update_wrong_way(voice, kart, local and racing)


func _update_wrong_way(voice: VehicleVoice, kart, enabled: bool) -> void:
	var wrong := false
	if enabled and not kart.battle_mode and voice.speed > 4.0 and kart.get_route_length() > 0.0:
		var alignment := cos(kart.heading - kart._route_heading(kart.progress))
		wrong = alignment * signf(kart.speed) < -0.55
	if not wrong:
		voice.wrong_way_since = -1.0
		voice.wrong_way_warned = false
	elif voice.wrong_way_since < 0.0:
		voice.wrong_way_since = _time
	elif not voice.wrong_way_warned and _time - voice.wrong_way_since > 1.15:
		voice.wrong_way_warned = true
		_vehicle_cue(voice, &"wrong_way")
		_duck = maxf(_duck, 3.0)


func _vehicle_cue(voice: VehicleVoice, key: StringName) -> void:
	_play_positioned(CUES[key], voice.pan, float(CUE_LEVELS[key]) + voice.gain)


func _split_pan(listener: int) -> float:
	if _listener_ids.size() <= 1:
		return 0.0
	if _listener_ids.size() == 4:
		return -0.37 if listener % 2 == 0 else 0.37
	return lerpf(-0.37, 0.37, float(listener) / float(_listener_ids.size() - 1))


func _local_mix_gain() -> float:
	return linear_to_db(1.0 / sqrt(maxi(1, _listener_ids.size())))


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
	var stream: AudioStream = RETRO_CUES.get(key, CUES[key]) if _retro_soundtrack else CUES[key]
	var level := float(CUE_LEVELS[key]) + linear_to_db(clampf(strength, 0.08, 1.0))
	if key in [&"go", &"finish", &"final_lap", &"finish_win", &"finish_podium", &"finish_field", &"battle_win"]:
		_priority.stream = stream
		_priority.volume_db = level
		_priority.play()
		_duck = 6.0
	else:
		_play_cue(stream, level)
	if key == &"item_warning":
		_duck = maxf(_duck, 2.0)


## The roulette ticks while the HUD item slot spins, then chimes as it lands.
func item_ready(item: String, screen := 0) -> void:
	if item.is_empty():
		return
	var view := clampi(screen, 0, _roulettes.size() - 1)
	var reel := _roulettes[view]
	reel.volume_db = float(CUE_LEVELS[&"roulette"])
	reel.pitch_scale = 1.0
	reel.play()
	_roulette_again[view] = _time + reel.stream.get_length()
	_ready_at[view] = _time + ItemRing.SPIN_TIME


## The reserve stepping into the hand while its reel spins lands the reel at once.
func item_landed(screen := 0) -> void:
	var view := clampi(screen, 0, _roulettes.size() - 1)
	if _ready_at[view] >= 0.0:
		_ready_at[view] = _time


func _cancel_roulettes() -> void:
	for view in _roulettes.size():
		_ready_at[view] = -1.0
		_roulette_again[view] = -1.0
		_roulettes[view].stop()


func _update_roulettes() -> void:
	for view in _roulettes.size():
		if _roulette_again[view] >= 0.0 and _time >= _roulette_again[view]:
			_roulette_again[view] = -1.0
			if _ready_at[view] - _time > 0.3:
				_roulettes[view].pitch_scale = ROULETTE_SLOWDOWN
				_roulettes[view].play()
		if _ready_at[view] >= 0.0 and _time >= _ready_at[view]:
			_ready_at[view] = -1.0
			_roulette_again[view] = -1.0
			_roulettes[view].stop()
			cue(&"item_ready")


func track_boost(slot: int, point: Vector3, local: bool) -> void:
	if slot < _voices.size():
		_voices[slot].track_boost_at = _time
	_play_item(CUES[&"boost_pad"], point, local, CUE_LEVELS[&"boost_pad"])


func battle_hit(point: Vector3, local: bool) -> void:
	var key := &"battle_hit" if _item_variant % 2 == 0 else &"battle_hit_alt"
	_play_item(CUES[key], point, local, CUE_LEVELS[key])


func battle_clock(seconds: int) -> void:
	if seconds == _battle_second:
		return
	_battle_second = seconds
	if seconds >= 1 and seconds <= 5:
		cue(&"low_count")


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
	if kind == ItemField.LIGHTNING_HIT:
		if local:
			_play_item(LIGHTNING_IMPACT, point, true, -11.0)
		return
	var stream: AudioStream = ITEM_GUARD if kind == -2 else ITEM_IMPACTS.get(kind, ITEM_IMPACT)
	_play_item(stream, point, local, -10.0 if kind in [ItemKind.LEADER_SEEKER, ItemKind.TIMED_BLAST] else -13.0)


func _play_item(stream: AudioStream, point: Vector3, local: bool, level: float) -> void:
	var placement := _spatial_mix(point)
	if not local and placement.y <= -34.0:
		return
	# Reserve distance attenuation for rivals and keep the local driver's cues audible.
	var gain := _local_mix_gain()
	if not local:
		gain = placement.y + 3.0
	var variation := 0.97 + (_item_variant % 3) * 0.028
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
	_update_roulettes()
	_update_music(delta)
	for i in _voices.size():
		_update_vehicle(_voices[i], i, delta)


func _update_music(delta: float) -> void:
	var destination: Vector3 = SCENE_MIXES[_scene]
	if _scene == &"race":
		destination.y += clampf(_speed / 24.0, 0.0, 1.0) * 3.0
		destination.z += clampf((_speed - 7.0) / 22.0, 0.0, 1.0) * 6.0
	_mix = _mix.lerp(destination, 1.0 - exp(-2.1 * delta))
	for i in _score.stream_count:
		_score.set_sync_stream_volume(i, _mix[i])
	_duck = move_toward(_duck, 0.0, 7.5 * delta)
	_music.volume_db = lerpf(_music.volume_db, -1.0 - _duck if music_enabled else SILENT, 1.0 - exp(-11.0 * delta))
	var tempo := FINAL_LAP_RATE if _final_lap_score else 1.0
	var affected := _scene in [&"race", &"final_lap"] and _local_lightning > 0.0
	var effect_target := smoothstep(0.0, 0.7, _local_lightning) if affected else 0.0
	_lightning_mix = lerpf(_lightning_mix, effect_target, 1.0 - exp(-11.0 * delta))
	var warped := tempo * (1.0 + _lightning_mix * (0.27 + 0.028 * sin(_time * TAU * 5.6)))
	_music.pitch_scale = lerpf(_music.pitch_scale, warped, 1.0 - exp(-10.0 * delta))
	_music_filter.cutoff_hz = lerpf(20500.0, 2300.0, _lightning_mix)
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
	rpm *= voice.motor.x * (1.0 + index * 0.012) * (1.0 - voice.shift * 0.108)
	var pan_position := _position_for_pan(voice.pan)
	voice.low.position = pan_position
	voice.load.position = pan_position
	voice.surface.position = pan_position
	_update_loop(voice.low, voice.gain - 25.0 + voice.applied_load * 5.0 - _duck * 0.3, rpm, smoothing)
	_update_loop(voice.load, voice.gain - 40.0 + voice.applied_load * 17.0 + voice.motor.y - _duck * 0.4, rpm, smoothing)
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
	_update_loop(voice.surface, texture_level + voice.gain - _duck * 0.25, texture_pitch, smoothing)
	voice.airflow.mix(pan_position, voice.gain - _duck * 0.3, delta)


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
