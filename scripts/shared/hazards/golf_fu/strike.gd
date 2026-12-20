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
static func can_strike(f: Fighter) -> bool:
	return f.is_in() and f.state != Fighter.State.DODGE and not f.is_untouchable()


## Strikes f along dir (x, z) at `knock` m/s, draining `drain`. Returns
## whether it landed (false: dodged, protected, rooted or armoured past it).
static func hit(sim: RoundSim, f: Fighter, dir: Vector2, knock: float, drain: float) -> bool:
	if not can_strike(f):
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


## How long after a bot presses for a shot at `charge` its ball moves (s).
static func shot_delay(animal: String, charge: float) -> float:
	var first: Dictionary = Rules.combo_hit(animal, 1)
	if charge <= 0.0 and not first.is_empty():
		return float(first["startup"]) + Rules.DT
	return maxf(charge, 0.0) * stat(animal, "charge_time") + 2.0 * Rules.DT


## A charge a bot's Swing really lets go at (as BotBrain._golf_swing_charge):
## long enough for a Swing, not a Combo tap, and clear of the projectile's
## window.
static func legal_charge(animal: String, charge: float) -> float:
	var time := stat(animal, "charge_time")
	var least := (Rules.COMBO_TAP_TIME + 2.0 * Rules.DT) / time if Rules.combo_hits(animal) > 0 else 0.0
	charge = maxf(charge, least)
	var clear := (Rules.PROJECTILE_WINDOW + Rules.DT) / time if time > 0.0 else 0.1
	if absf(charge - Rules.PROJECTILE_CHARGE) < clear:
		var below := Rules.PROJECTILE_CHARGE - clear
		charge = below if charge < Rules.PROJECTILE_CHARGE and below >= least else Rules.PROJECTILE_CHARGE + clear
	return charge


## A charge clear of every animal's projectile window (for a family that
## doesn't know the fighter's animal): up past the widest window, as a Swing
## let go inside one fires a projectile instead and never plays the ball.
static func clear_of_window(charge: float) -> float:
	var shortest := INF
	for animal: String in Rules.ANIMALS:
		shortest = minf(shortest, stat(animal, "charge_time"))
	var clear := (Rules.PROJECTILE_WINDOW + Rules.DT) / shortest if shortest > 0.0 and shortest < INF else 0.1
	if absf(charge - Rules.PROJECTILE_CHARGE) < clear:
		return Rules.PROJECTILE_CHARGE + clear
	return charge
