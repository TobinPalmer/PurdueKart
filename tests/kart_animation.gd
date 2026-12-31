extends SceneTree
## Kart and driver animation reads smoothly at 60 fps: authored motion keeps its speed through
## every key, a tap-drift settles its body yaw instead of snapping straight, and the driver acts
## out a drift without hiding the held prop or pushing a glove into the helmet.
##
## Every driver's acting is fitted to its rig. Through the finish cheer, wave and slump and the
## spin and tumble flails no glove goes into the head, the raised hands stay beside the head
## rather than ahead of it, and the face stays in view of the head-on, finish and garage cameras.
## The head turns to the rig's look limit and no further, without sinking into the shoulders, and
## all round the daze after a hit it sways and rolls without meeting a glove or the shoulders.
## Reshaped rigs (bigger heads, short arms, broad shoulders, giants and babies) and test shapes
## still fit, and fists held up to the face, a glove in the head and a beak turned into the
## shoulders show the checks catch what they look for.

const Kart := preload("res://racing/kart.gd")
const KartMotion := preload("res://racing/kart_motion.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const Presentation := preload("res://presentation.gd")
const CourseRoute := preload("res://map/course_route.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const DriverFit := preload("res://racing/driver_fit.gd")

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
## At most FACE_HIDDEN of the face samples turned toward a camera may hide behind the arms. The face
## is the front of the head: vertices within FACE_CONE (a cosine) of straight ahead from the head's
## middle, thinned to FACE_SAMPLES.
const FACE_HIDDEN := 0.03
const FACE_CONE := 0.5
const FACE_SAMPLES := 600
## A raised glove's middle stays within HAND_AHEAD metres forward of the head joint.
const HAND_AHEAD := 0.05
## Every roster driver cheers with both hands beside its head at this elevation or higher (deg).
const CHEER_LOWEST := 15.0
## The frames checked in each act: the cheer's pump extremes and head bounce, the wave's sway
## extremes, the slump mid-shake and once its shake is over, and each flail's beat extremes. Each
## flail is over by its END. Gloves are checked on every frame up to the last one listed.
const CHEER_FRAMES: Array[int] = [34, 41, 48]
const WAVE_FRAMES: Array[int] = [40, 52]
const SLUMP_FRAMES: Array[int] = [60, 126]
const SPIN_FRAMES: Array[int] = [13, 18, 23, 28, 33]
const TUMBLE_FRAMES: Array[int] = [17, 21, 36, 39]
const SPIN_END := 46
const TUMBLE_END := 56
## Cameras in kart space: the head-on portrait eye, and the garage camera looking from MENU_EYE at
## MENU_TARGET with the turntable turned MENU_TURNS radians off the nose. Orthographic sight lines
## run SIGHT metres back from the face.
const HEAD_ON := Vector3(0.0, 1.35, 4.2)
const MENU_EYE := Vector3(3.1, 2.43, 5.8)
const MENU_TARGET := Vector3(0.0, 0.61, 0.0)
const MENU_TURNS: Array[float] = [0.32, 0.56]
const SIGHT := 10.0
## Vertices are binned GRID_DIVISIONS cells to a mesh's longest side and searched GRID_RINGS cells
## out for the nearest before scanning them all.
const GRID_DIVISIONS := 24.0
const GRID_RINGS := 4
## The look check asks for more turn than any rig allows. Turning the head out to its limit in
## LOOK_SWEEP strides, at most LOOK_SUNK of its LOOK_SAMPLES points may sink LOOK_SKIN metres into
## the body where they didn't at rest.
const LOOK_PUSH := 2.0
const LOOK_SWEEP := 0.2
const LOOK_SAMPLES := 1500
const LOOK_SKIN := 0.03
const LOOK_SUNK := 0.02
## A sunk point is confirmed along these rays, by a majority. They miss the meshes' own axes and seams.
const ENCLOSING_RAYS: Array[Vector3] = [Vector3(0.013, 1.0, 0.007), Vector3(1.0, 0.011, 0.017), Vector3(-0.3, 0.2, -0.9)]
## The daze is checked at DAZE_PHASES points round its sway, steering each way and straight.
const DAZE_PHASES := 12
## Reshaped rigs and the scale each applies. The procedural Lottie and the older Frosh model are
## reshaped every way, and Tank is also broadened. A huge head can leave a hand no clear way up
## beside it, so its acts may take the clearest poses tried.
enum Reshape { STOCK, BIG_HEAD, HUGE_HEAD, SHORT_ARMS, BROAD, GIANT, BABY }
const VARIANT_NAMES: Array[String] = ["", "big head", "huge head", "short arms", "broad", "giant", "baby"]
const VARIANT_SCALES: Array[float] = [1.0, 1.15, 1.35, 0.85, 1.3, 1.25, 0.8]
const VARIANT_DRIVERS: Array[int] = [1, 6]
const BROAD_DRIVER := 10
## Fists held up to the face sit FIST_AHEAD metres in front of its middle, FIST_APART apart.
const FIST_AHEAD := 0.12
const FIST_APART := 0.1

var _failures := 0
## Vertex and normal arrays, vertex grids and triangle shapes by mesh.
var _mesh_arrays := {}
var _grids := {}
var _solids := {}
var _shapes := {}
## The worst value of each acting measure over the rigs, as [value, where].
var _worst := {}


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
	_check_fitted_acting()
	_check_fit_negatives()
	_check_fit_shapes()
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
		if (part.mesh != null and part.is_visible_in_tree() and not (skip != null and skip.is_ancestor_of(part))
				and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY):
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
	var closest := _nearest(part.mesh, point)
	# A mesh without normals is judged by its bounds alone.
	if closest < 0 or normals[closest] == Vector3.ZERO:
		return true
	return (point - vertices[closest]).dot(normals[closest].normalized()) < -GLOVE_SKIN


# The index of the mesh vertex nearest a point in its space, searching the vertex grid outward
# ring by ring until no nearer vertex can lie further out.
func _nearest(mesh: Mesh, point: Vector3) -> int:
	var vertices := _vertices(mesh)
	var grid := _grid(mesh)
	var size: float = grid[0]
	var cells: Dictionary = grid[1]
	var home := Vector3i((point / size).floor())
	var nearest := INF
	var closest := -1
	for ring in GRID_RINGS + 1:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var shell := absi(x) == ring or absi(y) == ring
				var z := -ring
				while z <= ring:
					var cell: Array = cells.get(home + Vector3i(x, y, z), [])
					for index: int in cell:
						var distance := vertices[index].distance_squared_to(point)
						if distance < nearest:
							nearest = distance
							closest = index
					z += 1 if shell else 2 * ring
		if closest >= 0 and nearest <= pow(ring * size, 2.0):
			return closest
	for i in vertices.size():
		var distance := vertices[i].distance_squared_to(point)
		if distance < nearest:
			nearest = distance
			closest = i
	return closest


# A mesh's vertex indices binned by cell, as [cell size, cells].
func _grid(mesh: Mesh) -> Array:
	if not _grids.has(mesh):
		var size := maxf(mesh.get_aabb().get_longest_axis_size() / GRID_DIVISIONS, 0.0001)
		var cells := {}
		var vertices := _vertices(mesh)
		for i in vertices.size():
			var key := Vector3i((vertices[i] / size).floor())
			if cells.has(key):
				(cells[key] as Array).append(i)
			else:
				cells[key] = [i]
		_grids[mesh] = [size, cells]
	return _grids[mesh]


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


# Every roster driver, and Lottie, Frosh and Tank reshaped, acts out the finish and the hit flails in
# the poses fitted to its rig, and turns its head to the rig's limit.
func _check_fitted_acting() -> void:
	var started := Time.get_ticks_msec()
	var kart := _straight_kart()
	DriverFit.settle_all()
	DriverFit._fits.clear()
	var rigs: Array[Vector2i] = []
	for driver in DriverRoster.TOTAL:
		rigs.append(Vector2i(driver, Reshape.STOCK))
	for driver in VARIANT_DRIVERS:
		for variant in range(1, Reshape.size()):
			rigs.append(Vector2i(driver, variant))
	rigs.append(Vector2i(BROAD_DRIVER, Reshape.BROAD))
	# Every rig mounts before any is posed, so the solves run alongside the mounts as they do when a
	# field of new drivers lines up.
	var reading := 0.0
	var mounting := Time.get_ticks_usec()
	for rig in rigs:
		_mount(kart, rig.x, rig.y)
		reading += kart._fit.read_ms
	var mounted := (Time.get_ticks_usec() - mounting) / 1000.0
	var settling := Time.get_ticks_usec()
	DriverFit.settle_all()
	print("Fitted %d rigs: mounted in %.0f ms (%.0f ms reading meshes), solves settled %.0f ms later"
		% [rigs.size(), mounted, reading, (Time.get_ticks_usec() - settling) / 1000.0])
	for rig in rigs:
		_check_rig(kart, rig.x, rig.y)
	print("Fitted acting checked in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	for metric: String in _worst:
		print("Worst %s: %.3f (%s)" % [metric, _worst[metric][0], _worst[metric][1]])
	kart.free()


# Mounts [param driver] reshaped by [param variant] and fits its acting.
func _mount(kart: Kart, driver: int, variant: int) -> void:
	kart._driver_model = driver
	kart._mount_driver()
	if variant == Reshape.STOCK:
		return
	var size := VARIANT_SCALES[variant]
	match variant:
		Reshape.BIG_HEAD, Reshape.HUGE_HEAD:
			kart._helmet.scale *= size
		Reshape.SHORT_ARMS:
			kart._wheel_arm.scale *= size
			kart._carry_arm.scale *= size
		Reshape.BROAD:
			# The body widens and the shoulders move out with it. The head and arms keep their size.
			var widen := Transform3D(Basis.from_scale(Vector3(size, 1.0, 1.0)), Vector3.ZERO)
			var joints: Array[Node3D] = [kart._helmet, kart._wheel_arm, kart._carry_arm]
			var widened: Array[MeshInstance3D] = []
			for part: MeshInstance3D in kart._driver.find_children("*", "MeshInstance3D", true, false):
				var skip := false
				for joint in joints:
					skip = skip or part == joint or joint.is_ancestor_of(part) or part.is_ancestor_of(joint)
				for other in widened:
					skip = skip or other.is_ancestor_of(part)
				if not skip:
					widened.append(part)
			for part in widened:
				_place(part, kart._driver, widen * DriverFit._space(part, kart._driver))
			for arm: Node3D in [kart._wheel_arm, kart._carry_arm]:
				var shoulder := DriverFit._space(arm, kart._driver)
				shoulder.origin.x *= size
				_place(arm, kart._driver, shoulder)
		Reshape.GIANT, Reshape.BABY:
			for child in kart._driver.get_children():
				if child is Node3D:
					(child as Node3D).transform = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO) \
						* (child as Node3D).transform
	kart._store_rig_rest()


# Moves [param node] to [param place] in the space of [param top], one of its ancestors.
func _place(node: Node3D, top: Node3D, place: Transform3D) -> void:
	node.transform = DriverFit._space(node.get_parent() as Node3D, top).affine_inverse() * place


func _label(driver: int, variant: int) -> String:
	var label := "%d %s" % [driver, DriverRoster.SLUGS[driver]]
	return label if variant == Reshape.STOCK else "%s (%s)" % [label, VARIANT_NAMES[variant]]


# Settles the driver at rest with no hit, finish act or drift playing. Every act starts its sways at
# the same point, whatever ran before it.
func _rest(kart: Kart) -> void:
	kart._clear_hit_reaction()
	kart._visual_age = 0.0
	kart._hit_age = 0.0
	kart._hit_launch = Vector4.ZERO
	kart._hit_spin = Vector4.ZERO
	kart._finish_motion = 0.0
	kart._visual_finished = false
	kart.drifting = false
	kart._drift_sign = 0.0
	kart._drift_side = 0.0
	kart._drift_act = 0.0
	kart._drift_yaw = 0.0
	kart._drift_visual = false
	kart._drift_hop = 0.0
	kart._drift_squash = 0.0
	kart._launch_motion = 0.0
	kart._landing_motion = 0.0
	kart._trick_pose = 0.0
	kart._driver.transform = kart._driver_rest
	kart._helmet.transform = kart._helmet_rest
	kart._wheel_arm.basis = kart._wheel_arm_rest
	kart._carry_arm.basis = kart._carry_arm_rest
	kart._wheel_arm_pose = Vector3.ZERO
	kart._carry_arm_pose = Vector3.ZERO
	kart._head_turn = 0.0
	for frame in 4:
		kart.animate_stopped(STEP)


# What the acting checks measure on the rig at rest: each glove as [arm, the far 40% of the arm's
# own vertices from its shoulder in arm space, their bounds, their middle], the arm meshes that can
# hide the face, the helmet meshes, the face as [points, normals] and the head's points in helmet
# space, and the body meshes the head can sink into.
func _rig(kart: Kart) -> Dictionary:
	var gloves := []
	var blockers: Array[MeshInstance3D] = []
	for arm: Node3D in [kart._wheel_arm, kart._carry_arm]:
		var points := PackedVector3Array()
		var reach := 0.0
		for part in _parts(arm, kart._carry_socket):
			blockers.append(part)
			var placed := DriverFit._space(part, arm) * _vertices(part.mesh)
			points.append_array(placed)
			for point in placed:
				reach = maxf(reach, point.length())
		var glove := PackedVector3Array()
		var middle := Vector3.ZERO
		for point in points:
			if point.length() >= reach * 0.6:
				glove.append(point)
				middle += point
		if glove.is_empty():
			continue
		var bounds := AABB(glove[0], Vector3.ZERO)
		for point in glove:
			bounds = bounds.expand(point)
		gloves.append([arm, glove, bounds, middle / glove.size()])
	var helmet := _parts(kart._helmet)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for part in helmet:
		var place := DriverFit._space(part, kart._helmet)
		var arrays := _arrays(part.mesh)
		var vertices: PackedVector3Array = arrays[0]
		var directions: PackedVector3Array = arrays[1]
		points.append_array(place * vertices)
		normals.append_array(Transform3D(place.basis.inverse().transposed(), Vector3.ZERO) * directions)
	var face_points := PackedVector3Array()
	var face_normals := PackedVector3Array()
	if not points.is_empty():
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		var middle := bounds.get_center()
		var forward := (kart._shell_space(kart._helmet).basis.inverse() * Vector3.BACK).normalized()
		var front: Array[int] = []
		for i in points.size():
			if normals[i] != Vector3.ZERO and (points[i] - middle).normalized().dot(forward) >= FACE_CONE:
				front.append(i)
		var stride := maxi(ceili(front.size() / float(FACE_SAMPLES)), 1)
		for i in range(0, front.size(), stride):
			face_points.append(points[front[i]])
			face_normals.append(normals[front[i]].normalized())
	var body: Array[MeshInstance3D] = []
	for part in _parts(kart._driver, kart._helmet):
		if not kart._carry_socket.is_ancestor_of(part):
			body.append(part)
	return {"gloves": gloves, "blockers": blockers, "helmet": helmet, "face": [face_points, face_normals],
		"head": _head_points(kart._helmet), "body": body}


# The vertices of a head's meshes in its own space, thinned to about LOOK_SAMPLES.
func _head_points(head: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for part in _parts(head):
		points.append_array(DriverFit._space(part, head) * _vertices(part.mesh))
	var thinned := PackedVector3Array()
	var stride := maxi(ceili(points.size() / float(LOOK_SAMPLES)), 1)
	for i in range(0, points.size(), stride):
		thinned.append(points[i])
	return thinned


# How many glove points sit inside the head. Helmet parts nowhere near a glove are skipped.
func _gloves_in_head(kart: Kart, rig: Dictionary) -> int:
	var inside := 0
	for glove: Array in rig.gloves:
		var place := _kart_space(kart, glove[0])
		var box: AABB = glove[2]
		var cloud: PackedVector3Array = glove[1]
		var bounds := place * box
		var points := place * cloud
		for part: MeshInstance3D in rig.helmet:
			var part_place := _kart_space(kart, part)
			if not (part_place * part.mesh.get_aabb()).intersects(bounds):
				continue
			for point in part_place.affine_inverse() * points:
				if _inside_part(part, point):
					inside += 1
	return inside


# How far a glove's middle is forward of the head joint, in metres.
func _hand_ahead(kart: Kart, glove: Array) -> float:
	var middle: Vector3 = glove[3]
	return (DriverFit._space(glove[0], kart._driver) * middle).z - DriverFit._space(kart._helmet, kart._driver).origin.z


# The share of the face turned toward a camera that the arms hide. A perspective camera sits at
# [param eye] in kart space; an orthographic one looks back along [param eye] from far off.
func _face_hidden(kart: Kart, rig: Dictionary, eye: Vector3, ortho: bool) -> float:
	var face: Array = rig.face
	var samples: PackedVector3Array = face[0]
	var facing: PackedVector3Array = face[1]
	var place := _kart_space(kart, kart._helmet)
	var points := place * samples
	var normals := Transform3D(place.basis.inverse().transposed(), Vector3.ZERO) * facing
	var toward := eye.normalized()
	var ends := Transform3D(Basis.IDENTITY, toward * SIGHT) * points if ortho else PackedVector3Array()
	var state := PackedByteArray()
	state.resize(points.size())
	var seen := 0
	for i in points.size():
		if normals[i].dot(toward if ortho else eye - points[i]) > 0.0:
			state[i] = 1
			seen += 1
	var hidden := 0
	for part: MeshInstance3D in rig.blockers:
		var into := _kart_space(kart, part).affine_inverse()
		var shape := _shape(part.mesh)
		var froms := into * points
		var tos := into * ends if ortho else PackedVector3Array()
		var to := into * eye
		for i in points.size():
			if state[i] == 1 and not shape.intersect_segment(froms[i], tos[i] if ortho else to).is_empty():
				state[i] = 2
				hidden += 1
	return float(hidden) / maxf(seen, 1.0)


func _shape(mesh: Mesh) -> TriangleMesh:
	if not _shapes.has(mesh):
		var shape := TriangleMesh.new()
		shape.create_from_faces(mesh.get_faces())
		_shapes[mesh] = shape
	return _shapes[mesh]


# The finish cameras either side of the kart and the garage camera at each turntable angle, as
# [eye or sight direction in kart space, orthographic].
func _side_views() -> Array:
	var views := []
	var size := CourseRoute.WORLD_SCALE / Kart.RACE_BODY_SCALE
	for side: float in [1.0, -1.0]:
		views.append([Vector3(side * Presentation.FINISH_SIDE, Presentation.FINISH_HEIGHT, Presentation.FINISH_AHEAD)
			* size, false])
	for turn in MENU_TURNS:
		views.append([Basis(Vector3.UP, turn) * (MENU_EYE - MENU_TARGET), true])
	return views


func _view_name(view: int) -> String:
	match view:
		0:
			return "the left finish camera"
		1:
			return "the right finish camera"
	return "the garage camera %.2f rad round" % MENU_TURNS[view - 2]


# Keeps the worst value of a measure over the rigs: the highest, or the lowest.
func _note(metric: String, value: float, where: String, highest := true) -> void:
	if not _worst.has(metric) or (value > _worst[metric][0] if highest else value < _worst[metric][0]):
		_worst[metric] = [value, where]


func _check_rig(kart: Kart, driver: int, variant: int) -> void:
	var label := _label(driver, variant)
	_mount(kart, driver, variant)
	_check(kart.acting_ready(), "%s's fitted acting should be ready from the cache once solved" % label)
	_check_trace(kart, label, variant)
	_rest(kart)
	var rig := _rig(kart)
	var face: PackedVector3Array = rig.face[0]
	if rig.gloves.size() != 2 or face.is_empty():
		_check(false, "%s should have two gloves and a face to check" % label)
		return
	_check_finish_acts(kart, rig, label, variant)
	_check_flails(kart, rig, label)
	_check_daze(kart, rig, label)
	_check_look(kart, rig, label)
	_rest(kart)


# Each roster driver cheers strictly, both hands beside its head at CHEER_LOWEST or higher, and
# turns its head some way each side. A flail or wave, or a reshaped rig's cheer, may let a hand
# hide behind the head, and a huge head may take the clearest pose tried. No look goes past
# LOOK_MAX.
func _check_trace(kart: Kart, label: String, variant: int) -> void:
	var fit: DriverFit = kart._fitted()
	var trace := {}
	var line := "%s: read %.0f ms, solved %.0f ms;" % [label, fit.read_ms, fit.cost_ms]
	for name: String in DriverFit.LABELS:
		trace[name] = fit.trace.get(name, Vector3(0.0, 0.0, 9.0))
		line += " %s %.0f/%.0f p%d" % [name, trace[name].x, trace[name].y, int(trace[name].z)]
	print("%s; look %.2f/%.2f, daze roll %.2f, slump hang %.2f"
		% [line, fit.look.x, fit.look.y, fit.daze_roll, fit.slump_hang])
	var cheer := minf(trace.cheer0.x, trace.cheer1.x)
	var cheer_pass := maxi(int(trace.cheer0.z), int(trace.cheer1.z))
	var least_look := minf(fit.look.x, fit.look.y)
	var allowed := 2 if variant == Reshape.HUGE_HEAD else 1
	if variant == Reshape.STOCK:
		_note("roster cheer elevation (deg)", cheer, label, false)
		_note("roster look limit (rad)", least_look, label, false)
		_note("roster daze roll (rad)", fit.daze_roll, label, false)
		_note("roster slump hang (rad)", fit.slump_hang, label, false)
		_check(cheer_pass == 0 and cheer >= CHEER_LOWEST,
			"%s should cheer with both hands beside its head at %.0f deg or higher (%.0f deg, pass %d)"
			% [label, CHEER_LOWEST, cheer, cheer_pass])
		_check(least_look > 0.2, "%s should turn its head some way each side (%.2f, %.2f)" % [label, fit.look.x, fit.look.y])
	else:
		_check(cheer_pass <= allowed, "%s should cheer in a pose fitted at pass %d or lower (pass %d)"
			% [label, allowed, cheer_pass])
		_check(least_look > 0.0, "%s should turn its head some way each side (%.2f, %.2f)" % [label, fit.look.x, fit.look.y])
	for name: String in ["flail0", "flail1", "wave1"]:
		_check(int(trace[name].z) <= allowed, "%s's %s should be fitted at pass %d or lower (pass %d)"
			% [label, name, allowed, int(trace[name].z)])
	_check(maxf(fit.look.x, fit.look.y) <= DriverFit.LOOK_MAX,
		"%s should not turn its head past %.2f (%.2f, %.2f)" % [label, DriverFit.LOOK_MAX, fit.look.x, fit.look.y])
	_check(fit.daze_roll >= 0.0 and fit.daze_roll <= DriverFit.DAZE_SWAY.y,
		"%s should roll its head in the daze by no more than %.2f (%.2f)" % [label, DriverFit.DAZE_SWAY.y, fit.daze_roll])
	_check(fit.slump_hang >= 0.0 and fit.slump_hang <= DriverFit.SLUMP_HANG,
		"%s should hang its head in the slump by no more than %.2f (%.2f)" % [label, DriverFit.SLUMP_HANG, fit.slump_hang])


func _act_frames(act: int) -> Array[int]:
	match act:
		Kart.FinishAct.CHEER:
			return CHEER_FRAMES
		Kart.FinishAct.WAVE:
			return WAVE_FRAMES
	return SLUMP_FRAMES


# Through the finish cheer, wave and slump no glove goes into the head, the raised hands stay beside
# it rather than ahead of it, and the arms leave the face in view of the head-on camera and, as the
# act holds, the finish and garage cameras. A held cheer is posed just as the race shows it.
func _check_finish_acts(kart: Kart, rig: Dictionary, label: String, variant: int) -> void:
	var views := _side_views()
	for act: int in [Kart.FinishAct.CHEER, Kart.FinishAct.WAVE, Kart.FinishAct.SLUMP]:
		var name: String = ["wave", "cheer", "slump"][act]
		_rest(kart)
		var place := 1 if act == Kart.FinishAct.CHEER else (6 if act == Kart.FinishAct.WAVE else 12)
		kart.play_finish_reaction(place, 12)
		_check(kart._finish_act == act, "%s should %s for place %d of 12" % [label, name, place])
		var frames := _act_frames(act)
		var last := frames[frames.size() - 1]
		var clipped := 0
		var deepest := 0
		for frame in range(1, last + 1):
			kart.animate_stopped(STEP)
			var inside := _gloves_in_head(kart, rig)
			if inside > 0:
				clipped += 1
				deepest = maxi(deepest, inside)
			if not frames.has(frame):
				continue
			var at := "%s's %s at frame %d" % [label, name, frame]
			if act != Kart.FinishAct.SLUMP:
				for glove: Array in (rig.gloves if act == Kart.FinishAct.CHEER else [rig.gloves[1]]):
					var ahead := _hand_ahead(kart, glove)
					_note("raised hand ahead of the head joint (m)", ahead, at)
					_check(ahead <= HAND_AHEAD, "%s should keep the raised hand beside the head, not %.3f m ahead of it"
						% [at, ahead])
			var hidden := _face_hidden(kart, rig, HEAD_ON, false)
			_note("face hidden from the head-on camera", hidden, at)
			_check(hidden <= FACE_HIDDEN, "%s should keep the face in view head-on (%.2f hidden)" % [at, hidden])
			if frame == last:
				for view in views.size():
					hidden = _face_hidden(kart, rig, views[view][0], views[view][1])
					_note("face hidden from a side camera", hidden, "%s from %s" % [at, _view_name(view)])
					_check(hidden <= FACE_HIDDEN, "%s should keep the face in view of %s (%.2f hidden)"
						% [at, _view_name(view), hidden])
			if variant == Reshape.STOCK and act == Kart.FinishAct.CHEER and frame == last:
				var joints: Array[Node3D] = [kart._wheel_arm, kart._carry_arm, kart._helmet]
				var raced: Array[Quaternion] = []
				for joint in joints:
					raced.append(joint.basis.get_rotation_quaternion())
				kart.pose_finish_act(Kart.FinishAct.CHEER, kart._finish_length - kart._finish_motion)
				for i in joints.size():
					var off := raced[i].angle_to(joints[i].basis.get_rotation_quaternion())
					_note("posed cheer off the raced one (rad)", off, "%s's %s" % [label, joints[i].name])
					_check(off < 0.02, "%s's posed cheer should match the raced one at %s (%.3f rad off)"
						% [label, joints[i].name, off])
		_check(clipped == 0, "%s's %s should keep both gloves out of the head (%d frames in, up to %d points)"
			% [label, name, clipped, deepest])


# Through a spin and a tumble no glove goes into the head and, while the arms are fully up, the
# hands stay beside the head rather than ahead of it. Each flail is over by its END frame.
func _check_flails(kart: Kart, rig: Dictionary, label: String) -> void:
	for kind: int in [Kart.ItemRules.KIND.TRAP, Kart.ItemRules.KIND.RICOCHET]:
		var tumble := kind == Kart.ItemRules.KIND.RICOCHET
		var name := "tumble" if tumble else "spin"
		var frames: Array[int] = []
		frames.assign(TUMBLE_FRAMES if tumble else SPIN_FRAMES)
		var end := TUMBLE_END if tumble else SPIN_END
		_rest(kart)
		kart.play_hit_reaction(kind)
		_check(kart._hit_kind == kind, "%s should take the %s hit" % [label, name])
		var clipped := 0
		var deepest := 0
		for frame in range(1, end + 1):
			kart.animate_stopped(STEP)
			var inside := _gloves_in_head(kart, rig)
			if inside > 0:
				clipped += 1
				deepest = maxi(deepest, inside)
			if frames.has(frame) and kart._hit_flail() >= 0.99:
				for glove: Array in rig.gloves:
					var ahead := _hand_ahead(kart, glove)
					var at := "%s's %s flail at frame %d" % [label, name, frame]
					_note("flailing hand ahead of the head joint (m)", ahead, at)
					_check(ahead <= HAND_AHEAD, "%s should keep the hands beside the head, not %.3f m ahead of it"
						% [at, ahead])
		_check(kart._hit_flail() == 0.0, "%s's %s flail should be over by frame %d (%.3f)" % [label, name, end,
			kart._hit_flail()])
		_check(clipped == 0, "%s's %s flail should keep both gloves out of the head (%d frames in, up to %d points)"
			% [label, name, clipped, deepest])


# All round the daze's sway after a hit, steering either way or straight, the woozy head meets no
# glove on the wheel and doesn't sink into the body.
func _check_daze(kart: Kart, rig: Dictionary, label: String) -> void:
	var clipped := 0
	var deepest := 0
	var turns: Array[Basis] = []
	for steer: float in [0.0, -1.0, 1.0]:
		_rest(kart)
		kart._head_turn = steer * DriverFit.STEER_TURN
		kart._wheel_arm_pose = Vector3(0.0, 0.0, steer * DriverFit.STEER_ROLL)
		kart._carry_arm_pose = kart._wheel_arm_pose
		kart._dizzy_time = Kart.DIZZY_TIME * 0.5
		for phase in DAZE_PHASES:
			# With no time passing the steer, the arms and the daze hold while the sway steps round.
			kart._visual_age = phase / (DAZE_PHASES * DriverFit.DAZE_RATE)
			kart.animate_stopped(0.0)
			var inside := _gloves_in_head(kart, rig)
			if inside > 0:
				clipped += 1
				deepest = maxi(deepest, inside)
			turns.append(kart._helmet_rest.basis.inverse() * kart._helmet.basis)
	var sunk := _rig_sunk(kart, rig, turns)
	_note("head sunk in the daze", sunk, label)
	_check(clipped == 0, "%s's daze should keep both gloves out of the head (%d of %d sways in, up to %d points)"
		% [label, clipped, turns.size(), deepest])
	_check(sunk <= LOOK_SUNK, "%s's daze should not sink its head into the body (%.3f of it)" % [label, sunk])


# Asked to look further than any rig allows through a drift, the head turns to the rig's limit
# each way and no further, and on its way out to the limit it doesn't sink into the shoulders.
func _check_look(kart: Kart, rig: Dictionary, label: String) -> void:
	for side: float in [1.0, -1.0]:
		var way := "left" if side > 0.0 else "right"
		_rest(kart)
		kart.drifting = true
		kart._drift_sign = side
		var furthest := 0.0
		for frame in 30:
			kart._head_turn = side * LOOK_PUSH
			kart._animate(STEP, side, false)
			var turn := (kart._helmet_rest.basis.inverse() * kart._helmet.transform.basis).get_euler()
			furthest = maxf(furthest, turn.y * side)
		var limit := kart.look_limit(side)
		_check(absf(furthest - limit) < 1e-3, "%s should turn its head %s to its limit of %.2f rad and no further (%.3f)"
			% [label, way, limit, furthest])
		var sunk := _rig_sunk(kart, rig, _sweep(side * limit))
		_note("head sunk turning to the look limit", sunk, "%s looking %s %.2f rad" % [label, way, limit])
		_check(sunk <= LOOK_SUNK, "%s turning %s to its %.2f rad limit should not sink its head into the body (%.3f of it)"
			% [label, way, limit, sunk])


# The largest share of a rig's head that sinks into its body at any of [param turns] but not at
# rest, with the arms in their rest pose.
func _rig_sunk(kart: Kart, rig: Dictionary, turns: Array[Basis]) -> float:
	var saved: Array[Basis] = [kart._wheel_arm.basis, kart._carry_arm.basis]
	kart._wheel_arm.basis = kart._wheel_arm_rest
	kart._carry_arm.basis = kart._carry_arm_rest
	var body: Array[MeshInstance3D] = []
	body.assign(rig.body)
	var sunk := _head_sunk(kart._driver, kart._helmet, kart._helmet_rest, rig.head, body, turns)
	kart._wheel_arm.basis = saved[0]
	kart._carry_arm.basis = saved[1]
	return sunk


# Turns from rest out to [param angle] in even strides of at most LOOK_SWEEP, ending at it.
func _sweep(angle: float) -> Array[Basis]:
	var turns: Array[Basis] = []
	var strides := maxi(ceili(absf(angle) / LOOK_SWEEP - 1e-6), 1)
	for stride in range(1, strides + 1):
		turns.append(Basis(Vector3.UP, angle * stride / strides))
	return turns


# The largest share of a head's [param points], in its own space, that sit LOOK_SKIN metres or
# more inside the [param body] meshes with the head turned by any of [param turns] about its
# [param rest] pose but not at rest. Depths are in the space of [param driver].
func _head_sunk(driver: Node3D, head: Node3D, rest: Transform3D, points: PackedVector3Array,
		body: Array[MeshInstance3D], turns: Array[Basis]) -> float:
	var saved := head.transform
	var parts := []
	for part in body:
		var place := DriverFit._space(part, driver)
		parts.append([part, place, place * part.mesh.get_aabb()])
	head.transform = rest
	var resting := _depths(DriverFit._space(head, driver) * points, parts)
	var worst := 0.0
	for turn in turns:
		head.transform = Transform3D(rest.basis * turn, rest.origin)
		var placed := DriverFit._space(head, driver) * points
		var depths := _depths(placed, parts)
		var newly := 0
		for i in points.size():
			if depths[i] > LOOK_SKIN and resting[i] <= LOOK_SKIN and _enclosed(placed[i], parts):
				newly += 1
		worst = maxf(worst, newly / maxf(points.size(), 1.0))
	head.transform = saved
	return worst


# Whether a point is truly within one of [param parts]. A depth taken at the nearest vertex can place a
# point just past a hard edge, such as one above a collar's rim, inside the mesh. From a point within a
# closed shell, the first face a ray meets faces away from it.
func _enclosed(point: Vector3, parts: Array) -> bool:
	for entry: Array in parts:
		var mesh: Mesh = entry[0].mesh
		if not _solids.has(mesh):
			_solids[mesh] = [mesh.generate_triangle_mesh(), mesh.get_faces()]
		var shape: TriangleMesh = _solids[mesh][0]
		var faces: PackedVector3Array = _solids[mesh][1]
		var place: Transform3D = entry[1]
		var local := place.affine_inverse() * point
		var within := 0
		for ray: Vector3 in ENCLOSING_RAYS:
			var hit := shape.intersect_ray(local, ray.normalized())
			if hit.is_empty():
				continue
			# The hit's own normal always faces the ray, so take the triangle's, which wind clockwise.
			var corner: int = hit.face_index * 3
			var outward := (faces[corner + 2] - faces[corner]).cross(faces[corner + 1] - faces[corner])
			if outward.dot(ray) > 0.0:
				within += 1
		if within * 2 > ENCLOSING_RAYS.size():
			return true
	return false


# How deep each point lies in the deepest of [param parts], each [part, its place, its bounds],
# in metres, or -INF where it is in none of them.
func _depths(placed: PackedVector3Array, parts: Array) -> PackedFloat32Array:
	var depths := PackedFloat32Array()
	depths.resize(placed.size())
	depths.fill(-INF)
	if placed.is_empty():
		return depths
	var bounds := AABB(placed[0], Vector3.ZERO)
	for point in placed:
		bounds = bounds.expand(point)
	for entry: Array in parts:
		var box: AABB = entry[2]
		if not box.intersects(bounds):
			continue
		var place: Transform3D = entry[1]
		var local := place.affine_inverse() * placed
		for i in placed.size():
			if box.has_point(placed[i]):
				depths[i] = maxf(depths[i], _depth(entry[0], place.basis, local[i]))
	return depths


# How far a point in a part's own space lies inside it, in metres once [param basis] places the
# part: exactly for spheres and rings, and for any other mesh behind the surface at the nearest
# vertex. A point outside a mesh's bounds is in none of it.
func _depth(part: MeshInstance3D, basis: Basis, local: Vector3) -> float:
	var inside := 0.0
	var normal := Vector3.ZERO
	if part.mesh is SphereMesh:
		inside = (part.mesh as SphereMesh).radius - local.length()
		normal = local.normalized()
	elif part.mesh is TorusMesh:
		var ring := part.mesh as TorusMesh
		var middle := (ring.inner_radius + ring.outer_radius) * 0.5
		var tube := (ring.outer_radius - ring.inner_radius) * 0.5
		var flat := Vector2(local.x, local.z)
		var off := Vector2(flat.length() - middle, local.y)
		inside = tube - off.length()
		var out := flat.normalized() * off.x
		normal = Vector3(out.x, off.y, out.y).normalized()
	else:
		var box := part.mesh.get_aabb()
		if not box.has_point(local):
			return -INF
		var arrays := _arrays(part.mesh)
		var vertices: PackedVector3Array = arrays[0]
		var normals: PackedVector3Array = arrays[1]
		var closest := _nearest(part.mesh, local)
		if closest < 0 or normals[closest] == Vector3.ZERO:
			# A mesh without normals is judged by its bounds alone.
			var size := basis.get_scale()
			inside = INF
			for axis in 3:
				inside = minf(inside, minf(local[axis] - box.position[axis], box.end[axis] - local[axis]) * size[axis])
			return inside
		normal = normals[closest].normalized()
		inside = (vertices[closest] - local).dot(normal)
	if normal == Vector3.ZERO:
		return inside * basis.get_scale().x
	# A plane's distances scale by how the part's placing stretches its normal.
	return inside / maxf((basis.inverse().transposed() * normal).length(), 1e-6)


# The checks catch what they look for. Fists held up side by side just ahead of the face hide it
# and reach ahead of the head, and a glove pushed into the head is found there. The beaked test
# shape shows the look check finds a head turned into the shoulders.
func _check_fit_negatives() -> void:
	var kart := _straight_kart()
	for driver in VARIANT_DRIVERS:
		var label := _label(driver, Reshape.STOCK)
		_mount(kart, driver, Reshape.STOCK)
		_rest(kart)
		var rig := _rig(kart)
		var samples: PackedVector3Array = rig.face[0]
		var face := _kart_space(kart, kart._helmet) * samples
		var middle := Vector3.ZERO
		for point in face:
			middle += point
		middle = middle / maxf(face.size(), 1.0) + Vector3.BACK * FIST_AHEAD
		for glove: Array in rig.gloves:
			var arm: Node3D = glove[0]
			var hand: Vector3 = glove[3]
			var place := _kart_space(kart, arm)
			var side := signf((place * hand).x - middle.x)
			var toward := place.affine_inverse() * (middle + Vector3.RIGHT * side * FIST_APART * 0.5)
			arm.basis = arm.basis * Basis(Quaternion(hand.normalized(), toward.normalized()))
		var aheads := []
		for glove: Array in rig.gloves:
			aheads.append(_hand_ahead(kart, glove))
		var hidden := _face_hidden(kart, rig, HEAD_ON, false)
		print("Fists held up to %s's face: %.2f of it hidden head-on, hands %.3f and %.3f m ahead of the head"
			% [label, hidden, aheads[0], aheads[1]])
		_check(hidden > 2.0 * FACE_HIDDEN, "Fists held up to %s's face should hide it (%.2f hidden)" % [label, hidden])
		for ahead: float in aheads:
			_check(ahead > HAND_AHEAD, "Fists held up to %s's face should reach ahead of the head (%.3f m)"
				% [label, ahead])
		_rest(kart)
		var carry: Array = rig.gloves[1]
		var arm: Node3D = carry[0]
		var hand: Vector3 = carry[3]
		var head := AABB()
		for i in rig.helmet.size():
			var part: MeshInstance3D = rig.helmet[i]
			var box := _kart_space(kart, part) * part.mesh.get_aabb()
			head = box if i == 0 else head.merge(box)
		var shift := head.get_center() - _kart_space(kart, arm) * hand
		var home := arm.position
		arm.position += _kart_space(kart, arm.get_parent() as Node3D).basis.inverse() * shift
		var inside := _gloves_in_head(kart, rig)
		arm.position = home
		print("A glove pushed into %s's head: %d points found inside" % [label, inside])
		_check(inside > 0, "A glove pushed into %s's head should be found inside it" % label)
	kart.free()


# Test shapes. A head over a round collar turns all the way without sinking into it, and cheers
# strictly. A beaked head between shoulder pads turns the same part way each side, clear of the
# pads, while turned all the way it sinks into them. A rig with no head keeps the defaults.
func _check_fit_shapes() -> void:
	for shape: String in ["collar", "beak", "headless"]:
		var driver := Node3D.new()
		root.add_child(driver)
		var torso := BoxMesh.new()
		torso.size = Vector3(0.4, 0.4, 0.25)
		driver.add_child(_shape_part(torso, Vector3(0.0, 0.25, 0.0)))
		var head := Node3D.new()
		head.position = Vector3(0.0, 0.55, 0.0)
		driver.add_child(head)
		if shape != "headless":
			var ball := SphereMesh.new()
			ball.radius = 0.2
			ball.height = 0.4
			head.add_child(_shape_part(ball, Vector3(0.0, 0.15, 0.0)))
		var arms: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			var arm := Node3D.new()
			arm.position = Vector3(side * 0.2, 0.4, 0.0)
			var tube := CylinderMesh.new()
			tube.top_radius = 0.04
			tube.bottom_radius = 0.04
			tube.height = 0.45
			var limb := _shape_part(tube, Vector3(0.0, 0.0, 0.225))
			limb.rotation.x = PI * 0.5
			arm.add_child(limb)
			driver.add_child(arm)
			arms.append(arm)
		var socket := Node3D.new()
		socket.position = Vector3(0.0, 0.0, 0.45)
		arms[1].add_child(socket)
		match shape:
			"collar":
				var ring := TorusMesh.new()
				ring.inner_radius = 0.12
				ring.outer_radius = 0.22
				driver.add_child(_shape_part(ring, Vector3(0.0, 0.58, 0.0)))
			"beak":
				# Fine faces give the sink check true normals near any point.
				var bill := BoxMesh.new()
				bill.size = Vector3(0.1, 0.08, 0.16)
				bill.subdivide_width = 8
				bill.subdivide_height = 8
				bill.subdivide_depth = 16
				head.add_child(_shape_part(bill, Vector3(0.0, -0.02, 0.24)))
				for side: float in [-1.0, 1.0]:
					var pad := BoxMesh.new()
					pad.size = Vector3(0.16, 0.1, 0.36)
					pad.subdivide_width = 4
					pad.subdivide_height = 4
					pad.subdivide_depth = 8
					driver.add_child(_shape_part(pad, Vector3(side * 0.24, 0.5, 0.0)))
		var fit := DriverFit.measure(driver, head, arms[0], arms[1], socket) as DriverFit
		fit.settle()
		var line := "Test %s:" % shape
		for name: String in DriverFit.LABELS:
			var at: Vector3 = fit.trace.get(name, Vector3(0.0, 0.0, 9.0))
			line += " %s %.0f/%.0f p%d" % [name, at.x, at.y, int(at.z)]
		print("%s; look %.2f/%.2f, daze roll %.2f, slump hang %.2f"
			% [line, fit.look.x, fit.look.y, fit.daze_roll, fit.slump_hang])
		var cheer_pass := maxi(int(fit.trace.get("cheer0", Vector3.ONE * 9.0).z),
			int(fit.trace.get("cheer1", Vector3.ONE * 9.0).z))
		var points := _head_points(head)
		var body := _parts(driver, head)
		var rest := head.transform
		match shape:
			"collar":
				_check(minf(fit.look.x, fit.look.y) >= DriverFit.LOOK_MAX - 0.01,
					"A round head over a round collar should turn all the way each side (%.2f, %.2f)" % [fit.look.x, fit.look.y])
				_check(cheer_pass == 0, "A round head over a round collar should cheer strictly (pass %d)" % cheer_pass)
				var sunk := maxf(_head_sunk(driver, head, rest, points, body, _sweep(DriverFit.LOOK_MAX)),
					_head_sunk(driver, head, rest, points, body, _sweep(-DriverFit.LOOK_MAX)))
				_check(sunk <= LOOK_SUNK, "A round head turning in a round collar should not sink into it (%.3f of it)" % sunk)
			"beak":
				_check(fit.look.x > 0.3 and fit.look.x < 1.3 and fit.look.y > 0.3 and fit.look.y < 1.3
					and absf(fit.look.x - fit.look.y) < 0.1,
					"A beak between shoulder pads should stop the head the same part way each side (%.2f, %.2f)"
					% [fit.look.x, fit.look.y])
				_check(cheer_pass <= 1, "A beaked head should cheer without the clearest-pose fallback (pass %d)" % cheer_pass)
				var clear := maxf(_head_sunk(driver, head, rest, points, body, _sweep(fit.look.x)),
					_head_sunk(driver, head, rest, points, body, _sweep(-fit.look.y)))
				var left: Array[Basis] = [Basis(Vector3.UP, DriverFit.LOOK_MAX)]
				var right: Array[Basis] = [Basis(Vector3.UP, -DriverFit.LOOK_MAX)]
				var sunk := minf(_head_sunk(driver, head, rest, points, body, left),
					_head_sunk(driver, head, rest, points, body, right))
				print("Test beak: %.3f of the head sunk turning to its limits, %.3f turned %.2f rad each way"
					% [clear, sunk, DriverFit.LOOK_MAX])
				_check(clear <= LOOK_SUNK, "A beaked head turning to its limits should clear the pads (%.3f of it sunk)" % clear)
				_check(sunk > 2.0 * LOOK_SUNK, "A beaked head turned all the way each side should sink into the pads (%.3f of it)"
					% sunk)
			"headless":
				var defaults := true
				for name: String in DriverFit.LABELS:
					defaults = defaults and int(fit.trace.get(name, Vector3.ZERO).z) == 3
				_check(defaults and fit.cheer == DriverFit.CHEER_DEFAULT and fit.look == Vector2.ONE * DriverFit.LOOK_MAX,
					"A rig with no head should keep the default acting and look all the way")
		driver.free()


func _shape_part(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	return part
