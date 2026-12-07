extends RefCounted
## Results screen pieces drawn in the race HUD's language: a translucent shade over
## the stopped race, rank numerals in the place colours, glass result rows with a
## colour chip, slanted header plates (red and checkered for Grand Prix standings)
## and a gold trophy for the champion, plus the key glyphs and small pictograms on the
## Grand Prix spectator card. The interface keeps all text in ordinary Label nodes
## laid over these pieces, so checks and screen readers still find it.

const RaceHud := preload("res://ui/race_hud.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
const Ink := RaceHud.Ink

const SHADE := Color("#060b20")
const GLASS := Color(0.078, 0.078, 0.118, 0.78)
const GLASS_RIM := Color(1.0, 1.0, 1.0, 0.18)
const GLASS_BASE := Color(0.0, 0.0, 0.02, 0.4)
const HIGHLIGHT := Color("#ffd400")
const HIGHLIGHT_RIM := Color("#fff6b8")
const HIGHLIGHT_BASE := Color("#b88400")
const HIGHLIGHT_INK := Color("#231d08")
const CUP_RED := Color("#d8232a")
const CUP_RIM := Color("#ff8f86")
const CUP_BASE := Color("#7a0d13")
const GOLD_LIGHT := Color("#fff4b8")
const GOLD := Color("#ffc928")
const GOLD_DARK := Color("#c07a0c")
const GOLD_INK := Color("#4b2d06")
const RETRO_GLASS := Color("#1c2148e6")
const RETRO_CUP := Color("#b81d26")
const RETRO_DROP := Color(0.0, 0.0, 0.0, 0.5)
## Horizontal slant of plates, as the fraction of their height that the top edge leans right.
const SLANT := 0.22


## Style boxes shared by the results pieces and the interface's results labels.
class Styles:
	## A slanted plate with a light top rim and a hard drop edge underneath.
	static func plate(fill: Color, rim: Color, base: Color, radius := 8) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = rim
		style.border_width_top = 2
		style.set_corner_radius_all(radius)
		style.corner_detail = 6
		style.skew = Vector2(SLANT, 0.0)
		style.shadow_color = base
		style.shadow_size = 0
		style.shadow_offset = Vector2(0.0, 3.0)
		style.anti_aliasing = true
		return style

	## The rounded pill behind small tags such as COURSE BEST and +15.
	static func pill(fill: Color, edge: Color) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = edge
		style.set_border_width_all(1)
		style.border_width_bottom = 2
		style.set_corner_radius_all(9)
		style.corner_detail = 5
		style.content_margin_left = 8.0
		style.content_margin_right = 8.0
		style.content_margin_top = 0.0
		style.content_margin_bottom = 1.0
		style.anti_aliasing = true
		return style


## Darkens the stopped race behind the results: light on the left, where the local
## place shows, darker under the column of rows and the button bar.
class Shade extends RaceHud.HudWidget:
	## Gradient stops across the 1280-unit layout frame: x position and alpha.
	const STOPS := [Vector2(0.0, 0.1), Vector2(500.0, 0.16), Vector2(660.0, 0.42), Vector2(1280.0, 0.5)]
	const FLOOR_TOP := 604.0
	const FLOOR_ALPHA := 0.34
	var _bands: Array[PackedVector2Array] = []
	var _band_colors: Array[PackedColorArray] = []
	## Where the 1280x720 layout frame sits inside the shade.
	var _frame := Vector2.ZERO

	## Cover the whole window while keeping the gradient tied to the layout frame.
	func cover(backdrop: Rect2) -> void:
		position = backdrop.position
		size = backdrop.size
		_frame = -backdrop.position
		_shape()

	func _skin_changed() -> void:
		_shape()

	func _shape() -> void:
		_bands.clear()
		_band_colors.clear()
		var points: Array[Vector2] = [Vector2(minf(0.0, _frame.x), STOPS[0].y)]
		for stop: Vector2 in STOPS:
			points.append(Vector2(_frame.x + stop.x, stop.y))
		points.append(Vector2(maxf(size.x, _frame.x + 1280.0), STOPS[-1].y))
		for index in points.size() - 1:
			var a := points[index]
			var b := points[index + 1]
			var left := clampf(a.x, 0.0, size.x)
			var right := clampf(b.x, 0.0, size.x)
			if right - left < 0.5:
				continue
			var span := maxf(b.x - a.x, 0.001)
			_band(Rect2(left, 0.0, right - left, size.y), lerpf(a.y, b.y, (left - a.x) / span),
				lerpf(a.y, b.y, (right - a.x) / span), true)
		var floor_top := _frame.y + FLOOR_TOP
		_band(Rect2(0.0, floor_top, size.x, size.y - floor_top), 0.0, FLOOR_ALPHA, false)
		queue_redraw()

	func _band(box: Rect2, from: float, to: float, horizontal: bool) -> void:
		if box.size.x <= 0.0 or box.size.y <= 0.0:
			return
		# The pixel skin gets stepped bands instead of a smooth ramp.
		var steps := 4 if retro else 1
		for index in steps:
			var part := box
			if horizontal:
				part = Rect2(box.position.x + box.size.x * index / steps, box.position.y, box.size.x / steps, box.size.y)
			else:
				part = Rect2(box.position.x, box.position.y + box.size.y * index / steps, box.size.x, box.size.y / steps)
			var start := Color(SHADE, lerpf(from, to, (index + (0.5 if retro else 0.0)) / steps))
			var finish := Color(SHADE, lerpf(from, to, (index + (0.5 if retro else 1.0)) / steps))
			_bands.append(PackedVector2Array([part.position, Vector2(part.end.x, part.position.y), part.end,
				Vector2(part.position.x, part.end.y)]))
			if horizontal:
				_band_colors.append(PackedColorArray([start, finish, finish, start]))
			else:
				_band_colors.append(PackedColorArray([start, start, finish, finish]))

	func _draw() -> void:
		for index in _bands.size():
			draw_polygon(_bands[index], _band_colors[index])


## A heavy italic place numeral in the HUD place colours, right-aligned in its rect.
class RankNumeral extends RaceHud.HudWidget:
	var place := 0
	var pixels := 30
	var _text := ""
	var _width := 0.0
	var _gradient := Ink.gradient_material(Color.WHITE, Color.WHITE)

	func _ready() -> void:
		material = _gradient
		_apply()

	func set_place(value: int) -> void:
		place = value
		_text = str(value) if value > 0 else ""
		accessibility_name = "Place %d" % value if value > 0 else ""
		_apply()

	func _skin_changed() -> void:
		_apply()

	func _apply() -> void:
		var pair: Array = RaceHud.PLACE_COLORS[clampi(place - 1, 0, RaceHud.PLACE_COLORS.size() - 1)]
		Ink.set_gradient(_gradient, pair[0], pair[1], 3 if retro else 0)
		var display := active_font()
		_width = display.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x if display else 0.0
		queue_redraw()

	func _draw() -> void:
		var display := active_font()
		if display == null or _text.is_empty():
			return
		var baseline := roundf(size.y * 0.5 + pixels * 0.36)
		var k := pixels / 30.0
		var at := Vector2(size.x - _width - 6.0 * k, baseline)
		Ink.set_ranges(_gradient, Vector2(baseline - pixels * 0.72, baseline), Vector2(baseline - pixels * 0.72, baseline))
		var dark := Ink.stroke(maxf(2.0, roundf(3.0 * k)) if retro else 3.2 * k)
		var white := 0 if retro else Ink.stroke(1.3 * k)
		Ink.layered(self, display, at, _text, pixels, RaceHud.KEY_FILL, dark, white, Vector2(1.5, 2.0) * k)


## One results row: a slanted glass plate, gold for a local player, with a colour chip
## at its left end. The interface lays the row's labels out on top of it.
class RowPlate extends RaceHud.HudWidget:
	static var _glass: StyleBoxFlat
	static var _gold: StyleBoxFlat
	var highlighted := false
	var chip_color := Color.WHITE
	var chip_text := ""
	## Rows that are not a driver, such as time-trial laps, leave the chip out.
	var show_chip := true
	var _chip_pixels := 15
	var _chip_width := 0.0

	func _ready() -> void:
		resized.connect(_measure)
		_measure()

	## A transparent chip colour leaves the chip out.
	func configure(local: bool, color: Color, text: String) -> void:
		highlighted = local
		chip_color = color
		chip_text = text
		show_chip = color.a > 0.0
		_measure()

	## Where the chip sits; labels start to its right.
	func chip_center() -> Vector2:
		return Vector2(size.y * SLANT + 6.0 + chip_radius(), size.y * 0.5)

	func chip_radius() -> float:
		return roundf(size.y * 0.36)

	func content_left() -> float:
		if not show_chip:
			return size.y * SLANT + 16.0
		return chip_center().x + chip_radius() + 10.0

	func _skin_changed() -> void:
		_measure()

	func _measure() -> void:
		_chip_pixels = roundi(chip_radius() * (1.15 if chip_text.length() < 2 else 0.86))
		var display := active_font()
		_chip_width = display.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _chip_pixels).x if display else 0.0
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		if retro:
			var step := maxf(2.0, roundf(size.y / 14.0))
			Ink.pixel_plate(self, Rect2(box.position + Vector2(0, step), box.size), RETRO_DROP, step)
			Ink.pixel_plate(self, box, HIGHLIGHT if highlighted else RETRO_GLASS, step)
		else:
			if _glass == null:
				_glass = Styles.plate(GLASS, GLASS_RIM, GLASS_BASE)
				_gold = Styles.plate(HIGHLIGHT, HIGHLIGHT_RIM, HIGHLIGHT_BASE)
			draw_style_box(_gold if highlighted else _glass, box)
		if not show_chip:
			return
		var center := chip_center()
		var radius := chip_radius()
		if retro:
			var cell := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
			draw_rect(cell.grow(2.0), RaceHud.OUTLINE)
			draw_rect(cell.grow(0.5), Color.WHITE)
			draw_rect(cell.grow(-1.5), chip_color)
		else:
			draw_circle(center + Vector2(0.0, 1.5), radius + 2.5, Color(0, 0, 0, 0.35), true, -1.0, true)
			draw_circle(center, radius + 2.0, RaceHud.OUTLINE, true, -1.0, true)
			draw_circle(center, radius + 0.5, Color.WHITE, true, -1.0, true)
			draw_circle(center, radius - 1.5, chip_color, true, -1.0, true)
			draw_circle(center + Vector2(-0.28, -0.32) * radius, radius * 0.34, Color(1, 1, 1, 0.28), true, -1.0, true)
		var display := active_font()
		if display == null or chip_text.is_empty():
			return
		var at := Vector2(center.x - _chip_width * 0.5, center.y + _chip_pixels * 0.36)
		Ink.layered(self, display, at.round(), chip_text, _chip_pixels, Color.WHITE, Ink.stroke(2.2), 0, Vector2(1.0, 1.0))


