extends Node3D
## The equipped prop attaches to the driver’s animated hand socket.

const ItemCatalog := preload("res://racing/item_catalog.gd")
const ItemModel := preload("res://racing/item_model.gd")
const RaceHud := preload("res://ui/race_hud.gd")
## The HUD icon atlas. With ItemModel.CAMPUS_ALTERNATES it is the one with the alternate props' icons.
const ATLAS: Texture2D = preload("res://art/ui/campus-item-icons-alt.png") if ItemModel.CAMPUS_ALTERNATES \
		else preload("res://art/ui/campus-item-icons.png")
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
## On a kart, a Pit Kit holds the item it uses next (or trails it) while the rest circle the kart as minis, a little
## higher and closer in than a stack's orbit. Each use pops the ring's leading mini as it moves into the hand.
const RING_SIZE := 0.42
const RING_HEIGHT := 0.62
const RING_RADIUS := Vector2(1.45, 1.9)
const RING_RATE := TAU / 3.0
const RING_POP := 0.22
## A newly granted item stays out of the hand while the HUD reel rolls, so the prop lands with the slot.
const REVEAL_TIME: float = RaceHud.ItemRing.SPIN_TIME
## A Track Hound mounts a brass hound's head on the front bumper for its whole run. It bites at once and then
## every BITE_EVERY seconds, as item_rules.gd sets plant_time and plant_bite_cooldown: the head draws back over
## the last BITE_WIND_UP s of a beat, lunges PLANT_LUNGE metres forward within BITE_LUNGE s and snaps its jaw
## shut there, and is back by BITE_BACK s. It pivots on the base of its neck at PLANT_SEAT, off to the kart's
## left of the nose so the chase camera sees it past the driver's helmet.
const PLANT_TIME := 3.0
const BITE_EVERY := 0.85
const BITE_LUNGE := 0.15
const BITE_BACK := 0.4
const BITE_WIND_UP := 0.25
const PLANT_SIZE := 0.92
const PLANT_SEAT := Vector3(0.45, 0.50, 1.28)
const PLANT_LUNGE := 0.4
## The head draws back BITE_DRAW of a lunge before it bites. A full lunge shoves the neck BITE_SHOVE metres
## forward and tips it BITE_TIP radians on its base, which together carry the head PLANT_LUNGE forward.
const BITE_DRAW := 0.25
const BITE_SHOVE := 0.26
const BITE_TIP := 0.35
## The head's own clock runs ahead of the kart's plant_time by at most this much, so it stops with the race.
const PLANT_LEAD := 0.06
## A Decoy Pennant's ghost flies from the user's hand to the rival it robs, hovers there in a puff of wisps,
## and carries the item back, tucking into the hand just as the HUD reel lands on it.
const GHOST_SIZE := 1.0
const GHOST_OUT := 0.42
const GHOST_HOVER := 0.18
const GHOST_TUCK := 0.12
const GHOST_BACK: float = REVEAL_TIME - GHOST_OUT - GHOST_HOVER - GHOST_TUCK
const WISP_SHADER := preload("res://racing/rocket_smoke.gdshader")
## The user turns see-through (alpha 0.35) for the steal's 2 s guard (item_rules.gd ROLE.STEAL).
const HAUNT_TIME := 2.0
const HAUNT_FADE := 0.65
## A Chalk Cloud puffs chalk dust out of the user's hand while a cloud of it streaks off ahead: CHALK_REACH ahead and
## CHALK_RISE up within CHALK_FLIGHT, slowing all the way, then billowing out as it fades over CHALK_FADE. Every
## peer plays it from the use cue, whether or not a rival is ahead to blind. It rides with the kart rather than
## hanging where it was thrown, which at racing speed would blow it back through the chase camera.
const CHALK_FLIGHT := 0.5
const CHALK_FADE := 0.45
const CHALK_REACH := 14.0
const CHALK_RISE := 1.6
## The cloud slows as it goes, covering 86 % of its flight in its first two CHALK_EASE seconds.
const CHALK_EASE := 0.25
const CHALK_SHADE := Color("#d9d3c5")
static var _icons: Dictionary = {}
static var _gleam_mesh: BoxMesh
static var _wisp_quad: QuadMesh
static var _chalk_quad: QuadMesh
## Every carried prop in the scene, so a ghost can find the rival who just lost the item it stole.
static var _carriers: Array = []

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
## The prop in hand: the item's own, or a Pit Kit's next item.
var _hand_role := ItemCatalog.Role.NONE
var _ring: Node3D
## The KIT_ITEMS index of the ring's leading mini, or KIT_ITEMS.size() with no ring.
var _ring_first: int = ItemCatalog.KIT_ITEMS.size()
var _ring_angle := 0.0
var _ring_spacing := TAU / 7.0
var _ring_spacing_from := TAU / 7.0
## Seconds since the ring last closed up after a pop, and since it appeared.
var _ring_time := 0.0
var _ring_age := 0.0
## The inventory carry() last saw, and how long the new item's reel has left to roll.
var _granted := ""
var _granted_charges := 0
var _granted_reserve := ""
var _granted_use_time := 0.0
var _reveal_left := 0.0
## The item this driver last lost, and the physics frame it went.
var _lost_item := ""
var _lost_frame := -1
var _plant: Node3D
var _plant_age := 0.0
## The age the kart's plant_time last gave.
var _plant_target := 0.0
## Seconds into a plant's early exit; below zero while it runs.
var _plant_end := -1.0
var _ghost: Node3D
var _ghost_trail: CPUParticles3D
## Seconds into the ghost's flight; below zero when there is none.
var _steal_age := -1.0
var _steal_frame := -1
var _stolen := ""
## The robbed rival's body, while the ghost looks for it (_victim_search frames) and after it is found.
var _victim: Node3D
var _victim_search := 0
var _victim_found := false
var _victim_at := Vector3.ZERO
var _burst_done := false
## The user's meshes the guard turns see-through, and their own transparency while it is laid on.
var _haunt_parts: Array = []
var _haunt_own := PackedFloat32Array()
var _haunt_applied := false
## Seconds into the user's see-through guard; below zero when there is none.
var _haunt_age := -1.0
## A Chalk Cloud's dust rides in _chalk, which follows the kart (_chalk_frame), and its cloud flies out from
## _chalk_from, the hand in the kart's space, to _chalk_to.
var _chalk: Node3D
var _chalk_frame: Node3D
var _chalk_cloud: Node3D
var _chalk_streak: CPUParticles3D
var _chalk_from := Vector3.ZERO
var _chalk_to := Vector3.ZERO
## Seconds since the Chalk Cloud went; below zero when there is none.
var _chalk_age := -1.0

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


