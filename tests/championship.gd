extends SceneTree
## Isolated championship scoring and lifecycle regression.

const Championship := preload("res://racing/championship.gd")

var failures := 0


func _initialize() -> void:
	var cup := Championship.new()
	check(cup.get_race_index() == -1 and cup.get_course_id() == -1, "A new cup is idle")
	check(not cup.record_result([0, 1, 2]) and not cup.advance() and not cup.replay(),
		"An idle cup rejects race operations")

	var lineup := [1, 0]
	var drivers := [2, 0, 1]
	check(cup.start(lineup, drivers, 2), "Start with a valid ordered lineup and driver list")
	lineup[0] = 0
	drivers[0] = 1
	var listed_courses := cup.get_lineup()
	listed_courses.clear()
	check(cup.get_race_index() == 0 and cup.get_course_id() == 1 and cup.get_lineup() == [1, 0],
		"Course order is preserved and lineup reads are isolated")
	check(not cup.advance() and cup.replay(), "Unscored races can be replayed but cannot advance")
	check(not cup.record_result([0, 0, 2]) and not cup.record_result([0, 1])
		and not cup.record_result([0, 1, 3]) and not cup.record_result([0.0, 1, 2]),
		"Results must rank each registered driver exactly once")
	check(not cup.has_result() and cup.get_standings()[0].points == 0,
		"Rejected results leave points and race state intact")

	var order := [0, 1, 2]
	check(cup.record_result(order), "Score an official race order")
	order.reverse()
	check(not cup.record_result(order), "A race can only be scored once before replay or advance")
	check_standings(cup, [0, 1, 2], [3, 2, 1])
	check(cup.replay() and not cup.has_result() and cup.get_course_id() == 1,
		"Scored replay reopens the same race")
	check_standings(cup, [2, 0, 1], [0, 0, 0])
	check(cup.record_result([0, 1, 2]) and cup.advance(), "Replayed result can be scored and advanced")
	check(cup.get_race_index() == 1 and cup.get_course_id() == 0 and not cup.has_result()
		and not cup.is_complete() and not cup.advance(), "Advance opens exactly the next race")
	check_standings(cup, [0, 1, 2], [3, 2, 1])
	var projection := cup.projected_standings([2, 1, 0])
	check(cup.projected_standings([2, 2, 0]).is_empty() and not cup.has_result()
		and cup.get_round_results() == [[0, 1, 2]], "Projection validates the order without scoring a round")
	check_standings(cup, [0, 1, 2], [3, 2, 1])
	check(cup.record_result([2, 1, 0]) and cup.is_complete() and not cup.advance(),
		"Scoring the final race completes the cup")
	check_standings(cup, [2, 0, 1], [4, 4, 4])
	check(projection == cup.get_standings() and cup.projected_standings([2, 1, 0]).is_empty(),
		"Projection uses the official countback and does not score a finished round twice")
	var rows := cup.get_standings()
	rows[0].points = 99
	rows.clear()
	check_standings(cup, [2, 0, 1], [4, 4, 4])

	check(not cup.start([1], [0, 1], 2) and not cup.start([1, 2], [0, 1], 2)
		and not cup.start([-1, 0], [0, 1], 2) and not cup.start(["1", 0], [0, 1], 2)
		and not cup.start([0, 1], [], 2) and not cup.start([0, 1], [1, 1], 2)
		and not cup.start([0, 1], [-1, 0], 2), "Start rejects malformed lineups and rosters")
	check(cup.is_complete() and cup.get_course_id() == 0, "Rejected starts preserve the completed cup")
	check(cup.replay() and not cup.is_complete(), "Replay can reopen the final race")
	check_standings(cup, [0, 1, 2], [3, 2, 1])
	check(cup.get_round_results() == [[0, 1, 2]] and cup.get_round_awards().is_empty(),
		"Replay removes only the current round result and its awards")
	check(cup.record_result([1, 2, 0]) and cup.is_complete(), "Replacement result completes the cup")
	check_standings(cup, [1, 0, 2], [5, 4, 3])
	check(cup.get_round_awards() == [
		{"rank": 1, "driver_id": 1, "points": 3},
		{"rank": 2, "driver_id": 2, "points": 2},
		{"rank": 3, "driver_id": 0, "points": 1},
	], "The current round reports awards in finish order")
	_check_restore(cup)
	_check_countback()

	check(cup.start([0, 0], [0], 2), "A fresh cup can reuse a course in its lineup")
	check(cup.get_race_index() == 0 and not cup.has_result(), "Starting a new cup resets progress")
	check_standings(cup, [0], [0])
	cup.reset()
	check(cup.get_race_index() == -1 and cup.get_course_id() == -1 and cup.get_lineup().is_empty()
		and cup.get_standings().is_empty() and not cup.has_result() and not cup.is_complete(),
		"Reset clears the entire session")

	if failures == 0:
		print("Championship checks passed")
	quit(1 if failures else 0)


func _check_restore(host: RefCounted) -> void:
	var guest := Championship.new()
	var previous: Array = host.get_round_results()
	var current: Array = previous.pop_back()
	check(guest.restore_round(host.get_lineup(), [2, 0, 1], 2, previous),
		"A guest can restore prior rounds from a host")
	previous[0].clear()
	check(guest.get_race_index() == 1 and guest.get_course_id() == 0 and not guest.has_result(),
		"Restore opens the next race and isolates its inputs")
	check_standings(guest, [0, 1, 2], [3, 2, 1])
	check(not guest.restore_round([1, 0], [2, 0, 1], 2, [[0, 1, 2], [1, 2, 0]])
		and not guest.restore_round([1, 0], [2, 0, 1], 2, [[0, 1, 1]])
		and not guest.restore_round([1, 0], [2, 0, 1], 2, ["invalid"]),
		"Restore rejects full or malformed prior race history")
	check(guest.get_round_results() == [[0, 1, 2]], "Rejected history is atomic")
	check(guest.record_result(current) and guest.get_standings() == host.get_standings(),
		"Host and guest agree after classifying the current race")
	var copy := guest.get_round_results()
	copy[0].reverse()
	copy.clear()
	check(guest.get_round_results() == [[0, 1, 2], [1, 2, 0]], "Round history reads are isolated")


func _check_countback() -> void:
	var cup := Championship.new()
	check(cup.restore_round([0, 1, 0], [0, 1, 2, 3], 2, [[0, 2, 1, 3], [1, 0, 2, 3]])
		and cup.record_result([2, 3, 1, 0]), "Score a tie on points and wins")
	check_standings(cup, [2, 0, 1, 3], [9, 8, 8, 5])

	check(cup.restore_round([0, 1], [0, 1, 2], 2, [[0, 1, 2]])
		and cup.record_result([1, 0, 2]), "Score matching finish counts")
	check_standings(cup, [1, 0, 2], [5, 5, 2])


func check_standings(cup: RefCounted, drivers: Array, points: Array) -> void:
	var expected: Array[Dictionary] = []
	for index in drivers.size():
		expected.append({"rank": index + 1, "driver_id": drivers[index], "points": points[index]})
	check(cup.get_standings() == expected, "Expected standings: %s" % [expected])


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
