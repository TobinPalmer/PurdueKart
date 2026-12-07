extends "res://map/interiors/interior_props.gd"
## Race-day dressing for the Stewart Center foyer. A gold terrazzo border runs
## along both lane edges, with brass stanchions, velvet ropes and low chevron
## boards behind it and spectators packed behind them. Set pieces fill the
## plaza inside the hairpin, the reading-room aisles, the gallery plinths and
## the foyer corners, with visitors between them. Pennant strings, banners and
## painted title boards dress the ceiling and walls. Every prop is batched by
## the shared interior helper and clears the lane quads of the course being
## built.

const AREA := Rect2(11.75, 149.0, 63.5, 54.1)
const FLOOR := 0.09
const CEILING := 4.82
const STANCHION_DEPTH := 1.2
const STANCHION_STEP := 2.4
const ROWS := [1.85, 2.5, 3.15]
const ROW_ODDS := [1.0, 0.6, 0.28]
const CLUSTER_STEP := 2.9
const ROPES := ["#8e2433", "#7a1f2c"]
# Every third rope span on each side gets a low chevron board.
const BOARD_EVERY := 3
# Lane-edge floor border: a gold terrazzo band and a brass line, in metres
# beyond the lane edge, inside the stanchions.
const BORDER := Vector2(0.12, 0.86)
const BORDER_LINE := Vector2(0.86, 0.94)
const BORDER_COLOR := "#cdb68a"
# Set pieces keep this far beyond the lane edge: behind the back crowd row.
const BACK := 3.45
# Centre of the hairpin, and the plaza sculpture inside it.
const HUB := Vector2(40.5, 179.0)
const PLAZA := Vector2(40.5, 172.0)
# The sculpture's polar axis tilt from vertical: West Lafayette, 40.4 degrees N.
const POLE_TILT := 0.866
const STONE := "#e3dccb"
const SHOW_GOLD := "#d8b45a"
const GALLERY := ["#b08e59", "#8b5043", "#5f6b70"]
# Reading-room aisle display cases: x, z and the side they face, -1 west.
const AISLE_CASES := [
	Vector3(33.4, 184.0, -1.0), Vector3(33.4, 190.5, -1.0), Vector3(33.4, 197.0, -1.0),
	Vector3(46.6, 184.0, 1.0), Vector3(46.6, 190.5, 1.0), Vector3(46.6, 197.0, 1.0),
]
const AISLE_TREES := [Vector2(33.3, 187.25), Vector2(33.3, 193.75), Vector2(46.7, 187.25), Vector2(46.7, 193.75)]
# Pennant strings hang from hooks just under the beams and slats.
const HOOK := 4.68
const PENNANT := Vector2(0.42, 0.46)
# Swag anchors west to east: the walls and the wood slat groups. Rows over the
# reading room stop short of its roof; a negative anchor breaks the row.
const SWAGS := [12.2, 16.48, 36.08, 45.98, 66.48, 73.0]
const PARTED_SWAGS := [12.2, 16.48, 33.6, -1.0, 46.4, 66.48, 73.0]
# Rows run under the beams and between the lamp bands.
const PENNANT_ROWS := [153.0, 170.0, 182.75, 195.5, 201.0]
# Lines across the hairpin apex, clear of the lamp columns, beam to beam.
const APEX_LINES := [31.5, 34.3, 37.6, 41.6, 45.0, 48.2, 50.6]
const APEX_BEAMS := [153.0, 161.5, 170.0]
# Ceiling-hung banners stay this far from every lane, outside the camera's
# reach as it swings through the bends.
const BANNER_CLEAR := 3.4
const BANNER_SIZE := Vector2(1.3, 2.3)
const BANNER_TOP := 4.6
const GALLERY_FACE := 73.15
# Visitors chatting in the foyers, away from the lanes.
const VISITORS := [
	Vector2(13.9, 163.6), Vector2(13.9, 168.2), Vector2(13.9, 186.6),
	Vector2(24.6, 152.4), Vector2(30.4, 151.5), Vector2(47.6, 151.5), Vector2(52.9, 152.5), Vector2(59.7, 152.4),
	Vector2(67.3, 151.9), Vector2(36.5, 201.6), Vector2(43.5, 201.6),
	Vector2(71.0, 162.25), Vector2(71.0, 171.55), Vector2(71.0, 180.85), Vector2(71.0, 190.15),
]

## Set pieces that did not fit the course being built.
var missed := PackedStringArray()


