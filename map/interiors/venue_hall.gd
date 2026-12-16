extends RefCounted
## Race-only ground floors. Both sides of each opening are measured against
## the finished road, including oblique approaches and the rear camera.
const Venues := preload("res://map/interiors/venue_courses.gd")
const SIGNS := ["MACKEY  •  HOME COURT", "LAMBERT  /  RELAY", "BURKE  •  FINALS",
	"BIRCK  /  CLEAN ROOM", "WILEY  •  COMMONS", "LILLY  /  LIFE SCIENCES",
	"SMALLEY  /  SERVICES", "BINDLEY  /  BIOSCIENCE", "FRIEDA PARKER", "WILEY  /  DINING"]
const FLOORS := [Color("#cd985c"), Color("#af5746"), Color("#58a7bf"),
	Color("#8495ae"), Color("#bb875f"), Color("#91a48e")]
const STEEL := Color("#233246")
const PORCELAIN := Color("#e6e2d5")
const GLASS := Color("#38596d")
var _batches := [[], []]
var _accent: Color
var _center: Vector3
var _size: Vector2
var _slot: int


static func floor_material(hall: int) -> Material:
	var slot: int = Venues.THEMES[hall]
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://map/interiors/venue_floor.gdshader")
	surface.set_shader_parameter("floor_tint", FLOORS[slot])
	surface.set_shader_parameter("stripe", Venues.COLORS[slot])
	surface.set_shader_parameter("theme", slot)
	return surface


func build(campus, hall: int, reservations: Array[Rect2]) -> void:
	var slot: int = Venues.THEMES[hall]
	_slot = slot
	_accent = Venues.COLORS[slot]
	var location: Vector2 = Venues.CENTERS[hall]
	_center = Vector3(location.x, 0, location.y)
	_size = Venues.SIZES[hall]
	var half := _size * 0.5
	_box(Vector3(0, -0.12, 0), Vector3(_size.x, 0.18, _size.y), FLOORS[slot].darkened(0.25))
	_box(Vector3(0, 7.08, 0), Vector3(_size.x + 0.7, 0.3, _size.y + 0.7), STEEL)
	for side: float in [-1.0, 1.0]:
		_wall(campus, Vector3(0, 0, side * half.y), Vector3.RIGHT, _size.x)
		_wall(campus, Vector3(side * half.x, 0, 0), Vector3.BACK, _size.y)
	for z in range(-int(half.y) + 3, int(half.y), 6):
		_box(Vector3(0, 6.72, z), Vector3(_size.x, 0.36, 0.32), GLASS)
		for x in range(-int(half.x) + 4, int(half.x) - 1, 8):
			_box(Vector3(x, 6.49, z), Vector3(5.4, 0.12, 0.49), PORCELAIN, true)
	for x in range(-int(half.x) + 5, int(half.x) - 3, 9):
		for z in range(-int(half.y) + 5, int(half.y) - 3, 9):
			var point := location + Vector2(x, z)
			if reservations.any(func(area: Rect2): return area.grow(4.0).has_point(point)):
				continue
			if campus._verge_distance(point, 4.3) > 0.0:
				_exhibit(Vector3(x, 0, z))
	# Hanging sector boards sit perpendicular to the racing line.
	var last := 0
	for i in range(1, campus.route.size() - 10):
		var p: Vector3 = campus.route[i] - _center
		if absf(p.x) > half.x - 6 or absf(p.z) > half.y - 6 or i - last < 13:
			continue
		var forward: Vector3 = (campus.route[i + 1] - campus.route[i - 1]).slide(Vector3.UP).normalized()
		var heading := atan2(forward.x, forward.z)
		p.y = 5.75
		_box(p, Vector3(10, 1.22, 0.25), STEEL, false, heading)
		_box(p - Vector3.UP * 0.57, Vector3(10, 0.12, 0.30), _accent, true, heading)
		for edge: float in [-1.0, 1.0]:
			_box(p + Vector3.UP * 0.86 + forward.cross(Vector3.UP) * edge * 4, Vector3(0.08, 0.6, 0.08), STEEL)
		campus._label(SIGNS[hall], _center + p - forward * 0.16, -forward, 0.019)
		last = i
	_flush(campus._content)


func _wall(campus, origin: Vector3, along: Vector3, span: float) -> void:
	var across := Vector3(absf(along.z), 0, absf(along.x))
	var count := ceili(span / 2.0)
	var pitch := span / count
	for i in count:
		var p := origin + along * ((i + 0.5) * pitch - span * 0.5)
		var world := _center + p
		var gap: bool = campus._verge_distance(Vector2(world.x, world.z), 2.0) < 0
		_box(p + Vector3.UP * 6.44, along * pitch + Vector3.UP * 1.04 + across * 0.68, STEEL)
		_box(p + Vector3.UP * 5.92, along * pitch + Vector3.UP * 0.16 + across * 0.74, _accent, true)
		if gap:
			continue
		if i % 4 == 1:
			_box(p + Vector3.UP * 3.42, along * 1.65 + Vector3.UP * 3.35 + across * 0.72, _accent)
			_box(p + Vector3.UP * 4.72, along * 1.66 + Vector3.UP * 0.16 + across * 0.75, PORCELAIN)
			_box(p + Vector3.UP * 2.07, along * 1.66 + Vector3.UP * 0.16 + across * 0.75, PORCELAIN)
		_box(p + Vector3.UP * 2.9, along * pitch + Vector3.UP * 6.0 + across * 0.39, GLASS)
		_box(p + Vector3.UP * 0.73, along * pitch + Vector3.UP * 1.55 + across * 0.48, PORCELAIN)
		_box(p + Vector3.UP * 1.55, along * pitch + Vector3.UP * 0.16 + across * 0.55, _accent)
		_box(p + Vector3.UP * 2.92, along * 0.17 + Vector3.UP * 5.95 + across * 0.59, STEEL)


