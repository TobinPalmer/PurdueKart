extends Node3D
## Union Run's ground-floor arcade is a race adaptation of the Union's public spaces.
## Portal positions and the connections to the salon and dining room are game geometry.

const AXIS_X := 160.55
const NORTH_Z := 142.0
const SOUTH_Z := 214.0
const HALF_HALL := 6.28
const CEILING := 5.10
const BAY := 6.0

const SURFACE := preload("res://map/campus_surface.gdshader")
const UnionDressing := preload("res://map/interiors/union_dressing.gd")
const SCANS := preload("res://art/surface/campus-detail.png")
# Loaded when the hall is built, so the other courses do not hold large art they never show.
const MURAL_PATH := "res://art/union-mural.png"
const STAINED_GLASS_PATH := "res://art/union-glass.png"
const TERRAZZO_SHADER := """
shader_type spatial;

varying vec2 floor_position;

float cell_value(vec2 id) {
	return fract(52.9829189 * fract(dot(id, vec2(0.06711056, 0.00583715))));
}

void vertex() {
	floor_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 tile = floor_position / 1.40;
	vec2 tile_edge = abs(fract(tile) - 0.5);
	float grout = smoothstep(0.492, 0.500, max(tile_edge.x, tile_edge.y));
	vec2 aggregate = floor_position * 74.0;
	vec2 id = floor(aggregate);
	float grain = cell_value(id);
	vec2 center = vec2(grain, cell_value(id + 73.0)) * 0.36;
	float radius = 0.19 + grain * 0.21;
	float chip_edge = length((fract(aggregate) - 0.32 - center) * vec2(1.0, 1.32));
	float footprint = max(fwidth(aggregate.x), fwidth(aggregate.y));
	float chip = (1.0 - smoothstep(radius - 0.07, radius + 0.09, chip_edge))
		* (1.0 - smoothstep(0.65, 1.7, footprint));
	vec3 binder = vec3(0.32, 0.258, 0.203) * mix(0.92, 1.06, cell_value(floor(tile)));
	vec3 chips = mix(vec3(0.11, 0.086, 0.066), vec3(0.69, 0.63, 0.52), grain);
	ALBEDO = mix(mix(binder, chips, chip * 0.72), binder * 0.63, grout * 0.55);
	ROUGHNESS = mix(0.49 + chip * 0.09, 0.78, grout);
	SPECULAR = 0.43;
}
"""

var _boxes: Dictionary[Material, Array] = {}
var _arches := SurfaceTool.new()

var _limestone: ShaderMaterial
var _oak: ShaderMaterial
var _plaster: StandardMaterial3D
var _base: StandardMaterial3D
var _bronze: StandardMaterial3D
var _opal: StandardMaterial3D
var _leather: StandardMaterial3D
var _hearth: StandardMaterial3D
var _ember: StandardMaterial3D
var _glass: StandardMaterial3D
var _artwork: StandardMaterial3D
var _terrazzo: ShaderMaterial


static func build(parent: Node3D) -> void:
	var interior = new()
	interior.name = "Purdue Memorial Union | Race arcade"
	parent.add_child(interior)
	interior._model()


static func floor_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = "PMU • Honed stone-chip terrazzo"
	material.shader = Shader.new()
	material.shader.code = TERRAZZO_SHADER
	return material


