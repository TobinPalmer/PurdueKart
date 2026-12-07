extends Node3D
## The equipped prop attaches to the driver’s animated hand socket.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemModel := preload("res://racing/item_model.gd")
const RaceHud := preload("res://ui/race_hud.gd")
const ATLAS := preload("res://art/ui/campus-item-icons.png")
const ICON_SIZE := 96
const COLUMNS := 7
const STACK_CELLS := {"Turbo Trio": 21, "Marker Trio": 22, "Bank Trio": 23, "Finder Trio": 24}
const PICKUP_TIME := 0.36
## A single prop is a little narrower than the driver's head, about 0.7 to 0.9 of its width. It rides up in the
## raised hand beside the helmet, lifted along the hand's up axis and only just out along the carry arm, so it
## neither hides the face from the side nor sits over the head from behind.
const HAND_SIZE := 0.50
const HAND_LIFT := 0.10
const HAND_OUT := 0.05
const STACK_SIZE := 0.50
## Stacked charges circle the kart at bumper height, on an ellipse wide enough to clear the wheels and the nose.
const ORBIT_SIZE := 0.70
const ORBIT_HEIGHT := 0.45
const ORBIT_RADIUS := Vector2(1.66, 2.10)
## A newly granted item stays out of the hand while the HUD reel rolls, so the prop lands with the slot.
const REVEAL_TIME: float = RaceHud.ItemRing.SPIN_TIME
static var _icons: Dictionary = {}
static var _gleam_mesh: BoxMesh

var _item := ""
var _model_count := 0
var _model: Node3D
var _pose_time := 0.0
var _orbit_anchor: Node3D
var _trail_anchor: Node3D
var _trail_role := ItemCatalog.Role.NONE
var _orbit_angle := 0.0
var _orbit_spacing := TAU / 3.0
var _orbit_spacing_from := TAU / 3.0
var _gleam: Node3D
## The inventory carry() last saw, and how long the new item's reel has left to roll.
var _granted := ""
var _granted_charges := 0
var _granted_reserve := ""
var _granted_use_time := 0.0
var _reveal_left := 0.0

static func icon_for(role: ItemCatalog.Role, item := "") -> AtlasTexture:
	if role == ItemCatalog.Role.NONE:
		return null
	var cell: int = STACK_CELLS.get(item, role - 1)
	if not _icons.has(cell):
		var texture := AtlasTexture.new()
		texture.atlas = ATLAS
		texture.region = Rect2((cell % COLUMNS) * ICON_SIZE, (cell / COLUMNS) * ICON_SIZE, ICON_SIZE, ICON_SIZE)
		texture.filter_clip = true
		_icons[cell] = texture
	return _icons[cell]


func _ready() -> void:
	hide()
	set_process(false)


func _process(delta: float) -> void:
	_reveal_left = maxf(0.0, _reveal_left - delta)
	if not is_instance_valid(_model):
		set_process(_reveal_left > 0.0)
		return
	_pose_time += delta
	# A quick overshoot on equip gives way to a small sway in the driver's hand.
	var entry := minf(_pose_time / 0.30, 1.0)
	var spring := (1.0 - entry) * (1.0 - entry) * cos(entry * TAU * 0.75)
	_model.scale = Vector3.ONE * (1.0 - spring * 0.32)
	_model.position.y = sin(_pose_time * 5.0) * 0.025 - spring * 0.04
	_model.rotation.y = PI + sin(_pose_time * 3.8) * 0.16
	_model.rotation.z = sin(_pose_time * 5.0) * 0.10 + spring * 0.22
	if is_instance_valid(_trail_anchor):
		for i in _model_count:
			var prop := _model.get_child(i) as Node3D
			var offset := ItemCatalog.trailing_offset(i, _model_count)
			offset.y += sin(_pose_time * 8.0 - i * 0.8) * 0.064
			prop.global_position = _trail_anchor.to_global(offset)
			var yaw := sin(_pose_time * 5.0 - i * 0.7) * 0.15
			var prop_scale := 0.88 if _model_count > 1 else 1.0
			prop.global_basis = _trail_anchor.global_basis.rotated(Vector3.UP, yaw).scaled_local(Vector3.ONE * prop_scale)
	elif is_instance_valid(_orbit_anchor) and STACK_CELLS.has(_item):
		_orbit_angle = fposmod(_orbit_angle + delta * 2.7, TAU)
		_orbit_spacing = lerpf(_orbit_spacing_from, TAU / _model_count, smoothstep(0.0, 0.24, _pose_time))
		for i in _model_count:
			var prop := _model.get_child(i) as Node3D
			var angle := _orbit_angle + _orbit_spacing * i
			# Low over the road, the tilt and bob stay small enough to keep the props off it.
			var height := ORBIT_HEIGHT + sin(angle) * 0.05 + sin(_pose_time * 6.0 + angle) * 0.05
			prop.global_position = _orbit_anchor.to_global(Vector3(cos(angle) * ORBIT_RADIUS.x, height,
				sin(angle) * ORBIT_RADIUS.y))
	if is_instance_valid(_gleam):
		var progress := _pose_time / PICKUP_TIME
		if progress >= 1.0:
			_gleam.queue_free()
			_gleam = null
			return
		var reach := lerpf(0.24, 0.94, ease(progress, 0.42))
		var brightness := maxf(0.01, sin(progress * PI) * (1.0 - progress * 0.5))
		for i in _gleam.get_child_count():
			var spark := _gleam.get_child(i) as MeshInstance3D
			var angle := spark.rotation.z
			spark.position = Vector3(cos(angle) * reach, sin(angle) * reach, 0.14)
			spark.scale = Vector3.ONE * brightness


