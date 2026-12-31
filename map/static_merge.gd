extends RefCounted
## Joins the still parts of a set piece that share a finish, so each finish costs one
## draw per pass instead of one per part. What it draws stays the same.


## Merges the opaque, childless meshes under `root`. Parts in `moving`, and any part with
## a script, a shader material or its own look, stay separate nodes.
static func merge(root: Node3D, moving: Array = []) -> void:
	var groups := {}
	_collect(root, Transform3D.IDENTITY, moving, groups)
	for key: Array in groups:
		var parts: Array = groups[key]
		if parts.size() < 2:
			continue
		var joined := MeshInstance3D.new()
		joined.mesh = _join(parts)
		joined.material_override = key[0]
		joined.cast_shadow = key[1]
		joined.visibility_range_end = key[2]
		root.add_child(joined)
		for part: Array in parts:
			var node := part[0] as MeshInstance3D
			node.get_parent().remove_child(node)
			node.free()


static func _join(parts: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var arrays := (part[0] as MeshInstance3D).mesh.surface_get_arrays(0)
		var pose: Transform3D = part[1]
		var first := vertices.size()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		vertices.append_array(pose * points)
		# SurfaceTool.append_from() would skew the normals of a stretched part.
		var turned: PackedVector3Array = Transform3D(pose.basis.inverse().transposed(), Vector3.ZERO) \
			* (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		for i in turned.size():
			turned[i] = turned[i].normalized()
		normals.append_array(turned)
		if arrays[Mesh.ARRAY_INDEX] == null:
			indices.append_array(range(first, vertices.size()))
		else:
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				indices.append(first + index)
	var joined := []
	joined.resize(Mesh.ARRAY_MAX)
	joined[Mesh.ARRAY_VERTEX] = vertices
	joined[Mesh.ARRAY_NORMAL] = normals
	joined[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined)
	return mesh


## Joined parts keep only positions and normals, so a finish that reads UVs, tangents or
## vertex colours stays out.
static func _plain(finish: BaseMaterial3D) -> bool:
	return (finish != null and finish.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and not finish.vertex_color_use_as_albedo and not finish.normal_enabled
		and finish.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED
		and range(BaseMaterial3D.TEXTURE_MAX).all(func(slot: int): return finish.get_texture(slot) == null))


static func _collect(node: Node, frame: Transform3D, moving: Array, groups: Dictionary) -> void:
	for child in node.get_children():
		var spatial := child as Node3D
		if spatial == null or spatial in moving or spatial.get_script() != null or not spatial.visible:
			continue
		var pose := frame * spatial.transform
		var part := child as MeshInstance3D
		if part == null or part.get_child_count() > 0:
			_collect(child, pose, moving, groups)
			continue
		var finish := part.material_override as BaseMaterial3D
		if (not _plain(finish) or part.mesh == null or part.mesh.get_surface_count() != 1
				or part.transparency > 0.0 or part.layers != 1 or pose.basis.determinant() <= 0.0
				or (part.mesh is ArrayMesh
					and part.mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES)):
			continue
		var key := [finish, part.cast_shadow, part.visibility_range_end]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([part, pose])
