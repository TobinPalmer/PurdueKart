extends "res://map/courses/route_festival.gd"
## Race day on Skywalk Sprint: tailgates around the grid, porch parties up
## the north lawns, a road crew at the cart crossing, a midway fair, fans on
## the lip of the University Street trench, a bleacher round the hairpin, a
## stage beside the glider landing, and an engineering expo leading through
## the skywalk channel, where slate and gold pylons with lit edges mark this
## course's pass apart from the Grand Prix run the other way.

const GOLD := Color("#cfb991")
const SLATE := Color("#2f4858")
const NIGHT := Color("#1d2a33")
const CREAM := Color("#f2eee4")
const TEAL := Color("#3b8f8c")
const ORANGE := Color("#e07a3a")


func _zones() -> Array:
	return [
		[0, 33, "tailgate"], [34, 87, "porch"], [88, 102, "depot"], [103, 111, "porch"], [112, 155, "fair"],
		[156, 189, "trench"], [190, 218, "hairpin"], [219, 228, "ramp"], [229, 261, "glider"], [262, 307, "expo"],
		[308, 347, "research"], [348, 382, "tailgate"],
	]


func _theme_table() -> Dictionary:
	return {
		"tailgate": {
			"rail": {&"scrim": 3.0, &"barricade": 2.0, &"planters": 1.0},
			"near": {&"fans": 3.0, &"chairs": 2.0, &"grill": 2.0, &"balloons": 1.0, &"feathers": 1.0},
			"mid": {&"tailgate": 4.0, &"canopy": 2.0, &"truck": 1.0, &"tree": 1.0},
			"far": {&"marquee": 2.0, &"flags": 1.0, &"grove": 1.0, &"tailgate": 1.0},
			"colors": ["#cfb991", "#1d2a33", "#f2eee4", "#8e6f3e"],
			"canvas": ["#cfb991", "#1d2a33", "#f2eee4"],
			"trims": ["#1d2a33", "#cfb991", "#5d646b"],
			"flags": ["#cfb991", "#1d2a33", "#f2eee4", "#daaa00"],
			"glows": ["#ffd27a"],
			"bunting": true,
		},
		"porch": {
			"rail": {&"hedge": 2.0, &"planters": 2.0, &"barricade": 1.0, &"scrim": 1.0},
			"near": {&"chairs": 2.0, &"picnic": 2.0, &"bench": 1.0, &"bikes": 1.0, &"fans": 2.0, &"board": 1.0},
			"mid": {&"canopy": 2.0, &"tree": 2.0, &"stall": 1.0, &"tailgate": 1.0},
			"far": {&"grove": 2.0, &"tree": 2.0, &"marquee": 1.0},
			"colors": ["#d9534f", "#7aa7d9", "#e8c547", "#5f8f5a"],
			"canvas": ["#f2eee4", "#e8c547", "#7aa7d9", "#d9534f"],
			"trims": ["#8b6747", "#f2eee4", "#5d646b"],
			"flags": FLOWERS,
			"glows": ["#ffd27a"],
			"bunting": true,
		},
		"depot": {
			"rail": {&"barricade": 3.0, &"scrim": 1.0},
			"near": {&"cones": 3.0, &"crates": 2.0, &"fans": 1.0},
			"mid": {&"truck": 2.0, &"canopy": 1.0},
			"far": {&"flags": 1.0, &"grove": 1.0},
			"colors": ["#f08a24", "#e3ee3c", "#2f4858"],
			"canvas": ["#f08a24", "#2f4858", "#c3c7cc"],
			"trims": ["#5d646b", "#2f4858"],
			"flags": ["#f08a24", "#e3ee3c", "#f2eee4"],
			"glows": ["#f08a24"],
			"bunting": false,
		},
		"fair": {
			"rail": {&"scrim": 2.0, &"barricade": 2.0, &"planters": 1.0},
			"near": {&"fans": 2.0, &"balloons": 2.0, &"board": 1.0, &"grill": 1.0, &"picnic": 1.0},
			"mid": {&"stall": 3.0, &"canopy": 2.0, &"truck": 1.0},
			"far": {&"marquee": 2.0, &"flags": 2.0, &"grove": 1.0},
			"colors": ["#e07a3a", "#3b8f8c", "#cfb991", "#c06c9e", "#7aa7d9"],
			"canvas": ["#f2eee4", "#e07a3a", "#3b8f8c", "#cfb991", "#d9534f"],
			"trims": ["#1d2a33", "#f2eee4", "#8b6747"],
			"flags": ["#e07a3a", "#3b8f8c", "#cfb991", "#f2eee4", "#c06c9e"],
			"glows": ["#ffd27a"],
			"bunting": true,
		},
		"trench": {
			"rail": {&"lipcrowd": 4.0, &"barricade": 1.0},
			"near": {&"fans": 3.0, &"feathers": 1.0, &"board": 1.0},
			"mid": {&"canopy": 1.0, &"banners": 2.0, &"stall": 1.0},
			"far": {&"flags": 1.0, &"grove": 1.0},
			"colors": ["#cfb991", "#1d2a33", "#e07a3a"],
			"canvas": ["#cfb991", "#1d2a33", "#f2eee4"],
			"trims": ["#1d2a33"],
			"flags": ["#cfb991", "#1d2a33", "#f2eee4"],
			"glows": ["#ffd27a"],
			"bunting": false,
		},
		"hairpin": {
			"rail": {&"barricade": 2.0, &"scrim": 2.0},
			"near": {&"fans": 3.0, &"posters": 1.0, &"feathers": 1.0},
			"mid": {&"bleacher": 3.0, &"canopy": 1.0, &"banners": 1.0},
			"far": {&"flags": 2.0, &"marquee": 1.0},
			"colors": ["#e07a3a", "#1d2a33", "#cfb991"],
			"canvas": ["#e07a3a", "#f2eee4", "#1d2a33"],
			"trims": ["#cfb991", "#5d646b"],
			"flags": ["#e07a3a", "#cfb991", "#1d2a33", "#f2eee4"],
			"glows": ["#ffb15c"],
			"bunting": true,
		},
		"glider": {
			"rail": {&"hedge": 1.0, &"barricade": 2.0, &"planters": 1.0},
			"near": {&"fans": 2.0, &"balloons": 2.0, &"chairs": 1.0},
			"mid": {&"canopy": 2.0, &"stall": 1.0, &"tree": 1.0},
			"far": {&"grove": 2.0, &"flags": 1.0},
			"colors": ["#7aa7d9", "#f2eee4", "#cfb991", "#3b8f8c"],
			"canvas": ["#7aa7d9", "#f2eee4", "#cfb991"],
			"trims": ["#2f4858", "#f2eee4"],
			"flags": ["#7aa7d9", "#cfb991", "#f2eee4", "#3b8f8c"],
			"glows": ["#9fd8ff"],
			"bunting": true,
		},
		# The glider ramp lifts the kart above its side walls, so tall flags and
		# banner poles line the climb where low props would hide behind them.
		"ramp": {
			"rail": {&"planters": 1.0, &"hedge": 1.0},
			"near": {&"feathers": 3.0, &"banners": 2.0, &"balloons": 1.0},
			"mid": {&"banners": 2.0, &"flags": 1.0, &"tree": 1.0, &"canopy": 1.0},
			"far": {&"flags": 2.0, &"grove": 1.0},
			"colors": ["#7aa7d9", "#f2eee4", "#cfb991", "#3b8f8c"],
			"canvas": ["#7aa7d9", "#f2eee4", "#cfb991"],
			"trims": ["#2f4858", "#f2eee4"],
			"flags": ["#7aa7d9", "#cfb991", "#f2eee4", "#3b8f8c"],
			"glows": ["#9fd8ff"],
			"bunting": false,
		},
		"expo": {
			"rail": {&"planters": 2.0, &"scrim": 2.0},
			"near": {&"robot": 2.0, &"feathers": 2.0, &"posters": 2.0, &"banners": 1.0},
			"mid": {&"expo": 4.0, &"banners": 2.0},
			"far": {&"flags": 2.0, &"marquee": 1.0},
			"colors": ["#2f4858", "#cfb991", "#3b8f8c"],
			"canvas": ["#2f4858", "#1d2a33", "#cfb991"],
			"trims": ["#1d2a33", "#2f4858"],
			"flags": ["#cfb991", "#3b8f8c", "#2f4858", "#f2eee4"],
			"glows": ["#46d1c8", "#ffd27a"],
			"bunting": false,
		},
		"research": {
			"rail": {&"planters": 1.0, &"scrim": 1.0, &"barricade": 1.0},
			"near": {&"posters": 3.0, &"bikes": 1.0, &"bench": 1.0, &"robot": 1.0, &"feathers": 1.0, &"banners": 1.0},
			"mid": {&"canopy": 2.0, &"expo": 1.0, &"tree": 1.0},
			"far": {&"grove": 2.0, &"tree": 1.0},
			"colors": ["#3b8f8c", "#cfb991", "#f2eee4", "#2f4858"],
			"canvas": ["#f2eee4", "#3b8f8c", "#cfb991"],
			"trims": ["#2f4858", "#8b6747"],
			"flags": ["#3b8f8c", "#cfb991", "#f2eee4"],
			"glows": ["#46d1c8"],
			"bunting": true,
		},
	}


