extends Node3D
## Full-size racing rocket with a machined nose, team-color fairing, and a twin-color exhaust.

var _exhaust: Node3D
var _age := 0.0


func _init(paint: Color) -> void:
	var casing := _material(Color("#172b38"), 0.52, 0.30)
	var copper := _material(Color("#e2ac69"), 0.68, 0.27)
	var team := _material(paint, 0.30, 0.27)
	var core := _material(Color("#aefbff"), 0.0, 0.30, 2.4)
	var plume := _material(Color("#42afd2"), 0.0, 0.35, 1.1)
	var body := CapsuleMesh.new()
	body.radius = 0.74
	body.height = 3.5
	body.radial_segments = 24
	body.rings = 8
	var hull := _part(self, body, casing, Vector3(0, 0.88, 0.25))
	hull.rotation.x = PI * 0.5
	_cylinder(self, copper, Vector3(0, 0.88, 1.24), 0.70, 0.74, 0.13)
	_cylinder(self, team, Vector3(0, 0.88, -0.58), 0.76, 0.76, 0.34)
	_cylinder(self, copper, Vector3(0, 0.88, -1.12), 0.64, 0.54, 0.38)
	_cylinder(self, casing, Vector3(0, 0.88, -1.35), 0.47, 0.48, 0.15)
	_cylinder(self, core, Vector3(0, 0.88, -1.44), 0.33, 0.34, 0.09).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for index in 3:
		var rotation_about_hull := TAU * float(index) / 3.0
		var fin := PrismMesh.new()
		fin.size = Vector3(1.02, 0.55, 0.14)
		fin.left_to_right = 0.85
		var panel := _part(self, fin, team,
			Vector3(0, 0.78, 0).rotated(Vector3.BACK, rotation_about_hull) + Vector3(0, 0.88, -0.83))
		panel.basis = Basis(Vector3.BACK, rotation_about_hull) * Basis(Vector3.UP, PI * 0.5)
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.07, 0.10, 0.72)
		var dash := _part(self, lamp, core,
			Vector3(0, 0.733, 0).rotated(Vector3.BACK, rotation_about_hull + 0.52) + Vector3(0, 0.88, 0.25))
		dash.rotate_z(rotation_about_hull + 0.52)
		dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exhaust = Node3D.new()
	_exhaust.position = Vector3(0, 0.88, -1.47)
	add_child(_exhaust)
	_cylinder(_exhaust, plume, Vector3(0, 0, -0.83), 0.37, 0.012, 1.67).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cylinder(_exhaust, core, Vector3(0, 0, -0.53), 0.25, 0.015, 1.08).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func animate(dt: float, lean: float) -> void:
	_age += dt
	position.y = 0.34 + 0.047 * sin(_age * 12.0)
	rotation.z = lerpf(rotation.z, lean, 1.0 - exp(-13.0 * dt))
	var flicker := 0.94 + sin(_age * 81.0) * 0.11 + sin(_age * 37.0) * 0.08
	_exhaust.scale = Vector3(1.05 - flicker * 0.08, 1.05 - flicker * 0.08, flicker)


static func _material(tint: Color, metal: float, roughness: float, emission := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = metal
	material.roughness = roughness
	material.emission_enabled = emission > 0.0
	material.emission = tint
	material.emission_energy_multiplier = emission
	return material


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


static func _cylinder(parent: Node3D, material: Material, at: Vector3, front: float,
		rear: float, length: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = front
	mesh.bottom_radius = rear
	mesh.height = length
	mesh.radial_segments = 24
	mesh.rings = 0
	var part := _part(parent, mesh, material, at)
	part.rotation.x = PI * 0.5
	return part
