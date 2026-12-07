extends Node3D
## Course obstacles and boost lanes use the race clock.
## The host resolves contacts. Guests derive the same visuals from the replicated clock.

const CROSSING_PERIOD := 7.2
const CROSSING_HIT_RADIUS := 1.40
const SURVEY_PERIOD := 6.4
const SURVEY_HEIGHT := 1.32
const SURVEY_PAD_LENGTH := 1.56
const SURVEY_ORANGE := Color("#ffac61")
const SURVEY_GREEN := Color("#8affc3")
const SURVEY_RED := Color("#ff6557")
const TRAFFIC_PERIOD := 20.0
const TRAFFIC_HITBOX := AABB(Vector3(-1.01, -0.20, -1.72), Vector3(2.02, 1.82, 3.44))
const TRAFFIC_WHEEL_RADIUS := 0.29
const ARC_PERIOD := 5.8
const ARC_WARN := 3.30
const ARC_START := 4.45
const ARC_END := 5.08
const ARC_HITBOX := AABB(Vector3(-1.06, -0.18, -1.30), Vector3(2.12, 1.75, 2.60))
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
var _sign: Label3D
var _left: Vector3
var _right: Vector3
var _heading := 0.0
var _phase := 0.0
var _crossing_contacts := {}
var _survey_arm: Node3D
var _survey_signal: StandardMaterial3D
var _survey_label: Label3D
var _survey_hitbox: AABB
var _survey_contacts := {}
var _traffic: Node3D
var _traffic_route: Node3D
var _traffic_start := 0.0
var _traffic_end := 0.0
var _traffic_wheels: Array[Node3D] = []
var _traffic_lamps: Array[MeshInstance3D] = []
var _traffic_contacts := {}
var _arc_strip: Node3D
var _arc_signal: StandardMaterial3D
var _arc_label: Label3D
var _arc_flashes: Array[Node3D] = []
var _arc_contacts := {}
var _arc_live := false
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
	_sign = null
	_crossing_contacts.clear()
	_survey_arm = null
	_survey_signal = null
	_survey_label = null
	_survey_contacts.clear()
	_traffic = null
	_traffic_route = null
	_traffic_wheels.clear()
	_traffic_lamps.clear()
	_traffic_contacts.clear()
	_arc_strip = null
	_arc_signal = null
	_arc_label = null
	_arc_flashes.clear()
	_arc_contacts.clear()
	_arc_live = false
	_lane_glows.clear()
	_lane_awarded_laps.clear()
	_active_lane = -1


func build(kart: Node3D, sample: int, course: int, dynamic_sample := -1,
		survey_sample := -1, traffic_span := Vector2i(-1, -1), arc_sample := -1) -> void:
	clear()
	if sample >= 0:
		_build_crossing(kart, sample, course)
	if dynamic_sample >= 0:
		_build_lanes(kart, dynamic_sample)
	if survey_sample >= 0:
		_build_survey_sweep(kart, survey_sample)
	if traffic_span.x >= 0:
		_build_traffic(kart, traffic_span)
	if arc_sample >= 0:
		_build_arc_strip(kart, arc_sample)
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
	_cart = Node3D.new()
	add_child(_cart)
	var enamel := _material(BODY_COLORS[posmod(course, BODY_COLORS.size())])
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


