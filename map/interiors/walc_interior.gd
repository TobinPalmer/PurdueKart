extends Node3D
## Ground-level race adaptation inside the retained WALC landmark.
## Reading tables, layered glazing and the light canopy follow the published Turner interiors.

const SURFACE := preload("res://map/campus_surface.gdshader")
const WalcDressing := preload("res://map/interiors/walc_dressing.gd")
const DETAIL := preload("res://art/surface/campus-detail.png")
const CAMERA_LAYER := 1 << 1
const WEST := -8.4
const EAST := 42.0
const NORTH := -3.7
const SOUTH := 31.6
const NORTH_PARTITION_START := -4.0
const FLOOR := 0.09
const CEILING := 5.76

var _boxes: Dictionary[Material, Array] = {}
var _columns: Dictionary[Material, Array] = {}


static func build(parent: Node3D) -> void:
	var atrium := new()
	atrium.name = "Wilmeth Active Learning Center atrium"
	parent.add_child(atrium)
	atrium._construct()


static func floor_material() -> ShaderMaterial:
	return _finish("WALC satin porcelain", Color("#b2ada0"), 2)


func _construct() -> void:
	var tile := floor_material()
	var concrete := _concrete()
	var limestone := _finish("WALC Indiana limestone", Color("#d4c9b3"), 4)
	var brick := _finish("WALC exterior red brick", Color("#8a503c"), 3)
	var timber := _finish("WALC white oak", Color("#9d784f"), 7)
	var plaster := _material("WALC eggshell walls", Color("#e7e4d9"), 0.79)
	var frame := _material("WALC charcoal aluminum", Color("#3c4140"), 0.38, 0.62)
	var steel := _material("WALC satin stainless", Color("#959d9c"), 0.34, 0.77)
	var glass := _material("WALC clear laminated glass", Color("#9db9be"), 0.16)
	glass.albedo_color.a = 0.28
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dark := _material("WALC graphite acoustic panels", Color("#343733"), 0.86)
	var luminaire := _material("WALC opal luminaires", Color("#ffeed7"), 0.48)
	luminaire.emission_enabled = true
	luminaire.emission = Color("#ffdfb9")
	luminaire.emission_energy_multiplier = 2.2

	var center := Vector3((WEST + EAST) * 0.5, 0.0, (NORTH + SOUTH) * 0.5)
	_box(center + Vector3.UP * (FLOOR - 0.13), Vector3(EAST - WEST, 0.26, SOUTH - NORTH), tile)
	_box(Vector3(center.x, CEILING + 0.15, center.z), Vector3(EAST - WEST, 0.30, SOUTH - NORTH), plaster)
	_camera_box(Vector3(center.x, CEILING + 0.15, center.z), Vector3(EAST - WEST, 0.30, SOUTH - NORTH))

	# Portal headers and deep jambs replace the low facade where the course enters and leaves.
	_portals(limestone, brick, frame, steel, glass)
	# The north wall turns back from the beveled race entrance to clear the approach.
	var north_center := (NORTH_PARTITION_START + EAST) * 0.5
	var north_width := EAST - NORTH_PARTITION_START
	_box(Vector3(north_center, 2.95, NORTH + 0.14), Vector3(north_width, 5.9, 0.28), plaster)
	_box(Vector3(EAST - 0.12, 2.95, center.z), Vector3(0.24, 5.9, SOUTH - NORTH), plaster)
	_box(Vector3(north_center, 0.13, NORTH + 0.31), Vector3(north_width, 0.10, 0.048), frame)
	_box(Vector3(EAST - 0.27, 0.13, center.z), Vector3(0.048, 0.10, SOUTH - NORTH), frame)
	_camera_box(Vector3(north_center, 2.95, NORTH + 0.14), Vector3(north_width, 5.9, 0.28))
	_camera_box(Vector3(EAST - 0.12, 2.95, center.z), Vector3(0.24, 5.9, SOUTH - NORTH))

	# Upper teaching rooms look down onto the lobby. The glazing is inset in a real reveal.
	for i in range(1, 11):
		var x := -6.0 + i * 4.5
		_window(Vector3(x, 4.47, NORTH + 0.30), Vector2(3.74, 1.66), 0.0, frame, glass)
		_box(Vector3(x, 4.46, NORTH + 0.17), Vector3(3.74, 1.66, 0.20),
			timber if i in [5, 6, 7] else dark)
	for i in 7:
		var z := -0.8 + i * 4.7
		_window(Vector3(EAST - 0.31, 3.73, z), Vector2(3.18, 3.2), PI * 0.5, frame, glass)
		_box(Vector3(EAST - 0.18, 3.72, z), Vector3(0.20, 3.2, 3.18), timber if i % 3 == 0 else dark)
	_box(Vector3(north_center, 3.50, NORTH + 0.49), Vector3(north_width, 0.13, 0.47), plaster)
	_box(Vector3(north_center, 5.44, NORTH + 0.34), Vector3(north_width, 0.10, 0.22), plaster)

	_acoustic_ceiling(dark, timber, frame, luminaire)
	_learning_zone(concrete, timber, tile, steel, dark, glass)
	_sign("WILMETH ACTIVE LEARNING CENTER", Vector3(-8.710, 4.96, 4.4), Vector3.LEFT, 44,
		Color("#4c4942"))
	_box(Vector3(9.2, 4.18, 31.09), Vector3(3.5, 0.36, 0.12), frame)
	_sign("LEARNING COMMONS", Vector3(9.2, 4.18, 31.024), Vector3.FORWARD, 36)
	_sign("ACTIVE LEARNING CLASSROOMS", Vector3(15.3, 2.95, NORTH + 0.37), Vector3.BACK, 25)
	_sign("CENTENNIAL MALL", Vector3(30.7, 4.91, 31.25), Vector3.FORWARD, 32)
	_flush()
	_dress()


