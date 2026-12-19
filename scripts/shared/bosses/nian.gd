class_name NianBoss
extends Boss
## The Marionette Nian: Boss Rush's fourth rung (docs/boss-nian.md,
## Rules.NIAN_*), fought on the Shadow Puppet Stage (PuppetStage). The New
## Year beast rebuilt as a giant brass-and-lacquer marionette, a silent, jerky
## puppet whose five green strings run up into the sky: LAO-9000 works it.
##
## - IDLE: it dangles, then picks a target (its seeded RNG) and a move.
## - TELL (the shadow Telegraph): its shadow strikes the move's pose on the
##   paper screen (shadow_pose, shadow_ticks); then POSE: the puppet snaps
##   into it ("nian_pose") and strikes a beat later:
##   - SWIPE (a front leg): a claw slap across an arc from that leg;
##   - STOMP (a hind leg): it stamps, and a small Quake ring rolls out;
##   - CHARGE (its head): yanked straight along a Telegraphed lane, horn low;
##   - DANCE: a spinning dance sweeping its limbs all round it.
##   With nothing that reaches (strings cut), it drags itself closer (STEP).
## - PUPPET ROUTINE: now and then it chains 2-3 moves of strings still on back
##   to back. Its shadow first acts out every pose of the routine in turn,
##   then tells the first; each next pose follows a short gap after the last
##   blow (routine_moves, routine_poses(), routine_ticks()).
## - LYING SHADOW (its Rage only): now and then LAO-9000 cheats. The shadow,
##   the ground marks and the puppet's lean all show another pose (move and
##   limb hold the lie, true_move and true_limb the truth); Rules.NIAN_LIE_REVEAL
##   before the blow the shadow switches to the true pose with a green
##   flicker ("nian_lie", flicker).
## - Its strings are Parts (as the Giant AI's): a strike reaching a limb
##   takes its string's health in full. A cut string stays cut, its limb
##   limp, and that limb's attack is gone (front legs: their swipe; hind legs:
##   their stomp; head: the horn charge). A cut also jolts a little of its
##   health off. All five cut: it collapses, Defeated, whatever its health.
## - STRING JERK: a strike that hurts a string still on makes that limb
##   answer: it twitches (the Telegraph, on the puppet and its shadow), then
##   jerks, striking fighters near it (a Parry turns it back into its string).
##   Each limb then rests a while (Rules.NIAN_JERK_COOLDOWN) before it can
##   answer again (jerk_tell, jerk_cool, jerk_show).
## - FLINCH: like the Nian of legend it fears loud noise. A firecracker burst
##   near it (the arena's Hazard; RoundSim passes it to notice_burst) makes it
##   flinch, dropping its move: every strike does full damage meanwhile.
##   Otherwise strikes on its body barely scratch it.
## - RAGE below Rules.NIAN_RAGE_AT of its health or with
##   Rules.NIAN_RAGE_STRINGS_LEFT strings left: its strings are yanked harder
##   (shorter shadows, quicker moves), Cable lashes whip down from the sky
##   (LAO-9000's, not the puppet's), and the arena spawns firecrackers faster.
## - The Crumbling rim at 2/3 and 1/3 of its health. Defeated, it collapses in
##   a heap ("nian_collapse"), and a moment later a huge green eye opens in the
##   clouds and types LAO-9000's line ("nian_eye"); the Round ends after it.
##
## Deterministic like every Boss (ADR 0014): plain variables and packed
## arrays, its own seeded RNG, fighters read in RoundSim's order.

## New acts go at the end (the client maps each to a clip by number).
enum Act { IDLE, TELL, POSE, SWIPE, STOMP, CHARGE, DANCE, STEP, FLINCH, RAGE, DEFEATED }
enum Move { NONE, SWIPE, STOMP, HORN, DANCE }

## String (and limb) indices, in Rules.NIAN_STRINGS order.
const FL := 0
const FR := 1
const HL := 2
const HR := 3
const HEAD := 4
const STRINGS := 5

var act: int = Act.IDLE
var act_time: float = 0.0
var act_len: float = Rules.NIAN_IDLE_TIME
## Where it stands (pos is the per-strike point aim_from picks; ADR 0016).
var centre: Vector2 = Rules.NIAN_START
var move: int = Move.NONE
## The limb (string index) its move uses, -1 for none (the dance).
var limb: int = -1
var target: int = NO_TARGET
var last_target: int = NO_TARGET
var moves: int = 0
var raging: bool = false
## The string a strike is reaching now (aim_from), -1 for none.
var aimed_part: int = -1
## Each string's health (Rules.NIAN_STRINGS order) and its full health.
var string_hp := PackedFloat32Array()
var string_max: float = 1.0
## Seconds before a burst can make it flinch again.
var flinch_cool: float = 0.0
## A burst near it this tick (notice_burst): it flinches at its next
## boss_step, startled by the nearest one (burst_at).
var burst_due: bool = false
var burst_at: Vector2 = Vector2.ZERO
## The shadow Telegraph, for the paper screen: the pose its shadow strikes
## ("" none; "swipe_fl", "swipe_fr", "stomp_hl", "stomp_hr", "horn", "dance")
## and the ticks until the puppet strikes it (0: striking now, or none).
var shadow_pose: String = ""
var shadow_ticks: int = 0
## The coming swipe's aim (unit, from its leg).
var swipe_aim: Vector2 = Vector2.ZERO
## The horn charge's lane: its centre runs from lane_from to lane_end.
var lane_from: Vector2 = Vector2.ZERO
var lane_end: Vector2 = Vector2.ZERO
## Fighters this charge has run into: id -> true (insertion order).
var struck: Dictionary = {}
## Dance sweeps already swept this dance.
var sweeps_done: int = 0
## Where a STEP drags it (unit).
var step_dir: Vector2 = Vector2.ZERO
## Quake rings from its stomps: {"x", "z", "r", "struck": {id: true}}.
var rings: Array[Dictionary] = []
## Cable lash (its Rage): seconds to the next, seconds of its mark left (0:
## none marked), seconds it shows after landing, and its lane.
var lash_wait: float = 0.0
var lash_warn: float = 0.0
var lash_show: float = 0.0
var lash_from: Vector2 = Vector2.ZERO
var lash_to: Vector2 = Vector2.ZERO
## Puppet routine: the moves (Move) and limbs still to come after the one
## under way, struck back to back; whether a routine is under way; and its
## rehearsal, in which the shadow acts out every pose in turn for rehearsal_step
## s each (rehearsal_n poses) at the start of the first move's tell.
var routine_moves := PackedInt32Array()
var routine_limbs := PackedInt32Array()
var in_routine: bool = false
var rehearsal_step: float = 0.0
var rehearsal_n: int = 0
## Lying shadow: the move and limb it will really strike (Move.NONE while
## not lying; move and limb hold the lie meanwhile), aimed at true_at, and the
## seconds left of the green flicker after a lie is revealed.
var true_move: int = Move.NONE
var true_limb: int = -1
var true_at: Vector2 = Vector2.ZERO
var flicker: float = 0.0
## String jerk, per limb (string index): seconds of its twitch left before it
## jerks (0: none under way), seconds before it can answer a strike again, and
## seconds left showing a jerk that just landed; how long its twitch is (its
## seeded length) and where it will strike, fixed as the twitch starts (flat
## x, z per limb: the floor ring's centre, wherever the Nian goes meanwhile).
var jerk_tell := PackedFloat32Array()
var jerk_cool := PackedFloat32Array()
var jerk_show := PackedFloat32Array()
var jerk_len := PackedFloat32Array()
var jerk_at := PackedFloat32Array()
## Its defeat: the line the green eye types (Rules.NIAN_EYE_LINES), and
## whether the eye has opened.
var eye_line: int = -1
var eye_open: bool = false


