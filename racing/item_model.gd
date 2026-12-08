extends RefCounted
## Original item props shared by the driver's hand and the item field.
## art/items/source/author_items.py authors every prop as one vertex-coloured mesh;
## its colour is in vertex RGB and its finish in vertex alpha (see item_finish.gdshader).

const ItemFinish := preload("res://racing/item_finish.gd")
const Role = preload("res://racing/item_catalog.gd").Role
const GHOST_SHADER := preload("res://racing/item_ghost.gdshader")
const SPARK_SHADER := preload("res://racing/item_spark.gdshader")
const SHADOW_SHADER := preload("res://racing/item_shadow.gdshader")
const GLINT_SHADER := preload("res://racing/item_glint.gdshader")
## True swaps the fourteen props that echo kart-racer silhouettes, and the Pit Kit's ring, for their campus
## alternates (art/items/README.md, "Campus alternates"). Both sets ship, so this one line picks what a race mounts.
const CAMPUS_ALTERNATES := false
## Each item role's prop in the kart-racer set.
const KART_PROPS := {
	Role.BOOST: &"mushroom",
	Role.BOOST_RELAY: &"mushroom_golden",
	Role.SLIPSTREAM: &"slipstream",
	Role.GRIP: &"grip",
	Role.TRAP: &"banana",
	Role.RICOCHET: &"shell_green",
	Role.SEEKER: &"shell_red",
	Role.LEADER_SEEKER: &"shell_blue",
	Role.BLAST: &"bob_omb",
	Role.AUTOPILOT: &"bullet_bill",
	Role.OBSCURE: &"chalk_canister",
	Role.GLOBAL_SLOW: &"lightning",
	Role.IMMUNITY: &"star",
	Role.RAPID_FIRE: &"fire_flower",
	Role.RETURN_THROW: &"boomerang",
	Role.BITE: &"hound",
	Role.SWEEP: &"super_horn",
	Role.KIT: &"crazy_eight",
	Role.TOKEN: &"coin",
	Role.STEAL: &"pennant",
	Role.HOP: &"feather",
}
## The same roles with the campus alternates. The seven props that were already campus originals stay.
const CAMPUS_PROPS := {
	Role.BOOST: &"turbo",
	Role.BOOST_RELAY: &"turbo_gold",
	Role.SLIPSTREAM: &"slipstream",
	Role.GRIP: &"grip",
	Role.TRAP: &"cone",
	Role.RICOCHET: &"puck",
	Role.SEEKER: &"glider",
	Role.LEADER_SEEKER: &"lantern",
	Role.BLAST: &"alarm_charge",
	Role.AUTOPILOT: &"pace_car",
	Role.OBSCURE: &"chalk_canister",
	Role.GLOBAL_SLOW: &"lightning",
	Role.IMMUNITY: &"safety_flag",
	Role.RAPID_FIRE: &"spirit_torch",
	Role.RETURN_THROW: &"flying_disc",
	Role.BITE: &"hound",
	Role.SWEEP: &"hand_bell",
	Role.KIT: &"pit_toolbox",
	Role.TOKEN: &"coin",
	Role.STEAL: &"pennant",
	Role.HOP: &"vault_spring",
}
## The prop each item role mounts.
const PROPS: Dictionary = CAMPUS_PROPS if CAMPUS_ALTERNATES else KART_PROPS
## The eight items a Pit Kit hands out, circling its emblem in the same order, as kart-racer props and as campus
## alternates. KIT_RING is the ring a race mounts.
const KART_KIT_RING: Array[StringName] = [&"banana", &"shell_green", &"mushroom", &"shell_red", &"coin",
	&"bob_omb", &"chalk_canister", &"star"]
const CAMPUS_KIT_RING: Array[StringName] = [&"cone", &"puck", &"turbo", &"glider", &"coin", &"alarm_charge",
	&"chalk_canister", &"safety_flag"]
