extends "res://map/interiors/interior_props.gd"
## Race-day dressing for the WALC atrium, shared by Bell Tower Circuit and
## Atrium Dash: study pods and club booths along the north wall under pier
## banners, a watch-party screen in the north-east corner, a coffee cart,
## study tables and a café inside the bend, a lounge by the east windows,
## belted lane edges with lane boards, pennant lines and crowds.
##
## Everything is visual only and built from the active course route, so it
## keeps clear of the lanes, the item rows and the recovery positions.

const AREA := Rect2(-8.1, -3.4, 49.8, 34.7)
const FLOOR := 0.09
const CEILING := 5.76
const NORTH_FACE := -3.42
const EAST_FACE := 41.76
const PRINT_GAP := 0.06
const POST_DEPTH := 1.0
const POST_STEP := 2.4
const BOARD_EVERY := 3
const BELTS := ["#b08d57", "#1d1d1f"]
const ROWS := [1.6, 2.2, 2.8]
const ROW_ODDS := [1.0, 0.7, 0.35]
const CLUSTER_STEP := 2.9
# Charcoal and gold bands along both lane edges, in metres beyond the edge.
const BORDER := Vector2(0.12, 0.8)
const BORDER_LINE := Vector2(0.8, 0.9)
const BORDER_COLOR := "#3f4346"
# Set pieces stand this far back from the lanes. Wall pieces and café tables
# stay under the camera, so they may come closer.
const BACK := 3.45
const WALL_MARGIN := 1.1
const LOW_MARGIN := 2.5
const HOOK := 5.2
const PENNANT := Vector2(0.42, 0.46)
# Centre of the right-hand bend between the north straight and the east run.
const BEND := Vector2(11.6, 23.6)
const SCREEN_AT := Vector2(38.0, 1.5)
const SCREEN_FACES := Vector2(20.0, 12.0)
# The shell's "ACTIVE LEARNING CLASSROOMS" sign on the north wall.
const SIGN_SPAN := Vector2(13.9, 16.7)
const CHROME := "#c9cdd0"
const TRUSS := "#b9bec2"
const SPEAKER := "#222326"
const SCREEN_GLOW := "#9fd3ff"
const FELTS := ["#2f6f73", "#4a5a6a", "#a5573a", "#6b7a3c"]
const CLUBS := [
	["#2b4e7a", "#f2c14e"], ["#8e2433", "#f4f1de"], ["#2f6f73", "#cfb991"],
	["#3d3a36", "#e8643c"], ["#5a3f2c", "#7bc67e"],
]
# North wall bays, centred under the upper windows.
const PODS := [-1.5, 7.5, 16.5, 25.5]
const BOOTHS := [3.0, 12.0, 21.0]
const EAST_BOOTHS := [7.9, 12.2]
const STUDY_TABLES := [Vector2(0.0, 13.0), Vector2(10.5, 13.0)]
const CAFE := Vector2(19.4, 22.0)
const SOFAS := [16.7, 23.3]
const SWAG_LINES := [-1.0, 6.0, 13.0]
const RADIAL_LINES := [-62.0, -38.0, -14.0]
const VISITORS := [
	Vector2(27.5, 1.0), Vector2(40.3, 28.4), Vector2(-6.9, 13.6), Vector2(0.0, 24.6),
	Vector2(2.4, 27.2), Vector2(16.2, 16.5), Vector2(14.6, 19.8), Vector2(-3.0, 28.8),
]

var missed := PackedStringArray()


func build(campus: Node) -> void:
	if not _begin(campus, AREA, FLOOR, 5):
		return
	_fixtures()
	# Set pieces claim their ground first, whole or not at all.
	_watch_party()
	_north_wall()
	_coffee_corner()
	_study_tables()
	_bend_cafe()
	_east_lounge()
	_wall_prints()
	_bunting()
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			inlay_lane_band(_chains[index], side, BORDER.x, BORDER.y, Color(BORDER_COLOR), 0.5, BAND_LIFT)
			inlay_lane_band(_chains[index], side, BORDER_LINE.x, BORDER_LINE.y, Color(GOLD), 1.0, LINE_LIFT)
			_belt_line(_chains[index], side)
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			_spectators(_chains[index], side, index)
	# Students and visitors take what room the crowd leaves.
	_students()
	_visitors()
	_finish()


