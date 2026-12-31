extends RefCounted
## Finished PurdueMap buildings, exported by tools/purduemap/export.py into map/buildings/.
##
## Each GLB holds one exterior-only mesh in campus metres, centred on its placement,
## with the landmark colour treatment baked into its vertex colours and a small pm_*
## palette. The campus loads exports near the current lap at 0.65 scale, or, when
## streaming, only those near a camera. Each
## course shows the exports its route clears; SKIPPED_COURSES lists the others. A
## shown export hides the procedural context facades it covers and the old
## map/landmarks/ copy it replaces, which comes back on the courses that
## skip the export.
##
## Course design: buildings_for(course) lists the manifest entries a course shows and
## footprints_for(course) their footprint rings in campus-local game units, the space
## of routes and layout outlines. Keep a new route at least 1.5 units clear of them, or
## add the course to the building's SKIPPED_COURSES entry, then re-run
## tools/purduemap/export.py so ground slabs near the new road are dropped. Manifest
## entries without a file are footprints only and never mounted.
##
## Other scenes with their own copy of part of the campus, such as the battle arena,
## place exports with mount_into().

const Venues := preload("res://map/interiors/venue_courses.gd")
const CourseRoute := preload("res://map/course_route.gd")
const MANIFEST_PATH := "res://map/buildings/manifest.json"
## Course arguments that ask for the exports shown on every course, or on any course.
const EVERY_COURSE := -1
const ANY_COURSE := -2
## Courses whose route runs through a building, by game id. They leave the building
## out of the race world; every other course shows it.
const SKIPPED_COURSES: Dictionary[String, Array] = {
	# These adjacent wings overlap the widened arena and pool race halls.
	"brees_student_athletic_academic_center": [8],
	"france_a_c_rdova_recreational_sports_center": [10],
	# Preserve the two courses built around the original atrium openings.
	"walc": [0, 5],
	# Bell Tower Circuit (route samples 35-43 and 143-147) and Atrium Dash (146-157)
	# cross its site, which has no layout building.
	"brown_laboratory_of_chemistry": [0, 5],
	# Keep the race-aligned procedural facade through Bell Tower Circuit.
	"materials_science_and_electrical_engineering_msee": [0],
	# Union Run's barrier near samples 27-31 runs 0.7 units inside the north wing wall.
	"st_thomas_aquinas": [1],
	# Union Run (samples 92-95) and Union After Hours (129-138) drive through the Union.
	# They keep the old race shell, whose openings and cutaway the route was built for.
	"purdue_memorial_union": [1, 7],
}
## Old landmark copies in map/landmarks/, by file name, and the exports replacing them.
const REPLACED_LANDMARKS := {
	"walc": "walc", "hovde_hall": "hovde_hall",
	"wetherill_laboratory_of_chemistry": "wetherill_laboratory_of_chemistry",
	"bell_tower": "bell_tower", "purdue_memorial_union": "purdue_memorial_union"}
## A context footprint counts as covered when at least this share of its area lies
## under an export, so neighbours that only touch an export keep their facades.
const COVER_SHARE := 0.5
## Lowers the exports so walls that stop at the source ground meet the campus turf.
const GRADE_OFFSET := -0.1
## Broad phase of clear_of: square cells of CELL units, each listing the rings whose
## bounds grown by REACH touch it. Larger clearances test every ring.
const CELL := 16.0
const REACH := 8.0
## World units past the edge of sight at which a streamed export starts loading, and how
## much further a camera must be before it is released again.
const STREAM_LEAD := 35.0
const STREAM_KEEP := 25.0
const RANGE_MARGIN := 12.0
## stream() rests until a camera has moved this far. It stays under RANGE_MARGIN, so nothing
## comes into sight in between.
const STREAM_STRIDE := 4.0
## How far, in game units, an export's surface may stand in front of the point dressing
## hangs from before the dressing would be buried in it, and how far behind a facade
## line an export's replacing wall may stand and still carry that facade's dressing.
const WALL_BURY := 0.4
const WALL_SETBACK := 1.0

