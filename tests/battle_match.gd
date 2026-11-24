extends SceneTree
## Isolated arena scoring and lifecycle regression.

const BattleMatch := preload("res://racing/battle_match.gd")

var failures := 0


func _initialize() -> void:
	var battle := BattleMatch.new()
	check(not battle.is_active() and not battle.is_complete() and battle.get_mode() == -1,
		"A new battle is idle")
	check(not battle.replay() and not battle.advance_time(1.0) and not battle.report_hit(1, 2),
		"An idle battle rejects play and replay")
	check_pennants(battle)
	check_checkpoints(battle)
	check_collection(battle)
	battle.reset()
	check(battle.get_mode() == -1 and battle.get_time_left() == 0.0 and battle.get_standings().is_empty()
		and not battle.is_active() and not battle.is_complete() and not battle.replay(),
		"Reset clears the roster, clock and replay configuration")
	if failures == 0:
		print("Battle match checks passed")
	quit(1 if failures else 0)


func check_pennants(battle: RefCounted) -> void:
	var mode := BattleMatch.Mode.PENNANT
	var drivers := [71, 12, 49]
	check(battle.start(mode, drivers, 9.0, 0, 2), "Start a pennant match")
	drivers.clear()
	check_order(battle, [12, 49, 71])
	check(not battle.start(mode, [12, 12], 9.0) and not battle.start(mode, [12, 12.0], 9.0)
		and not battle.start(mode, [12, -1], 9.0) and not battle.start(mode, [12], 9.0)
		and not battle.start(mode, [12, 13], NAN) and not battle.start(mode, [12, 13], INF)
		and not battle.start(mode, [12, 13], 0.0) and not battle.start(mode, [12, 13], 9.0, 0, 0)
		and not battle.start(99, [12, 13], 9.0), "Reject invalid mode, roster, shield count and duration")
	check(battle.is_active() and battle.get_time_left() == 9.0 and battle.get_mode() == mode,
		"A rejected start preserves the existing match")
	check(not battle.report_hit(12, 12) and not battle.report_hit(99, 12) and not battle.report_hit(12, 99)
		and not battle.reach_checkpoint(12, 0) and not battle.collect(12, 0),
		"Reject self-hits, unregistered driver IDs and other modes' events")

	check(battle.report_hit(71, 49) and not battle.report_hit(12, 49),
		"Only the first qualifying hit during a target's guard scores")
	var rows: Array[Dictionary] = battle.get_standings()
	check(rows[0].driver_id == 71 and rows[0].points == 1 and rows[2].shields == 1,
		"A hit removes a shield and awards its attacker one point")
	rows[0].points = 999
	check(battle.get_standings()[0].points == 1, "Standings rows are independent of match state")
	check(not battle.advance_time(BattleMatch.HIT_GUARD_SECONDS / 2.0)
		and not battle.report_hit(12, 49), "Targets remain guarded until the cooldown ends")
	check(not battle.advance_time(BattleMatch.HIT_GUARD_SECONDS)
		and battle.report_hit(71, 49), "The target can take another hit after the cooldown")
	check(not battle.report_hit(49, 71) and not battle.report_hit(71, 49),
		"Eliminated drivers cannot score or take more damage")

	check(battle.report_hit(12, 71), "The remaining drivers can still score")
	check(not battle.advance_time(BattleMatch.HIT_GUARD_SECONDS)
		and battle.report_hit(12, 71), "The last elimination resolves before the clock expires")
	check(battle.is_complete() and not battle.is_active() and battle.get_time_left() > 0.0
		and not battle.advance_time(10.0) and not battle.report_hit(12, 71),
		"A completed elimination match freezes state")
	check_order(battle, [12, 71, 49])
	check(battle.replay() and battle.is_active() and battle.get_time_left() == 9.0,
		"Replay restores the same clock and roster")
	rows = battle.get_standings()
	check(rows[0].points == 0 and rows[1].shields == 2 and battle.report_hit(12, 71),
		"Replay resets points, shields and hit guards")
	check(battle.start(mode, [12, 49, 71, 80], 9.0, 0, 1)
		and battle.report_hit(12, 49) and battle.report_hit(71, 12),
		"A valid new match replaces the roster and shield count")
	check_order(battle, [71, 80, 12, 49])


func check_checkpoints(battle: RefCounted) -> void:
	var mode := BattleMatch.Mode.CHECKPOINT
	check(not battle.start(mode, [8, 31], 7.0, 1), "A timed gate match needs at least two checkpoints")
	check(battle.start(mode, [8, 31], 7.0, 3), "Start a checkpoint match")
	check(not battle.reach_checkpoint(71, 0) and not battle.reach_checkpoint(31, -1)
		and not battle.reach_checkpoint(31, 1) and not battle.reach_checkpoint(31, 3),
		"Reject stale driver IDs and invalid or out-of-order gates")
	check(battle.reach_checkpoint(31, 0) and not battle.reach_checkpoint(31, 0)
		and battle.reach_checkpoint(8, 0) and battle.reach_checkpoint(31, 1)
		and battle.reach_checkpoint(31, 2) and battle.reach_checkpoint(31, 0),
		"Drivers score independently and must complete the gate order before cycling")
	var rows: Array[Dictionary] = battle.get_standings()
	check(rows[0].driver_id == 31 and rows[0].points == 4 and rows[0].next_checkpoint == 1
		and rows[1].driver_id == 8 and rows[1].points == 1 and rows[0].shields == 0,
		"Checkpoint standings expose each driver's score and next gate")
	check(not battle.advance_time(NAN) and not battle.advance_time(INF) and not battle.advance_time(-1.0)
		and battle.get_time_left() == 7.0, "Invalid elapsed time preserves the clock")
	check(not battle.advance_time(6.75) and battle.get_time_left() == 0.25
		and battle.advance_time(1.0) and battle.get_time_left() == 0.0,
		"The clock clamps to zero and reports expiry on the final tick")
	check(battle.is_complete() and not battle.reach_checkpoint(31, 1) and not battle.advance_time(1.0),
		"Expired matches reject further play")
	check(battle.replay() and battle.get_standings()[0].next_checkpoint == 0,
		"Replay resets gate progress")


func check_collection(battle: RefCounted) -> void:
	check(battle.start(BattleMatch.Mode.COLLECTION, [3, 10], 5.0), "Start a collection match")
	check(not battle.collect(31, 99) and not battle.collect(10, -1)
		and not battle.reach_checkpoint(10, 0) and not battle.report_hit(3, 10),
		"Reject stale drivers, invalid tokens and other modes' events")
	check(battle.collect(10, 0) and not battle.collect(10, 0) and not battle.collect(3, 0)
		and battle.collect(3, 1) and battle.collect(10, 2), "Each token spawn scores at most once")
	check_order(battle, [10, 3])
	check(battle.advance_time(5.0) and not battle.collect(3, 3), "Collection locks when time expires")
	check(battle.replay() and battle.get_standings()[0].points == 0 and battle.collect(3, 0),
		"Replayed matches can reuse token IDs")


func check_order(battle: RefCounted, expected: Array) -> void:
	var rows: Array[Dictionary] = battle.get_standings()
	var actual: Array[int] = []
	for index in rows.size():
		check(rows[index].rank == index + 1, "Standings ranks are consecutive")
		actual.append(rows[index].driver_id)
	check(actual == expected, "Expected driver order %s but got %s" % [expected, actual])


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
