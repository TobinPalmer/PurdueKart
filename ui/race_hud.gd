extends RefCounted
## Procedural race HUD widgets: the item rings and their roulette, the coin and
## lap strip, the place numeral, race banners, the race clock and the boost lane
## cue. Every shape is drawn in code and item art comes from the shared icon
## atlas through RetroSprites. Widgets hold a display font and a retro font so
## the Retro Arcade skin can switch without rebuilding the HUD. The retro font only
## letters large text without digits; numbers keep the display font in every skin.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const HeldItem := preload("res://racing/held_item.gd")
const RetroSprites := preload("res://ui/retro_sprites.gd")

const OUTLINE := Color("#1b1b2a")
const SHADOW := Color(0.02, 0.02, 0.08, 0.5)
const PLATE := Color(0.0, 0.0, 0.0, 0.45)
const COIN_GOLD := Color("#ffd23f")
const DANGER := Color("#ff4b5c")
## The Time Trial split's green when ahead of the best run and red when behind it, as in MK8D.
const AHEAD := Color("#3ad070")
const BEHIND := Color("#ff4a4a")
const TRAIL_GLOW := Color("#7ff6ff")
## Glyphs filled with these key colors pick up the gradient material.
const KEY_FILL := Color(1.0, 0.0, 1.0)
const KEY_SUFFIX := Color(1.0, 0.0, 0.5)
## Top and bottom of the place numeral gradient for 1st through 12th.
const PLACE_COLORS := [
	[Color("#fff36b"), Color("#ffb300")],
	[Color("#f2f6ff"), Color("#9fb2c8")],
	[Color("#ffd09a"), Color("#d9772b")],
	[Color("#b4ff6b"), Color("#3fae2a")],
	[Color("#6bf0ff"), Color("#1f8fd6")],
	[Color("#8fa8ff"), Color("#3a55d6")],
	[Color("#c49bff"), Color("#6a3fd0")],
	[Color("#e59bff"), Color("#9b32c4")],
	[Color("#ff9be6"), Color("#c42f9b")],
	[Color("#ff9bc0"), Color("#cc2f63")],
	[Color("#ff9d8c"), Color("#cf3a2a")],
	[Color("#ff6b6b"), Color("#c41f1f")],
]
const COUNT_COLORS := {
	"3": [Color("#ffb08a"), Color("#e8261e")],
	"2": [Color("#ffe08a"), Color("#f08a12")],
	"1": [Color("#fffaa0"), Color("#f2c200")],
}
const GO_COLORS := [Color("#f6ff6e"), Color("#1fbf3a")]
const FINISH_COLORS := [Color("#ffffff"), Color("#ffbe12")]
const WHITE_COLORS := [Color("#ffffff"), Color("#ffffff")]
const FINAL_LAP_PLATE := [Color("#e8322b"), Color("#ff9a1f")]
## Yellow-to-amber lettering on the FINAL LAP plate, inside a white rim and a dark outline.
const FINAL_LAP_TEXT := [Color("#fff27a"), Color("#ffb000")]
## Icons the item roulette cycles through before it lands on the real item.
const REEL_ROLES := [
	ItemCatalog.Role.BOOST, ItemCatalog.Role.TRAP, ItemCatalog.Role.RICOCHET, ItemCatalog.Role.SEEKER,
	ItemCatalog.Role.BLAST, ItemCatalog.Role.IMMUNITY, ItemCatalog.Role.OBSCURE, ItemCatalog.Role.RAPID_FIRE,
	ItemCatalog.Role.TOKEN, ItemCatalog.Role.STEAL, ItemCatalog.Role.HOP, ItemCatalog.Role.LEADER_SEEKER,
	ItemCatalog.Role.GLOBAL_SLOW, ItemCatalog.Role.BITE, ItemCatalog.Role.SWEEP, ItemCatalog.Role.RETURN_THROW,
]
const GRADIENT_SHADER := """
shader_type canvas_item;

// Glyphs drawn in a key color take a vertical gradient. The magenta key uses
// range_a and the half-blue key uses range_b, so a numeral and its suffix each
// span the whole gradient. Outlines and shadows keep their own colors.
uniform vec4 top_color : source_color = vec4(1.0);
uniform vec4 bottom_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec2 range_a = vec2(0.0, 100.0);
uniform vec2 range_b = vec2(0.0, 100.0);
uniform float bands = 0.0;
varying vec2 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 key = COLOR.rgb;
	if (key.r > 0.97 && key.g < 0.03 && key.b > 0.3) {
		vec2 span = key.b > 0.75 ? range_a : range_b;
		float t = clamp((local_position.y - span.x) / max(span.y - span.x, 1.0), 0.0, 1.0);
		float smooth_fill = step(bands, 0.5);
		if (bands > 0.5) {
			t = min(floor(t * bands), bands - 1.0) / max(bands - 1.0, 1.0);
		}
		vec3 fill = mix(top_color.rgb, bottom_color.rgb, t);
		fill = mix(fill, vec3(1.0), (1.0 - smoothstep(0.0, 0.2, t)) * 0.3 * smooth_fill);
		COLOR.rgb = fill;
	}
}
"""


