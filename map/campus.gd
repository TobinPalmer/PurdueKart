extends Node3D

const SCALE_METERS := 0.65
const GROUND_HEIGHT := -0.08
const CAMPUS_GROUND_BOUNDS := Rect2(-520, -445, 1040, 940)
const CAMERA_LAYER := 1 << 1
const CAMERA_COLLISION_MASK := 1 | CAMERA_LAYER
const LAYOUT_PATH := "res://map/campus_layout.json"
const LANDMARK_PATH := "res://map/landmarks/%s.glb"
const LANDMARKS := ["knoy_hall", "mechanical_engineering", "potter_engineering", "stewart_center",
	"walc", "purdue_memorial_union", "hovde_hall", "bell_tower"]
const SURFACE_SHADER := preload("res://map/campus_surface.gdshader")
const CAMPUS_DETAIL := preload("res://art/surface/campus-detail.png")
const ContextArchitecture := preload("res://map/context_architecture.gd")
const PurdueMapBuildings := preload("res://map/purduemap_buildings.gd")
const CampusEvent := preload("res://map/campus_event.gd")
const CampusStreetscape := preload("res://map/campus_streetscape.gd")
const CourseFeatures := preload("res://map/course_features.gd")
const CampusExtensions := preload("res://map/campus_extensions.gd")
const CourseRoute := preload("res://map/course_route.gd")
const FestivalScenery := preload("res://map/festival_scenery.gd")
const MeshLods := preload("res://map/mesh_lods.gd")
const GrassCover := preload("res://map/grass_cover.gd")
const CampusTreeInventory := preload("res://map/campus_tree_inventory.gd")
const Venues := preload("res://map/interiors/venue_courses.gd")
const VenueHall := preload("res://map/interiors/venue_hall.gd")
const InteriorRoutes := preload("res://map/interiors/interior_routes.gd")
const WalcInterior := preload("res://map/interiors/walc_interior.gd")
const StewartInterior := preload("res://map/interiors/stewart_interior.gd")
const UnionInterior := preload("res://map/interiors/union_interior.gd")
const CourseCatalog := preload("res://map/course_catalog.gd")
const CourseDressing := preload("res://map/course_dressing.gd")
const CampusHorizon := preload("res://map/campus_horizon.gd")
const UnderpassDressing := preload("res://map/underpass_dressing.gd")
const Spectators := preload("res://race_day/spectators.gd")
const CAMPUS_COURSE_COUNT := CourseCatalog.CAMPUS_COURSE_COUNT
const FEATURED_COURSE_START := CourseCatalog.FEATURED_COURSE_START
const FEATURED_ACCENTS := [Color("#e7bc81"), Color("#a7b8d8"), Color("#78c5bf")] + Venues.COLORS
const FOLIAGE_SHADER := preload("res://map/foliage_cards.gdshader")
const STEAM_GANTRY := Vector2(56, 0)
const FOUNTAIN_GARDEN := Vector2(54, 20.0)
const UNION_GATEWAY := Vector2(24, 0)
const FLIGHT_HALL := Vector2(70, -14.5)
# Approach cues and exhibit sites at the garden bend and exposition turn.
const BELL_APPROACH := Vector2(154, 6.4)
const BELL_BANDSTAND := Vector2(171, -12.0)
const UNION_APPROACH := Vector2(110, 6.4)
const UNION_ROCKET_EXHIBIT := Vector2(123, 10.2)
enum Finish { TURF, ASPHALT, PAVING, BRICK, LIMESTONE, GLASS, FOLIAGE, OAK, ENAMEL, TRACK_PAINT, KERB, PRESERVED }
const VERGE_FINISHES := preload("res://map/verge-finishes.png")
# The midpoint of each chosen segment anchors a verge composition. The last
# component is the signed offset from that segment, in metres.
const GARDEN_TERRACES := [
	Vector2(6, 8.0), Vector2(16, -7.5), Vector2(52, -8.0), Vector2(66, -7.5),
	Vector2(83, 7.9), Vector2(92, -8.0), Vector2(126, -8.0), Vector2(136, 8.0),
	Vector2(164, -7.8), Vector2(174, -7.4), Vector2(186, 7.7), Vector2(205, -7.8),
]
const UNION_MARQUEES := [
	Vector2(26, 8.0), Vector2(35, -7.2), Vector2(76, 7.6), Vector2(82, -7.5),
	Vector2(89, 7.4), Vector2(89, -7.4), Vector2(112, 7.7), Vector2(121, -7.5),
	Vector2(150, 7.6), Vector2(169, -7.4),
]
const MASONRY_COLORS := [Color("#b27157"), Color("#a75f4b"), Color("#bb7c58"), Color("#a75c4e")]
# Generic facades are meshed by cell of this size, in the part order brick, trim, roof,
# glazing, mullions. Parts from FACADE_FLUSH_PARTS on cast no shadow of their own.
const FACADE_CELL := 72.0
const FACADE_FLUSH_PARTS := 3
# Verge beds and their plants are batched by cell of this size.
const PLANT_CELL := 72.0
# Spatial indexes for the planting checks. Each item is filed in every cell its
# bounds can reach with the largest indexed clearance, so the answers stay exact.
const CONTEXT_CELL := 32.0
const CONTEXT_REACH := 8.0
const VERGE_CELL := 24.0
const VERGE_REACH := 12.0
# Surveyed trees only measure route segments filed within their crown reach.
const TREE_CELL := 48.0
const STONE_COLORS := [Color("#d9c3a3"), Color("#c8b293"), Color("#bcb6a4")]
const START_LAMP_COLUMNS := 3

var titles: Array[String] = CourseCatalog.titles()
var route := PackedVector3Array()
var route_widths := PackedFloat32Array()
var course_devices: Array[Vector2i] = []
var flight := Vector2i.ZERO
var pickup_fractions: Array = []
var bullet_exits := PackedFloat64Array()
var course_banks := PackedFloat32Array()
var lane_boosts := {}
var crossing_sample := 0
var dynamic_sample := -1
var traffic_span := Vector2i(-1, -1)
var start_light_stage := 0
var _course_data := {}
var _dressing_blocked := PackedVector3Array()
## Grass clusters planned on a worker thread while the rest of the course builds.
var _grass: GrassCover
## Batched trackside props, built after the landscape on dressed courses.
var dressing: Node3D
var _catalog: CourseCatalog
var _tree_rows: Array
var _trees: CampusTreeInventory
var _verge_widths := PackedFloat32Array()
var _verge_centerline := PackedVector2Array()
var _road_sides := PackedVector3Array()
var _course_index := 0
var _tunnel_camera_start := 0.0
var _tunnel_camera_length := 0.0
var _tunnel_lap_length := 0.0
var _layout: Dictionary
var _content: Node3D
var _materials: Dictionary
var _seed := RandomNumberGenerator.new()
var _building_outlines: Array[PackedVector2Array] = []
var _building_bounds: Array[Rect2] = []
var _road_lines: Array[PackedVector2Array] = []
var _road_bounds: Array[Rect2] = []
var _road_half_widths := PackedFloat64Array()
var _building_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _road_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _verge_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _tree_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _every_building := PackedInt32Array()
var _every_road := PackedInt32Array()
var _race_shells: Dictionary[int, Array] = {}
## Finished PurdueMap buildings loaded within the current course viewing distance.
var _building_range := 190.0
var _exports: PurdueMapBuildings
## Mounted landmark copies by name, holding only those the current course shows.
var _landmarks: Dictionary[String, Node3D] = {}
var _landmark_holder: Node3D
## The cameras that view the campus. Once set, finished buildings load only near them.
var _view_cameras: Array[Camera3D] = []
var _streams := false
## Layout buildings that an export shown on the current course covers. Their facades
## are hidden there, and course dressing keeps off their walls.
var _export_covered: Dictionary[int, bool] = {}
## Outlines of the layout buildings that an export covers on any course.
var _export_candidates: Dictionary[int, PackedVector2Array] = {}
## Facade nodes of the ContextArchitecture buildings covered on some courses only.
var _export_facades: Dictionary[int, Array] = {}
var _start_lamps: Array[MeshInstance3D] = []
var _start_lamp_finishes: Array[Material] = []


static func is_course_selectable(index: int) -> bool:
	return index >= 0 and index < CourseCatalog.BULLET_EXITS.size() and index not in CourseCatalog.RETIRED_COURSES


static func cup_of(course: int) -> int:
	return 0 if course < FEATURED_COURSE_START else 1 + floori((course - FEATURED_COURSE_START) / 3.0)


static func prix_lineup(index: int, count: int) -> Array:
	if not is_course_selectable(index):
		return []
	var first := 0
	var end := CAMPUS_COURSE_COUNT
	if index >= FEATURED_COURSE_START:
		first = FEATURED_COURSE_START + (cup_of(index) - 1) * 3
		end = first + 3
	var size := mini(count, end) - first
	var lineup := []
	for offset in size:
		var course := first + posmod(index - first + offset, size)
		if is_course_selectable(course):
			lineup.append(course)
	return lineup


func course_previews() -> Array:
	_load_layout()
	return _catalog.previews()


func _load_layout() -> void:
	if _catalog == null:
		_layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
		_catalog = CourseCatalog.new(_layout)


## Streams the finished buildings around `cameras`, which the caller keeps up to date.
func stream_around(cameras: Array[Camera3D]) -> void:
	_view_cameras = cameras
	_streams = true


func _process(_delta: float) -> void:
	if not _exports or not _streams or not visible:
		return
	var views := PackedVector3Array()
	for camera in _view_cameras:
		views.append(camera.global_position)
	_exports.stream(views)


## Frees the current course, keeping the campus context it shares with the next one.
func release() -> void:
	if is_instance_valid(_content):
		remove_child(_content)
		_content.queue_free()
		_content = null


## Also frees the finished buildings, for modes that leave the campus. build() restores them.
func release_all() -> void:
	release()
	if _exports:
		_exports.release_all()


func build(index: int) -> void:
	scale = Vector3.ONE * CourseRoute.WORLD_SCALE
	if _exports:
		release()
	else:
		_load_layout()
		_prepare_plant_clearance()
		_build_static_context()
	_content = Node3D.new()
	_content.name = "CampusCourse"
	add_child(_content)
	_materials.clear()
	_seed.seed = 1869
	var course_index := posmod(index, titles.size())
	if course_index in CourseCatalog.RETIRED_COURSES:
		course_index = 0
	_course_index = course_index
	_course_data = _catalog.course(course_index)
	route = _course_data.route
	_update_race_shells(course_index)
	route_widths = _course_data.widths
	course_devices = _course_data.devices
	flight = _course_data.flight
	pickup_fractions = _course_data.pickup_fractions
	bullet_exits = PackedFloat64Array(CourseCatalog.BULLET_EXITS[course_index])
	course_banks = _course_data.banks
	_road_sides = _course_data.sides
	_verge_widths = _landscape_verge_widths()
	_verge_centerline.resize(route.size())
	for i in route.size():
		_verge_centerline[i] = Vector2(route[i].x, route[i].z)
	_index_verge_segments()
	_trees = null
	_dressing_blocked.clear()
	dressing = null
	lane_boosts = _course_data.get("lane_boosts", {})
	crossing_sample = _course_data.crossing
	dynamic_sample = _course_data.get("dynamic_sample", -1)
	traffic_span = _course_data.get("traffic_span", Vector2i(-1, -1))
	var reservations: Array[Rect2] = []
	var event: CampusEvent = null
	if course_index < CAMPUS_COURSE_COUNT:
		event = _build_campus_event(course_index, reservations)
	_build_race_day_interludes(course_index, reservations)
	_build_straightaway_exhibits(course_index, reservations)
	_build_course_ground(reservations)
	_build_track(course_index)
	_build_course_structures(course_index)
	_build_signs(course_index)
	_build_campus_scenery(course_index, reservations)
	_build_horizon(course_index)
	_grass.finish(_content)
	_grass = null
	# Buildings by the start line are up before the first frame; the rest follow the cameras.
	_exports.stream([route[_course_data.get("start_sample", 0)] * CourseRoute.WORLD_SCALE])
	if event:
		event.join_still_parts()
	_publish_world_route()


func _build_horizon(course_index: int) -> void:
	# Distant campus silhouettes beyond the ground plot close the sky band.
	if course_index >= Venues.FIRST:
		course_index = FEATURED_COURSE_START + (course_index - Venues.FIRST) % 3
	var horizon := CampusHorizon.new()
	horizon.name = "Campus horizon"
	_content.add_child(horizon)
	horizon.build(self, course_index, _course_data.get("ground_bounds", CAMPUS_GROUND_BOUNDS), GROUND_HEIGHT,
		_course_data.get("ground_color", Color("#3b6334")))


func _build_campus_scenery(course_index: int, reservations: Array[Rect2]) -> void:
	preload("res://map/set_pieces/set_pieces.gd").new().build(self, course_index, reservations)
	_build_active_interiors(course_index, reservations)
	_build_tree_inventory(reservations)
	_build_landscape(course_index, reservations)
	_build_dressing(course_index, reservations)


