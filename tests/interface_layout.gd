extends SceneTree
## Verifies menu focus and split HUD placement through a live viewport aspect change.

const Campus := preload("res://map/campus.gd")
const Interface := preload("res://ui/interface.gd")
const Presentation := preload("res://presentation.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(1080, 2340)]
## Long enough for the results guide bar to fade in and start taking presses.
const RESULTS_BAR_WAIT := 1.1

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
	var course := ui._content.find_child("Course0", true, false) as Button
	_check(course != null and course.get_theme_font("font").has_char("✓".unicode_at(0)),
		"course selection font includes the checkmark")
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

	var launch := viewport.gui_get_focus_owner()
	_joypad_press(viewport, JOY_BUTTON_DPAD_UP)
	_check(viewport.gui_get_focus_owner() != launch, "Controller D-pad moves between menu controls")

	var handling := ui._content.find_child("MenuHandling", true, false) as Button
	handling.grab_focus()
	handling.pressed.emit()
	_check_focus(viewport, ui._overlay, "handling")
	_check_controls_fit(viewport, ui._overlay, "handling")
	_check(ui._content.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED,
		"modal disables focus below it")
	_check(ui._content.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED,
		"modal disables pointer input below it")
	_joypad_press(viewport, JOY_BUTTON_B)
	_check(viewport.gui_get_focus_owner() == handling, "Controller Back restores the original menu control")

	for dialog: Callable in [ui._show_graphics.bind(false), ui._show_engine_classes, ui._grand_prix_menu,
			ui._battle_menu, ui._join_dialog, ui.show_network_status.bind("Waiting for a driver")]:
		dialog.call()
		_check_focus(viewport, ui._overlay, "secondary menu")
		ui.hide_pause()

	ui._choose_players(2)
	ui._show_drivers(0)
	await process_frame
	var setup := ui._overlay.get_node("RacerSelect")
	var first := setup.get_node("Player1") as Button
	var second := setup.get_node("Player2") as Button
	_check(first.get_node(first.focus_neighbor_left) == second
		and second.get_node(second.focus_neighbor_right) == first, "racer tabs wrap in player order")
	_check_focus(viewport, ui._overlay, "racer setup")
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
		ui._show_handling(true)
		ui._close_handling()
		_check(viewport.gui_get_focus_owner().name == "PauseHandling", "pause keeps focus when returning from handling")
		ui.hide_pause()

	await _check_results_bar(viewport, ui)
	await _check_retro_skin(viewport, ui)
	viewport.queue_free()
	await process_frame
	if _failures == 0:
		print("Interface focus and viewport layout passed at desktop, ultrawide, and portrait sizes")
	quit(int(_failures > 0))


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
	ui._choose_players(2)
	ui._show_drivers(0)
	await process_frame
	_check_focus(viewport, ui._overlay, "retro racer setup")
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


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