## Shared drawing helpers for the HUD widgets.
class Ink:
	## The most ease_back reaches on its way to 1, about 58% of the way in.
	const BACK_PEAK := 1.1
	static var _shader: Shader

	static func gradient_material(top: Color, bottom: Color) -> ShaderMaterial:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = GRADIENT_SHADER
		var made := ShaderMaterial.new()
		made.shader = _shader
		set_gradient(made, top, bottom, 0)
		return made

	static func set_gradient(target: ShaderMaterial, top: Color, bottom: Color, bands: int) -> void:
		target.set_shader_parameter("top_color", top)
		target.set_shader_parameter("bottom_color", bottom)
		target.set_shader_parameter("bands", float(bands))

	static func set_ranges(target: ShaderMaterial, fill: Vector2, suffix: Vector2) -> void:
		target.set_shader_parameter("range_a", fill)
		target.set_shader_parameter("range_b", suffix)

	## The outline size that shows about px pixels of rim on each side of a glyph.
	static func stroke(px: float) -> int:
		return maxi(0, roundi(px * 4.0))

	## Text in layers: a drop shadow, a dark rim, an optional white rim inside it, then the fill.
	## Font outlines only stroke the contour, so the shadow also draws a filled copy.
	static func layered(canvas: CanvasItem, font: Font, at: Vector2, text: String, pixels: int, fill: Color,
			dark: int, white: int, shadow: Vector2, alpha := 1.0) -> void:
		if shadow != Vector2.ZERO:
			var shade := Color(SHADOW, SHADOW.a * alpha)
			var drop := at + shadow
			if dark > 0:
				canvas.draw_string_outline(font, drop, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, dark, shade)
			canvas.draw_string(font, drop, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, shade)
		if dark > 0:
			canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, dark,
				Color(OUTLINE, alpha))
		if white > 0:
			canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, white,
				Color(1.0, 1.0, 1.0, alpha))
		canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(fill, fill.a * alpha))

	## A plate with stepped corners for the Retro Arcade skin.
	static func pixel_plate(canvas: CanvasItem, box: Rect2, color: Color, step: float) -> void:
		canvas.draw_rect(Rect2(box.position + Vector2(0.0, step * 2.0), box.size - Vector2(0.0, step * 4.0)), color)
		canvas.draw_rect(Rect2(box.position + Vector2(step, step), Vector2(box.size.x - step * 2.0, step)), color)
		canvas.draw_rect(Rect2(box.position + Vector2(step, box.size.y - step * 2.0),
			Vector2(box.size.x - step * 2.0, step)), color)
		canvas.draw_rect(Rect2(box.position + Vector2(step * 2.0, 0.0), Vector2(box.size.x - step * 4.0, step)), color)
		canvas.draw_rect(Rect2(box.position + Vector2(step * 2.0, box.size.y - step),
			Vector2(box.size.x - step * 4.0, step)), color)

	static func star(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for index in 10:
			var radius := outer if index % 2 == 0 else inner
			points.append(center + Vector2.from_angle(-PI / 2.0 + index * PI / 5.0) * radius)
		return points

	static func ordinal_suffix(place: int) -> String:
		var suffix := "th"
		if place % 100 < 11 or place % 100 > 13:
			match place % 10:
				1: suffix = "st"
				2: suffix = "nd"
				3: suffix = "rd"
		return suffix

	static func ease_out(t: float) -> float:
		var u := 1.0 - clampf(t, 0.0, 1.0)
		return 1.0 - u * u * u

	static func quart_out(t: float) -> float:
		var u := 1.0 - clampf(t, 0.0, 1.0)
		return 1.0 - u * u * u * u

	static func ease_in(t: float) -> float:
		var u := clampf(t, 0.0, 1.0)
		return u * u * u

	## Godot's TRANS_BACK with EASE_OUT: overshoots, then settles on 1.
	static func ease_back(t: float) -> float:
		var u := clampf(t, 0.0, 1.0) - 1.0
		return 1.0 + u * u * (2.70158 * u + 1.70158)

	static func ease_in_out(t: float) -> float:
		var u := clampf(t, 0.0, 1.0)
		return 4.0 * u * u * u if u < 0.5 else 1.0 - pow(-2.0 * u + 2.0, 3.0) * 0.5

	## Advance a one-shot timer that is negative while idle and returns to idle after length seconds.
	static func advance(value: float, delta: float, length: float) -> float:
		if value < 0.0:
			return value
		value += delta
		return value if value < length else -1.0


## Base for HUD widgets. Reveal and fade change the drawing and alpha, never the
## node position, because the race layout owns node positions.
class HudWidget extends Control:
	## Smallest size the retro font letters text at. Below it Pixelify's C closes into an O,
	## and at any size its 5 reads as an S, so small text and numbers keep the display font.
	const PIXEL_FONT_MIN := 33
	var retro := false:
		set(value):
			if retro == value:
				return
			retro = value
			_skin_changed()
			queue_redraw()
	var font: Font
	var retro_font: Font
	## 0 hides the widget off to reveal_offset; 1 shows it in place.
	var reveal := 1.0:
		set(value):
			reveal = value
			_apply_alpha()
			queue_redraw()
	## Multiplies the widget alpha, for example while the finish sequence clears the screen.
	var fade := 1.0:
		set(value):
			fade = value
			_apply_alpha()
	var reveal_offset := Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _apply_alpha() -> void:
		modulate.a = clampf(reveal * 1.6, 0.0, 1.0) * clampf(fade, 0.0, 1.0)

	func _skin_changed() -> void:
		pass

	## True when text at pixels reads clearly in the pixel font: PIXEL_FONT_MIN or larger,
	## with no digits.
	static func pixel_legible(text: String, pixels: int) -> bool:
		if pixels < PIXEL_FONT_MIN:
			return false
		for index in text.length():
			var code := text.unicode_at(index)
			if code >= 48 and code <= 57:
				return false
		return true

	## The face for text at pixels: the retro font in the retro skin when the text is
	## pixel_legible, else the display font, so places, laps, coins and times stay in Nunito.
	func face_for(text: String, pixels: int) -> Font:
		return retro_font if retro and retro_font != null and pixel_legible(text, pixels) else font

	func reveal_shift() -> Vector2:
		return reveal_offset * (1.0 - reveal)


## A round item slot with a slot-machine roulette. It stays hidden while empty,
## shows extra charges as extra icons, and traces the time left on timed items
## around its ring.
class ItemRing extends HudWidget:
	const FAST_STEPS := 15
	const FAST_STEP := 0.055
	const SLOW_STEPS := [0.08, 0.12, 0.18]
	const REEL_STEPS := 18
	## Fifteen fast steps, then three slowing steps onto the item: about 1.2 seconds.
	const SPIN_TIME := 1.205
	const POP_TIME := 0.18
	const HIDE_TIME := 0.14
	const LAND_TIME := 0.25
	const SETTLE_TIME := 0.18
	const OUT_TIME := 0.12
	const SLIDE_TIME := 0.22
	const PAIR := [Vector2(-0.17, -0.13), Vector2(0.17, 0.13)]
	const TRIO := [Vector2(0.0, -0.19), Vector2(-0.19, 0.12), Vector2(0.19, 0.12)]
	## The glossy well behind the icon, from its lit centre to its edge.
	const DISC_CENTER := Color("#3a3f48eb")
	const DISC_EDGE := Color("#0d0f14f2")
	## Peak strength of the white glow behind the icon, which lifts dark items (tire,
	## bomb, hound) off the dark disc.
	const GLOW_ALPHA := 0.35
	## Share of an icon cell that its art fills, so icon_side can size the art itself.
	const ICON_ART_FILL := 0.83

	var ring_color := Color.WHITE:
		set(value):
			ring_color = value
			queue_redraw()
	## True while the driver trails this item behind the kart.
	var trailing := false:
		set(value):
			if trailing != value:
				trailing = value
				_wake()
	var item := ""
	var charges := 0
	## The resting item icon. The roulette never replaces it, so checks see the real item.
	var texture: Texture2D
	## The item button prompt for this driver's device.
	var control := ""
	var _single: Texture2D
	var _stacked := false
	var _use_time := 0.0
	var _use_peak := 0.0
	var _presence := 0.0
	var _showing := false
	var _spin := -1.0
	var _land := -1.0
	var _settle := -1.0
	var _slide := -1.0
	var _slide_from := Vector2.ZERO
	var _slide_scale := 0.6
	var _out := -1.0
	var _out_texture: Texture2D
	var _reel: Array[Texture2D] = []
	var _rng := RandomNumberGenerator.new()
	var _clock := 0.0
	var _disc := PackedVector2Array()
	var _disc_uv := PackedVector2Array()
	var _gloss := PackedVector2Array()
	var _gloss_colors := PackedColorArray()
	static var _interior: GradientTexture2D
	static var _glow: GradientTexture2D

	func _ready() -> void:
		_rng.randomize()
		set_process(false)
		_build_geometry()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_build_geometry()

	func _skin_changed() -> void:
		_refresh_icons()
		if _spin >= 0.0:
			_spin = -1.0

	func outer_radius() -> float:
		return minf(size.x, size.y) * 0.5 - 1.0

	func ring_width() -> float:
		return clampf(roundf(outer_radius() * 0.13), 3.0, 7.0)

	func inner_radius() -> float:
		return outer_radius() - ring_width()

	## The icon cell's edge, sized so the item art spans three quarters of the disc.
	func icon_side() -> float:
		var side := inner_radius() * 1.5 / ICON_ART_FILL
		if retro:
			side = maxf(RetroSprites.CELL_SIZE, floorf(side / RetroSprites.CELL_SIZE) * RetroSprites.CELL_SIZE)
		return side

	## Show an item. A newly granted item rolls through the roulette when animate is true.
	func set_item(value: String, count: int, use_time := 0.0, animate := true) -> void:
		# A use window opening on the item already shown means the driver used it.
		var put_to_use := use_time > 0.0 and _use_time <= 0.0 and value == item and not value.is_empty()
		_use_time = maxf(use_time, 0.0)
		_use_peak = maxf(_use_peak, _use_time) if _use_time > 0.0 else 0.0
		if value == item:
			if count != charges:
				if count < charges and not value.is_empty() and animate:
					# A charge went out: settle any roulette and pop the used piece.
					_stop_spin()
					_out_texture = _single
					_out = 0.0
				charges = count
				_refresh_accessibility()
				_wake()
			elif _use_time > 0.0:
				if put_to_use:
					# Used without spending a charge, as a Turbo Relay's first press is: settle
					# any roulette on the item just the same.
					_stop_spin()
				_wake()
			return
		var previous := _resting_texture()
		var had_item := not item.is_empty()
		item = value
		charges = count
		_refresh_icons()
		_spin = -1.0
		_land = -1.0
		_settle = -1.0
		_slide = -1.0
		if value.is_empty():
			_showing = false
			if had_item and animate and previous != null:
				_out_texture = previous
				_out = 0.0
			else:
				_out = -1.0
				_presence = 0.0
		else:
			_showing = true
			_out = -1.0
			if animate:
				_start_spin()
			else:
				_presence = 1.0
		_refresh_accessibility()
		_wake()

	## Slide an item in from the second slot instead of rolling the roulette.
	## from is the second slot's center relative to this ring's center.
	func promote(value: String, count: int, use_time: float, from: Vector2, from_scale: float) -> void:
		var previous := _resting_texture()
		var had_item := not item.is_empty()
		item = value
		charges = count
		_use_time = maxf(use_time, 0.0)
		_use_peak = _use_time
		_refresh_icons()
		_spin = -1.0
		_land = -1.0
		_settle = -1.0
		_out_texture = previous
		_out = 0.0 if had_item and previous != null else -1.0
		_slide = 0.0
		_slide_from = from
		_slide_scale = from_scale
		_showing = true
		_presence = 1.0
		_refresh_accessibility()
		_wake()

	## Empty the slot without the use animation, when its item moved to the other slot.
	func clear_quietly() -> void:
		set_item("", 0, 0.0, false)

	func rolling() -> bool:
		return _spin >= 0.0

	func _stop_spin() -> void:
		if _spin >= 0.0:
			_spin = -1.0
			_land = -1.0
			_settle = -1.0

	func _refresh_accessibility() -> void:
		accessibility_name = "" if item.is_empty() else ItemCatalog.get_display_name(item)

	func _refresh_icons() -> void:
		var role := ItemCatalog.get_role(item)
		texture = RetroSprites.item_icon(retro, role, item)
		_stacked = HeldItem.STACK_CELLS.has(item)
		_single = RetroSprites.item_icon(retro, role) if _stacked else texture
		queue_redraw()

	func _resting_texture() -> Texture2D:
		return _single if _stacked and charges < 3 else texture

	func _start_spin() -> void:
		_reel.resize(REEL_STEPS + 1)
		var previous := -1
		var final_role := ItemCatalog.get_role(item)
		for index in REEL_STEPS:
			var pick := _rng.randi_range(0, REEL_ROLES.size() - 1)
			while pick == previous or (index == REEL_STEPS - 1 and REEL_ROLES[pick] == final_role):
				pick = (pick + 1) % REEL_ROLES.size()
			previous = pick
			_reel[index] = RetroSprites.item_icon(retro, REEL_ROLES[pick])
		_reel[REEL_STEPS] = _resting_texture()
		_spin = 0.0

	static func _step_length(index: int) -> float:
		if index < FAST_STEPS:
			return FAST_STEP
		return SLOW_STEPS[mini(index - FAST_STEPS, SLOW_STEPS.size() - 1)]

	## How far the reel has rolled, in icons, and the length of the current step.
	func _travel() -> Vector2:
		var left := _spin
		for index in REEL_STEPS:
			var length := _step_length(index)
			if left < length:
				var fraction := left / length
				if index == REEL_STEPS - 1:
					fraction = 1.0 - pow(1.0 - fraction, 1.5)
				return Vector2(index + fraction, length)
			left -= length
		return Vector2(REEL_STEPS, 1.0)

	func _wake() -> void:
		set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		_clock += delta
		if _spin >= 0.0:
			_spin += delta
			if _spin >= SPIN_TIME:
				_spin = -1.0
				_land = 0.0
				_settle = 0.0
		else:
			_land = Ink.advance(_land, delta, LAND_TIME)
			_settle = Ink.advance(_settle, delta, SETTLE_TIME)
		_slide = Ink.advance(_slide, delta, SLIDE_TIME)
		_out = Ink.advance(_out, delta, OUT_TIME)
		if _showing:
			_presence = move_toward(_presence, 1.0, delta / POP_TIME)
		elif _out < 0.0:
			_presence = move_toward(_presence, 0.0, delta / HIDE_TIME)
		queue_redraw()
		var settled := _presence == (1.0 if _showing else 0.0)
		set_process(_spin >= 0.0 or _land >= 0.0 or _settle >= 0.0 or _slide >= 0.0 or _out >= 0.0
			or not settled or _use_time > 0.0 or trailing)

	func _build_geometry() -> void:
		var center := size * 0.5
		var inner := inner_radius()
		_disc.resize(48)
		_disc_uv.resize(48)
		for index in 48:
			var direction := Vector2.from_angle(TAU * index / 48.0)
			_disc[index] = center + direction * (inner + 0.6)
			_disc_uv[index] = Vector2(0.5, 0.5) + direction * 0.5
		_gloss.clear()
		_gloss_colors.clear()
		var steps := 18
		for index in steps + 1:
			var angle := lerpf(PI * 1.1, PI * 1.9, float(index) / steps)
			_gloss.append(center + Vector2.from_angle(angle) * inner * 0.93)
			_gloss_colors.append(Color(1.0, 1.0, 1.0, 0.16 * sin(PI * index / steps)))
		for index in steps + 1:
			var angle := lerpf(PI * 1.9, PI * 1.1, float(index) / steps)
			_gloss.append(center + Vector2(0.0, inner * 0.26) + Vector2.from_angle(angle) * inner * 0.84)
			_gloss_colors.append(Color(1.0, 1.0, 1.0, 0.0))
		queue_redraw()

	static func _interior_texture() -> GradientTexture2D:
		if _interior == null:
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 1.0])
			gradient.colors = PackedColorArray([DISC_CENTER, DISC_EDGE])
			_interior = GradientTexture2D.new()
			_interior.gradient = gradient
			_interior.fill = GradientTexture2D.FILL_RADIAL
			_interior.fill_from = Vector2(0.5, 0.4)
			_interior.fill_to = Vector2(0.5, 1.02)
			_interior.width = 128
			_interior.height = 128
		return _interior

	## A round white glow, GLOW_ALPHA across the middle where the art sits, gone by the disc's edge.
	static func _glow_texture() -> GradientTexture2D:
		if _glow == null:
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
			gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, GLOW_ALPHA), Color(1.0, 1.0, 1.0, GLOW_ALPHA * 0.8),
				Color(1.0, 1.0, 1.0, 0.0)])
			_glow = GradientTexture2D.new()
			_glow.gradient = gradient
			_glow.fill = GradientTexture2D.FILL_RADIAL
			_glow.fill_from = Vector2(0.5, 0.5)
			_glow.fill_to = Vector2(0.5, 0.0)
			_glow.width = 128
			_glow.height = 128
		return _glow

	func _ring_scale() -> float:
		if _showing:
			return Ink.ease_back(_presence)
		return _presence * _presence * (3.0 - 2.0 * _presence)

	func _draw() -> void:
		var shown := _ring_scale()
		if shown <= 0.002 and _out < 0.0:
			return
		shown = maxf(shown, 0.001)
		var center := size * 0.5
		draw_set_transform(reveal_shift() + center * (1.0 - shown), 0.0, Vector2.ONE * shown)
		if retro:
			_draw_retro_frame(center)
		else:
			_draw_frame(center)
		var side := icon_side()
		if _spin >= 0.0:
			_draw_reel(center, inner_radius(), side)
		elif texture != null:
			_draw_resting(center, side)
		if _out >= 0.0 and _out_texture != null:
			var u := _out / OUT_TIME
			_icon(_out_texture, center, side * lerpf(1.0, 1.3, Ink.ease_out(u)), Color(1.0, 1.0, 1.0, 1.0 - u))
		if retro:
			_draw_retro_rim(center)
		else:
			_draw_rim(center)
		draw_set_transform(Vector2.ZERO)

	func _draw_frame(center: Vector2) -> void:
		var outer := outer_radius()
		draw_circle(center + Vector2(0.0, outer * 0.06), outer + 1.5, Color(0.0, 0.0, 0.0, 0.3), true, -1.0, true)
		draw_colored_polygon(_disc, Color.WHITE, _disc_uv, _interior_texture())
		var inner := inner_radius()
		draw_texture_rect(_glow_texture(), Rect2(center - Vector2.ONE * inner, Vector2.ONE * inner * 2.0), false)
		draw_polygon(_gloss, _gloss_colors)

	func _rim_color() -> Color:
		var color := ring_color
		if trailing:
			color = color.lerp(TRAIL_GLOW, 0.55 + 0.35 * sin(_clock * 9.0))
		if _land >= 0.0:
			color = color.lerp(Color.WHITE, 1.0 - _land / LAND_TIME)
		return color

	func _draw_rim(center: Vector2) -> void:
		var outer := outer_radius()
		var width := ring_width()
		var middle := outer - width * 0.5
		draw_arc(center, outer, 0.0, TAU, 72, Color(OUTLINE, 0.6), 1.6, true)
		draw_arc(center, middle, 0.0, TAU, 72, _rim_color(), width, true)
		draw_arc(center, middle, PI * 1.12, PI * 1.88, 28, Color(1.0, 1.0, 1.0, 0.45), width * 0.34, true)
		draw_arc(center, outer - width, 0.0, TAU, 72, Color(0.0, 0.0, 0.0, 0.35), 1.2, true)
		if _use_time > 0.0 and _use_peak > 0.0:
			var left := clampf(_use_time / _use_peak, 0.0, 1.0)
			var pulse := 1.0 if left > 0.3 else 0.6 + 0.4 * sin(_clock * 18.0)
			draw_arc(center, middle, -PI / 2.0, -PI / 2.0 + TAU * left, 64, Color(COIN_GOLD, pulse), width * 0.55, true)
		if _land >= 0.0:
			var u := _land / LAND_TIME
			draw_arc(center, outer * lerpf(0.8, 1.35, Ink.ease_out(u)), 0.0, TAU, 72,
				Color(1.0, 1.0, 1.0, 0.9 * (1.0 - u)), maxf(1.5, width * (1.0 - u)), true)
		_draw_pips(center, middle, width)

	func _draw_retro_frame(center: Vector2) -> void:
		var outer := floorf(outer_radius())
		var box := Rect2(center - Vector2.ONE * outer, Vector2.ONE * outer * 2.0)
		Ink.pixel_plate(self, Rect2(box.position + Vector2(0.0, 3.0), box.size), Color("#050817bc"), 2.0)
		Ink.pixel_plate(self, box, ring_color, 2.0)
		var width := floorf(ring_width())
		Ink.pixel_plate(self, box.grow(-width), Color("#111a33f0"), 2.0)
		draw_rect(Rect2(box.position + Vector2(width + 4.0, width + 2.0), Vector2(box.size.x - width * 2.0 - 8.0, 2.0)),
			Color("#2c3c66"))

	func _draw_retro_rim(center: Vector2) -> void:
		var outer := floorf(outer_radius())
		var width := floorf(ring_width())
		var box := Rect2(center - Vector2.ONE * outer, Vector2.ONE * outer * 2.0)
		var color := ring_color
		if trailing and fmod(_clock, 0.3) < 0.15:
			color = TRAIL_GLOW
		if _land >= 0.0 and fmod(_land, 0.1) < 0.05:
			color = Color.WHITE
		draw_rect(Rect2(box.position + Vector2(width * 2.0, 0.0), Vector2(box.size.x - width * 4.0, width)), color)
		draw_rect(Rect2(box.position + Vector2(width * 2.0, box.size.y - width), Vector2(box.size.x - width * 4.0, width)),
			color)
		if _use_time > 0.0 and _use_peak > 0.0:
			var left := clampf(_use_time / _use_peak, 0.0, 1.0)
			draw_rect(Rect2(box.position + Vector2(width * 2.0, 0.0), Vector2((box.size.x - width * 4.0) * left, width)),
				COIN_GOLD)
		if _land >= 0.0:
			var grow := floorf(lerpf(2.0, outer * 0.35, _land / LAND_TIME) / 2.0) * 2.0
			draw_rect(box.grow(grow), Color(1.0, 1.0, 1.0, 1.0 - _land / LAND_TIME), false, 2.0)
		_draw_pips(center, outer - width * 0.5, width)

	## Gold dots for items with more charges than fit as icons.
	func _draw_pips(center: Vector2, radius: float, width: float) -> void:
		if _stacked or charges < 4 or texture == null or _spin >= 0.0:
			return
		var count := mini(charges, 8)
		var gap := 0.22
		var start := PI / 2.0 + gap * (count - 1) * 0.5
		var dot := maxf(2.0, width * 0.45)
		for index in count:
			var point := center + Vector2.from_angle(start - gap * index) * radius
			if retro:
				point = point.round()
				draw_rect(Rect2(point - Vector2.ONE * (dot + 1.0), Vector2.ONE * (dot + 1.0) * 2.0), OUTLINE)
				draw_rect(Rect2(point - Vector2.ONE * dot, Vector2.ONE * dot * 2.0), COIN_GOLD)
			else:
				draw_circle(point, dot + 1.2, OUTLINE, true, -1.0, true)
				draw_circle(point, dot, COIN_GOLD, true, -1.0, true)

	func _icon(icon: Texture2D, at: Vector2, side: float, tint: Color) -> void:
		if icon == null:
			return
		var corner := at - Vector2.ONE * side * 0.5
		if retro:
			corner = corner.round()
		draw_texture_rect(icon, Rect2(corner, Vector2.ONE * side), false, tint)

	func _draw_resting(center: Vector2, side: float) -> void:
		var scale_now := 1.0
		var at := center
		if _settle >= 0.0:
			scale_now = lerpf(1.25, 1.0, Ink.ease_back(_settle / SETTLE_TIME))
		elif _slide >= 0.0:
			var u := Ink.ease_out(_slide / SLIDE_TIME)
			at = center + _slide_from * (1.0 - u)
			scale_now = lerpf(_slide_scale, 1.0, u)
		var piece := side * scale_now
		if _stacked and charges < 3 and _single != null:
			if charges == 2:
				_icon(_single, at + PAIR[0] * piece, piece * 0.8, Color.WHITE)
				_icon(_single, at + PAIR[1] * piece, piece * 0.8, Color.WHITE)
			else:
				_icon(_single, at, piece, Color.WHITE)
		elif not _stacked and (charges == 2 or charges == 3):
			var cluster: Array = PAIR if charges == 2 else TRIO
			var small := piece * (0.8 if charges == 2 else 0.68)
			for offset: Vector2 in cluster:
				_icon(texture, at + offset * piece, small, Color.WHITE)
		else:
			_icon(texture, at, piece, Color.WHITE)

	func _draw_reel(center: Vector2, inner: float, side: float) -> void:
		var travel := _travel()
		if retro:
			# The pixel skin flips icons in place like an old arcade roulette.
			_icon(_reel[mini(roundi(travel.x), _reel.size() - 1)], center, side, Color.WHITE)
			return
		var blur := clampf((0.1 - travel.y) / 0.045, 0.0, 1.0)
		var spacing := side * 1.12
		var limit := inner * 0.94
		var stretch := Vector2(side, side * lerpf(1.0, 1.15, blur))
		# Icons stay nearly opaque at full speed so they read on the dark disc.
		var alpha := lerpf(1.0, 0.9, blur)
		var reach := limit / spacing + 1.0
		var first := maxi(0, floori(travel.x - reach))
		var last := mini(_reel.size() - 1, ceili(travel.x + reach))
		var top := center.y - limit
		var bottom := center.y + limit
		for index in range(first, last + 1):
			var y := (travel.x - index) * spacing
			var fade := 1.0 - smoothstep(limit * 0.45, limit + side * 0.3, absf(y))
			if fade <= 0.0:
				continue
			var at := center + Vector2(0.0, y)
			_draw_clipped(_reel[index], at, stretch, top, bottom, Color(1.0, 1.0, 1.0, fade * alpha))

	func _draw_clipped(icon: Texture2D, at: Vector2, extent: Vector2, top: float, bottom: float, tint: Color) -> void:
		if icon == null:
			return
		var rect := Rect2(at - extent * 0.5, extent)
		var y0 := maxf(rect.position.y, top)
		var y1 := minf(rect.end.y, bottom)
		if y1 <= y0:
			return
		var source := icon.get_size()
		var from := (y0 - rect.position.y) / extent.y
		var to := (y1 - rect.position.y) / extent.y
		draw_texture_rect_region(icon, Rect2(rect.position.x, y0, extent.x, y1 - y0),
			Rect2(0.0, from * source.y, source.x, (to - from) * source.y), tint)


