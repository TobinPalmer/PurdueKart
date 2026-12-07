extends Node3D
## Host advances the field once per physics tick during the race. Guests construct
## ItemField.new(true) and only apply validated presentation snapshots.

signal hit(effect_id: int, kind: int, owner_slot: int, target_slot: int, point: Vector3)
signal blocked(effect_id: int, kind: int, owner_slot: int, target_slot: int, point: Vector3, defensive_role: int)
signal detonated(kind: int, owner_slot: int, point: Vector3, effect_id: int)
signal mushroom_contact(target_slot: int, point: Vector3)

const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemModel := preload("res://racing/item_model.gd")
const ItemExplosion := preload("res://racing/item_explosion.gd")
const ImpactStars := preload("res://racing/impact_stars.gd")
const GLOW_SHADER := preload("res://racing/item_glow.gdshader")

enum Kind { STRAIGHT, RICOCHET, FORWARD_SEEKER, LEADER_SEEKER, TRAP, TIMED_BLAST, RADIUS_SWEEP, RETURN_DISC }

const LIGHTNING_HIT := -3
const MAX_EFFECTS := 24
const MAX_SLOTS := 64
const MAX_ID := 16777215 # Integer IDs stored exactly in a float32 snapshot component.
const MAX_COORDINATE := 100000.0
const KART_RADIUS := 1.42
const OWNER_GRACE := 0.28
const LEADER_WARNING := 1.15
const LEADER_DESCENT := 0.56
const LEADER_IMPACT_TIME := LEADER_WARNING + LEADER_DESCENT
const LEADER_DODGE_WINDOW := 0.23
const TRAP_ARM_TIME := 0.25
## A forward toss stays in the air this long and arms when it lands.
const TRAP_LOB_TIME := 0.45
const TRAP_LOB_HEIGHT := 2.6
const BLAST_FUSE := 1.0
const BLAST_RADIUS := 5.0
const SWEEP_RADIUS := 7.0
const LIFETIMES := [2.5, 3.0, 3.0, LEADER_IMPACT_TIME, 12.0, BLAST_FUSE, 0.65, 1.85]
const SHOT_SPEEDS := [36.0, 34.0, 35.0]
const SHOT_RADIUS := 0.38
const GREEN_WARNING_RANGE := 22.0
const RED_WARNING_RANGE := 26.0
const GREEN_WARNING_TIME := 0.75
const RED_WARNING_TIME := 1.0
const WARNING_RADIUS := 2.55
const WARNING_HEIGHT := 3.5
const SHELL_SLOT_STRIDE := MAX_SLOTS + 1
const MAP_ROLES := [ItemCatalog.Role.RAPID_FIRE, ItemCatalog.Role.RICOCHET, ItemCatalog.Role.SEEKER,
	ItemCatalog.Role.LEADER_SEEKER, ItemCatalog.Role.TRAP, ItemCatalog.Role.BLAST,
	ItemCatalog.Role.SWEEP, ItemCatalog.Role.RETURN_THROW]
const AIM_EPSILON := 0.0001
const WALL_NUDGE := 0.012
const SNAPSHOT_STRIDE := 2
const VISUAL_FOLLOW_RATE := 44.0
const MAX_IMPACTS := 8
const MAX_EXPLOSIONS := 8
## A hit flashes a star burst, throws spark streaks, and breaks the item into shards that fall and tumble.
const IMPACT_DARTS := 4
const IMPACT_SHARDS := 7
const IMPACT_LIFETIME := 0.5
const IMPACT_FLASH_TIME := 0.12
const IMPACT_SPARK_TIME := 0.3
const SHARD_GRAVITY := 20.0
## A shell that runs out of road breaks into a few shards and a puff of dust.
const SHATTER_SHARDS := 5
const SHATTER_LIFETIME := 0.45
const SHATTER_PUFF_TIME := 0.4
## A guest sees a kart start to stagger and gets the host's cue for that hit within this long of each other.
const CUE_MATCH_TIME := 0.35
const IMPACT_SHADER := preload("res://racing/item_impact.gdshader")
## The thrown peel model: its scale, the height of its origin, and its base below that origin.
const TRAP_SIZE := 1.18
const TRAP_LIFT := 0.36
const TRAP_BASE := 0.335
const TRAP_SETTLE_TIME := 0.12
## A bomb glows red for this long before it blows.
const BLAST_WARNING := 0.3
## A fireball bounces along in hops this long and this high above its resting height, which puts it on the road.
## Only the ball hops. Its shot, shadow and hits stay where they were.
const FIREBALL_HOP_TIME := 0.35
const FIREBALL_HOP_HEIGHT := 0.7
const FIREBALL_REST := 0.3
## Flame puffs trail a fireball this far apart. Each one follows the ball's hops as late as the shot takes to
## cover its distance.
const FLAME_PUFFS := 6
const FLAME_SPACING := 0.24
const FLAME_SHADER := preload("res://racing/item_flame.gdshader")
## A thrown disc turns this many times a second inside its spin blur.
const DISC_SPIN := 12.0
const SPIN_SHADER := preload("res://racing/item_spin.gdshader")
## Ribbons trace at most this many points of a projectile's recent path.
const RIBBON_POINTS := 32
const TRAIL_SHADER := preload("res://racing/item_trail.gdshader")
## A lightning bolt's ribbons, and how long a strike lasts.
const BOLT_SHADER := preload("res://racing/item_bolt.gdshader")
const BOLT_TIME := 0.35
const IMPACT_TINTS := [
	Color("#ffac63"), Color("#82db9f"), Color("#ff8575"), Color("#85bdff"),
	Color("#ffdc72"), Color("#ffd27d"), Color("#8af3e2"), Color("#c5a8ff"),
]
## The two colours of each item's shards, by kind, then the colours of an unknown hit.
const SHARD_TINTS := [
	[Color("#ff8a2a"), Color("#ffd23f")], [Color("#27b343"), Color("#f4ecd8")],
	[Color("#e02b25"), Color("#f4ecd8")], [Color("#2c5fe0"), Color("#f4ecd8")],
	[Color("#ffd52e"), Color("#7a4a1c")], [Color("#2a2a30"), Color("#ff8a2a")],
	[Color("#3fd6c0"), Color("#ffffff")], [Color("#2c6fe0"), Color("#ffffff")],
	[Color("#ffc94a"), Color("#ffffff")],
]

class Driver:
	var radius := KART_RADIUS
	var slot: int
	var from: Vector3
	var to: Vector3
	var progress: float
	var trail_from := PackedVector3Array()
	var trail_to := PackedVector3Array()
	var trail_radius := 0.0
	var trail_role := ItemCatalog.Role.NONE

class Effect:
	var id: int
	var kind: int
	var owner_slot: int
	var at: Vector3
	var direction: Vector3
	var age := 0.0
	var bounces := 2
	var surface_offset := 0.0
	var target_slot := -1
	var target_point := Vector3.ZERO
	var landing_point := Vector3.INF
	var launch_point := Vector3.ZERO
	var victims: Dictionary[int, bool] = {}

class Strike:
	var effect: Effect
	var slot: int
	var time: float
	var point: Vector3
	var trail := false
	var carried_by := -1
	var charge := -1

class Detonation:
	var effect: Effect
	var point: Vector3

	func _init(source: Effect, at: Vector3) -> void:
		effect = source
		point = at

class EffectVisual extends Node3D:
	var kind: int
	var owner_slot := -1
	var target_slot := -1
	var body: Node3D
	var accent: Node3D
	var wake: Node3D
	var warning: Node3D
	var footprint: Node3D
	var trim: Node3D
	var shadow: VisualInstance3D
	var shadow_size := Vector3.ONE
	var flame: Node3D
	var light: OmniLight3D
	var ribbon: MeshInstance3D
	var ribbon_anchor: Vector3
	var ribbon_time: float
	var ribbon_points := PackedVector3Array()
	var ribbon_ages := PackedFloat32Array()
	var target_position: Vector3
	var target_yaw: float
	var target_age: float
	var age: float
	var warning_active := false

class ImpactFlash:
	var point: Vector3
	var tint: Color
	var shards: Array
	var age := 0.0
	var phase: float
	var reach: float
	## Shown for a guest's stagger before the cue that names the hit.
	var stagger := false

var _presentation_only: bool
var _next_id := 1
var _effects: Array[Effect] = []
# A rival must separate from the trailing stack before it can spend another charge.
var _trail_contacts: Dictionary[Vector2i, bool] = {}
var _route := PackedVector3Array()
var _has_grade := false
var _walls: Array[PackedVector2Array] = []
var _warned_slots: Dictionary[int, int] = {}
var _visuals: Dictionary[int, EffectVisual] = {}
var _visual_pool: Dictionary[int, Array] = {}
var _impacts: Array[ImpactFlash] = []
var _shatters: Array[ImpactFlash] = []
var _impact_mesh: MultiMesh
var _flash_mesh: MultiMesh
var _shard_mesh: MultiMesh
var _lightning: Node3D
var _explosions: Node3D
var _last_presentation_rows := PackedVector4Array()
var _retired_visuals: Array[int] = []
static var _effect_materials: Dictionary[StringName, Material] = {}
static var _puff_quad: QuadMesh
static var _blur_plane: PlaneMesh