const KIT_RING: Array[StringName] = CAMPUS_KIT_RING if CAMPUS_ALTERNATES else KART_KIT_RING
const FUSE_TIP := Vector3(0.10, 0.525, -0.02)
## The Track Hound's lower jaw swings about this hinge in the head's space (author_items.py HOUND_HINGE). It
## drops JAW_OPEN radians at its widest.
const JAW_HINGE := Vector3(0.0, -0.06, 0.16)
const JAW_OPEN := 0.6
const JAW_PATH := ^"Hound/HoundJaw"
## A jaw nobody drives with set_bite snaps on its own at the Track Hound's beat (held_item.gd BITE_EVERY).
const JAW_BEAT := 0.85
## Small props that must read at a glance from the chase camera carry a stronger rim and glow from inside.
const BRIGHT_PROPS: Array[StringName] = [&"star", &"fire_flower", &"chalk_canister", &"spirit_torch",
	&"safety_flag"]
## Gold props catch the light: the centre and radius of the ball their glints twinkle in.
const GOLD_GLINTS := {
	&"mushroom_golden": [Vector3(0.0, 0.12, 0.0), 0.34],
	&"coin": [Vector3.ZERO, 0.26],
	&"turbo_gold": [Vector3(0.0, 0.05, 0.0), 0.30],
}
## About six pale gold glints a second, each open for a quarter of a second and GLINT_SIZE across (prop-scaled),
## so one draws about 13-17 px wide on a held prop from the chase camera at 720p: big enough to read on a gold
## prop, and under the 24 px where a glint starts to look like a lens flare.
const GLINT_RATE := 6.0
const GLINT_TIME := 0.25
const GLINT_SIZE := 0.25
const GLINT_TINT := Color("#ffe7a0")
## Props draw on their own render layer, so the contact shadows under thrown items skip them.
const PROP_LAYER := 1 << 10
## The height of the box a contact shadow projects through. It sits mostly below the item's resting point.
const SHADOW_DEPTH := 0.5
static var _meshes: Dictionary[StringName, Mesh] = {}
static var _materials: Dictionary[StringName, Material] = {}
static var _quad: QuadMesh
static var _glint_quad: QuadMesh
static var _shadow_plane: PlaneMesh
static var _shadow_fade: GradientTexture2D


static func mount(parent: Node3D, role: int, at: Vector3 = Vector3.ZERO, size := 1.0, projectile := false) -> Node3D:
	var model := Node3D.new()
	model.name = "ItemModel"
	model.position = at
	model.scale = Vector3.ONE * size
	parent.add_child(model)
	if role == Role.RAPID_FIRE and projectile:
		_prop(model, &"fireball")
		_flare(model, &"halo", Vector3(0, 0, 0.07), 1.0)
		return model
	if not PROPS.has(role):
		return model
	var prop := _prop(model, PROPS[role], &"ghost" if role == Role.STEAL else &"props")
	if GOLD_GLINTS.has(PROPS[role]):
		_glints(model, PROPS[role])
	match role:
		Role.RETURN_THROW:
			# A thrown disc lies flat; a held one stands up to show its face, apex high.
			if not projectile:
				prop.rotation.x = deg_to_rad(-80.0)
		Role.LEADER_SEEKER:
			for side: float in [-1.0, 1.0]:
				var wing := _prop(model, &"shell_blue_wing", &"wings")
				wing.name = &"WingLeft" if side < 0.0 else &"WingRight"
				wing.position = Vector3(side * 0.40, 0.02, -0.06)
				wing.rotation.y = side * 0.45
				wing.scale = Vector3(side, 1.0, 1.0) * 0.85
		Role.BLAST:
			_flare(model, &"fuse", FUSE_TIP, 0.24)
		Role.BITE:
			var jaw := _prop(prop, &"hound_jaw")
			jaw.position = JAW_HINGE
			jaw.rotation.x = bite_open(0.0) * JAW_OPEN
			_idle_jaw(jaw)
		Role.KIT:
			for i in KIT_RING.size():
				var angle := TAU * i / KIT_RING.size()
				var mini := _prop(model, KIT_RING[i])
				mini.position = Vector3(cos(angle) * 0.36, sin(angle) * 0.36, 0.0)
				mini.scale = Vector3.ONE * 0.24
	return model


