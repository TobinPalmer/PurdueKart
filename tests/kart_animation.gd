extends SceneTree
## Kart and driver animation reads smoothly at 60 fps: authored motion keeps its speed through
## every key, a tap-drift settles its body yaw instead of snapping straight, and the driver acts
## out a drift without hiding the held prop or pushing a glove into the helmet.

const Kart := preload("res://racing/kart.gd")
const KartMotion := preload("res://racing/kart_motion.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const Presentation := preload("res://presentation.gd")
const CourseRoute := preload("res://map/course_route.gd")
const RaceHud := preload("res://ui/race_hud.gd")

const STEP := 1.0 / 60.0
const CLIPS := ["tuck_flip", "barrel_roll", "tail_whip", "wing_dip", "wing_sweep", "wing_pitch",
	"landing", "launch", "finish"]
## Half-width of the phase window that measures a slope on each side of a key.
const SLOPE_STEP := 1e-4
## A kink is a slope change at a key, in radians or metres per unit phase. A linear blend
## breaks by 1 to 3 rad per unit phase at the trick keys.
const KINK_LIMIT := 0.05
## The drift act never turns the head further than this in one frame, in radians.
const HEAD_STEP_LIMIT := 0.06
## The chase camera trails a drift's nose toward the outside of the slide by up to CHASE_TRAIL
## radians. From there at most PROP_HIDDEN of a held prop's area may hide behind the helmet.
const CHASE_TRAIL := 0.25
const PROP_HIDDEN := 0.3
## Cells per side of the grid that samples the prop's projected area.
const COVER_GRID := 24
## A glove point counts as inside a helmet sphere or ring within this share of its size, and
## inside any other helmet mesh once it is GLOVE_SKIN metres behind the nearest surface.
const GLOVE_DEPTH := 0.9
const GLOVE_SKIN := 0.015

var _failures := 0
## Vertex and normal arrays by mesh.
var _mesh_arrays := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_check_motion_curves()
	_check_drift_yaw_return()
	_check_drift_acting()
	_check_drift_clearance()
	quit(int(_failures > 0))


# A kart at speed on the long straight of a test loop, where a slide charges nothing.
func _straight_kart(kart: Kart = null) -> Kart:
	if kart == null:
		kart = Kart.new()
		root.add_child(kart)
	kart.setup(PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150), Vector3(110, 0, 150),
		Vector3(110, 0, 0)]), 0, Color.ORANGE, false)
	kart.progress = 35.0
	kart._recovery_progress = 35.0
	kart._place_on_route(35.0, 0.0)
	kart.speed = 20.0
	return kart


# Each clip passes through its keys, keeps one slope through every inner key, and leaves and
# meets the rest pose flat.
func _check_motion_curves() -> void:
	KartMotion.sample(CLIPS[0], 0.0)
	for clip: String in CLIPS:
		var rows: Array = KartMotion._clips.get(clip, [])
		_check(rows.size() >= 3, "Motion clip %s should load at least three keys" % clip)
		for i in rows.size():
			var row: Array = rows[i]
			var phase: float = row[0]
			var at: Array = KartMotion.sample(clip, phase)
			for channel in at.size():
				_check(absf(at[channel] - row[channel + 1]) < 1e-4,
					"Motion clip %s should pass through key %d on channel %d" % [clip, i, channel])
			var before: Array = KartMotion.sample(clip, maxf(phase - SLOPE_STEP, 0.0))
			var after: Array = KartMotion.sample(clip, minf(phase + SLOPE_STEP, 1.0))
			for channel in at.size():
				var leaving: float = (after[channel] - at[channel]) / SLOPE_STEP
				var arriving: float = (at[channel] - before[channel]) / SLOPE_STEP
				if i == 0:
					_check(absf(leaving) < KINK_LIMIT,
						"Motion clip %s should ease out of the rest pose on channel %d (slope %.3f)"
						% [clip, channel, leaving])
				elif i == rows.size() - 1:
					_check(absf(arriving) < KINK_LIMIT,
						"Motion clip %s should ease into the rest pose on channel %d (slope %.3f)"
						% [clip, channel, arriving])
				else:
					_check(absf(leaving - arriving) < KINK_LIMIT,
						"Motion clip %s should not kink at key %d on channel %d (%.3f then %.3f per phase)"
						% [clip, i, channel, arriving, leaving])


