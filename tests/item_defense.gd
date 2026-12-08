extends SceneTree
## Exercise input and projectile timing together on the race authority.

const Race := preload("res://main.tscn")
const Field := preload("res://racing/item_field.gd")
const Kind := Field.Kind
const Rules := preload("res://racing/item_rules.gd")
const Kart := preload("res://racing/kart.gd")
const TICK := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Race.instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(0, 1)
	game.state = "race"
	game.item_field.configure_route(PackedVector3Array())
	for rival in game.karts.slice(1):
		rival._bot = false
	var driver = game.karts[0]

	driver.reserve_item_name = "Turbo"
	_arrive_this_tick(game, "Safety Flag")
	_check(driver.item_guard > 0.0 and driver.item_stagger == 0.0
		and driver.item_name == "Turbo" and driver.reserve_item_name.is_empty(),
		"Safety Flag blocks a shot on the same tick and moves the reserve into the front slot")
	_arrive_this_tick(game, "Pit Kit", 1)
	_check(driver.item_guard > 0.0 and driver.item_stagger == 0.0
		and driver.item_name.is_empty(), "The final Pit Kit charge can shield on the same tick")
	_arrive_this_tick(game, "Bell Burst")
	var rows: PackedVector4Array = game.item_field.presentation_snapshot()
	_check(driver.item_stagger == 0.0 and driver.item_name.is_empty()
		and rows.size() == 2 and int(rows[1].x) == Kind.RADIUS_SWEEP,
		"Bell Burst clears the incoming projectile before contact and keeps the pulse")
	_check_spiny_shell(game)
	_arrive_this_tick(game, "")
	_check(driver.item_stagger > 0.0 and driver.spinout_duration > 0.0,
		"The same shot causes a spinout without a defense")

	_check_trailing_items(game)
	_check_carried_contacts(game)
	_check_lightning(game)
	_check_chalk_cloud(game)

	game.queue_free()
	await create_timer(0.3).timeout
	if _failures == 0:
		print("Same-tick item defense checks passed")
	quit(0 if _failures == 0 else 1)


func _check_trailing_items(game: Node) -> void:
	var driver = game.karts[0]
	_set_trailing_item(game, "Bank Trio")
	driver.reserve_item_name = "Turbo"
	var anchor: Vector3 = driver.global_transform * Kart.ItemCatalog.trailing_offset(1, 3)
	var forward := Vector3(sin(driver.heading), 0.0, cos(driver.heading))
	_check(driver.item_trailed and driver._held_item._model.get_child_count() == 3
		and game.item_field.presentation_snapshot().is_empty(),
		"Holding U trails all three physical charges without firing")
	for prop in driver._held_item._model.get_children():
		_check((prop.global_position - driver.global_position).dot(forward) < -1.0,
			"Each displayed charge follows behind the kart")
	for index in 3:
		var charge: Vector3 = driver.global_transform * Kart.ItemCatalog.trailing_offset(index, 3)
		game.item_field.spawn(Kind.RICOCHET, 1, charge - forward * 0.15, forward)
	game.item_field.spawn(Kind.RETURN_DISC, 1, anchor - forward * 0.15, forward)
	# The disc needs a live owner. Place it clear of the contact.
	var owner = game.karts[1]
	owner.global_position = driver.global_position - forward * 20.0
	game.item_field.advance(0.13, [driver, owner])
	_check(not driver.item_trailed and driver.item_name == "Turbo" and driver.item_stagger > 0.0,
		"Three simultaneous shots each consume a charge and the fourth reaches the kart")
	_item_key(false)
	driver.item_stagger = 0.0
	driver.apply_spinout_snapshot(0.0, 0.0)
	game._step_race(TICK, TICK)
	_check(driver.item_name == "Turbo" and driver.boost_time == 0.0,
		"Releasing after a block leaves the promoted reserve equipped")

	_set_trailing_item(game, "Route Finder")
	forward = Vector3(sin(driver.heading), 0.0, cos(driver.heading))
	game.item_field.spawn(Kind.FORWARD_SEEKER, 1, driver.global_position + forward * 3.2, -forward)
	game.item_field.advance(0.13, [driver])
	_check(driver.item_trailed and driver.item_name == "Route Finder" and driver.item_stagger > 0.0,
		"A shot from the front reaches the kart without consuming the item behind it")
	_item_key(false)
	game.controls(0)

	_set_trailing_item(game, "Marker")
	game.item_field.spawn(Kind.LEADER_SEEKER, 1, driver.global_position)
	game.item_field.advance(Field.LEADER_IMPACT_TIME, [driver])
	_check(driver.item_trailed and driver.item_charges == 1 and driver.item_stagger > 0.0,
		"A Blue Shell reaches the kart and leaves the trailing charge equipped")
	_item_key(false)
	game.controls(0)

	_set_trailing_item(game, "Bank Shot")
	_item_key(false)
	_item_key(true, KEY_C)
	game._step_race(TICK, TICK)
	_item_key(false, KEY_C)
	var rows: PackedVector4Array = game.item_field.presentation_snapshot()
	_check(not driver.item_trailed and driver.item_name.is_empty() and rows.size() == 2
		and absf(absf(angle_difference(driver.heading, rows[1].y)) - PI) < 0.01,
		"Releasing a held shot fires one charge in the aim direction at release")

	_set_trailing_item(game, "Time Charge")
	anchor = driver.global_transform * Kart.ItemCatalog.trailing_offset(0, 1)
	forward = Vector3(sin(driver.heading), 0.0, cos(driver.heading))
	game.item_field.spawn(Kind.FORWARD_SEEKER, 1, anchor, forward)
	game.item_field.advance(TICK, [driver])
	_check(driver.item_name.is_empty() and driver.item_stagger == 0.0
		and game.item_field.get_node("ItemExplosions").get_child_count() == 1,
		"A Bob-omb detonates when it blocks a shot and the holder keeps driving")
	_item_key(false)
	game.controls(0)