func _dress() -> void:
	# Race-day props and crowds batch on their own and read the course route
	# from the campus to keep clear of the lanes.
	var dressing := WalcDressing.new()
	dressing.name = "WALC dressing"
	add_child(dressing)
	var content := get_parent()
	dressing.build(content.get_parent() if content != null else null)


func _portals(limestone: Material, brick: Material, frame: Material,
		steel: Material, glass: StandardMaterial3D) -> void:
	var west_low := -3.10
	var west_high := 12.0
	var west_center := (west_low + west_high) * 0.5
	var south_low := 22.5
	var south_high := 39.0
	var south_center := (south_low + south_high) * 0.5
	_box(Vector3(WEST, 5.28, west_center), Vector3(0.58, 1.02, west_high - west_low), limestone)
	_box(Vector3(south_center, 5.28, SOUTH), Vector3(south_high - south_low, 1.02, 0.58), limestone)
	_box(Vector3(WEST - 0.02, 5.11, (west_high + SOUTH) * 0.5),
		Vector3(0.37, 1.12, SOUTH - west_high), brick)
	_box(Vector3((WEST + south_low) * 0.5, 5.11, SOUTH + 0.02),
		Vector3(south_low - WEST, 1.12, 0.37), brick)
	_box(Vector3(WEST, 2.42, west_high + 0.19), Vector3(0.75, 4.84, 0.38), limestone)
	_box(Vector3(WEST + 0.24, 2.36, west_high + 0.19), Vector3(0.12, 4.54, 0.26), frame)
	_box(Vector3(NORTH_PARTITION_START + 0.15, 2.42, NORTH + 0.08),
		Vector3(0.38, 4.84, 0.75), limestone)
	for x in [south_low - 0.16, south_high + 0.16]:
		_box(Vector3(x, 2.42, SOUTH), Vector3(0.45, 4.84, 0.70), limestone)
		_box(Vector3(x, 2.36, SOUTH - 0.20), Vector3(0.25, 4.54, 0.12), frame)
	_box(Vector3(WEST + 0.20, 4.76, west_center), Vector3(0.16, 0.14, west_high - west_low), frame)
	_box(Vector3(south_center, 4.76, SOUTH - 0.20), Vector3(south_high - south_low, 0.14, 0.16), frame)
	_box(Vector3(WEST + 0.06, FLOOR - 0.006, west_center), Vector3(0.11, 0.014, west_high - west_low), steel)
	_box(Vector3(south_center, FLOOR - 0.006, SOUTH - 0.04), Vector3(south_high - south_low, 0.014, 0.11), steel)
	_camera_box(Vector3(WEST, 5.22, (NORTH + SOUTH) * 0.5), Vector3(0.57, 1.08, SOUTH - NORTH))
	_camera_box(Vector3((WEST + EAST) * 0.5, 5.22, SOUTH), Vector3(EAST - WEST, 1.08, 0.57))

	# Set the large window panels behind their sill and mullion edges.
	for i in 4:
		var z := west_high + 2.36 + i * 4.75
		_box(Vector3(WEST, 2.28, z - 2.28), Vector3(0.46, 4.58, 0.34), limestone)
		_window(Vector3(WEST + 0.09, 2.88, z), Vector2(4.14, 3.22), PI * 0.5, frame, glass)
		_box(Vector3(WEST + 0.01, 0.55, z), Vector3(0.32, 1.10, 4.50), brick)
		_box(Vector3(WEST + 0.06, 1.13, z), Vector3(0.49, 0.17, 4.50), limestone)
		_camera_box(Vector3(WEST + 0.04, 2.32, z), Vector3(0.19, 4.64, 4.74))
	for i in 6:
		var x := WEST + 2.65 + i * 5.10
		_box(Vector3(x - 2.50, 2.27, SOUTH), Vector3(0.38, 4.54, 0.45), limestone)
		_window(Vector3(x, 2.87, SOUTH - 0.10), Vector2(4.38, 3.24), 0.0, frame, glass)
		_box(Vector3(x, 0.58, SOUTH), Vector3(4.84, 1.16, 0.33), brick)
		_box(Vector3(x, 1.21, SOUTH), Vector3(4.89, 0.15, 0.51), limestone)
		_camera_box(Vector3(x, 2.32, SOUTH), Vector3(5.1, 4.64, 0.20))
	_box(Vector3((south_high + EAST) * 0.5, 2.90, SOUTH),
		Vector3(EAST - south_high, 5.8, 0.35), limestone)