func _enter_tree() -> void:
	_carriers.append(self)


func _exit_tree() -> void:
	_carriers.erase(self)
	if is_instance_valid(_plant):
		_plant.queue_free()
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_end_haunt()
	_end_chalk()


func _process(delta: float) -> void:
	_reveal_left = maxf(0.0, _reveal_left - delta)
	_animate_plant(delta)
	_animate_ghost(delta)
	_animate_chalk(delta)
	if is_instance_valid(_ring):
		_pose_ring(delta)
	if _haunt_age >= 0.0:
		_haunt_age += delta
		if _haunt_age >= HAUNT_TIME:
			_end_haunt()
	if not is_instance_valid(_model):
		set_process(_busy())
		return
	_pose_model(delta)


func _busy() -> bool:
	return (_reveal_left > 0.0 or is_instance_valid(_plant) or is_instance_valid(_ring) or _steal_age >= 0.0
		or _haunt_age >= 0.0 or _chalk_age >= 0.0)


func _pose_model(delta: float) -> void:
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
## the reel lands. The reserve stepping forward slides into the slot without a reel and shows at once. An item
## box's prize or a stolen item can't be used or trailed until its roulette lands (kart.gd ITEM_ROULETTE_TIME),
## so only an item that came without one (store_item()) can be spent or trailed while the reel still rolls, and
## doing so ends the reel so the prop appears then. A LAN guest sees the same edges in its snapshots.
## hidden keeps the prop away (finished, autopilot) without losing track of the reel.
## Returns true on the frame a Decoy Pennant steal lands, when the ghost sets off for the robbed rival.
func carry(item: String, charges: int, reserve: String, use_time: float, hidden := false,
		orbit_anchor: Node3D = null, trail_anchor: Node3D = null) -> bool:
	var stole := false
	if item != _granted:
		var promoted := item == _granted_reserve and reserve != _granted_reserve
		_reveal_left = 0.0 if item.is_empty() or promoted else REVEAL_TIME
		if not _granted.is_empty():
			_lost_item = _granted
			_lost_frame = Engine.get_physics_frames()
		# A steal swaps the pennant for the rival's item in one step; spending it otherwise leaves nothing or
		# promotes the reserve.
		stole = ItemCatalog.get_role(_granted) == ItemCatalog.Role.STEAL and not item.is_empty() and not promoted
	else:
		if charges < _granted_charges or use_time > _granted_use_time:
			_reveal_left = 0.0
		# A reserve of the same name stepping into the slot still means the item in hand went.
		if not item.is_empty() and reserve != _granted_reserve and _granted_reserve == item:
			_lost_item = item
			_lost_frame = Engine.get_physics_frames()
	if trail_anchor != null:
		_reveal_left = 0.0
	_granted = item
	_granted_charges = charges
	_granted_reserve = reserve
	_granted_use_time = use_time
	if _reveal_left > 0.0:
		set_process(true)
	show_item("" if hidden or _reveal_left > 0.0 else item, charges, orbit_anchor, trail_anchor)
	if stole:
		_launch_ghost(item)
	return stole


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
	var hand_role := role
	var ring_first: int = ItemCatalog.KIT_ITEMS.size()
	if role == ItemCatalog.Role.KIT and is_instance_valid(orbit_anchor):
		hand_role = ItemCatalog.active_role(item, charges)
		ring_first = ItemCatalog.get_charges(item) - charges + 1
	_set_ring(ring_first, role == ItemCatalog.Role.KIT)
	if item == _item and count == _model_count and trail_role == _trail_role and hand_role == _hand_role:
		if trail_anchor != null:
			_pose_model(0.0)
		return
	var new_item := item != _item or hand_role != _hand_role
	_item = item
	_hand_role = hand_role
	_model_count = count
	_trail_role = trail_role
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
		_model = null
		_gleam = null
	visible = role != ItemCatalog.Role.NONE
	set_process(visible or _busy())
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
			_cast_shadow(ItemModel.mount(_model, hand_role, Vector3(-HAND_OUT, HAND_LIFT, 0.0), HAND_SIZE))
		else:
			for i in count:
				var offset := float(i) - float(count - 1) * 0.5
				_cast_shadow(ItemModel.mount(_model, role, Vector3(offset * 0.29 - HAND_OUT,
					HAND_LIFT + absf(offset) * 0.15, -absf(offset) * 0.17), STACK_SIZE))
		if new_item:
			_add_pickup_gleam(_model.get_child(0) as Node3D)
		_pose_model(0.0)