func _build_survey_sweep(kart: Node3D, sample: int) -> void:
	var at: float = kart._device_distance(sample)
	var center: Vector3 = kart.sample_route(at)
	var tangent: float = kart._route_heading(at)
	var side := Vector3(cos(tangent), 0.0, -sin(tangent))
	var forward := Vector3(sin(tangent), 0.0, cos(tangent))
	var road_radius: float = kart._corridor_radius(at)
	var stand_offset := road_radius + 1.74
	var reach := stand_offset - 0.32
	var frame := _material(Color("#2d354b"))
	var enamel := _material(Color("#b88c5d"))
	var foam := _material(Color("#db7548"))
	var stripe := _material(Color("#ffdfab"), 0.14)
	var safe_paint := _material(Color("#72c8b4"), 0.28)
	_survey_signal = _material(SURVEY_GREEN, 1.6)
	var tower := Node3D.new()
	tower.name = "Meridian radar sweep"
	add_child(tower)
	tower.position = center + side * stand_offset
	tower.rotation.y = tangent
	_box(tower, Vector3(0.0, 0.08, 0.0), Vector3(1.5, 0.16, 1.45), frame)
	_box(tower, Vector3(0.0, 0.64, 0.0), Vector3(0.89, 1.28, 0.87), enamel)
	for brace: float in [-1.0, 1.0]:
		_box(tower, Vector3(brace * 0.42, 0.66, 0.0), Vector3(0.16, 1.24, 0.74), frame)
	_survey_arm = Node3D.new()
	tower.add_child(_survey_arm)
	_survey_arm.position.y = SURVEY_HEIGHT
	_box(_survey_arm, Vector3(0.0, 0.07, 0.0), Vector3(0.96, 0.34, 0.99), frame)
	_box(_survey_arm, Vector3(-reach * 0.5, 0.0, 0.0), Vector3(reach, 0.19, 0.24), enamel)
	_box(_survey_arm, Vector3(-reach + SURVEY_PAD_LENGTH * 0.5, -0.48, 0.0),
		Vector3(SURVEY_PAD_LENGTH, 0.83, 0.63), foam)
	for rib: float in [0.18, 0.53, 0.88, 1.23]:
		_box(_survey_arm, Vector3(-reach + rib, -0.48, 0.0), Vector3(0.10, 0.84, 0.647), stripe)
	_box(_survey_arm, Vector3(-reach + 0.20, 0.04, 0.0), Vector3(0.38, 0.16, 0.32), _survey_signal)
	_box(_survey_arm, Vector3(0.0, 0.29, 0.0), Vector3(0.32, 0.23, 0.31), _survey_signal)
	# Compare the kart's swept ground anchor against the padded end only.
	_survey_hitbox = AABB(Vector3(-reach - 0.24, -1.53, -0.61),
		Vector3(SURVEY_PAD_LENGTH + 0.48, 1.75, 1.22))

	var approach: Vector3 = kart.sample_route(at - 13.0)
	var sign_point := approach + side * stand_offset
	_box(self, sign_point + Vector3.UP * 1.16, Vector3(0.12, 2.32, 0.12), frame)
	var board := Node3D.new()
	add_child(board)
	board.position = sign_point + Vector3.UP * 2.46
	board.rotation.y = tangent
	_box(board, Vector3.ZERO, Vector3(2.85, 1.03, 0.16), frame)
	_survey_label = Label3D.new()
	_survey_label.font_size = 51
	_survey_label.pixel_size = 0.007
	_survey_label.outline_size = 7
	_survey_label.position = Vector3(0.0, 0.0, -0.09)
	_survey_label.rotation.y = PI
	board.add_child(_survey_label)
	var guide := Node3D.new()
	add_child(guide)
	guide.position = center - side * (road_radius * 0.63) - forward * 4.0
	guide.rotation.y = tangent
	for row: float in [-3.0, -1.55, -0.10, 1.35, 2.80]:
		_box(guide, Vector3(0.0, 0.04, row), Vector3(0.51, 0.03, 0.19), safe_paint)


func _animate_survey(race_time: float) -> void:
	var cycle := fposmod(race_time, SURVEY_PERIOD) / SURVEY_PERIOD
	var extension := smoothstep(0.14, 0.89, 0.5 - 0.5 * cos(TAU * cycle))
	_survey_arm.rotation.y = lerpf(PI * 0.5, 0.0, extension)
	var color := SURVEY_GREEN
	var message := "RADAR\nCLEAR"
	if extension > 0.63:
		color = SURVEY_RED
		message = "SWEEP\nKEEP RIGHT"
	elif extension > 0.08:
		color = SURVEY_ORANGE
		message = "RADAR\nMOVING"
	if _survey_label.text != message:
		_survey_signal.albedo_color = color
		_survey_signal.emission = color
		_survey_label.modulate = color
		_survey_label.text = message


