extends MultiMeshInstance3D

## Little stars flung out of an item hit in the dizzy ring's yellow, each with the same
## soft glow, so a hit pops before the dazed ring settles over the driver. Cosmetic only:
## the item field calls burst() beside its impact flash on every peer. A blocked hit
## gets no stars. Every burst shares one multimesh, so the stars cost two draws while
## any are flying and none once they are gone.

const DizzyStars := preload("res://racing/dizzy_stars.gd")
const ImpactStars := preload("res://racing/impact_stars.gd")

const STARS := 5
## Enough for a lightning strike on every rival at once.
const MAX_BURSTS := 12
const LIFETIME := 0.45
## How far a star flies out, how high its arc rises, and how far it falls back by the end.
const TRAVEL := 1.3
const RISE := 0.62
const DROP := 0.5
## A star pops in over POP_TIME of its life, overshooting PEAK_SCALE a little before it
## settles, then shrinks away over the last FADE_TIME of it.
const PEAK_SCALE := 1.05
const POP_TIME := 0.16
const FADE_TIME := 0.42
## A second burst this soon and this close repeats a hit already shown, such as a LAN
## guest's stagger burst followed by the host's cue for the same hit.
const MATCH_TIME := 0.35
const MATCH_DISTANCE := 3.0


class Burst:
	var point: Vector3
	var phase: float
	var age := 0.0


var _bursts: Array[Burst] = []


func _init() -> void:
	name = "ImpactStars"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = DizzyStars._mesh()
	multimesh.instance_count = STARS * MAX_BURSTS
	multimesh.visible_instance_count = 0
	hide()


func _ready() -> void:
	set_process(not _bursts.is_empty())


## Flings stars out of a hit at [param point], in [param parent]'s space, from a child
## of it made on first use. A blocked hit, or one that repeats a burst still flying
## close by, adds none.
static func burst(parent: Node3D, point: Vector3, blocked := false) -> void:
	if blocked or not is_instance_valid(parent) or not parent.is_inside_tree() or not point.is_finite():
		return
	var stars := parent.get_node_or_null(^"ImpactStars") as ImpactStars
	if stars == null:
		stars = ImpactStars.new()
		parent.add_child(stars)
	stars.add(point)


## Adds a burst at [param point] in this node's space; see burst().
func add(point: Vector3) -> void:
	for flying in _bursts:
		if flying.age < MATCH_TIME and flying.point.distance_squared_to(point) < MATCH_DISTANCE * MATCH_DISTANCE:
			return
	if _bursts.size() >= MAX_BURSTS:
		_bursts.pop_front()
	var fresh := Burst.new()
	fresh.point = point
	fresh.phase = fposmod(point.x * 1.37 + point.z * 0.73, TAU)
	_bursts.append(fresh)
	set_process(true)
	advance(0.0)


## How many bursts are still flying.
func active_bursts() -> int:
	return _bursts.size()


func _process(delta: float) -> void:
	advance(delta)


## Ages every burst by [param dt] and places its stars; hides once all have gone.
func advance(dt: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i].age += dt
		if _bursts[i].age >= LIFETIME:
			_bursts.remove_at(i)
	if _bursts.is_empty():
		multimesh.visible_instance_count = 0
		hide()
		set_process(false)
		return
	var index := 0
	for flying in _bursts:
		for s in STARS:
			multimesh.set_instance_transform(index, star_transform(flying.point, flying.phase, s, flying.age))
			index += 1
	multimesh.visible_instance_count = index
	show()


## Where star [param star] of a burst flung out of [param point] is [param age] seconds in.
static func star_transform(point: Vector3, phase: float, star: int, age: float) -> Transform3D:
	var life := age / LIFETIME
	# Out fast, then easing to a stop, while each star's arc tops out and drops back.
	var out := 1.0 - pow(1.0 - life, 3.0)
	var pop := minf(life / POP_TIME, 1.0) - 1.0
	var size := PEAK_SCALE * (1.0 + 2.70158 * pop * pop * pop + 1.70158 * pop * pop) \
		* smoothstep(0.0, 1.0, (1.0 - life) / FADE_TIME)
	# Spread round the hit with a little golden-ratio jitter so no two bursts match.
	var jitter := fposmod(phase * 0.5 + float(star) * 0.618, 1.0)
	var angle := phase + TAU * (float(star) + 0.35 * jitter) / STARS
	var reach := TRAVEL * out * (0.8 + 0.4 * jitter)
	var height := RISE * out * (1.25 - 0.5 * jitter) - DROP * life * life
	return Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.001)),
		point + Vector3(cos(angle) * reach, height, sin(angle) * reach))
