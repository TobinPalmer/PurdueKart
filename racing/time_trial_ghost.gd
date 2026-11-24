extends RefCounted
## Best completed Time Trial run for one route. The caller owns the race clock and lap count.

const SAMPLE_INTERVAL := 0.1
const MAX_DURATION := 3600.0
const REQUIRED_LAPS := 3
const DEFAULT_STORAGE := "user://time_trial_ghosts"
const MAGIC := 0x31475443 # CTG1
const HEADER_SIZE := 44
const SAMPLE_SIZE := 24
const MAX_SAMPLES := 36002
const MAX_SAMPLE_GAP := 0.25
const TRACK_PADDING := 24.0
const TIME_EPSILON := 0.000001


class Run:
	var times := PackedFloat64Array()
	var positions := PackedVector3Array()
	var headings := PackedFloat32Array()

	func append(elapsed: float, position: Vector3, heading: float) -> void:
		times.append(elapsed)
		positions.append(position)
		headings.append(heading)

	func last_time() -> float:
		return times[-1]


var _course_id := -1
var _route_hash := PackedByteArray()
var _track_bounds := AABB()
var _path := ""
var _best: Run
var _capture: Run
var _session_bests := {}


## Replaces the selected course and returns whether a valid best run was found.
## Use an empty storage directory to keep this instance's best runs in memory.
func set_course(course_id: int, route: PackedVector3Array, storage_dir := DEFAULT_STORAGE) -> bool:
	cancel()
	_best = null
	_course_id = -1
	_route_hash.clear()
	_path = ""
	if course_id < 0 or course_id > 0xFFFFFFFF or route.size() < 3:
		return false
	var bounds := AABB(route[0], Vector3.ZERO)
	var encoded := PackedByteArray()
	encoded.resize(route.size() * 12)
	for i in route.size():
		var point := route[i]
		if not point.is_finite():
			return false
		bounds = bounds.expand(point)
		encoded.encode_float(i * 12, point.x)
		encoded.encode_float(i * 12 + 4, point.y)
		encoded.encode_float(i * 12 + 8, point.z)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(encoded)
	_route_hash = hash.finish()
	_track_bounds = bounds.grow(TRACK_PADDING)
	_course_id = course_id
	if storage_dir.is_empty():
		_best = _session_bests.get(_session_key())
	else:
		_path = storage_dir.path_join("course-%d.ctg" % course_id)
		_best = _load_best()
	return _best != null


func begin(position: Vector3, heading: float) -> bool:
	cancel()
	if _course_id < 0 or not _valid_pose(position, heading):
		return false
	_capture = Run.new()
	_capture.append(0.0, position, wrapf(heading, -PI, PI))
	return true


## Takes the first pose at or after each sample interval. Call on each running physics tick.
func sample(elapsed: float, position: Vector3, heading: float) -> bool:
	if _capture == null or elapsed + TIME_EPSILON < _capture.last_time() + SAMPLE_INTERVAL:
		return false
	if not _valid_capture(elapsed, position, heading):
		cancel()
		return false
	_capture.append(elapsed, position, wrapf(heading, -PI, PI))
	return true


## Finishing consumes the capture. A matching or slower finish preserves the existing ghost.
## Returns true only when the new best is available for replay.
func finish(elapsed: float, position: Vector3, heading: float, completed_laps: int) -> bool:
	if _capture == null or completed_laps != REQUIRED_LAPS or elapsed >= get_best_time():
		cancel()
		return false
	if not _valid_capture(elapsed, position, heading):
		cancel()
		return false
	var run := _capture
	cancel()
	var angle := wrapf(heading, -PI, PI)
	if elapsed - run.last_time() <= TIME_EPSILON:
		if run.times.size() < 2:
			return false
		run.times[-1] = elapsed
		run.positions[-1] = position
		run.headings[-1] = angle
	else:
		run.append(elapsed, position, angle)

	if _path.is_empty():
		_session_bests[_session_key()] = run
	else:
		# Another instance may have published a faster run since we selected the course.
		var existing := _load_best()
		if existing != null and existing.last_time() <= elapsed:
			_best = existing
			return false
		if not _save_best(run):
			return false
	_best = run
	return true


func cancel() -> void:
	_capture = null


