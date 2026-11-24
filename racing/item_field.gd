extends Node3D
## Host advances the field once per physics tick during the race. Guests construct
## ItemField.new(true) and only apply validated presentation snapshots.

signal hit(effect_id: int, kind: int, owner_slot: int, target_slot: int, point: Vector3)

enum Kind { STRAIGHT, RICOCHET, FORWARD_SEEKER, LEADER_SEEKER, TRAP, TIMED_BLAST, RADIUS_SWEEP, RETURN_DISC }

const MAX_EFFECTS := 24
const MAX_SLOTS := 64
const MAX_ID := 16777215 # Integer IDs stored exactly in a float32 snapshot component.
const MAX_COORDINATE := 100000.0
const KART_RADIUS := 1.42
const OWNER_GRACE := 0.28
const LEADER_WARNING := 1.15
const TRAP_ARM_TIME := 0.25
const BLAST_FUSE := 1.0
const BLAST_RADIUS := 5.0
const SWEEP_RADIUS := 7.0
const LIFETIMES := [2.5, 3.0, 3.0, 6.0, 12.0, 1.35, 0.65, 1.85]
const SHOT_SPEEDS := [36.0, 34.0, 35.0, 37.0]
const SHOT_RADIUS := 0.38
const AIM_EPSILON := 0.0001
const WALL_NUDGE := 0.012
const SNAPSHOT_STRIDE := 2

class Driver:
	var slot: int
	var from: Vector3
	var to: Vector3
	var progress: float

class Effect:
	var id: int
	var kind: int
	var owner_slot: int
	var at: Vector3
	var direction: Vector3
	var age := 0.0
	var bounces := 2
	var target_slot := -1
	var target_point := Vector3.ZERO
	var victims: Dictionary[int, bool] = {}

class Strike:
	var effect: Effect
	var slot: int
	var time: float
	var point: Vector3

var _presentation_only: bool
var _next_id := 1
var _effects: Array[Effect] = []
var _route := PackedVector3Array()
var _walls: Array[PackedVector2Array] = []
var _warned_slots := {}
var _visuals: Dictionary[int, Node3D] = {}
var _visual_kinds: Dictionary[int, int] = {}
var _visual_pool: Dictionary[int, Array] = {}


func _init(presentation_only: bool = false) -> void:
	_presentation_only = presentation_only


## Supply the closed, world-space course samples and distance to the rail
## (4.75 on both campus courses). Call between races. An empty route enables
## open-field use, where a ricochet shot flies straight.
func configure_route(route: PackedVector3Array, rail_half_width: float = 4.75) -> void:
	if _presentation_only:
		return
	_route = route.duplicate()
	_walls.clear()
	if _route.size() > 2 and _route[0].is_equal_approx(_route[-1]):
		_route.resize(_route.size() - 1)
	if _route.size() < 3 or not is_finite(rail_half_width) or rail_half_width <= 0.0 or rail_half_width > MAX_COORDINATE:
		_route.clear()
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in _route.size():
		var point := _route[i]
		if not _valid_point(point):
			_route.clear()
			return
		var incoming := (point - _route[posmod(i - 1, _route.size())]).normalized()
		var outgoing := (_route[(i + 1) % _route.size()] - point).normalized()
		# Match the miter used for the visible course rail.
		var side := (incoming + outgoing).normalized().cross(Vector3.UP)
		var offset := side * rail_half_width / maxf(side.dot(outgoing.cross(Vector3.UP)), 0.72)
		left.append(_xz(point + offset))
		right.append(_xz(point - offset))
	_walls.assign([left, right])


