extends RefCounted
## Fits a driver's acting poses to its rig.
##
## The cast runs from babies to giants and from bare heads to big helmets, so one set of joint
## angles puts a cheering fist in some driver's face. When a driver mounts, measure() maps the
## head, wraps each arm in spheres out to its hand, and solves the cheer, the wave and the hit
## flail as high as that rig can raise its hands while at least half of each hand shows beside
## the head, never in front of the face, and clear of it on the way up. It also finds how far the
## head can turn each way before it sinks into the shoulders, how far the daze after a hit may
## roll it before it meets the hands on the wheel or the shoulders, and how far the finish slump
## may hang it before it meets the hands dropping off the wheel.
##
## measure() reads the rig's meshes on the calling thread and solves on a worker thread, so a
## mount stays quick. Call settle() before reading a fit's poses; it waits if the solve is still
## running. Fits are cached per rig shape, so a field of one driver measures once.
##
## Poses are Euler offsets (pitch, yaw, roll) from each arm's mounted rest basis, as the kart
## applies them. Index 0 is the wheel arm and 1 the carry arm.

enum Act { CHEER, WAVE, FLAIL }

## The cheer throws the head back and bounces it further, while the fists pump in and out of step.
const CHEER_HEAD_PITCH := -0.32
const CHEER_HEAD_BOUNCE := 0.07
const CHEER_PUMP := 0.16
## The wave turns and rolls the head toward the raised hand, which sways on yaw and roll.
const WAVE_HEAD := Vector3(0.0, 0.18, 0.1)
const WAVE_ROLL := 0.15
const WAVE_SWAY := Vector3(0.0, 0.15, 0.15)
## Hit flail beats as (pitch, outward yaw) swings: index 0 through a spin, 1 through a tumble.
const FLAIL_BEAT: Array[Vector2] = [Vector2(0.1, 0.0), Vector2(0.2, 0.15)]
## How far the head can be turned either way while the arms flail. The kart lets the steer go of
## the head through a hit, leaving the hit's shake and the daze after it.
const FLAIL_HEAD_TURN := 0.5
## The furthest any look turns the head, before the rig's own limit.
const LOOK_MAX := 1.4
## The steer turns the head by up to STEER_TURN either way and rolls each hand on the wheel by up
## to STEER_ROLL.
const STEER_TURN := 0.28
const STEER_ROLL := 0.13
## The daze after a hit sways the head DAZE_RATE times a second, by up to DAZE_SWAY (yaw, roll)
## on top of the steer's turn. The roll fades out as the arms go up into the flail.
const DAZE_RATE := 1.8
const DAZE_SWAY := Vector2(0.2, 0.14)
## The finish slump hangs the head forward by up to SLUMP_HANG and shakes it by up to SLUMP_SHAKE
## either way, while the hands drop off the wheel into the lap at SLUMP_ARMS.
const SLUMP_HANG := 0.38
const SLUMP_SHAKE := 0.24
const SLUMP_ARMS: Array[Vector3] = [Vector3(0.2, 0.0, 0.0), Vector3(0.42, -0.1, 0.12)]
## The carry arm holding an item out, also a start the acts must swing clear from.
const HELD_POSE := Vector3(-0.57, 1.02, 0.26)
## The poses for a rig that can't be measured.
const CHEER_DEFAULT: Array[Vector3] = [Vector3(-0.84, -1.0, 0.0), Vector3(-0.84, 1.0, 0.0)]
const WAVE_DEFAULT := Vector3(-1.0, 1.05, 0.15)
const FLAIL_DEFAULT: Array[Vector3] = [Vector3(-0.85, -1.05, 0.0), Vector3(-0.85, 1.05, 0.0)]

## Each act raises its hands from TOP degrees of elevation down to LOWEST in STEP strides and then
## half a stride back up, aimed AIM degrees forward of straight out to the side and then at each
## of AIM_TRIES either way. Letting the hand hide behind the head, the search carries on down to
## RELAXED_LOWEST, and a rig where nothing clears takes the clearest pose it tried.
const TOP: Array[float] = [65.0, 60.0, 70.0]
const LOWEST := 10.0
const RELAXED_LOWEST := -20.0
const STEP := 10.0
const AIM: Array[float] = [0.0, 10.0, -10.0]
const AIM_TRIES: Array[float] = [0.0, -10.0, 10.0, -20.0, 20.0, -35.0]
const AIM_RANGE := Vector2(-45.0, 30.0)
## Picks the pitch that raises an arm forward and up rather than over the back.
const PITCH_HINT := -1.0
# A cheer that clears the head only below CHEER_ROLLED degrees tries that height again with the arm
# rolled out by each of these (rad) at each of these azimuths (deg).
const CHEER_ROLLED := 15.0
const CHEER_ROLLS: Array[float] = [0.3, 0.6, 0.9]
const CHEER_ROLL_AIMS: Array[float] = [0.0, 0.5, 1.0]
# How far under MARGIN a rolled arm may pass (m).
const CHEER_ROLL_SLACK := 0.002
## Clearance from the head held at the pose and on the way into it. An arm that already sits
## closer where it starts, such as an elbow beside a big collar, keeps what it has less
## REST_SLACK.
const MARGIN := 0.025
const PATH_MARGIN := 0.01
const REST_SLACK := 0.01
const PATH_SAMPLES := 8
## A hand's middle stays SIDE_MARGIN wide of the head's front outline, or over it, and no part of
## the hand goes more than FACE_SLACK forward of the head joint.
const SIDE_MARGIN := 0.02
const FACE_SLACK := 0.02
## The head map: SLAB-high rows of SECTORS wedges around the head's turning axis, each the
## furthest the head reaches out in that wedge. A sphere more than QUICK clear of a row's widest
## reach skips the wedges, and one that spans more than WINDOW_MAX wedges either way takes the
## whole row. A sphere the quick look puts too close is measured again against each wedge's own
## outline, less SAMPLE_SLACK for any tip the samples missed, so a ponytail or a mic boom only
## blocks an arm that really comes near it.
const SLAB := 0.02
const SECTORS := 24
const QUICK := 0.05
const WINDOW_MAX := 6
const SAMPLE_SLACK := 0.01
## Arms are wrapped in spheres over BIN-long stretches of the shoulder-to-hand line, from
## BIN_START out; the stretches past HAND are the hand.
const BIN := 0.15
const BIN_START := 0.45
const HAND := 0.75
## Meshes are sampled at about SAMPLE_BUDGET points a part, taking every few triangles of a dense
## one, with points filled in along edges longer than EDGE.
const SAMPLE_BUDGET := 3000
const EDGE := 0.03
const MIRROR_TOLERANCE := 0.02
## The look turns the head's low points over a LOOK_CELL height map of the body under it, in
## LOOK_STEP turns and then LOOK_BISECTIONS halvings, until one sinks LOOK_SINK into the body and
## below any of the head the body already hides there at rest. Each LOOK_GRAIN column of the head
## turns as one, so its lowest point that shows at rest stands for it.
const LOOK_STEP := 0.1
const LOOK_BISECTIONS := 4
const LOOK_CELL := 0.025
const LOOK_SINK := 0.02
const LOOK_GRAIN := 0.03
## The daze roll takes the first of DAZE_SCALES of DAZE_SWAY.y that clears, tried at DAZE_PHASES
## points round the sway and at each of DAZE_REACH of the way from the wheel up into the flail.
const DAZE_SCALES: Array[float] = [1.0, 0.75, 0.5, 0.25]
const DAZE_PHASES := 12
const DAZE_REACH: Array[float] = [0.0, 0.35, 0.7]
## The slump's hang takes the first of SLUMP_SCALES of SLUMP_HANG that clears, tried at each of
## SLUMP_REACH of the way down and, once the hands are down, at SLUMP_TURNS of its shake.
const SLUMP_SCALES: Array[float] = [1.0, 0.8, 0.6, 0.4, 0.2]
const SLUMP_REACH: Array[float] = [0.5, 0.75, 1.0]
const SLUMP_TURNS: Array[float] = [-1.0, -0.5, 0.0, 0.5, 1.0]

