extends RefCounted
## Race-day festival along a Boilermaker Cup route. A course script extends
## this with its zones, themes and signature pieces; the walker then fills a
## rail, near, mid and far lane on each side of the road with crowds, stalls,
## tents, displays and trees wherever the buildings, GIS trees, landscape beds,
## stands and signs leave room, and strings bunting along the open stretches.
## Parts batch per stretch of route through the set-piece kit, so a lap of
## festival costs a few dozen draws. Everything stands on the ground beside the
## verge: nothing enters the kart corridor or hangs over the road.

const Kit := preload("res://map/courses/set_piece_kit.gd")
const CourseRoute := preload("res://map/course_route.gd")

## Route metres batched into one kit.
const CHUNK := 120.0
## Claims are capsules, a footprint circle swept along the prop, filed in a
## flat grid over the plot: every cell within a capsule's radius plus
## CLAIM_REACH lists it, so a query of up to CLAIM_REACH only reads its own
## cell.
const CLAIM_CELL := 4.0
const CLAIM_REACH := 3.4
## The verge segments are filed the same way for clearances up to VERGE_RADIUS,
## which the festival then tests as the campus landscape does but against far
## fewer segments.
const VERGE_CELL := 8.0
const VERGE_RADIUS := 3.4
const GROUND := -0.08
## Clearance kept from finished PurdueMap footprints.
const FOOTPRINT_CLEARANCE := 1.5
## GIS trees this close to the route are claimed with TREE_CLAIM of clearance,
## which keeps every prop but the festival's own trees off their trunks.
const TREE_REACH := 36.0
const TREE_CLAIM := 1.0
## Reserved ground is only tested from route samples this close to it.
const RESERVATION_REACH := 36.0
## Inside tight bends and around the glide only props this low stand within
## LOW_DEPTH of the verge, so the line ahead and the flight stay open.
const LOW_HEIGHT := 1.3
const LOW_DEPTH := 4.0
## A bend counts as tight above this turn (the sine of the heading change over
## 18 m, about a 40 m radius).
const TIGHT_TURN := 0.45
## Bunting poles stand this far beyond the verge and carry the string this high.
const BUNTING_DEPTH := 0.95
const BUNTING_HEIGHT := 4.7
const BUNTING_SPAN := 13.0

enum Lane { RAIL, NEAR, MID, FAR }
## Lane depth bands beyond the verge edge, in content metres.
const LANES: Array[Vector2] = [Vector2(0.45, 1.25), Vector2(1.35, 4.4), Vector2(4.5, 10.0), Vector2(10.5, 18.0)]
## Mean gap after each prop, per lane.
const GAPS: Array[float] = [0.3, 0.9, 1.5, 3.0]
const LANE_KEYS: Array[String] = ["rail", "near", "mid", "far"]
## How far the walker moves on after one, two, three and more misses in a row.
const STEPS: Array[float] = [1.0, 1.4, 2.0, 2.8]
## Palettes a theme may name; a missing one falls back to its "colors".
const PALETTE_KEYS: Array[String] = ["canvas", "trims", "flags", "glows"]

## Footprints: length along the road, reach toward the road and away from it
## from the prop origin, and height.
const SPECS := {
	&"barricade": Vector4(2.5, 0.15, 0.95, 1.8),
	&"scrim": Vector4(2.5, 0.15, 0.95, 1.8),
	&"hedge": Vector4(3.6, 0.45, 0.45, 1.0),
	&"planters": Vector4(3.2, 0.35, 0.35, 0.9),
	&"lipcrowd": Vector4(3.2, 0.3, 0.6, 1.8),
	&"fans": Vector4(2.6, 0.35, 0.35, 2.6),
	&"bench": Vector4(2.2, 0.55, 0.45, 1.45),
	&"bikes": Vector4(2.6, 0.5, 0.5, 1.0),
	&"picnic": Vector4(2.4, 1.1, 1.1, 2.3),
	&"chairs": Vector4(3.0, 0.8, 0.8, 1.5),
	&"grill": Vector4(2.6, 0.9, 0.7, 1.8),
	&"balloons": Vector4(1.0, 0.4, 0.4, 2.8),
	&"feathers": Vector4(2.2, 0.3, 0.3, 3.3),
	&"board": Vector4(1.3, 0.4, 0.4, 1.3),
	&"cones": Vector4(3.0, 0.4, 0.6, 1.8),
	&"crates": Vector4(2.0, 0.6, 0.6, 1.3),
	&"posters": Vector4(2.4, 0.5, 0.5, 2.1),
	&"robot": Vector4(2.0, 1.0, 0.7, 1.9),
	&"canopy": Vector4(3.3, 2.6, 1.7, 3.1),
	&"stall": Vector4(3.6, 2.8, 1.8, 3.4),
	&"truck": Vector4(5.8, 3.0, 1.4, 3.0),
	&"tailgate": Vector4(6.4, 1.8, 2.4, 2.6),
	&"banners": Vector4(7.2, 0.9, 0.4, 4.8),
	&"bleacher": Vector4(6.4, 1.0, 2.4, 2.9),
	&"expo": Vector4(3.6, 2.2, 1.6, 2.6),
	&"tree": Vector4(3.0, 1.5, 1.5, 6.0),
	&"marquee": Vector4(8.6, 3.0, 2.8, 4.4),
	&"flags": Vector4(6.0, 0.4, 0.4, 7.0),
	&"grove": Vector4(9.0, 3.0, 3.0, 7.0),
}
## Kinds that keep off paths and plazas like the GIS trees.
const PLANTED: Array[StringName] = [&"hedge", &"planters", &"tree", &"grove"]
const TREES: Array[StringName] = [&"tree", &"grove"]
const FLOWERS: Array[Color] = [Color("#e8c547"), Color("#d9534f"), Color("#f2eee4"), Color("#c06c9e"),
	Color("#ef8a3c"), Color("#7aa7d9")]
const STEEL := Color("#c3c7cc")
const DARK := Color("#24272b")
const GLASS := Color("#1e2a33")
const CREAM_CLOTH := Color("#f2eee4")
const HI_VIS: Array[Color] = [Color("#e3ee3c"), Color("#f08a24")]
const CAR_PAINTS: Array[Color] = [Color("#8e2c2a"), Color("#2f4858"), Color("#e6e2d6"), Color("#1d2a33"),
	Color("#5a6f7f"), Color("#c9a44e")]

var census := {"props": 0, "people": 0, "trees": 0, "parts": 0, "batches": 0, "kits": 0, "tries": 0, "ms": 0.0}

var _campus
var _course := 0
var _root: Node3D
var _route := PackedVector3Array()
var _verge := PackedFloat32Array()
var _dist := PackedFloat32Array()
var _lap := 1.0
var _plot := Rect2()
var _reservations: Array[Rect2] = []
var _footprints: Array[PackedVector2Array] = []
var _footprint_bounds: Array[Rect2] = []
var _flight := Vector2i(-1, -1)
var _trench := Vector4i(-1, -1, -1, -1)
var _crossing := -1.0
var _start := 0.0
## The claim grid: the first entry of each cell (-1 when empty), each entry's
## next entry in its cell and its capsule.
var _grid_origin := Vector2.ZERO
var _claim_columns := 0
var _claim_rows := 0
var _claim_head := PackedInt32Array()
var _claim_next := PackedInt32Array()
var _claim_owner := PackedInt32Array()
## Per capsule: its start, the span to its end, and its radius with
## 1 / |span|^2 (0 for a circle).
var _capsule_start := PackedVector2Array()
var _capsule_span := PackedVector2Array()
var _capsule_shape := PackedVector2Array()
## The verge grid, filed with route segment indices like the claim grid.
var _verge_columns := 0
var _verge_rows := 0
var _verge_head := PackedInt32Array()
var _verge_next := PackedInt32Array()
var _verge_segment := PackedInt32Array()
var _verge_line := PackedVector2Array()
## The wider verge at either end of each route segment.
var _verge_reach := PackedFloat32Array()
var _mine := PackedVector3Array()
var _circles := PackedVector3Array()
var _kits: Array[Kit] = []
## The last route sample at or before each whole metre of the lap.
var _metres := PackedInt32Array()
## Per route sample: the turn over the surrounding 18 m, the zone, and the
## reserved ground near it.
var _turns := PackedFloat32Array()
var _sample_zone := PackedInt32Array()
var _sample_reservations: Array[PackedInt32Array] = []
var _zone_themes: Array[Dictionary] = []
## Per zone, per lane: [kinds, cumulative weights], or [] for an empty lane.
var _zone_picks: Array[Array] = []
var _themes := {}
var _specs := {}
var _builders := {}
var _rng := RandomNumberGenerator.new()
var _parts := RandomNumberGenerator.new()
var _props := 0
var _tries := 0
var _placed := PackedInt32Array([0, 0, 0, 0])


