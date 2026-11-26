extends RefCounted
## Championship state for the local game or LAN host. Use the same driver IDs in each race.

var _lineup: Array[int] = []
var _driver_ids: Array[int] = []
var _driver_indices := {}
var _race_index := -1
var _round_results: Array[Array] = []


## Course IDs are indices into the caller's course catalog. Repeated courses are allowed.
## A valid start replaces any existing championship.
func start(lineup: Array, driver_ids: Array, course_count: int) -> bool:
	return restore_round(lineup, driver_ids, course_count, [])


## Restore completed rounds from the authority and open the next round unscored.
## A malformed update leaves the existing championship intact.
func restore_round(lineup: Array, driver_ids: Array, course_count: int, prior_results: Array) -> bool:
	if lineup.size() < 2 or driver_ids.is_empty() or prior_results.size() >= lineup.size():
		return false
	for course_id in lineup:
		if not (course_id is int) or course_id < 0 or course_id >= course_count:
			return false
	var indices := {}
	for driver_id in driver_ids:
		if not (driver_id is int) or driver_id < 0 or indices.has(driver_id):
			return false
		indices[driver_id] = indices.size()
	for order in prior_results:
		if not (order is Array) or not _valid_order(order, indices):
			return false

	_lineup.assign(lineup)
	_driver_ids.assign(driver_ids)
	_driver_indices = indices
	_race_index = prior_results.size()
	_round_results.assign(prior_results.duplicate(true))
	return true


## Submit all drivers in official race order. First gets the field size in points and last gets one.
func record_result(order: Array) -> bool:
	if _race_index < 0 or has_result() or not _valid_order(order, _driver_indices):
		return false
	_round_results.append(order.duplicate())
	return true


## Replay the current race, removing only its result if it was already scored.
func replay() -> bool:
	if _race_index < 0:
		return false
	if has_result():
		_round_results.pop_back()
	return true


## Once a race is scored, keep its result and move to the next course if there is one.
func advance() -> bool:
	if not has_result() or is_complete():
		return false
	_race_index += 1
	return true


func reset() -> void:
	_lineup.clear()
	_driver_ids.clear()
	_driver_indices.clear()
	_race_index = -1
	_round_results.clear()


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
	return _race_index >= 0 and _round_results.size() > _race_index


func is_complete() -> bool:
	return has_result() and _race_index == _lineup.size() - 1


## Independent copy of the chronological finish orders, including the current race if scored.
func get_round_results() -> Array:
	return _round_results.duplicate(true)


## Points awarded in the current race, listed in finish order.
func get_round_awards() -> Array[Dictionary]:
	var awards: Array[Dictionary] = []
	if has_result():
		var order := _round_results[_race_index]
		for place in order.size():
			awards.append({"rank": place + 1, "driver_id": order[place], "points": order.size() - place})
	return awards


## Ties on points count back through wins, second places, and so on, then use the latest
## scored finish order. Before any scored race, the supplied roster breaks ties.
func get_standings() -> Array[Dictionary]:
	return _standings(_round_results)


## Treat the running order as this round's finish without scoring it.
func projected_standings(order: Array) -> Array[Dictionary]:
	if _race_index < 0 or has_result() or not _valid_order(order, _driver_indices):
		return []
	return _standings(_round_results + [order])


func _standings(orders: Array) -> Array[Dictionary]:
	var field_size := _driver_ids.size()
	var points := PackedInt32Array()
	points.resize(field_size)
	var latest_places := PackedInt32Array()
	latest_places.resize(field_size)
	var finishes: Array[PackedInt32Array] = []
	for index in field_size:
		var counts := PackedInt32Array()
		counts.resize(field_size)
		finishes.append(counts)
		latest_places[index] = index

	for order in orders:
		for place in order.size():
			var index: int = _driver_indices[order[place]]
			points[index] += field_size - place
			finishes[index][place] += 1
			latest_places[index] = place

	var driver_indices := range(field_size)
	driver_indices.sort_custom(func(a: int, b: int) -> bool:
		if points[a] != points[b]:
			return points[a] > points[b]
		for place in field_size:
			if finishes[a][place] != finishes[b][place]:
				return finishes[a][place] > finishes[b][place]
		if latest_places[a] != latest_places[b]:
			return latest_places[a] < latest_places[b]
		return a < b
	)

	var standings: Array[Dictionary] = []
	for index in driver_indices:
		standings.append({"rank": standings.size() + 1, "driver_id": _driver_ids[index], "points": points[index]})
	return standings


static func _valid_order(order: Array, indices: Dictionary) -> bool:
	if order.size() != indices.size():
		return false
	var seen := {}
	for driver_id in order:
		if not (driver_id is int) or not indices.has(driver_id) or seen.has(driver_id):
			return false
		seen[driver_id] = true
	return true
