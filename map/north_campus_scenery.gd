extends Node3D
## Low, batched architecture keeps the new sectors readable at racing speed.

const FLAGS := preload("res://map/course_banner.gdshader")
const SURFACE := preload("res://map/campus_surface.gdshader")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")
const ARCHITECTURAL_FINISH := {"brick": 3, "brick trim": 3, "concrete": 4, "parking": 1}
const COLORS := {
	"onyx": Color("#25292c"), "iron": Color("#44484c"), "soft shade": Color("#3d3c3b"),
	"gold": Color("#dcb05b"), "cream": Color("#ead9ad"), "white": Color("#f1e7d1"),
	"brick": Color("#9a5240"), "brick trim": Color("#be7c60"), "concrete": Color("#9b9181"),
	"dark glass": Color("#374b57"), "lit glass": Color("#aeb49d"), "glass": Color("#748a8e"),
	"field": Color("#507239"), "turf light": Color("#658243"), "end turf": Color("#293d28"),
	"orange": Color("#eb7f45"), "jade": Color("#458c86"), "lavender": Color("#7d689e"),
	"leaf": Color("#566c3b"), "leaf light": Color("#788a48"), "wood": Color("#775644"),
	"amber lamp": Color("#ffce78"), "mint lamp": Color("#68eac1"), "score tile": Color("#252d23"),
	"red": Color("#a04031"), "sky": Color("#5c8c9a"),
	"parking": Color("#53555a"), "practice turf": Color("#598748"), "putting green": Color("#6d9955"),
	"bunker": Color("#c9b88b"),
	"person 1": Color("#b88b65"), "person 2": Color("#704b38"), "person 3": Color("#dbb38d"),
}
const CROWD := ["onyx", "gold", "white", "jade", "orange", "iron", "lavender"]
const GAME_TICKER := ["BOILER UP!", "MAKE SOME NOISE", "ROSS–ADE STADIUM", "GO BOILERMAKERS"]
const _SITE_WIDTH := 10.0
const CAMERA_LAYER := 1 << 1

var _parts := {}
var _box_mesh := BoxMesh.new()
var _crown_mesh := SphereMesh.new()
var _drum := CylinderMesh.new()
var _road := PackedVector3Array()
var _widths := PackedFloat32Array()
var stadium_spectators := PackedVector3Array()
var _shelf_nodes: Array[MeshInstance3D] = []
var _reservations: Array[Rect2] = []
var _seed := RandomNumberGenerator.new()
var _stage_axis := Vector3.ZERO
var _stage_origin := Vector3.ZERO
var _score: Label3D
var _warmup_runners: Array[Node3D] = []
var _warmup_lane := Transform3D.IDENTITY
var _clock := 0.0


func build(slot: int, data: Dictionary, stadium_at: Vector2, stadium_angle: float) -> Array[Rect2]:
	_seed.seed = 1924 if slot == 1 else 1958
	_crown_mesh.radial_segments = 9
	_crown_mesh.rings = 5
	_drum.radial_segments = 44
	_road = data.route
	_widths = data.widths
	if slot == 1:
		_stadium(data, stadium_at, stadium_angle)
	else:
		_wiley(data)
	_flush()
	return _reservations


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


func _process(delta: float) -> void:
	_clock += delta
	if _score:
		var item := int(_clock / 4.0) % GAME_TICKER.size()
		if _score.text != GAME_TICKER[item]:
			_score.text = GAME_TICKER[item]
	for index in _warmup_runners.size():
		var lane := float(index % 3) - 1.0
		var sideline := -1.0 if index < 3 else 1.0
		var phase := _clock * 0.63 + lane * 0.77 + sideline * 0.82
		var stride := sin(phase)
		var gait := sin(_clock * 9.0 + index)
		var at := Vector3(sideline * (21.1 - 1.3 * lane), absf(gait) * 0.13,
			lane * 10.5 + 9.4 * stride)
		var heading := 0.0 if cos(phase) < 0.0 else PI
		var runner := _warmup_runners[index]
		runner.transform = _warmup_lane * Transform3D(Basis(Vector3.UP, heading), at)
		for limb in 4:
			var rig := runner.get_child(limb + 3) as Node3D
			rig.rotation.x = gait * (0.46 if limb in [0, 3] else -0.46)
	for index in _shelf_nodes.size():
		var bar := _shelf_nodes[index]
		var beat := 0.22 + 0.76 * absf(sin(_clock * (6.0 + index * 0.13) + index * 0.74))
		bar.scale.y = beat * 2.6
		bar.position = _stage_origin + _stage_axis * ((index - 5) * 0.51) + Vector3.UP * bar.scale.y * 0.5


func _wiley(data: Dictionary) -> void:
	_residence("WILEY HALL", -151.5, true)
	_residence("TARKINGTON HALL", -230.5, false)
	_sidewalk(-424.4, -187, 4.8, 166)
	_sidewalk(-350.9, -187, 3.9, 171)
	_sidewalk(-386.5, -91.3, 66, 4.4)
	_sidewalk(-382.0, -282.0, 73, 4.7)
	for index in 6:
		_tree(Vector3(-421.7, 0.0, -119.0 - index * 15.4), float(index % 3) * 0.75)
	for index in 5:
		_tree(Vector3(-349.0, 0.0, -122.0 - index * 31.0), float((index + 1) % 3) * 0.85)
	_wiley_stage()
	_residential_district()
	_wiley_viaduct(data)
	_skybridge_lights(_track_frame(data, Vector2(-381, -207)), "RESIDENCE SKYBRIDGE")
	_roof_watch_party(Vector3(-385, 9.83, -234), "RES HALL RADIO", "jade", Vector3.RIGHT)
	_roof_watch_party(Vector3(-385, 9.83, -149), "WILEY ROOF GARDEN", "lavender", Vector3.LEFT)
	_course_market(data, Vector2(-434, -227), -1.0, "TARKINGTON ROW", "gold", 3)
	_course_market(data, Vector2(-427, -262), 1.0, "CLUB FAIR", "lavender", 2)
	_course_market(data, Vector2(-487, -118), -1.0, "WILEY DINING", "orange", 3)
	_course_market(data, Vector2(-452, -150), -1.0, "MOVE-IN MIX", "red", 2)
	_gantry(data, Vector2(-432, -254), "STADIUM AVE LAUNCH", "gold")
	_gantry(data, Vector2(-361, -254), "TARKINGTON SKY DECK", "jade")
	_gantry(data, Vector2(-411, -163), "WILEY ROOFTOP", "gold")


func _wiley_viaduct(data: Dictionary) -> void:
	var route: PackedVector3Array = data.route
	var roof_rects: Array = data.roof_sections
	var span: Vector2i = data.viaduct_spans.front()
	for index in range(span.x, span.y):
		var a := route[index]
		var b := route[index + 1]
		var center := a.lerp(b, 0.5)
		var plan := Vector2(center.x, center.z)
		if center.y < 0.75 or roof_rects.any(func(roof: Rect2): return roof.grow(0.6).has_point(plan)):
			continue
		var forward := a.direction_to(b)
		var basis := Basis.looking_at(forward)
		var cross := data.sides[index] as Vector3
		var beam_at := center - Vector3.UP * 0.85
		for edge: float in [-1.0, 1.0]:
			var side_at := beam_at + cross * edge * 3.35
			_lump(Transform3D.IDENTITY, "iron", side_at, Vector3(0.36, 0.61, a.distance_to(b) + 0.20), basis)
			_lump(Transform3D.IDENTITY, "gold", side_at - Vector3.UP * 0.19,
				Vector3(0.38, 0.07, a.distance_to(b) + 0.10), basis)
		if index % 3 != 0:
			continue
		var pier_height := center.y - 1.03
		if pier_height <= 0.4:
			continue
		var pier := Transform3D(Basis.looking_at(forward.slide(Vector3.UP).normalized()),
			Vector3(center.x, 0.0, center.z))
		_lump(pier, "concrete", Vector3(0, minf(0.36, pier_height * 0.4), 0), Vector3(3.1, minf(0.72, pier_height), 3.20))
		_lump(pier, "concrete", Vector3(0, pier_height * 0.5, 0), Vector3(1.82, pier_height, 1.66))
		_lump(pier, "iron", Vector3(0, pier_height, 0), Vector3(8.2, 0.58, 1.20))
		for edge: float in [-1.0, 1.0]:
			_lump(pier, "amber lamp", Vector3(edge * 3.60, pier_height - 0.34, 0), Vector3(0.44, 0.16, 0.58))