func _extra_specs() -> Dictionary:
	return {
		&"pylon": Vector4(1.3, 0.35, 0.35, 4.9),
		&"stage": Vector4(7.0, 3.4, 1.8, 4.6),
		&"gear": Vector4(3.4, 1.2, 1.2, 3.9),
		&"billboard": Vector4(3.2, 0.7, 0.3, 4.9),
		&"totem": Vector4(1.4, 0.35, 0.35, 4.6),
	}


func _specials() -> void:
	# Expo pylons line both sides of the run up to the skywalk, set back far
	# enough that the banner's road edge stays clear of the kerb line.
	var expo: Dictionary = _themes["expo"]
	for sample in [272, 276, 280, 284, 288, 292]:
		for side: float in [1.0, -1.0]:
			place_first(&"pylon", [sample, sample + 1], side, [1.1, 1.5], expo)
	# A stage looks over the glider landing, set back among the GIS trees and
	# beyond the flight's low-prop strip.
	place_first(&"stage", [249, 251, 250], 1.0, [9.0, 10.5], _themes["glider"])
	# The hairpin: a bleacher on the outside and a gear sculpture inside.
	var hairpin: Dictionary = _themes["hairpin"]
	place_first(&"bleacher", [208, 205, 211, 202], -1.0, [4.6, 5.6, 7.0], hairpin)
	place_first(&"gear", [207, 210, 204], 1.0, [6.5, 8.0], hairpin)
	# The glider ramp lifts the kart over its side walls, so tall pieces stand
	# before the facades there: two bleachers and boards on the left, and boards
	# and sign towers along the right-hand wall where flower beds fill the strip.
	# Nothing tall goes past sample 226, where the flight pad begins.
	var ramp: Dictionary = _themes["ramp"]
	place_first(&"bleacher", [221, 222, 220, 223], -1.0, [5.8, 6.2, 6.6, 5.4], ramp)
	for samples: Array in [[224, 225, 223], [219, 218, 220]]:
		place_first(&"billboard", samples, -1.0, [8.0, 7.6, 8.4, 7.2, 6.8], ramp)
	place_first(&"bleacher", [225, 226], -1.0, [4.6, 5.0, 5.4], ramp)
	for samples: Array in [[221, 220], [224, 223, 225]]:
		if not place_first(&"billboard", samples, 1.0, [0.85, 0.95], ramp):
			place_first(&"totem", samples, 1.0, [0.75, 0.85], ramp)
	for sample: int in [222, 223]:
		place_first(&"totem", [sample], 1.0, [0.8, 0.9, 0.7], ramp)
	# Printed expo boards stand between the pylons and along the Physics wall
	# either side of the skywalk, which crosses at sample 301, and research
	# boards line the MSEE frontage after the channel.
	for samples: Array in [[286, 287, 285], [290, 291, 289], [295, 296, 294], [298, 297], [304, 305, 306]]:
		place_first(&"billboard", samples, -1.0, [1.4, 1.2, 1.7, 2.0], expo)
	# One more board stands behind the left pylon at 288, filling the Physics wall.
	place_first(&"billboard", [288], -1.0, [2.4, 2.2], expo)
	var research: Dictionary = _themes["research"]
	for samples: Array in [[317, 318, 316], [320, 321], [323, 324], [326, 327], [329, 330, 328]]:
		place_first(&"billboard", samples, 1.0, [1.6, 1.3, 1.9, 1.1], research)


