extends Node3D

const STONE := Color("#bfab8b")
const SILL := Color("#ece0b7")
const COPPER := Color("#3d7867")
const IVORY := Color("#ebebcc")
const BLUE := Color("#214e63")
const CORAL := Color("#c95b38")
const HEDGE := Color("#586d32")
const SHELTER_HALF_SPAN := 5.38

var _paint := StandardMaterial3D.new()
var _displays: Array[Node3D] = []


func _init() -> void:
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = 0.78


func build_demonstrations(sites: Array[Transform3D], course: int) -> void:
	const TITLES := ["SOLAR CAR LAB", "FLIGHT CLUB", "MAKER FAIR", "MALL RADIO", "UNION LIGHT SHOW"]
	const ACCENTS := [COPPER, CORAL, Color("#c49a48"), BLUE, Color("#825487")]
	var neon := StandardMaterial3D.new()
	neon.albedo_color = Color("#82e8dc")
	neon.emission_enabled = true
	neon.emission = neon.albedo_color
	neon.emission_energy_multiplier = 1.5
	for frame in sites:
		var subject := (course + _displays.size()) % TITLES.size()
		var accent: Color = ACCENTS[subject]
		var site := _site(TITLES[subject], frame)
		var booth := _surface()
		_box(booth, Vector3(0, 0.05, 0), Vector3(3.45, 0.18, 2.50), STONE)
		_box(booth, Vector3(0, 0.58, 0.16), Vector3(2.80, 0.92, 1.23), BLUE)
		_box(booth, Vector3(0, 1.08, 0.16), Vector3(2.96, 0.14, 1.41), SILL)
		_box(booth, Vector3(0, 2.99, 0.16), Vector3(3.09, 0.34, 1.71), accent)
		for side: float in [-1.0, 1.0]:
			_box(booth, Vector3(side * 1.39, 1.51, 0.62), Vector3(0.14, 2.79, 0.15), accent)
			_box(booth, Vector3(side * 1.48, 0.62, -0.75), Vector3(0.65, 1.15, 0.35), accent)
			_box(booth, Vector3(side * 1.48, 1.35, -0.75), Vector3(0.40, 0.41, 0.34), SILL)
		_commit(site, "Student booth", booth, _paint)
		var sign := Label3D.new()
		sign.text = TITLES[subject]
		sign.pixel_size = 0.012
		sign.font_size = 24
		sign.modulate = IVORY
		sign.outline_size = 0
		sign.position = Vector3(0, 2.99, -0.71)
		sign.rotation.y = PI
		site.add_child(sign)
		var exhibit := Node3D.new()
		exhibit.position = Vector3(0, 1.92, 0.04)
		site.add_child(exhibit)
		var model := _surface()
		_build_student_project(model, subject, accent)
		_commit(exhibit, "Rotating student project", model, _paint)
		var lights := _surface()
		for side: float in [-1.0, 1.0]:
			_box(lights, Vector3(side * 1.35, 2.71, -0.54), Vector3(0.17, 0.14, 0.28), IVORY)
		_commit(site, "Exhibit running lights", lights, neon)
		_displays.append(exhibit)


