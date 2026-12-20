class_name Fighter
extends RefCounted
## One fighter's state and its per-tick rules.
##
## step() runs on the server (authoritative) and on the owning client
## (prediction, ADR 0003), so it must stay deterministic and touch only this
## fighter. Anything involving other fighters (hits, shoves) lives in RoundSim
## and runs on the server only.

## FLASH_CUT: the slicing dash of a Flash Cut (untouchable); FLASH_CUT_RECOVERY:
## the open stand-still after it. COMBO: one hit of a Combo (combo_hit says
## which). Appended last so older state numbers hold.
enum State { NORMAL, CHARGING, SWING, DODGE, PARRY, KNOCKBACK, FALLING, OUT, SIGNATURE,
	FLASH_CUT, FLASH_CUT_RECOVERY, COMBO, LEDGE, PROJECTILE }

## Slack when matching a Combo hit's times (Rules.COMBOS, given to 3 decimals)
## against the tick clock.
const COMBO_EPS := 0.005

var id: int = 0
var archetype: String = "medium"
var animal: String = ""  ## its trait applies; "" = archetype only (no trait)
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var facing: Vector2 = Vector2(0, -1)
var state: int = State.NORMAL
var state_time: float = 0.0
var charge: float = 0.0
var balance: float = Rules.BALANCE_MAX
var since_hit: float = 999.0
## Set by apply_hit(): true if that hit was a Smash (it landed at zero balance).
## Server only, read right after the hit; not part of the snapshot.
var smashed: bool = false
## Smashed and not yet rung out (synced, in the flags): a Smash always ends in
## a Ring-out, so until then the fighter cannot come back down on the Arena or
## stop anywhere on it; whatever halts its flight there, it is flung out again.
var smash_out: bool = false
var dodge_cooldown: float = 0.0
var parry_cooldown: float = 0.0
## Remaining lockout after an attack is turned back by a Parry.
var parry_stun_left: float = 0.0
## Stunned (glossary), by the Hot Bao: seconds left. While it holds, the
## fighter can't walk, Swing, charge, Parry, Dodge, Recover or use its
## Signature, and is struck as normal. It waits while the fighter is
## untouchable or rooted (a Signature's untouchable or rooted part, a ledge
## hang), then holds. Set from Twists through stun(), never by another
## Fighter's step().
var stun_left: float = 0.0
## Seconds until another ledge grab is available after climbing.
var ledge_grab_cooldown: float = 0.0
var respawn_protection := 0.0
var dummy_parry := false
var prev_swing: bool = false
var prev_dodge: bool = false
var prev_parry: bool = false
## Gongball's dribble button (InputFrame.dribble): held last tick, how long it
## has been held (s, 0: up), the trap window its press opened (s left) and the
## cooldown after a window that caught nothing (Rules.GONG_TRAP_*). Its own
## fighter's timing only: GongGolf decides what it does to the ball.
var prev_dribble: bool = false
var dribble_held: float = 0.0
var trap_window: float = 0.0
var trap_cooldown: float = 0.0
var prev_signature: bool = false
var sig_cooldown: float = 0.0  ## seconds until the signature can be used again
var sig_buff: float = 0.0      ## seconds left of a "buff" signature (Mouse's Scurry)
## Seconds left of being slowed by cheese stuck to its feet (Xiao Shu's Cheesy
## Scurry, Rules.CHEESE_*): set by RoundSim on the server, synced in the
## snapshot, and applied and counted down here so prediction agrees.
var slow_time: float = 0.0
## Golf-Fu's Front-runner (glossary): set by RoundSim, synced in the snapshot
## (flags), and read here: it can't sprint and walks
## Rules.GOLF_FU_CATCHUP_WALK times its walk.
var front_runner: bool = false
## This tick's walking velocity on the ground (m/s, world x and z), zero when
## not walking. On the tick a Swing or Combo hit is released it is the run
## carried into the hit. Gongball reads it for dribbling and bending shots.
var walk_vel: Vector2 = Vector2.ZERO
var _walked: Vector2 = Vector2.ZERO  ## last tick's walk_vel
## The top walking speed (m/s) of its last walk, before any sprint: what a
## walk_vel is measured against to tell a sprint (Gongball's dribbling).
var walk_top: float = 0.0
## Recovery (glossary): -1 while it is ready; seconds since the fighter used it
## (counting up until it lands); Rules.RECOVERY_SPENT once a Smash took it away.
## Synced in the snapshot (it decides whether prediction may use it).
var recovery_time: float = -1.0
## Combo (glossary): in State.COMBO the hit (1..3) under way; in NORMAL while
## combo_window > 0 the hit just finished (a press now throws the next); 0 with
## no Combo going. combo_queued: Swing was pressed during the hit, so the next
## one follows at once. All three are synced in the snapshot.
var combo_hit: int = 0
var combo_window: float = 0.0
var combo_queued: bool = false

# Outputs of the last step(), read by RoundSim.
var released_swing: float = -1.0  ## charge of a swing released this tick, or -1
var released_projectile := false
var just_fell: bool = false       ## left the arena this tick (a ring-out)
var sig_started: bool = false     ## started its signature this tick
var sig_impact: bool = false      ## its signature strikes (or lands) this tick
## Power Chord (Jade Rabbit): the number (1, 2...) of the chord's later pulse
## that rings out this tick, or 0. The first pulse is the pop-up's sig_impact.
var sig_pulse: int = 0
## Flash Cut (glossary): `cutting` is true on every tick its fighter is in the
## dash, from cut_from to pos (cut_from == pos on the tick it starts);
## cut_started only on that first tick. RoundSim reads them to slice fighters
## and publishes the path in RoundSim.flash_cuts for hazards.
var cutting: bool = false
var cut_started: bool = false
var cut_from: Vector3 = Vector3.ZERO
## Hair Clone (a "clone" signature): where this fighter stood as it vanished,
## the spot its decoy was left on. Set by its own step (so a predicting client
## has it too); not part of the snapshot. RoundSim keeps the decoy itself.
var vanish_at: Vector3 = Vector3.ZERO
## Hair Clone: it reappeared by Swing and is winding up its staff strike
## (in State.SWING, until the strike and its recovery are over).
var staff_poke: bool = false
## Hair Clone: it reappeared by Swing this tick (the wind-up starts).
var staff_started: bool = false
## Hair Clone: the spot its decoy pokes at, taken as it reappeared by Swing:
## where the mouse pointed, or without one the tip of its own staff.
var staff_target: Vector3 = Vector3.ZERO
## Hair Clone: its staff shoots out along its facing this tick
## (RoundSim._staff_strike), with sig_impact.
var staff_strike: bool = false
## Bounce Bounce Pounce (a "bounce" signature): the hop (0-based) whose landing
## strikes this tick, or -1. Output of step(), read by RoundSim.
var bounce_landed: int = -1
## Pouch Punch (a "flurry" signature): the blow (0-based) that lands this
## tick, or -1. Output of step(), read by RoundSim.
var flurry_blow: int = -1
## Pouch Punch's bound this tick: BOUND_TAKEOFF as it springs off,
## BOUND_LANDED as it lands (with sig_impact), else BOUND_NONE. Output of
## step(), read by RoundSim (the take-off and landing effects).
var bound_event: int = 0
const BOUND_NONE := 0
const BOUND_TAKEOFF := 1
const BOUND_LANDED := 2
## Combo: the hit (1..3) that strikes this tick, or 0. Output of step(), read
## by RoundSim._combo().
var combo_strike: int = 0
## Where the current Combo hit started (the mouse's dash runs from here).
## Set by its own step; not part of the snapshot.
var combo_from: Vector3 = Vector3.ZERO

static var _no_hazard: Hazard = null


## Makes this fighter the given animal: its archetype's stats and its trait.
func set_animal(animal_name: String) -> void:
	animal = Rules.clean_animal(animal_name)
	archetype = Rules.archetype_of(animal)


## An archetype stat, with this animal's trait applied.
func stat(key: String) -> float:
	return float(Rules.archetype(archetype)[key]) * mod(key)


