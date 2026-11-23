extends Node3D

const WATER := preload("res://map/fountain_water.gdshader")
const STEAM := preload("res://map/gantry_steam.gdshader")

var _plane: Node3D
var _propeller: Node3D
var _steam: Array[MeshInstance3D] = []
var _gantry_steam: Array[MeshInstance3D] = []
var _time := 0.0


func setup_bell(gantry_frame: Transform3D, garden_frame: Transform3D) -> void:
	_build_locomotive()
	_build_gantry(_landmark("Steam Works gantry", gantry_frame))
	_build_fountain(_landmark("Formal fountain garden", garden_frame))


func setup_union(gateway_frame: Transform3D, pavilion_frame: Transform3D) -> void:
	_build_gateway(_landmark("Union exposition gateway", gateway_frame))
	_build_pavilion(_landmark("Flight Hall", pavilion_frame))
	_plane = _build_plane(self)
	_plane.name = "Union airshow biplane"
	_plane.scale = Vector3.ONE * 1.15
	_propeller = _plane.get_node("Propeller") as Node3D
	_fly_plane()


func add_bell_cues(approach_frame: Transform3D, exit_frame: Transform3D) -> void:
	var stone := _finish("#cfad79", 0.0, 0.72)
	var bronze := _finish("#63483a", 0.19, 0.50)
	var gold := _finish("#e3ac55", 0.15, 0.48)
	var ivory := _finish("#fff0bf", 0.0, 0.60)
	var box := BoxMesh.new()

	# The spreading trellis and three broad inlays mark the braking approach.
	var approach := _cue_frame("Garden trellis approach", approach_frame, 28.0)
	_cue_surface(approach, box, stone, [
		_cue_box(Vector3(0, 0.13, 0), Vector3(1.40, 0.38, 0.87)),
		_cue_box(Vector3(0, 0.35, 0), Vector3(1.22, 0.14, 0.72)),
	])
	_cue_surface(approach, box, bronze, [
		_cue_box(Vector3(0, 1.68, 0), Vector3(0.62, 2.58, 0.24)),
		_cue_box(Vector3(0, 2.58, 0), Vector3(1.18, 1.31, 0.23)),
		_cue_box(Vector3(0, 3.24, 0), Vector3(1.85, 0.12, 0.24)),
	])
	var ribs: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		ribs.append(_cue_rib(Vector3(side * 0.22, 0.40, 0.03), Vector3(side * 0.39, 2.08, 0.03), 0.10, 0.15))
		ribs.append(_cue_rib(Vector3(side * 0.39, 2.08, 0.03), Vector3(side * 0.88, 3.27, 0.03), 0.10, 0.15))
	_cue_surface(approach, box, gold, ribs)
	_cue_surface(approach, box, ivory, [
		_cue_box(Vector3(0, 2.19, 0.14), Vector3(0.62, 0.18, 0.06)),
		_cue_box(Vector3(0, 2.58, 0.14), Vector3(0.87, 0.18, 0.06)),
		_cue_box(Vector3(0, 2.97, 0.14), Vector3(1.10, 0.18, 0.06)),
	])

	# The open garden gable picks out the exit as the road straightens.
	var exit := _cue_frame("Garden gable exit", exit_frame, -32.0)
	var piers: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		piers.append(_cue_box(Vector3(side * 0.91, 0.12, 0), Vector3(0.66, 0.34, 0.78)))
		piers.append(_cue_box(Vector3(side * 0.91, 0.73, 0), Vector3(0.37, 1.15, 0.42)))
		piers.append(_cue_box(Vector3(side * 0.91, 1.31, 0), Vector3(0.51, 0.16, 0.54)))
	_cue_surface(exit, box, stone, piers)
	var gable := _cue_chevron(0.99, 1.32, 2.24, 0.0, 0.30, 0.33)
	gable.append(_cue_box(Vector3(0, 1.24, 0), Vector3(1.81, 0.17, 0.18)))
	_cue_surface(exit, box, bronze, gable)
	_cue_surface(exit, box, gold, _cue_chevron(0.99, 1.32, 2.24, 0.17, 0.18, 0.08))
	_cue_surface(exit, box, ivory, _cue_chevron(0.56, 1.21, 1.73, 0.09, 0.13, 0.11))


