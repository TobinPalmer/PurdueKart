extends SceneTree
## Integration smoke test: both local views, inputs, race clock, pause, results and replay.
const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const ResultsBoard := preload("res://ui/results_board.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")

var game
var failures := 0
func check(ok:bool, message:String):
	if not ok:
		push_error(message)
		failures += 1

func _initialize():
	call_deferred("run")

func check_interior_routes(track: int) -> void:
	var room_lengths := {}
	var route: PackedVector3Array = game.campus.route
	for i in route.size():
		var a := route[i]
		var b := route[(i + 1) % route.size()]
		var room := InteriorRoutes.room_at(track, a.lerp(b, 0.5) / CourseRoute.WORLD_SCALE)
		room_lengths[room] = room_lengths.get(room, 0.0) + a.distance_to(b)
	var expected := {InteriorRoutes.Room.WALC: 45.0} if track == 0 else (
		{InteriorRoutes.Room.STEWART: 75.0, InteriorRoutes.Room.UNION: 55.0} if track == 1 else {})
	if track >= Campus.FEATURED_COURSE_START:
		var featured_room := track - Campus.FEATURED_COURSE_START + InteriorRoutes.Room.WALC
		expected = {featured_room: 100.0 if track >= 8 else [45.0, 75.0, 55.0][featured_room - InteriorRoutes.Room.WALC]}
		var sample: int = game.campus.dynamic_sample
		check(sample >= 0 and sample < route.size() - 1, "Bind the timed boost to a valid route segment")
		if sample >= 0 and sample < route.size() - 1:
			var pad := route[sample].lerp(route[sample + 1], 0.5) / CourseRoute.WORLD_SCALE
			check(InteriorRoutes.room_at(track, pad) == featured_room, "Put the timed boost inside the featured building")
		var obstacles = game.course_obstacles
		check(obstacles._lane_glows.size() == 2 and obstacles._active_lane == 0, "Both timed lanes reset on a fresh grid")
		obstacles.animate(obstacles.LANE_PHASE_DURATION)
		check(obstacles._active_lane == 1, "Switch the active lane on the race clock")
		obstacles.animate(0.0)
	for id: String in InteriorRoutes.LANDMARKS:
		var room: InteriorRoutes.Room = InteriorRoutes.LANDMARKS[id]
		var mounted: bool = game.campus._race_shells.has(room)
		check(mounted or not InteriorRoutes.active(track, room), "Load the landmark shell of every room the course runs through")
		check(mounted == game.campus._exports.shows_landmark(id, track), "Load only the landmark shells the course shows")
	for room in expected:
		check(room_lengths.get(room, 0.0) >= expected[room], "Retain a substantial indoor race line")
	for room in game.campus._race_shells:
		var shell: MeshInstance3D = game.campus._race_shells[room][0]
		var material := shell.get_surface_override_material(0) as ShaderMaterial
		var cutout: Vector4 = material.get_shader_parameter("race_cut_min")
		check((cutout.w > 0) == expected.has(room), "Open the corresponding shell only on its campus course")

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

func check_race_camera() -> void:
	var kart := game.karts[0] as Node3D
	var camera: Camera3D = game.cameras[0]
	var other_view: Transform3D = game.cameras[1].transform
	var saved_position := kart.position
	var saved_heading: float = game.karts[0].heading
	var center: Vector3 = game.campus.route[1]
	var along: Vector3 = center.direction_to(game.campus.route[2])
	var across := Vector3(along.z, 0.0, -along.x).normalized()
	kart.position = center + Vector3.UP * 0.04
	game.karts[0].heading = atan2(across.x, across.z)
	var rail: float = game.campus.route_widths[1]
	game.update_camera(0, 1.0)
	var offset := (camera.position - center).dot(across)
	check(offset < -0.5 and offset > -rail, "Chase camera stays inside the track corridor above the rail")
	key(KEY_C, true)
	game.update_camera(0, 1.0 / 60.0)
	offset = (camera.position - center).dot(across)
	check(offset > 0.5 and offset < rail and camera.global_basis.z.dot(across) > 0.0,
		"Holding C looks behind the kart and respects the opposite rail")
	key(KEY_C, false)
	game.update_camera(0, 1.0 / 60.0)
	check((camera.position - center).dot(across) < 0.0 and game.cameras[1].transform == other_view,
		"Releasing C immediately restores the chase view without changing the second view")
	kart.position = saved_position
	game.karts[0].heading = saved_heading
	game.update_camera(0, 1.0)