func _build_student_project(surface: SurfaceTool, subject: int, accent: Color) -> void:
	match subject:
		0:
			_box(surface, Vector3.ZERO, Vector3(0.95, 0.26, 1.52), BLUE)
			_box(surface, Vector3(0, 0.22, 0.02), Vector3(0.54, 0.15, 1.08), IVORY)
			for x: float in [-0.49, 0.49]:
				for z: float in [-0.48, 0.48]:
					_box(surface, Vector3(x, -0.19, z), Vector3(0.22, 0.34, 0.33), COPPER)
		1:
			_box(surface, Vector3.ZERO, Vector3(0.42, 0.42, 1.45), IVORY)
			_box(surface, Vector3(0, -0.07, 0.05), Vector3(1.66, 0.14, 0.44), accent)
			_box(surface, Vector3(0, 0.24, 0.59), Vector3(0.13, 0.32, 0.22), BLUE)
		2:
			_box(surface, Vector3(0, 0.13, 0), Vector3(0.44, 0.62, 0.34), accent)
			_box(surface, Vector3(0, 0.55, 0), Vector3(0.40, 0.29, 0.36), IVORY)
			for side: float in [-1.0, 1.0]:
				_beam(surface, Vector3(side * 0.22, 0.33, 0), Vector3(side * 0.48, 0.08, -0.25), 0.12, BLUE)
				_box(surface, Vector3(side * 0.16, -0.29, -0.08), Vector3(0.16, 0.31, 0.28), BLUE)
		3:
			_box(surface, Vector3.ZERO, Vector3(1.16, 0.62, 0.43), accent)
			for side: float in [-1.0, 1.0]:
				_box(surface, Vector3(side * 0.37, -0.02, -0.25), Vector3(0.32, 0.40, 0.12), IVORY)
			_beam(surface, Vector3(0.46, 0.26, 0.03), Vector3(0.61, 0.78, 0.03), 0.045, IVORY)
		_:
			_beam(surface, Vector3(-0.61, -0.32, 0), Vector3(0.51, 0.25, 0), 0.14, accent)
			_beam(surface, Vector3(-0.51, 0.25, 0), Vector3(0.61, -0.32, 0), 0.14, IVORY)
			_box(surface, Vector3(0, 0.31, 0), Vector3(0.42, 0.32, 0.38), accent)


func _process(delta: float) -> void:
	for display in _displays:
		display.rotate_y(delta * 1.9)


func build_conservatories(frame: Transform3D, glass: Material) -> void:
	# The shorter propagation house and tall display wing sit between the walk and the service drive.
	_conservatory("Propagation house", frame.translated_local(Vector3(-12.65, 0, 2.8)),
		4.3, 2.25, 6, glass)
	_conservatory("Botanical display house", frame.translated_local(Vector3(-19.0, 0, -31.4)),
		3.65, 3.15, 8, glass)


func _conservatory(label: String, frame: Transform3D, width: float, eave: float,
		bay_count: int, glass: Material) -> void:
	var trim := _surface()
	var glazing := _surface()
	var bay := 2.05
	var half_length := bay * bay_count * 0.5
	var half_width := width * 0.5
	var ridge := eave + width * 0.56
	var panes := [Color("#73a698"), Color("#8fb2a0"), Color("#699a92")]
	_box(trim, Vector3(0, 0.31, 0), Vector3(width + 0.22, 0.80, 2.0 * half_length + 0.40), STONE)
	_box(trim, Vector3(0, 0.72, 0), Vector3(width + 0.30, 0.14, 2.0 * half_length + 0.48), SILL)

	for i in range(bay_count + 1):
		var z := i * bay - half_length
		var crown := Vector3(0, ridge, z)
		for side: float in [-1.0, 1.0]:
			var x := side * half_width
			var shoulder := Vector3(x, eave, z)
			_beam(trim, Vector3(x, 0.70, z), shoulder, 0.13, COPPER)
			_beam(trim, shoulder, crown, 0.12, SILL)
			if i == bay_count:
				continue
			var opposite := crown + Vector3.BACK * bay
			var next_shoulder := shoulder + Vector3.BACK * bay
			var sill := Vector3(x, 0.78, z)
			var next_sill := sill + Vector3.BACK * bay
			var tint: Color = panes[(i + (1 if side > 0 else 0)) % panes.size()]
			if side > 0:
				_face(glazing, [shoulder, next_shoulder, opposite, crown], tint.lightened(0.18))
				_face(glazing, [shoulder, sill, next_sill, next_shoulder], tint)
			else:
				_face(glazing, [next_shoulder, shoulder, crown, opposite], tint.lightened(0.18))
				_face(glazing, [next_shoulder, next_sill, sill, shoulder], tint)
			_beam(trim, shoulder + Vector3.BACK * bay * 0.50, crown + Vector3.BACK * bay * 0.50, 0.055, COPPER)
			_box(trim, Vector3(x, (eave + 0.78) * 0.5, z + bay * 0.5),
				Vector3(0.07, eave - 0.78, 0.07), COPPER)

	for side: float in [-1.0, 1.0]:
		var x := side * half_width
		for height: float in [eave, lerpf(0.78, eave, 0.58)]:
			_box(trim, Vector3(x, height, 0), Vector3(0.16, 0.12, 2.0 * half_length + 0.22), COPPER)
		var z := side * half_length
		var crown := Vector3(0, ridge, z)
		var right := Vector3(side * half_width, eave, z)
		var left := Vector3(-side * half_width, eave, z)
		_face(glazing, [Vector3(left.x, 0.78, z), left, right, Vector3(right.x, 0.78, z)], panes[1])
		_face(glazing, [left, crown, right], panes[0].lightened(0.12))
		_box(trim, Vector3(0, eave, z), Vector3(width, 0.14, 0.15), SILL)
		for x_end: float in [-0.55, 0, 0.55]:
			var post_x := x_end * half_width
			_beam(trim, Vector3(post_x, 0.78, z),
				Vector3(post_x, lerpf(ridge, eave, absf(x_end)), z), 0.11, COPPER)
	_box(trim, Vector3(0, ridge + 0.03, 0), Vector3(0.20, 0.17, 2.0 * half_length + 0.45), COPPER)

	# Road approach looks into the front gable, where the door anchors the window grid.
	var entrance := half_length + 0.07
	_box(trim, Vector3(0, 1.50, entrance), Vector3(1.42, 1.66, 0.17), COPPER)
	_box(trim, Vector3(0, 2.36, entrance + 0.02), Vector3(1.60, 0.12, 0.21), SILL)
	for x: float in [-0.35, 0.35]:
		_box(trim, Vector3(x, 1.75, entrance + 0.095), Vector3(0.55, 0.84, 0.02), panes[0])
	_box(trim, Vector3(0, 0.16, entrance + 0.41), Vector3(1.55, 0.48, 0.70), STONE)

	# Flower boxes below the street-facing bays connect the glazing to the verge beds.
	for z: float in [-half_length + bay, 0, half_length - bay]:
		_planter(trim, Vector3(half_width + 0.25, 0, z), 0.62, 2.45, SILL, Color("#cf952f"))
	var house := _site(label, frame)
	_commit(house, "Stone and copper frame", trim, _paint)
	_commit(house, "Opaque sage glazing", glazing, glass)