const ACT_NAMES: Array[String] = ["cheer", "wave", "flail"]
const LABELS: Array[String] = ["cheer0", "cheer1", "flail0", "flail1", "wave1"]


## A mesh part placed in the space it is measured in, read on the calling thread for the solve.
class Part:
	var place := Transform3D.IDENTITY
	var bounds := AABB()
	## Each triangle surface's vertices and indices, empty for an unindexed surface.
	var vertices: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []


## One arm: its joint and the spheres around it, from the hand back toward the shoulder.
class Limb:
	## The joint in driver space with its scale taken out, and the same joint in the head map.
	var frame := Transform3D.IDENTITY
	var into_head := Transform3D.IDENTITY
	## +1 when the arm hangs on the driver's left of the head, -1 on its right.
	var side := 1.0
	var hand := Vector3.ZERO
	var parts: Array[Part] = []
	var points := PackedVector3Array()
	var centres := PackedVector3Array()
	var radii := PackedFloat32Array()
	## The clearance each sphere must keep from the head.
	var allow := PackedFloat32Array()
	var hand_count := 0


# What one act asks of an arm: the head poses and the swings it must clear at its pose, the poses
# it swings in from with the clearance each sphere needs on the way, and its roll.
class Ask:
	var act := 0
	var heads: Array[Basis] = []
	var path_heads: Array[Basis] = []
	var swings: Array[Vector3] = []
	var starts: Array[Vector3] = [Vector3.ZERO]
	var start_needs: Array[PackedFloat32Array] = []
	var roll := 0.0


var cheer: Array[Vector3] = [CHEER_DEFAULT[0], CHEER_DEFAULT[1]]
var wave := WAVE_DEFAULT
var flail: Array[Vector3] = [FLAIL_DEFAULT[0], FLAIL_DEFAULT[1]]
## How far the head can turn to its left (x) and right (y).
var look := Vector2(LOOK_MAX, LOOK_MAX)
## How far the daze may roll the head before it meets the hands or sinks into the shoulders.
var daze_roll := DAZE_SWAY.y
## How far the slump may hang the head forward before it meets the hands dropping off the wheel.
var slump_hang := SLUMP_HANG
## Driver-space hands for each fitted act, and the shoulders, for checks and tuning.
var hands := {}
## The elevation and aim (degrees) each fit settled on, and its pass: 0 strict, 1 hand allowed
## behind the head, 2 the clearest pose tried when none clears, 3 default for a rig with no head.
var trace := {}
## Milliseconds spent reading the meshes on the calling thread, and solving on the worker.
var read_ms := 0.0
var cost_ms := 0.0

static var _fits := {}
static var _pending := []
static var _hooked := false

var _task := -1
var _head_parts: Array[Part] = []
var _body_parts: Array[Part] = []
var _socket := Transform3D.IDENTITY
var _has_socket := false
var _frame := Transform3D.IDENTITY
var _head_box := AABB()
var _y0 := 0.0
var _top := 0.0
var _rows := 0
var _cells := PackedFloat32Array()
var _raw := PackedFloat32Array()
var _edges := PackedVector2Array()
var _windows: Array[PackedFloat32Array] = []
var _profile := PackedFloat32Array()
var _half := PackedFloat32Array()
var _face_z := 0.0
var _head_points := PackedVector3Array()
var _limbs: Array[Limb] = []
var _ground := PackedFloat32Array()
var _hidden := PackedFloat32Array()
var _ground_corner := Vector2.ZERO
var _ground_size := 0


## The fit for a mounted rig, measured once per rig shape. Pass the rig at its rest pose. The
## meshes are read here and the poses solved on a worker thread: settle() before reading them.
static func measure(driver: Node3D, head: Node3D, wheel_arm: Node3D, carry_arm: Node3D,
		socket: Node3D) -> RefCounted:
	for fit in _pending.duplicate():
		fit.is_ready()
	var key := _key(driver, head, wheel_arm, carry_arm, socket)
	if _fits.has(key):
		return _fits[key]
	var fit = new()
	fit._gather(driver, head, wheel_arm, carry_arm, socket)
	fit._task = WorkerThreadPool.add_task(Callable(fit, "_solve"), true, "Fit driver rig")
	_pending.append(fit)
	_fits[key] = fit
	_settle_on_quit()
	return fit


## Waits for every fit still being solved. A fit solves apart from the scene that started it, so
## freeing a kart never waits for it: only quitting does, as the tree's root leaves.
static func settle_all() -> void:
	for fit in _pending.duplicate():
		fit.settle()


# Settles every fit still being solved when the tree's root leaves at quit, so none outlives it.
static func _settle_on_quit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _hooked or tree == null or tree.root == null:
		return
	tree.root.tree_exiting.connect(func() -> void: settle_all(), CONNECT_ONE_SHOT)
	_hooked = true


static func _key(driver: Node3D, head: Node3D, wheel_arm: Node3D, carry_arm: Node3D, socket: Node3D) -> int:
	var shape := [_space(head, driver), _space(wheel_arm, driver), _space(carry_arm, driver),
		_space(socket, driver) if socket != null else Transform3D.IDENTITY]
	for part in _meshes(driver, driver, [socket]):
		shape.append_array([_space(part, driver), part.mesh.get_aabb(), part.mesh.get_surface_count()])
	return hash(shape)


## Waits for the solve if it is still running. Read the poses, hands and limits only after this.
func settle() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_pending.erase(self)


## Whether the poses are solved, without waiting for them.
func is_ready() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		settle()
	return _task < 0


