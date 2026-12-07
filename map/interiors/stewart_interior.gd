extends Node3D
## Stewart Center public foyer, adapted to race through the HSSE Library and Ringel Gallery frontage.
## Purdue Road School's 2024 floor maps establish the room program. The race layout is an interpretation.

const SURFACE := preload("res://map/campus_surface.gdshader")
const StewartDressing := preload("res://map/interiors/stewart_dressing.gd")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")
const FLOOR := 0.09
const CEILING := 4.82
const CAMERA_LAYER := 1 << 1
const PORTALS := [25.0, 56.0]
const CLEAR_HALF_WIDTH := 6.50
const FLOOR_SHADER := """
shader_type spatial;

varying vec2 floor_position;

void vertex() {
	floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float speckle(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 tile_uv = floor_position / 1.82;
	vec2 joint_distance = min(fract(tile_uv), 1.0 - fract(tile_uv));
	float joint_width = min(joint_distance.x, joint_distance.y);
	float divider = 1.0 - smoothstep(0.003, 0.010 + fwidth(joint_width), joint_width);
	vec2 chip_uv = floor_position * 224.0;
	float grain = speckle(floor(chip_uv));
	float sharpness = 1.0 - smoothstep(0.35, 1.2, length(fwidth(chip_uv)));
	vec3 matrix_tint = mix(vec3(0.41, 0.35, 0.28), vec3(0.46, 0.39, 0.31), speckle(floor(tile_uv)));
	vec3 aggregate = mix(vec3(0.21, 0.17, 0.13), vec3(0.69, 0.61, 0.48), step(0.84, grain));
	float aggregate_weight = smoothstep(0.15, 0.30, length(fract(chip_uv) - vec2(0.5)));
	ALBEDO = mix(mix(matrix_tint, aggregate, (1.0 - aggregate_weight) * sharpness * 0.7),
		vec3(0.27, 0.22, 0.15), divider * 0.66);
	ROUGHNESS = mix(0.39, 0.55, divider);
	SPECULAR = 0.43;
}
"""

var _batches: Dictionary = {}
var _camera_body: StaticBody3D
var _limestone: Material
var _brick: Material
var _wood: Material
var _bronze: Material
var _glass: Material
var _plaster: Material
var _dark: Material
var _lamp: Material
var _tint: Material


static func build(parent: Node3D) -> void:
	var wing := new()
	wing.name = "Stewart Center public interiors"
	parent.add_child(wing)
	wing._build()


static func floor_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = FLOOR_SHADER
	var material := ShaderMaterial.new()
	material.resource_name = "Stewart ground and stone aggregate terrazzo"
	material.shader = shader
	return material


func _build() -> void:
	_limestone = _surface("Stewart pale limestone", Color("#bfb6a3"), 4)
	_brick = _surface("Stewart red-brown masonry", Color("#874a38"), 3)
	_wood = _surface("Stewart stained oak", Color("#785542"), 7)
	_bronze = _material("Stewart satin bronze", Color("#a78963"), 0.64, 0.40)
	_glass = _material("Stewart clear door glazing", Color("#87a8ab"), 0.12, 0.14)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color.a = 0.22
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_plaster = _material("Stewart mineral acoustic panels", Color("#c3beb0"), 0.0, 0.87)
	_dark = _material("Stewart graphite-painted steel", Color("#352f29"), 0.38, 0.52)
	_lamp = _material("Stewart opal LED diffuser", Color("#fff0d7"), 0.0, 0.47)
	_lamp.emission_enabled = true
	_lamp.emission = Color("#ffebcf")
	_lamp.emission_energy_multiplier = 1.20
	_tint = _material("Stewart gray-green exhibition fabric", Color("#53635e"), 0.0, 0.93)
	_camera_body = StaticBody3D.new()
	_camera_body.name = "Stewart Center camera boundary"
	_camera_body.collision_layer = CAMERA_LAYER
	_camera_body.collision_mask = 0
	add_child(_camera_body)

	_box(Vector3(43.5, FLOOR - 0.09, 176.0), Vector3(65.0, 0.18, 56.0), floor_material())
	_shell()
	_aisles()
	_foyer()
	_reading_room()
	_gallery()
	_ceiling()
	_flush()
	_dress()


