extends RefCounted
## Local garage and progression data. Keep one profile instance per save path.
## The game submits a local driver's completed results once their finish is official.

const DEFAULT_PATH := "user://driver_profile.cfg"
const MODES := [&"race", &"time_trial", &"cup", &"battle"]
const CATEGORIES := [&"body", &"wheels", &"paint"]
const MAX_TOTAL := 1_000_000
const MAX_LEVEL := 20
const XP_PER_LEVEL := 120

const OPTIONS := {
	&"body": [
		{"id": &"club", "name": "Club Kart", "model": 0, "level": 1, "cost": 0},
		{"id": &"roadster", "name": "Roadster", "model": 1, "level": 2, "cost": 35},
		{"id": &"works", "name": "Works Special", "model": 2, "level": 4, "cost": 70},
	],
	&"wheels": [
		{"id": &"club", "name": "Club Slicks", "model": 0, "level": 1, "cost": 0},
		{"id": &"chicane", "name": "Chicane Alloys", "model": 1, "level": 2, "cost": 30},
		{"id": &"forged", "name": "Forged Turbines", "model": 2, "level": 4, "cost": 60},
	],
	&"paint": [
		{"id": &"team", "name": "Team Paint", "level": 1, "cost": 0},
		{"id": &"copper", "name": "Burnished Copper", "color": Color("#bc633c"), "level": 1, "cost": 20},
		{"id": &"fern", "name": "Fern Green", "color": Color("#528461"), "level": 2, "cost": 25},
		{"id": &"midnight", "name": "Midnight Blue", "color": Color("#294775"), "level": 3, "cost": 35},
		{"id": &"pearl", "name": "Pearl White", "color": Color("#e8e5d4"), "level": 5, "cost": 65},
	],
}

var _path := ""
var _progress := {}
var _owned := {}
var _selected := {}
var _attempt_serial := 0
var _active_attempt := 0
var _active_mode: StringName


func _init() -> void:
	_reset()


## Missing files start fresh. Invalid fields fall back independently for a readable file.
## An empty path is useful for an ephemeral profile. Return the load error for diagnostics.
func load_profile(path := DEFAULT_PATH) -> Error:
	_path = path
	_reset()
	if path.is_empty():
		return OK
	var config := ConfigFile.new()
	var result := config.load(path)
	if result == ERR_FILE_NOT_FOUND:
		return OK
	if result != OK:
		return result

	for key in _progress:
		var section := "events" if MODES.has(key) else "progress"
		var value: Variant = config.get_value(section, key, 0)
		if value is int:
			_progress[key] = clampi(value, 0, MAX_TOTAL)
	for category in CATEGORIES:
		var saved_owned: Variant = config.get_value("owned", category, [])
		if saved_owned is Array or saved_owned is PackedStringArray:
			for option in OPTIONS[category]:
				if saved_owned.has(String(option.id)) or saved_owned.has(option.id):
					if not _owned[category].has(option.id):
						_owned[category].append(option.id)
		var saved_selection: Variant = config.get_value("selected", category, "")
		if saved_selection is String or saved_selection is StringName:
			var id := StringName(saved_selection)
			if _owned[category].has(id):
				_selected[category] = id
	return OK


## A new attempt supersedes an unfinished one. Invalid modes leave the current attempt in place.
func begin_event(mode: StringName) -> int:
	if not MODES.has(mode):
		return 0
	_attempt_serial += 1
	_active_attempt = _attempt_serial
	_active_mode = mode
	return _active_attempt


func cancel_event() -> void:
	_active_attempt = 0
	_active_mode = &""


