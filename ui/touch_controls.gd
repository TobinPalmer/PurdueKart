extends CanvasLayer
## On-screen touch buttons and tilt steering for Player 1 on phones and tablets.
## main.gd reads the held state through is_held() and steer_value() in the same
## place it reads keys and controller axes, so every race rule stays shared.

signal action_pressed(action: StringName)
signal pause_requested
signal driving_changed(driving: bool)

const FRAME := Vector2(1280, 720)
const STEERING_STICK := "stick"
const STEERING_TILT := "tilt"
enum SensorFrame { SCREEN, NATURAL_LANDSCAPE, NATURAL_REVERSE_LANDSCAPE }
## Tilting this far (about 28 degrees) at 100% sensitivity reaches full lock.
const TILT_FULL_LOCK := 0.49
const TILT_SMOOTHING := 0.07
const TILT_CENTER_LIMIT := 0.6
const TILT_SILENCE := 1.5
const MIN_SENSITIVITY := 0.5
const MAX_SENSITIVITY := 2.0
const MAX_DEAD_ZONE := 0.3
const STICK_RADIUS := 92.0
const STICK_DEAD_ZONE := 0.08
const STICK_HOME := Vector2(200, 480)
const STICK_TOP := 150.0
const HIT_SLOP := 1.15
## Positions are in the 1280×720 HUD frame and stay attached to the same safe-area
## corner as the HUD panels around them, clear of the item, lap and position displays.
const BUTTONS := [
	{"id": &"accelerate", "label": "GAS", "center": Vector2(1163, 362), "radius": 72.0, "anchor": Vector2(1, 1)},
	{"id": &"drift", "label": "DRIFT", "center": Vector2(1003, 398), "radius": 58.0, "anchor": Vector2(1, 1)},
	{"id": &"brake", "label": "BRAKE", "center": Vector2(985, 545), "radius": 50.0, "anchor": Vector2(1, 1)},
	{"id": &"trick", "label": "TRICK", "center": Vector2(858, 470), "radius": 40.0, "anchor": Vector2(1, 1)},
	{"id": &"item", "label": "ITEM", "center": Vector2(1182, 205), "radius": 46.0, "anchor": Vector2(1, 0)},
	{"id": &"look_behind", "label": "BACK\nVIEW", "center": Vector2(1064, 196), "radius": 36.0, "anchor": Vector2(1, 0)},
	{"id": &"pause", "label": "II", "center": Vector2(904, 52), "radius": 30.0, "anchor": Vector2(1, 0)},
]
const DEFAULT_SETTINGS := {
	"steering": STEERING_TILT, "tilt_sensitivity": 1.0, "tilt_dead_zone": 0.08, "tilt_center": 0.0,
}

## Returns the area to lay out in, in viewport coordinates (the HUD's safe area).
var safe_area: Callable
## True on phones and tablets that might report an accelerometer.
var tilt_hardware := OS.has_feature("mobile") and not OS.has_feature("web")
var settings := DEFAULT_SETTINGS.duplicate()
var touch_seen := DisplayServer.is_touchscreen_available()
var race_active := false
var _held := {}
var _touches := {}
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_point := Vector2.ZERO
var _stick_value := 0.0
var _sensor_seen := false
var _sensor_silence := 0.0
var _sensor_frame := SensorFrame.SCREEN
var _frame_pending := true
var _last_sensor := Vector3.ZERO
var _tilt_angle := 0.0
var _tilt_primed := false
var _driving := false
var _canvas := Control.new()
var _font: Font = preload("res://ui/fonts/BarlowCondensed-BlackItalic.ttf")


func _init() -> void:
	layer = 9
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)


func _ready() -> void:
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_refresh()


func _process(delta: float) -> void:
	if tilt_hardware:
		sample_tilt(_read_sensor(), delta)
	if _driving:
		_canvas.queue_redraw()


func _read_sensor() -> Vector3:
	var gravity := Input.get_gravity()
	return gravity if gravity.length_squared() > 0.01 else Input.get_accelerometer()


## Whether Player 1 is currently driving with the overlay.
func is_driving() -> bool:
	return _driving


func is_held(action: StringName) -> bool:
	return _driving and _held.get(action, false)


func uses_tilt() -> bool:
	return settings.steering == STEERING_TILT and tilt_available()


## Phones report sensor data right away; after a silent second and a half, or on
## desktops and the Web, steering falls back to the touch stick.
func tilt_available() -> bool:
	return tilt_hardware and (_sensor_seen or _sensor_silence < TILT_SILENCE)


func steer_value() -> float:
	if not _driving:
		return 0.0
	if uses_tilt():
		return tilt_steer()
	return _stick_value


func tilt_steer() -> float:
	if not _tilt_primed:
		return 0.0
	return tilt_to_steer(_tilt_angle, settings.tilt_center, settings.tilt_sensitivity, settings.tilt_dead_zone)


func set_race_active(active: bool) -> void:
	if active == race_active:
		return
	race_active = active
	if active:
		_frame_pending = true
	else:
		release_all()
	_refresh()


