class_name DragonBoss
extends Boss
## Lady Lung, the Pearl Dragon: Boss Rush's third rung
## (docs/boss-pearl-dragon.md, Rules.DRAGON_*), fought over the Sea of Clouds
## (CloudSea). A long, vain, playful cloud dragon circling above the arena,
## chasing its Pearl. Its loop:
##
## - The Pearl is a GongBall it owns (ball()): fighters strike it like the
##   Gong Golf ball, through RoundSim's own strike code. It rolls, rides a
##   drifting cloud, and falls off any edge (the dragon catches it below).
## - CIRCLE: high above everyone (no strike reaches it), going round. When a
##   Pearl a fighter struck comes to rest it dives at it; a Pearl left alone
##   (unstruck) DRAGON_SWOOP_AFTER s it swoops for anyway, grabbing it.
##   Otherwise, every DRAGON_REST s, a tail sweep or a Cloud puff.
## - DIVE_WINDUP (the Telegraph: its landing lane glows on the floor), then
##   DIVE down the lane, hitting anyone in it once. In the open it grabs the
##   Pearl and climbs away (LIFT, then HOLD).
## - Pearl holes (Rules.DRAGON_HOLE_COUNT), evenly all round just inside the
##   main floor's rim. Only one counts, the target hole (target_hole), drawn by
##   her own seeded RNG at the start and each time she rises from a bridge: a
##   struck Pearl rolling slowly over it drops in (sunk); into any other it is
##   spat back out (dragon_pearl_rejected), harmless. At a sunk Pearl she
##   dives for it, misses, and overshoots out past the rim: CRASH, then
##   STUNNED with its body lying across the void as floor
##   (CloudSea.set_bridge) and its head at the far end, the Pearl popping out
##   of its hole, then the
##   LIFTOFF_WARN Telegraph, then it rises and the bridge is gone. Its head
##   takes strikes in full while it lies there; its two whiskers are Parts.
##   In its Rage each landing gets two dives: a pass, then the real one.
## - HOLD (the Pearl in its claw): it hovers at the rim, its claw over the
##   floor, firing Pearl bolts (BOLT_WINDUP Telegraph; threes in its Rage). A
##   Parry sends a bolt back into it; a charged Swing Bats it back. Strikes on
##   the claw loosen its grip until the Pearl flies out (then it SULKs);
##   after DRAGON_HOLD_TIME it drops it itself to show off (LAUGH).
## - TAIL_WINDUP (its arc marked on the floor), TAIL: the sweep; in its Rage
##   it leaves fire clouds that burn briefly. As it ends a Cloud wave rolls
##   out from her tail across the whole main floor (two in her Rage): Dodge
##   through it, or stand on a drifting cloud.
## - DASH_LOCK (a ring round the fighter she marks), then DASH_WINDUP (the
##   lane through it glows) and DASH, edge to edge, 3 passes (4 in her Rage),
##   each through it at a new angle (60-120 degrees off the last): the Streak.
## - Her moves are drawn by weight, the last one weighing far less, so the
##   same move rarely comes twice running.
## - PUFF_WINDUP (the cloud ringed): it blows a drifting cloud away.
## - Thunder imps ride the drifting clouds (one each, a fixed pool): each
##   Telegraphs, then throws a slow lightning orb at a fighter, all through
##   the fight but while she lies Stunned. A strike knocks one off (silent
##   until she has flown DRAGON_IMP_RETURN s); so does its orb sent back.
## - RAGE below DRAGON_RAGE_AT; the Crumbling rim at 2/3 and 1/3 of its
##   health; DEFEATED when its health is gone.
##
## Deterministic like every Boss (ADR 0014, 0015): plain variables and packed
## arrays, its seeded RNG for its moves and a second one (_fx) for its laughs
## and the Pearl's glitch, fighters read in RoundSim's order.

## New acts go at the end (the client maps each to a clip by number).
enum Act { CIRCLE, DIVE_WINDUP, DIVE, LIFT, HOLD, BOLT_WINDUP, TAIL_WINDUP, TAIL, PUFF_WINDUP, CRASH, STUNNED,
	LIFTOFF_WARN, SULK, LAUGH, RAGE, DEFEATED, DASH_LOCK, DASH_WINDUP, DASH }
## Her moves while circling (_next_move), for not repeating herself.
enum Move { NONE = -1, TAIL, DASH, PUFF }
## What a strike reaches (aimed_part).
enum Part { NONE = -1, HEAD, WHISKER_L, WHISKER_R, BODY, CLAW, IMP }
## A bolt's slot in the pool: free, flying at fighters, or sent back (+ BAT:
## batted rather than Parried).
enum Bolt { FREE, FLYING, RETURNING, BATTED }
## A Thunder imp: on its cloud (its next throw due), Telegraphing a throw, or
## knocked off (silent).
enum Imp { PERCHED, WINDUP, OFF }

var act: int = Act.CIRCLE
var act_time: float = 0.0
var act_len: float = Rules.DRAGON_FIRST_REST
var raging: bool = false
## Its head: where it is (x, z), its height and which way it faces.
var head: Vector2 = Vector2.ZERO
var alt: float = Rules.DRAGON_FLY_ALT
var heading: Vector2 = Vector2.RIGHT
## Its body behind the head, DRAGON_SEG_LEN apart (seg 0 nearest the head),
## and each point's height.
var body := PackedVector2Array()
var body_alt := PackedFloat32Array()
## Lying across the void as a bridge (CRASH, STUNNED, LIFTOFF_WARN, and
## Defeated where it lay).
var lying: bool = false
## Its circling angle round the centre (rad).
var orbit: float = 0.0
var aimed_part: int = Part.NONE
var whisker_health := PackedFloat32Array([Rules.DRAGON_WHISKER_HEALTH, Rules.DRAGON_WHISKER_HEALTH])

## The Pearl, and whether it is in the claw. armed: a fighter struck it since
## the dragon last went for it (its rest then brings a dive). pearl_rest: s
## at rest; pearl_idle: s at rest unstruck.
var pearl := GongBall.new()
var held: bool = false
var armed: bool = false
var pearl_rest: float = 0.0
var pearl_idle: float = 0.0
## The Pearl hole the Pearl lies sunk in (1..N; 0: none), and for how long.
var sunk: int = 0
var sunk_time: float = 0.0
## The target hole (1..N): the one Pearl hole that counts. Drawn from
## _hole_rng (its own, so her moves' draws stay as they were).
var target_hole: int = 1
## The Pearl hole that last spat the Pearl out (0: none): it neither draws it
## in nor takes it again until a fighter strikes it.
var spat: int = 0
var _hole_rng := RandomNumberGenerator.new()
## Strikes the claw can still take before the Pearl flies out.
var grip: float = Rules.DRAGON_CLAW_GRIP
## A fighter's strike moved the Pearl since the last tick.
var struck_now: bool = false
## The main floor's radius now (the Crumbling rim), for the client.
var rim: float = 0.0

## The dive: its lane (from, to, direction, half-width), whether it ends in a
## crash, whether it is a Rage pass (no grab), a swoop (grabs, never
## crashes), dives still to come for this landing, and who it has hit.
var lane_from: Vector2 = Vector2.ZERO
var lane_to: Vector2 = Vector2.ZERO
var lane_dir: Vector2 = Vector2.RIGHT
var lane_half: float = Rules.DRAGON_LANE_HALF
var dive_crash: bool = false
var dive_pass: bool = false
var swoop: bool = false
var dives_left: int = 0
var struck: Dictionary = {}
## The drifting cloud a crash's lane aims its head at (1..N; 0: none). Once
## landed the bridge lies still: the cloud drifts on under it, never moving it.
var dive_cloud: int = 0

## Holding: its spot's angle round the rim, how long it has held the Pearl,
## and the fighter its next bolts are for.
var hold_ang: float = 0.0
var hold_time: float = 0.0
var bolt_target: int = NO_TARGET
var last_target: int = NO_TARGET
var moves: int = 0

## The tail sweep: its pivot, the angle it starts from, its signed span.
var tail_c: Vector2 = Vector2.ZERO
var tail_from: float = 0.0
var tail_span: float = 0.0
## Fire clouds (its Rage): {"x", "z", "left", "struck": {id: true}}.
var fire: Array[Dictionary] = []
## The cloud a Cloud puff is for (1..N; 0: none).
var puff_k: int = 0
## The move she made last (Move), so the next rarely repeats it.
var last_move: int = Move.NONE
## Seconds since her last move: once it reaches move_every() her next move
## comes before any dive at the Pearl.
var since_move: float = 0.0
## Cloud waves (a fixed pool, ADR 0015): on or not, the tail they roll from,
## straight in from it, the front's distance from it (below
## DRAGON_WAVE_START: still to come, a Rage's second wave), how far it rolls,
## and whom each has knocked.
var wave_on := PackedInt32Array()
var wave_c := PackedVector2Array()
var wave_dir := PackedVector2Array()
var wave_r := PackedFloat32Array()
var wave_end := PackedFloat32Array()
var wave_struck: Array[Dictionary] = []
## The Streak: the fighter she marked, and passes still to run (its
## lane is the dive's: lane_from, lane_to, lane_dir, lane_half).
var dash_target: int = NO_TARGET
var dashes_left: int = 0
## How many fighters her health is for now (it drops as fighters go out for
## good).
var team_now: int = 1

## The Pearl bolt pool (ADR 0015).
var bolt_kind := PackedInt32Array()
var bolt_pos := PackedVector2Array()
var bolt_vel := PackedVector2Array()
var bolt_age := PackedFloat32Array()
var bolt_who := PackedInt32Array()
var bolt_serial := PackedInt32Array()
var _serial: int = 0

## Flavour (its laughs, the Pearl's glitch): from _fx, so they never change
## its moves. Seconds left of each, for the client.
var _fx := RandomNumberGenerator.new()

## Thunder imps, one per drifting cloud (imp i on cloud i + 1): its state,
## seconds left of it (to its next throw, its Telegraph, or its return),
## where it is, and whom it throws at. aimed_imp: the imp a strike reaches.
## Their own RNG, so they never change her moves.
var imp_state := PackedInt32Array()
var imp_time := PackedFloat32Array()
var imp_at := PackedVector2Array()
var imp_target := PackedInt32Array()
var aimed_imp: int = -1
var _imp_rng := RandomNumberGenerator.new()
## Their lightning orbs (a fixed pool, ADR 0015): Bolt.FREE, FLYING or
## RETURNING (Parried or Batted back to the imp that threw it).
var orb_kind := PackedInt32Array()
var orb_pos := PackedVector2Array()
var orb_vel := PackedVector2Array()
var orb_age := PackedFloat32Array()
var orb_imp := PackedInt32Array()
var orb_who := PackedInt32Array()
var orb_serial := PackedInt32Array()
var glitch_left: float = 0.0
var laugh_left: float = 0.0