func begin(fighters: int) -> void:
	max_health = Rules.NIAN_HEALTH + Rules.NIAN_HEALTH_PER_FIGHTER * fighters
	health = max_health
	string_max = Rules.NIAN_STRING_HEALTH * (1.0 + Rules.NIAN_STRING_HEALTH_PER_FIGHTER * float(maxi(fighters - 1, 0)))
	for k in STRINGS:
		string_hp.append(string_max)
		jerk_tell.append(0.0)
		jerk_cool.append(0.0)
		jerk_show.append(0.0)
		jerk_len.append(Rules.NIAN_JERK_TELL_MIN)
		jerk_at.append_array(PackedFloat32Array([0.0, 0.0]))
	centre = Rules.NIAN_START
	facing = Vector2(0.0, 1.0)
	pos = Vector3(centre.x, 0.0, centre.y)


func hit_radius() -> float:
	return Rules.NIAN_STRIKE_RADIUS


func is_stunned() -> bool:
	return act == Act.FLINCH


func is_raging() -> bool:
	return raging


func is_finished() -> bool:
	return is_defeated() and act_time >= Rules.NIAN_COLLAPSE_TIME + Rules.NIAN_EYE_TIME - 0.0001


func damage_mult() -> float:
	return Rules.NIAN_FLINCH_DAMAGE_MULT if is_stunned() else Rules.NIAN_GUARD_MULT


## Its arena's Crumbling rim (PuppetStage.floor_for, Rules.PUPPET_FLOOR).
func floor_for_health() -> float:
	return PuppetStage.floor_for(health / maxf(max_health, 0.001))


func shadow_time() -> float:
	return Rules.NIAN_RAGE_SHADOW_TIME if raging else Rules.NIAN_SHADOW_TIME


func pose_time() -> float:
	return Rules.NIAN_RAGE_POSE_TIME if raging else Rules.NIAN_POSE_TIME


func idle_time() -> float:
	return Rules.NIAN_RAGE_IDLE_TIME if raging else Rules.NIAN_IDLE_TIME


func routine_gap() -> float:
	return Rules.NIAN_RAGE_ROUTINE_GAP if raging else Rules.NIAN_ROUTINE_GAP


func routine_rehearsal() -> float:
	return Rules.NIAN_RAGE_ROUTINE_REHEARSAL if raging else Rules.NIAN_ROUTINE_REHEARSAL


## Ticks until the move under way strikes (0: striking now, or none). Unlike
## shadow_ticks, never about a pose the routine rehearsal shows ahead.
func strike_ticks() -> int:
	match act:
		Act.TELL:
			return maxi(1, roundi((act_len - act_time + pose_time()) * Rules.TICK_RATE))
		Act.POSE:
			return maxi(1, roundi((act_len - act_time) * Rules.TICK_RATE))
	return 0


## Whether it is lying now (the shadow shows a move it will not strike).
func lying() -> bool:
	return true_move != Move.NONE


func string_on(k: int) -> bool:
	return string_hp[k] > 0.0


func strings_left() -> int:
	var n := 0
	for k in STRINGS:
		if string_hp[k] > 0.0:
			n += 1
	return n


## The pose a move strikes, as the shadow shows it.
static func pose_name(m: int, k: int) -> String:
	match m:
		Move.SWIPE, Move.STOMP:
			return ("swipe_" if m == Move.SWIPE else "stomp_") + Rules.NIAN_STRINGS[k]
		Move.HORN:
			return "horn"
		Move.DANCE:
			return "dance"
	return ""


# --- Where it is ------------------------------------------------------------------

## Its left (unit): its facing turned a quarter left.
func left_side() -> Vector2:
	return Vector2(facing.y, -facing.x)


## Where limb k (a string index) stands: a leg, or its head.
func limb_point(k: int) -> Vector2:
	var f := facing * Rules.NIAN_LEG_FORWARD
	var s := left_side() * Rules.NIAN_LEG_SIDE
	match k:
		FL:
			return centre + f + s
		FR:
			return centre + f - s
		HL:
			return centre - f + s
		HR:
			return centre - f - s
	return centre + facing * Rules.NIAN_HEAD_FORWARD


## The ends of its body's spine (a capsule of radius NIAN_HALF_WIDTH).
func spine() -> Array[Vector2]:
	var k := facing * (Rules.NIAN_HALF_LENGTH - Rules.NIAN_HALF_WIDTH)
	return [centre - k, centre + k]


## How far p is outside its body and head (negative inside).
func body_distance(p: Vector2) -> float:
	var s := spine()
	var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) - Rules.NIAN_HALF_WIDTH
	return minf(d, p.distance_to(limb_point(HEAD)) - Rules.NIAN_HEAD_RADIUS)


## Strikes reach the nearest of its body, its head and its legs; a leg or its
## head with its string still on is that string (aimed_part).
func aim_from(from: Vector2) -> void:
	var near := nearest_point(from)
	var best: Vector2 = near[0]
	var part: int = near[1]
	pos = Vector3(best.x, 0.0, best.y)
	aimed_part = part if part >= 0 and string_on(part) else -1


