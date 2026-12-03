extends Control
## Garage page hosted by the race interface. The preview renders the equipped race kart.

const Kart := preload("res://racing/kart.gd")
const DriverProfile := preload("res://racing/driver_profile.gd")
const CATEGORIES := [&"body", &"wheels", &"paint"]
const CATEGORY_NAMES := ["BODY", "WHEELS", "PAINT"]
const PREVIEW_RECT := Rect2(672, 190, 554, 310)
const PREVIEW_ROUTE := [Vector3(0, 0, -10), Vector3(0, 0, 10), Vector3(10, 0, 0)]
const READY_COLOR := Color("#9bd5ab")

var _ui: CanvasLayer
var _profile: DriverProfile
var _on_back: Callable
var _team_color: Color
var _category := 0
var _tabs: Array[Button] = []
var _list: ScrollContainer
var _rows: Array[Dictionary] = []
var _options: Array[Dictionary] = []
var _back_button: Button
var _level: Label
var _credits: Label
var _xp: Label
var _xp_fill: ColorRect
var _message: Label
var _equipped: Array[Label] = []
var _equipped_swatch: ColorRect
var _viewport: SubViewport
var _kart: Kart
var _preview_key: Array = []


func populate(interface: CanvasLayer, profile: DriverProfile, on_back: Callable,
		team_color := Color("#ffbd32")) -> void:
	_ui = interface
	_profile = profile
	_on_back = on_back
	_team_color = team_color
	_ui._clear("garage")
	_ui._cancel_dialog = _back
	size = _ui.SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui._content.add_child(self)
	_build_header()
	_build_catalog()
	_build_preview()
	_ui._rect(self, Rect2(52, 636, 1176, 1), _ui.FRAME)
	_back_button = _ui._button(self, "‹  BACK TO MENU", Rect2(54, 653, 220, 45), _back)
	_back_button.name = "GarageBack"
	_message = _ui._text(self, "", Rect2(298, 653, 922, 45), 17, _ui.MUTED, _ui._label_font)
	_refresh()
	_tabs[0].grab_focus()


func _build_header() -> void:
	_ui._logo(self, 53, 37)
	_ui._text(self, "PURDUE  /  WEST LAFAYETTE", Rect2(92, 29, 420, 32), 17, _ui.GOLD, _ui._label_font)
	_ui._rect(self, Rect2(52, 76, 1176, 1), _ui.FRAME)
	_ui._text(self, "GARAGE", Rect2(47, 91, 536, 86), 76, _ui.PAPER, _ui._heading_font)

	_ui._box(self, Rect2(672, 104, 554, 63), _ui.PANEL)
	_level = _ui._text(self, "", Rect2(691, 111, 114, 48), 19, _ui.PAPER, _ui._label_font)
	_ui._rect(self, Rect2(811, 117, 1, 37), _ui.FRAME)
	_xp = _ui._text(self, "", Rect2(832, 107, 230, 30), 16, _ui.MUTED, _ui._label_font)
	_ui._rect(self, Rect2(832, 143, 230, 5), _ui.FRAME)
	_xp_fill = _ui._rect(self, Rect2(832, 143, 0, 5), _ui.GOLD)
	_ui._rect(self, Rect2(1082, 117, 1, 37), _ui.FRAME)
	var currency: Label = _ui._text(self, "CREDITS", Rect2(1092, 110, 119, 22), 14, _ui.MUTED, _ui._label_font)
	currency.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits = _ui._text(self, "", Rect2(1092, 131, 119, 27), 20, _ui.GOLD, _ui._label_font)
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_catalog() -> void:
	for category in CATEGORIES.size():
		var tab: Button = _ui._button(self, CATEGORY_NAMES[category],
			Rect2(54 + category * 199, 190, 190, 46), _choose_category.bind(category))
		tab.name = "GarageTab%d" % category
		_tabs.append(tab)

	_list = ScrollContainer.new()
	_list.position = Vector2(54, 253)
	_list.size = Vector2(588, 322)
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_list.follow_focus = true
	add_child(_list)
	var list_rows := VBoxContainer.new()
	list_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_rows.add_theme_constant_override("separation", 9)
	_list.add_child(list_rows)
	var row_count := 0
	for category in CATEGORIES:
		row_count = maxi(row_count, _profile.get_catalog(category).size())
	for index in row_count:
		var button: Button = _ui._button(list_rows, "", Rect2(), _activate.bind(index))
		button.custom_minimum_size.y = 56
		button.name = "GaragePart%d" % index
		var accent: ColorRect = _ui._rect(button, Rect2(1, 9, 3, 38), _ui.GOLD)
		var swatch: ColorRect = _ui._rect(button, Rect2(18, 17, 24, 22), _team_color)
		var title: Label = _ui._text(button, "", Rect2(58, 0, 299, 56), 21, _ui.PAPER)
		var status: Label = _ui._text(button, "", Rect2(357, 0, 212, 56), 16, _ui.MUTED, _ui._label_font)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append({"button": button, "title": title, "status": status, "accent": accent, "swatch": swatch})