func _init(presentation_only: bool = false) -> void:
	_presentation_only = presentation_only


func _ready() -> void:
	set_process(false)


## Supply the closed, world-space course samples and rail widths. Call
## between races. An empty route enables
## open-field use, where a ricochet shot flies straight.
func configure_route(route: PackedVector3Array, rail_half_width: float = 4.75,
		widths := PackedFloat32Array()) -> void:
	if _presentation_only:
		return
	_route = route.duplicate()
	_walls.clear()
	_has_grade = false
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
		_has_grade = _has_grade or absf(point.y - _route[0].y) > 0.01
		var incoming := _planar(point - _route[posmod(i - 1, _route.size())]).normalized()
		var outgoing := _planar(_route[(i + 1) % _route.size()] - point).normalized()
		# Match the miter used for the visible course rail.
		var side := (incoming + outgoing).normalized().cross(Vector3.UP)
		var width := widths[i] if widths.size() >= _route.size() else rail_half_width
		var offset := side * width / maxf(side.dot(outgoing.cross(Vector3.UP)), 0.72)
		left.append(_xz(point + offset))
		right.append(_xz(point - offset))
	_walls.assign([left, right])


## Launch at road height in world coordinates. The caller chooses the release
## point, such as ahead of the bumper for a shot or behind it for a trap.
## Returns a positive ID on success or 0 if the effect could not be spawned.
func spawn(kind: int, owner_slot: int, at: Vector3, forward: Vector3 = Vector3.FORWARD) -> int:
	if not _can_spawn(owner_slot, at) or not _valid_kind(kind) or _effects.size() >= MAX_EFFECTS:
		return 0
	var direction := Vector3(forward.x, 0.0, forward.z)
	var moving := kind < Kind.LEADER_SEEKER or kind == Kind.RETURN_DISC
	if moving and (not _valid_point(direction) or direction.length_squared() < AIM_EPSILON):
		return 0
	return _spawn(kind, owner_slot, at, direction.normalized() if moving else Vector3.FORWARD, moving)


func spawn_sweep(owner_slot: int, at: Vector3) -> int:
	if not _can_spawn(owner_slot, at):
		return 0
	# Clearing hazards first lets the sweep use the space it opens.
	clear_hazards(at, SWEEP_RADIUS, -1)
	if _effects.size() >= MAX_EFFECTS:
		return 0
	return _spawn(Kind.RADIUS_SWEEP, owner_slot, at, Vector3.FORWARD, false)


func lob_trap(owner_slot: int, launch: Vector3, landing: Vector3) -> int:
	if not _valid_point(landing):
		return 0
	var id := spawn(Kind.TRAP, owner_slot, launch)
	if id > 0:
		var effect := _effects.back() as Effect
		effect.launch_point = launch
		effect.landing_point = landing
	return id


func _can_spawn(owner_slot: int, at: Vector3) -> bool:
	return not _presentation_only and _valid_point(at) and owner_slot >= 0 \
		and owner_slot < MAX_SLOTS and _next_id <= MAX_ID


func _spawn(kind: int, owner_slot: int, at: Vector3, direction: Vector3, moving: bool) -> int:
	var effect := Effect.new()
	effect.id = _next_id
	effect.kind = kind
	effect.owner_slot = owner_slot
	effect.at = at
	if moving and _has_grade:
		effect.surface_offset = at.y - _course_height(at)
	effect.direction = direction
	_next_id += 1
	_effects.append(effect)
	if kind == Kind.RADIUS_SWEEP:
		detonated.emit(kind, owner_slot, at, 0)
	return effect.id


func clamp_release_point(from: Vector3, to: Vector3) -> Vector3:
	var crossing := _wall_crossing(from, to)
	if crossing.x == 0.0 and crossing.y == 0.0:
		return to
	# Start just inside the rail so the next movement step sees the collision.
	return from.lerp(to, maxf(0.0, crossing.z - WALL_NUDGE / from.distance_to(to)))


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
func advance(dt: float, slots: Array, previous_positions: PackedVector3Array = PackedVector3Array(),
		previous_headings: PackedFloat32Array = PackedFloat32Array()) -> void:
	if _presentation_only or not is_finite(dt) or dt <= 0.0:
		return
	var drivers: Array[Driver] = []
	for slot in mini(slots.size(), MAX_SLOTS):
		var kart: Variant = slots[slot]
		if not _active(kart):
			continue
		var driver := Driver.new()
		driver.radius *= kart.scale.x
		driver.slot = slot
		driver.to = kart.global_position
		if not _valid_point(driver.to):
			continue
		driver.from = previous_positions[slot] if slot < previous_positions.size() and _valid_point(previous_positions[slot]) else driver.to
		driver.progress = kart.progress
		if kart.has_method("trail_item_count"):
			var count: int = kart.trail_item_count()
			if count > 0:
				driver.trail_role = ItemCatalog.trailing_role(kart.item_name, kart.item_charges)
				var start_heading: float = previous_headings[slot] if slot < previous_headings.size() else kart.heading
				driver.trail_radius = ItemCatalog.TRAILING_RADIUS * kart.scale.x
				for index in count:
					var offset: Vector3 = ItemCatalog.trailing_offset(index, count) * kart.scale.x
					driver.trail_from.append(driver.from + offset.rotated(Vector3.UP, start_heading))
					driver.trail_to.append(driver.to + offset.rotated(Vector3.UP, kart.heading))
		drivers.append(driver)

	var strikes: Array[Strike] = []
	var touching := _collect_carried_contacts(drivers, dt, strikes)
	var spent_charges: Dictionary[Vector2i, bool] = {}
	var detonations: Array[Detonation] = []
	var survivors: Array[Effect] = []
	for effect in _effects:
		var limit := minf(dt, LIFETIMES[effect.kind] - effect.age)
		var survives: bool
		if effect.kind == Kind.RETURN_DISC:
			survives = _advance_disc(effect, drivers, limit, dt, strikes)
		elif effect.kind == Kind.LEADER_SEEKER:
			survives = _advance_leader_shot(effect, drivers, limit, dt, strikes, detonations)
		elif effect.kind < Kind.LEADER_SEEKER:
			survives = _advance_shot(effect, drivers, limit, dt, strikes)
		else:
			survives = _advance_area(effect, drivers, limit, dt, strikes, detonations)
		effect.age += limit
		if survives and effect.age < LIFETIMES[effect.kind] and _valid_point(effect.at):
			survivors.append(effect)
	_effects = survivors

	for burst in detonations:
		detonated.emit(burst.effect.kind, burst.effect.owner_slot, burst.point, burst.effect.id)
	strikes.sort_custom(_strike_before)
	var resolved: Dictionary[int, bool] = {}
	for strike in strikes:
		if not _active(slots[strike.slot]):
			continue
		if strike.carried_by >= 0:
			_resolve_carried_contact(strike, slots, spent_charges)
			continue
		var effect := strike.effect
		if resolved.has(effect.id):
			continue
		if strike.trail:
			if effect.victims.has(strike.slot):
				continue
			var charge := Vector2i(strike.slot, strike.charge)
			if spent_charges.has(charge):
				continue
			var role: int = slots[strike.slot].consume_trailed_item()
			if role != ItemCatalog.Role.NONE:
				spent_charges[charge] = true
				resolved[effect.id] = true
				_effects.erase(effect)
				blocked.emit(effect.id, effect.kind, effect.owner_slot, strike.slot, strike.point, role)
			continue
		if effect.kind == Kind.RETURN_DISC:
			if effect.victims.has(strike.slot):
				continue
			effect.victims[strike.slot] = true
		elif effect.kind < Kind.LEADER_SEEKER:
			resolved[effect.id] = true
		hit.emit(effect.id, effect.kind, effect.owner_slot, strike.slot, strike.point)
	for pair in _trail_contacts.keys():
		if not touching.has(pair):
			_trail_contacts.erase(pair)
	_sync_visuals(presentation_snapshot())


## Remove live effects and hide their visuals on race reset or course change.
func clear() -> void:
	_effects.clear()
	_trail_contacts.clear()
	_last_presentation_rows.clear()
	_retired_visuals.clear()
	if is_instance_valid(_explosions):
		for burst in _explosions.get_children():
			_explosions.remove_child(burst)
			burst.queue_free()
	if is_instance_valid(_lightning):
		for bolt in _lightning.get_children():
			bolt.hide()
			bolt.queue_free()
	_sync_visuals(PackedVector4Array())
	# After the visuals go, so the shells they drop leave no shatter behind.
	_impacts.clear()
	_shatters.clear()
	if _impact_mesh != null:
		_impact_mesh.visible_instance_count = 0
	if _flash_mesh != null:
		_flash_mesh.visible_instance_count = 0
		_shard_mesh.visible_instance_count = 0
	set_process(false)


