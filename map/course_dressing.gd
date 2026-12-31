extends Node3D
## Batched trackside dressing for the open-air courses. Lamp posts with
## banners, benches, bins and visitors, hedges and railings, market tents,
## kiosks and flags, and tree clusters and turf mounds fill the verges and the
## middle distance. Walls that face the road carry bracket banners and
## festoons, narrow passages get lantern strings and bridges get flags. Every
## part is one instance in a MultiMesh batch per kind and spatial cell, so a
## lap of props costs a few dozen draw calls, adds no physics bodies and keeps
## clear of the barriers, buildings and set pieces.

const CourseRoute := preload("res://map/course_route.gd")
const ContextArchitecture := preload("res://map/context_architecture.gd")
const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const MeshLods := preload("res://map/mesh_lods.gd")
const KerbBoards := preload("res://map/dressing/kerb_boards.gd")
const DRESSING_SHADER := preload("res://map/dressing.gdshader")
const BANNER_SHADER := preload("res://map/dressing_banner.gdshader")

enum Kind { BOX, BALL, ROOF, CLOTH, FINE_BOX, FINE_BALL, TRUNK, CROWN, MOUND }
enum Finish { PAINT, METAL, LEAF, STONE }

const KIND_NAMES := [
	"Dressing boxes", "Dressing rounds", "Dressing roofs", "Dressing banners", "Dressing fine parts",
	"Dressing fine rounds", "Dressing trunks", "Dressing crowns", "Dressing mounds",
]
# Batch cell edge in authored metres. Small parts use smaller cells so their
# batches drop out by distance sooner.
const KIND_CELL := [160.0, 160.0, 160.0, 160.0, 96.0, 96.0, 160.0, 160.0, 192.0]
# Batch visibility range in world metres. Zero keeps a batch at any distance.
const KIND_RANGE := [430.0, 400.0, 430.0, 330.0, 205.0, 195.0, 470.0, 470.0, 0.0]
const KIND_SHADOW := [true, true, true, false, false, false, true, true, false]
const KIND_COLORS := [true, true, true, true, true, true, false, true, false]
const KIND_CUSTOM := [true, true, true, true, true, true, false, false, false]
# Fine parts shrink away between these camera distances in world metres.
const FINE_FADE := Vector2(105.0, 135.0)
const GROUND := -0.08
const SLOT := 12.0
# Spacing along the route of the far tree wall's sites in each row.
const WALL_TREE_STEP := 7.0
const CLAIM_CELL := 8.0
const CLAIM_REACH := 5.0
const RESERVATION_CELL := 32.0
const RESERVATION_REACH := 8.0
# Anything that reaches over the road corridor stays this far above the road
# so the chase camera and karts pass beneath it, with extra headroom where
# rolling grades launch karts into the air.
const OVERHEAD := 3.7
const GRADE_LIFT := 0.8
# Wall survey step and reach beyond the barrier, and the gaps between facade props.
const WALL_STEP := 2.0
const WALL_REACH := 8.0
const BRACKET_GAP := 7.0
const SPAN_GAP := 6.0
# The near lane of compact props stands this far beyond the verge edge.
const NEAR_DEPTH := 3.0
const COMPACT_KINDS := 6
const BINS := ["#2f6f73", "#3b5f8a", "#4f7b4a"]
const LANTERNS := ["#f2a541", "#e0533c"]

const SKIN := ["#f1c7a5", "#d9a07a", "#b97850", "#8d5a3b", "#5f3b26", "#e8b896"]
const OUTFITS := [
	"#cfb991", "#1d1d1f", "#efe7d4", "#c28e3a", "#3b5f8a", "#a23b3b", "#4f7b4a", "#d9d2c3", "#6b4f7a", "#2f6f73",
]
const TROUSERS := ["#25262b", "#3a4250", "#5b4a3a", "#2b3b52", "#6e6a60"]
const HAIR := ["#1f1712", "#3b2618", "#6b4a2b", "#a07a48", "#d8c08a", "#2a2a2a"]
const HEDGES := ["#2f5d33", "#36693a", "#3e6d34"]
const LEAVES := ["#3f7643", "#568447", "#638c42", "#477550", "#728b48"]
const GOODS := ["#e8643c", "#f2c14e", "#5aa9e6", "#7bc67e", "#f4f1de", "#c06c84"]
const WOOD := "#8a6646"

# Bell Tower ground in old gold and black. Atrium Dash runs its outdoor half
# over the same lawns.
const BELL_TOWER_STYLE := {
	"fields": ["#cba457", "#2e2924"], "trims": ["#3b3024", "#e6b754"],
	"iron": "#2a2622", "brass": "#b59050", "stone": "#d9c3a3", "lamp": "#ffe4a1", "glow": 0.9,
	"canvas": ["#f1e9d8", "#cfb991", "#2b2723"],
	"runs": ["hedge", "hedge", "railing", "railing", "hedge", ""], "dusk": false,
}
# Per-course palettes. Courses without a style keep their existing dressing.
const STYLES := {
	0: BELL_TOWER_STYLE,
	# Union Run: Memorial Union teal and cream with limestone and bronze.
	1: {
		"fields": ["#1f6a6e", "#e8dcc0"], "trims": ["#c09765", "#1f6a6e"],
		"iron": "#22383a", "brass": "#b08d57", "stone": "#c8b293", "lamp": "#ffe9b8", "glow": 0.9,
		"canvas": ["#efe6d2", "#1f6a6e", "#c8b293"],
		"runs": ["railing", "hedge", "railing", "railing", "hedge", ""], "dusk": false,
	},
	5: BELL_TOWER_STYLE,
	# Stewart Switchback: pale limestone and old gold.
	6: {
		"fields": ["#c9a24a", "#e3d7bd"], "trims": ["#5e4d36", "#c9a24a"],
		"iron": "#2c2a27", "brass": "#b8964f", "stone": "#d8ccb2", "lamp": "#ffe6aa", "glow": 0.9,
		"canvas": ["#f2ead9", "#c9a24a", "#8c7a5b"],
		"runs": ["hedge", "railing", "hedge", "railing", "hedge", ""], "dusk": false,
	},
	# Union After Hours: the Union colours at dusk, with lit tents and lamps.
	7: {
		"fields": ["#1f6a6e", "#e8dcc0"], "trims": ["#c09765", "#1f6a6e"],
		"iron": "#22383a", "brass": "#b08d57", "stone": "#c8b293", "lamp": "#ffe2a0", "glow": 1.4,
		"canvas": ["#efe6d2", "#1f6a6e", "#c8b293"],
		"runs": ["railing", "hedge", "railing", "hedge", "railing", ""], "dusk": true,
	},
	# Skywalk Sprint: engineering slate and old gold under bright daylight.
	8: {
		"fields": ["#2f4858", "#cfb991"], "trims": ["#cfb991", "#1d2a33"],
		"iron": "#2a3238", "brass": "#b89650", "stone": "#c9b9a0", "lamp": "#fff1c9", "glow": 0.9,
		"canvas": ["#f2eee4", "#2f4858", "#cfb991"],
		"runs": ["railing", "railing", "hedge", "railing", "hedge", ""], "dusk": false,
	},
}

var census := {"props": 0, "parts": {}, "batches": 0, "dropped": 0, "wall trees": 0}

# The campus node. Untyped so this script does not preload campus.gd.
var _campus
var _course := 0
var _style := {}
var _route := PackedVector3Array()
var _widths := PackedFloat32Array()
var _verge := PackedFloat32Array()
var _dist := PackedFloat32Array()
var _lap := 1.0
var _plot := Rect2()
var _flight := Vector2i(-1, -1)
var _trench := Vector4i(-1, -1, -1, -1)
var _grades: Array[Vector2i] = []
var _crossing := -1.0
var _rooms: Array[Rect2] = []
var _reserved: Dictionary[Vector2i, Array] = {}
var _claims: Dictionary[Vector2i, Array] = {}
var _windings: Dictionary[int, float] = {}
var _batches: Dictionary[Vector3i, Array] = {}
var _bounds: Dictionary[Vector3i, AABB] = {}
var _counts: Dictionary[Vector3i, int] = {}
# The largest scale of any part in each batch, for its distance levels.
var _largest: Dictionary[Vector3i, float] = {}
var _meshes: Array[Mesh] = []
var _mesh_bounds: Array[AABB] = []
var _materials: Array[Material] = []
var _random := RandomNumberGenerator.new()
# A ground prop under `_guard()`: the batch sizes to roll back to and the
# parts to test against the road corridors.
var _guarding := false
var _guard_props := 0
var _marks: Dictionary[Vector3i, Array] = {}
var _guarded: Array[Array] = []


## Dresses `course` around `campus`, which must already have its route, verge
## index, building index and tree inventory. `blocked` holds (x, z, radius)
## circles of set pieces to keep clear. Stand sites are (distance along the
## authored route, side with +1 on the driver's right, distance from the centre
## line).
func build(campus, course: int, plot: Rect2, reservations: Array[Rect2], blocked: PackedVector3Array,
		stands: Array[Vector3], bark: Material, leaves: Material, turf: Material) -> void:
	if not STYLES.has(course):
		return
	_campus = campus
	_course = course
	_style = STYLES[course]
	_route = campus.route
	_widths = campus.route_widths
	_verge = campus._verge_widths
	_dist = CourseRoute.distances(_route)
	_lap = _dist[_dist.size() - 1]
	_plot = plot
	var data: Dictionary = campus._course_data
	var flight: Vector2i = data.get("flight", Vector2i(-1, -1))
	if flight.x >= 0 and flight.y > flight.x:
		_flight = flight
	_trench = data.get("underpass", Vector4i(-1, -1, -1, -1))
	for span: Vector2i in data.get("rolling_grades", []):
		_grades.append(span)
	var crossing: int = data.get("crossing", -1)
	if crossing >= 0:
		_crossing = _dist[crossing]
	for room: InteriorRoutes.Room in InteriorRoutes.ROOMS:
		if InteriorRoutes.active(course, room):
			var box: AABB = InteriorRoutes.ROOMS[room]
			_rooms.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	for area in reservations:
		_reserve(area)
	for circle in blocked:
		_claim(Vector2(circle.x, circle.y), circle.z)
	for stand in stands:
		for along: float in [-4.4, -2.2, 0.0, 2.2, 4.4]:
			_claim(_plan(_centre_point(stand.x + along, stand.y, stand.z)), 2.8)
	_prepare(bark, leaves, turf)
	_lamps()
	_facades()
	_amenities()
	_fences()
	_mid_ground()
	_far_ground()
	_flush()
	_kerb_boards()


