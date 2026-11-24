extends Node3D
## A closed proving loop with a wide deck for battle modes.

const SURFACE := preload("res://map/campus_surface.gdshader")
const FOLIAGE := preload("res://map/foliage_cards.gdshader")
const TITLE := "Foundry Proving Loop"
const ROAD_HALF_WIDTH := 9.0
const _TURN_RADIUS := 27.0
const _STRAIGHT_HALF_LENGTH := 20.0
const _TURN_STEPS := 18
const _STRAIGHT_STEPS := 10

var route := PackedVector3Array()
var checkpoint_positions := PackedVector3Array()
var checkpoint_directions := PackedVector3Array()
var collection_positions := PackedVector3Array()
var item_positions := PackedVector3Array()

var _checkpoint_markers: Node3D
var _collection_markers: Node3D


## Layout points are local to the arena. Mount it at the shared world's origin
## when supplying them to the karts, item field and battle rules.
func build(show_checkpoints: bool = false, show_collection: bool = false) -> void:
	if route.is_empty():
		_build_layout()
		_build_deck()
		_build_facilities()
		_build_markers()
	_checkpoint_markers.visible = show_checkpoints
	_collection_markers.visible = show_collection


func _build_layout() -> void:
	for side: float in [1.0, -1.0]:
		for i in _STRAIGHT_STEPS:
			var z := lerpf(-_STRAIGHT_HALF_LENGTH, _STRAIGHT_HALF_LENGTH, float(i) / _STRAIGHT_STEPS)
			route.append(Vector3(_TURN_RADIUS * side, 0.0, z * side))
		for i in _TURN_STEPS:
			var angle := PI * float(i) / _TURN_STEPS
			route.append(Vector3(cos(angle) * _TURN_RADIUS * side, 0.0,
				(_STRAIGHT_HALF_LENGTH + sin(angle) * _TURN_RADIUS) * side))
	for index: int in [5, 14, 23, 33, 42, 51]:
		checkpoint_positions.append(route[index])
		checkpoint_directions.append(Vector3.UP.cross(_edge_at(index)).normalized())
	for index: int in [8, 17, 25, 36, 45, 53]:
		var edge := _edge_at(index)
		collection_positions.append(route[index] - edge * 4.5)
		collection_positions.append(route[index] + edge * 4.5)
	for index: int in [2, 12, 21, 30, 40, 49]:
		var edge := _edge_at(index)
		for lane: float in [-3.0, 0.0, 3.0]:
			item_positions.append(route[index] + edge * lane)


func _edge_at(index: int) -> Vector3:
	var current := route[index]
	var incoming := route[posmod(index - 1, route.size())].direction_to(current)
	var outgoing := current.direction_to(route[(index + 1) % route.size()])
	var bisector := (incoming + outgoing).normalized().cross(Vector3.UP)
	return bisector / maxf(bisector.dot(outgoing.cross(Vector3.UP)), 0.72)


