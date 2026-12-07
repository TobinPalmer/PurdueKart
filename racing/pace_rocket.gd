extends Node3D
## Full-size racing rocket with a machined nose, team-color fairing, and a white-hot exhaust flame that leaves a
## trail of smoke puffs.

const ItemFinish := preload("res://racing/item_finish.gd")
const FLAME_SHADER := preload("res://racing/rocket_flame.gdshader")
const SMOKE_SHADER := preload("res://racing/rocket_smoke.gdshader")
## The flame runs this far back from the nozzle and stretches and shrinks by up to 15 %, about 20 times a second.
const FLAME_LENGTH := 2.5
const FLAME_FLICKER := 0.15
const FLICKER_RATE := 20.0
## About thirteen smoke puffs a second, each living long enough to overlap the next, so they read as one trail.
## Each grows from SMOKE_START to SMOKE_END metres across over its life and is at most SMOKE_ALPHA opaque.
const SMOKE_AMOUNT := 12
const SMOKE_LIFETIME := 0.9
const SMOKE_START := 0.4
const SMOKE_END := 1.4
const SMOKE_ALPHA := 0.35
## Puffs closer to the camera than this many metres thin out, so the trail coming back under the chase camera
## stays a haze instead of greying the bottom of the view.
const SMOKE_NEAR_FADE := 3.5

static var _flame_quad: QuadMesh
static var _flame_materials: Dictionary = {}
static var _smoke_quad: QuadMesh

var _exhaust: Node3D
var _smoke: CPUParticles3D
var _age := 0.0


func _init(paint: Color) -> void:
	var casing := _material(Color("#172b38"), 0.52, 0.30)
	# A cool rim keeps the dark casing's outline against the road and the sky.
	casing.set_shader_parameter(&"rim_light", 1.1)
	var copper := _material(Color("#e2ac69"), 0.68, 0.27)
	var team := _material(paint, 0.30, 0.27)
	var lamp := _material(Color("#aefbff"), 0.0, 0.30, 2.4)
	var nozzle := _material(Color("#fff0c8"), 0.0, 0.30, 2.2)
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
	_cylinder(self, nozzle, Vector3(0, 0.88, -1.44), 0.33, 0.34, 0.09).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for index in 3:
		var rotation_about_hull := TAU * float(index) / 3.0
		var fin := PrismMesh.new()
		fin.size = Vector3(1.02, 0.55, 0.14)
		fin.left_to_right = 0.85
		var panel := _part(self, fin, team,
			Vector3(0, 0.78, 0).rotated(Vector3.BACK, rotation_about_hull) + Vector3(0, 0.88, -0.83))
		panel.basis = Basis(Vector3.BACK, rotation_about_hull) * Basis(Vector3.UP, PI * 0.5)
		var strip := BoxMesh.new()
		strip.size = Vector3(0.07, 0.10, 0.72)
		var dash := _part(self, strip, lamp,
			Vector3(0, 0.733, 0).rotated(Vector3.BACK, rotation_about_hull + 0.52) + Vector3(0, 0.88, 0.25))
		dash.rotate_z(rotation_about_hull + 0.52)
		dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The flame stretches and shrinks with the exhaust's flicker: a long tongue, a short white-hot core inside it,
	# and a glow around the nozzle that carries the flame when the camera looks straight down it.
	_exhaust = Node3D.new()
	_exhaust.position = Vector3(0, 0.88, -1.47)
	add_child(_exhaust)
	_flame(_exhaust, false, Vector3(0.42, 1.0, FLAME_LENGTH), 0.0, 2.0)
	_flame(_exhaust, false, Vector3(0.24, 1.0, FLAME_LENGTH * 0.5), 3.7, 1.2)
	_flame(_exhaust, true, Vector3.ONE * 0.62, 0.0, 1.4)
	_smoke = _smoke_trail()
	_smoke.position = Vector3(0, 0.88, -1.47 - FLAME_LENGTH * 0.6)
	add_child(_smoke)