func _model() -> void:
	_limestone = _finish("PMU • Honed Indiana limestone", Color("#baa48a"), 4)
	_oak = _finish("PMU • Stained quarter-sawn oak", Color("#654432"), 7)
	_plaster = _material("PMU • Warm plaster", Color("#d3c4a9"), 0.0, 0.83)
	_base = _material("PMU • Honed veined stone", Color("#56483e"), 0.0, 0.51)
	_bronze = _material("PMU • Satin bronze", Color("#987343"), 0.82, 0.38)
	_opal = _material("PMU • Opal lamp", Color("#f7dfb4"), 0.0, 0.48, 0.38)
	_leather = _material("PMU • Burgundy leather", Color("#6b352a"), 0.0, 0.54)
	_hearth = _material("PMU • Blackened cast iron", Color("#37332e"), 0.76, 0.65)
	_ember = _material("PMU • Fireplace ember", Color("#e26b2b"), 0.0, 0.78, 0.32)
	_glass = _material("PMU • Leaded art glass", Color.WHITE, 0.0, 0.34)
	var stained_glass := load(STAINED_GLASS_PATH) as Texture2D
	_glass.albedo_texture = stained_glass
	_glass.emission_enabled = true
	_glass.emission_texture = stained_glass
	_glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_glass.emission = Color.WHITE
	_glass.emission_energy_multiplier = 0.35
	_artwork = _material("PMU • Framed campus artwork", Color.WHITE, 0.0, 0.66)
	_artwork.albedo_texture = load(MURAL_PATH) as Texture2D
	_terrazzo = floor_material()
	_arches.begin(Mesh.PRIMITIVE_TRIANGLES)

	_box(_terrazzo, Vector3(AXIS_X, -0.077, 178.0), Vector3(21.60, 0.104, SOUTH_Z - NORTH_Z))
	_box(_plaster, Vector3(AXIS_X, CEILING + 0.07, 178.0), Vector3(21.60, 0.14, SOUTH_Z - NORTH_Z))
	_camera_ceiling()
	for end: float in [NORTH_Z + 0.18, SOUTH_Z - 0.18]:
		_portal(end)
	for side: float in [-1.0, 1.0]:
		_arcade_wall(side)
	for index in 12:
		var z := NORTH_Z + (index + 0.5) * BAY
		_box(_oak, Vector3(AXIS_X, 4.78, z - BAY * 0.5), Vector3(12.52, 0.37, 0.35))
		_box(_oak, Vector3(AXIS_X, 4.92, z), Vector3(12.54, 0.18, 5.44))
		_box(_plaster, Vector3(AXIS_X, 4.811, z), Vector3(11.80, 0.04, 4.94))
		for offset: float in [-3.70, 3.70]:
			_box(_oak, Vector3(AXIS_X + offset, 4.69, z), Vector3(0.21, 0.16, 5.54))
		if index % 2 == 0:
			_pendant(z)
	for transition: float in [174.0, 202.0]:
		_crossing_arch(transition)

	_side_room(-1.0, 190.0, true)
	_side_room(1.0, 166.0, false)
	_flush()
	_dress()


func _dress() -> void:
	# Race-day props and crowds batch on their own and read the course route
	# from the campus to keep clear of the lanes.
	var dressing := UnionDressing.new()
	dressing.name = "Union dressing"
	add_child(dressing)
	var content := get_parent()
	dressing.build(content.get_parent() if content != null else null)


func _camera_ceiling() -> void:
	var roof := StaticBody3D.new()
	roof.name = "Arcade camera ceiling"
	roof.collision_layer = 1 << 1
	roof.collision_mask = 0
	var ceiling_shape := BoxShape3D.new()
	ceiling_shape.size = Vector3(21.60, 0.14, SOUTH_Z - NORTH_Z)
	var ceiling := CollisionShape3D.new()
	ceiling.shape = ceiling_shape
	roof.add_child(ceiling)
	add_child(roof)
	roof.position = Vector3(AXIS_X, CEILING + 0.07, 178.0)