## Page refreshes and duplicate finish callbacks can reuse the attempt ID safely.
## A replay starts a new attempt and earns a reward if the driver completes it.
## An empty result means invalid input, an already consumed attempt, or failed persistence.
func finish_event(attempt: int, place: int, field_size: int) -> Dictionary:
	if attempt <= 0 or attempt != _active_attempt or place < 1 or place > field_size:
		return {}
	if _active_mode == &"time_trial":
		if field_size != 1:
			return {}
	elif field_size < 2 or field_size > 32:
		return {}

	var performance := 0.0
	if field_size > 1:
		performance = float(field_size - place) / (field_size - 1)
	var xp := 50 + roundi(35.0 * performance)
	var credits := 15 + roundi(10.0 * performance)
	var progress := _progress.duplicate()
	progress.xp = mini(progress.xp + xp, MAX_TOTAL)
	progress.credits = mini(progress.credits + credits, MAX_TOTAL)
	progress[_active_mode] = mini(progress[_active_mode] + 1, MAX_TOTAL)
	if _save(progress, _owned, _selected) != OK:
		return {}
	var reward := {
		"xp": progress.xp - _progress.xp,
		"credits": progress.credits - _progress.credits,
		"level": _level(progress.xp),
		"leveled_up": _level(progress.xp) > _level(_progress.xp),
	}
	_progress = progress
	cancel_event()
	return reward


## Return an independent copy. Event counts are keyed by mode in the events dictionary.
func get_progress() -> Dictionary:
	var events := {}
	for mode in MODES:
		events[mode] = _progress[mode]
	return {"xp": _progress.xp, "credits": _progress.credits, "level": _level(_progress.xp), "events": events}


## Rows include the stable ID, presentation metadata, and live ownership and purchase state.
func get_catalog(category: StringName) -> Array[Dictionary]:
	var catalog: Array[Dictionary] = []
	if not OPTIONS.has(category):
		return catalog
	for option in OPTIONS[category]:
		var row: Dictionary = option.duplicate()
		row.owned = _owned[category].has(row.id)
		row.selected = _selected[category] == row.id
		row.can_purchase = not row.owned and _level(_progress.xp) >= row.level and _progress.credits >= row.cost
		catalog.append(row)
	return catalog


## Each slot contains its selected catalog row. Team Paint has no color override.
func get_loadout() -> Dictionary:
	var loadout := {}
	for category in CATEGORIES:
		loadout[category] = _get_option(category, _selected[category]).duplicate()
	return loadout


## Buying keeps the current loadout until the player selects the part.
func purchase(category: StringName, id: StringName) -> bool:
	var option := _get_option(category, id)
	if option.is_empty() or _owned[category].has(id):
		return false
	if _level(_progress.xp) < option.level or _progress.credits < option.cost:
		return false
	var progress := _progress.duplicate()
	progress.credits -= option.cost
	var owned := _owned.duplicate(true)
	owned[category].append(id)
	if _save(progress, owned, _selected) != OK:
		return false
	_progress = progress
	_owned = owned
	return true


func select_option(category: StringName, id: StringName) -> bool:
	if not _owned.has(category) or not _owned[category].has(id):
		return false
	if _selected[category] == id:
		return true
	var selected := _selected.duplicate()
	selected[category] = id
	if _save(_progress, _owned, selected) != OK:
		return false
	_selected = selected
	return true


func _reset() -> void:
	cancel_event()
	_progress = {"xp": 0, "credits": 0}
	for mode in MODES:
		_progress[mode] = 0
	for category in CATEGORIES:
		var starter: StringName = OPTIONS[category][0].id
		_owned[category] = [starter]
		_selected[category] = starter


func _get_option(category: StringName, id: StringName) -> Dictionary:
	for option in OPTIONS.get(category, []):
		if option.id == id:
			return option
	return {}


func _level(xp: int) -> int:
	return mini(floori(float(xp) / XP_PER_LEVEL) + 1, MAX_LEVEL)


func _save(progress: Dictionary, owned: Dictionary, selected: Dictionary) -> Error:
	if _path.is_empty():
		return OK
	var config := ConfigFile.new()
	for key in progress:
		config.set_value("events" if MODES.has(key) else "progress", key, progress[key])
	for category in CATEGORIES:
		config.set_value("owned", category, owned[category])
		config.set_value("selected", category, selected[category])
	var temporary_path := "%s.%d.tmp" % [_path, get_instance_id()]
	var result := config.save(temporary_path)
	if result == OK:
		result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary_path), ProjectSettings.globalize_path(_path))
	if result != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary_path))
	return result
