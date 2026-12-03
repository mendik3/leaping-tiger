class_name Rules
extends RefCounted
## Every tunable number of the game in one place. Server and client both read
## these, so a change here changes the rules for everyone in the next build.

const TICK_RATE := 30
const DT := 1.0 / TICK_RATE
const DEFAULT_PORT := 7777

# Room and match
const MAX_PLAYERS := 4
const MIN_PLAYERS := 2
const WINS_TO_MATCH := 3

# Round
const ARENA_RADIUS := 9.0
const SPAWN_RADIUS := 5.0
const COUNTDOWN := 3.0
const ROUND_OVER_TIME := 3.0
const MATCH_OVER_TIME := 5.0
const SUDDEN_DEATH_AT := 75.0
const SUDDEN_DEATH_DURATION := 30.0
const SUDDEN_DEATH_MIN_RADIUS := 3.0
const DRAW_WINDOW := 0.5

# Movement and falling
const GRAVITY := 30.0
const FALL_OUT_Y := -12.0
const GROUND_FRICTION := 18.0
const KNOCKBACK_END_SPEED := 1.0

# Swing
const SWING_MIN_CHARGE := 0.15
const SWING_RECOVERY := 0.3
const SWING_ARC_DEG := 110.0
const SWING_MAX_HEIGHT_DIFF := 1.5
const CHARGE_MOVE_MULT := 0.5

# Knockback (horizontal launch speed, before modifiers)
const KNOCKBACK_MIN := 3.0
const KNOCKBACK_MAX := 9.0
const KNOCKBACK_LIFT := 0.45
## At zero balance, knockback is multiplied by (1 + this).
const LOW_BALANCE_BONUS := 1.0

# Balance
const BALANCE_MAX := 100.0
const DRAIN_MIN := 8.0
const DRAIN_MAX := 25.0
const BALANCE_REGEN := 6.0
const BALANCE_REGEN_DELAY := 2.0

# Brace
const BRACE_KNOCKBACK := 0.35
const BRACE_DRAIN := 0.5
## A swing charged at least this much breaks a brace: full knockback.
const BRACE_BREAK_CHARGE := 0.9
## While bracing, a fighter counts as this many times heavier when shoved.
const BRACE_SHOVE_WEIGHT := 4.0

# Dodge
const DODGE_TIME := 0.25
const DODGE_SPEED := 14.0
const DODGE_COOLDOWN := 0.7

# Arenas. Every arena is a disc of ARENA_RADIUS with one hazard, coded in
# scripts/shared/hazards/<id>.gd and drawn by scripts/client/arena_views/<id>.gd.
# An arena without those files plays as the plain dojo.
const ARENAS := {
	"dojo": {"title": "Dojo"},
	"zen_garden": {"title": "Zen Garden"},
	"frozen_pond": {"title": "Frozen Pond"},
	"bamboo_grove": {"title": "Bamboo Grove"},
	"tea_house_roof": {"title": "Tea House Roof"},
	"hot_spring": {"title": "Hot Spring"},
	"volcano_rim": {"title": "Volcano Rim"},
	"lantern_raft": {"title": "Lantern Raft"},
}
const DEFAULT_ARENA := "dojo"
## A room's arena choice that picks a different arena every round.
const RANDOM_ARENA := "random"

# Hazard tunables, one section per arena. Keep each arena's numbers in its own
# section.

# Zen Garden: raked sand
## Centres (x, z) of the raked sand patches. Fixed layout: four patches on a
## ring of 5.5 m at 45, 150, 210 and 315 degrees (clear of every spawn point
## for 2, 3 or 4 fighters) and a small one just behind the centre.
const SAND_PATCH_CENTRES: Array[Vector2] = [
	Vector2(3.89, 3.89), Vector2(-4.76, 2.75), Vector2(-4.76, -2.75),
	Vector2(3.89, -3.89), Vector2(0.0, -2.2),
]
## Radius of each patch, in the same order as SAND_PATCH_CENTRES.
const SAND_PATCH_RADII: Array[float] = [1.8, 1.4, 1.6, 1.5, 1.2]
## Walking speed in sand is multiplied by this.
const SAND_MOVE_MULT := 0.55
## Knockback slides in sand lose speed this much faster (sand grips).
const SAND_FRICTION_MULT := 1.3