## Start on Player 2's pad pauses in Player 2's view, and Escape in the view of Player 1, the driver
## without a pad.
func check_split_pause() -> void:
	var seated: Array = game.driver_pads.duplicate()
	game.driver_pads[0] = -1
	game.driver_pads[1] = 7
	var start := InputEventJoypadButton.new()
	start.device = 7
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	game._input(start)
	check(game.state == "paused" and game.ui._modal_view == Rect2(0.0, 0.5, 1.0, 0.5),
		"Start on Player 2's pad pauses in Player 2's view")
	game.ui.resume_requested.emit()
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	game._input(escape)
	check(game.state == "paused" and game.ui._modal_view == Rect2(0.0, 0.0, 1.0, 0.5),
		"Escape pauses in the view of Player 1, the driver without a pad")
	game.ui.resume_requested.emit()
	game.driver_pads[0] = seated[0]
	game.driver_pads[1] = seated[1]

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
	first.drift_charge = first.FULL_DRIFT_CHARGE
	key(KEY_SPACE, false)
	key(KEY_D, false)
	key(KEY_W, false)

	first.item_name = "Turbo"
	second.item_name = "Turbo"
	second.reserve_item_name = "Bank Trio"
	game.refresh_hud()
	var second_item: RaceHud.ItemRing = game.ui._hud[1].item
	var second_reserve: RaceHud.ItemRing = game.ui._hud[1].reserve
	var reserve_texture: Texture2D = second_reserve.texture
	check(game.ui._hud[0].reserve.texture == null and second_reserve.tooltip_text.begins_with("Triple Green Shells")
		and reserve_texture != null and second_reserve.charges == 3,
		"Split-screen shows the reserve icon and charges only for the driver holding it")
	key(KEY_ENTER, true)
	game._physics_process(1.0 / 60.0)
	game.refresh_hud()
	check(first.drift_charge == 0.0 and first.boost_time > 0.0,
		"Releasing a charged drift boosts the first kart")
	check(second.boost_time > 0.0 and second.item_name == "Bank Trio" and first.item_name == "Turbo"
		and second_item.tooltip_text.begins_with("Triple Green Shells") and second_item.texture == reserve_texture
		and second_item.charges == 3 and second_reserve.texture == null and second_reserve.item.is_empty(),
		"Enter uses only the second player's item and moves the reserve icon and charges forward")
	key(KEY_ENTER, false)
	game._physics_process(1.0 / 60.0)
	key(KEY_SLASH, true)
	key(KEY_ENTER, true)
	game._physics_process(1.0 / 60.0)
	check(second.item_trailed and second.item_charges == 3 and game.item_field.presentation_snapshot().is_empty(),
		"Holding Use Item trails P2's projectiles without firing")
	key(KEY_ENTER, false)
	game._physics_process(1.0 / 60.0)
	var projectiles: PackedVector4Array = game.item_field.presentation_snapshot()
	check(projectiles.size() == 2 and second.item_charges == 2
		and cos(angle_difference(second.heading, projectiles[1].y)) < -0.99
		and game._rear_views[1] and not game._rear_views[0],
		"Releasing Use Item while looking behind launches P2's projectile rearward")
	key(KEY_SLASH, false)
	for index in range(2, game.karts.size()):
		game.karts[index]._bot = true

func check_bodywork() -> void:
	var models := {}
	for kart in game.karts:
		var body: Node3D = kart._shell.get_node("Bodywork")
		var mesh := body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		models[mesh.mesh] = true
		var paint: StandardMaterial3D
		for surface in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(surface).resource_name.begins_with("KartPaint"):
				paint = mesh.get_surface_override_material(surface)
		check(paint != null and paint.albedo_color == game.PAINT[kart._grid],
			"Imported bodywork retains the kart's configured paint")
	check(models.size() == 6, "The twelve grid karts use all six body models")


func check_held_item() -> void:
	var kart = game.karts[0]
	kart.store_item("Turbo")
	kart.store_item("Safety Flag")
	kart._update_held_item()
	var carried: Node3D = kart._held_item
	check(carried != null and not carried.visible and carried.get_parent() == kart._carry_socket,
		"A new item stays out of the driver's hand while the HUD reel rolls")
	if carried != null:
		carried._process(RaceHud.ItemRing.SPIN_TIME)
		kart._update_held_item()
	check(carried != null and carried.visible, "The first item is visible at the driver's hand once the reel lands")
	if carried != null:
		var original_model: Node3D = carried._model
		kart.consume_item()
		kart._update_held_item()
		check(kart.item_name == "Safety Flag" and carried.visible and carried._model != original_model,
			"The held prop switches to the reserve item after using the active item")
		kart.consume_item()
		kart._update_held_item()
		check(not carried.visible, "An empty inventory hides the held prop")
		kart.store_item("Bank Trio")
		kart._update_held_item()
		kart.use_item_charge()
		kart._update_held_item()
		check(carried.visible and carried._model.get_child_count() == 2,
			"Using a charge mid-reel snaps the remaining charges into view")
		kart.consume_item()
		kart._update_held_item()


