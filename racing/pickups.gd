extends Node3D
## Rows of floating item boxes mark the item stations on each lap.
## The boxes are presentation only: kart.gd still grants an item when a kart crosses a station's progress line.
## This node shatters and regrows the boxes it sees karts drive through, so a LAN client matches the host from
## snapshot positions alone. Every break goes through set_box_state(), so box state can later come from a snapshot.

const ItemFinish := preload("res://racing/item_finish.gd")
const ItemModel := preload("res://racing/item_model.gd")
const Kart = preload("res://racing/kart.gd")
const CourseRoute = preload("res://map/course_route.gd")
## True dresses the item boxes in the campus look (art/items/README.md, "Campus alternates"): a gold gear in amber
## film that breaks into gold, cream, amber and smoke shards. False keeps the rainbow box and its question mark.
const CAMPUS_BOX := false
const BOX_SHADER: Shader = preload("res://racing/item_box_campus.gdshader") if CAMPUS_BOX \
		else preload("res://racing/item_box.gdshader")
const GLYPH_SHADER: Shader = preload("res://racing/item_box_campus_glyph.gdshader") if CAMPUS_BOX \
		else preload("res://racing/item_box_glyph.gdshader")
const SPARK_SHADER := preload("res://racing/item_spark.gdshader")

const BOX_SIZE := 1.05
const BOX_BEVEL := 0.07
const BEVEL_STEPS := 3
## Height of a box's centre above the road.
const BOX_HEIGHT := 1.0
## The spin (about 92 degrees a second) and the bob are big enough to read from the chase camera. At the bottom of
## the bob the box's lowest edge still clears the road by about 0.13 m.
const SPIN_RATE := 1.6
const TILT := 0.349066
const BOB_HEIGHT := 0.22
const BOB_RATE := 2.0
const ROW_GAP := 1.75
## Karts collect items within this share of the road's half-width (kart.gd _follow_surface).
const GRANT_SHARE := 0.8
const ROAD_HALF_WIDTH := 4.75 * CourseRoute.WORLD_SCALE
const RAIL_CLEARANCE := 0.75
## Lateral reach from a box's centre to a kart's centre that breaks the box.
const CONTACT_RADIUS := 1.15
const CONTACT_HEIGHT := 2.0
## Longer steps between frames are respawns or teleports, not drives through a row.
const MAX_STEP := 8.0
const POP_TIME := 0.1
const REGROW_DELAY := 1.5
const REGROW_TIME := 0.35
## Many small shards, so a break reads as glitter rather than paper.
const SHARDS := 18
## With CAMPUS_BOX, shards take the box film's colours in turn: bright gold, cream, amber and smoke.
const SHARD_COLORS: Array[Color] = [Color("#ffc43d"), Color("#fff0c9"), Color("#f29f1f"), Color("#2d241a")]
## The finish each of those colours gets (vertex alpha, racing/item_finish.gdshader): the gold glows, the cream and
## amber are lit gloss with an inner glow, and the smoke is plain gloss.
const SHARD_FINISHES: Array[float] = [0.2, 0.9, 0.9, 1.0]
const SHARD_LIFETIME := 0.65
const SHARD_GRAVITY := 14.0
const MAX_BURSTS := 12
const HIDDEN_SHARD := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
## Seconds the boxes take to shrink away once the results open.
const RESULTS_FADE := 0.2

static var _box_mesh: ArrayMesh
static var _inside_mesh: ArrayMesh
static var _glyph_quad: QuadMesh
static var _materials: Dictionary[StringName, Material] = {}

var _rows: Array[Node3D] = []
var _row_inverse: Array[Transform3D] = []
var _row_first := PackedInt32Array()
var _row_count := PackedInt32Array()
var _boxes: Array[Node3D] = []
var _shadows: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _box_lateral := PackedFloat32Array()
var _box_center := PackedVector3Array()
## When each box broke, or -1 while it is whole.
var _broken_at := PackedFloat32Array()
var _karts: Array = []
var _last_positions: Dictionary[int, Vector3] = {}
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _shards: MultiMeshInstance3D
var _next_burst := 0
var _live_shards := 0
var _shard_age := PackedFloat32Array()
var _shard_life := PackedFloat32Array()
var _shard_size := PackedFloat32Array()
var _shard_spin := PackedFloat32Array()
var _shard_position := PackedVector3Array()
var _shard_velocity := PackedVector3Array()
var _shard_axis := PackedVector3Array()
## Seconds since the results opened, or -1 while the boxes are out for a race or the menu.
var _results_age := -1.0


