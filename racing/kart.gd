extends Node3D

signal item_collected(item: String)
signal item_activated(item: String)
signal track_boosted

const LIGHTNING_DURATION := 4.5
const LIGHTNING_SCALE := 0.62

const SkidEffects = preload("res://racing/skid_effects.gd")
const ItemCatalog = preload("res://racing/item_catalog.gd")
const HeldItem := preload("res://racing/held_item.gd")
const AirborneVisual = preload("res://racing/airborne_visual.gd")
const KartMotion = preload("res://racing/kart_motion.gd")
const StarShader := preload("res://racing/star_rainbow.gdshader")
const SmokeShader := preload("res://racing/rocket_smoke.gdshader")
const DriverRoster = preload("res://racing/driver_roster.gd")
const KartCatalog := preload("res://racing/kart_catalog.gd")
const CourseRoute := preload("res://map/course_route.gd")
const BoostFlames := preload("res://racing/boost_flames.gd")
const ItemRules := preload("res://racing/item_rules.gd")
const DizzyStars := preload("res://racing/dizzy_stars.gd")
const SlipstreamWake := preload("res://racing/slipstream_wake.gd")
const CoinSpill := preload("res://racing/coin_spill.gd")
const DriverFit := preload("res://racing/driver_fit.gd")
const JoinedShadow := preload("res://racing/joined_shadow.gd")
const BODYWORK := [
	preload("res://art/karts/gold-rush.glb"),
	preload("res://art/karts/riptide.glb"),
	preload("res://art/karts/redline.glb"),
	preload("res://art/karts/afterglow.glb"),
	preload("res://art/karts/limewire.glb"),
	preload("res://art/karts/silver-arrow.glb"),
	preload("res://art/karts/boilermaker-xtra-special.glb"),
]
# Tires and rims for each wheel option, authored by art/karts/source/author_wheels.py.
const WHEELS := preload("res://art/karts/wheels.glb")
const TIRE_MESHES := ["TireSlick", "TireBlock", "TireTurbine"]
const RIM_MESHES := ["Rim0", "Rim1", "Rim2"]
# Rim offset from the wheel centre in tread units, where each lip covers its tire bead.
const RIM_FACE := [0.0763, 0.0782, 0.0798]
static var _wheel_meshes := {}
# Where each view last looked from.
static var view_points := PackedVector3Array()
# Which way each view last faced.
static var view_facings := PackedVector3Array()
## Arcade kart. Distances are in meters along a closed route.

const RACE_LAPS := 3
const RACE_GRID_SIZE := 12
const START_FRONT_DISTANCE := -1.5
const START_SLOTS_PER_ROW := 6
const START_SLOT_SPACING := 2.15
const START_ROW_SPACING := 11.1
const START_LANE_WIDTH := 3.05
const START_LANE_END := 20.0
const TOP_SPEED := 24.0
const MAX_COINS := 10
const COIN_SPEED := 0.12
const COIN_LOSS := 3
const COIN_LOSS_COOLDOWN := 0.45
const BOOST_SPEED := 32.0
const BULLET_SPEED := TOP_SPEED * 1.65
const BULLET_MAX_TIMER := 12.0
const BULLET_HANDOVER_DISTANCE := 18.0
const BULLET_IMPACT_RADIUS := 2.1
const PaceRocket := preload("res://racing/pace_rocket.gd")
const PICKUP_FRACTIONS := [0.28, 0.65]
const RACE_BODY_SCALE := 0.82
const TIRE_RADIUS := 0.326
const TIRE_INNER_RADIUS := 0.146
const TIRE_TREAD_CLEARANCE := 0.008
# Past this distance from every view a tyre probes the road once instead of three times.
# Its height then differs by less than a pixel.
const TIRE_DETAIL_RANGE := 60.0
# A kart this far behind every view animates once in UNSEEN_TICKS ticks, and catches up as soon as
# a view turns to it. Neither it nor its shadow reaches the picture from there.
const UNSEEN_RANGE := 45.0
const UNSEEN_TICKS := 3
const KART_RADIUS := 1.42
const RAIL_MARKER_DEPTH := 0.11
const MAX_SWEEP_STEP := 0.55
const CONTACT_HALF_WIDTH := 0.86
const CONTACT_HALF_LENGTH := 1.18
const CONTACT_CORNER_CUT := 0.32
const CONTACT_DURATION := 0.48
const SPIN_COAST_DRAG := 3.6
const SPIN_CONTROL_RETURN := 0.62
const SLIP_BRAKE_TIME := 0.18
const RAIL_STOP_THRESHOLD := 0.72
const RAIL_STOP_DURATION := 0.60
const MIN_HANDLING_SCALE := 0.6
const MAX_HANDLING_SCALE := 1.4
const STEERING_BASE_SCALE := 0.8
const STEER_RISE_RATE := 8.5
const STEER_RETURN_RATE := 13.5
const SLIPSTREAM_RANGE := 20.0
const DRAFT_RANGE := 17.0
const DRAFT_FULL_CHARGE_RANGE := 9.0
const DRAFT_NEAR_WIDTH := 1.4
const DRAFT_FAR_WIDTH := 2.55
const DRAFT_HEIGHT_RANGE := 1.8
const DRAFT_CHARGE_DECAY := 2.5
const DRAFT_MIN_SPEED := 10.0
const DRAFT_CHARGE_TIME := 0.75
const DRAFT_BOOST_TIME := 0.65
const SOOT_DURATION := 5.0
const SOOT_REHIT_INTERVAL := 12.0
## Boosting wipes ink this many times faster instead of clearing it at once.
const SOOT_BOOST_FADE := 4.0
## Seconds of ink a trick or a slow glider launch shakes off.
const SOOT_TRICK_WIPE := 1.5
const DRAFT_SPEED_KICK := 2.5
const DRAFT_PASS_HOLD := 0.45
const SLIPSTREAM_DURATION := 0.92
const ITEM_SEQUENCE := ["Turbo", "Slipstream", "Grip"]
## An item box's prize rolls through the roulette for as long as the HUD reel spins (RaceHud.ItemRing.SPIN_TIME),
## and the kart can't use or trail it until the reel lands.
const ITEM_ROULETTE_TIME: float = HeldItem.REVEAL_TIME
const DRIFT_TURN_SCALE := 0.82
const DRIFT_STEER_SCALE := 0.72
const DRIFT_STEER_BIAS := 0.34
const DRIFT_MIN_TURN := 0.16
const DRIFT_SLIP_ANGLE := 0.19
const DRIFT_MIN_SPEED := 10.0
const DRIFT_MIN_INPUT := 0.18
const DRIFT_VELOCITY_TURN_RATE := 1.14
enum BotSkill { ROOKIE, STANDARD, EXPERT }

const BOT_CATCHUP_ACCELERATION := 0.08
const BOT_LINE_ERROR := [0.42, 0.15, 0.0]
const BOT_DRIFT_ENTRY := [0.37, 0.24, 0.21]
const BOT_TRICK_HEIGHT := [0.92, 0.85, 0.55]
const BOT_TRICK_STEER := [0.15, 0.20, 0.32]

enum CourseDevice { BOOST, BOUNCE, GLIDER, HILL }
const AIR_GRAVITY := 19.0
const TRICK_DURATION := 0.55
const GLIDER_TRICK_BUFFER := 0.24
const GLIDER_TRICK_SPEED := 32.0
const GLIDER_TRICK_BOOST := 0.8
const LANDING_MOTION := 0.32
const LAUNCH_MOTION := 0.48
const FINISH_MOTION := 1.15
## A player's own finish acts out their result for FINISH_ACT_TIME seconds: the top
## three cheer, the middle of the field waves and the back of the field slumps.
enum FinishAct { WAVE, CHEER, SLUMP }
const FINISH_ACT_TIME := 3.0
## A driver picked in the garage pumps its fists for SELECT_ACT_TIME seconds and settles back: pass it as
## pose_finish_act()'s length while the age runs up to it.
const SELECT_ACT_TIME := 0.7
const TRICK_STYLE_SCALE := 0.125
const MOTION_PIVOT := Vector3(0.0, 0.55, 0.0)
const MIN_DRIFT_CHARGE := 0.42
const FULL_DRIFT_CHARGE := 0.95
## A long, clean slide keeps charging past orange into the pink third tier.
const MAX_DRIFT_CHARGE := 1.6
## Releasing a drift pays MINI_TURBO_PAYOUTS[tier] seconds of boost: tier 1 (blue) from MIN_DRIFT_CHARGE,
## tier 2 (orange) from FULL_DRIFT_CHARGE and tier 3 (pink) at MAX_DRIFT_CHARGE.
const MINI_TURBO_PAYOUTS: Array[float] = [0.0, 0.46, 1.0, 1.45]
const DRIFT_TINT := Color("#f3e9d2")
const READY_DRIFT_TINT := Color("#3d9bff")
const FULL_DRIFT_TINT := Color("#ff7a1f")
const ULTRA_DRIFT_TINT := Color("#ff3fc8")
## Visual-only drift entry: a short hop, a squash on touchdown, and the body yawed into the slide.
const DRIFT_HOP_TIME := 0.16
const DRIFT_HOP_HEIGHT := 0.27
const DRIFT_SQUASH_TIME := 0.12
const DRIFT_SQUASH := 0.06
const DRIFT_VISUAL_YAW := 0.35
const DRIFT_YAW_RATE := 14.0
## A drift released before its first boost tier eases the body yaw back at this slower rate,
## so a tap-drift settles over about 0.3 s. A charged release still snaps into its mini-turbo.
const DRIFT_YAW_RETURN := 7.0
## The driver acts out the whole drift. The helmet looks DRIFT_LOOK radians into the turn from the
## kart's nose, DRIFT_TWIST of it turned by the torso, which also leans DRIFT_LEAN inward while the
## chassis rolls DRIFT_ROLL further out. The act blends in at DRIFT_ACT_RATE per second and back
## out over DRIFT_ACT_OUT seconds.
const DRIFT_LOOK := 0.35
const DRIFT_TWIST := 0.15
const DRIFT_LEAN := 0.12
const DRIFT_ROLL := 0.06
const DRIFT_ACT_RATE := 10.0
const DRIFT_ACT_OUT := 0.2
## Through a drift the steering wheel turns DRIFT_WHEEL_TURN times the steer, against 0.62 on the
## road, and the front tyres turn DRIFT_COUNTER_STEER against the slide.
const DRIFT_WHEEL_TURN := 1.0
const DRIFT_COUNTER_STEER := 0.30
## Sliding right, the chase camera looks past the helmet at the prop hand, so that arm swings
## out wide by this pose offset (raise, out, roll) and holds the prop clear of the helmet.
const DRIFT_CARRY_SWING := Vector3(0.0, 0.7, 0.0)
## The chassis rolls out of a corner by this many radians per unit of corner load.
const CORNER_ROLL := 0.15
## A boost that starts this soon after a charged drift ends is its mini-turbo and wears the tier colour, as
## long as it is a mini-turbo payout with at most MINI_TURBO_MATCH seconds spent (a LAN guest sees it up to a
## snapshot late). Any other boost, such as an item Turbo used just after a drift, burns plain orange.
const MINI_TURBO_WINDOW := 0.15
const MINI_TURBO_MATCH := 0.05
## A fresh boost shoves the nose up by BOOST_SQUAT radians over BOOST_PUNCH_TIME.
const BOOST_PUNCH_TIME := 0.15
const BOOST_SQUAT := 0.06
## Shell-space exhaust tip on the left, used when the bodywork has no tip markers.
const EXHAUST_TIP := Vector3(0.23, 0.402, -1.235)
## Visual-only item hit reactions, played from the replicated impact cue. A launching hit
## throws the kart up for its air time (s) and peak rise (m) while it turns whole forward
## flips and barrel rolls, then it squashes on landing. The big blasts throw it highest.
const HIT_LAUNCHES := {
	ItemRules.KIND.RICOCHET: Vector4(0.8, 0.85, 1.0, 0.0),
	ItemRules.KIND.FORWARD_SEEKER: Vector4(0.8, 0.85, 1.0, 0.0),
	ItemRules.KIND.LEADER_SEEKER: Vector4(1.4, 2.6, 1.0, 0.0),
	ItemRules.KIND.TIMED_BLAST: Vector4(1.2, 2.0, 1.0, 0.0),
	ItemRules.KIND.RADIUS_SWEEP: Vector4(0.82, 0.85, 0.0, 1.0),
	ItemRules.KIND.RETURN_DISC: Vector4(0.78, 0.8, 0.0, 1.0),
}
const HIT_LAND_TIME := 0.26
const HIT_LAND_SQUASH := 0.16
## A spin-out hit turns the kart flat through whole turns, most of them early, over a small hop:
## spin time (s), turns, hop (m) and hop time (s). A banana spins longest and hops highest, a
## fireball spins the kart out a little quicker, and a lightning strike turns it once as it shrinks.
const HIT_SPINS := {
	ItemRules.KIND.TRAP: Vector4(0.9, 2.0, 0.30, 0.40),
	ItemRules.KIND.STRAIGHT: Vector4(0.8, 2.0, 0.20, 0.33),
	ItemRules.Field.LIGHTNING_HIT: Vector4(0.6, 1.0, 0.20, 0.33),
}
## Stars circle the driver's head for DIZZY_TIME from a landing, or from halfway through a spin.
const SPIN_DIZZY_AT := 0.5
const DIZZY_TIME := 0.85
## The ring of stars circles this far over the top of the driver's head, so the lowest star points clear it as
## they bob.
const DIZZY_HEAD_CLEARANCE := 0.13
## Pennant Survival flies one pennant per shield left, on a whip mast behind the seat and opposite the carry arm.
## They are sized to count at a glance: about 36x24 px each from the chase camera at 720p (narrower when a hard
## turn shows them edge on), and about 10 px long on a rival 25 m away, less when it is straight ahead.
const PENNANTS := 3
const PENNANT_MAST := Vector3(-0.17, 0.62, -0.72)
const PENNANT_MAST_HEIGHT := 1.35
const PENNANT_HEIGHTS: Array[float] = [0.80, 1.02, 1.24]
const PENNANT_LENGTH := 0.55
const PENNANT_ROOT := 0.22
## Pennants stream back and out from the mast, so the chase camera sees their faces rather than their edges.
const PENNANT_SWEEP := 0.9
const PENNANT_TEAR_TIME := 0.6
## Hoist band tones: each paint takes whichever stands out more from it.
const PENNANT_DARK := Color("#232838")
const PENNANT_LIGHT := Color("#fff3da")
## The hit that takes a kart's last shield puts it out of the battle at once, but it stays in view and coasts
## undriven through its hit, stars and all, for KNOCKOUT_COAST seconds of real time. Then it pops and shrinks away
## into a puff of smoke over KNOCKOUT_POOF and hides, and the smoke billows on until KNOCKOUT_SMOKE_TIME.
const KNOCKOUT_COAST := 1.2
const KNOCKOUT_POOF := 0.3
const KNOCKOUT_SMOKE := Color("#bdbab4")
const KNOCKOUT_SMOKE_TIME := 0.7

static var _unit_sphere: SphereMesh
static var _star_material: ShaderMaterial
# Tori by inner and outer radius, and the steering-wheel parts every kart shares.
static var _ring_meshes: Dictionary[Vector2, TorusMesh] = {}
static var _wheel_trim_mesh: ArrayMesh
static var _wheel_badge_mesh: CylinderMesh
static var _wheel_grip_material: StandardMaterial3D
# Pennant cloth by paint, with the mast and the cloth material every kart shares.
static var _pennant_meshes: Dictionary[Color, ArrayMesh] = {}
static var _pennant_mast_mesh: ArrayMesh
static var _pennant_cloth: StandardMaterial3D
# The puff every knocked-out kart vanishes into.
static var _knockout_quad: QuadMesh

var _held_item: Node3D
var _star_original_materials: Dictionary[MeshInstance3D, Material] = {}
var handling := Vector3.ONE  # Steering turns, drift turns, and drift speed retention.
var road_half_width := 4.75
var speed := 0.0
var lap := 1
var progress := 0.0
var finished := false
## Set with finished by the hit that knocks a kart out of a battle. knockout_time counts the real seconds since,
## while the kart plays out its knockout beat.
# Battles run offline only; a LAN battle would need to replicate knocked_out and knockout_time.
var knocked_out := false
var knockout_time := 0.0
## Set by main.gd's hold on a battle won by a knockout: no one drives the winner, which coasts on with no input,
## items or slide while the last kart's knockout beat plays out.
var coasting := false
var item_name := ""
var reserve_item_name := ""
var item_charges := 0
var item_trailed := false
var _item_hold_claimed := false
## Seconds of real time left on the roulette of an item that just rolled into the hand, from an item box or a
## steal. It counts down with the wall clock, as the HUD reel does, and blocks using or trailing that item until
## it lands.
var item_roulette := 0.0
var ranked_items := false
var pickup_place := 1
var pickup_field_size := 6
var pickup_seed := 0
var pickup_gap := 0.0
var pickup_elapsed := 0.0
var pickup_item_ready_at: Dictionary = {}
var pickup_field: Array = []
var battle_mode := false
var battle_collect_tokens := false
var item_requested := false
var item_guard := 0.0
var item_use_time := 0.0
var star_time := 0.0
var lightning_time := 0.0
var _lightning_scale := 1.0
var mushroom_used := false
var plant_time := 0.0
var plant_bite_cooldown := 0.0
var item_obscured := 0.0
var _soot_rehit_timer := 0.0
var item_stagger := 0.0
var spinout_duration := 0.0
var _spinout_remaining := 0.0
var _slip_brake_rate := 0.0
var _stop_on_hit := false
var item_autopilot := 0.0
var bullet_exits := PackedFloat64Array([0.0, 0.25, 0.50, 0.75])
var _bullet_exit_progress := 0.0
var _bullet_moved := false
var _bullet_hits: Dictionary[int, bool] = {}
var _pace_rocket: Node3D
var item_hop := 0.0
var item_cooldown := 0.0
var coins := 0
var _coin_loss_timer := 0.0
var pickups_enabled := true
var pickup_fractions := PICKUP_FRACTIONS
## A stretch where traffic takes up the left lane: its first and last lap distance, or -1 for none.
## CPU drivers move over CLOSED_LANE_NOTICE metres ahead of it.
var closed_lane := Vector2(-1.0, -1.0)
var boost_time := 0.0
var lap_time := 0.0
var best_lap := 0.0
var last_lap := 0.0
var total_time := 0.0
var heading := 0.0
var drifting := false
var drift_charge := 0.0
const CLOSED_LANE_NOTICE := 30.0
## How far left of the centre line a CPU driver aims past a closed lane, in metres.
const CLOSED_LANE_LIMIT := -0.35
## CPU drivers stop charging at the orange tier for now, so their drift payouts and pace stay as tuned.
var bot_drift_cap := FULL_DRIFT_CHARGE
var on_road := true
var wall_impact := 0.0
var slipstream_target := -1
var slipstream_time := 0.0
var draft_target := -1
var draft_charge := 0.0
var _draft_pass_time := 0.0