static var _manifest: Dictionary

## Manifest entries that can be mounted, in manifest order.
var buildings: Array[Dictionary] = []
var _scale := 0.65
## Footprint rings in campus-local game units, their bounds and the building each
## belongs to, as an index into `buildings`.
var _rings: Array[PackedVector2Array] = []
var _ring_bounds: Array[Rect2] = []
var _ring_owner := PackedInt32Array()
var _every_ring := PackedInt32Array()
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}
## Each ring grown by a whole number of quarter units, keyed by ring and quarters,
## built the first time clear_of needs it.
var _grown: Dictionary[Vector2i, Array] = {}
## Mounted exports, null where loading failed, and whether each is shown.
var _nodes: Array[Node3D] = []
var _shown: Array[bool] = []
## Whether each export comes within sight of the current lap.
var _in_reach: Array[bool] = []
## Loads only the exports near a camera, through stream(), rather than the whole lap's.
var streaming := false
var _loading: Dictionary[int, bool] = {}
var _streamed_views := PackedVector3Array()
## The node the exports are mounted under, whose space is campus-local game units,
## and each export's triangle meshes, indexed the first time a wall test needs them.
var _holder: Node3D
var _palette: Dictionary
var _range := 190.0
var _route_bounds := Rect2()
var _route_points := PackedVector2Array()
var _course := -1
var _parent: Node3D
var _triangles: Dictionary[int, Array] = {}