## A finished Grand Prix driver watches from the menu kit's guide bar: the keys that switch
## drivers and the driver being followed on the left, the key that moves on at the right,
## with the coins, place and map lifted clear of the bar.
func check_spectator_bar(screen: int, label: String, advance_key: Key, cycle: PackedStringArray,
		prefix: String) -> void:
	var fields: Dictionary = game.ui._hud[screen]
	var view: Dictionary = fields.get("spectator", {})
	var bar: Control = view.get("bar")
	var cue: Control = view.get("cue")
	check(bar != null and cue != null, "P%d spectates from a guide bar with a driver cue" % (screen + 1))
	if bar == null or cue == null:
		return
	var pad: bool = game._using_pad[screen]
	check(bar.name == "SpectatorBar%d" % (screen + 1) and bar.extra_label == label and bar.extra_key == advance_key
		and bar.extra_button == JOY_BUTTON_A and not bar.back_enabled and not bar.accept_enabled
		and not bar.handles_input and bar.title.is_empty() and bar.uses_pad == pad,
		"P%d's spectator bar offers only %s on %s or A (got \"%s\")"
			% [screen + 1, label, OS.get_keycode_string(advance_key), bar.extra_label])
	check(cue.keys == cycle and cue.text.begins_with(prefix) and cue.pad == pad
		and ResultsBoard.SpectatorCue.TEXT_PIXELS >= 18 and bar.inset_left >= cue.plate_end(),
		"P%d's spectator cue shows %s and the followed driver before the bar's checkers (got %s, \"%s\")"
			% [screen + 1, "/".join(cycle), "/".join(cue.keys), cue.text])
	var strip: Control = fields.strip
	var place: Control = fields.place
	var minimap: Control = fields.minimap
	var top: float = bar.position.y
	check(strip.get_rect().end.y <= top and place.get_rect().end.y <= top
		and minimap.get_rect().end.y <= place.position.y + place.size.y * 0.12,
		"P%d's coins and place sit above the spectator bar, and the map above the place" % (screen + 1))
	check(not has_label_text(game.ui._content, "SPECTATING") and not has_label_text(game.ui._content, "YOUR FINISH"),
		"Spectating shows no SPECTATING or YOUR FINISH captions")

func has_label_text(node: Node, needle: String) -> bool:
	if node is Label and (node as Label).text.contains(needle):
		return true
	for child in node.get_children():
		if has_label_text(child, needle):
			return true
	return false

## LAN drivers still follow the race after their own finish; tests/grand_prix_lan.gd plays that
## over sockets. This runs main.gd as the LAN host's single view without them, on the cup's last
## round: the other player comes first while still racing, the round's clock shows only for its
## last seconds, and a pad's A opens the results.
func check_lan_spectator() -> void:
	check(game.state == "grid" and game._championship.get_race_index() + 1 == game._championship.get_lineup().size(),
		"The second grid is the cup's final round")
	game.networked = true
	game.players = 2
	var pads: Array[int] = [9]
	game._assign_pads(pads)
	game.state = "race"
	game.finish_times = {0: 91.0}
	game.elapsed = 100.0
	# The guest is still racing, behind the leading CPU.
	game.karts[1].progress = 40.0
	game.karts[2].progress = 60.0
	game.refresh_hud()
	check(game._spectator_targets[0] == 1, "A finished LAN driver follows the other player while they race")
	check_spectator_bar(0, "Results", KEY_ENTER, PackedStringArray(["Left", "Right"]), "P2 · ")
	var clock = game.ui._hud[0].time
	check(not clock.visible, "A LAN round's clock stays hidden while %.0f s remain" % (game._grand_prix_deadline() - game.elapsed))
	game.elapsed = game._grand_prix_deadline() - 8.0
	game.refresh_hud()
	check(clock.visible and clock.warning, "A LAN round's clock shows in warning red for its last %d s" % game.PRIX_CLOCK_TIME)
	game.ui.spectator_cycle_requested.emit(0, 1)
	var target: int = game._spectator_targets[0]
	check(target == 2 and game.ui._minimaps[0].local_index == target
		and game.cameras[0].is_position_in_frustum(game.karts[target].position + Vector3.UP),
		"Changing the followed kart switches the camera and minimap together")
	var cue_text: String = game.ui._hud[0].spectator.cue.text
	check(cue_text == game._driver_name(target), "The spectator cue names the newly followed CPU by name alone (got \"%s\")" % cue_text)
	var press := InputEventJoypadButton.new()
	press.device = 9
	press.button_index = JOY_BUTTON_A
	press.pressed = true
	game._input(press)
	check(game.state == "results" and game._championship.is_complete(),
		"A pad's A on the final round's guide bar opens the final results")
	game.networked = false
	game.players = 1
	pads.clear()
	game._assign_pads(pads)

func check_start_lights_countdown() -> void:
	# The gantry follows the countdown: one more red column per count, then green at GO.
	var seen := []
	for i in range(185):
		game._update_start_lights()
		if seen.is_empty() or seen[-1] != game.campus.start_light_stage:
			seen.append(game.campus.start_light_stage)
		game._physics_process(1.0 / 60)
	game._update_start_lights()
	if seen[-1] != game.campus.start_light_stage:
		seen.append(game.campus.start_light_stage)
	check(seen == [1, 2, 3, 4] and game.state == "race",
		"Start lights count up red with 3-2-1 and turn green at GO (saw %s)" % [seen])