## How far the head can turn toward [param side] (positive is the driver's left).
func look_limit(side: float) -> float:
	settle()
	return look.x if side > 0.0 else look.y


# Reads what the solve needs on the calling thread: the joints, the prop socket, and the head,
# arm and body meshes placed where they are measured. Body parts wholly below the head or wide of
# where it turns are left out.
func _gather(driver: Node3D, head: Node3D, wheel_arm: Node3D, carry_arm: Node3D, socket: Node3D) -> void:
	var started := Time.get_ticks_usec()
	var read := {}
	var joint := _space(head, driver)
	_frame = joint.orthonormalized()
	var into := _frame.affine_inverse() * joint
	for part in _meshes(head, driver, []):
		var placed := _part(part, into * _space(part, head), read)
		_head_box = _head_box.merge(placed.bounds) if not _head_parts.is_empty() else placed.bounds
		_head_parts.append(placed)
	_has_socket = socket != null
	if _has_socket:
		_socket = _space(socket, driver)
	for arm in [wheel_arm, carry_arm]:
		var limb := Limb.new()
		var arm_joint := _space(arm, driver)
		limb.frame = arm_joint.orthonormalized()
		limb.into_head = _frame.affine_inverse() * limb.frame
		var arm_into := limb.frame.affine_inverse() * arm_joint
		for part in _meshes(arm, driver, [socket]):
			limb.parts.append(_part(part, arm_into * _space(part, arm), read))
		_limbs.append(limb)
	var spread := 0.0
	var bottom := INF
	for corner in 8:
		var point := _head_box.get_endpoint(corner)
		spread = maxf(spread, Vector2(point.x, point.z).length())
		bottom = minf(bottom, (_frame * point).y)
	spread += LOOK_CELL * 2.0
	_ground_size = ceili(2.0 * spread / LOOK_CELL)
	_ground_corner = Vector2(_frame.origin.x - spread, _frame.origin.z - spread)
	var far := _ground_corner + Vector2.ONE * (_ground_size * LOOK_CELL)
	for part in _meshes(driver, driver, [head, socket]):
		var place := _space(part, driver)
		var bounds := place * part.mesh.get_aabb()
		if (bounds.end.y < bottom - LOOK_SINK or bounds.end.x < _ground_corner.x or bounds.position.x > far.x
				or bounds.end.z < _ground_corner.y or bounds.position.z > far.y):
			continue
		var placed := _part(part, place, read)
		placed.bounds = bounds
		_body_parts.append(placed)
	read_ms = (Time.get_ticks_usec() - started) / 1000.0


# A mesh part placed by [param place]. Each mesh's surfaces are read once per gather.
static func _part(part: MeshInstance3D, place: Transform3D, read: Dictionary) -> Part:
	var placed := Part.new()
	placed.place = place
	placed.bounds = place * part.mesh.get_aabb()
	var id := part.mesh.get_instance_id()
	if not read.has(id):
		read[id] = _surfaces(part.mesh)
	var surfaces: Array = read[id]
	placed.vertices.assign(surfaces[0])
	placed.indices.assign(surfaces[1])
	return placed


# The vertices and indices of a mesh's triangle surfaces. A primitive builds its arrays on the
# CPU; anything else reads them back from the renderer, which only the calling thread may do.
static func _surfaces(mesh: Mesh) -> Array:
	var vertices: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	var primitive := mesh as PrimitiveMesh
	var array_mesh := mesh as ArrayMesh
	for surface in mesh.get_surface_count():
		if array_mesh != null and array_mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := primitive.get_mesh_arrays() if primitive != null else mesh.surface_get_arrays(surface)
		if arrays.size() <= Mesh.ARRAY_INDEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			continue
		vertices.append(arrays[Mesh.ARRAY_VERTEX])
		var order: Variant = arrays[Mesh.ARRAY_INDEX]
		indices.append(order if order is PackedInt32Array else PackedInt32Array())
	return [vertices, indices]


# Solves the poses and limits from what _gather() read. Pure data work with no scene or rendering
# calls, so it is safe on a worker thread.
func _solve() -> void:
	var started := Time.get_ticks_usec()
	if _map_head():
		for index in 2:
			_measure_arm(_limbs[index], -1.0 if index == 0 else 1.0)
		_find_hands()
		for limb in _limbs:
			_wrap(limb)
		for index in 2:
			cheer[index] = _raise(index, Act.CHEER)
			flail[index] = _raise(index, Act.FLAIL)
		wave = _raise(1, Act.WAVE)
		hands = {
			"shoulders": [_limbs[0].frame.origin, _limbs[1].frame.origin],
			"cheer": [_hand(0, cheer[0]), _hand(1, cheer[1])],
			"wave": _hand(1, wave),
			"flail": [_hand(0, flail[0]), _hand(1, flail[1])],
		}
		_look_limits()
		slump_hang = _slump_limit()
	else:
		for label in LABELS:
			trace[label] = Vector3(0.0, 0.0, 3.0)
	_head_parts.clear()
	_body_parts.clear()
	_head_points = PackedVector3Array()
	_ground = PackedFloat32Array()
	_hidden = PackedFloat32Array()
	_windows.clear()
	_raw = PackedFloat32Array()
	for limb in _limbs:
		limb.parts.clear()
		limb.points = PackedVector3Array()
	cost_ms = (Time.get_ticks_usec() - started) / 1000.0


## Where a posed arm puts its hand, in driver space.
func _hand(index: int, pose: Vector3) -> Vector3:
	var limb := _limbs[index]
	return limb.frame * (Basis.from_euler(pose) * limb.hand)