func add_union_cues(approach_frame: Transform3D, exit_frame: Transform3D) -> void:
	var blue := _finish("#214a66", 0.18, 0.49)
	var teal := _finish("#398e99", 0.14, 0.45)
	var silver := _finish("#d1e9ed", 0.12, 0.48)
	var stone := _finish("#a5afb5", 0.0, 0.69)
	var box := BoxMesh.new()

	# Runway-style slashes stay readable against the dark enamel fin.
	var approach := _cue_frame("Airfield approach board", approach_frame, -28.0)
	_cue_surface(approach, box, stone, [
		_cue_box(Vector3(0, 0.12, 0), Vector3(1.44, 0.36, 0.92)),
	])
	_cue_surface(approach, box, teal, [
		_cue_box(Vector3(0, 0.88, 0), Vector3(0.53, 1.40, 0.43)),
		_cue_box(Vector3(0, 2.12, 0), Vector3(1.66, 1.47, 0.26)),
		_cue_box(Vector3(0, 2.93, 0), Vector3(1.34, 0.20, 0.24)),
	])
	_cue_surface(approach, box, blue, [
		_cue_box(Vector3(0, 2.12, 0.14), Vector3(1.48, 1.30, 0.14)),
	])
	var slashes: Array[Transform3D] = []
	for x: float in [-0.40, 0.0, 0.40]:
		slashes.append(_cue_rib(Vector3(x - 0.16, 1.70, 0.22), Vector3(x + 0.16, 2.55, 0.22), 0.16, 0.06))
	_cue_surface(approach, box, silver, slashes)

	# High-contrast swept spars give the exit a silhouette distinct from the marquees.
	var exit := _cue_frame("Airfield wing exit", exit_frame, -36.0)
	_cue_surface(exit, box, stone, [
		_cue_box(Vector3(0, 0.12, 0), Vector3(1.18, 0.36, 0.92)),
	])
	_cue_surface(exit, box, blue, [
		_cue_box(Vector3(0, 0.99, 0), Vector3(0.52, 1.66, 0.54)),
		_cue_box(Vector3(0, 1.83, 0), Vector3(0.68, 0.19, 0.61)),
	])
	_cue_surface(exit, box, teal, _cue_chevron(1.37, 1.67, 2.25, 0.0, 0.36, 0.23))
	_cue_surface(exit, box, silver, _cue_chevron(1.24, 1.73, 2.24, 0.14, 0.19, 0.09))


func _cue_frame(label: String, frame: Transform3D, yaw: float) -> Node3D:
	var cue := _landmark(label, frame)
	cue.rotate_y(deg_to_rad(yaw))
	return cue


func _cue_box(at: Vector3, size: Vector3, tilt: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, tilt).scaled_local(size), at)


func _cue_rib(a: Vector3, b: Vector3, width: float, depth: float) -> Transform3D:
	var line := b - a
	return _cue_box((a + b) * 0.5, Vector3(width, line.length(), depth), atan2(-line.x, line.y))


func _cue_chevron(half_span: float, low: float, high: float, z: float, width: float, depth: float) -> Array[Transform3D]:
	var peak := Vector3(0, high, z)
	return [
		_cue_rib(Vector3(-half_span, low, z), peak, width, depth),
		_cue_rib(Vector3(half_span, low, z), peak, width, depth),
	]


func _cue_surface(parent: Node3D, box: BoxMesh, material: Material, parts: Array[Transform3D]) -> void:
	# Batch the shared box primitive into one static draw surface per finish.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		surface.append_from(box, 0, part)
	var visual := _mesh(parent, surface.commit(), material, Vector3.ZERO)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _landmark(label: String, frame: Transform3D) -> Node3D:
	var landmark := Node3D.new()
	landmark.name = label
	add_child(landmark)
	landmark.transform = frame
	return landmark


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
	for i in _gantry_steam.size():
		var phase := fposmod(_time * 0.48 + floorf(i * 0.5) * 0.2, 1.0)
		var side := 1.0 if i % 2 == 0 else -1.0
		var puff := _gantry_steam[i]
		puff.position = Vector3(side * (8.95 + phase * 3.0), 10.1 + phase * 3.6, -0.9 - phase * 2.3)
		puff.scale = Vector3.ONE * lerpf(0.47, 1.48, phase)
		puff.set_instance_shader_parameter("phase", phase)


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


