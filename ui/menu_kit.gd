extends RefCounted
## The front-end menu kit: a scrolling emblem backdrop, glass panels, big rounded tiles, a yellow
## corner-bracket focus cursor, a bottom guide bar and the page motion. Every shape is drawn in
## code; the kit uses no outside artwork.

const RaceHud := preload("res://ui/race_hud.gd")
const BACKDROP_SHADER := preload("res://ui/menu_backdrop.gdshader")
const NUNITO := preload("res://ui/fonts/Nunito.ttf")
const NUNITO_ITALIC := preload("res://ui/fonts/Nunito-Italic.ttf")
const PIXEL_FONT := preload("res://ui/fonts/CampusPixel.ttf")
const SYMBOLS := preload("res://ui/fonts/NotoSansSymbols2-UI.ttf")

const YELLOW := Color("#ffe000")
const YELLOW_DEEP := Color("#e09a00")
const INK := Color("#1b1b2a")
const SHADOW := Color(0.02, 0.03, 0.16, 0.34)
const GLASS := Color(1.0, 1.0, 1.0, 0.18)
const FRAME := Color(30.0 / 255.0, 30.0 / 255.0, 40.0 / 255.0, 0.85)
const BAR := Color(0.03, 0.05, 0.2, 0.68)
const PLATE := Color(0.13, 0.13, 0.16, 0.96)
const RETRO_INK := Color("#0a0f1e")
const RETRO_PAPER := Color("#f4f0d8")
const BAR_HEIGHT := 52.0
## Campus Pixel (Pixelify Sans with a closed B) draws its letters on an 11 px grid and only reads
## cleanly from 33 px, three screen pixels to each font pixel. Smaller retro text falls back to
## Nunito.
const RETRO_PIXELS := 33
const FOCUS_TIME := 0.12
const PULSE_TIME := 0.8
const PULSE_SCALE := 0.04
## How long a menu page takes to push the last one aside, as quick as MK8D's.
const PAGE_TIME := 0.25
const POP_STAGGER := 0.03
const POP_TIME := 0.3
const PRESS_SCALE := 0.95
## Width of the white rim around tiles and cards.
const RIM := 4.0
## The green of every selection check.
const CHECK := Color("#22b34a")
## A cup emblem, as in MK8D: a silver bezel with fine engraved notches round a navy disc, which
## carries an arc of stars, two laurel sprigs and the cup's icon.
const CUP_SILVER := Color("#eceaf9")
const CUP_SILVER_SHADE := Color("#b4aecb")
const CUP_SILVER_LINE := Color("#8d8aab")
const CUP_NAVY := Color("#45477a")
const CUP_NAVY_EDGE := Color("#1b2c55")
const CUP_STAR := Color("#dfdef2")
## The Retro Arcade check: a 2 px ink frame around a green face six cells square, with a stepped
## white tick on these cells, by column and row. 2 px cells make the 16 px check on rows and
## picks; 4 px cells make the 28 px badge on the current course's card.
const RETRO_CHECK_FRAME := 2.0
const RETRO_CHECK_CELLS := 6
const RETRO_TICK := [Vector2i(1, 3), Vector2i(2, 4), Vector2i(3, 3), Vector2i(4, 2), Vector2i(5, 1)]
## Meta for buttons that close or leave a screen: set to true, the button plays the back sound
## instead of the confirm sound. Set it before the button enters the tree, when the sound player
## reads it.
const BACK_SOUND := &"menu_back"
## Tile gradients as light and deep stops.
const PALETTES := {
	"red": [Color("#ff6a55"), Color("#d71f33")],
	"orange": [Color("#ffae3d"), Color("#e9620f")],
	"yellow": [Color("#ffdc4f"), Color("#eea312")],
	"green": [Color("#66db5a"), Color("#1d9a3c")],
	"teal": [Color("#43dccb"), Color("#0d9696")],
	"blue": [Color("#56b6ff"), Color("#1a5fe0")],
	"navy": [Color("#5b6ef0"), Color("#2a2fa6")],
	"purple": [Color("#bd73ff"), Color("#7a2bd8")],
	"pink": [Color("#ff79bb"), Color("#d52d7d")],
	"steel": [Color("#97a7bf"), Color("#4e5d7a")],
}


static func colors_for(palette: String) -> Array:
	return PALETTES.get(palette, PALETTES["blue"])


