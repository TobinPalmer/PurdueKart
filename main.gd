extends Node

const Presentation = preload("res://presentation.gd")
var presentation := Presentation.new()
const Spectators = preload("res://race_day/spectators.gd")
const Campus = preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const Kart = preload("res://racing/kart.gd")
const EngineClass := preload("res://racing/engine_class.gd")
const TrialGhost := preload("res://racing/trial_ghost.gd")
const TRIAL_GHOST_MATERIAL := preload("res://racing/trial_ghost_material.tres")
const Pickups = preload("res://racing/pickups.gd")
const Interface = preload("res://ui/interface.gd")
const TouchControls := preload("res://ui/touch_controls.gd")
const Soundtrack = preload("res://audio.gd")
const Championship := preload("res://racing/championship.gd")
const ItemField := preload("res://racing/item_field.gd")
const CoinField := preload("res://racing/coin_field.gd")
const CourseObstacles := preload("res://map/course_obstacles.gd")
const ItemRules := preload("res://racing/item_rules.gd")
const RaceSparks := preload("res://racing/race_sparks.gd")
const BattleRound := preload("res://racing/battle_round.gd")
const BATTLE_GRID_SIZE := 6
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const PAINT := KartCatalog.TEAM_COLORS
const DRIVER_KEYS = [
	[KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE, KEY_U],
	[KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SHIFT, KEY_ENTER],
]
const ARROW_KEYS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
const ITEM_BUTTON := JOY_BUTTON_X
const TRICK_KEYS := [KEY_Q, KEY_CTRL]
const REAR_VIEW_KEYS := [KEY_C, KEY_SLASH]
enum Press { ITEM = 1, TRICK = 2, REARWARD = 4 }
const STEER_DEAD_ZONE := 0.12
const SPLIT_SCREEN_FPS := 60
const MAX_LOCAL_PLAYERS := 4
const LAUNCH_BOOST_SPEED := 7.5
const LAUNCH_BOOST_TIME := 0.48
const LAUNCH_IDEAL_PRESS := 1.76
const LAUNCH_BOG_TIME := 0.42
const LAUNCH_THROTTLE := 0.5
const PRIX_RACE_LIMIT := 240.0
const PRIX_FIRST_FINISH_WINDOW := 45.0
## A LAN Grand Prix round shows its clock, in warning red, for its last PRIX_CLOCK_TIME seconds.
const PRIX_CLOCK_TIME := 10
## Seconds a local driver's finish plays out on track (FINISH!, the place
## numeral and the victory lap) before results or the spectator camera take over.
const FINISH_HOLD := 3.2
## Real seconds the live view holds on a battle won by a knockout, so the last kart's knockout beat plays out before
## results. The clock stays stopped and nothing more scores: the winner coasts on undriven, with no items or
## pickups, and a shell still out pops harmlessly. A battle that runs out of time opens its results at once.
const BATTLE_RESULTS_HOLD := Kart.KNOCKOUT_COAST + Kart.KNOCKOUT_POOF
const START_LIGHTS_GREEN_HOLD := 2.5
const START_BANNER_RELEASE := 0.9

const Session = preload("res://net/session.gd")
var lan = Session.new()
var networked := false
var local_index := 0
var client_overlay := false
var rows: Array = []
## The guest drives its own kart ahead of the host's snapshots, then eases out the difference
## the host reports. Each history entry is [msec, position, heading, speed].
const PREDICTION_EASE := 8.0
const PREDICTION_SNAP_DISTANCE := 8.0
const PREDICTION_HOST_FRAME_MS := 16
var _prediction_history: Array = []
var _prediction_offset := Vector3.ZERO
var _prediction_turn := 0.0
var coin_field := CoinField.new()
var course_obstacles := CourseObstacles.new()
var item_field := ItemField.new()
var guest_item_field := ItemField.new(true)
var _race_sparks := RaceSparks.new()
var battle := BattleRound.new()
var world := Node3D.new()
var campus = Campus.new()
var spectators = Spectators.new()
var ui = Interface.new()
var touch = TouchControls.new()
var audio = Soundtrack.new()
var screens := VBoxContainer.new()
var cameras: Array[Camera3D] = []
## The menu covers the course behind it. The course still draws for this many seconds, so its
## shaders are ready for the race, and then stops until one starts.
const MENU_WARM_UP := 1.0
var _menu_time := 0.0
var _rear_views: Array[bool] = []
var karts: Array = []
var _grid_paint: MeshInstance3D
var last_buttons: Array = []
var _pending_presses: Array[int] = [0, 0, 0, 0]
var driver_pads: Array[int] = [-1, -1, -1, -1]
var _using_pad: Array[bool] = [false, false, false, false]
var finish_times := {}
var race_world: World3D
var state := "menu"
var previous_state := ""
var _resume_grid_on_focus := false
## When the race last paused, in Time.get_ticks_msec(). The HUD item reels keep rolling through a pause.
var _paused_at_msec := 0
var course := 0
var selected_cc := EngineClass.DEFAULT_CC
var race_cc := EngineClass.DEFAULT_CC
var race_pace := 1.0
var players := 1
var elapsed := 0.0
var countdown := 0.0
var _launch_press: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var go_timer := 0.0
var menu_angle := 0.0
var records := ConfigFile.new()
var records_path := "user://course_records.cfg"
var drivers_path := "user://drivers.cfg"
var _selected_drivers := PackedInt32Array([DriverRoster.BUILTIN_COUNT, DriverRoster.BUILTIN_COUNT + 1,
	DriverRoster.BUILTIN_COUNT + 2, DriverRoster.BUILTIN_COUNT + 3])
var _selected_karts := PackedInt32Array([KartCatalog.TEAM_KART, KartCatalog.TEAM_KART,
	KartCatalog.TEAM_KART, KartCatalog.TEAM_KART])
var _selected_paints := PackedInt32Array([KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT,
	KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT])
var handling_path := "user://handling.cfg"
var handling := Vector3.ONE
var graphics_path := "user://graphics.cfg"
var graphics_quality := Presentation.Quality.KYLE
var graphics_overrides := {}
var controls_path := "user://controls.cfg"
var _previous_frame_limit := -1
var _time_trial := false
var _championship := Championship.new()
var _host_grand_prix := false
var _grand_prix_seed := 0
## Offline, a Grand Prix round ends once every player's finish has played out, as in MK8D.
## The track audit turns this off so its rounds run on until every CPU has finished.
var prix_ends_with_players := true
var _spectator_targets := PackedInt32Array([-1, -1, -1, -1])
var _trial_laps := PackedFloat64Array()
var _trial_splits := PackedFloat64Array()
var _final_lap_announced := false
var _shell_warning: Array[bool] = [false, false, false, false]
## The reserve item each screen's HUD last showed, so refresh_hud knows when it steps into the hand.
var _hud_reserve: Array[String] = ["", "", "", ""]
var _trial_ghost := TrialGhost.new()
var _ghost_kart: Node3D
var _ghost_finish := 0.0
var _ghost_layout := 0
## Seconds the race has kept running behind the results board.
var _results_clock := 0.0
## Route progress each kart drives on behind the results board. Their scored
## progress stays as the race left it, so places and the guest's order hold.
var _results_route := PackedFloat64Array()
## Real seconds a battle won by a knockout has held its live view for, or -1 outside that hold.
var _battle_held := -1.0
var _near_fade_accum := 0.0
const NEAR_FADE_INTERVAL := 1.0 / 30.0
var _hud_refresh_accum := 0.0
const HUD_REFRESH_INTERVAL := 1.0 / 30.0

func _ready():
	Input.joy_connection_changed.connect(_on_pad_connection_changed)
	get_window().focus_exited.connect(_on_window_focus_exited)
	get_window().focus_entered.connect(_on_window_focus_entered)
	if not records_path.is_empty() and FileAccess.file_exists(records_path): records.load(records_path)
	add_child(screens)
	screens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screens.add_theme_constant_override("separation", 2)
	add_child(world)
	race_world = world.get_world_3d()
	world.add_child(campus)
	# Without worker threads, as in the browser, loading mid-race would stutter.
	if OS.has_feature("threads"):
		campus.stream_around(cameras)
	world.add_child(spectators)
	world.add_child(item_field)
	world.add_child(coin_field)
	world.add_child(course_obstacles)
	world.add_child(guest_item_field)
	world.add_child(_race_sparks)
	world.add_child(battle)
	item_field.hit.connect(_on_item_field_hit)
	item_field.mushroom_contact.connect(_on_mushroom_contact)
	item_field.blocked.connect(_on_item_field_blocked)
	item_field.detonated.connect(_on_item_detonated)
	coin_field.collected.connect(func(slot: int, point: Vector3): _race_cue(Session.RaceCue.COIN, slot, point))
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var env := Environment.new()
	presentation.setup(world,sun,env)
	_load_graphics_quality()
	_load_driver_selection()
	_load_handling()
	lan.name = "LanSession"
	add_child(lan)
	lan.connection_changed.connect(connection_changed)
	lan.remote_driver_selected.connect(_refresh_lan_driver_grid)
	lan.driver_grid_received.connect(_apply_driver_grid)
	lan.race_started.connect(func(index:int): start_race(index,2))
	lan.grand_prix_round_started.connect(_join_grand_prix_round)
	lan.snapshot_received.connect(receive_snapshot)
	lan.item_field_received.connect(guest_item_field.apply_presentation_snapshot)
	lan.coin_state_received.connect(_apply_coin_state)
	lan.feedback_received.connect(_play_lan_feedback)
	lan.race_cue_received.connect(_play_race_cue)
	audio.set_retro_soundtrack(graphics_quality == Presentation.Quality.RETRO)
	add_child(audio)
	add_child(ui)
	ui.set_racer_selection(_selected_drivers, _selected_karts, _selected_paints)
	ui.set_four_player_ready(Input.get_connected_joypads().size() >= 2)
	ui.driver_selection_requested.connect(set_driver_selection)
	ui.kart_selection_requested.connect(set_kart_selection)
	ui.paint_selection_requested.connect(set_paint_selection)
	_update_graphics_menu()
	ui.set_handling(handling)
	ui.handling_requested.connect(set_handling)
	ui.graphics_quality_requested.connect(set_graphics_quality)
	ui.engine_class_requested.connect(set_engine_class)
	ui.graphics_feature_requested.connect(set_graphics_feature)
	ui.start_requested.connect(start_race)
	ui.time_trial_requested.connect(start_time_trial)
	ui.championship_requested.connect(start_championship)
	ui.championship_advance_requested.connect(advance_championship)
	ui.spectator_cycle_requested.connect(cycle_spectator)
	ui.championship_restart_requested.connect(restart_championship)
	ui.battle_requested.connect(start_battle)
	ui.menu_requested.connect(open_menu)
	ui.restart_requested.connect(restart)
	ui.host_requested.connect(host)
	ui.host_grand_prix_requested.connect(host.bind(true))
	ui.join_requested.connect(join_lan)
	ui.lan_search_requested.connect(lan.discover_hosts)
	lan.host_found.connect(ui.show_lan_host)
	ui.cancel_network_requested.connect(open_menu)
	ui.resume_requested.connect(resume_race)
	add_child(touch)
	touch.safe_area = ui._safe_viewport
	touch.action_pressed.connect(_on_touch_press)
	touch.pause_requested.connect(_on_touch_pause)
	touch.driving_changed.connect(_on_touch_driving_changed)
	_load_touch_settings()
	ui.touch_settings_requested.connect(set_touch_settings)
	ui.tilt_center_requested.connect(center_tilt)
	open_menu()

func _load_handling() -> void:
	var saved := ConfigFile.new()
	if not handling_path.is_empty() and saved.load(handling_path) == OK:
		var value: Variant = saved.get_value("handling", "scales", Vector3.ONE)
		if value is Vector3 and value.is_finite():
			handling = value.clampf(Kart.MIN_HANDLING_SCALE, Kart.MAX_HANDLING_SCALE)


func set_handling(value: Vector3) -> void:
	if not value.is_finite():
		return
	handling = value.clampf(Kart.MIN_HANDLING_SCALE, Kart.MAX_HANDLING_SCALE)
	ui.set_handling(handling)
	for i in mini(players, karts.size()):
		if not networked or i == local_index:
			karts[i].handling = handling
	if not handling_path.is_empty():
		var saved := ConfigFile.new()
		saved.set_value("handling", "scales", handling)
		var error := saved.save(handling_path)
		if error != OK:
			push_warning("Could not save driving settings: " + error_string(error))


func _load_touch_settings() -> void:
	var saved := ConfigFile.new()
	var values := {}
	if not controls_path.is_empty() and saved.load(controls_path) == OK:
		for key: String in TouchControls.DEFAULT_SETTINGS:
			values[key] = saved.get_value("touch", key, TouchControls.DEFAULT_SETTINGS[key])
	touch.apply_settings(values)
	_update_touch_menu()


