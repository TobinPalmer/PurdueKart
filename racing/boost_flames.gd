extends Node3D
## Exhaust flames for every boost. Each pipe gets a white-hot mouth and a run of
## licking tongues that flow back, rise and cool from yellow through orange to a deep orange.
## The flames ignite with a short overshoot, wear the drift tier colour for the
## first moments of a mini-turbo and shrink away when the boost ends. They are camera
## facing quads in one MultiMesh, so they stay cheap and the star swap skips them.

const FLAME_SHADER := preload("res://racing/boost_flame.gdshader")
const OUTER := Color("#ff8a1f")
## The tail cools to a deep orange rather than red, so the whole jet reads orange.
const TAIL := Color("#ff740a")
## Sustained flame length and pipe radius in shell units. A mushroom's flame trails
## about 0.9 kart lengths behind the bumper.
const LENGTH := 2.6
const RADIUS := 0.20
const TONGUES := 8
## Tongue cycles per second along the flame.
const FLOW := 3.4
## Tongues keep a white-hot heart that cools quadratically over this share of the
## flame from the mouth, so the white stays a small core inside the yellow.
const HEART_REACH := 0.45
## Tongues fade as (1 - s)^TAIL_FALLOFF along the flame, so the tail stays visible to the end.
const TAIL_FALLOFF := 0.8
## Ignition grows to OVERSHOOT by IGNITE_PEAK, eases to IGNITE_HOLD by IGNITE_TIME,
## then settles to 1x over SETTLE_TIME.
const OVERSHOOT := 1.2
const IGNITE_HOLD := 1.1
const IGNITE_PEAK := 0.04
const IGNITE_TIME := 0.12
const SETTLE_TIME := 0.25
## Extra brightness at ignition, fading out by IGNITE_TIME.
const FLASH := 0.5
## The white-hot mouth stops growing past this size, so ignition never balloons it.
const MOUTH_LIMIT := 1.2
## Share of the ignition overshoot that stretches the flame; the rest only fattens it.
const IGNITE_REACH := 0.5
const FADE_TIME := 0.1
## A mini-turbo flame wears its drift tier colour for TIER_TIME, then walks round the
## hue wheel to the boost colours over TIER_BLEND. Saturation holds the whole way, so
## the flame never greys out between blue and orange. Meanwhile the heart takes a pale
## tint of the tier and burns at TIER_HEAT. Halfway through the walk the hearts and
## mouths flare white-hot and reach FLARE_REACH further down the flame.
const TIER_TIME := 0.3
const TIER_BLEND := 0.1
const TIER_HEAT := 0.55
const FLARE_REACH := 0.6
## Tier tints burn this much more saturated, keeping their hue.
const TIER_SATURATION := 1.15
## A tier tint within this hue of OUTER is the orange tier, which burns the boost
## colours from the start rather than a slightly redder copy of them.
const TIER_SNAP := 20.0 / 360.0
const GAIN := 1.0
const REARWARD := Vector3(0.0, 0.0, -1.0)

var _tips := PackedVector3Array()
var _batch: MultiMesh
var _age := 0.0
var _time := 0.0
var _fade := 0.0
var _burning := false
var _power := 1.0
var _tier_tint := Color.TRANSPARENT
## Whether this flame walks from a tier colour to the boost colours.
var _tier_walk := false
## This frame's outer and tail colours, for tests.
var _outer := OUTER
var _tail := TAIL


func _init(tips := PackedVector3Array()) -> void:
	name = "BoostFlames"
	_tips = tips
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.use_custom_data = true
	_batch.mesh = QuadMesh.new()
	_batch.instance_count = tips.size() * (TONGUES + 1)
	_batch.visible_instance_count = 0
	var material := ShaderMaterial.new()
	material.shader = FLAME_SHADER
	material.render_priority = 1
	var flames := MultiMeshInstance3D.new()
	flames.multimesh = _batch
	flames.material_override = material
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flames)
	visible = false


## Light the flames with a punch. Longer boosts burn a little bigger, and a tier
## tint colours the first moments of a mini-turbo.
func ignite(peak: float, tier_tint := Color.TRANSPARENT) -> void:
	_age = 0.0
	_fade = 1.0
	_burning = true
	_power = lerpf(0.9, 1.15, clampf((peak - 0.46) / 1.44, 0.0, 1.0))
	_tier_tint = _tier_colour(tier_tint)
	_tier_walk = _tier_tint.a > 0.0 and _tier_tint != OUTER
	visible = true


