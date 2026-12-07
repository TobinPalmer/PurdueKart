extends RefCounted
## An original campus facilities utility cart with a seated worker, plus the
## pictogram warning sign for the service crossing. Both meshes are built once
## and shared. Each race dresses them with its own six materials, so the body
## colour follows the course and the wig-wag beacons animate per race.

enum Slot { BODY, TRIM, PAINT, LAMP, BEACON_A, BEACON_B }

## Lowers the model so the tyres clear the road by about two centimetres.
const RIDE := -0.04
const SIGN_SIDE := 1.3
const TRIM_COLOR := Color("#262a2e")
const AMBER := Color("#ffa51a")
const AMBER_DIM := Color("#5c3a0e")
const HUB := Color("#aeb4b9")
const HUB_CAP := Color("#5d646b")
const HEADLIGHT := Color("#fff4cf")
const TAIL_LIGHT := Color("#ff2d1f")
const GRILLE := Color("#15181a")
const SEAT := Color("#30394a")
const ROOF := Color("#efece2")
const HAZARD_DARK := Color("#1d1f21")
const HAZARD_BRIGHT := Color("#ffc61a")
const VEST := Color("#c6f03a")
const REFLECTIVE := Color("#e3e7e2")
const SHIRT := Color("#3e5f8a")
const PANTS := Color("#2a3346")
const BOOTS := Color("#5b3b24")
const GLOVES := Color("#d9b26a")
const SKIN := Color("#c98e64")
const HARD_HAT := Color("#ffc81e")
const CONE := Color("#ff6a1a")
const CONE_BAND := Color("#f4f4ee")
const TOOL_CHEST := Color("#b8322a")
const SHADOW := Color("#0e0f10")
const POLE := Color("#8e959b")
const SIGN_BACK := Color("#9aa1a7")
const SIGN_INK := Color("#141618")
const SIGN_YELLOW := Color("#ffd21a")

static var _cart_mesh: ArrayMesh
static var _sign_mesh: ArrayMesh


static func cart_mesh() -> ArrayMesh:
	if _cart_mesh == null:
		_cart_mesh = _build_cart()
	return _cart_mesh


static func sign_mesh() -> ArrayMesh:
	if _sign_mesh == null:
		_sign_mesh = _build_sign()
	return _sign_mesh


## Returns one material per Slot. Only the enamel takes the course colour.
static func materials(body: Color) -> Array[StandardMaterial3D]:
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = body
	enamel.metallic = 0.2
	enamel.roughness = 0.38
	var trim := StandardMaterial3D.new()
	trim.albedo_color = TRIM_COLOR
	trim.metallic = 0.3
	trim.roughness = 0.62
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.62
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	lamp.vertex_color_is_srgb = true
	var result: Array[StandardMaterial3D] = [enamel, trim, paint, lamp]
	for i in 2:
		var beacon := StandardMaterial3D.new()
		beacon.albedo_color = AMBER
		beacon.roughness = 0.3
		beacon.emission_enabled = true
		beacon.emission = AMBER
		result.append(beacon)
	return result


static func dress(node: MeshInstance3D, palette: Array[StandardMaterial3D]) -> void:
	var mesh := node.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		var slot: int = Slot.get(mesh.surface_get_name(i), Slot.PAINT)
		node.set_surface_override_material(i, palette[slot])


## Alternates the two beacon materials from the crossing angle, so every peer
## shows the same wig-wag.
static func flash(beacons: Array[StandardMaterial3D], angle: float) -> void:
	var level := smoothstep(0.35, 0.65, 0.5 + 0.5 * cos(angle * 9.0))
	for i in beacons.size():
		var lit := level if i % 2 == 0 else 1.0 - level
		beacons[i].albedo_color = AMBER_DIM.lerp(AMBER, lit)
		beacons[i].emission_energy_multiplier = lerpf(0.15, 3.2, lit)


