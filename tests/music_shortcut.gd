extends SceneTree

func _initialize() -> void:
	call_deferred("run")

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
	if not editing_ok:
		push_error("Typing a hostname must preserve music playback")
	if not shortcut_ok:
		push_error("M must toggle music outside the address field")
	address.queue_free()
	audio.queue_free()
	await create_timer(0.4).timeout
	quit(0 if editing_ok and shortcut_ok else 1)
