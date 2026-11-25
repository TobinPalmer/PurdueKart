extends RefCounted
## Shared profiles for road geometry and the authoritative kart simulation.

const WORLD_SCALE := 0.90


static func bank_profile(count: int, spans: Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(count)
	for span: Vector3 in spans:
		var first := clampi(int(span.x), 0, count - 1)
		var last := clampi(int(span.y), first, count - 1)
		for i in range(first + 1, last):
			var phase := inverse_lerp(first, last, i)
			result[i] = deg_to_rad(span.z) * pow(sin(PI * phase), 2.0)
	return result


static func distances(route: PackedVector3Array) -> PackedFloat32Array:
	var result := PackedFloat32Array([0.0])
	for i in route.size():
		result.append(result[-1] + route[i].distance_to(route[(i + 1) % route.size()]))
	return result