## The parsed manifest, read once.
static func manifest() -> Dictionary:
	if _manifest.is_empty() and FileAccess.file_exists(MANIFEST_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary:
			_manifest = parsed
		else:
			push_error("The PurdueMap building manifest could not be read: " + MANIFEST_PATH)
	return _manifest


## Manifest entries whose GLB is in the project, in manifest order.
static func entries() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in manifest().get("buildings", []):
		if entry.has("file") and ResourceLoader.exists(entry.file):
			found.append(entry)
	return found


## True when `course` shows the export `id`. EVERY_COURSE asks whether no course
## skips it and ANY_COURSE whether any course shows it.
static func shown_on(id: String, course: int) -> bool:
	var skipped: Array = SKIPPED_COURSES.get(id, [])
	if course == EVERY_COURSE:
		return skipped.is_empty()
	if course == ANY_COURSE:
		return true
	return not skipped.has(course)


## Manifest entries of the exports that `course` shows.
static func buildings_for(course: int) -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	for entry in entries():
		if shown_on(String(entry.id), course):
			shown.append(entry)
	return shown


## Footprint rings of the exports that `course` shows, in campus-local game units.
static func footprints_for(course: int) -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	var scale := float(manifest().get("scale", 0.65))
	for entry in buildings_for(course):
		rings.append_array(outlines(entry, scale))
	return rings


## Footprint rings of a manifest entry in campus-local game units at `scale` units
## per metre: x east, y south.
static func outlines(entry: Dictionary, scale: float) -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	for ring: Array in entry.get("footprint_m", []):
		var outline := PackedVector2Array()
		for point: Array in ring:
			outline.append(Vector2(point[0] * scale, -point[1] * scale))
		rings.append(outline)
	return rings


## Reads the exports that can be mounted. Footprints are kept in campus-local game
## units, the space of the layout outlines, so `covers` compares like with like.
func _init(scale: float) -> void:
	_scale = scale
	buildings = entries()
	for index in buildings.size():
		for outline in outlines(buildings[index], scale):
			var ring := _rings.size()
			var bounds := _bounds(outline)
			_rings.append(outline)
			_ring_bounds.append(bounds)
			_ring_owner.append(index)
			_every_ring.append(ring)
			var first := _cell(bounds.position - Vector2.ONE * REACH)
			var last := _cell(bounds.end + Vector2.ONE * REACH)
			for y in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					var listed: PackedInt32Array = _cells.get(Vector2i(x, y), PackedInt32Array())
					listed.append(ring)
					_cells[Vector2i(x, y)] = listed
	_nodes.resize(buildings.size())
	_shown.resize(buildings.size())
	_in_reach.resize(buildings.size())


## True when `course` shows the old landmark copy `id`, because no export stands in for it there.
func shows_landmark(id: String, course: int) -> bool:
	var index := _index_of(REPLACED_LANDMARKS.get(id, ""))
	return index < 0 or not shown_on(String(buildings[index].id), course)


## Keep metadata for the entire campus. Only load meshes within sight of this lap.
## `materials` maps the pm_* palette names to campus surface materials.
func mount(parent: Node3D, materials: Dictionary) -> void:
	if buildings.is_empty():
		return
	_holder = Node3D.new()
	_holder.name = "PurdueMap Exports"
	_holder.scale = Vector3.ONE * _scale
	_holder.position.y = GRADE_OFFSET
	parent.add_child(_holder)
	_parent = parent
	_palette = materials


func set_range(distance: float) -> void:
	if is_equal_approx(distance, _range):
		return
	_range = distance
	if _course >= 0:
		_refresh()


## Test the curved corridor inside the lap bounds. The allowance in _refresh
## covers the camera setback, road width and spacing between route samples.
func _within_reach(bounds: Rect2, reach: float) -> bool:
	for point in _route_points:
		if point.distance_squared_to(point.clamp(bounds.position, bounds.end)) <= reach * reach:
			return true
	return false


func _refresh() -> void:
	_streamed_views.clear()
	# The route is in local units, visibility_range_end uses world units.
	var reach := _range / CourseRoute.WORLD_SCALE + 20.0
	var view := _route_bounds.grow(reach)
	for index in buildings.size():
		var entry := buildings[index]
		var bounds := _plan_bounds(index)
		_shown[index] = shown_on(entry.id, _course)
		_in_reach[index] = _shown[index] and view.intersects(bounds) and _within_reach(bounds, reach)
		if not _in_reach[index]:
			_release(index)
		elif _nodes[index]:
			_set_look(index)
		elif not streaming:
			_mount(index)


## Keeps the exports near `views`, world positions of the cameras, and releases the rest.
## Loading runs on worker threads and mounts one export a call. An export already within
## sight, as after a camera cut, is mounted at once so it never pops in.
func stream(views: PackedVector3Array) -> void:
	if not streaming or views.is_empty() or (_loading.is_empty() and _near_last(views)):
		return
	_streamed_views = views.duplicate()
	var mounted := false
	for index in buildings.size():
		var distance := INF
		var sight := 0.0
		if _in_reach[index]:
			var bounds := _plan_bounds(index)
			var center := bounds.get_center() * CourseRoute.WORLD_SCALE
			sight = _sight(bounds) + RANGE_MARGIN
			for view in views:
				distance = minf(distance, center.distance_to(Vector2(view.x, view.z)))
		if _nodes[index]:
			if distance > sight + STREAM_LEAD + STREAM_KEEP:
				_release(index)
		elif distance <= sight:
			_mount(index)
		elif _loading.has(index):
			if ResourceLoader.load_threaded_get_status(buildings[index].file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if distance > sight + STREAM_LEAD + STREAM_KEEP:
				_take(index)
			elif not mounted:
				_mount(index)
				mounted = true
		elif distance <= sight + STREAM_LEAD:
			if ResourceLoader.load_threaded_request(buildings[index].file) == OK:
				_loading[index] = true


func _near_last(views: PackedVector3Array) -> bool:
	if views.size() != _streamed_views.size():
		return false
	for i in views.size():
		if views[i].distance_squared_to(_streamed_views[i]) > STREAM_STRIDE * STREAM_STRIDE:
			return false
	return true


## Releases every mounted export. The next show_course() or stream() loads them again.
func release_all() -> void:
	_streamed_views.clear()
	for index in buildings.size():
		_release(index)


func _plan_bounds(index: int) -> Rect2:
	var limits: Array = buildings[index].bounds_m
	var lo := Vector2(limits[0][0], -limits[1][1]) * _scale
	var hi := Vector2(limits[0][1], -limits[1][0]) * _scale
	return Rect2(lo, hi - lo)


func _sight(bounds: Rect2) -> float:
	return _range + bounds.size.length() * 0.5


## The export's scene, waiting for its worker thread if one is still loading it.
func _take(index: int) -> PackedScene:
	if _loading.erase(index):
		return ResourceLoader.load_threaded_get(buildings[index].file) as PackedScene
	return load(buildings[index].file) as PackedScene


func _release(index: int) -> void:
	if _nodes[index]:
		_nodes[index].queue_free()
		_nodes[index] = null
		_triangles.erase(index)


func _mount(index: int) -> void:
	var entry := buildings[index]
	var asset := _take(index)
	if not asset:
		push_error("Could not load " + String(entry.file))
		_in_reach[index] = false
		return
	var building := asset.instantiate() as Node3D
	building.name = entry.id
	var materials := _palette
	if entry.id in Venues.BUILDINGS:
		materials = _palette.duplicate()
		for key in materials:
			materials[key] = _palette[key].duplicate()
	_dress(building, materials, {})
	_nodes[index] = building
	_set_look(index)
	_holder.add_child(building)


## Sets how far a mounted export is drawn and whether its race hall stands open.
func _set_look(index: int) -> void:
	var bounds := _plan_bounds(index)
	var slot := Venues.BUILDINGS.find(buildings[index].id)
	for mesh: MeshInstance3D in _nodes[index].find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = _sight(bounds)
		mesh.visibility_range_end_margin = RANGE_MARGIN
		if slot < 0:
			continue
		# Replace only the ground storey for the active race. The upper
		# facade, roof and every other course keep their original finish.
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_surface_override_material(surface) as ShaderMaterial
			if mat:
				var active: bool = _course >= Venues.FIRST and slot in Venues.HALLS[_course - Venues.FIRST]
				var cut := bounds.grow(1.0)
				var low := cut.position * CourseRoute.WORLD_SCALE
				var high := cut.end * CourseRoute.WORLD_SCALE
				mat.set_shader_parameter("race_cut_min", Vector4(low.x, -2, low.y, float(active)))
				mat.set_shader_parameter("race_cut_max", Vector4(high.x, 7.0 * CourseRoute.WORLD_SCALE, high.y, 0))


## Mounts the exports named in `ids` under `parent`, for scenes that build their own
## copy of part of the campus, such as the battle arena. Each export becomes its own
## node, `scale` parent units per metre, moved by `offset` (x and z in parent units)
## from the campus origin, so the caller can nudge one further. `materials` maps the
## pm_* palette names to override materials; without one a surface keeps the export's
## own palette material, coloured by the baked vertex colours. Returns the mounted
## nodes by id. Ids without an export in the project are left out, so the caller can
## keep its own stand-in for them.
static func mount_into(parent: Node3D, ids: PackedStringArray, offset := Vector2.ZERO, scale := 0.65,
		materials := {}) -> Dictionary[String, Node3D]:
	var mounted: Dictionary[String, Node3D] = {}
	var found := {}
	for entry in entries():
		found[String(entry.id)] = entry
	var tinted := {}
	for id in ids:
		if not found.has(id):
			push_warning("There is no PurdueMap building export named " + id)
			continue
		var asset := load(found[id].file) as PackedScene
		if not asset:
			push_error("The PurdueMap building could not be loaded: " + String(found[id].file))
			continue
		var building := asset.instantiate() as Node3D
		building.name = id
		building.scale = Vector3.ONE * scale
		building.position = Vector3(offset.x, GRADE_OFFSET, offset.y)
		parent.add_child(building)
		_dress(building, materials, tinted)
		mounted[id] = building
	return mounted


## Gives each surface of `building` the material `materials` holds for its pm_* palette
## name. Other surfaces keep the export's palette material, switched to its baked
## vertex colours; `tinted` caches those copies by name across exports.
static func _dress(building: Node3D, materials: Dictionary, tinted: Dictionary) -> void:
	for object: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
		for i in object.mesh.get_surface_count():
			var source := object.mesh.surface_get_material(i)
			var label: String = source.resource_name if source else object.mesh.surface_get_name(i)
			if materials.has(label):
				object.set_surface_override_material(i, materials[label])
			elif source is BaseMaterial3D and not (source as BaseMaterial3D).vertex_color_use_as_albedo:
				if not tinted.has(label):
					var copy := source.duplicate() as BaseMaterial3D
					copy.vertex_color_use_as_albedo = true
					tinted[label] = copy
				object.set_surface_override_material(i, tinted[label])


## Shows the exports that `course` mounts and hides the others, bringing back the
## old landmark copies of hidden replacements.
func show_course(course: int, route: PackedVector3Array) -> void:
	_course = course
	_route_bounds = Rect2(Vector2(route[0].x, route[0].z), Vector2.ZERO)
	_route_points.clear()
	for p in route:
		_route_points.append(Vector2(p.x, p.z))
		_route_bounds = _route_bounds.expand(Vector2(p.x, p.z))
	_refresh()


## True when the mounted exports that `course` shows cover most of the given layout
## outline. EVERY_COURSE and ANY_COURSE count the exports shown on every course or on
## any course.
func covers(outline: PackedVector2Array, course: int) -> bool:
	var area := _area(outline)
	if area <= 0.0:
		return false
	var bounds := _bounds(outline)
	var covered := 0.0
	for i in _rings.size():
		if not _ring_bounds[i].intersects(bounds) or not _shows(_ring_owner[i], course):
			continue
		# Two simple polygons intersect without holes, so the pieces simply add up.
		for piece in Geometry2D.intersect_polygons(outline, _rings[i]):
			covered += _area(piece)
	return covered >= area * COVER_SHARE


## True when `point`, in campus-local game units, stands at least `clearance` outside
## every shown export, so trees and props planted there keep out of its walls.
func clear_of(point: Vector2, clearance: float) -> bool:
	# Pad the broad phase for rounding and Rect2's exclusive right and bottom edges.
	var margin := absf(clearance) + 0.01
	var clearance_squared := clearance * clearance
	var quarters := ceili(margin * 4.0)
	var near := _every_ring
	if margin <= REACH:
		near = _cells.get(_cell(point), PackedInt32Array())
	for i: int in near:
		if not _shown[_ring_owner[i]] or not _ring_bounds[i].grow(margin).has_point(point) \
				or not _within(point, i, quarters):
			continue
		var outline := _rings[i]
		if Geometry2D.is_point_in_polygon(point, outline):
			return false
		for k in outline.size():
			var nearest := Geometry2D.get_closest_point_to_segment(point, outline[k], outline[(k + 1) % outline.size()])
			if point.distance_squared_to(nearest) < clearance_squared:
				return false
	return true


## True when the segment from `from` to `to` touches a shown export, so dressing on a
## wall at `to` that faces `from` would be buried in the export.
func crosses(from: Vector2, to: Vector2) -> bool:
	var bounds := Rect2(from, Vector2.ZERO).expand(to)
	for i in _rings.size():
		if _shown[_ring_owner[i]] and _ring_bounds[i].intersects(bounds, true) and _touches(_rings[i], from, to):
			return true
	return false


## Where dressing for the facade line at `wall` should hang, probing straight out from
## `near` (campus-local game units, in front of the line) at the given heights, the
## first being the height it hangs from. Where no export `replaced` the facade, that
## is `wall` itself unless a shown export stands in front of it. Where one did, it is
## the export's own wall at the first height, in front of the line or up to
## WALL_SETBACK behind it, so the dressing is neither left floating nor buried, and
## the export must not stand further forward below it. Returns null where dressing
## has no such place. Footprint rings take in eaves and cornices at every height, so
## this tests the export's triangles.
func wall_point(near: Vector2, wall: Vector2, heights: PackedFloat32Array, replaced: bool) -> Variant:
	var direction := near.direction_to(wall)
	var end := wall + direction * (WALL_SETBACK if replaced else 0.0)
	var hang := near.distance_to(wall)
	for k in heights.size():
		var height := heights[k]
		var surface := surface_distance(Vector3(near.x, height, near.y), Vector3(end.x, height, end.y))
		if k == 0 and replaced:
			if surface == INF:
				return null
			hang = surface
		elif surface < hang - WALL_BURY:
			return null
	return near + direction * hang


## Distance from `from` towards `to`, campus-local game units, to the first surface of a
## shown export on the segment between them, or INF where the segment meets none.
## Only exports whose footprint the segment touches have their triangles indexed.
func surface_distance(from: Vector3, to: Vector3) -> float:
	var start := Vector2(from.x, from.z)
	var end := Vector2(to.x, to.z)
	var bounds := Rect2(start, Vector2.ZERO).expand(end)
	var nearest := INF
	var tested := {}
	for i in _rings.size():
		var index := _ring_owner[i]
		if tested.has(index) or not _shown[index] or not _ring_bounds[i].intersects(bounds, true) \
				or not _touches(_rings[i], start, end):
			continue
		tested[index] = true
		for part: Array in _triangles_of(index):
			var into: Transform3D = part[0]
			var hit := (part[1] as TriangleMesh).intersect_segment(into * from, into * to)
			if not hit.is_empty():
				nearest = minf(nearest, from.distance_to(into.affine_inverse() * Vector3(hit.position)))
	return nearest


## Footprint rings of the shown exports in campus-local game units.
func footprints() -> Array[PackedVector2Array]:
	var shown: Array[PackedVector2Array] = []
	for i in _rings.size():
		if _shown[_ring_owner[i]]:
			shown.append(_rings[i])
	return shown


func _shows(index: int, course: int) -> bool:
	return shown_on(String(buildings[index].id), course)


## The triangle meshes of an export's surfaces, each paired with the transform from
## campus-local game units into its mesh space. Built once, on first use.
func _triangles_of(index: int) -> Array:
	if not _in_reach[index]:
		return []
	if not _nodes[index]:
		# Dressing is fitted to a wall before any camera has streamed it in.
		_mount(index)
		if not _nodes[index]:
			return []
	if _triangles.has(index):
		return _triangles[index]
	var parts := []
	for object: MeshInstance3D in _nodes[index].find_children("*", "MeshInstance3D", true, false):
		var triangles: TriangleMesh = object.mesh.generate_triangle_mesh() if object.mesh else null
		if not triangles:
			continue
		var xform := Transform3D.IDENTITY
		var node: Node = object
		while node and node != _parent:
			xform = (node as Node3D).transform * xform
			node = node.get_parent()
		parts.append([xform.affine_inverse(), triangles])
	_triangles[index] = parts
	return parts


## False when `point` lies outside ring `ring` grown by `quarters` quarter units. A
## square join cuts each corner off beyond the round one, so the grown ring takes in
## every point that close to the ring and clear_of can skip its exact test there.
func _within(point: Vector2, ring: int, quarters: int) -> bool:
	var key := Vector2i(ring, quarters)
	if not _grown.has(key):
		_grown[key] = Geometry2D.offset_polygon(_rings[ring], quarters * 0.25, Geometry2D.JOIN_SQUARE)
	var grown: Array = _grown[key]
	if grown.is_empty():
		return true
	for outline: PackedVector2Array in grown:
		if Geometry2D.is_point_in_polygon(point, outline):
			return true
	return false


static func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))


static func _touches(outline: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(from, outline) or Geometry2D.is_point_in_polygon(to, outline):
		return true
	for k in outline.size():
		if Geometry2D.segment_intersects_segment(from, to, outline[k], outline[(k + 1) % outline.size()]) != null:
			return true
	return false


func _index_of(id: String) -> int:
	for index in buildings.size():
		if not id.is_empty() and buildings[index].id == id:
			return index
	return -1


static func _bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	return bounds


static func _area(polygon: PackedVector2Array) -> float:
	var twice := 0.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		twice += a.x * b.y - b.x * a.y
	return absf(twice) * 0.5
