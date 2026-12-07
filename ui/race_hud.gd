extends RefCounted
## Procedural race HUD widgets: item rings, the coin and lap strip, the place
## badge, race banners, the race clock and the boost lane cue. Every shape is
## drawn in code. Widgets hold a display font and a retro font so the Retro
## Arcade skin can switch without rebuilding the HUD.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const HeldItem := preload("res://racing/held_item.gd")
const RetroSprites := preload("res://ui/retro_sprites.gd")

const OUTLINE := Color("#161a35")
const SHADOW := Color(0.02, 0.03, 0.12, 0.42)
const PLATE := Color(0.0, 0.0, 0.0, 0.46)
const COIN_GOLD := Color("#ffd23f")
const DANGER := Color("#ff4b5c")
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
const GO_COLORS := [Color("#f4ff7a"), Color("#22b83a")]
const FINAL_LAP_COLORS := [Color("#ffe27a"), Color("#ff3424")]
const FINISH_COLORS := [Color("#ffffff"), Color("#ffbe12")]
const PLAIN_COLORS := [Color("#ffffff"), Color("#dfe6ff")]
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

	## Text as layered strokes: a soft drop shadow, a dark rim, a white inner rim and the fill.
	static func layered(canvas: CanvasItem, font: Font, at: Vector2, text: String, pixels: int, fill: Color,
			rim: int, inner: int, shadow: float) -> void:
		if shadow > 0.0:
			var drop := at + Vector2(0.0, shadow)
			canvas.draw_string_outline(font, drop, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, rim, SHADOW)
			canvas.draw_string(font, drop, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, SHADOW)
		canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, rim, OUTLINE)
		if inner > 0:
			canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, inner, Color.WHITE)
		canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, fill)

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

	## A spring that starts at 1 + kick and settles on 1.
	static func spring(t: float, kick: float, cycles := 1.25) -> float:
		var u := clampf(t, 0.0, 1.0)
		return 1.0 + kick * pow(1.0 - u, 2.0) * cos(u * PI * 2.0 * cycles)

	static func ease_out(t: float) -> float:
		var u := 1.0 - clampf(t, 0.0, 1.0)
		return 1.0 - u * u * u

	static func ease_in(t: float) -> float:
		var u := clampf(t, 0.0, 1.0)
		return u * u * u

	static func ease_back(t: float) -> float:
		var u := clampf(t, 0.0, 1.0) - 1.0
		return 1.0 + u * u * (2.7 * u + 1.7)

	static func outlined_label(parent: Control, bounds: Rect2, pixels: int, display: Font) -> Label:
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = bounds.position
		label.size = bounds.size
		label.pivot_offset = bounds.size / 2.0
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_meta("hud_pixels", pixels)
		label.add_theme_font_override("font", display)
		label.add_theme_font_size_override("font_size", pixels)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_outline_color", OUTLINE)
		label.add_theme_constant_override("outline_size", maxi(4, roundi(pixels * 0.22)))
		label.add_theme_color_override("font_shadow_color", SHADOW)
		label.add_theme_constant_override("shadow_offset_x", 0)
		label.add_theme_constant_override("shadow_offset_y", maxi(2, roundi(pixels * 0.08)))
		label.add_theme_constant_override("shadow_outline_size", maxi(4, roundi(pixels * 0.22)))
		parent.add_child(label)
		return label


## Base for HUD widgets. The reveal slides the drawing, never the node, because
## the race layout owns node positions.
class HudWidget extends Control:
	var retro := false:
		set(value):
			if retro == value:
				return
			retro = value
			_skin_changed()
			queue_redraw()
	var font: Font
	var retro_font: Font
	var reveal := 1.0:
		set(value):
			reveal = value
			modulate.a = clampf(value * 1.6, 0.0, 1.0)
			queue_redraw()
	var reveal_offset := Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _skin_changed() -> void:
		pass

	func active_font() -> Font:
		return retro_font if retro and retro_font != null else font

	func reveal_shift() -> Vector2:
		return reveal_offset * (1.0 - reveal)