func _skybridge_lights(frame: Transform3D, title: String) -> void:
	for edge: float in [-1.0, 1.0]:
		for row: float in [-4.9, 4.9]:
			_lump(frame, "iron", Vector3(edge * 6.35, 2.88, row), Vector3(0.28, 5.76, 0.29))
			_lump(frame, "gold", Vector3(edge * 6.35, 5.72, row), Vector3(0.41, 0.24, 0.43))
		_lump(frame, "iron", Vector3(edge * 6.35, 5.57, 0), Vector3(0.24, 0.28, 10.0))
	for row: float in [-4.9, 0.0, 4.9]:
		_lump(frame, "iron", Vector3(0, 5.54, row), Vector3(12.9, 0.33, 0.25))
		for index in 7:
			var x := (index - 3.0) * 1.72
			_lump(frame, "mint lamp" if index % 2 else "amber lamp",
				Vector3(x, 5.33, row), Vector3(0.53, 0.11, 0.30))
	_lump(frame, "onyx", Vector3(0, 5.55, 5.07), Vector3(8.3, 0.52, 0.14))
	_sign(frame, title, Vector3(0, 5.55, 5.16), Vector3.BACK, 0.022, "cream")


func _roof_watch_party(point: Vector3, title: String, color: String, toward: Vector3) -> void:
	var frame := Transform3D(Basis.looking_at(toward, Vector3.UP, true), point)
	_lump(frame, "onyx", Vector3(0, 0.15, 0), Vector3(15.5, 0.30, 7.5))
	_lump(frame, color, Vector3(0, 1.1, -1.3), Vector3(10.6, 1.6, 2.3))
	_lump(frame, "cream", Vector3(0, 1.94, -1.3), Vector3(10.85, 0.15, 2.4))
	_sign(frame, title, Vector3(0, 1.24, -0.11), Vector3.BACK, 0.022, "cream")
	for side: float in [-1.0, 1.0]:
		_flag(frame, Vector3(side * 6.35, 0.25, -2.28), color, 1.08)
		var deck := Vector3(side * 6.20, 0.44, 2.25)
		_lump(frame, "concrete", deck, Vector3(1.7, 0.46, 1.64))
		_lump(frame, "leaf light", deck + Vector3.UP * 0.54, Vector3(1.4, 0.72, 1.45))
		for height: float in [0.9, 1.69, 2.48]:
			_lump(frame, "iron", Vector3(side * 4.1, height, 0.04), Vector3(1.04, 0.62, 0.39))
			_lump(frame, "mint lamp" if color == "jade" else "amber lamp",
				Vector3(side * 4.1, height, 0.25), Vector3(0.32, 0.32, 0.085))
	for spectator in 15:
		var at := Vector3((spectator % 8 - 3.5) * 1.33, 0.31, 0.97 + spectator / 8 * 1.55)
		_person(frame, at, spectator, spectator % 3 == 0)


func _residential_district() -> void:
	var wiley := Transform3D(Basis.IDENTITY, Vector3(-433, 0, -205))
	_clubhouse(wiley, Vector2(-94, 82), Vector2(45, 59), 15.5, "CORDOVA RECREATION CENTER")
	_clubhouse(wiley, Vector2(67, -135), Vector2(46, 27), 9.8, "FORD DINING COURT")
	_rankin_track(wiley.translated_local(Vector3(-78, 0, -12)))
	_owen_hall(wiley.translated_local(Vector3(42, 0, -145)))
	_parking(wiley, Vector2(-91, 179), Vector2(60, 25))
	_wiley_recreation_lawn(wiley)
	_slayter_pavilion(wiley.translated_local(Vector3(-49, 0, -120)))
	for position: Vector2 in [Vector2(-478, -184), Vector2(-477, -215), Vector2(-480, -251),
			Vector2(-465, -273), Vector2(-463, -317), Vector2(-432, -324), Vector2(-398, -317),
			Vector2(-361, -310), Vector2(-326, -312), Vector2(-329, -174), Vector2(-326, -153),
			Vector2(-321, -112), Vector2(-367, -59), Vector2(-386, -57), Vector2(-408, -54),
			Vector2(-428, -51), Vector2(-452, -45), Vector2(-472, -47), Vector2(-516, -76),
			Vector2(-515, -119), Vector2(-510, -145), Vector2(-534, -155)]:
		if _clear_of_road(Vector3(position.x, 0, position.y), 4.0):
			_tree(Vector3(position.x, 0, position.y), _seed.randf_range(1.0, 3.5))
	for z: float in [-175, -201, -228, -252]:
		_boulevard_lamp(Transform3D.IDENTITY, Vector3(-443.0, 0, z), Vector3.RIGHT)
	for x: float in [-376, -404, -435, -458]:
		_boulevard_lamp(Transform3D.IDENTITY, Vector3(x, 0, -58.8), Vector3.FORWARD)


func _wiley_recreation_lawn(frame: Transform3D) -> void:
	var lawn := frame.translated_local(Vector3(9.0, 0.0, 162.0))
	_lump(lawn, "parking", Vector3(0, 0.06, 0), Vector3(99.0, 0.12, 47.0))
	for index in 3:
		var x := (index - 1) * 31.7
		_lump(lawn, "jade", Vector3(x, 0.14, 2.0), Vector3(28.1, 0.045, 27.0))
		for z: float in [-10.4, 2.0, 14.4]:
			_lump(lawn, "cream", Vector3(x, 0.17, z), Vector3(25.1, 0.016, 0.12))
		for offset: float in [-12.55, 12.55]:
			_lump(lawn, "cream", Vector3(x + offset, 0.17, 2.0), Vector3(0.12, 0.016, 24.8))
			_lump(lawn, "iron", Vector3(x + offset, 1.45, -10.7), Vector3(0.16, 2.90, 0.16))
		_lump(lawn, "white", Vector3(x, 2.90, -10.7), Vector3(25.2, 0.11, 0.09))
		_lump(lawn, "onyx", Vector3(x, 1.9, -10.7), Vector3(25.2, 1.73, 0.055))
		for player in 4:
			_person(lawn, Vector3(x + _seed.randf_range(-9.0, 9.0), 0.2, _seed.randf_range(-8.0, 12.0)),
				player + index * 3, player % 2 == 1)
		_boulevard_lamp(lawn, Vector3(x - 14.3, 0, -18.9), Vector3.BACK)
		_tree(lawn * Vector3(x - 8.0, 0, 27.0), 2.1)
		_tree(lawn * Vector3(x + 5.4, 0, 31.0), 2.9)
		_tree(lawn * Vector3(x + 11.8, 0, 44.0), 3.4)
	_sign(lawn, "CAMPUS REC COURTS", Vector3(-20, 2.0, -19.4), Vector3.FORWARD, 0.026, "white")
	_reservations.append(_footprint(lawn, Vector2(99.0, 48.0)))


func _slayter_pavilion(frame: Transform3D) -> void:
	_lump(frame, "concrete", Vector3(0, 0.85, 0), Vector3(33, 1.70, 17))
	_lump(frame, "brick", Vector3(0, 3.7, -4.7), Vector3(28, 6.0, 1.31))
	_lump(frame, "iron", Vector3(0, 6.86, 0), Vector3(32, 0.42, 15.5))
	for x: float in [-14.5, 14.5]:
		_lump(frame, "concrete", Vector3(x, 3.7, 6.2), Vector3(1.36, 6.6, 1.75))
		_lump(frame, "gold", Vector3(x, 3.7, 7.2), Vector3(0.18, 4.8, 0.15))
		_tree(frame * Vector3(x * 2.45, 0, 1.9), 4.0)
		_tree(frame * Vector3(x * 1.60, 0, -6.0), 3.1)
	for row in 4:
		_lump(frame, "concrete", Vector3(0, 0.12 + row * 0.16, 11.6 + row * 2.7), Vector3(28, 0.31, 2.2))
		if row < 3:
			_lump(frame, "wood", Vector3(0, 0.42 + row * 0.16, 11.9 + row * 2.7), Vector3(26.1, 0.20, 0.57))
	_sign(frame, "SLAYTER CENTER", Vector3(0, 6.63, 7.92), Vector3.BACK, 0.031, "cream")
	_reservations.append(_footprint(frame, Vector2(34.0, 34.0)))