## The highest point of node's visible meshes on camera's screen, in view pixels.
func screen_top(camera: Camera3D, node: Node3D) -> float:
	var top := INF
	var visuals: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		visuals.append(node)
	for visual: Node in visuals:
		var instance := visual as MeshInstance3D
		if not instance.is_visible_in_tree() or instance.mesh == null:
			continue
		var points := PackedVector3Array()
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				points.append_array(arrays[Mesh.ARRAY_VERTEX])
		if points.is_empty():
			var box := instance.get_aabb()
			for corner in 8:
				points.append(box.get_endpoint(corner))
		for point in points:
			var world := instance.global_transform * point
			if not camera.is_position_behind(world):
				top = minf(top, camera.unproject_position(world).y)
	return top

## Like MK8D's numbers, which sit above the kart, the countdown keeps the chase camera's
## driver in view: a digit at the top of its pop and GO! at the end of its zoom stay big,
## centred and inside the view, and end above the tallest driver's helmet on the grid.
## The camera keeps its framing top to bottom whatever the window's shape, so the countdown
## is measured on a 16:9 view, the tightest case: wider views keep the HUD's height and
## taller ones give it more room.
func check_count_clears_heads(label: String) -> void:
	var height: float = game.ui.SIZE.y / game.cameras.size()
	for screen in game.cameras.size():
		var camera: Camera3D = game.cameras[screen]
		var view := camera.get_viewport().get_visible_rect().size
		var banner: RaceHud.RaceBanner = game.ui._hud[screen].banner
		var shown := banner.size
		banner.size = Vector2(shown.x, height)
		var digit := banner.count_bounds("3")
		var go := banner.count_bounds("GO!")
		banner.size = shown
		var reach := maxf(digit.end.y, go.end.y) / height
		var kart = game.karts[game._view_kart(screen)]
		var original: int = kart.get_driver_model()
		var highest := INF
		var tallest := -1
		for model in DriverRoster.TOTAL:
			kart.set_driver_model(model)
			game.update_camera(screen, 1.0)
			var top := screen_top(camera, kart._helmet) / view.y
			if top < highest:
				highest = top
				tallest = model
		kart.set_driver_model(original)
		game.update_camera(screen, 1.0)
		check(banner.size.y > 0.0 and minf(digit.position.y, go.position.y) >= 0.0 and digit.size.y >= height * 0.3
			and absf(digit.get_center().x - banner.size.x * 0.5) < 1.0 and reach < highest,
			"%s view %d keeps the countdown big and above every driver's head (count %.3f to %.3f, helmet %d from %.3f)"
			% [label, screen, minf(digit.position.y, go.position.y) / height, reach, tallest, highest])

func check_brake_drift_controls() -> void:
	game.start_race(0, 1)
	var pads: Array[int] = [9]
	game._assign_pads(pads)
	check(game.ui._hud[0].item.control == "X", "Assigning a controller shows its item button")
	key(KEY_UP, true)
	check(game.ui._hud[0].item.control == "U", "Solo arrow keys restore the keyboard item prompt")
	key(KEY_RIGHT, true)
	var grip: Array = game.controls(0)
	check(grip[0] == 1.0 and grip[1] == -1.0 and not grip[2],
		"Solo arrows accelerate and steer under grip")
	key(KEY_DOWN, true)
	var slide: Array = game.controls(0)
	check(slide[0] > 0.0 and slide[0] < 1.0 and slide[2],
		"Braking while accelerating and steering requests a slide")
	key(KEY_RIGHT, false)
	check(game.controls(0)[2], "Holding the brake keeps the slide requested through neutral steer")
	key(KEY_UP, false)
	var brake: Array = game.controls(0)
	check(brake[0] == -1.0 and not brake[2], "Brake alone slows the kart without requesting a slide")
	key(KEY_DOWN, false)
	var rear := InputEventJoypadButton.new()
	rear.button_index = JOY_BUTTON_LEFT_SHOULDER
	rear.device = pads[0]
	rear.pressed = true
	game._track_driver_input(rear)
	check(game.ui._hud[0].item.control == "X", "Controller rear view restores the controller item prompt")
	key(KEY_C, true)
	check(game.ui._hud[0].item.control == "U", "Keyboard rear view restores the keyboard item prompt")
	key(KEY_C, false)
	game.open_menu()

## Drives the first driver through the first box of the first station between two pickup frames. The test never
## lets the tree tick, so it steps the pickups itself.
func drive_through_first_box() -> void:
	var row: Node3D = game.pads._rows[0]
	var lateral: float = game.pads._box_lateral[game.pads._row_first[0]]
	for side: float in [-2.0, 2.0]:
		game.karts[0].global_position = row.global_transform * Vector3(lateral, 0.5, side)
		game.pads._process(0.05)

