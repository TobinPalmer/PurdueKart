extends SceneTree
## Geometry, driving and split-screen checks against the real Foundry race.

const CoolingChannel := preload("res://map/cooling_channel.gd")
const Race := preload("res://main.tscn")
const Kart := preload("res://racing/kart.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Race.instantiate()
	game.records_path = ""
	game.drivers_path = ""
	game.graphics_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.start_race(CoolingChannel.COURSE_INDEX, 2)
	game.state = "race"
	var channel: CoolingChannel.Region = game.campus.cooling_channel
	_check(channel != null, "Foundry publishes its water region in world coordinates")
	if channel == null:
		game.free()
		quit(1)
		return
	var water_node := game.campus.find_child("Cooling Channel Surface", true, false) as MeshInstance3D
	_check(water_node != null and is_equal_approx(water_node.to_global(water_node.mesh.get_aabb().position).y, channel.surface),
		"The rendered waterline and world driving volume agree")
	var basin_node := game.campus.find_child("Quench Basin Surface", true, false) as MeshInstance3D
	_check(basin_node != null and is_equal_approx(basin_node.to_global(basin_node.mesh.get_aabb().position).y, channel.basin_start.y),
		"The glide basin plane agrees with its spray detection")
	var wet: Kart = game.karts[0]
	var dry: Kart = game.karts[1]
	var start: float = wet._device_distance(game.campus._course_data.underpass.y + 2)
	wet._place_on_route(start, 0.0)
	wet.progress = start
	wet.heading = wet._route_heading(start)
	wet._travel_heading = wet.heading
	wet.speed = Kart.TOP_SPEED * wet._chassis_stats.x
	_check(channel.depth_at(wet.position) > 2.5, "The road in the middle of the trench is submerged")
	_check(channel.depth_at(wet.position + channel.side * 20.0) == 0.0, "Nearby track and terrain outside the trench stay dry")
	_check(channel.depth_at(Vector3(wet.position.x, channel.surface + 0.5, wet.position.z)) == 0.0,
		"The air above the waterline stays dry")
	var old_speed := wet.speed
	for i in 15:
		wet.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
	_check(wet.speed >= old_speed * 0.935 and wet.speed < old_speed * 0.97 and wet.progress > start + 2.0,
		"Water applies mild speed drag while allowing continuous full-throttle racing")
	_check(wet._water_wake != null and wet._water_wake.emitting and dry._water_wake == null,
		"Moving underwater starts a wake only on the submerged kart")
	game.update_camera(0, 1.0)
	game.update_camera(1, 1.0)
	_check(game.ui._hud[0].effects._water_target > 0.1 and game.ui._hud[1].effects._water_target == 0.0,
		"Solo and split camera tint can be derived from each view independently")
	dry.position = wet.position
	dry.speed = wet.speed
	dry.animate_remote(1.0 / 60.0)
	_check(dry._water_wake != null and dry._water_wake.emitting,
		"An authoritative remote pose enters the same water region without another network event")
	dry.position = Vector3(wet.position.x, channel.surface + 1.0, wet.position.z)
	dry.animate_remote(1.0 / 60.0)
	_check(dry._water_wake != null and not dry._water_wake.emitting, "A remote pose above the waterline stops the wake")
	dry.position.y = channel.surface - 0.22
	dry.animate_remote(1.0 / 60.0)
	_check(dry._water_splash != null and dry._water_splash.emitting, "Crossing into water throws a short surface splash")
	_check(dry._surface_spray != null and dry._surface_spray.emitting,
		"Driving through shallow water trails surface spray")
	var takeoff := wet._device_distance(game.campus.flight.x) - 3.0
	wet._place_on_route(takeoff, 0.0)
	wet.progress = takeoff
	wet.heading = wet._route_heading(takeoff)
	wet._travel_heading = wet.heading
	wet._last_device = -1
	wet.speed = Kart.TOP_SPEED
	var low_glide := false
	for i in 200:
		wet.step(1.0 / 60.0, 1.0, 0.0, false, false, false)
		if wet._surface_spray != null and wet._surface_spray.emitting:
			low_glide = wet._gliding
			break
	_check(low_glide, "The normal low glide over the quench basin kicks up spray before landing")
	game.queue_free()
	await process_frame
	await create_timer(0.10).timeout
	if _failures == 0:
		print("Cooling channel checks passed")
	quit(int(_failures > 0))


func _check(condition: bool, description: String) -> void:
	if not condition:
		push_error(description)
		_failures += 1