func _owen_hall(frame: Transform3D) -> void:
	_lump(frame, "brick", Vector3(0, 4.05, 0), Vector3(53, 8.1, 14.0))
	_lump(frame, "cream", Vector3(0, 8.15, 0), Vector3(54, 0.34, 14.75))
	for side: float in [-1.0, 1.0]:
		_lump(frame, "brick", Vector3(side * 24.3, 4.15, 0), Vector3(8.1, 8.3, 51.0))
		_lump(frame, "cream", Vector3(side * 24.3, 8.39, 0), Vector3(8.75, 0.35, 51.5))
		for bay in 12:
			var z := (bay - 5.5) * 4.0
			for level in 3:
				_lump(frame, "dark glass", Vector3(side * 28.38, 1.75 + level * 2.45, z), Vector3(0.09, 1.50, 2.0))
	for bay in 14:
		for level in 3:
			_lump(frame, "glass", Vector3((bay - 6.5) * 2.99, 1.75 + level * 2.45, 7.04), Vector3(1.95, 1.52, 0.09))
	_sign(frame, "OWEN HALL", Vector3(0, 7.38, 7.10), Vector3.BACK, 0.021, "cream")
	_reservations.append(_footprint(frame, Vector2(58, 53)))


func _rankin_track(frame: Transform3D) -> void:
	_lump(frame, "red", Vector3(0, 0.07, 0), Vector3(54.0, 0.14, 104.0), Basis.IDENTITY, _drum)
	_lump(frame, "field", Vector3(0, 0.15, 0), Vector3(43.0, 0.13, 94.0), Basis.IDENTITY, _drum)
	for stripe in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		_lump(frame, "turf light", Vector3(0, 0.215, stripe), Vector3(34, 0.018, 3.75))
	for a in 32:
		var start := Vector2.from_angle(TAU * float(a) / 32.0)
		var end := Vector2.from_angle(TAU * float(a + 1) / 32.0)
		for lane in [0.87, 0.91, 0.95, 0.99]:
			var from := Vector3(start.x * 27.0 * lane, 0.156, start.y * 52.0 * lane)
			var to := Vector3(end.x * 27.0 * lane, 0.156, end.y * 52.0 * lane)
			var basis := Basis.looking_at(from.direction_to(to))
			_lump(frame, "cream", from.lerp(to, 0.5), Vector3(0.075, 0.025, from.distance_to(to) + 0.04), basis)
	for x in [-22.2, 22.2]:
		_lump(frame, "iron", Vector3(x, 3.0, 39.2), Vector3(0.22, 6.0, 0.22))
		_lump(frame, "amber lamp", Vector3(x, 6.1, 39.2), Vector3(1.1, 0.38, 0.72))
	_sign(frame, "RANKIN TRACK & FIELD", Vector3(24.7, 2.56, 12.7), Vector3.RIGHT, 0.026, "white")
	_reservations.append(_footprint(frame, Vector2(54, 104)))


func _residence(title: String, z: float, south: bool) -> void:
	# The dorms' paired wings and sunken courts follow the mapped footprint.
	var root := Transform3D(Basis.IDENTITY, Vector3(-387.0, 0, z))
	var direction := 1.0 if south else -1.0
	var roof := 10.5
	for wing: float in [-1.0, 1.0]:
		_lump(root, "brick", Vector3(wing * 25.0, roof * 0.50, 0), Vector3(8.4, roof, 65))
		_lump(root, "cream", Vector3(wing * 25.0, roof - 0.12, 0), Vector3(8.7, 0.36, 65.2))
		_lump(root, "concrete", Vector3(wing * 25.0, 0.32, 0), Vector3(8.6, 0.6, 65.2))
		if wing == -direction:
			# A temporary platform widens this original wing for two lanes of racing.
			_lump(root, "iron", Vector3(wing * 25.0, roof + 0.11, 0), Vector3(20.2, 0.50, 66.2))
			_lump(root, "parking", Vector3(wing * 25.0, roof + 0.40, 0), Vector3(20.0, 0.14, 66.0))
			for bay in 7:
				var along := (bay - 3) * 8.55
				_lump(root, "iron", Vector3(wing * 25.0, roof - 0.55, along), Vector3(20.05, 0.34, 0.28))
				for side: float in [-1.0, 1.0]:
					var brace := Basis(Vector3.BACK, side * -0.83)
					_lump(root, "iron", Vector3(wing * 25.0 + side * 7.7, roof - 2.19, along),
						Vector3(0.22, 6.4, 0.25), brace)
		for level in range(1, 5):
			for bay in 20:
				var at := Vector3(wing * 29.25, level * 2.10 + 0.6, -29.8 + bay * 3.13)
				_lump(root, "brick trim", at, Vector3(0.10, 1.63, 1.92))
				_lump(root, "lit glass" if (bay * 7 + level) % 13 < 3 else "glass", at + Vector3.RIGHT * wing * 0.08, Vector3(0.08, 1.21, 1.39))
				_lump(root, "dark glass", at + Vector3.RIGHT * wing * 0.13, Vector3(0.064, 1.20, 0.068))
			_lump(root, "cream", Vector3(wing * 29.21, level * 2.10 - 0.42, 0), Vector3(0.09, 0.12, 64.5))
		_lump(root, "dark glass", Vector3(wing * 25.0, 4.5, direction * 32.6), Vector3(4.1, 7.6, 0.15))
		_lump(root, "brick trim", Vector3(wing * 25.0, 4.5, direction * 32.74), Vector3(0.16, 7.6, 0.12))
	_lump(root, "brick", Vector3(0, roof * 0.46, 3.2 * direction), Vector3(43, roof * 0.92, 24.0))
	_lump(root, "cream", Vector3(0, roof * 0.92, 3.2 * direction), Vector3(43.35, 0.3, 24.42))
	for bay in range(-8, 9):
		_lump(root, "glass", Vector3(bay * 2.35, 4.8, 15.28 * direction), Vector3(1.37, 6.1, 0.1))
	_lump(root, "onyx", Vector3(0, 2.7, 18.2 * direction), Vector3(12.2, 0.48, 5.8))
	_lump(root, "concrete", Vector3(0, 0.13, 24.4 * direction), Vector3(17.6, 0.28, 14.5))
	_sign(root, title, Vector3(0, 3.7, 15.38 * direction), Vector3.BACK * direction, 0.021, "cream")
	_reservations.append(Rect2(-418.0, z - 33.0, 62.0, 66.0))


func _wiley_stage() -> void:
	var frame := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-467.0, 0, -106.4))
	_lump(frame, "concrete", Vector3(0, 0.45, 0), Vector3(15.0, 0.9, 8.6))
	_lump(frame, "onyx", Vector3(0, 2.9, -3.8), Vector3(15.0, 4.5, 0.52))
	_lump(frame, "jade", Vector3(0, 5.17, 0), Vector3(15.0, 0.34, 8.65))
	for side: float in [-1.0, 1.0]:
		_lump(frame, "iron", Vector3(side * 7.05, 3, 3.7), Vector3(0.34, 4.5, 0.34))
		_lump(frame, "onyx", Vector3(side * 6.0, 2.54, 2.67), Vector3(1.3, 3.2, 1.35))
		for woofer in range(3):
			_lump(frame, "iron", Vector3(side * 6.0, 1.7 + woofer * 0.76, 3.4), Vector3(0.83, 0.65, 0.10))
	_stage_origin = frame * Vector3(0, 1.05, 1.4)
	_stage_axis = frame.basis.x
	for index in 11:
		var bar := MeshInstance3D.new()
		bar.mesh = _box_mesh
		bar.material_override = _material("mint lamp" if index % 3 else "amber lamp")
		bar.scale = Vector3(0.24, 1.0, 0.24)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
		_shelf_nodes.append(bar)
	_sign(frame, "WILEY LIVE", Vector3(0, 5.24, 4.43), Vector3.BACK, 0.030, "white")
	_reservations.append(_footprint(frame, Vector2(17.0, 10.0)))
	for index in 18:
		var p := Vector3(_seed.randf_range(-6.1, 6.1), 0, _seed.randf_range(5.1, 12.7))
		_person(frame, p, index, index % 3 == 0)


