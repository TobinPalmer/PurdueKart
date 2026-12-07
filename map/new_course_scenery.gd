extends Node3D
## Trackside architecture batched by finish and primitive for split screen.

const WATER := preload("res://map/floodway_water.gdshader")
const CoolingChannel := preload("res://map/cooling_channel.gd")
const FINISHES := {
	"concrete": [Color("#b7aa95"), 0.0, 0.82],
	"steel": [Color("#374b53"), 0.63, 0.46],
	"white": [Color("#e3e2d7"), 0.16, 0.63],
	"ochre": [Color("#edb24a"), 0.35, 0.46],
	"rust": [Color("#914f39"), 0.44, 0.7],
	"brick": [Color("#674039"), 0.0, 0.85],
	"cyan": [Color("#6bdae4"), 0.20, 0.30, 0.72],
	"amber": [Color("#ff8846"), 0.24, 0.38, 0.76],
	"blue": [Color("#465e8e"), 0.51, 0.48],
	"basalt": [Color("#515967"), 0.05, 0.91],
	"shale": [Color("#737881"), 0.06, 0.92],
	"clay": [Color("#7b7359"), 0.0, 0.91],
	"lichen": [Color("#828452"), 0.0, 0.89],
	"grass": [Color("#5c703d"), 0.0, 0.92],
	"reed": [Color("#849054"), 0.0, 0.9],
	"trunk": [Color("#685748"), 0.0, 0.91],
	"conifer": [Color("#273f43"), 0.0, 0.9],
	"frost": [Color("#c8dde6"), 0.0, 0.82],
	"glass": [Color("#586989"), 0.49, 0.26],
}

var _route: PackedVector3Array
var _widths: PackedFloat32Array
var _straights: Array[Vector2i]
var _batches := {}
var _materials := {}
var _trolley: Node3D
var _trolley_offset := 0.0
var _trolley_clock := 0.0
var _brush := RandomNumberGenerator.new()
var _box := BoxMesh.new()
var _drum := CylinderMesh.new()
var _cone := CylinderMesh.new()
var _round := SphereMesh.new()
var _rock := SphereMesh.new()


func build(slot: int, data: Dictionary) -> void:
	_route = data.route
	_widths = data.widths
	_straights = data.straights
	_brush.seed = 18695 + slot
	_drum.radial_segments = 18
	_drum.rings = 1
	_drum.height = 1.0
	_cone.radial_segments = 10
	_cone.rings = 1
	_cone.top_radius = 0.0
	_cone.height = 1.0
	_round.radial_segments = 24
	_round.rings = 12
	_round.height = 1.0
	_rock.radial_segments = 7
	_rock.rings = 3
	_rock.height = 1.0
	match slot:
		0: _floodway(data)
		1: _foundry(data)
		2: _observatory(data)
	_flush()
	set_process(is_instance_valid(_trolley))


func _process(delta: float) -> void:
	_trolley_clock += delta
	_trolley.position.x = _trolley_offset * sin(_trolley_clock * 0.54)


