extends SceneTree
## Pennant Survival flies each kart's shields as two-tone pennants that tear away on a hit.

const Battle := preload("res://racing/battle_round.gd")
const Catalog := preload("res://racing/kart_catalog.gd")
const Kart := preload("res://racing/kart.gd")
const TICK := 1.0 / 60.0
## WCAG contrast the hoist band must keep against the paint it flies on.
const BAND_CONTRAST := 3.5

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(48213)
	_check_band_contrast()
	var game = load("res://main.tscn").instantiate()
	game.records_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.drivers_path = ""
	root.add_child(game)
	game.set_physics_process(false)

	game.ui.battle_requested.emit(Battle.Match.Mode.PENNANT, 1)
	_check(game.state == "grid" and game.karts.size() == game.BATTLE_GRID_SIZE, "Pennant Survival starts on the grid")
	for kart in game.karts:
		_check_rig(kart, Kart.PENNANTS)
	var target = game.karts[0]
	var flags: MultiMeshInstance3D = target._pennant_flags
	var drawn: Array[Node] = target._pennant_mast.find_children("*", "GeometryInstance3D", true, false)
	_check(drawn.size() == 1 and drawn[0] == flags, "The mast and its pennants make two draws")
	_check(flags.multimesh.mesh == Kart._pennant_cloth_mesh(target._chassis_color),
		"Pennants fly the kart's paint")
	var still: Transform3D = target._pennant_pose(0)
	target._visual_age += 0.2
	var pose: Transform3D = target._pennant_pose(0)
	# Each pennant runs along its own -z, so +x and +z here put its tip outboard of the mast and behind it.
	_check(not pose.is_equal_approx(still) and pose.basis.z.x > 0.5 and pose.basis.z.z > 0.3,
		"Pennants stream back and out from the mast and flutter")

	game._apply_item_hit(1, 0, 0.5, 0.5)
	_check_rig(target, Kart.PENNANTS - 1)
	_check(_flyers(game).size() == 1, "A lost shield tears its pennant away")
	await create_timer(Kart.PENNANT_TEAR_TIME + 0.25).timeout
	_check(_flyers(game).is_empty(), "A torn pennant blows away and frees itself")

	var rebuilt = game.karts[1]
	rebuilt.set_chassis(2, Catalog.TEAM_COLORS[3])
	_check_rig(rebuilt, Kart.PENNANTS)
	_check(rebuilt._pennant_flags.multimesh.mesh == Kart._pennant_cloth_mesh(Catalog.TEAM_COLORS[3])
		and _flyers(game).is_empty(), "A new body flies the same pennants in its new paint without tearing any")

	for shields in range(Kart.PENNANTS - 2, -1, -1):
		game.battle.rules.advance_time(Battle.Match.HIT_GUARD_SECONDS + 0.1)
		target.item_stagger = 0.0
		game._apply_item_hit(2, 0, 0.5, 0.5)
		_check(target.get_pennants() == shields, "Each qualifying hit tears one pennant")
	_check(not target.visible and target.get_pennants() == 0 and not target._pennant_mast.visible,
		"A knocked-out kart takes its mast down")
	_check(_flyers(game).size() == 2, "The last pennants fly on after the kart hides")

	for kart in game.karts:
		kart._bot = true
	game._physics_process(game.countdown + 0.01)
	for _tick in 240:
		game._physics_process(TICK)
	var matched := true
	for entry in game.battle.rules.get_standings():
		var kart = game.karts[entry.driver_id]
		matched = matched and kart.get_pennants() == entry.shields \
			and kart._pennant_flags.multimesh.visible_instance_count == entry.shields
	_check(matched, "Pennants follow every driver's shields while bots battle")

	game.ui.restart_requested.emit()
	for kart in game.karts:
		_check_rig(kart, Kart.PENNANTS)
	game.ui.menu_requested.emit()
	game.ui.battle_requested.emit(Battle.Match.Mode.CHECKPOINT, 1)
	var bare := true
	for kart in game.karts:
		bare = bare and kart.get_pennants() == 0 and kart._pennant_flags == null
	_check(bare, "Other battles fly no pennants")

	game.queue_free()
	await create_timer(0.15).timeout
	if _errors == 0:
		print("Kart pennant checks passed")
	quit(int(_errors > 0))


## Every team and garage paint flies a hoist band in one of the two band tones, clear of the paint.
func _check_band_contrast() -> void:
	var lowest := INF
	var toned := true
	for paint: Color in Catalog.TEAM_COLORS + Catalog.PAINTS.slice(1):
		var colors: PackedColorArray = Kart._pennant_cloth_mesh(paint).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var band := colors[0]
		var field := colors[colors.size() - 1]
		toned = toned and _near(field, paint) and (_near(band, Kart.PENNANT_DARK) or _near(band, Kart.PENNANT_LIGHT))
		lowest = minf(lowest, Kart._contrast(band, field))
	_check(toned, "Pennants fly the paint with a dark or light hoist band")
	_check(lowest >= BAND_CONTRAST, "Hoist bands stand out from every paint (lowest %.2f:1)" % lowest)


func _check_rig(kart, count: int) -> void:
	var flags: MultiMeshInstance3D = kart._pennant_flags
	var mast: MeshInstance3D = kart._pennant_mast
	_check(kart.get_pennants() == count and is_instance_valid(flags) and flags.multimesh.visible_instance_count == count
		and mast.visible == (count > 0) and mast.get_parent() == kart._shell
		and mast.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and flags.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Kart flies %d shadowless pennants on a mast on its body" % count)


func _flyers(game) -> Array:
	return game.world.get_children().filter(func(child: Node) -> bool:
		return child is MeshInstance3D and child.material_override == Kart._pennant_cloth)


## Vertex colours keep about eight bits a channel.
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		push_error(message)
