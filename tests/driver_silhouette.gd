extends SceneTree
## Driver heads must sit on a body: seen square from behind (or the front), the centre
## column of every driver model is covered from the chest to the head, so no race or menu
## view sees daylight between the head and the collar.

const DriverRoster := preload("res://racing/driver_roster.gd")
## Driver-space heights (metres above the seat) that must be covered without a gap: from
## the chest, inside the torso, to the middle of the head.
const SPAN := Vector2(0.30, 0.70)
const COLUMNS := [-0.02, 0.0, 0.02]
const MAX_GAP := 0.002


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var checked := 0
	for driver in DriverRoster.TOTAL:
		var scene := DriverRoster.model_for(driver)
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		root.add_child(model)
		var triangles := _triangles(model)
		for x in COLUMNS:
			var gap := _largest_gap(triangles, x)
			if gap.y - gap.x > MAX_GAP:
				push_error("%s shows a %.3f m gap between head and body at x %.2f (y %.3f to %.3f)"
					% [DriverRoster.name_for(driver), gap.y - gap.x, x, gap.x, gap.y])
				failures += 1
		checked += 1
		model.queue_free()
		await process_frame
	if checked == 0:
		push_error("No driver models were found")
		failures += 1
	if failures == 0:
		print("Driver silhouette checks passed (%d models)" % checked)
	quit(0 if failures == 0 else 1)


## Every triangle of the model's meshes in the model's own (driver) space.
func _triangles(model: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inverse := model.global_transform.affine_inverse()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var mesh := mesh_instance.mesh
		if mesh == null:
			continue
		var to_model := inverse * mesh_instance.global_transform
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices == null or (indices as PackedInt32Array).is_empty():
				for v in vertices:
					out.append(to_model * v)
			else:
				for i in indices:
					out.append(to_model * vertices[i])
	return out


## The largest uncovered stretch of SPAN where the plane x = column cuts no triangle.
func _largest_gap(triangles: PackedVector3Array, column: float) -> Vector2:
	var spans: Array[Vector2] = []
	for t in range(0, triangles.size() - 2, 3):
		var a := triangles[t]
		var b := triangles[t + 1]
		var c := triangles[t + 2]
		var low := minf(a.x, minf(b.x, c.x))
		var high := maxf(a.x, maxf(b.x, c.x))
		if column < low or column > high or is_equal_approx(low, high):
			continue
		var ys: Array[float] = []
		for edge in [[a, b], [b, c], [c, a]]:
			var p: Vector3 = edge[0]
			var q: Vector3 = edge[1]
			if (p.x - column) * (q.x - column) <= 0.0 and not is_equal_approx(p.x, q.x):
				ys.append(lerpf(p.y, q.y, (column - p.x) / (q.x - p.x)))
		if ys.size() >= 2:
			spans.append(Vector2(ys.min(), ys.max()))
	spans.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.x < v.x)
	var reach := SPAN.x
	var worst := Vector2(SPAN.x, SPAN.x)
	for span in spans:
		if span.x > reach and span.x - reach > worst.y - worst.x:
			worst = Vector2(reach, minf(span.x, SPAN.y))
		reach = maxf(reach, span.y)
		if reach >= SPAN.y:
			break
	if reach < SPAN.y and SPAN.y - reach > worst.y - worst.x:
		worst = Vector2(reach, SPAN.y)
	return worst