func begin(fighters: int) -> void:
	max_health = Rules.DRAGON_HEALTH + Rules.DRAGON_HEALTH_PER_FIGHTER * fighters
	health = max_health
	team_now = fighters
	wave_on.resize(Rules.DRAGON_WAVE_MAX)
	wave_c.resize(Rules.DRAGON_WAVE_MAX)
	wave_dir.resize(Rules.DRAGON_WAVE_MAX)
	wave_r.resize(Rules.DRAGON_WAVE_MAX)
	wave_end.resize(Rules.DRAGON_WAVE_MAX)
	wave_struck.clear()
	for i in Rules.DRAGON_WAVE_MAX:
		wave_struck.append({})
	orbit = -PI * 0.5
	head = Vector2.from_angle(orbit) * Rules.DRAGON_CIRCLE_R
	heading = Vector2.from_angle(orbit + PI * 0.5)
	body.resize(Rules.DRAGON_SEGMENTS)
	body_alt.resize(Rules.DRAGON_SEGMENTS)
	for i in Rules.DRAGON_SEGMENTS:
		body[i] = head - heading * Rules.DRAGON_SEG_LEN * float(i + 1)
		body_alt[i] = Rules.DRAGON_FLY_ALT
	pearl.lofts = true
	pearl.lob_lift = Rules.PROP_LOB_LIFT
	pearl.chip_keep = Rules.PROP_LOB_FLAT_KEEP
	pearl.pos = Vector3(Rules.DRAGON_PEARL_START.x, 0.0, Rules.DRAGON_PEARL_START.y)
	bolt_kind.resize(Rules.DRAGON_BOLT_MAX)
	bolt_pos.resize(Rules.DRAGON_BOLT_MAX)
	bolt_vel.resize(Rules.DRAGON_BOLT_MAX)
	bolt_age.resize(Rules.DRAGON_BOLT_MAX)
	bolt_who.resize(Rules.DRAGON_BOLT_MAX)
	bolt_serial.resize(Rules.DRAGON_BOLT_MAX)
	var n := CloudSea.drifting_cloud_count()
	imp_state.resize(n)
	imp_time.resize(n)
	imp_at.resize(n)
	imp_target.resize(n)
	for i in n:
		imp_state[i] = Imp.PERCHED
		imp_time[i] = Rules.DRAGON_IMP_FIRST + Rules.DRAGON_IMP_STAGGER * float(i)
		imp_target[i] = NO_TARGET
		var c := CloudSea.path_center(i + 1, 0.0)
		imp_at[i] = c - c.normalized() * float(Rules.CLOUD_SEA_CLOUDS[i]["radius"]) * Rules.DRAGON_IMP_IN
	orb_kind.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_pos.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_vel.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_age.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_imp.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_who.resize(Rules.DRAGON_IMP_ORB_MAX)
	orb_serial.resize(Rules.DRAGON_IMP_ORB_MAX)
	_place()


func seed_with(value: int) -> void:
	super.seed_with(value)
	_fx.seed = value ^ 0x5bd1e995
	_imp_rng.seed = value ^ 0x2545f491
	_hole_rng.seed = value ^ 0x3c6ef372
	target_hole = 0
	_choose_target()


func hit_radius() -> float:
	return Rules.DRAGON_HIT_RADIUS


func is_raging() -> bool:
	return raging


func is_stunned() -> bool:
	return act == Act.CRASH or act == Act.STUNNED or act == Act.LIFTOFF_WARN


func damage_mult() -> float:
	return Rules.DRAGON_STUN_DAMAGE_MULT if is_stunned() else Rules.DRAGON_GUARD_MULT


func floor_for_health() -> float:
	var h := health / maxf(max_health, 0.001)
	var k := 0
	for at: float in Rules.CLOUD_SEA_FLOOR_AT:
		if h < at:
			k += 1
	return Rules.CLOUD_SEA_FLOOR[k]


func ball() -> GongBall:
	if held or sunk >= 1 or is_defeated() or pearl.pos.y < Rules.DRAGON_PEARL_UNHITTABLE_Y:
		return null
	return pearl


func ball_hit_event() -> String:
	return "dragon_pearl_hit"


## The Pearl, lying free, rides a drifting cloud like a fighter
## (CloudSea.round_step carries it; not while something holds it, pinned).
func riders() -> Array[Fighter]:
	var out: Array[Fighter] = []
	if not held and sunk == 0 and not is_defeated() and not pearl.pinned:
		out.append(pearl)
	return out


## How many whiskers are broken (0, 1 or 2).
func whiskers_broken() -> int:
	return int(whisker_health[0] <= 0.0) + int(whisker_health[1] <= 0.0)


## Where whisker k (0 left, 1 right) is.
func whisker_point(k: int) -> Vector2:
	var side := Vector2(heading.y, -heading.x) * (1.0 if k == 0 else -1.0)
	return head + heading * Rules.DRAGON_HEAD_RADIUS * 0.6 + side * Rules.DRAGON_WHISKER_SPREAD


## Its fore claw (holding the Pearl): DRAGON_CLAW_BACK m behind its head
## along its body, held out DRAGON_CLAW_SIDE m to the side nearer the
## arena's centre (so it shows from above, clear of its body).
func claw_point() -> Vector2:
	var left := Rules.DRAGON_CLAW_BACK
	var a := head
	var on := head - heading * Rules.DRAGON_CLAW_BACK
	var along := heading
	for i in body.size():
		var step := a.distance_to(body[i])
		if step >= left and step > 0.0001:
			on = a + (body[i] - a) * (left / step)
			along = (a - body[i]) / step
			break
		left -= step
		a = body[i]
	var side := Vector2(-along.y, along.x)
	if side.dot(-on) < 0.0:
		side = -side
	return on + side * Rules.DRAGON_CLAW_SIDE


func grip_max() -> float:
	return Rules.DRAGON_CLAW_GRIP_BARE if whiskers_broken() >= 2 else Rules.DRAGON_CLAW_GRIP


func pearl_at() -> Vector2:
	return Vector2(pearl.pos.x, pearl.pos.z)


## Whether the Pearl lies still on a floor.
func pearl_resting() -> bool:
	return not held and sunk == 0 and pearl.pos.y <= 0.001 and Vector2(pearl.vel.x, pearl.vel.z).length() < Rules.DRAGON_PEARL_REST_SPEED


## Where Pearl hole k (1..N) is on a main floor of radius r.
static func hole_point(k: int, r: float) -> Vector2:
	var deg := Rules.DRAGON_HOLE_FIRST_DEG + 360.0 * float(k - 1) / float(Rules.DRAGON_HOLE_COUNT)
	return Vector2.from_angle(deg_to_rad(deg)) * maxf(0.5, r - Rules.DRAGON_HOLE_IN)


static func hole_count() -> int:
	return Rules.DRAGON_HOLE_COUNT


## Where Pearl hole k is now.
func hole_at(k: int) -> Vector2:
	return hole_point(k, rim if rim > 0.0 else Rules.CLOUD_SEA_FLOOR[0])


## The Pearl hole nearest p (1..N).
func nearest_hole(p: Vector2) -> int:
	var best := 1
	for k in range(2, hole_count() + 1):
		if hole_at(k).distance_to(p) < hole_at(best).distance_to(p) - 0.0001:
			best = k
	return best


## Draws a new target hole: never the last one, nor the hole nearest the
## Pearl now (candidates in hole order, so every peer draws the same).
func _choose_target() -> void:
	var near := nearest_hole(pearl_at())
	var ids: Array[int] = []
	for k in range(1, hole_count() + 1):
		if k != target_hole and k != near:
			ids.append(k)
	target_hole = ids[_hole_rng.randi_range(0, ids.size() - 1)]
	if spat == target_hole:
		spat = 0


## The dive's lane for the current whiskers.
func lane_half_now() -> float:
	return Rules.DRAGON_LANE_HALF * (Rules.DRAGON_WHISKER_LANE_MULT if whiskers_broken() > 0 else 1.0)


func dive_speed() -> float:
	return Rules.DRAGON_DIVE_SPEED * (Rules.DRAGON_WHISKER_SPEED_MULT if whiskers_broken() > 0 else 1.0)


## Her Stunned spell: shorter against a bigger team (more of them on her
## head at once), DRAGON_TEAM_STUN less for each fighter past two.
func stun_time() -> float:
	var team := maxf(0.5, 1.0 - Rules.DRAGON_TEAM_STUN * float(team_now - 2))
	return (Rules.DRAGON_RAGE_STUN_TIME if raging else Rules.DRAGON_STUN_TIME) * minf(1.0, team)


func rest_time() -> float:
	return (Rules.DRAGON_RAGE_REST if raging else Rules.DRAGON_REST) * team_pace()


## Her rests and her Thunder imps' throws are this much as long for the team
## still fighting (Rules.DRAGON_TEAM_QUICKEN): quicker against a big team,
## slower against one fighter left.
func team_pace() -> float:
	return 1.0 / maxf(0.67, 1.0 + Rules.DRAGON_TEAM_QUICKEN * float(team_now - 2))


## The bridge's points, tail to head (empty when it is not lying).
func bridge_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in range(body.size() - 1, -1, -1):
		out.append(body[i])
	out.append(head)
	return out


# --- As a strike target --------------------------------------------------------

## Strikes reach the nearest of its parts within reach of the floor: lying,
## its head, whiskers and body; diving, its head; holding, its claw. Circling
## high it is out of reach (its strike point stays up there).
func aim_from(from: Vector2) -> void:
	aimed_part = Part.NONE
	var best := Vector2.INF
	var best_y := alt
	if lying and not is_defeated():
		best = _surface(head, from, Rules.DRAGON_HEAD_RADIUS)
		aimed_part = Part.HEAD
		for k in 2:
			if whisker_health[k] <= 0.0:
				continue
			var w := _surface(whisker_point(k), from, Rules.DRAGON_WHISKER_RADIUS)
			if from.distance_to(w) < from.distance_to(best):
				best = w
				aimed_part = Part.WHISKER_L + k
		if from.distance_to(best) > Rules.DRAGON_HEAD_FIRST:
			# Too far from its head: the nearest of its body.
			for i in body.size():
				var a := head if i == 0 else body[i - 1]
				var q := Geometry2D.get_closest_point_to_segment(from, a, body[i])
				var s := _surface(q, from, Rules.DRAGON_BRIDGE_WIDTH * 0.5)
				if from.distance_to(s) < from.distance_to(best):
					best = s
					aimed_part = Part.BODY
		best_y = 0.0
	elif (act == Act.DIVE or act == Act.DASH) and alt <= Rules.DRAGON_REACH_Y:
		best = _surface(head, from, Rules.DRAGON_HEAD_RADIUS)
		aimed_part = Part.HEAD
		best_y = alt
	elif held and (act == Act.HOLD or act == Act.BOLT_WINDUP):
		best = _surface(claw_point(), from, Rules.DRAGON_CLAW_RADIUS)
		aimed_part = Part.CLAW
		best_y = Rules.DRAGON_CLAW_Y
	if not is_defeated():
		for k in imp_state.size():
			if imp_state[k] == Imp.OFF:
				continue
			var s := _surface(imp_at[k], from, Rules.DRAGON_IMP_RADIUS)
			if aimed_part == Part.NONE or from.distance_to(s) < from.distance_to(best):
				best = s
				best_y = 0.0
				aimed_part = Part.IMP
				aimed_imp = k
	if aimed_part == Part.NONE:
		pos = Vector3(head.x, alt, head.y)
		return
	pos = Vector3(best.x, best_y, best.y)


