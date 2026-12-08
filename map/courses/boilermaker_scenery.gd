extends RefCounted
## Hand-built scenery for the Boilermaker Cup courses. Each piece fills around
## the GIS trees and landscape beds, then reserves its ground before the
## trackside dressing plans, so the shared dressing fills whatever is left open.

## The pieces built on each course.
const PIECES := {
	8: [preload("res://map/courses/skywalk_scenery.gd")],
}


func build(campus, course: int, reservations: Array[Rect2]) -> void:
	for piece: GDScript in PIECES.get(course, []):
		piece.new().build(campus, reservations, building_footprints(course))


## Finished PurdueMap footprints mounted on `course`, in content metres. Main
## still mounts the procedural facades, so this stays empty until the PurdueMap
## loader exposes its per-course query; it is the one call site to wire then.
static func building_footprints(_course: int) -> Array[PackedVector2Array]:
	return []
