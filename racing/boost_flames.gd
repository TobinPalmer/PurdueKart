extends Node3D
## Exhaust flames for every boost. Each pipe gets a white-hot mouth and a run of
## licking tongues that flow back, rise and cool from yellow through orange to red.
## The flames ignite with an overshoot, wear the drift tier colour for the first
## moments of a mini-turbo and shrink away when the boost ends. They are camera
## facing quads in one MultiMesh, so they stay cheap and the star swap skips them.

const FLAME_SHADER := preload("res://racing/boost_flame.gdshader")
const OUTER := Color("#ff8a1f")
const TAIL := Color("#e0461c")
## Sustained flame length and pipe radius in shell units.
const LENGTH := 1.7
const RADIUS := 0.18
const TONGUES := 6
## Tongue cycles per second along the flame.
const FLOW := 3.4
## Ignition grows to 2x by IGNITE_PEAK, falls to 1.3x by IGNITE_TIME, then settles to 1x.
const IGNITE_PEAK := 0.04
const IGNITE_TIME := 0.12
const SETTLE_TIME := 0.25
## Share of the ignition overshoot that stretches the flame; the rest only fattens it.
const IGNITE_REACH := 0.5
const FADE_TIME := 0.1
## A mini-turbo flame wears its drift tier colour this long, blending out over the last TIER_BLEND.
const TIER_TIME := 0.3
const TIER_BLEND := 0.1
const GAIN := 1.5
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
	_tier_tint = tier_tint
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
	var tier := clampf((TIER_TIME - _age) / TIER_BLEND, 0.0, 1.0) if _tier_tint.a > 0.0 else 0.0
	var outer := OUTER.lerp(_tier_tint, tier)
	var tail := TAIL.lerp(_tier_tint.darkened(0.35), tier)
	# A blue tier cools the white-hot heart to blue-white; a pink one bleaches it white.
	var cool := 0.0
	if _tier_tint.b > _tier_tint.r:
		cool = tier
	elif _tier_tint.b > 0.5:
		cool = tier * 0.5
	var mouth_color := outer.srgb_to_linear()
	var flash := 1.0 + 1.3 * maxf(0.0, 1.0 - _age / IGNITE_TIME)
	_batch.visible_instance_count = _tips.size() * (TONGUES + 1)
	var index := 0
	for t in _tips.size():
		var tip := _tips[t]
		var flicker := 1.0 + 0.1 * sin(_time * 43.0 + t * 2.3) + 0.06 * sin(_time * 71.0 + t * 1.1)
		var mouth := RADIUS * 2.6 * size * flicker
		_batch.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * mouth), tip + REARWARD * 0.06))
		_batch.set_instance_color(index, Color(mouth_color.r, mouth_color.g, mouth_color.b, 0.9))
		_batch.set_instance_custom_data(index, Color(1.0, 0.5 * t, cool, GAIN * flash))
		index += 1
		for i in TONGUES:
			var s := fposmod(_time * FLOW + float(i) / TONGUES + t * 0.37, 1.0)
			var reach := 0.05 + s * (LENGTH - RADIUS) * stretch
			var sway := sin(_time * 17.0 + i * 2.1 + t * 1.7) * 0.035 * s * size
			var center := tip + REARWARD * reach + Vector3(sway, s * s * 0.16 * stretch, 0.0)
			var diameter := RADIUS * 2.0 * (1.35 - 0.85 * s) * size * flicker
			var color := outer.lerp(tail, smoothstep(0.45, 1.0, s)).srgb_to_linear()
			var alpha := smoothstep(0.0, 0.1, s) * pow(1.0 - s, 1.2)
			_batch.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * diameter), center))
			_batch.set_instance_color(index, Color(color.r, color.g, color.b, alpha))
			_batch.set_instance_custom_data(index, Color(clampf(1.0 - s * 1.7, 0.0, 1.0),
				fposmod(i * 0.618 + t * 0.31, 1.0), cool, GAIN))
			index += 1


# Ignition overshoot: 0 to 2x, back to 1.3x by IGNITE_TIME, then settle to the sustained size.
func _envelope() -> float:
	if _age < IGNITE_PEAK:
		return 2.0 * sin(_age / IGNITE_PEAK * PI * 0.5)
	if _age < IGNITE_TIME:
		return lerpf(2.0, 1.3, smoothstep(IGNITE_PEAK, IGNITE_TIME, _age))
	return lerpf(1.3, 1.0, smoothstep(IGNITE_TIME, IGNITE_TIME + SETTLE_TIME, _age))
