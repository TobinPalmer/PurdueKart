extends SceneTree
## Pennant Survival flies each kart's shields as two-tone pennants that tear away on a hit, and a kart that loses
## its last one coasts through the hit before it poofs away. The hit that decides a battle holds the live view until
## that poof, while a battle that runs out of time goes straight to results.

const Battle := preload("res://racing/battle_round.gd")
const Catalog := preload("res://racing/kart_catalog.gd")
const ItemRules := preload("res://racing/item_rules.gd")
const Kart := preload("res://racing/kart.gd")
const TICK := 1.0 / 60.0
## WCAG contrast the hoist band must keep against the paint it flies on.
const BAND_CONTRAST := 3.5

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(48213)
	_check_band_contrast()
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)

	game.ui.battle_requested.emit(Battle.Match.Mode.PENNANT, 1)
	_check(game.state == "grid" and game.karts.size() == game.BATTLE_GRID_SIZE, "Pennant Survival starts on the grid")
	for kart in game.karts:
		_check_rig(kart, Kart.PENNANTS)
	var target = game.karts[0]
	var flags: MultiMeshInstance3D = target._pennant_flags
	var drawn: Array[Node] = target._pennant_mast.find_children("*", "GeometryInstance3D", true, false)
	_check(drawn.size() == 1 and drawn[0] == flags, "The mast and its pennants make two draws")
	_check(flags.multimesh.mesh == Kart._pennant_cloth_mesh(target._chassis_color),
		"Pennants fly the kart's paint")
	var still: Transform3D = target._pennant_pose(0)
	target._visual_age += 0.2
	var pose: Transform3D = target._pennant_pose(0)
	# Each pennant runs along its own -z, so +x and +z here put its tip outboard of the mast and behind it.
	_check(not pose.is_equal_approx(still) and pose.basis.z.x > 0.5 and pose.basis.z.z > 0.3,
		"Pennants stream back and out from the mast and flutter")

	game._apply_item_hit(1, 0, 0.5, 0.5)
	_check_rig(target, Kart.PENNANTS - 1)
	_check(_flyers(game).size() == 1, "A lost shield tears its pennant away")
	await create_timer(Kart.PENNANT_TEAR_TIME + 0.25).timeout
	_check(_flyers(game).is_empty(), "A torn pennant blows away and frees itself")

	var rebuilt = game.karts[1]
	rebuilt.set_chassis(2, Catalog.TEAM_COLORS[3])
	_check_rig(rebuilt, Kart.PENNANTS)
	_check(rebuilt._pennant_flags.multimesh.mesh == Kart._pennant_cloth_mesh(Catalog.TEAM_COLORS[3])
		and _flyers(game).is_empty(), "A new body flies the same pennants in its new paint without tearing any")

	game.battle.rules.advance_time(Battle.Match.HIT_GUARD_SECONDS + 0.1)
	target.item_stagger = 0.0
	game._apply_item_hit(2, 0, 0.5, 0.5)
	_check(target.get_pennants() == 1, "Each qualifying hit tears one pennant")

	for kart in game.karts:
		kart._bot = true
	game._physics_process(game.countdown + 0.01)
	# The last shield goes to a shell at speed once the battle is on, so the knockout has a hit to coast through.
	game.battle.rules.advance_time(Battle.Match.HIT_GUARD_SECONDS + 0.1)
	target.item_stagger = 0.0
	target.speed = 12.0
	game._apply_item_hit(2, 0, 0.95, 0.49, ItemRules.KIND.RICOCHET)
	_check(target.get_pennants() == 0 and target.knocked_out and target.finished and target.visible
		and not target._pennant_mast.visible, "A knocked-out kart is out at once, takes its mast down and stays in view")
	_check(_flyers(game).size() == 2, "The last pennants fly on from the knocked-out kart")
	_battle_through_knockout(game, target, 240)
	await create_timer(Kart.KNOCKOUT_SMOKE_TIME + 0.25).timeout
	_check(_smokes(game).is_empty(), "The knockout smoke clears and frees itself")
	var matched := true
	for entry in game.battle.rules.get_standings():
		var kart = game.karts[entry.driver_id]
		matched = matched and kart.get_pennants() == entry.shields \
			and kart._pennant_flags.multimesh.visible_instance_count == entry.shields
	_check(matched, "Pennants follow every driver's shields while bots battle")

	game.ui.restart_requested.emit()
	for kart in game.karts:
		_check_rig(kart, Kart.PENNANTS)
	_check_results_hold(game)
	_check_timed_out_battle(game)
	game.ui.menu_requested.emit()
	game.ui.battle_requested.emit(Battle.Match.Mode.CHECKPOINT, 1)
	var bare := true
	for kart in game.karts:
		bare = bare and kart.get_pennants() == 0 and kart._pennant_flags == null
	_check(bare, "Other battles fly no pennants")

	game.queue_free()
	await create_timer(0.15).timeout
	if _errors == 0:
		print("Kart pennant checks passed")
	quit(int(_errors > 0))