## Its walking speed here (m/s) before any sprint or slowing: its archetype's
## with its trait, or the hazard's standard walk (Golf-Fu) for everyone, times
## the hazard's walking multipliers, and a Signature's speed_mult when
## `boost` (a timed boost gives nothing on a standard walk; a slow still does).
func walk_speed(hz: Hazard, boost := 1.0) -> float:
	var standard := hz.standard_walk()
	var speed := standard if standard > 0.0 else stat("speed")
	if standard <= 0.0 or boost < 1.0:
		speed *= boost
	speed *= hz.move_mult(pos) * hz.walk_mult(id, pos)
	if front_runner:
		speed *= Rules.GOLF_FU_CATCHUP_WALK
	return speed


## Whether holding sprint speeds it up now: not while charging, not as the
## Front-runner (who can't Dodge either), and not where the hazard forbids it.
func can_sprint(hz: Hazard) -> bool:
	return state != State.CHARGING and not front_runner and hz.sprint_ok(id, pos)


## This animal's trait multiplier for one of Rules.TRAIT_MODS (1.0 = none).
func mod(key: String) -> float:
	return Rules.trait_mod(animal, key)


## Still standing in the round (not falling and not out).
func is_in() -> bool:
	return state != State.FALLING and state != State.OUT


## Whether the floor is under this fighter (Hazard.on_floor): off it, a
## fighter on its feet falls, a Ring-out.
func over_arena(arena_radius: float, hz: Hazard = null) -> bool:
	var at := Vector2(pos.x, pos.z)
	return hz.on_floor(at, arena_radius) if hz != null else at.length() <= arena_radius


func shove_weight() -> float:
	return stat("weight") * mod("shove_weight")


## How long this fighter's parry is live, with its trait.
func parry_window() -> float:
	return Rules.PARRY_WINDOW * mod("parry_window")


## Inside the parry window: a swing landing now is turned back on the attacker.
func is_parrying() -> bool:
	return (dummy_parry and state == State.NORMAL) or (state == State.PARRY and state_time <= parry_window() + 0.0001)


## This animal's signature (Rules.SIGNATURES); {} if it has none.
func signature() -> Dictionary:
	return Rules.signature(animal)


func sig_kind() -> String:
	return String(signature().get("kind", ""))


## A signature number, e.g. sig_value("speed").
func sig_value(key: String, default := 0.0) -> float:
	return float(signature().get(key, default))


func can_signature() -> bool:
	return sig_cooldown <= 0.0 and not signature().is_empty()


## Mid-signature and out of reach: nothing can hit or launch it (a burrowing
## Rabbit, a vanished Monkey, a fighter dashing in its Flash Cut, any
## Signature in its start-up, Rules.SIG_IFRAMES), or a fighter hanging on a ledge.
func is_untouchable() -> bool:
	if respawn_protection > 0.0001:
		return true
	if state == State.LEDGE:
		return true  # Ledge protection lasts only until the climb or fall.
	if state == State.FLASH_CUT:
		return true  # mid Flash Cut: everything passes through it
	if state != State.SIGNATURE:
		return false
	if is_sig_starting():
		return true
	var k := sig_kind()
	if k == "burrow":
		return is_burrowed()
	if k == "flap":
		return is_gliding()  # Auntie Yaya under her open umbrella: hits glance off it
	return k == "clone" or (k == "leap" and bool(signature().get("untouchable", false)))


## In the start-up of its Signature (Rules.SIG_IFRAMES): untouchable, like a
## Dodge. Worked out from the synced state_time, so prediction agrees.
func is_sig_starting() -> bool:
	return state == State.SIGNATURE and state_time < Rules.sig_iframes(animal) - 0.0001


## Armor (glossary): past its start-up, in the part of its Signature that has
## Armor (Rules.sig_armor_until). A strike drains its Balance but neither
## knocks it back nor stops the move, unless it is a Smash; a Shockwave or a
## hazard cannot launch it.
func is_armored() -> bool:
	return state == State.SIGNATURE and not is_sig_starting() and not is_rooted() \
		and state_time <= Rules.sig_armor_until(animal) + 0.0001


## Underground in a burrow (not yet popped up into its Power Chord).
func is_burrowed() -> bool:
	return state == State.SIGNATURE and sig_kind() == "burrow" and state_time < sig_value("time") - 0.0001


## Vanished in a Hair Clone: untouchable, and opponents are not told where it
## is (ADR 0008); its decoy stands at vanish_at.
func is_hidden() -> bool:
	return state == State.SIGNATURE and sig_kind() == "clone"


## Rooted in a stance: hits drain balance but give no knockback (Crane).
func is_rooted() -> bool:
	return state == State.SIGNATURE and (sig_kind() == "stance" or sig_kind() == "dance")


## In the Lotus Dance (glossary): rooted, and every strike that reaches it is
## turned back on the striker (RoundSim._lotus_counter).
func is_dancing() -> bool:
	return state == State.SIGNATURE and sig_kind() == "dance"


## Passes through other fighters: no sumo shove (Mouse's Scurry, or a Combo
## hit that dashes through, while it dashes).
func is_ghost() -> bool:
	if state == State.COMBO and bool(combo_def().get("pass", false)):
		var h := combo_def()
		return state_time < float(h["startup"]) + float(h["active"]) - COMBO_EPS
	return sig_buff > 0.0 and bool(signature().get("ghost", false))


## The current (or just finished) Combo hit's numbers (Rules.COMBOS); {} if none.
func combo_def() -> Dictionary:
	return Rules.combo_hit(animal, combo_hit)


## Whether this animal has a Combo.
func has_combo() -> bool:
	return Rules.combo_hits(animal) > 0


## A Parry turned this fighter's Combo hit back: the Combo is over. Server only
## (the turn-back's knockback has already ended the hit).
func combo_end() -> void:
	combo_hit = 0
	combo_window = 0.0
	combo_queued = false


## The signature stops early (a stop-dash struck someone). Server only.
func end_signature() -> void:
	if state == State.SIGNATURE:
		vel = Vector3.ZERO
		_enter(State.NORMAL)


## In the dash of a Flash Cut (glossary): untouchable, slicing what it passes.
func is_flash_cutting() -> bool:
	return state == State.FLASH_CUT


## A Parry caught this fighter's Flash Cut: the dash stops here, so the parry's
## push-back can land (RoundSim applies it straight after). Server only.
func flash_cut_caught() -> void:
	if state == State.FLASH_CUT:
		vel = Vector3.ZERO
		_enter(State.NORMAL)


## Stunned (glossary) for `seconds`, by the Hot Bao (Twists) or a Golf-Fu
## temple bell (GolfFuTempleBells). A charge in hand
## is dropped and a Parry ends. A Signature in progress ends too, unless this
## part of it is untouchable or rooted: then the Stun waits for it to end
## (step() does it). Called from the simulation, not another Fighter's step().
func stun(seconds: float) -> void:
	stun_left = maxf(stun_left, seconds)
	if state == State.CHARGING or state == State.PARRY:
		charge = 0.0
		_enter(State.NORMAL)
	elif state == State.SIGNATURE and not is_untouchable() and not is_rooted():
		end_signature()


## Whether the Stun holds this tick: set, and the fighter neither untouchable
## nor rooted (it waits through those). A Boss has its own Stunned (Boss
## overrides this); step() reads _stun_holds(), which no Boss changes.
func is_stunned() -> bool:
	return _stun_holds()


func _stun_holds() -> bool:
	return stun_left > 0.0 and not is_untouchable() and not is_rooted()


## This fighter's parry caught a swing: it is free to act straight away.
func parry_succeeded() -> void:
	parry_cooldown = 0.0
	_enter(State.NORMAL)


## Its dribble press trapped the Gongball: the window closes with no cooldown.
func trap_succeeded() -> void:
	trap_window = 0.0
	trap_cooldown = 0.0


## Inside the trap window of a dribble press (Gongball), on its feet.
func is_trapping() -> bool:
	return trap_window > 0.0 and (state == State.NORMAL or state == State.CHARGING)