## Keeps props off the shell's columns, reading tables, stair, sofas, portal
## jambs and the north partition.
func _fixtures() -> void:
	for x: float in [-5.3, 5.2, 15.8]:
		for z: float in [12.2, 27.7]:
			block(Rect2(x - 0.6, z - 0.6, 1.2, 1.2))
	for x: float in [-4.2, 3.0, 10.2]:
		for z: float in [16.0, 21.3]:
			block(Rect2(x - 2.35, z - 0.95, 4.7, 2.85))
	block(Rect2(3.6, 25.3, 9.9, 3.5))
	for z: float in SOFAS:
		block(Rect2(39.2, z - 1.75, 2.6, 3.5))
	block(Rect2(22.0, 30.4, 17.5, 1.3))
	block(Rect2(-4.3, -3.4, 0.9, 0.7))


## Claims a circle for a named set piece, or notes the miss.
func _site(p: Vector2, radius: float, title: String, margin := BACK) -> bool:
	if take(p, radius, margin):
		return true
	missed.append(title)
	return false


func _site_rect(frame: Transform3D, size: Vector2, title: String, margin := BACK) -> bool:
	if take_rect(frame, size, margin):
		return true
	missed.append(title)
	return false


# --- North wall --------------------------------------------------------------

## Felt study pods and club recruiting booths in turn along the north wall,
## each under an upper window bay.
func _north_wall() -> void:
	var random := rng(51)
	for n in PODS.size():
		var frame := spot(Vector2(PODS[n], -2.73), PI)
		if _site_rect(frame, Vector2(2.2, 1.3), "study pod %d" % n, WALL_MARGIN):
			_pod(frame, random, n)
	for n in BOOTHS.size():
		var frame := spot(Vector2(BOOTHS[n], -2.78), PI)
		if _site_rect(frame, Vector2(2.4, 1.2), "club booth %d" % n, WALL_MARGIN):
			_booth(frame, random, n)


## An open felt study pod facing -Z: back and side panels under a lit canopy,
## a desk with laptops and a lamp, two stools and, mostly, two students.
func _pod(frame: Transform3D, random: RandomNumberGenerator, n: int) -> void:
	_prop()
	var felt := Color(FELTS[n % FELTS.size()])
	part(Kind.BOX, frame, Vector3(0, 0.99, 0.6), Vector3(2.2, 1.86, 0.06), felt, Finish.FABRIC)
	for x: float in [-1.07, 1.07]:
		part(Kind.BOX, frame, Vector3(x, 0.95, 0.03), Vector3(0.06, 1.78, 1.2), felt.darkened(0.14), Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 1.93, 0.03), Vector3(2.26, 0.06, 1.26), Color(CREAM))
	part(Kind.FINE_BOX, frame, Vector3(0, 1.885, -0.52), Vector3(2.0, 0.03, 0.05), Color("#fff3d6"), Finish.PAINT, 1.0)
	print_part(frame, Vector3(0, 1.42, 0.565), Vector2(1.5, 0.62), Color(GOLD), felt.darkened(0.3), Shape.ART,
		fmod(n * 2.7, 7.9))
	part(Kind.BOX, frame, Vector3(0, 0.72, 0.3), Vector3(2.04, 0.04, 0.56), Color(WOOD))
	for x: float in [-0.95, 0.95]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.35, 0.3), Vector3(0.04, 0.7, 0.5), Color(IRON), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0.0, 0.9, 0.5), Vector3(0.03, 0.32, 0.03), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROUND, frame, Vector3(0.0, 1.08, 0.46), Vector3(0.2, 0.1, 0.2), Color("#f6e7c8"), Finish.PAINT, 0.9)
	for x: float in [-0.5, 0.5]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.748, 0.26), Vector3(0.32, 0.015, 0.22), Color("#3a3f45"), Finish.METAL)
		part(Kind.FINE_BOX, frame, Vector3(x, 0.86, 0.38), Vector3(0.32, 0.21, 0.012), Color(SCREEN_GLOW), Finish.GLOSS,
			0.6)
		part(Kind.ROD, frame, Vector3(x, 0.45, -0.12), Vector3(0.38, 0.05, 0.38), felt.lightened(0.2), Finish.FABRIC)
		part(Kind.FINE_ROD, frame, Vector3(x, 0.22, -0.12), Vector3(0.05, 0.42, 0.05), Color(CHROME), Finish.METAL)
		if random.randf() < 0.75:
			person(frame, Vector3(x, 0, -0.08), PI, Pose.SEATED, random)