func _stadium(data: Dictionary, at: Vector2, angle: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, -angle), Vector3(at.x, 0, at.y))
	_field(frame)
	_stadium_warmups(frame)
	_stands(frame)
	_stadium_front(frame)
	_scoreboard(frame)
	_athletic_district(frame)
	_ticket_plaza(frame, data)
	_stadium_plaza_shelter(frame.translated_local(Vector3(-80, 0, -137)), "PEP RALLY TERRACE", "gold")
	var south_walk := frame * Transform3D(Basis(Vector3.UP, PI), Vector3(-27, 0, 146))
	_stadium_plaza_shelter(south_walk, "GAME DAY SHUTTLE", "onyx")
	_stadium_concourse(frame)
	_reservations.append(_footprint(frame, Vector2(157.0, 223.0)))
	_course_market(data, _stadium_marker(frame, -91, -12), 1.0, "TAILGATE ROW", "gold", 4)
	_course_market(data, _stadium_marker(frame, 54, -110), 1.0, "BOILER ALLEY", "red", 3)
	_course_market(data, _stadium_marker(frame, 89, 35), 1.0, "STUDENT GATE", "onyx", 3)
	_gantry(data, _stadium_marker(frame, -84, -53), "ROSS–ADE DRIVE", "gold")
	for x in [-66.0, 66.0]:
		for z in [-64.0, 59.0]:
			_floodlight(frame, x, z)
	for x: float in [-33.0, -18.0, 0.0, 18.0, 33.0]:
		_flag(frame, Vector3(x, 0, 117.8), "gold" if int(x) % 2 else "onyx", 1.2)


func _athletic_district(frame: Transform3D) -> void:
	# The west side opens toward the Purdue athletic grounds. Give the first
	# straight a layered tailgate, a practice field, and a visible campus edge.
	_parking(frame, Vector2(-119, -21), Vector2(42, 131))
	_clubhouse(frame, Vector2(-196, 2), Vector2(30, 78), 10.5, "BOILERMAKER GOLF")
	_clubhouse(frame, Vector2(-220, -71), Vector2(31, 51), 14.0, "PERFORMANCE FIELDHOUSE")
	var practice := frame.translated_local(Vector3(-165, 0, -54))
	_lump(practice, "practice turf", Vector3(0, 0.095, 0), Vector3(46, 0.18, 102))
	_lump(practice, "putting green", Vector3(-2, 0.19, -31), Vector3(21, 0.08, 24), Basis.IDENTITY, _drum)
	_lump(practice, "bunker", Vector3(14, 0.17, -20), Vector3(12.3, 0.075, 7.2), Basis.IDENTITY, _drum)
	for lane in 6:
		var x := -17.5 + lane * 7.0
		_lump(practice, "end turf", Vector3(x, 0.21, 31), Vector3(5.6, 0.08, 7.4))
		_lump(practice, "concrete", Vector3(x, 0.24, 36), Vector3(6.8, 0.10, 1.35))
		_flag(practice, Vector3(x, 0, -17 - lane % 3 * 9), "gold", 0.96)
		_person(practice, Vector3(x, 0.19, 32.4), lane + 4, lane % 2 == 0)
	for z: float in [-48.0, -29.0, -10.0, 9.0, 28.0, 47.0]:
		_lump(practice, "iron", Vector3(22.8, 3.1, z), Vector3(0.16, 6.2, 0.16))
	_lump(practice, "iron", Vector3(22.8, 6.0, 0), Vector3(0.09, 0.09, 97.0))
	_sign(practice, "DRIVING PRACTICE", Vector3(21.3, 2.7, 39), Vector3.RIGHT, 0.023, "white")
	_reservations.append(_footprint(practice, Vector2(47, 104)))

	# From the north turn, the two Purdue training buildings and Mackey's
	# round roof provide the next three landmarks in the distance.
	_clubhouse(frame, Vector2(141, -73), Vector2(66, 72), 17.0, "FOOTBALL PERFORMANCE COMPLEX")
	_clubhouse(frame, Vector2(132, 17), Vector2(39, 66), 12.6, "BREES STUDENT-ATHLETE CENTER")
	_mackey_arena(frame, Vector2(118, 109))
	_parking(frame, Vector2(41, -139), Vector2(97, 25))
	_parking(frame, Vector2(-133, 63), Vector2(38, 37))
	for z: float in [-94.0, -76.0, -58.0, -36.0, -14.0, 9.0, 29.0, 48.0, 65.0]:
		_boulevard_lamp(frame, Vector3(-100.2, 0, z), Vector3.RIGHT)
		_boulevard_lamp(frame, Vector3(101.2, 0, z), Vector3.LEFT)
		if int(z) % 3 != 0:
			_tree(frame * Vector3(-144.0, 0, z + 3.0), 2.4)
			_tree(frame * Vector3(104.0, 0, z + 5.0), 1.1)
	for x: float in [-82.0, -62.0, -42.0, -22.0, 1.0, 24.0, 47.0, 73.0]:
		_boulevard_lamp(frame, Vector3(x, 0, -126.5), Vector3.BACK)
		_tree(frame * Vector3(x, 0, -157.0), 2.1)
	_reservations.append(_footprint(frame.translated_local(Vector3(0, 0, -126.5)), Vector2(170, 2.5)))


func _ticket_plaza(frame: Transform3D, data: Dictionary) -> void:
	var kiosk := frame.translated_local(Vector3(-38.0, 0.0, -139.6))
	_lump(kiosk, "concrete", Vector3(0, 0.05, 0), Vector3(40.0, 0.16, 19.2))
	_lump(kiosk, "brick", Vector3(0, 2.03, -3.8), Vector3(22.4, 4.0, 6.3))
	_lump(kiosk, "onyx", Vector3(0, 4.04, -2.5), Vector3(24.5, 0.45, 10.3))
	_lump(kiosk, "gold", Vector3(0, 3.74, 2.62), Vector3(24.5, 0.33, 0.14))
	_sign(kiosk, "ROSS–ADE TICKET PLAZA", Vector3(0, 4.34, 2.76), Vector3.BACK, 0.036, "gold")
	for bay in range(-2, 3):
		var x := bay * 4.15
		_lump(kiosk, "dark glass", Vector3(x, 2.18, -0.57), Vector3(2.72, 1.84, 0.21))
		_lump(kiosk, "cream", Vector3(x, 1.31, -0.39), Vector3(2.87, 0.13, 0.49))
		_lump(kiosk, "amber lamp", Vector3(x, 3.54, 1.7), Vector3(2.62, 0.14, 0.21))
		for visitor in 3:
			_person(kiosk, Vector3(x - 0.65 + visitor * 0.57, 0.10, 1.54 + visitor * 1.18), bay + 3 + visitor,
				visitor == 0 and bay % 2 == 0)
	for side in [-1.0, 1.0]:
		_flag(kiosk, Vector3(side * 14.3, 0.12, 4.4), "gold" if side < 0 else "onyx", 1.35)
		_lump(kiosk, "concrete", Vector3(side * 17, 0.31, 0.3), Vector3(4.8, 0.58, 13.0))
		for index in 3:
			_tree(kiosk * Vector3(side * 17, 0.62, index * 4.0 - 3.65), 0.8)
	_reservations.append(_footprint(kiosk, Vector2(40, 19.2)))
	# Follow the outside of the bend from the tailgate into the ticket queues.
	var markers := [Vector2(-78, -93), Vector2(-71, -103), Vector2(-60, -110), Vector2(-48, -114)]
	for index in markers.size():
		var marker: Vector2 = markers[index]
		var walk := _track_frame(data, _stadium_marker(frame, marker.x, marker.y))
		walk = walk.translated_local(Vector3(-9.7, 0, 0))
		walk.origin.y = 0.0
		if not _clear_of_road(walk * Vector3(0, 0, -5.4), 2.0) or not _clear_of_road(walk * Vector3(0, 0, 5.4), 2.0):
			continue
		_lump(walk, "concrete", Vector3(0, 0.07, 0), Vector3(4.55, 0.17, 12.3))
		_lump(walk, "brick trim", Vector3(-2.03, 0.18, 0), Vector3(0.44, 0.08, 12.3))
		_lump(walk, "concrete", Vector3(-2.53, 0.42, -1.3), Vector3(1.3, 0.79, 4.6))
		for plant in 3:
			_lump(walk, "leaf light", Vector3(-2.52, 0.91, -2.8 + plant * 1.47), Vector3(1.16, 0.83, 1.61),
				Basis.IDENTITY, _crown_mesh)
		_person(walk, Vector3(-0.95, 0.18, 2.15), index + 6, index % 2 == 0)
		_person(walk, Vector3(0.56, 0.18, 3.88), index + 4, index % 3 == 0)
		_reservations.append(_footprint(walk, Vector2(7.1, 12.7)))
	for index in 12:
		var x := -117.0 + index * 6.6
		_tree(frame * Vector3(x, 0, -158.0 - float(index % 3) * 3.9), 1.1 + float(index % 4) * 0.5)


