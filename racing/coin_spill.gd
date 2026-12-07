extends MultiMeshInstance3D

## Coins knocked loose by a hit: up to three race coins pop out of the kart on spinning
## arcs and shrink away within LIFETIME. Cosmetic only. watch() reads just what every
## peer already has, a kart's coin count falling by 1 to COIN_LOSS within moments of the
## kart starting to stagger, so a LAN guest spills the same coins as the host. A knock
## against a wall, a fall, a restart and a battle spill none. Every spill shares one
## multimesh: a single draw while coins are flying and none once they are gone.

const CoinSpill := preload("res://racing/coin_spill.gd")

## The most coins one hit takes, as Kart.COIN_LOSS. A bigger fall is a reset.
const COIN_LOSS := 3
const MAX_SPILLS := 8
const LIFETIME := 0.6
## A coin drop and a stagger onset this close together are the same hit. A LAN guest
## gets the coin count and the stagger on different channels, in either order.
const MATCH_WINDOW := 0.3
## A stagger that jumps up by more than this is a fresh hit on a kart already reeling.
const ONSET_JUMP := 0.25
## Each coin leaves the kart this high up, rises at LAUNCH_SPEED against GRAVITY and
## spreads out to SPREAD metres from the kart, spinning as it goes.
const LAUNCH_HEIGHT := 0.7
const LAUNCH_SPEED := 4.6
const GRAVITY := 15.0
const SPREAD := 1.25
## The coins fan out from one side of the kart over its nose to the other side, reaching
## FAN_BACK radians behind each side at most, so none flies back into the chase camera.
const FAN_BACK := 0.25
const SPIN_SPEED := 16.0
const LEAN := 0.45
## Coins pop in at COIN_SCALE of a pickup over POP_TIME and shrink away over the last
## SHRINK_TIME of their flight.
const COIN_SCALE := 0.9
const POP_TIME := 0.06
const SHRINK_TIME := 0.18


class Spill:
	var kart_id: int
	var origin: Vector3
	var count: int
	var phase: float
	var age := 0.0


## What watch() last saw of one kart.
class Sighting:
	var kart_id := 0
	var coins := 0
	var stagger := 0.0
	var onset := -INF
	var dropped := 0
	var dropped_at := -INF


## What watch() last saw of each kart, by its place in the race's kart list, which the
## race keeps in a fixed order.
static var _sightings: Array[Sighting] = []
static var _coin_mesh: Mesh

var _spills: Array[Spill] = []


func _init() -> void:
	name = "CoinSpill"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _mesh()
	multimesh.instance_count = COIN_LOSS * MAX_SPILLS
	multimesh.visible_instance_count = 0
	hide()


func _ready() -> void:
	set_process(not _spills.is_empty())


## Call each frame or tick with every kart in the race. Spills coins from a kart that
## lost some to a hit since the last call. [param now] is a clock in seconds; the
## engine's by default. A kart whose coins hold steady while it is not reeling is
## passed over at a glance.
static func watch(karts: Array, now := -1.0) -> void:
	if _sightings.size() != karts.size():
		_sightings.resize(karts.size())
	for i in karts.size():
		var kart = karts[i]
		if not is_instance_valid(kart):
			continue
		var coins: int = kart.coins
		var stagger: float = kart.item_stagger
		var seen := _sightings[i]
		if seen == null or seen.kart_id != kart.get_instance_id():
			# A kart seen for the first time, or a new race's kart in an old one's place.
			seen = Sighting.new()
			seen.kart_id = kart.get_instance_id()
			_sightings[i] = seen
		elif coins == seen.coins and stagger <= 0.0 and seen.stagger <= 0.0 and seen.dropped == 0:
			continue
		elif not kart.battle_mode:
			if now < 0.0:
				now = Time.get_ticks_usec() * 0.000001
			_compare(seen, kart, coins, stagger, now)
		seen.coins = coins
		seen.stagger = stagger


