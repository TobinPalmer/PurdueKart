extends RefCounted
## Driver IDs are stored in local profiles and sent by LAN peers. Append new IDs.

const BUILTIN_COUNT := 6
const NAMES := [
	"Ellis Voss", "Mara Sato", "Inez Vale", "Dev Mishra", "Rowan Moss", "Asha Keene",
	"Beatrix Forge", "Omar Noor", "Tess Linden", "Finn Mercer", "Niki Batra", "Jun Park",
]
const CLUBS := [
	"Aviation", "Dive Team", "Rally Club", "Amateur Radio", "Trail Crew", "Flight Lab",
	"Foundry", "Observatory", "Botany Club", "Rescue Team", "Campus Radio", "Robotics Lab",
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
]
const BUILTIN_NAMES := ["Gold Rush", "Riptide", "Redline", "Afterglow", "Limewire", "Silver Arrow"]
const TOTAL := 18


static func name_for(driver: int) -> String:
	if driver < BUILTIN_COUNT:
		return BUILTIN_NAMES[clampi(driver, 0, BUILTIN_COUNT - 1)]
	return NAMES[clampi(driver - BUILTIN_COUNT, 0, NAMES.size() - 1)]


static func model_for(driver: int) -> PackedScene:
	return MODELS[driver - BUILTIN_COUNT] if driver >= BUILTIN_COUNT and driver < TOTAL else null


static func club_for(driver: int) -> String:
	return CLUBS[clampi(driver - BUILTIN_COUNT, 0, CLUBS.size() - 1)] if driver >= BUILTIN_COUNT else "Campus Circuit"
