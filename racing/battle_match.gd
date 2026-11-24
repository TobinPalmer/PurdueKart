extends RefCounted
## Rules for the arena simulation. The race authority owns all mutations.

enum Mode { PENNANT, CHECKPOINT, COLLECTION }

const HIT_GUARD_SECONDS := 0.85

var _mode := -1
var _duration := 0.0
var _checkpoint_count := 0
var _starting_shields := 0
var _time_left := 0.0
var _active_drivers := 0
var _driver_ids: Array[int] = []
var _drivers := {}
var _collected := {}


## Checkpoint mode needs at least two ordered gates. Driver IDs stay fixed for a replay.
func start(mode: int, driver_ids: Array, duration_seconds: float, checkpoint_count := 0,
		starting_shields := 3) -> bool:
	if mode not in [Mode.PENNANT, Mode.CHECKPOINT, Mode.COLLECTION] or driver_ids.size() < 2:
		return false
	if not is_finite(duration_seconds) or duration_seconds <= 0.0:
		return false
	if (mode == Mode.PENNANT and starting_shields < 1) or (mode == Mode.CHECKPOINT and checkpoint_count < 2):
		return false

	var seen := {}
	for driver_id in driver_ids:
		if not (driver_id is int) or driver_id < 0 or seen.has(driver_id):
			return false
		seen[driver_id] = true

	_mode = mode
	_duration = duration_seconds
	_checkpoint_count = checkpoint_count
	_starting_shields = starting_shields if mode == Mode.PENNANT else 0
	_driver_ids.assign(driver_ids)
	return replay()


## Advance only during live play. Returns true on the tick that expires the match.
func advance_time(delta_seconds: float) -> bool:
	if not is_active() or not is_finite(delta_seconds) or delta_seconds <= 0.0:
		return false
	_time_left = maxf(_time_left - delta_seconds, 0.0)
	if is_zero_approx(_time_left):
		_time_left = 0.0
	return is_complete()


## A qualifying hit awards one point and removes one shield. Zero shields eliminates the target.
## The caller must confirm contact and opposing driver IDs before submitting a hit.
func report_hit(attacker_id: int, target_id: int) -> bool:
	if not is_active() or _mode != Mode.PENNANT or attacker_id == target_id:
		return false
	if not _drivers.has(attacker_id) or not _drivers.has(target_id):
		return false
	var attacker: Dictionary = _drivers[attacker_id]
	var target: Dictionary = _drivers[target_id]
	if attacker.shields == 0 or target.shields == 0 or _time_left > target.vulnerable_at:
		return false

	attacker.points += 1
	target.shields -= 1
	target.vulnerable_at = _time_left - HIT_GUARD_SECONDS
	if target.shields == 0:
		_active_drivers -= 1
	return true


## Each gate scores one point. Drivers must hit the gates in order, starting at index zero.
func reach_checkpoint(driver_id: int, checkpoint_index: int) -> bool:
	if not is_active() or _mode != Mode.CHECKPOINT or not _drivers.has(driver_id):
		return false
	var driver: Dictionary = _drivers[driver_id]
	if checkpoint_index != driver.next_checkpoint:
		return false
	driver.points += 1
	driver.next_checkpoint = (checkpoint_index + 1) % _checkpoint_count
	return true


## Each token spawn has a unique nonnegative ID. The caller validates physical contact.
func collect(driver_id: int, token_id: int) -> bool:
	if not is_active() or _mode != Mode.COLLECTION or not _drivers.has(driver_id):
		return false
	if token_id < 0 or _collected.has(token_id):
		return false
	_collected[token_id] = true
	_drivers[driver_id].points += 1
	return true


func is_active() -> bool:
	return _mode >= 0 and not is_complete()


func is_complete() -> bool:
	return _mode >= 0 and (_time_left <= 0.0 or (_mode == Mode.PENNANT and _active_drivers <= 1))


## Early elimination leaves the original time remaining available to the results screen.
func get_time_left() -> float:
	return _time_left


func get_mode() -> int:
	return _mode


## Fresh rows. Pennant survivors rank ahead of eliminated drivers. Points, shields and ID break ties.
## Shields and next_checkpoint are zero for modes that do not use those fields.
func get_standings() -> Array[Dictionary]:
	var standings: Array[Dictionary] = []
	for driver_id in _driver_ids:
		var driver: Dictionary = _drivers[driver_id]
		standings.append({
			"rank": 0,
			"driver_id": driver_id,
			"points": driver.points,
			"shields": driver.shields,
			"next_checkpoint": driver.next_checkpoint,
		})
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (a.shields > 0) != (b.shields > 0):
			return a.shields > 0
		if a.points != b.points:
			return a.points > b.points
		if a.shields != b.shields:
			return a.shields > b.shields
		return a.driver_id < b.driver_id
	)
	for index in standings.size():
		standings[index].rank = index + 1
	return standings


func replay() -> bool:
	if _mode < 0:
		return false
	_time_left = _duration
	_active_drivers = _driver_ids.size()
	_drivers.clear()
	_collected.clear()
	for driver_id in _driver_ids:
		_drivers[driver_id] = {
			"points": 0,
			"shields": _starting_shields,
			"vulnerable_at": _duration,
			"next_checkpoint": 0,
		}
	return true


func reset() -> void:
	_mode = -1
	_duration = 0.0
	_checkpoint_count = 0
	_starting_shields = 0
	_time_left = 0.0
	_active_drivers = 0
	_driver_ids.clear()
	_drivers.clear()
	_collected.clear()