func _stadium_plaza_shelter(frame: Transform3D, title: String, canopy: String) -> void:
	_lump(frame, "concrete", Vector3(0, 0.12, 0), Vector3(29.0, 0.28, 17.0))
	_lump(frame, "brick", Vector3(0, 0.26, 1.65), Vector3(24.0, 0.22, 12.7))
	_lump(frame, "brick", Vector3(0, 0.52, -2.9), Vector3(19.4, 0.8, 10.5))
	_lump(frame, "cream", Vector3(0, 0.94, -2.9), Vector3(19.6, 0.16, 10.7))
	_lump(frame, "onyx", Vector3(0.0, 4.7, -3.1), Vector3(20.2, 0.31, 9.9))
	_lump(frame, canopy, Vector3(0.0, 4.55, -2.8), Vector3(19.9, 0.35, 9.9))
	_sign(frame, title, Vector3(0, 4.94, 2.31), Vector3.BACK, 0.032, "gold")
	for column in range(-2, 3):
		var x := float(column) * 4.63
		for z: float in [-7.2, 1.95]:
			_lump(frame, "iron", Vector3(x, 2.79, z), Vector3(0.20, 3.59, 0.24))
			_lump(frame, "concrete", Vector3(x, 1.07, z), Vector3(0.48, 0.22, 0.49))
		_lump(frame, "amber lamp", Vector3(x, 4.32, -1.25), Vector3(1.25, 0.07, 0.22))
		_lump(frame, "wood", Vector3(x, 1.43, -3.5), Vector3(2.28, 0.25, 0.72))
		_person(frame, Vector3(x - 0.65, 1.02, -1.62), column + 2, column % 3 == 0)
		_person(frame, Vector3(x + 0.79, 0.34, 4.81), column + 4, column % 2 != 0)
	for side: float in [-1.0, 1.0]:
		_flag(frame, Vector3(side * 12.1, 0.33, 5.47), "gold", 1.28)
		_tree(frame * Vector3(side * 12.8, 0.37, -2.76), 1.4)
	_reservations.append(_footprint(frame, Vector2(30.0, 18.0)))


func _stadium_concourse(frame: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		for index in 10:
			var bay := frame.translated_local(Vector3(side * 77.0, 0, -61.0 + index * 11.5))
			if not _clear_of_road(bay.origin, 2.9):
				continue
			_lump(bay, "concrete", Vector3(0, 0.073, 0), Vector3(4.8, 0.12, 11.25))
			_lump(bay, "brick trim", Vector3(side * 1.85, 0.14, 0), Vector3(0.43, 0.05, 11.25))
			_lump(bay, "wood", Vector3(-side * 1.12, 0.55, -1), Vector3(0.61, 0.16, 2.55))
			_lump(bay, "onyx", Vector3(-side * 1.12, 0.28, -1), Vector3(0.28, 0.43, 2.13))
			_person(bay, Vector3(-0.5, 0.14, -3.25), index + int(side) + 2, index % 3 == 0)
			_person(bay, Vector3(0.45, 0.14, 3.15), index + 4, index % 4 == 0)


func _parking(frame: Transform3D, center: Vector2, size: Vector2) -> void:
	var lot := frame.translated_local(Vector3(center.x, 0, center.y))
	_lump(lot, "parking", Vector3(0, 0.045, 0), Vector3(size.x, 0.09, size.y))
	var parallel := size.x > size.y
	var axis := Vector3.RIGHT if parallel else Vector3.BACK
	var across := Vector3.BACK if parallel else Vector3.RIGHT
	var length := size.x if parallel else size.y
	var count := floori((length - 5.0) / 4.5)
	for row: float in [-1.0, 1.0]:
		for slot in count:
			var at := axis * ((slot - float(count - 1) * 0.5) * 4.5)
			at += across * row * (6.1 if parallel else 11.0)
			var stall_size := Vector3(0.14, 0.034, 5.4) if parallel else Vector3(5.4, 0.034, 0.14)
			_lump(lot, "cream", at + axis * 2.2 + Vector3.UP * 0.10, stall_size)
			if slot % 4 != 1:
				var facing := -across * row
				var car := lot * Transform3D(Basis.looking_at(facing), at)
				_parked_car(car, CROWD[(slot + int(row) + CROWD.size()) % CROWD.size()], slot % 4 == 0)
			elif slot % 6 == 1:
				var party := lot.translated_local(at)
				_lump(party, "gold", Vector3(0, 2.45, 0), Vector3(3.6, 0.32, 3.8))
				for x: float in [-1.65, 1.65]:
					for z: float in [-1.75, 1.75]:
						_lump(party, "iron", Vector3(x, 1.22, z), Vector3(0.10, 2.4, 0.10))
				_lump(party, "wood", Vector3(0, 0.85, 0), Vector3(1.6, 0.18, 1.12))
				_person(party, Vector3(-0.9, 0.1, 0.85), slot, true)
				_person(party, Vector3(1.2, 0.1, 0.31), slot + 2, false)
	_reservations.append(_footprint(lot, size))


func _parked_car(frame: Transform3D, color: String, pickup: bool) -> void:
	_lump(frame, color, Vector3(0, 0.58, 0), Vector3(2.03, 0.56, 4.36))
	_lump(frame, "dark glass", Vector3(0, 1.10, -0.16 if pickup else 0.0), Vector3(1.70, 0.58, 1.55 if pickup else 2.17))
	_lump(frame, color, Vector3(0, 1.43, -0.12 if pickup else 0.0), Vector3(1.55, 0.14, 1.40 if pickup else 1.74))
	_lump(frame, "iron", Vector3(0, 0.45, 2.12), Vector3(2.12, 0.16, 0.26))
	for side: float in [-1.0, 1.0]:
		_lump(frame, "cream", Vector3(side * 0.75, 0.69, -2.20), Vector3(0.43, 0.17, 0.08))
		_lump(frame, "red", Vector3(side * 0.76, 0.70, 2.20), Vector3(0.42, 0.16, 0.08))
		for axle: float in [-1.35, 1.35]:
			_lump(frame, "onyx", Vector3(side * 1.02, 0.37, axle), Vector3(0.37, 0.69, 0.69), Basis.IDENTITY, _crown_mesh)


func _clubhouse(frame: Transform3D, center: Vector2, size: Vector2, height: float, title: String) -> void:
	var block := frame.translated_local(Vector3(center.x, 0, center.y))
	_lump(block, "brick", Vector3(0, height * 0.5, 0), Vector3(size.x, height, size.y))
	_lump(block, "concrete", Vector3(0, height, 0), Vector3(size.x + 0.7, 0.52, size.y + 0.7))
	_lump(block, "onyx", Vector3(0, height - 0.90, 0), Vector3(size.x + 0.11, 0.44, size.y + 0.11))
	var face := -signf(center.x)
	var facade := size.x * face * 0.5
	var bays := floori(size.y / 5.9)
	for bay in bays:
		var z := (bay - float(bays - 1) * 0.5) * 5.9
		_lump(block, "concrete", Vector3(facade + face * 0.2, height * 0.5, z + 2.80), Vector3(0.62, height, 0.55))
		for level in range(1, floori(height / 3.4)):
			_lump(block, "lit glass" if (bay + level) % 5 == 3 else "glass",
				Vector3(facade + face * 0.13, level * 3.20, z), Vector3(0.20, 2.08, 4.61))
	_lump(block, "dark glass", Vector3(facade + face * 0.16, 1.85, 0), Vector3(0.30, 3.78, 12.2))
	_lump(block, "onyx", Vector3(facade + face, 4.2, 0), Vector3(2.5, 0.58, 15.4))
	_sign(block, title, Vector3(facade + face * 2.34, 4.24, 0), Vector3.RIGHT * face, 0.025, "gold")
	_reservations.append(_footprint(block, size + Vector2(1.2, 1.2)))


func _mackey_arena(frame: Transform3D, center: Vector2) -> void:
	var arena := frame.translated_local(Vector3(center.x, 0, center.y))
	_lump(arena, "brick", Vector3(0, 5.0, 0), Vector3(57, 10.0, 57), Basis.IDENTITY, _drum)
	_lump(arena, "concrete", Vector3(0, 8.8, 0), Vector3(58.0, 1.12, 58.0), Basis.IDENTITY, _drum)
	_lump(arena, "iron", Vector3(0, 8.65, 0), Vector3(59.0, 14.2, 59.0), Basis.IDENTITY, _crown_mesh)
	for bay in 22:
		var angle := TAU * bay / 22.0
		var column := Transform3D(Basis(Vector3.UP, angle), Vector3(sin(angle) * 28.6, 0, cos(angle) * 28.6))
		_lump(arena * column, "concrete", Vector3(0, 4.31, 0), Vector3(0.83, 8.62, 0.67))
		_lump(arena * column, "glass", Vector3(3.73, 4.1, 0), Vector3(4.4, 4.0, 0.29))
	_sign(arena, "MACKEY ARENA", Vector3(-29.1, 8.14, -3.7), Vector3.LEFT, 0.041, "gold")
	_reservations.append(_footprint(arena, Vector2(59, 59)))


func _boulevard_lamp(frame: Transform3D, point: Vector3, toward: Vector3) -> void:
	var scenery := frame * Transform3D(Basis.looking_at(toward, Vector3.UP, true), point)
	_lump(scenery, "iron", Vector3(0, 2.87, 0), Vector3(0.13, 5.74, 0.13))
	_lump(scenery, "iron", Vector3(0, 5.67, 0.64), Vector3(0.14, 0.12, 1.42))
	_lump(scenery, "amber lamp", Vector3(0, 5.54, 1.21), Vector3(0.54, 0.22, 0.40))
	_stadium_banner(scenery.translated_local(Vector3(0, 1.72, 0.18)), "onyx" if int(point.z) % 2 == 0 else "gold")


func _stadium_banner(frame: Transform3D, color: String) -> void:
	_lump(frame, "iron", Vector3(0, 2.67, 0), Vector3(1.8, 0.075, 0.09))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.60, 2.38)
	mesh.subdivide_width = 5
	mesh.subdivide_depth = 8
	mesh.orientation = PlaneMesh.FACE_Z
	var material := ShaderMaterial.new()
	material.shader = FLAGS
	material.set_shader_parameter("field", COLORS[color])
	material.set_shader_parameter("trim", COLORS.cream)
	material.set_shader_parameter("phase", frame.origin.z * 0.31)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.transform = frame.translated_local(Vector3(0, 1.46, 0))