func show_explosion(point: Vector3, kind: int, effect_id := 0) -> void:
	if not is_inside_tree() or not _valid_point(point) or not is_explosive(kind):
		return
	retire_effect_visual(effect_id)
	if _explosions == null:
		_explosions = Node3D.new()
		_explosions.name = "ItemExplosions"
		add_child(_explosions)
	if _explosions.get_child_count() >= MAX_EXPLOSIONS:
		var oldest := _explosions.get_child(0)
		_explosions.remove_child(oldest)
		oldest.queue_free()
	var burst: Node3D
	match kind:
		Kind.LEADER_SEEKER:
			burst = ItemExplosion.new(6.0, Color("#9ad8ff"), Color("#4f74ff"), Color("#a3abc0"))
		Kind.TIMED_BLAST:
			# The dome stops a little inside the blast radius, and its shockwave carries past it.
			burst = ItemExplosion.new(BLAST_RADIUS * 0.9, Color("#ffb43c"), Color("#f2541b"), Color("#6b6567"))
		Kind.RADIUS_SWEEP:
			burst = ItemExplosion.new(SWEEP_RADIUS, Color("#9dffe0"), Color("#72c7ff"), Color.TRANSPARENT,
				ItemExplosion.Style.HORN)
	if kind != Kind.RADIUS_SWEEP:
		burst.set_meta(&"map_explosion", kind)
	burst.position = _explosions.to_local(point)
	_explosions.add_child(burst)


func retire_effect_visual(effect_id: int) -> void:
	if not _presentation_only or effect_id <= 0 or _retired_visuals.has(effect_id):
		return
	# Reliable cues can arrive ahead of the snapshot that drops the projectile.
	_retired_visuals.append(effect_id)
	if _retired_visuals.size() > MAX_EFFECTS * 2:
		_retired_visuals.pop_front()
	_sync_visuals(_last_presentation_rows)


static func is_explosive(kind: int) -> bool:
	return kind in [Kind.LEADER_SEEKER, Kind.TIMED_BLAST, Kind.RADIUS_SWEEP]


static func is_blockable_projectile(kind: int) -> bool:
	return kind in [Kind.STRAIGHT, Kind.RICOCHET, Kind.FORWARD_SEEKER, Kind.RETURN_DISC]


## Cosmetic only. Call after the race authority resolves the hit or block.
func show_impact(point: Vector3, kind: int = -1, blocked: bool = false) -> void:
	if not _valid_point(point) or not is_inside_tree():
		return
	if _impacts.size() >= MAX_IMPACTS:
		_impacts.pop_front()
	var flash := ImpactFlash.new()
	flash.point = point + Vector3.UP * 0.62
	flash.tint = IMPACT_TINTS[kind] if _valid_kind(kind) else Color("#ffd27d")
	flash.shards = SHARD_TINTS[kind if _valid_kind(kind) else -1]
	if blocked:
		flash.tint = Color("#a6f6e9")
	flash.phase = fposmod(point.x * 1.73 + point.z * 0.81, TAU)
	flash.reach = 1.3 if blocked else 2.0
	# A guest can drop the shot from its snapshot just before the hit arrives; the hit replaces that break-up.
	for i in range(_shatters.size() - 1, -1, -1):
		if _shatters[i].age < 0.25 and _shatters[i].point.distance_squared_to(flash.point) < 9.0:
			_shatters.remove_at(i)
	# Its stagger can also show the hit first; the cue's burst takes that one's place.
	for i in range(_impacts.size() - 1, -1, -1):
		if _impacts[i].stagger and _impacts[i].age < CUE_MATCH_TIME \
				and _impacts[i].point.distance_squared_to(flash.point) < 9.0:
			_impacts.remove_at(i)
	_impacts.append(flash)
	ImpactStars.burst(self, flash.point, blocked)
	_build_impact_batches(true)
	_update_impacts(0.0)
	set_process(true)


## A guest sees a kart start to stagger in a snapshot. The host's impact cue for the same hit comes on another
## channel a moment before or after it, so this shows a plain burst only where no cue has shown one.
func show_stagger(point: Vector3) -> void:
	if not _valid_point(point) or not is_inside_tree():
		return
	var at := point + Vector3.UP * 0.62
	for flash in _impacts:
		if flash.age < CUE_MATCH_TIME and flash.point.distance_squared_to(at) < 9.0:
			return
	show_impact(point)
	_impacts.back().stagger = true


## A shell or fireball that leaves the field without a hit breaks up where it stopped.
func _shatter(visual: EffectVisual) -> void:
	if not is_inside_tree():
		return
	var point := visual.global_position
	for flash in _impacts:
		# A hit or block already burst it.
		if flash.age < 0.2 and flash.point.distance_squared_to(point) < 9.0:
			return
	if _shatters.size() >= MAX_IMPACTS:
		_shatters.pop_front()
	var shatter := ImpactFlash.new()
	var fireball := visual.kind == Kind.STRAIGHT
	shatter.point = point + Vector3.UP * (visual.body.position.y if fireball else 0.4)
	shatter.tint = Color("#ffb45a") if fireball else Color("#dcd6cc")
	# A fireball only puffs out.
	shatter.shards = [] if fireball else SHARD_TINTS[visual.kind]
	shatter.phase = fposmod(point.x * 1.31 + point.z * 0.57, TAU)
	shatter.reach = 0.8 if fireball else 1.1
	_shatters.append(shatter)
	_build_impact_batches(false)
	_update_impacts(0.0)
	set_process(true)


## A bolt strikes from high above: a jagged ribbon with three forks, white-hot inside a broad yellow glow, under a
## flash of warm light over the road around the kart. It crackles and is gone within BOLT_TIME.
func show_lightning(point: Vector3) -> void:
	if not _valid_point(point) or not is_inside_tree():
		return
	if not is_instance_valid(_lightning):
		_lightning = Node3D.new()
		_lightning.name = "LightningStrikes"
		add_child(_lightning)
	var strike := Node3D.new()
	_lightning.add_child(strike)
	strike.global_position = point
	var twist := fposmod(point.x * 2.9 + point.z * 1.7, TAU)
	# The path climbs in ever longer steps to about 31 m, so even a distant strike comes from off the screen.
	var path := PackedVector3Array([Vector3.UP * 0.45])
	for i in range(1, 13):
		var angle := twist + i * 2.4
		var swing := 0.48 + i * 0.1
		path.append(Vector3(cos(angle) * swing, i * 1.4 + i * i * 0.1, sin(angle) * swing))
	var mesh := ImmediateMesh.new()
	_bolt_strip(mesh, _jag(path, twist, 0.2), 1.0, 1.0, 1.0)
	for i: int in [3, 6, 9]:
		var angle := twist + i * 2.4
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var reach := 0.7 + i * 0.1
		var fork := PackedVector3Array([path[i], path[i] + (out * 0.8 + Vector3.DOWN * 0.5) * reach,
			path[i] + (out * 1.7 + Vector3.DOWN * 1.5) * reach])
		_bolt_strip(mesh, _jag(fork, twist + i, 0.12), 0.5, 0.15, 0.85)
	var bolt := MeshInstance3D.new()
	bolt.name = "Bolt"
	bolt.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = BOLT_SHADER
	bolt.material_override = material
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The ribbons widen out from their paths to face the camera.
	bolt.extra_cull_margin = 1.0
	strike.add_child(bolt)
	var glow := OmniLight3D.new()
	glow.position.y = 1.7
	glow.light_color = Color("#fff0c2")
	glow.light_energy = 8.0
	glow.omni_range = 12.0
	strike.add_child(glow)
	var flash := strike.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	flash.tween_property(glow, "light_energy", 0.0, BOLT_TIME)
	# A new ShaderMaterial has no shader_parameter/ properties to tween until one is set, so step it directly.
	flash.parallel().tween_method(func(life: float) -> void: material.set_shader_parameter("life", life),
			1.0, 0.0, BOLT_TIME)
	flash.tween_callback(strike.queue_free)
	# The plain burst's gold and white shards match the bolt.
	show_impact(point)