## Launch at road height in world coordinates. The caller chooses the release
## point, such as ahead of the bumper for a shot or behind it for a trap.
## Returns a positive ID on success or 0 if the effect could not be spawned.
func spawn(kind: int, owner_slot: int, at: Vector3, forward: Vector3 = Vector3.FORWARD) -> int:
	if _presentation_only or not _valid_kind(kind) or not _valid_point(at):
		return 0
	if owner_slot < 0 or owner_slot >= MAX_SLOTS or _effects.size() >= MAX_EFFECTS or _next_id > MAX_ID:
		return 0
	var direction := Vector3(forward.x, 0.0, forward.z)
	var moving := kind <= Kind.LEADER_SEEKER or kind == Kind.RETURN_DISC
	if moving and (not _valid_point(direction) or direction.length_squared() < AIM_EPSILON):
		return 0
	var effect := Effect.new()
	effect.id = _next_id
	effect.kind = kind
	effect.owner_slot = owner_slot
	effect.at = at
	effect.direction = direction.normalized() if moving else Vector3.FORWARD
	_next_id += 1
	_effects.append(effect)
	return effect.id


## Slots are stable array indices. Active slots are Node3D karts with `finished`
## and `progress` properties. Null or finished slots are ignored. Capture before
## kart motion. For a recovery teleport, replace that slot's start with its
## post-teleport position, or Vector3.INF to use the kart's final position.
static func capture_positions(slots: Array) -> PackedVector3Array:
	var positions := PackedVector3Array()
	for i in mini(slots.size(), MAX_SLOTS):
		positions.append(slots[i].global_position if _active(slots[i]) else Vector3.INF)
	return positions


## Advance after kart motion. Omit previous_positions for stationary targets.
## Hits arrive in contact-time order, then effect ID and slot order for ties.
## Finish stepping existing effects before spawning effects released at tick end.
func advance(dt: float, slots: Array, previous_positions: PackedVector3Array = PackedVector3Array()) -> void:
	if _presentation_only or not is_finite(dt) or dt <= 0.0:
		return
	var drivers: Array[Driver] = []
	for slot in mini(slots.size(), MAX_SLOTS):
		if not _active(slots[slot]):
			continue
		var driver := Driver.new()
		driver.slot = slot
		driver.to = slots[slot].global_position
		if not _valid_point(driver.to):
			continue
		driver.from = previous_positions[slot] if slot < previous_positions.size() and _valid_point(previous_positions[slot]) else driver.to
		driver.progress = slots[slot].progress
		drivers.append(driver)

	var strikes: Array[Strike] = []
	var survivors: Array[Effect] = []
	for effect in _effects:
		var limit := minf(dt, LIFETIMES[effect.kind] - effect.age)
		var survives: bool
		if effect.kind == Kind.RETURN_DISC:
			survives = _advance_disc(effect, drivers, limit, dt, strikes)
		elif effect.kind <= Kind.LEADER_SEEKER:
			survives = _advance_shot(effect, drivers, limit, dt, strikes)
		else:
			survives = _advance_area(effect, drivers, limit, dt, strikes)
		effect.age += limit
		if survives and effect.age < LIFETIMES[effect.kind] and _valid_point(effect.at):
			survivors.append(effect)
	_effects = survivors
	_sync_visuals(presentation_snapshot())

	strikes.sort_custom(_strike_before)
	for strike in strikes:
		hit.emit(strike.effect.id, strike.effect.kind, strike.effect.owner_slot, strike.slot, strike.point)


## Remove live effects and hide their visuals on race reset or course change.
func clear() -> void:
	_effects.clear()
	_sync_visuals(PackedVector4Array())


func clear_hazards(at: Vector3, radius: float, sweep_id: int) -> void:
	if _presentation_only:
		return
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		if effect.id != sweep_id and _planar(effect.at - at).length_squared() <= radius * radius:
			_effects.remove_at(i)


## Complete visual state, ordered by ID. Each effect takes two Vector4s:
## (world x, y, z, id), (kind, yaw radians, normalized age, warned slot or -1).
## A warning row is positioned at the locked leader until launch. Unlocked
## leader shots first appear after a target is selected in advance(). The same
## ID identifies an effect from its first row through expiry.
func presentation_snapshot() -> PackedVector4Array:
	var rows := PackedVector4Array()
	for effect in _effects:
		if effect.kind == Kind.LEADER_SEEKER and effect.target_slot < 0:
			continue
		var warning := effect.kind == Kind.LEADER_SEEKER and effect.age < LEADER_WARNING
		var point := effect.target_point if warning else effect.at
		rows.append(Vector4(point.x, point.y, point.z, effect.id))
		rows.append(Vector4(effect.kind, atan2(effect.direction.x, effect.direction.z),
			effect.age / LIFETIMES[effect.kind], effect.target_slot if warning else -1))
	return rows


