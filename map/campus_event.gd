extends Node3D

var _plane: Node3D
var _propeller: Node3D
var _steam: Array[MeshInstance3D] = []
var _time := 0.0


func setup(course_index: int) -> void:
	if course_index == 0:
		_build_locomotive()
	else:
		_build_plane()
		_fly_plane()


func _process(delta: float) -> void:
	_time += delta
	if _plane:
		_fly_plane()
		_propeller.rotate_object_local(Vector3.FORWARD, 23.0 * delta)
	for i in _steam.size():
		var phase := fposmod(_time * 0.52 + i / float(_steam.size()), 1.0)
		var puff := _steam[i]
		puff.position = Vector3(-0.18 * phase + 0.23 * sin(phase * 4.0), 3.49 + phase * 2.75, -2.90 - phase * 1.3)
		puff.scale = Vector3(1.1, 0.8, 1.0) * (0.27 + sin(phase * PI) * 1.02)
		puff.transparency = smoothstep(0.44, 1.0, phase)


func _finish(color: String, metal: float = 0.0, roughness: float = 0.47, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.metallic = metal
	material.roughness = roughness
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = Color(color)
		material.emission_energy_multiplier = glow
	return material


func _mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	parent.add_child(visual)
	visual.position = at
	return visual


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, material, at)


