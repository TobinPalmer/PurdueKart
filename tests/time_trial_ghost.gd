extends SceneTree
## Capture, interpolation, validation and persistence regression for Time Trial ghosts.

const Ghost := preload("res://racing/time_trial_ghost.gd")
const COURSE := 1
const ROUTE := [Vector3.ZERO, Vector3(100, 0, 0), Vector3(100, 0, 100), Vector3(0, 0, 100)]

var failures := 0


func _initialize() -> void:
	var storage := "user://ghost-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := storage.path_join("course-1.ctg")
	check_capture_and_load(storage)
	check_bad_files(storage, path)
	check_memory_only()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(storage))
	if failures == 0:
		print("Time Trial ghost checks passed")
	quit(1 if failures else 0)


func check_capture_and_load(storage: String) -> void:
	var ghost := Ghost.new()
	var route := PackedVector3Array(ROUTE)
	check(not ghost.begin(Vector3.ZERO, 0.0), "Capture requires a chosen course")
	check(not ghost.set_course(COURSE, route, storage) and ghost.get_best_time() == INF
		and ghost.pose_at(0.0).is_empty(), "A course with no saved run starts without a ghost")
	check(ghost.begin(Vector3.ZERO, deg_to_rad(179.0)), "Capture starts at time zero")
	check(not ghost.sample(0.05, Vector3(0.5, 0, 0), 0.0), "Subinterval samples are skipped")
	check(ghost.sample(0.1, Vector3(1, 0, 0), deg_to_rad(-179.0)), "Capture saves a pose at its cadence")
	check(ghost.sample(0.2, Vector3(50, 0, 0), 0.0), "Capture accepts a recovery teleport")
	check(ghost.finish(0.25, Vector3(51, 0, 0), 0.0, 3), "Three completed laps publish a run")
	var pose := ghost.pose_at(0.05)
	check(pose.get("position", Vector3.INF).is_equal_approx(Vector3(0.5, 0, 0))
		and is_equal_approx(absf(pose.get("heading", 0.0)), PI), "Replay interpolates across the heading wrap")
	check(ghost.pose_at(0.15).get("position") == Vector3(1, 0, 0)
		and ghost.pose_at(0.2).get("position") == Vector3(50, 0, 0), "Teleport intervals hold and then snap")
	check(ghost.pose_at(0.25).get("position") == Vector3(51, 0, 0)
		and ghost.pose_at(0.251).is_empty() and ghost.pose_at(NAN).is_empty() and ghost.pose_at(-0.01).is_empty(),
		"Replay includes the finish pose and rejects invalid queries")

	var reloaded := Ghost.new()
	check(reloaded.set_course(COURSE, route, storage) and reloaded.get_best_time() == 0.25
		and reloaded.pose_at(0.05) == pose, "A new instance reconstructs the same run from disk")
	check(not save_short_trial(ghost, 0.2, 2) and not save_short_trial(ghost, 0.25, 3)
		and not save_short_trial(ghost, 0.3, 3), "Partial, tied and slower runs preserve the ghost")
	check(ghost.get_best_time() == 0.25 and save_short_trial(reloaded, 0.2, 3),
		"A completed faster run replaces its course's ghost")
	check(not save_short_trial(ghost, 0.23, 3) and ghost.get_best_time() == 0.2,
		"A stale instance respects a faster run already written to disk")
	check(reloaded.set_course(COURSE, route, storage) and reloaded.get_best_time() == 0.2,
		"The replacement survives reload")


func check_bad_files(storage: String, path: String) -> void:
	var ghost := Ghost.new()
	var route := PackedVector3Array(ROUTE)
	var changed := route.duplicate()
	changed[0] += Vector3(0.01, 0, 0)
	check(not ghost.set_course(COURSE, changed, storage), "A route geometry change invalidates the saved ghost")
	var bytes := FileAccess.get_file_as_bytes(path)
	var damaged := bytes.duplicate()
	damaged.encode_u32(4, 99)
	check_rejected(ghost, storage, path, route, damaged, "Mismatched course ID")
	damaged = bytes.duplicate()
	damaged.encode_u32(8, 0xFFFFFFFF)
	check_rejected(ghost, storage, path, route, damaged, "Invalid sample count")
	damaged = bytes.duplicate()
	damaged.encode_double(Ghost.HEADER_SIZE + Ghost.SAMPLE_SIZE, 0.0)
	check_rejected(ghost, storage, path, route, damaged, "Repeated sample time")
	damaged = bytes.duplicate()
	damaged.encode_double(Ghost.HEADER_SIZE + Ghost.SAMPLE_SIZE, INF)
	check_rejected(ghost, storage, path, route, damaged, "Non-finite sample time")
	damaged = bytes.duplicate()
	damaged.encode_float(Ghost.HEADER_SIZE + 8, 9000.0)
	check_rejected(ghost, storage, path, route, damaged, "Position beyond the padded track")
	damaged = bytes.duplicate()
	damaged.encode_float(Ghost.HEADER_SIZE + 16, NAN)
	check_rejected(ghost, storage, path, route, damaged, "Non-finite coordinate")
	damaged = bytes.duplicate()
	damaged.encode_float(Ghost.HEADER_SIZE + 20, 10.0)
	check_rejected(ghost, storage, path, route, damaged, "Heading outside the normalized range")
	check_rejected(ghost, storage, path, route, bytes.slice(0, bytes.size() - 1), "Truncated ghost file")
	damaged.resize(Ghost.HEADER_SIZE + Ghost.SAMPLE_SIZE * Ghost.MAX_SAMPLES + 1)
	check_rejected(ghost, storage, path, route, damaged, "Oversized ghost file")
	check(save_short_trial(ghost, 0.2, 3) and ghost.set_course(COURSE, route, storage),
		"A valid finish replaces an invalid file")


func check_memory_only() -> void:
	var ghost := Ghost.new()
	var route := PackedVector3Array(ROUTE)
	check(not ghost.set_course(COURSE, route, "") and not ghost.begin(Vector3(INF, 0, 0), 0.0),
		"Capture rejects non-finite start positions")
	check(ghost.begin(Vector3.ZERO, 0.0) and not ghost.sample(0.5, Vector3.ONE, 0.0)
		and not ghost.finish(0.55, Vector3.ONE, 0.0, 3), "A missing sample interval invalidates the run")
	check(ghost.begin(Vector3.ZERO, 0.0), "A fresh capture can replace a rejected run")
	ghost.cancel()
	check(not ghost.finish(0.2, Vector3.ONE, 0.0, 3), "Cancelling discards the pending capture")
	check(save_short_trial(ghost, 0.2, 3), "An in-memory course can publish a new best")
	check(not ghost.set_course(0, route, "") and ghost.get_best_time() == INF,
		"Another course has its own slot even with identical route geometry")
	check(ghost.set_course(COURSE, route, "") and ghost.get_best_time() == 0.2,
		"Reselecting an in-memory course restores its best")


func save_short_trial(ghost: RefCounted, elapsed: float, laps: int) -> bool:
	ghost.begin(Vector3.ZERO, 0.0)
	ghost.sample(0.1, Vector3(1, 0, 0), 0.0)
	ghost.sample(0.2, Vector3(2, 0, 0), 0.0)
	return ghost.finish(elapsed, Vector3(3, 0, 0), 0.0, laps)


func check_rejected(ghost: RefCounted, storage: String, path: String, route: PackedVector3Array,
		data: PackedByteArray, label: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(data)
	file.close()
	check(not ghost.set_course(COURSE, route, storage) and ghost.get_best_time() == INF, label)


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