func _dress() -> void:
	# Race-day props and crowds batch on their own and read the course route
	# from the campus to keep clear of the lanes.
	var dressing := StewartDressing.new()
	dressing.name = "Stewart Center dressing"
	add_child(dressing)
	var content := get_parent()
	dressing.build(content.get_parent() if content != null else null)


func _shell() -> void:
	# Event access uses two level entrances. The adjacent blind facade sections
	# retain the deep pale-stone reveals and controlled brick/glass rhythm.
	for interval: Vector2 in [Vector2(11.0, 18.5), Vector2(31.5, 49.5), Vector2(62.5, 76.0)]:
		var width := interval.y - interval.x
		var x := (interval.x + interval.y) * 0.5
		_box(Vector3(x, 0.43, 203.82), Vector3(width, 0.68, 0.36), _limestone)
		_box(Vector3(x, 2.48, 203.47), Vector3(width, 3.49, 0.34), _brick)
		_box(Vector3(x, 4.50, 203.78), Vector3(width, 0.56, 0.44), _limestone)
		_block_camera(Vector3(x, 2.34, 203.76), Vector3(width, 4.68, 0.42))
	for x: float in PORTALS:
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 6.80, 2.36, 203.435), Vector3(0.60, 4.54, 1.13), _limestone)
			_box(Vector3(x + side * 6.59, 2.62, 202.95), Vector3(0.18, 3.56, 0.17), _bronze)
		_box(Vector3(x, 4.90, 203.60), Vector3(14.24, 0.58, 0.80), _limestone)
		_box(Vector3(x, 0.074, 203.0), Vector3(12.97, 0.029, 1.39), _bronze)
		_block_camera(Vector3(x, 4.95, 203.57), Vector3(13.0, 0.67, 0.86))
	_label("STEWART CENTER", Vector3(25.0, 4.86, 204.017), 0.014, Color("#493b28"))
	_label("MEMORIAL MALL", Vector3(56.0, 4.86, 204.017), 0.012, Color("#493b28"))
	for side: float in [-1.0, 1.0]:
		var x := 11.28 if side < 0.0 else 75.72
		var face := x - side * 0.14
		_box(Vector3(x, 0.55, 176.0), Vector3(0.56, 0.92, 55.9), _limestone)
		_box(Vector3(x, 4.60, 176.0), Vector3(0.56, 0.47, 55.9), _limestone)
		for i in 7:
			var z := 152.0 + 8.0 * i
			_box(Vector3(x, 2.61, z - 3.69), Vector3(0.56, 3.25, 1.10), _brick)
			_box(Vector3(face, 2.55, z), Vector3(0.060, 2.66, 6.78), _glass)
			_box(Vector3(face, 1.15, z), Vector3(0.26, 0.13, 7.01), _limestone)
			_box(Vector3(face, 3.96, z), Vector3(0.26, 0.16, 7.01), _limestone)
			for rail: int in 5:
				_box(Vector3(face - side * 0.031, 2.55, z + (rail - 2) * 1.685),
					Vector3(0.12, 2.74, 0.079), _bronze)
			_box(Vector3(face, 2.27, z), Vector3(0.13, 0.092, 6.77), _bronze)
		_block_camera(Vector3(x, 2.37, 176.0), Vector3(0.56, 4.57, 56.0))
	_box(Vector3(43.5, 2.46, 148.30), Vector3(65.0, 4.74, 0.60), _brick)
	_box(Vector3(43.5, 0.59, 148.70), Vector3(65.0, 0.98, 0.22), _limestone)
	_block_camera(Vector3(43.5, 2.37, 148.30), Vector3(65.0, 4.56, 0.60))