func apply_settings(values: Dictionary) -> void:
	for key: String in DEFAULT_SETTINGS:
		if values.has(key) and typeof(values[key]) == typeof(DEFAULT_SETTINGS[key]):
			settings[key] = values[key]
	settings.steering = STEERING_STICK if settings.steering == STEERING_STICK else STEERING_TILT
	settings.tilt_sensitivity = clampf(settings.tilt_sensitivity, MIN_SENSITIVITY, MAX_SENSITIVITY)
	settings.tilt_dead_zone = clampf(settings.tilt_dead_zone, 0.0, MAX_DEAD_ZONE)
	settings.tilt_center = clampf(settings.tilt_center, -TILT_CENTER_LIMIT, TILT_CENTER_LIMIT)
	_stick_value = 0.0


## Treats the phone's current angle as straight ahead. Returns false without data.
func center_tilt() -> bool:
	if _last_sensor.length_squared() < 0.01:
		return false
	_sensor_frame = detect_frame(_last_sensor, _sensor_frame)
	var screen := screen_gravity(_last_sensor, _sensor_frame)
	if Vector2(screen.x, screen.y).length() < 2.0:
		return false
	_tilt_angle = tilt_angle(screen)
	_tilt_primed = true
	settings.tilt_center = clampf(_tilt_angle, -TILT_CENTER_LIMIT, TILT_CENTER_LIMIT)
	return true


func sample_tilt(raw: Vector3, delta: float) -> void:
	if raw.length_squared() < 0.01:
		_sensor_silence += delta
		return
	_sensor_seen = true
	_last_sensor = raw
	if _frame_pending and Vector2(raw.x, raw.y).length() >= 4.0:
		_sensor_frame = detect_frame(raw, _sensor_frame)
		_frame_pending = false
	elif _sensor_frame != SensorFrame.SCREEN and screen_gravity(raw, _sensor_frame).y > 4.0:
		# The phone was turned around into the other landscape orientation.
		_sensor_frame = detect_frame(raw, _sensor_frame)
	var screen := screen_gravity(raw, _sensor_frame)
	if Vector2(screen.x, screen.y).length() < 2.0:
		return # Lying flat: hold the last reading rather than amplifying noise.
	var angle := tilt_angle(screen)
	_tilt_angle = lerp_angle(_tilt_angle, angle, 1.0 - exp(-delta / TILT_SMOOTHING)) if _tilt_primed else angle
	_tilt_primed = true


## Godot reports sensor values in screen coordinates (x right, y up), but some
## devices report them in the portrait frame; this maps either to the screen.
static func screen_gravity(raw: Vector3, frame: int) -> Vector3:
	match frame:
		SensorFrame.NATURAL_LANDSCAPE:
			return Vector3(-raw.y, raw.x, raw.z)
		SensorFrame.NATURAL_REVERSE_LANDSCAPE:
			return Vector3(raw.y, -raw.x, raw.z)
	return raw


## Held level in landscape, gravity points down the screen's y axis. If it runs
## along x instead, the reading is in the portrait frame and its sign gives the side.
static func detect_frame(raw: Vector3, current: int) -> int:
	if Vector2(raw.x, raw.y).length() < 4.0:
		return current
	if absf(raw.y) >= absf(raw.x):
		return SensorFrame.SCREEN
	return SensorFrame.NATURAL_LANDSCAPE if raw.x < 0.0 else SensorFrame.NATURAL_REVERSE_LANDSCAPE


## Clockwise roll (right side of the screen dipping) is positive, like a wheel turned right.
static func tilt_angle(screen: Vector3) -> float:
	return atan2(screen.x, -screen.y)


static func tilt_to_steer(angle: float, center: float, sensitivity: float, dead_zone: float) -> float:
	var amount := clampf(wrapf(angle - center, -PI, PI) * sensitivity / TILT_FULL_LOCK, -1.0, 1.0)
	if absf(amount) <= dead_zone:
		return 0.0
	return signf(amount) * inverse_lerp(dead_zone, 1.0, absf(amount))