func _exhibit(p: Vector3) -> void:
	match _slot:
		0: # Stepped black and gold bleachers
			# Paint both faces of the stepped risers so the back of the bank
			# reads from the opposite lane on the way home.
			_box(p + Vector3(0, 1.8, 2.03), Vector3(6, 0.25, 0.08), _accent, true)
			_box(p + Vector3(0, 0.48, 2.03), Vector3(6, 0.09, 0.08), PORCELAIN)
			for row in 4:
				_box(p + Vector3(0, 0.22 + row * 0.4, row - 1.5), Vector3(6, 0.45 + row * 0.8, 1), STEEL)
				for seat in 7:
					_box(p + Vector3((seat - 3) * 0.78, 0.59 + row * 0.8, row - 1.2), Vector3(0.64, 0.48, 0.24), _accent)
		1: # Sprint lanes and staggered hurdles
			for lane in [-2, 0, 2]:
				_box(p + Vector3(lane, -0.014, 0), Vector3(0.09, 0.02, 6), PORCELAIN)
				for side in [-1, 1]:
					_box(p + Vector3(lane + side * 0.73, 0.5, lane), Vector3(0.08, 1, 0.08), STEEL)
				_box(p + Vector3(lane, 1, lane), Vector3(1.6, 0.18, 0.13), PORCELAIN)
		2: # Pool lanes and starting blocks
			_box(p, Vector3(5.8, 0.1, 6), Color("#1674a2"), true)
			for lane in [-2, 0, 2]:
				for n in 12:
					_box(p + Vector3(lane, 0.13, n * 0.47 - 2.65), Vector3(0.14, 0.13, 0.44), _accent if n % 2 else PORCELAIN)
				_box(p + Vector3(lane, 0.41, 2.8), Vector3(0.48, 0.8, 0.55), STEEL)
				_box(p + Vector3(lane, 0.87, 2.8), Vector3(1, 0.16, 0.85), PORCELAIN)
		3: # Instrument racks with sequenced status strips
			for rack in range(-2, 3):
				_box(p + Vector3(rack, 1.65, 0), Vector3(0.96, 3.3, 1.55), STEEL)
				for row in 8:
					_box(p + Vector3(rack, 0.4 + row * 0.36, 0), Vector3(0.75, 0.12, 1.61), _accent if (row + rack) % 3 else PORCELAIN, true)
		4: # Commons tables, benches and reading lamps
			for z in [-1.6, 1.6]:
				_box(p + Vector3(0, 0.92, z), Vector3(4.5, 0.15, 1), PORCELAIN)
				for side in [-1, 1]:
					_box(p + Vector3(side * 1.7, 0.44, z), Vector3(0.15, 0.88, 0.82), STEEL)
					_box(p + Vector3(0, 0.32, z + side), Vector3(4, 0.64, 0.52), _accent)
				_box(p + Vector3(0, 1.45, z), Vector3(0.08, 0.9, 0.08), STEEL)
				_box(p + Vector3(0, 1.9, z), Vector3(0.8, 0.3, 0.6), PORCELAIN, true)
		5: # Plant growth cabinets
			for row in [-1, 1]:
				_box(p + Vector3(0, 0.6, row), Vector3(5, 1.2, 1.2), PORCELAIN)
				for pot in range(-2, 3):
					_box(p + Vector3(pot, 1.4, row), Vector3(0.56, 0.4, 0.56), STEEL)
					_box(p + Vector3(pot, 1.93, row), Vector3(0.66, 0.7, 0.67), _accent.darkened(0.18 * abs(pot)))
				for edge in [-1, 1]:
					_box(p + Vector3(edge * 2.4, 2.12, row), Vector3(0.08, 1.95, 0.08), STEEL)
				_box(p + Vector3(0, 3.1, row), Vector3(5, 0.1, 0.7), _accent, true)


func _box(at: Vector3, size: Vector3, tint: Color, lit := false, heading := 0.0) -> void:
	_batches[int(lit)].append([Transform3D(Basis(Vector3.UP, heading).scaled_local(size), at), tint])


func _flush(parent: Node3D) -> void:
	var cube := BoxMesh.new()
	for i in _batches.size():
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.mesh = cube
		instances.instance_count = _batches[i].size()
		for j in instances.instance_count:
			instances.set_instance_transform(j, _batches[i][j][0])
			instances.set_instance_color(j, _batches[i][j][1])
		var batch := MultiMeshInstance3D.new()
		batch.name = "Venue lighting" if i else "Venue architecture"
		batch.position = _center
		batch.multimesh = instances
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		if i:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.material_override = mat
		parent.add_child(batch)