## A prop in the hand casts a real shadow onto the driver, the kart and the road, which seats it in the scene.
## Only its solid parts do: flares stay out, and the ghost's blended, see-through finish keeps it out of the
## shadow pass on its own.
## Props elsewhere (orbits, trails, thrown) keep their own contact shadows or none.
static func _cast_shadow(model: Node3D) -> void:
	for child in model.get_children():
		var part := child as MeshInstance3D
		if part != null and part.name != &"Spark" and part.name != &"Halo":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _add_pickup_gleam(prop: Node3D) -> void:
	_gleam = Node3D.new()
	prop.add_child(_gleam)
	for i in 5:
		var spark := MeshInstance3D.new()
		spark.mesh = _spark_mesh()
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.rotation.z = (float(i) + 0.25) * TAU / 5.0
		_gleam.add_child(spark)


static func _spark_mesh() -> BoxMesh:
	if _gleam_mesh == null:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#fff0ba")
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_gleam_mesh = BoxMesh.new()
		_gleam_mesh.size = Vector3(0.26, 0.06, 0.06)
		_gleam_mesh.material = material
	return _gleam_mesh


## Keeps a Pit Kit's ring of minis in step with its charges. first is the KIT_ITEMS index of the leading mini, or
## KIT_ITEMS.size() for no ring. While the kit stays held (spent), a use pops the leading mini and the rest close
## up behind it. Anything else (a new kit, hiding, losing it) builds or clears the ring at once.
func _set_ring(first: int, spent: bool) -> void:
	var total := ItemCatalog.KIT_ITEMS.size()
	first = clampi(first, 0, total)
	if first == _ring_first:
		if is_instance_valid(_ring):
			_pose_ring(0.0)
		return
	if spent and first > _ring_first and is_instance_valid(_ring):
		var popped := mini(first - _ring_first, _ring.get_child_count())
		for i in popped:
			_pop_ring_piece(_ring.get_child(0) as Node3D)
		# The minis behind keep their places and spread out to close the gap.
		_ring_angle -= _ring_spacing * popped
		_ring_spacing_from = _ring_spacing
		_ring_time = 0.0
		_ring_first = first
		if _ring.get_child_count() == 0:
			_free_ring()
		return
	_free_ring()
	_ring_first = first
	if first >= total or not is_instance_valid(_orbit_anchor):
		_ring_first = total
		return
	_ring = Node3D.new()
	_ring.name = "KitRing"
	# Like the prop in hand, each mini faces back towards the chase camera.
	_ring.rotation.y = PI
	add_child(_ring)
	for i in range(first, total):
		ItemModel.mount(_ring, ItemCatalog.get_role(ItemCatalog.kit_item(i)), Vector3.ZERO, RING_SIZE)
	_ring_age = 0.0
	_ring_time = 0.0
	_ring_spacing = TAU / (total - first)
	_ring_spacing_from = _ring_spacing
	set_process(true)
	_pose_ring(0.0)


