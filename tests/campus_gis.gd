extends SceneTree

const Campus := preload("res://map/campus.gd")
const CourseRoute := preload("res://map/course_route.gd")
const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const Inventory := preload("res://map/campus_tree_inventory.gd")

var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source := {}
	var ids := {}
	for row: Array in Inventory.read_rows():
		var id := int(row[0])
		_check(not ids.has(id), "The tree source has duplicate object %d" % id)
		ids[id] = true
		source[Vector2(row[1], row[2])] = true
	_check(source.size() >= 1000, "The campus extract includes substantial tree coverage")
	var campus := Campus.new()
	root.add_child(campus)
	var previews := campus.course_previews()
	var first_roots := PackedVector3Array()
	var first_route := PackedVector3Array()
	var first_widths := PackedFloat32Array()
	for course in campus.titles.size():
		if not Campus.is_course_selectable(course):
			continue
		campus.build(course)
		var title := campus.titles[course]
		var profile := campus._course_data
		var widths: PackedFloat32Array = profile.widths
		var preview: Array = previews[course]
		var start: int = profile.get("start_sample", 0)
		_check(preview.size() == campus.route.size() and campus.route.size() == campus.route_widths.size(),
			title + " uses the same count for preview, mesh and physics")
		var near := 0
		for sample in campus.route.size():
			var at: Vector3 = campus.route[sample] / CourseRoute.WORLD_SCALE
			_check(Vector2(at.x, at.z).is_equal_approx(Vector2(preview[sample][0], preview[sample][1])),
				title + " preview follows the playable centerline")
			_check(is_equal_approx(widths[(start + sample) % widths.size()] * CourseRoute.WORLD_SCALE,
				campus.route_widths[sample]), title + " publishes the rendered width")
		var trees: PackedVector3Array = campus._trees.roots
		_check(trees.size() >= 800, title + " shows mapped trees across its campus backdrop")
		for tree: Vector3 in trees:
			var point := Vector2(tree.x, tree.z)
			_check(source.has(point), title + " plants trees at their GIS coordinates")
			_check(InteriorRoutes.room_at(course, tree) == InteriorRoutes.Room.NONE,
				title + " keeps the plants outside its interior")
			var distance := campus._verge_distance(point, 2.15)
			_check(distance >= 0.0, title + " clears the surveyed tree trunk from the playable verge")
			if distance < 65.0:
				near += 1
		if course < Campus.NORTH_COURSE_START or course >= Campus.FEATURED_COURSE_START:
			_check(near >= 55, title + " has mapped trees in its immediate surroundings")
		print(title, "  ", trees.size(), " GIS trees  |  ", near, " within 65 authored metres")
		if course == 0:
			first_roots = trees.duplicate()
			first_route = campus.route.duplicate()
			first_widths = campus.route_widths.duplicate()
		await process_frame
	campus.build(0)
	_check(campus._trees.roots == first_roots and campus.route == first_route and campus.route_widths == first_widths,
		"Rebuilding the first course after a course change preserves placements and widths")
	campus.free()
	print("Campus GIS and map profiles  ", _errors, " failures")
	quit(int(_errors > 0))


func _check(value: bool, message: String) -> void:
	if not value:
		_errors += 1
		push_error(message)
