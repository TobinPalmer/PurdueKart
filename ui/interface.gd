extends CanvasLayer

signal engine_class_requested(cc: int)
signal start_requested(track: int, players: int)
signal time_trial_requested(track: int)
signal championship_requested(track: int, players: int)
signal championship_advance_requested
signal championship_restart_requested
signal spectator_cycle_requested(screen: int, direction: int)
signal host_grand_prix_requested(track: int)
signal battle_requested(mode: int, players: int)
signal menu_requested
signal restart_requested
signal resume_requested
signal host_requested(track: int)
signal join_requested(address: String)
signal lan_search_requested
signal cancel_network_requested
signal handling_requested(value: Vector3)
signal graphics_quality_requested(value: int)
signal graphics_feature_requested(key: String, enabled: bool)
signal driver_selection_requested(slot: int, driver: int)
signal kart_selection_requested(slot: int, chassis: int)
signal paint_selection_requested(slot: int, paint: int)
signal touch_settings_requested(settings: Dictionary)
signal tilt_center_requested

const EngineClass := preload("res://racing/engine_class.gd")
const Campus := preload("res://map/campus.gd")
const ItemField := preload("res://racing/item_field.gd")
const SIZE := Vector2(1280, 720)
const PORTRAIT_SIZE := Vector2(640, 1320)
const INK := Color("#18231e")
const PAPER := Color("#fff6dc")
const GOLD := Color("#ffc951")
const FRAME := Color("#607468")
const PANEL := Color("#25382f")
const BLUE := Color("#a1ddf7")
const PLAYER_TINTS := [GOLD, BLUE, Color("#ff8f86"), Color("#bda8ff")]
const BOOST := Color("#99eed8")
const MAP_PAPER := Color("#f6e9bf")
const Kart := preload("res://racing/kart.gd")
const BattleArena := preload("res://map/battle_arena.gd")
const DriverRoster := preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const RacerSelect := preload("res://ui/racer_select.gd")
const ItemCatalog := preload("res://racing/item_catalog.gd")
const RetroSprites := preload("res://ui/retro_sprites.gd")
const RetroSurface := preload("res://ui/retro_surface.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const MenuKit := preload("res://ui/menu_kit.gd")
## Race announcement kinds for announce(), from least to most important.
const Announcement := RaceHud.RaceBanner.Kind
const GraphicsQuality := preload("res://presentation.gd").Quality
const GRAPHICS_NAMES := ["Performance", "Balanced", "High", "Ultra", "Kyle's Computer Mode", "Retro Arcade"]
const GRAPHICS_DESCRIPTIONS := [
	"Lower 3D resolution and lighter shadows for slower GPUs.",
	"Native 3D resolution with moderate shadows and shading.",
	"Photographic surfaces and stronger shadow detail.",
	"Full photographic materials and the highest supported lighting detail.",
	"Low-resolution 3D with crisp pixels and a sharp HUD.",
	"Pixel art and chiptune music over full 3D lighting.",
]
## The graphics features: settings key, toggle label and tooltip.
const GRAPHICS_FEATURES := [
	["shadows", "Shadows", "Directional shadows cast by the sun"],
	["soft_shadows", "Soft Shadows", "Softens shadows from the sun and overhead fixtures"],
	["local_shadows", "Fixture Shadows", "Shadows under overhead lights in tunnels and interiors"],
	["global_illumination", "Global Illumination", "Light that bounces off walls and the ground"],
	["screen_indirect", "Screen-Space Lighting", "Adds indirect light from visible surfaces"],
	["reflections", "Reflections", "Sky reflections and screen-space reflections where supported"],
	["ambient_occlusion", "Ambient Occlusion", "Contact shading in corners and under objects"],
	["volumetric_fog", "Volumetric Atmosphere", "Light scattering through air"],
	["distance_haze", "Distance Haze", "Softens distant scenery"],
	["photographic_sky", "Photographic HDR Sky", "Real daylight panorama and sky reflections"],
	["photo_materials", "Photographic Materials", "Detailed road, wall, grass and paving textures"],
	["glow", "Bloom", "Soft glow around bright lights"],
	["temporal_aa", "Temporal Antialiasing", "Reduces flicker along fine edges"],
	["spatial_aa", "Spatial Antialiasing", "Smooths jagged edges within each frame"],
	["film_tonemap", "Film Tone Mapping", "Keeps bright highlights and colors balanced"],
	["anisotropy", "High Texture Filtering", "Keeps road textures sharp at shallow angles"],
	["full_resolution", "Native 3D Resolution", "Turns off reduced-resolution rendering"],
	["high_geometry", "High Geometry Detail", "Holds detail farther from the camera"],
]
## The Graphics footer once a feature differs from its preset, also added to that preset's tooltip.
const GRAPHICS_CUSTOM_NOTE := "Custom: select the preset again to reset."
const BACKDROP_SHADER := """
shader_type canvas_item;

void fragment() {
	vec2 uv = UV;
	float shade = smoothstep(0.0, 1.0, uv.x) * (1.0 - abs(uv.y - 0.44));
	vec3 ink = mix(vec3(0.062, 0.117, 0.094), vec3(0.16, 0.27, 0.19), shade);
	float tread = step(0.75, fract((uv.x + uv.y * 0.36) * 18.0));
	ink += tread * smoothstep(0.25, 0.85, uv.x) * vec3(0.018, 0.026, 0.018);
	COLOR = vec4(ink, mix(0.97, 0.86, shade));
}
"""

var _screen: Control
var _fps_counter: Label
var _fps_refresh := 0.0
var _content: Control
var _backdrop: Rect2
var _overlay: Control
var _modal_bounds: Rect2
## The part of the screen a framed dialog centres in, as fractions of the visible area. Its scrim and
## the guide bar stay inside it too.
var _modal_view := Rect2(0.0, 0.0, 1.0, 1.0)
var _modal_framed := true
## A closed dialog that is still fading out. It takes no focus or clicks.
var _overlay_ghost: Control
## How long a dialog takes to fade in over the page, and to fade out again.
const DIALOG_FADE_IN := 0.15
const DIALOG_FADE_OUT := 0.12
## Notes and helper lines on a dialog sheet.
const DIALOG_NOTE := Color(1.0, 1.0, 1.0, 0.88)
var _cancel_dialog: Callable
var _curtain: ColorRect
var _portrait_menu := false
var _race_anchors: Array[Dictionary] = []
var _race_players := 0
var _previous_focus: Control
var _banners: Array[Control] = []
var _hud: Array[Dictionary] = []
## The view of the dialog over the race, as fractions of the visible area, whose players' HUD it
## hides, or nothing while no dialog is open; and the fade that hides or shows the HUD again.
var _hud_cover := Rect2()
var _hud_cover_tween: Tween
var _track := 0
var _players := 1
var _selected_drivers := PackedInt32Array([DriverRoster.BUILTIN_COUNT, DriverRoster.BUILTIN_COUNT + 1,
	DriverRoster.BUILTIN_COUNT + 2, DriverRoster.BUILTIN_COUNT + 3])
var _selected_karts := PackedInt32Array([KartCatalog.TEAM_KART, KartCatalog.TEAM_KART,
	KartCatalog.TEAM_KART, KartCatalog.TEAM_KART])
var _selected_paints := PackedInt32Array([KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT,
	KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT])
## Four players need two controllers, since Players 1 and 2 share the keyboard.
var _four_player_ready := false
var _four_player_launch: MenuKit.Tile
var _local_index := -1
var _address := ""
## The last host address the Join sheet filled in by itself.
var _found_address := ""
var _handling := Vector3.ONE
var _handling_readouts: Array[Label] = []
var _handling_returns_to_pause := false
## The player who paused. A split-screen pause keeps to their view, back from Handling or Graphics too.
var _pause_player := 0
var _selected_cc := EngineClass.DEFAULT_CC
var _race_cc := EngineClass.DEFAULT_CC
var _graphics_quality := 1
var _graphics_features := {}
var _graphics_supported := {}
var _graphics_custom := false
var _graphics_returns_to_pause := false
var _touch_settings := {}
var _tilt_available := false
var _touch_menu := false
var _touch_returns_to_pause := false
var _touch_status := ""
var _titles: Array = []
var _routes: Array = []
var _minimaps: Array[Minimap] = []
var _race_route := PackedVector2Array()
var _page := ""
var _heading_font := FontVariation.new()
var _body_font := FontVariation.new()
var _label_font := FontVariation.new()
var _retro_heading_font := FontVariation.new()
var _display_font := FontVariation.new()
var _digits_font := FontVariation.new()
var _retro_display_font := FontVariation.new()
var _theme := Theme.new()
var _retro_theme := Theme.new()
var _backdrop_material := ShaderMaterial.new()
var _retro_backdrop := ShaderMaterial.new()
var _retro := false
## Front-end chrome shared by every menu page: the emblem backdrop, the bracket focus cursor and
## the bottom guide bar. They live on _screen so pages can slide underneath them.
var _menu_backdrop: MenuKit.Backdrop
var _menu_cursor: MenuKit.Cursor
var _menu_bar: MenuKit.BottomBar
var _menu_title := ""
var _overlay_title := ""
var _menu_page := "title"
var _menu_stack: Array[String] = []
var _menu_event := "vs"
var _menu_focus := {}
var _menu_slide := 0
var _menu_cup := 0
var _shown_cup := -1
var _menu_battle_mode := 0
var _racer_flow := false
var _menu_tiles: Array[Control] = []
var _cup_tiles: Array[MenuKit.Tile] = []
var _course_panel: Panel


class RaceEffects extends Control:
	const COLORS = [Color("#f7d57e"), Color("#fcf2d8"), Color("#7df3e5"), Color("#fc946e")]
	const SOOT_SHADER := preload("res://ui/soot_cloud.gdshader")
	const SOOT_IMPACT_TIME := 0.15
	## The ink follows the kart's soot seconds left: full strength down to SOOT_FADE_TIME left
	## (1.5 s after a 5 s hit lands), thinning to a SOOT_TRACE film by SOOT_TRACE_TIME left, then
	## clearing as the soot runs out. Boosting drains the soot faster, so it clears the ink faster.
	const SOOT_FADE_TIME := 3.5
	const SOOT_TRACE_TIME := 0.5
	const SOOT_TRACE := 0.3
	## Fastest the drips run, in fractions of their full length per second.
	const SOOT_DRIP_RATE := 0.6
	## A lightning strike flashes the view a cool white for FLASH_TIME seconds. Like MK8D's,
	## the flash is brief and never blanks the frame: at most FLASH_PEAK opaque, so the course
	## still shows through it, which also keeps it gentle on photosensitive players.
	const FLASH_TIME := 0.15
	const FLASH_PEAK := 0.5
	const FLASH_TINT := Color(0.84, 0.9, 1.0)
	var obscured := 0.0
	var _burst := -1.0
	var _lap_flash := 0.0
	var _flash := 0.0
	var _soot: ColorRect
	var _soot_material: ShaderMaterial
	var _soot_coverage := 0.0
	var _soot_opacity := 0.0
	## Soot seconds at the latest hit, and how far the drips have run (0 to 1).
	var _soot_peak := 0.0
	var _soot_drip := 0.0
	## Seconds before a queued confetti burst starts.
	var _burst_wait := 0.0

	func celebrate(delay := 0.0) -> void:
		_burst = 0.0
		_burst_wait = maxf(delay, 0.0)
		set_process(true)

	func announce_final_lap() -> void:
		_lap_flash = 1.0
		set_process(true)

	func flash() -> void:
		_flash = FLASH_TIME
		set_process(true)
		queue_redraw()

	func show_obscured(value: float) -> void:
		if is_equal_approx(obscured, value):
			return
		var new_hit := obscured <= 0.0 and value > 0.0
		if new_hit:
			_soot_peak = value
			_soot_drip = 0.0
		elif value > obscured + 0.25:
			# Fresh ink on top of old: the drips hold until the new soot has drained as far.
			_soot_peak = maxf(_soot_peak, value)
		obscured = maxf(0.0, value)
		if obscured > 0.0 and _soot == null:
			_soot_material = ShaderMaterial.new()
			_soot_material.shader = SOOT_SHADER
			_soot = ColorRect.new()
			_soot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_soot.material = _soot_material
			add_child(_soot)
			_soot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_soot.hide()
		if new_hit:
			_soot_coverage = 0.0
			_soot_opacity = 1.0
		set_process(true)

	## The lightning flash with left seconds of it to go: brightest as the strike lands, then
	## easing out to nothing.
	static func flash_color(left: float) -> Color:
		var color := FLASH_TINT
		color.a = FLASH_PEAK * smoothstep(0.0, FLASH_TIME, left)
		return color

	## How strongly the ink shows with left seconds of soot to go.
	static func soot_opacity(left: float) -> float:
		if left <= SOOT_TRACE_TIME:
			return SOOT_TRACE * clampf(left / SOOT_TRACE_TIME, 0.0, 1.0)
		return minf(1.0, lerpf(SOOT_TRACE, 1.0, (left - SOOT_TRACE_TIME) / (SOOT_FADE_TIME - SOOT_TRACE_TIME)))

	func _process(delta: float) -> void:
		_lap_flash = move_toward(_lap_flash, 0.0, delta / 0.9)
		_flash = maxf(_flash - delta, 0.0)
		if _burst >= 0.0:
			if _burst_wait > 0.0:
				_burst_wait = maxf(_burst_wait - delta, 0.0)
			else:
				_burst += delta
			if _burst > 2.6:
				_burst = -1.0
		var soot_target := soot_opacity(obscured)
		var drip_target := _soot_drip
		if _soot != null:
			if obscured > 0.0:
				_soot_coverage = move_toward(_soot_coverage, 1.0, delta / SOOT_IMPACT_TIME)
				drip_target = maxf(_soot_drip, minf(1.0, (1.0 - obscured / maxf(_soot_peak, 0.001)) * 1.5))
			_soot_opacity = move_toward(_soot_opacity, soot_target, delta * 3.0)
			_soot_drip = move_toward(_soot_drip, drip_target, delta * SOOT_DRIP_RATE)
			_soot_material.set_shader_parameter("coverage", _soot_coverage)
			_soot_material.set_shader_parameter("opacity", _soot_opacity)
			_soot_material.set_shader_parameter("drip", _soot_drip)
			_soot.visible = _soot_coverage > 0.0 and _soot_opacity > 0.0
		queue_redraw()
		set_process(_burst >= 0.0 or _lap_flash > 0.0 or _flash > 0.0
			or _soot_opacity != soot_target or _soot_drip != drip_target
			or (obscured > 0.0 and _soot_coverage < 1.0))

	func _draw() -> void:
		if _flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), flash_color(_flash))
		if _lap_flash > 0.0:
			var travel := smoothstep(0.0, 1.0, 1.0 - _lap_flash)
			var fade := sin(PI * pow(_lap_flash, 0.62))
			# Sparks fly off both ends of the FINAL LAP plate.
			var plate_end := 290.0 if size.y < 500.0 else 410.0
			for side: float in [-1.0, 1.0]:
				var anchor := Vector2(size.x * 0.5 + side * (plate_end + 110.0 * travel), size.y * 0.22)
				for i in 9:
					var offset := Vector2(side * (i * 13.0 + travel * i * 3.0), (i % 3 - 1.0) * 12.0)
					var tint: Color = COLORS[i % COLORS.size()]
					tint.a = fade * (1.0 - i * 0.084)
					draw_line(anchor + offset, anchor + offset + Vector2(side * (13.0 - i), -4.0), tint, 2.5, true)
		if _burst >= 0.0 and _burst_wait <= 0.0:
			var fade := 1.0 - smoothstep(1.25, 2.6, _burst)
			for index in 82:
				var side := -1.0 if index % 2 == 0 else 1.0
				var launch := Vector2(size.x * (0.5 + side * 0.40), size.y * 0.86)
				var t := maxf(0.0, _burst - fposmod(index * 0.037, 0.45))
				if t <= 0.0:
					continue
				var spread := fposmod(sin(index * 7.23) * 76.51, 1.0)
				var particle := launch + Vector2(-side * (95 + spread * 335) * t,
					-(210 + spread * 310) * t + 169 * t * t)
				if particle.y < 0.0 or particle.y > size.y or particle.x < 0.0 or particle.x > size.x:
					continue
				var color: Color = COLORS[index % COLORS.size()]
				color.a = fade
				var spin := Vector2.from_angle(index + t * (2.0 + spread * 10.0))
				draw_line(particle - spin * 3.5, particle + spin * 3.5, color, 2.0 + spread * 1.8, true)


func _effects(parent: Control, region: Rect2) -> RaceEffects:
	var effect := RaceEffects.new()
	effect.position = region.position
	effect.size = region.size
	effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(effect)
	effect.set_process(false)
	return effect


class CircuitArtwork extends Control:
	var route: Array = []
	var retro := false
	## Draws only the route, as a white road on whatever card sits behind it.
	var plain := false

	func _draw() -> void:
		var tile := Rect2(Vector2.ZERO, size)
		if not plain:
			var grid := Color("#426884") if retro else Color("#d6c698")
			draw_rect(tile, Color("#162b47") if retro else Color("#ecdfb4"))
			for x in range(0, int(size.x), 17):
				for y in range(0, int(size.y), 17):
					if retro:
						draw_rect(Rect2(x + 6, y + 6, 2, 2), grid)
					else:
						draw_circle(Vector2(x + 6, y + 6), 1.25, grid, true, -1.0, true)
		if route.size() < 3:
			return
		var bounds := Rect2(Vector2(route[0][0], route[0][1]), Vector2.ZERO)
		for sample in route:
			bounds = bounds.expand(Vector2(sample[0], sample[1]))
		var margin := Vector2(48.0, 40.0) if plain else Vector2(78.0, 50.0)
		var fit := minf((size.x - margin.x) / maxf(bounds.size.x, 1.0),
			(size.y - margin.y) / maxf(bounds.size.y, 1.0))
		var path := PackedVector2Array()
		for sample in route:
			var point := Vector2(sample[0], sample[1])
			path.append(size / 2.0 + (point - bounds.get_center()) * fit)
		path.append(path[0])
		var shadow := path.duplicate()
		for i in shadow.size():
			shadow[i] += Vector2(0, 4)
		if plain:
			draw_polyline(shadow, Color(0.0, 0.0, 0.1, 0.28), 14, not retro)
			draw_polyline(path, Color("#0a0f1e") if retro else MenuKit.INK, 14, not retro)
			draw_polyline(path, Color("#f4f0d8") if retro else Color.WHITE, 9, not retro)
		else:
			draw_polyline(shadow, Color("#060e23") if retro else Color("#ad9c70"), 15, not retro)
			draw_polyline(path, Color("#0a172a") if retro else Color("#192d26"), 18, not retro)
			draw_polyline(path, Color("#315b77") if retro else Color("#4c6d5c"), 12, not retro)
			draw_polyline(path, Color("#81e9f0") if retro else Color("#fff4c0"), 2 if retro else 1.5, not retro)
		var checkpoint := path[0]
		if retro:
			draw_rect(Rect2(checkpoint - Vector2.ONE * 12, Vector2.ONE * 24), INK)
			draw_rect(Rect2(checkpoint - Vector2.ONE * 9, Vector2.ONE * 18), GOLD)
		else:
			draw_circle(checkpoint, 13, INK, true, -1, true)
			draw_circle(checkpoint, 10, GOLD, true, -1, true)
		for row in range(2):
			for col in range(2):
				if (row + col) % 2 == 0:
					draw_rect(Rect2(checkpoint + Vector2(col * 5 - 5, row * 5 - 5), Vector2(5, 5)), INK)