var _route: PackedVector3Array
var _distances := PackedFloat32Array()
# The route heading at `progress`, which every nearby bot asks for each step.
var _heading_progress := NAN
var _progress_heading := 0.0
var _length := 0.0
var _course_widths := PackedFloat32Array()
var _course_devices: Array[Vector2i] = []
var _course_banks := PackedFloat32Array()
var _lane_boosts: Dictionary = {}
var _magnetic_cooldown := 0.0
var _glide_span := 40.0
var _glide_start := 0.0
var _air_height := 0.0
var _air_velocity := 0.0
var _gliding := false
var _tricked := false
var _trick_failed := false
var _trick_pose := 0.0
var _trick_style := 0
var _trick_sequences := Vector2i.ZERO
var _glider_trick_buffer := 0.0
var _last_device := -1
var _air_visual: Node3D
var _grade_pitch := 0.0
var _bot := false
var bot_skill: BotSkill = BotSkill.STANDARD
var _bot_catchup := 0.0
var _grid := 0
var _bot_lane := 0
var _start_lane := 0
var _start_offset := 0.0
var _bot_offset := 0.0
var _drift_sign := 0.0
var _travel_heading := 0.0
var _steer_response := 0.0
var _contact_velocity := Vector3.ZERO
var _contact_hit := Vector4.ZERO
var launch_bog_time := 0.0
var _grip_time := 0.0
var _draft_drag_time := 0.0
var _slipstream_requested := false
var _last_pickup := -1
var _item_count := 0
var _recovery_progress := 0.0
var _shell: Node3D
var _wheel_rig: Node3D
var _driver: Node3D
var _wheel_arm: Node3D
var _carry_arm: Node3D
var _carry_socket: Node3D
var _driver_model := 0
var _driver_materials: Array[Material] = []
var _helmet: Node3D
# Mounted rest poses; driver acting is layered on top so rigs can move their joints.
var _driver_rest := Transform3D.IDENTITY
var _helmet_rest := Transform3D.IDENTITY
var _wheel_arm_rest := Basis.IDENTITY
var _carry_arm_rest := Basis.IDENTITY
var _head_turn := 0.0
var _wheel_arm_pose := Vector3.ZERO
var _carry_arm_pose := Vector3.ZERO
## The cheer, wave, flail and head turn fitted to the mounted rig's head and reach. It is solved on a worker
## thread after the mount, and _fitted() waits for it.
var _fit: DriverFit = DriverFit.new()
var _steering_wheel: Node3D
var _pennant_mast: MeshInstance3D
var _pennant_flags: MultiMeshInstance3D
var _pennant_count := 0
var _visual_heading := 0.0
var _visual_age := 0.0
var _visual_airborne := false
var _visual_speed := 0.0
var _visual_height := 0.0
var _fall_speed := 0.0
var _corner_load := 0.0
var _longitudinal_load := 0.0
var _shoulder_load := 0.0
var _landing_load := 0.0
var _axle_attitude := Vector2.ZERO
var _visual_started := false
var _visual_finished := false
var _landing_motion := 0.0
var _launch_motion := 0.0
var _finish_motion := 0.0
var _finish_length := FINISH_MOTION
var _finish_act := FinishAct.WAVE
var _contact_shell := Transform3D.IDENTITY
var _contact_yaw := 0.0
var _contact_roll := 0.0
var _driver_steer_roll := 0.0
var _drift_visual := false
var _drift_side := 0.0
var _drift_tier := 0
var _drift_hop := 0.0
var _drift_squash := 0.0
var _drift_yaw := 0.0
var _drift_yaw_rate := DRIFT_YAW_RATE
## The driver's drift act, from -1 (sliding right) to 1 (sliding left).
var _drift_act := 0.0
var _flames: BoostFlames
var _flame_boost := 0.0
var _release_window := 0.0
var _boost_punch := 0.0
## The item kind whose hit reaction is playing (a lightning strike is -3), or -1 for none.
var _hit_kind := -1
var _hit_age := 0.0
var _hit_shell := 0
var _hit_side := 1.0
var _hit_launch := Vector4.ZERO
var _hit_spin := Vector4.ZERO
var _hit_touchdown := false
var _dizzy: DizzyStars
var _dizzy_time := 0.0
## How far the ring of stars sits over the helmet joint, set from the mounted head's height.
var _dizzy_lift := 0.38
var _tires: Array[Node3D] = []
# Time since the last pose, while no view can see the kart.
var _unseen_time := 0.0
var _wheel_probe := PhysicsRayQueryParameters3D.new()
var _steering: Array[Node3D] = []
var _boost_flames: Array[MeshInstance3D] = []
var _skids: Node3D
var _draft_streaks: Array[Node3D] = []
## The draft charge and animation clock the slipstream wake last saw, to spot the draft boost firing.
var _wake_charge := 0.0
var _wake_clock := 0.0
var _wheel_model := 0
var _wheel_choice := KartCatalog.SIGNATURE_WHEEL
var _chassis := KartCatalog.TEAM_KART
var _chassis_color := Color.WHITE
var _chassis_stats := Vector4.ONE


## [param _body_model] is accepted for older callers and ignored; body variants come from the chassis.
## [param wheel_model] picks a tire and rim set; [constant KartCatalog.SIGNATURE_WHEEL] fits the body's own.
func setup(route: PackedVector3Array, grid: int, color: Color, bot: bool, _body_model := 0,
		wheel_model := KartCatalog.SIGNATURE_WHEEL, driver_model := -1, chassis := KartCatalog.TEAM_KART) -> void:
	_route = route.duplicate()
	if _route.size() > 2 and _route[0].distance_to(_route[-1]) < 0.01:
		_route.resize(_route.size() - 1)
	assert(_route.size() >= 3, "Kart route must contain at least three points.")
	_distances.clear()
	_heading_progress = NAN
	_distances.append(0.0)
	for i in _route.size():
		var a := _route[i]
		var b := _route[(i + 1) % _route.size()]
		_distances.append(_distances[-1] + Vector2(b.x - a.x, b.z - a.z).length())
	_length = _distances[-1]
	_course_widths.clear()
	_course_devices.clear()
	_course_banks.clear()
	_lane_boosts.clear()
	_magnetic_cooldown = 0.0
	_last_device = -1
	_grade_pitch = 0.0
	_clear_flight()
	_trick_sequences = Vector2i.ZERO
	_visual_started = false
	_visual_finished = false
	_finish_motion = 0.0
	_grid = grid
	_bot = bot
	bot_skill = BotSkill.STANDARD
	_bot_catchup = 0.0
	_driver_model = driver_model if driver_model >= 0 and driver_model < DriverRoster.TOTAL else posmod(grid, DriverRoster.BUILTIN_COUNT)
	_chassis = chassis if KartCatalog.valid_chassis(chassis) else KartCatalog.TEAM_KART
	_chassis_stats = KartCatalog.stats_for(_chassis, _driver_model)
	_wheel_choice = clampi(wheel_model, KartCatalog.SIGNATURE_WHEEL, TIRE_MESHES.size() - 1)
	_bot_lane = _preferred_bot_lane()
	_start_lane = _bot_lane
	_bot_offset = _bot_lane * 1.5
	_start_offset = _bot_offset
	speed = 0.0
	lap = 1
	finished = false
	knocked_out = false
	knockout_time = 0.0
	coasting = false
	item_name = ""
	reserve_item_name = ""
	item_charges = 0
	item_trailed = false
	_item_hold_claimed = false
	item_roulette = 0.0
	item_requested = false
	item_guard = 0.0
	item_use_time = 0.0
	star_time = 0.0
	lightning_time = 0.0
	_lightning_scale = 1.0
	mushroom_used = false
	plant_time = 0.0
	plant_bite_cooldown = 0.0
	item_obscured = 0.0
	_soot_rehit_timer = 0.0
	item_stagger = 0.0
	_stop_on_hit = false
	apply_spinout_snapshot(0.0, 0.0)
	item_autopilot = 0.0
	_bullet_exit_progress = 0.0
	bullet_exits = PackedFloat64Array([0.0, 0.25, 0.50, 0.75])
	_bullet_moved = false
	_bullet_hits.clear()
	item_hop = 0.0
	item_cooldown = 0.0
	coins = 0
	_coin_loss_timer = 0.0
	pickups_enabled = true
	pickup_fractions = PICKUP_FRACTIONS
	boost_time = 0.0
	lap_time = 0.0
	best_lap = 0.0
	last_lap = 0.0
	total_time = 0.0
	drifting = false
	on_road = true
	wall_impact = 0.0
	slipstream_target = -1
	slipstream_time = 0.0
	draft_target = -1
	draft_charge = 0.0
	_draft_pass_time = 0.0
	_grip_time = 0.0
	_draft_drag_time = 0.0
	_slipstream_requested = false
	_last_pickup = -1
	_item_count = 0
	drift_charge = 0.0
	_drift_sign = 0.0
	_drift_act = 0.0
	_steer_response = 0.0
	_contact_velocity = Vector3.ZERO
	_contact_hit = Vector4.ZERO
	launch_bog_time = 0.0
	_recovery_progress = -1.5 - floorf(grid * 0.5) * 3.6
	progress = _recovery_progress
	_place_on_route(progress, _bot_offset)
	_pennant_count = 0
	_build_body(color)


func place_on_starting_grid(slot: int) -> void:
	# Each row steps diagonally across the straight, opening six lines off the grid.
	var column := slot % START_SLOTS_PER_ROW
	var row := floori(float(slot) / START_SLOTS_PER_ROW)
	progress = START_FRONT_DISTANCE - row * START_ROW_SPACING - column * START_SLOT_SPACING
	var across := 1.0 - 2.0 * float(column) / (START_SLOTS_PER_ROW - 1)
	_start_lane = roundi(across)
	_bot_lane = _start_lane
	_recovery_progress = progress
	_start_offset = across * minf(START_LANE_WIDTH, _corridor_radius(progress) * 0.92)
	_bot_offset = _start_offset
	_place_on_route(progress, _bot_offset)


func get_route_length() -> float:
	return _length


func configure_course(widths: PackedFloat32Array, devices: Array[Vector2i], landing_sample := -1,
		fallback_glide_span := 40.0, banks := PackedFloat32Array(), lane_boosts := {}) -> void:
	if widths.size() >= _route.size():
		_course_widths = widths.duplicate()
	_course_devices = devices.duplicate()
	_course_banks = banks.duplicate() if banks.size() == _route.size() else PackedFloat32Array()
	_lane_boosts = lane_boosts.duplicate()
	_glide_span = maxf(1.0, fallback_glide_span)
	if landing_sample > 0 and landing_sample < _route.size():
		for device in _course_devices:
			if device.y == CourseDevice.GLIDER and device.x < landing_sample:
				_glide_span = maxf(1.0, _distances[landing_sample] - _device_distance(device.x))
				break


func airborne_snapshot() -> Vector3:
	# Keep the gliding bit readable by existing clients and send the style in its fraction.
	var style := float(_trick_style) * TRICK_STYLE_SCALE if _trick_pose > 0.0 else 0.0
	return Vector3(float(_gliding) + style, _air_height, _trick_pose)


func apply_airborne_snapshot(snapshot: Vector3) -> void:
	_gliding = snapshot.x > 0.5
	_air_height = maxf(0.0, snapshot.y)
	_trick_pose = clampf(snapshot.z, 0.0, TRICK_DURATION)
	_trick_style = clampi(roundi((snapshot.x - float(_gliding)) / TRICK_STYLE_SCALE), 0, KartMotion.GROUND.size() - 1)


func sample_route(distance: float) -> Vector3:
	var wrapped := fposmod(distance, _length)
	var i := _segment_at(wrapped)
	var width := _distances[i + 1] - _distances[i]
	var ratio := (wrapped - _distances[i]) / maxf(width, 0.0001)
	return _route[i].lerp(_route[(i + 1) % _route.size()], ratio)


## Takes an item box's prize. A prize that goes into the empty hand rolls through the roulette first
## (ITEM_ROULETTE_TIME), and one that goes to the reserve leaves the item in hand ready to use.
func give_item() -> bool:
	if finished or not reserve_item_name.is_empty():
		return false
	var into_hand := item_name.is_empty()
	var item: String = ITEM_SEQUENCE[(_item_count + _grid) % ITEM_SEQUENCE.size()]
	if ranked_items:
		var exclusions: Array[String] = []
		if not battle_mode:
			exclusions = ItemCatalog.race_field_exclusions(pickup_field)
		item = ItemCatalog.roll(pickup_place, pickup_field_size, _grid, _item_count, battle_mode, pickup_seed,
			pickup_gap, pickup_elapsed, item_name, pickup_item_ready_at, exclusions)
	if not store_item(item):
		return false
	if into_hand:
		item_roulette = ITEM_ROULETTE_TIME
	_item_count += 1
	item_collected.emit(item)
	return true


## Puts an item in the hand, or in the reserve when the hand is full, ready to use without a roulette, as the
## Time Trial's starting Turbos are. Returns false when both slots are full.
func store_item(item: String) -> bool:
	if finished or item.is_empty() or not reserve_item_name.is_empty():
		return false
	if item_name.is_empty():
		item_name = item
		item_charges = ItemCatalog.get_charges(item)
	else:
		reserve_item_name = item
	return true


func consume_item() -> void:
	item_trailed = false
	item_name = reserve_item_name
	reserve_item_name = ""
	item_charges = ItemCatalog.get_charges(item_name)
	item_use_time = 0.0
	# The reserve slides into the hand without a reel, so it is ready at once.
	item_roulette = 0.0


func use_item_charge() -> void:
	if item_charges > 1:
		item_charges -= 1
	else:
		consume_item()


## Turns a driver's item button into a use. A press uses the item in hand, and holding the button trails a
## trailable item until letting go throws it. While a new item's roulette rolls, presses are dropped rather than
## saved for the landing, and nothing trails. A button still held as the reel lands trails a trailable item, and
## letting go throws it as from any trail; any other item still needs a fresh press.
func update_item_input(pressed: bool, held: bool) -> bool:
	if pressed or not held:
		_item_hold_claimed = false
	if item_autopilot > 0.0 or item_roulette > 0.0:
		return false
	if item_trailed:
		if held:
			return false
		item_trailed = false
		return true
	if held and not _item_hold_claimed and ItemCatalog.trailing_role(item_name, item_charges) != ItemCatalog.Role.NONE:
		_item_hold_claimed = true
		item_trailed = true
		return false
	if held and pressed and not item_name.is_empty():
		_item_hold_claimed = true
	return pressed


func trail_item_count() -> int:
	return ItemCatalog.trailing_count(item_name, item_charges) if item_trailed and not finished else 0


func consume_trailed_item() -> int:
	if trail_item_count() == 0:
		return ItemCatalog.Role.NONE
	var role := ItemCatalog.trailing_role(item_name, item_charges)
	if ItemCatalog.get_role(item_name) == ItemCatalog.Role.KIT:
		item_trailed = false
	use_item_charge()
	return role


func item_timers_snapshot() -> Vector4:
	return Vector4(item_use_time, star_time, plant_time, item_autopilot)


func apply_item_timers_snapshot(timers: Vector4) -> void:
	item_use_time = timers.x
	star_time = timers.y
	plant_time = timers.z
	item_autopilot = clampf(timers.w, 0.0, BULLET_MAX_TIMER)
	_sync_bullet_visual(0.0)


func start_bullet_bill() -> void:
	var distance := _length
	for fraction in bullet_exits:
		var ahead := fposmod(fraction * _length - progress, _length)
		if ahead > 0.001:
			distance = minf(distance, ahead)
	_bullet_exit_progress = minf(progress + distance, RACE_LAPS * _length)
	item_autopilot = clampf(distance / BULLET_SPEED, 0.001, BULLET_MAX_TIMER)
	_bullet_hits.clear()
	item_guard = maxf(item_guard, 0.18)
	item_obscured = 0.0
	lightning_time = 0.0
	item_stagger = 0.0
	_stop_on_hit = false
	apply_spinout_snapshot(0.0, 0.0)
	item_hop = 0.0
	item_trailed = false
	_slipstream_requested = false
	boost_time = 0.0
	drifting = false
	drift_charge = 0.0
	_steer_response = 0.0
	_contact_velocity = Vector3.ZERO
	_contact_hit = Vector4.ZERO
	_trick_pose = 0.0
	_trick_failed = _airborne()
	_sync_bullet_visual(0.0)


func add_coins(amount: int) -> void:
	coins = mini(coins + amount, 5 if battle_mode else MAX_COINS)


func lose_coins() -> void:
	if battle_mode or coins <= 0 or _coin_loss_timer > 0.0:
		return
	coins = maxi(0, coins - COIN_LOSS)
	_coin_loss_timer = COIN_LOSS_COOLDOWN


func receive_soot() -> void:
	if finished or item_guard > 0.0 or boost_time > 0.0 or _soot_rehit_timer > 0.0:
		return
	item_obscured = SOOT_DURATION
	_soot_rehit_timer = SOOT_REHIT_INTERVAL


func receive_item_hit(duration: float, speed_scale: float, spins := false, interrupt_recovery := false,
		ease_speed_loss := false) -> bool:
	if item_guard > 0.0:
		return false
	return _receive_hit(duration, speed_scale, false, spins, interrupt_recovery, ease_speed_loss)


func receive_obstacle_hit(duration: float) -> bool:
	if item_autopilot > 0.0:
		return false
	return _receive_hit(duration, 0.0, true, false, _spinout_remaining > 0.0)


func _receive_hit(duration: float, speed_scale: float, stops: bool, spins: bool, interrupt_recovery := false,
		ease_speed_loss := false) -> bool:
	if finished or (item_stagger > 0.0 and not interrupt_recovery) or duration <= 0.0:
		return false
	if stops and _gliding:
		# A stopped kart cannot cross the flight gap. Return to the launch side.
		_recover()
	item_stagger = duration
	_stop_on_hit = stops
	apply_spinout_snapshot(duration, duration if spins else 0.0)
	draft_target = -1
	draft_charge = 0.0
	_draft_pass_time = 0.0
	lose_coins()
	_slip_brake_rate = absf(speed) * (1.0 - speed_scale) / SLIP_BRAKE_TIME if ease_speed_loss else 0.0
	if not ease_speed_loss:
		speed = 0.0 if stops else speed * speed_scale
	if stops:
		_contact_velocity = Vector3.ZERO
	if stops or spins:
		_steer_response = 0.0
	if spins:
		heading = _travel_heading
	boost_time = 0.0
	item_autopilot = 0.0
	item_requested = false
	drift_charge = 0.0
	drifting = false
	_slipstream_requested = false
	_trick_failed = _airborne()
	_trick_pose = 0.0
	_glider_trick_buffer = 0.0
	_begin_contact_reaction(Vector2(0.35 if _grid % 2 == 0 else -0.35, -0.9), 0.82)
	return true


func apply_spinout_snapshot(remaining: float, duration: float) -> void:
	spinout_duration = maxf(0.0, duration)
	_spinout_remaining = clampf(remaining, 0.0, spinout_duration)
	if _spinout_remaining <= 0.0:
		_slip_brake_rate = 0.0


func _spinout_phase() -> float:
	return 1.0 - _spinout_remaining / spinout_duration if spinout_duration > 0.0 else 1.0


func _stopped_by_hit() -> bool:
	return item_stagger > 0.0 and _stop_on_hit


func get_contact_snapshot() -> Vector4:
	return _contact_hit


func apply_contact_snapshot(hit: Vector4) -> void:
	if hit.is_finite():
		var axis := Vector2(hit.x, hit.y).limit_length()
		_contact_hit = Vector4(axis.x, axis.y, clampf(hit.z, 0.0, 1.0), clampf(hit.w, 0.0, CONTACT_DURATION))


func animate_remote(dt: float, moving := true) -> void:
	if moving:
		_spinout_remaining = maxf(0.0, _spinout_remaining - dt)
	var turn := angle_difference(_visual_heading, heading) / maxf(dt * 1.8, 0.001)
	# Guests never see the drift direction, but a slide always turns toward its side.
	if drifting and _drift_side == 0.0 and absf(turn) > 0.05:
		_drift_side = signf(turn)
	_advance_contact_reaction(dt)
	_trick_pose = maxf(0.0, _trick_pose - dt)
	_animate(dt, clampf(turn, -1.0, 1.0), moving)


func animate_stopped(dt: float, rev := 0.0) -> void:
	_trick_pose = maxf(0.0, _trick_pose - dt)
	_advance_contact_reaction(dt)
	_animate(dt, 0.0, false, rev)


## Acts out a player's result as their kart crosses the line, in place of the short
## wave other finished humans give: places 1-3 pump both fists with the head thrown
## back, the middle of the field waves, and the back of the [param field] hangs its
## head and slumps. Presentation only; battles act nothing out.
func play_finish_reaction(place: int, field: int) -> void:
	if battle_mode:
		return
	_finish_act = FinishAct.CHEER if place <= 3 \
		else (FinishAct.WAVE if place <= maxi(6, ceili(field * 0.5)) else FinishAct.SLUMP)
	_visual_finished = true
	_finish_length = FINISH_ACT_TIME
	_finish_motion = FINISH_ACT_TIME


## Holds the driver still in its finish [param act] [param age] seconds in, as the race shows it, for
## portraits and menus: the cheer and the wave fitted to this rig, with no easing from the last frame.
## A shorter [param length] plays a quicker act, such as the garage's SELECT_ACT_TIME cheer, and from
## [param length] seconds on the driver is back at rest. The first pose after a new rig mounts waits
## for its fit; a menu that shouldn't wait can start the act once acting_ready().
func pose_finish_act(act: FinishAct, age: float, length := FINISH_ACT_TIME) -> void:
	if not is_instance_valid(_driver):
		return
	_finish_act = act
	_finish_length = length
	_finish_motion = clampf(length - age, 0.0, length)
	var body := _finish_pose()
	_driver.transform = Transform3D(_driver_rest.basis * Basis.from_euler(Vector3(body[4], 0.0, body[5])),
		_driver_rest.origin)
	_helmet.transform = Transform3D(_helmet_rest.basis * Basis.from_euler(_finish_head()), _helmet_rest.origin)
	var arms := _finish_arms(age, _finish_reach(), Vector3.ZERO, Vector3.ZERO)
	_wheel_arm_pose = arms[0]
	_carry_arm_pose = arms[1]
	_wheel_arm.basis = _wheel_arm_rest * Basis.from_euler(arms[0] + arms[2])
	_carry_arm.basis = _carry_arm_rest * Basis.from_euler(arms[1] + arms[3])


## How far the driver's head can turn toward [param side] (positive is the driver's left) before it
## sinks into the shoulders, in radians.
func look_limit(side: float) -> float:
	return _fitted().look_limit(side)


## Whether the acting fitted to the mounted driver is ready, so posing it won't wait. A new rig's fit
## solves on a worker thread for a moment after it mounts.
func acting_ready() -> bool:
	return _fit.is_ready()


## Plays the visual reaction to an item hit. Every peer calls this from the impact cue.
## Shells and blasts launch the kart into a tumble away from [param point]; a banana,
## fireball or lightning strike spins it out over a small hop. Physics, stun timing and
## snapshots are unchanged.
func play_hit_reaction(kind: int, point := Vector3.INF) -> void:
	var launch := ItemRules.causes_launch(kind)
	if finished or not is_instance_valid(_shell) or not (launch or HIT_SPINS.has(kind)):
		return
	var local := to_local(point) if point.is_finite() and is_inside_tree() else Vector3.ZERO
	# Roll away from a clear side hit. Flips always go nose first: a LAN client sees karts a
	# little behind along the road, so only the sideways offset agrees between peers.
	_hit_side = signf(local.x) if absf(local.x) > 0.3 else (1.0 if _grid % 2 == 0 else -1.0)
	_hit_launch = HIT_LAUNCHES.get(kind, Vector4(0.8, 0.85, 1.0, 0.0)) if launch else Vector4.ZERO
	_hit_spin = Vector4.ZERO if launch else HIT_SPINS[kind]
	_hit_kind = kind
	_hit_age = 0.0
	_hit_shell = _shell.get_instance_id()
	_hit_touchdown = false