func _clear_of_road(position: Vector3, padding: float) -> bool:
	var plan := Vector2(position.x, position.z)
	for index in _road.size():
		var next := (index + 1) % _road.size()
		var a := Vector2(_road[index].x, _road[index].z)
		var b := Vector2(_road[next].x, _road[next].z)
		var closest := Geometry2D.get_closest_point_to_segment(plan, a, b)
		var radius := maxf(_widths[index], _widths[next]) + padding
		if plan.distance_squared_to(closest) < radius * radius:
			return false
	return true


func _field(frame: Transform3D) -> void:
	_lump(frame, "field", Vector3(0, 0.07, 0), Vector3(56, 0.13, 115))
	for band in range(10):
		var center := float(band - 4.5) * 9.2
		if band % 2 == 0:
			_lump(frame, "turf light", Vector3(0, 0.145, center), Vector3(43.0, 0.02, 9.18))
		_lump(frame, "white", Vector3(0, 0.17, center - 4.6), Vector3(43.0, 0.025, 0.105))
		for mark in range(1, 5):
			for lane: float in [-18.8, -6.8, 6.8, 18.8]:
				_lump(frame, "white", Vector3(lane, 0.17, center - 4.6 + mark * 1.84), Vector3(0.55, 0.024, 0.09))
	for side: float in [-1.0, 1.0]:
		_lump(frame, "end turf", Vector3(0, 0.146, side * 50.6), Vector3(43.0, 0.023, 9.15))
		_lump(frame, "white", Vector3(0, 0.17, side * 55.2), Vector3(43.15, 0.025, 0.18))
		_lump(frame, "white", Vector3(side * 21.55, 0.17, 0), Vector3(0.18, 0.025, 110.4))
		var end := _sign(frame, "BOILERMAKERS" if side > 0 else "PURDUE", Vector3(0, 0.19, side * 50.5), Vector3.UP, 0.089, "gold")
		end.rotation.y += PI if side > 0 else 0.0
		_lump(frame, "gold", Vector3(0, 1.3, side * 55.9), Vector3(0.19, 2.60, 0.19))
		_lump(frame, "gold", Vector3(0, 2.7, side * 55.9), Vector3(5.65, 0.17, 0.17))
		for post: float in [-1.0, 1.0]:
			_lump(frame, "gold", Vector3(post * 2.75, 4.9, side * 55.9), Vector3(0.17, 4.4, 0.17))
	_sign(frame, "P", Vector3(0, 0.20, 0), Vector3.UP, 0.180, "gold")


func _stadium_warmups(frame: Transform3D) -> void:
	_warmup_lane = frame
	var gold := _material("gold")
	var white := _material("white")
	var iron := _material("onyx")
	var pads := _material("cream")
	for index in 6:
		var runner := Node3D.new()
		runner.name = "Pregame warmup runner"
		add_child(runner)
		_warmup_runners.append(runner)
		var uniform := gold if index < 3 else white
		_stadium_runner_part(runner, Vector3(0, 1.01, 0), Vector3(0.70, 0.51, 0.43), uniform)
		_stadium_runner_part(runner, Vector3(0, 1.55, -0.03), Vector3(0.34, 0.40, 0.39), gold)
		_stadium_runner_part(runner, Vector3(0, 1.51, -0.23), Vector3(0.32, 0.12, 0.12), pads)
		for side: float in [-1.0, 1.0]:
			_stadium_runner_part(runner, Vector3(side * 0.17, 0.45, side * 0.12), Vector3(0.22, 0.69, 0.21), iron)
			_stadium_runner_part(runner, Vector3(side * 0.44, 0.95, -side * 0.17), Vector3(0.19, 0.53, 0.21), uniform)
	for side: float in [-1.0, 1.0]:
		for index in 7:
			var z := -24.0 + index * 8.0
			_lump(frame, "orange", Vector3(side * 24.5, 0.20, z), Vector3(0.27, 0.32, 0.27), Basis.IDENTITY, _drum)
			if index % 2 == 0:
				_person(frame, Vector3(side * 24.95, 0.1, z + 1.2), index + 2, index % 3 == 0)


