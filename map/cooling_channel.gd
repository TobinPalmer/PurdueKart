extends RefCounted
## The Foundry's water volume uses the same clipped trench profile on both peers.

const COURSE_INDEX := 3
const WATER_LEVEL := -2.05
const SurfaceShader := preload("res://map/cooling_surface.gdshader")
const CausticShader := preload("res://map/cooling_caustics.gdshader")
const BubbleShader := preload("res://map/cooling_bubble.gdshader")
const RutShader := preload("res://map/cooling_rut.gdshader")

static var _bubble_mesh: SphereMesh


class Region extends RefCounted:
	var samples := PackedVector3Array()
	var widths := PackedFloat32Array()
	var distances := PackedFloat32Array()
	var heading: Vector3
	var side: Vector3
	var surface: float
	var basin_start: Vector3
	var basin_direction: Vector3
	var basin_length: float
	var basin_width: float

	func depth_at(point: Vector3) -> float:
		if point.y >= surface or point.y < surface - 5.0:
			return 0.0
		var offset := point - samples[0]
		var distance := offset.dot(heading)
		if distance < 0.0 or distance > distances[-1]:
			return 0.0
		for i in range(1, samples.size()):
			if distance <= distances[i]:
				var phase := inverse_lerp(distances[i - 1], distances[i], distance)
				var width := lerpf(widths[i - 1], widths[i], phase)
				var floor_height := lerpf(samples[i - 1].y, samples[i].y, phase)
				if absf(offset.dot(side)) <= width and point.y >= floor_height - 0.3:
					return surface - point.y
				break
		return 0.0

	func above_basin(point: Vector3) -> bool:
		var offset := point - basin_start
		var forward := offset.dot(basin_direction)
		return offset.y >= 0.0 and offset.y <= 1.55 and forward >= 0.0 and forward <= basin_length \
			and absf(offset.dot(Vector3.UP.cross(basin_direction))) <= basin_width


static func region(data: Dictionary, scale_factor := 1.0) -> Region:
	var route: PackedVector3Array = data.route
	var route_widths: PackedFloat32Array = data.widths
	var trench: Vector4i = data.underpass
	var channel := Region.new()
	channel.surface = WATER_LEVEL * scale_factor
	for i in range(trench.x, trench.w):
		var a := route[i]
		var b := route[i + 1]
		if a.y >= WATER_LEVEL and b.y >= WATER_LEVEL:
			continue
		var low := inverse_lerp(a.y, b.y, WATER_LEVEL) if a.y > WATER_LEVEL else 0.0
		var high := inverse_lerp(a.y, b.y, WATER_LEVEL) if b.y > WATER_LEVEL else 1.0
		if channel.samples.is_empty():
			channel.samples.append(a.lerp(b, low) * scale_factor)
			channel.widths.append(lerpf(route_widths[i], route_widths[i + 1], low) * scale_factor)
		channel.samples.append(a.lerp(b, high) * scale_factor)
		channel.widths.append(lerpf(route_widths[i], route_widths[i + 1], high) * scale_factor)
	if channel.samples.size() < 2:
		return null
	var delta := channel.samples[-1] - channel.samples[0]
	channel.heading = Vector3(delta.x, 0.0, delta.z).normalized()
	channel.side = Vector3.UP.cross(channel.heading)
	for sample in channel.samples:
		channel.distances.append((sample - channel.samples[0]).dot(channel.heading))
	var flight: Vector2i = data.flight
	var last_pool_sample := flight.y - 1
	var first_pool_sample := maxi(flight.x + 2, last_pool_sample - 4)
	channel.basin_start = route[first_pool_sample] * scale_factor
	channel.basin_start.y = (route[flight.y].y - 0.13) * scale_factor
	var basin_end := route[flight.y] * scale_factor
	basin_end.y = channel.basin_start.y
	channel.basin_length = channel.basin_start.distance_to(basin_end)
	channel.basin_direction = channel.basin_start.direction_to(basin_end)
	channel.basin_width = (route_widths[flight.y] + 1.10) * scale_factor
	return channel


static func decorate(parent: Node3D, channel: Region, data: Dictionary) -> void:
	if channel == null:
		return
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var caustics := SurfaceTool.new()
	caustics.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, channel.samples.size()):
		var a := channel.samples[i - 1]
		var b := channel.samples[i]
		var left := channel.side * channel.widths[i - 1]
		var right := channel.side * channel.widths[i]
		var surface_a := Vector3(a.x, channel.surface, a.z)
		var surface_b := Vector3(b.x, channel.surface, b.z)
		var near := channel.distances[i - 1]
		var far := channel.distances[i]
		_strip(water, surface_a, surface_b, left, right, near, far)
		_strip(caustics, a + Vector3.UP * 0.022, b + Vector3.UP * 0.022, left, right, near, far)
	_add_mesh(parent, water.commit(), SurfaceShader, "Cooling Channel Surface")
	_add_mesh(parent, caustics.commit(), CausticShader, "Cooling Channel Caustics")
	_build_basin(parent, channel)
	_build_wet_ruts(parent, channel, data)