## Fonts, rounded shapes and outlined labels shared by the kit's controls.
class Pen:
	static var _fonts := {}
	static var _digit := RegEx.create_from_string("[0-9]")

	## Nunito at a weight from 200 to 1000. Nunito is a variable font; its axis key is "weight".
	static func font(weight := 800, italic := false) -> FontVariation:
		var key := "%d:%d" % [weight, int(italic)]
		if not _fonts.has(key):
			var made := FontVariation.new()
			made.base_font = NUNITO_ITALIC if italic else NUNITO
			made.variation_opentype = {"weight": weight}
			made.fallbacks = [SYMBOLS]
			_fonts[key] = made
		return _fonts[key]

	## Campus Pixel at its regular weight. Bolder weights close the one-pixel gap in c, so "Back"
	## starts to read as "Baok".
	static func pixel_font() -> FontVariation:
		if not _fonts.has("pixel"):
			var made := FontVariation.new()
			made.base_font = PIXEL_FONT
			made.variation_opentype = {"weight": 400}
			made.fallbacks = [SYMBOLS]
			_fonts["pixel"] = made
		return _fonts["pixel"]

	## The outline of a rounded rectangle, clockwise from the top-right corner.
	static func rounded(rect: Rect2, radius: float, steps := 6) -> PackedVector2Array:
		var r := clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5 - 0.25)
		if r < 0.75:
			return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)])
		var points := PackedVector2Array()
		var centers := [Vector2(rect.end.x - r, rect.position.y + r), Vector2(rect.end.x - r, rect.end.y - r),
			Vector2(rect.position.x + r, rect.end.y - r), Vector2(rect.position.x + r, rect.position.y + r)]
		for corner in 4:
			var start := -PI * 0.5 + PI * 0.5 * corner
			for step in steps + 1:
				var angle := start + PI * 0.5 * step / steps
				points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * r)
		return points

	static func fill(canvas: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
		if rect.size.x < 1.0 or rect.size.y < 1.0 or color.a <= 0.0:
			return
		var points := rounded(rect, radius)
		canvas.draw_colored_polygon(points, color)
		points.append(points[0])
		canvas.draw_polyline(points, color, 1.0, true)

	static func stroke(canvas: CanvasItem, rect: Rect2, radius: float, color: Color, width: float) -> void:
		var points := rounded(rect, radius)
		points.append(points[0])
		canvas.draw_polyline(points, color, width, true)

	## A rounded rectangle shaded diagonally from light at the top-left to deep at the bottom-right.
	static func gradient(canvas: CanvasItem, rect: Rect2, radius: float, light: Color, deep: Color) -> void:
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			return
		var points := rounded(rect, radius)
		var colors := PackedColorArray()
		for point in points:
			var t := (point.x - rect.position.x) / rect.size.x * 0.3 + (point.y - rect.position.y) / rect.size.y * 0.7
			colors.append(light.lerp(deep, clampf(t, 0.0, 1.0)))
		canvas.draw_polygon(points, colors)
		points.append(points[0])
		colors.append(colors[0])
		canvas.draw_polyline_colors(points, colors, 1.0, true)

	## A soft white sheen over the top part of a rounded rectangle.
	static func gloss(canvas: CanvasItem, rect: Rect2, radius: float, strength := 0.24, fraction := 0.5) -> void:
		var depth := rect.size.y * fraction
		if depth < 4.0 or rect.size.x < 4.0:
			return
		var r := clampf(radius, 0.0, minf(rect.size.x * 0.5, depth) - 1.0)
		var points := PackedVector2Array()
		if r >= 0.75:
			for step in 7:
				var angle := PI + PI * 0.5 * step / 6.0
				points.append(Vector2(rect.position.x + r, rect.position.y + r) + Vector2(cos(angle), sin(angle)) * r)
			for step in 7:
				var angle := PI * 1.5 + PI * 0.5 * step / 6.0
				points.append(Vector2(rect.end.x - r, rect.position.y + r) + Vector2(cos(angle), sin(angle)) * r)
		else:
			points.append(rect.position)
			points.append(Vector2(rect.end.x, rect.position.y))
		points.append(Vector2(rect.end.x, rect.position.y + depth))
		points.append(Vector2(rect.position.x, rect.position.y + depth))
		var colors := PackedColorArray()
		for point in points:
			colors.append(Color(1.0, 1.0, 1.0, strength * (1.0 - clampf((point.y - rect.position.y) / depth, 0.0, 1.0))))
		canvas.draw_polygon(points, colors)

	## Text fitted inside box, vertically centred. align is 0 for left, 0.5 for centre and 1 for right.
	## rim adds a dark outline and drop shadow, in pixels.
	static func label(canvas: CanvasItem, font: Font, text: String, box: Rect2, pixels: int, fill_color := Color.WHITE,
			rim := 2.0, align := 0.5, alpha := 1.0) -> float:
		if text.is_empty() or box.size.x <= 4.0:
			return 0.0
		var room := box.size.x - rim * 2.0
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		var size := pixels
		if width > room and width > 0.0:
			size = maxi(9, floori(pixels * room / width))
			width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var baseline := box.position.y + (box.size.y + font.get_ascent(size) - font.get_descent(size)) * 0.5
		var x := box.position.x + rim + (room - width) * align
		if font == _fonts.get("pixel"):
			# Whole-pixel placement keeps the pixel font's squares crisp instead of smearing an edge.
			x = roundf(x)
			baseline = roundf(baseline)
		var dark := RaceHud.Ink.stroke(rim) if rim > 0.0 else 0
		var drop := Vector2(0.0, maxf(1.0, size * 0.06)) if rim > 0.0 else Vector2.ZERO
		RaceHud.Ink.layered(canvas, font, Vector2(x, baseline), text, size, fill_color, dark, 0, drop, alpha)
		return width

	static func text_width(font: Font, text: String, pixels: int) -> float:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x

	## Whether Campus Pixel can carry text. It draws its 5 almost like an S, so "50cc" would read as
	## "S0cc"; text with numbers uses Nunito instead.
	static func pixel_reads(text: String) -> bool:
		return _digit.search(text) == null

	## Whether retro_label letters text in Campus Pixel: the text is meant to be large, has no
	## digits and fits the box whole at RETRO_PIXELS.
	static func pixel_fits(text: String, box: Rect2, pixels: int, rim := 0.0) -> bool:
		return pixels >= 24 and box.size.y >= 28.0 and pixel_reads(text) \
			and text_width(pixel_font(), text, RETRO_PIXELS) <= box.size.x - rim * 2.0

	## The width retro_label draws text at, without drawing it.
	static func retro_width(text: String, box: Rect2, pixels: int, rim := 0.0, allow_pixel := true) -> float:
		if text.is_empty() or box.size.x <= 4.0:
			return 0.0
		if allow_pixel and pixel_fits(text, box, pixels, rim):
			return text_width(pixel_font(), text, RETRO_PIXELS)
		var heavy := font(900)
		var room := box.size.x - rim * 2.0
		var width := text_width(heavy, text, pixels)
		if width > room and width > 0.0:
			width = text_width(heavy, text, maxi(9, floori(pixels * room / width)))
		return width

	## Text for the Retro Arcade skin: Campus Pixel at RETRO_PIXELS when the text is meant to be
	## large and fits the box, and heavy Nunito at the requested size otherwise. allow_pixel false
	## keeps Nunito, for text set beside other text that cannot take Campus Pixel.
	static func retro_label(canvas: CanvasItem, text: String, box: Rect2, pixels: int, fill_color := Color.WHITE,
			rim := 0.0, align := 0.5, allow_pixel := true) -> float:
		if allow_pixel and pixel_fits(text, box, pixels, rim):
			return label(canvas, pixel_font(), text, box, RETRO_PIXELS, fill_color, rim, align)
		return label(canvas, font(900), text, box, pixels, fill_color, rim, align)

	## The side of the Retro Arcade check drawn in cell-sized pixels.
	static func retro_check_side(cell: float) -> float:
		return cell * RETRO_CHECK_CELLS + RETRO_CHECK_FRAME * 2.0

	## The Retro Arcade check, in cell-sized pixels, with its top-left corner at origin.
	static func retro_check(canvas: CanvasItem, origin: Vector2, cell: float) -> void:
		var corner := origin.round()
		var side := retro_check_side(cell)
		canvas.draw_rect(Rect2(corner, Vector2(side, side)), RETRO_INK)
		var face := corner + Vector2.ONE * RETRO_CHECK_FRAME
		canvas.draw_rect(Rect2(face, Vector2.ONE * cell * RETRO_CHECK_CELLS), CHECK)
		for at: Vector2i in RETRO_TICK:
			canvas.draw_rect(Rect2(face + Vector2(at) * cell, Vector2(cell, cell)), Color.WHITE)

	## The width key_cap draws for a key or controller button with its name at pixels.
	static func key_cap_width(key: String, pad := false, pixels := 14) -> float:
		var k := pixels / 14.0
		if pad and key.length() <= 1:
			return 28.0 * k
		return maxf(26.0 * k, text_width(font(900), key, pixels) + 18.0 * k)

	## A face button on a controller, or a key cap for keyboard players, with its name at pixels;
	## at is the left-centre point. Key names stay in Nunito, since the pixel font is too small to
	## read at key-cap size.
	static func key_cap(canvas: CanvasItem, at: Vector2, key: String, pad := false, retro := false, pixels := 14) -> void:
		var k := pixels / 14.0
		var width := key_cap_width(key, pad, pixels)
		var cap := Rect2(at - Vector2(0.0, 13.0 * k), Vector2(width, 26.0 * k))
		if pad:
			if retro:
				canvas.draw_rect(Rect2(at - Vector2(0.0, 12.0 * k), Vector2(width, 24.0 * k)), YELLOW)
				canvas.draw_rect(Rect2(at + Vector2(3.0, -9.0) * k, Vector2(width - 6.0 * k, 18.0 * k)), RETRO_INK)
			elif key.length() <= 1:
				var center := at + Vector2(width * 0.5, 0.0)
				canvas.draw_circle(center, 13.5 * k, Color(0.06, 0.06, 0.08), true, -1.0, true)
				canvas.draw_arc(center, 12.0 * k, 0.0, TAU, 40, YELLOW, 2.5 * k, true)
			else:
				fill(canvas, cap, 13.0 * k, Color(0.06, 0.06, 0.08))
				stroke(canvas, cap.grow(-1.25 * k), 11.75 * k, YELLOW, 2.5 * k)
			label(canvas, font(900), key, cap, roundi((17.0 if key.length() <= 1 else 13.0) * k), YELLOW, 0.0)
			return
		if retro:
			canvas.draw_rect(cap, RETRO_PAPER)
			canvas.draw_rect(Rect2(cap.position.x, cap.end.y - 4.0 * k, cap.size.x, 4.0 * k), Color("#8d8a78"))
		else:
			fill(canvas, Rect2(cap.position + Vector2(0.0, 3.0 * k), cap.size), 6.0 * k, Color("#8f97b0"))
			fill(canvas, cap, 6.0 * k, Color("#f3f4f9"))
		label(canvas, font(900), key, cap, pixels, INK, 0.0)


## Pictograms for tiles, drawn around a centre c at scale s (the shape spans about 2s).
class Icon:
	static func draw(canvas: CanvasItem, key: String, c: Vector2, s: float, value := 0.0, accent := YELLOW,
			ink := INK, retro := false) -> void:
		if key.is_empty() or s <= 1.0:
			return
		var drop := Vector2(0.0, roundf(maxf(2.0, s * 0.08))) if not retro else Vector2(s * 0.08, s * 0.08)
		var shade := SHADOW if not retro else Color(RETRO_INK, 0.6)
		_shape(canvas, key, c + drop, s, value, shade, shade, shade)
		_shape(canvas, key, c, s, value, Color.WHITE, accent, ink)

	static func _shape(canvas: CanvasItem, key: String, c: Vector2, s: float, value: float, white: Color,
			accent: Color, ink: Color) -> void:
		match key:
			"solo":
				_person(canvas, c, s, 0.0, 0.0, 1.0, white)
			"split":
				_person(canvas, c, s, -0.5, 0.06, 0.7, white)
				_person(canvas, c, s, 0.5, 0.06, 0.7, white)
			"four":
				for x: float in [-0.5, 0.5]:
					for y: float in [-0.44, 0.52]:
						_person(canvas, c, s, x, y, 0.52, white)
			"lan":
				_monitor(canvas, c, s, -0.48, -0.12, 0.85, white, ink)
				_monitor(canvas, c, s, 0.48, -0.12, 0.85, white, ink)
				_arc(canvas, c, s, 0.0, 0.1, 0.48, 0.09, white, PI * 0.18, PI * 0.82)
			"options":
				_gear(canvas, c, s, white)
			"grand_prix", "cup":
				_trophy(canvas, c, s, white, accent)
			"versus":
				_flag(canvas, c, s, white, ink)
			"time_trial":
				_stopwatch(canvas, c, s, white, accent)
			"battle":
				canvas.draw_colored_polygon(_shield(c, s, 0.72, -0.82, -0.12, 0.92), white)
				canvas.draw_colored_polygon(RaceHud.Ink.star(c + Vector2(0.0, -0.06) * s, 0.42 * s, 0.18 * s), ink)
			"pennant", "checkpoint", "token":
				_badge(canvas, c, s, white)
				_badge_mark(canvas, key, c + Vector2(0.0, -0.02) * s, s * 0.95, white, ink)
			"host":
				_monitor(canvas, c, s, 0.0, 0.22, 1.05, white, ink)
				_waves(canvas, c, s, Vector2(0.0, -0.08), white)
			"host_gp":
				_trophy(canvas, c + Vector2(0.0, 0.2) * s, s * 0.7, white, accent)
				_waves(canvas, c, s, Vector2(0.0, -0.3), white)
			"join":
				_monitor(canvas, c, s, 0.38, 0.0, 0.92, white, ink)
				_box(canvas, c, s, -0.96, -0.09, 0.62, 0.18, 0.04, white)
				_poly(canvas, c, s, [-0.42, -0.34, 0.02, 0.0, -0.42, 0.34], white)
			"handling":
				_arc(canvas, c, s, 0.0, 0.0, 0.72, 0.17, white)
				_disc(canvas, c, s, 0.0, 0.0, 0.22, white)
				_line(canvas, c, s, [-0.68, 0.06, 0.68, 0.06], 0.16, white)
				_line(canvas, c, s, [0.0, 0.0, 0.0, 0.7], 0.16, white)
			"graphics":
				Pen.stroke(canvas, Rect2(c + Vector2(-0.86, -0.66) * s, Vector2(1.72, 1.32) * s), 0.14 * s, white, 0.12 * s)
				_poly(canvas, c, s, [-0.68, 0.5, -0.22, -0.18, 0.06, 0.16, 0.32, -0.06, 0.7, 0.5], white)
				_disc(canvas, c, s, 0.4, -0.32, 0.14, accent)
			"controls":
				_disc(canvas, c, s, -0.58, 0.34, 0.3, white)
				_disc(canvas, c, s, 0.58, 0.34, 0.3, white)
				_box(canvas, c, s, -0.9, -0.4, 1.8, 0.82, 0.36, white)
				_box(canvas, c, s, -0.7, -0.06, 0.4, 0.13, 0.03, ink)
				_box(canvas, c, s, -0.565, -0.2, 0.13, 0.4, 0.03, ink)
				for offset in [Vector2(0.5, -0.18), Vector2(0.5, 0.14), Vector2(0.34, -0.02), Vector2(0.66, -0.02)]:
					_disc(canvas, c, s, offset.x, offset.y, 0.075, ink)
			"gauge":
				_gauge(canvas, c, s, value, white, accent)
			"campus":
				_tower(canvas, c, s, white, accent, ink)
			"indoor":
				_atrium(canvas, c, s, white, accent, ink)
			"music":
				_disc(canvas, c, s, -0.32, 0.5, 0.24, white)
				_disc(canvas, c, s, 0.42, 0.34, 0.24, white)
				_line(canvas, c, s, [-0.1, 0.5, -0.1, -0.62], 0.12, white)
				_line(canvas, c, s, [0.64, 0.34, 0.64, -0.8], 0.12, white)
				_poly(canvas, c, s, [-0.16, -0.62, 0.7, -0.86, 0.7, -0.6, -0.16, -0.36], white)
			_:
				_disc(canvas, c, s, 0.0, 0.0, 0.5, white)

	static func _pts(c: Vector2, s: float, coords: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, coords.size() - 1, 2):
			out.append(c + Vector2(coords[i], coords[i + 1]) * s)
		return out

	static func _poly(canvas: CanvasItem, c: Vector2, s: float, coords: Array, color: Color) -> void:
		var points := _pts(c, s, coords)
		canvas.draw_colored_polygon(points, color)
		points.append(points[0])
		canvas.draw_polyline(points, color, 1.0, true)

	static func _line(canvas: CanvasItem, c: Vector2, s: float, coords: Array, width: float, color: Color) -> void:
		canvas.draw_polyline(_pts(c, s, coords), color, width * s, true)

	static func _disc(canvas: CanvasItem, c: Vector2, s: float, x: float, y: float, r: float, color: Color) -> void:
		canvas.draw_circle(c + Vector2(x, y) * s, r * s, color, true, -1.0, true)

	static func _arc(canvas: CanvasItem, c: Vector2, s: float, x: float, y: float, r: float, width: float,
			color: Color, from := 0.0, to := TAU) -> void:
		canvas.draw_arc(c + Vector2(x, y) * s, r * s, from, to, 48, color, width * s, true)

	static func _box(canvas: CanvasItem, c: Vector2, s: float, x: float, y: float, w: float, h: float, r: float,
			color: Color) -> void:
		Pen.fill(canvas, Rect2(c + Vector2(x, y) * s, Vector2(w, h) * s), r * s, color)

	static func _person(canvas: CanvasItem, c: Vector2, s: float, x: float, y: float, k: float, color: Color) -> void:
		_disc(canvas, c, s, x, y - 0.42 * k, 0.3 * k, color)
		var body := PackedVector2Array()
		for step in 17:
			var angle := PI + PI * step / 16.0
			body.append(c + Vector2(x + cos(angle) * 0.62 * k, y + 0.8 * k + sin(angle) * 0.66 * k) * s)
		canvas.draw_colored_polygon(body, color)
		body.append(body[0])
		canvas.draw_polyline(body, color, 1.0, true)

	static func _monitor(canvas: CanvasItem, c: Vector2, s: float, x: float, y: float, k: float, color: Color,
			ink: Color) -> void:
		_box(canvas, c, s, x - 0.5 * k, y - 0.42 * k, k, 0.7 * k, 0.09 * k, color)
		_box(canvas, c, s, x - 0.4 * k, y - 0.32 * k, 0.8 * k, 0.48 * k, 0.04 * k, ink)
		_poly(canvas, c, s, [x - 0.1 * k, y + 0.27 * k, x + 0.1 * k, y + 0.27 * k, x + 0.17 * k, y + 0.46 * k,
			x - 0.17 * k, y + 0.46 * k], color)

	static func _waves(canvas: CanvasItem, c: Vector2, s: float, origin: Vector2, color: Color) -> void:
		for index in 2:
			_arc(canvas, c, s, origin.x, origin.y, 0.5 + index * 0.24, 0.1, color, -PI * 0.78, -PI * 0.22)

	static func _gear(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
		for tooth in 8:
			var angle := tooth * TAU / 8.0
			var out := Vector2.from_angle(angle)
			var side := Vector2(-out.y, out.x)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + (out * 0.56 + side * 0.2) * s, c + (out * 0.95 + side * 0.15) * s,
				c + (out * 0.95 - side * 0.15) * s, c + (out * 0.56 - side * 0.2) * s]), color)
		_arc(canvas, c, s, 0.0, 0.0, 0.5, 0.32, color)

	static func _trophy(canvas: CanvasItem, c: Vector2, s: float, white: Color, gold: Color) -> void:
		_arc(canvas, c, s, -0.6, -0.48, 0.22, 0.1, gold, PI * 0.5, PI * 1.5)
		_arc(canvas, c, s, 0.6, -0.48, 0.22, 0.1, gold, -PI * 0.5, PI * 0.5)
		var bowl := PackedVector2Array([c + Vector2(-0.6, -0.8) * s, c + Vector2(0.6, -0.8) * s])
		for step in 13:
			var angle := PI * step / 12.0
			bowl.append(c + Vector2(cos(angle) * 0.6, -0.3 + sin(angle) * 0.52) * s)
		canvas.draw_colored_polygon(bowl, gold)
		bowl.append(bowl[0])
		canvas.draw_polyline(bowl, gold, 1.0, true)
		_poly(canvas, c, s, [-0.09, 0.18, 0.09, 0.18, 0.14, 0.48, -0.14, 0.48], gold)
		_box(canvas, c, s, -0.42, 0.46, 0.84, 0.18, 0.05, gold)
		_box(canvas, c, s, -0.56, 0.64, 1.12, 0.2, 0.06, white)
		canvas.draw_colored_polygon(RaceHud.Ink.star(c + Vector2(0.0, -0.42) * s, 0.22 * s, 0.1 * s), white)

	static func _flag(canvas: CanvasItem, c: Vector2, s: float, white: Color, ink: Color) -> void:
		_line(canvas, c, s, [-0.74, -0.88, -0.74, 0.92], 0.12, white)
		var columns := 4
		var rows := 3
		var origin := Vector2(-0.66, -0.84)
		var cell := Vector2(0.36, 0.3)
		for column in columns:
			var wave_a := sin(column * 1.2) * 0.07
			var wave_b := sin((column + 1) * 1.2) * 0.07
			for row in rows:
				var x0 := origin.x + column * cell.x
				var y0 := origin.y + row * cell.y
				var quad := _pts(c, s, [x0, y0 + wave_a, x0 + cell.x, y0 + wave_b, x0 + cell.x, y0 + cell.y + wave_b,
					x0, y0 + cell.y + wave_a])
				canvas.draw_colored_polygon(quad, white if (row + column) % 2 == 0 else ink)
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		for column in columns + 1:
			var wave := sin(column * 1.2) * 0.07
			top.append(c + Vector2(origin.x + column * cell.x, origin.y + wave) * s)
			bottom.append(c + Vector2(origin.x + column * cell.x, origin.y + rows * cell.y + wave) * s)
		canvas.draw_polyline(top, white, 0.06 * s, true)
		canvas.draw_polyline(bottom, white, 0.06 * s, true)
		_line(canvas, c, s, [origin.x + columns * cell.x, origin.y + sin(columns * 1.2) * 0.07,
			origin.x + columns * cell.x, origin.y + rows * cell.y + sin(columns * 1.2) * 0.07], 0.06, white)

	static func _stopwatch(canvas: CanvasItem, c: Vector2, s: float, white: Color, accent: Color) -> void:
		_box(canvas, c, s, -0.12, -0.8, 0.24, 0.2, 0.03, white)
		_box(canvas, c, s, -0.26, -0.94, 0.52, 0.15, 0.06, white)
		_poly(canvas, c, s, [0.46, -0.66, 0.58, -0.78, 0.74, -0.62, 0.62, -0.5], white)
		_arc(canvas, c, s, 0.0, 0.12, 0.66, 0.15, white)
		for tick in 4:
			var dir := Vector2.from_angle(tick * PI * 0.5)
			var start := Vector2(0.0, 0.12) + dir * 0.4
			var finish := Vector2(0.0, 0.12) + dir * 0.5
			_line(canvas, c, s, [start.x, start.y, finish.x, finish.y], 0.08, white)
		var hand := Vector2(0.0, 0.12) + Vector2.from_angle(-PI * 0.5 + 0.9) * 0.44
		_line(canvas, c, s, [0.0, 0.12, hand.x, hand.y], 0.11, accent)
		_disc(canvas, c, s, 0.0, 0.12, 0.1, white)

	static func _bezier(a: Vector2, b: Vector2, d: Vector2, t: float) -> Vector2:
		return a.lerp(b, t).lerp(b.lerp(d, t), t)

	## A heater shield; the sides run straight down to mid, then curve to the point at bottom.
	static func _shield(c: Vector2, s: float, w: float, top: float, mid: float, bottom: float) -> PackedVector2Array:
		var right := PackedVector2Array([Vector2(w, top)])
		for step in 9:
			right.append(_bezier(Vector2(w, mid), Vector2(w * 0.96, lerpf(mid, bottom, 0.72)), Vector2(0.0, bottom),
				step / 8.0))
		var points := PackedVector2Array()
		for point in right:
			points.append(c + point * s)
		for index in range(right.size() - 2, -1, -1):
			points.append(c + Vector2(-right[index].x, right[index].y) * s)
		return points

	## A battle emblem: a shield outline with laurels and stars.
	static func _badge(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
		var outline := _shield(c, s, 0.8, -0.86, -0.2, 0.94)
		outline.append(outline[0])
		canvas.draw_polyline(outline, color, 0.1 * s, true)
		for side: float in [-1.0, 1.0]:
			sprig(canvas, c, s, side, [112.0, 136.0, 160.0, 184.0], 0.52, 0.1, Vector2(0.11, 0.045), color)
		for x: float in [-0.24, 0.0, 0.24]:
			var y := -0.62 if x != 0.0 else -0.68
			canvas.draw_colored_polygon(RaceHud.Ink.star(c + Vector2(x, y) * s, 0.08 * s, 0.035 * s), color)

	## A laurel sprig on one side of an emblem centred at c and s across: side is -1 for the left and
	## 1 for the right. A diamond leaf sits at each of angles, in degrees from the right going down
	## and round, on a circle of radius whose centre is lift below c. Each leaf reaches leaf.x along
	## the circle and leaf.y across it, each way.
	static func sprig(canvas: CanvasItem, c: Vector2, s: float, side: float, angles: Array, radius: float,
			lift: float, leaf: Vector2, color: Color) -> void:
		for degrees: float in angles:
			var angle := deg_to_rad(degrees)
			var at := Vector2(cos(angle) * radius * -side, lift + sin(angle) * radius)
			var along := Vector2(-sin(angle) * -side, cos(angle)).normalized()
			var across := Vector2(-along.y, along.x)
			canvas.draw_colored_polygon(PackedVector2Array([c + (at + along * leaf.x) * s,
				c + (at + across * leaf.y) * s, c + (at - along * leaf.x) * s, c + (at - across * leaf.y) * s]), color)

	static func _badge_mark(canvas: CanvasItem, key: String, c: Vector2, s: float, white: Color, ink: Color) -> void:
		match key:
			"pennant":
				_line(canvas, c, s, [-0.22, -0.4, -0.22, 0.42], 0.08, white)
				_poly(canvas, c, s, [-0.18, -0.4, 0.4, -0.2, -0.18, 0.0], white)
			"checkpoint":
				_line(canvas, c, s, [-0.32, -0.22, -0.32, 0.42], 0.09, white)
				_line(canvas, c, s, [0.32, -0.22, 0.32, 0.42], 0.09, white)
				_box(canvas, c, s, -0.44, -0.4, 0.88, 0.22, 0.04, white)
				for column in 4:
					_box(canvas, c, s, -0.38 + column * 0.2, -0.36 + (column % 2) * 0.07, 0.07, 0.07, 0.0, ink)
			"token":
				_disc(canvas, c, s, 0.0, 0.0, 0.36, white)
				_arc(canvas, c, s, 0.0, 0.0, 0.26, 0.05, ink)
				_box(canvas, c, s, -0.05, -0.15, 0.1, 0.3, 0.04, ink)

	static func _gauge(canvas: CanvasItem, c: Vector2, s: float, value: float, white: Color, accent: Color) -> void:
		var from := PI * 0.75
		var to := PI * 2.25
		var at := lerpf(from, to, clampf(value, 0.0, 1.0))
		_arc(canvas, c, s, 0.0, 0.1, 0.74, 0.16, Color(white, white.a * 0.38), from, to)
		_arc(canvas, c, s, 0.0, 0.1, 0.74, 0.16, accent, from, maxf(at, from + 0.05))
		for tick in 6:
			var dir := Vector2.from_angle(lerpf(from, to, tick / 5.0))
			var start := Vector2(0.0, 0.1) + dir * 0.5
			var finish := Vector2(0.0, 0.1) + dir * 0.58
			_line(canvas, c, s, [start.x, start.y, finish.x, finish.y], 0.06, white)
		var tip := Vector2(0.0, 0.1) + Vector2.from_angle(at) * 0.6
		_line(canvas, c, s, [0.0, 0.1, tip.x, tip.y], 0.11, white)
		_disc(canvas, c, s, 0.0, 0.1, 0.13, white)

	## A clock tower with a pointed roof and a bell, for the outdoor cup.
	static func _tower(canvas: CanvasItem, c: Vector2, s: float, white: Color, accent: Color, ink: Color) -> void:
		_poly(canvas, c, s, [-0.2, 0.66, 0.2, 0.66, 0.15, -0.22, -0.15, -0.22], white)
		_box(canvas, c, s, -0.22, -0.52, 0.44, 0.32, 0.03, white)
		_poly(canvas, c, s, [-0.28, -0.5, 0.28, -0.5, 0.0, -0.94], accent)
		_box(canvas, c, s, -0.12, -0.46, 0.24, 0.22, 0.1, ink)
		_disc(canvas, c, s, 0.0, -0.3, 0.07, accent)
		_box(canvas, c, s, -0.36, 0.62, 0.72, 0.14, 0.03, white)
		for row in 3:
			_box(canvas, c, s, -0.05, -0.08 + row * 0.22, 0.1, 0.12, 0.02, ink)

	## An arched atrium window of tall glass panes under a fanlight, for the indoor cup.
	static func _atrium(canvas: CanvasItem, c: Vector2, s: float, white: Color, accent: Color, _ink: Color) -> void:
		var arch := PackedVector2Array([c + Vector2(-0.58, 0.66) * s])
		for step in 17:
			var angle := PI + PI * step / 16.0
			arch.append(c + Vector2(cos(angle) * 0.58, -0.08 + sin(angle) * 0.58) * s)
		arch.append(c + Vector2(0.58, 0.66) * s)
		canvas.draw_colored_polygon(arch, white)
		var pane := PackedVector2Array([c + Vector2(-0.44, 0.54) * s])
		for step in 17:
			var angle := PI + PI * step / 16.0
			pane.append(c + Vector2(cos(angle) * 0.44, -0.08 + sin(angle) * 0.44) * s)
		pane.append(c + Vector2(0.44, 0.54) * s)
		canvas.draw_colored_polygon(pane, accent)
		# A transom, three tall panes below it and fanlight spokes above.
		_line(canvas, c, s, [-0.44, -0.08, 0.44, -0.08], 0.07, white)
		_line(canvas, c, s, [-0.15, -0.08, -0.15, 0.54], 0.06, white)
		_line(canvas, c, s, [0.15, -0.08, 0.15, 0.54], 0.06, white)
		_line(canvas, c, s, [-0.15, -0.08, -0.3, -0.4], 0.05, white)
		_line(canvas, c, s, [0.15, -0.08, 0.3, -0.4], 0.05, white)
		# Glints so the panes read as glass.
		var glint := Color(white, white.a * 0.6)
		_line(canvas, c, s, [-0.37, 0.26, -0.23, 0.06], 0.045, glint)
		_line(canvas, c, s, [-0.07, 0.26, 0.07, 0.06], 0.045, glint)
		_box(canvas, c, s, -0.7, 0.62, 1.4, 0.14, 0.03, white)


## A big rounded menu tile. The Button text stays set for accessibility and lookups but is drawn
## by the tile itself.
class Tile extends Button:
	enum Look { TILE, WIDE, CARD, CUP, ROW }
	var look := Look.TILE
	var icon_key := ""
	var icon_value := 0.0
	var palette := "blue"
	var caption := ""
	## Extra text: a value on the right of a row, or a small note under a tile caption.
	var detail := ""
	var detail_color := INK
	var label_pixels := 30
	## Shows a check for the current choice.
	var marked := false
	var retro := false
	## Pointing at the tile focuses it. Pickers that equip on focus turn this off so that moving
	## the mouse across them does not change the selection.
	var hover_focus := true
	## Retro Arcade may letter the caption in Campus Pixel. unify_faces clears it on every tile of
	## a page when one caption there cannot take the pixel font, so a page never mixes faces.
	var pixel_caption := true

	## The pixel step of the Retro Arcade frame: ink, rim and face plates, each this much inside.
	const RETRO_STEP := 4.0
	## How far a row's centred caption keeps from the check on the current choice.
	const CHECK_CLEARANCE := 6.0
	## The opacity of a disabled row's caption and value. The row itself stays white, as in MK8D.
	const DISABLED_INK := 0.45

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_text = true
		for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
				"font_hover_pressed_color", "font_disabled_color", "font_outline_color"]:
			add_theme_color_override(color_name, Color.TRANSPARENT)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(_on_hover)
		mouse_exited.connect(queue_redraw)
		button_down.connect(_on_press.bind(true))
		button_up.connect(_on_press.bind(false))
		resized.connect(_on_resized)

	func set_retro(value: bool) -> void:
		retro = value
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if retro else CanvasItem.TEXTURE_FILTER_PARENT_NODE
		queue_redraw()

	func setup(title: String, look_kind := Look.TILE, colors := "blue", icon := "") -> Tile:
		text = title
		caption = title
		look = look_kind
		palette = colors
		icon_key = icon
		return self

	## The artwork area of a card, in tile coordinates.
	func art_rect() -> Rect2:
		var inset := RIM + 3.0
		return Rect2(inset, inset, size.x - inset * 2.0, size.y - inset - _name_band())

	func _name_band() -> float:
		return clampf(size.y * 0.21, 34.0, 52.0)

	func _on_hover() -> void:
		if hover_focus and not disabled and focus_mode != Control.FOCUS_NONE:
			grab_focus()
		queue_redraw()

	func _on_press(down: bool) -> void:
		Motion.squash(self, down)

	func _on_resized() -> void:
		pivot_offset = size * 0.5

	func _lit() -> bool:
		return not disabled and (has_focus() or is_hovered())

	func _radius() -> float:
		match look:
			Look.ROW:
				return minf(size.y * 0.5, 16.0)
			Look.CARD:
				return 12.0
			_:
				return minf(20.0, minf(size.x, size.y) * 0.16)

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		var lit := _lit()
		var colors := MenuKitColors.of(palette)
		if retro:
			_draw_retro(box, lit, colors)
		else:
			match look:
				Look.CUP:
					_draw_cup(box, lit)
				Look.CARD:
					_draw_card(box, lit, colors)
				Look.ROW:
					_draw_row(box, lit)
				_:
					_draw_tile(box, lit, colors)
		if dimmed():
			if look == Look.CUP:
				draw_circle(box.get_center(), minf(size.x, size.y) * 0.5 - 4.0, Color(0.05, 0.06, 0.18, 0.5), true, -1.0, true)
			else:
				Pen.fill(self, box, _radius(), Color(0.05, 0.06, 0.18, 0.5))

	## Whether a disabled tile is dimmed by a dark wash. A row stays white and fades its text instead.
	func dimmed() -> bool:
		return disabled and look != Look.ROW

	## The opacity of a row's caption and value: DISABLED_INK while disabled.
	func ink_alpha() -> float:
		return DISABLED_INK if disabled and look == Look.ROW else 1.0

	func _frame(box: Rect2, lit: bool, radius: float) -> void:
		Pen.fill(self, Rect2(box.position + Vector2(0.0, 6.0), box.size), radius, SHADOW)
		if lit:
			Pen.fill(self, box.grow(5.0), radius + 5.0, Color(YELLOW, 0.32))
		Pen.fill(self, box, radius, YELLOW if lit else Color.WHITE)

	func _draw_tile(box: Rect2, lit: bool, colors: Array) -> void:
		var radius := _radius()
		_frame(box, lit, radius)
		var body := box.grow(-RIM)
		Pen.gradient(self, body, radius - RIM, colors[0], colors[1])
		Pen.gloss(self, body, radius - RIM)
		var font := Pen.font(900)
		if look == Look.WIDE:
			var square := Rect2(body.position, Vector2(body.size.y, body.size.y))
			var left := body.position.x + 22.0
			if not icon_key.is_empty():
				Icon.draw(self, icon_key, square.get_center(), square.size.y * 0.3, icon_value, YELLOW, colors[1])
				left = square.end.x
			Pen.label(self, font, caption, Rect2(left, body.position.y, body.end.x - left - 16.0, body.size.y),
				label_pixels, Color.WHITE, 2.0, 0.0)
		else:
			var band := clampf(label_pixels * 1.75, body.size.y * 0.22, body.size.y * 0.4)
			var art := Rect2(body.position, Vector2(body.size.x, body.size.y - band))
			if not icon_key.is_empty():
				Icon.draw(self, icon_key, art.get_center() + Vector2(0.0, art.size.y * 0.06),
					minf(art.size.x, art.size.y) * 0.34, icon_value, YELLOW, colors[1])
			var label_box := Rect2(body.position.x + 8.0, art.end.y - 6.0, body.size.x - 16.0, band)
			if not detail.is_empty():
				label_box.size.y -= band * 0.32
				Pen.label(self, Pen.font(800), detail, Rect2(label_box.position.x, label_box.end.y - 6.0,
					label_box.size.x, band * 0.4), maxi(12, roundi(label_pixels * 0.5)), Color(1.0, 1.0, 1.0, 0.92), 1.5)
			Pen.label(self, font, caption, label_box, label_pixels, Color.WHITE, 2.0)
		if marked:
			_check(Vector2(box.end.x - 20.0, box.position.y + 20.0), 13.0)

	func _draw_card(box: Rect2, lit: bool, colors: Array) -> void:
		var radius := _radius()
		_frame(box, lit, radius)
		Pen.fill(self, box.grow(-RIM), radius - RIM, Color.WHITE)
		var art := art_rect()
		Pen.gradient(self, art, 7.0, colors[0], colors[1])
		Pen.gloss(self, art, 7.0, 0.16, 0.45)
		# Faint diagonal stripes give the artwork panel some texture under the route drawing.
		var stripe := Color(1.0, 1.0, 1.0, 0.07)
		var step := 22.0
		var x := art.position.x - art.size.y
		while x < art.end.x:
			var a := Vector2(maxf(x, art.position.x), art.end.y - maxf(0.0, art.position.x - x))
			var b := Vector2(minf(x + art.size.y, art.end.x), art.position.y + maxf(0.0, x + art.size.y - art.end.x))
			draw_line(a, b, stripe, 7.0, true)
			x += step
		var name_box := Rect2(art.position.x, art.end.y, art.size.x, size.y - art.end.y - RIM)
		Pen.label(self, Pen.font(800), caption, name_box, label_pixels, INK, 0.0)

	## A cup as an MK8D emblem: a silver bezel, finely notched, round a navy disc that carries an arc
	## of five stars over the cup's icon and a laurel sprig each side. Every cup shares the colours;
	## the icon tells them apart.
	func _draw_cup(box: Rect2, lit: bool) -> void:
		var center := box.get_center()
		var r := minf(box.size.x, box.size.y) * 0.5 - 6.0
		draw_circle(center + Vector2(0.0, 6.0), r, SHADOW, true, -1.0, true)
		if marked:
			# The open cup points down at the course cards it is showing.
			var tip := center + Vector2(0.0, r + 20.0)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-13.0, -13.0), tip + Vector2(13.0, -13.0), tip]),
				YELLOW if lit else Color.WHITE)
		if lit:
			draw_circle(center, r + 7.0, Color(YELLOW, 0.32), true, -1.0, true)
			draw_circle(center, r + 3.0, YELLOW, true, -1.0, true)
		_shaded_disc(center, r, CUP_SILVER, CUP_SILVER_SHADE, true)
		var notch := Color(CUP_SILVER_SHADE, 0.6)
		for step in 60:
			var way := Vector2.from_angle(step * TAU / 60.0)
			draw_line(center + way * r * 0.83, center + way * r * 0.94, notch, maxf(1.0, r * 0.012), true)
		draw_arc(center, r * 0.78, 0.0, TAU, 72, CUP_SILVER_LINE, maxf(1.5, r * 0.025), true)
		_shaded_disc(center, r * 0.75, CUP_NAVY, CUP_NAVY_EDGE, false)
		draw_arc(center, r * 0.69, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.1), maxf(1.5, r * 0.02), true)
		for k in range(-2, 3):
			var spike := r * (0.085 - absi(k) * 0.012)
			draw_colored_polygon(RaceHud.Ink.star(center + Vector2.from_angle(-PI * 0.5 + k * 0.4) * r * 0.55, spike,
				spike * 0.45), CUP_STAR)
		for side: float in [-1.0, 1.0]:
			Icon.sprig(self, center, r, side, [118.0, 136.0, 154.0, 172.0], 0.55, 0.08, Vector2(0.085, 0.034), CUP_STAR)
		if not icon_key.is_empty():
			Icon.draw(self, icon_key, center + Vector2(0.0, r * 0.05), r * 0.4, icon_value, YELLOW, CUP_NAVY)

	## A disc of 48 sides, shaded from tint to shade: top to bottom when lit_from_above, otherwise from
	## the centre out to the rim. An antialiased line smooths its edge.
	func _shaded_disc(center: Vector2, radius: float, tint: Color, shade: Color, lit_from_above: bool) -> void:
		var points := PackedVector2Array([center])
		var colors := PackedColorArray([tint.lerp(shade, 0.5) if lit_from_above else tint])
		var indices := PackedInt32Array()
		for step in 49:
			var way := Vector2.from_angle(step * TAU / 48.0)
			points.append(center + way * radius)
			colors.append(tint.lerp(shade, (way.y + 1.0) * 0.5) if lit_from_above else shade)
			if step > 0:
				indices.append_array(PackedInt32Array([0, step, step + 1]))
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)
		draw_polyline_colors(points.slice(1), colors.slice(1), 1.5, true)

	func _draw_row(box: Rect2, lit: bool) -> void:
		var radius := _radius()
		Pen.fill(self, Rect2(box.position + Vector2(0.0, 4.0), box.size), radius, SHADOW)
		Pen.fill(self, box, radius, YELLOW if lit else Color(1.0, 1.0, 1.0, 0.94))
		if lit:
			Pen.stroke(self, box.grow(-1.5), radius - 1.5, YELLOW_DEEP, 3.0)
		if not detail.is_empty():
			Pen.label(self, Pen.font(900), detail, _row_inner(), label_pixels, detail_color, 0.0, 1.0, ink_alpha())
		if marked:
			var check := check_rect()
			_check(check.get_center(), check.size.x * 0.5)
		var centred := detail.is_empty()
		# A centred caption gets a pixel of slack each side, so fitting never shrinks it.
		var slack := 1.0 if centred else 0.0
		Pen.label(self, Pen.font(800), caption, caption_rect().grow_individual(slack, 0.0, slack, 0.0), label_pixels,
			INK, 0.0, 0.5 if centred else 0.0, ink_alpha())

	## The room inside a row's rounded frame, in tile coordinates.
	func _row_inner() -> Rect2:
		return Rect2(Vector2.ZERO, size).grow_individual(-20.0, 0.0, -20.0, 0.0)

	## The box a row letters its caption in, in tile coordinates, in either skin. A row with a value
	## keeps its caption at the left. Other rows centre it, the current choice too, moving it left only
	## as far as it must to keep CHECK_CLEARANCE from the check.
	func caption_rect() -> Rect2:
		if retro:
			var room := retro_caption_box()
			if not detail.is_empty():
				return room
			return _centred(_retro_inner(), Pen.retro_width(caption, room, label_pixels, 0.0, pixel_caption))
		var inner := _row_inner()
		if detail.is_empty():
			return _centred(inner, Pen.text_width(Pen.font(800), caption, label_pixels))
		var room := inner.size.x - Pen.text_width(Pen.font(900), detail, label_pixels) - 8.0
		if marked:
			room -= 30.0
		return Rect2(inner.position, Vector2(room, inner.size.y))

	## The bounds of the check on a row's current choice, in tile coordinates, in either skin. A row
	## with a value holds it left of the value; others hold it at the right end, clear of the caption.
	func check_rect() -> Rect2:
		if retro:
			var side := Pen.retro_check_side(2.0)
			return Rect2(retro_caption_box().end.x + 4.0, _retro_inner().get_center().y - side * 0.5, side, side)
		var r := minf(13.0, size.y * 0.3)
		var x := _row_inner().end.x - Pen.text_width(Pen.font(900), detail, label_pixels) - 20.0
		if detail.is_empty():
			r = minf(12.0, size.y * 0.27)
			x = size.x - 18.0
		return Rect2(x - r, size.y * 0.5 - r, r * 2.0, r * 2.0)

	## A box width wide, centred in inner, moved left if the check on the current choice crowds it.
	func _centred(inner: Rect2, width: float) -> Rect2:
		var right := inner.end.x
		if marked:
			right = minf(right, check_rect().position.x - CHECK_CLEARANCE)
		width = minf(width, right - inner.position.x)
		var left := clampf(inner.get_center().x - width * 0.5, inner.position.x, right - width)
		return Rect2(left, inner.position.y, width, inner.size.y)

	func _check(center: Vector2, r: float) -> void:
		draw_circle(center + Vector2(0.0, 2.0), r, SHADOW, true, -1.0, true)
		draw_circle(center, r, Color.WHITE, true, -1.0, true)
		draw_circle(center, r - 2.5, CHECK, true, -1.0, true)
		draw_polyline(PackedVector2Array([center + Vector2(-0.45, 0.02) * r, center + Vector2(-0.12, 0.36) * r,
			center + Vector2(0.46, -0.32) * r]), Color.WHITE, maxf(2.0, r * 0.26), true)

	## The box inside the Retro Arcade frame, in tile coordinates.
	func _retro_inner() -> Rect2:
		return Rect2(Vector2.ZERO, size).grow(-RETRO_STEP * 4.0)

	## The height of the caption band under a retro tile's icon.
	func _retro_band(inner: Rect2) -> float:
		return clampf(label_pixels * 1.6, inner.size.y * 0.22, inner.size.y * 0.4)

	## The box the Retro Arcade skin letters the caption in, in tile coordinates. Cups have none.
	func retro_caption_box() -> Rect2:
		var inner := _retro_inner()
		match look:
			Look.ROW:
				var room := inner.size.x
				if not detail.is_empty():
					room -= Pen.retro_width(detail, inner, label_pixels) + 10.0
				if marked:
					room -= Pen.retro_check_side(2.0) + 6.0
				return Rect2(inner.position, Vector2(room, inner.size.y))
			Look.CARD:
				var art := art_rect()
				return Rect2(art.position.x, art.end.y, art.size.x, size.y - art.end.y - RETRO_STEP * 2.0)
			Look.WIDE:
				var left := inner.position.x + (inner.size.y + 4.0 if not icon_key.is_empty() else 0.0)
				return Rect2(left, inner.position.y, inner.end.x - left, inner.size.y)
			Look.CUP:
				return Rect2()
		var band := _retro_band(inner)
		return Rect2(inner.position.x, inner.end.y - band, inner.size.x, band)

	## Whether the Retro Arcade skin could letter text, the caption by default, in Campus Pixel.
	func caption_fits_pixel(text := caption) -> bool:
		var box := retro_caption_box()
		return box.has_area() and Pen.pixel_fits(text, box, label_pixels)

	## Letters every caption among tiles in one Retro Arcade face: Campus Pixel when all of them fit
	## it, and so do texts, which later fill the first tile's box (the course names of other cups),
	## and heavy Nunito otherwise. Tiles without a caption box, such as cups, take no part.
	static func unify_faces(tiles: Array, texts: Array = []) -> void:
		var captioned: Array[Tile] = []
		for node: Variant in tiles:
			if is_instance_valid(node) and node is Tile and (node as Tile).retro_caption_box().has_area():
				captioned.append(node as Tile)
		if captioned.is_empty():
			return
		var pixel := true
		for tile in captioned:
			pixel = pixel and tile.caption_fits_pixel()
		for text: Variant in texts:
			pixel = pixel and captioned[0].caption_fits_pixel(str(text))
		for tile in captioned:
			if tile.pixel_caption != pixel:
				tile.pixel_caption = pixel
				tile.queue_redraw()

	func _draw_retro(box: Rect2, lit: bool, colors: Array) -> void:
		var step := RETRO_STEP
		var face: Color = RETRO_PAPER if look == Look.ROW else colors[1]
		RaceHud.Ink.pixel_plate(self, box, RETRO_INK, step)
		RaceHud.Ink.pixel_plate(self, box.grow(-step), YELLOW if lit else RETRO_PAPER, step)
		RaceHud.Ink.pixel_plate(self, box.grow(-step * 2.0), face, step)
		var ink := RETRO_INK if look == Look.ROW else Color.WHITE
		var inner := _retro_inner()
		var caption_box := retro_caption_box()
		var align := 0.5
		match look:
			Look.ROW:
				var fade := ink_alpha()
				if not detail.is_empty():
					Pen.retro_label(self, detail, inner, label_pixels, Color(detail_color, detail_color.a * fade), 0.0,
						1.0)
					align = 0.0
				else:
					# A pixel of slack each side, so fitting never shrinks the centred caption.
					caption_box = caption_rect().grow_individual(1.0, 0.0, 1.0, 0.0)
				if marked:
					Pen.retro_check(self, check_rect().position, 2.0)
				ink = Color(ink, fade)
			Look.CARD:
				draw_rect(art_rect(), colors[0])
				draw_rect(caption_box, RETRO_PAPER)
				draw_rect(Rect2(caption_box.position, Vector2(caption_box.size.x, step * 0.5)), RETRO_INK)
				ink = RETRO_INK
			Look.WIDE:
				if not icon_key.is_empty():
					Icon.draw(self, icon_key, Vector2(inner.position.x + inner.size.y * 0.5, inner.get_center().y),
						inner.size.y * 0.32, icon_value, YELLOW, colors[1], true)
				align = 0.0
			_:
				var art := Rect2(inner.position, Vector2(inner.size.x, inner.size.y - _retro_band(inner)))
				if not icon_key.is_empty():
					Icon.draw(self, icon_key, art.get_center(), minf(art.size.x, art.size.y) * 0.34, icon_value, YELLOW,
						colors[1], true)
		if caption_box.has_area():
			Pen.retro_label(self, caption, caption_box, label_pixels, ink, 0.0, align, pixel_caption)
		if marked and look != Look.ROW:
			var side := Pen.retro_check_side(2.0)
			Pen.retro_check(self, Vector2(box.end.x - side - 10.0, box.position.y + 10.0), 2.0)