func _build_deck() -> void:
	var asphalt := _surface()
	var footing := _surface()
	var curb := _surface()
	var rail := _surface()
	var paint := _surface()
	var grate := _surface()
	var posts := _surface()
	for i in route.size():
		var j := (i + 1) % route.size()
		var a := route[i]
		var b := route[j]
		var edge_a := _edge_at(i)
		var edge_b := _edge_at(j)
		_strip(asphalt, a, b, edge_a, edge_b, -ROAD_HALF_WIDTH, ROAD_HALF_WIDTH, 0.0)
		for side: float in [-1.0, 1.0]:
			var outside := ROAD_HALF_WIDTH * side
			_strip(curb, a, b, edge_a, edge_b, outside - side * 0.33, outside + side * 0.22, 0.012)
			_strip(paint, a, b, edge_a, edge_b, outside - side * 0.70, outside - side * 0.55, 0.014)
			_wall(footing, a + edge_a * outside, b + edge_b * outside, 0.0, 0.21, side)
			_strip(footing, a, b, edge_a, edge_b, outside, outside + side * 0.34, 0.21)
			_wall(rail, a + edge_a * outside, b + edge_b * outside, 0.44, 0.70, side)
			_wall(rail, a + edge_a * (outside - side * 0.037), b + edge_b * (outside - side * 0.037),
				0.52, 0.61, side)
			_strip(rail, a, b, edge_a, edge_b, outside - side * 0.015, outside + side * 0.12, 0.70)
			_box(posts, a + edge_a * (outside + side * 0.12) + Vector3.UP * 0.45, Vector3(0.12, 0.53, 0.12))
			if i % 3 == 0:
				_strip(grate, a.lerp(b, 0.35), a.lerp(b, 0.5), edge_a, edge_b,
					outside - side * 0.42, outside - side * 0.12, 0.019)
		if i % 2 == 0:
			_strip(paint, a.lerp(b, 0.17), a.lerp(b, 0.64), edge_a, edge_b, -0.068, 0.068, 0.016)
	_mesh(self, asphalt, _campus_finish("Weathered proving ground asphalt", Color("#535961"), 1))
	_mesh(self, footing, _campus_finish("Cast retaining ledge", Color("#9f9584"), 4))
	_mesh(self, curb, _campus_finish("Concrete drain apron", Color("#877f71"), 2))
	_mesh(self, rail, _material("Galvanized steel guardrails", Color("#7e8b8f"), 0.55, 0.50))
	_mesh(self, paint, _material("Worn lane paint", Color("#d8d2be"), 0.0, 0.86))
	_mesh(self, grate, _material("Storm drains", Color("#323b3e"), 0.5, 0.72))
	_mesh(self, posts, _material("Steel guardrail posts", Color("#555f63"), 0.48, 0.63))
	var ground := _surface()
	_box(ground, Vector3(0.0, -0.19, 0.0), Vector3(1200.0, 0.20, 1200.0))
	_mesh(self, ground, _campus_finish("Foundry verge", Color("#616743"), 0))