# Frozen Pond: ice
## The pond is a disc of this radius at the arena centre; the rim is snow.
## Spawns (SPAWN_RADIUS) are on snow; sudden death leaves only ice.
const ICE_RADIUS := 4.5
## Ground friction on ice while sliding from a hit, as a share of snow's.
const ICE_FRICTION_MULT := 0.25
## Walking speed on ice (skating), as a share of normal.
const ICE_MOVE_MULT := 1.1

# Bamboo Grove: stalks
## Centres (x, z) of the solid bamboo clusters. Four outer clusters sit in the
## gaps between spawn points (2, 3 and 4 players); two inner ones, inside the
## sudden-death radius, give late-round cover.
const STALK_SPOTS: Array[Vector2] = [
	Vector2(4.24, 4.24), Vector2(-5.2, 3.0), Vector2(-5.2, -3.0), Vector2(4.24, -4.24),
	Vector2(2.08, 1.2), Vector2(-2.08, -1.2),
]
## Solid radius of each cluster in STALK_SPOTS, same order. At least 0.5 so the
## fastest knockback (under 1 m a tick) cannot carry a fighter past a centre.
const STALK_RADII: Array[float] = [0.75, 0.75, 0.75, 0.75, 0.55, 0.55]
## How tall the stalks are drawn. Kept modest so the camera still sees fighters.
const STALK_HEIGHT := 2.6
## Least gap between a cluster's edge and a spawn point.
const STALK_SPAWN_CLEARANCE := 1.5

# Tea House Roof: sloped tiles
## The ridge runs along the x axis at z = 0; each side slopes down toward its
## eave. Within this distance of the ridge the roof is flat (no drift).
const ROOF_RIDGE_HALF_WIDTH := 0.6
## Drift down the slope, away from the ridge (m/s): this just off the ridge...
const ROOF_DRIFT_MIN := 1.0
## ...rising to this at the eave. Must stay well under the slowest charging
## walk (heavy 4.5 * CHARGE_MOVE_MULT = 2.25) so nobody is forced off.
const ROOF_DRIFT_MAX := 1.5

# Hot Spring: steam vents
## Vent centres (x, z). Kept clear of every spawn point (radius 5 at the
## angles of 2 to 4 fighters) and placed in the gaps between them.
const VENT_SPOTS := [
	Vector2(0.0, 0.0),
	Vector2(4.25, 4.25),
	Vector2(-4.75, 2.75),
	Vector2(-5.2, -3.0),
	Vector2(4.6, -4.6),
]
## Seconds between bursts, per vent (same order as VENT_SPOTS).
const VENT_PERIODS := [7.0, 6.0, 6.5, 7.5, 8.0]
## Fight time of each vent's first burst; later ones follow every period.
const VENT_OFFSETS := [5.0, 3.0, 4.0, 6.0, 7.0]
## A fighter whose centre is this close to a vent's centre rides the burst.
const VENT_RADIUS := 1.0
## Bubbling warning before each burst, in seconds.
const VENT_WARN_TIME := 1.0
## How long the steam column shows after a burst (look only).
const VENT_STEAM_TIME := 0.8
## Knockback from a burst: upward speed and outward push (away from the vent
## centre), m/s. Up 11 and out 4 carry a fighter about 3.4 m: at full radius a
## ring-out only from a vent near the edge. Deep in sudden death (radius under
## about 4.4 m) the centre vent can ring out too.
const VENT_LAUNCH_UP := 11.0
const VENT_PUSH := 4.0
## Fighters higher than this (already in the air) ride over a burst.
const VENT_MAX_HEIGHT := 0.5