static func _compare(seen: Sighting, kart: Node3D, coins: int, stagger: float, now: float) -> void:
	if stagger > 0.0 and (seen.stagger <= 0.0 or stagger > seen.stagger + ONSET_JUMP):
		seen.onset = now
	var lost := seen.coins - coins
	if lost > 0 and lost <= COIN_LOSS:
		seen.dropped = lost
		seen.dropped_at = now
	elif lost != 0 or now - seen.dropped_at > MATCH_WINDOW:
		seen.dropped = 0
	if seen.dropped > 0 and stagger > 0.0 and absf(seen.dropped_at - seen.onset) <= MATCH_WINDOW:
		_spill(kart, seen.dropped)
		seen.dropped = 0
		seen.onset = -INF


static func _spill(kart: Node3D, count: int) -> void:
	var parent := kart.get_parent() as Node3D
	if parent == null or not kart.is_inside_tree():
		return
	var spill := parent.get_node_or_null(^"CoinSpill") as CoinSpill
	if spill == null:
		spill = CoinSpill.new()
		parent.add_child(spill)
	spill.add(kart, count)


## Pops [param count] coins out of [param kart]; they follow it as they fly.
func add(kart: Node3D, count: int) -> void:
	if count <= 0:
		return
	if _spills.size() >= MAX_SPILLS:
		_spills.pop_front()
	var fresh := Spill.new()
	fresh.kart_id = kart.get_instance_id()
	fresh.origin = to_local(kart.global_position)
	fresh.count = mini(count, COIN_LOSS)
	# The fan is laid out from the kart's side, square to its heading.
	var heading: Variant = kart.get(&"heading")
	fresh.phase = -float(heading) if heading is float else 0.0
	_spills.append(fresh)
	set_process(true)
	advance(0.0)


## How many spills are still flying.
func active_spills() -> int:
	return _spills.size()


func _process(delta: float) -> void:
	advance(delta)


## Ages every spill by [param dt] and places its coins; hides once all have landed.
func advance(dt: float) -> void:
	for i in range(_spills.size() - 1, -1, -1):
		_spills[i].age += dt
		if _spills[i].age >= LIFETIME:
			_spills.remove_at(i)
	if _spills.is_empty():
		multimesh.visible_instance_count = 0
		hide()
		set_process(false)
		return
	var index := 0
	for spill in _spills:
		var kart := instance_from_id(spill.kart_id) as Node3D
		if kart != null and kart.is_inside_tree():
			spill.origin = to_local(kart.global_position)
		for c in spill.count:
			multimesh.set_instance_transform(index, coin_transform(spill.origin, spill.phase, spill.count, c, spill.age))
			index += 1
	multimesh.visible_instance_count = index
	show()


## Where coin [param coin] of [param count] spilled from a kart at [param origin] is
## [param age] seconds in. [param phase] is the angle of the kart's side, square to its
## heading when it was hit.
static func coin_transform(origin: Vector3, phase: float, count: int, coin: int, age: float) -> Transform3D:
	var life := age / LIFETIME
	var reach := SPREAD * (1.0 - (1.0 - life) * (1.0 - life))
	var size := COIN_SCALE * minf(age / POP_TIME, 1.0) * smoothstep(0.0, 1.0, (LIFETIME - age) / SHRINK_TIME)
	var angle := phase - FAN_BACK + (PI + 2.0 * FAN_BACK) * float(coin) / float(maxi(count - 1, 1))
	# Each coin rises a little less than the one before, so they never move as one.
	var height := LAUNCH_HEIGHT + LAUNCH_SPEED * (1.0 - 0.12 * float(coin)) * age - 0.5 * GRAVITY * age * age
	var spin := Basis(Vector3.UP, angle + SPIN_SPEED * age) * Basis(Vector3.RIGHT, LEAN)
	return Transform3D(spin.scaled(Vector3.ONE * maxf(size, 0.001)),
		origin + Vector3(cos(angle) * reach, height, sin(angle) * reach))


# The race coin, built once from the pickup's own mesh. Loaded on first use, because
# the coin field preloads the kart script that preloads this one.
static func _mesh() -> Mesh:
	if _coin_mesh == null:
		_coin_mesh = load("res://racing/coin_field.gd")._make_coin()
	return _coin_mesh
