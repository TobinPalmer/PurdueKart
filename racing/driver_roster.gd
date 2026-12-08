extends RefCounted
## Driver IDs are stored in local profiles and sent by LAN peers. Append new IDs.

const BUILTIN_COUNT := 6
const NAMES := [
	"Toad", "Mario", "Bowser", "Luigi", "Wario", "Toadette",
	"Donkey Kong", "Yoshi", "Koopa Troopa", "Waluigi", "Baby Mario", "Peach",
	"Purdue Pete",
]
const MODELS := [
	preload("res://art/drivers/ellis.glb"),
	preload("res://art/drivers/mara.glb"),
	preload("res://art/drivers/inez.glb"),
	preload("res://art/drivers/dev.glb"),
	preload("res://art/drivers/rowan.glb"),
	preload("res://art/drivers/asha.glb"),
	preload("res://art/drivers/beatrix.glb"),
	preload("res://art/drivers/omar.glb"),
	preload("res://art/drivers/tess.glb"),
	preload("res://art/drivers/finn.glb"),
	preload("res://art/drivers/niki.glb"),
	preload("res://art/drivers/jun.glb"),
	preload("res://art/drivers/purdue-pete.glb"),
]
const BUILTIN_NAMES := ["Daisy", "Birdo", "Shy Guy", "Baby Peach", "Rosalina", "King Boo"]
const PETE := 18
const TOTAL := PETE + 1
## The character model file of every driver, by driver ID. A driver whose
## `art/drivers/cast/<slug>.glb` exists races in it; until then the earlier model in
## MODELS, or the procedural driver for a built-in ID, stands in.
const SLUGS := [
	"wisp", "lottie", "sprocket", "poppy", "bessie", "gusto",
	"frosh", "nova", "big_rivet", "major", "tank", "nutmeg",
	"boulder", "kernel", "pip", "stretch", "tinker", "presto",
	"purdue_pete",
]
const CHARACTER_MODELS := "res://art/drivers/cast/%s.glb"
enum Weight { LIGHT, MIDDLE, HEAVY }
const WEIGHTS := [
	Weight.MIDDLE, Weight.MIDDLE, Weight.LIGHT, Weight.LIGHT, Weight.HEAVY, Weight.HEAVY,
	Weight.LIGHT, Weight.MIDDLE, Weight.HEAVY, Weight.MIDDLE, Weight.HEAVY, Weight.LIGHT,
	Weight.HEAVY, Weight.MIDDLE, Weight.LIGHT, Weight.HEAVY, Weight.LIGHT, Weight.MIDDLE,
	Weight.MIDDLE,
]
const CONTACT_MASS := [0.82, 1.0, 1.22]
## Cast scenes stay loaded once used, so a race start or a racer preview doesn't read the file
## again. warm() starts the rest loading on worker threads.
static var _scenes := {}
static var _warming := {}


static func name_for(driver: int) -> String:
	if driver < BUILTIN_COUNT:
		return BUILTIN_NAMES[clampi(driver, 0, BUILTIN_COUNT - 1)]
	return NAMES[clampi(driver - BUILTIN_COUNT, 0, NAMES.size() - 1)]


static func model_for(driver: int) -> PackedScene:
	if driver < 0 or driver >= TOTAL:
		return null
	var path: String = CHARACTER_MODELS % SLUGS[driver]
	if _scenes.has(path):
		return _scenes[path]
	if ResourceLoader.exists(path):
		var scene: PackedScene
		if _warming.has(path):
			# Waits for a load warm() started, if it's still running.
			_warming.erase(path)
			scene = ResourceLoader.load_threaded_get(path) as PackedScene
		if scene == null:
			scene = load(path) as PackedScene
		_scenes[path] = scene
		return scene
	return MODELS[driver - BUILTIN_COUNT] if driver >= BUILTIN_COUNT else null


## Starts loading every cast model on worker threads, so racer select and the first race find
## them ready. The menu calls it; repeat calls skip models already loaded or loading.
static func warm() -> void:
	for slug: String in SLUGS:
		var path := CHARACTER_MODELS % slug
		if _scenes.has(path) or _warming.has(path) or not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_warming[path] = true


static func contact_mass_for(driver: int) -> float:
	return CONTACT_MASS[WEIGHTS[driver]]


static func weight_name_for(driver: int) -> String:
	return ["Lightweight", "Middleweight", "Heavyweight"][WEIGHTS[driver]]
