class_name OctopusBoss
extends Boss
## Master Eight-Iron, the Giant Octopus: Boss Rush's second rung
## (docs/boss-octopus.md, Rules.OCTOPUS_*), fought on the Drifting Junk
## (JunkDeck). A snobbish golf pro: its head and mantle rise over the stern
## rail, and four tentacles grip the rail, each holding a golf club. It never
## walks: its tentacles shift between the rail's grip spots.
##
## - IDLE: it rests, then picks a move (its seeded RNG; its first is a swing).
## - PRACTICE (the Telegraph): a tentacle moves to the rail spot nearest its
##   target and practice-swings, its arc marked on the deck; then SWING: the
##   club lands OCTOPUS_SWING_LAND in, hitting every fighter in the arc hard (a
##   Smash on a drained one). A bare tentacle only slaps, short and weak. In
##   its Rage two tentacles swing at once, after a shorter Telegraph.
## - Club clash: a charged Swing that reaches the swinging tentacle within
##   OCTOPUS_CLASH_WINDOW of its club landing knocks the club away (CLASH: it
##   is Stunned a moment, twice as long if a second fighter clashes too). The
##   club lands on the deck, where a Swing can whack it overboard (cosmetic).
##   The tentacle is bare: a Part that strikes can sever, gone for the fight.
##   A bare tentacle re-grips from its caddy bag after a while, while spares
##   last.
## - HEAVE_WINDUP (the Telegraph: two tentacles tense on the rail nearest the
##   team), then the heave runs alongside its other moves: it pulls that rail
##   down through JunkDeck.heave(), weaker with every severed tentacle.
## - INK_WINDUP, then an Ink fairway ("the rough") across the deck, slowing
##   anyone in it until it dries.
## - STUNNED when all four tentacles are bare or severed at once: its head
##   flops onto the deck and every strike does full damage. Otherwise strikes
##   on its head or an armed tentacle barely scratch it.
## - RAGE below Rules.OCTOPUS_RAGE_AT: outraged a moment (one eye flickers
##   green), then shorter Telegraphs, two swings at once, more heaves and
##   faster re-grips.
## - The Crumbling rim at 2/3 and 1/3 of its health; DEFEATED when its health
##   is gone (it slides back into the sea).
##
## Deterministic like every Boss (ADR 0014): plain variables and packed
## arrays, its own seeded RNG, fighters read in RoundSim's order.

## New acts go at the end (the client maps each to a clip by number).
enum Act { IDLE, PRACTICE, SWING, HEAVE_WINDUP, INK_WINDUP, INK, CLASH, STUNNED, RECOVER, RAGE, DEFEATED }
## A tentacle's grip: holding a club, bare, or severed for the fight.
enum Grip { ARMED, BARE, SEVERED }

const TENTACLES := 4

var act: int = Act.IDLE
var act_time: float = 0.0
## How long the act lasts (its rest, Telegraph or stun).
var act_len: float = Rules.OCTOPUS_IDLE_TIME
## The deck's rim radius now (the Crumbling rim): its head and grips follow it.
var rim: float = 0.0
## How far its head has flopped onto the deck (0 up .. 1 down, Stunned).
var flop: float = 0.0
var raging: bool = false
var moves: int = 0
var last_target: int = NO_TARGET
## The Part a strike is reaching now (aim_from): a tentacle, or -1 its head.
var aimed_part: int = -1
## Per tentacle: its grip spot (JunkDeck rail spot), Grip, health as a Part,
## and seconds until a bare one re-grips.
var t_grip := PackedInt32Array()
var t_state := PackedInt32Array()
var t_hp := PackedFloat32Array()
var t_regrip := PackedFloat32Array()
var t_hp_max: float = 1.0
var spare_clubs: int = Rules.OCTOPUS_SPARE_CLUBS
## The swing coming (PRACTICE) or landing (SWING): its tentacles, each one's
## aim (unit, from its rail spot), sweep sign (+1 / -1) and target.
var swings := PackedInt32Array()
var sw_aim := PackedVector2Array()
var sw_sign := PackedFloat32Array()
var sw_target := PackedInt32Array()
var swing_no: int = 0
var landed: bool = false
## The last Club clash: the tentacle, its aim then, and who clashed it (two:
## a double stun).
var clash_k: int = -1
var clash_aim: Vector2 = Vector2.ZERO
var clash_by := PackedInt32Array()
## The heave: its tentacles, the rail it pulls down, seconds left (0: none)
## and seconds before it may heave again.
var heave_k := PackedInt32Array()
var heave_dir: Vector2 = Vector2(0, 1)
var heave_left: float = 0.0
var heave_cool: float = 0.0
## Seconds before an all-bare deck can Stun it again.
var stun_cool: float = 0.0
## The coming squirt (INK_WINDUP): from its head to the far rim.
var ink_from: Vector2 = Vector2.ZERO
var ink_to: Vector2 = Vector2.ZERO
## Ink fairways on the deck: {"fx", "fz", "tx", "tz", "left"}.
var ink: Array[Dictionary] = []
## Knocked-away clubs: {"x", "z", "fx", "fz", "tx", "tz", "fly" (s of flight
## left), "vx", "vz"}.
var clubs: Array[Dictionary] = []