func build(route: PackedVector3Array, fractions: Array = Kart.PICKUP_FRACTIONS,
		widths := PackedFloat32Array()) -> void:
	var distances := PackedFloat32Array([0.0])
	for i in route.size():
		var edge := route[(i + 1) % route.size()] - route[i]
		distances.append(distances[-1] + Vector2(edge.x, edge.z).length())
	var length := distances[-1]
	var reach := ROAD_HALF_WIDTH * GRANT_SHARE

	for fraction in fractions:
		var at: float = fraction * length
		var segment := 0
		while distances[segment + 1] < at:
			segment += 1
		var start := route[segment]
		var end := route[(segment + 1) % route.size()]
		var blend := inverse_lerp(distances[segment], distances[segment + 1], at)
		var row := Node3D.new()
		row.name = "Station%d" % _rows.size()
		row.position = start.lerp(end, blend)
		row.basis = Basis.looking_at(-start.direction_to(end))
		add_child(row)
		_rows.append(row)
		_row_inverse.append(row.transform.affine_inverse())
		_row_first.append(_boxes.size())
		# Boxes span the stretch of road that grants items, inside the rails on narrow sections.
		var span := reach
		if widths.size() == route.size():
			span = minf(span, lerpf(widths[segment], widths[(segment + 1) % route.size()], blend) - RAIL_CLEARANCE)
		span = maxf(span, 0.0)
		var count := clampi(roundi(span * 2.0 / ROW_GAP) + 1, 4, 6)
		_row_count.append(count)
		for slot in count:
			_add_box(row, lerpf(-span, span, slot / float(count - 1)))


## The floating glass box with its question mark (or campus gear, see CAMPUS_BOX), centred on the parent's origin.
static func mount_box(parent: Node3D) -> Node3D:
	if _box_mesh == null:
		_box_mesh = _rounded_cube(false)
		_inside_mesh = _rounded_cube(true)
		_glyph_quad = QuadMesh.new()
	var box := Node3D.new()
	box.name = "ItemBox"
	parent.add_child(box)
	_part(box, &"Inside", _inside_mesh, _material(&"inside"))
	var glyph := _part(box, &"Glyph", _glyph_quad, _material(&"glyph"))
	glyph.scale = Vector3.ONE * 0.7
	glyph.extra_cull_margin = 0.5
	# Equal depths would sort the two glass shells at random; the outer one always draws last.
	_part(box, &"Glass", _box_mesh, _material(&"glass")).sorting_offset = 0.1
	return box


func set_karts(list: Array) -> void:
	_karts = list
	_last_positions.clear()


## Breaks or restores one box. broken_age < 0 makes the box whole; otherwise it broke that many seconds ago.
## A box that breaks fresh (younger than the pop) shatters into shards along velocity.
func set_box_state(station: int, box: int, broken_age: float, velocity := Vector3.ZERO) -> void:
	if station < 0 or station >= _rows.size() or box < 0 or box >= _row_count[station]:
		return
	var index := _row_first[station] + box
	if broken_age < 0.0:
		_broken_at[index] = -1.0
		_flashes[index].hide()
		return
	var whole := _broken_at[index] < 0.0
	_broken_at[index] = _time - broken_age
	if whole and broken_age < POP_TIME:
		_flashes[index].show()
		_burst(_box_center[index], velocity)


## Shrinks every box away within RESULTS_FADE once the results open. The cameras behind the results board follow
## karts on autopilot, so this keeps them from sweeping through a row, and those karts break no boxes on the way.
## Each peer runs it from its own end of the race, so it needs no LAN data.
func fade_for_results() -> void:
	if _results_age < 0.0:
		_results_age = 0.0
	_last_positions.clear()


## Brings every box back whole, for the next race or the menu backdrop.
func restore_boxes() -> void:
	_results_age = -1.0
	_last_positions.clear()
	for row in _rows:
		row.show()
	for index in _boxes.size():
		_broken_at[index] = -1.0
		_flashes[index].hide()
		_animate_box(index)


func _process(dt: float) -> void:
	_time += dt
	if not is_visible_in_tree():
		_last_positions.clear()
		return
	if _results_age >= 0.0:
		_shrink_for_results(dt)
	else:
		if not _karts.is_empty():
			_watch_karts(dt)
		for index in _boxes.size():
			_animate_box(index)
	if _live_shards > 0:
		_animate_shards(dt)


