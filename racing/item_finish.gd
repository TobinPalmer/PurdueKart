extends RefCounted
## Lights and reflections still respond to the underlying enamel in Retro Arcade.

const SHADER := preload("res://racing/item_finish.gdshader")


static func make(tint: Color, metal: float, roughness: float, glow := Color.BLACK,
		energy := 0.0, vertex_ink := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"metal", metal)
	material.set_shader_parameter(&"roughness", roughness)
	material.set_shader_parameter(&"glow_ink", glow)
	material.set_shader_parameter(&"glow_energy", energy)
	material.set_shader_parameter(&"vertex_ink", vertex_ink)
	return material


## Authored item props carry colour in vertex RGB and their finish in vertex alpha. Props that must read at a
## glance glow at least `self_light` of their own colour.
static func make_props(rim := 0.3, self_light := 0.0) -> ShaderMaterial:
	var material := make(Color.WHITE, 0.0, 0.45, Color.BLACK, 0.0, true)
	material.set_shader_parameter(&"vertex_finish", true)
	material.set_shader_parameter(&"rim_light", rim)
	material.set_shader_parameter(&"self_light", self_light)
	return material
