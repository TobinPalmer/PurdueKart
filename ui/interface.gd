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
signal cancel_network_requested
signal handling_requested(value: Vector3)
signal graphics_quality_requested(value: int)
signal graphics_feature_requested(key: String, enabled: bool)
signal driver_selection_requested(slot: int, driver: int)
signal kart_selection_requested(slot: int, chassis: int)
signal paint_selection_requested(slot: int, paint: int)

const EngineClass := preload("res://racing/engine_class.gd")
const Campus := preload("res://map/campus.gd")
const ItemField := preload("res://racing/item_field.gd")
const SIZE := Vector2(1280, 720)
const PORTRAIT_SIZE := Vector2(640, 1320)
const INK := Color("#18231e")
const PAPER := Color("#fff6dc")
const GOLD := Color("#ffc951")
const MUTED := Color("#dedccc")
const FRAME := Color("#607468")
const PANEL := Color("#25382f")
const GLASS := Color("#1c2e27ed")
const BLUE := Color("#a1ddf7")
const PLAYER_TINTS := [GOLD, BLUE]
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
const GraphicsQuality := preload("res://presentation.gd").Quality
const GRAPHICS_NAMES := ["Performance", "Balanced", "High", "Ultra", "Kyle's Computer Mode", "Retro Arcade"]
const GRAPHICS_DESCRIPTIONS := [
	"Lower 3D resolution and lighter shadows for slower GPUs.",
	"Native 3D resolution with moderate shadows and shading.",
	"Photographic surfaces and stronger shadow detail.",
	"Full photographic materials and the highest supported lighting detail.",
	"Low-resolution 3D with crisp pixels and a sharp HUD.",
	"Pixel art and chiptunes with Forward+ ray-marched lighting.",
]
const GRAPHICS_FEATURES := [
	["shadows", "Shadows", "Directional shadows cast by the sun"],
	["soft_shadows", "Soft shadows", "Softens shadows from the sun and overhead fixtures"],
	["local_shadows", "Fixture shadows", "Shadows under overhead lights in tunnels and interiors"],
	["global_illumination", "Global illumination", "Ray-marched bounced light using SDFGI"],
	["screen_indirect", "Screen-space lighting", "Adds indirect light from visible surfaces"],
	["reflections", "Reflections", "Sky reflections and screen-space reflections where supported"],
	["ambient_occlusion", "Ambient occlusion", "Contact shading in corners and under objects"],
	["volumetric_fog", "Volumetric atmosphere", "Light scattering through air"],
	["distance_haze", "Distance haze", "Softens distant scenery"],
	["photographic_sky", "Photographic HDR sky", "Real daylight panorama and sky reflections"],
	["photo_materials", "Photographic materials", "Detailed road, wall, grass and paving textures"],
	["glow", "Bloom", "Soft glow around bright lights"],
	["temporal_aa", "Temporal antialiasing", "Reduces flicker along fine edges"],
	["spatial_aa", "Spatial antialiasing", "Smooths jagged edges within each frame"],
	["film_tonemap", "Film tone mapping", "AgX balances highlights and color"],
	["anisotropy", "High texture filtering", "Keeps road textures sharp at shallow angles"],
	["full_resolution", "Native 3D resolution", "Turns off reduced-resolution rendering"],
	["high_geometry", "High geometry detail", "Holds detail farther from the camera"],
]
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
var _cancel_dialog: Callable
var _curtain: ColorRect
var _page_surface: Control
var _portrait_menu := false
var _race_anchors: Array[Dictionary] = []
var _race_players := 0
var _previous_focus: Control
var _banners: Array[Label] = []
var _hud: Array[Dictionary] = []
var _track := 0
var _players := 1
var _selected_drivers := PackedInt32Array([DriverRoster.BUILTIN_COUNT, DriverRoster.BUILTIN_COUNT + 1])
var _selected_karts := PackedInt32Array([KartCatalog.TEAM_KART, KartCatalog.TEAM_KART])
var _selected_paints := PackedInt32Array([KartCatalog.TEAM_PAINT, KartCatalog.TEAM_PAINT])
var _local_index := -1
var _address := ""
var _handling := Vector3.ONE
var _handling_readouts: Array[Label] = []
var _handling_returns_to_pause := false
var _selected_cc := EngineClass.DEFAULT_CC
var _race_cc := EngineClass.DEFAULT_CC
var _graphics_quality := 1
var _graphics_features := {}
var _graphics_supported := {}
var _graphics_custom := false
var _graphics_returns_to_pause := false
var _titles: Array = []
var _routes: Array = []
var _minimaps: Array[Minimap] = []
var _race_route := PackedVector2Array()
var _page := ""
var _heading_font := FontVariation.new()
var _body_font := FontVariation.new()
var _label_font := FontVariation.new()
var _retro_heading_font := FontVariation.new()
var _theme := Theme.new()
var _retro_theme := Theme.new()
var _backdrop_material := ShaderMaterial.new()
var _retro_backdrop := ShaderMaterial.new()
var _retro := false


class RaceEffects extends Control:
	const COLORS = [Color("#f7d57e"), Color("#fcf2d8"), Color("#7df3e5"), Color("#fc946e")]
	const SOOT_SHADER := preload("res://ui/soot_cloud.gdshader")
	const SOOT_IMPACT_TIME := 0.15
	const SOOT_FADE_TIME := 0.62
	var boost := 0.0
	var obscured := 0.0
	var _strength := 0.0
	var _clock := 0.0
	var _burst := -1.0
	var _lap_flash := 0.0
	var _soot: ColorRect
	var _soot_material: ShaderMaterial
	var _soot_coverage := 0.0
	var _soot_opacity := 0.0

	func celebrate() -> void:
		_burst = 0.0
		set_process(true)

	func announce_final_lap() -> void:
		_lap_flash = 1.0
		set_process(true)

	func show_boost(value: float) -> void:
		boost = value
		if boost > 0.0:
			set_process(true)

	func show_obscured(value: float) -> void:
		if is_equal_approx(obscured, value):
			return
		var new_hit := obscured <= 0.0 and value > 0.0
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

	func _process(delta: float) -> void:
		_clock += delta
		_lap_flash = move_toward(_lap_flash, 0.0, delta / 0.9)
		_strength = move_toward(_strength, clampf(boost * 6.0, 0.0, 1.0), delta * 6.0)
		if _burst >= 0.0:
			_burst += delta
			if _burst > 2.6:
				_burst = -1.0
		var soot_target := smoothstep(0.0, SOOT_FADE_TIME, obscured)
		if _soot != null:
			if obscured > 0.0:
				_soot_coverage = move_toward(_soot_coverage, 1.0, delta / SOOT_IMPACT_TIME)
			_soot_opacity = move_toward(_soot_opacity, soot_target, delta * 7.0)
			_soot_material.set_shader_parameter("coverage", _soot_coverage)
			_soot_material.set_shader_parameter("opacity", _soot_opacity)
			_soot.visible = _soot_coverage > 0.0 and _soot_opacity > 0.0
		queue_redraw()
		set_process(_strength > 0.0 or _burst >= 0.0 or _lap_flash > 0.0 or _soot_opacity != soot_target
			or (obscured > 0.0 and _soot_coverage < 1.0))

	func _draw() -> void:
		var center := size * Vector2(0.5, 0.45)
		if _lap_flash > 0.0:
			var travel := smoothstep(0.0, 1.0, 1.0 - _lap_flash)
			var fade := sin(PI * pow(_lap_flash, 0.62))
			for side: float in [-1.0, 1.0]:
				var anchor := Vector2(size.x * 0.5 + side * (185.0 + 110.0 * travel), size.y - 48.0)
				for i in 9:
					var offset := Vector2(side * (i * 13.0 + travel * i * 3.0), (i % 3 - 1.0) * 12.0)
					var tint: Color = COLORS[i % COLORS.size()]
					tint.a = fade * (1.0 - i * 0.084)
					draw_line(anchor + offset, anchor + offset + Vector2(side * (13.0 - i), -4.0), tint, 2.5, true)
		if _strength > 0.0:
			for index in 20:
				var angle := index * TAU / 20.0 + sin(index * 27.7) * 0.17
				var phase := fposmod(_clock * (1.65 + (index % 4) * 0.35) + sin(index * 13.17), 1.0)
				var direction := Vector2(cos(angle) * size.x * 0.48, sin(angle) * size.y * 0.40)
				var tip := center + direction * (0.62 + phase * 0.38)
				var tail := tip - direction * (0.055 + phase * 0.12)
				var alpha := sin(phase * PI) * _strength
				draw_line(tail, tip, Color(0.24, 0.9, 0.84, alpha * 0.16), 5.0, true)
				draw_line(tail, tip, Color(0.78, 1.0, 0.96, alpha * 0.66), 1.5, true)
		if _burst >= 0.0:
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

	func _draw() -> void:
		var tile := Rect2(Vector2.ZERO, size)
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
		var fit := minf((size.x - 78.0) / maxf(bounds.size.x, 1.0),
			(size.y - 50.0) / maxf(bounds.size.y, 1.0))
		var path := PackedVector2Array()
		for sample in route:
			var point := Vector2(sample[0], sample[1])
			path.append(size / 2.0 + (point - bounds.get_center()) * fit)
		path.append(path[0])
		var shadow := path.duplicate()
		for i in shadow.size():
			shadow[i] += Vector2(0, 4)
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


class ShellAlert extends Control:
	const DANGER := Color("#ff6266")
	var kind := -1
	var retro := false

	func set_kind(value: int) -> void:
		if value == kind:
			return
		kind = value
		visible = kind >= 0
		queue_redraw()

	func _draw() -> void:
		if kind < 0:
			return
		var center := size / 2.0 - Vector2(0, 3)
		var radius := center.x - 5.0
		draw_circle(center + Vector2(0, 2), radius + 4.0, Color("#2a1118"), true, -1, true)
		draw_circle(center, radius, Color("#521c2a"), true, -1, true)
		draw_arc(center, radius, 0.0, TAU, 40, DANGER, 3.0, true)
		var icon := RetroSprites.item_icon(retro, ItemField.MAP_ROLES[kind])
		var item_size := Vector2.ONE * (radius * 1.53)
		draw_texture_rect(icon, Rect2(center - item_size / 2.0, item_size), false)
		var tip := Vector2(center.x, size.y - 1.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, -7), tip + Vector2(6, -7)]), DANGER)


