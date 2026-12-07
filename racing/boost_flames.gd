extends Node3D
## Exhaust flames for every boost. Each pipe gets a white-hot mouth and a run of
## licking tongues that flow back, rise and cool from yellow through orange to red.
## The flames ignite with a short overshoot, wear the drift tier colour for the
## first moments of a mini-turbo and shrink away when the boost ends. They are camera
## facing quads in one MultiMesh, so they stay cheap and the star swap skips them.

const FLAME_SHADER := preload("res://racing/boost_flame.gdshader")
const OUTER := Color("#ff8a1f")
const TAIL := Color("#e0461c")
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
const OVERSHOOT := 1.4
const IGNITE_HOLD := 1.15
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
## A mini-turbo flame wears its full drift tier colour for TIER_TIME, then blends
## to the boost colours over TIER_BLEND. Meanwhile the heart takes a pale tint of the
## tier and burns at TIER_HEAT, and the tier tint is deepened by TIER_DEEPEN, so the
## overlapping tongues keep the tier hue instead of washing out to white.
const TIER_TIME := 0.3
const TIER_BLEND := 0.1
const TIER_HEAT := 0.55
const TIER_DEEPEN := 1.5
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
	_tier_tint = _deepened(tier_tint) if tier_tint.a > 0.0 else tier_tint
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
	var tier := clampf((TIER_TIME + TIER_BLEND - _age) / TIER_BLEND, 0.0, 1.0) if _tier_tint.a > 0.0 else 0.0
	var outer := OUTER.lerp(_tier_tint, tier)
	# Additive blending turns a darkened tint muddy, so the tail keeps the clean tier hue.
	var tail := TAIL.lerp(_tier_tint, tier)
	var heat := lerpf(1.0, TIER_HEAT, tier)
	var mouth_color := outer.srgb_to_linear()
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
		for i in TONGUES:
			# Each pipe runs half a tongue behind the last, so the side view sees one unbroken jet.
			var s := fposmod(_time * FLOW + (float(i) + 0.5 * t) / TONGUES, 1.0)
			var reach := 0.05 + s * (LENGTH - RADIUS) * stretch
			var sway := sin(_time * 17.0 + i * 2.1 + t * 1.7) * 0.035 * s * size
			var center := tip + REARWARD * reach + Vector3(sway, s * s * 0.16 * stretch, 0.0)
			var diameter := RADIUS * 2.0 * (1.35 - 0.85 * s) * size * flicker
			var color := outer.lerp(tail, smoothstep(0.45, 1.0, s)).srgb_to_linear()
			var alpha := smoothstep(0.0, 0.1, s) * pow(1.0 - s, TAIL_FALLOFF)
			_batch.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * diameter), center))
			_batch.set_instance_color(index, Color(color.r, color.g, color.b, alpha))
			var heart := 1.0 - minf(s / HEART_REACH, 1.0)
			_batch.set_instance_custom_data(index, Color(heart * heart * heat,
				fposmod(i * 0.618 + t * 0.31, 1.0), tier, GAIN))
			index += 1


# Overlapping additive tongues lift a tint's weaker channels toward white. Raising
# the linear tint to TIER_DEEPEN keeps the drift hue once the tongues add up.
static func _deepened(tint: Color) -> Color:
	var linear := tint.srgb_to_linear()
	return Color(pow(linear.r, TIER_DEEPEN), pow(linear.g, TIER_DEEPEN), pow(linear.b, TIER_DEEPEN), tint.a).linear_to_srgb()


# Ignition overshoot: 0 to OVERSHOOT, back to IGNITE_HOLD by IGNITE_TIME, then settle
# to the sustained size. Every quality level shares the same cap.
func _envelope() -> float:
	if _age < IGNITE_PEAK:
		return OVERSHOOT * sin(_age / IGNITE_PEAK * PI * 0.5)
	if _age < IGNITE_TIME:
		return lerpf(OVERSHOOT, IGNITE_HOLD, smoothstep(IGNITE_PEAK, IGNITE_TIME, _age))
	return lerpf(IGNITE_HOLD, 1.0, smoothstep(IGNITE_TIME, IGNITE_TIME + SETTLE_TIME, _age))