func animate(dt: float, lean: float) -> void:
	_age += dt
	position.y = 0.34 + 0.047 * sin(_age * 12.0)
	rotation.z = lerpf(rotation.z, lean, 1.0 - exp(-13.0 * dt))
	# Two beats a little out of step keep the flicker from looking mechanical; together they stay within 1.
	var flicker := sin(_age * TAU * FLICKER_RATE) * 0.6 + sin(_age * TAU * FLICKER_RATE * 1.55 + 1.3) * 0.4
	var swell := 1.0 + flicker * 0.04
	_exhaust.scale = Vector3(swell, swell, 1.0 + flicker * FLAME_FLICKER)


func _notification(what: int) -> void:
	# A new run starts a fresh trail, and a hidden rocket leaves no smoke.
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_instance_valid(_smoke):
		_smoke.emitting = is_visible_in_tree()
		if _smoke.emitting:
			_smoke.restart()


## One additive flame quad under the exhaust: a tongue running back from the nozzle (size.x is its half width
## and size.z its length), or the glow around the nozzle (size.x is its radius).
static func _flame(parent: Node3D, glow: bool, size: Vector3, licks: float, energy: float) -> MeshInstance3D:
	if _flame_quad == null:
		_flame_quad = QuadMesh.new()
	var key := "%s %.2f %.2f" % [glow, licks, energy]
	if not _flame_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = FLAME_SHADER
		material.set_shader_parameter(&"glow", glow)
		material.set_shader_parameter(&"seed", licks)
		material.set_shader_parameter(&"energy", energy)
		_flame_materials[key] = material
	var instance := _part(parent, _flame_quad, _flame_materials[key], Vector3.ZERO)
	instance.scale = size
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader turns the quad to the camera, so the bounds cover every way it can face.
	instance.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))
	return instance


## Grey smoke puffs stream back out of the flame, falling behind faster and faster, so the trail runs about
## 6 m behind the rocket and the chase camera sees them come back to it. The puffs ride with the rocket rather
## than staying where they were left, which at full speed would carry them past the chase camera in a tenth
## of a second. They draw with a shader of their own: a StandardMaterial3D puff drew a black disc over the
## flame for the first half second after the rocket was built.
static func _smoke_trail() -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.local_coords = true
	smoke.amount = SMOKE_AMOUNT
	smoke.lifetime = SMOKE_LIFETIME
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.15
	# Out of the nozzle, which faces the rocket's -Z tail.
	smoke.direction = Vector3(0, 0, -1)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 2.5
	smoke.initial_velocity_max = 3.5
	smoke.linear_accel_min = 6.0
	smoke.linear_accel_max = 9.0
	smoke.gravity = Vector3(0, 0.8, 0)
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, SMOKE_START / SMOKE_END))
	growth.add_point(Vector2(0.35, 0.7))
	growth.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = growth
	# The puffs take their grey from the material, so the ramp only fades them in and out.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.55, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, SMOKE_ALPHA), Color(1, 1, 1, SMOKE_ALPHA),
		Color(1, 1, 1, SMOKE_ALPHA * 0.6), Color(1, 1, 1, 0.0)])
	smoke.color_ramp = fade
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The puffs turn to the camera, so the bounds cover the whole trail whichever way it is seen from.
	smoke.custom_aabb = AABB(Vector3(-2.0, -2.0, -7.0), Vector3(4.0, 4.0, 9.0))
	if _smoke_quad == null:
		_smoke_quad = QuadMesh.new()
		_smoke_quad.size = Vector2.ONE * SMOKE_END
		var material := ShaderMaterial.new()
		material.shader = SMOKE_SHADER
		material.set_shader_parameter(&"shade", Color("#8a8a8a"))
		material.set_shader_parameter(&"far_fade", SMOKE_NEAR_FADE)
		_smoke_quad.material = material
	smoke.mesh = _smoke_quad
	return smoke


static func _material(tint: Color, metal: float, roughness: float, emission := 0.0) -> ShaderMaterial:
	return ItemFinish.make(tint, metal, roughness, tint, emission)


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
