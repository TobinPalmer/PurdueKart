extends SceneTree
## Screen-edge speed lines. A burning boost holds them at opacity 0.45 x at least 0.7
## whatever the lens kick, their opacity follows the strength linearly, they fade to
## nothing within 0.25 s of the boost ending, and the rear view clears them at once.

const SpeedLines := preload("res://racing/speed_lines.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _amount(lines: SpeedLines) -> float:
	return float((lines.material as ShaderMaterial).get_shader_parameter(&"amount")) if lines.visible else 0.0


func _run() -> void:
	var lines := SpeedLines.new()
	root.add_child(lines)
	_check(is_equal_approx(SpeedLines.OPACITY, 0.45), "Speed lines peak at opacity 0.45 (%.2f)" % SpeedLines.OPACITY)
	lines.set_strength(0.1, true, STEP)
	_check(lines.visible and is_equal_approx(_amount(lines), 0.7 * 0.45),
		"A boost with a small lens kick still shows the lines at 0.7 strength (%.3f)" % _amount(lines))
	lines.set_strength(1.0, true, STEP)
	_check(is_equal_approx(_amount(lines), 0.45), "A full kick shows the lines at 0.45 (%.3f)" % _amount(lines))
	lines.set_strength(0.85, true, STEP)
	_check(is_equal_approx(_amount(lines), 0.85 * 0.45),
		"Opacity follows the strength without squaring (%.3f)" % _amount(lines))
	# Once the boost ends the lines fade from where they were, however slowly the kick relaxes.
	var fading := PackedFloat32Array()
	for frame in 20:
		lines.set_strength(0.8, false, STEP)
		fading.append(_amount(lines))
	_check(is_equal_approx(fading[5], 0.85 * 0.6 * 0.45),
		"0.1 s after the boost the lines have faded linearly to 60%% (%.3f)" % fading[5])
	_check(fading[13] > 0.0 and fading[14] == 0.0 and not lines.visible,
		"The lines are gone 0.25 s after the boost (%.3f at 0.233 s, %.3f at 0.25 s)" % [fading[13], fading[14]])
	lines.set_strength(1.0, true, STEP)
	lines.set_strength(0.0, false, INF)
	_check(not lines.visible, "The rear view and the finish clear the lines at once")
	lines.set_strength(0.0, false, STEP)
	_check(not lines.visible, "Cleared lines stay clear")
	lines.free()
	await process_frame
	quit(int(_failures > 0))