func build_union_shelters(frame: Transform3D) -> void:
	_union_shelter("East exhibition shelter", frame.translated_local(Vector3(-11.8, 0, 15.5)),
		1.0, Vector3(1.0, 0.88, 0.88))
	_union_shelter("Central exhibition shelter", frame.translated_local(Vector3(7.55, 0, -17.3)),
		-1.0, Vector3(0.53, 1.0, 1.0))
	_union_shelter("West exhibition shelter", frame.translated_local(Vector3(-12.2, 0, -38.4)),
		1.0, Vector3(0.51, 1.07, 1.16))


func _union_shelter(label: String, frame: Transform3D, inward: float, proportions: Vector3) -> void:
	var surface := _surface()
	_box(surface, Vector3(0, 0.03, 0), Vector3(5.05, 0.22, 10.2), STONE)
	_box(surface, Vector3(inward * 2.20, 0.16, 0), Vector3(0.53, 0.09, 10.0), IVORY)
	# A central fold and two wing panels rise out toward the verge.
	var heel := Vector3(-inward * 2.15, 2.93, 0)
	var fold := Vector3(-inward * 0.65, 3.72, 0)
	var tip := Vector3(inward * 2.7, 4.97, 0)
	var heel_span := Vector3.BACK * 2.75
	var fold_span := Vector3.BACK * 4.70
	var tip_span := Vector3.BACK * SHELTER_HALF_SPAN
	_roof_panel(surface, heel, fold, heel_span, fold_span, inward, BLUE, BLUE)
	_roof_panel(surface, fold, tip, fold_span, tip_span, inward, IVORY, Color("#aeaf92"))
	_beam(surface, tip - tip_span, tip + tip_span, 0.18, CORAL)
	_beam(surface, fold - fold_span, fold + fold_span, 0.12, BLUE)
	for side: float in [-1.0, 1.0]:
		var z := side * 2.38
		var base := Vector3(-inward * 1.66, 0.14, z)
		var joint := Vector3(-inward * 1.39, 3.25, z)
		_beam(surface, base, joint, 0.48, BLUE)
		_beam(surface, joint - Vector3.UP * 0.15, Vector3(inward * 1.99, tip.y - 0.53, z), 0.22, BLUE)
		_box(surface, base + Vector3.UP * 0.14, Vector3(0.75, 0.31, 0.81), IVORY)
		_box(surface, Vector3(inward * 0.38, 0.44, z), Vector3(1.14, 0.13, 2.10), BLUE)
		for dx: float in [-0.34, 0.34]:
			_box(surface, Vector3(inward * 0.38 + dx, 0.29, z), Vector3(0.13, 0.25, 1.74), BLUE)
		_planter(surface, Vector3(-inward * 1.58, 0, side * 4.15), 1.10, 1.44, IVORY, CORAL)
	var shelter := _site(label, frame)
	_commit(shelter, "Folded roof, benches and planting", surface, _paint).scale = proportions