## The point on a disc round c (radius r) nearest `from`.
static func _surface(c: Vector2, from: Vector2, r: float) -> Vector2:
	var d := from - c
	return c + d.normalized() * minf(r, d.length()) if d.length() > 0.001 else c


func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated() or aimed_part == Part.NONE or pos.y > Rules.DRAGON_REACH_Y:
		return -1.0
	if aimed_part == Part.IMP:
		_knock_imp(sim, aimed_imp, by.id if by != null else NO_TARGET)
		_lose(sim, by, Rules.DRAGON_IMP_KNOCK_DAMAGE)
		return Rules.DRAGON_IMP_KNOCK_DAMAGE
	var mult := damage_mult()
	match aimed_part:
		Part.BODY:
			mult = Rules.DRAGON_GUARD_MULT  # strikes elsewhere barely scratch it
		Part.WHISKER_L, Part.WHISKER_R:
			_hurt_whisker(sim, aimed_part - Part.WHISKER_L, amount, by)
		Part.CLAW:
			mult = Rules.DRAGON_GUARD_MULT
			grip -= amount
			if grip <= 0.0 and held:
				_knock_pearl_out(sim, by)
	var dealt := maxf(0.0, amount * mult)
	_lose(sim, by, dealt)
	return dealt


func _lose(sim: RoundSim, by: Fighter, dealt: float) -> void:
	health = maxf(0.0, health - dealt)
	if health <= 0.0:
		_defeat(sim, by)
		return
	if dealt > 0.0 and not raging and health < max_health * Rules.DRAGON_RAGE_AT:
		_enter_rage(sim)


func _hurt_whisker(sim: RoundSim, k: int, amount: float, by: Fighter) -> void:
	if whisker_health[k] <= 0.0:
		return
	whisker_health[k] = maxf(0.0, whisker_health[k] - amount)
	if whisker_health[k] > 0.0:
		return
	var at := whisker_point(k)
	sim.events.append({"t": "dragon_whisker_break", "k": k, "by": by.id if by != null else NO_TARGET,
		"both": whiskers_broken() >= 2, "x": at.x, "z": at.y})
	if whiskers_broken() >= 2:
		grip = minf(grip, grip_max())


## Its own bolt came back into it: in full, whatever its guard.
func _hurt(sim: RoundSim, by: int, amount: float, bat: bool) -> void:
	if is_defeated():
		return
	sim.events.append({"t": "boss_hit", "by": by, "dmg": amount, "stun": is_stunned(), "sig": false,
		"shock": false, "bolt": true, "bat": bat, "x": head.x, "z": head.y, "hp": maxf(0.0, health - amount)})
	_lose(sim, sim.fighters.get(by) as Fighter, amount)


func _enter_rage(sim: RoundSim) -> void:
	raging = true
	sim.events.append({"t": "dragon_rage", "x": head.x, "z": head.y})
	if act == Act.CIRCLE or act == Act.HOLD:
		_set_act(Act.RAGE, Rules.DRAGON_RAGE_TIME)


func _defeat(sim: RoundSim, by: Fighter) -> void:
	for i in Rules.DRAGON_BOLT_MAX:
		bolt_kind[i] = Bolt.FREE
	for i in Rules.DRAGON_IMP_ORB_MAX:
		orb_kind[i] = Bolt.FREE
	for k in imp_state.size():
		imp_state[k] = Imp.OFF  # they flee with her
	for i in Rules.DRAGON_WAVE_MAX:
		wave_on[i] = 0
	fire.clear()
	if held:
		held = false
		sunk = 0
		pearl.pos = Vector3(claw_point().x, Rules.DRAGON_CLAW_Y, claw_point().y)
		pearl.vel = Vector3.ZERO
	sim.events.append({"t": "dragon_defeated", "x": head.x, "z": head.y, "lying": lying})
	super._defeat(sim, by)
	act = Act.DEFEATED
	act_time = 0.0


# --- The loop ----------------------------------------------------------------------

func _set_act(a: int, length := 0.0) -> void:
	act = a
	act_time = 0.0
	act_len = length


func boss_step(sim: RoundSim) -> void:
	act_time += Rules.DT
	since_move += Rules.DT
	glitch_left = maxf(0.0, glitch_left - Rules.DT)
	laugh_left = maxf(0.0, laugh_left - Rules.DT)
	if is_defeated():
		_place()
		return
	_follow_team(sim)
	shrink_floor(sim)
	rim = sim.arena_radius
	_glitch(sim)
	_step_pearl(sim)
	match act:
		Act.CIRCLE:
			_circle(sim)
		Act.DIVE_WINDUP:
			_dive_windup(sim)
		Act.DIVE:
			_dive(sim)
		Act.LIFT:
			_fly_to(head + heading * Rules.DRAGON_LIFT_AHEAD, Rules.DRAGON_FLY_SPEED, Rules.DRAGON_FLY_ALT)
			if act_time >= act_len - 0.0001:
				orbit = head.angle()
				_after_move()
		Act.HOLD:
			_hold(sim)
		Act.BOLT_WINDUP:
			_hover_hold(sim)
			if act_time >= act_len - 0.0001:
				_fire_bolts(sim)
		Act.TAIL_WINDUP:
			_fly_to(tail_c, Rules.DRAGON_RUSH_SPEED, Rules.DRAGON_HOLD_ALT)
			if act_time >= act_len - 0.0001:
				_set_act(Act.TAIL, Rules.DRAGON_TAIL_TIME)
				struck.clear()
				sim.events.append({"t": "dragon_tail_sweep", "x": tail_c.x, "z": tail_c.y, "a": tail_from, "span": tail_span})
		Act.TAIL:
			_tail(sim)
		Act.PUFF_WINDUP:
			_puff_windup(sim)
		Act.DASH_LOCK:
			_dash_lock(sim)
		Act.DASH_WINDUP:
			_dash_windup(sim)
		Act.DASH:
			_dash(sim)
		Act.CRASH:
			if act_time >= act_len - 0.0001:
				_set_act(Act.STUNNED, stun_time())
		Act.STUNNED:
			if act_time >= act_len - 0.0001:
				_set_act(Act.LIFTOFF_WARN, Rules.DRAGON_LIFTOFF_WARN)
				sim.events.append({"t": "dragon_liftoff", "x": head.x, "z": head.y, "w": act_len})
		Act.LIFTOFF_WARN:
			if act_time >= act_len - 0.0001:
				_rise(sim)
		Act.SULK, Act.LAUGH, Act.RAGE:
			_fly_to(head, 0.0, Rules.DRAGON_HOLD_ALT if act != Act.RAGE else alt)
			if act_time >= act_len - 0.0001:
				_after_move()
	_follow()
	_step_bolts(sim)
	_step_imps(sim)
	_step_orbs(sim)
	_bats(sim)
	_step_fire(sim)
	_step_waves(sim)
	_place()


## When a fighter is out for good (no Stock left and the pool spent), its
## share of her health comes off, the same share of it left.
func _follow_team(sim: RoundSim) -> void:
	var n := 0
	for id: int in sim.fighters:
		if (sim.fighters[id] as Fighter).is_in() or int(sim.stocks.get(id, 0)) > 0:
			n += 1
	n = maxi(1, n)
	if n >= team_now:
		return
	var want := Rules.DRAGON_HEALTH + Rules.DRAGON_HEALTH_PER_FIGHTER * float(n)
	health *= want / maxf(max_health, 0.001)
	max_health = want
	team_now = n


## Back to its loop after a move: holding the Pearl, to HOLD; else circling.
func _after_move() -> void:
	if held:
		_start_hold()
	else:
		orbit = head.angle()
		_set_act(Act.CIRCLE, rest_time())


func _place() -> void:
	pos = Vector3(head.x, alt, head.y)
	facing = heading


func after_step(sim: RoundSim) -> void:
	if is_defeated():
		return
	for ev: Dictionary in sim.events:
		if String(ev["t"]) == "ringout":
			_laugh(sim)
			return


## Moves its head toward goal at up to speed (m/s), facing where it goes,
## and its height toward want_alt.
func _fly_to(goal: Vector2, speed: float, want_alt: float) -> void:
	var d := goal - head
	var step := minf(d.length(), speed * Rules.DT)
	if step > 0.001:
		head += d.normalized() * step
		if step > 0.02:
			heading = d.normalized()
	alt = move_toward(alt, want_alt, Rules.DRAGON_CLIMB * Rules.DT)


## Its body follows its head, each point the one before it; lying, it stays.
func _follow() -> void:
	if lying:
		return
	var prev := head
	var prev_alt := alt
	for i in body.size():
		var d := body[i] - prev
		if d.length() > Rules.DRAGON_SEG_LEN:
			body[i] = prev + d.normalized() * Rules.DRAGON_SEG_LEN
		body_alt[i] = lerpf(body_alt[i], prev_alt, 0.3)
		prev = body[i]
		prev_alt = body_alt[i]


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