func _build_preview() -> void:
	_ui._box(self, Rect2(671, 189, 556, 427), _ui.PANEL)
	var container := SubViewportContainer.new()
	container.position = PREVIEW_RECT.position
	container.size = PREVIEW_RECT.size
	if _ui._retro:
		container.stretch = true
		container.stretch_shrink = 2
		container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(PREVIEW_RECT.size)
	_viewport.own_world_3d = true
	_viewport.gui_disable_input = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(_viewport)

	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#1c3253") if _ui._retro else Color("#242b27")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#cecfdf")
	environment.ambient_light_energy = 0.58
	world.environment = environment
	_viewport.add_child(world)
	_add_light(Vector3(-52, -34, 0), Color("#fff3dd"), 1.35, true)
	_add_light(Vector3(-26, 144, 0), Color("#b7d8ff"), 0.8, false)

	var platform := MeshInstance3D.new()
	var platform_mesh := CylinderMesh.new()
	platform_mesh.top_radius = 1.93
	platform_mesh.bottom_radius = 2.14
	platform_mesh.height = 0.18
	platform.mesh = platform_mesh
	platform.position.y = -0.09
	platform.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color("#416587") if _ui._retro else Color("#454d45")
	concrete.roughness = 0.86
	platform.material_override = concrete
	_viewport.add_child(platform)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.32
	camera.position = Vector3(4.8, 2.9, 5.6)
	_viewport.add_child(camera)
	camera.look_at(Vector3(0, 0.29, 0))
	camera.current = true

	_ui._rect(self, Rect2(690, 204, 82, 2), _ui.GOLD)
	_ui._text(self, "EQUIPPED", Rect2(690, 211, 108, 28), 15, _ui.PAPER, _ui._label_font)
	for category in CATEGORIES.size():
		var x := 691 + category * 177
		_ui._text(self, CATEGORY_NAMES[category], Rect2(x, 512, 158, 21), 14, _ui.MUTED, _ui._label_font)
		var label: Label = _ui._text(self, "", Rect2(x, 540, 166, 47), 17, _ui.PAPER)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_equipped.append(label)
		if category > 0:
			_ui._rect(self, Rect2(x - 10, 518, 1, 71), _ui.FRAME)
	_equipped_swatch = _ui._rect(self, Rect2(1200, 518, 14, 14), _team_color)


