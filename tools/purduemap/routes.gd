extends SceneTree
## Writes the route of every raced course for tools/purduemap/export.py, which drops
## the ground slabs of exported buildings near any road:
##
##	godot --headless --path . --script res://tools/purduemap/routes.gd -- OUT.json
##
## OUT.json holds {"courses": {"<course>": [[x, z, half_width], ...]}} in campus-local
## game units, each route a closed loop of the samples CourseCatalog resolves for the
## race. Retired course ids are left out.

const CourseCatalog := preload("res://map/course_catalog.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("usage: godot --headless --path . --script res://tools/purduemap/routes.gd -- OUT.json")
		quit(1)
		return
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://map/campus_layout.json"))
	if not layout is Dictionary:
		push_error("map/campus_layout.json could not be read")
		quit(1)
		return
	var catalog := CourseCatalog.new(layout)
	var courses := {}
	for course in CourseCatalog.titles().size():
		if course in CourseCatalog.RETIRED_COURSES:
			continue
		var data: Dictionary = catalog.course(course)
		var route: PackedVector3Array = data.route
		var widths: PackedFloat32Array = data.widths
		var points := []
		for i in route.size():
			points.append([snappedf(route[i].x, 0.01), snappedf(route[i].z, 0.01), snappedf(widths[i], 0.01)])
		courses[str(course)] = points
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		push_error("could not write " + args[0])
		quit(1)
		return
	file.store_string(JSON.stringify({"courses": courses}))
	file.close()
	print("routes: %d courses written to %s" % [courses.size(), args[0]])
	quit()
