extends Node3D
## Festival surroundings for the Engineering Mall battle loop. A lamp and
## seat-wall ring, a clipped hedge, covered stands, club tent pods and three
## rows of shade trees circle the road; diagonal walks and the south avenue
## lead out between the halls; the blank Mechanical Engineering walls get
## windows, storey bands and banners; the infield gets kiosks, benches and
## planters; the utility trench gets poster bays, pilasters, a coping and lip
## railings with bunting, and its covered gallery gets posters, bands and
## ceiling lights; and parkland and a campus horizon close the views beyond.
## PropKit batches every part in the per-kind cells of KIT_CELLS, so the
## camera culls the busy kinds by region, and nothing here collides.
## Coordinates are the arena's authored units: the arena scales itself to
## the world afterwards.

const PropKit := preload("res://map/dressing/prop_kit.gd")
const CampusHorizon := preload("res://map/campus_horizon.gd")

const BOX := PropKit.Kind.BOX
const FINE := PropKit.Kind.FINE_BOX
const PAINT := PropKit.Finish.PAINT
const METAL := PropKit.Finish.METAL
const STONE := PropKit.Finish.STONE

const STYLE := {
	"fields": ["#e7b95e", "#233548", "#36979c", "#bd6550"],
	"trims": ["#27333c", "#f3ddad", "#e7b95e"],
	"iron": "#27333c",
	"brass": "#b59050",
	"stone": "#d9c3a3",
	"lamp": "#ffe4a1",
	"glow": 0.9,
	"canvas": ["#f1e9d8", "#36979c", "#e7b95e", "#bd6550"],
	"dusk": false,
}
const JERSEYS := ["#e7b95e", "#1d1d1f", "#36979c", "#bd6550", "#f1e9d8"]
## Walk and avenue paving. The dressing shader darkens parts near the ground,
## so ground-level paint is brighter than it reads.
const PAVER := "#e6d6bc"
const KERB := "#cdb89a"
const TURF := "#567044"
const SEED := 52417

const LAWN := -0.09
const PATH_TOP := -0.05
const PAVING := Rect2(-14.75, -27.5, 29.5, 55.0)
const PAVING_TOP := 0.015
## Everything here stays inside this plot, which takes in every hall and
## mall context footprint; the horizon ring starts at its edge.
const PLOT := Rect2(-192.0, -184.0, 380.0, 400.0)

## The road circles the spine, the segment x = 0, |z| <= SPINE. Its outer
## footings end 36.68 from the spine and the inner ones start 17.32 from it;
## props keep half a metre further out.
const SPINE := 20.0
const OUTER_CLEAR := 37.18
const INNER_CLEAR := 16.82
const LAMP_RING := 39.7
const SEAT_RING := 41.4
const HEDGE_RING := 43.1
const POD_RING := 48.8
## Tree rows: distance from the spine, spacing and phase along the ring.
const TREE_ROWS := [Vector3(53.5, 12.0, 0.0), Vector3(63.0, 12.0, 6.0), Vector3(72.5, 12.5, 3.0)]
const PARK_START := 79.0
const PARK_CELL := 16.0
const INFIELD_LAMPS := 15.4

## Diagonal walks: spine end (z), bearing, start and end along the bearing.
const WALKS := [
	Vector4(20.0, PI * 0.25, 37.9, 58.0),
	Vector4(20.0, PI * 0.75, 37.9, 90.0),
	Vector4(-20.0, PI * 1.25, 37.9, 68.0),
	Vector4(-20.0, PI * 1.75, 37.9, 90.0),
]
const WALK_HALF := 2.2
## The avenue south through the festival gate.
const AVENUE := Rect2(-4.5, -98.0, 9.0, 40.0)
const GATE := Rect2(-16.0, -66.0, 32.0, 5.0)
const POSTS := [Vector2(14.38, -63.5), Vector2(-14.38, -63.5), Vector2(37.76, 14.25), Vector2(16.24, 14.25)]
const ARCH_POSTS := [Vector2(37.76, 14.25), Vector2(16.24, 14.25)]
## Covered stands: centre, direction to the road and length.
const STANDS := [
	[Vector2(41.9, 0.0), Vector2(-1.0, 0.0), 22.0],
	[Vector2(-41.9, 0.0), Vector2(1.0, 0.0), 22.0],
	[Vector2(0.0, 62.7), Vector2(0.0, -1.0), 18.0],
]
## Infield features the arena already builds.
const BOOTHS := [Vector2(10.6, 23.3), Vector2(-10.6, 23.3), Vector2(10.6, -22.2), Vector2(-10.6, -22.2)]
const MALL_TREES := [Vector2(11.0, 33.0), Vector2(-11.0, 33.0), Vector2(11.0, -33.0), Vector2(-11.0, -33.0)]
const FOUNTAIN := 10.6

