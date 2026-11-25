extends RefCounted
## Opaque blade clusters around the whole course, backed by the turf material in the distance.

const GRASS_SHADER := preload("res://map/grass_cover.gdshader")
const TILE_SIZE := 12.0
const CLUSTERS_PER_SIDE := 20
const COVER_DISTANCE := 31.0


static func strip(a: Vector3, b: Vector3, edge_a: Vector3, edge_b: Vector3) -> PackedVector2Array:
	return PackedVector2Array([_xz(a + edge_a), _xz(a - edge_a), _xz(b - edge_b), _xz(b + edge_b)])


static func rectangle(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])


static func build(parent: Node3D, route: PackedVector3Array, edges: PackedVector3Array,
		plot: Rect2, height: float, tint: Color, exclusions: Array[PackedVector2Array]) -> void:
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

	var cover := Node3D.new()
	cover.name = "Grass Cover"
	parent.add_child(cover)
	var material := ShaderMaterial.new()
	material.shader = GRASS_SHADER
	material.set_shader_parameter("turf", tint)
	var mesh := _blade_cluster()
	var random := RandomNumberGenerator.new()
	random.seed = 1869
	for tile in segments:
		var tile_origin := Vector2(tile) * TILE_SIZE
		var center := tile_origin + Vector2.ONE * TILE_SIZE * 0.5
		var instances: Array[Transform3D] = []
		var nearby: Array = segments[tile]
		var blocked: Array = masks.get(tile, [])
		var step_size := TILE_SIZE / CLUSTERS_PER_SIDE
		for row in CLUSTERS_PER_SIDE:
			for column in CLUSTERS_PER_SIDE:
				var jitter := Vector2(random.randf_range(0.12, 0.88), random.randf_range(0.12, 0.88))
				var point := tile_origin + (Vector2(column, row) + jitter) * step_size
				if not plot.has_point(point) or not _in_reach(point, nearby) or _masked(point, blocked):
					continue
				var basis := Basis(Vector3.UP, random.randf() * TAU)
				var size := Vector3(random.randf_range(0.84, 1.13), random.randf_range(0.72, 1.27), 1.0)
				instances.append(Transform3D(basis.scaled_local(size), Vector3(point.x - center.x, 0.0, point.y - center.y)))
		if instances.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = instances.size()
		for i in instances.size():
			batch.set_instance_transform(i, instances[i])
		var patch := MultiMeshInstance3D.new()
		patch.multimesh = batch
		patch.material_override = material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		patch.visibility_range_end = 32.0
		cover.add_child(patch)
		patch.position = Vector3(center.x, height, center.y)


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
