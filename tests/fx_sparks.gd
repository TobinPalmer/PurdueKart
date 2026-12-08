extends SceneTree
## Drift sparks, flares and smoke. Each mini-turbo tier's spark rims show their own hue:
## blue, an orange inside 24-30 degrees and a pink near 313. Each tier throws more
## sparks and a bigger flare than the one below. Drift smoke is a cool grey that grows
## from 0.6 to 1.4 m over 0.8 s, and the live counts stay bounded through a long drift.

const SkidEffects := preload("res://racing/skid_effects.gd")
const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0
const SPEED := 20.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_tables()
	_rims()
	_drift_counts()
	_smoke()
	_shaders()
	await process_frame
	quit(int(_failures > 0))


## Drives a fresh set of effects through [param frames] ticks of a straight drift at
## [param tier], with a new-tier pulse on [param pulse_frame] (none if negative).
func _drift(tier: int, frames: int, pulse_frame := -1) -> SkidEffects:
	var skids := SkidEffects.new()
	root.add_child(skids)
	for frame in frames:
		if frame == pulse_frame:
			skids.pulse_tier()
		var ground := Transform3D(Basis.from_scale(Vector3.ONE * Kart.RACE_BODY_SCALE),
			Vector3(0.0, 0.0, SPEED * STEP * frame))
		skids.drive(STEP, ground, true, tier, Kart._tier_tint(tier), Vector3.ZERO, false)
	return skids


func _tables() -> void:
	_check(SkidEffects.TIER_SPARKS == [0, 6, 9, 10],
		"Tiers 1-3 throw 6, 9 and 10 sparks per tyre per spray (%s)" % [SkidEffects.TIER_SPARKS])
	_check(SkidEffects.TIER_FLARE == [0.0, 0.85, 1.2, 1.35],
		"Tiers 1-3 flare at 0.85, 1.2 and 1.35 (%s)" % [SkidEffects.TIER_FLARE])
	_check(SkidEffects.TIER_SPARK_LEAD.size() == SkidEffects.TIER_SPARKS.size()
		and SkidEffects.TIER_FLARE_LEAD.size() == SkidEffects.TIER_SPARKS.size(),
		"Every tier has a spark and a flare hue lead")
	for tier in [1, 2, 3]:
		var skids := _drift(tier, 40)
		_check(is_equal_approx(skids._flare_size, SkidEffects.TIER_FLARE[tier]),
			"A held tier %d drift grows its flares to %.2f (%.2f)" % [tier, SkidEffects.TIER_FLARE[tier], skids._flare_size])
		skids.free()


## The colour a rim shows on screen: its linear instance colour encoded back to sRGB.
func _shown(rim: Color) -> Color:
	return Color(rim.r, rim.g, rim.b).linear_to_srgb()


func _rims() -> void:
	# Hue windows in degrees: blue, the orange band the grade asks for, and pink near 313.
	var windows := {1: Vector2(200.0, 212.0), 2: Vector2(24.0, 30.0), 3: Vector2(310.0, 316.0)}
	for tier: int in windows:
		var skids := _drift(tier, 12)
		var window: Vector2 = windows[tier]
		var sparks: PackedColorArray = skids._spark_colors
		_check(not sparks.is_empty(), "A tier %d drift throws sparks" % tier)
		if not sparks.is_empty():
			var shown := _shown(sparks[0])
			_check(shown.h * 360.0 >= window.x and shown.h * 360.0 <= window.y and shown.s >= 0.85,
				"Tier %d spark rims should show hue %.0f-%.0f at S >= 0.85 (%.1f, S %.2f)"
				% [tier, window.x, window.y, shown.h * 360.0, shown.s])
		# Headless MultiMeshes keep no instance data, so rebuild the flare colour the same way.
		var flare := _shown(skids._spark_rim(Kart._tier_tint(tier), SkidEffects.TIER_FLARE_LEAD[tier]))
		_check(flare.s >= 0.85, "Tier %d flares keep S >= 0.85 (%.2f)" % [tier, flare.s])
		if tier == 2:
			_check(flare.h * 360.0 >= 24.0 and flare.h * 360.0 <= 30.0,
				"Orange flares should show hue 24-30 (%.1f)" % (flare.h * 360.0))
		skids.free()


func _drift_counts() -> void:
	var previous := 0
	for tier in [1, 2, 3]:
		var skids := _drift(tier, 150, 90)
		var sparks := skids._spark_points.size()
		var puffs := skids._puffs.size()
		# 2 tyres x the tier's count, every other tick, each living 0.10-0.18 s.
		var most := 2 * SkidEffects.TIER_SPARKS[tier] * 6
		_check(sparks > previous and sparks <= most and sparks <= SkidEffects.MAX_SPARKS,
			"A held tier %d drift keeps more live sparks than the tier below, at most %d (%d)" % [tier, most, sparks])
		_check(puffs >= 28 and puffs <= 34,
			"A held drift keeps about 32 puffs alive, two every 0.05 s for 0.8 s (%d)" % puffs)
		_check(skids._flare_size > 0.01, "A held drift shows its tyre flares")
		previous = sparks
		skids.free()


func _smoke() -> void:
	_check(SkidEffects.MAX_PUFFS == 48 and is_equal_approx(SkidEffects.PUFF_INTERVAL, 0.05)
		and is_equal_approx(SkidEffects.PUFF_LIFETIME, 0.8), "Drift smoke caps at 48 puffs, one per 0.05 s, living 0.8 s")
	var tint := SkidEffects.SMOKE_TINT
	_check(tint.is_equal_approx(Color(0.70, 0.71, 0.74)) and tint.b > tint.g and tint.g > tint.r,
		"Drift smoke is a cool grey (%s)" % [tint])
	var skids := _drift(2, 120)
	var smallest := INF
	var largest := 0.0
	var densest := 0.0
	var colours_ok := true
	for puff in skids._puffs:
		var size: float = skids._puff_diameter(puff)
		var colour: Color = skids._puff_color(puff)
		smallest = minf(smallest, size)
		largest = maxf(largest, size)
		densest = maxf(densest, colour.a)
		colours_ok = colours_ok and Color(colour.r, colour.g, colour.b).is_equal_approx(tint)
	_check(colours_ok, "Every puff wears the smoke tint")
	_check(smallest >= 0.6 and smallest < 0.7 and largest <= 1.4 and largest > 1.2,
		"Drift puffs grow from 0.6 m to 1.4 m (%.2f-%.2f)" % [smallest, largest])
	_check(densest > 0.6 and densest <= SkidEffects.SMOKE_ALPHA + 0.001,
		"Drift puffs reach but never pass alpha 0.7 (%.2f)" % densest)
	# A puff fades in over its first ticks rather than popping in at full strength.
	var newest: float = skids._puff_color(skids._puffs.back()).a if not skids._puffs.is_empty() else 1.0
	_check(newest < SkidEffects.SMOKE_ALPHA * 0.9, "A new puff fades in (%.2f)" % newest)
	skids.free()


func _shaders() -> void:
	# The tinted bodies hide the road under them, so the tier colour holds on light asphalt.
	for shader: Shader in [SkidEffects.SPARK_SHADER, SkidEffects.GLOW_SHADER]:
		_check(shader.code.contains("blend_premul_alpha"), "%s blends with premultiplied alpha" % shader.resource_path)
	_check(SkidEffects.SMOKE_SHADER.code.contains("VERTEX.z"), "Drift smoke thins out near the camera")