## Every team and garage paint flies a hoist band in one of the two band tones, clear of the paint.
func _check_band_contrast() -> void:
	var lowest := INF
	var toned := true
	for paint: Color in Catalog.TEAM_COLORS + Catalog.PAINTS.slice(1):
		var colors: PackedColorArray = Kart._pennant_cloth_mesh(paint).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var band := colors[0]
		var field := colors[colors.size() - 1]
		toned = toned and _near(field, paint) and (_near(band, Kart.PENNANT_DARK) or _near(band, Kart.PENNANT_LIGHT))
		lowest = minf(lowest, Kart._contrast(band, field))
	_check(toned, "Pennants fly the paint with a dark or light hoist band")
	_check(lowest >= BAND_CONTRAST, "Hoist bands stand out from every paint (lowest %.2f:1)" % lowest)


func _check_rig(kart, count: int) -> void:
	var flags: MultiMeshInstance3D = kart._pennant_flags
	var mast: MeshInstance3D = kart._pennant_mast
	_check(kart.get_pennants() == count and is_instance_valid(flags) and flags.multimesh.visible_instance_count == count
		and mast.visible == (count > 0) and mast.get_parent() == kart._shell
		and mast.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and flags.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Kart flies %d shadowless pennants on a mast on its body" % count)


func _flyers(game) -> Array:
	return game.world.get_children().filter(func(child: Node) -> bool:
		return child is MeshInstance3D and child.material_override == Kart._pennant_cloth)


## Runs the battle on for `ticks` while the knocked-out `target` plays out its beat: it coasts on through its hit
## with the stars out, then pops and shrinks away into a puff of smoke that outlives it, and hides.
func _battle_through_knockout(game, target, ticks: int) -> void:
	var start: Vector3 = target.global_position
	var coasting := true
	var dizzy := false
	var coasted := 0.0
	var shrank := false
	var smoked := false
	for _tick in ticks:
		game._physics_process(TICK)
		if target.knockout_time < Kart.KNOCKOUT_COAST:
			coasting = coasting and target.visible and target._knockout_size() == 1.0
			dizzy = dizzy or target._dizzy_amount() > 0.0
			coasted = target.global_position.distance_to(start)
		elif target.visible:
			shrank = shrank or target._knockout_size() < 0.5
			smoked = smoked or _smokes(game).size() == 1
	_check(coasting and dizzy and coasted > 0.5,
		"A knocked-out kart coasts on through its hit with the stars out (%.1f m)" % coasted)
	var beat := Kart.KNOCKOUT_COAST + Kart.KNOCKOUT_POOF
	_check(shrank and smoked and not target.visible and absf(target.knockout_time - beat) < TICK * 1.5,
		"Then it shrinks away into a puff of smoke and hides %.2f s after the hit" % target.knockout_time)


## The hit that takes the last rival's last pennant holds the live view for BATTLE_RESULTS_HOLD, so that kart's
## knockout beat plays out before results. The clock and the scores stay put, the winner coasts on undriven with its
## item still in hand, a shell still out pops harmlessly, and a pause partway through holds the hold.
func _check_results_hold(game) -> void:
	var rules = game.battle.rules
	var winner = game.karts[0]
	var last = game.karts[1]
	game._physics_process(game.countdown + 0.01)
	_check(game.state == "race" and not winner._bot, "The battle is on with Player 1 driving")
	# Player 1 takes every rival down to one last kart on its last pennant, and no hold starts while two remain.
	for round in Kart.PENNANTS:
		rules.advance_time(Battle.Match.HIT_GUARD_SECONDS + 0.05)
		for slot in range(1, game.karts.size()):
			if slot == 1 and round == Kart.PENNANTS - 1:
				continue
			game.karts[slot].item_stagger = 0.0
			game.karts[slot].item_guard = 0.0
			game._apply_item_hit(0, slot, 0.5, 0.5)
	_check(last.get_pennants() == 1 and rules.is_active() and game._battle_held < 0.0,
		"A battle down to two drivers runs on with no hold")
	rules.advance_time(Battle.Match.HIT_GUARD_SECONDS + 0.05)
	last.item_stagger = 0.0
	last.item_guard = 0.0
	last.speed = 12.0
	winner.speed = 8.0
	winner.boost_time = 0.0
	winner.store_item("Turbo")
	var start: Vector3 = winner.global_position
	game._apply_item_hit(0, 1, 0.95, 0.49, ItemRules.KIND.RICOCHET)
	_check(last.knocked_out and rules.is_complete() and game.state == "race" and game._battle_held == 0.0
		and winner.coasting and not last.coasting, "The hit that decides a battle holds the live view")
	var clock: float = rules.get_time_left()
	var elapsed: float = game.elapsed
	var standings := str(rules.get_standings())

	var held := 0.0
	var top_speed: float = winner.speed
	var steady := true
	var seen := true
	var paused := false
	var popped := false
	# Player 1 floors it and taps the item key all through the hold, and none of it reaches the kart.
	_key(KEY_W, true)
	for tick in 200:
		if tick == 10:
			_tap(KEY_U)
		elif tick == 30:
			var paused_at: float = game._battle_held
			_tap(KEY_ESCAPE)
			for _frame in 20:
				game._physics_process(TICK)
			paused = game.state == "paused" and game._battle_held == paused_at and last.visible
			game.ui.resume_requested.emit()
		elif tick == 45:
			# A shell still out when the battle is decided pops on the winner without a hit.
			game._apply_item_hit(1, 0, 0.95, 0.49, ItemRules.KIND.RICOCHET)
			popped = winner.item_stagger == 0.0 and winner.speed > 0.0
		game._physics_process(TICK)
		held += TICK
		if game.state == "results":
			break
		top_speed = maxf(top_speed, winner.speed)
		seen = seen and last.visible
		steady = steady and rules.get_time_left() == clock and game.elapsed == elapsed \
			and str(rules.get_standings()) == standings
	_key(KEY_W, false)
	_check(paused, "A pause partway through the hold stops it, and the hold carries on from there on resume")
	_check(popped, "A shell that reaches the winner during the hold pops harmlessly")
	_check(game.state == "results" and held >= game.BATTLE_RESULTS_HOLD - 1e-6
		and held <= game.BATTLE_RESULTS_HOLD + TICK + 1e-6 and game._battle_held < 0.0,
		"Results open %.3f s after the deciding hit, once the hold has run" % held)
	_check(seen and not last.visible and absf(last.knockout_time - held) < 1e-6,
		"The last kart's whole knockout beat plays out in the live view before results")
	_check(steady and rules.get_time_left() == clock and str(rules.get_standings()) == standings,
		"The battle clock and the scores stay put through the hold")
	var moved: float = winner.global_position.distance_to(start)
	_check(top_speed <= 8.05 and winner.speed < 8.0 and moved > 0.5 and winner.item_name == "Turbo"
		and winner.boost_time == 0.0, "The winner coasts on undriven with its item still in hand (%.1f m, top %.2f m/s)"
		% [moved, top_speed])
	# A CPU winner coasts on undriven too, with its item kept and the boost it had, as a player's kart does.
	winner._bot = true
	winner.speed = 10.0
	winner.step(TICK, 0.0, 0.0, false, false, false, false, TICK)
	var undriven: bool = winner.speed < 10.0 and winner.item_name == "Turbo"
	winner.boost_time = 0.5
	winner.speed = 10.0
	winner.step(TICK, 0.0, 0.0, false, false, false, false, TICK)
	_check(undriven and winner.speed >= 10.0, "A CPU winner coasts on undriven through the hold, boost and all")
	winner._bot = false


## A battle that runs out of time has no knockout to play out, so its results open at once.
func _check_timed_out_battle(game) -> void:
	game.ui.restart_requested.emit()
	game._physics_process(game.countdown + 0.01)
	var rules = game.battle.rules
	rules.advance_time(rules.get_time_left() - 0.0001)
	game._physics_process(TICK)
	var coasting := false
	for kart in game.karts:
		coasting = coasting or kart.coasting
	_check(game.state == "results" and game._battle_held < 0.0 and not coasting and rules.get_time_left() == 0.0,
		"A battle that runs out of time opens its results at once")


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _smokes(game) -> Array:
	return game.world.get_children().filter(func(child: Node) -> bool:
		return child is CPUParticles3D and child.mesh != null and child.mesh == Kart._knockout_quad)


## Vertex colours keep about eight bits a channel.
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