func _build_dressing(course_index: int, reservations: Array[Rect2]) -> void:
	if not CourseDressing.STYLES.has(course_index):
		return
	var stands: Array[Vector3] = []
	# Supporter stands are placed along the race route, which starts at the
	# start sample. Their sides count +1 on the driver's left.
	var first: int = _course_data.get("start_sample", 0)
	var start: float = CourseRoute.distances(route)[first]
	for site: Vector3 in Spectators.sites_for(course_index):
		stands.append(Vector3(start + site.x, -site.y, site.z))
	dressing = CourseDressing.new()
	dressing.name = "Trackside dressing"
	_content.add_child(dressing)
	dressing.build(self, course_index, _course_data.get("ground_bounds", CAMPUS_GROUND_BOUNDS), reservations,
		_dressing_blocked, stands, _surface_material("Campus tree bark", Color("#604935"), Finish.OAK),
		_surface_material("Campus tree leaves", Color.WHITE, Finish.FOLIAGE, true),
		_surface_material("Course ground", _course_data.get("ground_color", Color("#3b6334")), Finish.TURF))


func _block_dressing(at: Vector3, radius: float) -> void:
	_dressing_blocked.append(Vector3(at.x, at.z, radius))


func _build_race_day_interludes(course: int, reservations: Array[Rect2]) -> void:
	var points := CourseRoute.distances(route)
	var count := 5
	var stands := FestivalScenery.new()
	stands.name = "Campus student events"
	_content.add_child(stands)
	var sites: Array[Transform3D] = []
	for sector in count:
		var fraction := (sector + 0.52) / count
		for index in range(1, route.size() - 1):
			if absf(points[index] / points[-1] - fraction) > 0.065 or absf(route[index].y) > 0.4:
				continue
			if InteriorRoutes.room_at(course, route[index]) != InteriorRoutes.Room.NONE:
				continue
			if course < CAMPUS_COURSE_COUNT:
				var splice: Vector2i = CampusExtensions.SPLICES[course]
				if index >= splice.x - 2 and index < splice.x + CampusExtensions.SAMPLE_COUNTS[course] + 2:
					continue
				var authored_event := [56, 103, 171] if course == 0 else [24, 70, 123, 140]
				if authored_event.any(func(event_sample): return absi(event_sample - index) < 8):
					continue
			var forward := (route[index + 1] - route[index - 1]).slide(Vector3.UP).normalized()
			var across := forward.cross(Vector3.UP)
			var selected := false
			for side: float in [-1.0, 1.0]:
				var at := route[index] + across * side * (route_widths[index] + 6.5)
				at.y = GROUND_HEIGHT
				var plan := Vector2(at.x, at.z)
				if not _landscape_clear(at, 4.0) or not _context_clear(plan, 4.0):
					continue
				# Indoor rooms are built later, so keep the whole stand clear of them.
				if _near_room(course, plan, 5.0):
					continue
				if reservations.any(func(site): return site.grow(4.0).has_point(plan)):
					continue
				reservations.append(Rect2(plan - Vector2(3.8, 3.8), Vector2(7.6, 7.6)))
				sites.append(Transform3D(Basis.looking_at(-across * side), at))
				selected = true
				break
			if selected:
				break
	stands.build_central_events(sites, course)


## True when `plan` lies within `margin` of an indoor room active on `course`.
func _near_room(course: int, plan: Vector2, margin: float) -> bool:
	for room: InteriorRoutes.Room in InteriorRoutes.ROOMS:
		var box: AABB = InteriorRoutes.ROOMS[room]
		if InteriorRoutes.active(course, room) \
				and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(margin).has_point(plan):
			return true
	return false


func _build_straightaway_exhibits(course: int, reservations: Array[Rect2]) -> void:
	var distances := CourseRoute.distances(route)
	var sites: Array[Transform3D] = []
	var start := 0
	var direction := (route[1] - route[0]).slide(Vector3.UP).normalized()
	for index in range(1, route.size() + 1):
		var forward := (route[(index + 1) % route.size()] - route[index % route.size()]).slide(Vector3.UP).normalized()
		if index < route.size() and direction.dot(forward) > 0.97:
			continue
		var length := distances[index] - distances[start]
		if length > 36.0:
			var sections := maxi(2, ceili(length / 42.0))
			for beat in range(1, sections):
				var target := lerpf(distances[start], distances[index], float(beat) / sections)
				_place_straightaway_exhibit(course, target, start, index, distances, reservations, sites)
		start = index
		direction = forward
	# On compact indoor routes the longest straight may be entirely inside.
	# Look for a clear outside bend on the return leg in that case.
	if sites.is_empty() and course >= Venues.FIRST:
		for i in range(8, route.size() - 1, 5):
			_place_straightaway_exhibit(course, distances[i], i, i+5, distances, reservations, sites)
			if not sites.is_empty():
				break
	if not sites.is_empty():
		var exhibits := CampusStreetscape.new()
		exhibits.name = "Student demonstration stands"
		_content.add_child(exhibits)
		exhibits.build_demonstrations(sites, course)


func _place_straightaway_exhibit(course: int, target: float, start: int, end: int,
		distances: PackedFloat32Array, reservations: Array[Rect2], sites: Array[Transform3D]) -> void:
	var best_gap := 17.0
	var saving := Transform3D.IDENTITY
	for i in range(maxi(1, start), mini(route.size() - 1, end)):
		var gap := absf(distances[i] - target)
		if gap >= best_gap or route[i].y < -0.16 or route[i].y > 2.4 or _flight_gap(i):
			continue
		if InteriorRoutes.room_at(course, route[i]) != InteriorRoutes.Room.NONE:
			continue
		var forward := (route[i + 1] - route[i - 1]).slide(Vector3.UP).normalized()
		var across := forward.cross(Vector3.UP)
		for side: float in [-1.0, 1.0]:
			var at := route[i] + across * side * (route_widths[i] + 4.3)
			at.y = GROUND_HEIGHT
			var plan := Vector2(at.x, at.z)
			if not _plantable(at, 2.1) or InteriorRoutes.room_at(course, at) != InteriorRoutes.Room.NONE:
				continue
			if reservations.any(func(site: Rect2): return site.grow(3.1).has_point(plan)):
				continue
			best_gap = gap
			saving = Transform3D(Basis.looking_at(-across * side), at)
			break
	if saving != Transform3D.IDENTITY:
		sites.append(saving)
		var plan := Vector2(saving.origin.x, saving.origin.z)
		reservations.append(Rect2(plan - Vector2.ONE * 2.2, Vector2.ONE * 4.4))


func _build_campus_event(course_index: int, reservations: Array[Rect2]) -> CampusEvent:
	_build_verges(course_index)
	var streetscape := CampusStreetscape.new()
	streetscape.name = "Straightaway streetscape"
	_content.add_child(streetscape)
	if course_index == 0:
		streetscape.build_conservatories(_verge_frame(Vector2(103, 0)),
			_surface_material("Conservatory glazing", Color.WHITE, Finish.GLASS, true))
	else:
		streetscape.build_union_shelters(_verge_frame(Vector2(140, 0)))
	var extension := CampusExtensions.decorate(_content, course_index, route, route_widths) as CampusExtensions
	for part: Transform3D in extension.placed:
		CourseDressing.box_footprints(part, _dressing_blocked)
	var event := CampusEvent.new()
	_content.add_child(event)
	if course_index == 0:
		event.setup_bell(_verge_frame(STEAM_GANTRY), _verge_frame(FOUNTAIN_GARDEN))
		event.add_bell_cues(_verge_frame(BELL_APPROACH), _verge_frame(BELL_BANDSTAND))
	else:
		event.setup_union(_verge_frame(UNION_GATEWAY), _verge_frame(FLIGHT_HALL))
		event.add_union_cues(_verge_frame(UNION_APPROACH), _verge_frame(UNION_ROCKET_EXHIBIT))

	for site: Node3D in streetscape.get_children():
		reservations.append(_scenery_footprint(site, site.transform))
	# Only grounded event sites reserve soil. The train and biplane move.
	for site: Node3D in event.grounded_sites:
		reservations.append(_scenery_footprint(site, site.transform))
	var train := event.get_node_or_null("Old Gold locomotive exhibit") as Node3D
	if train != null:
		CourseDressing.box_footprints(train.transform * Transform3D(Basis.from_scale(Vector3(3.8, 4.0, 11.6)),
			Vector3(0, 2.0, 0.25)), _dressing_blocked)
	var compositions := GARDEN_TERRACES if course_index == 0 else UNION_MARQUEES
	for placement: Vector2 in compositions:
		var center := _verge_frame(placement).origin
		reservations.append(Rect2(center.x - 2.0, center.z - 2.0, 4.0, 4.0))
	return event


func _scenery_footprint(site: Node3D, frame: Transform3D) -> Rect2:
	var bounds := Rect2()
	if site is MeshInstance3D and site.mesh != null:
		var box: AABB = frame * site.mesh.get_aabb()
		bounds = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	for child: Node in site.get_children():
		if child is not Node3D:
			continue
		var footprint := _scenery_footprint(child, frame * child.transform)
		if footprint.has_area():
			bounds = bounds.merge(footprint) if bounds.has_area() else footprint
	return bounds


func _build_active_interiors(course: int, reservations: Array[Rect2]) -> void:
	if course >= Venues.FIRST:
		for hall: int in Venues.HALLS[course - Venues.FIRST]:
			VenueHall.new().build(self, hall, reservations)
	if InteriorRoutes.active(course, InteriorRoutes.Room.WALC):
		WalcInterior.build(_content)
	if InteriorRoutes.active(course, InteriorRoutes.Room.STEWART):
		StewartInterior.build(_content)
	if InteriorRoutes.active(course, InteriorRoutes.Room.UNION):
		UnionInterior.build(_content)


func _publish_world_route() -> void:
	# Meshes build from authored sample indices. The race's zero distance can
	# be a different sample; rotate the runtime arrays and triggers together.
	var first: int = _course_data.get("start_sample", 0)
	if first != 0:
		_rotate_race_route(first)
	# Publish distances in the same world coordinates as the scaled meshes.
	route = route.duplicate()
	route_widths = route_widths.duplicate()
	for i in route.size():
		route[i] *= CourseRoute.WORLD_SCALE
		route_widths[i] *= CourseRoute.WORLD_SCALE
	lane_boosts = lane_boosts.duplicate()
	for segment: int in lane_boosts:
		lane_boosts[segment] *= CourseRoute.WORLD_SCALE

	_set_tunnel_camera_span(first)


func _set_tunnel_camera_span(first: int) -> void:
	var trench: Vector4i = _course_data.underpass
	_tunnel_lap_length = 0.0
	if trench.x < 0:
		return
	var entry := posmod(trench.x - first, route.size())
	var exit := posmod(trench.w - first, route.size())
	var exit_distance := 0.0
	for i in route.size():
		if i == entry:
			_tunnel_camera_start = _tunnel_lap_length
		if i == exit:
			exit_distance = _tunnel_lap_length
		var offset := route[(i + 1) % route.size()] - route[i]
		_tunnel_lap_length += Vector2(offset.x, offset.z).length()
	_tunnel_camera_length = fposmod(exit_distance - _tunnel_camera_start, _tunnel_lap_length)


func tunnel_camera_weight(progress: float) -> float:
	if _tunnel_lap_length <= 0.0:
		return 0.0
	# Start easing in before the descent and hold the short rig until it has
	# cleared the uphill exit. Progress wraps at the starting stripe.
	var approach := 24.0 * CourseRoute.WORLD_SCALE
	var at := fposmod(progress - _tunnel_camera_start + approach, _tunnel_lap_length) - approach
	return smoothstep(-approach, 0.0, at) * (1.0 - smoothstep(_tunnel_camera_length,
		_tunnel_camera_length + approach, at))


func _rotate_race_route(first: int) -> void:
	var count := route.size()
	route = route.slice(first) + route.slice(0, first)
	route_widths = route_widths.slice(first) + route_widths.slice(0, first)
	course_banks = course_banks.slice(first) + course_banks.slice(0, first)
	var devices: Array[Vector2i] = []
	for device in course_devices:
		devices.append(Vector2i(posmod(device.x - first, count), device.y))
	devices.sort_custom(func(a: Vector2i, b: Vector2i): return a.x < b.x)
	course_devices = devices
	var lanes := {}
	for segment: int in lane_boosts:
		lanes[posmod(segment - first, count)] = lane_boosts[segment]
	lane_boosts = lanes
	if flight.x >= 0:
		flight = Vector2i(posmod(flight.x - first, count), posmod(flight.y - first, count))
	if crossing_sample >= 0:
		crossing_sample = posmod(crossing_sample - first, count)
	if dynamic_sample >= 0:
		dynamic_sample = posmod(dynamic_sample - first, count)
	if traffic_span.x >= 0:
		traffic_span = Vector2i(posmod(traffic_span.x - first, count), posmod(traffic_span.y - first, count))


func _campus_point(east: float, north: float, elevation: float = 0.0) -> Vector3:
	return Vector3(east * SCALE_METERS, elevation, -north * SCALE_METERS)


func _material(label: String, color: Color, emit: float = 0.0) -> StandardMaterial3D:
	if _materials.has(label):
		return _materials[label]
	var material := StandardMaterial3D.new()
	material.resource_name = label
	material.albedo_color = color
	material.roughness = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emit
	_materials[label] = material
	return material


