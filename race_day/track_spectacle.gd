extends Node3D
## Trackside machinery and race-night lighting. These props do not affect contacts.

const INK := Color("#252e3b")
const GOLD := Color("#d3a456")
const WHITE := Color("#fff4d5")
const CYAN := Color("#73f5f0")
const FIREWORK_TINTS := [Color("#ffb753"), Color("#78f4df"), Color("#fca1df")]
const FIREWORK_DOTS := 32
const FIREWORK_PERIOD := 7.4

var _clock := 0.0
var _camera_head: Node3D
var _tally: MeshInstance3D
var _wings: Array[Node3D] = []
var _bursts: MultiMesh
var _launch_sites := PackedVector3Array()


func build(route: PackedVector3Array, widths: PackedFloat32Array, banks: PackedFloat32Array,
		flight: Vector2i, engineering_show: bool, race_night: bool) -> void:
	if flight.x > 1:
		var site := flight.x - 2
		_build_camera(_verge(route, widths, site, -1.0, 1.55), route[site + 3])
		if engineering_show:
			var wing_site := maxi(2, flight.x - 6)
			_build_ornithopter(_verge(route, widths, wing_site, 1.0, 3.3), route[wing_site + 2])
	if race_night:
		_build_night_lights(route, widths, banks)
		_build_fireworks(route)
	set_process(is_instance_valid(_camera_head) or _bursts != null)


func _verge(route: PackedVector3Array, widths: PackedFloat32Array, sample: int,
		side: float, clearance: float) -> Vector3:
	var tangent := route[sample - 1].direction_to(route[sample + 1])
	var lateral := Vector3(tangent.z, 0.0, -tangent.x).normalized()
	return route[sample] + lateral * side * (widths[sample] + clearance)


func _build_camera(at: Vector3, look_to: Vector3) -> void:
	var mast := Node3D.new()
	mast.name = "Race Broadcast Camera"
	add_child(mast)
	mast.position = at
	mast.look_at(to_global(Vector3(look_to.x, at.y, look_to.z)), Vector3.UP, true)
	var dark := _finish(INK)
	var trim := _finish(GOLD)
	_box(mast, Vector3(0, 0.10, 0), Vector3(1.04, 0.20, 0.85), dark)
	_box(mast, Vector3(0, 1.40, 0), Vector3(0.18, 2.75, 0.18), trim)
	_box(mast, Vector3(0, 2.55, 0), Vector3(0.33, 0.23, 0.42), dark)
	_camera_head = Node3D.new()
	mast.add_child(_camera_head)
	_camera_head.position.y = 2.78
	_camera_head.rotation.x = 0.27
	_box(_camera_head, Vector3.ZERO, Vector3(0.83, 0.52, 0.88), dark)
	_box(_camera_head, Vector3(0, 0.09, 0.45), Vector3(0.63, 0.40, 0.34), trim)
	_box(_camera_head, Vector3(0, 0.09, 0.63), Vector3(0.44, 0.24, 0.035), _finish(CYAN, 0.72))
	_tally = _box(_camera_head, Vector3(0.31, 0.18, 0.455), Vector3(0.083, 0.082, 0.045),
		_finish(Color("#ff6858"), 0.9))


func _build_ornithopter(at: Vector3, look_to: Vector3) -> void:
	var exhibit := Node3D.new()
	exhibit.name = "Boiler Works mechanical bird"
	add_child(exhibit)
	exhibit.position = at
	exhibit.look_at(to_global(Vector3(look_to.x, at.y, look_to.z)), Vector3.UP, true)
	var dark := _finish(INK)
	var trim := _finish(GOLD)
	var porcelain := _finish(WHITE)
	var lens := _finish(CYAN, 0.7)
	_box(exhibit, Vector3(0, 0.32, 0), Vector3(3.6, 0.64, 2.6), dark)
	_box(exhibit, Vector3(0, 1.75, 0), Vector3(0.44, 2.95, 0.44), trim)
	_box(exhibit, Vector3(0, 3.30, 0), Vector3(1.12, 0.98, 2.13), trim)
	_box(exhibit, Vector3(0, 3.66, 0.78), Vector3(0.74, 0.62, 0.80), porcelain)
	_box(exhibit, Vector3(0, 3.63, 1.32), Vector3(0.42, 0.22, 0.50), dark)
	_box(exhibit, Vector3(0, 3.33, -1.22), Vector3(1.08, 0.16, 0.70), porcelain)
	for side: float in [-1.0, 1.0]:
		_box(exhibit, Vector3(side * 0.38, 3.74, 1.06), Vector3(0.08, 0.19, 0.18), lens)
		var hinge := Node3D.new()
		exhibit.add_child(hinge)
		hinge.position = Vector3(side * 0.53, 3.45, 0)
		_wings.append(hinge)
		_box(hinge, Vector3(side * 0.94, 0, 0.12), Vector3(2.02, 0.20, 1.11), trim)
		for i in 4:
			var feather := _box(hinge, Vector3(side * (0.59 + i * 0.45), 0.01, -0.49 + i * 0.15),
				Vector3(0.38, 0.13, 1.29 - i * 0.18), porcelain)
			feather.rotation.y = side * -0.23