# The head map, in the head joint's frame with its scale taken out. The head turns about its
# joint, so the map wraps around the joint's own axis: a scarf or a ponytail can push the head's
# bounds far off its middle.
func _map_head() -> bool:
	var points := PackedVector3Array()
	for part in _head_parts:
		points.append_array(_sample(part, false))
	if points.is_empty():
		return false
	_y0 = _head_box.position.y
	_top = _head_box.end.y
	_rows = ceili(_head_box.size.y / SLAB) + 1
	_cells.resize(_rows * SECTORS)
	_cells.fill(0.0)
	var half := PackedFloat32Array()
	half.resize(_rows)
	half.fill(0.0)
	for point in points:
		var row := clampi(floori((point.y - _y0) / SLAB), 0, _rows - 1)
		var cell := row * SECTORS + _sector(atan2(point.x, point.z))
		_cells[cell] = maxf(_cells[cell], sqrt(point.x * point.x + point.z * point.z))
		half[row] = maxf(half[row], absf(point.x))
	# Grow every wedge into its neighbours, so the map errs toward a bigger head.
	var grown := PackedFloat32Array()
	grown.resize(_rows * SECTORS)
	_half.resize(_rows)
	_profile.resize(_rows)
	for row in _rows:
		var low := maxi(row - 1, 0)
		var high := mini(row + 1, _rows - 1)
		_half[row] = maxf(maxf(half[low], half[row]), half[high])
		var widest := 0.0
		for sector in SECTORS:
			var reach := 0.0
			for near in range(low, high + 1):
				var base := near * SECTORS
				reach = maxf(reach, maxf(_cells[base + sector], maxf(_cells[base + posmod(sector - 1, SECTORS)],
					_cells[base + posmod(sector + 1, SECTORS)])))
			grown[row * SECTORS + sector] = reach
			widest = maxf(widest, reach)
		_profile[row] = widest
	_raw = _cells
	_cells = grown
	# Each wedge's edges as (x, z) directions, wedge s between edges s and s + 1.
	_edges.resize(SECTORS + 1)
	for edge in SECTORS + 1:
		var angle := -PI + edge * TAU / SECTORS
		_edges[edge] = Vector2(sin(angle), cos(angle))
	# The furthest reach over each run of wedges either side, for spheres that span several.
	_windows = [_cells]
	for width in range(1, WINDOW_MAX + 1):
		var last := _windows[width - 1]
		var wider := last.duplicate()
		for row in _rows:
			var base := row * SECTORS
			for sector in SECTORS:
				wider[base + sector] = maxf(last[base + sector], maxf(_cells[base + posmod(sector - width, SECTORS)],
					_cells[base + posmod(sector + width, SECTORS)]))
		_windows.append(wider)
	_face_z = _frame.origin.z
	_head_points = points
	return true


# Points over a part's triangles: the first corner of each triangle, or with [param every_corner]
# all three, from every few triangles of a dense part, and points along any edge longer than EDGE.
static func _sample(part: Part, every_corner: bool) -> PackedVector3Array:
	var corners := 0
	for surface in part.vertices.size():
		var order := part.indices[surface]
		corners += order.size() if not order.is_empty() else part.vertices[surface].size()
	var stride := maxi(1, floori(corners / 3.0 * (3.0 if every_corner else 1.0) / SAMPLE_BUDGET)) * 3
	var limit := EDGE * EDGE
	var points := PackedVector3Array()
	for surface in part.vertices.size():
		var placed := part.place * part.vertices[surface]
		var order := part.indices[surface]
		var indexed := not order.is_empty()
		var count := order.size() if indexed else placed.size()
		for corner in range(0, count - 2, stride):
			var a := placed[order[corner]] if indexed else placed[corner]
			var b := placed[order[corner + 1]] if indexed else placed[corner + 1]
			var c := placed[order[corner + 2]] if indexed else placed[corner + 2]
			points.append(a)
			if every_corner:
				points.append(b)
				points.append(c)
			for edge in 3:
				var from := a if edge == 0 else (b if edge == 1 else c)
				var to := b if edge == 0 else (c if edge == 1 else a)
				if from.distance_squared_to(to) > limit:
					var cuts := floori(from.distance_to(to) / EDGE)
					for cut in range(1, cuts + 1):
						points.append(from.lerp(to, float(cut) / float(cuts + 1)))
	return points


static func _sector(angle: float) -> int:
	return posmod(floori((angle + PI) * SECTORS / TAU), SECTORS)


# How far a sphere at map point [param point] stands off the head; [param reach] is its radius
# plus the margin wanted, which bounds the rows and wedges it can touch. Each row stands for a
# slab of the head out to its furthest reach in those wedges, so a sphere beside a narrower row
# can rise level with a wider one above or below it.
func _clearance(point: Vector3, radius: float, reach: float) -> float:
	var low := floori((point.y - reach - _y0) / SLAB)
	var high := floori((point.y + reach - _y0) / SLAB)
	if high < 0 or low >= _rows:
		return INF
	low = maxi(low, 0)
	high = mini(high, _rows - 1)
	var out := sqrt(point.x * point.x + point.z * point.z)
	var away := out - radius
	var widest := 0.0
	for row in range(low, high + 1):
		widest = maxf(widest, _profile[row])
	if away - widest >= QUICK:
		return away - widest
	var span := SECTORS / 2
	if out > reach:
		span = ceili(asin(reach / out) * SECTORS / TAU)
	var whole := span > WINDOW_MAX
	var window := _windows[mini(span, WINDOW_MAX)]
	var sector := _sector(atan2(point.x, point.z))
	var nearest := INF
	for row in range(low, high + 1):
		var furthest := _profile[row] if whole else window[row * SECTORS + sector]
		if furthest <= 0.0:
			continue
		var bottom := _y0 + row * SLAB
		var rise := maxf(0.0, maxf(bottom - point.y, point.y - bottom - SLAB))
		var gap := out - furthest
		if gap > 0.0:
			nearest = minf(nearest, sqrt(gap * gap + rise * rise))
		else:
			nearest = minf(nearest, rise if rise > 0.0 else gap)
	if nearest >= reach:
		return nearest - radius
	return maxf(nearest, _outline(point, low, high, sector, -1 if whole else span) - SAMPLE_SLACK) - radius


# How far map point [param point] stands off the head's rows [param low] to [param high] in the
# wedges [param span] either side of [param sector] (all of them for -1), each wedge taken as
# its row's slab out to its own furthest reach between its two edges. Negative inside one.
func _outline(point: Vector3, low: int, high: int, sector: int, span: int) -> float:
	var flat := Vector2(point.x, point.z)
	var out := flat.length()
	var first := sector - span if span >= 0 else 0
	var last := sector + span if span >= 0 else SECTORS - 1
	var nearest := INF
	for row in range(low, high + 1):
		var bottom := _y0 + row * SLAB
		var rise := maxf(0.0, maxf(bottom - point.y, point.y - bottom - SLAB))
		if rise >= nearest:
			continue
		var base := row * SECTORS
		for near in range(first, last + 1):
			var wedge := posmod(near, SECTORS)
			var furthest := _raw[base + wedge]
			if furthest <= 0.0:
				continue
			var from := _edges[wedge]
			var to := _edges[wedge + 1]
			var across := 0.0
			if from.y * flat.x - from.x * flat.y >= 0.0 and to.y * flat.x - to.x * flat.y <= 0.0:
				across = out - furthest
			else:
				across = minf(flat.distance_to(from * clampf(flat.dot(from), 0.0, furthest)),
					flat.distance_to(to * clampf(flat.dot(to), 0.0, furthest)))
			if across > 0.0:
				nearest = minf(nearest, sqrt(across * across + rise * rise))
			else:
				nearest = minf(nearest, rise if rise > 0.0 else across)
	return nearest