func _add_light(angle: Vector3, color: Color, energy: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angle
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 14.0
	_viewport.add_child(light)


func _choose_category(category: int) -> void:
	_category = category
	_list.scroll_vertical = 0
	_message.text = ""
	_refresh()
	_tabs[category].grab_focus()


func _refresh() -> void:
	var progress := _profile.get_progress()
	var level: int = progress.level
	var xp: int = int(progress.xp) % DriverProfile.XP_PER_LEVEL
	_level.text = "LEVEL %02d" % level
	_credits.text = str(progress.credits)
	_xp.text = "%d / %d XP" % [xp, DriverProfile.XP_PER_LEVEL] if level < DriverProfile.MAX_LEVEL else "MAX LEVEL"
	_xp_fill.size.x = 230.0 * xp / DriverProfile.XP_PER_LEVEL if level < DriverProfile.MAX_LEVEL else 230.0
	_options = _profile.get_catalog(CATEGORIES[_category])
	for category in _tabs.size():
		var color: Color = _ui.GOLD if category == _category else _ui.FRAME
		_ui._flat_style(_tabs[category], "normal").border_color = color
		_tabs[category].add_theme_color_override("font_color", _ui.GOLD if category == _category else _ui.PAPER)
	for index in _rows.size():
		var row := _rows[index]
		row.button.visible = index < _options.size()
		if index >= _options.size():
			continue
		var option := _options[index]
		row.title.text = option.name
		row.status.text = _option_status(option, level)
		row.status.add_theme_color_override("font_color", _ui.GOLD if option.selected else (
			READY_COLOR if option.owned or option.can_purchase else _ui.MUTED))
		row.accent.visible = option.selected
		row.swatch.visible = _category == 2
		row.swatch.color = option.get("color", _team_color)
		row.title.position.x = 58 if _category == 2 else 18
		row.button.accessibility_name = "%s. %s" % [option.name, row.status.text]
	_update_focus()
	_update_preview()


func _option_status(option: Dictionary, level: int) -> String:
	if option.selected:
		return "EQUIPPED"
	if option.owned:
		return "EQUIP"
	if level < option.level:
		return "LV %d  ·  %d CREDITS" % [option.level, option.cost]
	if option.can_purchase:
		return "BUY  ·  %d CREDITS" % option.cost
	return "%d CREDITS NEEDED" % option.cost


func _update_focus() -> void:
	for index in _tabs.size():
		var tab := _tabs[index]
		tab.focus_neighbor_left = tab.get_path_to(_tabs[posmod(index - 1, _tabs.size())])
		tab.focus_neighbor_right = tab.get_path_to(_tabs[(index + 1) % _tabs.size()])
		tab.focus_neighbor_top = tab.get_path_to(_back_button)
		tab.focus_neighbor_bottom = tab.get_path_to(_rows[0].button)
	for index in _options.size():
		var button: Button = _rows[index].button
		var previous: Button = _rows[index - 1].button if index > 0 else _tabs[_category]
		var next: Button = _rows[index + 1].button if index < _options.size() - 1 else _back_button
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
	_back_button.focus_neighbor_top = _back_button.get_path_to(_rows[_options.size() - 1].button)
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(_tabs[_category])


func _update_preview() -> void:
	var loadout := _profile.get_loadout()
	for index in CATEGORIES.size():
		_equipped[index].text = loadout[CATEGORIES[index]].name
	var color: Color = loadout.paint.get("color", _team_color)
	_equipped_swatch.color = color
	var key := [loadout.body.model, loadout.wheels.model, color]
	if key == _preview_key:
		return
	_preview_key = key
	if is_instance_valid(_kart):
		_viewport.remove_child(_kart)
		_kart.queue_free()
	_kart = Kart.new()
	_viewport.add_child(_kart)
	_kart.call("setup", PackedVector3Array(PREVIEW_ROUTE), 0, color, false, loadout.body.model, loadout.wheels.model)
	_kart.position = Vector3.ZERO
	_kart.rotation.y = 0.0
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _activate(index: int) -> void:
	var category: StringName = CATEGORIES[_category]
	var option := _options[index]
	var progress := _profile.get_progress()
	if option.selected:
		_message.text = "%s is equipped." % option.name
	elif not option.owned and progress.level < option.level:
		_message.text = "Reach level %d to buy %s." % [option.level, option.name]
	elif not option.owned and not option.can_purchase:
		_message.text = "Earn %d more credits to buy %s." % [option.cost - progress.credits, option.name]
	else:
		if option.owned:
			var equipped := _profile.select_option(category, option.id)
			_message.text = "Equipped %s." % option.name if equipped else "Could not save your selection. Try again."
		else:
			var purchased := _profile.purchase(category, option.id)
			_message.text = "Purchased %s. Press again to equip." % option.name if purchased else "Could not save your purchase. Try again."
		_refresh()


func _back() -> void:
	if _on_back.is_valid():
		_on_back.call()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventJoypadButton or not event.pressed:
		return
	if event.button_index == JOY_BUTTON_B:
		get_viewport().set_input_as_handled()
		_back()
	elif event.button_index == JOY_BUTTON_A:
		var button := get_viewport().gui_get_focus_owner() as Button
		if button and is_ancestor_of(button):
			get_viewport().set_input_as_handled()
			button.pressed.emit()