## Blank Mechanical Engineering walls facing the loop: ends listed so that the
## span frame's -Z faces out of the wall, height, and whether to set props
## along the base.
const ME_FACES := [
	[Vector2(44.0, 35.8), Vector2(44.0, 18.7), 18.2, false],
	[Vector2(44.0, 18.7), Vector2(63.2, 3.0), 18.2, true],
	[Vector2(64.6, -1.2), Vector2(118.6, -45.5), 15.8, true],
]
## Mechanical Engineering's plan outline, tested exactly instead of the grid.
const ME_REGION := Rect2(40.0, -48.0, 136.0, 96.0)
const ME_OUTLINE := [
	Vector2(44.0, 35.8), Vector2(44.0, 18.7), Vector2(63.2, 3.0), Vector2(64.6, -1.2), Vector2(118.6, -45.5),
	Vector2(121.0, -48.0), Vector2(176.0, -48.0), Vector2(176.0, 48.0), Vector2(94.2, 47.0), Vector2(62.2, 41.4),
	Vector2(62.6, 39.2),
]
## The halls' plan footprints on a 4 m grid (cells any wall above 0.6 m
## touches), merged into rects; the last three are the bounds of the mall
## context halls at the west and east edges. Regenerate when they move.
const GRID_ORIGIN := Vector2(-192.0, -184.0)
const GRID_CELL := 4.0
const GRID_SIZE := Vector2i(95, 100)
const BUILDINGS := [
	Rect2(-188, 40, 24, 60), Rect2(-188, 192, 24, 16), Rect2(172, -88, 12, 52),
	Rect2(-116, -176, 96, 4), Rect2(-116, -172, 100, 4), Rect2(-116, -168, 104, 4), Rect2(-120, -164, 108, 4),
	Rect2(-120, -160, 112, 12), Rect2(48, -156, 16, 4), Rect2(4, -152, 12, 4), Rect2(44, -152, 24, 4),
	Rect2(-116, -148, 32, 4), Rect2(-44, -148, 32, 4), Rect2(0, -148, 20, 4), Rect2(36, -148, 36, 8),
	Rect2(-112, -144, 28, 4), Rect2(-80, -144, 16, 4), Rect2(-40, -144, 20, 4), Rect2(-8, -144, 28, 4),
	Rect2(-108, -140, 20, 4), Rect2(-84, -140, 36, 4), Rect2(-40, -140, 16, 4), Rect2(-12, -140, 36, 4),
	Rect2(36, -140, 40, 4), Rect2(-104, -136, 12, 4), Rect2(-88, -136, 44, 12), Rect2(-16, -136, 44, 4),
	Rect2(40, -136, 44, 4), Rect2(-16, -132, 48, 4), Rect2(44, -132, 40, 4), Rect2(-16, -128, 52, 4),
	Rect2(48, -128, 40, 8), Rect2(-88, -124, 56, 4), Rect2(-16, -124, 56, 4), Rect2(-88, -120, 60, 12),
	Rect2(-12, -120, 52, 4), Rect2(52, -120, 40, 4), Rect2(-12, -116, 56, 4), Rect2(56, -116, 40, 4),
	Rect2(-8, -112, 56, 4), Rect2(56, -112, 44, 4), Rect2(-84, -108, 64, 4), Rect2(-4, -108, 56, 4),
	Rect2(60, -108, 44, 4), Rect2(-80, -104, 64, 4), Rect2(-4, -104, 60, 4), Rect2(68, -104, 36, 4),
	Rect2(-76, -100, 60, 4), Rect2(0, -100, 60, 4), Rect2(68, -100, 48, 4), Rect2(-72, -96, 56, 8),
	Rect2(8, -96, 52, 8), Rect2(72, -96, 48, 4), Rect2(76, -92, 48, 4), Rect2(-68, -88, 52, 4), Rect2(8, -88, 48, 4),
	Rect2(88, -88, 84, 12), Rect2(-64, -84, 44, 4), Rect2(12, -84, 40, 4), Rect2(-60, -80, 32, 4),
	Rect2(12, -80, 32, 4), Rect2(-56, -76, 24, 4), Rect2(16, -76, 24, 4), Rect2(92, -76, 80, 4),
	Rect2(-52, -72, 16, 4), Rect2(20, -72, 16, 4), Rect2(96, -72, 76, 8), Rect2(-52, -68, 12, 4),
	Rect2(100, -64, 72, 4), Rect2(120, -60, 52, 12), Rect2(116, -48, 56, 4), Rect2(108, -44, 64, 4),
	Rect2(104, -40, 68, 4), Rect2(100, -36, 72, 4), Rect2(-108, -32, 8, 4), Rect2(96, -32, 40, 4),
	Rect2(-112, -28, 12, 4), Rect2(-76, -28, 4, 4), Rect2(88, -28, 52, 4), Rect2(-116, -24, 20, 4),
	Rect2(84, -24, 56, 4), Rect2(-120, -20, 28, 4), Rect2(-88, -20, 12, 4), Rect2(-72, -20, 8, 4),
	Rect2(80, -20, 64, 4), Rect2(-124, -16, 52, 4), Rect2(-68, -16, 4, 4), Rect2(76, -16, 72, 4),
	Rect2(-120, -12, 40, 4), Rect2(-68, -12, 8, 4), Rect2(72, -12, 80, 4), Rect2(-116, -8, 40, 4),
	Rect2(-60, -8, 8, 4), Rect2(64, -8, 92, 4), Rect2(-116, -4, 52, 4), Rect2(64, -4, 64, 4), Rect2(132, -4, 24, 4),
	Rect2(-112, 0, 48, 4), Rect2(60, 0, 100, 4), Rect2(-108, 4, 44, 4), Rect2(56, 4, 108, 4), Rect2(-104, 8, 36, 4),
	Rect2(52, 8, 108, 4), Rect2(-100, 12, 36, 4), Rect2(48, 12, 108, 4), Rect2(-96, 16, 32, 4), Rect2(40, 16, 112, 4),
	Rect2(-96, 20, 36, 4), Rect2(40, 20, 108, 4), Rect2(-92, 24, 36, 4), Rect2(44, 24, 104, 4), Rect2(-88, 28, 28, 4),
	Rect2(44, 28, 72, 8), Rect2(120, 28, 28, 4), Rect2(-84, 32, 20, 4), Rect2(124, 32, 24, 4), Rect2(-80, 36, 12, 4),
	Rect2(44, 36, 64, 4), Rect2(136, 36, 4, 4), Rect2(-76, 40, 4, 4), Rect2(60, 40, 36, 4), Rect2(76, 44, 20, 4),
	Rect2(132, 48, 8, 4), Rect2(100, 52, 8, 4), Rect2(128, 52, 12, 4), Rect2(100, 56, 44, 4), Rect2(84, 60, 60, 32),
	Rect2(16, 64, 12, 4), Rect2(32, 64, 8, 4), Rect2(16, 68, 60, 4), Rect2(16, 72, 64, 8), Rect2(8, 80, 72, 8),
	Rect2(16, 88, 64, 8), Rect2(92, 92, 52, 12), Rect2(8, 96, 72, 8), Rect2(-28, 104, 8, 4), Rect2(16, 104, 64, 4),
	Rect2(84, 104, 60, 4), Rect2(-32, 108, 12, 4), Rect2(8, 108, 72, 12), Rect2(84, 108, 28, 4),
	Rect2(128, 108, 12, 4), Rect2(-88, 112, 72, 4), Rect2(92, 112, 20, 8), Rect2(132, 112, 8, 4),
	Rect2(-88, 116, 56, 8), Rect2(-28, 116, 4, 4), Rect2(16, 120, 64, 4), Rect2(-88, 124, 52, 12),
	Rect2(8, 124, 72, 8), Rect2(16, 132, 64, 8), Rect2(-88, 136, 28, 4), Rect2(-76, 140, 16, 4), Rect2(8, 140, 72, 8),
	Rect2(-84, 144, 32, 20), Rect2(16, 148, 64, 8), Rect2(-116, 156, 16, 4), Rect2(16, 156, 24, 4),
	Rect2(-116, 160, 20, 8), Rect2(-88, 164, 40, 16), Rect2(-120, 168, 24, 24), Rect2(-84, 180, 36, 8),
	Rect2(-80, 188, 24, 4), Rect2(-124, 192, 28, 12), Rect2(-116, 204, 16, 4)
]