func set_touch_settings(values: Dictionary) -> void:
	var merged: Dictionary = touch.settings.duplicate()
	merged.merge(values, true)
	touch.apply_settings(merged)
	_save_touch_settings()


func center_tilt() -> void:
	var centered: bool = touch.center_tilt()
	if centered:
		_save_touch_settings()
	ui.show_tilt_centered(centered)


func _save_touch_settings() -> void:
	_update_touch_menu()
	if controls_path.is_empty():
		return
	var saved := ConfigFile.new()
	for key: String in touch.settings:
		saved.set_value("touch", key, touch.settings[key])
	var error := saved.save(controls_path)
	if error != OK:
		push_warning("Could not save touch controls: " + error_string(error))


func _update_touch_menu() -> void:
	ui.set_touch_settings(touch.settings, touch.tilt_available(),
		touch.touch_seen or DisplayServer.is_touchscreen_available())


## Touch drives Player 1 in a solo local race; split-screen and LAN keep their controls.
func _sync_touch() -> void:
	touch.set_race_active(state in ["grid", "race"] and not networked and players == 1 and cameras.size() == 1)


func _touch_drives(driver: int) -> bool:
	return driver == 0 and touch.is_driving()


func _on_touch_driving_changed(_driving: bool) -> void:
	_update_touch_menu()
	if not cameras.is_empty():
		_update_item_control(0)


## Mirrors _buffer_race_press so a tap shorter than a physics tick still counts once.
func _on_touch_press(action: StringName) -> void:
	if state != "race" or client_overlay or not _touch_drives(0):
		return
	if action == &"item" and not (_pending_presses[0] & Press.ITEM):
		_pending_presses[0] |= Press.ITEM
		if _look_behind_pressed(0):
			_pending_presses[0] |= Press.REARWARD
	elif action == &"trick":
		_pending_presses[0] |= Press.TRICK


func _on_touch_pause() -> void:
	if state in ["grid", "race"] and not networked:
		_pause_race()


func _notification(what: int) -> void:
	# The Android back gesture closes dialogs, pauses races, and leaves from the title.
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if ui._cancel_dialog.is_valid():
		ui._cancel_dialog.call()
	elif state in ["grid", "race"] and not (networked and lan.is_client):
		_pause_race()
	elif state == "paused":
		resume_race()
	elif state == "menu":
		get_tree().quit()
	else:
		open_menu()


func _load_driver_selection() -> void:
	var saved := ConfigFile.new()
	if drivers_path.is_empty() or saved.load(drivers_path) != OK:
		return
	for slot in _selected_drivers.size():
		var key := "player_%d" % (slot + 1)
		var driver: Variant = saved.get_value("drivers", key, _selected_drivers[slot])
		if driver is int and driver >= 0 and driver < DriverRoster.TOTAL:
			_selected_drivers[slot] = driver
		var kart: Variant = saved.get_value("chassis", key, KartCatalog.TEAM_KART)
		if kart is int and KartCatalog.valid_chassis(kart):
			_selected_karts[slot] = kart
		var paint: Variant = saved.get_value("paint", key, KartCatalog.TEAM_PAINT)
		if paint is int and KartCatalog.valid_paint(paint):
			_selected_paints[slot] = paint


func set_driver_selection(slot: int, driver: int) -> void:
	if state != "menu" or slot < 0 or slot >= _selected_drivers.size() or driver < 0 or driver >= DriverRoster.TOTAL:
		return
	_selected_drivers[slot] = driver
	_save_racer_selection()


func set_kart_selection(slot: int, chassis: int) -> void:
	if state != "menu" or slot < 0 or slot >= _selected_karts.size() or not KartCatalog.valid_chassis(chassis):
		return
	_selected_karts[slot] = chassis
	_save_racer_selection()


func set_paint_selection(slot: int, paint: int) -> void:
	if state != "menu" or slot < 0 or slot >= _selected_paints.size() or not KartCatalog.valid_paint(paint):
		return
	_selected_paints[slot] = paint
	_save_racer_selection()


func _save_racer_selection() -> void:
	ui.set_racer_selection(_selected_drivers, _selected_karts, _selected_paints)
	if drivers_path.is_empty():
		return
	var saved := ConfigFile.new()
	saved.load(drivers_path)
	for index in _selected_drivers.size():
		var key := "player_%d" % (index + 1)
		saved.set_value("drivers", key, _selected_drivers[index])
		saved.set_value("chassis", key, _selected_karts[index])
		saved.set_value("paint", key, _selected_paints[index])
	if saved.save(drivers_path) != OK:
		push_warning("Could not save the racer selection")


func _race_driver_models(grid_size: int) -> PackedInt32Array:
	var driver_ids := PackedInt32Array()
	if networked:
		var remote: int = lan.remote_driver if lan.is_host else _selected_drivers[0]
		var second := remote if remote >= 0 else DriverRoster.BUILTIN_COUNT + 1
		driver_ids = PackedInt32Array([_selected_drivers[0], second])
	else:
		driver_ids = _selected_drivers.slice(0, players)
	var next := DriverRoster.BUILTIN_COUNT + 2
	while driver_ids.size() < grid_size:
		if next not in driver_ids:
			driver_ids.append(next)
		next = (next + 1) % DriverRoster.TOTAL
	return driver_ids


func _refresh_lan_driver_grid(_identity: int) -> void:
	var driver_ids := _race_driver_models(Kart.RACE_GRID_SIZE)
	var loadouts := _race_loadouts()
	_apply_driver_grid(driver_ids, loadouts)
	lan.send_driver_grid(driver_ids, loadouts)


## The two LAN drivers' chassis and paint as they cross the network. Local drivers use _loadout().
func _race_loadouts() -> Vector4i:
	if networked and lan.is_host:
		return Vector4i(_selected_karts[0], _selected_paints[0], lan.remote_loadout.x, lan.remote_loadout.y)
	if networked:
		return Vector4i(KartCatalog.TEAM_KART, KartCatalog.TEAM_PAINT, _selected_karts[0], _selected_paints[0])
	return Vector4i(_selected_karts[0], _selected_paints[0], _selected_karts[1], _selected_paints[1])


## A human driver's chassis and paint.
func _loadout(slot: int, networked_loadouts: Vector4i) -> Vector2i:
	if networked:
		return Vector2i(networked_loadouts[2 * slot], networked_loadouts[2 * slot + 1])
	return Vector2i(_selected_karts[slot], _selected_paints[slot])


## The race slots whose karts this machine's speakers follow.
func _audio_listeners() -> Array:
	return [0] if networked else range(players)


func _apply_driver_grid(driver_ids: PackedInt32Array, loadouts: Vector4i) -> void:
	for i in mini(karts.size(), driver_ids.size()):
		karts[i].set_driver_model(driver_ids[i])
		if i < players:
			var loadout := _loadout(i, loadouts)
			karts[i].set_chassis(loadout.x, KartCatalog.paint_for(loadout.y, PAINT[i]))


func _driver_name(index: int) -> String:
	return DriverRoster.name_for(karts[index].get_driver_model())


func _load_graphics_quality() -> void:
	var saved := ConfigFile.new()
	if not graphics_path.is_empty() and saved.load(graphics_path) == OK:
		var value: Variant = saved.get_value("graphics", "quality", graphics_quality)
		if value is int and Presentation.Quality.values().has(value):
			graphics_quality = value
		var features: Variant = saved.get_value("graphics", "features", {})
		if features is Dictionary and graphics_quality != Presentation.Quality.KYLE:
			for key: String in presentation.get_feature_defaults(graphics_quality):
				if features.get(key) is bool:
					graphics_overrides[key] = features[key]
	presentation.set_quality(graphics_quality, cameras, graphics_overrides)
	campus.set_building_range(presentation.building_range())

func set_graphics_quality(value: int) -> void:
	if not Presentation.Quality.values().has(value) or (value == graphics_quality and graphics_overrides.is_empty()):
		return
	graphics_quality = value
	graphics_overrides.clear()
	_apply_graphics_settings()

func set_graphics_feature(key: String, enabled: bool) -> void:
	var defaults: Dictionary = presentation.get_feature_defaults(graphics_quality)
	if graphics_quality == Presentation.Quality.KYLE or not defaults.has(key) or not presentation.supports_feature(key):
		return
	if enabled == defaults[key]:
		graphics_overrides.erase(key)
	else:
		graphics_overrides[key] = enabled
	_apply_graphics_settings()

func _update_graphics_menu() -> void:
	var features: Dictionary = presentation.get_feature_defaults(graphics_quality)
	features.merge(graphics_overrides, true)
	var supported: Dictionary = {}
	for key: String in features:
		supported[key] = presentation.supports_feature(key)
	supported["ray_traced_contacts"] = presentation.supports_feature("ray_traced_contacts")
	ui.set_graphics_quality(graphics_quality, features, supported, not graphics_overrides.is_empty())

func _apply_graphics_settings() -> void:
	presentation.set_quality(graphics_quality, cameras, graphics_overrides)
	campus.set_building_range(presentation.building_range())
	audio.set_retro_soundtrack(graphics_quality == Presentation.Quality.RETRO)
	_update_graphics_menu()
	if not graphics_path.is_empty():
		var saved := ConfigFile.new()
		saved.set_value("graphics", "quality", graphics_quality)
		saved.set_value("graphics", "features", graphics_overrides)
		var error := saved.save(graphics_path)
		if error != OK:
			push_warning("Could not save graphics quality: " + error_string(error))

func clear_views():
	screens.show()
	_menu_time = 0.0
	presentation.restore_near_karts()
	cameras.clear()
	Kart.view_points.clear()
	Kart.view_facings.clear()
	_rear_views.clear()
	_spectator_targets.fill(-1)
	for child in screens.get_children():
		screens.remove_child(child)
		child.queue_free()

## Views stack one above another, or fill rows of the given number of columns.
func add_view(columns := 1):
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if columns == 1:
		screens.add_child(container)
	else:
		container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if cameras.size() % columns == 0:
			var next_row := HBoxContainer.new()
			next_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
			next_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			next_row.add_theme_constant_override("separation", 2)
			screens.add_child(next_row)
		screens.get_child(-1).add_child(container)
	var view := SubViewport.new()
	view.world_3d = race_world
	presentation.configure_view(view)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.handle_input_locally = false
	container.add_child(view)
	var camera := Camera3D.new()
	camera.far = 1100
	camera.fov = 65
	presentation.configure_camera(camera)
	view.add_child(camera)
	camera.current = true
	cameras.append(camera)
	_rear_views.append(false)

func clear_karts():
	presentation.restore_near_karts()
	if is_instance_valid(_grid_paint):
		world.remove_child(_grid_paint)
		_grid_paint.queue_free()
		_grid_paint = null
	if is_instance_valid(_ghost_kart):
		world.remove_child(_ghost_kart)
		_ghost_kart.queue_free()
		_ghost_kart = null
	coin_field.clear()
	course_obstacles.clear()
	item_field.clear()
	guest_item_field.clear()
	_race_sparks.clear()
	_final_lap_announced = false
	_shell_warning.fill(false)
	_hud_reserve.fill("")
	for kart in karts:
		world.remove_child(kart)
		kart.queue_free()
	karts.clear()
	last_buttons.clear()
	_pending_presses.fill(0)

func _paint_starting_grid() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#cbb990")
	paint.roughness = 0.9
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, paint)
	for kart: Kart in karts:
		# Paint two slashes at the front corners of each bay.
		for side: float in [-1.0, 1.0]:
			for point: Vector2 in [Vector2(0.61, 0.64), Vector2(1.05, 0.64), Vector2(1.20, 0.35),
					Vector2(0.61, 0.64), Vector2(1.20, 0.35), Vector2(0.76, 0.35)]:
				var at := kart.transform.origin + kart.transform.basis.orthonormalized() * Vector3(side * point.x, 0.0, point.y)
				var surface := kart._track_projection(at, kart.progress)
				var offset := Vector3(at.x - surface.x, 0.0, at.z - surface.z)
				at.y = surface.y - 0.02 + kart._bank_height(surface.w, offset)
				mesh.surface_set_normal(Vector3.UP)
				mesh.surface_add_vertex(at)
	mesh.surface_end()
	_grid_paint = MeshInstance3D.new()
	_grid_paint.name = &"StartingGridPaint"
	_grid_paint.mesh = mesh
	_grid_paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_grid_paint)

var built_course := -1
var pads: Node3D

