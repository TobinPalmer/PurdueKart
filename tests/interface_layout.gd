extends SceneTree
## Verifies menu focus, the menu page flow and split HUD placement through a live viewport aspect change.

const Campus := preload("res://map/campus.gd")
const Interface := preload("res://ui/interface.gd")
const Presentation := preload("res://presentation.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const ResultsBoard := preload("res://ui/results_board.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(1080, 2340)]
## Long enough for the results guide bar to fade in and start taking presses.
const RESULTS_BAR_WAIT := 1.1
## Long enough for a page slide and the springy tile pop-in to settle.
const SETTLE := 0.6

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = SIZES[0]
	root.add_child(viewport)
	var ui := Interface.new()
	viewport.add_child(ui)
	var campus := Campus.new()
	ui.set_course_previews(campus.course_previews())
	ui.show_menu(campus.titles)
	await create_timer(SETTLE).timeout
	for glyph in "←→◀▶":
		_check(ui._heading_font.has_char(glyph.unicode_at(0)), "heading font includes " + glyph)
	campus.free()
	ui.set_racer_selection(
		PackedInt32Array([DriverRoster.PETE, 9]),
		PackedInt32Array([KartCatalog.TEAM_KART, KartCatalog.TEAM_KART]),
		PackedInt32Array([KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT]))
	for resolution in SIZES:
		viewport.size = resolution
		await process_frame
		await process_frame
		_check_focus(viewport, ui._content, "menu")
		_check_controls_fit(viewport, ui._content, "menu")
		_check_clear_of_bar(ui, "menu")

	ui._show_courses("vs")
	await create_timer(SETTLE).timeout
	var selected := ui._course_panel.get_node_or_null("Course%d" % ui._track) as Control
	_check(selected != null and selected.has_node("Route") and selected.has_node("Laps") and selected.has_node("Check"),
		"course cards show the route and lap tab, and the selected course has a check")
	_check(viewport.gui_get_focus_owner() == selected, "course select focuses the selected course")
	_check(ui._content.find_child("Cup0", true, false) != null and ui._content.find_child("Cup1", true, false) != null,
		"course select offers both cups")
	for resolution in SIZES:
		viewport.size = resolution
		await process_frame
		await process_frame
		_check_focus(viewport, ui._content, "course select")
		_check_controls_fit(viewport, ui._content, "course select")
		_check_clear_of_bar(ui, "course select")
	_joypad_press(viewport, JOY_BUTTON_B)
	await create_timer(SETTLE).timeout
	_check(ui._menu_page == "title" and ui._menu_stack.is_empty(), "Controller Back returns from course select to the title")

	var launch := viewport.gui_get_focus_owner()
	_joypad_press(viewport, JOY_BUTTON_DPAD_UP)
	_check(viewport.gui_get_focus_owner() != launch, "Controller D-pad moves between menu controls")

	_press(ui._content.find_child("MenuOptions", true, false) as BaseButton)
	await create_timer(SETTLE).timeout
	_check(ui._menu_page == "options", "Options opens its own page")
	var handling := ui._content.find_child("MenuHandling", true, false) as Button
	handling.grab_focus()
	handling.pressed.emit()
	_check_focus(viewport, ui._overlay, "handling")
	_check_controls_fit(viewport, ui._overlay, "handling")
	_check_overlay_clear_of_bar(ui, "handling")
	_check_dialog_chrome(ui, "handling")
	_check(ui._content.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED,
		"modal disables focus below it")
	_check(ui._content.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED,
		"modal disables pointer input below it")
	_joypad_press(viewport, JOY_BUTTON_B)
	_check(viewport.gui_get_focus_owner() == handling, "Controller Back restores the original menu control")

	for dialog: Callable in [ui._show_graphics.bind(false), ui._show_controls, ui._join_dialog,
			ui.show_network_status.bind("Waiting for a driver")]:
		dialog.call()
		var dialog_name := "%s dialog" % ui._overlay_title
		_check_focus(viewport, ui._overlay, dialog_name)
		_check_overlay_clear_of_bar(ui, dialog_name)
		_check_dialog_chrome(ui, dialog_name)
		ui.hide_pause()
	ui._show_controls()
	_check_controls_fit(viewport, ui._overlay, "controls")
	ui.hide_pause()
	for page: Callable in [ui._show_engine_classes, ui._grand_prix_menu, ui._battle_menu]:
		page.call()
		await create_timer(SETTLE).timeout
		var page_name: String = ui._menu_page
		_check(ui._overlay == null and ui._page == "menu", "%s opens as a menu page" % page_name)
		_check_focus(viewport, ui._content, page_name)
		_check_controls_fit(viewport, ui._content, page_name)
		_check_clear_of_bar(ui, page_name)
	await _check_menu_flow(viewport, ui)

	ui._choose_players(2)
	ui._show_drivers(0)
	await process_frame
	var setup := ui._overlay.get_node("RacerSelect")
	var first := setup.get_node("Player1") as Button
	var second := setup.get_node("Player2") as Button
	_check(first.get_node(first.focus_neighbor_left) == second
		and second.get_node(second.focus_neighbor_right) == first, "racer tabs wrap in player order")
	_check_focus(viewport, ui._overlay, "racer setup")
	var pick := viewport.gui_get_focus_owner()
	_check(pick != null and ui._menu_bar.title == str(pick.get("caption")), "racer setup titles the guide bar with the focused pick")
	for resolution in SIZES:
		viewport.size = resolution
		await process_frame
		await process_frame
		_check_focus(viewport, ui._overlay, "racer setup")
		_check_overlay_clear_of_bar(ui, "racer setup")
	viewport.size = SIZES[0]
	await process_frame
	ui._menu_bar.accept_pressed.emit()
	await process_frame
	_check(_racer_setup_open(ui) and setup.get("_slot") == 1, "OK on Player 1's racer setup passes it to Player 2")
	_check_focus(viewport, ui._overlay, "player 2 racer setup")
	ui._menu_bar.back_pressed.emit()
	await process_frame
	_check(_racer_setup_open(ui) and setup.get("_slot") == 0, "Back on Player 2's racer setup returns to Player 1")
	ui.hide_pause()

	var hud_sizes := SIZES.duplicate()
	hud_sizes.reverse()
	for players: int in [1, 2]:
		ui.show_race(players)
		# The first digit pops in step with the gantry lights, above the fading page curtain.
		ui.banner("3")
		var curtain: ColorRect = ui._curtain
		for player in players:
			_check(not is_instance_valid(curtain) or ui._hud[player].banner.z_index > curtain.z_index,
				"player %d countdown digit draws under the page curtain" % [player + 1])
		await create_timer(0.4).timeout
		for player in players:
			_check(ui._hud[player].banner.z_index == 0, "player %d countdown banner stays above the race page" % [player + 1])
		for resolution in hud_sizes:
			viewport.size = resolution
			await process_frame
			var cell_size := Vector2(resolution) / Vector2(1, players)
			for player in players:
				var cell := Rect2(Vector2(0, player) * cell_size, cell_size)
				var fields := ui._hud[player]
				for control: Control in [fields.place, fields.time, fields.item, fields.reserve, fields.strip,
						fields.lane_panel, fields.shell_alert, ui._minimaps[player]]:
					_check(cell.grow(0.5).encloses(_bounds(control)),
						"player %d HUD %s lies outside its %s viewport" % [player + 1, control.get_class(), resolution])
				var corner_widgets: Array[Control] = [fields.item, fields.strip, fields.place, ui._minimaps[player]]
				for index in corner_widgets.size():
					for other in range(index + 1, corner_widgets.size()):
						_check(not _bounds(corner_widgets[index]).intersects(_bounds(corner_widgets[other])),
							"player %d HUD corners overlap at %s" % [player + 1, resolution])
		ui.show_pause()
		_check_focus(viewport, ui._overlay, "pause")
		_check_overlay_clear_of_bar(ui, "pause")
		_check_dialog_chrome(ui, "pause")
		# Split screen pauses in Player 1's view and leaves Player 2's race in sight.
		var sheet := ui._overlay.get_node_or_null("Sheet") as Control
		var first_view := Rect2(Vector2.ZERO, Vector2(viewport.size) / Vector2(1, players))
		_check(sheet != null and first_view.grow(0.5).encloses(_bounds(sheet)),
			"the %d-player pause lies outside Player 1's view" % players)
		ui._show_handling(true)
		ui._close_handling()
		_check(viewport.gui_get_focus_owner().name == "PauseHandling", "pause keeps focus when returning from handling")
		ui.hide_pause()

	await _check_results_bar(viewport, ui)
	await _check_grand_prix_results_escape(viewport, ui)
	await _check_split_results_divider(viewport, ui)
	await _check_results_record_once(viewport, ui)
	_check_item_use_settles_reel(ui)
	await _check_results_text_floors(viewport, ui)
	await _check_retro_skin(viewport, ui)
	viewport.queue_free()
	await process_frame
	if _failures == 0:
		print("Interface focus, menu flow and viewport layout passed at desktop, ultrawide, and portrait sizes")
	quit(int(_failures > 0))


## Walks each event from the title page through its pages to the request that starts it.
func _check_menu_flow(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	await process_frame
	var requests := []
	ui.start_requested.connect(func(track: int, players: int) -> void: requests.append(["race", track, players]))
	ui.time_trial_requested.connect(func(track: int) -> void: requests.append(["trial", track]))
	ui.championship_requested.connect(func(track: int, players: int) -> void: requests.append(["prix", track, players]))
	ui.battle_requested.connect(func(mode: int, players: int) -> void: requests.append(["battle", mode, players]))
	ui.host_requested.connect(func(track: int) -> void: requests.append(["host", track]))
	ui.host_grand_prix_requested.connect(func(track: int) -> void: requests.append(["host_prix", track]))
	ui.set_selected_track(0)

	ui._menu_go("title")
	await _walk(ui, ["Players1", "ModeVersus", "EngineCC150"])
	_check(_racer_setup_open(ui) and ui._menu_page == "engine", "Choosing an engine class opens racer setup")
	await _finish_racer_setup(ui)
	_check(ui._overlay == null and ui._menu_page == "course", "Racer setup continues to course select")
	_joypad_press(viewport, JOY_BUTTON_B)
	await process_frame
	_check(_racer_setup_open(ui) and ui._menu_page == "engine", "Back from course select reopens racer setup")
	_joypad_press(viewport, JOY_BUTTON_B)
	await process_frame
	var focused := viewport.gui_get_focus_owner()
	_check(ui._overlay == null and ui._menu_page == "engine" and focused != null and focused.name == "EngineCC150",
		"Back from racer setup returns to the chosen engine class")
	await _walk(ui, ["EngineCC150"])
	await _finish_racer_setup(ui)
	await _walk(ui, ["Course1"])
	_check(not requests.is_empty() and requests.back() == ["race", 1, 1], "A course card starts a VS race on that course")

	ui._menu_go("title")
	await _walk(ui, ["Players1", "ModeGrandPrix", "EngineCC150"])
	await _finish_racer_setup(ui)
	var preview := ui._content.find_child("Course1", true, false) as Control
	focused = viewport.gui_get_focus_owner()
	_check(preview != null and preview.focus_mode == Control.FOCUS_NONE and focused != null
		and str(focused.name).begins_with("Cup"), "Grand Prix focuses cups and previews their courses")
	await _walk(ui, ["Cup1"])
	_check(not requests.is_empty() and requests.back() == ["prix", 5, 1], "A cup starts its Grand Prix on its first course")

	ui._menu_go("title")
	await _walk(ui, ["Players2"])
	_check(ui._content.find_child("ModeTrial", true, false) == null, "Split screen leaves out Time Trial")
	await _walk(ui, ["ModeVersus", "EngineCC150"])
	await _finish_racer_setup(ui)
	await _walk(ui, ["Course6"])
	_check(not requests.is_empty() and requests.back() == ["race", 6, 2], "Split screen races start for two players")

	ui._menu_go("title")
	await _walk(ui, ["Players1", "ModeTrial", "EngineCC150"])
	await _finish_racer_setup(ui)
	await _walk(ui, ["Course7"])
	_check(not requests.is_empty() and requests.back() == ["trial", 7], "Time Trial starts on the chosen course")

	ui._menu_go("title")
	await _walk(ui, ["Players1", "BattleModes", "BattleMode2"])
	_check(_racer_setup_open(ui), "Choosing a battle mode opens racer setup")
	await _finish_racer_setup(ui)
	_check(not requests.is_empty() and requests.back() == ["battle", 2, 1], "Racer setup starts the chosen battle mode")

	ui._menu_go("title")
	await _walk(ui, ["Players0", "HostRace", "EngineCC150"])
	await _finish_racer_setup(ui)
	await _walk(ui, ["Course5"])
	_check(not requests.is_empty() and requests.back() == ["host", 5], "Host Race hosts the chosen course")

	ui._menu_go("title")
	await _walk(ui, ["Players0", "HostGrandPrix", "EngineCC150"])
	await _finish_racer_setup(ui)
	await _walk(ui, ["Cup0"])
	_check(not requests.is_empty() and requests.back() == ["host_prix", 0], "Host Grand Prix hosts the chosen cup")

	ui._menu_go("title")
	await _walk(ui, ["Players0", "JoinLan"])
	_check(_racer_setup_open(ui), "Join asks for a racer first")
	await _finish_racer_setup(ui)
	_check(ui._overlay != null and viewport.gui_get_focus_owner() is LineEdit, "Join then asks for the host address")
	_joypad_press(viewport, JOY_BUTTON_B)
	focused = viewport.gui_get_focus_owner()
	_check(ui._overlay == null and ui._menu_page == "lan" and focused != null and focused.name == "JoinLan",
		"Back from the address returns to the LAN page")
	ui._menu_go("title")
	await create_timer(SETTLE).timeout


## Presses each named tile on the current page in turn.
func _walk(ui: CanvasLayer, names: Array) -> void:
	for target: String in names:
		var control := ui._content.find_child(target, true, false) as BaseButton
		_check(control != null and not control.disabled, "menu page %s offers %s" % [ui._menu_page, target])
		if control:
			_press(control)
		await process_frame


## Confirms racer setup with the guide bar's OK, once for each player in split screen.
func _finish_racer_setup(ui: CanvasLayer) -> void:
	for player in 2:
		if _racer_setup_open(ui):
			_check(ui._menu_bar.visible, "racer setup shows the guide bar")
			ui._menu_bar.accept_pressed.emit()
		await process_frame


func _racer_setup_open(ui: CanvasLayer) -> bool:
	return is_instance_valid(ui._overlay) and ui._overlay.has_node("RacerSelect")


func _press(control: BaseButton) -> void:
	if control == null:
		_check(false, "missing control to press")
		return
	control.grab_focus()
	control.pressed.emit()


func _check_retro_skin(viewport: SubViewport, ui: CanvasLayer) -> void:
	var campus := Campus.new()
	ui.show_menu(campus.titles)
	campus.free()
	ui.graphics_quality_requested.connect(func(quality: int) -> void:
		ui.set_graphics_quality(quality, Presentation.new().get_feature_defaults(quality), {}, false))
	ui._show_graphics(false)
	for child in ui._overlay.get_children():
		if child is Button and child.text == "Retro Arcade":
			child.pressed.emit()
			break
	_check(ui._retro, "Graphics can select Retro Arcade")
	_check_focus(viewport, ui._overlay, "retro graphics")
	_check_controls_fit(viewport, ui._overlay, "retro graphics")
	ui.hide_pause()
	_check(not ui._menu_tiles.is_empty() and ui._menu_tiles.all(func(tile: Control) -> bool: return tile.retro),
		"Retro Arcade reskins the menu tiles")
	ui._choose_players(2)
	ui._show_drivers(0)
	await process_frame
	_check_focus(viewport, ui._overlay, "retro racer setup")
	_check_overlay_clear_of_bar(ui, "retro racer setup")
	ui.hide_pause()

	ui.show_race(2)
	for fields in ui._hud:
		ui._update_items(fields, "Turbo Trio", 3, 0.0, "")
		_check(fields.item.texture.atlas.resource_path.ends_with("/retro-item-icons.png"),
			"Both drivers have pixel item icons")
		_check(fields.item.retro and fields.place.retro and fields.strip.retro, "Both drivers have retro HUD frames")
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)
	for fields in ui._hud:
		_check(fields.item.texture.atlas.resource_path.ends_with("/campus-item-icons.png"),
			"Returning to a standard preset updates equipped item art")
		_check(not fields.item.retro and fields.item.item == "Turbo Trio" and fields.item.charges == 3,
			"Preset changes preserve live HUD state")


## The results answer the menu kit's guide bar rather than focused buttons: Menu on Esc,
## the main action on Enter. The bar stays on screen at every size, and it only takes
## presses once the board has played in, so a key still going from the race does nothing.
func _check_results_bar(viewport: SubViewport, ui: CanvasLayer) -> void:
	var restarts := [0]
	var menus := [0]
	ui.restart_requested.connect(func() -> void: restarts[0] += 1)
	ui.menu_requested.connect(func() -> void: menus[0] += 1)
	ui.show_results(["1ST  Purdue Pete     2:10.645"])
	var bar := ui._content.get_node_or_null("ResultsBar") as MenuKit.BottomBar
	_check(bar != null and bar.accept_label == "Race Again" and bar.back_label == "Menu" and bar.extra_label.is_empty(),
		"results show the guide bar with Race Again and Menu")
	if bar == null:
		return
	_key_press(viewport, KEY_ENTER)
	_check(not bar.handles_input and restarts[0] == 0, "results ignore Enter before the guide bar shows")
	for resolution in SIZES:
		viewport.size = resolution
		await process_frame
		await process_frame
		_check(Rect2(Vector2.ZERO, Vector2(viewport.size)).grow(1.0).encloses(_bounds(bar)),
			"results guide bar lies outside the %s screen" % resolution)
		_check_controls_fit(viewport, ui._content, "results")
	viewport.size = SIZES[0]
	await process_frame
	await create_timer(RESULTS_BAR_WAIT).timeout
	_check(bar.handles_input and is_equal_approx(bar.modulate.a, 1.0), "results guide bar shows and takes presses")
	_key_press(viewport, KEY_ENTER)
	_check(restarts[0] == 1 and menus[0] == 0, "Enter on the results asks for a restart once")
	_key_press(viewport, KEY_ESCAPE)
	_check(menus[0] == 1 and restarts[0] == 1, "Escape on the results asks for the menu once")

	# A LAN guest waits for the host: Enter does nothing and only Menu shows.
	ui.set_local_index(1)
	ui.show_results(["1ST  Purdue Pete     2:10.645"])
	bar = ui._content.get_node_or_null("ResultsBar") as MenuKit.BottomBar
	_check(bar != null and not bar.accept_enabled and bar.back_enabled and bar.title == "Waiting for host…",
		"a LAN guest's results only offer Menu while waiting for the host")
	await create_timer(RESULTS_BAR_WAIT).timeout
	_key_press(viewport, KEY_ENTER)
	_check(restarts[0] == 1, "a LAN guest's Enter does not restart the race")
	ui.set_local_index(-1)


## A Grand Prix keeps its cup until the final standings: a round's results show no Menu,
## and Esc or B there does nothing, for the host and for a LAN guest. The final standings
## offer Menu again.
func _check_grand_prix_results_escape(viewport: SubViewport, ui: CanvasLayer) -> void:
	var menus := [0]
	ui.menu_requested.connect(func() -> void: menus[0] += 1)
	var entries: Array[Dictionary] = [
		{"name": "Purdue Pete", "points": 15, "round_points": 15, "round_place": 1, "rank": 1,
			"finish": "2:10.645", "local": true, "player": 0, "screen": 0},
		{"name": "Rowan", "points": 12, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:11.002"}]
	for guest: bool in [false, true]:
		var who := "a LAN guest's" if guest else "the"
		ui.set_local_index(1 if guest else -1)
		ui.show_championship_results(entries, 1, 2, "Union Run", "")
		var bar: MenuKit.BottomBar = ui._results_bar
		_check(is_instance_valid(bar) and not bar.back_enabled, "%s Grand Prix round results hide Menu" % who)
		await create_timer(RESULTS_BAR_WAIT).timeout
		_key_press(viewport, KEY_ESCAPE)
		_joypad_press(viewport, JOY_BUTTON_B)
		_check(menus[0] == 0, "Esc and B on %s Grand Prix round results keep the cup" % who)
	ui.set_local_index(-1)
	ui.show_championship_results(entries, 2, 2, "", "")
	var final_bar: MenuKit.BottomBar = ui._results_bar
	_check(is_instance_valid(final_bar) and final_bar.back_enabled and final_bar.back_label == "Menu",
		"the Grand Prix final standings offer Menu")
	await create_timer(RESULTS_BAR_WAIT).timeout
	_key_press(viewport, KEY_ESCAPE)
	_check(menus[0] == 1, "Esc on the Grand Prix final standings asks for the menu once")


## Two local players' results mark the split between their race views beside the board,
## never across its rows, with one player's place on each side of it.
func _check_split_results_divider(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	await process_frame
	var rows: Array = []
	for index in 12:
		var row := {"place": index + 1, "name": "Driver %d" % (index + 1), "value": "2:%02d.000" % (10 + index)}
		if index == 2 or index == 6:
			# Row 7 sits under the middle of the frame, where the split runs.
			var player := 0 if index == 2 else 1
			row.merge({"local": true, "player": player, "screen": player})
		rows.append(row)
	ui.show_results(rows)
	await create_timer(RESULTS_BAR_WAIT).timeout
	var divider := ui._content.get_node_or_null("SplitDivider") as Control
	_check(divider != null, "split-screen results mark the split between the race views")
	if divider == null:
		return
	var line := _bounds(divider)
	var rows_crossed := 0
	var badges: Array[Rect2] = []
	for control: Control in ui._content.find_children("*", "Control", true, false):
		if control is ResultsBoard.RowPlate or control is ResultsBoard.RankNumeral:
			rows_crossed += int(line.intersects(_bounds(control)))
		elif control is RaceHud.PlaceBadge:
			badges.append(_bounds(control))
	_check(rows_crossed == 0, "the split-screen divider stays off the results rows")
	_check(badges.size() == 2 and badges[0].end.y <= line.position.y and badges[1].position.y >= line.end.y,
		"split-screen results show P1's place above the divider and P2's below")


## A record shows once per board, as a readable tag on the driver's row, and not at all
## without one. Time Trial keeps it on the board's TIME row rather than under the big time.
func _check_results_record_once(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var driver := {"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0}
	var rival := {"place": 2, "name": "Rowan", "value": "2:11.002"}
	ui.show_results([driver.merged({"tag": "RECORD"}), rival])
	await _check_record_tags(ui, 1, "race results with a record")
	ui.show_results([driver, rival])
	await _check_record_tags(ui, 0, "race results without a record")
	ui.show_trial_results([{"name": "TIME", "value": "2:10.645", "local": true, "tag": "RECORD"},
		{"name": "LAP 1", "value": "0:43.120"}])
	await _check_record_tags(ui, 1, "time trial results with a record")


func _check_record_tags(ui: CanvasLayer, expected: int, name: String) -> void:
	await process_frame
	var tags: Array[Label] = []
	for label: Label in ui._content.find_children("*", "Label", true, false):
		if label.text == "RECORD" and label.is_visible_in_tree():
			tags.append(label)
	_check(tags.size() == expected, "%s show %d RECORD tag(s), not %d" % [name, expected, tags.size()])
	for label in tags:
		var pill := label.get_parent() as Control
		_check(label.get_theme_font_size("font_size") >= 16 and pill.size.y >= 24.0,
			"%s letter RECORD at 16 px or more on a 24 px pill" % name)
		_check(pill.get_parent().get_parent() is ResultsBoard.RowPlate, "%s tag RECORD on the driver's row" % name)


## Using an item settles the HUD roulette on it, even when the use spends no charge, as a
## Turbo Relay's first press does. An item that arrives already in use still rolls in.
func _check_item_use_settles_reel(ui: CanvasLayer) -> void:
	ui.show_race(1)
	var fields: Dictionary = ui._hud[0]
	var ring: RaceHud.ItemRing = fields.item
	ui._update_items(fields, "Turbo Relay", 1, 0.0, "")
	_check(ring.rolling(), "a new Turbo Relay rolls the HUD roulette")
	ui._update_items(fields, "Turbo Relay", 1, 7.0, "")
	_check(not ring.rolling() and ring.item == "Turbo Relay", "pressing a rolling Turbo Relay settles the roulette on it")
	ui._update_items(fields, "", 0, 0.0, "")
	ui._update_items(fields, "Turbo Relay", 1, 5.0, "")
	ui._update_items(fields, "Turbo Relay", 1, 4.9, "")
	_check(ring.rolling(), "a Turbo Relay that arrives in use still rolls in")


## Results text stays legible at 1280×720: nothing on a solo board under 18 px but its
## tags (16 px), nothing in split screen under 16 px, and a Title Case caption at 20 px
## over the header plate. Times still to come dim no further than 70%.
func _check_results_text_floors(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.set_selected_track(0)
	var course := str(ui._titles[0]) if not ui._titles.is_empty() else ""
	_check(not course.is_empty() and course != course.to_upper(), "the first course has a Title Case name")
	var cc := "%dcc" % ui._race_cc
	var driver := {"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0,
		"tag": "RECORD"}
	var rival := {"place": 2, "name": "Rowan", "value": "2:11.002", "detail": "+0:00.357", "tone": "behind"}
	var racing := {"place": 3, "name": "Pace Car", "value": "--:--.---", "muted": true}
	ui.show_results([driver, rival, racing])
	await _check_results_text(ui, 18, cc, "solo race results")

	var second := {"place": 4, "name": "Juniper", "value": "--:--.---", "muted": true, "local": true, "player": 1,
		"screen": 1, "detail": "Lap 2/3"}
	ui.show_results([driver, rival, racing, second])
	await _check_results_text(ui, 16, cc, "split-screen race results")

	var entries: Array[Dictionary] = [
		{"name": "Purdue Pete", "points": 15, "round_points": 15, "round_place": 1, "rank": 1,
			"finish": "2:10.645", "local": true, "player": 0, "screen": 0},
		{"name": "Rowan", "points": 12, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:11.002"}]
	ui.show_championship_results(entries, 1, 2, "Union Run", "")
	await _check_results_text(ui, 18, "Race 1/2 · " + course, "Grand Prix round results")
	_check(is_instance_valid(ui._results_bar) and ui._results_bar.title == "Next: Union Run",
		"Grand Prix round results name the next course as \"Next: Union Run\"")
	ui.show_championship_results(entries, 2, 2, "", "Purdue Pete takes the cup on race wins.")
	await _check_results_text(ui, 18, "Final Standings", "Grand Prix final standings")

	ui.show_trial_results([{"name": "TIME", "value": "2:10.645", "local": true, "tag": "RECORD"},
		{"name": "LAP 1", "value": "0:43.120", "detail": "−0:00.250", "tone": "ahead"},
		{"name": "PERSONAL BEST", "value": "2:11.000"}])
	await _check_results_text(ui, 18, "Time Trial · " + cc, "time trial results")
	ui.show_battle_results([{"place": 1, "name": "Purdue Pete", "value": "3 PTS", "local": true}],
		"Pennant Survival")
	await _check_results_text(ui, 18, "Pennant Survival", "battle results")


## Every label on the results page is at least floor_pixels, or 16 on a tag, the header
## caption reads caption at 20 px, and every "--:--.---" shows at 70% or more.
func _check_results_text(ui: CanvasLayer, floor_pixels: int, caption: String, name: String) -> void:
	# The board, its places and the guide bar have all played in by now.
	await create_timer(RESULTS_BAR_WAIT).timeout
	var small: Array[String] = []
	var faint: Array[String] = []
	var captions := 0
	for label: Label in ui._content.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		var pixels := label.get_theme_font_size("font_size")
		if pixels < (16 if label.get_parent() is PanelContainer else floor_pixels):
			small.append("\"%s\" %d px" % [label.text, pixels])
		if label.text == caption and pixels == 20:
			captions += 1
		if label.text == "--:--.---" and label.modulate.a < 0.7 - 0.001:
			faint.append("%.2f" % label.modulate.a)
	_check(small.is_empty(), "%s letter everything at %d px or more: %s" % [name, floor_pixels, ", ".join(small)])
	_check(captions == 1, "%s caption the header \"%s\" at 20 px" % [name, caption])
	_check(faint.is_empty(), "%s show --:--.--- at 70%% or more, not %s" % [name, ", ".join(faint)])


func _key_press(viewport: SubViewport, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	viewport.push_input(event)
	event = event.duplicate()
	event.pressed = false
	viewport.push_input(event)


func _joypad_press(viewport: SubViewport, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	viewport.push_input(event)
	event = event.duplicate()
	event.pressed = false
	viewport.push_input(event)


func _bounds(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


func _check_focus(viewport: SubViewport, surface: Control, name: String) -> void:
	var focused := viewport.gui_get_focus_owner()
	_check(is_instance_valid(focused) and surface.is_ancestor_of(focused),
		"%s has no active focus inside its controls" % name)


func _check_controls_fit(viewport: SubViewport, surface: Control, name: String) -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size)).grow(1.0)
	for control: Control in surface.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
			_check(bounds.encloses(_bounds(control)), "Interactive control %s lies outside the %s screen" % [control.name, name])


## Menu controls stay above the guide bar so it never covers them.
func _check_clear_of_bar(ui: CanvasLayer, name: String) -> void:
	_check(ui._menu_bar.visible, "%s shows the guide bar" % name)
	var bar_top := _bounds(ui._menu_bar).position.y
	for control: Control in ui._content.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
			_check(_bounds(control).end.y <= bar_top + 0.5, "%s control %s sits under the guide bar" % [name, control.name])


## A dialog names itself in the guide bar, whose Back and OK plates answer it, so its sheet repeats
## no Back, OK or Done button. A failed connection keeps its OK in the sheet.
func _check_dialog_chrome(ui: CanvasLayer, name: String) -> void:
	_check(ui._menu_bar.visible and not ui._menu_bar.title.is_empty() and ui._menu_bar.title == ui._overlay_title,
		"%s titles the guide bar" % name)
	for button: BaseButton in ui._overlay.find_children("*", "BaseButton", true, false):
		var label := str(button.get("text")).strip_edges().to_lower()
		_check(label not in ["back", "ok", "done"], "%s repeats the guide bar's %s in its sheet" % [name, label])


## Dialog controls stay above the guide bar too, counting only the part a clipping parent shows,
## so rows scrolled out of a list are ignored.
func _check_overlay_clear_of_bar(ui: CanvasLayer, name: String) -> void:
	_check(ui._menu_bar.visible, "%s shows the guide bar" % name)
	# Siblings draw and take clicks in tree order: the page, then the dialog, then the guide bar.
	_check(ui._overlay.get_index() > ui._content.get_index(), "%s draws above the page it covers" % name)
	_check(ui._menu_bar.get_index() > ui._overlay.get_index(), "%s keeps the guide bar clickable" % name)
	var bar_top := _bounds(ui._menu_bar).position.y
	for control: Control in ui._overlay.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or control.focus_mode == Control.FOCUS_NONE:
			continue
		var shown := _bounds(control)
		var parent := control.get_parent_control()
		while parent != null and shown.has_area():
			if parent.clip_contents:
				shown = shown.intersection(_bounds(parent))
			parent = parent.get_parent_control()
		if shown.has_area():
			_check(shown.end.y <= bar_top + 0.5, "%s control %s sits under the guide bar" % [name, control.name])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
