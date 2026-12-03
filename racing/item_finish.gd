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