func load_course(index:int):
	if not Campus.is_course_selectable(index):
		index = 0
	if built_course == index: return
	battle.release_arena()
	campus.build(index)
	var course_index := posmod(index, campus.titles.size())
	var lighting := course_index
	if course_index >= Campus.FEATURED_COURSE_START:
		lighting = [0, 1, Presentation.UNION_DUSK][(course_index - Campus.FEATURED_COURSE_START) % 3]
	presentation.set_course_lighting(lighting)
	built_course = index
	if is_instance_valid(pads):
		world.remove_child(pads)
		pads.queue_free()
	pads = Pickups.new()
	world.add_child(pads)
	pads.build(campus.route, campus.pickup_fractions, campus.route_widths)
	pads.set_karts(karts)
	spectators.build(campus.route, course_index)

func open_menu():
	_restore_frame_limit()
	_time_trial = false
	var lineup := _championship.get_lineup()
	if not lineup.is_empty():
		course = lineup[0]
		ui.set_selected_track(course)
	if not Campus.is_course_selectable(course):
		course = 0
		ui.set_selected_track(course)
	_championship.reset()
	_host_grand_prix = false
	battle.reset()
	campus.show()
	spectators.show()
	networked = false
	local_index = 0
	client_overlay = false
	lan.close()
	ui.set_local_index(-1)
	state = "menu"
	clear_karts()
	clear_views()
	# The browser menu uses the UI backdrop without building a 3D course.
	if not OS.has_feature("web"):
		load_course(course)
		pads.show()
		pads.restore_boxes()
		add_view()
		cameras[0].position = campus.route[0]
		# Character models load in the background while the menu is up. Headless runs, such as
		# the tests, load each one when a kart first needs it.
		if DisplayServer.get_name() != "headless":
			DriverRoster.warm()
	ui.set_course_previews(campus.course_previews())
	ui.show_menu(campus.titles)
	audio.engine(0,false)
	audio.music_scene(&"menu")

func set_engine_class(cc: int) -> void:
	if state == "menu" and EngineClass.PACE.has(cc):
		selected_cc = cc
		ui.set_selected_engine_class(cc)


func _race_record_section() -> String:
	return "best_time_v6"


func _trial_record_section() -> String:
	return "time_trial_v5"


func _record_key() -> String:
	var key := str(course)
	return key if race_cc == EngineClass.DEFAULT_CC else "%s_%dcc" % [key, race_cc]


func start_race(index:int, human_count:int):
	_time_trial = false
	_championship.reset()
	battle.reset()
	_start_event(index, human_count)

func start_time_trial(index: int) -> void:
	if networked:
		return
	_time_trial = true
	_championship.reset()
	battle.reset()
	_start_event(index, 1)

func start_championship(index: int, human_count: int) -> void:
	if (networked and not lan.is_host) or index < 0 or index >= campus.titles.size():
		return
	var lineup := Campus.prix_lineup(index, campus.titles.size())
	if _championship.start(lineup, range(Kart.RACE_GRID_SIZE), campus.titles.size()):
		_grand_prix_seed = maxi(1, randi())
		_time_trial = false
		battle.reset()
		_start_grand_prix_round(human_count)

func advance_championship() -> void:
	if lan.is_client or _championship.get_race_index() < 0:
		return
	if state == "race" and not client_overlay:
		# A LAN driver can move on after their own finish; offline the round waits for every player.
		var local_finished := finish_times.has(local_index) if networked else _humans_finished()
		if not local_finished:
			return
		end_race()
		if networked:
			# Publish classification reliably before opening the next round.
			lan.publish(0.0, state, elapsed, countdown, go_timer, finish_times, karts, item_field.presentation_snapshot())
	if state == "results" and _championship.advance():
		_start_grand_prix_round(players)

func restart_championship() -> void:
	if state == "results" and not lan.is_client and _championship.is_complete():
		start_championship(_championship.get_lineup()[0], players)

func _start_grand_prix_round(human_count: int) -> void:
	var index := _championship.get_course_id()
	if networked:
		lan.start_race(index, _championship.get_lineup(), _championship.get_round_results(), selected_cc)
	_start_event(index, human_count)

func _join_grand_prix_round(index: int, lineup: Array, prior_results: Array) -> void:
	if not lan.is_client or prior_results.size() >= lineup.size() or lineup[prior_results.size()] != index:
		return
	if _championship.restore_round(lineup, range(Kart.RACE_GRID_SIZE), campus.titles.size(), prior_results):
		_time_trial = false
		battle.reset()
		_start_event(index, 2)

func start_battle(mode: int, human_count: int) -> void:
	if networked or not battle.start(mode, BATTLE_GRID_SIZE):
		return
	_time_trial = false
	_championship.reset()
	_start_event(course, human_count)

func _start_event(index: int, human_count: int) -> void:
	race_cc = lan.race_cc if networked and lan.is_client else selected_cc
	race_pace = EngineClass.multiplier(race_cc)
	# Retired course IDs from old saves or peers fall back to the first course.
	course = index if Campus.is_course_selectable(index) else 0
	players = MAX_LOCAL_PLAYERS if human_count >= MAX_LOCAL_PLAYERS and not networked else clampi(human_count, 1, 2)
	if players > 1 and not networked:
		if _previous_frame_limit < 0:
			_previous_frame_limit = Engine.max_fps
			Engine.max_fps = mini(_previous_frame_limit, SPLIT_SCREEN_FPS) if _previous_frame_limit > 0 else SPLIT_SCREEN_FPS
	else:
		_restore_frame_limit()
	_assign_pads(Input.get_connected_joypads())
	clear_karts()
	clear_views()
	var in_battle := battle.rules.get_mode() >= 0
	if in_battle:
		# Keep one map in memory. The menu builds the course again.
		campus.release_all()
		built_course = -1
	else:
		load_course(course)
	campus.visible = not in_battle
	spectators.visible = not in_battle
	if is_instance_valid(pads):
		pads.visible = not _time_trial and not in_battle
		pads.restore_boxes()
	var route: PackedVector3Array = battle.arena.route if in_battle else campus.route
	var width: float = (BattleRound.Arena.ROAD_HALF_WIDTH if in_battle else 4.75) * CourseRoute.WORLD_SCALE
	var widths: PackedFloat32Array = battle.arena.route_widths if in_battle else campus.route_widths
	var devices: Array[Vector2i] = battle.arena.course_devices if in_battle else campus.course_devices
	item_field.configure_route(route, width, widths)
	var pickup_seed := maxi(1, randi())
	var pickup_item_ready_at := {}
	var previous_grid: Array = []
	if _championship.get_race_index() >= 0:
		pickup_seed = maxi(1, absi(hash([_grand_prix_seed, _championship.get_race_index()])))
		var prior := _championship.get_round_results()
		if not prior.is_empty():
			previous_grid = prior.back()
	_trial_laps.clear()
	_trial_splits.clear()
	var grid_size := 1 if _time_trial else (BATTLE_GRID_SIZE if in_battle else Kart.RACE_GRID_SIZE)
	var driver_ids := _race_driver_models(grid_size)
	var loadouts := _race_loadouts()
	for i in grid_size:
		var kart = Kart.new()
		kart.scale = Vector3.ONE * Kart.RACE_BODY_SCALE
		world.add_child(kart)
		kart.road_half_width = width
		# CPU karts use the garage stats for the chassis and driver shown on the grid.
		var chassis := i % KartCatalog.TEAM_CHASSIS_COUNT
		var paint: Color = PAINT[i]
		if i < players:
			var loadout := _loadout(i, loadouts)
			chassis = loadout.x
			paint = KartCatalog.paint_for(loadout.y, paint)
		kart.setup(route, i, paint, i >= players, 0, KartCatalog.SIGNATURE_WHEEL, driver_ids[i], chassis)
		var landing: int = -1 if in_battle else campus.flight.y
		var glide_span: float = battle.arena.glide_span if in_battle else 40.0 * CourseRoute.WORLD_SCALE
		if in_battle:
			kart.configure_course(widths, devices, landing, glide_span)
		else:
			kart.configure_course(widths, devices, landing, glide_span, campus.course_banks, campus.lane_boosts)
			kart.pickup_fractions = campus.pickup_fractions
			kart.bullet_exits = campus.bullet_exits
		if i < players and (not networked or i == local_index):
			kart.handling = handling
		if not in_battle and not _time_trial:
			# A cup uses the previous round's finishing order after the opening grid.
			var slot := i if previous_grid.is_empty() else previous_grid.find(i)
			kart.place_on_starting_grid(slot)
		kart.ranked_items = not _time_trial
		kart.pickup_seed = pickup_seed
		kart.pickup_item_ready_at = pickup_item_ready_at
		kart.pickup_field = karts
		if kart._bot and not in_battle:
			# Rotate the tiers among drivers. A Grand Prix replay reuses the round seed.
			kart.bot_skill = posmod(i - players + pickup_seed + floori(i / 3.0), Kart.BotSkill.size()) as Kart.BotSkill
		kart.battle_mode = in_battle
		kart.battle_collect_tokens = battle.rules.get_mode() == BattleRound.Match.Mode.COLLECTION
		kart.pickups_enabled = not _time_trial and not in_battle
		if _time_trial:
			kart.store_item("Turbo")
			kart.store_item("Turbo")
		kart.item_collected.connect(_on_item_collected.bind(i))
		kart.item_activated.connect(_on_item_activated.bind(i))
		kart.track_boosted.connect(_on_track_boosted.bind(i))
		karts.append(kart)
		last_buttons.append([false, false])
	if not in_battle and not _time_trial:
		_paint_starting_grid()
	if in_battle:
		_show_battle_pennants()
	if _time_trial:
		_prepare_trial_ghost()
	if not in_battle:
		coin_field.build(karts[0])
		course_obstacles.build(karts[0], campus.crossing_sample, course, campus.dynamic_sample, campus.traffic_span)
		for kart in karts:
			kart.closed_lane = course_obstacles.closed_lane()
	if networked and lan.is_host:
		lan.send_driver_grid(driver_ids, loadouts)
	_prediction_history.clear()
	_prediction_offset = Vector3.ZERO
	_prediction_turn = 0.0
	finish_times.clear()
	elapsed = 0
	_battle_held = -1.0
	countdown = 3
	_launch_press.fill(-1.0)
	state = "grid"
	# The views open on the grid's framing.
	for i in range(1 if networked else players):
		add_view(2 if players > 2 else 1)
		update_camera(i,1.0)
	rows.clear()
	client_overlay = false
	ui.set_local_index(local_index if networked else -1)
	ui.set_selected_track(course)
	ui.set_race_engine_class(race_cc)
	ui.show_race(1 if networked else players, _time_trial, battle.rules.get_mode())
	for i in cameras.size():
		_update_item_control(i)
	ui.set_course(route)
	audio.music_scene(&"grid")
	ui.banner("3")
	audio.cue(&"countdown")
	refresh_hud()

func _restore_frame_limit() -> void:
	if _previous_frame_limit < 0:
		return
	Engine.max_fps = _previous_frame_limit
	_previous_frame_limit = -1

func _exit_tree() -> void:
	_restore_frame_limit()

func _input(event):
	if state in ["grid", "race"] and not client_overlay:
		_track_driver_input(event)
		if state == "race" and _spectator_input(event):
			get_viewport().set_input_as_handled()
			return
		if state == "race":
			_buffer_race_press(event)
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed):
		if networked and lan.is_client and state in ["grid","race","paused"]:
			client_overlay = not client_overlay
			_pending_presses.fill(0)
			if client_overlay: ui.show_pause()
			else: ui.hide_pause()
			return
		if state in ["grid","race"]:
			_pause_race(false, _pausing_player(event))
		elif state == "paused": resume_race()

## Who pressed pause, so a split-screen pause opens in their view: a pad's driver, or on the
## keyboard the first driver without a pad.
func _pausing_player(event: InputEvent) -> int:
	if networked or players < 2:
		return 0
	if event is InputEventJoypadButton:
		return maxi(0, driver_pads.find(event.device))
	return maxi(0, driver_pads.find(-1))

func _on_window_focus_exited() -> void:
	if not networked and state in ["grid", "race"]:
		_pause_race(state == "grid")

func _on_window_focus_entered() -> void:
	if _resume_grid_on_focus and state == "paused":
		resume_race()
	_resume_grid_on_focus = false

func _pause_race(resume_grid_on_focus := false, player := 0) -> void:
	_resume_grid_on_focus = resume_grid_on_focus
	previous_state = state
	state = "paused"
	_paused_at_msec = Time.get_ticks_msec()
	_pending_presses.fill(0)
	_sync_touch()
	for kart in karts:
		kart.item_trailed = false
	Kart.update_item_visuals(karts)
	if networked: lan.clear_feedback()
	ui.show_pause("", player)
	audio.cue(&"pause")
	audio.music_scene(&"paused")
	audio.engine(0,false)