# --- Course hooks -------------------------------------------------------------

## [first sample, last sample, theme key] rows covering the lap in order.
func _zones() -> Array:
	return []


## Theme key -> {"rail"/"near"/"mid"/"far": {kind: weight}, "colors", "canvas",
## "trims", "flags", "glows": [hex], "bunting": bool}. The kind &"none" leaves
## a gap.
func _theme_table() -> Dictionary:
	return {}


## Signature pieces, placed before the lanes so the lanes fill around them.
func _specials() -> void:
	pass


## Course-only kinds as kind -> footprint, built by `_build_<kind>`.
func _extra_specs() -> Dictionary:
	return {}


# --- Build --------------------------------------------------------------------

## Dresses the campus route and hands every claimed circle to the trackside
## dressing. `footprints` are finished building outlines to keep clear of.
func build(campus, reservations: Array[Rect2], footprints: Array[PackedVector2Array]) -> Dictionary:
	var started := Time.get_ticks_usec()
	_campus = campus
	_course = campus._course_index
	_route = campus.route
	_verge = campus._verge_widths
	_dist = CourseRoute.distances(_route)
	_lap = _dist[_dist.size() - 1]
	_plot = campus._course_data.get("ground_bounds", campus.CAMPUS_GROUND_BOUNDS)
	_reservations = reservations
	_footprints = footprints
	for outline in footprints:
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			bounds = bounds.expand(point)
		_footprint_bounds.append(bounds)
	var data: Dictionary = campus._course_data
	var flight: Vector2i = data.get("flight", Vector2i(-1, -1))
	if flight.x >= 0 and flight.y > flight.x:
		_flight = flight
	_trench = data.get("underpass", Vector4i(-1, -1, -1, -1))
	var crossing: int = data.get("crossing", -1)
	if crossing >= 0:
		_crossing = _dist[crossing]
	_start = _dist[int(data.get("start_sample", 0))]
	_prepare_route()
	_prepare_grids()
	for circle in campus._dressing_blocked:
		_claim(Vector2(circle.x, circle.y), circle.z, false)
	_claim_trees()
	_prepare_zones()
	_prepare_builders()
	_root = Node3D.new()
	_root.name = "Route festival"
	campus._content.add_child(_root)
	_kits.resize(maxi(1, int(_lap / CHUNK)))
	if not _zone_themes.is_empty():
		_protect_crossing_sign()
		_specials()
		for side: float in [1.0, -1.0]:
			_bunting(side)
		for lane in Lane.size():
			for side: float in [1.0, -1.0]:
				_walk(side, lane)
	_finish()
	census.ms = (Time.get_ticks_usec() - started) / 1000.0
	_root.set_meta("census", census)
	return census


## Tables that keep route lookups constant time: the sample at each metre, the
## turn at each sample and the reserved ground near each sample.
func _prepare_route() -> void:
	var count := _route.size()
	_metres.resize(int(_lap) + 1)
	var sample := 0
	for metre in _metres.size():
		while sample + 1 < count and _dist[sample + 1] <= float(metre):
			sample += 1
		_metres[metre] = sample
	_turns.resize(count)
	_sample_reservations.resize(count)
	for i in count:
		_turns[i] = _forward(_dist[i] - 9.0).cross(_forward(_dist[i] + 9.0)).y
		var plan := _plan(_route[i])
		var near := PackedInt32Array()
		for k in _reservations.size():
			if _reservations[k].grow(RESERVATION_REACH).has_point(plan):
				near.append(k)
		_sample_reservations[i] = near


## Lays the claim and verge grids over the plot and files the verge segments.
func _prepare_grids() -> void:
	_grid_origin = _plot.position
	_claim_columns = ceili(_plot.size.x / CLAIM_CELL) + 1
	_claim_rows = ceili(_plot.size.y / CLAIM_CELL) + 1
	_claim_head.resize(_claim_columns * _claim_rows)
	_claim_head.fill(-1)
	_verge_line = _campus._verge_centerline
	var count := _verge_line.size()
	_verge_columns = ceili(_plot.size.x / VERGE_CELL) + 1
	_verge_rows = ceili(_plot.size.y / VERGE_CELL) + 1
	_verge_head.resize(_verge_columns * _verge_rows)
	_verge_head.fill(-1)
	_verge_reach.resize(count)
	for i in count:
		var a := _verge_line[i]
		var b := _verge_line[(i + 1) % count]
		_verge_reach[i] = maxf(_verge[i], _verge[(i + 1) % count])
		var grow := Vector2.ONE * (_verge_reach[i] + VERGE_RADIUS)
		var low := (a.min(b) - grow - _grid_origin) / VERGE_CELL
		var high := (a.max(b) + grow - _grid_origin) / VERGE_CELL
		for z in range(maxi(floori(low.y), 0), mini(floori(high.y), _verge_rows - 1) + 1):
			var row := z * _verge_columns
			for x in range(maxi(floori(low.x), 0), mini(floori(high.x), _verge_columns - 1) + 1):
				_verge_next.append(_verge_head[row + x])
				_verge_segment.append(i)
				_verge_head[row + x] = _verge_segment.size() - 1


## Files the GIS trees near the route as claims, so props keep clear of their
## trunks without asking the tree inventory for each circle.
func _claim_trees() -> void:
	if _campus._trees == null:
		return
	for rows: Array in _campus._trees._cells.values():
		for row: Array in rows:
			if float(row[2]) < TREE_REACH:
				var root: Vector3 = row[1]
				_claim(Vector2(root.x, root.z), TREE_CLAIM, false)


func _prepare_zones() -> void:
	var table := _theme_table()
	for key in table:
		_themes[key] = _prepared_theme(table[key])
	_sample_zone.resize(_route.size())
	_sample_zone.fill(0)
	var rows := _zones()
	for k in rows.size():
		var row: Array = rows[k]
		for i in range(maxi(int(row[0]), 0), mini(int(row[1]) + 1, _route.size())):
			_sample_zone[i] = k
		var theme: Dictionary = _themes[row[2]]
		_zone_themes.append(theme)
		var lanes: Array = []
		for key in LANE_KEYS:
			lanes.append(_picks(theme.get(key, {})))
		_zone_picks.append(lanes)


func _prepare_builders() -> void:
	_specs = SPECS.duplicate()
	_specs.merge(_extra_specs())
	for kind: StringName in _specs:
		_builders[kind] = Callable(self, "_build_" + String(kind))


func _finish() -> void:
	var parts := 0
	var batches := 0
	var people := 0
	var trees := 0
	var kits := 0
	for kit in _kits:
		if kit == null:
			continue
		kit.flush()
		kits += 1
		for count: int in (kit.census.parts as Dictionary).values():
			parts += count
		batches += int(kit.census.batches)
		people += int(kit.census.people)
		trees += int(kit.census.trees)
	census.props = _props
	census.people = people
	census.trees = trees
	census.parts = parts
	census.batches = batches
	census.kits = kits
	census.tries = _tries
	census.lanes = _placed
	for circle in _mine:
		_campus._block_dressing(Vector3(circle.x, 0.0, circle.y), circle.z)


func _kit_at(s: float) -> Kit:
	var index := mini(int(fposmod(s, _lap) / CHUNK), _kits.size() - 1)
	if _kits[index] == null:
		var kit := Kit.new()
		kit.name = "Festival %d" % index
		_root.add_child(kit)
		kit.setup(_campus, _centre_point((float(index) + 0.5) * CHUNK, 1.0, 0.0), _first_kit())
		_kits[index] = kit
	return _kits[index]


func _first_kit() -> Kit:
	for kit in _kits:
		if kit != null:
			return kit
	return null


# --- Walker -------------------------------------------------------------------