func _clear_hit_reaction() -> void:
	_hit_kind = -1
	_hit_touchdown = false
	_dizzy_time = 0.0


## Plays what everyone sees as this driver uses an item. Every peer calls this from the use cue. A Chalk Cloud
## puffs out of the hand and streaks off ahead, whether or not a rival is there to blind.
func show_item_used(item: String) -> void:
	if finished or not is_instance_valid(_held_item) or ItemCatalog.get_role(item) != ItemCatalog.Role.OBSCURE:
		return
	_held_item.launch_chalk(self)


func tire_feedback() -> Vector4:
	return Vector4(absf(_corner_load), _shoulder_load, float(_wheels_grounded()),
		_landing_load if _landing_motion > 0.0 else 0.0)


static func resolve_items(karts: Array) -> void:
	for kart in karts:
		if not kart._slipstream_requested:
			continue
		kart._slipstream_requested = false
		if kart.finished:
			continue
		var nearest := SLIPSTREAM_RANGE
		var target := -1
		for index in karts.size():
			var gap: float = kart._slipstream_gap(karts[index])
			if gap < nearest:
				target = index
				nearest = gap
		if target >= 0:
			var rival = karts[target]
			if rival.item_guard <= 0.0:
				rival.speed = maxf(2.0, rival.speed - 4.25)
				rival._draft_drag_time = SLIPSTREAM_DURATION
			kart.speed = minf(BOOST_SPEED, kart.speed + 4.25)
			kart.boost_time = maxf(kart.boost_time, 1.25)
			kart.slipstream_target = target
			kart.slipstream_time = SLIPSTREAM_DURATION
			kart.consume_item()
			kart.item_activated.emit("Slipstream")


static func resolve_drafting(karts: Array, dt: float) -> void:
	# Accumulate before awarding boosts so every kart sees the same pack speeds.
	var charged: Array = []
	for kart in karts:
		if kart.battle_mode or not kart._can_draft():
			kart.draft_target = -1
			kart.draft_charge = 0.0
			continue
		var nearest := DRAFT_RANGE
		var target := -1
		for i in karts.size():
			var distance: float = kart._draft_gap(karts[i])
			if distance < nearest:
				nearest = distance
				target = i
		kart.draft_target = target
		if target < 0:
			kart.draft_charge = maxf(0.0, kart.draft_charge - dt * DRAFT_CHARGE_DECAY)
			continue
		var falloff := smoothstep(DRAFT_FULL_CHARGE_RANGE, DRAFT_RANGE, nearest)
		kart.draft_charge += dt * lerpf(1.0, 0.66, falloff)
		if kart.draft_charge >= DRAFT_CHARGE_TIME:
			charged.append(kart)
	for kart in charged:
		kart.speed = minf(BOOST_SPEED, kart.speed + DRAFT_SPEED_KICK)
		kart.boost_time = DRAFT_BOOST_TIME
		kart._draft_pass_time = DRAFT_BOOST_TIME + DRAFT_PASS_HOLD
		kart.draft_charge = 0.0
		kart.draft_target = -1


func _can_draft() -> bool:
	return not finished and on_road and speed >= DRAFT_MIN_SPEED and item_stagger <= 0.0 \
		and not _airborne() and not drifting and boost_time <= 0.0 and item_autopilot <= 0.0


func _draft_gap(rival) -> float:
	if rival == self or rival.finished or not rival.on_road or rival.speed < DRAFT_MIN_SPEED or rival._airborne():
		return INF
	var gap := fposmod(rival.progress - progress, _length)
	if gap <= 2.0 or gap >= DRAFT_RANGE:
		return INF
	var offset: Vector3 = position - rival.position
	var forward := Vector3(sin(rival.heading), 0.0, cos(rival.heading))
	var depth := -offset.dot(forward)
	var sideways := Vector3(forward.z, 0.0, -forward.x)
	var width := lerpf(DRAFT_NEAR_WIDTH, DRAFT_FAR_WIDTH, clampf(depth / DRAFT_RANGE, 0.0, 1.0))
	if depth <= 2.0 or depth >= DRAFT_RANGE or absf(offset.dot(sideways)) > width or absf(offset.y) > DRAFT_HEIGHT_RANGE:
		return INF
	return gap if absf(angle_difference(heading, rival.heading)) < 0.52 else INF


static func update_item_visuals(karts: Array) -> void:
	for kart in karts:
		kart._update_held_item()
		var target: int = kart.slipstream_target if kart.slipstream_time > 0.0 else kart.draft_target
		kart._draw_draft(target >= 0 and target < karts.size() and karts[target] != kart)
	CoinSpill.watch(karts)


func _update_held_item() -> void:
	if not is_instance_valid(_carry_socket):
		return
	if not is_instance_valid(_held_item) or _held_item.get_parent() != _carry_socket:
		if (item_name.is_empty() and plant_time <= 0.0) or finished:
			return
		_held_item = HeldItem.new()
		_carry_socket.add_child(_held_item)
	if not item_name.is_empty() and not finished:
		# Let the socket follow the arm while the prop stays upright with the driver.
		_held_item.global_basis = _driver.global_basis.orthonormalized().scaled_local(scale)
	# The prop waits for the HUD reel to land on a new item, as the slot does. A steal's ghost sets off for the
	# robbed rival, and the kart turns see-through for the guard, leaving its skid marks and the prize solid.
	if _held_item.carry(item_name, item_charges, reserve_item_name, item_use_time, finished or item_autopilot > 0.0,
			_shell, self if trail_item_count() > 0 else null):
		_held_item.haunt([_shell, _wheel_rig, _air_visual], [_skids, _carry_socket])
	# A Track Hound's head rides the front bumper while plant_time runs.
	_held_item.plant(0.0 if finished else plant_time)


static func resolve_contacts(karts: Array, impact_callback: Callable = Callable(),
		previous := PackedVector3Array()) -> void:
	for first in karts.size():
		var a: Node3D = karts[first]
		if a.finished:
			continue
		for second in range(first + 1, karts.size()):
			var b: Node3D = karts[second]
			if b.finished:
				continue
			var a_bullet: bool = a.item_autopilot > 0.0 or a._bullet_moved
			var b_bullet: bool = b.item_autopilot > 0.0 or b._bullet_moved
			if a_bullet or b_bullet:
				if a_bullet != b_bullet:
					var from_a: Vector3 = previous[first] if first < previous.size() else a.position
					var from_b: Vector3 = previous[second] if second < previous.size() else b.position
					if a_bullet:
						a._shove_with_bullet(b, from_a, from_b, impact_callback)
					else:
						b._shove_with_bullet(a, from_b, from_a, impact_callback)
				continue
			if a.position.distance_squared_to(b.position) > 10.24:
				continue
			if absf(a.position.y + a._contact_shell.origin.y * a.scale.y - b.position.y
					- b._contact_shell.origin.y * b.scale.y) >= 0.32 * (a.scale.y + b.scale.y):
				continue
			var displacement := _contact_displacement(a, b)
			if displacement.is_zero_approx():
				continue
			var planar_normal := displacement.normalized()
			var normal := Vector3(planar_normal.x, 0.0, planar_normal.y)
			var mass_a := DriverRoster.contact_mass_for(a.get_driver_model())
			var mass_b := DriverRoster.contact_mass_for(b.get_driver_model())
			var share_a := 2.0 * mass_b / (mass_a + mass_b)
			var share_b := 2.0 - share_a
			var separation := normal * minf(displacement.length() * 0.49, 0.32)
			a._constrain_contact(-separation * share_a)
			b._constrain_contact(separation * share_b)
			var relative_velocity: Vector3 = a._planar_velocity() - b._planar_velocity()
			var closing := relative_velocity.dot(normal)
			if closing < 1.8:
				continue
			var impulse := minf(closing * 0.20, 3.3)
			var strength := minf(0.64, 0.09 + closing * 0.035)
			var impulse_axis := normal
			if a.speed > 4.0 and b.speed > 4.0 and absf(angle_difference(a._travel_heading, b._travel_heading)) > 2.5:
				var forward := Vector3(sin(a._travel_heading), 0.0, cos(a._travel_heading))
				if absf(normal.dot(forward)) > 0.85:
					# Give opposing centerline karts a way around one another.
					var lateral := Vector3(normal.z, 0.0, -normal.x)
					if (b.position - a.position).dot(lateral) < -0.025:
						lateral = -lateral
					impulse_axis = (normal * 0.24 + lateral).normalized()
			a._apply_contact_impulse(-impulse_axis, impulse * share_a, minf(strength * share_a, 0.72))
			b._apply_contact_impulse(impulse_axis, impulse * share_b, minf(strength * share_b, 0.72))
			if closing > 2.6 and a._on_magnetic_bank() and b._on_magnetic_bank():
				a._magnetic_bump()
				b._magnetic_bump()
			if impact_callback.is_valid() and closing >= 3.5:
				impact_callback.call(a.global_position.lerp(b.global_position, 0.5), strength)


func _shove_with_bullet(rival: Node3D, before: Vector3, rival_before: Vector3, feedback: Callable) -> void:
	var id := rival.get_instance_id()
	if _bullet_hits.has(id) or not before.is_finite() or not rival_before.is_finite():
		return
	var start := rival_before - before
	var finish: Vector3 = rival.position - position
	var nearest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, start, finish)
	if absf(nearest.y) > 1.25 or nearest.length_squared() > BULLET_IMPACT_RADIUS * BULLET_IMPACT_RADIUS:
		return
	_bullet_hits[id] = true
	var tangent: float = rival._route_heading(rival.progress)
	var side := Vector3(cos(tangent), 0.0, -sin(tangent))
	var lane: float = rival._route_offset(rival.position, rival.progress, tangent)
	var direction := signf(nearest.dot(side))
	if absf(nearest.dot(side)) < 0.10 or absf(lane + direction * 1.35) > rival._corridor_radius():
		direction = -1.0 if lane > 0.0 else 1.0
	rival.receive_item_hit(0.55, 0.72, true, true, true)
	rival._contact_velocity = (rival._contact_velocity + side * direction * 10.0).limit_length(11.0)
	if feedback.is_valid():
		feedback.call(rival.global_position, 0.94)


func _on_magnetic_bank() -> bool:
	return not _stopped_by_hit() and not _airborne() and absf(_bank_angle(progress)) > deg_to_rad(4.0)


func _magnetic_bump() -> void:
	if _magnetic_cooldown > 0.0:
		return
	_magnetic_cooldown = 1.7
	speed = maxf(speed, minf(26.0, speed + 2.5))
	boost_time = maxf(boost_time, 0.42)


## Use the driving pose for separation so animation recoil cannot trigger another hit.
## Inset the bumper corners so an offset rear hit slides karts away from each other.
static func _contact_displacement(a: Node3D, b: Node3D) -> Vector2:
	var centers: Vector3 = b.position - a.position
	var center_delta := Vector2(centers.x, centers.z)
	var forward_a := Vector2(sin(a.heading), cos(a.heading))
	var forward_b := Vector2(sin(b.heading), cos(b.heading))
	var right_a := Vector2(forward_a.y, -forward_a.x)
	var right_b := Vector2(forward_b.y, -forward_b.x)
	var minimum := INF
	var normal := Vector2.ZERO
	for axis: Vector2 in [right_a, forward_a, right_b, forward_b,
			(right_a + forward_a).normalized(), (right_a - forward_a).normalized(),
			(right_b + forward_b).normalized(), (right_b - forward_b).normalized()]:
		var a_width := absf(axis.dot(right_a)) * a.scale.x
		var b_width := absf(axis.dot(right_b)) * b.scale.x
		var a_length := absf(axis.dot(forward_a)) * a.scale.z
		var b_length := absf(axis.dot(forward_b)) * b.scale.z
		var support := CONTACT_HALF_WIDTH * (a_width + b_width) + CONTACT_HALF_LENGTH * (a_length + b_length)
		support -= CONTACT_CORNER_CUT * (minf(a_width, a_length) + minf(b_width, b_length))
		var along := center_delta.dot(axis)
		var penetration := support - absf(along)
		if penetration <= 0.0:
			return Vector2.ZERO
		if penetration < minimum:
			minimum = penetration
			normal = -axis if along < 0.0 else axis
	return normal * minimum


func _planar_velocity() -> Vector3:
	return Vector3(sin(_travel_heading), 0.0, cos(_travel_heading)) * speed + _contact_velocity


func _apply_contact_impulse(normal: Vector3, magnitude: float, strength: float) -> void:
	if _stopped_by_hit():
		return
	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var longitudinal := normal.dot(forward)
	# A glance mostly moves the kart sideways. Keep a rear-end collision readable
	# without letting a series of contacts take away the driver's momentum.
	var speed_change := longitudinal * magnitude
	if speed >= 0.0:
		speed = clampf(speed + speed_change, speed * 0.89, maxf(speed, BOOST_SPEED))
	else:
		speed = clampf(speed + speed_change, -6.0, speed * 0.89)
	_contact_velocity = (_contact_velocity + (normal - forward * longitudinal) * magnitude).limit_length(3.6)
	var lateral := normal.dot(Vector3(forward.z, 0.0, -forward.x))
	_begin_contact_reaction(Vector2(lateral, longitudinal), strength)


func _begin_contact_reaction(axis: Vector2, strength: float) -> void:
	if _contact_hit.w > CONTACT_DURATION - 0.13 and strength <= _contact_hit.z * 1.25:
		return
	_contact_hit = Vector4(axis.x, axis.y, strength, CONTACT_DURATION)


func _advance_contact_reaction(dt: float) -> void:
	_contact_hit.w = maxf(0.0, _contact_hit.w - dt)


## Applies a bounded steering correction when the current heading would carry the kart into a rail.
## The result keeps the requested steering in x and reserves y for future assist channels.
func assisted_steering(input: float) -> Vector2:
	if _length <= 0.0 or not is_finite(progress):
		return Vector2(input, 0.0)
	var tangent := _route_heading(progress)
	var offset := _route_offset(position, progress, tangent)
	var room := _corridor_radius()
	var projected_offset := offset + input * maxf(absf(speed), 0.0) * 0.35
	var risk := smoothstep(room * 0.68, room * 0.98, absf(projected_offset))
	if risk <= 0.0:
		return Vector2(input, 0.0)
	var correction := -signf(projected_offset) * risk
	return Vector2(clampf(input + correction * 1.25, -1.0, 1.0), 0.0)


func _progressive_steer(input: float, dt: float) -> float:
	var input_size := clampf(absf(input), 0.0, 1.0)
	var target := signf(input) * input_size * lerpf(0.48, 1.0, input_size)
	var returning := absf(target) < absf(_steer_response)
	var reversing := target * _steer_response < 0.0
	var rate := STEER_RETURN_RATE if returning or reversing else STEER_RISE_RATE
	rate *= handling.y if drifting else handling.x * STEERING_BASE_SCALE
	_steer_response = move_toward(_steer_response, target, dt * rate)
	return _steer_response


func step(dt: float, throttle: float, steer: float, drift: bool, item_pressed: bool, reset_pressed: bool,
		trick_pressed := false, wall_dt := 0.0) -> void:
	item_requested = false
	_bullet_moved = false
	mushroom_used = false
	if _length <= 0.0 or dt <= 0.0:
		return
	wall_impact = 0.0
	_coin_loss_timer = maxf(0.0, _coin_loss_timer - dt)
	_advance_contact_reaction(dt)
	_magnetic_cooldown = maxf(0.0, _magnetic_cooldown - dt)
	launch_bog_time = maxf(0.0, launch_bog_time - dt)
	_contact_velocity *= exp(-dt * 7.0)
	slipstream_time = maxf(0.0, slipstream_time - dt)
	if slipstream_time == 0.0:
		slipstream_target = -1
	_draft_drag_time = maxf(0.0, _draft_drag_time - dt)
	_draft_pass_time = maxf(0.0, _draft_pass_time - dt)
	item_guard = maxf(0.0, item_guard - dt)
	star_time = maxf(0.0, star_time - dt)
	lightning_time = maxf(0.0, lightning_time - dt)
	if item_use_time > 0.0:
		item_use_time = maxf(0.0, item_use_time - dt)
		if item_use_time <= 0.0:
			consume_item()
			item_pressed = false
	var soot_dt := wall_dt if wall_dt > 0.0 else dt
	# The roulette keeps time with the HUD reel, which rolls in real time whatever the engine class.
	item_roulette = maxf(0.0, item_roulette - soot_dt)
	item_obscured = maxf(0.0, item_obscured - soot_dt * (SOOT_BOOST_FADE if boost_time > 0.0 else 1.0))
	_soot_rehit_timer = maxf(0.0, _soot_rehit_timer - soot_dt)
	item_stagger = maxf(0.0, item_stagger - dt)
	apply_spinout_snapshot(item_stagger, spinout_duration if item_stagger > 0.0 else 0.0)
	item_hop = maxf(0.0, item_hop - dt)
	item_cooldown = maxf(0.0, item_cooldown - dt)
	if item_autopilot > 0.0 and not finished:
		_step_bullet_bill(dt, soot_dt)
		return
	if reset_pressed and not finished:
		_recover()
		_advance_clocks(dt)
		return
	if _stopped_by_hit():
		# Hold the kart still during recovery. Any hop continues downward
		# at the current route position and the race clock still runs.
		position.y -= _air_height
		_update_airborne(dt, progress, false, 0.0)
		_advance_clocks(dt)
		rotation.y = heading
		_animate(dt, 0.0)
		return
	if knocked_out or coasting:
		# No one drives a knocked-out kart, or a battle's winner while the last knockout plays out: each coasts on.
		steer = 0.0
		throttle = 0.0
		drift = false
		item_pressed = false
	elif _bot and not finished:
		var input := _drive_bot(dt)
		steer = input.x
		throttle = input.y
		drift = input.z > 0.0
		item_pressed = input.w > 0.0
	elif finished:
		var input := _drive_finished()
		steer = input.x
		throttle = input.y
		drift = false
		item_pressed = false
	var spinning := _spinout_remaining > 0.0
	var spin_control := smoothstep(SPIN_CONTROL_RETURN, 1.0, _spinout_phase()) if spinning else 1.0
	if spinning:
		steer *= spin_control
		drift = false
		trick_pressed = false
		item_pressed = false
	boost_time = maxf(0.0, boost_time - dt)
	_grip_time = maxf(0.0, _grip_time - dt)
	if item_pressed and not item_name.is_empty() and item_cooldown <= 0.0 and item_roulette <= 0.0:
		match item_name:
			"Slipstream":
				_slipstream_requested = true
			"Grip":
				_grip_time = 3.0
				boost_time = maxf(boost_time, 0.55)
				consume_item()
				item_activated.emit("Grip")
			"Turbo":
				boost_time = maxf(boost_time, 1.9)
				mushroom_used = true
				consume_item()
				item_activated.emit("Turbo")
			_:
				item_requested = not finished
	var was_drifting := drifting
	var can_slide := speed > DRIFT_MIN_SPEED and throttle >= 0.0 and _grip_time <= 0.0 and not finished and not coasting \
		and on_road and not _airborne()
	drifting = drift and can_slide and (was_drifting or absf(steer) > DRIFT_MIN_INPUT)
	var release_charge := drift_charge if was_drifting and not drift and can_slide else 0.0
	if drifting and not was_drifting:
		_drift_sign = signf(steer)
	elif not drifting:
		drift_charge = 0.0

	var speed_limit := _power_speed_limit()
	var speed_modifier := 0.88 if _draft_drag_time > 0.0 else 1.0
	if item_stagger > 0.0:
		speed_modifier *= lerpf(0.61, 1.0, spin_control) if spinning else 0.61
	if lightning_time > 0.0 and item_stagger <= 0.0:
		speed_modifier *= 0.78
	speed_limit *= speed_modifier
	var drive_dt := dt * spin_control
	if spinning and _slip_brake_rate > 0.0:
		var age := spinout_duration - _spinout_remaining
		var braking_time := minf(age, SLIP_BRAKE_TIME) - minf(maxf(age - dt, 0.0), SLIP_BRAKE_TIME)
		speed = move_toward(speed, 0.0, braking_time * _slip_brake_rate)
	if spinning and not _gliding:
		speed = move_toward(speed, 0.0, dt * SPIN_COAST_DRAG * (1.0 - spin_control))
	if _gliding:
		var glide_speed := GLIDER_TRICK_SPEED if boost_time > 0.0 else lerpf(19.0, 28.0, clampf(throttle, 0.0, 1.0))
		speed = move_toward(speed, glide_speed * speed_modifier, dt * 7.0)
	elif drifting:
		# A slide spends entry speed. Throttle can only drive the kart again once it grips.
		speed = move_toward(speed, 0.0, dt * lerpf(2.8, 0.85, clampf(throttle, 0.0, 1.0)) / (handling.z * _chassis_stats.w))
	elif speed < 0.0 or throttle < 0.0:
		speed = move_toward(speed, 0.0 if throttle > -0.1 else -6.0, drive_dt * (31.0 if speed > 0.0 else 11.0))
	elif throttle > 0.05 or boost_time > 0.0:
		var boost_floor := 0.0
		if boost_time > 0.0 and (not _bot or finished or coasting):
			boost_floor = 1.0
		var acceleration := 25.0 if boost_time > 0.0 else 13.0 * _chassis_stats.y
		if launch_bog_time > 0.0 and boost_time <= 0.0:
			acceleration *= 0.16
		if _bot and not finished and on_road and not _airborne() and boost_time <= 0.0:
			acceleration *= 1.0 + _bot_catchup * BOT_CATCHUP_ACCELERATION
		speed = move_toward(speed, speed_limit * maxf(throttle, boost_floor),
			drive_dt * acceleration)
	else:
		speed = move_toward(speed, 0.0, drive_dt * 7.0)

	var turn_rate := lerpf(0.6, 1.85, clampf(absf(speed) / 12.0, 0.0, 1.0)) * (_chassis_stats.w if drifting else _chassis_stats.z)
	var player_steering := not _bot and not finished
	var turn_input := _progressive_steer(steer, dt) if player_steering else steer
	var wheel_input := turn_input
	if player_steering:
		var high_speed := smoothstep(15.0, BOOST_SPEED, absf(speed))
		turn_rate *= lerpf(1.0, 0.73 if not drifting else 0.88, high_speed)
		if not drifting:
			turn_rate *= handling.x * STEERING_BASE_SCALE
	if drifting:
		turn_rate *= DRIFT_TURN_SCALE * handling.y
		var steer_into_drift := turn_input * _drift_sign
		var steer_scale := DRIFT_STEER_BIAS - DRIFT_MIN_TURN if steer_into_drift < 0.0 else DRIFT_STEER_SCALE
		turn_input = _drift_sign * clampf(DRIFT_STEER_BIAS + steer_into_drift * steer_scale, DRIFT_MIN_TURN, 1.0)
	if _grip_time > 0.0:
		turn_rate *= 1.21
	if _airborne():
		turn_rate *= 0.37
	if absf(speed) > 0.2:
		heading = wrapf(heading + turn_input * turn_rate * signf(speed) * dt, -PI, PI)
	if _gliding:
		var glide_line := _route_heading(progress + 6.0) + turn_input * 0.26
		heading = rotate_toward(heading, glide_line, dt * 2.4)
	var entry_heading := _travel_heading
	var entry_progress := progress
	if drifting:
		if was_drifting:
			var slip_heading := heading - _drift_sign * DRIFT_SLIP_ANGLE
			var traction := lerpf(DRIFT_VELOCITY_TURN_RATE, 0.86, smoothstep(16.0, BOOST_SPEED, speed)) * handling.y * _chassis_stats.w
			if player_steering:
				# Let the front tires tighten a committed drift under full steering.
				# Neutral input and countersteer still hold a wider line.
				traction = lerpf(traction, turn_rate, smoothstep(0.35, 1.0, wheel_input * _drift_sign))
			# Countersteer widens the arc; neither the chassis nor its momentum can
			# straighten while the drift is held. Preserve momentum on entry only.
			var slip_turn := angle_difference(_travel_heading, slip_heading) * _drift_sign
			_travel_heading = wrapf(_travel_heading + _drift_sign * clampf(slip_turn, dt * turn_rate * DRIFT_MIN_TURN, dt * traction), -PI, PI)
	else:
		_travel_heading = lerp_angle(_travel_heading, heading, 1.0 - exp(-dt * 22.0))
	var touched_rail := _move_in_corridor(dt)
	if wall_impact >= RAIL_STOP_THRESHOLD and receive_obstacle_hit(RAIL_STOP_DURATION):
		# Let players steer their own way off the rail. CPU drivers reorient
		# before pulling away so they don't re-enter the same impact.
		if _bot:
			heading = _route_heading(progress)
			_travel_heading = heading
		entry_progress = progress
	if drifting:
		_charge_corner(entry_progress, entry_heading)
	elif release_charge >= MIN_DRIFT_CHARGE and not touched_rail:
		var tier := 1
		if release_charge >= MAX_DRIFT_CHARGE:
			tier = 3
		elif release_charge >= FULL_DRIFT_CHARGE:
			tier = 2
		boost_time = maxf(boost_time, MINI_TURBO_PAYOUTS[tier])
	_update_airborne(dt, entry_progress, trick_pressed, steer)
	rotation.y = heading
	_animate(dt, wheel_input)