## Opens a Track Hound's jaw (a model mount() built for Role.BITE): 0 is shut and 1 is wide open. From the
## first call on, the jaw follows only this and stops snapping on its own beat.
static func set_bite(model: Node3D, open: float) -> void:
	var jaw := model.get_node_or_null(JAW_PATH) as Node3D
	if jaw == null:
		return
	if not jaw.has_meta(&"driven"):
		jaw.set_meta(&"driven", true)
		var idle := jaw.get_meta(&"idle", null) as Tween
		if idle != null:
			idle.kill()
	jaw.rotation.x = clampf(open, 0.0, 1.0) * JAW_OPEN


## How open a Track Hound's jaw is at phase seconds into a bite of beat seconds. It slams shut as the head lunges
## (0 to 0.06 s), bounces once, rests a little open, and hangs wide open through the last 0.2 s of wind-up.
static func bite_open(phase: float, beat := JAW_BEAT) -> float:
	var t := fposmod(phase, beat)
	if t < 0.06:
		return 1.0 - sin(t / 0.06 * PI * 0.5)
	if t < 0.2:
		return 0.12 * sin((t - 0.06) / 0.14 * PI)
	return lerpf(0.25 * smoothstep(0.2, 0.4, t), 1.0, smoothstep(beat - 0.2, beat, t))


## Snaps a jaw on JAW_BEAT until set_bite drives it. The loop runs on the jaw's own tween, so it pauses with the
## game and ends with the prop.
static func _idle_jaw(jaw: Node3D) -> void:
	if not jaw.is_inside_tree():
		jaw.tree_entered.connect(_idle_jaw.bind(jaw), CONNECT_ONE_SHOT)
		return
	if jaw.has_meta(&"driven") or jaw.has_meta(&"idle"):
		return
	var swing := func(phase: float) -> void: jaw.rotation.x = bite_open(phase) * JAW_OPEN
	var idle := jaw.create_tween().set_loops()
	idle.tween_method(swing, 0.0, JAW_BEAT, JAW_BEAT)
	jaw.set_meta(&"idle", idle)


## A soft round contact shadow on the road, twice the radius across, for items that sit on or above it.
static func mount_shadow(parent: Node3D, radius: float, at := Vector3(0.0, 0.03, 0.0)) -> MeshInstance3D:
	if _shadow_plane == null:
		_shadow_plane = PlaneMesh.new()
		_shadow_plane.size = Vector2(2.0, 2.0)
	var shadow := MeshInstance3D.new()
	shadow.name = &"Shadow"
	shadow.mesh = _shadow_plane
	shadow.position = at
	shadow.scale = Vector3.ONE * radius
	shadow.material_override = _material(&"shadow")
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Glass and glows above the shadow draw after it.
	shadow.sorting_offset = -1.0
	parent.add_child(shadow)
	return shadow


## The contact shadow of a thrown item, twice the radius across, centred on the item's resting point.
## Its solid core reaches 62% of the radius, so size it to put the core's edge at the prop's base.
## It is a decal, so it lies on banked and sloping pavement wherever the item is, and darkens the road
## rather than the props. Renderers without decals get the flat blob instead.
static func mount_ground_shadow(parent: Node3D, radius: float, darkness: float) -> VisualInstance3D:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return mount_shadow(parent, radius * 0.85, Vector3(0.0, 0.06, 0.0))
	if _shadow_fade == null:
		var falloff := Gradient.new()
		falloff.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		falloff.offsets = PackedFloat32Array([0.0, 0.62, 0.84, 1.0])
		var ink := Color(0.03, 0.035, 0.05)
		falloff.colors = PackedColorArray([ink, ink, Color(ink, 0.4), Color(ink, 0.0)])
		_shadow_fade = GradientTexture2D.new()
		_shadow_fade.gradient = falloff
		_shadow_fade.fill = GradientTexture2D.FILL_RADIAL
		_shadow_fade.fill_from = Vector2(0.5, 0.5)
		_shadow_fade.fill_to = Vector2(1.0, 0.5)
		_shadow_fade.width = 64
		_shadow_fade.height = 64
	var shadow := Decal.new()
	shadow.name = &"Shadow"
	shadow.texture_albedo = _shadow_fade
	shadow.modulate = Color(1.0, 1.0, 1.0, darkness)
	# The road can sit a little above or below the item's point on a bank or slope.
	shadow.position.y = -0.1
	shadow.size = Vector3(radius * 2.0, SHADOW_DEPTH, radius * 2.0)
	shadow.normal_fade = 0.5
	shadow.cull_mask = 0xFFFFF & ~PROP_LAYER
	shadow.distance_fade_enabled = true
	shadow.distance_fade_begin = 45.0
	shadow.distance_fade_length = 15.0
	parent.add_child(shadow)
	return shadow


