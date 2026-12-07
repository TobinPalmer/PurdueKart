extends RefCounted
## Samples Blender-authored local-space offsets from normalized animation time.
## Keys join on a Catmull-Rom curve, so the motion keeps its speed through every key instead of
## kinking there. The curve is flat at the first and last key, where each clip meets the rest pose.

const PATH := "res://art/karts/motion.json"
const GROUND := ["tuck_flip", "barrel_roll", "tail_whip"]
const GLIDE := ["wing_dip", "wing_sweep", "wing_pitch"]
const NEUTRAL := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

static var _clips: Dictionary
## Per clip, each key's slope per channel in units per unit phase.
static var _slopes: Dictionary
static var _loaded := false


static func sample(clip: String, phase: float) -> Array:
	if not _loaded:
		_load_clips()
	var rows: Array = _clips.get(clip, [])
	if rows.is_empty():
		return NEUTRAL
	var slopes: Array = _slopes[clip]
	for i in range(1, rows.size()):
		var current: Array = rows[i]
		if phase <= current[0]:
			var previous: Array = rows[i - 1]
			var span: float = current[0] - previous[0]
			var s := clampf((phase - previous[0]) / span, 0.0, 1.0)
			# Cubic Hermite weights for the two keys and their slopes.
			var to_previous := (1.0 + 2.0 * s) * (1.0 - s) * (1.0 - s)
			var to_current := s * s * (3.0 - 2.0 * s)
			var along_previous := s * (1.0 - s) * (1.0 - s) * span
			var along_current := -s * s * (1.0 - s) * span
			var leaving: Array = slopes[i - 1]
			var arriving: Array = slopes[i]
			var pose: Array = []
			for channel in range(1, current.size()):
				pose.append(to_previous * previous[channel] + to_current * current[channel]
					+ along_previous * leaving[channel - 1] + along_current * arriving[channel - 1])
			return pose
	return rows.back().slice(1)


static func _load_clips() -> void:
	_loaded = true
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not source is Dictionary:
		push_error("Could not load Blender kart motion from " + PATH)
		return
	for clip in GROUND + GLIDE + ["landing", "launch", "finish"]:
		var rows: Variant = source.get(clip)
		if not rows is Array or rows.size() < 2:
			push_error("Missing Blender kart motion clip " + clip)
			continue
		var converted: Array = []
		var previous_phase := -1.0
		for row in rows:
			if not row is Array or row.size() != 7 or float(row[0]) <= previous_phase:
				push_error("Invalid Blender kart motion key in " + clip)
				converted.clear()
				break
			previous_phase = float(row[0])
			converted.append([previous_phase, deg_to_rad(row[1]), deg_to_rad(row[2]), deg_to_rad(row[3]),
				float(row[4]), deg_to_rad(row[5]), deg_to_rad(row[6])])
		if not converted.is_empty():
			_clips[clip] = converted
			_slopes[clip] = _key_slopes(converted)


# Catmull-Rom slopes: each inner key takes the slope between its neighbours, spaced by their
# phases, and the end keys are flat.
static func _key_slopes(rows: Array) -> Array:
	var slopes: Array = []
	for i in rows.size():
		var slope: Array = []
		for channel in range(1, rows[i].size()):
			if i == 0 or i == rows.size() - 1:
				slope.append(0.0)
			else:
				var before: Array = rows[i - 1]
				var after: Array = rows[i + 1]
				slope.append((after[channel] - before[channel]) / (after[0] - before[0]))
		slopes.append(slope)
	return slopes