## The boxes keep spinning as they shrink to nothing, then their rows hide until restore_boxes().
func _shrink_for_results(dt: float) -> void:
	if _results_age >= RESULTS_FADE:
		return
	_results_age = minf(_results_age + dt, RESULTS_FADE)
	if _results_age >= RESULTS_FADE:
		for row in _rows:
			row.hide()
		return
	var keep := 1.0 - smoothstep(0.0, RESULTS_FADE, _results_age)
	for index in _boxes.size():
		_animate_box(index)
		var box := _boxes[index]
		if box.visible:
			box.basis = box.basis.scaled(Vector3.ONE * keep)
			_shadows[index].scale *= keep


func _add_box(row: Node3D, lateral: float) -> void:
	var stand := Node3D.new()
	stand.name = "Box%d" % row.get_child_count()
	stand.position = Vector3(lateral, 0.0, 0.0)
	row.add_child(stand)
	_shadows.append(ItemModel.mount_shadow(stand, 0.62))
	var box := mount_box(stand)
	box.position.y = BOX_HEIGHT
	_boxes.append(box)
	var flash := MeshInstance3D.new()
	flash.name = "Flash"
	flash.mesh = _glyph_quad
	flash.position.y = BOX_HEIGHT
	flash.material_override = _material(&"flash").duplicate()
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.extra_cull_margin = 2.0
	flash.visible = false
	stand.add_child(flash)
	_flashes.append(flash)
	_box_lateral.append(lateral)
	_box_center.append(row.transform * Vector3(lateral, BOX_HEIGHT, 0.0))
	_broken_at.append(-1.0)


func _watch_karts(dt: float) -> void:
	var seen: Dictionary[int, bool] = {}
	for entry in _karts:
		if not is_instance_valid(entry):
			continue
		var kart := entry as Node3D
		if kart == null or not kart.is_inside_tree():
			continue
		var id := kart.get_instance_id()
		var now := to_local(kart.global_position)
		seen[id] = true
		if _last_positions.has(id):
			var before := _last_positions[id]
			if before.distance_squared_to(now) < MAX_STEP * MAX_STEP:
				_check_crossing(before, now, (now - before) / maxf(dt, 0.001))
		_last_positions[id] = now
	if _last_positions.size() != seen.size():
		for id in _last_positions.keys():
			if not seen.has(id):
				_last_positions.erase(id)


func _check_crossing(before: Vector3, now: Vector3, velocity: Vector3) -> void:
	for station in _rows.size():
		var a := _row_inverse[station] * before
		var b := _row_inverse[station] * now
		if (a.z < 0.0) == (b.z < 0.0):
			continue
		var hit := a.lerp(b, a.z / (a.z - b.z))
		# Only karts that collect an item break a box.
		if hit.y < -1.0 or hit.y > CONTACT_HEIGHT or absf(hit.x) > ROAD_HALF_WIDTH * GRANT_SHARE:
			continue
		for box in _row_count[station]:
			var index := _row_first[station] + box
			if _broken_at[index] < 0.0 and absf(hit.x - _box_lateral[index]) < CONTACT_RADIUS:
				set_box_state(station, box, 0.0, velocity)


func _animate_box(index: int) -> void:
	var box := _boxes[index]
	var size := 1.0
	if _broken_at[index] >= 0.0:
		var elapsed := _time - _broken_at[index]
		size = _break_scale(elapsed)
		var flash := _flashes[index]
		if elapsed < POP_TIME:
			var progress := elapsed / POP_TIME
			flash.scale = Vector3.ONE * lerpf(1.2, 2.6, progress)
			(flash.material_override as ShaderMaterial).set_shader_parameter(&"energy", 2.6 * (1.0 - progress))
		elif flash.visible:
			flash.hide()
		if elapsed >= REGROW_DELAY + REGROW_TIME:
			_broken_at[index] = -1.0
	box.visible = size > 0.001
	_shadows[index].visible = box.visible
	if not box.visible:
		return
	var phase := index * 0.9
	box.basis = (Basis(Vector3.UP, _time * SPIN_RATE + phase) * Basis(Vector3.RIGHT, TILT)).scaled(Vector3.ONE * size)
	box.position.y = BOX_HEIGHT + sin(_time * BOB_RATE + phase) * BOB_HEIGHT
	_shadows[index].scale = Vector3.ONE * 0.62 * size


