extends RefCounted
## Original item props shared by the driver's hand and the item field.

const Role = preload("res://racing/item_catalog.gd").Role
const BRASS := Color("#dc9e48")
const IVORY := Color("#fff0c5")
const DARK := Color("#252632")
static var _materials: Dictionary[Color, StandardMaterial3D] = {}
static var _sphere: SphereMesh


static func mount(parent: Node3D, role: int, at: Vector3 = Vector3.ZERO, size := 1.0, projectile := false) -> Node3D:
	var model := Node3D.new()
	model.name = "ItemModel"
	model.position = at
	model.scale = Vector3.ONE * size
	parent.add_child(model)
	match role:
		Role.BOOST, Role.BOOST_RELAY:
			_mushroom(model, role == Role.BOOST_RELAY)
		Role.TRAP:
			_peel(model)
		Role.RICOCHET, Role.SEEKER, Role.LEADER_SEEKER:
			_shell(model, role)
		Role.BLAST:
			_ball(model, Vector3.ZERO, Vector3.ONE * 0.78, DARK)
			_ball(model, Vector3(0, 0.36, 0), Vector3(0.34, 0.19, 0.32), BRASS)
			_beam(model, Vector3(0, 0.38, 0), Vector3(0.12, 0.58, 0), 0.055, IVORY)
			_ball(model, Vector3(0.12, 0.58, 0), Vector3.ONE * 0.14, Color("#ff8542"))
		Role.RAPID_FIRE:
			if projectile:
				_ball(model, Vector3.ZERO, Vector3(0.53, 0.53, 0.73), Color("#ff6b32"))
				_ball(model, Vector3(0, 0, 0.24), Vector3(0.35, 0.35, 0.42), Color("#ffdc64"))
				for side: float in [-1.0, 1.0]:
					_beam(model, Vector3(side * 0.08, 0, -0.49), Vector3(side * 0.16, 0, -0.17), 0.09, Color("#ea4831"))
			else:
				for i in 5:
					var petal := Vector3(0, 0.29, 0).rotated(Vector3.BACK, TAU * i / 5.0)
					_ball(model, petal, Vector3(0.29, 0.31, 0.21), Color("#ec7142"))
				_ball(model, Vector3(0, 0, 0.075), Vector3(0.38, 0.38, 0.23), Color("#ffc551"))
		Role.RETURN_THROW:
			for side: float in [-1.0, 1.0]:
				_beam(model, Vector3.ZERO, Vector3(side * 0.45, 0, -0.31), 0.13, Color("#8259c2"))
				_beam(model, Vector3(side * 0.34, 0, -0.24), Vector3(side * 0.47, 0, -0.34), 0.12, IVORY)
			_ball(model, Vector3.ZERO, Vector3(0.35, 0.17, 0.32), BRASS)
		Role.SWEEP:
			_cylinder(model, Vector3(0, 0, -0.10), 0.17, 0.21, 0.46, Color("#cd4943")).rotation.x = PI * 0.5
			_cylinder(model, Vector3(0, 0, 0.20), 0.34, 0.13, 0.31, BRASS).rotation.x = PI * 0.5
			_ball(model, Vector3(0, 0, 0.36), Vector3(0.45, 0.45, 0.055), DARK)
			_ball(model, Vector3(0, 0, 0.39), Vector3(0.13, 0.13, 0.05), IVORY)
		Role.TOKEN:
			_medal(model, BRASS, IVORY)
		Role.IMMUNITY:
			_star(model, BRASS)
		Role.GLOBAL_SLOW:
			var amber := Color("#f8c64f")
			_beam(model, Vector3(0.18, 0.46, 0), Vector3(-0.23, -0.04, 0), 0.12, amber)
			_beam(model, Vector3(-0.23, -0.04, 0), Vector3(0.20, 0.04, 0), 0.10, amber)
			_beam(model, Vector3(0.20, 0.04, 0), Vector3(-0.12, -0.45, 0), 0.11, amber)
		Role.OBSCURE, Role.STEAL:
			_cloud(model, role == Role.STEAL)
		Role.BITE:
			var green := Color("#62aa74")
			_beam(model, Vector3(0, -0.42, 0), Vector3(0, 0.05, 0), 0.10, green)
			_ball(model, Vector3(0, -0.27, 0), Vector3(0.68, 0.16, 0.26), green)
			for side: float in [-1.0, 1.0]:
				_ball(model, Vector3(0, 0.22 + side * 0.14, 0), Vector3(0.64, 0.26, 0.59), Color("#c55364"))
				_ball(model, Vector3(0, 0.22 + side * 0.064, 0.22), Vector3(0.50, 0.09, 0.18), IVORY)
		Role.AUTOPILOT:
			_ball(model, Vector3.ZERO, Vector3(0.54, 0.51, 1.02), Color("#35435a"))
			_ball(model, Vector3(0, 0, -0.42), Vector3(0.42, 0.36, 0.18), BRASS)
			_ball(model, Vector3(0, 0.084, 0.23), Vector3(0.34, 0.39, 0.33), Color("#71c8da"))
			for side: float in [-1.0, 1.0]:
				_beam(model, Vector3(side * 0.16, 0, -0.17), Vector3(side * 0.37, 0, -0.40), 0.085, BRASS)
		Role.HOP:
			var mint := Color("#a6dfcd")
			_beam(model, Vector3(-0.22, -0.42, 0), Vector3(0.21, 0.37, 0), 0.036, IVORY)
			_ball(model, Vector3(0.07, 0.09, -0.01), Vector3(0.34, 0.72, 0.11), mint).rotation.z = -0.50
			for i in 4:
				var center := Vector3(-0.11 + i * 0.08, -0.17 + i * 0.14, 0.042)
				_beam(model, center, center + Vector3(0.17 - i * 0.024, 0.13, 0), 0.015, IVORY)
		Role.KIT:
			_medal(model, Color("#675a97"), BRASS)
			for i in 8:
				var angle := TAU * i / 8.0
				_ball(model, Vector3(cos(angle) * 0.28, sin(angle) * 0.28, 0.10), Vector3.ONE * 0.12,
					Color.from_hsv(float(i) / 8.0, 0.58, 0.97))
		Role.GRIP:
			_cylinder(model, Vector3.ZERO, 0.40, 0.40, 0.25, DARK).rotation.x = PI * 0.5
			_cylinder(model, Vector3(0, 0, 0.13), 0.26, 0.26, 0.06, Color("#52828f")).rotation.x = PI * 0.5
			_ball(model, Vector3(0, 0, 0.16), Vector3(0.18, 0.18, 0.06), IVORY)
		Role.SLIPSTREAM:
			for offset: float in [-0.22, 0.0, 0.22]:
				var tail := Vector3(-0.40, offset - 0.08, 0)
				var tip := Vector3(0.38, offset + 0.08, 0)
				_beam(model, tail, tip - Vector3.RIGHT * 0.08, 0.045, Color("#5ca9d4"))
				_beam(model, tip, tip - Vector3(0.21, 0.13, 0), 0.050, Color("#a5ede4"))
				_beam(model, tip, tip - Vector3(0.23, -0.04, 0), 0.050, Color("#a5ede4"))
	return model


