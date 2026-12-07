extends Node3D
## An item blast: a white flash, a fireball dome that billows out and burns away into rising smoke, a ground
## shockwave, flying embers and a light pulse. The horn style draws a see-through shockwave bubble instead.

enum Style { FIRE, HORN }

## The longest blast. A horn bubble is over sooner.
const LIFETIME := 1.3
const HORN_LIFETIME := 0.6
const FLASH_TIME := 0.06
## The dome reaches 95% of its radius in this time.
const DOME_GROW := 0.25
const DOME_BURN_START := 0.3
const DOME_BURN_END := 0.8
const WAVE_TIME := 0.35
const HORN_GROW := 0.3
const CLOUD_COUNT := 14
const SPARK_COUNT := 12
const FLASH_MESH := preload("res://racing/item_explosion_cloud.tres")
const RING_MESH := preload("res://racing/item_explosion_ring.tres")
const SPARK_MESH := preload("res://racing/item_explosion_spark.tres")
const DOME_SHADER := preload("res://racing/item_blast.gdshader")
const BlastluxMeshes := preload("res://addons/blastlux_fx/core/blastlux_meshes.gd")
const PUFF_SHADER := preload("res://addons/blastlux_fx/shaders/blastlux_puff.gdshader")

static var _dome_mesh: SphereMesh
static var _wave_mesh: TorusMesh

var _age := 0.0
var _lifetime := LIFETIME
var _radius: float
var _style: int
var _phase: float
var _flash: MeshInstance3D
var _dome: MeshInstance3D
var _wave: MeshInstance3D
var _echo: MeshInstance3D
var _light: OmniLight3D
var _cloud_layers: Array[ShaderMaterial] = []
var _sparks: MultiMeshInstance3D
var _flash_material: StandardMaterial3D
var _dome_material: ShaderMaterial
var _wave_material: StandardMaterial3D
var _echo_material: StandardMaterial3D
var _hot: Color
var _cool: Color
var _smoke: Color


func _init(radius: float, hot: Color, cool: Color, smoke: Color, style := Style.FIRE) -> void:
	_radius = radius
	_hot = hot
	_cool = cool
	_smoke = smoke
	_style = style
	_lifetime = HORN_LIFETIME if style == Style.HORN else LIFETIME


func _ready() -> void:
	if _dome_mesh == null:
		_dome_mesh = SphereMesh.new()
		_dome_mesh.radius = 1.0
		_dome_mesh.height = 2.0
		_dome_mesh.radial_segments = 32
		_dome_mesh.rings = 16
		_wave_mesh = TorusMesh.new()
		_wave_mesh.inner_radius = 0.84
		_wave_mesh.outer_radius = 1.0
		_wave_mesh.rings = 48
		_wave_mesh.ring_segments = 4
	_phase = fposmod(global_position.x * 0.69 + global_position.z * 1.31, TAU)
	_flash_material = _material(Color.WHITE)
	_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash = _part(FLASH_MESH, _flash_material, 0.6)
	_dome_material = ShaderMaterial.new()
	_dome_material.shader = DOME_SHADER
	# The fireball hides the smoke that builds inside it until it burns away; its flames lick over it.
	_dome_material.render_priority = 1
	var horn := _style == Style.HORN
	var parameters := {
		&"col_core": _hot.lerp(Color.WHITE, 0.7),
		&"col_hot": _hot,
		&"col_edge": _cool,
		&"seed": _phase * 10.0,
		&"lumps": 0.03 if horn else 0.14,
		&"shell": 1.0 if horn else 0.0,
	}
	for uniform in parameters:
		_dome_material.set_shader_parameter(uniform, parameters[uniform])
	_dome = _part(_dome_mesh, _dome_material, 0.0)
	_wave_material = _material(_hot.lerp(Color.WHITE, 0.5))
	_wave_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_echo_material = _material(_cool)
	_echo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_wave = _part(_wave_mesh, _wave_material, 0.14)
	_echo = _part(RING_MESH, _echo_material, 0.22)
	if _smoke.a > 0.0:
		_add_cloud_layer(false)
		_add_cloud_layer(true)
	_sparks = _particles(SPARK_COUNT, SPARK_MESH, _material(Color.WHITE))
	_light = OmniLight3D.new()
	_light.light_color = _hot.lerp(Color.WHITE, 0.2)
	_light.omni_range = _radius * (1.5 if horn else 2.4)
	_light.light_specular = 0.4
	_light.position.y = _radius * 0.3
	add_child(_light)
	_animate()


