extends ColorRect
## Speed lines over one race view: thin white streaks race out along the edges while
## a boost burns, leaving the centre third clear. Each view's own canvas draws
## them over its 3D scene and under the HUD, so every split pane gets its own.

const SHADER := preload("res://racing/speed_lines.gdshader")
## Peak opacity of a streak.
const OPACITY := 0.45
## A burning boost holds the streaks at least this strong.
const BOOST_FLOOR := 0.7
## Seconds the streaks take to clear once the boost ends.
const FADE_TIME := 0.25

var _level := 0.0
var _fade := 0.0


func _init() -> void:
	name = "SpeedLines"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shading := ShaderMaterial.new()
	shading.shader = SHADER
	material = shading
	visible = false


## Show the streaks for a lens kick strength from 0 to 1. While [param boosting] they
## hold at least BOOST_FLOOR. After the boost they fade linearly from their last
## strength to nothing over FADE_TIME, [param dt] being the frame time. An infinite
## [param dt] clears them at once.
func set_strength(strength: float, boosting := false, dt := INF) -> void:
	if boosting:
		_level = maxf(clampf(strength, 0.0, 1.0), BOOST_FLOOR)
		_fade = 1.0
	else:
		_fade = maxf(0.0, _fade - dt / FADE_TIME)
	var weight := _level * _fade
	visible = weight > 0.02
	if not visible:
		return
	var view := get_viewport_rect().size
	position = Vector2.ZERO
	size = view
	var shading := material as ShaderMaterial
	shading.set_shader_parameter(&"amount", weight * OPACITY)
	shading.set_shader_parameter(&"aspect", view.x / maxf(view.y, 1.0))
