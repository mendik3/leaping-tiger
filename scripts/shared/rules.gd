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

# Parry: a timed tap. A swing landing inside the window is turned back on the
# attacker; missing it leaves the fighter locked in place for the recovery.
const PARRY_WINDOW := 0.2
const PARRY_RECOVERY := 0.4
const PARRY_COOLDOWN := 0.3
## The attacker is knocked back as if hit by a swing of at least this charge...
const PARRY_MIN_PUSH_CHARGE := 0.5
## ...with this power.
const PARRY_PUSH_POWER := 1.2

# Dodge
const DODGE_TIME := 0.25
const DODGE_SPEED := 14.0
const DODGE_COOLDOWN := 0.7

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