## Barrier livery sits inside the camera boundary, so its batches hang beside
## this node rather than among the dressing batches.
func _kerb_boards() -> void:
	var boards := KerbBoards.new()
	boards.name = "Kerb boards"
	_campus._content.add_child(boards)
	boards.build(_campus, _course, _style)
	census["kerb boards"] = boards.census.boards


## Appends (x, z, radius) circles covering a box. `frame` maps the unit cube
## into the dressing's parent space.
static func box_footprints(frame: Transform3D, out: PackedVector3Array) -> void:
	var axes: Array[Vector2] = [
		Vector2(frame.basis.x.x, frame.basis.x.z), Vector2(frame.basis.y.x, frame.basis.y.z),
		Vector2(frame.basis.z.x, frame.basis.z.z),
	]
	var longest := axes[0]
	for axis in axes:
		if axis.length_squared() > longest.length_squared():
			longest = axis
	var direction := longest.normalized() if longest.length_squared() > 0.0001 else Vector2.RIGHT
	var normal := Vector2(-direction.y, direction.x)
	var length := 0.0
	var half_width := 0.0
	for axis in axes:
		length += absf(axis.dot(direction))
		half_width += absf(axis.dot(normal)) * 0.5
	var radius := maxf(half_width, 0.4) + 0.3
	var count := clampi(ceili(length / radius), 1, 80)
	var centre := Vector2(frame.origin.x, frame.origin.z)
	for n in count:
		var point := centre + direction * (((n + 0.5) / count - 0.5) * length)
		out.append(Vector3(point.x, point.y, radius))


# --- Lanes -------------------------------------------------------------------

func _lamps() -> void:
	# Lamp posts alternate sides every slot, just behind the barrier, and stay
	# off the inside of tight bends where they would cut across the view.
	for slot in floori(_lap / SLOT):
		for side: float in [1.0, -1.0]:
			if (slot + (1 if side > 0.0 else 0)) % 2 != 0:
				continue
			for shift: float in [0.0, 3.0, -3.0, 6.0, -6.0]:
				var s := slot * SLOT + shift
				if not _near_ok(s) or _inner_bend(s, side):
					continue
				var frame := _frame(s, side, 1.3)
				if not _free(frame.origin, 0.45, 1.7, true):
					continue
				_claim(_plan(frame.origin), 0.6)
				_lamp(frame, slot)
				break


func _amenities() -> void:
	# Street furniture 5.8 m out every slot, with a near lane of compact props
	# 3 m out half a slot later, so each verge has a prop every 6 m.
	for slot in floori(_lap / SLOT):
		for side: float in [1.0, -1.0]:
			var rng := _rng(slot, side, 3)
			var roll := rng.randi_range(0, 9)
			if roll == 9:
				roll = rng.randi_range(0, 8)
			for shift: float in [0.0, 2.5, -2.5, 5.0, -5.0]:
				var s := (slot + 0.25) * SLOT + shift
				if not _near_ok(s):
					continue
				var frame := _frame(s, side, 5.8)
				if not _free(frame.origin, 1.3, 0.9, true):
					continue
				_guard()
				_amenity(frame, roll, rng)
				if not _keep():
					continue
				_claim(_plan(frame.origin), 1.5)
				break
			_near_amenity(slot, side)


func _near_amenity(slot: int, side: float) -> void:
	var rng := _rng(slot, side, 11)
	var roll := rng.randi_range(0, COMPACT_KINDS - 1)
	for shift: float in [0.0, 1.5, -1.5, 3.0, -3.0]:
		var s := (slot + 0.75) * SLOT + shift
		if not _near_ok(s):
			continue
		var frame := _frame(s, side, NEAR_DEPTH)
		if not _free(frame.origin, 0.9, 0.9, true):
			continue
		_guard()
		_compact(frame, roll, _inner_bend(s, side), rng)
		if not _keep():
			continue
		_claim(_plan(frame.origin), 1.0)
		return


func _fences() -> void:
	# Hedges and railings run in 72 m blocks. Pieces are claimed only after the
	# lane so neighbouring pieces do not block each other.
	var runs: Array = _style.runs
	var count := floori(_lap / SLOT) * 3
	var step := _lap / count
	var pieces: Array = []
	var accepted := {}
	for side: float in [1.0, -1.0]:
		for k in count:
			var s0 := k * step
			var style: String = runs[posmod(hash(Vector3i(_course, floori(s0 / 72.0), int(side))), runs.size())]
			if style == "":
				continue
			var s1 := s0 + step
			if not _near_ok(s0) or not _near_ok(s1):
				continue
			var a := _frame(s0, side, 8.2).origin
			var b := _frame(s1, side, 8.2).origin
			var length := _flat_length(b - a)
			if length < 1.5 or length > 8.0:
				continue
			var samples := maxi(1, ceili(length / 1.2))
			var clear := true
			for n in samples + 1:
				if not _free(a.lerp(b, float(n) / samples), 0.6):
					clear = false
					break
			if not clear:
				continue
			pieces.append([a, b, style, k, side, s0])
			accepted[Vector2i(k, int(side))] = style
	for piece: Array in pieces:
		var a: Vector3 = piece[0]
		var b: Vector3 = piece[1]
		var samples := maxi(1, ceili(_flat_length(b - a) / 1.2))
		for n in samples + 1:
			_claim(_plan(a.lerp(b, float(n) / samples)), 0.7)
	for piece: Array in pieces:
		var k: int = piece[3]
		var side: float = piece[4]
		var continues: bool = accepted.get(Vector2i((k + 1) % count, int(side)), "") == piece[2]
		if piece[2] == "hedge":
			_hedge(piece[0], piece[1], k, side, piece[5])
		else:
			_railing(piece[0], piece[1], continues)


func _mid_ground() -> void:
	for slot in floori(_lap / SLOT):
		for side: float in [1.0, -1.0]:
			var s := (slot + 0.5) * SLOT
			if not _mid_ok(s):
				continue
			var rng := _rng(slot, side, 4)
			match (slot + (2 if side < 0.0 else 0)) % 4:
				0:
					_tent_pod(s, side, slot, rng)
				2:
					if (slot >> 2) % 2 == 0:
						_kiosk(s, side, slot, rng)
					else:
						_flag_pair(s, side, slot, rng)
				_:
					_tree_cluster(s, side, rng, Vector2(16.0, 26.0), 3, 2.0)


func _far_ground() -> void:
	# Tree groups and turf mounds break up the lawns beyond the tents, and a
	# wall of tall trees closes the long views behind them.
	for slot in floori(_lap / SLOT):
		for side: float in [1.0, -1.0]:
			var s := (slot + 0.75) * SLOT
			if not _mid_ok(s):
				continue
			var rng := _rng(slot, side, 5)
			if slot % 6 == (1 if side > 0.0 else 4):
				_mound(s, side, rng)
			_tree_cluster(s, side, rng, Vector2(30.0, 48.0), 2, 1.2)
	_tree_wall()


func _tree_wall() -> void:
	# Two staggered rows of 10 to 14 m shade trees at 48 to 74 m. Each site
	# tries a few depths to step around paths, and claims thin the rows where
	# bends crowd them together.
	var count := floori(_lap / WALL_TREE_STEP)
	for row in 2:
		var depths := Vector2(48.0, 60.0) if row == 0 else Vector2(62.0, 74.0)
		for n in count:
			var s := (n + 0.5 * row) * WALL_TREE_STEP
			if not _mid_ok(s):
				continue
			for side: float in [1.0, -1.0]:
				var rng := _rng(n, side, 8 + row)
				var height := rng.randf_range(7.0, 9.5)
				var spread := rng.randf_range(7.5, 9.5)
				var tree_seed := rng.randi()
				for _attempt in 4:
					var frame := _frame(s + rng.randf_range(-2.0, 2.0), side, rng.randf_range(depths.x, depths.y))
					if not _wall_site_ok(frame.origin):
						continue
					_guard()
					_tree(frame.origin, height, spread, 1, tree_seed, 0.3)
					if _keep():
						_claim(_plan(frame.origin), 2.6)
						census["wall trees"] += 1
					break


## True when a wall tree fits at `at`. Trunks may stand beside paths, as on
## the campus walks, but crowns keep off the facades.
func _wall_site_ok(at: Vector3) -> bool:
	var plan := _plan(at)
	if not _plot.grow(-2.2).has_point(plan) or _claimed(plan, 2.2) or _reserved_at(plan, 2.2):
		return false
	if not _campus._landscape_clear(at, 2.2) or not _campus._context_clear(plan, 1.0):
		return false
	if not _campus._context_clear(plan, 4.0, false):
		return false
	return not _campus._trees.has_root_near(at, 3.2)


# --- Facades -----------------------------------------------------------------

func _facades() -> void:
	# Walls that face the road carry bracket banners with festoons strung
	# between neighbours, narrow passages get lantern strings across the road
	# and bridging floors get pennants and banners on their fascias.
	census["facades"] = {"brackets": 0, "festoons": 0, "lantern strings": 0, "bridge fascias": 0}
	census["facade sites"] = []
	var walls: Array[Array] = [_wall_survey(1.0), _wall_survey(-1.0)]
	var spans := _lantern_spans(walls)
	for side_walls in walls:
		_brackets(side_walls, spans)
	_bridge_flags()