## A round item box with a slot-machine roulette. The primary ring also shows
## stacked charges and the time left on timed items.
class ItemRing extends HudWidget:
	const SPIN_TIME := 0.8
	const LAND_TIME := 0.32
	const SLIDE_TIME := 0.2
	const POP_TIME := 0.18
	const OUT_TIME := 0.2
	const SPIN_ICONS := 12

	var primary := true
	var ring_color := Color.WHITE
	var trailing := false:
		set(value):
			if trailing != value:
				trailing = value
				_wake()
	var item := ""
	var charges := 0
	## The resting item icon. The roulette never replaces it, so tooltips and checks see the real item.
	var texture: Texture2D
	## The item button prompt for this driver's device.
	var control := ""
	var _single: Texture2D
	var _stacked := false
	var _use_time := 0.0
	var _use_peak := 0.0
	var _presence := 0.0
	var _presence_target := 0.0
	var _spin := -1.0
	var _land := -1.0
	var _slide := -1.0
	var _slide_from := Vector2.ZERO
	var _out := -1.0
	var _out_texture: Texture2D
	var _out_full := false
	var _reel: Array[Texture2D] = []
	var _rng := RandomNumberGenerator.new()
	var _clock := 0.0
	var _disc := PackedVector2Array()
	var _disc_uv := PackedVector2Array()
	var _gloss := PackedVector2Array()
	var _gloss_colors := PackedColorArray()
	static var _interior: GradientTexture2D

	func _ready() -> void:
		set_process(false)
		_build_geometry()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_build_geometry()

	func _skin_changed() -> void:
		_refresh_icons()

	func outer_radius() -> float:
		return minf(size.x, size.y) * 0.5 - 2.0

	func ring_width() -> float:
		return clampf(outer_radius() * 0.12, 3.0, 7.0)

	func inner_radius() -> float:
		return outer_radius() - ring_width()

	## Show an item. A newly granted item rolls through the roulette when animate is true.
	func set_item(value: String, count: int, use_time := 0.0, animate := true) -> void:
		_use_time = maxf(use_time, 0.0)
		_use_peak = maxf(_use_peak, _use_time) if _use_time > 0.0 else 0.0
		if value == item:
			if count < charges and not value.is_empty() and animate and _spin < 0.0:
				_out_texture = _single
				_out_full = false
				_out = 0.0
			if count != charges or _use_time > 0.0:
				charges = count
				_wake()
			return
		var previous := _single if _stacked and charges < 3 else texture
		var had_item := not item.is_empty()
		item = value
		charges = count
		_refresh_icons()
		_spin = -1.0
		_land = -1.0
		_slide = -1.0
		if value.is_empty():
			tooltip_text = ""
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			_presence_target = 0.0
			if had_item and animate:
				_out_texture = previous
				_out_full = true
				_out = 0.0
			else:
				_presence = 0.0
				_out = -1.0
		else:
			tooltip_text = ItemCatalog.get_display_name(value) + "\n" + ItemCatalog.get_description(value)
			mouse_filter = Control.MOUSE_FILTER_PASS
			_presence_target = 1.0
			_out = -1.0
			if animate:
				_start_spin()
			else:
				_presence = 1.0
		_wake()

	## Slide the current icon in from the second item slot instead of rolling the roulette.
	func promote_from(offset: Vector2) -> void:
		_spin = -1.0
		_land = -1.0
		_slide = 0.0
		_slide_from = offset
		_presence = 1.0
		_wake()

	## Empty the slot without the use animation, when its item moved to the other slot.
	func clear_quietly() -> void:
		set_item("", 0, 0.0, false)

	func rolling() -> bool:
		return _spin >= 0.0

	func _refresh_icons() -> void:
		var role := ItemCatalog.get_role(item)
		texture = RetroSprites.item_icon(retro, role, item)
		_stacked = HeldItem.STACK_CELLS.has(item)
		_single = RetroSprites.item_icon(retro, role) if _stacked else texture
		queue_redraw()

	func _start_spin() -> void:
		_reel.clear()
		var previous := -1
		var final_role := ItemCatalog.get_role(item)
		for index in SPIN_ICONS:
			var pick := _rng.randi_range(0, REEL_ROLES.size() - 1)
			while pick == previous or (index == SPIN_ICONS - 1 and REEL_ROLES[pick] == final_role):
				pick = (pick + 1) % REEL_ROLES.size()
			previous = pick
			_reel.append(RetroSprites.item_icon(retro, REEL_ROLES[pick]))
		_reel.append(texture)
		_spin = 0.0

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
		elif _land >= 0.0:
			_land += delta
			if _land >= LAND_TIME:
				_land = -1.0
		if _slide >= 0.0:
			_slide += delta
			if _slide >= SLIDE_TIME:
				_slide = -1.0
		if _out >= 0.0:
			_out += delta
			if _out >= OUT_TIME:
				_out = -1.0
		if _out < 0.0 or _presence_target > 0.0:
			_presence = move_toward(_presence, _presence_target, delta / POP_TIME)
		queue_redraw()
		set_process(_spin >= 0.0 or _land >= 0.0 or _slide >= 0.0 or _out >= 0.0
			or _presence != _presence_target or _use_time > 0.0 or trailing)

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
			_gloss_colors.append(Color(1.0, 1.0, 1.0, 0.2 * sin(PI * index / steps)))
		for index in steps + 1:
			var angle := lerpf(PI * 1.9, PI * 1.1, float(index) / steps)
			_gloss.append(center + Vector2(0.0, inner * 0.24) + Vector2.from_angle(angle) * inner * 0.84)
			_gloss_colors.append(Color(1.0, 1.0, 1.0, 0.0))
		queue_redraw()

	static func _interior_texture() -> GradientTexture2D:
		if _interior == null:
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
			gradient.colors = PackedColorArray([Color("#454a57e8"), Color("#1f222ae8"), Color("#0c0d12f0")])
			_interior = GradientTexture2D.new()
			_interior.gradient = gradient
			_interior.fill = GradientTexture2D.FILL_RADIAL
			_interior.fill_from = Vector2(0.5, 0.36)
			_interior.fill_to = Vector2(0.5, 1.04)
			_interior.width = 128
			_interior.height = 128
		return _interior

	func _presence_scale() -> float:
		if _presence_target > 0.0:
			return Ink.ease_back(_presence)
		return _presence * _presence * (3.0 - 2.0 * _presence)

	func _draw() -> void:
		var shown := _presence_scale()
		if shown <= 0.002 and _out < 0.0:
			return
		var center := size * 0.5
		var ring_scale := maxf(shown, 0.001) if _out < 0.0 or not _out_full else 1.0
		draw_set_transform(reveal_shift() + center * (1.0 - ring_scale), 0.0, Vector2.ONE * ring_scale)
		var inner := inner_radius()
		if retro:
			_draw_retro_frame(center)
		else:
			_draw_frame(center)
		var side := inner * 1.44
		if retro:
			side = maxf(32.0, floorf(side / 32.0) * 32.0)
		if _spin >= 0.0:
			_draw_reel(center, inner, side)
		elif texture != null:
			_draw_resting(center, side)
		if _out >= 0.0 and _out_texture != null:
			var u := _out / OUT_TIME
			var grow := 1.0 + 0.55 * Ink.ease_out(u)
			var piece := side * (1.0 if _out_full else 0.8) * grow
			var at := center + Vector2(0.0, -inner * 0.35 * u)
			draw_texture_rect(_out_texture, Rect2(at - Vector2.ONE * piece * 0.5, Vector2.ONE * piece), false,
				Color(1.0, 1.0, 1.0, 1.0 - u))
		if retro:
			_draw_retro_rim(center)
		else:
			_draw_rim(center)
		draw_set_transform(Vector2.ZERO)

	func _draw_frame(center: Vector2) -> void:
		var outer := outer_radius()
		draw_circle(center + Vector2(0.0, outer * 0.07), outer + 1.0, Color(0.0, 0.0, 0.0, 0.3), true, -1.0, true)
		draw_colored_polygon(_disc, Color.WHITE, _disc_uv, _interior_texture())
		draw_polygon(_gloss, _gloss_colors)

	func _draw_rim(center: Vector2) -> void:
		var outer := outer_radius()
		var width := ring_width()
		var color := ring_color
		if trailing:
			color = color.lerp(Color("#7ff6ff"), 0.45 + 0.35 * sin(_clock * 9.0))
		draw_arc(center, outer - width * 0.5, 0.0, TAU, 64, color, width, true)
		draw_arc(center, outer - width * 0.5, PI * 1.14, PI * 1.86, 24, Color(1.0, 1.0, 1.0, 0.4), width * 0.34, true)
		draw_arc(center, outer, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.42), 1.5, true)
		draw_arc(center, outer - width, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.32), 1.2, true)
		if _use_time > 0.0 and _use_peak > 0.0:
			var left := clampf(_use_time / _use_peak, 0.0, 1.0)
			var pulse := 1.0 if left > 0.3 else 0.65 + 0.35 * sin(_clock * 18.0)
			draw_arc(center, outer - width * 0.5, -PI / 2.0, -PI / 2.0 + TAU * left, 48,
				Color(COIN_GOLD, pulse), width * 0.82, true)
		if _land >= 0.0:
			var u := _land / LAND_TIME
			draw_arc(center, outer + 1.0 + width * 1.6 * u, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.85 * (1.0 - u)),
				width * (1.2 - u), true)
		_draw_pips(center, outer - width * 0.5, width)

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
			color = Color("#7ff6ff")
		draw_rect(Rect2(box.position + Vector2(width * 2.0, 0.0), Vector2(box.size.x - width * 4.0, width)), color)
		draw_rect(Rect2(box.position + Vector2(width * 2.0, box.size.y - width), Vector2(box.size.x - width * 4.0, width)),
			color)
		if _use_time > 0.0 and _use_peak > 0.0:
			var left := clampf(_use_time / _use_peak, 0.0, 1.0)
			draw_rect(Rect2(box.position + Vector2(width * 2.0, 0.0), Vector2((box.size.x - width * 4.0) * left, width)),
				COIN_GOLD)
		if _land >= 0.0 and fmod(_land, 0.1) < 0.05:
			draw_rect(box.grow(2.0), Color.WHITE, false, 2.0)
		_draw_pips(center, outer - width * 0.5, width)

	func _draw_pips(center: Vector2, radius: float, width: float) -> void:
		if _stacked or charges < 2 or texture == null or _spin >= 0.0:
			return
		var count := mini(charges, 8)
		var gap := 0.2
		var start := PI / 2.0 + gap * (count - 1) * 0.5
		var dot := maxf(2.0, width * 0.42)
		for index in count:
			var point := center + Vector2.from_angle(start - gap * index) * radius
			if retro:
				draw_rect(Rect2(point - Vector2.ONE * (dot + 1.0), Vector2.ONE * (dot + 1.0) * 2.0), OUTLINE)
				draw_rect(Rect2(point - Vector2.ONE * dot, Vector2.ONE * dot * 2.0), COIN_GOLD)
			else:
				draw_circle(point, dot + 1.2, OUTLINE, true, -1.0, true)
				draw_circle(point, dot, COIN_GOLD, true, -1.0, true)

	func _draw_resting(center: Vector2, side: float) -> void:
		var scale_now := 1.0
		var at := center
		if _land >= 0.0:
			scale_now = Ink.spring(_land / LAND_TIME, 0.26)
		elif _slide >= 0.0:
			var u := Ink.ease_out(_slide / SLIDE_TIME)
			at = center + _slide_from * (1.0 - u)
			scale_now = lerpf(0.45, 1.0, u)
		var piece := side * scale_now
		if _stacked and charges < 3 and _single != null:
			var small := piece * 0.8
			if charges >= 2:
				for offset: Vector2 in [Vector2(-0.17, -0.13), Vector2(0.17, 0.13)]:
					var spot := at + offset * piece
					draw_texture_rect(_single, Rect2(spot - Vector2.ONE * small * 0.5, Vector2.ONE * small), false)
			else:
				draw_texture_rect(_single, Rect2(at - Vector2.ONE * piece * 0.5, Vector2.ONE * piece), false)
			return
		draw_texture_rect(texture, Rect2(at - Vector2.ONE * piece * 0.5, Vector2.ONE * piece), false)

	func _draw_reel(center: Vector2, inner: float, side: float) -> void:
		var u := clampf(_spin / SPIN_TIME, 0.0, 1.0)
		var last := float(_reel.size() - 1)
		var travel := last * (1.0 - pow(1.0 - u, 2.4))
		var speed := last * 2.4 * pow(1.0 - u, 1.4) / SPIN_TIME
		var spacing := side * 1.1
		var limit := inner * (1.0 if retro else 0.86)
		var blur := clampf((speed - 7.0) / 16.0, 0.0, 1.0)
		var reach := limit / spacing + 1.0
		var first := maxi(0, floori(travel - reach))
		var final := mini(_reel.size() - 1, ceili(travel + reach))
		for index in range(first, final + 1):
			var y := (travel - index) * spacing
			var fade := 1.0 - smoothstep(limit * 0.4, limit + side * 0.32, absf(y))
			if fade <= 0.0:
				continue
			var at := center + Vector2(0.0, y)
			_draw_clipped(_reel[index], at, side, center.y - limit, center.y + limit, Color(1.0, 1.0, 1.0, fade))
			if blur > 0.0:
				for tap: float in [-1.0, 1.0]:
					_draw_clipped(_reel[index], at + Vector2(0.0, tap * spacing * 0.14 * blur), side,
						center.y - limit, center.y + limit, Color(1.0, 1.0, 1.0, fade * 0.32 * blur))

	func _draw_clipped(icon: Texture2D, at: Vector2, side: float, top: float, bottom: float, tint: Color) -> void:
		if icon == null:
			return
		var rect := Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		var y0 := maxf(rect.position.y, top)
		var y1 := minf(rect.end.y, bottom)
		if y1 <= y0:
			return
		var source := icon.get_size()
		var from := (y0 - rect.position.y) / side
		var to := (y1 - rect.position.y) / side
		draw_texture_rect_region(icon, Rect2(rect.position.x, y0, side, y1 - y0),
			Rect2(0.0, from * source.y, source.x, (to - from) * source.y), tint)