## The point of it nearest `from` (on its body, its head or a leg) and the
## limb there (a string index, -1 for its body). Changes nothing.
func nearest_point(from: Vector2) -> Array:
	var s := spine()
	var q := Geometry2D.get_closest_point_to_segment(from, s[0], s[1])
	var e := from - q
	var best := q + (e.normalized() if e.length() > 0.001 else facing) * minf(Rules.NIAN_HALF_WIDTH, e.length())
	var part := -1
	for k in STRINGS:
		var c := limb_point(k)
		var r := Rules.NIAN_HEAD_RADIUS if k == HEAD else Rules.NIAN_LIMB_RADIUS
		var d := from - c
		var on := c + d.normalized() * minf(r, d.length()) if d.length() > 0.001 else c
		if from.distance_to(on) < from.distance_to(best) - 0.0001:
			best = on
			part = k
	return [best, part]


# --- Damage ------------------------------------------------------------------------

## A strike reached aimed_part: a string still on takes it in full (as a
## Part); the body takes it through damage_mult().
func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated():
		return -1.0
	var k := aimed_part
	if k >= 0 and string_on(k) and amount > 0.0:
		_hurt_string(sim, k, amount, by)
		if is_defeated():
			return amount  # its last string: it collapses
	var dealt := maxf(0.0, amount * damage_mult())
	health = maxf(0.0, health - dealt)
	if health <= 0.0:
		_defeat(sim, by)
		return dealt
	_check_rage(sim)
	return dealt


func _hurt_string(sim: RoundSim, k: int, amount: float, by: Fighter) -> void:
	string_hp[k] = maxf(0.0, string_hp[k] - amount)
	var at := limb_point(k)
	var who := by.id if by != null else NO_TARGET
	sim.events.append({"t": "nian_string_hit", "k": k, "hp": string_hp[k] / maxf(string_max, 0.001), "by": who,
		"x": at.x, "z": at.y})
	if string_hp[k] > 0.0:
		_arm_jerk(sim, k)
		return
	jerk_tell[k] = 0.0  # a cut string never answers
	jerk_show[k] = 0.0
	sim.events.append({"t": "nian_string_cut", "k": k, "part": Rules.NIAN_STRINGS[k], "by": who,
		"left": strings_left(), "x": at.x, "z": at.y})
	if strings_left() == 0:
		_defeat(sim, by)
		return
	health = maxf(0.0, health - max_health * Rules.NIAN_CUT_HEALTH)
	if health <= 0.0:
		_defeat(sim, by)
		return
	# That limb's attack is gone: a move it was making (or lying about) drops,
	# the limb limp, and a routine's moves with it too.
	if (limb == k or true_limb == k) and act in [Act.TELL, Act.POSE, Act.SWIPE, Act.STOMP, Act.CHARGE]:
		_rest()
	for i in range(routine_limbs.size() - 1, -1, -1):
		if routine_limbs[i] == k:
			routine_limbs.remove_at(i)
			routine_moves.remove_at(i)
	_check_rage(sim)


func _check_rage(sim: RoundSim) -> void:
	if raging or is_defeated():
		return
	if health >= max_health * Rules.NIAN_RAGE_AT and strings_left() > Rules.NIAN_RAGE_STRINGS_LEFT:
		return
	raging = true
	lash_wait = Rules.NIAN_LASH_FIRST
	_drop_routine()
	sim.events.append({"t": "nian_rage", "x": centre.x, "z": centre.y})
	if act == Act.IDLE or act == Act.TELL or act == Act.POSE:
		_clear_move()
		_set_act(Act.RAGE, Rules.NIAN_RAGE_TIME)


## A firecracker went off at `at` this tick (RoundSim passes every burst on
## the arena): near enough, it will flinch at its next boss_step.
func notice_burst(at: Vector3) -> void:
	var p := Vector2(at.x, at.z)
	if is_defeated() or body_distance(p) > Rules.NIAN_FLINCH_RADIUS:
		return
	if not burst_due or body_distance(p) < body_distance(burst_at):
		burst_due = true
		burst_at = p


## A burst noticed last tick startles it, unless it is flinching already or
## has only just stopped.
func _take_fright(sim: RoundSim) -> void:
	if not burst_due:
		return
	burst_due = false
	if act == Act.FLINCH or flinch_cool > 0.0:
		return
	_drop_routine()
	_clear_move()
	for k in STRINGS:
		jerk_tell[k] = 0.0  # its flinch is the team's opening: no limb answers meanwhile
		jerk_show[k] = 0.0
	_set_act(Act.FLINCH, Rules.NIAN_RAGE_FLINCH_TIME if raging else Rules.NIAN_FLINCH_TIME)
	sim.events.append({"t": "nian_flinch", "w": act_len, "x": centre.x, "z": centre.y,
		"bx": burst_at.x, "bz": burst_at.y})


func _defeat(sim: RoundSim, by: Fighter) -> void:
	_drop_routine()
	_clear_move()
	flicker = 0.0
	rings.clear()
	lash_warn = 0.0
	lash_show = 0.0
	for k in STRINGS:
		jerk_tell[k] = 0.0
		jerk_show[k] = 0.0
	shadow_pose = ""
	shadow_ticks = 0
	eye_line = _rng.randi_range(0, Rules.NIAN_EYE_LINES.size() - 1)
	sim.events.append({"t": "nian_collapse", "x": centre.x, "z": centre.y})
	super._defeat(sim, by)
	_set_act(Act.DEFEATED, Rules.NIAN_COLLAPSE_TIME + Rules.NIAN_EYE_TIME)


# --- The loop --------------------------------------------------------------------

func _set_act(a: int, length := 0.0) -> void:
	act = a
	act_time = 0.0
	act_len = length
	_update_shadow()


func _clear_move() -> void:
	move = Move.NONE
	limb = -1
	true_move = Move.NONE
	true_limb = -1
	rehearsal_n = 0
	struck.clear()


## Its routine is over or broken off: nothing more to come.
func _drop_routine() -> void:
	routine_moves.clear()
	routine_limbs.clear()
	in_routine = false
	rehearsal_n = 0


## Its move is over (or broken off): it dangles a while (`extra` longer).
func _rest(extra := 0.0) -> void:
	_drop_routine()
	_clear_move()
	_set_act(Act.IDLE, idle_time() + extra)


## Its blow is done: the routine's next move, if any is left, else a rest.
func _move_done(sim: RoundSim, extra := 0.0) -> void:
	if routine_moves.is_empty():
		_rest(extra)
		return
	var m := routine_moves[0]
	var k := routine_limbs[0]
	routine_moves.remove_at(0)
	routine_limbs.remove_at(0)
	var ids := _in_play(sim)
	if ids.is_empty():
		_rest(extra)
		return
	if not ids.has(target):
		target = _pick(ids)
	var f: Fighter = sim.fighters[target]
	var tp := Vector2(f.pos.x, f.pos.z)
	var dir := (tp - centre).normalized() if tp.distance_to(centre) > 0.05 else facing
	if m == Move.HORN and _lane_run(dir, sim.arena_radius) < Rules.NIAN_CHARGE_MIN_RUN:
		_move_done(sim, extra)  # no room left to charge: on to the routine's next move
		return
	if m == Move.SWIPE or m == Move.HORN:
		facing = dir
	_start(sim, m, k, tp, routine_gap() + extra)


