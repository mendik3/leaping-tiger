class_name GolfFuStrike
extends RefCounted
## A Golf-Fu Hazard strike on a fighter (docs/golf-fu-course.md, Obstacles
## that hit fighters): the wooden dummy's arms, the water wheel's paddles and
## the gate's falling portcullis. It drains Balance and knocks back by a fixed
## amount, without the Golf-Fu fighter multiplier; on a fighter already at
## zero Balance it is a Smash. A Dodge passes through it. Static, no state:
## the families that strike keep their own re-strike times (GOLF_FU_STRIKE_REHIT).
## Runs in RoundSim (a family's round_step), never in Fighter.step.


## Whether this fighter can be struck now (in, not dodging, not protected).
## `dodge_too`: a strike from the floor itself (Bell Temple's bamboo spikes)
## catches a Dodge's roll too.
static func can_strike(f: Fighter, dodge_too: bool = false) -> bool:
	return f.is_in() and (dodge_too or f.state != Fighter.State.DODGE) and not f.is_untouchable()


## Strikes f along dir (x, z) at `knock` m/s, draining `drain`. Returns
## whether it landed (false: dodged, protected, rooted or armoured past it).
static func hit(sim: RoundSim, f: Fighter, dir: Vector2, knock: float, drain: float, dodge_too: bool = false) -> bool:
	if not can_strike(f, dodge_too):
		return false
	var d := dir.normalized() if not dir.is_zero_approx() else f.facing * -1.0
	var smash := f.balance <= 0.0 and not f.is_rooted()
	f.drain_balance(drain * (Rules.SIG_ARMOR_DRAIN_MULT if f.is_armored() else 1.0))
	var v := Vector3(d.x * knock, knock * Rules.KNOCKBACK_LIFT, d.y * knock)
	if smash:
		v = Fighter.smash_velocity(Vector3(d.x * knock * Rules.SMASH_MULT, knock * Rules.KNOCKBACK_LIFT * Rules.SMASH_LIFT,
			d.y * knock * Rules.SMASH_MULT), sim.arena_radius)
	if not f.launch(v):
		return false
	if smash:
		f.smashed = true
		f.smash_out = true
		f.recovery_time = Rules.RECOVERY_SPENT
	return true


## Whether a re-strike timer (fighter id -> fight_time of the last strike,
## in `last`) lets this part strike fighter id again now.
static func ready(last: Dictionary, id: int, now: float) -> bool:
	return not last.has(id) or now - float(last[id]) >= Rules.GOLF_FU_STRIKE_REHIT - 0.0001


## Whether a part moving at `vel` (x, z) at `q` is coming at a fighter at
## `p` (or right through it): only then is touching it a strike; its back,
## moving away, is a plain solid.
static func closing(q: Vector2, vel: Vector2, p: Vector2) -> bool:
	return vel.dot(p - q) > -Rules.GOLF_FU_STRIKE_BACK * vel.length()


# --- Bots (static, read only: a family's bot hooks have only the fighter id) ---

## Remembers each fighter's animal (id -> animal), for the family's bot hooks.
## Call from round_step; `into` is the family's own state.
static func note_animals(sim: RoundSim, into: Dictionary) -> void:
	for id: int in sim.fighters:
		if not into.has(id):
			into[id] = (sim.fighters[id] as Fighter).animal


## An animal's stat, as Fighter.stat.
static func stat(animal: String, key: String) -> float:
	return float(Rules.archetype(Rules.archetype_of(animal))[key]) * Rules.trait_mod(animal, key)


## The speed (m/s) a shot let go at `charge` gives a ball (0: a tap, the
## animal's first Combo hit).
static func shot_speed(animal: String, charge: float) -> float:
	var power := stat(animal, "power")
	var first: Dictionary = Rules.combo_hit(animal, 1)
	if charge <= 0.0 and not first.is_empty():
		return Rules.PROP_KICK_MIN * sqrt(float(first["knock"]) / Rules.KNOCKBACK_MIN * power)
	return lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, clampf(charge, 0.0, 1.0)) * sqrt(power)


## The charge that gives a ball `speed` m/s (a Swing; never 0, a tap).
static func shot_charge(animal: String, speed: float) -> float:
	var c := (speed / sqrt(stat(animal, "power")) - Rules.PROP_KICK_MIN) / (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN)
	return clampf(c, 0.05, 1.0)


## How long after a bot presses for a shot at `charge` its ball moves (s):
## its counted ticks of Swing (Rules.golf_fu_bot_swing_ticks), the tick it
## lets go, and the Room's input delay (a tap: its Combo hit's start-up).
static func shot_delay(animal: String, charge: float) -> float:
	var first: Dictionary = Rules.combo_hit(animal, 1)
	if charge <= 0.0 and not first.is_empty():
		return float(first["startup"]) + (1 + Rules.NET_INPUT_DELAY) * Rules.DT
	var ticks := Rules.golf_fu_bot_swing_ticks(maxf(charge, 0.0), stat(animal, "charge_time"), Rules.combo_hits(animal) > 0)
	return (ticks + 1 + Rules.NET_INPUT_DELAY) * Rules.DT


## The charge a bot's Swing really lets go at for about `charge` (as
## BotBrain._golf_swing_charge): a whole number of ticks, two ticks clear of
## a Combo tap, and clear of the projectile's window.
static func legal_charge(animal: String, charge: float) -> float:
	var time := stat(animal, "charge_time")
	var combo := Rules.combo_hits(animal) > 0
	if combo:
		charge = maxf(charge, (Rules.COMBO_TAP_TIME + 2.0 * Rules.DT) / time)
	return Rules.golf_fu_bot_swing_ticks(charge, time, combo) * Rules.DT / time


## A family's softened or hardened shot charge kept a Swing that plays the
## ball: a tap (0) stays a tap; a charge inside this animal's projectile
## window (where a Swing fires instead) is moved just past it.
static func out_of_window(animal: String, charge: float) -> float:
	var time := stat(animal, "charge_time")
	if charge <= 0.0 or not Rules.projectile_ready(charge, time):
		return charge
	return Rules.PROJECTILE_CHARGE + (Rules.PROJECTILE_WINDOW + Rules.DT) / time