func _process(delta: float) -> void:
	_age += delta
	if _age >= _lifetime:
		queue_free()
		set_process(false)
		return
	_animate()


func _animate() -> void:
	var flash_time := clampf(_age / FLASH_TIME, 0.0, 1.0)
	_flash.visible = flash_time < 1.0
	_flash.scale = Vector3.ONE * lerpf(0.6, _radius * (0.45 if _style == Style.HORN else 0.85), sqrt(flash_time))
	_flash_material.albedo_color = Color(Color.WHITE, 1.0 - flash_time * flash_time)
	if _style == Style.HORN:
		_animate_bubble()
	else:
		_animate_dome()

	for material in _cloud_layers:
		material.set_shader_parameter(&"age", _age)
		material.set_shader_parameter(&"time", _age)

	var spark_alpha := 1.0 - smoothstep(0.18, 0.75, _age)
	_sparks.visible = spark_alpha > 0.0
	for i in SPARK_COUNT:
		var angle := _phase + TAU * float(i) / SPARK_COUNT + 0.24
		var speed := _radius * (1.7 + 0.28 * float(i % 5))
		var rise := 5.2 + 0.6 * float(i % 4)
		var height := maxf(0.13, 0.5 + _age * rise - 9.0 * _age * _age)
		var heading := Vector3(cos(angle), 0.0, sin(angle))
		var travel := speed * (1.0 - exp(-_age * 2.2)) / 2.2
		var center := heading * (0.3 + travel) + Vector3.UP * height
		var spark_color := _hot.lerp(Color.WHITE, 0.34 + float(i % 2) * 0.35)
		var size := lerpf(0.05, 0.13, spark_alpha)
		var velocity := heading * speed * exp(-_age * 2.2) + Vector3.UP * (rise - 18.0 * _age)
		var basis := Basis.looking_at(velocity).scaled_local(Vector3(size, size, size * (3.1 + float(i % 3))))
		_set_particle(_sparks, i, Transform3D(basis, center), Color(spark_color, spark_alpha))


## The fireball: it billows out with an exponential ease, holds, then cools and burns away.
func _animate_dome() -> void:
	var reach := _radius * (1.0 - exp(-3.0 * _age / DOME_GROW))
	var burn := smoothstep(DOME_BURN_START, DOME_BURN_END, _age)
	_dome.visible = burn < 1.0
	if _dome.visible:
		reach = maxf(reach, 0.3)
		# The ball sits a little into the road, so it reads as a dome on the ground.
		_dome.scale = Vector3(reach, reach * 0.92, reach)
		_dome.position.y = reach * 0.12
		_dome_material.set_shader_parameter(&"energy", lerpf(1.6, 1.0, smoothstep(0.0, DOME_GROW, _age)))
		_dome_material.set_shader_parameter(&"burn", burn)
		_dome_material.set_shader_parameter(&"time", _age)
	_animate_ring(_wave, _wave_material, _hot.lerp(Color.WHITE, 0.5), _age / WAVE_TIME, _radius * 2.0, 2.0)
	_animate_ring(_echo, _echo_material, _cool, (_age - 0.05) / (WAVE_TIME + 0.1), _radius * 1.4, 2.0)
	_light.light_energy = _pulse(7.0, 0.2)


## The horn: a translucent hemisphere that rushes out and fades, with rings on the road.
func _animate_bubble() -> void:
	var grow := clampf(_age / HORN_GROW, 0.0, 1.0)
	_dome.visible = grow < 1.0
	if _dome.visible:
		var reach := maxf(_radius * (1.0 - pow(1.0 - grow, 3.0)), 0.3)
		_dome.scale = Vector3.ONE * reach
		_dome_material.set_shader_parameter(&"alpha", 0.5 * (1.0 - grow))
		_dome_material.set_shader_parameter(&"energy", 1.4)
		_dome_material.set_shader_parameter(&"time", _age)
	_animate_ring(_wave, _wave_material, _hot.lerp(Color.WHITE, 0.5), _age / HORN_GROW, _radius, 3.0)
	_animate_ring(_echo, _echo_material, _cool, (_age - 0.06) / (HORN_GROW + 0.12), _radius * 0.8, 3.0)
	_light.light_energy = _pulse(2.5, 0.12)


