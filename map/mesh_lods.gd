extends RefCounted
## Distance levels for meshes built in code. Imported models get theirs from the editor.


## A copy of `source` with simplified index buffers that Godot picks by their error in
## pixels on screen, so nearby copies keep every triangle. The vertices are unchanged.
static func build(source: Mesh) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for surface in source.get_surface_count():
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(surface))
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


## Godot measures a batch's error at the scale of its node, not of its instances. Set the
## size of its largest instance here, so that the error stays within the same pixels.
static func fit(batch: MultiMeshInstance3D, largest: float) -> void:
	batch.lod_bias = maxf(1.0, largest)
