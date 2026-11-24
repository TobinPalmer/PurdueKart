extends Node3D
## Folding sail wing in kart-local space. The kart faces +Z.

const MOUNT := Vector3(0.0, 0.69, -0.64)
const FOLDED := Vector3(0.0, 0.99, -0.76)
const OPEN := Vector3(0.0, 2.14, -0.43)
const WING_ROOT := 0.09
const STRUT_PICKUP := Vector3(1.12, 0.05, 0.19)
const SAIL := Color("#dfac46")
const PALE := Color("#f4e5be")
const BRONZE := Color("#987237")
const FRAME := Color("#262a30")
const SEAM := Color("#373432")

static var _wing_meshes: Array[ArrayMesh] = []
static var _sail_material: StandardMaterial3D
static var _strut_mesh: CylinderMesh
static var _strut_material: StandardMaterial3D

var _sail_frame := Node3D.new()
var _wings: Array[MeshInstance3D] = []
var _struts: Array[MeshInstance3D] = []
var _deployment := 0.0


func _ready() -> void:
	hide()
	_prepare_assets()
	add_child(_sail_frame)
	for mesh in _wing_meshes:
		var wing := _mesh(mesh, _sail_material)
		_sail_frame.add_child(wing)
		_wings.append(wing)
	for index in 3:
		var strut := _mesh(_strut_mesh, _strut_material)
		add_child(strut)
		_struts.append(strut)
	_update_pose(0.0)


func update_glider(deployed: bool, dt: float) -> void:
	if not is_node_ready():
		return
	var target := 1.0 if deployed else 0.0
	var next := move_toward(_deployment, target, maxf(dt, 0.0) * (5.6 if deployed else 4.2))
	if is_equal_approx(next, _deployment):
		return
	_deployment = next
	visible = _deployment > 0.0
	if visible:
		_update_pose(smoothstep(0.0, 1.0, _deployment))


func _update_pose(amount: float) -> void:
	_sail_frame.position = FOLDED.lerp(OPEN, amount)
	_sail_frame.rotation.x = lerpf(-0.03, -0.23, amount)
	_beam(_struts[0], MOUNT, _sail_frame.position, 0.071)
	for index in _wings.size():
		var side := -1.0 if index == 0 else 1.0
		var wing := _wings[index]
		wing.position.x = side * WING_ROOT
		wing.rotation.z = side * lerpf(1.41, 0.07, amount)
		wing.rotation.y = side * lerpf(-0.75, 0.0, amount)
		wing.scale.x = lerpf(0.35, 1.0, amount)
		var attach := Vector3(STRUT_PICKUP.x * side, STRUT_PICKUP.y, STRUT_PICKUP.z)
		var pickup := _sail_frame.transform * (wing.transform * attach)
		_beam(_struts[index + 1], MOUNT + Vector3(side * 0.35, -0.13, 0.02), pickup, 0.033)


static func _beam(strut: MeshInstance3D, start: Vector3, end: Vector3, width: float) -> void:
	var axis := end - start
	strut.position = start.lerp(end, 0.5)
	strut.quaternion = Quaternion(Vector3.UP, axis.normalized())
	strut.scale = Vector3(width, axis.length(), width)


static func _mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _prepare_assets() -> void:
	if not _wing_meshes.is_empty():
		return
	_sail_material = StandardMaterial3D.new()
	_sail_material.vertex_color_use_as_albedo = true
	_sail_material.vertex_color_is_srgb = true
	_sail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sail_material.roughness = 0.81
	_strut_material = StandardMaterial3D.new()
	_strut_material.albedo_color = FRAME
	_strut_material.metallic = 0.62
	_strut_material.roughness = 0.37
	_strut_mesh = CylinderMesh.new()
	_strut_mesh.top_radius = 0.5
	_strut_mesh.bottom_radius = 0.5
	_strut_mesh.height = 1.0
	_strut_mesh.radial_segments = 6
	_strut_mesh.rings = 1
	for side: float in [-1.0, 1.0]:
		_wing_meshes.append(_build_wing(side))


static func _build_wing(side: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each spar station lists span, front, rear, and camber.
	var stations := [
		Vector4(-WING_ROOT, 0.81, -0.69, 0.08),
		Vector4(0.54, 0.73, -0.67, 0.08),
		Vector4(1.13, 0.53, -0.64, 0.065),
		Vector4(1.25, 0.45, -0.63, 0.06),
		Vector4(1.93, 0.13, -0.65, 0.045),
		Vector4(2.07, 0.04, -0.61, 0.034),
		Vector4(2.42, -0.29, -0.50, 0.02),
		Vector4(2.49, -0.40, -0.44, 0.008),
	]
	var color_sections := [SAIL, SAIL, SEAM, PALE, BRONZE, SAIL, FRAME]
	var chord := [0.0, 0.045, 0.48, 0.91, 1.0]
	for span in range(stations.size() - 1):
		for segment in range(chord.size() - 1):
			var color: Color = color_sections[span]
			if segment == 0 or segment == 3:
				color = color.darkened(0.35)
			elif segment == 2:
				color = color.darkened(0.09)
			var a := _sail_point(stations[span], chord[segment], side)
			var b := _sail_point(stations[span + 1], chord[segment], side)
			var c := _sail_point(stations[span + 1], chord[segment + 1], side)
			var d := _sail_point(stations[span], chord[segment + 1], side)
			_sail_triangle(surface, a, b, c, color, side)
			_sail_triangle(surface, a, c, d, color, side)
	surface.index()
	surface.generate_normals()
	return surface.commit()


static func _sail_point(station: Vector4, chord: float, side: float) -> Vector3:
	return Vector3(station.x * side, sin(chord * PI) * station.w, lerpf(station.y, station.z, chord))


static func _sail_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, side: float) -> void:
	for point in [a, c, b] if side > 0.0 else [a, b, c]:
		surface.set_color(color)
		surface.add_vertex(point)
