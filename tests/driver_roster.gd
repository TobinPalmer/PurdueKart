extends SceneTree
## Every selectable driver must provide an animatable hand and carry mount.

const DriverRoster := preload("res://racing/driver_roster.gd")
const Kart := preload("res://racing/kart.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const COURSE := [Vector3.ZERO, Vector3(0, 0, 50), Vector3(50, 0, 50), Vector3(50, 0, 0)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(PackedVector3Array(COURSE), 0, Color.CORAL, false)
	var failures := 0
	var names := {}
	var slugs := {}
	if DriverRoster.SLUGS.size() != DriverRoster.TOTAL:
		push_error("Every driver ID needs a model slug")
		failures += 1
	# The menu warms the cast models on worker threads; a kart then takes the loaded scene.
	DriverRoster.warm()
	for driver in DriverRoster.TOTAL:
		var model := DriverRoster.model_for(driver)
		if DriverRoster.model_for(driver) != model:
			push_error("Driver %d must reuse its loaded model" % driver)
			failures += 1
		var driver_name := DriverRoster.name_for(driver)
		var slug: String = DriverRoster.SLUGS[driver] if driver < DriverRoster.SLUGS.size() else ""
		# A built-in driver may still be procedural, but every other driver has a scene.
		var missing_scene := model == null and driver >= DriverRoster.BUILTIN_COUNT
		if names.has(driver_name) or slugs.has(slug) or slug.is_empty() or missing_scene:
			push_error("Driver %d must have a unique name and slug and the expected model source" % driver)
			failures += 1
		names[driver_name] = true
		slugs[slug] = true
		kart.set_driver_model(driver)
		var socket := kart._carry_socket
		if not is_instance_valid(socket) or kart.get_driver_model() != driver:
			push_error("%s has an invalid carry mount" % driver_name)
			failures += 1
			continue
		kart.item_name = ""
		kart.animate_stopped(1.0)
		var idle := socket.position
		var idle_arm := socket.get_parent_node_3d().transform * idle
		kart.store_item("Turbo")
		kart.animate_stopped(1.0)
		Kart.update_item_visuals([kart])
		kart.animate_stopped(1.0)
		var rolling_arm := socket.get_parent_node_3d().transform * idle
		if rolling_arm.distance_to(idle_arm) > 0.02:
			push_error("%s must keep the carry arm down while the item reel rolls" % driver_name)
			failures += 1
		if is_instance_valid(kart._held_item):
			kart._held_item._process(RaceHud.ItemRing.SPIN_TIME)
		Kart.update_item_visuals([kart])
		kart.animate_stopped(1.0)
		var carry_arm := socket.get_parent_node_3d().transform * idle
		if (carry_arm.x - idle_arm.x < 0.24 or carry_arm.y - idle_arm.y < 0.15
				or kart._held_item.get_parent() != socket):
			push_error("%s must lift the held item clear of the wheel" % driver_name)
			failures += 1
		# The dizzy stars circle over the head, with the lower star points clear of its top.
		kart._dizzy_time = Kart.DIZZY_TIME * 0.5
		kart._animate_dizzy(0.0)
		var head_top := -INF
		for part: MeshInstance3D in kart._helmet.find_children("*", "MeshInstance3D", true, false):
			var place: Transform3D = kart._shell_space(part)
			for corner in 8:
				head_top = maxf(head_top, (place * part.get_aabb().get_endpoint(corner)).y)
		if not is_instance_valid(kart._dizzy) or kart._dizzy.position.y - 0.12 < head_top:
			push_error("%s must circle the dizzy stars over the head" % driver_name)
			failures += 1
		kart._dizzy_time = 0.0
		kart._animate_dizzy(0.0)
		kart.consume_item()
		await process_frame
	kart.queue_free()
	await process_frame
	if failures == 0:
		print("Driver roster checks passed (%d drivers)" % DriverRoster.TOTAL)
	quit(0 if failures == 0 else 1)
