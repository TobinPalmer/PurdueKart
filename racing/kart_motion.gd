extends RefCounted
## Samples Blender-authored local-space offsets from normalized animation time.

const PATH := "res://art/karts/motion.json"
const GROUND := ["tuck_flip", "barrel_roll", "tail_whip"]
const GLIDE := ["wing_dip", "wing_sweep", "wing_pitch"]
const NEUTRAL := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

static var _clips: Dictionary
static var _loaded := false


static func sample(clip: String, phase: float) -> Array:
	if not _loaded:
		_load_clips()
	var rows: Array = _clips.get(clip, [])
	if rows.is_empty():
		return NEUTRAL
	for i in range(1, rows.size()):
		var current: Array = rows[i]
		if phase <= current[0]:
			var previous: Array = rows[i - 1]
			var weight := clampf(inverse_lerp(previous[0], current[0], phase), 0.0, 1.0)
			var pose: Array = []
			for channel in range(1, current.size()):
				pose.append(lerpf(previous[channel], current[channel], weight))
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