## Breaks each step of a bolt's path into three with small kinks, the same ones for the same twist.
static func _jag(path: PackedVector3Array, twist: float, kink: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in path.size() - 1:
		points.append(path[i])
		# Longer steps kink further, so the bolt looks as jagged high up as it does near the kart.
		var reach := kink * path[i].distance_to(path[i + 1]) / 1.4
		for k in range(1, 3):
			var phase := twist * 3.7 + i * 2.3 + k * 1.9
			points.append(path[i].lerp(path[i + 1], k / 3.0)
				+ Vector3(sin(phase), cos(phase * 1.3) * 0.4, cos(phase)) * reach)
	points.append(path[path.size() - 1])
	return points


## One ribbon of a bolt for item_bolt.gdshader, `size` metres wide at its root narrowing to `tip` at its end. The
## path's own corners, every third point after _jag, stay put as the bolt crackles and only the kinks between them
## jump, so forks stay joined to the bolt and the bolt to the kart.
static func _bolt_strip(mesh: ImmediateMesh, points: PackedVector3Array, size: float, tip: float,
		shine: float) -> void:
	var count := points.size()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in count:
		var along := (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var u := float(i) / float(count - 1)
		for edge in 2:
			mesh.surface_set_color(Color(lerpf(size, tip, u), shine, 0.0 if i % 3 == 0 else 1.0))
			mesh.surface_set_normal(along)
			mesh.surface_set_uv(Vector2(u, float(edge)))
			mesh.surface_add_vertex(points[i])
	mesh.surface_end()


func clear_hazards(at: Vector3, radius: float, sweep_id: int) -> void:
	if _presentation_only:
		return
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		# The warning is a reticle, not a projectile the horn can hit.
		if effect.kind == Kind.LEADER_SEEKER and effect.age < LEADER_WARNING:
			continue
		var offset := effect.at - at
		if effect.kind != Kind.LEADER_SEEKER:
			offset.y = 0.0
		if effect.id != sweep_id and offset.length_squared() <= radius * radius:
			_effects.remove_at(i)


## A Mushroom released during the final approach can evade a locked shell.
## Call before advancing the field so a release on the impact tick can count.
func dodge_leader_shell(slot: int, dt: float = 0.0) -> bool:
	if _presentation_only:
		return false
	var dodged := false
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		if effect.kind == Kind.LEADER_SEEKER and effect.target_slot == slot \
				and effect.age + dt >= LEADER_IMPACT_TIME - LEADER_DODGE_WINDOW:
			_effects.remove_at(i)
			detonated.emit(effect.kind, effect.owner_slot, effect.target_point, effect.id)
			dodged = true
	return dodged


## Complete visual state, ordered by ID. Each effect takes two Vector4s:
## (world x, y, z, id), (kind, yaw radians, normalized age, slot data).
## Green and red shells encode both the owner and optional target in the last component.
## A leader seeker row follows the locked leader, then descends onto the kart.
## The effect appears after a target is selected in advance(). The same
## ID identifies an effect from its first row through expiry.
func presentation_snapshot() -> PackedVector4Array:
	var rows := PackedVector4Array()
	for effect in _effects:
		if effect.kind == Kind.LEADER_SEEKER and effect.target_slot < 0:
			continue
		var warning := effect.kind == Kind.LEADER_SEEKER and effect.age < LEADER_WARNING
		var point := effect.target_point if warning else effect.at
		rows.append(Vector4(point.x, point.y, point.z, effect.id))
		var slots := effect.target_slot
		if effect.kind == Kind.RICOCHET or effect.kind == Kind.FORWARD_SEEKER:
			slots = -2 - effect.owner_slot * SHELL_SLOT_STRIDE - (effect.target_slot + 1)
		rows.append(Vector4(effect.kind, atan2(effect.direction.x, effect.direction.z),
			effect.age / LIFETIMES[effect.kind], slots))
	return rows


## Validate before changing any guest visuals. The caller handles race IDs and
## stale packet ordering with the enclosing LAN snapshot sequence.
func apply_presentation_snapshot(rows: Variant) -> bool:
	if not _presentation_only or not validate_presentation_snapshot(rows):
		return false
	_last_presentation_rows = rows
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
		if state.w < -1.0:
			if (int(state.x) != Kind.RICOCHET and int(state.x) != Kind.FORWARD_SEEKER) \
					or state.w > -2.0 or state.w != floorf(state.w) or state.w < -1 - MAX_SLOTS * SHELL_SLOT_STRIDE:
				return false
			if int(state.x) == Kind.RICOCHET and posmod(-2 - int(state.w), SHELL_SLOT_STRIDE) != 0:
				return false
		elif state.w != -1.0:
			if int(state.x) != Kind.LEADER_SEEKER and int(state.x) != Kind.FORWARD_SEEKER:
				return false
			if state.w < 0.0 or state.w >= MAX_SLOTS or state.w != floorf(state.w):
				return false
		last_id = point.w
	return true


func _advance_leader_shot(effect: Effect, drivers: Array[Driver], limit: float, dt: float,
		strikes: Array[Strike], detonations: Array[Detonation]) -> bool:
	var target: Driver
	for driver in drivers:
		if effect.target_slot >= 0:
			if driver.slot == effect.target_slot:
				target = driver
				break
		elif driver.slot != effect.owner_slot and (target == null or driver.progress > target.progress):
			target = driver
	if target == null:
		return false
	effect.target_slot = target.slot
	effect.target_point = target.to
	var age := effect.age + limit
	if age >= LEADER_IMPACT_TIME:
		var strike := Strike.new()
		strike.effect = effect
		strike.slot = target.slot
		strike.time = limit
		strike.point = target.from.lerp(target.to, limit / dt)
		strikes.append(strike)
		detonations.append(Detonation.new(effect, strike.point))
		return false
	var descent := clampf((age - LEADER_WARNING) / LEADER_DESCENT, 0.0, 1.0)
	effect.at = target.to + Vector3.UP * lerpf(4.5, 0.0, descent * descent)
	return true


func _advance_shot(effect: Effect, drivers: Array[Driver], limit: float, dt: float, strikes: Array[Strike]) -> bool:
	var start := 0.0
	if effect.kind == Kind.FORWARD_SEEKER:
		var target: Driver
		var nearest := 29.0 * 29.0
		for driver in drivers:
			var offset := _planar(driver.to - effect.at)
			var distance := offset.length_squared()
			if driver.slot != effect.owner_slot and distance < nearest and effect.direction.dot(offset.normalized()) > 0.35:
				nearest = distance
				target = driver
		effect.target_slot = target.slot if target != null else -1
		if target != null:
			_steer(effect, target.to - effect.at, 3.4 * limit)

	var speed: float = SHOT_SPEEDS[effect.kind]
	while start < limit:
		var end := effect.at + effect.direction * speed * (limit - start)
		var wall := _wall_crossing(effect.at, end)
		var leg_end := lerpf(start, limit, wall.z)
		end = effect.at.lerp(end, wall.z)
		if _has_grade:
			end.y = _course_height(end) + effect.surface_offset
		var first: Strike
		var window := Vector2(start, leg_end)
		var radii := Vector2(SHOT_RADIUS, SHOT_RADIUS)
		for driver in drivers:
			if effect.kind != Kind.STRAIGHT and driver.slot == effect.owner_slot:
				continue
			_add_trail_contact(effect, driver, effect.at, end, window, dt, radii, strikes)
			var candidate := _contact(effect, driver, effect.at, end, window, dt, radii)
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


func _advance_area(effect: Effect, drivers: Array[Driver], limit: float, dt: float,
		strikes: Array[Strike], detonations: Array[Detonation]) -> bool:
	var start := 0.0
	var radii: Vector2
	match effect.kind:
		Kind.TRAP:
			var lobbed := effect.landing_point.is_finite()
			start = maxf(0.0, (TRAP_LOB_TIME if lobbed else TRAP_ARM_TIME) - effect.age)
			radii = Vector2(0.62, 0.62)
			if lobbed:
				var flight := clampf((effect.age + limit) / TRAP_LOB_TIME, 0.0, 1.0)
				effect.at = effect.launch_point.lerp(effect.landing_point, flight)
				effect.at.y += 4.0 * TRAP_LOB_HEIGHT * flight * (1.0 - flight)
		Kind.TIMED_BLAST:
			start = BLAST_FUSE - effect.age
			radii = Vector2(BLAST_RADIUS, BLAST_RADIUS)
		Kind.RADIUS_SWEEP:
			radii = Vector2(_sweep_radius(effect.age), _sweep_radius(effect.age + limit))
	if start > limit:
		return true
	if effect.kind == Kind.TIMED_BLAST:
		detonations.append(Detonation.new(effect, effect.at))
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
	return effect.kind != Kind.TIMED_BLAST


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
	if _has_grade:
		end.y = _course_height(end) + effect.surface_offset
	var caught := false
	if returning:
		var intercept := _contact(effect, owner, from, end, Vector2(0.0, limit), dt, Vector2(0.52, 0.52))
		if intercept != null:
			fraction = intercept.time / limit
			end = from.lerp(end, fraction)
			caught = true
	var window := Vector2(0.0, limit * fraction)
	var radii := Vector2(0.52, 0.52)
	for driver in drivers:
		if driver == owner or effect.victims.has(driver.slot):
			continue
		_add_trail_contact(effect, driver, from, end, window, dt, radii, strikes)
		var strike := _contact(effect, driver, from, end, window, dt, radii)
		if strike != null:
			strikes.append(strike)
	effect.at = end
	if not returning and fraction < 1.0:
		effect.age = OUTBOUND_TIME
	return not caught


func _course_height(point: Vector3) -> float:
	var at := _xz(point)
	var best := INF
	var height := point.y
	for i in _route.size():
		var a := _route[i]
		var b := _route[(i + 1) % _route.size()]
		var along := _xz(b - a)
		var relative := at - _xz(a)
		var ratio := clampf(relative.dot(along) / maxf(0.001, along.length_squared()), 0.0, 1.0)
		var distance := (relative - along * ratio).length_squared()
		if distance < best:
			best = distance
			height = lerpf(a.y, b.y, ratio)
	return height


static func _add_trail_contact(effect: Effect, driver: Driver, from: Vector3, to: Vector3, window: Vector2,
		dt: float, radii: Vector2, strikes: Array[Strike]) -> void:
	if driver.slot == effect.owner_slot or driver.trail_role == ItemCatalog.Role.BOOST:
		return
	for index in driver.trail_to.size():
		var candidate := _contact(effect, driver, from, to, window, dt, radii, index)
		if candidate != null:
			strikes.append(candidate)


static func _collect_carried_contacts(drivers: Array[Driver], dt: float,
		strikes: Array[Strike]) -> Dictionary[Vector2i, bool]:
	var touching: Dictionary[Vector2i, bool] = {}
	for holder in drivers:
		if holder.trail_role not in [ItemCatalog.Role.TRAP, ItemCatalog.Role.BOOST]:
			continue
		for rival in drivers:
			if rival == holder:
				continue
			var radius := rival.radius + holder.trail_radius
			for index in holder.trail_to.size():
				var offset := holder.trail_from[index] - rival.from
				var end := holder.trail_to[index] - rival.to
				if end.length_squared() <= radius * radius:
					touching[Vector2i(holder.slot, rival.slot)] = true
				var fraction := _first_overlap(offset, end - offset, radius, 0.0)
				if fraction <= 1.0:
					var strike := Strike.new()
					strike.carried_by = holder.slot
					strike.slot = rival.slot
					strike.charge = index
					strike.time = fraction * dt
					strike.point = rival.from.lerp(rival.to, fraction)
					strikes.append(strike)
	return touching


func _resolve_carried_contact(strike: Strike, slots: Array, spent_charges: Dictionary[Vector2i, bool]) -> void:
	var pair := Vector2i(strike.carried_by, strike.slot)
	var charge := Vector2i(strike.carried_by, strike.charge)
	if _trail_contacts.has(pair) or spent_charges.has(charge) or not _active(slots[strike.carried_by]):
		return
	var role: int = slots[strike.carried_by].consume_trailed_item()
	if role == ItemCatalog.Role.NONE:
		return
	_trail_contacts[pair] = true
	spent_charges[charge] = true
	if role == ItemCatalog.Role.TRAP:
		hit.emit(0, Kind.TRAP, strike.carried_by, strike.slot, strike.point)
	elif role == ItemCatalog.Role.BOOST:
		mushroom_contact.emit(strike.slot, strike.point)


static func _contact(effect: Effect, driver: Driver, from: Vector3, to: Vector3, window: Vector2, dt: float,
		radii: Vector2, trail_index := -1) -> Strike:
	var start := window.x
	if driver.slot == effect.owner_slot:
		start = maxf(start, OWNER_GRACE - effect.age)
	if start > window.y:
		return null
	var skip := (start - window.x) / (window.y - window.x) if window.y > window.x else 0.0
	var from_clipped := from.lerp(to, skip)
	var trail := trail_index >= 0
	var target_from := driver.trail_from[trail_index] if trail else driver.from
	var target_to := driver.trail_to[trail_index] if trail else driver.to
	var driver_start := target_from.lerp(target_to, start / dt)
	var driver_end := target_from.lerp(target_to, window.y / dt)
	var relative := from_clipped - driver_start
	var movement := (to - driver_end) - relative
	var radius := lerpf(radii.x, radii.y, skip) + (driver.trail_radius if trail else driver.radius)
	var growth := (radii.y - radii.x) * (1.0 - skip)
	var fraction := _first_overlap(relative, movement, radius, growth)
	if fraction > 1.0:
		return null
	var strike := Strike.new()
	strike.effect = effect
	strike.slot = driver.slot
	strike.time = lerpf(start, window.y, fraction)
	strike.point = driver_start.lerp(driver_end, fraction)
	strike.trail = trail
	strike.charge = trail_index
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


static func _steer(effect: Effect, aim: Vector3, max_turn: float) -> void:
	var planar := _planar(aim)
	if planar.length_squared() > AIM_EPSILON:
		var turn := effect.direction.signed_angle_to(planar, Vector3.UP)
		effect.direction = effect.direction.rotated(Vector3.UP, clampf(turn, -max_turn, max_turn))


static func _strike_before(a: Strike, b: Strike) -> bool:
	if a.time != b.time:
		return a.time < b.time
	if a.carried_by != b.carried_by:
		return a.carried_by < b.carried_by
	if a.carried_by >= 0:
		return a.slot < b.slot if a.slot != b.slot else a.charge < b.charge
	if a.effect.id != b.effect.id:
		return a.effect.id < b.effect.id
	if a.trail != b.trail:
		return a.trail
	return a.slot < b.slot if a.slot != b.slot else a.charge < b.charge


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


func blue_shell_positions() -> PackedVector3Array:
	var points := PackedVector3Array()
	for visual: EffectVisual in _visuals.values():
		if visual.kind == Kind.LEADER_SEEKER:
			points.append(visual.global_position)
	return points


func minimap_items() -> PackedVector4Array:
	var markers := PackedVector4Array()
	for visual: EffectVisual in _visuals.values():
		var point := visual.global_position
		markers.append(Vector4(point.x, point.y, point.z, MAP_ROLES[visual.kind]))
	return markers


func minimap_blasts() -> PackedVector4Array:
	var markers := PackedVector4Array()
	if is_instance_valid(_explosions):
		for burst: Node3D in _explosions.get_children():
			if not burst.is_queued_for_deletion() and burst.has_meta(&"map_explosion"):
				var point := burst.global_position
				markers.append(Vector4(point.x, point.y, point.z, int(burst.get_meta(&"map_explosion"))))
	return markers


func shell_warning(slot: int, position: Vector3, velocity: Vector3) -> int:
	if warning_kind(slot) == Kind.LEADER_SEEKER:
		return Kind.LEADER_SEEKER
	var incoming := -1
	var soonest := INF
	for visual: EffectVisual in _visuals.values():
		if visual.kind != Kind.RICOCHET and visual.kind != Kind.FORWARD_SEEKER:
			continue
		var offset := visual.target_position - position
		if visual.owner_slot == slot or absf(offset.y) > WARNING_HEIGHT:
			continue
		var red := visual.kind == Kind.FORWARD_SEEKER
		var reach := RED_WARNING_RANGE if red else GREEN_WARNING_RANGE
		var horizon := minf(RED_WARNING_TIME if red else GREEN_WARNING_TIME,
			float(LIFETIMES[visual.kind]) - visual.target_age)
		offset.y = 0.0
		if horizon <= 0.0 or offset.length_squared() > reach * reach:
			continue
		var heading := Vector3(sin(visual.target_yaw), 0.0, cos(visual.target_yaw))
		var relative := heading * float(SHOT_SPEEDS[visual.kind]) - _planar(velocity)
		if offset.dot(relative) >= 0.0:
			continue
		var time := INF
		if red and visual.target_slot == slot and heading.dot(offset) < 0.0:
			# A locked red shell steers into the driver instead of following its current ray.
			var closing := -relative.dot(offset.normalized())
			if closing > 0.0:
				time = maxf(0.0, offset.length() - WARNING_RADIUS) / closing
		else:
			time = horizon * _first_overlap(offset, relative * horizon, WARNING_RADIUS, 0.0)
		if time <= horizon and (time < soonest or (is_equal_approx(time, soonest) and visual.kind > incoming)):
			soonest = time
			incoming = visual.kind
	return incoming


func warning_kind(slot: int) -> int:
	return _warned_slots.get(slot, -1)


func _sync_visuals(rows: PackedVector4Array) -> void:
	if rows.is_empty() and _visuals.is_empty():
		return
	_warned_slots.clear()
	var incoming: Dictionary[int, int] = {}
	for i in range(0, rows.size(), SNAPSHOT_STRIDE):
		var id := int(rows[i].w)
		if not _retired_visuals.has(id):
			incoming[id] = int(rows[i + 1].x)
	for id in _visuals.keys():
		var visual := _visuals[id]
		if not incoming.has(id) or incoming[id] != visual.kind:
			# A shot that leaves without a hit, block or blast breaks up where it stopped.
			if visual.visible and visual.kind in [Kind.STRAIGHT, Kind.RICOCHET, Kind.FORWARD_SEEKER] \
					and not _retired_visuals.has(id):
				_shatter(visual)
			var pool: Array = _visual_pool.get(visual.kind, [])
			visual.hide()
			if pool.size() < 2:
				pool.append(visual)
				_visual_pool[visual.kind] = pool
			else:
				remove_child(visual)
				visual.queue_free()
			_visuals.erase(id)

	for i in range(0, rows.size(), SNAPSHOT_STRIDE):
		var point := rows[i]
		var state := rows[i + 1]
		var id := int(point.w)
		if not incoming.has(id):
			continue
		var kind := int(state.x)
		var visual: EffectVisual = _visuals.get(id)
		if visual == null:
			var pool: Array = _visual_pool.get(kind, [])
			visual = _build_visual(kind) if pool.is_empty() else pool.pop_back()
			if visual.get_parent() == null:
				add_child(visual)
			_visuals[id] = visual
		var target_slot := int(state.w)
		visual.owner_slot = -1
		if target_slot <= -2:
			var packed_slots := -2 - target_slot
			visual.owner_slot = floori(float(packed_slots) / SHELL_SLOT_STRIDE)
			target_slot = posmod(packed_slots, SHELL_SLOT_STRIDE) - 1
		visual.target_slot = target_slot
		if target_slot >= 0:
			# The leader seeker takes priority when both seeker types are inbound.
			_warned_slots[target_slot] = maxi(kind, warning_kind(target_slot))
		visual.target_position = Vector3(point.x, point.y, point.z)
		visual.target_yaw = state.y
		visual.target_age = state.z * LIFETIMES[kind]
		# Allow for float32 rounding of the age in the presentation row.
		var warning_active := kind == Kind.LEADER_SEEKER and target_slot >= 0 \
			and visual.target_age < LEADER_WARNING - 0.000001
		# Start the descent overhead without interpolating from the reticle.
		var snap := not visual.visible or warning_active != visual.warning_active
		if snap or visual.global_position.distance_squared_to(visual.target_position) > 100.0:
			visual.global_position = visual.target_position
			visual.rotation.y = visual.target_yaw
			visual.age = visual.target_age
			if visual.ribbon != null:
				_reset_ribbon(visual)
		visual.warning_active = warning_active
		if visual.warning != null:
			visual.warning.visible = warning_active
			visual.body.visible = not warning_active
		_animate_visual(visual)
		visual.show()
	set_process(not _visuals.is_empty() or not _impacts.is_empty() or not _shatters.is_empty())


func _process(delta: float) -> void:
	var blend := 1.0 - exp(-VISUAL_FOLLOW_RATE * delta)
	for id in _visuals:
		var visual := _visuals[id]
		visual.global_position = visual.global_position.lerp(visual.target_position, blend)
		visual.rotation.y = lerp_angle(visual.rotation.y, visual.target_yaw, blend)
		visual.age = move_toward(visual.age, visual.target_age, delta * 1.4)
		_animate_visual(visual)
		if visual.ribbon != null:
			_trace_ribbon(visual, delta)
	_update_impacts(delta)
	if _visuals.is_empty() and _impacts.is_empty() and _shatters.is_empty():
		set_process(false)


func _animate_visual(visual: EffectVisual) -> void:
	var age := visual.age
	var body := visual.body
	if visual.wake != null:
		var stretch := smoothstep(0.0, 0.10, age)
		visual.wake.scale = Vector3(1.0, 1.0, 0.45 + 0.55 * stretch)
		for i in visual.wake.get_child_count():
			var fleck := visual.wake.get_child(i) as Node3D
			var blink := sin(age * 40.0 - float(i) * 1.8)
			fleck.position.x = blink * float(i + 1) * 0.033
			fleck.scale = Vector3.ONE * (0.85 + blink * 0.15)
	match visual.kind:
		Kind.STRAIGHT:
			var hop := _fireball_hop(age)
			body.position.y = FIREBALL_REST + hop
			body.rotation.z = age * TAU * 2.4
			var flicker := sin(age * TAU * 8.0) * 0.13
			body.scale = Vector3(1.0 - flicker * 0.6, 1.0 - flicker * 0.6, 1.0 + flicker)
			visual.light.position.y = body.position.y
			visual.light.light_energy = 1.5 + 0.25 * sin(age * TAU * 11.0) + 0.15 * sin(age * TAU * 17.0)
			# The shadow stays on the road and shrinks as the ball rises.
			var spread := lerpf(1.0, 0.7, hop / FIREBALL_HOP_HEIGHT)
			visual.shadow.scale = visual.shadow_size * Vector3(spread, 1.0, spread)
			# The trail opens out behind the hand.
			var stretch := smoothstep(0.0, 0.12, age)
			for i in visual.flame.get_child_count():
				var puff := visual.flame.get_child(i) as Node3D
				var behind := (float(i) + 0.6) * FLAME_SPACING
				var earlier := maxf(age - behind / SHOT_SPEEDS[Kind.STRAIGHT], 0.0)
				puff.position = Vector3(sin(age * 31.0 + float(i) * 1.7) * 0.03 * float(i + 1),
					FIREBALL_REST + _fireball_hop(earlier), -0.1 - behind * stretch)
		Kind.RICOCHET:
			body.rotation.y = age * TAU * 7.0
			body.position.y = sin(age * TAU * 5.0) * 0.055
		Kind.FORWARD_SEEKER:
			body.rotation.z = sin(age * TAU * 4.5) * 0.24
			body.position.y = 0.07 + sin(age * TAU * 4.0) * 0.08
		Kind.LEADER_SEEKER:
			if visual.warning_active:
				var tension := clampf(age / LEADER_WARNING, 0.0, 1.0)
				visual.warning.rotation.y = age * 2.4
				visual.warning.scale = Vector3.ONE * (1.0 + 0.1 * sin(tension * tension * TAU * 4.0))
			else:
				body.rotation.z = sin(age * TAU * 3.0) * 0.23
				body.rotation.y = maxf(age - LEADER_WARNING, 0.0) * TAU * 2.0
		Kind.TRAP:
			# Clients cannot tell a drop from a toss, so the shadow waits out the longer lob.
			var landing := clampf(age / TRAP_LOB_TIME, 0.0, 1.0)
			visual.shadow.visible = landing >= 1.0
			var bounce := sin(PI * landing)
			visual.accent.rotation.z = sin(age * 6.0) * 0.24 * bounce
			visual.accent.rotation.y = landing * PI * 0.66
			# The peel lands with a squash and settles flat on its base.
			var settle := 1.0
			if landing >= 1.0:
				settle = 1.0 - pow(1.0 - clampf((age - TRAP_LOB_TIME) / TRAP_SETTLE_TIME, 0.0, 1.0), 2.0)
			var squash := lerpf(0.8, 1.0, settle)
			var spread := TRAP_SIZE * (1.5 - 0.5 * squash)
			visual.accent.scale = Vector3(spread, TRAP_SIZE * squash, spread)
			visual.accent.position.y = TRAP_LIFT - TRAP_BASE * (1.0 - squash) + 0.25 * bounce
		Kind.TIMED_BLAST:
			visual.footprint.scale = Vector3(BLAST_RADIUS, 0.38, BLAST_RADIUS)
			var tension := clampf(age / BLAST_FUSE, 0.0, 1.0)
			var flash := 0.5 + 0.5 * sin(tension * tension * TAU * 7.0)
			body.scale = Vector3.ONE * (1.0 + flash * tension * 0.13)
			body.rotation.z = sin(age * 19.0) * tension * 0.18
			# The blast radius stays a faint guide until the fuse runs low.
			var ring := visual.trim as MeshInstance3D
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.12 + 0.38 * tension * tension * flash
			# The bomb glows red, pulsing faster, for the last moments of the fuse.
			var heat := clampf((age - BLAST_FUSE + BLAST_WARNING) / BLAST_WARNING, 0.0, 1.0)
			var glow := visual.accent as MeshInstance3D
			glow.visible = heat > 0.0
			(glow.material_override as ShaderMaterial).set_shader_parameter(&"strength",
				heat * (0.6 + 0.4 * sin(age * TAU * 12.0)))
		Kind.RADIUS_SWEEP:
			var radius := _sweep_radius(age)
			body.scale = Vector3(radius, 0.7, radius)
			visual.trim.rotation.y = age * TAU * 1.05
			var echo := lerpf(0.24, 1.0, age / LIFETIMES[Kind.RADIUS_SWEEP])
			visual.accent.scale = Vector3(echo, 0.6, echo)
		Kind.RETURN_DISC:
			# The disc turns in its own tilted plane. The blur keeps the tilt but not the turn, so it never strobes.
			var spin := age * TAU * DISC_SPIN
			var wobble := sin(age * TAU * 3.0)
			body.basis = Basis.from_euler(Vector3(0.26 + wobble * 0.10, 0.0, wobble * 0.24)) * Basis(Vector3.UP, spin)
			visual.accent.rotation.y = -spin


## The height of a fireball's hop above its resting height. It leaves the hand at the top of a hop.
static func _fireball_hop(age: float) -> float:
	var along := fposmod(age / FIREBALL_HOP_TIME + 0.5, 1.0)
	return FIREBALL_HOP_HEIGHT * 4.0 * along * (1.0 - along)


## Adds the projectile's position this frame to its ribbon and drops the points that have aged out.
func _trace_ribbon(visual: EffectVisual, delta: float) -> void:
	if not visual.body.visible:
		_reset_ribbon(visual)
		return
	var points := visual.ribbon_points
	var ages := visual.ribbon_ages
	for i in ages.size():
		ages[i] += delta
	var head := visual.global_transform * visual.ribbon_anchor
	if points.is_empty() or points[0].distance_squared_to(head) > 0.0004:
		points.insert(0, head)
		ages.insert(0, 0.0)
	else:
		points[0] = head
		ages[0] = 0.0
	# One point past the end lets the faded tail slide out instead of popping.
	var count := mini(points.size(), RIBBON_POINTS)
	while count > 2 and ages[count - 2] >= visual.ribbon_time:
		count -= 1
	points.resize(count)
	ages.resize(count)
	visual.ribbon_points = points
	visual.ribbon_ages = ages
	var mesh := visual.ribbon.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if count < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var along := Vector3.ZERO
	for i in count:
		# Each point faces along the step it came from. A disc doubles back on itself where it turns for
		# home, so the direction keeps its sense there and the ribbon folds over instead of twisting.
		var step: Vector3 = points[i - 1] - points[i] if i > 0 else points[0] - points[1]
		if step.length_squared() > 0.000001:
			var facing := step.normalized()
			along = -facing if facing.dot(along) < 0.0 else facing
		var fade := minf(ages[i] / visual.ribbon_time, 1.0)
		for edge in 2:
			mesh.surface_set_normal(along)
			mesh.surface_set_uv(Vector2(fade, float(edge)))
			mesh.surface_add_vertex(points[i])
	mesh.surface_end()


static func _reset_ribbon(visual: EffectVisual) -> void:
	visual.ribbon_points = PackedVector3Array()
	visual.ribbon_ages = PackedFloat32Array()
	(visual.ribbon.mesh as ImmediateMesh).clear_surfaces()


## Hits and break-ups share the sprite and shard batches. Only a hit throws spark streaks.
func _build_impact_batches(sparks: bool) -> void:
	if _flash_mesh == null:
		# Star bursts and dust puffs turn to face the camera.
		var sprite := QuadMesh.new()
		sprite.size = Vector2(2.0, 2.0)
		var sprite_material := ShaderMaterial.new()
		sprite_material.shader = IMPACT_SHADER
		sprite.material = sprite_material
		_flash_mesh = _impact_batch("ImpactFlashes", sprite, MAX_IMPACTS * 2, true)
		# The broken item's shards are lit like the item.
		var shard := PrismMesh.new()
		shard.size = Vector3(0.32, 0.27, 0.08)
		var shard_material := StandardMaterial3D.new()
		shard_material.vertex_color_use_as_albedo = true
		shard_material.roughness = 0.3
		shard.material = shard_material
		_shard_mesh = _impact_batch("ImpactShards", shard, MAX_IMPACTS * (IMPACT_SHARDS + SHATTER_SHARDS), false)
	if sparks and _impact_mesh == null:
		# Thin spark streaks shoot out of the hit and burn away.
		var streak := BoxMesh.new()
		streak.size = Vector3(0.06, 0.06, 0.62)
		var spark_material := _glow_material(Color.WHITE)
		spark_material.vertex_color_use_as_albedo = true
		streak.material = spark_material
		_impact_mesh = _impact_batch("ImpactSparks", streak, MAX_IMPACTS * IMPACT_DARTS, false)


func _impact_batch(batch_name: String, mesh: Mesh, capacity: int, custom_data: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom_data
	batch.mesh = mesh
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Contact shadows darken the road, not the pieces flying over it.
	instance.layers = ItemModel.PROP_LAYER
	add_child(instance)
	return batch


func _update_impacts(delta: float) -> void:
	if _impacts.is_empty() and _shatters.is_empty():
		return
	var sparks := 0
	var sprites := 0
	var pieces := 0
	for i in range(_impacts.size() - 1, -1, -1):
		var flash := _impacts[i]
		flash.age += delta
		if flash.age >= IMPACT_LIFETIME:
			_impacts.remove_at(i)
			continue
		var origin := to_local(flash.point)
		if flash.age < IMPACT_FLASH_TIME:
			# The star blooms at once and is gone in a blink.
			var bloom := flash.age / IMPACT_FLASH_TIME
			var light := flash.tint.lerp(Color.WHITE, 0.4)
			light.a = 1.0 - bloom * bloom
			_place_sprite(sprites, origin, 0.5 * flash.reach * lerpf(0.35, 1.0, sqrt(bloom)), light,
				Color(0.0, flash.phase, 1.0, 0.0))
			sprites += 1
		if flash.age < IMPACT_SPARK_TIME:
			var burn := flash.age / IMPACT_SPARK_TIME
			var glow := flash.tint.lerp(Color("#fff8dd"), 0.6 * (1.0 - burn))
			glow.a = 1.0 - burn * burn
			var travel := 0.3 + 0.55 * flash.reach * (1.0 - pow(1.0 - burn, 3.0))
			for dart in IMPACT_DARTS:
				var angle := flash.phase + (float(dart) + 0.5) * TAU / IMPACT_DARTS
				var ray := Vector3(cos(angle), 0.45 + 0.3 * float(dart % 2), sin(angle)).normalized()
				var basis := Basis.looking_at(ray) * Basis.from_scale(Vector3(1.0, 1.0, lerpf(1.4, 0.25, burn)))
				_impact_mesh.set_instance_transform(sparks, Transform3D(basis, origin + ray * travel))
				_impact_mesh.set_instance_color(sparks, glow)
				sparks += 1
		pieces = _place_shards(flash, origin, IMPACT_SHARDS, IMPACT_LIFETIME, 0.58, 1.0, pieces)
	for i in range(_shatters.size() - 1, -1, -1):
		var shatter := _shatters[i]
		shatter.age += delta
		if shatter.age >= SHATTER_LIFETIME:
			_shatters.remove_at(i)
			continue
		var origin := to_local(shatter.point)
		if shatter.age < SHATTER_PUFF_TIME:
			var spread := shatter.age / SHATTER_PUFF_TIME
			var dust := shatter.tint
			dust.a = 0.8 * (1.0 - spread)
			_place_sprite(sprites, origin, lerpf(0.4, shatter.reach, 1.0 - pow(1.0 - spread, 2.0)), dust,
				Color(1.0, shatter.phase + spread * 1.5, 0.3, 0.0))
			sprites += 1
		pieces = _place_shards(shatter, origin, SHATTER_SHARDS, SHATTER_LIFETIME, 0.36, 0.6, pieces)
	if _impact_mesh != null:
		_impact_mesh.visible_instance_count = sparks
	_flash_mesh.visible_instance_count = sprites
	_shard_mesh.visible_instance_count = pieces


## Places one camera-facing sprite. The shape's red picks a star (0) or a puff (1), green spins it,
## and blue slides it that many metres toward the camera so the hit kart does not cut through it.
func _place_sprite(index: int, origin: Vector3, radius: float, tint: Color, shape: Color) -> void:
	_flash_mesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * radius), origin))
	_flash_mesh.set_instance_color(index, tint)
	_flash_mesh.set_instance_custom_data(index, shape)