func _walk(side: float, lane: int) -> void:
	var band := LANES[lane]
	# The narrow lanes look at their middle first and move on when it is taken.
	var probe := (band.x + band.y) * 0.5 if lane <= Lane.NEAR else -1.0
	var s := float(lane) * 1.7 + (0.0 if side > 0.0 else 0.9)
	var misses := 0
	while s < _lap:
		var zone := _sample_zone[int(_locate(s).x)]
		var picks: Array = _zone_picks[zone][lane]
		if picks.is_empty():
			s += 4.0
			continue
		var advance := -1.0
		if probe < 0.0 or _open(_point_at(_locate(s + 1.0), side, probe)):
			advance = _fill_spot(s, side, lane, picks, _zone_themes[zone])
		if advance > 0.0:
			misses = 0
			s += advance
		else:
			s += STEPS[mini(misses, STEPS.size() - 1)]
			misses += 1


## Tries up to three kinds with their near end at route distance `s` and
## returns how far to move on, or -1 when none fits.
func _fill_spot(s: float, side: float, lane: int, picks: Array, theme: Dictionary) -> float:
	_rng.seed = hash(Vector4i(_course, int(s * 8.0), int(side), lane))
	var kinds: Array[StringName] = picks[0]
	var totals: PackedFloat32Array = picks[1]
	var tried := 0
	for attempt in 3:
		var pick := _pick(totals)
		if tried & (1 << pick):
			continue
		tried |= 1 << pick
		var kind := kinds[pick]
		if kind == &"none":
			return GAPS[lane] * 4.0
		if _try(kind, s, side, lane, theme):
			_placed[lane] += 1
			return (_specs[kind] as Vector4).x + GAPS[lane] * _rng.randf_range(0.6, 1.4)
	return -1.0


func _pick(totals: PackedFloat32Array) -> int:
	var roll := _rng.randf() * totals[totals.size() - 1]
	for k in totals.size():
		if roll <= totals[k]:
			return k
	return 0


## A quick look at one spot: false when it is off the plot, claimed or in a
## building.
func _open(plan: Vector2) -> bool:
	return _plot.has_point(plan) and not _claimed(plan, 0.2) and _campus._context_clear(plan, 0.2, false)


## Tries `kind` in `lane` with its near end at route distance `s`.
func _try(kind: StringName, s: float, side: float, lane: int, theme: Dictionary) -> bool:
	_tries += 1
	var spec: Vector4 = _specs[kind]
	var band := LANES[lane]
	var depth := band.x + spec.y + _rng.randf() * maxf(0.0, band.y - band.x - spec.y - spec.z)
	var centre := s + spec.x * 0.5
	var at := _locate(centre)
	var i := int(at.x)
	if not _allowed(i, side, depth - spec.y, spec):
		return false
	return place_frame(kind, _frame_at(at, side, depth), centre, theme, i)


## Places `kind` with its origin `depth` beyond the verge at route distance
## `s` on `side` (+1 the driver's right), facing the road. Returns false when
## its footprint does not fit.
func place(kind: StringName, s: float, side: float, depth: float, theme: Dictionary) -> bool:
	var at := _locate(s)
	return place_frame(kind, _frame_at(at, side, depth), s, theme, int(at.x))


## Places `kind` on `frame` when its footprint fits; `s` is the route distance
## it belongs to and `sample` that distance's route sample, when known.
func place_frame(kind: StringName, frame: Transform3D, s: float, theme: Dictionary, sample := -1) -> bool:
	var spec: Vector4 = _specs[kind]
	var radius := maxf((spec.y + spec.z) * 0.5, 0.35)
	var middle := (spec.z - spec.y) * 0.5
	var half := maxf(spec.x * 0.5 - radius, 0.0)
	var count := 1 if half < 0.05 else ceili(half * 2.0 / (radius * 1.5)) + 1
	var margin := 2.4 if kind in TREES else (1.0 if spec.w > LOW_HEIGHT else 0.3)
	var paving := not kind in PLANTED
	if sample < 0:
		sample = int(_locate(s).x)
	# Every circle must be on the plot and unclaimed before any is tested
	# against the ground, which costs more.
	var inside := _plot.grow(-radius)
	_circles.clear()
	for k in count:
		var x := 0.0 if count == 1 else lerpf(-half, half, float(k) / float(count - 1))
		var at := frame * Vector3(x, 0.0, middle)
		var plan := Vector2(at.x, at.z)
		if not inside.has_point(plan) or _claimed(plan, radius):
			return false
		_circles.append(Vector3(at.x, at.z, radius))
	for circle in _circles:
		if not _ground_clear(Vector2(circle.x, circle.y), radius, margin, paving, sample):
			return false
	_parts.seed = hash(Vector3i(_course, int(frame.origin.x * 16.0), int(frame.origin.z * 16.0)))
	(_builders[kind] as Callable).call(_kit_at(s), frame, _parts, theme)
	_claim_capsule(_plan(frame * Vector3(-half, 0.0, middle)), _plan(frame * Vector3(half, 0.0, middle)), radius)
	_mine.append_array(_circles)
	_props += 1
	return true


## Tries `kind` at each route sample and depth in turn, centred on the
## sample, and keeps the first spot that fits.
func place_first(kind: StringName, samples: Array, side: float, depths: Array, theme: Dictionary) -> bool:
	for sample: int in samples:
		for depth: float in depths:
			if place(kind, _dist[sample], side, depth, theme):
				return true
	return false


func _allowed(i: int, side: float, near_depth: float, spec: Vector4) -> bool:
	if near_depth >= LOW_DEPTH:
		return true
	if _covered(i):
		return false
	if spec.w > LOW_HEIGHT and (_in_flight(i, 2) or _inner_bend(i, side)):
		return false
	return not (spec.w > 2.0 and near_depth < 2.5 and _inner_bend(i, -side))


## True when a circle of `radius` at `at` keeps off the verge, buildings,
## reserved ground, claimed ground, GIS trees and finished footprints.
## Planted props pass `paving = false` to keep off paths and plazas. `sample`
## is the route sample the circle belongs to, when known.
func fits(at: Vector3, radius: float, tree_margin := 0.3, paving := true, sample := -1) -> bool:
	var plan := Vector2(at.x, at.z)
	if not _plot.grow(-radius).has_point(plan) or _claimed(plan, radius):
		return false
	return _ground_clear(plan, radius, tree_margin, paving, sample)


## The ground half of `fits`: reserved ground, buildings and paving, finished
## footprints, the verge and GIS trees, likely rejections first.
func _ground_clear(plan: Vector2, radius: float, tree_margin: float, paving: bool, sample: int) -> bool:
	if sample < 0:
		for area in _reservations:
			if area.grow(radius).has_point(plan):
				return false
	else:
		for k in _sample_reservations[sample]:
			if _reservations[k].grow(radius).has_point(plan):
				return false
	if not _campus._context_clear(plan, radius + 0.25, not paving):
		return false
	for k in _footprints.size():
		if _footprint_bounds[k].grow(radius + FOOTPRINT_CLEARANCE).has_point(plan) \
				and _footprint_gap(_footprints[k], plan) < radius + FOOTPRINT_CLEARANCE:
			return false
	if not _verge_clear(plan, radius + 0.1):
		return false
	# The claimed GIS trees already keep TREE_CLAIM clear.
	return tree_margin <= TREE_CLAIM or not _campus._trees.has_root_near(Vector3(plan.x, GROUND, plan.y),
		radius + tree_margin)


## The campus landscape test (`_landscape_clear`) against the festival's finer
## verge grid: false when the circle reaches a route segment's verge.
func _verge_clear(plan: Vector2, radius: float) -> bool:
	var x := floori((plan.x - _grid_origin.x) / VERGE_CELL)
	var z := floori((plan.y - _grid_origin.y) / VERGE_CELL)
	if radius > VERGE_RADIUS or x < 0 or z < 0 or x >= _verge_columns or z >= _verge_rows:
		return _campus._landscape_clear(Vector3(plan.x, 0.0, plan.y), radius)
	var count := _verge_line.size()
	var entry := _verge_head[z * _verge_columns + x]
	while entry >= 0:
		var i := _verge_segment[entry]
		var nearest := Geometry2D.get_closest_point_to_segment(plan, _verge_line[i], _verge_line[(i + 1) % count])
		var clearance := _verge_reach[i] + radius
		if plan.distance_squared_to(nearest) < clearance * clearance:
			return false
		entry = _verge_next[entry]
	return true