func _build_facilities() -> void:
	var paving := _surface()
	var brick := _surface()
	var concrete := _surface()
	var glass := _surface()
	var steel := _surface()
	var zinc := _surface()
	var timber := _surface()
	var foliage := _surface()
	var leaf_dark := _surface()
	var leaf_cards: Array[Transform3D] = []
	# The east side is a brick foundry with north-facing roof lights and tall
	# steel windows. The west side is the low, open inspection gallery.
	var hall := Vector3(45.0, 0.0, 1.0)
	_box(paving, Vector3(44.0, -0.03, 1.0), Vector3(14.5, 0.11, 39.0))
	_box(concrete, hall + Vector3.UP * 0.23, Vector3(12.4, 0.50, 34.6))
	_box(brick, hall + Vector3.UP * 3.44, Vector3(12.0, 6.35, 34.0))
	for bay in 6:
		var z := hall.z + (float(bay) - 2.5) * 5.4
		_box(brick, Vector3(38.83, 3.42, z - 2.54), Vector3(0.56, 6.28, 0.42))
		_box(concrete, Vector3(38.84, 1.24, z), Vector3(0.37, 0.22, 3.73))
		_box(concrete, Vector3(38.85, 5.72, z), Vector3(0.36, 0.27, 3.73))
		_box(steel, Vector3(38.88, 3.49, z), Vector3(0.15, 4.38, 3.56))
		_box(glass, Vector3(38.78, 3.49, z), Vector3(0.08, 4.19, 3.36))
		for mullion: float in [-0.84, 0.0, 0.84]:
			_box(steel, Vector3(38.71, 3.49, z + mullion), Vector3(0.09, 4.18, 0.059))
		for transom: float in [2.45, 3.82, 4.81]:
			_box(steel, Vector3(38.69, transom, z), Vector3(0.095, 0.068, 3.43))

	for bay in 3:
		var z := hall.z + (float(bay) - 1.0) * 11.25
		var ridge_start := Vector3(38.72, 8.35, z + 3.8)
		var ridge_end := Vector3(51.28, 8.35, z + 3.8)
		var eave_start := Vector3(38.72, 6.54, z - 5.56)
		var eave_end := Vector3(51.28, 6.54, z - 5.56)
		_quad(zinc, eave_start, eave_end, ridge_end, ridge_start)
		_quad(glass, ridge_start, ridge_end, Vector3(51.28, 6.54, z + 5.6), Vector3(38.72, 6.54, z + 5.6))
		_tri(brick, eave_start, ridge_start, Vector3(38.72, 6.54, z + 5.6))
		_tri(brick, Vector3(51.28, 6.54, z + 5.6), ridge_end, eave_end)
		for seam in range(1, 12):
			var x := 38.72 + float(seam) * 1.04
			_beam(zinc, Vector3(x, 6.57, z - 5.56), Vector3(x, 8.38, z + 3.8), 0.075)
			_beam(steel, Vector3(x, 8.39, z + 3.8), Vector3(x, 6.57, z + 5.6), 0.072)
		_beam(steel, ridge_start + Vector3.UP * 0.03, ridge_end + Vector3.UP * 0.03, 0.15)

	_box(brick, Vector3(54.0, 5.82, 13.4), Vector3(2.35, 11.8, 2.35))
	_box(brick, Vector3(54.0, 14.2, 13.4), Vector3(1.52, 6.35, 1.52))
	_box(concrete, Vector3(54.0, 11.72, 13.4), Vector3(2.51, 0.45, 2.51))
	_box(concrete, Vector3(54.0, 17.44, 13.4), Vector3(1.76, 0.32, 1.76))

	_box(paving, Vector3(-43.0, -0.03, 2.0), Vector3(12.0, 0.12, 32.0))
	_box(concrete, Vector3(-42.2, 0.31, 2.0), Vector3(8.0, 0.66, 28.4))
	for row in 4:
		var x := -39.8 - float(row) * 1.6
		var y := 0.64 + float(row) * 0.34
		_box(concrete, Vector3(x, y - 0.17, 2.0), Vector3(1.61, 0.35, 26.5))
		_box(timber, Vector3(x - 0.21, y + 0.19, 2.0), Vector3(0.39, 0.11, 24.2))
		_box(steel, Vector3(x - 0.37, y + 0.04, 2.0), Vector3(0.07, 0.25, 24.2))
	for bay in 7:
		var z := -11.2 + float(bay) * 4.4
		_box(steel, Vector3(-45.9, 2.65, z), Vector3(0.17, 5.35, 0.18))
		_beam(steel, Vector3(-45.9, 4.21, z), Vector3(-40.3, 5.39, z), 0.14)
		_beam(steel, Vector3(-46.7, 5.0, z), Vector3(-38.7, 5.60, z), 0.23)
	_quad(zinc, Vector3(-46.7, 5.08, -12.4), Vector3(-38.7, 5.67, -12.4),
		Vector3(-38.7, 5.67, 16.4), Vector3(-46.7, 5.08, 16.4))
	_beam(steel, Vector3(-38.7, 5.59, -12.4), Vector3(-38.7, 5.59, 16.4), 0.18)

	_build_infield(paving, brick, concrete, steel, zinc)
	_build_service_yards(paving, brick, concrete, glass, steel, zinc)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5294
	# Small landscaped breaks between rail and buildings. Outer trees move
	# the horizon away from the road while leaving the corner sightlines open.
	for i in 24:
		var angle := TAU * float(i) / 24.0
		var radius := rng.randf_range(0.91, 1.10)
		var at := Vector3(cos(angle) * 65.0 * radius, -0.05, sin(angle) * 77.0 * radius)
		_tree(timber, foliage, leaf_dark, leaf_cards, at, rng.randf_range(4.7, 8.0))
	for at: Vector3 in [Vector3(13, 0, -22), Vector3(-13, 0, -16), Vector3(11, 0, 22),
			Vector3(-11.5, 0, 25), Vector3(4, 0, 30), Vector3(-8, 0, -29)]:
		_tree(timber, foliage, leaf_dark, leaf_cards, at, rng.randf_range(3.9, 6.0))
	for cluster: Vector3 in [Vector3(24, 0, 59), Vector3(-31, 0, -54),
			Vector3(-41, 0, 41), Vector3(43, 0, -34), Vector3(37, 0, 54)]:
		for tree in 4:
			var angle := rng.randf() * TAU
			var at := cluster + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(1.5, 5.0)
			_tree(timber, foliage, leaf_dark, leaf_cards, at, rng.randf_range(4.2, 6.2))

	_mesh(self, paving, _campus_finish("Exposed-aggregate paving", Color("#979182"), 2))
	_mesh(self, brick, _campus_finish("Foundry running-bond brick", Color("#8e5342"), 3), true)
	_mesh(self, concrete, _campus_finish("Inspection gallery stone", Color("#9e9688"), 4), true)
	_mesh(self, glass, _campus_finish("Steel-window glazing", Color("#475d68"), 5))
	_mesh(self, steel, _material("Oxidized structural steel", Color("#343e3c"), 0.53, 0.50))
	_mesh(self, zinc, _material("Weathered standing-seam zinc", Color("#76887d"), 0.60, 0.55), true)
	_mesh(self, timber, _material("Oiled timber and bark", Color("#675441"), 0.0, 0.86))
	_mesh(self, foliage, _campus_finish("Sunlit crown", Color("#657c45"), 6))
	_mesh(self, leaf_dark, _campus_finish("Shaded crown", Color("#445836"), 6))
	_build_leaf_cards(leaf_cards)

	_sign(self, "FOUNDRY  /  PROVING LOOP", Vector3(38.57, 6.37, 0.0), -PI * 0.5, 0.37)
	_sign(self, "INSPECTION GALLERY", Vector3(-38.55, 5.45, 2.0), PI * 0.5, 0.33)