## Coins and laps on one translucent strip. Battles show shields and points instead.
class CoinLapStrip extends HudWidget:
	const COIN_SPIN := 0.42
	const COIN_POP := 0.25
	const LOSS_TIME := 0.45
	const LAP_GROW := 0.08
	const LAP_SETTLE := 0.25
	const LAP_FLASH := 0.3
	## Reaching the final lap pops the digit through a white flash, then a brief red tint.
	const FINAL_PULSE := 1.0
	const FINAL_FLASH := 0.22
	const FINAL_TINT := Color("#ff4b3a")
	const CLOTH := Color("#1d2030")
	const FLASH := Color("#fff27a")
	const LOSS := Color("#ff5a5a")
	const SHIELD := Color("#5ab8ff")
	## A lost shield swells to 1 + SHIELD_SWELL and back over SHIELD_PULSE seconds, flashing red.
	const SHIELD_PULSE := 0.25
	const SHIELD_SWELL := 0.3
	## Each point gained pops out of the score as a gold "+1" and floats up for TICK_TIME seconds.
	const TICK_TIME := 0.8
	const TICK_POP := 0.15
	## The battle star as fractions of the strip height: its points, its notches, and half the
	## width it takes on its plate with its rims.
	const STAR_OUTER := 0.36
	const STAR_INNER := 0.19
	const STAR_BERTH := 0.46

	## -1 in races. Battles pass their mode: 0 shows shields and points, the others points only.
	var battle_mode := -1
	var max_coins := 10
	## The coin count as shown, such as "05". Battles show shields or points here.
	var coin_text := ""
	## The lap counter as shown, such as "1/3". Pennant battles show points here.
	var lap_text := ""
	## The points just gained, such as "+1", while they float up over the score.
	var tick_text := ""
	var _second := ""
	var _second_small := ""
	var _gold := false
	var _coin_value := -1
	var _lap_value := -1
	var _lap_total := 3
	var _height := 46.0
	var _pixels := 36
	var _small_pixels := 25
	var _coin_spin := -1.0
	var _coin_pop := -1.0
	var _coin_loss := -1.0
	var _lap_pulse := -1.0
	var _shield_hit := -1.0
	var _tick := -1.0
	var _points := -1
	var _icon: Texture2D
	var _style := StyleBoxFlat.new()
	var _icon_center := Vector2.ZERO
	var _first_x := 0.0
	var _first_width := 0.0
	## Coins and laps sit on two adjacent plates: the first ends here, the second starts at _plate_x.
	var _first_end := 0.0
	var _plate_x := 0.0
	var _mark_x := 0.0
	var _second_x := 0.0
	var _second_width := 0.0
	var _flag := PackedVector2Array()
	var _flag_outline := PackedVector2Array()
	var _cells: Array[PackedVector2Array] = []
	## The points star and the shield in layers from _rimmed, and the same layers closed into
	## loops that smooth their edges outside the Retro skin.
	var _star_layers: Array[PackedVector2Array] = []
	var _star_loops: Array[PackedVector2Array] = []
	var _shield_layers: Array[PackedVector2Array] = []
	var _shield_loops: Array[PackedVector2Array] = []

	func setup(mode: int, height: float) -> void:
		battle_mode = mode
		_height = height
		_pixels = roundi(height * 0.78)
		_small_pixels = roundi(_pixels * 0.7)
		_style.bg_color = PLATE
		_style.anti_aliasing = true
		_style.corner_detail = 8
		_style.set_corner_radius_all(roundi(height * 0.22))
		_icon = RetroSprites.item_icon(retro, ItemCatalog.Role.TOKEN)
		if mode < 0:
			set_coins(0)
			set_lap(1, 3)
		else:
			set_battle(0, 0)
		_layout()

	func _skin_changed() -> void:
		_icon = RetroSprites.item_icon(retro, ItemCatalog.Role.TOKEN)
		_layout()

	func _has_second() -> bool:
		return battle_mode <= 0

	func _width_of(text: String, pixels: int) -> float:
		var display := face_for(text, pixels)
		if display == null:
			return pixels * 0.6 * text.length()
		return display.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x

	func _layout() -> void:
		var h := _height
		var pad := roundf(h * 0.2)
		# A lone battle star needs more room than the coin or the shield.
		var radius := h * (STAR_BERTH if battle_mode > 0 else 0.34)
		_icon_center = Vector2(pad + radius, h * 0.5)
		var x := pad + radius * 2.0 + roundf(h * 0.14)
		_first_x = x
		_first_width = _width_of("00", _pixels)
		x += _first_width
		_first_end = x
		_plate_x = x
		if _has_second():
			_first_end = x + pad
			_plate_x = _first_end + roundf(h * 0.12)
			x = _plate_x + roundf(h * 0.1)
			_mark_x = x
			x += roundf(h * (0.66 if battle_mode < 0 else STAR_BERTH * 2.0)) + roundf(h * 0.1)
			_second_x = x
			_second_width = _width_of("8" if battle_mode < 0 else "00", _pixels)
			x += _second_width
			if battle_mode < 0:
				x += 1.0 + _width_of("/8", _small_pixels)
		x += roundf(h * 0.26)
		size = Vector2(ceilf(x), h)
		_build_shapes()
		queue_redraw()

	func _build_shapes() -> void:
		var h := _height
		var origin := Vector2(_mark_x, h * 0.2)
		var extent := h * 0.6
		var cell := extent * 0.24
		var lean := extent * 0.1
		var left := origin.x + extent * 0.16
		_flag = PackedVector2Array([
			Vector2(left + lean, origin.y), Vector2(left + lean + cell * 3.0, origin.y),
			Vector2(left + cell * 3.0, origin.y + cell * 3.0), Vector2(left, origin.y + cell * 3.0),
		])
		_flag_outline = PackedVector2Array(_flag)
		_flag_outline.append(_flag[0])
		_cells.clear()
		for row in 3:
			for column in 3:
				if (row + column) % 2 == 1:
					continue
				var shift := lean * (1.0 - row / 3.0)
				var top := Vector2(left + column * cell + shift, origin.y + row * cell)
				var step := lean / 3.0
				_cells.append(PackedVector2Array([top, top + Vector2(cell, 0.0),
					top + Vector2(cell - step, cell), top + Vector2(-step, cell)]))
		if battle_mode < 0:
			return
		# The star's points reach higher than its feet fall, so it sits a little low to look centred.
		var star_center := Vector2(_mark_x + h * STAR_BERTH if battle_mode == 0 else _icon_center.x,
			h * (0.5 + STAR_OUTER * (1.0 - cos(PI / 5.0)) * 0.5))
		_star_layers = _rimmed(Ink.star(star_center, h * STAR_OUTER, h * STAR_INNER))
		_star_loops = _loops(_star_layers)
		var c := _icon_center
		var r := h * 0.32
		_shield_layers = _rimmed(PackedVector2Array([
			c + Vector2(-r * 0.86, -r * 0.82), c + Vector2(0.0, -r * 1.0), c + Vector2(r * 0.86, -r * 0.82),
			c + Vector2(r * 0.78, r * 0.12), c + Vector2(r * 0.4, r * 0.7), c + Vector2(0.0, r * 1.0),
			c + Vector2(-r * 0.4, r * 0.7), c + Vector2(-r * 0.78, r * 0.12),
		]))
		_shield_loops = _loops(_shield_layers)

	## A glyph in layers, outermost first: a dark rim, a white rim inside it, then the shape.
	func _rimmed(shape: PackedVector2Array) -> Array[PackedVector2Array]:
		var white := maxf(1.5, _height * 0.045)
		var dark := white + maxf(2.0, _height * 0.07)
		var layers: Array[PackedVector2Array] = [_grown(shape, dark), _grown(shape, white), shape]
		return layers

	static func _grown(shape: PackedVector2Array, by: float) -> PackedVector2Array:
		var grown := Geometry2D.offset_polygon(shape, by, Geometry2D.JOIN_ROUND)
		return grown[0] if grown.size() == 1 else shape

	static func _loops(layers: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
		var loops: Array[PackedVector2Array] = []
		for layer in layers:
			var loop := PackedVector2Array(layer)
			loop.append(layer[0])
			loops.append(loop)
		return loops

	static func _box(shape: PackedVector2Array) -> Rect2:
		var box := Rect2(shape[0], Vector2.ZERO)
		for point in shape:
			box = box.expand(point)
		return box

	## The points star with its rims, in strip coordinates; empty in races.
	func points_glyph_rect() -> Rect2:
		return _box(_star_layers[0]) if battle_mode >= 0 and not _star_layers.is_empty() else Rect2()

	## The shield with its rims at rest, in strip coordinates; empty unless shields show.
	func shield_glyph_rect() -> Rect2:
		return _box(_shield_layers[0]) if battle_mode == 0 and not _shield_layers.is_empty() else Rect2()

	## Where the points start: the second number in pennant battles, the first in the others.
	func points_x() -> float:
		return _second_x if battle_mode == 0 else _first_x

	## The shield's scale through a loss pulse: 1 at rest, 1 + SHIELD_SWELL halfway through.
	func shield_scale() -> float:
		return 1.0 if _shield_hit < 0.0 else 1.0 + SHIELD_SWELL * sin(PI * _shield_hit / SHIELD_PULSE)

	## How red the shield flashes: fully as it is lost, clear again as the pulse ends.
	func shield_flash() -> float:
		return 0.0 if _shield_hit < 0.0 else 1.0 - Ink.ease_in(_shield_hit / SHIELD_PULSE)

	## The "+1" holds full alpha through most of its rise, then fades out by TICK_TIME.
	func tick_alpha() -> float:
		if _tick < 0.0:
			return 0.0
		return 1.0 - clampf((_tick / TICK_TIME - 0.6) / 0.4, 0.0, 1.0)

	## Where the "+1" stands at its full size: centred over the score, rising above it in its
	## first half second. The rect's bottom is the text's baseline.
	func tick_rect() -> Rect2:
		if _tick < 0.0:
			return Rect2()
		var width := _width_of(tick_text, _small_pixels)
		var score := _second if battle_mode == 0 else coin_text
		var center := points_x() + _width_of(score, _pixels) * 0.5
		var rise := Ink.ease_out(_tick / (TICK_TIME * 0.5))
		var baseline := roundf(lerpf(_height * 0.24, -_height * 0.36, rise))
		var cap := _small_pixels * 0.72
		return Rect2(roundf(center - width * 0.5), baseline - cap, width, cap)

	func set_coins(value: int) -> void:
		if value == _coin_value:
			return
		if _coin_value >= 0:
			if value > _coin_value:
				_coin_spin = 0.0
				_coin_pop = 0.0
			else:
				_coin_loss = 0.0
			set_process(true)
		_coin_value = value
		coin_text = "%02d" % value
		_gold = value >= max_coins
		accessibility_name = "%d coins, lap %s" % [value, lap_text]
		queue_redraw()

	func set_lap(value: int, total: int) -> void:
		if value == _lap_value and total == _lap_total:
			return
		if _lap_value >= 0 and value > _lap_value:
			pulse_lap()
		_lap_value = value
		_lap_total = total
		_second = str(value)
		_second_small = "/%d" % total
		lap_text = "%d/%d" % [value, total]
		accessibility_name = "%s coins, lap %s" % [coin_text, lap_text]
		queue_redraw()

	func pulse_lap() -> void:
		_lap_pulse = 0.0
		set_process(true)

	func _final_lap() -> bool:
		return battle_mode < 0 and _lap_total > 1 and _lap_value >= _lap_total

	func set_battle(points: int, shields: int) -> void:
		var first := shields if battle_mode == 0 else points
		if first != _coin_value:
			if _coin_value >= 0:
				if first > _coin_value:
					_coin_pop = 0.0
				else:
					_coin_loss = 0.0
					if battle_mode == 0:
						_shield_hit = 0.0
				set_process(true)
			_coin_value = first
			coin_text = str(first)
		if battle_mode == 0 and _second != str(points):
			if not _second.is_empty():
				pulse_lap()
			_second = str(points)
			lap_text = _second
		if _points >= 0 and points > _points:
			tick_text = "+%d" % (points - _points)
			_tick = 0.0
			set_process(true)
		_points = points
		accessibility_name = ("%d shields, %d points" % [shields, points]) if battle_mode == 0 else "%d points" % points
		queue_redraw()

	func _process(delta: float) -> void:
		_coin_spin = Ink.advance(_coin_spin, delta, COIN_SPIN)
		_coin_pop = Ink.advance(_coin_pop, delta, COIN_POP)
		_coin_loss = Ink.advance(_coin_loss, delta, LOSS_TIME)
		_lap_pulse = Ink.advance(_lap_pulse, delta, FINAL_PULSE if _final_lap() else LAP_GROW + LAP_SETTLE)
		_shield_hit = Ink.advance(_shield_hit, delta, SHIELD_PULSE)
		_tick = Ink.advance(_tick, delta, TICK_TIME)
		queue_redraw()
		set_process(_coin_spin >= 0.0 or _coin_pop >= 0.0 or _coin_loss >= 0.0 or _lap_pulse >= 0.0
			or _shield_hit >= 0.0 or _tick >= 0.0)

	func _draw() -> void:
		if font == null or _flag.is_empty():
			return
		var shift := reveal_shift()
		draw_set_transform(shift)
		if _has_second():
			_draw_plate(Rect2(0.0, 0.0, _first_end, size.y))
			_draw_plate(Rect2(_plate_x, 0.0, size.x - _plate_x, size.y))
		else:
			_draw_plate(Rect2(Vector2.ZERO, size))
		if battle_mode < 0:
			_draw_coin()
		elif battle_mode == 0:
			_draw_shield(shift)
		else:
			_draw_star()
		var baseline := roundf(_height * 0.5 + _pixels * 0.355)
		var fill := COIN_GOLD if _gold and battle_mode < 0 else Color.WHITE
		var shake := 0.0
		if _coin_loss >= 0.0:
			var u := _coin_loss / LOSS_TIME
			fill = LOSS.lerp(fill, Ink.ease_in(u))
			shake = sin(_coin_loss * 70.0) * maxf(2.0, _height * 0.07) * (1.0 - u)
		var pop := 1.0
		if _coin_pop >= 0.0:
			pop = lerpf(1.3, 1.0, Ink.ease_back(_coin_pop / COIN_POP))
		_number(face_for(coin_text, _pixels), coin_text, Vector2(_first_x + shake, baseline), _first_width, _pixels,
			fill, pop, shift)
		if not _has_second():
			_draw_tick(shift)
			draw_set_transform(Vector2.ZERO)
			return
		if battle_mode < 0:
			_draw_flag()
		else:
			_draw_star()
		var grow := 1.0
		var tint := Color.WHITE
		var flash := 0.0
		if _lap_pulse >= 0.0:
			if _lap_pulse < LAP_GROW:
				grow = lerpf(1.0, 1.45, _lap_pulse / LAP_GROW)
			else:
				grow = lerpf(1.45, 1.0, Ink.ease_back((_lap_pulse - LAP_GROW) / LAP_SETTLE))
			if _final_lap():
				flash = 1.0 - clampf(_lap_pulse / FINAL_FLASH, 0.0, 1.0)
				var red := smoothstep(0.06, 0.16, _lap_pulse) * (1.0 - smoothstep(0.55, FINAL_PULSE, _lap_pulse))
				tint = Color.WHITE.lerp(FINAL_TINT, red)
			else:
				tint = FLASH.lerp(Color.WHITE, clampf(_lap_pulse / LAP_FLASH, 0.0, 1.0))
		var second_width := _width_of(_second, _pixels)
		if flash > 0.0:
			var glow := Vector2(_second_x + second_width * 0.5, _height * 0.5)
			for ring in 3:
				var reach := _height * (0.36 + 0.16 * ring) * grow
				if retro:
					draw_rect(Rect2((glow - Vector2.ONE * reach).round(), (Vector2.ONE * reach * 2.0).round()),
						Color(1.0, 1.0, 1.0, 0.3 * flash))
				else:
					draw_circle(glow, reach, Color(1.0, 1.0, 1.0, 0.3 * flash), true, -1.0, true)
		if battle_mode < 0:
			var small_x := _second_x + second_width + 1.0
			_number(face_for(_second_small, _small_pixels), _second_small, Vector2(small_x, baseline), 0.0,
				_small_pixels, Color.WHITE, 1.0, shift)
		_number(face_for(_second, _pixels), _second, Vector2(_second_x, baseline), second_width, _pixels, tint, grow,
			shift)
		_draw_tick(shift)
		draw_set_transform(Vector2.ZERO)

	func _draw_plate(box: Rect2) -> void:
		if retro:
			Ink.pixel_plate(self, box, PLATE, 2.0)
		else:
			draw_style_box(_style, box)

	func _number(display: Font, text: String, at: Vector2, width: float, pixels: int, fill: Color, grow: float,
			shift: Vector2) -> void:
		var dark := Ink.stroke(2.0 if retro else maxf(2.0, pixels * 0.07))
		var drop := Vector2(0.0, maxf(1.5, roundf(pixels * 0.06)))
		if grow != 1.0:
			var pivot := Vector2(at.x + width * 0.5, _height * 0.5)
			draw_set_transform(shift + pivot * (1.0 - grow), 0.0, Vector2.ONE * grow)
		Ink.layered(self, display, at, text, pixels, fill, dark, 0, drop)
		if grow != 1.0:
			draw_set_transform(shift)

	func _draw_coin() -> void:
		if _icon == null:
			return
		var turn := 1.0
		if _coin_spin >= 0.0:
			turn = cos(_coin_spin / COIN_SPIN * TAU * 2.0)
		var squash := maxf(absf(turn), 0.12)
		var radius := _height * 0.36
		var center := _icon_center
		var shift := reveal_shift()
		draw_set_transform(shift + Vector2(center.x * (1.0 - squash), 0.0), 0.0, Vector2(squash, 1.0))
		draw_texture_rect(_icon, Rect2(center - Vector2.ONE * radius * 1.12, Vector2.ONE * radius * 2.24), false)
		draw_set_transform(shift)

	func _draw_flag() -> void:
		var h := _height
		var smooth := not retro
		var top := Vector2(_mark_x + h * 0.6 * 0.16 + h * 0.06, h * 0.16)
		var foot := Vector2(_mark_x + h * 0.06, h * 0.86)
		draw_line(top, foot, OUTLINE, maxf(4.0, h * 0.11), smooth)
		draw_line(top + Vector2(0.0, 1.0), foot - Vector2(0.0, 1.0), Color.WHITE, maxf(2.0, h * 0.05), smooth)
		draw_colored_polygon(_flag, CLOTH)
		for cell in _cells:
			draw_colored_polygon(cell, Color.WHITE)
		draw_polyline(_flag_outline, OUTLINE, maxf(1.5, h * 0.04), smooth)

	func _draw_star() -> void:
		_draw_rimmed(_star_layers, _star_loops, COIN_GOLD)

	## The shield, which swells and flashes red over a burst as one is lost.
	func _draw_shield(shift: Vector2) -> void:
		var swell := shield_scale()
		var flash := shield_flash()
		if swell != 1.0:
			draw_set_transform(shift + _icon_center * (1.0 - swell), 0.0, Vector2.ONE * swell)
		if flash > 0.0:
			var burst := _height * (0.5 + 0.2 * (1.0 - flash))
			var red := Color(LOSS, 0.5 * flash)
			if retro:
				draw_rect(Rect2((_icon_center - Vector2.ONE * burst).round(), (Vector2.ONE * burst * 2.0).round()), red)
			else:
				draw_circle(_icon_center, burst, red, true, -1.0, true)
		_draw_rimmed(_shield_layers, _shield_loops, SHIELD.lerp(LOSS, flash))
		if swell != 1.0:
			draw_set_transform(shift)

	## A glyph from _rimmed over a drop shadow like the numbers', its edges smoothed outside Retro.
	func _draw_rimmed(layers: Array[PackedVector2Array], loops: Array[PackedVector2Array], fill: Color) -> void:
		if layers.is_empty():
			return
		var drop := Vector2(0.0, maxf(1.5, roundf(_pixels * 0.06)))
		draw_colored_polygon(Transform2D(0.0, drop) * layers[0], SHADOW)
		var colors: Array[Color] = [OUTLINE, Color.WHITE, fill]
		for index in layers.size():
			draw_colored_polygon(layers[index], colors[index])
			if not retro:
				draw_polyline(loops[index], colors[index], 1.0, true)

	## The points just gained pop out of the score and float up over it, fading at the end.
	func _draw_tick(shift: Vector2) -> void:
		var alpha := tick_alpha()
		if alpha <= 0.0 or tick_text.is_empty():
			return
		var box := tick_rect()
		var grow := lerpf(0.5, 1.0, Ink.ease_back(_tick / TICK_POP))
		if grow != 1.0:
			var pivot := box.get_center()
			draw_set_transform(shift + pivot * (1.0 - grow), 0.0, Vector2.ONE * grow)
		var dark := Ink.stroke(2.0 if retro else maxf(2.0, _small_pixels * 0.08))
		var drop := Vector2(0.0, maxf(1.5, roundf(_small_pixels * 0.06)))
		Ink.layered(self, face_for(tick_text, _small_pixels), Vector2(box.position.x, box.end.y), tick_text,
			_small_pixels, COIN_GOLD, dark, 0, drop, alpha)
		if grow != 1.0:
			draw_set_transform(shift)


## The race position: a huge italic gradient numeral with a small ordinal suffix.
class PlaceBadge extends HudWidget:
	const FLIP_TIME := 0.08
	const BOUNCE_TIME := 0.35

	var place := 0
	## Ordinal text such as "1ST", for accessibility and checks.
	var text := ""
	var player_tint := false
	var tint := Color.WHITE
	var digit_pixels := 168
	var suffix_pixels := 60
	## 0 at racing size, 1 in the finish pose: spotlight_scale bigger and moved by
	## spotlight_offset, which the results board also uses to carry the numeral over. The caller
	## eases it.
	var spotlight := 0.0:
		set(value):
			spotlight = value
			queue_redraw()
	var spotlight_offset := Vector2.ZERO
	var spotlight_scale := 2.2
	var _digits := ""
	var _suffix := ""
	var _old_digits := ""
	var _old_suffix := ""
	var _old_place := 0
	var _digit_width := 0.0
	var _suffix_width := 0.0
	var _old_digit_width := 0.0
	var _old_suffix_width := 0.0
	var _change := -1.0
	var _gradient := Ink.gradient_material(Color.WHITE, Color.WHITE)

	func _ready() -> void:
		material = _gradient
		set_process(false)
		_apply_colors(place)

	func configure(digits: int, suffix: int) -> void:
		digit_pixels = digits
		suffix_pixels = suffix
		_measure()

	func _skin_changed() -> void:
		_measure()
		_apply_colors(place)

	func set_place(value: int, animate := true) -> void:
		if value == place:
			return
		var had_place := place > 0
		_old_place = place
		_old_digits = _digits
		_old_suffix = _suffix
		_old_digit_width = _digit_width
		_old_suffix_width = _suffix_width
		place = value
		_digits = str(value)
		_suffix = Ink.ordinal_suffix(value)
		text = _digits + _suffix.to_upper()
		accessibility_name = "Place " + _digits + _suffix
		_measure()
		if animate and had_place and is_visible_in_tree():
			_change = 0.0
			_apply_colors(_old_place)
			set_process(true)
		else:
			_change = -1.0
			_apply_colors(place)
		queue_redraw()

	func set_player_tint(color: Color, enabled: bool) -> void:
		tint = color
		player_tint = enabled
		_apply_colors(place)

	## The middle of the numeral and suffix, where the finish spotlight scales from.
	func visual_center() -> Vector2:
		var right := size.x - _pad()
		var left := right - _suffix_width - _digit_width + digit_pixels * 0.03
		return Vector2((left + right) * 0.5, _baseline() - digit_pixels * 0.36)

	## How tall the digits stand at racing size, without their outline.
	func digit_height() -> float:
		return digit_pixels * 0.72

	## The numeral and suffix's box in the parent's coordinates, from the top of the digits
	## down to the baseline, as drawn at spotlight amount (the current spotlight by default).
	func numeral_rect(amount := -1.0) -> Rect2:
		var at := spotlight if amount < 0.0 else amount
		var right := size.x - _pad()
		var left := right - _suffix_width - _digit_width + digit_pixels * 0.03
		var box := Rect2(left, _baseline() - digit_height(), right - left, digit_height())
		var pivot := visual_center()
		var grow := lerpf(1.0, spotlight_scale, at)
		var origin := position + reveal_shift() + spotlight_offset * at + pivot
		return Rect2(origin + (box.position - pivot) * grow, box.size * grow)

	## The spotlight_offset that lands the numeral's right edge and baseline on corner, in the
	## parent's coordinates, once it has grown by spotlight_scale.
	func spotlight_offset_to(corner: Vector2) -> Vector2:
		var pivot := position + visual_center()
		var rest_end := numeral_rect(0.0).end - reveal_shift()
		return corner - pivot - (rest_end - pivot) * spotlight_scale

	## The place numeral's face. The suffix shares it, so "2nd" reads as one numeral.
	func numeral_font() -> Font:
		return face_for(_digits, digit_pixels)

	func _measure() -> void:
		var display := numeral_font()
		if display == null:
			return
		_digit_width = display.get_string_size(_digits, HORIZONTAL_ALIGNMENT_LEFT, -1, digit_pixels).x
		_suffix_width = display.get_string_size(_suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, suffix_pixels).x
		queue_redraw()

	func _apply_colors(for_place: int) -> void:
		var top: Color
		var bottom: Color
		if player_tint:
			top = tint.lerp(Color.WHITE, 0.55)
			bottom = Color.from_hsv(tint.h, minf(1.0, tint.s * 1.4 + 0.15), tint.v * 0.85)
		else:
			var pair: Array = PLACE_COLORS[clampi(for_place - 1, 0, PLACE_COLORS.size() - 1)]
			top = pair[0]
			bottom = pair[1]
		Ink.set_gradient(_gradient, top, bottom, 4 if retro else 0)

	func _baseline() -> float:
		return size.y - maxf(12.0, digit_pixels * 0.08)

	func _pad() -> float:
		return maxf(8.0, digit_pixels * 0.07)

	func _process(delta: float) -> void:
		var was_flipping := _change < FLIP_TIME
		_change += delta
		if was_flipping and _change >= FLIP_TIME:
			_apply_colors(place)
		if _change >= FLIP_TIME + BOUNCE_TIME:
			_change = -1.0
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var display := numeral_font()
		if display == null or _digits.is_empty():
			return
		var digits := _digits
		var suffix := _suffix
		var digit_width := _digit_width
		var suffix_width := _suffix_width
		var stretch := Vector2.ONE
		if _change >= 0.0 and _change < FLIP_TIME and not _old_digits.is_empty():
			var u := _change / FLIP_TIME
			digits = _old_digits
			suffix = _old_suffix
			digit_width = _old_digit_width
			suffix_width = _old_suffix_width
			stretch = Vector2(1.0 + 0.1 * u, maxf(1.0 - u, 0.04))
		elif _change >= FLIP_TIME:
			var u := (_change - FLIP_TIME) / BOUNCE_TIME
			var bounce := lerpf(1.35, 1.0, Ink.ease_back(u))
			stretch = Vector2(bounce, bounce * minf(1.0, 0.25 + u * 5.0))
		var baseline := _baseline()
		var right := size.x - _pad()
		var suffix_x := right - suffix_width
		var digit_x := suffix_x - digit_width + digit_pixels * 0.03
		var pivot := Vector2((digit_x + right) * 0.5, baseline - digit_pixels * 0.36)
		var grow := lerpf(1.0, spotlight_scale, spotlight)
		var offset := reveal_shift() + spotlight_offset * spotlight
		# Rest at full size on fresh glyphs instead of scaling a texture, so the spotlight stays sharp.
		var render := grow if spotlight >= 0.999 and stretch == Vector2.ONE else 1.0
		var scale_now := stretch * grow / render
		var anchor := offset + pivot
		var digit_size := roundi(digit_pixels * render)
		var suffix_size := roundi(suffix_pixels * render)
		var digit_at := anchor + (Vector2(digit_x, baseline) - pivot) * render
		var suffix_at := anchor + (Vector2(suffix_x, baseline) - pivot) * render
		var line := anchor.y + (baseline - pivot.y) * render
		Ink.set_ranges(_gradient, Vector2(line - digit_size * 0.72, line), Vector2(line - suffix_size * 0.74, line))
		draw_set_transform(anchor - anchor * scale_now, 0.0, scale_now)
		var k := digit_pixels * render / 168.0
		var ks := suffix_pixels * render / 60.0
		var white := Ink.stroke(4.0 * k)
		var dark := Ink.stroke(7.0 * k)
		var suffix_white := Ink.stroke(2.5 * ks)
		var suffix_dark := Ink.stroke(4.5 * ks)
		if retro:
			white = 0
			suffix_white = 0
			dark = Ink.stroke(maxf(2.0, roundf(4.0 * k)))
			suffix_dark = Ink.stroke(maxf(2.0, roundf(3.0 * ks)))
		Ink.layered(self, display, digit_at, digits, digit_size, KEY_FILL, dark, white, Vector2(3.0, 4.0) * k)
		Ink.layered(self, display, suffix_at, suffix, suffix_size, KEY_SUFFIX, suffix_dark, suffix_white,
			Vector2(2.0, 3.0) * ks)
		draw_set_transform(Vector2.ZERO)


## Full-view race announcements: the 3-2-1-GO countdown, FINAL LAP, FINISH!, the
## pause notice and short notes. Every announcement has an exit.
class RaceBanner extends HudWidget:
	enum Kind { NONE, NOTE, COUNT, GO, PAUSED, FINAL_LAP, FINISH, RECORD }
	## The countdown sits above the chase camera's driver, the way MK8D's numbers sit above
	## the kart, and as low under the start gantry's name as the driver allows. Digits and
	## GO! centre on this fraction of the view's height. From any grid slot the tallest
	## driver's helmet tops out at 49% of a solo view; on the opening grid it tops out at 56%
	## of a split pane, and the countdown's top stays clear of the split divider.
	const COUNT_LINE := 0.285
	const COUNT_LINE_COMPACT := 0.23
	## Digit sizes. A digit pops from COUNT_START up to COUNT_PEAK, overshooting on the way.
	## A split pane's digits stand about 31% of the pane, solo's about 26% of the view.
	const COUNT_PIXELS := 255
	const COUNT_PIXELS_COMPACT := 150
	const COUNT_START := 0.5
	const COUNT_PEAK := 1.15
	## A split pane's digit pops straight to full size instead, so its overshoot tops out at
	## 1.05 and a digit at its biggest stays off the helmet of a driver on a back grid slot.
	const COUNT_PEAK_COMPACT := 1.0
	## A digit's pop, settle, hold and exit. The next digit replaces it a second after it
	## arrives, during an exit that runs past that second, so a frame where the next digit
	## lands late still shows this one. Starting the pop at COUNT_START shows the next digit
	## on its first frame, so no frame between digits is empty.
	const COUNT_POP := 0.12
	const COUNT_SETTLE := 0.06
	const COUNT_HOLD := 0.67
	const COUNT_EXIT := 0.25
	## GO! is wider than a digit and zooms past one; at GO_PEAK it still ends above the helmet.
	const GO_PIXELS := 238
	const GO_PIXELS_COMPACT := 140
	const GO_TIME := 0.7
	const GO_FADE := 0.45
	## GO! slams up to full size first, then keeps zooming out while it fades.
	const GO_POP := 0.1
	const GO_START := 0.6
	const GO_PEAK := 1.3
	const LAP_IN := 0.28
	const LAP_HOLD := 1.2
	const LAP_OUT := 0.22
	const FINISH_IN := 0.3
	## FINISH! drops from this scale and lands with a short squash and shake.
	const FINISH_FROM := 2.4
	const FINISH_IMPACT := 0.2
	const FINISH_HOLD := 1.3
	const FINISH_FADE := 0.2
	## Confetti thrown out of FINISH! as it lands.
	const CONFETTI := 56
	const CONFETTI_LIFE := 1.5
	const CONFETTI_DRAG := 2.4
	const CONFETTI_COLORS := [Color("#ff3b4e"), Color("#ffd23f"), Color("#36d17a"), Color("#3aa8ff"),
		Color("#ffffff"), Color("#ff8a1f"), Color("#b46bff")]
	const NOTE_TIME := 1.6
	## A new Time Trial record follows FINISH! with a gold note over the finish view. It
	## pops in as FINISH! clears, 1.8 s after the line, and is gone by 3.15 s, before the
	## results open 3.2 s after the line.
	const RECORD_IN := 0.15
	const RECORD_HOLD := 1.0
	const RECORD_OUT := 0.2
	const RECORD_FROM := 0.7
	## The note centres on this fraction of the view's height, above the driver's head as
	## the finish view swings round to face them.
	const RECORD_LINE := 0.25
	const RECORD_COLOR := Color("#ffd23a")
	const CLEAR_TIME := 0.15
	const STREAKS := [0.18, 0.34, 0.5, 0.66, 0.82]
	## Announcement text has its baseline TEXT_DROP of its size below its centre. Capitals and
	## digits rise up to TEXT_CAP above the baseline, the span of the fill gradient, and round
	## glyphs dip TEXT_DIP below it.
	const TEXT_DROP := 0.355
	const TEXT_CAP := 0.74
	const TEXT_DIP := 0.012

	## Split-screen panes use smaller announcements.
	var compact := false
	## A plain font for notes and the pause notice. Falls back to the display font.
	var label_font: Font
	## The text currently announced, or empty.
	var text := ""
	var kind := Kind.NONE
	var _time := 0.0
	var _leaving := -1.0
	## A record waits here for FINISH! to end. Other lesser announcements are dropped.
	var _queued := Kind.NONE
	var _queued_text := ""
	var _pixels := 200
	var _width := 0.0
	var _gradient := Ink.gradient_material(Color.WHITE, Color.WHITE)
	var _plate := PackedVector2Array()
	var _plate_colors := PackedColorArray()
	var _gloss := PackedVector2Array()
	var _gloss_colors := PackedColorArray()
	var _outline := PackedVector2Array()
	var _note_style := StyleBoxFlat.new()

	func _ready() -> void:
		material = _gradient
		_note_style.bg_color = Color(0.0, 0.0, 0.0, 0.5)
		_note_style.set_corner_radius_all(12)
		_note_style.anti_aliasing = true
		_plate.resize(4)
		_plate_colors.resize(4)
		_gloss.resize(4)
		_gloss_colors.resize(4)
		_outline.resize(5)
		set_process(false)

	func _skin_changed() -> void:
		if kind != Kind.NONE:
			_measure()
			_apply_colors()

	static func _priority(value: Kind) -> int:
		match value:
			Kind.NOTE:
				return 1
			Kind.COUNT, Kind.GO:
				return 2
			Kind.FINAL_LAP, Kind.RECORD:
				return 3
			Kind.FINISH:
				return 4
			Kind.PAUSED:
				return 5
		return 0

	## Announce something. Repeating the current announcement does nothing, and a
	## lesser announcement gives way to a greater one: a note never covers FINISH!. A
	## record waits for FINISH! to end and then shows; anything else lesser is dropped.
	func show_banner(next: Kind, value := "") -> void:
		if next == Kind.NONE:
			clear_banner()
			return
		if next == kind and value == text and _leaving < 0.0:
			return
		if kind != Kind.NONE and _leaving < 0.0 and _priority(next) < _priority(kind):
			if next == Kind.RECORD:
				_queued = next
				_queued_text = value
			return
		kind = next
		text = value
		_time = 0.0
		_leaving = -1.0
		match kind:
			Kind.COUNT:
				_pixels = count_pixels()
			Kind.GO:
				_pixels = count_pixels(true)
			Kind.FINAL_LAP:
				_pixels = 46 if compact else 72
			Kind.FINISH:
				_pixels = 84 if compact else 150
			Kind.PAUSED:
				_pixels = 36 if compact else 56
			Kind.RECORD:
				_pixels = 30 if compact else 46
			_:
				_pixels = 22 if compact else 30
		_measure()
		_apply_colors()
		set_process(true)
		queue_redraw()

	## Fade out the countdown, the pause notice or a note. FINAL LAP and FINISH! play out on their own.
	func clear_banner() -> void:
		if kind == Kind.COUNT or kind == Kind.GO and _time < GO_TIME - GO_FADE:
			if _leaving < 0.0:
				_leaving = 0.0
				set_process(true)
		elif kind == Kind.PAUSED or kind == Kind.NOTE or kind == Kind.RECORD:
			if _leaving < 0.0:
				_leaving = 0.0
				set_process(true)

	func reset() -> void:
		kind = Kind.NONE
		text = ""
		_leaving = -1.0
		_queued = Kind.NONE
		_queued_text = ""
		set_process(false)
		queue_redraw()

	## The size of the countdown's digits, or of GO!, in this view.
	func count_pixels(go := false) -> int:
		if go:
			return GO_PIXELS_COMPACT if compact else GO_PIXELS
		return COUNT_PIXELS_COMPACT if compact else COUNT_PIXELS

	## Where the countdown's digits and GO! are centred, above the chase camera's driver.
	func count_center() -> Vector2:
		return size * Vector2(0.5, COUNT_LINE_COMPACT if compact else COUNT_LINE)

	## The box a countdown digit, or GO! when value is not a number, covers at its biggest,
	## rims and drop shadow included: a digit at the top of its pop, GO! at the end of its
	## zoom. Across, it spans the text's advance and its rims.
	func count_bounds(value := "3") -> Rect2:
		var go := not value.is_valid_int()
		var pixels := count_pixels(go)
		var rims := _count_rims(go, pixels)
		var grow := GO_PEAK if go else lerpf(COUNT_START, count_peak(compact), Ink.BACK_PEAK)
		var width := float(pixels)
		var display := face_for(value, pixels)
		if display != null:
			width = display.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		var top := pixels * (TEXT_DROP - TEXT_CAP) - rims.y
		var bottom := pixels * (TEXT_DROP + TEXT_DIP) + rims.y + rims.z
		var half := width * 0.5 + rims.y
		return Rect2(count_center() + Vector2(-half, top) * grow, Vector2(half * 2.0, bottom - top) * grow)

	## A countdown digit's or GO!'s white rim, dark rim and drop shadow, in pixels.
	static func _count_rims(go: bool, pixels: float) -> Vector3:
		if go:
			return Vector3(8.0, 12.0, 7.0) * (pixels / 250.0)
		return Vector3(10.0, 14.0, 8.0) * (pixels / 340.0)

	## The face for the current announcement. Notes, the record note and the pause notice
	## use the plain label font, or pixel lettering in the retro skin where it fits.
	func _display_font() -> Font:
		if (kind == Kind.PAUSED or kind == Kind.NOTE or kind == Kind.RECORD) and label_font != null and not retro:
			return label_font
		return face_for(text, _pixels)

	func _measure() -> void:
		var display := _display_font()
		if display != null:
			_width = display.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _pixels).x

	func _apply_colors() -> void:
		var pair: Array = WHITE_COLORS
		match kind:
			Kind.COUNT:
				pair = COUNT_COLORS.get(text, FINISH_COLORS)
			Kind.GO:
				pair = GO_COLORS
			Kind.FINAL_LAP:
				pair = FINAL_LAP_TEXT
			Kind.FINISH:
				pair = FINISH_COLORS
		Ink.set_gradient(_gradient, pair[0], pair[1], 4 if retro else 0)

	func _length() -> float:
		match kind:
			Kind.COUNT:
				return COUNT_POP + COUNT_SETTLE + COUNT_HOLD + COUNT_EXIT
			Kind.GO:
				return GO_TIME
			Kind.FINAL_LAP:
				return LAP_IN + LAP_HOLD + LAP_OUT
			Kind.FINISH:
				return FINISH_IN + FINISH_HOLD + FINISH_FADE
			Kind.NOTE:
				return NOTE_TIME
			Kind.RECORD:
				return RECORD_IN + RECORD_HOLD + RECORD_OUT
			Kind.PAUSED:
				return INF
		return 0.0

	func _process(delta: float) -> void:
		_time += delta
		var done := _time >= _length()
		if _leaving >= 0.0:
			_leaving += delta
			done = done or _leaving >= CLEAR_TIME
		if done:
			kind = Kind.NONE
			text = ""
			_leaving = -1.0
			set_process(false)
			if _queued != Kind.NONE:
				var next := _queued
				_queued = Kind.NONE
				show_banner(next, _queued_text)
		queue_redraw()

	func _draw() -> void:
		if kind == Kind.NONE:
			return
		var display := _display_font()
		if display == null:
			return
		var exit := 1.0
		if _leaving >= 0.0:
			exit = 1.0 - _leaving / CLEAR_TIME
		match kind:
			Kind.COUNT:
				_draw_count(display, exit)
			Kind.GO:
				_draw_go(display, exit)
			Kind.FINAL_LAP:
				_draw_final_lap(display)
			Kind.FINISH:
				_draw_finish(display)
			Kind.PAUSED:
				_draw_plain(display, Vector2(size.x * 0.5, size.y * 0.42), minf(1.0, _time / 0.12) * exit, 1.0)
			Kind.NOTE:
				var alpha := minf(1.0, _time / 0.12) * (1.0 - smoothstep(NOTE_TIME - 0.3, NOTE_TIME, _time)) * exit
				_draw_plain(display, Vector2(size.x * 0.5, size.y - (52.0 if compact else 92.0)), alpha, 1.0)
			Kind.RECORD:
				var pose := record_pose(_time)
				_draw_plain(display, size * Vector2(0.5, RECORD_LINE), pose.y * exit, pose.x, RECORD_COLOR)

	## Draw the text centered on center, scaled and turned about it. Text is
	## rasterized at render times its size so large scales stay sharp.
	func _draw_text(display: Font, center: Vector2, scale_now: Vector2, angle: float, alpha: float, fill: Color,
			white_px: float, dark_px: float, drop: float, render := 1.0) -> void:
		if alpha <= 0.0:
			return
		var pixels := roundi(_pixels * render)
		var width := _width * render
		var baseline := center.y + pixels * TEXT_DROP
		var cap := baseline - pixels * TEXT_CAP
		Ink.set_ranges(_gradient, Vector2(cap, baseline), Vector2(cap, baseline))
		var shrink := scale_now / render
		draw_set_transform_matrix(Transform2D(angle, shrink, 0.0, center) * Transform2D(0.0, -center))
		var white := Ink.stroke(white_px * render)
		var dark := Ink.stroke(dark_px * render)
		if retro:
			white = 0
			dark = Ink.stroke(maxf(2.0, roundf(dark_px * 0.6)) * render)
		Ink.layered(self, display, Vector2(center.x - width * 0.5, baseline), text, pixels, fill, dark, white,
			Vector2(0.0, drop * render), alpha)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## The size a countdown digit pops up to in a split pane (compact) or a full view, before
	## ease_back overshoots it by a tenth of the pop.
	static func count_peak(compact: bool) -> float:
		return COUNT_PEAK_COMPACT if compact else COUNT_PEAK

	## A countdown digit's scale (x) and opacity (y) t seconds after it arrives, in a split pane
	## when compact.
	static func count_pose(t: float, compact := false) -> Vector2:
		var peak := count_peak(compact)
		var grow := 1.0
		var alpha := 1.0
		if t < COUNT_POP:
			grow = lerpf(COUNT_START, peak, Ink.ease_back(t / COUNT_POP))
		elif t < COUNT_POP + COUNT_SETTLE:
			grow = lerpf(peak, 1.0, Ink.ease_out((t - COUNT_POP) / COUNT_SETTLE))
		elif t >= COUNT_POP + COUNT_SETTLE + COUNT_HOLD:
			var u := Ink.ease_in((t - COUNT_POP - COUNT_SETTLE - COUNT_HOLD) / COUNT_EXIT)
			grow = lerpf(1.0, 0.6, u)
			alpha = 1.0 - u
		return Vector2(grow, alpha)

	func _draw_count(display: Font, exit: float) -> void:
		var pose := count_pose(_time, compact)
		var rims := _count_rims(false, _pixels)
		_draw_text(display, count_center(), Vector2.ONE * pose.x, 0.0, pose.y * exit, KEY_FILL, rims.x, rims.y, rims.z)

	func _draw_go(display: Font, exit: float) -> void:
		var u := _time / GO_TIME
		var grow := lerpf(GO_START, 1.0, Ink.ease_back(_time / GO_POP))
		if _time >= GO_POP:
			grow = lerpf(1.0, GO_PEAK, Ink.ease_out((_time - GO_POP) / (GO_TIME - GO_POP)))
		var alpha := (1.0 - smoothstep(GO_TIME - GO_FADE, GO_TIME, _time)) * exit
		var center := count_center()
		var k := _pixels / 250.0
		var reach := _pixels * grow
		var smooth := not retro
		for index in 16:
			var direction := Vector2.from_angle(index * TAU / 16.0 + 0.2)
			var inner := reach * (0.75 + 0.25 * u)
			var outer := reach * (1.0 + 0.9 * Ink.ease_out(u))
			var color := Color(1.0, 1.0, 0.75, 0.85 * alpha) if index % 2 == 0 else Color(0.6, 1.0, 0.5, 0.7 * alpha)
			draw_line(center + direction * inner, center + direction * outer, color,
				maxf(2.0, 7.0 * k * (1.0 - u * 0.6)), smooth)
		var rims := _count_rims(true, _pixels)
		_draw_text(display, center, Vector2.ONE * grow, 0.0, alpha, KEY_FILL, rims.x, rims.y, rims.z, 1.3)

	func _draw_final_lap(display: Font) -> void:
		var t := _time
		var travel := size.x * 1.1
		var shift := 0.0
		var stretch := 1.0
		var speed := 0.0
		if t < LAP_IN:
			var u := t / LAP_IN
			shift = travel * (1.0 - Ink.quart_out(u))
			stretch = lerpf(1.06, 1.0, Ink.quart_out(u))
			speed = travel * 4.0 * pow(1.0 - u, 3.0) / LAP_IN
		elif t >= LAP_IN + LAP_HOLD:
			var u := (t - LAP_IN - LAP_HOLD) / LAP_OUT
			shift = -travel * Ink.ease_in(u)
			stretch = lerpf(1.0, 1.06, u)
			speed = travel * 3.0 * u * u / LAP_OUT
		var center := Vector2(size.x * 0.5 + shift, size.y * 0.22)
		var half := (Vector2(260.0, 35.0) if compact else Vector2(380.0, 55.0)) * Vector2(stretch, 1.0)
		var lean := half.y * tan(deg_to_rad(8.0))
		var smooth := not retro
		var streak := clampf(speed * 0.03, 0.0, size.x * 0.45)
		if streak > 2.0:
			var width := 3.0 if compact else 4.0
			for index in STREAKS.size():
				var fraction: float = STREAKS[index]
				var y := center.y - half.y + half.y * 2.0 * fraction
				var x := center.x + half.x - lean * (fraction * 2.0 - 1.0) - 6.0
				var length := streak * (0.55 + 0.45 * fposmod(fraction * 7.3, 1.0))
				draw_line(Vector2(x, y), Vector2(x + length, y), Color(1.0, 1.0, 1.0, 1.0), width, smooth)
		_plate[0] = center + Vector2(-half.x + lean, -half.y)
		_plate[1] = center + Vector2(half.x + lean, -half.y)
		_plate[2] = center + Vector2(half.x - lean, half.y)
		_plate[3] = center + Vector2(-half.x - lean, half.y)
		_plate_colors[0] = FINAL_LAP_PLATE[0]
		_plate_colors[1] = FINAL_LAP_PLATE[1]
		_plate_colors[2] = FINAL_LAP_PLATE[1]
		_plate_colors[3] = FINAL_LAP_PLATE[0]
		draw_polygon(_plate, _plate_colors)
		var band := half.y * 0.8
		_gloss[0] = _plate[0]
		_gloss[1] = _plate[1]
		_gloss[2] = center + Vector2(half.x + lean - lean * band / half.y, -half.y + band)
		_gloss[3] = center + Vector2(-half.x + lean - lean * band / half.y, -half.y + band)
		_gloss_colors[0] = Color(1.0, 1.0, 1.0, 0.28)
		_gloss_colors[1] = Color(1.0, 1.0, 1.0, 0.28)
		_gloss_colors[2] = Color(1.0, 1.0, 1.0, 0.0)
		_gloss_colors[3] = Color(1.0, 1.0, 1.0, 0.0)
		draw_polygon(_gloss, _gloss_colors)
		for index in 4:
			_outline[index] = _plate[index]
		_outline[4] = _plate[0]
		draw_polyline(_outline, OUTLINE, 3.0, smooth)
		var k := _pixels / 72.0
		_draw_text(display, center, Vector2(stretch, 1.0), 0.0, 1.0, KEY_FILL, 2.5 * k, 5.0 * k, 3.5 * k)

	## FINISH!'s opacity t seconds into it. It drops in fully opaque, because its strokes and
	## drop shadow seen through a see-through fill read as a second, ghosted FINISH!.
	static func finish_alpha(t: float) -> float:
		return clampf(1.0 - (t - FINISH_IN - FINISH_HOLD) / FINISH_FADE, 0.0, 1.0)

	func _draw_finish(display: Font) -> void:
		var t := _time
		var grow := 1.0
		var angle := 0.0
		var center := size * Vector2(0.5, 0.3)
		var k := _pixels / 150.0
		if t < FINISH_IN:
			# Accelerate down onto the screen so the drop stays big long enough to read.
			var u := t / FINISH_IN
			grow = lerpf(FINISH_FROM, 1.0, u * u)
			angle = lerpf(deg_to_rad(-8.0), 0.0, u * u)
		else:
			var landed := t - FINISH_IN
			if landed < FINISH_IMPACT:
				var v := landed / FINISH_IMPACT
				grow = 1.0 - 0.09 * sin(v * TAU) * (1.0 - v)
				center += Vector2(sin(landed * 97.0), cos(landed * 83.0)) * 6.0 * k * (1.0 - v)
			_draw_landing(size * Vector2(0.5, 0.3), landed, k)
		_draw_text(display, center, Vector2.ONE * grow, angle, finish_alpha(t), KEY_FILL,
			6.0 * k, 9.0 * k, 5.0 * k)

	## The ring and confetti thrown out when FINISH! lands. Every piece follows a fixed path
	## from its index, so nothing is stored or allocated while it plays.
	func _draw_landing(center: Vector2, landed: float, k: float) -> void:
		var smooth := not retro
		if landed < 0.3:
			var v := landed / 0.3
			var reach := _width * lerpf(0.35, 0.8, Ink.ease_out(v))
			draw_set_transform(center, 0.0, Vector2(1.0, 0.42))
			draw_arc(Vector2.ZERO, reach, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.7 * (1.0 - v)),
				maxf(2.0, 10.0 * k * (1.0 - v)), smooth)
		if landed >= CONFETTI_LIFE:
			draw_set_transform_matrix(Transform2D.IDENTITY)
			return
		var fade := 1.0 - smoothstep(CONFETTI_LIFE - 0.4, CONFETTI_LIFE, landed)
		var travel := (1.0 - exp(-CONFETTI_DRAG * landed)) / CONFETTI_DRAG
		for index in CONFETTI:
			var a := fposmod(sin(index * 12.9898) * 43758.5453, 1.0)
			var b := fposmod(sin(index * 78.233 + 1.7) * 24634.6345, 1.0)
			var c := fposmod(sin(index * 37.719 + 4.1) * 15731.743, 1.0)
			# Mostly up and out from the word, a few falling short below it.
			var heading := -PI * 0.5 + (a - 0.5) * PI * 1.7
			var speed := lerpf(420.0, 1150.0, b) * k
			var start := center + Vector2((c - 0.5) * _width * 0.8, (a - 0.5) * _pixels * 0.4)
			var point := start + Vector2.from_angle(heading) * speed * travel
			point += Vector2(sin(landed * (5.0 + 4.0 * c) + index) * 9.0 * k, 190.0 * k * landed * landed)
			var flip := cos(landed * (9.0 + 9.0 * b) + index)
			flip = signf(flip) * maxf(absf(flip), 0.18)
			var piece := Vector2(lerpf(12.0, 18.0, c), lerpf(6.0, 9.5, a)) * maxf(k, 0.6)
			var color: Color = CONFETTI_COLORS[index % CONFETTI_COLORS.size()]
			color.a = fade
			if retro:
				# Pixel confetti stays square to the grid and flips by narrowing.
				var block := Vector2(piece.x if absf(flip) > 0.5 else 2.0, piece.y).round()
				draw_set_transform_matrix(Transform2D.IDENTITY)
				draw_rect(Rect2((point - block * 0.5).round(), block), color)
				continue
			draw_set_transform(point, index * 0.7 + landed * (4.0 + 6.0 * a), Vector2(flip, 1.0))
			draw_rect(Rect2(piece * -0.5, piece), color)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	## The record note's scale (x) and opacity (y) t seconds after it arrives: it pops up
	## from RECORD_FROM with a slight overshoot, holds, then fades.
	static func record_pose(t: float) -> Vector2:
		var grow := lerpf(RECORD_FROM, 1.0, Ink.ease_back(minf(t / RECORD_IN, 1.0)))
		var alpha := minf(1.0, t / RECORD_IN) * (1.0 - clampf((t - RECORD_IN - RECORD_HOLD) / RECORD_OUT, 0.0, 1.0))
		return Vector2(grow, alpha)

	## Text in fill on a dark rounded plate, both scaled by grow about center.
	func _draw_plain(display: Font, center: Vector2, alpha: float, grow: float, fill := Color.WHITE) -> void:
		if alpha <= 0.0:
			return
		var half := Vector2(_width * 0.5 + _pixels * 0.7, _pixels * 0.72) * grow
		var plate := Rect2(center - half, half * 2.0)
		var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
		if retro:
			Ink.pixel_plate(self, plate, shade, 2.0)
		else:
			_note_style.bg_color = shade
			_note_style.set_corner_radius_all(roundi(_pixels * 0.36 * grow))
			draw_style_box(_note_style, plate)
		var k := _pixels / 56.0
		_draw_text(display, center, Vector2.ONE * grow, 0.0, alpha, fill, 0.0, 2.5 * k, 2.0 * k)


