extends RefCounted
## Driver IDs are stored in local profiles and sent by LAN peers. Append new IDs.

const BUILTIN_COUNT := 6
const NAMES := [
	"Ellis Voss", "Mara Sato", "Inez Vale", "Dev Mishra", "Rowan Moss", "Asha Keene",
	"Beatrix Forge", "Omar Noor", "Tess Linden", "Finn Mercer", "Niki Batra", "Jun Park",
	"Purdue Pete",
]
const CLUBS := [
	"Aviation", "Dive Team", "Rally Club", "Amateur Radio", "Trail Crew", "Flight Lab",
	"Foundry", "Observatory", "Botany Club", "Rescue Team", "Campus Radio", "Robotics Lab",
	"Boilermakers",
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
const BUILTIN_NAMES := ["Benny Brass", "Nell Wake", "Rory Flint", "Luz Vega", "Kit Fern", "Ace Sterling"]
const PETE := 18
const TOTAL := PETE + 1
enum Weight { LIGHT, MIDDLE, HEAVY }
const WEIGHTS := [
	Weight.MIDDLE, Weight.MIDDLE, Weight.LIGHT, Weight.LIGHT, Weight.HEAVY, Weight.HEAVY,
	Weight.LIGHT, Weight.MIDDLE, Weight.HEAVY, Weight.MIDDLE, Weight.HEAVY, Weight.LIGHT,
	Weight.HEAVY, Weight.MIDDLE, Weight.LIGHT, Weight.HEAVY, Weight.LIGHT, Weight.MIDDLE,
	Weight.MIDDLE,
]
const CONTACT_MASS := [0.82, 1.0, 1.22]


static func name_for(driver: int) -> String:
	if driver < BUILTIN_COUNT:
		return BUILTIN_NAMES[clampi(driver, 0, BUILTIN_COUNT - 1)]
	return NAMES[clampi(driver - BUILTIN_COUNT, 0, NAMES.size() - 1)]


static func model_for(driver: int) -> PackedScene:
	return MODELS[driver - BUILTIN_COUNT] if driver >= BUILTIN_COUNT and driver < TOTAL else null


static func club_for(driver: int) -> String:
	return CLUBS[clampi(driver - BUILTIN_COUNT, 0, CLUBS.size() - 1)] if driver >= BUILTIN_COUNT else "Campus Circuit"


static func contact_mass_for(driver: int) -> float:
	return CONTACT_MASS[WEIGHTS[driver]]


static func weight_name_for(driver: int) -> String:
	return ["Lightweight", "Middleweight", "Heavyweight"][WEIGHTS[driver]]