## Validate before changing any guest visuals. The caller handles race IDs and
## stale packet ordering with the enclosing LAN snapshot sequence.
func apply_presentation_snapshot(rows: Variant) -> bool:
	if not _presentation_only or not validate_presentation_snapshot(rows):
		return false
	_sync_visuals(rows)
	return true


static func validate_presentation_snapshot(rows: Variant) -> bool:
	if not rows is PackedVector4Array or rows.size() > MAX_EFFECTS * SNAPSHOT_STRIDE or rows.size() % SNAPSHOT_STRIDE != 0:
		return false
	var last_id := 0.0
	for i in range(0, rows.size(), SNAPSHOT_STRIDE):
		var point: Vector4 = rows[i]
		var state: Vector4 = rows[i + 1]
		if not point.is_finite() or not state.is_finite() or not _valid_point(Vector3(point.x, point.y, point.z)):
			return false
		if point.w <= last_id or point.w > MAX_ID or point.w != floorf(point.w):
			return false
		if state.x < 0.0 or state.x >= LIFETIMES.size() or state.x != floorf(state.x):
			return false
		if absf(state.y) > PI + 0.00001 or state.z < 0.0 or state.z > 1.0:
			return false
		if state.w != -1.0:
			if int(state.x) != Kind.LEADER_SEEKER or state.z > LEADER_WARNING / LIFETIMES[Kind.LEADER_SEEKER] + 0.00001:
				return false
			if state.w < 0.0 or state.w >= MAX_SLOTS or state.w != floorf(state.w):
				return false
		last_id = point.w
	return true


func _advance_shot(effect: Effect, drivers: Array[Driver], limit: float, dt: float, strikes: Array[Strike]) -> bool:
	var start := 0.0
	var target: Driver
	if effect.kind == Kind.LEADER_SEEKER:
		if effect.target_slot < 0:
			for driver in drivers:
				if driver.slot != effect.owner_slot and (target == null or driver.progress > target.progress):
					target = driver
			if target == null:
				return false
			effect.target_slot = target.slot
		else:
			for driver in drivers:
				if driver.slot == effect.target_slot:
					target = driver
					break
		if target == null:
			return false
		effect.target_point = target.to
		start = maxf(0.0, LEADER_WARNING - effect.age)
		# The warning charges in place. Point down the route as the shot launches.
		if effect.age < LEADER_WARNING:
			if start <= limit:
				var launch_aim := _leader_aim(effect.at, target.to)
				if launch_aim.length_squared() > AIM_EPSILON:
					effect.direction = launch_aim.normalized()
			if start >= limit:
				return true
		else:
			_steer(effect, _leader_aim(effect.at, target.to), 5.0 * limit)
	elif effect.kind == Kind.FORWARD_SEEKER:
		var nearest := 29.0 * 29.0
		for driver in drivers:
			var offset := _planar(driver.to - effect.at)
			var distance := offset.length_squared()
			if driver.slot != effect.owner_slot and distance < nearest and effect.direction.dot(offset.normalized()) > 0.35:
				nearest = distance
				target = driver
		if target != null:
			_steer(effect, target.to - effect.at, 3.4 * limit)

	var speed: float = SHOT_SPEEDS[effect.kind]
	while start < limit:
		var end := effect.at + effect.direction * speed * (limit - start)
		var wall := _wall_crossing(effect.at, end)
		var leg_end := lerpf(start, limit, wall.z)
		end = effect.at.lerp(end, wall.z)
		var first: Strike
		for driver in drivers:
			if target != null and effect.kind == Kind.LEADER_SEEKER and driver != target:
				continue
			var candidate := _contact(effect, driver, effect.at, end, Vector2(start, leg_end), dt, Vector2(SHOT_RADIUS, SHOT_RADIUS))
			if candidate != null and (first == null or _strike_before(candidate, first)):
				first = candidate
		if first != null:
			strikes.append(first)
			return false
		effect.at = end
		if wall.x == 0.0 and wall.y == 0.0:
			break
		if effect.kind != Kind.RICOCHET or effect.bounces == 0:
			return false
		var normal := Vector3(wall.x, 0.0, wall.y)
		effect.direction = effect.direction.bounce(normal)
		effect.at += effect.direction * WALL_NUDGE
		effect.bounces -= 1
		start = leg_end
	return true