## Looks up tile palettes from inner classes.
class MenuKitColors:
	static func of(palette: String) -> Array:
		return PALETTES.get(palette, PALETTES["blue"])


## The check drawn over the current choice's tile, such as the selected course's card.
class Badge extends Control:
	var retro := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func set_retro(value: bool) -> void:
		retro = value
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.0
		if retro:
			var side := Pen.retro_check_side(4.0)
			Pen.retro_check(self, ((size - Vector2(side, side)) * 0.5).floor(), 4.0)
			return
		draw_circle(center + Vector2(0.0, 2.0), r, SHADOW, true, -1.0, true)
		draw_circle(center, r, Color.WHITE, true, -1.0, true)
		draw_circle(center, r - 2.5, CHECK, true, -1.0, true)
		draw_polyline(PackedVector2Array([center + Vector2(-0.45, 0.02) * r, center + Vector2(-0.12, 0.36) * r,
			center + Vector2(0.46, -0.32) * r]), Color.WHITE, maxf(2.0, r * 0.26), true)


## The yellow corner brackets that glide to whichever control has focus inside a container
## marked with the "kit_cursor" meta. The nearest marked ancestor decides, so a part of a page
## that draws its own focus can opt out with the meta set to false.
class Cursor extends Control:
	const GAP := 7.0
	const THICK := 5.0
	var _target: Control
	var _from := Rect2()
	var _shown := Rect2()
	var _blend := 1.0
	var _clock := 0.0
	var _alpha := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		z_index = 3

	func _process(delta: float) -> void:
		_clock = fposmod(_clock + delta, PULSE_TIME)
		var focus := get_viewport().gui_get_focus_owner()
		var target: Control = focus if _wants(focus) else null
		if target == null:
			_target = null
			if _alpha > 0.0:
				_alpha = 0.0
				queue_redraw()
			return
		var goal := _rect_of(target)
		if target != _target:
			_from = _shown if _target != null and _alpha > 0.0 else goal
			_target = target
			_blend = 0.0
		_blend = minf(1.0, _blend + delta / FOCUS_TIME)
		var t := RaceHud.Ink.ease_out(_blend)
		_shown = Rect2(_from.position.lerp(goal.position, t), _from.size.lerp(goal.size, t))
		_alpha = _opacity(target)
		queue_redraw()

	func _wants(control: Control) -> bool:
		if control == null or not control.is_visible_in_tree() or control.size.x < 4.0:
			return false
		var node: Node = control
		while node != null and node != get_parent():
			if node.has_meta("kit_cursor"):
				return node.get_meta("kit_cursor") == true
			node = node.get_parent()
		return false

	func _rect_of(control: Control) -> Rect2:
		var into := get_global_transform().affine_inverse() * control.get_global_transform()
		return into * Rect2(Vector2.ZERO, control.size)

	func _opacity(control: Control) -> float:
		var alpha := 1.0
		var node: Node = control
		while node is CanvasItem and node != get_parent():
			alpha *= (node as CanvasItem).modulate.a
			node = node.get_parent()
		return alpha

	func _draw() -> void:
		if _alpha <= 0.01 or _target == null:
			return
		var pulse := 1.0 + PULSE_SCALE * (0.5 - 0.5 * cos(TAU * _clock / PULSE_TIME))
		var rect := _shown.grow(GAP)
		var half := rect.size * 0.5 * pulse
		rect = Rect2(rect.get_center() - half, half * 2.0)
		var arm := clampf(minf(rect.size.x, rect.size.y) * 0.28, 13.0, 30.0)
		_corners(rect.grow(2.5), arm + 3.0, THICK + 5.0, Color(YELLOW, 0.24 * _alpha))
		_corners(Rect2(rect.position + Vector2(1.5, 3.0), rect.size), arm, THICK, Color(SHADOW, SHADOW.a * _alpha))
		_corners(rect, arm, THICK, Color(YELLOW, _alpha))

	func _corners(rect: Rect2, arm: float, thick: float, color: Color) -> void:
		for corner in 4:
			var flip := Vector2(1.0 if corner % 2 == 0 else -1.0, 1.0 if corner < 2 else -1.0)
			var origin := Vector2(rect.position.x if flip.x > 0.0 else rect.end.x,
				rect.position.y if flip.y > 0.0 else rect.end.y)
			draw_colored_polygon(PackedVector2Array([origin, origin + Vector2(arm * flip.x, 0.0),
				origin + Vector2(arm * flip.x, thick * flip.y), origin + Vector2(thick * flip.x, thick * flip.y),
				origin + Vector2(thick * flip.x, arm * flip.y), origin + Vector2(0.0, arm * flip.y)]), color)