func _build_plane(parent: Node3D) -> Node3D:
	var plane := Node3D.new()
	parent.add_child(plane)
	var lacquer := _finish("#2d4663", 0.25, 0.23)
	var gold := _finish("#d9a544", 0.32, 0.36)
	var ivory := _finish("#e7d3a5", 0.06, 0.60)
	var metal := _finish("#919da2", 0.55, 0.29)
	var rubber := _finish("#32313d", 0.03, 0.83)
	var leather := _finish("#59382c")
	var chrome := _finish("#d7bb87", 0.54, 0.28)
	_ellipsoid(plane, Vector3.ZERO, Vector3(1.23, 1.18, 5.35), lacquer)
	_tube(plane, Vector3(0, 0, -1.69), Vector3(0, 0, -2.32), 0.56, 0.50, gold)
	_tube(plane, Vector3(0, 0, -2.30), Vector3(0, 0, -2.39), 0.48, 0.45, metal)
	_tube(plane, Vector3(0, 0, -2.38), Vector3(0, 0, -2.46), 0.37, 0.35, rubber)
	_tube(plane, Vector3(0, 0, 1.28), Vector3(0, 0, -1.18), 0.18, 0.46, lacquer)
	_ellipsoid(plane, Vector3(0, 0.51, 0.50), Vector3(0.62, 0.22, 0.94), leather)
	_ellipsoid(plane, Vector3(0, 0.63, 0.43), Vector3(0.34, 0.41, 0.35), leather)
	_ellipsoid(plane, Vector3(0, 0.81, 0.43), Vector3(0.28, 0.27, 0.27), ivory)
	for height: float in [-0.31, 1.03]:
		_ellipsoid(plane, Vector3(0, height, -0.36), Vector3(7.4, 0.18, 1.53), ivory)
		_ellipsoid(plane, Vector3(0, height + 0.001, -0.73), Vector3(7.26, 0.16, 0.82), gold)
		for edge: float in [-1.0, 1.0]:
			_ellipsoid(plane, Vector3(edge * 2.55, height + 0.027, -0.26), Vector3(0.78, 0.14, 0.81), lacquer)
	for edge: float in [-1.0, 1.0]:
		for z: float in [-0.82, 0.18]:
			_tube(plane, Vector3(edge * 2.24, -0.27, z), Vector3(edge * 2.34, 0.98, z - 0.09), 0.044, 0.034, chrome)
			_tube(plane, Vector3(edge * 0.35, 0.28, z), Vector3(edge * 0.73, 1.02, z - 0.08), 0.032, 0.029, chrome)
		_tube(plane, Vector3(edge * 0.66, -0.28, -0.82), Vector3(edge * 2.34, 1.01, 0.10), 0.013, 0.013, metal)
		_tube(plane, Vector3(edge * 0.73, 1.01, 0.09), Vector3(edge * 2.24, -0.25, -0.80), 0.013, 0.013, metal)
		_tube(plane, Vector3(edge * 0.38, -0.34, -0.92), Vector3(edge * 0.82, -0.95, -0.60), 0.039, 0.033, chrome)
		_tube(plane, Vector3(edge * 0.74, -0.92, -0.63), Vector3(edge * 0.89, -0.92, -0.63), 0.23, 0.23, rubber)
		_tube(plane, Vector3(edge * 0.89, -0.92, -0.63), Vector3(edge * 0.91, -0.92, -0.63), 0.115, 0.115, gold)
	var tail := _ellipsoid(plane, Vector3(0, 0.28, 2.01), Vector3(0.16, 1.21, 1.28), lacquer)
	tail.rotation.x = 0.27
	_ellipsoid(plane, Vector3(0, 0.24, 2.16), Vector3(2.35, 0.14, 0.99), gold)
	var propeller := Node3D.new()
	propeller.name = "Propeller"
	plane.add_child(propeller)
	propeller.position = Vector3(0, 0, -2.52)
	var blade := _ellipsoid(propeller, Vector3.ZERO, Vector3(0.16, 2.05, 0.09), leather)
	blade.rotation.z = 0.32
	_ellipsoid(propeller, Vector3(0, 0, -0.015), Vector3(0.23, 0.23, 0.26), chrome)
	return plane


func _fly_plane() -> void:
	var loop := _time * 0.43 - 0.48
	var at := Vector3(-1.5 + sin(loop) * 12.0, 10.4 + sin(loop * 2.0) * 1.75, 190.0 + cos(loop) * 7.0)
	var forward := Vector3(cos(loop) * 12.0, cos(loop * 2.0) * 3.5, -sin(loop) * 7.0).normalized()
	_plane.position = at
	_plane.look_at(at + forward)
	_plane.rotate_object_local(Vector3.FORWARD, -0.30)


func _build_gantry(gantry: Node3D) -> void:
	var iron := _finish("#6c3430", 0.37, 0.45)
	var frame := _finish("#273537", 0.38, 0.44)
	var brass := _finish("#cf9a4c", 0.39, 0.36)
	var stone := _finish("#ae967c", 0.0, 0.72)
	var enamel := _finish("#2d2a26")
	var opal := _finish("#ffe0a0", 0.0, 0.29, 0.75)

	for side: float in [-1.0, 1.0]:
		var x := side * 7.65
		_box(gantry, Vector3(x, 0.20, 0), Vector3(3.9, 0.50, 5.8), stone)
		for z: float in [-2.20, 2.20]:
			_box(gantry, Vector3(x, 0.51, z), Vector3(1.32, 0.49, 1.32), frame)
			_box(gantry, Vector3(x, 3.22, z), Vector3(0.72, 5.0, 0.73), iron)
			_box(gantry, Vector3(x, 3.22, z + 0.36), Vector3(0.88, 5.0, 0.10), iron)
			_box(gantry, Vector3(x, 3.22, z - 0.36), Vector3(0.88, 5.0, 0.10), iron)
		_brace(gantry, Vector3(x, 0.9, -2.2), Vector3(x, 5.35, 2.2), 0.24, frame)
		_brace(gantry, Vector3(x, 0.9, 2.2), Vector3(x, 5.35, -2.2), 0.24, frame)
		_box(gantry, Vector3(x, 5.41, 0), Vector3(1.4, 0.36, 5.15), frame)

		var stack := Vector3(side * 8.95, 0.0, -0.9)
		_tube(gantry, stack + Vector3.UP * 0.36, stack + Vector3.UP * 1.08, 1.20, 1.02, frame)
		_tube(gantry, stack + Vector3.UP * 0.94, stack + Vector3.UP * 4.56, 1.02, 0.94, iron)
		_tube(gantry, stack + Vector3.UP * 4.55, stack + Vector3.UP * 5.23, 0.94, 0.49, brass)
		_tube(gantry, stack + Vector3.UP * 5.22, stack + Vector3.UP * 9.92, 0.49, 0.36, iron)
		for y: float in [1.3, 3.9, 5.25, 8.75, 9.90]:
			var rim := 1.04 if y < 4.0 else (0.54 if y < 6.0 else 0.47)
			_tube(gantry, stack + Vector3.UP * y, stack + Vector3.UP * (y + 0.16), rim, rim, frame)
		_tube(gantry, stack + Vector3.UP * 10.06, stack + Vector3.UP * 10.08, 0.35, 0.35, enamel)
		_tube(gantry, Vector3(x, 5.45, 2.83), Vector3(x, 5.45, 2.96), 0.43, 0.43, brass)
		_tube(gantry, Vector3(x, 5.45, 2.96), Vector3(x, 5.45, 3.01), 0.34, 0.34, opal)
		for y: float in [1.45, 2.05, 2.65, 3.25, 3.85, 4.45]:
			_box(gantry, Vector3(x, y, 2.63), Vector3(0.10, 0.10, 0.08), brass)

	for z: float in [-2.20, 2.20]:
		for y: float in [5.80, 8.20]:
			_box(gantry, Vector3(0, y, z), Vector3(16.4, 0.42, 0.55), iron)
		for bay in range(8):
			var left := -8.0 + bay * 2.0
			_brace(gantry, Vector3(left, 5.9, z), Vector3(left + 1.0, 8.1, z), 0.24, iron)
			_brace(gantry, Vector3(left + 1.0, 8.1, z), Vector3(left + 2.0, 5.9, z), 0.24, iron)
	_box(gantry, Vector3(0, 5.67, 0), Vector3(16.3, 0.18, 4.7), frame)
	for x: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		_box(gantry, Vector3(x, 5.48, 0), Vector3(0.50, 0.15, 4.6), iron)
		_box(gantry, Vector3(x, 5.39, 0), Vector3(0.19, 0.06, 2.62), opal)
	for z: float in [-1.28, 1.28]:
		_tube(gantry, Vector3(-8.95, 8.55, z), Vector3(8.95, 8.55, z), 0.23, 0.23, brass)
		for x: float in [-7.1, -4.8, -2.4, 0.0, 2.4, 4.8, 7.1]:
			_tube(gantry, Vector3(x - 0.08, 8.55, z), Vector3(x + 0.08, 8.55, z), 0.30, 0.30, frame)
	_box(gantry, Vector3(0, 6.97, 2.51), Vector3(7.2, 1.58, 0.22), brass)
	_box(gantry, Vector3(0, 6.97, 2.65), Vector3(6.98, 1.37, 0.11), enamel)
	_add_label(gantry, Vector3(0, 6.98, 2.72), "STEAM WORKS", 0.023)

	var cloud := ShaderMaterial.new()
	cloud.shader = STEAM
	var quad := QuadMesh.new()
	quad.size = Vector2(3.5, 3.5)
	for i in 10:
		var puff := _mesh(gantry, quad, cloud, Vector3(0, 10.1, -0.9))
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gantry_steam.append(puff)