## The slanted plate behind a results title: dark glass with a gold edge, or the red
## Grand Prix plate with a checkered flag pattern fading in from its right end.
class HeaderPlate extends RaceHud.HudWidget:
	enum Kind { RACE, CUP }
	static var _race: StyleBoxFlat
	static var _cup: StyleBoxFlat
	var kind := Kind.RACE:
		set(value):
			kind = value
			_shape()
	var _checks: Array[PackedVector2Array] = []
	var _check_colors: PackedColorArray = PackedColorArray()

	func _ready() -> void:
		resized.connect(_shape)
		_shape()

	func _skin_changed() -> void:
		_shape()

	func _shape() -> void:
		_checks.clear()
		_check_colors.clear()
		if kind == Kind.CUP and size.y > 0.0:
			var cell := roundf(size.y / 5.0)
			var rows := int(size.y / cell)
			var columns := int(size.x * 0.48 / cell)
			var right := size.x - size.y * SLANT - 10.0
			for row in rows:
				var top := row * cell
				for column in columns:
					if (row + column) % 2 == 1:
						continue
					var x := right - (column + 1) * cell
					# Lean each square with the plate so the pattern follows the slant.
					var lean_top := (size.y - top) * SLANT
					var lean_bottom := (size.y - top - cell) * SLANT
					_checks.append(PackedVector2Array([
						Vector2(x + lean_top, top), Vector2(x + cell + lean_top, top),
						Vector2(x + cell + lean_bottom, top + cell), Vector2(x + lean_bottom, top + cell)]))
					_check_colors.append(Color(1, 1, 1, 0.16 * (1.0 - float(column) / columns)))
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		if retro:
			var step := maxf(2.0, roundf(size.y / 14.0))
			Ink.pixel_plate(self, Rect2(box.position + Vector2(0, step), box.size), RETRO_DROP, step)
			Ink.pixel_plate(self, box, RETRO_CUP if kind == Kind.CUP else RETRO_GLASS, step)
		else:
			if _race == null:
				_race = Styles.plate(Color(0.05, 0.06, 0.1, 0.86), HIGHLIGHT, Color(0, 0, 0, 0.45), 10)
				_cup = Styles.plate(CUP_RED, CUP_RIM, CUP_BASE, 10)
			draw_style_box(_cup if kind == Kind.CUP else _race, box)
		for index in _checks.size():
			draw_colored_polygon(_checks[index], _check_colors[index])


