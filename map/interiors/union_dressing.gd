extends "res://map/interiors/interior_props.gd"
## Race-day dressing for the Union arcade, shared by Union Run and Union After
## Hours. A burgundy runner with a gold line edges both lanes, gold and wine
## banners hang on the arcade piers under swags of festoon bulbs, pennant
## lines cross the bays between the ceiling lamps and onlookers crowd the four
## doorways. The great hall gets a rug, armchairs, lamps and art around its
## fireplace and readers on its benches. The dining court gets diners, table
## settings with lit lamps, servers and lit menu boards.
##
## Everything is visual only and built from the active course route, so it
## keeps clear of the lanes, the item rows and the recovery positions.

const AREA := Rect2(150.15, 142.3, 20.8, 71.4)
const FLOOR := -0.025
const AXIS_X := 160.55
const NORTH_Z := 142.0
const MID_Z := 178.0
const BAY := 6.0
const PRINT_GAP := 0.06
# The great hall's oak boards and the leather bench seats, above FLOOR.
const OAK_LIFT := 0.0475
const SEAT_LIFT := 0.08
# Arcade faces in metres from the hall axis. The runner stops short of the
# bronze strips under the crossing arches.
const PIER_FACE := 5.88
const RUNNER_EDGE := 5.42
const RUNNER_LINE := 0.08
const RUNNER := "#6b352a"
const WINE := "#8e2433"
const BANNER := Vector2(0.44, 1.9)
const BANNER_TOP := 4.14
# The south crossing arch stands in front of this pier.
const BARE_PIER := 202.0
# Festoons swag between the pier capitals, in front of the window arches.
const FESTOON_FACE := 5.76
const FESTOON_HOOK := 4.44
const FESTOON_SAG := 0.15
const FESTOON_STEP := 0.4
const BULBS := ["#ffe3a8", "#f2c14e", "#ffe3a8", "#f6b26b"]
# Pennant lines cross the bays without ceiling lamps, under the side beams.
const PENNANT_BAYS := [1, 3, 7, 9, 11]
const PENNANT_HOOK := 4.57
const PENNANT_END := 5.98
const PENNANT := Vector2(0.36, 0.36)
# Window boxes stand under the arcade windows and displays, against the oak
# wainscot and clear of its stone skirting. The crossing arch fills bay 5.
const BOX_FACE := 5.98
const BOX := Vector3(2.6, 0.42, 0.2)
const BOXLESS_BAY := 5
# Doorway centres: the great hall lies west and the dining court east. The
# front row stands in the doorway, the back row just inside the room.
const WEST_DOORS := [187.0, 193.0]
const EAST_DOORS := [163.0, 169.0]
const WEST_DOOR_BAYS := [7, 8]
const EAST_DOOR_BAYS := [3, 4]
const DOOR_ROWS := [6.25, 6.95]
const SALON := Vector2(152.0, 190.0)
const SALON_WALL := 150.12
const FIRE_FACE := 150.38
const MANTEL_TOP := 1.6
const DINING := Vector2(169.1, 166.0)
const DINING_TABLES := [-3.92, 0.0, 3.92]
const DINING_TOP := 0.77
const DINING_WALL := 170.98
const MENU_FIELD := "#23302a"
const UPHOLSTERY := ["#7a2430", "#8e2433", "#6b352a", "#5a2a3a"]
const SHADE := "#f6e7c8"

var missed := PackedStringArray()


func build(campus: Node) -> void:
	if not _begin(campus, AREA, FLOOR, 7):
		return
	_fixtures()
	# Set pieces claim their ground first, whole or not at all.
	_great_hall()
	_dining_court()
	_doorways()
	_window_boxes()
	_pier_banners()
	_festoons()
	_pennants()
	_runner()
	_finish()


## Keeps props off the portal piers, the crossing-arch piers, the door jambs,
## the fireplace and the side-room benches and tables.
func _fixtures() -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in [141.6, 213.1]:
			block(_strip(side, 5.0, 6.5, z, z + 1.3))
		for z: float in [174.0, 202.0]:
			block(_strip(side, 5.45, 6.3, z - 1.2, z + 1.2))
		for z: float in (EAST_DOORS if side > 0.0 else WEST_DOORS):
			block(_strip(side, 5.8, 6.5, z - 1.45, z - 1.1))
			block(_strip(side, 5.8, 6.5, z + 1.1, z + 1.45))
	block(Rect2(149.8, 188.3, 1.05, 3.4))
	for end: float in [-1.0, 1.0]:
		block(Rect2(SALON.x - 0.8, SALON.y + end * 3.13 - 0.31, 1.6, 0.62))
		block(Rect2(SALON.x - 0.5, SALON.y + end * 2.05 - 0.31, 1.0, 0.62))
	for offset: float in DINING_TABLES:
		var z := DINING.y + offset
		block(Rect2(DINING.x - 0.64, z - 0.55, 1.28, 1.1))
		for end: float in [-1.0, 1.0]:
			block(Rect2(DINING.x - 0.79, z + end * 1.02 - 0.31, 1.58, 0.62))