func resume_race():
	_resume_grid_on_focus = false
	if networked and lan.is_client:
		client_overlay = false
		ui.hide_pause()
		return
	if state != "paused": return
	state = previous_state
	# The HUD reels rolled on through the pause, so each new item's roulette catches up with its reel.
	var paused_for := (Time.get_ticks_msec() - _paused_at_msec) / 1000.0
	for kart in karts:
		kart.item_roulette = maxf(0.0, kart.item_roulette - paused_for)
	_sync_touch()
	audio.cue(&"resume")
	audio.music_scene(_race_music_scene())
	ui.hide_pause()

func _on_pad_connection_changed(_device:int, _connected:bool) -> void:
	var devices := Input.get_connected_joypads()
	ui.set_four_player_ready(devices.size() >= 2)
	_assign_pads(devices)

func _assign_pads(devices:Array[int]) -> void:
	var previous := driver_pads.duplicate()
	var split := players == 2 and not networked
	var four := players == MAX_LOCAL_PLAYERS and not networked
	if not four and (devices.size() < 2 or not split):
		driver_pads.fill(-1)
		if not devices.is_empty():
			driver_pads[1 if split else 0] = devices[0]
	else:
		# Two players take the first two pads. With four, Players 3 and 4 need the first two,
		# since Players 1 and 2 have the keyboard, and any more pads go to Players 1 and 2.
		var seats := [2, 3, 0, 1] if four else [0, 1]
		# Keep connected drivers in their seats when another pad joins.
		for i in driver_pads.size():
			if i not in seats or driver_pads[i] not in devices:
				driver_pads[i] = -1
		for id in devices:
			if id in driver_pads:
				continue
			for seat: int in seats:
				if driver_pads[seat] < 0:
					driver_pads[seat] = id
					break

	for i in driver_pads.size():
		if driver_pads[i] != previous[i]:
			_using_pad[i] = driver_pads[i] >= 0
			_update_item_control(i)

func _track_driver_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		for i in mini(cameras.size(), DRIVER_KEYS.size()):
			var key: Key = event.keycode
			if _using_pad[i] and (key in DRIVER_KEYS[i] or key == TRICK_KEYS[i] or key == REAR_VIEW_KEYS[i]
					or (_uses_arrow_keys(i) and key in ARROW_KEYS)):
				_using_pad[i] = false
				_update_item_control(i)
		return
	if event is InputEventJoypadButton:
		if not event.pressed or event.button_index not in [JOY_BUTTON_A, ITEM_BUTTON, JOY_BUTTON_Y,
				JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			return
	elif event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] or absf(event.axis_value) < 0.2:
			return
	else:
		return
	var driver := driver_pads.find(event.device)
	if driver >= 0 and driver < cameras.size() and not _using_pad[driver]:
		_using_pad[driver] = true
		_update_item_control(driver)

func _uses_arrow_keys(driver: int) -> bool:
	return driver == 0 and (players == 1 or networked)

func _buffer_race_press(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	for driver in cameras.size():
		var item := false
		var trick := false
		if event is InputEventKey:
			if driver >= DRIVER_KEYS.size():
				continue
			item = event.keycode == DRIVER_KEYS[driver][5]
			trick = event.keycode == DRIVER_KEYS[driver][4] or event.keycode == TRICK_KEYS[driver]
		elif event is InputEventJoypadButton and event.device == driver_pads[driver]:
			item = event.button_index == ITEM_BUTTON
			trick = event.button_index == JOY_BUTTON_RIGHT_SHOULDER
		if item and not (_pending_presses[driver] & Press.ITEM):
			_pending_presses[driver] |= Press.ITEM
			if _look_behind_pressed(driver):
				_pending_presses[driver] |= Press.REARWARD
		if trick:
			_pending_presses[driver] |= Press.TRICK

func _update_item_control(driver: int) -> void:
	# LAN peers both use local control slot 0, including the client racing as P2.
	var label := OS.get_keycode_string(DRIVER_KEYS[driver][5]).to_upper() if driver < DRIVER_KEYS.size() else "PAD"
	if driver == 0 and touch.touch_seen and players == 1 and not networked:
		label = "ITEM"
	elif _using_pad[driver]:
		label = _pad_item_label(Input.get_joy_name(driver_pads[driver]))
	ui.set_item_control(driver, label)

func _pad_item_label(device_name: String) -> String:
	var device := device_name.to_lower()
	if "playstation" in device or "dualshock" in device or "dualsense" in device or "sony" in device:
		return "SQUARE"
	if "nintendo" in device or "switch" in device or "joy-con" in device:
		return "Y"
	return "X"

func controls(i:int, allow_actions := true) -> Array:
	var accelerate := 0.0
	var brake := 0.0
	var steer := 0.0
	var drift := false
	var item := false
	var trick := false
	# Players 3 and 4 drive with a controller only.
	if i < DRIVER_KEYS.size():
		var keys: Array = DRIVER_KEYS[i]
		var arrows := _uses_arrow_keys(i)
		accelerate = float(Input.is_key_pressed(keys[0]) or (arrows and Input.is_key_pressed(KEY_UP)))
		brake = float(Input.is_key_pressed(keys[1]) or (arrows and Input.is_key_pressed(KEY_DOWN)))
		var left := Input.is_key_pressed(keys[2]) or (arrows and Input.is_key_pressed(KEY_LEFT))
		var right := Input.is_key_pressed(keys[3]) or (arrows and Input.is_key_pressed(KEY_RIGHT))
		steer = float(right) - float(left)
		drift = Input.is_key_pressed(keys[4])
		item = Input.is_key_pressed(keys[5])
		trick = drift or Input.is_key_pressed(TRICK_KEYS[i])
	var id := driver_pads[i]
	if id >= 0:
		var x := Input.get_joy_axis(id,JOY_AXIS_LEFT_X)
		if is_zero_approx(steer) and absf(x) > STEER_DEAD_ZONE:
			steer = signf(x) * inverse_lerp(STEER_DEAD_ZONE, 1.0, absf(x))
		accelerate = maxf(accelerate, Input.get_joy_axis(id,JOY_AXIS_TRIGGER_RIGHT))
		brake = maxf(brake, Input.get_joy_axis(id,JOY_AXIS_TRIGGER_LEFT))
		drift = drift or Input.is_joy_button_pressed(id,JOY_BUTTON_A)
		item = item or Input.is_joy_button_pressed(id,ITEM_BUTTON)
		trick = trick or Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER)
	if _touch_drives(i):
		if is_zero_approx(steer):
			steer = touch.steer_value()
		accelerate = maxf(accelerate, float(touch.is_held(&"accelerate")))
		brake = maxf(brake, float(touch.is_held(&"brake")))
		drift = drift or touch.is_held(&"drift")
		item = item or touch.is_held(&"item")
		trick = trick or touch.is_held(&"trick")
	var brake_slide := accelerate > 0.2 and brake > 0.2
	drift = drift or brake_slide
	var thrust := clampf(accelerate - brake * (0.75 if brake_slide else 1.0), -1.0, 1.0)
	if brake_slide:
		thrust = maxf(0.0, thrust)
	if not allow_actions:
		return [thrust, -steer, drift, false, false, false, false, false, true]
	var pending := _pending_presses[i]
	_pending_presses[i] = 0
	var buffered_item := bool(pending & Press.ITEM)
	var rearward := bool(pending & Press.REARWARD) if buffered_item else _look_behind_pressed(i)
	var result := [thrust, -steer, drift, buffered_item or (item and not last_buttons[i][0]), false,
		bool(pending & Press.TRICK) or (trick and not last_buttons[i][1]), rearward, item]
	last_buttons[i] = [item, trick]
	return result

func _look_behind_pressed(driver: int) -> bool:
	var pad := driver_pads[driver]
	return (driver < REAR_VIEW_KEYS.size() and Input.is_key_pressed(REAR_VIEW_KEYS[driver])) \
		or (pad >= 0 and Input.is_joy_button_pressed(pad, JOY_BUTTON_LEFT_SHOULDER)) \
		or (_touch_drives(driver) and touch.is_held(&"look_behind"))


## The race slot of the kart view `i` follows: its player's own, or a spectator target.
func _view_kart(i: int) -> int:
	var target := _spectator_targets[i]
	return target if target >= 0 else (local_index if networked else i)


func update_camera(i:int,dt:float):
	var target := _spectator_targets[i]
	var index := _view_kart(i)
	var kart = karts[index]
	var camera := cameras[i]
	var rear_view := state == "race" and not client_overlay and target < 0 and _look_behind_pressed(i)
	var switched_view := rear_view != _rear_views[i]
	_rear_views[i] = rear_view
	var collision_mask := Campus.CAMERA_COLLISION_MASK if battle.rules.get_mode() < 0 \
		else BattleRound.Arena.CAMERA_COLLISION_MASK
	# Behind the results board the karts drive on along _results_route while their scored
	# progress holds, so the underpass rig reads where the kart has really got to.
	var progress: float = _results_route[index] if state == "results" and index < _results_route.size() \
		else kart.progress
	var tunnel: float = campus.tunnel_camera_weight(progress) if battle.rules.get_mode() < 0 else 0.0
	# Swing round to the driver once a player's own kart finishes; spectating stays a chase view.
	presentation.follow(camera, kart.position, kart.heading, kart.speed * race_pace, kart.boost_time, kart.drifting,
		1.0 if switched_view else dt, collision_mask, rear_view, tunnel, cameras.size() == 2,
		kart.finished and target < 0, presentation.route_ahead(kart, progress) if tunnel > 0.0 else PackedVector3Array())
	var banner := _start_banner_weight()
	if banner > 0.0 and target < 0 and not rear_view and not kart.finished:
		presentation.frame_start_banner(camera, kart.position, campus.route, banner, collision_mask)
	if Kart.view_points.size() != cameras.size():
		Kart.view_points.resize(cameras.size())
		Kart.view_points.fill(camera.global_position)
		Kart.view_facings.resize(cameras.size())
		Kart.view_facings.fill(-camera.global_basis.z)
	Kart.view_points[i] = camera.global_position
	Kart.view_facings[i] = -camera.global_basis.z

# Each player's view frames the start gantry over their kart through the countdown
# and lets go over START_BANNER_RELEASE seconds after the start.
func _start_banner_weight() -> float:
	if battle.rules.get_mode() >= 0 or state not in ["grid", "race", "paused"]:
		return 0.0
	return 1.0 - smoothstep(0.0, START_BANNER_RELEASE, elapsed)

## Only LAN drivers watch the others after their finish: offline, as in MK8D, the round ends once
## every player's finish has played out, and a player who finishes first keeps their own kart in view.
func _can_spectate(screen: int) -> bool:
	if not networked or state != "race" or client_overlay or _championship.get_race_index() < 0 \
			or screen < 0 or screen >= cameras.size():
		return false
	var owner := local_index if networked else screen
	# The finish plays out on the player's own kart before the camera moves on.
	return finish_times.has(owner) and elapsed - float(finish_times[owner]) >= FINISH_HOLD

## True while any human driver's finish is still playing out on track.
func _finish_held() -> bool:
	for i in mini(players, karts.size()):
		if finish_times.has(i) and elapsed - float(finish_times[i]) < FINISH_HOLD:
			return true
	return false

func cycle_spectator(screen: int, direction: int) -> void:
	if not _can_spectate(screen) or direction == 0:
		return
	var owner := local_index if networked else screen
	var step := signi(direction)
	var target := posmod(_spectator_targets[screen] + step, karts.size())
	if target == owner:
		target = posmod(target + step, karts.size())
	_spectator_targets[screen] = target
	update_camera(screen, 1.0)
	refresh_hud()

func _spectator_input(event: InputEvent) -> bool:
	for screen in cameras.size():
		if not _can_spectate(screen):
			continue
		var direction := 0
		var advance := false
		if event is InputEventKey and event.pressed and not event.echo:
			var keys: Array = DRIVER_KEYS[screen]
			var use_arrows := screen == 0 and cameras.size() == 1
			if event.keycode == keys[2] or (use_arrows and event.keycode == KEY_LEFT):
				direction = -1
			elif event.keycode == keys[3] or (use_arrows and event.keycode == KEY_RIGHT):
				direction = 1
			# A solo driver also has Enter, which the guide bar shows.
			advance = event.keycode == keys[5] or (use_arrows and event.keycode in [KEY_ENTER, KEY_KP_ENTER])
		elif event is InputEventJoypadButton and event.pressed and event.device == driver_pads[screen]:
			if event.button_index == JOY_BUTTON_DPAD_LEFT:
				direction = -1
			elif event.button_index == JOY_BUTTON_DPAD_RIGHT:
				direction = 1
			advance = event.button_index in [JOY_BUTTON_A, ITEM_BUTTON]
		if direction != 0:
			_using_pad[screen] = event is InputEventJoypadButton
			cycle_spectator(screen, direction)
			return true
		if advance and not lan.is_client:
			advance_championship()
			return true
	return false