func _floodway(data: Dictionary) -> void:
	var bounds: Rect2 = data.ground_bounds
	var shore_x := bounds.end.x - 174.0
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(169.0, bounds.size.y - 24.0)
	water.position = Vector3(shore_x + 86.5, 0.015, bounds.get_center().y)
	water.mesh = plane
	var surface := ShaderMaterial.new()
	surface.shader = WATER
	water.material_override = surface
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	# Continuous bank and pedestrian walkway frame the wet side of the route.
	var river_z := bounds.get_center().y
	_lump("concrete", _box, Vector3(shore_x, 0.25, river_z), Vector3(2.4, 0.5, plane.size.y))
	_lump("clay", _box, Vector3(shore_x - 2.5, 0.04, river_z), Vector3(3.6, 0.17, plane.size.y))
	for z in range(floori(bounds.position.y) + 48, floori(bounds.end.y) - 40, 11):
		_lump("steel", _box, Vector3(shore_x + 0.38, 0.74, z), Vector3(0.28, 1.34, 0.26))
	_lump("steel", _box, Vector3(shore_x + 0.38, 1.18, river_z), Vector3(0.16, 0.18, plane.size.y - 60.0))
	_spillway(shore_x + 16.0, _route[_sample(2, 0.5)].z)
	for j in 16:
		var buoy := Vector3(shore_x + 14.0 + sin(j * 1.8) * 2.8, 0.0, river_z - 129.0 + j * 16.5)
		_lump("ochre", _drum, buoy + Vector3.UP * 0.15, Vector3(1.06, 0.41, 1.06))
		_lump("white", _cone, buoy + Vector3.UP * 0.73, Vector3(0.65, 0.84, 0.65))
		if j % 4 == 0:
			var pier := Vector3(shore_x + 4.6, 0.34, buoy.z - 5.7)
			_lump("clay", _box, pier, Vector3(8.4, 0.41, 2.8))
			for d in [1.3, 3.9]:
				_lump("steel", _drum, pier + Vector3(d, 0.51, -1.23), Vector3(0.25, 1.46, 0.25))
				_lump("steel", _drum, pier + Vector3(d, 0.51, 1.23), Vector3(0.25, 1.46, 0.25))
	_arch(_sample(0, 0.30), "WABASH FLOODWAY", "steel", "cyan", 5.2)
	var station := _verge_frame(_sample(0, 0.82), -15.5)
	if _is_clear(station.origin, 10.0):
		_river_lab(station)
	for marker: int in [_sample(0, 0.94), _straights[0].y + 4, _sample(1, 0.79), _straights[1].y + 4]:
		_floodway_turn_board(marker)
	_floodway_service_sign(_sample(1, 0.55))
	_arch(_sample(4, 0.45), "PUMP STATION 04", "concrete", "cyan", 4.1)
	_arch(data.flight.y + 2, "HIGH WATER LANDING", "concrete", "ochre", 4.7)
	for j in 4:
		var frame := _verge_frame(_sample(4, 0.28 + 0.15 * j), -16.0)
		_place(frame, "steel", _drum, Vector3(0, 1.46, 0), Vector3(2.4, 2.9, 2.4))
		_place(frame, "cyan", _drum, Vector3(0, 2.88, 0), Vector3(2.55, 0.21, 2.55))
		_place(frame, "concrete", _box, Vector3(0, 0.18, 0), Vector3(3.5, 0.36, 3.5))
	for i in range(6, _route.size() - 6, 2):
		if i >= data.underpass.x - 3 and i <= data.underpass.w + 3:
			continue
		var side := -1.0 if posmod(i, 4) == 0 else 1.0
		var frame := _verge_frame(i, side * _brush.randf_range(8.0, 15.0))
		if not _is_clear(frame.origin, 1.1):
			continue
		_reed_bank(frame)
		if i % 3 == 0:
			_reed_bank(frame.translated_local(Vector3(side * 1.8, .02, 1.4)))
	for i in range(11, _route.size() - 8, 12):
		var frame := _verge_frame(i, -22.0)
		if _is_clear(frame.origin, 4.8):
			_lump("trunk", _drum, frame.origin + Vector3.UP * 2.55, Vector3(0.34, 5.1, 0.34))
			_lump("reed", _round, frame.origin + Vector3.UP * 5.3, Vector3(5.4, 3.4, 4.1))
			_lump("grass", _round, frame.origin + Vector3(-1.1, 4.6, 0.6), Vector3(4.4, 2.9, 4.6))
	# Rural horizon gives both long levees a recognizable destination.
	_far_ridges(bounds, "grass", "reed", 7.0)