## Lying as a bridge, no one on it falls into the sea: a fighter over the
## open sea within Rules.DRAGON_BRIDGE_GRIP of its sides (where
## CloudSea.on_floor still holds it up) is held back to its edge, its speed
## off the side gone, so no walk, Combo, Dodge or knock carries it off; real
## floor (the main floor or a cloud) beside it it may step onto freely. And
## its head is a wall at the bridge's end: a fighter on its body (within the
## bridge's width of its line) behind its head is held DRAGON_HEAD_WALL + its
## radius short of the head's centre, straight back along the body; anyone
## else is pushed out of that disc round the head (back along the body if
## that would leave it over the sea). Runs after the fighters and the Boss
## have moved (RoundSim.step).
func push_out(sim: RoundSim) -> void:
	if not lying or is_defeated():
		return
	var sea := sim.hazard as CloudSea
	var half := Rules.DRAGON_BRIDGE_WIDTH * 0.5
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.state == Fighter.State.LEDGE:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if sea != null and sea.has_bridge() and f.pos.y >= 0.0 and sea.cloud_under(p) < 0:
			var near := sea.bridge_nearest(p)
			var out := p - near
			if out.length() > half and out.length() <= half + Rules.DRAGON_BRIDGE_GRIP + 0.0001:
				var n := out / out.length()
				p = near + n * half
				var into := Vector2(f.vel.x, f.vel.z).dot(n)
				if into > 0.0:
					f.vel.x -= n.x * into
					f.vel.z -= n.y * into
		var stop := Rules.DRAGON_HEAD_WALL + f.stat("radius")
		var rel := p - head
		var along := rel.dot(heading)
		var side := rel - heading * along
		var to := p
		if along <= 0.0 and side.length() <= half + f.stat("radius"):
			if along > -stop:
				to = head + side - heading * stop
		elif rel.length() < stop:
			to = head + (rel / rel.length() if rel.length() > 0.0001 else heading) * stop
			if sea != null and sea.cloud_under(to) < 0 and not sea.on_bridge(to):
				to = head + side.limit_length(half) - heading * stop
		f.pos.x = to.x
		f.pos.z = to.y


## Whether fighter f is on the ground where its lane, tail, bolts and fire
## reach (not dodging, hanging on or untouchable).
static func _touchable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.DRAGON_TOUCH_HEIGHT and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


func _hit(sim: RoundSim, f: Fighter, dir: Vector2, knock: float, drain: float, lift: float, what: String) -> void:
	var moved := hit_fighter(sim, f, dir, knock, drain, lift)
	sim.events.append({"t": "dragon_hit", "id": f.id, "w": what, "x": f.pos.x, "z": f.pos.z, "dx": dir.x,
		"dz": dir.y, "moved": moved, "smash": f.smashed})


func _laugh(sim: RoundSim, force := false) -> void:
	var chance := Rules.DRAGON_RAGE_LAUGH_CHANCE if raging else Rules.DRAGON_LAUGH_CHANCE
	if force or _fx.randf() < chance:
		laugh_left = 1.0
		sim.events.append({"t": "dragon_laugh", "x": head.x, "z": head.y})


## Now and then its Pearl flickers with green glyphs (more in its Rage).
func _glitch(sim: RoundSim) -> void:
	var every := Rules.DRAGON_RAGE_GLITCH_EVERY if raging else Rules.DRAGON_GLITCH_EVERY
	if _fx.randf() < Rules.DT / every:
		glitch_left = Rules.DRAGON_GLITCH_TIME
		var p := claw_point() if held else pearl_at()
		sim.events.append({"t": "dragon_pearl_glitch", "x": p.x, "z": p.y})


# --- Circling -----------------------------------------------------------------------

func _circle(sim: RoundSim) -> void:
	orbit += Rules.DRAGON_ORBIT * Rules.DT
	_fly_to(Vector2.from_angle(orbit) * Rules.DRAGON_CIRCLE_R, Rules.DRAGON_FLY_SPEED, Rules.DRAGON_FLY_ALT)
	if held:
		_start_hold()
		return
	var rested := act_time >= act_len - 0.0001
	if act_time >= minf(act_len, Rules.DRAGON_DIVE_DELAY) - 0.0001 and since_move >= move_every() \
			and not _in_play(sim).is_empty():
		_next_move(sim)  # her move is due: the Pearl can wait
		return
	if sunk >= 1 and sunk_time >= Rules.DRAGON_HOLE_DIVE_DELAY - 0.0001:
		_start_dive(sim, false)
		return
	if pearl_resting():
		if armed and pearl_rest >= Rules.DRAGON_DIVE_DELAY - 0.0001:
			_start_dive(sim, false)
			return
		if not armed and pearl_idle >= Rules.DRAGON_SWOOP_AFTER - 0.0001:
			_start_dive(sim, true)
			return
	if rested and not _in_play(sim).is_empty():
		_next_move(sim)


## How long she goes between moves at most, dives or not (shorter in her
## Rage; team_pace() for the team still fighting).
func move_every() -> float:
	return (Rules.DRAGON_RAGE_MOVE_EVERY if raging else Rules.DRAGON_MOVE_EVERY) * team_pace()


## Her next move, drawn by weight (Rules.DRAGON_MOVE_*): a tail sweep, a
## Streak, or a Cloud puff at a cloud someone stands on (now and then an
## empty one); the move she made last weighs DRAGON_REPEAT_MULT as much. Her
## first move is a tail sweep.
func _next_move(sim: RoundSim) -> void:
	moves += 1
	since_move = 0.0
	var sea := sim.hazard as CloudSea
	if moves <= 1:
		_start_tail(sim)
		last_move = Move.TAIL
		return
	var ridden := 0
	if sea != null:
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if f.is_in() and f.pos.y <= Rules.DRAGON_TOUCH_HEIGHT:
				var k := sea.cloud_under(Vector2(f.pos.x, f.pos.z))
				if k >= 1:
					ridden = k
					break
	var w := PackedFloat32Array([Rules.DRAGON_MOVE_TAIL, Rules.DRAGON_MOVE_DASH, 0.0])
	if ridden >= 1:
		w[Move.PUFF] = Rules.DRAGON_MOVE_PUFF
	elif sea != null and sea.drifting_cloud_count() > 0:
		w[Move.PUFF] = Rules.DRAGON_MOVE_PUFF * Rules.DRAGON_PUFF_EMPTY_CHANCE
	if last_move != Move.NONE:
		w[last_move] *= Rules.DRAGON_REPEAT_MULT
	var roll := _rng.randf() * (w[0] + w[1] + w[2])
	var pick := Move.TAIL
	if roll >= w[0] + w[1]:
		pick = Move.PUFF
	elif roll >= w[0]:
		pick = Move.DASH
	last_move = pick
	match pick:
		Move.PUFF:
			_start_puff(sim, ridden if ridden >= 1 else _rng.randi_range(1, sea.drifting_cloud_count()))
		Move.DASH:
			_start_dash(sim)
		_:
			_start_tail(sim)


# --- The dive ----------------------------------------------------------------------

## A dive at the Pearl where it rests (swooping: it takes it anyway, never
## crashing). In its Rage the first dive of a landing is a pass.
func _start_dive(sim: RoundSim, swooping: bool) -> void:
	swoop = swooping
	armed = false
	pearl_idle = 0.0
	dive_pass = raging and not swooping
	dives_left = 1 if dive_pass else 0
	_plan_dive(sim)
	var warn := Rules.DRAGON_RAGE_DIVE_WARN if raging else Rules.DRAGON_DIVE_WARN
	_set_act(Act.DIVE_WINDUP, warn)
	_windup_event(sim)


func _windup_event(sim: RoundSim) -> void:
	sim.events.append({"t": "dragon_dive_windup", "fx": lane_from.x, "fz": lane_from.y, "tx": lane_to.x,
		"tz": lane_to.y, "w": act_len, "crash": dive_crash, "pass": dive_pass, "swoop": swoop})


## Where the dive runs: through the Pearl from DRAGON_DIVE_RUN before it.
## At a Pearl sunk in its hole it runs straight out through the hole past the
## rim (toward a drifting cloud ahead, if one is near) and will crash.
func _plan_dive(sim: RoundSim) -> void:
	var p := pearl_at()
	var dir := (p - head).normalized() if p.distance_to(head) > 0.5 else Vector2.from_angle(orbit + PI)
	var crash := false
	var cloud_at := 0
	var end := p + dir * Rules.DRAGON_GRAB_RUN_OUT
	if sunk >= 1:
		p = hole_at(sunk)
		dir = p.normalized()
		end = p + dir * (Rules.DRAGON_CRASH_OVERSHOOT if not dive_pass else Rules.DRAGON_GRAB_RUN_OUT)
	if sunk >= 1 and not dive_pass:
		crash = true
		var sea := sim.hazard as CloudSea
		if sea != null:
			var best := INF
			for i in range(1, sea.drifting_cloud_count() + 1):
				var to := sea.cloud_center(i) - p
				if to.length() > Rules.DRAGON_BRIDGE_MIN and to.length() <= Rules.DRAGON_BRIDGE_REACH \
						and absf(dir.angle_to(to)) <= Rules.DRAGON_BRIDGE_AIM and to.length() < best:
					best = to.length()
					end = sea.cloud_center(i)
					cloud_at = i
			if best < INF:
				dir = (end - p).normalized()
	lane_dir = dir
	lane_from = p - dir * Rules.DRAGON_DIVE_RUN
	lane_to = end
	lane_half = lane_half_now()
	dive_crash = crash
	dive_cloud = cloud_at


func _dive_windup(sim: RoundSim) -> void:
	_fly_to(lane_from, Rules.DRAGON_RUSH_SPEED, Rules.DRAGON_FLY_ALT * Rules.DRAGON_WINDUP_ALT)
	if struck_now or held:
		# Struck again before it could dive: it waits for it to rest again.
		_set_act(Act.CIRCLE, Rules.DRAGON_RECHECK_REST)
		orbit = head.angle()
		return
	if act_time >= act_len - 0.0001:
		head = lane_from
		heading = lane_dir
		alt = Rules.DRAGON_DIVE_ALT
		struck.clear()
		_set_act(Act.DIVE, lane_from.distance_to(lane_to) / dive_speed())
		sim.events.append({"t": "dragon_dive", "fx": lane_from.x, "fz": lane_from.y, "tx": lane_to.x,
			"tz": lane_to.y, "crash": dive_crash, "pass": dive_pass})


func _dive(sim: RoundSim) -> void:
	var prev := head
	var length := lane_from.distance_to(lane_to)
	var along := minf(length, (head - lane_from).dot(lane_dir) + dive_speed() * Rules.DT)
	head = lane_from + lane_dir * along
	heading = lane_dir
	alt = Rules.DRAGON_DIVE_ALT
	_ram(sim, prev, head, Rules.DRAGON_DIVE_KNOCK, Rules.DRAGON_DIVE_DRAIN, Rules.DRAGON_DIVE_LIFT,
		Rules.DRAGON_DIVE_SIDE, "dive")
	if not held and not dive_pass and not dive_crash and pearl.pos.y < Rules.DRAGON_REACH_Y and pearl.pos.y > -0.5:
		var p := pearl_at()
		var past := (p - lane_from).dot(lane_dir) <= along
		var near := absf(lane_dir.cross(p - lane_from)) <= lane_half + Rules.GONG_BALL_RADIUS
		if past and near:
			held = true
			grip = grip_max()
			hold_time = 0.0
			sim.events.append({"t": "dragon_grab", "x": p.x, "z": p.y, "swoop": swoop})
			_laugh(sim)
	if along < length - 0.0001:
		return
	if dive_crash:
		_crash(sim)
	elif dives_left > 0 and not held:
		dives_left -= 1
		dive_pass = false
		_plan_dive(sim)
		_set_act(Act.DIVE_WINDUP, Rules.DRAGON_RAGE_SECOND_WARN)
		_windup_event(sim)
	else:
		dives_left = 0
		_set_act(Act.LIFT, Rules.DRAGON_LIFT_TIME)