## Behind the results board every kart drives on autopilot with a camera following, so the item boxes shrink away
## within 0.2 s of the results opening, and a kart that drives through a row there breaks nothing.
func check_results_hide_boxes() -> void:
	var first: int = game.pads._row_first[0]
	game.pads.set_box_state(0, 0, -1.0)
	drive_through_first_box()
	var shrinking := true
	for box: Node3D in game.pads._boxes:
		shrinking = shrinking and (not box.is_visible_in_tree() or box.basis.get_scale().x <= 0.6)
	check(game.pads._broken_at[first] < 0.0, "A kart driving through a box row behind the results board breaks no box")
	check(shrinking, "Item boxes shrink as the results open")
	game.pads._process(0.11)
	var hidden := true
	for box: Node3D in game.pads._boxes:
		hidden = hidden and not box.is_visible_in_tree()
	check(hidden, "No item box is left in any results view 0.2 s after the results open")

## A restart brings every box back whole, and the same drive through a row breaks a box again.
func check_boxes_restored() -> void:
	var shown: bool = game.pads._results_age < 0.0
	for box: Node3D in game.pads._boxes:
		shown = shown and box.is_visible_in_tree() and box.basis.get_scale().x > 0.99
	check(shown, "A restart brings back every item box at full size")
	drive_through_first_box()
	check(game.pads._broken_at[game.pads._row_first[0]] >= 0.0, "Driving through a box during a race still breaks it")