func _aisles() -> void:
	var border := _material("Stewart dark perimeter terrazzo", Color("#655b52"), 0.0, 0.43)
	for x: float in [14.9, 72.9]:
		_box(Vector3(x, FLOOR, 176.0), Vector3(1.72, 0.014, 55.2), border)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 0.82, FLOOR + 0.007, 176.0), Vector3(0.035, 0.010, 55.2), _bronze)
	for x: float in [15.65, 66.35]:
		for z: float in [158.2, 173.9, 189.4, 202.0]:
			_box(Vector3(x, 2.42, z), Vector3(0.62, 4.66, 0.71), _limestone)
			_box(Vector3(x, 0.26, z), Vector3(0.82, 0.33, 0.88), _limestone)
			_box(Vector3(x, 4.54, z), Vector3(0.83, 0.24, 0.92), _limestone)
			_box(Vector3(x, 2.80, z + 0.376), Vector3(0.20, 0.39, 0.072), _bronze)
			_box(Vector3(x, 2.80, z + 0.422), Vector3(0.13, 0.29, 0.061), _lamp)
	for z: float in [158.7, 182.1, 199.5]:
		_box(Vector3(12.51, 0.54, z), Vector3(0.77, 0.19, 3.55), _wood)
		for end: float in [-1.26, 1.26]:
			_box(Vector3(12.51, 0.31, z + end), Vector3(0.63, 0.28, 0.13), _dark)


func _foyer() -> void:
	# The archive places the mural over the HSSE Library entrance. This original
	# mosaic echoes its land-grant subject in the adaptation's north-facing view.
	_box(Vector3(39.0, 2.35, 149.07), Vector3(21.0, 4.49, 0.74), _limestone)
	for x: float in [13.0, 26.7, 51.3, 67.9]:
		_box(Vector3(x, 2.46, 148.74), Vector3(0.46, 3.22, 0.27), _limestone)
	_box(Vector3(39.0, 1.48, 149.46), Vector3(10.0, 2.61, 0.12), _dark)
	_box(Vector3(39.0, 1.48, 149.54), Vector3(9.59, 2.47, 0.065), _glass)
	for member in 7:
		_box(Vector3(39.0 + (member - 3) * 1.60, 1.48, 149.61), Vector3(0.084, 2.58, 0.19), _bronze)
	_box(Vector3(39.0, 3.61, 149.58), Vector3(18.92, 1.46, 0.19), _wood)
	var mosaic: Array[StandardMaterial3D] = []
	for color: Color in [Color("#b19c76"), Color("#64736a"), Color("#964e3e"), Color("#d4ba84"), Color("#354f54"), Color("#696958")]:
		mosaic.append(_material("Stewart original ceramic mosaic", color, 0.0, 0.64))
	for row in 6:
		for column in 72:
			var hill := 1.1 + 1.25 * sin(column * 0.156) + 0.72 * sin(column * 0.31)
			var key := 3 if row > hill else 1
			if row > 1 and absf(float(column - 37)) < 2.0 + absf(row - 4) * 0.65:
				key = 4
			elif row < 3 and (column + row * 7) % 13 < 4:
				key = 2
			elif (column * 3 + row * 5) % 17 < 4:
				key = 0 if row > hill else 5
			_box(Vector3(29.82 + column * 0.259, 3.08 + row * 0.21, 149.697),
				Vector3(0.249, 0.201, 0.043), mosaic[key])
	_label("HSSE LIBRARY", Vector3(39.0, 2.75, 149.73), 0.009, Color("#f1d9a5"))
	_label("WEST FOYER", Vector3(55.7, 2.57, 149.046), 0.012, Color("#5f4733"))
	for x: float in [20.5, 55.8, 63.5]:
		_box(Vector3(x, 0.61, 150.65), Vector3(4.9, 0.24, 1.22), _wood)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 1.80, 0.35, 150.65), Vector3(0.18, 0.48, 0.83), _bronze)


