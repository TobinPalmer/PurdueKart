extends SceneTree

## Run with godot --headless --path . --script tests/item_roulette.gd.
## An item box's prize, or an item stolen from a rival, can't be used, thrown or trailed until its roulette
## lands. Presses during the reel are dropped, a button held as it lands trails a trailable item until it is let
## go, and the reserve stepping up is ready at once.

const STEP := 1.0 / 60.0
const Kart := preload("res://racing/kart.gd")
## A long straight first leg, so a lone AI driver has room to fire a Turbo.
const STRAIGHT := [Vector3.ZERO, Vector3(0, 0, 150), Vector3(130, 0, 150), Vector3(130, 0, 0)]
var _failures := 0
var _uses := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var route := PackedVector3Array(STRAIGHT)
	_check_wall_clock_roulette(route)
	_check_ai_waits(route)
	await _check_race_loop()
	print("Item roulette verification failures: ", _failures)
	quit(int(_failures > 0))


## The roulette counts real time, as the HUD reel does, so a fast engine class doesn't land it early.
func _check_wall_clock_roulette(route: PackedVector3Array) -> void:
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(route, 0, Color.ORANGE, false)
	_check(kart.give_item() and kart.item_name == "Turbo" and kart.item_roulette == Kart.ITEM_ROULETTE_TIME,
		"An item box's prize starts the roulette as it goes into the empty hand")
	var blocked := true
	for frame in _reel_frames() - 1:
		# The race runs half again as fast as the wall clock here.
		kart.step(STEP * 1.5, 0.0, 0.0, false, true, false, false, STEP)
		blocked = blocked and kart.item_name == "Turbo" and kart.boost_time == 0.0
	_check(blocked and kart.item_roulette > 0.0, "Presses do nothing while the roulette rolls, whatever the engine class")
	kart.step(STEP * 1.5, 0.0, 0.0, false, true, false, false, STEP)
	_check(kart.item_roulette == 0.0 and kart.item_name.is_empty() and kart.boost_time > 0.0,
		"The item works on the tick its roulette lands in real time")

	kart.setup(route, 0, Color.ORANGE, false)
	_check(kart.store_item("Turbo") and kart.item_roulette == 0.0, "A stored item comes without a roulette")
	_check(kart.give_item() and not kart.reserve_item_name.is_empty() and kart.item_roulette == 0.0,
		"A box prize for the reserve leaves the item in hand ready")
	var reserve := kart.reserve_item_name
	kart.step(STEP, 0.0, 0.0, false, true, false, false, STEP)
	_check(kart.boost_time > 0.0 and kart.item_name == reserve and kart.reserve_item_name.is_empty()
		and kart.item_roulette == 0.0, "The item held before the box works at once and the reserve steps up ready")

	kart.setup(route, 0, Color.ORANGE, false)
	kart.give_item()
	kart.give_item()
	reserve = kart.reserve_item_name
	kart.consume_item()
	_check(kart.item_name == reserve and kart.item_roulette == 0.0,
		"A reserve that steps up while the hand's roulette rolls is ready at once")
	kart.free()


## An AI driver holds a new item through its roulette and fires it once the reel lands.
func _check_ai_waits(route: PackedVector3Array) -> void:
	var reel := _reel_frames()
	var at_once := _bot_turbo_frame(route, false)
	var boxed := _bot_turbo_frame(route, true)
	_check(at_once > 0 and at_once < reel, "Without a roulette the AI fires its Turbo straight away (frame %d)" % at_once)
	_check(boxed >= reel and boxed < reel + ceili(1.0 / STEP),
		"The AI waits out the roulette and then fires its Turbo (frame %d, reel %d)" % [boxed, reel])


## Returns the frame, counting from 1, on which a lone AI kart heading up a straight fires its Turbo, or -1 if it
## never does. through_box hands the Turbo over as an item box does, roulette and all.
func _bot_turbo_frame(route: PackedVector3Array, through_box: bool) -> int:
	var bot := Kart.new()
	root.add_child(bot)
	bot.setup(route, 0, Color.BLUE, true)
	bot.ranked_items = false
	bot.progress = 10.0
	bot._place_on_route(bot.progress, 0.0)
	bot.speed = 15.0
	if through_box:
		bot.give_item()
	else:
		bot.store_item("Turbo")
	_check(bot.item_name == "Turbo", "The AI test kart holds a Turbo")
	var fired := -1
	for frame in ceili(4.0 / STEP):
		bot.step(STEP, 0.0, 0.0, false, false, false, false, STEP)
		if bot.item_name.is_empty():
			fired = frame + 1 if bot.boost_time > 0.0 else -1
			break
	bot.free()
	return fired