# A tap-drift, released before its first boost tier, eases its body yaw back over about 0.3 s.
# A charged release still snaps straight into its mini-turbo. Neither steps 8 degrees a frame.
func _check_drift_yaw_return() -> void:
	var kart := _straight_kart()
	for charge: float in [0.0, Kart.FULL_DRIFT_CHARGE]:
		var label := "tap-drift" if charge == 0.0 else "charged drift"
		_straight_kart(kart)
		for frame in 12:
			kart.drift_charge = maxf(kart.drift_charge, charge)
			kart.step(STEP, 1.0, 1.0, true, false, false)
		var slide := absf(kart._drift_yaw)
		_check(kart.drifting and slide > deg_to_rad(15.0),
			"A %s should yaw the body into the slide (%.1f deg)" % [label, rad_to_deg(slide)])
		var yaw := {}
		var largest_step := 0.0
		var previous: float = kart._drift_yaw
		var boost := 0.0
		var clear := true
		for frame in range(1, 21):
			kart.step(STEP, 1.0, 0.0, false, false, false)
			largest_step = maxf(largest_step, absf(kart._drift_yaw - previous))
			previous = kart._drift_yaw
			yaw[frame] = rad_to_deg(absf(kart._drift_yaw))
			boost = maxf(boost, kart.boost_time)
			clear = clear and kart.wall_impact == 0.0
		_check(clear, "The %s check should run clear of the rails" % label)
		_check(rad_to_deg(largest_step) < 8.0,
			"A %s release should not step the body yaw 8 deg in a frame (%.1f deg)" % [label, rad_to_deg(largest_step)])
		if charge == 0.0:
			_check(yaw[6] >= 0.4 * rad_to_deg(slide) and yaw[18] < 3.0,
				"A tap-drift should settle its yaw over 0.3 s, not snap (%.1f deg at 0.1 s, %.1f deg at 0.3 s)"
				% [yaw[6], yaw[18]])
		else:
			_check(boost > 0.0 and yaw[9] < 3.0,
				"A charged release should snap straight into its mini-turbo (%.1f deg at 0.15 s, boost %.2f)"
				% [yaw[9], boost])
	kart.free()


# The driver's look into the turn from the kart's nose: the torso's twist plus the helmet's turn.
func _look(kart: Kart) -> float:
	var torso := (kart._driver_rest.basis.inverse() * kart._driver.transform.basis).get_euler()
	var head := (kart._helmet_rest.basis.inverse() * kart._helmet.transform.basis).get_euler()
	return torso.y + head.y


# Through a drift the driver twists, leans and looks into the turn while the wheel works harder
# and the front tyres hold opposite lock against the slide. The act blends in over about 0.3 s,
# out over 0.2 s, follows a guest's turn-rate side too, and never steps the head more than
# HEAD_STEP_LIMIT in a frame.
func _check_drift_acting() -> void:
	var kart := _straight_kart()
	for side: float in [1.0, -1.0]:
		var label := "left" if side > 0.0 else "right"
		_straight_kart(kart)
		for frame in 30:
			kart._animate(STEP, 0.0)
		kart.drifting = true
		kart._drift_sign = side
		var head_step := 0.0
		var previous := _look(kart)
		for frame in range(1, 97):
			var steer := 0.0
			if frame > 72:
				kart.drifting = false
				kart._drift_sign = 0.0
			elif frame > 48:
				steer = -side
			elif frame > 24:
				steer = side
			kart._animate(STEP, steer)
			var look := _look(kart)
			head_step = maxf(head_step, absf(look - previous))
			previous = look
			var torso := (kart._driver_rest.basis.inverse() * kart._driver.transform.basis).get_euler()
			var wheel: float = kart._steering_wheel.rotation.y
			var tyre: float = kart._steering[0].rotation.y
			match frame:
				18:
					_check(kart._drift_act * side >= 0.9,
						"A %s drift should blend the driver's act in by 0.3 s (%.2f)" % [label, kart._drift_act])
				24:
					_check(absf(look - Kart.DRIFT_LOOK * side) < 0.02,
						"A %s drift should look %.2f rad into the turn (%.3f)" % [label, Kart.DRIFT_LOOK * side, look])
					_check(absf(torso.y - Kart.DRIFT_TWIST * side) < 0.01
						and absf(torso.z + Kart.DRIFT_LEAN * side) < 0.02,
						"A %s drift should twist the torso %.2f and lean it %.2f rad in (twist %.3f, lean %.3f)"
						% [label, Kart.DRIFT_TWIST * side, -Kart.DRIFT_LEAN * side, torso.y, torso.z])
				48, 72:
					_check(absf(wheel + steer * Kart.DRIFT_WHEEL_TURN) < 0.05,
						"Steering %+.0f through a %s drift should turn the wheel %.2f rad (%.3f)"
						% [steer, label, -steer * Kart.DRIFT_WHEEL_TURN, wheel])
					_check(tyre * side < -0.1,
						"Steering %+.0f through a %s drift should hold the front tyres against the slide (%.3f)"
						% [steer, label, tyre])
				78:
					_check(absf(kart._drift_act) > 0.3,
						"A %s drift's act should ease out rather than drop (%.2f at 0.1 s)" % [label, kart._drift_act])
				84:
					_check(kart._drift_act == 0.0,
						"A %s drift's act should settle within 0.2 s of the release (%.3f)" % [label, kart._drift_act])
		_check(head_step < HEAD_STEP_LIMIT,
			"A %s drift should not turn the head %.2f rad in a frame (%.3f)" % [label, HEAD_STEP_LIMIT, head_step])
		# A LAN guest never learns the drift direction and takes it from the turn rate instead.
		_straight_kart(kart)
		kart.drifting = true
		kart._drift_side = side
		for frame in 18:
			kart._animate(STEP, 0.0)
		_check(kart._drift_act * side >= 0.9,
			"A guest's %s drift should act out the turn-rate side (%.2f)" % [label, kart._drift_act])
	kart.free()