func _footprint_gap(outline: PackedVector2Array, plan: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(plan, outline):
		return 0.0
	var gap := INF
	for i in outline.size():
		var nearest := Geometry2D.get_closest_point_to_segment(plan, outline[i], outline[(i + 1) % outline.size()])
		gap = minf(gap, plan.distance_to(nearest))
	return gap


func _claimed(plan: Vector2, radius: float) -> bool:
	var x := floori((plan.x - _grid_origin.x) / CLAIM_CELL)
	var z := floori((plan.y - _grid_origin.y) / CLAIM_CELL)
	if x < 0 or z < 0 or x >= _claim_columns or z >= _claim_rows:
		return false
	var entry := _claim_head[z * _claim_columns + x]
	while entry >= 0:
		var k := _claim_owner[entry]
		var offset := plan - _capsule_start[k]
		var span := _capsule_span[k]
		var shape := _capsule_shape[k]
		var gap := shape.x + radius
		if (offset - span * clampf(offset.dot(span) * shape.y, 0.0, 1.0)).length_squared() < gap * gap:
			return true
		entry = _claim_next[entry]
	return false


## Claims a circle; `mine` circles go to the dressing later.
func _claim(plan: Vector2, radius: float, mine := true) -> void:
	_claim_capsule(plan, plan, radius)
	if mine:
		_mine.append(Vector3(plan.x, plan.y, radius))


## Files a capsule of `radius` from `start` to `end` in every grid cell within
## its radius plus CLAIM_REACH.
func _claim_capsule(start: Vector2, end: Vector2, radius: float) -> void:
	var owner := _capsule_start.size()
	var span := end - start
	var length := span.length_squared()
	_capsule_start.append(start)
	_capsule_span.append(span)
	_capsule_shape.append(Vector2(radius, 1.0 / length if length > 0.0001 else 0.0))
	var grow := Vector2.ONE * (radius + CLAIM_REACH)
	var low := (start.min(end) - grow - _grid_origin) / CLAIM_CELL
	var high := (start.max(end) + grow - _grid_origin) / CLAIM_CELL
	for z in range(maxi(floori(low.y), 0), mini(floori(high.y), _claim_rows - 1) + 1):
		var row := z * _claim_columns
		for x in range(maxi(floori(low.x), 0), mini(floori(high.x), _claim_columns - 1) + 1):
			_claim_next.append(_claim_head[row + x])
			_claim_owner.append(owner)
			_claim_head[row + x] = _claim_owner.size() - 1


## Keeps the utility-cart warning sign and the approach to it clear: it stands
## 12 world metres before the crossing on the driver's left.
func _protect_crossing_sign() -> void:
	if _crossing < 0.0:
		return
	var sign_at := _crossing - 12.0 / CourseRoute.WORLD_SCALE
	for along in range(-12, 4, 2):
		_claim(_plan(_frame(sign_at + along, -1.0, 2.9).origin), 2.4, false)


# --- Bunting ------------------------------------------------------------------

func _bunting(side: float) -> void:
	var s := 2.0
	var last := Vector3.ZERO
	var last_s := -INF
	while s < _lap:
		var at := _locate(s)
		var i := int(at.x)
		var theme := _zone_themes[_sample_zone[i]]
		if not theme.get("bunting", false) or not _bunting_ok(s, i, side):
			last_s = -INF
			s += 5.0
			continue
		var foot := _frame_at(at, side, BUNTING_DEPTH).origin
		if not fits(foot, 0.16, 0.2, true, i):
			s += 1.5
			continue
		var kit := _kit_at(s)
		var top := foot + Vector3.UP * BUNTING_HEIGHT
		kit.part(Kit.Kind.FINE_BOX, Transform3D.IDENTITY, foot + Vector3.UP * BUNTING_HEIGHT * 0.5,
			Vector3(0.07, BUNTING_HEIGHT, 0.07), Kit.IRON, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BALL, Transform3D.IDENTITY, top + Vector3.UP * 0.08, Vector3.ONE * 0.16, Kit.BRASS,
			Kit.Finish.METAL)
		if s - last_s < BUNTING_SPAN * 1.6:
			var count := maxi(4, int(top.distance_to(last) / 1.05))
			kit.pennants(last, top, 0.4, theme["flags"], count)
		_claim(_plan(foot), 0.16)
		last = top
		last_s = s
		s += BUNTING_SPAN


func _bunting_ok(s: float, i: int, side: float) -> bool:
	if absf(_route[i].y) > 0.6 or _in_flight(i, 4) or _in_trench(i):
		return false
	# The chase camera swings wide of tight bends.
	return not _inner_bend(i, -side) and not _near_crossing(s, 16.0)


# --- Route geometry -----------------------------------------------------------

func _theme_at(s: float) -> Dictionary:
	return _zone_themes[_sample_zone[int(_locate(s).x)]]


## The route sample at or before route distance `s` and the fraction of the
## way to the next one.
func _locate(s: float) -> Vector2:
	s = fposmod(s, _lap)
	var low := _metres[mini(int(s), _metres.size() - 1)]
	while low + 1 < _route.size() and _dist[low + 1] <= s:
		low += 1
	var span := maxf(_dist[low + 1] - _dist[low], 0.001)
	return Vector2(low, clampf((s - _dist[low]) / span, 0.0, 1.0))


## A ground frame `depth` beyond the verge edge; -Z faces the road and +X runs
## along it for the right side and against it for the left.
func _frame(s: float, side: float, depth: float) -> Transform3D:
	return _frame_at(_locate(s), side, depth)


func _frame_at(at: Vector2, side: float, depth: float) -> Transform3D:
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var forward := _flat(_route[j] - _route[i])
	var across := forward.cross(Vector3.UP)
	var origin := _route[i].lerp(_route[j], at.y) + across * side * (lerpf(_verge[i], _verge[j], at.y) + depth)
	origin.y = GROUND
	# Basis.looking_at(-across * side), built directly.
	return Transform3D(Basis(forward * side, Vector3.UP, across * side), origin)


## The plan position of `_frame_at(at, side, depth)`.
func _point_at(at: Vector2, side: float, depth: float) -> Vector2:
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var a := _plan(_route[i])
	var b := _plan(_route[j])
	var forward := (b - a).normalized()
	return a.lerp(b, at.y) + Vector2(-forward.y, forward.x) * side * (lerpf(_verge[i], _verge[j], at.y) + depth)


func _centre_point(s: float, side: float, lateral: float) -> Vector3:
	var at := _locate(s)
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var across := _flat(_route[j] - _route[i]).cross(Vector3.UP)
	return _route[i].lerp(_route[j], at.y) + across * side * lateral


func _forward(s: float) -> Vector3:
	var i := int(_locate(s).x)
	return _flat(_route[(i + 1) % _route.size()] - _route[i])


## True on the inside of a tight bend at route sample `i`.
func _inner_bend(i: int, side: float) -> bool:
	var turn := _turns[i]
	return absf(turn) > TIGHT_TURN and side == -signf(turn)


func _in_flight(i: int, pad: int) -> bool:
	return _flight.x >= 0 and i >= _flight.x - pad and i <= _flight.y + pad


func _in_trench(i: int) -> bool:
	return _trench.w > _trench.x and i >= _trench.x - 1 and i <= _trench.w + 1


func _covered(i: int) -> bool:
	return _trench.z > _trench.y and i >= _trench.y - 1 and i <= _trench.z + 1


func _near_crossing(s: float, reach: float) -> bool:
	if _crossing < 0.0:
		return false
	return absf(fposmod(s - _crossing + _lap * 0.5, _lap) - _lap * 0.5) < reach


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _plan(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# --- Palette ------------------------------------------------------------------

## A copy of `source` with every palette as colours; missing palettes reuse
## its "colors", which default to FLOWERS.
static func _prepared_theme(source: Dictionary) -> Dictionary:
	var theme := source.duplicate()
	var base := _palette(source.get("colors", FLOWERS))
	theme["colors"] = base
	for key in PALETTE_KEYS:
		theme[key] = _palette(source[key]) if source.has(key) else base
	return theme


static func _palette(source: Variant) -> PackedColorArray:
	var colors := PackedColorArray()
	for value: Variant in source:
		colors.append(Color(value))
	return colors


## A lane's kinds with their cumulative weights, or [] when it has none.
static func _picks(weights: Dictionary) -> Array:
	var kinds: Array[StringName] = []
	var totals := PackedFloat32Array()
	var total := 0.0
	for kind: StringName in weights:
		total += float(weights[kind])
		kinds.append(kind)
		totals.append(total)
	return [] if kinds.is_empty() else [kinds, totals]


static func _hue(theme: Dictionary, key: String, rng: RandomNumberGenerator) -> Color:
	var colors: PackedColorArray = theme[key]
	return colors[rng.randi() % colors.size()]


## A flag colour for a waving fan.
static func _flag(theme: Dictionary, rng: RandomNumberGenerator) -> Color:
	return _hue(theme, "flags", rng)


static func _pose(rng: RandomNumberGenerator, cheer := 0.35, wave := 0.25) -> Kit.Pose:
	var roll := rng.randf()
	if roll < cheer:
		return Kit.Pose.CHEERING
	if roll < cheer + wave:
		return Kit.Pose.WAVING
	return Kit.Pose.STANDING


## A fan in a crowd: cheering and flag-waving fans get arms, and the rest the
## lighter standing figure.
static func _fan(kit: Kit, f: Transform3D, at: Vector3, yaw: float, rng: RandomNumberGenerator, theme: Dictionary,
		cheer := 0.35, wave := 0.25) -> void:
	var pose := _pose(rng, cheer, wave)
	if pose == Kit.Pose.STANDING:
		kit.figure(f, at, rng)
	else:
		kit.person(f, at, yaw, pose, rng, _flag(theme, rng))


# --- Rail props ---------------------------------------------------------------

func _build_barricade(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	_barrier(kit, f, rng, theme, false)


func _build_scrim(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	_barrier(kit, f, rng, theme, true)


## A steel crowd barrier with fans leaning on it; `scrim` adds a sponsor panel.
func _barrier(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary, scrim: bool) -> void:
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 1.02, 0), Vector3(2.4, 0.05, 0.05), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.2, 0), Vector3(2.4, 0.04, 0.04), STEEL, Kit.Finish.METAL)
	for x: float in [-1.17, 1.17]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.52, 0), Vector3(0.05, 1.04, 0.05), STEEL, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.02, 0), Vector3(0.06, 0.04, 0.72), STEEL, Kit.Finish.METAL)
	if scrim:
		var field := _hue(theme, "colors", rng)
		var trim := _hue(theme, "canvas", rng)
		kit.part(Kit.Kind.BOX, f, Vector3(0, 0.6, -0.03), Vector3(2.3, 0.72, 0.02), field)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.86, -0.045), Vector3(2.3, 0.1, 0.01), trim)
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(rng.randf_range(-0.6, 0.6), 0.55, -0.045), Vector3(0.36, 0.36, 0.01),
			trim)
	else:
		for n in 4:
			kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.84 + n * 0.56, 0.61, 0), Vector3(0.025, 0.8, 0.025), STEEL,
				Kit.Finish.METAL)
	var count := rng.randi_range(2, 3)
	for n in count:
		var at := Vector3((float(n) - (count - 1) * 0.5) * 0.75 + rng.randf_range(-0.1, 0.1), 0.0,
			rng.randf_range(0.42, 0.75))
		if n == 0:
			_fan(kit, f, at, rng.randf_range(-0.3, 0.3), rng, theme, 0.5, 0.35)
		else:
			kit.figure(f, at, rng)