func _river_lab(frame: Transform3D) -> void:
	# Set the lab beside the levee, with its pump equipment facing the race.
	_place(frame, "concrete", _box, Vector3(0, 0.17, 0), Vector3(11.0, 0.38, 17.0))
	_place(frame, "brick", _box, Vector3(0.15, 1.85, 1.65), Vector3(8.5, 3.4, 12.6))
	_place(frame, "steel", _box, Vector3(0.15, 3.52, 1.65), Vector3(8.72, 0.20, 12.8))
	var gable := PrismMesh.new()
	_place(frame, "brick", gable, Vector3(0.15, 4.08, 1.65), Vector3(8.63, 1.1, 12.67))
	for side: float in [-1.0, 1.0]:
		_place(frame, "white", _box, Vector3(0.15 + side * 2.28, 4.13, 1.65),
			Vector3(4.91, 0.18, 13.39), Basis(Vector3.BACK, -side * 0.25))
		for section in 5:
			var at := Vector3(0.15 + side * 4.26, 2.36, -3.52 + section * 2.52)
			_place(frame, "steel", _box, at, Vector3(0.22, 1.35, 1.78))
			_place(frame, "glass", _box, at + Vector3.RIGHT * side * 0.12, Vector3(0.08, 1.11, 1.53))
	_place(frame, "steel", _box, Vector3(0.15, 2.94, -4.76), Vector3(8.23, 0.74, 0.18))
	_place(frame, "ochre", _box, Vector3(0.15, 3.32, -4.88), Vector3(8.30, 0.09, 0.18))
	_place(frame, "steel", _box, Vector3(0.15, 1.28, -4.70), Vector3(3.21, 2.18, 0.08))
	for rung in 8:
		_place(frame, "blue", _box, Vector3(0.15, 0.39 + rung * 0.255, -4.77), Vector3(3.15, 0.055, 0.07))
	_place(frame, "ochre", _box, Vector3(0.15, 4.71, 1.65), Vector3(0.16, 0.13, 13.45))

	var label := Label3D.new()
	label.text = "PURDUE RIVER LAB"
	label.font_size = 48
	label.pixel_size = 0.016
	label.modulate = Color("#f2edda")
	label.outline_size = 0
	add_child(label)
	label.position = frame * Vector3(0.15, 2.96, -4.89)
	label.look_at(label.global_position - frame.basis.z, Vector3.UP, true)

	# Flood gauge and paired inspection lines stand above the roof silhouette.
	var gauge := Vector3(-3.75, 0.0, -6.35)
	_place(frame, "concrete", _box, gauge + Vector3.UP * 0.25, Vector3(1.7, 0.50, 1.7))
	_place(frame, "steel", _box, gauge + Vector3.UP * 4.21, Vector3(0.69, 8.1, 0.64))
	_place(frame, "white", _box, gauge + Vector3(0, 5.72, -0.35), Vector3(0.61, 4.8, 0.10))
	for mark in 8:
		var finish := "cyan" if mark < 5 else "ochre"
		_place(frame, finish, _box, gauge + Vector3(0, 3.60 + mark * 0.60, -0.42),
			Vector3(0.54 if mark % 2 == 0 else 0.34, 0.12, 0.06))
	_place(frame, "ochre", _box, gauge + Vector3.UP * 8.25, Vector3(1.22, 0.25, 1.14))
	for x in [3.18, 1.75]:
		_place(frame, "blue", _drum, Vector3(x, 0.95, -6.33), Vector3(0.86, 1.85, 0.86))
		_place(frame, "steel", _drum, Vector3(x, 1.87, -6.33), Vector3(0.99, 0.22, 0.99))
		_place(frame, "blue", _drum, Vector3(x, 0.92, -5.44), Vector3(0.67, 1.8, 0.67),
			Basis(Vector3.RIGHT, PI * 0.5))
		_place(frame, "ochre", _box, Vector3(x, 0.25, -6.35), Vector3(1.08, 0.16, 1.05))


func _floodway_turn_board(index: int) -> void:
	# Both approaches bend to the driver's right.
	var frame := _verge_frame(index, _widths[index] + 2.15)
	if not _is_clear(frame.origin, 1.35):
		return
	for x in [-1.05, 1.05]:
		_place(frame, "steel", _box, Vector3(x, 0.96, 0.0), Vector3(0.15, 1.94, 0.15))
	_place(frame, "ochre", _box, Vector3(0, 2.0, 0), Vector3(2.82, 1.14, 0.15))
	_place(frame, "steel", _box, Vector3(0, 2.0, -0.09), Vector3(2.64, 0.96, 0.055))
	for x in [-0.87, 0.0, 0.87]:
		for side: float in [-1.0, 1.0]:
			_place(frame, "ochre", _box, Vector3(x, 2.0 + side * 0.16, -0.13),
				Vector3(0.51, 0.16, 0.06), Basis(Vector3.BACK, side * PI / 4.0))


func _floodway_service_sign(index: int) -> void:
	var frame := _verge_frame(index, -_widths[index] - 2.5)
	if not _is_clear(frame.origin, 1.7):
		return
	for x in [-1.35, 1.35]:
		_place(frame, "steel", _box, Vector3(x, 0.92, 0), Vector3(0.13, 1.84, 0.16))
	_place(frame, "ochre", _box, Vector3(0, 1.97, 0), Vector3(3.62, 0.83, 0.19))
	_place(frame, "steel", _box, Vector3(0, 1.97, -0.11), Vector3(3.46, 0.68, 0.05))
	var label := Label3D.new()
	label.text = "SERVICE BOOST  ›"
	label.font_size = 38
	label.pixel_size = 0.010
	label.modulate = Color("#ffe5a2")
	label.outline_size = 0
	add_child(label)
	label.position = frame * Vector3(0, 1.98, -0.14)
	label.look_at(label.global_position - frame.basis.z, Vector3.UP, true)