## Follows a driver's inventory. A newly granted item rolls through the HUD reel first, so it shows only when
## the reel lands. The reserve stepping forward slides into the slot without a reel and shows at once. Using
## or trailing the item mid-reel snaps the reel, so the prop appears then. A LAN guest sees the same edges in
## its snapshots. hidden keeps the prop away (finished, autopilot) without losing track of the reel.
func carry(item: String, charges: int, reserve: String, use_time: float, hidden := false,
		orbit_anchor: Node3D = null, trail_anchor: Node3D = null) -> void:
	if item != _granted:
		var promoted := item == _granted_reserve and reserve != _granted_reserve
		_reveal_left = 0.0 if item.is_empty() or promoted else REVEAL_TIME
	elif charges < _granted_charges or use_time > _granted_use_time:
		_reveal_left = 0.0
	if trail_anchor != null:
		_reveal_left = 0.0
	_granted = item
	_granted_charges = charges
	_granted_reserve = reserve
	_granted_use_time = use_time
	if _reveal_left > 0.0:
		set_process(true)
	show_item("" if hidden or _reveal_left > 0.0 else item, charges, orbit_anchor, trail_anchor)


## True while a newly granted item waits for the HUD reel to land.
func revealing() -> bool:
	return _reveal_left > 0.0


func show_item(item: String, charges := 1, orbit_anchor: Node3D = null, trail_anchor: Node3D = null) -> void:
	var role := ItemCatalog.get_role(item)
	var count := clampi(charges, 1, 3) if STACK_CELLS.has(item) else 1
	var trail_role := ItemCatalog.trailing_role(item, charges) if trail_anchor != null else ItemCatalog.Role.NONE
	if trail_role != ItemCatalog.Role.NONE:
		count = ItemCatalog.trailing_count(item, charges)
	_orbit_anchor = orbit_anchor
	_trail_anchor = trail_anchor
	if item == _item and count == _model_count and trail_role == _trail_role:
		if trail_anchor != null:
			_process(0.0)
		return
	var new_item := item != _item
	_item = item
	_model_count = count
	_trail_role = trail_role
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
		_model = null
		_gleam = null
	visible = role != ItemCatalog.Role.NONE
	set_process(visible or _reveal_left > 0.0)
	if visible:
		_pose_time = 0.0
		if new_item:
			_orbit_angle = 0.0
			_orbit_spacing = TAU / count
		_orbit_spacing_from = _orbit_spacing
		_model = Node3D.new()
		add_child(_model)
		if trail_role != ItemCatalog.Role.NONE:
			for i in count:
				ItemModel.mount(_model, trail_role)
		elif is_instance_valid(_orbit_anchor) and STACK_CELLS.has(item):
			for i in count:
				ItemModel.mount(_model, role, Vector3.ZERO, ORBIT_SIZE)
		# The model turns to face back (rotation.y is PI), so its -x points out along the carry arm.
		elif count == 1:
			ItemModel.mount(_model, role, Vector3(-HAND_OUT, HAND_LIFT, 0.0), HAND_SIZE)
		else:
			for i in count:
				var offset := float(i) - float(count - 1) * 0.5
				ItemModel.mount(_model, role, Vector3(offset * 0.29 - HAND_OUT, HAND_LIFT + absf(offset) * 0.15,
					-absf(offset) * 0.17), STACK_SIZE)
		if new_item:
			_add_pickup_gleam(_model.get_child(0) as Node3D)
		_process(0.0)


func _add_pickup_gleam(prop: Node3D) -> void:
	if _gleam_mesh == null:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#fff0ba")
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_gleam_mesh = BoxMesh.new()
		_gleam_mesh.size = Vector3(0.26, 0.06, 0.06)
		_gleam_mesh.material = material
	_gleam = Node3D.new()
	prop.add_child(_gleam)
	for i in 5:
		var spark := MeshInstance3D.new()
		spark.mesh = _gleam_mesh
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.rotation.z = (float(i) + 0.25) * TAU / 5.0
		_gleam.add_child(spark)
