extends Control
## Racer setup in the garage style: columns of drivers, karts and paints that equip as focus moves
## onto them, a turntable preview of the race kart and the stat bars for the equipped loadout.
## OK confirms; in split screen each OK passes setup on to the next player. As in MK8D the picks
## carry no names: the guide bar names the focused pick, or the equipped driver while a player tab
## has focus.

const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const Kart := preload("res://racing/kart.gd")
const Garage := preload("res://ui/menu_garage.gd")
const GraphicsQuality := preload("res://presentation.gd").Quality
const PREVIEW_ROUTE := [Vector3(0, 0, -12), Vector3(0, 0, 12), Vector3(12, 0, 12)]
## Layout in the 1280 x 720 design frame. Everything ends above the guide bar at y = 668.
const FRAME_RECT := Rect2(24, 52, 644, 572)
const COLUMN_X := [36.0, 246.0, 456.0]
const COLUMN_TOP := 64.0
const COLUMN_SIZE := Vector2(200, 548)
const COLUMN_NAMES := ["Driver", "Kart", "Paint"]
const PREVIEW_RECT := Rect2(676, 24, 580, 330)
const STATS_RECT := Rect2(688, 372, 556, 252)
const TAB_STEP := 136.0
const TAB_Y := 10.0
const TAB_SIZE := Vector2(120, 36)
## Weight bar segments for light, middle and heavy drivers.
const WEIGHT_SEGMENTS := [2.0, 3.5, 5.0]
## The turntable rocks gently around the angle the player last dragged it to.
const SWAY := 0.24
const SWAY_TIME := 9.0

var _ui: CanvasLayer
var _slot := 0
var _frame: Garage.Frame
var _columns: Array[Garage.Column] = []
var _highlight: Garage.Highlight
var _stats: Garage.Stats
var _tabs: Array[Garage.PlayerTab] = []
## How many players have confirmed in split screen, so Back returns to the last of them instead of closing.
var _confirmed := 0
## The pick that a mouse press has just focused. Its release only equips it; a second click confirms.
var _mouse_pick: Garage.Pick

var _viewport: SubViewport
var _turntable: Node3D
var _kart: Kart
var _angle := -0.32
var _clock := 0.0
var _key := Vector3i(-1, -2, -1)
## Kyle's Computer Mode draws the preview only when it changes.
var _still := false


func populate(interface: CanvasLayer, slot: int) -> void:
	_ui = interface
	_slot = clampi(slot, 0, maxi(0, _ui._players - 1))
	_ui._modal("", _back, Rect2(Vector2.ZERO, _ui.SIZE), false)
	name = "RacerSelect"
	size = _ui.SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui._overlay.add_child(self)
	var retro: bool = _ui._retro
	_still = _ui._graphics_quality == GraphicsQuality.KYLE
	_build_columns(retro)
	_build_preview(retro)
	_stats = Garage.Stats.new()
	_stats.name = "KartStats"
	_stats.position = STATS_RECT.position
	_stats.size = STATS_RECT.size
	_stats.retro = retro
	add_child(_stats)
	if _ui._players > 1:
		var first: float = FRAME_RECT.get_center().x - (TAB_STEP * (_ui._players - 1) + TAB_SIZE.x) * 0.5
		for player: int in _ui._players:
			var tab := Garage.PlayerTab.new()
			tab.setup("P%d" % (player + 1))
			tab.name = "Player%d" % (player + 1)
			tab.position = Vector2(first + TAB_STEP * player, TAB_Y)
			tab.size = TAB_SIZE
			tab.team = KartCatalog.TEAM_COLORS[player]
			tab.set_retro(retro)
			tab.pressed.connect(_choose_player.bind(player))
			tab.focus_entered.connect(_update_title)
			add_child(tab)
			_tabs.append(tab)
	_centre_columns()
	_refresh(false)
	_equipped(Garage.DRIVER).grab_focus()
	_mouse_pick = null


