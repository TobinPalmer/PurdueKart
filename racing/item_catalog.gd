extends RefCounted

enum Role {
	NONE,
	BOOST,
	BOOST_RELAY,
	SLIPSTREAM,
	GRIP,
	TRAP,
	RICOCHET,
	SEEKER,
	LEADER_SEEKER,
	BLAST,
	AUTOPILOT,
	OBSCURE,
	GLOBAL_SLOW,
	IMMUNITY,
	RAPID_FIRE,
	RETURN_THROW,
	BITE,
	SWEEP,
	KIT,
	TOKEN,
	STEAL,
	HOP,
}

const ITEMS := {
	"Turbo": [Role.BOOST, 1],
	"Turbo Trio": [Role.BOOST, 3],
	"Turbo Relay": [Role.BOOST_RELAY, 1],
	"Slipstream": [Role.SLIPSTREAM, 1],
	"Grip": [Role.GRIP, 1],
	"Marker": [Role.TRAP, 1],
	"Marker Trio": [Role.TRAP, 3],
	"Bank Shot": [Role.RICOCHET, 1],
	"Bank Trio": [Role.RICOCHET, 3],
	"Route Finder": [Role.SEEKER, 1],
	"Finder Trio": [Role.SEEKER, 3],
	"Lead Signal": [Role.LEADER_SEEKER, 1],
	"Time Charge": [Role.BLAST, 1],
	"Pace Car": [Role.AUTOPILOT, 1],
	"Chalk Cloud": [Role.OBSCURE, 1],
	"Grid Surge": [Role.GLOBAL_SLOW, 1],
	"Safety Flag": [Role.IMMUNITY, 1],
	"Rally Volley": [Role.RAPID_FIRE, 5],
	"Return Disc": [Role.RETURN_THROW, 3],
	"Track Hound": [Role.BITE, 1],
	"Bell Burst": [Role.SWEEP, 1],
	"Pit Kit": [Role.KIT, 8],
	"Medallion": [Role.TOKEN, 1],
	"Decoy Pennant": [Role.STEAL, 1],
	"Vault": [Role.HOP, 1],
}

# Repeated entries set the odds. The four race bands represent places 1–3,
# 4–6, 7–9, and 10–12 on a full grid. Give the back of the pack more ways
# to close gaps, with direct speed boosts more common than field-wide hits.
const FIRST_POOL := [
	"Medallion", "Medallion", "Medallion", "Medallion", "Medallion",
	"Medallion", "Medallion", "Medallion", "Medallion", "Medallion",
	"Marker", "Marker", "Marker", "Marker", "Marker", "Bank Shot", "Bank Shot", "Bank Shot",
	"Time Charge", "Bell Burst",
]
const LEAD_POOL := [
	"Medallion", "Medallion", "Medallion", "Medallion", "Medallion",
	"Medallion", "Medallion", "Medallion", "Marker", "Marker", "Marker", "Marker", "Marker Trio",
	"Bank Shot", "Bank Shot", "Bank Shot", "Time Charge", "Route Finder", "Turbo", "Bell Burst",
]
const PACK_POOL := [
	"Marker", "Marker Trio", "Bank Shot", "Bank Shot", "Bank Trio",
	"Turbo", "Turbo", "Turbo Trio", "Route Finder", "Route Finder", "Track Hound",
	"Route Finder", "Rally Volley", "Chalk Cloud", "Time Charge",
	"Return Disc", "Bell Burst", "Decoy Pennant", "Medallion", "Medallion",
]
const CHASE_POOL := [
	"Turbo Trio", "Turbo Trio", "Turbo Trio", "Turbo Relay", "Pace Car",
	"Lead Signal", "Turbo Trio", "Pit Kit", "Turbo", "Turbo",
	"Route Finder", "Finder Trio", "Finder Trio", "Bank Trio", "Rally Volley",
	"Track Hound", "Chalk Cloud", "Time Charge", "Return Disc", "Safety Flag",
]
const REAR_POOL := [
	"Turbo Trio", "Turbo Trio", "Turbo Trio", "Turbo Trio", "Turbo Relay",
	"Turbo Relay", "Turbo Relay", "Pace Car", "Pace Car", "Pace Car",
	"Lead Signal", "Grid Surge", "Pit Kit", "Safety Flag", "Safety Flag",
	"Finder Trio", "Rally Volley", "Track Hound", "Safety Flag", "Chalk Cloud",
]
const RACE_POOLS := [LEAD_POOL, PACK_POOL, CHASE_POOL, REAR_POOL]
const BATTLE_POOL := [
	"Bank Shot", "Marker", "Route Finder", "Vault", "Rally Volley",
	"Time Charge", "Safety Flag", "Marker Trio", "Bank Trio", "Return Disc",
	"Bell Burst", "Vault", "Finder Trio", "Track Hound", "Turbo", "Chalk Cloud",
	"Decoy Pennant", "Grid Surge", "Pit Kit",
]
const KIT_ITEMS := [
	"Marker", "Bank Shot", "Turbo", "Route Finder", "Medallion", "Time Charge",
	"Chalk Cloud", "Safety Flag",
]

