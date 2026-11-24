extends RefCounted
## Championship state for the local game or LAN host. Use the same driver IDs in each race.

var _lineup: Array[int] = []
var _driver_ids: Array[int] = []
var _points := {}
var _race_index := -1
var _race_result: Array[int] = []


## Course IDs are indices into the caller's course catalog. Repeated courses are allowed.
## The driver list defines the tie order. A valid start replaces any existing championship.
func start(lineup: Array, driver_ids: Array, course_count: int) -> bool:
	if lineup.size() < 2 or driver_ids.is_empty():
		return false
	for course_id in lineup:
		if not (course_id is int) or course_id < 0 or course_id >= course_count:
			return false
	var starting_points := {}
	for driver_id in driver_ids:
		if not (driver_id is int) or driver_id < 0 or starting_points.has(driver_id):
			return false
		starting_points[driver_id] = 0

	_lineup.assign(lineup)
	_driver_ids.assign(driver_ids)
	_points = starting_points
	_race_index = 0
	_race_result.clear()
	return true


## Submit all drivers in official race order. First gets the field size in points and last gets one.
func record_result(order: Array) -> bool:
	if _race_index < 0 or has_result() or order.size() != _driver_ids.size():
		return false
	var seen := {}
	for driver_id in order:
		if not (driver_id is int) or not _points.has(driver_id) or seen.has(driver_id):
			return false
		seen[driver_id] = true

	_race_result.assign(order)
	_score_result(1)
	return true


## Replay the current race, removing only its points if it was already scored.
func replay() -> bool:
	if _race_index < 0:
		return false
	_score_result(-1)
	_race_result.clear()
	return true


## Once a race is scored, keep its points and move to the next course if there is one.
func advance() -> bool:
	if not has_result() or is_complete():
		return false
	_race_index += 1
	_race_result.clear()
	return true


func reset() -> void:
	_lineup.clear()
	_driver_ids.clear()
	_points.clear()
	_race_index = -1
	_race_result.clear()


func get_lineup() -> Array[int]:
	return _lineup.duplicate()


## The current zero-based race index, or -1 before start or after reset.
func get_race_index() -> int:
	return _race_index


func get_course_id() -> int:
	if _race_index < 0:
		return -1
	return _lineup[_race_index]


func has_result() -> bool:
	return not _race_result.is_empty()


func is_complete() -> bool:
	return has_result() and _race_index == _lineup.size() - 1


## Fresh rows in standings order, ranked by total points then the supplied driver order.
func get_standings() -> Array[Dictionary]:
	var driver_indices := range(_driver_ids.size())
	driver_indices.sort_custom(func(a: int, b: int) -> bool:
		var a_points: int = _points[_driver_ids[a]]
		var b_points: int = _points[_driver_ids[b]]
		if a_points == b_points:
			return a < b
		return a_points > b_points
	)

	var standings: Array[Dictionary] = []
	for index in driver_indices:
		var driver_id := _driver_ids[index]
		standings.append({"rank": standings.size() + 1, "driver_id": driver_id, "points": _points[driver_id]})
	return standings


func _score_result(direction: int) -> void:
	for place in _race_result.size():
		_points[_race_result[place]] += direction * (_race_result.size() - place)