# Whether at least half of a hand sphere shows beside the head's front outline: its middle over
# the top, or wide of the widest the head gets across the hand's height.
func _beside(point: Vector3, radius: float) -> bool:
	if point.y > _top or point.y + radius < _y0:
		return true
	var low := clampi(floori((point.y - radius - _y0) / SLAB), 0, _rows - 1)
	var high := clampi(floori((point.y + radius - _y0) / SLAB), 0, _rows - 1)
	var widest := 0.0
	for row in range(low, high + 1):
		widest = maxf(widest, _half[row])
	return absf(point.x) >= widest + SIDE_MARGIN


func _measure_arm(limb: Limb, fallback: float) -> void:
	var offset := limb.frame.origin.x - _frame.origin.x
	limb.side = signf(offset) if absf(offset) > 0.01 else fallback
	for part in limb.parts:
		limb.points.append_array(_sample(part, true))


# The carry hand is the prop socket. The wheel hand mirrors it when the shoulders mirror,
# and otherwise sits among the arm's furthest points.
func _find_hands() -> void:
	var wheel := _limbs[0]
	var carry := _limbs[1]
	if _has_socket:
		carry.hand = carry.frame.affine_inverse() * _socket.origin
	else:
		carry.hand = _far_centroid(carry.points)
	var a := wheel.frame.origin
	var b := carry.frame.origin
	if _has_socket and absf(a.x + b.x) <= MIRROR_TOLERANCE and absf(a.y - b.y) <= MIRROR_TOLERANCE \
			and absf(a.z - b.z) <= MIRROR_TOLERANCE:
		var reach := carry.frame.basis * carry.hand
		wheel.hand = wheel.frame.basis.transposed() * Vector3(-reach.x, reach.y, reach.z)
	else:
		wheel.hand = _far_centroid(wheel.points)


static func _far_centroid(points: PackedVector3Array) -> Vector3:
	var furthest := 0.0
	for point in points:
		furthest = maxf(furthest, point.length())
	var sum := Vector3.ZERO
	var count := 0
	for point in points:
		if point.length() >= furthest * 0.8:
			sum += point
			count += 1
	return sum / count if count > 0 else Vector3(0.0, 0.0, 0.4)


# Wraps an arm's points in spheres along its shoulder-to-hand line, hand first, and notes how
# close each already sits to the head at rest. The upper arm turns in place at the shoulder, so
# only the forearm and the hand can swing into the head.
func _wrap(limb: Limb) -> void:
	var length := limb.hand.length()
	if length < 0.01:
		return
	var axis := limb.hand / length
	var lows: Array[Vector3] = []
	var highs: Array[Vector3] = []
	var bins := PackedInt32Array()
	bins.resize(limb.points.size())
	for index in limb.points.size():
		var point := limb.points[index]
		var along := point.dot(axis) / length
		var bin := floori((along - BIN_START) / BIN) if along >= BIN_START else -1
		bins[index] = bin
		if bin < 0:
			continue
		while lows.size() <= bin:
			lows.append(Vector3.INF)
			highs.append(-Vector3.INF)
		lows[bin] = lows[bin].min(point)
		highs[bin] = highs[bin].max(point)
	var centres := PackedVector3Array()
	centres.resize(lows.size())
	var radii := PackedFloat32Array()
	radii.resize(lows.size())
	radii.fill(0.0)
	for bin in lows.size():
		centres[bin] = (lows[bin] + highs[bin]) * 0.5 if lows[bin].is_finite() else Vector3.ZERO
	for index in limb.points.size():
		var bin := bins[index]
		if bin >= 0:
			radii[bin] = maxf(radii[bin], limb.points[index].distance_to(centres[bin]))
	var hand_from := ceili((HAND - BIN_START) / BIN - 0.001)
	for bin in range(lows.size() - 1, -1, -1):
		if not lows[bin].is_finite():
			continue
		var radius := radii[bin]
		var rest := _clearance(limb.into_head * centres[bin], radius, radius + MARGIN)
		limb.centres.append(centres[bin])
		limb.radii.append(radius)
		limb.allow.append(minf(MARGIN, rest - REST_SLACK))
		if bin >= hand_from:
			limb.hand_count += 1


# Solves the highest pose for one arm in one act that keeps clear of the head: first with the
# hand beside the head, then letting it hide behind and go lower, and last the clearest pose
# tried that keeps the hand off the face.
func _raise(index: int, act: int) -> Vector3:
	var limb := _limbs[index]
	var ask := Ask.new()
	ask.act = act
	ask.heads = _turns(_heads(act))
	ask.path_heads = _turns([Vector3.ZERO] + _heads(act))
	ask.swings = _swings(act, index)
	if index == 1:
		ask.starts.append(HELD_POSE)
	for start in ask.starts:
		ask.start_needs.append(_start_needs(limb, start, ask.path_heads))
	ask.roll = WAVE_ROLL if act == Act.WAVE else 0.0
	var label := "%s%d" % [ACT_NAMES[act], index]
	# The clearest pose tried, as [spare, pose, azimuth, elevation].
	var best := [-INF, Vector3.ZERO, 0.0, 0.0]
	for strict in [true, false]:
		var elevations := _elevations(TOP[act], LOWEST if strict else RELAXED_LOWEST)
		for step in elevations.size():
			var found := _aim_at(limb, ask, elevations[step], strict, best)
			if found.is_empty():
				continue
			var finer := elevations[step] + STEP * 0.5
			if step > 0 and finer < elevations[step - 1] - 0.01:
				var higher := _aim_at(limb, ask, finer, strict, best)
				if not higher.is_empty():
					found = higher
			if strict and act == Act.CHEER and found[2] < CHEER_ROLLED:
				var rolled := _roll_past(limb, ask)
				if not rolled.is_empty():
					found = rolled
			trace[label] = Vector3(found[2], found[1], 0.0 if strict else 1.0)
			return found[0]
	if best[0] > -INF:
		trace[label] = Vector3(best[3], best[2], 2.0)
		return best[1]
	trace[label] = Vector3(0.0, 0.0, 3.0)
	match act:
		Act.CHEER:
			return CHEER_DEFAULT[index]
		Act.WAVE:
			return WAVE_DEFAULT
	return FLAIL_DEFAULT[index]


# A cheer at CHEER_ROLLED whose arm rolls out past a wide collar or frill that keeps a level arm
# lower, as [pose, azimuth, elevation], or empty.
func _roll_past(limb: Limb, ask: Ask) -> Array:
	for roll in CHEER_ROLLS:
		for azimuth in CHEER_ROLL_AIMS:
			var pose := _pose_toward(limb, deg_to_rad(CHEER_ROLLED), deg_to_rad(azimuth), -limb.side * roll)
			if _spare(limb, pose, ask, true, -CHEER_ROLL_SLACK) >= -CHEER_ROLL_SLACK:
				return [pose, azimuth, CHEER_ROLLED]
	return []


static func _elevations(top: float, lowest: float) -> Array[float]:
	var elevations: Array[float] = []
	var elevation := top
	while elevation > lowest + 0.01:
		elevations.append(elevation)
		elevation -= STEP
	elevations.append(lowest)
	return elevations