static func _mushroom(model: Node3D, golden: bool) -> void:
	var cap := BRASS if golden else Color("#ec6654")
	var vent := DARK if golden else IVORY
	_ball(model, Vector3(0, -0.17, 0), Vector3(0.44, 0.47, 0.43), IVORY)
	_ball(model, Vector3(0, 0.13, 0), Vector3(0.92, 0.57, 0.83), cap)
	for angle: float in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var badge := _ball(model, Vector3(0, 0.20, 0.385).rotated(Vector3.UP, angle), Vector3(0.21, 0.12, 0.045), vent)
		badge.rotation.y = angle


static func _shell(model: Node3D, role: int) -> void:
	var colors := [Color("#4ca478"), Color("#d65648"), Color("#427eca")]
	var tint: Color = colors[role - Role.RICOCHET]
	_ball(model, Vector3(0, -0.10, 0), Vector3(1.0, 0.21, 0.92), BRASS)
	_ball(model, Vector3(0, 0.05, 0), Vector3(0.93, 0.43, 0.86), tint.darkened(0.38))
	_ball(model, Vector3(0, 0.22, 0), Vector3(0.45, 0.22, 0.43), tint.lightened(0.12))
	for i in 6:
		var angle := TAU * i / 6.0
		var panel := _ball(model, Vector3(0, 0.09, 0.31).rotated(Vector3.UP, angle), Vector3(0.33, 0.31, 0.25), tint)
		panel.rotation.y = angle
		if role == Role.LEADER_SEEKER:
			var spike := _cylinder(model, Vector3(0, 0.29, 0.33).rotated(Vector3.UP, angle), 0.0, 0.095, 0.25, IVORY)
			spike.rotation = Vector3(0.55, angle, 0)