func _show_spectator(screen: int, owner: int) -> int:
	var target := _spectator_targets[screen]
	if target < 0:
		for i in karts.size():
			if i != owner and not finish_times.has(i) and (target < 0 or ranks_ahead(i, target)):
				target = i
		# The other player comes first while they are still racing, then the leading CPU.
		for i in mini(players, karts.size()):
			if i != owner and not finish_times.has(i):
				target = i
				break
		if target < 0:
			target = (owner + 1) % karts.size()
		_spectator_targets[screen] = target
		update_camera(screen, 1.0)
	var label := ""
	if not lan.is_client:
		var final := _championship.get_race_index() + 1 == _championship.get_lineup().size()
		label = "Results" if final else "Next Race"
	# A solo view also takes the arrow keys and Enter, so its guide bar shows those.
	var keys: Array = DRIVER_KEYS[screen]
	var single_view := screen == 0 and cameras.size() == 1
	var cycle := PackedStringArray(["Left", "Right"]) if single_view \
		else PackedStringArray([OS.get_keycode_string(keys[2]), OS.get_keycode_string(keys[3])])
	var advance_key: Key = KEY_ENTER
	if not single_view:
		advance_key = keys[5]
	# A human keeps their player tag; a CPU driver goes by name alone.
	var driver_name: String = ("P%d · " % (target + 1) if target < players else "") + _driver_name(target)
	ui.show_grand_prix_spectator(screen, driver_name, label, cycle, advance_key, _using_pad[screen], target)
	return target

func ranks_ahead(a:int, b:int) -> bool:
	if finish_times.has(a) != finish_times.has(b):
		return finish_times.has(a)
	if finish_times.has(a):
		if finish_times[a] != finish_times[b]:
			return finish_times[a] < finish_times[b]
	elif karts[a].progress != karts[b].progress:
		return karts[a].progress > karts[b].progress
	return a < b

func race_place(driver: int) -> int:
	var place := 1
	for other in karts.size():
		if ranks_ahead(other, driver):
			place += 1
	return place

func _race_order() -> Array:
	var order := range(karts.size())
	order.sort_custom(ranks_ahead)
	return order

func _refresh_hud_if_due(dt: float) -> void:
	_hud_refresh_accum += dt
	if _hud_refresh_accum < HUD_REFRESH_INTERVAL and not _hud_items_changed():
		return
	_hud_refresh_accum = fmod(_hud_refresh_accum, HUD_REFRESH_INTERVAL)
	refresh_hud()


## Whether an item moved between a player's slots since the HUD last drew them. Waiting for
## the next refresh could miss it, and with it the sound that lands the item's reel.
func _hud_items_changed() -> bool:
	for screen in cameras.size():
		if _spectator_targets[screen] >= 0:
			continue
		var kart = karts[local_index if networked else screen]
		if kart.reserve_item_name != _hud_reserve[screen]:
			return true
	return false


func refresh_hud():
	var positions := PackedVector3Array()
	var kart_items := PackedInt32Array()
	for kart in karts:
		positions.append(kart.position)
		var role := Kart.ItemCatalog.Role.NONE
		if not kart.finished:
			if kart.item_autopilot > 0.0:
				role = Kart.ItemCatalog.Role.AUTOPILOT
			elif kart.star_time > 0.0:
				role = Kart.ItemCatalog.Role.IMMUNITY
			elif kart.plant_time > 0.0:
				role = Kart.ItemCatalog.Role.BITE
		kart_items.append(role)
	var guest: bool = networked and lan.is_client
	var field := guest_item_field if guest else item_field
	ui.set_positions(positions, field.minimap_items(), kart_items, field.minimap_blasts())
	var battle_mode := battle.rules.get_mode()
	var battle_standings: Array[Dictionary] = []
	if battle_mode >= 0:
		battle_standings = battle.rules.get_standings()
	var cup_round := _championship.get_race_index()
	for screen in range(cameras.size()):
		var owner := local_index if networked else screen
		var watching := _spectator_targets[screen] >= 0 or _can_spectate(screen)
		var i := _show_spectator(screen, owner) if watching else owner
		var kart = karts[i]
		var item: String = "" if watching else kart.item_name
		var reserve: String = "" if watching else kart.reserve_item_name
		ui.update_hud(screen, mini(3, kart.lap), absf(kart.speed) * race_pace * 3.6, race_place(i), item,
			finish_times.get(i, elapsed), kart.boost_time, kart.drifting, kart.drift_charge,
			reserve, kart.item_charges, kart.coins, kart.draft_charge,
			0.0 if watching else kart.item_use_time / race_pace)
		# The HUD slides a reserve that steps into the hand straight in, ending any reel, so its sound lands too.
		if not _hud_reserve[screen].is_empty() and item == _hud_reserve[screen] and reserve != item:
			audio.item_landed(screen)
		_hud_reserve[screen] = reserve
		var lane_cue := Vector2i(-1, 0)
		if state == "race" and not watching and not _rear_views[screen] and not client_overlay:
			lane_cue = course_obstacles.upcoming_lane(kart, elapsed * race_pace)
		ui.show_boost_lane(screen, lane_cue)
		# Offline the round ends with its players, so only a LAN round shows the clock, for its last seconds.
		if cup_round >= 0 and networked:
			var remaining := ceili(_grand_prix_deadline() - elapsed)
			if remaining <= PRIX_CLOCK_TIME:
				ui.show_grand_prix_clock(screen, maxi(0, remaining))
		var warning := -1
		if not watching:
			ui.show_item_status(screen, kart.item_guard, kart.item_obscured, kart.item_stagger,
				kart.item_timers_snapshot(), race_pace, kart.lightning_time, kart.item_trailed)
			if state == "race" and not kart.finished:
				var velocity: Vector3 = Vector3(sin(kart.heading), 0.0, cos(kart.heading)) * kart.speed \
					if guest else kart._planar_velocity()
				warning = field.shell_warning(i, kart.position, velocity)
		ui.show_shell_warning(screen, warning)
		if warning >= 0 and not _shell_warning[screen]:
			audio.cue(&"item_warning")
		_shell_warning[screen] = warning >= 0
		for entry in battle_standings:
			if entry.driver_id == i:
				ui.show_battle_stats(screen, battle_mode, entry.points, entry.shields, battle.rules.get_time_left() / race_pace, entry.rank)
				break

func _sample_launch_input(driver: int, throttle: float) -> float:
	if throttle < LAUNCH_THROTTLE:
		_launch_press[driver] = -1.0
	elif _launch_press[driver] < 0.0:
		_launch_press[driver] = countdown
	return throttle if ceili(_launch_press[driver]) == 2 else 0.0


func _apply_launch_boosts() -> void:
	for i in karts.size():
		var kart = karts[i]
		var expert: bool = i >= players and kart._bot and not kart.battle_mode and kart.bot_skill == Kart.BotSkill.EXPERT
		var pressed := _launch_press[i] if i < players else -1.0
		if pressed > 2.0 and not kart.battle_mode:
			kart.launch_bog_time = LAUNCH_BOG_TIME
		if not expert and ceili(pressed) != 2:
			continue
		var distance := absf(pressed - LAUNCH_IDEAL_PRESS)
		var quality := 1.0 if expert or kart.battle_mode else 1.0 - smoothstep(0.055, 0.68, distance)
		kart.speed = LAUNCH_BOOST_SPEED * lerpf(0.48, 1.0, quality)
		kart.boost_time = LAUNCH_BOOST_TIME * lerpf(0.42, 1.0, quality)


func _process(dt: float) -> void:
	# Near-camera mesh changes are visual-only. Updating at 30 Hz cuts the repeated
	# frustum and mesh traversal cost while keeping close passes responsive. A zero
	# delta is used by headless checks and forces an immediate refresh.
	_near_fade_accum += dt
	if dt <= 0.0 or _near_fade_accum >= NEAR_FADE_INTERVAL:
		_near_fade_accum = 0.0
		presentation.update_retro_racers(karts)
		_fade_near_karts()
	_update_start_lights()


# Any kart but the one a view follows fades out of that view as its camera comes close,
# the time trial ghost included, through results and replays as well as the race.
func _fade_near_karts() -> void:
	var followed := PackedInt32Array()
	for i in cameras.size():
		followed.append(_view_kart(i))
	var near: Array = []
	near.append_array(karts)
	if is_instance_valid(_ghost_kart):
		near.append(_ghost_kart)
	presentation.fade_near_karts(near, cameras, followed)


# The gantry lamps follow the replicated countdown, so LAN guests light them from
# snapshots without extra data: one red column per count, then all green at GO.
func _start_light_stage() -> int:
	match state:
		"grid":
			return clampi(4 - ceili(countdown), 1, 3)
		"race":
			return 4 if elapsed < START_LIGHTS_GREEN_HOLD else 0
		"paused":
			return campus.start_light_stage
	return 0


func _update_start_lights() -> void:
	if battle.rules.get_mode() >= 0 or not campus.has_method("set_start_lights"):
		return
	var stage := _start_light_stage()
	if stage != campus.start_light_stage:
		campus.set_start_lights(stage)


func _physics_process(dt):
	_sync_touch()
	var racing := state == "race" and not client_overlay
	spectators.update_listener(karts[local_index].position if racing else Vector3.ZERO, racing)
	if networked and lan.connected and state in ["grid","race","paused","results"]:
		if lan.is_client:
			var rev := 0.0
			var local_controls := []
			if state in ["grid","race","paused"]:
				local_controls = ([0, 0, false, false, false, false, false, false, true]
					if client_overlay else controls(0, state == "race"))
				lan.send_controls(local_controls, handling)
				if state == "grid":
					rev = _sample_launch_input(local_index, local_controls[0])
					if client_overlay: audio.engine(0,false)
					else: audio.drive(karts, [local_index], [0.0, rev])
			if state == "race":
				if client_overlay: audio.engine(0,false)
				else: audio.drive(karts,[local_index])
			for i in range(mini(karts.size(),rows.size())):
				var kart = karts[i]
				if i == local_index and _predicts(kart):
					_predict_local(kart, local_controls, dt)
					continue
				kart.position = kart.position.lerp(rows[i][0], 1-exp(-25*dt))
				kart.heading = lerp_angle(kart.heading, rows[i][1], 1-exp(-25*dt))
				kart.rotation.y = kart.heading
				if state == "grid":
					kart.animate_stopped(dt, rev if i == local_index else 0.0)
				else:
					# Race karts keep rolling behind the results board, as they do on the host.
					kart.animate_remote(dt * race_pace, state == "race"
						or (state == "results" and battle.rules.get_mode() < 0))
			var scene_time := elapsed
			if state == "results":
				_results_clock += dt
				scene_time += _results_clock
			course_obstacles.animate(scene_time * race_pace)
			Kart.update_item_visuals(karts)
			update_camera(0,dt)
			# Between snapshots the map markers follow the smoothed karts.
			if state == "race":
				_refresh_hud_if_due(dt)
			return
		lan.publish(dt,state,elapsed,countdown,go_timer,finish_times,karts,item_field.presentation_snapshot())
		lan.publish_coins(dt, coin_field.availability(), karts)
	if state == "menu" and not cameras.is_empty():
		menu_angle += dt * 0.08
		_menu_time += dt
		if _menu_time > MENU_WARM_UP:
			screens.hide()
		var center:Vector3 = campus.route[0]
		cameras[0].position = center + Vector3(36 * cos(menu_angle), 29, 36 * sin(menu_angle)) * CourseRoute.WORLD_SCALE
		cameras[0].look_at(center)
	elif state == "grid":
		# The guest starts sending controls after it has built this race's grid.
		var ready: bool = not networked or (lan.remote_driver >= 0 and lan.remote_grid_ready())
		var revs := [0.0, 0.0, 0.0, 0.0]
		if ready:
			for i in players:
				var throttle: float = lan.remote_throttle() if networked and i == 1 else controls(i, false)[0]
				revs[i] = _sample_launch_input(i, throttle)
		for i in karts.size():
			karts[i].animate_stopped(dt, revs[i] if i < players else 0.0)
		audio.drive(karts, _audio_listeners(), revs)
		# The views follow on the grid as the guest's do, which also fits the start
		# framing to each pane once it has its size.
		for i in cameras.size():
			update_camera(i, dt)
		if not ready:
			return
		var prev := ceili(countdown)
		countdown -= dt
		if countdown <= 0:
			state = "race"
			go_timer = 1.0
			ui.banner("GO!")
			_apply_launch_boosts()
			audio.cue(&"go")
			audio.music_scene(&"race")
		elif ceili(countdown) != prev:
			ui.banner(str(ceili(countdown)))
			audio.cue(&"countdown")
	elif state == "race":
		# Keep each simulation step at or below the stock tick size on fast
		# classes so swept contacts and AI decisions still have time to resolve.
		var steps := ceili(race_pace)
		var wall_step: float = dt / steps
		for pass_index in steps:
			_step_race(wall_step * race_pace, wall_step)
			if state != "race":
				break
		# The HUD does not need to rebuild its minimap geometry at simulation rate.
		if state == "race":
			_refresh_hud_if_due(dt)
	elif state == "results":
		_step_results_scene(dt)

