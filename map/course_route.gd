extends RefCounted
## Shared profiles for road geometry and the authoritative kart simulation.

const WORLD_SCALE := 0.90
# Both courses and the Battle arena stay mounted when their meshes are hidden.
const CAMPUS_WHEEL_SURFACE_LAYER := 1 << 3
const BATTLE_WHEEL_SURFACE_LAYER := 1 << 4
const ROAD_HALF_WIDTH_GAIN := 0.34
const INDOOR_HALF_WIDTH_GAIN := 0.16


static func road_sides(route: PackedVector3Array) -> PackedVector3Array:
	var sides := PackedVector3Array()
	var count := route.size()
	for i in count:
		var previous := route[i] - route[posmod(i - 1, count)]
		var following := route[(i + 1) % count] - route[i]
		previous.y = 0.0
		following.y = 0.0
		previous = previous.normalized()
		following = following.normalized()
		var side := (previous + following).normalized().cross(Vector3.UP)
		sides.append(side / maxf(side.dot(following.cross(Vector3.UP)), 0.72))
	return sides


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