## The race timer. Time trials show it as heavy italic numerals at the top right
## with the ghost split under it. Battles and Grand Prix deadlines use a plate
## with a stopwatch.
class RaceClock extends HudWidget:
	const SPLIT_TIME := 3.0
	const SPLIT_FADE := 0.3

	var text := ""
	var plate := false
	var warning := false:
		set(value):
			if warning != value:
				warning = value
				queue_redraw()
	## The ghost split as shown, such as "−0.392", or empty once it fades.
	var split_text := ""
	var _split_color := Color.WHITE
	var _split_time := -1.0
	var _pixels := 30
	var _split_pixels := 24
	var _row := 40.0
	var _width := 0.0
	var _style := StyleBoxFlat.new()
	var _watch_clock := 0.0

	func setup(pixels: int, row: float) -> void:
		_pixels = pixels
		_split_pixels = roundi(pixels * 0.8)
		_row = row
		_style.bg_color = PLATE
		_style.set_corner_radius_all(roundi(row * 0.24))
		_style.anti_aliasing = true
		set_text("0:00.000")

	func _skin_changed() -> void:
		_measure()

	func set_text(value: String) -> void:
		if value == text:
			return
		text = value
		accessibility_name = value
		_measure()
		queue_redraw()

	func set_plate(enabled: bool) -> void:
		if plate != enabled:
			plate = enabled
			queue_redraw()

	func show_split(value: String, ahead: bool) -> void:
		split_text = value
		_split_color = AHEAD if ahead else BEHIND
		_split_time = 0.0 if not value.is_empty() else -1.0
		set_process(_split_time >= 0.0)
		queue_redraw()

	func _measure() -> void:
		var display := face_for(text, _pixels)
		if display != null:
			_width = display.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _pixels).x

	func _process(delta: float) -> void:
		_split_time = Ink.advance(_split_time, delta, SPLIT_TIME + SPLIT_FADE)
		if _split_time < 0.0:
			split_text = ""
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var display := face_for(text, _pixels)
		if display == null:
			return
		var shift := reveal_shift()
		draw_set_transform(shift)
		var dark := Ink.stroke(2.0 if retro else maxf(2.0, _pixels * 0.08))
		var drop := Vector2(0.0, maxf(1.5, roundf(_pixels * 0.07)))
		var baseline := roundf(_row * 0.5 + _pixels * 0.355)
		var fill := Color("#ff6b6b") if warning else Color.WHITE
		if plate:
			var box := Rect2(Vector2(size.x - _width - _row * 1.25, 0.0), Vector2(_width + _row * 1.25, _row))
			if retro:
				Ink.pixel_plate(self, box, PLATE, 2.0)
			else:
				draw_style_box(_style, box)
			_draw_watch(box.position + Vector2(_row * 0.5, _row * 0.54), _row * 0.27, fill)
			Ink.layered(self, display, Vector2(size.x - _width - _row * 0.22, baseline), text, _pixels, fill, dark, 0, drop)
		else:
			Ink.layered(self, display, Vector2(size.x - _width - 4.0, baseline), text, _pixels, fill, dark, 0, drop)
		if not split_text.is_empty() and _split_time >= 0.0:
			var alpha := 1.0 - clampf((_split_time - SPLIT_TIME) / SPLIT_FADE, 0.0, 1.0)
			var split_face := face_for(split_text, _split_pixels)
			var width := split_face.get_string_size(split_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _split_pixels).x
			var split_line := roundf(_row + 4.0 + _split_pixels * 0.8)
			Ink.layered(self, split_face, Vector2(size.x - width - 4.0, split_line), split_text, _split_pixels,
				_split_color, Ink.stroke(2.0 if retro else maxf(2.0, _split_pixels * 0.08)), 0, drop, alpha)
		draw_set_transform(Vector2.ZERO)

	func _draw_watch(center: Vector2, radius: float, face: Color) -> void:
		var smooth := not retro
		draw_rect(Rect2(center + Vector2(-radius * 0.22, -radius * 1.55), Vector2(radius * 0.44, radius * 0.4)), face)
		draw_circle(center, radius + 2.0, OUTLINE, true, -1.0, smooth)
		draw_circle(center, radius, face, true, -1.0, smooth)
		draw_line(center, center + Vector2(0.0, -radius * 0.7), OUTLINE, 2.0, smooth)
		draw_line(center, center + Vector2(radius * 0.5, 0.0), OUTLINE, 2.0, smooth)