func _surface_material(label: String, color: Color, finish: Finish, tinted: bool = false,
		baked: bool = false, photographic: bool = true) -> ShaderMaterial:
	if _materials.has(label):
		return _materials[label]
	var material := ShaderMaterial.new()
	material.resource_name = label
	material.shader = SURFACE_SHADER
	material.set_shader_parameter("ink", color)
	material.set_shader_parameter("finish", finish)
	material.set_shader_parameter("tint_vertices", tinted)
	if photographic:
		material.set_shader_parameter("campus_detail", CAMPUS_DETAIL)
	else:
		material.set_shader_parameter("photo_weight", 0.0)
	if baked:
		material.set_shader_parameter("verge_finish", VERGE_FINISHES)
		material.set_shader_parameter("baked_verge", true)
	_materials[label] = material
	return material


func _mesh_node(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	_content.add_child(node)
	return node


func _box(at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var node := _mesh_node(mesh, material)
	node.position = at
	return node


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	for vertex: Vector3 in [a, b, c]:
		surface.set_normal(normal)
		surface.add_vertex(vertex)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_triangle(surface, a, b, c, normal)
	_triangle(surface, a, c, d, normal)


func set_building_range(distance: float) -> void:
	_building_range = distance
	if _exports:
		_exports.set_range(distance)
	if _trees:
		_trees.set_range(distance)


func _build_static_context() -> void:
	# Keep one copy of the shared landmarks mounted for both courses.
	_content = Node3D.new()
	_content.name = "CampusContext"
	add_child(_content)
	_build_context(_layout)


func _build_context(layout: Dictionary) -> void:
	_exports = PurdueMapBuildings.new(SCALE_METERS)
	_exports.streaming = _streams
	_landmark_holder = Node3D.new()
	_landmark_holder.name = "PurdueMap Buildings"
	_landmark_holder.scale = Vector3.ONE * SCALE_METERS
	_content.add_child(_landmark_holder)
	_exports.mount(_content, _purduemap_materials())
	_exports.set_range(_building_range)
	_build_context_facades(layout["buildings"])


## Campus finishes for the pm_* palette of the PurdueMap exports. Their vertex colours
## hold each source material's baked colour, so every finish is tinted.
func _purduemap_materials() -> Dictionary:
	var paint := _surface_material("PurdueMap paint", Color.WHITE, Finish.PRESERVED, true, false, false)
	paint.set_shader_parameter("source_roughness", 0.75)
	var light := _surface_material("PurdueMap light", Color.WHITE, Finish.PRESERVED, true, false, false)
	light.set_shader_parameter("source_roughness", 0.5)
	light.set_shader_parameter("source_emission", Color(1.0, 0.82, 0.55) * 0.35)
	return {
		"pm_brick": _surface_material("Context brick", Color.WHITE, Finish.BRICK, true),
		"pm_stone": _surface_material("Context trim", Color.WHITE, Finish.LIMESTONE, true),
		"pm_glass": _surface_material("Context glazing", Color.WHITE, Finish.GLASS, true),
		"pm_metal": _surface_material("Architectural metal", Color.WHITE, Finish.ENAMEL, true),
		"pm_paint": paint,
		"pm_light": light,
	}


func _build_course_ground(reservations: Array[Rect2]) -> void:
	var tunnel: Vector4i = _course_data.underpass
	var opening := PackedVector2Array()
	var bounds := Rect2()
	if tunnel.x >= 0:
		for i in range(tunnel.x, tunnel.w + 1):
			for side: float in [-1.0, 1.0]:
				var point := route[i] + _track_side(i) * (route_widths[i] * side)
				opening.append(Vector2(point.x, point.z))
		opening = Geometry2D.convex_hull(opening)
		opening.resize(opening.size() - 1)
		bounds = _point_bounds(opening)
	var ground := _surface()
	var plot: Rect2 = _course_data.get("ground_bounds", CAMPUS_GROUND_BOUNDS)
	var terrain := GrassCover.rectangle(plot)
	_flat_outside(ground, terrain, opening, bounds, GROUND_HEIGHT)
	var ground_mesh := ground.commit()
	var turf: Color = _course_data.get("ground_color", Color("#3b6334"))
	var lawn := _mesh_node(ground_mesh, _surface_material("Course ground", turf, Finish.TURF))
	lawn.name = "Campus Ground"
	_mesh_collision(ground_mesh, "Campus Ground Surface")
	var exclusions: Array[PackedVector2Array] = []
	if not opening.is_empty():
		exclusions.append(opening)
	exclusions.append_array(_building_outlines)
	for bounds_3d: AABB in InteriorRoutes.ROOMS.values():
		exclusions.append(GrassCover.rectangle(Rect2(bounds_3d.position.x, bounds_3d.position.z,
			bounds_3d.size.x, bounds_3d.size.z)))
	var paths := _surface()
	for road in _road_lines.size():
		var line := _road_lines[road]
		for i in range(1, line.size()):
			var a := line[i - 1]
			var b := line[i]
			var side := (b - a).normalized().orthogonal() * _road_half_widths[road]
			var pavement := PackedVector2Array([a + side, a - side, b - side, b + side])
			_flat_outside(paths, pavement, opening, bounds, -0.068)
			exclusions.append(pavement)
	_mesh_node(paths.commit(), _surface_material("Campus paths and plazas", Color("#918779"), Finish.PAVING))
	for site in reservations:
		exclusions.append(GrassCover.rectangle(site))
	var grass_edges := PackedVector3Array()
	for i in route.size():
		grass_edges.append(_track_side(i) * (route_widths[i] + 0.34))
	_grass = GrassCover.new()
	_grass.start(route, grass_edges, plot, GROUND_HEIGHT + 0.003, turf, exclusions)


func _flat_outside(surface: SurfaceTool, polygon: PackedVector2Array,
		cutout: PackedVector2Array, bounds: Rect2, height: float) -> void:
	if cutout.is_empty() or not _point_bounds(polygon).intersects(bounds, true):
		_flat_polygon(surface, polygon, height)
		return
	# Keep each outside half-plane, then pass the remaining intersection
	# through the next edge. This leaves a genuine opening without overlaps.
	var remainder := polygon
	var inside_point := Vector2.ZERO
	for point in cutout:
		inside_point += point
	inside_point /= float(cutout.size())
	for index in cutout.size():
		var a := cutout[index]
		var b := cutout[(index + 1) % cutout.size()]
		var normal := (b - a).orthogonal().normalized()
		if normal.dot(inside_point - a) < 0.0:
			normal = -normal
		_flat_polygon(surface, _clip_plane(remainder, a, -normal), height)
		remainder = _clip_plane(remainder, a, normal)
		if remainder.size() < 3:
			break


func _clip_plane(points: PackedVector2Array, at: Vector2, normal: Vector2) -> PackedVector2Array:
	var clipped := PackedVector2Array()
	var last := points[-1]
	var prior := normal.dot(last - at)
	for next in points:
		var distance := normal.dot(next - at)
		if (distance >= 0.0) != (prior >= 0.0):
			clipped.append(last.lerp(next, prior / (prior - distance)))
		if distance >= 0.0:
			clipped.append(next)
		last = next
		prior = distance
	return clipped


func _flat_polygon(surface: SurfaceTool, polygon: PackedVector2Array, height: float) -> void:
	if polygon.size() < 3:
		return
	var first := Vector3(polygon[0].x, height, polygon[0].y)
	for index in range(1, polygon.size() - 1):
		var a := Vector3(polygon[index].x, height, polygon[index].y)
		var b := Vector3(polygon[index + 1].x, height, polygon[index + 1].y)
		var area := (b - first).cross(a - first).y
		if absf(area) > 0.00001:
			if area > 0.0:
				_triangle(surface, first, a, b, Vector3.UP)
			else:
				_triangle(surface, first, b, a, Vector3.UP)


## Loads the old landmark copies that `course` shows and frees the others.
func _show_landmarks(course: int) -> void:
	for id: String in LANDMARKS:
		var shown := _exports.shows_landmark(id, course)
		if shown == _landmarks.has(id):
			continue
		if not shown:
			_race_shells.erase(InteriorRoutes.LANDMARKS.get(id, InteriorRoutes.Room.NONE))
			_landmarks[id].queue_free()
			_landmarks.erase(id)
			continue
		var asset := load(LANDMARK_PATH % id) as PackedScene
		if asset:
			_landmarks[id] = asset.instantiate() as Node3D
			_finish_landmarks(_landmarks[id])
			_landmark_holder.add_child(_landmarks[id])


func _finish_landmarks(campus: Node3D) -> void:
	for object: MeshInstance3D in campus.find_children("*", "MeshInstance3D", true, false):
		var building := String(object.name).split(" ", true, 1)[0]
		var room: int = InteriorRoutes.LANDMARKS.get(building, InteriorRoutes.Room.NONE)
		if room != InteriorRoutes.Room.NONE:
			if not _race_shells.has(room):
				_race_shells[room] = []
			_race_shells[room].append(object)
		for i in object.mesh.get_surface_count():
			var original := object.mesh.surface_get_material(i) as StandardMaterial3D
			if not original:
				continue
			var label := original.resource_name.to_lower()
			# Translate the source materials to the same finishes used by the new streetscape.
			var color := original.albedo_color
			var material: Material
			if "glass" in label or "glazing" in label:
				material = _surface_material(label, color.lerp(Color("#366273"), 0.29).darkened(0.19), Finish.GLASS)
			elif "brick" in label:
				material = _surface_material(label, color.lerp(Color("#a05c45"), 0.34).darkened(0.19), Finish.BRICK)
			elif "limestone" in label or "plaza_concrete" in label or "walkway_concrete" in label or "precast" in label:
				material = _surface_material(label, color.lerp(Color("#baa78c"), 0.43).darkened(0.13), Finish.LIMESTONE)
			elif room != InteriorRoutes.Room.NONE:
				# Keep the source finish outside the race cutaway, down to its base
				# roughness, metallic response, and emissive fixtures.
				var preserved := _surface_material(building + " " + label, color, Finish.PRESERVED, false, false, false)
				preserved.set_shader_parameter("source_roughness", original.roughness)
				preserved.set_shader_parameter("source_metallic", original.metallic)
				if original.emission_enabled:
					preserved.set_shader_parameter("source_emission", original.emission * original.emission_energy_multiplier)
				material = preserved
			if material:
				# Only the selected landmarks need a private material for opening the race wing.
				object.set_surface_override_material(i, material if room == InteriorRoutes.Room.NONE else material.duplicate())


func _update_race_shells(course: int) -> void:
	_show_landmarks(course)
	for room: int in _race_shells:
		var bounds: AABB = InteriorRoutes.ROOMS[room]
		var minimum := bounds.position * CourseRoute.WORLD_SCALE
		var maximum := bounds.end * CourseRoute.WORLD_SCALE
		var enabled := float(InteriorRoutes.active(course, room))
		for object: MeshInstance3D in _race_shells[room]:
			for i in object.mesh.get_surface_count():
				var material := object.get_surface_override_material(i) as ShaderMaterial
				if material:
					material.set_shader_parameter("race_cut_min", Vector4(minimum.x, minimum.y, minimum.z, enabled))
					material.set_shader_parameter("race_cut_max", Vector4(maximum.x, maximum.y, maximum.z, 0))
	_show_course_exports(course)


## Shows the exports that `course` mounts, hides the facades they cover and brings
## back those of the exports the course skips.
func _show_course_exports(course: int) -> void:
	_export_covered.clear()
	if not _exports:
		return
	_exports.show_course(course, route)
	for index: int in _export_candidates:
		if _exports.covers(_export_candidates[index], course):
			_export_covered[index] = true
	for index: int in _export_facades:
		for facade: Node3D in _export_facades[index]:
			facade.visible = not _export_covered.has(index)


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _build_context_facades(buildings: Array) -> void:
	# Generic facades share meshes by map cell, so the camera and sun cull the far side
	# of campus. Each building stays whole in the cell of its centre.
	var chunks: Dictionary[Vector2i, Array] = {}
	var architecture := ContextArchitecture.new(_content, [
		_surface_material("Context brick", Color.WHITE, Finish.BRICK, true),
		_surface_material("Context trim", Color.WHITE, Finish.LIMESTONE, true),
		_surface_material("Context glazing", Color.WHITE, Finish.GLASS, true),
		_surface_material("Architectural metal", Color.WHITE, Finish.ENAMEL, true),
		_surface_material("Context roof", Color.WHITE, Finish.PAVING, true),
		_surface_material("Roof tiles", Color.WHITE, Finish.BRICK, true),
	])
	for index in buildings.size():
		var building: Array = buildings[index]
		var outline := PackedVector2Array()
		var height := float(building[0])
		for i in range(1, building.size()):
			var point: Array = building[i]
			outline.append(Vector2(point[0], point[1]))
		# The two historical Lilly outlines describe portions of the same
		# laboratory now represented by a single modular export.
		if index in [34, 39] and _exports._index_of("lilly_hall") >= 0:
			continue
		if _exports and _exports.covers(outline, PurdueMapBuildings.ANY_COURSE):
			_export_candidates[index] = outline
			# A building covered on every course gets no facade. One covered on some
			# courses only keeps its ContextArchitecture facade for the others, as nodes
			# _show_course_exports can hide. Generic facades share their meshes, so a
			# generic building covered on some courses only has none anywhere.
			if _exports.covers(outline, PurdueMapBuildings.EVERY_COURSE):
				continue
			if not ContextArchitecture.BUILDINGS.has(index):
				push_warning("Layout building %d has no facade on the courses that skip the PurdueMap export over it." % index)
				continue
			var first := _content.get_child_count()
			architecture.build(index, outline)
			_export_facades[index] = _content.get_children().slice(first)
			continue
		if ContextArchitecture.BUILDINGS.has(index):
			architecture.build(index, outline)
			continue
		var cell := _index_cell(_point_bounds(outline).get_center(), FACADE_CELL)
		if not chunks.has(cell):
			chunks[cell] = [_surface(), _surface(), _surface(), _surface(), _surface()]
		var brick: SurfaceTool = chunks[cell][0]
		var stone: SurfaceTool = chunks[cell][1]
		var roof: SurfaceTool = chunks[cell][2]
		var windows: SurfaceTool = chunks[cell][3]
		var metal: SurfaceTool = chunks[cell][4]
		var triangles := Geometry2D.triangulate_polygon(outline)
		var roof_color := Color("#6b6662").lerp(Color("#6f4d3c"), (index % 7) / 6.0)
		roof.set_color(roof_color)
		for triangle in range(0, triangles.size(), 3):
			var a := outline[triangles[triangle]]
			var b := outline[triangles[triangle + 1]]
			var c := outline[triangles[triangle + 2]]
			_triangle(roof, Vector3(a.x, height, a.y), Vector3(b.x, height, b.y), Vector3(c.x, height, c.y), Vector3.UP)
		var winding := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
		var brick_color: Color = MASONRY_COLORS[index % MASONRY_COLORS.size()]
		var stone_color: Color = STONE_COLORS[index % STONE_COLORS.size()]
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			var tangent := a.direction_to(b)
			var outward := Vector2(tangent.y, -tangent.x) * winding
			var distance := a.distance_to(b)
			_facade_panel(brick, a, b, outward, -0.08, height, 0.0, brick_color)
			_facade_panel(stone, a, b, outward, -0.08, 0.48, 0.07, stone_color.darkened(0.15))
			_facade_panel(stone, a, b, outward, height - 0.3, height + 0.05, 0.14, stone_color)
			_facade_panel(stone, a, b, outward, height + 0.05, height + 0.15, 0.24, stone_color.lightened(0.10))
			if distance >= 4.5 and height >= 4.0:
				_facade_bays(stone, windows, metal, a, b, outward, height, index)
	var finishes: Array[Material] = [
		_surface_material("Context brick", Color.WHITE, Finish.BRICK, true),
		_surface_material("Context trim", Color.WHITE, Finish.LIMESTONE, true),
		_surface_material("Context roof", Color.WHITE, Finish.PAVING, true),
		_surface_material("Context glazing", Color.WHITE, Finish.GLASS, true),
		_surface_material("Context mullions", Color.WHITE, Finish.LIMESTONE, true),
	]
	for surfaces: Array in chunks.values():
		for part in finishes.size():
			var mesh: ArrayMesh = surfaces[part].commit()
			if mesh.get_surface_count() == 0:
				continue
			var node := _mesh_node(mesh, finishes[part])
			if part >= FACADE_FLUSH_PARTS:
				# Panes and mullions sit within 6 cm of the brick that already casts for them.
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _facade_panel(surface: SurfaceTool, a: Vector2, b: Vector2, outward: Vector2,
		low: float, high: float, depth: float, color: Color) -> void:
	if high <= low or a.distance_squared_to(b) < 0.0001:
		return
	var face_a := a + outward * depth
	var face_b := b + outward * depth
	var p := Vector3(face_a.x, low, face_a.y)
	var q := Vector3(face_b.x, low, face_b.y)
	var r := Vector3(face_b.x, high, face_b.y)
	var t := Vector3(face_a.x, high, face_a.y)
	var normal := Vector3(outward.x, 0.0, outward.y)
	surface.set_color(color.srgb_to_linear())
	if (r - p).cross(q - p).dot(normal) > 0.0:
		_triangle(surface, p, q, r, normal)
		_triangle(surface, p, r, t, normal)
	else:
		_triangle(surface, p, t, r, normal)
		_triangle(surface, p, r, q, normal)
	# Add returns on raised stonework so sills and cornices read from glancing angles.
	if depth > 0.049:
		var inner_a := a + outward * maxf(0.0, depth - 0.14)
		var inner_b := b + outward * maxf(0.0, depth - 0.14)
		_quad(surface, t, r, Vector3(inner_b.x, high, inner_b.y), Vector3(inner_a.x, high, inner_a.y))
		_quad(surface, q, p, Vector3(inner_a.x, low, inner_a.y), Vector3(inner_b.x, low, inner_b.y))


func _facade_bays(stone: SurfaceTool, glass: SurfaceTool, metal: SurfaceTool, a: Vector2, b: Vector2,
		outward: Vector2, height: float, style: int) -> void:
	var tangent := a.direction_to(b)
	var width := a.distance_to(b)
	var modern := style % 5 == 0 or style % 5 == 3
	var columns := maxi(1, roundi(width / (3.45 if modern else 3.2)))
	var stories := maxi(1, roundi((height - 0.75) / 3.0))
	var spacing := width / columns
	var story_height := (height - 0.52) / stories
	var pane_width := minf(spacing * (0.72 if modern else 0.54), 2.7)
	var trim: Color = STONE_COLORS[style % STONE_COLORS.size()]
	var frame := Color("#59483b") if modern else Color("#59453b").lerp(trim, 0.29)
	for story in stories:
		var sill := story * story_height + minf(0.8, story_height * 0.25)
		var lintel := sill + story_height * (0.54 if modern else 0.49)
		if story > 0 and (modern or story == 1):
			_facade_panel(stone, a, b, outward, sill - 0.23, sill - 0.11, 0.11, trim.darkened(0.09))
		for column in columns:
			var midpoint := a + tangent * ((column + 0.5) * spacing)
			var left := midpoint - tangent * (pane_width * 0.5)
			var right := midpoint + tangent * (pane_width * 0.5)
			var blue := Color("#3e6f86").lerp(Color("#7596a1"), ((column * 7 + story * 13 + style) % 11) / 13.0)
			_facade_panel(glass, left, right, outward, sill, lintel, 0.038, blue)
			_facade_panel(stone, left - tangent * 0.16, right + tangent * 0.16, outward, sill - 0.14, sill + 0.025, 0.15, trim)
			_facade_panel(stone, left - tangent * 0.10, right + tangent * 0.10, outward, lintel - 0.02, lintel + 0.18, 0.10, trim)
			_facade_panel(metal, left - tangent * 0.065, left + tangent * 0.045, outward, sill, lintel, 0.056, frame)
			_facade_panel(metal, right - tangent * 0.045, right + tangent * 0.065, outward, sill, lintel, 0.056, frame)
			_facade_panel(metal, midpoint - tangent * 0.032, midpoint + tangent * 0.032, outward, sill, lintel, 0.056, frame)
			var transom := lintel - (lintel - sill) * 0.26
			_facade_panel(metal, left, right, outward, transom, transom + 0.045, 0.058, frame)


func _verge_frame(placement: Vector2) -> Transform3D:
	var i := CampusExtensions.remap(_course_index, int(placement.x))
	var a := route[i]
	var b := route[(i + 1) % route.size()]
	a.y = 0.0
	b.y = 0.0
	var basis := Basis.looking_at(a.direction_to(b))
	var gain := 0.5 * (float(_course_data.width_gains[i]) + float(_course_data.width_gains[(i + 1) % route.size()]))
	var offset := placement.y + signf(placement.y) * gain
	return Transform3D(basis, a.lerp(b, 0.5) + basis.x * offset)


func _build_verges(course_index: int) -> void:
	if course_index == 0:
		var limestone := _surface_material("Terrace cut limestone", Color("#c6ae86"), Finish.LIMESTONE, false, true)
		var plinth := _surface_material("Terrace weathered stone", Color("#958165"), Finish.LIMESTONE, false, true)
		var bronze := _surface_material("Patinated bronze urns", Color("#536850"), Finish.ENAMEL, false, true)
		var yew := _surface_material("Clipped terrace yew", Color("#446640"), Finish.FOLIAGE)
		var cypress := _surface_material("Terrace cypress", Color("#395a43"), Finish.FOLIAGE)
		var soil := _surface_material("Terrace planting soil", Color("#433529"), Finish.PAVING)
		for i in GARDEN_TERRACES.size():
			var placement: Vector2 = GARDEN_TERRACES[i]
			# Reserve these planted verges for the gantry and fountain garden.
			if placement.x in [STEAM_GANTRY.x, 52.0]:
				continue
			var frame := _verge_frame(placement)
			if InteriorRoutes.room_at(course_index, frame.origin) != InteriorRoutes.Room.NONE:
				continue
			var length := 5.6 if i % 2 == 0 else 4.3
			_verge_box(frame, Vector3(0, 0.09, 0), Vector3(2.35, 0.30, length + 0.36), plinth)
			_verge_box(frame, Vector3(0, 0.39, 0), Vector3(2.20, 0.43, length), limestone)
			_verge_box(frame, Vector3(0, 0.63, 0), Vector3(2.27, 0.12, length + 0.09), limestone)
			_verge_box(frame, Vector3(0, 0.70, 0), Vector3(1.86, 0.06, length - 0.28), soil)
			# The long, clipped bed on entry gives way to a taller stone pier at the exit.
			if i % 2 == 0:
				_verge_tiers(frame, Vector3(0, 0.68, 0), [
					Vector3(0, 1.50, length - 0.38), Vector3(0.44, 1.45, length - 0.42),
					Vector3(0.66, 1.22, length - 0.67), Vector3(0.73, 0.93, length - 0.96),
				], yew)
				if i in [0, 4, 6, 10]:
					var back := signf(placement.y) * 0.49
					_verge_cypress(frame, Vector3(back, 0.73, -1.16), 4.4, cypress)
					_verge_cypress(frame, Vector3(back, 0.73, 1.08), 3.5, cypress)
			else:
				var outer := signf(placement.y) * 0.34
				_verge_tiers(frame, Vector3(outer, 0.66, -0.9), [
					Vector3(0, 1.30, 1.38), Vector3(0.16, 1.30, 1.38), Vector3(0.29, 1.04, 1.10),
					Vector3(1.32, 0.88, 0.94), Vector3(1.43, 1.21, 1.28), Vector3(1.57, 1.21, 1.28),
				], limestone)
				_verge_urn(frame, Vector3(outer, 2.23, -0.9), bronze)
				_verge_tiers(frame, Vector3(0, 0.70, 0.87), [
					Vector3(0, 1.45, 1.74), Vector3(0.50, 1.36, 1.66), Vector3(0.71, 1.08, 1.42),
				], yew)
	else:
		var enamel := _surface_material("Marquee blue-green enamel", Color("#285f68"), Finish.ENAMEL, false, true)
		var bronze := _surface_material("Marquee brushed bronze", Color("#a17a4d"), Finish.ENAMEL, false, true)
		var stone := _surface_material("Marquee honed limestone", Color("#b6a080"), Finish.LIMESTONE, false, true)
		var opal := _material("Marquee amber opal", Color("#f4cc8f"), 0.35)
		for i in UNION_MARQUEES.size():
			var placement: Vector2 = UNION_MARQUEES[i]
			var frame := _verge_frame(placement)
			if InteriorRoutes.room_at(course_index, frame.origin) != InteriorRoutes.Room.NONE:
				continue
			var inward := -signf(placement.y)
			var canopy := i in [1, 3, 4, 5, 7, 9]
			var height := 3.7 if canopy else 2.8
			var lobby_portal := i == 4 or i == 5
			var length := 4.5 if lobby_portal else (3.8 if canopy else 1.62)
			_verge_box(frame, Vector3(0, 0.08, 0), Vector3(1.93, 0.27, length + 0.15), stone)
			_verge_tiers(frame, Vector3.ZERO, [
				Vector3(0.20, 1.36, 1.35), Vector3(0.44, 1.36, 1.35), Vector3(0.57, 1.08, 1.04),
				Vector3(height - 0.55, 0.86, 0.87), Vector3(height, 0.69, 0.80),
			], enamel)
			for z in [-0.26, 0.26]:
				_verge_box(frame, Vector3(inward * 0.49, height * 0.49, z), Vector3(0.17, height - 0.85, 0.075), bronze)
			_verge_box(frame, Vector3(inward * 0.47, height * 0.52, 0), Vector3(0.13, height - 1.27, 0.27), opal)
			_verge_box(frame, Vector3(inward * 0.20, height - 0.03, 0), Vector3(1.63, 0.19, length), enamel)
			_verge_box(frame, Vector3(inward * 0.14, height + 0.13, 0), Vector3(1.41, 0.12, length - 0.19), bronze)
			_verge_box(frame, Vector3(inward * 0.11, height + 0.25, 0), Vector3(1.05, 0.14, length - 0.55), enamel)
			if canopy:
				_verge_box(frame, Vector3(inward * 0.77, height - 0.14, 0), Vector3(0.18, 0.06, length - 0.24), opal)
				for z: float in [-1.0, 1.0]:
					_verge_box(frame, Vector3(inward * 0.15, height - 0.22, z * (length * 0.5 - 0.24)),
						Vector3(1.32, 0.12, 0.18), bronze)
					_verge_box(frame, Vector3(-inward * 0.39, (height - 0.15) * 0.5, z * (length * 0.5 - 0.34)),
						Vector3(0.11, height - 0.15, 0.15), enamel)


func _verge_box(frame: Transform3D, at: Vector3, size: Vector3, material: Material) -> void:
	var detail := _box(frame * at, size, material)
	detail.basis = frame.basis


func _verge_tiers(frame: Transform3D, at: Vector3, tiers: Array, material: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for tier: Vector3 in tiers:
		var ring := PackedVector3Array()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			ring.append(at + Vector3(corner.x * tier.y * 0.5, tier.x, corner.y * tier.z * 0.5))
		rings.append(ring)
	_verge_rings(frame, rings, material)


func _verge_cypress(frame: Transform3D, at: Vector3, height: float, material: Material) -> void:
	_verge_round_profile(frame, at, [
		Vector2(0.00, 0.24), Vector2(0.11, 0.43), Vector2(0.30, 0.51), Vector2(0.54, 0.44),
		Vector2(0.71, 0.35), Vector2(0.86, 0.26), Vector2(0.94, 0.17), Vector2(1.00, 0.03),
	], height, material)


func _verge_urn(frame: Transform3D, at: Vector3, material: Material) -> void:
	_verge_round_profile(frame, at, [
		Vector2(0.00, 0.29), Vector2(0.12, 0.31), Vector2(0.24, 0.22), Vector2(0.38, 0.38),
		Vector2(0.62, 0.51), Vector2(0.73, 0.48), Vector2(0.79, 0.52),
		Vector2(0.85, 0.51), Vector2(0.85, 0.43), Vector2(0.71, 0.39),
	], 1.0, material)


func _verge_round_profile(frame: Transform3D, at: Vector3, profile: Array, height: float, material: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for tier: Vector2 in profile:
		var ring := PackedVector3Array()
		for i in range(16):
			var angle := i * TAU / 16.0
			ring.append(at + Vector3(cos(angle) * tier.y, tier.x * height, sin(angle) * tier.y))
		rings.append(ring)
	_verge_rings(frame, rings, material)


func _verge_rings(frame: Transform3D, rings: Array[PackedVector3Array], material: Material) -> void:
	var surface := _surface()
	for i in range(1, rings.size()):
		var lower := rings[i - 1]
		var upper := rings[i]
		for j in lower.size():
			var next := (j + 1) % lower.size()
			_quad(surface, lower[j], lower[next], upper[next], upper[j])
	var top := rings[rings.size() - 1]
	for i in range(1, top.size() - 1):
		_triangle(surface, top[0], top[i], top[i + 1], Vector3.UP)
	_mesh_node(surface.commit(), material).transform = frame


func _build_tree_inventory(reservations: Array[Rect2]) -> void:
	if _tree_rows.is_empty():
		_tree_rows = CampusTreeInventory.read_rows()
	_trees = CampusTreeInventory.new()
	_trees.name = "GIS campus trees"
	_content.add_child(_trees)
	for row: Array in _tree_rows:
		var point := Vector2(row[1], row[2])
		if not _course_data.get("ground_bounds", CAMPUS_GROUND_BOUNDS).has_point(point):
			continue
		var blocked := false
		for structure in reservations:
			if structure.grow(1.35).has_point(point):
				blocked = true
				break
		if blocked:
			continue
		var at := Vector3(point.x, GROUND_HEIGHT, point.y)
		if _near_room(_course_index, point, 4.5):
			continue
		var distance := _tree_distance(at)
		if distance >= 0.0 and _context_clear(point, 0.26):
			_trees.add_tree(int(row[0]), at, distance)
	_trees.build(_surface_material("Campus tree bark", Color("#604935"), Finish.OAK),
		_surface_material("Campus tree leaves", Color.WHITE, Finish.FOLIAGE, true))
	_trees.set_range(_building_range)


func _verge_distance(point: Vector2, margin: float) -> float:
	var nearest_distance := INF
	for i in _verge_centerline.size():
		var next := (i + 1) % _verge_centerline.size()
		var a := _verge_centerline[i]
		var b := _verge_centerline[next]
		var nearest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance := point.distance_squared_to(nearest)
		var clearance := maxf(_verge_widths[i], _verge_widths[next]) + margin
		if distance < clearance * clearance:
			return -1.0
		nearest_distance = minf(nearest_distance, distance)
	return sqrt(nearest_distance)


func _build_landscape(course_index: int, reservations: Array[Rect2]) -> void:
	var leaf_cards: Array[Transform3D] = []
	var leaf_colors: Array[Color] = []
	var shrubs: Array[Transform3D] = []
	var shrub_colors: Array[Color] = []
	var blossoms: Array[Transform3D] = []
	var blossom_colors: Array[Color] = []
	var blades: Array[Transform3D] = []
	var blade_colors: Array[Color] = []
	var beds: Array[Transform3D] = []
	var greens := [Color("#438345"), Color("#639c40"), Color("#7da33f"), Color("#287554"), Color("#a4ac47")]
	var union := course_index == 1
	var flowers := [Color("#ddcab0"), Color("#e6bb8a"), Color("#a68183")] if union else [
		Color("#f0ac38"), Color("#ffcf58"), Color("#e78a52"), Color("#e6c77d"), Color("#a57cbd")]
	var featured := course_index >= CAMPUS_COURSE_COUNT
	var verge_centers := PackedVector3Array()
	if not featured:
		var compositions := UNION_MARQUEES if union else GARDEN_TERRACES
		for placement: Vector2 in compositions:
			verge_centers.append(_verge_frame(placement).origin)
		if not union:
			# The gantry and fountain garden keep their surroundings open.
			_block_dressing(_verge_frame(STEAM_GANTRY).origin, 6.0)
			_block_dressing(_verge_frame(FOUNTAIN_GARDEN).origin, 6.0)
			verge_centers.append(_verge_frame(Vector2(STEAM_GANTRY.x, -8.0)).origin)
		for composition in verge_centers:
			_block_dressing(composition, 3.5)

	var distance := 0.0
	var next_decor := 7.0
	var decor_index := 0
	for i in route.size():
		var a := route[i]
		var b := route[(i + 1) % route.size()]
		var length := a.distance_to(b)
		var forward := (b - a).slide(Vector3.UP).normalized()
		while next_decor < distance + length:
			var blend := (next_decor - distance) / length
			var center := a.lerp(b, blend)
			var width := lerpf(_verge_widths[i], _verge_widths[(i + 1) % route.size()], blend)
			center.y = GROUND_HEIGHT
			var side := forward.cross(Vector3.UP)
			# These sections have their own trackside composition.
			if not featured and ((not union and i >= 60 and i <= 73) or (union and i >= 201 and i <= 213)):
				next_decor += 15.0 if union else 10.5
				decor_index += 1
				continue
			for sign_value: float in [-1.0, 1.0]:
				var outward := side * sign_value
				var at := center + outward * (width + (3.0 if union else 2.5))
				if InteriorRoutes.room_at(course_index, center) != InteriorRoutes.Room.NONE \
						or InteriorRoutes.room_at(course_index, at) != InteriorRoutes.Room.NONE:
					continue
				if course_index == 1 and absf(at.x - 160.55) < 8.0 and at.z > 140.0 and at.z < 214.0:
					continue
				var occupied := false
				var footprint := Vector2(at.x, at.z)
				for area in reservations:
					if area.grow(2.0).has_point(footprint):
						occupied = true
						break
				for composition in verge_centers:
					if at.distance_squared_to(composition) < 31.0:
						occupied = true
						break
				if occupied:
					continue
				if not _landscape_clear(at, 2.25) or not _context_clear(Vector2(at.x, at.z), 0.85):
					at += outward * 2.5
				if not _landscape_clear(at, 2.25) or not _context_clear(Vector2(at.x, at.z), 0.85) \
						or _trees.has_root_near(at, 2.1):
					continue
				var group := (decor_index + (2 if sign_value < 0 else 0)) % greens.size()
				var basis := Basis.looking_at(forward)
				beds.append(Transform3D(basis.scaled_local(Vector3(2.15, 0.20, 4.5)), at))
				for along: float in [-2.1, 0.0, 2.1]:
					_block_dressing(at + forward * along + outward * 0.35, 1.5)
				for j in range(5):
					var along := (j - 2) * 0.71
					var plant := at + forward * along + outward * _seed.randf_range(-0.40, 0.40)
					var size := _seed.randf_range(0.38, 0.66) if union else _seed.randf_range(0.47, 0.92)
					shrubs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.96, 0.91, 1.10) * size), plant + Vector3.UP * size * 0.29))
					for cluster in range(3):
						var turn := cluster * TAU / 3.0 + j * 0.43
						_leaf_card(leaf_cards, leaf_colors, plant + Vector3.UP * size * 0.42 + Vector3(cos(turn), 0, sin(turn)) * size * 0.29,
							turn, -0.48, size * 0.98, Color("#a7bb82").lerp(Color("#e5cf91"), group / 6.0))
					shrub_colors.append(greens[(group + j % 2) % greens.size()])
					for k in range(2 if union else 4):
						var spread := forward * _seed.randf_range(-0.40, 0.40) + outward * _seed.randf_range(-0.59, 0.53)
						var bloom := plant + spread + Vector3.UP * _seed.randf_range(size * 0.65, size * 0.91)
						var flower_size := _seed.randf_range(0.12, 0.21)
						blossoms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.58, 1.0) * flower_size), bloom))
						blossom_colors.append(flowers[(group + k % 2) % flowers.size()])
				for j in range(12):
					var plant := at + forward * _seed.randf_range(-3.15, 3.15) + outward * _seed.randf_range(0.88, 1.52)
					var size := _seed.randf_range(0.28, 0.65)
					var rotation_basis := Basis(Vector3.UP, _seed.randf() * TAU).scaled(Vector3.ONE * size)
					blades.append(Transform3D(rotation_basis, plant))
					blade_colors.append(greens[(group + j) % greens.size()].lightened(0.08))
			next_decor += 15.0 if union else 10.5
			decor_index += 1
		distance += length

	var crown := SphereMesh.new()
	crown.radial_segments = 12
	crown.rings = 7
	var bud := SphereMesh.new()
	bud.radial_segments = 6
	bud.rings = 3
	var leaves := _surface_material("Sunlit leaves", Color.WHITE, Finish.FOLIAGE, true)
	var shrub_mesh := MeshLods.build(crown)
	_plant_batch(shrub_mesh, leaves, shrubs, shrub_colors)
	_plant_batch(MeshLods.build(bud), leaves, blossoms, blossom_colors)
	_plant_batch(shrub_mesh, _material("Garden mulch", Color("#584535")), beds)
	_plant_batch(_grass_blades(), leaves, blades, blade_colors)
	_build_leaf_cards(leaf_cards, leaf_colors)