## The guide bar along the bottom of every menu page: Back on the left, the page title in the
## middle and OK on the right, with an optional extra action beside OK. Its glyphs follow the most
## recent input device: key caps after keyboard or mouse input, face buttons after a controller.
##
## Other screens can reuse it:
##   var bar := MenuKit.BottomBar.new()
##   bar.back_label = "Menu"
##   bar.accept_label = "Next Race"
##   bar.extra_label = "Restart"       # R / Y by default; an empty label hides it
##   bar.handles_input = true          # Esc/B, Enter/A and the extra key fire the signals
##   bar.accept_pressed.connect(_next_race)
##   parent.add_child(bar)
##   bar.fit(visible_area, safe_area)  # both in the parent's coordinates
class BottomBar extends Control:
	signal back_pressed
	signal accept_pressed
	signal extra_pressed
	## Widest an action label may draw before it would be squeezed.
	const LABEL_ROOM := 320.0
	var title := "":
		set(value):
			if title != value:
				title = value
				queue_redraw()
	var back_label := "Back":
		set(value):
			if back_label != value:
				back_label = value
				queue_redraw()
	var accept_label := "OK":
		set(value):
			if accept_label != value:
				accept_label = value
				queue_redraw()
	## The optional third action, drawn before OK. It is hidden while the label is empty.
	var extra_label := "":
		set(value):
			if extra_label != value:
				extra_label = value
				queue_redraw()
	var extra_key: Key = KEY_R:
		set(value):
			extra_key = value
			queue_redraw()
	var extra_button: JoyButton = JOY_BUTTON_Y:
		set(value):
			extra_button = value
			queue_redraw()
	var back_enabled := true:
		set(value):
			if back_enabled != value:
				back_enabled = value
				queue_redraw()
	var accept_enabled := true:
		set(value):
			if accept_enabled != value:
				accept_enabled = value
				queue_redraw()
	## When set, the bar answers Esc/B, Enter/A and the extra key itself, after focused controls
	## have had their turn. The menus leave this off because they route those keys themselves.
	var handles_input := false
	## Distance from each side of the bar to the safe area, in bar pixels.
	var inset_left := 0.0
	var inset_right := 0.0
	var uses_pad := false
	var retro := false
	var _left := Rect2()
	var _right := Rect2()
	var _extra := Rect2()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		z_index = 2

	func set_retro(value: bool) -> void:
		retro = value
		queue_redraw()

	## Pins the bar to the bottom of safe and stretches it across area. Both rects are in the
	## parent's coordinates; the band reaches down to the bottom of area to cover any inset.
	func fit(area: Rect2, safe: Rect2) -> void:
		var top := minf(safe.end.y, area.end.y) - BAR_HEIGHT
		position = Vector2(area.position.x, top)
		size = Vector2(area.size.x, maxf(BAR_HEIGHT, area.end.y - top))
		inset_left = maxf(0.0, safe.position.x - area.position.x)
		inset_right = maxf(0.0, area.end.x - safe.end.x)
		queue_redraw()

	func _input(event: InputEvent) -> void:
		var pad := uses_pad
		if event is InputEventJoypadButton:
			pad = true
		elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			pad = true
		elif event is InputEventKey or event is InputEventMouseButton:
			pad = false
		if pad != uses_pad:
			uses_pad = pad
			queue_redraw()

	func _unhandled_input(event: InputEvent) -> void:
		if not handles_input or not is_visible_in_tree():
			return
		var key := event as InputEventKey
		if key != null and (key.echo or not key.pressed):
			return
		var button := event as InputEventJoypadButton
		var pressed_button := button.button_index if button != null and button.pressed else JOY_BUTTON_INVALID
		if not extra_label.is_empty() and (pressed_button == extra_button
				or (key != null and key.keycode == extra_key)):
			get_viewport().set_input_as_handled()
			extra_pressed.emit()
		elif back_enabled and (event.is_action_pressed("ui_cancel") or pressed_button == JOY_BUTTON_B):
			get_viewport().set_input_as_handled()
			back_pressed.emit()
		elif accept_enabled and (event.is_action_pressed("ui_accept") or pressed_button == JOY_BUTTON_A):
			get_viewport().set_input_as_handled()
			accept_pressed.emit()

	func _has_point(point: Vector2) -> bool:
		return _left.has_point(point) or _right.has_point(point) or _extra.has_point(point)

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
			return
		if _left.has_point(click.position):
			accept_event()
			back_pressed.emit()
		elif _extra.has_point(click.position):
			accept_event()
			extra_pressed.emit()
		elif _right.has_point(click.position):
			accept_event()
			accept_pressed.emit()

	func _font(weight: int, italic := false) -> Font:
		return Pen.pixel_font() if retro else Pen.font(weight, italic)

	## The font and size for an action label. In Retro Arcade the pixel font draws only at
	## RETRO_PIXELS, where its letters keep their gaps; a label with numbers, or one too long for its
	## plate at that size, uses heavy Nunito at the standard size instead.
	func _label_style(text: String, pixels: int) -> Array:
		if retro and Pen.pixel_reads(text) and Pen.text_width(Pen.pixel_font(), text, RETRO_PIXELS) <= LABEL_ROOM:
			return [Pen.pixel_font(), RETRO_PIXELS]
		return [Pen.font(900), pixels]

	func _draw() -> void:
		var band := Rect2(Vector2.ZERO, size)
		var row := Rect2(0.0, 0.0, size.x, BAR_HEIGHT)
		if retro:
			draw_rect(band, Color(RETRO_INK, 0.88))
			draw_rect(Rect2(0.0, 0.0, size.x, 4.0), Color("#406988"))
		else:
			draw_rect(band, BAR)
			draw_rect(Rect2(0.0, 0.0, size.x, 2.0), Color(1.0, 1.0, 1.0, 0.16))
		var plate_top := 6.0
		var plate_height := BAR_HEIGHT - 12.0
		var mid := plate_top + plate_height * 0.5
		var slant := 16.0
		_left = Rect2()
		_right = Rect2()
		_extra = Rect2()
		var left_end := inset_left
		if back_enabled:
			var glyph := "B" if uses_pad else "Esc"
			var style := _label_style(back_label, 21)
			var width := 18.0 + 30.0 + Pen.text_width(style[0], back_label, style[1]) + 10.0 + _glyph_width(glyph) + 22.0
			left_end = inset_left + width
			_left = Rect2(0.0, plate_top - 4.0, left_end + slant, plate_height + 8.0)
			_plate(PackedVector2Array([Vector2(-4.0, plate_top), Vector2(left_end + slant, plate_top),
				Vector2(left_end, plate_top + plate_height), Vector2(-4.0, plate_top + plate_height)]))
			var x := inset_left + 18.0
			_arrow(Vector2(x, mid), 11.0)
			x += 30.0
			x += Pen.label(self, style[0], back_label, Rect2(x, plate_top, LABEL_ROOM, plate_height), style[1], YELLOW,
				0.0, 0.0)
			_glyph(Vector2(x + 10.0, mid), glyph)
		var actions: Array[Array] = []
		if not extra_label.is_empty():
			actions.append([_pad_name(extra_button) if uses_pad else _key_name(extra_key), extra_label, true])
		if accept_enabled:
			actions.append(["A" if uses_pad else "Enter", accept_label, false])
		var right_start := size.x - inset_right
		if not actions.is_empty():
			var width := 18.0
			for action in actions:
				var style := _label_style(action[1], 23)
				width += _glyph_width(action[0]) + 10.0 + Pen.text_width(style[0], action[1], style[1]) + 22.0
			right_start = size.x - inset_right - width
			_plate(PackedVector2Array([Vector2(right_start, plate_top), Vector2(size.x + 4.0, plate_top),
				Vector2(size.x + 4.0, plate_top + plate_height), Vector2(right_start - slant, plate_top + plate_height)]))
			var x := right_start + 18.0
			for index in actions.size():
				var action: Array = actions[index]
				var start := x
				_glyph(Vector2(x, mid), action[0])
				x += _glyph_width(action[0]) + 10.0
				var style := _label_style(action[1], 23)
				x += Pen.label(self, style[0], action[1], Rect2(x, plate_top, LABEL_ROOM, plate_height), style[1],
					YELLOW, 0.0, 0.0)
				x += 22.0
				# The first action's hit area takes in the slanted edge; the last runs off the bar.
				var from := right_start - slant if index == 0 else start - 11.0
				var to := size.x if index == actions.size() - 1 else x - 11.0
				var hit := Rect2(from, plate_top - 4.0, to - from, plate_height + 8.0)
				if action[2]:
					_extra = hit
				else:
					_right = hit
		_checkers(left_end + slant + 8.0, 1.0, row)
		_checkers(right_start - slant - 8.0, -1.0, row)
		if not title.is_empty():
			var room := Rect2(left_end + slant + 24.0, 0.0, right_start - left_end - slant * 2.0 - 48.0, BAR_HEIGHT)
			var title_font := _font(900, true)
			var title_pixels := RETRO_PIXELS if retro else 25
			# A title too long for the pixel font at its legible size, or one with numbers, switches to Nunito.
			var too_wide := Pen.text_width(title_font, title, title_pixels) > room.size.x
			if retro and (too_wide or not Pen.pixel_reads(title)):
				title_font = Pen.font(900, true)
				title_pixels = 25
			Pen.label(self, title_font, title, room, title_pixels, Color.WHITE, 0.0 if retro else 2.0)

	func _plate(points: PackedVector2Array) -> void:
		draw_colored_polygon(points, RETRO_INK if retro else PLATE)
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, Color("#406988") if retro else Color(1.0, 1.0, 1.0, 0.26), 2.0, not retro)

	func _checkers(from_x: float, direction: float, row: Rect2) -> void:
		var square := 9.0
		var top := row.get_center().y - square
		for column in 14:
			var fade := 1.0 - column / 14.0
			for line in 2:
				if (column + line) % 2 == 0:
					var x := from_x + direction * column * square - (square if direction < 0.0 else 0.0)
					draw_rect(Rect2(x, top + line * square, square, square), Color(0.0, 0.02, 0.12, 0.42 * fade))

	func _arrow(tip: Vector2, half: float) -> void:
		var points := PackedVector2Array([tip, tip + Vector2(half * 1.2, -half), tip + Vector2(half * 1.2, -half * 0.45),
			tip + Vector2(half * 2.2, -half * 0.45), tip + Vector2(half * 2.2, half * 0.45),
			tip + Vector2(half * 1.2, half * 0.45), tip + Vector2(half * 1.2, half)])
		draw_colored_polygon(points, YELLOW)
		if not retro:
			points.append(points[0])
			draw_polyline(points, YELLOW, 1.0, true)

	static func _key_name(key: Key) -> String:
		match key:
			KEY_ESCAPE:
				return "Esc"
			KEY_ENTER, KEY_KP_ENTER:
				return "Enter"
		return OS.get_keycode_string(key)

	static func _pad_name(button: JoyButton) -> String:
		match button:
			JOY_BUTTON_A:
				return "A"
			JOY_BUTTON_B:
				return "B"
			JOY_BUTTON_X:
				return "X"
			JOY_BUTTON_Y:
				return "Y"
			JOY_BUTTON_LEFT_SHOULDER:
				return "LB"
			JOY_BUTTON_RIGHT_SHOULDER:
				return "RB"
			JOY_BUTTON_START:
				return "Start"
			JOY_BUTTON_BACK:
				return "Back"
		return str(button)

	func _glyph_width(key: String) -> float:
		return Pen.key_cap_width(key, uses_pad)

	## A face button on a controller, or a key cap for keyboard players; at is the left-centre point.
	func _glyph(at: Vector2, key: String) -> void:
		Pen.key_cap(self, at, key, uses_pad, retro)


