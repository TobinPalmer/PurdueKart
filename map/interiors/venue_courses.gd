extends RefCounted
## Each guide is (east, south, heading in degrees) relative to the hall centre.
## The first and last guides straddle the grid on a common tangent.
const Curves := preload("res://map/interiors/featured_courses.gd")
const Features := preload("res://map/course_features.gd")
const FIRST := 8
const TITLES := ["Mackey Fast Break", "Lambert Relay", "Aquatic Rush",
	"Birck Afterglow", "Wiley Weave", "Lilly Lab Loop"]
const BUILDINGS := ["mackey_arena", "lambert_fieldhouse", "morgan_j_burke_boilermaker_aquatic_center",
	"birck_nanotechnology_center", "wiley_hall", "lilly_hall",
	"smalley_center", "bindley_bioscience_center", "frieda_parker_hall", "wiley_dining_court"]
# Each row starts with its signature building. Neighbouring halls share the same
# portal planner, so the return leg can cut through a second or third building.
const HALLS := [[0, 1], [1, 0], [2, 6], [3, 7], [4, 8, 9], [5]]
const THEMES := [0, 1, 2, 3, 4, 5, 4, 5, 4, 4]
const CENTERS := [Vector2(-136, -453), Vector2(-124, -345), Vector2(-526, -65),
	Vector2(-602, 341), Vector2(-387, -152), Vector2(-253, 299),
	Vector2(-526, 26), Vector2(-536, 334), Vector2(-327, -64), Vector2(-388, -82)]
const SIZES := [Vector2(72, 126), Vector2(66, 62), Vector2(76, 88),
	Vector2(76, 66), Vector2(62, 78), Vector2(88, 74),
	Vector2(30, 22), Vector2(26, 64), Vector2(42, 66), Vector2(54, 30)]
const COLORS := [Color("#ffc052"), Color("#f57650"), Color("#37dced"),
	Color("#aa8aff"), Color("#ff9277"), Color("#95dd63")]
const GUIDES := [
	# Down the west concourse, around the bowl, then a double switchback.
	[Vector3(-21, 68, -90), Vector3(-21, 14, -90), Vector3(-8, -10, -40),
		Vector3(2, -31, -90), Vector3(-12, -48, -150), Vector3(-22, -67, -90),
		Vector3(0, -89, 0), Vector3(23, -66, 90), Vector3(23, -30, 90),
		Vector3(14, 6, 90), Vector3(24, 39, 90), Vector3(24, 95, 90),
		Vector3(1.5, 117.5, 180), Vector3(-21, 95, -90)],
	# Two long straights across the fieldhouse joined by a banked north turn.
	[Vector3(0, 44, 180), Vector3(-28, 44, 180), Vector3(-48, 24, -90),
		Vector3(-28, 4, 0), Vector3(5, 4, 0), Vector3(22, -13, -90),
		Vector3(5, -30, 180), Vector3(-17, -30, 180), Vector3(-34, -47, -90),
		Vector3(-15, -66, 0), Vector3(28, -66, 0), Vector3(48, -46, 90),
		Vector3(48, 24, 90), Vector3(28, 44, 180)],
	# Cut diagonally across the lanes, dive back round the end of the pool.
	[Vector3(21, 49, -90), Vector3(21, 15, -90), Vector3(8, -9, -145),
		Vector3(-6, -32, -90), Vector3(-6, -52, -90), Vector3(-26, -72, 180),
		Vector3(-46, -52, 90), Vector3(-46, -32, 90), Vector3(-29, 1, 41),
		Vector3(-19, 23, 90), Vector3(-19, 77, 90), Vector3(1, 97, 0), Vector3(21, 77, -90)],
	# East entry, back through the clean room, outside sweep around the west wing.
	[Vector3(42, -17, 180), Vector3(-9, -17, 180), Vector3(-26, 0, 90),
		Vector3(-9, 17, 0), Vector3(16, 17, 0), Vector3(36, 37, 90),
		Vector3(16, 57, 180), Vector3(-38, 57, 180), Vector3(-60, 35, -90),
		Vector3(-60, -30, -90), Vector3(-38, -52, 0), Vector3(70, -52, 0),
		Vector3(87.5, -34.5, 90), Vector3(70, -17, 180)],
	# Thread the two residence wings, then sweep through the courtyard.
	[Vector3(-17, -44, 90), Vector3(-17, -13, 90), Vector3(-6, 11, 40),
		Vector3(6, 34, 90), Vector3(-12, 52, 180), Vector3(-31, 52, 180),
		Vector3(-50, 71, 90), Vector3(-31, 90, 0), Vector3(25, 80, 0),
		Vector3(46, 59, -90), Vector3(46, 28, -90), Vector3(32, -1, -134),
		Vector3(19, -30, -90), Vector3(19, -72, -90), Vector3(1, -90, 180), Vector3(-17, -72, 90)],
	# A compact indoor S and a second pass through the south laboratories.
	[Vector3(-49, -28, 0), Vector3(-18, -28, 0), Vector3(0, -20, 40),
		Vector3(12, -13, 21), Vector3(22, -11, 0), Vector3(43, 10, 90),
		Vector3(22, 31, 180), Vector3(-6, 31, 180), Vector3(-35, 20, -141),
		Vector3(-76, 14, 180), Vector3(-97, -7, -90), Vector3(-76, -28, 0)],
]
# Four item rows staggered between the crossing, alternating gate and crest.
const PICKUPS := [[0.16, 0.32, 0.60, 0.86], [0.18, 0.34, 0.55, 0.84],
	[0.19, 0.40, 0.56, 0.86], [0.13, 0.29, 0.51, 0.91],
	[0.15, 0.36, 0.60, 0.83], [0.26, 0.37, 0.66, 0.86]]