func _free_ring() -> void:
	if is_instance_valid(_ring):
		remove_child(_ring)
		_ring.queue_free()
	_ring = null


## Circles the minis around the kart in a gentle wave, each popping up in turn as the ring appears.
func _pose_ring(delta: float) -> void:
	if not is_instance_valid(_orbit_anchor):
		_free_ring()
		_ring_first = ItemCatalog.KIT_ITEMS.size()
		return
	_ring_age += delta
	_ring_time += delta
	_ring_angle = fposmod(_ring_angle + delta * RING_RATE, TAU)
	var count := _ring.get_child_count()
	if count == 0:
		return
	_ring_spacing = lerpf(_ring_spacing_from, TAU / count, smoothstep(0.0, 0.3, _ring_time))
	for j in count:
		var piece := _ring.get_child(j) as Node3D
		var angle := _ring_angle - _ring_spacing * j
		var height := RING_HEIGHT + sin(_ring_age * 5.0 - j * 0.8) * 0.05
		piece.global_position = _orbit_anchor.to_global(Vector3(cos(angle) * RING_RADIUS.x, height,
			sin(angle) * RING_RADIUS.y))
		piece.rotation.y = sin(_ring_age * 3.0 + j * 1.3) * 0.35
		piece.scale = Vector3.ONE * RING_SIZE * maxf(_pop((_ring_age - j * 0.03) / 0.25), 0.001)


## A mini leaving the ring swells and bursts in a ring of sparks over RING_POP seconds, riding along with the kart
## where it left the ring. The burst hangs off the carry socket, so it outlives a ring that empties or clears.
func _pop_ring_piece(piece: Node3D) -> void:
	var holder := get_parent() as Node3D
	var anchor := _orbit_anchor
	if holder == null or not is_instance_valid(anchor) or not is_inside_tree():
		_ring.remove_child(piece)
		piece.queue_free()
		return
	var pop := Node3D.new()
	pop.name = "KitPop"
	pop.top_level = true
	holder.add_child(pop)
	var spot := anchor.to_local(piece.global_position)
	var facing := anchor.global_basis.inverse() * _ring.global_basis
	pop.global_transform = Transform3D(anchor.global_basis * facing, piece.global_position)
	piece.reparent(pop)
	var size := piece.scale
	for i in 6:
		var spark := MeshInstance3D.new()
		spark.mesh = _spark_mesh()
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.rotation.z = (float(i) + 0.5) * TAU / 6.0
		pop.add_child(spark)
	var step := func(u: float) -> void:
		if is_instance_valid(anchor):
			pop.global_transform = Transform3D(anchor.global_basis * facing, anchor.to_global(spot))
		var swell := lerpf(1.0, 1.5, smoothstep(0.0, 0.35, u)) * (1.0 - smoothstep(0.35, 1.0, u))
		piece.scale = size * maxf(swell, 0.001)
		var reach := lerpf(0.15, 0.75, ease(u, 0.4))
		var glow := maxf(sin(PI * u), 0.01)
		for child in pop.get_children():
			var spark := child as MeshInstance3D
			if spark != null:
				spark.position = Vector3(cos(spark.rotation.z), sin(spark.rotation.z), 0.0) * reach
				spark.scale = Vector3.ONE * glow
	var tween := pop.create_tween()
	tween.tween_method(step, 0.0, 1.0, RING_POP)
	tween.tween_callback(pop.queue_free)