func begin(fighters: int) -> void:
	max_health = Rules.OCTOPUS_HEALTH + Rules.OCTOPUS_HEALTH_PER_FIGHTER * fighters
	health = max_health
	rim = float(Rules.boss("octopus").get("radius", 15.0))
	t_hp_max = Rules.OCTOPUS_TENTACLE_HEALTH * (1.0 + Rules.OCTOPUS_TENTACLE_HEALTH_PER_FIGHTER * float(maxi(fighters - 1, 0)))
	for k in TENTACLES:
		t_grip.append(Rules.OCTOPUS_START_GRIPS[k])
		t_state.append(Grip.ARMED)
		t_hp.append(t_hp_max)
		t_regrip.append(0.0)
	var h := head_point()
	pos = Vector3(h.x, 0.0, h.y)
	facing = -h.normalized()


func hit_radius() -> float:
	return Rules.OCTOPUS_STRIKE_RADIUS


func is_stunned() -> bool:
	return act == Act.CLASH or act == Act.STUNNED


func is_raging() -> bool:
	return raging


func damage_mult() -> float:
	return Rules.OCTOPUS_STUN_DAMAGE_MULT if is_stunned() else Rules.OCTOPUS_GUARD_MULT


func floor_for_health() -> float:
	var h := health / maxf(max_health, 0.001)
	var k := 0
	for at: float in Rules.OCTOPUS_FLOOR_AT:
		if h < at:
			k += 1
	return Rules.OCTOPUS_FLOOR[k]


func practice_time() -> float:
	return Rules.OCTOPUS_RAGE_PRACTICE_TIME if raging else Rules.OCTOPUS_PRACTICE_TIME


func regrip_time() -> float:
	return Rules.OCTOPUS_REGRIP_TIME * (Rules.OCTOPUS_RAGE_REGRIP_MULT if raging else 1.0)


func idle_time() -> float:
	return Rules.OCTOPUS_RAGE_IDLE_TIME if raging else Rules.OCTOPUS_IDLE_TIME


# --- Where it is ------------------------------------------------------------------

## Its head's centre: over the stern rail, or flopped onto the deck.
func head_point() -> Vector2:
	var out := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG))
	return out * (rim + Rules.OCTOPUS_HEAD_OUT - flop * Rules.OCTOPUS_HEAD_FLOP)


## Where tentacle k grips the rail.
func base(k: int) -> Vector2:
	return JunkDeck.grip_spot(t_grip[k], rim)


func is_swinging(k: int) -> bool:
	return swings.has(k) and (act == Act.PRACTICE or act == Act.SWING)


## Where tentacle k's end lies: along its swing while it swings, else
## straight in over the rail.
func tip(k: int) -> Vector2:
	var b := base(k)
	var j := swings.find(k)
	if j >= 0 and (act == Act.PRACTICE or act == Act.SWING):
		return b + sw_aim[j] * Rules.OCTOPUS_SWING_ARM
	if act == Act.CLASH and k == clash_k:
		return b + clash_aim * Rules.OCTOPUS_SWING_ARM  # reeling where it was clashed
	return b - b.normalized() * Rules.OCTOPUS_TENTACLE_LEN


## Strikes reach the nearest of its head and its tentacles still standing.
func aim_from(from: Vector2) -> void:
	var h := head_point()
	var d := from - h
	var best := h + (d.normalized() if d.length() > 0.01 else -h.normalized()) * Rules.OCTOPUS_HEAD_RADIUS
	var part := -1
	for k in TENTACLES:
		if t_state[k] == Grip.SEVERED:
			continue
		var q := Geometry2D.get_closest_point_to_segment(from, base(k), tip(k))
		var e := from - q
		var on := q + e.normalized() * minf(Rules.OCTOPUS_TENTACLE_RADIUS, e.length()) if e.length() > 0.001 else q
		if from.distance_to(on) < from.distance_to(best):
			best = on
			part = k
	pos = Vector3(best.x, 0.0, best.y)
	aimed_part = part