## The cart faces +Z and its driver sits on the +X side. Y is zero at the tyres.
static func _build_cart() -> ArrayMesh:
	var shapes := _shapes(Vector3(0.0, RIDE, 0.0))
	var body := shapes[Slot.BODY]
	var trim := shapes[Slot.TRIM]
	var paint := shapes[Slot.PAINT]
	var lamp := shapes[Slot.LAMP]
	_wheels(trim, paint)
	_chassis(body, trim, paint, lamp)
	_bed(body, trim, paint, lamp)
	_canopy(trim, paint, shapes[Slot.BEACON_A], shapes[Slot.BEACON_B])
	_worker(paint)
	_cargo(trim, paint)
	return _commit(shapes)


static func _wheels(trim: Shape, paint: Shape) -> void:
	var tyre := PackedVector2Array([Vector2(0.13, 0.088), Vector2(0.21, 0.078),
		Vector2(0.21, -0.078), Vector2(0.135, -0.088)])
	for x: float in [-0.58, 0.58]:
		var outward := Vector3(signf(x), 0.0, 0.0)
		for z: float in [-0.5, 0.5]:
			var center := Vector3(x, 0.21, z)
			trim.lathe(center, outward, tyre, 16)
			paint.color = HUB
			paint.disc(center + outward * 0.09, outward, 0.13, 16)
			paint.color = HUB_CAP
			paint.disc(center + outward * 0.097, outward, 0.05, 16)
	paint.color = SHADOW
	paint.ellipse(Vector3(0.0, 0.012, 0.0), Vector3(0.62, 0.0, 0.0), Vector3(0.0, 0.0, 0.72), 16,
		Vector3.UP)


static func _chassis(body: Shape, trim: Shape, paint: Shape, lamp: Shape) -> void:
	trim.block(_at(0.0, 0.27, 0.0), Vector3(0.90, 0.18, 1.40), 0.03)
	trim.block(_at(0.0, 0.38, 0.10), Vector3(1.22, 0.04, 0.50))
	var hood: Array[Vector4] = [Vector4(0.735, 0.58, 0.13, 0.49), Vector4(0.70, 0.64, 0.15, 0.51),
		Vector4(0.55, 0.68, 0.165, 0.53), Vector4(0.34, 0.68, 0.17, 0.53)]
	var rings := body.loft(hood, 16, 0.4)
	body.polygon(rings[0], Vector3.BACK)
	trim.polygon(rings[rings.size() - 1], Vector3.FORWARD)
	for x: float in [-0.40, 0.40]:
		trim.disc(Vector3(x, 0.50, 0.738), Vector3.BACK, 0.085, 12)
		lamp.color = HEADLIGHT
		lamp.disc(Vector3(x, 0.50, 0.742), Vector3.BACK, 0.064, 12)
	paint.color = GRILLE
	paint.polygon(_chamfered(Vector3(0.0, 0.49, 0.739), Vector2(0.22, 0.06), 0.03), Vector3.BACK)
	for x: float in [-0.63, 0.63]:
		body.block(_at(x, 0.42, 0.10), Vector3(0.10, 0.14, 0.48), 0.02)
	# The bumpers set the 1.54 m footprint length.
	for z: float in [-0.74, 0.74]:
		trim.block(_at(0.0, 0.30, z), Vector3(1.24, 0.10, 0.06), 0.022)
	trim.block(_at(0.0, 0.42, 0.0), Vector3(1.10, 0.12, 0.30))
	paint.color = SEAT
	paint.block(_at(0.0, 0.54, 0.0), Vector3(1.14, 0.12, 0.34), 0.035)
	paint.block(Transform3D(Basis(Vector3.RIGHT, -0.17), Vector3(0.0, 0.80, -0.11)),
		Vector3(1.14, 0.36, 0.08), 0.03)
	trim.tube(Vector3(0.27, 0.60, 0.37), Vector3(0.27, 0.84, 0.26), 0.02, 6)
	trim.torus(Vector3(0.27, 0.855, 0.245), Vector3(0.0, 0.91, -0.41).normalized(), 0.11, 0.017,
		12, 4)


