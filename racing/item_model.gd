extends RefCounted
## Original item props shared by the driver's hand and the item field.
## art/items/source/author_items.py authors every prop as one vertex-coloured mesh;
## its colour is in vertex RGB and its finish in vertex alpha (see item_finish.gdshader).

const ItemFinish := preload("res://racing/item_finish.gd")
const Role = preload("res://racing/item_catalog.gd").Role
const GHOST_SHADER := preload("res://racing/item_ghost.gdshader")
const SPARK_SHADER := preload("res://racing/item_spark.gdshader")
const SHADOW_SHADER := preload("res://racing/item_shadow.gdshader")
const PROPS := {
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
	Role.OBSCURE: &"blooper",
	Role.GLOBAL_SLOW: &"lightning",
	Role.IMMUNITY: &"star",
	Role.RAPID_FIRE: &"fire_flower",
	Role.RETURN_THROW: &"boomerang",
	Role.BITE: &"piranha_plant",
	Role.SWEEP: &"super_horn",
	Role.KIT: &"crazy_eight",
	Role.TOKEN: &"coin",
	Role.STEAL: &"boo",
	Role.HOP: &"feather",
}
## The eight items a Pit Kit hands out, circling its emblem in the same order.
const KIT_RING: Array[StringName] = [&"banana", &"shell_green", &"mushroom", &"shell_red", &"coin", &"bob_omb",
	&"blooper", &"star"]
const FUSE_TIP := Vector3(0.10, 0.525, -0.02)
## Props draw on their own render layer, so the contact shadows under thrown items skip them.
const PROP_LAYER := 1 << 10
## The height of the box a contact shadow projects through. It sits mostly below the item's resting point.
const SHADOW_DEPTH := 0.5
static var _meshes: Dictionary[StringName, Mesh] = {}
static var _materials: Dictionary[StringName, Material] = {}
static var _quad: QuadMesh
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
		Role.KIT:
			for i in KIT_RING.size():
				var angle := TAU * i / KIT_RING.size()
				var mini := _prop(model, KIT_RING[i])
				mini.position = Vector3(cos(angle) * 0.36, sin(angle) * 0.36, 0.0)
				mini.scale = Vector3.ONE * 0.24
	return model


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
	part.material_override = _material(finish)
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


static func _material(finish: StringName) -> Material:
	if _materials.has(finish):
		return _materials[finish]
	var material: ShaderMaterial
	match finish:
		&"wings":
			material = ItemFinish.make_props()
			material.set_shader_parameter(&"flap_rate", 6.0)
			material.set_shader_parameter(&"flap_angle", 0.32)
		&"ghost":
			material = ShaderMaterial.new()
			material.shader = GHOST_SHADER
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