# Every roster driver holding a prop keeps both gloves out of the helmet and the prop in view
# of the chase camera on the road and through drifts both ways, steering either way.
func _check_drift_clearance() -> void:
	var kart := _straight_kart()
	var worst := 0.0
	var worst_at := ""
	for driver in DriverRoster.TOTAL:
		kart.set_driver_model(driver)
		var name := DriverRoster.name_for(driver)
		kart.item_name = "Turbo"
		Kart.update_item_visuals([kart])
		if is_instance_valid(kart._held_item):
			kart._held_item._process(RaceHud.ItemRing.SPIN_TIME)
		Kart.update_item_visuals([kart])
		if not kart._prop_in_hand():
			_check(false, "%s should take the prop in hand for the clearance check" % name)
			continue
		for side: float in [0.0, 1.0, -1.0]:
			for steer: float in [-1.0, 0.0, 1.0]:
				var label := "%s on the road steering %+.0f" % [name, steer] if side == 0.0 \
					else "%s in a %s drift steering %+.0f" % [name, "left" if side > 0.0 else "right", steer]
				kart.drifting = false
				kart._drift_sign = 0.0
				for frame in 40:
					kart._animate(STEP, 0.0)
				kart.drifting = side != 0.0
				kart._drift_sign = side
				for frame in 60:
					kart._animate(STEP, steer)
				var helmet := _parts(kart._helmet)
				var gloves := _glove_points(kart)
				var inside := 0
				for part: MeshInstance3D in helmet:
					var into_part := _kart_space(kart, part).affine_inverse()
					for point in gloves:
						if _inside_part(part, into_part * point):
							inside += 1
				_check(inside == 0, "%s should keep both gloves out of the helmet (%d points in)" % [label, inside])
				for trail: float in ([0.0] if side == 0.0 else [0.0, CHASE_TRAIL]):
					var hidden := _prop_hidden(kart, helmet, -trail * side)
					if hidden > worst:
						worst = hidden
						worst_at = label
					_check(hidden <= PROP_HIDDEN,
						"%s should keep the prop in view of the chase camera trailing %.2f rad (%.2f hidden)"
						% [label, trail, hidden])
	print("Most of a held prop hidden by a helmet: %.2f (%s)" % [worst, worst_at])
	kart.free()


func _kart_space(kart: Kart, node: Node3D) -> Transform3D:
	return kart._shell.transform * kart._shell_space(node)


func _parts(node: Node3D, skip: Node3D = null) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.is_visible_in_tree() and not (skip != null and skip.is_ancestor_of(part)):
			parts.append(part)
	return parts


func _vertices(mesh: Mesh) -> PackedVector3Array:
	return _arrays(mesh)[0]


func _arrays(mesh: Mesh) -> Array:
	if not _mesh_arrays.has(mesh):
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			points.append_array(vertices)
			if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array and arrays[Mesh.ARRAY_NORMAL].size() == vertices.size():
				normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			else:
				normals.resize(points.size())
		_mesh_arrays[mesh] = [points, normals]
	return _mesh_arrays[mesh]