func _landscape_verge_widths() -> PackedFloat32Array:
	var widths := PackedFloat32Array()
	for i in route.size():
		var width := route_widths[i]
		for span: Vector2i in _course_data.rolling_grades:
			if i >= span.x and i <= span.y:
				width += maxf(0.0, _embankment_toe_offset(route[i].y))
				break
		widths.append(width * _track_side(i).length())
	return widths


## A surveyed tree's distance from the route centre line, or -1 where it would
## stand on the verge. Trees beyond the crown reach all get plain crowns, so only
## the segments filed within that reach are measured.
func _tree_distance(at: Vector3) -> float:
	if not _landscape_clear(at, 2.15):
		return -1.0
	var point := Vector2(at.x, at.z)
	var count := _verge_centerline.size()
	var nearest_distance := INF
	for i: int in _tree_cells.get(_index_cell(point, TREE_CELL), PackedInt32Array()):
		var nearest := Geometry2D.get_closest_point_to_segment(point, _verge_centerline[i], _verge_centerline[(i + 1) % count])
		nearest_distance = minf(nearest_distance, point.distance_squared_to(nearest))
	return sqrt(nearest_distance)


func _landscape_clear(at: Vector3, radius: float) -> bool:
	var point := Vector2(at.x, at.z)
	if radius < 0.0 or radius > VERGE_REACH - 0.01:
		return _verge_distance(point, radius) >= 0.0
	var cell_segments: PackedInt32Array = _verge_cells.get(_index_cell(point, VERGE_CELL), PackedInt32Array())
	for i: int in cell_segments:
		var next := (i + 1) % _verge_centerline.size()
		var nearest := Geometry2D.get_closest_point_to_segment(point, _verge_centerline[i], _verge_centerline[next])
		var clearance := maxf(_verge_widths[i], _verge_widths[next]) + radius
		if point.distance_squared_to(nearest) < clearance * clearance:
			return false
	return true


