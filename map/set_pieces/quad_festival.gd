extends RefCounted
## The Quad festival in the infield of course 6. A lit main stage and its crowd
## face south across the lawn, market stalls line the infield paths, a gate and
## pennant strings frame the view from the bottom curve, and trees close the
## skyline beyond the start and east straights. The kit batches every part, and
## each footprint is reserved so campus trees, beds and trackside dressing plan
## around the festival.

const Kit := preload("res://map/set_pieces/set_piece_kit.gd")

const COURSE := 6
const SEED := 6060
## The stage centre in content metres. The kit stores its parts relative to it.
const STAGE := Vector3(65.5, 0.0, 279.7)
const STAGE_REACH := 4.9
const DECK := 1.1
const TRUSS := 5.1
## The audience stands in rows on the stage's local -z side.
const AUDIENCE_ROWS := 4
const AUDIENCE_CLAIMS: Array[Vector3] = [Vector3(-3.5, 0.0, -8.0), Vector3(0.0, 0.0, -8.0), Vector3(3.5, 0.0, -8.0)]
const AUDIENCE_REACH := 3.3
## Stalls as x, z, facing (0 north, 1 east, 2 south, 3 west) and palette.
const STALLS: Array[Vector4] = [
	Vector4(62.4, 298.4, 1, 0), Vector4(62.4, 302.4, 1, 1),
	Vector4(68.7, 298.8, 1, 2), Vector4(68.7, 302.8, 1, 3), Vector4(68.7, 306.6, 1, 4),
	Vector4(50.4, 290.6, 2, 5), Vector4(54.3, 290.6, 2, 0),
	Vector4(49.2, 298.2, 0, 1), Vector4(53.0, 298.2, 0, 2), Vector4(56.8, 298.2, 0, 3),
	Vector4(49.2, 302.6, 2, 4), Vector4(53.0, 302.6, 2, 5), Vector4(56.8, 302.6, 2, 0),
	Vector4(55.6, 280.2, 2, 1), Vector4(73.4, 277.6, 1, 2),
]
const STALL_REACH := 1.8
## Pennant strings zig-zag between these stalls' roofs, by index into STALLS.
const STRINGS := [[0, 2, 1, 3], [1, 4], [7, 5, 8, 6, 9]]
const CANVAS := ["#d9ae4f", "#f1e8d5", "#2c2b30", "#c75a43", "#3e7d89", "#7a5ca8"]
const TRIM := ["#2c2b30", "#c9a44e", "#d9ae4f", "#f1e8d5", "#f1e8d5", "#f3cf62"]
const BACKS := ["#f0e5cf", "#b98f53", "#3b3a41", "#ead9bd", "#d5e2df", "#e1d4ee"]
const PENNANTS := ["#d9ae4f", "#f1e8d5", "#c75a43", "#2c2b30", "#3e7d89", "#f3cf62"]
const DARK := "#2c2b30"
const GOLD := "#c9a44e"
const STEEL := "#c9c6bf"
const LAMP := "#ffe7b0"
## The gate over the north-south path, read from the bottom curve.
const GATE := Vector3(65.5, 0.0, 309.4)
const GATE_HALF := 1.8
const GATE_HEIGHT := 4.6
const TABLES: Array[Vector2] = [Vector2(74.2, 299.0), Vector2(74.2, 302.6)]
## Chatting groups as x, z and head count.
const GROUPS: Array[Vector3] = [
	Vector3(59.2, 309.8, 3), Vector3(52.6, 309.4, 4), Vector3(46.6, 294.4, 3), Vector3(76.4, 292.0, 3),
]
## Banner poles as x, z and yaw; the banner hangs off the pole on its -z side.
const POLES: Array[Vector3] = [
	Vector3(60.6, 283.2, PI * 0.5), Vector3(70.4, 283.2, -PI * 0.5),
	Vector3(59.6, 300.4, 0.0), Vector3(46.6, 300.4, 0.0),
]
## Trees beyond the start straight and the east straight and one inside the
## stage loop, as x, z, crown height and spread.
const TREES: Array[Vector4] = [
	Vector4(21.8, 299.6, 8.6, 6.4), Vector4(16.0, 301.4, 9.4, 6.8), Vector4(10.0, 299.5, 8.2, 6.0),
	Vector4(21.2, 310.3, 9.0, 6.6), Vector4(16.6, 311.8, 8.0, 5.8), Vector4(9.7, 310.5, 9.6, 7.0),
	Vector4(20.5, 321.9, 8.4, 6.2), Vector4(14.3, 321.7, 9.2, 6.6), Vector4(8.5, 321.7, 8.0, 6.0),
	Vector4(101.5, 262.0, 9.0, 6.6), Vector4(104.5, 270.0, 8.4, 6.2), Vector4(99.6, 276.4, 9.4, 6.8),
	Vector4(108.0, 262.5, 8.0, 6.0), Vector4(102.0, 282.5, 8.8, 6.4), Vector4(110.0, 276.0, 8.6, 6.2),
	Vector4(96.6, 288.4, 8.2, 6.0), Vector4(49.0, 279.6, 7.2, 5.4),
]
const TREE_REACH := 1.0