# The far 40% of each arm's own vertices from its shoulder, in kart space: the hands and cuffs.
func _glove_points(kart: Kart) -> PackedVector3Array:
	var gloves := PackedVector3Array()
	for arm: Node3D in [kart._wheel_arm, kart._carry_arm]:
		var into_arm := _kart_space(kart, arm).affine_inverse()
		var points := PackedVector3Array()
		var reach := 0.0
		for part in _parts(arm, kart._carry_socket):
			var place := _kart_space(kart, part)
			for vertex in _vertices(part.mesh):
				var point := place * vertex
				points.append(point)
				reach = maxf(reach, (into_arm * point).length())
		for point in points:
			if (into_arm * point).length() >= reach * 0.6:
				gloves.append(point)
	return gloves


# Whether a point in a helmet part's own space lies inside it: exactly for spheres and rings, and
# for any other mesh by whether it sits behind the surface at the nearest vertex.
func _inside_part(part: MeshInstance3D, point: Vector3) -> bool:
	if part.mesh is SphereMesh:
		return point.length() < GLOVE_DEPTH * (part.mesh as SphereMesh).radius
	if part.mesh is TorusMesh:
		var ring := part.mesh as TorusMesh
		var middle := (ring.inner_radius + ring.outer_radius) * 0.5
		var tube := (ring.outer_radius - ring.inner_radius) * 0.5
		return Vector2(Vector2(point.x, point.z).length() - middle, point.y).length() < GLOVE_DEPTH * tube
	if not part.mesh.get_aabb().has_point(point):
		return false
	var arrays := _arrays(part.mesh)
	var vertices: PackedVector3Array = arrays[0]
	var normals: PackedVector3Array = arrays[1]
	var nearest := INF
	var closest := -1
	for i in vertices.size():
		var distance := vertices[i].distance_squared_to(point)
		if distance < nearest:
			nearest = distance
			closest = i
	# A mesh without normals is judged by its bounds alone.
	if closest < 0 or normals[closest] == Vector3.ZERO:
		return true
	return (point - vertices[closest]).dot(normals[closest].normalized()) < -GLOVE_SKIN


# The share of the held prop's projected area hidden behind nearer helmet parts, seen from the
# chase camera turned [param yaw] from the kart's nose. Each part is its projected convex hull.
func _prop_hidden(kart: Kart, helmet: Array[MeshInstance3D], yaw: float) -> float:
	var back := Presentation.CHASE_DISTANCE * CourseRoute.WORLD_SCALE / Kart.RACE_BODY_SCALE
	var up := Presentation.CHASE_HEIGHT * CourseRoute.WORLD_SCALE / Kart.RACE_BODY_SCALE
	var eye := Vector3(-back * sin(yaw), up, -back * cos(yaw))
	var camera := Transform3D(Basis.looking_at(Vector3.UP - eye), eye).affine_inverse()
	var props := []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for part in _parts(kart._held_item):
		var shape := _silhouette(camera * _kart_space(kart, part), part.mesh)
		props.append(shape)
		lo = lo.min(shape[2])
		hi = hi.max(shape[3])
	var blockers := []
	for part in helmet:
		blockers.append(_silhouette(camera * _kart_space(kart, part), part.mesh))
	var seen := 0
	var hidden := 0
	for i in COVER_GRID:
		for j in COVER_GRID:
			var cell := lo + (hi - lo) * Vector2((i + 0.5) / COVER_GRID, (j + 0.5) / COVER_GRID)
			var depth := INF
			for shape: Array in props:
				if _covers(shape, cell):
					depth = minf(depth, shape[1])
			if depth == INF:
				continue
			seen += 1
			for shape: Array in blockers:
				if shape[1] < depth and _covers(shape, cell):
					hidden += 1
					break
	return float(hidden) / maxf(seen, 1.0)


# A mesh's projected convex hull, mean depth and screen bounds through a camera-space transform.
func _silhouette(place: Transform3D, mesh: Mesh) -> Array:
	var points := PackedVector2Array()
	var depth := 0.0
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for vertex in _vertices(mesh):
		var point := place * vertex
		var screen := Vector2(point.x, point.y) / -point.z
		points.append(screen)
		depth -= point.z
		lo = lo.min(screen)
		hi = hi.max(screen)
	return [Geometry2D.convex_hull(points), depth / maxf(points.size(), 1.0), lo, hi]


func _covers(shape: Array, cell: Vector2) -> bool:
	var lo: Vector2 = shape[2]
	var hi: Vector2 = shape[3]
	return cell.x >= lo.x and cell.y >= lo.y and cell.x <= hi.x and cell.y <= hi.y \
		and Geometry2D.is_point_in_polygon(cell, shape[0])
