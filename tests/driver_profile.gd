extends SceneTree
## Garage progression, persistence, and invalid-state regression.

const DriverProfile := preload("res://racing/driver_profile.gd")
var failures := 0


func _initialize() -> void:
	var path := "user://profile-test-%d.cfg" % OS.get_process_id()
	var profile := DriverProfile.new()
	check(profile.load_profile(path) == OK, "A missing file starts a new profile")
	check(profile.get_loadout().paint.id == &"team" and not profile.get_loadout().paint.has("color"),
		"Factory paint leaves the kart's normal team color in place")
	check(profile.get_progress().level == 1 and profile.get_progress().credits == 0,
		"A new profile has no earned currency")
	check(not profile.purchase(&"paint", &"copper") and not profile.select_option(&"body", &"works"),
		"Unfunded purchases and unowned selections are rejected")

	var first := profile.begin_event(&"race")
	check(profile.begin_event(&"unknown") == 0 and profile.finish_event(first, 0, 6).is_empty(),
		"Invalid start and finish inputs leave the active attempt eligible")
	var reward := profile.finish_event(first, 1, 6)
	check(reward.xp == 85 and reward.credits == 25 and not reward.leveled_up,
		"A race win awards the full performance bonus")
	check(profile.finish_event(first, 1, 6).is_empty(), "Repeated result delivery awards only once")
	check(profile.purchase(&"paint", &"copper") and not profile.purchase(&"paint", &"copper"),
		"A purchase consumes credits once and owns the option")
	check(profile.get_progress().credits == 5 and profile.get_loadout().paint.id == &"team",
		"Purchasing does not select the option")
	check(profile.select_option(&"paint", &"copper"), "Owned paint can be selected")

	var abandoned := profile.begin_event(&"cup")
	var trial := profile.begin_event(&"time_trial")
	check(profile.finish_event(abandoned, 1, 6).is_empty() and profile.finish_event(trial, 1, 6).is_empty(),
		"Superseded attempts and multiplayer time-trial results are rejected")
	reward = profile.finish_event(trial, 1, 1)
	check(reward.xp == 50 and reward.credits == 15 and reward.level == 2 and reward.leveled_up,
		"A legitimate solo trial earns participation credit and raises the level")
	var battle := profile.begin_event(&"battle")
	profile.cancel_event()
	check(profile.finish_event(battle, 1, 6).is_empty(), "Abandoned battles earn no reward")
	for unused in 2:
		battle = profile.begin_event(&"battle")
		profile.finish_event(battle, 3, 6)
	check(profile.purchase(&"body", &"roadster") and not profile.purchase(&"body", &"works"),
		"Completion unlocks the roadster while the Works Special remains locked")
	check(profile.select_option(&"body", &"roadster") and profile.get_loadout().wheels.model == 0
		and profile.get_loadout().paint.id == &"copper", "Changing a body leaves wheels and paint intact")
	var catalog := profile.get_catalog(&"body")
	catalog[1].model = 99
	check(profile.get_loadout().body.model == 1, "Catalog edits cannot mutate a loadout")

	var reloaded := DriverProfile.new()
	check(reloaded.load_profile(path) == OK and reloaded.get_progress() == profile.get_progress()
		and reloaded.get_loadout() == profile.get_loadout(), "A new instance restores saved progress and equipment")
	check(reloaded.get_progress().events == {&"race": 1, &"time_trial": 1, &"cup": 0, &"battle": 2},
		"Mode completion counts persist independently")

	var broken := ConfigFile.new()
	broken.set_value("progress", "xp", "bad")
	broken.set_value("progress", "credits", -10)
	broken.set_value("owned", "body", ["bogus", "roadster", "roadster"])
	broken.set_value("selected", "body", "works")
	broken.set_value("selected", "paint", [])
	check(broken.save(path) == OK and reloaded.load_profile(path) == OK,
		"A readable profile with damaged fields still loads")
	check(reloaded.get_progress().xp == 0 and reloaded.get_progress().credits == 0
		and reloaded.get_loadout().body.id == &"club" and reloaded.get_loadout().paint.id == &"team",
		"Invalid amounts and unowned selections fall back to safe defaults")
	check(reloaded.get_catalog(&"body")[1].owned and not reloaded.get_catalog(&"body")[2].owned,
		"Valid previously owned parts survive unrelated damage")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path)) == OK,
		"Create an unwritable save target")
	reloaded.load_profile(path)
	var unsaved := reloaded.begin_event(&"race")
	check(reloaded.finish_event(unsaved, 1, 6).is_empty() and reloaded.get_progress().xp == 0,
		"An unsuccessful save does not spend or award progress")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(not reloaded.finish_event(unsaved, 1, 6).is_empty(),
		"The same attempt can be retried when its persistence failure clears")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	if failures == 0:
		print("Driver profile checks passed")
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1
