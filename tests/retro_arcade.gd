extends SceneTree
## Exercise preset switching in an active race and across a preferences reload.

const Presentation := preload("res://presentation.gd")
const Main := preload("res://main.tscn")
var _settings := "user://retro_arcade_test_%d.cfg" % OS.get_process_id()

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	var game = Main.instantiate()
	game.graphics_path = _settings
	game.records_path = ""
	game.audio.music_enabled = false
	DirAccess.remove_absolute(_settings)
	root.add_child(game)
	await process_frame
	_expect(game.graphics_quality == Presentation.Quality.KYLE, "Keep the fresh-install default")
	game.start_race(0, 2)
	await process_frame
	game.set_graphics_quality(Presentation.Quality.RETRO)
	await process_frame
	_expect(game.graphics_quality == Presentation.Quality.RETRO and game.audio._retro_soundtrack,
		"Select Retro Arcade and its soundtrack while racing")
	_expect(game.cameras.size() == 2, "Retain both local cameras when applying the preset")
	for camera: Camera3D in game.cameras:
		var view := camera.get_viewport() as SubViewport
		var screen := view.get_parent() as SubViewportContainer
		_expect(screen.stretch_shrink >= 2, "Render the world into a smaller pixel grid")
		_expect(screen.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Upscale the pixel view without interpolation")
		_expect(screen.material is ShaderMaterial and screen.material.shader == Presentation.RETRO_SHADER,
			"Apply the retro output shader to each world view")
	var features: Dictionary = game.presentation.get_feature_defaults(Presentation.Quality.RETRO)
	_expect(features.shadows and features.global_illumination and features.reflections and features.glow,
		"Request ray-marched lighting, reflections, and glow in Retro Arcade")
	game.set_graphics_feature("reflections", false)
	var saved := ConfigFile.new()
	_expect(saved.load(_settings) == OK and saved.get_value("graphics", "quality", -1) == Presentation.Quality.RETRO
		and saved.get_value("graphics", "features", {}).get("reflections") == false, "Save retro preset and supported overrides")
	game.set_graphics_quality(Presentation.Quality.HIGH)
	await process_frame
	for camera: Camera3D in game.cameras:
		var screen := camera.get_viewport().get_parent() as SubViewportContainer
		_expect(screen.stretch_shrink == 1 and screen.material == null,
			"Remove the pixel grid and shader when leaving Retro Arcade")
	game.set_graphics_quality(Presentation.Quality.RETRO)
	game.queue_free()
	await process_frame

	var reloaded = Main.instantiate()
	reloaded.graphics_path = _settings
	reloaded.records_path = ""
	reloaded.audio.music_enabled = false
	root.add_child(reloaded)
	_expect(reloaded.graphics_quality == Presentation.Quality.RETRO and reloaded.audio._retro_soundtrack,
		"Restore Retro Arcade and its soundtrack from preferences")
	reloaded.queue_free()
	await create_timer(0.15).timeout
	DirAccess.remove_absolute(_settings)
	if _failures == 0:
		print("Retro Arcade settings and split-screen smoke passed")
	quit(_failures)
