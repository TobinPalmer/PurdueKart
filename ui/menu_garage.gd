extends RefCounted
## The racer setup garage, drawn in code: scrolling columns of driver, kart and paint picks in a
## metal frame, the yellow highlight on the focused row, the stats panel and the player tabs.

const MenuKit := preload("res://ui/menu_kit.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const DriverPortraits := preload("res://ui/driver_portraits.gd")

const DRIVER := 0
const KART := 1
const PAINT := 2
## Distance between rows in a column, and the size of each pick inside its row.
const PITCH := 140.0
const PICK_SIZE := Vector2(184.0, 124.0)
const SCROLL_TIME := 0.16
const METAL_LIGHT := Color("#5c5d66")
const METAL_DEEP := Color("#2f3036")
const METAL_EDGE := Color("#1c1d22")
const COLUMN_LIGHT := Color("#e4f1fb")
const COLUMN_DEEP := Color("#b7d3ea")
const GRID := Color("#8fb4d6")
const VISOR := Color("#1b2640")
const TYRE := Color("#202128")
const HUB := Color("#c9ced8")
const GOLD := Color("#d9a92e")
const BLACK := Color("#1c1c24")
## Helmet shell and stripe colours by driver id.
const HELMETS := [
	[Color("#ff9a1f"), Color("#ffe14d")], [Color("#ff74b4"), Color("#e0284a")], [Color("#e0333c"), Color("#f6f6f6")],
	[Color("#ffb3d4"), Color("#ffcf3f")], [Color("#42c6cc"), Color("#eafcff")], [Color("#f1f1f6"), Color("#8a5ce0")],
	[Color("#f6f6f6"), Color("#e2403a")], [Color("#e2403a"), Color("#2f5fd0")], [Color("#3f9e3a"), Color("#ff8a1f")],
	[Color("#3cbf5a"), Color("#f6f6f6")], [Color("#ffd23a"), Color("#7a3fc4")], [Color("#ff7fb0"), Color("#f6f6f6")],
	[Color("#9a5a2e"), Color("#e2403a")], [Color("#6bd24a"), Color("#f6f6f6")], [Color("#4fbf4a"), Color("#ffd23a")],
	[Color("#6a3fb8"), Color("#ffd23a")], [Color("#f05050"), Color("#4f7fe8")], [Color("#ff9cc7"), Color("#ffcf3f")],
	[GOLD, BLACK],
]


## Artwork for the picks: helmets for drivers, side profiles for karts and paint swatches. Each
## shape is drawn around a centre c at scale s.
class Art:
	static func helmet(canvas: CanvasItem, c: Vector2, s: float, shell: Color, stripe: Color, number: int,
			retro := false) -> void:
		var aa := not retro
		var outline := _dome(c, s, 1.0, 150.0, 380.0, 24)
		for corner: Vector2 in [Vector2(0.92, 0.62), Vector2(0.62, 0.76), Vector2(-0.62, 0.7)]:
			outline.append(c + corner * s)
		var drop := Vector2(0.0, maxf(2.0, s * 0.08))
		var shadow := PackedVector2Array()
		for point in outline:
			shadow.append(point + drop)
		canvas.draw_colored_polygon(shadow, MenuKit.SHADOW)
		if retro:
			canvas.draw_colored_polygon(outline, shell)
		else:
			var colors := PackedColorArray()
			for point in outline:
				colors.append(shell.lightened(0.22).lerp(shell.darkened(0.18), clampf((point.y - c.y + s) / (s * 1.8), 0.0, 1.0)))
			canvas.draw_polygon(outline, colors)
		canvas.draw_polyline(_dome(c, s, 0.8, 198.0, 300.0, 12), stripe, s * 0.2, aa)
		canvas.draw_colored_polygon(_points(c, s, [Vector2(-0.64, 0.62), Vector2(0.7, 0.68), Vector2(0.64, 0.86),
			Vector2(-0.58, 0.8)]), shell.darkened(0.35))
		var visor := _points(c, s, [Vector2(0.16, -0.4), Vector2(0.58, -0.5), Vector2(0.84, -0.34),
			Vector2(0.95, -0.04), Vector2(0.88, 0.26), Vector2(0.34, 0.28), Vector2(0.12, 0.0)])
		if retro:
			canvas.draw_colored_polygon(visor, VISOR)
		else:
			var tints := PackedColorArray()
			for point in visor:
				tints.append(VISOR.lerp(Color("#3d5f93"), clampf((point.y - c.y + s * 0.5) / (s * 0.8), 0.0, 1.0)))
			canvas.draw_polygon(visor, tints)
		canvas.draw_polyline(_points(c, s, [Vector2(0.3, -0.3), Vector2(0.58, -0.38), Vector2(0.78, -0.26)]),
			Color(1.0, 1.0, 1.0, 0.55), maxf(1.5, s * 0.06), aa)
		var badge := c + Vector2(-0.42, 0.18) * s
		canvas.draw_circle(badge, s * 0.32, shell.darkened(0.55), true, -1.0, aa)
		canvas.draw_circle(badge, s * 0.27, Color.WHITE, true, -1.0, aa)
		var font := MenuKit.Pen.font(900)
		var pixels := maxi(9, roundi(s * 0.36))
		var digits := str(number)
		var width := MenuKit.Pen.text_width(font, digits, pixels)
		canvas.draw_string(font, badge + Vector2(-width * 0.5, (font.get_ascent(pixels) - font.get_descent(pixels)) * 0.5),
			digits, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, MenuKit.INK)
		if not retro:
			canvas.draw_polyline(_dome(c, s, 0.7, 205.0, 250.0, 8), Color(1.0, 1.0, 1.0, 0.6), maxf(1.5, s * 0.08), true)
		var edge := outline.duplicate()
		edge.append(outline[0])
		canvas.draw_polyline(edge, MenuKit.RETRO_INK if retro else shell.darkened(0.55), maxf(1.5, s * 0.05), aa)

	## A kart in side profile facing right. The wheels stand on y = 0.57 s below the centre.
	static func kart(canvas: CanvasItem, c: Vector2, s: float, chassis: int, body: Color, retro := false) -> void:
		var aa := not retro
		var edge := MenuKit.RETRO_INK if retro else body.darkened(0.5)
		var line := maxf(1.5, s * 0.035)
		_ellipse(canvas, c + Vector2(0.0, 0.57) * s, Vector2(1.18, 0.09) * s, MenuKit.SHADOW)
		match chassis:
			1:
				_wheel(canvas, c + Vector2(-0.72, 0.31) * s, 0.26 * s, aa)
				_wheel(canvas, c + Vector2(0.8, 0.35) * s, 0.22 * s, aa)
				_poly(canvas, c, s, [Vector2(-1.08, -0.18), Vector2(-0.72, -0.18), Vector2(-0.72, 0.16),
					Vector2(-1.08, 0.16)], Color("#8a8f99"), edge, line, aa)
				for tube: Array in [[Vector2(-1.0, 0.24), Vector2(1.08, 0.24)],
						[Vector2(-0.9, 0.04), Vector2(-0.2, 0.04), Vector2(0.42, 0.12), Vector2(1.04, 0.2)],
						[Vector2(-0.56, 0.24), Vector2(-0.56, -0.46), Vector2(-0.3, -0.52), Vector2(-0.24, 0.04)]]:
					var points := _points(c, s, tube)
					canvas.draw_polyline(points, edge, s * 0.11, aa)
					canvas.draw_polyline(points, body, s * 0.065, aa)
				_seat(canvas, c, s, Vector2(-0.5, 0.02), edge, aa)
				_steering(canvas, c, s, Vector2(0.36, 0.1), edge, line, aa)
			2:
				_wheel(canvas, c + Vector2(-0.72, 0.33) * s, 0.24 * s, aa)
				_wheel(canvas, c + Vector2(0.8, 0.35) * s, 0.22 * s, aa)
				for strut: Array in [[Vector2(-0.98, -0.5), Vector2(-0.92, -0.02)], [Vector2(-0.68, -0.5), Vector2(-0.64, -0.08)]]:
					canvas.draw_polyline(_points(c, s, strut), edge, s * 0.07, aa)
				_poly(canvas, c, s, [Vector2(-1.04, -0.04), Vector2(-0.5, -0.16), Vector2(1.22, 0.16), Vector2(1.12, 0.32),
					Vector2(-1.04, 0.32)], body, edge, line, aa)
				_seat(canvas, c, s, Vector2(-0.42, -0.08), edge, aa)
				_steering(canvas, c, s, Vector2(0.3, 0.02), edge, line, aa)
				_poly(canvas, c, s, [Vector2(-1.2, -0.62), Vector2(-0.5, -0.62), Vector2(-0.56, -0.48), Vector2(-1.2, -0.48)],
					body.darkened(0.2), edge, line, aa)
			3:
				_wheel(canvas, c + Vector2(-0.74, 0.35) * s, 0.22 * s, aa)
				_wheel(canvas, c + Vector2(0.82, 0.37) * s, 0.2 * s, aa)
				var canopy := PackedVector2Array()
				for step in 13:
					var angle := PI + PI * step / 12.0
					canopy.append(c + Vector2(-0.12 + cos(angle) * 0.46, -0.06 + sin(angle) * 0.36) * s)
				canvas.draw_colored_polygon(canopy, VISOR)
				_poly(canvas, c, s, [Vector2(-1.16, 0.1), Vector2(-1.0, -0.1), Vector2(-0.62, -0.08), Vector2(0.36, -0.06),
					Vector2(0.7, 0.0), Vector2(1.26, 0.18), Vector2(1.2, 0.32), Vector2(-1.1, 0.32)], body, edge, line, aa)
				canvas.draw_polyline(_points(c, s, [Vector2(-1.0, 0.14), Vector2(1.1, 0.2)]), Color("#e8ecf2"), s * 0.05, aa)
				canvas.draw_polyline(_points(c, s, [Vector2(-0.4, -0.3), Vector2(-0.1, -0.38)]), Color(1.0, 1.0, 1.0, 0.5),
					maxf(1.5, s * 0.05), aa)
			4:
				_wheel(canvas, c + Vector2(-0.55, 0.39) * s, 0.18 * s, aa)
				_wheel(canvas, c + Vector2(0.55, 0.39) * s, 0.18 * s, aa)
				_ellipse(canvas, c + Vector2(0.0, -0.02) * s, Vector2(0.86, 0.5) * s, body, edge, line, aa)
				_ellipse(canvas, c + Vector2(0.26, -0.18) * s, Vector2(0.38, 0.24) * s, Color("#bfe6ff"), edge, line, aa)
				_ellipse(canvas, c + Vector2(0.16, -0.26) * s, Vector2(0.12, 0.06) * s, Color(1.0, 1.0, 1.0, 0.7))
				_ellipse(canvas, c + Vector2(-0.84, 0.02) * s, Vector2(0.08, 0.08) * s, Color("#ff5a4a"), edge, line, aa)
			5:
				_wheel(canvas, c + Vector2(-0.76, 0.27) * s, 0.3 * s, aa)
				_wheel(canvas, c + Vector2(0.64, 0.29) * s, 0.28 * s, aa)
				canvas.draw_polyline(_points(c, s, [Vector2(-0.96, -0.42), Vector2(-0.9, 0.0)]), edge, s * 0.07, aa)
				_poly(canvas, c, s, [Vector2(-1.04, 0.0), Vector2(-0.62, -0.14), Vector2(-0.2, -0.14), Vector2(0.18, 0.04),
					Vector2(1.18, 0.14), Vector2(1.18, 0.22), Vector2(-1.04, 0.28)], body, edge, line, aa)
				_poly(canvas, c, s, [Vector2(0.84, 0.26), Vector2(1.28, 0.26), Vector2(1.28, 0.36), Vector2(0.84, 0.36)],
					body.darkened(0.25), edge, line, aa)
				_poly(canvas, c, s, [Vector2(-1.2, -0.52), Vector2(-0.74, -0.52), Vector2(-0.78, -0.4), Vector2(-1.2, -0.4)],
					body.darkened(0.25), edge, line, aa)
				_seat(canvas, c, s, Vector2(-0.36, -0.1), edge, aa)
				canvas.draw_polyline(_points(c, s, [Vector2(-0.1, 0.1), Vector2(1.0, 0.17)]), Color(1.0, 1.0, 1.0, 0.7),
					maxf(1.5, s * 0.04), aa)
			6:
				_wheel(canvas, c + Vector2(-0.7, 0.2) * s, 0.37 * s, aa)
				_wheel(canvas, c + Vector2(0.24, 0.42) * s, 0.15 * s, aa)
				_wheel(canvas, c + Vector2(0.6, 0.42) * s, 0.15 * s, aa)
				_poly(canvas, c, s, [Vector2(0.44, -0.62), Vector2(0.64, -0.62), Vector2(0.64, -0.2), Vector2(0.44, -0.2)],
					BLACK, edge, line, aa)
				_poly(canvas, c, s, [Vector2(0.38, -0.72), Vector2(0.7, -0.72), Vector2(0.7, -0.62), Vector2(0.38, -0.62)],
					GOLD, edge, line, aa)
				var boiler := Rect2(c + Vector2(-0.4, -0.3) * s, Vector2(1.3, 0.48) * s)
				MenuKit.Pen.fill(canvas, boiler, s * 0.22, BLACK)
				for band: float in [-0.02, 0.4]:
					canvas.draw_rect(Rect2(c + Vector2(band, -0.3) * s, Vector2(0.07, 0.48) * s), GOLD)
				_poly(canvas, c, s, [Vector2(-1.06, -0.58), Vector2(-0.36, -0.58), Vector2(-0.36, 0.22), Vector2(-1.06, 0.22)],
					body, edge, line, aa)
				_poly(canvas, c, s, [Vector2(-0.92, -0.48), Vector2(-0.5, -0.48), Vector2(-0.5, -0.18), Vector2(-0.92, -0.18)],
					VISOR, edge, line, aa)
				_poly(canvas, c, s, [Vector2(-1.16, -0.7), Vector2(-0.26, -0.7), Vector2(-0.3, -0.58), Vector2(-1.12, -0.58)],
					body.darkened(0.35), edge, line, aa)
				_poly(canvas, c, s, [Vector2(0.86, 0.18), Vector2(1.22, 0.52), Vector2(0.86, 0.52)], GOLD, edge, line, aa)
				canvas.draw_circle(c + Vector2(0.92, -0.12) * s, s * 0.08, Color("#fff1b0"), true, -1.0, aa)
				canvas.draw_circle(c + Vector2(0.92, -0.12) * s, s * 0.08, edge, false, line, aa)
			_:
				_wheel(canvas, c + Vector2(-0.72, 0.33) * s, 0.24 * s, aa)
				_wheel(canvas, c + Vector2(0.78, 0.35) * s, 0.22 * s, aa)
				_poly(canvas, c, s, [Vector2(-1.1, 0.06), Vector2(-1.0, -0.12), Vector2(-0.3, -0.12), Vector2(-0.12, 0.0),
					Vector2(0.56, 0.02), Vector2(1.02, 0.1), Vector2(1.14, 0.22), Vector2(1.02, 0.32), Vector2(-1.0, 0.34)],
					body, edge, line, aa)
				if chassis < 0:
					canvas.draw_polyline(_points(c, s, [Vector2(-1.0, 0.16), Vector2(1.06, 0.2)]), Color.WHITE, s * 0.07, aa)
				_seat(canvas, c, s, Vector2(-0.46, -0.1), edge, aa)
				_steering(canvas, c, s, Vector2(0.3, -0.02), edge, line, aa)
				canvas.draw_polyline(_points(c, s, [Vector2(-0.9, -0.06), Vector2(-0.4, -0.06)]), Color(1.0, 1.0, 1.0, 0.45),
					maxf(1.5, s * 0.04), aa)

	## A round paint chip. The team paint shows a checker band because its colour follows the player.
	static func swatch(canvas: CanvasItem, c: Vector2, s: float, color: Color, team: bool, retro := false) -> void:
		var aa := not retro
		canvas.draw_circle(c + Vector2(0.0, maxf(2.0, s * 0.08)), s, MenuKit.SHADOW, true, -1.0, aa)
		canvas.draw_circle(c, s, Color.WHITE, true, -1.0, aa)
		canvas.draw_arc(c, s, 0.0, TAU, 48, MenuKit.RETRO_INK if retro else Color(0.0, 0.0, 0.0, 0.25), 1.5, aa)
		var r := s * 0.82
		if retro:
			canvas.draw_circle(c, r, color, true, -1.0, false)
		else:
			var disc := PackedVector2Array()
			var colors := PackedColorArray()
			for step in 40:
				var point := c + Vector2.from_angle(step * TAU / 40.0) * r
				disc.append(point)
				colors.append(color.lightened(0.25).lerp(color.darkened(0.2), clampf((point.y - c.y + r) / (r * 2.0), 0.0, 1.0)))
			canvas.draw_polygon(disc, colors)
		if team:
			var cell := r * 1.56 / 8.0
			for column in 8:
				for row in 2:
					canvas.draw_rect(Rect2(c + Vector2(-r * 0.78 + column * cell, -cell + row * cell), Vector2(cell, cell)),
						MenuKit.INK if (column + row) % 2 == 0 else Color.WHITE)
		if not retro:
			canvas.draw_circle(c + Vector2(-0.34, -0.42) * s, s * 0.12, Color(1.0, 1.0, 1.0, 0.75), true, -1.0, true)
			canvas.draw_circle(c + Vector2(-0.12, -0.56) * s, s * 0.06, Color(1.0, 1.0, 1.0, 0.6), true, -1.0, true)

	static func _dome(c: Vector2, s: float, scale: float, from: float, to: float, steps: int) -> PackedVector2Array:
		var points := PackedVector2Array()
		for step in steps:
			var angle := deg_to_rad(lerpf(from, to, float(step) / float(steps - 1)))
			points.append(c + Vector2(cos(angle), -0.06 + sin(angle) * 0.92) * s * scale)
		return points

	static func _points(c: Vector2, s: float, shape: Array) -> PackedVector2Array:
		var points := PackedVector2Array()
		for point: Vector2 in shape:
			points.append(c + point * s)
		return points

	static func _poly(canvas: CanvasItem, c: Vector2, s: float, shape: Array, fill: Color, edge: Color, width: float,
			aa: bool) -> void:
		var points := _points(c, s, shape)
		canvas.draw_colored_polygon(points, fill)
		points.append(points[0])
		canvas.draw_polyline(points, edge, width, aa)

	static func _ellipse(canvas: CanvasItem, center: Vector2, radii: Vector2, fill: Color, edge := Color.TRANSPARENT,
			width := 0.0, aa := true) -> void:
		var points := PackedVector2Array()
		for step in 32:
			points.append(center + Vector2.from_angle(step * TAU / 32.0) * radii)
		canvas.draw_colored_polygon(points, fill)
		if edge.a > 0.0:
			points.append(points[0])
			canvas.draw_polyline(points, edge, width, aa)

	static func _wheel(canvas: CanvasItem, at: Vector2, r: float, aa: bool) -> void:
		canvas.draw_circle(at, r, TYRE, true, -1.0, aa)
		canvas.draw_circle(at, r * 0.52, HUB, true, -1.0, aa)
		canvas.draw_circle(at, r * 0.2, METAL_DEEP, true, -1.0, aa)
		if aa:
			canvas.draw_arc(at, r * 0.78, deg_to_rad(200.0), deg_to_rad(260.0), 8, Color(1.0, 1.0, 1.0, 0.25), maxf(1.0, r * 0.12), true)

	static func _seat(canvas: CanvasItem, c: Vector2, s: float, at: Vector2, edge: Color, aa: bool) -> void:
		_poly(canvas, c, s, [at + Vector2(-0.16, 0.06), at + Vector2(-0.12, -0.4), at + Vector2(0.0, -0.44),
			at + Vector2(0.06, -0.36), at + Vector2(0.04, 0.0), at + Vector2(0.3, 0.0), at + Vector2(0.3, 0.08)],
			METAL_DEEP, edge, maxf(1.5, s * 0.03), aa)

	static func _steering(canvas: CanvasItem, c: Vector2, s: float, base: Vector2, edge: Color, width: float,
			aa: bool) -> void:
		var top := base + Vector2(-0.16, -0.34)
		canvas.draw_polyline(_points(c, s, [base, top]), edge, s * 0.05, aa)
		_ellipse(canvas, c + top * s, Vector2(0.05, 0.12) * s, METAL_DEEP, edge, width, aa)


## One choice in a column: a driver's portrait, a kart or a paint chip, centred in its row with
## no name under it. As in MK8D the guide bar names the focused pick, so each name shows once. A
## driver without a portrait shows a numbered helmet instead, and no pick carries a check: the
## frame and the column's middle band show which pick is equipped.
class Pick extends MenuKit.Tile:
	## How far the art keeps from the pick's top and bottom edges. At the pulse's peak the frame's
	## chevrons, soft edges and all, reach 15 px into the row below and 11 px into the row above.
	const ART_INSET := 18.0
	var kind := DRIVER
	var id := 0
	var row := 0
	## The body colour for kart art and the colour of a paint chip.
	var tint := Color.WHITE
	## The driver's portrait; null on kart and paint picks.
	var portrait: DriverPortraits.Portrait

	func _init() -> void:
		super()
		hover_focus = false
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _ready() -> void:
		if kind != DRIVER:
			return
		portrait = DriverPortraits.Portrait.new()
		portrait.name = "Portrait"
		portrait.rim = 2.0
		portrait.set_retro(retro)
		add_child(portrait)
		portrait.show_driver(id)
		_place_portrait()
		queue_redraw()

	func set_retro(value: bool) -> void:
		super(value)
		if portrait:
			portrait.set_retro(value)

	func _on_resized() -> void:
		super()
		_place_portrait()

	func _place_portrait() -> void:
		if portrait:
			var box := portrait_box()
			portrait.position = box.position
			portrait.size = box.size

	## Where the driver portrait, or the helmet standing in for it, sits: a square as tall as the art
	## box, centred in the pick.
	func portrait_box() -> Rect2:
		var art := art_box()
		return Rect2(roundf((size.x - art.size.y) * 0.5), art.position.y, art.size.y, art.size.y)

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		if is_hovered() and not has_focus() and not disabled:
			MenuKit.Pen.fill(self, box.grow(-2.0), 16.0, Color(1.0, 1.0, 1.0, 0.45))
		match kind:
			DRIVER:
				if portrait == null or portrait.texture == null:
					var colors: Array = HELMETS[clampi(id, 0, HELMETS.size() - 1)]
					var s := helmet_scale()
					Art.helmet(self, helmet_centre(), s, colors[0], colors[1], id + 1, retro)
			KART:
				Art.kart(self, kart_centre(), kart_scale(), id, tint, retro)
			_:
				var chip := swatch_box()
				Art.swatch(self, chip.get_center(), chip.size.x * 0.5, tint, id == 0, retro)

	## The band the art fills: the pick's width less a margin, between the reach of the frame's
	## chevrons on the rows above and below.
	func art_box() -> Rect2:
		return Rect2(6.0, ART_INSET, size.x - 12.0, size.y - ART_INSET * 2.0)

	## The helmet's scale and centre: its dome and chin guard span about 1.9 s, centred in the
	## portrait's box.
	func helmet_scale() -> float:
		return portrait_box().size.y * 0.5

	func helmet_centre() -> Vector2:
		return portrait_box().get_center() + Vector2(0.0, helmet_scale() * 0.03)

	## The kart's scale: the longest kart spans 2.6 s and the tallest 1.4 s from cab to shadow.
	func kart_scale() -> float:
		var art := art_box()
		return minf(art.size.x / 2.6, art.size.y / 1.4)

	## The kart's centre, a little low in the art box, since its shadow reaches less far below the
	## centre than the tallest cab does above it.
	func kart_centre() -> Vector2:
		return art_box().get_center() + Vector2(0.0, kart_scale() * 0.06)

	## The paint chip's bounds, centred in the art box.
	func swatch_box() -> Rect2:
		var art := art_box()
		var radius := minf(art.size.x, art.size.y) * 0.47
		return Rect2(art.get_center() - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)

	## The bounds of the pick's ink, outlines and drop shadows included: the portrait's silhouette,
	## which the atlas keeps GUTTER cell pixels inside its cell, and its outline; the helmet standing
	## in for it; the kart from its longest nose and tallest cab to its shadow; or the paint chip and
	## its shadow. The frame's chevrons end short of it.
	func art_bounds() -> Rect2:
		match kind:
			DRIVER:
				if portrait != null and portrait.texture != null:
					var box := portrait_box()
					return box.grow(portrait.rim - box.size.y * DriverPortraits.GUTTER / float(DriverPortraits.CELL))
				var s := helmet_scale()
				return Rect2(helmet_centre() + Vector2(-1.03, -1.01) * s, Vector2(2.06, 1.88) * s)
			KART:
				var s := kart_scale()
				return Rect2(kart_centre() + Vector2(-1.22, -0.74) * s, Vector2(2.52, 1.42) * s)
		var chip := swatch_box()
		return Rect2(chip.position - Vector2.ONE, chip.size + Vector2(2.0, 1.0 + maxf(2.0, chip.size.x * 0.04)))


## Frosted fades over the top and bottom of a column, so rows away from the middle recede.
class Veil extends Control:
	var retro := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var depth := size.y * 0.3
		if retro:
			for step in 3:
				var band := depth * (1.0 - step / 3.0)
				var tone := Color(MenuKit.RETRO_PAPER, 0.32)
				draw_rect(Rect2(0.0, 0.0, size.x, roundf(band)), tone)
				draw_rect(Rect2(0.0, size.y - roundf(band), size.x, roundf(band)), tone)
			return
		var frost := Color(COLUMN_LIGHT, 0.82)
		var clear := Color(COLUMN_LIGHT, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, depth), Vector2(0.0, depth)]),
			PackedColorArray([frost, frost, clear, clear]))
		var deep := Color(COLUMN_DEEP, 0.82)
		var deep_clear := Color(COLUMN_DEEP, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0.0, size.y - depth), Vector2(size.x, size.y - depth), Vector2(size.x, size.y),
			Vector2(0.0, size.y)]), PackedColorArray([deep_clear, deep_clear, deep, deep]))


