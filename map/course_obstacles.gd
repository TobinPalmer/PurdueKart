extends Node3D
## Service crossings, the Union Run shuttle and alternating indoor boost lanes use the race clock.
## The host resolves contacts. Guests derive the same visuals from the replicated clock.

const ServiceCart := preload("res://map/service_cart.gd")
const UtilityShuttle := preload("res://map/utility_shuttle.gd")
const TRAFFIC_PERIOD := 20.0
const TRAFFIC_HITBOX := AABB(Vector3(-1.01, -0.20, -1.72), Vector3(2.02, 1.82, 3.44))
## The sign stands outside the arcade, before its south portal.
const SHUTTLE_SIGN_AHEAD := 32.0
## How far off the road's centre the shuttle drives, as a share of the half width. The other lane
## stays wide enough to pass at full speed.
const TRAFFIC_LANE := 0.73
const CROSSING_PERIOD := 7.2
## Fraction of a half cycle the cart spends pivoting at each verge.
const CROSSING_TURN := 0.09
const CROSSING_HIT_RADIUS := 1.40
const LANE_PHASE_DURATION := 3.5
const LANE_HALF_LENGTH := 2.2
const LANE_CENTER_GAP := 0.16
const LANE_CUE_RANGE := 36.0
const LANE_CUE_LOOKAHEAD := 2.2
const LANE_LIT := Color("#56f0b0")
const LANE_UNLIT := Color("#475557")
const BODY_COLORS := [Color("#a85829"), Color("#c7bc86"), Color("#447188"),
	Color("#ba6029"), Color("#716bb2")]

var _cart: Node3D
var _beacons: Array[StandardMaterial3D] = []
var _left: Vector3
var _right: Vector3
var _heading := 0.0
var _phase := 0.0
var _crossing_contacts := {}
var _traffic: Node3D
var _traffic_route: Node3D
var _traffic_palette: Array[StandardMaterial3D] = []
var _traffic_start := 0.0
var _traffic_end := 0.0
var _traffic_contacts := {}
var _lane_distance := 0.0
var _lane_origin := Vector3.ZERO
var _lane_forward := Vector3.FORWARD
var _lane_side := Vector3.RIGHT
var _lane_radius := 0.0
var _lane_glows: Array[StandardMaterial3D] = []
var _lane_awarded_laps := {}
var _active_lane := -1


func clear() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()
	_cart = null
	_beacons.clear()
	_crossing_contacts.clear()
	_traffic = null
	_traffic_route = null
	_traffic_palette.clear()
	_traffic_contacts.clear()
	_lane_glows.clear()
	_lane_awarded_laps.clear()
	_active_lane = -1


func build(kart: Node3D, sample: int, course: int, dynamic_sample := -1,
		traffic_span := Vector2i(-1, -1)) -> void:
	clear()
	if sample >= 0:
		_build_crossing(kart, sample, course)
	if dynamic_sample >= 0:
		_build_lanes(kart, dynamic_sample)
	if traffic_span.x >= 0:
		_build_traffic(kart, traffic_span)
	animate(0.0)


func _build_crossing(kart: Node3D, sample: int, course: int) -> void:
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
	var palette := ServiceCart.materials(BODY_COLORS[posmod(course, BODY_COLORS.size())])
	_beacons.append(palette[ServiceCart.Slot.BEACON_A])
	_beacons.append(palette[ServiceCart.Slot.BEACON_B])
	_cart = Node3D.new()
	add_child(_cart)
	var model := MeshInstance3D.new()
	model.name = "Utility cart"
	model.mesh = ServiceCart.cart_mesh()
	ServiceCart.dress(model, palette)
	_cart.add_child(model)
	# The pictogram sign stands on the approach verge and faces oncoming karts.
	var approach: Vector3 = kart.sample_route(at - 12.0)
	var warning := MeshInstance3D.new()
	warning.name = "Crossing sign"
	warning.mesh = ServiceCart.sign_mesh()
	ServiceCart.dress(warning, palette)
	add_child(warning)
	warning.transform = Transform3D(Basis(-side, Vector3.UP, -forward),
		approach + side * (range_limit + 3.4))


func _build_lanes(kart: Node3D, sample: int) -> void:
	_lane_distance = kart._device_distance(sample)
	_lane_origin = kart.sample_route(_lane_distance)
	var heading: float = kart._route_heading(_lane_distance)
	_lane_forward = Vector3(sin(heading), 0.0, cos(heading))
	_lane_side = Vector3(cos(heading), 0.0, -sin(heading))
	_lane_radius = kart._corridor_radius(_lane_distance)
	var chassis := _material(Color("#233033"))
	for lane in range(2):
		var left := -_lane_radius if lane == 0 else LANE_CENTER_GAP
		var right := -LANE_CENTER_GAP if lane == 0 else _lane_radius
		var base := SurfaceTool.new()
		base.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lane_quad(base, kart, Vector2(left, -LANE_HALF_LENGTH), Vector2(right, -LANE_HALF_LENGTH),
			Vector2(right, LANE_HALF_LENGTH), Vector2(left, LANE_HALF_LENGTH), 0.045)
		_attach_pad_mesh(base, chassis)
		var markings := SurfaceTool.new()
		markings.begin(Mesh.PRIMITIVE_TRIANGLES)
		var center := (left + right) * 0.5
		var span := (right - left) * 0.40
		for row: float in [-7.7, -5.2, -1.55, -0.40, 0.75]:
			var rear := Vector2(center, row + 0.53)
			var tip := Vector2(center, row + 0.81)
			_lane_quad(markings, kart, Vector2(center - span, row), rear, tip,
				Vector2(center - span, row + 0.28), 0.052)
			_lane_quad(markings, kart, rear, Vector2(center + span, row),
				Vector2(center + span, row + 0.28), tip, 0.052)
		var glow := _material(LANE_LIT, 1.35)
		_lane_glows.append(glow)
		_attach_pad_mesh(markings, glow)