func _roof_panel(surface: SurfaceTool, a: Vector3, b: Vector3, a_span: Vector3,
		b_span: Vector3, inward: float, top: Color, underside: Color) -> void:
	var corners := PackedVector3Array([a - a_span, b - b_span, b + b_span, a + a_span])
	if inward < 0.0:
		corners.reverse()
	_block(surface, corners, 0.19, top, BLUE, underside)


func _planter(surface: SurfaceTool, at: Vector3, width: float, length: float, rim: Color, flowers: Color) -> void:
	_box(surface, at + Vector3.UP * 0.29, Vector3(width, 0.72, length), STONE)
	_box(surface, at + Vector3.UP * 0.66, Vector3(width + 0.08, 0.11, length + 0.09), rim)
	var top := at + Vector3.UP * 0.86
	_box(surface, top, Vector3(width * 0.86, 0.33, length * 0.94), HEDGE)
	for i in 5:
		var z := (i - 2) * length * 0.16
		var x := width * 0.16 * (-1 if i % 2 == 0 else 1)
		var bloom := top + Vector3(x, 0.19, z)
		_box(surface, bloom, Vector3(0.16, 0.14, 0.18), flowers.lightened(i * 0.055))


func _site(label: String, frame: Transform3D) -> Node3D:
	var site := Node3D.new()
	site.name = label
	site.transform = frame
	add_child(site)
	return site


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _commit(parent: Node3D, label: String, surface: SurfaceTool, material: Material) -> MeshInstance3D:
	# One indexed batch per finish at each site keeps the two split-screen views cheap.
	surface.index()
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = surface.commit()
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
	return visual


func _beam(surface: SurfaceTool, start: Vector3, end: Vector3, width: float, color: Color) -> void:
	var direction := start.direction_to(end)
	var up := Vector3.FORWARD if absf(direction.y) > 0.96 else Vector3.UP
	var basis := Basis.looking_at(direction, up)
	_box(surface, start.lerp(end, 0.5), Vector3(width, width, start.distance_to(end)), color, basis)


func _box(surface: SurfaceTool, at: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var half := size * 0.5
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		top.append(at + basis * Vector3(half.x * corner.x, half.y, half.z * corner.y))
		bottom.append(at + basis * Vector3(half.x * corner.x, -half.y, half.z * corner.y))
	_shell(surface, top, bottom, color, color, color)


func _block(surface: SurfaceTool, top: PackedVector3Array, thickness: float, cap: Color,
		edge: Color, underside: Color) -> void:
	var bottom := PackedVector3Array()
	for point in top:
		bottom.append(point - Vector3.UP * thickness)
	_shell(surface, top, bottom, cap, edge, underside)


func _shell(surface: SurfaceTool, top: PackedVector3Array, bottom: PackedVector3Array, cap: Color,
		edge: Color, underside: Color) -> void:
	_face(surface, top, cap)
	for i in top.size():
		var next := (i + 1) % top.size()
		_face(surface, [top[i], bottom[i], bottom[next], top[next]], edge)
	bottom.reverse()
	_face(surface, bottom, underside)


func _face(surface: SurfaceTool, points: PackedVector3Array, color: Color) -> void:
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	for i in range(1, points.size() - 1):
		for vertex: Vector3 in [points[0], points[i], points[i + 1]]:
			surface.set_normal(normal)
			surface.set_color(color)
			surface.add_vertex(vertex)