func _build_columns(retro: bool) -> void:
	_frame = Garage.Frame.new()
	_frame.name = "GarageFrame"
	_frame.size = size
	_frame.body = FRAME_RECT
	_frame.tall_tab = _ui._players > 1
	if _ui._players > 2:
		_frame.tab_width = 610.0
	_frame.retro = retro
	add_child(_frame)
	for category in COLUMN_NAMES.size():
		var column := Garage.Column.new()
		column.name = "%sColumn" % COLUMN_NAMES[category]
		column.position = Vector2(COLUMN_X[category], COLUMN_TOP)
		column.size = COLUMN_SIZE
		# The garage highlight marks the focused pick, so the menu's corner cursor stays off it.
		column.set_meta("kit_cursor", false)
		_frame.wells.append(Rect2(column.position, column.size).grow(5.0))
		add_child(column)
		for id: int in _ids(category):
			var pick := Garage.Pick.new()
			pick.setup(_caption(category, id))
			pick.name = "%s%d" % [COLUMN_NAMES[category], id + 1]
			pick.kind = category
			pick.id = id
			column.add_pick(pick)
			pick.focus_entered.connect(_on_pick_focus.bind(pick))
			pick.pressed.connect(_on_pick_pressed.bind(pick))
			pick.button_up.connect(_release_pick)
		column.step_requested.connect(_step.bind(category))
		column.set_retro(retro)
		_columns.append(column)
	_highlight = Garage.Highlight.new()
	_highlight.name = "GarageHighlight"
	_highlight.size = size
	_highlight.columns = _columns
	_highlight.retro = retro
	add_child(_highlight)


static func _ids(category: int) -> Array:
	match category:
		Garage.KART:
			return range(KartCatalog.TEAM_KART, KartCatalog.NAMES.size())
		Garage.PAINT:
			return range(KartCatalog.PAINT_NAMES.size())
	return range(DriverRoster.TOTAL)


static func _caption(category: int, id: int) -> String:
	match category:
		Garage.KART:
			return KartCatalog.name_for(id)
		Garage.PAINT:
			return KartCatalog.PAINT_NAMES[id]
	return DriverRoster.name_for(id)


func _build_preview(retro: bool) -> void:
	var container := SubViewportContainer.new()
	container.name = "KartPreview"
	container.position = PREVIEW_RECT.position
	container.size = PREVIEW_RECT.size
	container.stretch = true
	if retro or _still:
		container.stretch_shrink = 2
		container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	container.gui_input.connect(_rotate_preview)
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.gui_disable_input = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if retro or _still else Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if _still else SubViewport.UPDATE_WHEN_VISIBLE
	container.add_child(_viewport)

	var stage := WorldEnvironment.new()
	stage.environment = Environment.new()
	stage.environment.background_mode = Environment.BG_CLEAR_COLOR
	stage.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.environment.ambient_light_color = Color("#d7ceba")
	stage.environment.ambient_light_energy = 0.58
	_viewport.add_child(stage)
	_add_light(Vector3(-54, -40, 0), Color("#fff0d7"), 1.3, not (retro or _still))
	_add_light(Vector3(-21, 130, 0), Color("#c1dbff"), 0.85, false)
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_turntable.rotation.y = _angle
	_viewport.add_child(_turntable)
	_add_platform(2.08, -0.15, 0.17, Color("#12233b") if retro else Color("#26282f"), 0.35)
	_add_platform(2.03, -0.063, 0.022, Color("#c9a451"), 0.53)
	_add_platform(1.99, -0.032, 0.06, Color("#416587") if retro else Color("#3b3e47"), 0.3)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.1
	camera.position = Vector3(3.1, 2.43, 5.8)
	_viewport.add_child(camera)
	camera.look_at(Vector3(0.0, 0.61, 0.0))
	camera.make_current()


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
	mesh.radial_segments = 96
	stage.mesh = mesh
	stage.position.y = elevation
	stage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	surface.roughness = 0.62
	surface.metallic = metallic
	stage.material_override = surface
	_turntable.add_child(stage)