# --- Damage ------------------------------------------------------------------------

## A strike reached aimed_part: a Club clash if it is a swinging tentacle and
## the timing is right; a bare tentacle takes it in full as a Part.
func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated():
		return -1.0
	var k := aimed_part
	var mult := damage_mult()
	if k >= 0 and t_state[k] == Grip.BARE:
		if not is_stunned():
			mult = Rules.OCTOPUS_BARE_DAMAGE_MULT
		if _double_clash(k, by):
			_extend_clash(sim, k, by)
		_hurt_tentacle(sim, k, amount, by)
	elif k >= 0 and t_state[k] == Grip.ARMED and _clash_ok(k, by):
		_clash(sim, k, by)
	var dealt := maxf(0.0, amount * mult)
	health = maxf(0.0, health - dealt)
	if health <= 0.0:
		_defeat(sim, by)
		return dealt
	if dealt > 0.0 and not raging and health < max_health * Rules.OCTOPUS_RAGE_AT:
		_enter_rage(sim)
	return dealt


## How far (s) a swinging tentacle's club is from landing: negative before.
func swing_clock() -> float:
	if act == Act.PRACTICE:
		return act_time - act_len - Rules.OCTOPUS_SWING_LAND
	if act == Act.SWING:
		return act_time - Rules.OCTOPUS_SWING_LAND
	return INF


## Whether a strike by `by` on armed tentacle k now is a Club clash.
func _clash_ok(k: int, by: Fighter) -> bool:
	return by != null and is_swinging(k) and by.released_swing >= Rules.OCTOPUS_CLASH_CHARGE \
		and absf(swing_clock()) <= Rules.OCTOPUS_CLASH_WINDOW + 0.0001


## A second fighter clashing the same swing, just after the first.
func _double_clash(k: int, by: Fighter) -> bool:
	return by != null and act == Act.CLASH and k == clash_k and clash_by.size() == 1 \
		and not clash_by.has(by.id) and by.released_swing >= Rules.OCTOPUS_CLASH_CHARGE \
		and act_time <= Rules.OCTOPUS_CLASH_DOUBLE_WINDOW + 0.0001


## CLANG: the club flies out of tentacle k onto the deck; it is bare, and
## the octopus is Stunned a moment, appalled.
func _clash(sim: RoundSim, k: int, by: Fighter) -> void:
	var at := tip(k)
	t_state[k] = Grip.BARE
	t_regrip[k] = regrip_time()
	var from := Vector2(by.pos.x, by.pos.z)
	var dir := (at - from).normalized() if at.distance_to(from) > 0.05 else -at.normalized()
	dir = dir.rotated(_rng.randf_range(-Rules.OCTOPUS_CLUB_SCATTER, Rules.OCTOPUS_CLUB_SCATTER))
	var land := (at + dir * Rules.OCTOPUS_CLUB_THROW).limit_length(maxf(Rules.OCTOPUS_CLUB_MIN_LAND, rim - Rules.OCTOPUS_CLUB_RIM_INSET))
	clubs.append({"x": at.x, "z": at.y, "fx": at.x, "fz": at.y, "tx": land.x, "tz": land.y,
		"fly": Rules.OCTOPUS_CLUB_FLIGHT, "vx": 0.0, "vz": 0.0})
	if clubs.size() > Rules.OCTOPUS_CLUB_MAX:
		clubs.remove_at(0)
	clash_aim = (at - base(k)).normalized()
	_clear_swings()
	clash_k = k
	clash_by = PackedInt32Array([by.id])
	_set_act(Act.CLASH, Rules.OCTOPUS_CLASH_STUN)
	sim.events.append({"t": "octopus_clash", "k": k, "by": by.id, "x": at.x, "z": at.y, "double": false,
		"tx": land.x, "tz": land.y})


func _extend_clash(sim: RoundSim, k: int, by: Fighter) -> void:
	clash_by.append(by.id)
	act_len = Rules.OCTOPUS_CLASH_STUN * Rules.OCTOPUS_CLASH_DOUBLE
	var at := tip(k)
	sim.events.append({"t": "octopus_clash", "k": k, "by": by.id, "x": at.x, "z": at.y, "double": true})


func _hurt_tentacle(sim: RoundSim, k: int, amount: float, by: Fighter) -> void:
	t_hp[k] = maxf(0.0, t_hp[k] - amount)
	if t_hp[k] > 0.0:
		return
	var at := tip(k)
	t_state[k] = Grip.SEVERED
	var j := swings.find(k)
	if j >= 0:
		_drop_swing(j)
		if swings.is_empty() and act == Act.PRACTICE:
			_set_act(Act.IDLE, idle_time())
	sim.events.append({"t": "octopus_sever", "k": k, "by": by.id if by != null else NO_TARGET, "x": at.x, "z": at.y})