## Chevrons that point toward an upcoming boost lane and brighten as it nears.
class LaneCue extends HudWidget:
	const COLOR := Color("#7ff6e2")

	## 1 for the lane on the left of the chase view, 0 for the right, -1 when hidden.
	var side := -1
	var distance := 0
	## A spoken form of the cue, such as "◀ Boost lane 40 m".
	var text := ""
	var _clock := 0.0
	var _points := PackedVector2Array()

	func _ready() -> void:
		_points.resize(3)
		visible = false
		set_process(false)

	func set_cue(lane: int, metres: int) -> void:
		var shown := lane >= 0
		if lane == side and metres == distance:
			return
		side = lane
		distance = metres
		visible = shown
		set_process(shown)
		if shown:
			text = ("◀ Boost lane %d m" % metres) if lane == 1 else ("Boost lane %d m ▶" % metres)
		else:
			text = ""
		accessibility_name = text
		queue_redraw()

	func _process(delta: float) -> void:
		_clock += delta
		queue_redraw()

	func _draw() -> void:
		if side < 0:
			return
		var direction := -1.0 if side == 1 else 1.0
		var near := clampf(1.0 - distance / 140.0, 0.3, 1.0)
		var h := size.y
		var center := size * 0.5 + reveal_shift()
		var smooth := not retro
		for index in 3:
			var phase := fposmod(_clock * 2.6 - index * 0.28, 1.0)
			var glow := lerpf(0.35, 1.0, 1.0 - phase) * near
			var x := center.x + direction * (index - 1) * h * 0.62
			var tip := Vector2(x + direction * h * 0.28, center.y)
			_points[0] = tip + Vector2(-direction * h * 0.5, -h * 0.38)
			_points[1] = tip
			_points[2] = tip + Vector2(-direction * h * 0.5, h * 0.38)
			draw_polyline(_points, Color(OUTLINE, 0.8 * glow + 0.2), h * 0.3, smooth)
			draw_polyline(_points, Color(COLOR, glow), h * 0.17, smooth)
