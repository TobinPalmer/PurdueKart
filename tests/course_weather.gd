extends SceneTree
## Check fixed track bands and independent local views without loading a race.

const Weather := preload("res://map/race_weather.gd")
const WeatherView := preload("res://ui/course_weather.gd")
const Kart := preload("res://racing/kart.gd")
const LAP := 900.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Weather.intensity_at(3, 0.0, LAP) == 0.0, "Foundry starts on a dry grid")
	_check(Weather.intensity_at(3, LAP * 0.13, LAP) > 0.0 and Weather.intensity_at(3, LAP * 0.13, LAP) < 1.0,
		"Rain fades in on the outdoor approach")
	_check(Weather.intensity_at(3, LAP * 0.22, LAP) == 1.0, "Foundry has a full outdoor squall")
	_check(Weather.intensity_at(3, LAP * 0.58, LAP) == 0.0, "Rain clears before Foundry's covered section")
	_check(Weather.intensity_at(4, LAP * 0.52, LAP) == 1.0, "The outer ridge has full flurries")
	_check(Weather.intensity_at(4, LAP * 0.96, LAP) == 0.0, "Flurries clear before the ridge service vault")
	_check(Weather.intensity_at(4, LAP * 1.52, LAP) == 1.0, "The same zone works on every lap")
	_check(Weather.intensity_at(0, LAP * 0.22, LAP) == 0.0, "Other courses stay clear")
	_check(Weather.tire_frost_at(LAP * 0.55, LAP, 0.9) > Weather.tire_frost_at(LAP * 0.55, LAP, 0.0),
		"The icy shoulder is slicker than the center of the road")
	_check(Weather.tire_frost_at(LAP * 0.91, LAP, 0.9) == 0.0, "Outside the frost band the road keeps its full grip")

	var first := WeatherView.new()
	var second := WeatherView.new()
	root.add_child(first)
	root.add_child(second)
	first.update_weather(3, LAP * 0.22, LAP, 25.0, 1.0, Vector3.RIGHT, true)
	second.update_weather(3, LAP * 0.58, LAP, 25.0, 1.0, Vector3.RIGHT, true)
	_check(first.visible and not second.visible, "Split-screen weather follows each viewport's driver")
	first.update_weather(3, LAP * 0.22, LAP, 25.0, 1.0, Vector3.RIGHT, false)
	_check(not first.visible, "Battle views suppress course weather")
	first.update_weather(4, LAP * 0.52, LAP, 25.0, 1.0, Vector3.RIGHT, true)
	first.update_weather(1, LAP * 0.52, LAP, 25.0, 1.0, Vector3.RIGHT, true)
	_check(not first.visible, "Switching to a clear course hides prior weather")
	first.free()
	second.free()
	_check_frost_braking()
	if _failures == 0:
		print("Course weather checks passed")
	quit(int(_failures != 0))


func _check_frost_braking() -> void:
	var route := PackedVector3Array([
		Vector3.ZERO, Vector3(250, 0, 0), Vector3(250, 0, 250), Vector3(0, 0, 250),
	])
	var kart := Kart.new()
	root.add_child(kart)
	kart.setup(route, 0, Color.WHITE, false)
	var at := kart.get_route_length() * 0.55
	kart.progress = at
	kart._place_on_route(at, kart._corridor_radius() * 0.92)
	kart.speed = 20.0
	kart.step(1.0 / 30.0, -1.0, 0.0, false, false, false)
	var dry_speed := kart.speed
	kart.weather_course = Weather.OBSERVATORY
	kart.progress = at
	kart._place_on_route(at, kart._corridor_radius() * 0.92)
	kart.speed = 20.0
	kart.step(1.0 / 30.0, -1.0, 0.0, false, false, false)
	_check(kart.speed > dry_speed + 0.10 and kart.speed < 20.0, "A kart brakes more slowly on the frosted ridge edge")
	kart.free()


func _check(condition: bool, detail: String) -> void:
	if not condition:
		_failures += 1
		push_error(detail)