## hazard: the arena's hazard; its movement hooks apply here. Null = none.
func step(input: InputFrame, dt: float, arena_radius: float, hazard: Hazard = null) -> void:
	var hz := hazard
	if hz == null:
		if _no_hazard == null:
			_no_hazard = Hazard.new()
		hz = _no_hazard
	released_swing = -1.0
	released_projectile = false
	just_fell = false
	sig_started = false
	sig_impact = false
	staff_strike = false
	staff_started = false
	sig_pulse = 0
	cutting = false
	cut_started = false
	bounce_landed = -1
	flurry_blow = -1
	bound_event = BOUND_NONE
	combo_strike = 0
	_walked = walk_vel
	walk_vel = Vector2.ZERO
	if smash_out and is_in() and state != State.KNOCKBACK:
		# Nothing it was doing keeps a Smashed fighter in.
		if hazard != null and hazard.smash_flies_through():
			skip_out()  # Golf-Fu: rung out where it is
		else:
			_fling_out(arena_radius)
	var swing_pressed := input.swing and not prev_swing
	var dodge_pressed := input.dodge and not prev_dodge
	var parry_pressed := input.parry and not prev_parry
	var sig_pressed := input.signature and not prev_signature
	prev_swing = input.swing
	prev_dodge = input.dodge
	prev_parry = input.parry
	var dribble_pressed := input.dribble and not prev_dribble
	prev_dribble = input.dribble
	dribble_held = dribble_held + dt if input.dribble else 0.0
	prev_signature = input.signature
	if _stun_holds():
		# Stunned (Hot Bao): every button and the stick go dead; it still
		# slides and falls. The buttons' last state is kept above, so one
		# held through the Stun does not fire the moment it ends.
		stun_left = maxf(0.0, stun_left - dt)
		input = InputFrame.new()
		swing_pressed = false
		dodge_pressed = false
		parry_pressed = false
		sig_pressed = false
		dribble_pressed = false
		if state == State.CHARGING or state == State.PARRY:
			charge = 0.0
			_enter(State.NORMAL)
		elif state == State.SIGNATURE:
			end_signature()  # its untouchable or rooted part is over: the Stun lands
	state_time += dt
	since_hit += dt
	dodge_cooldown = maxf(0.0, dodge_cooldown - dt)
	parry_cooldown = maxf(0.0, parry_cooldown - dt)
	trap_cooldown = maxf(0.0, trap_cooldown - dt)
	if trap_window > 0.0:
		trap_window = maxf(0.0, trap_window - dt)
		if trap_window <= 0.0:
			trap_cooldown = Rules.GONG_TRAP_MISS_COOLDOWN  # caught nothing: no always-on trap by tapping
	if dribble_pressed and trap_cooldown <= 0.0 and trap_window <= 0.0 \
			and (state == State.NORMAL or state == State.CHARGING):
		trap_window = Rules.GONG_TRAP_WINDOW  # walking on: no stance, no rooting
	parry_stun_left = maxf(0.0, parry_stun_left - dt)
	ledge_grab_cooldown = maxf(0.0, ledge_grab_cooldown - dt)
	respawn_protection = maxf(0.0, respawn_protection - dt)
	sig_cooldown = maxf(0.0, sig_cooldown - dt)
	sig_buff = maxf(0.0, sig_buff - dt)
	slow_time = maxf(0.0, slow_time - dt)
	if recovery_time >= 0.0 and recovery_time < Rules.RECOVERY_SPENT:
		recovery_time = minf(recovery_time + dt, Rules.RECOVERY_SPENT - 1.0)
	var regen_delay := Rules.BALANCE_REGEN_DELAY * float(Rules.BALANCE_REGEN_DELAY_MULT.get(archetype, 1.0))
	if is_in() and since_hit >= regen_delay:
		var regen_rate := Rules.BALANCE_REGEN * float(Rules.BALANCE_REGEN_MULT.get(archetype, 1.0))
		balance = minf(Rules.BALANCE_MAX, balance + regen_rate * dt)
	if combo_window > 0.0 and state == State.NORMAL:
		combo_window = maxf(0.0, combo_window - dt)
		if combo_window <= 0.0:
			combo_end()  # the window lapsed

	match state:
		State.NORMAL, State.CHARGING:
			if input.aim.length_squared() > 0.0001:
				facing = input.aim.normalized()
			_grounded_control(input, dt, swing_pressed, dodge_pressed, parry_pressed, sig_pressed, hz)
		State.PARRY:
			# A parrying fighter can't walk, but a slope still slides it.
			_drift_only(dt, hz)
			if state_time >= parry_window() + Rules.PARRY_RECOVERY:
				parry_cooldown = Rules.PARRY_COOLDOWN
				_enter(State.NORMAL)
		State.SWING:
			if staff_poke:
				# The Hair Clone's staff strike: wind up, strike, then a swing's recovery.
				var wu := sig_value("staff_windup")
				if state_time >= wu - 0.0001 and state_time - dt < wu - 0.0001:
					sig_impact = true
					staff_strike = true
				if state_time >= wu + Rules.SWING_RECOVERY - 0.0001:
					_enter(State.NORMAL)
			elif state_time >= Rules.SWING_RECOVERY:
				_enter(State.NORMAL)
		State.PROJECTILE:
			_drift_only(dt, hz)
			released_projectile = state_time >= Rules.PROJECTILE_STARTUP - 0.0001 \
				and state_time - dt < Rules.PROJECTILE_STARTUP - 0.0001
			if state_time >= Rules.PROJECTILE_RECOVERY:
				_enter(State.NORMAL)
		State.COMBO:
			_combo_step(input, dt, swing_pressed, hz)
		State.DODGE:
			pos += vel * dt
			_hit_solid(hz)
			if state_time >= Rules.DODGE_TIME * mod("dodge_time"):
				vel = Vector3.ZERO
				dodge_cooldown = Rules.DODGE_COOLDOWN * mod("dodge_cooldown")
				_enter(State.NORMAL)
		State.SIGNATURE:
			if _signature_step(input, dt, arena_radius, hz, sig_pressed, swing_pressed):
				return
		State.FLASH_CUT:
			# Straight on, ignoring slopes and sand; a solid stops it dead.
			cutting = true
			cut_from = pos
			pos += vel * dt
			var blocked := _hit_solid(hz)
			if blocked or state_time >= Rules.FLASH_CUT_TIME - 0.0001:
				vel = Vector3.ZERO
				_enter(State.FLASH_CUT_RECOVERY)
		State.FLASH_CUT_RECOVERY:
			_drift_only(dt, hz)
			if state_time >= Rules.FLASH_CUT_RECOVERY - 0.0001:
				_enter(State.NORMAL)
		State.KNOCKBACK:
			# Duck's Flap is the one signature that works mid-knockback.
			if parry_stun_left <= 0.0 and sig_pressed and can_glide_back():
				_start_signature(input)
				return
			if parry_stun_left <= 0.0 and input.dodge and (pos.y > 0.0 or not over_arena(arena_radius, hz)) and can_recover():
				# Held counts during hitstun, but a grounded slide cannot launch again.
				_start_recovery(arena_radius, hz)
			_knockback(dt, arena_radius, hz)
			return
		State.LEDGE:
			# Release and press Dodge/Space to climb; holding the Recovery button
			# cannot accidentally skip the hang. A caught fighter is invulnerable.
			if dodge_pressed:
				var inward := -hz.rim_outward(Vector2(pos.x, pos.z), arena_radius)
				pos.x += inward.x * (stat("radius") + 0.18)
				pos.z += inward.y * (stat("radius") + 0.18)
				pos.y = 0.0
				vel = Vector3.ZERO
				recovery_time = -1.0
				ledge_grab_cooldown = Rules.LEDGE_GRAB_COOLDOWN
				_enter(State.NORMAL)
			elif state_time >= Rules.LEDGE_HANG_TIME:
				just_fell = true
				vel = Vector3(0, -1.0, 0)
				_enter(State.FALLING)
			return
		State.FALLING:
			vel.y -= Rules.GRAVITY * dt
			pos += vel * dt
			if pos.y < Rules.FALL_OUT_Y:
				_enter(State.OUT)
			return
		State.OUT:
			return

	recovery_time = -1.0  # on its feet: the Recovery is ready again
	if not over_arena(arena_radius, hz):
		_start_falling()


## How much harder this fighter flies at its balance: 1 when steady, 1 + bonus
## at zero, ramping up late (Rules.LOW_BALANCE_CURVE).
func wobble(bonus := Rules.LOW_BALANCE_BONUS) -> float:
	return 1.0 + bonus * pow(1.0 - balance / Rules.BALANCE_MAX, Rules.LOW_BALANCE_CURVE)


