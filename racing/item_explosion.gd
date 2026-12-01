extends Node3D
## A short flash, expanding rings, flying embers, and layered blast clouds.

const LIFETIME := 0.78
const CLOUD_COUNT := 12
const SPARK_COUNT := 12
const FLASH_MESH := preload("res://racing/item_explosion_cloud.tres")
const RING_MESH := preload("res://racing/item_explosion_ring.tres")
const SPARK_MESH := preload("res://racing/item_explosion_spark.tres")
const BlastluxMeshes := preload("res://addons/blastlux_fx/core/blastlux_meshes.gd")
const PUFF_SHADER := preload("res://addons/blastlux_fx/shaders/blastlux_puff.gdshader")

var _age := 0.0
var _radius: float
var _phase: float
var _flash: MeshInstance3D
var _wave: MeshInstance3D
var _echo: MeshInstance3D
var _cloud_layers: Array[ShaderMaterial] = []
var _sparks: MultiMeshInstance3D
var _flash_material: StandardMaterial3D
var _wave_material: StandardMaterial3D
var _echo_material: StandardMaterial3D
var _hot: Color
var _cool: Color
var _smoke: Color


func _init(radius: float, hot: Color, cool: Color, smoke: Color) -> void:
	_radius = radius
	_hot = hot
	_cool = cool
	_smoke = smoke


func _ready() -> void:
	_phase = fposmod(global_position.x * 0.69 + global_position.z * 1.31, TAU)
	_flash_material = _material(Color.WHITE)
	_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_wave_material = _material(_hot)
	_echo_material = _material(_cool)
	_flash = _part(FLASH_MESH, _flash_material, 0.57)
	_wave = _part(RING_MESH, _wave_material, 0.16)
	_echo = _part(RING_MESH, _echo_material, 0.27)
	if _smoke.a > 0.0:
		_add_cloud_layer(false)
		_add_cloud_layer(true)
	_sparks = _particles(SPARK_COUNT, SPARK_MESH, _material(Color.WHITE))
	_animate()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		set_process(false)
		return
	_animate()


func _animate() -> void:
	var flash_time := clampf(_age / 0.18, 0.0, 1.0)
	_flash.visible = flash_time < 1.0
	_flash.scale = Vector3(1.0, 0.72, 1.0) * lerpf(0.25, _radius * 0.24, sqrt(flash_time))
	_flash_material.albedo_color = Color(Color.WHITE.lerp(_hot, flash_time), pow(1.0 - flash_time, 2.0))
	_animate_ring(_wave, _wave_material, _hot, _age / 0.43, 1.06)
	_animate_ring(_echo, _echo_material, _cool, (_age - 0.055) / 0.48, 0.84)

	for material in _cloud_layers:
		material.set_shader_parameter(&"age", _age)
		material.set_shader_parameter(&"time", _age)

	var spark_alpha := 1.0 - smoothstep(0.14, 0.54, _age)
	for i in SPARK_COUNT:
		var angle := _phase + TAU * float(i) / SPARK_COUNT + 0.24
		var speed := _radius * (1.6 + 0.25 * float(i % 5))
		var height := maxf(0.13, 0.48 + _age * (3.8 + 0.44 * float(i % 4)) - 8.0 * _age * _age)
		var heading := Vector3(cos(angle), 0.0, sin(angle))
		var center := heading * (0.3 + speed * _age) + Vector3.UP * height
		var spark_color := _hot.lerp(Color.WHITE, 0.34 + float(i % 2) * 0.35)
		var size := lerpf(0.045, 0.115, spark_alpha)
		var velocity := heading * speed + Vector3.UP * (4.2 - 16.0 * _age)
		var basis := Basis.looking_at(velocity).scaled_local(Vector3(size, size, size * (3.1 + float(i % 3))))
		_set_particle(_sparks, i, Transform3D(basis, center), Color(spark_color, spark_alpha))


func _add_cloud_layer(smoke: bool) -> void:
	var material := ShaderMaterial.new()
	material.shader = PUFF_SHADER
	material.render_priority = 1 if smoke else 2
	var parameters := {
		&"seed": roundi(_phase * 10000.0) + int(smoke) * 701,
		&"kind": int(smoke),
		&"shape_size": 0.32 if smoke else 0.24,
		&"spawn_offset": Vector3.UP * (0.52 if smoke else 0.62),
		&"spawn_window": 0.075 if smoke else 0.035,
		&"delay": 0.09 if smoke else 0.0,
		&"lifetime": 0.60 if smoke else 0.39,
		&"lifetime_var": 0.12,
		&"speed": _radius * (1.45 if smoke else 1.90),
		&"spread": 0.93,
		&"drag": 5.0 if smoke else 7.0,
		&"buoyancy": 4.5 if smoke else 0.8,
		&"turbulence": 0.15 if smoke else 0.0,
		&"size_start": _radius * (0.13 if smoke else 0.08),
		&"size_end": _radius * (0.33 if smoke else 0.28),
		&"size_curve": 0.58,
		&"heat": 0.12 if smoke else 1.25,
		&"cool_rate": 4.8,
		&"fade_in": 0.11 if smoke else 0.055,
		&"fade_out": 0.72 if smoke else 0.55,
		&"opacity": 0.76 if smoke else 0.54,
		&"softness": 0.36 if smoke else 0.23,
		&"erosion": 0.48 if smoke else 0.24,
		&"noise_scale": 1.25,
		&"tongue": 0.28,
		&"emission": 0.72,
		&"intensity": 0.84,
		&"col_core": _hot.lerp(Color.WHITE, 0.46),
		&"col_hot": _hot,
		&"col_cool": _cool,
		&"col_smoke": _smoke.lightened(0.12),
		&"rim": 0.13,
	}
	for uniform in parameters:
		material.set_shader_parameter(uniform, parameters[uniform])
	var cloud := _part(BlastluxMeshes.quads(CLOUD_COUNT), material, 0.0)
	# Mesh vertices encode puff indices. Bound their shader-driven positions for frustum culling.
	cloud.custom_aabb = AABB(Vector3(-_radius, -2.0, -_radius), Vector3(_radius * 2.0, _radius + 2.0, _radius * 2.0))
	_cloud_layers.append(material)


func _animate_ring(ring: MeshInstance3D, material: StandardMaterial3D, tint: Color,
		time: float, end_radius: float) -> void:
	ring.visible = time >= 0.0 and time < 1.0
	if ring.visible:
		var reach := lerpf(0.35, _radius * end_radius, 1.0 - pow(1.0 - time, 2.0))
		ring.scale = Vector3(reach, 0.55 + 0.35 * (1.0 - time), reach)
		material.albedo_color = Color(tint, pow(1.0 - time, 1.45))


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