func _arcade_wall(side: float) -> void:
	var wall_x := AXIS_X + side * HALF_HALL
	for index in 12:
		var z := NORTH_Z + (index + 0.5) * BAY
		var doorway := (side < 0.0 and index in [7, 8]) or (side > 0.0 and index in [3, 4])
		var pier_x := wall_x - side * 0.12
		_box(_limestone, Vector3(pier_x, 2.54, z - BAY * 0.5), Vector3(0.56, 5.06, 0.55))
		_box(_base, Vector3(pier_x, 0.17, z - BAY * 0.5), Vector3(0.65, 0.34, 0.63))
		_box(_limestone, Vector3(pier_x, 4.39, z - BAY * 0.5), Vector3(0.68, 0.24, 0.67))
		_box(_oak, Vector3(wall_x - side * 0.09, 4.61, z), Vector3(0.32, 0.18, BAY))
		if doorway:
			_box(_plaster, Vector3(wall_x, 4.01, z), Vector3(0.27, 2.18, BAY - 0.10))
			for end: float in [-1.0, 1.0]:
				_wall_panel(wall_x, side, z + end * 2.15, 1.64)
				_box(_limestone, Vector3(pier_x, 1.15, z + end * 1.26), Vector3(0.61, 2.30, 0.25))
			_arch(Vector3(pier_x, 2.29, z), Vector3.BACK, Vector3.RIGHT, 1.14, 0.65, 0.18, 0.56)
			if index in [4, 8]:
				var label := "GREAT HALL" if side < 0.0 else "DINING COURT"
				_sign(label, Vector3(pier_x - side * 0.16, 3.38, z), -side * PI * 0.5, 25, 0.008)
			continue
		_wall_panel(wall_x, side, z, BAY - 0.12)
		if index in [1, 5, 10]:
			_wall_display(pier_x, side, z)
		else:
			_window(pier_x, side, z)
		for end: float in [-1.0, 1.0]:
			var sconce := Vector3(pier_x - side * 0.24, 2.84, z + end * 2.08)
			_box(_bronze, sconce, Vector3(0.28, 0.45, 0.28))
			_box(_opal, sconce - Vector3.RIGHT * side * 0.10, Vector3(0.18, 0.31, 0.20))


func _wall_panel(x: float, side: float, z: float, width: float) -> void:
	_box(_plaster, Vector3(x, CEILING * 0.5, z), Vector3(0.29, CEILING, width))
	_box(_oak, Vector3(x - side * 0.18, 0.57, z), Vector3(0.12, 1.14, width))
	_box(_base, Vector3(x - side * 0.24, 0.12, z), Vector3(0.11, 0.24, width))
	_box(_oak, Vector3(x - side * 0.25, 1.15, z), Vector3(0.18, 0.09, width))


func _window(x: float, side: float, z: float) -> void:
	var face := x - side * 0.16
	_box(_limestone, Vector3(face, 1.26, z), Vector3(0.56, 0.14, 3.43))
	_box(_base, Vector3(face, 2.48, z), Vector3(0.32, 2.28, 3.14))
	_box(_glass, Vector3(face - side * 0.17, 2.47, z), Vector3(0.025, 2.06, 2.86))
	for mullion in range(-2, 3):
		_box(_bronze, Vector3(face - side * 0.20, 2.48, z + mullion * 0.72), Vector3(0.08, 2.16, 0.047))
	for course: float in [1.45, 2.20, 2.98, 3.52]:
		_box(_bronze, Vector3(face - side * 0.20, course, z), Vector3(0.08, 0.048, 2.95))
	_arch(Vector3(face, 3.51, z), Vector3.BACK, Vector3.RIGHT, 1.49, 0.59, 0.13, 0.31)


func _wall_display(x: float, side: float, z: float) -> void:
	_box(_oak, Vector3(x - side * 0.16, 2.44, z), Vector3(0.34, 2.65, 3.44))
	_box(_bronze, Vector3(x - side * 0.345, 2.44, z), Vector3(0.065, 2.47, 3.28))
	_box(_artwork, Vector3(x - side * 0.39, 2.44, z), Vector3(0.021, 2.31, 3.13))