## The ground from `near` to `far` metres off the hall axis on `side`, between
## `z0` and `z1`.
static func _strip(side: float, near: float, far: float, z0: float, z1: float) -> Rect2:
	var a := AXIS_X + side * near
	var b := AXIS_X + side * far
	return Rect2(minf(a, b), z0, absf(b - a), z1 - z0)


## Claims a circle for a named set piece, or notes the miss.
func _site(p: Vector2, radius: float, title: String) -> bool:
	if take(p, radius):
		return true
	missed.append(title)
	return false


func _site_rect(frame: Transform3D, size: Vector2, title: String) -> bool:
	if take_rect(frame, size):
		return true
	missed.append(title)
	return false


# --- Great hall ---------------------------------------------------------------

## A rug before the fireplace with two armchairs facing it, floor lamps beside
## it, a painting and candlesticks over the mantel, prints on the outer wall,
## books on the low tables and readers on the benches.
func _great_hall() -> void:
	var random := rng(71)
	_oak_rug(Vector2(151.75, SALON.y), Vector2(1.9, 2.7))
	var hearth := Vector2(150.6, SALON.y)
	for z: float in [-0.75, 0.75]:
		var p := Vector2(152.85, SALON.y + z)
		var frame := spot(p, aim(p, hearth)).translated(Vector3.UP * OAK_LIFT)
		if _site_rect(frame, Vector2(0.9, 0.86), "armchair"):
			armchair(frame, random, pick(UPHOLSTERY, random), true)
	for z: float in [-2.25, 2.25]:
		var p := Vector2(150.6, SALON.y + z)
		if _site(p, 0.22, "floor lamp"):
			floor_lamp(spot(p, 0.0).translated(Vector3.UP * OAK_LIFT))
	var east := Basis(Vector3.UP, -PI * 0.5)
	wall_print(Transform3D(east, Vector3(FIRE_FACE + PRINT_GAP, 0.0, SALON.y)), Vector3(0, 2.42, 0),
		Vector2(1.3, 0.85), Color(GOLD), Color(WINE), Shape.ART, 2.3, Color(BRASS))
	for z: float in [-1.1, 1.1]:
		_candlestick(Vector3(150.62, MANTEL_TOP, SALON.y + z))
	for z: float in [-3.7, 3.7]:
		wall_print(Transform3D(east, Vector3(SALON_WALL + PRINT_GAP, 0.0, SALON.y + z)), Vector3(0, 2.1, 0),
			Vector2(1.0, 0.75), pick(SIGNS, random), pick(GOODS, random), Shape.ART, fmod(z + 4.0, 7.9))
	for end: float in [-1.0, 1.0]:
		var top := Transform3D(Basis(Vector3.UP, random.randf_range(-0.3, 0.3)),
			Vector3(SALON.x, 0.46, SALON.y + end * 2.05))
		part(Kind.FINE_BOX, top, Vector3(-0.22, 0.02, 0.0), Vector3(0.26, 0.04, 0.2), pick(GOODS, random))
		part(Kind.FINE_BOX, top, Vector3(-0.2, 0.06, 0.01), Vector3(0.22, 0.04, 0.17), pick(GOODS, random))
		part(Kind.FINE_ROD, top, Vector3(0.2, 0.05, 0.05), Vector3(0.08, 0.1, 0.08), Color(CREAM), Finish.GLOSS)
	# Readers on the leather benches face the room.
	for end: float in [-1.0, 1.0]:
		for x: float in [-0.4, 0.4]:
			_sit(Vector2(SALON.x + x, SALON.y + end * 3.08), 0.0 if end > 0.0 else PI, SEAT_LIFT, random, 0.8)


## A woven rug on the great hall's oak floor, laid like `rug` but lifted clear
## of the boards.
func _oak_rug(centre: Vector2, size: Vector2) -> void:
	var lift := OAK_LIFT + 0.004
	inlay_rect(centre, size, 0.0, Color(DEEP_GOLD), 0.0, lift)
	inlay_rect(centre, size - Vector2(0.24, 0.24), 0.0, Color("#6e1f2a"), 0.0, lift + 0.002)
	var x := Vector2(size.x * 0.5 - 0.4, 0.0)
	var z := Vector2(0.0, size.y * 0.5 - 0.4)
	inlay_quad(centre - x, centre - z, centre + x, centre + z, Color(CREAM), 0.0, lift + 0.004)
	inlay_rect(centre, Vector2(0.44, 0.44), PI * 0.25, Color(DEEP_GOLD), 0.0, lift + 0.006)