## A club recruiting booth facing -Z: a pop-up backdrop, a dressed table with
## a poster, flyers, a cup and a tablet, and one or two members behind.
func _booth(frame: Transform3D, random: RandomNumberGenerator, n: int) -> void:
	_prop()
	var club: Array = CLUBS[n % CLUBS.size()]
	var field := Color(club[0])
	var trim := Color(club[1])
	part(Kind.BOX, frame, Vector3(0, 1.06, 0.52), Vector3(2.28, 1.96, 0.04), Color("#2a2c30"), Finish.METAL)
	print_part(frame, Vector3(0, 1.06, 0.495), Vector2(2.2, 1.88), field, trim, Shape.PANEL, fmod(n * 1.9, 7.9))
	for x: float in [-1.0, 1.0]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.03, 0.45), Vector3(0.4, 0.06, 0.3), Color("#2a2c30"), Finish.METAL)
	part(Kind.BOX, frame, Vector3(0, 0.38, -0.2), Vector3(1.8, 0.76, 0.62), field.darkened(0.12), Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.765, -0.2), Vector3(1.84, 0.02, 0.66), field, Finish.FABRIC)
	print_part(frame, Vector3(0, 0.42, -0.515), Vector2(1.1, 0.56), trim, field, Shape.POSTER, fmod(n * 3.1, 7.9))
	for k in 3:
		part(Kind.FINE_BOX, frame, Vector3(-0.7 + k * 0.22, 0.785 + k * 0.005, -0.3), Vector3(0.18, 0.02 + 0.01 * k, 0.24),
			pick(SIGNS, random))
	trophy(frame, Vector3(0.62, 0.775, -0.16), 0.34, Color(GOLD))
	part(Kind.FINE_BOX, frame, Vector3(0.1, 0.8, -0.24), Vector3(0.26, 0.012, 0.18), Color(SCREEN_GLOW), Finish.GLOSS, 0.6,
		Basis(Vector3.RIGHT, -0.5))
	var staff := 1 + int(random.randf() < 0.55)
	for k in staff:
		person(frame, Vector3((k - (staff - 1) * 0.5) * 0.8, 0, 0.26), random.randf_range(-0.2, 0.2), Pose.STAND,
			random, trim)


## A coffee cart against the north wall with a queue and café tables.
func _coffee_corner() -> void:
	var frame := spot(Vector2(30.0, -2.22), PI)
	if not _site_rect(frame.translated_local(Vector3(0, 0, 0.1)), Vector2(2.4, 2.0), "coffee cart"):
		return
	var random := rng(53)
	coffee_cart(frame, random, Color("#2f6f73"), Color(GOLD))
	var queued := 0
	for n in 4:
		var place := frame * Vector3(random.randf_range(-0.25, 0.25), 0, -1.25 - n * 0.68)
		if not take(_plan(place), 0.28, BACK):
			break
		person(Transform3D(frame.basis, place), Vector3.ZERO, PI + random.randf_range(-0.4, 0.4),
			Pose.PHONE if n == 2 else Pose.STAND, random)
		queued += 1
	if queued > 0:
		_prop()
	for table: Vector2 in [Vector2(27.6, 0.4), Vector2(33.2, -0.6)]:
		if _site(table, 1.25, "coffee table", LOW_MARGIN):
			cafe_set(spot(table, random.randf() * TAU), random, random.randi_range(1, 3))


# --- Watch party -------------------------------------------------------------