func _portal(z: float) -> void:
	for side: float in [-1.0, 1.0]:
		var x := AXIS_X + side * 5.65
		_box(_limestone, Vector3(x, 1.88, z), Vector3(0.73, 3.76, 0.70))
		_box(_base, Vector3(x, 0.18, z), Vector3(0.82, 0.36, 0.88))
		_box(_limestone, Vector3(AXIS_X + side * 8.32, 2.54, z), Vector3(4.82, 5.07, 0.43))
		var jamb := Vector3(AXIS_X + side * 5.35, 1.79, z - signf(z - 178.0) * 0.35)
		_box(_bronze, jamb, Vector3(0.13, 3.60, 0.13))
	_arch(Vector3(AXIS_X, 3.73, z), Vector3.RIGHT, Vector3.BACK, 5.28, 1.09, 0.21, 0.67)
	_arch(Vector3(AXIS_X, 3.73, z), Vector3.RIGHT, Vector3.BACK, 5.51, 1.19, 0.12, 0.81)
	_box(_limestone, Vector3(AXIS_X, 5.056, z), Vector3(11.30, 0.10, 0.52))
	_box(_bronze, Vector3(AXIS_X, 0.009, z), Vector3(10.45, 0.013, 0.12))
	_sign("PURDUE MEMORIAL UNION", Vector3(AXIS_X, 4.69, z + signf(z - 178.0) * 0.52),
		0.0 if z > 178.0 else PI, 44, 0.009)


func _crossing_arch(z: float) -> void:
	# Stone transverse arches break the timber-ceiling rhythm between room groups.
	for side: float in [-1.0, 1.0]:
		var x := AXIS_X + side * 5.93
		_box(_limestone, Vector3(x, 1.88, z), Vector3(0.55, 3.76, 0.64))
		_box(_limestone, Vector3(x, 3.68, z), Vector3(0.67, 0.17, 0.74))
		_box(_bronze, Vector3(AXIS_X + side * 5.50, -0.012, z), Vector3(0.05, 0.008, 2.35))
	_arch(Vector3(AXIS_X, 3.73, z), Vector3.RIGHT, Vector3.BACK, 5.67, 1.04, 0.25, 0.67)


func _sign(text: String, at: Vector3, yaw: float, size: int, scale: float) -> void:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = size
	sign.pixel_size = scale
	sign.outline_size = 0
	sign.modulate = Color("#ccb88e")
	sign.shaded = true
	sign.rotation.y = yaw
	add_child(sign)
	sign.position = at


func _pendant(z: float) -> void:
	_box(_bronze, Vector3(AXIS_X, 4.73, z), Vector3(0.10, 0.38, 0.10))
	_box(_bronze, Vector3(AXIS_X, 4.56, z), Vector3(2.85, 0.10, 0.48))
	_box(_opal, Vector3(AXIS_X, 4.501, z), Vector3(2.58, 0.039, 0.31))
	var lighting := SpotLight3D.new()
	lighting.spot_range = 10.0
	lighting.spot_angle = 64.0
	lighting.spot_attenuation = 0.78
	lighting.light_color = Color("#ffe6c3")
	lighting.light_energy = 2.3
	lighting.rotation_degrees.x = -90.0
	add_child(lighting)
	lighting.position = Vector3(AXIS_X, 4.43, z)


func _side_room(side: float, z: float, salon: bool) -> void:
	var x := AXIS_X + side * 8.55
	var outer := AXIS_X + side * 10.55
	_box(_plaster, Vector3(outer, 2.54, z), Vector3(0.24, 5.08, 12.02))
	_box(_oak, Vector3(outer - side * 0.12, 0.66, z), Vector3(0.13, 1.32, 12.00))
	_box(_oak, Vector3(x, 4.56, z), Vector3(3.98, 0.25, 0.24))
	for end: float in [-1.0, 1.0]:
		_box(_plaster, Vector3(x, 2.54, z + end * 6.0), Vector3(4.16, 5.08, 0.24))
		_box(_oak, Vector3(x, 0.65, z + end * 5.86), Vector3(4.12, 1.30, 0.11))
	if salon:
		_box(_oak, Vector3(x, 0.015, z), Vector3(3.76, 0.015, 11.53))
		_box(_limestone, Vector3(outer + 0.11, 1.61, z), Vector3(0.54, 3.22, 2.86))
		_box(_hearth, Vector3(outer + 0.40, 0.79, z), Vector3(0.15, 1.23, 1.56))
		_box(_ember, Vector3(outer + 0.49, 0.27, z), Vector3(0.25, 0.09, 0.85))
		_box(_limestone, Vector3(outer + 0.34, 1.53, z), Vector3(0.94, 0.14, 3.18))
		for end: float in [-1.0, 1.0]:
			_bench(Vector3(x, 0.0, z + end * 3.13), end)
			_box(_oak, Vector3(x, 0.42, z + end * 2.05), Vector3(1.0, 0.08, 0.61))
	else:
		for offset: float in [-3.92, 0.0, 3.92]:
			_box(_oak, Vector3(x, 0.73, z + offset), Vector3(1.28, 0.08, 1.09))
			_box(_hearth, Vector3(x, 0.34, z + offset), Vector3(0.11, 0.69, 0.11))
			for end: float in [-1.0, 1.0]:
				_bench(Vector3(x, 0.0, z + offset + end * 1.02), end)
	var fixture := OmniLight3D.new()
	fixture.omni_range = 6.55
	fixture.omni_attenuation = 1.25
	fixture.light_color = Color("#ffd9ae")
	fixture.light_energy = 1.25
	add_child(fixture)
	fixture.position = Vector3(x, 3.61, z)


