@tool
extends EditorScenePostImport
## Post-import step for the driver GLBs (set as import_script/path in each
## art/drivers/*.glb.import).
##
## Every driver surface is coloured by vertex colours, and the GLBs name their
## materials "Driver <finish>". This swaps each one for the shared material in
## art/drivers/materials/, so all drivers draw with the same few materials.
## Godot's glTF importer leaves vertex colours off for the first primitive of a
## mesh, so the swap is needed for those surfaces to show colour. Unknown
## materials keep their embedded copy with vertex colours turned on.

const MATERIALS := "res://art/drivers/materials/driver_%s.tres"
const PREFIX := "Driver "


func _post_import(scene: Node) -> Object:
	var shared := {}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material == null:
				continue
			var key := material.resource_name
			if not shared.has(key):
				shared[key] = _shared_material(material)
			mesh.surface_set_material(surface, shared[key])
	return scene


func _shared_material(material: Material) -> Material:
	var name := material.resource_name
	if name.begins_with(PREFIX):
		var path := MATERIALS % name.trim_prefix(PREFIX).to_lower()
		if ResourceLoader.exists(path):
			return load(path)
	if material is BaseMaterial3D:
		(material as BaseMaterial3D).vertex_color_use_as_albedo = true
	return material