func _reading_room() -> void:
	# The room sits behind the two racing lanes. Sight lines through glazing
	# reveal shelving, tables and reading lamps on either pass.
	for x: float in [34.35, 45.65]:
		_box(Vector3(x, 0.55, 189.80), Vector3(0.25, 0.92, 20.35), _wood)
		_box(Vector3(x, 3.30, 189.80), Vector3(0.24, 0.17, 20.35), _bronze)
		for index in 8:
			var z := 180.62 + index * 2.60
			_box(Vector3(x, 2.16, z), Vector3(0.23, 2.38, 0.11), _bronze)
			if index < 7:
				_box(Vector3(x, 2.14, z + 1.30), Vector3(0.038, 2.27, 2.48), _glass)
	_box(Vector3(40.0, 4.45, 189.80), Vector3(12.07, 0.26, 20.73), _wood)
	_box(Vector3(40.0, 0.55, 179.68), Vector3(11.07, 0.92, 0.25), _wood)
	_box(Vector3(40.0, 2.16, 179.68), Vector3(10.73, 2.29, 0.043), _glass)
	_box(Vector3(40.0, 2.16, 200.0), Vector3(11.20, 4.14, 0.33), _wood)
	for x: float in [35.0, 45.0]:
		for z: float in [180.3, 199.5]:
			_box(Vector3(x, 2.18, z), Vector3(0.56, 4.16, 0.51), _limestone)
	var books: Array[StandardMaterial3D] = []
	for color: Color in [Color("#664b3c"), Color("#9b7855"), Color("#4e6665"), Color("#a2a088"), Color("#794e50")]:
		books.append(_material("Stewart cloth-bound spines", color, 0.0, 0.83))
	for z: float in [182.90, 188.45, 194.0, 198.07]:
		_box(Vector3(37.18, 1.48, z), Vector3(0.70, 2.79, 2.33), _wood)
		for level in 4:
			var y := 0.40 + level * 0.58
			_box(Vector3(37.64, y, z), Vector3(0.50, 0.069, 2.33), _wood)
			for book in 11:
				var index := (roundi(z * 100.0) + level * 5 + book * 3) % books.size()
				var height := 0.29 + float((book * 7 + level * 3) % 7) * 0.024
				_box(Vector3(37.75, y + 0.04 + height * 0.5, z - 0.97 + book * 0.194),
					Vector3(0.25, height, 0.151), books[index])
	for z: float in [183.7, 190.6, 197.14]:
		_box(Vector3(42.5, 0.94, z), Vector3(2.98, 0.12, 2.18), _wood)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(42.5 + side * 1.20, 0.48, z), Vector3(0.17, 0.78, 1.80), _wood)
			_box(Vector3(42.5 + side * 1.26, 1.16, z), Vector3(0.09, 0.40, 0.08), _bronze)
			_box(Vector3(42.5 + side * 1.26, 1.39, z), Vector3(0.53, 0.12, 0.19), _lamp)
	_label("READING ROOM", Vector3(40.0, 3.72, 179.51), 0.009, Color("#e5d5b3"), PI)
	_block_camera(Vector3(40.0, 2.29, 189.80), Vector3(11.56, 4.32, 20.78))


func _gallery() -> void:
	var colors := [
		_material("Ringel gallery ochre pigment", Color("#b08e59"), 0.0, 0.81),
		_material("Ringel gallery oxidized red pigment", Color("#8b5043"), 0.0, 0.81),
		_material("Ringel gallery slate pigment", Color("#5f6b70"), 0.0, 0.81),
	]
	_label("RINGEL GALLERY", Vector3(67.4, 3.06, 203.29), 0.009, Color("#ede0c2"), PI)
	for i in 5:
		var z := 157.6 + 9.3 * i
		_box(Vector3(73.51, 2.11, z), Vector3(0.49, 3.83, 4.17), _plaster)
		_box(Vector3(73.24, 2.36, z), Vector3(0.12, 2.05, 2.83), _wood)
		_box(Vector3(73.17, 2.36, z), Vector3(0.037, 1.93, 2.70), _tint)
		for panel in 4:
			_box(Vector3(73.141, 1.86 + panel * 0.26, z - 0.52 + (panel % 2) * 0.88),
				Vector3(0.019, 0.29, 1.15), colors[(panel + i) % colors.size()])
		if i < 4:
			_box(Vector3(68.25, 0.51, z + 3.05), Vector3(2.45, 0.84, 1.30), _wood)
			_box(Vector3(68.25, 0.972, z + 3.05), Vector3(2.51, 0.078, 1.36), _limestone)
		_downlight(Vector3(69.8, 4.55, z), Color("#fff1d4"), 6.9, 0.68)