## Keeps the Track Hound's head on the front bumper in step with the kart's plant_time, so a LAN guest's matches
## the host's from the snapshot alone. The head springs up when the time starts, bites on the item rules' beat,
## and sinks back as the time runs out, or within 0.15 s when it is cut short (time_left 0: the race ends or the
## kart resets).
func plant(time_left: float) -> void:
	if time_left <= 0.0:
		if is_instance_valid(_plant) and _plant_end < 0.0:
			_plant_end = 0.0
		return
	var age := PLANT_TIME - time_left
	_plant_target = age
	if not is_instance_valid(_plant):
		if not is_instance_valid(_orbit_anchor):
			return
		_plant = Node3D.new()
		_plant.name = "BumperPlant"
		_orbit_anchor.add_child(_plant)
		# The Track Hound pivots on the base of its neck.
		var mesh := ItemModel.prop_mesh(ItemModel.PROPS[ItemCatalog.Role.BITE])
		var base := mesh.get_aabb().position.y if mesh != null else 0.0
		ItemModel.mount(_plant, ItemCatalog.Role.BITE, Vector3(0.0, -base * PLANT_SIZE, 0.0), PLANT_SIZE)
		_plant_age = age
		set_process(true)
	elif absf(age - _plant_age) > 0.3:
		# A second Track Hound restarts the head.
		_plant_age = age
	_plant_end = -1.0
	_animate_plant(0.0)


func _animate_plant(delta: float) -> void:
	if not is_instance_valid(_plant):
		return
	_plant_age = clampf(_plant_age + delta, _plant_target - 0.12, _plant_target + PLANT_LEAD)
	var age := _plant_age
	# It springs up with an overshoot, and shrinks back down over its last 0.2 s.
	var size := _pop(age / 0.25) * (1.0 - smoothstep(PLANT_TIME - 0.2, PLANT_TIME, age))
	if _plant_end >= 0.0:
		_plant_end += delta
		size *= 1.0 - smoothstep(0.0, 0.15, _plant_end)
		if _plant_end >= 0.15:
			_plant.queue_free()
			_plant = null
			return
	# The head draws back through the wind-up, shoots forward from there within BITE_LUNGE s of the beat, and
	# eases back by BITE_BACK s. Between bites it sways and looks about.
	var bite := fposmod(age, BITE_EVERY)
	var reach := 0.0
	if bite < BITE_LUNGE:
		reach = lerpf(-BITE_DRAW, 1.0, sin(bite / BITE_LUNGE * PI * 0.5))
	elif bite < BITE_BACK:
		reach = 1.0 - smoothstep(BITE_LUNGE, BITE_BACK, bite)
	elif bite > BITE_EVERY - BITE_WIND_UP:
		reach = -BITE_DRAW * smoothstep(BITE_EVERY - BITE_WIND_UP, BITE_EVERY, bite)
	var lunge := maxf(reach, 0.0)
	var sway := 1.0 - lunge
	# The neck shoots forward and tips on its base, carrying the head forward and a little down.
	_plant.position = PLANT_SEAT + Vector3(0.0, sin(age * 9.0) * 0.012, reach * BITE_SHOVE)
	_plant.rotation = Vector3(reach * BITE_TIP, sin(age * 2.3 + 0.5) * 0.5 * sway, sin(age * 3.1) * 0.12 * sway)
	_plant.scale = Vector3(1.0, 1.0 - lunge * 0.06, 1.0 + lunge * 0.12) * maxf(size, 0.001)
	# The jaw hangs open through the wind-up and slams shut as the head reaches the end of its lunge (bite_open
	# slams over its first 0.06 s, so its beat starts that long before BITE_LUNGE).
	ItemModel.set_bite(_plant.get_child(0) as Node3D, ItemModel.bite_open(bite - BITE_LUNGE + 0.06, BITE_EVERY))


## Rises from 0 to 1 as t does, overshooting by about a sixth halfway.
static func _pop(t: float) -> float:
	var e := clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - e) * (1.0 - e) * cos(e * TAU * 0.75)


func _launch_ghost(stolen: String) -> void:
	if not is_instance_valid(_orbit_anchor):
		return
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = Node3D.new()
	_ghost.name = "StealGhost"
	# It flies free of the kart, which leaves it solid while the kart turns see-through.
	_ghost.top_level = true
	_orbit_anchor.add_child(_ghost)
	_ghost.global_position = global_position
	ItemModel.mount(_ghost, ItemCatalog.Role.STEAL, Vector3.ZERO, GHOST_SIZE)
	_ghost_trail = _wisps(false)
	_ghost.add_child(_ghost_trail)
	_stolen = stolen
	_steal_frame = Engine.get_physics_frames()
	_steal_age = 0.0
	_victim = null
	_victim_found = false
	_victim_search = 6
	_burst_done = false
	set_process(true)