## The race keeps running behind the results board for show. Every kart drives on
## autopilot and the cameras follow, but nothing that scores can change: no laps,
## places, records, items, pickups, hazards or race cues. Battles stay still, but for
## a kart knocked out at the end, which plays out its knockout beat.
func _step_results_scene(dt: float) -> void:
	_results_clock += dt
	if battle.rules.get_mode() >= 0:
		for kart in karts:
			if kart.knocked_out:
				kart.step_knockout(dt * race_pace, dt)
			else:
				kart.animate_stopped(dt)
		return
	if _results_route.size() != karts.size():
		_results_route.resize(karts.size())
		for i in karts.size():
			_results_route[i] = karts[i].progress
	var steps := ceili(race_pace)
	var wall_step: float = dt / steps
	for _pass in steps:
		for i in karts.size():
			var kart = karts[i]
			var finished: bool = kart.finished
			var scored: float = kart.progress
			if not finish_times.has(i) and i < players:
				# A driver caught by the Grand Prix deadline cruises on without a finish pose.
				kart._visual_finished = true
			# Finished karts follow the route on autopilot and skip laps and pickups.
			kart.finished = true
			kart.progress = _results_route[i]
			kart.step(wall_step * race_pace, 0.0, 0.0, false, false, false, false, wall_step)
			_results_route[i] = kart.progress
			kart.progress = scored
			kart.finished = finished
	course_obstacles.animate((elapsed + _results_clock) * race_pace)
	if _time_trial:
		_update_trial_ghost(_results_clock)
	for i in cameras.size():
		update_camera(i, dt)

func _step_race(dt: float, wall_dt: float) -> void:
	var in_battle := battle.rules.get_mode() >= 0
	if in_battle and _battle_held >= 0.0:
		_step_battle_hold(dt, wall_dt)
		return
	var in_prix := _championship.get_race_index() >= 0
	elapsed += wall_dt
	if not in_battle and not _time_trial:
		_update_bot_catchup(wall_dt)
	if go_timer > 0:
		go_timer -= wall_dt
		if go_timer <= 0: ui.banner("")
	var loads := []
	loads.resize(karts.size())
	loads.fill(0.0)
	var driver_feedback := {}
	var rearward_items := PackedByteArray()
	rearward_items.resize(karts.size())
	var previous_positions := ItemField.capture_positions(karts)
	var previous_headings := PackedFloat32Array()
	var order := _race_order()
	var leader_progress := 0.0
	if not order.is_empty():
		var leader: Kart = karts[order[0]]
		leader_progress = minf(leader.progress, Kart.RACE_LAPS * leader.get_route_length())
	for rank in order.size():
		var kart: Kart = karts[order[rank]]
		kart.pickup_place = rank + 1
		kart.pickup_field_size = order.size()
		kart.pickup_gap = maxf(0.0, leader_progress - kart.progress)
		kart.pickup_elapsed = elapsed
	for kart in karts:
		previous_headings.append(kart.heading)
	for i in range(karts.size()):
		var kart = karts[i]
		if finish_times.has(i):
			if not in_battle and kart.finished:
				kart.step(dt, 0.0, 0.0, false, false, false, false, wall_dt)
			else:
				kart.animate_stopped(dt)
			continue
		if in_battle and kart.finished:
			kart.step_knockout(dt, wall_dt)
			continue
		var cmd:Array = [0,0,false,false,false]
		if networked and i == 1:
			cmd = lan.remote_controls()
			kart.handling = lan.remote_handling
		elif i < players: cmd = controls(i)
		var old_lap:int = kart.lap
		var old_progress: float = kart.progress
		loads[i] = cmd[0] if i<players else clampf(kart.speed/18.0,0.3,1)
		var was_tricking: bool = kart._trick_pose > 0.0
		var use_item := false
		if cmd.size() > 8 and cmd[8]:
			kart.item_trailed = false
		else:
			use_item = kart.update_item_input(cmd[3], cmd.size() > 7 and cmd[7])
		kart.step(dt,cmd[0],cmd[1],cmd[2],use_item,false,cmd.size() > 5 and cmd[5],wall_dt)
		if i < players and cmd.size() > 6:
			rearward_items[i] = int(use_item and cmd[6])
		if not was_tricking and kart._trick_pose > 0.0:
			_trick_feedback(i, kart.position)
		if _time_trial and (kart.lap != old_lap or kart.finished):
			var previous_split := 0.0 if _trial_splits.is_empty() else _trial_splits[-1]
			_trial_laps.append(elapsed - previous_split)
			_trial_splits.append(elapsed)
			ui.show_trial_split(_trial_ghost.split_delta(_trial_splits.size() - 1, elapsed))
		if i < players and (not networked or i == local_index):
			driver_feedback[i] = old_lap
		if kart.wall_impact >= 0.22:
			_contact_feedback(kart.position, kart.wall_impact)
		if kart.finished:
			finish_times[i] = elapsed if _time_trial or in_battle else _finish_crossing_time(kart, old_progress, wall_dt)
			kart.item_name = ""
			kart.reserve_item_name = ""
			kart.item_charges = 0
			kart.item_trailed = false
			kart.item_use_time = 0.0
			kart.item_roulette = 0.0
			kart.star_time = 0.0
			kart.lightning_time = 0.0
	Kart.resolve_contacts(karts, _contact_feedback, previous_positions)
	Kart.resolve_items(karts)
	course_obstacles.advance(elapsed * race_pace, karts, previous_positions)
	coin_field.advance(dt, karts, previous_positions)
	var remaining_items: Array[int] = []
	for i in karts.size():
		var kart = karts[i]
		if kart.finished or not kart.item_requested:
			continue
		# A defense pressed this tick can stop a projectile arriving this tick.
		if ItemRules.protects_on_release(kart.item_name, kart.item_charges):
			ItemRules.release(item_field, karts, i, _apply_item_hit)
		else:
			remaining_items.append(i)
	for i in karts.size():
		if karts[i].mushroom_used:
			item_field.dodge_leader_shell(i, dt)
	item_field.advance(dt, karts, previous_positions, previous_headings)
	for i in remaining_items:
		if not karts[i].finished and karts[i].item_requested:
			ItemRules.release(item_field, karts, i, _apply_item_hit, rearward_items[i] != 0, i < players)
	for i in karts.size():
		if not karts[i].finished and karts[i].plant_time > 0.0:
			ItemRules.advance_plant(karts, i, dt, _apply_item_hit)
	if in_battle:
		battle.step(dt, karts, previous_positions)
		audio.battle_clock(ceili(battle.rules.get_time_left() / race_pace))
	else:
		Kart.resolve_drafting(karts, dt)
	Kart.update_item_visuals(karts)
	if _time_trial:
		# The recorded run ends at the line, though the kart drives on through the finish.
		if elapsed <= float(finish_times.get(0, INF)):
			_trial_ghost.capture(elapsed, _trial_pose())
		_update_trial_ghost()
	for i in driver_feedback:
		_lap_feedback(i, driver_feedback[i], karts[i])
	for i in range(cameras.size()): update_camera(i,wall_dt)
	audio.drive(karts, _audio_listeners(), loads)
	# Results wait while a human driver's finish is still playing out on track, and a battle won by a knockout
	# holds first while the last kart's knockout beat plays out.
	var celebrating := not in_battle and _finish_held()
	if in_battle and battle.rules.is_complete():
		if _battle_held < 0.0:
			end_race()
	elif in_prix and _grand_prix_finished() and not celebrating:
		end_race()
	elif not in_battle and not in_prix and _humans_finished() and not celebrating:
		end_race()


## The hit that decides a battle starts the BATTLE_RESULTS_HOLD with the last kart's knockout clock, so results
## open on the tick that kart hides. No one drives the winner from here, and a Track Hound on it tucks away.
func _hold_battle_results() -> void:
	_battle_held = 0.0
	for kart in karts:
		if not kart.finished:
			kart.coasting = true
			kart.plant_time = 0.0


## A tick of the hold on a battle won by a knockout. The clock stays stopped and nothing scores: no one drives,
## uses an item or picks one up, and a shell still out pops harmlessly. The knocked-out karts play out their beat,
## the winner coasts on, and the cameras and engines follow, until results open after BATTLE_RESULTS_HOLD.
func _step_battle_hold(dt: float, wall_dt: float) -> void:
	var previous_positions := ItemField.capture_positions(karts)
	var previous_headings := PackedFloat32Array()
	for kart in karts:
		previous_headings.append(kart.heading)
	for kart in karts:
		if kart.knocked_out:
			kart.step_knockout(dt, wall_dt)
		elif kart.finished:
			kart.animate_stopped(dt)
		else:
			kart.step(dt, 0.0, 0.0, false, false, false, false, wall_dt)
			if kart.wall_impact >= 0.22:
				_contact_feedback(kart.position, kart.wall_impact)
	Kart.resolve_contacts(karts, _contact_feedback, previous_positions)
	item_field.advance(dt, karts, previous_positions, previous_headings)
	Kart.update_item_visuals(karts)
	for i in cameras.size():
		update_camera(i, wall_dt)
	var loads := []
	loads.resize(karts.size())
	loads.fill(0.0)
	audio.drive(karts, _audio_listeners(), loads)
	_battle_held += wall_dt
	if _battle_held >= BATTLE_RESULTS_HOLD:
		end_race()


func _update_bot_catchup(dt: float) -> void:
	var human_lead := -INF
	if elapsed > 2.0:
		for i in mini(players, karts.size()):
			var kart = karts[i]
			if not kart.finished and not kart._bot:
				human_lead = maxf(human_lead, kart.progress)
	for i in range(players, karts.size()):
		var kart = karts[i]
		kart.update_bot_catchup(human_lead - kart.progress, dt)


func _finish_crossing_time(kart, before: float, dt: float) -> float:
	var line: float = kart.get_route_length() * Kart.RACE_LAPS
	var traveled: float = kart.progress - before
	if traveled <= 0.0 or before >= line:
		return elapsed
	return elapsed - dt + dt * clampf((line - before) / traveled, 0.0, 1.0)

## A Grand Prix round ends once everyone has finished or the clock runs out. Offline it also ends,
## as in MK8D, once every player has finished: end_race places the CPUs still racing by progress.
func _grand_prix_finished() -> bool:
	if finish_times.size() == karts.size() or elapsed >= _grand_prix_deadline():
		return true
	return not networked and prix_ends_with_players and _humans_finished()

## True once every human driver has finished: each split-screen player, or both LAN drivers.
func _humans_finished() -> bool:
	for i in mini(players, karts.size()):
		if not finish_times.has(i):
			return false
	return true

## When a Grand Prix round closes on drivers still racing. Offline only the race time limit applies,
## since the round ends with the players; LAN also closes it a window after the first player finishes.
func _grand_prix_deadline() -> float:
	var limit := PRIX_RACE_LIMIT / race_pace
	if not networked:
		return limit
	var first: float = finish_times.get(0, INF)
	if players == 2:
		first = minf(first, finish_times.get(1, INF))
	return minf(limit, first + PRIX_FIRST_FINISH_WINDOW / race_pace)

func _on_item_field_blocked(id: int, kind: int, _owner: int, target: int, at: Vector3, role: int) -> void:
	_race_cue(Session.RaceCue.ITEM_BLOCKED, target, at, "", kind, id)
	if role == Kart.ItemCatalog.Role.BLAST:
		_on_item_detonated(ItemField.Kind.TIMED_BLAST, target, at)


func _on_item_field_hit(_id: int, kind: int, owner: int, target: int, at: Vector3) -> void:
	if kind == ItemField.Kind.TRAP:
		_apply_item_hit(owner, target, 0.70, 0.74, kind, at)
		return
	var heavy := kind in [ItemField.Kind.TIMED_BLAST, ItemField.Kind.LEADER_SEEKER]
	_apply_item_hit(owner, target, 1.45 if heavy else 0.95, 0.32 if heavy else 0.49, kind, at)

func _on_mushroom_contact(target: int, at: Vector3) -> void:
	ItemRules.apply_mushroom(karts[target])
	_race_cue(Session.RaceCue.ITEM_USED, target, at, "Turbo")