func _step_bullet_bill(dt: float, wall_dt: float) -> void:
	_bullet_moved = true
	item_guard = maxf(item_guard, 0.18)
	boost_time = maxf(0.0, boost_time - dt)
	var before := progress
	var tangent := _route_heading(before)
	var remaining := _bullet_exit_progress - before
	var release := smoothstep(0.0, BULLET_HANDOVER_DISTANCE, remaining)
	var target_speed := lerpf(_normal_speed_limit(), BULLET_SPEED, release)
	speed = move_toward(speed, target_speed, 85.0 * dt)
	var next := minf(before + speed * dt, _bullet_exit_progress)
	var lateral := move_toward(_route_offset(position, before, tangent), 0.0, 11.0 * dt)
	lateral = clampf(lateral, -_corridor_radius(next), _corridor_radius(next))
	_place_on_route(next, lateral)
	var center := sample_route(next)
	_follow_surface(dt, Vector4(center.x, center.y, center.z, fposmod(next, _length)), lateral * lateral)
	_update_airborne(dt, before, false, 0.0)
	var distance_left := maxf(0.0, _bullet_exit_progress - next)
	var pace := dt / maxf(0.0001, wall_dt)
	item_autopilot = 0.0 if finished else minf(BULLET_MAX_TIMER, distance_left / (target_speed * pace))
	_animate(dt, 0.0)


func _charge_corner(entry_progress: float, entry_heading: float) -> void:
	if progress <= entry_progress:
		return
	var track_before := _route_heading(entry_progress)
	var track_after := _route_heading(progress)
	var corner_turn := _drift_sign * angle_difference(track_before, track_after)
	var slide_turn := _drift_sign * angle_difference(entry_heading, _travel_heading)
	if absf(angle_difference(_travel_heading, track_after)) <= 0.7:
		var cap := bot_drift_cap if _bot else MAX_DRIFT_CHARGE
		drift_charge = minf(cap, drift_charge + maxf(0.0, minf(corner_turn, slide_turn * 1.3)))


func _drive_finished() -> Vector2:
	var look_ahead := clampf(3.5 + speed * 0.27, 4.0, 10.0)
	var target_distance := progress + look_ahead
	var target := sample_route(target_distance)
	var direction := sample_route(target_distance + 2.0) - sample_route(target_distance - 2.0)
	var lateral := Vector3(direction.z, 0.0, -direction.x).normalized()
	target += lateral * sin(float(_grid) * 1.7) * minf(1.45, road_half_width * 0.34)
	var aim := target - position
	var turn := angle_difference(heading, atan2(aim.x, aim.z))
	var ahead := sample_route(progress + look_ahead + 8.0) - target
	var bend := absf(angle_difference(atan2(direction.x, direction.z), atan2(ahead.x, ahead.z)))
	var pace := clampf(0.99 - maxf(absf(turn) * 0.54, bend * 0.30), 0.43, 0.99)
	return Vector2(clampf(turn * 2.1, -1.0, 1.0), pace)


func _slipstream_gap(rival) -> float:
	if rival == self or rival.finished or rival.speed <= 4.0:
		return INF
	var gap := fposmod(rival.progress - progress, _length)
	if gap <= 1.45 or gap >= SLIPSTREAM_RANGE:
		return INF
	var displacement: Vector3 = rival.position - position
	if absf(displacement.y) > DRAFT_HEIGHT_RANGE:
		return INF
	var forward := Vector3(sin(heading), 0.0, cos(heading))
	return gap if displacement.length() < SLIPSTREAM_RANGE and forward.dot(displacement.normalized()) > 0.68 else INF


func _route_heading(distance: float) -> float:
	var direction := sample_route(distance + 2.0) - sample_route(distance - 2.0)
	return atan2(direction.x, direction.z)


func _heading_at_progress() -> float:
	if _heading_progress != progress:
		_heading_progress = progress
		_progress_heading = _route_heading(progress)
	return _progress_heading


func _route_offset(point: Vector3, distance: float, tangent: float) -> float:
	return (point - sample_route(distance)).dot(Vector3(cos(tangent), 0.0, -sin(tangent)))


func _lane_closed() -> bool:
	if closed_lane.x < 0.0:
		return false
	var at := fposmod(progress, _length)
	return at > closed_lane.x - CLOSED_LANE_NOTICE and at < closed_lane.y + 2.0


func _drive_bot(dt: float) -> Vector4:
	var tangent := _heading_at_progress()
	var near_heading := _route_heading(progress + 7.0)
	var entry_heading := _route_heading(progress + 14.0)
	var near_turn := angle_difference(tangent, near_heading)
	var entry_turn := angle_difference(near_heading, entry_heading)
	var bend := maxf(absf(near_turn), absf(entry_turn) * 0.85)
	var offset := _route_offset(position, progress, tangent)
	var room := _corridor_radius()
	var lane_width := minf(4.5 if battle_collect_tokens else (1.8 if battle_mode else 2.65), room * 0.76)
	# Preserve spacing from the grid while the pack is still accelerating.
	var launching := not battle_mode and lap == 1 and progress < START_LANE_END and total_time < 5.0
	var launch_weight := 1.0 - smoothstep(7.0, START_LANE_END, progress) if launching else 0.0
	lane_width = lerpf(lane_width, minf(START_LANE_WIDTH, room * 0.88), launch_weight)
	var preferred := _start_lane if launching else _preferred_bot_lane()
	var use_wake := not launching and not battle_mode and bot_skill != BotSkill.ROOKIE \
		and not _airborne() and bend < 0.17 and room > 2.35
	if use_wake and draft_target >= 0:
		lane_width = minf(1.8, room * 0.76)
	var attempting_pass := use_wake and (draft_charge > 0.32 or _draft_pass_time > 0.0)
	var drafting := use_wake and (draft_target >= 0 or attempting_pass)
	if attempting_pass:
		var pass_width := minf(2.38, room * 0.76)
		lane_width = lerpf(lane_width, pass_width, smoothstep(0.32, 0.65, draft_charge) if _draft_pass_time <= 0.0 else 1.0)
	var lane_offsets := Vector3(-lane_width, 0.0, lane_width)
	lane_offsets[_start_lane + 1] = lerpf(lane_offsets[_start_lane + 1],
		clampf(_start_offset, -room * 0.92, room * 0.92), launch_weight)
	lane_offsets *= lerpf(1.0, 0.72, clampf(bend, 0.0, 1.0))
	var lane_costs := Vector3(absf(-1.0 - preferred), float(absi(preferred)), absf(1.0 - preferred)) * 0.24
	lane_costs[preferred + 1] -= launch_weight * 2.1
	var following_pace := 1.0
	# A slipstream pass still uses the boost to close up while moving into the passing lane.
	var following_limit := _normal_speed_limit() if attempting_pass else _power_speed_limit()
	var can_draft := false
	var clear_ahead := true
	var field := get_parent()
	for rival in field.get_children() if field else []:
		if rival == self or rival.get_script() != get_script() or rival.finished or rival._length != _length:
			continue
		var gap := wrapf(rival.progress - progress, -_length * 0.5, _length * 0.5)
		if gap < -3.5 or gap > 23.0 or position.distance_squared_to(rival.position) > 26.0 * 26.0:
			continue
		can_draft = can_draft or (item_name == "Slipstream" and gap > 3.5 and _slipstream_gap(rival) < INF)
		var rival_offset := _route_offset(rival.position, rival.progress, rival._heading_at_progress())
		var closing := maxf(speed - float(rival.speed), 0.0)
		var traffic_range := minf(22.0, 11.0 + closing * 0.7)
		if gap < traffic_range or (launching and gap < 18.0):
			var weight := clampf(1.2 - absf(gap) / traffic_range, 0.0, 1.0)
			for lane in 3:
				var separation := absf(lane_offsets[lane] - rival_offset)
				lane_costs[lane] += weight * maxf(0.0, 2.5 - separation)
				if not battle_mode and not use_wake and absf(gap) < 6.0:
					lane_costs[lane] += (1.0 - absf(gap) / 6.0) * maxf(0.0, 2.1 - separation)
				if not battle_mode and gap > 0.0 and gap < 14.0 and rival._stopped_by_hit():
					lane_costs[lane] += 3.5 * maxf(0.0, 1.6 - separation)
				if attempting_pass and gap > -3.0 and gap < 13.0:
					# Reserve room for karts already beside us as well as the driver ahead.
					lane_costs[lane] += 3.2 * maxf(0.0, 1.8 - separation)
				if launching and gap > 0.0 and separation < 1.5 and (
						(not rival._bot and gap < 17.0) or (total_time > 0.7 and gap < 8.0)):
					# Take an open column around a slow starter before braking for it.
					lane_costs[lane] += clampf((9.0 - rival.speed) * 1.15, 0.0, 10.0)
		if gap > 0.0 and absf(offset - rival_offset) < lerpf(1.9, 1.5, launch_weight):
			clear_ahead = false
			var leaving_headway: bool = not battle_mode and not drafting and (not launching or rival.speed >= 10.0)
			if gap < (9.0 if leaving_headway else 8.0):
				var headway := 4.7 if leaving_headway else 3.6
				var following_speed := maxf(5.0, rival.speed + (gap - headway) * 1.5)
				following_pace = minf(following_pace, following_speed / following_limit)

	var lane_closed := _lane_closed()
	if lane_closed:
		lane_costs[2] += 12.0
		lane_costs[1] += 0.4
	# Favor the current line until another has enough room to justify moving.
	lane_costs[_bot_lane + 1] -= 0.37
	for lane in 3:
		if lane_costs[lane] < lane_costs[_bot_lane + 1]:
			_bot_lane = lane - 1
	var lateral_target := lane_offsets[_bot_lane + 1]
	var outward := sin(_travel_heading - tangent) * signf(offset)
	var edge_risk := clampf((absf(offset) + maxf(0.0, outward) * speed * 0.19 - (room - 0.85)) / 1.3, 0.0, 1.0)
	if not battle_mode:
		# Smooth, bounded aim error gives weaker drivers imperfect lines without
		# jerking the steering or sending them toward a nearby rail.
		var line_error: float = sin(progress * 0.09 + _grid * 2.39) * BOT_LINE_ERROR[bot_skill]
		if attempting_pass:
			line_error *= 0.25
		var line_limit := room * lerpf(0.76, 0.92, launch_weight)
		lateral_target = clampf(lateral_target + line_error * (1.0 - launch_weight), -line_limit, line_limit)
	if lane_closed:
		lateral_target = minf(lateral_target, CLOSED_LANE_LIMIT)
	_bot_offset = move_toward(_bot_offset, lateral_target, dt * 3.8)

	var look_ahead := clampf(4.0 + speed * 0.25 - bend * 2.2, 4.0, 11.0)
	var target_distance := progress + look_ahead
	var target_heading := _route_heading(target_distance)
	var target := sample_route(target_distance)
	target += Vector3(cos(target_heading), 0.0, -sin(target_heading)) * _bot_offset * (1.0 - edge_risk)
	var aim := target - position
	var turn := angle_difference(heading, atan2(aim.x, aim.z))
	var steer := clampf(turn * 2.45, -1.0, 1.0)
	var rhythm := sin(progress * 0.021 + _grid * 2.13) * 0.045
	var pace := clampf(0.99 + rhythm - maxf(absf(turn) * 0.48, bend * 0.42) - edge_risk * 0.23, 0.28, 1.0)
	if _bot_catchup > 0.0 and boost_time <= 0.0 and not _airborne():
		var safe_line := (1.0 - smoothstep(0.06, 0.28, absf(turn))) \
			* (1.0 - smoothstep(0.10, 0.40, bend)) * (1.0 - edge_risk)
		pace = lerpf(pace, 1.0, _bot_catchup * safe_line)
	if attempting_pass and boost_time > 0.0 and _draft_pass_time > 0.0 and edge_risk < 0.05 and absf(turn) < 0.22:
		pace = maxf(pace, 1.0 - bend * 0.55)
	pace = minf(pace, following_pace)

	var drift := false
	if _grip_time <= 0.0 and boost_time <= 0.0 and edge_risk < 0.2 and following_pace > 0.75:
		if drifting:
			drift = near_turn * _drift_sign > 0.10 and absf(turn) < 0.58
			if drift:
				# Compensate for the slide when aiming the kart's actual travel direction.
				var desired_turn := (turn * _drift_sign + DRIFT_SLIP_ANGLE) * 2.45 / DRIFT_TURN_SCALE
				var steer_scale := DRIFT_STEER_BIAS - DRIFT_MIN_TURN if desired_turn < DRIFT_STEER_BIAS else DRIFT_STEER_SCALE
				steer = _drift_sign * clampf((desired_turn - DRIFT_STEER_BIAS) / steer_scale, -1.0, 1.0)
		else:
			var entry_threshold: float = 0.24 if battle_mode else BOT_DRIFT_ENTRY[bot_skill]
			drift = (speed > 12.0 and absf(near_turn) > entry_threshold and absf(entry_turn) > 0.14
				and near_turn * entry_turn > 0.0 and steer * signf(near_turn) > 0.18)

	var use_item := false
	# A new item can't be used until its roulette lands, so the driver waits and tries again then.
	if (item_roulette <= 0.0 and not drift and not drifting and boost_time <= dt and speed > 10.0
			and edge_risk < 0.1):
		match item_name:
			"Turbo":
				use_item = clear_ahead and absf(turn) < 0.17 and _bot_has_straight(28)
			"Slipstream":
				use_item = can_draft and absf(turn) < 0.28 and _bot_has_straight(18)
			"Grip":
				use_item = _grip_time <= dt and absf(turn) < 0.30 and bend > 0.26
			_:
				var role := ItemCatalog.get_role(item_name)
				use_item = not item_name.is_empty() and (absf(turn) < 0.24 or role == ItemCatalog.Role.TRAP)
	return Vector4(steer, pace, float(drift), float(use_item))


func _preferred_bot_lane() -> int:
	return -1 if _grid % 2 == 0 else 1


func _power_speed_limit() -> float:
	return BOOST_SPEED if boost_time > 0.0 else _normal_speed_limit()


func _normal_speed_limit() -> float:
	return TOP_SPEED * _chassis_stats.x + coins * COIN_SPEED


func update_bot_catchup(gap: float, dt: float) -> void:
	# Gap widens the throttle assist gradually. The normal garage speed cap still applies.
	var target := smoothstep(12.0, 65.0, gap) if _bot and not finished and not battle_mode else 0.0
	_bot_catchup = move_toward(_bot_catchup, target, dt * 0.55)


func _bot_wants_trick(steer: float) -> bool:
	if not _bot or finished or coasting or _bullet_moved:
		return false
	if battle_mode:
		return _air_height > 0.85 and absf(steer) < 0.2
	# Decide once per ramp rather than retrying a random roll every frame.
	var opportunity := posmod(_last_device + lap + pickup_seed + _grid, BotSkill.size())
	return (opportunity <= bot_skill and _air_height > BOT_TRICK_HEIGHT[bot_skill]
		and absf(steer) < BOT_TRICK_STEER[bot_skill])


func _bot_has_straight(distance: int) -> bool:
	var tangent := _route_heading(progress)
	for sample in 5:
		var offset := distance * (sample + 1) / 5.0
		if absf(angle_difference(tangent, _route_heading(progress + offset))) > 0.20:
			return false
	return true


func _track_projection(point: Vector3, distance_hint: float, search_radius: float = 8.0) -> Vector4:
	var nearest := Vector4.ZERO
	var best_distance := INF
	var start := _segment_at(fposmod(distance_hint - search_radius, _length))
	var end := _segment_at(fposmod(distance_hint + search_radius, _length))
	for offset in _route.size():
		var j := (start + offset) % _route.size()
		var a := _route[j]
		var b := _route[(j + 1) % _route.size()]
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var relative := Vector2(point.x - a.x, point.z - a.z)
		var factor := clampf(relative.dot(edge) / maxf(0.0001, edge.length_squared()), 0.0, 1.0)
		var distance := (relative - edge * factor).length_squared()
		if distance < best_distance:
			best_distance = distance
			var center := a.lerp(b, factor)
			nearest = Vector4(center.x, center.y + 0.04, center.z, _distances[j] + edge.length() * factor)
		if j == end:
			break
	return nearest


func _corridor_radius(distance := INF) -> float:
	var width := road_half_width
	if not _course_widths.is_empty():
		var wrapped := fposmod(progress if not is_finite(distance) else distance, _length)
		var index := _segment_at(wrapped)
		var ratio := inverse_lerp(_distances[index], _distances[index + 1], wrapped)
		width = lerpf(_course_widths[index], _course_widths[(index + 1) % _route.size()], ratio)
	return maxf(0.25, width - RAIL_MARKER_DEPTH - KART_RADIUS * scale.x)


func _bank_angle(distance: float) -> float:
	if _course_banks.is_empty():
		return 0.0
	var wrapped := fposmod(distance, _length)
	var segment := _segment_at(wrapped)
	var blend := inverse_lerp(_distances[segment], _distances[segment + 1], wrapped)
	return lerpf(_course_banks[segment], _course_banks[(segment + 1) % _route.size()], blend)


func _bank_height(distance: float, lateral: Vector3) -> float:
	if _course_banks.is_empty():
		return 0.0
	var tangent := _route_heading(distance)
	return lateral.dot(Vector3(cos(tangent), 0.0, -sin(tangent))) * tan(_bank_angle(distance))