class Minimap extends Control:
	const LOCAL_RADIUS := 6.5
	const RIVAL_RADIUS := 4.0
	const MARKER_GAP := 1.5
	const MARKER_OUTLINE := Color("#121614")
	const AI_TINT := Color("#c0c2b1")

	var route: PackedVector2Array
	var karts: PackedVector2Array
	var items: PackedVector4Array
	var kart_items: PackedInt32Array
	var blasts: PackedVector4Array
	var warned := false
	var local_index := 0
	var human_count := 1
	var _bounds: Rect2
	var retro := false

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
		queue_redraw()

	func _fit_point(point: Vector2) -> Vector2:
		var fit := minf((size.x - 28) / maxf(_bounds.size.x, 1), (size.y - 25) / maxf(_bounds.size.y, 1))
		return size / 2 + (point - _bounds.get_center()) * fit

	func _marker_fits(point: Vector2, occupied: PackedVector2Array, local: Vector2) -> bool:
		if point.distance_squared_to(local) < pow(LOCAL_RADIUS + RIVAL_RADIUS + MARKER_GAP, 2):
			return false
		for other in occupied:
			if point.distance_squared_to(other) < pow(RIVAL_RADIUS * 2 + MARKER_GAP, 2):
				return false
		return true

	func _callout_position(anchor: Vector2, occupied: PackedVector2Array, local: Vector2) -> Vector2:
		var inset := Vector2.ONE * (RIVAL_RADIUS + 2.0)
		for ring in range(1, 5):
			for direction in 8:
				var offset := Vector2.UP.rotated(direction * TAU / 8.0) * (ring * 13.0)
				var candidate := (anchor + offset).clamp(inset, size - inset)
				if _marker_fits(candidate, occupied, local):
					return candidate
		return anchor

	func _driver_tint(index: int) -> Color:
		if index >= human_count:
			return AI_TINT
		return PLAYER_TINTS[index]

	func _draw_marker(point: Vector2, radius: float, tint: Color) -> void:
		if retro:
			draw_rect(Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), MARKER_OUTLINE)
			draw_rect(Rect2(point - Vector2.ONE * (radius - 1.5), Vector2.ONE * (radius - 1.5) * 2.0), tint)
			return
		draw_circle(point, radius, MARKER_OUTLINE, true, -1, true)
		draw_circle(point, radius - 1.5, tint, true, -1, true)

	func _draw_item(point: Vector2, role: int, radius: float) -> void:
		var icon := RetroSprites.item_icon(retro, role)
		var tint: Color = ItemCatalog.PRESENTATION[role][1]
		match role:
			ItemCatalog.Role.RICOCHET: tint = Color("#6de48a")
			ItemCatalog.Role.SEEKER: tint = Color("#ff7778")
			ItemCatalog.Role.LEADER_SEEKER: tint = Color("#7fc8ff")
			ItemCatalog.Role.IMMUNITY: tint = GOLD
		_draw_marker(point, radius + 1.0, tint)
		draw_circle(point, radius - 2.0, MARKER_OUTLINE, true, -1, true)
		var art := Vector2.ONE * (radius * 1.66)
		draw_texture_rect(icon, Rect2(point - art / 2.0, art), false)

	func _item_position(anchor: Vector2, occupied: PackedVector2Array, radius: float) -> Vector2:
		var spacing := pow(radius + 7.0, 2)
		if not _item_overlaps(anchor, occupied, spacing):
			return anchor
		var inset := Vector2.ONE * (radius + 2.0)
		for distance in [14.0, 22.0]:
			for direction in 8:
				var offset := Vector2.UP.rotated(direction * TAU / 8.0) * float(distance)
				var candidate := (anchor + offset).clamp(inset, size - inset)
				if not _item_overlaps(candidate, occupied, spacing):
					return candidate
		return anchor

	static func _item_overlaps(point: Vector2, occupied: PackedVector2Array, spacing: float) -> bool:
		for other in occupied:
			if point.distance_squared_to(other) < spacing:
				return true
		return false

	func _draw() -> void:
		if route.size() < 3:
			return
		var path := PackedVector2Array()
		for point in route:
			path.append(_fit_point(point))
		path.append(path[0])
		draw_polyline(path, Color("#22334d") if retro else Color("#343f36"), 8, not retro)
		draw_polyline(path, Color("#81bed4") if retro else Color("#b7b9a2"), 2, not retro)
		for blast in blasts:
			var center := _fit_point(Vector2(blast.x, blast.z))
			var tint := Color("#85cbff") if int(blast.w) == ItemField.Kind.LEADER_SEEKER else Color("#ffc26a")
			draw_circle(center, 10.0, Color(tint, 0.28), true, -1, true)
			draw_arc(center, 10.0, 0.0, TAU, 24, tint, 1.8, true)
			for index in 6:
				var ray := Vector2.from_angle(index * TAU / 6.0)
				draw_line(center + ray * 6.0, center + ray * 13.0, tint, 1.6, true)
		if local_index >= karts.size():
			return

		var anchors := PackedVector2Array()
		for kart in karts:
			anchors.append(_fit_point(kart))
		var local := anchors[local_index]
		var markers := anchors.duplicate()
		var occupied := PackedVector2Array()
		var overlapping: Array[int] = []
		# Reserve markers that fit at their true positions before placing callouts.
		for index in anchors.size():
			if index == local_index:
				continue
			if _marker_fits(anchors[index], occupied, local):
				occupied.append(anchors[index])
			else:
				overlapping.append(index)
		for index in overlapping:
			var anchor := anchors[index]
			var marker := _callout_position(anchor, occupied, local)
			markers[index] = marker
			occupied.append(marker)
			if marker != anchor:
				var tint := _driver_tint(index)
				draw_line(anchor, marker, MARKER_OUTLINE, 3.0, true)
				draw_line(anchor, marker, tint, 1.0, true)
				draw_circle(anchor, 1.5, tint, true, -1, true)
		var item_positions := markers.duplicate()
		for item in items:
			var role := int(item.w)
			var radius := 7.4 if role in [ItemCatalog.Role.RICOCHET, ItemCatalog.Role.SEEKER, ItemCatalog.Role.LEADER_SEEKER] else 6.0
			var inset := Vector2.ONE * (radius + 2.0)
			var anchor := _fit_point(Vector2(item.x, item.z)).clamp(inset, size - inset)
			var point := _item_position(anchor, item_positions, radius)
			item_positions.append(point)
			if point != anchor:
				draw_line(anchor, point, PAPER, 1.0, true)
			_draw_item(point, role, radius)
		for index in markers.size():
			if index != local_index:
				_draw_kart(index, markers[index], RIVAL_RADIUS)
		_draw_kart(local_index, local, LOCAL_RADIUS)
		if warned:
			draw_arc(local, 11.0, 0.0, TAU, 32, ShellAlert.DANGER, 2.0, true)

	func _draw_kart(index: int, point: Vector2, radius: float) -> void:
		var role := kart_items[index] if index < kart_items.size() else ItemCatalog.Role.NONE
		if role == ItemCatalog.Role.NONE:
			_draw_marker(point, radius, _driver_tint(index))
		else:
			_draw_item(point, role, 7.4)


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


class TrackBand extends Control:
	var retro := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if retro:
			draw_rect(Rect2(0, 0, w - h, h), GOLD)
			draw_rect(Rect2(w - h, 0, h, h * 0.5), GOLD)
			draw_rect(Rect2(0, h - 3, w - h, 3), Color("#b87633"))
			for index in 5:
				draw_rect(Rect2(w - h - 8 - index * 12, 2, 5, h - 5), Color("#fff2d163"))
			return
		var cut := minf(h * 0.55, 36.0)
		var shape := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w - cut, h), Vector2(0, h)])
		draw_colored_polygon(shape, GOLD)
		draw_polyline(PackedVector2Array([Vector2(0, h - 4), Vector2(w - cut + 2, h - 4)]),
			Color("#ba8133"), 2.0, true)
		for i in 3:
			var x := w - cut - 23.0 - float(i) * 13.0
			draw_line(Vector2(x + cut, 4), Vector2(x, h - 5), Color("#fff2d163"), 4.0, true)


func _track_band(parent: Control, bounds: Rect2) -> void:
	var band := TrackBand.new()
	band.retro = _retro
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = bounds.position
	band.size = bounds.size
	parent.add_child(band)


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
	_retro_heading_font.base_font = preload("res://ui/fonts/PixelifySans.ttf")
	_retro_heading_font.variation_opentype = {"wght": 700}
	_retro_heading_font.fallbacks = [_heading_font.base_font, symbols]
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
	if _page == "menu" and _portrait_menu != portrait and not is_instance_valid(_overlay):
		var focused := get_viewport().gui_get_focus_owner()
		_render_menu(str(focused.name) if focused else "")


func _layout_modal(safe: Rect2, portrait: bool) -> void:
	var ratio := 1.0
	if portrait:
		var padded := safe.size - Vector2.ONE * 32.0
		ratio = maxf(0.1, minf(padded.x / _modal_bounds.size.x, padded.y / _modal_bounds.size.y))
	_overlay.scale = Vector2.ONE * ratio
	_overlay.position = safe.get_center() - _modal_bounds.get_center() * ratio
	var shade := _overlay.get_node_or_null("Shade") as ColorRect
	if shade:
		shade.position = (_backdrop.position - _overlay.position) / ratio
		shade.size = _backdrop.size / ratio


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
	var states: Array[String]
	if node is Button:
		states = ["normal", "hover", "pressed", "disabled", "focus"]
	elif node is LineEdit:
		states = ["normal", "focus"]
	elif node is Panel:
		states = ["panel"]
	for state in states:
		if node.has_theme_stylebox_override(state):
			_install_style(node, state, _flat_style(node, state))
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
	if node is CircuitArtwork or node is Minimap or node is ShellAlert or node is TrackBand or node is StripeArtwork:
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