static func _bed(body: Shape, trim: Shape, paint: Shape, lamp: Shape) -> void:
	body.block(_at(0.0, 0.47, -0.45), Vector3(1.36, 0.22, 0.62), 0.03)
	for x: float in [-0.65, 0.65]:
		body.block(_at(x, 0.71, -0.465), Vector3(0.06, 0.26, 0.59), 0.012)
		trim.tube(Vector3(x, 0.85, -0.76), Vector3(x, 0.85, -0.17), 0.022, 6)
		var out := signf(x)
		var start := -0.19 if out > 0.0 else -0.74
		paint.hazard(Vector3(x + out * 0.033, 0.64, start), Vector3(0.0, 0.0, -out),
			Vector3(out, 0.0, 0.0), 0.55, 0.14)
	body.block(_at(0.0, 0.71, -0.73), Vector3(1.24, 0.26, 0.06), 0.012)
	trim.tube(Vector3(-0.65, 0.85, -0.745), Vector3(0.65, 0.85, -0.745), 0.022, 6)
	paint.hazard(Vector3(0.58, 0.64, -0.763), Vector3.LEFT, Vector3.FORWARD, 1.16, 0.14)
	trim.block(_at(0.0, 0.71, -0.17), Vector3(1.24, 0.26, 0.05))
	trim.block(_at(0.0, 0.592, -0.45), Vector3(1.22, 0.02, 0.50))
	for x: float in [-0.52, 0.52]:
		trim.polygon(_chamfered(Vector3(x, 0.47, -0.763), Vector2(0.08, 0.05), 0.0),
			Vector3.FORWARD)
		lamp.color = TAIL_LIGHT
		lamp.polygon(_chamfered(Vector3(x, 0.47, -0.767), Vector2(0.06, 0.035), 0.0),
			Vector3.FORWARD)


static func _canopy(trim: Shape, paint: Shape, beacon_a: Shape, beacon_b: Shape) -> void:
	for x: float in [-0.60, 0.60]:
		trim.tube(Vector3(x, 0.66, 0.33), Vector3(x, 1.505, 0.27), 0.03, 6)
		trim.tube(Vector3(x, 0.84, -0.17), Vector3(x, 1.505, -0.17), 0.03, 6)
	paint.color = ROOF
	paint.block(_at(0.0, 1.53, 0.07), Vector3(1.38, 0.06, 0.84), 0.025)
	trim.block(_at(0.0, 1.58, 0.10), Vector3(0.80, 0.04, 0.16), 0.01)
	beacon_a.block(_at(0.19, 1.635, 0.10), Vector3(0.34, 0.08, 0.13), 0.025)
	beacon_b.block(_at(-0.19, 1.635, 0.10), Vector3(0.34, 0.08, 0.13), 0.025)