func _brace(parent: Node3D, a: Vector3, b: Vector3, width: float, material: Material) -> void:
	var beam := _box(parent, (a + b) * 0.5, Vector3(width, width, a.distance_to(b)), material)
	beam.basis = Basis.looking_at(a.direction_to(b))


func _build_fountain(garden: Node3D) -> void:
	var stone := _finish("#ded1b1", 0.0, 0.58)
	var dark_stone := _finish("#ab946f", 0.0, 0.66)
	var bronze := _finish("#597c69", 0.42, 0.36)
	var gold := _finish("#c89851", 0.47, 0.40)
	var hedge := _finish("#30482f", 0.0, 0.86)
	var cypress := _finish("#425e36", 0.0, 0.87)
	var water := ShaderMaterial.new()
	water.shader = WATER
	var jet := water.duplicate() as ShaderMaterial
	jet.set_shader_parameter("jet", true)

	_tube(garden, Vector3(0, -0.07, 0), Vector3(0, 0.07, 0), 9.45, 9.45, dark_stone)
	_tube(garden, Vector3(0, 0.07, 0), Vector3(0, 0.19, 0), 7.5, 7.5, stone)
	_tube(garden, Vector3(0, 0.19, 0), Vector3(0, 0.37, 0), 6.34, 6.34, dark_stone)
	_tube(garden, Vector3(0, 0.37, 0), Vector3(0, 1.05, 0), 6.07, 6.14, stone)
	_tube(garden, Vector3(0, 1.05, 0), Vector3(0, 1.21, 0), 6.26, 6.26, stone)
	_tube(garden, Vector3(0, 1.21, 0), Vector3(0, 1.25, 0), 5.92, 5.92, water)

	_tube(garden, Vector3(0, 1.23, 0), Vector3(0, 1.52, 0), 1.59, 1.40, stone)
	_tube(garden, Vector3(0, 1.52, 0), Vector3(0, 2.73, 0), 0.98, 0.52, dark_stone)
	_tube(garden, Vector3(0, 2.73, 0), Vector3(0, 3.40, 0), 0.62, 2.27, bronze)
	_tube(garden, Vector3(0, 3.40, 0), Vector3(0, 3.57, 0), 2.31, 2.33, gold)
	_tube(garden, Vector3(0, 3.57, 0), Vector3(0, 3.62, 0), 2.18, 2.18, water)
	_tube(garden, Vector3(0, 3.61, 0), Vector3(0, 4.12, 0), 0.63, 0.28, bronze)
	_ellipsoid(garden, Vector3(0, 4.32, 0), Vector3(0.66, 0.73, 0.66), gold)

	var streams := SurfaceTool.new()
	streams.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var angle := i * TAU / 12.0
		var radial := Vector3(sin(angle), 0, cos(angle))
		_tube(garden, radial * 5.20 + Vector3.UP * 1.24, radial * 5.08 + Vector3.UP * 1.48, 0.24, 0.14, bronze)
		_water_jet(streams, i * 2, radial * 5.08 + Vector3.UP * 1.47, radial * 1.50 + Vector3.UP * 3.61, 2.05, 0.093)
		_water_jet(streams, i * 2 + 1, radial * 0.23 + Vector3.UP * 4.48, radial * 1.87 + Vector3.UP * 3.61, 1.56, 0.066)
		if i % 3 == 0:
			var ground := radial * 8.45
			_tube(garden, ground + Vector3.UP * 0.04, ground + Vector3.UP * 0.40, 0.95, 0.84, stone)
			_tube(garden, ground + Vector3.UP * 0.39, ground + Vector3.UP * 0.98, 0.55, 0.75, dark_stone)
			_ellipsoid(garden, ground + Vector3.UP * 2.12, Vector3(1.21, 3.15, 1.21), cypress)
		else:
			var bed := _box(garden, radial * 8.35 + Vector3.UP * 0.13, Vector3(2.55, 0.27, 1.38), stone)
			bed.rotation.y = angle
			var clipped := _box(garden, radial * 8.35 + Vector3.UP * 0.53, Vector3(2.40, 0.62, 1.21), hedge)
			clipped.rotation.y = angle
			var top := _ellipsoid(garden, radial * 8.35 + Vector3.UP * 0.79, Vector3(2.45, 0.55, 1.28), cypress)
			top.rotation.y = angle
	var spray := _mesh(garden, streams.commit(), jet, Vector3.ZERO)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _water_jet(surface: SurfaceTool, jet_index: int, start: Vector3, finish: Vector3, rise: float, radius: float) -> void:
	const SIDES := 6
	const STEPS := 20
	var across := (finish - start).cross(Vector3.UP).normalized()
	var base := jet_index * (STEPS + 1) * SIDES
	for step in range(STEPS + 1):
		var t := float(step) / STEPS
		var center := start.lerp(finish, t) + Vector3.UP * (4.0 * rise * t * (1.0 - t))
		var tangent := (finish - start + Vector3.UP * (4.0 * rise * (1.0 - 2.0 * t))).normalized()
		var normal := across.cross(tangent)
		for side in SIDES:
			var angle := side * TAU / SIDES
			var outward := across * cos(angle) + normal * sin(angle)
			surface.set_normal(outward)
			surface.set_uv(Vector2(float(side) / SIDES, t))
			surface.add_vertex(center + outward * radius * lerpf(1.0, 0.64, t))
			if step == 0:
				continue
			var a := base + (step - 1) * SIDES + side
			var b := base + (step - 1) * SIDES + (side + 1) % SIDES
			for index: int in [a, b, b + SIDES, a, b + SIDES, a + SIDES]:
				surface.add_index(index)