## A race broadcast on a video wall between truss towers in the north-east
## corner, facing the bend, with speaker stacks, benches of viewers and a
## checkered roundel on the floor.
func _watch_party() -> void:
	var frame := spot(SCREEN_AT, aim(SCREEN_AT, SCREEN_FACES))
	if not _site_rect(frame.translated_local(Vector3(0, 0, -0.3)), Vector2(8.0, 2.4), "watch party screen"):
		return
	_prop()
	part(Kind.BOX, frame, Vector3(0, 2.7, 0.08), Vector3(5.24, 3.04, 0.14), Color("#1b1c1f"), Finish.GLOSS)
	print_part(frame, Vector3(0, 2.7, -0.005), Vector2(5.0, 2.81), Color(INK), Color(GOLD), Shape.SCREEN, 0.0)
	for x: float in [-2.95, 2.95]:
		_truss(frame, Vector3(x, 0.04, 0.08), Vector3(x, 4.5, 0.08), 0.3)
		part(Kind.BOX, frame, Vector3(x, 0.02, 0.08), Vector3(0.8, 0.04, 0.8), Color(IRON), Finish.METAL)
	_truss(frame, Vector3(-3.1, 4.35, 0.08), Vector3(3.1, 4.35, 0.08), 0.3)
	for x: float in [-3.65, 3.65]:
		part(Kind.BOX, frame, Vector3(x, 0.55, 0.0), Vector3(0.62, 1.1, 0.56), Color(SPEAKER))
		part(Kind.BOX, frame, Vector3(x, 1.42, 0.0), Vector3(0.56, 0.64, 0.5), Color(SPEAKER))
		for y: float in [0.32, 0.8, 1.42]:
			part(Kind.FINE_ROD, frame, Vector3(x, y, -0.285), Vector3(0.32, 0.02, 0.32), Color("#3a3d42"), Finish.METAL,
				0.0, Basis(Vector3.RIGHT, PI * 0.5))
	_roundel(_plan(frame * Vector3(0, 0, -5.0)), 3.6, Color(GOLD))
	var random := rng(52)
	var seats := frame.basis * Basis(Vector3.UP, PI)
	for row in 3:
		var long := 3.2 + 0.6 * row
		var bench := Transform3D(seats, frame * Vector3(0, 0, -3.6 - 1.5 * row))
		if _site_rect(bench, Vector2(long, 0.6), "watch party bench %d" % row, 2.6):
			_bench_row(bench, random, long, 0.82)


## A square truss from `a` to `b` in frame space: four chords and zigzag
## lacing on every face.
func _truss(frame: Transform3D, a: Vector3, b: Vector3, section: float) -> void:
	var axis := (b - a).normalized()
	var side := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(side).normalized() * section * 0.5
	var v := axis.cross(u).normalized() * section * 0.5
	var corners: Array[Vector3] = [u + v, u - v, -u - v, -u + v]
	var metal := Color(TRUSS)
	for corner in corners:
		rod(Kind.FINE_ROD, frame, a + corner, b + corner, 0.04, metal)
	var length := a.distance_to(b)
	var bays := maxi(1, roundi(length / section))
	for n in bays:
		var p := a + axis * length * n / bays
		var q := a + axis * length * (n + 1) / bays
		for k in 4:
			var from := corners[k] if n % 2 == 0 else corners[(k + 1) % 4]
			var to := corners[(k + 1) % 4] if n % 2 == 0 else corners[k]
			rod(Kind.FINE_ROD, frame, p + from, q + to, 0.02, metal)


## A backless bench facing -Z with viewers seated along it at `odds`.
func _bench_row(frame: Transform3D, random: RandomNumberGenerator, long: float, odds: float) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.45, 0), Vector3(long, 0.05, 0.42), Color(WOOD))
	for x: float in [-long * 0.5 + 0.2, long * 0.5 - 0.2]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.215, 0), Vector3(0.06, 0.43, 0.38), Color(IRON), Finish.METAL)
	var seats := floori(long / 0.62)
	for n in seats:
		if random.randf() > odds:
			continue
		var x := (n - (seats - 1) * 0.5) * 0.62 + random.randf_range(-0.05, 0.05)
		person(frame, Vector3(x, 0, 0.08), random.randf_range(-0.12, 0.12), Pose.SEATED, random)


## A terrazzo roundel: a cream disc in ink and gold rings, a checkered band,
## an inner ring and spokes in `accent`.
func _roundel(centre: Vector2, radius: float, accent: Color) -> void:
	inlay_ring(centre, 0.0, radius, Color(CREAM), 0.5, RUG_LIFT, 40)
	inlay_ring(centre, radius, radius + 0.22, Color(INK), 0.5, RUG_LIFT + 0.002, 40)
	inlay_ring(centre, radius + 0.22, radius + 0.55, Color(GOLD), 1.0, RUG_LIFT + 0.002, 40)
	var inner := radius - 0.55
	var outer := radius - 0.15
	var segments := 24
	for n in segments:
		if n % 2 == 1:
			continue
		var a := Vector2.from_angle(TAU * n / segments)
		var b := Vector2.from_angle(TAU * (n + 1) / segments)
		inlay_quad(centre + a * inner, centre + a * outer, centre + b * outer, centre + b * inner, Color(INK), 0.5,
			RUG_LIFT + 0.004)
	inlay_ring(centre, 1.0, 1.35, accent, 1.0, RUG_LIFT + 0.004, 32)
	for n in 6:
		var d := Vector2.from_angle(TAU * n / 6.0)
		var w := d.orthogonal() * 0.12
		inlay_quad(centre + d * 1.35 + w, centre + d * inner + w, centre + d * inner - w, centre + d * 1.35 - w,
			accent, 1.0, RUG_LIFT + 0.004)