## The incoming-shell badge beside the held item: it pops in when a shell closes on the
## driver and keeps blinking until the threat passes, faster for the more dangerous shells.
class ShellAlert extends Control:
	const DANGER := Color("#ff6266")
	## Seconds the badge takes to pop in.
	const POP_TIME := 0.25
	## Blinks per second and colours, indexed by ItemField.Kind (green, red and blue shells).
	const PULSE_RATES := [2.4, 1.6, 2.4, 3.4]
	const ACCENTS := [Color("#ff6266"), Color("#5ee06e"), Color("#ff6266"), Color("#5aa2ff")]
	const BODIES := [Color("#6e1424"), Color("#17552c"), Color("#6e1424"), Color("#1a3478")]
	## A white rim just outside the accent ring, inside a dark edge, sets the badge off from
	## light and dark scenery alike.
	const RIM := Color(1.0, 1.0, 1.0, 0.9)
	const RIM_WIDTH := 2.5
	const BADGE := Color("#ffd400")
	const BADGE_INK := Color("#231d08")
	var kind := -1
	var retro := false
	var _age := 0.0

	func _ready() -> void:
		set_process(kind >= 0)

	func set_kind(value: int) -> void:
		if value == kind:
			return
		if kind < 0:
			_age = 0.0
		kind = value
		visible = kind >= 0
		set_process(visible)
		queue_redraw()

	func _process(delta: float) -> void:
		_age += delta
		queue_redraw()

	func _draw() -> void:
		if kind < 0:
			return
		var style := kind if kind < PULSE_RATES.size() else 2
		var rate: float = PULSE_RATES[style]
		var accent: Color = ACCENTS[style]
		var smooth := not retro
		var t := clampf(_age / POP_TIME, 0.0, 1.0) - 1.0
		# Back-out ease: overshoots a little, then settles at full size.
		var pop := 1.0 + 2.70158 * t * t * t + 1.70158 * t * t
		draw_set_transform(size / 2.0, 0.0, Vector2.ONE * pop)
		var radius := minf(size.x, size.y) * 0.5 - 6.0
		var phase := fposmod(_age * rate, 1.0)
		# A ping ring spreads out from the badge on every blink.
		draw_arc(Vector2.ZERO, radius + RIM_WIDTH + 1.0 + phase * 8.0, 0.0, TAU, 40, Color(accent, 0.6 * (1.0 - phase)),
			0.75 + 2.5 * (1.0 - phase), smooth)
		draw_circle(Vector2(0.0, 1.5), radius + RIM_WIDTH + 1.5, Color(0.02, 0.0, 0.03, 0.6), true, -1.0, smooth)
		draw_circle(Vector2.ZERO, radius, BODIES[style], true, -1.0, smooth)
		draw_circle(Vector2.ZERO, radius * 0.8, BODIES[style].lightened(0.12), true, -1.0, smooth)
		draw_arc(Vector2.ZERO, radius + RIM_WIDTH * 0.5, 0.0, TAU, 40, RIM, RIM_WIDTH, smooth)
		var blink := 0.5 + 0.5 * cos(phase * TAU)
		draw_arc(Vector2.ZERO, radius - 1.75, 0.0, TAU, 40, accent.lerp(Color.WHITE, blink), 3.5, smooth)
		var icon := RetroSprites.item_icon(retro, ItemField.MAP_ROLES[kind])
		var icon_size := Vector2.ONE * radius * 1.75
		draw_texture_rect(icon, Rect2(-icon_size / 2.0, icon_size), false)
		# A yellow "!" badge on the upper right.
		var badge := Vector2(radius * 0.74, -radius * 0.74)
		var badge_radius := maxf(radius * 0.36, 6.0)
		draw_circle(badge + Vector2(0.0, 1.5), badge_radius + 1.5, Color(0.0, 0.0, 0.0, 0.45), true, -1.0, smooth)
		draw_circle(badge, badge_radius + 1.5, BADGE_INK, true, -1.0, smooth)
		draw_circle(badge, badge_radius, BADGE, true, -1.0, smooth)
		var stroke := maxf(badge_radius * 0.3, 2.0)
		draw_rect(Rect2(badge + Vector2(-stroke * 0.5, -badge_radius * 0.62), Vector2(stroke, badge_radius * 0.8)), BADGE_INK)
		draw_circle(badge + Vector2(0.0, badge_radius * 0.48), stroke * 0.58, BADGE_INK, true, -1.0, smooth)
		draw_set_transform(Vector2.ZERO)


class Minimap extends Control:
	const LOCAL_RADIUS := 9.0
	## A computer driver's dot: its fill radius on the solo map and on a split map, inside a
	## RIVAL_RIM of RIVAL_RIM_COLOR, so other karts read on the light ribbon at 1280×720 and
	## per pane.
	const RIVAL_RADIUS := 7.0
	const RIVAL_RADIUS_COMPACT := 6.0
	const RIVAL_RIM := 2.0
	const RIVAL_RIM_COLOR := Color("#1b1b2a")
	## The dark edge around a marker's fill, and around a person's badge.
	const MARKER_RIM := 1.5
	const BADGE_RIM := 1.5
	## The radius of the item a kart holding one shows in place of its marker.
	const HELD_ITEM_RADIUS := 7.4
	## Markers piled on one spot, as on the start grid, fan apart until this share of their two
	## outer radii separates their centres, each going at most SPREAD_REACH of its own outer
	## radius from its kart's spot, so every dot in a pack shows its rim.
	const SPREAD_GAP := 0.6
	const SPREAD_REACH := 1.5
	const SPREAD_PASSES := 6
	## Markers on exactly one spot split along turns of the golden angle, the same way each frame.
	const GOLDEN_ANGLE := 2.399963
	const MARKER_OUTLINE := Color("#121614")
	const AI_TINT := Color("#c9ccbf")
	const RIBBON := Color("#eef1ea")
	const RIBBON_EDGE := Color("#1d2328")
	const RIBBON_BASE := Color("#06090b")
	const RETRO_RIBBON := Color("#81bed4")
	const RETRO_EDGE := Color("#22334d")
	const CHECKER_DARK := Color("#15191c")
	const LARGE_ITEMS := [ItemCatalog.Role.RICOCHET, ItemCatalog.Role.SEEKER, ItemCatalog.Role.LEADER_SEEKER]

	var route: PackedVector2Array
	var karts: PackedVector2Array
	var items: PackedVector4Array
	var kart_items: PackedInt32Array
	var blasts: PackedVector4Array
	var warned := false
	var local_index := 0
	var human_count := 1
	var retro := false
	## A split-screen map, which draws smaller rival dots.
	var compact := false
	var _bounds: Rect2
	var _scale := 1.0
	var _origin := Vector2.ZERO
	## The course ribbon fitted to the map, closed by repeating its first segment, so a
	## frame only draws it.
	var _path := PackedVector2Array()
	var _start := Vector2.ZERO
	var _start_angle := 0.0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_fit_route()

	func set_view(view: int, view_count: int, network_index: int) -> void:
		local_index = network_index if network_index >= 0 else view
		human_count = 2 if network_index >= 0 else view_count
		queue_redraw()

	func set_route(samples: PackedVector2Array) -> void:
		route = samples
		if not route.is_empty():
			_bounds = Rect2(route[0], Vector2.ZERO)
			for point in route:
				_bounds = _bounds.expand(point)
		_fit_route()

	## How large this map draws relative to the solo layout.
	func _unit() -> float:
		return clampf(minf(size.x, size.y) / 186.0, 0.55, 1.6)

	func _fit_route() -> void:
		_scale = minf((size.x - 28.0) / maxf(_bounds.size.x, 1.0), (size.y - 25.0) / maxf(_bounds.size.y, 1.0))
		_origin = size / 2.0 - _bounds.get_center() * _scale
		var path := PackedVector2Array()
		if route.size() >= 3:
			path.resize(route.size() + 2)
			for index in route.size():
				path[index] = _fit_point(route[index])
			path[route.size()] = path[0]
			path[route.size() + 1] = path[1]
			_start = path[0]
			_start_angle = (path[1] - path[0]).angle()
		_path = path
		queue_redraw()

	func _fit_point(point: Vector2) -> Vector2:
		return _origin + point * _scale

	func _driver_tint(index: int) -> Color:
		if index >= human_count:
			return AI_TINT
		return PLAYER_TINTS[index]

	## The fill radius of a computer driver's dot, inside its MARKER_RIM.
	func rival_radius() -> float:
		return RIVAL_RADIUS_COMPACT if compact else RIVAL_RADIUS

	## This player's marker radius, which stays larger than any rival's.
	func local_radius() -> float:
		return LOCAL_RADIUS * _badge_unit()

	## The outer radius of the marker a kart draws: the item it holds, this player's badge,
	## another person's badge or a computer driver's dot.
	func marker_radius(index: int) -> float:
		var badge_unit := _badge_unit()
		if index < kart_items.size() and kart_items[index] != ItemCatalog.Role.NONE:
			return HELD_ITEM_RADIUS * badge_unit + 1.0
		if index == local_index:
			return local_radius() + BADGE_RIM
		if index < human_count:
			return rival_radius() + 0.8 * badge_unit + BADGE_RIM
		return rival_radius() + RIVAL_RIM

	## Where each kart's marker draws: on its kart's spot, unless markers pile up there, when
	## they fan apart by SPREAD_GAP within SPREAD_REACH. This player's own marker never moves,
	## so rivals clear it instead.
	func marker_points() -> PackedVector2Array:
		var count := karts.size()
		var spots := PackedVector2Array()
		var radii := PackedFloat32Array()
		spots.resize(count)
		radii.resize(count)
		for index in count:
			spots[index] = _fit_point(karts[index])
			radii[index] = marker_radius(index)
		var points := spots.duplicate()
		for pass_index in SPREAD_PASSES:
			var moved := false
			for first in count:
				for second in range(first + 1, count):
					var offset := points[second] - points[first]
					var distance := offset.length()
					var gap := SPREAD_GAP * (radii[first] + radii[second])
					if distance >= gap:
						continue
					var away := offset / distance if distance > 0.01 \
						else Vector2.from_angle((first * count + second) * GOLDEN_ANGLE)
					var shift := away * (gap - distance)
					if first == local_index:
						points[second] += shift
					elif second == local_index:
						points[first] -= shift
					else:
						points[first] -= shift * 0.5
						points[second] += shift * 0.5
					moved = true
			if not moved:
				break
			for index in count:
				if index != local_index:
					var drift := (points[index] - spots[index]).limit_length(SPREAD_REACH * radii[index])
					points[index] = spots[index] + drift
		return points

	## How large badges draw; small maps keep them legible.
	func _badge_unit() -> float:
		return maxf(_unit(), 0.78)

	func _draw_marker(point: Vector2, radius: float, tint: Color, rim := MARKER_OUTLINE, rim_width := MARKER_RIM) -> void:
		var fill := radius - rim_width
		if retro:
			draw_rect(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), rim)
			draw_rect(Rect2(point - Vector2.ONE * fill, Vector2.ONE * fill * 2.0), tint)
			return
		draw_circle(point, radius, rim, true, -1, true)
		draw_circle(point, fill, tint, true, -1, true)

	## A person's marker: a dark edge, a ring in their color and a white face.
	func _draw_badge(point: Vector2, radius: float, tint: Color) -> void:
		if retro:
			_draw_marker(point, radius + BADGE_RIM, tint)
			var core := maxf(radius - 2.5, 1.0)
			draw_rect(Rect2(point - Vector2.ONE * core, Vector2.ONE * core * 2.0), Color.WHITE)
			return
		draw_circle(point, radius + BADGE_RIM, MARKER_OUTLINE, true, -1, true)
		draw_circle(point, radius, tint, true, -1, true)
		draw_circle(point, radius * 0.5, Color.WHITE, true, -1, true)

	func _draw_item(point: Vector2, role: int, radius: float) -> void:
		var icon := RetroSprites.item_icon(retro, role)
		var tint: Color = ItemCatalog.PRESENTATION[role][1]
		match role:
			ItemCatalog.Role.RICOCHET: tint = Color("#6de48a")
			ItemCatalog.Role.SEEKER: tint = Color("#ff7778")
			ItemCatalog.Role.LEADER_SEEKER: tint = Color("#7fc8ff")
			ItemCatalog.Role.IMMUNITY: tint = GOLD
		_draw_marker(point, radius + 1.0, tint)
		if retro:
			var core := radius - 2.0
			draw_rect(Rect2(point - Vector2.ONE * core, Vector2.ONE * core * 2.0), MARKER_OUTLINE)
		else:
			draw_circle(point, radius - 2.0, MARKER_OUTLINE, true, -1, true)
		var art := Vector2.ONE * (radius * 1.66)
		draw_texture_rect(icon, Rect2(point - art / 2.0, art), false)

	func _draw() -> void:
		if _path.size() < 5:
			return
		var unit := _unit()
		var road := maxf(roundf(7.0 * unit), 3.0)
		var edge := road + maxf(roundf(4.0 * unit), 2.0)
		var smooth := not retro
		# A darker base under the ribbon gives the course a little thickness.
		draw_set_transform(Vector2(0.0, maxf(roundf(2.0 * unit), 1.0)))
		draw_polyline(_path, MARKER_OUTLINE if retro else RIBBON_BASE, edge, smooth)
		draw_set_transform(Vector2.ZERO)
		draw_polyline(_path, RETRO_EDGE if retro else RIBBON_EDGE, edge, smooth)
		draw_polyline(_path, RETRO_RIBBON if retro else RIBBON, road, smooth)
		_draw_start_line(edge)
		var badge_unit := _badge_unit()
		for blast in blasts:
			var center := _fit_point(Vector2(blast.x, blast.z))
			var tint := Color("#85cbff") if int(blast.w) == ItemField.Kind.LEADER_SEEKER else Color("#ffc26a")
			var reach := 10.0 * badge_unit
			draw_circle(center, reach, Color(tint, 0.28), true, -1, true)
			draw_arc(center, reach, 0.0, TAU, 24, tint, 1.8, true)
			for index in 6:
				var ray := Vector2.from_angle(index * TAU / 6.0)
				draw_line(center + ray * reach * 0.6, center + ray * reach * 1.3, tint, 1.6, true)
		for item in items:
			var role := int(item.w)
			var radius := (7.4 if role in LARGE_ITEMS else 6.0) * badge_unit
			var inset := Vector2.ONE * (radius + 2.0)
			_draw_item(_fit_point(Vector2(item.x, item.z)).clamp(inset, size - inset), role, radius)
		var count := karts.size()
		if local_index >= count:
			return
		# Markers stay on the course where the karts are, like the classic racers, fanned apart
		# where they pile up: computer drivers first, then the other people, then this player on top.
		var points := marker_points()
		var rival := rival_radius()
		for index in range(human_count, count):
			if index != local_index:
				_draw_kart(index, points[index], rival, badge_unit)
		for index in mini(human_count, count):
			if index != local_index:
				_draw_kart(index, points[index], rival + 0.8 * badge_unit, badge_unit)
		_draw_local(local_radius(), badge_unit)

	func _draw_kart(index: int, point: Vector2, radius: float, badge_unit: float) -> void:
		var role := kart_items[index] if index < kart_items.size() else ItemCatalog.Role.NONE
		if role != ItemCatalog.Role.NONE:
			_draw_item(point, role, HELD_ITEM_RADIUS * badge_unit)
		elif index < human_count:
			_draw_badge(point, radius, _driver_tint(index))
		else:
			_draw_marker(point, radius + RIVAL_RIM, AI_TINT, RIVAL_RIM_COLOR, RIVAL_RIM)

	func _draw_local(radius: float, badge_unit: float) -> void:
		var point := _fit_point(karts[local_index])
		var tint := _driver_tint(local_index)
		if not retro:
			# A soft beacon pulses around this player so they find themselves at a glance.
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0055)
			draw_circle(point, radius + (3.0 + 2.5 * pulse) * badge_unit,
				Color(tint, 0.2 + 0.18 * (1.0 - pulse)), true, -1, true)
		var role := kart_items[local_index] if local_index < kart_items.size() else ItemCatalog.Role.NONE
		if role != ItemCatalog.Role.NONE:
			var item_radius := HELD_ITEM_RADIUS * badge_unit
			_draw_item(point, role, item_radius)
			draw_arc(point, item_radius + 2.5, 0.0, TAU, 28, tint, 2.0, not retro)
		else:
			_draw_badge(point, radius, tint)
		if warned:
			draw_arc(point, radius + 5.0 * badge_unit, 0.0, TAU, 32, ShellAlert.DANGER, 2.0, not retro)

	## A small checkered bar across the ribbon at the start line.
	func _draw_start_line(edge: float) -> void:
		var square := edge / 4.0
		draw_set_transform(_start, _start_angle)
		for column in 4:
			for row in 2:
				var color := Color.WHITE if (column + row) % 2 == 0 else CHECKER_DARK
				draw_rect(Rect2(Vector2((row - 1) * square, -edge * 0.5 + column * square), Vector2.ONE * square), color)
		draw_set_transform(Vector2.ZERO)


class StripeArtwork extends Control:
	var retro := false

	func _draw() -> void:
		if retro:
			for row in 4:
				for column in 16:
					if (row + column) % 2 == 0:
						draw_rect(Rect2(column * 12 - row * 5, row * 12, 12, 12),
							Color("#406988").lerp(Color("#152844"), float(column) / 16.0))
			return
		var stripe := Color("#314f40")
		for i in range(12):
			var offset := i * 18.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(offset + 45, 0), Vector2(offset + 52, 0),
				Vector2(offset + 7, 54), Vector2(offset, 54)
			]), stripe)


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var backdrop_shader := Shader.new()
	backdrop_shader.code = BACKDROP_SHADER
	_backdrop_material.shader = backdrop_shader
	_retro_backdrop.shader = preload("res://ui/retro_backdrop.gdshader")
	var symbols := preload("res://ui/fonts/NotoSansSymbols2-UI.ttf")
	_body_font.base_font = preload("res://ui/fonts/PlusJakartaSans.ttf")
	_body_font.fallbacks = [symbols]
	_heading_font.base_font = preload("res://ui/fonts/BarlowCondensed-BlackItalic.ttf")
	_heading_font.fallbacks = [_body_font.base_font, symbols]
	_body_font.variation_opentype = {"weight": 650}
	_label_font.base_font = _body_font.base_font
	_label_font.fallbacks = _body_font.fallbacks
	_label_font.variation_opentype = _body_font.variation_opentype
	_label_font.opentype_features = {"tnum": 1}
	_retro_heading_font.base_font = preload("res://ui/fonts/CampusPixel.ttf")
	_retro_heading_font.variation_opentype = {"wght": 700}
	_retro_heading_font.fallbacks = [_heading_font.base_font, symbols]
	# Nunito is a variable font: "weight" selects its heaviest italic for the race HUD.
	_display_font.base_font = preload("res://ui/fonts/Nunito-Italic.ttf")
	_display_font.variation_opentype = {"weight": 950}
	_display_font.fallbacks = [_heading_font.base_font, symbols]
	_digits_font.base_font = _display_font.base_font
	_digits_font.variation_opentype = _display_font.variation_opentype
	_digits_font.opentype_features = {"tnum": 1}
	_digits_font.fallbacks = _display_font.fallbacks
	_retro_display_font.base_font = _retro_heading_font.base_font
	_retro_display_font.variation_opentype = {"weight": 700}
	_retro_display_font.fallbacks = [symbols]
	_build_theme()
	_screen = Control.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.theme = _theme
	_screen.size = SIZE
	add_child(_screen)
	_fps_counter = _text(_screen, "", Rect2(0, 0, 82, 22), 14, PAPER, _label_font)
	_fps_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_counter.add_theme_constant_override("outline_size", 4)
	_fps_counter.add_theme_color_override("font_outline_color", INK)
	_fps_counter.z_index = 5
	_fps_counter.hide()
	set_process(false)
	get_viewport().size_changed.connect(_resize)
	_resize()


func set_course_previews(routes: Array) -> void:
	_routes = routes


func _safe_viewport() -> Rect2:
	var visible := get_viewport().get_visible_rect()
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return visible
	var window := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
	var safe := window.intersection(Rect2(DisplayServer.get_display_safe_area()))
	if not safe.has_area() or not window.has_area():
		return visible
	var units := visible.size / window.size
	return Rect2((safe.position - window.position) * units, safe.size * units)


func _resize() -> void:
	var visible := get_viewport().get_visible_rect()
	var safe := _safe_viewport()
	var portrait := safe.size.x / maxf(1.0, safe.size.y) < 0.98
	var frame := PORTRAIT_SIZE if _portrait_menu and _page == "menu" else SIZE
	var fitting := maxf(0.01, minf(safe.size.x / frame.x, safe.size.y / frame.y))
	_screen.scale = Vector2.ONE * fitting
	_screen.position = safe.get_center() - frame * fitting / 2.0
	_screen.size = frame
	if is_instance_valid(_content):
		_content.size = frame
	_backdrop = Rect2((visible.position - _screen.position) / fitting, visible.size / fitting)
	if is_instance_valid(_overlay):
		var safe_frame := Rect2((safe.position - _screen.position) / fitting, safe.size / fitting)
		_layout_modal(safe_frame, portrait)
	if is_instance_valid(_content):
		_resize_backdrop(_content.get_node_or_null("Background") as ColorRect)
	if is_instance_valid(_curtain):
		_resize_backdrop(_curtain)
	if _page == "race":
		_layout_race(safe)
	_layout_fps_counter(safe)
	_layout_menu_kit(safe)
	_cover_race_hud(_modal_view if _page == "race" and is_instance_valid(_overlay) else Rect2())
	if _page == "menu" and _portrait_menu != portrait and not is_instance_valid(_overlay):
		var focused := get_viewport().gui_get_focus_owner()
		_render_menu(str(focused.name) if focused else "")