## Coins and laps on two translucent plates. Battles show shields and points instead.
class CoinLapStrip extends HudWidget:
	const COIN_SPIN := 0.34
	const POP_TIME := 0.3
	const FLASH_TIME := 0.5
	const CLOTH := Color("#1d2030")

	var coins: Label
	var lap: Label
	var battle_mode := -1
	var max_coins := 10
	var _coin_value := -1
	var _lap_value := -1
	var _lap_total := 3
	var _coin_spin := -1.0
	var _coin_pop := -1.0
	var _coin_loss := -1.0
	var _lap_pulse := -1.0
	var _icon: Texture2D
	var _plates: Array[Rect2] = [Rect2(), Rect2()]
	var _plate_style := StyleBoxFlat.new()
	var _star := PackedVector2Array()
	var _flag := PackedVector2Array()
	var _cells: Array[PackedVector2Array] = []

	func setup(mode: int, pixels: int) -> void:
		battle_mode = mode
		_plate_style.bg_color = PLATE
		_plate_style.anti_aliasing = true
		_plate_style.corner_detail = 8
		coins = Ink.outlined_label(self, Rect2(), pixels, active_font())
		lap = Ink.outlined_label(self, Rect2(), pixels, active_font())
		coins.text = "00" if mode < 0 else "0"
		lap.text = "1/3" if mode < 0 else "0"
		_icon = RetroSprites.item_icon(retro, ItemCatalog.Role.TOKEN)
		_layout()
		set_process(false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED and coins != null:
			_layout()

	func _skin_changed() -> void:
		_icon = RetroSprites.item_icon(retro, ItemCatalog.Role.TOKEN)

	func _layout() -> void:
		var h := size.y
		var first := h * (2.2 if battle_mode < 0 else 2.0)
		var gap := roundf(h * 0.12)
		_plates[0] = Rect2(0.0, 0.0, first, h)
		_plates[1] = Rect2(first + gap, 0.0, size.x - first - gap, h)
		_plate_style.set_corner_radius_all(int(h * 0.24))
		var icon_room := h * 0.92
		coins.position = Vector2(icon_room, 0.0)
		coins.size = Vector2(first - icon_room - h * 0.12, h)
		lap.position = Vector2(_plates[1].position.x + icon_room, 0.0)
		lap.size = Vector2(_plates[1].size.x - icon_room - h * 0.12, h)
		for label: Label in [coins, lap]:
			label.pivot_offset = Vector2(label.size.x * 0.35, label.size.y * 0.5)
		lap.visible = battle_mode != 1 and battle_mode != 2
		_star = Ink.star(Vector2(h * 0.48, h * 0.5), h * 0.33, h * 0.15)
		_build_flag(Vector2(_plates[1].position.x + h * 0.2, h * 0.2), h * 0.6)
		queue_redraw()

	func _build_flag(origin: Vector2, extent: float) -> void:
		var cell := extent * 0.26
		var lean := extent * 0.08
		_cells.clear()
		_flag = PackedVector2Array([
			origin + Vector2(extent * 0.12 + lean, -extent * 0.04),
			origin + Vector2(extent * 0.12 + cell * 3.0 + lean + 2.0, -extent * 0.04),
			origin + Vector2(extent * 0.12 + cell * 3.0 + 2.0, cell * 3.0 + 2.0),
			origin + Vector2(extent * 0.12, cell * 3.0 + 2.0),
		])
		for row in 3:
			for column in 3:
				if (row + column) % 2 == 1:
					continue
				var top := origin + Vector2(extent * 0.12 + 1.0 + column * cell + lean * (1.0 - row / 3.0), 1.0 + row * cell)
				var shift := lean / 3.0
				_cells.append(PackedVector2Array([top, top + Vector2(cell, 0.0),
					top + Vector2(cell - shift, cell), top + Vector2(-shift, cell)]))

	func set_coins(value: int) -> void:
		if value == _coin_value:
			return
		if _coin_value >= 0:
			if value > _coin_value:
				_coin_spin = 0.0
				_coin_pop = 0.0
			else:
				_coin_loss = 0.0
		_coin_value = value
		coins.text = "%02d" % value
		var full := value >= max_coins
		coins.add_theme_color_override("font_color", COIN_GOLD if full else Color.WHITE)
		set_process(true)

	func set_lap(value: int, total: int) -> void:
		if value == _lap_value and total == _lap_total:
			return
		if _lap_value >= 0 and value > _lap_value:
			_lap_pulse = 0.0
			set_process(true)
		_lap_value = value
		_lap_total = total
		lap.text = "%d/%d" % [value, total]
		lap.add_theme_color_override("font_color", Color("#ffcf4a") if value >= total and total > 1 else Color.WHITE)

	func pulse_lap() -> void:
		_lap_pulse = 0.0
		set_process(true)

	func set_battle(points: int, shields: int) -> void:
		var first := shields if battle_mode == 0 else points
		if coins.text != str(first):
			if _coin_value >= 0:
				_coin_pop = 0.0
				set_process(true)
			coins.text = str(first)
		_coin_value = first
		if battle_mode == 0 and lap.text != str(points):
			lap.text = str(points)
			_lap_pulse = 0.0
			set_process(true)

	func _process(delta: float) -> void:
		for name: StringName in [&"_coin_spin", &"_coin_pop", &"_coin_loss", &"_lap_pulse"]:
			var value: float = get(name)
			if value >= 0.0:
				value += delta
				set(name, value if value < (COIN_SPIN if name == &"_coin_spin" else FLASH_TIME) else -1.0)
		coins.scale = Vector2.ONE * (Ink.spring(_coin_pop / POP_TIME, 0.3) if _coin_pop >= 0.0 and _coin_pop < POP_TIME else 1.0)
		if _coin_loss >= 0.0:
			var u := _coin_loss / FLASH_TIME
			coins.self_modulate = Color("#ff6f6f").lerp(Color.WHITE, u)
			coins.position.x = size.y * 0.92 + sin(_coin_loss * 60.0) * 3.0 * (1.0 - u)
		else:
			coins.self_modulate = Color.WHITE
			coins.position.x = size.y * 0.92
		if _lap_pulse >= 0.0 and _lap_pulse < POP_TIME:
			lap.scale = Vector2.ONE * Ink.spring(_lap_pulse / POP_TIME, 0.4)
			lap.self_modulate = Color("#fff6b0").lerp(Color.WHITE, _lap_pulse / POP_TIME)
		else:
			lap.scale = Vector2.ONE
			lap.self_modulate = Color.WHITE
		queue_redraw()
		set_process(_coin_spin >= 0.0 or _coin_pop >= 0.0 or _coin_loss >= 0.0 or _lap_pulse >= 0.0)

	func _draw() -> void:
		var h := size.y
		for index in 2:
			if index == 1 and not lap.visible:
				continue
			if retro:
				Ink.pixel_plate(self, _plates[index], PLATE, 2.0)
			else:
				draw_style_box(_plate_style, _plates[index])
		var icon_center := Vector2(h * 0.5, h * 0.5)
		if battle_mode < 0:
			_draw_coin(icon_center, h * 0.36)
			_draw_flag()
		elif battle_mode == 0:
			_draw_pennant(icon_center, h * 0.34)
			_draw_star(Vector2(_plates[1].position.x, 0.0))
		else:
			_draw_star(Vector2.ZERO)

	func _draw_coin(center: Vector2, radius: float) -> void:
		var turn := 1.0
		if _coin_spin >= 0.0:
			turn = cos(_coin_spin / COIN_SPIN * TAU)
		var squash := maxf(absf(turn), 0.12)
		if _icon == null:
			return
		draw_set_transform(Vector2(center.x * (1.0 - squash), 0.0), 0.0, Vector2(squash, 1.0))
		draw_texture_rect(_icon, Rect2(center - Vector2.ONE * radius * 1.1, Vector2.ONE * radius * 2.2), false)
		draw_set_transform(Vector2.ZERO)

	func _draw_flag() -> void:
		var h := size.y
		var origin := Vector2(_plates[1].position.x + h * 0.2, h * 0.2)
		var extent := h * 0.6
		draw_line(origin + Vector2(extent * 0.1, -extent * 0.06), origin + Vector2(extent * 0.02, extent * 1.06),
			OUTLINE, maxf(3.5, h * 0.1), not retro)
		draw_line(origin + Vector2(extent * 0.1, -extent * 0.04), origin + Vector2(extent * 0.03, extent * 1.04),
			Color.WHITE, maxf(1.8, h * 0.05), not retro)
		draw_colored_polygon(_flag, OUTLINE)
		var cloth := _flag.duplicate() if false else _flag
		draw_colored_polygon(cloth, CLOTH)
		for cell in _cells:
			draw_colored_polygon(cell, Color.WHITE)
		draw_polyline(_flag, OUTLINE, 1.5, not retro)
		draw_line(_flag[3], _flag[0], OUTLINE, 1.5, not retro)

	func _draw_pennant(center: Vector2, radius: float) -> void:
		var pole := center + Vector2(-radius * 0.6, -radius)
		draw_line(pole, pole + Vector2(0.0, radius * 2.0), OUTLINE, 4.0, not retro)
		draw_line(pole, pole + Vector2(0.0, radius * 2.0), Color.WHITE, 2.0, not retro)
		var cloth := PackedVector2Array([pole + Vector2(1.0, 0.0), pole + Vector2(radius * 1.6, radius * 0.45),
			pole + Vector2(1.0, radius * 0.95)])
		draw_colored_polygon(cloth, Color("#ffd23f"))
		draw_polyline(PackedVector2Array([cloth[0], cloth[1], cloth[2], cloth[0]]), OUTLINE, 1.5, not retro)

	func _draw_star(origin: Vector2) -> void:
		draw_set_transform(origin)
		var outline := PackedVector2Array(_star)
		outline.append(_star[0])
		draw_colored_polygon(_star, COIN_GOLD)
		draw_polyline(outline, OUTLINE, 2.0, not retro)
		draw_set_transform(Vector2.ZERO)


## The race position: a huge gradient numeral with a smaller suffix.
class PlaceBadge extends HudWidget:
	const FLIP_TIME := 0.08
	const BOUNCE_TIME := 0.42

	var place := 0
	## Ordinal text such as "1ST", for accessibility and checks.
	var text := ""
	var player_tint := false
	var tint := Color.WHITE
	var digit_pixels := 150
	var suffix_pixels := 56
	var spotlight := 0.0:
		set(value):
			spotlight = value
			queue_redraw()
	var spotlight_offset := Vector2.ZERO
	var spotlight_scale := 1.6
	var _digits := ""
	var _suffix := ""
	var _old_digits := ""
	var _old_suffix := ""
	var _digit_width := 0.0
	var _suffix_width := 0.0
	var _old_digit_width := 0.0
	var _old_suffix_width := 0.0
	var _change := -1.0
	var _gradient: ShaderMaterial

	func _ready() -> void:
		_gradient = Ink.gradient_material(Color.WHITE, Color.WHITE)
		material = _gradient
		set_process(false)
		_apply_colors()
		_update_ranges()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_update_ranges()

	func _skin_changed() -> void:
		_measure()
		_apply_colors()

	func set_place(value: int, animate := true) -> void:
		if value == place:
			return
		var had_place := place > 0
		_old_digits = _digits
		_old_suffix = _suffix
		_old_digit_width = _digit_width
		_old_suffix_width = _suffix_width
		place = value
		_digits = str(value)
		_suffix = Ink.ordinal_suffix(value)
		text = _digits + _suffix.to_upper()
		_measure()
		_apply_colors()
		if animate and had_place and is_visible_in_tree():
			_change = 0.0
			set_process(true)
		queue_redraw()

	func set_player_tint(color: Color, enabled: bool) -> void:
		tint = color
		player_tint = enabled
		_apply_colors()

	func _measure() -> void:
		var display := active_font()
		if display == null:
			return
		_digit_width = display.get_string_size(_digits, HORIZONTAL_ALIGNMENT_LEFT, -1, digit_pixels).x
		_suffix_width = display.get_string_size(_suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, suffix_pixels).x
		queue_redraw()

	func _apply_colors() -> void:
		if _gradient == null:
			return
		var top: Color
		var bottom: Color
		if player_tint:
			top = tint.lerp(Color.WHITE, 0.62)
			bottom = Color.from_hsv(tint.h, minf(1.0, tint.s * 1.5 + 0.1), tint.v * 0.92)
		else:
			var pair: Array = PLACE_COLORS[clampi(place - 1, 0, PLACE_COLORS.size() - 1)]
			top = pair[0]
			bottom = pair[1]
		Ink.set_gradient(_gradient, top, bottom, 4 if retro else 0)

	func _baseline() -> float:
		return size.y - digit_pixels * 0.08

	func _update_ranges() -> void:
		if _gradient == null:
			return
		var baseline := _baseline()
		Ink.set_ranges(_gradient, Vector2(baseline - digit_pixels * 0.72, baseline),
			Vector2(baseline - suffix_pixels * 0.74, baseline))

	func _process(delta: float) -> void:
		_change += delta
		if _change >= FLIP_TIME + BOUNCE_TIME:
			_change = -1.0
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var display := active_font()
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
			stretch = Vector2(1.0 + 0.12 * u, maxf(1.0 - u, 0.02))
		elif _change >= FLIP_TIME:
			var u := (_change - FLIP_TIME) / BOUNCE_TIME
			var bounce := Ink.spring(u, 0.34)
			stretch = Vector2(bounce, bounce * minf(1.0, 0.2 + u * 6.0))
		var baseline := _baseline()
		var pad := digit_pixels * 0.06
		var suffix_x := size.x - suffix_width - pad
		var digit_x := suffix_x - digit_width + digit_pixels * 0.05
		var pivot := Vector2((digit_x + size.x) * 0.5, baseline - digit_pixels * 0.36)
		var spot := smoothstep(0.0, 1.0, spotlight)
		var scale_now := stretch * lerpf(1.0, spotlight_scale, spot)
		var offset := reveal_shift() + spotlight_offset * spot
		draw_set_transform(offset + pivot - pivot * scale_now, 0.0, scale_now)
		var rim := maxi(6, roundi(digit_pixels * 0.11))
		var inner := maxi(3, roundi(digit_pixels * 0.05))
		var suffix_rim := maxi(4, roundi(suffix_pixels * 0.2))
		var suffix_inner := maxi(2, roundi(suffix_pixels * 0.09))
		if retro:
			rim = maxi(4, roundi(digit_pixels * 0.07))
			inner = 0
			suffix_rim = maxi(3, roundi(suffix_pixels * 0.12))
			suffix_inner = 0
		Ink.layered(self, display, Vector2(digit_x, baseline), digits, digit_pixels, KEY_FILL, rim, inner,
			digit_pixels * 0.045)
		Ink.layered(self, display, Vector2(suffix_x, baseline), suffix, suffix_pixels, KEY_SUFFIX, suffix_rim,
			suffix_inner, suffix_pixels * 0.06)
		draw_set_transform(Vector2.ZERO)


## Full-view race announcements: the 3-2-1-GO countdown, FINAL LAP, FINISH! and short notes.
class RaceBanner extends HudWidget:
	enum Kind { NONE, COUNT, GO, PLAIN, FINAL_LAP, FINISH, NOTE }
	const COUNT_TIME := 1.0
	const GO_TIME := 0.95
	const SWEEP_IN := 0.3
	const SWEEP_HOLD := 1.3
	const SWEEP_OUT := 0.28
	const FINISH_HOLD := 2.5
	const NOTE_TIME := 1.6

	var compact := false
	## The text currently announced, or empty.
	var text := ""
	var _kind := Kind.NONE
	var _display := ""
	var _pixels := 200
	var _width := 0.0
	var _time := 0.0
	var _gradient: ShaderMaterial
	var _note_style := StyleBoxFlat.new()

	func _ready() -> void:
		_gradient = Ink.gradient_material(Color.WHITE, Color.WHITE)
		material = _gradient
		_note_style.bg_color = Color(0.03, 0.04, 0.1, 0.62)
		_note_style.set_corner_radius_all(14)
		_note_style.anti_aliasing = true
		set_process(false)

	func _skin_changed() -> void:
		if _kind != Kind.NONE:
			_measure()
			var pair := _colors()
			Ink.set_gradient(_gradient, pair[0], pair[1], 4 if retro else 0)

	func announce(value: String) -> void:
		if value == text:
			return
		text = value
		_time = 0.0
		if value.is_empty():
			if _kind == Kind.COUNT or _kind == Kind.GO or _kind == Kind.PLAIN:
				_kind = Kind.NONE
			queue_redraw()
			return
		var kind := Kind.PLAIN
		var display := value
		if value in ["1", "2", "3"]:
			kind = Kind.COUNT
		elif value == "GO!":
			kind = Kind.GO
		elif value == "FINAL LAP":
			kind = Kind.FINAL_LAP
		elif value == "FINISHED":
			kind = Kind.FINISH
			display = "FINISH!"
		_show(kind, display)

	## A short note that fades on its own, for messages without a dedicated cue.
	func note(value: String) -> void:
		text = value
		_time = 0.0
		_show(Kind.NOTE, value)

	func clear() -> void:
		text = ""
		_kind = Kind.NONE
		set_process(false)
		queue_redraw()

	func busy_with(value: String) -> bool:
		return text == value and _kind != Kind.NONE

	func _show(kind: Kind, display: String) -> void:
		_kind = kind
		_display = display
		match kind:
			Kind.COUNT:
				_pixels = 150 if compact else 236
			Kind.GO:
				_pixels = 132 if compact else 210
			Kind.FINAL_LAP:
				_pixels = 62 if compact else 96
			Kind.FINISH:
				_pixels = 86 if compact else 136
			Kind.NOTE:
				_pixels = 24 if compact else 30
			_:
				_pixels = 46 if compact else 66
		_measure()
		var pair := _colors()
		Ink.set_gradient(_gradient, pair[0], pair[1], 4 if retro else 0)
		set_process(true)
		queue_redraw()

	func _colors() -> Array:
		match _kind:
			Kind.COUNT:
				return COUNT_COLORS.get(_display, PLAIN_COLORS)
			Kind.GO:
				return GO_COLORS
			Kind.FINAL_LAP:
				return FINAL_LAP_COLORS
			Kind.FINISH:
				return FINISH_COLORS
		return PLAIN_COLORS

	func _measure() -> void:
		var display := active_font()
		if display != null:
			_width = display.get_string_size(_display, HORIZONTAL_ALIGNMENT_LEFT, -1, _pixels).x

	func _process(delta: float) -> void:
		_time += delta
		var done := false
		match _kind:
			Kind.FINAL_LAP:
				done = _time >= SWEEP_IN + SWEEP_HOLD + SWEEP_OUT
			Kind.FINISH:
				done = _time >= FINISH_HOLD + 0.35
			Kind.NOTE:
				done = _time >= NOTE_TIME
			Kind.GO:
				done = _time >= GO_TIME
			Kind.NONE:
				done = true
		if done:
			_kind = Kind.NONE
			if text != "3" and text != "2" and text != "1" and text != "HOST PAUSED":
				text = ""
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		if _kind == Kind.NONE:
			return
		var display := active_font()
		if display == null:
			return
		var center := size * Vector2(0.5, 0.42)
		var scale_now := 1.0
		var alpha := 1.0
		var spin := 0.0
		var shift := Vector2.ZERO
		match _kind:
			Kind.COUNT:
				center = size * Vector2(0.5, 0.4)
				if _time < 0.15:
					scale_now = lerpf(0.25, 1.16, Ink.ease_out(_time / 0.15))
				elif _time < 0.3:
					scale_now = lerpf(1.16, 1.0, smoothstep(0.15, 0.3, _time))
				else:
					scale_now = 1.0 - 0.07 * smoothstep(0.3, COUNT_TIME, _time)
				alpha = 1.0 - smoothstep(0.84, COUNT_TIME, _time)
				_draw_burst(center, _time / 0.42, Color(_colors()[1], 0.55))
			Kind.GO:
				if _time < 0.16:
					scale_now = lerpf(0.5, 1.22, Ink.ease_back(_time / 0.16))
				elif _time < 0.5:
					scale_now = lerpf(1.22, 1.0, smoothstep(0.16, 0.5, _time))
				else:
					scale_now = lerpf(1.0, 1.7, Ink.ease_in((_time - 0.5) / (GO_TIME - 0.5)))
				alpha = 1.0 - smoothstep(0.55, GO_TIME, _time)
				_draw_streaks(center, _time / 0.6)
			Kind.FINAL_LAP:
				center = size * Vector2(0.5, 0.3)
				var travel := size.x * 0.75
				if _time < SWEEP_IN:
					shift.x = travel * (1.0 - Ink.ease_out(_time / SWEEP_IN))
				elif _time < SWEEP_IN + SWEEP_HOLD:
					shift.x = -14.0 * (_time - SWEEP_IN) / SWEEP_HOLD
				else:
					shift.x = -14.0 - travel * Ink.ease_in((_time - SWEEP_IN - SWEEP_HOLD) / SWEEP_OUT)
				_draw_ribbon(center + shift, alpha)
			Kind.FINISH:
				center = size * Vector2(0.5, 0.38)
				var impact := 0.2
				if _time < impact:
					scale_now = lerpf(2.6, 1.0, Ink.ease_in(_time / impact))
					spin = -0.14 * (1.0 - _time / impact)
				else:
					var settle := _time - impact
					spin = 0.07 * exp(-7.0 * settle) * sin(settle * 30.0)
					scale_now = 1.0 + 0.08 * exp(-9.0 * settle) * cos(settle * 26.0)
					_draw_burst(center, settle / 0.35, Color(1.0, 0.9, 0.5, 0.6))
				alpha = minf(1.0, _time / 0.08) * (1.0 - smoothstep(FINISH_HOLD, FINISH_HOLD + 0.35, _time))
			Kind.NOTE:
				center = Vector2(size.x * 0.5, size.y - (64.0 if compact else 104.0))
				alpha = minf(1.0, _time / 0.12) * (1.0 - smoothstep(NOTE_TIME - 0.3, NOTE_TIME, _time))
				var plate := Rect2(center - Vector2(_width * 0.5 + 22.0, _pixels * 0.78),
					Vector2(_width + 44.0, _pixels * 1.5))
				draw_style_box(_note_style, plate)
			Kind.PLAIN:
				alpha = minf(1.0, _time / 0.15)
				var plate := Rect2(center - Vector2(_width * 0.5 + 34.0, _pixels * 0.74),
					Vector2(_width + 68.0, _pixels * 1.42))
				draw_style_box(_note_style, plate)
		if alpha <= 0.0:
			return
		modulate.a = alpha
		var baseline := center.y + _pixels * 0.36
		var at := Vector2(center.x - _width * 0.5, baseline) + shift
		var pivot := center + shift
		Ink.set_ranges(_gradient, Vector2(baseline - _pixels * 0.74, baseline), Vector2(baseline - _pixels * 0.74, baseline))
		var transform := Transform2D(spin, Vector2.ONE * scale_now, 0.0, pivot) * Transform2D(0.0, -pivot)
		draw_set_transform_matrix(transform)
		var rim := maxi(6, roundi(_pixels * 0.1))
		var inner := maxi(3, roundi(_pixels * 0.045))
		if _kind == Kind.NOTE or _kind == Kind.PLAIN:
			rim = maxi(4, roundi(_pixels * 0.16))
			inner = 0
		if retro:
			rim = maxi(4, roundi(_pixels * 0.07))
			inner = 0
		Ink.layered(self, display, at, _display, _pixels, KEY_FILL, rim, inner, _pixels * 0.05)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _draw_burst(center: Vector2, progress: float, color: Color) -> void:
		if progress >= 1.0 or progress < 0.0:
			return
		var radius := _pixels * (0.35 + 0.55 * Ink.ease_out(progress))
		var fade := 1.0 - progress
		if retro:
			var box := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
			draw_rect(box, Color(color, color.a * fade), false, 4.0)
			return
		draw_arc(center, radius, 0.0, TAU, 64, Color(color, color.a * fade), maxf(2.0, 14.0 * fade), true)

	func _draw_streaks(center: Vector2, progress: float) -> void:
		if progress >= 1.0:
			return
		var reach := _pixels * (0.7 + 1.6 * Ink.ease_out(progress))
		var fade := 1.0 - progress
		for index in 16:
			var direction := Vector2.from_angle(index * TAU / 16.0 + 0.1)
			var start := center + direction * reach * 0.62
			var finish := center + direction * reach
			draw_line(start, finish, Color(0.85, 1.0, 0.5, 0.75 * fade), maxf(2.0, 7.0 * fade), not retro)

	func _draw_ribbon(center: Vector2, alpha: float) -> void:
		var half := Vector2(_width * 0.5 + _pixels * 0.9, _pixels * 0.62)
		var slant := _pixels * 0.35
		var band := PackedVector2Array([
			center + Vector2(-half.x + slant, -half.y), center + Vector2(half.x + slant, -half.y),
			center + Vector2(half.x - slant, half.y), center + Vector2(-half.x - slant, half.y),
		])
		draw_colored_polygon(band, Color(0.45, 0.02, 0.06, 0.5 * alpha))
		draw_line(band[0], band[1], Color(1.0, 0.8, 0.3, 0.8 * alpha), 3.0, not retro)
		draw_line(band[3], band[2], Color(1.0, 0.8, 0.3, 0.8 * alpha), 3.0, not retro)


## The race timer. Time trials show it as large outlined numerals. Battles and
## Grand Prix deadlines use a plate with a stopwatch at the top of the view.
class RaceClock extends HudWidget:
	var label: Label
	var plate := false
	var warning := false:
		set(value):
			if warning != value:
				warning = value
				if label != null:
					label.add_theme_color_override("font_color", Color("#ff5a5a") if value else Color.WHITE)
				queue_redraw()
	var _style := StyleBoxFlat.new()

	func setup(pixels: int, align: HorizontalAlignment) -> void:
		_style.bg_color = PLATE
		_style.set_corner_radius_all(int(size.y * 0.3))
		_style.anti_aliasing = true
		label = Ink.outlined_label(self, Rect2(Vector2.ZERO, size), pixels, active_font())
		label.horizontal_alignment = align
		label.text = "0:00.000"

	func set_plate(enabled: bool) -> void:
		if plate == enabled:
			return
		plate = enabled
		label.position.x = size.y * 0.95 if enabled else 0.0
		label.size.x = size.x - label.position.x - (size.y * 0.3 if enabled else 0.0)
		queue_redraw()

	func _draw() -> void:
		if not plate:
			return
		if retro:
			Ink.pixel_plate(self, Rect2(Vector2.ZERO, size), PLATE, 2.0)
		else:
			draw_style_box(_style, Rect2(Vector2.ZERO, size))
		var center := Vector2(size.y * 0.52, size.y * 0.54)
		var radius := size.y * 0.27
		var face := Color("#ff5a5a") if warning else Color.WHITE
		draw_rect(Rect2(center + Vector2(-radius * 0.22, -radius * 1.5), Vector2(radius * 0.44, radius * 0.38)), face)
		draw_circle(center, radius + 2.0, OUTLINE, true, -1.0, not retro)
		draw_circle(center, radius, face, true, -1.0, not retro)
		draw_line(center, center + Vector2(0.0, -radius * 0.7), OUTLINE, 2.0, not retro)
		draw_line(center, center + Vector2(radius * 0.5, 0.0), OUTLINE, 2.0, not retro)


## Chevrons that point toward an upcoming boost lane and brighten as it nears.
class LaneCue extends HudWidget:
	const COLOR := Color("#7ff6e2")

	## 1 for the lane on the left of the chase view, 0 for the right, -1 when hidden.
	var side := -1
	var distance := 0
	var _clock := 0.0

	func set_cue(lane: int, metres: int) -> void:
		var shown := lane >= 0
		if lane == side and metres == distance:
			return
		side = lane
		distance = metres
		visible = shown
		set_process(shown)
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
		var center := size * 0.5
		for index in 3:
			var phase := fposmod(_clock * 2.6 - index * 0.28, 1.0)
			var glow := lerpf(0.35, 1.0, 1.0 - phase) * near
			var x := center.x + direction * (index - 1) * h * 0.62
			var tip := Vector2(x + direction * h * 0.28, center.y)
			var points := PackedVector2Array([tip + Vector2(-direction * h * 0.5, -h * 0.38), tip,
				tip + Vector2(-direction * h * 0.5, h * 0.38)])
			draw_polyline(points, Color(OUTLINE, 0.8 * glow + 0.2), h * 0.3, not retro)
			draw_polyline(points, Color(COLOR, glow), h * 0.17, not retro)
