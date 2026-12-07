extends SceneTree

func _initialize() -> void:
	call_deferred("run")

# The score eases its tempo toward the target, so it lands near the rate rather than on it.
func near_rate(actual: float, expected: float) -> bool:
	return absf(actual - expected) < 0.005

func press_m() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_M
	event.unicode = "m".unicode_at(0)
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func run() -> void:
	var audio := preload("res://audio.gd").new()
	root.add_child(audio)
	var address := LineEdit.new()
	root.add_child(address)
	address.grab_focus()
	press_m()
	var editing_ok := address.text == "m" and audio.music_enabled
	address.release_focus()
	press_m()
	var shortcut_ok := not audio.music_enabled
	press_m()
	audio.music_scene(&"race")
	await create_timer(0.3).timeout
	var playback := audio._music.get_playback_position()
	audio.music_scene(&"final_lap")
	await create_timer(0.65).timeout
	var final_lap_ok := near_rate(audio._music.pitch_scale, audio.FINAL_LAP_RATE) \
		and audio._music.get_playback_position() > playback
	audio.music_scene(&"paused")
	await create_timer(0.15).timeout
	var pause_ok := near_rate(audio._music.pitch_scale, audio.FINAL_LAP_RATE)
	audio.music_scene(&"grid")
	await create_timer(0.65).timeout
	var reset_ok := near_rate(audio._music.pitch_scale, 1.0)
	if not editing_ok:
		push_error("Typing a hostname must preserve music playback")
	if not shortcut_ok:
		push_error("M must toggle music outside the address field")
	if not final_lap_ok or not pause_ok or not reset_ok:
		push_error("The final lap must accelerate the playing score, preserve tempo on pause, and reset on a new grid")
	address.queue_free()
	audio.queue_free()
	await create_timer(0.4).timeout
	quit(0 if editing_ok and shortcut_ok and final_lap_ok and pause_ok and reset_ok else 1)