## Its head sweeping from a to b runs into every fighter in the lane (once a
## dive or a dash pass; a Dodge, or anything untouchable, lets it pass).
func _ram(sim: RoundSim, a: Vector2, b: Vector2, knock: float, drain: float, lift: float, side: float,
		what: String) -> void:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _touchable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) >= lane_half + f.stat("radius"):
			continue
		struck[id] = true
		var across := Vector2(-lane_dir.y, lane_dir.x)
		if across.dot(p - b) < 0.0:
			across = -across
		_hit(sim, f, (lane_dir + across * side).normalized(), knock, drain, lift, what)


## It overshoots and crashes: its body lies straight back along the lane as
## floor, its head at the far end; the Pearl pops out of its hole, inward.
func _crash(sim: RoundSim) -> void:
	head = lane_to
	heading = lane_dir
	alt = 0.0
	for i in body.size():
		body[i] = head - lane_dir * Rules.DRAGON_SEG_LEN * float(i + 1)
		body_alt[i] = 0.0
	lying = true
	var sea := sim.hazard as CloudSea
	if sea != null:
		sea.set_bridge(bridge_points(), Rules.DRAGON_BRIDGE_WIDTH)
	if sunk >= 1:
		# She missed it: it pops out of its hole, rolling back inward.
		var p := hole_at(sunk)
		var back := -p.normalized() if p.length() > 0.5 else -lane_dir
		sunk = 0
		pearl.pos = Vector3(p.x, 0.05, p.y)
		pearl.vel = Vector3(back.x, Rules.DRAGON_CRASH_KICK_LIFT, back.y) * Rules.DRAGON_CRASH_PEARL_KICK
		pearl.curve_time = 0.0
		pearl_rest = 0.0
	armed = false
	pearl_idle = 0.0
	_set_act(Act.CRASH, Rules.DRAGON_CRASH_TIME)
	sim.events.append({"t": "dragon_crash", "x": head.x, "z": head.y, "fx": lane_dir.x, "fz": lane_dir.y})


## The lift-off: the bridge is gone (anyone still on it falls) and it climbs.
func _rise(sim: RoundSim) -> void:
	lying = false
	var sea := sim.hazard as CloudSea
	if sea != null:
		sea.clear_bridge()
	_set_act(Act.LIFT, Rules.DRAGON_LIFT_TIME * Rules.DRAGON_RISE_SLOW)
	sim.events.append({"t": "dragon_rise", "x": head.x, "z": head.y})
	_choose_target()
	if sunk >= 1 and sunk != target_hole:
		# Sunk in the old target while she lay there: no longer the one.
		_spit(sim, sunk)


# --- Holding the Pearl -----------------------------------------------------------

func _start_hold() -> void:
	hold_ang = head.angle()
	_set_act(Act.HOLD, Rules.DRAGON_HOLD_REST)


## Hovers at its spot just inside the rim, its body trailing round the rim
## the way it came, the claw over the floor.
func _hover_hold(sim: RoundSim) -> void:
	var goal := Vector2.from_angle(hold_ang) * maxf(1.0, sim.arena_radius - Rules.DRAGON_HOLD_IN)
	_fly_to(goal, Rules.DRAGON_FLY_SPEED, Rules.DRAGON_HOLD_ALT)


func _hold(sim: RoundSim) -> void:
	_hover_hold(sim)
	if not held:
		_after_move()
		return
	hold_time += Rules.DT
	if hold_time >= Rules.DRAGON_HOLD_TIME - 0.0001:
		_show_off(sim)
		return
	var ids := _in_play(sim)
	if act_time >= act_len - 0.0001 and not ids.is_empty():
		bolt_target = _pick(ids)
		_set_act(Act.BOLT_WINDUP, Rules.DRAGON_BOLT_WARN)


## It drops the Pearl itself, to show off, somewhere inside the rim.
func _show_off(sim: RoundSim) -> void:
	held = false
	var to := Vector2.from_angle(hold_ang + _rng.randf_range(-Rules.DRAGON_SHOW_OFF_SPREAD, Rules.DRAGON_SHOW_OFF_SPREAD)) \
		* maxf(1.0, sim.arena_radius - Rules.DRAGON_SHOW_OFF_IN)
	pearl.pos = Vector3(to.x, Rules.DRAGON_SHOW_OFF_DROP, to.y)
	pearl.vel = Vector3.ZERO
	pearl.curve_time = 0.0
	armed = false
	pearl_idle = 0.0
	_set_act(Act.LAUGH, Rules.DRAGON_SHOW_OFF_TIME)
	_laugh(sim, true)


## A strike on the claw shook the Pearl out: it pops loose and bounces in
## over the floor, for the team to golf (it is not theirs to aim yet), and the
## dragon sulks.
func _knock_pearl_out(sim: RoundSim, by: Fighter) -> void:
	held = false
	var c := claw_point().limit_length(maxf(0.5, sim.arena_radius - 1.0))
	var dir := -c.normalized() if c.length() > 0.5 else heading
	pearl.pos = Vector3(c.x, Rules.DRAGON_CLAW_Y, c.y)
	pearl.vel = Vector3(dir.x * Rules.DRAGON_CLAW_KNOCK, Rules.DRAGON_CLAW_KNOCK_LIFT, dir.y * Rules.DRAGON_CLAW_KNOCK)
	pearl.curve_time = 0.0
	armed = false
	pearl_idle = 0.0
	pearl_rest = 0.0
	_set_act(Act.SULK, Rules.DRAGON_SULK_TIME)
	sim.events.append({"t": "dragon_pearl_hit", "by": by.id if by != null else NO_TARGET, "claw": true,
		"x": c.x, "z": c.y})


## The Pearl in the claw, or rolling: GongBall's flight on the arena's floor
## (Hazard.on_floor), falling off any edge (a drifting cloud carries it: the
## arena's own riding, through riders()); the
## dragon catches it once it has fallen DRAGON_PEARL_LOST_Y.
func _step_pearl(sim: RoundSim) -> void:
	if held:
		var c := claw_point()
		pearl.pos = Vector3(c.x, Rules.DRAGON_CLAW_Y, c.y)
		pearl.vel = Vector3.ZERO
		pearl.pinned = false
		pearl.hit_this_tick = false
		struck_now = false
		return
	if sunk >= 1:
		var h := hole_at(sunk)
		pearl.pos = Vector3(h.x, Rules.DRAGON_HOLE_SINK_Y, h.y)
		pearl.vel = Vector3.ZERO
		pearl.pinned = false
		pearl.hit_this_tick = false
		struck_now = false
		sunk_time += Rules.DT
		return
	struck_now = pearl.hit_this_tick
	pearl.hit_this_tick = false
	if struck_now:
		armed = true
		pearl_idle = 0.0
		spat = 0
	if not pearl.pinned:
		var at := pearl_at()
		if armed and pearl.pos.y <= 0.05:
			_hole_pull(at)
		var velocity := pearl.bent(Rules.DT)
		var next := at + velocity * Rules.DT
		if pearl.pos.y >= -0.05 and sim.hazard.on_floor(next, sim.arena_radius):
			pearl.settle(next, velocity, Rules.DRAGON_PEARL_FRICTION, Rules.DT)
		else:
			pearl.vel.y -= Rules.GRAVITY * Rules.DT
			pearl.pos += Vector3(velocity.x, pearl.vel.y, velocity.y) * Rules.DT
			pearl.vel.x = velocity.x
			pearl.vel.z = velocity.y
	pearl.pinned = false
	if armed and _sinks(sim):
		return
	if pearl_resting():
		pearl_rest += Rules.DT
		if not armed:
			pearl_idle += Rules.DT
	else:
		pearl_rest = 0.0
	if pearl.pos.y < Rules.DRAGON_PEARL_LOST_Y:
		# Over the edge: it swoops below and catches it.
		held = true
		armed = false
		grip = grip_max()
		hold_time = 0.0
		sim.events.append({"t": "dragon_grab", "x": pearl.pos.x, "z": pearl.pos.z, "lost": true})
		_laugh(sim)


## Near a Pearl hole's lip a struck Pearl rolling on the floor is drawn in.
func _hole_pull(at: Vector2) -> void:
	for k in range(1, hole_count() + 1):
		if k == spat:
			continue
		var to := hole_at(k) - at
		if to.length() < Rules.DRAGON_HOLE_PULL_R and to.length() > 0.001:
			var dv := to.normalized() * Rules.DRAGON_HOLE_PULL * Rules.DT
			pearl.vel.x += dv.x
			pearl.vel.z += dv.y
			return


## A struck Pearl on the floor, its centre over a Pearl hole and slow enough,
## drops in. Returns whether it sank.
func _sinks(sim: RoundSim) -> bool:
	if pearl.pos.y > 0.05 or Vector2(pearl.vel.x, pearl.vel.z).length() >= Rules.DRAGON_HOLE_CATCH_SPEED:
		return false
	var at := pearl_at()
	for k in range(1, hole_count() + 1):
		if k != spat and hole_at(k).distance_to(at) <= Rules.DRAGON_HOLE_RADIUS:
			if k == target_hole:
				sink(sim, k)
			else:
				_spit(sim, k)
			return true
	return false


## Pearl hole k is not the target hole: it spits the Pearl back out, popping
## up and rolling a little way back inward, still struck (she dives at it
## where it stops). Harmless.
func _spit(sim: RoundSim, k: int) -> void:
	var h := hole_at(k)
	var back := -h.normalized() if h.length() > 0.5 else Vector2.DOWN
	sunk = 0
	spat = k
	armed = true
	pearl_rest = 0.0
	pearl_idle = 0.0
	pearl.pos = Vector3(h.x, 0.05, h.y)
	pearl.vel = Vector3(back.x * Rules.DRAGON_REJECT_SPEED, Rules.DRAGON_REJECT_LIFT * Rules.DRAGON_REJECT_SPEED,
		back.y * Rules.DRAGON_REJECT_SPEED)
	pearl.curve = 0.0
	pearl.curve_time = 0.0
	sim.events.append({"t": "dragon_pearl_rejected", "k": k, "x": h.x, "z": h.y})


