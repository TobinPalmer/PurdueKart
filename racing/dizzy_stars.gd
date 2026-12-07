extends MultiMeshInstance3D

## A ring of little stars circling over a dazed driver's head after a hit. Each star
## carries a soft additive glow, so the ring still reads in a 640x360 chase view.

const COUNT := 5
const ORBIT_RADIUS := 0.36
const ORBIT_SPEED := 10.5
const STAR_OUTER := 0.18
const STAR_INNER := 0.078
const STAR_DEPTH := 0.036
const STAR_TINT := Color("#ffd94a")
## The glow behind each star reaches GLOW_REACH times the star's outer radius and
## peaks at GLOW_STRENGTH opacity.
const GLOW_REACH := 2.0
const GLOW_STRENGTH := 0.6

static var _star_mesh: ArrayMesh

var _age := 0.0


func _init() -> void:
	name = "DizzyStars"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _mesh()
	multimesh.instance_count = COUNT
	hide()


## Circles the stars around [param head], given in the parent's space.
## [param amount] grows them in and shrinks them away; zero hides the ring.
func drive(dt: float, head: Vector3, amount: float) -> void:
	visible = amount > 0.0
	if not visible:
		_age = 0.0
		return
	_age += dt
	position = head
	for i in COUNT:
		var angle := _age * ORBIT_SPEED + TAU * float(i) / COUNT
		var bob := 0.03 * sin(_age * 7.0 + float(i) * 1.7)
		var size := amount * (0.85 + 0.15 * sin(_age * 9.0 + float(i) * 2.3))
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size),
			Vector3(cos(angle) * ORBIT_RADIUS, bob, sin(angle) * ORBIT_RADIUS)))


# A flat five-pointed star with a little depth, and a soft glow card just behind it.
# Each star faces the camera, so the ring reads the same from the chase view and the side.
static func _mesh() -> ArrayMesh:
	if _star_mesh != null:
		return _star_mesh
	var rim: Array[Vector3] = []
	for i in 10:
		var angle := PI * 0.5 + TAU * float(i) / 10.0
		var radius := STAR_OUTER if i % 2 == 0 else STAR_INNER
		rim.append(Vector3(cos(angle) * radius, sin(angle) * radius, 0.0))
	var front := Vector3.BACK * STAR_DEPTH * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a := rim[i]
		var b := rim[(i + 1) % 10]
		for face: Vector3 in [front, -front]:
			tool.add_vertex(face)
			tool.add_vertex(a + face)
			tool.add_vertex(b + face)
		for corner: Vector3 in [a + front, a - front, b - front, a + front, b - front, b + front]:
			tool.add_vertex(corner)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_color = STAR_TINT
	tool.set_material(material)
	_star_mesh = tool.commit()
	# The glow card sits just behind the star, so the star's body stays solid and the
	# glow shows around its points.
	var reach := STAR_OUTER * GLOW_REACH
	var back := Vector3.FORWARD * STAR_DEPTH
	var glow_tool := SurfaceTool.new()
	glow_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		glow_tool.set_uv(corner)
		glow_tool.add_vertex(Vector3((corner.x * 2.0 - 1.0) * reach, (1.0 - corner.y * 2.0) * reach, 0.0) + back)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.billboard_keep_scale = true
	glow.albedo_color = Color(STAR_TINT, GLOW_STRENGTH)
	glow.albedo_texture = _glow_texture()
	glow_tool.set_material(glow)
	glow_tool.commit(_star_mesh)
	return _star_mesh


# A round falloff from a bright centre to nothing at the card's edge.
static func _glow_texture() -> GradientTexture2D:
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	falloff.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.12),
		Color(1, 1, 1, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = falloff
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture
