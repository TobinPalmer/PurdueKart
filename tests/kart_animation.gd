extends SceneTree
## Kart and driver animation reads smoothly at 60 fps: authored motion keeps its speed through
## every key.

const KartMotion := preload("res://racing/kart_motion.gd")

const CLIPS := ["tuck_flip", "barrel_roll", "tail_whip", "wing_dip", "wing_sweep", "wing_pitch",
	"landing", "launch", "finish"]
## Half-width of the phase window that measures a slope on each side of a key.
const SLOPE_STEP := 1e-4
## A kink is a slope change at a key, in radians or metres per unit phase. A linear blend
## breaks by 1 to 3 rad per unit phase at the trick keys.
const KINK_LIMIT := 0.05

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	_check_motion_curves()
	quit(int(_failures > 0))


# Each clip passes through its keys, keeps one slope through every inner key, and leaves and
# meets the rest pose flat.
func _check_motion_curves() -> void:
	KartMotion.sample(CLIPS[0], 0.0)
	for clip: String in CLIPS:
		var rows: Array = KartMotion._clips.get(clip, [])
		_check(rows.size() >= 3, "Motion clip %s should load at least three keys" % clip)
		for i in rows.size():
			var row: Array = rows[i]
			var phase: float = row[0]
			var at: Array = KartMotion.sample(clip, phase)
			for channel in at.size():
				_check(absf(at[channel] - row[channel + 1]) < 1e-4,
					"Motion clip %s should pass through key %d on channel %d" % [clip, i, channel])
			var before: Array = KartMotion.sample(clip, maxf(phase - SLOPE_STEP, 0.0))
			var after: Array = KartMotion.sample(clip, minf(phase + SLOPE_STEP, 1.0))
			for channel in at.size():
				var leaving: float = (after[channel] - at[channel]) / SLOPE_STEP
				var arriving: float = (at[channel] - before[channel]) / SLOPE_STEP
				if i == 0:
					_check(absf(leaving) < KINK_LIMIT,
						"Motion clip %s should ease out of the rest pose on channel %d (slope %.3f)"
						% [clip, channel, leaving])
				elif i == rows.size() - 1:
					_check(absf(arriving) < KINK_LIMIT,
						"Motion clip %s should ease into the rest pose on channel %d (slope %.3f)"
						% [clip, channel, arriving])
				else:
					_check(absf(leaving - arriving) < KINK_LIMIT,
						"Motion clip %s should not kink at key %d on channel %d (%.3f then %.3f per phase)"
						% [clip, i, channel, arriving, leaving])
