extends Node3D
## Batched race-day festival pieces (exhibit tents, crowds and flags) for the campus courses.

const FLAGS := preload("res://map/course_banner.gdshader")
const SURFACE := preload("res://map/campus_surface.gdshader")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")
const ARCHITECTURAL_FINISH := {"brick": 3, "brick trim": 3, "concrete": 4}
const COLORS := {
	"onyx": Color("#25292c"), "iron": Color("#44484c"), "soft shade": Color("#3d3c3b"),
	"gold": Color("#dcb05b"), "cream": Color("#ead9ad"), "white": Color("#f1e7d1"),
	"brick": Color("#9a5240"), "brick trim": Color("#be7c60"), "concrete": Color("#9b9181"),
	"dark glass": Color("#374b57"), "lit glass": Color("#aeb49d"), "glass": Color("#748a8e"),
	"orange": Color("#eb7f45"), "jade": Color("#458c86"), "lavender": Color("#7d689e"),
	"leaf": Color("#566c3b"), "leaf light": Color("#788a48"), "wood": Color("#775644"),
	"amber lamp": Color("#ffce78"), "mint lamp": Color("#68eac1"),
	"red": Color("#a04031"), "sky": Color("#5c8c9a"),
	"person 1": Color("#b88b65"), "person 2": Color("#704b38"), "person 3": Color("#dbb38d"),
}
const CROWD := ["onyx", "gold", "white", "jade", "orange", "iron", "lavender"]

var _parts := {}
var _box_mesh := BoxMesh.new()
var _seed := RandomNumberGenerator.new()


func build_central_events(sites: Array[Transform3D], course: int) -> void:
	const EXHIBITS := ["CAMPUS RADIO", "ROBOTICS DEMO", "POTTERY CLUB", "GOLDEN TICKET", "RACE CONTROL"]
	const TENTS := ["jade", "gold", "red", "lavender", "orange"]
	_seed.seed = 1969 + course
	for index in sites.size():
		var frame := sites[index]
		var exhibit := (index + course) % EXHIBITS.size()
		var trim: String = TENTS[exhibit]
		_lump(frame, "concrete", Vector3(0, 0.08, 0), Vector3(5.9, 0.16, 5.0))
		_lump(frame, "onyx", Vector3(0, 0.52, 0), Vector3(4.6, 0.94, 1.25))
		_lump(frame, trim, Vector3(0, 1.04, 0), Vector3(4.70, 0.14, 1.35))
		for x: float in [-2.4, 2.4]:
			_lump(frame, "iron", Vector3(x, 1.55, -1.25), Vector3(0.14, 3.05, 0.16))
			_lump(frame, "iron", Vector3(x, 1.55, 1.25), Vector3(0.14, 3.05, 0.16))
		_lump(frame, trim, Vector3(0, 3.0, 0), Vector3(5.04, 0.43, 2.75))
		_lump(frame, "cream", Vector3(0, 3.3, 0), Vector3(4.8, 0.16, 2.35))
		_sign(frame, EXHIBITS[exhibit], Vector3(0, 3.02, -1.41), Vector3.FORWARD, 0.016, "white")
		for person in 6:
			var at := Vector3(-2.25 + person * 0.9, 0, -1.6 + float(person % 2) * 0.45)
			_person(frame, at, exhibit + person, person % 3 == 0)
		if exhibit == 0:
			for speaker: float in [-1.0, 1.0]:
				_lump(frame, "iron", Vector3(speaker * 1.55, 1.44, 0), Vector3(0.77, 0.79, 0.44))
				_lump(frame, "amber lamp", Vector3(speaker * 1.55, 1.51, -0.24), Vector3(0.31, 0.32, 0.08))
		elif exhibit == 1:
			_lump(frame, "white", Vector3(0, 1.44, 0), Vector3(0.62, 0.76, 0.47))
			_lump(frame, "mint lamp", Vector3(0, 1.77, -0.25), Vector3(0.41, 0.12, 0.10))
		else:
			for prop in range(-2, 3):
				_lump(frame, TENTS[posmod(prop + exhibit, TENTS.size())], Vector3(prop * 0.64, 1.25, 0),
					Vector3(0.29, 0.44, 0.29))
		_flag(frame, Vector3(-2.57, 0.02, 1.22), trim, 0.92)
	_flush()


