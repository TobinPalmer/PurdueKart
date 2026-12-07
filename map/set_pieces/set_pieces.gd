extends RefCounted
## Hand-placed set pieces around the race courses. Every piece registers its
## footprint before the GIS trees, landscape beds and trackside dressing plan
## around it. The supporter stands are built at runtime by
## race_day/spectators.gd, so only their footprints are reserved here.

const CourseRoute := preload("res://map/course_route.gd")
const Spectators := preload("res://race_day/spectators.gd")
const QuadFestival := preload("res://map/set_pieces/quad_festival.gd")

## The pieces built on each course, after the stand footprints are reserved.
const PIECES := {6: [QuadFestival]}

## Clearance kept around a stand footprint for trees, beds and stalls.
const STAND_MARGIN := 0.6
## Stand footprints are reserved in this many slices along their length, so a
## stand on a diagonal does not reserve its whole bounding square.
const STAND_SLICES := 3


func build(campus, course: int, reservations: Array[Rect2]) -> void:
	_reserve_stands(campus, course, reservations)
	for piece: GDScript in PIECES.get(course, []):
		var started := Time.get_ticks_usec()
		# Each piece returns its kit's census; the build time joins it for QA.
		var census: Dictionary = piece.new().build(campus, reservations)
		census["build_ms"] = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)


func _reserve_stands(campus, course: int, reservations: Array[Rect2]) -> void:
	var route: PackedVector3Array = campus.route
	var sites := Spectators.sites_for(course)
	if route.size() < 3 or sites.is_empty():
		return
	var distances := CourseRoute.distances(route)
	var start: float = distances[int(campus._course_data.get("start_sample", 0))]
	var area: Rect2 = Spectators.FOOTPRINT.grow(STAND_MARGIN)
	for site: Vector3 in sites:
		var frame := Spectators.site_frame(route, distances, start + site.x, site.y, site.z)
		var step := area.size.x / STAND_SLICES
		for slice in STAND_SLICES:
			var x0 := area.position.x + step * slice
			var corners := [frame * Vector3(x0, 0.0, area.position.y), frame * Vector3(x0 + step, 0.0, area.position.y),
				frame * Vector3(x0, 0.0, area.end.y), frame * Vector3(x0 + step, 0.0, area.end.y)]
			var plan := Rect2(corners[0].x, corners[0].z, 0.0, 0.0)
			for at: Vector3 in corners:
				plan = plan.expand(Vector2(at.x, at.z))
			reservations.append(plan)
		for along: float in [-4.4, -2.2, 0.0, 2.2, 4.4]:
			campus._block_dressing(frame * Vector3(along, 0.0, -0.2), 2.8)