## A clipped column of picks that scrolls so the focused row sits in the middle band.
class Column extends Control:
	signal step_requested(direction: int)
	var strip := Control.new()
	var veil := Veil.new()
	var picks: Array[Pick] = []
	var retro := false
	var _tween: Tween

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_NONE
		strip.name = "Strip"
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(strip)
		add_child(veil)
		strip.item_rect_changed.connect(queue_redraw)
		resized.connect(_layout)

	func set_retro(value: bool) -> void:
		retro = value
		veil.retro = value
		veil.queue_redraw()
		for pick in picks:
			pick.set_retro(value)
		queue_redraw()

	func add_pick(pick: Pick) -> void:
		pick.row = picks.size()
		picks.append(pick)
		strip.add_child(pick)
		_layout()

	func centre_on(row: int, animate: bool) -> void:
		var goal := roundf(size.y * 0.5 - (row + 0.5) * PITCH)
		if _tween:
			_tween.kill()
		if animate and is_inside_tree():
			_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tween.tween_property(strip, "position:y", goal, SCROLL_TIME)
		else:
			strip.position.y = goal

	func _layout() -> void:
		strip.size = Vector2(size.x, picks.size() * PITCH)
		veil.size = size
		for pick in picks:
			pick.size = PICK_SIZE
			pick.position = Vector2(roundf((size.x - PICK_SIZE.x) * 0.5), pick.row * PITCH + (PITCH - PICK_SIZE.y) * 0.5)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var wheel := event as InputEventMouseButton
		if wheel == null or not wheel.pressed:
			return
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			step_requested.emit(-1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1)

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		var ink := Color(MenuKit.RETRO_INK, 0.14) if retro else Color(GRID, 0.28)
		if retro:
			draw_rect(box, MenuKit.RETRO_PAPER)
		else:
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]),
				PackedColorArray([COLUMN_LIGHT, COLUMN_LIGHT, COLUMN_DEEP, COLUMN_DEEP]))
		# Graph paper scrolls with the picks; every fourth line is stronger.
		var offset := fposmod(strip.position.y, 64.0)
		var y := offset - 64.0
		var index := 0
		while y < size.y:
			var major := index % 4 == 0
			var tone := Color(ink, ink.a * (1.8 if major else 1.0))
			draw_rect(Rect2(0.0, roundf(y), size.x, 2.0 if major else 1.0), tone)
			draw_rect(Rect2(size.x - (14.0 if major else 8.0), roundf(y), 14.0 if major else 8.0, 2.0), Color(ink, 0.7))
			y += 16.0
			index += 1
		var x := 16.0
		while x < size.x:
			draw_rect(Rect2(roundf(x), 0.0, 1.0, size.y), ink)
			x += 16.0
		var band := Rect2(6.0, roundf(size.y * 0.5 - PITCH * 0.5) + 4.0, size.x - 12.0, PITCH - 8.0)
		if retro:
			draw_rect(band, Color(Color.WHITE, 0.55))
			draw_rect(Rect2(band.position, Vector2(band.size.x, 4.0)), MenuKit.RETRO_INK)
			draw_rect(Rect2(band.position.x, band.end.y - 4.0, band.size.x, 4.0), MenuKit.RETRO_INK)
		else:
			MenuKit.Pen.fill(self, band, 14.0, Color(1.0, 1.0, 1.0, 0.6))
			MenuKit.Pen.stroke(self, band, 14.0, Color.WHITE, 2.0)