func _advance_area(effect: Effect, drivers: Array[Driver], limit: float, dt: float, strikes: Array[Strike]) -> bool:
	var start := 0.0
	var radii: Vector2
	match effect.kind:
		Kind.TRAP:
			start = maxf(0.0, TRAP_ARM_TIME - effect.age)
			radii = Vector2(0.62, 0.62)
		Kind.TIMED_BLAST:
			if effect.age >= BLAST_FUSE:
				return true
			start = BLAST_FUSE - effect.age
			radii = Vector2(BLAST_RADIUS, BLAST_RADIUS)
		Kind.RADIUS_SWEEP:
			radii = Vector2(_sweep_radius(effect.age), _sweep_radius(effect.age + limit))
	if start > limit:
		return true
	var first: Strike
	var end := start if effect.kind == Kind.TIMED_BLAST else limit
	for driver in drivers:
		if effect.victims.has(driver.slot) or (driver.slot == effect.owner_slot and effect.kind == Kind.RADIUS_SWEEP):
			continue
		var strike := _contact(effect, driver, effect.at, effect.at, Vector2(start, end), dt, radii)
		if strike == null:
			continue
		if effect.kind == Kind.TRAP:
			if first == null or _strike_before(strike, first):
				first = strike
		else:
			effect.victims[driver.slot] = true
			strikes.append(strike)
	if first != null:
		strikes.append(first)
		return false
	return true


func _advance_disc(effect: Effect, drivers: Array[Driver], limit: float, dt: float, strikes: Array[Strike]) -> bool:
	const OUTBOUND_TIME := 0.44
	const FLIGHT_SPEED := 39.0
	var from := effect.at
	var returning := effect.age >= OUTBOUND_TIME
	var owner: Driver
	for driver in drivers:
		if driver.slot == effect.owner_slot:
			owner = driver
			break
	if owner == null or limit <= 0.0:
		return false
	if returning:
		var aim := _planar(owner.to - from)
		if aim.length_squared() < AIM_EPSILON:
			return false
		effect.direction = aim.normalized()
	var end := from + effect.direction * FLIGHT_SPEED * limit
	var fraction := _wall_crossing(from, end).z if not returning else 1.0
	end = from.lerp(end, fraction)
	var caught := false
	if returning:
		var intercept := _contact(effect, owner, from, end, Vector2(0.0, limit), dt, Vector2(0.52, 0.52))
		if intercept != null:
			fraction = intercept.time / limit
			end = from.lerp(end, fraction)
			caught = true
	for driver in drivers:
		if driver == owner or effect.victims.has(driver.slot):
			continue
		var strike := _contact(effect, driver, from, end, Vector2(0.0, limit * fraction), dt, Vector2(0.52, 0.52))
		if strike != null:
			effect.victims[driver.slot] = true
			strikes.append(strike)
	effect.at = end
	if not returning and fraction < 1.0:
		effect.age = OUTBOUND_TIME
	return not caught


