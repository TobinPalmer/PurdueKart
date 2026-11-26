extends RefCounted

const DEFAULT_CC := 150
const PACE := {
	50: 0.70,
	100: 0.85,
	150: 1.0,
	200: 1.15,
	250: 1.30,
}


static func multiplier(cc: int) -> float:
	return PACE.get(cc, 1.0)
