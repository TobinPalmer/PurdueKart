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
	"Turbo Relay": [Role.BOOST_RELAY, 5],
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

# Repeated entries weight practical options. The lead pool favors keeping
# position, the chase pool favors passing, and the rear pool favors closing gaps.
const LEAD_POOL := [
	"Turbo", "Marker", "Grip", "Bank Shot", "Safety Flag", "Medallion",
	"Marker Trio", "Turbo", "Bell Burst", "Marker", "Return Disc", "Grip",
	"Time Charge", "Bank Shot", "Slipstream", "Decoy Pennant",
]
const CHASE_POOL := [
	"Slipstream", "Bank Trio", "Turbo Trio", "Route Finder", "Rally Volley",
	"Grip", "Chalk Cloud", "Turbo", "Time Charge", "Finder Trio",
	"Decoy Pennant", "Return Disc", "Track Hound", "Marker Trio",
	"Bank Shot", "Safety Flag", "Bell Burst",
]
const REAR_POOL := [
	"Turbo Trio", "Lead Signal", "Slipstream", "Turbo Relay", "Finder Trio",
	"Safety Flag", "Grid Surge", "Rally Volley", "Turbo Trio", "Pace Car",
	"Chalk Cloud", "Track Hound", "Pit Kit", "Route Finder", "Bell Burst",
	"Decoy Pennant", "Time Charge",
]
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

# The roles supply the same palette and cue for stacked versions of an item.
const EMPTY_PRESENTATION := ["", Color("#d4cbbd"), ""]
const PRESENTATION := {
	Role.BOOST: ["Burst of speed", Color("#79e8ff"), ">>"],
	Role.BOOST_RELAY: ["Chain short boosts", Color("#79e8ff"), ">>"],
	Role.SLIPSTREAM: ["Draft a rival ahead", Color("#79e8ff"), ">>"],
	Role.GRIP: ["Tighter cornering", Color("#aeea86"), "+"],
	Role.TRAP: ["Drop a trap behind you", Color("#aeea86"), "!"],
	Role.RICOCHET: ["Bounce a shot off the rails", Color("#ffae68"), "~"],
	Role.SEEKER: ["Send a glider after a rival", Color("#79e8ff"), ">"],
	Role.LEADER_SEEKER: ["Seek the race leader", Color("#ff786c"), "!"],
	Role.BLAST: ["Drop a timed blast", Color("#ffae68"), "*"],
	Role.AUTOPILOT: ["Auto-steer with a boost", Color("#79e8ff"), ">>"],
	Role.OBSCURE: ["Obscure rivals' view with dark smoke", Color("#c2bfce"), "..."],
	Role.GLOBAL_SLOW: ["Slow every rival", Color("#ffae68"), "*"],
	Role.IMMUNITY: ["Shield your kart", Color("#aeea86"), "+"],
	Role.RAPID_FIRE: ["Fire a straight shot", Color("#ffae68"), ">>"],
	Role.RETURN_THROW: ["Throw a returning disc", Color("#c3a9ff"), "~"],
	Role.BITE: ["Strike a nearby rival ahead", Color("#ff786c"), ">"],
	Role.SWEEP: ["Clear nearby hazards", Color("#81f4e6"), "O"],
	Role.KIT: ["Use a mixed kit of items", Color("#f3dbaf"), "+"],
	Role.TOKEN: ["Gain coins for more top speed", Color("#f3dbaf"), "+"],
	Role.STEAL: ["Steal a nearby rival's item", Color("#c3a9ff"), "<"],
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
	match item:
		"Chalk Cloud":
			return "Soot Cloud"
		"Decoy Pennant":
			return "Decoy Flag"
	return item


static func get_description(item: String) -> String:
	return PRESENTATION.get(get_role(item), EMPTY_PRESENTATION)[0]


static func get_tint(item: String) -> Color:
	return PRESENTATION.get(get_role(item), EMPTY_PRESENTATION)[1]


static func get_symbol(item: String) -> String:
	return PRESENTATION.get(get_role(item), EMPTY_PRESENTATION)[2]


## Return the effect for the next use of a Pit Kit, starting at index zero.
static func kit_item(charge_index: int) -> String:
	if charge_index < 0 or charge_index >= KIT_ITEMS.size():
		return ""
	return KIT_ITEMS[charge_index]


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
	var last := maxi(1, field_size)
	var relative_place := float(clampi(place, 1, last) - 1) / float(maxi(1, last - 1))
	if relative_place < 1.0 / 3.0:
		return LEAD_POOL
	if relative_place < 2.0 / 3.0:
		return CHASE_POOL
	return REAR_POOL