func _box(parent: Control, bounds: Rect2, color: Color, stroke := FRAME) -> Panel:
	var node := Panel.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.position = bounds.position
	node.size = bounds.size
	_install_style(node, "panel", _style(color, stroke))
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


func _button(parent: Control, value: String, bounds: Rect2, action: Callable, emphasized := false) -> Button:
	var node := Button.new()
	node.position = bounds.position
	node.size = bounds.size
	node.text = value
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if emphasized:
		_install_style(node, "normal", _button_style(GOLD, Color("#b7762b")))
		_install_style(node, "hover", _button_style(Color("#ffe197"), Color("#c88c43")))
		_install_style(node, "pressed", _button_style(Color("#eba943"), Color("#945c24"), true))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			node.add_theme_color_override(state, INK)
	else:
		# Selection pages customize this style instance without changing other buttons.
		_install_style(node, "normal", _theme.get_stylebox("normal", "Button").duplicate())
	node.pressed.connect(action)
	parent.add_child(node)
	return node


func _clear(page: String) -> void:
	var previous_page := _page
	if is_instance_valid(_overlay):
		_overlay.hide()
		_overlay.queue_free()
	if is_instance_valid(_content):
		_content.hide()
		_content.queue_free()
	_overlay = null
	_cancel_dialog = Callable()
	_previous_focus = null
	_banners.clear()
	_race_anchors.clear()
	_hud.clear()
	_minimaps.clear()
	_page = page
	_race_players = 0
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.size = SIZE
	_screen.add_child(_content)

	if page != "race":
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
		reveal.tween_property(_curtain, "modulate:a", 0.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal.tween_callback(_curtain.queue_free)
	_resize()


func _logo(parent: Control, x: float, y: float) -> void:
	for row in range(2):
		for col in range(4):
			if (row + col) % 2 == 0:
				_rect(parent, Rect2(x + col * 7 - row * 3, y + row * 7, 7, 7), GOLD)


func show_menu(titles: Array) -> void:
	_local_index = -1
	_titles = titles.duplicate()
	_track = clampi(_track, 0, maxi(0, _titles.size() - 1))
	if not Campus.is_course_selectable(_track):
		_track = 0
	_render_menu()


func _render_menu(focus_name := "") -> void:
	_portrait_menu = _safe_viewport().size.aspect() < 0.98
	_clear("menu")
	_page_surface = Control.new()
	_page_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_page_surface)
	_page_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := _screen.size
	var outer := 36.0 if _portrait_menu else 52.0
	_build_menu_header(frame, outer)
	var left := Control.new()
	left.position = Vector2(outer, 90)
	left.size = Vector2(568, 549)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_surface.add_child(left)
	var campus := _text(left, "CAMPUS", Rect2(0, 0, 258, 94), 78, PAPER, _heading_font)
	var circuit := _text(left, "CIRCUIT", Rect2(246, 0, 305, 94), 78, GOLD, _heading_font)
	circuit.set_meta("heading_position", 246.0)
	circuit.set_meta("retro_heading_position", 267.0)
	for title in [campus, circuit]:
		title.set_meta("retro_heading_pixels", 68)
		_set_display_heading(title)
		title.add_theme_color_override("font_shadow_color", Color("#102119"))
		title.add_theme_constant_override("shadow_offset_x", 2)
		title.add_theme_constant_override("shadow_offset_y", 5)
	_text(left, "Choose a course", Rect2(0, 104, 568, 29), 22, PAPER, _heading_font)
	var course_grid := GridContainer.new()
	course_grid.columns = 2
	course_grid.position = Vector2(0, 141)
	course_grid.size.x = 568
	course_grid.add_theme_constant_override("h_separation", 8)
	course_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(course_grid)
	var courses := range(_titles.size()).filter(Campus.is_course_selectable)
	for course: int in courses:
		var selected := course == _track
		var prefix := "✓  " if selected else ""
		var choice := _button(course_grid, prefix + str(_titles[course]), Rect2(), _choose_track.bind(course), selected)
		choice.name = "Course%d" % course
		choice.custom_minimum_size = Vector2(280, 41)
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state in ["normal", "hover", "pressed"]:
			var style := _flat_style(choice, state).duplicate() as StyleBoxFlat
			style.content_margin_left = 13
			_install_style(choice, state, style)
		choice.accessibility_name = "%s, selected" % _titles[course] if selected else str(_titles[course])

	var mode_y := 155.0 + maxi(2, ceili(courses.size() / 2.0)) * 47.0
	_text(left, "Play mode", Rect2(0, mode_y, 568, 27), 22, PAPER, _heading_font).name = "PlayModeLabel"
	var modes := _menu_row(left, Vector2(0, mode_y + 34))
	var mode_ids := [1, 2, 0]
	var mode_names := ["Solo", "Split screen", "LAN"]
	for index in mode_ids.size():
		var option := _menu_action(modes, mode_names[index], 47, _choose_players.bind(mode_ids[index]),
			_players == mode_ids[index])
		option.name = "Players%d" % mode_ids[index]
		option.accessibility_name = "%s, selected" % mode_names[index] if _players == mode_ids[index] else mode_names[index]
	var launch := _build_launch_row(left, mode_y + 109)
	_build_course_ticket(frame, outer)
	_build_menu_footer(frame, outer)

	var focus_target := _content.find_child(focus_name, true, false) as Button if not focus_name.is_empty() else launch
	if focus_target == null or focus_target.disabled:
		focus_target = _content.find_child("Players%d" % _players, true, false) as Button
	if focus_target:
		focus_target.grab_focus()


func _build_menu_header(frame: Vector2, outer: float) -> void:
	var header := HBoxContainer.new()
	header.position = Vector2(outer, 23)
	header.size = Vector2(frame.x - outer * 2, 45)
	header.add_theme_constant_override("separation", 12)
	_page_surface.add_child(header)
	var brand := Control.new()
	brand.custom_minimum_size = Vector2(232, 45)
	header.add_child(brand)
	_logo(brand, 2, 13)
	_text(brand, "Purdue  /  West Lafayette", Rect2(41, 0, 205, 45), 16, PAPER)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var handling := _button(header, "Handling", Rect2(), _show_handling.bind(false))
	handling.name = "MenuHandling"
	handling.custom_minimum_size = Vector2(126, 45)
	var graphics := _button(header, "Graphics", Rect2(), _show_graphics.bind(false))
	graphics.name = "MenuGraphics"
	graphics.custom_minimum_size = Vector2(126, 45)
	_rect(_page_surface, Rect2(outer, 81, frame.x - outer * 2, 1), FRAME)


func _menu_row(parent: Control, origin: Vector2) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.position = origin
	row.size.x = 568
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row


func _menu_action(row: HBoxContainer, title: String, height: int, action: Callable, selected := false) -> Button:
	var button := _button(row, title, Rect2(), action, selected)
	button.custom_minimum_size.y = height
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _build_launch_row(left: Control, y: float) -> Button:
	var row := _menu_row(left, Vector2(0, y))
	var launch: Button
	if _players == 0:
		launch = _menu_action(row, "Host race", 59, _host, true)
		_menu_action(row, "Host Grand Prix", 59, _grand_prix_menu).disabled = _titles.size() < 2
		_menu_action(row, "Join by address", 59, _join_dialog)
	else:
		launch = _menu_action(row, "Start race  →", 59, _start, true)
		if _players == 1:
			_menu_action(row, "Time trial", 59, _start_trial).disabled = _titles.is_empty()
		_menu_action(row, "Grand Prix", 59, _grand_prix_menu).disabled = _titles.size() < 2
	launch.disabled = _titles.is_empty()
	launch.name = "Launch"
	return launch


func _build_course_ticket(frame: Vector2, outer: float) -> void:
	var right := Control.new()
	right.position = Vector2(outer, 667) if _portrait_menu else Vector2(frame.x - outer - 568, 101)
	right.size = Vector2(568, 534)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_surface.add_child(right)
	var ticket_bounds := Rect2(0, 0, 568, 421)
	var ticket := _box(right, ticket_bounds, MAP_PAPER, Color("#252e22"))
	var paper_style := _flat_style(ticket, "panel")
	paper_style.set_border_width_all(3)
	paper_style.set_corner_radius_all(19)
	paper_style.shadow_color = Color("#101c14")
	paper_style.shadow_size = 3
	paper_style.shadow_offset = Vector2(0, 5)
	_text(ticket, "COURSE MAP", Rect2(23, 21, 322, 26), 16, Color("#42574a"))
	var course_name := str(_titles[_track]) if not _titles.is_empty() else "No courses available"
	var title := _text(ticket, course_name, Rect2(20, 49, 462, 58), 46, INK, _heading_font)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var laps := _box(ticket, Rect2(470, 24, 74, 62), GOLD, Color("#b7762b"))
	var lap_label := _text(laps, "3 LAPS", Rect2(3, 0, 68, 62), 20, INK, _heading_font)
	lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var artwork := CircuitArtwork.new()
	artwork.retro = _retro
	artwork.position = Vector2(20, 114)
	artwork.size = Vector2(528, 281)
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _track < _routes.size():
		artwork.route = _routes[_track]
	ticket.add_child(artwork)
	var options := _menu_row(right, Vector2(0, 449))
	_menu_action(options, "%dcc engine" % _selected_cc, 51, _show_engine_classes).name = "EngineClass"
	_menu_action(options, "Customize racer", 51, _show_drivers.bind(0)).name = "CustomizeRacer"
	if _players == 1 or _players == 2:
		_menu_action(options, "Battle modes", 51, _battle_menu).name = "BattleModes"


