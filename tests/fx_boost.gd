extends SceneTree
## Boost flames. The orange outer and tail sit at hue 25-32 with S >= 0.85, a
## mini-turbo walks from its tier colour to orange at full saturation (blue goes up
## through violet, magenta and red, never through grey, green or cyan), the ignition
## overshoots to 1.2 at most, and only the mini-turbo payouts wear a tier colour.

const BoostFlames := preload("res://racing/boost_flames.gd")
const Kart := preload("res://racing/kart.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_colours()
	_walks()
	_orange_tier()
	_envelope()
	_tiers()
	_shader()
	await process_frame
	quit(int(_failures > 0))


func _degrees(colour: Color) -> float:
	return colour.h * 360.0


func _colours() -> void:
	for colour: Color in [BoostFlames.OUTER, BoostFlames.TAIL]:
		_check(_degrees(colour) >= 25.0 and _degrees(colour) <= 32.0 and colour.s >= 0.85 and colour.v >= 0.9,
			"Boost flames burn orange at hue 25-32, S >= 0.85, V >= 0.9 (%s: %.1f, S %.2f, V %.2f)"
				% [colour.to_html(false), _degrees(colour), colour.s, colour.v])


## Lights a two-pipe flame with a tier's payout and colour, then records the outer
## and tail colours of every frame over 0.6 s.
func _burn(tier: int) -> Array[PackedColorArray]:
	var flames := BoostFlames.new(PackedVector3Array([Vector3(-0.2, 0.3, -1.0), Vector3(0.2, 0.3, -1.0)]))
	root.add_child(flames)
	flames.ignite(Kart.MINI_TURBO_PAYOUTS[tier], Kart._tier_tint(tier))
	var outer := PackedColorArray()
	var tail := PackedColorArray()
	for frame in 36:
		flames.drive(STEP, true)
		outer.append(flames._outer)
		tail.append(flames._tail)
	flames.free()
	return [outer, tail]


func _walks() -> void:
	for tier in [1, 3]:
		var tint := BoostFlames._tier_colour(Kart._tier_tint(tier))
		var start := _degrees(tint)
		var burned := _burn(tier)
		var lowest := 1.0
		var magenta := 0
		var legal := true
		for frame in 36:
			for colour: Color in [burned[0][frame], burned[1][frame]]:
				lowest = minf(lowest, colour.s)
				# Up the wheel from the tier hue, past red, to orange: nothing between 40 and the tier hue.
				var hue := _degrees(colour)
				legal = legal and (hue >= start - 0.5 or hue <= 32.0)
			var outer_hue := _degrees(burned[0][frame])
			if outer_hue >= 290.0 and outer_hue <= 330.0 and absf(outer_hue - start) > 0.5:
				magenta += 1
		_check(lowest >= 0.6, "A tier %d mini-turbo flame never drops below S 0.6 (%.2f)" % [tier, lowest])
		_check(legal, "A tier %d mini-turbo walks up the hue wheel through red, never green or cyan" % tier)
		var held: Color = burned[0][int(BoostFlames.TIER_TIME / STEP) - 2]
		_check(absf(_degrees(held) - start) < 0.5, "A tier %d mini-turbo holds its tier hue for %.1f s (%.1f)"
			% [tier, BoostFlames.TIER_TIME, _degrees(held)])
		_check(burned[0][35] == BoostFlames.OUTER and burned[1][35] == BoostFlames.TAIL,
			"A tier %d mini-turbo ends on the boost orange" % tier)
		if tier == 1:
			_check(magenta <= 2, "A blue mini-turbo passes magenta in at most 2 frames (%d)" % magenta)


func _orange_tier() -> void:
	var flames := BoostFlames.new(PackedVector3Array([Vector3(0.0, 0.3, -1.0)]))
	root.add_child(flames)
	flames.ignite(Kart.MINI_TURBO_PAYOUTS[2], Kart._tier_tint(2))
	var steady := true
	for frame in 36:
		flames.drive(STEP, true)
		steady = steady and flames._outer == BoostFlames.OUTER and flames._tail == BoostFlames.TAIL
	_check(flames._tier_tint.a > 0.0 and not flames._tier_walk and steady,
		"The orange tier burns the boost orange from the start")
	flames.free()


func _envelope() -> void:
	var flames := BoostFlames.new()
	var peak := 0.0
	var age := 0.0
	while age <= 0.6:
		flames._age = age
		peak = maxf(peak, flames._envelope())
		age += 0.001
	_check(peak <= BoostFlames.OVERSHOOT + 0.0001 and is_equal_approx(BoostFlames.OVERSHOOT, 1.2) and peak > 1.19,
		"Ignition overshoots to 1.2 at most (%.3f)" % peak)
	flames._age = 0.6
	_check(is_equal_approx(flames._envelope(), 1.0), "The flame settles to its sustained size")
	flames.free()


func _tiers() -> void:
	for amount: float in [1.9, 1.55, 1.15, 1.35, 1.25, 0.8, 0.65, 0.6, 0.55, 0.35]:
		_check(Kart._mini_turbo_tier(amount) == 0, "A %.2f s boost is no mini-turbo, so it burns plain orange" % amount)
	for tier in [1, 2, 3]:
		_check(Kart._mini_turbo_tier(Kart.MINI_TURBO_PAYOUTS[tier]) == tier,
			"The tier %d payout wears its tier colour" % tier)


func _shader() -> void:
	_check(BoostFlames.FLAME_SHADER.code.contains("blend_premul_alpha"),
		"Flame tongues hide the road behind them, so the orange holds its saturation")