## A light that peaks a moment after the blast and dies away.
func _pulse(peak: float, decay: float) -> float:
	if _age < 0.04:
		return peak * _age / 0.04
	return peak * exp(-(_age - 0.04) / decay)


func _add_cloud_layer(smoke: bool) -> void:
	var material := ShaderMaterial.new()
	material.shader = PUFF_SHADER
	material.render_priority = 0 if smoke else 2
	var parameters := {
		&"seed": roundi(_phase * 10000.0) + int(smoke) * 701,
		&"kind": int(smoke),
		&"shape_size": _radius * (0.3 if smoke else 0.14),
		&"spawn_offset": Vector3.UP * _radius * (0.35 if smoke else 0.22),
		&"spawn_window": 0.12 if smoke else 0.04,
		&"delay": 0.18 if smoke else 0.0,
		&"lifetime": 0.95 if smoke else 0.5,
		&"lifetime_var": 0.1,
		&"speed": _radius * (0.9 if smoke else 3.1),
		&"spread": 0.93,
		&"drag": 3.5 if smoke else 5.0,
		&"buoyancy": 7.0 if smoke else 1.0,
		&"turbulence": 0.25 if smoke else 0.0,
		&"size_start": _radius * (0.16 if smoke else 0.16),
		&"size_end": _radius * (0.42 if smoke else 0.4),
		&"size_curve": 0.5,
		&"heat": 0.12 if smoke else 1.4,
		&"cool_rate": 4.8 if smoke else 2.2,
		&"fade_in": 0.08 if smoke else 0.04,
		&"fade_out": 0.6 if smoke else 0.5,
		&"opacity": 0.85 if smoke else 0.6,
		&"softness": 0.36 if smoke else 0.23,
		&"erosion": 0.48 if smoke else 0.24,
		&"noise_scale": 1.25,
		&"tongue": 0.28,
		&"emission": 0.7,
		&"intensity": 0.8,
		&"col_core": _hot.lerp(Color.WHITE, 0.3),
		&"col_hot": _hot,
		&"col_cool": _cool,
		&"col_smoke": _smoke,
		&"rim": 0.13,
	}
	for uniform in parameters:
		material.set_shader_parameter(uniform, parameters[uniform])
	var cloud := _part(BlastluxMeshes.quads(CLOUD_COUNT), material, 0.0)
	# Mesh vertices encode puff indices. Bound their shader-driven positions for frustum culling.
	cloud.custom_aabb = AABB(Vector3(-_radius * 1.5, -2.0, -_radius * 1.5),
		Vector3(_radius * 3.0, _radius * 2.5 + 2.0, _radius * 3.0))
	_cloud_layers.append(material)


func _animate_ring(ring: MeshInstance3D, material: StandardMaterial3D, tint: Color,
		time: float, end_radius: float, ease_power: float) -> void:
	ring.visible = time >= 0.0 and time < 1.0
	if ring.visible:
		var reach := lerpf(0.3, end_radius, 1.0 - pow(1.0 - time, ease_power))
		ring.scale = Vector3(reach, 0.5 + 0.4 * (1.0 - time), reach)
		material.albedo_color = Color(tint, pow(1.0 - time, 1.4))


func _part(mesh: Mesh, material: Material, height: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position.y = height
	add_child(part)
	return part


func _particles(count: int, mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var particles := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = AABB(Vector3(-_radius * 2.0, -1.0, -_radius * 2.0),
		Vector3(_radius * 4.0, 6.0, _radius * 4.0))
	particles.multimesh = batch
	particles.material_override = material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles


static func _set_particle(particles: MultiMeshInstance3D, index: int, transform: Transform3D, tint: Color) -> void:
	particles.multimesh.set_instance_transform(index, transform)
	particles.multimesh.set_instance_color(index, tint)


static func _material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = tint
	return material