func _wall_survey(side: float) -> Array:
	# The nearest wall straight out from the centre line every WALL_STEP, or an
	# empty dictionary.
	var hits := []
	for k in floori(_lap / WALL_STEP):
		var s := (k + 0.5) * WALL_STEP
		hits.append(_wall_hit(s, side) if _wall_ok(s) else {})
	return hits


func _lantern_spans(walls: Array[Array]) -> PackedFloat32Array:
	# Lantern strings cross the road where walls close in on both sides.
	var spans := PackedFloat32Array()
	var last := -INF
	var right_walls: Array = walls[0]
	var left_walls: Array = walls[1]
	for k in right_walls.size():
		var right: Dictionary = right_walls[k]
		var left: Dictionary = left_walls[k]
		if right.is_empty() or left.is_empty() or float(right.s) - last < SPAN_GAP:
			continue
		if not _span_anchor(right) or not _span_anchor(left):
			continue
		var road: float = right.road
		var hang := minf(road + 5.9, minf(float(right.eave), float(left.eave)) - 0.4)
		# The lowest lantern hangs 0.8 below the anchors.
		if hang - 0.8 < road + OVERHEAD + (GRADE_LIFT if right.graded else 0.0):
			continue
		_lantern_string(left, right, hang)
		spans.append(right.s)
		last = right.s
	return spans


func _span_anchor(hit: Dictionary) -> bool:
	return float(hit.facing) >= 0.85 and float(hit.margin) >= 0.6 \
		and float(hit.lateral) - float(hit.width) <= 2.6 and not _near_bridge(hit.point, 3.5)


func _brackets(walls: Array, spans: PackedFloat32Array) -> void:
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	var previous := {}
	var count := 0
	var k := 0
	while k < walls.size():
		var site := _bracket_site(walls[k], spans)
		if site.is_empty():
			k += 1
			continue
		_bracket(site, Color(fields[count % fields.size()]), Color(trims[count % trims.size()]), count * 0.83)
		if not previous.is_empty() and _festoon_ok(previous, site, spans):
			_festoon(previous, site)
		previous = site
		count += 1
		k += ceili(BRACKET_GAP / WALL_STEP)


func _bracket_site(hit: Dictionary, spans: PackedFloat32Array) -> Dictionary:
	if hit.is_empty() or float(hit.facing) < 0.85 or float(hit.margin) < 1.4:
		return {}
	var point: Vector2 = hit.point
	var normal: Vector2 = hit.normal
	var blade := point + normal * 0.6
	if _near_span(hit.s, spans) or _near_bridge(point, 1.5) or _at_entrance(hit):
		return {}
	if _claimed(blade, 0.9) or _reserved_at(blade, 0.6) \
			or _campus._trees.has_root_near(Vector3(blade.x, 0.0, blade.y), 3.5):
		return {}
	var road: float = hit.road
	var top := minf(road + 6.4, float(hit.eave) - 0.5)
	# Brackets that reach over the road corridor clear the camera. Others only
	# clear the heads of passers-by.
	var overhang := float(hit.lateral) - 1.2 < float(hit.width) + 0.4
	var lowest := road + (OVERHEAD if overhang else 2.6) + (GRADE_LIFT if hit.graded else 0.0)
	var drop := minf(1.9, top - 0.1 - lowest)
	if drop < 1.2:
		return {}
	var site := hit.duplicate()
	site.top = top
	site.drop = drop
	return site


func _near_span(s: float, spans: PackedFloat32Array) -> bool:
	for span in spans:
		if absf(fposmod(s - span + _lap * 0.5, _lap) - _lap * 0.5) < 1.6:
			return true
	return false


func _festoon_ok(a: Dictionary, b: Dictionary, spans: PackedFloat32Array) -> bool:
	# Festoons join neighbours on one flat face with no lantern string between.
	var normal: Vector2 = a.normal
	var offset: Vector2 = Vector2(b.point) - Vector2(a.point)
	if int(a.building) != int(b.building) or normal.dot(b.normal) < 0.97 or absf(offset.dot(normal)) > 0.3:
		return false
	if offset.length() < 4.0 or offset.length() > 9.5:
		return false
	for span in spans:
		if span > float(a.s) and span < float(b.s):
			return false
	return true


func _bridge_flags() -> void:
	# Pennants line each fascia the route passes under, and banners hang on the
	# fascia that faces the karts on the way in.
	for building: int in ContextArchitecture.SOFFITS:
		var outline: PackedVector2Array = _campus._building_outlines[building]
		for i in _route.size() - 1:
			var p := _plan(_route[i])
			var q := _plan(_route[i + 1])
			for k in outline.size():
				var a := outline[k]
				var c := outline[(k + 1) % outline.size()]
				var crossing: Variant = Geometry2D.segment_intersects_segment(p, q, a, c)
				if crossing != null:
					_fascia(building, a, c, i, crossing)


func _fascia(building: int, a: Vector2, c: Vector2, i: int, crossing: Vector2) -> void:
	var soffit: float = ContextArchitecture.SOFFITS[building]
	var eave: float = ContextArchitecture.EAVES.get(building, soffit)
	var along := a.direction_to(c)
	var normal := Vector2(along.y, -along.x) * _winding(building)
	var p := _plan(_route[i])
	var q := _plan(_route[i + 1])
	var travel := p.direction_to(q)
	var t := p.distance_to(crossing) / maxf(p.distance_to(q), 0.001)
	var s := lerpf(_dist[i], _dist[i + 1], t)
	if not _wall_ok(s):
		return
	# Positions along the fascia, measured from the crossing, that lie within
	# a metre and a half of the barriers.
	var slant := maxf(absf(along.cross(travel)), 0.3)
	var reach := (lerpf(_widths[i], _widths[i + 1], t) + 1.5) / slant
	var first := maxf(-a.distance_to(crossing), -reach)
	var last := minf(c.distance_to(crossing), reach)
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	var iron: Color = Color(_style.iron)
	var flat := Vector3(along.x, 0.0, along.y)
	var outward := Vector3(normal.x, 0.0, normal.y)
	var origin := Vector3(crossing.x, 0.0, crossing.y)
	var length := minf(0.48, soffit - 0.1 - (_road_top(s) + OVERHEAD + (GRADE_LIFT if _graded(s) else 0.0)))
	_prop()
	census.facades["bridge fascias"] += 1
	if length >= 0.25 and last - first > 1.0:
		var line := origin + outward * 0.15 + Vector3.UP * (soffit - 0.1)
		_wire(line + flat * first, line + flat * last, 0.02, iron)
		var pennant := Basis(flat, Vector3.UP, flat.cross(Vector3.UP)) * Basis(Vector3.BACK, PI) \
			* Basis.from_scale(Vector3(0.36, length, 0.03))
		var count := floori((last - first) / 0.45)
		for n in count:
			_emit(Kind.ROOF, Transform3D(pennant, line + flat * lerpf(first, last, (n + 0.5) / count)),
				Color(fields[n % fields.size()]), Color(float(Finish.PAINT), 0.0, 0.0, 0.0))
	if normal.dot(travel) > -0.5 or eave - soffit < 2.0:
		return
	# Flat banners stand off the entry fascia above the soffit. Their low
	# instance alpha calms the flutter so they hang against the wall.
	var banner := Basis(outward, Vector3.UP, outward.cross(Vector3.UP))
	var centre := soffit + 0.95
	for n in 3:
		var offset := (n - 1) * 2.4 / slant
		if offset < -a.distance_to(crossing) + 0.7 or offset > c.distance_to(crossing) - 0.7:
			continue
		var frame := Transform3D(banner, origin + flat * offset + outward * 0.32)
		_cloth(frame, Vector3(0, centre, 0), Vector2(1.1, 1.5), Color(fields[n % fields.size()], 0.3),
			Color(trims[n % trims.size()]), n * 1.7)
		_part(Kind.FINE_BOX, frame, Vector3(0, centre + 0.78, 0), Vector3(0.04, 0.04, 1.24), iron, Finish.METAL)
		for z: float in [-0.56, 0.56]:
			_part(Kind.FINE_BOX, frame, Vector3(-0.16, centre + 0.78, z), Vector3(0.32, 0.04, 0.04), iron, Finish.METAL)


func _bracket(site: Dictionary, field: Color, trim: Color, phase: float) -> void:
	# A wall plate and braced arm with a banner blade standing out from the wall.
	var wall := _wall_frame(site)
	var top: float = site.top
	var drop: float = site.drop
	var iron: Color = Color(_style.iron)
	_prop()
	census.facades.brackets += 1
	census["facade sites"].append(Vector4(site.s, site.side, site.building, drop))
	_claim(_plan(wall * Vector3(0, 0, -0.6)), 0.7)
	_part(Kind.BOX, wall, Vector3(0, top - 0.12, -0.07), Vector3(0.16, 0.52, 0.1), iron, Finish.METAL)
	_part(Kind.FINE_BOX, wall, Vector3(0, top, -0.58), Vector3(0.05, 0.05, 1.04), iron, Finish.METAL)
	_part(Kind.FINE_BOX, wall, Vector3(0, top - 0.17, -0.32), Vector3(0.04, 0.04, 0.66), iron, Finish.METAL, 0.0,
		Basis(Vector3.RIGHT, atan2(0.34, 0.56)))
	_part(Kind.FINE_BALL, wall, Vector3(0, top, -1.12), Vector3(0.1, 0.1, 0.1), Color(_style.brass), Finish.METAL)
	_cloth(wall, Vector3(0, top - 0.1 - drop * 0.5, -0.6), Vector2(0.86, drop), field, trim, phase)