func _build_menu_footer(frame: Vector2, outer: float) -> void:
	var y := 1241.0 if _portrait_menu else 651.0
	var width := frame.x - outer * 2
	var footer := _box(_page_surface, Rect2(outer, y, width, 48 if not _portrait_menu else 62), GLASS)
	var p1 := "WASD or Arrows  Drive     Space  Drift     U  Use / hold item     C  Look back"
	var p2 := "Arrows  Drive     Shift  Drift     Enter  Use / hold item     /  Look back"
	var hint := p1
	if _players > 1:
		hint = "P1   " + p1.replace(" or Arrows", "")
	if _portrait_menu:
		_text(footer, hint, Rect2(12, 4, width - 24, 25), 15, PAPER)
		var second := "P2   " + p2 if _players > 1 else ("Same local network  ·  UDP 24680" if _players == 0 else "M  Toggle music")
		_text(footer, second, Rect2(12, 32, width - 24, 25), 15, MUTED)
	else:
		_text(footer, hint, Rect2(15, 0, 565, 48), 15, PAPER)
		var second := "P2   " + p2 if _players > 1 else ("Same local network  ·  UDP 24680" if _players == 0 else "M  Toggle music")
		var note := _text(footer, second, Rect2(572, 0, width - 587, 48), 15, MUTED)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func set_selected_engine_class(cc: int) -> void:
	_selected_cc = cc


func set_race_engine_class(cc: int) -> void:
	_race_cc = cc


func _show_engine_classes() -> void:
	_modal("ENGINE CLASS", hide_pause, Rect2(395, 105, 490, 510))
	for index in EngineClass.PACE.size():
		var cc: int = EngineClass.PACE.keys()[index]
		var label := "%dcc   ·   %d%% speed" % [cc, roundi(EngineClass.multiplier(cc) * 100.0)]
		var option := _button(_overlay, label, Rect2(430, 203 + 60 * index, 420, 46),
			_pick_engine_class.bind(cc), cc == _selected_cc)
		if cc == _selected_cc:
			option.grab_focus()
	_button(_overlay, "BACK", Rect2(680, 537, 170, 40), hide_pause)


func _pick_engine_class(cc: int) -> void:
	engine_class_requested.emit(cc)
	hide_pause()
	_render_menu("EngineClass")


func set_selected_track(course: int) -> void:
	_track = clampi(course, 0, maxi(0, _titles.size() - 1))


func _choose_track(course: int) -> void:
	set_selected_track(course)
	_render_menu("Course%d" % course)


func _choose_players(players: int) -> void:
	_players = players
	_render_menu("Players%d" % players)


func set_racer_selection(drivers: PackedInt32Array, chassis: PackedInt32Array, paints: PackedInt32Array) -> void:
	_selected_drivers = drivers.duplicate()
	_selected_karts = chassis.duplicate()
	_selected_paints = paints.duplicate()


func _show_drivers(slot: int) -> void:
	RacerSelect.new().populate(self, slot)


func _start() -> void:
	start_requested.emit(_track, _players)

func _start_trial() -> void:
	time_trial_requested.emit(_track)

func _grand_prix_menu() -> void:
	_modal("GRAND PRIX", hide_pause)
	_text(_overlay, "RACE ORDER", Rect2(420, 257, 440, 22), 15, MUTED, _label_font)
	var lineup := PackedStringArray()
	for course in Campus.prix_lineup(_track, _titles.size()):
		lineup.append("%d.  %s" % [lineup.size() + 1, _titles[course]])
	var courses := _text(_overlay, "\n".join(lineup), Rect2(420, 282, 440, 78), 21, PAPER, _heading_font)
	courses.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text(_overlay, "3 laps per race · 12 to 1 points by finish order", Rect2(420, 374, 440, 34), 17, MUTED)
	var start := _button(_overlay, "HOST GRAND PRIX" if _players == 0 else "START GRAND PRIX",
		Rect2(419, 453, 270, 52), _start_championship, true)
	_button(_overlay, "BACK", Rect2(700, 453, 161, 52), hide_pause)
	start.grab_focus()


func _start_championship() -> void:
	hide_pause()
	if _players == 0:
		host_grand_prix_requested.emit(_track)
	else:
		championship_requested.emit(_track, _players)


func _host() -> void:
	host_requested.emit(_track)


func _battle_menu() -> void:
	_modal("", hide_pause)
	_text(_overlay, "BATTLE MODES", Rect2(417, 177, 446, 44), 42, GOLD, _heading_font)
	_text(_overlay, BattleArena.TITLE, Rect2(417, 220, 446, 23), 16, MUTED)
	var titles := ["Pennant Survival", "Checkpoint Sprint", "Token Rally"]
	var details := ["Land hits and protect your shields", "Cross gates in order to score", "Collect gold tokens before time runs out"]
	for mode in titles.size():
		var y := 245 + mode * 70
		var button := _button(_overlay, titles[mode], Rect2(417, y, 446, 39), _launch_battle.bind(mode), mode == 0)
		_text(_overlay, details[mode], Rect2(422, y + 38, 435, 22), 15, MUTED)
		if mode == 0:
			button.grab_focus()
	_button(_overlay, "BACK", Rect2(417, 455, 446, 42), hide_pause)


func _launch_battle(mode: int) -> void:
	hide_pause()
	battle_requested.emit(mode, _players)


func _join_dialog() -> void:
	_modal("JOIN LAN RACE", hide_pause)
	_text(_overlay, "HOST IP ADDRESS", Rect2(419, 265, 442, 24), 15, GOLD, _label_font)
	var address := LineEdit.new()
	address.position = Vector2(419, 295)
	address.size = Vector2(442, 47)
	address.text = _address
	address.placeholder_text = "For example, 192.168.1.20"
	address.add_theme_font_override("font", _body_font)
	address.add_theme_font_size_override("font_size", 21)
	_install_style(address, "normal", _style(INK, FRAME))
	var focus := _style(Color.TRANSPARENT, GOLD)
	focus.set_border_width_all(2)
	_install_style(address, "focus", focus)
	_overlay.add_child(address)
	var join := _button(_overlay, "JOIN RACE   →", Rect2(419, 373, 268, 52), _join.bind(address), true)
	join.disabled = address.text.strip_edges().is_empty()
	address.text_changed.connect(func(value: String): join.disabled = value.strip_edges().is_empty())
	address.text_submitted.connect(func(_value: String): _join(address))
	_button(_overlay, "BACK", Rect2(700, 373, 161, 52), hide_pause)
	_text(_overlay, "Connect both computers to the same local network.", Rect2(419, 472, 442, 34), 15, MUTED)
	address.grab_focus()
	address.caret_column = address.text.length()


func _join(address: LineEdit) -> void:
	var value := address.text.strip_edges()
	if value.is_empty():
		return
	_address = value
	join_requested.emit(value)


func show_network_status(message: String, failed := false) -> void:
	_modal("CONNECTION ERROR" if failed else "LAN MULTIPLAYER", _cancel_network)
	var detail := _text(_overlay, message, Rect2(419, 273, 442, 130), 22)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cancel := _button(_overlay, "BACK" if failed else "CANCEL", Rect2(419, 449, 442, 52), _cancel_network)
	cancel.grab_focus()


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
	var viewport_size := Vector2(SIZE.x, SIZE.y / players)
	for player in players:
		var origin := Vector2(0, player * viewport_size.y)
		var bounds := Rect2(origin, viewport_size)
		var effects := _effects(_content, bounds)
		_anchor_race(effects, player, Vector2.ZERO, true)
		_build_hud(player, players, bounds, effects, time_trial, battle_mode)
		var banner_y := origin.y + 0.44 * viewport_size.y - 53
		var message := _text(_content, "", Rect2(origin.x, banner_y, viewport_size.x, 106),
			80 if players == 1 else 62, GOLD, _heading_font)
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.add_theme_color_override("font_outline_color", INK)
		message.add_theme_constant_override("outline_size", 12)
		message.pivot_offset = message.size / 2.0
		_banners.append(message)
		_anchor_race(message, player, Vector2(0.5, 0.44))
	_resize()


func _anchor_race(node: Control, player: int, anchor: Vector2, fill_view := false) -> void:
	_race_anchors.append({
		"node": node, "player": player, "anchor": anchor,
		"position": node.position, "fill_view": fill_view,
	})


func _layout_race(safe: Rect2) -> void:
	if _race_players == 0:
		return
	var fitting := _screen.scale.x
	var safe_frame := Rect2((safe.position - _screen.position) / fitting, safe.size / fitting)
	var divisions := Vector2(1, _race_players)
	var base_size := SIZE / divisions
	var actual_size := _backdrop.size / divisions
	var divider := _content.get_node_or_null("Divider") as ColorRect
	if divider:
		divider.position = Vector2(_backdrop.position.x, _backdrop.get_center().y - 1.0)
		divider.size = Vector2(_backdrop.size.x, 2)
	for entry in _race_anchors:
		var player: int = entry.player
		var cell := Vector2(0, player)
		var base := Rect2(cell * base_size, base_size)
		var actual := Rect2(_backdrop.position + cell * actual_size, actual_size)
		var critical := actual.intersection(safe_frame)
		if not critical.has_area():
			critical = actual
		var node: Control = entry.node
		if entry.fill_view:
			node.position = actual.position
			node.size = actual.size
		else:
			node.position = entry.position + critical.position - base.position + (critical.size - base.size) * entry.anchor