static func _contact(effect: Effect, driver: Driver, from: Vector3, to: Vector3, window: Vector2, dt: float, radii: Vector2) -> Strike:
	var start := window.x
	if driver.slot == effect.owner_slot:
		start = maxf(start, OWNER_GRACE - effect.age)
	if start > window.y:
		return null
	var skip := (start - window.x) / (window.y - window.x) if window.y > window.x else 0.0
	var from_clipped := from.lerp(to, skip)
	var driver_start := driver.from.lerp(driver.to, start / dt)
	var driver_end := driver.from.lerp(driver.to, window.y / dt)
	var relative := from_clipped - driver_start
	var movement := (to - driver_end) - relative
	var radius := lerpf(radii.x, radii.y, skip) + KART_RADIUS
	var growth := (radii.y - radii.x) * (1.0 - skip)
	var fraction := _first_overlap(relative, movement, radius, growth)
	if fraction > 1.0:
		return null
	var strike := Strike.new()
	strike.effect = effect
	strike.slot = driver.slot
	strike.time = lerpf(start, window.y, fraction)
	strike.point = driver_start.lerp(driver_end, fraction)
	return strike


static func _first_overlap(relative: Vector3, movement: Vector3, radius: float, growth: float) -> float:
	# Solve |relative + movement * t|² = (radius + growth * t)² for first contact.
	var c := relative.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var half_b := relative.dot(movement) - radius * growth
	var a := movement.length_squared() - growth * growth
	var discriminant := half_b * half_b - a * c
	if discriminant < 0.0:
		return INF
	var denominator := sqrt(discriminant) - half_b
	return c / denominator if denominator > 0.0 else INF


func _wall_crossing(from: Vector3, to: Vector3) -> Vector3:
	var origin := _xz(from)
	var motion := _xz(to) - origin
	var result := Vector3(0.0, 0.0, 1.0)
	for rail in _walls:
		for i in rail.size():
			var edge := rail[(i + 1) % rail.size()] - rail[i]
			var cross := motion.cross(edge)
			if absf(cross) < AIM_EPSILON:
				continue
			var offset := rail[i] - origin
			var time := offset.cross(edge) / cross
			if time < 0.0 or time > result.z or edge.is_zero_approx():
				continue
			var along := offset.cross(motion) / cross
			if along >= 0.0 and along <= 1.0:
				var normal := edge.orthogonal().normalized()
				result = Vector3(normal.x, normal.y, time)
	return result


func _leader_aim(at: Vector3, target: Vector3) -> Vector3:
	if _wall_crossing(at, target).z >= 1.0:
		return _planar(target - at)
	# Follow the course in race direction when a barrier blocks the direct line.
	var closest := INF
	var segment := 0
	var center := at
	for i in _route.size():
		var point := Geometry3D.get_closest_point_to_segment(at, _route[i], _route[(i + 1) % _route.size()])
		var distance := at.distance_squared_to(point)
		if distance < closest:
			closest = distance
			center = point
			segment = i
	var lookahead := 6.0
	for i in _route.size():
		var next := _route[(segment + i + 1) % _route.size()]
		var length := center.distance_to(next)
		if length >= lookahead:
			return _planar(center.lerp(next, lookahead / length) - at)
		lookahead -= length
		center = next
	return _planar(target - at)


static func _steer(effect: Effect, aim: Vector3, max_turn: float) -> void:
	var planar := _planar(aim)
	if planar.length_squared() > AIM_EPSILON:
		var turn := effect.direction.signed_angle_to(planar, Vector3.UP)
		effect.direction = effect.direction.rotated(Vector3.UP, clampf(turn, -max_turn, max_turn))


static func _strike_before(a: Strike, b: Strike) -> bool:
	if a.time != b.time:
		return a.time < b.time
	if a.effect.id != b.effect.id:
		return a.effect.id < b.effect.id
	return a.slot < b.slot


static func _active(kart: Variant) -> bool:
	return typeof(kart) == TYPE_OBJECT and is_instance_valid(kart) and kart is Node3D and kart.is_inside_tree() and not kart.finished


static func _sweep_radius(age: float) -> float:
	return lerpf(0.45, SWEEP_RADIUS, clampf(age / LIFETIMES[Kind.RADIUS_SWEEP], 0.0, 1.0))