static func _build_wet_ruts(parent: Node3D, channel: Region, data: Dictionary) -> void:
	var route: PackedVector3Array = data.route
	var widths: PackedFloat32Array = data.widths
	var trench: Vector4i = data.underpass
	var ruts := SurfaceTool.new()
	ruts.begin(Mesh.PRIMITIVE_TRIANGLES)
	for slope: Vector2i in [Vector2i(trench.x, trench.y), Vector2i(trench.z, trench.w)]:
		for i in range(slope.x, slope.y):
			for lane: float in [-1.0, 1.0]:
				var a := route[i] + channel.side * lane * (widths[i] - 0.76 + sin(i * 1.8) * 0.17)
				var b := route[i + 1] + channel.side * lane * (widths[i + 1] - 0.76 + sin((i + 1) * 1.8) * 0.17)
				_strip(ruts, a + Vector3.UP * 0.025, b + Vector3.UP * 0.025,
					channel.side * (0.26 + cos(i * 1.1) * 0.11),
					channel.side * (0.26 + cos((i + 1) * 1.1) * 0.11), float(i), i + 1.0)
	_add_mesh(parent, ruts.commit(), RutShader, "Cooling Channel Wet Ruts")


static func _build_basin(parent: Node3D, channel: Region) -> void:
	var pool := SurfaceTool.new()
	pool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pool_start := channel.basin_start
	var pool_end := pool_start + channel.basin_direction * channel.basin_length
	var lateral := Vector3.UP.cross(channel.basin_direction)
	var edge := lateral * channel.basin_width
	_strip(pool, pool_start, pool_end, edge, edge, 0.0, channel.basin_length)
	_add_mesh(parent, pool.commit(), SurfaceShader, "Quench Basin Surface")
	var wall_finish := StandardMaterial3D.new()
	wall_finish.albedo_color = Color("#304b4e")
	wall_finish.roughness = 0.49
	wall_finish.metallic = 0.34
	var wall_height := pool_start.y + 0.16
	var rim := BoxMesh.new()
	rim.material = wall_finish
	rim.size = Vector3(0.31, wall_height, channel.basin_length + 0.30)
	var end_plate := BoxMesh.new()
	end_plate.material = wall_finish
	end_plate.size = Vector3(channel.basin_width * 2.0 + 0.3, wall_height, 0.30)
	for sign_value: float in [-1.0, 1.0]:
		var side_wall := MeshInstance3D.new()
		side_wall.mesh = rim
		parent.add_child(side_wall)
		side_wall.basis = Basis(lateral, Vector3.UP, channel.basin_direction)
		side_wall.position = pool_start.lerp(pool_end, 0.5) + edge * sign_value
		side_wall.position.y -= wall_height * 0.49
		var end_wall := MeshInstance3D.new()
		end_wall.mesh = end_plate
		parent.add_child(end_wall)
		end_wall.basis = side_wall.basis
		end_wall.position = pool_start if sign_value < 0.0 else pool_end
		end_wall.position.y -= wall_height * 0.50


static func _strip(surface: SurfaceTool, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3,
		near: float, far: float) -> void:
	var points := [a - side_a, a + side_a, b + side_b, a - side_a, b + side_b, b - side_b]
	var texcoords := [Vector2(0.0, near), Vector2(1.0, near), Vector2(1.0, far),
		Vector2(0.0, near), Vector2(1.0, far), Vector2(0.0, far)]
	for i in points.size():
		surface.set_uv(texcoords[i])
		surface.set_normal(Vector3.UP)
		surface.add_vertex(points[i])


static func _add_mesh(parent: Node3D, mesh: ArrayMesh, shader: Shader, title: String) -> void:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = shader
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


static func bubble_emitter(amount: int) -> CPUParticles3D:
	if _bubble_mesh == null:
		_bubble_mesh = SphereMesh.new()
		_bubble_mesh.radial_segments = 8
		_bubble_mesh.rings = 4
		var material := ShaderMaterial.new()
		material.shader = BubbleShader
		_bubble_mesh.material = material
	var bubbles := CPUParticles3D.new()
	bubbles.emitting = false
	bubbles.amount = amount
	bubbles.mesh = _bubble_mesh
	bubbles.local_coords = false
	bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubbles.direction = Vector3.UP
	bubbles.spread = 28.0
	bubbles.gravity = Vector3.UP * 0.55
	bubbles.initial_velocity_min = 0.8
	bubbles.initial_velocity_max = 1.6
	bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bubbles.emission_sphere_radius = 0.24
	bubbles.scale_amount_min = 0.072
	bubbles.scale_amount_max = 0.19
	bubbles.lifetime = 0.75
	bubbles.randomness = 0.75
	return bubbles


static func spray_emitter(amount: int) -> CPUParticles3D:
	var spray := bubble_emitter(amount)
	spray.lifetime = 0.42
	spray.gravity = Vector3.DOWN * 8.7
	spray.initial_velocity_min = 2.6
	spray.initial_velocity_max = 4.5
	spray.spread = 63.0
	spray.scale_amount_min = 0.040
	spray.scale_amount_max = 0.12
	return spray
