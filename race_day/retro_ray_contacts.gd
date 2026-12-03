extends CompositorEffect
## Optional Vulkan hardware ray-traced contact shadows from racing karts.
## Light paths use the visible scene depth and intersect a shared kart BLAS.

const MAX_KARTS := 12
const VEC3_BYTES := 12
const VEC4_BYTES := 16
const MATRIX_BYTES := VEC4_BYTES * 4
const VIEW_PARAMETERS_BYTES := MATRIX_BYTES + VEC4_BYTES
const RAY_GENERATION := """
#version 460
#extension GL_EXT_ray_tracing : require

layout(set = 0, binding = 0, rgba16f) uniform image2D color_buffer;
layout(set = 0, binding = 1) uniform sampler2D depth_buffer;
layout(set = 0, binding = 2) uniform accelerationStructureEXT karts;
layout(set = 0, binding = 3, std140) uniform KartPositions {
	vec4 kart_position[12];
} grid;

layout(set = 0, binding = 4, std140) uniform Parameters {
	mat4 world_from_clip;
	int kart_count;
} params;

layout(location = 0) rayPayloadEXT float blocked;

const vec3 ray_directions[5] = vec3[5](
	vec3(0.0, 1.0, 0.0), vec3(0.58, 0.72, 0.38), vec3(-0.38, 0.72, 0.58),
	vec3(-0.58, 0.72, -0.38), vec3(0.38, 0.72, -0.58)
);

void main() {
	ivec2 pixel = ivec2(gl_LaunchIDEXT.xy);
	float depth = texelFetch(depth_buffer, pixel, 0).r;
	if (depth <= 0.00001) {
		return;
	}

	vec2 ndc = (vec2(pixel) + 0.5) * 2.0 / vec2(gl_LaunchSizeEXT.xy) - 1.0;
	vec4 world_h = params.world_from_clip * vec4(ndc, depth, 1.0);
	vec3 world = world_h.xyz / world_h.w;
	bool close_to_kart = false;
	for (int i = 0; i < params.kart_count; i++) {
		vec3 delta = world - grid.kart_position[i].xyz;
		if (abs(delta.y) < 1.0 && dot(delta.xz, delta.xz) < 3.3) {
			close_to_kart = true;
			break;
		}
	}
	if (!close_to_kart) {
		return;
	}

	float shade = 0.0;
	for (int i = 0; i < 5; i++) {
		blocked = 0.0;
		traceRayEXT(karts, gl_RayFlagsOpaqueEXT,
			0xFF, 0, 0, 0, world, 0.035, normalize(ray_directions[i]), 0.82, 0);
		shade += blocked * (i == 0 ? 0.28 : 0.18);
	}

	if (shade > 0.0) {
		vec4 color = imageLoad(color_buffer, pixel);
		color.rgb *= 1.0 - shade * vec3(0.48, 0.45, 0.39);
		imageStore(color_buffer, pixel, color);
	}
}
"""
const RAY_MISS := """
#version 460
#extension GL_EXT_ray_tracing : require

layout(location = 0) rayPayloadInEXT float blocked;

void main() {
	blocked = 0.0;
}
"""
const RAY_CLOSEST_HIT := """
#version 460
#extension GL_EXT_ray_tracing : require

layout(location = 0) rayPayloadInEXT float blocked;
hitAttributeEXT vec2 barycentrics;

void main() {
	blocked = 1.0 - smoothstep(0.09, 0.82, gl_HitTEXT);
}
"""

var _mutex := Mutex.new()
var _pending: Array[Transform3D] = []
var _uploaded: Array[Transform3D] = []

var _rd: RenderingDevice
var _initialized := false
var _gpu_ready := false
var _shader := RID()
var _pipeline := RID()
var _sbt := RID()
var _hit_range := 0
var _vertices := RID()
var _blas := RID()
var _tlas := RID()
var _sampler := RID()
var _positions := RID()
var _view_parameters := RID()


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true


static func is_supported() -> bool:
	var device := RenderingServer.get_rendering_device()
	return (RenderingServer.get_current_rendering_method() == &"forward_plus" and device != null
		and device.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE))


func set_karts(transforms: Array[Transform3D]) -> void:
	var copied := transforms.slice(0, MAX_KARTS)
	_mutex.lock()
	_pending = copied
	_mutex.unlock()


func _render_callback(callback_type: int, render_data: RenderData) -> void:
	if callback_type != effect_callback_type:
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or buffers.get_view_count() != 1:
		return
	_mutex.lock()
	var grid := _pending
	_mutex.unlock()
	if grid.is_empty():
		return
	if not _initialized:
		_gpu_ready = _initialize_gpu()
	if not _gpu_ready:
		return
	if grid != _uploaded and not _build_grid(grid):
		_gpu_ready = false
		return

	var scene := render_data.get_render_scene_data()
	var pixel_size := buffers.get_internal_size()
	if scene == null or pixel_size.x < 1 or pixel_size.y < 1:
		return
	var color := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	if not color.is_valid() or not depth.is_valid():
		return
	if _rd.texture_get_format(color).format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
		return
	var uniforms: Array[RDUniform] = [
		_binding(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color]),
		_binding(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_sampler, depth]),
		_binding(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 2, [_tlas]),
		_binding(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 3, [_positions]),
		_binding(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 4, [_view_parameters]),
	]
	var uniform_set := UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	if not uniform_set.is_valid():
		return

	var world_from_clip := Projection(scene.get_cam_transform()) * scene.get_cam_projection().inverse()
	var parameters := PackedFloat32Array()
	for column: Vector4 in [world_from_clip.x, world_from_clip.y, world_from_clip.z, world_from_clip.w]:
		parameters.append_array([column.x, column.y, column.z, column.w])
	var view_data := parameters.to_byte_array()
	view_data.resize(VIEW_PARAMETERS_BYTES)
	view_data.encode_s32(MATRIX_BYTES, grid.size())
	if _rd.buffer_update(_view_parameters, 0, view_data.size(), view_data) != OK:
		return

	var list := _rd.raytracing_list_begin()
	_rd.raytracing_list_bind_raytracing_pipeline(list, _pipeline)
	_rd.raytracing_list_bind_uniform_set(list, uniform_set, 0)
	_rd.raytracing_list_trace_rays(list, 0, _sbt, pixel_size.x, pixel_size.y, 1)
	_rd.raytracing_list_end()


