extends RefCounted
## Opaque blade clusters around the whole course, backed by the turf material in the distance.
## Course loads plan the clusters on a worker thread while the rest of the course builds:
## start() begins the plan and finish() waits for it, then adds the patches.

const GRASS_SHADER := preload("res://map/grass_cover.gdshader")
const TILE_SIZE := 12.0
const CLUSTERS_PER_SIDE := 20
const COVER_DISTANCE := 31.0

## Planned patches: tile centres, cluster counts and packed cluster transforms.
var _centers := PackedVector2Array()
var _counts := PackedInt32Array()
var _buffers: Array[PackedFloat32Array] = []
var _height := 0.0
var _tint := Color.WHITE
var _task := -1


static func strip(a: Vector3, b: Vector3, edge_a: Vector3, edge_b: Vector3) -> PackedVector2Array:
	return PackedVector2Array([_xz(a + edge_a), _xz(a - edge_a), _xz(b - edge_b), _xz(b + edge_b)])


static func rectangle(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])


## Plans and places the cover on the calling thread.
static func build(parent: Node3D, route: PackedVector3Array, edges: PackedVector3Array,
		plot: Rect2, height: float, tint: Color, exclusions: Array[PackedVector2Array]) -> void:
	var cover := new()
	cover._height = height
	cover._tint = tint
	cover._plan(route, edges, plot, exclusions)
	cover.finish(parent)


## Plans the cover on a worker thread. The plan appends the route strips to
## `exclusions`, so the caller hands that array over and leaves it alone.
func start(route: PackedVector3Array, edges: PackedVector3Array, plot: Rect2, height: float,
		tint: Color, exclusions: Array[PackedVector2Array]) -> void:
	_height = height
	_tint = tint
	_task = WorkerThreadPool.add_task(_plan.bind(route, edges, plot, exclusions), true, "Grass cover")


## Waits for a plan started on a worker thread, then adds its patches under `parent`.
func finish(parent: Node3D) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var cover := Node3D.new()
	cover.name = "Grass Cover"
	parent.add_child(cover)
	var material := ShaderMaterial.new()
	material.shader = GRASS_SHADER
	material.set_shader_parameter("turf", _tint)
	var mesh := _blade_cluster()
	for i in _centers.size():
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = _counts[i]
		batch.buffer = _buffers[i]
		var patch := MultiMeshInstance3D.new()
		patch.multimesh = batch
		patch.material_override = material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		patch.visibility_range_end = 32.0
		cover.add_child(patch)
		patch.position = Vector3(_centers[i].x, _height, _centers[i].y)


## Pure data work with no scene or rendering calls, so it is safe on a worker thread.
func _plan(route: PackedVector3Array, edges: PackedVector3Array, plot: Rect2,
		exclusions: Array[PackedVector2Array]) -> void:
	var segments: Dictionary[Vector2i, Array] = {}
	var masks: Dictionary[Vector2i, Array] = {}
	for i in route.size():
		var next := (i + 1) % route.size()
		var a := _xz(route[i])
		var b := _xz(route[next])
		var region := Rect2(a, Vector2.ZERO).expand(b).grow(COVER_DISTANCE).intersection(plot)
		var segment := PackedVector2Array([a, b])
		for tile in _tiles_in(region):
			if not segments.has(tile):
				segments[tile] = []
			segments[tile].append(segment)
		exclusions.append(strip(route[i], route[next], edges[i], edges[next]))

	# Index the actual paved strips, building footprints and openings once at load time.
	for outline in exclusions:
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			bounds = bounds.expand(point)
		var region := bounds.intersection(plot)
		for tile in _tiles_in(region):
			if segments.has(tile):
				if not masks.has(tile):
					masks[tile] = []
				masks[tile].append([bounds, outline])

	var random := RandomNumberGenerator.new()
	random.seed = 1869
	var step_size := TILE_SIZE / CLUSTERS_PER_SIDE
	for tile in segments:
		var tile_origin := Vector2(tile) * TILE_SIZE
		var center := tile_origin + Vector2.ONE * TILE_SIZE * 0.5
		var cell := Rect2(tile_origin, Vector2.ONE * TILE_SIZE)
		var nearby: Array = segments[tile]
		# Whole tiles inside the plot, or inside one segment's reach, skip those
		# per-point tests. Both regions are convex, so the corners decide.
		var inside := plot.encloses(cell)
		var reached := _reaches(cell, nearby)
		# Each row of clusters only tests the exclusions whose bounds cross it.
		var rows := _mask_rows(masks.get(tile, []), tile_origin.y, step_size)
		var buffer := PackedFloat32Array()
		var count := 0
		for row in CLUSTERS_PER_SIDE:
			var blocked: Array = rows[row]
			for column in CLUSTERS_PER_SIDE:
				var jitter := Vector2(random.randf_range(0.12, 0.88), random.randf_range(0.12, 0.88))
				var point := tile_origin + (Vector2(column, row) + jitter) * step_size
				if not inside and not plot.has_point(point):
					continue
				if not reached and not _in_reach(point, nearby):
					continue
				if not blocked.is_empty() and _masked(point, blocked):
					continue
				var basis := Basis(Vector3.UP, random.randf() * TAU)
				var size := Vector3(random.randf_range(0.84, 1.13), random.randf_range(0.72, 1.27), 1.0)
				basis = basis.scaled_local(size)
				buffer.append_array([basis.x.x, basis.y.x, basis.z.x, point.x - center.x,
					basis.x.y, basis.y.y, basis.z.y, 0.0, basis.x.z, basis.y.z, basis.z.z, point.y - center.y])
				count += 1
		if count == 0:
			continue
		_centers.append(center)
		_counts.append(count)
		_buffers.append(buffer)