## A swing connected. Returns false if the fighter could not be hit.
## drain_mult and lift_mult come from the swinging fighter's trait.
## turned_back: its own strike turned back on it (a Parry's push-back, a Lotus
## Dance's fling), which neither a Signature's start-up nor its Armor stops.
## arena_radius: how wide the Arena is, so a Smash always clears it.
func apply_hit(dir: Vector2, swing_charge: float, power: float, drain_mult := 1.0, lift_mult := 1.0,
		turned_back := false, arena_radius := Rules.ARENA_RADIUS) -> bool:
	if respawn_protection > 0.0001 or state == State.DODGE or not is_in():
		return false
	if is_untouchable() and not (turned_back and is_sig_starting()):
		return false
	var strength := lerpf(Rules.KNOCKBACK_MIN, Rules.KNOCKBACK_MAX, swing_charge) * power * wobble() / stat("weight")
	# A hit on a fighter already at zero balance is a Smash: it sends them flying.
	smashed = balance <= 0.0 and not is_rooted()
	if smashed:
		recovery_time = Rules.RECOVERY_SPENT  # a Smash means "you're gone": no Recovery
		smash_out = true
		strength *= Rules.SMASH_MULT
		lift_mult *= Rules.SMASH_LIFT
	strength = minf(strength, Rules.KNOCKBACK_SPEED_MAX)
	var drain := lerpf(Rules.DRAIN_MIN, Rules.DRAIN_MAX, swing_charge) * drain_mult
	if state == State.CHARGING:
		strength *= mod("charging_knockback")
	if is_armored() and not smashed and not turned_back:
		# Armor: it takes the hit (a little less of it) and carries on with its move.
		balance = maxf(0.0, balance - drain * Rules.SIG_ARMOR_DRAIN_MULT)
		since_hit = 0.0
		return true
	balance = maxf(0.0, balance - drain)
	since_hit = 0.0
	if is_rooted():
		return true  # Crane's stance: it wobbles but does not budge
	charge = 0.0
	var d := dir.normalized()
	vel = Vector3(d.x * strength, strength * Rules.KNOCKBACK_LIFT * lift_mult, d.y * strength)
	if smashed:
		vel = smash_velocity(vel, arena_radius)
	pos.y = maxf(pos.y, 0.0)
	_enter(State.KNOCKBACK)
	return true


## Flings a Smashed fighter (smash_out) off the Arena from where it is: outward
## from the middle (along its flight if it is in the middle), at the least
## Smash launch for this Arena (smash_velocity).
func _fling_out(arena_radius: float) -> void:
	var out := Vector2(pos.x, pos.z)
	if out.length() < 0.5:
		out = Vector2(vel.x, vel.z) if Vector2(vel.x, vel.z).length() > 0.01 else -facing
	out = out.normalized()
	if out.length_squared() < 0.5:
		out = Vector2.RIGHT
	pos.y = maxf(pos.y, 0.0)
	vel = smash_velocity(Vector3(out.x, 0.0, out.y) * 0.01, arena_radius)
	recovery_time = Rules.RECOVERY_SPENT
	_enter(State.KNOCKBACK)


## A Smash's launch raised to its floor (Rules.SMASH_MIN_LIFT, SMASH_MIN_FLIGHT_MARGIN),
## so even the weakest one carries the fighter off an Arena of arena_radius.
## On a wide Arena it goes higher rather than past KNOCKBACK_SPEED_MAX. Keeps
## the direction; a launch with no direction only gets the lift.
static func smash_velocity(v: Vector3, arena_radius := Rules.ARENA_RADIUS) -> Vector3:
	var flight := arena_radius * 2.0 + Rules.SMASH_MIN_FLIGHT_MARGIN
	var up := maxf(maxf(v.y, Rules.SMASH_MIN_LIFT), flight * Rules.GRAVITY / (2.0 * Rules.KNOCKBACK_SPEED_MAX))
	var flat := Vector2(v.x, v.z)
	var min_flat := flight * Rules.GRAVITY / (2.0 * up)
	if flat.length() > 0.0001 and flat.length() < min_flat:
		flat = flat.normalized() * min_flat
	return Vector3(flat.x, up, flat.y)


## Launched by a hazard (a steam vent, say) with this velocity. Server only,
## from Hazard.round_step(). Returns false if the fighter could not be moved.
func launch(velocity: Vector3) -> bool:
	if not is_in() or is_untouchable() or is_rooted() or is_armored():
		return false
	charge = 0.0
	vel = velocity
	pos.y = maxf(pos.y, 0.0)
	_enter(State.KNOCKBACK)
	return true


## Balance lost to a hazard rather than a hit. Also pauses recovery, like a hit.
func drain_balance(amount: float) -> void:
	if respawn_protection > 0.0001 or not is_in() or state == State.LEDGE:
		return
	balance = maxf(0.0, balance - amount)
	since_hit = 0.0


## Rung out without falling (Golf-Fu: it came down on another Leg, see
## GolfFu._skipped): out of the Round at once, waiting to come back.
func skip_out() -> void:
	if is_in():
		just_fell = true
	vel = Vector3.ZERO
	charge = 0.0
	_enter(State.OUT)


## Taken out of the round without falling (for example, the player disconnected).
func eliminate() -> void:
	if is_in():
		just_fell = true
	_enter(State.OUT)


func to_array() -> Array:
	var flags := int(prev_swing) | (int(prev_dodge) << 1) | (int(prev_parry) << 2) | (int(prev_signature) << 3) \
		| (int(combo_queued) << 4) | (int(smash_out) << 5) | (int(front_runner) << 6) | (int(prev_dribble) << 7)
	return [id, pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, facing.x, facing.y,
		state, state_time, charge, balance, since_hit, dodge_cooldown, flags, parry_cooldown,
		sig_cooldown, sig_buff, slow_time, recovery_time, combo_hit, combo_window, parry_stun_left, ledge_grab_cooldown,
		respawn_protection, stun_left]


func apply_array(a: Array) -> void:
	id = int(a[0])
	pos = Vector3(float(a[1]), float(a[2]), float(a[3]))
	vel = Vector3(float(a[4]), float(a[5]), float(a[6]))
	facing = Vector2(float(a[7]), float(a[8]))
	state = int(a[9])
	state_time = float(a[10])
	charge = float(a[11])
	balance = float(a[12])
	since_hit = float(a[13])
	dodge_cooldown = float(a[14])
	var flags := int(a[15])
	prev_swing = flags & 1 != 0
	prev_dodge = flags & 2 != 0
	prev_parry = flags & 4 != 0
	prev_dribble = flags & 128 != 0
	prev_signature = flags & 8 != 0
	combo_queued = flags & 16 != 0
	smash_out = flags & 32 != 0
	front_runner = flags & 64 != 0
	parry_cooldown = float(a[16])
	sig_cooldown = float(a[17]) if a.size() > 17 else 0.0
	sig_buff = float(a[18]) if a.size() > 18 else 0.0
	slow_time = float(a[19]) if a.size() > 19 else 0.0
	recovery_time = float(a[20]) if a.size() > 20 else -1.0
	combo_hit = int(a[21]) if a.size() > 21 else 0
	combo_window = float(a[22]) if a.size() > 22 else 0.0
	parry_stun_left = float(a[23]) if a.size() > 23 else 0.0
	ledge_grab_cooldown = float(a[24]) if a.size() > 24 else 0.0
	respawn_protection = float(a[25]) if a.size() > 25 else 0.0
	stun_left = float(a[26]) if a.size() > 26 else 0.0