func _festoon(a: Dictionary, b: Dictionary) -> void:
	# A sagging string of bulbs between two bracket tips.
	const SAG := 0.45
	var start := _wall_frame(a) * Vector3(0, float(a.top), -1.1)
	var end := _wall_frame(b) * Vector3(0, float(b.top), -1.1)
	_prop()
	census.facades.festoons += 1
	_catenary(start, end, SAG, Color(_style.iron), 6)
	var bulbs := maxi(2, roundi(start.distance_to(end) / 0.6))
	for n in range(1, bulbs):
		var t := float(n) / bulbs
		var at := start.lerp(end, t) + Vector3.DOWN * (4.0 * SAG * t * (1.0 - t) + 0.07)
		_emit(Kind.FINE_BALL, Transform3D(Basis.from_scale(Vector3.ONE * 0.11), at), Color(_style.lamp),
			Color(float(Finish.PAINT), 1.2, 0.0, 0.0))


func _lantern_string(left: Dictionary, right: Dictionary, hang: float) -> void:
	const SAG := 0.3
	var iron: Color = Color(_style.iron)
	var metal := Color(float(Finish.METAL), 0.0, 0.0, 0.0)
	var from: Vector2 = left.point
	var to: Vector2 = right.point
	var a := Vector3(from.x, hang, from.y)
	var b := Vector3(to.x, hang, to.y)
	_prop()
	census.facades["lantern strings"] += 1
	for anchor: Dictionary in [left, right]:
		_part(Kind.BOX, _wall_frame(anchor), Vector3(0, hang, -0.04), Vector3(0.22, 0.22, 0.08), iron, Finish.METAL)
		_claim(anchor.point, 0.8)
	_catenary(a, b, SAG, iron, 8)
	var count := maxi(3, roundi(a.distance_to(b) / 1.1))
	for n in count:
		var t := (n + 0.5) / count
		var wire := a.lerp(b, t) + Vector3.DOWN * (4.0 * SAG * t * (1.0 - t))
		var color := Color(_style.lamp) if n % 3 == 0 else Color(LANTERNS[n % 3 - 1])
		_emit(Kind.FINE_BOX, Transform3D(Basis.from_scale(Vector3(0.02, 0.09, 0.02)), wire + Vector3.DOWN * 0.045), iron,
			metal)
		_emit(Kind.FINE_BOX, Transform3D(Basis.from_scale(Vector3(0.15, 0.05, 0.15)), wire + Vector3.DOWN * 0.1), iron,
			metal)
		# Lanterns cast no shadows, which would dot the road with dark blobs.
		_emit(Kind.FINE_BALL, Transform3D(Basis.from_scale(Vector3(0.3, 0.38, 0.3)), wire + Vector3.DOWN * 0.3), color,
			Color(float(Finish.PAINT), 1.3, 0.0, 0.0))


func _catenary(a: Vector3, b: Vector3, sag: float, color: Color, segments: int) -> void:
	var previous := a
	for n in range(1, segments + 1):
		var t := float(n) / segments
		var point := a.lerp(b, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		_wire(previous, point, 0.025, color)
		previous = point


func _wire(a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.01:
		return
	axis /= length
	var side := axis.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	_emit(Kind.FINE_BOX, Transform3D(Basis(side * thickness, axis.cross(side) * thickness, axis * length), (a + b) * 0.5),
		color, Color(float(Finish.METAL), 0.0, 0.0, 0.0))


func _wall_hit(s: float, side: float) -> Dictionary:
	# The first building wall crossed straight out from the centre line within
	# WALL_REACH of the barrier, or an empty dictionary. Bridging floors are
	# dressed separately.
	var at := _locate(s)
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var centre := _route[i].lerp(_route[j], at.y)
	var out3 := _flat(_route[j] - _route[i]).cross(Vector3.UP) * side
	var origin := Vector2(centre.x, centre.z)
	var out := Vector2(out3.x, out3.z)
	var width := lerpf(_widths[i], _widths[j], at.y)
	var tip := origin + out * (width + WALL_REACH)
	var cell: float = _campus.CONTEXT_CELL
	var seen := {}
	var nearest := INF
	var best := {}
	var probes := ceili((width + WALL_REACH) / 6.0)
	for n in probes + 1:
		var probe := origin.lerp(tip, float(n) / probes)
		var cell_key := Vector2i(floori(probe.x / cell), floori(probe.y / cell))
		for building: int in _campus._building_cells.get(cell_key, PackedInt32Array()):
			if seen.has(building) or ContextArchitecture.SOFFITS.has(building):
				continue
			seen[building] = true
			var outline: PackedVector2Array = _campus._building_outlines[building]
			for k in outline.size():
				var a := outline[k]
				var c := outline[(k + 1) % outline.size()]
				var crossing: Variant = Geometry2D.segment_intersects_segment(origin, tip, a, c)
				if crossing == null or origin.distance_to(crossing) >= nearest:
					continue
				nearest = origin.distance_to(crossing)
				var along := a.direction_to(c)
				var normal := Vector2(along.y, -along.x) * _winding(building)
				best = {
					"s": s, "side": side, "building": building, "point": crossing, "normal": normal,
					"lateral": nearest, "width": width, "facing": normal.dot(-out),
					"margin": minf(a.distance_to(crossing), c.distance_to(crossing)),
				}
	# Walls inside the corridor belong to buildings the route passes through.
	if best.is_empty() or nearest < width - 0.6:
		return {}
	var layout: Array = _campus._layout["buildings"][best.building]
	best.eave = float(ContextArchitecture.EAVES.get(best.building, layout[0]))
	best.road = _road_top(s)
	best.graded = _graded(s)
	# A PurdueMap export shown on this course replaces the facade of the buildings it
	# covers. Dressing for a covered wall hangs on the export's own wall where that
	# stands near the facade line, and dressing for any wall needs no export standing in
	# front of it, judged from the dressing's top down to banner height.
	var near := origin + out * minf(width, nearest - 0.6)
	var covered: bool = _campus._export_covered.has(best.building)
	if covered or (_campus._exports and _campus._exports.crosses(near, best.point)):
		var top := minf(float(best.road) + 6.0, float(best.eave) - 0.45)
		var heights := PackedFloat32Array([top])
		for drop: float in [1.0, 2.0]:
			if top - drop >= float(best.road) + 2.6:
				heights.append(top - drop)
		var wall: Variant = _campus._exports.wall_point(near, best.point, heights, covered)
		if wall == null:
			return {}
		best.point = wall
		best.lateral = origin.distance_to(wall)
	return best


func _wall_frame(site: Dictionary) -> Transform3D:
	# Origin on the wall at ground level with -Z pointing out of the wall.
	var point: Vector2 = site.point
	var normal: Vector2 = site.normal
	return Transform3D(Basis.looking_at(Vector3(normal.x, 0.0, normal.y)), Vector3(point.x, 0.0, point.y))


func _wall_ok(s: float) -> bool:
	var i := int(_locate(s).x)
	if _flight.x >= 0 and i >= _flight.x - 1 and i <= _flight.y + 1:
		return false
	if _trench.w > _trench.x and i >= _trench.x - 1 and i <= _trench.w + 1:
		return false
	return not _near_crossing(s)


func _winding(building: int) -> float:
	if not _windings.has(building):
		_windings[building] = -1.0 if Geometry2D.is_polygon_clockwise(_campus._building_outlines[building]) else 1.0
	return _windings[building]


func _at_entrance(hit: Dictionary) -> bool:
	var outline: PackedVector2Array = _campus._building_outlines[hit.building]
	var point: Vector2 = hit.point
	for door: Vector3 in ContextArchitecture.ENTRANCES.get(hit.building, []):
		if point.distance_to((outline[int(door.x)] + outline[int(door.y)]) * 0.5) < door.z:
			return true
	return false


func _near_bridge(point: Vector2, margin: float) -> bool:
	for building: int in ContextArchitecture.SOFFITS:
		if not _campus._building_bounds[building].grow(margin).has_point(point):
			continue
		var outline: PackedVector2Array = _campus._building_outlines[building]
		if Geometry2D.is_point_in_polygon(point, outline):
			return true
		for k in outline.size():
			var nearest := Geometry2D.get_closest_point_to_segment(point, outline[k], outline[(k + 1) % outline.size()])
			if point.distance_to(nearest) < margin:
				return true
	return false


func _road_top(s: float) -> float:
	# The highest centre line point within six metres.
	var top := -INF
	for shift: float in [-6.0, 0.0, 6.0]:
		top = maxf(top, _centre_point(s + shift, 1.0, 0.0).y)
	return top


func _graded(s: float) -> bool:
	for shift: float in [-6.0, 0.0, 6.0]:
		if _in_grade(int(_locate(s + shift).x)):
			return true
	return false


# --- Props -------------------------------------------------------------------

func _lamp(frame: Transform3D, index: int) -> void:
	var iron: Color = Color(_style.iron)
	var brass: Color = Color(_style.brass)
	var turned := Basis(Vector3.UP, PI * 0.25)
	_prop()
	_part(Kind.BOX, frame, Vector3(0, 0.18, 0), Vector3(0.34, 0.36, 0.34), Color(_style.stone), Finish.STONE)
	_part(Kind.BOX, frame, Vector3(0, 2.46, 0), Vector3(0.11, 4.2, 0.11), iron, Finish.METAL)
	_part(Kind.BOX, frame, Vector3(0, 4.6, 0), Vector3(0.2, 0.12, 0.2), brass, Finish.METAL)
	_part(Kind.BOX, frame, Vector3(0, 4.82, 0), Vector3(0.24, 0.3, 0.24), Color(_style.lamp), Finish.PAINT, 1.0, turned)
	_part(Kind.ROOF, frame, Vector3(0, 4.97, 0), Vector3(0.36, 0.22, 0.36), iron, Finish.METAL, 0.0, turned)
	for y: float in [4.05, 2.05]:
		_part(Kind.FINE_BOX, frame, Vector3(0, y, -0.42), Vector3(0.05, 0.05, 0.84), brass, Finish.METAL)
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	_cloth(frame, Vector3(0, 3.05, -0.45), Vector2(0.78, 1.95), Color(fields[index % 2]), Color(trims[index % 2]),
		index * 0.61)


func _amenity(frame: Transform3D, roll: int, rng: RandomNumberGenerator) -> void:
	_prop()
	match roll:
		0, 1:
			_bench(frame)
			_part(Kind.BOX, frame, Vector3(1.3, 0.42, 0), Vector3(0.46, 0.84, 0.46), Color("#2f4a3a"))
			_part(Kind.FINE_BOX, frame, Vector3(1.3, 0.87, 0), Vector3(0.5, 0.06, 0.5), Color(_style.iron), Finish.METAL)
		2, 3:
			var count := rng.randi_range(3, 5)
			for n in count:
				var at := Vector3((n - (count - 1) * 0.5) * 0.62, 0, rng.randf_range(-0.25, 0.25))
				_person(frame, at, rng.randf_range(-0.3, 0.3), 1 if rng.randf() < 0.45 else 0, rng)
		4:
			_bike_rack(frame, rng)
		5:
			for x: float in [-1.0, 1.0]:
				_part(Kind.BOX, frame, Vector3(x, 0.275, 0), Vector3(0.9, 0.55, 0.9), Color(_style.stone), Finish.STONE)
				_part(Kind.BALL, frame, Vector3(x, 0.85, 0), Vector3(0.95, 0.8, 0.95), _pick(LEAVES, rng), Finish.LEAF)
		6:
			_picnic_table(frame, rng)
		7:
			_bench(frame)
			var seated := rng.randi_range(1, 2)
			for n in seated:
				_person(frame, Vector3(-0.45 + n * 0.9, 0, 0.06), 0.0, 2, rng)
		8:
			for x: float in [-0.55, 0.55]:
				_part(Kind.FINE_BOX, frame, Vector3(x, 0.95, 0), Vector3(0.08, 1.9, 0.08), Color(_style.iron), Finish.METAL)
			var fields: Array = _style.fields
			var trims: Array = _style.trims
			_part(Kind.BOX, frame, Vector3(0, 1.45, 0), Vector3(1.3, 0.85, 0.06), Color(fields[0]))
			_part(Kind.BOX, frame, Vector3(0, 1.93, 0), Vector3(1.36, 0.12, 0.08), Color(trims[1]))
			_person(frame, Vector3(rng.randf_range(-0.3, 0.3), 0, -0.95), PI, 0, rng)


## A near-lane prop that keeps within 0.9 m of the frame origin. `low` keeps
## it under a metre on the inside of bends, where the chase camera looks
## across the verge.
func _compact(frame: Transform3D, roll: int, low: bool, rng: RandomNumberGenerator) -> void:
	_prop()
	var iron: Color = Color(_style.iron)
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	if low and roll == 1:
		roll = 0
	match roll:
		0:
			_bench(frame)
		1:
			var count := rng.randi_range(2, 3)
			for n in count:
				var at := Vector3((n - (count - 1) * 0.5) * 0.6, 0, rng.randf_range(-0.2, 0.2))
				_person(frame, at, rng.randf_range(-0.5, 0.5), 1 if rng.randf() < 0.4 else 0, rng)
		2:
			# A pair of low planters.
			for x: float in [-0.55, 0.55]:
				_part(Kind.BOX, frame, Vector3(x, 0.24, 0), Vector3(0.6, 0.48, 0.6), Color(_style.stone), Finish.STONE)
				_part(Kind.BALL, frame, Vector3(x, 0.66, 0), Vector3(0.62, 0.5, 0.62), _pick(LEAVES, rng), Finish.LEAF)
		3:
			# A folding A-frame sign with a painted board on each face.
			var slot := rng.randi_range(0, 7)
			for face: float in [-1.0, 1.0]:
				var lean := Basis(Vector3.RIGHT, face * 0.24)
				var board := Transform3D(frame.basis * lean, frame * Vector3(0, 0, face * 0.11))
				_part(Kind.BOX, board, Vector3(0, 0.46, 0), Vector3(0.62, 0.9, 0.03), Color(WOOD))
				_part(Kind.FINE_BOX, board, Vector3(0, 0.5, face * 0.022), Vector3(0.5, 0.66, 0.012),
					Color(fields[slot % fields.size()]))
				_part(Kind.FINE_BOX, board, Vector3(0, 0.62, face * 0.03), Vector3(0.36, 0.1, 0.01),
					Color(trims[(slot + 1) % trims.size()]))
				_part(Kind.FINE_BOX, board, Vector3(0, 0.4, face * 0.03), Vector3(0.28, 0.06, 0.01),
					Color(trims[(slot + 1) % trims.size()]))
		4:
			# A three-bin recycling station under a slim lid rail.
			for n in 3:
				var x := (n - 1) * 0.44
				_part(Kind.BOX, frame, Vector3(x, 0.42, 0), Vector3(0.4, 0.84, 0.4), Color(BINS[n]))
				_part(Kind.FINE_BOX, frame, Vector3(x, 0.86, 0), Vector3(0.42, 0.05, 0.42), iron, Finish.METAL)
				_part(Kind.FINE_BOX, frame, Vector3(x, 0.64, -0.205), Vector3(0.24, 0.1, 0.01), Color("#efe7d4"))
			_part(Kind.FINE_BOX, frame, Vector3(0, 0.9, 0.18), Vector3(1.32, 0.05, 0.05), iron, Finish.METAL)
		_:
			_compact_rack(frame, rng)


func _compact_rack(frame: Transform3D, rng: RandomNumberGenerator) -> void:
	# Two hoops with a bike in each, parked across the verge.
	var iron: Color = Color(_style.iron)
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.28, 0.28]:
			_part(Kind.FINE_BOX, frame, Vector3(x, 0.4, z), Vector3(0.05, 0.8, 0.05), iron, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.8, 0), Vector3(0.05, 0.05, 0.61), iron, Finish.METAL)
	for x: float in [-0.2, 0.2]:
		var paint := _pick(GOODS, rng)
		for z: float in [-0.44, 0.44]:
			_part(Kind.FINE_BALL, frame, Vector3(x, 0.28, z), Vector3(0.05, 0.56, 0.56), Color("#1c1c1e"))
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.5, 0), Vector3(0.05, 0.05, 0.82), paint, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.6, 0.22), Vector3(0.05, 0.26, 0.05), paint, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.76, 0.22), Vector3(0.12, 0.05, 0.2), Color("#1c1c1e"))
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.78, -0.38), Vector3(0.38, 0.04, 0.04), Color("#1c1c1e"), Finish.METAL)