func _process(delta: float) -> void:
	if _still or not is_instance_valid(_turntable):
		return
	_clock += delta
	_turntable.rotation.y = _angle + sin(_clock * TAU / SWAY_TIME) * SWAY


func _rotate_preview(event: InputEvent) -> void:
	var drag := event as InputEventMouseMotion
	if drag == null or not (drag.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	_angle = wrapf(_angle + drag.relative.x * 0.012, -PI, PI)
	if _still:
		_turntable.rotation.y = _angle
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _selected(category: int) -> int:
	match category:
		Garage.KART:
			return _ui._selected_karts[_slot]
		Garage.PAINT:
			return _ui._selected_paints[_slot]
	return _ui._selected_drivers[_slot]


func _equipped(category: int) -> Garage.Pick:
	var column := _columns[category]
	var id := _selected(category)
	for pick in column.picks:
		if pick.id == id:
			return pick
	return column.picks[0]


func _centre_columns() -> void:
	for category in _columns.size():
		_columns[category].centre_on(_equipped(category).row, false)


## Moving onto a pick equips it, as in the garage: the game saves the choice and syncs it back.
func _on_pick_focus(pick: Garage.Pick) -> void:
	_mouse_pick = pick if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else null
	_columns[pick.kind].centre_on(pick.row, true)
	if pick.id != _selected(pick.kind):
		_equip(pick.kind, pick.id)
	_refresh(true)


func _equip(category: int, id: int) -> void:
	var request: Signal = _ui.driver_selection_requested
	var property := "_selected_drivers"
	match category:
		Garage.KART:
			request = _ui.kart_selection_requested
			property = "_selected_karts"
		Garage.PAINT:
			request = _ui.paint_selection_requested
			property = "_selected_paints"
	request.emit(_slot, id)
	# Without a game listening, as in the layout tests, the page keeps the choice itself.
	if request.get_connections().is_empty():
		var chosen: PackedInt32Array = _ui.get(property)
		chosen[_slot] = id
		_ui.set(property, chosen)


func _on_pick_pressed(pick: Garage.Pick) -> void:
	if _mouse_pick == pick:
		_mouse_pick = null
		return
	_confirm()


func _release_pick() -> void:
	_mouse_pick = null


func _step(direction: int, category: int) -> void:
	var picks := _columns[category].picks
	var focused := get_viewport().gui_get_focus_owner() as Garage.Pick
	var row := focused.row if focused != null and focused.kind == category else _equipped(category).row
	picks[clampi(row + direction, 0, picks.size() - 1)].grab_focus()


func _confirm() -> void:
	if _slot < _tabs.size() - 1:
		_confirmed = _slot + 1
		_choose_player(_confirmed)
	else:
		_ui._racer_done()


func _back() -> void:
	if _confirmed > 0 and _slot == _confirmed:
		_confirmed -= 1
		_choose_player(_confirmed)
	else:
		_ui._close_racer_select()


func _choose_player(player: int) -> void:
	_slot = player
	_centre_columns()
	_refresh(false)
	_equipped(Garage.DRIVER).grab_focus()


func _refresh(animate: bool) -> void:
	var driver: int = _ui._selected_drivers[_slot]
	var chassis: int = _ui._selected_karts[_slot]
	var paint: int = _ui._selected_paints[_slot]
	var team: Color = KartCatalog.TEAM_COLORS[_slot]
	for column in _columns:
		for pick in column.picks:
			var equipped := pick.id == _selected(pick.kind)
			if pick.kind == Garage.KART:
				pick.tint = KartCatalog.paint_for(paint, team)
			elif pick.kind == Garage.PAINT:
				pick.tint = KartCatalog.paint_for(pick.id, team)
			pick.accessibility_name = pick.caption + (", equipped" if equipped else "")
			pick.queue_redraw()
	for index in _tabs.size():
		var tab := _tabs[index]
		tab.active = index == _slot
		# A player's tab checks off once they confirm and hand setup on to the next.
		tab.done = index < _confirmed and _slot == _confirmed
		tab.accessibility_name = "Player %d%s" % [index + 1, ", ready" if tab.done else ""]
		tab.queue_redraw()
	var stats := KartCatalog.stats_for(chassis, driver)
	_stats.show_values(PackedFloat32Array([_segments(stats.x), _segments(stats.y),
		WEIGHT_SEGMENTS[DriverRoster.WEIGHTS[driver]], _segments(stats.z), _segments(stats.w)]), animate)
	_update_preview(driver, chassis, paint)
	_link()
	_update_title()


## Maps a stat multiplier to bar segments: the stock 1.0 fills three of six.
static func _segments(value: float) -> float:
	return snappedf(clampf(3.0 + (value - 1.0) / 0.04, 0.5, 6.0), 0.5)


func _update_preview(driver: int, chassis: int, paint: int) -> void:
	var key := Vector3i(_slot * DriverRoster.TOTAL + driver, chassis, paint)
	if key == _key:
		return
	_key = key
	if is_instance_valid(_kart):
		_turntable.remove_child(_kart)
		_kart.queue_free()
	_kart = Kart.new()
	_turntable.add_child(_kart)
	var color := KartCatalog.paint_for(paint, KartCatalog.TEAM_COLORS[_slot])
	_kart.setup(PackedVector3Array(PREVIEW_ROUTE), _slot, color, false, 0, KartCatalog.SIGNATURE_WHEEL, driver, chassis)
	_kart.position = Vector3.ZERO
	_kart.rotation = Vector3.ZERO
	if _still:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Up and down move within a column, left and right move to the equipped pick of the next column,
## and in split screen up from the top row reaches the player tabs.
func _link() -> void:
	var count := _columns.size()
	var tab: Control = _tabs[_slot] if _slot < _tabs.size() else null
	for category in count:
		var picks := _columns[category].picks
		var west: Control = _equipped(category - 1) if category > 0 else null
		var east: Control = _equipped(category + 1) if category < count - 1 else null
		var previous := _equipped(posmod(category - 1, count))
		var next := _equipped((category + 1) % count)
		for row in picks.size():
			var pick := picks[row]
			var above: Control = picks[row - 1] if row > 0 else (tab if tab != null else pick)
			var below: Control = picks[row + 1] if row < picks.size() - 1 else pick
			pick.focus_neighbor_top = pick.get_path_to(above)
			pick.focus_neighbor_bottom = pick.get_path_to(below)
			pick.focus_neighbor_left = pick.get_path_to(west if west != null else pick)
			pick.focus_neighbor_right = pick.get_path_to(east if east != null else pick)
			pick.focus_previous = pick.get_path_to(previous)
			pick.focus_next = pick.get_path_to(next)
	for index in _tabs.size():
		var own := _tabs[index]
		var after := _tabs[(index + 1) % _tabs.size()]
		var before := _tabs[posmod(index - 1, _tabs.size())]
		own.focus_neighbor_right = own.get_path_to(after)
		own.focus_next = own.get_path_to(after)
		own.focus_neighbor_left = own.get_path_to(before)
		own.focus_previous = own.get_path_to(before)
		own.focus_neighbor_top = own.get_path_to(own)
		own.focus_neighbor_bottom = own.get_path_to(_equipped(Garage.DRIVER))


## The guide bar names the focused pick, or the equipped driver while a player tab has focus.
func _update_title() -> void:
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var pick := focused as Garage.Pick
	if pick != null and is_ancestor_of(pick):
		_ui._overlay_title = pick.caption
	else:
		_ui._overlay_title = DriverRoster.name_for(_ui._selected_drivers[_slot])
	_ui._sync_menu_bar()