## The shuttle works back and forth along the left lane between two route samples.
func _build_traffic(kart: Node3D, span: Vector2i) -> void:
	_traffic_route = kart
	_traffic_start = kart._device_distance(span.x)
	_traffic_end = kart._device_distance(span.y)
	_traffic_palette = UtilityShuttle.materials()
	_traffic = Node3D.new()
	_traffic.name = "Union utility shuttle"
	add_child(_traffic)
	var model := MeshInstance3D.new()
	model.mesh = UtilityShuttle.mesh()
	ServiceCart.dress(model, _traffic_palette)
	_traffic.add_child(model)
	# The sign stands on the approach verge, on the shuttle's side, and faces oncoming karts.
	var approach := _traffic_start - SHUTTLE_SIGN_AHEAD
	var heading: float = kart._route_heading(approach)
	var side := Vector3(cos(heading), 0.0, -sin(heading))
	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var warning := MeshInstance3D.new()
	warning.name = "Shuttle sign"
	warning.mesh = ServiceCart.sign_mesh()
	ServiceCart.dress(warning, _traffic_palette)
	add_child(warning)
	warning.transform = Transform3D(Basis(-side, Vector3.UP, -forward),
		kart.sample_route(approach) + side * (kart._corridor_radius(approach) + 2.6))


## The lap distances the shuttle works between, or -1 without one. It keeps to the left lane.
func closed_lane() -> Vector2:
	return Vector2(_traffic_start, _traffic_end) if is_instance_valid(_traffic) else Vector2(-1.0, -1.0)


func _animate_traffic(race_time: float) -> void:
	var angle := TAU * fposmod(race_time, TRAFFIC_PERIOD) / TRAFFIC_PERIOD
	var distance := lerpf(_traffic_start, _traffic_end, 0.5 - 0.5 * cos(angle))
	var heading: float = _traffic_route._route_heading(distance)
	var lateral: Vector3 = Vector3(cos(heading), 0.0, -sin(heading)) \
		* (TRAFFIC_LANE * float(_traffic_route._corridor_radius(distance)))
	_traffic.position = _traffic_route.sample_route(distance) + lateral \
		+ Vector3.UP * (0.025 + _traffic_route._bank_height(distance, lateral))
	_traffic.rotation.y = heading
	UtilityShuttle.point(_traffic_palette, angle < PI)


func _lane_quad(surface: SurfaceTool, kart: Node3D, a: Vector2, b: Vector2,
		c: Vector2, d: Vector2, height: float) -> void:
	for corner: Vector2 in [a, b, c, a, c, d]:
		var distance := _lane_distance + corner.y
		var heading: float = kart._route_heading(distance)
		var lateral := Vector3(cos(heading), 0.0, -sin(heading)) * corner.x
		var center: Vector3 = kart.sample_route(distance)
		var bank: float = kart._bank_height(distance, lateral)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(center + lateral + Vector3.UP * (height + bank))


