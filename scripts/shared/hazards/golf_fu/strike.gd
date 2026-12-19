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
