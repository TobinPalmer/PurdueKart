extends Node3D
## A visible service vehicle crosses a marked section on a fixed race-clock cycle.
## The host resolves hits. Guests derive the same pose from the replicated clock.

const CROSSING_PERIOD := 7.2
const BODY_COLORS := [Color("#a85829"), Color("#c7bc86"), Color("#447188"),
	Color("#ba6029"), Color("#716bb2")]

var _cart: Node3D
var _sign: Label3D
var _left: Vector3
var _right: Vector3
var _heading := 0.0
var _phase := 0.0


func clear() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()
	_cart = null
	_sign = null


func build(kart: Node3D, sample: int, course: int) -> void:
	clear()
	var at: float = kart._device_distance(sample)
	var origin: Vector3 = kart.sample_route(at)
	var tangent: float = kart._route_heading(at)
	var side := Vector3(cos(tangent), 0.0, -sin(tangent))
	var forward := Vector3(sin(tangent), 0.0, cos(tangent))
	var range_limit: float = kart._corridor_radius(at) * 0.83
	_left = origin - side * range_limit + Vector3.UP * (0.06 + kart._bank_height(at, -side * range_limit))
	_right = origin + side * range_limit + Vector3.UP * (0.06 + kart._bank_height(at, side * range_limit))
	_heading = tangent + PI * 0.5
	_phase = 0.6 + float(course) * 0.85
	_cart = Node3D.new()
	add_child(_cart)
	var enamel := _material(BODY_COLORS[course])
	var frame := _material(Color("#252a2d"))
	var lens := _material(Color("#ffcd6a"), 1.0)
	_box(_cart, Vector3(0, 0.35, 0), Vector3(1.38, 0.47, 1.54), enamel)
	_box(_cart, Vector3(0, 0.78, -0.24), Vector3(1.08, 0.46, 0.83), frame)
	_box(_cart, Vector3(0, 0.85, -0.24), Vector3(1.14, 0.15, 0.90), enamel)
	_box(_cart, Vector3(0, 1.04, -0.22), Vector3(0.31, 0.17, 0.25), lens)
	for wheel_x: float in [-0.63, 0.63]:
		for wheel_z: float in [-0.47, 0.47]:
			var wheel := CylinderMesh.new()
			wheel.height = 0.25
			wheel.top_radius = 0.20
			wheel.bottom_radius = 0.20
			wheel.radial_segments = 10
			var tire := MeshInstance3D.new()
			tire.mesh = wheel
			tire.material_override = frame
			_cart.add_child(tire)
			tire.position = Vector3(wheel_x, 0.22, wheel_z)
			tire.rotation.z = PI * 0.5
	var approach: Vector3 = kart.sample_route(at - 12.0)
	var verge := approach + side * (range_limit + 3.4)
	_box(self, verge + Vector3.UP * 1.2, Vector3(0.14, 2.4, 0.14), frame)
	_sign = Label3D.new()
	_sign.text = "SERVICE CROSSING"
	_sign.modulate = Color("#ffe8a9")
	_sign.outline_size = 9
	_sign.font_size = 48
	_sign.pixel_size = 0.009
	_sign.position = verge + Vector3.UP * 2.25
	add_child(_sign)
	_sign.look_at(_sign.global_position - forward, Vector3.UP, true)
	animate(0.0)


func animate(race_time: float) -> void:
	if not is_instance_valid(_cart):
		return
	var angle := TAU * race_time / CROSSING_PERIOD + _phase
	_cart.position = _left.lerp(_right, 0.5 - 0.5 * cos(angle))
	_cart.rotation.y = _heading if sin(angle) >= 0.0 else _heading + PI
	_sign.modulate.a = 0.75 + 0.25 * cos(angle * 4.0)


func advance(race_time: float, karts: Array, previous: PackedVector3Array) -> void:
	animate(race_time)
	if not is_instance_valid(_cart):
		return
	var at := _cart.position
	for i in mini(karts.size(), previous.size()):
		var kart = karts[i]
		if kart.finished or kart._airborne() or kart.speed < 3.0:
			continue
		var nearest := Geometry3D.get_closest_point_to_segment(at, previous[i], kart.position)
		if nearest.distance_squared_to(at) < 1.40 * 1.40:
			kart.receive_item_hit(0.45, 0.55)


func _material(color: Color, glow := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.metallic = 0.35
	result.roughness = 0.44
	if glow > 0.0:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = glow
	return result


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	node.position = at