func _flag(frame: Transform3D, at: Vector3, color: String, size: float) -> void:
	_lump(frame, "iron", at + Vector3.UP * size * 2.2, Vector3(0.11, 4.4, 0.11) * size)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.52, 1.52) * size
	mesh.subdivide_width = 5
	mesh.subdivide_depth = 6
	mesh.orientation = PlaneMesh.FACE_Z
	var material := ShaderMaterial.new()
	material.shader = FLAGS
	material.set_shader_parameter("field", COLORS[color])
	material.set_shader_parameter("trim", COLORS.cream)
	material.set_shader_parameter("phase", at.x * 0.41 + at.z * 0.34)
	var flag := MeshInstance3D.new()
	flag.mesh = mesh
	flag.material_override = material
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flag)
	flag.transform = frame * Transform3D(Basis.IDENTITY, at + Vector3(0.81, 3.58, 0) * size)


func _person(frame: Transform3D, at: Vector3, variation: int, arms_up: bool) -> void:
	var outfit: String = CROWD[posmod(variation, CROWD.size())]
	var skin := "person %d" % (variation % 3 + 1)
	var height := 1.19 + _seed.randf_range(-0.13, 0.13)
	_lump(frame, outfit, at + Vector3.UP * (height - 0.13), Vector3(0.43, 0.52, 0.29))
	_lump(frame, skin, at + Vector3.UP * (height + 0.28), Vector3(0.26, 0.27, 0.26))
	_lump(frame, "soft shade", at + Vector3.UP * (height + 0.44), Vector3(0.28, 0.08, 0.27))
	for side: float in [-1.0, 1.0]:
		_lump(frame, "onyx", at + Vector3(side * 0.12, 0.34, 0), Vector3(0.17, 0.63, 0.19))
	if arms_up:
		for side: float in [-1.0, 1.0]:
			_lump(frame, outfit, at + Vector3(side * 0.31, height + 0.14, 0), Vector3(0.13, 0.58, 0.15), Basis(Vector3.FORWARD, -side * 0.44))
			_lump(frame, skin, at + Vector3(side * 0.43, height + 0.44, 0), Vector3(0.13, 0.17, 0.13))


func _sign(frame: Transform3D, title: String, at: Vector3, facing: Vector3, size: float, color: String) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.font_size = 40
	label.pixel_size = size
	label.outline_size = 5
	label.modulate = COLORS[color]
	label.no_depth_test = false
	label.double_sided = false
	add_child(label)
	var up := Vector3.BACK if facing == Vector3.UP else Vector3.UP
	label.transform = frame * Transform3D(Basis.looking_at(facing, up, true), at)
	return label


func _lump(frame: Transform3D, color: String, at: Vector3, size: Vector3, basis := Basis.IDENTITY, shape: Mesh = null) -> void:
	var key := [color, shape]
	if not _parts.has(key):
		_parts[key] = []
	_parts[key].append(frame * Transform3D(basis.scaled_local(size), at))


func _flush() -> void:
	for key: Array in _parts:
		var transforms: Array = _parts[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = key[1] if key[1] else _box_mesh
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
		var mesh := MultiMeshInstance3D.new()
		mesh.name = "Campus festival " + key[0]
		mesh.multimesh = batch
		mesh.material_override = _material(key[0])
		add_child(mesh)
	_parts.clear()


func _material(color: String) -> Material:
	if ARCHITECTURAL_FINISH.has(color):
		var surface := ShaderMaterial.new()
		surface.shader = SURFACE
		surface.set_shader_parameter("finish", ARCHITECTURAL_FINISH[color])
		surface.set_shader_parameter("ink", COLORS[color])
		surface.set_shader_parameter("campus_detail", CAMPUS_DETAIL)
		return surface
	var material := StandardMaterial3D.new()
	material.albedo_color = COLORS[color]
	material.roughness = 0.90
	if color in ["glass", "dark glass", "lit glass"]:
		material.metallic = 0.38
		material.roughness = 0.27
	elif color.ends_with("lamp"):
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.72
	return material