func _bench(frame: Transform3D) -> void:
	var wood := Color(WOOD)
	var iron: Color = Color(_style.iron)
	_part(Kind.BOX, frame, Vector3(0, 0.45, 0), Vector3(1.8, 0.07, 0.48), wood)
	_part(Kind.BOX, frame, Vector3(0, 0.74, 0.27), Vector3(1.8, 0.36, 0.06), wood, Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, 0.18))
	for x: float in [-0.82, 0.82]:
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.22, 0.02), Vector3(0.06, 0.44, 0.44), iron, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x * 1.05, 0.64, 0.0), Vector3(0.06, 0.05, 0.46), iron, Finish.METAL)


func _bike_rack(frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var iron: Color = Color(_style.iron)
	for x: float in [-0.9, 0.0, 0.9]:
		for z: float in [-0.3, 0.3]:
			_part(Kind.FINE_BOX, frame, Vector3(x, 0.4, z), Vector3(0.05, 0.8, 0.05), iron, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.8, 0), Vector3(0.05, 0.05, 0.65), iron, Finish.METAL)
	for x: float in [-0.45, 0.45]:
		var paint := _pick(GOODS, rng)
		for z: float in [-0.5, 0.5]:
			_part(Kind.FINE_BALL, frame, Vector3(x, 0.31, z), Vector3(0.05, 0.62, 0.62), Color("#1c1c1e"))
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.55, 0), Vector3(0.05, 0.05, 0.92), paint, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.66, 0.24), Vector3(0.05, 0.3, 0.05), paint, Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.84, 0.24), Vector3(0.12, 0.05, 0.22), Color("#1c1c1e"))
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.86, -0.42), Vector3(0.42, 0.04, 0.04), Color("#1c1c1e"), Finish.METAL)


func _picnic_table(frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var wood := Color(WOOD)
	_part(Kind.BOX, frame, Vector3(0, 0.74, 0), Vector3(1.6, 0.06, 0.8), wood)
	for z: float in [-0.58, 0.58]:
		_part(Kind.BOX, frame, Vector3(0, 0.45, z), Vector3(1.6, 0.05, 0.3), wood)
	for x: float in [-0.65, 0.65]:
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.37, 0), Vector3(0.06, 0.72, 1.36), wood)
	var count := rng.randi_range(1, 3)
	for n in count:
		var far := n % 2 == 0
		var at := Vector3(-0.4 + (n >> 1) * 0.8, 0, 0.68 if far else -0.68)
		_person(frame, at, 0.0 if far else PI, 2, rng)