# --- Infield -----------------------------------------------------------------

## Long study tables with bench seats on the infield beside the straight.
func _study_tables() -> void:
	var random := rng(54)
	for n in STUDY_TABLES.size():
		var frame := spot(STUDY_TABLES[n], 0.0)
		if _site_rect(frame, Vector2(3.6, 1.9), "study table %d" % n, 2.1):
			_study_table(frame, random)


## A long table with benches on both sides and students at laptops.
func _study_table(frame: Transform3D, random: RandomNumberGenerator) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0, 0.73, 0), Vector3(3.2, 0.05, 0.9), Color(WOOD))
	for x: float in [-1.45, 1.45]:
		part(Kind.FINE_BOX, frame, Vector3(x, 0.355, 0), Vector3(0.06, 0.71, 0.8), Color(IRON), Finish.METAL)
	for side: float in [-1.0, 1.0]:
		part(Kind.BOX, frame, Vector3(0, 0.45, side * 0.7), Vector3(3.0, 0.05, 0.34), Color(DEEP_GOLD))
		for x: float in [-1.3, 1.3]:
			part(Kind.FINE_BOX, frame, Vector3(x, 0.215, side * 0.7), Vector3(0.05, 0.43, 0.3), Color(IRON), Finish.METAL)
		for k in 3:
			if random.randf() > 0.75:
				continue
			var x := -1.0 + k * 1.0 + random.randf_range(-0.1, 0.1)
			person(frame, Vector3(x, 0, side * 0.74), (0.0 if side > 0.0 else PI) + random.randf_range(-0.12, 0.12),
				Pose.SEATED, random)
			part(Kind.FINE_BOX, frame, Vector3(x, 0.762, side * 0.2), Vector3(0.3, 0.015, 0.2), Color("#3a3f45"),
				Finish.METAL)
			part(Kind.FINE_BOX, frame, Vector3(x, 0.865, side * 0.08), Vector3(0.3, 0.2, 0.012), Color(SCREEN_GLOW),
				Finish.GLOSS, 0.6)


## Café tables on a roundel inside the bend, around a potted tree.
func _bend_cafe() -> void:
	var random := rng(55)
	_roundel(CAFE, 2.9, Color("#2f6f73"))
	if _site(CAFE, 0.45, "café tree", LOW_MARGIN):
		potted_tree(spot(CAFE, 0.0), random, 2.4)
	for n in 3:
		var at := CAFE + Vector2.from_angle(TAU * n / 3.0 + 0.3) * 2.0
		if _site(at, 1.2, "café table", LOW_MARGIN):
			cafe_set(spot(at, random.randf() * TAU), random, random.randi_range(1, 3))


# --- East lounge -------------------------------------------------------------

## Rugs and guests at the east sofas, a tree and lamps between them and two
## club booths under the east windows.
func _east_lounge() -> void:
	var random := rng(56)
	for z: float in SOFAS:
		rug(Vector2(39.3, z), Vector2(3.4, 4.2), 0.0, Color("#3d4a5c"), Color(GOLD), Color("#8e2433"))
		for offset: float in [-0.8, 0.8]:
			_sit(Vector2(39.75, z + offset), PI * 0.5, 0.09, random, 0.7)
	if _site(Vector2(40.95, 20.0), 0.45, "lounge tree"):
		potted_tree(spot(Vector2(40.95, 20.0), 0.0), random, 2.2)
	for z: float in [14.6, 25.4]:
		if _site(Vector2(40.9, z), 0.25, "lounge lamp"):
			floor_lamp(spot(Vector2(40.9, z), 0.0))
	for n in EAST_BOOTHS.size():
		var frame := spot(Vector2(41.06, EAST_BOOTHS[n]), PI * 0.5)
		if _site_rect(frame, Vector2(2.4, 1.2), "east booth %d" % n):
			_booth(frame, random, n + BOOTHS.size())