func build(campus: Node) -> void:
	if not _begin(campus, AREA, FLOOR, 2):
		return
	_fixtures()
	# Set pieces claim their ground first, whole or not at all.
	_plaza()
	_aisles()
	_gallery_pieces()
	_lounge()
	_showcase()
	_coffee_corner()
	_info_corner()
	_trophy_corner()
	_banners()
	_gallery_hangings()
	_bunting()
	_signs()
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			inlay_lane_band(_chains[index], side, BORDER.x, BORDER.y, Color(BORDER_COLOR), 0.5, BAND_LIFT)
			inlay_lane_band(_chains[index], side, BORDER_LINE.x, BORDER_LINE.y, Color(BRASS), 1.0, LINE_LIFT)
			_stanchion_line(_chains[index], side)
	for index in _chains.size():
		for side: float in [1.0, -1.0]:
			_spectators(_chains[index], side, index)
	# Visitors take what room the crowd leaves.
	_visitors()
	_bench_sitters()
	_finish()


## Keeps props off the shell's pillars, benches, reading room, gallery and
## entrances.
func _fixtures() -> void:
	for x: float in [15.65, 66.35]:
		for z: float in [158.2, 173.9, 189.4, 202.0]:
			block(Rect2(x - 0.5, z - 0.5, 1.0, 1.0))
	for z: float in [158.7, 182.1, 199.5]:
		block(Rect2(12.0, z - 1.9, 1.1, 3.8))
	for x: float in [20.5, 55.8, 63.5]:
		block(Rect2(x - 2.55, 149.9, 5.1, 1.5))
	block(Rect2(34.0, 179.3, 12.0, 21.1))
	for i in 5:
		block(Rect2(73.1, 157.6 + 9.3 * i - 2.2, 2.3, 4.4))
	for i in 4:
		block(Rect2(66.9, 160.65 + 9.3 * i - 0.8, 2.7, 1.6))
	block(Rect2(28.4, 148.5, 21.2, 1.4))
	for x: float in [13.0, 26.7, 51.3, 67.9]:
		block(Rect2(x - 0.4, 148.5, 0.8, 0.6))
	for x: float in [25.0, 56.0]:
		block(Rect2(x - 7.4, 202.0, 14.8, 2.5))


## Claims a circle behind the crowd for a named set piece, or notes the miss.
func _site(p: Vector2, radius: float, title: String) -> bool:
	if take(p, radius, BACK):
		return true
	missed.append(title)
	return false


func _site_rect(frame: Transform3D, size: Vector2, title: String) -> bool:
	if take_rect(frame, size, BACK):
		return true
	missed.append(title)
	return false


## Claims every circle, x and z with a radius, of a set piece, or none.
func _site_group(circles: Array, title: String) -> bool:
	for circle: Vector3 in circles:
		if not fits(Vector2(circle.x, circle.y), circle.z, BACK):
			census.skipped += 1
			missed.append(title)
			return false
	for circle: Vector3 in circles:
		claim(Vector2(circle.x, circle.y), circle.z)
	return true


# --- Plaza -------------------------------------------------------------------

## The plaza inside the hairpin: a terrazzo compass medallion under an original
## armillary sculpture, ringed by benches, café tables, trees and posters.
func _plaza() -> void:
	if not _site(PLAZA, 2.25, "plaza sculpture"):
		return
	_medallion(PLAZA)
	_armillary(spot(PLAZA, 0.5))
	var previous := Vector3.ZERO
	for n in 7:
		var angle := TAU * n / 6.0 + PI / 6.0
		var post := spot(PLAZA + Vector2.from_angle(angle) * 2.0, 0.0)
		var top := post.origin + Vector3.UP * 0.93
		if n < 6:
			stanchion(post)
		if n > 0:
			rope(previous, top, Color(ROPES[0]))
		previous = top
	var random := rng(40)
	for side: float in [-1.0, 1.0]:
		var bench_at := Vector2(HUB.x + side * 4.5, 177.6)
		if _site(bench_at, 1.0, "plaza bench"):
			bench(spot(bench_at, aim(bench_at, PLAZA)), random, 2)
		var cafe_at := Vector2(HUB.x + side * 7.7, 174.2)
		if _site(cafe_at, 1.25, "plaza cafe table"):
			cafe_set(spot(cafe_at, random.randf() * TAU), random, random.randi_range(1, 2))
		var tree_at := Vector2(HUB.x + side * 5.0, 170.6)
		if _site(tree_at, 0.5, "plaza tree"):
			potted_tree(spot(tree_at, random.randf() * TAU), random, 2.9)
		var poster_at := Vector2(HUB.x + side * 6.8, 172.2)
		if _site(poster_at, 0.7, "plaza poster"):
			poster_stand(spot(poster_at, aim(HUB, poster_at)), random, Vector2(1.2, 1.6))
		var rollup_at := Vector2(HUB.x + side * 3.42, 169.6)
		if _site(rollup_at, 0.45, "plaza rollup"):
			var gold := side < 0.0
			rollup(spot(rollup_at, aim(HUB, rollup_at)), random, Color(GOLD) if gold else Color(INK),
				Color(INK) if gold else Color(GOLD))


