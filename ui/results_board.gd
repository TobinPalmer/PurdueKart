extends RefCounted
## Results screen pieces drawn in the race HUD's language: a translucent shade over
## the stopped race, rank numerals in the place colours, glass result rows with a
## colour chip, slanted header plates (red and checkered for Grand Prix standings)
## and a gold trophy for the champion. The interface keeps all text in ordinary
## Label nodes laid over these pieces, so checks and screen readers still find it.
## The spectator cue is the exception: like the guide bar it sits in, it draws its
## own text and keeps it in properties for checks.

const RaceHud := preload("res://ui/race_hud.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
const DriverPortraits := preload("res://ui/driver_portraits.gd")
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
## The gold of a new Time Trial record's tag, as on the HUD's New Record note.
const RECORD := Color("#ffd23a")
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

	## The rounded pill behind small tags such as RECORD and +15, with round ends at its
	## 24 px height.
	static func pill(fill: Color, edge: Color) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.border_color = edge
		style.set_border_width_all(1)
		style.border_width_bottom = 2
		style.set_corner_radius_all(12)
		style.corner_detail = 6
		style.content_margin_left = 10.0
		style.content_margin_right = 10.0
		style.content_margin_top = 0.0
		style.content_margin_bottom = 1.0
		style.anti_aliasing = true
		return style


## A glint that sweeps across its parent tag from left to right, SWEEP seconds long,
## first after delay and then every PERIOD seconds. Placed as the tag's first child, it
## draws over the tag's fill but under its lettering, and stays inside its round ends.
class Shine extends Control:
	const SWEEP := 0.4
	const PERIOD := 3.0
	## The glint's width across, and how far its top leans right of its foot.
	const WIDTH := 12.0
	const LEAN := 10.0
	const COLOR := Color(1.0, 1.0, 1.0, 0.7)
	const CAP_STEPS := 8
	## Seconds before the first sweep.
	var delay := 0.0
	var _time := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var was := progress() >= 0.0
		_time += delta
		if was or progress() >= 0.0:
			queue_redraw()

	## How far through a sweep the glint is, 0 to 1, or -1 between sweeps.
	func progress() -> float:
		var t := _time - delay
		if t < 0.0:
			return -1.0
		t = fmod(t, PERIOD)
		return t / SWEEP if t < SWEEP else -1.0

	## The glint's outline in this node's coordinates, cut to the tag, or none between sweeps.
	func glint() -> Array[PackedVector2Array]:
		var pieces: Array[PackedVector2Array] = []
		var u := progress()
		var tag := get_parent() as Control
		if u < 0.0 or tag == null:
			return pieces
		# The tag's margins inset this node, so the tag's own box starts at -position.
		var box := Rect2(-position, tag.size)
		var x := lerpf(box.position.x - WIDTH - LEAN, box.end.x, Ink.ease_in_out(u))
		var band := PackedVector2Array([Vector2(x + LEAN, box.position.y), Vector2(x + LEAN + WIDTH, box.position.y),
			Vector2(x + WIDTH, box.end.y), Vector2(x, box.end.y)])
		pieces.assign(Geometry2D.intersect_polygons(band, capsule(box.grow(-1.0))))
		return pieces

	func _draw() -> void:
		for piece in glint():
			draw_colored_polygon(piece, COLOR)

	## A box with round ends as tall as it is, the shape of a tag.
	static func capsule(box: Rect2) -> PackedVector2Array:
		var radius := box.size.y * 0.5
		var left := box.position + Vector2(radius, radius)
		var right := Vector2(box.end.x - radius, box.position.y + radius)
		var points := PackedVector2Array()
		for index in CAP_STEPS + 1:
			points.append(left + Vector2.from_angle(PI * 0.5 + PI * index / CAP_STEPS) * radius)
		for index in CAP_STEPS + 1:
			points.append(right + Vector2.from_angle(-PI * 0.5 + PI * index / CAP_STEPS) * radius)
		return points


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
		var display := face_for(_text, pixels)
		_width = display.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x if display else 0.0
		queue_redraw()

	func _draw() -> void:
		var display := face_for(_text, pixels)
		if display == null or _text.is_empty():
			return
		var baseline := roundf(size.y * 0.5 + pixels * 0.36)
		var k := pixels / 30.0
		var at := Vector2(size.x - _width - 6.0 * k, baseline)
		Ink.set_ranges(_gradient, Vector2(baseline - pixels * 0.72, baseline), Vector2(baseline - pixels * 0.72, baseline))
		var dark := Ink.stroke(maxf(2.0, roundf(3.0 * k)) if retro else 3.2 * k)
		var white := 0 if retro else Ink.stroke(1.3 * k)
		Ink.layered(self, display, at, _text, pixels, RaceHud.KEY_FILL, dark, white, Vector2(1.5, 2.0) * k)


## One results row: a slanted glass plate, gold for a local player, with the driver's
## portrait at its left end, or a colour chip with their initial for a driver without one.
## The interface lays the row's labels out on top of it.
class RowPlate extends RaceHud.HudWidget:
	## The chip's lettering never drops below this, so "P1" and "P2" stay readable on a
	## 34 px row.
	const CHIP_TEXT_MIN := 14
	## The portrait is this much taller than the row and stands on its lower edge, so the
	## head rises over the top edge as MK8D's character icons do, short of the row above.
	const PORTRAIT_SCALE := 1.12
	const PORTRAIT_RIM := 1.5
	static var _glass: StyleBoxFlat
	static var _gold: StyleBoxFlat
	var highlighted := false
	var chip_color := Color.WHITE
	## The chip's lettering; with a portrait, a tag such as "P1" on the portrait instead.
	var chip_text := ""
	## Rows that are not a driver, such as time-trial laps, leave the chip out.
	var show_chip := true
	var portrait := DriverPortraits.Portrait.new()
	var _chip_pixels := 15
	var _chip_width := 0.0

	func _init() -> void:
		super()
		portrait.name = "Portrait"
		portrait.rim = PORTRAIT_RIM
		add_child(portrait)

	func _ready() -> void:
		resized.connect(_measure)
		_measure()

	## Shows [param driver]'s portrait, or a chip in [param color] lettered [param text] for
	## a driver without one. A transparent colour leaves the chip out.
	func configure(local: bool, color: Color, text: String, driver := -1) -> void:
		highlighted = local
		chip_color = color
		chip_text = text
		portrait.show_driver(driver)
		show_chip = color.a > 0.0 or has_portrait()
		_measure()

	## Whether the row shows its driver's portrait in place of the chip.
	func has_portrait() -> bool:
		return portrait.texture != null

	## The square the portrait fills, standing on the row's lower edge.
	func portrait_box() -> Rect2:
		var side := roundf(size.y * PORTRAIT_SCALE)
		return Rect2(roundf(size.y * SLANT) + 2.0, size.y + 1.0 - side, side, side)

	## Where the chip sits; labels start to its right.
	func chip_center() -> Vector2:
		return Vector2(size.y * SLANT + 6.0 + chip_radius(), size.y * 0.5)

	func chip_radius() -> float:
		return roundf(size.y * 0.36)

	func content_left() -> float:
		if not show_chip:
			return size.y * SLANT + 16.0
		if has_portrait():
			return portrait_box().end.x + 8.0
		return chip_center().x + chip_radius() + 10.0

	func _skin_changed() -> void:
		_measure()

	func _measure() -> void:
		_chip_pixels = maxi(CHIP_TEXT_MIN, roundi(chip_radius() * (1.15 if chip_text.length() < 2 else 0.86)))
		var display := face_for(chip_text, _chip_pixels)
		_chip_width = display.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _chip_pixels).x if display else 0.0
		var box := portrait_box()
		portrait.position = box.position
		portrait.size = box.size
		portrait.set_retro(retro)
		portrait.set_tag(chip_text if has_portrait() else "", chip_color, display, _chip_pixels)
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
		if not show_chip or has_portrait():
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
		var display := face_for(chip_text, _chip_pixels)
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