func _layout_modal(safe: Rect2, portrait: bool) -> void:
	if not _modal_framed:
		var ratio := 1.0
		if portrait:
			var padded := safe.size - Vector2.ONE * 32.0
			ratio = maxf(0.1, minf(padded.x / _modal_bounds.size.x, padded.y / _modal_bounds.size.y))
		_place_overlay(safe.get_center(), ratio)
		return
	# A dialog sheet centres in its view, inside the safe area and clear of the guide bar along the
	# bottom of the same view. Portrait screens show it larger, at the scale of the portrait menu
	# pages, when it fits.
	var view := _modal_view_rect()
	var room := view.intersection(safe)
	if not room.has_area():
		room = safe
	room.size.y = minf(room.end.y, minf(safe.end.y, view.end.y) - MenuKit.BAR_HEIGHT) - room.position.y
	room = room.grow(-16.0)
	var target := safe.size.x / PORTRAIT_SIZE.x if portrait else 1.0
	var fit := minf(room.size.x / _modal_bounds.size.x, room.size.y / _modal_bounds.size.y)
	_place_overlay(room.get_center(), maxf(0.1, minf(target, fit)))


## The open dialog's view in screen units: the whole visible area, or one player's view.
func _modal_view_rect() -> Rect2:
	return Rect2(_backdrop.position + _backdrop.size * _modal_view.position, _backdrop.size * _modal_view.size)


## Scales the open dialog about its bounds, centres it on center and stretches its shade over its
## view, which is the whole visible area unless a split-screen pause keeps to one player's view.
func _place_overlay(center: Vector2, ratio: float) -> void:
	_overlay.scale = Vector2.ONE * ratio
	# Whole-pixel placement keeps the pixel plates and text edges crisp.
	_overlay.position = (center - _modal_bounds.get_center() * ratio).round()
	var view := _modal_view_rect()
	for layer: String in ["Shade", "Scrim"]:
		var cover := _overlay.get_node_or_null(layer) as Control
		if cover:
			cover.position = (view.position - _overlay.position) / ratio
			cover.size = view.size / ratio


func _resize_backdrop(node: ColorRect) -> void:
	if is_instance_valid(node):
		node.position = _backdrop.position
		node.size = _backdrop.size


func _build_theme() -> void:
	_theme.default_font = _body_font
	_theme.default_font_size = 18
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_theme.set_color(color_name, "Button", PAPER)
	_theme.set_color("font_disabled_color", "Button", Color("#a0a99b"))
	_theme.set_stylebox("normal", "Button", _button_style(PANEL, FRAME))
	_theme.set_stylebox("hover", "Button", _button_style(Color("#345144"), Color("#bed4a9")))
	_theme.set_stylebox("pressed", "Button", _button_style(Color("#122820"), GOLD, true))
	_theme.set_stylebox("disabled", "Button", _style(Color("#253029"), Color("#45564c")))
	var focus := _style(Color.TRANSPARENT, BLUE)
	focus.set_border_width_all(3)
	focus.set_expand_margin_all(2)
	_theme.set_stylebox("focus", "Button", focus)
	_theme.set_stylebox("focus", "LineEdit", focus)
	_retro_theme = _theme.duplicate()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_retro_theme.set_stylebox(state, "Button", RetroSurface.new(_theme.get_stylebox(state, "Button")))
	_retro_theme.set_stylebox("focus", "LineEdit", RetroSurface.new(focus))


func _install_style(node: Control, state: String, source: StyleBoxFlat) -> void:
	node.add_theme_stylebox_override(state, RetroSurface.new(source) if _retro else source)


func _flat_style(node: Control, state: String) -> StyleBoxFlat:
	var current := node.get_theme_stylebox(state)
	return current.source if current is RetroSurface else current as StyleBoxFlat


func _set_item_icon(icon: TextureRect, role: ItemCatalog.Role, item := "") -> void:
	icon.set_meta("item_role", role)
	icon.set_meta("item_name", item)
	icon.texture = RetroSprites.item_icon(_retro, role, item)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if _retro else CanvasItem.TEXTURE_FILTER_PARENT_NODE


func _set_display_heading(label: Label) -> void:
	label.add_theme_font_override("font", _retro_heading_font if _retro else _heading_font)
	var pixels: int = label.get_meta("heading_pixels")
	if _retro:
		pixels = label.get_meta("retro_heading_pixels", pixels)
	label.add_theme_font_size_override("font_size", pixels)
	if label.has_meta("retro_heading_position"):
		label.position.x = label.get_meta("retro_heading_position") if _retro else label.get_meta("heading_position")


func _use_skin(node: Control) -> void:
	if node.has_method("set_retro"):
		# Menu kit controls draw both skins themselves.
		node.call("set_retro", _retro)
	else:
		var states: Array[String]
		if node is Button:
			states = ["normal", "hover", "pressed", "disabled", "focus"]
		elif node is LineEdit:
			states = ["normal", "focus"]
		elif node is Panel:
			states = ["panel"]
		for state in states:
			if node.has_theme_stylebox_override(state):
				var source := _flat_style(node, state)
				if source:
					_install_style(node, state, source)
	if node is Label and node.has_meta("heading_pixels"):
		_set_display_heading(node)
	if node is ColorRect:
		if node.name == "Background":
			node.material = _retro_backdrop if _retro else _backdrop_material
		if node.has_meta("theme_tint"):
			var color: Color = node.get_meta("theme_tint")
			node.color = RetroSurface.tint(color) if _retro else color
	if node is TextureRect and node.has_meta("item_role"):
		_set_item_icon(node, node.get_meta("item_role"), node.get_meta("item_name"))
	if node is CircuitArtwork or node is Minimap or node is ShellAlert or node is StripeArtwork \
			or node is RaceHud.HudWidget:
		node.retro = _retro
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if _retro else CanvasItem.TEXTURE_FILTER_PARENT_NODE
		node.queue_redraw()
	for child in node.get_children():
		if child is Control and not child.is_queued_for_deletion():
			_use_skin(child)