# The first aim at [param elevation] degrees whose pose clears the head, as [pose, azimuth,
# elevation], or empty. Off the strict pass, a pose that fails but has more to spare than
# [param best] replaces it.
func _aim_at(limb: Limb, ask: Ask, elevation: float, strict: bool, best: Array) -> Array:
	var tried: Array[float] = []
	for offset in AIM_TRIES:
		var azimuth := clampf(AIM[ask.act] + offset, AIM_RANGE.x, AIM_RANGE.y)
		if tried.has(azimuth):
			continue
		tried.append(azimuth)
		var pose := _pose_toward(limb, deg_to_rad(elevation), deg_to_rad(azimuth), ask.roll)
		var spare := _spare(limb, pose, ask, strict, 0.0 if strict else minf(best[0], 0.0))
		if spare >= 0.0:
			return [pose, azimuth, elevation]
		if not strict and spare > best[0]:
			best.assign([spare, pose, azimuth, elevation])
	return []


func _heads(act: int) -> Array[Vector3]:
	match act:
		Act.CHEER:
			return [Vector3(CHEER_HEAD_PITCH, 0.0, 0.0), Vector3(CHEER_HEAD_PITCH - CHEER_HEAD_BOUNCE, 0.0, 0.0)]
		Act.WAVE:
			return [WAVE_HEAD]
	return [Vector3.ZERO, Vector3(0.0, FLAIL_HEAD_TURN, 0.0), Vector3(0.0, -FLAIL_HEAD_TURN, 0.0)]


# The swings an act plays around its pose: the pump, the wave's sway, the flail's beats.
func _swings(act: int, index: int) -> Array[Vector3]:
	var swings: Array[Vector3] = [Vector3.ZERO]
	match act:
		Act.CHEER:
			swings.append_array([Vector3(CHEER_PUMP, 0.0, 0.0), Vector3(-CHEER_PUMP, 0.0, 0.0)])
		Act.WAVE:
			swings.append_array([WAVE_SWAY, -WAVE_SWAY])
		_:
			var flip := 1.0 if index == 0 else -1.0
			for beat in FLAIL_BEAT:
				swings.append_array([Vector3(beat.x * flip, beat.y, 0.0), Vector3(-beat.x * flip, -beat.y, 0.0)])
	return swings


static func _turns(heads: Array) -> Array[Basis]:
	var turns: Array[Basis] = []
	for head in heads:
		turns.append(Basis.from_euler(head).transposed())
	return turns


# The clearance each sphere needs on the way in from [param start]: PATH_MARGIN, or what it has
# at the start, or at rest, less REST_SLACK.
func _start_needs(limb: Limb, start: Vector3, heads: Array[Basis]) -> PackedFloat32Array:
	var needs := PackedFloat32Array()
	var bend := Basis.from_euler(start)
	for sphere in limb.centres.size():
		var radius := limb.radii[sphere]
		var placed := limb.into_head * (bend * limb.centres[sphere])
		var held := INF
		for turn in heads:
			held = minf(held, _clearance(turn * placed, radius, radius + PATH_MARGIN + REST_SLACK))
		needs.append(minf(minf(PATH_MARGIN, limb.allow[sphere]), held - REST_SLACK))
	return needs


# The pose that points an arm's hand along a driver-space direction: [param elevation] above
# level, [param azimuth] forward of straight out to its side, rolled by [param roll].
func _pose_toward(limb: Limb, elevation: float, azimuth: float, roll: float) -> Vector3:
	var reach := Vector3(limb.side * cos(elevation) * cos(azimuth), sin(elevation), cos(elevation) * sin(azimuth))
	var solved := _aim(Basis.from_euler(Vector3(0.0, 0.0, roll)) * limb.hand, limb.frame.basis.transposed() * reach,
		PITCH_HINT)
	return Vector3(solved.x, solved.y, roll)


## The pitch and yaw that turn [param hand] to point along [param aim] (Euler YXZ, no roll),
## taking the pitch nearest [param hint] of the two that reach the aim's height.
static func _aim(hand: Vector3, aim: Vector3, hint: float) -> Vector2:
	var target := aim.normalized() * hand.length()
	var radius := Vector2(hand.y, hand.z).length()
	var phase := atan2(hand.z, hand.y)
	var lift := acos(clampf(target.y / maxf(radius, 0.0001), -1.0, 1.0))
	var up := wrapf(lift - phase, -PI, PI)
	var down := wrapf(-lift - phase, -PI, PI)
	var pitch := up if absf(angle_difference(up, hint)) <= absf(angle_difference(down, hint)) else down
	var depth := hand.y * sin(pitch) + hand.z * cos(pitch)
	return Vector2(pitch, wrapf(atan2(target.x, target.z) - atan2(hand.x, depth), -PI, PI))


# How much clearance the arm has to spare at [param pose] and on its way in: the least, over the
# act's head poses, swings and starts, of each sphere's clearance less what it needs there. A
# hand forward of the face, or with [param beside] in front of the head, has none (-INF). Stops
# as soon as the spare drops below [param stop].
func _spare(limb: Limb, pose: Vector3, ask: Ask, beside: bool, stop: float) -> float:
	var margin := MARGIN if beside else PATH_MARGIN
	var bends: Array[Basis] = []
	for swing in ask.swings:
		var bend := Basis.from_euler(pose + swing)
		bends.append(bend)
		for sphere in limb.hand_count:
			var local := bend * limb.centres[sphere]
			if (limb.frame * local).z > _face_z + FACE_SLACK:
				return -INF
			if beside and not _beside(limb.into_head * local, limb.radii[sphere]):
				return -INF
	var least := INF
	for turn in ask.heads:
		for bend in bends:
			for sphere in limb.centres.size():
				var radius := limb.radii[sphere]
				var need := minf(margin, limb.allow[sphere])
				least = minf(least, _clearance(turn * (limb.into_head * (bend * limb.centres[sphere])), radius,
					radius + maxf(need, 0.0)) - need)
				if least < stop:
					return least
	for start in ask.starts.size():
		var needs := ask.start_needs[start]
		for step in range(1, PATH_SAMPLES):
			var bend := Basis.from_euler(ask.starts[start].lerp(pose, float(step) / PATH_SAMPLES))
			for turn in ask.path_heads:
				for sphere in limb.centres.size():
					var radius := limb.radii[sphere]
					var need := needs[sphere]
					least = minf(least, _clearance(turn * (limb.into_head * (bend * limb.centres[sphere])), radius,
						radius + maxf(need, 0.0)) - need)
					if least < stop:
						return least
	return least