# --- Signature pieces ---------------------------------------------------------

## A slate expo pylon with a lit edge, a gold cap and a hanging banner that
## faces the road. Nothing reaches over the kart corridor.
func _build_pylon(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var glow := _hue(theme, "glows", rng)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.2, 0), Vector3(1.0, 0.4, 0.6), NIGHT)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 2.4, 0.1), Vector3(0.42, 4.4, 0.42), SLATE, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 4.66, 0.1), Vector3(0.56, 0.14, 0.56), GOLD, Kit.Finish.METAL)
	for x: float in [-0.22, 0.22]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 2.4, -0.12), Vector3(0.04, 4.0, 0.04), glow, Kit.Finish.PAINT, 1.8)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 4.25, -0.45), Vector3(0.04, 0.04, 0.9), Kit.IRON, Kit.Finish.METAL)
	kit.banner(f, Vector3(0, 3.0, -0.45), Vector2(0.8, 2.4), GOLD if rng.randf() < 0.5 else SLATE, CREAM,
		rng.randf() * TAU, 0.35, Basis(Vector3.UP, PI * 0.5))
	kit.part(Kit.Kind.FINE_BALL, f, Vector3(0, 1.4, -0.23), Vector3(0.34, 0.34, 0.03), GOLD, Kit.Finish.METAL)