## A gold cup for the Grand Prix champion, drawn from polygons with a few twinkles.
class Trophy extends RaceHud.HudWidget:
	const DESIGN := Vector2(100, 124)
	const PLINTH := Color("#5b3a12")
	const RIM_SHADOW := Color("#9a5f08")
	const STAR := Color("#fffbe6")
	const TWINKLES := [Vector2(14, 6), Vector2(92, 52), Vector2(28, 86)]
	var _bowl := PackedVector2Array()
	var _bowl_colors := PackedColorArray()
	var _outlines: Array[PackedVector2Array] = []
	var _handles: Array[PackedVector2Array] = []
	var _stem := PackedVector2Array()
	var _base := PackedVector2Array()
	var _plinth := PackedVector2Array()
	var _star := PackedVector2Array()
	var _star_outline := PackedVector2Array()
	var _glint := PackedVector2Array()
	var _twinkle := PackedVector2Array()
	var _twinkle_spots := PackedVector2Array()
	var _rim := Rect2()
	var _scale := 1.0
	var _origin := Vector2.ZERO
	var _time := 0.0

	func _ready() -> void:
		resized.connect(_shape)
		_shape()

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _point(design: Vector2) -> Vector2:
		return _origin + design * _scale

	func _shape() -> void:
		_scale = minf(size.x / DESIGN.x, size.y / DESIGN.y)
		_origin = (size - DESIGN * _scale) * 0.5
		_bowl.clear()
		_bowl_colors.clear()
		var left_side := PackedVector2Array()
		var right_side := PackedVector2Array()
		for index in 13:
			var t := index / 12.0
			var half := 6.0 + 29.0 * pow(cos(t * PI * 0.5), 0.75)
			var y := 14.0 + 56.0 * t
			left_side.append(Vector2(50.0 - half, y))
			right_side.append(Vector2(50.0 + half, y))
		right_side.reverse()
		for design in left_side + right_side:
			_bowl.append(_point(design))
			var light := clampf((design.x - 15.0) / 70.0, 0.0, 1.0)
			_bowl_colors.append(GOLD_LIGHT.lerp(GOLD, smoothstep(0.0, 0.45, light)).lerp(GOLD_DARK,
				smoothstep(0.55, 1.0, light)))
		# Handles start inside the bowl so the bowl covers their ends.
		_handles = [
			_arc(Vector2(17, 31), Vector2(12, 14), deg_to_rad(60.0), deg_to_rad(300.0)),
			_arc(Vector2(83, 31), Vector2(12, 14), deg_to_rad(120.0), deg_to_rad(-120.0)),
		]
		_stem = _poly([Vector2(45, 69), Vector2(55, 69), Vector2(53, 88), Vector2(47, 88)])
		_base = _poly([Vector2(36, 88), Vector2(64, 88), Vector2(71, 102), Vector2(29, 102)])
		_plinth = _poly([Vector2(24, 102), Vector2(76, 102), Vector2(76, 116), Vector2(24, 116)])
		_outlines.clear()
		for shape in [_plinth, _base, _stem, _bowl]:
			var closed: PackedVector2Array = shape.duplicate()
			closed.append(shape[0])
			_outlines.append(closed)
		_star = PackedVector2Array()
		for corner in Ink.star(Vector2(50, 38), 12.0, 5.0):
			_star.append(_point(corner))
		_star_outline = _star.duplicate()
		_star_outline.append(_star[0])
		_glint = _poly([Vector2(24, 18), Vector2(31, 18), Vector2(40, 58), Vector2(35, 60)])
		_twinkle = Ink.star(Vector2.ZERO, 1.0, 0.28)
		_twinkle_spots = PackedVector2Array()
		for spot: Vector2 in TWINKLES:
			_twinkle_spots.append(_point(spot))
		_rim = Rect2(_point(Vector2(15, 10)), Vector2(70, 8) * _scale)
		queue_redraw()

	func _arc(center: Vector2, radius: Vector2, from: float, to: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for index in 13:
			var angle := lerpf(from, to, index / 12.0)
			points.append(_point(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y)))
		return points

	func _poly(design: Array) -> PackedVector2Array:
		var points := PackedVector2Array()
		for corner: Vector2 in design:
			points.append(_point(corner))
		return points

	func _draw() -> void:
		if _bowl.is_empty() or _handles.size() < 2:
			return
		var ink := 3.2 * _scale
		var handle := 6.5 * _scale
		draw_polyline(_handles[0], GOLD_INK, handle + ink, true)
		draw_polyline(_handles[1], GOLD_INK, handle + ink, true)
		draw_polyline(_handles[0], GOLD, handle, true)
		draw_polyline(_handles[1], GOLD_DARK, handle, true)
		for outline in _outlines:
			draw_polyline(outline, GOLD_INK, ink, true)
		draw_colored_polygon(_plinth, PLINTH)
		draw_colored_polygon(_base, GOLD_DARK)
		draw_colored_polygon(_stem, GOLD)
		draw_polygon(_bowl, _bowl_colors)
		draw_set_transform(_rim.get_center(), 0.0, Vector2(1.0, _rim.size.y / _rim.size.x))
		draw_circle(Vector2.ZERO, _rim.size.x * 0.5 + ink * 0.5, GOLD_INK, true, -1.0, true)
		draw_circle(Vector2.ZERO, _rim.size.x * 0.5 - ink * 0.4, GOLD_LIGHT, true, -1.0, true)
		draw_circle(Vector2.ZERO, _rim.size.x * 0.5 - ink * 1.6, RIM_SHADOW, true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		if not retro:
			draw_colored_polygon(_glint, Color(1, 1, 1, 0.45))
		draw_colored_polygon(_star, STAR)
		draw_polyline(_star_outline, GOLD_DARK, 1.4 * _scale, true)
		# Twinkles take turns flaring around the cup.
		for index in _twinkle_spots.size():
			var phase := fmod(_time * 0.7 + index / 3.0, 1.0)
			var glow := sin(phase * PI)
			draw_set_transform(_twinkle_spots[index], phase * 0.8, Vector2.ONE * (3.0 + 7.0 * glow) * _scale)
			draw_colored_polygon(_twinkle, Color(1, 1, 0.92, glow))
		draw_set_transform(Vector2.ZERO)


## A key cap or controller button in the menu kit's guide bar style, naming the control
## that works a button. "Left" and "Right" draw arrow keys, or a D-pad with that arm lit
## on a controller, and an optional chevron before or after the glyph points the way the
## button moves. It sizes itself, so a container can lay it out beside a label.
class KeyGlyph extends RaceHud.HudWidget:
	const CAP := Color("#f3f4f9")
	const CAP_EDGE := Color("#8f97b0")
	const FACE := Color(0.06, 0.06, 0.08)
	const RETRO_EDGE := Color("#8d8a78")
	## The guide bar draws its glyphs 26 pixels tall; other heights scale from it.
	const DESIGN_HEIGHT := 26.0
	## Height of the key cap or button in pixels.
	var cap_height := DESIGN_HEIGHT:
		set(value):
			cap_height = value
			_measure()
	## -1 adds a chevron pointing left before the glyph, 1 one pointing right after it.
	var chevron := 0:
		set(value):
			chevron = value
			_measure()
	var key := ""
	var pad := false
	var _glyph_width := 0.0
	var _chevron_width := 0.0

	## Shows a key name such as "U", "Enter" or "Left", or with use_pad a controller
	## button such as "X", "SQUARE" or a D-pad direction.
	func set_key(value: String, use_pad: bool) -> void:
		if value == key and use_pad == pad:
			return
		key = value
		pad = use_pad
		accessibility_name = value
		_measure()

	func _skin_changed() -> void:
		_measure()

	func _face() -> Font:
		return MenuKit.Pen.pixel_font() if retro else MenuKit.Pen.font(900)

	## -1 or 1 for the arrow keys and D-pad directions, otherwise 0.
	func _direction() -> int:
		match key:
			"Left", "←":
				return -1
			"Right", "→":
				return 1
		return 0

	## Controller buttons with a single mark are round; longer names get a pill.
	func _round_button() -> bool:
		return key.length() <= 1 or key == "SQUARE"

	func _measure() -> void:
		var s := cap_height / DESIGN_HEIGHT
		if key.is_empty():
			_glyph_width = 0.0
		elif _direction() != 0:
			_glyph_width = (28.0 if pad else 26.0) * s
		elif pad and _round_button():
			_glyph_width = 28.0 * s
		else:
			_glyph_width = maxf(26.0, MenuKit.Pen.text_width(_face(), key, 13 if pad else 14) + 18.0) * s
		_chevron_width = 12.0 * s if chevron != 0 else 0.0
		custom_minimum_size = Vector2(ceilf(_glyph_width + _chevron_width), ceilf(cap_height + 3.0 * s))
		queue_redraw()

	func _draw() -> void:
		if key.is_empty():
			return
		var s := cap_height / DESIGN_HEIGHT
		var total := _glyph_width + _chevron_width
		var left := roundf((size.x - total) * 0.5)
		# Centre the cap and its drop edge together.
		var middle := roundf(size.y * 0.5 - 1.5 * s)
		if chevron != 0:
			_draw_chevron(Vector2(left + 1.5 * s if chevron < 0 else left + total - 1.5 * s, middle), s)
		var box := Rect2(left + (_chevron_width if chevron < 0 else 0.0), middle - cap_height * 0.5, _glyph_width,
			cap_height)
		if pad:
			_draw_button(box, s)
		else:
			_draw_cap(box, s)

	func _draw_chevron(tip: Vector2, s: float) -> void:
		var back := -chevron * 6.0 * s
		var points := PackedVector2Array([tip + Vector2(back, -6.0 * s), tip, tip + Vector2(back, 6.0 * s)])
		var width := maxf(2.0, roundf(2.6 * s)) if retro else 2.6 * s
		draw_set_transform(Vector2(0.0, maxf(1.0, roundf(1.5 * s))))
		draw_polyline(points, Color(RaceHud.OUTLINE, 0.6), width, not retro)
		draw_set_transform(Vector2.ZERO)
		draw_polyline(points, Color.WHITE, width, not retro)

	func _draw_cap(box: Rect2, s: float) -> void:
		if retro:
			var edge := roundf(4.0 * s)
			draw_rect(box, MenuKit.RETRO_PAPER)
			draw_rect(Rect2(box.position.x, box.end.y - edge, box.size.x, edge), RETRO_EDGE)
		else:
			MenuKit.Pen.fill(self, Rect2(box.position + Vector2(0.0, 3.0 * s), box.size), 6.0 * s, CAP_EDGE)
			MenuKit.Pen.fill(self, box, 6.0 * s, CAP)
		var direction := _direction()
		if direction != 0:
			_draw_arrow(box.get_center(), direction, 5.0 * s, MenuKit.INK)
			return
		MenuKit.Pen.label(self, _face(), key, box, roundi(14 * s), MenuKit.INK, 0.0)

	func _draw_button(box: Rect2, s: float) -> void:
		var center := box.get_center()
		var direction := _direction()
		if direction != 0:
			_draw_dpad(center, direction, s)
			return
		if retro:
			draw_rect(Rect2(box.position.x, center.y - 12.0 * s, box.size.x, 24.0 * s), MenuKit.YELLOW)
			draw_rect(Rect2(box.position.x + 3.0 * s, center.y - 9.0 * s, box.size.x - 6.0 * s, 18.0 * s),
				MenuKit.RETRO_INK)
		elif _round_button():
			draw_circle(center, 13.5 * s, FACE, true, -1.0, true)
			draw_arc(center, 12.0 * s, 0.0, TAU, 40, MenuKit.YELLOW, 2.5 * s, true)
		else:
			MenuKit.Pen.fill(self, box, 13.0 * s, FACE)
			MenuKit.Pen.stroke(self, box.grow(-1.25 * s), 11.75 * s, MenuKit.YELLOW, 2.5 * s)
		if key == "SQUARE":
			# The PlayStation face button carries a square, not a letter.
			var half := roundf(4.5 * s)
			draw_rect(Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0), MenuKit.YELLOW, false,
				maxf(1.5, 2.0 * s), not retro)
			return
		MenuKit.Pen.label(self, _face(), key, box, roundi((17 if key.length() <= 1 else 13) * s), MenuKit.YELLOW, 0.0)

	## A solid arrow centred on center, pointing left for -1 and right for 1.
	func _draw_arrow(center: Vector2, direction: int, half: float, color: Color) -> void:
		var tip := center + Vector2(direction * half * 1.1, 0.0)
		var back := -direction * half
		var points := PackedVector2Array([tip, tip + Vector2(back * 1.2, -half), tip + Vector2(back * 1.2, -half * 0.45),
			tip + Vector2(back * 2.2, -half * 0.45), tip + Vector2(back * 2.2, half * 0.45),
			tip + Vector2(back * 1.2, half * 0.45), tip + Vector2(back * 1.2, half)])
		draw_colored_polygon(points, color)
		if not retro:
			points.append(points[0])
			draw_polyline(points, color, 1.0, true)

	## A D-pad with the arm for direction lit.
	func _draw_dpad(center: Vector2, direction: int, s: float) -> void:
		var arm := roundf(4.5 * s)
		var reach := roundf(12.5 * s)
		var cross := PackedVector2Array([Vector2(-arm, -reach), Vector2(arm, -reach), Vector2(arm, -arm),
			Vector2(reach, -arm), Vector2(reach, arm), Vector2(arm, arm), Vector2(arm, reach), Vector2(-arm, reach),
			Vector2(-arm, arm), Vector2(-reach, arm), Vector2(-reach, -arm), Vector2(-arm, -arm)])
		var lit := Rect2(Vector2(-reach if direction < 0 else arm, -arm), Vector2(reach - arm, arm * 2.0))
		draw_set_transform(center + Vector2(0.0, maxf(1.0, roundf(2.0 * s))))
		draw_colored_polygon(cross, RETRO_DROP if retro else Color(0.0, 0.0, 0.0, 0.35))
		draw_set_transform(center)
		draw_colored_polygon(cross, MenuKit.RETRO_INK if retro else FACE)
		draw_rect(lit, MenuKit.YELLOW)
		var outline := cross.duplicate()
		outline.append(cross[0])
		draw_polyline(outline, MenuKit.YELLOW, maxf(1.0, roundf(2.0 * s)) if retro else 2.0 * s, not retro)
		draw_set_transform(Vector2.ZERO)