## The yellow frame on the focused column's middle row, with a flat chevron on its top edge while
## a row lies above and on its bottom edge while one lies below. It glides between columns and
## hides while focus is elsewhere, such as on the player tabs.
class Highlight extends Control:
	## The chevron as width by height, with its base on the frame's edge so it grows out of the
	## frame: wide, flat and pale yellow with no outline, as in MK8D.
	const CHEVRON := Vector2(60.0, 12.0)
	const CHEVRON_FACE := Color("#fff3a0")
	## A soft darker-gold underside under each face, lit from above: on the same base and wider,
	## so it edges the lower slopes, and under the down chevron deeper too, showing below the tip
	## as a thickness. It sets the pale faces off the light grid.
	const CHEVRON_UNDERSIDE := Color("#c9a800", 0.5)
	const UNDERSIDE_GROW := Vector2(6.0, 4.0)
	## Retro Arcade's chevron instead: a small yellow face in an ink outline, both based on the edge.
	const RETRO_CHEVRON := Vector2(32.0, 9.0)
	const RETRO_CHEVRON_OUTLINE := Vector2(40.0, 12.0)
	var columns: Array[Column] = []
	var retro := false
	var _from := Rect2()
	var _goal := Rect2()
	var _shown := Rect2()
	var _blend := 1.0
	var _alpha := 0.0
	var _phase := 0.0
	var _rows := Vector2i(0, 1)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _process(delta: float) -> void:
		var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		var focused: Column = null
		for column in columns:
			if owner != null and column.is_ancestor_of(owner):
				focused = column
				if owner is Pick:
					_rows = Vector2i((owner as Pick).row, column.picks.size())
		if focused != null:
			var goal := frame_for(focused)
			if goal != _goal:
				_from = _shown if _alpha > 0.01 else goal
				_goal = goal
				_blend = 0.0
		_blend = minf(1.0, _blend + delta / MenuKit.FOCUS_TIME)
		var eased := RaceHud.Ink.ease_out(_blend)
		_shown = Rect2(_from.position.lerp(_goal.position, eased), _from.size.lerp(_goal.size, eased))
		_alpha = move_toward(_alpha, 1.0 if focused != null else 0.0, delta / 0.12)
		_phase = fmod(_phase + delta / MenuKit.PULSE_TIME, 1.0)
		queue_redraw()

	## The frame around a column's middle row, before the pulse.
	static func frame_for(column: Control) -> Rect2:
		var middle := column.position.y + column.size.y * 0.5
		return Rect2(column.position.x - 6.0, middle - PITCH * 0.5 - 2.0, column.size.x + 12.0, PITCH + 4.0)

	## The frame scaled about its centre by the pulse, on whole pixels for Retro Arcade.
	static func pulsed(rect: Rect2, pulse: float, snap: bool) -> Rect2:
		var scaled := Rect2(rect.get_center() - rect.size * pulse * 0.5, rect.size * pulse)
		return Rect2(scaled.position.round(), scaled.size.round()) if snap else scaled

	## The shapes a skin's chevron pointing up (direction -1) or down (direction 1) is drawn from,
	## outermost first: Retro Arcade's outline and face, or the underside and face otherwise.
	static func chevron_shapes(snap: bool, direction: float) -> Array[Vector2]:
		if snap:
			return [RETRO_CHEVRON_OUTLINE, RETRO_CHEVRON]
		return [CHEVRON + Vector2(UNDERSIDE_GROW.x, UNDERSIDE_GROW.y if direction > 0.0 else 0.0), CHEVRON]

	## A flat chevron of the given width and height, with its base on the frame's top edge pointing
	## up (direction -1) or on its bottom edge pointing down (direction 1).
	static func chevron(frame: Rect2, direction: float, shape: Vector2) -> PackedVector2Array:
		var base := Vector2(frame.get_center().x, frame.position.y if direction < 0.0 else frame.end.y)
		return PackedVector2Array([base - Vector2(shape.x * 0.5, 0.0), base + Vector2(shape.x * 0.5, 0.0),
			base + Vector2(0.0, shape.y * direction)])

	func _draw() -> void:
		if _alpha <= 0.01 or _shown.size.x < 1.0:
			return
		var pulse := 1.0 + MenuKit.PULSE_SCALE * 0.5 * (1.0 - cos(_phase * TAU))
		var rect := pulsed(_shown, pulse, retro)
		var yellow := Color(MenuKit.YELLOW, _alpha)
		var directions: Array[float] = []
		if _rows.x > 0:
			directions.append(-1.0)
		if _rows.x < _rows.y - 1:
			directions.append(1.0)
		if not retro:
			MenuKit.Pen.stroke(self, Rect2(rect.position + Vector2(0.0, 4.0), rect.size), 16.0, Color(MenuKit.SHADOW, 0.3 * _alpha), 7.0)
			MenuKit.Pen.stroke(self, rect.grow(4.0), 20.0, Color(MenuKit.YELLOW, 0.3 * _alpha), 6.0)
			MenuKit.Pen.stroke(self, rect, 16.0, yellow, 7.0)
			MenuKit.Pen.stroke(self, rect.grow(-4.0), 12.5, Color(MenuKit.YELLOW_DEEP, 0.85 * _alpha), 1.5)
			var under := Color(CHEVRON_UNDERSIDE, CHEVRON_UNDERSIDE.a * _alpha)
			for direction in directions:
				var shapes := chevron_shapes(false, direction)
				_chevron(chevron(rect, direction, shapes[0]), under)
				_chevron(chevron(rect, direction, shapes[1]), Color(CHEVRON_FACE, _alpha))
			return
		# Outlines go under the frame and faces over it, so each face runs into the frame's yellow.
		for direction in directions:
			_chevron(chevron(rect, direction, RETRO_CHEVRON_OUTLINE), Color(MenuKit.RETRO_INK, _alpha))
		for ring in [[rect.grow(4.0), MenuKit.RETRO_INK], [rect, yellow], [rect.grow(-6.0), MenuKit.RETRO_INK]]:
			var frame: Rect2 = ring[0]
			var tone: Color = ring[1]
			tone.a = _alpha
			draw_rect(Rect2(frame.position, Vector2(frame.size.x, 6.0)), tone)
			draw_rect(Rect2(frame.position.x, frame.end.y - 6.0, frame.size.x, 6.0), tone)
			draw_rect(Rect2(frame.position, Vector2(6.0, frame.size.y)), tone)
			draw_rect(Rect2(frame.end.x - 6.0, frame.position.y, 6.0, frame.size.y), tone)
		for direction in directions:
			_chevron(chevron(rect, direction, RETRO_CHEVRON), yellow)

	## A chevron filled flat: stepped in Retro Arcade, and with a soft edge otherwise.
	func _chevron(points: PackedVector2Array, color: Color) -> void:
		draw_colored_polygon(points, color)
		if not retro:
			var edge := points.duplicate()
			edge.append(points[0])
			draw_polyline(edge, color, 1.0, true)