## The Pearl drops into Pearl hole k and stays there.
func sink(sim: RoundSim, k: int) -> void:
	sunk = k
	sunk_time = 0.0
	armed = false
	pearl_rest = 0.0
	pearl_idle = 0.0
	var h := hole_at(k)
	pearl.pos = Vector3(h.x, Rules.DRAGON_HOLE_SINK_Y, h.y)
	pearl.vel = Vector3.ZERO
	pearl.curve = 0.0
	pearl.curve_time = 0.0
	sim.events.append({"t": "dragon_pearl_sunk", "k": k, "x": h.x, "z": h.y})


# --- Pearl bolts ------------------------------------------------------------------

func _fire_bolts(sim: RoundSim) -> void:
	var f: Fighter = sim.fighters.get(bolt_target)
	var from := claw_point()
	var n := 3 if raging else 1
	if f != null and f.is_in():
		var aim := Vector2(f.pos.x, f.pos.z) - from
		aim = aim.normalized() if aim.length() > 0.05 else -from.normalized()
		for j in n:
			var a := (float(j) - float(n - 1) * 0.5) * Rules.DRAGON_BOLT_FAN
			_spawn_bolt(from, aim.rotated(a) * Rules.DRAGON_BOLT_SPEED, bolt_target)
		sim.events.append({"t": "dragon_bolt", "n": n, "to": bolt_target, "x": from.x, "z": from.y})
	hold_ang += Rules.DRAGON_HOLD_STEP * (1.0 if _rng.randf() < 0.5 else -1.0)
	_set_act(Act.HOLD, Rules.DRAGON_HOLD_REST)


func _spawn_bolt(at: Vector2, vel: Vector2, who: int) -> void:
	for i in Rules.DRAGON_BOLT_MAX:
		if bolt_kind[i] != Bolt.FREE:
			continue
		bolt_kind[i] = Bolt.FLYING
		bolt_pos[i] = at
		bolt_vel[i] = vel
		bolt_age[i] = 0.0
		bolt_who[i] = who
		bolt_serial[i] = _serial
		_serial += 1
		return


## How many bolts are out (flying or coming back).
func bolt_count() -> int:
	var n := 0
	for i in Rules.DRAGON_BOLT_MAX:
		if bolt_kind[i] != Bolt.FREE:
			n += 1
	return n


func _step_bolts(sim: RoundSim) -> void:
	for i in Rules.DRAGON_BOLT_MAX:
		var kind := bolt_kind[i]
		if kind == Bolt.FREE:
			continue
		bolt_age[i] += Rules.DT
		var at := bolt_pos[i]
		if kind != Bolt.FLYING:
			var d := head - at
			var travel := Rules.DRAGON_BOLT_RETURN_SPEED * Rules.DT
			if d.length() <= Rules.DRAGON_HEAD_RADIUS + travel:
				bolt_kind[i] = Bolt.FREE
				_hurt(sim, bolt_who[i], Rules.DRAGON_BOLT_BAT_DAMAGE if kind == Bolt.BATTED else Rules.DRAGON_BOLT_BACK_DAMAGE,
					kind == Bolt.BATTED)
				if is_defeated():
					return
				continue
			bolt_vel[i] = d.normalized() * Rules.DRAGON_BOLT_RETURN_SPEED
			bolt_pos[i] = at + bolt_vel[i] * Rules.DT
			continue
		var to := at + bolt_vel[i] * Rules.DT
		bolt_pos[i] = to
		if bolt_age[i] > Rules.DRAGON_BOLT_LIFE or to.length() > sim.arena_radius + Rules.DRAGON_BOLT_OUT:
			bolt_kind[i] = Bolt.FREE
			continue
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not _touchable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, at, to)) > Rules.DRAGON_BOLT_RADIUS + f.stat("radius"):
				continue
			if f.is_parrying() or f.is_dancing():
				if f.is_parrying():
					f.parry_succeeded()
				_send_back(sim, i, f, Bolt.RETURNING)
			else:
				bolt_kind[i] = Bolt.FREE
				_hit(sim, f, bolt_vel[i].normalized(), Rules.DRAGON_BOLT_KNOCK, Rules.DRAGON_BOLT_DRAIN,
					Rules.DRAGON_BOLT_LIFT, "bolt")
			break


func _send_back(sim: RoundSim, i: int, f: Fighter, kind: int) -> void:
	bolt_kind[i] = kind
	bolt_who[i] = f.id
	bolt_vel[i] = (head - bolt_pos[i]).normalized() * Rules.DRAGON_BOLT_RETURN_SPEED
	sim.events.append({"t": "dragon_bolt_back", "by": f.id, "bat": kind == Bolt.BATTED, "x": bolt_pos[i].x,
		"z": bolt_pos[i].y})


## A Swing released this tick, charged DRAGON_BAT_CHARGE or more, bats back
## every flying bolt in its arc (a Combo's taps do not).
func _bats(sim: RoundSim) -> void:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.released_swing < Rules.DRAGON_BAT_CHARGE or f.combo_strike > 0 or not f.is_in():
			continue
		var spin := f.released_swing >= Rules.FULL_CHARGE
		var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
		var half := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
		var at := Vector2(f.pos.x, f.pos.z)
		for i in Rules.DRAGON_BOLT_MAX:
			if bolt_kind[i] == Bolt.FLYING and Hazard.in_sweep(at, f.facing, bolt_pos[i], Rules.DRAGON_BOLT_RADIUS,
					reach, half, 0.0):
				_send_back(sim, i, f, Bolt.BATTED)
		for i in Rules.DRAGON_IMP_ORB_MAX:
			if orb_kind[i] == Bolt.FLYING and Hazard.in_sweep(at, f.facing, orb_pos[i], Rules.DRAGON_IMP_ORB_RADIUS,
					reach, half, 0.0):
				_orb_back(sim, i, f)


# --- Tail sweep, fire and Cloud puff -------------------------------------------------------

## It swoops to the rim nearest a fighter; its arc, centred on that fighter,
## shows on the floor.
func _start_tail(sim: RoundSim) -> void:
	var ids := _in_play(sim)
	var f: Fighter = sim.fighters[_pick(ids)]
	var p := Vector2(f.pos.x, f.pos.z)
	var out := p.normalized() if p.length() > 0.5 else Vector2.from_angle(orbit)
	tail_c = out * (sim.arena_radius + Rules.DRAGON_TAIL_OUT)
	var sgn := 1.0 if _rng.randf() < 0.5 else -1.0
	tail_span = Rules.DRAGON_TAIL_SPAN * sgn
	tail_from = (p - tail_c).angle() - tail_span * 0.5
	_set_act(Act.TAIL_WINDUP, Rules.DRAGON_RAGE_TAIL_WARN if raging else Rules.DRAGON_TAIL_WARN)
	sim.events.append({"t": "dragon_tail_windup", "x": tail_c.x, "z": tail_c.y, "a": tail_from, "span": tail_span,
		"w": act_len})


## The tail's angle (rad) at sweep progress k (0..1).
func tail_angle(k: float) -> float:
	return tail_from + tail_span * clampf(k, 0.0, 1.0)


func _tail(sim: RoundSim) -> void:
	var k0 := (act_time - Rules.DT) / Rules.DRAGON_TAIL_TIME
	var k1 := act_time / Rules.DRAGON_TAIL_TIME
	var sgn := signf(tail_span)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _touchable(f):
			continue
		var d := Vector2(f.pos.x, f.pos.z) - tail_c
		var r := f.stat("radius")
		if d.length() > Rules.DRAGON_TAIL_REACH + r or d.length() < 0.01:
			continue
		var slack := asin(clampf(r / d.length(), 0.0, 1.0))
		var into := angle_difference(tail_from, d.angle()) * sgn
		var lo := absf(tail_span) * clampf(k0, 0.0, 1.0) - slack
		var hi := absf(tail_span) * clampf(k1, 0.0, 1.0) + slack
		if into < lo or into > hi:
			continue
		struck[id] = true
		var dir := d.normalized().rotated(sgn * PI * 0.5)
		_hit(sim, f, dir, Rules.DRAGON_TAIL_KNOCK, Rules.DRAGON_TAIL_DRAIN, Rules.DRAGON_TAIL_LIFT, "tail")
	_fly_to(tail_c, Rules.DRAGON_FLY_SPEED, Rules.DRAGON_HOLD_ALT)
	if act_time >= act_len - 0.0001:
		if raging:
			for j in Rules.DRAGON_FIRE_COUNT:
				var a := tail_angle((float(j) + 0.5) / float(Rules.DRAGON_FIRE_COUNT))
				var at := tail_c + Vector2.from_angle(a) * Rules.DRAGON_TAIL_REACH * Rules.DRAGON_FIRE_AT
				fire.append({"x": at.x, "z": at.y, "left": Rules.DRAGON_FIRE_TIME, "struck": {}})
		_start_waves(sim)
		_set_act(Act.CIRCLE, rest_time())
		orbit = head.angle()


