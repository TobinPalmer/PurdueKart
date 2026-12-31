extends RefCounted
## Chassis and paint IDs are saved locally and sent to the LAN host.

const TEAM_KART := -1
const TEAM_PAINT := 0
const TEAM_CHASSIS_COUNT := 6
const BOILERMAKER := TEAM_CHASSIS_COUNT
const NAMES := [
	"Standard Kart", "Pipe Frame", "P-Wing", "Mach 8", "Biddybuggy", "Circuit Special",
	"Boilermaker Xtra Special",
]
const TEAM_COLORS := [Color("#ffbd32"), Color("#38d8df"), Color("#fe605c"), Color("#9579ef"),
	Color("#9bdd6d"), Color("#e8e8e3"), Color("#ff8c44"), Color("#5b91f2"),
	Color("#f48fc7"), Color("#5dd498"), Color("#bd795c"), Color("#788291")]
const PAINT_NAMES := ["Team Paint", "Boiler Gold", "Coal Black", "Signal Red", "Track Teal", "Porcelain White"]
const PAINTS := [Color.TRANSPARENT, Color("#d6a743"), Color("#303238"), Color("#bb4638"), Color("#287e81"), Color("#e2dbc9")]
# Top speed, acceleration, steering, drift grip. A balanced setup uses 1.0.
const CHASSIS_STATS := [
	Vector4.ONE, # Standard Kart
	Vector4(0.97, 1.04, 1.04, 1.025), # Pipe Frame
	Vector4(1.025, 0.95, 0.99, 1.025), # P-Wing
	Vector4(1.00, 0.98, 0.99, 1.07), # Mach 8
	Vector4(0.96, 1.07, 1.07, 1.04), # Biddybuggy
	Vector4(1.04, 0.92, 0.97, 1.045), # Circuit Special
	Vector4(1.02, 0.98, 0.98, 1.06), # Boilermaker Xtra Special
]
const WEIGHT_STATS := [Vector4(0.985, 1.035, 1.02, 1.01), Vector4.ONE, Vector4(1.015, 0.965, 0.98, 0.99)]
## Asks a kart for the tire and rim set that belongs to its body.
const SIGNATURE_WHEEL := -1
## Each body's own wheel set, by body: 0 slick tires, 1 block tread, 2 turbine chevrons.
const WHEELS := [1, 2, 0, 2, 1, 0, 1]
const DriverRoster := preload("res://racing/driver_roster.gd")


static func valid_chassis(chassis: int) -> bool:
	return chassis >= TEAM_KART and chassis < NAMES.size()


static func valid_paint(paint: int) -> bool:
	return paint >= TEAM_PAINT and paint < PAINT_NAMES.size()


static func name_for(chassis: int) -> String:
	return "Team Kart" if chassis == TEAM_KART else NAMES[chassis]


static func paint_for(paint: int, fallback: Color) -> Color:
	return fallback if paint == TEAM_PAINT else PAINTS[paint]


## Team karts take turns through the six team bodies by grid slot.
static func body_for(chassis: int, grid: int) -> int:
	return posmod(grid, TEAM_CHASSIS_COUNT) if chassis == TEAM_KART else chassis


## The tire and rim set the kart's body wears, from [constant WHEELS].
static func wheel_for(chassis: int, grid: int) -> int:
	return WHEELS[body_for(chassis, grid)]


static func stats_for(chassis: int, driver: int) -> Vector4:
	if chassis == TEAM_KART:
		return Vector4.ONE
	if chassis == BOILERMAKER and driver == DriverRoster.PETE:
		return _best_stats()
	return CHASSIS_STATS[chassis] * WEIGHT_STATS[DriverRoster.WEIGHTS[driver]]


## Easter egg: Purdue Pete at the wheel of the Boilermaker Xtra Special matches the best
## any other pairing reaches in every driving stat at once. CPU karts never draw this pair.
static func _best_stats() -> Vector4:
	var best := Vector4.ONE
	for chassis: Vector4 in CHASSIS_STATS:
		for weight: Vector4 in WEIGHT_STATS:
			best = best.max(chassis * weight)
	return best