func _build_hedge(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	var green := Kit.HEDGES[rng.randi() % Kit.HEDGES.size()]
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.36, 0), Vector3(3.5, 0.72, 0.8), green, Kit.Finish.LEAF)
	kit.part(Kit.Kind.BALL, f, Vector3(0, 0.72, 0), Vector3(3.56, 0.3, 0.86), green, Kit.Finish.LEAF)
	var bloom := FLOWERS[rng.randi() % FLOWERS.size()]
	for n in 5:
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(-1.4 + n * 0.7 + rng.randf_range(-0.12, 0.12), 0.84,
			rng.randf_range(-0.22, 0.22)), Vector3(0.3, 0.2, 0.3), bloom)


func _build_planters(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var box := _hue(theme, "trims", rng)
	for x: float in [-1.08, 0.0, 1.08]:
		kit.part(Kit.Kind.BOX, f, Vector3(x, 0.27, 0), Vector3(0.92, 0.54, 0.6), box)
		kit.part(Kit.Kind.BALL, f, Vector3(x, 0.66, 0), Vector3(0.82, 0.5, 0.56), Kit.HEDGES[1], Kit.Finish.LEAF)
		for k: float in [-0.22, 0.22]:
			kit.part(Kit.Kind.FINE_BALL, f, Vector3(x + k, 0.86, rng.randf_range(-0.12, 0.12)), Vector3(0.26, 0.2, 0.26),
				FLOWERS[rng.randi() % FLOWERS.size()])


## A row of fans at the lip of the trench, looking down at the road.
func _build_lipcrowd(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var count := rng.randi_range(4, 5)
	for n in count:
		var at := Vector3((float(n) - (count - 1) * 0.5) * 0.66 + rng.randf_range(-0.1, 0.1), 0.0,
			rng.randf_range(-0.15, 0.4))
		if n % 2 == 0:
			_fan(kit, f, at, rng.randf_range(-0.3, 0.3), rng, theme, 0.45, 0.35)
		else:
			kit.figure(f, at, rng)


# --- Near props ---------------------------------------------------------------

func _build_fans(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var count := rng.randi_range(3, 4)
	for n in count:
		var at := Vector3((float(n) - (count - 1) * 0.5) * 0.68 + rng.randf_range(-0.12, 0.12), 0.0,
			rng.randf_range(-0.2, 0.25))
		_fan(kit, f, at, rng.randf_range(-0.35, 0.35), rng, theme)


func _build_bench(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var wood := Kit.WOOD
	var iron := Kit.IRON
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.45, 0.05), Vector3(1.8, 0.07, 0.46), wood)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.78, 0.27), Vector3(1.8, 0.36, 0.06), wood)
	for x: float in [-0.8, 0.8]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.22, 0.05), Vector3(0.07, 0.44, 0.5), iron, Kit.Finish.METAL)
	var seats := rng.randi_range(1, 2)
	for n in seats:
		kit.person(f, Vector3(-0.45 + n * 0.9 + rng.randf_range(-0.1, 0.1), -0.06, 0.12), rng.randf_range(-0.2, 0.2),
			Kit.Pose.SEATED, rng)
	kit.part(Kit.Kind.BOX, f, Vector3(1.25, 0.42, 0.05), Vector3(0.42, 0.84, 0.42), _hue(theme, "trims", rng))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(1.25, 0.86, 0.05), Vector3(0.46, 0.05, 0.46), iron, Kit.Finish.METAL)


func _build_bikes(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	var iron := Kit.IRON
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.68, 0), Vector3(2.4, 0.05, 0.05), STEEL, Kit.Finish.METAL)
	for x: float in [-1.15, 1.15]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.34, 0), Vector3(0.05, 0.68, 0.05), STEEL, Kit.Finish.METAL)
	for n in 3:
		var x := -0.75 + n * 0.75
		var paint := Kit.OUTFITS[rng.randi() % Kit.OUTFITS.size()]
		for z: float in [-0.5, 0.5]:
			kit.part(Kit.Kind.FINE_BALL, f, Vector3(x, 0.34, z), Vector3(0.04, 0.66, 0.66), iron)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.55, 0), Vector3(0.05, 0.06, 0.95), paint, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.82, 0.3), Vector3(0.12, 0.05, 0.24), iron)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.92, -0.42), Vector3(0.5, 0.04, 0.04), iron, Kit.Finish.METAL)


func _build_picnic(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var wood := Kit.WOOD
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.74, 0), Vector3(1.8, 0.06, 0.8), wood)
	for z: float in [-0.62, 0.62]:
		kit.part(Kit.Kind.BOX, f, Vector3(0, 0.44, z), Vector3(1.8, 0.05, 0.3), wood)
	for x: float in [-0.75, 0.75]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.37, 0), Vector3(0.08, 0.74, 1.5), wood.darkened(0.2))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 1.2, 0), Vector3(0.05, 2.3, 0.05), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.ROOF, f, Vector3(0, 1.95, 0), Vector3(2.3, 0.45, 2.3), _hue(theme, "canvas", rng))
	var count := rng.randi_range(2, 3)
	for n in count:
		var near := n % 2 == 0
		var at := Vector3(-0.5 + n * 0.5, -0.06, -0.72 if near else 0.72)
		kit.person(f, at, PI if near else 0.0, Kit.Pose.SEATED, rng)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0.3, 0.82, 0), Vector3(0.4, 0.1, 0.3), _hue(theme, "colors", rng))


