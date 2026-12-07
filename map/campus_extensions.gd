extends Node3D
## Original event routes cut into the open spaces around the supplied campus layout.
## Each splice keeps its entry and exit and blends into their existing tangents.

const SPLICES := [Vector2i(34, 47), Vector2i(149, 178)]
const SAMPLE_COUNTS := [121, 82]
const _BELL_REMAP := [34, 38, 43, 48, 53, 64, 70, 77, 90, 102, 116, 131, 147, 154]
# Control locations are in Godot metres. The last component is the heading in the XZ plane.
const _GUIDES := [
	[Vector3(108, 45, 44), Vector3(114, 66, 101), Vector3(98, 94, 149),
		Vector3(66, 100, 180), Vector3(-16, 100, 180), Vector3(-33.7, 107.3, 135),
		Vector3(-41, 125, 90), Vector3(-33.7, 142.7, 45), Vector3(-16, 150, 0),
		Vector3(1, 137, -40), Vector3(34, 116, 0), Vector3(72, 116, 0), Vector3(119, 115, -5),
		Vector3(130, 99, -90), Vector3(130, 70, -90), Vector3(138, 47, -42)],
	[Vector3(-18, 94, 180), Vector3(-47, 103, 135), Vector3(-64, 143, 96),
		Vector3(-65, 182, 90), Vector3(-57.7, 199.7, 45), Vector3(-40, 207, 0),
		Vector3(-22.3, 199.7, -45), Vector3(-15, 182, -90),
		Vector3(-34, 154, -128), Vector3(-43, 130, -90), Vector3(-36.9, 115.4, -45),
		Vector3(-22.3, 109.3, 0), Vector3(-7.7, 115.4, 45)],
]
# These keys use the expanded indices. A positive bank lowers the positive side
# of the course, toward the inside of a left turn.
const BANKS := [
	[Vector3(35, 47, 7), Vector3(82, 92, -11), Vector3(124, 135, -8)],
	[Vector3(154, 176, -6), Vector3(187, 202, -11), Vector3(216, 230, 8)],
]
const CORNERS := [
	[Vector3i(35, 44, 1), Vector3i(46, 56, 1), Vector3i(82, 91, -1),
		Vector3i(125, 133, -1), Vector3i(142, 153, 1)],
	[Vector3i(155, 174, -1), Vector3i(187, 201, -1), Vector3i(216, 229, 1)],
]
const ELEVATIONS := [
	[Vector2(34, 0.65), Vector2(43, 0), Vector2(50, 1.85), Vector2(57, 0),
		Vector2(72, 0), Vector2(82, 1.2), Vector2(91, 1.75), Vector2(103, 0),
		Vector2(118, 0), Vector2(128, 2.55), Vector2(140, 0), Vector2(154, 0)],
	[Vector2(149, 0), Vector2(156, 0), Vector2(168, 2.0), Vector2(177, 0),
		Vector2(186, 0), Vector2(194, 2.75), Vector2(199, 2.75), Vector2(207, 0),
		Vector2(218, 0), Vector2(223, 1.1), Vector2(230, 0)],
]
const WIDTHS := [
	[Vector2(34, 5.5), Vector2(41, 5.6), Vector2(57, 4.65), Vector2(77, 4.8),
		Vector2(86, 5.45), Vector2(95, 4.8), Vector2(121, 4.95), Vector2(133, 5.5),
		Vector2(146, 4.55), Vector2(154, 4.75)],
	[Vector2(149, 4.8), Vector2(163, 4.75), Vector2(177, 5.2), Vector2(193, 5.45),
		Vector2(201, 4.9), Vector2(216, 4.45), Vector2(224, 5.25), Vector2(230, 4.75)],
]
const GRADES := [
	[Vector2i(43, 57), Vector2i(72, 103), Vector2i(118, 140)],
	[Vector2i(156, 177), Vector2i(186, 207), Vector2i(218, 230)],
]
const LANE_BOOST := [Vector2(115, -1.5), Vector2(205, 1.45)]

var _route: PackedVector3Array
var _widths: PackedFloat32Array
var _batches: Dictionary
## Unit-box frames of every placed part, so later dressing can keep clear.
var placed: Array[Transform3D] = []


