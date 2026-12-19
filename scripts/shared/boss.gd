class_name Boss
extends Fighter
## A Boss (glossary): the big opponent the whole team fights in Boss Rush
## (ADR 0014). It lives in the Round's shared simulation (RoundSim.boss), so
## every peer steps it the same from the same inputs: all its state is plain
## script variables here (saved by SimState like the rest), its choices come
## only from its own seeded RandomNumberGenerator, and it reads fighters only
## in RoundSim's order.
##
## It extends Fighter so that it is a strike target like any fighter (as the
## Gongball's ball is): RoundSim._combat_targets() lists it, so Swings, Combos,
## projectiles, Flash Cuts, Signatures and Shockwaves reach it through the same
## code, and RoundSim._strike() / _shove() turn what reaches it into damage
## (take_damage) instead of Knockback. It is never in RoundSim.fighters, never
## steps through Fighter.step() and is never moved by a strike. Whatever it
## does to fighters (a charge, its body pushing them aside) happens in its
## boss_step(), called by RoundSim once a tick.
##
## Each Boss has a subclass in scripts/shared/bosses/<boss id>.gd, picked by
## Boss.make() from its id (Rules.BOSSES). This base class stands still.

const DIR := "res://scripts/shared/bosses/%s.gd"
const NO_TARGET := -1

var kind: String = ""        ## its id in Rules.BOSSES
var health: float = 0.0
var max_health: float = 0.0
var _rng := RandomNumberGenerator.new()
## The crumbling rim (Rules.BOSS_FLOOR_*): the floor radius its arena is
## shrinking to (0: none yet), and the warning left before it crumbles.
var floor_to: float = 0.0
var floor_warn: float = 0.0


## The Boss for an id, ready to fight a team of `fighters`.
static func make(boss_id: String, fighters: int) -> Boss:
	var path := DIR % boss_id
	var b: Boss = null
	if Rules.BOSSES.has(boss_id) and ResourceLoader.exists(path):
		b = (load(path) as GDScript).new() as Boss
	if b == null:
		b = Boss.new()
	b.id = Rules.BOSS_ID
	b.kind = boss_id
	b.begin(maxi(1, fighters))
	return b


## Seeds its choices; MatchSim does it from the Match's seed.
func seed_with(value: int) -> void:
	_rng.seed = value


## Sets its health and starting spot for a team of `fighters`.
func begin(_fighters: int) -> void:
	max_health = 1.0
	health = max_health


## Seconds the Round's countdown waits for it first (an opening speech): 0
## for most. RoundSim adds it to Rules.COUNTDOWN unless the players skip it.
func intro_time() -> float:
	return 0.0


## How far its health has fallen: 0 at full, 1 at none.
func rage() -> float:
	return clampf(1.0 - health / maxf(max_health, 0.001), 0.0, 1.0)


func is_defeated() -> bool:
	return state == State.OUT


## Defeated and done with it (the Giant AI's shutdown): RoundSim ends the
## Round only then.
func is_finished() -> bool:
	return is_defeated()


## Before RoundSim looks for strikes by a fighter at `from` on it: a Boss
## bigger than a point (the Giant AI's screen wall) moves pos, its strike
## point, to where it is nearest that fighter. Most stand where they are.
func aim_from(_from: Vector2) -> void:
	pass


## A ball of its own that fighters strike like the Gong Golf ball (the Pearl
## Dragon's Pearl), while it can be struck; null for most. RoundSim lists it
## among the strike targets, so every Swing, projectile and Signature moves it
## through GongBall's code; the Boss moves it in boss_step().
func ball() -> GongBall:
	return null


## The event a strike on its ball makes (RoundSim, instead of "gong_ball_hit").
func ball_hit_event() -> String:
	return "gong_ball_hit"


## Whether it is in its Rage (glossary): its last, fiercest stretch.
func is_raging() -> bool:
	return false


## Whether strikes now do full damage (the boar: Crashed or Stunned).
func is_stunned() -> bool:
	return false


## The Part the last strike was aimed at (a tentacle, a screen; -1: its body
## or a Boss with no Parts), reported with its boss_hit as "part".
func struck_part() -> int:
	return -1


## The damage multiplier on what reaches it now.
func damage_mult() -> float:
	return 1.0


## Once a tick in the fight, after fighters step and shove, before their
## strikes land. Moves the Boss and does whatever it does to fighters.
func boss_step(_sim: RoundSim) -> void:
	pass


## Its own things lying on its arena's floor that the arena should carry
## along as it carries fighters (a ball resting on the Sea of Clouds'
## drifting cloud rides it: CloudSea.round_step). Each is a Fighter (a
## GongBall, say) held in its own state; none by default.
func riders() -> Array[Fighter]:
	return []


## The floor radius its health calls for now (0: its arena never shrinks).
func floor_for_health() -> float:
	return 0.0