func _attach_pad_mesh(surface: SurfaceTool, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func animate(race_time: float) -> void:
	if is_instance_valid(_cart):
		var angle := TAU * race_time / CROSSING_PERIOD + _phase
		_cart.position = _left.lerp(_right, 0.5 - 0.5 * cos(angle))
		_cart.rotation.y = wrapf(_heading + _turn(angle), -PI, PI)
		ServiceCart.flash(_beacons, angle)
	if is_instance_valid(_traffic):
		_animate_traffic(race_time)
	if _lane_glows.is_empty():
		return
	var lane := _lane_at(race_time)
	if lane == _active_lane:
		return
	_active_lane = lane
	for i in _lane_glows.size():
		_lane_glows[i].albedo_color = LANE_LIT if i == _active_lane else LANE_UNLIT
		_lane_glows[i].emission_enabled = i == _active_lane


## Faces the cart along its travel and pivots it on the spot at each verge.
func _turn(angle: float) -> float:
	var half_turns := angle / PI
	var verge := roundf(half_turns)
	return PI * (verge - 1.0 + smoothstep(-CROSSING_TURN, CROSSING_TURN, half_turns - verge))


func _lane_at(race_time: float) -> int:
	return posmod(floori(race_time / LANE_PHASE_DURATION), 2)


## The arrow previews the lane at the driver's estimated arrival, in simulation time.
func upcoming_lane(kart: Node3D, race_time: float) -> Vector2i:
	if _lane_glows.is_empty() or kart.finished or kart.speed < 7.0:
		return Vector2i(-1, 0)
	var length: float = kart.get_route_length()
	# The boost can trigger as soon as the kart enters the lit surface.
	var distance := fposmod(_lane_distance - kart.progress, length) - LANE_HALF_LENGTH
	if distance <= 0.0 or distance > LANE_CUE_RANGE or kart.progress + distance >= length * kart.RACE_LAPS:
		return Vector2i(-1, 0)
	var travel_time: float = distance / kart.speed
	if travel_time > LANE_CUE_LOOKAHEAD:
		return Vector2i(-1, 0)
	return Vector2i(_lane_at(race_time + travel_time), ceili(distance))


func advance(race_time: float, karts: Array, previous: PackedVector3Array) -> void:
	var has_cart := is_instance_valid(_cart)
	var previous_cart := _cart.position if has_cart else Vector3.ZERO
	var has_traffic := is_instance_valid(_traffic)
	var previous_traffic := _traffic.global_transform.affine_inverse() if has_traffic else Transform3D.IDENTITY
	animate(race_time)
	if not has_cart and not has_traffic and _active_lane < 0:
		return
	var contacts := {}
	var traffic_contacts := {}
	var current_traffic := _traffic.global_transform.affine_inverse() if has_traffic else Transform3D.IDENTITY
	var hit_radius_squared := CROSSING_HIT_RADIUS * CROSSING_HIT_RADIUS
	for i in mini(karts.size(), previous.size()):
		var kart = karts[i]
		if kart.finished or kart._airborne():
			continue
		if has_cart:
			# Check both objects at the same point in their movement.
			var from := previous[i] - previous_cart
			var to: Vector3 = kart.position - _cart.position
			var kart_id: int = kart.get_instance_id()
			var touching := to.length_squared() < hit_radius_squared
			if touching:
				contacts[kart_id] = true
			if not _crossing_contacts.has(kart_id) or from.length_squared() >= hit_radius_squared:
				var nearest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to)
				if nearest.length_squared() < hit_radius_squared:
					kart.receive_obstacle_hit(0.72)
		if _active_lane >= 0 and kart.speed >= 3.0:
			_award_lane(kart, previous[i])
		if has_traffic:
			_shuttle_contact(kart, previous_traffic * previous[i], current_traffic * kart.position, traffic_contacts)
	_crossing_contacts = contacts
	_traffic_contacts = traffic_contacts


## from and to are the kart's positions in the shuttle's frame. A kart is hit as it meets the
## shuttle, and not again until they part.
func _shuttle_contact(kart: Node3D, from: Vector3, to: Vector3, touching: Dictionary) -> void:
	var id := kart.get_instance_id()
	if TRAFFIC_HITBOX.has_point(to):
		touching[id] = true
	var was_inside := TRAFFIC_HITBOX.has_point(from)
	if was_inside and _traffic_contacts.has(id):
		return
	if was_inside or TRAFFIC_HITBOX.intersects_segment(from, to) != null:
		kart.receive_obstacle_hit(0.46)


func _award_lane(kart: Node3D, previous: Vector3) -> void:
	var course_length: float = kart.get_route_length()
	var lap_index := roundi((kart.progress - _lane_distance) / course_length)
	var marker := lap_index * course_length + _lane_distance
	var progress_from_pad: float = kart.progress - marker
	var forward_travel := (kart.position - previous).dot(_lane_forward)
	if lap_index < 0 or forward_travel <= 0.0 or progress_from_pad < -LANE_HALF_LENGTH \
			or progress_from_pad > LANE_HALF_LENGTH + forward_travel:
		return
	var kart_id := kart.get_instance_id()
	if lap_index <= int(_lane_awarded_laps.get(kart_id, -1)):
		return
	var lane_sign := -1.0 if _active_lane == 0 else 1.0
	var from := _lane_contact_point(kart, previous, lane_sign)
	var to := _lane_contact_point(kart, kart.position, lane_sign)
	var pad := AABB(Vector3(LANE_CENTER_GAP, -0.75, -LANE_HALF_LENGTH),
		Vector3(_lane_radius - LANE_CENTER_GAP, 1.50, LANE_HALF_LENGTH * 2.0))
	if not pad.has_point(from) and pad.intersects_segment(from, to) == null:
		return
	_lane_awarded_laps[kart_id] = lap_index
	kart.apply_track_boost()


func _lane_contact_point(kart: Node3D, point: Vector3, lane_sign: float) -> Vector3:
	var delta := point - _lane_origin
	var along := delta.dot(_lane_forward)
	var offset := delta.dot(_lane_side)
	var distance := _lane_distance + clampf(along, -LANE_HALF_LENGTH, LANE_HALF_LENGTH)
	var center: Vector3 = kart.sample_route(distance)
	var bank: float = kart._bank_height(distance, _lane_side * offset)
	return Vector3(offset * lane_sign, point.y - center.y - bank, along)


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