func _constrain_contact(offset: Vector3) -> void:
	var candidate := position + offset
	var projection := _track_projection(candidate, progress)
	var center := Vector3(projection.x, projection.y, projection.z)
	var lateral := Vector3(candidate.x - center.x, 0.0, candidate.z - center.z)
	lateral = lateral.limit_length(_corridor_radius(projection.w))
	position = center + lateral + Vector3.UP * (_air_height + _bank_height(projection.w, lateral))


func _move_in_corridor(dt: float) -> bool:
	var passes := maxi(1, ceili(absf(speed) * dt / MAX_SWEEP_STEP))
	var substep := dt / passes
	var projection := Vector4(0.0, 0.0, 0.0, progress)
	var touched_rail := false
	for i in passes:
		var motion := Vector3(sin(_travel_heading), 0.0, cos(_travel_heading)) * signf(speed)
		var drive_candidate := position + motion * absf(speed) * substep
		var candidate := drive_candidate + _contact_velocity * substep
		projection = _track_projection(candidate, projection.w)
		var center := Vector3(projection.x, projection.y, projection.z)
		var lateral := Vector3(candidate.x - center.x, 0.0, candidate.z - center.z)
		var edge := _corridor_radius(projection.w)
		if lateral.length_squared() > edge * edge:
			var normal := lateral.normalized()
			position = center + normal * edge
			_contact_velocity = _contact_velocity.slide(normal)
			var drive_offset := Vector2(drive_candidate.x - center.x, drive_candidate.z - center.z)
			# Absorb a sideways shove at the curb without treating it as a driven crash.
			if drive_offset.length_squared() <= edge * edge:
				continue
			touched_rail = true
			var into_wall := maxf(0.0, motion.dot(normal))
			drifting = false
			drift_charge = 0.0
			if into_wall > 0.0 and _air_height < 0.7:
				wall_impact = maxf(wall_impact, clampf(absf(speed) * into_wall / TOP_SPEED, 0.0, 1.0))
				_trick_failed = _airborne()
				_trick_pose = 0.0
				_glider_trick_buffer = 0.0
				var crash := smoothstep(4.0, 17.0, absf(speed) * into_wall)
				speed *= (1.0 - minf(0.42, into_wall * 5.7 * substep)) * lerpf(1.0, 0.14, crash)
				if crash >= 0.55:
					boost_time = 0.0
		else:
			position = center + lateral
	if wall_impact >= 0.56:
		lose_coins()
	if wall_impact > 0.27 and _contact_hit.w < CONTACT_DURATION - 0.18:
		var reaction := Vector3(projection.x, projection.y, projection.z) - position
		var local := Basis(Vector3.UP, -heading) * reaction.normalized()
		_begin_contact_reaction(Vector2(local.x, local.z), wall_impact * 0.64)
	var final_lateral := Vector3(position.x - projection.x, 0.0, position.z - projection.z)
	position.y += _bank_height(projection.w, final_lateral)
	_follow_surface(dt, projection, final_lateral.length_squared())
	return touched_rail


func _follow_surface(dt: float, projection: Vector4, best_distance: float) -> void:
	var wrapped_progress := fposmod(progress, _length)
	var delta := fposmod(projection.w - wrapped_progress + _length * 0.5, _length) - _length * 0.5
	var previous := progress
	var limit := absf(speed) * dt * 2.5 + 0.15
	progress += clampf(delta, -limit, limit)
	on_road = true
	if progress > _recovery_progress and not _airborne():
		_recovery_progress = progress

	if finished:
		return
	_advance_clocks(dt)
	if progress >= 0.0 and progress > previous:
		var current_lap := floori(progress / _length)
		if pickups_enabled and not _airborne() and best_distance <= pow(road_half_width * 0.8, 2.0):
			for pickup_index in pickup_fractions.size():
				var pickup: float = current_lap * _length + _length * pickup_fractions[pickup_index]
				var token := current_lap * pickup_fractions.size() + pickup_index
				if previous < pickup and progress >= pickup and token > _last_pickup:
					_last_pickup = token
					give_item()
		if not battle_mode and progress >= lap * _length:
			last_lap = lap_time
			best_lap = last_lap if best_lap <= 0.0 else minf(best_lap, last_lap)
			lap_time = 0.0
			if lap == RACE_LAPS:
				finished = true
				_contact_hit = Vector4.ZERO
			else:
				lap += 1


func _advance_clocks(dt: float) -> void:
	total_time += dt
	# The furthest safe progress records whether this kart has crossed the start.
	if _recovery_progress >= 0.0:
		lap_time += dt


func _segment_at(wrapped: float) -> int:
	var last := _route.size() - 1
	var segment := clampi(_distances.bsearch(wrapped, false) - 1, 0, last)
	# The native search rounds `wrapped` to the array's 32 bits, so settle the edges here.
	while segment > 0 and _distances[segment] > wrapped:
		segment -= 1
	while segment < last and _distances[segment + 1] <= wrapped:
		segment += 1
	return segment


func _place_on_route(distance: float, lateral: float) -> void:
	var center := sample_route(distance)
	var direction := sample_route(distance + 1.0) - sample_route(distance - 1.0)
	heading = atan2(direction.x, direction.z)
	_travel_heading = heading
	rotation.y = heading
	var offset := Vector3(cos(heading) * lateral, 0.0, -sin(heading) * lateral)
	position = center + offset + Vector3.UP * (0.04 + _bank_height(distance, offset))


func _recover() -> void:
	item_stagger = 0.0
	_stop_on_hit = false
	apply_spinout_snapshot(0.0, 0.0)
	_clear_hit_reaction()
	lose_coins()
	if _gliding:
		_last_device -= 1
	_clear_flight()
	progress = _recovery_progress
	_place_on_route(progress, 0.0)
	speed = 0.0
	boost_time = 0.0
	_grip_time = 0.0
	_draft_drag_time = 0.0
	_slipstream_requested = false
	slipstream_target = -1
	slipstream_time = 0.0
	draft_target = -1
	draft_charge = 0.0
	_draft_pass_time = 0.0
	drift_charge = 0.0
	_bot_lane = _preferred_bot_lane()
	_bot_offset = 0.0
	_steer_response = 0.0
	_contact_velocity = Vector3.ZERO
	_contact_hit = Vector4.ZERO
	drifting = false
	on_road = true


func _airborne() -> bool:
	return _gliding or _air_height > 0.0 or _air_velocity > 0.0


func _wheels_grounded() -> bool:
	return not _airborne() and item_hop <= 0.0


func _clear_flight() -> void:
	_gliding = false
	_air_height = 0.0
	_air_velocity = 0.0
	_tricked = false
	_trick_failed = false
	_trick_pose = 0.0
	_trick_style = 0
	_glider_trick_buffer = 0.0
	_visual_airborne = false
	_visual_speed = 0.0
	_visual_height = 0.0
	_fall_speed = 0.0
	_corner_load = 0.0
	_longitudinal_load = 0.0
	_shoulder_load = 0.0
	_landing_load = 0.0
	_axle_attitude = Vector2.ZERO
	_landing_motion = 0.0
	_launch_motion = 0.0
	_contact_shell = Transform3D.IDENTITY
	_contact_yaw = 0.0
	_contact_roll = 0.0
	_driver_steer_roll = 0.0
	if is_instance_valid(_air_visual):
		_air_visual.update_glider(false, 1.0)


func apply_track_boost() -> void:
	speed = maxf(speed, 25.0)
	boost_time = maxf(boost_time, 1.35)
	track_boosted.emit()


func _device_distance(segment: int) -> float:
	return (_distances[segment] + _distances[segment + 1]) * 0.5


static func glide_height(fraction: float) -> float:
	return sin(fraction * PI) * 3.25


func _update_airborne(dt: float, before: float, trick_pressed: bool, steer: float) -> void:
	_trick_pose = maxf(0.0, _trick_pose - dt)
	var was_airborne := _airborne()
	var was_gliding := _gliding
	_glider_trick_buffer = maxf(0.0, _glider_trick_buffer - dt)
	if trick_pressed and not was_airborne and wall_impact == 0.0:
		_glider_trick_buffer = GLIDER_TRICK_BUFFER
	if _gliding:
		var glide := clampf((progress - _glide_start) / _glide_span, 0.0, 1.0)
		_air_height = glide_height(glide)
		if glide >= 1.0:
			_gliding = false
			_air_height = 0.0
	elif was_airborne:
		_air_height = maxf(0.0, _air_height + _air_velocity * dt)
		_air_velocity -= AIR_GRAVITY * dt
		if _air_height <= 0.0:
			_air_velocity = 0.0
	if was_airborne and not _airborne():
		if _tricked and not _trick_failed and not was_gliding and item_stagger <= 0.0:
			boost_time = maxf(boost_time, 1.0)
		_tricked = false
		_trick_failed = false
		_trick_pose = 0.0
	if not _airborne() and progress > before and progress >= 0.0:
		var lap_index := floori(progress / _length)
		for index in _course_devices.size():
			var device := _course_devices[index]
			var trigger := lap_index * _length + _device_distance(device.x)
			var token := lap_index * _course_devices.size() + index
			if before >= trigger or progress < trigger or token <= _last_device:
				continue
			_last_device = token
			if device.y == CourseDevice.BOOST:
				if _lane_boosts.has(device.x):
					var lane: Vector2 = _lane_boosts[device.x]
					var offset := -_route_offset(position, trigger, _route_heading(trigger))
					if absf(offset - lane.x) > lane.y:
						break
				apply_track_boost()
			else:
				drifting = false
				drift_charge = 0.0
				if device.y == CourseDevice.GLIDER:
					_gliding = true
					_glide_start = trigger
					_recovery_progress = before
					if speed < 21.0:
						item_obscured = maxf(0.0, item_obscured - SOOT_TRICK_WIPE)
					speed = maxf(speed, 21.0)
					trick_pressed = trick_pressed or _glider_trick_buffer > 0.0
				else:
					_air_velocity = 7.4 if device.y == CourseDevice.BOUNCE else 4.8
				_glider_trick_buffer = 0.0
			break
	if _airborne() and not _tricked and not _trick_failed and item_stagger <= 0.0 and (trick_pressed or _bot_wants_trick(steer)):
		_tricked = true
		_trick_pose = TRICK_DURATION
		item_obscured = maxf(0.0, item_obscured - SOOT_TRICK_WIPE)
		var sequence := int(_gliding)
		_trick_style = posmod(_grid + _trick_sequences[sequence], KartMotion.GROUND.size())
		_trick_sequences[sequence] += 1
		if _gliding:
			speed = maxf(speed, GLIDER_TRICK_SPEED)
			boost_time = maxf(boost_time, GLIDER_TRICK_BOOST)
	position.y += _air_height
	on_road = not _airborne()


func _material(color: Color, metallic: float = 0.0, roughness: float = 0.55) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _lacquer(color: Color, metallic: float, roughness: float, coat: float) -> StandardMaterial3D:
	var material := _material(color, metallic, roughness)
	material.clearcoat_enabled = true
	material.clearcoat = coat
	material.clearcoat_roughness = 0.05
	return material


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := _material(color, 0.0, 0.30)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _mesh(parent: Node3D, mesh: Mesh, center: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = center
	part.material_override = material
	parent.add_child(part)
	return part


func _oval(parent: Node3D, center: Vector3, radii: Vector3, material: Material) -> MeshInstance3D:
	if _unit_sphere == null:
		_unit_sphere = SphereMesh.new()
		_unit_sphere.radius = 1.0
		_unit_sphere.height = 2.0
		_unit_sphere.radial_segments = 24
		_unit_sphere.rings = 12
	var part := _mesh(parent, _unit_sphere, center, material)
	part.scale = radii
	return part


func _ring(parent: Node3D, center: Vector3, inner: float, outer: float, material: Material) -> MeshInstance3D:
	return _mesh(parent, _torus(inner, outer), center, material)


## A shared torus, smooth enough for close-ups.
static func _torus(inner: float, outer: float) -> TorusMesh:
	var key := Vector2(inner, outer)
	if not _ring_meshes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 48
		mesh.ring_segments = 16
		_ring_meshes[key] = mesh
	return _ring_meshes[key]


## A cylinder along y, with or without end caps.
static func _cylinder(radius: float, height: float, sides: int, capped: bool) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 0
	mesh.cap_top = capped
	mesh.cap_bottom = capped
	return mesh


## Bakes [mesh, transform] pairs into one surface. Transforms must only rotate and move.
static func _merge_meshes(parts: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		surface.append_from(part[0], 0, part[1])
	return surface.commit()


func _round_tube(parent: Node3D, from: Vector3, to: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var part := _oval(parent, from.lerp(to, 0.5), Vector3(radius, from.distance_to(to) * 0.5 + radius * 0.4, radius), material)
	part.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	return part


func _section_point(section: Vector4, around: int, sides: int, fullness: float) -> Vector3:
	var angle := TAU * float(around % sides) / sides
	var x := cos(angle)
	var y := sin(angle)
	return Vector3(signf(x) * pow(absf(x), fullness) * section.y, section.w + signf(y) * pow(absf(y), fullness) * section.z, section.x)


func _panel(parent: Node3D, center: Vector3, sections: Array[Vector4], material: Material, fullness: float = 0.84) -> MeshInstance3D:
	# Each section lists the longitudinal coordinate, half width, half height and vertical offset.
	const SIDES := 28
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sections.size() - 1):
		for j in SIDES:
			var a := _section_point(sections[i], j, SIDES, fullness)
			var b := _section_point(sections[i + 1], j, SIDES, fullness)
			var c := _section_point(sections[i], j + 1, SIDES, fullness)
			var d := _section_point(sections[i + 1], j + 1, SIDES, fullness)
			for point in [a, b, c, c, b, d]:
				surface.add_vertex(point)
	surface.generate_normals()
	surface.index()
	return _mesh(parent, surface.commit(), center, material)


func _build_body(color: Color) -> void:
	_set_star_visual(false)
	_chassis_color = color
	if is_instance_valid(_shell):
		remove_child(_shell)
		_shell.queue_free()
	if is_instance_valid(_wheel_rig):
		remove_child(_wheel_rig)
		_wheel_rig.queue_free()
	if is_instance_valid(_air_visual):
		remove_child(_air_visual)
		_air_visual.queue_free()
	_tires.clear()
	_steering.clear()
	_boost_flames.clear()
	_draft_streaks.clear()
	_visual_age = 0.0
	_visual_heading = heading
	_shell = Node3D.new()
	add_child(_shell)
	_wheel_rig = Node3D.new()
	add_child(_wheel_rig)
	_air_visual = AirborneVisual.new()
	add_child(_air_visual)
	_skids = SkidEffects.new()
	_shell.add_child(_skids)

	# Lacquered paint: a metallic base under a glossy clear coat, with a soft rim light.
	var paint := _lacquer(color, 0.3, 0.35, 1.0)
	paint.rim_enabled = true
	paint.rim = 0.2
	paint.rim_tint = 0.6
	var pearl := _lacquer(color.lightened(0.52), 0.24, 0.26, 0.8)
	var shadow := _lacquer(color.darkened(0.47), 0.22, 0.33, 0.8)
	var graphite := _lacquer(Color("#232838"), 0.18, 0.45, 0.3)
	# The bodies' steel-grey Chrome, which ambient light alone keeps light on tiers without reflections.
	var metal := _material(Color("#c9cdd5"), 0.8, 0.25)
	var cream := _material(Color("#fff3da"), 0.12, 0.35)
	var visor := _material(Color("#162842"), 0.33, 0.19)
	visor.clearcoat_enabled = true
	var lamp := _glow(Color("#b6efff"), 0.75)
	var flame := _glow(Color("#239bff"), 1.3)
	var core := _glow(Color("#ffcd6a"), 1.65)

	_mount_bodywork(paint, pearl, shadow)
	# Resolved here so a chassis change also swaps in that body's own wheels.
	_wheel_model = KartCatalog.wheel_for(_chassis, _grid) if _wheel_choice < 0 else _wheel_choice
	for side in [-1.0, 1.0]:
		_build_exhaust(side, metal, graphite, flame, core)
		_build_wheel(side, -0.81, metal, graphite, pearl)
		_build_wheel(side, 0.82, metal, graphite, pearl)

	_build_driver(paint, pearl, cream, visor, graphite, lamp)
	var wake := SlipstreamWake.new()
	_shell.add_child(wake)
	_draft_streaks.append(wake)
	# A new body flies the pennants the old one had, on a mast of its own.
	if _pennant_count > 0:
		set_pennants(_pennant_count)


func _mount_bodywork(paint: Material, trim: Material, shade: Material) -> void:
	var model: Node3D = BODYWORK[KartCatalog.body_for(_chassis, _grid)].instantiate()
	model.name = "Bodywork"
	_shell.add_child(model)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	for mesh in meshes:
		var part := mesh as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var material_name := part.mesh.surface_get_material(surface).resource_name
			if material_name.begins_with("KartPaint"):
				part.set_surface_override_material(surface, paint)
			elif material_name.begins_with("KartAccent"):
				part.set_surface_override_material(surface, trim)
			elif material_name.begins_with("KartShade"):
				part.set_surface_override_material(surface, shade)
	JoinedShadow.cast(model, meshes)


## Drive the slipstream wake from the draft state that snapshots replicate, so guests
## see every kart's wake too. drafting is true while a rival ahead feeds the draft or
## a Slipstream. The strands build with the draft charge, drain with it after the kart
## pulls out, and whoosh once when a full charge fires the draft boost.
func _draw_draft(drafting: bool) -> void:
	if _draft_streaks.is_empty() or not is_instance_valid(_draft_streaks[0]):
		return
	var charge := clampf(draft_charge / DRAFT_CHARGE_TIME, 0.0, 1.0)
	var amount := charge
	if drafting:
		amount = lerpf(0.2, 1.0, charge)
		if slipstream_time > 0.0:
			amount = maxf(amount, smoothstep(0.0, 0.25, slipstream_time))
	# The draft boost empties a near-full charge as it sets the boost clock to DRAFT_BOOST_TIME.
	var since := _visual_age - _wake_clock
	var fired := since >= 0.0 and since < 0.25 and _wake_charge >= DRAFT_CHARGE_TIME * 0.8 \
		and draft_charge < 0.05 and absf(boost_time - DRAFT_BOOST_TIME) < 0.1
	_wake_charge = draft_charge
	_wake_clock = _visual_age
	var wake := _draft_streaks[0] as SlipstreamWake
	wake.drive(_visual_age, 0.0 if finished else amount, fired and not finished)


func _build_wheel(side: float, axle: float, _metal: Material, _graphite: Material, accent: Material) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 0.79, TIRE_RADIUS, axle)
	_wheel_rig.add_child(pivot)
	if axle > 0.0:
		_steering.append(pivot)
	var wheel := Node3D.new()
	pivot.add_child(wheel)
	_tires.append(wheel)
	# The tread stays the first child: tire seating reads its basis and vertices.
	# Its tread and sidewall surfaces keep the shared materials authored in the wheel scene.
	var tire := _mesh(wheel, _wheel_mesh(TIRE_MESHES[_wheel_model]), Vector3.ZERO, null)
	tire.rotation.z = PI * 0.5
	tire.scale.y = 1.88 if axle < 0.0 else 1.58
	var rim := MeshInstance3D.new()
	rim.mesh = _wheel_mesh(RIM_MESHES[_wheel_model])
	rim.position.x = side * RIM_FACE[_wheel_model] * tire.scale.y
	rim.rotation.z = -side * PI * 0.5
	for surface in rim.mesh.get_surface_count():
		if rim.mesh.surface_get_material(surface).resource_name.begins_with("KartAccent"):
			rim.set_surface_override_material(surface, accent)
	wheel.add_child(rim)
	JoinedShadow.cast(wheel, [tire, rim])


static func _wheel_mesh(part_name: String) -> Mesh:
	if _wheel_meshes.is_empty():
		var source: Node = WHEELS.instantiate()
		for part in source.find_children("*", "MeshInstance3D", true, false):
			_wheel_meshes[String(part.name)] = (part as MeshInstance3D).mesh
		source.free()
	return _wheel_meshes[part_name]


func _build_exhaust(side: float, _metal: Material, _graphite: Material, flame: Material, core: Material) -> void:
	var tip := Vector3(side * 0.23, 0.402, -1.235)
	# Each body bakes its chrome megaphones so they end here; the marker locates the tip.
	var marker := Marker3D.new()
	marker.name = "ExhaustTip"
	marker.position = tip
	_shell.add_child(marker, true)
	var jet := _panel(_shell, tip, [
		Vector4(-1.05, 0.002, 0.002, 0.0), Vector4(-0.76, 0.027, 0.019, 0.012),
		Vector4(-0.43, 0.052, 0.041, -0.01), Vector4(-0.17, 0.100, 0.084, -0.006),
		Vector4(-0.037, 0.067, 0.063, 0.0), Vector4(0.021, 0.027, 0.025, 0.0),
	], flame)
	var inner := _panel(jet, Vector3.ZERO, [
		Vector4(-0.65, 0.002, 0.002, 0.0), Vector4(-0.37, 0.034, 0.033, 0.0),
		Vector4(-0.13, 0.068, 0.055, 0.0), Vector4(0.021, 0.048, 0.048, 0.0),
	], core)
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.hide()
	_boost_flames.append(jet)

func _build_driver(paint: Material, accent: Material, cream: Material, visor: Material, suit: Material, lamp: Material) -> void:
	_driver_materials.assign([paint, accent, cream, visor, suit, lamp])
	_steering_wheel = Node3D.new()
	_steering_wheel.position = Vector3(0.0, 0.738, 0.271)
	_steering_wheel.rotation.x = PI * 0.31
	_shell.add_child(_steering_wheel)
	_build_steering_wheel(paint, cream)
	_mount_driver()


## A dark grip rim on three tapered paint spokes at 3, 6 and 9 o'clock, a paint hub disc with a cream
## badge, and a paint wrap marking 12 o'clock. The wheel lies in its local xz plane; the driver faces -y
## and -z is the top of the rim. The drivers' hands close around a RIM_TUBE grip centred RIM out.
func _build_steering_wheel(paint: Material, cream: Material) -> void:
	const RIM := 0.141
	const RIM_TUBE := 0.022
	const HUB := 0.05
	const HUB_DEPTH := 0.02
	# Spokes are 0.018 thick at the hub's edge and 0.012 where they reach the grip.
	const SPOKE_HUB := 0.018
	const SPOKE_RIM := 0.012
	# The spokes meet this far behind the wheel's plane, so they leave the hub from behind its face.
	const SPOKE_SET_BACK := 0.0155
	if _wheel_trim_mesh == null:
		_wheel_grip_material = _material(Color("#3a3f4f"), 0.0, 0.55)
		# One spoke runs from the middle of the hub to the middle of the grip tube.
		var taper := (SPOKE_HUB - SPOKE_RIM) / (RIM - RIM_TUBE - HUB)
		var spoke := _cylinder(SPOKE_RIM - RIM_TUBE * taper, Vector2(RIM, SPOKE_SET_BACK).length(), 12, false)
		spoke.bottom_radius = SPOKE_HUB + HUB * taper
		var trim: Array = [[_cylinder(HUB, HUB_DEPTH, 32, true), Transform3D.IDENTITY]]
		for angle: float in [PI * 0.5, PI, PI * 1.5]:
			var out := Vector3(sin(angle), 0.0, -cos(angle))
			var along := (out * RIM + Vector3.DOWN * SPOKE_SET_BACK).normalized()
			var middle := out * RIM * 0.5 + Vector3.UP * SPOKE_SET_BACK * 0.5
			trim.append([spoke, Transform3D(Basis(Quaternion(Vector3.UP, along)), middle)])
		trim.append([_cylinder(0.0255, 0.036, 16, true), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.FORWARD * RIM)])
		_wheel_trim_mesh = _merge_meshes(trim)
		_wheel_badge_mesh = _cylinder(0.03, 0.008, 32, true)
	_mesh(_steering_wheel, _torus(RIM - RIM_TUBE, RIM + RIM_TUBE), Vector3.ZERO, _wheel_grip_material)
	var trim_part := _mesh(_steering_wheel, _wheel_trim_mesh, Vector3.ZERO, paint)
	trim_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The badge stands 0.004 proud of the hub's face on the driver's side.
	var badge := _mesh(_steering_wheel, _wheel_badge_mesh, Vector3.DOWN * HUB_DEPTH * 0.5, cream)
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Flies count pennants, 0 to PENNANTS. A lost pennant tears off and blows away, and the last takes the mast down.
func set_pennants(count: int) -> void:
	count = clampi(count, 0, PENNANTS)
	if not is_instance_valid(_pennant_flags) or _pennant_mast.get_parent() != _shell:
		# A rebuilt body drops its rig, and the old pennants leave with the old shell.
		_pennant_count = 0
		if count == 0 or not is_instance_valid(_shell):
			return
		_build_pennants()
	for i in range(count, _pennant_count):
		_tear_pennant(i)
	_pennant_count = count
	_pennant_flags.multimesh.visible_instance_count = count
	_pennant_mast.visible = count > 0
	_flutter_pennants()