func _build_traffic(kart: Node3D, span: Vector2i) -> void:
	_traffic_route = kart
	_traffic_start = kart._device_distance(span.x)
	_traffic_end = kart._device_distance(span.y)
	var rubber := _material(Color("#272d35"))
	var chassis := _material(Color("#485764"))
	var shell := _material(Color("#62909f"))
	var glass := _material(Color("#283e53"))
	var stripe := _material(Color("#f3c36e"))
	var beacon := _material(Color("#ffad57"), 1.6)
	var lamp := _material(Color("#ffebbb"), 1.0)
	_traffic = Node3D.new()
	_traffic.name = "Union utility shuttle"
	add_child(_traffic)
	_box(_traffic, Vector3(0.0, 0.40, 0.0), Vector3(1.51, 0.54, 2.52), shell)
	_box(_traffic, Vector3(0.0, 0.83, 0.0), Vector3(1.28, 0.48, 1.70), glass)
	_box(_traffic, Vector3(0.0, 1.11, 0.0), Vector3(1.49, 0.16, 1.93), shell)
	var tire := CylinderMesh.new()
	tire.height = 0.27
	tire.top_radius = TRAFFIC_WHEEL_RADIUS
	tire.bottom_radius = TRAFFIC_WHEEL_RADIUS
	tire.radial_segments = 12
	for right: float in [-1.0, 1.0]:
		_box(_traffic, Vector3(right * 0.65, 0.84, 0), Vector3(0.12, 0.48, 0.16), shell)
		_box(_traffic, Vector3(right * 0.755, 0.46, 0), Vector3(0.025, 0.10, 2.05), stripe)
		for front: float in [-1.0, 1.0]:
			var hub := Node3D.new()
			_traffic.add_child(hub)
			hub.position = Vector3(right * 0.67, TRAFFIC_WHEEL_RADIUS, front * 0.82)
			_traffic_wheels.append(hub)
			var wheel := MeshInstance3D.new()
			wheel.mesh = tire
			wheel.material_override = rubber
			hub.add_child(wheel)
			wheel.rotation.z = PI * 0.5
			_box(hub, Vector3(right * 0.136, 0.0, 0.0), Vector3(0.04, 0.22, 0.07), chassis)
	for front: float in [-1.0, 1.0]:
		_box(_traffic, Vector3(0.0, 0.27, front * 1.27), Vector3(1.59, 0.16, 0.19), chassis)
		_traffic_lamps.append(_box(_traffic, Vector3(0.0, 0.49, front * 1.268), Vector3(0.85, 0.14, 0.06), lamp))
		_box(_traffic, Vector3(0.0, 1.24, front * 0.58), Vector3(0.24, 0.13, 0.25), beacon)

	var approach := _traffic_start - 15.0
	var heading: float = kart._route_heading(approach)
	var side := Vector3(cos(heading), 0.0, -sin(heading))
	var sign_point: Vector3 = kart.sample_route(approach) + side * (kart._corridor_radius(approach) + 2.0)
	_box(self, sign_point + Vector3.UP * 1.14, Vector3(0.13, 2.28, 0.13), chassis)
	var board := Node3D.new()
	add_child(board)
	board.position = sign_point + Vector3.UP * 2.40
	board.rotation.y = heading
	_box(board, Vector3.ZERO, Vector3(3.0, 1.04, 0.16), glass)
	var warning := Label3D.new()
	warning.text = "UTILITY TRAFFIC\nPASS RIGHT"
	warning.font_size = 45
	warning.pixel_size = 0.007
	warning.outline_size = 7
	warning.modulate = Color("#ffdfa2")
	warning.position = Vector3(0.0, 0.0, -0.09)
	warning.rotation.y = PI
	board.add_child(warning)


func _animate_traffic(race_time: float) -> void:
	var angle := TAU * fposmod(race_time, TRAFFIC_PERIOD) / TRAFFIC_PERIOD
	var distance := lerpf(_traffic_start, _traffic_end, 0.5 - 0.5 * cos(angle))
	var heading: float = _traffic_route._route_heading(distance)
	var side := Vector3(cos(heading), 0.0, -sin(heading))
	var lateral := side * (0.73 * float(_traffic_route._corridor_radius(distance)))
	var center: Vector3 = _traffic_route.sample_route(distance)
	_traffic.position = center + lateral + Vector3.UP * (0.025 + _traffic_route._bank_height(distance, lateral))
	_traffic.rotation.y = heading
	var wheel_angle := fposmod((distance - _traffic_start) / TRAFFIC_WHEEL_RADIUS, TAU)
	for wheel in _traffic_wheels:
		wheel.rotation.x = wheel_angle
	_traffic_lamps[0].visible = angle > PI
	_traffic_lamps[1].visible = angle <= PI