## Shards fly out on arcs, tumble, lie where they land on the road, and shrink away at the end.
func _place_shards(flash: ImpactFlash, origin: Vector3, count: int, lifetime: float, drop: float,
		speed: float, index: int) -> int:
	if flash.shards.is_empty():
		return index
	var fade := clampf((lifetime - flash.age) / (lifetime * 0.3), 0.0, 1.0)
	for shard in count:
		var jitter := fposmod(sin(flash.phase * 3.7 + float(shard) * 1.618) * 43758.55, 1.0)
		var angle := flash.phase + (float(shard) + jitter * 0.6) * TAU / count
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var lift := speed * (2.2 + 1.6 * jitter)
		var run := speed * (3.4 + 2.2 * fposmod(jitter * 7.31, 1.0))
		# The time this shard falls back to the road below the burst.
		var landing := (lift + sqrt(lift * lift + 2.0 * SHARD_GRAVITY * drop)) / SHARD_GRAVITY
		var time := minf(flash.age, landing)
		var offset := out * run * time + Vector3.UP * (lift * time - 0.5 * SHARD_GRAVITY * time * time)
		var basis := Basis(out.cross(Vector3.UP), time * (14.0 + 10.0 * jitter)) * Basis(Vector3.UP, angle + jitter * PI)
		_shard_mesh.set_instance_transform(index,
			Transform3D(basis.scaled(Vector3.ONE * (0.75 + 0.5 * jitter) * fade), origin + offset))
		_shard_mesh.set_instance_color(index, flash.shards[1] if shard % 3 == 2 else flash.shards[0])
		index += 1
	return index