## A control binding drawn as key caps or controller buttons, such as "W / S" or "Space or Q".
## " / " and " or " separate the keys and are drawn as plain words between them; a lone "/" is a
## key of its own.
class Keys extends Control:
	var binding := "":
		set(value):
			binding = value
			queue_redraw()
	## Draws controller buttons instead of key caps.
	var pad := false
	var retro := false
	## Size of the key names; the caps scale with it.
	var pixels := 18
	## 0 starts the keys at the left edge, 0.5 centres them and 1 ends them at the right edge.
	var align := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func set_retro(value: bool) -> void:
		retro = value
		queue_redraw()

	## The binding as [text, is_key] pairs in reading order.
	func parts() -> Array:
		var result := []
		for choice in binding.split(" or "):
			if not result.is_empty():
				result.append(["or", false])
			var keys := choice.split(" / ")
			for index in keys.size():
				if index > 0:
					result.append(["/", false])
				result.append([keys[index], true])
		return result

	func content_width() -> float:
		var total := 0.0
		for part: Array in parts():
			if total > 0.0:
				total += _gap()
			total += _part_width(part)
		return total

	func _gap() -> float:
		return 8.0 * pixels / 14.0

	## The size of the words between the keys, "or" and "/": the same as the key names.
	func _word_pixels() -> int:
		return pixels

	func _part_width(part: Array) -> float:
		if part[1]:
			return Pen.key_cap_width(part[0], pad, pixels)
		return Pen.text_width(Pen.font(800), part[0], _word_pixels())

	func _draw() -> void:
		var x := (size.x - content_width()) * align
		var mid := size.y * 0.5
		for part: Array in parts():
			var width := _part_width(part)
			if part[1]:
				Pen.key_cap(self, Vector2(x, mid), part[0], pad, retro, pixels)
			else:
				Pen.label(self, Pen.font(800), part[0], Rect2(x - 2.0, 0.0, width + 4.0, size.y), _word_pixels(),
					Color(1.0, 1.0, 1.0, 0.85), 1.5)
			x += width + _gap()


