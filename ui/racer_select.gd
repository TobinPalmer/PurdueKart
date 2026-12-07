extends Control
## Player loadout chooser with a live preview of the race kart.

const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const Kart := preload("res://racing/kart.gd")
const PREVIEW_ROUTE := [Vector3(0, 0, -12), Vector3(0, 0, 12), Vector3(12, 0, 12)]
const PREVIEW_RECT := Rect2(553, 128, 653, 318)
const TAB_NAMES := ["DRIVER", "KART", "PAINT"]
const STAT_NAMES := ["Top speed", "Acceleration", "Steering", "Drift turning"]
const BAR_WIDTH := 205.0
const STAT_MIN := 0.80
const STAT_MAX := 1.20

enum Category { DRIVER, KART, PAINT }

var _ui: CanvasLayer
var _slot := 0
var _category := Category.DRIVER
var _players: Array[Button] = []
var _tabs: Array[Button] = []
var _list: ScrollContainer
var _choices: GridContainer
var _rows: Array[Dictionary] = []
var _done: Button

var _viewport: SubViewport
var _preview_kart: Kart
var _preview_angle := -0.32
var _preview_key := Vector3i(-1, -2, -1)
var _driver_name: Label
var _chassis_name: Label
var _weight: Label
var _fills: Array[ColorRect] = []
var _stat_values: Array[Label] = []


func populate(interface: CanvasLayer, slot: int) -> void:
	_ui = interface
	_slot = clampi(slot, 0, maxi(0, _ui._players - 1))
	_ui._modal("", _ui.hide_pause, Rect2(40, 40, 1200, 640))
	name = "RacerSelect"
	size = _ui.SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui._overlay.add_child(self)
	_build_navigation()
	_build_preview()
	_build_stats()
	_rebuild_choices()
	_selected_button().grab_focus()


func _build_navigation() -> void:
	_ui._text(self, "RACER SETUP", Rect2(68, 54, 530, 56), 49, _ui.PAPER, _ui._heading_font)
	_ui._rect(self, Rect2(70, 112, 1136, 1), _ui.FRAME)
	if _ui._players > 1:
		var first := 916 if _ui._players == 2 else 620
		for player in _ui._players:
			var button: Button = _ui._button(self, "PLAYER %d" % (player + 1),
				Rect2(first + 148 * player, 63, 142, 37), _choose_player.bind(player))
			button.name = "Player%d" % (player + 1)
			_players.append(button)
	for index in TAB_NAMES.size():
		var button: Button = _ui._button(self, TAB_NAMES[index],
			Rect2(70 + 155 * index, 127, 147, 44), _choose_category.bind(index))
		button.name = TAB_NAMES[index].capitalize() + "Tab"
		_tabs.append(button)

	_list = ScrollContainer.new()
	_list.name = "LoadoutChoices"
	_list.position = Vector2(70, 186)
	_list.size = Vector2(457, 419)
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_list.follow_focus = true
	add_child(_list)
	_ui._rect(self, Rect2(70, 622, 1136, 1), _ui.FRAME)
	_done = _ui._button(self, "DONE", Rect2(1037, 630, 169, 42), _ui.hide_pause, true)
	_done.name = "RacerSetupDone"