func _build_arc_strip(kart: Node3D, sample: int) -> void:
	var at: float = kart._device_distance(sample)
	var heading: float = kart._route_heading(at)
	var center: Vector3 = kart.sample_route(at)
	var side := Vector3(cos(heading), 0.0, -sin(heading))
	var road_radius: float = kart._corridor_radius(at)
	var lane_offset := road_radius * 0.67
	var chassis := _material(Color("#383336"))
	var frame := _material(Color("#9c5e36"))
	var stripe := _material(Color("#efb667"))
	var light := _material(Color("#c9f2ff"), 2.7)
	_arc_signal = _material(Color("#622f22"), 1.1)
	_arc_strip = Node3D.new()
	_arc_strip.name = "Foundry arc vent"
	add_child(_arc_strip)
	_arc_strip.position = center - side * lane_offset
	_arc_strip.rotation.y = heading
	_box(_arc_strip, Vector3(0.0, 0.042, 0.0), Vector3(1.78, 0.052, 2.29), chassis)
	for x: float in [-0.83, 0.83]:
		_box(_arc_strip, Vector3(x, 0.073, 0.0), Vector3(0.085, 0.036, 2.29), _arc_signal)
	for z: float in [-0.90, -0.6, -0.3, 0.0, 0.3, 0.6, 0.9]:
		_box(_arc_strip, Vector3(0.0, 0.074, z), Vector3(1.53, 0.037, 0.063), stripe)

	var rig_offset := lane_offset - road_radius - 2.00
	_box(_arc_strip, Vector3(rig_offset, 0.69, 0.0), Vector3(0.92, 1.38, 1.43), chassis)
	_box(_arc_strip, Vector3(rig_offset, 1.47, 0.0), Vector3(1.05, 0.23, 1.59), frame)
	_box(_arc_strip, Vector3(rig_offset, 1.66, 0.0), Vector3(0.49, 0.14, 0.57), _arc_signal)
	_box(_arc_strip, Vector3((rig_offset - 0.30) * 0.5, 1.48, 0.0),
		Vector3(-rig_offset + 0.30, 0.14, 0.37), frame)
	_box(_arc_strip, Vector3(-0.30, 1.37, 0.0), Vector3(0.54, 0.16, 0.61), _arc_signal)

	# Cycle through several poses to keep the forked discharge animated while live.
	for frame_index in 4:
		var flash := Node3D.new()
		_arc_strip.add_child(flash)
		_arc_flashes.append(flash)
		for fork: float in [-1.0, 0.0, 1.0]:
			var start := Vector3(-0.30, 1.30, fork * 0.15)
			var end := Vector3(0.58, 0.10, fork * 0.91)
			var from := start
			for section in range(1, 6):
				var phase := float(section) / 5.0
				var to := start.lerp(end, phase)
				to.x += sin(2.8 * section + fork * 2.1 + frame_index * 1.7) * sin(PI * phase) * 0.49
				to.z += cos(1.9 * section + fork + frame_index * 2.3) * sin(PI * phase) * 0.37
				var segment := _box(flash, from.lerp(to, 0.5), Vector3(0.058, 0.058, from.distance_to(to)), light)
				segment.basis = Basis.looking_at(to - from)
				segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				from = to

	var approach: Vector3 = kart.sample_route(at - 14.0)
	var sign_point := approach - side * (road_radius + 2.1)
	_box(self, sign_point + Vector3.UP * 1.15, Vector3(0.14, 2.30, 0.14), chassis)
	var board := Node3D.new()
	add_child(board)
	board.position = sign_point + Vector3.UP * 2.44
	board.rotation.y = heading
	_box(board, Vector3.ZERO, Vector3(2.56, 1.08, 0.16), chassis)
	_arc_label = Label3D.new()
	_arc_label.font_size = 48
	_arc_label.pixel_size = 0.007
	_arc_label.outline_size = 7
	_arc_label.position = Vector3(0.0, 0.0, -0.09)
	_arc_label.rotation.y = PI
	board.add_child(_arc_label)