## The body of the rival who lost the stolen item on the steal's physics frame, nearest first. The item rules
## take it from them in the same step that hands it over, so both edges reach carry() together.
func _find_victim() -> Node3D:
	var found: Node3D
	var nearest := INF
	for carrier in _carriers:
		if carrier == self or not is_instance_valid(carrier):
			continue
		if carrier._lost_item != _stolen or absi(carrier._lost_frame - _steal_frame) > 2:
			continue
		var body: Node3D = carrier._orbit_anchor
		if not is_instance_valid(body):
			continue
		var distance := body.global_position.distance_squared_to(global_position)
		if distance < nearest:
			found = body
			nearest = distance
	return found


## The ghost arcs out of the hand to hover over the robbed rival, bursts into wisps as it takes the item, and
## arcs back to tuck into the hand as the reel lands. With no rival robbed it flies out ahead and back.
func _animate_ghost(delta: float) -> void:
	if _steal_age < 0.0:
		return
	if not is_instance_valid(_ghost) or not is_instance_valid(_orbit_anchor):
		_end_ghost()
		return
	_steal_age += delta
	if _victim_search > 0:
		_victim = _find_victim()
		_victim_found = _victim != null
		_victim_search = 0 if _victim_found else _victim_search - 1
	if is_instance_valid(_victim):
		_victim_at = _victim.global_position + Vector3.UP * 2.0
	elif not _victim_found:
		_victim_at = _orbit_anchor.to_global(Vector3(0.0, 2.4, 8.0))
	var t := _steal_age
	var hand := global_position
	var start := hand + Vector3.UP * 0.25
	var back := GHOST_OUT + GHOST_HOVER
	var tuck := back + GHOST_BACK
	var at := start
	var size := 1.0
	if t < GHOST_OUT:
		at = _arc(start, _victim_at, smoothstep(0.0, 1.0, t / GHOST_OUT))
		size = _pop(t / 0.2)
	elif t < back:
		if not _burst_done:
			_burst_done = true
			_burst_wisps(_victim_at)
		var hover := t - GHOST_OUT
		at = _victim_at + Vector3(sin(hover * 17.0) * 0.12, sin(hover * 11.0) * 0.08, 0.0)
	elif t < tuck:
		at = _arc(_victim_at, start, smoothstep(0.0, 1.0, (t - back) / GHOST_BACK))
	elif t < REVEAL_TIME:
		var k := (t - tuck) / GHOST_TUCK
		at = start.lerp(hand, k)
		size = 1.0 - k
	else:
		_end_ghost()
		return
	# It faces the way it is going, rocking as it flies.
	var travel := (_victim_at - start) if t < back else (start - _victim_at)
	var heading := atan2(travel.x, travel.z)
	_ghost.global_transform = Transform3D(Basis.from_euler(Vector3(0.0, heading, sin(t * 9.0) * 0.18))
		.scaled(Vector3.ONE * maxf(size, 0.001)), at)
	if is_instance_valid(_ghost_trail):
		# The trail stops a puff's life before the ghost goes, so no puff vanishes with it.
		_ghost_trail.emitting = t < REVEAL_TIME - _ghost_trail.lifetime


func _end_ghost() -> void:
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_ghost_trail = null
	_victim = null
	_steal_age = -1.0


## A curve from `from` to `to` that rises over the middle, higher for longer flights.
static func _arc(from: Vector3, to: Vector3, u: float) -> Vector3:
	var top := (from + to) * 0.5 + Vector3.UP * minf(1.0 + from.distance_to(to) * 0.1, 5.0)
	return from.lerp(top, u).lerp(top.lerp(to, u), u)


## A puff of wisps where the ghost takes the item. It rides with the robbed rival.
func _burst_wisps(at: Vector3) -> void:
	var burst := _wisps(true)
	if is_instance_valid(_victim):
		_victim.add_child(burst)
	else:
		burst.top_level = true
		_orbit_anchor.add_child(burst)
	burst.global_position = at
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


