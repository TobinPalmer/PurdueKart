extends RefCounted
## Casts a rigid group of parts' shadow from one joined mesh, so the group costs one shadow draw per
## pass instead of one per material. The shadow map only takes depth, so its shape stays the same.

const NAME := "JoinedShadow"

static var _materials := {}


## Takes over the shadows of `parts`, which must all stay still relative to `parent`. Parts with a
## see-through, shader or missing finish keep their own.
static func cast(parent: Node3D, parts: Array) -> void:
	var casting: Array[MeshInstance3D] = []
	var surfaces := 0
	for part: MeshInstance3D in parts:
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and _solid(part):
			casting.append(part)
			surfaces += part.mesh.get_surface_count()
	if surfaces < 2:
		return
	var key := ""
	var poses: Array[Transform3D] = []
	for part in casting:
		var pose := Transform3D.IDENTITY
		var node: Node3D = part
		while node != parent:
			pose = node.transform * pose
			node = node.get_parent_node_3d()
		poses.append(pose)
		key += "%d%s" % [part.mesh.get_instance_id(), pose]
		for surface in part.mesh.get_surface_count():
			key += str(_cull(part, surface))
	# The mesh keeps its joined shadow for as long as it stays loaded itself.
	var source := casting[0].mesh
	var kept: Dictionary = source.get_meta(NAME, {})
	if not kept.has(key):
		kept[key] = _join(casting, poses)
		source.set_meta(NAME, kept)
	var shadow := MeshInstance3D.new()
	shadow.name = NAME
	shadow.mesh = kept[key]
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.layers = casting[0].layers
	parent.add_child(shadow)
	for part in casting:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _solid(part: MeshInstance3D) -> bool:
	if part.mesh == null:
		return false
	for surface in part.mesh.get_surface_count():
		var finish := part.get_active_material(surface) as BaseMaterial3D
		if finish == null or finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or finish.grow:
			return false
	return true


static func _cull(part: MeshInstance3D, surface: int) -> BaseMaterial3D.CullMode:
	return (part.get_active_material(surface) as BaseMaterial3D).cull_mode


static func _join(parts: Array[MeshInstance3D], poses: Array[Transform3D]) -> ArrayMesh:
	# One surface for each way the finishes cull, as that decides which faces cast.
	var groups := {}
	for i in parts.size():
		var mesh := parts[i].mesh
		for surface in mesh.get_surface_count():
			var cull := _cull(parts[i], surface)
			if not groups.has(cull):
				groups[cull] = {&"points": PackedVector3Array(), &"levels": []}
			var group: Dictionary = groups[cull]
			var arrays := mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var first: int = group.points.size()
			var full := PackedInt32Array(range(points.size())) if arrays[Mesh.ARRAY_INDEX] == null \
				else arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			group.points.append_array(poses[i] * points)
			group.levels.append(_levels(mesh, surface, full, first, poses[i].basis.get_scale().abs().x))
	var joined := ArrayMesh.new()
	for cull: int in groups:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = groups[cull].points
		var lods := _merge_levels(groups[cull].levels)
		arrays[Mesh.ARRAY_INDEX] = lods[0.0]
		lods.erase(0.0)
		joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		joined.surface_set_material(joined.get_surface_count() - 1, _material(cull))
	return joined


## A surface's imported distance levels as [error, indices] from the finest, moved on by `first`.
static func _levels(mesh: Mesh, surface: int, full: PackedInt32Array, first: int, size: float) -> Array:
	var levels := [[0.0, _shifted(full, first)]]
	var stored := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	for lod: Dictionary in stored.get("lods", []):
		var data: PackedByteArray = lod.index_data
		var order := PackedInt32Array()
		if stored.vertex_count <= 0xFFFF:
			order.resize(data.size() / 2)
			for n in order.size():
				order[n] = data.decode_u16(n * 2) + first
		else:
			order = _shifted(data.to_int32_array(), first)
		levels.append([lod.edge_length * size, order])
	return levels


static func _shifted(order: PackedInt32Array, first: int) -> PackedInt32Array:
	if first > 0:
		for n in order.size():
			order[n] += first
	return order


## Joins the surfaces' levels: at each error, every surface draws its coarsest level within it.
static func _merge_levels(surfaces: Array) -> Dictionary:
	var errors := [0.0]
	for levels: Array in surfaces:
		for level: Array in levels:
			errors.append(level[0])
	errors.sort()
	var merged := {}
	var last := 0.0
	for error: float in errors:
		# Levels closer than this would hold nearly the same triangles twice.
		if error > 0.0 and error < maxf(last * 1.5, 0.004):
			continue
		last = error
		var order := PackedInt32Array()
		for levels: Array in surfaces:
			var pick: PackedInt32Array = levels[0][1]
			for level: Array in levels:
				if level[0] <= error:
					pick = level[1]
			order.append_array(pick)
		merged[error] = order
	return merged


static func _material(cull: int) -> StandardMaterial3D:
	if not _materials.has(cull):
		var material := StandardMaterial3D.new()
		material.cull_mode = cull as BaseMaterial3D.CullMode
		_materials[cull] = material
	return _materials[cull]