# How far the head turns each way before what shows of it sinks into the body below it, and how far
# the daze may roll it.
func _look_limits() -> void:
	var placed := _frame * _head_points
	var lowest := INF
	for point in placed:
		lowest = minf(lowest, point.y)
	_ground.resize(_ground_size * _ground_size)
	_ground.fill(-INF)
	var floor_height := lowest - LOOK_SINK
	var far := _ground_corner + Vector2.ONE * (_ground_size * LOOK_CELL)
	for part in _body_parts:
		if part.bounds.end.y < floor_height:
			continue
		for surface in part.vertices.size():
			var corners := part.place * part.vertices[surface]
			var order := part.indices[surface]
			var indexed := not order.is_empty()
			var count := order.size() if indexed else corners.size()
			for corner in range(0, count - 2, 3):
				var a := corners[order[corner]] if indexed else corners[corner]
				var b := corners[order[corner + 1]] if indexed else corners[corner + 1]
				var c := corners[order[corner + 2]] if indexed else corners[corner + 2]
				var high := a.max(b).max(c)
				if high.y < floor_height:
					continue
				var low := a.min(b).min(c)
				if high.x < _ground_corner.x or low.x > far.x or high.z < _ground_corner.y or low.z > far.y:
					continue
				_raise_triangle(a, b, c, low, high)
	var peak := -INF
	for height in _ground:
		peak = maxf(peak, height)
	# Note how low the head already sits hidden in each cell at rest, and the lowest point that
	# shows in each column of the head.
	var hidden := PackedFloat32Array()
	hidden.resize(_ground.size())
	hidden.fill(INF)
	var columns := {}
	for index in placed.size():
		var point := placed[index]
		if point.y >= peak:
			continue
		var cell := _cell(point)
		if cell < 0:
			continue
		if _ground[cell] > point.y:
			hidden[cell] = minf(hidden[cell], point.y)
		elif point.y <= peak - LOOK_SINK:
			var local := _head_points[index]
			var column := Vector2i(floori(local.x / LOOK_GRAIN), floori(local.z / LOOK_GRAIN))
			var under: int = columns.get(column, -1)
			if under < 0 or local.y < _head_points[under].y:
				columns[column] = index
	_hidden = _spread_low(hidden)
	var low_points := PackedVector3Array()
	for index: int in columns.values():
		low_points.append(_head_points[index])
	look = Vector2(_look_side(low_points, 1.0), _look_side(low_points, -1.0))
	daze_roll = _daze_limit(low_points)


# Lays a body triangle into the height map: one inside a cell raises it to the triangle's top,
# and one that spans cells lays its corners and its edges, for walls seen edge-on, and if it is
# wide enough to cover cells its edges miss, its inside.
func _raise_triangle(a: Vector3, b: Vector3, c: Vector3, low: Vector3, high: Vector3) -> void:
	var x0 := floori((low.x - _ground_corner.x) / LOOK_CELL)
	var x1 := floori((high.x - _ground_corner.x) / LOOK_CELL)
	var z0 := floori((low.z - _ground_corner.y) / LOOK_CELL)
	var z1 := floori((high.z - _ground_corner.y) / LOOK_CELL)
	if x1 == x0 and z1 == z0:
		if x0 >= 0 and z0 >= 0 and x0 < _ground_size and z0 < _ground_size:
			var cell := z0 * _ground_size + x0
			_ground[cell] = maxf(_ground[cell], high.y)
		return
	_raise_ground(a)
	_raise_ground(b)
	_raise_ground(c)
	for edge in 3:
		var from := a if edge == 0 else (b if edge == 1 else c)
		var to := b if edge == 0 else (c if edge == 1 else a)
		var cuts := floori(from.distance_to(to) / LOOK_CELL)
		for cut in range(1, cuts + 1):
			_raise_ground(from.lerp(to, float(cut) / float(cuts + 1)))
	if x1 - x0 < 2 or z1 - z0 < 2:
		return
	var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
	if absf(area) < 0.000001:
		return
	for z in range(maxi(z0, 0), mini(z1, _ground_size - 1) + 1):
		var depth := _ground_corner.y + (z + 0.5) * LOOK_CELL
		for x in range(maxi(x0, 0), mini(x1, _ground_size - 1) + 1):
			var across := _ground_corner.x + (x + 0.5) * LOOK_CELL
			var u := ((b.x - across) * (c.z - depth) - (c.x - across) * (b.z - depth)) / area
			var v := ((c.x - across) * (a.z - depth) - (a.x - across) * (c.z - depth)) / area
			if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
				var cell := z * _ground_size + x
				_ground[cell] = maxf(_ground[cell], u * a.y + v * b.y + (1.0 - u - v) * c.y)


func _raise_ground(point: Vector3) -> void:
	var x := floori((point.x - _ground_corner.x) / LOOK_CELL)
	var z := floori((point.z - _ground_corner.y) / LOOK_CELL)
	if x >= 0 and z >= 0 and x < _ground_size and z < _ground_size:
		_ground[z * _ground_size + x] = maxf(_ground[z * _ground_size + x], point.y)


# The ground cell under a driver-space point, or -1 off the map.
func _cell(point: Vector3) -> int:
	var x := floori((point.x - _ground_corner.x) / LOOK_CELL)
	var z := floori((point.z - _ground_corner.y) / LOOK_CELL)
	if x < 0 or z < 0 or x >= _ground_size or z >= _ground_size:
		return -1
	return z * _ground_size + x


# Each cell takes the lowest of itself and its neighbours, so a point turning into a cell beside
# where the head was hidden still finds it.
func _spread_low(grid: PackedFloat32Array) -> PackedFloat32Array:
	var spread := grid.duplicate()
	for z in _ground_size:
		for x in _ground_size:
			var height := grid[z * _ground_size + x]
			if height == INF:
				continue
			for near_z in range(maxi(z - 1, 0), mini(z + 1, _ground_size - 1) + 1):
				for near_x in range(maxi(x - 1, 0), mini(x + 1, _ground_size - 1) + 1):
					var cell := near_z * _ground_size + near_x
					spread[cell] = minf(spread[cell], height)
	return spread


func _look_side(low: PackedVector3Array, side: float) -> float:
	if low.is_empty():
		return LOOK_MAX
	var clear := 0.0
	var turn := LOOK_STEP
	while turn <= LOOK_MAX + 0.001:
		if _sinks(low, Basis(Vector3.UP, side * turn)):
			var sunk := turn
			for step in LOOK_BISECTIONS:
				var middle := (clear + sunk) * 0.5
				if _sinks(low, Basis(Vector3.UP, side * middle)):
					sunk = middle
				else:
					clear = middle
			return clear
		clear = turn
		turn += LOOK_STEP
	return LOOK_MAX


# Whether a point of the head turned by [param turn] sinks into the body, below where the head hid
# there at rest.
func _sinks(low: PackedVector3Array, turn: Basis) -> bool:
	for point in Transform3D(_frame.basis * turn, _frame.origin) * low:
		var cell := _cell(point)
		if cell >= 0 and _ground[cell] - point.y > LOOK_SINK and _hidden[cell] - point.y > LOOK_SINK:
			return true
	return false