static func remap(course: int, index: int) -> int:
	var splice: Vector2i = SPLICES[course]
	if index < splice.x:
		return index
	var added: int = SAMPLE_COUNTS[course] - (splice.y - splice.x + 1)
	if index >= splice.y:
		return index + added
	if course == 0:
		return _BELL_REMAP[index - splice.x]
	return splice.x + roundi(float(index - splice.x) * (SAMPLE_COUNTS[course] - 1) / (splice.y - splice.x))


static func extend(course: int, route: PackedVector3Array) -> PackedVector3Array:
	var splice: Vector2i = SPLICES[course]
	var enter := route[splice.x] - route[splice.x - 1]
	var exit := route[(splice.y + 1) % route.size()] - route[splice.y]
	var guides := PackedVector3Array([Vector3(route[splice.x].x, route[splice.x].z, rad_to_deg(atan2(enter.z, enter.x)))])
	for guide: Vector3 in _GUIDES[course]:
		guides.append(guide)
	guides.append(Vector3(route[splice.y].x, route[splice.y].z, rad_to_deg(atan2(exit.z, exit.x))))
	var dense := PackedVector3Array([route[splice.x]])
	var distances := PackedFloat32Array([0.0])
	for i in guides.size() - 1:
		var start := guides[i]
		var finish := guides[i + 1]
		var a := Vector3(start.x, 0.0, start.y)
		var b := Vector3(finish.x, 0.0, finish.y)
		var handle := a.distance_to(b) * 0.38
		var a_angle := deg_to_rad(start.z)
		var b_angle := deg_to_rad(finish.z)
		var out := a + Vector3(cos(a_angle), 0, sin(a_angle)) * handle
		var into := b - Vector3(cos(b_angle), 0, sin(b_angle)) * handle
		for step in range(1, 41):
			var point := a.bezier_interpolate(out, into, b, step / 40.0)
			distances.append(distances[-1] + dense[-1].distance_to(point))
			dense.append(point)
	var result := route.slice(0, splice.x)
	var cursor := 0
	var count: int = SAMPLE_COUNTS[course]
	for i in count:
		var distance := distances[-1] * i / (count - 1)
		while cursor < distances.size() - 2 and distances[cursor + 1] < distance:
			cursor += 1
		var weight := inverse_lerp(distances[cursor], distances[cursor + 1], distance)
		result.append(dense[cursor].lerp(dense[cursor + 1], weight))
	result.append_array(route.slice(splice.y + 1))
	return result


static func decorate(parent: Node3D, course: int, route: PackedVector3Array, widths: PackedFloat32Array) -> Node3D:
	var extension := new()
	extension.name = "Boiler loading yards" if course == 0 else "Lantern garden loop"
	parent.add_child(extension)
	extension._route = route
	extension._widths = widths
	if course == 0:
		extension._build_loading_yards()
	else:
		extension._build_lantern_garden()
	extension._flush_batches()
	return extension


func _frame(index: int) -> Transform3D:
	var a := _route[index]
	var b := _route[index + 1]
	return Transform3D(Basis.looking_at(a.direction_to(b)), a.lerp(b, 0.5))


func _surface(color: Color, metallic := 0.0, roughness := 0.75, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material


func _box(material: StandardMaterial3D, at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	if not _batches.has(material):
		_batches[material] = []
	_batches[material].append(Transform3D(basis * Basis.from_scale(size), at))
	placed.append(Transform3D(basis * Basis.from_scale(size), at))


func _beam(material: StandardMaterial3D, a: Vector3, b: Vector3, depth: float) -> void:
	var direction := b - a
	var up := Vector3.UP if absf(direction.normalized().y) < 0.96 else Vector3.FORWARD
	_box(material, a.lerp(b, 0.5), Vector3(depth, depth, direction.length()), Basis.looking_at(direction, up))


func _flush_batches() -> void:
	var box := BoxMesh.new()
	for material: StandardMaterial3D in _batches:
		var transforms: Array = _batches[material]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = box
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = material
		add_child(instance)
	_batches.clear()


func _cylinder(material: StandardMaterial3D, at: Vector3, radius: float, height: float, turned := false) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	add_child(part)
	part.position = at
	if turned:
		part.rotation.x = PI * 0.5
	placed.append(part.transform * Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), Vector3.ZERO))