func _grounded_control(input: InputFrame, dt: float, swing_pressed: bool, dodge_pressed: bool, parry_pressed: bool, sig_pressed: bool, hz: Hazard) -> void:
	# Golf-Fu's Front-runner can't Dodge (a full charge still Flash Cuts).
	var flash_cut := state == State.CHARGING and charge >= Rules.FULL_CHARGE
	if dodge_pressed and dodge_cooldown <= 0.0 and (not front_runner or flash_cut):
		if flash_cut:
			_start_flash_cut()  # the full charge goes into a Flash Cut, not a spin
			return
		var dir := input.move if input.move.length_squared() > 0.01 else facing
		dir = dir.normalized()
		vel = Vector3(dir.x, 0.0, dir.y) * Rules.DODGE_SPEED
		charge = 0.0
		_enter(State.DODGE)
		return
	if sig_pressed and can_signature():
		_start_signature(input)  # cancels a charging swing, like a parry
		if state == State.SIGNATURE:
			return
	if parry_pressed and parry_cooldown <= 0.0:
		charge = 0.0  # parrying mid-charge cancels the swing (a feint)
		_enter(State.PARRY)
		return
	if state == State.CHARGING:
		if input.swing:
			charge = minf(1.0, charge + dt / stat("charge_time"))
		elif state_time <= Rules.COMBO_TAP_TIME + 0.0001 and has_combo():
			# Released as a tap: not a weak Swing but a Combo's first hit.
			charge = 0.0
			walk_vel = _walked
			_start_combo_hit(1, input)
			return
		else:
			walk_vel = _walked
			var on_time := Rules.projectile_ready(charge, stat("charge_time"))
			if not on_time:
				released_swing = maxf(charge, Rules.SWING_MIN_CHARGE)
			charge = 0.0
			_enter(State.PROJECTILE if on_time else State.SWING)
			return
	elif swing_pressed:
		if combo_window > 0.0 and combo_hit >= 1 and combo_hit < Rules.combo_hits(animal):
			_start_combo_hit(combo_hit + 1, input)  # pressed in the window: the next hit
			return
		charge = 0.0
		_enter(State.CHARGING)

	var held := hz.hold_move_mult(self, input.dribble)  # Gongball's held dribble: slower, no sprint or boost
	var speed := walk_speed(hz, sig_value("speed_mult", 1.0) if sig_buff > 0.0 and held >= 1.0 else 1.0) * held
	if slow_time > 0.0:
		speed *= Rules.CHEESE_SLOW_MULT  # cheese stuck to its feet
	if state == State.CHARGING:
		speed *= Rules.CHARGE_MOVE_MULT
	walk_top = speed
	if input.sprint and held >= 1.0 and can_sprint(hz):
		speed *= Rules.SPRINT_MOVE_MULT
	var mv := input.move.limit_length(1.0)
	var drift := hz.drift(pos)
	var walk := _slip(mv * speed, dt, hz)
	walk_vel = walk
	pos.x += (walk.x + drift.x) * dt
	pos.z += (walk.y + drift.y) * dt
	pos = hz.resolve_solid(pos, stat("radius"))


## Walking in a rain puddle (Elephant's Monsoon Trumpet, Hazard.slippery) or
## on a slippery surface (Hazard.grip): the fighter's speed only follows the
## stick by Rules.PUDDLE_GRIP (or the surface's grip) m/s per second, kept in
## vel, so it slides on, like on ice. From a standstill it sets off at once.
## Sure-footed, vel stays zero and walking is `want` as ever. Returns the
## walking velocity to move by.
func _slip(want: Vector2, dt: float, hz: Hazard) -> Vector2:
	var grip := Rules.PUDDLE_GRIP if hz.slippery(pos) else hz.grip(id, pos)
	if grip <= 0.0:
		vel.x = 0.0
		vel.z = 0.0
		return want
	var cur := Vector2(vel.x, vel.z)
	cur = want if cur.length_squared() < 0.0001 else cur.move_toward(want, grip * dt)
	vel.x = cur.x
	vel.z = cur.y
	return cur


## Flash Cut: a straight dash along facing (the aim), spending the charge.
func _start_flash_cut() -> void:
	charge = 0.0
	dodge_cooldown = Rules.FLASH_CUT_COOLDOWN
	vel = Vector3(facing.x, 0.0, facing.y) * (Rules.FLASH_CUT_DISTANCE / Rules.FLASH_CUT_TIME)
	cutting = true
	cut_started = true
	cut_from = pos
	_enter(State.FLASH_CUT)


func _start_signature(input: InputFrame) -> void:
	combo_end()  # a Signature ends a Combo (a "buff" keeps the state, so say so here)
	sig_cooldown = sig_value("cooldown")
	sig_started = true
	charge = 0.0
	match sig_kind():
		"buff":
			sig_buff = sig_value("time")
			if state == State.CHARGING:
				_enter(State.NORMAL)
			return  # no state of its own: the fighter keeps walking and swinging
		"dash":
			vel = Vector3(facing.x, 0.0, facing.y) * sig_value("speed")
		"leap":
			var t := sig_value("time")
			var across := sig_value("distance") / t
			vel = Vector3(facing.x * across, Rules.GRAVITY * t * 0.5, facing.y * across)
		"clone":
			vel = Vector3.ZERO
			vanish_at = pos
		"bounce":
			_bounce_vel(0, 0.0)
		"flurry":
			# Pouch Punch bounds along the aim as pressed; the bound cannot be steered.
			if input.aim.length_squared() > 0.0001:
				facing = input.aim.normalized()
			vel = Vector3.ZERO
		"flap":
			# Keep a little of any launch, steer with the move stick, hop up.
			var steer := input.move.limit_length(1.0) * sig_value("steer")
			var keep := Rules.FLAP_KEEP
			var lift := maxf(sig_value("lift"), Rules.RECOVERY_LIFT) if pos.y < 0.0 else sig_value("lift")
			vel = Vector3(vel.x * keep + steer.x, lift, vel.z * keep + steer.y)
		_:
			vel = Vector3.ZERO
	_enter(State.SIGNATURE)


## One tick of a running signature. Returns true when it already handled the
## edge (an airborne fighter is not over the arena or off it until it lands).
func _signature_step(input: InputFrame, dt: float, arena_radius: float, hz: Hazard, sig_pressed := false,
		swing_pressed := false) -> bool:
	var t := sig_value("time")
	match sig_kind():
		"dash":
			if bool(signature().get("carry", false)):
				_avalanche_step(input, dt, arena_radius, hz)
				return false
			if sig_value("stomp_time") > 0.0:
				_charge_step(dt, hz)
				return false
			if bool(signature().get("steer", false)) and input.aim.length_squared() > 0.0001:
				facing = input.aim.normalized()
				vel = Vector3(facing.x, 0.0, facing.y) * sig_value("speed")
			pos += vel * dt
			_hit_solid(hz)
			if state_time >= t:
				end_signature()
		"flap":
			return _glide_step(input, dt, arena_radius, hz, sig_pressed)
		"leap":
			vel.y -= Rules.GRAVITY * dt
			pos += vel * dt
			_hit_solid(hz)
			if pos.y > 0.0:
				return true
			pos.y = 0.0
			sig_impact = true
			end_signature()
			if not over_arena(arena_radius, hz):
				_start_falling()
			return true
		"strike":
			_drift_only(dt, hz)
			var w := sig_value("windup")
			if state_time >= w and state_time - dt < w:
				sig_impact = true
			if state_time >= t:
				end_signature()
		"stance":
			_drift_only(dt, hz)
			if state_time >= t:
				end_signature()
		"clone":
			# Vanished: walks freely (a little faster), then reappears when the
			# time is up or the signature is pressed again; that is the tick the
			# decoy spins (sig_impact, RoundSim). Swing reappears too, striking
			# with the staff (staff_strike).
			if input.aim.length_squared() > 0.0001:
				facing = input.aim.normalized()
			var speed := walk_speed(hz, sig_value("speed_mult", 1.0))
			var mv := input.move.limit_length(1.0)
			var drift := hz.drift(pos)
			pos.x += (mv.x * speed + drift.x) * dt
			pos.z += (mv.y * speed + drift.y) * dt
			pos = hz.resolve_solid(pos, stat("radius"))
			var ready := state_time >= sig_value("min_time") - 0.0001
			if state_time >= t - 0.0001 or (sig_pressed and ready):
				sig_impact = true
				end_signature()
			elif swing_pressed and ready:
				# Swing reappears, winding up the staff strike (State.SWING above).
				staff_started = true
				var reach := input.aim_dist if input.aim_dist > 0.0 and input.aim.length_squared() > 0.0001 \
					else sig_value("staff_range")
				staff_target = pos + Vector3(facing.x, 0.0, facing.y) * reach
				vel = Vector3.ZERO
				_enter(State.SWING)
				staff_poke = true
		"bounce":
			return _bounce_step(input, dt, arena_radius, hz)
		"dance":
			_dance_step(input, dt, hz)
		"flurry":
			return _flurry_step(input, dt, arena_radius, hz)
		"burrow":
			_burrow_step(input, dt, hz)
		"beam":
			_beam_step(input, dt, hz)
		_:
			end_signature()
	return false