## A terrazzo compass medallion: cream field, ink and gold rings, a brass rim
## and an eight-point star in two-tone halves.
func _medallion(centre: Vector2) -> void:
	inlay_ring(centre, 0.0, 2.75, Color("#e6dcc6"), 0.5, BAND_LIFT, 40)
	inlay_ring(centre, 2.75, 2.9, Color("#3d342c"), 0.5, BAND_LIFT, 40)
	inlay_ring(centre, 2.9, 3.55, Color(BORDER_COLOR), 0.5, BAND_LIFT, 40)
	inlay_ring(centre, 3.55, 3.7, Color(BRASS), 1.0, LINE_LIFT, 40)
	for n in 8:
		var angle := TAU * n / 8.0
		var tip := centre + Vector2.from_angle(angle) * (2.6 if n % 2 == 0 else 1.7)
		var left := centre + Vector2.from_angle(angle - PI / 8.0) * 0.55
		var right := centre + Vector2.from_angle(angle + PI / 8.0) * 0.55
		var light := Color(DEEP_GOLD) if n % 2 == 0 else Color("#8a6d45")
		inlay_tri(centre, left, tip, light, 0.5, LINE_LIFT)
		inlay_tri(centre, tip, right, light.darkened(0.35), 0.5, LINE_LIFT)


## An original armillary sphere on a stepped stone plinth: brass meridian,
## horizon, equator and colure rings around a glowing gold core.
func _armillary(frame: Transform3D) -> void:
	_prop()
	var stone := Color(STONE)
	var brass := Color(BRASS)
	part(Kind.ROD, frame, Vector3(0, 0.1, 0), Vector3(2.5, 0.2, 2.5), stone.darkened(0.12), Finish.STONE)
	part(Kind.ROD, frame, Vector3(0, 0.31, 0), Vector3(2.0, 0.22, 2.0), stone, Finish.STONE)
	part(Kind.ROD, frame, Vector3(0, 0.87, 0), Vector3(1.24, 0.9, 1.24), stone, Finish.STONE)
	part(Kind.ROD, frame, Vector3(0, 1.33, 0), Vector3(1.3, 0.06, 1.3), brass, Finish.METAL)
	part(Kind.ROD, frame, Vector3(0, 1.4, 0), Vector3(1.4, 0.08, 1.4), stone.darkened(0.05), Finish.STONE)
	var centre := Vector3(0, 2.78, 0)
	rod(Kind.ROD, frame, Vector3(0, 1.44, 0), centre + Vector3.DOWN * 1.1, 0.14, brass)
	var tilt := Basis(Vector3.RIGHT, -POLE_TILT)
	hoop(Kind.ROD, frame, centre, 1.14, 0.07, brass, Basis(Vector3.UP, PI * 0.5), 22)
	hoop(Kind.ROD, frame, centre, 1.2, 0.06, brass, Basis(Vector3.RIGHT, PI * 0.5), 22)
	hoop(Kind.ROD, frame, centre, 1.02, 0.05, Color(GOLD), tilt * Basis(Vector3.RIGHT, PI * 0.5), 20)
	for turn: float in [PI * 0.25, PI * 0.75]:
		hoop(Kind.ROD, frame, centre, 0.98, 0.04, brass, tilt * Basis(Vector3.UP, turn), 18)
	var axis := tilt * Vector3.UP
	rod(Kind.ROD, frame, centre - axis * 1.34, centre + axis * 1.34, 0.045, brass)
	part(Kind.ROUND, frame, centre + axis * 1.36, Vector3.ONE * 0.1, Color(GOLD), Finish.METAL)
	part(Kind.ROUND, frame, centre, Vector3.ONE * 0.44, Color("#f2c14e"), Finish.METAL, 0.3)
	for n in 4:
		var angle := TAU * (n + 0.5) / 4.0
		var out := Vector3(cos(angle), 0.0, sin(angle))
		rod(Kind.ROD, frame, out * 0.62 + Vector3.UP * 1.44, centre + out * 1.2, 0.05, brass)


# --- Aisles and gallery ------------------------------------------------------