func drive(dt: float, boosting: bool) -> void:
	if boosting and not _burning:
		ignite(0.8)
	_burning = boosting
	if not boosting:
		_fade = maxf(0.0, _fade - dt / FADE_TIME)
		if _fade <= 0.0:
			visible = false
			_batch.visible_instance_count = 0
			return
	_age += dt
	_time += dt
	var envelope := _envelope()
	var size := envelope * _power * _fade
	var stretch := lerpf(1.0, envelope, IGNITE_REACH) * _power * _fade
	var tier := clampf((TIER_TIME + TIER_BLEND - _age) / TIER_BLEND, 0.0, 1.0) if _tier_walk else 0.0
	var walk := smoothstep(0.0, 1.0, 1.0 - tier)
	# boost_flame.gdshader works out the same flare from the tier to whiten the heart.
	var flare := sin(PI * walk) if tier > 0.0 else 0.0
	_outer = _hue_walk(_tier_tint, OUTER, walk) if tier > 0.0 else OUTER
	_tail = _hue_walk(_tier_tint, TAIL, walk) if tier > 0.0 else TAIL
	var heat := lerpf(lerpf(1.0, TIER_HEAT, tier), 1.0, flare)
	var heart_reach := HEART_REACH * (1.0 + FLARE_REACH * flare)
	var mouth_color := _outer.srgb_to_linear()
	var flash := 1.0 + FLASH * maxf(0.0, 1.0 - _age / IGNITE_TIME)
	_batch.visible_instance_count = _tips.size() * (TONGUES + 1)
	var index := 0
	for t in _tips.size():
		var tip := _tips[t]
		var flicker := 1.0 + 0.1 * sin(_time * 43.0 + t * 2.3) + 0.06 * sin(_time * 71.0 + t * 1.1)
		var mouth := RADIUS * 2.0 * minf(size, MOUTH_LIMIT) * flicker
		_batch.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * mouth), tip + REARWARD * 0.06))
		_batch.set_instance_color(index, Color(mouth_color.r, mouth_color.g, mouth_color.b, 0.9))
		_batch.set_instance_custom_data(index, Color(heat, 0.5 * t, tier, GAIN * flash))
		index += 1
		# Each pipe runs half a tongue behind the last, so the side view sees one unbroken jet.
		var flow := _time * FLOW + 0.5 * t / TONGUES
		# The tongues blend over one another, so they draw from the mouth back. The chase
		# camera sees the tail nearest, on top.
		var first := int(ceilf((1.0 - fposmod(flow, 1.0)) * TONGUES)) % TONGUES
		for k in TONGUES:
			var i := (first + k) % TONGUES
			var s := fposmod(flow + float(i) / TONGUES, 1.0)
			var reach := 0.05 + s * (LENGTH - RADIUS) * stretch
			var sway := sin(_time * 17.0 + i * 2.1 + t * 1.7) * 0.035 * s * size
			var center := tip + REARWARD * reach + Vector3(sway, s * s * 0.16 * stretch, 0.0)
			var diameter := RADIUS * 2.0 * (1.35 - 0.85 * s) * size * flicker
			var color := _outer.lerp(_tail, smoothstep(0.45, 1.0, s)).srgb_to_linear()
			var alpha := smoothstep(0.0, 0.1, s) * pow(1.0 - s, TAIL_FALLOFF)
			_batch.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * diameter), center))
			_batch.set_instance_color(index, Color(color.r, color.g, color.b, alpha))
			var heart := 1.0 - minf(s / heart_reach, 1.0)
			_batch.set_instance_custom_data(index, Color(heart * heart * heat,
				fposmod(i * 0.618 + t * 0.31, 1.0), tier, GAIN))
			index += 1


## The flame colour for a drift tier tint: the tint a little more saturated with its hue
## kept, or the boost orange itself for the orange tier.
static func _tier_colour(tint: Color) -> Color:
	if tint.a <= 0.0:
		return tint
	if absf(angle_difference(tint.h * TAU, OUTER.h * TAU)) <= TIER_SNAP * TAU:
		return OUTER
	return Color.from_hsv(tint.h, minf(tint.s * TIER_SATURATION, 1.0), tint.v, tint.a)


## Walk from one colour to another round the hue wheel, blending saturation, value and
## alpha. Spans up to 0.6 of a turn go up the wheel, so blue reaches orange through
## violet, magenta and red, and pink through red, never green or cyan.
static func _hue_walk(from: Color, to: Color, weight: float) -> Color:
	var span := fposmod(to.h - from.h, 1.0)
	if span > 0.6:
		span -= 1.0
	return Color.from_hsv(fposmod(from.h + span * weight, 1.0), lerpf(from.s, to.s, weight),
		lerpf(from.v, to.v, weight), lerpf(from.a, to.a, weight))


# Ignition overshoot: 0 to OVERSHOOT, back to IGNITE_HOLD by IGNITE_TIME, then settle
# to the sustained size. Every quality level shares the same cap.
func _envelope() -> float:
	if _age < IGNITE_PEAK:
		return OVERSHOOT * sin(_age / IGNITE_PEAK * PI * 0.5)
	if _age < IGNITE_TIME:
		return lerpf(OVERSHOOT, IGNITE_HOLD, smoothstep(IGNITE_PEAK, IGNITE_TIME, _age))
	return lerpf(IGNITE_HOLD, 1.0, smoothstep(IGNITE_TIME, IGNITE_TIME + SETTLE_TIME, _age))