## A box pops, vanishes, then regrows with an elastic overshoot.
static func _break_scale(elapsed: float) -> float:
	var swell := POP_TIME * 0.35
	if elapsed < swell:
		return lerpf(1.0, 1.22, elapsed / swell)
	if elapsed < POP_TIME:
		return lerpf(1.22, 0.0, (elapsed - swell) / (POP_TIME - swell))
	if elapsed < REGROW_DELAY:
		return 0.0
	var grow := elapsed - REGROW_DELAY
	var rise := REGROW_TIME * 0.57
	if grow < rise:
		return 1.15 * sin(grow / rise * PI * 0.5)
	return lerpf(1.15, 1.0, smoothstep(0.0, 1.0, minf(1.0, (grow - rise) / (REGROW_TIME - rise))))


func _burst(center: Vector3, velocity: Vector3) -> void:
	if _shards == null:
		_make_shards()
	var first := _next_burst * SHARDS
	_next_burst = (_next_burst + 1) % MAX_BURSTS
	var carry := velocity.limit_length(30.0) * 0.35
	for k in SHARDS:
		var i := first + k
		var out := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.25, 1.2), _rng.randf_range(-1.0, 1.0))
		out = out.normalized()
		_shard_position[i] = center + out * 0.3
		_shard_velocity[i] = out * _rng.randf_range(3.0, 6.0) + carry
		_shard_axis[i] = Vector3(_rng.randf_range(-1.0, 1.0), 1.0, _rng.randf_range(-1.0, 1.0)).normalized()
		_shard_spin[i] = _rng.randf_range(8.0, 16.0) * (1.0 if k % 2 == 0 else -1.0)
		_shard_size[i] = _rng.randf_range(0.48, 0.81)
		_shard_life[i] = SHARD_LIFETIME * _rng.randf_range(0.8, 1.2)
		if _shard_age[i] < 0.0:
			_live_shards += 1
		_shard_age[i] = 0.0
		var color: Color
		if CAMPUS_BOX:
			# A small random lift keeps shards of one colour from matching exactly.
			color = SHARD_COLORS[k % SHARD_COLORS.size()].lightened(_rng.randf_range(0.0, 0.15)).srgb_to_linear()
			color.a = SHARD_FINISHES[k % SHARD_FINISHES.size()]
		else:
			color = Color.from_hsv(fposmod(float(k) / SHARDS + _rng.randf_range(-0.03, 0.03), 1.0), 0.62, 1.0)
			color = color.srgb_to_linear()
			# Vertex alpha picks the finish: alternate lit gloss and glowing shards.
			color.a = 0.9 if k % 2 == 0 else 0.2
		_shards.multimesh.set_instance_color(i, color)
	_shards.show()


func _animate_shards(dt: float) -> void:
	var multimesh := _shards.multimesh
	var live := 0
	for i in _shard_age.size():
		if _shard_age[i] < 0.0:
			continue
		var age := _shard_age[i] + dt
		if age >= _shard_life[i]:
			_shard_age[i] = -1.0
			multimesh.set_instance_transform(i, HIDDEN_SHARD)
			continue
		live += 1
		_shard_age[i] = age
		var velocity := _shard_velocity[i]
		velocity.y -= SHARD_GRAVITY * dt
		_shard_velocity[i] = velocity
		_shard_position[i] += velocity * dt
		var fade := age / _shard_life[i]
		var turn := Basis(_shard_axis[i], _shard_spin[i] * age)
		multimesh.set_instance_transform(i,
			Transform3D(turn.scaled(Vector3.ONE * _shard_size[i] * (1.0 - fade * fade)), _shard_position[i]))
	_live_shards = live
	_shards.visible = live > 0


func _make_shards() -> void:
	var count := MAX_BURSTS * SHARDS
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _shard_mesh()
	multimesh.instance_count = count
	for i in count:
		multimesh.set_instance_transform(i, HIDDEN_SHARD)
		multimesh.set_instance_color(i, Color.WHITE)
	_shards = MultiMeshInstance3D.new()
	_shards.name = "BoxShards"
	_shards.multimesh = multimesh
	_shards.material_override = ItemFinish.make_props(0.4)
	_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shards.custom_aabb = AABB(Vector3(-4096.0, -512.0, -4096.0), Vector3(8192.0, 1024.0, 8192.0))
	_shards.visible = false
	# Internal, so the station rows stay this node's only children.
	add_child(_shards, false, Node.INTERNAL_MODE_BACK)
	_shard_age.resize(count)
	_shard_age.fill(-1.0)
	_shard_life.resize(count)
	_shard_size.resize(count)
	_shard_spin.resize(count)
	_shard_position.resize(count)
	_shard_velocity.resize(count)
	_shard_axis.resize(count)