func _person(frame: Transform3D, at: Vector3, yaw: float, pose: int, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(0.9, 1.06)
	var body := Transform3D(frame.basis * Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), frame * at)
	var skin := _pick(SKIN, rng)
	var outfit := _pick(OUTFITS, rng)
	var trousers := _pick(TROUSERS, rng)
	var hair := _pick(HAIR, rng)
	if pose == 2:
		_part(Kind.FINE_BOX, body, Vector3(0, 0.56, -0.16), Vector3(0.34, 0.16, 0.46), trousers)
		_part(Kind.FINE_BOX, body, Vector3(0, 0.27, -0.38), Vector3(0.3, 0.48, 0.14), trousers)
		_part(Kind.FINE_BOX, body, Vector3(0, 0.94, 0.04), Vector3(0.42, 0.6, 0.24), outfit)
		_part(Kind.FINE_BALL, body, Vector3(0, 1.38, 0.04), Vector3(0.23, 0.26, 0.24), skin)
		_part(Kind.FINE_BALL, body, Vector3(0, 1.46, 0.06), Vector3(0.25, 0.15, 0.26), hair)
		for x: float in [-0.26, 0.26]:
			_part(Kind.FINE_BOX, body, Vector3(x, 0.86, -0.1), Vector3(0.1, 0.5, 0.11), outfit, Finish.PAINT, 0.0,
				Basis(Vector3.RIGHT, 0.5))
		return
	_part(Kind.FINE_BOX, body, Vector3(0, 0.41, 0), Vector3(0.32, 0.82, 0.2), trousers)
	_part(Kind.FINE_BOX, body, Vector3(0, 1.13, 0), Vector3(0.42, 0.62, 0.24), outfit)
	_part(Kind.FINE_BALL, body, Vector3(0, 1.58, 0), Vector3(0.23, 0.26, 0.24), skin)
	_part(Kind.FINE_BALL, body, Vector3(0, 1.66, 0.02), Vector3(0.25, 0.15, 0.26), hair)
	if pose == 0:
		for x: float in [-0.26, 0.26]:
			_part(Kind.FINE_BOX, body, Vector3(x, 1.12, 0), Vector3(0.1, 0.58, 0.11), outfit)
		return
	if rng.randf() < 0.3:
		for x: float in [-0.12, 0.12]:
			_part(Kind.FINE_BOX, body, Vector3(x, 1.66, -0.04), Vector3(0.09, 0.56, 0.1), outfit)
		var fields: Array = _style.fields
		_part(Kind.FINE_BOX, body, Vector3(0, 2.02, -0.06), Vector3(0.62, 0.4, 0.03),
			Color(fields[rng.randi() % fields.size()]))
		return
	for x: float in [-0.3, 0.3]:
		_part(Kind.FINE_BOX, body, Vector3(x, 1.62, 0), Vector3(0.1, 0.58, 0.11), outfit, Finish.PAINT, 0.0,
			Basis(Vector3.BACK, -signf(x) * 0.35))


func _hedge(a: Vector3, b: Vector3, k: int, side: float, s0: float) -> void:
	var frame := _piece_frame(a, b)
	var length := _flat_length(b - a)
	var block := _rng(floori(s0 / 72.0), side, 7)
	var height := block.randf_range(1.05, 1.35)
	var green := _pick(HEDGES, block)
	_part(Kind.BOX, frame, Vector3(0, height * 0.5, 0), Vector3(length + 0.06, height, 0.95), green, Finish.LEAF)
	_part(Kind.BALL, frame, Vector3(0, height, 0), Vector3(length + 0.12, 0.34, 1.0), green, Finish.LEAF)
	if k % 3 == 0:
		_part(Kind.BALL, frame, Vector3(-length * 0.5, height + 0.38, 0), Vector3(0.95, 0.95, 0.95),
			green.lightened(0.06), Finish.LEAF)


func _railing(a: Vector3, b: Vector3, continues: bool) -> void:
	var frame := _piece_frame(a, b)
	var length := _flat_length(b - a)
	var stone: Color = Color(_style.stone)
	var iron: Color = Color(_style.iron)
	_part(Kind.BOX, frame, Vector3(0, 0.11, 0), Vector3(length, 0.22, 0.32), stone, Finish.STONE)
	var ends: Array[float] = [-length * 0.5]
	if not continues:
		ends.append(length * 0.5)
	for x in ends:
		_part(Kind.BOX, frame, Vector3(x, 0.575, 0), Vector3(0.3, 1.15, 0.3), stone, Finish.STONE)
		_part(Kind.ROOF, frame, Vector3(x, 1.15, 0), Vector3(0.36, 0.2, 0.36), stone, Finish.STONE)
	for y: float in [0.62, 1.08]:
		_part(Kind.FINE_BOX, frame, Vector3(0, y, 0), Vector3(length, 0.045, 0.045), iron, Finish.METAL)
	var pickets := maxi(1, floori((length - 0.3) / 0.42))
	for n in pickets:
		var x := -length * 0.5 + 0.15 + (n + 0.5) * (length - 0.3) / pickets
		_part(Kind.FINE_BOX, frame, Vector3(x, 0.65, 0), Vector3(0.035, 0.86, 0.035), iron, Finish.METAL)


func _tent_pod(s: float, side: float, slot: int, rng: RandomNumberGenerator) -> void:
	# Market stalls may stand on paths and plazas. Step back from the road
	# until at least one stall fits.
	var count := rng.randi_range(2, 3)
	for depth: float in [13.5, 18.5, 23.5]:
		var placed := 0
		for n in count:
			var frame := _frame(s + (n - (count - 1) * 0.5) * 3.9, side, depth)
			if not _free(frame.origin, 1.9, 0.9, true):
				continue
			_guard()
			_tent(frame, slot + n, rng)
			if not _keep():
				continue
			_claim(_plan(frame.origin), 1.6)
			placed += 1
		if placed > 0:
			return


func _tent(frame: Transform3D, index: int, rng: RandomNumberGenerator) -> void:
	_prop()
	var canvas: Array = _style.canvas
	var trims: Array = _style.trims
	var iron: Color = Color(_style.iron)
	var dusk: bool = _style.dusk
	var roof := Color(canvas[index % canvas.size()])
	var trim := Color(trims[index % trims.size()])
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			_part(Kind.FINE_BOX, frame, Vector3(x, 1.15, z), Vector3(0.07, 2.3, 0.07), iron, Finish.METAL)
	_part(Kind.ROOF, frame, Vector3(0, 2.3, 0), Vector3(3.45, 1.05, 3.45), roof)
	for quarter in 4:
		var turn := Basis(Vector3.UP, quarter * PI * 0.5)
		_part(Kind.BOX, frame, turn * Vector3(0, 2.15, -1.7), Vector3(3.45, 0.3, 0.04), trim, Finish.PAINT,
			0.6 if dusk else 0.0, turn)
	_part(Kind.BOX, frame, Vector3(0, 1.15, 1.66), Vector3(3.3, 2.3, 0.04), Color(canvas[(index + 1) % canvas.size()]))
	_part(Kind.BOX, frame, Vector3(0, 0.45, -1.05), Vector3(2.6, 0.9, 0.5), trim)
	_part(Kind.BOX, frame, Vector3(0, 0.93, -1.05), Vector3(2.7, 0.06, 0.6), Color(WOOD))
	for n in 4:
		var goods := _pick(GOODS, rng)
		_part(Kind.FINE_BOX, frame, Vector3(-0.95 + n * 0.63, 1.06, -1.05), Vector3(0.36, 0.2, 0.3), goods)
	_person(frame, Vector3(rng.randf_range(-0.6, 0.6), 0, -0.35), 0.0, 0, rng)
	for n in rng.randi_range(1, 2):
		_person(frame, Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-2.5, -2.0)), PI + rng.randf_range(-0.4, 0.4),
			0, rng)
	if dusk:
		_part(Kind.BALL, frame, Vector3(0, 2.0, 0), Vector3(0.3, 0.3, 0.3), Color(_style.lamp), Finish.PAINT, 1.2)


func _kiosk(s: float, side: float, slot: int, rng: RandomNumberGenerator) -> void:
	for depth: float in [12.5, 16.5, 21.0]:
		var frame := _frame(s, side, depth)
		if not _free(frame.origin, 2.2, 0.9, true):
			continue
		_guard()
		_kiosk_at(frame, slot, rng)
		if _keep():
			_claim(_plan(frame.origin), 2.4)
			return


func _kiosk_at(frame: Transform3D, slot: int, rng: RandomNumberGenerator) -> void:
	_prop()
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	var canvas: Array = _style.canvas
	var body := Color(canvas[slot % canvas.size()])
	var field := Color(fields[slot % fields.size()])
	_part(Kind.BOX, frame, Vector3(0, 1.2, 0), Vector3(2.2, 2.4, 1.8), body)
	# A kick band and a back poster so the kiosk reads from behind too.
	_part(Kind.BOX, frame, Vector3(0, 0.25, 0), Vector3(2.26, 0.5, 1.86), field)
	_part(Kind.BOX, frame, Vector3(0, 1.45, 0.91), Vector3(1.4, 1.1, 0.04), Color(trims[slot % trims.size()]))
	_part(Kind.BOX, frame, Vector3(0, 1.45, 0.94), Vector3(1.1, 0.8, 0.03), Color(canvas[(slot + 1) % canvas.size()]))
	_part(Kind.BOX, frame, Vector3(0, 1.35, -0.91), Vector3(1.5, 0.8, 0.04), Color(_style.lamp), Finish.PAINT, 0.7)
	_part(Kind.BOX, frame, Vector3(0, 2.47, 0), Vector3(2.6, 0.14, 2.2), Color(_style.iron), Finish.METAL)
	_part(Kind.BOX, frame, Vector3(0, 2.0, -1.28), Vector3(2.4, 0.06, 0.9), field, Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, -0.32))
	_part(Kind.BOX, frame, Vector3(0, 2.86, -0.4), Vector3(1.8, 0.45, 0.08), Color(trims[(slot + 1) % trims.size()]))
	_part(Kind.BOX, frame, Vector3(0, 0.95, -1.05), Vector3(1.7, 0.06, 0.3), Color(WOOD))
	for n in rng.randi_range(2, 3):
		_person(frame, Vector3(rng.randf_range(-0.2, 0.2), 0, -1.7 - 0.75 * n), PI, 0, rng)