func _build_gateway(gateway: Node3D) -> void:
	var stone := _finish("#e3d4b5", 0.0, 0.59)
	var plinth := _finish("#a6917a", 0.0, 0.65)
	var teal := _finish("#247273", 0.29, 0.38)
	var shade := _finish("#213339", 0.20, 0.46)
	var brass := _finish("#be9151", 0.48, 0.35)
	var opal := _finish("#ffe7ab", 0.0, 0.35, 0.66)

	for side: float in [-1.0, 1.0]:
		var tower := side * 7.4
		_box(gateway, Vector3(side * 9.27, 0.13, 0.28), Vector3(7.0, 0.31, 7.6), plinth)
		_box(gateway, Vector3(tower, 0.53, 0), Vector3(2.95, 0.72, 4.7), stone)
		_box(gateway, Vector3(tower, 4.74, 0), Vector3(2.55, 7.80, 4.28), stone)
		_box(gateway, Vector3(tower, 8.75, 0), Vector3(2.78, 0.24, 4.55), brass)
		_box(gateway, Vector3(tower, 9.34, 0), Vector3(2.24, 1.0, 3.5), teal)
		_box(gateway, Vector3(tower, 10.07, 0), Vector3(1.64, 0.51, 2.63), stone)
		_box(gateway, Vector3(tower, 10.47, 0), Vector3(1.28, 0.31, 1.79), brass)
		_box(gateway, Vector3(tower, 4.81, 2.18), Vector3(1.43, 6.94, 0.18), shade)
		for i in range(-2, 3):
			var x := tower + i * 0.30
			var height := 6.55 - absf(i) * 0.48
			_box(gateway, Vector3(x, 5.01, 2.39), Vector3(0.132, height, 0.30), brass)
			_box(gateway, Vector3(x, 5.02, 2.56), Vector3(0.057, height - 0.26, 0.052), opal)
		for level in 2:
			var height := 3.42 if level == 0 else 5.86
			var ground := 0.31 if level == 0 else 3.56
			_box(gateway, Vector3(side * 10.35, height, 0.32), Vector3(4.83, 0.35, 7.0), stone)
			_box(gateway, Vector3(side * 10.35, height - 0.18, 0.32), Vector3(4.95, 0.13, 7.10), teal)
			_box(gateway, Vector3(side * 10.35, height + 0.20, 0.32), Vector3(4.62, 0.11, 6.88), brass)
			for z: float in [-2.74, 0.22, 3.25]:
				for x: float in [9.0, 12.28]:
					_deco_column(gateway, Vector3(side * x, ground, z), height - ground - 0.17, stone, brass)
			if level == 1:
				_box(gateway, Vector3(side * 10.54, ground + 0.70, 3.40), Vector3(3.75, 0.12, 0.12), brass)
				for i in 9:
					var x := side * (8.83 + i * 0.42)
					_box(gateway, Vector3(x, ground + 0.36, 3.40), Vector3(0.07, 0.68, 0.09), teal)
		_box(gateway, Vector3(side * 10.34, 5.54, 3.77), Vector3(3.28, 0.51, 0.12), shade)
		_add_label(gateway, Vector3(side * 10.34, 5.56, 3.84), "ARCADE", 0.010)

	_box(gateway, Vector3(0, 5.91, 0), Vector3(13.3, 0.66, 4.22), shade)
	_box(gateway, Vector3(0, 7.02, 0), Vector3(13.26, 1.57, 4.14), teal)
	_box(gateway, Vector3(0, 7.91, 0), Vector3(13.40, 0.23, 4.34), brass)
	_box(gateway, Vector3(0, 8.13, 0), Vector3(10.5, 0.24, 3.54), stone)
	_box(gateway, Vector3(0, 8.38, 0), Vector3(5.72, 0.30, 2.92), teal)
	_box(gateway, Vector3(0, 8.78, 0), Vector3(2.08, 0.54, 2.13), stone)
	_box(gateway, Vector3(0, 8.98, 1.08), Vector3(1.36, 0.18, 0.28), brass)
	_box(gateway, Vector3(0, 7.02, 2.18), Vector3(10.20, 1.05, 0.23), shade)
	_add_label(gateway, Vector3(0, 7.02, 2.32), "UNION EXPOSITION", 0.024)
	_deco_wings(gateway, Vector3(0, 8.21, 1.84), 0.84, brass, opal)
	for x: float in [-5.68, 5.68]:
		_box(gateway, Vector3(x, 7.04, 2.22), Vector3(0.76, 0.49, 0.17), brass)
		_box(gateway, Vector3(x, 7.05, 2.32), Vector3(0.47, 0.21, 0.10), opal)
	for x: float in [-5.0, -2.50, 0.0, 2.50, 5.0]:
		_box(gateway, Vector3(x, 5.54, 0), Vector3(0.40, 0.17, 3.45), brass)
		_box(gateway, Vector3(x, 5.43, 0), Vector3(0.14, 0.06, 2.90), opal)