# --- Walls and ceiling -------------------------------------------------------

## Gold and black banners on the north piers above and below the ledge,
## prints over the pods and booths, tall banners on the east piers and art
## under the east windows.
func _wall_prints() -> void:
	var north := Basis(Vector3.UP, PI)
	var face := NORTH_FACE + PRINT_GAP
	for k in 9:
		var x := 0.75 + 4.5 * k
		var gold := k % 2 == 0
		var field := Color(GOLD) if gold else Color(INK)
		var trim := Color(INK) if gold else Color(GOLD)
		var frame := Transform3D(north, Vector3(x, 0.0, face))
		wall_print(frame, Vector3(0, 4.47, 0), Vector2(0.56, 1.5), field, trim, Shape.PANEL, fmod(k * 1.3, 7.9))
		if x + 0.55 < SIGN_SPAN.x or x - 0.55 > SIGN_SPAN.y:
			wall_print(frame, Vector3(0, 1.95, 0), Vector2(1.0, 2.7), field, trim, Shape.PANEL, fmod(k * 2.1, 7.9))
	var random := rng(58)
	for k in 10:
		var x := -1.5 + 4.5 * k
		if x + 1.0 > SIGN_SPAN.x and x - 1.0 < SIGN_SPAN.y:
			continue
		wall_print(Transform3D(north, Vector3(x, 0.0, face)), Vector3(0, 2.76, 0), Vector2(1.9, 0.85),
			pick(SIGNS, random), pick(GOODS, random), Shape.ART if k % 2 == 0 else Shape.POSTER, fmod(k * 1.7, 7.9))
	var east := Basis(Vector3.UP, PI * 0.5)
	var east_face := EAST_FACE - PRINT_GAP
	for k in 6:
		var gold := k % 2 == 1
		wall_print(Transform3D(east, Vector3(east_face, 0.0, 1.55 + 4.7 * k)), Vector3(0, 3.73, 0), Vector2(1.1, 2.9),
			Color(GOLD) if gold else Color(INK), Color(INK) if gold else Color(GOLD), Shape.PANEL, fmod(k * 2.9, 7.9))
	for i in 7:
		wall_print(Transform3D(east, Vector3(east_face, 0.0, -0.8 + 4.7 * i)), Vector3(0, 1.5, 0), Vector2(2.2, 0.9),
			pick(SIGNS, random), pick(GOODS, random), Shape.ART, fmod(i * 1.1 + 0.4, 7.9))


## Pennant lines across the straight and fanned over the bend. Every pennant
## hangs above HANG_FLOOR.
func _bunting() -> void:
	for n in SWAG_LINES.size():
		var x: float = SWAG_LINES[n]
		var colors := [GOLD, INK, GOLD, CREAM, INK, BLOOMS[n % BLOOMS.size()]]
		_swag(Vector3(x, HOOK, NORTH_FACE + 0.3), Vector3(x, HOOK, 13.5), colors)
	for angle: float in RADIAL_LINES:
		var d := Vector2.from_angle(deg_to_rad(angle))
		var a := BEND + d * 9.5
		var b := BEND + d * 27.5
		_swag(Vector3(a.x, HOOK, a.y), Vector3(b.x, HOOK, b.y), BLOOMS)


## One sagging pennant string between ceiling hooks at `a` and `b`.
func _swag(a: Vector3, b: Vector3, colors: Array) -> void:
	for end: Vector3 in [a, b]:
		rod(Kind.FINE_ROD, Transform3D.IDENTITY, end, Vector3(end.x, CEILING, end.z), 0.02, Color(IRON))
	var span := Vector2(b.x - a.x, b.z - a.z).length()
	pennant_string(a, b, clampf(span * 0.005, 0.02, 0.06), 0.5, PENNANT, colors, Color(DEEP_GOLD), HANG_FLOOR)


# --- Lane edges --------------------------------------------------------------