func release_all() -> void:
	_held.clear()
	_touches.clear()
	_stick_touch = -1
	_stick_value = 0.0
	_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not touch_seen:
			touch_seen = true
			_refresh()
		if _driving and _touch_event(event):
			get_viewport().set_input_as_handled()
		return
	var keyboard: bool = event is InputEventKey and event.pressed and not event.echo \
		and event.keycode not in [KEY_BACK, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE, KEY_MENU, KEY_UNKNOWN]
	var pad: bool = (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	if (keyboard or pad) and touch_seen:
		touch_seen = false
		release_all()
		_refresh()


## Handles one touch event. Returns true when the touch belongs to the overlay.
func _touch_event(event: InputEvent) -> bool:
	var index: int = event.index
	if event is InputEventScreenDrag:
		if index == _stick_touch:
			_move_stick(event.position)
			return true
		return _touches.has(index)
	if not event.pressed:
		if index == _stick_touch:
			_stick_touch = -1
			_stick_value = 0.0
			_canvas.queue_redraw()
			return true
		if _touches.has(index):
			_held.erase(_touches[index])
			_touches.erase(index)
			_canvas.queue_redraw()
			return true
		return false
	var layout := _layout()
	for button: Dictionary in BUTTONS:
		var rect: Dictionary = layout[button.id]
		if event.position.distance_to(rect.center) <= rect.radius * HIT_SLOP:
			if button.id == &"pause":
				release_all()
				pause_requested.emit()
				return true
			_touches[index] = button.id
			_held[button.id] = true
			action_pressed.emit(button.id)
			_canvas.queue_redraw()
			return true
	if not uses_tilt() and _stick_touch < 0 and _in_stick_zone(event.position, layout):
		_stick_touch = index
		_stick_origin = event.position
		_move_stick(event.position)
		return true
	return false


func _in_stick_zone(point: Vector2, layout: Dictionary) -> bool:
	var area: Rect2 = layout.area
	return point.x < area.position.x + area.size.x * 0.45 and point.y > area.position.y + STICK_TOP * layout.scale


func _move_stick(point: Vector2) -> void:
	_stick_point = point
	var amount := clampf((point.x - _stick_origin.x) / (STICK_RADIUS * _layout().scale), -1.0, 1.0)
	_stick_value = 0.0 if absf(amount) <= STICK_DEAD_ZONE else signf(amount) * inverse_lerp(STICK_DEAD_ZONE, 1.0, absf(amount))
	_canvas.queue_redraw()


## Places the controls the way the HUD anchors its panels to the safe area.
func _layout() -> Dictionary:
	var area: Rect2 = safe_area.call() if safe_area.is_valid() else _canvas.get_viewport_rect()
	var scale := maxf(0.01, minf(area.size.x / FRAME.x, area.size.y / FRAME.y))
	var result := {"area": area, "scale": scale}
	for button: Dictionary in BUTTONS:
		var anchor: Vector2 = button.anchor
		result[button.id] = {
			"center": area.position + (button.center - anchor * FRAME) * scale + anchor * area.size,
			"radius": button.radius * scale,
		}
	result.stick_home = area.position + (STICK_HOME - Vector2(0, FRAME.y)) * scale + Vector2(0, area.size.y)
	return result


func _refresh() -> void:
	var driving := race_active and touch_seen
	visible = driving
	if driving != _driving:
		_driving = driving
		if not driving:
			release_all()
		driving_changed.emit(driving)
	_canvas.queue_redraw()


func _draw_controls() -> void:
	if not _driving:
		return
	var layout := _layout()
	var scale: float = layout.scale
	var ink := Color(0.09, 0.16, 0.13, 0.42)
	var held_fill := Color(1.0, 0.79, 0.32, 0.55)
	var rim := Color(1.0, 0.96, 0.86, 0.6)
	for button: Dictionary in BUTTONS:
		var rect: Dictionary = layout[button.id]
		var held: bool = _held.get(button.id, false)
		_canvas.draw_circle(rect.center, rect.radius, held_fill if held else ink)
		_canvas.draw_arc(rect.center, rect.radius, 0.0, TAU, 48, rim, maxf(2.0, 3.0 * scale), true)
		_draw_label(button.label, rect.center, (17.0 if button.radius < 45.0 else 22.0) * scale)
	var home: Vector2 = layout.stick_home
	var reach := STICK_RADIUS * scale
	if uses_tilt():
		# A small level shows how far the phone is tilted from center.
		var bar := Rect2(home - Vector2(reach, 6.0 * scale), Vector2(reach * 2.0, 12.0 * scale))
		_canvas.draw_rect(bar, ink)
		_canvas.draw_circle(home + Vector2(tilt_steer() * reach, 0.0), 14.0 * scale, rim)
		_draw_label("TILT TO STEER", home + Vector2(0.0, 34.0 * scale), 17.0 * scale)
		return
	var origin := _stick_origin if _stick_touch >= 0 else home
	_canvas.draw_circle(origin, reach, ink)
	_canvas.draw_arc(origin, reach, 0.0, TAU, 48, rim, maxf(2.0, 3.0 * scale), true)
	_canvas.draw_line(origin - Vector2(reach * 0.8, 0.0), origin + Vector2(reach * 0.8, 0.0), rim, maxf(1.0, 2.0 * scale))
	var knob := origin + Vector2(_stick_value * reach, 0.0)
	_canvas.draw_circle(knob, reach * 0.42, held_fill if _stick_touch >= 0 else Color(rim, 0.45))
	if _stick_touch < 0:
		_draw_label("‹  STEER  ›", home + Vector2(0.0, reach + 18.0 * scale), 17.0 * scale)


func _draw_label(text: String, center: Vector2, pixels: float) -> void:
	var size := maxi(8, roundi(pixels))
	var lines := text.split("\n")
	var line_height := _font.get_height(size)
	var top := center.y - line_height * lines.size() / 2.0 + _font.get_ascent(size)
	for line in lines:
		var width := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_canvas.draw_string_outline(_font, Vector2(center.x - width / 2.0, top), line,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.1, 0.08, 0.8))
		_canvas.draw_string(_font, Vector2(center.x - width / 2.0, top), line,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 0.97, 0.88, 0.95))
		top += line_height