## Pale ghost wisps: a one-shot burst, or a trail left in the air behind the flying ghost.
static func _wisps(burst: bool) -> CPUParticles3D:
	var wisps := CPUParticles3D.new()
	wisps.name = "Wisps"
	wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	wisps.direction = Vector3.UP
	if burst:
		wisps.one_shot = true
		wisps.explosiveness = 0.85
		wisps.amount = 10
		wisps.lifetime = 0.6
		wisps.local_coords = true
		wisps.emission_sphere_radius = 0.5
		wisps.spread = 75.0
		wisps.initial_velocity_min = 0.9
		wisps.initial_velocity_max = 1.8
	else:
		wisps.amount = 12
		wisps.lifetime = 0.4
		wisps.local_coords = false
		wisps.emission_sphere_radius = 0.2
		wisps.spread = 180.0
		wisps.initial_velocity_min = 0.1
		wisps.initial_velocity_max = 0.4
	wisps.gravity = Vector3(0.0, 0.7, 0.0)
	wisps.angle_min = -180.0
	wisps.angle_max = 180.0
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.35))
	growth.add_point(Vector2(1.0, 1.0))
	wisps.scale_amount_curve = growth
	# The wisps take their colour from the material, so the ramp only fades them in and out.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.35),
		Color(1, 1, 1, 0.0)])
	wisps.color_ramp = fade
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A trail is left in the air along the whole flight, so its bounds are wide.
	wisps.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0) if burst else AABB(Vector3.ONE * -40.0,
		Vector3.ONE * 80.0)
	if _wisp_quad == null:
		_wisp_quad = QuadMesh.new()
		_wisp_quad.size = Vector2.ONE * 0.7
		var material := ShaderMaterial.new()
		material.shader = WISP_SHADER
		material.set_shader_parameter(&"shade", Color("#ece6ff"))
		_wisp_quad.material = material
	wisps.mesh = _wisp_quad
	return wisps


## Puffs chalk dust out of the hand and sends a cloud of it streaking off ahead of `frame`, the kart. The cloud
## follows the kart's place and heading but not its body, so a hit's tumble doesn't fling it about, and being top
## level keeps the kart's see-through fades off it.
func launch_chalk(frame: Node3D) -> void:
	_end_chalk()
	if not is_instance_valid(frame) or not is_inside_tree():
		return
	_chalk_frame = frame
	_chalk = Node3D.new()
	_chalk.name = "ChalkCloud"
	_chalk.top_level = true
	frame.add_child(_chalk)
	var place := _chalk_place()
	_chalk.global_transform = place
	_chalk_from = place.affine_inverse() * global_position
	_chalk_to = Vector3(0.0, _chalk_from.y + CHALK_RISE, CHALK_REACH)
	var puff := _chalk_dust(8, 0.5, 0.65, 0.6)
	puff.name = "HandPuff"
	puff.position = _chalk_from
	puff.emission_sphere_radius = 0.15
	puff.direction = Vector3(0.0, 0.6, 1.0)
	puff.spread = 60.0
	puff.initial_velocity_min = 0.8
	puff.initial_velocity_max = 1.8
	_chalk.add_child(puff)
	_chalk_cloud = Node3D.new()
	_chalk_cloud.name = "Cloud"
	_chalk_cloud.position = _chalk_from
	_chalk.add_child(_chalk_cloud)
	# The cloud billows out as it slows.
	var dust := _chalk_dust(7, CHALK_FLIGHT + CHALK_FADE, 1.6, 0.85)
	dust.name = "Dust"
	dust.emission_sphere_radius = 0.4
	dust.spread = 180.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.0
	dust.damping_min = 0.5
	dust.damping_max = 1.0
	_chalk_cloud.add_child(dust)
	# A short streak of dust falls back off the cloud while it flies.
	_chalk_streak = _chalk_dust(12, 0.25, 0.75, 0.5)
	_chalk_streak.name = "Streak"
	_chalk_streak.one_shot = false
	_chalk_streak.explosiveness = 0.0
	_chalk_streak.emission_sphere_radius = 0.3
	_chalk_streak.direction = Vector3.BACK
	_chalk_streak.spread = 12.0
	_chalk_streak.initial_velocity_min = 7.0
	_chalk_streak.initial_velocity_max = 11.0
	_chalk_cloud.add_child(_chalk_streak)
	_chalk_age = 0.0
	set_process(true)


func _animate_chalk(delta: float) -> void:
	if _chalk_age < 0.0:
		return
	if not is_instance_valid(_chalk) or not is_instance_valid(_chalk_frame):
		_end_chalk()
		return
	_chalk_age += delta
	if _chalk_age >= CHALK_FLIGHT + CHALK_FADE:
		_end_chalk()
		return
	_chalk.global_transform = _chalk_place()
	_chalk_cloud.position = _chalk_from.lerp(_chalk_to, _chalk_glide(_chalk_age))
	# The streak stops a puff's life before the cloud arrives, so none trails a cloud that has stopped.
	_chalk_streak.emitting = _chalk_age < CHALK_FLIGHT - _chalk_streak.lifetime