## Lit display cases against the reading room, facing the lanes, with trees
## between them.
func _aisles() -> void:
	var random := rng(41)
	for n in AISLE_CASES.size():
		var at: Vector3 = AISLE_CASES[n]
		var frame := spot(Vector2(at.x, at.y), -at.z * PI * 0.5)
		if _site_rect(frame, Vector2(1.34, 0.74), "aisle case"):
			display_case(frame, random, n % 4)
	for at: Vector2 in AISLE_TREES:
		if _site(at, 0.45, "aisle tree"):
			potted_tree(spot(at, random.randf() * TAU), random, 2.8)


## Original abstract sculptures on the Ringel Gallery plinths, facing the lane.
## They stay under a metre tall, below the chase camera passing beside them.
func _gallery_pieces() -> void:
	for i in 4:
		var top := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(68.25, 1.011, 160.65 + 9.3 * i))
		_prop()
		match i:
			0:
				# Turned cubes stacked on a slab under a gold ball.
				part(Kind.BOX, top, Vector3(0, 0.05, 0), Vector3(0.9, 0.1, 0.6), Color(STONE).darkened(0.1), Finish.STONE)
				var colors := [Color(GALLERY[0]), Color(GALLERY[2])]
				var y := 0.1
				for n in 2:
					var size := 0.42 - n * 0.12
					part(Kind.BOX, top, Vector3(0, y + size * 0.5, 0), Vector3.ONE * size, colors[n],
						Finish.GLOSS if n == 1 else Finish.STONE, 0.0, Basis(Vector3.UP, 0.25 + n * 0.55))
					y += size
				part(Kind.ROUND, top, Vector3(0, y + 0.08, 0), Vector3.ONE * 0.16, Color(GOLD), Finish.METAL)
			1:
				# A twisting column of cream and gold slabs.
				for n in 6:
					part(Kind.BOX, top, Vector3(0, 0.075 + n * 0.15, 0), Vector3(0.56, 0.13, 0.22),
						Color(CREAM) if n % 2 == 0 else Color(GOLD), Finish.GLOSS, 0.0, Basis(Vector3.UP, n * 0.3))
			2:
				# A brass ring on a post around a glazed sphere.
				part(Kind.BOX, top, Vector3(0, 0.05, 0), Vector3(0.5, 0.1, 0.5), Color(IRON), Finish.METAL)
				rod(Kind.ROD, top, Vector3(0, 0.1, 0), Vector3(0, 0.3, 0), 0.07, Color(IRON))
				hoop(Kind.ROD, top, Vector3(0, 0.6, 0), 0.3, 0.07, Color(BRASS), Basis.IDENTITY, 18)
				rod(Kind.ROD, top, Vector3(-0.3, 0.6, 0), Vector3(0.3, 0.6, 0), 0.025, Color(BRASS))
				part(Kind.ROUND, top, Vector3(0, 0.6, 0), Vector3.ONE * 0.24, Color(GALLERY[1]), Finish.GLOSS)
			_:
				# A row of fins rising and falling like a wave.
				for n in 7:
					var tall := 0.38 + 0.45 * (0.5 + 0.5 * sin(n * 0.9))
					part(Kind.BOX, top, Vector3(-0.54 + n * 0.18, tall * 0.5, 0), Vector3(0.07, tall, 0.7),
						Color(GALLERY[2]) if n % 2 == 0 else Color(CREAM))
		part(Kind.FINE_BOX, top, Vector3(0, -0.35, -1.235), Vector3(0.34, 0.14, 0.02), Color(CREAM), Finish.PAINT, 0.15)


# --- Foyer corners -----------------------------------------------------------

## A reading lounge in the far west corner: rug, sofa, armchairs, a low table,
## a lamp and a tree.
func _lounge() -> void:
	if not _site_group([Vector3(15.0, 150.35, 1.15), Vector3(12.75, 152.6, 0.6), Vector3(17.25, 152.6, 0.6),
			Vector3(15.0, 152.6, 0.7), Vector3(12.6, 150.2, 0.25), Vector3(17.2, 150.0, 0.45)], "west lounge"):
		return
	var random := rng(42)
	rug(Vector2(15.0, 152.4), Vector2(5.0, 4.0), 0.0, Color("#8e2433"), Color(GOLD), Color(CREAM))
	sofa(spot(Vector2(15.0, 150.3), PI), random, Color("#2f6f73"), 2.2, 2)
	armchair(spot(Vector2(12.75, 152.6), -PI * 0.5), random, Color("#c28e3a"), true)
	armchair(spot(Vector2(17.25, 152.6), PI * 0.5), random, Color("#c28e3a"))
	coffee_table(spot(Vector2(15.0, 152.6), 0.0), random)
	floor_lamp(spot(Vector2(12.6, 150.2), 0.0))
	potted_tree(spot(Vector2(17.2, 150.0), 0.0), random, 2.6)