func get_pennants() -> int:
	return _pennant_count


## The mast and its pennants make two draws, and neither casts a shadow.
func _build_pennants() -> void:
	if _pennant_mast_mesh == null:
		var mast := CylinderMesh.new()
		mast.top_radius = 0.006
		mast.bottom_radius = 0.011
		mast.height = PENNANT_MAST_HEIGHT
		mast.radial_segments = 8
		mast.rings = 0
		mast.cap_top = false
		mast.cap_bottom = false
		var tip := SphereMesh.new()
		tip.radius = 0.02
		tip.height = 0.04
		tip.radial_segments = 10
		tip.rings = 5
		_pennant_mast_mesh = _merge_meshes([
			[mast, Transform3D(Basis.IDENTITY, Vector3.UP * PENNANT_MAST_HEIGHT * 0.5)],
			[tip, Transform3D(Basis.IDENTITY, Vector3.UP * PENNANT_MAST_HEIGHT)],
			[_cylinder(0.022, 0.07, 12, true), Transform3D(Basis.IDENTITY, Vector3.UP * 0.035)],
		])
		# Unshaded, so the paint and its band read the same whichever way the cloth turns to the sun.
		_pennant_cloth = _material(Color.WHITE, 0.0, 0.7)
		_pennant_cloth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_pennant_cloth.vertex_color_use_as_albedo = true
		_pennant_cloth.vertex_color_is_srgb = true
	_pennant_mast = _mesh(_shell, _pennant_mast_mesh, PENNANT_MAST, _driver_materials[1])
	_pennant_mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flags := MultiMesh.new()
	flags.transform_format = MultiMesh.TRANSFORM_3D
	flags.mesh = _pennant_cloth_mesh(_chassis_color)
	flags.instance_count = PENNANTS
	_pennant_flags = MultiMeshInstance3D.new()
	_pennant_flags.multimesh = flags
	_pennant_flags.material_override = _pennant_cloth
	_pennant_flags.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pennant_mast.add_child(_pennant_flags)


## A pennant tapering from its root on the mast to a point along -z, with a ripple baked in. Its hoist band is
## PENNANT_DARK or PENNANT_LIGHT, whichever stands out more from the paint, so every paint flies two clear tones.
## Two sheets of opposite winding make it double-sided.
static func _pennant_cloth_mesh(paint: Color) -> ArrayMesh:
	if _pennant_meshes.has(paint):
		return _pennant_meshes[paint]
	const SEGMENTS := 4
	var band := PENNANT_DARK if _contrast(paint, PENNANT_DARK) >= _contrast(paint, PENNANT_LIGHT) else PENNANT_LIGHT
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	var normals := PackedVector3Array()
	for s in SEGMENTS + 1:
		var u := float(s) / SEGMENTS
		var wave := 1.4 * PI * u
		var half := PENNANT_ROOT * 0.5 * (1.0 - u)
		var middle := Vector3(0.03 * sin(wave) * u, -0.02 * u * u, -PENNANT_LENGTH * u)
		top.append(middle + Vector3.UP * half)
		bottom.append(middle + Vector3.DOWN * half)
		normals.append(Vector3(PENNANT_LENGTH, 0.0, 0.03 * (sin(wave) + wave * cos(wave))).normalized())
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [1.0, -1.0]:
		for s in SEGMENTS:
			surface.set_color(band if s == 0 else paint)
			# Front faces wind clockwise as seen from the side their normal faces.
			var corners := [[top[s], s], [top[s + 1], s + 1], [bottom[s], s]]
			if s + 1 < SEGMENTS:
				corners.append_array([[bottom[s], s], [top[s + 1], s + 1], [bottom[s + 1], s + 1]])
			if side < 0.0:
				corners.reverse()
			for corner: Array in corners:
				surface.set_normal(normals[corner[1]] * side)
				surface.add_vertex(corner[0])
	_pennant_meshes[paint] = surface.commit()
	return _pennant_meshes[paint]


## WCAG contrast ratio between two sRGB colours.
static func _contrast(a: Color, b: Color) -> float:
	var first := a.srgb_to_linear().get_luminance() + 0.05
	var second := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(first, second) / minf(first, second)


func _flutter_pennants() -> void:
	if _pennant_count == 0 or not is_instance_valid(_pennant_flags):
		return
	for i in _pennant_count:
		_pennant_flags.multimesh.set_instance_transform(i, _pennant_pose(i))


## Pennants stream back and out, droop when the kart is slow and flutter faster with speed.
func _pennant_pose(index: int) -> Transform3D:
	var pace := clampf(absf(speed) / TOP_SPEED, 0.0, 1.0)
	var swing := 0.15 * sin(TAU * 1.4 * _visual_age + 2.1 * index) \
		+ 0.22 * pace * sin(TAU * 5.5 * _visual_age + 0.8 * index)
	var turn := Basis(Vector3.UP, PENNANT_SWEEP + swing) * Basis(Vector3.RIGHT, -0.35 * (1.0 - pace))
	return Transform3D(turn, Vector3.UP * PENNANT_HEIGHTS[index])


## A lost shield's pennant spins up and back off the kart and fades out. It flies in the world, so it outlives
## a knocked-out kart, which poofs away after its knockout beat.
func _tear_pennant(index: int) -> void:
	var world := get_parent() as Node3D
	if world == null or not is_inside_tree():
		return
	var flyer := MeshInstance3D.new()
	flyer.mesh = _pennant_flags.multimesh.mesh
	flyer.material_override = _pennant_cloth
	flyer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(flyer)
	flyer.global_transform = _pennant_flags.global_transform * _pennant_pose(index)
	var away := _planar_velocity() * 0.3 + Vector3.UP * 1.5 - global_basis.z.normalized() * 1.5
	var tween := flyer.create_tween().set_parallel()
	tween.tween_property(flyer, ^"global_position", flyer.global_position + away, PENNANT_TEAR_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flyer, ^"rotation:y", flyer.rotation.y + TAU * 2.0, PENNANT_TEAR_TIME)
	tween.tween_property(flyer, ^"transparency", 1.0, PENNANT_TEAR_TIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(flyer.queue_free)


## Knocks the kart out of a battle on the hit that takes its last shield. It is out at once, as finished, and
## step_knockout plays out its knockout beat.
func knock_out() -> void:
	finished = true
	knocked_out = true
	knockout_time = 0.0


## Plays out a knocked-out kart's beat, [param wall_dt] real seconds on: it coasts through its hit for
## KNOCKOUT_COAST, then pops and shrinks away into a puff of smoke over KNOCKOUT_POOF and hides.
func step_knockout(dt: float, wall_dt: float) -> void:
	if not knocked_out or not visible:
		return
	var before := knockout_time
	knockout_time += wall_dt
	if before < KNOCKOUT_COAST and knockout_time >= KNOCKOUT_COAST:
		_puff_knockout_smoke()
	if knockout_time >= KNOCKOUT_COAST + KNOCKOUT_POOF:
		hide()
		return
	step(dt, 0.0, 0.0, false, false, false, false, wall_dt)


## The knocked-out kart's size through its poof: full size while it coasts, then a quick pop and a shrink away to
## nothing inside the smoke.
func _knockout_size() -> float:
	if not knocked_out or knockout_time <= KNOCKOUT_COAST:
		return 1.0
	var u := minf((knockout_time - KNOCKOUT_COAST) / KNOCKOUT_POOF, 1.0)
	return maxf((1.0 + 0.15 * sin(PI * minf(u / 0.35, 1.0))) * (1.0 - smoothstep(0.25, 1.0, u)), 0.05)


## A burst of grey smoke round the kart as it poofs away. It billows in the world, so it stays on after the kart
## hides, and frees itself once its last puff fades.
func _puff_knockout_smoke() -> void:
	var world := get_parent() as Node3D
	if world == null or not is_inside_tree():
		return
	var smoke := CPUParticles3D.new()
	smoke.amount = 14
	smoke.lifetime = KNOCKOUT_SMOKE_TIME
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.local_coords = true
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.45
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.4
	smoke.damping_min = 2.0
	smoke.damping_max = 3.0
	smoke.gravity = Vector3(0.0, 0.8, 0.0)
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.scale_amount_min = 1.1
	smoke.scale_amount_max = 1.5
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.5))
	growth.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = growth
	# The smoke takes its grey from the material, so the ramp only fades it in and out.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.75),
		Color(1, 1, 1, 0.0)])
	smoke.color_ramp = fade
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	if _knockout_quad == null:
		_knockout_quad = QuadMesh.new()
		var material := ShaderMaterial.new()
		material.shader = SmokeShader
		material.set_shader_parameter(&"shade", KNOCKOUT_SMOKE)
		_knockout_quad.material = material
	smoke.mesh = _knockout_quad
	world.add_child(smoke)
	smoke.global_transform = Transform3D(Basis.from_scale(scale), global_position + Vector3.UP * 0.5 * scale.y)
	smoke.emitting = true
	smoke.create_tween().tween_callback(smoke.queue_free).set_delay(KNOCKOUT_SMOKE_TIME + 0.1)


func get_driver_model() -> int:
	return _driver_model


func get_chassis() -> int:
	return _chassis


func set_chassis(chassis: int, color: Color) -> void:
	if not KartCatalog.valid_chassis(chassis) or (chassis == _chassis and color == _chassis_color):
		return
	_chassis = chassis
	_chassis_stats = KartCatalog.stats_for(_chassis, _driver_model)
	_build_body(color)


func set_driver_model(model: int) -> void:
	if model == _driver_model or model < 0 or model >= DriverRoster.TOTAL:
		return
	_driver_model = model
	_chassis_stats = KartCatalog.stats_for(_chassis, _driver_model)
	if is_instance_valid(_shell):
		_mount_driver()


func _mount_driver() -> void:
	_set_star_visual(false)
	if is_instance_valid(_driver) and _driver.get_parent() == _shell:
		_shell.remove_child(_driver)
		_driver.queue_free()
	var model := DriverRoster.model_for(_driver_model)
	_driver = model.instantiate() as Node3D if model != null else Node3D.new()
	_driver.position = Vector3(0.0, 0.650, -0.226)
	_shell.add_child(_driver)
	if model != null:
		var rig := _driver.get_node("DriverRig")
		_helmet = rig.get_node("Head")
		_wheel_arm = rig.get_node("WheelArm")
		_carry_arm = rig.get_node("CarryArm")
		_carry_socket = _carry_arm.get_node("CarrySocket")
		_store_rig_rest()
		return

	var paint := _driver_materials[0]
	var accent := _driver_materials[1]
	var cream := _driver_materials[2]
	var visor := _driver_materials[3]
	var suit := _driver_materials[4]
	var lamp := _driver_materials[5]
	_oval(_driver, Vector3(0.0, 0.15, 0.0), Vector3(0.236, 0.232, 0.164), suit).rotation.x = 0.20
	_oval(_driver, Vector3(0.0, 0.253, -0.093), Vector3(0.205, 0.100, 0.084), paint)
	_oval(_driver, Vector3(0.0, 0.156, -0.156), Vector3(0.104, 0.130, 0.030), accent)
	_oval(_driver, Vector3(0.0, 0.332, 0.031), Vector3(0.14, 0.071, 0.126), cream)
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.17, 0.214, 0.020)
		_driver.add_child(pivot)
		var elbow := Vector3(side * 0.248, 0.118, 0.198) - pivot.position
		var hand := Vector3(side * 0.127, 0.105, 0.449) - pivot.position
		_round_tube(pivot, Vector3.ZERO, elbow, 0.072, paint)
		_round_tube(pivot, elbow, hand, 0.052, suit)
		_oval(pivot, hand, Vector3(0.063, 0.045, 0.058), cream)
		if side < 0.0:
			_wheel_arm = pivot
		else:
			_carry_arm = pivot
			_carry_socket = Node3D.new()
			_carry_socket.position = hand + Vector3(0.010, 0.057, 0.007)
			_carry_arm.add_child(_carry_socket)
	_helmet = Node3D.new()
	_helmet.position = Vector3(0.0, 0.545, 0.055)
	_driver.add_child(_helmet)
	_build_helmet(paint, accent, cream, visor, suit, lamp)
	_store_rig_rest()


## Remembers the mounted driver joints so the acting poses are offsets from them, and fits the acting to the rig.
func _store_rig_rest() -> void:
	_driver_rest = _driver.transform
	_helmet_rest = _helmet.transform
	_wheel_arm_rest = _wheel_arm.basis
	_carry_arm_rest = _carry_arm.basis
	_head_turn = 0.0
	_wheel_arm_pose = Vector3.ZERO
	_carry_arm_pose = Vector3.ZERO
	_dizzy_lift = _head_height() + DIZZY_HEAD_CLEARANCE
	_fit = DriverFit.measure(_driver, _helmet, _wheel_arm, _carry_arm, _carry_socket) as DriverFit
	# Each part of the rig moves on its own. Measured first, as the fit reads the rig's meshes.
	for part: MeshInstance3D in _driver.find_children("*", "MeshInstance3D", true, false):
		JoinedShadow.cast(part, [part])


# The acting fitted to the mounted rig, waiting for its solve if it hasn't landed yet.
func _fitted() -> DriverFit:
	_fit.settle()
	return _fit


# How far the mounted head's meshes reach above the helmet joint, in shell space.
func _head_height() -> float:
	var joint := _shell_space(_helmet).origin.y
	var top := -INF
	for child in _helmet.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var place := _shell_space(part)
		var bounds := part.get_aabb()
		for corner in 8:
			top = maxf(top, (place * bounds.get_endpoint(corner)).y)
	return top - joint if top > -INF else 0.25


## The carry arm lifts only once the prop is in the hand. A new item rolls through the HUD reel first, and the
## prop catches up with the inventory after the step, so the shown prop gates the pose rather than item_name.
func _prop_in_hand() -> bool:
	return (not item_name.is_empty() and not finished and not item_trailed and is_instance_valid(_held_item)
		and _held_item.get_parent() == _carry_socket and _held_item.visible)


func _animate_driver_arms(held: bool, steer: float, dt: float, act := 0.0) -> void:
	var response := 1.0 - exp(-dt * 15.0)
	var trick_reach := sin(PI * _trick_pose / TRICK_DURATION) if _trick_pose > 0.0 else 0.0
	var wheel_pose := Vector3(-0.64, -0.22, -0.36) * trick_reach
	wheel_pose.z += steer * DriverFit.STEER_ROLL
	var pose := DriverFit.HELD_POSE if held else Vector3(0.0, 0.0, steer * DriverFit.STEER_ROLL)
	if held:
		pose += DRIFT_CARRY_SWING * maxf(-act, 0.0)
	# A finish act's pump or sway plays around its pose once the arms swing in.
	var wheel_swing := Vector3.ZERO
	var carry_swing := Vector3.ZERO
	if not held and _finish_motion > 0.0:
		var arms := _finish_arms(_finish_length - _finish_motion, _finish_reach(), wheel_pose, pose)
		wheel_pose = arms[0]
		pose = arms[1]
		wheel_swing = arms[2]
		carry_swing = arms[3]
	_wheel_arm_pose = _wheel_arm_pose.lerp(wheel_pose, response)
	_carry_arm_pose = _carry_arm_pose.lerp(pose, response)
	var wheel := _wheel_arm_pose + wheel_swing
	var carry := _carry_arm_pose + carry_swing
	# A hit throws both arms up and out as high as the rig raises them beside the head: flailing through a
	# tumble, held high through a spin. The higher arm of each beat also swings further out.
	var flail := _hit_flail()
	if flail > 0.0:
		var fit := _fitted()
		var tumble := _hit_launch != Vector4.ZERO
		var beat := DriverFit.FLAIL_BEAT[int(tumble)] * sin(_hit_age * TAU * (8.0 if tumble else 6.0))
		wheel = wheel.lerp(fit.flail[0] + Vector3(beat.x, beat.y, 0.0), flail)
		carry = carry.lerp(fit.flail[1] + Vector3(-beat.x, beat.y, 0.0), flail)
	_wheel_arm.basis = _wheel_arm_rest * Basis.from_euler(wheel)
	_carry_arm.basis = _carry_arm_rest * Basis.from_euler(carry)


# The arms for the finish act [param age] seconds in, [param reach] of the way from the [param wheel] and
# [param carry] poses, as [wheel, carry, wheel swing, carry swing]. The swings play around the poses once
# they ease in. The cheer and the wave raise the hands as high as the rig allows beside the head.
func _finish_arms(age: float, reach: float, wheel: Vector3, carry: Vector3) -> Array[Vector3]:
	var arms: Array[Vector3] = [wheel, carry, Vector3.ZERO, Vector3.ZERO]
	match _finish_act:
		FinishAct.CHEER:
			# Both fists pump up and out in a V, out of step.
			var fit := _fitted()
			var pump := Vector3(DriverFit.CHEER_PUMP * sin(age * TAU * 2.2) * reach, 0.0, 0.0)
			arms[0] = wheel.lerp(fit.cheer[0], reach)
			arms[1] = carry.lerp(fit.cheer[1], reach)
			arms[2] = -pump
			arms[3] = pump
		FinishAct.SLUMP:
			# Hands drop off the wheel into the lap.
			arms[0] = wheel.lerp(DriverFit.SLUMP_ARMS[0], reach)
			arms[1] = carry.lerp(DriverFit.SLUMP_ARMS[1], reach)
		_:
			# The raised hand waves out beside the helmet.
			arms[1] = carry.lerp(_fitted().wave, reach)
			arms[3] = DriverFit.WAVE_SWAY * sin(age * TAU * 2.6) * reach
	return arms