func _animate_arc(race_time: float) -> void:
	var cycle := fposmod(race_time, ARC_PERIOD)
	_arc_live = cycle >= ARC_START and cycle < ARC_END
	if not _arc_live:
		_arc_contacts.clear()
	var charging := cycle >= ARC_WARN and cycle < ARC_START
	var flash := posmod(floori(cycle * 23.0), _arc_flashes.size()) if _arc_live else -1
	for i in _arc_flashes.size():
		_arc_flashes[i].visible = i == flash
	var color := Color("#81dfd9") if _arc_live else (Color("#ffa55a") if charging else Color("#b88c64"))
	var notice := "ARC LIVE\nKEEP LEFT" if _arc_live else ("CHARGING\nKEEP LEFT" if charging else "ARC VENT\nKEEP LEFT")
	_arc_signal.albedo_color = color
	_arc_signal.emission = color
	_arc_signal.emission_energy_multiplier = 2.1 if _arc_live else (1.1 + cos(cycle * 17.0) * 0.8 if charging else 0.14)
	if _arc_label.text != notice:
		_arc_label.modulate = color
		_arc_label.text = notice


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
		_cart.rotation.y = _heading if sin(angle) >= 0.0 else _heading + PI
		_sign.modulate.a = 0.75 + 0.25 * cos(angle * 4.0)
	if is_instance_valid(_survey_arm):
		_animate_survey(race_time)
	if is_instance_valid(_traffic):
		_animate_traffic(race_time)
	if is_instance_valid(_arc_strip):
		_animate_arc(race_time)
	if _lane_glows.is_empty():
		return
	var lane := _lane_at(race_time)
	if lane == _active_lane:
		return
	_active_lane = lane
	for i in _lane_glows.size():
		_lane_glows[i].albedo_color = LANE_LIT if i == _active_lane else LANE_UNLIT
		_lane_glows[i].emission_enabled = i == _active_lane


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
	var has_survey := is_instance_valid(_survey_arm)
	var previous_arm := _survey_arm.global_transform.affine_inverse() if has_survey else Transform3D.IDENTITY
	var has_traffic := is_instance_valid(_traffic)
	var previous_traffic := _traffic.global_transform.affine_inverse() if has_traffic else Transform3D.IDENTITY
	animate(race_time)
	if not has_cart and not has_survey and not has_traffic and not _arc_live and _active_lane < 0:
		return
	var contacts := {}
	var survey_contacts := {}
	var traffic_contacts := {}
	var arc_contacts := {}
	var current_arm := _survey_arm.global_transform.affine_inverse() if has_survey else Transform3D.IDENTITY
	var current_traffic := _traffic.global_transform.affine_inverse() if has_traffic else Transform3D.IDENTITY
	var arc_frame := _arc_strip.global_transform.affine_inverse() if _arc_live else Transform3D.IDENTITY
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
		if has_survey:
			_swept_contact(kart, _survey_hitbox, previous_arm * previous[i], current_arm * kart.position,
				_survey_contacts, survey_contacts, 0.55)
		if has_traffic:
			_swept_contact(kart, TRAFFIC_HITBOX, previous_traffic * previous[i], current_traffic * kart.position,
				_traffic_contacts, traffic_contacts, 0.46)
		if _arc_live:
			_swept_contact(kart, ARC_HITBOX, arc_frame * previous[i], arc_frame * kart.position,
				_arc_contacts, arc_contacts, 0.44)
	_crossing_contacts = contacts
	_survey_contacts = survey_contacts
	_traffic_contacts = traffic_contacts
	_arc_contacts = arc_contacts


static func _swept_contact(kart: Node3D, bounds: AABB, from: Vector3, to: Vector3,
		prior: Dictionary, current: Dictionary, delay: float) -> void:
	var id := kart.get_instance_id()
	if bounds.has_point(to):
		current[id] = true
	var was_inside := bounds.has_point(from)
	if was_inside and prior.has(id):
		return
	if was_inside or bounds.intersects_segment(from, to) != null:
		kart.receive_obstacle_hit(delay)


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


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	node.position = at
	return node