## A roped-off show kart on a raised, lit turntable, with roll-up banners
## behind it, facing karts on the run into the hairpin.
func _showcase() -> void:
	var at := Vector2(19.6, 155.5)
	if not _site(at, 2.45, "kart showcase"):
		return
	_prop()
	var random := rng(43)
	var frame := spot(at, aim(at, Vector2(24.0, 172.0)))
	part(Kind.ROD, frame, Vector3(0, 0.08, 0), Vector3(3.56, 0.16, 3.56), Color(INK), Finish.GLOSS)
	part(Kind.ROD, frame, Vector3(0, 0.41, 0), Vector3(3.4, 0.5, 3.4), Color("#2c2a33"), Finish.GLOSS)
	part(Kind.ROD, frame, Vector3(0, 0.67, 0), Vector3(3.48, 0.05, 3.48), Color(GOLD), Finish.METAL, 0.9)
	part(Kind.ROD, frame, Vector3(0, 0.71, 0), Vector3(3.0, 0.04, 3.0), Color(STONE), Finish.STONE)
	_show_kart(Transform3D(frame.basis * Basis(Vector3.UP, 0.6), frame * Vector3(0, 0.73, 0)))
	var previous := Vector3.ZERO
	for n in 9:
		var post := spot(at + Vector2.from_angle(TAU * (n + 0.5) / 8.0) * 2.2, 0.0)
		var top := post.origin + Vector3.UP * 0.93
		if n < 8:
			stanchion(post)
		if n > 0:
			rope(previous, top, Color(ROPES[1]))
		previous = top
	for x: float in [-0.48, 0.48]:
		rollup(frame.translated_local(Vector3(x, 0, 1.95)), random, Color(INK), Color(SHOW_GOLD))


## An original show kart in gold and black, facing -Z.
func _show_kart(frame: Transform3D) -> void:
	var gold := Color(SHOW_GOLD)
	var ink := Color(INK)
	var side_turn := Basis(Vector3.BACK, PI * 0.5)
	part(Kind.BOX, frame, Vector3(0, 0.17, 0), Vector3(1.0, 0.07, 1.62), ink, Finish.GLOSS)
	part(Kind.BOX, frame, Vector3(0, 0.34, 0.05), Vector3(0.78, 0.28, 1.06), gold, Finish.GLOSS)
	part(Kind.BOX, frame, Vector3(0, 0.3, -0.72), Vector3(0.6, 0.18, 0.56), gold, Finish.GLOSS, 0.0,
		Basis(Vector3.RIGHT, 0.2))
	part(Kind.ROD, frame, Vector3(0, 0.4, -0.76), Vector3(0.26, 0.012, 0.26), Color(CREAM), Finish.PAINT, 0.0,
		Basis(Vector3.RIGHT, 0.2))
	rod(Kind.ROD, frame, Vector3(-0.52, 0.2, -1.0), Vector3(0.52, 0.2, -1.0), 0.1, ink, Finish.GLOSS)
	for x: float in [-0.5, 0.5]:
		part(Kind.BOX, frame, Vector3(x, 0.3, 0.06), Vector3(0.2, 0.22, 0.72), ink, Finish.GLOSS)
		part(Kind.ROD, frame, Vector3(x * 1.21, 0.31, 0.06), Vector3(0.22, 0.012, 0.22), Color(CREAM), Finish.PAINT, 0.0,
			side_turn)
	part(Kind.BOX, frame, Vector3(0, 0.52, 0.2), Vector3(0.44, 0.08, 0.42), ink, Finish.FABRIC)
	part(Kind.BOX, frame, Vector3(0, 0.74, 0.43), Vector3(0.44, 0.44, 0.08), ink, Finish.FABRIC, 0.0,
		Basis(Vector3.RIGHT, -0.22))
	rod(Kind.ROD, frame, Vector3(0, 0.46, -0.42), Vector3(0, 0.7, -0.18), 0.04, Color(IRON))
	hoop(Kind.ROD, frame, Vector3(0, 0.72, -0.16), 0.15, 0.035, ink, Basis(Vector3.RIGHT, -0.5), 10)
	part(Kind.BOX, frame, Vector3(0, 0.44, 0.74), Vector3(0.5, 0.3, 0.34), Color("#5d5f63"), Finish.METAL)
	for x: float in [-0.14, 0.14]:
		rod(Kind.ROD, frame, Vector3(x, 0.46, 0.86), Vector3(x * 1.3, 0.56, 1.06), 0.07, Color("#c9c4bb"))
	part(Kind.BOX, frame, Vector3(0, 0.98, 0.9), Vector3(1.12, 0.05, 0.3), gold, Finish.GLOSS)
	for x: float in [-0.4, 0.4]:
		part(Kind.BOX, frame, Vector3(x, 0.76, 0.88), Vector3(0.04, 0.42, 0.08), ink, Finish.GLOSS)
		part(Kind.BOX, frame, Vector3(x * 1.4, 0.98, 0.9), Vector3(0.03, 0.18, 0.34), ink, Finish.GLOSS)
	for z: float in [-0.56, 0.6]:
		var size := 0.38 if z < 0.0 else 0.44
		var width := 0.22 if z < 0.0 else 0.3
		for x: float in [-0.62, 0.62]:
			part(Kind.ROD, frame, Vector3(x, size * 0.5, z), Vector3(size, width, size), ink, Finish.PAINT, 0.0, side_turn)
			part(Kind.ROD, frame, Vector3(x, size * 0.5, z), Vector3(size * 0.45, width + 0.02, size * 0.45), Color(GOLD),
				Finish.METAL, 0.0, side_turn)
	part(Kind.FINE_ROUND, frame, Vector3(-0.5, 0.53, 0.1), Vector3(0.27, 0.25, 0.29), gold, Finish.GLOSS)
	part(Kind.FINE_BOX, frame, Vector3(-0.5, 0.54, -0.04), Vector3(0.2, 0.08, 0.02), ink, Finish.GLOSS)


