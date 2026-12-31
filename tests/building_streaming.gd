extends SceneTree
## Finished buildings load near the cameras only, and never pop in within sight.

const Campus := preload("res://map/campus.gd")
const Buildings := preload("res://map/purduemap_buildings.gd")
const CourseRoute := preload("res://map/course_route.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var whole := Campus.new()
	root.add_child(whole)
	var near := Campus.new()
	root.add_child(near)
	var camera := Camera3D.new()
	root.add_child(camera)
	var cameras: Array[Camera3D] = [camera]
	near.stream_around(cameras)
	near.set_process(false)
	for course: int in [0, 1, 9]:
		whole.build(course)
		near.build(course)
		var all := whole._exports
		var some := near._exports
		_check(near.route == whole.route, "Streaming leaves the route alone")
		_check(near._landmarks.keys() == whole._landmarks.keys()
			and near._landmarks.has("purdue_memorial_union") == (course == 1)
			and near._landmarks.has("walc") == (course == 0), "Course %d mounts just its own landmarks" % course)
		var most := 0
		var total := _mounted(all)
		for point in near.route:
			camera.position = point
			some.stream([point])
			most = maxi(most, _mounted(some))
			for index in all.buildings.size():
				if not all._nodes[index]:
					_check(not some._nodes[index], "Streaming only mounts what the lap can see")
					continue
				var bounds := some._plan_bounds(index)
				var gap := (bounds.get_center() * CourseRoute.WORLD_SCALE).distance_to(Vector2(point.x, point.z))
				if gap <= some._sight(bounds) + Buildings.RANGE_MARGIN:
					_check(some._nodes[index] != null, "%s is up while in sight" % some.buildings[index].id)
		_check(most <= total, "Streaming never holds more than the lap needs")
		print("Course %d holds at most %d of %d buildings, of %d on campus" % [course, most, total, all.buildings.size()])
	near.release_all()
	_check(_mounted(near._exports) == 0 and near._content == null, "Leaving the campus frees its course and buildings")
	near.build(0)
	_check(_mounted(near._exports) > 0, "The course comes back with its buildings")
	await process_frame
	whole.free()
	near.free()
	camera.free()
	await _check_game()
	print("Building streaming failures: ", _failures)
	quit(int(_failures > 0))


func _check_game() -> void:
	var game = load("res://main.tscn").instantiate()
	for path in ["records_path", "graphics_path", "handling_path", "drivers_path"]:
		game.set(path, "")
	root.add_child(game)
	await process_frame
	for tick in 90:
		game._physics_process(1.0 / 60.0)
	_check(game.state == "menu" and not game.screens.visible, "The menu stops drawing the course it covers")
	game.start_race(0, 1)
	_check(game.screens.visible, "A race draws its course")
	game.start_battle(0, 1)
	_check(game.campus._content == null and _mounted(game.campus._exports) == 0, "A battle frees the race course")
	_check(not game.battle.arena.route.is_empty(), "A battle builds its arena")
	game.start_race(0, 1)
	_check(game.battle.arena.route.is_empty(), "A race frees the battle arena")
	_check(game.campus._content != null and _mounted(game.campus._exports) > 0, "The race gets its course back")
	game.start_battle(1, 2)
	_check(not game.battle.arena.route.is_empty(), "The arena comes back for another battle")
	game.open_menu()
	_check(game.campus.visible and game.campus._content != null, "The menu returns to the course")
	game.free()


func _mounted(exports: Buildings) -> int:
	return exports._nodes.filter(func(node): return node != null).size()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		if _failures <= 20:
			push_error(message)