func _check_carried_contacts(game: Node) -> void:
	var holder = game.karts[0]
	var rival = game.karts[1]
	for i in game.karts.size():
		var kart = game.karts[i]
		kart.progress = 10.0 + i * 20.0
		kart._place_on_route(kart.progress, 0.0)
	_set_trailing_item(game, "Marker Trio")
	var center: Vector3 = holder.global_transform * Kart.ItemCatalog.trailing_offset(1, 3)
	var across: Vector3 = holder.global_basis.x.normalized()
	rival.position = center + across * 5.0
	game.item_field.advance(TICK, [holder, rival], PackedVector3Array([holder.position, center - across * 5.0]))
	_check(holder.item_trailed and holder.item_charges == 2 and is_equal_approx(rival.spinout_duration, 0.70),
		"Sweeping through a held banana spends only one charge and triggers the banana spinout")
	_item_key(false)
	game.controls(0)

	rival._place_on_route(rival.progress, 0.0)
	_set_trailing_item(game, "Turbo Trio")
	center = holder.global_transform * Kart.ItemCatalog.trailing_offset(1, 3)
	rival.position = center
	rival.boost_time = 0.0
	game.item_field.advance(TICK, [holder, rival])
	game.item_field.advance(TICK, [holder, rival])
	_check(holder.item_trailed and holder.item_charges == 2 and is_equal_approx(rival.boost_time, 1.55),
		"A held mushroom gives the rival one boost without burning the stack on sustained contact")
	rival.position = holder.position + Vector3.UP * 10.0
	game.item_field.advance(TICK, [holder, rival])
	rival.position = holder.global_transform * Kart.ItemCatalog.trailing_offset(0, 2)
	game.item_field.advance(TICK, [holder, rival])
	_check(holder.item_charges == 1, "The same rival can touch another mushroom after separating")
	_item_key(false)
	game.controls(0)

	rival._place_on_route(rival.progress, 0.0)
	_set_trailing_item(game, "Marker Trio")
	var forward := Vector3(sin(holder.heading), 0.0, cos(holder.heading))
	_item_key(false)
	game._step_race(TICK, TICK)
	var fired: PackedVector4Array = game.item_field.presentation_snapshot()
	game.item_field.advance(0.13, [])
	var airborne: PackedVector4Array = game.item_field.presentation_snapshot()
	_check(fired.size() == 2 and airborne.size() == 2 and holder.item_charges == 2
		and (Vector3(airborne[0].x, airborne[0].y, airborne[0].z) - holder.position).dot(forward) > 1.0
		and airborne[0].y > fired[0].y + 0.5, "Releasing U lobs one banana in a forward arc")

	var banana := Kart.new()
	var shell := Kart.new()
	var route := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150), Vector3(90, 0, 150), Vector3(90, 0, 0)])
	for kart in [banana, shell]:
		root.add_child(kart)
		kart.setup(route, 0, Color.WHITE, false)
		kart.progress = 25.0
		kart._place_on_route(kart.progress, 0.0)
		kart.speed = 24.0
	game.item_field.clear()
	game.item_field.spawn(Kind.TRAP, 0, rival.position)
	rival.item_stagger = 0.0
	rival.apply_spinout_snapshot(0.0, 0.0)
	game.item_field.advance(Field.TRAP_ARM_TIME, [holder, rival])
	_check(is_equal_approx(rival.spinout_duration, 0.70), "A dropped banana uses the carried hit profile")
	banana.receive_item_hit(0.70, 0.74, true, false, true)
	shell.receive_item_hit(0.95, 0.49, true)
	_check(is_equal_approx(banana.speed, 24.0) and shell.speed < 12.0,
		"A banana preserves entry velocity while a shell cuts speed on impact")
	for frame in 12:
		banana.step(TICK, 1.0, 0.0, false, false, false)
		shell.step(TICK, 1.0, 0.0, false, false, false)
	_check(banana.speed > 16.0 and banana.speed < 20.0 and banana.progress > shell.progress,
		"A banana slows the kart progressively and preserves more travel than a shell hit")
	banana.queue_free()
	shell.queue_free()


