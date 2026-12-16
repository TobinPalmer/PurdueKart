extends SceneTree
## Exercise live scenery changes with all six race interiors mounted in turn.

const Presentation := preload("res://presentation.gd")
const Quality := Presentation.Quality
const Campus := preload("res://map/campus.gd")
const Venues := preload("res://map/interiors/venue_courses.gd")
const Routes := preload("res://map/interiors/interior_routes.gd")
const CourseRoute := preload("res://map/course_route.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var presentation := Presentation.new()
	var ranges := []
	for quality in [Quality.KYLE, Quality.PERFORMANCE, Quality.RETRO, Quality.BALANCED, Quality.HIGH, Quality.ULTRA]:
		var defaults := presentation.get_feature_defaults(quality)
		ranges.append(Presentation.scenery_range(quality, defaults.high_geometry))
	var campus := Campus.new()
	root.add_child(campus)
	for slot in Venues.TITLES.size():
		var course := Venues.FIRST + slot
		campus.build(course)
		var route := campus.route.duplicate()
		var distances := CourseRoute.distances(route)
		var indoor := 0.0
		var rooms := {}
		for i in route.size():
			var room := Routes.room_at(course, route[i] / CourseRoute.WORLD_SCALE)
			if room != Routes.Room.NONE:
				rooms[room] = true
				indoor += distances[i + 1] - distances[i]
		_check(indoor >= distances[-1] * 0.3, "Too little indoor driving on %d" % course)
		var exports := campus._exports
		if slot == 0:
			for entry in exports.buildings:
				_check(entry.triangles <= 18000, "Over triangle budget at " + str(entry.id))
		var counts := []
		var previous := 0
		for distance in ranges:
			campus.set_building_range(distance)
			var triangles := 0
			var loaded := 0
			for i in exports.buildings.size():
				if exports._nodes[i]:
					loaded += 1
					triangles += int(exports.buildings[i].triangles)
			counts.append([loaded, triangles])
			_check(triangles >= previous, "Reduced geometry at higher range on %d" % course)
			previous = triangles
			for hall: int in Venues.HALLS[slot]:
				var id: String = Venues.BUILDINGS[hall]
				_check(rooms.has(Routes.Room.MACKEY + hall), "Route misses " + id)
				var index := exports._index_of(id)
				if index < 0 or not exports._nodes[index]:
					_check(false, "Missing race building " + id)
					continue
				for mesh: MeshInstance3D in exports._nodes[index].find_children("*", "MeshInstance3D", true, false):
					var mat := mesh.get_surface_override_material(0) as ShaderMaterial
					_check(mat != null and mat.get_shader_parameter("race_cut_min").w == 1.0, "Closed entrance at " + id)
		campus.set_building_range(ranges[0])
		var retained := exports._nodes.filter(func(node): return node != null).size()
		_check(retained == counts[0][0], "Distant buildings retained on %d" % course)
		_check(counts[0][0] < counts[-1][0], "No buildings culled on %d" % course)
		_check(route == campus.route, "Preset changed route on %d" % course)
		print(Venues.TITLES[slot], " indoor ", roundi(100 * indoor / distances[-1]), "% buildings/triangles ", counts)
		await process_frame
	campus.free()
	quit(int(_failed))