func _ceiling() -> void:
	_box(Vector3(43.5, CEILING + 0.17, 176.0), Vector3(65.0, 0.34, 56.0), _plaster)
	_block_camera(Vector3(43.5, CEILING + 0.17, 176.0), Vector3(65.0, 0.34, 56.0))
	for x: float in [16.0, 35.6, 45.5, 66.0]:
		for slat in 5:
			_box(Vector3(x + slat * 0.24, 4.77, 176.0), Vector3(0.086, 0.10, 55.9), _wood)
	for z: float in [153.0, 161.5, 170.0, 178.5, 187.0, 195.5, 203.1]:
		_box(Vector3(43.5, 4.76, z), Vector3(65.0, 0.12, 0.14), _bronze)
	for x: float in [21.4, 28.6, 39.0, 52.4, 59.6]:
		for z: float in [155.8, 165.9, 177.1, 188.4, 198.7]:
			if x == 39.0 and z > 169.0:
				continue
			_box(Vector3(x, 4.73, z), Vector3(0.37, 0.14, 3.98), _bronze)
			_box(Vector3(x, 4.646, z), Vector3(0.30, 0.04, 3.72), _lamp)
	for x: float in [25.0, 56.0]:
		for z: float in [158.5, 171.1, 183.5, 196.3]:
			_downlight(Vector3(x, 4.49, z), Color("#ffead0"), 12.0, 1.42)
	_downlight(Vector3(39.0, 4.49, 157.6), Color("#fff0da"), 13.4, 1.60)
	_downlight(Vector3(40.0, 4.27, 191.0), Color("#f5e5cf"), 11.0, 1.02)


func _surface(title: String, color: Color, finish: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = SURFACE
	material.set_shader_parameter("ink", color)
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("campus_detail", CAMPUS_DETAIL)
	return material


func _material(title: String, color: Color, metalness: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = title
	material.albedo_color = color
	material.metallic = metalness
	material.roughness = roughness
	return material


func _box(center: Vector3, dimensions: Vector3, material: Material) -> void:
	if not _batches.has(material):
		_batches[material] = []
	_batches[material].append(Transform3D(Basis.from_scale(dimensions), center))


func _flush() -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	for material: Material in _batches:
		var transforms: Array = _batches[material]
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = cube
		mesh.instance_count = transforms.size()
		for i in transforms.size():
			mesh.set_instance_transform(i, transforms[i])
		var batch := MultiMeshInstance3D.new()
		batch.name = material.resource_name
		batch.material_override = material
		batch.multimesh = mesh
		if material == _glass or material == _lamp:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
	_batches.clear()


func _block_camera(center: Vector3, dimensions: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	collider.position = center
	_camera_body.add_child(collider)


func _label(text: String, at: Vector3, pixel: float, tint: Color, heading := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.rotation.y = heading
	label.font_size = 41
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = tint
	add_child(label)


func _downlight(at: Vector3, tint: Color, reach: float, energy: float) -> void:
	# Spotlights keep the bounce lighting localized and avoid a shadow map per fixture.
	var light := SpotLight3D.new()
	light.position = at
	light.rotation.x = -PI * 0.5
	light.spot_angle = 64.0
	light.spot_range = reach
	light.spot_attenuation = 1.4
	light.spot_angle_attenuation = 1.55
	light.light_color = tint
	light.light_energy = energy * 1.16
	add_child(light)
