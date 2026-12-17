class_name BotBrain
extends RefCounted
## A bot's decisions: walk at the nearest opponent, swing when in reach, stay
## off the edge (and use its Recovery when knocked toward it), now and then dodge, parry, use the Signature or wind up a
## full charge and Flash Cut through an opponent, and dash through an arena
## prop lined up with an opponent to awaken it (Hazard.wake_spots,
## PropAwakening). Shared so a
## --bot client and the server's own bots (Room.add_bot) play the same way.
## It only fills an InputFrame; the fighter still moves through Fighter.step(),
## so nothing here touches prediction. It has its own RNG and is never run
## inside Fighter.step().

const EDGE_MARGIN := 1.5       ## steers back toward the middle this close to the edge
const SWING_CHANCE := 0.15     ## per tick, when an opponent is in reach
const DODGE_CHANCE := 0.01     ## per tick
const SIG_RANGE := 4.0         ## uses the Signature only with an opponent this close
const SIG_CHANCE := 0.02       ## per tick
const PARRY_CHANCE := 0.06     ## per tick, against a nearby charging opponent
const AVOID_WEIGHT := 2.0      ## how hard Hazard.bot_avoid() steers, per metre of it
const WAKE_CHANCE := 0.05      ## per tick, with a prop to awaken lined up with an opponent
const WAKE_RANGE := 3.2        ## dashes at a prop at most this far away (a dodge rolls 3.5 m)
const WAKE_LINE_DEG := 30.0    ## the opponent must be within this angle beyond the prop
const WAKE_TARGET_RANGE := 9.0 ## and at most this far away
const CUT_SETUP_CHANCE := 0.012  ## per tick, with an opponent in Flash Cut range: start a full charge for one
const CUT_CHANCE := 0.12       ## per tick, fully charged with an opponent in range: Flash Cut
const CUT_EDGE_MARGIN := 1.0   ## never Flash Cuts toward a spot this close to the edge
const LIGHT_SIG_FAR := 7.0     ## Jade Rabbit burrows over to an opponent at most this far away
const LIGHT_SIG_KEEN := 1.5    ## the Light Signatures' chance per tick, in SIG_CHANCEs, when in their range
const BOUNCE_EDGE := 3.0       ## Bounce Bounce Pounce: no bouncing from this close to the edge, and steers in mid-chain
const BOUNCE_MIN := 1.2        ## nor at an opponent closer than this (it would hop past them)
const DANCE_CHANCE := 0.08     ## per tick, Lotus Dance against a nearby charging opponent
const FLURRY_RANGE := 2.6      ## Pouch Punch only with an opponent this close
const RECOVER_CHANCE := 0.5    ## per tick, knocked toward a Ring-out with its Recovery ready (a beat of reaction)
const RECOVER_MARGIN := 0.5    ## counts a Knockback that would stop this close to the edge as headed off
const COMBO_CHANCE := 0.06     ## per tick, with an opponent within its Combo's first reach: tap out a Combo
const COMBO_TAP_EVERY := 4     ## ticks between its Combo taps (held 2 of them)
const COMBO_TAPS_TIME := 1.6   ## seconds it keeps tapping at most
const GONG_SCRAP_RANGE := 3.0  ## Gongball: a bot not going for the ball scraps with an opponent this close
const GONG_GUARD_SHARE := 0.35 ## else guards this share of the way from its own gong to the ball
const GONG_SIDELINE_MARGIN := 1.2  ## and keeps this far inside the sidelines
const GONG_SHOT_ANGLE := 1.75  ## swings at the ball in reach if the gong is within this angle (rad) of it
const GONG_EDGE_BALL := 1.6    ## a ball this close to a rail or wall
const GONG_EDGE_ANGLE := 2.7   ## is hit (along the rail) if the gong is within this angle of it
const AI_SPREAD_DEG := 100.0   ## Giant AI: bots wait spread over this arc in front of it
const AI_SWEEP_HEED := 2.2     ## Giant AI: heeds a sweep this many seconds before it arrives
const AI_SWEEP_DODGE := 0.2    ## and Dodges through one this close (seconds) it cannot walk clear of
const AI_PARRY_AT := 0.12      ## Parries a shot this many seconds before it lands
const AI_SHOT_DODGE := 0.18    ## Dodges a shot this many seconds before it lands
const AI_SHOT_SHOOT := 0.02    ## per tick, standing still: a projectile at it from range
const AI_COVER_BACK := 2.4     ## the bot covering a plug stands this far toward the wall from it
const AI_COVER_SIDE := 1.2     ## and this far aside
const AI_STRIKE_KEEN := 2.0    ## in SWING_CHANCEs, at an ad's [X] or a Part in reach

## What the bot does (Rules.DUMMY_MODES): "fights" is a normal bot; a training
## Room's dummy may instead stand "still", or stand its ground and turn to
## whoever is nearest, giving a slow, readable Swing whenever one is in reach
## ("swings"), to practise Parries and Dodges against.
var mode: String = "fights"

## How keen the bot is on Flash Cuts (0 never; 1 normal), so a difficulty
## setting can scale them.
var cut_keen: float = 1.0

var _hold: float = 0.0  ## seconds left to keep charging the current swing
var _rest: float = 0.0  ## a "swings" dummy: seconds until it may swing again
var _combo_left: float = 0.0  ## seconds left of tapping out a Combo (glossary: Combo)
var _combo_tick: int = 0
var _gong_release := 0.72
var _gong_lane := 0.0
var _rng := RandomNumberGenerator.new()
## Golf-Fu: whether this bot held Swing last tick, so each shot is a fresh press.
var _golf_swing_held := false
## Against the Giant AI: what it plans for each shot coming at it (shot serial
## -> true to Parry it, false to get out of the way), decided once a shot.
var _shot_plans: Dictionary = {}
## Against the Giant Octopus: the swing (its number) this bot last planned
## for, whether it goes for the Club clash, and its timing error (s).
var _octo_swing: int = -1
var _octo_clash: bool = false
var _octo_err: float = 0.0
## The barrel (its serial) and tee shot (the octopus's move number) this bot
## last planned for, and whether it golfs it
## back; whether it pressed Swing last tick (each tap a fresh press).
var _octo_barrel: int = -1
var _octo_tee: int = -1
var _octo_golf: bool = false
var _octo_tapped: bool = false
## Against the Marionette Nian: the charge this bot holds its Swing to as it
## golfs a firecracker (0: not golfing).
var _nian_golf_charge: float = 0.0
## How far off a bot's Club clash timing is (a spread in s; skill: lower is
## better). Rules.OCTOPUS_BOT_CLASH_ERROR by default.
var clash_error: float = Rules.OCTOPUS_BOT_CLASH_ERROR


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


## Fills f for `me`. targets: [{"pos": Vector3, "state": int}, ...], the
## opponents to chase (teammates already left out). hazard, if given, steers
## it clear of the arena's nasty spots (Hazard.bot_avoid).
func think(me: Fighter, targets: Array, arena_radius: float, f: InputFrame, hazard: Hazard = null) -> void:
	if me == null or not me.is_in():
		return
	if me.state == Fighter.State.LEDGE:
		f.dodge = not me.prev_dodge  # Release, then press to climb.
		return
	if mode == "cuts":
		_dummy_flash_cut(me, targets, arena_radius, f)
		return
	if mode == "still":
		return
	if mode == "swings" or mode == "strong":
		_dummy_swings(me, targets, f)
		return
	# A launched duck opens her umbrella back toward the middle, but only when
	# the launch would carry her off: spent on every little knock, it would be
	# on cooldown when a real one comes.
	if me.state == Fighter.State.KNOCKBACK and me.sig_kind() == "flap" and me.can_signature() \
			and _headed_off(me, arena_radius):
		f.move = Vector2(-me.pos.x, -me.pos.z).normalized()
		f.signature = true
		return
	# Knocked toward a Ring-out: its Recovery, back toward the middle.
	# (Nothing else works mid-Knockback, and a stray Dodge would spend it.)
	if me.state == Fighter.State.KNOCKBACK:
		_combo_left = 0.0  # struck: the Combo is over
		if me.can_recover() and _headed_off(me, arena_radius) and _rng.randf() < RECOVER_CHANCE:
			f.move = Vector2(-me.pos.x, -me.pos.z).normalized()
			f.dodge = true
		return
	if me.is_hidden():
		_while_hidden(me, targets, arena_radius, f)
		return
	var best := INF
	var target := Vector3.ZERO
	var target_state: int = Fighter.State.NORMAL
	for t: Dictionary in targets:
		var st := int(t["state"])
		if st == Fighter.State.FALLING or st == Fighter.State.OUT:
			continue
		var p: Vector3 = t["pos"]
		var d := p.distance_to(me.pos)
		if d < best:
			best = d
			target = p
			target_state = st
	if best == INF:
		return
	var to := Vector2(target.x - me.pos.x, target.z - me.pos.z)
	f.aim = to.normalized()
	var reach := me.stat("reach")
	if to.length() > reach * 0.8:
		f.move = to.normalized()
	var from_center := Vector2(me.pos.x, me.pos.z)
	if from_center.length() > arena_radius - EDGE_MARGIN:
		f.move = (f.move - from_center.normalized() * EDGE_MARGIN).normalized()
	if hazard != null:
		var away := hazard.bot_avoid(me.pos)
		if away.length_squared() > 0.0001:
			f.move = (f.move + away * AVOID_WEIGHT).normalized()
	var cut_range := Rules.FLASH_CUT_DISTANCE - 0.5
	var combo_reach := float(Rules.combo_hit(me.animal, 1).get("range", 0.0))
	if _combo_left > 0.0:
		# Tapping out a Combo: quick presses until the finisher is under way.
		_combo_left -= Rules.DT
		_combo_tick += 1
		f.swing = _combo_tick % COMBO_TAP_EVERY < 2
		if me.state == Fighter.State.COMBO and me.combo_hit >= Rules.combo_hits(me.animal):
			_combo_left = 0.0
			f.swing = false
		if f.move.length_squared() > 0.0 and to.length() < combo_reach:
			f.move = Vector2.ZERO
	elif _hold > 0.0:
		_hold -= Rules.DT
		f.swing = _hold > 0.0
	elif me.state == Fighter.State.NORMAL and combo_reach > 0.0 and to.length() < combo_reach + 0.3 \
			and _rng.randf() < COMBO_CHANCE:
		_combo_left = COMBO_TAPS_TIME
		_combo_tick = 0
		f.swing = true
	elif to.length() < reach + 0.5 and _rng.randf() < SWING_CHANCE:
		# A held swing (longer than a tap, which would be a Combo's first hit).
		_hold = _rng.randf_range(Rules.COMBO_TAP_TIME + 0.1, 1.0)
		f.swing = true
	elif to.length() < cut_range and me.dodge_cooldown <= 0.0 and _rng.randf() < CUT_SETUP_CHANCE * cut_keen:
		# Wind up a full charge to Flash Cut through them.
		_hold = me.stat("charge_time") + 0.8
		f.swing = true
	f.dodge = _rng.randf() < DODGE_CHANCE
	# Now and then, dash through a prop that lies between it and the opponent,
	# to wake it (a dodge, or a dash Signature if it has one ready).
	if hazard != null and me.state == Fighter.State.NORMAL and _hold <= 0.0:
		var spot := _wake_spot(me, target, hazard)
		if spot.x < INF and _rng.randf() < WAKE_CHANCE:
			var dir := (spot - Vector2(me.pos.x, me.pos.z)).normalized()
			f.aim = dir
			f.move = dir
			f.swing = false
			if me.sig_kind() == "dash" and me.can_signature() and _rng.randf() < 0.5:
				f.signature = true
			elif me.dodge_cooldown <= 0.0:
				f.dodge = true
	# Fully charged with an opponent in range: now and then, Flash Cut through
	# them, unless that would carry it off the edge.
	if me.state == Fighter.State.CHARGING and me.charge >= Rules.FULL_CHARGE and to.length() < cut_range:
		var end := Vector2(me.pos.x, me.pos.z) + f.aim * Rules.FLASH_CUT_DISTANCE
		var safe := end.length() < arena_radius - CUT_EDGE_MARGIN
		f.dodge = safe and _rng.randf() < CUT_CHANCE * cut_keen
		if f.dodge:
			f.swing = true  # still holding the charge as Dodge goes in
			_hold = 0.0
	# Now and then, use the signature when an opponent is close.
	if me.can_signature() and to.length() < me.sig_value("bot_range", SIG_RANGE) and _sig_sensible(me, to, arena_radius) \
			and _rng.randf() < SIG_CHANCE:
		f.signature = true
		f.swing = false
	_light_signature(me, to, arena_radius, f)
	# Guess the release of a nearby charging opponent's swing now and then.
	if target_state == Fighter.State.CHARGING and to.length() < reach + 1.5 and _rng.randf() < PARRY_CHANCE:
		f.parry = true
		f.swing = false
	_medium_signature(me, to, target_state, arena_radius, f)
	if _combo_left > 0.0:
		# Mid-Combo it commits: a Dodge, Parry or Signature would end it.
		f.dodge = false
		f.parry = false
		f.signature = false
		f.swing = _combo_tick % COMBO_TAP_EVERY < 2