## The menu backdrop: the shader gradient with drifting emblems. It crossfades to purple for
## course selection.
class Backdrop extends ColorRect:
	var _material := ShaderMaterial.new()
	var _purple := 0.0
	var _tween: Tween
	var _retro_material: Material

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		color = Color("#0d63e0")
		_material.shader = BACKDROP_SHADER
		material = _material
		resized.connect(_sync_size)

	func _sync_size() -> void:
		_material.set_shader_parameter("rect_size", size)

	func set_purple(enabled: bool, animate := true) -> void:
		var goal := 1.0 if enabled else 0.0
		if is_equal_approx(goal, _purple):
			return
		if _tween:
			_tween.kill()
		if animate and is_inside_tree():
			_tween = create_tween()
			_tween.tween_method(_set_purple, _purple, goal, 0.3).set_trans(Tween.TRANS_SINE)
		else:
			_set_purple(goal)

	func _set_purple(value: float) -> void:
		_purple = value
		_material.set_shader_parameter("purple", value)

	func use_retro(retro_material: Material) -> void:
		_retro_material = retro_material
		material = retro_material if retro_material else _material


## Page and tile motion.
class Motion:
	## Pops nodes in one after another with a springy scale.
	static func pop_in(nodes: Array, delay := 0.0) -> void:
		var index := 0
		for node: Control in nodes:
			if not is_instance_valid(node):
				continue
			node.pivot_offset = node.size * 0.5
			node.scale = Vector2.ONE * 0.6
			node.modulate.a = 0.0
			var start := delay + POP_STAGGER * index
			var tween := node.create_tween().set_parallel()
			tween.tween_property(node, "scale", Vector2.ONE, POP_TIME).set_delay(start) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(node, "modulate:a", 1.0, 0.12).set_delay(start)
			index += 1

	## Slides a page in from the side it was pushed from, distance across, which is a whole frame so
	## the page arrives from off screen; direction is 1 for forward, -1 for back.
	static func page_in(node: Control, direction: int, distance: float) -> void:
		node.position.x = distance * direction
		_page_tween(node).tween_property(node, "position:x", 0.0, PAGE_TIME)

	## Pushes a page out the other side, distance across, and frees it.
	static func page_out(node: Control, direction: int, distance: float) -> void:
		var tween := _page_tween(node)
		tween.tween_property(node, "position:x", -distance * direction, PAGE_TIME)
		tween.tween_callback(node.queue_free)

	## A fresh slide for a page, cancelling the one it may still be in, so a page pushed out
	## mid-arrival does not also keep sliding home.
	static func _page_tween(node: Control) -> Tween:
		var running: Tween = node.get_meta(&"page_tween") if node.has_meta(&"page_tween") else null
		if running and running.is_valid():
			running.kill()
		var tween := node.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		node.set_meta(&"page_tween", tween)
		return tween

	## Squashes a pressed button and springs it back on release.
	static func squash(node: Control, down: bool) -> void:
		if not node.is_inside_tree():
			return
		node.pivot_offset = node.size * 0.5
		var tween := node.create_tween()
		if down:
			tween.tween_property(node, "scale", Vector2.ONE * PRESS_SCALE, 0.06) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			tween.tween_property(node, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Panel styles.
class Styles:
	## Translucent white glass with a white rim.
	static func glass(radius := 14, border := 3) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = GLASS
		style.border_color = Color(1.0, 1.0, 1.0, 0.9)
		style.set_border_width_all(border)
		style.set_corner_radius_all(radius)
		style.corner_detail = 8
		style.anti_aliasing = true
		style.shadow_color = Color(0.0, 0.02, 0.16, 0.22)
		style.shadow_size = 10
		style.shadow_offset = Vector2(0.0, 6.0)
		return style

	## The dark frame behind picker columns.
	static func frame(radius := 18, border := 2) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = FRAME
		style.border_color = Color(1.0, 1.0, 1.0, 0.16)
		style.set_border_width_all(border)
		style.set_corner_radius_all(radius)
		style.corner_detail = 8
		style.anti_aliasing = true
		return style