func _step_fire(sim: RoundSim) -> void:
	for i in range(fire.size() - 1, -1, -1):
		var g: Dictionary = fire[i]
		g["left"] = float(g["left"]) - Rules.DT
		if float(g["left"]) <= 0.0:
			fire.remove_at(i)
			continue
		var c := Vector2(float(g["x"]), float(g["z"]))
		var burnt: Dictionary = g["struck"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if burnt.has(id) or not _touchable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(c) > Rules.DRAGON_FIRE_RADIUS + f.stat("radius"):
				continue
			burnt[id] = true
			_hit(sim, f, (p - c).normalized() if p.distance_to(c) > 0.05 else heading, Rules.DRAGON_FIRE_KNOCK,
				Rules.DRAGON_FIRE_DRAIN, Rules.DRAGON_FIRE_LIFT, "fire")


func _start_puff(sim: RoundSim, k: int) -> void:
	puff_k = k
	_set_act(Act.PUFF_WINDUP, Rules.DRAGON_PUFF_WARN)
	var c := (sim.hazard as CloudSea).cloud_center(k)
	sim.events.append({"t": "dragon_puff_windup", "i": k, "x": c.x, "z": c.y, "w": act_len})


func _puff_windup(sim: RoundSim) -> void:
	var sea := sim.hazard as CloudSea
	if sea == null:
		_set_act(Act.CIRCLE, rest_time())
		return
	var c := sea.cloud_center(puff_k)
	var out := c.normalized() if c.length() > 0.5 else Vector2.RIGHT
	_fly_to(c - out * (sea.cloud_radius(puff_k) + Rules.DRAGON_PUFF_STANDOFF), Rules.DRAGON_RUSH_SPEED, Rules.DRAGON_HOLD_ALT)
	if head.distance_to(c) > 0.5:
		heading = (c - head).normalized()
	if act_time >= act_len - 0.0001:
		sea.puff_cloud(puff_k, out)
		sim.events.append({"t": "dragon_puff", "i": puff_k, "x": c.x, "z": c.y, "dx": out.x, "dz": out.y})
		puff_k = 0
		orbit = head.angle()
		_set_act(Act.CIRCLE, rest_time())


# --- The Cloud wave -----------------------------------------------------------------

## The sweep's end sends a Cloud wave rolling in from her tail across the
## main floor (and a second, DRAGON_RAGE_WAVE_GAP behind, in her Rage).
func _start_waves(sim: RoundSim) -> void:
	var inward := -tail_c.normalized() if tail_c.length() > 0.5 else -heading
	var n := 2 if raging else 1
	for j in n:
		_spawn_wave(tail_c, inward, Rules.DRAGON_WAVE_START - Rules.DRAGON_RAGE_WAVE_GAP * Rules.DRAGON_WAVE_SPEED * float(j),
			sim.arena_radius * 2.0 + Rules.DRAGON_TAIL_OUT + 1.0)
	sim.events.append({"t": "dragon_wave", "n": n, "x": tail_c.x, "z": tail_c.y, "dx": inward.x, "dz": inward.y,
		"speed": Rules.DRAGON_WAVE_SPEED})


func _spawn_wave(c: Vector2, dir: Vector2, r: float, reach: float) -> void:
	for i in Rules.DRAGON_WAVE_MAX:
		if wave_on[i] != 0:
			continue
		wave_on[i] = 1
		wave_c[i] = c
		wave_dir[i] = dir
		wave_r[i] = r
		wave_end[i] = reach
		wave_struck[i] = {}
		return


## How many Cloud waves are rolling (or about to).
func wave_count() -> int:
	var n := 0
	for i in Rules.DRAGON_WAVE_MAX:
		n += wave_on[i]
	return n


## Whether a fighter at p is where Cloud waves roll: the main floor (not a
## drifting cloud over it).
static func _on_main_floor(sim: RoundSim, p: Vector2) -> bool:
	var sea := sim.hazard as CloudSea
	return p.length() <= sim.arena_radius + 0.5 if sea == null else sea.cloud_under(p) == 0


## Each wave's front rolls on; every fighter on the main floor it passed this
## tick (within its arc) is knocked over, away from her tail, once.
func _step_waves(sim: RoundSim) -> void:
	for i in Rules.DRAGON_WAVE_MAX:
		if wave_on[i] == 0:
			continue
		var r0 := wave_r[i]
		var r1 := r0 + Rules.DRAGON_WAVE_SPEED * Rules.DT
		wave_r[i] = r1
		if r1 > wave_end[i]:
			wave_on[i] = 0
			continue
		if r1 < Rules.DRAGON_WAVE_START:
			continue
		var lo := maxf(r0, Rules.DRAGON_WAVE_START)
		var hit: Dictionary = wave_struck[i]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if hit.has(id) or not _touchable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			var d := p - wave_c[i]
			var rad := f.stat("radius")
			if d.length() + rad < lo - Rules.DRAGON_WAVE_HALF or d.length() - rad > r1 + Rules.DRAGON_WAVE_HALF:
				continue
			if absf(wave_dir[i].angle_to(d)) > Rules.DRAGON_WAVE_HALF_ARC or not _on_main_floor(sim, p):
				continue
			hit[id] = true
			_hit(sim, f, d.normalized() if d.length() > 0.05 else wave_dir[i], Rules.DRAGON_WAVE_KNOCK,
				Rules.DRAGON_WAVE_DRAIN, Rules.DRAGON_WAVE_LIFT, "wave")


# --- The Streak ------------------------------------------------------------------

## She marks a fighter: a ring round it for DRAGON_LOCK_WARN, then the dashes.
func _start_dash(sim: RoundSim) -> void:
	dash_target = _pick(_in_play(sim))
	dashes_left = Rules.DRAGON_RAGE_DASH_PASSES if raging else Rules.DRAGON_DASH_PASSES
	_set_act(Act.DASH_LOCK, Rules.DRAGON_LOCK_WARN)
	var f: Fighter = sim.fighters[dash_target]
	sim.events.append({"t": "dragon_lock", "to": dash_target, "x": f.pos.x, "z": f.pos.z, "w": act_len,
		"n": dashes_left})


func dash_warn() -> float:
	return Rules.DRAGON_RAGE_DASH_WARN if raging else Rules.DRAGON_DASH_WARN


## Her mark, still in play (else the next fighter in play; NO_TARGET: none).
func _dash_mark(sim: RoundSim) -> int:
	var f: Fighter = sim.fighters.get(dash_target)
	if f != null and f.is_in() and not f.is_hidden():
		return dash_target
	var ids := _in_play(sim)
	return NO_TARGET if ids.is_empty() else ids[0]


func _dash_lock(sim: RoundSim) -> void:
	orbit += Rules.DRAGON_ORBIT * Rules.DT
	_fly_to(Vector2.from_angle(orbit) * Rules.DRAGON_CIRCLE_R, Rules.DRAGON_RUSH_SPEED,
		Rules.DRAGON_FLY_ALT * Rules.DRAGON_WINDUP_ALT)
	if act_time >= act_len - 0.0001:
		_next_dash(sim)


## The next pass: its lane, edge to edge through where her mark stands now,
## the first from where she is, each later one turned DRAGON_DASH_TURN_MIN
## to DRAGON_DASH_TURN_MAX from the last (a new angle, never back and forth), shown
## for dash_warn() and following the mark until DRAGON_DASH_SET before the
## run. With nobody left to mark she flies off.
func _next_dash(sim: RoundSim) -> void:
	dash_target = _dash_mark(sim)
	if dash_target == NO_TARGET or dashes_left <= 0:
		dashes_left = 0
		_set_act(Act.LIFT, Rules.DRAGON_LIFT_TIME)
		return
	var f: Fighter = sim.fighters[dash_target]
	var t := Vector2(f.pos.x, f.pos.z)
	var dir := Vector2.ZERO
	if act == Act.DASH:
		# A later pass: a new line through the mark, turned well away from the
		# last (never back along it), from a new point on the rim.
		var sgn := 1.0 if _rng.randf() < 0.5 else -1.0
		dir = lane_dir.rotated(sgn * _rng.randf_range(Rules.DRAGON_DASH_TURN_MIN, Rules.DRAGON_DASH_TURN_MAX))
	else:
		dir = (t - head).normalized() if t.distance_to(head) > 1.5 else -t.normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.from_angle(orbit + PI)
	_lay_dash_lane(sim, t, dir)
	_set_act(Act.DASH_WINDUP, dash_warn())
	sim.events.append({"t": "dragon_dash_windup", "to": dash_target, "fx": lane_from.x, "fz": lane_from.y,
		"tx": lane_to.x, "tz": lane_to.y, "w": act_len, "left": dashes_left})


## The dash's lane along dir through t, from DRAGON_DASH_OUT outside the
## rim to as far past the other side.
func _lay_dash_lane(sim: RoundSim, t: Vector2, dir: Vector2) -> void:
	var r := maxf(sim.arena_radius, t.length()) + Rules.DRAGON_DASH_OUT
	var b := t.dot(dir)
	var root := sqrt(maxf(0.0, b * b - t.length_squared() + r * r))
	lane_dir = dir
	lane_from = t + dir * (-b - root)
	lane_to = t + dir * (-b + root)
	lane_half = Rules.DRAGON_DASH_HALF


## Her lane follows her mark (sliding sideways, the same way across) until
## DRAGON_DASH_SET s before she runs it; then it is set.
func _dash_windup(sim: RoundSim) -> void:
	var f: Fighter = sim.fighters.get(dash_target)
	if act_len - act_time > Rules.DRAGON_DASH_SET and f != null and f.is_in():
		_lay_dash_lane(sim, Vector2(f.pos.x, f.pos.z), lane_dir)
	# round the rim to the new lane's start, in time for the run
	var speed := maxf(Rules.DRAGON_RUSH_SPEED, head.distance_to(lane_from) / maxf(act_len - act_time, Rules.DT))
	_fly_to(lane_from, speed, Rules.DRAGON_FLY_ALT * Rules.DRAGON_WINDUP_ALT)
	if act_time >= act_len - 0.0001:
		head = lane_from
		heading = lane_dir
		alt = Rules.DRAGON_DIVE_ALT
		for i in body.size():
			# her body streams in straight behind her, down the lane
			body[i] = head - lane_dir * Rules.DRAGON_SEG_LEN * float(i + 1)
			body_alt[i] = alt
		struck.clear()
		_set_act(Act.DASH, lane_from.distance_to(lane_to) / Rules.DRAGON_DASH_SPEED)
		sim.events.append({"t": "dragon_dash", "to": dash_target, "fx": lane_from.x, "fz": lane_from.y,
			"tx": lane_to.x, "tz": lane_to.y})


func _dash(sim: RoundSim) -> void:
	var prev := head
	var length := lane_from.distance_to(lane_to)
	var along := minf(length, (head - lane_from).dot(lane_dir) + Rules.DRAGON_DASH_SPEED * Rules.DT)
	head = lane_from + lane_dir * along
	heading = lane_dir
	alt = Rules.DRAGON_DIVE_ALT
	_ram(sim, prev, head, Rules.DRAGON_DASH_KNOCK, Rules.DRAGON_DASH_DRAIN, Rules.DRAGON_DASH_LIFT,
		Rules.DRAGON_DASH_SIDE, "dash")
	# Her whole body streams down the lane behind her head: a Dodge in place
	# is over before her tail has passed, so get out of the lane.
	var a := head
	for i in body.size():
		var b := body[i] + lane_dir * Rules.DRAGON_DASH_SPEED * Rules.DT
		if (b - lane_from).dot(lane_dir) > 0.0:
			_ram(sim, a, b, Rules.DRAGON_DASH_KNOCK, Rules.DRAGON_DASH_DRAIN, Rules.DRAGON_DASH_LIFT,
				Rules.DRAGON_DASH_SIDE, "dash")
		a = b
	if along < length - 0.0001:
		return
	dashes_left -= 1
	_next_dash(sim)


# --- Thunder imps -------------------------------------------------------------------

## Where imp k perches: on its cloud, in from the centre toward the main floor.
func _imp_spot(sea: CloudSea, k: int) -> Vector2:
	var c := sea.cloud_center(k + 1)
	var inward := -c.normalized() if c.length() > 0.5 else Vector2.ZERO
	return c + inward * sea.cloud_radius(k + 1) * Rules.DRAGON_IMP_IN


## Whether she is in the air (not lying as a bridge, Stunned or Defeated):
## only then do the imps throw, and do knocked-off ones come back.
func imps_awake() -> bool:
	return not lying and not is_stunned() and not is_defeated()


func _imp_every() -> float:
	return (Rules.DRAGON_RAGE_IMP_EVERY if raging else Rules.DRAGON_IMP_EVERY) * team_pace() \
		+ _imp_rng.randf_range(0.0, Rules.DRAGON_IMP_JITTER)


func _step_imps(sim: RoundSim) -> void:
	var sea := sim.hazard as CloudSea
	if sea == null:
		return
	var awake := imps_awake()
	for k in imp_state.size():
		imp_at[k] = _imp_spot(sea, k)
		match imp_state[k]:
			Imp.OFF:
				if not awake:
					continue
				imp_time[k] -= Rules.DT
				if imp_time[k] <= 0.0:
					imp_state[k] = Imp.PERCHED
					imp_time[k] = Rules.DRAGON_IMP_GRACE
					sim.events.append({"t": "dragon_imp_return", "i": k, "x": imp_at[k].x, "z": imp_at[k].y})
			Imp.PERCHED:
				if not awake:
					continue
				imp_time[k] -= Rules.DT
				if imp_time[k] > 0.0:
					continue
				var ids: Array[int] = []
				for id: int in sim.fighters:
					var f: Fighter = sim.fighters[id]
					if f.is_in() and not f.is_hidden() \
							and imp_at[k].distance_to(Vector2(f.pos.x, f.pos.z)) <= Rules.DRAGON_IMP_RANGE:
						ids.append(id)
				if ids.is_empty():
					imp_time[k] = 0.5
					continue
				imp_target[k] = ids[_imp_rng.randi_range(0, ids.size() - 1)]
				imp_state[k] = Imp.WINDUP
				imp_time[k] = Rules.DRAGON_RAGE_IMP_WARN if raging else Rules.DRAGON_IMP_WARN
				sim.events.append({"t": "dragon_imp_windup", "i": k, "to": imp_target[k], "x": imp_at[k].x,
					"z": imp_at[k].y, "w": imp_time[k]})
			Imp.WINDUP:
				if not awake:
					# She crashed: it holds its throw until she is up again.
					imp_state[k] = Imp.PERCHED
					imp_time[k] = Rules.DRAGON_IMP_GRACE
					continue
				imp_time[k] -= Rules.DT
				if imp_time[k] > 0.0:
					continue
				imp_state[k] = Imp.PERCHED
				imp_time[k] = _imp_every()
				var f: Fighter = sim.fighters.get(imp_target[k])
				if f == null or not f.is_in():
					continue
				var aim := Vector2(f.pos.x, f.pos.z) - imp_at[k]
				aim = aim.normalized() if aim.length() > 0.05 else -imp_at[k].normalized()
				_spawn_orb(imp_at[k], aim * Rules.DRAGON_IMP_ORB_SPEED, k)
				sim.events.append({"t": "dragon_imp_orb", "i": k, "to": imp_target[k], "x": imp_at[k].x,
					"z": imp_at[k].y, "dx": aim.x, "dz": aim.y})


## A strike, or its own orb sent back, knocks imp k off its cloud: silent
## until she has flown DRAGON_IMP_RETURN s.
func _knock_imp(sim: RoundSim, k: int, by: int) -> void:
	if k < 0 or k >= imp_state.size() or imp_state[k] == Imp.OFF:
		return
	imp_state[k] = Imp.OFF
	imp_time[k] = Rules.DRAGON_IMP_RETURN
	sim.events.append({"t": "dragon_imp_knocked", "i": k, "by": by, "x": imp_at[k].x, "z": imp_at[k].y})


## How many imps are on their clouds (not knocked off).
func imps_up() -> int:
	var n := 0
	for k in imp_state.size():
		if imp_state[k] != Imp.OFF:
			n += 1
	return n


func _spawn_orb(at: Vector2, vel: Vector2, k: int) -> void:
	for i in Rules.DRAGON_IMP_ORB_MAX:
		if orb_kind[i] != Bolt.FREE:
			continue
		orb_kind[i] = Bolt.FLYING
		orb_pos[i] = at
		orb_vel[i] = vel
		orb_age[i] = 0.0
		orb_imp[i] = k
		orb_who[i] = NO_TARGET
		orb_serial[i] = _serial
		_serial += 1
		return


## How many imp orbs are out.
func orb_count() -> int:
	var n := 0
	for i in Rules.DRAGON_IMP_ORB_MAX:
		if orb_kind[i] != Bolt.FREE:
			n += 1
	return n


## A Parry or a charged Swing sends an orb back at the imp that threw it.
func _orb_back(sim: RoundSim, i: int, f: Fighter) -> void:
	orb_kind[i] = Bolt.RETURNING
	orb_who[i] = f.id
	sim.events.append({"t": "dragon_imp_orb_back", "by": f.id, "i": orb_imp[i], "x": orb_pos[i].x, "z": orb_pos[i].y})


func _step_orbs(sim: RoundSim) -> void:
	for i in Rules.DRAGON_IMP_ORB_MAX:
		var kind := orb_kind[i]
		if kind == Bolt.FREE:
			continue
		orb_age[i] += Rules.DT
		var at := orb_pos[i]
		if kind == Bolt.RETURNING:
			var d := imp_at[orb_imp[i]] - at
			var travel := Rules.DRAGON_IMP_ORB_RETURN_SPEED * Rules.DT
			if d.length() <= Rules.DRAGON_IMP_RADIUS + travel or orb_age[i] > Rules.DRAGON_IMP_ORB_LIFE * 2.0:
				orb_kind[i] = Bolt.FREE
				_knock_imp(sim, orb_imp[i], orb_who[i])
				continue
			orb_vel[i] = d.normalized() * Rules.DRAGON_IMP_ORB_RETURN_SPEED
			orb_pos[i] = at + orb_vel[i] * Rules.DT
			continue
		var to := at + orb_vel[i] * Rules.DT
		orb_pos[i] = to
		if orb_age[i] > Rules.DRAGON_IMP_ORB_LIFE:
			orb_kind[i] = Bolt.FREE
			continue
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not _touchable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, at, to)) > Rules.DRAGON_IMP_ORB_RADIUS + f.stat("radius"):
				continue
			if f.is_parrying() or f.is_dancing():
				if f.is_parrying():
					f.parry_succeeded()
				_orb_back(sim, i, f)
			else:
				orb_kind[i] = Bolt.FREE
				_hit(sim, f, orb_vel[i].normalized(), Rules.DRAGON_IMP_ORB_KNOCK, Rules.DRAGON_IMP_ORB_DRAIN,
					Rules.DRAGON_IMP_ORB_LIFT, "imp_orb")
			break