## The metal case around the columns, with tabs at the top and bottom and wells for each column.
class Frame extends Control:
	var body := Rect2()
	var wells: Array[Rect2] = []
	## In split screen the top tab rises to hold the player tabs.
	var tall_tab := false
	## The tab's width at the body, which grows to hold four player tabs.
	var tab_width := 326.0
	var retro := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		var top_tab := _tab(body.position.y, tab_width if tall_tab else 236.0, tab_width - 46.0 if tall_tab else 196.0,
			body.position.y - 4.0 if tall_tab else 16.0, -1.0)
		var bottom_tab := _tab(body.end.y, 236.0, 196.0, 16.0, 1.0)
		if retro:
			for shape: PackedVector2Array in [top_tab, bottom_tab]:
				draw_colored_polygon(shape, Color("#406988"))
			RaceHud.Ink.pixel_plate(self, body, MenuKit.RETRO_INK, 4.0)
			RaceHud.Ink.pixel_plate(self, body.grow(-4.0), Color("#406988"), 4.0)
			for well in wells:
				RaceHud.Ink.pixel_plate(self, well, MenuKit.RETRO_INK, 4.0)
			return
		MenuKit.Pen.fill(self, Rect2(body.position + Vector2(0.0, 8.0), body.size), 22.0, MenuKit.SHADOW)
		for shape: PackedVector2Array in [top_tab, bottom_tab]:
			var colors := PackedColorArray()
			for point in shape:
				colors.append(METAL_LIGHT.lerp(METAL_DEEP, clampf(absf(point.y - body.get_center().y) / body.size.y, 0.0, 1.0)))
			draw_polygon(shape, colors)
			var edge := shape.duplicate()
			edge.append(shape[0])
			draw_polyline(edge, METAL_EDGE, 3.0, true)
		MenuKit.Pen.gradient(self, body, 22.0, METAL_LIGHT, METAL_DEEP)
		MenuKit.Pen.stroke(self, body, 22.0, METAL_EDGE, 3.0)
		draw_line(Vector2(body.position.x + 22.0, body.position.y + 3.0), Vector2(body.end.x - 22.0, body.position.y + 3.0),
			Color(1.0, 1.0, 1.0, 0.28), 2.0, true)
		for corner: Vector2 in [Vector2(14.0, 14.0), Vector2(body.size.x - 14.0, 14.0), Vector2(14.0, body.size.y - 14.0),
				Vector2(body.size.x - 14.0, body.size.y - 14.0)]:
			draw_circle(body.position + corner, 4.0, METAL_EDGE, true, -1.0, true)
			draw_circle(body.position + corner + Vector2(-0.8, -0.8), 2.6, Color("#9b9ca6"), true, -1.0, true)
		for well in wells:
			MenuKit.Pen.fill(self, well, 14.0, Color(0.06, 0.07, 0.09))
			draw_line(Vector2(well.position.x + 12.0, well.end.y - 1.0), Vector2(well.end.x - 12.0, well.end.y - 1.0),
				Color(1.0, 1.0, 1.0, 0.18), 2.0, true)
		_grips(Vector2(body.get_center().x, body.end.y + 8.0))
		if not tall_tab:
			_grips(Vector2(body.get_center().x, body.position.y - 8.0))

	## A trapezoid on the top (direction -1) or bottom (direction 1) edge of the body.
	func _tab(edge_y: float, base: float, end: float, height: float, direction: float) -> PackedVector2Array:
		var x := body.get_center().x
		var inner := edge_y - direction * 6.0
		var outer := edge_y + direction * height
		return PackedVector2Array([Vector2(x - base * 0.5, inner), Vector2(x + base * 0.5, inner),
			Vector2(x + end * 0.5, outer), Vector2(x - end * 0.5, outer)])

	func _grips(center: Vector2) -> void:
		for index in 5:
			var at := center + Vector2((index - 2) * 22.0, 0.0)
			MenuKit.Pen.fill(self, Rect2(at - Vector2(7.0, 2.5), Vector2(14.0, 5.0)), 2.5, METAL_EDGE)


