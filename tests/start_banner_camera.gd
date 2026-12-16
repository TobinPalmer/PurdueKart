extends SceneTree
## Through the countdown every player's view holds the whole start gantry sign over
## their kart, from each grid slot solo and split and in the time trial, without losing
## the kart. After the start the view eases back to the plain chase view with no jump
## and has let go by START_BANNER_RELEASE seconds.

const Main := preload("res://main.tscn")
const CourseCatalog := preload("res://map/course_catalog.gd")
const Presentation := preload("res://presentation.gd")
const STEP := 1.0 / 60.0
# Where the sign's ends and top and the kart's rear tyres may sit in a pane, in
# normalised view coordinates with y up, a hair outside the lines the framing aims for.
const SIGN_SIDE := 0.95
const SIGN_TOP := 0.91
const KART_BASE := -0.89
const KART_SIDE := 0.9
# The sign box and its two trims, as the campus builds them over the start.
const SIGN_BOXES: Array[Vector3] = [Vector3(10.95, 0.94, 0.53), Vector3(11.10, 0.07, 0.59)]
const SIGN_CORNERS := 24
# The most a view may move or turn in a frame while it lets go of the sign.
const RELEASE_STEP := 0.1
const RELEASE_TURN := 0.75

var _failures := 0
var _views := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	# The panes stretch to the window, so give the headless window the 16:9 shape the
	# game runs at.
	root.size = Vector2i(1280, 720)
	var game = Main.instantiate()
	game.records_path = ""
	game.drivers_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.audio.music_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	for course in CourseCatalog.titles().size():
		if course in CourseCatalog.RETIRED_COURSES:
			continue
		for players in [1, 2]:
			var mode := "solo" if players == 1 else "split"
			game.start_race(course, players)
			await process_frame
			await process_frame
			var corners := _sign_corners(game)
			_check(corners.size() == SIGN_CORNERS, "c%d: found %d start sign corners, not the sign and its two trims"
				% [course, corners.size()])
			for slot in range(0, game.karts.size() - players + 1, players):
				for i in players:
					game.karts[i].place_on_starting_grid(slot + i)
				_framed(game, corners, "c%d %s slot %d" % [course, mode, slot])
			for i in players:
				game.karts[i].place_on_starting_grid(i)
			_released(game, "c%d %s" % [course, mode])
		game.start_time_trial(course)
		await process_frame
		await process_frame
		_framed(game, _sign_corners(game), "c%d trial" % course)
	game.queue_free()
	await create_timer(0.4).timeout
	if _failures == 0:
		print("Start banner camera checks passed (%d views)" % _views)
	quit(int(_failures > 0))


# Each view on the grid holds the whole sign, its ends and top inside the lines, over
# its kart's rear tyres.
func _framed(game, corners: PackedVector3Array, tag: String) -> void:
	for i in game.cameras.size():
		_views += 1
		game.update_camera(i, 1.0)
		for frame in 3:
			game.update_camera(i, STEP)
		var camera: Camera3D = game.cameras[i]
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var behind := false
		for corner in corners:
			behind = behind or camera.is_position_behind(corner)
			var point := _ndc(camera, corner)
			lo = lo.min(point)
			hi = hi.max(point)
		_check(not corners.is_empty() and not behind and lo.x >= -SIGN_SIDE and hi.x <= SIGN_SIDE and hi.y <= SIGN_TOP,
			"%s view %d: the start sign spans x %+.2f..%+.2f with its top at %+.2f%s"
			% [tag, i, lo.x, hi.x, hi.y, ", partly behind the lens" if behind else ""])
		var kart: Node3D = game.karts[game._view_kart(i)]
		var toward := (camera.global_position - kart.position).slide(Vector3.UP).normalized()
		var base := _ndc(camera, kart.position + toward * Presentation.CHASE_BASE_SETBACK)
		_check(base.y >= KART_BASE and absf(base.x) <= KART_SIDE,
			"%s view %d: the kart's rear tyres sit at (%+.2f, %+.2f)" % [tag, i, base.x, base.y])


# From the front of the grid, the views frame the sign away from the chase view at the
# start, ease back without a jump and are exactly the chase view once the release ends.
func _released(game, tag: String) -> void:
	game.state = "race"
	game.elapsed = game.START_BANNER_RELEASE
	var chase: Array[Transform3D] = []
	for i in game.cameras.size():
		game.update_camera(i, 1.0)
		chase.append(game.cameras[i].global_transform)
	game.elapsed = 0.0
	var last: Array[Transform3D] = []
	var framed := false
	for i in game.cameras.size():
		game.update_camera(i, 1.0)
		last.append(game.cameras[i].global_transform)
		framed = framed or last[i].origin.distance_to(chase[i].origin) > 0.05 \
			or _turn(last[i], chase[i]) > 1.0
	_check(framed, "%s: the countdown view at the front of the grid is the plain chase view" % tag)
	var step := 0.0
	var turn := 0.0
	while game.elapsed < game.START_BANNER_RELEASE + 0.1:
		game.elapsed += STEP
		for i in game.cameras.size():
			game.update_camera(i, STEP)
			var now: Transform3D = game.cameras[i].global_transform
			step = maxf(step, now.origin.distance_to(last[i].origin))
			turn = maxf(turn, _turn(now, last[i]))
			last[i] = now
	_check(step <= RELEASE_STEP and turn <= RELEASE_TURN,
		"%s: letting go of the sign jumps the view %.3f m and %.2f° in a frame" % [tag, step, turn])
	for i in game.cameras.size():
		_check(last[i].origin.distance_to(chase[i].origin) < 0.001 and _turn(last[i], chase[i]) < 0.05,
			"%s view %d: the view is not the chase view %.1f s after the start" % [tag, i, game.elapsed])


func _turn(a: Transform3D, b: Transform3D) -> float:
	# Quaternion roundoff can report a nonzero angle even for identical poses.
	if a.basis == b.basis:
		return 0.0
	return rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))


func _ndc(camera: Camera3D, point: Vector3) -> Vector2:
	var size := camera.get_viewport().get_visible_rect().size
	var screen := camera.unproject_position(point)
	return Vector2(screen.x / size.x * 2.0 - 1.0, 1.0 - screen.y / size.y * 2.0)


# Corners of the sign box and its trims over the start of the route, from the meshes
# the campus built.
func _sign_corners(game) -> PackedVector3Array:
	var corners := PackedVector3Array()
	var start: Vector3 = game.campus.route[0]
	for mesh: MeshInstance3D in game.campus.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.mesh as BoxMesh
		if box == null or mesh.is_queued_for_deletion() or mesh.global_position.distance_to(start) > 12.0:
			continue
		if not SIGN_BOXES.any(func(size: Vector3) -> bool: return box.size.is_equal_approx(size)):
			continue
		var aabb := box.get_aabb()
		for k in 8:
			corners.append(mesh.global_transform * aabb.get_endpoint(k))
	return corners