## A brass candlestick with a lit candle standing at `base` in room space.
func _candlestick(base: Vector3) -> void:
	var room := Transform3D.IDENTITY
	part(Kind.FINE_ROD, room, base + Vector3(0, 0.01, 0), Vector3(0.12, 0.02, 0.12), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROD, room, base + Vector3(0, 0.13, 0), Vector3(0.035, 0.24, 0.035), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROD, room, base + Vector3(0, 0.31, 0), Vector3(0.045, 0.12, 0.045), Color(CREAM))
	part(Kind.FINE_ROUND, room, base + Vector3(0, 0.4, 0), Vector3(0.035, 0.06, 0.035), Color("#ffb347"),
		Finish.PAINT, 1.6)


# --- Dining court -------------------------------------------------------------

## Lit menu boards on the outer wall, two servers by them, a setting with a
## lit lamp on every table and diners on the benches.
func _dining_court() -> void:
	var random := rng(73)
	var west := Basis(Vector3.UP, PI * 0.5)
	for n in DINING_TABLES.size():
		var frame := Transform3D(west, Vector3(DINING_WALL - PRINT_GAP, 0.0, DINING.y + DINING_TABLES[n]))
		wall_print(frame, Vector3(0, 2.05, 0), Vector2(0.9, 1.1), Color(MENU_FIELD), Color(GOLD), Shape.LIT_BOARD,
			fmod(n * 2.3 + 0.5, 7.9))
	titled_board(Transform3D(west, Vector3(DINING_WALL - PRINT_GAP, 0.0, DINING.y)), Vector3(0, 2.86, 0),
		Vector2(0.9, 0.26), "MENU", 0.16, Color(GOLD), Color(MENU_FIELD), Color(BRASS))
	for z: float in [-1.96, 1.96]:
		var p := Vector2(170.35, DINING.y + z)
		if _site(p, 0.27, "server"):
			_server(spot(p, PI * 0.5 + random.randf_range(-0.3, 0.3)), random, z > 0.0)
	for offset: float in DINING_TABLES:
		var z := DINING.y + offset
		_table_setting(Vector3(DINING.x, DINING_TOP, z), random)
		# Diners face the table from both benches.
		for end: float in [-1.0, 1.0]:
			for x: float in [-0.4, 0.4]:
				_sit(Vector2(DINING.x + x, z + end * 0.97), 0.0 if end > 0.0 else PI, SEAT_LIFT, random, 0.75)


## Plates, food and cups for four on a dining table whose top centre is
## `top`, with a small lit lamp and a bud vase in the middle.
func _table_setting(top: Vector3, random: RandomNumberGenerator) -> void:
	_prop()
	var frame := Transform3D(Basis.IDENTITY, top)
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.3, 0.3]:
			part(Kind.FINE_ROD, frame, Vector3(x, 0.008, z), Vector3(0.24, 0.012, 0.24), Color(CREAM), Finish.GLOSS)
			part(Kind.FINE_ROUND, frame, Vector3(x, 0.03, z), Vector3(0.12, 0.05, 0.1), pick(GOODS, random))
			part(Kind.FINE_ROD, frame, Vector3(x + 0.17, 0.05, z * 0.7), Vector3(0.06, 0.09, 0.06), pick(SIGNS, random),
				Finish.GLOSS)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.01, 0), Vector3(0.1, 0.02, 0.1), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.1, 0), Vector3(0.02, 0.18, 0.02), Color(BRASS), Finish.METAL)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.22, 0), Vector3(0.16, 0.1, 0.16), Color(SHADE), Finish.FABRIC, 0.9)
	part(Kind.FINE_ROD, frame, Vector3(0, 0.06, 0.16), Vector3(0.05, 0.12, 0.05), Color("#9fc2b0"), Finish.GLOSS)
	part(Kind.FINE_ROUND, frame, Vector3(0, 0.14, 0.16), Vector3(0.08, 0.07, 0.08), pick(BLOOMS, random))