func _flag_pair(s: float, side: float, slot: int, rng: RandomNumberGenerator) -> void:
	for depth: float in [12.0, 15.5, 19.5]:
		var frame := _frame(s, side, depth)
		if not _free(frame.origin, 2.0, 0.9, true):
			continue
		_guard()
		_flag_pair_at(frame, slot, rng)
		if _keep():
			_claim(_plan(frame.origin), 2.2)
			return


func _flag_pair_at(frame: Transform3D, slot: int, rng: RandomNumberGenerator) -> void:
	_prop()
	var fields: Array = _style.fields
	var trims: Array = _style.trims
	for n in 2:
		var x := -1.6 + n * 3.2
		_part(Kind.BOX, frame, Vector3(x, 0.15, 0), Vector3(0.4, 0.3, 0.4), Color(_style.stone), Finish.STONE)
		_part(Kind.BOX, frame, Vector3(x, 3.05, 0), Vector3(0.09, 5.5, 0.09), Color(_style.iron), Finish.METAL)
		_part(Kind.BALL, frame, Vector3(x, 5.86, 0), Vector3(0.16, 0.16, 0.16), Color(_style.brass), Finish.METAL)
		_part(Kind.FINE_BOX, frame, Vector3(x, 5.25, -0.6), Vector3(0.04, 0.04, 1.2), Color(_style.iron), Finish.METAL)
		_cloth(frame, Vector3(x, 4.1, -0.6), Vector2(1.0, 2.3), Color(fields[(slot + n) % fields.size()]),
			Color(trims[(slot + n) % trims.size()]), rng.randf() * TAU)


func _tree_cluster(s: float, side: float, rng: RandomNumberGenerator, depths: Vector2, lobes: int,
		margin: float) -> void:
	for n in rng.randi_range(3, 5):
		var frame := _frame(s + rng.randf_range(-5.0, 5.0), side, rng.randf_range(depths.x, depths.y))
		var height := rng.randf_range(2.8, 5.0)
		var spread := rng.randf_range(1.9, 3.6)
		var tree_seed := rng.randi()
		if not _free(frame.origin, 2.0, margin):
			continue
		_guard()
		_tree(frame.origin, height, spread, lobes, tree_seed)
		if _keep():
			_claim(_plan(frame.origin), 2.4)


func _tree(at: Vector3, height: float, spread: float, lobes: int, tree_seed: int, trunk := 0.52) -> void:
	_prop()
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var green := _pick(LEAVES, rng)
	var crown := at + Vector3.UP * height
	_emit(Kind.TRUNK, Transform3D(Basis.from_scale(Vector3(spread * trunk, height, spread * trunk)),
		at + Vector3.UP * height * 0.5), Color.WHITE, Color())
	_emit(Kind.CROWN, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(spread, spread * 0.83, spread)),
		crown), green.darkened(0.12), Color())
	var phase := rng.randf() * TAU
	for i in lobes:
		var angle := phase + TAU * float(i) / lobes
		var reach := spread * rng.randf_range(0.28, 0.47)
		var offset := Vector3(cos(angle) * reach, rng.randf_range(0.22, 1.5), sin(angle) * reach)
		var size := spread * rng.randf_range(0.51, 0.78)
		_emit(Kind.CROWN, Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(size, size * 0.94, size)), crown + offset),
			green.lightened(rng.randf_range(0.03, 0.19)), Color())


func _mound(s: float, side: float, rng: RandomNumberGenerator) -> void:
	var frame := _frame(s, side, rng.randf_range(34.0, 46.0))
	var length := rng.randf_range(10.0, 16.0)
	var width := rng.randf_range(7.0, 10.0)
	var yaw := rng.randf_range(-0.4, 0.4)
	var axis := frame.basis * Basis(Vector3.UP, yaw)
	var reach := axis.x * (length * 0.3)
	if not _free(frame.origin, 5.0, 1.5) or not _free(frame.origin + reach, 3.5, 1.5) \
			or not _free(frame.origin - reach, 3.5, 1.5):
		return
	_guard()
	_prop()
	_emit(Kind.MOUND, Transform3D(axis * Basis.from_scale(Vector3(length, 4.8, width)),
		frame.origin + Vector3.UP * -1.0), Color.WHITE, Color())
	if not _keep():
		return
	_claim(_plan(frame.origin), 4.0)
	_claim(_plan(frame.origin + reach), 3.0)
	_claim(_plan(frame.origin - reach), 3.0)


# --- Batching ----------------------------------------------------------------

func _prepare(bark: Material, leaves: Material, turf: Material) -> void:
	var box := BoxMesh.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	var cloth := PlaneMesh.new()
	cloth.size = Vector2.ONE
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 3
	cloth.subdivide_depth = 6
	var fine_ball := SphereMesh.new()
	fine_ball.radial_segments = 8
	fine_ball.rings = 4
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.10
	trunk.bottom_radius = 0.18
	trunk.radial_segments = 6
	trunk.rings = 0
	trunk.height = 1.0
	var crown := SphereMesh.new()
	crown.radial_segments = 10
	crown.rings = 6
	var mound := SphereMesh.new()
	mound.radial_segments = 16
	mound.rings = 8
	_meshes = [box, ball, _pyramid(), cloth, box, fine_ball, trunk, crown, mound]
	for kind: int in [Kind.BALL, Kind.FINE_BALL, Kind.CROWN, Kind.MOUND]:
		_meshes[kind] = MeshLods.build(_meshes[kind])
	_mesh_bounds.clear()
	for mesh in _meshes:
		_mesh_bounds.append(mesh.get_aabb())
	_mesh_bounds[Kind.CLOTH] = _mesh_bounds[Kind.CLOTH].grow(0.2)
	var solid := ShaderMaterial.new()
	solid.shader = DRESSING_SHADER
	solid.set_shader_parameter("glow_energy", _style.glow)
	var fine := ShaderMaterial.new()
	fine.shader = DRESSING_SHADER
	fine.set_shader_parameter("glow_energy", _style.glow)
	fine.set_shader_parameter("fade_start", FINE_FADE.x)
	fine.set_shader_parameter("fade_end", FINE_FADE.y)
	var banner := ShaderMaterial.new()
	banner.shader = BANNER_SHADER
	_materials = [solid, solid, solid, banner, fine, fine, bark, leaves, turf]


static func _pyramid() -> ArrayMesh:
	# A unit square pyramid with its base on y = 0 and the apex at y = 1.
	var corners: Array[Vector3] = [
		Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5),
	]
	var apex := Vector3.UP
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var outward := Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5)
		var normal := (b - a).cross(apex - a).normalized()
		var outward_facing := normal.dot(outward) > 0.0
		# Godot's front faces wind clockwise as seen from outside.
		var order := [a, apex, b] if outward_facing else [a, b, apex]
		var shade := normal if outward_facing else -normal
		for vertex: Vector3 in order:
			surface.set_normal(shade)
			surface.add_vertex(vertex)
	for triangle: Array in [[0, 2, 1], [0, 3, 2]]:
		for index: int in triangle:
			surface.set_normal(Vector3.DOWN)
			surface.add_vertex(corners[index])
	return surface.commit()


func _part(kind: Kind, frame: Transform3D, offset: Vector3, size: Vector3, color: Color,
		finish := Finish.PAINT, glow := 0.0, turn := Basis.IDENTITY) -> void:
	_emit(kind, Transform3D(frame.basis * turn * Basis.from_scale(size), frame * offset), color,
		Color(float(finish), glow, 0.0, 0.0))


func _cloth(frame: Transform3D, offset: Vector3, size: Vector2, field: Color, trim: Color, phase: float) -> void:
	# The plane hangs along the road with its free edge toward the track.
	var linear := trim.srgb_to_linear()
	_emit(Kind.CLOTH, Transform3D(frame.basis * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(size.x, size.y, 1.0)),
		frame * offset), field, Color(linear.r, linear.g, linear.b, phase))


func _emit(kind: Kind, xform: Transform3D, color: Color, custom: Color) -> void:
	var cell: float = KIND_CELL[kind]
	var key := Vector3i(floori(xform.origin.x / cell), floori(xform.origin.z / cell), kind)
	if not _batches.has(key):
		_batches[key] = []
		_counts[key] = 0
	if _guarding:
		if not _marks.has(key):
			_marks[key] = [_batches[key].size(), _counts[key], _bounds.get(key, AABB())]
		_guarded.append([xform, kind])
	var centre := _cell_centre(key)
	var b := xform.basis
	var o := xform.origin - centre
	var data: Array = _batches[key]
	data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
	if KIND_COLORS[kind]:
		var linear := color.srgb_to_linear()
		data.append_array([linear.r, linear.g, linear.b, linear.a])
	if KIND_CUSTOM[kind]:
		data.append_array([custom.r, custom.g, custom.b, custom.a])
	var size := b.get_scale().abs()
	_largest[key] = maxf(_largest.get(key, 1.0), maxf(size.x, maxf(size.y, size.z)))
	var box := Transform3D(b, o) * _mesh_bounds[kind]
	_bounds[key] = _bounds[key].merge(box) if _counts[key] > 0 else box
	_counts[key] += 1


func _cell_centre(key: Vector3i) -> Vector3:
	var cell: float = KIND_CELL[key.z]
	return Vector3((key.x + 0.5) * cell, 0.0, (key.y + 0.5) * cell)


func _flush() -> void:
	var keys := _batches.keys()
	keys.sort()
	var parts := {}
	for key: Vector3i in keys:
		var kind := key.z
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = KIND_COLORS[kind]
		multimesh.use_custom_data = KIND_CUSTOM[kind]
		multimesh.mesh = _meshes[kind]
		multimesh.instance_count = _counts[key]
		multimesh.buffer = PackedFloat32Array(_batches[key])
		multimesh.custom_aabb = _bounds[key]
		var node := MultiMeshInstance3D.new()
		node.name = "%s %d %d" % [KIND_NAMES[kind], key.x, key.y]
		node.multimesh = multimesh
		node.material_override = _materials[kind]
		node.position = _cell_centre(key)
		if not KIND_SHADOW[kind]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reach: float = KIND_RANGE[kind]
		if reach > 0.0:
			node.visibility_range_end = reach
		MeshLods.fit(node, _largest[key])
		add_child(node)
		parts[KIND_NAMES[kind]] = int(parts.get(KIND_NAMES[kind], 0)) + _counts[key]
	census.parts = parts
	census.batches = keys.size()
	_batches.clear()
	_largest.clear()


