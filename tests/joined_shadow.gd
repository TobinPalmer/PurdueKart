extends SceneTree
## A kart's joined shadows take over from every part they cast for, with the same triangles in the
## same places, and stay hidden from the camera.

const Kart := preload("res://racing/kart.gd")
const SHADOWS_ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	var kart := Kart.new()
	root.add_child(kart)
	kart.set_physics_process(false)
	for driver in [0, 1, 11]:
		kart.set_driver_model(driver)
		kart._build_body(Color.RED)
		await process_frame
		var joined := 0
		var surfaces := 0
		for shadow: MeshInstance3D in kart.find_children("*", "MeshInstance3D", true, false):
			if shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and shadow.mesh != null:
				surfaces += shadow.mesh.get_surface_count()
			if shadow.cast_shadow != SHADOWS_ONLY:
				continue
			joined += 1
			surfaces += shadow.mesh.get_surface_count()
			_check_shape(shadow, "driver %d's %s" % [driver, shadow.get_parent().name])
		_check(joined >= 6, "Driver %d's kart joins the shadows of its body, wheels and many-surfaced rig parts (%d)" % [driver, joined])
		_check(surfaces <= 20, "Driver %d's kart casts its shadow in few draws (%d surfaces)" % [driver, surfaces])
	kart.queue_free()
	await process_frame
	print("Joined shadow check failures: ", _failures)
	quit(int(_failures > 0))


func _check_shape(shadow: MeshInstance3D, label: String) -> void:
	var parent := shadow.get_parent() as Node3D
	var parts: Array[Node] = [parent]
	# A wheel or body joins the parts beside it; a rig part joins its own surfaces.
	if not parent is MeshInstance3D or parent.name == &"Bodywork":
		parts.append_array(parent.find_children("*", "MeshInstance3D", true, false))
	var triangles := 0
	var bounds := AABB()
	for part in parts:
		var mesh_part := part as MeshInstance3D
		if mesh_part == null or mesh_part == shadow or mesh_part.mesh == null:
			continue
		_check(mesh_part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s should not cast twice" % label)
		var place := parent.global_transform.affine_inverse() * mesh_part.global_transform
		var box := place * mesh_part.mesh.get_aabb()
		bounds = box if triangles == 0 else bounds.merge(box)
		triangles += mesh_part.mesh.get_faces().size() / 3
	_check(shadow.mesh.get_faces().size() / 3 == triangles, "%s keeps every triangle of its shadow" % label)
	var own := shadow.mesh.get_aabb()
	_check(bounds.grow(0.01).encloses(own), "%s casts from where its parts are" % label)