## Training partner: repeatedly approaches and attempts Flash Cuts at the player.
func _dummy_flash_cut(me: Fighter, targets: Array, arena_radius: float, f: InputFrame) -> void:
	if me.state == Fighter.State.KNOCKBACK:
		if me.can_recover() and _headed_off(me, arena_radius):
			f.dodge = true
		return
	var nearest := INF
	var direction := Vector2.ZERO
	for target: Dictionary in targets:
		if int(target["state"]) in [Fighter.State.FALLING, Fighter.State.OUT]:
			continue
		var p: Vector3 = target["pos"]
		var d := Vector2(p.x - me.pos.x, p.z - me.pos.z)
		if d.length() < nearest:
			nearest = d.length()
			direction = d.normalized()
	if nearest == INF:
		return
	f.aim = direction
	if me.state == Fighter.State.CHARGING:
		f.swing = true
		f.dodge = me.charge >= Rules.FULL_CHARGE and me.dodge_cooldown <= 0.0
		if nearest > 4.0:
			f.move = direction
	elif me.state == Fighter.State.NORMAL:
		if nearest > 4.0:
			f.move = direction
		if me.dodge_cooldown <= 0.0 and nearest <= 7.0:
			f.swing = true


## A "swings" dummy: it never walks, dodges or parries; it turns to the
## nearest opponent and, rested, winds up a slow Swing at one in its reach.
func _dummy_swings(me: Fighter, targets: Array, f: InputFrame) -> void:
	_rest = maxf(0.0, _rest - Rules.DT)
	if _hold > 0.0:
		_hold -= Rules.DT
		f.swing = _hold > 0.0
		if not f.swing:
			_rest = Rules.DUMMY_SWING_EVERY
	var best := INF
	var to := Vector2.ZERO
	for t: Dictionary in targets:
		var st := int(t["state"])
		if st == Fighter.State.FALLING or st == Fighter.State.OUT:
			continue
		var p: Vector3 = t["pos"]
		var d := Vector2(p.x - me.pos.x, p.z - me.pos.z)
		if d.length() < best:
			best = d.length()
			to = d
	if best == INF:
		return
	if to.length() > 0.01:
		f.aim = to.normalized()
	if _hold <= 0.0 and _rest <= 0.0 and me.state == Fighter.State.NORMAL and best < me.stat("reach"):
		_hold = me.stat("charge_time") + Rules.DT * 2.0 if mode == "strong" else Rules.DUMMY_SWING_CHARGE
		f.swing = true


## Whether the Signature makes sense now, toward an opponent at `to`: the
## Bear casts only with the opponent near its line's aim; the Rhino charges
## only where the charge will not carry it off the edge.
func _sig_sensible(me: Fighter, to: Vector2, arena_radius: float) -> bool:
	var s := me.signature()
	if s.has("line_range"):
		return to.length() < float(s["line_range"]) and to.length() > me.stat("reach") * 0.6
	if s.has("stomp_time"):
		var end := Vector2(me.pos.x, me.pos.z) + to.normalized() * float(s["speed"]) * float(s["time"])
		return end.length() < arena_radius - EDGE_MARGIN
	return true


## Where a Knockback would carry me, roughly: it lands (or is already past the
## rim) off the Arena, or slides to a stop within RECOVER_MARGIN of the edge.
func _headed_off(me: Fighter, arena_radius: float) -> bool:
	var at := Vector2(me.pos.x, me.pos.z)
	if at.length() > arena_radius:
		return true
	var g := Rules.GRAVITY
	var air := (me.vel.y + sqrt(maxf(0.0, me.vel.y * me.vel.y + 2.0 * g * maxf(me.pos.y, 0.0)))) / g
	var flat := Vector2(me.vel.x, me.vel.z)
	var land := at + flat * air
	if land.length() > arena_radius:
		return true
	var slide := flat.length_squared() / (2.0 * Rules.GROUND_FRICTION * me.mod("knockback_friction"))
	var stop := land + flat.normalized() * slide if flat.length_squared() > 0.0001 else land
	return stop.length() > arena_radius - RECOVER_MARGIN


## A prop spot (Hazard.wake_spots) within dash range of me with the opponent
## at `target` lined up beyond it, or (INF, INF) if there is none.
func _wake_spot(me: Fighter, target: Vector3, hazard: Hazard) -> Vector2:
	var at := Vector2(me.pos.x, me.pos.z)
	var to := Vector2(target.x, target.z) - at
	if to.length() > WAKE_TARGET_RANGE or to.length() < 0.5:
		return Vector2(INF, INF)
	for spot in hazard.wake_spots():
		var d := spot - at
		if d.length() < 0.4 or d.length() > WAKE_RANGE or d.length() >= to.length():
			continue
		if absf(rad_to_deg(d.angle_to(to))) <= WAKE_LINE_DEG:
			return spot
	return Vector2(INF, INF)


## Server side: the next input for fighter `id` of a running round.
func think_in_sim(sim: RoundSim, id: int) -> InputFrame:
	var f := InputFrame.new()
	var me: Fighter = sim.fighters.get(id)
	if me == null:
		return f
	if mode == "parries":
		f.dummy_parry = true
		return f
	if sim.hazard is GolfFu:
		_golf_fu(me, sim.hazard as GolfFu, f)
		return f
	if sim.hazard is GongGolf:
		_gong_golf(sim, me, sim.hazard as GongGolf, int(sim.teams.get(id, 0)), f)
		return f
	if sim.boss != null:
		_boss_rush(me, sim, f)
		return f
	var targets: Array = []
	for oid in sim.fighters:
		var o: Fighter = sim.fighters[oid]
		if o == me or sim.is_ally(me, o):
			continue
		if o.is_hidden():
			# Fooled like a player: a vanished Monkey is where its decoy stands
			# (ADR 0008), and lost track of once the decoy pops.
			var c: Dictionary = sim.clones.get(oid, {})
			if not c.is_empty() and bool(c["up"]):
				targets.append({"pos": c["pos"], "state": Fighter.State.NORMAL})
			continue
		targets.append({"pos": o.pos, "state": o.state})
	think(me, targets, sim.arena_radius, f, sim.hazard)
	return f


# --- Boss Rush --------------------------------------------------------------------

## Against the Boss: fight it like an opponent while it is Stunned (that is
## when strikes count); otherwise stay out of its charge lane (dodging aside
## if it is already coming), and when it is lining up on this bot, stand on the
## far side of a stump from it so the charge ends in a Crash. Teammates who are
## not its target wait beside the stump it will hit.
func _boss_rush(me: Fighter, sim: RoundSim, f: InputFrame) -> void:
	var b := sim.boss
	var targets: Array = []
	if b.is_in():
		targets.append({"pos": b.pos, "state": Fighter.State.NORMAL})
	var ai := b as AiBoss
	if ai != null:
		_ai_fight(me, sim, ai, f)
		return
	var octo := b as OctopusBoss
	if octo != null:
		_octopus_fight(me, sim, octo, f)
		return
	var dragon := b as DragonBoss
	if dragon != null:
		_dragon_fight(me, sim, dragon, f)
		return
	var nian := b as NianBoss
	if nian != null:
		_nian_fight(me, sim, nian, f)
		return
	var boar := b as BoarBoss
	if boar == null or not b.is_in() or b.is_stunned() \
			or (me.state != Fighter.State.NORMAL and me.state != Fighter.State.CHARGING):
		# Its opening (or knocked about, hanging on, mid-move): the usual fight.
		think(me, targets, sim.arena_radius, f, sim.hazard)
		return
	var p := Vector2(me.pos.x, me.pos.z)
	var bp := Vector2(b.pos.x, b.pos.z)
	f.aim = (bp - p).normalized()
	var r := me.stat("radius")
	var spot := p
	var aside := _out_of_lane(p, r, boar, sim.arena_radius)
	# A Quake ring about to reach it: roll in through it, toward the boar,
	# or (standing in a charge lane) out of the lane, the ring passing meanwhile.
	var ring := _ring_coming(p, boar)
	if ring != Vector2.ZERO and me.dodge_cooldown <= 0.0:
		f.move = aside if aside != Vector2.ZERO else (ring - p).normalized()
		f.dodge = true
		return
	var lining_up := boar.act == BoarBoss.Act.WINDUP and boar.target == me.id \
		and boar.act_time < boar.windup - Rules.BOAR_LOCK_TIME
	if lining_up:
		# It is turning to this bot: get a stump between them while it can.
		spot = _bait_spot(p, r, bp, sim)
	elif aside != Vector2.ZERO:
		spot = p + aside * 3.0
		# Already coming and close: roll aside.
		if boar.act == BoarBoss.Act.CHARGE and me.dodge_cooldown <= 0.0:
			var gap := (p - bp).dot(boar.facing) - Rules.BOAR_HALF_LENGTH - r
			if gap < boar.speed * 0.3 + 0.5:
				f.move = aside
				f.dodge = true
				return
	elif boar.has_lane() and boar.lane_stump >= 0:
		# Ready beside where it will crash, clear of the lane.
		var side := Vector2(-boar.facing.y, boar.facing.x)
		if side.dot(p - boar.lane_end) < 0.0:
			side = -side
		spot = boar.lane_end + side * (Rules.BOAR_HALF_WIDTH + r + Rules.BOAR_BOT_LANE_CLEAR + 0.4)
	elif not boar.has_lane():
		spot = _bait_spot(p, r, bp, sim)
	# Out from under a mud glob coming down, and out of the mud.
	var away := _mud_away(p, r, boar)
	if away != Vector2.ZERO and not lining_up and aside == Vector2.ZERO:
		spot = p + away * 2.0
	var to := spot - p
	if to.length() > 0.3:
		f.move = to.normalized()
	if p.length() > sim.arena_radius - EDGE_MARGIN * 2.0:
		f.move = (f.move - p.normalized()).normalized()