static func _valid_kind(kind: int) -> bool:
	return kind >= 0 and kind < LIFETIMES.size()


static func _valid_point(point: Vector3) -> bool:
	return point.is_finite() and maxf(absf(point.x), maxf(absf(point.y), absf(point.z))) <= MAX_COORDINATE


static func _planar(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


static func _xz(vector: Vector3) -> Vector2:
	return Vector2(vector.x, vector.z)


func is_warned(slot: int) -> bool:
	return _warned_slots.has(slot)


func _sync_visuals(rows: PackedVector4Array) -> void:
	_warned_slots.clear()
	var incoming: Dictionary[int, int] = {}
	for i in range(0, rows.size(), SNAPSHOT_STRIDE):
		incoming[int(rows[i].w)] = int(rows[i + 1].x)
	for id in _visuals.keys():
		if not incoming.has(id) or incoming[id] != _visual_kinds[id]:
			var visual := _visuals[id]
			var kind := _visual_kinds[id]
			var pool: Array = _visual_pool.get(kind, [])
			visual.hide()
			if pool.size() < 2:
				pool.append(visual)
				_visual_pool[kind] = pool
			else:
				remove_child(visual)
				visual.queue_free()
			_visuals.erase(id)
			_visual_kinds.erase(id)

	for i in range(0, rows.size(), SNAPSHOT_STRIDE):
		var point := rows[i]
		var state := rows[i + 1]
		var id := int(point.w)
		var kind := int(state.x)
		var visual: Node3D = _visuals.get(id)
		if visual == null:
			var pool: Array = _visual_pool.get(kind, [])
			visual = _build_visual(kind) if pool.is_empty() else pool.pop_back()
			if visual.get_parent() == null:
				add_child(visual)
			_visuals[id] = visual
			_visual_kinds[id] = kind
		visual.global_position = Vector3(point.x, point.y, point.z)
		visual.global_rotation = Vector3(0.0, state.y, 0.0)
		var body := visual.get_node("Body") as Node3D
		var age: float = state.z * LIFETIMES[kind]
		if kind == Kind.LEADER_SEEKER:
			var warning := visual.get_node("Warning") as Node3D
			warning.visible = state.w >= 0.0
			if warning.visible:
				_warned_slots[int(state.w)] = true
			body.visible = not warning.visible
			warning.scale = Vector3(1.0, 1.0, 1.0) * (1.0 + 0.12 * sin(age * TAU * 4.0))
		elif kind == Kind.TIMED_BLAST:
			var footprint := visual.get_node("Footprint") as Node3D
			var armed := age >= BLAST_FUSE
			body.visible = not armed
			var pulse := 0.9 + sin(age * TAU * 4.0) * 0.08
			var radius := BLAST_RADIUS if armed else BLAST_RADIUS * pulse
			footprint.scale = Vector3(radius, 1.0 if armed else 0.35, radius)
		elif kind == Kind.RADIUS_SWEEP:
			var radius := _sweep_radius(age)
			body.scale = Vector3(radius, 0.7, radius)
		elif kind == Kind.RETURN_DISC:
			body.rotation.y = age * TAU * 5.0
		visual.show()


func _build_visual(kind: int) -> Node3D:
	var visual := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	visual.add_child(body)
	var brass := _material(Color("#efb857"), 0.35)
	var enamel := _material(Color("#182633"), 0.0)
	match kind:
		Kind.STRAIGHT:
			# Steam-gantry piston with a glowing forward tip.
			_cylinder(body, Vector3(0, 0.46, 0), 0.16, 0.27, 0.93, brass).rotation.x = PI * 0.5
			_cylinder(body, Vector3(0, 0.46, 0.43), 0.04, 0.17, 0.23, _material(Color("#fff0bd"), 0.9)).rotation.x = PI * 0.5
		Kind.RICOCHET:
			# Rail buffer with beveled, striped enamel bands.
			_cylinder(body, Vector3(0, 0.40, 0), 0.40, 0.40, 0.22, enamel)
			_ring(body, Vector3(0, 0.45, 0), 0.30, 0.46, _material(Color("#ff8d4c"), 0.7))
			_box(body, Vector3(0, 0.53, 0), Vector3(0.53, 0.06, 0.13), brass)
		Kind.FORWARD_SEEKER:
			# Flight hall glider, with a swept pair of wings.
			var cyan := _material(Color("#65eaff"), 0.65)
			_box(body, Vector3(0, 0.55, 0), Vector3(0.22, 0.16, 0.98), enamel)
			for side: float in [-1.0, 1.0]:
				_box(body, Vector3(0.36 * side, 0.55, -0.05), Vector3(0.73, 0.08, 0.32), cyan).rotation.y = side * 0.48
			_box(body, Vector3(0, 0.55, 0.45), Vector3(0.13, 0.09, 0.22), cyan)
		Kind.LEADER_SEEKER:
			# Tower bell and a ground reticle during the warning.
			var red := _material(Color("#ff594a"), 0.95)
			_cylinder(body, Vector3(0, 0.62, 0), 0.23, 0.42, 0.59, brass)
			_ring(body, Vector3(0, 0.35, 0), 0.31, 0.46, red)
			var warning := Node3D.new()
			warning.name = "Warning"
			visual.add_child(warning)
			_ring(warning, Vector3(0, 0.12, 0), 1.54, 1.78, red).scale.y = 0.45
			for side: float in [-1.0, 1.0]:
				_box(warning, Vector3(side * 1.81, 0.38, 0), Vector3(0.16, 0.59, 0.36), red)
		Kind.TRAP:
			# Low Union bollard base with illuminated corner studs.
			var green := _material(Color("#a8ec67"), 0.65)
			_box(body, Vector3(0, 0.11, 0), Vector3(1.06, 0.19, 1.06), enamel).rotation.y = PI * 0.25
			_cylinder(body, Vector3(0, 0.26, 0), 0.21, 0.35, 0.20, brass)
			for angle in range(0, 360, 90):
				var offset := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(angle)) * 0.52
				_cylinder(body, offset + Vector3.UP * 0.23, 0.10, 0.12, 0.12, green)
		Kind.TIMED_BLAST:
			# Steam pressure gauge and its marked discharge zone.
			var amber := _material(Color("#ff9f69"), 0.9)
			_cylinder(body, Vector3(0, 0.34, 0), 0.28, 0.50, 0.58, enamel)
			_ring(body, Vector3(0, 0.54, 0), 0.29, 0.41, amber)
			var footprint := Node3D.new()
			footprint.name = "Footprint"
			visual.add_child(footprint)
			_ring(footprint, Vector3(0, 0.12, 0), 0.95, 1.0, amber)
		Kind.RADIUS_SWEEP:
			# Fountain ripple with two concentric bands.
			_ring(body, Vector3(0, 0.1, 0), 0.95, 1.0, _material(Color("#81f4e6"), 0.9))
			_ring(body, Vector3(0, 0.08, 0), 0.78, 0.84, _material(Color("#5787ed"), 0.5))
		Kind.RETURN_DISC:
			_cylinder(body, Vector3(0, 0.6, 0), 0.36, 0.36, 0.13, enamel)
			_ring(body, Vector3(0, 0.63, 0), 0.31, 0.45, _material(Color("#b099ff"), 0.75))
			_box(body, Vector3(0, 0.68, 0), Vector3(0.12, 0.05, 0.62), brass)
	return visual


static func _material(color: Color, emission: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.45
	material.roughness = 0.34
	material.emission_enabled = emission > 0.0
	material.emission = color
	material.emission_energy_multiplier = emission
	return material


static func _part(parent: Node3D, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.position = at
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


static func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	return _part(parent, at, mesh, material)


static func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, at, mesh, material)


static func _ring(parent: Node3D, at: Vector3, inner: float, outer: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 32
	mesh.ring_segments = 6
	return _part(parent, at, mesh, material)