func _index_verge_segments() -> void:
	_verge_cells.clear()
	_tree_cells.clear()
	for i in _verge_centerline.size():
		var next := (i + 1) % _verge_centerline.size()
		var bounds := Rect2(_verge_centerline[i], Vector2.ZERO).expand(_verge_centerline[next])
		_file_in_cells(_verge_cells, bounds.grow(maxf(_verge_widths[i], _verge_widths[next]) + VERGE_REACH), i, VERGE_CELL)
		_file_in_cells(_tree_cells, bounds.grow(CampusTreeInventory.CROWN_REACH), i, TREE_CELL)


static func _index_cell(point: Vector2, size: float) -> Vector2i:
	return Vector2i(floori(point.x / size), floori(point.y / size))


static func _file_in_cells(cells: Dictionary[Vector2i, PackedInt32Array], bounds: Rect2, item: int, size: float) -> void:
	var first := _index_cell(bounds.position, size)
	var last := _index_cell(bounds.end, size)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)
			var items: PackedInt32Array = cells.get(cell, PackedInt32Array())
			items.append(item)
			cells[cell] = items


func _prepare_plant_clearance() -> void:
	for building: Array in _layout["buildings"]:
		var outline := _layout_points(building)
		_file_in_cells(_building_cells, _point_bounds(outline).grow(CONTEXT_REACH), _building_outlines.size(), CONTEXT_CELL)
		_every_building.append(_building_outlines.size())
		_building_outlines.append(outline)
		_building_bounds.append(_point_bounds(outline))
	for road: Array in _layout["roads"]:
		var line := _layout_points(road)
		_file_in_cells(_road_cells, _point_bounds(line).grow(road[0] * 0.5 + CONTEXT_REACH), _road_lines.size(), CONTEXT_CELL)
		_every_road.append(_road_lines.size())
		_road_lines.append(line)
		_road_bounds.append(_point_bounds(line))
		_road_half_widths.append(road[0] * 0.5)