## The stat bars for the current driver and kart: six segments each, filling in half steps.
class Stats extends Control:
	const NAMES := ["Speed", "Acceleration", "Weight", "Steering", "Drift"]
	var retro := false
	var _goal := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var _shown := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_process(false)

	func show_values(values: PackedFloat32Array, animate: bool) -> void:
		_goal = values.duplicate()
		if not animate:
			_shown = values.duplicate()
		set_process(animate)
		queue_redraw()

	func _process(delta: float) -> void:
		var settled := true
		for index in _shown.size():
			_shown[index] = move_toward(_shown[index], _goal[index], delta * 14.0)
			settled = settled and is_equal_approx(_shown[index], _goal[index])
		if settled:
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		# The stat names are too long for the pixel font at its legible size, so retro keeps Nunito.
		var font: Font = MenuKit.Pen.font(900) if retro else MenuKit.Pen.font(800, true)
		var pixels := 21
		if retro:
			RaceHud.Ink.pixel_plate(self, box, MenuKit.RETRO_INK, 4.0)
			RaceHud.Ink.pixel_plate(self, box.grow(-4.0), Color("#1c3253"), 4.0)
		else:
			MenuKit.Pen.fill(self, Rect2(box.position + Vector2(0.0, 6.0), box.size), 14.0, MenuKit.SHADOW)
			MenuKit.Pen.fill(self, box, 14.0, Color(0.04, 0.27, 0.4, 0.78))
			MenuKit.Pen.gloss(self, box, 14.0, 0.14, 0.3)
			MenuKit.Pen.stroke(self, box.grow(-1.0), 13.0, Color(1.0, 1.0, 1.0, 0.35), 2.0)
		var inner := box.grow_individual(-24.0, -14.0, -24.0, -14.0)
		var row_height := inner.size.y / NAMES.size()
		var label_width := 180.0
		for index in NAMES.size():
			var row := Rect2(inner.position.x, inner.position.y + index * row_height, inner.size.x, row_height)
			MenuKit.Pen.label(self, font, NAMES[index], Rect2(row.position, Vector2(label_width, row.size.y)), pixels,
				Color.WHITE, 0.0 if retro else 2.0, 0.0)
			_bar(Rect2(row.position.x + label_width + 8.0, row.get_center().y - 10.0, row.size.x - label_width - 8.0, 20.0),
				_shown[index] if index < _shown.size() else 0.0)

	func _bar(trough: Rect2, value: float) -> void:
		var gap := 3.0
		var width := (trough.size.x - gap * 5.0) / 6.0
		if retro:
			draw_rect(trough.grow(3.0), MenuKit.RETRO_INK)
		else:
			MenuKit.Pen.fill(self, trough.grow(3.0), 6.0, Color(0.0, 0.05, 0.12, 0.55))
		for segment in 6:
			var cell := Rect2(trough.position.x + segment * (width + gap), trough.position.y, width, trough.size.y)
			var amount := clampf(value - segment, 0.0, 1.0)
			if retro:
				draw_rect(cell, Color(1.0, 1.0, 1.0, 0.12))
				if amount > 0.0:
					draw_rect(Rect2(cell.position, Vector2(roundf(cell.size.x * amount), cell.size.y)), MenuKit.YELLOW)
				continue
			MenuKit.Pen.fill(self, cell, 3.0, Color(1.0, 1.0, 1.0, 0.13))
			if amount > 0.0:
				var lit := Rect2(cell.position, Vector2(cell.size.x * amount, cell.size.y))
				MenuKit.Pen.fill(self, lit, 3.0, MenuKit.YELLOW)
				MenuKit.Pen.fill(self, Rect2(lit.position, Vector2(lit.size.x, lit.size.y * 0.45)), 3.0, Color(1.0, 1.0, 0.85, 0.5))