func _bench(at: Vector3, facing: float) -> void:
	_box(_oak, at + Vector3.UP * 0.23, Vector3(1.57, 0.46, 0.61))
	_box(_leather, at + Vector3.UP * 0.48, Vector3(1.51, 0.11, 0.57))
	_box(_leather, at + Vector3(0.0, 0.72, facing * 0.25), Vector3(1.54, 0.48, 0.14))


func _arch(origin: Vector3, horizontal: Vector3, depth: Vector3, span: float, rise: float,
		band: float, thickness: float) -> void:
	# Two traced curves make the pointed intrados. Small separate joint gaps expose shadow.
	for side: float in [-1.0, 1.0]:
		for wedge in 8:
			var start := (wedge + 0.032) / 8.0 * PI * 0.5
			var end := (wedge + 0.968) / 8.0 * PI * 0.5
			if horizontal.cross(Vector3.UP).dot(depth) * side < 0.0:
				var before := start
				start = end
				end = before
			var a := origin + _arch_point(horizontal * side, start, span, rise)
			var b := origin + _arch_point(horizontal * side, end, span, rise)
			var c := origin + _arch_point(horizontal * side, end, span + band, rise + band)
			var d := origin + _arch_point(horizontal * side, start, span + band, rise + band)
			var inset := depth * thickness * 0.5
			_quad(a - inset, d - inset, c - inset, b - inset)
			_quad(a + inset, b + inset, c + inset, d + inset)
			_quad(a - inset, b - inset, b + inset, a + inset)
			_quad(d - inset, d + inset, c + inset, c - inset)
			_quad(a - inset, a + inset, d + inset, d - inset)
			_quad(b - inset, c - inset, c + inset, b + inset)


func _arch_point(direction: Vector3, angle: float, span: float, rise: float) -> Vector3:
	var t := cos(angle)
	return direction * (span * t) + Vector3.UP * (rise * sin(angle) * (1.0 - 0.28 * t))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for point: Vector3 in [a, b, c, a, c, d]:
		_arches.set_normal(normal)
		_arches.add_vertex(point)


func _finish(label: String, ink: Color, finish: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = label
	material.shader = SURFACE
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("campus_detail", SCANS)
	return material


func _material(label: String, ink: Color, metal: float, roughness: float, emission := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = label
	material.albedo_color = ink
	material.metallic = metal
	material.roughness = roughness
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = ink
		material.emission_energy_multiplier = emission
	return material


func _box(material: Material, at: Vector3, size: Vector3) -> void:
	if not _boxes.has(material):
		_boxes[material] = []
	_boxes[material].append(Transform3D(Basis.from_scale(size), at))


func _flush() -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for material in _boxes:
		var transforms: Array = _boxes[material]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = unit
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
		var geometry := MultiMeshInstance3D.new()
		geometry.name = material.resource_name
		geometry.multimesh = batch
		geometry.material_override = material
		add_child(geometry)
	var stonework := MeshInstance3D.new()
	stonework.name = "Cut limestone voussoirs"
	_arches.index()
	stonework.mesh = _arches.commit()
	stonework.material_override = _limestone
	add_child(stonework)
	_boxes.clear()