## A small pictogram on the spectator card: an eye beside the driver being followed, or
## a chequered flag beside your own finish time. It draws to fit its rect.
class CardIcon extends RaceHud.HudWidget:
	enum Kind { EYE, FLAG }
	var kind := Kind.EYE:
		set(value):
			kind = value
			queue_redraw()
	## The colour of the eye's iris.
	var tint := Color.WHITE:
		set(value):
			tint = value
			queue_redraw()

	func _draw() -> void:
		var s := minf(size.x, size.y) * 0.5
		if s < 2.0:
			return
		var center := (size * 0.5).round()
		var drop := Vector2(0.0, maxf(1.0, roundf(s * 0.12)))
		if kind == Kind.EYE:
			_draw_eye(center, s, drop)
		else:
			_draw_flag(center, s, drop)

	func _draw_eye(center: Vector2, s: float, drop: Vector2) -> void:
		var lens := PackedVector2Array()
		for index in 17:
			var t := index / 16.0
			lens.append(center + Vector2(lerpf(-1.0, 1.0, t), -0.62 * sin(PI * t)) * s * 0.92)
		for index in range(15, 0, -1):
			var t := index / 16.0
			lens.append(center + Vector2(lerpf(-1.0, 1.0, t), 0.62 * sin(PI * t)) * s * 0.92)
		draw_set_transform(drop)
		draw_colored_polygon(lens, Color(0.0, 0.0, 0.0, 0.35))
		draw_set_transform(Vector2.ZERO)
		draw_colored_polygon(lens, Color.WHITE)
		var iris := s * 0.4
		draw_circle(center, iris, tint, true, -1.0, not retro)
		draw_circle(center, iris * 0.48, RaceHud.OUTLINE, true, -1.0, not retro)
		draw_circle(center + Vector2(-0.3, -0.34) * iris, iris * 0.26, Color.WHITE, true, -1.0, not retro)
		lens.append(lens[0])
		draw_polyline(lens, RaceHud.OUTLINE, maxf(1.5, s * 0.16), not retro)

	func _draw_flag(center: Vector2, s: float, drop: Vector2) -> void:
		var cloth := Rect2((center + Vector2(-0.56, -0.86) * s).round(), (Vector2(1.48, 0.96) * s).round())
		var cell := cloth.size / Vector2(4.0, 3.0)
		var ink := maxf(1.5, roundf(s * 0.14))
		var pole_top := center + Vector2(-0.72, -0.9) * s
		var pole_foot := center + Vector2(-0.72, 0.94) * s
		var pole := maxf(2.0, s * 0.16)
		var shadow := Color(0.0, 0.0, 0.0, 0.35)
		draw_set_transform(drop)
		draw_rect(cloth.grow(ink), shadow)
		draw_line(pole_top, pole_foot, shadow, pole + ink * 2.0, not retro)
		draw_set_transform(Vector2.ZERO)
		draw_line(pole_top, pole_foot, RaceHud.OUTLINE, pole + ink * 2.0, not retro)
		draw_line(pole_top, pole_foot, Color.WHITE, pole, not retro)
		draw_rect(cloth.grow(ink), RaceHud.OUTLINE)
		for row in 3:
			for column in 4:
				if (row + column) % 2 == 0:
					draw_rect(Rect2(cloth.position + cell * Vector2(column, row), cell), Color.WHITE)
		draw_rect(cloth, Color(1.0, 1.0, 1.0, 0.85), false, maxf(1.0, roundf(s * 0.08)), not retro)