# How far the daze may roll the head. All round its sway, on top of a steer turn either way that the
# look limits allow, the rolled head keeps clear of the arms, with the hands on the wheel, holding an
# item, or on their way up into the flail as the roll fades, and doesn't sink into the body. Each
# arm sphere keeps MARGIN from the head, PATH_MARGIN on its way up, or what it has at that turn
# without the roll less REST_SLACK. A turn that already sinks the head is the look limits' to stop.
func _daze_limit(low: PackedVector3Array) -> float:
	# Each arm's poses through the daze, as [bend, how much of the roll plays, margin].
	var poses := []
	for index in 2:
		var starts: Array[Vector3] = [Vector3.ZERO, Vector3(0.0, 0.0, STEER_ROLL), Vector3(0.0, 0.0, -STEER_ROLL)]
		if index == 1:
			starts.append(HELD_POSE)
		var bends := []
		for start in starts:
			for reach in DAZE_REACH:
				bends.append([Basis.from_euler(start.lerp(flail[index], reach)), 1.0 - reach,
					MARGIN if reach == 0.0 else PATH_MARGIN])
		poses.append(bends)
	# Each point of the sway as [yaw, roll at full scale, what each arm sphere needs there in pose
	# order, whether the head already sinks at that yaw].
	var sways := []
	for steer: float in [0.0, -STEER_TURN, STEER_TURN]:
		for phase in DAZE_PHASES:
			var angle := TAU * phase / DAZE_PHASES
			var yaw := clampf(steer + DAZE_SWAY.x * sin(angle), -look.y, look.x)
			var turn := Basis(Vector3.UP, yaw)
			var needs := PackedFloat32Array()
			for index in 2:
				var limb := _limbs[index]
				for pose: Array in poses[index]:
					var bend: Basis = pose[0]
					for sphere in limb.centres.size():
						var radius := limb.radii[sphere]
						var held := _clearance(turn.transposed() * (limb.into_head * (bend * limb.centres[sphere])), radius,
							radius + MARGIN + REST_SLACK)
						needs.append(minf(minf(pose[2], limb.allow[sphere]), held - REST_SLACK))
			sways.append([yaw, DAZE_SWAY.y * cos(angle), needs, _sinks(low, turn)])
	for scale in DAZE_SCALES:
		if _daze_clears(poses, sways, low, scale):
			return DAZE_SWAY.y * scale
	return 0.0


# Whether the daze clears the arms and the body with its roll at [param scale] of DAZE_SWAY.y.
func _daze_clears(poses: Array, sways: Array, low: PackedVector3Array, scale: float) -> bool:
	for sway: Array in sways:
		var yaw: float = sway[0]
		var roll: float = sway[1] * scale
		if not sway[3] and _sinks(low, Basis.from_euler(Vector3(0.0, yaw, roll))):
			return false
		var needs: PackedFloat32Array = sway[2]
		var at := 0
		for index in 2:
			var limb := _limbs[index]
			for pose: Array in poses[index]:
				var turn := Basis.from_euler(Vector3(0.0, yaw, roll * pose[1])).transposed()
				var bend: Basis = pose[0]
				for sphere in limb.centres.size():
					var radius := limb.radii[sphere]
					var need := needs[at]
					at += 1
					if _clearance(turn * (limb.into_head * (bend * limb.centres[sphere])), radius,
							radius + maxf(need, 0.0)) - need < 0.0:
						return false
	return true


# How far the slump may hang the head forward. On the way down and all through its shake, within the
# look limits, the hung head keeps clear of the hands dropping off the wheel into the lap: each arm
# sphere keeps MARGIN from it, which also covers the head's bob, or what it has there with the head
# up less REST_SLACK.
func _slump_limit() -> float:
	# Each point of the slump as [how far down it is, yaw, each arm sphere's middle in head space,
	# its radius and what it needs].
	var samples := []
	for reach in SLUMP_REACH:
		var turns: Array[float] = [0.0]
		if reach == 1.0:
			turns = SLUMP_TURNS
		for turn in turns:
			var yaw := clampf(SLUMP_SHAKE * turn, -look.y, look.x)
			var centres := PackedVector3Array()
			var radii := PackedFloat32Array()
			var needs := PackedFloat32Array()
			for index in 2:
				var limb := _limbs[index]
				var bend := Basis.from_euler(SLUMP_ARMS[index] * reach)
				for sphere in limb.centres.size():
					var radius := limb.radii[sphere]
					var centre := limb.into_head * (bend * limb.centres[sphere])
					var up := _clearance(Basis(Vector3.UP, yaw).transposed() * centre, radius,
						radius + MARGIN + REST_SLACK)
					centres.append(centre)
					radii.append(radius)
					needs.append(minf(limb.allow[sphere], up - REST_SLACK))
			samples.append([reach, yaw, centres, radii, needs])
	for scale in SLUMP_SCALES:
		if _slump_clears(samples, SLUMP_HANG * scale):
			return SLUMP_HANG * scale
	return 0.0


# Whether the slump clears the hands with the head hung [param hang] forward once they are down.
func _slump_clears(samples: Array, hang: float) -> bool:
	for sample: Array in samples:
		var turn := Basis.from_euler(Vector3(hang * sample[0], sample[1], 0.0)).transposed()
		var centres: PackedVector3Array = sample[2]
		var radii: PackedFloat32Array = sample[3]
		var needs: PackedFloat32Array = sample[4]
		for sphere in centres.size():
			var need := needs[sphere]
			if _clearance(turn * centres[sphere], radii[sphere], radii[sphere] + maxf(need, 0.0)) - need < 0.0:
				return false
	return true


# A node's transform relative to [param top], one of its ancestors.
static func _space(node: Node3D, top: Node) -> Transform3D:
	var place := Transform3D.IDENTITY
	while node != null and node != top:
		place = node.transform * place
		node = node.get_parent() as Node3D
	return place


static func _shown(node: Node, top: Node) -> bool:
	while node != null and node != top:
		var spatial := node as Node3D
		if spatial != null and not spatial.visible:
			return false
		node = node.get_parent()
	return true


# The shown meshes at and under [param node], leaving out the [param skip] subtrees.
static func _meshes(node: Node, top: Node, skip: Array) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var nodes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		nodes.push_front(node)
	for child in nodes:
		var part := child as MeshInstance3D
		# A shadow-only mesh repeats the parts it casts for.
		if (part.mesh == null or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				or not _shown(part, top)):
			continue
		var skipped := false
		for other in skip:
			var cut := other as Node
			if cut != null and (part == cut or cut.is_ancestor_of(part)):
				skipped = true
		if not skipped:
			found.append(part)
	return found
