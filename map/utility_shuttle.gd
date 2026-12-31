extends RefCounted
## The union's utility shuttle, which works back and forth along one lane of Union Run. It has the
## same shape at both ends and never turns round. One mesh is built once and shared.

const ServiceCart := preload("res://map/service_cart.gd")
const Slot := ServiceCart.Slot
const ENAMEL := Color("#62909f")
const GLASS := Color("#283e53")
const STRIPE := Color("#f3c36e")
const LAMP_LIT := Color("#ffebbb")
const LAMP_DARK := Color("#6b2a22")

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func materials() -> Array[StandardMaterial3D]:
	return ServiceCart.materials(ENAMEL)


## Lights the lamps at the end that leads and dims the other end's.
static func point(palette: Array[StandardMaterial3D], forward: bool) -> void:
	for slot: int in [Slot.BEACON_A, Slot.BEACON_B]:
		var leads := (slot == Slot.BEACON_A) == forward
		var lamp := palette[slot]
		lamp.albedo_color = LAMP_LIT if leads else LAMP_DARK
		lamp.emission = lamp.albedo_color
		lamp.emission_energy_multiplier = 2.2 if leads else 0.5


## Y is zero at the tyres. BEACON_A holds the +Z lamps and BEACON_B the -Z lamps.
static func _build() -> ArrayMesh:
	var shapes := ServiceCart._shapes(Vector3.ZERO)
	var body := shapes[Slot.BODY]
	var trim := shapes[Slot.TRIM]
	var paint := shapes[Slot.PAINT]
	var lamp := shapes[Slot.LAMP]
	body.block(ServiceCart._at(0.0, 0.40, 0.0), Vector3(1.51, 0.54, 2.52), 0.08)
	paint.color = GLASS
	paint.block(ServiceCart._at(0.0, 0.83, 0.0), Vector3(1.28, 0.48, 1.70), 0.05)
	body.block(ServiceCart._at(0.0, 1.11, 0.0), Vector3(1.49, 0.16, 1.93), 0.05)
	var tyre := PackedVector2Array([Vector2(0.18, 0.135), Vector2(0.29, 0.12),
		Vector2(0.29, -0.12), Vector2(0.18, -0.135)])
	for x: float in [-1.0, 1.0]:
		var outward := Vector3(x, 0.0, 0.0)
		body.block(ServiceCart._at(x * 0.65, 0.84, 0.0), Vector3(0.12, 0.48, 0.16))
		paint.color = STRIPE
		paint.block(ServiceCart._at(x * 0.755, 0.46, 0.0), Vector3(0.025, 0.10, 2.05))
		for z: float in [-0.82, 0.82]:
			var hub := Vector3(x * 0.67, 0.29, z)
			trim.lathe(hub, outward, tyre, 16)
			paint.color = ServiceCart.HUB
			paint.disc(hub + outward * 0.137, outward, 0.18, 16)
	for z: float in [-1.0, 1.0]:
		trim.block(ServiceCart._at(0.0, 0.27, z * 1.27), Vector3(1.59, 0.16, 0.19), 0.03)
		shapes[Slot.BEACON_A if z > 0.0 else Slot.BEACON_B].block(
			ServiceCart._at(0.0, 0.49, z * 1.268), Vector3(0.85, 0.14, 0.06))
		lamp.color = ServiceCart.AMBER
		lamp.block(ServiceCart._at(0.0, 1.24, z * 0.58), Vector3(0.24, 0.13, 0.25))
	return ServiceCart._commit(shapes)