func boss_step(sim: RoundSim) -> void:
	act_time += Rules.DT
	if is_defeated():
		if not eye_open and act_time >= Rules.NIAN_COLLAPSE_TIME - 0.0001:
			eye_open = true
			sim.events.append({"t": "nian_eye", "n": eye_line, "x": centre.x, "z": centre.y})
		return
	pos = Vector3(centre.x, 0.0, centre.y)
	shrink_floor(sim)
	_take_fright(sim)
	flinch_cool = maxf(0.0, flinch_cool - Rules.DT)
	flicker = maxf(0.0, flicker - Rules.DT)
	if act != Act.CHARGE:
		_keep_on_floor(sim)
	var done := act_time >= act_len - 0.0001
	match act:
		Act.IDLE:
			if done:
				_next_move(sim)
		Act.TELL:
			# A lie shows the true pose at least NIAN_LIE_REVEAL before the blow.
			if lying() and (done or act_len - act_time + pose_time() < Rules.NIAN_LIE_REVEAL + Rules.DT - 0.0001):
				_reveal(sim)
			if done:
				_set_act(Act.POSE, pose_time())
				sim.events.append({"t": "nian_pose", "pose": pose_name(move, limb), "k": limb, "w": act_len,
					"x": centre.x, "z": centre.y})
		Act.POSE:
			if done:
				_strike(sim)
		Act.SWIPE, Act.STOMP:
			if done:
				_move_done(sim)
		Act.RAGE:
			if done:
				_rest()
		Act.CHARGE:
			_charge(sim)
		Act.DANCE:
			_dance(sim)
			if done:
				_move_done(sim)
		Act.STEP:
			_drag(sim)
			if done:
				_rest()
		Act.FLINCH:
			if done:
				flinch_cool = Rules.NIAN_FLINCH_COOLDOWN
				_rest()
	pos = Vector3(centre.x, 0.0, centre.y)
	_step_rings(sim)
	_step_lash(sim)
	_step_jerks(sim)
	_update_shadow()


## The shadow on the screen: the coming pose and the ticks until it strikes
## (during a routine's rehearsal, the pose it is acting out ahead).
func _update_shadow() -> void:
	match act:
		Act.TELL:
			if rehearsal_n > 0 and act_time < rehearsal_step * float(rehearsal_n) - 0.0001:
				var poses := routine_poses()
				var ticks := routine_ticks()
				if not poses.is_empty():
					var i := mini(floori(act_time / rehearsal_step + 0.0001), poses.size() - 1)
					shadow_pose = poses[i]
					shadow_ticks = ticks[i]
					return
			shadow_pose = pose_name(move, limb)
			shadow_ticks = maxi(1, roundi((act_len - act_time + pose_time()) * Rules.TICK_RATE))
		Act.POSE:
			shadow_pose = pose_name(move, limb)
			shadow_ticks = maxi(1, roundi((act_len - act_time) * Rules.TICK_RATE))
		Act.SWIPE, Act.STOMP, Act.CHARGE, Act.DANCE:
			shadow_pose = pose_name(move, limb)
			shadow_ticks = 0
		_:
			shadow_pose = ""
			shadow_ticks = 0


