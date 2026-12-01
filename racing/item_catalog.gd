extends RefCounted

const RaceWeights := preload("res://racing/race_item_weights.gd")
const GAP_UNITS_PER_METRE := 20.0
const BULLET_ROLL_SCALE := 0.25
const BULLET_MAX_ODDS := 0.035
const MAX_BULLET_USERS := 3
const MAX_LIGHTNING_HOLDERS := 3
const REPEAT_COOLDOWNS := {"Chalk Cloud": 30.0, "Lead Signal": 30.0, "Grid Surge": 30.0, "Pit Kit": 30.0}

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
	Role.AUTOPILOT: ["Rocket to the next handoff point and shove rivals aside", Color("#79e8ff"), ">>"],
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


## The race authority seeds each successful draw independently. Battle keeps its
## separate deck. A pickup that cannot fill an inventory slot never spends a draw.
static func roll(place: int, field_size: int, driver_id: int, draw_index: int, battle := false,
		event_seed := 0, gap_metres := 0.0, elapsed := 0.0, held := "", ready_at := {}, field_exclusions: Array[String] = []) -> String:
	if battle:
		return _roll_battle(driver_id, draw_index, event_seed)
	var weights := race_weights(place, field_size, gap_metres, elapsed, held, ready_at, draw_index == 0, field_exclusions)
	var total := 0.0
	for weight in weights:
		total += weight
	if total <= 0.0:
		return "Medallion"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([event_seed, driver_id, draw_index])
	var target := rng.randf() * total
	var last := "Medallion"
	for index in weights.size():
		if weights[index] > 0.0:
			last = RaceWeights.ITEMS[index]
			target -= weights[index]
			if target <= 0.0:
				return last
	return last


static func race_weights(place: int, field_size: int, gap_metres: float, elapsed: float,
		held := "", ready_at := {}, first_pickup := false, field_exclusions: Array[String] = []) -> PackedFloat64Array:
	var group := _race_group(place, field_size)
	var distance := maxf(0.0, gap_metres) * GAP_UNITS_PER_METRE
	var bucket := 0
	if group != 0:
		for index in range(1, RaceWeights.GAP_THRESHOLDS.size()):
			if distance < RaceWeights.GAP_THRESHOLDS[index]:
				break
			bucket = index
	var weights := PackedFloat64Array(RaceWeights.WEIGHTS[group][bucket])
	var blocked: Array = RaceWeights.BLOCKED_PAIRS.get(held, [])
	var bullet := RaceWeights.ITEMS.find("Pace Car")
	var other_weight := 0.0
	for index in weights.size():
		var item: String = RaceWeights.ITEMS[index]
		if (first_pickup and index == bullet) or item in blocked or item in field_exclusions \
				or elapsed < maxf(RaceWeights.UNLOCK_SECONDS[index], ready_at.get(item, 0.0)):
			weights[index] = 0.0
		if index != bullet:
			other_weight += weights[index]
	# Cap the final probability after the other restrictions have removed weight.
	weights[bullet] = minf(weights[bullet] * BULLET_ROLL_SCALE,
		other_weight * BULLET_MAX_ODDS / (1.0 - BULLET_MAX_ODDS))
	return weights


## Inspect live inventories at the pickup so two boxes collected on the same
## tick cannot both claim the last available copy.
static func race_field_exclusions(karts: Array) -> Array[String]:
	var excluded: Array[String] = []
	var bullets := 0
	var lightning := 0
	var kit_reserves_blooper := false
	var blooper_charges := KIT_ITEMS.size() - KIT_ITEMS.find("Chalk Cloud")
	for kart in karts:
		if kart.finished:
			continue
		var held: String = kart.item_name
		var reserve: String = kart.reserve_item_name
		bullets += int(held == "Pace Car" or reserve == "Pace Car" or kart.item_autopilot > 0.0)
		lightning += int(held == "Grid Surge" or reserve == "Grid Surge")
		# A Crazy Eight reserves its Blooper until that charge is used.
		kit_reserves_blooper = kit_reserves_blooper or reserve == "Pit Kit" \
			or (held == "Pit Kit" and kart.item_charges >= blooper_charges)
	if kit_reserves_blooper:
		excluded.append("Chalk Cloud")
	if bullets >= MAX_BULLET_USERS:
		excluded.append("Pace Car")
	if lightning >= MAX_LIGHTNING_HOLDERS:
		excluded.append("Grid Surge")
	return excluded


static func _race_group(place: int, field_size: int) -> int:
	var count := clampi(field_size, 2, 12)
	var rank := clampi(place, 1, maxi(1, field_size))
	var starts: Array = RaceWeights.RANK_STARTS[count - 2]
	for group in range(starts.size() - 1, 0, -1):
		if starts[group] > 0 and rank >= starts[group]:
			return group
	return 0


static func _roll_battle(driver_id: int, draw_index: int, event_seed: int) -> String:
	var pool := BATTLE_POOL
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