const CLAIM_CELL := 8.0
## PropKit batch cells per kind in authored units, in Kind order: box, round,
## roof, banner, fine part, fine round, trunk, crown, far trunk and far crown.
## Busy kinds batch in cells the camera frustum can cull; sparse ones (0) keep
## one batch, since each cell costs a draw wherever it shows.
const KIT_CELLS: Array[float] = [128.0, 128.0, 0.0, 0.0, 128.0, 128.0, 0.0, 64.0, 0.0, 256.0]

## The utility trench. Its walls run from the road edge up to GRADE; the wall
## kit stands at most 0.17 proud of them, keeps above the guardrail and under
## the coping, and leaves the covered gallery's open middle to the cameras.
const GRADE := -0.09
const GALLERY_X := Vector2(-35.1, -18.9)
const GALLERY_Z := 6.6
const GALLERY_BAYS := [-4.875, -1.625, 1.625, 4.875]
const RAIL_TOP := 0.72
const POSTER_LIFT := 0.85
const COPING_DROP := 0.18
const POSTER_BAY := 2.3
const LIP_RAILING := 0.75

var census := {}
## The PropKit.audit indices of the trench wall kit, which may stand proud of
## the trench walls into the road's footprint. Set only while auditing.
var trench_parts := Vector2i.ZERO

var _kit: PropKit
var _rng := RandomNumberGenerator.new()
var _occupied := PackedByteArray()
var _me_outline := PackedVector2Array()
var _claims := {}
var _blocks: Array[Rect2] = []
var _lanes: Array[Vector4] = []
var _pennants := 0


## Builds the surroundings under this node. `route` is the arena's road
## centreline in authored units and `edges` the offsets from it to the road's
## right edge (the left edge is the negative); `trench` is the range of route
## samples the utility trench's walls run between.
func build(route := PackedVector3Array(), edges := PackedVector3Array(), trench := Vector2i.ZERO) -> void:
	_rng.seed = SEED
	_kit = PropKit.new(STYLE)
	_kit.cells = KIT_CELLS
	var first := PropKit.audit.size()
	_trench(route, edges, trench)
	trench_parts = Vector2i(first, PropKit.audit.size())
	_rasterise()
	_stands()
	_walks()
	_avenue()
	_lamp_ring()
	_seat_walls()
	_hedges()
	_pods()
	_tree_rows()
	for face: Array in ME_FACES:
		_facade(face[0], face[1], face[2], face[3])
	_infield()
	_parkland()
	_kit.flush(self)
	census = _kit.census.duplicate(true)
	_horizon()


# --- Plan geometry -----------------------------------------------------------

## Plan distance from the spine the road circles.
static func spine_distance(p: Vector2) -> float:
	return Vector2(p.x, p.y - clampf(p.y, -SPINE, SPINE)).length()


static func ring_length(d: float) -> float:
	return 4.0 * SPINE + TAU * d


## The point `s` along the ring `d` from the spine, with its outward normal:
## x, z, normal x, normal z. The ring starts at the south end of the east side
## and runs the way the karts drive.
static func ring_point(d: float, s: float) -> Vector4:
	var t := fposmod(s, ring_length(d))
	var straight := 2.0 * SPINE
	var arc := PI * d
	if t < straight:
		return Vector4(d, -SPINE + t, 1.0, 0.0)
	t -= straight
	if t < arc:
		var angle := t / d
		return Vector4(d * cos(angle), SPINE + d * sin(angle), cos(angle), sin(angle))
	t -= arc
	if t < straight:
		return Vector4(-d, SPINE - t, -1.0, 0.0)
	t -= straight
	var turn := PI + t / d
	return Vector4(d * cos(turn), -SPINE + d * sin(turn), cos(turn), sin(turn))


## Plan polygons the arena's grass cover keeps out of: the infield paving, the
## walks and the avenue.
static func lawn_cutouts() -> Array[PackedVector2Array]:
	var cutouts: Array[PackedVector2Array] = [_rectangle(PAVING)]
	for walk: Vector4 in WALKS:
		var origin := Vector2(0.0, walk.x)
		var along := Vector2.from_angle(walk.y)
		var across := Vector2(-along.y, along.x) * (WALK_HALF + 0.3)
		var a := origin + along * walk.z
		var b := origin + along * walk.w
		cutouts.append(PackedVector2Array([a - across, b - across, b + across, a + across]))
	cutouts.append(_rectangle(AVENUE.grow(0.3)))
	return cutouts


static func _rectangle(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end,
		Vector2(bounds.position.x, bounds.end.y)])


func _rasterise() -> void:
	_occupied.resize(GRID_SIZE.x * GRID_SIZE.y)
	_occupied.fill(0)
	for rect: Rect2 in BUILDINGS:
		var first := Vector2i(((rect.position - GRID_ORIGIN) / GRID_CELL).round())
		var last := Vector2i(((rect.end - GRID_ORIGIN) / GRID_CELL).round())
		for row in range(maxi(first.y, 0), mini(last.y, GRID_SIZE.y)):
			for column in range(maxi(first.x, 0), mini(last.x, GRID_SIZE.x)):
				var centre := GRID_ORIGIN + (Vector2(column, row) + Vector2(0.5, 0.5)) * GRID_CELL
				if not ME_REGION.has_point(centre):
					_occupied[row * GRID_SIZE.x + column] = 1
	_me_outline = PackedVector2Array(ME_OUTLINE)