## Horn Beam (a "beam" signature, Princess Sparkle): she stands, rearing up for
## the windup, then the beam fires along her facing, which turns toward the aim
## at most `turn` degrees a second. Each pulse (the first beam tick, then every
## `pulse_every` s) is a sig_impact: RoundSim._horn_beam strikes the lane.
func _beam_step(input: InputFrame, dt: float, hz: Hazard) -> void:
	_drift_only(dt, hz)
	if is_beaming():
		if input.aim.length_squared() > 0.0001:
			var most := deg_to_rad(sig_value("turn")) * dt
			facing = facing.rotated(clampf(facing.angle_to(input.aim), -most, most)).normalized()
		var n := beam_pulse()
		var before := state_time - dt - sig_value("windup")
		if (n == 0 and before < -0.0001) or (before >= -0.0001 and n > floori((before + 0.0001) / sig_value("pulse_every"))):
			sig_impact = true
	if state_time >= sig_value("time") - 0.0001:
		end_signature()


## Firing the beam of its Horn Beam (past the windup, within beam_time).
func is_beaming() -> bool:
	if state != State.SIGNATURE or sig_kind() != "beam":
		return false
	var into := state_time - sig_value("windup")
	return into >= -0.0001 and into < sig_value("beam_time") - 0.0001


## Which pulse (0 = the first) of its Horn Beam the beam is on; -1 if not beaming.
func beam_pulse() -> int:
	if not is_beaming():
		return -1
	return floori((state_time - sig_value("windup") + 0.0001) / sig_value("pulse_every"))


## Dumpling Avalanche (Panda, a "dash" with `carry`): rolls where it aims,
## growing (roll_size), until it bounces: its edge reaches the Arena's edge, it
## runs into a solid, or its time is up. Bouncing ends the roll as a little
## hop back (KNOCKBACK) and is its sig_impact: RoundSim flings the riders then.
func _avalanche_step(input: InputFrame, dt: float, arena_radius: float, hz: Hazard) -> void:
	if input.aim.length_squared() > 0.0001:
		facing = input.aim.normalized()
	vel = Vector3(facing.x, 0.0, facing.y) * sig_value("speed")
	pos += vel * dt
	var at := Vector2(pos.x, pos.z)
	if _hit_solid(hz):
		_bounce(-facing)
	elif not hz.on_floor(at, arena_radius, stat("radius") * roll_size()):
		var inward := hz.floor_inward(at, arena_radius)
		_bounce(inward if inward.length_squared() > 0.0001 else -facing)
	elif state_time >= sig_value("time") - 0.0001:
		_bounce(-facing)


## The rolling ball's size now, as a multiple of the fighter's own (1 at the
## start, the signature's `grow` at the end of its time). 1 when not rolling.
func roll_size() -> float:
	if state != State.SIGNATURE or not bool(signature().get("carry", false)):
		return 1.0
	return lerpf(1.0, sig_value("grow", 1.0), clampf(state_time / maxf(0.01, sig_value("time")), 0.0, 1.0))


func _bounce(away: Vector2) -> void:
	var b := sig_value("bounce")
	var d := away.normalized()
	vel = Vector3(d.x * b, b * Rules.ROLL_BOUNCE_LIFT, d.y * b)
	sig_impact = true
	_enter(State.KNOCKBACK)


## Iron Wall Charge (Rhino, a "dash" with `stomp_time`): straight on for its
## time, or until a solid stops it, then it stands and stomps (sig_impact on
## the tick the charge ends; RoundSim strikes all round) for `stomp_time`. A
## solid jumps the clock to the stomp, so the stomp phase is always
## state_time >= time (is_stomping), which a snapshot carries.
func _charge_step(dt: float, hz: Hazard) -> void:
	var t := sig_value("time")
	if state_time - dt < t - 0.0001:
		pos += vel * dt
		if _hit_solid(hz) or state_time >= t - 0.0001:
			vel = Vector3.ZERO
			state_time = maxf(state_time, t)
			sig_impact = true
		return
	_drift_only(dt, hz)
	if state_time >= t + sig_value("stomp_time") - 0.0001:
		end_signature()


## In the stomp at the end of an Iron Wall Charge (from the tick it lands).
func is_stomping() -> bool:
	return state == State.SIGNATURE and sig_value("stomp_time") > 0.0 and state_time >= sig_value("time") - 0.0001
## Jade Rabbit's Power Chord (a "burrow" signature): underground for `time`,
## walking at `speed`, then it pops up (sig_impact) and, with `chord_time`,
## stands playing for that long while its later pulses ring out (sig_pulse).
func _burrow_step(input: InputFrame, dt: float, hz: Hazard) -> void:
	var t := sig_value("time")
	if state_time - dt < t - 0.0001:
		if input.aim.length_squared() > 0.0001:
			facing = input.aim.normalized()
		var mv := input.move.limit_length(1.0) * sig_value("speed")
		pos.x += mv.x * dt
		pos.z += mv.y * dt
		pos = hz.resolve_solid(pos, stat("radius"))
		if state_time >= t - 0.0001:
			sig_impact = true
			if sig_value("chord_time") <= 0.0:
				end_signature()
		return
	# Popped up: planted, playing the chord.
	_drift_only(dt, hz)
	var since := state_time - t
	var gap := sig_value("pulse_gap")
	for k in range(1, int(sig_value("pulses"))):
		var at := gap * k - 0.0001
		if since >= at and since - dt < at:
			sig_pulse = k
	if since >= sig_value("chord_time") - 0.0001:
		end_signature()


## Auntie Yaya's Umbrella Glide (a "flap" signature): a hop that steers toward
## the move stick; with `glide` the open umbrella then holds the fall to
## Rules.UMBRELLA_SINK until `time` runs out or the signature is pressed again
## after `min_time` (that jumps the clock to `time`, so the closed umbrella is
## in the synced state_time). Landing is its impact (the whack, RoundSim).
## Returns true: it handles the edge itself, like a leap.
func _glide_step(input: InputFrame, dt: float, arena_radius: float, hz: Hazard, sig_pressed: bool) -> bool:
	var t := sig_value("time")
	var glide := bool(signature().get("glide", false))
	if glide and sig_pressed and state_time < t and state_time >= sig_value("min_time") - 0.0001:
		state_time = t  # the umbrella snaps shut: she drops
	var previous_y := pos.y
	var steer := input.move.limit_length(1.0) * sig_value("steer")
	vel.x = move_toward(vel.x, steer.x, Rules.FLAP_STEER_ACCEL * dt)
	vel.z = move_toward(vel.z, steer.y, Rules.FLAP_STEER_ACCEL * dt)
	var gravity := Rules.GRAVITY * (Rules.OFFSTAGE_GRAVITY_MULT if pos.y < 0.0 else 1.0)
	vel.y -= gravity * dt
	if glide and is_gliding():
		vel.y = maxf(vel.y, -Rules.UMBRELLA_SINK)
	pos += vel * dt
	_hit_solid(hz)
	if previous_y < 0.0 and pos.y < 0.0 and _try_grab_ledge(arena_radius, is_gliding(), hz):
		return true
	if previous_y < 0.0 and pos.y < 0.0:
		_keep_outside_rim(arena_radius, hz)
	if pos.y > 0.0:
		return true
	if not over_arena(arena_radius, hz) and pos.y >= Rules.UMBRELLA_RECOVER_MIN_Y \
			and (vel.y > 0.0 or (glide and is_gliding())):
		return true  # below the rim, off the Arena: still rising, or floating back under the umbrella
	if not over_arena(arena_radius, hz):
		end_signature()
		_start_falling()
		return true
	pos.y = 0.0
	sig_impact = true
	end_signature()
	return true


## Floating under Auntie Yaya's open umbrella (Umbrella Glide).
func is_gliding() -> bool:
	return state == State.SIGNATURE and sig_kind() == "flap" and bool(signature().get("glide", false)) \
		and state_time < sig_value("time") - 0.0001


# --- Bounce Bounce Pounce (Tiger) ---------------------------------------------

## The hops of a "bounce" signature (Rules.SIGNATURES).
func _bounce_hops() -> Array:
	return signature().get("hops", [])