func _apply_item_hit(owner: int, target: int, duration: float, speed_scale: float,
		kind := -1, point := Vector3.INF) -> void:
	var kart = karts[target]
	if battle.rules.is_complete():
		# Once a battle is decided nothing more lands: a shell still out pops harmlessly on the winner.
		if kart.visible and not kart.finished:
			var blocked_at: Vector3 = point if point.is_finite() else kart.global_position
			item_field.show_impact(blocked_at, kind, true)
			_race_cue(Session.RaceCue.ITEM_IMPACT, target, blocked_at, "", -2)
		return
	var hit: bool = kart.receive_item_hit(duration, speed_scale, ItemRules.causes_spinout(kind),
		kind == ItemField.Kind.LEADER_SEEKER, kind == ItemField.Kind.TRAP)
	if hit or kart.item_guard > 0.0:
		var at: Vector3 = point if point.is_finite() else kart.global_position
		if hit and kind == ItemField.LIGHTNING_HIT:
			kart.lightning_time = Kart.LIGHTNING_DURATION
		else:
			item_field.show_impact(at, kind, not hit)
		_race_cue(Session.RaceCue.ITEM_IMPACT, target, at, "", kind if hit else -2)
	if hit and battle.rules.get_mode() >= 0:
		if _local_screen_for(owner) >= 0 or _local_screen_for(target) >= 0:
			audio.battle_hit(kart.global_position, true)
		if battle.register_hit(owner, target):
			kart.knock_out()
			if battle.rules.is_complete():
				_hold_battle_results()
		_show_battle_pennants()

## Pennant Survival flies each driver's remaining shields as pennants on their kart. Other battles fly none.
func _show_battle_pennants() -> void:
	for entry in battle.rules.get_standings():
		if entry.driver_id < karts.size():
			karts[entry.driver_id].set_pennants(entry.shields)

func _on_item_detonated(kind: int, owner: int, point: Vector3, effect_id := 0) -> void:
	_race_cue(Session.RaceCue.ITEM_DETONATED, owner, point, "", kind, effect_id)


func _contact_feedback(point: Vector3, strength: float) -> void:
	audio.contact(point, strength)
	if networked: lan.queue_contact(point, strength)


func _on_item_collected(item: String, slot: int) -> void:
	_race_cue(Session.RaceCue.ITEM_READY, slot, karts[slot].position, item)


func _on_item_activated(item: String, slot: int) -> void:
	_race_cue(Session.RaceCue.ITEM_USED, slot, karts[slot].position, item)


func _on_track_boosted(slot: int) -> void:
	# A guest's predicted kart crosses boost lanes too, but the host sends that cue.
	if state == "race" and not (networked and lan.is_client):
		_race_cue(Session.RaceCue.TRACK_BOOST, slot, karts[slot].position)


func _race_cue(cue: int, slot: int, point: Vector3, item := "", impact := -1, effect_id := 0) -> void:
	_play_race_cue(cue, slot, point, item, impact, effect_id)
	if networked:
		lan.send_race_cue(cue, slot, point, item, impact, effect_id)


func _play_race_cue(cue: int, slot: int, point: Vector3, item: String, impact: int, effect_id := 0) -> void:
	if state != "race" or slot >= karts.size():
		return
	var screen := _local_screen_for(slot)
	match cue:
		Session.RaceCue.ITEM_READY:
			_race_sparks.burst(point + Vector3.UP * 0.8, Kart.ItemCatalog.get_tint(item), 15)
			if screen >= 0:
				audio.item_ready(item, screen)
		Session.RaceCue.ITEM_USED:
			_race_sparks.burst(point + Vector3.UP * 0.56, Kart.ItemCatalog.get_tint(item), 8, 0.8)
			audio.item_used(item, point, screen >= 0)
			karts[slot].show_item_used(item)
		Session.RaceCue.ITEM_IMPACT:
			if impact == ItemField.LIGHTNING_HIT:
				var field := guest_item_field if networked and lan.is_client else item_field
				field.show_lightning(point)
				if screen >= 0:
					ui.flash_lightning(screen)
			elif networked and lan.is_client:
				# The host drew this burst in _apply_item_hit. The cue names the item that hit, or -2 for a block.
				guest_item_field.show_impact(point, maxi(impact, -1), impact == -2)
			if impact != ItemField.Kind.LEADER_SEEKER and impact != ItemField.Kind.TIMED_BLAST:
				audio.item_impact(impact, point, screen >= 0)
			# A strike spins each kart it shrinks.
			if impact >= 0 or impact == ItemField.LIGHTNING_HIT:
				karts[slot].play_hit_reaction(impact, point)
		Session.RaceCue.ITEM_DETONATED:
			var field := guest_item_field if networked and lan.is_client else item_field
			field.show_explosion(point, impact, effect_id)
			if impact != ItemField.Kind.RADIUS_SWEEP:
				audio.item_impact(impact, point, false)
		Session.RaceCue.ITEM_BLOCKED:
			var field := guest_item_field if networked and lan.is_client else item_field
			field.retire_effect_visual(effect_id)
			field.show_impact(point, impact, true)
			audio.item_impact(-2, point, screen >= 0)
		Session.RaceCue.TRACK_BOOST:
			audio.track_boost(slot, point, screen >= 0)
		Session.RaceCue.COIN:
			_race_sparks.burst(point, Color("#ffd268"), 8, 0.8)
			if screen >= 0:
				audio.cue(&"coin")


func _local_screen_for(slot: int) -> int:
	if networked:
		return 0 if slot == local_index else -1
	return slot if slot < players else -1


func _trick_feedback(slot: int, point: Vector3) -> void:
	_race_sparks.burst(point + Vector3.UP * 0.9, Color("#8fe8ed"), 13, 1.15)
	if _local_screen_for(slot) >= 0:
		audio.cue(&"trick")

func _play_lan_feedback(contacts: PackedVector4Array, recovered: bool) -> void:
	if not networked or not lan.is_client or state != "race": return
	if recovered: audio.cue(&"recover",0.7)
	for impact in contacts:
		audio.contact(Vector3(impact.x, impact.y, impact.z), impact.w)

func end_race():
	client_overlay = false
	state = "results"
	_results_clock = 0.0
	_results_route.clear()
	_battle_held = -1.0
	# The results cameras follow karts on autopilot, so the item boxes shrink away rather than sweep through them.
	if is_instance_valid(pads):
		pads.fade_for_results()
	audio.engine(0,false)
	audio.music_scene(&"results")
	if battle.rules.get_mode() >= 0:
		var standings := battle.rules.get_standings()
		if not standings.is_empty() and _local_screen_for(standings[0].driver_id) >= 0:
			audio.cue(&"battle_win")
		else:
			audio.cue(&"finish_field")
		_show_battle_results()
		return
	if _time_trial:
		audio.cue(&"finish")
		_show_trial_results()
		return
	var order := _race_order()
	var local_place := race_place(local_index if networked else 0)
	if not networked:
		for slot in players:
			local_place = mini(local_place, race_place(slot))
	audio.cue(&"finish_win" if local_place == 1 else (&"finish_podium" if local_place <= 3 else &"finish_field"))
	var rows: Array[Dictionary] = []
	for i in order:
		var row := _result_row(i, rows.size() + 1)
		if finish_times.has(i) and i < players and (not networked or i == local_index):
			var record_key := _record_key()
			var record_section := _race_record_section()
			var stored: Variant = records.get_value(record_section, record_key, INF)
			var best := INF
			if (stored is float or stored is int) and is_finite(stored) and stored > 0:
				best = float(stored)
			if finish_times[i] < best:
				records.set_value(record_section, record_key, finish_times[i])
				if not records_path.is_empty(): records.save(records_path)
				row.tag = "RECORD"
		rows.append(row)
	if _championship.get_race_index() >= 0:
		if _championship.has_result() or _championship.record_result(order):
			_show_championship_results(rows)
			return
	ui.show_results(rows)

## Seconds a driver still on course would take for the whole race at their pace so
## far, or INF before they have covered a lap.
func _projected_finish(driver: int) -> float:
	var kart = karts[driver]
	var length: float = kart.get_route_length()
	if elapsed <= 0.0 or length <= 0.0 or kart.progress < length:
		return INF
	return elapsed * Kart.RACE_LAPS * length / kart.progress

## One driver's line on the results board. Drivers still on course show a
## projected time, muted, or no time before they have covered a lap. Its character is
## the roster driver whose portrait the board shows.
func _result_row(driver: int, place: int) -> Dictionary:
	var finished := finish_times.has(driver)
	var time: float = float(finish_times[driver]) if finished else _projected_finish(driver)
	var screen := _local_screen_for(driver)
	return {"driver": driver, "place": place, "name": _driver_name(driver), "player": driver if driver < players else -1,
		"character": karts[driver].get_driver_model(),
		"screen": screen, "local": screen >= 0, "tint": karts[driver]._chassis_color, "muted": not finished,
		"value": Interface.format_race_time(time) if is_finite(time) else Interface.NO_TIME}

func _show_battle_results() -> void:
	var rows: Array[Dictionary] = []
	for entry in battle.rules.get_standings():
		var row := _result_row(entry.driver_id, entry.rank)
		row.value = str(entry.points)
		row.muted = false
		rows.append(row)
	ui.show_battle_results(rows, BattleRound.TITLES[battle.rules.get_mode()])

func _show_championship_results(round_rows: Array[Dictionary] = []) -> void:
	# The standings show one race view.
	if cameras.size() > 1:
		screens.get_child(1).hide()
	if cameras.size() > 2:
		screens.get_child(0).get_child(1).hide()
	var finishes := {}
	for row in round_rows:
		finishes[row.driver] = row
	var awards := {}
	for entry in _championship.get_round_awards():
		awards[entry.driver_id] = entry
	var entries: Array[Dictionary] = []
	for entry in _championship.get_standings():
		var driver: int = entry.driver_id
		var award: Dictionary = awards[driver]
		var row: Dictionary = finishes[driver] if finishes.has(driver) else _result_row(driver, award.rank)
		row.merge({"rank": entry.rank, "driver": row.name, "finish": row.value, "round_place": award.rank,
			"round_points": award.points, "points": entry.points}, true)
		entries.append(row)
	var round_number := _championship.get_race_index() + 1
	var lineup := _championship.get_lineup()
	var next_course: String = "" if _championship.is_complete() else campus.titles[lineup[round_number]]
	var tie_note := ""
	if next_course.is_empty() and entries.size() >= 2 and entries[0].points == entries[1].points:
		var standings := _championship.get_standings()
		tie_note = _grand_prix_tie_note(standings[0].driver_id, standings[1].driver_id)
	var cup: String = Interface.CUP_NAMES[Campus.cup_of(lineup[0])]
	ui.show_championship_results(entries, round_number, lineup.size(), next_course, tie_note, cup)

func _grand_prix_tie_note(leader: int, challenger: int) -> String:
	var finishes := _championship.get_round_results()
	for place in karts.size():
		var balance := 0
		for order in finishes:
			balance += int(order[place] == leader) - int(order[place] == challenger)
		if balance > 0:
			return "Tiebreak · most wins" if place == 0 else "Tiebreak · more finishes in place %d" % (place + 1)
	return "Tiebreak · better final-race finish"

func _trial_pose() -> Vector4:
	var kart = karts[0]
	return Vector4(kart.position.x, kart.position.y, kart.position.z, kart.heading)


func _trial_ghost_section() -> String:
	return _trial_record_section() + "_ghost_v1"


func _prepare_trial_ghost() -> void:
	_trial_ghost.begin(_trial_pose())
	_ghost_layout = hash([campus.route, campus.route_widths, campus.course_banks, campus.course_devices, campus.lane_boosts])
	var stored: Variant = records.get_value(_trial_record_section(), _record_key(), 0.0)
	if not (stored is float or stored is int):
		return
	_ghost_finish = float(stored)
	if not _trial_ghost.load_reference(records.get_value(_trial_ghost_section(), _record_key(), {}), _ghost_layout, _ghost_finish):
		return
	var kart = karts[0]
	_ghost_kart = Node3D.new()
	_ghost_kart.name = "Personal Best Ghost"
	_ghost_kart.scale = kart.scale
	var to_kart: Transform3D = kart.global_transform.affine_inverse()
	for branch: Node3D in [kart._shell, kart._wheel_rig]:
		for source: MeshInstance3D in branch.find_children("*", "MeshInstance3D", true, false):
			if source.mesh == null or not source.is_visible_in_tree():
				continue
			var part := MeshInstance3D.new()
			part.mesh = source.mesh
			part.material_override = TRIAL_GHOST_MATERIAL
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.transform = to_kart * source.global_transform
			_ghost_kart.add_child(part)
	_ghost_kart.hide()
	world.add_child(_ghost_kart)


func _update_trial_ghost(extra_time := 0.0) -> void:
	if not is_instance_valid(_ghost_kart):
		return
	var time := elapsed + extra_time
	var pose := _trial_ghost.pose_at(time)
	var point := Vector3(pose.x, pose.y, pose.z)
	var kart = karts[0]
	_ghost_kart.position = point
	_ghost_kart.rotation.y = pose.w
	_ghost_kart.visible = time <= _ghost_finish and point.distance_squared_to(kart.position) > 2.25