## A player pill above the columns in split screen. The active player's pill is solid, and a
## player who has confirmed their setup gets a check after their tag.
class PlayerTab extends MenuKit.Tile:
	var active := false
	var done := false
	var team := Color.WHITE

	func _init() -> void:
		super()
		label_pixels = 18

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		var lit := _lit()
		var r := size.y * 0.5
		var ink := MenuKit.INK if lit or active else Color.WHITE
		if retro:
			RaceHud.Ink.pixel_plate(self, box, MenuKit.RETRO_INK, 4.0)
			RaceHud.Ink.pixel_plate(self, box.grow(-4.0), MenuKit.YELLOW if lit else (MenuKit.RETRO_PAPER if active
				else Color("#406988")), 4.0)
			draw_rect(Rect2(14.0, r - 6.0, 12.0, 12.0), team)
			ink = MenuKit.RETRO_INK if lit or active else Color.WHITE
		else:
			MenuKit.Pen.fill(self, Rect2(box.position + Vector2(0.0, 3.0), box.size), r, MenuKit.SHADOW)
			if lit:
				MenuKit.Pen.fill(self, box.grow(4.0), r + 4.0, Color(MenuKit.YELLOW, 0.35))
				MenuKit.Pen.fill(self, box, r, MenuKit.YELLOW)
			elif active:
				MenuKit.Pen.fill(self, box, r, Color.WHITE)
			else:
				MenuKit.Pen.fill(self, box, r, Color(1.0, 1.0, 1.0, 0.16))
				MenuKit.Pen.stroke(self, box.grow(-1.0), r - 1.0, Color(1.0, 1.0, 1.0, 0.55), 2.0)
			draw_circle(Vector2(r, r), r * 0.46, Color.WHITE, true, -1.0, true)
			draw_circle(Vector2(r, r), r * 0.34, team, true, -1.0, true)
		if done:
			var check := check_box()
			if retro:
				MenuKit.Pen.retro_check(self, check.position, 2.0)
			else:
				_check(check.get_center(), check.size.x * 0.5)
		MenuKit.Pen.label(self, MenuKit.Pen.font(800), caption, label_box(), label_pixels, ink, 0.0, 0.5)

	## The box the tag is centred in: right of the team dot, and short of the check once done.
	func label_box() -> Rect2:
		var r := size.y * 0.5
		var label := Rect2(r * 1.7, 0.0, size.x - r * 2.2, size.y)
		if done:
			label.size.x = check_box().position.x - 4.0 - label.position.x
		return label

	## Where the check sits once the player is done: at the pill's right end, inside its rim.
	func check_box() -> Rect2:
		var side := MenuKit.Pen.retro_check_side(2.0) if retro else size.y * 0.6
		return Rect2(size.x - size.y * 0.5 - side * 0.5, (size.y - side) * 0.5, side, side)