func _layout_points(row: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(1, row.size()):
		points.append(Vector2(row[i][0], row[i][1]))
	return points


func _point_bounds(points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds


func _plantable(at: Vector3, clearance: float) -> bool:
	return _landscape_clear(at, 0.75 + clearance) and _context_clear(Vector2(at.x, at.z), clearance)


## Paths and plazas only count when `paving_blocks` is set, so festival props
## can stand on paving while trees and shrubs keep off it.
func _context_clear(point: Vector2, clearance: float, paving_blocks := true) -> bool:
	# Pad the broad phase for rounding and Rect2's exclusive right and bottom edges.
	var margin := absf(clearance) + 0.01
	var clearance_squared := clearance * clearance
	var buildings := _every_building
	var roads := _every_road
	if clearance >= 0.0 and margin <= CONTEXT_REACH:
		var cell := _index_cell(point, CONTEXT_CELL)
		buildings = _building_cells.get(cell, PackedInt32Array())
		roads = _road_cells.get(cell, PackedInt32Array())
	for building: int in buildings:
		if not _building_bounds[building].grow(margin).has_point(point):
			continue
		var outline := _building_outlines[building]
		if Geometry2D.is_point_in_polygon(point, outline):
			return false
		for i in outline.size():
			var nearest := Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])
			if point.distance_squared_to(nearest) < clearance_squared:
				return false
	# The PurdueMap exports shown on this course reach past the layout outlines.
	if _exports and not _exports.clear_of(point, clearance):
		return false
	if not paving_blocks:
		return true
	for road: int in roads:
		var distance := _road_half_widths[road] + clearance
		if not _road_bounds[road].grow(absf(distance) + 0.01).has_point(point):
			continue
		var line := _road_lines[road]
		var distance_squared := distance * distance
		for i in range(1, line.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(point, line[i - 1], line[i])
			if point.distance_squared_to(nearest) < distance_squared:
				return false
	return true


func _leaf_card(cards: Array[Transform3D], colors: Array[Color], at: Vector3, turn: float,
		lean: float, size: float, tint: Color) -> void:
	var basis := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, lean)
	cards.append(Transform3D(basis.scaled(Vector3(size, size * 0.88, 1.0)), at))
	# The alpha-cut texture carries the main color. Instance tint shifts species and sun exposure.
	colors.append(tint)


func _build_leaf_cards(cards: Array[Transform3D], colors: Array[Color]) -> void:
	var path := "res://art/foliage.png"
	if not ResourceLoader.exists(path):
		return
	var quad := QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE_SHADER
	material.set_shader_parameter("canopy", load(path) as Texture2D)
	if cards.is_empty():
		return
	for batch in _plant_batch(quad, material, cards, colors):
		batch.name = "Wind animated canopy and shrub leaf cards"
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Plants one batch per map cell, so the beds behind the camera or beyond the sun's
## shadows are culled. Returns the batches.
func _plant_batch(mesh: Mesh, material: Material, transforms: Array[Transform3D],
		colors: Array[Color] = []) -> Array[MultiMeshInstance3D]:
	var cells: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in transforms.size():
		var at := transforms[i].origin
		_file_in_cells(cells, Rect2(at.x, at.z, 0.0, 0.0), i, PLANT_CELL)
	var batches: Array[MultiMeshInstance3D] = []
	for items: PackedInt32Array in cells.values():
		var node := _multimesh(mesh, material, items.size(), not colors.is_empty())
		var largest := 1.0
		for slot in items.size():
			var placed := transforms[items[slot]]
			node.multimesh.set_instance_transform(slot, placed)
			if node.multimesh.use_colors:
				node.multimesh.set_instance_color(slot, colors[items[slot]].srgb_to_linear())
			var size := placed.basis.get_scale().abs()
			largest = maxf(largest, maxf(size.x, maxf(size.y, size.z)))
		MeshLods.fit(node, largest)
		batches.append(node)
	return batches


func _grass_blades() -> ArrayMesh:
	var surface := _surface()
	for i in range(7):
		var phi := i * TAU / 7.0
		var direction := Vector3(sin(phi), 0.0, cos(phi))
		var right := direction.cross(Vector3.UP) * 0.045
		var base := direction * (0.026 * i)
		var knee := base + direction * 0.13 + Vector3.UP * 0.42
		var tip := knee + direction * 0.24 + Vector3.UP * (0.19 + 0.02 * i)
		_quad(surface, base - right, base + right, knee + right * 0.62, knee - right * 0.62)
		_triangle(surface, knee - right * 0.62, knee + right * 0.62, tip, (tip - knee).cross(right).normalized())
	return surface.commit()


func _multimesh(mesh: Mesh, material: Material, count: int, colored: bool = false) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = colored
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	_content.add_child(node)
	return node


func _track_side(i: int) -> Vector3:
	return _road_sides[i]


func _flight_gap(segment: int) -> bool:
	return segment > flight.x and segment < flight.y


func _road_side(i: int) -> Vector3:
	var side := _track_side(i)
	return side - Vector3.UP * tan(course_banks[i])


func _corner_kerb(segment: int, edge: float) -> bool:
	for span: Vector3i in _course_data.corner_spans:
		if segment >= span.x and segment <= span.y and edge == span.z:
			return true
	return false


func _build_track(course_index: int) -> void:
	var union := course_index == 1
	var road := _surface()
	var alternate := _surface()
	var interior_decks := {}
	var interior_rail := _surface()
	var interior_wall := _surface()
	var magnets := _surface()
	var has_alternate := false
	var has_magnets := false
	var trench: Vector4i = _course_data.underpass
	var wall := _surface()
	var camera_wall := _surface()
	var shoulder := _surface()
	var paint := _surface()
	var accent := _surface()
	var rail := _surface()
	for i in route.size():
		var gap := _flight_gap(i)
		var next := (i + 1) % route.size()
		var a := route[i]
		var b := route[next]
		var side_a := _road_side(i)
		var side_b := _road_side(next)
		var wall_a := route_widths[i]
		var wall_b := route_widths[next]
		var width_a := wall_a - 0.35
		var width_b := wall_b - 0.35
		var banked := absf(course_banks[i]) > 0.035 or absf(course_banks[next]) > 0.035
		var room := InteriorRoutes.room_at(course_index, a.lerp(b, 0.5))
		if not gap:
			var pavement: SurfaceTool
			if room != InteriorRoutes.Room.NONE:
				if not interior_decks.has(room):
					interior_decks[room] = _surface()
				pavement = interior_decks[room]
				width_a = wall_a
				width_b = wall_b
			else:
				var differentiated := banked or (i >= trench.x and i < trench.w)
				has_alternate = has_alternate or differentiated
				pavement = alternate if differentiated else road
			var graded := not is_equal_approx(a.y, b.y)
			var tilted := not is_zero_approx(course_banks[i]) or not is_zero_approx(course_banks[next])
			if graded or tilted:
				# Split at the sampled centerline so a grade across a turn does not twist the pavement.
				_track_quad(pavement, a + side_a * width_a, a, b, b + side_b * width_b, Vector2(0.0, 0.5))
				_track_quad(pavement, a, a - side_a * width_a, b - side_b * width_b, b, Vector2(0.5, 1.0))
			else:
				_track_quad(pavement, a + side_a * width_a, a - side_a * width_a,
					b - side_b * width_b, b + side_b * width_b)
		for edge: float in [-1.0, 1.0]:
			var outer_a := a + side_a * (edge * wall_a)
			var outer_b := b + side_b * (edge * wall_b)
			# Continue the camera boundary above the low rails and through flight gaps.
			_quad(camera_wall, outer_a + Vector3.DOWN * 4.0, outer_b + Vector3.DOWN * 4.0,
				outer_b + Vector3.UP * 12.0, outer_a + Vector3.UP * 12.0)
			if gap:
				continue
			if room != InteriorRoutes.Room.NONE:
				if banked:
					has_magnets = true
					_track_strip(magnets, outer_a, outer_b, side_a, side_b, edge, -1.17, -1.02, 0.030)
				_quad(interior_wall, outer_a, outer_b, outer_b + Vector3.UP * 0.30, outer_a + Vector3.UP * 0.30)
				_track_strip(interior_rail, outer_a, outer_b, side_a, side_b, edge, -0.07, 0.07, 0.30)
				continue
			_quad(wall, outer_a, outer_b, outer_b + Vector3.UP * 0.73, outer_a + Vector3.UP * 0.73)
			_track_strip(shoulder, outer_a, outer_b, side_a, side_b, edge, -0.57, 0.0, 0.017)
			_track_strip(paint, outer_a, outer_b, side_a, side_b, edge, -0.79, -0.68, 0.013)
			_track_strip(rail, outer_a, outer_b, side_a, side_b, edge, -0.075, 0.075, 0.743)
			if banked:
				has_magnets = true
				_track_strip(magnets, outer_a, outer_b, side_a, side_b, edge, -1.17, -1.02, 0.030)
			if _corner_kerb(i, edge):
				_track_strip(accent, outer_a, outer_b, side_a, side_b, edge, -0.55, -0.13, 0.032)
	var asphalt := road.commit()
	var barriers := wall.commit()
	var apron_color := Color("#7a6958") if union else Color("#9b8f75")
	var kerb_color := Color("#c18a5a") if union else Color("#e5c183")
	var cap_color := Color("#a88756") if union else Color("#ac976e")
	var barrier_color := Color("#2c6c70") if union else Color("#867557")
	var asphalt_color := Color("#42444c") if union else Color("#404952")
	if course_index >= FEATURED_COURSE_START:
		kerb_color = FEATURED_ACCENTS[course_index - FEATURED_COURSE_START]
	_mesh_node(asphalt, _surface_material("Dressed race asphalt", asphalt_color, Finish.ASPHALT))
	if not interior_decks.is_empty():
		var edging := _material("Indoor lane edging", Color("#77726a"))
		edging.roughness = 0.53
		var cap := _material("Indoor bronze lane cap", Color("#98764f"))
		cap.metallic = 0.68
		cap.roughness = 0.39
		for room in interior_decks:
			var deck: Mesh = interior_decks[room].commit()
			_mesh_node(deck, _interior_floor_material(room)).name = "Indoor race floor"
			_mesh_collision(deck, "Indoor track surface", 1 | CourseRoute.CAMPUS_WHEEL_SURFACE_LAYER)
		_mesh_node(interior_wall.commit(), edging)
		_mesh_node(interior_rail.commit(), cap)
	if has_alternate:
		var surface := alternate.commit()
		_mesh_node(surface, _surface_material("Tunnel and bank pavement", asphalt_color.lightened(0.14), Finish.PAVING))
		_mesh_collision(surface, "Alternate track surface", 1 | CourseRoute.CAMPUS_WHEEL_SURFACE_LAYER)
	if has_magnets:
		var strips := _mesh_node(magnets.commit(), _material("Magnetic bank edge strips", Color("#65e9f2"), 0.64))
		strips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node(shoulder.commit(), _surface_material("Track apron", apron_color, Finish.KERB, false, false, false))
	_mesh_node(paint.commit(), _surface_material("Race edge paint", Color("#e1dace"), Finish.TRACK_PAINT, false, false, false))
	_mesh_node(accent.commit(), _surface_material("Inside turn kerbs", kerb_color, Finish.KERB, false, false, false))
	_mesh_node(rail.commit(), _surface_material("Barrier top cap", cap_color, Finish.PAVING, false, true))
	var barrier_finish := Finish.ENAMEL if union else Finish.LIMESTONE
	var facing := _surface_material("Course barrier facing", barrier_color, barrier_finish, false, true)
	facing.set_shader_parameter("barrier_profile", 2 if union else 1)
	_mesh_node(barriers, facing)
	_mesh_collision(asphalt, "Track Surface", 1 | CourseRoute.CAMPUS_WHEEL_SURFACE_LAYER)
	_mesh_collision(barriers, "Track Barrier")
	_mesh_collision(camera_wall.commit(), "Course camera boundary", CAMERA_LAYER)
	_build_turn_markings(course_index)
	_track_markings(course_index)


