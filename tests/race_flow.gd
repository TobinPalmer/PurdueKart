extends SceneTree
## Integration smoke test: both local views, inputs, race clock, pause, results and replay.
var game
var failures := 0
func check(ok:bool, message:String):
	if not ok:
		push_error(message)
		failures += 1

func _initialize():
	call_deferred("run")

func trigger(device:int, strength:float):
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = JOY_AXIS_TRIGGER_RIGHT
	event.axis_value = strength
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_controllers():
	var pads: Array[int] = [9]
	game._assign_pads(pads)
	trigger(9, 0.75)
	check(game.controls(0)[0] == 0 and game.controls(1)[0] == 0.75, "Single pad drives P2")
	pads.append(3)
	game._assign_pads(pads)
	trigger(3, 0.25)
	check(game.controls(0)[0] == 0.25 and game.controls(1)[0] == 0.75,
		"Connecting another pad preserves P2's controller")
	pads.erase(9)
	game._assign_pads(pads)
	check(game.controls(0)[0] == 0 and game.controls(1)[0] == 0.25,
		"Remaining split-screen controller drives P2")
	trigger(9, 0.0)
	trigger(3, 0.0)
	game._assign_pads(Input.get_connected_joypads())

func key(code: Key, pressed: bool):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_split_keyboard():
	var first = game.karts[0]
	var second = game.karts[1]
	var first_progress: float = first.progress
	key(KEY_W, true)
	for frame in 60:
		game._physics_process(1.0 / 60.0)
	check(first.speed > 10.0 and first.progress > first_progress + 3.0 and second.speed < 0.1,
		"W accelerates only the first split-screen kart")
	key(KEY_D, true)
	key(KEY_SPACE, true)
	game._physics_process(1.0 / 60.0)
	check(first.drifting and not second.drifting, "Steer and Drift affect only the first kart")
	game.refresh_hud()
	check(game.ui._hud[0].pace_label.text == "DRIFT" and game.ui._hud[1].pace_label.text.is_empty(),
		"Only the drifting driver sees their charge")
	first.drift_charge = first.MIN_DRIFT_CHARGE
	game.refresh_hud()
	check(game.ui._hud[0].pace_label.text == "BOOST READY", "HUD shows the first boost threshold")
	first.drift_charge = first.FULL_DRIFT_CHARGE
	game.refresh_hud()
	check(game.ui._hud[0].pace_label.text == "FULL CHARGE", "HUD shows the full boost threshold")
	key(KEY_SPACE, false)
	key(KEY_D, false)
	key(KEY_W, false)

	first.item_name = "Turbo"
	second.item_name = "Turbo"
	second.reserve_item_name = "Grip"
	game.refresh_hud()
	check(game.ui._hud[0].reserve_item.text == "—" and game.ui._hud[1].reserve_item.text == "Grip",
		"Split-screen shows each player's reserve independently")
	key(KEY_ENTER, true)
	game._physics_process(1.0 / 60.0)
	game.refresh_hud()
	check(first.drift_charge == 0.0 and game.ui._hud[0].pace_label.text == "BOOST",
		"Releasing a charged drift switches the HUD to boost")
	check(second.boost_time > 0.0 and second.item_name == "Grip" and first.item_name == "Turbo"
		and game.ui._hud[1].item.text == "Grip" and game.ui._hud[1].reserve_item.text == "—",
		"Enter uses only the second player's item and updates their queue")
	key(KEY_ENTER, false)