func _acoustic_ceiling(dark: Material, timber: Material, frame: Material, luminaire: Material) -> void:
	for z: float in [0.2, 8.0, 15.8, 23.6]:
		for x: float in [-2.5, 9.8, 22.1, 34.4]:
			_box(Vector3(x, 5.64, z), Vector3(11.25, 0.12, 5.24), dark)
			for groove in 17:
				_box(Vector3(x, 5.55, z + (groove - 8) * 0.297), Vector3(10.94, 0.079, 0.112), timber)
			_box(Vector3(x, 5.45, z + 2.68), Vector3(8.65, 0.11, 0.17), frame)
			_box(Vector3(x, 5.375, z + 2.68), Vector3(8.34, 0.045, 0.09), luminaire)
	for location: Vector2 in [Vector2(-2.4, 5.0), Vector2(10.5, 6.1), Vector2(24.0, 8.2),
			Vector2(32.5, 17.0), Vector2(31.5, 28.5), Vector2(8.0, 22.0)]:
		var light := SpotLight3D.new()
		light.name = "WALC ambient luminaire"
		light.position = Vector3(location.x, 5.0, location.y)
		light.rotation.x = -PI * 0.5
		light.light_color = Color("#ffe6c8")
		light.light_energy = 2.1
		light.spot_range = 10.0
		light.spot_angle = 56.0
		light.spot_attenuation = 1.12
		add_child(light)


func _learning_zone(concrete: Material, timber: Material, tile: Material, steel: Material,
		dark: Material, glass: StandardMaterial3D) -> void:
	var carpet := _material("WALC reading-room wool", Color("#555a55"), 0.99)
	var accent := _material("WALC acoustic red upholstery", Color("#883d37"), 0.91)
	var display := _material("WALC monitor glass", Color("#334851"), 0.27, 0.14)
	_box(Vector3(3.9, FLOOR + 0.008, 19.2), Vector3(21.5, 0.016, 10.0), carpet)
	for x: float in [-4.2, 3.0, 10.2]:
		for z: float in [16.0, 21.3]:
			_box(Vector3(x, 0.94, z), Vector3(4.45, 0.095, 1.66), timber)
			for side: float in [-1.0, 1.0]:
				var end := x + side * 1.88
				_box(Vector3(end, 0.50, z), Vector3(0.11, 0.84, 1.16), steel)
				_box(Vector3(x + side * 0.97, 1.10, z), Vector3(0.09, 0.24, 0.10), steel)
				_box(Vector3(x + side * 0.97, 1.35, z + 0.07), Vector3(0.59, 0.33, 0.07), dark)
				_box(Vector3(x + side * 0.97, 1.35, z + 0.112), Vector3(0.53, 0.27, 0.014), display)
				_chair(Vector3(x + side * 1.05, 0, z + 1.45), dark, steel)
	for x: float in [-5.3, 5.2, 15.8]:
		_column(Vector3(x, (CEILING + FLOOR) * 0.5, 12.2), Vector3(0.69, CEILING - FLOOR, 0.69), concrete)
		_column(Vector3(x, (CEILING + FLOOR) * 0.5, 27.7), Vector3(0.69, CEILING - FLOOR, 0.69), concrete)
	for z: float in [16.7, 23.3]:
		_box(Vector3(40.0, 0.45, z), Vector3(1.30, 0.42, 3.18), accent)
		_box(Vector3(40.58, 0.80, z), Vector3(0.29, 0.63, 3.18), accent)
		_box(Vector3(40.0, 0.20, z), Vector3(1.20, 0.13, 2.91), steel)
	# The atrium stair and landing are visible beyond the reading tables.
	var tread_run := 0.36
	var rise := 0.17
	for i in 15:
		var top := FLOOR + rise * (i + 1)
		var x := 3.8 + i * tread_run
		_box(Vector3(x, top - 0.085, 27.05), Vector3(tread_run, 0.17, 3.1), tile)
		_box(Vector3(x - tread_run * 0.44, top, 27.05), Vector3(0.06, 0.026, 3.10), steel)
	_box(Vector3(11.19, 2.47, 27.05), Vector3(4.45, 0.33, 3.10), concrete)
	for z: float in [25.64, 28.46]:
		_box(Vector3(6.32, 1.24, z), Vector3(5.94, 0.20, 0.15), steel,
			Basis(Vector3.BACK, atan2(rise, tread_run)))
		_box(Vector3(12.93, 1.22, z), Vector3(0.12, 2.30, 0.12), steel)
	for z: float in [25.50, 28.60]:
		for i: int in [0, 4, 9, 14]:
			var x := 3.8 + i * tread_run
			var y := FLOOR + (i + 1) * rise
			_box(Vector3(x, y + 0.5, z), Vector3(0.047, 1.0, 0.047), steel)
		var angle := atan2(rise, tread_run)
		_box(Vector3(6.32, 2.38, z), Vector3(5.99, 0.044, 0.06), steel, Basis(Vector3.BACK, angle))
		_box(Vector3(6.32, 1.91, z), Vector3(5.68, 0.80, 0.021), glass, Basis(Vector3.BACK, angle))