func _build_chairs(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for n in 3:
		var x := -1.0 + n * 1.0
		var cloth := _hue(theme, "canvas", rng)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.42, 0.05), Vector3(0.52, 0.06, 0.5), cloth)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.72, 0.32), Vector3(0.52, 0.56, 0.05), cloth, Kit.Finish.PAINT, 0.0,
			Basis(Vector3.RIGHT, -0.2))
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.21, 0.05), Vector3(0.5, 0.42, 0.04), Kit.IRON,
			Kit.Finish.METAL, 0.0, Basis(Vector3.RIGHT, 0.6))
		if n != 1 or rng.randf() < 0.5:
			kit.person(f, Vector3(x, -0.04, 0.1), rng.randf_range(-0.2, 0.2), Kit.Pose.SEATED, rng)
	kit.part(Kit.Kind.BOX, f, Vector3(-0.5, 0.2, -0.55), Vector3(0.62, 0.4, 0.4), _hue(theme, "colors", rng))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.5, 0.42, -0.55), Vector3(0.64, 0.05, 0.42), Color("#f2eee4"))


func _build_grill(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	kit.part(Kit.Kind.BALL, f, Vector3(-0.7, 0.85, 0), Vector3(0.62, 0.42, 0.62), DARK, Kit.Finish.METAL)
	for a in 3:
		var angle := TAU * a / 3.0
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.7 + cos(angle) * 0.2, 0.36, sin(angle) * 0.2),
			Vector3(0.04, 0.72, 0.04), DARK, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, f, Vector3(0.45, 0.37, 0.1), Vector3(1.2, 0.74, 0.6), _hue(theme, "canvas", rng))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0.45, 0.76, 0.1), Vector3(1.24, 0.04, 0.64), Color("#f2eee4"))
	for n in 2:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(0.2 + n * 0.5, 0.84, 0.1), Vector3(0.3, 0.12, 0.22),
			Kit.OUTFITS[rng.randi() % Kit.OUTFITS.size()])
	kit.figure(f, Vector3(-0.7, 0, 0.55), rng, CREAM_CLOTH)
	kit.figure(f, Vector3(0.6, 0, -0.6), rng)


func _build_balloons(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.08, 0), Vector3(0.24, 0.16, 0.24), DARK)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 1.1, 0), Vector3(0.012, 2.0, 0.012), Color("#e8e4da"))
	for n in 5:
		var angle := TAU * n / 5.0 + rng.randf()
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(cos(angle) * 0.24, 2.3 + rng.randf_range(-0.12, 0.22), sin(angle) * 0.24),
			Vector3(0.38, 0.46, 0.38), _hue(theme, "flags", rng))


func _build_feathers(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for x: float in [-0.75, 0.75]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.65, 0), Vector3(0.04, 3.3, 0.04), STEEL, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 0.05, 0), Vector3(0.36, 0.1, 0.36), DARK)
		kit.banner(f, Vector3(x + 0.33, 2.05, 0), Vector2(0.62, 2.3), _hue(theme, "colors", rng),
			_hue(theme, "canvas", rng), rng.randf() * TAU, 0.45, Basis(Vector3.UP, PI))


func _build_board(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var field := _hue(theme, "colors", rng)
	for z: float in [-0.18, 0.18]:
		var lean := Basis(Vector3.RIGHT, -signf(z) * 0.28)
		kit.part(Kit.Kind.BOX, f, Vector3(0, 0.6, z), Vector3(0.82, 1.15, 0.04), field, Kit.Finish.PAINT, 0.0, lean)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.86, -0.26), Vector3(0.7, 0.14, 0.01), Color("#f2eee4"),
		Kit.Finish.PAINT, 0.0, Basis(Vector3.RIGHT, 0.28))
	kit.part(Kit.Kind.FINE_BALL, f, Vector3(0, 0.5, -0.33), Vector3(0.34, 0.34, 0.01), _hue(theme, "canvas", rng),
		Kit.Finish.PAINT, 0.0, Basis(Vector3.RIGHT, 0.28))


func _build_cones(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	for n in 4:
		var at := Vector3(-1.2 + n * 0.8, 0, -0.2)
		kit.part(Kit.Kind.FINE_BOX, f, at + Vector3(0, 0.02, 0), Vector3(0.4, 0.04, 0.4), DARK)
		kit.part(Kit.Kind.ROOF, f, at, Vector3(0.3, 0.72, 0.3), Color("#f26b21"))
		kit.part(Kit.Kind.FINE_BOX, f, at + Vector3(0, 0.38, 0), Vector3(0.18, 0.08, 0.18), Color("#f4f1e8"))
	for n in 2:
		kit.figure(f, Vector3(-0.6 + n * 1.3, 0, 0.35), rng, HI_VIS[n % 2])


func _build_crates(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var wood := Kit.WOOD
	kit.part(Kit.Kind.BOX, f, Vector3(-0.5, 0.3, 0), Vector3(0.7, 0.6, 0.7), wood)
	kit.part(Kit.Kind.BOX, f, Vector3(0.25, 0.3, 0.1), Vector3(0.7, 0.6, 0.7), wood.darkened(0.12))
	kit.part(Kit.Kind.BOX, f, Vector3(-0.15, 0.9, 0.05), Vector3(0.62, 0.6, 0.62), wood.lightened(0.1))
	kit.part(Kit.Kind.BOX, f, Vector3(0.75, 0.5, -0.1), Vector3(0.5, 1.0, 0.55), _hue(theme, "colors", rng))
	for n in 3:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(0.75, 0.25 + n * 0.25, -0.38), Vector3(0.42, 0.03, 0.01), DARK)


func _build_posters(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for x: float in [-0.65, 0.65]:
		var lean := Basis(Vector3.RIGHT, -0.12)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x - 0.35, 0.6, 0.15), Vector3(0.04, 1.2, 0.04), Kit.WOOD)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x + 0.35, 0.6, 0.15), Vector3(0.04, 1.2, 0.04), Kit.WOOD)
		kit.part(Kit.Kind.BOX, f, Vector3(x, 1.35, 0.05), Vector3(1.0, 1.25, 0.04), Color("#f4f1e8"), Kit.Finish.PAINT,
			0.0, lean)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.86, 0.01), Vector3(0.9, 0.14, 0.01), _hue(theme, "colors", rng),
			Kit.Finish.PAINT, 0.0, lean)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x - 0.2, 1.4, 0.0), Vector3(0.4, 0.5, 0.01), _hue(theme, "canvas", rng),
			Kit.Finish.PAINT, 0.0, lean)
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x + 0.24, 1.25, 0.0), Vector3(0.34, 0.3, 0.01), _hue(theme, "flags", rng),
			Kit.Finish.PAINT, 0.0, lean)
	kit.figure(f, Vector3(rng.randf_range(-0.6, 0.6), 0, -0.4), rng)


func _build_robot(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var slate := Color("#2f4858")
	var accent := _hue(theme, "glows", rng)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.25, 0.1), Vector3(1.1, 0.5, 0.9), slate)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.46, -0.36), Vector3(1.12, 0.05, 0.02), accent, Kit.Finish.PAINT, 1.6)
	var body := Kit.OUTFITS[rng.randi() % 3 + 7]
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.62, 0.1), Vector3(0.7, 0.22, 0.6), DARK)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 1.0, 0.1), Vector3(0.5, 0.55, 0.38), body, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 1.45, 0.1), Vector3(0.36, 0.3, 0.3), body.lightened(0.2), Kit.Finish.METAL)
	for x: float in [-0.08, 0.08]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.47, -0.06), Vector3(0.06, 0.06, 0.02), accent, Kit.Finish.PAINT, 2.0)
	for x: float in [-0.32, 0.32]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.08, 0.0), Vector3(0.08, 0.5, 0.08), STEEL, Kit.Finish.METAL,
			0.0, Basis(Vector3.RIGHT, 0.6))
	kit.figure(f, Vector3(rng.randf_range(-0.7, 0.7), 0, -0.75), rng)


# --- Mid props ----------------------------------------------------------------