## The left end of the guide bar a finished Grand Prix driver watches the rest of the
## round over: the keys that switch to the previous or next driver, then the driver being
## followed, with their portrait, on a slanted plate like the bar's own. It sits inside a
## MenuKit.BottomBar and moves the bar's left inset to the end of its plate, so the bar's
## checkers start after it. A controller shows the D-pad instead of the keys. Clicking a
## key switches drivers.
class SpectatorCue extends RaceHud.HudWidget:
	signal cycle_requested(direction: int)
	const PLATE_TOP := 6.0
	const PLATE_HEIGHT := MenuKit.BAR_HEIGHT - 12.0
	const PLATE_SLANT := 16.0
	## The driver's name, the size of the bar's own labels and above the HUD's 18 pixel floor.
	const TEXT_PIXELS := 21
	const KEY_PIXELS := 18
	## A key named in full, such as "Tab", which needs a smaller letter to fit its cap.
	const KEY_NAME_PIXELS := 14
	const KEY_HEIGHT := 26.0
	const KEY_GAP := 6.0
	const DPAD_WIDTH := 28.0
	## The portrait sits inside the plate, left of the name.
	const PORTRAIT_SIDE := 32.0
	## Longest name, in pixels, before the label shrinks to fit.
	const MAX_TEXT_WIDTH := 420.0
	const CAP := Color("#f3f4f9")
	const CAP_EDGE := Color("#8f97b0")
	const FACE := Color(0.06, 0.06, 0.08)
	const RETRO_EDGE := Color("#8d8a78")
	const RETRO_RIM := Color("#406988")
	## The driver being followed, such as "Ellis" or "P2 · Juniper".
	var text := ""
	## The keys for the previous and next driver, such as "A" and "D" or "Left" and "Right".
	var keys := PackedStringArray()
	## Shows the D-pad instead of the keys.
	var pad := false
	## Distance from the bar's left edge to the safe area, in bar pixels.
	var inset := 0.0
	## The followed driver's portrait, between the keys and the name. It stays hidden for a
	## driver without one.
	var portrait := DriverPortraits.Portrait.new()
	var _keys: Array[Rect2] = [Rect2(), Rect2()]
	var _plate := PackedVector2Array()
	var _outline := PackedVector2Array()
	var _cross := PackedVector2Array()
	var _cross_outline := PackedVector2Array()
	var _label_box := Rect2()
	var _end := 0.0

	func _init() -> void:
		super()
		portrait.name = "Portrait"
		portrait.rim = 1.5
		portrait.hide()
		add_child(portrait)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_measure()

	## Shows driver beside the keys for cycle_keys, or the D-pad with use_pad, and the
	## portrait of character, a driver id. Returns false when nothing changed, so the HUD can
	## call it every frame.
	func configure(driver: String, cycle_keys: PackedStringArray, use_pad: bool, character := -1) -> bool:
		if driver == text and cycle_keys == keys and use_pad == pad and character == portrait.driver:
			return false
		text = driver
		keys = cycle_keys
		pad = use_pad
		accessibility_name = driver
		portrait.visible = portrait.show_driver(character)
		_measure()
		return true

	## Lines the keys up with the safe area, safe_inset pixels in from the bar's left edge.
	func fit_to(safe_inset: float) -> void:
		inset = safe_inset
		_measure()

	## Where the plate's lower edge ends, in bar pixels.
	func plate_end() -> float:
		return _end

	func _skin_changed() -> void:
		_measure()

	## The font for text at pixels: Pixelify in the retro skin from PIXEL_FONT_MIN up, else
	## Nunito 900, since smaller Pixelify closes its C up ("CPU" read "OPU" at 21 px).
	func _face(pixels: int) -> Font:
		return MenuKit.Pen.pixel_font() if retro and pixels >= PIXEL_FONT_MIN else MenuKit.Pen.font(900)

	## The letter size on key's cap.
	func _key_pixels(key: String) -> int:
		return KEY_PIXELS if key.length() <= 1 else KEY_NAME_PIXELS

	func _key_width(key: String) -> float:
		if key.length() <= 1 or key == "Left" or key == "Right":
			return KEY_HEIGHT
		return maxf(KEY_HEIGHT, MenuKit.Pen.text_width(_face(_key_pixels(key)), key, _key_pixels(key)) + 18.0)

	func _measure() -> void:
		var x := inset + 18.0
		var top := PLATE_TOP + (PLATE_HEIGHT - KEY_HEIGHT) * 0.5
		if pad:
			_keys[0] = Rect2(x, top, DPAD_WIDTH * 0.5, KEY_HEIGHT)
			_keys[1] = Rect2(x + DPAD_WIDTH * 0.5, top, DPAD_WIDTH * 0.5, KEY_HEIGHT)
			x += DPAD_WIDTH
		else:
			for index in 2:
				var width := _key_width(keys[index] if index < keys.size() else "")
				_keys[index] = Rect2(x, top, width, KEY_HEIGHT)
				x += width + (KEY_GAP if index == 0 else 0.0)
		x += 12.0
		if portrait.visible:
			portrait.position = Vector2(x, PLATE_TOP + (PLATE_HEIGHT - PORTRAIT_SIDE) * 0.5)
			portrait.size = Vector2.ONE * PORTRAIT_SIDE
			portrait.set_retro(retro)
			x += PORTRAIT_SIDE + 6.0
		var width := minf(MenuKit.Pen.text_width(_face(TEXT_PIXELS), text, TEXT_PIXELS), MAX_TEXT_WIDTH)
		_label_box = Rect2(x, PLATE_TOP, width + 2.0, PLATE_HEIGHT)
		_end = roundf(x + width + 22.0)
		_plate = PackedVector2Array([Vector2(-4.0, PLATE_TOP), Vector2(_end + PLATE_SLANT, PLATE_TOP),
			Vector2(_end, PLATE_TOP + PLATE_HEIGHT), Vector2(-4.0, PLATE_TOP + PLATE_HEIGHT)])
		_outline = _plate.duplicate()
		_outline.append(_plate[0])
		if _cross.is_empty():
			var arm := 4.5
			var reach := 12.5
			_cross = PackedVector2Array([Vector2(-arm, -reach), Vector2(arm, -reach), Vector2(arm, -arm),
				Vector2(reach, -arm), Vector2(reach, arm), Vector2(arm, arm), Vector2(arm, reach),
				Vector2(-arm, reach), Vector2(-arm, arm), Vector2(-reach, arm), Vector2(-reach, -arm),
				Vector2(-arm, -arm)])
			_cross_outline = _cross.duplicate()
			_cross_outline.append(_cross[0])
		size = Vector2(ceilf(_end + PLATE_SLANT), MenuKit.BAR_HEIGHT)
		# The bar starts its checkers after the plate, as it does after its own Back plate.
		var bar := get_parent() as MenuKit.BottomBar
		if bar != null and bar.inset_left != _end:
			bar.inset_left = _end
			bar.queue_redraw()
		queue_redraw()

	func _draw() -> void:
		if _plate.is_empty():
			return
		draw_colored_polygon(_plate, MenuKit.RETRO_INK if retro else MenuKit.PLATE)
		draw_polyline(_outline, RETRO_RIM if retro else Color(1.0, 1.0, 1.0, 0.26), 2.0, not retro)
		if pad:
			_draw_dpad(Vector2(_keys[0].end.x, _keys[0].get_center().y))
		else:
			for index in 2:
				_draw_key(_keys[index], keys[index] if index < keys.size() else "")
		MenuKit.Pen.label(self, _face(TEXT_PIXELS), text, _label_box, TEXT_PIXELS, Color.WHITE, 0.0, 0.0)

	## A key cap in the guide bar's style; the arrow keys carry arrows instead of names.
	func _draw_key(box: Rect2, key: String) -> void:
		if retro:
			draw_rect(box, MenuKit.RETRO_PAPER)
			draw_rect(Rect2(box.position.x, box.end.y - 4.0, box.size.x, 4.0), RETRO_EDGE)
		else:
			MenuKit.Pen.fill(self, Rect2(box.position + Vector2(0.0, 3.0), box.size), 6.0, CAP_EDGE)
			MenuKit.Pen.fill(self, box, 6.0, CAP)
		if key == "Left" or key == "Right":
			_draw_arrow(box.get_center(), -1 if key == "Left" else 1, 5.0)
		else:
			MenuKit.Pen.label(self, _face(_key_pixels(key)), key, box, _key_pixels(key), MenuKit.INK, 0.0)

	## A solid arrow centred on center, pointing left for -1 and right for 1.
	func _draw_arrow(center: Vector2, direction: int, half: float) -> void:
		var tip := center + Vector2(direction * half * 1.1, 0.0)
		var back := -direction * half
		var points := PackedVector2Array([tip, tip + Vector2(back * 1.2, -half), tip + Vector2(back * 1.2, -half * 0.45),
			tip + Vector2(back * 2.2, -half * 0.45), tip + Vector2(back * 2.2, half * 0.45),
			tip + Vector2(back * 1.2, half * 0.45), tip + Vector2(back * 1.2, half)])
		draw_colored_polygon(points, MenuKit.INK)
		if not retro:
			points.append(points[0])
			draw_polyline(points, MenuKit.INK, 1.0, true)

	## A D-pad with both side arms lit, for switching drivers either way.
	func _draw_dpad(center: Vector2) -> void:
		draw_set_transform(center + Vector2(0.0, 2.0))
		draw_colored_polygon(_cross, RETRO_DROP if retro else Color(0.0, 0.0, 0.0, 0.35))
		draw_set_transform(center)
		draw_colored_polygon(_cross, MenuKit.RETRO_INK if retro else FACE)
		draw_rect(Rect2(-12.5, -4.5, 8.0, 9.0), MenuKit.YELLOW)
		draw_rect(Rect2(4.5, -4.5, 8.0, 9.0), MenuKit.YELLOW)
		draw_polyline(_cross_outline, MenuKit.YELLOW, 2.0, not retro)
		draw_set_transform(Vector2.ZERO)

	func _has_point(point: Vector2) -> bool:
		return _keys[0].grow(3.0).has_point(point) or _keys[1].grow(3.0).has_point(point)

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		var middle := (_keys[0].end.x + _keys[1].position.x) * 0.5
		cycle_requested.emit(-1 if click.position.x < middle else 1)