## A coffee cart in the far east corner with a queue and café tables.
func _coffee_corner() -> void:
	var at := Vector2(70.8, 154.4)
	var frame := spot(at, aim(at, Vector2(60.0, 160.0)))
	if not _site_rect(frame.translated_local(Vector3(0, 0, 0.15)), Vector2(2.4, 2.0), "coffee cart"):
		return
	var random := rng(44)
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
	for table: Vector2 in [Vector2(65.2, 153.2), Vector2(73.0, 151.2)]:
		if _site(table, 1.25, "coffee table"):
			cafe_set(spot(table, random.randf() * TAU), random, random.randi_range(1, 3))


## A staffed information desk by the west entrance, with a titled sign hung
## above it, a kiosk and a tree.
func _info_corner() -> void:
	var at := Vector2(14.1, 195.0)
	var frame := spot(at, -PI * 0.5)
	if not _site_rect(frame.translated_local(Vector3(0, 0, 0.42)), Vector2(2.9, 1.7), "information desk"):
		return
	var random := rng(45)
	info_desk(frame, random, 2.6, 2)
	hanging_sign(at + Vector2(0.3, 0.0), -PI * 0.5, 3.8, Vector2(2.4, 0.66), "INFO", 0.4, CEILING)
	var kiosk_at := Vector2(13.4, 192.4)
	if _site(kiosk_at, 0.45, "information kiosk"):
		kiosk(spot(kiosk_at, -PI * 0.5), Color("#9fd3ff"))
	var tree_at := Vector2(14.0, 197.6)
	if _site(tree_at, 0.45, "information tree"):
		potted_tree(spot(tree_at, 0.0), random, 2.7)


## A lit trophy cabinet against the portal wall and an original gear sculpture
## in the east entrance corner.
func _trophy_corner() -> void:
	var random := rng(46)
	var cabinet := spot(Vector2(69.85, 202.8), 0.0)
	if _site_rect(cabinet, Vector2(5.06, 0.56), "trophy cabinet"):
		trophy_cabinet(cabinet, random, 5.0)
	var at := Vector2(70.0, 198.6)
	var frame := spot(at, aim(at, Vector2(58.0, 190.0)))
	if _site_rect(frame.translated_local(Vector3(0.5, 0, 0)), Vector2(3.2, 1.0), "gear sculpture"):
		_gears(frame)


## Two meshing brass gears on a stone base, faces toward -Z.
func _gears(frame: Transform3D) -> void:
	_prop()
	part(Kind.BOX, frame, Vector3(0.3, 0.3, 0), Vector3(1.8, 0.6, 0.8), Color(STONE), Finish.STONE)
	part(Kind.BOX, frame, Vector3(0.3, 0.62, 0), Vector3(1.86, 0.04, 0.86), Color(BRASS), Finish.METAL)
	_gear(frame, Vector3(0, 1.77, 0), 0.9, 12, Color(BRASS), 0.0)
	_gear(frame, Vector3(1.26, 2.65, 0), 0.5, 8, Color(GOLD), PI / 8.0)
	part(Kind.FINE_BOX, frame, Vector3(0.3, 0.36, -0.41), Vector3(0.5, 0.16, 0.02), Color(BRASS), Finish.METAL)


