extends RefCounted
## World-distance bands for the race view and the surfaces below it.

enum Kind { NONE, RAIN, FLURRIES }

const FOUNDRY := 3
const OBSERVATORY := 4
# Normalized start, peak start, peak end and finish. Both bands sit outside
# the covered sections and leave the launch grid clear.
const FOUNDRY_RAIN := Vector4(0.105, 0.153, 0.327, 0.385)
const RIDGE_FLURRIES := Vector4(0.305, 0.376, 0.673, 0.773)
const RIDGE_FROST := Vector4(0.358, 0.418, 0.669, 0.737)


static func course_kind(course: int) -> Kind:
	match course:
		FOUNDRY: return Kind.RAIN
		OBSERVATORY: return Kind.FLURRIES
	return Kind.NONE


static func intensity_at(course: int, progress: float, length: float) -> float:
	match course_kind(course):
		Kind.RAIN: return _strength(FOUNDRY_RAIN, progress, length)
		Kind.FLURRIES: return _strength(RIDGE_FLURRIES, progress, length)
	return 0.0


static func ridge_frost_at(progress: float, length: float) -> float:
	return _strength(RIDGE_FROST, progress, length)


static func tire_frost_at(progress: float, length: float, lateral: float) -> float:
	var edge := smoothstep(0.43, 0.83, absf(lateral))
	return ridge_frost_at(progress, length) * lerpf(0.14, 1.0, edge)


static func _strength(band: Vector4, progress: float, length: float) -> float:
	if length <= 0.0:
		return 0.0
	var fraction := fposmod(progress, length) / length
	return smoothstep(band.x, band.y, fraction) * (1.0 - smoothstep(band.z, band.w, fraction))
