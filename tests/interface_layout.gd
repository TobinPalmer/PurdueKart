extends SceneTree
## Verifies menu focus, the menu page flow and split HUD placement through a live viewport aspect change.

const Campus := preload("res://map/campus.gd")
const BattleArena := preload("res://map/battle_arena.gd")
const Interface := preload("res://ui/interface.gd")
const Presentation := preload("res://presentation.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
const Garage := preload("res://ui/menu_garage.gd")
const RacerSelect := preload("res://ui/racer_select.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const CoinLapStrip := RaceHud.CoinLapStrip
const ResultsBoard := preload("res://ui/results_board.gd")
const DriverPortraits := preload("res://ui/driver_portraits.gd")
const HeldItem := preload("res://racing/held_item.gd")
const RetroSprites := preload("res://ui/retro_sprites.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(1080, 2340)]
## Long enough for the results guide bar to fade in and start taking presses.
const RESULTS_BAR_WAIT := 1.1
## Long enough for a page slide and the springy tile pop-in to settle.
const SETTLE := 0.6
## A driver still on course's projected finish, which the results board shows muted.
const PROJECTED_TIME := "2:14.200"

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
	_check(ui._menu_bar.visible and ui._menu_bar.title.is_empty(),
		"the title page leaves the guide bar untitled under the logo, not \"%s\"" % ui._menu_bar.title)
	for glyph in "←→◀▶":
		_check(ui._heading_font.has_char(glyph.unicode_at(0)), "heading font includes " + glyph)
	await _check_page_slide(ui)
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
	_check(selected != null and selected.has_node("Route") and selected.has_node("Check"),
		"course cards show the route, and the selected course has a check")
	for card: Node in ui._course_panel.get_children():
		var extras: Array = card.get_children().filter(func(child: Node) -> bool:
			return not ["Route", "Check"].has(str(child.name)))
		_check(extras.is_empty(), "course card %s carries only its route and check: no lap tab, as in MK8D" % card.name)
	_check(viewport.gui_get_focus_owner() == selected, "course select focuses the selected course")
	_check(ui._content.find_child("Cup0", true, false) != null and ui._content.find_child("Cup1", true, false) != null,
		"course select offers both cups")
	_check_course_panel(ui)
	_check_retro_check(selected.get_node_or_null("Check") as Control)
	for resolution in SIZES:
		viewport.size = resolution
		await process_frame
		await process_frame
		_check_focus(viewport, ui._content, "course select")
		_check_controls_fit(viewport, ui._content, "course select")
		_check_clear_of_bar(ui, "course select")
	# Racer setup keeps the garage's blue backdrop even when it opens over course select.
	ui._show_drivers(0)
	await process_frame
	var shade := ui._overlay.get_node_or_null("Shade") if is_instance_valid(ui._overlay) else null
	_check(shade != null and is_zero_approx(float(shade.get("_purple"))),
		"racer setup over course select keeps the garage's blue backdrop")
	ui.hide_pause()
	await process_frame
	_joypad_press(viewport, JOY_BUTTON_B)
	await create_timer(SETTLE).timeout
	_check(ui._menu_page == "title" and ui._menu_stack.is_empty(), "Controller Back returns from course select to the title")

	var launch := viewport.gui_get_focus_owner()
	_joypad_press(viewport, JOY_BUTTON_DPAD_UP)
	_check(viewport.gui_get_focus_owner() != launch, "Controller D-pad moves between menu controls")

	_press(ui._content.find_child("MenuOptions", true, false) as BaseButton)
	await create_timer(SETTLE).timeout
	_check(ui._menu_page == "options", "Options opens its own page")
	_check(ui._menu_bar.title == "Options", "the Options page titles the guide bar, not \"%s\"" % ui._menu_bar.title)
	var handling := ui._content.find_child("MenuHandling", true, false) as Button
	handling.grab_focus()
	handling.pressed.emit()
	_check_focus(viewport, ui._overlay, "handling")
	_check_controls_fit(viewport, ui._overlay, "handling")
	_check_overlay_clear_of_bar(ui, "handling")
	_check_dialog_chrome(ui, "handling")
	_check_dialog_text(ui, "handling")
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
		_check_dialog_text(ui, dialog_name)
		ui.hide_pause()
	ui._show_controls()
	_check_controls_fit(viewport, ui._overlay, "controls")
	ui.hide_pause()
	_check_title_case()
	_check_join_sheet(ui)
	_check_graphics_presets(ui)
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
	_check(first.get("caption") == "P1" and second.get("caption") == "P2", "the racer tabs read P1 and P2")
	_check(not first.get("done") and not second.get("done"), "no racer tab is checked off before OK")
	_check_focus(viewport, ui._overlay, "racer setup")
	var pick := viewport.gui_get_focus_owner() as Garage.Pick
	_check(pick != null and ui._menu_bar.visible and not pick.caption.is_empty() and ui._menu_bar.title == pick.caption,
		"racer setup titles the guide bar with the focused pick, the one place its name shows")
	if pick != null:
		await _check_racer_title_follows_focus(ui, setup, pick, first)
	var checked := 0
	for column: Garage.Column in setup.get("_columns"):
		for each: Garage.Pick in column.picks:
			checked += int(each.marked)
	_check(checked == 0, "no garage pick carries a check before OK, not %d" % checked)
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
	_check(first.get("done") and not second.get("done"), "Player 1's tab checks off once they confirm, while Player 2 picks")
	var tab := first as Garage.PlayerTab
	var tab_check := tab.check_box()
	_check(Rect2(Vector2.ZERO, tab.size).encloses(tab_check) and tab.label_box().end.x < tab_check.position.x
		and MenuKit.Pen.text_width(MenuKit.Pen.font(800), tab.caption, tab.label_pixels) <= tab.label_box().size.x,
		"Player 1's check sits inside their tab, right of the whole tag")
	_check(ui._menu_bar.title == str(viewport.gui_get_focus_owner().get("caption")),
		"Player 2's racer setup titles the guide bar with their focused pick, not \"%s\"" % ui._menu_bar.title)
	_check_focus(viewport, ui._overlay, "player 2 racer setup")
	ui._menu_bar.back_pressed.emit()
	await process_frame
	_check(_racer_setup_open(ui) and setup.get("_slot") == 0, "Back on Player 2's racer setup returns to Player 1")
	_check(not first.get("done"), "Back to Player 1's racer setup clears their check")
	ui.hide_pause()

	var hud_sizes := SIZES.duplicate()
	hud_sizes.reverse()
	for players: int in [1, 2]:
		ui.show_race(players)
		await create_timer(0.4).timeout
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
		_check_dialog_chrome(ui, "pause", true)
		# Split screen pauses in Player 1's view, guide bar and scrim with it, and leaves Player 2's
		# race and HUD in sight.
		var first_view := Rect2(Vector2.ZERO, Vector2(viewport.size) / Vector2(1, players))
		var first_only: Array[int] = [0]
		var no_view: Array[int] = []
		_check_pause_view(ui, first_view, "the %d-player pause" % players)
		await create_timer(Interface.DIALOG_FADE_IN + 0.1).timeout
		_check_hud_covered(ui, first_only, "the %d-player pause" % players)
		ui._show_handling(true)
		ui._close_handling()
		_check(viewport.gui_get_focus_owner().name == "PauseHandling", "pause keeps focus when returning from handling")
		_check_pause_view(ui, first_view, "the %d-player pause back from Handling" % players)
		await create_timer(Interface.DIALOG_FADE_OUT + 0.1).timeout
		_check_hud_covered(ui, first_only, "the %d-player pause back from Handling" % players)
		ui.hide_pause()
		await create_timer(Interface.DIALOG_FADE_OUT + 0.1).timeout
		_check_hud_covered(ui, no_view, "the %d-player pause closes" % players)
		if players == 1:
			await _check_online_pause(ui)
		if players == 2:
			await _check_second_player_pause(viewport, ui)

	await _check_results_bar(viewport, ui)
	await _check_grand_prix_results_escape(viewport, ui)
	await _check_standings_points_only(ui)
	await _check_split_results_divider(viewport, ui)
	await _check_results_record_once(viewport, ui)
	await _check_trial_best(ui)
	await _check_trial_board(ui)
	await _check_record_shine(ui)
	_check_item_use_settles_reel(ui)
	await _check_results_text_floors(viewport, ui)
	await _check_results_titles_fit(viewport, ui)
	await _check_item_slot(viewport, ui)
	_check_shell_badge()
	_check_battle_strip(ui)
	await _check_retro_skin(viewport, ui)
	await _check_retro_spectator_cue(viewport, ui)
	_check_pixel_b()
	await _check_retro_faces(viewport, ui)
	await _check_garage_art(ui)
	await _check_garage_chevrons(ui)
	_check_finish_opaque()
	await _check_finish_corner(viewport, ui)
	_check_record_banner(ui)
	_check_trial_split(ui)
	_check_count_fills_second()
	_check_count_pop()
	_check_count_opens_race(ui)
	_check_count_sizes(ui)
	_check_minimap_dots(ui)
	_check_lightning_flash(ui)
	await _check_results_chips(viewport, ui)
	await _check_driver_portraits(viewport, ui)
	await _check_retro_numbers(viewport, ui)
	await _check_results_heading(viewport, ui)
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


## Menu pages push each other sideways, as in MK8D: going forward, the new page comes in a whole
## frame from the right as the old one leaves to the left, and going back reverses that. The push
## takes PAGE_TIME, 0.25 s or less, the new page's tiles ride it at full size with no pop, and
## the old page frees itself.
func _check_page_slide(ui: CanvasLayer) -> void:
	_check(MenuKit.PAGE_TIME <= 0.25, "a menu page slides in 0.25 s or less, not %.2f" % MenuKit.PAGE_TIME)
	for step: Array in [["mode", 1, "forward"], ["title", -1, "back"]]:
		var direction: int = step[1]
		var outgoing: Control = ui._content
		ui._menu_go(step[0])
		var incoming: Control = ui._content
		var width: float = ui._menu_frame().x
		_check(incoming != outgoing and is_equal_approx(incoming.position.x, width * direction),
			"going %s, the new page starts a whole frame to the %s, not at %.0f"
			% [step[2], "right" if direction > 0 else "left", incoming.position.x])
		var steady := true
		var away := true
		var popped := ""
		var last := incoming.position.x
		var start := Time.get_ticks_msec()
		while not is_zero_approx(incoming.position.x) and Time.get_ticks_msec() - start < 1500:
			await process_frame
			var x := incoming.position.x
			steady = steady and x * direction >= -0.01 and absf(x) <= absf(last) + 0.01
			last = x
			if is_instance_valid(outgoing) and not outgoing.is_queued_for_deletion():
				away = away and outgoing.position.x * direction <= 0.01
			for tile: Control in ui._menu_tiles:
				if is_instance_valid(tile) and (not tile.scale.is_equal_approx(Vector2.ONE) or tile.modulate.a < 0.999):
					popped = str(tile.name)
		_check(is_zero_approx(incoming.position.x) and steady,
			"going %s, the new page slides steadily home, not stopping at %.0f" % [step[2], incoming.position.x])
		_check(away, "going %s, the old page slides out the other side" % step[2])
		_check(popped.is_empty(), "going %s, tile %s rides the slide at full size with no pop" % [step[2], popped])
		await create_timer(MenuKit.PAGE_TIME).timeout
		_check(not is_instance_valid(outgoing) or outgoing.is_queued_for_deletion(),
			"going %s, the old page frees itself once the slide is over" % step[2])
		await create_timer(SETTLE).timeout


## The course panel hugs the shown cup's cards, as MK8D's does: every cup's cards lie inside it
## with COURSE_PANEL_PAD of glass or less round them, the same on the left and right, and the
## panel stays centred on the screen under cups that do not move. A cup that changes under a
## focused card hands the cursor to its own course rather than letting it go with the old card.
func _check_course_panel(ui: CanvasLayer) -> void:
	var panel: Control = ui._course_panel
	var shown: int = ui._shown_cup
	var middle: float = ui._menu_frame().x * 0.5
	var pad := Interface.COURSE_PANEL_PAD
	var cup_spots: Array[Vector2] = []
	for tile: Control in ui._cup_tiles:
		cup_spots.append(tile.position if tile else Vector2.ZERO)
	var checked := 0
	for cup in Interface.CUP_NAMES.size():
		ui._show_cup(cup, false)
		var holder := ui.get_viewport().gui_get_focus_owner()
		_check(holder != null and holder.get_parent() == panel and not holder.is_queued_for_deletion(),
			"showing cup %d under a focused card keeps the cursor on one of its cards" % cup)
		var cards := Rect2()
		var count := 0
		for card: Control in panel.get_children():
			if str(card.name).begins_with("Course"):
				cards = card.get_rect() if count == 0 else cards.merge(card.get_rect())
				count += 1
		if count == 0:
			continue
		checked += 1
		var left := cards.position.x
		var right := panel.size.x - cards.end.x
		var above := cards.position.y
		var below := panel.size.y - cards.end.y
		_check(minf(minf(left, right), minf(above, below)) >= -0.5,
			"cup %d's course cards lie inside the course panel" % cup)
		_check(maxf(left, right) <= pad.x + 0.5 and absf(left - right) <= 0.5,
			"the course panel hugs cup %d's %d cards with %.0f px of glass or less each side, not %.0f and %.0f"
			% [cup, count, pad.x, left, right])
		_check(maxf(above, below) <= pad.y + 0.5,
			"the course panel leaves %.0f px or less above and below cup %d's cards, not %.0f and %.0f"
			% [pad.y, cup, above, below])
		_check(absf(panel.position.x + panel.size.x * 0.5 - middle) <= 0.5,
			"the course panel for cup %d is centred on the screen" % cup)
		for other in cup_spots.size():
			var tile: Control = ui._cup_tiles[other]
			_check(tile == null or tile.position.is_equal_approx(cup_spots[other]),
				"cup %d's tile stays put while cup %d shows" % [other, cup])
	_check(checked == Interface.CUP_NAMES.size(), "every cup shows course cards in the course panel")
	ui._show_cup(shown, false)
	_check(ui.get_viewport().gui_get_focus_owner() == ui._course_target(),
		"back on cup %d, the cursor lands on its selected course" % shown)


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
		_check(fields.item.texture.atlas.resource_path == RetroSprites.ATLAS.resource_path,
			"Both drivers have pixel item icons")
		_check(fields.item.retro and fields.place.retro and fields.strip.retro, "Both drivers have retro HUD frames")
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)
	for fields in ui._hud:
		_check(fields.item.texture.atlas.resource_path == HeldItem.ATLAS.resource_path,
			"Returning to a standard preset updates equipped item art")
		_check(not fields.item.retro and fields.item.item == "Turbo Trio" and fields.item.charges == 3,
			"Preset changes preserve live HUD state")


## The retro skin letters the spectator cue's driver and key caps in Nunito 900, because
## Pixelify's C closes up below 33 px ("CPU" read "OPU" at 21 px). The cue follows a skin
## change while it is on screen, and Pixelify stays for text from 33 px up.
func _check_retro_spectator_cue(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.show_race(1)
	ui.show_grand_prix_spectator(0, "Rowan", "Next Race", PackedStringArray(["A", "D"]), KEY_ENTER, false, 1)
	await process_frame
	var cue: ResultsBoard.SpectatorCue = ui._hud[0].spectator.cue
	var nunito := MenuKit.Pen.font(900)
	var width := MenuKit.Pen.text_width(nunito, cue.text, ResultsBoard.SpectatorCue.TEXT_PIXELS) + 2.0
	ui.set_graphics_quality(Presentation.Quality.RETRO, {}, {}, false)
	await process_frame
	_check(cue.retro, "Retro Arcade reaches the spectator cue on screen")
	_check(cue._face(ResultsBoard.SpectatorCue.TEXT_PIXELS) == nunito
		and cue._face(ResultsBoard.SpectatorCue.KEY_PIXELS) == nunito
		and cue._face(ResultsBoard.SpectatorCue.KEY_NAME_PIXELS) == nunito,
		"the retro spectator cue letters its %d px driver and its key caps in Nunito 900, not Pixelify"
			% ResultsBoard.SpectatorCue.TEXT_PIXELS)
	_check(is_equal_approx(cue._label_box.size.x, width),
		"the retro spectator cue measures \"%s\" in Nunito 900: %.1f px, not %.1f" % [cue.text, width, cue._label_box.size.x])
	_check(cue._face(ResultsBoard.SpectatorCue.PIXEL_FONT_MIN) == MenuKit.Pen.pixel_font(),
		"the retro spectator cue keeps Pixelify from %d px up" % ResultsBoard.SpectatorCue.PIXEL_FONT_MIN)
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)
	_check(not cue.retro, "a standard preset takes the spectator cue out of Retro Arcade")


## The retro font's B closes both counters and stands on a straight, square-cornered stem, so
## retro titles read "Bell" and "Back", not "Gell" and "Gack" as Pixelify's open B did. The 8
## keeps its notched corners, which is all that tells it from the B.
func _check_pixel_b() -> void:
	var server := TextServerManager.get_primary_interface()
	var font: RID = MenuKit.PIXEL_FONT.get_rids()[0]
	var outlines := {}
	for letter: String in ["B", "8"]:
		var glyph := server.font_get_glyph_index(font, MenuKit.RETRO_PIXELS, letter.unicode_at(0), 0)
		outlines[letter] = server.font_get_glyph_contours(font, MenuKit.RETRO_PIXELS, glyph)
	var contours: PackedInt32Array = outlines.B.get("contours", PackedInt32Array())
	_check(contours.size() == 3, "the retro B closes both counters: %d contours, not 3" % contours.size())
	_check(_stem_straight(outlines.B), "the retro B stands on a straight stem, not one notched at its corners")
	_check(not _stem_straight(outlines["8"]), "the retro 8 keeps its notched corners apart from the B")


## Retro Arcade letters every caption on a menu page in one face: Campus Pixel when all of them
## fit it, and heavy Nunito when one does not, so "Checkpoint Sprint" no longer sits in Nunito
## beside pixel-lettered "Token Rally". The course cards keep one face through every cup, and the
## mode pages, whose names all fit, stay pixel lettered.
func _check_retro_faces(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var campus := Campus.new()
	ui.show_menu(campus.titles)
	campus.free()
	ui.set_graphics_quality(Presentation.Quality.RETRO, {}, {}, false)
	await process_frame
	var pages := [["title", 1, ""], ["options", 1, ""], ["mode", 1, ""], ["mode", 2, ""], ["lan", 0, ""],
		["engine", 1, "vs"], ["battle", 1, ""], ["course", 1, "vs"]]
	for entry: Array in pages:
		ui._players = entry[1]
		ui._menu_event = entry[2]
		ui._menu_go(entry[0])
		await process_frame
		var page := "the %s page for %d players" % [entry[0], entry[1]]
		var faces := _retro_faces(ui)
		if entry[0] == "course":
			page = "the course cards of every cup"
			for cup in Interface.CUP_NAMES.size():
				ui._show_cup(cup, false)
				faces.append_array(_retro_faces(ui))
		_check(not faces.is_empty() and (faces.all(func(pixel: bool) -> bool: return pixel)
			or faces.all(func(pixel: bool) -> bool: return not pixel)),
			"Retro Arcade letters %s in one face, not %s" % [page, faces])
		if entry[0] == "mode":
			_check(faces.all(func(pixel: bool) -> bool: return pixel), "Retro Arcade letters %s in Campus Pixel" % page)
	ui._menu_go("title")
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)
	await process_frame


## The face each captioned tile on the menu page letters in under Retro Arcade, true for Campus
## Pixel, as Tile._draw_retro chooses it.
func _retro_faces(ui: CanvasLayer) -> Array[bool]:
	var faces: Array[bool] = []
	for control: Control in ui._menu_tiles:
		var tile := control as MenuKit.Tile
		if tile != null and tile.retro_caption_box().has_area():
			faces.append(tile.pixel_caption and tile.caption_fits_pixel())
	return faces


## Garage picks carry no names, as in MK8D, where the guide bar names the focused pick: every
## pick's art, in both skins, sits centred in its pick and stands at least 0.58 of the row pitch
## tall, which leaves no room for a line of text under it. Each kind fills the art box: a portrait
## or helmet as tall as it, a kart as long or as tall, and a paint chip nearly as tall.
func _check_garage_art(ui: CanvasLayer) -> void:
	ui._choose_players(1)
	for quality: int in [Presentation.Quality.BALANCED, Presentation.Quality.RETRO]:
		ui.set_graphics_quality(quality, {}, {}, false)
		ui._show_drivers(0)
		await process_frame
		var setup: Control = ui._overlay.get_node("RacerSelect")
		for column: Garage.Column in setup.get("_columns"):
			for pick: Garage.Pick in column.picks:
				var art := pick.art_bounds()
				var box := pick.art_box()
				var middle := pick.size * 0.5
				var fills := box.size.y
				if pick.kind == Garage.KART:
					fills = minf(box.size.x / 2.6, box.size.y / 1.4) * 1.4
				elif pick.kind == Garage.PAINT:
					fills = box.size.y * 0.94
				_check(pick.retro == (quality == Presentation.Quality.RETRO) and Rect2(Vector2.ZERO, pick.size).encloses(art)
					and absf(art.get_center().x - middle.x) <= 3.0 and absf(art.get_center().y - middle.y) <= 4.0
					and art.size.y >= Garage.PITCH * 0.58 and art.size.y >= fills - 1.0,
					"the garage's %s art fills %s centred in its %s pick, at least %.0f px tall, with no name under it"
					% [pick.caption, art, pick.size, maxf(Garage.PITCH * 0.58, fills - 1.0)])
		ui.hide_pause()
		await process_frame
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)
	await process_frame


## The racer setup's guide bar title follows focus: to the next driver down the Driver column, to
## the equipped kart and paint, and onto Player 1's tab, where it names their equipped driver.
## Focus then returns to the first pick, which equips that driver again.
func _check_racer_title_follows_focus(ui: CanvasLayer, setup: Control, pick: Garage.Pick, tab: Button) -> void:
	var columns: Array = setup.get("_columns")
	var drivers: Garage.Column = columns[Garage.DRIVER]
	var other := drivers.picks[(pick.row + 1) % drivers.picks.size()]
	other.grab_focus()
	await process_frame
	_check(ui._menu_bar.title == other.caption and other.caption != pick.caption,
		"the racer setup's guide bar follows focus to %s, not \"%s\"" % [other.caption, ui._menu_bar.title])
	for category: int in [Garage.KART, Garage.PAINT]:
		var equipped: Garage.Pick = setup.call("_equipped", category)
		equipped.grab_focus()
		await process_frame
		_check(ui._menu_bar.title == equipped.caption, "the racer setup's guide bar names the focused %s, %s, not \"%s\""
			% [RacerSelect.COLUMN_NAMES[category], equipped.caption, ui._menu_bar.title])
	tab.grab_focus()
	await process_frame
	_check(ui._menu_bar.title == other.caption, "with Player 1's tab focused the guide bar names their driver, %s, not \"%s\""
		% [other.caption, ui._menu_bar.title])
	pick.grab_focus()
	await process_frame
	_check(ui._menu_bar.title == pick.caption and ui._selected_drivers[0] == pick.id,
		"the racer setup's guide bar names %s again once focus returns to them, not \"%s\"" % [pick.caption, ui._menu_bar.title])


## The garage frame marks more rows above and below with flat chevrons, each shape based on the
## frame's edge: in the default skin a pale 60 x 12 face over a darker-gold underside spreading
## 3 px past each base corner, under the down chevron at most 4 px deeper and under the up one
## sharing its tip; in Retro Arcade a yellow face of 32 x 9 in an outline of 40 x 12. At the
## pulse's peak the up chevron's outermost shape, soft edge and all, stays at least 3 px clear of
## the art on the row above, and the down chevron ends at least 2 px short of the art on the row
## below, on every row of every column in both skins.
func _check_garage_chevrons(ui: CanvasLayer) -> void:
	ui._choose_players(1)
	ui._show_drivers(0)
	await process_frame
	var setup: Control = ui._overlay.get_node("RacerSelect")
	var highlight: Control = setup.get("_highlight")
	var up_shapes := Garage.Highlight.chevron_shapes(false, -1.0)
	var down_shapes := Garage.Highlight.chevron_shapes(false, 1.0)
	var face := Garage.Highlight.CHEVRON
	_check(up_shapes.size() == 2 and down_shapes.size() == 2 and up_shapes[1] == face and down_shapes[1] == face
		and is_equal_approx(up_shapes[0].x - face.x, 6.0) and is_equal_approx(down_shapes[0].x - face.x, 6.0)
		and is_equal_approx(up_shapes[0].y, face.y) and down_shapes[0].y > face.y and down_shapes[0].y - face.y <= 4.0
		and Garage.Highlight.CHEVRON_UNDERSIDE.is_equal_approx(Color("#c9a800", 0.5)),
		"the garage chevrons lie on a #c9a800 underside at half opacity, %s up and %s down, under a %s face"
			% [up_shapes[0], down_shapes[0], face])
	for snap: bool in [false, true]:
		# Retro Arcade fills chevrons without antialiasing; otherwise the soft edge reaches under
		# 2 px past the chevron's outermost shape.
		var soft := 0.0 if snap else 2.0
		for column: Garage.Column in setup.get("_columns"):
			var frame := Garage.Highlight.pulsed(Garage.Highlight.frame_for(column), 1.0 + MenuKit.PULSE_SCALE, snap)
			for direction: float in [-1.0, 1.0]:
				var edge := frame.position.y if direction < 0.0 else frame.end.y
				for shape: Vector2 in Garage.Highlight.chevron_shapes(snap, direction):
					var bounds := _polygon_bounds(Garage.Highlight.chevron(frame, direction, shape))
					var base := bounds.end.y if direction < 0.0 else bounds.position.y
					_check(bounds.size.is_equal_approx(shape) and is_equal_approx(base, edge)
						and is_equal_approx(bounds.get_center().x, frame.get_center().x),
						"the %s garage chevron is %s based at y %.1f, not %s on the frame's edge at %.1f"
						% ["up" if direction < 0.0 else "down", bounds.size, base, shape, edge])
			var tip := Garage.Highlight.chevron(frame, -1.0, Garage.Highlight.chevron_shapes(snap, -1.0)[0])[2].y - soft
			for row in range(1, column.picks.size()):
				column.centre_on(row, false)
				var above := column.picks[row - 1]
				var lowest := (column.position + column.strip.position + above.position - highlight.position).y
				lowest += above.art_bounds().end.y
				_check(tip - lowest >= 3.0, "the garage's up chevron%s reaches y %.1f, %.1f px under the art of %s above, not 3"
					% [" in Retro Arcade" if snap else "", tip, tip - lowest, above.caption])
			var reach := Garage.Highlight.chevron(frame, 1.0, Garage.Highlight.chevron_shapes(snap, 1.0)[0])[2].y + soft
			for row in column.picks.size() - 1:
				column.centre_on(row, false)
				var below := column.picks[row + 1]
				var art := below.art_bounds().position.y
				art += (column.position + column.strip.position + below.position - highlight.position).y
				_check(art - reach >= 2.0, "the garage's down chevron%s reaches y %.1f, %.1f px over the art of %s below, not 2"
					% [" in Retro Arcade" if snap else "", reach, art - reach, below.caption])
	setup.call("_centre_columns")
	ui.hide_pause()


func _polygon_bounds(points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds


## The retro check is one mark at two sizes: a 2 px ink frame around a green face of 6 x 6 cells,
## with a white tick stepping one cell right and up or down at a time, short arm on the left.
## 2 px cells make the 16 px check on rows and picks, and 4 px cells the 28 px course badge,
## which its 30 px badge must hold.
func _check_retro_check(badge: Control) -> void:
	_check(is_equal_approx(MenuKit.Pen.retro_check_side(2.0), 16.0)
		and is_equal_approx(MenuKit.Pen.retro_check_side(4.0), 28.0),
		"the retro check measures 16 px in 2 px cells and 28 px in 4 px cells, not %.0f and %.0f"
			% [MenuKit.Pen.retro_check_side(2.0), MenuKit.Pen.retro_check_side(4.0)])
	var tick: Array = MenuKit.RETRO_TICK
	var inside := true
	var stepped := true
	var elbow := 0
	for index in tick.size():
		var cell: Vector2i = tick[index]
		inside = inside and cell.x >= 0 and cell.y >= 0 and cell.x < MenuKit.RETRO_CHECK_CELLS \
			and cell.y < MenuKit.RETRO_CHECK_CELLS
		if index > 0:
			var step: Vector2i = cell - tick[index - 1]
			stepped = stepped and step.x == 1 and absi(step.y) == 1
		if cell.y > tick[elbow].y:
			elbow = index
	_check(inside and stepped and tick.size() >= 4, "the retro tick steps cell by cell inside its face: %s" % [tick])
	_check(elbow > 0 and elbow < tick.size() - 1 and elbow * 2 < tick.size(),
		"the retro tick turns low and left of centre, a check rather than a V: %s" % [tick])
	_check(badge != null and badge.size.x >= MenuKit.Pen.retro_check_side(4.0)
		and badge.size.y >= MenuKit.Pen.retro_check_side(4.0),
		"the course card's check badge holds the 28 px retro check")


## Whether a glyph outline's leftmost edge runs its full height, from the lowest point to the
## highest, as a B's stem does and an 8's rounded side does not.
func _stem_straight(outline: Dictionary) -> bool:
	var points: PackedVector3Array = outline.get("points", PackedVector3Array())
	if points.is_empty():
		return false
	var left := INF
	var low := INF
	var high := -INF
	for point in points:
		left = minf(left, point.x)
		low = minf(low, point.y)
		high = maxf(high, point.y)
	var stem_low := INF
	var stem_high := -INF
	for point in points:
		if point.x <= left + 0.5:
			stem_low = minf(stem_low, point.y)
			stem_high = maxf(stem_high, point.y)
	return stem_low <= low + 0.5 and stem_high >= high - 0.5


## FINISH! drops in fully opaque from its first frame: its strokes and shadow seen through a
## see-through fill read as a second, ghosted FINISH!. It still fades out once it has landed.
func _check_finish_opaque() -> void:
	var fade_from: float = RaceHud.RaceBanner.FINISH_IN + RaceHud.RaceBanner.FINISH_HOLD
	for t: float in [0.0, 1.0 / 60.0, 0.05, RaceHud.RaceBanner.FINISH_IN, fade_from]:
		_check(RaceHud.RaceBanner.finish_alpha(t) == 1.0,
			"FINISH! is fully opaque %.3f s in, not %.2f" % [t, RaceHud.RaceBanner.finish_alpha(t)])
	_check(is_equal_approx(RaceHud.RaceBanner.finish_alpha(fade_from + RaceHud.RaceBanner.FINISH_FADE * 0.5), 0.5)
		and is_zero_approx(RaceHud.RaceBanner.finish_alpha(fade_from + RaceHud.RaceBanner.FINISH_FADE)),
		"FINISH! fades out over its last %.1f s" % RaceHud.RaceBanner.FINISH_FADE)


## From FINISH! to the results cut the final place keeps to the bottom-right corner, as in
## MK8D, off the driver whom the finish camera frames in the middle of the view. From 1.2 s
## on, in a solo view and in both split panes, its digits stand a fifth of the view tall,
## their top at 72% of the view's height or lower and the numeral's right edge at most 24 px
## from the view's edge, wholly inside the view and right of its middle half.
func _check_finish_corner(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var cut: float = (load("res://main.gd") as GDScript).get_script_constant_map().get("FINISH_HOLD", 0.0)
	var settle: float = Interface.FINISH_PLACE_DELAY + Interface.FINISH_PLACE_TIME
	_check(settle <= 1.2 and cut > 1.2, "the finish place settles by 1.2 s, not %.2f s, before the results cut" % settle)
	var step := 0.05
	for players: int in [1, 2]:
		ui.show_race(players)
		await process_frame
		for player in players:
			(ui._hud[player].place as RaceHud.PlaceBadge).set_place(player + 1, false)
			ui.announce(player, Interface.Announcement.GO)
		await create_timer(0.7).timeout
		for player in players:
			ui.announce(player, Interface.Announcement.FINISH)
		var pane_size := Vector2(SIZES[0]) / Vector2(1, players)
		var misses: Array[String] = []
		var elapsed := 0.0
		while elapsed < cut:
			await create_timer(step).timeout
			elapsed += step
			if elapsed < 1.2:
				continue
			for player in players:
				var pane := Rect2(Vector2(0, player) * pane_size, pane_size)
				var place := ui._hud[player].place as RaceHud.PlaceBadge
				var rect: Rect2 = (place.get_parent() as Control).get_global_transform_with_canvas() * place.numeral_rect()
				var gap := pane.end.x - rect.end.x
				var top := (rect.position.y - pane.position.y) / pane.size.y
				var tall := rect.size.y / pane.size.y
				if gap < 0.0 or gap > 24.0 or top < 0.72 or absf(tall - 0.2) > 0.02 or rect.end.y > pane.end.y \
						or rect.position.x < pane.position.x + pane.size.x * 0.75:
					misses.append("player %d of %d at %.2f s: %.0f px from the edge, top at %.0f%%, %.0f%% tall, left at %.0f%%"
						% [player + 1, players, elapsed, gap, top * 100.0, tall * 100.0,
						(rect.position.x - pane.position.x) / pane.size.x * 100.0])
		_check(misses.is_empty(), "the %d-player final place keeps to the bottom-right corner from 1.2 s to the %.1f s cut%s"
			% [players, cut, "" if misses.is_empty() else ", not " + misses[0]])


## A new Time Trial record names itself after FINISH!, as MK8D's does. Announced with
## FINISH!, it waits for FINISH! to play out, then shows "New Record" in gold at 46 px over
## the finish view and is gone before the results open. Lesser notes still give way.
func _check_record_banner(ui: CanvasLayer) -> void:
	var cut: float = (load("res://main.gd") as GDScript).get_script_constant_map().get("FINISH_HOLD", 0.0)
	var step := 1.0 / 60.0
	for kind: int in [Interface.Announcement.RECORD, Interface.Announcement.NOTE]:
		ui.show_race(1)
		var banner: RaceHud.RaceBanner = ui._hud[0].banner
		ui.announce(0, Interface.Announcement.FINISH)
		ui.announce(0, kind, "" if kind == Interface.Announcement.RECORD else "Item")
		_check(banner.kind == RaceHud.RaceBanner.Kind.FINISH, "FINISH! stays up when %s arrives" % RaceHud.RaceBanner.Kind.keys()[kind])
		var elapsed := 0.0
		while banner.kind == RaceHud.RaceBanner.Kind.FINISH and elapsed < 5.0:
			banner._process(step)
			elapsed += step
		if kind == Interface.Announcement.NOTE:
			_check(banner.kind == RaceHud.RaceBanner.Kind.NONE, "a note that arrives during FINISH! never shows")
			continue
		_check(banner.kind == RaceHud.RaceBanner.Kind.RECORD and banner.text == "New Record" and banner._pixels == 46,
			"a record shows \"New Record\" at 46 px as FINISH! clears, not \"%s\" at %d px" % [banner.text, banner._pixels])
		_check(RaceHud.RaceBanner.RECORD_COLOR == Color("#ffd23a"), "the New Record note letters in gold")
		while banner.kind == RaceHud.RaceBanner.Kind.RECORD and elapsed < 5.0:
			banner._process(step)
			elapsed += step
		_check(banner.kind == RaceHud.RaceBanner.Kind.NONE and elapsed < cut,
			"the New Record note is gone before the results open %.2f s after the line, not at %.2f s" % [cut, elapsed])


## A Time Trial split reads as MK8D prints it, seconds under a minute and a race time from a
## minute up, in green ahead of the best run and red behind it, and is gone 3.3 s after it shows.
func _check_trial_split(ui: CanvasLayer) -> void:
	var cases := [[-0.392, "−0.392"], [1.204, "+1.204"], [0.795, "+0.795"], [-12.5, "−12.500"],
		[59.9996, "+1:00.000"], [-62.345, "−1:02.345"], [0.0004, "±0.000"], [0.0, "±0.000"]]
	for pair: Array in cases:
		var text := Interface.format_trial_delta(pair[0])
		_check(text == pair[1], "a %.4f s Time Trial gap reads \"%s\", not \"%s\"" % [pair[0], pair[1], text])
	ui.show_race(1)
	var clock: RaceHud.RaceClock = ui._hud[0].time
	for delta: float in [-0.392, 1.204]:
		ui.show_trial_split(delta)
		var shade := Color("#3ad070") if delta < 0.0 else Color("#ff4a4a")
		_check(clock.split_text == Interface.format_trial_delta(delta) and clock._split_color == shade,
			"a %.3f s split shows in #%s, not \"%s\" in #%s" % [delta, shade.to_html(false), clock.split_text,
			clock._split_color.to_html(false)])
	_check(Interface.RESULTS_AHEAD == RaceHud.AHEAD and Interface.RESULTS_BEHIND == RaceHud.BEHIND,
		"the results board's lap gaps share the split's green and red")
	var hold := RaceHud.RaceClock.SPLIT_TIME + RaceHud.RaceClock.SPLIT_FADE
	_check(is_equal_approx(hold, 3.3), "the split holds 3.0 s and fades over 0.3 s, not %.2f s in all" % hold)
	clock._process(hold - 0.05)
	_check(not clock.split_text.is_empty(), "the split is still fading out just before 3.3 s")
	clock._process(0.1)
	_check(clock.split_text.is_empty(), "the split is gone by 3.3 s")


## A countdown digit shows from its first frame and is still on screen when the next digit
## takes over, even a frame late, so no frame between two digits is empty.
func _check_count_fills_second() -> void:
	# The next digit replaces this one a second in, or a frame later at 30 fps.
	var late := 1.0 + 1.0 / 30.0
	var faintest := Vector2.INF
	var faintest_at := 0.0
	var t := 0.0
	while t <= late:
		var pose: Vector2 = RaceHud.RaceBanner.count_pose(t)
		if minf(pose.x, pose.y) < minf(faintest.x, faintest.y):
			faintest = pose
			faintest_at = t
		t += 1.0 / 240.0
	_check(faintest.x >= 0.4 and faintest.y >= 0.4,
		"a countdown digit shows from its first frame until a late next digit, not at %.0f%% size and %.0f%% opacity %.3f s in"
		% [faintest.x * 100.0, faintest.y * 100.0, faintest_at])
	var length: float = RaceHud.RaceBanner.COUNT_POP + RaceHud.RaceBanner.COUNT_SETTLE \
		+ RaceHud.RaceBanner.COUNT_HOLD + RaceHud.RaceBanner.COUNT_EXIT
	_check(length > late, "a countdown digit outlasts a late next digit, not just %.2f s" % length)


## A split pane's digit pops to full size with at most a 5% overshoot, so at its biggest it
## stays off the helmet of a driver on a back grid slot, while a solo digit keeps its bigger
## pop. The box each covers at its biggest grows with its own pop.
func _check_count_pop() -> void:
	var solo := 0.0
	var split := 0.0
	var t := 0.0
	while t <= RaceHud.RaceBanner.COUNT_POP + RaceHud.RaceBanner.COUNT_SETTLE:
		solo = maxf(solo, RaceHud.RaceBanner.count_pose(t).x)
		split = maxf(split, RaceHud.RaceBanner.count_pose(t, true).x)
		t += 1.0 / 960.0
	var settled := RaceHud.RaceBanner.count_pose(RaceHud.RaceBanner.COUNT_POP + RaceHud.RaceBanner.COUNT_SETTLE, true)
	_check(split >= 1.04 and split <= 1.05 + 0.001 and is_equal_approx(settled.x, 1.0) and solo > 1.15,
		"a split countdown digit pops to at most 1.05 and settles at 1, solo's further, not %.3f, %.3f and %.3f"
		% [split, settled.x, solo])
	# Every part of the box scales with the digit's size, so only the pop sets the ratio.
	var banner := RaceHud.RaceBanner.new()
	banner.size = Vector2(Interface.SIZE.x, Interface.SIZE.y * 0.5)
	banner.compact = true
	var split_box := banner.count_bounds("3").size.y
	banner.compact = false
	var solo_box := banner.count_bounds("3").size.y
	banner.free()
	var expected := RaceHud.RaceBanner.COUNT_PIXELS_COMPACT * split / (RaceHud.RaceBanner.COUNT_PIXELS * solo)
	_check(absf(split_box / solo_box - expected) < 0.01,
		"a countdown digit's biggest box follows its pop, %.1f px split against %.1f px solo" % [split_box, solo_box])


## The race opens on its first countdown digit. The page curtain that fades in the race goes
## the moment the "3" arrives, so the digit pops over an open course in step with the gantry
## lights and the beep, and it draws in the race page with the rest of the HUD.
func _check_count_opens_race(ui: CanvasLayer) -> void:
	for players: int in [1, 2]:
		var campus := Campus.new()
		ui.show_menu(campus.titles)
		campus.free()
		ui.show_race(players)
		_check(is_instance_valid(ui._curtain) and ui._curtain.visible,
			"a page curtain fades in the %d-player race" % players)
		ui.banner("3")
		_check(not is_instance_valid(ui._curtain) or not ui._curtain.visible,
			"the first countdown digit opens the %d-player race at once" % players)
		for player in players:
			var digit: RaceHud.RaceBanner = ui._hud[player].banner
			_check(digit.text == "3" and digit.z_index == 0,
				"player %d countdown digit draws in the race page, not lifted to z %d" % [player + 1, digit.z_index])


## Like MK8D's, a split pane's countdown stands about a third of the pane: a "3" whose
## capitals rise 105 to 115 px in a 360 px pane, popping and zooming clear of the divider
## above it. Solo digits are about a quarter of the view and settle lower, their tops at
## least 14% down the view, so more of the start gantry's name shows above them.
func _check_count_sizes(ui: CanvasLayer) -> void:
	for players: int in [1, 2]:
		ui.show_race(players)
		var height: float = Interface.SIZE.y / players
		for player in players:
			var banner: RaceHud.RaceBanner = ui._hud[player].banner
			var shown := banner.size
			banner.size = Vector2(Interface.SIZE.x, height)
			var cap := banner.count_pixels() * RaceHud.RaceBanner.TEXT_CAP
			var settled := banner.count_center().y + banner.count_pixels() \
				* (RaceHud.RaceBanner.TEXT_DROP - RaceHud.RaceBanner.TEXT_CAP)
			var top := minf(banner.count_bounds("3").position.y, banner.count_bounds("GO!").position.y)
			banner.size = shown
			if players > 1:
				_check(cap >= 105.0 and cap <= 115.0 and top >= 2.0,
					"player %d's split countdown stands 105-115 px clear of the divider, not %.0f px from %.1f px"
					% [player + 1, cap, top])
			else:
				_check(cap >= height * 0.24 and cap <= height * 0.27 and settled >= height * 0.14 and top >= 0.0,
					"the solo countdown stands a quarter of the view under the gantry name, not %.0f px from %.0f px"
					% [cap, settled])


## The course map draws computer drivers as 7 px dots (6 px on a split map) inside a 2 px rim
## of #1b1b2a, so they read on the light ribbon at 1280×720 and per pane, and this player's own
## marker stays the largest.
func _check_minimap_dots(ui: CanvasLayer) -> void:
	_check(Interface.Minimap.RIVAL_RIM == 2.0 and Interface.Minimap.RIVAL_RIM_COLOR == Color("#1b1b2a"),
		"computer drivers' map dots keep a 2 px #1b1b2a rim")
	for players: int in [1, 2]:
		ui.show_race(players)
		var dot := 6.0 if players > 1 else 7.0
		for player in players:
			var minimap: Interface.Minimap = ui._minimaps[player]
			var who := "player %d of %d" % [player + 1, players]
			_check(minimap.rival_radius() == dot,
				"%s draws %.0f px rival dots, not %.1f" % [who, dot, minimap.rival_radius()])
			_check(minimap.local_radius() > minimap.rival_radius() + 0.8 * minimap._badge_unit(),
				"%s keeps their own map marker larger than any rival's" % who)
			_check_minimap_pack(minimap, who)


## Eight karts piled on one spot, as on the start grid, fan out on the map so each rival dot
## shows over half its disc and clears this player's ring, within SPREAD_REACH of the spot,
## while this player's marker stays on its kart; eight karts apart all stay on their spots.
func _check_minimap_pack(minimap: Interface.Minimap, who: String) -> void:
	var saved_route := minimap.route
	var saved_bounds := minimap._bounds
	var saved_karts := minimap.karts
	var saved_items := minimap.kart_items
	var square := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, 0), Vector2(400, 0), Vector2(400, 400), Vector2(0, 400)]:
		square.append(corner)
	minimap.set_route(square)
	minimap.kart_items = PackedInt32Array()
	var pile := PackedVector2Array()
	pile.resize(8)
	pile.fill(Vector2(200, 0))
	minimap.karts = pile
	var home := minimap._fit_point(pile[0])
	var points := minimap.marker_points()
	var local := minimap.local_index
	var dot := minimap.rival_radius() + Interface.Minimap.RIVAL_RIM
	var closest := INF
	var nearest := INF
	var strays := 0
	for first in pile.size():
		if first == local:
			continue
		nearest = minf(nearest, points[first].distance_to(home))
		if points[first].distance_to(home) > Interface.Minimap.SPREAD_REACH * minimap.marker_radius(first) + 0.01:
			strays += 1
		for second in range(first + 1, pile.size()):
			if second != local:
				closest = minf(closest, points[first].distance_to(points[second]))
	_check(points[local] == home, "%s's own map marker stays on their kart in a pack" % who)
	_check(closest >= dot, "%s's piled map dots sit at least a dot's %.0f px radius apart, not %.1f px"
		% [who, dot, closest])
	_check(nearest >= minimap.marker_radius(local),
		"%s's piled map dots clear their own %.1f px marker, not %.1f px" % [who, minimap.marker_radius(local), nearest])
	_check(strays == 0, "%s's piled map dots stay near their karts' spot, but %d stray" % [who, strays])
	var apart := PackedVector2Array()
	for index in 8:
		apart.append(Vector2(200.0 * ((index + 1) % 3), 200.0 * floorf(index / 3.0)))
	minimap.karts = apart
	points = minimap.marker_points()
	var moved := 0.0
	for index in apart.size():
		moved = maxf(moved, points[index].distance_to(minimap._fit_point(apart[index])))
	_check(moved == 0.0, "%s's map markers apart stay on their karts' spots, not %.1f px off" % [who, moved])
	minimap._bounds = saved_bounds
	minimap.set_route(saved_route)
	minimap.karts = saved_karts
	minimap.kart_items = saved_items


## A lightning strike flashes only the struck player's view, and like MK8D's flash it never
## blanks the frame: a cool white at most half opaque as it lands, fading out within 0.15 s.
func _check_lightning_flash(ui: CanvasLayer) -> void:
	var landing := Interface.RaceEffects.flash_color(Interface.RaceEffects.FLASH_TIME)
	_check(landing.a >= 0.3 and landing.a <= 0.5 and landing.b > landing.r,
		"a lightning flash lands a cool white at most half opaque, not %s" % landing)
	var last := landing.a
	var fading := true
	for step in range(1, 16):
		var alpha := Interface.RaceEffects.flash_color(Interface.RaceEffects.FLASH_TIME - 0.01 * step).a
		fading = fading and alpha <= last
		last = alpha
	_check(fading and is_zero_approx(last), "a lightning flash only fades once it lands and is gone 0.15 s later")
	ui.show_race(2)
	ui.flash_lightning(1)
	var struck := ui._hud[1].effects as Interface.RaceEffects
	var spared := ui._hud[0].effects as Interface.RaceEffects
	_check(struck._flash > 0.0 and spared._flash == 0.0, "a lightning strike flashes only the struck player's view")


## Results row chips letter at 14 px or more and stay inside their white ring: "P1" and
## "P2" on a split-screen board, as a tag on a portrait or on the chip, and the initial of
## a driver without a portrait.
func _check_results_chips(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.show_results([
		{"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0,
			"tint": Color("#d84a3a")},
		{"place": 2, "name": "Rowan", "value": "2:11.002", "tint": Color("#3a7bd8")},
		{"place": 3, "name": "Juniper", "value": "2:12.310", "local": true, "player": 1, "screen": 1,
			"tint": Color("#3ad86a")}])
	await process_frame
	var chips: Array[String] = []
	for node: Node in ui._content.find_children("*", "Control", true, false):
		var plate := node as ResultsBoard.RowPlate
		if plate == null or plate.chip_text.is_empty():
			continue
		chips.append(plate.chip_text)
		_check(plate._chip_pixels >= 14,
			"the \"%s\" results chip letters at 14 px or more, not %d" % [plate.chip_text, plate._chip_pixels])
		_check(plate._chip_width <= 2.0 * plate.chip_radius(),
			"the \"%s\" results chip text fits its chip: %.1f px in %.1f" % [plate.chip_text, plate._chip_width,
				2.0 * plate.chip_radius()])
	chips.sort()
	_check(", ".join(chips) == "P1, P2, R", "split-screen results chips read P1, P2 and an initial, not %s" % [chips])


## Results rows, Grand Prix standings, split-screen rows, the spectator bar and the garage's
## Driver column show each driver's portrait from the atlas, drawn with mipmaps, in place of
## the monogram chip or helmet. A name outside the roster, or a driver whose atlas cell is
## empty or missing, keeps the monogram.
func _check_driver_portraits(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	for driver in DriverRoster.TOTAL:
		_check(DriverPortraits.driver_named(DriverRoster.name_for(driver)) == driver,
			"the portrait lookup finds %s by name" % DriverRoster.name_for(driver))
	_check(DriverPortraits.driver_named("Rowan") == -1 and not DriverPortraits.has_portrait(-1)
		and not DriverPortraits.has_portrait(DriverRoster.TOTAL), "names and ids outside the roster have no portrait")
	var atlas := Image.load_from_file(ProjectSettings.globalize_path(DriverPortraits.ATLAS_PATH))
	var blank := DriverPortraits.blank_cells(atlas)
	for driver in DriverRoster.TOTAL:
		_check(DriverPortraits.has_portrait(driver) != blank.has(driver),
			"%s's portrait shows exactly when the atlas cell holds one" % DriverRoster.name_for(driver))
	var emptied := atlas.duplicate() as Image
	emptied.fill_rect(Rect2i(DriverPortraits.region_for(3)), Color.TRANSPARENT)
	var cropped := atlas.get_region(Rect2i(0, 0, atlas.get_width(), DriverPortraits.CELL * 3))
	_check(DriverPortraits.blank_cells(emptied).has(3) and not DriverPortraits.blank_cells(emptied).has(4),
		"an empty atlas cell counts as a missing portrait")
	_check(DriverPortraits.blank_cells(cropped) == PackedInt32Array(range(DriverPortraits.COLUMNS * 3, DriverRoster.TOTAL)),
		"cells past the atlas's edge count as missing portraits")

	var pete := DriverRoster.name_for(DriverRoster.PETE)
	var rival := DriverRoster.name_for(5)
	var rows: Array = [
		{"place": 1, "name": pete, "value": "2:10.645", "local": true, "player": 0, "screen": 0,
			"tint": Color("#d84a3a")},
		{"place": 2, "name": rival, "value": "2:11.002", "tint": Color("#3a7bd8")},
		{"place": 3, "name": "Rowan", "value": "2:12.310", "tint": Color("#3ad86a")}]
	ui.show_results(rows)
	await process_frame
	var plates := _row_plates(ui)
	_check_row_portrait(plates.get(pete), DriverRoster.PETE, "", "the solo results row")
	_check_row_portrait(plates.get(rival), 5, "", "a rival's results row")
	var stranger: ResultsBoard.RowPlate = plates.get("Rowan")
	_check(stranger != null and not stranger.has_portrait() and stranger.chip_text == "R",
		"a results row outside the roster keeps its initial chip")

	DriverPortraits.Cells._blank[5] = true
	ui.show_results(rows)
	await process_frame
	var missing: ResultsBoard.RowPlate = _row_plates(ui).get(rival)
	_check(missing != null and not missing.has_portrait() and missing.chip_text == rival.left(1).to_upper(),
		"a driver whose atlas cell is empty keeps the initial chip")
	DriverPortraits.Cells._blank.erase(5)

	ui.show_results([rows[0], rows[1], rows[2].merged({"local": true, "player": 1, "screen": 1})])
	await process_frame
	_check_row_portrait(_row_plates(ui).get(pete), DriverRoster.PETE, "P1", "the split-screen results row")

	var standings: Array[Dictionary] = [
		{"name": pete, "points": 25, "round_points": 15, "round_place": 1, "rank": 1, "finish": "2:15.555",
			"local": true, "player": 0, "screen": 0},
		{"name": rival, "points": 22, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:15.905"},
		{"name": "Guest", "character": 7, "points": 10, "round_points": 10, "round_place": 3, "rank": 3,
			"finish": "2:16.204"}]
	ui.show_championship_results(standings, 1, 4, "Union Run", "")
	await process_frame
	plates = _row_plates(ui)
	_check_row_portrait(plates.get(pete), DriverRoster.PETE, "", "the Grand Prix standings row")
	_check_row_portrait(plates.get(rival), 5, "", "a rival's Grand Prix standings row")
	_check_row_portrait(plates.get("Guest"), 7, "", "a standings row that names its driver id")

	ui.show_race(1)
	ui.show_grand_prix_spectator(0, rival, "Next Race", PackedStringArray(["A", "D"]), KEY_ENTER, false, 1)
	await process_frame
	var cue: ResultsBoard.SpectatorCue = ui._hud[0].spectator.cue
	_check(cue.portrait.visible and _shows_portrait(cue.portrait, 5),
		"the spectator bar shows the followed driver's portrait")
	var plate_top := ResultsBoard.SpectatorCue.PLATE_TOP
	var plate_bottom := plate_top + ResultsBoard.SpectatorCue.PLATE_HEIGHT
	_check(cue._label_box.position.x >= cue.portrait.get_rect().end.x and cue.portrait.size == Vector2(32, 32)
		and cue.portrait.position.y >= plate_top and cue.portrait.get_rect().end.y <= plate_bottom,
		"the spectator portrait, 32 px, sits on the cue's plate left of the name")
	ui.show_grand_prix_spectator(0, "Rowan", "Next Race", PackedStringArray(["A", "D"]), KEY_ENTER, false, 2)
	await process_frame
	_check(not cue.portrait.visible and cue.portrait.texture == null,
		"the spectator bar drops the portrait for a driver without one")

	ui._choose_players(1)
	ui._show_drivers(0)
	await process_frame
	var setup: Control = ui._overlay.get_node("RacerSelect")
	var shown := 0
	for column: Garage.Column in setup.get("_columns"):
		for pick: Garage.Pick in column.picks:
			if pick.kind != Garage.DRIVER:
				_check(pick.portrait == null, "the garage's %s pick has no portrait" % pick.caption)
				continue
			shown += int(_shows_portrait(pick.portrait, pick.id))
			_check_garage_portrait(pick)
	_check(shown == DriverRoster.TOTAL, "the garage's Driver column shows all %d portraits, not %d"
		% [DriverRoster.TOTAL, shown])
	ui.hide_pause()


## A garage driver's portrait fills its pick's portrait box: a square as tall as the art box,
## centred in the pick.
func _check_garage_portrait(pick: Garage.Pick) -> void:
	var portrait := pick.portrait
	if portrait == null:
		_check(false, "the garage's %s pick has a portrait" % pick.caption)
		return
	var box := portrait.get_rect()
	var middle := pick.size * 0.5
	_check(box == pick.portrait_box() and is_equal_approx(box.size.x, pick.art_box().size.y)
		and is_equal_approx(box.size.x, box.size.y) and absf(box.get_center().x - middle.x) <= 0.5
		and absf(box.get_center().y - middle.y) <= 0.5,
		"the garage portrait of %s fills %s, a square as tall as the art box centred in its %s pick"
		% [pick.caption, box, pick.size])


## The results rows on screen by the name they show.
func _row_plates(ui: CanvasLayer) -> Dictionary:
	var plates := {}
	for node: Node in ui._content.find_children("*", "Control", true, false):
		var plate := node as ResultsBoard.RowPlate
		if plate == null or plate.is_queued_for_deletion():
			continue
		var labels := plate.find_children("*", "Label", true, false)
		if not labels.is_empty():
			plates[(labels[0] as Label).text] = plate
	return plates


## Whether portrait shows driver's cell of the atlas, drawn with mipmaps.
func _shows_portrait(portrait: DriverPortraits.Portrait, driver: int) -> bool:
	return (portrait != null and portrait.driver == driver and portrait.texture is AtlasTexture
		and portrait.texture.atlas != null and portrait.texture.region == DriverPortraits.region_for(driver)
		and portrait.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)


## A results row shows driver's portrait, tagged tag, with no chip behind it, its name to
## the right and its head short of the row above.
func _check_row_portrait(plate: ResultsBoard.RowPlate, driver: int, tag: String, name: String) -> void:
	if plate == null:
		_check(false, "%s is missing" % name)
		return
	_check(plate.has_portrait() and _shows_portrait(plate.portrait, driver),
		"%s shows %s's portrait" % [name, DriverRoster.name_for(driver)])
	_check(plate.chip_text == tag and plate.portrait.tag == tag, "%s tags its portrait \"%s\", not \"%s\""
		% [name, tag, plate.portrait.tag])
	var corner := plate.portrait.tag_box()
	_check(tag.is_empty() or (plate.portrait.tag_pixels >= 14 and corner.position.y >= plate.portrait.size.y * 0.5
		and corner.end.x <= plate.portrait.size.x), "%s letters its \"%s\" tag at 14 px or more in the portrait's lower corner"
		% [name, tag])
	var side := plate.portrait.size
	_check(side.x == side.y and side.x >= 34.0 and side.x <= 40.0, "%s draws a 34-40 px portrait, not %s" % [name, side])
	var line := plate.find_children("*", "HBoxContainer", false, false)
	_check(not line.is_empty() and (line[0] as Control).position.x >= plate.portrait.get_rect().end.x,
		"%s starts its name right of the portrait" % name)
	var gap := Interface.RESULTS_ROW_STEP - Interface.RESULTS_ROW_HEIGHT
	_check(plate.portrait.position.y > -gap and plate.portrait.get_rect().end.y <= plate.size.y + 1.0,
		"%s keeps the portrait off the row above" % name)


## Retro Arcade letters numbers in the HUD's Nunito: Pixelify's 5 reads as an S and its C
## as an O, so only text of 33 px or more without digits stays pixel lettered. The place,
## coins, lap, clock and countdown digits measure in Nunito, as do the results' numerals,
## chips, times, small labels and tags, while GO! and the champion's name keep Pixelify.
func _check_retro_numbers(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.set_graphics_quality(Presentation.Quality.RETRO, {}, {}, false)
	ui.show_race(1)
	await process_frame
	var fields: Dictionary = ui._hud[0]
	var place: RaceHud.PlaceBadge = fields.place
	var strip: RaceHud.CoinLapStrip = fields.strip
	var clock: RaceHud.RaceClock = fields.time
	var banner: RaceHud.RaceBanner = fields.banner
	place.set_place(5, false)
	strip.set_coins(5)
	strip.set_lap(2, 3)
	clock.set_text("0:55.555")
	_check(place.retro and strip.retro and clock.retro and banner.retro, "Retro Arcade reaches the race HUD")
	_check(is_equal_approx(place._digit_width, _width_in(place.font, "5", place.digit_pixels))
		and is_equal_approx(place._suffix_width, _width_in(place.font, "th", place.suffix_pixels)),
		"the retro place \"5th\" letters in Nunito, not Pixelify")
	_check(is_equal_approx(strip._first_width, _width_in(strip.font, "00", strip._pixels))
		and is_equal_approx(strip._second_width, _width_in(strip.font, "8", strip._pixels)),
		"the retro coin count and lap letter in Nunito, not Pixelify")
	_check(is_equal_approx(clock._width, _width_in(clock.font, clock.text, clock._pixels)),
		"the retro race clock letters in Nunito, not Pixelify")
	ui.banner("3")
	_check(banner.text == "3" and is_equal_approx(banner._width, _width_in(banner.font, "3", banner._pixels)),
		"the retro countdown letters its digits in Nunito, not Pixelify")
	ui.banner("GO!")
	_check(banner.text == "GO!" and is_equal_approx(banner._width, _width_in(banner.retro_font, "GO!", banner._pixels)),
		"the retro countdown keeps GO! in Pixelify")

	ui.show_results([
		{"place": 1, "name": "Purdue Pete", "value": "2:15.555", "local": true, "player": 0, "screen": 0,
			"tint": Color("#d84a3a"), "tag": "RECORD"},
		{"place": 2, "name": "Rowan", "value": "2:15.905", "detail": "+0.350", "tone": "behind",
			"tint": Color("#3a7bd8")}])
	await process_frame
	_check_retro_labels(ui, "retro race results")
	var numerals := 0
	var marks := 0
	for node: Node in ui._content.find_children("*", "Control", true, false):
		var numeral := node as ResultsBoard.RankNumeral
		if numeral != null and not numeral._text.is_empty():
			numerals += 1
			_check(numeral.retro and is_equal_approx(numeral._width, _width_in(numeral.font, numeral._text, numeral.pixels)),
				"the retro results place %s letters in Nunito, not Pixelify" % numeral._text)
		var plate := node as ResultsBoard.RowPlate
		if plate == null or (not plate.has_portrait() and plate.chip_text.is_empty()):
			continue
		marks += 1
		if not plate.chip_text.is_empty():
			_check(plate.retro and is_equal_approx(plate._chip_width,
				_width_in(plate.font, plate.chip_text, plate._chip_pixels)),
				"the retro results chip \"%s\" letters in Nunito, not Pixelify" % plate.chip_text)
		if plate.has_portrait():
			_check(plate.portrait.retro and plate.portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS,
				"the retro results portrait samples the nearest mipmap texel")
	_check(numerals == 2 and marks == 2,
		"retro race results show two place numerals and two portraits or chips, not %d and %d" % [numerals, marks])

	var standings: Array[Dictionary] = [
		{"name": "Purdue Pete", "points": 25, "round_points": 15, "round_place": 1, "rank": 1,
			"finish": "2:15.555", "local": true, "player": 0, "screen": 0},
		{"name": "Rowan", "points": 22, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:15.905"}]
	ui.show_championship_results(standings, 2, 2, "", "")
	await process_frame
	_check_retro_labels(ui, "retro final standings")
	var champion := false
	for label: Label in ui._content.find_children("*", "Label", true, false):
		if label.text == "Purdue Pete" and label.get_theme_font_size("font_size") >= RaceHud.HudWidget.PIXEL_FONT_MIN:
			champion = label.get_theme_font("font") == ui._retro_display_font
	_check(champion, "retro final standings keep the champion's name in Pixelify")
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)


## Labels on the results page use Pixelify only for text of 33 px or more without digits.
func _check_retro_labels(ui: CanvasLayer, name: String) -> void:
	var wrong: Array[String] = []
	for label: Label in ui._content.find_children("*", "Label", true, false):
		if label.text.is_empty() or label.get_theme_font("font") != ui._retro_display_font:
			continue
		var pixels := label.get_theme_font_size("font_size")
		if pixels < RaceHud.HudWidget.PIXEL_FONT_MIN or _has_digit(label.text):
			wrong.append("\"%s\" %d px" % [label.text, pixels])
	_check(wrong.is_empty(), "%s letter numbers and small text in Nunito, not Pixelify: %s" % [name, ", ".join(wrong)])


## Retro Arcade letters the results header's title at 33 px, the smallest size that keeps
## Pixelify, in race and Grand Prix results alike, and the longest title, the battle
## arena's, still fits its plate whole. The standard looks keep a 30 px Nunito title.
func _check_results_heading(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var arena := BattleArena.TITLE
	var standings: Array[Dictionary] = [{"name": "Purdue Pete", "points": 25, "round_points": 15, "round_place": 1,
		"rank": 1, "finish": "2:15.555", "local": true, "player": 0, "screen": 0}]
	for retro: bool in [true, false]:
		ui.set_graphics_quality(Presentation.Quality.RETRO if retro else Presentation.Quality.BALANCED, {}, {}, false)
		var look := "Retro Arcade" if retro else "the standard look"
		for title: String in [arena, "Indoor Cup"]:
			if title == arena:
				ui.show_battle_results([{"place": 1, "name": "Purdue Pete", "value": "3", "local": true}],
					"Pennant Survival")
			else:
				ui.show_championship_results(standings, 2, 2, "", "", title)
			await process_frame
			var heading: Label = null
			for child in ui._content.get_children():
				var label := child as Label
				if label != null and label.text == title:
					heading = label
			_check(heading != null, "%s results show the title %s" % [look, title])
			if heading == null:
				continue
			var pixels := heading.get_theme_font_size("font_size")
			var font := heading.get_theme_font("font")
			if not retro:
				_check(pixels == 30 and font == ui._display_font,
					"the standard look letters the results title %s in Nunito at 30 px, not %d px" % [title, pixels])
				continue
			_check(pixels == RaceHud.HudWidget.PIXEL_FONT_MIN and font == ui._retro_display_font,
				"Retro Arcade letters the results title %s in Pixelify at %d px, not %d px in %s" % [title,
					RaceHud.HudWidget.PIXEL_FONT_MIN, pixels, "Pixelify" if font == ui._retro_display_font else "Nunito"])
			var room := heading.size.x - heading.get_theme_stylebox("normal").get_minimum_size().x
			_check(_width_in(font, title, pixels) <= room, "the retro results title %s fits its plate whole: %.0f px in %.0f"
				% [title, _width_in(font, title, pixels), room])
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)


func _has_digit(text: String) -> bool:
	for index in text.length():
		var code := text.unicode_at(index)
		if code >= 48 and code <= 57:
			return true
	return false


func _width_in(font: Font, text: String, pixels: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x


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
	var shown: float = Interface.RESULTS_ACTIONS_DELAY + Interface.RESULTS_ACTIONS_FADE
	_check(shown <= 0.8 + 0.001, "the results guide bar is fully shown by 0.8 s, not %.2f s" % shown)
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


## Grand Prix standings open in this race's finishing order with each driver's time. As
## the field slides into the new standings the times fade, since they would no longer read
## in order, and the totals stand alone, as in MK8D.
func _check_standings_points_only(ui: CanvasLayer) -> void:
	var entries: Array[Dictionary] = [
		{"name": "Driver A", "points": 40, "round_points": 12, "round_place": 2, "rank": 1,
			"finish": "1:37.887", "local": true, "player": 0, "screen": 0},
		{"name": "Driver B", "points": 33, "round_points": 15, "round_place": 1, "rank": 2, "finish": "1:35.147"},
		{"name": "Driver C", "points": 20, "round_points": 10, "round_place": 3, "rank": 3, "finish": "1:39.010"}]
	ui.show_championship_results(entries, 2, 4, "Union Run", "")
	await process_frame
	var times: Array[Label] = []
	for label: Label in ui._content.find_children("FinishTime", "Label", true, false):
		if not label.is_queued_for_deletion():
			times.append(label)
	_check(times.size() == entries.size() and times.all(func(label: Label) -> bool: return label.modulate.a > 0.99),
		"the standings open with all %d race times shown, not %d" % [entries.size(), times.size()])
	await create_timer(Interface.STANDINGS_RESORT - 0.3).timeout
	_check(times.all(func(label: Label) -> bool: return label.modulate.a > 0.99),
		"the race times stay until the standings re-sort")
	await create_timer(0.3 + Interface.STANDINGS_TIME_FADE + 0.15).timeout
	_check(times.all(func(label: Label) -> bool: return label.modulate.a < 0.01),
		"the race times have faded once the standings re-sort")
	var plates := _row_plates(ui)
	for entry: Dictionary in entries:
		var plate: ResultsBoard.RowPlate = plates.get(entry.name)
		var total := ""
		if plate != null:
			for label: Label in plate.find_children("*", "Label", true, false):
				if label.text == str(entry.points) and label.modulate.a > 0.99 and label.is_visible_in_tree():
					total = label.text
		_check(total == str(entry.points), "%s's re-sorted standings row shows %d points" % [entry.name, entry.points])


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
## without one. Time Trial shows it beside the big finish time, never on a lap row.
func _check_results_record_once(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var driver := {"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0}
	var rival := {"place": 2, "name": "Rowan", "value": "2:11.002"}
	ui.show_results([driver.merged({"tag": "RECORD"}), rival])
	await _check_record_tags(ui, 1, "race results with a record")
	ui.show_results([driver, rival])
	await _check_record_tags(ui, 0, "race results without a record")
	var laps := [{"name": "Lap 1", "value": "0:43.120"}]
	ui.show_trial_results(laps, "2:10.645", "", true)
	await _check_record_tags(ui, 1, "time trial results with a record", true)
	ui.show_trial_results(laps, "2:10.645", "2:09.000")
	await _check_record_tags(ui, 0, "time trial results without a record", true)


## RECORD letters at 16 px or more on a 24 px pill. A race tags the driver's row with it.
## A Time Trial (beside_time) tags its big finish time instead: a gold tag right of the
## digits and level with them.
func _check_record_tags(ui: CanvasLayer, expected: int, name: String, beside_time := false) -> void:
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
		if not beside_time:
			_check(pill.get_parent().get_parent() is ResultsBoard.RowPlate, "%s tag RECORD on the driver's row" % name)
			continue
		var line := pill.get_parent() as Control
		var time := line.get_child(0) as Label
		_check(line.name == "TrialTime" and time != null and time.text == "2:10.645",
			"%s tag the big finish time with RECORD, not a row" % name)
		if time == null:
			continue
		var gap := pill.position.x - time.get_rect().end.x
		var drift := absf(pill.get_rect().get_center().y - time.get_rect().get_center().y)
		_check(gap >= 8.0 and drift <= 4.0,
			"%s set RECORD right of the time and level with it, not %.0f px after it and %.0f px off" % [name, gap, drift])
		_check(ui._flat_style(pill, "panel").bg_color.is_equal_approx(ResultsBoard.RECORD),
			"%s fill the RECORD tag in the record gold" % name)


## A Time Trial without a record captions its big time "Finish Time" and shows the best to
## beat as a "Best" label and the time, set apart by the row's gap rather than by spaces.
func _check_trial_best(ui: CanvasLayer) -> void:
	ui.show_trial_results([{"name": "Lap 1", "value": "0:43.120"}], "2:10.645", "2:09.000")
	await process_frame
	await process_frame
	var caption := false
	var best: Label
	for label: Label in ui._content.find_children("*", "Label", true, false):
		caption = caption or label.text == "Finish Time"
		if label.text == "Best":
			best = label
	_check(caption, "Time Trial results caption the big time \"Finish Time\"")
	var time: Label
	if best != null and best.get_index() + 1 < best.get_parent().get_child_count():
		time = best.get_parent().get_child(best.get_index() + 1) as Label
	_check(time != null and time.text == "2:09.000" and time.position.x - best.get_rect().end.x >= 8.0,
		"Time Trial results show \"Best\" and the time to beat as two labels with a gap")


## Time Trial results list the laps on the board, in Title Case, and show the finish time
## once, large beside it, as MK8D does. The board repeats neither the time nor the best:
## "Best" and the time to beat show under the big time, and only on a run with no record.
func _check_trial_board(ui: CanvasLayer) -> void:
	var laps: Array[Dictionary] = []
	for lap in 3:
		laps.append({"name": "Lap %d" % (lap + 1), "value": "0:4%d.120" % (lap + 1)})
	for record: bool in [true, false]:
		var run := "a record run" if record else "a run short of the record"
		ui.show_trial_results(laps, "2:10.645", "" if record else "2:11.000", record)
		await process_frame
		var rows: Array[String] = []
		var repeats: Array[String] = []
		var times := 0
		var bests := 0
		for control: Control in ui._content.find_children("*", "Control", true, false):
			if control is ResultsBoard.RowPlate:
				var labels := control.find_children("*", "Label", true, false)
				rows.append((labels[0] as Label).text if not labels.is_empty() else "")
			elif control is Label and control.is_visible_in_tree():
				var text := (control as Label).text
				times += int(text == "2:10.645")
				bests += int(text == "Best" or text == "2:11.000")
				if text.to_upper() in ["TIME", "PERSONAL BEST"]:
					repeats.append(text)
		_check(rows == ["Lap 1", "Lap 2", "Lap 3"], "%s's Time Trial board lists Lap 1 to 3 alone, not %s" % [run, rows])
		_check(repeats.is_empty(), "%s's Time Trial results repeat the time as %s" % [run, repeats])
		_check(times == 1, "%s's Time Trial results show the finish time once, not %d times" % [run, times])
		_check(bests == (0 if record else 2), "%s's Time Trial results show the best to beat %s"
			% [run, "nowhere" if record else "once, as \"Best\" and its time"])


## A record's tag pops in beside the finish time, and once it has, a glint sweeps across
## it under its lettering: 0.4 s long, then again every 3 s, never past its round ends.
func _check_record_shine(ui: CanvasLayer) -> void:
	ui.show_trial_results([{"name": "Lap 1", "value": "0:43.120"}], "2:10.645", "", true)
	await process_frame
	await process_frame
	var tag := ui._content.find_child("RecordTag", true, false) as Control
	var shine: ResultsBoard.Shine = null
	if tag != null and tag.get_child_count() > 0:
		shine = tag.get_child(0) as ResultsBoard.Shine
	_check(shine != null, "a record's tag carries a glint under its lettering")
	if shine == null:
		return
	_check(shine.delay >= Interface.TRIAL_RECORD_DELAY + 0.3, "a record's glint waits for its tag to pop in")
	var box := Rect2(-shine.position, tag.size).grow(0.01)
	var strays := 0
	var pieces := 0
	for at: float in [-0.01, 0.0, 0.2, 0.39, 0.41, 2.9, 3.1]:
		shine._time = shine.delay + at
		var sweeping := fmod(maxf(at, 0.0), ResultsBoard.Shine.PERIOD) < ResultsBoard.Shine.SWEEP and at >= 0.0
		_check((shine.progress() >= 0.0) == sweeping,
			"a record's glint %s %.2f s after its delay" % ["sweeps" if sweeping else "rests", at])
		for piece in shine.glint():
			pieces += 1
			for point in piece:
				strays += int(not box.has_point(point))
	_check(pieces > 0 and strays == 0, "a record's glint stays inside its tag, not %d points outside" % strays)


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
## over the header plate's Title Case title. A projected time dims no further than 70%, and
## a driver with no time yet shows none rather than dashes.
func _check_results_text_floors(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.set_selected_track(0)
	var course := str(ui._titles[0]) if not ui._titles.is_empty() else ""
	_check(not course.is_empty() and course != course.to_upper(), "the first course has a Title Case name")
	_check(Interface.NO_TIME.is_empty(), "a driver with no time yet shows none, not \"%s\"" % Interface.NO_TIME)
	var cc := "%dcc" % ui._race_cc
	var driver := {"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0,
		"tag": "RECORD"}
	var rival := {"place": 2, "name": "Rowan", "value": "2:11.002", "detail": "+0.357", "tone": "behind"}
	var racing := {"place": 3, "name": "Pace Car", "value": PROJECTED_TIME, "muted": true}
	var stalled := {"place": 4, "name": "Ellis", "value": Interface.NO_TIME, "muted": true}
	ui.show_results([driver, rival, racing, stalled])
	await _check_results_text(ui, 18, cc, course, "solo race results", PROJECTED_TIME)

	var second := {"place": 4, "name": "Juniper", "value": Interface.NO_TIME, "muted": true, "local": true, "player": 1,
		"screen": 1, "detail": "Lap 2/3"}
	ui.show_results([driver, rival, racing, second])
	await _check_results_text(ui, 16, cc, course, "split-screen race results", PROJECTED_TIME)

	var entries: Array[Dictionary] = [
		{"name": "Purdue Pete", "points": 15, "round_points": 15, "round_place": 1, "rank": 1,
			"finish": "2:10.645", "local": true, "player": 0, "screen": 0},
		{"name": "Rowan", "points": 12, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:11.002"}]
	ui.show_championship_results(entries, 1, 2, "Union Run", "")
	await _check_results_text(ui, 18, "Race 1 of 2", "Grand Prix", "Grand Prix round results")
	_check(is_instance_valid(ui._results_bar) and ui._results_bar.title == "Next: Union Run",
		"Grand Prix round results name the next course as \"Next: Union Run\"")
	ui.show_championship_results(entries, 2, 2, "", "Tiebreak · most wins", "Campus Cup")
	await _check_results_text(ui, 18, "Final Standings", "Campus Cup", "Grand Prix final standings")

	var laps := [{"name": "Lap 1", "value": "0:43.120", "detail": "−0.250", "tone": "ahead"}]
	ui.show_trial_results(laps, "2:10.645", "", true)
	await _check_results_text(ui, 18, "Time Trial", course, "time trial results with a record")
	ui.show_trial_results(laps, "2:10.645", "2:09.000")
	await _check_results_text(ui, 18, "Time Trial", course, "time trial results short of the record")
	ui.show_battle_results([{"place": 1, "name": "Purdue Pete", "value": "3", "local": true}],
		"Pennant Survival")
	await _check_results_text(ui, 18, "Pennant Survival", BattleArena.TITLE, "battle results")


## Every label on the results page is at least floor_pixels, or 16 on a tag; the header
## caption reads caption at 20 px over the title; no time stands in dashes and nothing but the
## RECORD tag is in capitals; and the projected time, if any, shows at 70% or more.
func _check_results_text(ui: CanvasLayer, floor_pixels: int, caption: String, title: String, name: String,
		projected := "") -> void:
	# The board, its places and the guide bar have all played in by now.
	await create_timer(RESULTS_BAR_WAIT).timeout
	var small: Array[String] = []
	var faint: Array[String] = []
	var loud: Array[String] = []
	var captions := 0
	var titles := 0
	var projections := 0
	for label: Label in ui._content.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		var text := label.text
		var pixels := label.get_theme_font_size("font_size")
		if pixels < (16 if label.get_parent() is PanelContainer else floor_pixels):
			small.append("\"%s\" %d px" % [text, pixels])
		if text == caption and pixels == 20:
			captions += 1
		if text == title and label.get_parent() == ui._content:
			titles += 1
		var capitals := text.length() >= 3 and text == text.to_upper() and text != text.to_lower()
		if text.contains("--") or (capitals and text != "RECORD"):
			loud.append("\"%s\"" % text)
		if text == projected:
			projections += 1
			if label.modulate.a < 0.7 - 0.001:
				faint.append("%.2f" % label.modulate.a)
	_check(small.is_empty(), "%s letter everything at %d px or more: %s" % [name, floor_pixels, ", ".join(small)])
	_check(captions == 1, "%s caption the header \"%s\" at 20 px" % [name, caption])
	_check(titles == 1, "%s title the header plate \"%s\", in Title Case" % [name, title])
	_check(loud.is_empty(), "%s show no dashed time and nothing in capitals but RECORD: %s" % [name, ", ".join(loud)])
	if not projected.is_empty():
		_check(projections > 0 and faint.is_empty(), "%s show the projected time %s at 70%% or more, not %s"
			% [name, projected, ", ".join(faint) if projections > 0 else "missing"])


## Every results title shows whole, with no ellipsis, inside the slanted header plate at
## 1280×720, with solo and split-screen rows, in the standard look and Retro Arcade: each
## selectable course over race and Time Trial results, the battle arena, and each cup and
## the Grand Prix over the final standings. A name longer than any in the catalog shrinks
## to the floor and then widens the plate, which stays clear of the trophy on the left.
func _check_results_titles_fit(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	var cc := "%dcc" % ui._race_cc
	var pete := {"place": 1, "name": "Purdue Pete", "value": "2:10.645", "local": true, "player": 0, "screen": 0}
	var rowan := {"place": 2, "name": "Rowan", "value": "2:11.002"}
	var juniper := {"place": 3, "name": "Juniper", "value": "2:12.400", "local": true, "player": 1, "screen": 1}
	var laps := [{"name": "Lap 1", "value": "0:43.120", "detail": "−0.250", "tone": "ahead"}]
	var solo_standings: Array[Dictionary] = [
		{"name": "Purdue Pete", "points": 15, "round_points": 15, "round_place": 1, "rank": 1,
			"finish": "2:10.645", "local": true, "player": 0, "screen": 0},
		{"name": "Rowan", "points": 12, "round_points": 12, "round_place": 2, "rank": 2, "finish": "2:11.002"}]
	var split_standings: Array[Dictionary] = []
	split_standings.append_array(solo_standings)
	split_standings.append({"name": "Juniper", "points": 10, "round_points": 10, "round_place": 3, "rank": 3,
		"finish": "2:12.400", "local": true, "player": 1, "screen": 1})
	# The cup names, the Grand Prix a cupless standings page shows, and a name longer than any.
	var cups: Array[String] = []
	for cup: String in Interface.CUP_NAMES:
		cups.append(cup)
	cups.append("")
	var long_cup := "Engineering Mall Showdown Invitational Cup"
	cups.append(long_cup)
	var courses: Array[int] = []
	for index in ui._titles.size():
		if Campus.is_course_selectable(index):
			courses.append(index)
	_check(courses.size() >= 2, "the results title checks cover the selectable courses, not %d" % courses.size())
	for retro: bool in [false, true]:
		ui.set_graphics_quality(Presentation.Quality.RETRO if retro else Presentation.Quality.BALANCED, {}, {}, false)
		for split: bool in [false, true]:
			var view := "%s %s" % ["Retro Arcade" if retro else "standard", "split-screen" if split else "solo"]
			var rows := [pete, rowan, juniper] if split else [pete, rowan]
			for index in courses:
				var course := str(ui._titles[index])
				ui.set_selected_track(index)
				ui.show_results(rows)
				await _check_results_title(ui, cc, course, retro, "%s race results" % view)
				if not split:
					ui.show_trial_results(laps, "2:10.645", "2:09.000")
					await _check_results_title(ui, "Time Trial", course, retro, "%s Time Trial results" % view)
			ui.show_battle_results(rows, "Pennant Survival")
			await _check_results_title(ui, "Pennant Survival", BattleArena.TITLE, retro, "%s battle results" % view)
			for cup: String in cups:
				ui.show_championship_results(split_standings if split else solo_standings, 2, 2, "", "", cup)
				await _check_results_title(ui, "Final Standings", cup if not cup.is_empty() else "Grand Prix", retro,
					"%s final standings" % view, cup == long_cup)
	ui.set_graphics_quality(Presentation.Quality.BALANCED, {}, {}, false)


## The results page's header shows title whole inside its slanted plate, under caption whole.
## The title takes the largest size, from 30 px (33 px Pixelify in Retro Arcade) down to the
## 24 px floor, that fits its box, which Retro Arcade first widens to keep Pixelify; the plate
## widens only by what a title still too long needs, by no more than the allowance, and
## never over the trophy or places on the left. stretched says the plate must have widened.
func _check_results_title(ui: CanvasLayer, caption: String, title: String, retro: bool, name: String,
		stretched := false) -> void:
	await process_frame
	var plate: Control = null
	var heading: Label = null
	var tag: Label = null
	var left: Array[Control] = []
	for child in ui._content.get_children():
		if child is ResultsBoard.HeaderPlate:
			plate = child as Control
		elif child is ResultsBoard.Trophy or child is RaceHud.PlaceBadge:
			left.append(child as Control)
		var label := child as Label
		if label != null and label.text == title:
			heading = label
		elif label != null and label.text == caption and label.get_theme_font_size("font_size") == 20:
			tag = label
	_check(plate != null and heading != null and tag != null,
		"%s show a header plate with the caption %s over the title %s" % [name, caption, title])
	if plate == null or heading == null or tag == null:
		return
	var pixels := heading.get_theme_font_size("font_size")
	var font := heading.get_theme_font("font")
	var margin := heading.get_theme_stylebox("normal").get_minimum_size().x
	var width := _width_in(font, title, pixels)
	_check(width <= heading.size.x - margin,
		"%s show the title %s whole: %.0f px of lettering in %.0f" % [name, title, width, heading.size.x - margin])
	var caption_width := _width_in(tag.get_theme_font("font"), caption, 20)
	_check(caption_width <= tag.size.x - tag.get_theme_stylebox("normal").get_minimum_size().x,
		"%s show the caption %s whole: %.0f px of lettering in %.0f" % [name, caption, caption_width, tag.size.x])
	var inset := plate.size.y * ResultsBoard.SLANT
	var inside := plate.get_rect().grow_individual(-inset, 0.0, -inset, 0.0)
	var text := Rect2(heading.position + Vector2(heading.get_theme_stylebox("normal").get_margin(SIDE_LEFT), 0.0),
		Vector2(width, heading.size.y))
	_check(inside.encloses(text), "%s keep the title %s inside its slanted plate: %s in %s" % [name, title, text, inside])
	var start: int = RaceHud.HudWidget.PIXEL_FONT_MIN if retro else Interface.RESULTS_TITLE_PIXELS
	var allowed := Interface.RESULTS_TITLE_BOX.size.x + (Interface.RESULTS_TITLE_WIDEN if retro else 0.0)
	_check(pixels >= Interface.RESULTS_TITLE_FLOOR and pixels <= start, "%s letter the title %s at %d to %d px, not %d"
		% [name, title, Interface.RESULTS_TITLE_FLOOR, start, pixels])
	if pixels < start:
		var larger := _width_in(ui._results_face(title, pixels + 1), title, pixels + 1)
		_check(larger > allowed, "%s shrink the title %s no further than it must: %d px, though %d px fits in %.0f"
			% [name, title, pixels, pixels + 1, allowed])
	var widened := plate.size.x - Interface.RESULTS_HEADER.size.x
	var needed := clampf(ceilf(width - Interface.RESULTS_TITLE_BOX.size.x), 0.0, Interface.RESULTS_TITLE_WIDEN)
	_check(is_equal_approx(widened, needed) and is_equal_approx(plate.get_rect().end.x, Interface.RESULTS_HEADER.end.x)
		and is_equal_approx(heading.position.x, Interface.RESULTS_TITLE_BOX.position.x - widened),
		"%s widen the plate and title box to the left by the %.0f px the title %s needs, not %.0f"
		% [name, needed, title, widened])
	_check(widened <= 0.0 or retro or pixels == Interface.RESULTS_TITLE_FLOOR,
		"%s shrink the title %s to %d px before they widen the plate, not %d px"
		% [name, title, Interface.RESULTS_TITLE_FLOOR, pixels])
	_check(not stretched or widened > 0.0, "%s widen the plate for the long title %s" % [name, title])
	for node: Control in left:
		_check(not plate.get_rect().intersects(node.get_rect()), "%s keep the header plate clear of the %s on the left"
			% [name, "trophy" if node is ResultsBoard.Trophy else "place"])


## The held item slot measures 104 px with a 7 px stroke in solo at 1280×720 and 72 px or
## more in split screen. Its disc shades from #3a3f48 to #0d0f14, the art spans three
## quarters of it, and a white glow at α .35 behind the art sets the icons' dark outline
## ink off the disc at 3:1 or more.
func _check_item_slot(viewport: SubViewport, ui: CanvasLayer) -> void:
	viewport.size = SIZES[0]
	ui.show_race(1)
	await process_frame
	var ring: RaceHud.ItemRing = ui._hud[0].item
	_check(is_equal_approx(ring.size.x, 104.0) and is_equal_approx(ring.ring_width(), 7.0),
		"the solo item ring measures 104 px with a 7 px stroke, not %d px with %d px" % [ring.size.x, ring.ring_width()])
	var art := ring.icon_side() * RaceHud.ItemRing.ICON_ART_FILL / (ring.inner_radius() * 2.0)
	_check(absf(art - 0.75) < 0.01, "item art spans 75%% of the disc, not %d%%" % roundi(art * 100.0))
	ui.show_race(2)
	await process_frame
	for player in 2:
		var view_ring: RaceHud.ItemRing = ui._hud[player].item
		_check(view_ring.size.x >= 72.0, "player %d's split-screen item ring measures 72 px or more" % [player + 1])
	var disc := RaceHud.ItemRing._interior_texture()
	_check(_same_rgb(disc.gradient.sample(0.0), Color("#3a3f48"))
		and _same_rgb(disc.gradient.sample(1.0), Color("#0d0f14")), "the item disc shades from #3a3f48 to #0d0f14")
	var glow := RaceHud.ItemRing._glow_texture().gradient.sample(0.0)
	_check(_same_rgb(glow, Color.WHITE) and absf(glow.a - 0.35) < 0.01, "a white glow at α .35 sits behind the item art")
	# The disc under the middle of the art, where its gradient runs from fill_from to fill_to.
	var middle := Vector2(0.5, 0.5).distance_to(disc.fill_from) / disc.fill_to.distance_to(disc.fill_from)
	var lit := Color(disc.gradient.sample(middle), 1.0).blend(glow)
	var contrast := _contrast(lit, RaceHud.OUTLINE)
	_check(contrast >= 3.0, "item outline ink stands off the disc at 3:1 or more, not %.1f:1" % contrast)


## The incoming-shell badge keeps its #ffd400 "!" and rims its dark red, green or blue body in
## white at α .9, which stands off the body and a mid-grey road at 3:1 or more.
func _check_shell_badge() -> void:
	var rim: Color = Interface.ShellAlert.RIM
	_check(_same_rgb(rim, Color.WHITE) and absf(rim.a - 0.9) < 0.01 and Interface.ShellAlert.RIM_WIDTH >= 2.5,
		"the shell badge has a 2.5 px white rim at α .9")
	for body: Color in Interface.ShellAlert.BODIES:
		var on_body := _contrast(body.blend(rim), body)
		var road := Color(0.5, 0.5, 0.5)
		var on_road := _contrast(road.blend(rim), road)
		_check(on_body >= 3.0 and on_road >= 3.0,
			"the shell badge rim stands off its #%s body and the road at 3:1 or more, not %.1f:1 and %.1f:1"
				% [body.to_html(false), on_body, on_road])
	_check(_same_rgb(Interface.ShellAlert.BADGE, Color("#ffd400")), "the shell badge keeps its #ffd400 \"!\"")


## The battle strip as the grade asked: the points star stands at least as tall as the shield,
## on its own plate and left of the score; a lost shield swells 1.0→1.3→1.0 over 0.25 s through
## a red flash; and each point gained pops a gold "+1" out of the score that floats up clear of
## the strip and fades. Races keep their coin and flag layout.
func _check_battle_strip(ui: CanvasLayer) -> void:
	_check(is_equal_approx(CoinLapStrip.SHIELD_PULSE, 0.25) and is_equal_approx(1.0 + CoinLapStrip.SHIELD_SWELL, 1.3),
		"a lost shield pulses 1.0→1.3→1.0 over 0.25 s")
	for height: float in [44.0, 32.0]:
		var race: CoinLapStrip = CoinLapStrip.new()
		race.font = ui._digits_font
		race.setup(-1, height)
		_check(race.points_glyph_rect() == Rect2()
			and is_equal_approx(race._icon_center.x, roundf(height * 0.2) + height * 0.34)
			and is_equal_approx(race._second_x - race._mark_x, roundf(height * 0.66) + roundf(height * 0.1)),
			"a %.0f px race strip keeps its coin and flag layout" % height)
		race.free()
		for mode: int in [0, 1, 2]:
			var strip: CoinLapStrip = CoinLapStrip.new()
			strip.font = ui._digits_font
			strip.setup(mode, height)
			var who := "a %.0f px mode %d battle strip" % [height, mode]
			var star := strip.points_glyph_rect()
			var plate := Rect2(strip._plate_x, 0.0, strip.size.x - strip._plate_x, height) if mode == 0 \
				else Rect2(Vector2.ZERO, strip.size)
			_check(plate.encloses(star) and star.end.x < strip.points_x(),
				"%s keeps its points star %s on its plate %s, left of the score at %.1f"
					% [who, star, plate, strip.points_x()])
			_check(star.size.y >= 0.85 * height,
				"%s stands its points star %.1f px tall, not under %.1f" % [who, star.size.y, 0.85 * height])
			if mode == 0:
				var shield := strip.shield_glyph_rect()
				_check(star.size.y >= shield.size.y - 0.5 and star.size.x >= shield.size.x - 0.5,
					"%s's points star %s is no smaller than its shield %s" % [who, star.size, shield.size])
				_check(Rect2(0.0, 0.0, strip._first_end, height).encloses(shield) and shield.end.x < strip._first_x,
					"%s keeps its shield on the first plate, left of the shield count" % who)
			strip.set_battle(0, 3)
			strip._process(1.0)
			_check(strip.shield_scale() == 1.0 and strip.shield_flash() == 0.0 and strip.tick_alpha() == 0.0,
				"%s rests with its shield unflashed at 1.0 and no \"+1\"" % who)
			strip.set_battle(1, 2 if mode == 0 else 0)
			var score := strip._second if mode == 0 else strip.coin_text
			var middle := strip.points_x() + strip._width_of(score, strip._pixels) * 0.5
			var start := strip.tick_rect()
			_check(strip.tick_text == "+1" and strip.tick_alpha() == 1.0 and absf(start.get_center().x - middle) <= 1.0,
				"%s pops a \"+1\" out of the middle of its score, not \"%s\" at %.1f for %.1f"
					% [who, strip.tick_text, start.get_center().x, middle])
			if mode == 0:
				_check(strip.shield_scale() == 1.0 and strip.shield_flash() == 1.0,
					"%s flashes a lost shield fully red as it goes" % who)
			else:
				_check(strip.shield_flash() == 0.0, "%s has no shield to flash" % who)
			strip._process(CoinLapStrip.SHIELD_PULSE * 0.5)
			if mode == 0:
				_check(absf(strip.shield_scale() - 1.3) < 0.005 and strip.shield_flash() > 0.5,
					"%s swells its lost shield to 1.3, still red, at 0.125 s, not %.3f" % [who, strip.shield_scale()])
			strip._process(CoinLapStrip.SHIELD_PULSE * 0.5 + 0.001)
			_check(strip.shield_scale() == 1.0 and strip.shield_flash() == 0.0,
				"%s settles its shield back to 1.0, unflashed, by 0.25 s" % who)
			strip._process(CoinLapStrip.TICK_TIME * 0.5 - CoinLapStrip.SHIELD_PULSE - 0.001)
			var risen := strip.tick_rect()
			_check(strip.tick_alpha() == 1.0 and risen.end.y <= 0.0 and absf(risen.get_center().x - middle) <= 1.0,
				"%s floats its \"+1\" up clear above the strip at full alpha, not %s" % [who, risen])
			strip._process(CoinLapStrip.TICK_TIME * 0.3)
			_check(strip.tick_alpha() > 0.0 and strip.tick_alpha() < 1.0, "%s fades its \"+1\" at the end" % who)
			strip._process(CoinLapStrip.TICK_TIME * 0.2 + 0.001)
			_check(strip.tick_alpha() == 0.0 and strip.tick_rect() == Rect2(),
				"%s clears its \"+1\" after %.1f s" % [who, CoinLapStrip.TICK_TIME])
			strip.free()


func _same_rgb(a: Color, b: Color) -> bool:
	return a.to_html(false) == b.to_html(false)


## The WCAG contrast ratio between two opaque colours.
func _contrast(a: Color, b: Color) -> float:
	var first := _luminance(a)
	var second := _luminance(b)
	return (maxf(first, second) + 0.05) / (minf(first, second) + 0.05)


func _luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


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
## no Back, OK or Done button. A failed connection keeps its OK in the sheet. An untitled dialog,
## such as the offline pause, leaves the bar's title empty, as in MK8D.
func _check_dialog_chrome(ui: CanvasLayer, name: String, untitled := false) -> void:
	if untitled:
		_check(ui._menu_bar.visible and ui._menu_bar.title.is_empty() and ui._overlay_title.is_empty(),
			"%s leaves the guide bar untitled, as in MK8D, not \"%s\"" % [name, ui._menu_bar.title])
	else:
		_check(ui._menu_bar.visible and not ui._menu_bar.title.is_empty() and ui._menu_bar.title == ui._overlay_title,
			"%s titles the guide bar" % name)
	for button: BaseButton in ui._overlay.find_children("*", "BaseButton", true, false):
		var label := str(button.get("text")).strip_edges().to_lower()
		_check(label not in ["back", "ok", "done"], "%s repeats the guide bar's %s in its sheet" % [name, label])


## A dialog letters nothing under 18 px: its labels, address field, tiles, key names and the words
## between keys.
func _check_dialog_text(ui: CanvasLayer, name: String) -> void:
	var small := PackedStringArray()
	for node in ui._overlay.find_children("*", "", true, false):
		var pixels := 18
		if node is Label or node is LineEdit:
			pixels = (node as Control).get_theme_font_size("font_size")
		elif node is MenuKit.Tile:
			pixels = (node as MenuKit.Tile).label_pixels
		elif node is MenuKit.Keys:
			pixels = mini((node as MenuKit.Keys).pixels, (node as MenuKit.Keys)._word_pixels())
		if pixels < 18:
			small.append("%s at %d px" % [node.name, pixels])
	_check(small.is_empty(), "the %s letters nothing under 18 px, not %s" % [name, ", ".join(small)])


## Labels and titles are in Title Case; only full-sentence helpers use sentence case.
func _check_title_case() -> void:
	var labels: Array = Interface.HANDLING_LABELS.duplicate()
	labels.append_array(Interface.GRAPHICS_NAMES)
	for feature: Array in Interface.GRAPHICS_FEATURES:
		labels.append(feature[1])
	for row: Array in Interface.CONTROL_ROWS:
		labels.append_array([row[0], row[3]])
	for label: String in labels:
		var lower := PackedStringArray()
		for word in label.split(" ", false):
			var minor := word == "/" or word in ["a", "an", "and", "of", "or", "the", "to"]
			if not minor and word[0] != word[0].to_upper():
				lower.append(word)
		_check(lower.is_empty(), "\"%s\" is in Title Case, not with %s" % [label, ", ".join(lower)])


## The join sheet is titled like the LAN tile that opens it, and its Join Race row stays white with
## its caption at 45% opacity until there is an address to join.
func _check_join_sheet(ui: CanvasLayer) -> void:
	var address_was: String = ui._address
	ui._address = ""
	ui._join_dialog()
	_check(ui._overlay_title == "Join" and ui._menu_bar.title == "Join",
		"the join sheet is titled Join, like the tile that opens it, not \"%s\"" % ui._menu_bar.title)
	var join := ui._overlay.get_node_or_null("JoinRace") as MenuKit.Tile
	var address := ui._overlay.get_node_or_null("HostAddress") as LineEdit
	_check(join != null and address != null, "the join sheet has its address field and Join Race row")
	if join != null and address != null:
		_check(join.disabled and not join.dimmed() and is_equal_approx(join.ink_alpha(), 0.45),
			"Join Race waits for an address as a white row with its caption at 45% opacity")
		address.text_changed.emit("192.168.1.20")
		_check(not join.disabled and is_equal_approx(join.ink_alpha(), 1.0), "an address brings Join Race to full ink")
	ui.hide_pause()
	ui._address = address_was


## Whichever preset is current, every graphics preset centres its caption on the tile's axis, and the
## current one's check sits inside it, clear of the caption. Retro Arcade is checked in its own skin.
## A changed preset says so once, in the footer, and its tooltip adds the same line.
func _check_graphics_presets(ui: CanvasLayer) -> void:
	var quality_was: int = ui._graphics_quality
	var custom_was: bool = ui._graphics_custom
	for quality in Interface.GRAPHICS_NAMES.size():
		ui._graphics_quality = quality
		ui._show_graphics(false)
		var retro := quality == Presentation.Quality.RETRO
		for index in Interface.GRAPHICS_NAMES.size():
			var preset := ui._overlay.get_node_or_null("Graphics%d" % index) as MenuKit.Tile
			if preset == null:
				_check(false, "Graphics offers the %s preset" % Interface.GRAPHICS_NAMES[index])
				continue
			preset.set_retro(retro)
			var caption := preset.caption_rect()
			var look := "%s%s preset%s" % ["retro " if retro else "", preset.caption,
				" with its check" if preset.marked else ""]
			_check(preset.marked == (index == quality), "only the current preset carries a check, not the " + look)
			_check(absf(caption.get_center().x - preset.size.x * 0.5) <= 0.5 and caption.size.x > 0.0,
				"the %s centres its caption, at %.1f, not %.1f" % [look, preset.size.x * 0.5, caption.get_center().x])
			if preset.marked:
				var check := preset.check_rect()
				_check(Rect2(Vector2.ZERO, preset.size).encloses(check)
					and caption.end.x + MenuKit.Tile.CHECK_CLEARANCE <= check.position.x + 0.01,
					"the %s keeps it inside the tile, %.1f px clear of the caption" % [look,
					check.position.x - caption.end.x])
		ui.hide_pause()
	ui._graphics_quality = Presentation.Quality.HIGH
	ui._graphics_custom = true
	ui._show_graphics(false)
	var notes: Array = ui._overlay.find_children("*", "Label", true, false).filter(func(label: Node) -> bool:
		return (label as Label).text == Interface.GRAPHICS_CUSTOM_NOTE)
	_check(notes.size() == 1, "a changed preset says so once, in the footer")
	var high := ui._overlay.get_node_or_null("Graphics%d" % Presentation.Quality.HIGH) as Control
	_check(high != null and high.tooltip_text == "%s\n%s" % [Interface.GRAPHICS_DESCRIPTIONS[Presentation.Quality.HIGH],
		Interface.GRAPHICS_CUSTOM_NOTE], "the changed preset's tooltip adds the footer's line")
	ui.hide_pause()
	ui._graphics_quality = quality_was
	ui._graphics_custom = custom_was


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


## A pause keeps to the view of the player who paused: its sheet at full size, its guide bar along
## the foot of the view and its scrim over the whole view and nothing more, so a split screen leaves
## the other player's view clear.
func _check_pause_view(ui: CanvasLayer, view: Rect2, name: String) -> void:
	var sheet := ui._overlay.get_node_or_null("Sheet") as Control
	_check(sheet != null and view.grow(0.5).encloses(_bounds(sheet)), "%s lies outside its view %s" % [name, view])
	if (ui.get_viewport() as SubViewport).size == Vector2i(1280, 720):
		_check(is_equal_approx(ui._overlay.scale.x, 1.0), "%s shrinks its sheet to %.3f at 1280x720"
			% [name, ui._overlay.scale.x])
	var bar := _bounds(ui._menu_bar)
	_check(view.grow(0.5).encloses(bar) and absf(bar.end.y - view.end.y) <= 0.5
		and absf(bar.size.x - view.size.x) <= 0.5,
		"%s keeps its guide bar %s along the foot of its view %s" % [name, bar, view])
	var scrim := ui._overlay.get_node_or_null("Scrim") as Control
	_check(scrim != null and _bounds(scrim).grow(0.5).encloses(view) and view.grow(0.5).encloses(_bounds(scrim)),
		"%s dims its view %s and nothing more" % [name, view])


## Offline the pause leaves the guide bar untitled; online, where the race goes on behind the
## sheet, the bar reads "Online Race".
func _check_online_pause(ui: CanvasLayer) -> void:
	ui.set_local_index(0)
	ui.show_pause()
	_check(ui._menu_bar.visible and ui._menu_bar.title == "Online Race",
		"an online pause titles the guide bar \"Online Race\", not \"%s\"" % ui._menu_bar.title)
	ui.hide_pause()
	ui.set_local_index(-1)
	await create_timer(Interface.DIALOG_FADE_OUT + 0.1).timeout


## Player 2's split-screen pause keeps to Player 2's view, back from Graphics too, leaving Player
## 1's race and HUD in sight.
func _check_second_player_pause(viewport: SubViewport, ui: CanvasLayer) -> void:
	var half := Vector2(viewport.size) / Vector2(1, 2)
	var second_view := Rect2(Vector2(0.0, half.y), half)
	var second_only: Array[int] = [1]
	var no_view: Array[int] = []
	ui.show_pause("", 1)
	_check_focus(viewport, ui._overlay, "Player 2's pause")
	_check_overlay_clear_of_bar(ui, "Player 2's pause")
	_check_pause_view(ui, second_view, "Player 2's pause")
	await create_timer(Interface.DIALOG_FADE_IN + 0.1).timeout
	_check_hud_covered(ui, second_only, "Player 2's pause")
	ui._show_graphics(true)
	ui._close_graphics()
	_check(viewport.gui_get_focus_owner().name == "PauseGraphics", "Player 2's pause keeps focus back from Graphics")
	_check_pause_view(ui, second_view, "Player 2's pause back from Graphics")
	await create_timer(Interface.DIALOG_FADE_OUT + 0.1).timeout
	_check_hud_covered(ui, second_only, "Player 2's pause back from Graphics")
	ui.hide_pause()
	await create_timer(Interface.DIALOG_FADE_OUT + 0.1).timeout
	_check_hud_covered(ui, no_view, "Player 2's pause closes")


## While a dialog is open over the race, the HUD of each view under it is hidden, the coins and
## laps and the place under the guide bar among them, and any other view keeps its HUD in sight,
## clear of the bar; once the dialog closes, it all shows again. The cover rides on
## self_modulate, so it never fights the reveal and finish fades on modulate.
func _check_hud_covered(ui: CanvasLayer, covered: Array[int], name: String) -> void:
	var wrong: Array[String] = []
	var bar := _bounds(ui._menu_bar)
	var under_bar := 0
	for view in ui._hud.size():
		var fields: Dictionary = ui._hud[view]
		var hidden: bool = view in covered
		for key: String in ["item", "reserve", "strip", "place", "time", "lane_panel", "shell_alert", "minimap",
				"banner"]:
			var widget: Control = fields[key]
			var alpha := widget.self_modulate.a
			if (alpha > 0.01) if hidden else (alpha < 0.99):
				wrong.append("P%d %s at α %.2f" % [view + 1, key, alpha])
			if covered.is_empty() or not _bounds(widget).grow(-0.5).intersects(bar):
				continue
			if hidden and key in ["strip", "place"]:
				under_bar += 1
			elif not hidden and widget.is_visible_in_tree():
				wrong.append("P%d %s under the guide bar" % [view + 1, key])
	if not covered.is_empty():
		_check(ui._menu_bar.visible and under_bar > 0, "%s shows the guide bar over the HUD it hides" % name)
		_check(wrong.is_empty(), "the race HUD shows wrongly under %s: %s" % [name, ", ".join(wrong)])
	else:
		_check(wrong.is_empty(), "the race HUD stays hidden after %s: %s" % [name, ", ".join(wrong)])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