## The fighters in play, in RoundSim's order.
func _in_play(sim: RoundSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	return ids


func _pick(ids: Array[int]) -> int:
	var pick := ids[_rng.randi_range(0, ids.size() - 1)]
	if pick == last_target and ids.size() > 1:
		pick = ids[_rng.randi_range(0, ids.size() - 1)]
	last_target = pick
	return pick


## Its next move at a fighter it picks: a dance at a crowd (or now and then),
## a stomp at one behind it, a horn charge at one far off, else a swipe; with
## those strings cut, whatever it has left, or it drags itself closer.
func _next_move(sim: RoundSim) -> void:
	var ids := _in_play(sim)
	if ids.is_empty():
		_set_act(Act.IDLE, idle_time())
		return  # nobody on the arena: it dangles
	moves += 1
	target = _pick(ids)
	var f: Fighter = sim.fighters[target]
	var tp := Vector2(f.pos.x, f.pos.z)
	var to := tp - centre
	var dist := to.length()
	var dir := to / dist if dist > 0.05 else facing
	var near := 0
	for id: int in ids:
		var o: Fighter = sim.fighters[id]
		if body_distance(Vector2(o.pos.x, o.pos.z)) <= Rules.NIAN_DANCE_CROWD_RANGE - Rules.NIAN_HALF_WIDTH:
			near += 1
	var roll := _rng.randf()
	if moves > 1 and ((near >= Rules.NIAN_DANCE_CROWD and roll < Rules.NIAN_DANCE_CROWD_CHANCE) or roll < Rules.NIAN_DANCE_CHANCE):
		_begin(sim, Move.DANCE, -1, tp)
		return
	var hind := _nearest_on([HL, HR], tp)
	if facing.dot(dir) < Rules.NIAN_BEHIND_DOT and hind >= 0:
		_begin(sim, Move.STOMP, hind, tp)
		return
	var can_charge := string_on(HEAD) and _lane_run(dir, sim.arena_radius) >= Rules.NIAN_CHARGE_MIN_RUN
	if can_charge and dist >= Rules.NIAN_CHARGE_MIN_RANGE and _rng.randf() < Rules.NIAN_CHARGE_CHANCE:
		facing = dir
		_begin(sim, Move.HORN, HEAD, tp)
		return
	var swipe_reach := Rules.NIAN_SWIPE_REACH + Rules.NIAN_LEG_FORWARD
	if (string_on(FL) or string_on(FR)) and dist <= swipe_reach:
		facing = dir
		_begin(sim, Move.SWIPE, _nearest_on([FL, FR], tp), tp)
		return
	if hind >= 0 and dist <= Rules.NIAN_RING_REACH:
		_begin(sim, Move.STOMP, hind, tp)
	elif can_charge:
		facing = dir
		_begin(sim, Move.HORN, HEAD, tp)
	elif dist <= Rules.NIAN_DANCE_REACH + Rules.NIAN_HALF_WIDTH:
		_begin(sim, Move.DANCE, -1, tp)
	else:
		# Nothing that reaches: it drags itself closer, limp limbs trailing.
		step_dir = dir
		facing = dir
		_clear_move()
		_set_act(Act.STEP, Rules.NIAN_STEP_TIME)


## Of these limbs, the one with its string on nearest `at` (-1: none on).
func _nearest_on(limbs: Array[int], at: Vector2) -> int:
	var best := -1
	var best_d := INF
	for k: int in limbs:
		if not string_on(k):
			continue
		var d := limb_point(k).distance_to(at)
		if d < best_d:
			best_d = d
			best = k
	return best


## How far its centre may run along dir before its head is
## NIAN_CHARGE_EDGE_MARGIN inside the rim.
func _lane_run(dir: Vector2, arena_radius := -1.0) -> float:
	var r := (arena_radius if arena_radius > 0.0 else Rules.PUPPET_FLOOR[0]) - Rules.NIAN_CHARGE_EDGE_MARGIN \
		- Rules.NIAN_HEAD_FORWARD - Rules.NIAN_HEAD_RADIUS
	r = maxf(0.0, r)
	var b := centre.dot(dir)
	var c := centre.length_squared() - r * r
	return maxf(0.0, -b + sqrt(maxf(0.0, b * b - c)))


## A move it picked: a lie now and then in its Rage, else now and then the
## first of a Puppet routine, else a lone move. A lie never hides the dance:
## its reach could not be walked out of in the reveal.
func _begin(sim: RoundSim, m: int, k: int, at: Vector2) -> void:
	if raging and m != Move.DANCE and _rng.randf() < Rules.NIAN_LIE_CHANCE:
		var fakes := _poses_on(true)
		for i in range(fakes.size() - 2, -1, -2):
			if fakes[i] == m and fakes[i + 1] == k:
				fakes.remove_at(i + 1)
				fakes.remove_at(i)
		if not fakes.is_empty():
			var pick := _rng.randi_range(0, (fakes.size() >> 1) - 1) * 2
			start_lie(sim, fakes[pick], fakes[pick + 1], m, k, at)
			return
	var chance := Rules.NIAN_RAGE_ROUTINE_CHANCE if raging else Rules.NIAN_ROUTINE_CHANCE
	if m != Move.DANCE and moves > 1 and _rng.randf() < chance:
		var pool := _poses_on(false)
		var n := Rules.NIAN_ROUTINE_MAX if _rng.randf() < Rules.NIAN_ROUTINE_LONG_CHANCE else Rules.NIAN_ROUTINE_MIN
		var plan := PackedInt32Array([m, k])
		for j in n - 1:
			var at_i := _rng.randi_range(0, (pool.size() >> 1) - 1) * 2
			if pool.size() > 2 and pool[at_i] == plan[plan.size() - 2] and pool[at_i + 1] == plan[plan.size() - 1]:
				at_i = (at_i + 2) % pool.size()  # never the same pose twice running
			plan.append_array(PackedInt32Array([pool[at_i], pool[at_i + 1]]))
		start_routine(sim, plan, at)
		return
	_start(sim, m, k, at)


## The moves its strings can still strike, flat (Move, limb) pairs, in a fixed
## order: swipes, stomps, the horn, and the dance if `dance`.
func _poses_on(dance: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k: int in [FL, FR]:
		if string_on(k):
			out.append_array(PackedInt32Array([Move.SWIPE, k]))
	for k: int in [HL, HR]:
		if string_on(k):
			out.append_array(PackedInt32Array([Move.STOMP, k]))
	if string_on(HEAD):
		out.append_array(PackedInt32Array([Move.HORN, HEAD]))
	if dance:
		out.append_array(PackedInt32Array([Move.DANCE, -1]))
	return out


## Starts a Puppet routine at `at`: plan is flat (Move, limb) pairs, the first
## told now (after the shadow acts them all out), the rest back to back.
## Moves on a cut string are left out.
func start_routine(sim: RoundSim, plan: PackedInt32Array, at: Vector2) -> void:
	var keep := PackedInt32Array()
	for i in range(0, plan.size(), 2):
		if plan[i] != Move.DANCE and plan[i + 1] >= 0 and string_on(plan[i + 1]):
			keep.append_array(PackedInt32Array([plan[i], plan[i + 1]]))
	if keep.is_empty():
		_rest()
		return
	_drop_routine()
	for i in range(2, keep.size(), 2):
		routine_moves.append(keep[i])
		routine_limbs.append(keep[i + 1])
	in_routine = true
	_start(sim, keep[0], keep[1], at, -1.0, routine_rehearsal())
	sim.events.append({"t": "nian_routine", "poses": routine_poses(), "w": act_len + pose_time(),
		"x": centre.x, "z": centre.y})


## Starts a lie at `at`: the shadow (and the whole tell) shows `fake_m` with
## limb `fake_k`, and it will strike `m` with limb `k`.
func start_lie(sim: RoundSim, fake_m: int, fake_k: int, m: int, k: int, at: Vector2) -> void:
	if m == Move.DANCE:
		_start(sim, m, k, at)  # never a lie about the dance: told honestly
		return
	_start(sim, fake_m, fake_k, at)
	true_move = m
	true_limb = k
	true_at = at


## The lie is up: the shadow switches to the true pose with a green flicker,
## and the tell (aim, lane) to the true move's.
func _reveal(sim: RoundSim) -> void:
	var was := pose_name(move, limb)
	var m := true_move
	var k := true_limb
	true_move = Move.NONE
	true_limb = -1
	move = m
	limb = k
	_aim(sim, m, k, true_at)
	flicker = Rules.NIAN_LIE_FLICKER
	var ev := {"t": "nian_lie", "pose": pose_name(m, k), "was": was, "k": k, "w": act_len - act_time + pose_time(),
		"x": centre.x, "z": centre.y}
	if m == Move.HORN:
		ev["ex"] = lane_end.x
		ev["ez"] = lane_end.y
	sim.events.append(ev)
	_update_shadow()


## Its shadow strikes the move's pose (the Telegraph): told for `tell` s (its
## shadow time if negative), plus `rehearsal` s for each routine pose acted out
## first.
func _start(sim: RoundSim, m: int, k: int, at: Vector2, tell := -1.0, rehearsal := 0.0) -> void:
	_clear_move()
	move = m
	limb = k
	sweeps_done = 0
	_aim(sim, m, k, at)
	if rehearsal > 0.0:
		rehearsal_step = rehearsal
		rehearsal_n = 1 + routine_moves.size()
	_set_act(Act.TELL, (tell if tell >= 0.0 else shadow_time()) + rehearsal_step * float(rehearsal_n))
	var ev := {"t": "nian_shadow", "pose": pose_name(m, k), "k": k, "to": target, "w": act_len + pose_time(),
		"rage": raging, "x": centre.x, "z": centre.y}
	if m == Move.HORN:
		ev["ex"] = lane_end.x
		ev["ez"] = lane_end.y
	sim.events.append(ev)
	_update_shadow()


## A move's aim: a swipe's arc toward `at`, a horn charge's lane along its facing.
func _aim(sim: RoundSim, m: int, k: int, at: Vector2) -> void:
	if m == Move.SWIPE:
		var base := limb_point(k)
		var want := (at - base).normalized() if at.distance_to(base) > 0.1 else facing
		var off := clampf(facing.angle_to(want), -deg_to_rad(Rules.NIAN_SWIPE_AIM_MAX_DEG),
			deg_to_rad(Rules.NIAN_SWIPE_AIM_MAX_DEG))
		swipe_aim = facing.rotated(off)
	if m == Move.HORN:
		lane_from = centre
		lane_end = centre + facing * _lane_run(facing, sim.arena_radius)


## The puppet strikes the pose its shadow showed.
func _strike(sim: RoundSim) -> void:
	var at := limb_point(limb) if limb >= 0 else centre
	match move:
		Move.SWIPE:
			_set_act(Act.SWIPE, Rules.NIAN_SWIPE_TIME)
			sim.events.append({"t": "nian_swipe", "k": limb, "x": at.x, "z": at.y,
				"ax": swipe_aim.x, "az": swipe_aim.y})
			_swipe(sim)
		Move.STOMP:
			rings.append({"x": at.x, "z": at.y, "r": Rules.NIAN_LIMB_RADIUS, "struck": {}})
			_set_act(Act.STOMP, Rules.NIAN_STOMP_TIME)
			sim.events.append({"t": "nian_stomp", "k": limb, "x": at.x, "z": at.y})
		Move.HORN:
			lane_end = centre + facing * minf(_lane_run(facing, sim.arena_radius), centre.distance_to(lane_end))
			_set_act(Act.CHARGE, 0.0)
			sim.events.append({"t": "nian_horn_charge", "x": centre.x, "z": centre.y,
				"ex": lane_end.x, "ez": lane_end.y})
		Move.DANCE:
			_set_act(Act.DANCE, Rules.NIAN_DANCE_TIME)
			sim.events.append({"t": "nian_dance", "x": centre.x, "z": centre.y})
		_:
			_rest()


## Whether fighter f is on the arena where its blows can reach it (not
## dodging, hanging on or untouchable).
static func _hittable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.NIAN_TOUCH_HEIGHT and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


func _hit(sim: RoundSim, f: Fighter, dir: Vector2, knock: float, drain: float, lift: float, what: String) -> void:
	var moved := hit_fighter(sim, f, dir, knock, drain, lift)
	sim.events.append({"t": "nian_hit", "id": f.id, "what": what, "x": f.pos.x, "z": f.pos.z,
		"dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})


## The claw slap: every fighter in the arc from its leg, knocked across it.
func _swipe(sim: RoundSim) -> void:
	var base := limb_point(limb)
	var across := -left_side() if limb == FL else left_side()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if not Hazard.in_sweep(base, swipe_aim, p, f.stat("radius"), Rules.NIAN_SWIPE_REACH,
				Rules.NIAN_SWIPE_HALF_ARC_DEG, 0.0):
			continue
		var d := p - base
		var away := d.normalized() if d.length() > 0.05 else swipe_aim
		_hit(sim, f, (across + away * Rules.NIAN_SWIPE_OUT).normalized(), Rules.NIAN_SWIPE_KNOCK,
			Rules.NIAN_SWIPE_DRAIN, Rules.NIAN_SWIPE_LIFT, "swipe")


## Yanked along the lane, ramming whoever its body or head meets (once each).
func _charge(sim: RoundSim) -> void:
	var left := (lane_end - centre).dot(facing)
	var step := Rules.NIAN_CHARGE_SPEED * Rules.DT
	if step >= left:
		centre = lane_end
		_ram(sim)
		_move_done(sim, Rules.NIAN_CHARGE_RECOVER)
		return
	centre += facing * step
	_ram(sim)


func _ram(sim: RoundSim) -> void:
	var a := centre - facing * (Rules.NIAN_HALF_LENGTH - Rules.NIAN_HALF_WIDTH)
	var b := centre + facing * Rules.NIAN_HEAD_FORWARD
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(near) >= Rules.NIAN_HALF_WIDTH + f.stat("radius"):
			continue
		struck[id] = true
		var side := left_side()
		if side.dot(p - centre) < 0.0:
			side = -side
		_hit(sim, f, (facing + side * Rules.NIAN_CHARGE_SIDE).normalized(), Rules.NIAN_CHARGE_KNOCK,
			Rules.NIAN_CHARGE_DRAIN, Rules.NIAN_CHARGE_LIFT, "horn")


## The puppet dance: it spins, and each sweep strikes everyone round it once.
func _dance(sim: RoundSim) -> void:
	facing = facing.rotated(Rules.NIAN_DANCE_SPIN * Rules.DT).normalized()
	var every := Rules.NIAN_DANCE_TIME / float(Rules.NIAN_DANCE_SWEEPS)
	if sweeps_done >= Rules.NIAN_DANCE_SWEEPS or act_time < every * float(sweeps_done) - 0.0001:
		return
	sweeps_done += 1
	var legs := 0
	for k: int in [FL, FR, HL, HR]:
		if string_on(k):
			legs += 1
	var mult := lerpf(Rules.NIAN_DANCE_LIMP_MULT, 1.0, float(legs) / 4.0)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var d := p - centre
		if d.length() > Rules.NIAN_DANCE_REACH + f.stat("radius"):
			continue
		var out := d.normalized() if d.length() > 0.05 else facing
		var spin := Vector2(-out.y, out.x)
		_hit(sim, f, (out + spin * Rules.NIAN_DANCE_SPIN_PUSH).normalized(), Rules.NIAN_DANCE_KNOCK * mult, Rules.NIAN_DANCE_DRAIN * mult,
			Rules.NIAN_DANCE_LIFT, "dance")


## Dragging itself toward its target, limp limbs trailing.
func _drag(sim: RoundSim) -> void:
	centre += step_dir * (Rules.NIAN_STEP_DIST / Rules.NIAN_STEP_TIME) * Rules.DT
	_keep_on_floor(sim)


## As the arena crumbles, it keeps inside the rim.
func _keep_on_floor(sim: RoundSim) -> void:
	var limit := maxf(Rules.NIAN_MIN_ROAM, sim.arena_radius - Rules.NIAN_EDGE_MARGIN)
	if centre.length() > limit:
		centre = centre.limit_length(limit)


## Each stomp's Quake ring rolls out to NIAN_RING_REACH, hitting each fighter
## on the ground it crosses once.
func _step_rings(sim: RoundSim) -> void:
	for i in range(rings.size() - 1, -1, -1):
		var g: Dictionary = rings[i]
		var c := Vector2(float(g["x"]), float(g["z"]))
		var prev := float(g["r"])
		var r := prev + Rules.NIAN_RING_SPEED * Rules.DT
		g["r"] = r
		if r - Rules.NIAN_RING_HALF > Rules.NIAN_RING_REACH:
			rings.remove_at(i)
			continue
		var hit_by: Dictionary = g["struck"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if hit_by.has(id) or not _hittable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			var d := p.distance_to(c)
			var fr := f.stat("radius") * Rules.NIAN_RING_FOOT
			if d + fr < prev - Rules.NIAN_RING_HALF or d - fr > r + Rules.NIAN_RING_HALF:
				continue
			hit_by[id] = true
			_hit(sim, f, (p - c) / d if d > 0.01 else facing, Rules.NIAN_RING_KNOCK, Rules.NIAN_RING_DRAIN,
				Rules.NIAN_RING_LIFT, "stomp")


# --- Cable lash (its Rage) -------------------------------------------------------

func _step_lash(sim: RoundSim) -> void:
	if not raging:
		return
	lash_show = maxf(0.0, lash_show - Rules.DT)
	if lash_warn > 0.0:
		lash_warn = maxf(0.0, lash_warn - Rules.DT)
		if lash_warn <= 0.0:
			_lash_land(sim)
		return
	if act == Act.FLINCH:
		return  # the puppet flinching is the team's opening: no new cable meanwhile
	lash_wait -= Rules.DT
	if lash_wait <= 0.0:
		_lash_mark(sim)


## A loose cable is marked across the arena, rim to rim, through a fighter.
func _lash_mark(sim: RoundSim) -> void:
	lash_wait = _rng.randf_range(Rules.NIAN_LASH_EVERY_MIN, Rules.NIAN_LASH_EVERY_MAX)
	var ids := _in_play(sim)
	if ids.is_empty():
		return
	var f: Fighter = sim.fighters[ids[_rng.randi_range(0, ids.size() - 1)]]
	var p := Vector2(f.pos.x, f.pos.z)
	var d := Vector2.from_angle(_rng.randf() * PI)
	var r := sim.arena_radius
	var b := p.dot(d)
	var root := sqrt(maxf(0.0, b * b - (p.length_squared() - r * r)))
	lash_from = p + d * (-b - root)
	lash_to = p + d * (-b + root)
	lash_warn = Rules.NIAN_LASH_WARN
	sim.events.append({"t": "nian_lash_warn", "w": lash_warn, "x": lash_from.x, "z": lash_from.y,
		"tx": lash_to.x, "tz": lash_to.y})


func _lash_land(sim: RoundSim) -> void:
	lash_show = Rules.NIAN_LASH_SHOW
	sim.events.append({"t": "nian_cable_lash", "x": lash_from.x, "z": lash_from.y, "tx": lash_to.x, "tz": lash_to.y})
	var along := (lash_to - lash_from).normalized()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var q := Geometry2D.get_closest_point_to_segment(p, lash_from, lash_to)
		if p.distance_to(q) > Rules.NIAN_LASH_HALF_WIDTH + f.stat("radius"):
			continue
		var side := Vector2(-along.y, along.x)
		if side.dot(p - q) < 0.0:
			side = -side
		_hit(sim, f, side, Rules.NIAN_LASH_KNOCK, Rules.NIAN_LASH_DRAIN, Rules.NIAN_LASH_LIFT, "lash")


# --- String jerk ------------------------------------------------------------------

## A strike hurt string k (still on): its limb answers with a twitch, then a
## jerk, unless it answered only a moment ago or the Nian is flinching. The
## twitch's length is drawn from its seeded RNG (so no fixed Parry rhythm) and
## the spot it strikes is fixed now, where the limb is. The cooldown starts
## now, so the jerk's own turn-back cannot arm another.
func _arm_jerk(sim: RoundSim, k: int) -> void:
	if jerk_cool[k] > 0.0 or jerk_tell[k] > 0.0 or act == Act.FLINCH or is_defeated():
		return
	jerk_len[k] = _rng.randf_range(Rules.NIAN_JERK_TELL_MIN, Rules.NIAN_JERK_TELL_MAX)
	jerk_tell[k] = jerk_len[k]
	jerk_cool[k] = jerk_len[k] + Rules.NIAN_JERK_COOLDOWN
	var at := limb_point(k)
	jerk_at[k * 2] = at.x
	jerk_at[k * 2 + 1] = at.y
	sim.events.append({"t": "nian_jerk_warn", "k": k, "part": Rules.NIAN_STRINGS[k], "w": jerk_tell[k],
		"x": at.x, "z": at.y})


## Where limb k's jerk strikes (fixed as its twitch began).
func jerk_spot(k: int) -> Vector2:
	return Vector2(jerk_at[k * 2], jerk_at[k * 2 + 1])


## Each limb's twitch runs down, in string order; at its end the limb jerks.
func _step_jerks(sim: RoundSim) -> void:
	for k in STRINGS:
		jerk_cool[k] = maxf(0.0, jerk_cool[k] - Rules.DT)
		jerk_show[k] = maxf(0.0, jerk_show[k] - Rules.DT)
		if jerk_tell[k] <= 0.0:
			continue
		jerk_tell[k] = maxf(0.0, jerk_tell[k] - Rules.DT)
		if jerk_tell[k] <= 0.0001:
			jerk_tell[k] = 0.0
			_jerk(sim, k)
			if is_defeated():
				return


## Limb k jerks at the spot its twitch marked: a strike on every fighter
## standing in its ring (its centre within NIAN_JERK_REACH), knocked away from
## the spot. Parries come first, all of them, whatever the fighters' order: a
## Parry (or a Lotus Dance) turns it back into its own string, once a jerk
## (NIAN_JERK_PARRY_DAMAGE), and a turn-back that cuts the string ends the
## jerk before it strikes anyone. A fighter already reeling (Knockback) from a
## blow is not struck again.
func _jerk(sim: RoundSim, k: int) -> void:
	if not string_on(k):
		return
	jerk_show[k] = Rules.NIAN_JERK_SHOW
	var at := jerk_spot(k)
	sim.events.append({"t": "nian_string_jerk", "k": k, "part": Rules.NIAN_STRINGS[k], "x": at.x, "z": at.y})
	var hit: Array[Fighter] = []
	var turned: Fighter = null
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.NIAN_TOUCH_HEIGHT or f.state == Fighter.State.LEDGE:
			continue
		if Vector2(f.pos.x, f.pos.z).distance_to(at) > Rules.NIAN_JERK_REACH:
			continue
		if f.is_parrying() or f.is_dancing():
			if f.is_parrying():
				f.parry_succeeded()
			sim.events.append({"t": "nian_jerk_parried", "k": k, "by": f.id, "x": at.x, "z": at.y})
			if turned == null:
				turned = f
		elif _hittable(f) and f.state != Fighter.State.KNOCKBACK:
			hit.append(f)
	if turned != null:
		_hurt_string(sim, k, Rules.NIAN_JERK_PARRY_DAMAGE, turned)
		if is_defeated() or not string_on(k):
			jerk_show[k] = 0.0
			return  # turned back into its string and cut it: the limb goes limp, its jerk with it
	for f: Fighter in hit:
		var d := Vector2(f.pos.x, f.pos.z) - at
		_hit(sim, f, d.normalized() if d.length() > 0.05 else (at - centre).normalized(), Rules.NIAN_JERK_KNOCK,
			Rules.NIAN_JERK_DRAIN, Rules.NIAN_JERK_LIFT, "jerk")


# --- Its body and fighters -----------------------------------------------------------

## Fighters standing in its body or head are pushed out. During a horn charge
## a fighter dodging (or untouchable) passes through instead.
func push_out(sim: RoundSim) -> void:
	if is_defeated():
		return
	var s := spine()
	var head := limb_point(HEAD)
	var charging := act == Act.CHARGE
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.NIAN_TOUCH_HEIGHT or f.state == Fighter.State.LEDGE \
				or f.is_untouchable() or (charging and f.state == Fighter.State.DODGE):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var r := f.stat("radius")
		var near := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		var keep := Rules.NIAN_HALF_WIDTH + r
		if p.distance_to(head) - Rules.NIAN_HEAD_RADIUS < p.distance_to(near) - Rules.NIAN_HALF_WIDTH:
			near = head
			keep = Rules.NIAN_HEAD_RADIUS + r
		var d := p - near
		if d.length() >= keep:
			continue
		var n := d.normalized() if d.length() > 0.0001 else left_side()
		var to := near + n * keep
		f.pos.x = to.x
		f.pos.z = to.y


# --- Puppet routine, for the paper screen ------------------------------------------------

## The poses of the routine under way still to strike, in order: the move
## being told first (as shown, so a lie until it is revealed), then the rest.
## Empty with no routine under way.
func routine_poses() -> PackedStringArray:
	var out := PackedStringArray()
	if not in_routine:
		return out
	if (act == Act.TELL or act == Act.POSE) and move != Move.NONE:
		out.append(pose_name(move, limb))
	for i in routine_moves.size():
		out.append(pose_name(routine_moves[i], routine_limbs[i]))
	return out


## Ticks until each of routine_poses() strikes: exact for the move being
## told, estimated for the rest (a horn charge's run is guessed from where it
## stands now).
func routine_ticks() -> PackedInt32Array:
	var out := PackedInt32Array()
	if not in_routine:
		return out
	var t := act_len - act_time  # seconds until what it is doing now is over
	if act == Act.TELL or act == Act.POSE:
		if move != Move.NONE:
			t += pose_time() if act == Act.TELL else 0.0
			out.append(maxi(1, roundi(t * Rules.TICK_RATE)))
			t += _move_time(move, centre.distance_to(lane_end))
	elif act == Act.CHARGE:
		t = (lane_end - centre).dot(facing) / Rules.NIAN_CHARGE_SPEED + Rules.NIAN_CHARGE_RECOVER
	for i in routine_moves.size():
		t += routine_gap() + pose_time()
		out.append(maxi(1, roundi(t * Rules.TICK_RATE)))
		t += _move_time(routine_moves[i], _lane_run(facing))
	return out


## How long move m takes from its blow until it could tell the next (a horn
## charge running `run` m).
static func _move_time(m: int, run: float) -> float:
	match m:
		Move.SWIPE:
			return Rules.NIAN_SWIPE_TIME
		Move.STOMP:
			return Rules.NIAN_STOMP_TIME
		Move.HORN:
			return run / Rules.NIAN_CHARGE_SPEED + Rules.NIAN_CHARGE_RECOVER
		Move.DANCE:
			return Rules.NIAN_DANCE_TIME
	return 0.0


# --- Snapshot ---------------------------------------------------------------------------

## Boss.to_snapshot() (its centre as the spot) plus [9 act length, 10 Move,
## 11 limb, 12 raging, 13 strings' health (0..1, Rules.NIAN_STRINGS order),
## 14 shadow pose, 15 shadow ticks, 16 swipe aim x, 17 z, 18 lane from x,
## 19 z, 20 lane end x, 21 z, 22 rings (flat x, z, radius), 23 lash (from x,
## z, to x, z, seconds of mark left, seconds shown left), 24 limbs (flat x, z
## per string index), 25 the eye's line (-1: none yet), 26 flinch cooldown,
## 27 the Puppet routine's poses still to strike (routine_poses()), 28 ticks
## until each (routine_ticks()), 29 seconds left of a lie's green flicker,
## 30 each limb's String jerk twitch, seconds left (jerk_tell), 31 seconds
## left showing each limb's jerk (jerk_show), 32 where each jerk strikes (flat
## x, z per limb, jerk_at), 33 each twitch's full length (jerk_len)].
func to_snapshot() -> Array:
	var hp := PackedFloat32Array()
	var limbs := PackedFloat32Array()
	for k in STRINGS:
		hp.append(string_hp[k] / maxf(string_max, 0.001))
		var p := limb_point(k)
		limbs.append_array(PackedFloat32Array([p.x, p.y]))
	var rf := PackedFloat32Array()
	for g: Dictionary in rings:
		rf.append_array(PackedFloat32Array([g["x"], g["z"], g["r"]]))
	return [kind, centre.x, centre.y, facing.x, facing.y, act, act_time, health, max_health,
		act_len, move, limb, raging, hp, shadow_pose, shadow_ticks, swipe_aim.x, swipe_aim.y,
		lane_from.x, lane_from.y, lane_end.x, lane_end.y, rf,
		PackedFloat32Array([lash_from.x, lash_from.y, lash_to.x, lash_to.y, lash_warn, lash_show]),
		limbs, eye_line if eye_open else -1, flinch_cool, routine_poses(), routine_ticks(), flicker,
		PackedFloat32Array(jerk_tell), PackedFloat32Array(jerk_show), PackedFloat32Array(jerk_at),
		PackedFloat32Array(jerk_len)]