## Chrome belt posts along the lane edge with taut belts and a lane board on
## every third span.
func _belt_line(chain: Dictionary, side: float) -> void:
	var total: float = chain.length
	var count := maxi(1, floori(total / POST_STEP))
	var previous := Vector3.ZERO
	var linked := false
	var color := Color(BELTS[0] if side > 0.0 else BELTS[1])
	var boards := 0
	for n in count + 1:
		var frame := lane_frame(chain, total * n / count, side, POST_DEPTH)
		if not take(_plan(frame.origin), 0.18):
			linked = false
			continue
		_prop()
		_belt_post(frame)
		var top := frame.origin + Vector3.UP * 0.88
		if linked and previous.distance_to(top) < 3.3:
			_belt(previous, top, color)
			if n % BOARD_EVERY == 0:
				# Chain order is travel order, so the chevrons run from post to post.
				var gold := boards % 2 == 1
				lane_board(previous + Vector3.DOWN * 0.88, frame.origin, frame.basis.z, top - previous,
					Color(GOLD) if gold else Color(INK), Color(INK) if gold else Color(GOLD))
				boards += 1
		previous = top
		linked = true


## A chrome queue post with a weighted base and a black belt head.
func _belt_post(frame: Transform3D) -> void:
	part(Kind.ROD, frame, Vector3(0, 0.015, 0), Vector3(0.32, 0.03, 0.32), Color(CHROME), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.46, 0), Vector3(0.055, 0.9, 0.055), Color(CHROME), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.9, 0), Vector3(0.075, 0.06, 0.075), Color(INK), Finish.GLOSS)


## A flat taut belt between two post heads in room space.
func _belt(a: Vector3, b: Vector3, color: Color) -> void:
	var along := _flat(b - a)
	var frame := Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), (a + b) * 0.5)
	part(Kind.FINE_BOX, frame, Vector3.ZERO, Vector3(a.distance_to(b), 0.05, 0.012), color, Finish.FABRIC)


func _spectators(chain: Dictionary, side: float, index: int) -> void:
	var total: float = chain.length
	var slots := maxi(1, floori(total / CLUSTER_STEP))
	for n in slots:
		var random := rng(index, int(side), n)
		var s := (n + 0.5) * total / slots
		var turn := _bend(chain, s) * side
		# The outside of the bend faces the screen and draws the biggest crowds.
		var odds := 0.92 if turn < -0.15 else 0.76
		if random.randf() > odds:
			continue
		var count := random.randi_range(2, 5)
		var accent := pick(SIGNS, random)
		var placed := 0
		for k in count:
			var along := (k - (count - 1) * 0.5) * 0.62 + random.randf_range(-0.08, 0.08)
			for row in ROWS.size():
				if row > 0 and random.randf() > ROW_ODDS[row]:
					break
				var depth: float = ROWS[row] + random.randf_range(-0.05, 0.1)
				var frame := lane_frame(chain, s + along + row * 0.3, side, depth)
				if not take(_plan(frame.origin), 0.27):
					continue
				var pose := crowd_pose(random, 0.14 if row == 0 else 0.06)
				person(frame, Vector3.ZERO, side * 0.22 + random.randf_range(-0.3, 0.3), pose, random, accent)
				placed += 1
		if placed > 0:
			_prop()


## Signed turn rate of the chain near `s`, positive turning right.
func _bend(chain: Dictionary, s: float) -> float:
	var a := lane_frame(chain, s - 6.0, 1.0, 0.0)
	var b := lane_frame(chain, s + 6.0, 1.0, 0.0)
	return -a.basis.x.cross(b.basis.x).y


# --- People ------------------------------------------------------------------

## Students at the shell's reading-table chairs.
func _students() -> void:
	var random := rng(57)
	for x: float in [-4.2, 3.0, 10.2]:
		for z: float in [16.0, 21.3]:
			for offset: float in [-1.05, 1.05]:
				_sit(Vector2(x + offset, z + 1.45), 0.0, 0.0, random, 0.8)


## Chatting groups in the open floor around the room.
func _visitors() -> void:
	var random := rng(59)
	for at: Vector2 in VISITORS:
		chat_group(at, random.randi_range(2, 4), random, BACK)


## Seats someone `lift` above the floor at `p` at `odds`. The seats are fixed
## room features, so only earlier props are checked.
func _sit(p: Vector2, yaw: float, lift: float, random: RandomNumberGenerator, odds: float) -> void:
	if random.randf() > odds or lane_gap(p) < BACK - 0.3 or not unclaimed(p, 0.3):
		return
	claim(p, 0.3)
	_prop()
	person(spot(p, yaw + random.randf_range(-0.15, 0.15)), Vector3(0, lift, 0), 0.0, Pose.SEATED, random)