# Internal IDs stay stable for item logic and LAN snapshots.
const DISPLAY_NAMES := {
	"Turbo": "Mushroom", "Turbo Trio": "Triple Mushrooms", "Turbo Relay": "Golden Mushroom",
	"Marker": "Banana", "Marker Trio": "Triple Bananas", "Bank Shot": "Green Shell",
	"Bank Trio": "Triple Green Shells", "Route Finder": "Red Shell", "Finder Trio": "Triple Red Shells",
	"Lead Signal": "Blue Shell", "Time Charge": "Bob-omb", "Pace Car": "Bullet Bill",
	"Chalk Cloud": "Blooper", "Grid Surge": "Lightning", "Safety Flag": "Super Star",
	"Rally Volley": "Fire Flower", "Return Disc": "Boomerang Flower", "Track Hound": "Piranha Plant",
	"Bell Burst": "Super Horn", "Pit Kit": "Crazy Eight", "Medallion": "Coin",
	"Decoy Pennant": "Boo", "Vault": "Feather",
}

# The roles supply the same palette and cue for stacked versions of an item.
const REAR_AIM_ROLES := [Role.RICOCHET, Role.SEEKER, Role.RAPID_FIRE, Role.RETURN_THROW]
const TRAILING_ROLES := [Role.TRAP, Role.RICOCHET, Role.SEEKER, Role.BLAST]
const TRAILING_RADIUS := 0.64
const USE_WINDOWS := {
	Role.BOOST_RELAY: 7.0,
	Role.RAPID_FIRE: 8.0,
	Role.RETURN_THROW: 10.0,
}
const EMPTY_PRESENTATION := ["", Color("#d4cbbd"), ""]
const PRESENTATION := {
	Role.BOOST: ["Burst of speed", Color("#79e8ff"), ">>"],
	Role.BOOST_RELAY: ["Press repeatedly for boosts before the timer runs out", Color("#79e8ff"), ">>"],
	Role.SLIPSTREAM: ["Draft a rival ahead", Color("#79e8ff"), ">>"],
	Role.GRIP: ["Tighter cornering", Color("#aeea86"), "+"],
	Role.TRAP: ["Drop a trap behind you", Color("#aeea86"), "!"],
	Role.RICOCHET: ["Bounce a shot off the rails", Color("#ffae68"), "~"],
	Role.SEEKER: ["Send a glider after a rival", Color("#79e8ff"), ">"],
	Role.LEADER_SEEKER: ["Strike the race leader from above", Color("#ff786c"), "!"],
	Role.BLAST: ["Drop a timed blast", Color("#ffae68"), "*"],
	Role.AUTOPILOT: ["Transform into a rocket, follow the course, and shove rivals aside", Color("#79e8ff"), ">>"],
	Role.OBSCURE: ["Obscure rivals' view with dark smoke", Color("#c2bfce"), "..."],
	Role.GLOBAL_SLOW: ["Slow every rival", Color("#ffae68"), "*"],
	Role.IMMUNITY: ["Race faster and avoid hits while the star lasts", Color("#aeea86"), "+"],
	Role.RAPID_FIRE: ["Fire straight shots before the timer runs out", Color("#ffae68"), ">>"],
	Role.RETURN_THROW: ["Throw returning discs before the timer runs out", Color("#c3a9ff"), "~"],
	Role.BITE: ["Boost with each bite and strike nearby rivals ahead", Color("#ff786c"), ">"],
	Role.SWEEP: ["Clear nearby hazards, including a descending Blue Shell", Color("#81f4e6"), "O"],
	Role.KIT: ["Use a mixed kit of items", Color("#f3dbaf"), "+"],
	Role.TOKEN: ["Gain coins for more top speed", Color("#f3dbaf"), "+"],
	Role.STEAL: ["Steal a rival's item and briefly avoid hits", Color("#c3a9ff"), "<"],
	Role.HOP: ["Hop over attacks", Color("#aeea86"), "^"],
}