func _tube(parent: Node3D, start: Vector3, finish: Vector3, bottom: float, top: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 24
	mesh.height = start.distance_to(finish)
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	var visual := _mesh(parent, mesh, material, (start + finish) * 0.5)
	var axis := start.direction_to(finish)
	var cross_axis := Vector3.FORWARD if absf(axis.dot(Vector3.FORWARD)) < 0.98 else Vector3.RIGHT
	var right := axis.cross(cross_axis).normalized()
	visual.basis = Basis(right, axis, right.cross(axis))
	return visual


func _ellipsoid(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 24
	mesh.rings = 12
	var visual := _mesh(parent, mesh, material, at)
	visual.scale = size
	return visual


func _build_locomotive() -> void:
	var train := Node3D.new()
	train.name = "Old Gold locomotive exhibit"
	add_child(train)
	train.position = Vector3(-22.1, 0.02, -3.4)
	train.rotation.y = deg_to_rad(28.0)
	var lacquer := _finish("#22343e", 0.25, 0.24)
	var gold := _finish("#bb873e", 0.58, 0.27)
	var polished := _finish("#e7b86a", 0.49, 0.24)
	var charcoal := _finish("#34343c", 0.38, 0.53)
	var glass := _finish("#366779", 0.28, 0.19)
	var stone := _finish("#a0937b")
	var timber := _finish("#56493a")
	var ivory := _finish("#ffe4a2", 0.0, 0.24, 0.7)
	_box(train, Vector3(0, 0.06, 0.25), Vector3(3.80, 0.24, 11.60), stone)
	for index in range(21):
		_box(train, Vector3(0, 0.22, -4.78 + index * 0.51), Vector3(2.95, 0.115, 0.18), timber)
	for edge: float in [-1.0, 1.0]:
		_box(train, Vector3(edge * 0.87, 0.32, 0.25), Vector3(0.12, 0.13, 11.10), charcoal)
		_box(train, Vector3(edge * 0.87, 0.39, 0.25), Vector3(0.16, 0.042, 11.10), polished)
	_box(train, Vector3(0, 0.96, -0.40), Vector3(2.25, 0.42, 6.8), charcoal)
	_box(train, Vector3(0, 1.17, -0.5), Vector3(2.47, 0.13, 6.9), gold)
	_tube(train, Vector3(0, 2.04, 1.20), Vector3(0, 2.04, -3.56), 0.89, 0.84, lacquer)
	_tube(train, Vector3(0, 2.04, -3.56), Vector3(0, 2.04, -3.74), 0.86, 0.83, polished)
	_tube(train, Vector3(0, 2.04, -3.73), Vector3(0, 2.04, -3.81), 0.69, 0.62, charcoal)
	_tube(train, Vector3(0, 2.67, -2.90), Vector3(0, 3.34, -2.90), 0.27, 0.20, lacquer)
	_tube(train, Vector3(0, 3.34, -2.90), Vector3(0, 3.46, -2.90), 0.31, 0.32, polished)
	_tube(train, Vector3(0, 3.00, -3.43), Vector3(0, 3.00, -3.90), 0.22, 0.28, gold)
	_tube(train, Vector3(0, 3.00, -3.90), Vector3(0, 3.00, -3.95), 0.21, 0.20, ivory)
	_tube(train, Vector3(0, 2.78, -1.10), Vector3(0, 3.07, -1.10), 0.38, 0.32, polished)
	_ellipsoid(train, Vector3(0, 3.04, -1.10), Vector3(0.65, 0.49, 0.65), gold)
	for position: float in [-2.62, -1.78, -0.60, 0.39]:
		_tube(train, Vector3(0, 2.04, position - 0.055), Vector3(0, 2.04, position + 0.055), 0.899, 0.899, gold)
	var number_plate := _tube(train, Vector3(0.0, 1.97, -3.81), Vector3(0.0, 1.97, -3.87), 0.31, 0.31, gold)
	_add_label(number_plate, Vector3(0.0, 0.075, 0.0), "1869", 0.007, true)

	_box(train, Vector3(0, 2.14, 1.91), Vector3(2.43, 1.92, 1.88), lacquer)
	var cab_roof := _ellipsoid(train, Vector3(0, 3.13, 1.93), Vector3(2.65, 0.43, 2.08), lacquer)
	cab_roof.rotation.y = PI * 0.5
	_box(train, Vector3(0, 3.10, 1.91), Vector3(2.62, 0.095, 2.10), gold)
	_box(train, Vector3(0, 0.9, 3.86), Vector3(2.18, 0.28, 2.30), charcoal)
	_box(train, Vector3(0, 1.65, 3.89), Vector3(2.25, 1.34, 2.24), lacquer)
	_box(train, Vector3(0, 2.34, 3.88), Vector3(2.29, 0.11, 2.28), gold)
	for edge: float in [-1.0, 1.0]:
		_box(train, Vector3(edge * 1.218, 2.57, 1.94), Vector3(0.08, 0.78, 1.30), gold)
		_box(train, Vector3(edge * 1.264, 2.57, 1.94), Vector3(0.034, 0.66, 1.18), glass)
		_box(train, Vector3(edge * 1.28, 2.57, 1.90), Vector3(0.026, 0.67, 0.047), polished)
		_box(train, Vector3(edge * 1.132, 1.56, 3.88), Vector3(0.034, 0.07, 2.30), gold)
		_box(train, Vector3(edge * 1.132, 1.83, 3.88), Vector3(0.034, 0.04, 2.30), gold)
		var plaque := _box(train, Vector3(edge * 1.23, 1.58, 1.91), Vector3(0.065, 0.30, 0.70), gold)
		var label := _add_label(plaque, Vector3(edge * 0.043, 0, 0), "1869", 0.009)
		label.rotation.y = edge * PI * 0.5
		for z: float in [-2.76, -1.50, -0.25, 0.98, 3.16, 4.39]:
			var radius := 0.51 if z > 2 or z < -2.0 else 0.63
			var y := 0.37 + radius
			var axle := Vector3(edge * 1.22, y, z)
			_tube(train, Vector3(edge * 0.98, y, z), axle, radius, radius, charcoal)
			_tube(train, axle, axle + Vector3(edge * 0.044, 0, 0), radius * 0.85, radius * 0.85, gold)
			for spoke in range(8):
				var turn := spoke * TAU / 8.0
				var spoke_at := axle + Vector3(edge * 0.052, radius * 0.49 * cos(turn), radius * 0.49 * sin(turn))
				var bar := _box(train, spoke_at, Vector3(0.040, radius * 0.63, 0.055), lacquer)
				bar.rotation.x = turn
			_tube(train, axle, axle + Vector3(edge * 0.085, 0, 0), radius * 0.22, radius * 0.22, polished)
		_tube(train, Vector3(edge * 1.34, 0.96, -2.83), Vector3(edge * 1.34, 0.96, 1.04), 0.053, 0.053, polished)
		_tube(train, Vector3(edge * 0.93, 2.35, -3.38), Vector3(edge * 0.99, 2.35, 1.04), 0.036, 0.036, polished)
	for slat in range(13):
		var x := (slat - 6) * 0.16
		_tube(train, Vector3(x * 1.28, 0.37, -4.48 + absf(x) * 0.25), Vector3(x, 1.11, -3.64), 0.037, 0.048, gold)
	_box(train, Vector3(0, 0.39, -4.23), Vector3(2.47, 0.10, 0.16), charcoal)

	var cloud := _finish("#d9e6e9", 0.0, 1.0, 0.12)
	for i in range(6):
		var puff := _ellipsoid(train, Vector3.ZERO, Vector3.ONE, cloud)
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_steam.append(puff)


func _add_label(parent: Node3D, at: Vector3, text: String, pixel_size: float, forward: bool = false) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.pixel_size = pixel_size
	label.font_size = 34
	label.outline_size = 0
	label.modulate = Color("#fff0bf")
	parent.add_child(label)
	label.position = at
	if forward:
		label.rotation.x = -PI * 0.5
	return label


func _build_plane() -> void:
	_plane = Node3D.new()
	_plane.name = "Union airshow biplane"
	add_child(_plane)
	_plane.scale = Vector3.ONE * 1.15
	var lacquer := _finish("#2d4663", 0.25, 0.23)
	var gold := _finish("#d9a544", 0.32, 0.36)
	var ivory := _finish("#e7d3a5", 0.06, 0.60)
	var metal := _finish("#919da2", 0.55, 0.29)
	var rubber := _finish("#32313d", 0.03, 0.83)
	var leather := _finish("#59382c")
	var chrome := _finish("#d7bb87", 0.54, 0.28)
	_ellipsoid(_plane, Vector3.ZERO, Vector3(1.23, 1.18, 5.35), lacquer)
	_tube(_plane, Vector3(0, 0, -1.69), Vector3(0, 0, -2.32), 0.56, 0.50, gold)
	_tube(_plane, Vector3(0, 0, -2.30), Vector3(0, 0, -2.39), 0.48, 0.45, metal)
	_tube(_plane, Vector3(0, 0, -2.38), Vector3(0, 0, -2.46), 0.37, 0.35, rubber)
	_tube(_plane, Vector3(0, 0, 1.28), Vector3(0, 0, -1.18), 0.18, 0.46, lacquer)
	_ellipsoid(_plane, Vector3(0, 0.51, 0.50), Vector3(0.62, 0.22, 0.94), leather)
	_ellipsoid(_plane, Vector3(0, 0.63, 0.43), Vector3(0.34, 0.41, 0.35), leather)
	_ellipsoid(_plane, Vector3(0, 0.81, 0.43), Vector3(0.28, 0.27, 0.27), ivory)
	for height: float in [-0.31, 1.03]:
		_ellipsoid(_plane, Vector3(0, height, -0.36), Vector3(7.4, 0.18, 1.53), ivory)
		_ellipsoid(_plane, Vector3(0, height + 0.001, -0.73), Vector3(7.26, 0.16, 0.82), gold)
		for edge: float in [-1.0, 1.0]:
			_ellipsoid(_plane, Vector3(edge * 2.55, height + 0.027, -0.26), Vector3(0.78, 0.14, 0.81), lacquer)
	for edge: float in [-1.0, 1.0]:
		for z: float in [-0.82, 0.18]:
			_tube(_plane, Vector3(edge * 2.24, -0.27, z), Vector3(edge * 2.34, 0.98, z - 0.09), 0.044, 0.034, chrome)
			_tube(_plane, Vector3(edge * 0.35, 0.28, z), Vector3(edge * 0.73, 1.02, z - 0.08), 0.032, 0.029, chrome)
		_tube(_plane, Vector3(edge * 0.66, -0.28, -0.82), Vector3(edge * 2.34, 1.01, 0.10), 0.013, 0.013, metal)
		_tube(_plane, Vector3(edge * 0.73, 1.01, 0.09), Vector3(edge * 2.24, -0.25, -0.80), 0.013, 0.013, metal)
		_tube(_plane, Vector3(edge * 0.38, -0.34, -0.92), Vector3(edge * 0.82, -0.95, -0.60), 0.039, 0.033, chrome)
		_tube(_plane, Vector3(edge * 0.74, -0.92, -0.63), Vector3(edge * 0.89, -0.92, -0.63), 0.23, 0.23, rubber)
		_tube(_plane, Vector3(edge * 0.89, -0.92, -0.63), Vector3(edge * 0.91, -0.92, -0.63), 0.115, 0.115, gold)
	var tail := _ellipsoid(_plane, Vector3(0, 0.28, 2.01), Vector3(0.16, 1.21, 1.28), lacquer)
	tail.rotation.x = 0.27
	_ellipsoid(_plane, Vector3(0, 0.24, 2.16), Vector3(2.35, 0.14, 0.99), gold)
	_propeller = Node3D.new()
	_plane.add_child(_propeller)
	_propeller.position = Vector3(0, 0, -2.52)
	var blade := _ellipsoid(_propeller, Vector3.ZERO, Vector3(0.16, 2.05, 0.09), leather)
	blade.rotation.z = 0.32
	_ellipsoid(_propeller, Vector3(0, 0, -0.015), Vector3(0.23, 0.23, 0.26), chrome)


func _fly_plane() -> void:
	var loop := _time * 0.43 - 0.48
	var at := Vector3(-1.5 + sin(loop) * 12.0, 10.4 + sin(loop * 2.0) * 1.75, 190.0 + cos(loop) * 7.0)
	var forward := Vector3(cos(loop) * 12.0, cos(loop * 2.0) * 3.5, -sin(loop) * 7.0).normalized()
	_plane.position = at
	_plane.look_at(at + forward)
	_plane.rotate_object_local(Vector3.FORWARD, -0.30)