## A pop-up canopy over a trestle table with a vendor and customers.
func _build_canopy(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var canvas := _hue(theme, "canvas", rng)
	var trim := _hue(theme, "colors", rng)
	for x: float in [-1.45, 1.45]:
		for z: float in [-1.45, 1.45]:
			kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.15, z), Vector3(0.06, 2.3, 0.06), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.ROOF, f, Vector3(0, 2.28, 0), Vector3(3.1, 0.75, 3.1), canvas)
	for quarter in 4:
		var turn := Basis(Vector3.UP, quarter * PI * 0.5)
		kit.part(Kit.Kind.BOX, f, turn * Vector3(0, 2.16, -1.55), Vector3(3.1, 0.26, 0.03), trim, Kit.Finish.PAINT, 0.0,
			turn)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.38, -0.6), Vector3(2.4, 0.76, 0.7), trim)
	for n in 3:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.8 + n * 0.8, 0.86, -0.6), Vector3(0.42, 0.2, 0.3),
			Kit.OUTFITS[rng.randi() % Kit.OUTFITS.size()])
	kit.figure(f, Vector3(rng.randf_range(-0.6, 0.6), 0, 0.15), rng)
	for n in rng.randi_range(1, 2):
		kit.figure(f, Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-2.2, -1.6)), rng)


func _build_stall(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	kit.stall(f, _hue(theme, "canvas", rng), _hue(theme, "colors", rng), _hue(theme, "trims", rng), rng,
		rng.randi_range(1, 2))


## A food truck side-on to the road with its hatch open and a queue.
func _build_truck(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var body := _hue(theme, "canvas", rng)
	var accent := _hue(theme, "colors", rng)
	kit.part(Kit.Kind.BOX, f, Vector3(-0.5, 1.5, 0), Vector3(4.2, 2.1, 2.1), body)
	kit.part(Kit.Kind.BOX, f, Vector3(2.15, 1.15, 0), Vector3(1.3, 1.5, 2.0), body.darkened(0.1))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(2.3, 1.55, -1.01), Vector3(0.9, 0.55, 0.02), GLASS)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(2.81, 1.55, 0), Vector3(0.02, 0.6, 1.7), GLASS)
	kit.part(Kit.Kind.BOX, f, Vector3(-0.6, 1.75, -1.06), Vector3(2.4, 0.95, 0.03), DARK)
	kit.part(Kit.Kind.BOX, f, Vector3(-0.6, 2.42, -1.42), Vector3(2.7, 0.05, 0.8), accent, Kit.Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, -0.32))
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.6, 1.24, -1.16), Vector3(2.4, 0.06, 0.24), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(-0.5, 0.75, -1.06), Vector3(4.2, 0.22, 0.02), accent)
	kit.part(Kit.Kind.BOX, f, Vector3(-0.6, 2.85, 0), Vector3(2.2, 0.5, 0.12), accent)
	kit.part(Kit.Kind.FINE_BALL, f, Vector3(-0.6, 2.85, -0.08), Vector3(0.38, 0.38, 0.02), Color("#f4f1e8"))
	for x: float in [-1.9, 1.9]:
		for z: float in [-0.95, 0.95]:
			kit.part(Kit.Kind.FINE_BALL, f, Vector3(x, 0.38, z), Vector3(0.72, 0.72, 0.24), DARK)
	for n in rng.randi_range(2, 3):
		kit.figure(f, Vector3(-1.4 + n * 0.75 + rng.randf_range(-0.15, 0.15), 0, -2.1 - rng.randf() * 0.5), rng)
	kit.part(Kit.Kind.BOX, f, Vector3(1.4, 0.6, -1.9), Vector3(0.62, 1.2, 0.05), DARK)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(1.4, 0.75, -1.93), Vector3(0.5, 0.8, 0.01), Color("#f4f1e8"))