## Which hop is in the air at t seconds into the move (the last once all are done).
func _bounce_hop_at(t: float) -> int:
	var hops := _bounce_hops()
	var end := 0.0
	for i in hops.size():
		end += float(hops[i]["time"])
		if t < end - 0.0001:
			return i
	return hops.size() - 1


## Seconds into the move at which hop i lands.
func _bounce_end(i: int) -> float:
	var hops := _bounce_hops()
	var end := 0.0
	for k in i + 1:
		end += float(hops[k]["time"])
	return end


## The velocity of hop i, tau seconds after it left the ground (for the look:
## the height itself is worked out exactly from the clock).
func _bounce_vel(i: int, tau: float) -> void:
	var h: Dictionary = _bounce_hops()[i]
	var t := float(h["time"])
	var across := float(h["distance"]) / t
	vel = Vector3(facing.x * across, Rules.GRAVITY * (t * 0.5 - tau), facing.y * across)


## One tick of Bounce Bounce Pounce: chained hops along facing, which follows
## the aim. Each hop's height comes straight from the clock (a parabola that
## lands exactly when its time is up), so a replay from any snapshot agrees.
## On the tick a hop lands, bounce_landed names it (RoundSim strikes); the next
## hop springs off at once, and the last one ends the move. Always handles the
## edge itself: only a landing can leave the Arena.
func _bounce_step(input: InputFrame, dt: float, arena_radius: float, hz: Hazard) -> bool:
	if input.aim.length_squared() > 0.0001:
		facing = input.aim.normalized()
	var hops := _bounce_hops()
	var i := _bounce_hop_at(state_time - dt)
	var h: Dictionary = hops[i]
	var t := float(h["time"])
	var across := float(h["distance"]) / t
	pos.x += facing.x * across * dt
	pos.z += facing.y * across * dt
	var end := _bounce_end(i)
	if state_time < end - 0.0001:
		var tau := state_time - (end - t)
		pos.y = 0.5 * Rules.GRAVITY * tau * (t - tau)
		_bounce_vel(i, tau)
		_hit_solid(hz)
		return true
	pos.y = 0.0
	_hit_solid(hz)
	bounce_landed = i
	sig_impact = true
	if i == hops.size() - 1 or not over_arena(arena_radius, hz):
		end_signature()
		if not over_arena(arena_radius, hz):
			_start_falling()
	else:
		_bounce_vel(i + 1, state_time - end)
	return true


# --- Lotus Dance (Crane) ------------------------------------------------------

## One tick of the Lotus Dance: on one leg, gliding slowly with the move stick
## (a slope still drifts it), until the time is up.
func _dance_step(input: InputFrame, dt: float, hz: Hazard) -> void:
	if input.aim.length_squared() > 0.0001:
		facing = input.aim.normalized()
	var speed := walk_speed(hz, sig_value("speed_mult"))
	var mv := input.move.limit_length(1.0)
	var drift := hz.drift(pos)
	pos.x += (mv.x * speed + drift.x) * dt
	pos.z += (mv.y * speed + drift.y) * dt
	pos = hz.resolve_solid(pos, stat("radius"))
	if state_time >= sig_value("time") - 0.0001:
		end_signature()


# --- Pouch Punch (Kangaroo) ---------------------------------------------------

## One tick of Pouch Punch. First the bound (if it has one): it crouches for
## `crouch`, then bounds `hop` m along facing (fixed at the press) over
## `hop_time`, its height straight from the clock (a parabola landing exactly
## when the time is up), so a replay from any snapshot agrees. On landing it
## falls if it is off the Arena. Then it steps forward along facing (which
## follows the aim) until `plant`, and stands on its tail for the kick.
## flurry_blow names the blow landing this tick (RoundSim strikes); the move
## ends at its time. Returns true while it handles the edge itself (airborne).
func _flurry_step(input: InputFrame, dt: float, arena_radius: float, hz: Hazard) -> bool:
	var hop_time := sig_value("hop_time")
	var crouch := sig_value("crouch")
	if hop_time > 0.0 and state_time - dt < crouch + hop_time - 0.0001:
		var tau := clampf(state_time - crouch, 0.0, hop_time)
		if tau <= 0.0:
			vel = Vector3.ZERO  # crouching: the Telegraph
			_drift_only(dt, hz)
			return false
		var tau0 := clampf(state_time - dt - crouch, 0.0, hop_time)
		if tau0 <= 0.0:
			bound_event = BOUND_TAKEOFF
		var across := sig_value("hop") / hop_time
		pos.x += facing.x * across * (tau - tau0)
		pos.z += facing.y * across * (tau - tau0)
		if tau < hop_time - 0.0001:
			pos.y = 0.5 * Rules.GRAVITY * tau * (hop_time - tau)
			vel = Vector3(facing.x * across, Rules.GRAVITY * (hop_time * 0.5 - tau), facing.y * across)
			_hit_solid(hz)
			return true
		pos.y = 0.0
		vel = Vector3.ZERO
		_hit_solid(hz)
		bound_event = BOUND_LANDED
		sig_impact = true
		if not over_arena(arena_radius, hz):
			end_signature()
			_start_falling()
		return true
	if state_time < sig_value("plant") - 0.0001:
		if input.aim.length_squared() > 0.0001:
			facing = input.aim.normalized()
		vel = Vector3(facing.x, 0.0, facing.y) * sig_value("step")
		pos.x += vel.x * dt
		pos.z += vel.z * dt
		_hit_solid(hz)
	else:
		vel = Vector3.ZERO
		_drift_only(dt, hz)
	var blows: Array = signature().get("blows", [])
	for b in blows.size():
		var at := float(blows[b]["at"])
		if state_time >= at - 0.0001 and state_time - dt < at - 0.0001:
			flurry_blow = b
			sig_impact = true
	if state_time >= sig_value("time") - 0.0001:
		end_signature()
	return false


# --- Combo (glossary: Combo) -------------------------------------------------

## Throws hit n of this animal's Combo: faces the aim, then the hit runs in
## _combo_step.
func _start_combo_hit(n: int, input: InputFrame) -> void:
	if input.aim.length_squared() > 0.0001:
		facing = input.aim.normalized()
	combo_hit = n
	combo_window = 0.0
	combo_queued = false
	combo_from = pos
	vel = Vector3.ZERO
	_enter(State.COMBO)


## One tick of a Combo hit (Rules.COMBOS): steps `step` metres along facing
## over the startup (a solid stops it; off the edge it falls, like a Dodge),
## strikes on the tick the startup ends (combo_strike, RoundSim), and holds for
## the active and recovery times. A Swing press during the hit queues the next
## one, which follows at once; otherwise the window opens (State.NORMAL with
## combo_window), unless Swing is still held: then it charges, ending the Combo.
func _combo_step(input: InputFrame, dt: float, swing_pressed: bool, hz: Hazard) -> void:
	var h := combo_def()
	if h.is_empty():
		combo_end()
		_enter(State.NORMAL)
		return
	var n := combo_hit
	var last := n >= Rules.combo_hits(animal)
	if swing_pressed and not last:
		combo_queued = true
	var startup := float(h["startup"])
	var moving := clampf(state_time, 0.0, startup) - clampf(state_time - dt, 0.0, startup)
	if moving > 0.0 and float(h["step"]) > 0.0:
		var speed := float(h["step"]) / startup
		vel = Vector3(facing.x, 0.0, facing.y) * speed
		pos.x += vel.x * moving
		pos.z += vel.z * moving
		_hit_solid(hz)
	else:
		vel = Vector3.ZERO
		_drift_only(dt, hz)
	if state_time >= startup - COMBO_EPS and state_time - dt < startup - COMBO_EPS:
		combo_strike = n
	if state_time < startup + float(h["active"]) + float(h["recovery"]) - COMBO_EPS:
		return
	vel = Vector3.ZERO
	if combo_queued and not last:
		_start_combo_hit(n + 1, input)
	elif input.swing:
		charge = 0.0
		_enter(State.CHARGING)  # held on: a charge, and the Combo is over
	else:
		_enter(State.NORMAL)
		if last:
			combo_end()
		else:
			combo_window = Rules.COMBO_WINDOW


## Standing still: only a slope's drift moves the fighter.
func _drift_only(dt: float, hz: Hazard) -> void:
	var drift := hz.drift(pos)
	pos.x += drift.x * dt
	pos.z += drift.y * dt
	pos = hz.resolve_solid(pos, stat("radius"))


