extends SceneTree

const Battle := preload("res://racing/battle_round.gd")
const CourseRoute := preload("res://map/course_route.gd")
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(326847)
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	for mode in Battle.TITLES.size():
		game.ui.battle_requested.emit(mode, 2)
		_check(game.state == "grid" and game.cameras.size() == 2, "Battle starts with two views")
		_check(game.battle.visible and not game.campus.visible and not game.pads.visible, "Arena replaces the race scene")
		if mode == 0:
			await physics_frame
			_check_scaled_layout(game.battle)
		for kart in game.karts:
			kart._bot = true
		var go: float = game.countdown
		game._physics_process(go + 0.01)
		# A battle won by a knockout late on holds its live view a moment longer before results.
		for _tick in int((Battle.DURATION + game.BATTLE_RESULTS_HOLD) * 60.0 + 10.0):
			game._physics_process(1.0 / 60.0)
			if game.state == "results":
				break
		_check(game.state == "results", "Battle reaches a classification")
		var arena_named := false
		for label: Label in game.ui._content.find_children("*", "Label", false, false):
			arena_named = arena_named or label.text == Battle.Arena.TITLE.to_upper()
		_check(arena_named, "Battle results display the active arena title")
		var order: Array = game.battle.rules.get_standings()
		_check(order[0].points > 0, "%s awards points to a driving kart" % Battle.TITLES[mode])
		game.ui.restart_requested.emit()
		_check(game.state == "grid" and is_equal_approx(game.battle.rules.get_time_left(), Battle.DURATION), "Replay resets clock")
		_check(game.battle.rules.get_standings()[0].points == 0, "Replay resets score")
		game.ui.menu_requested.emit()
		_check(game.state == "menu" and game.campus.visible and not game.battle.visible, "Menu restores campus")
		await process_frame
	game.queue_free()
	await create_timer(0.15).timeout
	if _errors == 0:
		print("Battle flow checks passed")
	quit(int(_errors > 0))


func _check_scaled_layout(battle: Node3D) -> void:
	var arena: Node3D = battle.arena
	var fountain := arena.get_node_or_null("EngineeringFountain/FountainSpray")
	var landmarks := arena.get_node_or_null("EngineeringMallLandmarks")
	_check(fountain is GPUParticles3D and landmarks != null and landmarks.get_child_count() > 0,
		"Battle assembles the Engineering Fountain and its surrounding campus buildings")
	var lane_scale := Battle.CourseRoute.WORLD_SCALE
	var road_point: Vector3 = arena.route[1]
	var ray := PhysicsRayQueryParameters3D.create(road_point + Vector3.UP,
		road_point + Vector3.DOWN, Battle.Arena.CAMERA_COLLISION_MASK)
	var hit := arena.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(not hit.is_empty() and road_point.distance_to(hit.position) < 0.025,
		"Battle kart route and scaled asphalt collision share the same height")
	var ring: Vector3 = arena.item_positions[0]
	var marker: MeshInstance3D = battle._items[0]
	_check(marker.global_position.is_equal_approx(ring + Vector3.UP * (0.66 * lane_scale)),
		"Battle item visual floats above the scaled collection point")
	_check(is_equal_approx(arena.route_widths[0], (8.65 + CourseRoute.ROAD_HALF_WIDTH_GAIN) * lane_scale)
		and is_equal_approx(arena.glide_span, 30.0 * lane_scale),
		"Battle road width and glide span use the same scale")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