func _build_night_lights(route: PackedVector3Array, widths: PackedFloat32Array, banks: PackedFloat32Array) -> void:
	var studs := _batch(_brick(Vector3(0.15, 0.045, 0.47)), _finish(CYAN, 1.18), (route.size() - 2) * 2, false)
	var index := 0
	for sample in range(1, route.size() - 1):
		var direction := route[sample - 1].direction_to(route[sample + 1])
		var side := Vector3(direction.z, 0.0, -direction.x).normalized()
		var yaw := atan2(direction.x, direction.z)
		for edge: float in [-1.0, 1.0]:
			var offset := (widths[sample] - 0.42) * edge
			var point := route[sample] + side * offset + Vector3.UP * (0.036 + tan(banks[sample]) * offset)
			studs.set_instance_transform(index, Transform3D(Basis(Vector3.UP, yaw), point))
			index += 1


func _build_fireworks(route: PackedVector3Array) -> void:
	var forward := route[0].direction_to(route[mini(8, route.size() - 1)])
	var side := Vector3(forward.z, 0.0, -forward.x).normalized()
	for i in 3:
		_launch_sites.append(route[0] + forward * (76.0 + i * 17.0)
			+ side * (float(i % 2) * 2.0 - 1.0) * (18.0 + i * 6.0) + Vector3.UP * (25.0 + i * 5.5))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bursts = _batch(_brick(Vector3(0.14, 0.14, 0.95)), material, FIREWORK_DOTS * _launch_sites.size(), true)
	_bursts.visible_instance_count = 0


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_camera_head):
		_camera_head.rotation.y = sin(_clock * 0.63) * 0.36
		_tally.visible = fposmod(_clock, 1.21) < 0.93
	for i in _wings.size():
		_wings[i].rotation.z = (float(i) * 2.0 - 1.0) * (0.14 + sin(_clock * 2.2) * 0.33)
	if _bursts == null:
		return
	var count := 0
	for site in _launch_sites.size():
		var phase := fposmod(_clock + site * 2.13, FIREWORK_PERIOD)
		if phase >= 1.9:
			continue
		var expansion := 1.0 - exp(-phase * 1.65)
		for i in FIREWORK_DOTS:
			var y := 1.0 - (i + 0.5) * 2.0 / FIREWORK_DOTS
			var planar := sqrt(1.0 - y * y)
			var angle := i * 2.39996 + site
			var ray := Vector3(cos(angle) * planar, y, sin(angle) * planar)
			var point := _launch_sites[site] + ray * (0.3 + expansion * 7.2) - Vector3.UP * (phase * phase * 1.6)
			var stretch := Vector3.ONE * (0.55 + expansion * 0.65)
			_bursts.set_instance_transform(count, Transform3D(Basis.looking_at(ray).scaled_local(stretch), point))
			var color: Color = FIREWORK_TINTS[(site + i % 2) % FIREWORK_TINTS.size()]
			color.a = (1.0 - smoothstep(0.45, 1.9, phase)) * lerpf(0.53, 1.0, sin(i + phase * 18.0) * 0.5 + 0.5)
			_bursts.set_instance_color(count, color.srgb_to_linear())
			count += 1
	_bursts.visible_instance_count = count


func _batch(mesh: Mesh, material: Material, count: int, colors: bool) -> MultiMesh:
	mesh.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = colors
	batch.mesh = mesh
	batch.instance_count = count
	var instances := MultiMeshInstance3D.new()
	instances.multimesh = batch
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)
	return batch


func _brick(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _box(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _brick(size)
	part.material_override = material
	parent.add_child(part)
	part.position = center
	return part


func _finish(color: Color, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.58
	material.metallic = 0.25
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material