func _chair(at: Vector3, body: Material, steel: Material) -> void:
	_box(at + Vector3.UP * 0.53, Vector3(0.58, 0.075, 0.57), body)
	_box(at + Vector3(0.0, 0.84, 0.24), Vector3(0.55, 0.59, 0.062), body)
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.21, 0.21]:
			_box(at + Vector3(x, 0.30, z), Vector3(0.039, 0.44, 0.039), steel)


func _window(center: Vector3, size: Vector2, yaw: float, frame: Material, glass: Material) -> void:
	var basis := Basis(Vector3.UP, yaw)
	_box(center, Vector3(size.x, size.y, 0.022), glass, basis)
	for side: float in [-1.0, 1.0]:
		_box(center + basis.x * side * size.x * 0.5, Vector3(0.09, size.y + 0.10, 0.15), frame, basis)
		_box(center + Vector3.UP * side * size.y * 0.5, Vector3(size.x, 0.09, 0.15), frame, basis)
	for division: float in [-0.25, 0.0, 0.25]:
		_box(center + basis.x * size.x * division, Vector3(0.057, size.y, 0.095), frame, basis)


func _sign(message: String, at: Vector3, normal: Vector3, size: int,
		color := Color("#dcd7c9")) -> void:
	var sign_label := Label3D.new()
	sign_label.text = message
	sign_label.font_size = size
	sign_label.pixel_size = 0.006
	sign_label.outline_size = 0
	sign_label.modulate = color
	sign_label.shaded = true
	add_child(sign_label)
	sign_label.position = at
	sign_label.basis = Basis.looking_at(normal, Vector3.UP, true)


func _box(at: Vector3, size: Vector3, material: Material, basis := Basis.IDENTITY) -> void:
	if not _boxes.has(material):
		_boxes[material] = []
	_boxes[material].append(Transform3D(basis.scaled_local(size), at))


func _column(at: Vector3, size: Vector3, material: Material) -> void:
	if not _columns.has(material):
		_columns[material] = []
	_columns[material].append(Transform3D(Basis.from_scale(size), at))


func _camera_box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = CAMERA_LAYER
	body.collision_mask = 0
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _flush() -> void:
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var unit_column := CylinderMesh.new()
	unit_column.height = 1.0
	unit_column.top_radius = 0.5
	unit_column.bottom_radius = 0.5
	unit_column.radial_segments = 16
	unit_column.rings = 0
	_emit_batches(_boxes, unit_box)
	_emit_batches(_columns, unit_column)


func _emit_batches(groups: Dictionary[Material, Array], mesh: Mesh) -> void:
	for material in groups:
		var transforms: Array = groups[material]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = material.resource_name
		instance.multimesh = batch
		instance.material_override = material
		if material is StandardMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


static func _finish(title: String, ink: Color, finish: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = SURFACE
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("campus_detail", DETAIL)
	return material


func _concrete() -> StandardMaterial3D:
	var material := _material("WALC smooth cast concrete", Color("#bdb9ad"), 0.81)
	var grit := FastNoiseLite.new()
	grit.seed = 71
	grit.frequency = 0.31
	var microtexture := NoiseTexture2D.new()
	microtexture.width = 128
	microtexture.height = 128
	microtexture.noise = grit
	microtexture.seamless = true
	microtexture.as_normal_map = true
	microtexture.bump_strength = 0.60
	material.normal_enabled = true
	material.normal_scale = 0.35
	material.normal_texture = microtexture
	return material


func _material(title: String, ink: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = title
	material.albedo_color = ink
	material.roughness = roughness
	material.metallic = metallic
	return material
