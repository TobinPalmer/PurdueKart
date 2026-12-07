extends CPUParticles3D
## Gold sparkles that twinkle round a kart under the Safety Flag, about twenty a second. Each is a four-point star
## 0.25 m across that opens white and closes gold within 0.3 s, somewhere in the box round the kart and driver.
## They ride along with the kart.

const GLINT_SHADER := preload("res://racing/item_glint.gdshader")
const RATE := 20.0
const LIFE := 0.3
const SIZE := 0.25

static var _quad: QuadMesh
static var _fade: Gradient


## Fills the box round the visible `parts` (MeshInstance3D) under `body`, the node the sparkles are added to.
func _init(body: Node3D, parts: Array) -> void:
	name = "StarSparkles"
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE * SIZE
		var material := ShaderMaterial.new()
		material.shader = GLINT_SHADER
		# A sparkle opens and closes over its whole life. It is drawn far enough toward the camera to show even
		# when it starts inside the bodywork.
		material.set_shader_parameter(&"open", 1.0)
		material.set_shader_parameter(&"lift", 0.6)
		_quad.material = material
		_fade = Gradient.new()
		# Particle colours reach the shader as they are, so the gold is given in linear light.
		_fade.colors = PackedColorArray([Color.WHITE, Color("#ffe34d").srgb_to_linear()])
	mesh = _quad
	color_ramp = _fade
	amount = roundi(RATE * LIFE)
	lifetime = LIFE
	# Sparkles come at uneven moments rather than on a beat.
	randomness = 0.5
	local_coords = true
	var bounds := _bounds(body, parts)
	position = bounds.get_center()
	emission_shape = EMISSION_SHAPE_BOX
	emission_box_extents = bounds.size * 0.5
	direction = Vector3.UP
	spread = 180.0
	initial_velocity_min = 0.2
	initial_velocity_max = 0.6
	gravity = Vector3.ZERO
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader draws each sparkle nearer the camera than the particle.
	extra_cull_margin = 0.6
	emitting = false


## The box round the shown `parts` under `body`, in `body`'s space.
static func _bounds(body: Node3D, parts: Array) -> AABB:
	var bounds := AABB()
	var first := true
	for part: MeshInstance3D in parts:
		if not body.is_ancestor_of(part):
			continue
		var into_body := part.transform
		var shown := part.visible
		var node := part.get_parent() as Node3D
		while node != null and node != body:
			into_body = node.transform * into_body
			shown = shown and node.visible
			node = node.get_parent() as Node3D
		if shown:
			var box := into_body * part.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
	return bounds