## Once a tick from a subclass's boss_step(): when its health calls for a
## smaller floor, it warns (a "boss_floor" event) for Rules.BOSS_FLOOR_WARN,
## then the rim crumbles inward at Rules.BOSS_FLOOR_SHRINK_SPEED. Anyone left
## standing past the new rim falls, as off any edge.
func shrink_floor(sim: RoundSim) -> void:
	var want := floor_for_health()
	if want > 0.0 and want < sim.arena_radius - 0.001 and (floor_to <= 0.0 or want < floor_to - 0.001):
		floor_to = want
		floor_warn = Rules.BOSS_FLOOR_WARN
		sim.events.append({"t": "boss_floor", "r": want, "from": sim.arena_radius, "w": floor_warn,
			"x": pos.x, "z": pos.z})
	if floor_to <= 0.0 or sim.arena_radius <= floor_to + 0.0001:
		return
	if floor_warn > 0.0:
		floor_warn = maxf(0.0, floor_warn - Rules.DT)
		return
	sim.arena_radius = maxf(floor_to, sim.arena_radius - Rules.BOSS_FLOOR_SHRINK_SPEED * Rules.DT)


## Its own hit on fighter f: drains `drain` Balance and knocks f along dir at
## `knock` m/s (harder the lower its Balance), lifted `lift` of that. On a
## fighter already at zero Balance it is a Smash, as a fighter's strike would
## be: Rules.SMASH_MULT harder, Rules.SMASH_LIFT higher, and no Recovery
## (f.smashed says so). Returns whether f was moved.
static func hit_fighter(sim: RoundSim, f: Fighter, dir: Vector2, knock: float, drain: float, lift: float) -> bool:
	var smash := f.balance <= 0.0 and not f.is_rooted()
	var speed := knock * f.wobble() * sim.twists.knock_mult() / f.stat("weight")
	var up := lift
	if smash:
		speed *= Rules.SMASH_MULT
		up *= Rules.SMASH_LIFT
	speed = minf(speed, Rules.KNOCKBACK_SPEED_MAX)
	f.drain_balance(drain)
	var v := Vector3(dir.x * speed, speed * up, dir.y * speed)
	var moved := f.launch(Fighter.smash_velocity(v, sim.arena_radius) if smash else v)
	f.smashed = smash and moved
	if f.smashed:
		f.recovery_time = Rules.RECOVERY_SPENT
		f.smash_out = true
	return moved


## A firecracker burst on its arena this tick (the Shadow Puppet Stage,
## PuppetStage.bursts), at `at`: RoundSim passes each one, after the Hazard's
## round_step. The Boss decides whether it is near enough to flinch. Most
## ignore it.
func notice_burst(_at: Vector3) -> void:
	pass


## Once a tick in the fight, last: after Ring-outs are counted and the
## Round's end is checked, so it can react to this tick's events (the Giant
## AI's Taunts). It must not change fighters.
func after_step(_sim: RoundSim) -> void:
	pass


## Once a tick in the fight, after its body and the arena's solid parts have
## pushed fighters into their places and before their strikes land: whatever
## it does that depends on where fighters stand and what they strike this
## tick (the Giant Octopus's club landing, a Club clash, crabs and barrels
## struck), so it sees the same positions as RoundSim._swing().
func before_strikes(_sim: RoundSim) -> void:
	pass


## Every tick, the fight or not: keeps fighters out of its body.
func push_out(_sim: RoundSim) -> void:
	pass


## A strike or Shockwave by fighter `by` reached it with `amount` of damage
## before its own multiplier. Returns what it took (0 or more), or -1 if it
## cannot be hurt now.
func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated():
		return -1.0
	var dealt := maxf(0.0, amount * damage_mult())
	health = maxf(0.0, health - dealt)
	if health <= 0.0:
		_defeat(sim, by)
	return dealt


func _defeat(sim: RoundSim, by: Fighter) -> void:
	state = State.OUT
	state_time = 0.0
	sim.events.append({"t": "boss_defeated", "by": by.id if by != null else NO_TARGET, "x": pos.x, "z": pos.z})


## What a strike of this charge and drain would take from a fighter's
## Balance: the Boss's damage before its multiplier.
static func strike_damage(swing_charge: float, drain_mult: float) -> float:
	return lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, clampf(swing_charge, 0.0, 1.0)) * drain_mult


# --- As a strike target (Fighter overrides) ---------------------------------

func stat(key: String) -> float:
	match key:
		"radius":
			return hit_radius()
		"weight":
			return Rules.BOSS_WEIGHT
	return super.stat(key)


## How close (to its centre, plus a striker's reach) a strike must get.
func hit_radius() -> float:
	return 1.0


## Never knocked back. RoundSim._strike() deals its damage with the event;
## this is only the fallback for anything else that calls it.
func apply_hit(_dir: Vector2, _swing_charge: float, _power: float, _drain_mult := 1.0, _lift_mult := 1.0,
		_turned_back := false, _arena_radius := Rules.ARENA_RADIUS) -> bool:
	return not is_defeated()


func launch(_velocity: Vector3) -> bool:
	return false


func drain_balance(_amount: float) -> void:
	pass


# --- Snapshot ---------------------------------------------------------------

## What the client draws: [kind, x, z, facing x, facing z, act, act time,
## health, max health, ...the subclass's own].
func to_snapshot() -> Array:
	return [kind, pos.x, pos.z, facing.x, facing.y, 0, 0.0, health, max_health]