func _enter_rage(sim: RoundSim) -> void:
	raging = true
	for k in TENTACLES:
		t_regrip[k] *= Rules.OCTOPUS_RAGE_REGRIP_MULT
	sim.events.append({"t": "octopus_rage", "glitch": true, "x": pos.x, "z": pos.z})
	if act == Act.IDLE or act == Act.PRACTICE or act == Act.HEAVE_WINDUP or act == Act.INK_WINDUP or act == Act.INK:
		if act == Act.HEAVE_WINDUP:
			heave_k.clear()
		_clear_swings()
		_set_act(Act.RAGE, Rules.OCTOPUS_RAGE_TIME)


func _defeat(sim: RoundSim, by: Fighter) -> void:
	_clear_swings()
	_end_heave(sim)
	ink.clear()
	var h := head_point()
	sim.events.append({"t": "octopus_defeated", "x": h.x, "z": h.y})
	super._defeat(sim, by)
	act = Act.DEFEATED
	act_time = 0.0


# --- The loop --------------------------------------------------------------------

func _set_act(a: int, length := 0.0) -> void:
	act = a
	act_time = 0.0
	act_len = length


func boss_step(sim: RoundSim) -> void:
	act_time += Rules.DT
	if is_defeated():
		return
	shrink_floor(sim)
	rim = sim.arena_radius
	flop = move_toward(flop, 1.0 if act == Act.STUNNED else 0.0, Rules.OCTOPUS_FLOP_RATE * Rules.DT)
	stun_cool = maxf(0.0, stun_cool - Rules.DT)
	heave_cool = maxf(0.0, heave_cool - Rules.DT)
	_step_regrip(sim)
	_step_heave(sim)
	var done := act_time >= act_len - 0.0001
	match act:
		Act.IDLE:
			if done:
				_next_move(sim)
		Act.PRACTICE:
			if done:
				_set_act(Act.SWING, Rules.OCTOPUS_SWING_TIME)
				var b := base(swings[0])
				sim.events.append({"t": "octopus_swing", "k": swings[0], "n": swings.size(), "x": b.x, "z": b.y})
		Act.SWING:
			if not landed and act_time >= Rules.OCTOPUS_SWING_LAND - 0.0001:
				_land(sim)
			if done:
				_clear_swings()
				_set_act(Act.IDLE, idle_time())
		Act.HEAVE_WINDUP:
			if done:
				_start_pulling(sim)
		Act.INK_WINDUP:
			if done:
				_squirt(sim)
		Act.INK, Act.CLASH, Act.RECOVER, Act.RAGE:
			if done:
				_set_act(Act.IDLE, idle_time())
		Act.STUNNED:
			if done:
				stun_cool = Rules.OCTOPUS_STUN_COOLDOWN
				_set_act(Act.RECOVER, Rules.OCTOPUS_RECOVER_TIME)
	_check_stun(sim)
	_step_clubs(sim)
	_step_ink(sim)