func _stadium_runner_part(runner: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = _box_mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	runner.add_child(part)
	part.position = at
	part.scale = size


func _stands(frame: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		for row in range(7):
			_bleacher_line(frame, side, row, false)
		for row in range(14):
			_bleacher_line(frame, side, row, true)
		_lump(frame, "brick", Vector3(side * 72, 5.9, -1.5), Vector3(1.5, 11.8, 156))
		_lump(frame, "iron", Vector3(side * 72, 11.9, -1.5), Vector3(1.65, 0.66, 156))
		for column in range(-6, 7):
			var z := column * 11.5
			_lump(frame, "concrete", Vector3(side * 72.75, 5.8, z), Vector3(0.75, 11.8, 0.58))
			_lump(frame, "dark glass", Vector3(side * 72.76, 6.3, z + 3.45), Vector3(0.19, 2.5, 4.6))
			_lump(frame, "onyx", Vector3(side * 72.82, 1.48, z + 3.7), Vector3(0.32, 2.9, 3.3))
			_lump(frame, "brick trim", Vector3(side * 72.96, 3.02, z + 3.7), Vector3(0.44, 0.35, 3.75))
			_lump(frame, "amber lamp", Vector3(side * 73.06, 3.6, z + 3.7), Vector3(0.24, 0.39, 0.56))
			if column % 3 == 0:
				var banner := Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * 73.6, 4.8, z - 0.62))
				_stadium_banner(frame * banner, "gold" if column % 2 == 0 else "onyx")
		for row in range(8):
			_end_row(frame, side, row, false)
		for row in range(9):
			_end_row(frame, side, row, true)
	# Original west press box and dark ribbon windows above the seating.
	for x: float in [-1.0, 1.0]:
		var west := x < 0
		_lump(frame, "concrete", Vector3(x * 66.9, 13.25, -4), Vector3(8.6, 3.5, 88.0))
		_lump(frame, "onyx", Vector3(x * 66.8, 15.7, -4), Vector3(10.8, 0.52, 90.3))
		for level in range(2):
			for bay in range(16):
				_lump(frame, "dark glass", Vector3(x * 62.52, 12.5 + level * 1.57, -44.2 + bay * 5.30), Vector3(0.14, 1.30, 4.89))
		if west:
			_sign(frame, "PURDUE  •  ROSS–ADE STADIUM", Vector3(-62.3, 15.8, -2), Vector3.RIGHT, 0.067, "gold")


func _bleacher_line(frame: Transform3D, side: float, row: int, high: bool) -> void:
	var x := (50.4 + row * 1.44 if high else 27.4 + row * 1.60) * side
	var y := 4.55 + row * 0.53 if high else 0.58 + row * 0.39
	var sections := 6 if high else 5
	var span := 22.7 if high else 17.4
	for section in sections:
		var z := (section - float(sections - 1) * 0.5) * span - 2.0
		var seat_color := "gold" if section % 3 == 1 else "iron"
		_bleacher_span(frame, Vector3(x, y, z), span - 0.94, false, seat_color)
		for index in (11 if high else 8):
			var seat_z := z + (index - (5.0 if high else 3.5)) * 1.83
			if _seed.randf() < (0.68 if high else 0.78):
				_person(frame, Vector3(x, y + 0.11, seat_z), index + row * 5 + section * 6, _seed.randf() < 0.07, true)


func _end_row(frame: Transform3D, side: float, row: int, high: bool) -> void:
	var z := side * ((83.4 if high else 56.7) + row * (1.47 if high else 1.28))
	var y := 4.7 + row * 0.59 if high else 0.48 + row * 0.34
	for section in range(-2, 3):
		# Separate player tunnels pass through paired south vomitories.
		if side > 0 and (section == -1 or section == 1):
			continue
		var x := section * 14.4
		_bleacher_span(frame, Vector3(x, y, z), 13.3, true, "iron" if section % 2 else "gold")
		for index in 7:
			if _seed.randf() < 0.74:
				_person(frame, Vector3(x + (index - 3) * 1.71, y + 0.09, z), row * 5 + index, false, true)


func _bleacher_span(frame: Transform3D, center: Vector3, length: float, across: bool, color: String) -> void:
	var axis := Vector3.RIGHT if across else Vector3.BACK
	var normal := Vector3.BACK if across else Vector3.RIGHT
	var modules := ceili(length / 2.2)
	var step := length / modules
	var begin := -1
	for index in range(modules + 1):
		var offset := (index - (modules - 1) * 0.5) * step
		var at := center + axis * offset
		var open := index < modules and _clear_of_road(frame * at, 1.27)
		if open and begin < 0:
			begin = index
		if open or begin < 0:
			continue
		var span := (index - begin) * step
		var middle := center + axis * ((begin + index - modules) * step * 0.5)
		_lump(frame, "concrete", middle - Vector3.UP * 0.24,
			axis * span + normal * 1.48 + Vector3.UP * 0.48)
		_lump(frame, color, middle + Vector3.UP * 0.07,
			axis * (span - 0.18) + normal * 1.04 + Vector3.UP * 0.17)
		begin = -1


func _stadium_front(frame: Transform3D) -> void:
	var wall_y := 4.26
	for side: float in [-1.0, 1.0]:
		_lump(frame, "brick", Vector3(side * 43, 5.6, 88), Vector3(38, 11.2, 4.5))
		_lump(frame, "onyx", Vector3(side * 43, 10.98, 90.33), Vector3(36, 0.72, 0.39))
		for bay in range(5):
			var x := side * (29 + bay * 6.6)
			_lump(frame, "glass", Vector3(x, 5.5, 90.33), Vector3(3.8, 3.2, 0.22))
			_lump(frame, "cream", Vector3(x, 7.28, 90.46), Vector3(4.4, 0.22, 0.19))
		_lump(frame, "concrete", Vector3(side * 13.5, 7.12, 88), Vector3(17.4, 0.68, 10.6))
		_lump(frame, "onyx", Vector3(side * 13.5, 6.75, 93.48), Vector3(17.4, 0.85, 0.68))
		_lump(frame, "onyx", Vector3(side * 13.5, 6.75, 82.52), Vector3(17.4, 0.85, 0.68))
		_camera_roof(frame, Vector3(side * 13.5, 7.12, 88), Vector3(17.4, 0.68, 11.65))
		_sign(frame, "EXIT  •  GATE B" if side < 0 else "BOWL ENTRY  •  GATE A",
			Vector3(side * 13.5, 6.77, 93.86), Vector3.BACK, 0.023, "white")
		_sign(frame, "EXIT TO ROSS ADE DRIVE" if side < 0 else "GATE A",
			Vector3(side * 13.5, 6.77, 82.16), Vector3.FORWARD, 0.023, "white")
		for edge: float in [-1.0, 1.0]:
			_lump(frame, "concrete", Vector3(side * 13.5 + edge * 8.34, wall_y * 0.78, 88), Vector3(0.67, wall_y * 1.55, 10.5))
		for z in [84.0, 88.2, 92.4]:
			_lump(frame, "amber lamp", Vector3(side * 13.5, 6.71, z), Vector3(5.3, 0.11, 0.21))
		var lamp := OmniLight3D.new()
		lamp.light_color = COLORS["amber lamp"]
		lamp.light_energy = 1.2
		lamp.omni_range = 9.0
		add_child(lamp)
		lamp.position = frame * Vector3(side * 13.5, 6.6, 88)
	_lump(frame, "brick", Vector3(0, 4.9, 88), Vector3(9.6, 9.8, 4.5))
	_lump(frame, "onyx", Vector3(0, 9.4, 90.33), Vector3(12.4, 0.61, 0.45))
	_lump(frame, "gold", Vector3(0, 10.45, 89.3), Vector3(0.28, 2.1, 0.28))
	_sign(frame, "ROSS–ADE", Vector3(0, 8.62, 90.62), Vector3.BACK, 0.034, "gold")
	_sign(frame, "1924", Vector3(0, 6.85, 90.62), Vector3.BACK, 0.025, "cream")