func _spillway(x: float, z: float) -> void:
	for gate in 6:
		var p := Vector3(x, 0, z + 11.0 * (gate - 2.5))
		_lump("concrete", _box, p + Vector3(0, 0.38, 0), Vector3(18.0, 0.74, 10.95))
		_lump("concrete", _box, p + Vector3(0, 5.0, -5.2), Vector3(8.2, 10.0, 1.2))
		_lump("blue", _box, p + Vector3(0, 3.2, 0), Vector3(0.46, 5.8, 9.3))
		_lump("steel", _box, p + Vector3(0, 8.5, 0), Vector3(7.8, 1.3, 11.0))
		for rib in 4:
			_lump("steel", _box, p + Vector3(-0.28, 3.0, 2.35 * (rib - 1.5)), Vector3(0.55, 5.2, 0.29))
		_lump("cyan", _box, p + Vector3(-4.0, 8.5, 0), Vector3(0.20, 0.46, 7.4))
		_lump("white", _box, p + Vector3(-1.0, 10.0, 0), Vector3(4.3, 1.48, 4.2))


func _reed_bank(frame: Transform3D) -> void:
	for stalk in 5:
		var height := _brush.randf_range(0.5, 1.26)
		var at := Vector3(_brush.randf_range(-0.8, 0.8), height * 0.5, _brush.randf_range(-0.85, 0.85))
		_place(frame, "reed" if stalk % 2 else "grass", _cone, at, Vector3(0.22, height, 0.22))
		if stalk == 2 or stalk == 4:
			_place(frame, "clay", _drum, at + Vector3.UP * height * 0.45, Vector3(0.10, 0.24, 0.10))


func _foundry(data: Dictionary) -> void:
	_arch(_sample(0, 0.25), "FOUNDRY SHIFT", "steel", "amber", 5.1)
	_arch(data.underpass.x, "COOLING CHANNEL", "steel", "cyan", 4.55)
	CoolingChannel.decorate(self, CoolingChannel.region(data), data)
	_arch(_sample(4, 0.35), "CRANE CROSSING", "ochre", "amber", 6.4)
	_crane(_sample(4, 0.35))
	_arch(data.flight.y + 2, "CASTING YARD", "rust", "amber", 4.9)
	var furnace_site := _verge_frame(_sample(1, 0.52), -27.0)
	for i in 3:
		_furnace(furnace_site.translated_local(Vector3(4.0, 0, (i - 1) * 14.0)), 1.0 + float(i % 2) * 0.26)
	var yard := _verge_frame(_sample(8, 0.47), 33.0)
	for i in 4:
		_loading_hall(yard.translated_local(Vector3(3.0 + i % 2 * 17.0, 0, ((i / 2) % 2 - 0.5) * 31.0)))
	for i in [2, 3, 8, 9, 10, 12]:
		for k in 3:
			var frame := _verge_frame(_sample(i, 0.24 + float(k) * 0.24), -15.0 if i < 5 else 16.0)
			if _is_clear(frame.origin, 4.7):
				_container_pile(frame, i + k)
	for i in range(4, _route.size() - 2, 8):
		if i >= data.underpass.x - 3 and i <= data.underpass.w + 3:
			continue
		var lateral := (_widths[i] + 0.75) * (-1.0 if i % 3 else 1.0)
		var frame := _frame(i, lateral)
		_place(frame, "steel", _box, Vector3(0, 1.6, 0), Vector3(0.23, 3.2, 0.27))
		_place(frame, "ochre", _box, Vector3(0, 2.68, 0), Vector3(0.46, 0.22, 0.31))
		_place(frame, "amber", _box, Vector3(0, 3.21, 0), Vector3(0.55, 0.25, 0.63))
	_industrial_blocks()
	_far_ridges(data.ground_bounds, "shale", "basalt", 10.0)