static func _peel(model: Node3D) -> void:
	var yellow := Color("#f3c446")
	_ball(model, Vector3(0, -0.16, 0), Vector3(0.37, 0.36, 0.39), yellow)
	_cylinder(model, Vector3(0, 0.10, 0), 0.08, 0.15, 0.42, yellow)
	_ball(model, Vector3(0, 0.34, 0), Vector3(0.15, 0.15, 0.15), DARK)
	for i in 3:
		var angle := TAU * i / 3.0
		_beam(model, Vector3(0, -0.12, 0), Vector3(0, -0.28, 0.34).rotated(Vector3.UP, angle), 0.105, yellow)
		_beam(model, Vector3(0, -0.28, 0.31).rotated(Vector3.UP, angle),
			Vector3(0, -0.16, 0.47).rotated(Vector3.UP, angle), 0.075, IVORY)


static func _cloud(model: Node3D, ghost: bool) -> void:
	var tint := Color("#a9d5d2") if ghost else Color("#765993")
	_ball(model, Vector3(0, 0.12, 0), Vector3(0.74, 0.60, 0.52), tint)
	if not ghost:
		_ball(model, Vector3(0, 0.11, 0.23), Vector3(0.49, 0.18, 0.13), DARK)
		_beam(model, Vector3(-0.17, 0.13, 0.30), Vector3(0.17, 0.13, 0.30), 0.022, Color("#79d7d3"))
		for i in 4:
			var x := (i - 1.5) * 0.16
			_beam(model, Vector3(x, -0.08, 0), Vector3(x * 1.65, -0.34, 0.03), 0.047, tint)
		return
	for side: float in [-1.0, 1.0]:
		_ball(model, Vector3(side * 0.14, 0.16, 0.23), Vector3(0.12, 0.13, 0.06), DARK)
		_ball(model, Vector3(side * 0.29, -0.08, -0.03), Vector3(0.27, 0.30, 0.31), tint.darkened(0.13))
	_ball(model, Vector3(0, -0.20, 0), Vector3(0.36, 0.32, 0.34), tint)


static func _medal(model: Node3D, base: Color, center: Color) -> void:
	_cylinder(model, Vector3.ZERO, 0.40, 0.40, 0.14, base).rotation.x = PI * 0.5
	for side: float in [-1.0, 1.0]:
		_ball(model, Vector3(0, 0, side * 0.07), Vector3(0.25, 0.44, 0.06), center)


static func _star(model: Node3D, tint: Color) -> void:
	_ball(model, Vector3.ZERO, Vector3(0.49, 0.49, 0.24), tint)
	for i in 5:
		var angle := TAU * i / 5.0
		var tip := _cylinder(model, Vector3(0, 0.28, 0).rotated(Vector3.BACK, angle), 0.018, 0.15, 0.40, tint)
		tip.rotation.z = angle
	_ball(model, Vector3(0, 0, 0.11), Vector3(0.23, 0.23, 0.05), IVORY)


static func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radial_segments = 12
		_sphere.rings = 6
	var part := _part(parent, at, _sphere, color)
	part.scale = size
	return part


static func _beam(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	var beam := _cylinder(parent, from.lerp(to, 0.5), radius, radius, from.distance_to(to), color)
	var direction := from.direction_to(to)
	var axis := Vector3.UP.cross(direction)
	if axis.length_squared() > 0.000001:
		beam.basis = Basis(axis.normalized(), Vector3.UP.angle_to(direction))


static func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return _part(parent, at, mesh, color)


static func _part(parent: Node3D, at: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.metallic = 0.62 if color == BRASS else 0.13
		material.roughness = 0.32 if color == BRASS else 0.44
		_materials[color] = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = _materials[color]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