func _knockback(dt: float, arena_radius: float, hz: Hazard) -> void:
	var previous_y := pos.y
	var gravity := Rules.GRAVITY * (Rules.OFFSTAGE_GRAVITY_MULT if pos.y < 0.0 else 1.0)
	vel.y -= gravity * dt
	pos += vel * dt
	_hit_solid(hz)
	if previous_y < 0.0 and pos.y < 0.0 and _try_grab_ledge(arena_radius, recovery_time >= 0.0 and recovery_time < Rules.RECOVERY_SPENT, hz):
		return
	if previous_y < 0.0 and pos.y < 0.0:
		_keep_outside_rim(arena_radius, hz)
	if pos.y > 0.0:
		return
	# Already below the floor's level since last tick, it cannot land: a floor
	# it drifts under (a separate cloud; the main rim keeps it outside above)
	# is solid from below too.
	if not over_arena(arena_radius, hz) or (previous_y < 0.0 and pos.y < 0.0 and not _rising_recovery()):
		if pos.y >= Rules.RECOVERY_MIN_Y and recovery_time < Rules.RECOVERY_SPENT:
			return  # Allow an unused or already-started Recovery to clear the rim.
		if can_glide_back():
			return  # Auntie Yaya can still open her umbrella and float back
		_start_falling()
		return
	# A Recovery below the platform must actually rise to its surface before landing.
	if pos.y < 0.0 and _rising_recovery():
		return
	if smash_out:
		if hz.smash_flies_through():
			skip_out()  # Golf-Fu: rung out where it comes down
		else:
			_fling_out(arena_radius)  # a Smash never lands back on the Arena
		return
	# Back over the Arena.
	pos.y = 0.0
	vel.y = 0.0
	recovery_time = -1.0
	var flat := Vector2(vel.x, vel.z)
	var friction := Rules.GROUND_FRICTION * mod("knockback_friction") * hz.friction_mult(pos)
	if hz.slippery(pos):
		friction *= Rules.PUDDLE_FRICTION_MULT  # a rain puddle: it slides on, like ice
	var speed := maxf(0.0, flat.length() - friction * dt)
	if speed < Rules.KNOCKBACK_END_SPEED:
		vel = Vector3.ZERO
		if parry_stun_left <= 0.0:
			_enter(State.NORMAL)
	else:
		flat = flat.normalized() * speed
		vel.x = flat.x
		vel.z = flat.y


## Flying up in a Recovery it has started.
func _rising_recovery() -> bool:
	return vel.y > 0.0 and recovery_time >= 0.0 and recovery_time < Rules.RECOVERY_SPENT


## Catch the rim only while moving toward it, close enough to reach, and after
## beginning a Recovery or Glide. A Smash and a spent grab cannot catch it.
func _try_grab_ledge(arena_radius: float, eligible: bool, hz: Hazard) -> bool:
	if not eligible or ledge_grab_cooldown > 0.0 or parry_stun_left > 0.0 or recovery_time >= Rules.RECOVERY_SPENT or pos.y < -Rules.LEDGE_GRAB_DEPTH:
		return false
	var radial := Vector2(pos.x, pos.z)
	if radial.length_squared() < 0.0001 or not hz.under_floor(radial, arena_radius):
		return false
	var outward := hz.rim_outward(radial, arena_radius)
	if Vector2(vel.x, vel.z).dot(outward) >= -0.01:
		return false
	var hang := hz.ledge_spot(radial, arena_radius, 0.01)
	pos = Vector3(hang.x, -Rules.LEDGE_HANG_DEPTH, hang.y)
	facing = -outward
	vel = Vector3.ZERO
	recovery_time = Rules.RECOVERY_SPENT  # one catch per airtime; reset after climbing
	_enter(State.LEDGE)
	return true


## The arena is solid from below: don't enter its footprint until above the rim.
func _keep_outside_rim(arena_radius: float, hz: Hazard) -> void:
	var radial := Vector2(pos.x, pos.z)
	if hz.under_floor(radial, arena_radius):
		var outside := hz.ledge_spot(radial if radial.length_squared() > 0.0001 else -facing, arena_radius, 0.01)
		pos.x = outside.x
		pos.z = outside.y


## Auntie Yaya, knocked off past the rim, can still open her Umbrella Glide
## and float back: it is ready, she was not Smashed, and she has not sunk
## below Rules.UMBRELLA_RECOVER_MIN_Y.
func can_glide_back() -> bool:
	return state == State.KNOCKBACK and parry_stun_left <= 0.0 and sig_kind() == "flap" and bool(signature().get("glide", false)) \
		and can_signature() and recovery_time < Rules.RECOVERY_SPENT and pos.y >= Rules.UMBRELLA_RECOVER_MIN_Y


## Recovery (glossary): mid-Knockback, past the hitstun, not yet used since it
## last stood on the Arena, with the Dodge off cooldown and not yet sunk below
## Rules.RECOVERY_MIN_Y.
func can_recover() -> bool:
	return state == State.KNOCKBACK and parry_stun_left <= 0.0 and recovery_time < 0.0 and dodge_cooldown <= 0.0 \
		and state_time >= Rules.RECOVERY_HITSTUN - 0.0001 and pos.y >= Rules.RECOVERY_MIN_Y


## Just used its Recovery (the pose and the whoosh, client look).
func is_recovering() -> bool:
	return state == State.KNOCKBACK and recovery_time >= 0.0 and recovery_time < Rules.RECOVERY_POSE_TIME


## Recover back onto the floor (toward the arena centre, or on a winding
## floor the Leg it left from: Hazard.recovery_heading), independent of
## movement input.
func _start_recovery(arena_radius: float, hz: Hazard) -> void:
	var radial := Vector2(pos.x, pos.z)
	var dir := hz.recovery_heading(id, radial, arena_radius)
	var outward := -dir
	var speed := Rules.RECOVERY_SPEED * float(Rules.RECOVERY_ARCHETYPE_MULT.get(archetype, 1.0))
	if not hz.under_floor(radial, arena_radius):
		var outward_speed := maxf(0.0, Vector2(vel.x, vel.z).dot(outward))
		var penalty := outward_speed / Rules.KNOCKBACK_SPEED_MAX * Rules.RECOVERY_OUTWARD_PENALTY
		speed *= maxf(Rules.RECOVERY_MIN_SPEED_MULT, 1.0 - penalty)
	vel.x = dir.x * speed
	vel.z = dir.y * speed
	vel.y = maxf(vel.y, Rules.RECOVERY_LIFT)
	if dir.length_squared() > 0.0001:
		facing = dir
	recovery_time = 0.0
	dodge_cooldown = Rules.DODGE_COOLDOWN * mod("dodge_cooldown")


## Pushes the fighter out of the hazard's solids and drops the part of its
## velocity aimed into them, so a flying fighter stops against a wall instead
## of sliding round it. Returns true if it was moving into one (a Flash Cut
## stops there).
func _hit_solid(hz: Hazard) -> bool:
	if smash_out and hz.smash_flies_through():
		return false  # over Golf-Fu's walls: a Smash always rings out
	var pushed := hz.resolve_solid(pos, stat("radius"))
	var n := Vector2(pushed.x - pos.x, pushed.z - pos.z)
	pos = pushed
	if n.length_squared() < 1e-8:
		return false
	n = n.normalized()
	var into := vel.x * n.x + vel.z * n.y
	if into < 0.0:
		vel.x -= n.x * into
		vel.z -= n.y * into
		return true
	return false


func _start_falling() -> void:
	# Leaving the rim is not yet a Ring-out: allow an air Recovery or Glide.
	if state != State.KNOCKBACK and recovery_time < Rules.RECOVERY_SPENT and pos.y >= Rules.RECOVERY_MIN_Y:
		charge = 0.0
		_enter(State.KNOCKBACK)
		return
	just_fell = true
	charge = 0.0
	_enter(State.FALLING)


func _enter(new_state: int) -> void:
	if new_state != State.COMBO and new_state != State.NORMAL:
		combo_end()  # charging, dodging, parrying, a Signature or being hit ends a Combo
	state = new_state
	state_time = 0.0
	staff_poke = false  # set again by the Hair Clone's Swing, straight after