func get_best_time() -> float:
	return _best.last_time() if _best != null else INF


## Returns the stored start pose at zero and an empty dictionary after the ghost finishes.
func pose_at(elapsed: float) -> Dictionary:
	if _best == null or not is_finite(elapsed) or elapsed < 0.0 or elapsed > _best.last_time():
		return {}
	var low := 0
	var high := _best.times.size() - 1
	while high - low > 1:
		var middle := (low + high) >> 1
		if _best.times[middle] <= elapsed:
			low = middle
		else:
			high = middle
	var interval := _best.times[high] - _best.times[low]
	var blend := (elapsed - _best.times[low]) / interval
	var from := _best.positions[low]
	var to := _best.positions[high]
	if from.distance_squared_to(to) > pow(3.0 + interval * 45.0, 2.0):
		# Recovery can teleport the kart. Hold the old pose until the new sample.
		blend = 1.0 if elapsed >= _best.times[high] else 0.0
	return {
		"position": from.lerp(to, blend),
		"heading": wrapf(lerp_angle(_best.headings[low], _best.headings[high], blend), -PI, PI),
	}


func _valid_pose(position: Vector3, heading: float) -> bool:
	return position.is_finite() and _track_bounds.has_point(position) and is_finite(heading)


func _valid_capture(elapsed: float, position: Vector3, heading: float) -> bool:
	return is_finite(elapsed) and elapsed > 0.0 and elapsed <= MAX_DURATION and elapsed >= _capture.last_time() \
		and elapsed - _capture.last_time() <= MAX_SAMPLE_GAP and _capture.times.size() < MAX_SAMPLES \
		and _valid_pose(position, heading)


func _session_key() -> String:
	return "%d:%s" % [_course_id, _route_hash.hex_encode()]


func _load_best() -> Run:
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return null
	var length := file.get_length()
	if length < HEADER_SIZE + SAMPLE_SIZE * 2 or length > HEADER_SIZE + SAMPLE_SIZE * MAX_SAMPLES:
		return null
	var data := file.get_buffer(length)
	if data.size() != length or data.decode_u32(0) != MAGIC or data.decode_u32(4) != _course_id:
		return null
	var count := data.decode_u32(8)
	if length != HEADER_SIZE + SAMPLE_SIZE * count or data.slice(12, HEADER_SIZE) != _route_hash:
		return null

	var run := Run.new()
	for i in count:
		var offset := HEADER_SIZE + SAMPLE_SIZE * i
		var elapsed := data.decode_double(offset)
		var position := Vector3(data.decode_float(offset + 8), data.decode_float(offset + 12),
			data.decode_float(offset + 16))
		var heading := data.decode_float(offset + 20)
		if not is_finite(elapsed) or elapsed < 0.0 or elapsed > MAX_DURATION:
			return null
		if i == 0 and elapsed != 0.0:
			return null
		if i > 0 and (elapsed <= run.last_time() or elapsed - run.last_time() > MAX_SAMPLE_GAP):
			return null
		if not _valid_pose(position, heading) or absf(heading) > PI + TIME_EPSILON:
			return null
		run.append(elapsed, position, heading)
	return run


func _save_best(run: Run) -> bool:
	var path := ProjectSettings.globalize_path(_path)
	var result := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if result != OK:
		return false
	var temporary_path := "%s.%d.%d.tmp" % [path, OS.get_process_id(), get_instance_id()]
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return false
	var data := PackedByteArray()
	data.resize(HEADER_SIZE + SAMPLE_SIZE * run.times.size())
	data.encode_u32(0, MAGIC)
	data.encode_u32(4, _course_id)
	data.encode_u32(8, run.times.size())
	for i in _route_hash.size():
		data[12 + i] = _route_hash[i]
	for i in run.times.size():
		var offset := HEADER_SIZE + SAMPLE_SIZE * i
		var position := run.positions[i]
		data.encode_double(offset, run.times[i])
		data.encode_float(offset + 8, position.x)
		data.encode_float(offset + 12, position.y)
		data.encode_float(offset + 16, position.z)
		data.encode_float(offset + 20, run.headings[i])
	file.store_buffer(data)
	file.flush()
	result = file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temporary_path, path)
	if result != OK:
		DirAccess.remove_absolute(temporary_path)
	return result == OK