static func get_role(item: String) -> Role:
	if not ITEMS.has(item):
		return Role.NONE
	return ITEMS[item][0]


static func get_charges(item: String) -> int:
	if not ITEMS.has(item):
		return 0
	return ITEMS[item][1]


static func get_display_name(item: String) -> String:
	return DISPLAY_NAMES.get(item, item)


static func get_description(item: String) -> String:
	var role := get_role(item)
	var description: String = PRESENTATION.get(role, EMPTY_PRESENTATION)[0]
	if role in TRAILING_ROLES:
		description += "\nHold Use Item to trail for defense"
	if item == "Turbo Trio":
		description += "\nHold Use Item to trail. A rival who touches one gets a boost."
	return description + "\nHold Look Behind to aim rearward" if role in REAR_AIM_ROLES else description


static func get_tint(item: String) -> Color:
	return PRESENTATION.get(get_role(item), EMPTY_PRESENTATION)[1]


static func get_symbol(item: String) -> String:
	return PRESENTATION.get(get_role(item), EMPTY_PRESENTATION)[2]


## Return the effect for the next use of a Pit Kit, starting at index zero.
static func kit_item(charge_index: int) -> String:
	if charge_index < 0 or charge_index >= KIT_ITEMS.size():
		return ""
	return KIT_ITEMS[charge_index]


static func active_role(item: String, charges: int) -> Role:
	var role := get_role(item)
	if role == Role.KIT:
		return get_role(kit_item(get_charges(item) - charges))
	return role


static func trailing_role(item: String, charges: int) -> Role:
	var role := active_role(item, charges)
	return role if charges > 0 and (role in TRAILING_ROLES or item == "Turbo Trio") else Role.NONE


static func trailing_count(item: String, charges: int) -> int:
	if trailing_role(item, charges) == Role.NONE:
		return 0
	return 1 if get_role(item) == Role.KIT else charges


static func trailing_offset(index: int, count: int) -> Vector3:
	var across := float(index) - float(count - 1) * 0.5
	if count == 1:
		return Vector3(0.0, 0.42, -2.28)
	return Vector3(across * 1.46, 0.68, -2.67 + absf(across) * 0.26)


## Call on the race authority. Use a stable event seed and driver ID, and
## increment the driver's draw index only when a pickup fills a slot.
static func roll(place: int, field_size: int, driver_id: int, draw_index: int, battle := false,
		event_seed := 0) -> String:
	var pool := BATTLE_POOL if battle else _race_pool(place, field_size)
	var size := pool.size()
	var draw := posmod(draw_index, size)
	if event_seed == 0:
		return pool[posmod(draw + posmod(driver_id, size) * 7, size)]

	var order := range(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([event_seed, driver_id, pool])
	for i in range(size - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var entry: int = order[i]
		order[i] = order[other]
		order[other] = entry
	return pool[order[draw]]


static func _race_pool(place: int, field_size: int) -> Array:
	var count := maxi(1, field_size)
	var rank := clampi(place, 1, count) - 1
	if rank == 0:
		return FIRST_POOL
	var relative_rank := float(rank) / maxi(1, count - 1)
	var band := mini(floori(relative_rank * RACE_POOLS.size()), RACE_POOLS.size() - 1)
	return RACE_POOLS[band]
