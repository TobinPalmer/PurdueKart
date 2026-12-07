extends Node3D
## A slipstream wake: a few long, pale air strands that slide back around a kart
## tucked in behind a rival, bowing out past its flanks at body height. The strands
## thicken and brighten as the draft charge builds, and the draft boost fires a short
## white whoosh of faster, wider, brighter strands. Each strand is one camera-facing
## ribbon that the shader bends along its streamline, all in a single MultiMesh.

const SHADER := preload("res://racing/slipstream_streak.gdshader")
## Strands in the pool, alternating between the kart's two flanks.
const COUNT := 8
## Segments along each strand ribbon.
const SEGMENTS := 16
## Strands fade in from FRONT and out by BACK, in shell units along the kart.
const FRONT := 2.4
const BACK := -2.8
## Air speed past the kart in shell units per second.
const FLOW := 9.0
## Strand height range above the shell origin, and the range of lateral scales of its streamline.
const HEIGHT := Vector2(0.3, 0.8)
const SPREAD := Vector2(0.92, 1.12)
## Strand length, width and opacity at the first sign of a draft and at a full charge.
const LENGTH := Vector2(1.5, 2.3)
const WIDTH := Vector2(0.016, 0.032)
const OPACITY := Vector2(0.22, 0.5)
## Share of the strands shown at the first sign of a draft. A full charge shows them all.
const SPARSE := 0.4
## The wake fades in over FADE_TIME when a draft starts.
const FADE_TIME := 0.2
## The draft boost's whoosh lasts WHOOSH_TIME. At its start every strand shows at its
## full-charge length, WHOOSH_SPEED times as fast and WHOOSH_WIDTH times as wide, at
## WHOOSH_OPACITY and WHOOSH_GAIN times the brightness. As it fades, the strands puff
## out to WHOOSH_SPREAD times their usual distance from the kart.
const WHOOSH_TIME := 0.4
const WHOOSH_SPEED := 2.2
const WHOOSH_WIDTH := 2.2
const WHOOSH_SPREAD := 1.35
const WHOOSH_OPACITY := 0.85
const WHOOSH_GAIN := 1.6

var _batch: MultiMesh
var _clock := -1.0
var _flow := 0.0
var _presence := 0.0
var _whoosh := 0.0


func _init() -> void:
	name = "SlipstreamWake"
	# A unit ribbon whose y runs across the strand and whose z runs head to tail.
	var ribbon := PlaneMesh.new()
	ribbon.size = Vector2.ONE
	ribbon.orientation = PlaneMesh.FACE_X
	ribbon.subdivide_width = SEGMENTS - 1
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.use_custom_data = true
	_batch.mesh = ribbon
	_batch.instance_count = COUNT
	_batch.visible_instance_count = 0
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"fade_front", FRONT)
	material.set_shader_parameter(&"fade_back", BACK)
	var strands := MultiMeshInstance3D.new()
	strands.multimesh = _batch
	strands.material_override = material
	strands.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves every strand far from its unit ribbon, so cull on the whole wake.
	strands.custom_aabb = AABB(Vector3(-2.0, -0.5, BACK - LENGTH.y * 1.3), Vector3(4.0, 2.0, FRONT - BACK + LENGTH.y * 2.6))
	add_child(strands)
	visible = false


## Advance the wake to the kart's animation clock. amount runs from 0, no draft, to 1,
## a full charge. whoosh starts the draft boost's burst.
func drive(clock: float, amount: float, whoosh := false) -> void:
	var dt := clampf(clock - _clock, 0.0, 0.1) if _clock >= 0.0 else 0.0
	_clock = clock
	_whoosh = WHOOSH_TIME if whoosh else maxf(0.0, _whoosh - dt)
	var burst := _whoosh / WHOOSH_TIME
	visible = amount > 0.0 or burst > 0.0
	if not visible:
		_presence = 0.0
		return
	_presence = minf(1.0, _presence + dt / FADE_TIME) if amount > 0.0 else 0.0
	_flow += dt * FLOW * lerpf(1.0, WHOOSH_SPEED, burst)
	var density := maxf(lerpf(SPARSE, 1.0, amount), burst)
	# The whoosh draws full-charge strands even though the boost has emptied the charge.
	var build := maxf(amount, burst)
	# A draft that fades as its charge drains takes the strands out with it.
	var opacity := maxf(lerpf(OPACITY.x, OPACITY.y, amount) * minf(amount / 0.2, 1.0) * _presence,
		WHOOSH_OPACITY * burst)
	var width := lerpf(WIDTH.x, WIDTH.y, build) * lerpf(1.0, WHOOSH_WIDTH, burst)
	var length := lerpf(LENGTH.x, LENGTH.y, build)
	var gain := lerpf(1.0, WHOOSH_GAIN, burst)
	var puff := lerpf(1.0, WHOOSH_SPREAD, 1.0 - burst) if burst > 0.0 else 1.0
	# A head runs from FRONT until the longest strand has left past BACK.
	var run := FRONT - BACK + LENGTH.y * 1.2
	var shown := 0
	for i in COUNT:
		var travel := _flow / run + float(i) / COUNT
		var cycle := floori(travel)
		# Every pass draws a fresh height, spread, length, wave and place in the density order.
		var seed := hash(Vector2i(i, cycle))
		var order := float(seed & 255) / 255.0
		var fade := clampf((density - order) / 0.1, 0.0, 1.0)
		if fade <= 0.0:
			continue
		var height := lerpf(HEIGHT.x, HEIGHT.y, float((seed >> 8) & 255) / 255.0)
		var spread := lerpf(SPREAD.x, SPREAD.y, float((seed >> 16) & 255) / 255.0) * puff
		var side := -1.0 if i % 2 == 0 else 1.0
		var head := FRONT - (travel - cycle) * run
		_batch.set_instance_transform(shown, Transform3D(Basis(Vector3.RIGHT * side * spread, Vector3.UP,
			Vector3.BACK), Vector3.UP * height))
		_batch.set_instance_color(shown, Color(gain, gain, gain, opacity * fade))
		_batch.set_instance_custom_data(shown, Color(head, length * lerpf(0.8, 1.2, float((seed >> 24) & 127) / 127.0),
			width, float(seed % 628) * 0.01))
		shown += 1
	_batch.visible_instance_count = shown