## The fighters in play, in RoundSim's order.
func _in_play(sim: RoundSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	return ids


func _next_move(sim: RoundSim) -> void:
	var ids := _in_play(sim)
	if ids.is_empty():
		return  # nobody to play for: it polishes its clubs
	moves += 1
	var heave := Rules.OCTOPUS_RAGE_HEAVE_CHANCE if raging else Rules.OCTOPUS_HEAVE_CHANCE
	if moves > 1 and _can_heave(sim) and _rng.randf() < heave:
		_start_heave(sim, ids)
	elif _swingers().is_empty() or (moves > 1 and _rng.randf() < Rules.OCTOPUS_INK_CHANCE):
		_start_ink(sim, ids)
	else:
		_start_swing(sim, ids)


## Tentacles free to swing: not severed, not heaving; armed ones first.
func _swingers() -> Array[int]:
	var out: Array[int] = []
	for want: int in [Grip.ARMED, Grip.BARE]:
		for k in TENTACLES:
			if t_state[k] == want and not heave_k.has(k):
				out.append(k)
	return out


func _pick(ids: Array[int]) -> int:
	var pick := ids[_rng.randi_range(0, ids.size() - 1)]
	if pick == last_target and ids.size() > 1:
		pick = ids[_rng.randi_range(0, ids.size() - 1)]
	last_target = pick
	return pick


## The free rail spot (no other tentacle on it) nearest `at`.
func _free_grip_near(at: Vector2, k: int) -> int:
	var best := t_grip[k]
	var best_d := INF
	for i in JunkDeck.grip_count():
		var taken := false
		for o in TENTACLES:
			if o != k and t_state[o] != Grip.SEVERED and t_grip[o] == i:
				taken = true
		if taken:
			continue
		var d := JunkDeck.grip_spot(i, rim).distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	return best


## A practice swing (the Telegraph) at a fighter: in its Rage, two at once.
func _start_swing(sim: RoundSim, ids: Array[int]) -> void:
	_clear_swings()
	var first := _pick(ids)
	var picks: Array[int] = [first]
	if raging:
		var rest := ids.duplicate()
		rest.erase(first)
		picks.append(rest[_rng.randi_range(0, rest.size() - 1)] if not rest.is_empty() else first)
	for target: int in picks:
		var f: Fighter = sim.fighters[target]
		var at := Vector2(f.pos.x, f.pos.z)
		var k := -1
		var best := INF
		for c: int in _swingers():
			if swings.has(c):
				continue
			var d := base(c).distance_to(at) + (Rules.OCTOPUS_BARE_SWING_PENALTY if t_state[c] == Grip.BARE else 0.0)
			if d < best:
				best = d
				k = c
		if k < 0:
			break
		t_grip[k] = _free_grip_near(at, k)
		var b := base(k)
		var inward := -b.normalized()
		var want := (at - b).normalized() if at.distance_to(b) > 0.1 else inward
		var off := clampf(inward.angle_to(want), -deg_to_rad(Rules.OCTOPUS_SWING_AIM_MAX_DEG),
			deg_to_rad(Rules.OCTOPUS_SWING_AIM_MAX_DEG))
		swings.append(k)
		sw_aim.append(inward.rotated(off))
		sw_sign.append(1.0 if _rng.randf() < 0.5 else -1.0)
		sw_target.append(target)
	if swings.is_empty():
		_start_ink(sim, ids)
		return
	swing_no += 1
	landed = false
	_set_act(Act.PRACTICE, practice_time())
	var b0 := base(swings[0])
	sim.events.append({"t": "octopus_practice", "k": swings[0], "n": swings.size(), "to": sw_target[0],
		"w": act_len, "rage": raging, "x": b0.x, "z": b0.y})


func _clear_swings() -> void:
	swings.clear()
	sw_aim.clear()
	sw_sign.clear()
	sw_target.clear()


func _drop_swing(j: int) -> void:
	swings.remove_at(j)
	sw_aim.remove_at(j)
	sw_sign.remove_at(j)
	sw_target.remove_at(j)


## Its club (or a bare tentacle's slap) lands: every fighter on the deck in
## the arc is struck along the sweep, once, unless dodging or untouchable. A
## fighter releasing a charged Swing at the tentacle right now is clashing,
## not hit (RoundSim lands that Swing after this).
func _land(sim: RoundSim) -> void:
	landed = true
	var struck := {}
	for j in swings.size():
		var k := swings[j]
		if t_state[k] == Grip.SEVERED:
			continue
		var armed := t_state[k] == Grip.ARMED
		var reach := Rules.OCTOPUS_SWING_REACH if armed else Rules.OCTOPUS_SLAP_REACH
		var b := base(k)
		var aim := sw_aim[j]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if struck.has(id) or not _hittable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if not Hazard.in_sweep(b, aim, p, f.stat("radius"), reach, Rules.OCTOPUS_SWING_HALF_ARC_DEG, 0.0):
				continue
			if armed and _clashing(sim, f, k):
				continue
			struck[id] = true
			var d := p - b
			var away := d.normalized() if d.length() > 0.05 else aim
			var along := Vector2(-away.y, away.x) * sw_sign[j]
			var dir := (along + away * Rules.OCTOPUS_SWING_OUT).normalized()
			var moved: bool
			if armed:
				moved = hit_fighter(sim, f, dir, Rules.OCTOPUS_SWING_KNOCK, Rules.OCTOPUS_SWING_DRAIN, Rules.OCTOPUS_SWING_LIFT)
			else:
				moved = hit_fighter(sim, f, dir, Rules.OCTOPUS_SLAP_KNOCK, Rules.OCTOPUS_SLAP_DRAIN, Rules.OCTOPUS_SLAP_LIFT)
			sim.events.append({"t": "octopus_hit", "id": id, "k": k, "slap": not armed, "x": f.pos.x, "z": f.pos.z,
				"dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})


## Whether fighter f is on the deck where a swing or ink can reach it.
static func _hittable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.OCTOPUS_TOUCH_HEIGHT and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


## Whether f is releasing a charged Swing this tick that RoundSim._swing()
## will land on tentacle k: the same reach, arc and blocking test, on the
## Part aim_from() picks (it moves pos, the per-strike scratch point).
func _clashing(sim: RoundSim, f: Fighter, k: int) -> bool:
	if f.released_swing < Rules.OCTOPUS_CLASH_CHARGE:
		return false
	var p := Vector2(f.pos.x, f.pos.z)
	aim_from(p)
	if aimed_part != k:
		return false
	var spin := f.released_swing >= Rules.FULL_CHARGE
	var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
	var half_arc := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
	var d := Vector2(pos.x, pos.z) - p
	if d.length() > reach + hit_radius() or sim.hazard.blocks_swing(f.pos, pos):
		return false
	return d.length() <= 0.01 or absf(rad_to_deg(f.facing.angle_to(d))) <= half_arc


# --- Re-grip and Stunned ---------------------------------------------------------------

func _step_regrip(sim: RoundSim) -> void:
	for k in TENTACLES:
		if t_state[k] != Grip.BARE:
			continue
		t_regrip[k] = maxf(0.0, t_regrip[k] - Rules.DT)
		if t_regrip[k] > 0.0 or spare_clubs <= 0 or swings.has(k) or act == Act.STUNNED:
			continue
		spare_clubs -= 1
		t_state[k] = Grip.ARMED
		var b := base(k)
		sim.events.append({"t": "octopus_regrip", "k": k, "left": spare_clubs, "x": b.x, "z": b.y})


## Every tentacle bare or severed at once: its head flops onto the deck.
func _check_stun(sim: RoundSim) -> void:
	if act in [Act.STUNNED, Act.RECOVER, Act.RAGE, Act.CLASH] or stun_cool > 0.0:
		return
	for k in TENTACLES:
		if t_state[k] == Grip.ARMED:
			return
	_clear_swings()
	_end_heave(sim)
	_set_act(Act.STUNNED, Rules.OCTOPUS_RAGE_STUN_TIME if raging else Rules.OCTOPUS_STUN_TIME)
	var h := head_point()
	sim.events.append({"t": "octopus_stunned", "x": h.x, "z": h.y, "w": act_len})


# --- Heave ---------------------------------------------------------------------------

func _can_heave(sim: RoundSim) -> bool:
	if not sim.hazard is JunkDeck or heave_left > 0.0 or heave_cool > 0.0:
		return false
	for k in TENTACLES:
		if t_state[k] != Grip.SEVERED:
			return true
	return false


## Two tentacles move to the rail on the team's side and tense (the Telegraph).
func _start_heave(sim: RoundSim, ids: Array[int]) -> void:
	var c := Vector2.ZERO
	for id: int in ids:
		var f: Fighter = sim.fighters[id]
		c += Vector2(f.pos.x, f.pos.z)
	c /= float(ids.size())
	var dir := c.normalized() if c.length() > 1.0 else Vector2.from_angle(_rng.randf() * TAU)
	heave_dir = dir
	heave_k.clear()
	var free: Array[int] = []
	for k in TENTACLES:
		if t_state[k] != Grip.SEVERED:
			free.append(k)
	free.sort_custom(func(a: int, b: int) -> bool: return base(a).dot(dir) > base(b).dot(dir))
	var spread := deg_to_rad(Rules.OCTOPUS_HEAVE_SPREAD_DEG)
	for j in mini(2, free.size()):
		var k: int = free[j]
		t_grip[k] = _free_grip_near(dir.rotated(spread if j == 0 else -spread) * rim, k)
		heave_k.append(k)
	_clear_swings()
	_set_act(Act.HEAVE_WINDUP, Rules.OCTOPUS_RAGE_HEAVE_WINDUP if raging else Rules.OCTOPUS_HEAVE_WINDUP)
	sim.events.append({"t": "octopus_heave", "w": act_len, "dx": dir.x, "dz": dir.y,
		"x": dir.x * rim, "z": dir.y * rim})


func _start_pulling(sim: RoundSim) -> void:
	heave_left = Rules.OCTOPUS_HEAVE_TIME
	var deck := sim.hazard as JunkDeck
	if deck != null:
		deck.heave(heave_dir, heave_pull())  # once: the high side wears it down from here
	sim.events.append({"t": "octopus_heave_pull", "dx": heave_dir.x, "dz": heave_dir.y,
		"x": heave_dir.x * rim, "z": heave_dir.y * rim})
	_set_act(Act.IDLE, idle_time())


func heave_pull() -> float:
	var left := 0
	for k in TENTACLES:
		if t_state[k] != Grip.SEVERED:
			left += 1
	return Rules.OCTOPUS_HEAVE_PULL * float(left) / float(TENTACLES)


func _step_heave(sim: RoundSim) -> void:
	if heave_left <= 0.0:
		return
	heave_left = maxf(0.0, heave_left - Rules.DT)
	for j in range(heave_k.size() - 1, -1, -1):
		if t_state[heave_k[j]] == Grip.SEVERED:
			heave_k.remove_at(j)
	if heave_left <= 0.0 or heave_k.is_empty():
		_end_heave(sim)
		return
	var deck := sim.hazard as JunkDeck
	if deck != null and deck.pull > heave_pull():
		deck.heave(heave_dir, heave_pull())  # a heaving tentacle severed: it pulls weaker


## It lets go of the rail (or never started): the deck rights itself.
func _end_heave(sim: RoundSim) -> void:
	if heave_left <= 0.0 and heave_k.is_empty():
		return
	heave_left = 0.0
	heave_k.clear()
	heave_cool = Rules.OCTOPUS_RAGE_HEAVE_COOLDOWN if raging else Rules.OCTOPUS_HEAVE_COOLDOWN
	var deck := sim.hazard as JunkDeck
	if deck != null:
		deck.heave(heave_dir, 0.0)


# --- Ink fairway ----------------------------------------------------------------------

func _start_ink(sim: RoundSim, ids: Array[int]) -> void:
	var f: Fighter = sim.fighters[_pick(ids)]
	var h := head_point()
	ink_from = h - h.normalized() * Rules.OCTOPUS_HEAD_RADIUS
	var at := Vector2(f.pos.x, f.pos.z)
	var dir := (at - ink_from).normalized() if at.distance_to(ink_from) > 0.1 else -h.normalized()
	var b := ink_from.dot(dir)
	var c := ink_from.length_squared() - rim * rim
	ink_to = ink_from + dir * maxf(0.0, -b + sqrt(maxf(0.0, b * b - c)))
	_set_act(Act.INK_WINDUP, Rules.OCTOPUS_INK_WINDUP)
	sim.events.append({"t": "octopus_ink_windup", "w": act_len, "x": ink_from.x, "z": ink_from.y,
		"tx": ink_to.x, "tz": ink_to.y})


func _squirt(sim: RoundSim) -> void:
	ink.append({"fx": ink_from.x, "fz": ink_from.y, "tx": ink_to.x, "tz": ink_to.y, "left": Rules.OCTOPUS_INK_TIME})
	if ink.size() > Rules.OCTOPUS_INK_MAX:
		ink.remove_at(0)
	sim.events.append({"t": "octopus_ink", "x": ink_from.x, "z": ink_from.y, "tx": ink_to.x, "tz": ink_to.y})
	_set_act(Act.INK, Rules.OCTOPUS_INK_RECOVER)


## Whether a spot is in an Ink fairway (r: the fighter's foot).
func in_ink(p: Vector2, r: float) -> bool:
	for g: Dictionary in ink:
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(float(g["fx"]), float(g["fz"])),
			Vector2(float(g["tx"]), float(g["tz"])))
		if p.distance_to(q) <= Rules.OCTOPUS_INK_HALF_WIDTH + r:
			return true
	return false


func _step_ink(sim: RoundSim) -> void:
	for i in range(ink.size() - 1, -1, -1):
		var g: Dictionary = ink[i]
		g["left"] = float(g["left"]) - Rules.DT
		if float(g["left"]) <= 0.0:
			ink.remove_at(i)
	if ink.is_empty():
		return
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.OCTOPUS_TOUCH_HEIGHT:
			continue
		if in_ink(Vector2(f.pos.x, f.pos.z), f.stat("radius") * Rules.OCTOPUS_INK_FOOT):
			f.slow_time = maxf(f.slow_time, Rules.OCTOPUS_INK_SLOW_TIME)


# --- Loose clubs (cosmetic, but on every peer) ------------------------------------------

## Flying clubs land; a Swing released this tick whacks a club on the deck
## away; a club slid over the rail sinks.
func _step_clubs(sim: RoundSim) -> void:
	for i in range(clubs.size() - 1, -1, -1):
		var c: Dictionary = clubs[i]
		var fly := float(c["fly"])
		if fly > 0.0:
			fly = maxf(0.0, fly - Rules.DT)
			c["fly"] = fly
			var k := 1.0 - fly / Rules.OCTOPUS_CLUB_FLIGHT
			c["x"] = lerpf(float(c["fx"]), float(c["tx"]), k)
			c["z"] = lerpf(float(c["fz"]), float(c["tz"]), k)
			if fly <= 0.0:
				sim.events.append({"t": "octopus_club_land", "x": float(c["x"]), "z": float(c["z"])})
			continue
		var at := Vector2(float(c["x"]), float(c["z"]))
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if f.released_swing < 0.0 or not f.is_in():
				continue
			var spin := f.released_swing >= Rules.FULL_CHARGE
			var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
			var half := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
			var fp := Vector2(f.pos.x, f.pos.z)
			if not Hazard.in_sweep(fp, f.facing, at, Rules.OCTOPUS_CLUB_RADIUS, reach, half, 0.0):
				continue
			var dir := (at - fp).normalized() if at.distance_to(fp) > 0.05 else f.facing
			var v := dir * Rules.OCTOPUS_CLUB_WHACK * lerpf(Rules.OCTOPUS_CLUB_WHACK_MIN, 1.0, f.released_swing)
			c["vx"] = v.x
			c["vz"] = v.y
			sim.events.append({"t": "octopus_club_whack", "by": id, "x": at.x, "z": at.y})
			break
		var vel := Vector2(float(c["vx"]), float(c["vz"]))
		if vel.length_squared() <= 0.0:
			continue
		at += vel * Rules.DT
		vel = vel.move_toward(Vector2.ZERO, Rules.OCTOPUS_CLUB_FRICTION * Rules.DT)
		c["x"] = at.x
		c["z"] = at.y
		c["vx"] = vel.x
		c["vz"] = vel.y
		if at.length() > rim:
			clubs.remove_at(i)
			sim.events.append({"t": "octopus_club_splash", "x": at.x, "z": at.y})


# --- Its head and fighters -------------------------------------------------------------

## Its head is solid: fighters on the deck are pushed out of it.
func push_out(sim: RoundSim) -> void:
	if is_defeated():
		return
	var h := head_point()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.state == Fighter.State.LEDGE or f.is_untouchable() or f.pos.y > Rules.OCTOPUS_HEAD_RADIUS:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var d := p - h
		var keep := Rules.OCTOPUS_HEAD_RADIUS + f.stat("radius")
		if d.length() >= keep:
			continue
		var to := h + (d.normalized() if d.length() > 0.0001 else -h.normalized()) * keep
		f.pos.x = to.x
		f.pos.z = to.y


# --- Snapshot ---------------------------------------------------------------------------

## Boss.to_snapshot() plus [9 head x, 10 head z, 11 act length, 12 rim,
## 13 spare clubs, 14 heave seconds left, 15 heave dir x, 16 z, 17 raging,
## 18 tentacles (flat per tentacle: base x, z, tip x, z, Grip, Part health
## share, busy: 0 / 1 swinging / 2 heaving), 19 swings (flat: tentacle, aim x,
## z, sign, reach), 20 ink (flat: from x, z, to x, z, seconds left), 21 clubs
## (flat: x, z, seconds of flight left), 22 swing number, 23 flop, 24 swing
## clock (s from its club landing), 25 ink squirt (from x, z, to x, z)].
func to_snapshot() -> Array:
	var h := head_point()
	var tf := PackedFloat32Array()
	for k in TENTACLES:
		var b := base(k)
		var e := tip(k)
		var busy := 1.0 if is_swinging(k) else (2.0 if heave_k.has(k) else 0.0)
		tf.append_array(PackedFloat32Array([b.x, b.y, e.x, e.y, t_state[k], t_hp[k] / maxf(t_hp_max, 0.001), busy]))
	var sf := PackedFloat32Array()
	for j in swings.size():
		var reach := Rules.OCTOPUS_SWING_REACH if t_state[swings[j]] == Grip.ARMED else Rules.OCTOPUS_SLAP_REACH
		sf.append_array(PackedFloat32Array([swings[j], sw_aim[j].x, sw_aim[j].y, sw_sign[j], reach]))
	var inf := PackedFloat32Array()
	for g: Dictionary in ink:
		inf.append_array(PackedFloat32Array([g["fx"], g["fz"], g["tx"], g["tz"], g["left"]]))
	var cf := PackedFloat32Array()
	for c: Dictionary in clubs:
		cf.append_array(PackedFloat32Array([c["x"], c["z"], c["fly"]]))
	var clock := swing_clock()
	return [kind, pos.x, pos.z, -h.normalized().x, -h.normalized().y, act, act_time, health, max_health,
		h.x, h.y, act_len, rim, spare_clubs, heave_left, heave_dir.x, heave_dir.y, raging,
		tf, sf, inf, cf, swing_no, flop, clock if clock != INF else 99.0,
		PackedFloat32Array([ink_from.x, ink_from.y, ink_to.x, ink_to.y])]