## The driver follows the chunky proportions of the race-day crowd figures.
static func _worker(paint: Shape) -> void:
	var waist := Vector3(0.27, 0.66, 0.0)
	var chest := waist + Vector3(0.0, 0.224, 0.016)
	var head := chest + Vector3(0.0, 0.248, 0.037)
	var torso := Vector3(0.196, 0.24, 0.144)
	for side: float in [-1.0, 1.0]:
		var hip := waist + Vector3(side * 0.10, -0.03, 0.02)
		var knee := Vector3(waist.x + side * 0.10, 0.66, 0.26)
		var ankle := Vector3(waist.x + side * 0.10, 0.45, 0.31)
		paint.color = PANTS
		paint.limb(hip, knee, 0.135)
		paint.limb(knee, ankle, 0.115)
		paint.color = BOOTS
		paint.ellipsoid(ankle + Vector3(0.0, -0.02, 0.05), Vector3(0.065, 0.05, 0.11), 6, 4)
		var shoulder := chest + Vector3(side * 0.148, 0.08, 0.0)
		var hand := Vector3(waist.x + side * 0.095, 0.878, 0.29)
		paint.color = SHIRT
		paint.limb(shoulder, hand, 0.10)
		paint.color = GLOVES
		paint.ellipsoid(hand, Vector3(0.05, 0.06, 0.056), 6, 4)
	paint.color = VEST
	paint.ellipsoid(chest, torso, 10, 6)
	paint.color = REFLECTIVE
	paint.belt(chest, torso, -0.55, -0.40, 10)
	paint.belt(chest, torso, -0.15, 0.0, 10)
	paint.color = SKIN
	paint.ellipsoid(head, Vector3(0.136, 0.156, 0.132), 10, 6)
	paint.color = HARD_HAT
	paint.ellipsoid(head + Vector3(0.0, 0.055, -0.005), Vector3(0.15, 0.13, 0.155), 10, 3,
		Basis.IDENTITY, true)
	paint.ellipsoid(head + Vector3(0.0, 0.06, 0.02), Vector3(0.18, 0.016, 0.2), 10, 2)


static func _cargo(trim: Shape, paint: Shape) -> void:
	var cone := PackedVector2Array([Vector2(0.016, 0.33), Vector2(0.048, 0.21),
		Vector2(0.06, 0.15), Vector2(0.086, 0.04)])
	var bands := PackedColorArray([CONE, CONE_BAND, CONE])
	for at: Vector3 in [Vector3(-0.40, 0.60, -0.56), Vector3(-0.16, 0.60, -0.60)]:
		trim.block(_at(at.x, at.y + 0.02, at.z), Vector3(0.20, 0.04, 0.20), 0.01)
		paint.lathe(at, Vector3.UP, cone, 8, bands)
	paint.color = TOOL_CHEST
	paint.block(_at(0.30, 0.715, -0.47), Vector3(0.38, 0.23, 0.24), 0.02)
	trim.tube(Vector3(0.20, 0.845, -0.47), Vector3(0.40, 0.845, -0.47), 0.014, 4)


## The sign faces +Z with the post at the origin; +X is the viewer's right.
static func _build_sign() -> ArrayMesh:
	var shapes := _shapes(Vector3.ZERO)
	var trim := shapes[Slot.TRIM]
	var paint := shapes[Slot.PAINT]
	paint.color = POLE
	paint.tube(Vector3.ZERO, Vector3(0.0, 3.24, 0.0), 0.05, 8)
	paint.disc(Vector3(0.0, 3.24, 0.0), Vector3.UP, 0.05, 8)
	var center := Vector3(0.0, 2.12, 0.0)
	var reach := SIGN_SIDE * sqrt(0.5)
	var outline := _diamond(reach, 0.05)
	paint.color = SIGN_BACK
	paint.polygon(_place(outline, center, 0.055), Vector3.FORWARD)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var normal := Vector3(b.y - a.y, a.x - b.x, 0.0).normalized()
		paint.polygon(PackedVector3Array([center + Vector3(a.x, a.y, 0.055),
			center + Vector3(b.x, b.y, 0.055), center + Vector3(b.x, b.y, 0.085),
			center + Vector3(a.x, a.y, 0.085)]), normal)
	paint.color = SIGN_INK
	paint.polygon(_place(outline, center, 0.085), Vector3.BACK)
	paint.color = SIGN_YELLOW
	paint.polygon(_place(_diamond(reach - 0.085, 0.04), center, 0.089), Vector3.BACK)
	paint.color = SIGN_INK
	for piece in _pictogram():
		paint.polygon(_place(piece, center, 0.093), Vector3.BACK)
	trim.block(_at(0.0, 3.14, 0.03), Vector3(0.70, 0.05, 0.05))
	for x: float in [-0.24, 0.24]:
		trim.block(_at(x, 3.14, 0.06), Vector3(0.17, 0.17, 0.09), 0.02)
		trim.block(_at(x, 3.232, 0.10), Vector3(0.17, 0.014, 0.08))
		var lens := shapes[Slot.BEACON_A] if x < 0.0 else shapes[Slot.BEACON_B]
		lens.disc(Vector3(x, 3.14, 0.107), Vector3.BACK, 0.062, 10)
	return _commit(shapes)