## A truss stage with speaker stacks, a band and a crowd facing it from the
## road side.
func _build_stage(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var truss := Color("#5d646b")
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.4, 0.2), Vector3(6.0, 0.8, 3.0), NIGHT)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.62, -1.31), Vector3(6.0, 0.12, 0.02), _hue(theme, "glows", rng),
		Kit.Finish.PAINT, 1.6)
	for x: float in [-2.9, 2.9]:
		for z: float in [-1.2, 1.6]:
			kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 2.3, z), Vector3(0.14, 4.6, 0.14), truss, Kit.Finish.METAL)
	for z: float in [-1.2, 1.6]:
		kit.part(Kit.Kind.BOX, f, Vector3(0, 4.5, z), Vector3(5.94, 0.22, 0.22), truss, Kit.Finish.METAL)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 2.5, 1.62), Vector3(5.7, 3.2, 0.05), _hue(theme, "canvas", rng))
	kit.part(Kit.Kind.BOX, f, Vector3(0, 3.6, 1.58), Vector3(5.7, 0.4, 0.03), _hue(theme, "colors", rng))
	for x: float in [-2.45, 2.45]:
		kit.part(Kit.Kind.BOX, f, Vector3(x, 1.6, 0.6), Vector3(0.8, 1.6, 0.7), DARK)
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(x, 1.95, 0.24), Vector3(0.4, 0.4, 0.04), STEEL, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BALL, f, Vector3(x, 1.25, 0.24), Vector3(0.4, 0.4, 0.04), STEEL, Kit.Finish.METAL)
	for x: float in [-1.2, 0.0, 1.2]:
		kit.person(f, Vector3(x + rng.randf_range(-0.2, 0.2), 0.8, 0.3), rng.randf_range(-0.3, 0.3),
			Kit.Pose.CHEERING if x == 0.0 else Kit.Pose.STANDING, rng)
	for n in 9:
		var at := Vector3(-2.6 + (n % 5) * 1.3 + rng.randf_range(-0.2, 0.2), 0, -2.0 - (0.75 if n >= 5 else 0.0))
		if n % 3 == 0:
			_fan(kit, f, at, PI + rng.randf_range(-0.3, 0.3), rng, theme, 0.6, 0.3)
		else:
			kit.figure(f, at, rng)


