extends Node3D
## Surveyed positions stay fixed. Small spatial batches keep the scene cheap to
## draw, and trees beyond the racing corridor use simpler crowns.

const MeshLods := preload("res://map/mesh_lods.gd")
const DATA_PATH := "res://map/campus_trees.json"
const _CELL_SIZE := 48.0
# Trees within this distance of the route get fuller crowns.
const CROWN_REACH := 95.0
const _PALETTE := [
	Color("#3f7643"), Color("#568447"), Color("#638c42"), Color("#477550"), Color("#728b48"),
]

var _full_crown: ArrayMesh
var _simple_crown: ArrayMesh
var roots := PackedVector3Array()
var _cells: Dictionary[Vector2i, Array] = {}


static func read_rows() -> Array:
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if document is Dictionary:
		return document.get("trees", [])
	push_error("The campus tree inventory could not be loaded: " + DATA_PATH)
	return []


func add_tree(id: int, at: Vector3, distance: float) -> void:
	var cell := _cell(Vector2(at.x, at.z))
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append([id, at, distance])
	roots.append(at)


func has_root_near(point: Vector3, radius: float) -> bool:
	var at := Vector2(point.x, point.z)
	var limit := Vector2.ONE * radius
	var first := _cell(at - limit)
	var last := _cell(at + limit)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for row: Array in _cells.get(Vector2i(x, z), []):
				var root: Vector3 = row[1]
				if at.distance_squared_to(Vector2(root.x, root.z)) < radius * radius:
					return true
	return false


func build(bark: Material, leaves: Material) -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.10
	trunk_mesh.bottom_radius = 0.18
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 0
	trunk_mesh.height = 1.0
	_full_crown = _crown_mesh(10, 6)
	_simple_crown = _crown_mesh(6, 3)
	var rng := RandomNumberGenerator.new()
	for cell: Vector2i in _cells:
		var trunks: Array[Transform3D] = []
		var crowns: Array[Transform3D] = []
		var colors: Array[Color] = []
		var shadows := false
		var widest := 1.0
		for row: Array in _cells[cell]:
			var at: Vector3 = row[1]
			var distance: float = row[2]
			shadows = shadows or distance < 68.0
			rng.seed = row[0]
			var height := rng.randf_range(2.45, 4.50)
			var spread := rng.randf_range(1.8, 3.65)
			widest = maxf(widest, spread)
			var green: Color = _PALETTE[rng.randi_range(0, _PALETTE.size() - 1)]
			var crown := at + Vector3.UP * height
			trunks.append(Transform3D(Basis.from_scale(Vector3(spread * 0.52, height, spread * 0.52)),
				at + Vector3.UP * height * 0.5))
			crowns.append(Transform3D(Basis.from_scale(Vector3(spread, spread * 0.83, spread)), crown))
			colors.append(green.darkened(0.12))
			var count := 5 if distance < 35.0 else (2 if distance < CROWN_REACH else 0)
			var phase := rng.randf() * TAU
			for i in count:
				var angle := phase + TAU * float(i) / count
				var spread_offset := spread * rng.randf_range(0.28, 0.47)
				var offset := Vector3(cos(angle) * spread_offset, rng.randf_range(0.22, 1.60),
					sin(angle) * spread_offset)
				var size := spread * rng.randf_range(0.51, 0.78)
				crowns.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(size, size * 0.94, size)),
					crown + offset))
				colors.append(green.lightened(rng.randf_range(0.03, 0.19)))
		_batch(trunk_mesh, bark, trunks, [], shadows)
		MeshLods.fit(_batch(_full_crown, leaves, crowns, colors, shadows), widest)


static func _crown_mesh(segments: int, rings: int) -> ArrayMesh:
	var crown := SphereMesh.new()
	crown.radial_segments = segments
	crown.rings = rings
	return MeshLods.build(crown)


static func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / _CELL_SIZE), floori(point.y / _CELL_SIZE))


func _batch(mesh: Mesh, material: Material, transforms: Array[Transform3D], colors: Array[Color],
		shadows: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not colors.is_empty()
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
		if multimesh.use_colors:
			multimesh.set_instance_color(i, colors[i].srgb_to_linear())
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multimesh
	batch.material_override = material
	if not shadows:
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return batch


func set_range(distance: float) -> void:
	# Add half a cell diagonal for trees clustered at the near edge.
	for batch: MultiMeshInstance3D in get_children():
		if batch.multimesh.mesh in [_full_crown, _simple_crown]:
			batch.multimesh.mesh = _simple_crown if distance <= 115.0 else _full_crown
		batch.visibility_range_end = distance + 34.0
		batch.visibility_range_end_margin = 10.0