func _camera_roof(frame: Transform3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Gate camera ceiling"
	body.collision_layer = CAMERA_LAYER
	body.collision_mask = 0
	var ceiling := BoxShape3D.new()
	ceiling.size = size
	var collision := CollisionShape3D.new()
	collision.shape = ceiling
	body.add_child(collision)
	add_child(body)
	body.transform = frame * Transform3D(Basis.IDENTITY, at)


func _scoreboard(frame: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		_lump(frame, "iron", Vector3(side * 14.55, 6.0, -93), Vector3(1.55, 12.0, 1.8))
	_lump(frame, "onyx", Vector3(0, 12.75, -93), Vector3(33, 10.8, 2.4))
	_lump(frame, "gold", Vector3(0, 18.22, -93), Vector3(33.6, 0.37, 2.6))
	_lump(frame, "score tile", Vector3(0, 13.0, -91.69), Vector3(29.4, 6.6, 0.21))
	for column in range(28):
		var x := -13.5 + column
		_lump(frame, "iron", Vector3(x, 13.0, -91.55), Vector3(0.06, 6.50, 0.08))
	_sign(frame, "PURDUE FOOTBALL", Vector3(0, 17.16, -91.67), Vector3.BACK, 0.051, "cream")
	_score = _sign(frame, GAME_TICKER[0], Vector3(0, 13.4, -91.37), Vector3.BACK, 0.075, "amber lamp")
	_sign(frame, "WEST LAFAYETTE  •  INDIANA", Vector3(0, 10.8, -91.40), Vector3.BACK, 0.036, "white")
	_sign(frame, "ROSS–ADE STADIUM", Vector3(0, 13.7, -94.26), Vector3.FORWARD, 0.073, "gold")


func _floodlight(frame: Transform3D, x: float, z: float) -> void:
	_lump(frame, "iron", Vector3(x, 11, z), Vector3(0.63, 22, 0.62))
	_lump(frame, "onyx", Vector3(x, 21.9, z), Vector3(1.65, 2.35, 6.5))
	for row in 3:
		for column in range(-4, 5):
			_lump(frame, "amber lamp", Vector3(x - signf(x) * 0.86, 21.25 + row * 0.68, z + column * 0.61), Vector3(0.12, 0.48, 0.49))


func _course_market(data: Dictionary, target: Vector2, side: float, title: String, color: String, count: int) -> void:
	var frame := _track_frame(data, target)
	var local := frame.translated_local(Vector3(side * 13.1, 0, 0))
	local.origin.y = 0.0
	_lump(local, "concrete", Vector3(0, 0.04, 0), Vector3(12, 0.15, count * 7.0 + 3.0))
	for site in count:
		var z := (site - (count - 1) * 0.5) * 7.0
		for x: float in [-2.1, 2.1]:
			for corner: float in [-2.6, 2.6]:
				_lump(local, "onyx", Vector3(x, 1.54, z + corner), Vector3(0.16, 3, 0.16))
		_lump(local, color, Vector3(0, 3.22, z), Vector3(4.85, 0.52, 6.05))
		_lump(local, "cream", Vector3(-side * 2.47, 2.96, z), Vector3(0.075, 0.26, 6.06))
		_lump(local, "wood", Vector3(-side * 0.70, 0.89, z), Vector3(0.76, 0.98, 4.58))
		_sign(local, title if site == 0 else ["GEAR", "CONCESSIONS", "CHECK IN"][site - 1], Vector3(-side * 2.53, 3.20, z),
			Vector3.LEFT * side, 0.014, "white")
		_flag(local, Vector3(0, 0, z + 2.94), color, 0.83)
		for visitor in 7:
			_person(local, Vector3(-side * _seed.randf_range(2.85, 5.05), 0, z + _seed.randf_range(-2.8, 2.8)), site * 6 + visitor, visitor % 4 == 0)
	_reservations.append(_footprint(local, Vector2(13.0, count * 7.0 + 3.0)))


func _gantry(data: Dictionary, target: Vector2, title: String, color: String) -> void:
	var frame := _track_frame(data, target)
	for side: float in [-1.0, 1.0]:
		_lump(frame, "onyx", Vector3(side * (_SITE_WIDTH * 0.5 + 1.55), 2.58, 0), Vector3(0.35, 5.15, 0.45))
		_lump(frame, color, Vector3(side * (_SITE_WIDTH * 0.5 + 1.55), 2.58, -0.25), Vector3(0.18, 4.55, 0.08))
	_lump(frame, "onyx", Vector3(0, 5.5, 0), Vector3(13.65, 1.05, 0.55))
	_lump(frame, color, Vector3(0, 5.99, 0), Vector3(13.8, 0.18, 0.6))
	_lump(frame, color, Vector3(0, 5.02, 0), Vector3(13.8, 0.18, 0.6))
	_sign(frame, title, Vector3(0, 5.5, 0.32), Vector3.BACK, 0.027, "white")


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


func _person(frame: Transform3D, at: Vector3, variation: int, arms_up: bool, seated := false) -> void:
	if seated:
		var position := frame * at
		if not _clear_of_road(position, 0.88):
			return
		stadium_spectators.append(position)
	var outfit: String = CROWD[posmod(variation, CROWD.size())]
	var skin := "person %d" % (variation % 3 + 1)
	var height := (0.81 if seated else 1.19) + _seed.randf_range(-0.13, 0.13)
	_lump(frame, outfit, at + Vector3.UP * (height - 0.13), Vector3(0.43, 0.52, 0.29))
	_lump(frame, skin, at + Vector3.UP * (height + 0.28), Vector3(0.26, 0.27, 0.26))
	_lump(frame, "soft shade", at + Vector3.UP * (height + 0.44), Vector3(0.28, 0.08, 0.27))
	if not seated:
		for side: float in [-1.0, 1.0]:
			_lump(frame, "onyx", at + Vector3(side * 0.12, 0.34, 0), Vector3(0.17, 0.63, 0.19))
	if arms_up:
		for side: float in [-1.0, 1.0]:
			_lump(frame, outfit, at + Vector3(side * 0.31, height + 0.14, 0), Vector3(0.13, 0.58, 0.15), Basis(Vector3.FORWARD, -side * 0.44))
			_lump(frame, skin, at + Vector3(side * 0.43, height + 0.44, 0), Vector3(0.13, 0.17, 0.13))


func _tree(at: Vector3, extra: float) -> void:
	_lump(Transform3D.IDENTITY, "wood", at + Vector3.UP * 1.94, Vector3(0.31, 3.85, 0.34))
	_lump(Transform3D.IDENTITY, "leaf", at + Vector3.UP * (3.5 + extra), Vector3(3.0, 4.35 + extra, 3.0), Basis.IDENTITY, _crown_mesh)
	_lump(Transform3D.IDENTITY, "leaf light", at + Vector3(0.54, 3.85 + extra, -0.32), Vector3(2.61, 3.10 + extra, 2.71), Basis.IDENTITY, _crown_mesh)


func _sidewalk(x: float, z: float, width: float, length: float) -> void:
	_lump(Transform3D.IDENTITY, "concrete", Vector3(x, 0.02, z), Vector3(width, 0.09, length))


func _track_frame(data: Dictionary, target: Vector2) -> Transform3D:
	var route: PackedVector3Array = data.route
	var best := INF
	var index := 0
	for candidate in route.size() - 1:
		var sample := route[candidate]
		var distance := Vector2(sample.x, sample.z).distance_squared_to(target)
		if distance < best:
			best = distance
			index = candidate
	var forward := (route[index + 1] - route[index]).slide(Vector3.UP).normalized()
	return Transform3D(Basis.looking_at(forward), route[index])


func _stadium_marker(frame: Transform3D, x: float, z: float) -> Vector2:
	var at := frame * Vector3(x, 0, z)
	return Vector2(at.x, at.z)


func _footprint(frame: Transform3D, size: Vector2) -> Rect2:
	var bounds := Rect2()
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := frame * Vector3(size.x * x * 0.5, 0, size.y * z * 0.5)
			var point := Vector2(at.x, at.z)
			if x < 0 and z < 0:
				bounds = Rect2(point, Vector2.ZERO)
			else:
				bounds = bounds.expand(point)
	return bounds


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