## A server in a cream apron facing -Z, with a tray of cups when `tray`.
func _server(frame: Transform3D, random: RandomNumberGenerator, tray: bool) -> void:
	_prop()
	# Servers are grown-ups: skip any draw that would make `person` a child.
	var state := random.state
	while random.randf() < 0.1:
		state = random.state
	random.state = state
	person(frame, Vector3.ZERO, 0.0, Pose.STAND, random)
	part(Kind.FINE_BOX, frame, Vector3(0, 0.78, -0.125), Vector3(0.34, 0.66, 0.02), Color(CREAM), Finish.FABRIC)
	if tray:
		part(Kind.FINE_ROD, frame, Vector3(0.3, 1.12, -0.18), Vector3(0.36, 0.02, 0.36), Color(BRASS), Finish.METAL)
		for x: float in [0.22, 0.36]:
			part(Kind.FINE_ROD, frame, Vector3(x, 1.17, -0.18), Vector3(0.06, 0.09, 0.06), Color(CREAM), Finish.GLOSS)


# --- Doorways -----------------------------------------------------------------

## Onlookers crowd the doorways to the great hall and the dining court, turned
## toward the oncoming karts.
func _doorways() -> void:
	for z: float in WEST_DOORS:
		_onlookers(-1.0, z)
	for z: float in EAST_DOORS:
		_onlookers(1.0, z)


func _onlookers(side: float, door: float) -> void:
	var random := rng(75, int(side), int(door))
	var accent := pick(SIGNS, random)
	var placed := 0
	for row in DOOR_ROWS.size():
		var depth: float = DOOR_ROWS[row]
		var spots: Array = [-0.62, 0.0, 0.62] if row == 0 else [-0.31, 0.31]
		# The great hall's oak floor starts just inside the west doorways.
		var lift := OAK_LIFT if row > 0 and side < 0.0 else 0.0
		for along: float in spots:
			if row > 0 and random.randf() > 0.7:
				continue
			var p := Vector2(AXIS_X + side * depth, door + along + random.randf_range(-0.03, 0.03))
			if not take(p, 0.27):
				continue
			var frame := spot(p, side * (PI * 0.5 + 0.3) + random.randf_range(-0.25, 0.25))
			var pose := crowd_pose(random, 0.15 if row == 0 else 0.05)
			person(frame.translated(Vector3.UP * lift), Vector3.ZERO, 0.0, pose, random, accent)
			placed += 1
	if placed > 0:
		_prop()


# --- Walls and ceiling --------------------------------------------------------

## Slim boxes of greenery and blooms under the arcade windows and displays,
## below the sills.
func _window_boxes() -> void:
	var random := rng(79)
	for side: float in [-1.0, 1.0]:
		var doors: Array = EAST_DOOR_BAYS if side > 0.0 else WEST_DOOR_BAYS
		for index in 12:
			if index == BOXLESS_BAY or index in doors:
				continue
			var p := Vector2(AXIS_X + side * (BOX_FACE - BOX.z * 0.5), NORTH_Z + (index + 0.5) * BAY)
			# The box runs along the wall with its front toward the lane.
			var frame := spot(p, side * PI * 0.5)
			if _site_rect(frame, Vector2(BOX.x, BOX.z), "window box"):
				_window_box(frame, random)


## A dark wood trough with a brass rim under a row of greenery and blooms.
func _window_box(frame: Transform3D, random: RandomNumberGenerator) -> void:
	_prop()
	var green := pick(LEAVES, random)
	part(Kind.BOX, frame, Vector3(0, BOX.y * 0.5, 0), BOX, Color(DARK_WOOD), Finish.PAINT)
	part(Kind.FINE_BOX, frame, Vector3(0, BOX.y + 0.01, 0), Vector3(BOX.x + 0.04, 0.02, BOX.z + 0.04), Color(BRASS),
		Finish.METAL)
	var lobes := 6
	for n in lobes:
		var x := (n - (lobes - 1) * 0.5) * (BOX.x / lobes)
		var size := random.randf_range(0.26, 0.34)
		part(Kind.FINE_ROUND, frame, Vector3(x, BOX.y + size * 0.3, 0.0), Vector3(size * 1.3, size * 0.8, 0.27),
			green.lightened(random.randf_range(0.0, 0.12)), Finish.LEAF)
	for n in 5:
		var x := random.randf_range(-BOX.x * 0.42, BOX.x * 0.42)
		part(Kind.FINE_ROUND, frame, Vector3(x, BOX.y + 0.27, random.randf_range(-0.04, 0.04)), Vector3(0.1, 0.1, 0.1),
			pick(BLOOMS, random))


