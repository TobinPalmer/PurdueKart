extends CPUParticles3D
## Gold sparkles that stream back off a kart under the Safety Flag, about twenty-four a second. Each is a
## four-point star SIZE across that opens white and closes gold within LIFE, thrown back from the rear corners of
## the box round the kart and driver, so the chase camera sees them trail up to a metre behind. They ride along
## with the kart, so none is left on the road to fly into the camera.

const GLINT_SHADER := preload("res://racing/item_glint.gdshader")
const RATE := 24.0
const LIFE := 0.3
const SIZE := 0.45
## Where the sparkles start up each rear corner, as fractions of the box's height.
const CORNER_HEIGHTS: Array[float] = [0.25, 0.45, 0.65, 0.85]
## How far inside the box the sparkles start, in metres.
const CORNER_INSET := 0.05

static var _quad: QuadMesh
static var _fade: Gradient


## Starts the sparkles at the rear corners of the box round the visible `parts` (MeshInstance3D) under `body`,
## the node the sparkles are added to.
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
	emission_shape = EMISSION_SHAPE_POINTS
	emission_points = _rear_corners(_bounds(body, parts))
	# Back off the kart, whose nose faces +Z, and a little up.
	direction = Vector3(0.0, 0.3, -1.0)
	spread = 25.0
	initial_velocity_min = 1.5
	initial_velocity_max = 3.0
	gravity = Vector3.ZERO
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader draws each sparkle nearer the camera than the particle.
	extra_cull_margin = 0.6
	emitting = false


## Points up both rear corners of `bounds`, CORNER_INSET inside it.
static func _rear_corners(bounds: AABB) -> PackedVector3Array:
	var points := PackedVector3Array()
	var rear := bounds.position.z + CORNER_INSET
	for side: float in [bounds.position.x + CORNER_INSET, bounds.end.x - CORNER_INSET]:
		for height in CORNER_HEIGHTS:
			points.append(Vector3(side, bounds.position.y + bounds.size.y * height, rear))
	return points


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