func _sign(text: String, frame: Transform3D, y: float, backing: StandardMaterial3D, sign_color: Color) -> void:
	_box(backing, frame * Vector3(0, y, 0), Vector3(6.8, 0.75, 0.10), frame.basis)
	for direction: int in [-1, 1]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 44
		label.pixel_size = 0.012
		label.outline_size = 1
		label.modulate = sign_color
		label.double_sided = false
		add_child(label)
		var face := Transform3D(Basis(Vector3.UP, PI if direction < 0 else 0.0),
			Vector3(0, y, direction * 0.061))
		label.transform = frame * face


func _build_loading_yards() -> void:
	var paint := _surface(Color("#49342d"), 0.45, 0.46)
	var iron := _surface(Color("#373d3e"), 0.59, 0.42)
	var brass := _surface(Color("#af7540"), 0.52, 0.36)
	var copper := _surface(Color("#87604d"), 0.64, 0.38)
	var concrete := _surface(Color("#aaa297"))
	var amber := _surface(Color("#ffd591"), 0.1, 0.36, 1.05)
	# The twin stationary boilers sit between the two racing lanes.
	for i in 2:
		var base := Vector3(121.8 - 0.8 * i, 0, 66.8 + 2.8 * i)
		var height := 6.0 + i * 2.0
		_box(concrete, base + Vector3.UP * 0.3, Vector3(2.7, 0.60, 2.65))
		_cylinder(copper, base + Vector3.UP * (height * 0.5 + 0.54), 0.92, height)
		for band: float in [0.68, 2.15, 4.4, height + 0.52]:
			_cylinder(iron, base + Vector3.UP * band, 1.02, 0.22)
		_cylinder(brass, base + Vector3.UP * (height + 0.86), 0.42, 0.72)
		_cylinder(amber, base + Vector3.UP * (height + 1.25), 0.19, 0.08)
	# Repeated truss portals frame the loading straight and identify the lane from a distance.
	for index: int in [62, 67, 72]:
		var frame := _frame(index)
		var half := _widths[index] + 0.78
		var height := 5.85
		for side: float in [-1.0, 1.0]:
			var leg := frame * Vector3(half * side, 0, 0)
			_box(concrete, Vector3(leg.x, 0.36, leg.z), Vector3(0.94, 0.72, 1.15), frame.basis)
			_box(iron, frame * Vector3(half * side, height * 0.49, 0), Vector3(0.28, height, 0.44), frame.basis)
			_box(amber, frame * Vector3((half - 0.17) * side, 4.2, 0), Vector3(0.12, 0.34, 0.48), frame.basis)
		for level: float in [height, height + 0.94]:
			_box(paint, frame * Vector3(0, level, 0), Vector3(half * 2.1, 0.25, 0.48), frame.basis)
		for cell in 8:
			var a := -half + 2.0 * half * cell / 8.0
			var b := a + half * 0.25
			_beam(brass, frame * Vector3(a, height + float(cell % 2) * 0.94, 0),
				frame * Vector3(b, height + float(1 - cell % 2) * 0.94, 0), 0.13)
		if index == 62:
			_sign("BOILER YARDS", frame, height + 0.47, paint, Color("#ffdfa4"))
	# A large model of a steam governor marks the switchback apex.
	var center := Vector3(-7.5, 4.1, 109.7)
	_box(concrete, Vector3(center.x, 0.35, center.z), Vector3(5.0, 0.70, 3.8))
	for side: float in [-1.0, 1.0]:
		_beam(iron, center + Vector3(side * 1.7, -3.6, -0.65), center + Vector3(0, 0.2, -0.65), 0.30)
	_cylinder(iron, center - Vector3.FORWARD * 0.22, 0.55, 1.30, true)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 2.34
	wheel.outer_radius = 2.72
	wheel.rings = 32
	wheel.ring_segments = 10
	var rim := MeshInstance3D.new()
	rim.mesh = wheel
	rim.material_override = brass
	add_child(rim)
	rim.position = center
	rim.rotation.x = PI * 0.5
	for i in 9:
		var angle := TAU * i / 9.0
		var arm := Vector3(cos(angle), sin(angle), 0) * 2.47
		_beam(iron, center, center + arm, 0.15)
		_box(iron, center + arm.normalized() * 2.77, Vector3(0.26, 0.33, 0.42), Basis(Vector3.BACK, angle))
	for index in [96, 102, 108, 114, 120]:
		var frame := _frame(index)
		_box(iron, frame * Vector3(-_widths[index] - 0.80, 0.7, 0), Vector3(0.38, 1.43, 0.34), frame.basis)
		_box(amber, frame * Vector3(-_widths[index] - 0.79, 1.45, 0), Vector3(0.33, 0.20, 0.30), frame.basis)