func _build_service_yards(paving: SurfaceTool, brick: SurfaceTool, concrete: SurfaceTool,
	glass: SurfaceTool, steel: SurfaceTool, zinc: SurfaceTool) -> void:
	# Survey and maintenance buildings give each end of the loop a different
	# horizon. Their paved aprons start behind the existing guardrail.
	_box(paving, Vector3(-13.0, -0.025, 66.5), Vector3(35.0, 0.13, 18.0))
	_box(brick, Vector3(-18.0, 2.5, 70.0), Vector3(24.0, 5.0, 10.0))
	_box(zinc, Vector3(-18.0, 5.09, 70.0), Vector3(24.7, 0.26, 10.6))
	_box(concrete, Vector3(-18.0, 0.40, 64.97), Vector3(24.2, 0.84, 0.18))
	for bay in 5:
		var x := -28.2 + float(bay) * 5.0
		_box(steel, Vector3(x, 3.36, 64.89), Vector3(3.32, 1.88, 0.14))
		_box(glass, Vector3(x, 3.36, 64.80), Vector3(3.14, 1.70, 0.09))
		_box(steel, Vector3(x, 3.36, 64.74), Vector3(0.09, 1.76, 0.10))
	_box(brick, Vector3(-0.9, 1.68, 71.4), Vector3(10.2, 3.36, 7.0))
	_box(zinc, Vector3(-0.9, 3.41, 71.4), Vector3(10.7, 0.22, 7.5))
	_box(steel, Vector3(-1.0, 1.48, 67.86), Vector3(3.2, 2.88, 0.12))
	_beam(steel, Vector3(-10.4, 5.25, 69.5), Vector3(-10.4, 6.6, 69.5), 0.36)
	_box(zinc, Vector3(-10.4, 6.53, 69.5), Vector3(0.86, 0.19, 0.72))
	_sign(self, "SURVEY LAB", Vector3(-18.0, 4.67, 64.87), PI, 0.28)

	_box(paving, Vector3(9.0, -0.025, -65.6), Vector3(43.0, 0.13, 17.0))
	_box(brick, Vector3(9.4, 2.45, -69.2), Vector3(33.8, 4.9, 8.3))
	_box(concrete, Vector3(9.4, 4.89, -69.2), Vector3(34.0, 0.31, 8.47))
	_box(zinc, Vector3(9.4, 5.11, -69.2), Vector3(34.7, 0.16, 8.7))
	for bay in 4:
		var x := -2.75 + float(bay) * 8.1
		_box(steel, Vector3(x, 1.98, -64.98), Vector3(5.1, 3.87, 0.18))
		_box(zinc, Vector3(x, 1.92, -64.87), Vector3(4.87, 3.68, 0.11))
		for slat in 11:
			_box(steel, Vector3(x, 0.39 + float(slat) * 0.31, -64.80), Vector3(4.82, 0.035, 0.036))
		_box(concrete, Vector3(x - 2.72, 0.32, -64.30), Vector3(0.30, 0.70, 0.30))
		_box(concrete, Vector3(x + 2.72, 0.32, -64.30), Vector3(0.30, 0.70, 0.30))
	_sign(self, "TRACK MAINTENANCE", Vector3(9.4, 4.46, -64.93), 0.0, 0.31)