func _deco_column(parent: Node3D, foot: Vector3, height: float, stone: Material, brass: Material) -> void:
	_box(parent, foot + Vector3.UP * 0.16, Vector3(0.68, 0.32, 0.68), stone)
	_box(parent, foot + Vector3.UP * height * 0.5, Vector3(0.44, height, 0.44), stone)
	_box(parent, foot + Vector3.UP * (height - 0.10), Vector3(0.61, 0.20, 0.61), brass)


func _deco_wings(parent: Node3D, center: Vector3, size: float, brass: Material, opal: Material) -> void:
	_tube(parent, center, center + Vector3.BACK * 0.13, size * 0.30, size * 0.27, brass)
	_tube(parent, center + Vector3.BACK * 0.13, center + Vector3.BACK * 0.16, size * 0.16, size * 0.16, opal)
	for side: float in [-1.0, 1.0]:
		for feather in 3:
			var root := center + Vector3(side * 0.20, (1 - feather) * 0.13, 0.05) * size
			var tip := root + Vector3(side * (1.20 - feather * 0.23), 0.23, 0) * size
			_brace(parent, root, tip, size * 0.08, brass)


func _build_pavilion(pavilion: Node3D) -> void:
	var stone := _finish("#e0d1b4", 0.0, 0.62)
	var plinth := _finish("#9f8d77", 0.0, 0.68)
	var teal := _finish("#2c6269", 0.31, 0.40)
	var shade := _finish("#222d36", 0.22, 0.50)
	var brass := _finish("#d1a15a", 0.45, 0.36)
	var opal := _finish("#ffe3a1", 0.0, 0.37, 0.59)
	_box(pavilion, Vector3(0, 0.13, 0.20), Vector3(10.8, 0.31, 13.8), plinth)
	for step in 3:
		_box(pavilion, Vector3(0, 0.36 + step * 0.19, 0.57 - step * 0.18),
			Vector3(10.30 - step * 0.48, 0.20, 12.8 - step * 0.62), stone)
	_box(pavilion, Vector3(0, 0.76, 0.05), Vector3(9.3, 0.20, 11.0), teal)
	for side: float in [-1.0, 1.0]:
		var x := side * 4.11
		for z: float in [-4.60, -1.72, 1.16, 4.10]:
			_deco_column(pavilion, Vector3(x, 0.86, z), 3.33, stone, brass)
			_deco_column(pavilion, Vector3(x, 4.41, z), 1.98, stone, brass)
			for height: float in [3.81, 6.12]:
				_box(pavilion, Vector3(x, height, z), Vector3(0.22, 0.16, 0.75), opal)
		_box(pavilion, Vector3(x, 5.04, 0), Vector3(0.15, 0.11, 9.74), brass)
		for i in 17:
			_box(pavilion, Vector3(x, 4.73, -4.66 + i * 0.58), Vector3(0.10, 0.57, 0.085), teal)
	var back := -4.81
	_box(pavilion, Vector3(0, 2.53, back), Vector3(7.5, 3.30, 0.33), shade)
	for i in range(-3, 4):
		_box(pavilion, Vector3(i * 1.08, 2.50, back + 0.23), Vector3(0.70, 2.71, 0.13), teal)
		_box(pavilion, Vector3(i * 1.08, 2.50, back + 0.31), Vector3(0.12, 2.31, 0.08), brass)
	_box(pavilion, Vector3(0, 4.25, 0), Vector3(9.72, 0.33, 10.84), stone)
	_box(pavilion, Vector3(0, 4.02, 0), Vector3(9.83, 0.17, 10.93), teal)
	_box(pavilion, Vector3(0, 6.53, 0), Vector3(9.98, 0.31, 11.1), teal)
	_box(pavilion, Vector3(0, 6.76, 0), Vector3(9.70, 0.16, 10.75), brass)
	_box(pavilion, Vector3(0, 6.93, 0), Vector3(8.94, 0.24, 10.03), stone)
	_box(pavilion, Vector3(0, 7.15, -0.34), Vector3(6.86, 0.22, 9.03), teal)

	_box(pavilion, Vector3(0, 4.56, 5.51), Vector3(7.28, 0.92, 0.29), brass)
	_box(pavilion, Vector3(0, 4.56, 5.69), Vector3(7.05, 0.74, 0.14), shade)
	_add_label(pavilion, Vector3(0, 4.58, 5.79), "FLIGHT HALL", 0.020)
	_box(pavilion, Vector3(0, 2.59, 1.46), Vector3(2.65, 3.45, 0.32), teal)
	_deco_wings(pavilion, Vector3(0, 2.94, 1.65), 0.76, brass, opal)
	for side: float in [-1.0, 1.0]:
		var bracket := Vector3(side * 2.98, 7.24, 0.62)
		_tube(pavilion, bracket, bracket + Vector3(-side * 0.85, 2.16, 0.10), 0.13, 0.092, shade)
		_box(pavilion, Vector3(side * 2.45, 2.01, 2.0), Vector3(0.93, 2.16, 0.42), brass)
		_box(pavilion, Vector3(side * 2.45, 2.05, 2.24), Vector3(0.76, 1.90, 0.13), teal)
		_add_label(pavilion, Vector3(side * 2.45, 2.23, 2.32), "AIR\nEXPO", 0.008)
	var display := _build_plane(pavilion)
	display.name = "Mounted exposition biplane"
	display.position = Vector3(0, 9.85, 0.95)
	display.rotation = Vector3(0.10, PI + 0.40, 0.15)
	display.scale = Vector3.ONE * 1.56