# --- Placement ---------------------------------------------------------------

func _prop() -> void:
	census.props += 1


## Starts a ground prop that `_keep()` then keeps or rolls back.
func _guard() -> void:
	_guarding = true
	_guard_props = census.props
	_marks.clear()
	_guarded.clear()


## Ends a guarded prop. Clearance checks work on circles, so a prop's corners,
## awnings and visitors can still reach the road, often a different part of
## the lap that passes nearby. Such a prop is rolled back and false returned.
func _keep() -> bool:
	_guarding = false
	if not _strays():
		return true
	for key: Vector3i in _marks:
		var mark: Array = _marks[key]
		if mark[1] == 0:
			_batches.erase(key)
			_counts.erase(key)
			_bounds.erase(key)
		else:
			_batches[key].resize(mark[0])
			_counts[key] = mark[1]
			_bounds[key] = mark[2]
	census.props = _guard_props
	census.dropped += 1
	return false


func _strays() -> bool:
	# Find the road segments within reach of the whole prop, then test each
	# part's footprint and height against them.
	var area := Rect2()
	for n in _guarded.size():
		var xform: Transform3D = _guarded[n][0]
		var box: AABB = xform * _mesh_bounds[_guarded[n][1]]
		var plan := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		area = plan if n == 0 else area.merge(plan)
	var centre := area.get_center()
	var radius := area.size.length() * 0.5
	var candidates: PackedInt32Array
	if radius < _campus.VERGE_REACH:
		candidates = _campus._verge_cells.get(_campus._index_cell(centre, _campus.VERGE_CELL), PackedInt32Array())
	else:
		candidates = PackedInt32Array(range(_route.size()))
	var near := PackedInt32Array()
	for i in candidates:
		var j := (i + 1) % _route.size()
		var closest := Geometry2D.get_closest_point_to_segment(centre, _plan(_route[i]), _plan(_route[j]))
		if centre.distance_to(closest) - radius < maxf(_widths[i], _widths[j]):
			near.append(i)
	if near.is_empty():
		return false
	for part: Array in _guarded:
		if _part_strays(part[0], part[1], near):
			return true
	return false


func _part_strays(xform: Transform3D, kind: int, segments: PackedInt32Array) -> bool:
	var bounds: AABB = _mesh_bounds[kind]
	var corners := PackedVector2Array()
	var low := INF
	var high := -INF
	for n in 8:
		var point := xform * (bounds.position + bounds.size * Vector3(n & 1, (n >> 1) & 1, (n >> 2) & 1))
		corners.append(_plan(point))
		low = minf(low, point.y)
		high = maxf(high, point.y)
	var outline := Geometry2D.convex_hull(corners)
	var banks: PackedFloat32Array = _campus.course_banks
	for i in segments:
		var j := (i + 1) % _route.size()
		var width := maxf(_widths[i], _widths[j])
		# Banked asphalt rises toward one edge.
		var rise := width * tan(maxf(absf(banks[i]), absf(banks[j])))
		var top := maxf(_route[i].y, _route[j].y) + rise + OVERHEAD + (GRADE_LIFT if _in_grade(i) else 0.0)
		if low >= top or high < minf(_route[i].y, _route[j].y) - 1.0:
			continue
		if _outline_gap(outline, _plan(_route[i]), _plan(_route[j])) < width:
			return true
	return false


## Plan distance from a segment to a convex outline, zero where they touch.
static func _outline_gap(outline: PackedVector2Array, a: Vector2, b: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(a, outline) or Geometry2D.is_point_in_polygon(b, outline):
		return 0.0
	var gap := INF
	for n in outline.size():
		var p := outline[n]
		var q := outline[(n + 1) % outline.size()]
		if Geometry2D.segment_intersects_segment(a, b, p, q) != null:
			return 0.0
		gap = minf(gap, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
		gap = minf(gap, minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, p, q)),
			b.distance_to(Geometry2D.get_closest_point_to_segment(b, p, q))))
	return gap


func _rng(slot: int, side: float, lane: int) -> RandomNumberGenerator:
	_random.seed = hash(Vector4i(_course, slot, int(side), lane))
	return _random


func _pick(colors: Array, rng: RandomNumberGenerator) -> Color:
	return Color(colors[rng.randi() % colors.size()])


func _locate(s: float) -> Vector2:
	s = fposmod(s, _lap)
	var low := 0
	var high := _route.size() - 1
	while low < high:
		var middle := (low + high + 1) >> 1
		if _dist[middle] <= s:
			low = middle
		else:
			high = middle - 1
	var span := maxf(_dist[low + 1] - _dist[low], 0.001)
	return Vector2(low, clampf((s - _dist[low]) / span, 0.0, 1.0))


func _frame(s: float, side: float, depth: float) -> Transform3D:
	# Origin `depth` beyond the verge edge; -Z faces the road and +X runs along
	# it for the right side and against it for the left.
	var at := _locate(s)
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var forward := _flat(_route[j] - _route[i])
	var across := forward.cross(Vector3.UP)
	var origin := _route[i].lerp(_route[j], at.y) + across * side * (lerpf(_verge[i], _verge[j], at.y) + depth)
	origin.y = GROUND
	return Transform3D(Basis.looking_at(-across * side), origin)


func _centre_point(s: float, side: float, lateral: float) -> Vector3:
	var at := _locate(s)
	var i := int(at.x)
	var j := (i + 1) % _route.size()
	var across := _flat(_route[j] - _route[i]).cross(Vector3.UP)
	return _route[i].lerp(_route[j], at.y) + across * side * lateral


func _forward(s: float) -> Vector3:
	var i := int(_locate(s).x)
	return _flat(_route[(i + 1) % _route.size()] - _route[i])


func _piece_frame(a: Vector3, b: Vector3) -> Transform3D:
	var x := _flat(b - a)
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), (a + b) * 0.5)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _flat_length(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


static func _plan(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _inner_bend(s: float, side: float) -> bool:
	var turn := _forward(s - 9.0).cross(_forward(s + 9.0)).y
	return absf(turn) > 0.45 and side == -signf(turn)


func _in_grade(i: int) -> bool:
	for span in _grades:
		if i >= span.x and i <= span.y:
			return true
	return false


func _near_crossing(s: float) -> bool:
	if _crossing < 0.0:
		return false
	var gap := absf(fposmod(s - _crossing + _lap * 0.5, _lap) - _lap * 0.5)
	return gap < 20.0


func _near_ok(s: float) -> bool:
	# Close-in lanes skip the glide, the trench, raised decks and the crossing.
	var i := int(_locate(s).x)
	if _flight.x >= 0 and i >= _flight.x - 1 and i <= _flight.y + 1:
		return false
	if _trench.w > _trench.x and i >= _trench.x - 1 and i <= _trench.w + 1:
		return false
	if absf(_route[i].y) > 0.6 and not _in_grade(i):
		return false
	return not _near_crossing(s)


func _mid_ok(s: float) -> bool:
	return not _near_crossing(s)


## True when a prop of `radius` fits at `at`. Festival props pass `paving`
## to allow paths and plazas; trees and hedges keep off them.
func _free(at: Vector3, radius: float, tree_margin := 0.9, paving := false) -> bool:
	var plan := _plan(at)
	if not _plot.grow(-radius).has_point(plan):
		return false
	if _claimed(plan, radius) or _reserved_at(plan, radius):
		return false
	if not _campus._landscape_clear(at, radius) or not _campus._context_clear(plan, radius, not paving):
		return false
	return not _campus._trees.has_root_near(at, radius + tree_margin)


## True when a circle of `radius` overlaps a claimed prop.
func _claimed(plan: Vector2, radius: float) -> bool:
	for item: Vector3 in _claims.get(Vector2i(floori(plan.x / CLAIM_CELL), floori(plan.y / CLAIM_CELL)), []):
		var gap := item.z + radius
		if plan.distance_squared_to(Vector2(item.x, item.y)) < gap * gap:
			return true
	return false


## True when a circle of `radius` overlaps an indoor room or a set piece.
func _reserved_at(plan: Vector2, radius: float) -> bool:
	for room in _rooms:
		if room.grow(radius).has_point(plan):
			return true
	for area: Rect2 in _reserved.get(Vector2i(floori(plan.x / RESERVATION_CELL), floori(plan.y / RESERVATION_CELL)), []):
		if area.grow(radius).has_point(plan):
			return true
	return false


func _claim(plan: Vector2, radius: float) -> void:
	var reach := radius + CLAIM_REACH
	for z in range(floori((plan.y - reach) / CLAIM_CELL), floori((plan.y + reach) / CLAIM_CELL) + 1):
		for x in range(floori((plan.x - reach) / CLAIM_CELL), floori((plan.x + reach) / CLAIM_CELL) + 1):
			var key := Vector2i(x, z)
			if not _claims.has(key):
				_claims[key] = []
			_claims[key].append(Vector3(plan.x, plan.y, radius))


func _reserve(area: Rect2) -> void:
	var grown := area.grow(RESERVATION_REACH)
	for z in range(floori(grown.position.y / RESERVATION_CELL), floori(grown.end.y / RESERVATION_CELL) + 1):
		for x in range(floori(grown.position.x / RESERVATION_CELL), floori(grown.end.x / RESERVATION_CELL) + 1):
			var key := Vector2i(x, z)
			if not _reserved.has(key):
				_reserved[key] = []
			_reserved[key].append(area)