func _build_infield(paving: SurfaceTool, brick: SurfaceTool, concrete: SurfaceTool,
	steel: SurfaceTool, zinc: SurfaceTool) -> void:
	_box(paving, Vector3(0.0, -0.025, 0.0), Vector3(27.0, 0.15, 19.5))
	_box(concrete, Vector3(0.0, 0.27, 0.0), Vector3(13.9, 0.54, 10.5))
	_box(brick, Vector3(0.0, 1.66, -4.95), Vector3(13.8, 2.48, 0.56))
	for x: float in [-6.57, -2.19, 2.19, 6.57]:
		for z: float in [-4.5, 4.5]:
			_box(steel, Vector3(x, 2.44, z), Vector3(0.22, 4.84, 0.22))
		_beam(steel, Vector3(x, 4.12, -5.35), Vector3(x, 5.2, 5.35), 0.22)
	_quad(zinc, Vector3(-7.45, 4.21, -5.62), Vector3(7.45, 4.21, -5.62),
		Vector3(7.45, 5.3, 5.62), Vector3(-7.45, 5.3, 5.62))
	_beam(steel, Vector3(-7.45, 5.19, 5.62), Vector3(7.45, 5.19, 5.62), 0.16)
	for x: float in [-10.5, 10.5]:
		for z: float in [-6.3, 6.3]:
			_box(concrete, Vector3(x, 0.24, z), Vector3(3.7, 0.49, 3.4))


func _tree(bark: SurfaceTool, leaves: SurfaceTool, shade: SurfaceTool,
	leaf_cards: Array[Transform3D], at: Vector3, height: float) -> void:
	_beam(bark, at, at + Vector3.UP * height * 0.68, height * 0.043)
	for branch in 6:
		var angle := float(branch) * 2.40 + at.x * 0.04
		var reach := height * (0.19 + float(branch % 3) * 0.025)
		var tip := at + Vector3(cos(angle) * reach, height * (0.58 + float(branch % 3) * 0.13),
			sin(angle) * reach)
		_beam(bark, at + Vector3.UP * height * (0.35 + float(branch) * 0.03), tip, height * 0.023)
		_crown(shade if branch < 3 else leaves, tip, Vector3(height * 0.18, height * 0.18, height * 0.17))
		var phase := PI * 0.5 - angle
		for direction: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, phase + direction * 0.66) * Basis(Vector3.RIGHT, direction * 0.42)
			var dimensions := Vector3(height * 0.56, height * 0.50, 1.0)
			var offset := tip + Vector3(cos(angle), direction * 0.48, sin(angle)) * height * 0.11
			leaf_cards.append(Transform3D(turn.scaled_local(dimensions), offset))
	_crown(leaves, at + Vector3.UP * height * 0.92, Vector3(height * 0.18, height * 0.20, height * 0.17))