func _set_trailing_item(game: Node, item: String) -> void:
	game.item_field.clear()
	var driver = game.karts[0]
	driver.reserve_item_name = ""
	driver.consume_item()
	driver.store_item(item)
	driver.item_stagger = 0.0
	driver.apply_spinout_snapshot(0.0, 0.0)
	driver.item_cooldown = 0.0
	driver.item_guard = 0.0
	driver.boost_time = 0.0
	_item_key(true)
	game._step_race(TICK, TICK)


func _check_lightning(game: Node) -> void:
	var victim = game.karts[0]
	var attacker = game.karts[1]
	var guarded = game.karts[2]
	victim.item_stagger = 0.0
	victim.item_guard = 0.0
	guarded.item_guard = 5.0
	attacker.consume_item()
	attacker.store_item("Grid Surge")
	_check(Rules.release(game.item_field, game.karts, 1, game._apply_item_hit), "Release Lightning")
	_check(victim.lightning_time == Kart.LIGHTNING_DURATION and guarded.lightning_time == 0.0
		and attacker.lightning_time == 0.0, "Only vulnerable rivals shrink")
	_check(game.item_field.get_node("LightningStrikes").get_child_count() > 0, "A successful hit renders a lightning bolt")
	victim.animate_remote(0.2)
	_check(victim._hit_kind == Field.LIGHTNING_HIT and absf(float(victim._hit_pose()[1])) > 1.0,
		"A strike spins the kart out as it shrinks")
	_check(is_equal_approx(victim._shell.scale.x, Kart.LIGHTNING_SCALE)
		and is_equal_approx(victim._wheel_rig.scale.x, Kart.LIGHTNING_SCALE), "Chassis and wheels shrink together")
	game.audio.music_scene(&"race")
	game.audio.drive(game.karts, [1])
	game.audio._update_music(0.5)
	_check(is_equal_approx(game.audio._lightning_mix, 0.0), "The cast does not warp the attacker's music")
	game.audio.drive(game.karts, [0])
	game.audio._update_music(0.5)
	_check(game.audio._music.pitch_scale > 1.15 and game.audio._music_filter.cutoff_hz < 4000.0,
		"The hit raises pitch and filters the victim's score")
	victim.lightning_time = TICK * 0.5
	victim.step(TICK, 0.0, 0.0, false, false, false)
	victim.animate_remote(0.4)
	game.audio.drive(game.karts, [0])
	game.audio._update_music(1.0)
	_check(victim.lightning_time == 0.0 and is_equal_approx(victim._shell.scale.x, 1.0)
		and absf(game.audio._music.pitch_scale - 1.0) < 0.001 and game.audio._music_filter.cutoff_hz > 20000.0,
		"Kart size and soundtrack recover when the timer expires")


func _check_spiny_shell(game: Node) -> void:
	var driver = game.karts[0]
	game.item_field.clear()
	driver.item_guard = 0.0
	driver.item_cooldown = 0.0
	driver.store_item("Turbo")
	_check(game.item_field.spawn(Kind.LEADER_SEEKER, 1, driver.global_position) > 0,
		"Stage an incoming Blue Shell")
	game.item_field.advance(Field.LEADER_IMPACT_TIME - TICK * 0.5, game.karts)
	_item_key(true)
	game._step_race(TICK, TICK)
	_item_key(false)
	game.controls(0)
	_check(driver.item_stagger == 0.0 and driver.item_name.is_empty()
		and driver.boost_time > 0.0 and game.item_field.presentation_snapshot().is_empty(),
		"Using a Mushroom on the impact tick dodges the Blue Shell")


## The use cue sends a Chalk Cloud's cloud off ahead of its user, even with nobody ahead to blind. Guests play the
## same cue.
func _check_chalk_cloud(game: Node) -> void:
	var driver = game.karts[0]
	game.item_field.clear()
	driver.reserve_item_name = ""
	driver.item_name = "Chalk Cloud"
	driver.item_charges = 1
	driver.item_cooldown = 0.0
	driver.item_roulette = 0.0
	Kart.update_item_visuals(game.karts)
	_item_key(true)
	game._step_race(TICK, TICK)
	_item_key(false)
	game.controls(0)
	var held = driver._held_item
	_check(driver.item_name.is_empty() and is_instance_valid(held) and is_instance_valid(held._chalk)
		and held._chalk.get_parent() == driver, "Using a Chalk Cloud sends its cloud off ahead")


func _arrive_this_tick(game: Node, item: String, charges := 1) -> void:
	game.item_field.clear()
	var driver = game.karts[0]
	driver.item_name = item
	driver.item_charges = charges if not item.is_empty() else 0
	driver.item_guard = 0.0
	driver.item_cooldown = 0.0
	driver.boost_time = 0.0
	_check(game.item_field.spawn(Kind.FORWARD_SEEKER, 1,
		driver.global_position + Vector3.RIGHT, Vector3.LEFT) > 0, "Stage an incoming shot")
	if not item.is_empty():
		_item_key(true)
	game._step_race(TICK, TICK)
	_item_key(false)
	game.controls(0)


func _item_key(pressed: bool, key := KEY_U) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