func _interior_floor_material(room: InteriorRoutes.Room) -> Material:
	if room >= InteriorRoutes.Room.MACKEY:
		return VenueHall.floor_material(room - InteriorRoutes.Room.MACKEY)
	match room:
		InteriorRoutes.Room.WALC:
			return WalcInterior.floor_material()
		InteriorRoutes.Room.STEWART:
			return StewartInterior.floor_material()
		_:
			return UnionInterior.floor_material()


func _build_course_structures(course: int) -> void:
	var trench: Vector4i = _course_data.underpass
	var masonry := _surface_material("Course retaining masonry", Color("#9a745a") if course == 0
		else Color("#a38f70"), Finish.BRICK if course == 0 else Finish.LIMESTONE)
	if trench.x >= 0:
		_build_underpass(trench, masonry)
		var stone := _surface_material("Underpass dressed stone", Color("#cdbb98") if course == 0
			else Color("#ddd0b6"), Finish.LIMESTONE)
		UnderpassDressing.new().build(self, trench, course, stone)
	_build_embankments(course, masonry)
	if flight.x >= 0:
		_build_flight()
	_build_course_pads()


func _build_underpass(trench: Vector4i, masonry: Material) -> void:
	var tunnel_edge := _surface()
	var roof_underside := _surface()
	var roof_ground := _surface()
	var steel := _material("Course works galvanized steel", Color("#465459"))
	var fixture := _material("Underpass fixture", Color("#ffd897"), 1.05)
	var deep := _material("Underpass underside", Color("#4e4740"))
	for i in range(trench.x, trench.w):
		var a := route[i]
		var b := route[i + 1]
		var edge_a := _track_side(i) * (route_widths[i] + 0.06)
		var edge_b := _track_side(i + 1) * (route_widths[i + 1] + 0.06)
		for sign_value: float in [-1.0, 1.0]:
			var floor_a := a + edge_a * sign_value - Vector3.UP * 0.12
			var floor_b := b + edge_b * sign_value - Vector3.UP * 0.12
			var top_a := Vector3(floor_a.x, 0.10, floor_a.z)
			var top_b := Vector3(floor_b.x, 0.10, floor_b.z)
			if sign_value < 0.0:
				_quad(tunnel_edge, floor_b, floor_a, top_a, top_b)
			else:
				_quad(tunnel_edge, floor_a, floor_b, top_b, top_a)
		if i < trench.y or i >= trench.z:
			continue
		var roof_a := Vector3(a.x, -0.36, a.z)
		var roof_b := Vector3(b.x, -0.36, b.z)
		_quad(roof_underside, roof_a - edge_a, roof_a + edge_a, roof_b + edge_b, roof_b - edge_b)
		_quad(roof_ground, roof_a + edge_a + Vector3.UP * 0.28, roof_a - edge_a + Vector3.UP * 0.28,
			roof_b - edge_b + Vector3.UP * 0.28, roof_b + edge_b + Vector3.UP * 0.28)
		if i % 2 == trench.y % 2:
			var forward := a.direction_to(b)
			var middle := Vector3(a.x, -0.39, a.z).lerp(Vector3(b.x, -0.39, b.z), 0.5)
			var direction := atan2(forward.x, forward.z)
			_oriented_box(middle, Vector3(3.25, 0.09, 0.21), fixture, direction)
			var light := OmniLight3D.new()
			light.light_color = Color("#ffddb5")
			light.light_energy = 2.6
			light.omni_range = 13.5
			_content.add_child(light)
			light.position = middle - Vector3.UP * 0.32
	_mesh_node(tunnel_edge.commit(), masonry).name = "Underpass retaining walls"
	var ceiling := roof_underside.commit()
	_mesh_node(ceiling, deep).name = "Underpass ceiling"
	_mesh_collision(ceiling, "Underpass camera ceiling", CAMERA_LAYER)
	var roof_finish := _surface_material("Underpass lawn above", Color("#3b6334"), Finish.TURF)
	_mesh_node(roof_ground.commit(), roof_finish).name = "Underpass ground cover"
	var portal := route[trench.y]
	var portal_forward := route[trench.y].direction_to(route[trench.y + 1])
	var portal_heading := atan2(portal_forward.x, portal_forward.z)
	var lintel := Vector3(portal.x, -0.28, portal.z)
	_oriented_box(lintel, Vector3(route_widths[trench.y] * 2.0 + 0.8, 0.70, 0.38), steel, portal_heading)
	_label(_course_data.tunnel_name,
		lintel - portal_forward * 0.21, -portal_forward, 0.024)


func _build_embankments(course: int, masonry: Material) -> void:
	var foundation := _surface()
	var earthworks := _surface()
	var bank_foot := _surface()
	for i in route.size():
		var next := (i + 1) % route.size()
		var a := route[i]
		var b := route[next]
		if maxf(a.y, b.y) <= 0.12 or _flight_gap(i):
			continue
		var landscaped := _segment_in_spans(i, _course_data.rolling_grades) and course < Venues.FIRST
		for side: float in [-1.0, 1.0]:
			var outward_a := _road_side(i) * side
			var outward_b := _road_side(next) * side
			var top_a := a + outward_a * route_widths[i] + Vector3.UP * 0.02
			var top_b := b + outward_b * route_widths[next] + Vector3.UP * 0.02
			var bottom_a := Vector3(top_a.x, -0.09, top_a.z)
			var bottom_b := Vector3(top_b.x, -0.09, top_b.z)
			if landscaped:
				# The gravel toe and grass slope taper away with the road grade.
				var ledge_a := top_a + outward_a * (0.18 + a.y * 0.44) + Vector3.DOWN * (a.y * 0.40)
				var ledge_b := top_b + outward_b * (0.18 + b.y * 0.44) + Vector3.DOWN * (b.y * 0.40)
				var foot_a := bottom_a + outward_a * _embankment_toe_offset(a.y)
				var foot_b := bottom_b + outward_b * _embankment_toe_offset(b.y)
				_course_bank_quad(earthworks, top_a, top_b, ledge_a, ledge_b, side)
				_course_bank_quad(bank_foot, ledge_a, ledge_b, foot_a, foot_b, side)
				continue
			if side > 0.0:
				_quad(foundation, bottom_b, bottom_a, top_a, top_b)
			else:
				_quad(foundation, bottom_a, bottom_b, top_b, top_a)
	_mesh_node(foundation.commit(), masonry).name = "Raised deck foundations"
	var bank_color := Color("#486139") if course == 0 else Color("#546843")
	_mesh_node(earthworks.commit(), _surface_material("Crest bank grass", bank_color, Finish.TURF)).name = "Crest embankments"
	var gravel_color := Color("#75715c") if course == 0 else Color("#8d8370")
	_mesh_node(bank_foot.commit(), _surface_material("Crest bank gravel", gravel_color, Finish.LIMESTONE)).name = "Embankment rock toes"


func _segment_in_spans(segment: int, spans: Array) -> bool:
	for span: Vector2i in spans:
		if segment >= span.x and segment < span.y:
			return true
	return false


func _embankment_toe_offset(height: float) -> float:
	return 0.40 + height * 0.86


func _build_flight() -> void:
	var steel := _material("Course works galvanized steel", Color("#465459"))
	var turquoise := _material("Flight marker teal", Color("#65eadf"), 0.7)
	_flight_portal(flight.x + 1, steel, turquoise, false)
	_flight_portal(flight.y, steel, turquoise, true)
	var channel := _surface()
	for i in range(flight.x + 1, flight.y):
		var a := Vector3(route[i].x, 0.018, route[i].z)
		var b := Vector3(route[i + 1].x, 0.018, route[i + 1].z)
		var side_a := _track_side(i) * route_widths[i]
		var side_b := _track_side(i + 1) * route_widths[i + 1]
		_quad(channel, a + side_a, a - side_a, b - side_b, b + side_b)
	_mesh_node(channel.commit(), _surface_material("Glider crossing plaza", Color("#437478"), Finish.PAVING)).name = "Glider crossing plaza"


func _course_bank_quad(surface: SurfaceTool, inner_a: Vector3, inner_b: Vector3,
		outer_a: Vector3, outer_b: Vector3, side: float) -> void:
	if side > 0.0:
		_quad(surface, outer_a, inner_a, inner_b, outer_b)
	else:
		_quad(surface, inner_a, outer_a, outer_b, inner_b)


func _flight_portal(index: int, steel: Material, light: Material, landing: bool) -> void:
	var at := route[index]
	var side := _track_side(index)
	var direction := route[index].direction_to(route[index + 1])
	var heading := atan2(direction.x, direction.z)
	for sign_value: float in [-1.0, 1.0]:
		var end := at + side * sign_value * route_widths[index]
		_block_dressing(end, 0.8)
		_oriented_box(end + Vector3.UP * 0.94, Vector3(0.29, 1.88, 0.60), steel, heading)
		_oriented_box(end + Vector3.UP * 1.89, Vector3(0.34, 0.19, 0.65), light, heading)
	_oriented_box(at - Vector3.UP * 0.15, Vector3(2.0 * route_widths[index], 0.28, 0.31), steel, heading)
	if landing:
		return
	var sign_at := at + side * (route_widths[index] + 0.5) + Vector3.UP * 1.6
	_block_dressing(sign_at, 1.0)
	_oriented_box(sign_at, Vector3(1.20, 0.51, 0.18), steel, heading)
	_label("GLIDE", sign_at - direction * 0.105, -direction, 0.014)


func _build_course_pads() -> void:
	var markings: Array[SurfaceTool] = [_surface(), _surface(), _surface(), _surface()]
	var panel := _surface()
	for device in course_devices:
		var segment := device.x
		var a := route[segment]
		var b := route[segment + 1]
		var delta := b - a
		var forward := delta.normalized()
		var outward := _road_side(segment).lerp(_road_side(segment + 1), 0.5)
		var center := a.lerp(b, 0.5) + Vector3.UP * 0.045
		var half_width := (route_widths[segment] + route_widths[segment + 1]) * 0.5 - 0.76
		if lane_boosts.has(segment):
			var lane: Vector2 = lane_boosts[segment]
			center += outward * lane.x
			half_width = lane.y
		var depth := minf(1.25, delta.length() * 0.40)
		_quad(panel, center + outward * half_width - forward * depth,
			center - outward * half_width - forward * depth,
			center - outward * half_width + forward * depth,
			center + outward * half_width + forward * depth)
		var face := markings[device.y]
		for lane: float in [-0.69, -0.23, 0.23, 0.69]:
			var stamp := center + outward * half_width * lane + Vector3.UP * 0.025
			var tip := stamp + forward * depth * 0.72
			var tail := stamp - forward * depth * 0.63
			var inset := forward * depth * 0.38
			for side: float in [-1.0, 1.0]:
				var wing := outward * side * half_width * 0.16
				if side > 0.0:
					_quad(face, tip, tip - inset, tail + wing, tail + wing + inset)
				else:
					_quad(face, tip, tail + wing + inset, tail + wing, tip - inset)
	_mesh_node(panel.commit(), _material("Course pad graphite", Color("#162329"))).name = "Course pad panels"
	var labels := ["Speed strip", "Bounce strip", "Glider launch strip", "Trick crest strip"]
	var colors := [Color("#f7bd45"), Color("#fc826e"), Color("#56dce6"), Color("#bfa3fa")]
	for index in markings.size():
		_mesh_node(markings[index].commit(), _material(labels[index], colors[index], 0.80)).name = labels[index]