## A printed expo board on two posts facing the road, with an abstract
## circuit, chevron or ring graphic in the course colours over a lit foot and
## a pair of fans in front.
func _build_billboard(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	for x: float in [-1.35, 1.35]:
		kit.part(Kit.Kind.BOX, f, Vector3(x, 0.12, 0.0), Vector3(0.5, 0.24, 0.6), NIGHT)
		kit.part(Kit.Kind.BOX, f, Vector3(x, 2.45, 0.1), Vector3(0.14, 4.9, 0.14), SLATE, Kit.Finish.METAL)
	var motif := rng.randi() % 3
	var fields: Array[Color] = [SLATE, CREAM, NIGHT]
	kit.part(Kit.Kind.BOX, f, Vector3(0, 2.85, 0.0), Vector3(3.0, 3.6, 0.08), fields[motif])
	for y: float in [1.02, 4.68]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, y, -0.01), Vector3(3.08, 0.08, 0.1), GOLD, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 1.12, -0.06), Vector3(2.9, 0.05, 0.02), _hue(theme, "glows", rng),
		Kit.Finish.PAINT, 1.8)
	var face := Transform3D(f.basis, f * Vector3(0, 2.85, -0.05))
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	match motif:
		0:
			_circuit(kit, face, side, rng)
		1:
			_chevrons(kit, face, rng)
		_:
			_rings(kit, face, side, rng)
	for n in 2:
		var at := Vector3(-0.7 + n * 1.4 + rng.randf_range(-0.3, 0.3), 0, -0.55)
		if rng.randf() < 0.5:
			kit.person(f, at, rng.randf_range(-0.4, 0.4), _pose(rng), rng, _flag(theme, rng))
		else:
			kit.figure(f, at, rng)


## A teal chip with gold traces running across the board to round pads.
func _circuit(kit: Kit, face: Transform3D, side: float, rng: RandomNumberGenerator) -> void:
	var chip := Vector3(0.75 * side, 0.45, 0)
	kit.part(Kit.Kind.FINE_BALL, face, chip, Vector3(1.3, 1.3, 0.02), TEAL)
	kit.part(Kit.Kind.FINE_BOX, face, chip + Vector3(0, 0, -0.015), Vector3(0.62, 0.62, 0.02), NIGHT)
	kit.part(Kit.Kind.FINE_BOX, face, chip + Vector3(0, 0, -0.025), Vector3(0.3, 0.3, 0.02), GOLD, Kit.Finish.METAL)
	for n in 5:
		var y := -1.3 + n * 0.55 + rng.randf_range(-0.06, 0.06)
		var reach := rng.randf_range(1.2, 2.3)
		var end := 1.35 * side - reach * side
		kit.part(Kit.Kind.FINE_BOX, face, Vector3((1.35 * side + end) * 0.5, y, -0.01), Vector3(reach, 0.06, 0.02),
			GOLD, Kit.Finish.METAL)
		kit.part(Kit.Kind.FINE_BALL, face, Vector3(end, y, -0.02), Vector3(0.17, 0.17, 0.02), CREAM)
		if n % 2 == 0:
			var rise := rng.randf_range(0.25, 0.45)
			kit.part(Kit.Kind.FINE_BOX, face, Vector3(end, y + rise * 0.5, -0.01), Vector3(0.06, rise, 0.02), TEAL)
	kit.part(Kit.Kind.FINE_BOX, face, Vector3(0, -1.6, -0.01), Vector3(2.9, 0.16, 0.02), ORANGE)


## Three bold chevrons over a dark band with a gold rule.
func _chevrons(kit: Kit, face: Transform3D, rng: RandomNumberGenerator) -> void:
	var colors: Array[Color] = [GOLD, SLATE, ORANGE if rng.randf() < 0.5 else TEAL]
	for n in 3:
		var tip := Vector3(-0.5 + n * 0.7, 0.4, -0.01)
		for slope: float in [-1.0, 1.0]:
			kit.part(Kit.Kind.FINE_BOX, face, tip + Vector3(-0.39, -0.39 * slope, 0), Vector3(1.1, 0.26, 0.02),
				colors[n], Kit.Finish.PAINT, 0.0, Basis(Vector3.BACK, PI * 0.25 * slope))
	kit.part(Kit.Kind.FINE_BOX, face, Vector3(0, -1.25, -0.01), Vector3(2.9, 0.62, 0.02), NIGHT)
	kit.part(Kit.Kind.FINE_BOX, face, Vector3(0, -0.86, -0.015), Vector3(2.9, 0.08, 0.02), GOLD, Kit.Finish.METAL)