## Against the Giant Octopus (OctopusBoss): when a practice swing starts, a
## bot near the swinging tentacle sometimes goes for the Club clash (charging
## and releasing as the club lands, off by its own timing error); otherwise it
## gets out of the arc, rolling aside if still in it at the last moment. In a
## heave the team stands spread on the high side. Stunned, it hits the head;
## otherwise it strikes a bare tentacle (to sever it), else chips at the
## nearest armed one, and steps out of the ink.
func _octopus_fight(me: Fighter, sim: RoundSim, o: OctopusBoss, f: InputFrame) -> void:
	if o.is_defeated():
		return
	var p := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	var free := me.state == Fighter.State.NORMAL or me.state == Fighter.State.CHARGING
	var coming := not o.swings.is_empty() \
		and (o.act == OctopusBoss.Act.PRACTICE or (o.act == OctopusBoss.Act.SWING and not o.landed))
	if free and _octo_barrels(me, o, f):
		return
	if free and _octo_dodge_ink(me, o, f):
		return
	if coming and free:
		if _octo_swing != o.swing_no:
			_octo_swing = o.swing_no
			var k := o.swings[0]
			_octo_clash = o.t_state[k] == OctopusBoss.Grip.ARMED and p.distance_to(o.tip(k)) < Rules.OCTOPUS_BOT_CLASH_RANGE \
				and _rng.randf() < Rules.OCTOPUS_BOT_CLASH_CHANCE
			_octo_err = _rng.randfn(0.0, clash_error)
		if _octo_clash:
			_octo_try_clash(me, o, f)
			return
		var out := _octo_out_of_arcs(p, r, o)
		if out != Vector2.ZERO:
			f.move = out
			f.aim = out
			if o.swing_clock() > -Rules.OCTOPUS_BOT_DODGE_LEAD and me.dodge_cooldown <= 0.0 and me.state == Fighter.State.NORMAL:
				f.dodge = _octo_safe_roll(p, out, o.rim)
			return
	if free and not o.is_stunned() and (o.act == OctopusBoss.Act.HEAVE_WINDUP or o.heave_left > 0.0):
		# Hold the deck: spread out on the high side.
		var across := Vector2(-o.heave_dir.y, o.heave_dir.x)
		var spot := -o.heave_dir * Rules.OCTOPUS_BOT_HIGH_SIDE + across * (float(posmod(me.id, Rules.OCTOPUS_BOT_HIGH_SLOTS)) - (Rules.OCTOPUS_BOT_HIGH_SLOTS - 1) * 0.5) * Rules.OCTOPUS_BOT_HIGH_SPACING
		var to := spot - p
		f.move = to.normalized() if to.length() > Rules.OCTOPUS_BOT_ARRIVE else Vector2.ZERO
		f.aim = -o.heave_dir
		return
	if free and not o.is_stunned() and _octo_chase_crab(me, sim, o, f):
		return
	var at := _octo_strike_spot(o, p)
	think(me, [{"pos": Vector3(at.x, 0.0, at.y), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
	if free and f.move != Vector2.ZERO and o.in_ink(p + f.move * 0.5, r * Rules.OCTOPUS_INK_FOOT):
		f.move = Vector2(-f.move.y, f.move.x)  # round the rough, not through it


## A tap of Swing: pressed one tick, released the next (a Combo's first hit,
## which knocks crabs and barrels as a Swing does).
func _octo_tap(f: InputFrame) -> void:
	f.swing = not _octo_tapped
	_octo_tapped = f.swing


## Caddy crabs: the team's nearest fighter in play goes for each crab, from
## its deck side (so the hit sends it over the rail), and taps it.
func _octo_chase_crab(me: Fighter, sim: RoundSim, o: OctopusBoss, f: InputFrame) -> bool:
	var p := Vector2(me.pos.x, me.pos.z)
	var best := -1
	var best_d := Rules.OCTOPUS_BOT_CRAB_RANGE
	for i in Rules.OCTOPUS_CRAB_MAX:
		if o.crab_state[i] != OctopusBoss.Crab.RUN and o.crab_state[i] != OctopusBoss.Crab.DAZED:
			continue
		var c := o.crab_pos[i]
		var d := p.distance_to(c)
		if d >= best_d:
			continue
		var nearest := true
		for id: int in sim.fighters:
			var other: Fighter = sim.fighters[id]
			if id != me.id and other.is_in() and Vector2(other.pos.x, other.pos.z).distance_to(c) < d - 0.01:
				nearest = false
				break
		if nearest:
			best = i
			best_d = d
	if best < 0:
		_octo_tapped = false
		return false
	var c := o.crab_pos[best] + o.crab_vel[best] * Rules.OCTOPUS_BOT_CRAB_LEAD
	var spot := c - c.normalized() * Rules.OCTOPUS_BOT_CRAB_STAND
	var to := spot - p
	f.aim = (c - p).normalized() if c.distance_to(p) > 0.05 else c.normalized()
	f.move = to.normalized() if to.length() > 0.3 else Vector2.ZERO
	if c.distance_to(p) < me.stat("reach") + Rules.OCTOPUS_CRAB_RADIUS - Rules.OCTOPUS_BOT_CRAB_REACH_PAD:
		_octo_tap(f)
	else:
		_octo_tapped = false
	return true


## Barrels on the tee or rolling at this bot: once per barrel it decides to
## golf it back (face it and tap Swing as it comes into reach) or to step out
## of its lane (rolling aside at the last moment). True if it is busy so.
func _octo_barrels(me: Fighter, o: OctopusBoss, f: InputFrame) -> bool:
	var p := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	# Teed up: lanes from the tee.
	if o.act == OctopusBoss.Act.TEE:
		for d: Vector2 in o.tee_dirs:
			var rel := p - o.tee_at
			var across := rel.dot(Vector2(-d.y, d.x))
			if rel.dot(d) > 0.0 and absf(across) < Rules.OCTOPUS_BARREL_RADIUS + r + Rules.OCTOPUS_BOT_BARREL_LANE:
				if _octo_tee != o.moves:
					_octo_tee = o.moves
					_octo_golf = _rng.randf() < Rules.OCTOPUS_BOT_GOLF_CHANCE
				if _octo_golf:
					f.aim = -d
					f.move = Vector2.ZERO
				else:
					var side := _octo_aside(p, Vector2(-d.y, d.x) * (1.0 if across >= 0.0 else -1.0), o.rim)
					f.move = side
					f.aim = side
				return true
		return false
	for i in Rules.OCTOPUS_BARREL_MAX:
		if o.barrel_state[i] != OctopusBoss.Barrel.DRIVEN:
			continue
		var bp := o.barrel_pos[i]
		var v := o.barrel_vel[i]
		var d := v.normalized() if v.length() > 0.01 else Vector2.ZERO
		var rel := p - bp
		var ahead := rel.dot(d)
		var across := rel.dot(Vector2(-d.y, d.x))
		if ahead < -Rules.OCTOPUS_BOT_BARREL_BEHIND or absf(across) > Rules.OCTOPUS_BARREL_RADIUS + r + Rules.OCTOPUS_BOT_BARREL_LANE:
			continue
		if _octo_barrel != o.barrel_serial[i]:
			# Planned on the tee (this tee shot's), or decided now.
			_octo_barrel = o.barrel_serial[i]
			if _octo_tee != o.moves:
				_octo_golf = _rng.randf() < Rules.OCTOPUS_BOT_GOLF_CHANCE
			_octo_tee = o.moves
		if _octo_golf:
			f.aim = -d
			f.move = Vector2.ZERO
			if ahead < Rules.OCTOPUS_BOT_GOLF_AT + me.stat("reach") * 0.5:
				_octo_tap(f)
			return true
		var side := _octo_aside(p, Vector2(-d.y, d.x) * (1.0 if across >= 0.0 else -1.0), o.rim)
		f.move = side
		f.aim = side
		if ahead < v.length() * Rules.OCTOPUS_BOT_BARREL_DODGE_LEAD + Rules.OCTOPUS_BOT_BARREL_DODGE_AT and me.dodge_cooldown <= 0.0 and me.state == Fighter.State.NORMAL:
			f.dodge = _octo_safe_roll(p, side, o.rim)
		return true
	return false


## The ink about to squirt down a lane: step out of it.
func _octo_dodge_ink(me: Fighter, o: OctopusBoss, f: InputFrame) -> bool:
	if o.act != OctopusBoss.Act.INK_WINDUP:
		return false
	var p := Vector2(me.pos.x, me.pos.z)
	var q := Geometry2D.get_closest_point_to_segment(p, o.ink_from, o.ink_to)
	var gap := p.distance_to(q)
	if gap > Rules.OCTOPUS_INK_HALF_WIDTH + me.stat("radius") + Rules.OCTOPUS_BOT_INK_CLEAR:
		return false
	var lane := (o.ink_to - o.ink_from).normalized()
	var side := Vector2(-lane.y, lane.x)
	if side.dot(p - q) < 0.0:
		side = -side
	side = _octo_aside(p, side, o.rim)
	f.move = side
	f.aim = side
	if o.act_len - o.act_time < Rules.OCTOPUS_BOT_DODGE_LEAD + 0.1 and me.dodge_cooldown <= 0.0 \
			and me.state == Fighter.State.NORMAL and gap < Rules.OCTOPUS_INK_HALF_WIDTH + me.stat("radius"):
		f.dodge = _octo_safe_roll(p, side, o.rim)
	return true


## A step aside out of a lane: the other way if this one heads for the rail.
static func _octo_aside(p: Vector2, side: Vector2, rim: float) -> Vector2:
	if p.length() > rim - Rules.OCTOPUS_BOT_RAIL_KEEP and side.dot(p) > 0.0:
		return -side
	return side


## Whether a Dodge along dir from p ends still on the deck, clear of the rail.
static func _octo_safe_roll(p: Vector2, dir: Vector2, rim: float) -> bool:
	return (p + dir * Rules.DODGE_SPEED * Rules.DODGE_TIME).length() < rim - Rules.OCTOPUS_BOT_RAIL_KEEP * 0.5


## Where to strike the octopus from p: its head while Stunned, else the
## nearest bare tentacle, else the nearest armed one.
static func _octo_strike_spot(o: OctopusBoss, p: Vector2) -> Vector2:
	if o.is_stunned() or _octo_all_gone(o):
		var h := o.head_point()
		return h + (p - h).normalized() * Rules.OCTOPUS_HEAD_RADIUS
	var best := Vector2.INF
	for want: int in [OctopusBoss.Grip.BARE, OctopusBoss.Grip.ARMED]:
		for k in OctopusBoss.TENTACLES:
			if o.t_state[k] != want:
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, o.base(k), o.tip(k))
			if q.distance_to(p) < best.distance_to(p):
				best = q
		if best != Vector2.INF:
			return best
	var h2 := o.head_point()
	return h2 + (p - h2).normalized() * Rules.OCTOPUS_HEAD_RADIUS


static func _octo_all_gone(o: OctopusBoss) -> bool:
	for k in OctopusBoss.TENTACLES:
		if o.t_state[k] != OctopusBoss.Grip.SEVERED:
			return false
	return true


## The Club clash: stand just past the swinging tentacle's end, face it, and
## charge so the Swing is released as its club lands (plus this bot's error).
func _octo_try_clash(me: Fighter, o: OctopusBoss, f: InputFrame) -> void:
	var tp := o.tip(o.swings[0])
	var p := Vector2(me.pos.x, me.pos.z)
	var spot := tp + o.sw_aim[0] * Rules.OCTOPUS_BOT_CLASH_STAND
	var to := spot - p
	f.aim = (tp - p).normalized()
	var clock := o.swing_clock()
	if clock < _octo_err - me.stat("charge_time") - 0.05:
		f.move = to.normalized() if to.length() > 0.3 else Vector2.ZERO
		return
	f.move = to.normalized() if to.length() > 0.6 else Vector2.ZERO
	f.swing = clock < _octo_err


## Which way to step out of the octopus's swing arcs (a unit vector), or ZERO
## if clear of them: aside, and away from the rail spot it swings from.
static func _octo_out_of_arcs(p: Vector2, r: float, o: OctopusBoss) -> Vector2:
	var out := Vector2.ZERO
	for j in o.swings.size():
		var k := o.swings[j]
		var b := o.base(k)
		var aim := o.sw_aim[j]
		var reach := Rules.OCTOPUS_SWING_REACH if o.t_state[k] == OctopusBoss.Grip.ARMED else Rules.OCTOPUS_SLAP_REACH
		if not Hazard.in_sweep(b, aim, p, r + Rules.OCTOPUS_BOT_ARC_CLEAR, reach, Rules.OCTOPUS_SWING_HALF_ARC_DEG, 0.0):
			continue
		var d := p - b
		var side := Vector2(-aim.y, aim.x)
		if side.dot(d) < 0.0:
			side = -side
		out += side + (d.normalized() if d.length() > 0.05 else aim) * Rules.NIAN_BOT_SIDESTEP_PULL
	return out.normalized() if out != Vector2.ZERO else Vector2.ZERO


## Against the Marionette Nian (NianBoss): first out of whatever its shadow
## says is coming (out of a swipe's arc or a charge's lane, well clear of a
## dance, rolling through a stomp's Quake ring, off a marked Cable lash).
## While it flinches everyone strikes it. Otherwise the bots in even slots
## golf the firecracker nearest them at it (from behind the bundle, a Swing
## charged to carry the distance), and the rest strike the string of the
## nearest limb that is not about to strike.
func _nian_fight(me: Fighter, sim: RoundSim, n: NianBoss, f: InputFrame) -> void:
	if n.is_defeated():
		return
	var p := Vector2(me.pos.x, me.pos.z)
	var free := me.state == Fighter.State.NORMAL or me.state == Fighter.State.CHARGING
	_nian_plan(me, sim, n, f, p, free)
	# Never off the rim, nor onto boards about to crumble away.
	var rim := _nian_rim(sim, n)
	if free and f.move != Vector2.ZERO and p.length() > rim - Rules.NIAN_BOT_RIM_MARGIN and f.move.dot(p) > 0.0:
		f.move = (f.move - p.normalized() * 2.0 * f.move.dot(p.normalized())).normalized()
		f.dodge = f.dodge and f.move.dot(p) < 0.0


## The rim a bot should keep inside: the arena's, or where it is crumbling to.
static func _nian_rim(sim: RoundSim, n: NianBoss) -> float:
	return sim.arena_radius if n.floor_to <= 0.0 else minf(sim.arena_radius, n.floor_to)


func _nian_plan(me: Fighter, sim: RoundSim, n: NianBoss, f: InputFrame, p: Vector2, free: bool) -> void:
	var r := me.stat("radius")
	if free and _nian_dodge(me, p, r, n, f):
		_nian_golf_charge = 0.0
		return
	if free and not n.is_stunned() and n.flinch_cool <= Rules.NIAN_BOT_GOLF_COOL and _nian_golfer(me, sim):
		var golf_stage := sim.hazard as PuppetStage
		if golf_stage != null and _nian_golf(me, p, r, n, golf_stage, _nian_rim(sim, n), f):
			return
	_nian_golf_charge = 0.0
	var away := sim.hazard.bot_avoid(me.pos)
	var stage := sim.hazard as PuppetStage
	if stage != null and not stage.lit_bundles().is_empty() and not n.is_stunned() \
			and n.body_distance(p) < Rules.PUPPET_BURST_RADIUS + Rules.PUPPET_BOT_AVOID_MARGIN:
		# A teammate's firecracker is on its way to the Nian: out of its burst.
		var near: Vector2 = n.nearest_point(p)[0]
		away += (p - near).normalized() if p.distance_to(near) > 0.05 else -n.facing
	if free and away.length_squared() > 0.0001 and not n.is_stunned():
		# A lit firecracker is coming down near: step clear of its burst first.
		f.move = away.normalized()
		f.aim = Vector2(n.centre.x - p.x, n.centre.y - p.y).normalized()
		return
	var at := _nian_strike_spot(n, p)
	think(me, [{"pos": Vector3(at.x, 0.0, at.y), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
	if _nian_hold_off(me, p, r, n):
		# Something is coming its way: no Combo or Signature to be caught in.
		f.swing = false
		f.signature = false


## Whether a bot should not commit to an attack now: what the Nian's shadow
## shows (or its dance, or a marked lash) would reach it, or the Nian strikes
## within NIAN_BOT_COMMIT s anywhere near it.
func _nian_hold_off(me: Fighter, p: Vector2, r: float, n: NianBoss) -> bool:
	if n.is_stunned():
		return false
	if _nian_dodge(me, p, r, n, InputFrame.new()):
		return true
	var telling := n.act == NianBoss.Act.TELL or n.act == NianBoss.Act.POSE
	return telling and float(n.shadow_ticks) * Rules.DT < Rules.NIAN_BOT_COMMIT \
		and n.body_distance(p) < Rules.NIAN_DANCE_REACH + r


## Whether this bot golfs firecrackers: the even slots among the fighters in
## play, so about half the team.
static func _nian_golfer(me: Fighter, sim: RoundSim) -> bool:
	var slot := 0
	for id: int in sim.fighters:
		if id == me.id:
			return slot % 2 == 0
		if (sim.fighters[id] as Fighter).is_in():
			slot += 1
	return false


## Steps (or rolls) out of what the Nian's shadow shows is coming; true if it
## had to.
func _nian_dodge(me: Fighter, p: Vector2, r: float, n: NianBoss, f: InputFrame) -> bool:
	var out := Vector2.ZERO
	var urgent := false
	var telling := n.act == NianBoss.Act.TELL or n.act == NianBoss.Act.POSE
	var soon := float(n.shadow_ticks) * Rules.DT
	var clear := Rules.NIAN_BOT_LANE_CLEAR
	if (telling and n.move == NianBoss.Move.DANCE) or n.act == NianBoss.Act.DANCE:
		var d := p - n.centre
		if d.length() < Rules.NIAN_DANCE_REACH + r + Rules.NIAN_BOT_DANCE_CLEAR:
			out += d.normalized() if d.length() > 0.05 else Vector2(0, 1)
			urgent = n.act == NianBoss.Act.DANCE or soon < Rules.NIAN_BOT_URGENT_DANCE
	elif telling and n.move == NianBoss.Move.SWIPE and n.limb >= 0:
		var base := n.limb_point(n.limb)
		if Hazard.in_sweep(base, n.swipe_aim, p, r + clear, Rules.NIAN_SWIPE_REACH, Rules.NIAN_SWIPE_HALF_ARC_DEG, 0.0):
			var d := p - base
			var side := Vector2(-n.swipe_aim.y, n.swipe_aim.x)
			if side.dot(d) < 0.0:
				side = -side
			out += side + (d.normalized() if d.length() > 0.05 else n.swipe_aim) * Rules.NIAN_BOT_SIDESTEP_PULL
			urgent = soon < Rules.NIAN_BOT_URGENT
	elif (telling and n.move == NianBoss.Move.HORN) or n.act == NianBoss.Act.CHARGE:
		var a := n.centre - n.facing * Rules.NIAN_HALF_LENGTH
		var b := n.lane_end + n.facing * (Rules.NIAN_HEAD_FORWARD + Rules.NIAN_HEAD_RADIUS)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < Rules.NIAN_HALF_WIDTH + r + clear and (p - n.centre).dot(n.facing) > -Rules.NIAN_HALF_LENGTH:
			var side := Vector2(-n.facing.y, n.facing.x)
			if side.dot(p - q) < 0.0:
				side = -side
			out += side
			urgent = n.act == NianBoss.Act.CHARGE or soon < Rules.NIAN_BOT_URGENT
	elif telling and n.move == NianBoss.Move.STOMP and n.limb >= 0:
		var d := p - n.limb_point(n.limb)
		if d.length() < Rules.NIAN_RING_REACH + r:
			out += d.normalized() if d.length() > 0.05 else -n.facing
	for g: Dictionary in n.rings:
		var c := Vector2(float(g["x"]), float(g["z"]))
		var gap := p.distance_to(c) - r * Rules.NIAN_RING_FOOT - float(g["r"]) - Rules.NIAN_RING_HALF
		if gap > 0.0 and gap < Rules.NIAN_RING_SPEED * Rules.NIAN_BOT_RING_LEAD + Rules.NIAN_BOT_RING_SLACK and me.dodge_cooldown <= 0.0:
			f.move = (c - p).normalized()  # roll in through it
			f.dodge = true
			return true
	if n.lash_warn > 0.0:
		var q := Geometry2D.get_closest_point_to_segment(p, n.lash_from, n.lash_to)
		if p.distance_to(q) < Rules.NIAN_LASH_HALF_WIDTH + r + clear:
			out += (p - q).normalized() if p.distance_to(q) > 0.05 else Vector2(-(n.lash_to - n.lash_from).normalized().y,
				(n.lash_to - n.lash_from).normalized().x)
			urgent = urgent or n.lash_warn < Rules.NIAN_BOT_URGENT_LASH
	if out == Vector2.ZERO:
		return false
	f.move = out.normalized()
	f.aim = f.move
	if urgent and me.dodge_cooldown <= 0.0 and me.state == Fighter.State.NORMAL:
		f.dodge = true
	return true


## Golfs the firecracker lying nearest it (one its Swing can carry into the
## Nian) at the Nian: walks round behind it, then charges a Swing just hard
## enough to carry it into the Nian's body. False if there is none to golf.
func _nian_golf(me: Fighter, p: Vector2, r: float, n: NianBoss, stage: PuppetStage, rim: float, f: InputFrame) -> bool:
	var best: Firecracker = null
	var best_d := Rules.NIAN_BOT_GOLF_RANGE
	var longest := _fc_range(Rules.NIAN_BOT_GOLF_MAX_CHARGE, me.stat("power"))
	for b: Firecracker in stage.bundles:
		if b.lit:
			continue
		var at := Vector2(b.pos.x, b.pos.z)
		var behind := at - (n.centre - at).normalized() * (r + Rules.NIAN_BOT_GOLF_STAND)
		if n.body_distance(at) > longest or at.distance_to(p) > best_d \
				or behind.length() > rim - Rules.NIAN_BOT_RIM_MARGIN:
			continue
		best_d = at.distance_to(p)
		best = b
	if best == null:
		return false
	var at := Vector2(best.pos.x, best.pos.z)
	var shot := (n.centre - at).normalized() if n.centre.distance_to(at) > 0.1 else Vector2(0, -1)
	var stand := at - shot * (r + Rules.NIAN_BOT_GOLF_STAND)
	var to := stand - p
	f.aim = (at - p).normalized() if at.distance_to(p) > 0.1 else shot
	if to.length() > Rules.NIAN_BOT_GOLF_ARRIVE and me.state != Fighter.State.CHARGING:
		# Round behind the bundle, not through it (a Swing on the way would knock it off line).
		var detour := stand
		if (p - at).dot(shot) > -Rules.NIAN_BOT_GOLF_AROUND * Rules.NIAN_BOT_GOLF_BEHIND and p.distance_to(at) < Rules.NIAN_BOT_GOLF_AROUND:
			var across := Vector2(-shot.y, shot.x)
			detour = at + across * (Rules.NIAN_BOT_GOLF_AROUND if across.dot(p - at) >= 0.0 else -Rules.NIAN_BOT_GOLF_AROUND) * Rules.NIAN_BOT_GOLF_DETOUR \
				- shot * Rules.NIAN_BOT_GOLF_STAND
		f.move = (detour - p).normalized()
		_nian_golf_charge = 0.0
		return true
	if me.state == Fighter.State.NORMAL and _nian_golf_charge <= 0.0:
		# How hard: the least charge whose lob comes down past the Nian's near side.
		var least := maxf(Rules.NIAN_BOT_GOLF_MIN_CHARGE, Rules.PROJECTILE_CHARGE + _projectile_margin(me))
		var need := n.body_distance(at) + Rules.NIAN_BOT_GOLF_OVER
		var c := least
		while c < Rules.NIAN_BOT_GOLF_MAX_CHARGE and _fc_range(c, me.stat("power")) < need:
			c += Rules.NIAN_BOT_CHARGE_STEP
		_nian_golf_charge = minf(c, Rules.NIAN_BOT_GOLF_MAX_CHARGE)
	f.swing = me.state != Fighter.State.CHARGING or me.charge < _nian_golf_charge
	if not f.swing:
		_nian_golf_charge = 0.0
	return true


## How far a Swing of this charge and power golfs a firecracker before it
## comes down (Firecracker.apply_hit, as the Gong Golf ball's lob).
static func _fc_range(charge: float, power: float) -> float:
	var speed := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, charge) * sqrt(power)
	var up := maxf(Rules.GONG_LOB_LIFT * smoothstep(Rules.GONG_LOB_FROM, 1.0, charge), Rules.PUPPET_FC_MIN_LIFT)
	return minf(speed, Rules.PROP_SPEED_MAX) * 2.0 * up / Rules.GRAVITY


## Where to strike the Nian from p: anywhere on it while it flinches (the
## nearest point), else the nearest limb whose string is on and that is not
## about to strike.
static func _nian_strike_spot(n: NianBoss, p: Vector2) -> Vector2:
	if n.is_stunned() or n.strings_left() == 0:
		return n.nearest_point(p)[0]
	var best := Vector2.INF
	for k in NianBoss.STRINGS:
		if not n.string_on(k):
			continue
		var busy := k == n.limb and n.act in [NianBoss.Act.TELL, NianBoss.Act.POSE, NianBoss.Act.SWIPE,
			NianBoss.Act.STOMP, NianBoss.Act.CHARGE]
		if busy:
			continue
		var c := n.limb_point(k)
		if c.distance_to(p) < best.distance_to(p):
			best = c
	if best == Vector2.INF:
		return n.centre
	return best


## Against the Giant AI (AiBoss): while its guard is down (Overheated, its
## power out) or it panics, rush in and strike its wall; otherwise keep about
## Rules.AI_BOT_RANGE from its face, spread round it, slip into the gaps of its
## sweeps (or Dodge through one about to land), step aside from its shots,
## Parry the Lock-on shot coming at this bot (most of the time; else Dodge it),
## now and then a plain shot too, and keep off deleting tiles and firewalls.
## The team splits the work: the first in play (a bot rather than a player, if
## there is one) pulls its plugs, the next covers it, the third strikes a Part
## still standing, and anyone near an ad goes and closes it.
func _ai_fight(me: Fighter, sim: RoundSim, ai: AiBoss, f: InputFrame) -> void:
	var c := AiBoss.face_floor()
	var p := Vector2(me.pos.x, me.pos.z)
	if ai.is_defeated():
		return  # its shutdown: watch
	if me.state != Fighter.State.NORMAL and me.state != Fighter.State.CHARGING and me.state != Fighter.State.PARRY:
		# Knocked about, hanging on, mid-move: the usual handling (its Recovery).
		think(me, [{"pos": _ai_edge(ai, p), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
		return
	var r := me.stat("radius")
	if ai.is_stunned() or ai.is_desperate():
		# Its opening: strike the side of its wall facing this bot.
		think(me, [{"pos": _ai_edge(ai, p), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
		_ai_dodge_sweeps(me, ai, p, r, f)
		if ai.is_desperate():
			_ai_dodge_shots(me, ai, p, r, f)
		_ai_keep_off(me, sim, f)
		return
	f.aim = (c - p).normalized()
	# Its role, by its place among those in play.
	var slot := 0
	var count := 0
	var lead := -1
	var in_play: Array[int] = []
	for id: int in sim.fighters:
		var o: Fighter = sim.fighters[id]
		if not o.is_in():
			continue
		if id == me.id:
			slot = count
		count += 1
		in_play.append(id)
		if lead < 0 or (id <= Rules.BOT_ID_BASE and lead > Rules.BOT_ID_BASE):
			lead = id
	var helpers := in_play.filter(func(id: int) -> bool: return id != lead)
	var role := helpers.find(me.id)  # 0: covers the one pulling a plug, 1: strikes a Part
	var spread := deg_to_rad(AI_SPREAD_DEG)
	var ang := ai.facing.angle() + (0.0 if count <= 1 else -spread * 0.5 + spread * float(slot) / float(count - 1))
	var spot := c + Vector2.from_angle(ang) * Rules.AI_BOT_RANGE
	var plug := _ai_plug_for(ai, sim, Vector2(sim.fighters[lead].pos.x, sim.fighters[lead].pos.z)) if lead >= 0 else -1
	var channel := false
	var strike_at := Vector2.INF
	if me.id == lead and plug >= 0:
		spot = Rules.AI_PLUGS[plug]
		channel = p.distance_to(spot) <= Rules.AI_PLUG_RADIUS * 0.6
	elif plug >= 0 and role == 0:
		# Cover the one pulling: between it and the wall, a step aside.
		var at: Vector2 = Rules.AI_PLUGS[plug]
		spot = at + (c - at).normalized() * AI_COVER_BACK + Vector2(-(c - at).y, (c - at).x).normalized() * AI_COVER_SIDE
	else:
		var ad := _ai_near_ad(ai, p)
		if ad != Vector2.INF:
			strike_at = ad
		elif role == 1:
			var part := _ai_part_spot(ai, p)
			if part != Vector2.INF:
				strike_at = part
	if strike_at != Vector2.INF:
		# Walk up to it and strike it (an ad's [X] or a Part).
		var to := strike_at - p
		f.aim = to.normalized() if to.length() > 0.05 else f.aim
		f.move = to.normalized() if to.length() > me.stat("reach") * 0.7 else Vector2.ZERO
		if to.length() <= me.stat("reach") + 0.2 and me.state == Fighter.State.NORMAL and _rng.randf() < SWING_CHANCE * AI_STRIKE_KEEN:
			_hold = me.stat("charge_time") * 0.5
			f.swing = true
		elif _hold > 0.0 and me.state == Fighter.State.CHARGING:
			_hold -= Rules.DT
			f.swing = _hold > 0.0
	else:
		var move := spot - p
		f.move = move.normalized() if move.length() > 0.6 else Vector2.ZERO
	if channel:
		# On its plug: stand still and hold Parry until it comes out.
		f.move = Vector2.ZERO
		f.parry = true
		f.swing = false
		_ai_dodge_sweeps(me, ai, p, r, f)
		if f.dodge:
			f.parry = false
		_ai_keep_off(me, sim, f)
		return
	_ai_dodge_sweeps(me, ai, p, r, f)
	_ai_dodge_shots(me, ai, p, r, f)
	_ai_keep_off(me, sim, f)
	if p.length() > sim.arena_radius - EDGE_MARGIN * 2.0:
		f.move = (f.move - p.normalized()).normalized()
	# Now and then a projectile at it from range (a release at half charge).
	if strike_at == Vector2.INF and f.move == Vector2.ZERO and not f.parry and not f.dodge and _rng.randf() < AI_SHOT_SHOOT:
		_hold = me.stat("charge_time") * Rules.PROJECTILE_CHARGE
		f.swing = true
	elif strike_at == Vector2.INF and _hold > 0.0 and me.state == Fighter.State.CHARGING:
		_hold -= Rules.DT
		f.swing = _hold > 0.0


## Steers clear of deleting tiles and firewalls (ServerShrine.bot_avoid).
func _ai_keep_off(me: Fighter, sim: RoundSim, f: InputFrame) -> void:
	var away := sim.hazard.bot_avoid(me.pos)
	if away != Vector2.ZERO and not f.dodge:
		f.move = (f.move + away * AVOID_WEIGHT).limit_length(1.0)


## The plug the team should pull next (-1: none): the nearest to `from` still
## in, while its power is on.
func _ai_plug_for(ai: AiBoss, sim: RoundSim, from: Vector2) -> int:
	if ai.act == AiBoss.Act.POWER_OUT or ai.is_stunned() or ai.plugs_locked > 0.0:
		return -1
	var best := -1
	var near := INF
	for k in Rules.AI_PLUGS.size():
		if ai.plug_out[k] > 0.0:
			continue
		var at: Vector2 = Rules.AI_PLUGS[k]
		var shrine := sim.hazard as ServerShrine
		if shrine != null and shrine.firewalls_up():
			var blocked := false
			for x: float in shrine.fire_x:
				if (at.x - x) * (from.x - x) < 0.0:
					blocked = true
			if blocked:
				continue  # behind a firewall
		var d := from.distance_to(at)
		if d < near:
			near = d
			best = k
	return best


## The [X] of an ad within Rules.AI_BOT_AD_RANGE, or INF.
static func _ai_near_ad(ai: AiBoss, p: Vector2) -> Vector2:
	var best := Vector2.INF
	for k in Rules.AI_AD_MAX:
		if ai.ad_left[k] <= 0.0:
			continue
		var x := AiBoss.ad_x(ai.ad_pos[k])
		if p.distance_to(x) <= Rules.AI_BOT_AD_RANGE and (best == Vector2.INF or p.distance_to(x) < p.distance_to(best)):
			best = x
	return best


## Where to strike a Part still standing, nearest first, or INF.
static func _ai_part_spot(ai: AiBoss, p: Vector2) -> Vector2:
	var best := Vector2.INF
	for i in Rules.AI_PARTS.size():
		if ai.part_health[i] <= 0.0:
			continue
		var part := Rules.AI_PARTS[i]
		var at := AiBoss.antenna_point() if part == "antenna" else AiBoss.wall_point(
			AiBoss.col_angle(int(Rules.AI_PART_COL[part])), Rules.AI_SCREENS_RADIUS)
		if best == Vector2.INF or p.distance_to(at) < p.distance_to(best):
			best = at
	return best


## A point on the AI's wall facing p: a bot goes there to strike it.
static func _ai_edge(ai: AiBoss, p: Vector2) -> Vector3:
	var e: Vector2 = ai.strike_point(p)[0]
	return Vector3(e.x, 0.0, e.y)


## Steps into the gap of a sweep about to reach it, or Dodges through it.
func _ai_dodge_sweeps(me: Fighter, ai: AiBoss, p: Vector2, r: float, f: InputFrame) -> void:
	for s: Dictionary in ai.sweeps:
		var half := float(s["half"])
		var along := 0.0
		var eta := 0.0
		var through := Vector2.ZERO  # which way to Dodge through it
		var side := Vector2.ZERO     # which way along the line "along" grows
		if int(s["k"]) == AiBoss.Sweep.LINE:
			var n: Vector2 = s["n"]
			var d := p.dot(n) - float(s["at"])
			if d < -(half + r):
				continue  # it has passed
			eta = maxf(0.0, d - half - r) / maxf(float(s["speed"]), 0.1) + float(s["warn"])
			side = Vector2(-n.y, n.x)
			along = p.dot(side)
			through = -n
		else:
			var v := p - AiBoss.face_floor()
			along = v.length()
			var turn := float(s["turn"])
			var left := angle_difference(float(s["ang"]), v.angle()) * signf(turn)
			if left < -0.15:
				continue  # it has passed
			eta = maxf(0.0, left) / maxf(absf(turn), 0.01) + float(s["warn"])
			side = v.normalized()
			through = Vector2(-v.y, v.x).normalized() * -signf(turn)
		if eta > AI_SWEEP_HEED:
			continue
		var gaps: PackedFloat32Array = s["gaps"]
		var best := INF
		var best_c := 0.0
		for g in range(0, gaps.size() - 1, 2):
			var off := gaps[g] - along
			if absf(off) < absf(best):
				best = off
				best_c = gaps[g]
		var room := gaps[1] - r * 0.6 if gaps.size() > 1 else 0.0
		if absf(best) <= room:
			f.move = Vector2.ZERO if absf(best) < room * 0.5 else side * signf(best) * 0.6
			continue  # in a gap: wait there
		var walk := absf(best) / maxf(me.stat("speed"), 1.0)
		if walk < eta + 0.1:
			f.move = side * signf(best)
		elif eta < AI_SWEEP_DODGE and float(s["warn"]) <= 0.0 and me.dodge_cooldown <= 0.0:
			f.move = through
			f.dodge = true
			return


## Out of the way of shots coming at it; its own Lock-on shot Parried (or
## Dodged, AI_BOT_LOCK_PARRY of the time it Parries).
func _ai_dodge_shots(me: Fighter, ai: AiBoss, p: Vector2, r: float, f: InputFrame) -> void:
	var soonest := INF
	var dir := Vector2.ZERO
	var serial := -1
	var lock := false
	for i in Rules.AI_SHOT_MAX:
		var kind := ai.shot_kind[i]
		if kind == AiBoss.Shot.FREE or kind >= AiBoss.RETURNING:
			continue
		if kind == AiBoss.Shot.LOCK and ai.shot_who[i] != me.id:
			continue
		var q := ai.shot_pos[i] - p
		var v := ai.shot_vel[i]
		var vv := v.length_squared()
		if vv < 0.01:
			continue
		var tc := -q.dot(v) / vv
		if tc < 0.0 or tc > Rules.AI_BOT_LOOKAHEAD:
			continue
		var miss := (q + v * tc).length()
		var reach := AiBoss.shot_radius(kind) + r + 0.2
		if miss > reach:
			continue
		var eta := tc - sqrt(maxf(0.0, reach * reach - miss * miss)) / sqrt(vv)
		if eta < soonest:
			soonest = eta
			dir = v.normalized()
			serial = ai.shot_serial[i]
			lock = kind == AiBoss.Shot.LOCK
	if serial < 0:
		return
	if not _shot_plans.has(serial):
		if _shot_plans.size() > 64:
			_shot_plans.clear()
		_shot_plans[serial] = _rng.randf() < (Rules.AI_BOT_LOCK_PARRY if lock else Rules.AI_BOT_SHOT_PARRY)
	var parry := bool(_shot_plans[serial])
	if parry:
		if lock:
			f.move = Vector2.ZERO  # stand and meet it
		f.aim = -dir
		if soonest <= AI_PARRY_AT and me.parry_cooldown <= 0.0:
			f.parry = true
			f.swing = false
			f.move = Vector2.ZERO
		return
	var aside := Vector2(-dir.y, dir.x)
	if aside.dot(p) > 0.0:
		aside = -aside  # the side toward the middle
	f.move = aside
	if soonest < AI_SHOT_DODGE and me.dodge_cooldown <= 0.0:
		f.dodge = true


# --- Lady Lung, the Pearl Dragon ----------------------------------------------------------

## Against the Pearl Dragon (DragonBoss), as its spec's "Bots" says: the bot
## nearest the Pearl golfs it toward an edge (a Swing charged for the roll it
## wants, stopping DRAGON_BOT_EDGE_IN inside the rim); the others wait near
## where it would crash, clear of its lane. When it crashes they run along its
## body and strike its head, and step off as soon as its lift-off shows. While
## it holds the Pearl they go for its claw; they Parry (or Dodge) its bolts,
## get out of its lanes, tail arcs and fire, and off a cloud it means to puff.
func _dragon_fight(me: Fighter, sim: RoundSim, d: DragonBoss, f: InputFrame) -> void:
	if d.is_defeated():
		return
	var free := me.state == Fighter.State.NORMAL or me.state == Fighter.State.CHARGING
	if not free:
		think(me, [], sim.arena_radius, f, sim.hazard)  # its Recovery, a ledge
		return
	var p := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	var rim := sim.arena_radius
	var slot := _dragon_slot(me, sim)
	if d.lying:
		_dragon_bridge(me, sim, d, p, f, slot)
		return
	var spot := p
	var strike := Vector2.INF
	var golf := false
	if d.held and (d.act == DragonBoss.Act.HOLD or d.act == DragonBoss.Act.BOLT_WINDUP):
		if slot < Rules.DRAGON_BOT_CLAW_STRIKERS:
			strike = d.claw_point()
		else:
			spot = d.claw_point() * 0.6
	elif not d.held and d.ball() != null:
		var ball := d.pearl_at()
		var busy := d.act == DragonBoss.Act.DIVE_WINDUP or d.act == DragonBoss.Act.DIVE
		var aimed := d.armed and d.pearl_resting()
		if _dragon_golfer(sim, d) == me.id and not busy and not aimed and ball.length() < rim - 0.5:
			golf = _dragon_golf(me, d, ball, rim, p, f)
			if golf:
				spot = Vector2.INF
		else:
			var aim := _dragon_golf_target(ball, rim, _dragon_roll(_dragon_least_charge(me), me))
			if me.state == Fighter.State.CHARGING:
				f.aim = -p.normalized()  # a swing that meets the Pearl sends it inward
			var side := 1.0 if slot % 2 == 0 else -1.0
			spot = aim.normalized().rotated(side * (0.35 + 0.1 * float(slot))) * maxf(2.0, rim - 5.0)
	if strike != Vector2.INF:
		var to := strike - p
		f.aim = to.normalized() if to.length() > 0.05 else f.aim
		f.move = to.normalized() if to.length() > me.stat("reach") * 0.7 else Vector2.ZERO
		_dragon_swing(me, to.length() <= me.stat("reach") + Rules.DRAGON_CLAW_RADIUS, f)
	elif spot != Vector2.INF:
		var to := spot - p
		f.move = to.normalized() if to.length() > 0.6 else Vector2.ZERO
	_dragon_keep_clear(me, sim, d, p, r, f, golf)


## This bot's place among the fighters in play (RoundSim's order).
static func _dragon_slot(me: Fighter, sim: RoundSim) -> int:
	var n := 0
	for id: int in sim.fighters:
		if id == me.id:
			return n
		if (sim.fighters[id] as Fighter).is_in():
			n += 1
	return n


## The fighter in play nearest the Pearl (the first in RoundSim's order on a tie).
static func _dragon_golfer(sim: RoundSim, d: DragonBoss) -> int:
	var best := Boss.NO_TARGET
	var near := INF
	var ball := d.pearl_at()
	for id: int in sim.fighters:
		var o: Fighter = sim.fighters[id]
		if not o.is_in():
			continue
		var dist := ball.distance_to(Vector2(o.pos.x, o.pos.z))
		if dist < near - 0.001:
			near = dist
			best = id
	return best


## Where to golf the Pearl from `ball`: DRAGON_BOT_EDGE_IN inside the rim,
## straight out if that is a roll's length away, else along the rim.
static func _dragon_golf_target(ball: Vector2, rim: float, least: float) -> Vector2:
	var want := rim - Rules.DRAGON_BOT_EDGE_IN
	var out := ball.normalized() if ball.length() > 0.5 else Vector2.UP
	if want - ball.length() >= least:
		return out * want
	# A chord to a spot on that circle a roll and a bit away.
	var reach := least + 1.0
	var b := ball.length()
	var x := (b * b + want * want - reach * reach) / (2.0 * maxf(b, 0.01))
	var y := sqrt(maxf(0.0, want * want - x * x))
	return out * x + Vector2(-out.y, out.x) * y


## How far (m) a Pearl struck by me with a Swing of this charge rolls (no lob).
static func _dragon_roll(c: float, me: Fighter) -> float:
	var v := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, c) * sqrt(me.stat("power"))
	return v * v / (2.0 * Rules.DRAGON_PEARL_FRICTION)


## The least charge a held Swing (not a Combo's tap) of mine has.
static func _dragon_least_charge(me: Fighter) -> float:
	return maxf(Rules.SWING_MIN_CHARGE, (Rules.COMBO_TAP_TIME + 0.05 + Rules.DT) / me.stat("charge_time"))


## Walks round behind the Pearl and swings it toward the edge, charged for
## the distance. Returns whether it is golfing (not just walking up).
func _dragon_golf(me: Fighter, d: DragonBoss, ball: Vector2, rim: float, p: Vector2, f: InputFrame) -> bool:
	var least := _dragon_least_charge(me)
	var target := _dragon_golf_target(ball, rim, _dragon_roll(least, me))
	var u := (target - ball).normalized() if target.distance_to(ball) > 0.1 else ball.normalized()
	var spot := ball - u * (me.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.DRAGON_BOT_GOLF_GAP)
	var to := spot - p
	if me.state == Fighter.State.CHARGING:
		f.aim = u
		_hold -= Rules.DT
		f.swing = _hold > 0.0
		return true
	if to.length() > 0.35 or not d.pearl_resting():
		# Round the Pearl, not through it.
		var side := Vector2(-u.y, u.x)
		var go := to
		if (p - ball).dot(u) > -0.2 and p.distance_to(ball) < 2.0:
			go = side * signf(side.dot(p - ball) + 0.001) * 1.5 - u
		f.move = go.normalized()
		f.aim = u
		return true
	var want := ball.distance_to(target)
	var v := sqrt(2.0 * Rules.DRAGON_PEARL_FRICTION * want) / sqrt(me.stat("power"))
	var c := clampf((v - Rules.PROP_KICK_MIN) / (Rules.PROP_KICK_SPIN - Rules.PROP_KICK_MIN), least, Rules.GONG_LOB_FROM - 0.05)
	_hold = c * me.stat("charge_time") - Rules.DT
	f.aim = u
	f.swing = true
	return true


## Holds a charged Swing (a short one) when its strike point is in reach.
func _dragon_swing(me: Fighter, in_reach: bool, f: InputFrame) -> void:
	if _hold > 0.0 and me.state == Fighter.State.CHARGING:
		_hold -= Rules.DT
		f.swing = _hold > 0.0
		return
	if in_reach and me.state == Fighter.State.NORMAL and _rng.randf() < SWING_CHANCE * 2.0:
		_hold = _rng.randf_range(Rules.COMBO_TAP_TIME + 0.1, me.stat("charge_time"))
		f.swing = true


## Its opening: up the body (keeping on it) to the head, strike, and off as
## soon as the lift-off shows.
func _dragon_bridge(me: Fighter, sim: RoundSim, d: DragonBoss, p: Vector2, f: InputFrame, slot: int) -> void:
	var tail := d.body[d.body.size() - 1]
	var along := (d.head - tail).normalized()
	var on := Geometry2D.get_closest_point_to_segment(p, tail, d.head)
	if d.act == DragonBoss.Act.LIFTOFF_WARN or slot >= Rules.DRAGON_BOT_ON_BRIDGE:
		# Off it, onto the main floor.
		if p.length() > sim.arena_radius - 1.0 or slot < Rules.DRAGON_BOT_ON_BRIDGE:
			var back := on - along * 2.0
			var safe := back if back.length() < sim.arena_radius - 1.0 else -p.normalized() * 2.0 + p
			f.move = (safe - p).normalized()
			if p.length() > sim.arena_radius - 0.5:
				f.move = (on - along * 3.0 - p).normalized()
		f.swing = false
		return
	var head := d.head - along * 0.2
	var aim := head
	for k in 2:
		if d.whisker_health[k] > 0.0 and slot == k + 1:
			aim = d.whisker_point(k)
	var reach := me.stat("reach") + Rules.DRAGON_HEAD_RADIUS - 0.4
	var to_aim := aim - p
	f.aim = to_aim.normalized() if to_aim.length() > 0.05 else along
	if to_aim.length() > reach:
		# Ahead along the body, pulled back onto its line.
		var ahead := on + along * 1.5
		if ahead.distance_to(tail) > d.head.distance_to(tail):
			ahead = d.head - along * 0.5
		f.move = (ahead - p).normalized()
	_dragon_swing(me, to_aim.length() <= reach + 0.3, f)


## Out of the dive's lane, the tail's arc, the fire, the puffed cloud and the
## way of its bolts (a Parry or a Dodge), and back from the rim.
func _dragon_keep_clear(me: Fighter, sim: RoundSim, d: DragonBoss, p: Vector2, r: float, f: InputFrame, golf: bool) -> void:
	var rim := sim.arena_radius
	if d.act == DragonBoss.Act.DIVE_WINDUP or d.act == DragonBoss.Act.DIVE:
		var q := Geometry2D.get_closest_point_to_segment(p, d.lane_from, d.lane_to)
		var off := p - q
		var clear := d.lane_half + r + Rules.DRAGON_BOT_LANE_CLEAR
		if off.length() < clear:
			var aside := off.normalized() if off.length() > 0.05 else Vector2(-d.lane_dir.y, d.lane_dir.x)
			if (p + aside * 2.0).length() > rim - 1.0:
				aside = -aside
			f.move = aside
			f.swing = false
			if d.act == DragonBoss.Act.DIVE and me.dodge_cooldown <= 0.0 and d.head.distance_to(p) < Rules.DRAGON_BOT_DODGE_NEAR \
					and (p - d.head).dot(d.lane_dir) > 0.0:
				f.dodge = true
			return
	if d.act == DragonBoss.Act.TAIL_WINDUP or d.act == DragonBoss.Act.TAIL:
		var from_c := p - d.tail_c
		if from_c.length() < Rules.DRAGON_TAIL_REACH + r + 0.8:
			var into := angle_difference(d.tail_from, from_c.angle()) * signf(d.tail_span)
			if into > -0.4 and into < absf(d.tail_span) + 0.4:
				f.move = -from_c.normalized()
				f.swing = false
				# Dodge as the tail reaches me, not as the sweep starts: a
				# Dodge spent early is over before the tail comes round.
				if d.act == DragonBoss.Act.TAIL and me.dodge_cooldown <= 0.0:
					var slack := asin(clampf(r / maxf(from_c.length(), 0.01), 0.0, 1.0))
					var swept := absf(d.tail_span) * d.act_time / Rules.DRAGON_TAIL_TIME
					var eta := (into - slack - swept) * Rules.DRAGON_TAIL_TIME / absf(d.tail_span)
					f.dodge = eta <= Rules.DRAGON_BOT_TAIL_DODGE_AT
				return
	for g: Dictionary in d.fire:
		var c := Vector2(float(g["x"]), float(g["z"]))
		if p.distance_to(c) < Rules.DRAGON_FIRE_RADIUS + r + 0.6:
			f.move = (p - c).normalized()
	var sea := sim.hazard as CloudSea
	if sea != null and d.act == DragonBoss.Act.PUFF_WINDUP and sea.cloud_under(p) == d.puff_k and d.puff_k > 0:
		f.move = -p.normalized()
	_dragon_bolts(me, d, p, r, f)
	if not golf and p.length() > rim - EDGE_MARGIN * 1.5 and f.move.dot(p) > 0.0:
		f.move = (f.move - p.normalized()).normalized()


func _dragon_bolts(me: Fighter, d: DragonBoss, p: Vector2, r: float, f: InputFrame) -> void:
	var soonest := INF
	var dir := Vector2.ZERO
	var serial := -1
	for i in Rules.DRAGON_BOLT_MAX:
		if d.bolt_kind[i] != DragonBoss.Bolt.FLYING:
			continue
		var q := d.bolt_pos[i] - p
		var v := d.bolt_vel[i]
		var vv := v.length_squared()
		var tc := -q.dot(v) / maxf(vv, 0.01)
		if tc < 0.0 or tc > 1.5:
			continue
		var reach := Rules.DRAGON_BOLT_RADIUS + r + 0.2
		var miss := (q + v * tc).length()
		if miss > reach:
			continue
		var eta := tc - sqrt(maxf(0.0, reach * reach - miss * miss)) / sqrt(maxf(vv, 0.01))
		if eta < soonest:
			soonest = eta
			dir = v.normalized()
			serial = d.bolt_serial[i]
	if serial < 0:
		return
	if not _shot_plans.has(serial):
		if _shot_plans.size() > 64:
			_shot_plans.clear()
		_shot_plans[serial] = _rng.randf() < Rules.DRAGON_BOT_PARRY_CHANCE
	if bool(_shot_plans[serial]):
		f.aim = -dir
		if soonest <= Rules.DRAGON_BOT_PARRY_AT and me.parry_cooldown <= 0.0:
			f.parry = true
			f.swing = false
			f.move = Vector2.ZERO
		return
	var aside := Vector2(-dir.y, dir.x)
	if aside.dot(p) > 0.0:
		aside = -aside
	f.move = aside
	if soonest < AI_SHOT_DODGE and me.dodge_cooldown <= 0.0:
		f.dodge = true


static func _ring_coming(p: Vector2, boar: BoarBoss) -> Vector2:
	for g: Dictionary in boar.rings:
		if float(g["wait"]) > 0.0:
			continue
		var c := Vector2(float(g["x"]), float(g["z"]))
		var gap := p.distance_to(c) - float(g["r"]) - Rules.BOAR_RING_HALF
		if gap > 0.0 and gap < Rules.BOAR_RING_SPEED * Rules.BOAR_BOT_RING_LEAD:
			return c
	return Vector2.ZERO


## Which way to step to be clear of a mud glob's landing spot or a Mud
## puddle (ZERO if clear of them all).
static func _mud_away(p: Vector2, r: float, boar: BoarBoss) -> Vector2:
	for g: Dictionary in boar.globs:
		var at := Vector2(float(g["tx"]), float(g["tz"]))
		if p.distance_to(at) < Rules.BOAR_MUD_HIT_RADIUS + r + 0.6:
			return (p - at).normalized() if p.distance_to(at) > 0.05 else Vector2.RIGHT
	for m: Dictionary in boar.mud:
		var at := Vector2(float(m["x"]), float(m["z"]))
		if p.distance_to(at) < Rules.BOAR_MUD_RADIUS:
			return (p - at).normalized() if p.distance_to(at) > 0.05 else Vector2.RIGHT
	return Vector2.ZERO


## Which way to step out of the boar's charge lane (a unit vector), or ZERO if
## clear of it. The lane runs from the boar to where the charge ends; beyond
## that end (behind the stump it will hit) is safe.
## The centre of a Quake ring about to reach p (ZERO if none is).
func _out_of_lane(p: Vector2, r: float, boar: BoarBoss, arena_radius: float) -> Vector2:
	if not boar.has_lane():
		return Vector2.ZERO
	var dir := boar.facing
	var start := Vector2(boar.pos.x, boar.pos.z) - dir * Rules.BOAR_HALF_LENGTH
	var length := (boar.lane_end - start).dot(dir) + Rules.BOAR_HALF_LENGTH
	var along := (p - start).dot(dir)
	if along < -r or along > length + r:
		return Vector2.ZERO
	var side := dir.cross(p - start)
	if absf(side) >= Rules.BOAR_HALF_WIDTH + r + Rules.BOAR_BOT_LANE_CLEAR:
		return Vector2.ZERO
	var out := Vector2(-dir.y, dir.x) * (1.0 if side >= 0.0 else -1.0)
	if (p + out * 2.5).length() > arena_radius - EDGE_MARGIN:
		out = -out  # that side runs off the edge: the other one
	return out


## Where to stand so a charge from bp ends against a stump: just behind the
## nearest standing stump, on its far side from the boar. Here, if none.
func _bait_spot(p: Vector2, r: float, bp: Vector2, sim: RoundSim) -> Vector2:
	var shrine := sim.hazard as GroveShrine
	if shrine == null:
		return p
	var best := p
	var best_d := INF
	for s: Vector2 in shrine.stump_spots():
		var away := s - bp
		if away.length() < Rules.BOAR_BOT_RUN_UP:
			continue  # too near the boar: its charge would only bump it
		var spot := s + away.normalized() * (Rules.STUMP_RADIUS + r + Rules.BOAR_BAIT_GAP)
		if spot.length() > sim.arena_radius - EDGE_MARGIN * 1.5:
			continue
		var d := p.distance_to(spot)
		if d < best_d:
			best_d = d
			best = spot
	return best


func _golf_fu(me: Fighter, course: GolfFu, f: InputFrame) -> void:
	var own_ball := course.ball_for(me.id)
	if own_ball == null or course.holed:
		return
	var ball := Vector2(own_ball.pos.x, own_ball.pos.z)
	var at := Vector2(me.pos.x, me.pos.z)
	var cup: Vector2 = course.layout()["cup"]
	var goal := cup
	for waypoint: Vector2 in course.layout()["route"]:
		if ball.x < waypoint.x - 0.7:
			goal = waypoint
			break
	var shot := ball.direction_to(goal)
	# Against a rail there is no room to stand behind the ball for a shot away
	# from it: bank it into the rail instead, so it comes off toward the middle.
	var room := Rules.GOLF_FU_HALF - Vector2.ONE * (me.stat("radius") + 0.1)
	var stand := ball - shot * 1.2
	if absf(stand.y) > room.y:
		shot = Vector2(1.0 if goal.x >= ball.x else -1.0, signf(ball.y) * 0.6).normalized()
	elif absf(stand.x) > room.x:
		shot = Vector2(signf(ball.x) * 0.6, 1.0 if goal.y >= ball.y else -1.0).normalized()
	var to_ball := ball - at
	var half_arc := deg_to_rad(Rules.SWING_ARC_DEG * me.mod("swing_arc") * 0.5)
	var aligned := absf(shot.angle_to(to_ball)) < half_arc - 0.04
	var settled := own_ball.vel.length_squared() < 0.5
	if aligned and to_ball.length() < me.stat("reach") + Rules.GONG_BALL_RADIUS - 0.12 and settled:
		f.aim = shot
		var putting := ball.distance_to(cup) < 3.2 and goal == cup
		# Uphill (the highest ground on the way above the ball) needs a harder shot.
		var climb := 0.0
		for k in 6:
			var on_way := ball.lerp(goal, (k + 1) / 6.0)
			climb = maxf(climb, course.ground_height(Vector3(on_way.x, 0, on_way.y)) - course.ground_height(own_ball.pos))
		# Softer for a short or downhill shot, so it does not run past the cup into the far rail.
		var drop := course.ground_height(own_ball.pos) - course.ground_height(Vector3(goal.x, 0, goal.y))
		var power := clampf(ball.distance_to(goal) / 24.0, 0.3, 0.67) + clampf(climb * 0.2, 0.0, 0.31) \
			- clampf(drop * 0.06, 0.0, 0.2)
		# Never let go at the halfway mark: that fires the projectile instead.
		var clear := _projectile_margin(me)
		if absf(power - Rules.PROJECTILE_CHARGE) < clear:
			power = Rules.PROJECTILE_CHARGE + (clear if power >= Rules.PROJECTILE_CHARGE else -clear)
		if me.state == Fighter.State.CHARGING:
			f.swing = me.charge < power and not putting
		else:
			# A fresh press each time: let go for a tick after anything else.
			f.swing = me.state == Fighter.State.NORMAL and not _golf_swing_held
		_golf_swing_held = f.swing
		return
	_golf_swing_held = false
	var behind := ball - shot * 1.5
	if to_ball.dot(shot) < 0.1 and to_ball.length() < 2.8:
		var across := Vector2(-shot.y, shot.x)
		behind += across * (1.55 if across.dot(at - ball) >= 0.0 else -1.55)
	behind = behind.clamp(-room, room)
	f.move = at.direction_to(behind)
	f.aim = shot


## Gongball: the teammate nearest the ball goes for it, approaching from the
## side that gives a shot at the other gong. The others scrap with an opponent
## close by, or else guard the way from the ball to their own gong. Everyone
## keeps off the sidelines.
func _gong_golf(sim: RoundSim, me: Fighter, pitch: GongGolf, team: int, f: InputFrame) -> void:
	if me.state != Fighter.State.NORMAL and me.state != Fighter.State.CHARGING:
		return
	var at := Vector2(me.pos.x, me.pos.z)
	if pitch.live_ball() == null:
		var home: Vector3 = pitch.kickoff_spots.get(me.id, GongGolf.respawn_spot(team))
		if at.distance_to(Vector2(home.x, home.z)) > 0.5:
			f.move = at.direction_to(Vector2(home.x, home.z))
		return
	var ball := Vector2(pitch.ball.pos.x, pitch.ball.pos.z)
	var chaser := true
	var my_distance := at.distance_squared_to(ball)
	var foe: Fighter = null
	for oid: int in sim.fighters:
		var o: Fighter = sim.fighters[oid]
		if o == me or not o.is_in():
			continue
		var there := Vector2(o.pos.x, o.pos.z)
		if sim.is_ally(me, o):
			if there.distance_squared_to(ball) < my_distance - 0.01:
				chaser = false
		elif not o.is_hidden() and at.distance_to(there) < GONG_SCRAP_RANGE \
				and (foe == null or at.distance_squared_to(there) < at.distance_squared_to(Vector2(foe.pos.x, foe.pos.z))):
			foe = o
	if not chaser:
		if foe != null:
			think(me, [{"pos": foe.pos, "state": foe.state}], sim.arena_radius, f, pitch)
			return
		var own := Vector2(GongGolf.own_gong_x(team), 0.0)
		var guard := _on_pitch(own.lerp(ball, GONG_GUARD_SHARE), me)
		if at.distance_to(guard) > 0.6:
			f.move = at.direction_to(guard)
		f.aim = at.direction_to(ball)
		return
	var goal := Vector2(-GongGolf.own_gong_x(team), _gong_lane)
	var shot := ball.direction_to(goal)
	var to_ball := ball - at
	var in_reach := to_ball.length() < me.stat("reach") + Rules.GONG_BALL_RADIUS - 0.15
	# In reach with the gong not behind it: swing, aimed as near the gong as the
	# swing's arc still reaches the ball (from a corner that is a cross, not a shot).
	var half_arc := deg_to_rad(Rules.SWING_ARC_DEG * me.mod("swing_arc") * 0.5) - 0.1
	var off := to_ball.angle_to(shot)
	var edge := Rules.GONG_FIELD_HALF - Vector2.ONE * GONG_EDGE_BALL
	var stuck := absf(ball.x) > edge.x or absf(ball.y) > edge.y  # nobody gets behind a ball on the rail
	if in_reach and pitch.ball.pos.y < Rules.SWING_MAX_HEIGHT_DIFF and absf(off) < (GONG_EDGE_ANGLE if stuck else GONG_SHOT_ANGLE):
		if me.state == Fighter.State.NORMAL:
			_gong_release = _rng.randf_range(maxf(0.58, Rules.PROJECTILE_CHARGE + _projectile_margin(me)), 0.88)
			_gong_lane = _rng.randf_range(-0.7, 0.7) * Rules.GONG_GOAL_HALF_WIDTH
		f.aim = to_ball.normalized().rotated(clampf(off, -half_arc, half_arc))
		f.swing = me.state != Fighter.State.CHARGING or me.charge < _gong_release
		return
	var behind := ball - shot * 1.65
	if to_ball.dot(shot) < 0.15 and to_ball.length() < 3.2:
		var across := Vector2(-shot.y, shot.x)
		behind += across * (1.7 if across.dot(at - ball) >= 0.0 else -1.7)
	f.move = at.direction_to(_on_pitch(behind, me))
	f.aim = to_ball.normalized()


## The spot, moved onto the pitch clear of the walls and the sidelines.
func _on_pitch(spot: Vector2, me: Fighter) -> Vector2:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * (me.stat("radius") + GONG_SIDELINE_MARGIN)
	return spot.clamp(-half, half)


## Vanished in its Hair Clone: slip round to the far side of the opponent
## nearest the decoy, and reappear (so the decoy spins) as soon as that
## opponent stands within the decoy's spin, or when it is in place behind them.
func _while_hidden(me: Fighter, targets: Array, arena_radius: float, f: InputFrame) -> void:
	var decoy := Vector2(me.vanish_at.x, me.vanish_at.z)
	var best := INF
	var target := Vector2.ZERO
	for t: Dictionary in targets:
		var st := int(t["state"])
		if st == Fighter.State.FALLING or st == Fighter.State.OUT:
			continue
		var p: Vector3 = t["pos"]
		var d := Vector2(p.x, p.z).distance_to(decoy)
		if d < best:
			best = d
			target = Vector2(p.x, p.z)
	if best == INF:
		return
	var away := target - decoy
	var behind := target + (away.normalized() if away.length() > 0.01 else Vector2(1, 0)) * me.stat("reach") * 0.8
	if behind.length() > arena_radius - EDGE_MARGIN:
		behind = behind.normalized() * (arena_radius - EDGE_MARGIN)
	var me2 := Vector2(me.pos.x, me.pos.z)
	if me2.distance_to(behind) > 0.3:
		f.move = (behind - me2).normalized()
	if me2.distance_to(target) > 0.01:
		f.aim = (target - me2).normalized()
	var spin_reach := me.sig_value("range")
	var early := me.state_time >= me.sig_value("min_time")
	if early and (best < spin_reach or me2.distance_to(behind) < 0.5):
		f.signature = true


## The Light archetype's Signatures, each used where it works best (for these
## four animals this replaces the plain "an opponent is close" chance above).
## to: from me to the nearest opponent.
func _light_signature(me: Fighter, to: Vector2, arena_radius: float, f: InputFrame) -> void:
	var d := to.length()
	if me.is_gliding():
		# Umbrella Glide: float over them (back over the Arena first) and drop
		# for the whack once right above them.
		var at := Vector2(me.pos.x, me.pos.z)
		if at.length() > arena_radius - EDGE_MARGIN:
			f.move = -at.normalized()
		elif d < 0.9 and me.state_time >= me.sig_value("min_time"):
			f.signature = true
		return
	var want := false
	match me.animal:
		"rabbit":
			want = d > 1.2 and d < LIGHT_SIG_FAR  # Power Chord: tunnel over and pop up beside them
		"mouse":
			want = d < 2.0  # Cheesy Scurry: cheese right under them, then slip through
		"frog":
			want = d > 1.5 and d < float(Rules.signature("frog")["range"])  # Ping-Pong Smash: lash them in from range
		"duck":
			want = d > 2.0 and d < 5.0  # Umbrella Glide: float over onto them
		_:
			return
	f.signature = me.can_signature() and want and _rng.randf() < SIG_CHANCE * LIGHT_SIG_KEEN
	if f.signature:
		f.swing = false


## Tig-Hu, Lady Lotus and Roo-Roo pick their own moment for their Signature,
## in place of the plain "now and then when close" above. Bounce Bounce Pounce:
## not from near the edge nor at an opponent right on top of it, and mid-chain
## each hop steers at the opponent but turns back in near the edge. Lotus
## Dance: as an opponent close by charges its swing (it turns the swing back,
## like a Parry). Pouch Punch: only with an opponent in jabbing range.
func _medium_signature(me: Fighter, to: Vector2, target_state: int, arena_radius: float, f: InputFrame) -> void:
	var at := Vector2(me.pos.x, me.pos.z)
	match me.sig_kind():
		"bounce":
			if me.state == Fighter.State.SIGNATURE:
				if at.length() > arena_radius - BOUNCE_EDGE:
					f.aim = (f.aim - at.normalized() * 2.0).normalized()
				return
			if at.length() > arena_radius - BOUNCE_EDGE or to.length() < BOUNCE_MIN:
				f.signature = false
		"dance":
			f.signature = me.can_signature() and target_state == Fighter.State.CHARGING \
				and to.length() < me.stat("reach") + 1.5 and _rng.randf() < DANCE_CHANCE
			if f.signature:
				f.swing = false
				f.parry = false
		"flurry":
			if to.length() > FLURRY_RANGE:
				f.signature = false


## How far from half charge (in charge) a release must be to stay a Swing, not
## the projectile (Rules.projectile_ready), with a tick to spare.
func _projectile_margin(me: Fighter) -> float:
	var time := me.stat("charge_time")
	return (Rules.PROJECTILE_WINDOW + Rules.DT) / time if time > 0.0 else 0.1