func _build_helmet(paint: Material, accent: Material, cream: Material, visor: Material, suit: Material, lamp: Material) -> void:
	match _driver_model:
		0:
			# Aviation: a leather flight cap, oversized goggles, and a scarf streaming from the back of the
			# neck, clear of the arms as they rise beside the head.
			var leather := _material(Color("#673f28"), 0.03, 0.58)
			_oval(_helmet, Vector3(0.0, 0.021, -0.026), Vector3(0.287, 0.281, 0.271), leather)
			_oval(_helmet, Vector3(0.0, -0.088, 0.105), Vector3(0.228, 0.179, 0.216), paint)
			_oval(_helmet, Vector3(0.0, 0.053, -0.029), Vector3(0.301, 0.051, 0.275), suit)
			_oval(_helmet, Vector3(0.0, 0.199, -0.13), Vector3(0.045, 0.107, 0.19), accent).rotation.x = -0.37
			for side in [-1.0, 1.0]:
				var frame := _oval(_helmet, Vector3(side * 0.137, 0.036, 0.238), Vector3(0.144, 0.115, 0.082), accent)
				frame.rotation.y = side * 0.28
				_oval(frame, Vector3(0.0, 0.0, 0.56), Vector3(0.77, 0.75, 0.56), visor)
				_oval(frame, Vector3(0.05, 0.14, 1.05), Vector3(0.34, 0.075, 0.10), lamp).rotation.z = -0.20
				_oval(_helmet, Vector3(side * 0.245, -0.126, -0.031), Vector3(0.073, 0.123, 0.106), leather)
			var scarf := _ring(_helmet, Vector3(0.0, -0.203, 0.0), 0.149, 0.238, cream)
			scarf.rotation.x = -0.12
			_panel(_helmet, Vector3(0.0, -0.21, -0.2), [
				Vector4(-0.60, 0.078, 0.012, -0.08), Vector4(-0.44, 0.089, 0.022, -0.032),
				Vector4(-0.29, 0.080, 0.025, 0.012), Vector4(-0.13, 0.072, 0.026, 0.013),
				Vector4(0.0, 0.064, 0.026, 0.0),
			], paint).rotation.y = -0.1
		1:
			# Spaceflight: a white pressure collar, gold bubble, and twin life-support tanks.
			var gold_glass := _material(Color("#ad6528"), 0.67, 0.19)
			_oval(_helmet, Vector3(0.0, 0.037, -0.026), Vector3(0.345, 0.337, 0.318), cream)
			_oval(_helmet, Vector3(0.0, 0.047, 0.135), Vector3(0.308, 0.25, 0.222), suit)
			_oval(_helmet, Vector3(0.0, 0.050, 0.166), Vector3(0.276, 0.219, 0.223), gold_glass)
			_oval(_helmet, Vector3(0.0, 0.151, 0.34), Vector3(0.178, 0.035, 0.040), cream).rotation.x = -0.30
			_ring(_helmet, Vector3(0.0, -0.218, 0.0), 0.219, 0.351, paint).scale.y = 0.55
			_oval(_helmet, Vector3(0.0, 0.019, -0.335), Vector3(0.111, 0.043, 0.019), paint)
			for side in [-1.0, 1.0]:
				_round_tube(_driver, Vector3(side * 0.162, 0.08, -0.22), Vector3(side * 0.162, 0.36, -0.22), 0.082, cream)
				_oval(_driver, Vector3(side * 0.162, 0.39, -0.22), Vector3(0.058, 0.034, 0.056), paint)
				_oval(_helmet, Vector3(side * 0.331, 0.045, -0.06), Vector3(0.044, 0.099, 0.099), paint)
		2:
			# Rail engineering: striped peak, squared face shield and brass ear protectors.
			var brass := _material(Color("#ddb467"), 0.53, 0.27)
			_oval(_helmet, Vector3(0.0, 0.010, -0.027), Vector3(0.297, 0.265, 0.286), suit)
			_oval(_helmet, Vector3(0.0, 0.127, -0.011), Vector3(0.324, 0.215, 0.291), paint)
			_oval(_helmet, Vector3(0.0, 0.067, 0.069), Vector3(0.366, 0.047, 0.388), paint).rotation.x = 0.12
			for offset in [-0.137, 0.0, 0.137]:
				_oval(_helmet, Vector3(offset, 0.264, -0.064), Vector3(0.033, 0.080, 0.238), cream).rotation.x = -0.27
			_oval(_helmet, Vector3(0.0, -0.066, 0.199), Vector3(0.266, 0.093, 0.138), visor)
			for side in [-1.0, 1.0]:
				_oval(_helmet, Vector3(side * 0.305, -0.016, -0.024), Vector3(0.067, 0.117, 0.102), brass)
				_oval(_helmet, Vector3(side * 0.358, -0.016, -0.024), Vector3(0.022, 0.066, 0.070), suit)
				_oval(_helmet, Vector3(side * 0.114, -0.057, 0.309), Vector3(0.052, 0.015, 0.025), lamp)
		3:
			# Radio club: a teardrop streamliner with an offset communications aerial.
			_oval(_helmet, Vector3(0.0, 0.037, -0.057), Vector3(0.273, 0.261, 0.344), paint)
			_oval(_helmet, Vector3(0.0, 0.037, 0.117), Vector3(0.239, 0.131, 0.239), visor).rotation.x = 0.1
			_oval(_helmet, Vector3(0.0, 0.16, -0.197), Vector3(0.075, 0.124, 0.255), accent).rotation.x = -0.21
			_oval(_helmet, Vector3(-0.267, 0.039, -0.035), Vector3(0.076, 0.127, 0.119), suit)
			_oval(_helmet, Vector3(-0.324, 0.039, -0.035), Vector3(0.023, 0.083, 0.078), accent)
			_round_tube(_helmet, Vector3(-0.30, 0.10, -0.043), Vector3(-0.37, 0.431, -0.079), 0.020, suit)
			_oval(_helmet, Vector3(-0.368, 0.407, -0.075), Vector3(0.037, 0.052, 0.035), lamp)
			for i in 3:
				_oval(_helmet, Vector3(0.126 - 0.10 * i, 0.092, -0.36), Vector3(0.025, 0.023, 0.038), lamp)
		4:
			# Grounds crew: a wide sun brim, canister mask, and neck flap.
			var sand := _material(Color("#bb925e"), 0.03, 0.65)
			_oval(_helmet, Vector3(0.0, 0.037, -0.025), Vector3(0.280, 0.254, 0.272), suit)
			_oval(_helmet, Vector3(0.0, 0.146, -0.028), Vector3(0.288, 0.198, 0.262), sand)
			_oval(_helmet, Vector3(0.0, 0.093, -0.025), Vector3(0.425, 0.043, 0.39), sand).rotation.x = 0.14
			_oval(_helmet, Vector3(0.0, 0.118, -0.06), Vector3(0.289, 0.048, 0.25), paint)
			_oval(_helmet, Vector3(0.0, -0.022, 0.195), Vector3(0.255, 0.109, 0.121), visor)
			_oval(_helmet, Vector3(0.0, -0.125, 0.239), Vector3(0.145, 0.088, 0.105), paint)
			_oval(_helmet, Vector3(0.0, -0.023, -0.277), Vector3(0.258, 0.154, 0.053), paint)
			for side in [-1.0, 1.0]:
				_oval(_helmet, Vector3(side * 0.135, -0.133, 0.260), Vector3(0.077, 0.065, 0.068), sand)
				_oval(_helmet, Vector3(side * 0.093, -0.017, 0.307), Vector3(0.046, 0.014, 0.021), lamp)
		_:
			# Robotics lab: a white compound visor with two swept optical pods.
			_oval(_helmet, Vector3(0.0, 0.031, -0.066), Vector3(0.26, 0.236, 0.269), cream)
			_oval(_helmet, Vector3(0.0, 0.032, 0.111), Vector3(0.244, 0.163, 0.231), visor)
			for side in [-1.0, 1.0]:
				var pod := _oval(_helmet, Vector3(side * 0.218, 0.240, -0.102), Vector3(0.085, 0.224, 0.111), paint)
				pod.rotation.z = side * -0.28
				pod.rotation.x = -0.26
				_oval(_helmet, Vector3(side * 0.253, 0.307, -0.177), Vector3(0.062, 0.095, 0.056), suit).rotation.z = side * -0.25
				_oval(_helmet, Vector3(side * 0.285, 0.035, -0.08), Vector3(0.056, 0.134, 0.121), cream)
				_oval(_helmet, Vector3(side * 0.305, 0.026, -0.18), Vector3(0.042, 0.044, 0.036), lamp)
				_oval(_helmet, Vector3(side * 0.089, 0.053, 0.319), Vector3(0.043, 0.026, 0.015), lamp)


func _sample_chassis_feedback(dt: float, moving: bool, grounded: bool) -> float:
	var direction := Vector3(sin(heading), 0.0, cos(heading))
	var tire_contact := moving and grounded and dt > 0.0
	var turn_rate := angle_difference(_visual_heading, heading) / maxf(dt, 0.001)
	var speed_change := (speed - _visual_speed) / maxf(dt, 0.001)
	var weight := 1.0 - exp(-dt * 11.0)
	var turn_load := clampf(turn_rate * absf(speed) / 28.0, -1.0, 1.0)
	var drive_load := clampf(speed_change / 20.0, -1.0, 1.0)
	_corner_load = lerpf(_corner_load, turn_load if tire_contact else 0.0, weight)
	_longitudinal_load = lerpf(_longitudinal_load, drive_load if tire_contact else 0.0, weight)
	var shoulder_side := 0.0
	var shoulder := 0.0
	if tire_contact and absf(speed) > 3.0 and not _course_widths.is_empty():
		var tangent := _route_heading(progress)
		var offset := _route_offset(position, progress, tangent)
		var road_side := Vector3(cos(tangent), 0.0, -sin(tangent))
		var kart_side := Vector3(direction.z, 0.0, -direction.x)
		shoulder_side = signf(offset * road_side.dot(kart_side))
		var outside_tire := (absf(road_side.dot(kart_side)) * 0.79
			+ absf(road_side.dot(direction)) * 0.82 + 0.14) * scale.x
		var wall := _corridor_radius() + RAIL_MARKER_DEPTH + KART_RADIUS * scale.x
		# The shoulder and inside kerbs occupy roughly the outer half meter of road.
		shoulder = 1.0 - smoothstep(0.0, 0.24, wall - absf(offset) - outside_tire - 0.57)
	_shoulder_load = maxf(shoulder, _shoulder_load * exp(-dt * 18.0))
	_visual_heading = heading
	_visual_speed = speed
	var height := maxf(_air_height, sin(item_hop / 0.65 * PI) * 0.85 * scale.y)
	var vertical_speed := (height - _visual_height) / maxf(dt, 0.001)
	if grounded and _visual_airborne:
		_landing_load = lerpf(0.35, 1.0, smoothstep(0.9, 7.8, maxf(-vertical_speed, -_fall_speed)))
	_fall_speed = lerpf(_fall_speed, vertical_speed, 1.0 - exp(-dt * 15.0)) if not grounded else 0.0
	_visual_height = height
	return shoulder_side


func _motion_pose(dt: float, moving: bool, airborne: bool) -> Array:
	_landing_motion = maxf(0.0, _landing_motion - dt)
	_launch_motion = maxf(0.0, _launch_motion - dt)
	_finish_motion = maxf(0.0, _finish_motion - dt)
	if _visual_airborne and not airborne:
		_landing_motion = LANDING_MOTION
	_visual_airborne = airborne
	if moving and not _visual_started and speed >= 0.65:
		_visual_started = true
		_launch_motion = LAUNCH_MOTION
	if finished and not _visual_finished and not _bot and not battle_mode:
		_visual_finished = true
		_finish_act = FinishAct.WAVE
		_finish_length = FINISH_MOTION
		_finish_motion = FINISH_MOTION
	if _trick_pose > 0.0:
		var clips := KartMotion.GLIDE if _gliding else KartMotion.GROUND
		return KartMotion.sample(clips[_trick_style], 1.0 - _trick_pose / TRICK_DURATION)
	if _landing_motion > 0.0:
		return KartMotion.sample("landing", 1.0 - _landing_motion / LANDING_MOTION)
	if _finish_motion > 0.0:
		return _finish_pose()
	if _launch_motion > 0.0:
		return KartMotion.sample("launch", 1.0 - _launch_motion / LAUNCH_MOTION)
	return KartMotion.NEUTRAL


# How far into its pose the finish act is: in over 0.22 s, out over its last 0.4 s.
func _finish_reach() -> float:
	return smoothstep(0.0, 0.22, _finish_length - _finish_motion) * smoothstep(0.0, 0.4, _finish_motion)


# The kart and body for the finish act as a motion pose. The cheer bounces in the seat
# leaning back, the slump sags forward, and the wave plays the authored clip.
func _finish_pose() -> Array:
	var age := _finish_length - _finish_motion
	var reach := _finish_reach()
	match _finish_act:
		FinishAct.CHEER:
			var bounce := absf(sin(age * PI * 2.2))
			return [-0.03 * bounce * reach, 0.0, 0.0, 0.05 / scale.y * bounce * reach,
				(-0.2 - 0.06 * bounce) * reach, 0.12 * sin(age * TAU * 1.1) * reach]
		FinishAct.SLUMP:
			return [0.0, 0.0, 0.0, 0.0, 0.24 * reach, 0.05 * sin(age * TAU * 0.5) * reach]
	return KartMotion.sample("finish", minf(age / FINISH_MOTION, 1.0))


# The head for the finish act as pitch (down), turn (toward the carry arm) and roll: thrown back in
# the cheer, hung as low as the rig's dropping hands allow and shaken in the slump, turned to the
# waving hand.
func _finish_head() -> Vector3:
	if _finish_motion <= 0.0:
		return Vector3.ZERO
	var age := _finish_length - _finish_motion
	var reach := _finish_reach()
	match _finish_act:
		FinishAct.CHEER:
			return Vector3(DriverFit.CHEER_HEAD_PITCH - DriverFit.CHEER_HEAD_BOUNCE * absf(sin(age * PI * 2.2)), 0.0,
				0.0) * reach
		FinishAct.SLUMP:
			var shake := smoothstep(0.35, 0.6, age) * (1.0 - smoothstep(1.7, 2.1, age))
			return Vector3(_fitted().slump_hang, DriverFit.SLUMP_SHAKE * sin(age * TAU * 1.4) * shake, 0.0) * reach
	return DriverFit.WAVE_HEAD * reach


func _exit_tree() -> void:
	_set_star_visual(false)


func _set_star_visual(active: bool) -> void:
	const ShellShader := preload("res://racing/star_shell.gdshader")
	const StarSparkles := preload("res://racing/star_sparkles.gd")
	var already_active := not _star_original_materials.is_empty()
	if active == already_active:
		return
	var sparkles: CPUParticles3D = _shell.get_node_or_null(^"StarSparkles") if is_instance_valid(_shell) else null
	if not active:
		for part in _star_original_materials:
			if is_instance_valid(part):
				part.material_overlay = _star_original_materials[part]
		_star_original_materials.clear()
		if sparkles != null:
			sparkles.emitting = false
		return
	if _star_material == null:
		# A fast rainbow sheen laid over the kart's own materials, so the livery still reads, with a faint glow
		# shell round it.
		_star_material = ShaderMaterial.new()
		_star_material.shader = StarShader
		var shell := ShaderMaterial.new()
		shell.shader = ShellShader
		_star_material.next_pass = shell
	for rig in [_shell, _wheel_rig, _air_visual]:
		for child in rig.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			if (_skids.is_ancestor_of(part) or _carry_socket.is_ancestor_of(part)
					or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY):
				continue
			_star_original_materials[part] = part.material_overlay
			part.material_overlay = _star_material
	if sparkles == null:
		sparkles = StarSparkles.new(_shell, _star_original_materials.keys())
		_shell.add_child(sparkles)
	sparkles.emitting = true


func _sync_bullet_visual(dt: float) -> bool:
	var active := item_autopilot > 0.0 and not finished
	if not is_instance_valid(_shell):
		return false
	if active and not is_instance_valid(_pace_rocket):
		_pace_rocket = PaceRocket.new(_chassis_color)
		_pace_rocket.name = "PaceRocket"
		add_child(_pace_rocket)
	if is_instance_valid(_pace_rocket):
		_pace_rocket.visible = active
		if active:
			var turn := angle_difference(heading, _route_heading(progress + 12.0))
			_pace_rocket.animate(dt, clampf(-turn * 0.8, -0.38, 0.38))
	_shell.visible = not active
	_wheel_rig.visible = not active
	if active:
		_air_visual.update_glider(false, 1.0)
	return active


# Hop into a drift, squash on touchdown, and yaw the body into the slide. Flash the
# tyres when the charge reaches a new boost tier. Returns the visual yaw to apply.
func _drift_turn(dt: float, grounded: bool, spinning: bool) -> Basis:
	var active := drifting and not spinning and not finished
	if _drift_visual and not active:
		_drift_yaw_rate = DRIFT_YAW_RATE if _drift_tier > 0 else DRIFT_YAW_RETURN
		if _drift_tier > 0:
			_release_window = MINI_TURBO_WINDOW
	if active and not _drift_visual and grounded and not _gliding:
		_drift_hop = DRIFT_HOP_TIME
		_drift_squash = 0.0
	if not active:
		_drift_side = 0.0
	_drift_visual = active
	var tier := 0
	if active and drift_charge >= MAX_DRIFT_CHARGE:
		tier = 3
	elif active and drift_charge >= FULL_DRIFT_CHARGE:
		tier = 2
	elif active and drift_charge >= MIN_DRIFT_CHARGE:
		tier = 1
	if tier > _drift_tier:
		_skids.pulse_tier()
	_drift_tier = tier
	if spinning or _gliding:
		_drift_hop = 0.0
		_drift_squash = 0.0
	if _drift_hop > 0.0:
		_drift_hop = maxf(0.0, _drift_hop - dt)
		if _drift_hop <= 0.0:
			_drift_squash = DRIFT_SQUASH_TIME
	else:
		_drift_squash = maxf(0.0, _drift_squash - dt)
	var side := _drift_sign if _drift_sign != 0.0 else _drift_side
	if spinning:
		_drift_yaw = 0.0
	else:
		var rate := DRIFT_YAW_RATE if active else _drift_yaw_rate
		_drift_yaw = lerpf(_drift_yaw, side * DRIFT_VISUAL_YAW if active else 0.0, 1.0 - exp(-dt * rate))
		if not active and absf(_drift_yaw) < 0.001:
			_drift_yaw = 0.0
	return Basis.IDENTITY if _drift_yaw == 0.0 else Basis(Vector3.UP, _drift_yaw)


# Blends the driver's drift act toward the slide's side, and back to the road once the drift
# ends. Returns the act eased at both ends.
func _update_drift_act(dt: float, tumbling: bool) -> float:
	var side := _drift_sign if _drift_sign != 0.0 else _drift_side
	if drifting and not tumbling and not finished and side != 0.0:
		_drift_act = lerpf(_drift_act, side, 1.0 - exp(-dt * DRIFT_ACT_RATE))
	else:
		_drift_act = move_toward(_drift_act, 0.0, dt / DRIFT_ACT_OUT)
	return signf(_drift_act) * smoothstep(0.0, 1.0, absf(_drift_act))


# Ages the hit reaction. It owns the shell until it ends and any spin it claimed settles.
func _advance_hit_reaction(dt: float, spinning: bool) -> bool:
	_hit_touchdown = false
	if _hit_kind == -1:
		return false
	if not is_instance_valid(_shell) or _shell.get_instance_id() != _hit_shell:
		_clear_hit_reaction()
		return false
	var before := _hit_age
	_hit_age += dt
	var dizzy_at := _hit_launch.x if _hit_launch != Vector4.ZERO else _hit_spin.x * SPIN_DIZZY_AT
	if before < dizzy_at and _hit_age >= dizzy_at:
		_dizzy_time = DIZZY_TIME
		_hit_touchdown = _hit_launch != Vector4.ZERO
	if _hit_age >= _hit_length() and not spinning:
		_hit_kind = -1
		return false
	return true


func _hit_length() -> float:
	return _hit_launch.x + HIT_LAND_TIME if _hit_launch != Vector4.ZERO else _hit_spin.x


# The hit reaction's motion pose: pitch, yaw, roll, lift, driver pitch and driver roll.
func _hit_pose() -> Array:
	if _hit_age >= _hit_length():
		return KartMotion.NEUTRAL
	if _hit_launch == Vector4.ZERO:
		var u := _hit_age / _hit_spin.x
		var lean := sin(PI * u)
		# The hop clears the same height on a kart that a strike has shrunk.
		var hop := sin(PI * minf(_hit_age / _hit_spin.w, 1.0)) * _hit_spin.z / (scale.y * _lightning_scale)
		return [0.05 * lean, _hit_side * TAU * _hit_spin.y * sin(u * PI * 0.5), -_hit_side * 0.12 * lean,
			hop, -0.12 * lean, _hit_side * 0.2 * lean]
	var air := _hit_launch.x
	if _hit_age < air:
		var u := _hit_age / air
		# Whole turns that start fast and finish just before touchdown, so the kart lands upright.
		var x := minf(u / 0.92, 1.0)
		var turn := TAU * lerpf(x, sin(x * PI * 0.5), 0.6)
		var arc := sin(PI * u)
		return [_hit_launch.z * turn, _hit_side * 0.3 * arc, _hit_side * _hit_launch.w * turn,
			_hit_launch.y / scale.y * 4.0 * u * (1.0 - u), -0.22 * arc, -_hit_side * 0.18 * arc]
	var v := (_hit_age - air) / HIT_LAND_TIME
	var bounce := sin(PI * clampf((v - 0.3) / 0.7, 0.0, 1.0)) * 0.1 / scale.y
	return [0.0, 0.0, 0.0, bounce, 0.12 * sin(PI * minf(v / 0.42, 1.0)), 0.0]