## A tailgate party: an estate car with the hatch up, a canopy and chairs.
func _build_tailgate(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var paint := CAR_PAINTS[rng.randi() % CAR_PAINTS.size()]
	var car := Transform3D(f.basis, f * Vector3(-1.4, 0, 0.8))
	kit.part(Kit.Kind.BOX, car, Vector3(0, 0.72, 0), Vector3(4.1, 0.78, 1.75), paint, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, car, Vector3(-0.25, 1.4, 0), Vector3(2.7, 0.62, 1.62), paint, Kit.Finish.METAL)
	for z: float in [-0.82, 0.82]:
		kit.part(Kit.Kind.FINE_BOX, car, Vector3(-0.25, 1.42, z), Vector3(2.4, 0.46, 0.02), GLASS)
	kit.part(Kit.Kind.FINE_BOX, car, Vector3(1.12, 1.4, 0), Vector3(0.02, 0.5, 1.5), GLASS)
	kit.part(Kit.Kind.BOX, car, Vector3(-1.85, 1.95, 0), Vector3(0.8, 0.05, 1.6), paint, Kit.Finish.METAL, 0.0,
		Basis(Vector3.BACK, -0.6))
	for x: float in [-1.35, 1.35]:
		for z: float in [-0.8, 0.8]:
			kit.part(Kit.Kind.FINE_BALL, car, Vector3(x, 0.34, z), Vector3(0.66, 0.66, 0.22), DARK)
	kit.part(Kit.Kind.FINE_BOX, car, Vector3(-1.9, 2.6, 0.6), Vector3(0.03, 1.5, 0.03), STEEL, Kit.Finish.METAL)
	kit.banner(car, Vector3(-1.9, 2.9, 0.6), Vector2(0.9, 0.6), _hue(theme, "flags", rng), _hue(theme, "colors", rng),
		rng.randf() * TAU, 0.8, Basis(Vector3.UP, PI * 0.5))
	var tent := Transform3D(f.basis, f * Vector3(1.9, 0, 0.2))
	var canvas := _hue(theme, "canvas", rng)
	for x: float in [-1.2, 1.2]:
		for z: float in [-1.2, 1.2]:
			kit.part(Kit.Kind.FINE_BOX, tent, Vector3(x, 1.1, z), Vector3(0.05, 2.2, 0.05), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.ROOF, tent, Vector3(0, 2.18, 0), Vector3(2.6, 0.6, 2.6), canvas)
	kit.part(Kit.Kind.BOX, tent, Vector3(0, 2.08, -1.3), Vector3(2.6, 0.22, 0.03), _hue(theme, "colors", rng))
	for n in 2:
		var x := -0.6 + n * 1.2
		kit.part(Kit.Kind.FINE_BOX, tent, Vector3(x, 0.42, 0), Vector3(0.52, 0.06, 0.5), canvas.darkened(0.2))
		kit.person(tent, Vector3(x, -0.04, 0.05), rng.randf_range(-0.3, 0.3), Kit.Pose.SEATED, rng)
	_fan(kit, f, Vector3(rng.randf_range(-0.5, 0.5), 0, -1.2), rng.randf_range(-0.5, 0.5), rng, theme, 0.5, 0.3)
	kit.part(Kit.Kind.BOX, f, Vector3(0.4, 0.2, -0.9), Vector3(0.6, 0.4, 0.4), _hue(theme, "colors", rng))


func _build_banners(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for n in 3:
		kit.banner_pole(f, Vector3(-3.0 + n * 3.0, 0, 0), 4.2, _hue(theme, "colors", rng), _hue(theme, "canvas", rng),
			rng.randf() * TAU)


## A three-tier bleacher packed with fans, open to the road.
func _build_bleacher(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var frame_color := Color("#5d646b")
	var plank := _hue(theme, "trims", rng)
	for tier in 3:
		var top := 0.45 + tier * 0.45
		var z := -0.5 + tier * 0.8
		kit.part(Kit.Kind.BOX, f, Vector3(0, top - 0.04, z), Vector3(6.0, 0.08, 0.5), plank)
		kit.part(Kit.Kind.BOX, f, Vector3(0, top * 0.5, z + 0.25), Vector3(6.0, top, 0.04), frame_color)
	for x: float in [-3.0, 3.0]:
		kit.part(Kit.Kind.BOX, f, Vector3(x, 0.7, 0.3), Vector3(0.08, 1.4, 2.4), frame_color, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 2.25, 1.45), Vector3(6.0, 0.05, 0.05), STEEL, Kit.Finish.METAL)
	for tier in 3:
		var top := 0.45 + tier * 0.45
		var z := -0.5 + tier * 0.8
		var seats := 6 - tier % 2
		for n in seats:
			var x := (float(n) - (seats - 1) * 0.5) * 0.92 + rng.randf_range(-0.12, 0.12)
			if rng.randf() < 0.3:
				kit.person(f, Vector3(x, top - 0.05, z + 0.05), rng.randf_range(-0.2, 0.2), _pose(rng, 0.6, 0.4), rng,
					_flag(theme, rng))
			else:
				kit.person(f, Vector3(x, top - 0.5, z + 0.1), rng.randf_range(-0.2, 0.2), Kit.Pose.SEATED, rng)


## An engineering expo display: a lit plinth with a robot arm, rover, solar
## car or gear sculpture, an info board and visitors.
func _build_expo(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var slate := Color("#2f4858")
	var gold := Color("#cfb991")
	var glow := _hue(theme, "glows", rng)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.14, 0.2), Vector3(3.2, 0.28, 2.4), slate)
	for z: float in [-1.0, 1.4]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.25, z - 0.0), Vector3(3.22, 0.04, 0.03), glow, Kit.Finish.PAINT, 1.8)
	var top := Transform3D(f.basis, f * Vector3(0, 0.28, 0.2))
	match rng.randi() % 4:
		0:
			var orange := Color("#e07a3a")
			kit.part(Kit.Kind.BOX, top, Vector3(0, 0.2, 0), Vector3(0.7, 0.4, 0.7), DARK, Kit.Finish.METAL)
			kit.part(Kit.Kind.BOX, top, Vector3(0.1, 0.85, 0), Vector3(0.26, 1.1, 0.26), orange, Kit.Finish.METAL, 0.0,
				Basis(Vector3.BACK, -0.35))
			kit.part(Kit.Kind.BOX, top, Vector3(0.55, 1.45, 0), Vector3(0.9, 0.22, 0.22), orange, Kit.Finish.METAL, 0.0,
				Basis(Vector3.BACK, 0.4))
			kit.part(Kit.Kind.FINE_BOX, top, Vector3(0.98, 1.2, 0), Vector3(0.06, 0.32, 0.18), STEEL, Kit.Finish.METAL)
			kit.part(Kit.Kind.FINE_BALL, top, Vector3(0.28, 1.28, 0), Vector3(0.28, 0.28, 0.28), DARK, Kit.Finish.METAL)
		1:
			kit.part(Kit.Kind.BOX, top, Vector3(0, 0.55, 0), Vector3(1.4, 0.35, 0.9), Color("#e6e2d6"), Kit.Finish.METAL)
			for x: float in [-0.55, 0.0, 0.55]:
				for z: float in [-0.52, 0.52]:
					kit.part(Kit.Kind.FINE_BALL, top, Vector3(x, 0.22, z), Vector3(0.36, 0.36, 0.14), DARK)
			kit.part(Kit.Kind.FINE_BOX, top, Vector3(0.45, 1.1, 0), Vector3(0.06, 0.8, 0.06), STEEL, Kit.Finish.METAL)
			kit.part(Kit.Kind.BOX, top, Vector3(0.45, 1.55, 0), Vector3(0.3, 0.16, 0.2), DARK, Kit.Finish.METAL)
			kit.part(Kit.Kind.BOX, top, Vector3(-0.3, 0.78, 0), Vector3(0.9, 0.04, 1.2), Color("#23345a"), Kit.Finish.METAL)
		2:
			kit.part(Kit.Kind.BOX, top, Vector3(0, 0.42, 0), Vector3(2.8, 0.2, 1.3), Color("#1f2f55"), Kit.Finish.METAL)
			kit.part(Kit.Kind.BOX, top, Vector3(0, 0.3, 0), Vector3(2.9, 0.12, 1.36), Color("#f2eee4"))
			kit.part(Kit.Kind.BALL, top, Vector3(0.3, 0.6, 0), Vector3(0.7, 0.36, 0.5), GLASS, Kit.Finish.METAL)
			for x: float in [-1.0, 1.0]:
				kit.part(Kit.Kind.FINE_BALL, top, Vector3(x, 0.18, -0.55), Vector3(0.36, 0.36, 0.1), DARK)
			kit.part(Kit.Kind.FINE_BALL, top, Vector3(-1.0, 0.18, 0.55), Vector3(0.36, 0.36, 0.1), DARK)
		_:
			var spin := Basis(Vector3.BACK, rng.randf() * TAU)
			kit.part(Kit.Kind.BALL, top, Vector3(0, 1.15, 0), Vector3(1.6, 1.6, 0.3), gold, Kit.Finish.METAL)
			kit.part(Kit.Kind.FINE_BALL, top, Vector3(0, 1.15, -0.1), Vector3(0.5, 0.5, 0.2), slate, Kit.Finish.METAL)
			for tooth in 10:
				var turn := spin * Basis(Vector3.BACK, TAU * tooth / 10.0)
				kit.part(Kit.Kind.BOX, top, Vector3(0, 1.15, 0) + turn * Vector3(0, 0.88, 0), Vector3(0.26, 0.26, 0.26),
					gold, Kit.Finish.METAL, 0.0, turn)
			kit.part(Kit.Kind.BOX, top, Vector3(0, 0.15, 0), Vector3(0.5, 0.3, 0.4), DARK)
	kit.part(Kit.Kind.BOX, f, Vector3(-1.95, 0.8, -0.2), Vector3(0.05, 1.6, 0.05), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, f, Vector3(-1.95, 1.3, -0.25), Vector3(0.7, 0.9, 0.04), gold)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(-1.95, 1.3, -0.28), Vector3(0.6, 0.7, 0.01), slate)
	for n in rng.randi_range(2, 3):
		kit.figure(f, Vector3(rng.randf_range(-1.3, 1.3), 0, rng.randf_range(-2.0, -1.3)), rng)


func _build_tree(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	kit.tree(f.origin, rng.randf_range(4.2, 6.2), rng.randf_range(2.6, 3.5), rng.randi_range(3, 4), rng.randi())


# --- Far props ----------------------------------------------------------------

## A long marquee with striped valances, tables and a crowd.
func _build_marquee(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var canvas := Color("#f4f1e8")
	var trim := _hue(theme, "colors", rng)
	for x: float in [-4.0, 0.0, 4.0]:
		for z: float in [-2.3, 2.3]:
			kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 1.3, z), Vector3(0.08, 2.6, 0.08), STEEL, Kit.Finish.METAL)
	kit.part(Kit.Kind.ROOF, f, Vector3(0, 2.6, 0), Vector3(8.4, 1.5, 4.8), canvas)
	for z: float in [-2.4, 2.4]:
		kit.part(Kit.Kind.BOX, f, Vector3(0, 2.45, z), Vector3(8.4, 0.34, 0.04), trim)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 1.25, 2.38), Vector3(8.4, 2.5, 0.04), canvas.darkened(0.06))
	for x: float in [-2.2, 2.2]:
		kit.part(Kit.Kind.BOX, f, Vector3(x, 0.38, 0.4), Vector3(2.2, 0.76, 0.8), Color("#f4f1e8"))
	for n in rng.randi_range(5, 7):
		kit.figure(f, Vector3(rng.randf_range(-3.8, 3.8), 0, rng.randf_range(-2.8, 1.6)), rng)
	for x: float in [-4.0, 4.0]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 4.3, 0), Vector3(0.04, 0.9, 0.04), STEEL, Kit.Finish.METAL)
		kit.banner(f, Vector3(x, 4.5, 0.3), Vector2(0.6, 0.45), _hue(theme, "flags", rng), trim, rng.randf() * TAU, 0.8,
			Basis(Vector3.UP, PI * 0.5))


func _build_flags(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for n in 3:
		var x := -2.6 + n * 2.6
		kit.part(Kit.Kind.BOX, f, Vector3(x, 3.5, 0), Vector3(0.1, 7.0, 0.1), STEEL, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(x, 7.08, 0), Vector3.ONE * 0.18, Kit.BRASS, Kit.Finish.METAL)
		kit.banner(f, Vector3(x + 0.8, 6.3, 0), Vector2(1.5, 1.0), _hue(theme, "flags", rng), _hue(theme, "colors", rng),
			rng.randf() * TAU, 1.0, Basis(Vector3.UP, PI))


func _build_grove(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	for n in 3:
		var at := f * Vector3(-3.0 + n * 3.0 + rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-1.2, 1.2))
		kit.tree(at, rng.randf_range(4.8, 7.0), rng.randf_range(2.8, 3.8), rng.randi_range(3, 4), rng.randi())
