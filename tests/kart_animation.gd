extends SceneTree
## Kart and driver animation reads smoothly at 60 fps: authored motion keeps its speed through
## every key, and a tap-drift settles its body yaw instead of snapping straight.

const Kart := preload("res://racing/kart.gd")
const KartMotion := preload("res://racing/kart_motion.gd")

const STEP := 1.0 / 60.0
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
	_check_drift_yaw_return()
	quit(int(_failures > 0))


# A kart at speed on the long straight of a test loop, where a slide charges nothing.
func _straight_kart(kart: Kart = null) -> Kart:
	if kart == null:
		kart = Kart.new()
		root.add_child(kart)
	kart.setup(PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 150), Vector3(110, 0, 150),
		Vector3(110, 0, 0)]), 0, Color.ORANGE, false)
	kart.progress = 35.0
	kart._recovery_progress = 35.0
	kart._place_on_route(35.0, 0.0)
	kart.speed = 20.0
	return kart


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


# A tap-drift, released before its first boost tier, eases its body yaw back over about 0.3 s.
# A charged release still snaps straight into its mini-turbo. Neither steps 8 degrees a frame.
func _check_drift_yaw_return() -> void:
	var kart := _straight_kart()
	for charge: float in [0.0, Kart.FULL_DRIFT_CHARGE]:
		var label := "tap-drift" if charge == 0.0 else "charged drift"
		_straight_kart(kart)
		for frame in 12:
			kart.drift_charge = maxf(kart.drift_charge, charge)
			kart.step(STEP, 1.0, 1.0, true, false, false)
		var slide := absf(kart._drift_yaw)
		_check(kart.drifting and slide > deg_to_rad(15.0),
			"A %s should yaw the body into the slide (%.1f deg)" % [label, rad_to_deg(slide)])
		var yaw := {}
		var largest_step := 0.0
		var previous: float = kart._drift_yaw
		var boost := 0.0
		var clear := true
		for frame in range(1, 21):
			kart.step(STEP, 1.0, 0.0, false, false, false)
			largest_step = maxf(largest_step, absf(kart._drift_yaw - previous))
			previous = kart._drift_yaw
			yaw[frame] = rad_to_deg(absf(kart._drift_yaw))
			boost = maxf(boost, kart.boost_time)
			clear = clear and kart.wall_impact == 0.0
		_check(clear, "The %s check should run clear of the rails" % label)
		_check(rad_to_deg(largest_step) < 8.0,
			"A %s release should not step the body yaw 8 deg in a frame (%.1f deg)" % [label, rad_to_deg(largest_step)])
		if charge == 0.0:
			_check(yaw[6] >= 0.4 * rad_to_deg(slide) and yaw[18] < 3.0,
				"A tap-drift should settle its yaw over 0.3 s, not snap (%.1f deg at 0.1 s, %.1f deg at 0.3 s)"
				% [yaw[6], yaw[18]])
		else:
			_check(boost > 0.0 and yaw[9] < 3.0,
				"A charged release should snap straight into its mini-turbo (%.1f deg at 0.15 s, boost %.2f)"
				% [yaw[9], boost])
	kart.free()