func _hit_road_load() -> float:
	if _hit_launch == Vector4.ZERO:
		return smoothstep(0.6, 1.0, _hit_age / _hit_spin.x)
	return smoothstep(0.5, 1.0, (_hit_age - _hit_launch.x) / HIT_LAND_TIME)


# The landing squash: down hard as the kart lands, then a small stretch on the rebound.
func _hit_squash() -> float:
	if _hit_kind == -1 or _hit_launch == Vector4.ZERO or _hit_age < _hit_launch.x:
		return 0.0
	var v := (_hit_age - _hit_launch.x) / HIT_LAND_TIME
	if v >= 1.0:
		return 0.0
	return HIT_LAND_SQUASH * sin(PI * v / 0.42) if v < 0.42 else -0.05 * sin(PI * (v - 0.42) / 0.58)


# How far a hit throws the driver's arms up, easing in and back out.
func _hit_flail() -> float:
	if _hit_kind == -1:
		return 0.0
	var end := _hit_launch.x + HIT_LAND_TIME * 0.5 if _hit_launch != Vector4.ZERO else _hit_spin.x * 0.85
	return smoothstep(0.0, 0.08, _hit_age) * (1.0 - smoothstep(end - 0.22, end, _hit_age))


func _dizzy_amount() -> float:
	if (finished and not knocked_out) or _dizzy_time <= 0.0:
		return 0.0
	return minf(minf((DIZZY_TIME - _dizzy_time) / 0.1, _dizzy_time / 0.18), 1.0)


# Stars circle over the driver's head while it shakes off a hit.
func _animate_dizzy(dt: float) -> void:
	_dizzy_time = maxf(0.0, _dizzy_time - dt)
	var amount := _dizzy_amount()
	var ready := is_instance_valid(_dizzy) and _dizzy.get_parent() == _shell
	if amount <= 0.0:
		if ready:
			_dizzy.drive(dt, Vector3.ZERO, 0.0)
		return
	if not ready:
		_dizzy = DizzyStars.new()
		_shell.add_child(_dizzy)
	_dizzy.drive(dt, _shell_space(_helmet).origin + Vector3.UP * _dizzy_lift, amount)


# The transform of a node under the shell, relative to the shell.
func _shell_space(node: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	while node != null and node != _shell:
		place = node.transform * place
		node = node.get_parent() as Node3D
	return place


func _animate(dt: float, steer: float, moving := true, rev := 0.0) -> void:
	# Flights and landings play every tick, as their clips start on the tick they happen.
	var driving := moving and not (_airborne() or _gliding or _visual_airborne or _trick_pose > 0.0 or _landing_motion > 0.0)
	if driving and (Engine.get_physics_frames() + _grid) % UNSEEN_TICKS != 0 and _behind_views():
		_unseen_time += dt
		return
	dt += _unseen_time
	_unseen_time = 0.0
	if _sync_bullet_visual(dt if moving else 0.0):
		_clear_hit_reaction()
		return
	_set_star_visual(star_time > 0.0 and not finished)
	_visual_age += dt
	var grounded := _wheels_grounded()
	var shoulder_side := _sample_chassis_feedback(dt, moving, grounded)
	var landed := grounded and _visual_airborne and moving
	var age := CONTACT_DURATION - _contact_hit.w
	var recoil := sin(age * 26.0 + 0.54) * exp(-age * 8.5) * _contact_hit.z if _contact_hit.w > 0.0 else 0.0
	var suspension := sin(age * 20.0) * exp(-age * 11.0) * _contact_hit.z if _contact_hit.w > 0.0 else 0.0
	var base_origin := Vector3(_contact_hit.x * recoil * 0.25, sin(item_hop / 0.65 * PI) * 0.85 + suspension * 0.13,
		_contact_hit.y * recoil * 0.16)
	var pitch := 0.0
	var bank := 0.0 if _airborne() else _bank_angle(progress)
	var road_attitude := Vector2(0.0, bank)
	if not _course_widths.is_empty() and not _airborne():
		var grade := sample_route(progress + 1.1) - sample_route(progress - 1.1)
		var forward := Vector3(sin(heading), 0.0, cos(heading))
		var horizontal := Vector3(grade.x, 0.0, grade.z)
		var tangent := horizontal.normalized()
		pitch = -atan2(grade.y, horizontal.length()) * forward.dot(tangent)
		# Resolve the road gradient along both visual axles when the kart is sideways.
		var gradient := tangent * (grade.y / maxf(horizontal.length(), 0.001)) + Vector3.UP.cross(tangent) * tan(bank)
		var axles := Vector3(sin(heading + _drift_yaw), 0.0, cos(heading + _drift_yaw))
		road_attitude = Vector2(-atan(gradient.dot(axles)), atan(gradient.dot(Vector3.UP.cross(axles))))
	var grade_blend := 1.0 - exp(-dt * 24.0)
	_grade_pitch = lerpf(_grade_pitch, pitch, grade_blend)
	_axle_attitude = _axle_attitude.lerp(road_attitude, grade_blend)
	var base_pitch := _grade_pitch + _contact_hit.y * recoil * 0.25
	_contact_yaw = -_contact_hit.x * recoil * 0.16
	var roll := clampf(steer * speed * 0.004, -0.12, 0.12) - _contact_hit.x * recoil * 0.3
	_contact_roll = lerpf(_contact_roll, roll, minf(dt * 13.0, 1.0))
	_contact_shell = Transform3D(Basis.from_euler(Vector3(base_pitch, _contact_yaw, _contact_roll + bank)), base_origin)
	var pose := _motion_pose(dt, moving, not grounded)
	var spinning := _spinout_remaining > 0.0
	# A replicated hit reaction owns the shell in place of the plain spinout.
	var reacting := _advance_hit_reaction(dt, spinning)
	var tumbling := spinning or reacting
	# The driver leans and looks into a drift, and the chassis rolls out on its springs.
	var act := _update_drift_act(dt, tumbling)
	var hit_air := reacting and _hit_launch != Vector4.ZERO and _hit_age < _hit_launch.x
	var road_load := smoothstep(0.65, 1.0, _spinout_phase()) if spinning else 1.0
	if reacting:
		pose = _hit_pose()
		road_load = _hit_road_load()
	elif spinning:
		var phase := _spinout_phase()
		var direction := -1.0 if _grid % 2 == 0 else 1.0
		var launch := smoothstep(0.0, 0.11, phase) * (1.0 - smoothstep(0.19, 0.59, phase))
		var settle := smoothstep(0.44, 0.58, phase) * (1.0 - smoothstep(0.63, 0.92, phase))
		var yaw := direction * (TAU * smoothstep(0.025, 0.86, phase) + 0.17 * settle)
		var pitch_kick := -0.22 * launch + 0.10 * settle
		var roll_kick := direction * (0.31 * launch - 0.22 * settle)
		pose = [pitch_kick, yaw, roll_kick, (0.44 if grounded else 0.17) * launch,
			-pitch_kick * 0.59, -roll_kick * 0.62]
	var landing_pose := not tumbling and _landing_motion > 0.0 and _trick_pose <= 0.0
	var pose_strength := lerpf(0.65, 1.13, _landing_load) if landing_pose else 1.0
	var motion_basis := Basis.from_euler(Vector3(pose[0], pose[1], pose[2]) * pose_strength, EULER_ORDER_YXZ)
	var motion := Transform3D(motion_basis,
		MOTION_PIVOT - motion_basis * MOTION_PIVOT + Vector3.UP * (float(pose[3]) * pose_strength))
	var curb_ripple := _shoulder_load * sin(progress * TAU / 0.61)
	var chassis_roll := (_axle_attitude.y + (_corner_load * CORNER_ROLL + act * DRIFT_ROLL) * road_load
		- _contact_hit.x * recoil * 0.30 - shoulder_side * curb_ripple * 0.028)
	var rev_pitch := rev * (0.027 + 0.014 * sin(_visual_age * 38.0))
	var boost_squat := BOOST_SQUAT * sin(PI * _boost_punch / BOOST_PUNCH_TIME)
	var chassis_pitch := (_axle_attitude.x + _contact_hit.y * recoil * 0.25 - _longitudinal_load * 0.085 * road_load
		- rev_pitch - boost_squat)
	var compression := (absf(_corner_load) * 0.026 + absf(_longitudinal_load) * 0.012) * road_load
	var chassis := Transform3D(Basis.from_euler(Vector3(chassis_pitch, _contact_yaw, chassis_roll)),
		base_origin + Vector3.UP * (curb_ripple * 0.023 - compression))
	_shell.transform = (chassis if grounded else _contact_shell) * motion
	# The drift yaw turns the body in place, so contact reactions keep their offsets.
	var drift_turn := _drift_turn(dt, grounded, tumbling)
	if drift_turn != Basis.IDENTITY:
		_shell.basis = drift_turn * _shell.basis
	# Under load the shell moves against the axles. Airborne wheels follow the entire trick pose.
	var axle_rest := Transform3D(drift_turn * Basis.from_euler(Vector3(_axle_attitude.x, 0.0, _axle_attitude.y)),
		Vector3.ZERO)
	_wheel_rig.transform = axle_rest if grounded and not tumbling else _shell.transform
	if _drift_squash > 0.0 and grounded and not tumbling:
		var squash := sin(PI * (1.0 - _drift_squash / DRIFT_SQUASH_TIME)) * DRIFT_SQUASH
		_shell.transform = _shell.transform.scaled_local(Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5))
	var hit_squash := _hit_squash()
	if hit_squash != 0.0:
		_shell.transform = _shell.transform.scaled_local(Vector3(1.0 + hit_squash * 0.5, 1.0 - hit_squash,
			1.0 + hit_squash * 0.5))
	var size := LIGHTNING_SCALE if lightning_time > 0.0 and (knocked_out or not finished) else 1.0
	_lightning_scale = move_toward(_lightning_scale, size, dt * (4.2 if size < 1.0 else 1.3))
	var visual_scale := Vector3.ONE * _lightning_scale * _knockout_size()
	_shell.transform = _shell.transform.scaled(visual_scale)
	_wheel_rig.transform = _wheel_rig.transform.scaled(visual_scale)
	_air_visual.transform = _shell.transform if _gliding else Transform3D.IDENTITY
	_air_visual.update_glider(_gliding, dt)
	var driver_roll := -_corner_load * 0.14 - _contact_hit.x * recoil * 0.38
	_driver_steer_roll = lerpf(_driver_steer_roll, driver_roll, minf(dt * 10.0, 1.0))
	var driver_pitch := float(pose[4]) * pose_strength - _longitudinal_load * 0.045 + 0.018 * sin(_visual_age * 4.0)
	var driver_lean := _driver_steer_roll + float(pose[5]) * pose_strength - act * DRIFT_LEAN
	_driver.transform = Transform3D(_driver_rest.basis * Basis.from_euler(Vector3(driver_pitch, act * DRIFT_TWIST,
		driver_lean)), _driver_rest.origin)
	# In a drift the head keeps looking in, and the steer only nods it a little either way. A hit or a finish
	# act takes the head over from the steer, and no turn goes past what the rig's shoulders allow.
	_head_turn = lerpf(_head_turn, steer * DriverFit.STEER_TURN * (1.0 - 0.6 * absf(act)), minf(dt * 7.0, 1.0))
	var head_bob := 0.014 * sin(_visual_age * (3.5 + absf(speed) * 0.09))
	# Shake the head through a hit, then sway it woozily while the stars circle. The sway rolls the head only as
	# far as the rig's hands on the wheel and shoulders allow, and only as the arms come down from the flail.
	var dazed := _dizzy_amount()
	var flail := _hit_flail()
	var daze := _visual_age * TAU * DriverFit.DAZE_RATE
	var head_shake := 0.28 * sin(_hit_age * TAU * 5.5) * flail + DriverFit.DAZE_SWAY.x * sin(daze) * dazed
	var head_roll := (_fit.daze_roll if _fit.is_ready() else 0.0) * cos(daze) * dazed * (1.0 - flail)
	var finish_head := _finish_head()
	var head_yaw := ((_head_turn + act * (DRIFT_LOOK - DRIFT_TWIST)) * (1.0 - flail) * (1.0 - _finish_reach())
		+ head_shake + finish_head.y)
	if _fit.is_ready():
		head_yaw = clampf(head_yaw, -_fit.look.y, _fit.look.x)
	_helmet.transform = Transform3D(_helmet_rest.basis * Basis.from_euler(Vector3(finish_head.x, head_yaw,
		head_roll + finish_head.z)), _helmet_rest.origin + Vector3.UP * head_bob)
	# The hands work the wheel harder through a drift, and the front tyres hold opposite lock.
	var wheel_turn := lerpf(0.62, DRIFT_WHEEL_TURN, absf(act))
	_animate_driver_arms(_prop_in_hand(), steer * wheel_turn / 0.62, dt, act)
	_animate_dizzy(dt)
	_steering_wheel.rotation.y = lerpf(_steering_wheel.rotation.y, -steer * wheel_turn, minf(dt * 12.0, 1.0))
	var tyre_steer := steer * lerpf(0.44, 0.15, absf(act)) - act * DRIFT_COUNTER_STEER
	for pivot in _steering:
		pivot.rotation.y = lerpf(pivot.rotation.y, tyre_steer, minf(dt * 13.0, 1.0))
	var burnout := moving and grounded and launch_bog_time > 0.0
	for tire in _tires:
		if moving:
			var wheel_speed := 11.0 if burnout and tire.get_parent().position.z < 0.0 else speed
			tire.rotation.x = wrapf(tire.rotation.x + wheel_speed * dt / (TIRE_RADIUS * scale.x), -PI, PI)
	_seat_tires(grounded and not hit_air, tumbling)
	# The hop lifts the seated kart; tyre marks and sparks stay on the road below it.
	var skid_ground := _wheel_rig.global_transform
	if _drift_hop > 0.0:
		var lift := Vector3.UP * sin(PI * (1.0 - _drift_hop / DRIFT_HOP_TIME)) * DRIFT_HOP_HEIGHT * _lightning_scale
		_shell.position += lift
		_wheel_rig.position += lift
	var boosting := moving and boost_time > 0.0
	_animate_boost(dt, boosting)
	_flutter_pennants()
	var spark_tint := _tier_tint(_drift_tier)
	var effects := Vector3(shoulder_side * _shoulder_load, wall_impact, _landing_load if landed else 0.0)
	if _hit_touchdown:
		effects.z = maxf(effects.z, 0.85)
	if effects.y > 0.0 and is_zero_approx(effects.x):
		effects.x = -signf(_contact_hit.x) * 0.05
	if moving and grounded and wall_impact == 0.0 and _shoulder_load > 0.2 and age < 0.085:
		effects.y = absf(_contact_hit.x) * _contact_hit.z
	# A spin-out smokes the tyres through its fast turns.
	var smoke := burnout or (moving and grounded and reacting and _hit_launch == Vector4.ZERO
		and _hit_age < _hit_spin.x * 0.83)
	_skids.drive(dt, skid_ground, moving and grounded and drifting and absf(speed) > 6.0 and _drift_hop <= 0.0,
		_drift_tier, spark_tint, effects if moving and grounded else Vector3.ZERO, smoke, boosting)


# Every fresh boost lights the exhaust flames with a punch and shoves the nose up.
# A mini-turbo's flames wear its tier colour for their first moments; any other boost burns plain.
func _animate_boost(dt: float, boosting: bool) -> void:
	if not is_instance_valid(_flames) or _flames.get_parent() != _shell:
		_flames = BoostFlames.new(_exhaust_tips())
		_shell.add_child(_flames)
		for jet in _boost_flames:
			jet.hide()
	_release_window = maxf(0.0, _release_window - dt)
	_boost_punch = maxf(0.0, _boost_punch - dt)
	if boosting and boost_time > _flame_boost + 0.05:
		var tier := _mini_turbo_tier(boost_time) if _release_window > 0.0 else 0
		_release_window = 0.0
		_flames.ignite(boost_time, _tier_tint(tier) if tier > 0 else Color.TRANSPARENT)
		_boost_punch = BOOST_PUNCH_TIME
	_flame_boost = boost_time
	_flames.drive(dt, boosting)


## The tier whose mini-turbo payout a fresh boost of this many seconds is, allowing up to MINI_TURBO_MATCH
## seconds already spent, or 0 for any other boost.
static func _drift_boost_duration(charge: float) -> float:
	if charge >= MAX_DRIFT_CHARGE:
		return MINI_TURBO_PAYOUTS[3]
	if charge >= FULL_DRIFT_CHARGE:
		return MINI_TURBO_PAYOUTS[2]
	if charge >= MIN_DRIFT_CHARGE:
		return MINI_TURBO_PAYOUTS[1]
	return 0.0


static func _mini_turbo_tier(amount: float) -> int:
	for tier in range(MINI_TURBO_PAYOUTS.size() - 1, 0, -1):
		if amount <= MINI_TURBO_PAYOUTS[tier] + 0.005 and amount > MINI_TURBO_PAYOUTS[tier] - MINI_TURBO_MATCH:
			return tier
	return 0


# Drift sparks and mini-turbo flames: blue, orange, then pink as the charge climbs.
static func _tier_tint(tier: int) -> Color:
	match tier:
		3:
			return ULTRA_DRIFT_TINT
		2:
			return FULL_DRIFT_TINT
		1:
			return READY_DRIFT_TINT
	return DRIFT_TINT


# Shell-space exhaust tips: the bodywork's ExhaustTip markers, else the old jet
# positions, else the shared pipe positions.
func _exhaust_tips() -> PackedVector3Array:
	var tips := PackedVector3Array()
	for marker in _shell.find_children("ExhaustTip*", "Marker3D", true, false):
		tips.append(_shell_space(marker as Node3D).origin)
	if tips.is_empty():
		for jet in _boost_flames:
			if is_instance_valid(jet) and jet.get_parent() == _shell:
				tips.append(jet.position)
	if tips.is_empty():
		tips.append(EXHAUST_TIP)
		tips.append(EXHAUST_TIP * Vector3(-1.0, 1.0, 1.0))
	return tips


# The visual tires need a contact at each axle end. A smoothed chassis grade
# alone cannot follow uneven road triangles, especially across a bank or crest.
func _seat_tires(grounded: bool, spinning: bool) -> void:
	var space: PhysicsDirectSpaceState3D
	if grounded and is_inside_tree() and not _course_widths.is_empty():
		space = get_world_3d().direct_space_state
		_wheel_probe.collision_mask = (CourseRoute.BATTLE_WHEEL_SURFACE_LAYER if battle_mode
			else CourseRoute.CAMPUS_WHEEL_SURFACE_LAYER)
		_wheel_probe.hit_back_faces = false
	var axle_pose := _wheel_rig.global_transform if space != null else Transform3D.IDENTITY
	var both_ends := _near_view()
	for tire in _tires:
		var pivot := tire.get_parent() as Node3D
		pivot.position.y = TIRE_RADIUS
		if space == null:
			continue
		var center := axle_pose * pivot.position
		var tread := tire.get_child(0) as MeshInstance3D
		# A tread can straddle a grade change. Probe toward both ends of the
		# contact patch and let the highest supporting triangle seat the tire.
		var roll := Vector3.UP.cross(pivot.global_basis.x).normalized()
		var reach := roll * (TIRE_RADIUS * scale.x * 0.78)
		var tread_basis := tread.global_basis
		var adjustment := _tire_support(space, center, Vector3.ZERO, axle_pose.basis.y, tread_basis)
		if both_ends:
			adjustment = maxf(adjustment, _tire_support(space, center, -reach, axle_pose.basis.y, tread_basis))
			adjustment = maxf(adjustment, _tire_support(space, center, reach, axle_pose.basis.y, tread_basis))
		if not is_finite(adjustment):
			continue
		# Keep the wheel lift of a grounded spin, while stopping its low side sinking.
		pivot.position.y += maxf(0.0, adjustment) if spinning else adjustment


## Whether any view is close enough to tell how a tyre straddles a change of grade. With
## no views given, as in headless checks, every kart counts as near.
func _near_view() -> bool:
	if view_points.is_empty():
		return true
	for eye in view_points:
		if eye.distance_squared_to(global_position) < TIRE_DETAIL_RANGE * TIRE_DETAIL_RANGE:
			return true
	return false


func _behind_views() -> bool:
	if view_points.is_empty() or view_facings.size() != view_points.size():
		return false
	for i in view_points.size():
		var away := global_position - view_points[i]
		if away.dot(view_facings[i]) > 0.0 or away.length_squared() < UNSEEN_RANGE * UNSEEN_RANGE:
			return false
	return true


func _tire_support(space: PhysicsDirectSpaceState3D, center: Vector3, offset: Vector3,
		suspension_axis: Vector3, tread_basis: Basis) -> float:
	_wheel_probe.from = center + offset + Vector3.UP * 0.65
	_wheel_probe.to = center + offset - Vector3.UP * 1.5
	var hit := space.intersect_ray(_wheel_probe)
	if hit.is_empty():
		return -INF
	var normal: Vector3 = hit.normal
	var normal_travel := normal.dot(suspension_axis)
	if normal_travel <= 0.1:
		return -INF
	# Project the round tread and its wider sidewall onto the road normal.
	var support := tread_basis.transposed() * normal
	var radial := Vector2(support.x, support.z).length()
	var radius := radial * (TIRE_RADIUS + TIRE_INNER_RADIUS) * 0.5 \
		+ support.length() * (TIRE_RADIUS - TIRE_INNER_RADIUS) * 0.5
	var road: Vector3 = hit.position
	return (radius + TIRE_TREAD_CLEARANCE - normal.dot(center - road)) / normal_travel