static func _part(box: Node3D, part_name: StringName, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box.add_child(part)
	return part


static func _material(key: StringName) -> Material:
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	match key:
		&"glass":
			material.shader = BOX_SHADER
		&"inside":
			# The far walls, seen through the glass, draw fainter than the faces toward the camera.
			material.shader = BOX_SHADER
			material.set_shader_parameter(&"opacity", 0.3)
			material.set_shader_parameter(&"strength", 0.6)
		&"glyph":
			material.shader = GLYPH_SHADER
		&"flash":
			material.shader = SPARK_SHADER
			material.set_shader_parameter(&"color", Color("#fff7d8"))
			material.set_shader_parameter(&"core", Color.WHITE)
			material.set_shader_parameter(&"energy", 2.6)
			material.set_shader_parameter(&"rays", 4.0)
			material.set_shader_parameter(&"flicker_rate", 40.0)
	_materials[key] = material
	return material


## A cube with rounded edges: every face is a grid whose outer cells wrap around the bevels.
## The inside shell faces inward so the far walls show through the glass.
static func _rounded_cube(inside: bool) -> ArrayMesh:
	var half := BOX_SIZE * 0.5
	var core := half - BOX_BEVEL
	var stops := PackedFloat32Array()
	for k in range(BEVEL_STEPS, -1, -1):
		stops.append(-(core + BOX_BEVEL * tan(PI * 0.25 * k / BEVEL_STEPS)))
	for k in BEVEL_STEPS + 1:
		stops.append(core + BOX_BEVEL * tan(PI * 0.25 * k / BEVEL_STEPS))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := stops.size()
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var grid := PackedVector3Array()
			for u in stops:
				for v in stops:
					var point := Vector3.ZERO
					point[axis] = side * half
					point[(axis + 1) % 3] = u
					point[(axis + 2) % 3] = v
					grid.append(point)
			for i in across - 1:
				for j in across - 1:
					var a := grid[i * across + j]
					var b := grid[(i + 1) * across + j]
					var c := grid[(i + 1) * across + j + 1]
					var d := grid[i * across + j + 1]
					_round_triangle(tool, a, b, c, core, inside)
					_round_triangle(tool, a, c, d, core, inside)
	tool.index()
	return tool.commit()


static func _round_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, core: float, inside: bool) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for point in [a, b, c]:
		var inner: Vector3 = point.clamp(Vector3.ONE * -core, Vector3.ONE * core)
		var normal: Vector3 = (point - inner).normalized()
		points.append(inner + normal * BOX_BEVEL)
		normals.append(-normal if inside else normal)
	_add_triangle(tool, points, normals, normals[0] + normals[1] + normals[2])


## Godot draws clockwise triangles as front faces: their (b - a) x (c - a) points into the surface.
static func _add_triangle(tool: SurfaceTool, points: PackedVector3Array, normals: PackedVector3Array,
		outward: Vector3) -> void:
	var order := [0, 1, 2]
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(outward) > 0.0:
		order = [0, 2, 1]
	for i: int in order:
		tool.set_normal(normals[i])
		tool.set_color(Color.WHITE)
		tool.add_vertex(points[i])


## A thin, uneven triangular prism of coloured glass.
static func _shard_mesh() -> ArrayMesh:
	var corners := [Vector3(0.0, 0.085, 0.0), Vector3(-0.07, -0.05, 0.0), Vector3(0.075, -0.04, 0.0)]
	var depth := Vector3(0.0, 0.0, 0.012)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var face := PackedVector3Array()
		for corner: Vector3 in corners:
			face.append(corner + depth * side)
		var normal := Vector3(0.0, 0.0, side)
		_add_triangle(tool, face, PackedVector3Array([normal, normal, normal]), normal)
	for i in 3:
		var from: Vector3 = corners[i]
		var to: Vector3 = corners[(i + 1) % 3]
		var normal := (from + to).normalized()
		normal = (normal - normal.project(to - from)).normalized()
		var quad := [from - depth, to - depth, to + depth, from + depth]
		var normals := PackedVector3Array([normal, normal, normal])
		_add_triangle(tool, PackedVector3Array([quad[0], quad[1], quad[2]]), normals, normal)
		_add_triangle(tool, PackedVector3Array([quad[0], quad[2], quad[3]]), normals, normal)
	return tool.commit()