# --- Snapshot -------------------------------------------------------------------

## Boss.to_snapshot() (its head at 1, 2) plus [9 head height, 10 act length,
## 11 arena radius, 12 holding the Pearl, 13 Pearl x, 14 y, 15 z, 16 grip
## left (share), 17 raging, 18 body (flat x, z, height per segment, head
## first), 19 lane [from x, z, to x, z, half-width, crash, pass, swoop], 20
## whiskers' health (shares, left, right), 21 tail [pivot x, z, from angle,
## span, reach], 22 fire (flat x, z, seconds left), 23 bolts (flat serial,
## kind, x, z, vx, vz), 24 the bolts' target, 25 glitch s left, 26 laugh s
## left, 27 the puffed cloud (0: none), 28 lying, 29 the Pearl armed, 30
## Thunder imps (flat state, x, z, seconds left, per imp), 31 imp orbs (flat
## serial, kind, x, z, vx, vz), 32 Cloud waves (flat tail x, z, in x, z,
## front's distance, how far it rolls, per wave on), 33 the Streak's
## mark (NO_TARGET: none), 34 dash passes left, 35 the Pearl hole the Pearl
## lies sunk in (0: none), 36 the target hole (1..N, as hole_point's k)].
func to_snapshot() -> Array:
	var bf := PackedFloat32Array()
	for i in body.size():
		bf.append_array(PackedFloat32Array([body[i].x, body[i].y, body_alt[i]]))
	var ff := PackedFloat32Array()
	for g: Dictionary in fire:
		ff.append_array(PackedFloat32Array([g["x"], g["z"], g["left"]]))
	var sf := PackedFloat32Array()
	for i in Rules.DRAGON_BOLT_MAX:
		if bolt_kind[i] != Bolt.FREE:
			sf.append_array(PackedFloat32Array([bolt_serial[i], bolt_kind[i], bolt_pos[i].x, bolt_pos[i].y,
				bolt_vel[i].x, bolt_vel[i].y]))
	var imf := PackedFloat32Array()
	for k in imp_state.size():
		imf.append_array(PackedFloat32Array([imp_state[k], imp_at[k].x, imp_at[k].y, imp_time[k]]))
	var of := PackedFloat32Array()
	for i in Rules.DRAGON_IMP_ORB_MAX:
		if orb_kind[i] != Bolt.FREE:
			of.append_array(PackedFloat32Array([orb_serial[i], orb_kind[i], orb_pos[i].x, orb_pos[i].y,
				orb_vel[i].x, orb_vel[i].y]))
	var wf := PackedFloat32Array()
	for i in Rules.DRAGON_WAVE_MAX:
		if wave_on[i] != 0:
			wf.append_array(PackedFloat32Array([wave_c[i].x, wave_c[i].y, wave_dir[i].x, wave_dir[i].y, wave_r[i],
				wave_end[i]]))
	var mark := dash_target if act == Act.DASH_LOCK or act == Act.DASH_WINDUP or act == Act.DASH else NO_TARGET
	return [kind, head.x, head.y, heading.x, heading.y, act, act_time, health, max_health,
		alt, act_len, rim, held, pearl.pos.x, pearl.pos.y, pearl.pos.z, grip / maxf(grip_max(), 0.001), raging,
		bf, PackedFloat32Array([lane_from.x, lane_from.y, lane_to.x, lane_to.y, lane_half, float(dive_crash),
			float(dive_pass), float(swoop)]),
		PackedFloat32Array([whisker_health[0] / Rules.DRAGON_WHISKER_HEALTH, whisker_health[1] / Rules.DRAGON_WHISKER_HEALTH]),
		PackedFloat32Array([tail_c.x, tail_c.y, tail_from, tail_span, Rules.DRAGON_TAIL_REACH]),
		ff, sf, bolt_target, glitch_left, laugh_left, puff_k, lying, armed, imf, of, wf, mark, dashes_left, sunk, target_hole]