## Gold and wine banners on the arcade piers, each under a brass bar.
func _pier_banners() -> void:
	for side: float in [-1.0, 1.0]:
		var facing := Basis(Vector3.UP, side * PI * 0.5)
		for k in range(1, 12):
			var z := NORTH_Z + k * BAY
			if is_equal_approx(z, BARE_PIER):
				continue
			var gold := (k + int(side > 0.0)) % 2 == 0
			var frame := Transform3D(facing, Vector3(AXIS_X + side * (PIER_FACE - PRINT_GAP), 0.0, z))
			part(Kind.FINE_ROD, frame, Vector3(0, BANNER_TOP, -0.01), Vector3(0.035, BANNER.x + 0.06, 0.035),
				Color(BRASS), Finish.METAL, 0.0, Basis(Vector3.BACK, PI * 0.5))
			wall_print(frame, Vector3(0, BANNER_TOP - 0.02 - BANNER.y * 0.5, 0), BANNER,
				Color(GOLD) if gold else Color(WINE), Color(INK) if gold else Color(GOLD), Shape.PANEL,
				fmod(k * 1.7 + side + 1.0, 7.9), Color(BRASS))


## Swags of warm festoon bulbs between the pier capitals along both walls,
## high over the windows and the camera.
func _festoons() -> void:
	var random := rng(77)
	for side: float in [-1.0, 1.0]:
		var x := AXIS_X + side * FESTOON_FACE
		for k in range(1, 11):
			_festoon(Vector3(x, FESTOON_HOOK, NORTH_Z + k * BAY), Vector3(x, FESTOON_HOOK, NORTH_Z + (k + 1) * BAY),
				random)
		for k in range(1, 12):
			part(Kind.FINE_ROUND, Transform3D.IDENTITY, Vector3(x, FESTOON_HOOK, NORTH_Z + k * BAY),
				Vector3(0.06, 0.06, 0.06), Color(BRASS), Finish.METAL)


## One sagging festoon from `a` to `b`: a dark cable with bulbs hung under it.
func _festoon(a: Vector3, b: Vector3, random: RandomNumberGenerator) -> void:
	_prop()
	var count := maxi(2, roundi(a.distance_to(b) / FESTOON_STEP))
	var previous := a
	for n in range(1, count + 1):
		var t := float(n) / count
		var point := a.lerp(b, t) + Vector3.DOWN * FESTOON_SAG * 4.0 * t * (1.0 - t)
		if n % 3 == 0 or n == count:
			rod(Kind.FINE_ROD, Transform3D.IDENTITY, previous, point, 0.012, Color(IRON))
			previous = point
		if n < count:
			part(Kind.FINE_ROUND, Transform3D.IDENTITY, point + Vector3.DOWN * 0.06, Vector3(0.075, 0.095, 0.075),
				pick(BULBS, random), Finish.GLOSS, 1.6)


## Pennant lines across the bays between the ceiling lamps, strung under the
## side beams and hung clear of the camera.
func _pennants() -> void:
	for n in PENNANT_BAYS.size():
		var z: float = NORTH_Z + (PENNANT_BAYS[n] + 0.5) * BAY
		var a := Vector3(AXIS_X - PENNANT_END, PENNANT_HOOK, z)
		var b := Vector3(AXIS_X + PENNANT_END, PENNANT_HOOK, z)
		for end: Vector3 in [a, b]:
			part(Kind.FINE_ROUND, Transform3D.IDENTITY, end, Vector3(0.07, 0.07, 0.07), Color(BRASS), Finish.METAL)
		var colors := [GOLD, WINE, CREAM, INK] if n % 2 == 0 else [WINE, GOLD, INK, CREAM]
		pennant_string(a, b, 0.04, 0.45, PENNANT, colors, Color(DEEP_GOLD), HANG_FLOOR)


# --- Floor and people ---------------------------------------------------------

## A burgundy runner with a gold outer line along both lane edges.
func _runner() -> void:
	var far := RUNNER_EDGE - lane_cross(Vector2(AXIS_X, MID_Z)).basis.x.length()
	if far < 0.12 + RUNNER_LINE + 0.1:
		return
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			inlay_lane_band(_chains[index], side, 0.12, far - RUNNER_LINE, Color(RUNNER), 0.0, BAND_LIFT)
			inlay_lane_band(_chains[index], side, far - RUNNER_LINE, far, Color(GOLD), 1.0, LINE_LIFT)


## Seats someone `lift` above the floor at `p` at `odds`. The seats are fixed
## room features, so only earlier props are checked.
func _sit(p: Vector2, yaw: float, lift: float, random: RandomNumberGenerator, odds: float) -> void:
	if random.randf() > odds or lane_gap(p) < CLEARANCE + 0.3 or not unclaimed(p, 0.3):
		return
	claim(p, 0.3)
	_prop()
	person(spot(p, yaw + random.randf_range(-0.15, 0.15)), Vector3(0, lift, 0), 0.0, Pose.SEATED, random)