func _industrial_blocks() -> void:
	# The crane leads into a fabrication district. Stagger the halls so each
	# opening frames the next shift's lights before the driver reaches them.
	for location: Vector2 in [Vector2(2, .53), Vector2(3, .57), Vector2(4, .72),
			Vector2(6, .45), Vector2(7, .50), Vector2(9, .62), Vector2(10, .52), Vector2(12, .52)]:
		var index := _sample(int(location.x), location.y)
		for side in [-1.0, 1.0]:
			var frame := _verge_frame(index, side * (24.0 if side > 0.0 else 30.0))
			if not _is_clear(frame.origin, 16.5):
				continue
			var toward_track: float = -side
			_loading_hall(frame)
			for j in [-1.0, 1.0]:
				var silo := frame.translated_local(Vector3(toward_track * 7.8, 0.0, j * 9.1))
				if not _is_clear(silo.origin, 3.4):
					continue
				_place(silo, "rust", _drum, Vector3(0, 3.62, 0), Vector3(3.2, 7.24, 3.2))
				_place(silo, "steel", _cone, Vector3(0, 7.85, 0), Vector3(3.23, 1.2, 3.23))
				for trim in [1.1, 4.6, 6.93]:
					_place(silo, "concrete", _drum, Vector3(0, trim, 0), Vector3(3.27, 0.16, 3.27))
			var front := frame.translated_local(Vector3(toward_track * 10.0, 0, 0))
			if _is_clear(front.origin, 3.2):
				_place(front, "steel", _box, Vector3(0, 5.0, 0), Vector3(1.78, 0.36, 24.0))
				for beam in [-9.0, -2.9, 3.1, 9.0]:
					_place(front, "ochre", _box, Vector3(0, 2.5, beam), Vector3(0.33, 5.0, 0.28))
					_place(front, "amber", _box, Vector3(0.0, 4.67, beam), Vector3(0.71, 0.18, 0.85))


func _crane(index: int) -> void:
	var frame := _frame(index)
	var span := _widths[index] + 6.8
	for side in [-1.0, 1.0]:
		var x: float = side * span
		_place(frame, "steel", _box, Vector3(x, 0.4, 2.8), Vector3(4.5, 0.85, 12.3))
		for depth in [-1.5, 7.1]:
			_place(frame, "ochre", _box, Vector3(x, 6.75, depth), Vector3(0.62, 13.5, 0.61))
			_place(frame, "rust", _box, Vector3(x, 10.76, depth), Vector3(1.05, 0.66, 0.94))
		_place(frame, "steel", _box, Vector3(x, 13.1, 2.8), Vector3(0.76, 0.58, 10.7))
		_place(frame, "ochre", _box, Vector3(x, 7.25, 2.8), Vector3(0.23, 11.05, 0.22),
			Basis(Vector3.RIGHT, side * 0.88))
	for depth in [1.2, 4.2]:
		_place(frame, "steel", _box, Vector3(0, 13.5, depth), Vector3(span * 2.18, 1.17, 0.53))
		_place(frame, "ochre", _box, Vector3(0, 14.17, depth), Vector3(span * 2.18, 0.17, 0.60))
	for rib in range(-4, 5):
		_place(frame, "ochre", _box, Vector3(rib * 2.9, 13.54, 2.7), Vector3(0.15, 0.57, 3.2))
	# The hook's travel is entirely above the road; its movement serves as an
	# approach cue through the bend without occupying the driving corridor.
	var runway := Node3D.new()
	runway.name = "Crane runway"
	add_child(runway)
	runway.transform = frame.translated_local(Vector3(0.0, 0.0, 2.7))
	_trolley = Node3D.new()
	_trolley.name = "Moving overhead trolley"
	runway.add_child(_trolley)
	_trolley_offset = span - 2.3
	_trolley_clock = 3.1
	_trolley.position.x = _trolley_offset * sin(_trolley_clock * 0.54)
	_trolley_part("ochre", _box, Vector3(0, 12.5, 0), Vector3(3.0, 1.5, 3.71))
	_trolley_part("glass", _box, Vector3(0, 12.82, -1.89), Vector3(2.55, 0.61, 0.14))
	_trolley_part("steel", _drum, Vector3(0, 9.4, 0), Vector3(0.15, 5.15, 0.15))
	_trolley_part("rust", _box, Vector3(0, 6.7, 0), Vector3(1.19, 0.58, 1.63))