## True when a disc of radius `r` at `p` keeps half a metre clear of the halls.
func _building_free(p: Vector2, r: float) -> bool:
	var reach := r + 0.5
	var box := Rect2(p - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
	if box.intersects(ME_REGION):
		if Geometry2D.is_point_in_polygon(p, _me_outline):
			return false
		for i in _me_outline.size():
			var a := _me_outline[i]
			var b := _me_outline[(i + 1) % _me_outline.size()]
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < reach:
				return false
	var first := Vector2i(((box.position - GRID_ORIGIN) / GRID_CELL).floor())
	var last := Vector2i(((box.end - GRID_ORIGIN) / GRID_CELL).floor())
	for row in range(maxi(first.y, 0), mini(last.y, GRID_SIZE.y - 1) + 1):
		for column in range(maxi(first.x, 0), mini(last.x, GRID_SIZE.x - 1) + 1):
			if _occupied[row * GRID_SIZE.x + column] == 1:
				return false
	return true


## Clearance query for CampusHorizon's belt trees.
func _context_clear(point: Vector2, clearance: float, _paving := true) -> bool:
	return _building_free(point, clearance)


## Outside the road's footings, inside the plot, off the gate and arch posts
## and clear of the halls. Tall props also keep out from under the gate.
func _outer_clear(p: Vector2, r: float, tall := true) -> bool:
	if spine_distance(p) < OUTER_CLEAR + r or not PLOT.grow(-r).has_point(p):
		return false
	for post: Vector2 in POSTS:
		if p.distance_to(post) < 1.4 + r:
			return false
	if tall and GATE.grow(r).has_point(p):
		return false
	return _building_free(p, r)


func _free(p: Vector2, r: float, tall := true, lanes := true) -> bool:
	return _outer_clear(p, r, tall) and not _claimed(p, r) and not (lanes and _on_lane(p, r))


func _claim(p: Vector2, r: float) -> void:
	var key := Vector2i((p / CLAIM_CELL).floor())
	if not _claims.has(key):
		_claims[key] = []
	(_claims[key] as Array).append(Vector3(p.x, p.y, r))


func _claimed(p: Vector2, r: float) -> bool:
	for block in _blocks:
		if block.grow(r).has_point(p):
			return true
	var key := Vector2i((p / CLAIM_CELL).floor())
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var bucket: Array = _claims.get(key + Vector2i(dx, dz), [])
			for claim: Vector3 in bucket:
				if Vector2(claim.x, claim.y).distance_to(p) < claim.z + r:
					return true
	return false


func _on_lane(p: Vector2, r: float) -> bool:
	for lane in _lanes:
		var closest := Geometry2D.get_closest_point_to_segment(p, Vector2(lane.x, lane.y), Vector2(lane.z, lane.w))
		if closest.distance_to(p) < WALK_HALF + r:
			return true
	return false


## A ground frame at `p` whose -Z faces `toward`.
func _frame(p: Vector2, toward: Vector2, y := LAWN) -> Transform3D:
	return PropKit.facing_frame(Vector3(p.x, y, p.y), Vector3(toward.x, 0.0, toward.y))


func _ground(p: Vector2) -> float:
	return PAVING_TOP if PAVING.has_point(p) else LAWN


static func _xz(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


# --- Stands, walks and the avenue --------------------------------------------

func _stands() -> void:
	for index in STANDS.size():
		var stand: Array = STANDS[index]
		var centre: Vector2 = stand[0]
		var toward: Vector2 = stand[1]
		var length: float = stand[2]
		var frame := _frame(centre, toward)
		_kit.bleacher(frame, length, 3, _rng, JERSEYS, 0.55)
		_canopy(frame, length, 2.7, index)
		# Keep the ring props off the stand, its front aisle and the lawn behind.
		var across := Vector2(-toward.y, toward.x)
		var block := Rect2(centre, Vector2.ZERO)
		for x: float in [-length * 0.5 - 0.6, length * 0.5 + 0.6]:
			for z: float in [-1.5, 6.7]:
				block = block.expand(centre + across * x - toward * z)
		_blocks.append(block)


## A sloped shade roof over a bleacher `depth` deep: posts on the front wall
## and behind the back rail, beams and rafters under striped canvas, and a
## valance facing the road.
func _canopy(frame: Transform3D, length: float, depth: float, slot: int) -> void:
	var fields: Array = STYLE.fields
	var canvas: Array = STYLE.canvas
	var field := Color(fields[slot % fields.size()])
	var cream := Color(canvas[0])
	var iron := Color(STYLE.iron)
	# The roof underside runs from (z, y) = front to back.
	var front := Vector2(-0.6, 4.75)
	var back := Vector2(depth + 0.5, 5.65)
	var run := back.x - front.x
	var rise := back.y - front.y
	var slope := sqrt(run * run + rise * rise)
	var pitch := Basis(Vector3.RIGHT, -atan2(rise, run))
	var normal := Vector3(0.0, run, -rise) / slope
	var underside := func(z: float) -> float: return front.y + rise * (z - front.x) / run
	var bays := maxi(2, roundi(length / 5.5))
	var back_z := depth + 0.15
	for n in bays + 1:
		var x := -length * 0.5 + n * length / bays
		var front_top: float = underside.call(0.0)
		var back_top: float = underside.call(back_z)
		_kit.part(BOX, frame, Vector3(x, (0.7 + front_top) * 0.5, 0.0), Vector3(0.14, front_top - 0.7, 0.14), iron, METAL)
		_kit.part(BOX, frame, Vector3(x, back_top * 0.5, back_z), Vector3(0.14, back_top, 0.14), iron, METAL)
		var middle := Vector3(x, (front.y + back.y) * 0.5, (front.x + back.x) * 0.5) - normal * 0.07
		_kit.part(BOX, frame, middle, Vector3(0.1, 0.14, slope), iron, METAL, 0.0, pitch)
	for z: float in [0.0, back_z]:
		var y: float = underside.call(z) - 0.13
		_kit.part(BOX, frame, Vector3(0.0, y, z), Vector3(length + 0.3, 0.14, 0.14), iron, METAL)
	var strips := maxi(2, roundi((length + 0.6) / 1.4))
	var width := (length + 0.6) / strips
	var centre := Vector3(0.0, (front.y + back.y) * 0.5, (front.x + back.x) * 0.5) + normal * 0.03
	for n in strips:
		var at := centre + Vector3(-(length + 0.6) * 0.5 + (n + 0.5) * width, 0.0, 0.0)
		_kit.part(BOX, frame, at, Vector3(width + 0.01, 0.06, slope + 0.1), cream if n % 2 == 0 else field, PAINT, 0.0,
			pitch)
	_kit.part(BOX, frame, Vector3(0.0, 4.6, -0.63), Vector3(length + 0.9, 0.42, 0.08), field)
	_kit.part(FINE, frame, Vector3(0.0, 4.44, -0.68), Vector3(length + 0.9, 0.07, 0.02), cream)


func _walks() -> void:
	for index in WALKS.size():
		var walk: Vector4 = WALKS[index]
		var origin := Vector2(0.0, walk.x)
		var along := Vector2.from_angle(walk.y)
		var end := walk.w
		var t := walk.z
		while t <= walk.w:
			if not _building_free(origin + along * t, WALK_HALF + 1.0):
				end = t - 3.0
				break
			t += 2.0
		if end - walk.z < 8.0:
			continue
		var a := origin + along * walk.z
		var b := origin + along * end
		_lanes.append(Vector4(a.x, a.y, b.x, b.y))
		_path(a, b, WALK_HALF)
		_walk_furniture(a, along, end - walk.z, index)


## A paved path from `a` to `b` with limestone edges.
func _path(a: Vector2, b: Vector2, half: float) -> void:
	var frame := PropKit.span_frame(_xz(a, LAWN), _xz(b, LAWN))
	var length := a.distance_to(b)
	_kit.part(FINE, frame, Vector3(0.0, 0.0, 0.0), Vector3(length, 0.08, half * 2.0), Color(PAVER))
	for side: float in [-1.0, 1.0]:
		_kit.part(FINE, frame, Vector3(0.0, 0.02, side * (half + 0.05)), Vector3(length, 0.08, 0.18), Color(KERB), STONE)


func _walk_furniture(start: Vector2, along: Vector2, length: float, index: int) -> void:
	var across := Vector2(-along.y, along.x)
	# A lamp pair marks the head of the walk, then lamps alternate sides.
	for side: float in [-1.0, 1.0]:
		var p := start + along * 1.0 + across * side * 3.2
		if _outer_clear(p, 0.6) and not _claimed(p, 0.6):
			_kit.lamp(_frame(p, -across * side), index * 2 + int(side > 0.0), true)
			_claim(p, 2.0)
	var u := 15.0
	var lamp := 0
	while u < length - 2.0:
		var side := 1.0 if lamp % 2 == 0 else -1.0
		var p := start + along * u + across * side * 3.2
		if _outer_clear(p, 0.6) and not _claimed(p, 0.6):
			_kit.lamp(_frame(p, -across * side), index + lamp, true)
			_claim(p, 0.6)
		u += 14.0
		lamp += 1
	# Benches and amenities face the walk from the side opposite the lamps.
	var rolls := [0, 7, 7, 4, 8, 6, 5]
	u = 8.0
	var item := 0
	while u < length - 2.0:
		var side := -1.0 if item % 2 == 0 else 1.0
		var p := start + along * u + across * side * 3.4
		if _outer_clear(p, 1.0) and not _claimed(p, 1.0):
			_kit.amenity(_frame(p, -across * side), rolls[(item + index) % rolls.size()], _rng)
			_claim(p, 1.0)
		u += 14.0
		item += 1
	# Students walking the path.
	u = 12.0
	while u < length - 2.0:
		var heading := along if _rng.randf() < 0.5 else -along
		var offset := _rng.randf_range(-0.8, 0.8)
		var frame := _frame(start + along * u + across * offset, heading, PATH_TOP)
		for n in _rng.randi_range(2, 3):
			_kit.person(frame, Vector3((n - 1) * 0.62, 0.0, _rng.randf_range(-0.2, 0.2)), 0.0, 0, _rng)
		u += 16.0


func _avenue() -> void:
	_blocks.append(AVENUE.grow(0.5))
	var north := Vector2(0.0, AVENUE.end.y)
	var south := Vector2(0.0, AVENUE.position.y)
	_path(south, north, AVENUE.size.x * 0.5)
	for z: float in [-66.0, -78.0, -90.0]:
		for side: float in [-1.0, 1.0]:
			var lamp := Vector2(side * 6.0, z)
			if _outer_clear(lamp, 0.6, false) and not _claimed(lamp, 0.6):
				_kit.lamp(_frame(lamp, Vector2(-side, 0.0)), roundi(z) + int(side > 0.0), true)
				_claim(lamp, 0.6)
			var bench := Vector2(side * 5.6, z - 6.0)
			if _outer_clear(bench, 0.9, false) and not _claimed(bench, 0.9):
				_kit.amenity(_frame(bench, Vector2(-side, 0.0)), 7 if side > 0.0 else 0, _rng)
				_claim(bench, 0.9)
		for x: float in [-15.0, -9.0, 9.0, 15.0]:
			var tree := Vector2(x, z - 4.0)
			var spread := _rng.randf_range(5.5, 7.0)
			var total := _rng.randf_range(9.5, 12.0)
			var tree_seed := _rng.randi()
			if _outer_clear(tree, 1.2) and not _claimed(tree, 1.2) and _building_free(tree, spread * 0.55):
				_kit.tree(_xz(tree, LAWN), total - 0.55 * spread, spread, 3, tree_seed, 0.26, true)
				_claim(tree, 1.2)
	for z: float in [-70.0, -86.0]:
		var heading := Vector2(0.0, 1.0) if z < -80.0 else Vector2(0.0, -1.0)
		var frame := _frame(Vector2(_rng.randf_range(-2.0, 2.0), z), heading, PATH_TOP)
		for n in 3:
			_kit.person(frame, Vector3((n - 1) * 0.62, 0.0, _rng.randf_range(-0.2, 0.2)), 0.0, 0, _rng)


# --- Rings around the road ---------------------------------------------------

func _lamp_ring() -> void:
	var length := ring_length(LAMP_RING)
	var count := roundi(length / 12.0)
	for n in count:
		var ring := ring_point(LAMP_RING, (n + 0.5) * length / count)
		var p := Vector2(ring.x, ring.y)
		if not _free(p, 0.6):
			continue
		_kit.lamp(_frame(p, -Vector2(ring.z, ring.w)), n, true)
		_claim(p, 0.6)


func _seat_walls() -> void:
	var length := ring_length(SEAT_RING)
	var s := 1.5
	while s + 6.0 < length:
		var a := ring_point(SEAT_RING, s)
		var m := ring_point(SEAT_RING, s + 3.0)
		var b := ring_point(SEAT_RING, s + 6.0)
		var ends: Array[Vector2] = [Vector2(a.x, a.y), Vector2(m.x, m.y), Vector2(b.x, b.y)]
		var clear := true
		for p in ends:
			clear = clear and _free(p, 0.5, false)
		if clear:
			# Reversed ends put the span frame's -Z, where the sitters face, toward the road.
			_kit.seat_wall(_xz(ends[2], LAWN), _xz(ends[0], LAWN), _rng, 0.3)
			for p in ends:
				_claim(p, 0.4)
		s += 8.4


func _hedges() -> void:
	var length := ring_length(HEDGE_RING)
	var count := floori(length / 4.0)
	for n in count:
		var a := ring_point(HEDGE_RING, n * length / count)
		var b := ring_point(HEDGE_RING, (n + 1) * length / count)
		var p := Vector2(a.x, a.y)
		var q := Vector2(b.x, b.y)
		if not (_free(p, 0.55, false) and _free(q, 0.55, false) and _free((p + q) * 0.5, 0.55, false)):
			continue
		var hedges := PropKit.HEDGES
		_kit.hedge(_xz(p, LAWN), _xz(q, LAWN), 1.2, Color(hedges[n % hedges.size()]), n % 3 == 0)


func _pods() -> void:
	var length := ring_length(POD_RING)
	var s := 8.0
	var kind := 0
	while s < length:
		var placed := false
		for shift: float in [0.0, 5.0, -5.0, 10.0]:
			var ring := ring_point(POD_RING, s + shift)
			var p := Vector2(ring.x, ring.y)
			var tangent := Vector2(-ring.w, ring.z)
			var spots: Array[Vector2] = [p, p + tangent * 4.0, p - tangent * 4.0]
			var clear := true
			for spot in spots:
				clear = clear and _free(spot, 3.0)
			if not clear:
				continue
			for spot in spots:
				_claim(spot, 3.0)
			_pod(_frame(p, -Vector2(ring.z, ring.w)), kind)
			kind += 1
			placed = true
			break
		s += 35.0 if placed else 12.0


## A festival pod about 12 m wide facing the road: tents, a kiosk with flags
## and picnic tables, or a bike rack and a crowd.
func _pod(frame: Transform3D, kind: int) -> void:
	match kind % 4:
		0:
			for n in 3:
				_kit.tent(frame.translated_local(Vector3((n - 1) * 3.9, 0.0, 0.0)), n + kind, _rng)
		1:
			_kit.kiosk(frame.translated_local(Vector3(-3.0, 0.0, 0.6)), kind, _rng)
			_kit.flag_pair(frame.translated_local(Vector3(1.6, 0.0, 1.8)), kind, _rng)
			_kit.picnic_table(frame.translated_local(Vector3(2.2, 0.0, -0.8)), _rng)
			_kit.picnic_table(frame.translated_local(Vector3(4.6, 0.0, 0.4)), _rng)
		2:
			for n in 2:
				_kit.tent(frame.translated_local(Vector3(-4.0 + n * 3.9, 0.0, 0.0)), n + kind, _rng)
			_kit.bike_rack(frame.translated_local(Vector3(3.6, 0.0, 0.8)), _rng)
			_kit.crowd(frame.translated_local(Vector3(3.4, 0.0, -1.6)), 4, _rng)
		_:
			_kit.kiosk(frame.translated_local(Vector3(0.0, 0.0, 0.6)), kind, _rng)
			for x: float in [-3.6, 3.6]:
				_kit.picnic_table(frame.translated_local(Vector3(x, 0.0, 0.0)), _rng)
			_kit.picnic_table(frame.translated_local(Vector3(-4.6, 0.0, 1.8)), _rng)
			for x: float in [-1.9, 1.9]:
				_kit.planter(frame, Vector3(x, 0.0, -2.2), _rng)


func _tree_rows() -> void:
	for row_index in TREE_ROWS.size():
		var row: Vector3 = TREE_ROWS[row_index]
		var length := ring_length(row.x)
		var count := floori(length / row.y)
		for n in count:
			# Draw every number first so rejections do not reshuffle the rest.
			var d := row.x + _rng.randf_range(-1.5, 1.5)
			var s := row.z + n * length / count + _rng.randf_range(-2.0, 2.0)
			var total := _rng.randf_range(10.0, 14.4)
			var spread := _rng.randf_range(6.0, 8.4)
			var lobes := _rng.randi_range(3, 4)
			var tree_seed := _rng.randi()
			var ring := ring_point(d, s)
			var p := Vector2(ring.x, ring.y)
			if not (_free(p, 1.5) and _building_free(p, spread * 0.55)):
				continue
			_kit.tree(_xz(p, LAWN), total - 0.55 * spread, spread, lobes, tree_seed, 0.26, row_index < 2)
			_claim(p, 1.5)


# --- Facades and the infield -------------------------------------------------

## Windows, storey bands, a plinth, a cornice and tall banners on a blank hall
## wall from `a` to `b`, with benches, racks and planters along its base.
func _facade(a: Vector2, b: Vector2, height: float, base_items: bool) -> void:
	var frame := PropKit.span_frame(_xz(a, LAWN), _xz(b, LAWN))
	var length := a.distance_to(b)
	var stone := Color(STYLE.stone)
	var fields: Array = STYLE.fields
	var trims: Array = STYLE.trims
	_kit.part(BOX, frame, Vector3(0.0, 0.45, -0.07), Vector3(length, 0.9, 0.14), stone.darkened(0.12), STONE)
	var floors := 0
	while 2.02 + 3.44 * floors + 0.875 <= height - 0.7:
		floors += 1
	for f in range(1, floors):
		_kit.part(BOX, frame, Vector3(0.0, 0.3 + 3.44 * f, -0.05), Vector3(length, 0.2, 0.1), stone, STONE)
	_kit.part(BOX, frame, Vector3(0.0, height - 0.35, -0.15), Vector3(length + 0.2, 0.5, 0.3), stone.lightened(0.05), STONE)
	var columns := maxi(1, floori(length / 3.55))
	var step := length / columns
	for column in columns:
		var x := -length * 0.5 + (column + 0.5) * step
		for f in floors:
			_kit.window(frame, Vector3(x, 2.02 + 3.44 * f, 0.0), Vector2(1.9, 1.75), _rng.randf() < 0.22)
	for column in range(3, columns, 3):
		var x := -length * 0.5 + column * step
		var slot := column / 3
		_kit.cloth(frame, Vector3(x, 7.6, -0.3), Vector2(1.15, 5.2), Color(fields[slot % fields.size()]),
			Color(trims[slot % trims.size()]), slot * 0.9, 0.12, true)
		_kit.part(FINE, frame, Vector3(x, 10.28, -0.17), Vector3(1.3, 0.06, 0.34), Color(STYLE.iron), METAL)
	if not base_items:
		return
	var rolls := [4, 5, 0, 7, 5, 4, 8]
	var item := 0
	var u := 3.0
	while u < length - 2.0:
		var at := frame * Vector3(-length * 0.5 + u, 0.0, -1.4)
		var p := Vector2(at.x, at.z)
		if _free(p, 1.0):
			_kit.amenity(frame.translated_local(Vector3(-length * 0.5 + u, 0.0, -1.4)), rolls[item % rolls.size()], _rng)
			_claim(p, 1.0)
			item += 1
		u += 6.0


func _infield() -> void:
	var length := ring_length(INFIELD_LAMPS)
	var count := roundi(length / 10.0)
	for n in count:
		var ring := ring_point(INFIELD_LAMPS, (n + 0.5) * length / count)
		var p := Vector2(ring.x, ring.y)
		if not _infield_clear(p, 0.6):
			continue
		# Banners hang toward the road.
		_kit.lamp(_frame(p, Vector2(ring.z, ring.w), _ground(p)), n + 1, true)
		_claim(p, 0.6)
	for side: float in [-1.0, 1.0]:
		var kiosk := Vector2(side * 13.0, 0.0)
		if _infield_clear(kiosk, 1.2):
			_kit.kiosk(_frame(kiosk, Vector2(side, 0.0), _ground(kiosk)), 2 + int(side > 0.0), _rng)
			_claim(kiosk, 1.2)
		for z: float in [-6.0, 6.0]:
			var bench := Vector2(side * 13.0, z)
			if _infield_clear(bench, 1.0):
				_kit.amenity(_frame(bench, Vector2(side, 0.0), _ground(bench)), 7 if z > 0.0 else 0, _rng)
				_claim(bench, 1.0)
		for z: float in [-17.0, -11.0, 11.0, 17.0]:
			var planter := Vector2(side * 14.3, z)
			if _infield_clear(planter, 0.5):
				_kit.planter(_frame(planter, Vector2(side, 0.0), _ground(planter)), Vector3.ZERO, _rng)
				_claim(planter, 0.5)
		var flags := Vector2(0.0, side * 33.0)
		if _infield_clear(flags, 1.8):
			_kit.flag_pair(_frame(flags, Vector2(0.0, side), _ground(flags)), 1 + int(side > 0.0), _rng)
			_claim(flags, 1.8)


## Inside the inner footings and clear of the fountain, its fins, the club
## booths, the mall trees and the landing arch posts.
func _infield_clear(p: Vector2, r: float) -> bool:
	if spine_distance(p) > INNER_CLEAR - r or p.length() < FOUNTAIN + r:
		return false
	for side in 4:
		var axis := Vector2.from_angle(PI * 0.25 + TAU * side / 4.0)
		if Geometry2D.get_closest_point_to_segment(p, axis * 10.2, axis * 18.2).distance_to(p) < 0.8 + r:
			return false
	for booth: Vector2 in BOOTHS:
		if p.distance_to(booth) < 4.5 + r:
			return false
	for tree: Vector2 in MALL_TREES:
		if p.distance_to(tree) < 3.0 + r:
			return false
	for post: Vector2 in ARCH_POSTS:
		if p.distance_to(post) < 1.5 + r:
			return false
	return not _claimed(p, r)


# --- The utility trench ------------------------------------------------------

func _trench(route: PackedVector3Array, edges: PackedVector3Array, span: Vector2i) -> void:
	var count := route.size()
	if count == 0 or edges.size() != count or span.y <= span.x:
		return
	for side: float in [-1.0, 1.0]:
		var wall := PackedVector3Array()
		var inward := PackedVector3Array()
		for i in range(span.x, span.y + 1):
			var edge := edges[i % count] * side
			wall.append(route[i % count] + edge)
			inward.append(Vector3(-edge.x, 0.0, -edge.z).normalized())
		_trench_wall(wall, inward, 0 if side > 0.0 else 2)
		_gallery_wall(wall, inward, 1 if side > 0.0 else 3)
	_gallery_ceiling()


## Poster bays between pilasters, sconces, a limestone coping and a railing
## with bunting on the lip along one open wall. `wall` holds the road edge
## points, each at its road height, and `inward` the directions into the
## trench there.
func _trench_wall(wall: PackedVector3Array, inward: PackedVector3Array, slot: int) -> void:
	var stone := Color(STYLE.stone)
	var normals: Array[Vector3] = []
	for k in wall.size() - 1:
		var a := wall[k]
		var b := wall[k + 1]
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var length := along.length()
		var n := Vector3(-along.z, 0.0, along.x) / maxf(length, 0.001)
		if n.dot(inward[k] + inward[k + 1]) < 0.0:
			n = -n
		normals.append(n)
		if length < 0.5:
			continue
		for piece in _open_pieces(a, b):
			var coping := _deeper(a, b, piece, 0.95)
			if coping.y - coping.x > 0.01:
				var middle := a.lerp(b, (coping.x + coping.y) * 0.5)
				var frame := PropKit.facing_frame(Vector3(middle.x, 0.0, middle.z), n)
				_kit.part(BOX, frame, Vector3(0.0, GRADE - 0.065, 0.125),
					Vector3((coping.y - coping.x) * length + 0.3, 0.23, 0.45), stone.lightened(0.08), STONE)
			slot = _poster_bays(a, b, n, length, piece, slot)
		var lip := _deeper(a, b, Vector2(0.0, 1.0), 0.5)
		if lip.y - lip.x > 0.01:
			var from := a.lerp(b, lip.x) - n * LIP_RAILING
			var to := a.lerp(b, lip.y) - n * LIP_RAILING
			_lip_railing(Vector3(from.x, LAWN, from.z), Vector3(to.x, LAWN, to.z), n, lip.y < 0.999 or k == wall.size() - 2)
	# Pilasters at the bends, with sconces on every other one in the deep run.
	var sconce := 0
	for k in wall.size():
		var p := wall[k]
		var h := GRADE - p.y
		if h < 1.3 or _in_gallery(p, 0.2):
			continue
		var n: Vector3 = (normals[maxi(k - 1, 0)] + normals[mini(k, normals.size() - 1)]).normalized()
		var frame := PropKit.facing_frame(Vector3(p.x, 0.0, p.z), n)
		var bottom := p.y + RAIL_TOP + 0.06
		var top := GRADE - COPING_DROP
		_kit.part(BOX, frame, Vector3(0.0, (bottom + top) * 0.5, -0.05), Vector3(0.46, top - bottom, 0.1),
			stone.darkened(0.06), STONE)
		if h >= 2.4:
			if sconce % 2 == 0:
				_kit.part(BOX, frame, Vector3(0.0, GRADE - 0.62, -0.135), Vector3(0.24, 0.32, 0.07), Color(STYLE.lamp),
					PAINT, 1.1)
				_kit.part(FINE, frame, Vector3(0.0, GRADE - 0.44, -0.13), Vector3(0.32, 0.05, 0.08), Color(STYLE.iron), METAL)
			sconce += 1


## Posters in bays about POSTER_BAY long over `piece` of the wall from `a` to
## `b`, each as tall as the wall allows above the guardrail and under the
## coping. Returns the next poster slot.
func _poster_bays(a: Vector3, b: Vector3, n: Vector3, length: float, piece: Vector2, slot: int) -> int:
	var span := (piece.y - piece.x) * length
	var bays := floori(span / POSTER_BAY)
	if bays == 0 and span >= 1.5:
		bays = 1
	for bay in bays:
		var u := piece.x + (bay + 0.5) * (piece.y - piece.x) / bays
		var width := minf(span / bays - 0.7, 2.6)
		var reach := width * 0.5 / length
		var road := maxf(lerpf(a.y, b.y, clampf(u - reach, 0.0, 1.0)), lerpf(a.y, b.y, clampf(u + reach, 0.0, 1.0)))
		var room := GRADE - COPING_DROP - 0.06 - (road + POSTER_LIFT)
		var height := minf(room, 1.6)
		if height < 0.42:
			continue
		width = minf(width, 0.6 + 1.4 * height)
		var centre := road + POSTER_LIFT + (room - height) * 0.5 + height * 0.5
		var at := a.lerp(b, u)
		_kit.poster(PropKit.facing_frame(Vector3(at.x, 0.0, at.z), n), Vector3(0.0, centre, 0.0), Vector2(width, height),
			slot, 0.25)
		slot += 1
	return slot


## A stone-footed railing from `a` to `b` on the trench lip with pennants
## hanging from its top rail toward the trench, which lies along `n`.
func _lip_railing(a: Vector3, b: Vector3, n: Vector3, ends: bool) -> void:
	_kit.railing(a, b, not ends)
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var count := floori((length - 0.7) / 0.55)
	var colors: Array = [STYLE.fields[0], STYLE.canvas[0], STYLE.fields[2], STYLE.fields[3], STYLE.fields[1]]
	var down := Basis(Vector3.BACK, PI)
	for m in count:
		var at := a.lerp(b, (0.35 + (m + 0.5) * (length - 0.7) / count) / length) + n * 0.07
		var frame := PropKit.facing_frame(at, n)
		_kit.part(PropKit.Kind.ROOF, frame, Vector3(0.0, 1.06, 0.0), Vector3(0.3, 0.34, 0.025),
			Color(colors[_pennants % colors.size()]), PAINT, 0.0, down)
		_pennants += 1


## Posters between the gallery's columns, a dado band above the guardrail and
## a gold band under the conduits along one gallery wall.
func _gallery_wall(wall: PackedVector3Array, inward: PackedVector3Array, slot: int) -> void:
	var fields: Array = STYLE.fields
	for z: float in GALLERY_BAYS:
		var found := _wall_at(wall, inward, z)
		if found.is_empty():
			continue
		var p: Vector3 = found[0]
		var frame := PropKit.facing_frame(Vector3(p.x, 0.0, p.z), found[1])
		_kit.poster(frame, Vector3(0.0, p.y + 1.95, 0.0), Vector2(1.9, 1.5), slot, 0.45)
		_kit.part(BOX, frame, Vector3(0.0, p.y + 0.88, -0.02), Vector3(3.26, 0.16, 0.04), Color(fields[2]))
		_kit.part(BOX, frame, Vector3(0.0, -1.18, -0.015), Vector3(3.26, 0.1, 0.03), Color(fields[0]), PAINT, 0.3)
		slot += 1


## Light panels and cable trays on the gallery's soffit, above the cameras.
func _gallery_ceiling() -> void:
	var soffit := Transform3D(Basis.IDENTITY, Vector3(-27.0, GRADE, 0.0))
	for z: float in GALLERY_BAYS:
		for x: float in [-3.0, 3.0]:
			_kit.part(FINE, soffit, Vector3(x, -0.025, z), Vector3(0.3, 0.04, 2.4), Color(STYLE.lamp), PAINT, 1.2)
	for x: float in [-5.4, 5.4]:
		_kit.part(BOX, soffit, Vector3(x, -0.05, 0.0), Vector3(0.42, 0.09, GALLERY_Z * 2.0 - 0.1), Color(STYLE.iron), METAL)


## The road edge point on `wall` at `z` and the direction into the trench
## there, if the wall passes under the gallery at `z`.
func _wall_at(wall: PackedVector3Array, inward: PackedVector3Array, z: float) -> Array:
	for k in wall.size() - 1:
		var a := wall[k]
		var b := wall[k + 1]
		if not (_in_gallery(a, 2.0) and _in_gallery(b, 2.0)) or (z - a.z) * (z - b.z) > 0.0 or absf(b.z - a.z) < 0.001:
			continue
		var u := (z - a.z) / (b.z - a.z)
		return [a.lerp(b, u), inward[k].lerp(inward[k + 1], u).normalized()]
	return []


## True when `p` lies under the gallery slab, its ends pushed out by `margin`.
static func _in_gallery(p: Vector3, margin: float) -> bool:
	return p.x > GALLERY_X.x and p.x < GALLERY_X.y and absf(p.z) < GALLERY_Z + margin


## The parts of the wall from `a` to `b` outside the covered gallery, as
## fractions of its length.
static func _open_pieces(a: Vector3, b: Vector3) -> Array[Vector2]:
	var whole: Array[Vector2] = [Vector2(0.0, 1.0)]
	if not (_in_gallery(Vector3(a.x, 0.0, 0.0), 0.0) and _in_gallery(Vector3(b.x, 0.0, 0.0), 0.0)):
		return whole
	var reach := GALLERY_Z + 0.2
	var dz := b.z - a.z
	if absf(dz) < 0.001:
		if absf(a.z) < reach:
			whole.clear()
		return whole
	var u0 := clampf((-reach - a.z) / dz, 0.0, 1.0)
	var u1 := clampf((reach - a.z) / dz, 0.0, 1.0)
	var pieces: Array[Vector2] = []
	if minf(u0, u1) > 0.0:
		pieces.append(Vector2(0.0, minf(u0, u1)))
	if maxf(u0, u1) < 1.0:
		pieces.append(Vector2(maxf(u0, u1), 1.0))
	return pieces


## The part of `piece` of the wall from `a` to `b` that stands at least
## `depth` tall.
static func _deeper(a: Vector3, b: Vector3, piece: Vector2, depth: float) -> Vector2:
	var ha := GRADE - a.y
	var hb := GRADE - b.y
	if absf(hb - ha) < 0.0001:
		return piece if ha >= depth else Vector2(1.0, 0.0)
	var cross := (depth - ha) / (hb - ha)
	if hb > ha:
		return Vector2(maxf(piece.x, cross), piece.y)
	return Vector2(piece.x, minf(piece.y, cross))


# --- Parkland and the horizon ------------------------------------------------

func _parkland() -> void:
	var columns := ceili(PLOT.size.x / PARK_CELL)
	var rows := ceili(PLOT.size.y / PARK_CELL)
	for row in rows:
		for column in columns:
			var jitter := Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
			var keep := _rng.randf() < 0.7
			var shrub := _rng.randf() < 0.35
			var total := _rng.randf_range(3.0, 5.0) if shrub else _rng.randf_range(9.0, 14.0)
			var spread := _rng.randf_range(2.5, 3.5) if shrub else _rng.randf_range(5.5, 8.0)
			var tree_seed := _rng.randi()
			var p := PLOT.position + (Vector2(column, row) + Vector2(0.5, 0.5)) * PARK_CELL + jitter
			if not keep or spine_distance(p) < PARK_START:
				continue
			var r := 1.2 if shrub else 1.5
			if not (_free(p, r) and _building_free(p, spread * 0.55)):
				continue
			_kit.tree(_xz(p, LAWN), total - 0.55 * spread, spread, 1 if shrub else 2, tree_seed, 0.26, false)
			_claim(p, r)


func _horizon() -> void:
	var horizon := CampusHorizon.new()
	horizon.name = "ArenaHorizon"
	add_child(horizon)
	horizon.build(self, 0, PLOT, -0.03, Color(TURF))
	census["horizon"] = horizon.census