func _build_leaf_cards(cards: Array[Transform3D]) -> void:
	var path := "res://art/foliage.png"
	if not ResourceLoader.exists(path):
		return
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE
	material.set_shader_parameter("canopy", load(path) as Texture2D)
	var card := QuadMesh.new()
	card.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = card
	batch.instance_count = cards.size()
	for i in cards.size():
		batch.set_instance_transform(i, cards[i])
	var crowns := MultiMeshInstance3D.new()
	crowns.multimesh = batch
	crowns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowns)


func _crown(surface: SurfaceTool, at: Vector3, radius: Vector3) -> void:
	var top := at + Vector3.UP * radius.y
	var bottom := at - Vector3.UP * radius.y * 0.74
	for segment in 7:
		var a := TAU * float(segment) / 7.0
		var b := TAU * float(segment + 1) / 7.0
		var left := at + Vector3(cos(a) * radius.x, sin(a * 3.0) * radius.y * 0.20, sin(a) * radius.z)
		var right := at + Vector3(cos(b) * radius.x, sin(b * 3.0) * radius.y * 0.20, sin(b) * radius.z)
		_tri(surface, top, left, right)
		_tri(surface, bottom, right, left)


func _build_markers() -> void:
	var item_paint := _surface()
	for point in item_positions:
		_ring(item_paint, point, 0.92, 1.07, 0.026)
		_ring(item_paint, point, 0.17, 0.31, 0.026)
	_mesh(self, item_paint, _material("Equipment station enamel", Color("#639d9a"), 0.05, 0.76))

	_collection_markers = Node3D.new()
	_collection_markers.name = "SurveyTokenStations"
	add_child(_collection_markers)
	var survey_paint := _surface()
	for point in collection_positions:
		_ring(survey_paint, point, 0.82, 1.0, 0.029)
	_mesh(_collection_markers, survey_paint, _material("Survey station enamel", Color("#d1a752"), 0.04, 0.80))

	_checkpoint_markers = Node3D.new()
	_checkpoint_markers.name = "SectorGates"
	add_child(_checkpoint_markers)
	var sectors := _surface()
	var supports := _surface()
	var boards := _surface()
	var gold := _material("Sector gate panels", Color("#e5b555"), 0.15, 0.72)
	for i in checkpoint_positions.size():
		var point := checkpoint_positions[i]
		var index := route.find(point)
		var right := _edge_at(index).normalized()
		var forward := checkpoint_directions[i]
		_strip(sectors, point - forward * 0.38, point + forward * 0.38, right, right, -8.6, 8.6, 0.021)
		for side: float in [-1.0, 1.0]:
			var edge := point + right * side * (ROAD_HALF_WIDTH + 0.42)
			_box(supports, edge + Vector3.UP * 1.53, Vector3(0.12, 3.10, 0.12))
			var a := edge + right * 0.41
			var b := edge - right * 0.41
			_quad(boards, a + Vector3.UP * 2.3, b + Vector3.UP * 2.3,
				b + Vector3.UP * 3.18, a + Vector3.UP * 3.18)
			var facing := atan2(forward.x, forward.z)
			_sign(_checkpoint_markers, "%02d" % (i + 1), edge - forward * 0.032 + Vector3.UP * 2.75,
				facing + PI, 0.32, Color("#231f18"))
			_sign(_checkpoint_markers, "%02d" % (i + 1), edge + forward * 0.032 + Vector3.UP * 2.75,
				facing, 0.32, Color("#231f18"))
	_mesh(_checkpoint_markers, sectors, gold)
	_mesh(_checkpoint_markers, boards, gold)
	_mesh(_checkpoint_markers, supports, _material("Sector gate posts", Color("#404945"), 0.40, 0.55))