func _trolley_part(finish: String, shape: Mesh, at: Vector3, size: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = _material(finish)
	part.position = at
	part.scale = size
	_trolley.add_child(part)


func _furnace(frame: Transform3D, scale: float) -> void:
	_place(frame, "brick", _box, Vector3(0, 0.8, 0), Vector3(12, 1.6, 12))
	_place(frame, "rust", _drum, Vector3(0, 5 * scale, 0), Vector3(8.5, 10.0 * scale, 8.5))
	for y in [3.0, 7.5, 10.0]:
		_place(frame, "steel", _drum, Vector3(0, y * scale, 0), Vector3(9.2, 0.5, 9.2))
	_place(frame, "steel", _drum, Vector3(1.6, 14.5 * scale, -1.9), Vector3(2.8, 9.3 * scale, 2.8))
	_place(frame, "rust", _drum, Vector3(1.6, 19.2 * scale, -1.9), Vector3(3.2, 0.46, 3.2))
	_place(frame, "amber", _box, Vector3(-4.18, 3.5, 0), Vector3(0.29, 2.7, 3.4))
	for i in 5:
		_place(frame, "steel", _box, Vector3(-4.38, 3.5, (i - 2) * 0.73), Vector3(0.39, 3.1, 0.125))
	for side in [-1.0, 1.0]:
		_place(frame, "rust", _drum, Vector3(1.25, 4.2, side * 4.5), Vector3(1.0, 7.0, 1.0))


func _loading_hall(frame: Transform3D) -> void:
	_place(frame, "brick", _box, Vector3(0, 4.1, 0), Vector3(13, 8.2, 26))
	_place(frame, "steel", _box, Vector3(0, 8.4, 0), Vector3(14.5, 0.7, 27.1))
	for side in [-1.0, 1.0]:
		for bay in [-8.5, 0.0, 8.5]:
			_place(frame, "steel", _box, Vector3(side * 6.54, 2.5, bay), Vector3(0.18, 5, 6.4))
			_place(frame, "amber", _box, Vector3(side * 6.66, 6.18, bay), Vector3(0.20, 0.24, 4.8))
			for slat in 4:
				_place(frame, "rust", _box, Vector3(side * 6.67, 0.65 + slat * 0.81, bay), Vector3(0.18, 0.15, 6.0))


func _container_pile(frame: Transform3D, pattern: int) -> void:
	for row in range(1 + pattern % 2):
		for side in [-1.0, 1.0]:
			var center := Vector3(1.6 * side, 1.19 + row * 2.33, 0)
			_place(frame, ["ochre", "blue", "rust"][(pattern + row + int(side + 1.0)) % 3],
				_box, center, Vector3(2.9, 2.34, 6.9))
			for rib in 6:
				_place(frame, "steel", _box, center + Vector3(1.47 * side, 0, (rib - 2.5) * 1.1),
					Vector3(0.10, 2.06, 0.082))


func _observatory(data: Dictionary) -> void:
	_arch(_sample(0, 0.16), "OBSERVATORY RIDGE", "blue", "cyan", 5.0)
	_arch(_sample(5, 0.58), "MERIDIAN ARRAY", "basalt", "cyan", 4.3)
	_arch(_sample(10, 0.39), "PINE SUMMIT", "basalt", "amber", 4.55)
	var campus := _verge_frame(_sample(4, 0.42), -22.0)
	_observatory_dome(campus, 1.55)
	_observatory_dome(campus.translated_local(Vector3(-22, 0, 21)), 0.86)
	for i in 5:
		var frame := _verge_frame(_sample(7, 0.16 + i * 0.17), -23.0)
		_dish(frame, 5.7 - i * 0.25, -0.30 + i * 0.16)
	var frost := Vector2i(_sample(4, 0.0), _sample(9, 0.92))
	for i in range(8, _route.size() - 3, 3):
		if i >= data.underpass.x - 3 and i <= data.underpass.w + 3:
			continue
		var side := 1.0 if i % 2 == 0 else -1.0
		var frame := _verge_frame(i, side * _brush.randf_range(9.6, 18.0))
		if not _is_clear(frame.origin, 3.0):
			continue
		if i % 2 == 0:
			var snow := i >= frost.x and i <= frost.y
			_conifer(frame, _brush.randf_range(3.1, 6.3), snow)
			_conifer(frame.translated_local(Vector3(2.3 * side, 0, 2.1)), _brush.randf_range(2.9, 4.8), snow)
		else:
			var scale := _brush.randf_range(1.5, 3.7)
			_place(frame, "basalt", _rock, Vector3(0, scale * 0.32, 0),
				Vector3(scale, scale * 0.88, scale * 1.4), Basis.from_euler(Vector3(0.19, 0.4 * i, 0.28)))
	_ridge_terrain(frost)
	_snowbanks(frost)
	_far_ridges(data.ground_bounds, "basalt", "shale", 22.0)


func _ridge_terrain(frost: Vector2i) -> void:
	for i in range(9, _route.size() - 3, 4):
		for side in [-1.0, 1.0]:
			var shifted := i + int(side + 1.0)
			var frame := _verge_frame(shifted, side * _brush.randf_range(13.6, 28.0))
			if not _is_clear(frame.origin, 7.0):
				continue
			if i % 5 < 2:
				var formation := frame.translated_local(Vector3(side * 4.8, 0, 0))
				if _is_clear(formation.origin, 11.0):
					var height := _brush.randf_range(4.8, 10.5)
					_place(formation, "basalt", _rock, Vector3(0, height * 0.22, 0),
						Vector3(13.7, height, 16.4), Basis.from_euler(Vector3(0.3, 0.28 * i, 0.13)))
					_place(formation, "shale", _rock, Vector3(side * 2.3, height * 0.42, -2.7),
						Vector3(9.1, height * 0.84, 8.1), Basis.from_euler(Vector3(0.21, 0.81, 0.25)))
			else:
				for offset: Vector3 in [Vector3(0, 0, -4.6), Vector3(side * 3.6, 0, 1.7), Vector3(0, 0, 6.5)]:
					var tree := frame.translated_local(offset)
					if _is_clear(tree.origin, 3.2):
						_conifer(tree, _brush.randf_range(4.5, 9.6), shifted >= frost.x and shifted <= frost.y)


func _snowbanks(frost: Vector2i) -> void:
	for i in range(frost.x, frost.y, 3):
		var amount := 0.32 + 0.68 * sin(PI * inverse_lerp(frost.x, frost.y, i))
		for side: float in [-1.0, 1.0]:
			var spread := fposmod(i * 0.617 + side * 0.222, 1.0)
			var frame := _verge_frame(i, side * (_widths[i] + 2.8 + spread * 2.9))
			if not _is_clear(frame.origin, 1.4):
				continue
			_place(frame, "frost", _round, Vector3(0.0, 0.0, 0.0),
				Vector3(2.0 + 4.6 * spread, 0.36 + amount * (0.22 + spread * 0.55), 4.0 + spread * 6.2))
			_place(frame, "frost", _round, Vector3(side * 1.6, -0.06, 3.0),
				Vector3(2.5 + 4.0 * amount, 0.27 + 0.28 * spread, 2.6 + 2.2 * spread))


func _observatory_dome(frame: Transform3D, scale: float) -> void:
	_place(frame, "basalt", _drum, Vector3(0, 1.8, 0) * scale, Vector3(13, 3.6, 13) * scale)
	_place(frame, "white", _drum, Vector3(0, 4.7, 0) * scale, Vector3(11.4, 5.8, 11.4) * scale)
	_place(frame, "white", _round, Vector3(0, 7.25, 0) * scale, Vector3(11.4, 8.9, 11.4) * scale)
	_place(frame, "blue", _drum, Vector3(0, 7.0, 0) * scale, Vector3(11.6, 0.42, 11.6) * scale)
	_place(frame, "glass", _box, Vector3(-3.38, 8.94, 0) * scale, Vector3(0.6, 5.12, 1.7) * scale,
		Basis(Vector3.FORWARD, 0.71))
	for i in 9:
		var angle := TAU * i / 9.0
		var ring := Vector3(sin(angle) * 5.75, 4.98, cos(angle) * 5.75) * scale
		_place(frame, "glass", _box, ring, Vector3(1.08, 0.91, 0.08) * scale, Basis(Vector3.UP, angle))


func _dish(frame: Transform3D, width: float, tilt: float) -> void:
	_place(frame, "concrete", _drum, Vector3(0, 0.43, 0), Vector3(3.8, 0.86, 3.8))
	_place(frame, "blue", _drum, Vector3(0, 2.1, 0), Vector3(1.03, 4.2, 1.03))
	var bowl := Basis.from_euler(Vector3(0.65, 0.0, tilt))
	_place(frame, "white", _round, Vector3(0, 4.23, 0), Vector3(width, width * 0.24, width), bowl)
	_place(frame, "blue", _round, Vector3(0, 4.35, 0.11), Vector3(width * 0.87, width * 0.22, width * 0.87), bowl)
	_place(frame, "steel", _drum, Vector3(0, 5.0, 0.52), Vector3(0.12, 1.55, 0.12), bowl)
	_place(frame, "cyan", _round, Vector3(0, 5.79, 1.07), Vector3(0.28, 0.28, 0.28))


func _conifer(frame: Transform3D, height: float, frosted := false) -> void:
	_place(frame, "trunk", _drum, Vector3(0, height * 0.31, 0), Vector3(0.32, height * 0.62, 0.32))
	for tier in 3:
		var radius := height * (0.42 - float(tier) * 0.10)
		_place(frame, "conifer", _cone, Vector3(0, height * (0.50 + 0.14 * tier), 0),
			Vector3(radius, height * 0.62, radius))
		if frosted:
			var cap_width := radius * 0.43
			_place(frame, "frost", _cone, Vector3(0, height * (0.695 + 0.14 * tier), 0),
				Vector3(cap_width, height * 0.239, cap_width))


func _far_ridges(bounds: Rect2, low: String, high: String, mean_height: float) -> void:
	for k in 23:
		var heading := TAU * k / 23.0
		var horizontal := Vector2(cos(heading), sin(heading))
		var at := bounds.get_center() + horizontal * bounds.size * 0.49
		var height := _brush.randf_range(mean_height * 0.45, mean_height * 1.65)
		var size := _brush.randf_range(55.0, 115.0)
		_lump(low if k % 2 else high, _round, Vector3(at.x, -height * 0.16, at.y),
			Vector3(size, height, size * _brush.randf_range(0.6, 1.25)))


func _arch(index: int, label: String, frame_finish: String, accent: String, height: float) -> void:
	var frame := _frame(index)
	var span := _widths[index] + 1.24
	for side in [-1.0, 1.0]:
		var x: float = side * span
		_place(frame, "concrete", _box, Vector3(x, 0.1, 0), Vector3(1.25, 0.68, 1.7))
		_place(frame, frame_finish, _box, Vector3(x, 0.5 * height, 0), Vector3(0.73, height, 1.1))
		for y in [1.05, 1.45, 1.85]:
			_place(frame, accent, _box, Vector3(x, y, -0.59), Vector3(0.49, 0.12, 0.08))
	_place(frame, frame_finish, _box, Vector3(0, height, 0), Vector3(span * 2.0 + 1.20, 1.38, 1.35))
	_place(frame, "steel", _box, Vector3(0, height, -0.72), Vector3(span * 1.52, 0.86, 0.14))
	_place(frame, accent, _box, Vector3(0, height + 0.52, -0.72), Vector3(span * 1.86, 0.10, 0.12))
	for lane in [-0.68, -0.34, 0.34, 0.68]:
		_place(frame, accent, _box, Vector3(lane * span, height - 0.73, 0.12), Vector3(0.86, 0.12, 0.66))
	var title := Label3D.new()
	title.text = label
	title.font_size = 58
	title.pixel_size = 0.014
	title.modulate = Color("#f2edda")
	title.outline_size = 0
	title.no_depth_test = false
	add_child(title)
	title.position = frame * Vector3(0, height, -0.81)
	title.look_at(title.global_position - frame.basis.z, Vector3.UP, true)


func _sample(straight: int, fraction: float) -> int:
	var span := _straights[straight]
	return roundi(lerpf(span.x, span.y, fraction))


func _frame(index: int, lateral := 0.0) -> Transform3D:
	var at := _route[index]
	var forward := (_route[(index + 1) % _route.size()] - at) * Vector3(1, 0, 1)
	forward = forward.normalized()
	var basis := Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
	return Transform3D(basis, at + basis.x * lateral)


func _verge_frame(index: int, lateral: float) -> Transform3D:
	var frame := _frame(index, lateral)
	frame.origin.y = -0.03
	return frame


func _is_clear(at: Vector3, extra: float) -> bool:
	var point := Vector2(at.x, at.z)
	for i in _route.size():
		var a := Vector2(_route[i].x, _route[i].z)
		if a.distance_squared_to(point) > 50.0 * 50.0:
			continue
		var next := (i + 1) % _route.size()
		var b := Vector2(_route[next].x, _route[next].z)
		var center := Geometry2D.get_closest_point_to_segment(point, a, b)
		if center.distance_squared_to(point) < pow(maxf(_widths[i], _widths[next]) + extra, 2):
			return false
	return true


func _place(frame: Transform3D, finish: String, mesh: Mesh, point: Vector3, size: Vector3,
		basis: Basis = Basis.IDENTITY) -> void:
	_lump(finish, mesh, frame * point, size, frame.basis * basis)


func _lump(finish: String, mesh: Mesh, point: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var key := [finish, mesh]
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append(Transform3D(basis.scaled_local(size), point))


func _flush() -> void:
	for key in _batches:
		var transforms: Array = _batches[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = key[1]
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var mesh := MultiMeshInstance3D.new()
		mesh.name = String(key[0]).capitalize() + " " + key[1].get_class()
		mesh.multimesh = instances
		mesh.material_override = _material(key[0])
		if key[0] in ["cyan", "amber", "reed", "grass", "clay"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
	_batches.clear()



func _material(finish: String) -> StandardMaterial3D:
	if _materials.has(finish):
		return _materials[finish]
	var material := StandardMaterial3D.new()
	var swatch: Array = FINISHES[finish]
	material.albedo_color = swatch[0]
	material.metallic = swatch[1]
	material.roughness = swatch[2]
	if swatch.size() > 3:
		material.emission_enabled = true
		material.emission = swatch[0]
		material.emission_energy_multiplier = swatch[3]
	_materials[finish] = material
	return material
