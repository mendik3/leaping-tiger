class_name PropAwakening
extends RefCounted
## Awakened props (glossary: Prop, Awaken): a fighter that dashes THROUGH an
## arena prop wakes it, and for a few seconds the prop works for that fighter:
## Zen Garden's stone rolls at the nearest opponent, a Hot Spring bucket hops
## onto an opponent's head, and so on (each hazard script says what its props
## do). Every awakened prop glows jade with its rune character in the client.
##
## This is the shared part: what counts as a dash, the swept "passed through
## it this tick" test, and the nearest-opponent pick. Server only (it runs
## from Hazard.round_step()), so client prediction is untouched (ADR 0003).
## Awakened effects reach other fighters only through launch() and
## drain_balance(), and never the dasher or its teammates (ADR 0006: every
## pick goes through RoundSim.is_ally()).
##
## Loose props (stone, buckets, crates, tiles) and thin ice let a dashing
## fighter pass straight through them as they wake (a Flash Cut is
## untouchable, so it passes through every loose prop anyway). Solid props
## (Bamboo Grove's stalks, Volcano Rim's boulders) stop the dash where it meets them,
## as before (that is a movement hook the client predicts), and wake from
## that touch: the stalks fall, the boulder breaks loose and rolls.

## Contact slack for solid props (passed()): just enough for rounding.
const SOLID_PAD := 0.02

## Fighter id -> its flat position at the end of last tick (server only).
var _last: Dictionary = {}


## Whether f is dashing this tick: a Dodge roll, a "dash" Signature (Panda's
## Dumpling Avalanche, Rhino's Iron Wall Charge) or a Flash Cut. A Flash Cut that a solid
## stopped this very tick is already in its recovery, so its `cutting` flag
## (set for every tick it moved) counts too. This is the one place to add a
## new kind of dash.
static func is_dashing(f: Fighter) -> bool:
	if f == null or not f.is_in():
		return false
	if f.state == Fighter.State.DODGE or f.cutting or f.is_flash_cutting():
		return true
	return f.state == Fighter.State.SIGNATURE and f.sig_kind() == "dash"


## Call once per tick at the end of the owner's round_step(), after every
## dashers_through() of the tick.
func remember(sim: RoundSim) -> void:
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		_last[id] = Vector2(f.pos.x, f.pos.z)


## Whether f's path this tick (the segment from where it stood last tick to
## where it stands now) came within r of c, plus Rules.WAKE_PAD and, with
## body, f's own radius. Sweeping the segment means a fast dash cannot skip
## past a prop between two ticks. A fighter moving away from c (a dodge that
## starts next to a prop and rolls off) does not count.
##
## With solid, c is something Fighter.step() stops fighters at (a boulder, a
## bamboo cluster): it counts only once the dash is up against it and has
## lost its speed into it, that is, once the client's own prediction has
## stopped it there too. Waking it a tick early would let the server's dash
## carry on through where the client's stopped.
func passed(f: Fighter, c: Vector2, r: float, body := true, solid := false) -> bool:
	var now := Vector2(f.pos.x, f.pos.z)
	var was: Vector2 = _last.get(f.id, now)
	var own := f.stat("radius") if body else 0.0
	if solid:
		if now.distance_to(c) > r + own + SOLID_PAD:
			return false
		var into := Vector2(f.vel.x, f.vel.z).dot((c - now).normalized())
		return into < 0.5 and ((now - was).dot(c - was) > 0.0001 or Vector2(f.vel.x, f.vel.z).length() < 1.0)
	var reach := r + Rules.WAKE_PAD + own
	if Geometry2D.get_closest_point_to_segment(c, was, now).distance_to(c) > reach:
		return false
	return (now - was).dot(c - was) > 0.0001


## The first fighter (in spawn order) dashing through the disc of radius r at
## c this tick, low enough to touch it; null if none. With body false, the
## fighter's centre must cross the disc (crossing a patch of ice), not just
## its edge; with solid, see passed().
func dasher_through(sim: RoundSim, c: Vector2, r: float, ground := 0.0, body := true,
		solid := false) -> Fighter:
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not is_dashing(f) or absf(f.pos.y - ground) > Rules.PROP_CONTACT_HEIGHT:
			continue
		if passed(f, c, r, body, solid):
			return f
	return null


## Whether o is fair game for something `by` awakened: another fighter still
## in, touchable and not by's teammate.
static func is_opponent(sim: RoundSim, by: Fighter, o: Fighter) -> bool:
	return can_target(sim, by, o) and not o.is_untouchable()


## A prop can keep aiming at a fighter who briefly becomes untouchable.
static func can_target(sim: RoundSim, by: Fighter, o: Fighter) -> bool:
	return by != null and o != null and o != by and o.is_in() and not sim.is_ally(by, o)


## Give the return to the parrier and favor the previous sender over bystanders.
static func parry(sim: RoundSim, f: Fighter, sender: Fighter, at: Vector2, kind: String, i: int) -> Fighter:
	f.parry_succeeded()
	var to := sender if can_target(sim, f, sender) else nearest_opponent(sim, f, at)
	sim.events.append({"t": "prop_parry", "k": kind, "i": i, "by": f.id, "to": to.id if to != null else 0,
		"x": at.x, "z": at.y})
	return to


static func return_direction(at: Vector2, to: Fighter, fallback: Vector2) -> Vector2:
	if to != null:
		var offset := Vector2(to.pos.x, to.pos.z) - at
		if offset.length_squared() > 0.0001:
			return offset.normalized()
	return fallback.normalized()


## by's opponent nearest to the spot `from` (ties go to spawn order), or null.
static func nearest_opponent(sim: RoundSim, by: Fighter, from: Vector2) -> Fighter:
	var all := opponents_by_distance(sim, by, from)
	return all[0] if not all.is_empty() else null


## by's opponents, nearest to `from` first (ties in spawn order).
static func opponents_by_distance(sim: RoundSim, by: Fighter, from: Vector2) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for id in sim.fighters:
		var o: Fighter = sim.fighters[id]
		if is_opponent(sim, by, o):
			out.append(o)
	var dist := func(o: Fighter) -> float: return Vector2(o.pos.x, o.pos.z).distance_squared_to(from)
	# A stable insertion sort: a handful of fighters, and ties keep spawn order.
	for k in range(1, out.size()):
		var o := out[k]
		var j := k - 1
		while j >= 0 and dist.call(out[j]) > dist.call(o) + 0.000001:
			out[j + 1] = out[j]
			j -= 1
		out[j + 1] = o
	return out


## Turns the flat velocity v toward the spot `to` from `at` by at most
## turn_rate radians per second and eases its speed toward `speed` (accel
## m/s^2): gentle homing, so a sidestep still beats it.
static func home(v: Vector2, at: Vector2, to: Vector2, turn_rate: float, speed: float, accel: float) -> Vector2:
	var want := to - at
	if want.length_squared() < 0.0001:
		return v
	want = want.normalized()
	var dir := v.normalized() if v.length_squared() > 0.0001 else want
	var turn := clampf(dir.angle_to(want), -turn_rate * Rules.DT, turn_rate * Rules.DT)
	var s := move_toward(v.length(), speed, accel * Rules.DT)
	return dir.rotated(turn) * s