func _gear(frame: Transform3D, centre: Vector3, radius: float, teeth: int, color: Color, phase: float) -> void:
	hoop(Kind.ROD, frame, centre, radius, 0.18, color, Basis.IDENTITY, teeth * 2)
	for n in teeth:
		var turn := Basis(Vector3.BACK, phase + TAU * n / teeth)
		part(Kind.BOX, frame, centre + turn * Vector3(0, radius + 0.12, 0), Vector3(0.2, 0.2, 0.16), color, Finish.METAL,
			0.0, turn)
	for n in 6:
		var angle := phase + TAU * n / 6.0
		rod(Kind.ROD, frame, centre, centre + Vector3(cos(angle), sin(angle), 0) * radius, 0.08, color)
	part(Kind.ROD, frame, centre, Vector3(radius * 0.4, 0.22, radius * 0.4), color.darkened(0.2), Finish.METAL, 0.1,
		Basis(Vector3.RIGHT, PI * 0.5))


# --- Walls and ceiling -------------------------------------------------------

## Race-day banners hung over the west windows and along the north wall,
## gold and black in turn.
func _banners() -> void:
	var n := 0
	for z: float in [160.0, 168.0, 176.0, 184.0, 192.0, 200.0]:
		if _banner(Vector2(12.05, z), -PI * 0.5, n):
			n += 1
	for x: float in [14.8, 24.9, 52.6, 66.6]:
		if _banner(Vector2(x, 149.05), PI, n):
			n += 1


## Hangs one banner facing along `yaw` when both its edges clear the lanes.
func _banner(at: Vector2, yaw: float, n: int) -> bool:
	var half := Vector2(cos(yaw), -sin(yaw)) * BANNER_SIZE.x * 0.5
	if minf(lane_gap(at - half), lane_gap(at + half)) < BANNER_CLEAR:
		census.skipped += 1
		return false
	var gold := n % 2 == 0
	hanging_banner(at, yaw, BANNER_TOP, BANNER_SIZE, Color(GOLD) if gold else Color(INK),
		Color(INK) if gold else Color(GOLD), CEILING, Shape.SWALLOWTAIL if n % 4 >= 2 else Shape.BANNER,
		fmod(n * 1.37, 7.9))
	return true


## Fabric panels over the white plaster beside each gallery artwork, and a
## chevron frieze above it pointing toward the exit.
func _gallery_hangings() -> void:
	for i in 5:
		var z := 157.6 + 9.3 * i
		var gold := i % 2 == 0
		var field := Color(GOLD) if gold else Color(INK)
		var trim := Color(INK) if gold else Color(GOLD)
		for side: float in [-1.0, 1.0]:
			var frame := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(GALLERY_FACE, 0.0, z + side * 1.775))
			wall_print(frame, Vector3(0, 2.7, 0), Vector2(0.55, 2.4), field, trim, Shape.PANEL, fmod(i * 2.3 + side, 7.9))
		var frieze := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(GALLERY_FACE, 0.0, z))
		wall_print(frieze, Vector3(0, 3.7, 0), Vector2(2.84, 0.46), Color(INK), Color(GOLD), Shape.LANE, 0.5)


## Pennant strings under the ceiling: rows across the room and lines over the
## hairpin apex. Every pennant hangs above HANG_FLOOR.
func _bunting() -> void:
	for row in PENNANT_ROWS.size():
		var z: float = PENNANT_ROWS[row]
		var anchors: Array = PARTED_SWAGS if z > 179.0 and z < 200.5 else SWAGS
		var colors := [GOLD, INK, GOLD, CREAM, INK, BLOOMS[row % BLOOMS.size()]]
		for k in anchors.size() - 1:
			var west: float = anchors[k]
			var east: float = anchors[k + 1]
			if west < 0.0 or east < 0.0:
				continue
			_swag(Vector3(west, HOOK, z), Vector3(east, HOOK, z), colors, k == 0 or anchors[k - 1] < 0.0)
	for x: float in APEX_LINES:
		for k in APEX_BEAMS.size() - 1:
			_swag(Vector3(x, HOOK, APEX_BEAMS[k]), Vector3(x, HOOK, APEX_BEAMS[k + 1]), BLOOMS, k == 0)