## Drives the real race loop with keyboard events, as tests/race_input.gd does.
func _check_race_loop() -> void:
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(0, 2)
	game.state = "race"
	for kart in game.karts:
		kart._bot = false
		kart.pickups_enabled = false
	var player: Kart = game.karts[0]
	player.item_activated.connect(_on_item_used)
	var reel := _reel_frames()

	_ready_player(game)
	_box_item(player, "Turbo")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 0 and player.item_name == "Turbo" and player.boost_time == 0.0,
		"Tapping Use Item while the roulette rolls does nothing")
	_frames(game, reel)
	_check(_uses == 0 and player.item_name == "Turbo" and player.item_roulette == 0.0,
		"A press during the roulette isn't saved for when it lands")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name.is_empty() and player.boost_time > 0.0,
		"A press after the roulette lands uses the item")

	_ready_player(game)
	_box_item(player, "Marker")
	_key(KEY_U, true)
	game._physics_process(STEP)
	_check(not player.item_trailed, "Holding Use Item while the roulette rolls trails nothing")
	_frames(game, reel)
	_check(player.item_trailed and _uses == 0 and player.item_name == "Marker"
		and game.item_field.presentation_snapshot().is_empty(),
		"A hold that lasts until the roulette lands trails the item without using it")
	_key(KEY_U, false)
	game._physics_process(STEP)
	_check(not player.item_trailed and _uses == 1 and player.item_name.is_empty()
		and not game.item_field.presentation_snapshot().is_empty(),
		"Letting go of a hold from the roulette throws the trailed item, as from any trail")

	_ready_player(game)
	_box_item(player, "Turbo")
	_key(KEY_U, true)
	_frames(game, reel + 1)
	_check(_uses == 0 and player.item_name == "Turbo" and not player.item_trailed and player.boost_time == 0.0,
		"A hold through the roulette doesn't use an item that can't trail")
	_key(KEY_U, false)
	game._physics_process(STEP)
	_check(_uses == 0 and player.item_name == "Turbo", "Letting go of that hold doesn't use it either")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name.is_empty() and player.boost_time > 0.0,
		"A fresh press uses the item that couldn't trail")

	_ready_player(game)
	_box_item(player, "Marker")
	_key(KEY_U, true)
	_frames(game, reel + 1)
	_key(KEY_U, false)
	_key(KEY_U, true)
	game._physics_process(STEP)
	_check(player.item_trailed and _uses == 0, "Pressing again after the roulette keeps the item trailing")
	_key(KEY_U, false)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name.is_empty(), "Letting go of that fresh press throws the trailed item")

	_ready_player(game)
	_box_item(player, "Turbo")
	_frames(game, 30)
	var rolling: float = player.item_roulette
	player.give_item()
	player.reserve_item_name = "Turbo"
	_check(player.item_roulette == rolling, "A second box for the reserve doesn't restart the roulette in hand")
	_frames(game, reel - 30)
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name == "Turbo" and player.reserve_item_name.is_empty(),
		"The item in hand works once its roulette lands and the reserve steps up")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 2 and player.item_name.is_empty(), "The reserve that stepped up works at once")

	_ready_player(game)
	player.store_item("Turbo")
	_check(player.give_item() and not player.reserve_item_name.is_empty() and game.audio._ready_at[0] > game.audio._time,
		"A box prize for the reserve sets the reel ticking")
	game._physics_process(STEP)
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.reserve_item_name.is_empty() and game.audio._ready_at[0] >= 0.0
		and game.audio._ready_at[0] <= game.audio._time,
		"The reserve stepping into the hand lands its reel sound as the HUD slides it in")

	_ready_player(game)
	var rival: Kart = game.karts[1]
	rival.item_name = "Marker"
	rival.item_charges = 1
	rival.reserve_item_name = ""
	rival.item_guard = 0.0
	player.store_item("Decoy Pennant")
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name == "Marker" and rival.item_name.is_empty()
		and player.item_roulette > 0.0, "A stolen item rolls into the hand through the roulette")
	_key(KEY_U, true)
	# Well past the steal's short cooldown, but before the reel lands.
	_frames(game, ceili(0.8 / STEP))
	_check(not player.item_trailed and player.item_name == "Marker" and game.item_field.presentation_snapshot().is_empty(),
		"Holding Use Item while a stolen item's roulette rolls trails nothing")
	_key(KEY_U, false)
	_tap(KEY_U)
	game._physics_process(STEP)
	_check(_uses == 1 and player.item_name == "Marker" and player.item_roulette > 0.0
		and game.item_field.presentation_snapshot().is_empty(), "A press while a stolen item's roulette rolls does nothing")
	_key(KEY_U, true)
	_frames(game, reel - ceili(0.8 / STEP))
	_check(player.item_roulette == 0.0 and player.item_trailed and _uses == 1,
		"A hold through a stolen item's landing trails it, as for a box prize")
	_key(KEY_U, false)
	game._physics_process(STEP)
	_check(_uses == 2 and player.item_name.is_empty() and not game.item_field.presentation_snapshot().is_empty(),
		"A stolen item works once its roulette lands")

	_ready_player(game)
	_box_item(player, "Turbo")
	game._pause_race()
	game._paused_at_msec -= 500
	game.resume_race()
	_check(absf(player.item_roulette - (Kart.ITEM_ROULETTE_TIME - 0.5)) < 0.1,
		"A pause takes its length off the roulette, as the HUD reel rolls on through it")
	game._pause_race()
	game._paused_at_msec -= 2000
	game.resume_race()
	_check(player.item_roulette == 0.0, "A roulette that ran out during a pause has landed on resume")

	game.queue_free()
	await create_timer(0.3).timeout


## Empties the player's hands and parks the kart, so each case starts alike.
func _ready_player(game: Node) -> void:
	_key(KEY_U, false)
	var player: Kart = game.karts[0]
	player.item_name = ""
	player.reserve_item_name = ""
	player.item_charges = 0
	player.item_trailed = false
	player.item_cooldown = 0.0
	player.item_roulette = 0.0
	player.boost_time = 0.0
	player.speed = 0.0
	player.progress = 20.0
	player._place_on_route(player.progress, 0.0)
	game.item_field.clear()
	game._physics_process(STEP)
	_uses = 0


## Hands the player an item box's prize, then names the item the case needs.
func _box_item(player: Kart, item: String) -> void:
	_check(player.give_item() and player.item_roulette == Kart.ITEM_ROULETTE_TIME, "The item box starts the roulette")
	player.item_name = item
	player.item_charges = 1


func _reel_frames() -> int:
	return ceili(Kart.ITEM_ROULETTE_TIME / STEP)


func _frames(game: Node, count: int) -> void:
	for frame in count:
		game._physics_process(STEP)


func _on_item_used(_item: String) -> void:
	_uses += 1


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
