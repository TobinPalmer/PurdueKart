extends SceneTree

const Battle := preload("res://racing/battle_round.gd")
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
		for kart in game.karts:
			kart._bot = true
		var go: float = game.countdown
		game._physics_process(go + 0.01)
		for _tick in int(Battle.DURATION * 60.0 + 10.0):
			game._physics_process(1.0 / 60.0)
			if game.state == "results":
				break
		_check(game.state == "results", "Battle reaches a classification")
		var order: Array = game.battle.rules.get_standings()
		_check(order[0].points > 0, "%s awards points to a driving kart" % Battle.TITLES[mode])
		game.ui.restart_requested.emit()
		_check(game.state == "grid" and is_equal_approx(game.battle.rules.get_time_left(), Battle.DURATION), "Replay resets clock")
		_check(game.battle.rules.get_standings()[0].points == 0, "Replay resets score")
		game.ui.menu_requested.emit()
		_check(game.state == "menu" and game.campus.visible and not game.battle.visible, "Menu restores campus")
		await process_frame
	game.queue_free()
	await process_frame
	if _errors == 0:
		print("Battle flow checks passed")
	quit(int(_errors > 0))


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