func _build_hud(player: int, players: int, viewport: Rect2, effects: RaceEffects, time_trial: bool, battle_mode: int) -> void:
	var split := players > 1
	var left := viewport.position.x
	var right := viewport.end.x
	var center := viewport.get_center().x
	var top := viewport.position.y
	var bottom := viewport.end.y
	var identity := _local_index if _local_index >= 0 else player
	var tint: Color = PLAYER_TINTS[identity]
	var translucent := Color("#1c2e27f2")
	var standings_width := 190.0 if split else 242.0
	var standings_bounds := Rect2(left + 16, bottom - 54, standings_width, 41) if split else Rect2(25, bottom - 85, standings_width, 62)
	if time_trial:
		standings_bounds.size.x = 88.0
	var standings := _box(_content, standings_bounds, translucent)
	_anchor_race(standings, player, Vector2(0, 1))
	var column := 0 if time_trial else (121 if split else 151)
	var inset := 11
	var value_y := 17 if split else 22
	var value_height := 21 if split else 35
	var heading_y := 2 if split else 5
	var place_width := maxf(0, column - inset)
	_box(standings, Rect2(5, standings_bounds.size.y - 5, standings_bounds.size.x - 10, 4), tint, tint)
	var place_heading := _text(standings, "P%d  ·  POSITION" % (identity + 1),
		Rect2(inset, heading_y, place_width, 16), 13 if split else 15, tint, _label_font)
	var place := _text(standings, "1ST", Rect2(inset, value_y - 2, place_width, value_height),
		19 if split else 30, PAPER, _heading_font)
	place_heading.visible = not time_trial
	place.visible = not time_trial
	if not time_trial:
		_rect(standings, Rect2(column, 7, 1, standings_bounds.size.y - 14), FRAME)
	var stat_title := "LAP" if battle_mode < 0 else ("SHIELD" if battle_mode == 0 else "SCORE")
	var lap_bounds := Rect2(column + inset, value_y, standings_bounds.size.x - column - inset, value_height)
	_text(standings, stat_title, Rect2(column + inset, heading_y, 58, 16), 13 if split else 15, tint, _label_font)
	var lap := _text(standings, "1 / 3", lap_bounds, 17 if split else 24)

	var coin_count: Label
	if battle_mode < 0:
		var coin_bounds := Rect2(standings_bounds.end.x + 8.0, standings_bounds.position.y,
			86.0 if split else 110.0, standings_bounds.size.y)
		var coin_panel := _box(_content, coin_bounds, translucent)
		_anchor_race(coin_panel, player, Vector2(0, 1))
		var coin_icon := TextureRect.new()
		_set_item_icon(coin_icon, ItemCatalog.Role.TOKEN)
		coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin_icon.position = Vector2(5, 7) if split else Vector2(7, 12)
		coin_icon.size = Vector2.ONE * (29.0 if split else 37.0)
		coin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin_panel.add_child(coin_icon)
		var coin_text_x := 37.0 if split else 48.0
		_text(coin_panel, "COINS", Rect2(coin_text_x, heading_y, 58, 16), 13 if split else 15, GOLD, _label_font)
		coin_count = _text(coin_panel, "00 / 10",
			Rect2(coin_text_x, value_y, coin_bounds.size.x - coin_text_x, value_height),
			14 if split else 16, PAPER, _label_font)

	var time_bounds := Rect2(right - 178, top + 12, 162, 43) if split else Rect2(1053, top + 20, 202, 55)
	var clock := _box(_content, time_bounds, translucent)
	_anchor_race(clock, player, Vector2(1, 0))
	var time_heading := _text(clock, "%dcc   ·   TIME" % _race_cc, Rect2(inset, heading_y, time_bounds.size.x - inset * 2, 16),
		13 if split else 15, tint, _label_font)
	var time := _text(clock, "0:00.000", Rect2(inset, value_y, time_bounds.size.x - inset * 2, 24 if split else 29),
		19 if split else 25, PAPER, _label_font)
	time_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var trial_split: Label
	if time_trial:
		var bounds := Rect2(time_bounds.end.x - 258.0, time_bounds.end.y + 3.0, 258.0, 26.0)
		trial_split = _text(_content, "", bounds, 17, BOOST, _heading_font)
		_anchor_race(trial_split, player, Vector2(1, 0))
		trial_split.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		trial_split.add_theme_constant_override("outline_size", 6)
		trial_split.add_theme_color_override("font_outline_color", INK)

	var item_bounds := Rect2(left + 16, top + 12, 65, 65) if split else Rect2(25, top + 20, 94, 94)
	var reserve_size := 51.0 if split else 70.0
	var reserve_bounds := Rect2(item_bounds.end.x + 7.0, item_bounds.position.y + 4.0, reserve_size, reserve_size)
	var item := _item_slot(item_bounds, tint, true, split)
	var reserve := _item_slot(reserve_bounds, tint, false, split)
	var item_status := _text(_content, "", Rect2(item_bounds.position.x, item_bounds.end.y + 5, 375, 23),
		15 if split else 18, GOLD, _heading_font)
	for node: Control in [item.panel, reserve.panel, item_status]:
		_anchor_race(node, player, Vector2.ZERO)
	item_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item_status.add_theme_constant_override("outline_size", 6)
	item_status.add_theme_color_override("font_outline_color", INK)

	var speed_bounds := Rect2(right - 130, bottom - 54, 114, 41) if split else Rect2(1102, bottom - 85, 153, 62)
	var speed_panel := _box(_content, speed_bounds, translucent)
	_anchor_race(speed_panel, player, Vector2.ONE)
	var speed := _text(speed_panel, "0", Rect2(5, 1, 58, 36) if split else Rect2(10, 4, 90, 49),
		27 if split else 39, PAPER, _heading_font)
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_text(speed_panel, "KM/H", Rect2(70, 4, 40, 34) if split else Rect2(105, 18, 45, 30), 14, tint, _label_font)
	var gauge := _rect(speed_panel, Rect2(6, speed_bounds.size.y - 7, 0, 4), tint)
	var pace_label := _text(_content, "", Rect2(speed_bounds.position.x - 26, speed_bounds.position.y - 28, speed_bounds.size.x + 26, 26),
		16 if split else 17, BOOST, _heading_font)
	_anchor_race(pace_label, player, Vector2.ONE)
	pace_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pace_label.add_theme_constant_override("outline_size", 6)
	pace_label.add_theme_color_override("font_outline_color", INK)

	var notice_bounds := Rect2(center - 190, bottom - 47, 380, 34) if split else Rect2(430, bottom - 76, 420, 53)
	var notice_panel := _box(_content, notice_bounds, translucent)
	_anchor_race(notice_panel, player, Vector2(0.5, 1))
	notice_panel.pivot_offset = notice_bounds.size / 2.0
	_box(notice_panel, Rect2(7, 3, notice_bounds.size.x - 14, 4), tint, tint)
	var notice_label := _text(notice_panel, "", Rect2(10, 3, notice_bounds.size.x - 20, notice_bounds.size.y - 5),
		19 if split else 22, tint, _heading_font)
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var notice_timer := Timer.new()
	notice_timer.one_shot = true
	notice_timer.wait_time = 1.6
	notice_timer.timeout.connect(notice_panel.hide)
	notice_panel.add_child(notice_timer)
	notice_panel.hide()
	var lane_panel := _box(_content, Rect2(center - 83, top + (14 if split else 22), 166, 34), translucent, BOOST)
	var lane_label := _text(lane_panel, "", Rect2(5, 0, 156, 34), 16 if split else 18, BOOST, _heading_font)
	lane_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_race(lane_panel, player, Vector2(0.5, 0))
	lane_panel.hide()
	var shell_alert := ShellAlert.new()
	shell_alert.retro = _retro
	if _retro:
		shell_alert.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shell_alert.size = Vector2.ONE * (42 if split else 54)
	shell_alert.position = Vector2(center - shell_alert.size.x / 2.0, notice_bounds.position.y - shell_alert.size.y - 5.0)
	shell_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell_alert.hide()
	_content.add_child(shell_alert)
	_anchor_race(shell_alert, player, Vector2(0.5, 1.0))
	_hud.append({
		"place": place, "lap": lap, "time": time, "item": item, "reserve": reserve, "speed": speed,
		"place_heading": place_heading,
		"time_heading": time_heading, "trial_split": trial_split,
		"coins": coin_count,
		"item_status": item_status,
		"shell_alert": shell_alert,
		"gauge_width": speed_bounds.size.x - 12,
		"gauge": gauge, "notice_panel": notice_panel, "notice_label": notice_label,
		"notice_timer": notice_timer, "effects": effects, "pace_label": pace_label,
		"lane_panel": lane_panel, "lane_label": lane_label,
		"tint": tint, "finished": false, "clock_bounds": time_bounds, "item_bounds": item_bounds
	})

	var map_bounds := Rect2(right - 160, bottom - 166, 144, 80) if split else Rect2(1040, bottom - 259, 215, 139)
	var map_panel := _box(_content, map_bounds, Color("#192b23cb"))
	_anchor_race(map_panel, player, Vector2.ONE)
	var minimap := Minimap.new()
	minimap.retro = _retro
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


func _item_slot(bounds: Rect2, tint: Color, active: bool, split: bool) -> Dictionary:
	var edge := Color(tint, 0.88) if active else Color(tint, 0.50)
	var panel := _box(_content, bounds, GLASS, edge)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var bezel := _style(GLASS, edge)
	bezel.corner_radius_top_left = 18 if split else 24
	bezel.corner_radius_bottom_right = bezel.corner_radius_top_left
	bezel.border_width_left = 3 if active else 1
	_install_style(panel, "panel", bezel)

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(9, 2)
	icon.size = Vector2.ONE * (bounds.size.x - 18.0)
	icon.pivot_offset = icon.size / 2.0
	panel.add_child(icon)

	var badge_width := 25.0 if split else 31.0
	var badge_height := 16.0 if split else 20.0
	var badge := _box(panel, Rect2(bounds.size.x - badge_width - 4, 4, badge_width, badge_height), INK, edge)
	var count := _text(badge, "", Rect2(0, 0, badge_width, badge_height), 11 if split else 14, PAPER, _heading_font)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.hide()
	var timer_badge := _box(panel, Rect2(4, 4, badge_width, badge_height), INK, edge)
	var timer := _text(timer_badge, "", Rect2(0, 0, badge_width, badge_height), 11 if split else 14, GOLD, _heading_font)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_badge.hide()
	var caption_bounds := Rect2(4, bounds.size.y - 21, bounds.size.x - 8, 15)
	var caption := _text(panel, "ITEM" if active else "NEXT", caption_bounds,
		12 if split else 13, tint if active else MUTED, _label_font)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var empty_key := _box(panel, Rect2(0, 0, 54 if split else 61, 25 if split else 30),
		Color("#1c2e27c9"), Color(tint, 0.61))
	var empty_style := _flat_style(empty_key, "panel")
	empty_style.set_corner_radius_all(8)
	var empty_caption := _text(empty_key, caption.text, Rect2(Vector2.ZERO, empty_key.size),
		12 if split else 13, tint, _label_font)
	empty_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var slot := {"panel": panel, "icon": icon, "badge": badge, "count": count, "caption": caption,
		"timer_badge": timer_badge, "timer": timer, "active": active, "empty_key": empty_key,
		"empty_caption": empty_caption, "bezel": bezel, "id": "", "tween": null}
	_style_item_slot(slot, false)
	return slot