func _build_turn_markings(course_index: int) -> void:
	var surface := _surface()
	var boards := _surface()
	var arrows := _surface()
	var has_boards := false
	var spans: Array = _course_data.corner_spans
	var previous: Vector3i = spans.back()
	for span: Vector3i in spans:
		var available := 0.0
		var segment := (previous.y + 1) % route.size()
		while segment != span.x and available < 26.0:
			var next := (segment + 1) % route.size()
			available += route[segment].distance_to(route[next])
			segment = next
		# Keep consecutive turns distinct. The second bend in the S uses a
		# single mark just past turn-in, where no straight approach remains.
		if available < 8.0:
			_turn_marking(surface, route[span.x], route[span.x].direction_to(route[span.x + 1]), span.z)
		else:
			for distance: float in [6.0, 14.0, 22.0]:
				if distance + 1.0 < available:
					var approach := _approach_frame(span.x, distance)
					_turn_marking(surface, approach.origin, -approach.basis.z, span.z)
			if available >= 18.0:
				var first_board_distance := minf(30.0, available - 3.0)
				for setback: float in [0.0, 4.0, 8.0]:
					var approach := _approach_frame(span.x, first_board_distance - setback)
					if _turn_board(boards, arrows, approach, span.z):
						has_boards = true
						break
		previous = span
	var color := Color("#f0d494") if course_index == 0 else Color("#98ded9")
	if course_index >= FEATURED_COURSE_START:
		color = FEATURED_ACCENTS[course_index - FEATURED_COURSE_START]
	var marks := _mesh_node(surface.commit(), _surface_material("Turn approach paint", color, Finish.TRACK_PAINT, false, false, false))
	marks.name = "Turn approach markings"
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if has_boards:
		var board_color := Color("#38291c") if course_index == 0 else Color("#133d48")
		var backings := _mesh_node(boards.commit(), _material("Turn board backing", board_color))
		backings.name = "Turn board backings"
		backings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var faces := _mesh_node(arrows.commit(), _material("Turn board arrow", color, 0.11))
		faces.name = "Turn board arrows"
		faces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _approach_frame(turn: int, remaining: float) -> Transform3D:
	var next := turn
	var segment := posmod(next - 1, route.size())
	while route[segment].distance_to(route[next]) < remaining:
		remaining -= route[segment].distance_to(route[next])
		next = segment
		segment = posmod(next - 1, route.size())
	var forward := route[segment].direction_to(route[next])
	return Transform3D(Basis.looking_at(forward), route[next] - forward * remaining)


func _turn_marking(surface: SurfaceTool, point: Vector3, forward: Vector3, inside: float) -> void:
	var inward := forward.cross(Vector3.UP) * inside
	var center := point - inward * 2.85 + Vector3.UP * 0.023
	var direction := (forward * 0.48 + inward).normalized()
	var crossbar := direction.cross(Vector3.UP)
	var tip := center + direction * 0.63
	var notch := center + direction * 0.20
	for edge: float in [-1.0, 1.0]:
		var wing := center - direction * 0.58 + crossbar * (edge * 0.62)
		var inner := wing + direction * 0.30 - crossbar * (edge * 0.10)
		_triangle(surface, tip, wing, inner, Vector3.UP)
		_triangle(surface, tip, inner, notch, Vector3.UP)


func _turn_board(backing: SurfaceTool, arrows: SurfaceTool, approach: Transform3D, inside: float) -> bool:
	if InteriorRoutes.room_at(_course_index, approach.origin) != InteriorRoutes.Room.NONE:
		return false
	var right := approach.basis.x
	var toward_driver := approach.basis.z
	var anchor := approach.origin - right * (inside * 6.65)
	if not _plantable(anchor, 1.05):
		anchor = approach.origin + right * (inside * 6.65)
		if not _plantable(anchor, 1.05):
			return false
	var center := anchor + Vector3.UP * 1.92
	_block_dressing(anchor, 1.2)
	var half_width := right * 0.97
	var half_height := Vector3.UP * 0.48
	_quad(backing, center - half_width - half_height, center + half_width - half_height,
		center + half_width + half_height, center - half_width + half_height)
	var post := right * 0.074
	_quad(backing, anchor - post, anchor + post, center + post, center - post)
	var direction := right * inside
	var face := center + toward_driver * 0.015
	for offset: float in [-0.36, 0.36]:
		var mark := face + right * offset
		var tip := mark + direction * 0.34
		var notch := mark + direction * 0.10
		for edge: float in [-1.0, 1.0]:
			var wing := mark - direction * 0.22 + Vector3.UP * (edge * 0.30)
			var inner := wing - Vector3.UP * (edge * 0.13)
			_triangle(arrows, tip, wing, inner, toward_driver)
			_triangle(arrows, tip, inner, notch, toward_driver)
	return true


func _track_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		across := Vector2(0.0, 1.0)) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for vertex: Vector3 in [a, b, c]:
		surface.set_normal(normal)
		surface.set_uv(Vector2(across.x if vertex == a else across.y, 0.0))
		surface.add_vertex(vertex)
	normal = (d - a).cross(c - a).normalized()
	for vertex: Vector3 in [a, c, d]:
		surface.set_normal(normal)
		surface.set_uv(Vector2(across.y if vertex == c else across.x, 0.0))
		surface.add_vertex(vertex)


func _track_strip(surface: SurfaceTool, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3,
		edge: float, inner: float, outer: float, elevation: float) -> void:
	var lift := Vector3.UP * elevation
	var p := a + side_a * (inner * edge) + lift
	var q := a + side_a * (outer * edge) + lift
	var r := b + side_b * (outer * edge) + lift
	var t := b + side_b * (inner * edge) + lift
	if edge > 0:
		_quad(surface, p, q, r, t)
	else:
		_quad(surface, q, p, t, r)


func _mesh_collision(mesh: Mesh, label: String, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_content.add_child(body)


func _track_markings(course_index: int) -> void:
	var union := course_index == 1
	var first: int = _course_data.get("start_sample", 0)
	var start := route[first]
	var forward := (route[(first + 1) % route.size()] - start).slide(Vector3.UP).normalized()
	var side := forward.cross(Vector3.UP)
	var heading := atan2(forward.x, forward.z)
	_finish_stripe(first)
	var steel := _material("Gantry graphite", Color("#204e54") if union else Color("#332a24"))
	var metal := _material("Gantry trim", Color("#c09765") if union else Color("#b78b43"))
	for edge: float in [-1.0, 1.0]:
		var foot := start + side * (edge * 5.15)
		_block_dressing(foot, 1.0)
		_oriented_box(foot + Vector3.UP * 0.22, Vector3(0.88, 0.45, 0.95), metal, heading)
		_oriented_box(foot + Vector3.UP * 2.17, Vector3(0.52, 4.33, 0.50), steel, heading)
		_oriented_box(foot + Vector3.UP * 2.39 - forward * 0.26, Vector3(0.08, 3.48, 0.035), metal, heading)
	var sign_height := Vector3.UP * 4.58
	_oriented_box(start + sign_height, Vector3(10.95, 0.94, 0.53), steel, heading)
	for edge: float in [-1.0, 1.0]:
		_oriented_box(start + sign_height + Vector3.UP * edge * 0.44, Vector3(11.10, 0.07, 0.59), metal, heading)
	var face := start + sign_height - forward * 0.29
	var featured := course_index >= CAMPUS_COURSE_COUNT
	var title := titles[course_index].to_upper() if featured else "CAMPUS CIRCUIT"
	_label(title, face + Vector3.UP * 0.035, -forward, 0.019 if featured else 0.025)
	for sign_value: float in [-1.0, 1.0]:
		for i in range(3):
			var detail := _oriented_box(face + side * (sign_value * (4.06 + i * 0.27)), Vector3(0.13, 0.38, 0.05), metal, heading)
			detail.rotate_object_local(Vector3.FORWARD, -0.39)
	_build_start_lights(start, forward, side, heading, steel, metal)


## Lights the start gantry for the countdown: 0 dark, 1-3 the red columns from the
## driver's left, 4 all green.
func set_start_lights(stage: int) -> void:
	start_light_stage = clampi(stage, 0, START_LAMP_COLUMNS + 1)
	for column in _start_lamps.size():
		var lamp := _start_lamps[column]
		if not is_instance_valid(lamp):
			continue
		var finish := 0
		if start_light_stage > START_LAMP_COLUMNS:
			finish = 2
		elif column < start_light_stage:
			finish = 1
		lamp.material_override = _start_lamp_finishes[finish]


func _build_start_lights(start: Vector3, forward: Vector3, side: Vector3, heading: float,
		steel: Material, metal: Material) -> void:
	# Three lamp columns hang under the sign and repeat down both legs for the front
	# of the grid. Each column is one mesh, so set_start_lights only swaps finishes.
	_start_lamps.clear()
	start_light_stage = 0
	_start_lamp_finishes = [
		_material("Start lamp dark", Color("#2a1a17")),
		_material("Start lamp red", Color("#ff1c10"), 2.4),
		_material("Start lamp green", Color("#24ff3a"), 2.2),
	]
	_oriented_box(start + Vector3.UP * 3.86, Vector3(3.3, 0.5, 0.34), steel, heading)
	var bezels := _surface()
	var lenses: Array[SurfaceTool] = []
	for column in START_LAMP_COLUMNS:
		lenses.append(_surface())
		var across := side * ((column - 1) * 1.05)
		for height: float in [3.985, 3.735]:
			_start_lamp(lenses[column], bezels, start + across + Vector3.UP * height - forward * 0.18,
				forward, side, 0.1)
	for edge: float in [-1.0, 1.0]:
		var face := start + side * (edge * 5.15) - forward * 0.25
		_oriented_box(face + Vector3.UP * 2.55 - forward * 0.05, Vector3(0.36, 1.06, 0.1), steel, heading)
		for column in START_LAMP_COLUMNS:
			_start_lamp(lenses[column], bezels, face + Vector3.UP * (2.2 + column * 0.35) - forward * 0.11,
				forward, side, 0.12)
	var rims := _mesh_node(bezels.commit(), metal)
	rims.name = "Start lamp bezels"
	rims.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for column in START_LAMP_COLUMNS:
		var lamp := _mesh_node(lenses[column].commit(), _start_lamp_finishes[0])
		lamp.name = "Start lamp %d" % (column + 1)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_start_lamps.append(lamp)


func _start_lamp(lens: SurfaceTool, bezel: SurfaceTool, centre: Vector3, forward: Vector3, side: Vector3,
		radius: float) -> void:
	# A lens disc facing the grid, ringed by a bezel set just behind it.
	var normal := -forward
	var rim := centre + forward * 0.005
	for k in 12:
		var a := side * cos(TAU * k / 12.0) + Vector3.UP * sin(TAU * k / 12.0)
		var b := side * cos(TAU * (k + 1) / 12.0) + Vector3.UP * sin(TAU * (k + 1) / 12.0)
		_triangle(lens, centre, centre + b * radius, centre + a * radius, normal)
		_triangle(bezel, rim + a * radius * 0.9, rim + b * radius * 0.9, rim + b * (radius + 0.03), normal)
		_triangle(bezel, rim + a * radius * 0.9, rim + b * (radius + 0.03), rim + a * (radius + 0.03), normal)


func _finish_stripe(first: int) -> void:
	var paint := [_surface(), _surface()]
	var near := _finish_stripe_edges(first, -0.69)
	for row in 2:
		var far := _finish_stripe_edges(first, row * 0.69)
		for column in 12:
			var left := float(column) / 12.0
			var right := float(column + 1) / 12.0
			_quad(paint[(row + column) % 2], near[0].lerp(near[1], left), near[0].lerp(near[1], right),
				far[0].lerp(far[1], right), far[0].lerp(far[1], left))
		near = far
	_mesh_node(paint[0].commit(), _material("white checker", Color("#fff9e9")))
	_mesh_node(paint[1].commit(), _material("black checker", Color("#171818")))


func _finish_stripe_edges(first: int, distance: float) -> PackedVector3Array:
	var other := posmod(first + (-1 if distance < 0.0 else 1), route.size())
	var span := route[other] - route[first]
	var weight := clampf(absf(distance) / maxf(span.slide(Vector3.UP).length(), 0.001), 0.0, 1.0)
	var center := route[first].lerp(route[other], weight) + Vector3.UP * 0.025
	var side := (_road_side(first) * (route_widths[first] - 0.13)).lerp(
		_road_side(other) * (route_widths[other] - 0.13), weight)
	return PackedVector3Array([center + side, center - side])


func _oriented_box(at: Vector3, size: Vector3, material: Material, heading: float) -> MeshInstance3D:
	var box := _box(at, size, material)
	box.rotation.y = heading
	return box


func _label(text: String, at: Vector3, facing: Vector3, size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.pixel_size = size
	label.font_size = 32
	label.outline_size = 1
	label.modulate = Color("#fff3cc")
	label.double_sided = false
	_content.add_child(label)
	label.transform = Transform3D(Basis.looking_at(facing.slide(Vector3.UP), Vector3.UP, true), at)


func _build_signs(course_index: int) -> void:
	var sign := _material("campus signs", Color("#28251e"))
	var first: int = _course_data.get("start_sample", 0)
	var start := route[first]
	var forward := (route[(first + 1) % route.size()] - start).slide(Vector3.UP).normalized()
	var right := forward.cross(Vector3.UP)
	var position := start + right * 6.5 + forward * 7.6
	for offset: float in [-1.9, 0.0, 1.9]:
		_block_dressing(position + right * offset, 1.3)
	var board := _box(position + Vector3.UP * 1.3, Vector3(4.8, 0.84, 0.15), sign)
	for edge: float in [-1.0, 1.0]:
		_box(position + right * edge * 1.88 + Vector3.UP * 0.55, Vector3(0.12, 1.1, 0.12), sign)
	board.rotation.y = atan2(forward.x, forward.z)
	_label(titles[course_index].to_upper(), position - forward * 0.09 + Vector3.UP * 1.3, -forward, 0.013)