var _stage_built := false
var _gate_built := false
var _roofs := {}


## Builds the festival under the campus content and returns the kit census.
func build(campus, reservations: Array[Rect2]) -> Dictionary:
	var kit := Kit.new()
	kit.name = "Quad festival"
	campus._content.add_child(kit)
	kit.setup(campus, COURSE, reservations, STAGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var footprints: Array[Rect2] = []
	_stage(kit, rng, footprints)
	_stalls(kit, rng, footprints)
	_gate(kit, footprints)
	_tables(kit, rng, footprints)
	_groups(kit, rng, footprints)
	_poles(kit, rng, footprints)
	_pennants(kit)
	_trees(kit, footprints)
	kit.flush()
	# Reserve last, so the festival's own parts only had to avoid each other's claims.
	for area in footprints:
		kit.reserve(area)
	kit.block_dressing()
	return kit.census


func _stage(kit: Kit, rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	# The stage faces south, so its local -z points at the audience.
	var frame := Kit.ground_frame(STAGE.x, STAGE.z, PI)
	if not kit.fits(STAGE, STAGE_REACH):
		kit.skip("stage")
		return
	for spot in AUDIENCE_CLAIMS:
		if not kit.fits(frame * spot, AUDIENCE_REACH):
			kit.skip("audience")
			return
	kit.claim(STAGE, STAGE_REACH)
	for spot in AUDIENCE_CLAIMS:
		kit.claim(frame * spot, AUDIENCE_REACH)
	_stage_built = true
	var dark := Color(DARK)
	var gold := Color(GOLD)
	var steel := Color(STEEL)
	# Deck with a gold skirt and side steps.
	kit.part(Kit.Kind.BOX, frame, Vector3(0, DECK * 0.5, 0), Vector3(8.0, DECK, 5.0), dark)
	kit.part(Kit.Kind.BOX, frame, Vector3(0, 0.45, -2.52), Vector3(7.7, 0.7, 0.04), Color("#3b3a41"))
	for z: float in [-2.52, 2.52]:
		kit.part(Kit.Kind.BOX, frame, Vector3(0, 0.98, z), Vector3(8.06, 0.16, 0.06), gold, Kit.Finish.METAL)
	for side: float in [-1.0, 1.0]:
		kit.part(Kit.Kind.BOX, frame, Vector3(side * 4.02, 0.98, 0), Vector3(0.06, 0.16, 5.06), gold, Kit.Finish.METAL)
		for step in 3:
			var rise := 0.96 - 0.3 * step
			kit.part(Kit.Kind.BOX, frame, Vector3(side * (4.18 + 0.36 * step), rise * 0.5, 1.2), Vector3(0.36, rise, 1.3),
				Color("#4a4950"))
	_truss(kit, frame, steel, dark)
	# A backdrop behind the band with two hanging banners.
	kit.part(Kit.Kind.BOX, frame, Vector3(0, DECK + 1.8, 2.24), Vector3(7.3, 3.4, 0.08), Color("#3b3a41"))
	kit.part(Kit.Kind.BOX, frame, Vector3(0, DECK + 3.2, 2.19), Vector3(7.3, 0.22, 0.04), gold, Kit.Finish.METAL)
	for side: float in [-1.0, 1.0]:
		kit.banner(frame, Vector3(side * 2.4, DECK + 1.75, 2.12), Vector2(1.3, 2.7), Color(CANVAS[0] if side < 0 else CANVAS[3]),
			gold, rng.randf() * TAU, 0.3)
	_band(kit, frame, rng, dark, gold)
	_speakers(kit, frame, dark)
	# The name board above the front chord reads toward the audience.
	kit.part(Kit.Kind.BOX, frame, Vector3(0, TRUSS + 0.62, -2.3), Vector3(5.0, 0.9, 0.12), dark)
	kit.part(Kit.Kind.BOX, frame, Vector3(0, TRUSS + 0.62, -2.28), Vector3(5.16, 1.04, 0.06), gold, Kit.Finish.METAL)
	var face := Kit.ground_frame(STAGE.x, STAGE.z)
	kit.label("MAIN STAGE", face, Vector3(0, TRUSS + 0.62, 2.38), 0.0074, Color("#f3cf62"), dark)
	_audience(kit, frame, rng)
	footprints.append(Kit.plan_rect(frame, Rect2(-5.3, -2.6, 10.6, 5.2)))
	footprints.append(Kit.plan_rect(frame, Rect2(-5.9, -11.4, 11.8, 7.0)))


## Four truss towers, a top frame, a lattice under each chord and a row of
## glowing lamp cans aimed at the crowd.
func _truss(kit: Kit, frame: Transform3D, steel: Color, dark: Color) -> void:
	var corners: Array[Vector3] = [Vector3(-3.8, 0, -2.3), Vector3(3.8, 0, -2.3), Vector3(3.8, 0, 2.3), Vector3(-3.8, 0, 2.3)]
	for corner in corners:
		kit.beam(frame * (corner + Vector3.UP * DECK), frame * (corner + Vector3.UP * (TRUSS + 0.15)), 0.3, steel)
		kit.part(Kit.Kind.BOX, frame, corner + Vector3.UP * (DECK + 0.06), Vector3(0.6, 0.12, 0.6), dark, Kit.Finish.METAL)
	var drop := Vector3.DOWN * 0.5
	for i in 4:
		var a := corners[i] + Vector3.UP * TRUSS
		var b := corners[(i + 1) % 4] + Vector3.UP * TRUSS
		kit.beam(frame * a, frame * b, 0.3, steel)
		kit.beam(frame * (a + drop), frame * (b + drop), 0.07, steel, Kit.Finish.METAL, true)
		var bays := 10 if i % 2 == 0 else 6
		for n in bays:
			kit.beam(frame * a.lerp(b, float(n) / bays), frame * (a + drop).lerp(b + drop, float(n + 1) / bays), 0.05, steel,
				Kit.Finish.METAL, true)
	for n in 6:
		var x := -3.0 + 1.2 * n
		kit.part(Kit.Kind.BOX, frame, Vector3(x, TRUSS - 0.62, -2.3), Vector3(0.3, 0.42, 0.3), dark, Kit.Finish.METAL)
		kit.part(Kit.Kind.BALL, frame, Vector3(x, TRUSS - 0.7, -2.46), Vector3(0.24, 0.24, 0.08), Color(LAMP),
			Kit.Finish.PAINT, 1.4)


## A singer at the microphone, two guitarists in front of their amps and a
## drummer on a riser.
func _band(kit: Kit, frame: Transform3D, rng: RandomNumberGenerator, dark: Color, gold: Color) -> void:
	kit.person(frame, Vector3(0.0, DECK, -1.15), 0.0, Kit.Pose.CHEERING, rng)
	kit.part(Kit.Kind.FINE_BOX, frame, Vector3(0.0, DECK + 0.75, -1.62), Vector3(0.04, 1.5, 0.04), dark, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BALL, frame, Vector3(0.0, DECK + 1.52, -1.6), Vector3(0.09, 0.12, 0.09), dark, Kit.Finish.METAL)
	for side: float in [-1.0, 1.0]:
		var spot := Vector3(side * 2.3, DECK, -0.6)
		var yaw := -side * 0.35
		var turn := Basis(Vector3.UP, yaw)
		kit.person(frame, spot, yaw, Kit.Pose.STANDING, rng)
		kit.part(Kit.Kind.FINE_BOX, frame, spot + turn * Vector3(0.02, 1.0, -0.18), Vector3(0.62, 0.22, 0.07),
			Color("#b8483b") if side < 0 else Color("#3e6f9e"), Kit.Finish.PAINT, 0.0, turn * Basis(Vector3.BACK, 0.45))
		kit.part(Kit.Kind.BOX, frame, Vector3(side * 3.0, DECK + 0.42, 0.9), Vector3(0.75, 0.84, 0.45), dark)
		kit.part(Kit.Kind.BOX, frame, Vector3(side * 3.0, DECK + 0.42, 0.66), Vector3(0.62, 0.62, 0.03), Color("#55545a"),
			Kit.Finish.METAL)
	var riser := Vector3(0.0, DECK, 1.3)
	kit.part(Kit.Kind.BOX, frame, riser + Vector3(0, 0.15, 0), Vector3(2.6, 0.3, 1.7), Color("#3b3a41"))
	var seat := riser + Vector3(0, 0.3, 0.45)
	kit.part(Kit.Kind.FINE_BOX, frame, seat + Vector3(0, 0.25, 0.04), Vector3(0.36, 0.5, 0.36), dark)
	kit.person(frame, seat, 0.0, Kit.Pose.SEATED, rng)
	kit.part(Kit.Kind.BALL, frame, seat + Vector3(0, 0.36, -0.75), Vector3(0.6, 0.6, 0.36), Color("#f1e8d5"))
	for side: float in [-1.0, 1.0]:
		kit.part(Kit.Kind.BALL, frame, seat + Vector3(side * 0.36, 0.78, -0.62), Vector3(0.3, 0.18, 0.3), Color("#b8483b"))
		kit.part(Kit.Kind.FINE_BOX, frame, seat + Vector3(side * 0.78, 0.58, -0.55), Vector3(0.03, 1.16, 0.03), dark,
			Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BOX, frame, seat + Vector3(side * 0.78, 1.17, -0.55), Vector3(0.46, 0.02, 0.46), gold,
			Kit.Finish.METAL)


func _speakers(kit: Kit, frame: Transform3D, dark: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var stack := Vector3(side * 4.75, 0.0, -1.9)
		kit.part(Kit.Kind.BOX, frame, stack + Vector3(0, 0.9, 0), Vector3(1.0, 1.8, 0.9), dark)
		kit.part(Kit.Kind.BOX, frame, stack + Vector3(0, 2.2, 0.05), Vector3(0.9, 0.8, 0.8), dark)
		for y: float in [0.5, 1.3, 2.2]:
			kit.part(Kit.Kind.BALL, frame, stack + Vector3(0, y, -0.46), Vector3(0.5, 0.5, 0.04), Color("#55545a"),
				Kit.Finish.METAL)


## Rows of fans on the lawn, cheering, waving flags or just watching.
func _audience(kit: Kit, frame: Transform3D, rng: RandomNumberGenerator) -> void:
	for row in AUDIENCE_ROWS:
		var count := 6 + row % 2
		for n in count:
			var x := -5.2 + 10.4 * (float(n) + 0.5) / count + rng.randf_range(-0.35, 0.35)
			var z := -4.8 - 2.0 * row + rng.randf_range(-0.4, 0.4)
			var pick := rng.randf()
			var pose: Kit.Pose = Kit.Pose.STANDING
			if pick < 0.4:
				pose = Kit.Pose.CHEERING
			elif pick < 0.55:
				pose = Kit.Pose.WAVING
			kit.person(frame, Vector3(x, 0.0, z), PI + rng.randf_range(-0.3, 0.3), pose, rng,
				Color(PENNANTS[rng.randi() % PENNANTS.size()]))


func _stalls(kit: Kit, rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	for index in STALLS.size():
		var stall := STALLS[index]
		var at := Vector3(stall.x, 0.0, stall.y)
		var frame := Kit.ground_frame(stall.x, stall.y, -stall.z * PI * 0.5)
		var front := frame * Vector3(0, 0, -2.3)
		if not kit.fits(at, STALL_REACH, 2.5) or not kit.fits(front, 1.0):
			kit.skip("stall %d" % index)
			continue
		kit.claim(at, STALL_REACH)
		kit.claim(front, 1.0)
		var tone := int(stall.w)
		kit.stall(frame, Color(CANVAS[tone]), Color(TRIM[tone]), Color(BACKS[tone]), rng, 1 + rng.randi() % 2)
		_roofs[index] = frame * Vector3(0, 3.32, 0)
		footprints.append(Kit.plan_rect(frame, Rect2(-1.9, -3.4, 3.8, 5.4)))
		if index >= 2 and index <= 4:
			# The east row turns its back on the north-south path, so a flat
			# banner dresses the back wall there.
			kit.banner(frame, Vector3(0, 1.3, 1.72), Vector2(1.5, 1.4), Color(CANVAS[tone]), Color(GOLD), rng.randf() * TAU, 0.0)


func _gate(kit: Kit, footprints: Array[Rect2]) -> void:
	var posts: Array[Vector3] = [GATE + Vector3(-GATE_HALF, 0, 0), GATE + Vector3(GATE_HALF, 0, 0)]
	for post in posts:
		if not kit.fits(post, 0.5):
			kit.skip("gate")
			return
	for post in posts:
		kit.claim(post, 0.5)
	_gate_built = true
	var frame := Kit.ground_frame(GATE.x, GATE.z)
	var dark := Color(DARK)
	for side: float in [-1.0, 1.0]:
		kit.part(Kit.Kind.BOX, frame, Vector3(side * GATE_HALF, 0.25, 0), Vector3(0.62, 0.5, 0.62), Color(Kit.STONE),
			Kit.Finish.STONE)
		kit.part(Kit.Kind.BOX, frame, Vector3(side * GATE_HALF, GATE_HEIGHT * 0.5, 0), Vector3(0.32, GATE_HEIGHT, 0.32), dark,
			Kit.Finish.METAL)
		kit.part(Kit.Kind.BALL, frame, Vector3(side * GATE_HALF, GATE_HEIGHT + 0.2, 0), Vector3(0.44, 0.44, 0.44), Color(LAMP),
			Kit.Finish.PAINT, 1.2)
	kit.part(Kit.Kind.BOX, frame, Vector3(0, GATE_HEIGHT - 0.15, 0), Vector3(GATE_HALF * 2.0 + 0.5, 0.3, 0.3), dark,
		Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, frame, Vector3(0, GATE_HEIGHT - 0.85, 0), Vector3(3.3, 0.9, 0.12), Color(GOLD))
	kit.label("QUAD FEST", frame, Vector3(0, GATE_HEIGHT - 0.85, 0.07), 0.0062, dark, Color("#f1e8d5"))
	footprints.append(Rect2(GATE.x - GATE_HALF - 0.6, GATE.z - 0.6, GATE_HALF * 2.0 + 1.2, 1.2))


## Picnic tables with parasols, each with four people eating.
func _tables(kit: Kit, rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	var wood := Color(Kit.WOOD)
	for index in TABLES.size():
		var spot := TABLES[index]
		var at := Vector3(spot.x, 0.0, spot.y)
		if not kit.fits(at, 1.3):
			kit.skip("table %d" % index)
			continue
		kit.claim(at, 1.3)
		kit.census.props += 1
		# The long side runs north-south.
		var frame := Kit.ground_frame(spot.x, spot.y, PI * 0.5)
		kit.part(Kit.Kind.BOX, frame, Vector3(0, 0.75, 0), Vector3(1.8, 0.06, 0.8), wood)
		for x: float in [-0.7, 0.7]:
			kit.part(Kit.Kind.FINE_BOX, frame, Vector3(x, 0.37, 0), Vector3(0.07, 0.74, 0.72), wood)
		for z: float in [-0.66, 0.66]:
			kit.part(Kit.Kind.BOX, frame, Vector3(0, 0.44, z), Vector3(1.8, 0.05, 0.3), wood)
		kit.part(Kit.Kind.FINE_BOX, frame, Vector3(0, 1.2, 0), Vector3(0.05, 2.4, 0.05), Color(Kit.IRON), Kit.Finish.METAL)
		kit.part(Kit.Kind.ROOF, frame, Vector3(0, 2.05, 0), Vector3(2.3, 0.45, 2.3), Color(CANVAS[3 + index]))
		for x: float in [-0.45, 0.45]:
			kit.person(frame, Vector3(x, -0.02, 0.72), 0.0, Kit.Pose.SEATED, rng)
			kit.person(frame, Vector3(x, -0.02, -0.72), PI, Kit.Pose.SEATED, rng)
		footprints.append(Rect2(spot.x - 1.25, spot.y - 1.25, 2.5, 2.5))


func _groups(kit: Kit, rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	for crowd in GROUPS:
		var at := Vector3(crowd.x, 0.0, crowd.y)
		if not kit.fits(at, 1.2):
			kit.skip("group %s" % crowd)
			continue
		kit.claim(at, 1.2)
		kit.group(at, int(crowd.z), rng)
		footprints.append(Rect2(crowd.x - 1.2, crowd.y - 1.2, 2.4, 2.4))


func _poles(kit: Kit, rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	for index in POLES.size():
		var pole := POLES[index]
		var at := Vector3(pole.x, 0.0, pole.y)
		if not kit.fits(at, 0.6):
			kit.skip("pole %d" % index)
			continue
		kit.claim(at, 0.6)
		var tone := (index * 2 + 1) % CANVAS.size()
		kit.banner_pole(Kit.ground_frame(pole.x, pole.y, pole.z), Vector3.ZERO, 4.6, Color(CANVAS[tone]),
			Color(TRIM[tone]), rng.randf() * TAU)
		footprints.append(Rect2(pole.x - 0.8, pole.y - 0.8, 1.6, 1.6))


## Zig-zag strings between stall roofs and two long strings from the gate to
## the stage truss.
func _pennants(kit: Kit) -> void:
	for chain: Array in STRINGS:
		for n in range(1, chain.size()):
			if _roofs.has(chain[n - 1]) and _roofs.has(chain[n]):
				var a: Vector3 = _roofs[chain[n - 1]]
				var b: Vector3 = _roofs[chain[n]]
				kit.pennants(a, b, 0.45, PENNANTS, maxi(4, int(a.distance_to(b) / 0.55)))
	if not (_stage_built and _gate_built):
		return
	var stage := Kit.ground_frame(STAGE.x, STAGE.z, PI)
	var gate := Kit.ground_frame(GATE.x, GATE.z)
	for side: float in [-1.0, 1.0]:
		var a := gate * Vector3(side * GATE_HALF, GATE_HEIGHT + 0.05, 0)
		# The stage frame is turned, so its local -x lies on the gate's +x side.
		var b := stage * Vector3(-side * 3.8, TRUSS + 0.1, -2.3)
		kit.pennants(a, b, 1.1, PENNANTS, int(a.distance_to(b) / 0.6))


func _trees(kit: Kit, footprints: Array[Rect2]) -> void:
	var count := 0
	for tree in TREES:
		var at := Vector3(tree.x, 0.0, tree.y)
		if not kit.fits(at, TREE_REACH, 2.5, false):
			kit.skip("tree %s" % tree)
			continue
		kit.claim(at, TREE_REACH)
		kit.tree(at, tree.z, tree.w, 5, SEED + count * 31)
		footprints.append(Rect2(tree.x - TREE_REACH, tree.y - TREE_REACH, TREE_REACH * 2.0, TREE_REACH * 2.0))
		count += 1