## A side-on cart with its driver and canopy over a double-headed arrow.
static func _pictogram() -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [
		_box2(-0.34, -0.05, 0.14, 0.06),
		PackedVector2Array([Vector2(0.12, -0.05), Vector2(0.34, -0.05), Vector2(0.34, 0.03),
			Vector2(0.30, 0.09), Vector2(0.12, 0.09)]),
		_box2(-0.34, 0.06, -0.10, 0.13),
		_box2(-0.13, 0.31, 0.19, 0.35),
		_box2(-0.115, 0.13, -0.09, 0.31),
		PackedVector2Array([Vector2(0.125, 0.09), Vector2(0.15, 0.09), Vector2(0.175, 0.31),
			Vector2(0.15, 0.31)]),
		_box2(-0.03, 0.06, 0.07, 0.17),
		PackedVector2Array([Vector2(0.04, 0.15), Vector2(0.06, 0.125), Vector2(0.135, 0.11),
			Vector2(0.125, 0.14)]),
		_box2(-0.25, -0.325, 0.25, -0.275),
	]
	for u: float in [-0.20, 0.20]:
		pieces.append(_circle2(Vector2(u, -0.07), 0.075, 12))
	pieces.append(_circle2(Vector2(0.025, 0.225), 0.05, 10))
	for s: float in [-1.0, 1.0]:
		pieces.append(PackedVector2Array([Vector2(s * 0.38, -0.30), Vector2(s * 0.24, -0.21),
			Vector2(s * 0.24, -0.39)]))
	return pieces


static func _shapes(lift: Vector3) -> Array[Shape]:
	var result: Array[Shape] = []
	for slot in Slot.size():
		var shape := Shape.new()
		shape.lift = lift
		result.append(shape)
	return result


static func _commit(shapes: Array[Shape]) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for slot in shapes.size():
		var shape := shapes[slot]
		if shape.indices.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = shape.verts
		arrays[Mesh.ARRAY_NORMAL] = shape.normals
		arrays[Mesh.ARRAY_COLOR] = shape.colors
		arrays[Mesh.ARRAY_INDEX] = shape.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, Slot.keys()[slot])
	return mesh


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## A rectangle in the XY plane with chamfered corners, centred on center.
static func _chamfered(center: Vector3, half: Vector2, cut: float) -> PackedVector3Array:
	var corners := PackedVector3Array()
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		if cut > 0.0:
			corners.push_back(center + Vector3(corner.x * half.x, corner.y * (half.y - cut), 0.0))
			corners.push_back(center + Vector3(corner.x * (half.x - cut), corner.y * half.y, 0.0))
		else:
			corners.push_back(center + Vector3(corner.x * half.x, corner.y * half.y, 0.0))
	return corners


static func _diamond(reach: float, cut: float) -> PackedVector2Array:
	var tips := PackedVector2Array([Vector2(reach, 0.0), Vector2(0.0, reach), Vector2(-reach, 0.0),
		Vector2(0.0, -reach)])
	var result := PackedVector2Array()
	for i in 4:
		var tip := tips[i]
		result.push_back(tip + (tips[(i + 3) % 4] - tip).normalized() * cut)
		result.push_back(tip + (tips[(i + 1) % 4] - tip).normalized() * cut)
	return result


static func _place(points: PackedVector2Array, center: Vector3, z: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for point: Vector2 in points:
		result.push_back(center + Vector3(point.x, point.y, z))
	return result


static func _box2(left: float, bottom: float, right: float, top: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(left, bottom), Vector2(right, bottom), Vector2(right, top),
		Vector2(left, top)])