func _build_visual(kind: int) -> EffectVisual:
	var visual := EffectVisual.new()
	visual.kind = kind
	visual.hide()
	var body := Node3D.new()
	body.name = "Body"
	visual.add_child(body)
	visual.body = body
	match kind:
		Kind.STRAIGHT:
			# The ball spins about its own center, so it never rolls through the road.
			body.position.y = FIREBALL_REST + FIREBALL_HOP_HEIGHT
			ItemModel.mount(body, ItemModel.Role.RAPID_FIRE, Vector3.ZERO, 1.05, true)
			_add_flame(visual)
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.5, 0.45)
			visual.shadow_size = visual.shadow.scale
		Kind.RICOCHET:
			ItemModel.mount(body, ItemModel.Role.RICOCHET, Vector3(0, 0.39, 0), 1.12)
			_add_wake(visual, Color("#a8dd94"), 0.30)
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.9, 0.85)
		Kind.FORWARD_SEEKER:
			ItemModel.mount(body, ItemModel.Role.SEEKER, Vector3(0, 0.44, 0), 1.12)
			_add_wake(visual, Color("#f59586"), 0.42)
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.9, 0.85)
		Kind.LEADER_SEEKER:
			ItemModel.mount(body, ItemModel.Role.LEADER_SEEKER, Vector3(0, 0.55, 0), 1.38)
			_add_ribbon(visual, Vector3(0, 0.55, 0), 0.22, _effect_material(&"leader_ribbon", TRAIL_SHADER, {
				&"color": Color("#2f6dff"), &"core": Color("#e6f0ff"), &"width": 1.1, &"energy": 1.2,
				&"opacity": 0.85, &"glow": 0.7}))
			var red := _signal_material(Color("#ff594a"))
			var warning := Node3D.new()
			warning.name = "Warning"
			visual.add_child(warning)
			visual.warning = warning
			_ring(warning, Vector3(0, 0.12, 0), 1.54, 1.78, red).scale.y = 0.45
			for quadrant in 4:
				var angle := PI * 0.5 * quadrant
				var stripe := _box(warning, Vector3(1.81, 0.22, 0).rotated(Vector3.UP, angle),
					Vector3(0.41, 0.15, 0.21), red)
				stripe.rotation.y = angle
		Kind.TRAP:
			visual.accent = ItemModel.mount(body, ItemModel.Role.TRAP, Vector3(0, TRAP_LIFT, 0), TRAP_SIZE)
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.7, 0.8)
		Kind.TIMED_BLAST:
			ItemModel.mount(body, ItemModel.Role.BLAST, Vector3(0, 0.41, 0))
			var sphere := SphereMesh.new()
			sphere.radius = 0.37
			sphere.height = 0.74
			sphere.radial_segments = 24
			sphere.rings = 12
			var glow := ShaderMaterial.new()
			glow.shader = GLOW_SHADER
			visual.accent = _part(body, Vector3(0, 0.41, 0), sphere, glow)
			visual.accent.hide()
			var footprint := Node3D.new()
			footprint.name = "Footprint"
			visual.add_child(footprint)
			visual.footprint = footprint
			visual.trim = _ring(footprint, Vector3(0, 0.20, 0), 0.98, 1.0, _glow_material(Color("#ffb06c")))
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.62, 0.85)
		Kind.RADIUS_SWEEP:
			var turquoise := _signal_material(Color("#81f4e6"))
			_ring(body, Vector3(0, 0.1, 0), 0.97, 1.0, turquoise)
			visual.accent = _ring(body, Vector3(0, 0.08, 0), 0.78, 0.81, _signal_material(Color("#5787ed")))
			visual.trim = Node3D.new()
			body.add_child(visual.trim)
			for side: float in [-1.0, 1.0]:
				_box(visual.trim, Vector3(side * 0.94, 0.15, 0), Vector3(0.12, 0.16, 0.17), turquoise)
		Kind.RETURN_DISC:
			ItemModel.mount(body, ItemModel.Role.RETURN_THROW, Vector3(0, 0.60, 0), 1.05, true)
			if _blur_plane == null:
				_blur_plane = PlaneMesh.new()
			# The blur reaches the white tips of the arms.
			visual.accent = _part(body, Vector3(0, 0.60, 0), _blur_plane, _effect_material(&"disc_blur", SPIN_SHADER, {}))
			visual.accent.scale = Vector3.ONE * 0.56
			(visual.accent as MeshInstance3D).layers = ItemModel.PROP_LAYER
			_add_ribbon(visual, Vector3(0, 0.60, 0), 0.12, _effect_material(&"disc_ribbon", TRAIL_SHADER, {
				&"color": Color("#d6e6ff"), &"core": Color.WHITE, &"width": 0.75, &"opacity": 0.6, &"glow": 0.5,
				&"streaks": true}))
			visual.shadow = ItemModel.mount_ground_shadow(visual, 0.75, 0.38)
	return visual