func _ring(surface: SurfaceTool, point: Vector3, inner: float, outer: float, elevation: float) -> void:
	var center := point + Vector3.UP * elevation
	for i in 16:
		var a := TAU * float(i) / 16.0
		var b := TAU * float(i + 1) / 16.0
		var first := Vector3(cos(a), 0.0, sin(a))
		var second := Vector3(cos(b), 0.0, sin(b))
		_quad(surface, center + first * inner, center + first * outer,
			center + second * outer, center + second * inner)


func _sign(parent: Node3D, title: String, at: Vector3, heading: float, height: float,
	ink: Color = Color("#eee4ce")) -> void:
	var label := Label3D.new()
	label.text = title
	label.font_size = 64
	label.pixel_size = height / float(label.font_size)
	label.outline_size = 0
	label.modulate = ink
	label.no_depth_test = false
	label.position = at
	label.rotation.y = heading
	parent.add_child(label)


func _strip(surface: SurfaceTool, a: Vector3, b: Vector3, edge_a: Vector3, edge_b: Vector3,
	left: float, right: float, height: float) -> void:
	var lift := Vector3.UP * height
	var p := a + edge_a * left + lift
	var q := a + edge_a * right + lift
	var r := b + edge_b * right + lift
	var s := b + edge_b * left + lift
	if left <= right:
		_quad(surface, q, p, s, r)
	else:
		_quad(surface, p, q, r, s)


func _wall(surface: SurfaceTool, a: Vector3, b: Vector3, bottom: float, top: float, side: float) -> void:
	if side < 0.0:
		_wall(surface, b, a, bottom, top, 1.0)
		return
	_quad(surface, a + Vector3.UP * bottom, b + Vector3.UP * bottom,
		b + Vector3.UP * top, a + Vector3.UP * top)


func _beam(surface: SurfaceTool, start: Vector3, end: Vector3, width: float) -> void:
	var y := start.direction_to(end)
	var x := y.cross(Vector3.UP).normalized() if absf(y.y) < 0.98 else Vector3.RIGHT
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	_box(surface, (start + end) * 0.5, Vector3(width, start.distance_to(end), width), Basis(x, y, z))


func _box(surface: SurfaceTool, center: Vector3, dimensions: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var x := basis.x * dimensions.x * 0.5
	var y := basis.y * dimensions.y * 0.5
	var z := basis.z * dimensions.z * 0.5
	var a := center - x - y - z
	var b := center + x - y - z
	var c := center + x + y - z
	var d := center - x + y - z
	var e := center - x - y + z
	var f := center + x - y + z
	var g := center + x + y + z
	var h := center - x + y + z
	_quad(surface, a, b, c, d)
	_quad(surface, f, e, h, g)
	_quad(surface, e, a, d, h)
	_quad(surface, b, f, g, c)
	_quad(surface, d, c, g, h)
	_quad(surface, e, f, b, a)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, b, normal, Vector2.RIGHT)
	_vertex(surface, c, normal, Vector2.ONE)
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, c, normal, Vector2.ONE)
	_vertex(surface, d, normal, Vector2.DOWN)


func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, Vector2.ZERO)
	_vertex(surface, b, normal, Vector2.RIGHT)
	_vertex(surface, c, normal, Vector2.DOWN)


func _vertex(surface: SurfaceTool, point: Vector3, normal: Vector3, uv: Vector2) -> void:
	surface.set_normal(normal)
	surface.set_uv(uv)
	surface.add_vertex(point)


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _mesh(parent: Node3D, surface: SurfaceTool, material: Material, casts_shadow: bool = false) -> void:
	surface.index()
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = material
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _campus_finish(title: String, ink: Color, finish: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = title
	material.shader = SURFACE
	material.set_shader_parameter("ink", ink)
	material.set_shader_parameter("finish", finish)
	return material


func _material(title: String, ink: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = title
	material.albedo_color = ink
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