static func _circle2(center: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in sides:
		var angle := TAU * float(i) / float(sides)
		result.push_back(center + Vector2(cos(angle), sin(angle)) * radius)
	return result


## Collects one surface. Every helper takes outward normals and winds its
## triangles to match.
class Shape:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var color := Color.WHITE
	var lift := Vector3.ZERO

	func point(at: Vector3, normal: Vector3) -> int:
		verts.push_back(at + lift)
		normals.push_back(normal)
		colors.push_back(color)
		return verts.size() - 1

	## Godot draws clockwise triangles as front faces.
	func tri(a: int, b: int, c: int) -> void:
		var facing := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		indices.push_back(a)
		if facing.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.push_back(c)
			indices.push_back(b)
		else:
			indices.push_back(b)
			indices.push_back(c)

	func polygon(corners: PackedVector3Array, normal: Vector3) -> void:
		var first := verts.size()
		for corner: Vector3 in corners:
			point(corner, normal)
		for i in range(1, corners.size() - 1):
			tri(first, first + i, first + i + 1)

	func ellipse(center: Vector3, u: Vector3, v: Vector3, sides: int, normal: Vector3) -> void:
		var corners := PackedVector3Array()
		for i in sides:
			var angle := TAU * (float(i) + 0.5) / float(sides)
			corners.push_back(center + u * cos(angle) + v * sin(angle))
		polygon(corners, normal)

	func disc(center: Vector3, axis: Vector3, radius: float, sides: int) -> void:
		var u := perpendicular(axis)
		ellipse(center, u * radius, axis.cross(u) * radius, sides, axis)

	## A box whose edges and corners are chamfered by bevel.
	func block(frame: Transform3D, size: Vector3, bevel := 0.0) -> void:
		var outer := size * 0.5
		var cut := minf(bevel, minf(outer.x, minf(outer.y, outer.z)) * 0.8)
		var inner := outer - Vector3.ONE * cut
		for axis in 3:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			for s: float in [-1.0, 1.0]:
				var face := PackedVector3Array()
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var p := Vector3.ZERO
					p[axis] = s * outer[axis]
					p[u] = corner.x * inner[u]
					p[v] = corner.y * inner[v]
					face.push_back(frame * p)
				var normal := Vector3.ZERO
				normal[axis] = s
				polygon(face, frame.basis * normal)
		if cut <= 0.0:
			return
		for i in 3:
			for j in range(i + 1, 3):
				var k := 3 - i - j
				for si: float in [-1.0, 1.0]:
					for sj: float in [-1.0, 1.0]:
						var strip := PackedVector3Array()
						for step in 4:
							var p := Vector3.ZERO
							var on_i := step < 2
							p[i] = si * (outer[i] if on_i else inner[i])
							p[j] = sj * (inner[j] if on_i else outer[j])
							p[k] = inner[k] * (1.0 if step == 1 or step == 2 else -1.0)
							strip.push_back(frame * p)
						var normal := Vector3.ZERO
						normal[i] = si
						normal[j] = sj
						polygon(strip, frame.basis * normal.normalized())
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					polygon(PackedVector3Array([
						frame * Vector3(sx * outer.x, sy * inner.y, sz * inner.z),
						frame * Vector3(sx * inner.x, sy * outer.y, sz * inner.z),
						frame * Vector3(sx * inner.x, sy * inner.y, sz * outer.z)]),
						frame.basis * Vector3(sx, sy, sz).normalized())

	## A smooth ellipsoid, or only its upper half when dome is set.
	func ellipsoid(center: Vector3, radii: Vector3, sides: int, rings: int,
			basis := Basis.IDENTITY, dome := false) -> void:
		var top := point(center + basis * Vector3(0.0, radii.y, 0.0), basis * Vector3.UP)
		var last := rings if dome else rings - 1
		var span := PI * 0.5 if dome else PI
		var first := verts.size()
		for r in range(1, last + 1):
			var polar := span * float(r) / float(rings)
			for s in sides:
				var azimuth := TAU * float(s) / float(sides)
				var unit := Vector3(sin(polar) * cos(azimuth), cos(polar), sin(polar) * sin(azimuth))
				point(center + basis * (unit * radii), (basis * (unit / radii)).normalized())
		for s in sides:
			tri(top, first + s, first + (s + 1) % sides)
		for r in last - 1:
			var row := first + r * sides
			for s in sides:
				var t := (s + 1) % sides
				tri(row + s, row + t, row + sides + t)
				tri(row + s, row + sides + t, row + sides + s)
		if not dome:
			var bottom := point(center - basis * Vector3(0.0, radii.y, 0.0), basis * Vector3.DOWN)
			var row := first + (last - 1) * sides
			for s in sides:
				tri(bottom, row + s, row + (s + 1) % sides)

	## A spectator-style limb: an ellipsoid stretched from a to b.
	func limb(a: Vector3, b: Vector3, width: float) -> void:
		var axis := a.direction_to(b)
		var right := perpendicular(axis)
		ellipsoid((a + b) * 0.5, Vector3(width * 0.5, a.distance_to(b) * 0.5 + width * 0.12,
			width * 0.5), 6, 4, Basis(right, axis, right.cross(axis)))

	## A band hugging an ellipsoid between two heights given as fractions of radii.y.
	func belt(center: Vector3, radii: Vector3, low: float, high: float, sides: int) -> void:
		var first := verts.size()
		for s in sides:
			var azimuth := TAU * float(s) / float(sides)
			for height: float in [low, high]:
				var ring := sqrt(maxf(1.0 - height * height, 0.0))
				var unit := Vector3(ring * cos(azimuth), height, ring * sin(azimuth))
				point(center + unit * radii * 1.04, (unit / radii).normalized())
		for s in sides:
			var a := first + s * 2
			var b := first + ((s + 1) % sides) * 2
			tri(a, a + 1, b + 1)
			tri(a, b + 1, b)

	func tube(a: Vector3, b: Vector3, radius: float, sides: int) -> void:
		var axis := a.direction_to(b)
		var u := perpendicular(axis)
		var v := axis.cross(u)
		var first := verts.size()
		for s in sides:
			var angle := TAU * float(s) / float(sides)
			var out := u * cos(angle) + v * sin(angle)
			point(a + out * radius, out)
			point(b + out * radius, out)
		for s in sides:
			var here := first + s * 2
			var next := first + ((s + 1) % sides) * 2
			tri(here, here + 1, next + 1)
			tri(here, next + 1, next)

	func torus(center: Vector3, axis: Vector3, major: float, minor: float, sides: int,
			rings: int) -> void:
		var u := perpendicular(axis)
		var v := axis.cross(u)
		var first := verts.size()
		for s in sides:
			var angle := TAU * float(s) / float(sides)
			var out := u * cos(angle) + v * sin(angle)
			for r in rings:
				var turn := TAU * float(r) / float(rings)
				var normal := out * cos(turn) + axis * sin(turn)
				point(center + out * major + normal * minor, normal)
		for s in sides:
			var here := first + s * rings
			var next := first + ((s + 1) % sides) * rings
			for r in rings:
				var up := (r + 1) % rings
				tri(here + r, next + r, next + up)
				tri(here + r, next + up, here + up)

	## Revolves (radius, axial) points about the axis. The profile runs over the
	## outside from its +axial end to its -axial end, one colour per band.
	func lathe(origin: Vector3, axis: Vector3, profile: PackedVector2Array, sides: int,
			band_colors := PackedColorArray()) -> void:
		var u := perpendicular(axis)
		var v := axis.cross(u)
		for i in profile.size() - 1:
			if i < band_colors.size():
				color = band_colors[i]
			var p := profile[i]
			var q := profile[i + 1]
			var slope := Vector2(p.y - q.y, q.x - p.x).normalized()
			var first := verts.size()
			for s in sides:
				var angle := TAU * float(s) / float(sides)
				var out := u * cos(angle) + v * sin(angle)
				var normal := (out * slope.x + axis * slope.y).normalized()
				point(origin + out * p.x + axis * p.y, normal)
				point(origin + out * q.x + axis * q.y, normal)
			for s in sides:
				var here := first + s * 2
				var next := first + ((s + 1) % sides) * 2
				tri(here, here + 1, next + 1)
				tri(here, next + 1, next)

	## Sweeps rounded-rectangle sections (z, half width, half height, centre y)
	## and returns their rings so the caller can close the ends.
	func loft(sections: Array[Vector4], sides: int, power: float) -> Array[PackedVector3Array]:
		var rings: Array[PackedVector3Array] = []
		for section in sections:
			var ring := PackedVector3Array()
			for s in sides:
				var angle := TAU * (float(s) + 0.5) / float(sides)
				var c := cos(angle)
				var w := sin(angle)
				ring.push_back(Vector3(section.y * signf(c) * pow(absf(c), power),
					section.w + section.z * signf(w) * pow(absf(w), power), section.x))
			rings.append(ring)
		var first := verts.size()
		for k in rings.size():
			for s in sides:
				var here := rings[k][s]
				var around := rings[k][(s + 1) % sides] - rings[k][(s + sides - 1) % sides]
				var along := rings[mini(k + 1, rings.size() - 1)][s] - rings[maxi(k - 1, 0)][s]
				var normal := around.cross(along).normalized()
				if normal.dot(Vector3(here.x, here.y - sections[k].w, 0.0)) < 0.0:
					normal = -normal
				point(here, normal)
		for k in rings.size() - 1:
			for s in sides:
				var a := first + k * sides + s
				var b := first + k * sides + (s + 1) % sides
				tri(a, b, b + sides)
				tri(a, b + sides, a + sides)
		return rings

	## Black and yellow 45-degree stripes on a rectangle that starts at origin.
	func hazard(origin: Vector3, along: Vector3, normal: Vector3, length: float,
			height: float) -> void:
		var up := Vector3.UP
		color = HAZARD_DARK
		polygon(PackedVector3Array([origin, origin + along * length,
			origin + along * length + up * height, origin + up * height]), normal)
		color = HAZARD_BRIGHT
		var proud := origin + normal * 0.003
		var start := -height
		while start < length:
			var stripe := PackedVector2Array([Vector2.ZERO, Vector2(length, 0.0),
				Vector2(length, height), Vector2(0.0, height)])
			stripe = clip(stripe, Vector2(-1.0, 1.0), -start)
			stripe = clip(stripe, Vector2(1.0, -1.0), start + 0.07)
			if stripe.size() >= 3:
				var corners := PackedVector3Array()
				for p: Vector2 in stripe:
					corners.push_back(proud + along * p.x + up * p.y)
				polygon(corners, normal)
			start += 0.14

	## Keeps the part of a convex polygon where normal.dot(point) <= limit.
	static func clip(shape: PackedVector2Array, normal: Vector2, limit: float) -> PackedVector2Array:
		var result := PackedVector2Array()
		for i in shape.size():
			var a := shape[i]
			var b := shape[(i + 1) % shape.size()]
			var da := normal.dot(a) - limit
			var db := normal.dot(b) - limit
			if da <= 0.0:
				result.push_back(a)
			if (da <= 0.0) != (db <= 0.0):
				result.push_back(a.lerp(b, da / (da - db)))
		return result

	static func perpendicular(axis: Vector3) -> Vector3:
		var helper := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		return axis.cross(helper).normalized()
