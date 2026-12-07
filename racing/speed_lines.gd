extends ColorRect
## Speed lines over one race view: thin white streaks race out along the edges while
## a boost kicks the lens, leaving the centre third clear. Each view's own canvas draws
## them over its 3D scene and under the HUD, so every split pane gets its own.

const SHADER := preload("res://racing/speed_lines.gdshader")
## Peak opacity of a streak.
const OPACITY := 0.25


func _init() -> void:
	name = "SpeedLines"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shading := ShaderMaterial.new()
	shading.shader = SHADER
	material = shading
	visible = false


## Show the streaks at a strength from 0 to 1. The opacity follows the square of the
## strength, so the streaks clear quickly as the kick relaxes.
func set_strength(strength: float) -> void:
	var weight := clampf(strength, 0.0, 1.0)
	weight *= weight
	visible = weight > 0.02
	if not visible:
		return
	var view := get_viewport_rect().size
	position = Vector2.ZERO
	size = view
	var shading := material as ShaderMaterial
	shading.set_shader_parameter(&"amount", weight * OPACITY)
	shading.set_shader_parameter(&"aspect", view.x / maxf(view.y, 1.0))