func _rect(parent: Control, bounds: Rect2, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var retro_tint := RetroSurface.tint(color)
	if retro_tint != color and color.v < 0.65:
		node.set_meta("theme_tint", color)
		node.color = retro_tint if _retro else color
	else:
		node.color = color
	node.position = bounds.position
	node.size = bounds.size
	parent.add_child(node)
	return node


func _style(color: Color, stroke: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = stroke
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.corner_detail = 10
	style.anti_aliasing = true
	return style


func _button_style(color: Color, stroke: Color, pressed := false) -> StyleBoxFlat:
	var style := _style(color, stroke)
	style.set_content_margin_all(7)
	style.border_width_bottom = 3 if pressed else 5
	style.shadow_color = Color("#091510b0")
	style.shadow_size = 1
	style.shadow_offset = Vector2(0, 2)
	return style


func _text(parent: Control, value: String, bounds: Rect2, pixels: int, color := PAPER, font: Font = null) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	node.text = value
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if font == _heading_font:
		node.set_meta("heading_pixels", pixels)
		_set_display_heading(node)
	else:
		node.add_theme_font_override("font", font if font else _body_font)
		node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", color)
	parent.add_child(node)
	return node


func _clear(page: String) -> void:
	var previous_page := _page
	var slide := _menu_slide if page == "menu" and previous_page == "menu" else 0
	_menu_slide = 0
	if is_instance_valid(_overlay):
		_overlay.hide()
		_overlay.queue_free()
	_free_overlay_ghost()
	if is_instance_valid(_content):
		if slide != 0:
			# The old menu page slides away under the new one and frees itself.
			var focused := get_viewport().gui_get_focus_owner()
			if focused and _content.is_ancestor_of(focused):
				focused.release_focus()
			_content.name = "OutgoingPage"
			_content.remove_meta("kit_cursor")
			_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
			_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
			MenuKit.Motion.page_out(_content, slide, _menu_frame().x)
		else:
			_content.hide()
			_content.queue_free()
	_overlay = null
	_cancel_dialog = Callable()
	_previous_focus = null
	_banners.clear()
	_race_anchors.clear()
	_hud.clear()
	_hud_cover = Rect2()
	_hud_cover_tween = null
	_minimaps.clear()
	_page = page
	_race_players = 0
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.size = SIZE
	_screen.add_child(_content)
	_ensure_menu_kit()

	if page == "menu":
		# Menu pages sit on the kit backdrop, and the bracket cursor follows their focus.
		_content.set_meta("kit_cursor", true)
		if slide != 0:
			MenuKit.Motion.page_in(_content, slide, _menu_frame().x)
	elif page != "race":
		var background := _rect(_content, _backdrop, INK)
		background.name = "Background"
		background.material = _retro_backdrop if _retro else _backdrop_material
		background.z_index = -1
	if previous_page != page and not previous_page.is_empty():
		if is_instance_valid(_curtain):
			_curtain.hide()
			_curtain.queue_free()
		_curtain = _rect(_screen, _backdrop, Color("#0c1414"))
		_curtain.z_index = 4
		var reveal := _curtain.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		reveal.tween_property(_curtain, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal.tween_callback(_curtain.queue_free)
	_resize()


## Creates the menu backdrop, bracket cursor and guide bar the first time a page needs them.
func _ensure_menu_kit() -> void:
	if is_instance_valid(_menu_backdrop):
		return
	_menu_backdrop = MenuKit.Backdrop.new()
	_menu_backdrop.name = "MenuBackdrop"
	_screen.add_child(_menu_backdrop)
	_screen.move_child(_menu_backdrop, 0)
	_menu_cursor = MenuKit.Cursor.new()
	_menu_cursor.name = "MenuCursor"
	_screen.add_child(_menu_cursor)
	_menu_bar = MenuKit.BottomBar.new()
	_menu_bar.name = "MenuBar"
	_menu_bar.back_pressed.connect(_go_back)
	_menu_bar.accept_pressed.connect(_press_focused)
	_screen.add_child(_menu_bar)
	_apply_menu_skin()


func _apply_menu_skin() -> void:
	if is_instance_valid(_menu_backdrop):
		_menu_backdrop.use_retro(_retro_backdrop if _retro else null)
		_menu_bar.set_retro(_retro)


## Stretches the backdrop over the visible area and pins the guide bar to the bottom of the safe area,
## or of the open dialog's view when a split-screen pause keeps to Player 1's view.
func _layout_menu_kit(safe: Rect2) -> void:
	if not is_instance_valid(_menu_backdrop):
		return
	var fitting := _screen.scale.x
	var safe_frame := Rect2((safe.position - _screen.position) / fitting, safe.size / fitting)
	_menu_backdrop.position = _backdrop.position
	_menu_backdrop.size = _backdrop.size
	_menu_backdrop.visible = _page == "menu"
	_menu_cursor.size = _screen.size
	_menu_bar.fit(_modal_view_rect() if is_instance_valid(_overlay) else _backdrop, safe_frame)
	_sync_menu_bar()


## Shows the guide bar on menu pages and over dialogs, titled for whatever is in front.
func _sync_menu_bar() -> void:
	if not is_instance_valid(_menu_bar):
		return
	var overlay_open := is_instance_valid(_overlay)
	_menu_bar.visible = _page == "menu" or overlay_open
	_menu_bar.title = _overlay_title if overlay_open else _menu_title
	_menu_bar.back_enabled = _cancel_dialog.is_valid() if overlay_open else _menu_can_go_back()


func _menu_can_go_back() -> bool:
	return not _menu_stack.is_empty()


## Back from the guide bar, Escape or a controller's B button.
func _go_back() -> void:
	if is_instance_valid(_overlay):
		if _cancel_dialog.is_valid():
			_cancel_dialog.call()
	elif _page == "menu":
		_menu_back()


## OK on the guide bar presses whichever control has focus.
func _press_focused() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is BaseButton and not (focused as BaseButton).disabled and focused.is_visible_in_tree():
		(focused as BaseButton).pressed.emit()
	elif focused is LineEdit:
		(focused as LineEdit).text_submitted.emit((focused as LineEdit).text)


func _logo(parent: Control, x: float, y: float) -> void:
	for row in range(2):
		for col in range(4):
			if (row + col) % 2 == 0:
				_rect(parent, Rect2(x + col * 7 - row * 3, y + row * 7, 7, 7), GOLD)


## Cups group the selectable courses on course select; a Grand Prix races a whole cup.
const CUP_NAMES := ["Campus Cup", "Indoor Cup", "Varsity Cup", "Discovery Cup"]
const CUP_ICONS := ["campus", "indoor", "battle", "graphics"]
const CUP_PALETTES := ["teal", "orange", "blue", "purple"]
const CARD_PALETTES := ["blue", "green", "orange", "pink", "teal", "purple", "red", "navy"]
## Guide bar titles for the event being set up.
const EVENT_TITLES := {"gp": "Grand Prix", "vs": "VS Race", "tt": "Time Trial", "battle": "Battle",
	"host": "Host Race", "host_gp": "Host Grand Prix", "join": "Join"}
const BATTLE_NAMES := ["Pennant Survival", "Checkpoint Sprint", "Token Rally"]
const BATTLE_DETAILS := ["Land hits and protect your shields", "Cross gates in order to score",
	"Collect gold tokens before time runs out"]
## Palette and icon for each battle mode tile.
const BATTLE_LOOKS := [["red", "pennant"], ["teal", "checkpoint"], ["yellow", "token"]]
const ENGINE_PALETTES := ["green", "teal", "orange", "red", "purple"]
## The Controls panel: action, Player 1 keys, Player 2 keys and controller.
const CONTROL_ROWS := [
	["Accelerate / Brake", "W / S", "Up / Down", "RT / LT"],
	["Steer", "A / D", "Left / Right", "Left Stick"],
	["Drift", "Space", "Shift", "A"],
	["Use Item", "U", "Enter", "X"],
	["Look Behind", "C", "/", "LB"],
	["Air Trick", "Space or Q", "Shift or Ctrl", "RB"],
	["Pause", "Escape", "Escape", "Start"],
]
## The Handling sheet's settings, in the order of Handling's axes, each with the line under it.
const HANDLING_LABELS := ["Steering Speed", "Drift Turn Speed", "Drift Speed Retention"]
const HANDLING_NOTES := ["How quickly the kart turns when you steer", "How quickly a drift tightens or widens",
	"How much speed you keep through a drift"]


func show_menu(titles: Array) -> void:
	_local_index = -1
	_titles = titles.duplicate()
	_track = clampi(_track, 0, maxi(0, _titles.size() - 1))
	if not Campus.is_course_selectable(_track):
		_track = 0
	# Returning from a race keeps the page and its history, so the next race is a press away.
	_racer_flow = false
	if _menu_page == "course":
		_menu_cup = _cup_of(_track)
	_render_menu("" if _menu_page == "course" else str(_menu_focus.get(_menu_page, "")), true)


## Builds the current menu page. entering pops the tiles in. A page opened from another slides in
## a whole frame across as the old one slides out, as in MK8D, its tiles riding along at full size.
func _render_menu(focus_name := "", entering := false) -> void:
	_portrait_menu = _safe_viewport().size.aspect() < 0.98
	var slid := _menu_slide != 0 and _page == "menu"
	_clear("menu")
	_menu_tiles.clear()
	_cup_tiles.clear()
	_course_panel = null
	_shown_cup = -1
	var fallback: Control
	match _menu_page:
		"options":
			fallback = _build_menu_options()
		"mode":
			fallback = _build_menu_modes()
		"lan":
			fallback = _build_menu_lan()
		"engine":
			fallback = _build_menu_engines()
		"course":
			fallback = _build_menu_courses()
		"battle":
			fallback = _build_menu_battles()
		_:
			_menu_page = "title"
			_menu_stack.clear()
			fallback = _build_menu_title()
	_unify_menu_faces()
	_menu_backdrop.set_purple(_menu_page == "course", slid)
	_menu_title = _menu_page_title()
	var target: Control = null
	if not focus_name.is_empty():
		target = _content.find_child(focus_name, true, false) as Control
	if not _can_focus(target):
		target = fallback
	if _can_focus(target):
		target.grab_focus()
	if entering and not slid:
		MenuKit.Motion.pop_in(_menu_tiles)
	_sync_menu_bar()


## Retro Arcade letters every caption on a menu page in one face. The course page weighs every
## selectable course name, so the cards keep their face as the cups change.
func _unify_menu_faces() -> void:
	var texts := []
	if _menu_page == "course":
		for course in _titles.size():
			if Campus.is_course_selectable(course):
				texts.append(str(_titles[course]))
	MenuKit.Tile.unify_faces(_menu_tiles, texts)


## The guide bar's title for the open menu page. The title page has none, as the logo above it
## names the game.
func _menu_page_title() -> String:
	match _menu_page:
		"options":
			return "Options"
		"mode":
			if _players == 4:
				return "4 Players" if _four_player_ready else "Connect Two Controllers for Players 3 and 4"
			return "Split Screen" if _players == 2 else "Solo"
		"lan":
			return "LAN"
		"engine":
			return EVENT_TITLES.get(_menu_event, "")
		"course":
			return CUP_NAMES[_menu_cup]
		"battle":
			return "Battle"
	return ""


## Opens a menu page. The title page and pages already behind this one count as going back.
func _menu_go(page: String) -> void:
	_remember_menu_focus()
	var backwards := page == "title" or _menu_stack.has(page)
	var direction := 0 if page == _menu_page else (-1 if backwards else 1)
	if page == "title":
		_menu_stack.clear()
	elif _menu_stack.has(page):
		_menu_stack.resize(_menu_stack.find(page))
	elif page != _menu_page:
		_menu_stack.append(_menu_page)
	_open_menu_page(page, direction)


## Back one page, from the guide bar, Escape or a controller's B button.
func _menu_back() -> void:
	if _menu_stack.is_empty():
		return
	_remember_menu_focus()
	var leaving := _menu_page
	var previous: String = _menu_stack.pop_back()
	_open_menu_page(previous, -1)
	if leaving == "course" and previous == "engine":
		# Racer setup sits between the engine class and the course, so Back reopens it.
		_show_drivers(0, true)


func _open_menu_page(page: String, direction: int) -> void:
	_menu_slide = direction
	_menu_page = page
	if page == "course":
		_menu_cup = _cup_of(_track)
	_render_menu("" if page == "course" else str(_menu_focus.get(page, "")))


func _remember_menu_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused and is_instance_valid(_content) and _content.is_ancestor_of(focused):
		_menu_focus[_menu_page] = str(focused.name)


func _can_focus(control: Control) -> bool:
	return is_instance_valid(control) and control.focus_mode != Control.FOCUS_NONE and control.is_visible_in_tree() \
		and not _tile_disabled(control)


func _tile_disabled(control: Control) -> bool:
	return control is BaseButton and (control as BaseButton).disabled


func _menu_frame() -> Vector2:
	return PORTRAIT_SIZE if _portrait_menu else SIZE


## Cells for count tiles in rows of columns, centred in the space above the guide bar. extra
## reserves room under the rows.
func _tile_cells(count: int, tile: Vector2, gap: float, columns: int, extra := 0.0) -> Array[Rect2]:
	var frame := _menu_frame()
	var rows := ceili(count / float(columns))
	var height := rows * tile.y + (rows - 1) * gap + extra
	var top := maxf(24.0, (frame.y - MenuKit.BAR_HEIGHT - height) * 0.5)
	var cells: Array[Rect2] = []
	for index in count:
		var row := floori(index / float(columns))
		var in_row := mini(columns, count - row * columns)
		var left := (frame.x - in_row * tile.x - (in_row - 1) * gap) * 0.5
		cells.append(Rect2(Vector2(left + (index - row * columns) * (tile.x + gap), top + row * (tile.y + gap)), tile))
	return cells


func _tile_rows(tiles: Array, columns: int) -> Array:
	var rows := []
	for index in tiles.size():
		if index % columns == 0:
			rows.append([])
		rows[-1].append(tiles[index])
	return rows


func _menu_tile(id: String, title: String, bounds: Rect2, action: Callable, look: MenuKit.Tile.Look,
		palette: String, icon := "", parent: Control = null) -> MenuKit.Tile:
	var tile := MenuKit.Tile.new().setup(title, look, palette, icon)
	tile.name = id
	tile.position = bounds.position
	tile.size = bounds.size
	tile.set_retro(_retro)
	tile.pressed.connect(action)
	(parent if parent else _content).add_child(tile)
	_menu_tiles.append(tile)
	return tile


## Lays out a page of big tiles. Each entry is [name, title, palette, icon, action], with an
## optional enabled flag.
func _place_tiles(entries: Array, tile: Vector2, gap: float, columns: int, label_pixels: int, extra := 0.0) -> Array:
	var cells := _tile_cells(entries.size(), tile, gap, columns, extra)
	var tiles := []
	for index in entries.size():
		var entry: Array = entries[index]
		var made := _menu_tile(entry[0], entry[1], cells[index], entry[4], MenuKit.Tile.Look.TILE, entry[2], entry[3])
		made.label_pixels = label_pixels
		made.disabled = entry.size() > 5 and not entry[5]
		tiles.append(made)
	return tiles


func _first_enabled(tiles: Array) -> Control:
	for tile: Control in tiles:
		if not _tile_disabled(tile):
			return tile
	return null


## Wires focus across rows of tiles. Left and right wrap within a row; up and down move to the
## nearest tile in the next row, wrapping from the bottom row to the top. Disabled tiles are skipped.
func _link_tiles(rows: Array) -> void:
	var live := []
	for row: Array in rows:
		var usable := []
		for tile: Control in row:
			if _tile_disabled(tile):
				tile.focus_mode = Control.FOCUS_NONE
			else:
				usable.append(tile)
		if not usable.is_empty():
			live.append(usable)
	for r in live.size():
		var row: Array = live[r]
		var above: Array = live[posmod(r - 1, live.size())]
		var below: Array = live[(r + 1) % live.size()]
		for i in row.size():
			var tile: Control = row[i]
			tile.focus_neighbor_left = tile.get_path_to(row[posmod(i - 1, row.size())])
			tile.focus_neighbor_right = tile.get_path_to(row[(i + 1) % row.size()])
			tile.focus_neighbor_top = tile.get_path_to(_nearest_tile(tile, above))
			tile.focus_neighbor_bottom = tile.get_path_to(_nearest_tile(tile, below))


func _nearest_tile(from: Control, row: Array) -> Control:
	var x := from.get_global_rect().get_center().x
	var best: Control = row[0]
	for tile: Control in row:
		if absf(tile.get_global_rect().get_center().x - x) < absf(best.get_global_rect().get_center().x - x):
			best = tile
	return best


func _build_menu_title() -> Control:
	var entries := [
		["Players1", "Solo", "red", "solo", _choose_players.bind(1)],
		["Players2", "Split Screen", "green", "split", _choose_players.bind(2)],
		["Players0", "LAN", "purple", "lan", _choose_players.bind(0)],
	]
	# Four views need more width than an upright phone has.
	if not _portrait_menu:
		entries.insert(2, ["Players4", "4 Players", "orange", "four", _choose_players.bind(4)])
	var columns := 1 if _portrait_menu else entries.size()
	var gap := 28.0 if _portrait_menu else 44.0
	var options_size := Vector2(520, 96) if _portrait_menu else Vector2(360, 86)
	var tiles: Array
	if _portrait_menu:
		tiles = _place_tiles(entries, Vector2(520, 250), 28, columns, 34, gap + options_size.y)
	else:
		tiles = _place_tiles(entries, Vector2(272, 360), 28, columns, 36, gap + options_size.y)
	var last: Control = tiles[-1]
	var options := _menu_tile("MenuOptions", "Options",
		Rect2(Vector2((_menu_frame().x - options_size.x) * 0.5, last.position.y + last.size.y + gap), options_size),
		_menu_go.bind("options"), MenuKit.Tile.Look.WIDE, "steel", "options")
	options.label_pixels = 30
	var rows := _tile_rows(tiles, columns)
	rows.append([options])
	_link_tiles(rows)
	var chosen := _content.find_child("Players%d" % _players, false, false) as Control
	return chosen if chosen != null else _first_enabled(tiles)


func _build_menu_options() -> Control:
	var entries := [
		["MenuHandling", "Handling", "teal", "handling", _show_handling.bind(false)],
		["MenuGraphics", "Graphics", "blue", "graphics", _show_graphics.bind(false)],
		# Touch devices open their steering settings; elsewhere Controls lists the keys and buttons.
		["MenuControls", "Controls", "orange", "controls", _show_touch_settings.bind(false) if _touch_menu else _show_controls],
	]
	var columns := 1 if _portrait_menu else 3
	var tiles := _place_tiles(entries, Vector2(520, 240) if _portrait_menu else Vector2(300, 320),
		28 if _portrait_menu else 36, columns, 34)
	_link_tiles(_tile_rows(tiles, columns))
	return _first_enabled(tiles)


func _build_menu_modes() -> Control:
	var ready := _players != 4 or _four_player_ready
	var entries := [
		["ModeGrandPrix", "Grand Prix", "red", "grand_prix", _choose_event.bind("gp"), ready and _titles.size() >= 2],
		["ModeVersus", "VS Race", "orange", "versus", _choose_event.bind("vs"), ready and not _titles.is_empty()],
	]
	if _players == 1:
		entries.append(["ModeTrial", "Time Trial", "teal", "time_trial", _choose_event.bind("tt"), not _titles.is_empty()])
	entries.append(["BattleModes", "Battle", "purple", "battle", _battle_menu, ready])
	var columns := 2 if _portrait_menu else entries.size()
	var tiles := _place_tiles(entries, Vector2(260, 300) if _portrait_menu else Vector2(260, 340), 28, columns, 32)
	_four_player_launch = tiles[1] if _players == 4 else null
	_link_tiles(_tile_rows(tiles, columns))
	return _first_enabled(tiles)


func _build_menu_lan() -> Control:
	var entries := [
		["HostRace", "Host Race", "blue", "host", _choose_event.bind("host"), not _titles.is_empty()],
		["HostGrandPrix", "Host Grand Prix", "pink", "host_gp", _choose_event.bind("host_gp"), _titles.size() >= 2],
		["JoinLan", "Join", "green", "join", _choose_join],
	]
	var columns := 1 if _portrait_menu else 3
	var tiles := _place_tiles(entries, Vector2(520, 250) if _portrait_menu else Vector2(320, 360),
		28 if _portrait_menu else 36, columns, 34)
	_link_tiles(_tile_rows(tiles, columns))
	return _first_enabled(tiles)


func _build_menu_engines() -> Control:
	var classes: Array = EngineClass.PACE.keys()
	var cells := _tile_cells(classes.size(), Vector2(520, 96) if _portrait_menu else Vector2(460, 78),
		20 if _portrait_menu else 16, 1)
	var tiles := []
	var current: Control = null
	for index in classes.size():
		var cc: int = classes[index]
		var tile := _menu_tile("EngineCC%d" % cc, "%dcc" % cc, cells[index], _pick_engine_class.bind(cc),
			MenuKit.Tile.Look.WIDE, ENGINE_PALETTES[index % ENGINE_PALETTES.size()], "gauge")
		tile.icon_value = index / float(maxi(1, classes.size() - 1))
		tile.label_pixels = 34
		tile.marked = cc == _selected_cc
		tile.tooltip_text = "%d%% speed" % roundi(EngineClass.multiplier(cc) * 100.0)
		tiles.append(tile)
		if tile.marked:
			current = tile
	_link_tiles(_tile_rows(tiles, 1))
	return current if current else _first_enabled(tiles)


func _build_menu_battles() -> Control:
	var entries := []
	for mode in BATTLE_NAMES.size():
		entries.append(["BattleMode%d" % mode, BATTLE_NAMES[mode], BATTLE_LOOKS[mode][0], BATTLE_LOOKS[mode][1],
			_choose_battle_mode.bind(mode)])
	var columns := 1 if _portrait_menu else 3
	var tiles := _place_tiles(entries, Vector2(520, 250) if _portrait_menu else Vector2(320, 360),
		28 if _portrait_menu else 36, columns, 32)
	# The rules stay in the tooltip and the screen reader name; the tile shows only the mode.
	for mode in tiles.size():
		var tile: MenuKit.Tile = tiles[mode]
		tile.tooltip_text = BATTLE_DETAILS[mode]
		tile.accessibility_description = BATTLE_DETAILS[mode]
	_link_tiles(_tile_rows(tiles, columns))
	return _content.find_child("BattleMode%d" % _menu_battle_mode, false, false) as Control


## Course select: a row of cups over a glass panel holding the focused cup's course cards. The
## panel fits the shown cup's cards with COURSE_PANEL_PAD around them, centred under the cups, so a
## short cup never leaves empty glass beside its cards. The cups stay put, placed for the tallest
## panel.
func _build_menu_courses() -> Control:
	var frame := _menu_frame()
	var cups: Array[int] = []
	var tallest := 0.0
	for cup in CUP_NAMES.size():
		if not _cup_courses(cup).is_empty():
			cups.append(cup)
			tallest = maxf(tallest, _course_panel_size(cup).y)
	if cups.is_empty():
		return null
	if not cups.has(_menu_cup):
		_menu_cup = cups[0]
	var cup_size := Vector2.ONE * (132.0 if _portrait_menu else 170.0)
	var cup_gap := 16.0 if _portrait_menu else 48.0
	var top := maxf(24.0, (frame.y - MenuKit.BAR_HEIGHT - cup_size.y - 32.0 - tallest) * 0.5)
	var row_width := cups.size() * cup_size.x + (cups.size() - 1) * cup_gap
	var cup_row := []
	_cup_tiles.resize(CUP_NAMES.size())
	for index in cups.size():
		var cup := cups[index]
		var bounds := Rect2(Vector2((frame.x - row_width) * 0.5 + index * (cup_size.x + cup_gap), top), cup_size)
		var tile := _menu_tile("Cup%d" % cup, CUP_NAMES[cup], bounds, _press_cup.bind(cup), MenuKit.Tile.Look.CUP,
			CUP_PALETTES[cup], CUP_ICONS[cup])
		tile.tooltip_text = CUP_NAMES[cup]
		tile.focus_entered.connect(_show_cup.bind(cup))
		_cup_tiles[cup] = tile
		cup_row.append(tile)
	_link_tiles([cup_row])
	_course_panel = Panel.new()
	_course_panel.name = "CoursePanel"
	_course_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_course_panel.position.y = top + cup_size.y + 32.0
	_install_style(_course_panel, "panel", MenuKit.Styles.glass())
	_content.add_child(_course_panel)
	_show_cup(_menu_cup, false)
	if _is_prix():
		return _cup_tiles[_menu_cup]
	return _course_target()


func _is_prix() -> bool:
	return _menu_event == "gp" or _menu_event == "host_gp"


func _cup_of(course: int) -> int:
	return Campus.cup_of(course)


func _cup_courses(cup: int) -> Array[int]:
	var courses: Array[int] = []
	for course in _titles.size():
		if Campus.is_course_selectable(course) and _cup_of(course) == cup:
			courses.append(course)
	return courses


## The space between course cards, and the glass around them on the course panel.
const COURSE_GAP := 24.0
const COURSE_PANEL_PAD := Vector2(32.0, 24.0)


func _course_columns() -> int:
	return 2 if _portrait_menu else 3


func _course_card_size() -> Vector2:
	return Vector2(264, 224) if _portrait_menu else Vector2(330, 270)


## The course panel for one cup: its cards in rows of _course_columns(), COURSE_GAP apart, with
## COURSE_PANEL_PAD of glass around them.
func _course_panel_size(cup: int) -> Vector2:
	var count := maxi(1, _cup_courses(cup).size())
	var columns := mini(_course_columns(), count)
	var rows := ceili(count / float(_course_columns()))
	var card := _course_card_size()
	return Vector2(columns * card.x + (columns - 1) * COURSE_GAP, rows * card.y + (rows - 1) * COURSE_GAP) \
		+ COURSE_PANEL_PAD * 2.0


## Fills the course panel with one cup's courses and names the cup in the guide bar. In a Grand
## Prix the cards only preview the cup; the cup itself starts the series. If a card held the
## cursor, the cursor moves onto the new cup's course instead of going with the old card.
func _show_cup(cup: int, animate := true) -> void:
	if cup == _shown_cup or not is_instance_valid(_course_panel):
		return
	var focused := get_viewport().gui_get_focus_owner()
	var held := focused != null and _course_panel.is_ancestor_of(focused)
	for child in _course_panel.get_children():
		_menu_tiles.erase(child)
		_course_panel.remove_child(child)
		child.queue_free()
	_menu_cup = cup
	_shown_cup = cup
	_menu_title = CUP_NAMES[cup]
	for other: MenuKit.Tile in _cup_tiles:
		if other:
			other.marked = other.name == "Cup%d" % cup
			other.queue_redraw()
	_sync_menu_bar()
	_course_panel.size = _course_panel_size(cup)
	_course_panel.position.x = (_menu_frame().x - _course_panel.size.x) * 0.5
	var courses := _cup_courses(cup)
	var columns := _course_columns()
	var card := _course_card_size()
	var gap := COURSE_GAP
	var rows := ceili(courses.size() / float(columns))
	var top := (_course_panel.size.y - rows * card.y - (rows - 1) * gap) * 0.5
	var cards := []
	for index in courses.size():
		var course := courses[index]
		var row := floori(index / float(columns))
		var in_row := mini(columns, courses.size() - row * columns)
		var left := (_course_panel.size.x - in_row * card.x - (in_row - 1) * gap) * 0.5
		var bounds := Rect2(Vector2(left + (index - row * columns) * (card.x + gap), top + row * (card.y + gap)), card)
		var tile := _menu_tile("Course%d" % course, str(_titles[course]), bounds, _press_course.bind(course),
			MenuKit.Tile.Look.CARD, CARD_PALETTES[course % CARD_PALETTES.size()], "", _course_panel)
		tile.label_pixels = 22 if _portrait_menu else 24
		if _is_prix():
			tile.focus_mode = Control.FOCUS_NONE
			tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dress_course_card(tile, course)
		cards.append(tile)
	_unify_menu_faces()
	if cards.is_empty():
		return
	if not _is_prix():
		var card_rows := _tile_rows(cards, columns)
		_link_tiles(card_rows)
		var cup_tile: MenuKit.Tile = _cup_tiles[cup] if cup < _cup_tiles.size() else null
		if cup_tile:
			for tile: Control in card_rows[0]:
				tile.focus_neighbor_top = tile.get_path_to(cup_tile)
			for tile: Control in card_rows[-1]:
				tile.focus_neighbor_bottom = tile.get_path_to(cup_tile)
		var target := _course_target()
		for other: MenuKit.Tile in _cup_tiles:
			if other and target:
				other.focus_neighbor_top = other.get_path_to(target)
				other.focus_neighbor_bottom = other.get_path_to(target)
		if held and _can_focus(target):
			target.grab_focus()
	if animate:
		MenuKit.Motion.pop_in(cards)


## Puts the route drawing and, for the current course, a check on a course card. Like MK8D's, the
## card shows no lap count.
func _dress_course_card(card: MenuKit.Tile, course: int) -> void:
	var art := card.art_rect()
	var route := CircuitArtwork.new()
	route.name = "Route"
	route.plain = true
	route.retro = _retro
	route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route.position = art.position
	route.size = art.size
	if course < _routes.size():
		route.route = _routes[course]
	card.add_child(route)
	if course == _track and not _is_prix():
		var check := MenuKit.Badge.new()
		check.name = "Check"
		check.retro = _retro
		check.position = Vector2(art.end.x - 36.0, art.position.y + 6.0)
		check.size = Vector2(30, 30)
		card.add_child(check)


## The card for the selected course in the open cup, or the cup's first card.
func _course_target() -> Control:
	if not is_instance_valid(_course_panel):
		return null
	var card := _course_panel.get_node_or_null("Course%d" % _track) as Control
	if card:
		return card
	for child in _course_panel.get_children():
		if child is MenuKit.Tile:
			return child
	return null


func _press_cup(cup: int) -> void:
	_show_cup(cup)
	if _is_prix():
		var courses := _cup_courses(cup)
		if not courses.is_empty():
			_press_course(courses[0])
		return
	var target := _course_target()
	if _can_focus(target):
		target.grab_focus()


func _press_course(course: int) -> void:
	set_selected_track(course)
	match _menu_event:
		"gp", "host_gp":
			_start_championship()
		"tt":
			_start_trial()
		"host":
			_host()
		_:
			_start()


func set_selected_engine_class(cc: int) -> void:
	_selected_cc = cc


func set_race_engine_class(cc: int) -> void:
	_race_cc = cc


func _show_engine_classes() -> void:
	_menu_go("engine")


## Picks an engine class. On the engine page it also moves on to racer setup.
func _pick_engine_class(cc: int) -> void:
	engine_class_requested.emit(cc)
	if _page != "menu" or _menu_page != "engine" or is_instance_valid(_overlay):
		return
	for tile in _menu_tiles:
		var engine := tile as MenuKit.Tile
		if engine:
			engine.marked = engine.name == "EngineCC%d" % _selected_cc
			engine.queue_redraw()
	_show_drivers(0, true)


func set_selected_track(course: int) -> void:
	_track = clampi(course, 0, maxi(0, _titles.size() - 1))


func _choose_players(players: int) -> void:
	_players = players
	_menu_stack.assign(["title"])
	_menu_focus["title"] = "Players%d" % players
	_open_menu_page("mode" if players > 0 else "lan", 1)


## Whether two controllers are connected. The four-player mode page unlocks as they connect.
func set_four_player_ready(ready: bool) -> void:
	if ready == _four_player_ready:
		return
	_four_player_ready = ready
	if _page == "menu" and _menu_page == "mode" and _players == 4 and not is_instance_valid(_overlay):
		_remember_menu_focus()
		_open_menu_page("mode", 0)


func _choose_event(event: String) -> void:
	_menu_event = event
	_menu_go("engine")


func _choose_join() -> void:
	_menu_event = "join"
	_show_drivers(0, true)


func _show_courses(event: String) -> void:
	_menu_event = event
	_menu_go("course")


func set_racer_selection(drivers: PackedInt32Array, chassis: PackedInt32Array, paints: PackedInt32Array) -> void:
	_selected_drivers = drivers.duplicate()
	_selected_karts = chassis.duplicate()
	_selected_paints = paints.duplicate()


## Opens racer setup. With flow, confirming the setup continues the event being set up.
func _show_drivers(slot: int, flow := false) -> void:
	RacerSelect.new().populate(self, slot)
	_racer_flow = flow
	_sync_menu_bar()


## Racer setup confirmed: inside the menu flow it continues to the course, battle or address.
func _racer_done() -> void:
	var proceed := _racer_flow and _page == "menu"
	_racer_flow = false
	hide_pause()
	if not proceed:
		return
	match _menu_event:
		"battle":
			_launch_battle(_menu_battle_mode)
		"join":
			_join_dialog()
		_:
			_menu_go("course")


func _close_racer_select() -> void:
	_racer_flow = false
	hide_pause()


func _start() -> void:
	start_requested.emit(_track, _players)

func _start_trial() -> void:
	time_trial_requested.emit(_track)

func _grand_prix_menu() -> void:
	_show_courses("host_gp" if _players == 0 else "gp")


func _start_championship() -> void:
	hide_pause()
	if _players == 0:
		host_grand_prix_requested.emit(_track)
	else:
		championship_requested.emit(_track, _players)


func _host() -> void:
	host_requested.emit(_track)


func _battle_menu() -> void:
	_menu_event = "battle"
	_menu_go("battle")


func _choose_battle_mode(mode: int) -> void:
	_menu_battle_mode = mode
	_menu_event = "battle"
	_show_drivers(0, true)


func _launch_battle(mode: int) -> void:
	hide_pause()
	battle_requested.emit(mode, _players)


## The controls reference under Options, with the music shortcut. OK or Back closes it.
func _show_controls() -> void:
	var sheet := Rect2(166, 130, 948, 460)
	var at := sheet.position
	_modal("Controls", hide_pause, sheet)
	var columns := [[36.0, 260.0], [304.0, 200.0], [512.0, 200.0], [720.0, 192.0]]
	var headings := ["", "Player 1", "Player 2", "Controller"]
	for column in range(1, columns.size()):
		_sheet_text(headings[column], Rect2(at + Vector2(columns[column][0], 28), Vector2(columns[column][1], 30)), 18,
			Color(1.0, 1.0, 1.0, 0.8))
	for row in CONTROL_ROWS.size():
		var top := 70.0 + row * 44.0
		if row % 2 == 0:
			# Faint bands on alternate rows guide the eye across the columns.
			var band := Panel.new()
			band.position = at + Vector2(20, top)
			band.size = Vector2(908, 44)
			band.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var shade := StyleBoxFlat.new()
			shade.bg_color = Color(1.0, 1.0, 1.0, 0.07)
			shade.set_corner_radius_all(10)
			shade.anti_aliasing = true
			_install_style(band, "panel", shade)
			_overlay.add_child(band)
		_sheet_text(CONTROL_ROWS[row][0], Rect2(at + Vector2(columns[0][0], top), Vector2(columns[0][1], 44)), 20)
		for column in range(1, columns.size()):
			var keys := MenuKit.Keys.new()
			keys.binding = CONTROL_ROWS[row][column]
			keys.pad = column == 3
			keys.pixels = 18
			keys.set_retro(_retro)
			keys.position = at + Vector2(columns[column][0], top + 2)
			keys.size = Vector2(columns[column][1], 40)
			_overlay.add_child(keys)
	_sheet_text("M toggles music. Arrow keys also drive in Solo and LAN.", Rect2(at + Vector2(36, 396), Vector2(876, 36)),
		18, DIALOG_NOTE, 700)
	# The sheet holds nothing to choose, so an invisible button over it takes focus and lets OK close it.
	var close := Button.new()
	close.name = "ControlsSheet"
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		close.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	close.set_meta("kit_cursor", false)
	close.set_meta(MenuKit.BACK_SOUND, true)
	close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close.focus_mode = Control.FOCUS_ALL
	close.position = sheet.position
	close.size = sheet.size
	close.pressed.connect(hide_pause)
	_overlay.add_child(close)
	close.grab_focus()


func _join_dialog() -> void:
	var sheet := Rect2(380, 232, 520, 256)
	var at := sheet.position
	# Titled like the LAN tile that opens it; the sheet's own tile says what it does.
	_modal(EVENT_TITLES["join"], hide_pause, sheet)
	_sheet_text("Host IP Address", Rect2(at + Vector2(40, 28), Vector2(440, 26)), 18)
	var address := LineEdit.new()
	address.name = "HostAddress"
	address.position = at + Vector2(40, 60)
	address.size = Vector2(440, 52)
	address.text = _address
	address.placeholder_text = "For example, 192.168.1.20"
	address.add_theme_font_override("font", MenuKit.Pen.font(800))
	address.add_theme_font_size_override("font_size", 22)
	address.add_theme_color_override("font_color", MenuKit.INK)
	address.add_theme_color_override("caret_color", MenuKit.INK)
	address.add_theme_color_override("font_placeholder_color", Color(MenuKit.INK, 0.45))
	address.add_theme_color_override("selection_color", Color(MenuKit.YELLOW, 0.6))
	var field := StyleBoxFlat.new()
	field.bg_color = Color(1.0, 1.0, 1.0, 0.94)
	field.set_corner_radius_all(16)
	field.corner_detail = 8
	field.anti_aliasing = true
	field.content_margin_left = 18.0
	field.content_margin_right = 18.0
	field.content_margin_top = 6.0
	field.content_margin_bottom = 6.0
	_install_style(address, "normal", field)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = MenuKit.YELLOW
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(16)
	ring.corner_detail = 8
	ring.anti_aliasing = true
	ring.set_expand_margin_all(3.0)
	_install_style(address, "focus", ring)
	_overlay.add_child(address)
	var join := _dialog_tile("JoinRace", "Join Race", Rect2(at + Vector2(40, 128), Vector2(440, 52)), _join.bind(address))
	var refresh := func(value: String) -> void:
		join.disabled = value.strip_edges().is_empty()
		join.focus_mode = Control.FOCUS_NONE if join.disabled else Control.FOCUS_ALL
		join.queue_redraw()
	refresh.call(address.text)
	address.text_changed.connect(refresh)
	address.text_submitted.connect(func(_value: String) -> void: _join(address))
	address.focus_neighbor_top = address.get_path_to(join)
	address.focus_neighbor_bottom = address.get_path_to(join)
	join.focus_neighbor_top = join.get_path_to(address)
	join.focus_neighbor_bottom = join.get_path_to(address)
	var note := _sheet_text("Searching for a race on this network…", Rect2(at + Vector2(40, 196), Vector2(440, 32)), 18,
		DIALOG_NOTE, 700)
	note.name = "JoinNote"
	address.grab_focus()
	address.caret_column = address.text.length()
	lan_search_requested.emit()


## A host announced itself on the local network: fill the Join sheet unless the player typed another address.
func show_lan_host(host_address: String) -> void:
	var address := _overlay.find_child("HostAddress", true, false) as LineEdit
	var note := _overlay.find_child("JoinNote", true, false) as Label
	if not address or not note or note.text.ends_with(host_address):
		return
	if address.text.strip_edges().is_empty() or address.text == _found_address:
		address.text = host_address
		address.caret_column = host_address.length()
		address.text_changed.emit(host_address)
	_found_address = host_address
	note.text = "Found a race at " + host_address


func _join(address: LineEdit) -> void:
	var value := address.text.strip_edges()
	if value.is_empty():
		return
	_address = value
	join_requested.emit(value)


func show_network_status(message: String, failed := false) -> void:
	var sheet := Rect2(380, 234, 520, 252)
	var at := sheet.position
	_modal("Connection Error" if failed else "LAN Multiplayer", _cancel_network, sheet)
	var detail := _sheet_text(message, Rect2(at + Vector2(40, 28), Vector2(440, 120)), 22)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close := _dialog_tile("NetworkOk" if failed else "NetworkCancel", "OK" if failed else "Cancel",
		Rect2(at + Vector2(130, 172), Vector2(260, 52)), _cancel_network, 22, true)
	close.grab_focus()


func show_network_error(message: String) -> void:
	show_network_status(message, true)


func _cancel_network() -> void:
	hide_pause()
	cancel_network_requested.emit()


func set_local_index(index: int) -> void:
	_local_index = index
	for view in _minimaps.size():
		_minimaps[view].set_view(view, _minimaps.size(), index)


func show_race(players: int, time_trial := false, battle_mode := -1) -> void:
	_clear("race")
	_race_players = players
	if players > 1:
		_rect(_content, Rect2(_backdrop.position.x, 359, _backdrop.size.x, 2), Color("#141815")).name = "Divider"
	if players > 2:
		_rect(_content, Rect2(639, _backdrop.position.y, 2, _backdrop.size.y), Color("#141815")).name = "ColumnDivider"
	for player in players:
		var share := _player_view(player)
		var bounds := Rect2(share.position * SIZE, share.size * SIZE)
		var effects := _effects(_content, bounds)
		_anchor_race(effects, player, Vector2.ZERO, true)
		_build_hud(player, players, bounds, effects, time_trial, battle_mode)
	_resize()


## A player's race view as fractions of the visible area: the whole of it, a half above or
## below, or a quarter.
func _player_view(player: int) -> Rect2:
	var grid := Vector2(2 if _race_players > 2 else 1, 2 if _race_players > 1 else 1)
	return Rect2(Vector2(player % int(grid.x), floori(player / grid.x)) / grid, Vector2.ONE / grid)


func _anchor_race(node: Control, player: int, anchor: Vector2, fill_view := false) -> void:
	_race_anchors.append({
		"node": node, "player": player, "anchor": anchor,
		"position": node.position, "fill_view": fill_view,
	})
	if _covers_view(_hud_cover, player):
		# Built while a dialog is open, such as a spectator bar during an online race.
		for item in _race_hud_items(node):
			item.self_modulate.a = 0.0


## While a dialog is open over the race, the HUD of each view under the dialog fades out with its
## shade, so no corner widget shows under the guide bar, and it fades back in as the dialog closes.
## A split-screen pause keeps to one player's view, so the other views keep their HUD in sight. view
## is the dialog's, as fractions of the visible area, or nothing while no dialog is open. The cover
## rides on self_modulate, apart from the reveal, fade and finish tweens that drive modulate.
## The views' screen effects and the split divider stay, under the dialog's scrim.
func _cover_race_hud(view: Rect2) -> void:
	if view == _hud_cover:
		return
	_hud_cover = view
	if _hud_cover_tween:
		_hud_cover_tween.kill()
	_hud_cover_tween = null
	var items: Array[CanvasItem] = []
	var hidden: Array[bool] = []
	for entry in _race_anchors:
		if is_instance_valid(entry.node):
			var covered := _covers_view(view, entry.player)
			for item in _race_hud_items(entry.node):
				items.append(item)
				hidden.append(covered)
	if items.is_empty():
		return
	_hud_cover_tween = _content.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for index in items.size():
		var covered: bool = hidden[index]
		_hud_cover_tween.tween_property(items[index], "self_modulate:a", 0.0 if covered else 1.0,
			DIALOG_FADE_IN if covered else DIALOG_FADE_OUT)


## A laid-out race node and everything drawn under it, or nothing for a view's screen effects.
func _race_hud_items(node: Control) -> Array[CanvasItem]:
	var items: Array[CanvasItem] = []
	if node is RaceEffects:
		return items
	items.append(node)
	for child in node.find_children("*", "CanvasItem", true, false):
		items.append(child as CanvasItem)
	return items


## Whether a dialog in view, as fractions of the visible area, lies over player's race view.
func _covers_view(view: Rect2, player: int) -> bool:
	return view.has_area() and view.intersects(_player_view(player))


func _layout_race(safe: Rect2) -> void:
	if _race_players == 0:
		return
	var fitting := _screen.scale.x
	var safe_frame := Rect2((safe.position - _screen.position) / fitting, safe.size / fitting)
	var divider := _content.get_node_or_null("Divider") as ColorRect
	if divider:
		divider.position = Vector2(_backdrop.position.x, _backdrop.get_center().y - 1.0)
		divider.size = Vector2(_backdrop.size.x, 2)
	var column_divider := _content.get_node_or_null("ColumnDivider") as ColorRect
	if column_divider:
		column_divider.position = Vector2(_backdrop.get_center().x - 1.0, _backdrop.position.y)
		column_divider.size = Vector2(2, _backdrop.size.y)
	for entry in _race_anchors:
		var player: int = entry.player
		var share := _player_view(player)
		var base := Rect2(share.position * SIZE, share.size * SIZE)
		var actual := Rect2(_backdrop.position + share.position * _backdrop.size, share.size * _backdrop.size)
		var critical := actual.intersection(safe_frame)
		if not critical.has_area():
			critical = actual
		var node: Control = entry.node
		if entry.fill_view:
			node.position = actual.position
			node.size = actual.size
		elif node is MenuKit.BottomBar:
			_fit_spectator_bar(node as MenuKit.BottomBar, actual, critical)
		else:
			node.position = entry.position + critical.position - base.position + (critical.size - base.size) * entry.anchor


## One player's race HUD, arranged like the classic kart racers: the held item top-left
## with the next item peeking out behind it, coins and laps bottom-left, the place
## numeral bottom-right under the course map, and a clock top-right only in modes that
## race against time.
func _build_hud(player: int, players: int, viewport: Rect2, effects: RaceEffects, time_trial: bool, battle_mode: int) -> void:
	var split := players > 1
	var identity := _local_index if _local_index >= 0 else player
	var tint: Color = PLAYER_TINTS[identity]
	var left := viewport.position.x
	var top := viewport.position.y
	var right := viewport.end.x
	var bottom := viewport.end.y
	var center := viewport.get_center().x
	var margin := Vector2(26, 14) if split else Vector2(36, 26)

	var map_bounds := Rect2(right - margin.x - 132, top + 112, 132, 118) if split \
		else Rect2(right - margin.x - 196, bottom - margin.y - 352, 196, 186)
	var minimap := Minimap.new()
	minimap.retro = _retro
	minimap.compact = split
	if _retro:
		minimap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.position = map_bounds.position
	minimap.size = map_bounds.size
	minimap.set_view(player, players, _local_index)
	minimap.set_route(_race_route)
	_content.add_child(minimap)
	_minimaps.append(minimap)
	_anchor_race(minimap, player, Vector2.ONE)

	var strip := RaceHud.CoinLapStrip.new()
	_skin_hud_widget(strip)
	strip.font = _digits_font
	strip.max_coins = Kart.MAX_COINS
	strip.setup(battle_mode, 32.0 if split else 44.0)
	strip.position = Vector2(left + margin.x, bottom - margin.y - strip.size.y)
	_content.add_child(strip)
	_anchor_race(strip, player, Vector2(0, 1))

	var place_size := Vector2(170, 104) if split else Vector2(250, 158)
	var place := _hud_widget(RaceHud.PlaceBadge.new(), Rect2(Vector2(right, bottom) - margin - place_size, place_size),
		player, Vector2.ONE) as RaceHud.PlaceBadge
	place.configure(100 if split else 168, 36 if split else 60)
	place.set_player_tint(tint, split)
	place.reveal_offset = Vector2(place_size.x + margin.x + 24.0, 0)
	place.visible = not time_trial

	# The next item sits up and to the left, partly hidden behind the held item.
	var reserve_side := 42.0 if split else 62.0
	var item_side := 72.0 if split else 104.0
	var reserve_bounds := Rect2(left + margin.x, top + margin.y, reserve_side, reserve_side)
	var item_bounds := Rect2(reserve_bounds.position + Vector2(0.82, 0.29) * reserve_side, Vector2.ONE * item_side)
	var reserve := _hud_widget(RaceHud.ItemRing.new(), reserve_bounds, player, Vector2.ZERO) as RaceHud.ItemRing
	var item := _hud_widget(RaceHud.ItemRing.new(), item_bounds, player, Vector2.ZERO) as RaceHud.ItemRing
	for ring: RaceHud.ItemRing in [reserve, item]:
		ring.ring_color = tint if split else Color.WHITE
		ring.reveal_offset = Vector2(left - item_bounds.end.x - 24.0, 0)

	var clock_size := Vector2(240, 66) if split else Vector2(300, 84)
	var clock_bounds := Rect2(Vector2(right - margin.x - clock_size.x, top + margin.y), clock_size)
	var clock := _hud_widget(RaceHud.RaceClock.new(), clock_bounds, player, Vector2(1, 0)) as RaceHud.RaceClock
	clock.font = _digits_font
	clock.setup(24 if split else 32, 32.0 if split else 42.0)
	clock.set_plate(battle_mode >= 0)
	clock.visible = time_trial or battle_mode >= 0

	var lane_height := 26.0 if split else 34.0
	var lane := _hud_widget(RaceHud.LaneCue.new(),
		Rect2(center - lane_height * 2.0, top + margin.y + 4.0, lane_height * 4.0, lane_height),
		player, Vector2(0.5, 0)) as RaceHud.LaneCue

	# The incoming-shell badge sits just right of the held item.
	var shell_alert := ShellAlert.new()
	shell_alert.retro = _retro
	if _retro:
		shell_alert.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shell_alert.size = Vector2.ONE * (50 if split else 68)
	shell_alert.position = Vector2(item_bounds.end.x + (8.0 if split else 12.0),
		item_bounds.get_center().y - shell_alert.size.y / 2.0).round()
	shell_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell_alert.hide()
	_content.add_child(shell_alert)
	_anchor_race(shell_alert, player, Vector2.ZERO)

	var banner := _hud_widget(RaceHud.RaceBanner.new(), viewport, player, Vector2.ZERO, true) as RaceHud.RaceBanner
	banner.compact = split
	_banners.append(banner)

	var fields := {
		"item": item, "reserve": reserve, "strip": strip, "lap": strip, "coins": strip,
		"place": place, "time": clock, "trial_split": clock, "banner": banner,
		"lane_panel": lane, "lane_label": lane, "shell_alert": shell_alert, "minimap": minimap,
		"effects": effects, "tint": tint, "finished": false, "spectating": false, "revealed": false, "banner_value": "",
		"split": split, "time_trial": time_trial, "battle_mode": battle_mode, "clock_bounds": clock_bounds,
		"item_bounds": Rect2(reserve_bounds.position, item_bounds.end - reserve_bounds.position), "margin": margin,
	}
	_hud.append(fields)
	# Only the coin and lap strip shows on the grid; the rest slides in at GO.
	for widget: RaceHud.HudWidget in [reserve, item, place]:
		widget.reveal = 0.0
	minimap.modulate.a = 0.0


func _skin_hud_widget(widget: RaceHud.HudWidget) -> void:
	widget.font = _display_font
	widget.retro_font = _retro_display_font
	widget.retro = _retro
	if _retro:
		widget.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _hud_widget(widget: RaceHud.HudWidget, bounds: Rect2, player: int, anchor: Vector2, fill_view := false) -> RaceHud.HudWidget:
	_skin_hud_widget(widget)
	widget.position = bounds.position
	widget.size = bounds.size
	_content.add_child(widget)
	_anchor_race(widget, player, anchor, fill_view)
	return widget


## Slide the item slots and place in and fade the map up, once, when the race starts.
func _reveal_hud(fields: Dictionary) -> void:
	if fields.revealed:
		return
	fields.revealed = true
	var tween: Tween = (fields.place as Control).create_tween().set_parallel()
	var delay := 0.0
	for widget: RaceHud.HudWidget in [fields.reserve, fields.item, fields.place]:
		tween.tween_property(widget, "reveal", 1.0, 0.42).set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		delay += 0.06
	tween.tween_property(fields.minimap, "modulate:a", 1.0, 0.3).set_delay(0.12)


## From FINISH! to the results the final place keeps to the bottom-right corner, as in MK8D,
## off the driver whom the finish camera frames in the middle of the view. As the other
## corners clear it grows until its digits stand FINISH_PLACE_HEIGHT of the view, and steps
## toward the corner: its right edge FINISH_PLACE_EDGE px in from the view's edge and its
## baseline FINISH_PLACE_FOOT of the view up from the bottom. It has settled 0.9 s in.
const FINISH_PLACE_DELAY := 0.5
const FINISH_PLACE_TIME := 0.4
const FINISH_PLACE_HEIGHT := 0.2
const FINISH_PLACE_EDGE := 20.0
const FINISH_PLACE_FOOT := 0.06


## After FINISH!, clear the other corners and settle the final place, bigger, in its own.
func _finish_flourish(fields: Dictionary) -> void:
	var place: RaceHud.PlaceBadge = fields.place
	var tween := place.create_tween().set_parallel()
	for widget: RaceHud.HudWidget in [fields.item, fields.reserve, fields.strip]:
		tween.tween_property(widget, "fade", 0.0, 0.3).set_delay(0.5)
	tween.tween_property(fields.minimap, "modulate:a", 0.0, 0.3).set_delay(0.5)
	if place.visible and int(fields.battle_mode) < 0:
		var view: Rect2 = (fields.effects as Control).get_rect()
		# A portrait view sizes the numeral as a landscape view of its width would.
		var height := minf(view.size.y, view.size.x * 9.0 / 16.0)
		# The place sits its margin in from the view's safe corner.
		var corner: Vector2 = place.position + place.size + fields.margin
		place.spotlight_scale = FINISH_PLACE_HEIGHT * height / place.digit_height()
		place.spotlight_offset = place.spotlight_offset_to(
			corner - Vector2(FINISH_PLACE_EDGE, FINISH_PLACE_FOOT * height))
		tween.tween_property(place, "spotlight", 1.0, FINISH_PLACE_TIME).set_delay(FINISH_PLACE_DELAY) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shrink the place numeral back to racing size and bring back the coins, laps and map, so a
## finished player can follow the race.
func _end_finish_flourish(fields: Dictionary, delay: float) -> void:
	var place: RaceHud.PlaceBadge = fields.place
	var tween := place.create_tween().set_parallel()
	tween.tween_property(place, "spotlight", 0.0, 0.4).set_delay(delay) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(fields.strip, "fade", 1.0, 0.3).set_delay(delay + 0.2)
	tween.tween_property(fields.minimap, "modulate:a", 1.0, 0.3).set_delay(delay + 0.2)
	tween.tween_callback(func() -> void: fields.spectating = true).set_delay(delay + 0.4)


func _update_items(fields: Dictionary, item: String, charges: int, use_time: float, reserve_item: String) -> void:
	var held: RaceHud.ItemRing = fields.item
	var next: RaceHud.ItemRing = fields.reserve
	var next_charges := ItemCatalog.get_charges(reserve_item)
	# The next item stepped forward when the second slot empties into the held slot.
	if not next.item.is_empty() and item == next.item and reserve_item != next.item:
		var from := next.get_rect().get_center() - held.get_rect().get_center()
		held.promote(item, charges, use_time, from, next.size.x / maxf(held.size.x, 1.0))
		next.clear_quietly()
		if not reserve_item.is_empty():
			next.set_item(reserve_item, next_charges)
	else:
		held.set_item(item, charges, use_time)
		next.set_item(reserve_item, next_charges)
	_item_tooltip(held)
	_item_tooltip(next)


func _item_tooltip(ring: RaceHud.ItemRing) -> void:
	if String(ring.get_meta(&"tooltip_item", "")) == ring.item:
		return
	ring.set_meta(&"tooltip_item", ring.item)
	var role := ItemCatalog.get_role(ring.item)
	ring.tooltip_text = "" if role == ItemCatalog.Role.NONE else (
		ItemCatalog.get_display_name(ring.item) + "\n" + ItemCatalog.get_description(ring.item))
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE if ring.tooltip_text.is_empty() else Control.MOUSE_FILTER_PASS


func set_course(route: Variant) -> void:
	_race_route = _map_points(route)
	for minimap in _minimaps:
		minimap.set_route(_race_route)


func set_positions(positions: Variant, items := PackedVector4Array(), kart_items := PackedInt32Array(),
		blasts := PackedVector4Array()) -> void:
	var points := _map_points(positions)
	for minimap in _minimaps:
		minimap.karts = points
		minimap.items = items
		minimap.kart_items = kart_items
		minimap.blasts = blasts
		minimap.queue_redraw()


func _map_points(samples: Variant) -> PackedVector2Array:
	var points := PackedVector2Array()
	for sample in samples:
		if sample is Vector3:
			points.append(Vector2(sample.x, sample.z))
		elif sample is Vector2:
			points.append(sample)
		elif sample is Array and sample.size() >= 2:
			points.append(Vector2(sample[0], sample[1]))
	return points


func set_item_control(player: int, value: String) -> void:
	if player >= 0 and player < _hud.size():
		_hud[player].item.control = value


func show_shell_warning(player: int, kind: int) -> void:
	if player < 0 or player >= _hud.size():
		return
	_hud[player].shell_alert.set_kind(kind)
	var minimap := _minimaps[player]
	if minimap.warned != (kind >= 0):
		minimap.warned = kind >= 0
		minimap.queue_redraw()


## Item effects read from the kart itself and the item ring, so only the chalk cloud and
## the trailing glow reach the HUD.
func show_item_status(player: int, _guard: float, obscured: float, _stagger: float,
		_timers := Vector4.ZERO, _pace := 1.0, _lightning := 0.0, trailing := false) -> void:
	if player < 0 or player >= _hud.size():
		return
	var fields := _hud[player]
	var ring: RaceHud.ItemRing = fields.item
	if ring.trailing != trailing:
		ring.trailing = trailing
	fields.effects.show_obscured(obscured)


func show_boost_lane(player: int, cue: Vector2i) -> void:
	if player >= 0 and player < _hud.size():
		# Lane 1 lies along the kart's positive lateral axis (left in the chase view).
		_hud[player].lane_panel.set_cue(cue.x, cue.y)


## A lightning strike on this player's kart flashes their view for a moment.
func flash_lightning(player: int) -> void:
	if player >= 0 and player < _hud.size():
		(_hud[player].effects as RaceEffects).flash()


func show_battle_stats(player: int, mode: int, points: int, shields: int, remaining: float, rank: int) -> void:
	if player < 0 or player >= _hud.size():
		return
	var fields := _hud[player]
	fields.strip.set_battle(points, shields if mode == 0 else 0)
	fields.place.set_place(rank)
	var clock: RaceHud.RaceClock = fields.time
	var seconds := ceili(maxf(remaining, 0.0))
	clock.set_text("%d:%02d" % [seconds / 60, seconds % 60])
	clock.warning = seconds <= 10


## Race time as m:ss.mmm, the one format the HUD and results share.
static func format_race_time(seconds: float) -> String:
	var millis := roundi(maxf(seconds, 0.0) * 1000.0)
	return "%d:%02d.%03d" % [millis / 60000, (millis / 1000) % 60, millis % 1000]


func update_hud(player: int, lap: int, _speed: float, place: int, item: String, elapsed: float,
		_boost_time: float = 0.0, _drifting := false, _drift_charge := 0.0, reserve_item := "", charges := 0, coins := 0,
		_draft_charge := 0.0, item_use_time := 0.0) -> void:
	if player < 0 or player >= _hud.size():
		return
	var fields := _hud[player]
	if not fields.revealed and elapsed > 0.0:
		_reveal_hud(fields)
	# A finished player's numbers hold still for the finish, unless they go on to follow another driver.
	var live: bool = not fields.finished or fields.spectating
	if int(fields.battle_mode) < 0 and live:
		fields.place.set_place(place)
		fields.strip.set_lap(clampi(lap, 1, Kart.RACE_LAPS), Kart.RACE_LAPS)
		fields.strip.set_coins(coins)
	if fields.time_trial:
		fields.time.set_text(format_race_time(elapsed))
	_update_items(fields, item, charges, item_use_time, reserve_item)


## The race opens on its first countdown digit. The page curtain is still fading in the race
## when the "3" arrives, so it goes at once: the digit pops over an open course in step with
## the gantry lights and the countdown beep, which all follow `countdown`.
func _open_curtain() -> void:
	if is_instance_valid(_curtain):
		_curtain.hide()
		_curtain.queue_free()
	_curtain = null


## Per-player announcements. The race shows most events through the HUD itself, so only these
## kinds have a banner: the countdown, GO!, FINAL LAP, FINISH!, a new Time Trial record
## after FINISH!, the host pause and short notes.
func announce(screen: int, kind: int, value := "") -> void:
	if screen < 0 or screen >= _hud.size():
		return
	var fields := _hud[screen]
	var message: RaceHud.RaceBanner = fields.banner
	match kind:
		Announcement.NONE:
			message.clear_banner()
		Announcement.COUNT:
			message.show_banner(kind, value)
			_open_curtain()
		Announcement.GO:
			message.show_banner(kind, "GO!" if value.is_empty() else value)
			_reveal_hud(fields)
		Announcement.FINAL_LAP:
			message.show_banner(kind, "FINAL LAP")
			fields.strip.pulse_lap()
			fields.effects.announce_final_lap()
		Announcement.FINISH:
			if fields.finished:
				return
			fields.finished = true
			message.show_banner(kind, "FINISH!")
			fields.lane_panel.set_cue(-1, 0)
			# The confetti fountains start as FINISH! lands.
			fields.effects.celebrate(RaceHud.RaceBanner.FINISH_IN)
			_finish_flourish(fields)
		Announcement.RECORD:
			# Shows as FINISH! clears, which it waits for when it arrives first.
			message.show_banner(kind, "New Record" if value.is_empty() else value)
		_:
			message.show_banner(kind, value)


## Older notice strings map onto announcement kinds. Lap changes already pulse the lap
## counter, and launch, item and trick events have their own sounds and effects.
func notice(screen_index: int, value: String) -> void:
	if screen_index < 0 or screen_index >= _hud.size():
		return
	match value:
		"":
			announce(screen_index, Announcement.NONE)
		"FINAL LAP":
			announce(screen_index, Announcement.FINAL_LAP)
		"FINISHED":
			announce(screen_index, Announcement.FINISH)
		"HOST PAUSED":
			announce(screen_index, Announcement.PAUSED, value)
		_:
			if not value.begins_with("LAP "):
				announce(screen_index, Announcement.NOTE, value)


## Announce to every view: the countdown digits, GO!, the host pause, or "" to clear.
## Repeats are ignored, since a LAN guest restates the banner with every host snapshot.
func banner(value: String) -> void:
	for screen in _hud.size():
		if _hud[screen].banner_value == value:
			continue
		_hud[screen].banner_value = value
		match value:
			"":
				announce(screen, Announcement.NONE)
			"GO!":
				announce(screen, Announcement.GO, value)
			"HOST PAUSED":
				announce(screen, Announcement.PAUSED, value)
			_:
				announce(screen, Announcement.COUNT if value.is_valid_int() else Announcement.NOTE, value)


func _layout_fps_counter(safe: Rect2) -> void:
	var safe_top_right := (Vector2(safe.end.x, safe.position.y) - _screen.position) / _screen.scale
	var corner := safe_top_right + Vector2(-8, 2)
	if _page == "race" and not _hud.is_empty():
		# Sit under the race clock when the mode shows one.
		var clock: Control = _hud[0].time
		if clock.visible:
			corner = Vector2(clock.position.x + clock.size.x - 4.0, clock.position.y + clock.size.y)
	_fps_counter.position = corner - Vector2(_fps_counter.size.x, 0)


func _process(delta: float) -> void:
	_fps_refresh -= delta
	if _fps_refresh <= 0.0:
		_fps_counter.text = "%d FPS" % Engine.get_frames_per_second()
		_fps_refresh = 0.25
		_layout_fps_counter(_safe_viewport())


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F3 and event.pressed and not event.echo:
		_fps_counter.visible = not _fps_counter.visible
		set_process(_fps_counter.visible)
		if _fps_counter.visible:
			_fps_refresh = 0.0
			_process(0.0)
		get_viewport().set_input_as_handled()
		return
	var controller_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed
	if not (event.is_action_pressed("ui_cancel") or controller_back):
		return
	if _cancel_dialog.is_valid():
		get_viewport().set_input_as_handled()
		_cancel_dialog.call()
	elif _page == "menu" and not is_instance_valid(_overlay) and _menu_can_go_back():
		# Escape or B steps back one menu page.
		get_viewport().set_input_as_handled()
		_menu_back()


## Opens a dialog over the current page. A framed dialog is a glass sheet at bounds, in 1280x720
## units, over a dark scrim, and its title shows in the guide bar. view is the part of the screen the
## sheet centres in, as fractions of the visible area, so a split-screen pause stays in its player's
## half. An unframed modal is a full page of its own: it covers the page with the menu backdrop and
## draws its own panels.
func _modal(title: String, cancel := Callable(), bounds := Rect2(384, 156, 512, 408), framed := true,
		view := Rect2(0.0, 0.0, 1.0, 1.0)) -> void:
	# A dialog that replaces another, such as the pause coming back from Graphics, shows at once.
	var replacing := is_instance_valid(_overlay) or is_instance_valid(_overlay_ghost)
	hide_pause(false)
	_free_overlay_ghost()
	_cancel_dialog = cancel
	_overlay_title = title
	_previous_focus = get_viewport().gui_get_focus_owner()
	_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_overlay = Control.new()
	_overlay.size = SIZE
	_overlay.set_meta("kit_cursor", true)
	_modal_bounds = bounds
	_modal_framed = framed
	_modal_view = view
	_screen.add_child(_overlay)
	if is_instance_valid(_menu_bar):
		# Clicks are picked in tree order, not by z_index. The dialog goes above the page and the guide bar
		# moves above the dialog, so the bar's Back and OK plates stay clickable over the dialog's shade.
		_screen.move_child(_menu_bar, -1)
	if not framed or _page == "menu":
		# Menu dialogs hide the page under the menu backdrop; a race or its results show through the scrim.
		var page := MenuKit.Backdrop.new()
		page.name = "Shade"
		page.use_retro(_retro_backdrop if _retro else null)
		# A dialog over course select shares its purple; racer setup, the one full page, keeps the
		# garage's blue wherever it opens from.
		page.set_purple(framed and _menu_page == "course", false)
		page.mouse_filter = Control.MOUSE_FILTER_STOP
		_overlay.add_child(page)
	if not framed:
		_resize()
		return
	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = Color(0.0, 0.0, 0.0, 0.45)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(scrim)
	var sheet := Panel.new()
	sheet.name = "Sheet"
	sheet.position = bounds.position
	sheet.size = bounds.size
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_install_style(sheet, "panel", MenuKit.Styles.glass())
	_overlay.add_child(sheet)
	_resize()
	if not replacing:
		_overlay.modulate.a = 0.0
		_overlay.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(_overlay, "modulate:a", 1.0,
			DIALOG_FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A row tile on the open dialog's sheet. Tiles that close or leave a screen pass back, so they play
## the back sound.
func _dialog_tile(id: String, caption: String, bounds: Rect2, action: Callable, pixels := 22,
		back := false) -> MenuKit.Tile:
	var tile := MenuKit.Tile.new().setup(caption, MenuKit.Tile.Look.ROW)
	tile.name = id
	tile.position = bounds.position
	tile.size = bounds.size
	tile.label_pixels = pixels
	tile.set_retro(_retro)
	if back:
		tile.set_meta(MenuKit.BACK_SOUND, true)
	tile.pressed.connect(action)
	_overlay.add_child(tile)
	return tile


## White text on the open dialog's sheet, outlined in ink so it reads over any glass.
func _sheet_text(value: String, bounds: Rect2, pixels: int, color := Color.WHITE, weight := 800) -> Label:
	var label := _text(_overlay, value, bounds, pixels, color, MenuKit.Pen.font(weight))
	label.add_theme_color_override("font_outline_color", MenuKit.INK)
	label.add_theme_constant_override("outline_size", 6)
	return label


## Pauses the race with a sheet of choices. player is the one who paused: a split-screen pause
## keeps to their view. The guide bar carries no title, as in MK8D, except online, where it reads
## "Online Race" because the race goes on behind the sheet.
func show_pause(focus_name := "", player := 0) -> void:
	if _page != "race" or is_instance_valid(_overlay):
		return
	var online := _local_index >= 0
	var split := _race_players > 1
	_pause_player = clampi(player, 0, _race_players - 1) if split else 0
	var width := 360.0 if split else 400.0
	# The split sheet fits at full size in its player's half of a 720-line screen, above its guide bar.
	var row := 42.0 if split else 52.0
	var gap := 6.0 if split else 12.0
	var pad := 20.0 if split else 28.0
	var pixels := 21 if split else 24
	var entries := [["PauseContinue", "Continue", _resume]]
	if not online:
		entries.append(["PauseRestart", "Restart", _restart])
	entries.append(["PauseGraphics", "Graphics", _show_graphics.bind(true)])
	entries.append(["PauseHandling", "Handling", _show_handling.bind(true)])
	if _touch_menu:
		entries.append(["PauseControls", "Controls", _show_touch_settings.bind(true)])
	entries.append(["PauseQuit", "Leave Race" if online else "Quit", _menu])
	var height := pad * 2.0 + entries.size() * row + (entries.size() - 1) * gap
	var sheet := Rect2(((SIZE - Vector2(width, height)) * 0.5).round(), Vector2(width, height))
	# Split screen pauses in the view of the player who paused, guide bar and scrim with it, and
	# leaves the other view of the race clear, its HUD still in sight.
	var view := _player_view(_pause_player)
	_modal("Online Race" if online else "", _resume, sheet, true, view)
	var rows := []
	for index in entries.size():
		var entry: Array = entries[index]
		var bounds := Rect2(sheet.position + Vector2(pad, pad + index * (row + gap)), Vector2(width - pad * 2.0, row))
		rows.append([_dialog_tile(entry[0], entry[1], bounds, entry[2], pixels, entry[0] == "PauseQuit")])
	_link_tiles(rows)
	var focus_target := _overlay.get_node_or_null(focus_name) as Control if not focus_name.is_empty() else null
	if not _can_focus(focus_target):
		focus_target = rows[0][0]
	focus_target.grab_focus()


func set_handling(value: Vector3) -> void:
	_handling = value
	for i in _handling_readouts.size():
		if is_instance_valid(_handling_readouts[i]):
			_handling_readouts[i].text = "%d%%" % roundi(value[i] * 100.0)


func _show_handling(from_pause: bool) -> void:
	_handling_returns_to_pause = from_pause
	var sheet := Rect2(280, 174, 720, 372)
	_modal("Handling", _close_handling, sheet)
	_handling_readouts.clear()
	var at := sheet.position
	var rows := []
	for i in HANDLING_LABELS.size():
		var y := 32.0 + i * 84.0
		_sheet_text(HANDLING_LABELS[i], Rect2(at + Vector2(36, y), Vector2(396, 28)), 21)
		_sheet_text(HANDLING_NOTES[i], Rect2(at + Vector2(36, y + 29), Vector2(396, 24)), 18, DIALOG_NOTE, 700)
		var decrease := _dialog_tile("Decrease%d" % i, "−", Rect2(at + Vector2(440, y + 4), Vector2(64, 48)),
			_adjust_handling.bind(i, -0.1), 28)
		var readout := _sheet_text("", Rect2(at + Vector2(512, y + 4), Vector2(100, 48)), 24, MenuKit.YELLOW, 900)
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_handling_readouts.append(readout)
		var increase := _dialog_tile("Increase%d" % i, "+", Rect2(at + Vector2(620, y + 4), Vector2(64, 48)),
			_adjust_handling.bind(i, 0.1), 28)
		rows.append([decrease, increase])
	rows.append([_dialog_tile("HandlingDefaults", "Defaults", Rect2(at + Vector2(36, 292), Vector2(240, 48)),
		handling_requested.emit.bind(Vector3.ONE))])
	_link_tiles(rows)
	set_handling(_handling)
	(rows[0][0] as Control).grab_focus()


func _adjust_handling(axis: int, amount: float) -> void:
	var adjusted := _handling
	adjusted[axis] = clampf(snappedf(adjusted[axis] + amount, 0.1), Kart.MIN_HANDLING_SCALE, Kart.MAX_HANDLING_SCALE)
	handling_requested.emit(adjusted)


func _close_handling() -> void:
	hide_pause()
	if _handling_returns_to_pause:
		show_pause("PauseHandling", _pause_player)


func set_touch_settings(settings: Dictionary, tilt_available: bool, show_menu_entry: bool) -> void:
	_touch_settings = settings.duplicate()
	_tilt_available = tilt_available
	if show_menu_entry == _touch_menu:
		return
	_touch_menu = show_menu_entry
	if _page == "menu" and not is_instance_valid(_overlay):
		var focused := get_viewport().gui_get_focus_owner()
		_render_menu(str(focused.name) if focused else "")


## Touch steering settings: Tilt or the touch stick, tilt sensitivity and dead zone, and centering.
func _show_touch_settings(from_pause: bool, focus_name := "") -> void:
	_touch_returns_to_pause = from_pause
	var sheet := Rect2(280, 120, 720, 480)
	var at := sheet.position
	_modal("Controls", _close_touch_settings, sheet)
	var tilt: bool = _touch_settings.get("steering", "tilt") == "tilt" and _tilt_available
	_sheet_text("Steering", Rect2(at + Vector2(36, 32), Vector2(300, 28)), 21)
	_sheet_text("Tilt like a wheel, or drag on the left", Rect2(at + Vector2(36, 61), Vector2(300, 24)), 18,
		DIALOG_NOTE, 700)
	var stick := _dialog_tile("TouchStick", "Touch stick", Rect2(at + Vector2(344, 36), Vector2(166, 48)),
		_set_touch_setting.bind("steering", "stick", "TouchStick"), 20)
	stick.marked = not tilt
	var tilt_button := _dialog_tile("TouchTilt", "Tilt" if _tilt_available else "Tilt (no sensor)",
		Rect2(at + Vector2(518, 36), Vector2(166, 48)), _set_touch_setting.bind("steering", "tilt", "TouchTilt"), 20)
	tilt_button.marked = tilt
	tilt_button.disabled = not _tilt_available
	var rows := [[stick, tilt_button]]
	var settings := [
		["Tilt sensitivity", "How far to tilt for full lock", "tilt_sensitivity", 0.25],
		["Tilt dead zone", "Small tilts inside this range drive straight", "tilt_dead_zone", 0.02],
	]
	for index in settings.size():
		var setting: Array = settings[index]
		var y := 116.0 + index * 84.0
		var key: String = setting[2]
		var value: float = _touch_settings.get(key, 0.0)
		_sheet_text(setting[0], Rect2(at + Vector2(36, y), Vector2(396, 28)), 21)
		_sheet_text(setting[1], Rect2(at + Vector2(36, y + 29), Vector2(396, 24)), 18, DIALOG_NOTE, 700)
		var lower := _dialog_tile("Lower" + key, "−", Rect2(at + Vector2(440, y + 4), Vector2(64, 48)),
			_set_touch_setting.bind(key, snappedf(value - setting[3], 0.01), "Lower" + key), 28)
		var readout := _sheet_text("%d%%" % roundi(value * 100.0), Rect2(at + Vector2(512, y + 4), Vector2(100, 48)), 24,
			MenuKit.YELLOW, 900)
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var higher := _dialog_tile("Raise" + key, "+", Rect2(at + Vector2(620, y + 4), Vector2(64, 48)),
			_set_touch_setting.bind(key, snappedf(value + setting[3], 0.01), "Raise" + key), 28)
		lower.disabled = not _tilt_available
		higher.disabled = not _tilt_available
		rows.append([lower, higher])
	var center := _dialog_tile("CenterTilt", "Center Tilt", Rect2(at + Vector2(36, 292), Vector2(240, 48)), _center_tilt, 20)
	center.disabled = not _tilt_available
	var status := _touch_status if not _touch_status.is_empty() else "Hold the phone at your straight-ahead angle"
	_sheet_text(status, Rect2(at + Vector2(292, 292), Vector2(392, 48)), 18,
		MenuKit.YELLOW if not _touch_status.is_empty() else DIALOG_NOTE, 700)
	rows.append([center])
	var back := _dialog_tile("TouchBack", "Back", Rect2(at + Vector2(444, 400), Vector2(240, 48)),
		_close_touch_settings, 20, true)
	rows.append([back])
	_link_tiles(rows)
	var focus_target := _overlay.get_node_or_null(focus_name) as Button if not focus_name.is_empty() else null
	if focus_target == null or focus_target.disabled:
		focus_target = back if not _tilt_available else (tilt_button if tilt else stick)
	focus_target.grab_focus()


func _set_touch_setting(key: String, value: Variant, focus_name: String) -> void:
	_touch_status = ""
	touch_settings_requested.emit({key: value})
	_show_touch_settings(_touch_returns_to_pause, focus_name)


func _center_tilt() -> void:
	tilt_center_requested.emit()


func show_tilt_centered(centered: bool) -> void:
	_touch_status = "Centered. This angle now drives straight." if centered else "No tilt reading yet. Try again."
	if is_instance_valid(_overlay) and _overlay.get_node_or_null("CenterTilt"):
		_show_touch_settings(_touch_returns_to_pause, "CenterTilt")


func _close_touch_settings() -> void:
	_touch_status = ""
	hide_pause()
	if _touch_returns_to_pause:
		show_pause("PauseControls", _pause_player)


func set_graphics_quality(value: int, features: Dictionary, supported: Dictionary, custom: bool) -> void:
	_graphics_quality = value
	_graphics_features = features
	_graphics_supported = supported
	_graphics_custom = custom
	var retro := value == GraphicsQuality.RETRO
	if _retro != retro:
		_retro = retro
		_screen.theme = _retro_theme if retro else _theme
		_use_skin(_screen)
		_apply_menu_skin()


func _show_graphics(from_pause: bool, focus_key := "") -> void:
	_graphics_returns_to_pause = from_pause
	var pixelated := _graphics_quality == GraphicsQuality.KYLE
	var extent := Vector2(948, 256 if pixelated else 564)
	var sheet := Rect2(((SIZE - extent) * 0.5).round(), extent)
	var at := sheet.position
	_modal("Graphics", _close_graphics, sheet)
	# The presets fill two rows of three; the selected one carries a check.
	var presets := []
	var focus_target: Control
	for quality: int in [GraphicsQuality.KYLE, GraphicsQuality.PERFORMANCE, GraphicsQuality.BALANCED,
			GraphicsQuality.HIGH, GraphicsQuality.ULTRA, GraphicsQuality.RETRO]:
		var index := presets.size()
		var selected := quality == _graphics_quality
		var preset := _dialog_tile("Graphics%d" % quality, GRAPHICS_NAMES[quality],
			Rect2(at + Vector2(30 + index % 3 * 300, 30 + index / 3 * 56), Vector2(288, 44)),
			_choose_graphics.bind(quality), 20)
		preset.marked = selected
		preset.tooltip_text = GRAPHICS_DESCRIPTIONS[quality]
		if selected:
			if _graphics_custom:
				preset.tooltip_text += "\n" + GRAPHICS_CUSTOM_NOTE
			focus_target = preset
		presets.append(preset)
	var rows := [presets.slice(0, 3), presets.slice(3)]
	if pixelated:
		_sheet_text(GRAPHICS_DESCRIPTIONS[GraphicsQuality.KYLE], Rect2(at + Vector2(30, 154), Vector2(888, 34)), 24)
		_sheet_text("Simplified lighting and skies reduce the load on integrated graphics.",
			Rect2(at + Vector2(30, 196), Vector2(888, 28)), 18, DIALOG_NOTE, 700)
	else:
		# The features fill two columns of nine, each showing On, Off or Unavailable.
		var toggles := []
		for index in GRAPHICS_FEATURES.size():
			var feature: Array = GRAPHICS_FEATURES[index]
			var key: String = feature[0]
			var supported: bool = _graphics_supported.get(key, false)
			var enabled: bool = _graphics_features.get(key, false)
			var toggle := _dialog_tile("Feature_" + key, feature[1],
				Rect2(at + Vector2(30 + index / 9 * 450, 150 + index % 9 * 38), Vector2(438, 34)),
				_choose_graphics_feature.bind(key, not enabled), 18)
			toggle.detail = ("On" if enabled else "Off") if supported else "Unavailable"
			toggle.detail_color = (Color("#127a2c") if enabled else Color("#4b5563")) if supported else MenuKit.INK
			toggle.disabled = not supported
			toggle.tooltip_text = feature[2] if supported else "%s. Not available on this computer." % feature[2]
			if focus_key == key and supported:
				focus_target = toggle
			toggles.append(toggle)
		for index in 9:
			var row := [toggles[index]]
			if index + 9 < toggles.size():
				row.append(toggles[index + 9])
			rows.append(row)
		var details: String = GRAPHICS_DESCRIPTIONS[_graphics_quality]
		if _retro:
			if _graphics_supported.get("ray_traced_contacts", false):
				details = "Pixel art and chiptune music, with sharp contact shadows under the karts."
			elif not _graphics_supported.get("global_illumination", false):
				details = "Pixel art and chiptune music. Bounced light is not available on this computer."
		if _graphics_custom:
			details = GRAPHICS_CUSTOM_NOTE
		_sheet_text(details, Rect2(at + Vector2(30, 500), Vector2(888, 36)), 18, DIALOG_NOTE, 700)
	_link_tiles(rows)
	if not _can_focus(focus_target):
		focus_target = presets[0]
	focus_target.grab_focus()


func _choose_graphics(value: int) -> void:
	graphics_quality_requested.emit(value)
	_show_graphics(_graphics_returns_to_pause)


func _choose_graphics_feature(key: String, enabled: bool) -> void:
	graphics_feature_requested.emit(key, enabled)
	_show_graphics(_graphics_returns_to_pause, key)


func _close_graphics() -> void:
	hide_pause()
	if _graphics_returns_to_pause:
		show_pause("PauseGraphics", _pause_player)


## Closes the open dialog and gives the page below its input back. A glass sheet fades out over it.
func hide_pause(refresh_layout := true) -> void:
	_cancel_dialog = Callable()
	if not is_instance_valid(_overlay):
		return
	var closing := _overlay
	_overlay = null
	var focused := get_viewport().gui_get_focus_owner()
	if focused and closing.is_ancestor_of(focused):
		focused.release_focus()
	if refresh_layout and _modal_framed:
		_free_overlay_ghost()
		_overlay_ghost = closing
		closing.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		closing.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		var fade := closing.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		fade.tween_property(closing, "modulate:a", 0.0, DIALOG_FADE_OUT).set_trans(Tween.TRANS_CUBIC) \
			.set_ease(Tween.EASE_IN)
		fade.tween_callback(closing.queue_free)
	else:
		closing.hide()
		closing.queue_free()
	_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	if is_instance_valid(_previous_focus):
		_previous_focus.grab_focus()
	_previous_focus = null
	if refresh_layout:
		_resize()


## Frees a closed dialog that is still fading out.
func _free_overlay_ghost() -> void:
	if is_instance_valid(_overlay_ghost):
		_overlay_ghost.hide()
		_overlay_ghost.queue_free()
	_overlay_ghost = null


func _resume() -> void:
	resume_requested.emit()


func _restart() -> void:
	restart_requested.emit()


func _menu() -> void:
	menu_requested.emit()


## Shown instead of a time for a driver who has not covered enough of the course to project
## one: nothing, so the row names the driver without a line of dashes.
const NO_TIME := ""
const ResultsBoard := preload("res://ui/results_board.gd")
const DriverPortraits := preload("res://ui/driver_portraits.gd")
## The results rows fill a column on the right of the 1280x720 frame; the local
## places show large on the left, over the race that keeps running behind.
const RESULTS_COLUMN := Vector2(700, 528)
## The rank numerals stand just left of the rows; the board starts here.
const RESULTS_NUMERAL_X := RESULTS_COLUMN.x - 70.0
## Twelve 34 px plates with 4 px gaps fit without scrolling.
const RESULTS_ROW_TOP := 112.0
const RESULTS_ROW_SPACE := 456.0
const RESULTS_ROW_STEP := 38.0
const RESULTS_ROW_HEIGHT := 34.0
## How far rows slide in from the right, and the delay between one row and the next.
const RESULTS_SLIDE := 60.0
const RESULTS_STAGGER := 0.04
## The guide bar shows, and starts taking presses, once the board has played in: it starts
## fading in at 0.55 s and is fully shown by 0.8 s.
const RESULTS_ACTIONS_DELAY := 0.55
const RESULTS_ACTIONS_FADE := 0.25
## A Time Trial lap's gap to the best run reads in the HUD split's green ahead and red behind.
const RESULTS_AHEAD := RaceHud.AHEAD
const RESULTS_BEHIND := RaceHud.BEHIND
## The opacity of a time that is not final yet: the projected time of a driver still on course.
const RESULTS_MUTED_ALPHA := 0.7
## The header plate, and the box its title letters in. MK8D never cuts a course name short,
## so a title too long for the box shrinks a pixel at a time from 30 px, to 24 px at least,
## and a name too long even then widens the plate and box to the left, by up to 172 px,
## which keeps them clear of the places and trophy on the left of the page.
const RESULTS_HEADER := Rect2(652, 40, 576, 56)
const RESULTS_TITLE_BOX := Rect2(684, 40, 500, 56)
const RESULTS_TITLE_PIXELS := 30
const RESULTS_TITLE_FLOOR := 24
const RESULTS_TITLE_WIDEN := 172.0
## A Time Trial record's tag pops in beside the finish time this long after the results open.
const TRIAL_RECORD_DELAY := 0.75
## Whether two local players share the board, so their rows carry P1 and P2 chips.
var _results_split := false
## The menu kit's guide bar along the bottom of the results.
var _results_bar: MenuKit.BottomBar


## Race results. Each row is a dictionary with any of: place, name, value, player,
## tint, local, muted, tag, detail, tone and screen. "NAME     VALUE" strings still work.
func show_results(rows: Array) -> void:
	_show_results(rows, "%dcc" % _race_cc, _results_course_name(), "Race Again")

## A Time Trial gap to the best run, signed as MK8D shows it: seconds under a minute, "−0.392"
## ahead of it or "+1.204" behind, and a race time from a minute up, "+1:02.345".
static func format_trial_delta(delta: float) -> String:
	if is_trial_even(delta):
		return "±0.000"
	var mark := "−" if delta < 0.0 else "+"
	var millis := roundi(absf(delta) * 1000.0)
	if millis < 60000:
		return mark + "%d.%03d" % [floori(millis / 1000.0), millis % 1000]
	return mark + format_race_time(absf(delta))


## Whether a Time Trial gap rounds to no gap at all at the race clock's precision.
static func is_trial_even(delta: float) -> bool:
	return roundi(absf(delta) * 1000.0) == 0


func show_trial_split(delta: float) -> void:
	if _hud.is_empty() or not is_finite(delta):
		return
	_hud[0].time.show_split(format_trial_delta(delta), delta < 0.0 or is_trial_even(delta))


## Time Trial results. The board lists the laps, rows with any of name, value, detail and
## tone; the finish time shows once, large on the left, with the best to beat under it or,
## for a new best, a gold RECORD tag beside it.
func show_trial_results(laps: Array, time: String, best := "", record := false) -> void:
	_show_results(laps, "Time Trial", _results_course_name(), "Race Again",
		{"value": time, "best": best, "record": record})


func show_battle_results(rows: Array, title: String) -> void:
	_show_results(rows, title, BattleArena.TITLE, "Restart")

func show_grand_prix_clock(player: int, remaining: int) -> void:
	if player < 0 or player >= _hud.size():
		return
	var clock: RaceHud.RaceClock = _hud[player].time
	if not clock.visible:
		clock.set_plate(true)
		clock.show()
	clock.set_text("%d:%02d" % [remaining / 60, remaining % 60])
	clock.warning = remaining <= 10


## Shows the guide bar a finished Grand Prix driver watches the rest of the round over:
## the keys that switch drivers and the driver being followed on the left, and the key
## that moves on (advance_label, such as "Next Race") on the right. A LAN guest passes an
## empty label, since the host moves the round on. Called every frame while spectating.
func show_grand_prix_spectator(screen: int, driver_name: String, advance_label: String,
		cycle_keys: PackedStringArray, advance_key: Key, use_pad: bool, target: int) -> void:
	if screen < 0 or screen >= _hud.size():
		return
	var fields := _hud[screen]
	if not fields.has("spectator"):
		if not fields.finished:
			# The finish never showed here (a late LAN snapshot), so go straight to following the race.
			fields.finished = true
			fields.lane_panel.set_cue(-1, 0)
			for widget: RaceHud.HudWidget in [fields.item, fields.reserve]:
				widget.fade = 0.0
		notice(screen, "")
		fields.effects.show_obscured(0.0)
		fields.spectator = _build_spectator_bar(screen, fields)
		# The finish has already played out on track by the time the camera moves on.
		_end_finish_flourish(fields, 0.0)
	var bar: MenuKit.BottomBar = fields.spectator.bar
	bar.extra_label = advance_label
	# The key and button setters always redraw, so only set them on a change.
	if bar.extra_key != advance_key:
		bar.extra_key = advance_key
	if bar.uses_pad != use_pad:
		bar.uses_pad = use_pad
		bar.queue_redraw()
	(fields.spectator.cue as ResultsBoard.SpectatorCue).configure(driver_name, cycle_keys, use_pad,
		_spectated_driver(fields.spectator.cue, driver_name))
	if _minimaps[screen].local_index != target:
		_minimaps[screen].local_index = target
		_minimaps[screen].queue_redraw()


## The menu kit's guide bar along the bottom of a spectating driver's view, with the
## spectator cue on its left. main.gd reads the driver's keys and buttons, so the bar only
## shows them; clicks on its keys and its advance action still work.
func _build_spectator_bar(screen: int, fields: Dictionary) -> Dictionary:
	var bar := MenuKit.BottomBar.new()
	# One per view, so split screen's second bar keeps a name of its own.
	bar.name = "SpectatorBar%d" % (screen + 1)
	bar.back_enabled = false
	bar.accept_enabled = false
	bar.extra_button = JOY_BUTTON_A
	bar.set_retro(_retro)
	# Drawn in page order, under the pause menu and anything else opened over the race.
	bar.z_index = 0
	bar.extra_pressed.connect(championship_advance_requested.emit)
	var cue := ResultsBoard.SpectatorCue.new()
	cue.name = "Cue"
	_skin_hud_widget(cue)
	cue.cycle_requested.connect(func(direction: int) -> void: spectator_cycle_requested.emit(screen, direction))
	bar.add_child(cue)
	_content.add_child(bar)
	# The bar would otherwise switch its glyphs on any device; this view shows its own driver's.
	bar.set_process_input(false)
	_anchor_race(bar, screen, Vector2.ZERO)
	_layout_race(_safe_viewport())
	_lift_for_spectator_bar(fields, bar)
	bar.modulate.a = 0.0
	bar.create_tween().tween_property(bar, "modulate:a", 1.0, 0.3)
	return {"bar": bar, "cue": cue}


## The driver id behind a spectator label such as "Rowan" or "P2 · Juniper", or -1 for a
## name outside the roster. The cue already knows the driver while the label stays the same.
func _spectated_driver(cue: ResultsBoard.SpectatorCue, label: String) -> int:
	if label == cue.text:
		return cue.portrait.driver
	return DriverPortraits.driver_named(label.get_slice(" · ", label.get_slice_count(" · ") - 1))


## Pins a spectating driver's guide bar to the bottom of their view, inside the safe area.
func _fit_spectator_bar(bar: MenuKit.BottomBar, area: Rect2, safe: Rect2) -> void:
	bar.fit(area, safe)
	var cue := bar.get_node_or_null("Cue") as ResultsBoard.SpectatorCue
	if cue:
		cue.fit_to(bar.inset_left)


## Raises the coins and laps and the place above a spectating driver's guide bar, and the
## map with them as far as the clock allows, so nothing sits under the bar.
func _lift_for_spectator_bar(fields: Dictionary, bar: Control) -> void:
	var gap := 6.0 if fields.split else 8.0
	var strip: Control = fields.strip
	var lift := strip.get_rect().end.y - (bar.position.y - gap)
	if lift <= 0.0:
		return
	var shift := Vector2(0.0, -lift)
	var place: RaceHud.PlaceBadge = fields.place
	_shift_race_anchor(strip, shift)
	_shift_race_anchor(place, shift)
	# Keep any finish pose still showing where it is on the view.
	place.spotlight_offset -= shift
	var minimap: Control = fields.minimap
	var clock: Control = fields.time
	var ceiling := clock.get_rect().end.y if clock.visible else clock.position.y
	_shift_race_anchor(minimap, Vector2(0.0, -clampf(minimap.position.y - ceiling - gap, 0.0, lift)))


## Moves a laid-out race HUD node and its anchor together, so later layouts keep the move.
func _shift_race_anchor(node: Control, delta: Vector2) -> void:
	for entry in _race_anchors:
		if entry.node == node:
			entry.position += delta
	node.position += delta


## When the standings slide from this race's finishing order into the new totals.
const STANDINGS_RESORT := 2.4
## How long the race times take to fade as the re-sort starts, leaving points alone.
const STANDINGS_TIME_FADE := 0.2


func show_championship_results(entries: Array[Dictionary], round_number: int, round_count: int,
		next_course: String, tie_note: String, cup_title := "") -> void:
	var final := next_course.is_empty()
	_results_split = entries.filter(func(entry: Dictionary) -> bool: return entry.get("local", false)).size() > 1
	var handoff := _open_results_page()
	var tag := "Final Standings" if final else "Race %d of %d" % [round_number, round_count]
	_results_header(ResultsBoard.HeaderPlate.Kind.CUP, tag, cup_title if not cup_title.is_empty() else "Grand Prix")
	var count := entries.size()
	var step := _results_step(count)
	var height := _results_row_height(step)
	# The board opens in this race's finishing order with the totals from before it,
	# adds each driver's points, counts the totals up and then slides the field into
	# the new standings.
	var opening: Array = range(count)
	opening.sort_custom(func(a: int, b: int) -> bool:
		var first := int(entries[a].get("round_place", a + 1))
		var second := int(entries[b].get("round_place", b + 1))
		return first < second if first != second else a < b)
	var start_slot := PackedInt32Array()
	start_slot.resize(count)
	for slot in count:
		start_slot[opening[slot]] = slot
	for slot in count:
		var numeral := _results_numeral(slot + 1, _results_top(slot, step), height)
		_results_slide_in(numeral, 0.25 + RESULTS_STAGGER * slot)
		# Once the field has re-sorted, each numeral shows the standing at its slot.
		var standing := int(entries[slot].get("rank", slot + 1))
		if standing != slot + 1:
			numeral.create_tween().tween_callback(numeral.set_place.bind(standing)).set_delay(2.55)
	var locals: Array[Dictionary] = []
	for index in count:
		var entry := entries[index]
		var points := int(entry.get("points", 0))
		var gained := int(entry.get("round_points", 0))
		var row := {"name": str(entry.get("name", entry.get("driver", ""))), "player": entry.get("player", -1),
			"local": entry.get("local", false), "detail": str(entry.get("finish", "")),
			"value": str(points - gained), "tag": "+%d" % gained if gained > 0 else ""}
		if entry.has("tint"):
			row.tint = entry.tint
		if entry.has("character"):
			row.character = entry.character
		if row.local:
			locals.append({"place": entry.get("round_place", 0), "value": entry.get("finish", ""),
				"screen": entry.get("screen", locals.size()), "player": entry.get("player", -1)})
		var slot := start_slot[index]
		var parts := _results_row(row, _results_top(slot, step), height)
		var plate: ResultsBoard.RowPlate = parts.plate
		var total: Label = parts.value
		var pill: Control = parts.tag
		total.custom_minimum_size.x = 64.0
		_results_slide_in(plate, 0.25 + RESULTS_STAGGER * slot)
		var tween := plate.create_tween().set_parallel()
		if pill:
			pill.modulate.a = 0.0
			pill.scale = Vector2.ONE * 0.4
			pill.resized.connect(func() -> void: pill.pivot_offset = pill.size * 0.5)
			tween.tween_property(pill, "modulate:a", 1.0, 0.12).set_delay(1.1 + 0.03 * slot)
			tween.tween_property(pill, "scale", Vector2.ONE, 0.32).set_delay(1.1 + 0.03 * slot) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(pill, "modulate:a", 0.0, 0.25).set_delay(STANDINGS_RESORT)
		var finish: Label = parts.detail
		if finish:
			# MK8D's standings show points alone: the race times, which stay in finishing
			# order, fade as the field slides into the new standings.
			finish.name = "FinishTime"
			tween.tween_property(finish, "modulate:a", 0.0, STANDINGS_TIME_FADE).set_delay(STANDINGS_RESORT)
		tween.tween_method(func(value: float) -> void: total.text = str(roundi(value)),
			float(points - gained), float(points), 0.7).set_delay(1.45 + 0.03 * slot) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if slot != index:
			# Drivers moving up pass over the ones dropping back.
			plate.z_index = 1 if index < slot else 0
			tween.tween_property(plate, "position:y", _results_top(index, step), 0.45).set_delay(STANDINGS_RESORT) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if final and count > 0:
		_results_champion(entries[0], tie_note)
		_effects(_content, Rect2(Vector2.ZERO, SIZE)).celebrate()
	else:
		# Two-player standings show one race view, so there is no split to mark.
		_results_places(locals, handoff, false)
	if _local_index == 1:
		# A LAN guest follows the host, who picks what happens next.
		_results_actions("", Callable(), "", Callable(), "Waiting for host…")
	elif final:
		_results_actions("New GP", championship_restart_requested.emit, "Restart", _restart)
	else:
		_results_actions("Next Race", championship_advance_requested.emit, "Restart", _restart,
			"Next: " + next_course)
	if not final:
		# Menu would drop the cup and nothing asks first, so a stray Esc or B does nothing
		# until the final standings. The pause menu in the next race still quits.
		_results_bar.back_enabled = false


## The results board. A Time Trial passes its summary as trial: the finish time, the best
## to beat and whether this run is a record, shown large on the left in place of places.
func _show_results(rows: Array, tag: String, title: String, retry_label: String, trial := {}) -> void:
	var entries := _results_entries(rows)
	_results_split = entries.filter(func(entry: Dictionary) -> bool: return entry.get("local", false)).size() > 1
	var handoff := _open_results_page()
	_results_header(ResultsBoard.HeaderPlate.Kind.RACE, tag, title)
	var step := _results_step(entries.size())
	var height := _results_row_height(step)
	var locals: Array[Dictionary] = []
	var celebrate := bool(trial.get("record", false))
	for index in entries.size():
		var entry := entries[index]
		var top := _results_top(index, step)
		var place := int(entry.get("place", 0))
		if place > 0:
			_results_slide_in(_results_numeral(place, top, height), 0.25 + RESULTS_STAGGER * index)
		_results_slide_in(_results_row(entry, top, height).plate, 0.25 + RESULTS_STAGGER * index)
		if entry.get("local", false) and trial.is_empty():
			locals.append(entry)
			celebrate = celebrate or place == 1
	if not trial.is_empty():
		_results_trial_time(trial)
	else:
		_results_places(locals, handoff)
	if celebrate:
		_effects(_content, Rect2(Vector2.ZERO, SIZE)).celebrate()
	if _local_index == 1:
		_results_actions("", Callable(), "", Callable(), "Waiting for host…")
	else:
		_results_actions(retry_label, _restart)


## Rows as dictionaries; a plain "NAME     VALUE" string becomes a row placed by its order.
func _results_entries(rows: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for index in rows.size():
		var row: Variant = rows[index]
		if row is Dictionary:
			entries.append(row)
			continue
		var parts := str(row).split("     ", false, 1)
		entries.append({"place": index + 1, "name": parts[0].strip_edges() if not parts.is_empty() else "",
			"value": parts[1].strip_edges() if parts.size() > 1 else ""})
	return entries


## The course's name as the menus show it, such as "Bell Tower Circuit", or "" without one.
func _results_course_name() -> String:
	return str(_titles[_track]) if _track >= 0 and _track < _titles.size() else ""


## Open the results page over the race, which keeps running behind it. Instead of a
## curtain, the race HUD fades out under a translucent shade. Returns, for each race
## screen, where its place numeral was and how big, so the board can carry it over.
func _open_results_page() -> Array[Dictionary]:
	var handoff: Array[Dictionary] = []
	var race_layer: Control = null
	if _page == "race" and is_instance_valid(_content):
		for fields in _hud:
			var place: RaceHud.PlaceBadge = fields.place
			if not place.is_visible_in_tree() or place.place <= 0 or place.modulate.a < 0.05:
				handoff.append({})
				continue
			handoff.append({"center": place.position + place.visual_center() + place.reveal_shift()
				+ place.spotlight_offset * place.spotlight,
				"pixels": place.digit_pixels * lerpf(1.0, place.spotlight_scale, place.spotlight),
				"tint": place.tint, "player_tint": place.player_tint})
			place.hide()
		# Keep the race layer out of _clear so it can fade instead of vanishing.
		race_layer = _content
		_content = null
	_clear("results")
	var background := _content.get_node_or_null("Background")
	if background:
		_content.remove_child(background)
		background.queue_free()
	if is_instance_valid(_curtain):
		_curtain.hide()
		_curtain.queue_free()
	_curtain = null
	if race_layer:
		race_layer.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		race_layer.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		var retire := race_layer.create_tween()
		retire.tween_property(race_layer, "modulate:a", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		retire.tween_callback(race_layer.queue_free)
	var shade := ResultsBoard.Shade.new()
	shade.name = "ResultsShade"
	_skin_hud_widget(shade)
	_content.add_child(shade)
	# Oversized, so letterboxed and resized windows stay covered without relayout.
	shade.cover(Rect2(-SIZE * 2.0, SIZE * 5.0))
	shade.fade = 0.0
	shade.create_tween().tween_property(shade, "fade", 1.0, 0.35)
	return handoff


func _results_step(count: int) -> float:
	return minf(RESULTS_ROW_STEP, RESULTS_ROW_SPACE / maxf(1.0, count))


func _results_row_height(step: float) -> float:
	return minf(RESULTS_ROW_HEIGHT, step - 3.0)


func _results_top(slot: int, step: float) -> float:
	return RESULTS_ROW_TOP + slot * step


## A results label in the display face; light text gets a soft drop shadow.
func _results_label(parent: Control, value: String, bounds: Rect2, pixels: int, color: Color, digits := false) -> Label:
	var node := _text(parent, value, bounds, pixels, color, _results_face(value, pixels, digits))
	if color.get_luminance() > 0.5:
		node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		node.add_theme_constant_override("shadow_offset_x", 1)
		node.add_theme_constant_override("shadow_offset_y", 2)
	return node


## The face for a results value at pixels. Retro Arcade letters only large text without
## digits in Pixelify, as the HUD does; times, points, places and small text stay in Nunito.
func _results_face(value: String, pixels: int, digits := false) -> Font:
	if _retro and not digits and RaceHud.HudWidget.pixel_legible(value, pixels):
		return _retro_display_font
	return _digits_font if digits else _display_font


## How wide title letters at pixels in the face a results label gives it.
func _results_title_width(title: String, pixels: int) -> float:
	return _results_face(title, pixels).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x


## A small rounded tag such as RECORD or +15, 24 px tall with 16 px lettering.
func _results_pill(parent: Control, value: String, fill: Color, ink: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size.y = 24.0
	_install_style(pill, "panel", ResultsBoard.Styles.pill(fill, fill.darkened(0.35)))
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _results_face(value, 16))
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", ink)
	pill.add_child(label)
	parent.add_child(pill)
	return pill


## The slanted plate at the top right of the results, with a gold caption such as 150cc
## over the course, arena or cup title, which always shows whole.
func _results_header(kind: ResultsBoard.HeaderPlate.Kind, tag: String, title: String) -> void:
	# Retro Arcade letters the title at the smallest size that keeps Pixelify, which turns
	# Nunito below that, so it widens the plate before it gives up a pixel.
	var pixels: int = RaceHud.HudWidget.PIXEL_FONT_MIN if _retro else RESULTS_TITLE_PIXELS
	var room := RESULTS_TITLE_BOX.size.x + (RESULTS_TITLE_WIDEN if _retro else 0.0)
	while pixels > RESULTS_TITLE_FLOOR and _results_title_width(title, pixels) > room:
		pixels -= 1
	var widen := clampf(ceilf(_results_title_width(title, pixels) - RESULTS_TITLE_BOX.size.x), 0.0,
		RESULTS_TITLE_WIDEN)
	var plate := ResultsBoard.HeaderPlate.new()
	_skin_hud_widget(plate)
	plate.position = RESULTS_HEADER.position - Vector2(widen, 0)
	plate.size = RESULTS_HEADER.size + Vector2(widen, 0)
	_content.add_child(plate)
	plate.kind = kind
	var caption := _results_label(_content, tag, Rect2(684 - widen, 10, 528 + widen, 28), 20, ResultsBoard.GOLD)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# The title stays a direct child of the page so checks can find it.
	var heading := _results_label(_content, title, RESULTS_TITLE_BOX.grow_side(SIDE_LEFT, widen), pixels,
		Color.WHITE)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_theme_constant_override("outline_size", 8)
	heading.add_theme_color_override("font_outline_color",
		ResultsBoard.CUP_BASE if kind == ResultsBoard.HeaderPlate.Kind.CUP else Color(0, 0, 0, 0.8))
	for node: CanvasItem in [plate, caption, heading]:
		_results_fade_in(node, 0.1)


func _results_numeral(place: int, top: float, height: float) -> ResultsBoard.RankNumeral:
	var numeral := ResultsBoard.RankNumeral.new()
	_skin_hud_widget(numeral)
	numeral.pixels = roundi(height * 0.8)
	numeral.position = Vector2(RESULTS_NUMERAL_X, top - 3.0)
	numeral.size = Vector2(62, height + 6.0)
	_content.add_child(numeral)
	numeral.set_place(place)
	return numeral


## One row: a slanted plate, gold for a local player, with the driver's portrait or a
## colour chip and then the name, an optional tag and detail, and the time or points on
## the right. A row's driver is its "character" id, or else the roster driver it names.
func _results_row(entry: Dictionary, top: float, height: float) -> Dictionary:
	var local := bool(entry.get("local", false))
	var plate := ResultsBoard.RowPlate.new()
	_skin_hud_widget(plate)
	plate.position = Vector2(RESULTS_COLUMN.x, top)
	plate.size = Vector2(RESULTS_COLUMN.y, height)
	var player := int(entry.get("player", -1))
	var driver := int(entry.get("character", DriverPortraits.driver_named(str(entry.get("name", "")))))
	var chip := Color.TRANSPARENT
	var chip_text := ""
	if _results_split and player >= 0 and player < PLAYER_TINTS.size():
		# Only split screen needs to say which row is whose: a tag on the portrait, or the chip.
		chip = PLAYER_TINTS[player]
		chip_text = "P%d" % (player + 1)
	elif entry.get("tint") is Color:
		chip = entry.tint
		# A portrait shows who it is; the initial only stands in for a missing one.
		if not DriverPortraits.has_portrait(driver):
			chip_text = str(entry.get("name", "")).left(1).to_upper()
	plate.configure(local, chip, chip_text, driver)
	_content.add_child(plate)
	var ink := ResultsBoard.HIGHLIGHT_INK if local else Color.WHITE
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	line.position = Vector2(plate.content_left(), 0.0)
	line.size = Vector2(RESULTS_COLUMN.y - plate.content_left() - 20.0, height)
	plate.add_child(line)
	var name_label := _results_label(line, str(entry.get("name", "")), Rect2(), 20 if height >= 34.0 else 18, ink)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var pill: Control = null
	var tag := str(entry.get("tag", ""))
	if not tag.is_empty():
		# Gold lettering on a dark tag where the plate itself is gold.
		pill = _results_pill(line, tag, ResultsBoard.HIGHLIGHT_INK if local else ResultsBoard.GOLD,
			ResultsBoard.HIGHLIGHT if local else ResultsBoard.HIGHLIGHT_INK)
	var detail := str(entry.get("detail", ""))
	var detail_label: Label = null
	if not detail.is_empty():
		var tone := str(entry.get("tone", ""))
		var shade := RESULTS_AHEAD if tone == "ahead" else (RESULTS_BEHIND if tone == "behind" else Color(ink, 0.72))
		detail_label = _results_label(line, detail, Rect2(), 18, shade, true)
	var value := _results_label(line, str(entry.get("value", "")), Rect2(), 21, ink, true)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x = 118.0
	if entry.get("muted", false):
		# A driver still on track has a projected time, dimmed but readable, or none.
		value.modulate.a = RESULTS_MUTED_ALPHA
	return {"plate": plate, "value": value, "tag": pill, "detail": detail_label}


## The local players' places, large on the left. A numeral that was on screen at the
## finish glides here from where it was, shrinking to its results size. A record stays
## a tag on the driver's row, so it shows once.
func _results_places(locals: Array[Dictionary], handoff: Array[Dictionary], split_views := true) -> void:
	var compact := locals.size() > 1
	var quad := locals.size() > 2
	if compact and split_views:
		# Both race views stay on screen, so mark their split across the place column. It
		# stops short of the board, which would otherwise show the line through a row.
		var divider := _rect(_content, Rect2(40.0, SIZE.y * 0.5 - 1.0, RESULTS_NUMERAL_X - 56.0, 2.0),
			Color(0, 0, 0, 0.55))
		divider.name = "SplitDivider"
	for index in locals.size():
		var entry := locals[index]
		var place := int(entry.get("place", 0))
		var center := Vector2(320, 170 + 360 * index) if compact else Vector2(320, 292)
		if quad:
			center = Vector2(170 + 300 * (index % 2), 170 + 360 * floori(index / 2.0))
		if place > 0:
			var badge := RaceHud.PlaceBadge.new()
			_skin_hud_widget(badge)
			badge.size = Vector2(260 if quad else 300, 150) if compact else Vector2(460, 250)
			_content.add_child(badge)
			if quad:
				badge.configure(96, 35)
			else:
				badge.configure(120 if compact else 200, 43 if compact else 72)
			badge.set_place(place, false)
			var screen := int(entry.get("screen", index))
			var before: Dictionary = handoff[screen] if screen >= 0 and screen < handoff.size() else {}
			var player := int(entry.get("player", -1))
			if before.has("tint"):
				badge.set_player_tint(before.tint, before.player_tint)
			elif compact and player >= 0 and player < PLAYER_TINTS.size():
				badge.set_player_tint(PLAYER_TINTS[player], true)
			badge.position = (center - badge.visual_center()).round()
			if before.has("center"):
				badge.spotlight_offset = before.center - (badge.position + badge.visual_center())
				badge.spotlight_scale = before.pixels / float(badge.digit_pixels)
				badge.spotlight = 1.0
				badge.create_tween().tween_property(badge, "spotlight", 0.0, 0.5) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			else:
				badge.fade = 0.0
				badge.create_tween().tween_property(badge, "fade", 1.0, 0.3).set_delay(0.2)
		var top := center.y + (40.0 if compact else 84.0)
		var text_width := 280.0 if quad else 480.0
		var time := _results_label(_content, str(entry.get("value", "")),
			Rect2(center.x - text_width * 0.5, top, text_width, 40 if compact else 54), 30 if compact else 44, Color.WHITE, true)
		time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if entry.get("muted", false):
			time.modulate.a = RESULTS_MUTED_ALPHA
		_results_fade_in(time, 0.45)
		var note := HBoxContainer.new()
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.alignment = BoxContainer.ALIGNMENT_CENTER
		note.add_theme_constant_override("separation", 10)
		note.position = Vector2(center.x - text_width * 0.5, top + (40.0 if compact else 56.0))
		note.size = Vector2(text_width, 28)
		_content.add_child(note)
		var detail := str(entry.get("detail", ""))
		if not detail.is_empty():
			_results_label(note, detail, Rect2(), 18, Color(1, 1, 1, 0.8), true)
		_results_fade_in(note, 0.55)


## The Time Trial result on the left: the finish time, large, and under it the best to
## beat. A new best instead pops a gold RECORD tag in beside the time, where a glint
## sweeps across it. Neither repeats on the board, which lists the laps.
func _results_trial_time(summary: Dictionary) -> void:
	var caption := _results_label(_content, "Finish Time", Rect2(80, 214, 480, 30), 18, ResultsBoard.GOLD)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# The time and its tag centre together as one line.
	var line := HBoxContainer.new()
	line.name = "TrialTime"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 16)
	line.position = Vector2(40, 246)
	line.size = Vector2(560, 96)
	_content.add_child(line)
	_results_label(line, str(summary.get("value", "")), Rect2(), 72, Color.WHITE, true)
	var record := bool(summary.get("record", false))
	if record:
		var pill := _results_pill(line, "RECORD", ResultsBoard.RECORD, ResultsBoard.HIGHLIGHT_INK)
		pill.name = "RecordTag"
		var shine := ResultsBoard.Shine.new()
		pill.add_child(shine)
		pill.move_child(shine, 0)
		pill.modulate.a = 0.0
		pill.scale = Vector2.ONE * 0.4
		pill.resized.connect(func() -> void: pill.pivot_offset = pill.size * 0.5)
		var tween := pill.create_tween().set_parallel()
		tween.tween_property(pill, "modulate:a", 1.0, 0.12).set_delay(TRIAL_RECORD_DELAY)
		tween.tween_property(pill, "scale", Vector2.ONE, 0.32).set_delay(TRIAL_RECORD_DELAY) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		shine.delay = TRIAL_RECORD_DELAY + 0.32
	var note := HBoxContainer.new()
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.alignment = BoxContainer.ALIGNMENT_CENTER
	note.add_theme_constant_override("separation", 12)
	note.position = Vector2(80, 348)
	note.size = Vector2(480, 32)
	_content.add_child(note)
	var best := str(summary.get("best", ""))
	if not record and not best.is_empty():
		_results_label(note, "Best", Rect2(), 20, Color(1, 1, 1, 0.8))
		_results_label(note, best, Rect2(), 20, Color(1, 1, 1, 0.8), true)
	for index in 3:
		_results_fade_in([caption, line, note][index], 0.3 + 0.1 * index)


## The champion's trophy on the left of the final standings, and the winner's name under it.
## The trophy says what they won, so no caption spells it out.
func _results_champion(entry: Dictionary, tie_note: String) -> void:
	var trophy := ResultsBoard.Trophy.new()
	_skin_hud_widget(trophy)
	trophy.position = Vector2(220, 92)
	trophy.size = Vector2(200, 248)
	_content.add_child(trophy)
	trophy.pivot_offset = trophy.size * Vector2(0.5, 0.9)
	trophy.scale = Vector2.ONE * 0.3
	trophy.fade = 0.0
	var tween := trophy.create_tween().set_parallel()
	tween.tween_property(trophy, "fade", 1.0, 0.2).set_delay(0.3)
	tween.tween_property(trophy, "scale", Vector2.ONE, 0.5).set_delay(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var winner := _results_label(_content, str(entry.get("name", entry.get("driver", ""))), Rect2(60, 350, 520, 52), 36,
		Color.WHITE)
	winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var fading: Array[CanvasItem] = [winner]
	if not tie_note.is_empty():
		var note := _results_label(_content, tie_note, Rect2(60, 404, 520, 56), 18, Color(1, 1, 1, 0.85))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fading.append(note)
	for index in fading.size():
		_results_fade_in(fading[index], 0.6 + 0.1 * index)


## The menu kit's guide bar along the bottom of the results: Menu on the left (Esc / B),
## the main action on the right (Enter / A) and an optional extra action beside it (R / Y).
## Without an accept action, as for a LAN guest, only Menu shows. The bar answers its keys
## itself, so nothing on the board needs focus. It fades in with the board and only takes
## presses once it shows, so a driver still on the throttle or brake does not skip past.
func _results_actions(accept_label: String, accept: Callable, extra_label := "", extra := Callable(),
		title := "") -> void:
	var bar := MenuKit.BottomBar.new()
	bar.name = "ResultsBar"
	bar.title = title
	bar.back_label = "Menu"
	bar.accept_label = accept_label
	bar.accept_enabled = accept.is_valid()
	bar.extra_label = extra_label if extra.is_valid() else ""
	bar.back_pressed.connect(_results_action.bind(_menu))
	if accept.is_valid():
		bar.accept_pressed.connect(_results_action.bind(accept))
	if extra.is_valid():
		bar.extra_pressed.connect(_results_action.bind(extra))
	# Show the glyphs for whatever the driver last used; the menu bar tracks it during races.
	bar.uses_pad = is_instance_valid(_menu_bar) and _menu_bar.uses_pad
	bar.set_retro(_retro)
	# Drawn in page order, so a dialog opened over the results covers the bar too.
	bar.z_index = 0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(bar)
	_results_bar = bar
	_fit_results_bar()
	if not get_viewport().size_changed.is_connected(_fit_results_bar):
		# Deferred, so it runs after _resize has measured the new window.
		get_viewport().size_changed.connect(_fit_results_bar, CONNECT_DEFERRED)
	bar.modulate.a = 0.0
	var reveal := bar.create_tween()
	reveal.tween_interval(RESULTS_ACTIONS_DELAY)
	reveal.tween_callback(func() -> void:
		bar.handles_input = true
		bar.mouse_filter = Control.MOUSE_FILTER_STOP)
	reveal.tween_property(bar, "modulate:a", 1.0, RESULTS_ACTIONS_FADE)


## Runs a guide bar action, unless the results have gone or a dialog is open over them.
func _results_action(action: Callable) -> void:
	if _page == "results" and not is_instance_valid(_overlay):
		action.call()


## Pins the results guide bar to the bottom of the safe area, as the menus pin theirs.
func _fit_results_bar() -> void:
	if not is_instance_valid(_results_bar) or _results_bar.is_queued_for_deletion():
		return
	var safe := _safe_viewport()
	var fitting := _screen.scale.x
	_results_bar.fit(_backdrop, Rect2((safe.position - _screen.position) / fitting, safe.size / fitting))


func _results_slide_in(node: Control, delay: float) -> void:
	var target := node.position.x
	node.position.x = target + RESULTS_SLIDE
	node.modulate.a = 0.0
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "position:x", target, 0.3).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 1.0, 0.22).set_delay(delay)


func _results_fade_in(node: CanvasItem, delay: float) -> void:
	var target := node.modulate.a
	node.modulate.a = 0.0
	node.create_tween().tween_property(node, "modulate:a", target, 0.25).set_delay(delay)
