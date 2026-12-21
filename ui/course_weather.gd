extends Control
## A race-clock weather layer attached to each race viewport below its HUD.

const Weather := preload("res://map/race_weather.gd")
const Kind := Weather.Kind
const RAIN_WIND := Vector3(0.80, 0.0, -0.60)
const SNOW_WIND := Vector3(-0.48, 0.0, 0.88)

var _kind := Kind.NONE
var _strength := 0.0
var _clock := 0.0
var _speed := 0.0
var _wind := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()


func update_weather(course: int, progress: float, length: float, speed: float, clock: float,
		camera_right: Vector3, enabled: bool) -> void:
	_kind = Weather.course_kind(course)
	_strength = Weather.intensity_at(course, progress, length) if enabled else 0.0
	if _strength <= 0.001:
		hide()
		return
	_clock = clock
	_speed = clampf(absf(speed) / 33.0, 0.0, 1.25)
	_wind = camera_right.dot(RAIN_WIND if _kind == Kind.RAIN else SNOW_WIND)
	show()
	queue_redraw()


func _draw() -> void:
	if _kind == Kind.RAIN:
		_draw_rain()
	elif _kind == Kind.FLURRIES:
		_draw_flurries()


func _draw_rain() -> void:
	var view_scale := maxf(0.55, size.y / 720.0)
	var gust := 0.72 + sin(_clock * 1.5) * 0.19 + sin(_clock * 4.7) * 0.09
	var strength := _strength * (0.83 + gust * 0.21)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.27, 0.39, 0.47, strength * 0.15))
	var particle_count := 124
	if OS.has_feature("web"):
		particle_count = 72
	elif size.x < 700.0:
		particle_count = 88
	for i in particle_count:
		var seed := fposmod(i * 0.754878, 1.0)
		var depth := fposmod(i * 0.618034 + 0.26, 1.0)
		var fall := 0.74 + 0.76 * depth + _speed * 0.24
		var phase := fposmod(i * 0.414214 + _clock * fall, 1.0)
		var slant := _wind * (0.16 + depth * 0.26) * gust
		var x := fposmod(seed + phase * (slant * 0.24) + _clock * (_wind * 0.074), 1.0)
		var position_on_screen := Vector2(x, phase) * size
		var splash := 1.0 + _speed * 0.30
		var length := lerpf(8.0, 41.0, depth * depth) * view_scale * splash
		var away_from_road := smoothstep(0.05, 0.42, absf(x - 0.5))
		var alpha := strength * lerpf(0.11, 0.65, depth * depth) * (0.67 + away_from_road * 0.33)
		var tail := position_on_screen - Vector2(slant * length, length)
		draw_line(tail, position_on_screen, Color(0.77, 0.88, 0.95, alpha), 0.86 + depth * view_scale, true)
		if depth > 0.87:
			draw_line(tail.lerp(position_on_screen, 0.67), position_on_screen,
				Color(0.89, 0.95, 0.98, alpha * 0.70), 0.85 + depth * view_scale, true)


func _draw_flurries() -> void:
	var view_scale := maxf(0.55, size.y / 720.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.59, 0.68, 0.76, _strength * 0.11))
	var particle_count := 108
	if OS.has_feature("web"):
		particle_count = 64
	elif size.x < 700.0:
		particle_count = 80
	for i in particle_count:
		var seed := fposmod(i * 0.754878, 1.0)
		var depth := fposmod(i * 0.618034 + 0.17, 1.0)
		var fall := 0.065 + depth * 0.25 + _speed * depth * 0.16
		var y := fposmod(i * 0.414214 + _clock * fall, 1.0)
		var flutter := sin(_clock * (1.65 + depth) + i * 0.75) * (0.008 + depth * 0.011)
		var x := fposmod(seed + flutter + _clock * (_wind * (0.045 + depth * 0.10)), 1.0)
		var center := Vector2(x, y) * size
		var radius := lerpf(0.9, 3.7, depth * depth * depth) * view_scale
		var alpha := _strength * lerpf(0.17, 0.74, depth * depth)
		draw_circle(center, radius, Color(0.82, 0.91, 0.98, alpha * 0.43), true, -1.0, true)
		draw_circle(center, radius * 0.53, Color(0.95, 0.98, 1.0, alpha), true, -1.0, true)
		if depth > 0.91:
			var lean := Vector2(_wind * 0.37, 1.0) * radius * 1.12
			draw_line(center - lean, center + lean, Color(0.93, 0.96, 1.0, alpha * 0.55), 0.75, true)