# Timed lane, service crossing, inside-line boost, trick crest and bank endpoints.
const MARKS := [[1, 8, 3, 11, 5, 7], [4, 10, 6, 11, 1, 3], [1, 9, 4, 10, 4, 6],
	[3, 9, 6, 11, 7, 9], [1, 11, 4, 8, 6, 8], [3, 8, 9, 7, 4, 6]]


static func make(slot: int) -> Dictionary:
	var center: Vector2 = CENTERS[slot]
	var guides := PackedVector3Array()
	var tangents := PackedVector3Array()
	var samples := PackedInt32Array([0])
	for guide: Vector3 in GUIDES[slot]:
		var p := Vector3(center.x + guide.x, 0.0, center.y + guide.y)
		if not guides.is_empty():
			samples.append(samples[-1] + ceili(guides[-1].distance_to(p) / Curves._STEP))
		guides.append(p)
		var angle := deg_to_rad(guide.z)
		tangents.append(Vector3(cos(angle), 0, sin(angle)))
	var route := Curves._sample_loop(guides, tangents)
	var marks: Array = MARKS[slot]
	var widths := PackedFloat32Array()
	widths.resize(route.size())
	widths.fill(4.55)
	var boost := samples[marks[2]]
	var crest := samples[marks[3]] - 5
	var devices: Array[Vector2i] = [Vector2i(boost, Features.Device.BOOST),
		Vector2i(crest, Features.Device.HILL)]
	# A second, opposite-side line on the long outer reaches. The clean
	# room return also has a dedicated outdoor bounce before the straight.
	var lanes := {boost: Vector2(1.95 if slot % 2 else -1.95, 1.52)}
	var second := int([0.68, 0.93, 0.48, 0.71, 0.91, 0.0][slot] * route.size())
	if second > 0:
		devices.append(Vector2i(second, Features.Device.BOOST))
		lanes[second] = Vector2(-lanes[boost].x, 1.52)
	if slot == 3:
		devices.append(Vector2i(samples[7] - 5, Features.Device.BOUNCE))
	devices.sort()
	var grades: Array[Vector2i] = []
	var a := route[crest - 5]
	var b := route[crest + 5]
	grades.append(Curves._raise_grade(route, Vector2(a.x, a.z), Vector2(b.x, b.z), 1.12))
	var banks: Array[Vector3] = []
	var first := samples[marks[4]]
	var last := samples[marks[5]]
	banks.append(Vector3(first, last, signf(Curves._turn_at(route, (first + last) / 2)) * 8.5))
	return {"route": route, "widths": widths, "devices": devices,
		"lane_boosts": lanes,
		"flight": Vector2i(-1, -1), "underpass": Vector4i(-1, -1, -1, -1),
		"rolling_grades": grades, "corner_spans": Curves._corners(route), "bank_spans": banks,
		"pickup_fractions": PICKUPS[slot], "crossing": samples[marks[1]],
		"dynamic_sample": samples[marks[0]], "ground_bounds": Rect2(center - Vector2(360, 360), Vector2(720, 720))}