func _style_item_slot(slot: Dictionary, filled: bool) -> void:
	slot.panel.visible = filled or slot.active
	slot.bezel.draw_center = filled
	slot.bezel.set_border_width_all(2 if filled else 0)
	slot.bezel.border_width_left = 3 if filled and slot.active else slot.bezel.border_width_left
	slot.caption.visible = filled
	slot.empty_key.visible = slot.active and not filled
	slot.panel.mouse_filter = Control.MOUSE_FILTER_PASS if filled else Control.MOUSE_FILTER_IGNORE


func _update_item_slot(slot: Dictionary, item: String, charges: int, use_time := 0.0) -> void:
	if slot.id != item:
		slot.id = item
		var role := ItemCatalog.get_role(item)
		var icon: TextureRect = slot.icon
		if slot.tween != null:
			slot.tween.kill()
		_set_item_icon(icon, role, item)
		_style_item_slot(slot, icon.texture != null)
		slot.panel.tooltip_text = "" if role == ItemCatalog.Role.NONE else (
			ItemCatalog.get_display_name(item) + "\n" + ItemCatalog.get_description(item))
		if icon.texture != null:
			icon.scale = Vector2.ONE * 0.8
			var tween := icon.create_tween()
			tween.tween_property(icon, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			slot.tween = tween
	slot.badge.visible = charges > 1 and slot.icon.texture != null
	if slot.badge.visible:
		slot.count.text = "×%d" % charges
	slot.timer_badge.visible = use_time > 0.0 and slot.icon.texture != null
	if slot.timer_badge.visible:
		slot.timer.text = "%ds" % ceili(use_time)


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
		var fields := _hud[player]
		fields.item.caption.text = value
		fields.item.empty_caption.text = value


func show_shell_warning(player: int, kind: int) -> void:
	if player < 0 or player >= _hud.size():
		return
	_hud[player].shell_alert.set_kind(kind)
	var minimap := _minimaps[player]
	if minimap.warned != (kind >= 0):
		minimap.warned = kind >= 0
		minimap.queue_redraw()


func show_item_status(player: int, guard: float, obscured: float, stagger: float,
		timers := Vector4.ZERO, pace := 1.0, lightning := 0.0, trailing := false) -> void:
	if player < 0 or player >= _hud.size():
		return
	var fields := _hud[player]
	var indicators := PackedStringArray()
	if trailing:
		indicators.append("TRAILING")
	if fields.item.get("trailing", false) != trailing:
		fields.item.trailing = trailing
		var edge := _flat_style(fields.item.panel, "panel")
		edge.border_color = BOOST if trailing else Color(fields.tint, 0.88)
	if timers.y > 0.0:
		indicators.append("SUPER STAR %ds" % ceili(timers.y / pace))
	if timers.w > 0.0:
		indicators.append("BULLET BILL %ds" % ceili(timers.w))
	if guard > 0.0 and timers.y <= 0.0 and timers.w <= 0.0:
		indicators.append("PROTECTED %ds" % ceili(guard / pace))
	if timers.z > 0.0:
		indicators.append("PIRANHA PLANT %ds" % ceili(timers.z / pace))
	if lightning > 0.0:
		indicators.append("SHRUNK %ds" % ceili(lightning / pace))
	elif stagger > 0.0:
		indicators.append("RECOVERING")
	if obscured > 0.0:
		indicators.append(ItemCatalog.get_display_name("Chalk Cloud").to_upper())
	fields.item_status.text = "  ·  ".join(indicators)
	fields.effects.show_obscured(obscured)


func show_boost_lane(player: int, cue: Vector2i) -> void:
	var fields := _hud[player]
	fields.lane_panel.visible = cue.x >= 0
	if cue.x >= 0:
		# Lane 1 lies along the kart's positive lateral axis (left in the chase view).
		fields.lane_label.text = "◀  BOOST   %d m" % cue.y if cue.x == 1 else "BOOST   %d m  ▶" % cue.y


func show_flight(player: int, gliding: bool) -> void:
	var label: Label = _hud[player].pace_label
	label.text = "GLIDING" if gliding else "AIRBORNE"
	label.add_theme_color_override("font_color", BOOST)


func show_battle_stats(player: int, mode: int, points: int, shields: int, remaining: float, rank: int) -> void:
	var fields := _hud[player]
	fields.place.text = "#%d · %d" % [rank, points] if mode == 0 else "#%d" % rank
	fields.lap.text = str(shields if mode == 0 else points)
	var seconds := ceili(remaining)
	fields.time.text = "%d:%02d" % [seconds / 60, seconds % 60]


static func _ordinal(place: int) -> String:
	var suffix := "TH"
	if place % 100 < 11 or place % 100 > 13:
		match place % 10:
			1: suffix = "ST"
			2: suffix = "ND"
			3: suffix = "RD"
	return "%d%s" % [place, suffix]


func update_hud(player: int, lap: int, speed: float, place: int, item: String, elapsed: float,
		boost_time: float = 0.0, drifting := false, drift_charge := 0.0, reserve_item := "", charges := 0, coins := 0,
		draft_charge := 0.0, item_use_time := 0.0) -> void:
	if player < 0 or player >= _hud.size():
		return
	var fields := _hud[player]
	fields.place.text = _ordinal(place)
	fields.lap.text = "%d / 3" % clampi(lap, 1, 3)
	if fields.coins != null:
		fields.coins.text = "%02d / %d" % [coins, Kart.MAX_COINS]
	var millis := int(maxf(elapsed, 0.0) * 1000.0)
	fields.time.text = "%d:%02d.%03d" % [millis / 60000, (millis / 1000) % 60, millis % 1000]
	_update_item_slot(fields.item, item, charges, item_use_time)
	_update_item_slot(fields.reserve, reserve_item, ItemCatalog.get_charges(reserve_item))
	fields.speed.text = str(roundi(absf(speed)))
	var active := not bool(fields.finished)
	var boosting := active and boost_time > 0.0
	var label := "BOOST" if boosting else ""
	var tint: Color = BOOST if boosting else fields.tint
	var gauge := absf(speed) / 145.0
	if active and drifting:
		if drift_charge >= Kart.FULL_DRIFT_CHARGE:
			label = "FULL CHARGE"
			tint = Kart.FULL_DRIFT_TINT
		elif drift_charge >= Kart.MIN_DRIFT_CHARGE:
			label = "BOOST READY"
			tint = Kart.READY_DRIFT_TINT
		else:
			label = "DRIFT"
			tint = Kart.DRIFT_TINT
		gauge = drift_charge / Kart.FULL_DRIFT_CHARGE
	elif active and not boosting and draft_charge > 0.0:
		label = "SLIPSTREAM"
		tint = BOOST
		gauge = draft_charge / Kart.DRAFT_CHARGE_TIME
	fields.pace_label.text = label
	fields.pace_label.add_theme_color_override("font_color", tint)
	fields.gauge.color = tint
	fields.gauge.size.x = fields.gauge_width * clampf(gauge, 0.0, 1.0)
	fields.effects.show_boost(boost_time if boosting else 0.0)


func notice(screen_index: int, value: String) -> void:
	if screen_index < 0 or screen_index >= _hud.size():
		return
	var fields := _hud[screen_index]
	var panel: Control = fields.notice_panel
	if panel.visible and fields.notice_label.text == "FINAL LAP" and fields.notice_timer.time_left > 0.65 \
			and not value.is_empty() and value != "FINISHED":
		return
	var prior: Variant = panel.get_meta("notice_tween", false)
	if prior is Tween and prior.is_valid():
		prior.kill()
	if value.is_empty():
		fields.notice_timer.stop()
		panel.hide()
		return
	fields.notice_label.text = value
	var final_lap := value == "FINAL LAP"
	fields.notice_label.add_theme_color_override("font_color", GOLD if final_lap else fields.tint)
	panel.scale = Vector2.ONE * (0.80 if final_lap else 0.93)
	panel.modulate.a = 0.65
	panel.show()
	var reveal := panel.create_tween().set_parallel()
	panel.set_meta("notice_tween", reveal)
	reveal.tween_property(panel, "scale", Vector2.ONE, 0.34 if final_lap else 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	reveal.tween_property(panel, "modulate:a", 1.0, 0.14)
	if final_lap:
		fields.effects.announce_final_lap()
	if value == "FINISHED":
		fields.finished = true
		fields.pace_label.text = ""
		fields.gauge.color = fields.tint
		fields.effects.celebrate()
		fields.effects.show_boost(0.0)
		fields.notice_timer.stop()
	else:
		fields.notice_timer.start()


func banner(value: String) -> void:
	for message in _banners:
		if message.text == value:
			continue
		message.text = value
		message.add_theme_color_override("font_color", BOOST if value == "GO!" else GOLD)
		var prior: Variant = message.get_meta("banner_tween", false)
		if prior is Tween and prior.is_valid():
			prior.kill()
		message.scale = Vector2.ONE
		if not value.is_empty():
			message.scale = Vector2.ONE * 1.22
			var pulse := message.create_tween()
			message.set_meta("banner_tween", pulse)
			pulse.tween_property(message, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _layout_fps_counter(safe: Rect2) -> void:
	var safe_top_right := (Vector2(safe.end.x, safe.position.y) - _screen.position) / _screen.scale
	var corner := safe_top_right + Vector2(-8, 2)
	if _page == "race" and not _hud.is_empty():
		# Share the top-right corner with the race clock without covering it.
		var clock: Control = _hud[1 if _hud.size() == 4 else 0].time.get_parent()
		corner = clock.position + Vector2(-8, (clock.size.y - _fps_counter.size.y) / 2.0)
	_fps_counter.position = corner - Vector2(_fps_counter.size.x, 0)


func _process(delta: float) -> void:
	_fps_refresh -= delta
	if _fps_refresh <= 0.0:
		_fps_counter.text = "%d FPS" % Engine.get_frames_per_second()
		_fps_refresh = 0.25


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F3 and event.pressed and not event.echo:
		_fps_counter.visible = not _fps_counter.visible
		set_process(_fps_counter.visible)
		if _fps_counter.visible:
			_fps_refresh = 0.0
			_process(0.0)
		get_viewport().set_input_as_handled()
		return
	if not _cancel_dialog.is_valid():
		return
	var controller_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed
	if event.is_action_pressed("ui_cancel") or controller_back:
		get_viewport().set_input_as_handled()
		_cancel_dialog.call()


func _modal(title: String, cancel := Callable(), bounds := Rect2(384, 156, 512, 408)) -> void:
	hide_pause(false)
	_cancel_dialog = cancel
	_previous_focus = get_viewport().gui_get_focus_owner()
	_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_overlay = Control.new()
	_overlay.size = SIZE
	_modal_bounds = bounds
	_screen.add_child(_overlay)
	var shade := _rect(_overlay, _backdrop, Color("#0a1913b8"))
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_resize()
	var frame := _box(_overlay, bounds, PANEL, Color("#a7b89c"))
	var frame_style := _flat_style(frame, "panel")
	frame_style.set_corner_radius_all(20)
	frame_style.set_border_width_all(3)
	frame_style.shadow_color = Color("#091510cc")
	frame_style.shadow_size = 5
	frame_style.shadow_offset = Vector2(0, 7)
	_track_band(_overlay, Rect2(bounds.position + Vector2(19, 9), Vector2(118, 12)))
	if not title.is_empty():
		_text(_overlay, title, Rect2(bounds.position + Vector2(35, 22), Vector2(bounds.size.x - 70, 66)),
			42, GOLD, _heading_font)


func show_pause(focus_name := "") -> void:
	if _page != "race" or is_instance_valid(_overlay):
		return
	var online := _local_index >= 0
	_modal("ONLINE RACE" if online else "RACE PAUSED", _resume)
	var resume := _button(_overlay, "RESUME RACE", Rect2(419, 245, 442, 49), _resume, true)
	if not online:
		_button(_overlay, "RESTART RACE", Rect2(419, 303, 442, 49), _restart)
	_button(_overlay, "GRAPHICS", Rect2(419, 303 if online else 361, 442, 49), _show_graphics.bind(true)).name = "PauseGraphics"
	_button(_overlay, "HANDLING", Rect2(419, 361 if online else 419, 442, 49), _show_handling.bind(true)).name = "PauseHandling"
	_button(_overlay, "LEAVE RACE" if online else "MAIN MENU", Rect2(419, 419 if online else 477, 442, 49), _menu)
	var focus_target := _overlay.get_node_or_null(focus_name) as Control if not focus_name.is_empty() else resume
	focus_target.grab_focus()


func set_handling(value: Vector3) -> void:
	_handling = value
	for i in _handling_readouts.size():
		if is_instance_valid(_handling_readouts[i]):
			_handling_readouts[i].text = "%d%%" % roundi(value[i] * 100.0)


func _show_handling(from_pause: bool) -> void:
	_handling_returns_to_pause = from_pause
	_modal("HANDLING", _close_handling, Rect2(310, 146, 660, 428))
	_handling_readouts.clear()
	var labels := ["Steering speed", "Drift turn speed", "Drift speed retention"]
	var descriptions := ["How quickly the kart turns under normal steering",
		"How quickly the drift arc tightens or widens", "How much speed you carry through a slide"]
	var first: Button
	for i in labels.size():
		var y := 236 + i * 73
		_text(_overlay, labels[i], Rect2(344, y, 330, 27), 21, PAPER)
		_text(_overlay, descriptions[i], Rect2(344, y + 25, 345, 21), 14, MUTED)
		var decrease := _button(_overlay, "−", Rect2(703, y + 4, 50, 39), _adjust_handling.bind(i, -0.1))
		if i == 0:
			first = decrease
		var readout := _text(_overlay, "", Rect2(757, y + 4, 97, 39), 22, GOLD, _label_font)
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_handling_readouts.append(readout)
		_button(_overlay, "+", Rect2(858, y + 4, 50, 39), _adjust_handling.bind(i, 0.1))
	_button(_overlay, "DEFAULTS", Rect2(344, 509, 155, 40), handling_requested.emit.bind(Vector3.ONE))
	_button(_overlay, "BACK", Rect2(768, 509, 140, 40), _close_handling)
	set_handling(_handling)
	first.grab_focus()


func _adjust_handling(axis: int, amount: float) -> void:
	var adjusted := _handling
	adjusted[axis] = clampf(snappedf(adjusted[axis] + amount, 0.1), Kart.MIN_HANDLING_SCALE, Kart.MAX_HANDLING_SCALE)
	handling_requested.emit(adjusted)


func _close_handling() -> void:
	hide_pause()
	if _handling_returns_to_pause:
		show_pause("PauseHandling")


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


func _show_graphics(from_pause: bool, focus_key := "") -> void:
	_graphics_returns_to_pause = from_pause
	var pixelated := _graphics_quality == GraphicsQuality.KYLE
	var top := 184 if pixelated else 72
	_modal("GRAPHICS", _close_graphics, Rect2(202, top, 876, 352 if pixelated else 576))
	var x := 237
	var widths := [130, 103, 76, 78, 228, 151]
	for quality: int in [GraphicsQuality.KYLE, GraphicsQuality.PERFORMANCE, GraphicsQuality.BALANCED,
			GraphicsQuality.HIGH, GraphicsQuality.ULTRA, GraphicsQuality.RETRO]:
		var selected := quality == _graphics_quality
		var caption: String = GRAPHICS_NAMES[quality]
		var width: int = widths[quality]
		var row := _button(_overlay, caption, Rect2(x, top + 89, width, 40), _choose_graphics.bind(quality), selected)
		x += width + 8
		row.tooltip_text = GRAPHICS_DESCRIPTIONS[quality]
		if selected and _graphics_custom:
			row.tooltip_text += " Custom settings are active. Select again to reset."
		if selected and focus_key.is_empty():
			row.grab_focus()
	if pixelated:
		_box(_overlay, Rect2(237, 333, 806, 113), GLASS)
		_text(_overlay, GRAPHICS_DESCRIPTIONS[GraphicsQuality.KYLE], Rect2(255, 347, 770, 40), 24, PAPER, _heading_font)
		_text(_overlay, "Simplified lighting and skies reduce the load on integrated graphics.",
			Rect2(255, 391, 770, 35), 17, MUTED)
		_button(_overlay, "Back", Rect2(873, 466, 170, 40), _close_graphics)
		return
	for index in GRAPHICS_FEATURES.size():
		var feature: Array = GRAPHICS_FEATURES[index]
		var key: String = feature[0]
		var supported: bool = _graphics_supported.get(key, false)
		var enabled: bool = _graphics_features.get(key, false)
		var state := ("ON" if enabled else "OFF") if supported else "UNAVAILABLE"
		var column := index / 9
		var row := _button(_overlay, "%s  ·  %s" % [feature[1], state],
			Rect2(237 + column * 409, 216 + (index % 9) * 39, 397, 35),
			_choose_graphics_feature.bind(key, not enabled), supported and enabled)
		row.add_theme_font_size_override("font_size", 16)
		row.tooltip_text = feature[2] if supported else "%s. Requires a supported renderer." % feature[2]
		row.disabled = not supported
		if focus_key == key and supported:
			row.grab_focus()
	var details: String = GRAPHICS_DESCRIPTIONS[_graphics_quality]
	if _retro:
		if _graphics_supported.get("ray_traced_contacts", false):
			details = "Pixel art and chiptunes with Vulkan ray-traced kart shadows."
		elif not _graphics_supported.get("global_illumination", false):
			details = "Pixel art and chiptunes. Forward+ adds ray-marched lighting."
	if _graphics_custom:
		details = "Custom settings · Select the preset again to restore its defaults."
	_text(_overlay, details, Rect2(237, 582, 620, 40), 16, MUTED)
	_button(_overlay, "BACK", Rect2(873, 582, 170, 40), _close_graphics)


func _choose_graphics(value: int) -> void:
	graphics_quality_requested.emit(value)
	_show_graphics(_graphics_returns_to_pause)


func _choose_graphics_feature(key: String, enabled: bool) -> void:
	graphics_feature_requested.emit(key, enabled)
	_show_graphics(_graphics_returns_to_pause, key)


func _close_graphics() -> void:
	hide_pause()
	if _graphics_returns_to_pause:
		show_pause("PauseGraphics")


func hide_pause(refresh_layout := true) -> void:
	_cancel_dialog = Callable()
	if is_instance_valid(_overlay):
		_overlay.hide()
		_overlay.queue_free()
		_overlay = null
		_content.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
		if is_instance_valid(_previous_focus):
			_previous_focus.grab_focus()
		_previous_focus = null
		if refresh_layout:
			_resize()


func _resume() -> void:
	resume_requested.emit()


func _restart() -> void:
	restart_requested.emit()


func _menu() -> void:
	menu_requested.emit()


func show_results(lines: Array) -> void:
	_show_results(lines, "RACE RESULTS")

static func format_trial_delta(delta: float) -> String:
	if absf(delta) < 0.005:
		return "EVEN WITH BEST"
	return "%.2f s %s" % [absf(delta), "AHEAD" if delta < 0.0 else "BEHIND"]


func show_trial_split(delta: float) -> void:
	var label: Label = _hud[0].trial_split
	if not is_finite(delta):
		return
	label.text = format_trial_delta(delta)
	label.add_theme_color_override("font_color", BOOST if delta < 0.005 else GOLD)


func show_trial_results(lines: Array) -> void:
	_show_results(lines, "TIME TRIAL")


func show_battle_results(lines: Array, title: String) -> void:
	_show_results(lines, title.to_upper(), BattleArena.TITLE.to_upper(), "PLAY AGAIN")

func set_grand_prix_round(round_number: int, round_count: int) -> void:
	var split := _hud.size() > 1
	for player in _hud.size():
		var fields := _hud[player]
		fields.place_heading.text = "GP  ·  RACE %d/%d" % [round_number, round_count]
		if round_number > 1:
			var clock: Rect2 = fields.clock_bounds
			var height := 42.0 if split else 49.0
			var bounds := Rect2(clock.position + Vector2(0, clock.size.y + 5.0), Vector2(clock.size.x, height))
			var panel := _box(_content, bounds, GLASS)
			_anchor_race(panel, player, Vector2(1, 0))
			var heading := _text(panel, "PROJECTED CUP", Rect2(9, 2, bounds.size.x - 18, 16),
				11 if split else 13, fields.tint, _label_font)
			var value := _text(panel, "", Rect2(9, 16, bounds.size.x - 18, height - 17),
				16 if split else 21, PAPER, _heading_font)
			heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			panel.hide()
			fields.cup_projection = panel
			fields.cup_projection_value = value
	_layout_race(_safe_viewport())


func show_cup_projection(player: int, rank: int, points: int) -> void:
	var fields := _hud[player]
	fields.cup_projection.visible = rank > 0
	if rank > 0:
		fields.cup_projection_value.text = "%s  ·  %d PTS" % [_ordinal(rank), points]


func show_grand_prix_clock(player: int, remaining: int) -> void:
	var fields := _hud[player]
	fields.time_heading.text = "TIME LEFT"
	fields.time.text = "%d:%02d" % [remaining / 60, remaining % 60]


func show_grand_prix_spectator(screen: int, driver_name: String, finish_time: float,
		advance_label: String, controls_hint: String, target: int) -> void:
	if screen < 0 or screen >= _hud.size():
		return
	var fields := _hud[screen]
	if not fields.has("spectator"):
		if not fields.finished:
			notice(screen, "FINISHED")
		notice(screen, "")
		fields.item.panel.hide()
		fields.reserve.panel.hide()
		fields.item_status.hide()
		fields.effects.show_obscured(0.0)
		fields.spectator = _build_grand_prix_spectator(screen, fields.item_bounds.position, fields.tint)
	var view: Dictionary = fields.spectator
	view.driver.text = driver_name
	view.finish.text = "YOUR FINISH  ·  %.2f s" % finish_time
	view.hint.text = controls_hint
	view.advance.text = advance_label
	view.advance.visible = not advance_label.is_empty()
	if _minimaps[screen].local_index != target:
		_minimaps[screen].local_index = target
		_minimaps[screen].queue_redraw()


func _build_grand_prix_spectator(screen: int, origin: Vector2, tint: Color) -> Dictionary:
	var panel := _box(_content, Rect2(origin, Vector2(438, 110)), PANEL, Color(tint, 0.52))
	panel.name = "GrandPrixSpectator"
	_anchor_race(panel, screen, Vector2.ZERO)
	_layout_race(_safe_viewport())
	_rect(panel, Rect2(0, 14, 3, 42), tint)
	_text(panel, "SPECTATING", Rect2(14, 9, 180, 18), 12, tint, _label_font)
	var driver := _text(panel, "", Rect2(14, 27, 320, 33), 25, PAPER, _heading_font)
	driver.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var finish := _text(panel, "", Rect2(14, 63, 235, 18), 12, MUTED, _label_font)
	var hint := _text(panel, "", Rect2(14, 81, 251, 23), 12, MUTED, _label_font)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var prev := _button(panel, "‹", Rect2(345, 20, 35, 35), spectator_cycle_requested.emit.bind(screen, -1))
	var next := _button(panel, "›", Rect2(389, 20, 35, 35), spectator_cycle_requested.emit.bind(screen, 1))
	prev.tooltip_text = "Previous driver"
	next.tooltip_text = "Next driver"
	var advance := _button(panel, "", Rect2(274, 66, 150, 33), championship_advance_requested.emit, true)
	advance.add_theme_font_size_override("font_size", 15)
	for button: Button in [prev, next, advance]:
		button.focus_mode = Control.FOCUS_NONE
	return {"driver": driver, "finish": finish, "hint": hint, "advance": advance}


func show_championship_results(entries: Array[Dictionary], round_number: int, round_count: int,
		next_course: String, tie_note: String) -> void:
	var final := next_course.is_empty()
	_clear("results")
	_box(_content, Rect2(47, 228, 1186, 329), GLASS, FRAME)
	if final:
		_effects(_content, Rect2(Vector2.ZERO, SIZE)).celebrate()
	_logo(_content, 53, 37)
	_text(_content, "CAMPUS CIRCUIT", Rect2(92, 29, 420, 32), 17, GOLD, _label_font)
	_track_band(_content, Rect2(53, 74, 416, 8))
	_text(_content, "GRAND PRIX", Rect2(53, 84, 1174, 102), 79, GOLD, _heading_font)
	var subtitle := "CHAMPION · %s" % entries[0].driver if final else "RACE %d OF %d · %s" % [round_number, round_count, _titles[_track]]
	_text(_content, subtitle, Rect2(63, 185, 1154, 41), 27, PAPER, _heading_font)
	_text(_content, "DRIVER", Rect2(80, 244, 320, 24), 16, MUTED, _label_font)
	_text(_content, "LAST FINISH" if final else "FINISH", Rect2(546, 244, 200, 24), 16, MUTED, _label_font)
	if final:
		_text(_content, "RACE 1 PTS" if round_count == 2 else "EARLIER PTS", Rect2(756, 244, 135, 24), 16, MUTED, _label_font)
	_text(_content, "RACE %d PTS" % round_number, Rect2(896, 244, 140, 24), 16, MUTED, _label_font)
	_text(_content, "TOTAL PTS", Rect2(1045, 244, 152, 24), 16, MUTED, _label_font)
	var row_step := minf(46.0, 276.0 / entries.size())
	var row_height := row_step - 2.0
	var driver_size := 18 if entries.size() > 6 else 22
	var value_size := 16 if entries.size() > 6 else 19
	for i in entries.size():
		var entry := entries[i]
		var y := 273 + i * row_step
		var row := _box(_content, Rect2(61, y, 1158, row_height), Color("#4e4126") if i == 0 else PANEL)
		var tint := GOLD if i == 0 else PAPER
		_rect(row, Rect2(8, 6, 3, row_height - 12), GOLD if i == 0 else FRAME)
		_text(row, "%d.   %s" % [entry.rank, entry.driver], Rect2(19, 0, 515, row_height), driver_size, tint, _heading_font)
		_text(row, "#%d   %s" % [entry.round_place, entry.finish], Rect2(485, 0, 200, row_height), value_size, PAPER, _label_font)
		if final:
			_text(row, str(entry.points - entry.round_points), Rect2(695, 0, 119, row_height), value_size, PAPER, _label_font)
		_text(row, "+%d" % entry.round_points, Rect2(835, 0, 140, row_height), value_size, PAPER, _label_font)
		_text(row, str(entry.points), Rect2(984, 0, 146, row_height), value_size, tint, _heading_font)
	if not final:
		_text(_content, "NEXT  ·  %s" % next_course, Rect2(62, 566, 1157, 30), 19, GOLD, _label_font)
	elif not tie_note.is_empty():
		_text(_content, tie_note, Rect2(62, 566, 1157, 30), 19, GOLD, _label_font)
	var menu := _button(_content, "MAIN MENU", Rect2(734, 610, 244, 58), _menu)
	if _local_index == 1:
		var message := "HOST CAN START A NEW GRAND PRIX" if final else "WAITING FOR THE HOST"
		_text(_content, message, Rect2(62, 610, 654, 58), 19, MUTED, _label_font)
		menu.grab_focus()
		return
	var label := "NEW GRAND PRIX" if final else "NEXT RACE   →"
	var action := championship_restart_requested.emit if final else championship_advance_requested.emit
	_button(_content, label, Rect2(61, 610, 338, 58), action, true).grab_focus()
	_button(_content, "REPLAY ROUND", Rect2(412, 610, 309, 58), _restart)


func _show_results(lines: Array, title: String, subtitle := "",
		retry_label := "RACE AGAIN   →") -> void:
	_clear("results")
	_effects(_content, Rect2(Vector2.ZERO, SIZE)).celebrate()
	_logo(_content, 53, 37)
	_text(_content, "CAMPUS CIRCUIT", Rect2(92, 29, 420, 32), 17, GOLD, _label_font)
	_rect(_content, Rect2(52, 76, 1176, 1), FRAME)
	var stripes := StripeArtwork.new()
	stripes.retro = _retro
	stripes.position = Vector2(1002, 123)
	stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(stripes)
	var heading := _text(_content, title, Rect2(52, 96, 1174, 102), 82, GOLD, _heading_font)
	heading.add_theme_color_override("font_shadow_color", Color("#101f15"))
	heading.add_theme_constant_override("shadow_offset_y", 4)
	var course_name := str(_titles[_track]) if not _titles.is_empty() else ""
	_text(_content, course_name if subtitle.is_empty() else subtitle, Rect2(61, 201, 1160, 40), 26, PAPER)
	_box(_content, Rect2(52, 253, 1176, 330), Color("#182b23ed"))
	var results := ScrollContainer.new()
	results.position = Vector2(64, 265)
	results.size = Vector2(1152, 306)
	results.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	results.focus_mode = Control.FOCUS_ALL
	results.accessibility_name = "Race standings"
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 7)
	_content.add_child(results)
	results.add_child(rows)
	for index in lines.size():
		var leader := index == 0
		var height := 57.0 if leader else 45.0
		var label_color := INK if leader else PAPER
		var row := _box(rows, Rect2(), MAP_PAPER if leader else PANEL, GOLD if leader else FRAME)
		row.custom_minimum_size.y = height
		_rect(row, Rect2(10, 9, 3, height - 18), Color("#c78a2e") if leader else FRAME)
		var result := str(lines[index]).split("     ", false, 1)
		var driver := _text(row, result[0] if not result.is_empty() else "",
			Rect2(24, 0, 647, height), 29 if leader else 24, label_color, _heading_font)
		driver.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if result.size() > 1:
			var record := _text(row, result[1], Rect2(678, 0, 435, height), 20,
				Color("#624219") if leader and "COURSE BEST" in result[1] else label_color, _label_font)
			record.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _local_index == 1:
		var menu := _button(_content, "MAIN MENU", Rect2(61, 610, 338, 58), _menu, true)
		menu.grab_focus()
	else:
		var retry := _button(_content, retry_label, Rect2(61, 610, 338, 58), _restart, true)
		retry.grab_focus()
		_button(_content, "MAIN MENU", Rect2(412, 610, 266, 58), _menu)