func _end_chalk() -> void:
	if is_instance_valid(_chalk):
		_chalk.queue_free()
	_chalk = null
	_chalk_frame = null
	_chalk_cloud = null
	_chalk_streak = null
	_chalk_age = -1.0


## The kart's place on the road, turned to its heading, without its body's lean, tumble or scale.
func _chalk_place() -> Transform3D:
	var frame := _chalk_frame.global_transform
	return Transform3D(Basis(Vector3.UP, atan2(frame.basis.z.x, frame.basis.z.z)), frame.origin)


## How far along its flight the cloud is `age` seconds in: 0 at the hand, 1 at CHALK_FLIGHT, and drifting on a
## little as it fades.
static func _chalk_glide(age: float) -> float:
	return (1.0 - exp(-age / CHALK_EASE)) / (1.0 - exp(-CHALK_FLIGHT / CHALK_EASE))


## A one-shot burst of cream chalk dust, `size` metres across when grown and at most `alpha` opaque, that rides
## with its parent.
static func _chalk_dust(amount: int, lifetime: float, size: float, alpha: float) -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.amount = amount
	dust.lifetime = lifetime
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.local_coords = true
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.gravity = Vector3(0.0, 0.4, 0.0)
	dust.angle_min = -180.0
	dust.angle_max = 180.0
	dust.scale_amount_min = size * 0.8
	dust.scale_amount_max = size * 1.2
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.35))
	growth.add_point(Vector2(1.0, 1.0))
	dust.scale_amount_curve = growth
	# The dust takes its cream from the material, so the ramp only fades it in and out.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.55, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, alpha), Color(1, 1, 1, alpha),
		Color(1, 1, 1, 0.0)])
	dust.color_ramp = fade
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.custom_aabb = AABB(Vector3.ONE * -4.0, Vector3.ONE * 8.0)
	if _chalk_quad == null:
		_chalk_quad = QuadMesh.new()
		var material := ShaderMaterial.new()
		material.shader = WISP_SHADER
		material.set_shader_parameter(&"shade", CHALK_SHADE)
		_chalk_quad.material = material
	dust.mesh = _chalk_quad
	dust.emitting = true
	return dust


## Turns the user see-through for a steal's guard: every mesh under `rigs`, but not under `skip` or the effects
## that fly free of the kart. presentation.gd fades karts near a camera through the same transparency and keeps
## what it found there, so the guard is laid on just before each frame draws and lifted again before the next
## frame's scripts run.
func haunt(rigs: Array, skip: Array) -> void:
	_end_haunt()
	for rig in rigs:
		if is_instance_valid(rig):
			_collect_haunt(rig, skip)
	if _haunt_parts.is_empty() or not is_inside_tree():
		_haunt_parts.clear()
		return
	_haunt_own.resize(_haunt_parts.size())
	_haunt_age = 0.0
	RenderingServer.frame_pre_draw.connect(_haunt_draw)
	get_tree().process_frame.connect(_haunt_lift)
	set_process(true)


func _collect_haunt(node: Node, skip: Array) -> void:
	for child in node.get_children():
		if child in skip or child == _plant:
			continue
		if child is Node3D and (child as Node3D).top_level:
			continue
		if child is GeometryInstance3D:
			_haunt_parts.append(child)
		_collect_haunt(child, skip)


func _end_haunt() -> void:
	_haunt_lift()
	if RenderingServer.frame_pre_draw.is_connected(_haunt_draw):
		RenderingServer.frame_pre_draw.disconnect(_haunt_draw)
	if is_inside_tree() and get_tree().process_frame.is_connected(_haunt_lift):
		get_tree().process_frame.disconnect(_haunt_lift)
	_haunt_parts.clear()
	_haunt_own.clear()
	_haunt_age = -1.0


func _haunt_draw() -> void:
	# It fades in over 0.12 s and back out over the guard's last 0.25 s.
	var fade := HAUNT_FADE * minf(_haunt_age / 0.12, 1.0) * clampf((HAUNT_TIME - _haunt_age) / 0.25, 0.0, 1.0)
	for i in _haunt_parts.size():
		var part = _haunt_parts[i]
		if is_instance_valid(part):
			_haunt_own[i] = part.transparency
			part.transparency = maxf(part.transparency, fade)
	_haunt_applied = true


func _haunt_lift() -> void:
	if not _haunt_applied:
		return
	_haunt_applied = false
	for i in _haunt_parts.size():
		var part = _haunt_parts[i]
		if is_instance_valid(part):
			part.transparency = _haunt_own[i]