# Volcano Rim: lava cracks
## Each crack is a polyline of (x, z) points in metres: one across the middle
## and four running out towards the rim between the spawn points.
const LAVA_CRACKS := [
	[Vector2(-1.7, 0.9), Vector2(-0.5, 0.25), Vector2(0.4, 0.45), Vector2(1.6, -0.6)],
	[Vector2(1.91, 1.91), Vector2(2.83, 3.62), Vector2(4.61, 4.15), Vector2(4.99, 5.74)],
	[Vector2(-2.34, 1.35), Vector2(-4.23, 1.8), Vector2(-5.2, 3.38), Vector2(-6.83, 3.33)],
	[Vector2(-2.34, -1.35), Vector2(-3.67, -2.77), Vector2(-5.52, -2.81), Vector2(-6.3, -4.25)],
	[Vector2(1.91, -1.91), Vector2(3.62, -2.83), Vector2(4.15, -4.61), Vector2(5.74, -4.99)],
]
## A fighter whose centre is this close to a crack's line is standing on it.
const LAVA_CRACK_HALF_WIDTH := 0.4
## Balance lost per second standing on a crack, at the pulse's low and its peak.
const LAVA_DRAIN := 12.0
const LAVA_PEAK_DRAIN := 30.0
## Seconds per glow pulse of the cracks (the drain follows it).
const LAVA_PULSE_PERIOD := 6.0
## Higher than this (m) a fighter is in the air and the lava cannot reach them.
const LAVA_GROUND_HEIGHT := 0.05

# Lantern Raft: rocking deck
## The raft's own weight, as if sitting at its centre. It damps the lean: a lone
## heavy tips the deck further than a lone light at the same spot.
const RAFT_BALLAST := 1.0
## How far the weighted centre (as a fraction of the arena radius) must sit from
## the middle to tip the deck fully.
const RAFT_FULL_TILT_FRAC := 0.4
## How fast the tilt (0 level .. 1 full) moves toward its target, per second.
const RAFT_TILT_RATE := 0.35
## Downhill drift at full tilt, m/s. Well under the slowest walk (4.5) and the
## slowest charging walk (2.25), so everyone can always climb back.
const RAFT_DRIFT_MAX := 1.5

# (end of hazard tunables)

const ARCHETYPES := {
	"heavy": {"weight": 1.4, "speed": 4.5, "reach": 2.3, "charge_time": 1.1, "radius": 0.7, "power": 1.15},
	"medium": {"weight": 1.0, "speed": 5.5, "reach": 1.9, "charge_time": 0.9, "radius": 0.55, "power": 1.0},
	"light": {"weight": 0.75, "speed": 6.5, "reach": 1.6, "charge_time": 0.7, "radius": 0.45, "power": 0.9},
}


## The animals players can pick. Each belongs to one archetype, which sets its
## stats; its club is only how the swing looks.
const ANIMALS := {
	"panda": {"archetype": "heavy", "club": "bamboo"},
	"rabbit": {"archetype": "light", "club": "guitar"},
}
const DEFAULT_ANIMAL := "panda"


static func archetype(name: String) -> Dictionary:
	return ARCHETYPES.get(name, ARCHETYPES["medium"])


static func clean_archetype(name: String) -> String:
	return name if ARCHETYPES.has(name) else "medium"


static func clean_animal(name: String) -> String:
	return name if ANIMALS.has(name) else DEFAULT_ANIMAL


static func animal(name: String) -> Dictionary:
	return ANIMALS[clean_animal(name)]


static func archetype_of(animal_name: String) -> String:
	return String(animal(animal_name)["archetype"])


static func clean_arena(id: String) -> String:
	return id if ARENAS.has(id) else DEFAULT_ARENA


## A room's arena choice: an arena id or RANDOM_ARENA.
static func clean_arena_choice(id: String) -> String:
	return id if id == RANDOM_ARENA else clean_arena(id)