static func _tiles_in(region: Rect2) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	if not region.has_area():
		return tiles
	for z in range(floori(region.position.y / TILE_SIZE), ceili(region.end.y / TILE_SIZE)):
		for x in range(floori(region.position.x / TILE_SIZE), ceili(region.end.x / TILE_SIZE)):
			tiles.append(Vector2i(x, z))
	return tiles


static func _in_reach(point: Vector2, segments: Array) -> bool:
	for segment: PackedVector2Array in segments:
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1])) < COVER_DISTANCE * COVER_DISTANCE:
			return true
	return false


static func _reaches(cell: Rect2, segments: Array) -> bool:
	var corners := [cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)]
	for segment: PackedVector2Array in segments:
		var inside := true
		for corner: Vector2 in corners:
			if corner.distance_squared_to(Geometry2D.get_closest_point_to_segment(corner, segment[0], segment[1])) >= COVER_DISTANCE * COVER_DISTANCE:
				inside = false
				break
		if inside:
			return true
	return false


static func _mask_rows(entries: Array, origin_y: float, step_size: float) -> Array:
	var rows := []
	rows.resize(CLUSTERS_PER_SIDE)
	for row in CLUSTERS_PER_SIDE:
		rows[row] = []
	for entry: Array in entries:
		var bounds: Rect2 = entry[0]
		var first := clampi(floori((bounds.position.y - origin_y) / step_size), 0, CLUSTERS_PER_SIDE - 1)
		var last := clampi(floori((bounds.end.y - origin_y) / step_size), 0, CLUSTERS_PER_SIDE - 1)
		if bounds.end.y < origin_y or bounds.position.y >= origin_y + step_size * CLUSTERS_PER_SIDE:
			continue
		for row in range(first, last + 1):
			rows[row].append(entry)
	return rows


static func _masked(point: Vector2, exclusions: Array) -> bool:
	for entry: Array in exclusions:
		if entry[0].has_point(point) and Geometry2D.is_point_in_polygon(point, entry[1]):
			return true
	return false


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


static func _blade_cluster() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 53
	for i in 12:
		var angle := i * 2.399963
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var base := direction * (0.22 * sqrt((i + 0.5) / 12.0))
		var right := direction.cross(Vector3.UP) * random.randf_range(0.010, 0.020)
		var height := random.randf_range(0.075, 0.17)
		var tip := base + direction * height * 0.64 + Vector3.UP * height
		var mid := base.lerp(tip, 0.57) - direction * height * 0.12 + right * 0.64
		for vertex: Vector3 in [base - right, base + right, mid, base - right, mid, tip]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(0.0, clampf(vertex.y / height, 0.0, 1.0)))
			surface.add_vertex(vertex)
	surface.index()
	return surface.commit()