func run():
	var original_frame_limit := Engine.max_fps
	Engine.max_fps = 0
	game = load("res://main.tscn").instantiate()
	var record_path := "user://race_flow_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var graphics_path := record_path.get_basename() + "_graphics.cfg"
	var handling_path := record_path.get_basename() + "_handling.cfg"
	var saved := ConfigFile.new()
	saved.set_value("best_time", "0", "invalid")
	saved.set_value("best_time", "1", 1.0)
	check(saved.save(record_path) == OK, "Create isolated course records")
	game.records_path = record_path
	game.drivers_path = ""
	game.graphics_path = graphics_path
	game.handling_path = handling_path
	root.add_child(game)
	await process_frame
	check(game.state == "menu","Initial menu")
	game.ui._show_courses("vs")
	await create_timer(0.6).timeout
	var listed := []
	var bar_top: float = game.ui._menu_bar.get_global_rect().position.y
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	var cards_fit := true
	for cup in game.ui.CUP_NAMES.size():
		game.ui._show_cup(cup, false)
		for course in game.campus.titles.size():
			var card := game.ui._content.find_child("Course%d" % course, true, false) as Control
			if card:
				listed.append(course)
				var bounds := card.get_global_rect()
				cards_fit = cards_fit and screen.encloses(bounds) and bounds.end.y <= bar_top
	listed.sort()
	check(game.campus.titles.size() == 14 and listed == [0, 1, 5, 6, 7, 8, 9, 10, 11, 12, 13], "Retired courses never appear in the course selector")
	check(Campus.prix_lineup(6, game.campus.titles.size()) == [6, 7, 5], "Indoor Cup starts on the selected course")
	check(Campus.prix_lineup(4, game.campus.titles.size()).is_empty(), "A retired course cannot open a Grand Prix")
	check(Campus.prix_lineup(10, 14) == [10, 8, 9] and Campus.prix_lineup(12, 14) == [12, 13, 11],
		"Each venue cup rotates its own three courses")
	check(cards_fit, "Course cards fit on screen above the guide bar")
	game.ui._menu_go("title")
	await create_timer(0.6).timeout
	var quality := preload("res://presentation.gd").Quality
	var pixel_preset := quality.KYLE
	check(game.graphics_quality == pixel_preset and game.ui._graphics_quality == pixel_preset,
		"Fresh graphics settings default to Kyle's Computer Mode")
	game.ui._show_graphics(false)
	game.ui._choose_graphics(quality.BALANCED)
	game.ui._choose_graphics(pixel_preset)
	var preview: SubViewport = game.cameras[0].get_viewport()
	var output := preview.get_parent() as SubViewportContainer
	var pixel_settings := ConfigFile.new()
	check(game.graphics_quality == pixel_preset and game.ui._graphics_quality == pixel_preset
		and pixel_settings.load(graphics_path) == OK and pixel_settings.get_value("graphics", "quality") == pixel_preset,
		"Kyle's Computer Mode applies live and saves its preset ID")
	check(output.stretch_shrink >= 2 and output.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and preview.scaling_3d_scale == 1.0 and preview.msaa_3d == Viewport.MSAA_DISABLED
		and not game.presentation._sun.shadow_enabled and not game.race_world.environment.glow_enabled,
		"Kyle's Computer Mode renders fewer pixels with nearest sampling and lighter lighting")
	game.ui._choose_graphics(1)
	check(output.stretch_shrink == 1 and output.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE,
		"Leaving Kyle's Computer Mode restores normal viewport output")
	game.ui._choose_graphics(3)
	check(game.graphics_quality == 3 and game.ui._graphics_quality == 3, "Ultra applies live from the graphics dialog")
	game.ui._choose_graphics_feature("distance_haze", false)
	check(not game.race_world.environment.fog_enabled and game.ui._graphics_custom,
		"Turning off distance haze updates the active environment and marks the preset custom")
	var graphics := ConfigFile.new()
	check(graphics.load(graphics_path) == OK and graphics.get_value("graphics", "quality", -1) == 3,
		"Graphics preset persists independently of race records")
	check(graphics.get_value("graphics", "features", {}) == {"distance_haze": false},
		"An individual graphics switch persists as a preset override")
	game.ui._close_graphics()
	game.ui._show_handling(false)
	game.ui._adjust_handling(0, -0.1)
	game.ui._adjust_handling(1, 0.1)
	game.ui._adjust_handling(2, 0.1)
	game.ui._close_handling()
	var handling := ConfigFile.new()
	var expected := Vector3(0.9, 1.1, 1.1)
	check(handling.load(handling_path) == OK and handling.get_value("handling", "scales").is_equal_approx(expected),
		"Handling adjustments persist independently of graphics and records")
	check_brake_drift_controls()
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
		if not Campus.is_course_selectable(track):
			continue
		game.ui.start_requested.emit(track,2)
		check_interior_routes(track)
		check(Engine.max_fps == 60, "Split-screen caps rendering at 60 FPS")
		if track == 0:
			check_controllers()
			check_bodywork()
			check_held_item()
			check(game.karts[0].handling.is_equal_approx(expected) and game.karts[1].handling.is_equal_approx(expected)
				and game.karts[2].handling == Vector3.ONE, "Local handling applies to both players and leaves the AI at default")
			key(KEY_R, true)
			key(KEY_BACKSPACE, true)
			check(not game.controls(0)[4] and not game.controls(1)[4], "The old reset keys have no driving action")
			key(KEY_R, false)
			key(KEY_BACKSPACE, false)
		check(game.karts.size()==12 and game.cameras.size()==2,"Twelve racers on the split-screen grid")
		check_count_clears_heads("Split-screen track %d" % track)
		var skills := {}
		for kart in game.karts.slice(2):
			skills[kart.bot_skill] = true
		check(skills.size() == 3, "Each split-screen course fields all three AI skill levels")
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
		if track == 0:
			# Isolate player input before Expert CPUs get their launch impulse.
			for kart in game.karts.slice(2):
				kart._bot = false
		if track == 0:
			check_start_lights_countdown()
		else:
			for i in range(185): game._physics_process(1.0/60)
		Input.action_press("ui_cancel")
		var pause := InputEventAction.new()
		pause.action="ui_cancel"
		pause.pressed=true
		game._input(pause)
		check(game.state=="paused","Pause")
		if track == 0:
			game._update_start_lights()
			check(game.campus.start_light_stage == 4, "Pausing just after GO holds the green start lights")
		var before:float=game.elapsed
		game._physics_process(1)
		check(before==game.elapsed,"Paused clock")
		game.ui.resume_requested.emit()
		Input.action_release("ui_cancel")
		if track == 0:
			check_race_camera()
			check_split_keyboard()
			check_split_pause()
		for kart in game.karts: kart._bot=true
		for i in range(14400):
			game._physics_process(1.0/60)
			if game.state=="results": break
		check(game.state=="results" and game.finish_times.has(0) and game.finish_times.has(1),"Both players classified on track %d" % track)
		if track == 0:
			check(game.ui._page == "results", "A damaged course record allows results to open")
			game._update_start_lights()
			check(game.campus.start_light_stage == 0, "Start lights are dark once the race is over")
			check(saved.load(record_path) == OK, "Load the updated records from disk")
			var best: Variant = saved.get_value(game._race_record_section(), "0", INF)
			check(best is float and is_equal_approx(best, minf(game.finish_times[0], game.finish_times[1])),
				"Store the faster split-screen finish for Bell Tower Circuit")
			var rival_row: Dictionary = game._result_row(2, 3)
			check(rival_row.get("character", -1) == game.karts[2].get_driver_model()
				and rival_row.name == game._driver_name(2),
				"A results row names its driver's character, so the board shows that driver's portrait")
			check_results_hide_boxes()
		game.ui.restart_requested.emit()
		check(game.state=="grid" and game.elapsed==0,"Fresh restart")
		if track == 0:
			check_boxes_restored()
		check(Engine.max_fps == 60, "Split-screen replay retains the frame limit")
		game.ui.menu_requested.emit()
		check(game.state=="menu" and game.karts.is_empty(),"Return to menu")
		check(Engine.max_fps == 0, "Returning to the menu restores the unlimited frame rate")
	game.start_race(0,1)
	check(game.cameras.size()==1,"Solo view")
	check_count_clears_heads("Solo")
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
		and game.records.has_section_key(game._trial_record_section(), "1"), "Time Trial records all three splits and a separate best")
	var lap_total := 0.0
	for lap_time in game._trial_laps:
		lap_total += lap_time
	check(is_equal_approx(lap_total, game.finish_times.get(0, INF))
		and is_equal_approx(game._trial_laps[0], game._trial_splits[0]),
		"Time Trial lap times include the opening run-up and add up to the recorded time")
	game.ui.restart_requested.emit()
	check(game._time_trial and game.karts.size() == 1 and game._trial_laps.is_empty(),
		"Time Trial replay resets the timer and splits while retaining the mode")
	game.open_menu()
	check(not game._time_trial and game.pads.visible, "Leaving Time Trial restores race pickups")
	game.records_path = ""
	game.start_race(2, 2)
	for kart in game.karts:
		kart._bot = false
	var guest = game.karts[1]
	var rival = game.karts[2]
	var finish_line: float = guest.get_route_length() * 3.0
	for kart in [guest, rival]:
		kart.lap = 3
		kart.progress = finish_line - (0.19 if kart == guest else 0.05)
		kart._place_on_route(kart.progress, -1.5 if kart == guest else 1.5)
		kart.speed = 16.0
		kart.store_item("Turbo")
	game.state = "race"
	game._physics_process(1.0 / 60.0)
	var classified: Dictionary = game.finish_times.duplicate()
	check(classified.has(1) and classified.has(2) and classified[2] < classified[1]
		and game.race_place(2) == 1, "Quick Race ranks same-tick finishers by when they cross the stripe")
	for frame in 45:
		game._physics_process(1.0 / 60.0)
	check(game.state == "race" and classified.size() == 2 and game.finish_times == classified
		and guest.progress > finish_line + 8.0 and rival.progress > finish_line + 8.0
		and guest.item_name.is_empty() and rival.item_name.is_empty(),
		"Finished players and CPUs clear the stripe while the remaining player races")
	game.open_menu()
	check(game.course == 0 and game.ui._track == 0, "Returning from a retired course ID selects a visible course")
	game.start_championship(1, 1)
	var solo = game.karts[0]
	solo.lap = 3
	solo.progress = solo.get_route_length() * 3.0 - 0.05
	solo._place_on_route(solo.progress, 0.0)
	solo.speed = 16.0
	game.state = "race"
	game._physics_process(1.0 / 60.0)
	check(game.state == "race" and game.finish_times.size() == 1 and game._spectator_targets[0] == -1
		and game.ui._hud[0].finished and not game.ui._hud[0].has("spectator"),
		"Solo Grand Prix holds the camera on the player's own finish first")
	for frame in 200:
		game._physics_process(1.0 / 60.0)
	var solo_round: Array = game._championship.get_round_results()
	var cpu_order: Array = solo_round[0].slice(1) if solo_round.size() == 1 else []
	var by_progress: bool = solo_round.size() == 1 and solo_round[0][0] == 0 and cpu_order.size() == game.karts.size() - 1
	for place in range(1, cpu_order.size()):
		by_progress = by_progress and game.karts[cpu_order[place - 1]].progress >= game.karts[cpu_order[place]].progress
	check(game.state == "results" and game.finish_times.size() == 1 and game._spectator_targets[0] == -1
		and by_progress,
		"Solo Grand Prix ends once the player's finish plays out, placing the CPUs still racing by progress")
	game.ui.championship_advance_requested.emit()
	check(game.state == "grid" and game._championship.get_round_results().size() == 1
		and game._spectator_targets[0] == -1, "Next Race opens the cup's next round")
	check_lan_spectator()
	game.open_menu()
	game.ui.championship_requested.emit(1, 2)
	check(game.course == 1 and game.cameras.size() == 2 and game._championship.get_race_index() == 0,
		"Grand Prix starts on the selected course in split-screen")
	var line: float = game.karts[0].get_route_length() * 3.0
	game.elapsed = 91.0
	game.karts[0].progress = line + 0.1
	game.karts[1].progress = line + 0.3
	check(game._finish_crossing_time(game.karts[1], line - 0.1, 1.0 / 60.0)
		< game._finish_crossing_time(game.karts[0], line - 0.3, 1.0 / 60.0),
		"Grand Prix orders same-tick crossings by crossing time and not driver ID")
	game.finish_times = {0: 91.0}
	game.elapsed = 100.0
	game.state = "race"
	game.refresh_hud()
	check(not game._grand_prix_finished() and game._spectator_targets == PackedInt32Array([-1, -1, -1, -1])
		and not game.ui._hud[0].has("spectator") and not game.ui._hud[1].has("spectator"),
		"A split-screen driver who finishes first keeps their own kart in view, with no spectator bar")
	key(KEY_D, true)
	key(KEY_D, false)
	check(game._spectator_targets == PackedInt32Array([-1, -1, -1, -1]),
		"A finished split-screen driver's steering keys don't switch to another kart")
	check(not game.ui._hud[0].time.visible and not game.ui._hud[1].time.visible,
		"An offline finish starts no Grand Prix clock")
	game.elapsed = 136.0
	check(not game._grand_prix_finished(), "Offline, the first finish doesn't cut the other player's round short")
	game.elapsed = game.PRIX_RACE_LIMIT / game.race_pace - 5.0
	game.refresh_hud()
	check(not game._grand_prix_finished() and not game.ui._hud[0].time.visible and not game.ui._hud[1].time.visible,
		"An offline round's race time limit stays a silent cap, with no clock even in its last seconds")
	game.elapsed = game.PRIX_RACE_LIMIT / game.race_pace
	check(game._grand_prix_finished(), "The race time limit still closes an offline round")
	# The second driver finished 3.5 s ago, so both finishes have played out.
	game.elapsed = 96.5
	game.finish_times[1] = 93.0
	game.karts[2].progress = 12.0
	game.karts[3].progress = 20.0
	game.karts[4].progress = 30.0
	game.karts[5].progress = 4.0
	for i in range(6, game.karts.size()):
		game.karts[i].progress = -3.0 * i
	game.state = "race"
	game._physics_process(1.0 / 60.0)
	check(game.state == "results" and game._spectator_targets == PackedInt32Array([-1, -1, -1, -1])
		and game._championship.get_round_results() == [[0, 1, 4, 3, 2, 5, 6, 7, 8, 9, 10, 11]]
		and game._championship.get_standings()[0].points == 12,
		"The round ends once both players' finishes play out and places unfinished CPU drivers by progress")
	game.ui.championship_advance_requested.emit()
	check(game.state == "grid" and game.course == 0 and game._championship.get_race_index() == 1
		and game._championship.get_round_results().size() == 1, "Next Race scores the round once and opens the next")
	check(game.karts[4].progress > game.karts[5].progress and game.karts[4].progress > game.karts[2].progress,
		"Grand Prix uses the previous finish order for the next starting grid")
	game.finish_times = {0: 250.0, 1: 251.0}
	game.end_race()
	check(game._championship.is_complete() and game._championship.get_standings()[0].points == 24,
		"Grand Prix retains points across races")
	var final_seed: int = game.karts[0].pickup_seed
	game.ui.restart_requested.emit()
	check(game.karts[0].pickup_seed == final_seed, "Replaying a Grand Prix round preserves its pickup deck")
	check(game.state == "grid" and game._championship.get_standings()[0].points == 12,
		"Replaying the final race rolls back only the final race's points")
	game.finish_times = {0: 90.0, 1: 91.0}
	game.end_race()
	game.ui.championship_restart_requested.emit()
	check(game.course == 1 and game._championship.get_race_index() == 0 and game._championship.get_standings()[0].points == 0,
		"A new Grand Prix starts on the original course with fresh points")
	game.open_menu()
	check(game._championship.get_race_index() == -1 and game.ui._track == 1, "Leaving Grand Prix restores the starting course selection")
	game.start_championship(3, 1)
	check(game._championship.get_race_index() == -1, "A retired course ID does not start a Grand Prix")
	game.start_championship(7, 1)
	check(game._championship.get_lineup() == [7, 5, 6], "The Indoor Cup starts on the selected visible course")
	check(game._record_key() == "7", "Indoor courses keep records under their course IDs")
	for round in 3:
		game.finish_times[0] = 150.0
		game.end_race()
		if round < 2:
			game.advance_championship()
	check(game._championship.is_complete() and game.course == 6
		and game._championship.get_round_results().size() == 3, "The Indoor Cup scores all three visible courses")
	game.open_menu()
	check(game.course == 7 and game.course_obstacles.get_child_count() == 0,
		"Leaving the Indoor Cup restores its course and clears the service crossing")
	game.queue_free()
	await create_timer(0.4).timeout
	game = load("res://main.tscn").instantiate()
	game.records_path = record_path
	game.drivers_path = ""
	game.graphics_path = graphics_path
	game.handling_path = handling_path
	root.add_child(game)
	check(game.graphics_quality == 3, "Saved graphics quality reloads on startup")
	check(game.graphics_overrides == {"distance_haze": false} and not game.race_world.environment.fog_enabled,
		"Saved graphics overrides reapply to the new environment")
	game.set_graphics_quality(3)
	check(game.graphics_overrides.is_empty() and game.race_world.environment.fog_enabled,
		"Reselecting Ultra restores its default effects")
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
	check(DirAccess.remove_absolute(graphics_path) == OK, "Clean up isolated graphics settings")
	check(DirAccess.remove_absolute(handling_path) == OK, "Clean up isolated handling settings")
	print("Race flow verification failures: ",failures)
	quit(1 if failures else 0)