func _build_preview() -> void:
	_ui._box(self, PREVIEW_RECT.grow(1), _ui.INK)
	var container := SubViewportContainer.new()
	container.name = "KartPreview"
	container.position = PREVIEW_RECT.position
	container.size = PREVIEW_RECT.size
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	container.gui_input.connect(_rotate_preview)
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.gui_disable_input = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(_viewport)

	var stage := WorldEnvironment.new()
	stage.environment = Environment.new()
	stage.environment.background_mode = Environment.BG_COLOR
	stage.environment.background_color = Color("#3e3d59")
	stage.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.environment.ambient_light_color = Color("#d7ceba")
	stage.environment.ambient_light_energy = 0.58
	_viewport.add_child(stage)
	_add_light(Vector3(-54, -40, 0), Color("#fff0d7"), 1.3, true)
	_add_light(Vector3(-21, 130, 0), Color("#c1dbff"), 0.85, false)
	_add_platform(2.08, -0.15, 0.17, Color("#202037"), 0.1)
	_add_platform(2.03, -0.063, 0.022, Color("#c9a451"), 0.53)
	_add_platform(1.99, -0.032, 0.06, Color("#5c5877"), 0.2)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.10
	camera.position = Vector3(3.1, 2.43, 5.8)
	_viewport.add_child(camera)
	camera.look_at(Vector3(0.0, 0.61, 0))
	camera.make_current()

	_driver_name = _ui._text(self, "", Rect2(575, 139, 430, 42), 34, _ui.PAPER, _ui._heading_font)
	_chassis_name = _ui._text(self, "", Rect2(575, 181, 430, 24), 18, _ui.GOLD, _ui._label_font)
	_ui._box(self, Rect2(1020, 147, 164, 29), _ui.GLASS)
	_weight = _ui._text(self, "", Rect2(1020, 147, 164, 29), 15, _ui.GOLD, _ui._label_font)
	_weight.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rotate_label: Label = _ui._text(self, "DRAG TO ROTATE", Rect2(1008, 413, 176, 22),
		13, _ui.MUTED, _ui._label_font)
	rotate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _add_light(angle: Vector3, tint: Color, energy: float, shadow: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angle
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = shadow
	light.directional_shadow_max_distance = 10.0
	_viewport.add_child(light)


func _add_platform(radius: float, elevation: float, height: float, tint: Color, metallic: float) -> void:
	var stage := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	stage.mesh = mesh
	stage.position.y = elevation
	stage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	surface.roughness = 0.74
	surface.metallic = metallic
	stage.material_override = surface
	_viewport.add_child(stage)


func _build_stats() -> void:
	_ui._box(self, Rect2(553, 459, 653, 146), _ui.GLASS)
	_ui._text(self, "KART STATS", Rect2(574, 465, 245, 26), 15, _ui.GOLD, _ui._label_font)
	var comparison: Label = _ui._text(self, "VS. TEAM KART", Rect2(1000, 465, 173, 26),
		13, _ui.MUTED, _ui._label_font)
	comparison.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for index in STAT_NAMES.size():
		var x := 574 + (index % 2) * 320
		var y := 493 + floori(index / 2.0) * 48
		_ui._text(self, STAT_NAMES[index], Rect2(x, y, 191, 25), 18, _ui.PAPER)
		var value: Label = _ui._text(self, "", Rect2(x + 210, y, 69, 33), 15, _ui.MUTED, _ui._label_font)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stat_values.append(value)
		_ui._rect(self, Rect2(x, y + 30, BAR_WIDTH, 5), Color("#607468"))
		_fills.append(_ui._rect(self, Rect2(x, y + 30, BAR_WIDTH, 5), _ui.GOLD))
		_ui._rect(self, Rect2(x + BAR_WIDTH * inverse_lerp(STAT_MIN, STAT_MAX, 1.0), y + 28, 1, 9), _ui.PAPER)


func _choose_player(player: int) -> void:
	if player != _slot:
		_slot = player
		_rebuild_choices()


func _choose_category(category: Category) -> void:
	if category != _category:
		_category = category
		_rebuild_choices()


func _rebuild_choices() -> void:
	if is_instance_valid(_choices):
		_list.remove_child(_choices)
		_choices.queue_free()
	_rows.clear()
	_list.scroll_vertical = 0
	_choices = GridContainer.new()
	_choices.columns = 3 if _category == Category.DRIVER else 2
	_choices.add_theme_constant_override("h_separation", 6)
	_choices.add_theme_constant_override("v_separation", 6)
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(_choices)
	match _category:
		Category.DRIVER:
			for id in DriverRoster.TOTAL:
				_add_choice(id, DriverRoster.name_for(id), "%s  ·  %s" % [
					DriverRoster.club_for(id), DriverRoster.weight_name_for(id)])
		Category.KART:
			for id in range(-1, KartCatalog.NAMES.size()):
				_add_choice(id, KartCatalog.name_for(id))
		Category.PAINT:
			for id in KartCatalog.PAINT_NAMES.size():
				_add_choice(id, KartCatalog.PAINT_NAMES[id])
	_refresh()
	_scroll_to_equipped()


func _add_choice(id: int, label: String, detail := "") -> void:
	var button: Button = _ui._button(_choices, "", Rect2(), _equip.bind(id))
	button.name = "Choice%d" % (id + 1)
	var width := 147.0 if _category == Category.DRIVER else 221.0
	button.custom_minimum_size = Vector2(width, 52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = label if detail.is_empty() else "%s · %s" % [label, detail]
	var x := 10.0
	if _category == Category.PAINT:
		_ui._box(button, Rect2(11, 13, 25, 25), KartCatalog.paint_for(id, KartCatalog.TEAM_COLORS[_slot]))
		x = 46.0
	var name_label: Label = _ui._text(button, label, Rect2(x, 0, width - x - 26, 51),
		21 if _category != Category.DRIVER else 20, _ui.PAPER, _ui._heading_font)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	var badge: Label = _ui._text(button, "✓", Rect2(width - 28, 0, 22, 51), 19, _ui.GOLD)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rows.append({"id": id, "button": button, "badge": badge})

func _equip(id: int) -> void:
	if id == _selected_id():
		return
	match _category:
		Category.DRIVER: _ui.driver_selection_requested.emit(_slot, id)
		Category.KART: _ui.kart_selection_requested.emit(_slot, id)
		Category.PAINT: _ui.paint_selection_requested.emit(_slot, id)
	_refresh()


func _selected_id() -> int:
	match _category:
		Category.KART: return _ui._selected_karts[_slot]
		Category.PAINT: return _ui._selected_paints[_slot]
	return _ui._selected_drivers[_slot]


func _selected_button() -> Button:
	var id := _selected_id()
	for row in _rows:
		if row.id == id:
			return row.button
	return _rows[0].button


func _scroll_to_equipped() -> void:
	await get_tree().process_frame
	if is_visible_in_tree():
		_list.ensure_control_visible(_selected_button())


func _refresh() -> void:
	for player in _players.size():
		_mark_tab(_players[player], player == _slot)
	for index in _tabs.size():
		_mark_tab(_tabs[index], index == _category)
	var selected := _selected_id()
	for row in _rows:
		var active: bool = row.id == selected
		row.button.accessibility_name = row.button.tooltip_text + (", equipped" if active else "")
		row.badge.visible = active
		var normal: StyleBoxFlat = row.button.get_theme_stylebox("normal")
		normal.bg_color = Color("#444052") if active else _ui.PANEL
		normal.border_color = _ui.GOLD if active else _ui.FRAME
	_update_focus_links()
	_update_preview()


func _mark_tab(button: Button, active: bool) -> void:
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	normal.bg_color = Color("#444052") if active else _ui.PANEL
	normal.border_color = _ui.GOLD if active else _ui.FRAME
	button.add_theme_color_override("font_color", _ui.GOLD if active else _ui.PAPER)


func _update_focus_links() -> void:
	var equipped := _selected_button()
	for index in _tabs.size():
		var tab := _tabs[index]
		tab.focus_neighbor_left = tab.get_path_to(_tabs[posmod(index - 1, _tabs.size())])
		tab.focus_neighbor_right = tab.get_path_to(_tabs[(index + 1) % _tabs.size()])
		tab.focus_neighbor_bottom = tab.get_path_to(equipped)
		tab.focus_neighbor_top = tab.get_path_to(_done if _players.is_empty() else _players[_slot])
	for index in _players.size():
		var player := _players[index]
		player.focus_neighbor_left = player.get_path_to(_players[posmod(index - 1, _players.size())])
		player.focus_neighbor_right = player.get_path_to(_players[(index + 1) % _players.size()])
		player.focus_neighbor_bottom = player.get_path_to(_tabs[_category])
	var columns := _choices.columns
	for index in _rows.size():
		var button: Button = _rows[index].button
		var above: Button = _tabs[_category] if index < columns else _rows[index - columns].button
		var below: Button = _done if index + columns >= _rows.size() else _rows[index + columns].button
		var left: Button = _tabs[_category] if index % columns == 0 else _rows[index - 1].button
		var end_of_row := index % columns == columns - 1 or index == _rows.size() - 1
		var right: Button = _done if end_of_row else _rows[index + 1].button
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)
		button.focus_neighbor_left = button.get_path_to(left)
		button.focus_neighbor_right = button.get_path_to(right)
	_done.focus_neighbor_top = _done.get_path_to(equipped)
	_done.focus_neighbor_left = _done.focus_neighbor_top


func _update_preview() -> void:
	var driver: int = _ui._selected_drivers[_slot]
	var chassis: int = _ui._selected_karts[_slot]
	var paint: int = _ui._selected_paints[_slot]
	_driver_name.text = DriverRoster.name_for(driver)
	_chassis_name.text = KartCatalog.name_for(chassis)
	_weight.text = DriverRoster.weight_name_for(driver).to_upper()
	var stats := KartCatalog.stats_for(chassis, driver)
	for index in _fills.size():
		var delta := roundi((stats[index] - 1.0) * 100.0)
		_fills[index].size.x = BAR_WIDTH * clampf(inverse_lerp(STAT_MIN, STAT_MAX, stats[index]), 0.0, 1.0)
		_stat_values[index].text = "BASE" if delta == 0 else "%+d%%" % delta

	var key := Vector3i(_slot * DriverRoster.TOTAL + driver, chassis, paint)
	if key == _preview_key:
		return
	_preview_key = key
	if is_instance_valid(_preview_kart):
		_viewport.remove_child(_preview_kart)
		_preview_kart.queue_free()
	_preview_kart = Kart.new()
	_viewport.add_child(_preview_kart)
	var color := KartCatalog.paint_for(paint, KartCatalog.TEAM_COLORS[_slot])
	_preview_kart.setup(PackedVector3Array(PREVIEW_ROUTE), _slot, color, false, 0, 0, driver, chassis)
	_preview_kart.position = Vector3.ZERO
	_preview_kart.rotation.y = _preview_angle
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _rotate_preview(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_preview_angle = wrapf(_preview_angle + event.relative.x * 0.012, -PI, PI)
		_preview_kart.rotation.y = _preview_angle
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