func _build_lantern_garden() -> void:
	var enamel := _surface(Color("#296165"), 0.37, 0.45)
	var pine := _surface(Color("#375545"), 0.1, 0.64)
	var ivory := _surface(Color("#c9bc9a"))
	var brass := _surface(Color("#b78b52"), 0.51, 0.47)
	var opal := _surface(Color("#ffd184"), 0.05, 0.4, 1.18)
	var water := _surface(Color("#287274"), 0.42, 0.16)
	var shade := _surface(Color("#568685"), 0.17, 0.42)
	# Raised reflecting pools in the landscaped island between the two passes.
	for pool: Vector3 in [Vector3(-48, 0, 160), Vector3(-37, 0, 169)]:
		_cylinder(ivory, pool + Vector3.UP * 0.18, 4.1, 0.40)
		_cylinder(water, pool + Vector3.UP * 0.39, 3.66, 0.06)
		_cylinder(ivory, pool + Vector3.UP * 0.66, 1.12, 0.56)
		_cylinder(brass, pool + Vector3.UP * 1.20, 0.36, 0.54)
		_cylinder(opal, pool + Vector3.UP * 1.50, 0.18, 0.12)
	# A broad, open-sided roof and lanterns hang over the final sweep.
	for index: int in [202, 205, 208, 211]:
		var frame := _frame(index)
		var half := _widths[index] + 1.03
		var crown := 5.6
		for side: float in [-1.0, 1.0]:
			var foot := frame * Vector3(side * half, 0, 0)
			var shoulder := frame * Vector3(side * half, crown - 1.25, 0)
			var ridge := frame * Vector3(0, crown, 0)
			_beam(enamel, Vector3(foot.x, 0.03, foot.z), shoulder, 0.23)
			_beam(brass, shoulder, ridge, 0.20)
			_box(opal, frame * Vector3(side * half * 0.68, crown - 1.03, 0), Vector3(0.28, 0.46, 0.28), frame.basis)
			var panel := Basis.looking_at(ridge - shoulder)
			_box(shade, shoulder.lerp(ridge, 0.48) + Vector3.UP * 0.09, Vector3(2.36, 0.12, shoulder.distance_to(ridge) * 0.44), panel)
		if index == 202:
			_sign("LANTERN GARDENS", frame, crown - 0.52, pine, Color("#fce4b4"))
	# Tall paired lights lead through the exposed corner toward the arcade.
	for index: int in [159, 165, 174, 182, 192, 198]:
		var frame := _frame(index)
		var right := _widths[index] + 1.03
		for side: float in [-1.0, 1.0]:
			var foot := frame * Vector3(side * right, 0.0, 0)
			var height := 2.65 + (index % 3) * 0.22
			var at := foot + Vector3.UP * height
			_box(ivory, Vector3(foot.x, 0.29, foot.z), Vector3(0.51, 0.60, 0.51), frame.basis)
			_beam(enamel, Vector3(foot.x, 0.21, foot.z), at, 0.16)
			_box(opal, at, Vector3(0.38, 0.52, 0.38), frame.basis)
			_box(brass, at + Vector3.UP * 0.31, Vector3(0.47, 0.15, 0.47), frame.basis)