## Concentric gold and teal rings beside a row of bars of varied height.
func _rings(kit: Kit, face: Transform3D, side: float, rng: RandomNumberGenerator) -> void:
	var centre := Vector3(0.7 * side, 0.4, 0)
	var sizes: Array[float] = [1.5, 1.12, 0.76, 0.32]
	var colors: Array[Color] = [GOLD, NIGHT, TEAL, CREAM]
	for n in 4:
		kit.part(Kit.Kind.FINE_BALL, face, centre + Vector3(0, 0, -0.01 * (n + 1)), Vector3(sizes[n], sizes[n], 0.02),
			colors[n])
	var bars: Array[Color] = [GOLD, TEAL, CREAM, ORANGE]
	for n in 4:
		var tall := rng.randf_range(1.0, 2.7)
		kit.part(Kit.Kind.FINE_BOX, face, Vector3(-0.7 * side + (n - 1.5) * 0.32, -1.5 + tall * 0.5, -0.01),
			Vector3(0.2, tall, 0.02), bars[n])


## A slim slate sign tower with a printed face, lit edges and a gold cap.
func _build_totem(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, theme: Dictionary) -> void:
	var glow := _hue(theme, "glows", rng)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.15, 0), Vector3(1.2, 0.3, 0.6), NIGHT)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 2.4, 0.02), Vector3(0.95, 4.2, 0.3), SLATE)
	kit.part(Kit.Kind.BOX, f, Vector3(0, 4.56, 0.02), Vector3(1.05, 0.12, 0.4), GOLD, Kit.Finish.METAL)
	for x: float in [-0.44, 0.44]:
		kit.part(Kit.Kind.FINE_BOX, f, Vector3(x, 2.4, -0.14), Vector3(0.04, 4.0, 0.04), glow, Kit.Finish.PAINT, 1.8)
	var face := Transform3D(f.basis, f * Vector3(0, 2.6, -0.14))
	kit.part(Kit.Kind.FINE_BOX, face, Vector3.ZERO, Vector3(0.72, 3.2, 0.02), _hue(theme, "canvas", rng))
	kit.part(Kit.Kind.FINE_BALL, face, Vector3(0, 0.9, -0.015), Vector3(0.6, 0.6, 0.02), GOLD)
	kit.part(Kit.Kind.FINE_BALL, face, Vector3(0, 0.9, -0.025), Vector3(0.3, 0.3, 0.02), NIGHT)
	var bands: Array[Color] = [TEAL, GOLD, SLATE]
	for n in 3:
		kit.part(Kit.Kind.FINE_BOX, face, Vector3(0, -0.2 - n * 0.45, -0.015), Vector3(0.6, 0.16, 0.02), bands[n])


## A gold gear sculpture standing on its edge on a slate plinth.
func _build_gear(kit: Kit, f: Transform3D, rng: RandomNumberGenerator, _theme: Dictionary) -> void:
	kit.part(Kit.Kind.BOX, f, Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 1.0), SLATE)
	kit.part(Kit.Kind.FINE_BOX, f, Vector3(0, 0.45, -0.51), Vector3(1.6, 0.12, 0.02), GOLD, Kit.Finish.METAL)
	var hub := Vector3(0, 2.15, 0)
	kit.part(Kit.Kind.BALL, f, hub, Vector3(2.4, 2.4, 0.36), GOLD, Kit.Finish.METAL)
	kit.part(Kit.Kind.BALL, f, hub + Vector3(0, 0, -0.1), Vector3(0.9, 0.9, 0.3), SLATE, Kit.Finish.METAL)
	kit.part(Kit.Kind.FINE_BALL, f, hub + Vector3(0, 0, -0.22), Vector3(0.36, 0.36, 0.1), GOLD, Kit.Finish.METAL)
	var spin := rng.randf() * TAU
	for tooth in 12:
		var turn := Basis(Vector3.BACK, spin + TAU * tooth / 12.0)
		kit.part(Kit.Kind.BOX, f, hub + turn * Vector3(0, 1.3, 0), Vector3(0.34, 0.34, 0.34), GOLD, Kit.Finish.METAL,
			0.0, turn)
	for n in 3:
		kit.figure(f, Vector3(rng.randf_range(-1.4, 1.4), 0, rng.randf_range(-1.6, -1.0)), rng)