static func prop_mesh(slug: StringName) -> Mesh:
	if not _meshes.has(slug):
		var scene := load("res://art/items/%s.glb" % slug) as PackedScene
		var found: Mesh
		if scene != null:
			var root := scene.instantiate()
			var parts := root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D:
				parts.push_front(root)
			if not parts.is_empty():
				found = (parts[0] as MeshInstance3D).mesh
			root.free()
		_meshes[slug] = found
	return _meshes[slug]


static func _prop(model: Node3D, slug: StringName, finish: StringName = &"props") -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = String(slug).to_pascal_case()
	part.mesh = prop_mesh(slug)
	part.material_override = _material(&"bright" if finish == &"props" and slug in BRIGHT_PROPS else finish)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.layers = PROP_LAYER
	model.add_child(part)
	return part


static func _flare(model: Node3D, finish: StringName, at: Vector3, width: float) -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
	var flare := MeshInstance3D.new()
	flare.name = &"Spark" if finish == &"fuse" else &"Halo"
	flare.mesh = _quad
	flare.position = at
	flare.scale = Vector3.ONE * width
	flare.material_override = _material(finish)
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flare.extra_cull_margin = width
	flare.layers = PROP_LAYER
	model.add_child(flare)
	return flare


## Pale gold four-point glints that twinkle over a gold prop and ride along with it, so none is left behind on the
## road. Each particle lives two glints' length and shines in the first (see item_glint.gdshader), so the emitter
## keeps both the rate and the length.
static func _glints(model: Node3D, slug: StringName) -> CPUParticles3D:
	if _glint_quad == null:
		_glint_quad = QuadMesh.new()
		_glint_quad.size = Vector2.ONE * GLINT_SIZE
	var glints := CPUParticles3D.new()
	glints.name = &"Glints"
	glints.mesh = _glint_quad
	glints.material_override = _material(&"glint")
	glints.amount = roundi(GLINT_RATE * GLINT_TIME * 2.0)
	glints.lifetime = GLINT_TIME * 2.0
	# Glints come at uneven moments rather than on a beat.
	glints.randomness = 0.6
	glints.local_coords = true
	# Particle colours reach the shader as they are, so the tint is given in linear light.
	glints.color = GLINT_TINT.srgb_to_linear()
	glints.position = GOLD_GLINTS[slug][0]
	glints.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	glints.emission_sphere_radius = GOLD_GLINTS[slug][1]
	glints.gravity = Vector3.ZERO
	glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader draws each glint a little nearer the camera than the particle.
	glints.extra_cull_margin = GLINT_SIZE
	glints.layers = PROP_LAYER
	model.add_child(glints)
	return glints


static func _material(finish: StringName) -> Material:
	if _materials.has(finish):
		return _materials[finish]
	var material: ShaderMaterial
	match finish:
		&"wings":
			material = ItemFinish.make_props()
			material.set_shader_parameter(&"flap_rate", 6.0)
			material.set_shader_parameter(&"flap_angle", 0.32)
		&"bright":
			material = ItemFinish.make_props(0.6, 0.4)
		&"ghost":
			material = ShaderMaterial.new()
			material.shader = GHOST_SHADER
		&"glint":
			material = ShaderMaterial.new()
			material.shader = GLINT_SHADER
		&"fuse":
			material = ShaderMaterial.new()
			material.shader = SPARK_SHADER
		&"shadow":
			material = ShaderMaterial.new()
			material.shader = SHADOW_SHADER
		&"halo":
			material = ShaderMaterial.new()
			material.shader = SPARK_SHADER
			material.set_shader_parameter(&"color", Color("#ff6a12"))
			material.set_shader_parameter(&"core", Color("#ffe9a6"))
			material.set_shader_parameter(&"energy", 1.1)
			material.set_shader_parameter(&"rays", 0.0)
			material.set_shader_parameter(&"flicker_rate", 15.0)
		_:
			material = ItemFinish.make_props()
	_materials[finish] = material
	return material