func _show_trial_results() -> void:
	var time: float = finish_times[0]
	var key := _record_key()
	var section := _trial_record_section()
	var previous: Variant = records.get_value(section, key, INF)
	var best := INF
	if (previous is float or previous is int) and is_finite(previous) and previous > 0:
		best = float(previous)
	var record := time < best
	if record:
		records.set_value(section, key, time)
		var replay := _trial_ghost.record(_ghost_layout, time, _trial_splits) if _trial_laps.size() == Kart.RACE_LAPS else {}
		records.set_value(_trial_ghost_section(), key, replay)
		if not records_path.is_empty():
			records.save(records_path)
	# The board lists the laps. The finish time, and the best to beat or the record tag,
	# show once, large beside it.
	var laps: Array[Dictionary] = []
	for index in _trial_laps.size():
		var row := {"name": "Lap %d" % (index + 1), "value": Interface.format_race_time(_trial_laps[index])}
		if index < _trial_splits.size():
			var delta := _trial_ghost.split_delta(index, _trial_splits[index])
			if is_finite(delta):
				row.detail = Interface.format_trial_delta(delta)
				row.tone = "" if Interface.is_trial_even(delta) else ("ahead" if delta < 0.0 else "behind")
		laps.append(row)
	ui.show_trial_results(laps, Interface.format_race_time(time), "" if record else Interface.format_race_time(best),
		record)

func restart():
	if networked and lan.is_client:
		return
	if battle.rules.get_mode() >= 0:
		start_battle(battle.rules.get_mode(), players)
		return
	if _time_trial:
		start_time_trial(course)
		return
	if _championship.replay():
		_start_grand_prix_round(players)
		return
	if networked:
		lan.start_race(course, [], [], selected_cc)
	start_race(course,players)

func host(index:int, grand_prix := false):
	course = index if Campus.is_course_selectable(index) else 0
	_host_grand_prix = grand_prix
	networked = true
	local_index = 0
	state = "network"
	var err:Error = lan.host_game()
	if err != OK:
		ui.show_network_error("Could not host: " + error_string(err))
		return
	var addresses := []
	for address in IP.get_local_addresses():
		# Skip loopback and self-assigned addresses that another computer cannot reach.
		if "." in address and not address.begins_with("127.") and not address.begins_with("169.254."):
			addresses.append(address)
	ui.show_network_status("Waiting for Player 2…\nOther computer: LAN › Join\nThis computer: %s"
		% (", ".join(addresses) if not addresses.is_empty() else "no network found"))

func join_lan(address:String):
	networked = true
	local_index = 1
	state = "network"
	ui.show_network_status("Connecting to " + address)
	lan.local_driver = _selected_drivers[0]
	lan.local_loadout = Vector2i(_selected_karts[0], _selected_paints[0])
	var err:Error = lan.join_game(address)
	if err != OK: ui.show_network_error("Could not join: " + error_string(err))

func connection_changed(connected:bool, message:String):
	if not networked: return
	if connected and lan.is_host:
		if _host_grand_prix:
			start_championship(course, 2)
		else:
			lan.start_race(course, [], [], selected_cc)
			start_race(course, 2)
	elif not connected:
		client_overlay = false
		var lineup := _championship.get_lineup()
		if not lineup.is_empty():
			course = lineup[0]
		_championship.reset()
		coin_field.clear()
		course_obstacles.clear()
		item_field.clear()
		guest_item_field.clear()
		audio.engine(0,false)
		audio.music_scene(&"menu")
		state = "network"
		ui.show_network_error(message)

func _apply_coin_state(available: PackedByteArray, counts: PackedByteArray) -> void:
	if not networked or not lan.is_client or counts.size() != karts.size():
		return
	coin_field.apply_availability(available)
	for i in karts.size():
		karts[i].coins = clampi(counts[i], 0, Kart.MAX_COINS)
	if not cameras.is_empty():
		refresh_hud()


func receive_snapshot(next:String, time:float, count:float, go:float, times:Dictionary, snapshots:Array):
	if not networked or not lan.is_client or state == "network" or snapshots.size()!=karts.size(): return
	var old := state
	var previous_count := ceili(countdown)
	state = next
	elapsed = time
	countdown = count
	if state == "grid" and ceili(countdown) < previous_count:
		audio.cue(&"countdown")
	go_timer = go
	finish_times = times
	rows = snapshots
	for i in range(rows.size()):
		var kart = karts[i]
		var row:Array = rows[i]
		var old_lap:int = kart.lap
		var was_finished:bool = kart.finished
		var predicted := i == local_index and _predicts(kart)
		if predicted:
			_correct_prediction(kart, row)
		else:
			kart.speed = row[2]
		kart.progress = row[3]
		kart.lap = row[4]
		kart.finished = row[5]
		kart.item_name = row[6]
		kart.lightning_time = clampf(row[22], 0.0, Kart.LIGHTNING_DURATION) if row.size() > 22 else 0.0
		kart.item_trailed = row.size() > 23 and row[23] == true
		# Stale host boosts and drifts would fight the guest's own driving, so a predicted kart keeps its own.
		kart.boost_time = maxf(kart.boost_time, row[7]) if predicted else row[7]
		if not predicted:
			kart.drifting = row[8]
			kart.drift_charge = row[11] if row.size() > 11 else 0.0
		kart.slipstream_target = row[9]
		kart.slipstream_time = row[10]
		kart.reserve_item_name = row[12] if row.size() > 12 else ""
		if row.size() > 14:
			kart.item_charges = row[13]
			var status: Vector4 = row[14]
			if state == "race" and status.z > 0.0 and kart.item_stagger <= 0.0 and kart.lightning_time <= 0.0:
				guest_item_field.show_stagger(row[0])
			kart.item_guard = status.x
			kart.item_obscured = status.y
			kart.item_stagger = status.z
			kart.item_hop = status.w
		if row.size() > 15:
			kart.apply_contact_snapshot(row[15])
		if row.size() > 16 and not predicted:
			var airborne: Vector3 = row[16]
			if state == "race" and kart._trick_pose <= 0.0 and airborne.z > 0.0:
				_trick_feedback(i, row[0])
			kart.apply_airborne_snapshot(airborne)
		kart.draft_target = row[17] if row.size() > 17 else -1
		kart.draft_charge = row[19] if row.size() > 19 else 0.0
		kart.launch_bog_time = row[20] if row.size() > 20 else 0.0
		kart.apply_item_timers_snapshot(row[21] if row.size() > 21 else Vector4.ZERO)
		kart.apply_spinout_snapshot(kart.item_stagger, row[18] if row.size() > 18 else 0.0)
		if i == local_index and not was_finished and state == "race":
			_lap_feedback(0, old_lap, kart)
	if state!=old and state!="results":
		audio.music_scene(_race_music_scene())
		if old=="grid" and state=="race": audio.cue(&"go")
		if state=="race" and not client_overlay: audio.drive(karts,[local_index])
	if old != "results" and state=="results":
		end_race()
	elif state != "results":
		ui.banner("HOST PAUSED" if state=="paused" else (str(ceili(count)) if state=="grid" else ("GO!" if go>0 else "")))
		if state=="paused": audio.engine(0,false)
		refresh_hud()

func _predicts(kart) -> bool:
	return state == "race" and not client_overlay and not kart.finished and kart.item_autopilot <= 0.0


## Steps the guest's own kart from its local controls, as the host will, so steering answers at once.
## shortcut: the guest's kart does not bump other karts until the host's correction arrives; predict
## kart contacts too if bumps feel soft on the guest.
func _predict_local(kart, cmd: Array, dt: float) -> void:
	if cmd.size() < 6:
		return
	# The host scores laps, items and coins; the guest only predicts where its kart goes.
	var scored := [kart.lap, kart.finished, kart.item_name, kart.reserve_item_name, kart.item_charges,
		kart.coins, kart.item_use_time]
	var was_tricking: bool = kart._trick_pose > 0.0
	var steps := ceili(race_pace)
	var wall_step: float = dt / steps
	# Item boxes are the host's to grant.
	var pickups: bool = kart.pickups_enabled
	kart.pickups_enabled = false
	for pass_index in steps:
		kart.step(wall_step * race_pace, cmd[0], cmd[1], cmd[2], false, false, cmd[5] and pass_index == 0, wall_step)
	kart.pickups_enabled = pickups
	kart.lap = scored[0]
	kart.finished = scored[1]
	kart.item_name = scored[2]
	kart.reserve_item_name = scored[3]
	kart.item_charges = scored[4]
	kart.coins = scored[5]
	kart.item_use_time = scored[6]
	if not was_tricking and kart._trick_pose > 0.0:
		_trick_feedback(local_index, kart.position)
	var ease := 1.0 - exp(-PREDICTION_EASE * dt)
	kart.position += _prediction_offset * ease
	kart.heading += _prediction_turn * ease
	kart.rotation.y = kart.heading
	_prediction_offset *= 1.0 - ease
	_prediction_turn *= 1.0 - ease
	_prediction_history.append([Time.get_ticks_msec(), kart.position, kart.heading, kart.speed])
	if _prediction_history.size() > 180:
		_prediction_history.pop_front()


## Compares a host snapshot with where the guest predicted its kart one round trip ago,
## and queues the difference for _predict_local to ease out.
func _correct_prediction(kart, row: Array) -> void:
	var host_position: Vector3 = row[0]
	if _prediction_history.is_empty():
		kart.position = host_position
		kart.heading = row[1]
		kart.speed = row[2]
		return
	var then := Time.get_ticks_msec() - lan.round_trip_ms() - PREDICTION_HOST_FRAME_MS
	var sample: Array = _prediction_history[0]
	for entry: Array in _prediction_history:
		if entry[0] > then:
			break
		sample = entry
	var error: Vector3 = host_position - sample[1]
	error.y = 0.0
	if error.length() > PREDICTION_SNAP_DISTANCE:
		# A recovery or a big hit: jump to the host rather than slide across the course.
		kart.position = host_position
		kart.heading = row[1]
		kart.rotation.y = kart.heading
		kart.speed = row[2]
		_prediction_history.clear()
		_prediction_offset = Vector3.ZERO
		_prediction_turn = 0.0
		return
	var turn := angle_difference(sample[2], row[1])
	var speed_error: float = row[2] - sample[3]
	# Shift the history too, so the next snapshot measures only what is still wrong.
	for entry: Array in _prediction_history:
		entry[1] += error
		entry[2] += turn
		entry[3] += speed_error
	_prediction_offset += error
	_prediction_turn += turn
	kart.speed += speed_error


func _race_music_scene() -> StringName:
	return &"final_lap" if state == "race" and _final_lap_announced else StringName(state)


func _lap_feedback(screen: int, old_lap: int, kart) -> void:
	if kart.finished:
		_start_finish_view(screen, local_index if networked else screen)
	elif old_lap < kart.lap:
		if kart.lap == Kart.RACE_LAPS:
			ui.announce(screen, Interface.Announcement.FINAL_LAP)
			if not _final_lap_announced:
				_final_lap_announced = true
				audio.cue(&"final_lap")
				audio.music_scene(&"final_lap")
		else:
			# The lap counter pulses on the HUD, so a new lap only needs its chime.
			audio.cue(&"lap")


## A local driver (race slot `_slot`, shown on view `screen`) just crossed the line.
## This runs once, at the start of their FINISH_HOLD: the HUD slams FINISH! and the
## place numeral moves to centre while the kart drives on under autopilot, then the
## results follow. The MK-style finish camera and the driver's reaction start here,
## in _act_finish().
func _start_finish_view(screen: int, _slot: int) -> void:
	ui.announce(screen, Interface.Announcement.FINISH)
	_act_finish(screen, _slot)


## The view swings round to the front of the kart and the driver acts out their place.
## A time trial cheers a new personal best, which the HUD names after FINISH!, and waves
## otherwise. Battles act nothing out.
func _act_finish(screen: int, slot: int) -> void:
	if battle.rules.get_mode() >= 0 or screen >= cameras.size() or slot >= karts.size():
		return
	presentation.finish_view(cameras[screen])
	var place := race_place(slot)
	if _time_trial:
		# The record still holds the previous best until the results save this run.
		var stored: Variant = records.get_value(_trial_record_section(), _record_key(), INF)
		var best := float(stored) if (stored is float or stored is int) and is_finite(stored) and stored > 0 else INF
		place = 1 if float(finish_times.get(slot, INF)) < best else 4
		if place == 1:
			ui.announce(screen, Interface.Announcement.RECORD)
	karts[slot].play_finish_reaction(place, karts.size())