func _initialize_gpu() -> bool:
	_initialized = true
	if not is_supported():
		return false
	_rd = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_raygen = RAY_GENERATION
	source.source_miss = RAY_MISS
	source.source_closest_hit = RAY_CLOSEST_HIT
	var spirv := _rd.shader_compile_spirv_from_source(source)
	for stage: int in [RenderingDevice.SHADER_STAGE_RAYGEN, RenderingDevice.SHADER_STAGE_MISS,
			RenderingDevice.SHADER_STAGE_CLOSEST_HIT]:
		var error := spirv.get_stage_compile_error(stage)
		if not error.is_empty():
			push_warning("Retro Arcade contact shadows could not compile: " + error)
			return false
	_shader = _rd.shader_create_from_spirv(spirv, "Retro Arcade contact shadows")
	if not _shader.is_valid():
		return false

	var stages := RDPipelineShader.new()
	stages.shader = _shader
	var contacts := RDHitGroup.new()
	contacts.closest_hit_shader = stages
	_pipeline = _rd.raytracing_pipeline_create([stages], [stages], [contacts], 1)
	if not _pipeline.is_valid():
		return false
	_sbt = _rd.hit_sbt_create(_pipeline, 1)
	if _sbt.is_valid():
		_hit_range = _rd.hit_sbt_range_alloc(_sbt, 1)
		if _hit_range == 0 or _rd.hit_sbt_range_update(_sbt, _hit_range, 0, PackedInt32Array([0])) != OK:
			return false

	_sampler = _rd.sampler_create(RDSamplerState.new())
	_positions = _rd.uniform_buffer_create(MAX_KARTS * VEC4_BYTES)
	_view_parameters = _rd.uniform_buffer_create(VIEW_PARAMETERS_BYTES)
	_tlas = _rd.tlas_create(MAX_KARTS, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT)
	return (_hit_range != 0 and _sampler.is_valid() and _positions.is_valid() and _tlas.is_valid()
		and _view_parameters.is_valid() and _build_kart_proxy())


func _build_kart_proxy() -> bool:
	# A low undertray plus four wheel cylinders cover the parts close enough to
	# cast contact shadows. One bottom-level structure serves the entire grid.
	var vertices := BoxMesh.new()
	vertices.size = Vector3(1.30, 0.23, 1.86)
	var triangles := vertices.get_faces()
	for index in triangles.size():
		triangles[index] += Vector3.UP * 0.27

	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.28
	wheel.bottom_radius = 0.28
	wheel.height = 0.22
	wheel.rings = 0
	wheel.radial_segments = 8
	var tire_triangles := wheel.get_faces()
	for side: float in [-1.0, 1.0]:
		for axle: float in [-0.81, 0.82]:
			var offset := Vector3(side * 0.79, 0.316, axle)
			for point in tire_triangles:
				triangles.append(offset + point.rotated(Vector3.BACK, PI / 2.0))

	var mesh_data := triangles.to_byte_array()
	_vertices = _rd.vertex_buffer_create(mesh_data.size(), mesh_data,
		RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
		| RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT)
	if not _vertices.is_valid():
		return false
	var geometry := RDAccelerationStructureGeometry.new()
	geometry.vertex_buffer = _vertices
	geometry.vertex_stride = VEC3_BYTES
	geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	geometry.vertex_count = triangles.size()
	geometry.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	_blas = _rd.blas_create([geometry], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	return _blas.is_valid() and _rd.blas_build(_blas) == OK


func _build_grid(grid: Array[Transform3D]) -> bool:
	var instances: Array[RDAccelerationStructureInstance] = []
	var centers := PackedFloat32Array()
	centers.resize(MAX_KARTS * 4)
	for index in grid.size():
		var pose := grid[index]
		var instance := RDAccelerationStructureInstance.new()
		instance.blas = _blas
		instance.hit_sbt_range = _hit_range
		instance.transform = pose
		instances.append(instance)
		centers[index * 4] = pose.origin.x
		centers[index * 4 + 1] = pose.origin.y
		centers[index * 4 + 2] = pose.origin.z
	var data := centers.to_byte_array()
	if _rd.buffer_update(_positions, 0, data.size(), data) != OK or _rd.tlas_build(_tlas, instances) != OK:
		return false
	_uploaded = grid
	return true


static func _binding(type: RenderingDevice.UniformType, slot: int, ids: Array[RID]) -> RDUniform:
	var result := RDUniform.new()
	result.uniform_type = type
	result.binding = slot
	for id in ids:
		result.add_id(id)
	return result


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or not is_instance_valid(_rd):
		return
	var device := _rd
	var resources: Array[RID] = [
		_tlas, _blas, _vertices, _sbt, _pipeline, _shader, _positions, _view_parameters, _sampler,
	]
	RenderingServer.call_on_render_thread(func() -> void:
		if is_instance_valid(device):
			for rid in resources:
				if rid.is_valid():
					device.free_rid(rid)
	)
