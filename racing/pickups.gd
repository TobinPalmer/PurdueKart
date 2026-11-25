extends Node3D
## Hovering campus medallions mark the two item stations per lap.

const Kart = preload("res://racing/kart.gd")
const ROW_SPACING := 2.38

var _tokens: Array[Node3D] = []
var _discs: Dictionary[Vector3, CylinderMesh] = {}
var _rings: Dictionary[Vector2, TorusMesh] = {}
var _time := 0.0


func build(route: PackedVector3Array, fractions: Array = Kart.PICKUP_FRACTIONS) -> void:
	var distances := PackedFloat32Array([0.0])
	for i in route.size():
		var edge := route[(i + 1) % route.size()] - route[i]
		distances.append(distances[-1] + Vector2(edge.x, edge.z).length())
	var length := distances[-1]
	var brass := _material(Color("#d6a448"), 0.52, 0.27)
	var trim := _material(Color("#fff1a8"), 0.26, 0.23)
	var obsidian := _material(Color("#293343"), 0.38, 0.42)
	var glow := _material(Color("#54e3d9"), 0.14, 0.30)
	glow.emission_enabled = true
	glow.emission = Color("#40b6bd")
	glow.emission_energy_multiplier = 0.72

	for fraction in fractions:
		var at: float = fraction * length
		var segment := 0
		while distances[segment + 1] < at:
			segment += 1
		var start := route[segment]
		var end := route[(segment + 1) % route.size()]
		var center := start.lerp(end, inverse_lerp(distances[segment], distances[segment + 1], at))
		var tangent := start.direction_to(end)
		var right := Vector3(tangent.z, 0.0, -tangent.x).normalized()
		for lane in [-1, 0, 1]:
			var stand := Node3D.new()
			stand.position = center + right * (lane * ROW_SPACING)
			stand.basis = Basis.looking_at(-tangent)
			add_child(stand)
			_disc(stand, Vector3.UP * 0.024, 0.83, 0.92, 0.036, obsidian)
			_ring(stand, Vector3.UP * 0.048, 0.67, 0.75, glow).scale.y = 0.33
			_ring(stand, Vector3.UP * 0.040, 0.50, 0.54, brass).scale.y = 0.28
			var token := Node3D.new()
			token.position.y = 0.86
			stand.add_child(token)
			_tokens.append(token)
			_disc(token, Vector3.ZERO, 0.43, 0.43, 0.14, brass).rotation.x = PI * 0.5
			_ring(token, Vector3(0.0, 0.0, 0.063), 0.32, 0.432, trim).rotation.x = PI * 0.5
			_ring(token, Vector3(0.0, 0.0, -0.063), 0.32, 0.432, trim).rotation.x = PI * 0.5
			for side in [-1.0, 1.0]:
				var face := Vector3(0.0, 0.0, side * 0.076)
				_disc(token, face, 0.315, 0.315, 0.02, obsidian).rotation.x = PI * 0.5
				# Relief of a campus bell, its lip and clapper.
				_disc(token, face + Vector3(0.0, 0.020, side * 0.022), 0.094, 0.143, 0.22, brass).scale.z = 0.27
				_disc(token, face + Vector3(0.0, -0.095, side * 0.023), 0.168, 0.158, 0.04, trim).scale.z = 0.28
				_disc(token, face + Vector3(0.0, -0.151, side * 0.026), 0.040, 0.049, 0.054, brass).scale.z = 0.46
				_ring(token, face + Vector3(0.0, 0.148, side * 0.021), 0.022, 0.043, trim).rotation.x = PI * 0.5


func _process(dt: float) -> void:
	_time += dt
	for index in _tokens.size():
		var token := _tokens[index]
		token.position.y = 0.83 + sin(_time * 2.75 + index * 0.57) * 0.11
		token.rotation.y = _time * 1.43 + index * PI / 3.0
		token.rotation.z = 0.15 * sin(_time * 2.4 + index * 0.68)


func _material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _mesh(parent: Node3D, point: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = point
	parent.add_child(part)
	return part


func _disc(parent: Node3D, point: Vector3, top: float, bottom: float, height: float, material: Material) -> MeshInstance3D:
	var dimensions := Vector3(top, bottom, height)
	if not _discs.has(dimensions):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 36
		_discs[dimensions] = mesh
	return _mesh(parent, point, _discs[dimensions], material)


func _ring(parent: Node3D, point: Vector3, inner: float, outer: float, material: Material) -> MeshInstance3D:
	var radii := Vector2(inner, outer)
	if not _rings.has(radii):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 40
		mesh.ring_segments = 8
		_rings[radii] = mesh
	return _mesh(parent, point, _rings[radii], material)