## One sagging pennant string between hooks at `a` and `b`, with the hook at
## `b` and, when `first`, the one at `a`.
func _swag(a: Vector3, b: Vector3, colors: Array, first: bool) -> void:
	for end: Vector3 in ([a, b] if first else [b]):
		rod(Kind.FINE_ROD, Transform3D.IDENTITY, end, Vector3(end.x, CEILING, end.z), 0.02, Color(IRON))
	var span := Vector2(b.x - a.x, b.z - a.z).length()
	pennant_string(a, b, clampf(span * 0.005, 0.02, 0.06), 0.5, PENNANT, colors, Color(DEEP_GOLD), HANG_FLOOR)


## Painted title boards for the event, high on the north wall where each
## leg of the route runs at them.
func _signs() -> void:
	var north := Basis(Vector3.UP, PI)
	titled_board(Transform3D(north, Vector3(19.85, 0.0, 148.66)), Vector3(0, 3.95, 0), Vector2(7.6, 0.95),
		"CAMPUS CIRCUIT", 0.55)
	titled_board(Transform3D(north, Vector3(59.6, 0.0, 148.66)), Vector3(0, 3.95, 0), Vector2(4.6, 0.95), "RACE DAY", 0.55)


# --- Lane edges --------------------------------------------------------------

func _stanchion_line(chain: Dictionary, side: float) -> void:
	var total: float = chain.length
	var count := maxi(1, floori(total / STANCHION_STEP))
	var previous := Vector3.ZERO
	var linked := false
	var color := Color(ROPES[0] if side > 0.0 else ROPES[1])
	var boards := 0
	for n in count + 1:
		var frame := lane_frame(chain, total * n / count, side, STANCHION_DEPTH)
		var p := _plan(frame.origin)
		if not take(p, 0.18):
			linked = false
			continue
		_prop()
		stanchion(frame)
		var top := frame.origin + Vector3.UP * 0.93
		if linked and previous.distance_to(top) < 3.3:
			rope(previous, top, color)
			if n % BOARD_EVERY == 0:
				# Chain order is travel order, so the chevrons run from post to post.
				var gold := boards % 2 == 1
				lane_board(previous + Vector3.DOWN * 0.93, frame.origin, frame.basis.z, top - previous,
					Color(GOLD) if gold else Color(INK), Color(INK) if gold else Color(GOLD))
				boards += 1
		previous = top
		linked = true


func _spectators(chain: Dictionary, side: float, index: int) -> void:
	var total: float = chain.length
	var slots := maxi(1, floori(total / CLUSTER_STEP))
	for n in slots:
		var random := rng(index, int(side), n)
		var s := (n + 0.5) * total / slots
		var turn := _bend(chain, s) * side
		# The inside of the hairpin and the run-in to it draw the biggest crowds.
		var odds := 0.92 if turn > 0.15 else 0.74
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
				var p := _plan(frame.origin)
				if not take(p, 0.27):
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
	# Each frame's +X runs with travel on the right side.
	return -a.basis.x.cross(b.basis.x).y


# --- Visitors ----------------------------------------------------------------

## Chatting groups in the foyers and gallery, and viewers at the artworks.
func _visitors() -> void:
	var random := rng(47)
	for at: Vector2 in VISITORS:
		chat_group(at, random.randi_range(2, 4), random, BACK)
	for i in 5:
		var placed := false
		for side: float in [-0.55, 0.55]:
			var at := Vector2(72.2, 157.6 + 9.3 * i + side)
			var roll := random.randf()
			if roll < 0.25 or not take(at, 0.27, BACK):
				continue
			person(spot(at, -PI * 0.5 + random.randf_range(-0.3, 0.3)), Vector3.ZERO, 0.0,
				Pose.POINT if roll > 0.85 else Pose.STAND, random)
			placed = true
		if placed:
			_prop()


## Visitors resting on the shell's window and north-wall benches.
func _bench_sitters() -> void:
	var random := rng(48)
	for z: float in [158.7, 182.1, 199.5]:
		for offset: float in [-1.1, 0.0, 1.1]:
			_sit(Vector2(12.6, z + offset), -PI * 0.5, 0.065, random)
	for x: float in [20.5, 55.8, 63.5]:
		for offset: float in [-1.6, -0.55, 0.55, 1.6]:
			_sit(Vector2(x + offset, 150.95), PI, 0.16, random)


## Seats a visitor `lift` above the floor at `p` on about half the seats. The
## benches are fixed room features, so only earlier props are checked.
func _sit(p: Vector2, yaw: float, lift: float, random: RandomNumberGenerator) -> void:
	if random.randf() > 0.55 or lane_gap(p) < BACK - 0.3 or not unclaimed(p, 0.3):
		return
	claim(p, 0.3)
	_prop()
	person(spot(p, yaw + random.randf_range(-0.15, 0.15)), Vector3(0, lift, 0), 0.0, Pose.SEATED, random)