func run():
	var original_frame_limit := Engine.max_fps
	Engine.max_fps = 0
	game = load("res://main.tscn").instantiate()
	var record_path := "user://race_flow_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var saved := ConfigFile.new()
	saved.set_value("best_time", "0", "invalid")
	saved.set_value("best_time", "1", 1.0)
	check(saved.save(record_path) == OK, "Create isolated course records")
	game.records_path = record_path
	root.add_child(game)
	await process_frame
	check(game.state == "menu","Initial menu")
	var menu_focus := root.gui_get_focus_owner()
	game.ui._join_dialog()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	check(game.ui._overlay == null and root.gui_get_focus_owner() == menu_focus,
		"Escape closes address entry and returns focus to the menu")
	game.ui.show_network_status("Waiting for a driver")
	game.state = "network"
	root.push_input(escape)
	check(game.state == "menu" and game.ui._overlay == null,
		"Escape cancels the connection and returns to the menu")
	for track in range(game.campus.titles.size()):
		game.ui.start_requested.emit(track,2)
		check(Engine.max_fps == 60, "Split-screen caps rendering at 60 FPS")
		if track == 0: check_controllers()
		check(game.karts.size()==6 and game.cameras.size()==2,"Split-screen grid")
		check(game.ui._minimaps.size() == 2 and game.ui._minimaps[0].local_index == 0
			and game.ui._minimaps[1].local_index == 1, "Each split-screen minimap follows its own driver")
		var recovering_kart = game.karts[1]
		var other_view: Transform3D = game.cameras[0].transform
		recovering_kart.heading += PI
		game.update_camera(1, 1.0)
		recovering_kart.step(1.0/60, 0.0, 0.0, false, false, true)
		game.update_camera(1, 1.0/60)
		check(game.cameras[1].is_position_in_frustum(recovering_kart.position + Vector3.UP),
			"Recovery from facing backward keeps the kart in view on track %d" % track)
		check(game.cameras[0].transform == other_view, "Recovery preserves the other driver's view")
		game.finish_times = {0: 60.0, 1: 60.0}
		game.refresh_hud()
		check(game.ui._hud[0].place.text == "1ST" and game.ui._hud[1].place.text == "2ND",
			"Same-frame finishers have distinct places in grid order")
		game.finish_times.clear()
		for i in range(185): game._physics_process(1.0/60)
		Input.action_press("ui_cancel")
		var pause := InputEventAction.new()
		pause.action="ui_cancel"
		pause.pressed=true
		game._input(pause)
		check(game.state=="paused","Pause")
		var before:float=game.elapsed
		game._physics_process(1)
		check(before==game.elapsed,"Paused clock")
		game.ui.resume_requested.emit()
		Input.action_release("ui_cancel")
		if track == 0: check_split_keyboard()
		for kart in game.karts: kart._bot=true
		for i in range(14400):
			game._physics_process(1.0/60)
			if game.state=="results": break
		check(game.state=="results" and game.finish_times.has(0) and game.finish_times.has(1),"Both players classified on track %d" % track)
		if track == 0:
			check(game.ui._page == "results", "A damaged course record allows results to open")
			check(saved.load(record_path) == OK, "Load the updated records from disk")
			var best: Variant = saved.get_value("best_time", "0")
			check(best is float and is_equal_approx(best, minf(game.finish_times[0], game.finish_times[1])),
				"Store the faster split-screen finish for Bell Tower Circuit")
		game.ui.restart_requested.emit()
		check(game.state=="grid" and game.elapsed==0,"Fresh restart")
		check(Engine.max_fps == 60, "Split-screen replay retains the frame limit")
		game.ui.menu_requested.emit()
		check(game.state=="menu" and game.karts.is_empty(),"Return to menu")
		check(Engine.max_fps == 0, "Returning to the menu restores the unlimited frame rate")
	game.start_race(0,1)
	check(game.cameras.size()==1,"Solo view")
	var solo_pads: Array[int] = [9]
	game._assign_pads(solo_pads)
	trigger(9, 0.75)
	check(game.controls(0)[0] == 0.75, "Single pad drives the solo kart")
	trigger(9, 0.0)
	game.open_menu()
	game.ui.time_trial_requested.emit(1)
	check(game.karts.size() == 1 and game.cameras.size() == 1 and not game.pads.visible,
		"Time Trial starts a single-driver course without pickup stations")
	check(not game.karts[0].pickups_enabled and game.karts[0].item_name == "Turbo"
		and game.karts[0].reserve_item_name == "Turbo", "Time Trial starts with a fixed boost allowance")
	game.karts[0]._bot = true
	for frame in 14400:
		game._physics_process(1.0 / 60.0)
		if game.state == "results":
			break
	check(game.state == "results" and game._trial_laps.size() == 3
		and game.records.has_section_key("time_trial", "1"), "Time Trial records all three splits and a separate best")
	game.ui.restart_requested.emit()
	check(game._time_trial and game.karts.size() == 1 and game._trial_laps.is_empty(),
		"Time Trial replay resets the timer and splits while retaining the mode")
	game.open_menu()
	check(not game._time_trial and game.pads.visible, "Leaving Time Trial restores race pickups")
	game.records_path = ""
	game.ui.championship_requested.emit(1, 2)
	check(game.course == 1 and game.cameras.size() == 2 and game._championship.get_race_index() == 0,
		"Grand Prix starts on the selected course in split-screen")
	var line: float = game.karts[0].get_route_length() * 3.0
	game.elapsed = 91.0
	game.karts[0].progress = line + 0.1
	game.karts[1].progress = line + 0.3
	check(game._grand_prix_finish_time(game.karts[1], line - 0.1, 1.0 / 60.0)
		< game._grand_prix_finish_time(game.karts[0], line - 0.3, 1.0 / 60.0),
		"Grand Prix orders same-tick crossings by crossing time and not driver ID")
	game.finish_times = {0: 91.0, 1: 93.0, 4: 94.0, 3: 95.0, 2: 96.0}
	game.elapsed = 100.0
	check(not game._grand_prix_finished(), "Grand Prix lets the field race after both players finish")
	game.elapsed = 108.0
	check(game._grand_prix_finished(), "Grand Prix classifies the field after the finish window")
	game.end_race()
	check(game._championship.get_standings()[0].points == 6 and game.ui._page == "results",
		"Grand Prix applies points and shows standings")
	game.ui.championship_advance_requested.emit()
	check(game.state == "grid" and game.course == 0 and game._championship.get_race_index() == 1,
		"Grand Prix advances to the next course")
	check(game.karts[4].progress > game.karts[5].progress and game.karts[4].progress > game.karts[2].progress,
		"Grand Prix uses the previous finish order for the next starting grid")
	game.finish_times = {0: 250.0, 1: 251.0}
	game.end_race()
	check(game._championship.is_complete() and game._championship.get_standings()[0].points == 12,
		"Grand Prix retains points across races")
	var final_seed: int = game.karts[0].pickup_seed
	game.ui.restart_requested.emit()
	check(game.karts[0].pickup_seed == final_seed, "Replaying a Grand Prix round preserves its pickup deck")
	check(game.state == "grid" and game._championship.get_standings()[0].points == 6,
		"Replaying the final race rolls back only the final race's points")
	game.finish_times = {0: 90.0, 1: 91.0}
	game.end_race()
	game.ui.championship_restart_requested.emit()
	check(game.course == 1 and game._championship.get_race_index() == 0 and game._championship.get_standings()[0].points == 0,
		"A new Grand Prix starts on the original course with fresh points")
	game.open_menu()
	check(game._championship.get_race_index() == -1 and game.ui._track == 1, "Leaving Grand Prix restores the starting course selection")
	game.queue_free()
	await create_timer(0.4).timeout
	game = load("res://main.tscn").instantiate()
	game.records_path = record_path
	root.add_child(game)
	check(game.records.get_value("best_time", "0") == saved.get_value("best_time", "0")
		and game.records.get_value("best_time", "1") == 1.0,
		"Restart restores both courses and preserves a faster Union Run record")
	Engine.max_fps = 45
	game.start_race(0, 2)
	check(Engine.max_fps == 45, "Split-screen preserves an existing lower frame limit")
	game.open_menu()
	Engine.max_fps = 120
	game.start_race(0, 2)
	check(Engine.max_fps == 60, "Split-screen lowers an existing higher frame limit")
	game.queue_free()
	await create_timer(0.4).timeout
	check(Engine.max_fps == 120, "Scene teardown restores the previous frame limit")
	Engine.max_fps = original_frame_limit
	check(DirAccess.remove_absolute(record_path) == OK, "Clean up isolated course records")
	print("Race flow verification failures: ",failures)
	quit(1 if failures else 0)
