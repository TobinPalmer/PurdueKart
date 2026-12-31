extends SceneTree
## A kart fades or hides from a view whose camera comes close to it, never from the view
## that follows it, and goes back exactly as it was once the camera is clear of it.

const Main := preload("res://main.tscn")
const Presentation := preload("res://presentation.gd")
const Kart := preload("res://racing/kart.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	var game = Main.instantiate()
	game.records_path = ""
	game.drivers_path = ""
	game.graphics_path = ""
	game.handling_path = ""
	game.audio.music_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	# Forward+ fades through GeometryInstance3D.transparency; other renderers only hide.
	# The flag is only switched around the checks, leaving the race setup to the renderer
	# the test really runs on.
	var renderer_forward_plus: bool = game.presentation._forward_plus
	for forward_plus: bool in [true, false]:
		var label := "Forward+" if forward_plus else "Hide-only"
		await _start(game, 1)
		game.presentation._forward_plus = forward_plus
		_solo(game, label, forward_plus)
		_unseen(game, label)
		game.presentation._forward_plus = renderer_forward_plus
		await _start(game, 2)
		game.presentation._forward_plus = forward_plus
		_split(game, label)
		game.presentation._forward_plus = renderer_forward_plus
		await _start(game, 4)
		game.presentation._forward_plus = forward_plus
		_quarters(game, label)
		game.presentation._forward_plus = renderer_forward_plus
	await create_timer(0.45).timeout
	game.queue_free()
	await create_timer(0.40).timeout
	quit(int(_failures > 0))


func _start(game, players: int) -> void:
	game.start_race(0, players)
	await process_frame
	await process_frame
	for i in game.cameras.size():
		game.update_camera(i, 1.0)


# Only a kart well behind every view skips poses, and no time is lost when it does.
func _unseen(game, label: String) -> void:
	var camera: Camera3D = game.cameras[0]
	var rival = game.karts[1]
	var ahead := -camera.global_basis.z
	var home: Vector3 = rival.global_position
	Kart.view_points[0] = camera.global_position
	Kart.view_facings[0] = ahead
	for spot: Array in [[60.0, false], [-20.0, false], [-60.0, true]]:
		rival.global_position = camera.global_position + ahead * float(spot[0])
		_check(rival._behind_views() == spot[1], "%s: a kart %.0f m ahead of the only view is judged wrongly" % [label, spot[0]])
	var age: float = rival._visual_age
	for tick in 30:
		rival.animate_remote(1.0 / 60.0)
	rival.global_position = camera.global_position + ahead * 10.0
	rival.animate_remote(1.0 / 60.0)
	_check(is_equal_approx(rival._visual_age - age, 31.0 / 60.0), "%s: an unseen kart's pose should catch up when seen" % label)
	rival.global_position = home


# With four views, a rival against one camera goes from that view alone.
func _quarters(game, label: String) -> void:
	_check(game.cameras.size() == 4, "%s quarters: four players should have four views" % label)
	var rival: Node3D = game.karts[6]
	var before := _snapshot(rival)
	for near in game.cameras.size():
		# The other cameras stand back from the rival and look at it.
		for view in game.cameras.size():
			var camera: Camera3D = game.cameras[view]
			camera.global_position = Vector3(view * 60.0, 40.0, 0.0)
			camera.look_at(camera.global_position + Vector3.FORWARD)
		_place(rival, game.cameras[near], 1.0)
		for view in game.cameras.size():
			if view != near:
				var camera: Camera3D = game.cameras[view]
				camera.global_position = rival.global_position + Vector3(6.0, 3.0, view * 2.0)
				camera.look_at(rival.global_position)
		game._process(0.0)
		for view in game.cameras.size():
			_check(_gone(rival, game.cameras[view]) == (view == near),
				"%s quarters: a rival against view %d's camera shows wrongly in view %d" % [label, near, view])
	game.presentation.restore_near_karts()
	_check(_untouched(rival, before), "%s quarters: the rival is not back as it was" % label)


func _solo(game, label: String, forward_plus: bool) -> void:
	var camera: Camera3D = game.cameras[0]
	var own: Node3D = game.karts[0]
	var rival: Node3D = game.karts[1]
	var before := _snapshot(rival)
	var own_before := _snapshot(own)
	_check(not before.is_empty(), "%s solo: the rival has no meshes to fade" % label)
	_place(rival, camera, 1.0)
	game._process(0.0)
	_check(_gone(rival, camera), "%s solo: a rival 1.0 m from the camera still shows" % label)
	if forward_plus:
		_place(rival, camera, 1.7)
		game._process(0.0)
		_check(_half_faded(rival, before), "%s solo: a rival 1.7 m from the camera is not half faded" % label)
	_place(rival, camera, 2.4)
	game._process(0.0)
	_check(_untouched(rival, before), "%s solo: a rival 2.4 m from the camera is not back as it was" % label)
	_place(rival, camera, 1.0)
	game._process(0.0)
	game.presentation.restore_near_karts()
	_check(_untouched(rival, before), "%s solo: restore_near_karts left the rival changed" % label)
	# However close the camera comes, the kart it follows never fades from its view.
	_place(rival, camera, 8.0)
	for gap: float in [1.0, 0.3]:
		_place(own, camera, gap)
		game._process(0.0)
		_check(_untouched(own, own_before), "%s solo: the followed kart faded %.1f m from its own camera" % [label, gap])


func _split(game, label: String) -> void:
	var top: Camera3D = game.cameras[0]
	var bottom: Camera3D = game.cameras[1]
	var p1: Node3D = game.karts[0]
	var rival: Node3D = game.karts[2]
	var before := _snapshot(rival)
	var p1_before := _snapshot(p1)
	game._process(0.0)
	_check(top.cull_mask & Presentation.ONLY_VIEW_LAYERS[1] == 0 and top.cull_mask & Presentation.ONLY_VIEW_LAYERS[0] != 0
		and bottom.cull_mask & Presentation.ONLY_VIEW_LAYERS[0] == 0 and bottom.cull_mask & Presentation.ONLY_VIEW_LAYERS[1] != 0
		and (top.cull_mask | bottom.cull_mask) & Presentation.NO_VIEW_LAYER == 0,
		"%s split: the views' cull masks do not keep each view's hidden karts apart" % label)
	# Near the top camera while the bottom one sees it from 8 m: hidden from the top view
	# alone, and drawn solid in the bottom view.
	_place(rival, top, 1.0)
	_watch(bottom, rival, 8.0, top.global_basis.x)
	game._process(0.0)
	_check(_hidden_in(rival, top), "%s split: a rival 1.0 m from the top camera shows in the top view" % label)
	_check(_drawn_in(rival, bottom, before), "%s split: the top camera thinned a rival out of the bottom view" % label)
	_place(rival, top, 2.4)
	game._process(0.0)
	_check(_untouched(rival, before), "%s split: a rival 2.4 m from the top camera is not back as it was" % label)
	# With the bottom camera turned away, the top view may fade it or hide it.
	_place(rival, top, 1.0)
	_watch(bottom, rival, 8.0, top.global_basis.x)
	bottom.look_at(bottom.global_position * 2.0 - _center(rival), Vector3.UP)
	game._process(0.0)
	_check(_gone(rival, top), "%s split: a rival 1.0 m from the top camera shows while the bottom view looks away" % label)
	_place(rival, top, 3.0)
	game._process(0.0)
	_check(_untouched(rival, before), "%s split: a rival 3.0 m from the top camera is not back as it was" % label)
	# P1's kart near the bottom camera hides from the bottom view only, never from P1's.
	_watch(bottom, p1, 1.0, p1.global_basis.x)
	game._process(0.0)
	_check(_hidden_in(p1, bottom), "%s split: P1's kart 1.0 m from the bottom camera shows in the bottom view" % label)
	_check(_drawn_in(p1, top, p1_before), "%s split: the bottom camera hid P1's kart from P1's own view" % label)
	_place(p1, top, 0.3)
	game._process(0.0)
	_check(_drawn_in(p1, top, p1_before), "%s split: P1's kart faded 0.3 m from its own camera" % label)
	_watch(bottom, p1, 3.0, p1.global_basis.x)
	game._process(0.0)
	_check(_untouched(p1, p1_before), "%s split: P1's kart 3.0 m from the bottom camera is not back as it was" % label)


# Sets `kart` square to the camera's heading on its view axis, with the nearest point of
# its box `gap` metres from the lens.
func _place(kart: Node3D, camera: Camera3D, gap: float) -> void:
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	var basis := Basis(Vector3.UP, atan2(-forward.x, -forward.z))
	var low := 0.0
	var high := 20.0
	for i in 48:
		var along := (low + high) * 0.5
		_put(kart, eye + forward * along, basis)
		if _gap(kart, eye) < gap:
			low = along
		else:
			high = along
	_put(kart, eye + forward * high, basis)


# Moves `camera` out along `side` from the kart until the kart's box is `gap` metres
# from the lens, looking at the middle of the box.
func _watch(camera: Camera3D, kart: Node3D, gap: float, side: Vector3) -> void:
	var center := _center(kart)
	var out := (side.normalized() + Vector3.UP * 0.35).normalized()
	var low := 0.0
	var high := 20.0
	for i in 48:
		var along := (low + high) * 0.5
		if _gap(kart, center + out * along) < gap:
			low = along
		else:
			high = along
	camera.look_at_from_position(center + out * high, center, Vector3.UP)


func _put(kart: Node3D, center: Vector3, basis: Basis) -> void:
	kart.global_transform = Transform3D(basis, kart.global_position)
	kart.global_position += center - _center(kart)


func _box(kart: Node3D) -> Transform3D:
	var shell := kart.get(&"_shell") as Node3D
	return (shell if shell != null else kart).global_transform


func _center(kart: Node3D) -> Vector3:
	return _box(kart) * Presentation.KART_BOX.get_center()


func _gap(kart: Node3D, eye: Vector3) -> float:
	var box := _box(kart)
	var local := (box.affine_inverse() * eye).clamp(Presentation.KART_BOX.position, Presentation.KART_BOX.end)
	return eye.distance_to(box * local)


func _meshes(node: Node, found: Array[GeometryInstance3D]) -> Array[GeometryInstance3D]:
	for child in node.get_children():
		if child is Node3D and (child as Node3D).top_level:
			continue
		if child is GeometryInstance3D:
			found.append(child)
		_meshes(child, found)
	return found


func _kart_meshes(kart: Node3D) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	return _meshes(kart, found)


func _snapshot(kart: Node3D) -> Dictionary:
	var meshes := {}
	for mesh in _kart_meshes(kart):
		meshes[mesh.get_instance_id()] = [mesh.layers, mesh.transparency]
	return meshes


func _untouched(kart: Node3D, before: Dictionary) -> bool:
	for mesh in _kart_meshes(kart):
		var was: Array = before.get(mesh.get_instance_id(), [])
		if was.is_empty() or mesh.layers != was[0] or mesh.transparency != was[1]:
			return false
	return true


func _gone(kart: Node3D, camera: Camera3D) -> bool:
	for mesh in _kart_meshes(kart):
		if mesh.transparency < 0.99 and mesh.layers & camera.cull_mask != 0:
			return false
	return true


func _hidden_in(kart: Node3D, camera: Camera3D) -> bool:
	for mesh in _kart_meshes(kart):
		if mesh.layers & camera.cull_mask != 0:
			return false
	return true


func _drawn_in(kart: Node3D, camera: Camera3D, before: Dictionary) -> bool:
	for mesh in _kart_meshes(kart):
		var was: Array = before.get(mesh.get_instance_id(), [])
		if was.is_empty() or mesh.layers & camera.cull_mask == 0 or mesh.transparency != was[1]:
			return false
	return true


func _half_faded(kart: Node3D, before: Dictionary) -> bool:
	for mesh in _kart_meshes(kart):
		var was: Array = before.get(mesh.get_instance_id(), [])
		if was.is_empty() or mesh.layers != was[0] or absf(mesh.transparency - 0.5) > 0.05:
			return false
	return true