## Flame puffs trail the fireball, cooling from a white-hot head to a red tail, and its fire lights the road.
static func _add_flame(visual: EffectVisual) -> void:
	var flame := Node3D.new()
	flame.name = "Flame"
	visual.add_child(flame)
	visual.flame = flame
	if _puff_quad == null:
		_puff_quad = QuadMesh.new()
	for i in FLAME_PUFFS:
		var cooling := float(i) / float(FLAME_PUFFS - 1)
		var material := _effect_material(StringName("flame_%d" % i), FLAME_SHADER, {
			&"heat": lerpf(1.0, 0.4, cooling), &"phase": fposmod(float(i) * 0.37, 1.0)})
		var puff := _part(flame, Vector3(0, FIREBALL_REST + FIREBALL_HOP_HEIGHT, -(float(i) + 0.6) * FLAME_SPACING),
			_puff_quad, material)
		puff.scale = Vector3.ONE * lerpf(0.9, 0.42, cooling)
		puff.extra_cull_margin = 1.0
		puff.layers = ItemModel.PROP_LAYER
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color("#ff7a2a")
	light.light_energy = 1.5
	light.omni_range = 3.0
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 10.0
	visual.add_child(light)
	visual.light = light


## A camera-facing ribbon through the last `time` seconds of the projectile's path, drawn in world space.
static func _add_ribbon(visual: EffectVisual, anchor: Vector3, time: float, material: Material) -> void:
	var ribbon := MeshInstance3D.new()
	ribbon.name = "Ribbon"
	ribbon.top_level = true
	ribbon.mesh = ImmediateMesh.new()
	ribbon.material_override = material
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.extra_cull_margin = 1.0
	ribbon.layers = ItemModel.PROP_LAYER
	visual.add_child(ribbon)
	visual.ribbon = ribbon
	visual.ribbon_anchor = anchor
	visual.ribbon_time = time


## Effect materials are shared by every projectile of a kind. Keys name their shader and settings.
static func _effect_material(key: StringName, shader: Shader, parameters: Dictionary) -> Material:
	if not _effect_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = shader
		for parameter: StringName in parameters:
			material.set_shader_parameter(parameter, parameters[parameter])
		_effect_materials[key] = material
	return _effect_materials[key]


static func _add_wake(visual: EffectVisual, tint: Color, height: float) -> void:
	var wake := Node3D.new()
	wake.position.y = height
	visual.add_child(wake)
	visual.wake = wake
	var material := _signal_material(tint)
	for i in 3:
		var length := 0.21 - float(i) * 0.048
		var fleck := _box(wake, Vector3(0, float(i) * 0.055, -0.60 - float(i) * 0.23),
			Vector3(length * 0.38, length * 0.38, length), material)
		fleck.rotation.z = PI * 0.25


static func _signal_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


## Additive light for glows and guides; its alpha sets the strength.
static func _glow_material(color: Color) -> StandardMaterial3D:
	var material := _signal_material(color)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return material


static func _part(parent: Node3D, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.position = at
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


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
