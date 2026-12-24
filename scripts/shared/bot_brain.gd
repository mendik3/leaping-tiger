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
const TWIST_AVOID_WEIGHT := 3.0  ## how hard Twists.bot_avoid() steers (a Firecracker String's lane)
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
const FLURRY_RANGE := 2.6      ## Pouch Punch without a bound: only with an opponent this close
const BOUND_LAND_REACH := 1.4  ## Pouch Punch: bounds only if it would land this close to the opponent
const BOUND_EDGE_MARGIN := 1.2 ## and never toward a landing or step-in this close to the edge
## Golf-Fu's winding holes: a shot aims at the furthest point along the path
## (up to Rules.GOLF_FU_BOT_SIGHT m on) that the ball reaches straight with
## GOLF_FU_LINE_ROOM m to spare past its own radius; walking, a bot keeps
## GOLF_FU_RAIL_ROOM m past its radius off the rails and, where the straight
## way crosses the void, heads GOLF_FU_WALK_LEAD m on along the path.
const GOLF_FU_LINE_ROOM := 0.35
const GOLF_FU_RAIL_ROOM := 0.35
const GOLF_FU_WALK_LEAD := 3.0
const GOLF_FU_PIECE_REACH := 2.0  ## m off a floor piece's side still walked to along it
## Within GOLF_FU_GREEN m of the cup, aiming straight at it, a bot strikes
## just hard enough for the ball to reach it at GOLF_FU_ARRIVE of the speed
## that still drops (Rules.GOLF_FU_CUP_SPEED), never below GOLF_FU_MIN_SWING.
const GOLF_FU_GREEN := 12.0
const GOLF_FU_ARRIVE := 0.35
## The softest Swing a Golf-Fu bot plays (Rules.GOLF_FU_BOT_MIN_SWING).
## Where even that would run past too fast to drop (_golf_swing_too_fast:
## some animals' softest Swing is harder), a bot taps the ball on instead
## (its Combo's first hit), a short roll at a time.
const GOLF_FU_MIN_SWING := Rules.GOLF_FU_BOT_MIN_SWING
## A winding hole's sight ending this near the cup (m) is played at the cup.
const GOLF_FU_CUP_SNAP := 3.5
## A timed shot put off is called off if its ball moves this far (m) meanwhile.
const GOLF_FU_DEFER_MOVED := 0.3
## On a skid (GolfFu.grip), a bot walking where it could not stop before
## the edge (its stopping distance plus this many m) walks back instead.
const GOLF_FU_BRAKE_ROOM := 0.4
## The least ball drag (per s) a Golf-Fu bot reckons a shot's roll with.
const GOLF_FU_DRAG_MIN := 0.5
## A family's aim this far (rad) inside the edge of a bot's Swing arc counts
## as reachable from where it stands.
const GOLF_FU_ARC_MARGIN := 0.15
## A fight on the way: it follows its rival to this share of its reach, swings
## only at one within this height (m) of it and this far inside its reach.
const GOLF_FU_FIGHT_KEEP := 0.8
const GOLF_FU_FIGHT_HEIGHT := 0.5
const GOLF_FU_FIGHT_INSIDE := 0.2
## How far along a bank shot (off the rail by the ball) a bot looks for a
## pond or a rail-less edge before playing it.
const GOLF_FU_BANK_LOOK := 18.0
## A steep bank (that much along per 1 into the rail) for a ball in the lane of a pond.
const GOLF_FU_STEEP_BANK := 0.3
## Where a bot stands for a shot: GOLF_FU_STAND m from the ball, straight behind
## it or, if that spot is off the floor or in a Bumper, Slider or raised Riser,
## turned off the line by one of GOLF_FU_STAND_TURNS (rad; a Swing sends the
## ball along the bot's facing, so anywhere in its arc will do).
const GOLF_FU_STAND := 1.5
const GOLF_FU_STAND_TURNS: Array[float] = [0.0, 0.45, -0.45, 0.8, -0.8]
## With nowhere to stand for its shot, a bot plays the shot turned by the first
## of GOLF_FU_FREE_TURNS (rad) it has room for, on a winding hole only one
## with GOLF_FU_FREE_LOOK m of fairway ahead.
const GOLF_FU_FREE_TURNS: Array[float] = [0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0]
const GOLF_FU_FREE_LOOK := 4.0
## A tap (a Combo hit) sends the ball straight away from the bot, so a bot taps
## only with the ball within this angle (rad) of the shot's line.
const GOLF_FU_TAP_LINE := 0.12
## and lines up for one from this far (m) straight behind the ball.
const GOLF_FU_TAP_STAND := 1.0
## Walking, a bot steps round a solid this far (m) past its radius.
const GOLF_FU_SOLID_ROOM := 0.25
## No-progress watchdog: each time the ball spends GOLF_FU_STUCK_TIME s at
## rest with the bot within GOLF_FU_STUCK_NEAR m of it, without having come to
## rest GOLF_FU_STUCK_GAIN m (or, close in, 30% of the way) nearer the cup
## (along the path), the bot moves on to its next plan, 1 and 2 by turns until it
## gets nearer: 1 goes the other way round solids and turns each shot's final
## line (banks too) by up to GOLF_FU_STUCK_TURN rad (seeded); 2 is the last
## resort, which always plays the ball: Swings at the centreline
## GOLF_FU_RESCUE_LEAD m on along the path (the cup once nearer), from
## wherever the bot reaches the ball, aimed as near that line as its arc
## allows.
const GOLF_FU_STUCK_TIME := 12.0
const GOLF_FU_STUCK_GAIN := 1.0
const GOLF_FU_STUCK_NEAR := 6.0
## Kept further from its resting ball (walking round a striker's sweep for
## ever), the time counts this much.
const GOLF_FU_STUCK_FAR_RATE := 0.4
const GOLF_FU_STUCK_TURN := 0.5
const GOLF_FU_RESCUE_LEAD := 6.0
## Walking, a bot that has not got GOLF_FU_UNSTICK_MOVE m anywhere in
## GOLF_FU_UNSTICK_TIME s sprints and Dodges on (_golf_unstick).
const GOLF_FU_UNSTICK_TIME := 1.5
const GOLF_FU_UNSTICK_MOVE := 1.0
const BOUND_KEEN := 4.0        ## its chance per tick, in SIG_CHANCEs, while a bound would land in jabbing range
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
const GONG_DRIBBLE_FROM := 15.0  ## a bot this far or more from the gong it attacks dribbles the ball on (Parry held)
const GONG_DRIBBLE_CLEAR := 4.0  ## when no opponent is this close to the ball
const GONG_DRIBBLE_LINED := 0.7  ## and walks up to take it only from behind it (cos of the angle to the gong)
const GONG_TRAP_LEAD := 0.12     ## presses the dribble button this long (s) before a ball coming in reaches it
const GONG_TRAP_KEEN := 0.12     ## chance each tick in that lead it does press (so not every ball is trapped)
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
## ("swings"), to practise Parries and Dodges against, or firing its projectile
## at them on a steady rhythm ("shoots"), to practise sending it back.
var mode: String = "fights"

## How keen the bot is on Flash Cuts (0 never; 1 normal), so a difficulty
## setting can scale them.
var cut_keen: float = 1.0

## How much the bot heeds a running Twist's danger (Twists.bot_avoid: 1 fully,
## 0 not at all), so a difficulty setting can make an easy bot only partly
## dodge it (docs/bot-difficulty.md).
var twist_heed: float = 1.0
## This tick's step out of the running Twist's way, set by think_in_sim.
var _twist_away: Vector2 = Vector2.ZERO

var _hold: float = 0.0  ## seconds left to keep charging the current swing
var _rest: float = 0.0  ## a "swings" or "shoots" dummy: seconds until it may swing or fire again
var _combo_left: float = 0.0  ## seconds left of tapping out a Combo (glossary: Combo)
var _combo_tick: int = 0
var _gong_release := 0.72
var _gong_lane := 0.0
var _rng := RandomNumberGenerator.new()
## Golf-Fu: a Swing is pressed for a counted number of ticks, not until the
## fighter shows the charge: its inputs reach the fighter a few ticks late in
## a real match (Room and ClientLink input delay), and a press let go as soon
## as the fighter still looks unready is a tap (a Combo hit). Ticks left to
## hold Swing, ticks held so far, ticks left to wait after letting go (until
## the fighter has caught up), and whether this Swing is at a rival (its id;
## 0: its ball).
var _golf_hold := 0
var _golf_held := 0
var _golf_cool := 0
var _golf_fight := 0
## Golf-Fu: ticks left to wait before pressing a timed shot, and the ticks it
## will then hold Swing for (_golf_press's `lead`).
var _golf_defer := 0
var _golf_pending := 0
## Golf-Fu: where its ball rested when a timed shot was put off.
var _golf_defer_ball := Vector2.ZERO
## Golf-Fu: the course clock before which it starts no fight (Rules.GOLF_FU_BOT_FIGHT_REST).
var _golf_fight_after := 0.0
## Golf-Fu's winding holes: the hole and ball spot the last aim was worked
## out for, and that aim (GolfFu.sight_ahead is dear; a ball at rest keeps it).
var _golf_aim_hole := ""
var _golf_aim_from := Vector2.INF
var _golf_aim := Vector2.ZERO
## Golf-Fu: the line a gimmick family turned this rest spot's shot onto, when
## the ball was outside the bot's arc for it (ZERO: none): it lines up anew.
var _golf_said_aim := Vector2.ZERO
## Golf-Fu's no-progress watchdog: the ball's best distance to the cup on this
## hole, the hole's clock last tick (it starts over on a hole played again),
## seconds the ball has rested since it last got nearer or the plan changed,
## the plan the bot is on (0: as usual, 1 and 2 fresh ones; GOLF_FU_STUCK_TIME)
## and this rest spot's turn of the line.
var _golf_best := INF
var _golf_clock := 0.0
var _golf_idle := 0.0
var _golf_stuck := 0
var _golf_turn := 0.0
## Golf-Fu: where the bot was walking from, and since when (_golf_unstick).
var _golf_walk_from := Vector2.INF
var _golf_walk_since := 0.0
## Golf-Fu: the aim of the Swing being held, kept to as planned even if the
## bot slips out of line mid-charge.
var _golf_charge_aim := Vector2.ZERO
## Golf-Fu: the solid (its index in GolfFu.solids()) the bot is walking round,
## and which way (+1 or -1: the turn off the straight way), so it keeps to one
## side of it while its goal lies right behind it (-1: none).
var _golf_detour := -1
var _golf_detour_turn := 1.0
## Golf-Fu: the other fighters' spots (x, z) this tick, for the gimmick
## families' say on where bots go (GolfFu.bot_keep_off), and the fighters
## themselves (in), for a fight on the way.
var _golf_rivals: Array = []
var _golf_rival_fighters: Array = []
## Golf-Fu: the last shot a family held asked the bot to wait standing still.
var _golf_hold_still := false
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
## Against the Marionette Nian: how a String jerk near this bot is met: -1 not
## yet decided (none near), else 0 to step out of it or 1 to stand and Parry
## it, pressed _nian_jerk_lead s before it lands.
var _nian_jerk_plan: int = -1
var _nian_jerk_lead: float = 0.0
## The chip shot (its serial) this bot last planned for, and whether it Parries
## it back; whether it disarms the coming club with a Parry.
var _octo_chip: int = -1
var _octo_chip_parry: bool = false
var _octo_parry: bool = false
## How far off a bot's Club clash timing is (a spread in s; skill: lower is
## better). Rules.OCTOPUS_BOT_CLASH_ERROR by default.
var clash_error: float = Rules.OCTOPUS_BOT_CLASH_ERROR


## Difficulty (Rules.BOT_LEVEL_NAMES, docs/bot-difficulty.md): how this bot
## plays a Brawl (Rules.BOT_LEVELS). An unknown name plays as
## Rules.BOT_DEFAULT_LEVEL. Boss Rush, Gongball and Training's dummies keep
## their own bots, whatever the level; Golf-Fu's plays every level the same
## way, only fighting more or less and seeing shots shorter or longer
## (Rules.GOLF_FU_BOT_LEVELS).
var level: String = Rules.BOT_DEFAULT_LEVEL
## Tuning runs only (tools/balance_sim.gd, "normal+react=0.3"): level numbers
## to play by instead of the table's.
var tune: Dictionary = {}

# The Brawl's state (docs/bot-difficulty.md). Its dice come from _brng, seeded
# from the same seed without a draw from _rng, so the tuned Boss Rush, Golf-Fu
# and Gongball bots (which use _rng) play exactly as they did.
var _brng := RandomNumberGenerator.new()
var _tick: int = 0                 ## thinks so far: one a tick
## What it sees of each opponent (by id), a reaction delay behind: their
## states and charges, newest first; how many ticks behind it sees them
## (_seen_lag, easing toward _seen_lag_to one tick at a time so its view never
## runs backwards); the state it sees and the tick it saw that state begin.
var _seen_hist: Dictionary = {}
var _seen_lag: Dictionary = {}
var _seen_lag_to: Dictionary = {}
var _seen_state: Dictionary = {}
var _seen_since: Dictionary = {}
## Opponent id -> the tick its charge became a threat to this bot (charging,
## within its reach plus this bot's radius plus Rules.BOT_THREAT_SLACK, while
## this bot was free to act): no Parry, Dodge or Flash Cut sooner than
## Rules.BOT_REACT_FLOOR after it.
var _threat_from: Dictionary = {}
## Its answer to the threat it last saw: from which opponent, that charge's
## start (the tick it saw it), what it does (Answer), its timing error (s),
## and the tick it pressed (-1: not yet).
enum Answer { NONE, IGNORE, PARRY, DODGE, BACK, TRADE, DANCE }
var _ans_for: int = 0
var _ans_since: int = -1
var _ans: int = Answer.NONE
var _ans_err: float = 0.0
var _ans_pressed: int = -1
var _t_land: float = INF  ## s until the threat's hit lands, as it reads it (INF: none)
## Projectiles at it: shot id -> [tick first seen, ticks until noticed, Answer, error].
var _shot_answers: Dictionary = {}
var _shot_t: float = INF  ## s until the nearest answered shot arrives
var _shot_side: Vector2 = Vector2.ZERO  ## which way to step out of its line
## Its own attack: what it is doing (Plan: a charge it holds, or COMBO,
## walking in to tap out a Combo), the charge it means to let go at,
## whether this one is a whiff on purpose, and the tick it began.
enum Plan { NONE, SWING, QUICK, SHOT, CUT, COMBO }
var _plan: int = Plan.NONE
var _plan_charge: float = 1.0
var _plan_whiff: bool = false
var _plan_since: int = 0
## Its inputs reach the fighter a few ticks late in a real match (Room and
## ClientLink input delay): what it last let go of (After) and when, so it
## keeps to it until the fighter has caught up, and the Ledge climb's
## press/release, kept by itself.
enum After { NONE, RELEASE, CUT }
var _after: int = After.NONE
var _after_tick: int = -100
var _ledge_press: bool = false
var _next_choice: int = 0  ## the tick it next chooses what to do
var _target_id: int = 0
## The opening (opponent, the tick it saw it begin) it last rolled for, and
## whether it takes it; the same for holding through an opponent's Parry.
var _open_for: int = 0
var _open_since: int = -1
var _open_take: bool = false
var _bait_since: int = -1
var _bait_hold: bool = false
var _strafe_sign: float = 1.0
var _strafe_until: int = 0
## Danger it has seen, newest first: [Hazard.bot_avoid(), the Twists' danger];
## it steers by the entry a reaction delay old.
var _danger: Array = []
var _kb_at: int = -1      ## the tick its current Knockback began (-1: none)
var _kb_delay: int = 0    ## ticks before it reacts to it
var _b_combo_left: float = 0.0  ## seconds left of tapping out a Combo
var _b_combo_tick: int = 0
## Set by think_in_sim for the Brawl: the opponents' projectiles ([id, at,
## velocity]), the Coconut Storm's drops ([x, z, s until it lands]), the
## Golden Peach (INF: none), a Gong of Fury on, and this bot's Stocks left.
var _shots: Array = []
var _drops: Array = []
var _peach: Vector2 = Vector2.INF
var _fury: bool = false
var _my_stocks: int = 1
## Hot Bao, set by think_in_sim: whether this bot holds the bun (BaoHold:
## chasing someone to tag, or backing off during the pass lock).
enum BaoHold { NONE, CHASE, LOCKED }
var _bao_hold: int = BaoHold.NONE
## The Round (its RoundSim's instance id, a plain int) it last thought in:
## a new one starts its Brawl memory afresh.
var _round_id: int = 0
var _was_out: bool = false  ## it was out of play (rung out) last think


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
		_brng.randomize()
	else:
		_rng.seed = seed_value
		_brng.seed = hash([seed_value, "brawl"])


## Fills f for `me`. targets: [{"pos": Vector3, "state": int}, ...], the
## opponents (teammates already left out); think_in_sim adds what a player
## can see of each ("id", "charge", "reach"... see _view). hazard, if given,
## steers it clear of the arena's nasty spots (Hazard.bot_avoid). A fighting
## bot plays the Brawl at its level; Training's other dummies keep their ways.
func think(me: Fighter, targets: Array, arena_radius: float, f: InputFrame, hazard: Hazard = null) -> void:
	if mode != "fights":
		_think_classic(me, targets, arena_radius, f, hazard)
		return
	_brawl(me, targets, arena_radius, f, hazard)


## The bot as it was before the difficulty levels (tools/bench/bot_brain_frozen.gd
## keeps a copy): Boss Rush, Gongball and Training's dummies still play this
## way. targets: [{"pos": Vector3, "state": int}, ...], the opponents to
## chase (teammates already left out). hazard, if given, steers it clear of
## the arena's nasty spots (Hazard.bot_avoid).
func _think_classic(me: Fighter, targets: Array, arena_radius: float, f: InputFrame, hazard: Hazard = null) -> void:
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
	if mode == "shoots":
		_dummy_shoots(me, targets, f)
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
	if _twist_away.length_squared() > 0.0001 and twist_heed > 0.0:
		f.move = (f.move + _twist_away * TWIST_AVOID_WEIGHT * twist_heed).normalized()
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
	_medium_signature(me, to, target_state, arena_radius, f, hazard)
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


## A "shoots" dummy: it turns to the nearest opponent, walks up if they are out
## of its projectile's range and, rested, charges to the halfway mark and lets
## go. It counts the ticks it holds rather than reading its charge, so its
## inputs may reach the fighter late (Rules.NET_INPUT_DELAY) and still be on time.
func _dummy_shoots(me: Fighter, targets: Array, f: InputFrame) -> void:
	_rest = maxf(0.0, _rest - Rules.DT)
	if _hold > 0.0:
		_hold -= Rules.DT
		f.swing = _hold > 0.0
		if not f.swing:
			_rest = Rules.DUMMY_SHOT_EVERY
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
	if _hold > 0.0 or me.state != Fighter.State.NORMAL:
		return
	if best > Rules.DUMMY_SHOT_RANGE:
		f.move = to.normalized()
	elif _rest <= 0.0:
		# The press itself charges nothing; every tick held after it does.
		var ticks := roundf(Rules.PROJECTILE_CHARGE * me.stat("charge_time") / Rules.DT)
		_hold = (ticks + 0.5) * Rules.DT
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
		_golf_rivals.clear()
		_golf_rival_fighters.clear()
		for other: int in sim.fighters:
			var o: Fighter = sim.fighters[other]
			if other != id and o.is_in():
				_golf_rivals.append(Vector2(o.pos.x, o.pos.z))
				if not sim.is_ally(me, o):
					_golf_rival_fighters.append(o)  # teammates never strike each other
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
				targets.append({"pos": c["pos"], "state": Fighter.State.NORMAL, "id": int(oid)})
			continue
		# What a player sees of an opponent: where it is, what it is doing,
		# how far its Swing is charged (the glow), its size, reach and Balance.
		targets.append({"pos": o.pos, "state": o.state, "id": int(oid), "charge": o.charge,
			"charge_time": o.stat("charge_time"), "reach": o.stat("reach"), "radius": o.stat("radius"),
			"speed": o.stat("speed"), "balance": o.balance, "stocks": int(sim.stocks.get(oid, 1)),
			"animal": o.animal, "parry_window": o.parry_window(), "untouchable": o.is_untouchable(),
			"facing": o.facing, "stunned": o.is_stunned()})
	_twist_away = sim.twists.bot_avoid(Vector2(me.pos.x, me.pos.z), sim.arena_radius) if sim.twists.enabled else Vector2.ZERO
	_bao_hold = BaoHold.NONE
	if sim.twists.enabled and sim.twists.kind == "bao":
		var holder: Fighter = sim.fighters.get(sim.twists.bao_holder)
		if holder == me or (holder != null and sim.is_ally(me, holder)):
			_twist_away = Vector2.ZERO  # its own bun, or a teammate's, which it can never be passed
		if sim.twists.bao_holding(id) and sim.twists.bao_phase == Twists.BaoPhase.FUSE:
			_bao_hold = BaoHold.LOCKED if sim.twists.bao_lock > 0.0 else BaoHold.CHASE
	_shots = []
	for shot: Dictionary in sim.projectiles:
		var owner: Fighter = sim.fighters.get(int(shot["owner"]))
		if owner == null or owner == me or sim.is_ally(me, owner):
			continue
		var speed := Rules.PROJECTILE_SPEED * pow(Rules.PROJECTILE_PARRY_BOOST, int(shot["returns"]))
		_shots.append([int(shot["id"]), shot["pos"], (shot["dir"] as Vector2) * speed])
	var tw := sim.twists
	_drops = tw.drops if tw.enabled and tw.kind == "coconuts" else []
	_peach = tw.peach if tw.enabled and tw.kind == "peach" else Vector2.INF
	_fury = tw.enabled and tw.kind == "gong"
	_my_stocks = int(sim.stocks.get(id, 1))
	if sim.get_instance_id() != _round_id:
		_round_id = sim.get_instance_id()
		_new_round()
	if sim.practice:
		_think_classic(me, targets, sim.arena_radius, f, sim.hazard)  # Training's dummy fights as it always has
		return f
	think(me, targets, sim.arena_radius, f, sim.hazard)
	return f


# --- Brawl (docs/bot-difficulty.md) -----------------------------------------------

## Forgets what it saw of its opponents.
func _forget_views() -> void:
	_seen_hist.clear()
	_seen_lag.clear()
	_seen_lag_to.clear()
	_seen_state.clear()
	_seen_since.clear()
	_threat_from.clear()
	_shot_answers.clear()
	_ans = Answer.NONE
	_ans_pressed = -1


## Forgets what it saw and planned in the last Round.
func _new_round() -> void:
	_seen_hist.clear()
	_seen_lag.clear()
	_seen_lag_to.clear()
	_seen_state.clear()
	_seen_since.clear()
	_threat_from.clear()
	_shot_answers.clear()
	_danger.clear()
	_ans = Answer.NONE
	_ans_pressed = -1
	_plan = Plan.NONE
	_b_combo_left = 0.0
	_kb_at = -1
	_next_choice = _tick


## The level's numbers (Rules.BOT_LEVELS); the default level's for an unknown name.
func _lv() -> Dictionary:
	var lv: Dictionary = Rules.BOT_LEVELS.get(level, Rules.BOT_LEVELS[Rules.BOT_DEFAULT_LEVEL])
	if tune.is_empty():
		return lv
	var out := lv.duplicate()
	out.merge(tune, true)
	return out


## An animal's bot personality (Rules.BOT_PERSONAS), the all-rounder's if it has none.
static func persona(animal: String) -> Dictionary:
	return Rules.BOT_PERSONAS.get(animal, Rules.BOT_PERSONAS[Rules.BOT_PERSONA_DEFAULT])


## The fewest ticks after a threat shows that a bot may answer it.
static func floor_ticks() -> int:
	return ceili(Rules.BOT_REACT_FLOOR / Rules.DT - 0.001)


## A fresh reaction delay in ticks: the level's, give or take its jitter,
## never under the reaction floor.
func _react_ticks(lv: Dictionary) -> int:
	var s := float(lv["react"]) + _brng.randf_range(-float(lv["jitter"]), float(lv["jitter"]))
	return ceili(maxf(s, Rules.BOT_REACT_FLOOR) / Rules.DT - 0.001)


## A fighting bot in a Brawl: it sees what its opponents do a reaction delay
## late, answers a threat it reads with a Parry aimed at the moment the hit
## lands (off by its level's error), a Dodge, a step back or a quicker blow,
## takes the openings it sees, attacks in its animal's way, keeps off the edge
## and out of Hazards and Twists, and uses its Signature at a good moment.
func _brawl(me: Fighter, targets: Array, arena_radius: float, f: InputFrame, hazard: Hazard) -> void:
	if me == null or not me.is_in():
		_plan = Plan.NONE
		_b_combo_left = 0.0
		_was_out = true
		return
	if _was_out:
		_was_out = false
		_forget_views()  # back from a Ring-out: what it saw before it fell is stale
	_tick += 1
	var lv := _lv()
	var pe := persona(me.animal)
	var free := me.state == Fighter.State.NORMAL or me.state == Fighter.State.CHARGING
	var views: Array = []
	for i in targets.size():
		var tv := _view(targets[i], i)
		views.append(tv)
		_perceive(tv, lv)
		_watch_threat(me, tv, free)
	_push_danger(me, hazard)
	if me.state != Fighter.State.KNOCKBACK:
		_kb_at = -1
	if me.state == Fighter.State.LEDGE:
		_ledge_press = not _ledge_press  # Release, then press to climb (on its own clock: input delay).
		f.dodge = _ledge_press
		return
	if me.state == Fighter.State.KNOCKBACK:
		_knocked(me, arena_radius, f, lv)
		return
	if me.is_hidden():
		_while_hidden(me, targets, arena_radius, f)
		return
	var tv := _pick_target(me, views)
	if tv.is_empty():
		_plan = Plan.NONE
		f.move = _walk(me, Vector2.ZERO, arena_radius, hazard, lv, true)
		return
	var at := Vector2(me.pos.x, me.pos.z)
	var to: Vector2 = (tv["p"] as Vector2) - at
	f.aim = to.normalized() if to.length() > 0.01 else me.facing
	if me.state == Fighter.State.SIGNATURE:
		_sig_steer(me, to, arena_radius, hazard, f)
		return
	_assess(me, tv, views, lv, pe, arena_radius, hazard)
	f.move = _spacing(me, tv, views, arena_radius, hazard, lv, pe)
	if _b_combo_left > 0.0:
		# Tapping out a Combo: it commits (a Dodge, Parry or Signature would end it).
		_b_combo_left -= Rules.DT
		_b_combo_tick += 1
		f.swing = _b_combo_tick % COMBO_TAP_EVERY < 2
		if me.state == Fighter.State.COMBO and me.combo_hit >= Rules.combo_hits(me.animal):
			_b_combo_left = 0.0
			f.swing = false
		var combo_reach := float(Rules.combo_hit(me.animal, 1).get("range", 0.0))
		if to.length() < combo_reach:
			f.move = Vector2.ZERO
		return
	if not free:
		_plan = Plan.NONE
		return
	if _defend(me, views, arena_radius, hazard, f, lv):
		return
	if _bao_hold == BaoHold.LOCKED:
		_plan = Plan.NONE
		return  # it just took the Hot Bao: no tagging during the pass lock, it backs off
	_attack(me, tv, views, arena_radius, hazard, f, lv, pe)


## What a player sees of an opponent (think_in_sim fills it; a bare
## {pos, state}, as tests give, gets an all-rounder's numbers).
static func _view(t: Dictionary, i: int) -> Dictionary:
	var p: Vector3 = t["pos"]
	return {"id": int(t.get("id", -1 - i)), "p": Vector2(p.x, p.z), "y": p.y, "state": int(t["state"]),
		"charge": float(t.get("charge", 0.0)), "charge_time": float(t.get("charge_time", 0.9)),
		"reach": float(t.get("reach", 1.9)), "radius": float(t.get("radius", 0.55)),
		"speed": float(t.get("speed", 5.5)), "balance": float(t.get("balance", Rules.BALANCE_MAX)),
		"stocks": int(t.get("stocks", 1)), "animal": String(t.get("animal", "")),
		"parry_window": float(t.get("parry_window", Rules.PARRY_WINDOW)), "untouchable": bool(t.get("untouchable", false)),
		"facing": t.get("facing", Vector2.ZERO) as Vector2, "stunned": bool(t.get("stunned", false))}


## Records what it sees of an opponent this tick and moves its delayed view
## on: a change of state is noticed a fresh reaction delay after it happens.
func _perceive(tv: Dictionary, lv: Dictionary) -> void:
	var id: int = tv["id"]
	var h: Array = _seen_hist.get(id, [])
	h.push_front([int(tv["state"]), float(tv["charge"])])
	if h.size() > 45:
		h.pop_back()
	_seen_hist[id] = h
	if not _seen_lag.has(id):
		_seen_lag[id] = 0
		_seen_lag_to[id] = _react_ticks(lv)
	var lag := int(_seen_lag[id])
	var to_lag := int(_seen_lag_to[id])
	if lag < to_lag:
		lag += 1  # its view stands still a tick
	elif lag > to_lag:
		lag -= 1  # catches up a tick
	_seen_lag[id] = lag
	var st := int((h[mini(lag, h.size() - 1)] as Array)[0])
	if not _seen_state.has(id) or int(_seen_state[id]) != st:
		_seen_state[id] = st
		_seen_since[id] = _tick
		_seen_lag_to[id] = _react_ticks(lv)


## The state it sees an opponent in (a reaction delay behind).
func _seen(tv: Dictionary) -> int:
	return int(_seen_state.get(tv["id"], tv["state"]))


## Seconds since it saw that state begin, plus the delay it sees it by: how
## long the opponent has really been at it, as far as it can tell.
func _seen_for(tv: Dictionary) -> float:
	var id: int = tv["id"]
	return float(_tick - int(_seen_since.get(id, _tick)) + int(_seen_lag.get(id, 0))) * Rules.DT


## The charge it reads on an opponent now: what it saw, run on by the delay.
func _seen_charge(tv: Dictionary) -> float:
	var id: int = tv["id"]
	var h: Array = _seen_hist.get(id, [])
	if h.is_empty():
		return float(tv["charge"])
	var lag := mini(int(_seen_lag.get(id, 0)), h.size() - 1)
	var c := float((h[lag] as Array)[1])
	return minf(1.0, c + float(lag) * Rules.DT / maxf(0.1, float(tv["charge_time"])))


## The reaction clock, as tools/balance_sim.gd keeps it: an opponent
## charging within its reach plus this bot's radius plus BOT_THREAT_SLACK
## while this bot is free to act.
func _watch_threat(me: Fighter, tv: Dictionary, free: bool) -> void:
	var id: int = tv["id"]
	var d := Vector2(me.pos.x, me.pos.z).distance_to(tv["p"])
	var live := free and int(tv["state"]) == Fighter.State.CHARGING \
		and d <= float(tv["reach"]) + me.stat("radius") + Rules.BOT_THREAT_SLACK
	if live and not _threat_from.has(id):
		_threat_from[id] = _tick
	elif not live:
		_threat_from.erase(id)


## Whether a Parry, Dodge or Flash Cut now would be no quicker than the
## reaction floor after every threat that has shown.
func _may_answer(views: Array) -> bool:
	for tv: Dictionary in views:
		var id: int = tv["id"]
		if _threat_from.has(id) and _tick - int(_threat_from[id]) < floor_ticks():
			return false
	return true


## The nearest opponent still in it (sticking with the last one unless
## another is clearly nearer; a Stunned one seems nearer still, a free hit),
## or {} if none is. Holding the Hot Bao, only one it can tag: not untouchable
## or Stunned.
func _pick_target(me: Fighter, views: Array) -> Dictionary:
	var at := Vector2(me.pos.x, me.pos.z)
	var best: Dictionary = {}
	var best_d := INF
	for tv: Dictionary in views:
		var st := int(tv["state"])
		if st == Fighter.State.FALLING or st == Fighter.State.OUT:
			continue
		var stunned := bool(tv["stunned"])
		if _bao_hold != BaoHold.NONE and (stunned or bool(tv["untouchable"])):
			continue
		var d := at.distance_to(tv["p"]) - (1.0 if int(tv["id"]) == _target_id else 0.0) \
			- (Rules.BOT_STUNNED_PULL if stunned else 0.0)
		if d < best_d:
			best_d = d
			best = tv
	if not best.is_empty():
		_target_id = int(best["id"])
	return best


## Knocked about: once it has taken in where the blow sends it (a reaction
## delay), its Recovery back toward the middle if it is headed off (the
## Duck's Umbrella Glide instead, while she has it).
func _knocked(me: Fighter, arena_radius: float, f: InputFrame, lv: Dictionary) -> void:
	_plan = Plan.NONE
	_b_combo_left = 0.0
	if _kb_at < 0:
		_kb_at = _tick
		_kb_delay = _react_ticks(lv)
	if _tick - _kb_at < _kb_delay or not _headed_off(me, arena_radius):
		return
	var home := Vector2(-me.pos.x, -me.pos.z).normalized()
	if me.sig_kind() == "flap" and me.can_signature():
		f.move = home
		f.signature = true
	elif me.can_recover():
		f.move = home
		f.dodge = true


## The danger it sees this tick (Hazard.bot_avoid, the Twists' and coconut
## shadows), kept so it can steer by what it saw a reaction delay ago.
func _push_danger(me: Fighter, hazard: Hazard) -> void:
	var hz := hazard.bot_avoid(me.pos) if hazard != null else Vector2.ZERO
	var tw := _twist_away
	var at := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	for d: Array in _drops:
		var left := float(d[2])
		if left <= 0.0 or left > Rules.COCONUT_WARN:
			continue  # no shadow yet, or already down
		var away := at - Vector2(float(d[0]), float(d[1]))
		var clear := Rules.COCONUT_RADIUS + r + Rules.BOT_COCONUT_CLEAR
		if away.length() < clear:
			var dir := away.normalized() if away.length() > 0.05 else -at.normalized()
			tw += dir * (1.0 - away.length() / clear) * Rules.BOT_COCONUT_PUSH
	_danger.push_front([hz, tw])
	if _danger.size() > 30:
		_danger.pop_back()


## Which way the danger it noticed (a reaction delay ago) pushes it, weighted.
func _danger_seen(lv: Dictionary) -> Vector2:
	if _danger.is_empty():
		return Vector2.ZERO
	var lag := mini(ceili(float(lv["react"]) / Rules.DT - 0.001), _danger.size() - 1)
	var e: Array = _danger[lag]
	var heed := float(lv["heed"])
	return ((e[0] as Vector2) * Rules.BOT_AVOID_WEIGHT + (e[1] as Vector2) * Rules.BOT_TWIST_WEIGHT * twist_heed) * heed


## How far it is from the floor's edge (m), along the way out from the middle.
static func _room(p: Vector2, arena_radius: float, hazard: Hazard) -> float:
	var rim := hazard.floor_radius(p.normalized(), arena_radius) if hazard != null else arena_radius
	return rim - p.length()


## Whether a spot is on the floor with `margin` to spare.
static func _on_floor(p: Vector2, arena_radius: float, hazard: Hazard, margin: float) -> bool:
	if hazard != null:
		return hazard.on_floor(p, arena_radius, margin)
	return p.length() + margin <= arena_radius


## Whether travelling `dist` m from `from` along `dir` (a Dodge, a Flash Cut, a
## bound or a dash) stays on the floor all the way and ends well inside it.
static func path_safe(from: Vector2, dir: Vector2, dist: float, arena_radius: float, hazard: Hazard) -> bool:
	if dir.length_squared() < 0.0001:
		return false
	var d := dir.normalized()
	for k in range(1, 5):
		var p := from + d * dist * float(k) / 4.0
		if not _on_floor(p, arena_radius, hazard, Rules.BOT_TRAVEL_MARGIN if k == 4 else 0.3):
			return false
	return true


## How far its Dodge carries it (m).
static func dodge_reach(me: Fighter) -> float:
	return Rules.DODGE_SPEED * Rules.DODGE_TIME * me.mod("dodge_time")


## Reads the threats on it: any opponent's charge (or Combo, or a Signature
## strike winding up) once it has seen it, the soonest to land first, and
## decides once per threat how to answer it; and the projectiles coming at it.
func _assess(me: Fighter, target: Dictionary, views: Array, lv: Dictionary, pe: Dictionary, arena_radius: float,
		hazard: Hazard) -> void:
	var tv := target
	var t_land := INF
	for v: Dictionary in views:
		var t := _threat_time(me, v)
		if t < t_land or (t == t_land and t < INF and int(v["id"]) == _ans_for):
			t_land = t
			tv = v
	var dist := Vector2(me.pos.x, me.pos.z).distance_to(tv["p"])
	var key := _seen_since.get(tv["id"], -1) as int
	if t_land < INF and (_ans_for != int(tv["id"]) or _ans_since != key or _parry_spent(me)):
		_ans_for = int(tv["id"])
		_ans_since = key
		_ans_pressed = -1
		_ans = _choose_answer(me, tv, dist, lv, pe, arena_radius, hazard)
		_ans_err = _brng.randfn(0.0, float(lv["parry_error"])) + float(lv["parry_late"])
		if _brng.randf() < float(lv["mistake"]):
			_ans_err += _brng.randf_range(-Rules.BOT_WILD_PARRY, Rules.BOT_WILD_PARRY)  # a wild one, on purpose
	elif t_land == INF:
		_ans = Answer.NONE
	_t_land = t_land
	_assess_shots(me, lv, pe, arena_radius, hazard)


## Seconds until an opponent's blow lands on it, as it reads what it has
## seen (INF: no blow coming): a charge in or near its reach (let go at about
## BOT_PARRY_GUESS, or when it walks into reach), a Combo in reach, or a
## Signature strike winding up at it.
func _threat_time(me: Fighter, tv: Dictionary) -> float:
	if int(tv["state"]) == Fighter.State.FALLING or int(tv["state"]) == Fighter.State.OUT:
		return INF
	var r := me.stat("radius")
	var dist := Vector2(me.pos.x, me.pos.z).distance_to(tv["p"])
	match _seen(tv):
		Fighter.State.CHARGING:
			var c := _seen_charge(tv)
			var reach := float(tv["reach"]) * (Rules.SPIN_REACH_MULT if c >= Rules.FULL_CHARGE else 1.0)
			var gap := dist - reach - r
			if gap < Rules.BOT_THREAT_GAP:
				var t_reach := maxf(0.0, gap) / maxf(1.0, float(tv["speed"]) * Rules.CHARGE_MOVE_MULT)
				var t_charge := maxf(0.0, (Rules.BOT_PARRY_GUESS - c) * float(tv["charge_time"]))
				return maxf(t_reach, t_charge)
		Fighter.State.COMBO:
			if dist <= float(tv["reach"]) + r + 0.3:
				return 0.0
		Fighter.State.SIGNATURE:
			return _sig_land_time(tv, dist, r, Vector2(me.pos.x, me.pos.z))
	return INF


## Seconds until an opponent's Signature, seen under way, strikes it (INF:
## it will not): read from its Telegraph like a player would, its wind-up,
## rear-up, crouch or burrow, and which way it faces.
func _sig_land_time(tv: Dictionary, dist: float, r: float, at: Vector2) -> float:
	var s := Rules.signature(String(tv["animal"]))
	var since := _seen_for(tv)
	var facing: Vector2 = tv["facing"]
	var to_me := at - (tv["p"] as Vector2)
	var ahead := facing == Vector2.ZERO or dist < 0.1 or facing.dot(to_me / dist) > Rules.BOT_TELEGRAPH_FACING
	match String(s.get("kind", "")):
		"strike", "beam":
			var reach := float(s.get("line_range", s.get("range", 0.0)))
			if ahead and dist <= reach + r + 0.5:
				return maxf(0.0, float(s.get("windup", 0.0)) - since)
		"dash":
			var travel := float(s.get("speed", 0.0)) * float(s.get("time", 0.0))
			if ahead and dist <= travel + r:
				return maxf(0.0, dist - r) / maxf(1.0, float(s.get("speed", 1.0)))
		"flurry":
			var blows: Array = s.get("blows", [])
			if ahead and not blows.is_empty() and dist <= float(s.get("hop", 0.0)) + float((blows[0] as Dictionary)["range"]) + r:
				return maxf(0.0, float((blows[0] as Dictionary)["at"]) - since)
		"burrow":
			if dist <= Rules.BOT_TELEGRAPH_NEAR:
				return maxf(0.0, float(s.get("time", 0.0)) - since)
		"bounce":
			var t := 0.0
			for hop: Dictionary in s.get("hops", []):
				t += float(hop["time"])
				if t > since and dist <= float(hop["distance"]) + float(hop["range"]) + r:
					return t - since
	return INF


## Whether the Parry it already pressed for this threat is over and missed
## (the opponent is still charging): it may answer afresh.
func _parry_spent(me: Fighter) -> bool:
	return _ans_pressed >= 0 and me.state != Fighter.State.PARRY and me.parry_cooldown <= 0.0 \
		and float(_tick - _ans_pressed) * Rules.DT > Rules.PARRY_WINDOW + Rules.PARRY_RECOVERY


## How it answers a threat it has read: by its personality, its Balance and
## its own charge (in reach with a charge to let go, it may just hit first).
func _choose_answer(me: Fighter, tv: Dictionary, dist: float, lv: Dictionary, pe: Dictionary,
		arena_radius: float, hazard: Hazard) -> int:
	if _brng.randf() > float(lv["read"]):
		return Answer.IGNORE
	var parry := float(pe["parry"])
	var dodge := float(pe["dodge"])
	var back := float(pe["back"])
	var trade := maxf(0.1, 1.0 - parry - dodge - back)
	if me.balance < Rules.BOT_LOW_BALANCE:
		trade *= Rules.BOT_LOW_TRADE
		back *= Rules.BOT_LOW_BACK
	if me.state == Fighter.State.CHARGING and _releasable(me) and dist <= _my_reach(me) + float(tv["radius"]):
		trade *= Rules.BOT_CHARGED_TRADE
	if me.dodge_cooldown > 0.0 or _dodge_dir(me, tv["p"], arena_radius, hazard) == Vector2.ZERO:
		dodge = 0.0
	# Lady Lotus meets a blow with her Lotus Dance when she has it (it turns the blow back, like a Parry).
	var dance := float(pe["sig"]) * Rules.BOT_DANCE_KEEN if me.sig_kind() == "dance" and me.can_signature() else 0.0
	var roll := _brng.randf() * (parry + dodge + back + trade + dance)
	if roll < dance:
		return Answer.DANCE
	roll -= dance
	if roll < parry:
		return Answer.PARRY
	if roll < parry + dodge:
		return Answer.DODGE
	if roll < parry + dodge + back:
		return Answer.BACK
	return Answer.TRADE


## Projectiles flying at it: each is noticed a reaction delay after it shows,
## then (if it reads it) Parried as it arrives (off by its error) or stepped
## out of the way of.
func _assess_shots(me: Fighter, lv: Dictionary, pe: Dictionary, arena_radius: float, hazard: Hazard) -> void:
	var at := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	var kept := {}
	_shot_t = INF
	_shot_side = Vector2.ZERO
	for shot: Array in _shots:
		var id := int(shot[0])
		var vel: Vector2 = shot[2]
		var speed := vel.length()
		if speed < 0.1:
			continue
		var dir := vel / speed
		var rel := at - (shot[1] as Vector2)
		var along := rel.dot(dir)
		var side := Vector2(-dir.y, dir.x)
		var across := rel.dot(side)
		if along <= 0.0 or absf(across) > r + Rules.PROJECTILE_RADIUS + 0.2:
			continue
		var plan: Array = _shot_answers.get(id, [_tick, _react_ticks(lv), -1, 0.0])
		kept[id] = plan
		if _tick - int(plan[0]) < int(plan[1]):
			continue  # not noticed yet
		if int(plan[2]) < 0:
			var parry := float(pe["parry"]) + Rules.BOT_SHOT_PARRY_KEEN
			plan[2] = Answer.IGNORE if _brng.randf() > float(lv["read"]) \
				else (Answer.PARRY if _brng.randf() < parry / (parry + float(pe["dodge"]) + float(pe["back"])) else Answer.BACK)
			plan[3] = _brng.randfn(0.0, float(lv["parry_error"])) + float(lv["parry_late"])
		var t := maxf(0.0, along - r - Rules.PROJECTILE_RADIUS) / speed
		if int(plan[2]) == Answer.PARRY and t - float(plan[3]) < _shot_t:
			_shot_t = t - float(plan[3])
		elif int(plan[2]) == Answer.BACK:
			var step := side if across >= 0.0 else -side
			if not _on_floor(at + step, arena_radius, hazard, 0.5):
				step = -step
			_shot_side = step
	_shot_answers = kept


## Presses its answer when its moment comes: a Parry as the hit lands (by
## its read and error), a Dodge just before. Never sooner than the reaction
## floor after a threat shows. True if it pressed something.
func _defend(me: Fighter, views: Array, arena_radius: float, hazard: Hazard, f: InputFrame, lv: Dictionary) -> bool:
	var half := me.parry_window() * 0.5
	var can_parry := me.parry_cooldown <= 0.0 and not me.prev_parry
	if _shot_t <= half and can_parry and _may_answer(views):
		f.parry = true
		f.swing = false
		_plan = Plan.NONE
		_shot_t = INF
		return true
	if _ans_pressed >= 0 or _t_land == INF:
		return false
	match _ans:
		Answer.DANCE:
			if _t_land <= Rules.BOT_DANCE_LEAD - _ans_err and me.can_signature() and _may_answer(views):
				f.signature = true
				f.swing = false
				_plan = Plan.NONE
				_ans_pressed = _tick
				return true
		Answer.PARRY:
			if _t_land <= half - _ans_err and can_parry and _may_answer(views):
				f.parry = true
				f.swing = false
				_plan = Plan.NONE
				_ans_pressed = _tick
				return true
		Answer.DODGE:
			if _t_land <= Rules.BOT_DODGE_LEAD - _ans_err and me.dodge_cooldown <= 0.0 and _may_answer(views) \
					and not (me.state == Fighter.State.CHARGING and me.charge >= Rules.FULL_CHARGE):
				var foe := _view_of(views, _ans_for)
				var dir := _dodge_dir(me, foe.get("p", Vector2.ZERO) as Vector2, arena_radius, hazard)
				if dir != Vector2.ZERO:
					f.move = dir
					f.dodge = true
					f.swing = false
					_plan = Plan.NONE
					_ans_pressed = _tick
					return true
				_ans = Answer.BACK
	return false


static func _view_of(views: Array, id: int) -> Dictionary:
	for tv: Dictionary in views:
		if int(tv["id"]) == id:
			return tv
	return {}


## Which way to Dodge away from a blow coming from `from`: aside and a little
## back, toward the side with more floor; ZERO if neither way is safe.
func _dodge_dir(me: Fighter, from: Vector2, arena_radius: float, hazard: Hazard) -> Vector2:
	var at := Vector2(me.pos.x, me.pos.z)
	var away := (at - from).normalized() if at.distance_to(from) > 0.05 else -at.normalized()
	var side := Vector2(-away.y, away.x)
	if side.dot(-at) < 0.0:
		side = -side  # the inward side first
	var dist := dodge_reach(me)
	for dir: Vector2 in [(side + away * 0.6).normalized(), (-side + away * 0.6).normalized(), side, -side]:
		if path_safe(at, dir, dist, arena_radius, hazard):
			return dir
	return Vector2.ZERO


## Its own reach for a Swing let go now (a full charge spins further).
static func _my_reach(me: Fighter) -> float:
	return me.stat("reach") * (Rules.SPIN_REACH_MULT if me.charge >= Rules.FULL_CHARGE else 1.0)


## Whether letting go of the charge now gives a Swing: past a Combo's tap
## (for an animal with a Combo) and clear of the projectile's half charge.
func _releasable(me: Fighter) -> bool:
	if me.state != Fighter.State.CHARGING:
		return false
	if me.has_combo() and me.state_time <= Rules.COMBO_TAP_TIME + Rules.DT:
		return false
	return absf(me.charge - Rules.PROJECTILE_CHARGE) * me.stat("charge_time") > Rules.PROJECTILE_WINDOW + Rules.DT


## Where it walks: to its spacing from the target (closer to strike, further
## when it backs off a charge, a shot's distance when it shoots), circling to
## stand between the target and the middle (more so when ahead or low on
## Balance, to push them out), and toward a Golden Peach; then _walk keeps
## it off the edge and out of the danger it has seen.
func _spacing(me: Fighter, tv: Dictionary, views: Array, arena_radius: float, hazard: Hazard, lv: Dictionary,
		pe: Dictionary) -> Vector2:
	var at := Vector2(me.pos.x, me.pos.z)
	var tp: Vector2 = tv["p"]
	var reach := me.stat("reach")
	var dist := at.distance_to(tp)
	var want := reach * float(pe["range"])
	# A held charge's plan counts only while it charges (Plan.COMBO walks).
	var plan := _plan if me.state == Fighter.State.CHARGING or _plan == Plan.COMBO else Plan.NONE
	var striking := plan == Plan.SWING or plan == Plan.QUICK or plan == Plan.COMBO or _b_combo_left > 0.0
	if plan == Plan.COMBO or _b_combo_left > 0.0:
		want = float(Rules.combo_hit(me.animal, 1).get("range", reach)) * Rules.BOT_COMBO_SPACING + float(tv["radius"])
	elif striking:
		want = (_my_reach(me) + float(tv["radius"])) * float(pe.get("tip", 0.8))
	elif plan == Plan.CUT:
		want = minf(want, Rules.FLASH_CUT_DISTANCE * 0.5) if me.charge >= Rules.FULL_CHARGE else want
	elif plan == Plan.SHOT:
		want = clampf(dist, Rules.BOT_SHOT_MIN + 0.3, Rules.BOT_SHOT_MAX - 0.5)
	if _bao_hold == BaoHold.CHASE and not striking:
		want = (_my_reach(me) + float(tv["radius"])) * float(pe.get("tip", 0.8))  # in close to tag
	elif _bao_hold == BaoHold.LOCKED:
		want = maxf(want, float(tv["reach"]) * Rules.SPIN_REACH_MULT + me.stat("radius") + Rules.BAO_BOT_BACK_OFF)
	var backing := _ans == Answer.BACK and _t_land < INF
	if backing or (_seen(tv) == Fighter.State.CHARGING and not striking and float(pe["patience"]) >= Rules.BOT_PATIENT):
		want = maxf(want, float(tv["reach"]) * Rules.SPIN_REACH_MULT + me.stat("radius") + 0.6)
	var low := me.balance < Rules.BOT_LOW_BALANCE
	var ahead := me.balance - float(tv["balance"]) >= Rules.BOT_AHEAD_BALANCE or _my_stocks > int(tv["stocks"])
	var pull := (Rules.BOT_INSIDE_PULL_AHEAD if ahead or low else Rules.BOT_INSIDE_PULL) * float(lv["craft"])
	var from_t := (at - tp).normalized() if dist > 0.05 else -tp.normalized()
	var inward := -tp.normalized() if tp.length() > 0.3 else from_t
	var dir := from_t.lerp(inward, pull)
	dir = dir.normalized() if dir.length() > 0.1 else from_t
	var spot := tp + dir * want
	if low:
		spot = spot.limit_length(arena_radius * Rules.BOT_LOW_KEEP)
	var mv := spot - at
	var move := mv / 0.6 if mv.length() < 0.6 else mv.normalized()
	if not striking and absf(dist - want) < 1.0 and dist > 0.05:
		if _tick >= _strafe_until:
			_strafe_sign = 1.0 if _brng.randf() < 0.5 else -1.0
			_strafe_until = _tick + int(Rules.BOT_STRAFE_TIME * _brng.randf_range(0.5, 1.5) / Rules.DT)
		var round_dir := Vector2(-from_t.y, from_t.x) * _strafe_sign
		move += round_dir * Rules.BOT_STRAFE
	if _shot_side != Vector2.ZERO:
		move = _shot_side
	if _peach.x < INF:
		var pd := at.distance_to(_peach)
		var nearest := true
		for o: Dictionary in views:
			if (o["p"] as Vector2).distance_to(_peach) < pd:
				nearest = false
		if (pd < Rules.BOT_PEACH_RANGE or nearest) and not striking and _t_land == INF:
			move = (_peach - at).normalized()
	return _walk(me, move.limit_length(1.0), arena_radius, hazard, lv, low)


## Its walk, kept off the edge (further in a Gong of Fury, toward the middle
## with nowhere else to go) and steered out of the danger it has seen.
func _walk(me: Fighter, move: Vector2, arena_radius: float, hazard: Hazard, lv: Dictionary, homeward: bool) -> Vector2:
	var at := Vector2(me.pos.x, me.pos.z)
	var margin := Rules.BOT_EDGE_MARGIN + (Rules.BOT_FURY_MARGIN if _fury else 0.0)
	var room := _room(at, arena_radius, hazard)
	if room < margin and at.length() > 0.1:
		move -= at.normalized() * (margin - room) / margin * Rules.BOT_EDGE_PUSH
	elif move.length_squared() > 0.0001 and not _on_floor(at + move.normalized() * 0.8, arena_radius, hazard, margin * 0.5):
		move -= at.normalized() * 0.8
	if homeward and move.length_squared() < 0.0001 and at.length() > arena_radius * Rules.BOT_LOW_KEEP:
		move = -at.normalized()
	var danger := _danger_seen(lv)
	if danger.length_squared() > 0.0001:
		move += danger
	return move.limit_length(1.0) if move.length() <= 1.0 else move.normalized()


## Its own attacks: it takes an opening it sees (a whiff, a spent Parry,
## a stand-still) with a quick blow, holds its charge through a Parry it sees
## (as it is baited), lets a charged Swing go in reach (a whiff on purpose
## now and then), fires a shot at half charge, Flash Cuts at a full charge
## where that is safe, and every so often (its level's tempo) chooses its
## next move: a Signature at a good moment, a Combo up close, a Swing, a Flash
## Cut, a shot, or a dash through a prop to awaken it.
func _attack(me: Fighter, tv: Dictionary, views: Array, arena_radius: float, hazard: Hazard, f: InputFrame,
		lv: Dictionary, pe: Dictionary) -> void:
	var at := Vector2(me.pos.x, me.pos.z)
	var tp: Vector2 = tv["p"]
	var dist := at.distance_to(tp)
	var reach := me.stat("reach")
	var sst := _seen(tv)
	var id := int(tv["id"])
	var since := int(_seen_since.get(id, -1))
	var open := sst == Fighter.State.SWING or sst == Fighter.State.PROJECTILE \
		or sst == Fighter.State.FLASH_CUT_RECOVERY \
		or (sst == Fighter.State.PARRY and _seen_for(tv) >= float(tv["parry_window"]))
	if open and (_open_for != id or _open_since != since):
		_open_for = id
		_open_since = since
		_open_take = _brng.randf() < float(lv["opening"])
	var take := open and _open_take and not bool(tv["untouchable"])
	var parrying := sst == Fighter.State.PARRY and not open
	if parrying and _bait_since != since:
		_bait_since = since
		_bait_hold = _brng.randf() < float(lv["bait"])
	var hurry := _ans == Answer.TRADE and _t_land < INF
	var in_flight := _tick - _after_tick <= Rules.BOT_INPUT_LAG_TICKS
	if me.state == Fighter.State.CHARGING:
		if _plan == Plan.NONE and in_flight and _after != After.NONE:
			# It let go (or Flash Cut) a tick or two ago; the fighter has not
			# had that input yet. Keep to it rather than start a new charge.
			f.swing = _after == After.CUT
			f.dodge = _after == After.CUT
			return
		if _plan == Plan.NONE:
			# A charge it did not plan (a test sets one up): a Swing to full.
			_plan = Plan.CUT if me.charge >= Rules.FULL_CHARGE else Plan.SWING
			_plan_charge = 1.0
			_plan_since = _tick
			_plan_whiff = false
		var let_go := false
		var in_reach := dist <= _my_reach(me) + float(tv["radius"]) - 0.05
		match _plan:
			Plan.SHOT:
				if dist < reach + 1.0:
					_plan = Plan.SWING
					_plan_charge = 0.0
				elif me.charge >= Rules.PROJECTILE_CHARGE - (Rules.PROJECTILE_WINDOW - Rules.DT) / me.stat("charge_time"):
					# Early in the window, so a let-go that reaches the fighter a few ticks late still shoots.
					let_go = true
			Plan.CUT:
				if me.charge >= Rules.FULL_CHARGE:
					var cut_ok := dist < Rules.FLASH_CUT_DISTANCE - 0.5 and dist > 0.8 and me.dodge_cooldown <= 0.0 \
						and cut_keen > 0.0 and not parrying \
						and path_safe(at, f.aim, Rules.FLASH_CUT_DISTANCE + Rules.FLASH_CUT_PAD, arena_radius, hazard)
					if cut_ok and _may_answer(views):
						f.dodge = true
						f.swing = true  # still holding the charge as Dodge goes in
						_plan = Plan.NONE
						_after = After.CUT
						_after_tick = _tick
						return
					if in_reach and not (parrying and _bait_hold):
						let_go = true
					elif float(_tick - _plan_since) * Rules.DT > Rules.BOT_HOLD_MAX + me.stat("charge_time"):
						_plan = Plan.SWING  # no way through: a spin when it gets in reach
		if _plan == Plan.SWING or _plan == Plan.QUICK:
			var ready := me.charge >= _plan_charge or take or hurry
			var near := in_reach or (_plan_whiff and dist <= _my_reach(me) + float(tv["radius"]) + 0.9)
			if parrying and _bait_hold:
				ready = false
			if ready and near and _releasable(me):
				let_go = true
			elif me.charge >= Rules.FULL_CHARGE and float(_tick - _plan_since) * Rules.DT > Rules.BOT_HOLD_MAX + me.stat("charge_time"):
				let_go = _releasable(me)  # held too long: lets it go anyway
		f.swing = not let_go
		if let_go:
			_plan = Plan.NONE
			_after = After.RELEASE
			_after_tick = _tick
			_next_choice = _tick + _tempo_ticks(lv)
		return
	# Walking (NORMAL).
	var combo_reach := float(Rules.combo_hit(me.animal, 1).get("range", 0.0))
	if _plan == Plan.COMBO:
		if dist < combo_reach + float(tv["radius"]):
			_plan = Plan.NONE
			_start_combo(f)
			return
		if float(_tick - _plan_since) * Rules.DT > Rules.BOT_COMBO_WALK_MAX:
			_plan = Plan.NONE
	elif _plan != Plan.NONE and _tick - _plan_since <= Rules.BOT_INPUT_LAG_TICKS:
		f.swing = true  # its press has not reached the fighter yet (input delay): keep holding
		return
	else:
		_plan = Plan.NONE
	if in_flight and _after != After.NONE:
		return  # what it let go of has not reached the fighter yet
	if take or hurry:
		if combo_reach > 0.0 and dist < combo_reach + float(tv["radius"]):
			_start_combo(f)
			return
		if dist < reach + float(tv["radius"]) + 0.5:
			_start_plan(Plan.QUICK, 0.0, false, f)
			return
	if _tick < _next_choice:
		return
	_next_choice = _tick + _tempo_ticks(lv)
	var low := me.balance < Rules.BOT_LOW_BALANCE
	var aggro := float(pe["aggro"]) * float(lv["aggro"]) * (Rules.BOT_LOW_AGGRO if low else 1.0)
	if sst == Fighter.State.NORMAL:
		aggro *= 1.0 - float(pe["patience"]) * Rules.BOT_PATIENCE_DAMP  # a patient bot waits for them to commit
	if _bao_hold == BaoHold.CHASE:
		aggro = 1.0  # holding the Hot Bao: it goes in to tag every time
	# Its Signature, at a good moment (or a poor one, now and then).
	var moment := _sig_moment(me, tv, views, arena_radius, hazard, f)
	if moment == 2 and _brng.randf() < float(pe["sig"]) or moment == 1 and _brng.randf() < float(lv["sig_waste"]):
		f.signature = true
		return
	# A dash through a prop lined up with the target, to awaken it.
	if hazard != null and me.dodge_cooldown <= 0.0 and _may_answer(views):
		var spot := _wake_spot(me, Vector3(tp.x, 0.0, tp.y), hazard)
		if spot.x < INF and _brng.randf() < Rules.BOT_WAKE_KEEN:
			var dir := (spot - at).normalized()
			if path_safe(at, dir, dodge_reach(me), arena_radius, hazard):
				f.aim = dir
				f.move = dir
				if me.sig_kind() == "dash" and me.can_signature() and _brng.randf() < 0.5 \
						and path_safe(at, dir, float(me.signature().get("speed", 0.0)) * float(me.signature().get("time", 0.0)), arena_radius, hazard):
					f.signature = true
				else:
					f.dodge = true
				return
	if _plan == Plan.COMBO:
		return  # still walking in for it
	var mistake := _brng.randf() < float(lv["mistake"])
	# In for a blow from its spacing (a hit-and-run animal darts in from
	# further off): a Combo (tapped out once in its reach) or a Swing.
	var lunge := maxf(reach + float(tv["radius"]) + Rules.BOT_LUNGE + aggro * Rules.BOT_LUNGE_AGGRO,
		reach * float(pe["range"]) + Rules.BOT_LUNGE_PAST_SPACING)
	if dist < lunge and _brng.randf() < aggro:
		if combo_reach > 0.0 and _brng.randf() < float(pe["combo"]):
			_plan = Plan.COMBO
			_plan_since = _tick
			if dist < combo_reach + float(tv["radius"]):
				_plan = Plan.NONE
				_start_combo(f)
			return
		_start_plan(Plan.SWING, _swing_charge(me, pe, mistake), mistake, f)
		return
	var cut_range := Rules.FLASH_CUT_DISTANCE - 0.5
	if dist > reach and dist < cut_range + 2.0 and me.dodge_cooldown <= 0.0 \
			and _brng.randf() < float(pe["cut"]) * cut_keen * Rules.BOT_CUT_PER_CHOICE:
		_start_plan(Plan.CUT, 1.0, false, f)
		return
	if dist >= Rules.BOT_SHOT_MIN and dist <= Rules.BOT_SHOT_MAX and _brng.randf() < float(pe["shoot"]):
		_start_plan(Plan.SHOT, Rules.PROJECTILE_CHARGE, false, f)


func _tempo_ticks(lv: Dictionary) -> int:
	return maxi(1, int(float(lv["tempo"]) * _brng.randf_range(1.0 - Rules.BOT_TEMPO_SPREAD, 1.0 + Rules.BOT_TEMPO_SPREAD) / Rules.DT))


func _start_plan(kind: int, charge: float, whiff: bool, f: InputFrame) -> void:
	_after = After.NONE
	_plan = kind
	if _bao_hold != BaoHold.NONE and (kind == Plan.SWING or kind == Plan.QUICK):
		charge = minf(charge, Rules.BAO_BOT_CHASE_CHARGE)  # a quick tag passes the Hot Bao as well as a big one
	_plan_charge = charge
	_plan_whiff = whiff
	_plan_since = _tick
	f.swing = true


func _start_combo(f: InputFrame) -> void:
	_b_combo_left = COMBO_TAPS_TIME
	_b_combo_tick = 0
	f.swing = true


## The charge it means to let a Swing go at: quick, middling or full, heavier
## animals and keener attackers charging longer; never at the projectile's
## half charge (unless it fumbles one on purpose).
func _swing_charge(me: Fighter, pe: Dictionary, mistake: bool) -> float:
	var t := me.stat("charge_time")
	var hi := Rules.PROJECTILE_CHARGE + (Rules.PROJECTILE_WINDOW + 2.0 * Rules.DT) / t
	var quick := (Rules.COMBO_TAP_TIME + 2.0 * Rules.DT) / t
	if absf(quick - Rules.PROJECTILE_CHARGE) * t <= Rules.PROJECTILE_WINDOW + Rules.DT:
		quick = hi
	if mistake:
		return 1.0 if _brng.randf() < 0.5 else _brng.randf_range(quick, 1.0)  # mistimed
	var roll := _brng.randf()
	var full := float(pe.get("full", Rules.BOT_FULL_SHARE + Rules.BOT_FULL_SHARE_AGGRO * float(pe["aggro"]) \
		* (1.0 if me.archetype == "heavy" else Rules.BOT_FULL_SHARE_LIGHTER)))
	if roll < full:
		return 1.0
	if roll < full + Rules.BOT_MID_SHARE:
		return _brng.randf_range(minf(hi, 0.95), 0.95)
	return quick


## Mid-Signature steering: Bounce Bounce Pounce turns back in near the edge,
## the burrow and the dash head for the target but stop short of the edge,
## the Umbrella Glide floats back over the Arena and drops onto the target.
func _sig_steer(me: Fighter, to: Vector2, arena_radius: float, hazard: Hazard, f: InputFrame) -> void:
	var at := Vector2(me.pos.x, me.pos.z)
	match me.sig_kind():
		"bounce":
			if _room(at, arena_radius, hazard) < BOUNCE_EDGE:
				f.aim = (f.aim - at.normalized() * 2.0).normalized()
		"flap":
			_light_signature(me, to, arena_radius, f)
		"burrow", "dash":
			var dir := to.normalized()
			if to.length() > 0.6 and _on_floor(at + dir * 1.2, arena_radius, hazard, Rules.BOT_TRAVEL_MARGIN):
				f.move = dir
			else:
				f.move = -at.normalized() if _room(at, arena_radius, hazard) < Rules.BOT_EDGE_MARGIN else Vector2.ZERO
				if f.move != Vector2.ZERO:
					f.aim = f.move
		"clone":
			pass


## How good a moment it is for its Signature: 2 a good one (its kind's
## test), 1 a poor one it might waste it on, 0 never (no Signature ready,
## or it would carry it off the edge).
func _sig_moment(me: Fighter, tv: Dictionary, views: Array, arena_radius: float, hazard: Hazard, f: InputFrame) -> int:
	if not me.can_signature():
		return 0
	var at := Vector2(me.pos.x, me.pos.z)
	var tp: Vector2 = tv["p"]
	var to := tp - at
	var d := to.length()
	var s := me.signature()
	var low := me.balance < Rules.BOT_LOW_BALANCE
	var pressed := _seen(tv) == Fighter.State.CHARGING and d < float(tv["reach"]) + me.stat("radius") + 1.0
	match me.sig_kind():
		"dash":
			var travel := float(s.get("speed", 0.0)) * float(s.get("time", 0.0))
			if d < 1.5 or d > me.sig_value("bot_range", SIG_RANGE) or not path_safe(at, to, travel, arena_radius, hazard):
				return 0
			if s.has("stomp_time"):
				# The Iron Wall Charge stops where its time runs out: two or
				# more caught by the stomp, or the target in its path.
				var end := at + to.normalized() * travel
				if _count_near(views, end, float(s.get("stomp_range", 2.0)) + 0.5) >= 2:
					return 2
			return 2 if d <= travel + 1.0 else 1
		"strike":
			if s.has("line_range"):
				if d < float(s["line_range"]) and d > me.stat("reach") * 0.6:
					return 2
				return 1 if d < float(s["line_range"]) + 2.0 else 0
			if bool(s.get("pull", false)):
				return 2 if d > 1.5 and d < float(s["range"]) else 0
			var cone := 0
			for o: Dictionary in views:
				var v: Vector2 = (o["p"] as Vector2) - at
				if v.length() < float(s.get("range", 0.0)) and absf(rad_to_deg(to.angle_to(v))) < float(s.get("arc", 60.0)) * 0.5:
					cone += 1
			if cone >= 2 or (cone == 1 and d < float(s.get("range", 0.0)) * 0.8):
				return 2
			return 1 if d < me.sig_value("bot_range", SIG_RANGE) else 0
		"bounce":
			if _room(at, arena_radius, hazard) < BOUNCE_EDGE or d < BOUNCE_MIN:
				return 0
			return 2 if d < Rules.BOT_SIG_NEAR else (1 if d < Rules.BOT_SIG_FAR else 0)
		"clone":
			if pressed or (d > Rules.BOT_CLONE_MIN and d < Rules.BOT_SIG_NEAR):
				return 2
			return 1 if d < Rules.BOT_SIG_FAR else 0
		"dance":
			# Like a Parry: as a charging opponent close by is about to let go.
			return 2 if pressed and _t_land < 1.2 and _may_answer(views) else 0
		"flurry":
			return 2 if _bound_sensible(me, to, arena_radius, hazard, f) else 0
		"burrow":
			if not _on_floor(tp, arena_radius, hazard, Rules.BOT_TRAVEL_MARGIN):
				return 0
			if d > 1.2 and d < LIGHT_SIG_FAR or (low and pressed):
				return 2
			return 0
		"buff":
			# Cheesy Scurry: to slip away under pressure, or to dart in on them.
			if (low and pressed) or d < Rules.BOT_SCURRY_RANGE:
				return 2
			return 1 if d < Rules.BOT_SIG_NEAR - 0.5 else 0
		"flap":
			if not _on_floor(tp, arena_radius, hazard, Rules.BOT_TRAVEL_MARGIN):
				return 0
			if d > Rules.BOT_GLIDE_MIN and d < Rules.BOT_GLIDE_MAX:
				return 2
			return 1 if (low and pressed) else 0
		"beam":
			if d > me.sig_value("bot_range", SIG_RANGE):
				return 0
			return 2 if tp.length() > at.length() - 0.5 else 1
	return 1 if d < me.sig_value("bot_range", SIG_RANGE) else 0


static func _count_near(views: Array, p: Vector2, r: float) -> int:
	var n := 0
	for o: Dictionary in views:
		if (o["p"] as Vector2).distance_to(p) < r:
			n += 1
	return n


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
		_think_classic(me, targets, sim.arena_radius, f, sim.hazard)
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
## and releasing as the club lands, off by its own timing error, or Parrying
## it loose); otherwise it gets out of the arc (or a bare tentacle's sweep or
## slam), rolling aside if still in it at the last moment. It steps out of a
## grab's circle and goes to free a teammate held by one; it Parries a chip
## shot back or steps out of its line. In a heave the team stands spread on
## the high side. Stunned, it hits the head; otherwise it strikes a bare
## tentacle (to sever it), else chips at the nearest armed one, and steps out
## of the ink.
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
	if free and _octo_dodge_grab(me, o, f):
		return
	if coming and free:
		if _octo_swing != o.swing_no:
			_octo_swing = o.swing_no
			var k := o.swings[0]
			var mine := o.annoyed_swing and o.sw_target[0] == me.id  # it turned on this bot: meet it
			_octo_clash = o.sw_kind[0] == OctopusBoss.Lash.CLUB and o.t_state[k] == OctopusBoss.Grip.ARMED \
				and (mine or p.distance_to(o.tip(k)) < Rules.OCTOPUS_BOT_CLASH_RANGE) \
				and _rng.randf() < (Rules.OCTOPUS_BOT_ANNOYED_CLASH_CHANCE if mine else Rules.OCTOPUS_BOT_CLASH_CHANCE)
			_octo_parry = _rng.randf() < Rules.OCTOPUS_BOT_PARRY_DISARM_CHANCE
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
	if free and o.act == OctopusBoss.Act.GRAB and o.grab_id != me.id and o.grab_k >= 0 \
			and p.distance_to(o.grab_at) < Rules.OCTOPUS_BOT_RESCUE_RANGE:
		# A teammate held: strike the tentacle dragging it.
		var on := o.base(o.grab_k).lerp(o.grab_at, Rules.OCTOPUS_BOT_RESCUE_ALONG)
		_think_classic(me, [{"pos": Vector3(on.x, 0.0, on.y), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
		return
	if free and not o.is_stunned() and (o.act == OctopusBoss.Act.HEAVE_WINDUP or o.heave_left > 0.0):
		# Hold the deck: spread out on the high side.
		var across := Vector2(-o.heave_dir.y, o.heave_dir.x)
		var spot := -o.heave_dir * Rules.OCTOPUS_BOT_HIGH_SIDE + across * (float(posmod(me.id, Rules.OCTOPUS_BOT_HIGH_SLOTS)) - (Rules.OCTOPUS_BOT_HIGH_SLOTS - 1) * 0.5) * Rules.OCTOPUS_BOT_HIGH_SPACING
		var to := spot - p
		f.move = to.normalized() if to.length() > Rules.OCTOPUS_BOT_ARRIVE else Vector2.ZERO
		f.aim = -o.heave_dir
		return
	if free and _octo_chips(me, o, f):
		return
	if free and not o.is_stunned() and _octo_chase_crab(me, sim, o, f):
		return
	var at := _octo_strike_spot(o, p)
	_think_classic(me, [{"pos": Vector3(at.x, 0.0, at.y), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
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
	if o.tee_left > 0.0:
		for d: Vector2 in o.tee_dirs:
			var rel := p - o.tee_at
			var across := rel.dot(Vector2(-d.y, d.x))
			if rel.dot(d) > 0.0 and absf(across) < Rules.OCTOPUS_BARREL_RADIUS + r + Rules.OCTOPUS_BOT_BARREL_LANE:
				if _octo_tee != o.tee_no:
					_octo_tee = o.tee_no
					_octo_golf = _octo_open_goal(o, p) and _rng.randf() < Rules.OCTOPUS_BOT_GOLF_CHANCE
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
			if _octo_tee != o.tee_no:
				_octo_golf = _octo_open_goal(o, p) and _rng.randf() < Rules.OCTOPUS_BOT_GOLF_CHANCE
			_octo_tee = o.tee_no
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


## Whether a barrel golfed back from p would get past its goalies: no armed
## tentacle covers that path (bots disarm tentacles before relying on barrels).
static func _octo_open_goal(o: OctopusBoss, p: Vector2) -> bool:
	return o.goalie_for(p) < 0


## The ink blob's target circle (rearing, or the blob in the air): step out
## of it, radially, rolling clear at the last moment.
func _octo_dodge_ink(me: Fighter, o: OctopusBoss, f: InputFrame) -> bool:
	var at := Vector2.INF
	var left := 0.0
	if o.act == OctopusBoss.Act.INK_WINDUP:
		at = o.ink_to
		left = o.act_len - o.act_time + Rules.OCTOPUS_INK_FLIGHT
	elif o.blob_flying():
		at = o.blob_to
		left = o.blob_left
	if at == Vector2.INF:
		return false
	var p := Vector2(me.pos.x, me.pos.z)
	var gap := p.distance_to(at)
	if gap > Rules.OCTOPUS_INK_SPLAT_RADIUS + me.stat("radius") + Rules.OCTOPUS_BOT_INK_CLEAR:
		return false
	var away := (p - at).normalized() if gap > 0.05 else Vector2(-at.y, at.x).normalized()
	if p.length() > o.rim - Rules.OCTOPUS_BOT_RAIL_KEEP and away.dot(p) > 0.0:
		away = Vector2(-away.y, away.x) * (1.0 if Vector2(-away.y, away.x).dot(p) < 0.0 else -1.0)
	f.move = away
	f.aim = away
	if left < Rules.OCTOPUS_BOT_DODGE_LEAD + 0.1 and me.dodge_cooldown <= 0.0 \
			and me.state == Fighter.State.NORMAL and gap < Rules.OCTOPUS_INK_SPLAT_RADIUS + me.stat("radius"):
		f.dodge = _octo_safe_roll(p, away, o.rim)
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
	if _octo_parry:
		# The Parry disarm: any Parry as the club lands, no timing ring.
		f.move = to.normalized() if to.length() > 0.3 else Vector2.ZERO
		f.parry = clock > -Rules.OCTOPUS_BOT_PARRY_LEAD + _octo_err and clock < 0.0
		return
	if clock < _octo_err - me.stat("charge_time") - 0.05:
		f.move = to.normalized() if to.length() > 0.3 else Vector2.ZERO
		return
	f.move = to.normalized() if to.length() > 0.6 else Vector2.ZERO
	f.swing = clock < _octo_err


## Which way to step out of the octopus's swing arcs, sweeps and slam strips
## (a unit vector), or ZERO if clear of them: aside, and away from the rail
## spot it swings from.
static func _octo_out_of_arcs(p: Vector2, r: float, o: OctopusBoss) -> Vector2:
	var out := Vector2.ZERO
	for j in o.swings.size():
		var k := o.swings[j]
		var b := o.base(k)
		var aim := o.sw_aim[j]
		var d := p - b
		var away := d.normalized() if d.length() > 0.05 else aim
		match o.sw_kind[j]:
			OctopusBoss.Lash.SLAM:
				var strip := o.slam_strip(j)
				var q := Geometry2D.get_closest_point_to_segment(p, strip[0], strip[1])
				if p.distance_to(q) - r - Rules.OCTOPUS_BOT_ARC_CLEAR > Rules.OCTOPUS_SLAM_HALF_WIDTH + Rules.OCTOPUS_SLAM_WAVE:
					continue
				var side := Vector2(-aim.y, aim.x)
				if side.dot(p - q) < 0.0:
					side = -side
				out += side
			OctopusBoss.Lash.SWEEP:
				if not o.in_sweep_area(j, p, r + Rules.OCTOPUS_BOT_ARC_CLEAR):
					continue
				out += away  # out of its reach, in toward the middle
			_:
				if not Hazard.in_sweep(b, aim, p, r + Rules.OCTOPUS_BOT_ARC_CLEAR, Rules.OCTOPUS_SWING_REACH,
						Rules.OCTOPUS_SWING_HALF_ARC_DEG, 0.0):
					continue
				var side := Vector2(-aim.y, aim.x)
				if side.dot(d) < 0.0:
					side = -side
				out += side + away * 0.6
	return out.normalized() if out != Vector2.ZERO else Vector2.ZERO


## A chip shot lined up or rolling at this bot: once per ball it decides to
## Parry it back (facing it, Parrying as it arrives) or to step out of its line.
func _octo_chips(me: Fighter, o: OctopusBoss, f: InputFrame) -> bool:
	var p := Vector2(me.pos.x, me.pos.z)
	var r := me.stat("radius")
	for i in Rules.OCTOPUS_CHIP_MAX:
		var st := o.chip_state[i]
		if st != OctopusBoss.Chip.AIM and st != OctopusBoss.Chip.ROLL:
			continue
		var d := o.chip_dir[i]
		var across_dir := Vector2(-d.y, d.x)
		var rel := p - o.chip_pos[i]
		var ahead := rel.dot(d)
		var across := rel.dot(across_dir)
		if ahead < 0.0 or absf(across) > Rules.OCTOPUS_CHIP_RADIUS + r + Rules.OCTOPUS_BOT_CHIP_LANE:
			continue
		if _octo_chip != o.chip_serial[i]:
			_octo_chip = o.chip_serial[i]
			_octo_chip_parry = _rng.randf() < Rules.OCTOPUS_BOT_CHIP_PARRY_CHANCE
		if _octo_chip_parry:
			f.aim = -d
			f.move = Vector2.ZERO
			f.parry = st == OctopusBoss.Chip.ROLL and ahead / Rules.OCTOPUS_CHIP_SPEED < Rules.OCTOPUS_BOT_CHIP_PARRY_AT \
				and me.state == Fighter.State.NORMAL
			return true
		var side := _octo_aside(p, across_dir * (1.0 if across >= 0.0 else -1.0), o.rim)
		f.move = side
		f.aim = side
		return true
	return false


## A grab coming down on a circle this bot stands in: step out of it, rolling
## at the last moment if still inside.
func _octo_dodge_grab(me: Fighter, o: OctopusBoss, f: InputFrame) -> bool:
	if o.act != OctopusBoss.Act.GRAB_WINDUP:
		return false
	var p := Vector2(me.pos.x, me.pos.z)
	var gap := p.distance_to(o.grab_at)
	var r := me.stat("radius")
	if gap > Rules.OCTOPUS_GRAB_RADIUS + r + Rules.OCTOPUS_BOT_ARC_CLEAR:
		return false
	var out := (p - o.grab_at).normalized() if gap > 0.05 else -p.normalized()
	out = _octo_aside(p, out, o.rim)
	f.move = out
	f.aim = out
	if o.act_len - o.act_time < Rules.OCTOPUS_BOT_DODGE_LEAD + 0.1 and me.dodge_cooldown <= 0.0 \
			and me.state == Fighter.State.NORMAL and gap < Rules.OCTOPUS_GRAB_RADIUS + r:
		f.dodge = _octo_safe_roll(p, out, o.rim)
	return true


## Against the Marionette Nian (NianBoss): first out of whatever its shadow
## says is coming (out of a swipe's arc or a charge's lane, well clear of a
## dance, rolling through a stomp's Quake ring, off a marked Cable lash, out
## of a twitching limb's String jerk).
## While it flinches everyone strikes it. Otherwise the bots in even slots
## golf the firecracker nearest them at it (from behind the bundle, a Swing
## charged to carry the distance), and the rest strike the string of the
## nearest limb that is not about to strike (nor twitching).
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
	_think_classic(me, [{"pos": Vector3(at.x, 0.0, at.y), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
	if _nian_hold_off(me, p, r, n):
		# Something is coming its way: no Combo or Signature to be caught in.
		f.swing = false
		f.signature = false


## Whether a bot should not commit to an attack now: what the Nian's shadow
## shows (or its dance, or a marked lash) would reach it, the Nian strikes
## within NIAN_BOT_COMMIT s anywhere near it, or a Puppet routine is under way
## near it. Bots read the tell as it is shown (move, limb, aim and lane hold a
## lie until its reveal), so a Lying shadow fools them until it flickers.
func _nian_hold_off(me: Fighter, p: Vector2, r: float, n: NianBoss) -> bool:
	if n.is_stunned():
		return false
	if _nian_dodge(me, p, r, n, InputFrame.new()):
		return true
	if n.in_routine and n.body_distance(p) < Rules.NIAN_DANCE_REACH + r + Rules.NIAN_BOT_ROUTINE_CLEAR:
		return true  # a Puppet routine has more blows to come: stay free to step out of each
	var telling := n.act == NianBoss.Act.TELL or n.act == NianBoss.Act.POSE
	return telling and float(n.strike_ticks()) * Rules.DT < Rules.NIAN_BOT_COMMIT \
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
	var soon := float(n.strike_ticks()) * Rules.DT
	var clear := Rules.NIAN_BOT_LANE_CLEAR
	var parry_jerk := false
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
	# A limb twitching (a String jerk coming): out of its reach, or, with
	# nothing else coming, free to Parry it, stand and Parry as it lands.
	var jerk_out := Vector2.ZERO
	var jerk_urgent := false
	var jerk_from := Vector2.ZERO
	for k in NianBoss.STRINGS:
		if n.jerk_tell.size() <= k or n.jerk_tell[k] <= 0.0:
			continue
		var spot := n.jerk_spot(k)  # it strikes the ring marked as the twitch began
		var d := p - spot
		if d.length() < Rules.NIAN_JERK_REACH + Rules.NIAN_BOT_JERK_CLEAR:
			jerk_out += d.normalized() if d.length() > 0.05 else (spot - n.centre).normalized()
			jerk_urgent = jerk_urgent or n.jerk_tell[k] < Rules.NIAN_BOT_URGENT_JERK
			jerk_from = spot
			parry_jerk = parry_jerk or (n.jerk_tell[k] < _nian_jerk_lead and d.length() < Rules.NIAN_JERK_REACH)
	if jerk_out == Vector2.ZERO:
		_nian_jerk_plan = -1
	elif _nian_jerk_plan < 0:
		# As a person would: Parry some (its timing a little off), step out of the rest.
		_nian_jerk_plan = 1 if _rng.randf() < Rules.NIAN_BOT_JERK_PARRY_CHANCE else 0
		_nian_jerk_lead = _rng.randf_range(Rules.NIAN_BOT_JERK_PARRY_LEAD_MIN, Rules.NIAN_BOT_JERK_PARRY_LEAD_MAX)
	if jerk_out != Vector2.ZERO and _nian_jerk_plan == 1 and out == Vector2.ZERO and n.lash_warn <= 0.0 and n.rings.is_empty() \
			and me.state == Fighter.State.NORMAL and me.parry_cooldown <= 0.0:
		f.move = Vector2.ZERO
		f.aim = (jerk_from - p).normalized() if jerk_from.distance_to(p) > 0.05 else f.aim
		f.parry = parry_jerk
		return true
	out += jerk_out
	urgent = urgent or jerk_urgent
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
## comes down (GongBall.apply_hit at the firecrackers' own lift, Rules.PROP_LOB_LIFT).
static func _fc_range(charge: float, power: float) -> float:
	var speed := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, charge) * sqrt(power)
	var up := maxf(Rules.PROP_LOB_LIFT * smoothstep(Rules.GONG_LOB_FROM, 1.0, charge), Rules.PUPPET_FC_MIN_LIFT)
	return minf(speed, Rules.PROP_SPEED_MAX) * 2.0 * up / Rules.GRAVITY


## Where to strike the Nian from p: anywhere on it while it flinches (the
## nearest point), else the nearest limb whose string is on and that is not
## about to strike or twitching (a String jerk coming).
static func _nian_strike_spot(n: NianBoss, p: Vector2) -> Vector2:
	if n.is_stunned() or n.strings_left() == 0:
		return n.nearest_point(p)[0]
	var best := Vector2.INF
	for k in NianBoss.STRINGS:
		if not n.string_on(k):
			continue
		var busy := k == n.limb and n.act in [NianBoss.Act.TELL, NianBoss.Act.POSE, NianBoss.Act.SWIPE,
			NianBoss.Act.STOMP, NianBoss.Act.CHARGE]
		if busy or (k < n.jerk_tell.size() and n.jerk_tell[k] > 0.0):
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
		_think_classic(me, [{"pos": _ai_edge(ai, p), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
		return
	var r := me.stat("radius")
	if ai.is_stunned() or ai.is_desperate():
		# Its opening: strike the side of its wall facing this bot.
		_think_classic(me, [{"pos": _ai_edge(ai, p), "state": Fighter.State.NORMAL}], sim.arena_radius, f, sim.hazard)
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
## nearest the Pearl golfs it into her target hole (a Swing charged for the
## roll it wants, again if it stops short); the others wait near where she
## would crash, clear of her lane. When it crashes they run along its
## body and strike its head, and step off as soon as its lift-off shows. While
## it holds the Pearl they go for its claw; they Parry (or Dodge) its bolts,
## get out of its lanes, tail arcs and fire, and off a cloud it means to puff.
func _dragon_fight(me: Fighter, sim: RoundSim, d: DragonBoss, f: InputFrame) -> void:
	if d.is_defeated():
		return
	var free := me.state == Fighter.State.NORMAL or me.state == Fighter.State.CHARGING
	if not free:
		_think_classic(me, [], sim.arena_radius, f, sim.hazard)  # its Recovery, a ledge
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
		if _dragon_golfer(sim, d) == me.id and _dragon_may_golf(me, d, ball, p) and ball.length() < rim - 0.5:
			golf = _dragon_golf(me, d, ball, p, f)
			if golf:
				spot = Vector2.INF
		else:
			var aim := d.hole_at(d.target_hole)
			if me.state == Fighter.State.CHARGING:
				f.aim = -p.normalized()  # a swing that meets the Pearl sends it inward
			var side := 1.0 if slot % 2 == 0 else -1.0
			spot = aim.normalized().rotated(side * (0.35 + 0.1 * float(slot))) * maxf(2.0, rim - 5.0)
	elif not d.held and d.sunk >= 1:
		# Sunk: wait beside the hole, clear of her lane out through it.
		var side := 1.0 if slot % 2 == 0 else -1.0
		spot = d.hole_at(d.sunk).normalized().rotated(side * (0.35 + 0.1 * float(slot))) * maxf(2.0, rim - 5.0)
	var hunt := -1
	if not golf and _dragon_golfer(sim, d) != me.id and (not d.held or slot >= Rules.DRAGON_BOT_CLAW_STRIKERS):
		hunt = _dragon_imp_hunt(sim, d, p, slot)
	if hunt >= 0:
		# Out over the rim where its cloud overlaps the floor, then at it.
		var imp := d.imp_at[hunt]
		var gate := (sim.hazard as CloudSea).cloud_center(hunt + 1).normalized() * (rim - 0.6)
		if (sim.hazard as CloudSea).cloud_under(p) == hunt + 1 or p.distance_to(imp) < 2.5 or p.distance_to(gate) < 0.8:
			strike = imp
		else:
			spot = gate
	if strike != Vector2.INF:
		var to := strike - p
		f.aim = to.normalized() if to.length() > 0.05 else f.aim
		f.move = to.normalized() if to.length() > me.stat("reach") * 0.7 else Vector2.ZERO
		_dragon_swing(me, to.length() <= me.stat("reach") + Rules.DRAGON_CLAW_RADIUS, f)
	elif spot != Vector2.INF:
		var to := spot - p
		f.move = to.normalized() if to.length() > 0.6 else Vector2.ZERO
	# Putting again in her dive's Telegraph calls the dive off: the golfer
	# stays in her lane, but still heeds everything else.
	_dragon_keep_clear(me, sim, d, p, r, f, golf or hunt >= 0, golf and d.act == DragonBoss.Act.DIVE_WINDUP)


## The Thunder imp this bot goes to knock off (-1: none): only the last bot
## in play, of two or more, hunts, the nearest imp (within
## DRAGON_BOT_IMP_NEAR) whose cloud overlaps the main floor.
static func _dragon_imp_hunt(sim: RoundSim, d: DragonBoss, p: Vector2, slot: int) -> int:
	var sea := sim.hazard as CloudSea
	if sea == null:
		return -1
	var n := 0
	for id: int in sim.fighters:
		if (sim.fighters[id] as Fighter).is_in():
			n += 1
	if n < 2 or slot != n - 1:
		return -1
	var best := -1
	var near := Rules.DRAGON_BOT_IMP_NEAR
	for k in d.imp_state.size():
		if d.imp_state[k] == DragonBoss.Imp.OFF:
			continue
		var c := sea.cloud_center(k + 1)
		if c.length() - sea.cloud_radius(k + 1) > sim.arena_radius - Rules.DRAGON_BOT_IMP_OVERLAP:
			continue
		var dist := p.distance_to(d.imp_at[k])
		if dist < near:
			near = dist
			best = k
	return best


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


## Whether the golfer may golf now: not in her dive, and in its Telegraph
## (a putt that stopped short) only if already at the Pearl with time to
## strike it before she comes (striking it calls the dive off).
static func _dragon_may_golf(me: Fighter, d: DragonBoss, ball: Vector2, p: Vector2) -> bool:
	if d.act == DragonBoss.Act.DIVE:
		return false
	if d.act != DragonBoss.Act.DIVE_WINDUP:
		return true
	if me.state == Fighter.State.CHARGING:
		# A charge starts with REGOLF_LEFT to go and lasts less; never stay in her lane as she comes.
		return d.act_len - d.act_time > Rules.DRAGON_BOT_REGOLF_BAIL
	return d.act_len - d.act_time >= Rules.DRAGON_BOT_REGOLF_LEFT and p.distance_to(ball) <= Rules.DRAGON_BOT_REGOLF_NEAR \
		+ me.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.DRAGON_BOT_GOLF_GAP


## The least charge a held Swing (not a Combo's tap) of mine has.
static func _dragon_least_charge(me: Fighter) -> float:
	return maxf(Rules.SWING_MIN_CHARGE, (Rules.COMBO_TAP_TIME + 0.05 + Rules.DT) / me.stat("charge_time"))


## Walks round behind the Pearl and swings it toward her target hole,
## charged for the distance. Returns whether it is golfing (not just walking
## up).
func _dragon_golf(me: Fighter, d: DragonBoss, ball: Vector2, p: Vector2, f: InputFrame) -> bool:
	var least := _dragon_least_charge(me)
	var target := d.hole_at(d.target_hole)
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
func _dragon_keep_clear(me: Fighter, sim: RoundSim, d: DragonBoss, p: Vector2, r: float, f: InputFrame, golf: bool,
		reputt := false) -> void:
	var rim := sim.arena_radius
	if not reputt and (d.act == DragonBoss.Act.DIVE_WINDUP or d.act == DragonBoss.Act.DIVE):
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
	if (d.act == DragonBoss.Act.DASH_WINDUP or d.act == DragonBoss.Act.DASH) and _dragon_dash_clear(me, d, p, r, rim, f):
		return
	if d.wave_count() > 0 and _dragon_wave(me, sim, d, p, r, f):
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


## Out of a Streak's lane (sideways, away from the rim), and a Dodge
## as her head comes if still in it. True while it is busy with the lane.
func _dragon_dash_clear(me: Fighter, d: DragonBoss, p: Vector2, r: float, rim: float, f: InputFrame) -> bool:
	var q := Geometry2D.get_closest_point_to_segment(p, d.lane_from, d.lane_to)
	var off := p - q
	if off.length() >= d.lane_half + r + Rules.DRAGON_BOT_LANE_CLEAR:
		return false
	var aside := off.normalized() if off.length() > 0.05 else Vector2(-d.lane_dir.y, d.lane_dir.x)
	if (p + aside * 2.0).length() > rim - 1.0:
		aside = -aside
	f.move = aside
	f.swing = false
	if d.act == DragonBoss.Act.DASH and me.dodge_cooldown <= 0.0 and off.length() < d.lane_half + r:
		var ahead := (p - d.head).dot(d.lane_dir)
		if ahead > -r and (ahead - d.lane_half - r) / Rules.DRAGON_DASH_SPEED <= Rules.DRAGON_BOT_DASH_DODGE_AT:
			f.dodge = true
	return true


## A Cloud wave rolling at it on the main floor: a Dodge into its front just
## before it arrives, so the Dodge carries it through. True when it Dodges.
func _dragon_wave(me: Fighter, sim: RoundSim, d: DragonBoss, p: Vector2, r: float, f: InputFrame) -> bool:
	if me.dodge_cooldown > 0.0:
		return false
	var sea := sim.hazard as CloudSea
	if sea != null and sea.cloud_under(p) != 0:
		return false
	for i in Rules.DRAGON_WAVE_MAX:
		if d.wave_on[i] == 0 or (d.wave_struck[i] as Dictionary).has(me.id):
			continue
		var to := p - d.wave_c[i]
		if absf(d.wave_dir[i].angle_to(to)) > Rules.DRAGON_WAVE_HALF_ARC:
			continue
		var eta := (to.length() - r - Rules.DRAGON_WAVE_HALF - d.wave_r[i]) / Rules.DRAGON_WAVE_SPEED
		if eta >= 0.0 and eta <= Rules.DRAGON_BOT_WAVE_DODGE_AT:
			f.move = -to.normalized() if to.length() > 0.05 else -d.wave_dir[i]
			f.swing = false
			f.dodge = true
			return true
	return false


func _dragon_bolts(me: Fighter, d: DragonBoss, p: Vector2, r: float, f: InputFrame) -> void:
	var soonest := INF
	var dir := Vector2.ZERO
	var serial := -1
	# Her Pearl bolts and her Thunder imps' orbs alike.
	var n := Rules.DRAGON_BOLT_MAX + Rules.DRAGON_IMP_ORB_MAX
	for j in n:
		var bolt := j < Rules.DRAGON_BOLT_MAX
		var i := j if bolt else j - Rules.DRAGON_BOLT_MAX
		if (d.bolt_kind[i] if bolt else d.orb_kind[i]) != DragonBoss.Bolt.FLYING:
			continue
		var q := (d.bolt_pos[i] if bolt else d.orb_pos[i]) - p
		var v := d.bolt_vel[i] if bolt else d.orb_vel[i]
		var vv := v.length_squared()
		var tc := -q.dot(v) / maxf(vv, 0.01)
		if tc < 0.0 or tc > 1.5:
			continue
		var reach := (Rules.DRAGON_BOLT_RADIUS if bolt else Rules.DRAGON_IMP_ORB_RADIUS) + r + 0.2
		var miss := (q + v * tc).length()
		if miss > reach:
			continue
		var eta := tc - sqrt(maxf(0.0, reach * reach - miss * miss)) / sqrt(maxf(vv, 0.01))
		if eta < soonest:
			soonest = eta
			dir = v.normalized()
			serial = d.bolt_serial[i] if bolt else d.orb_serial[i]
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
	var cup := course.cup()
	var winding := GolfFu.winds(course.layout())
	var resting := own_ball.vel.length_squared() < 0.5
	# A new hole, or the same one played again (its clock starts over).
	var new_hole := course.arena_id != _golf_aim_hole or course.clock < _golf_clock
	_golf_clock = course.clock
	var fresh := new_hole or (resting and ball != _golf_aim_from)
	var stalled := 0.0  # how fast this tick counts toward a stall
	if resting:
		stalled = 1.0 if at.distance_to(ball) < GOLF_FU_STUCK_NEAR else GOLF_FU_STUCK_FAR_RATE
	_golf_watch(course, ball, stalled, fresh, new_hole)
	if fresh:
		_golf_said_aim = Vector2.ZERO
		_golf_aim_from = ball
		_golf_aim_hole = course.arena_id
	# A started Swing is held for its counted ticks and let go, whatever else
	# happens, edging in on the ball (or the rival) meanwhile (a slope's drift
	# can carry the bot back out of reach while it charges).
	if _golf_swinging(me, ball, at, f):
		return
	if _golf_fight_on_the_way(me, course, ball, at, resting, f):
		return
	var goal := cup
	if winding:
		# The furthest point along the path the ball can roll to straight.
		# Worked out again only once the ball rests somewhere new (a rolling
		# ball keeps the last aim; the bot walks round to it meanwhile).
		if fresh:
			_golf_aim = _golf_sight(course, ball)
		goal = _golf_aim
		# A sight that ends by the cup is the cup, wherever it is now (a cup
		# that moves along its groove).
		if goal.distance_to(cup) < GOLF_FU_CUP_SNAP:
			goal = cup
	else:
		# The route's next waypoint, or a later one (the cup last) if the ball
		# rolls there straight without running into anything solid.
		var ahead: Array = []
		for waypoint: Vector2 in course.layout()["route"]:
			if ball.x < waypoint.x - 0.7:
				ahead.append(waypoint)
		ahead.append(cup)
		goal = ahead[0]
		# Never past a waypoint a family plays elsewhere (bot_target: a lane
		# through the beads, a spot beside a sweep).
		var last := ahead.size() - 1
		for k in ahead.size():
			if course.bot_target(ball, ahead[k]) != ahead[k]:
				last = k
				break
		var solids := _golf_solids_soon(course)
		var far := Rules.GOLF_FU_BOT_SIGHT * float(_golf_level()["sight"])
		for k in range(last, 0, -1):
			var p: Vector2 = ahead[k]
			if ball.distance_to(p) <= far and not _golf_line_hits_solid(solids, ball, p, Rules.GONG_BALL_RADIUS + GOLF_FU_LINE_ROOM):
				goal = p
				break
	# A family may send the ball elsewhere (beside a striker's sweep); a spot it
	# picks near the cup is putted to like the cup (a measured putt).
	var putt_at := cup
	if resting:
		var moved := course.bot_target(ball, goal)
		if moved != goal and moved.distance_to(cup) < GOLF_FU_GREEN:
			putt_at = moved
		goal = moved
	if _golf_stuck == 2:
		_golf_rescue(me, course, own_ball, goal, resting, f)
		return
	var shot := ball.direction_to(goal)
	var radius := me.stat("radius")
	var half_arc := deg_to_rad(Rules.SWING_ARC_DEG * me.mod("swing_arc") * 0.5)
	# Against a rail there is no room to stand behind the ball for a shot away
	# from it: bank it into the rail instead, so it comes off toward the middle.
	var room := Rules.GOLF_FU_HALF - Vector2.ONE * (radius + 0.1)
	var banked := false
	var stand := _golf_stand(course, ball, shot, radius, half_arc, room)
	if winding:
		if stand == Vector2.ZERO:
			var out := course.rim_outward(ball, 0.0)
			var along := out.orthogonal()
			along *= 1.0 if along.dot(goal - ball) >= 0.0 else -1.0
			shot = (along + out * 0.6).normalized()
			# Never banked on along the rail into a pond or off a stretch with no
			# rail: straight into the rail instead, so it comes off toward the middle.
			if course.risky_run(ball, along.dot(course.heading_at(ball)), GOLF_FU_BANK_LOOK, Rules.GOLF_FU_BOT_ZONE_ROOM):
				shot = (along * GOLF_FU_STEEP_BANK + out).normalized()
			banked = true
	else:
		var behind_ball := ball - shot * 1.2
		if absf(behind_ball.y) > room.y:
			shot = Vector2(1.0 if goal.x >= ball.x else -1.0, signf(ball.y) * 0.6).normalized()
			banked = true
		elif absf(behind_ball.x) > room.x:
			shot = Vector2(signf(ball.x) * 0.6, 1.0 if goal.y >= ball.y else -1.0).normalized()
			banked = true
	if banked:
		stand = _golf_stand(course, ball, shot, radius, half_arc, room)
	# Nowhere to stand for that shot (the ball against a Bumper): the nearest
	# turn of it there is room to play, out into the open.
	var free := 0
	while stand == Vector2.ZERO and free < GOLF_FU_FREE_TURNS.size():
		var turned := shot.rotated(GOLF_FU_FREE_TURNS[free])
		free += 1
		if winding and not course.clear_line(ball, ball + turned * GOLF_FU_FREE_LOOK, Rules.GONG_BALL_RADIUS):
			continue
		stand = _golf_stand(course, ball, turned, radius, half_arc, room)
		if stand != Vector2.ZERO:
			shot = turned
			banked = true
	if _golf_stuck == 1 and not (goal == putt_at and ball.distance_to(putt_at) < GOLF_FU_GREEN):
		# The first fresh plan: the final line (a bank's too) turned a little
		# (not a putt at the cup).
		shot = shot.rotated(_golf_turn)
		stand = _golf_stand(course, ball, shot, radius, half_arc, room)
		banked = true
	if _golf_said_aim != Vector2.ZERO:
		# A family turned this shot further than the bot's arc reached: line
		# up for its line.
		shot = _golf_said_aim
		var turned := _golf_stand(course, ball, shot, radius, half_arc, room)
		if turned != Vector2.ZERO:
			stand = turned
	if stand == Vector2.ZERO:
		stand = -shot
	var to_ball := ball - at
	var off_line := absf(shot.angle_to(to_ball))
	var aligned := off_line < half_arc - 0.04
	var close_in := false  # a tap is the putt, but the bot must line up straight behind first (GOLF_FU_TAP_STAND)
	var still := false  # a family holds this shot and has the bot wait standing still
	if aligned and to_ball.length() < me.stat("reach") + Rules.GONG_BALL_RADIUS - 0.12 and resting:
		var putting := false
		var gentle := -1.0  # on the green: the charge for a measured putt
		var tap: Dictionary = Rules.combo_hit(me.animal, 1)
		var tapping := false
		# On the green: near the cup, or nearer than this bot's softest Swing
		# can stop at it (the mouse's is hard: the projectile's window is wide).
		var to_cup := ball.distance_to(putt_at)
		if goal == putt_at and not banked and (to_cup < GOLF_FU_GREEN or _golf_swing_too_fast(me, course, ball, to_cup)):
			gentle = _golf_gentle(me, ball.distance_to(putt_at))
			# Softer than any Swing (which would run past the cup too fast to
			# drop): a tap (its first Combo hit). It drops the ball if it gets
			# there, and else leaves it nearer for the next. A tap sends the
			# ball straight away from the bot.
			tapping = gentle < _golf_swing_charge(me, GOLF_FU_MIN_SWING) and not tap.is_empty() \
				and _golf_swing_too_fast(me, course, ball, ball.distance_to(putt_at))
		if tapping and me.combo_window <= 0.0:
			if off_line < GOLF_FU_TAP_LINE and to_ball.length() < float(tap["range"]) + Rules.GONG_BALL_RADIUS - 0.05:
				putting = true
			elif _golf_spot_free(course, ball - shot * GOLF_FU_TAP_STAND, radius, room):
				close_in = true
		if not close_in:
			if _golf_shot(me, course, ball, shot, 0.0 if putting else _golf_power(me, course, own_ball, goal, gentle), f):
				return
			still = _golf_hold_still
	# A Swing a family asks for where the bot stands (a gong, a bead).
	var swing := course.bot_swing(me.id, at)
	if not swing.is_empty() and me.state == Fighter.State.NORMAL:
		_golf_press(me, swing["aim"], float(swing.get("charge", 0.0)), f)
		return
	var behind := ball - shot * GOLF_FU_TAP_STAND if close_in else ball + stand * GOLF_FU_STAND
	if to_ball.dot(-stand) < 0.1 and to_ball.length() < 2.8 and not close_in:
		var across := Vector2(-stand.y, stand.x)
		behind += across * (1.55 if across.dot(at - ball) >= 0.0 else -1.55)
	if winding:
		f.move = _golf_fu_walk(me, course, at, behind)
	else:
		behind = behind.clamp(-room, room)
		f.move = _golf_round_solids(course, at, behind, radius, at.direction_to(behind))
	f.aim = shot
	if still and at.distance_to(behind) < GOLF_FU_STAND:
		f.move = Vector2.ZERO  # (shuffling in place looks stuck: the unstick Dodge)
	_golf_unstick(me, course, f)


## Golf-Fu: the charge for a Swing from the ball's spot to `goal`: enough
## for the ball to roll Rules.GOLF_FU_BOT_CARRY times as far on the ground it
## starts on (the rail where the path bends takes the rest), only
## GOLF_FU_BOT_SHORT times as far where running on past `goal` would near a
## lost-ball zone or an open edge; harder uphill (the highest ground on the
## way above the ball) and softer downhill (so it does not run past the cup
## into the far rail); on the green (`gentle` >= 0, the charge that just
## reaches the cup) a measured putt. Never past Rules.GOLF_FU_BOT_CHARGE_MAX.
func _golf_power(me: Fighter, course: GolfFu, own_ball: GongBall, goal: Vector2, gentle: float) -> float:
	var ball := Vector2(own_ball.pos.x, own_ball.pos.z)
	var climb := 0.0
	for k in 6:
		var on_way := ball.lerp(goal, (k + 1) / 6.0)
		climb = maxf(climb, course.ground_height(Vector3(on_way.x, 0, on_way.y)) - course.ground_height(own_ball.pos))
	var drop := course.ground_height(own_ball.pos) - course.ground_height(Vector3(goal.x, 0, goal.y))
	var slope := clampf(climb * 0.2, 0.0, 0.31) - clampf(drop * 0.06, 0.0, 0.2)
	var dist := ball.distance_to(goal)
	var past := goal + ball.direction_to(goal) * Rules.GOLF_FU_BOT_PAST
	dist *= Rules.GOLF_FU_BOT_SHORT if goal == course.cup() or course.risky_line(goal, past, Rules.GOLF_FU_BOT_ZONE_ROOM) \
		else Rules.GOLF_FU_BOT_CARRY
	var drag := maxf(GOLF_FU_DRAG_MIN, Rules.GONG_BALL_FRICTION * course.ball_drag_mult(ball) + course.ball_drag(ball))
	var speed := sqrt(2.0 * drag * dist)
	var power := Rules.golf_fu_charge_for_speed(speed, me.stat("power"))
	power = clampf(power + slope, GOLF_FU_MIN_SWING, Rules.GOLF_FU_BOT_CHARGE_MAX)
	if gentle >= 0.0:
		power = maxf(GOLF_FU_MIN_SWING, minf(gentle, 0.67) + slope)
	return _golf_swing_charge(me, power)


## Whether this bot's softest Swing (not a tap) from `ball` would still be
## going faster than Rules.GOLF_FU_BOT_PUTT_ARRIVE of the speed that drops
## when it reaches the cup `dist` m away (else it is a fine putt).
func _golf_swing_too_fast(me: Fighter, course: GolfFu, ball: Vector2, dist: float) -> bool:
	var least := _golf_swing_charge(me, GOLF_FU_MIN_SWING)
	var speed := lerpf(Rules.PROP_KICK_MIN, Rules.PROP_KICK_SPIN, least) * sqrt(me.stat("power"))
	var drag := maxf(GOLF_FU_DRAG_MIN, Rules.GONG_BALL_FRICTION * course.ball_drag_mult(ball) + course.ball_drag(ball))
	var arrive := sqrt(maxf(0.0, speed * speed - 2.0 * drag * dist))
	return arrive > Rules.GOLF_FU_CUP_SPEED * Rules.GOLF_FU_BOT_PUTT_ARRIVE


## The charge that sends the ball `dist` m to arrive at GOLF_FU_ARRIVE of the
## speed that still drops (may be below any real Swing, even negative).
static func _golf_gentle(me: Fighter, dist: float) -> float:
	var arrive := Rules.GOLF_FU_CUP_SPEED * GOLF_FU_ARRIVE
	var speed := sqrt(arrive * arrive + 2.0 * Rules.GONG_BALL_FRICTION * dist)
	return Rules.golf_fu_charge_for_speed(speed, me.stat("power"))


## Golf-Fu, walking: a bot that has not got GOLF_FU_UNSTICK_MOVE m anywhere in
## GOLF_FU_UNSTICK_TIME s (held back by a slope too steep for it to walk up,
## or pinned on something) sprints and Dodges the way it is walking.
func _golf_unstick(me: Fighter, course: GolfFu, f: InputFrame) -> void:
	var at := Vector2(me.pos.x, me.pos.z)
	if at.distance_to(_golf_walk_from) > GOLF_FU_UNSTICK_MOVE or course.clock < _golf_walk_since \
			or f.move == Vector2.ZERO or me.state != Fighter.State.NORMAL:
		_golf_walk_from = at
		_golf_walk_since = course.clock
		return
	if course.clock - _golf_walk_since > GOLF_FU_UNSTICK_TIME:
		f.sprint = true
		# Never a Dodge off the floor (pinned at the hole's round end, walking
		# out at its rail; a bot dithering by its ball at the side).
		var lands := at + f.move.normalized() * Rules.DODGE_SPEED * Rules.DODGE_TIME
		if me.dodge_cooldown <= 0.0 and course.on_floor(lands, 0.0, me.stat("radius")):
			f.dodge = true
			_golf_walk_since = course.clock


## Golf-Fu: plays this shot (along `aim`, let go at `charge`) as the gimmick
## families say (GolfFu.bot_shot): pressed, perhaps with their aim or charge,
## and true; or held for now (a door not lined up, a ball to carry), false:
## the bot walks on as usual, and the wait is no stall.
## A family's aim with the ball outside this Swing's arc from where the bot
## stands would miss it: the bot lines up for that aim instead
## (_golf_said_aim). The last resort (`rescue`) plays the nearest aim its arc
## allows, and waits for nothing (a family's timing that keeps failing).
func _golf_shot(me: Fighter, course: GolfFu, ball: Vector2, aim: Vector2, charge: float, f: InputFrame,
		rescue := false) -> bool:
	var say := course.bot_shot(me.id, ball, aim, charge)
	if bool(say.get("wait", false)) and not rescue:
		# Waiting does not count toward a stall (it undoes this tick's), but a
		# wait that never ends in a better rest spot still adds up between
		# its tries (a door that times the shot wrong every time).
		_golf_idle = maxf(0.0, _golf_idle - Rules.DT)
		_golf_hold_still = bool(say.get("still", false))
		return false
	var said: Vector2 = say.get("aim", aim)
	var to_ball := ball - Vector2(me.pos.x, me.pos.z)
	var limit := deg_to_rad(Rules.SWING_ARC_DEG * me.mod("swing_arc") * 0.5) - GOLF_FU_ARC_MARGIN
	if charge > 0.0 and absf(said.angle_to(to_ball)) > limit:
		if not rescue:
			_golf_said_aim = said.normalized()
			return false
		said = to_ball.normalized().rotated(clampf(to_ball.angle_to(said), -limit, limit))
	# A family that timed the shot (a door to pass) reckons it leaves
	# Rules.golf_fu_bot_lead(charge) s from now: the bot keeps to that (for a
	# "speed", the charge a power of 1 lets go at for it).
	var lead := Rules.golf_fu_bot_lead(charge)
	if charge > 0.0 and say.has("speed"):
		var speed := float(say["speed"])
		lead = Rules.golf_fu_bot_lead(clampf(Rules.golf_fu_charge_for_speed(speed, 1.0), GOLF_FU_MIN_SWING, Rules.GOLF_FU_BOT_CHARGE_MAX))
		charge = Rules.golf_fu_charge_for_speed(speed, me.stat("power"))
	elif charge > 0.0 and say.has("charge"):
		charge = float(say["charge"])
	if charge > 0.0:
		# A Swing stays a Swing (a tap goes straight away from the bot, not
		# along a family's aim): as soft as it gets, at the least.
		charge = _golf_swing_charge(me, maxf(charge, GOLF_FU_MIN_SWING))
	_golf_defer_ball = ball
	_golf_press(me, said, charge, f, 0, lead if bool(say.get("timed", false)) else -1.0)
	return true


## Golf-Fu: presses Swing for a shot along `aim` (at a rival: `fight` is its
## id), to be let go at charge `to` (0: at once, a tap): held for the ticks
## that charge takes (_golf_swinging), so the release lands as planned however
## late the inputs reach the fighter. Only from a standstill, and never inside
## a Combo's window (the press would be its next hit, the last a hard one).
## With a `lead` (s, >= 0) it lets go that long from now (at the network's
## usual input delay), waiting before it presses if its charge is quicker.
func _golf_press(me: Fighter, aim: Vector2, to: float, f: InputFrame, fight := 0, lead := -1.0) -> void:
	f.aim = aim
	if me.state != Fighter.State.NORMAL or me.combo_window > 0.0:
		return
	var ticks := _golf_swing_ticks(me, to) if to > 0.0 else 0
	_golf_charge_aim = aim
	_golf_fight = fight
	if lead >= 0.0:
		# The ball leaves as it is let go; a tap's, after its Combo hit's start-up.
		var leaves := ticks + 1 + Rules.NET_INPUT_DELAY
		var tap := Rules.combo_hit(me.animal, 1)
		if ticks == 0 and not tap.is_empty():
			leaves += roundi(float(tap["startup"]) / Rules.DT)
		var early := roundi(lead / Rules.DT) - leaves
		if early > 0:
			_golf_defer = early
			_golf_pending = ticks
			return
	_golf_start(ticks, f)


## Golf-Fu: presses Swing now, to hold it `ticks` more ticks.
func _golf_start(ticks: int, f: InputFrame) -> void:
	f.swing = true
	_golf_hold = ticks
	_golf_held = 1
	_golf_cool = Rules.BOT_INPUT_LAG_TICKS if ticks == 0 else 0


## Golf-Fu: one tick of a Swing being held (true), or of the wait after
## letting go of one, until the fighter has caught up with the inputs. While
## it charges it edges in on the ball, or follows the rival it swings at.
## Knocked out of it, it gives the Swing up.
func _golf_swinging(me: Fighter, ball: Vector2, at: Vector2, f: InputFrame) -> bool:
	if _golf_defer > 0 and (me.state != Fighter.State.NORMAL or ball.distance_to(_golf_defer_ball) > GOLF_FU_DEFER_MOVED):
		_golf_defer = 0  # knocked about, or its ball moved: the timed shot is off
		return false
	if _golf_defer > 0:
		# Waiting to press, so a timed shot leaves when its family reckoned. A
		# tap (it sends the ball straight away from the bot) faces the ball,
		# wherever the bot's last steps carried it meanwhile.
		if _golf_pending == 0 and _golf_fight == 0 and at.distance_to(ball) > 0.1:
			_golf_charge_aim = at.direction_to(ball)
		f.aim = _golf_charge_aim
		_golf_defer -= 1
		if _golf_defer == 0 and me.state == Fighter.State.NORMAL and me.combo_window <= 0.0:
			_golf_start(_golf_pending, f)
		return true
	if _golf_hold <= 0 and _golf_cool <= 0:
		return false
	var lag := Rules.BOT_INPUT_LAG_TICKS
	if _golf_held > lag and not me.state in [Fighter.State.NORMAL, Fighter.State.CHARGING, Fighter.State.SWING,
			Fighter.State.COMBO, Fighter.State.PROJECTILE]:
		_golf_hold = 0
		_golf_cool = 0
		return false
	var target := ball
	var keep := GOLF_FU_STAND
	if _golf_fight != 0:
		for o: Fighter in _golf_rival_fighters:
			if o.id == _golf_fight:
				target = Vector2(o.pos.x, o.pos.z)
				keep = me.stat("reach") * GOLF_FU_FIGHT_KEEP
				_golf_charge_aim = at.direction_to(target) if at.distance_to(target) > 0.1 else _golf_charge_aim
	f.aim = _golf_charge_aim
	if _golf_hold > 0:
		f.swing = true
		_golf_hold -= 1
		_golf_held += 1
		if _golf_hold == 0:
			_golf_cool = lag
		if at.distance_to(target) > keep:
			f.move = at.direction_to(target)
		return true
	_golf_cool -= 1
	if _golf_cool <= 0:
		_golf_fight = 0
	return true


## Golf-Fu, on the way to its ball (not about to play it): a rival in Swing
## reach in front of it may get a charged Swing (Rules.GOLF_FU_BOT_FIGHT_*,
## keener on harder levels). Never with its own ball near enough to be
## struck too. True if it started one.
func _golf_fight_on_the_way(me: Fighter, course: GolfFu, ball: Vector2, at: Vector2, resting: bool, f: InputFrame) -> bool:
	if me.state != Fighter.State.NORMAL or me.combo_window > 0.0 or course.clock < _golf_fight_after:
		return false
	var reach := me.stat("reach")
	if at.distance_to(ball) < reach + Rules.GOLF_FU_BOT_FIGHT_BALL_CLEAR or (resting and at.distance_to(ball) < GOLF_FU_STAND * 2.0):
		return false
	for o: Fighter in _golf_rival_fighters:
		if o.state == Fighter.State.DODGE or o.respawn_protection > 0.0 or absf(o.pos.y - me.pos.y) > GOLF_FU_FIGHT_HEIGHT:
			continue
		var to := Vector2(o.pos.x, o.pos.z) - at
		if to.length() > reach + o.stat("radius") - GOLF_FU_FIGHT_INSIDE:
			continue
		if _rng.randf() >= Rules.GOLF_FU_BOT_FIGHT_CHANCE * float(_golf_level()["fight"]):
			return false
		var lo: float = Rules.GOLF_FU_BOT_FIGHT_CHARGE.x
		var hi: float = Rules.GOLF_FU_BOT_FIGHT_CHARGE.y
		_golf_press(me, to.normalized(), _golf_swing_charge(me, _rng.randf_range(lo, hi)), f, o.id)
		_golf_fight_after = course.clock + Rules.GOLF_FU_BOT_FIGHT_REST
		return f.swing
	return false


## Golf-Fu's winding holes: the furthest point along the path (up to
## Rules.GOLF_FU_BOT_SIGHT m on, its level's share of it) the ball can roll to
## straight (GolfFu.sight_ahead) without running into anything solid on the
## way (a Bumper, a Slider, a raised Riser): one that is in the way pulls the
## aim back along the path, GolfFuSight.SIGHT_STEP m at a time.
func _golf_sight(course: GolfFu, ball: Vector2) -> Vector2:
	var room := Rules.GONG_BALL_RADIUS + GOLF_FU_LINE_ROOM
	var ahead := Rules.GOLF_FU_BOT_SIGHT * float(_golf_level()["sight"])
	var aim := course.sight_ahead(ball, room, ahead)
	var solids := _golf_solids_soon(course)
	var s0 := course.progress_at(ball)
	for k in Rules.GOLF_FU_BOT_SIGHT_TRIES:
		if not _golf_line_hits_solid(solids, ball, aim, room):
			break
		ahead = course.progress_at(aim) - s0 - GolfFuSight.SIGHT_STEP
		if ahead < GolfFuSight.SIGHT_STEP:
			break
		aim = course.sight_ahead(ball, room, ahead)
	return aim


## Everything solid on the course now and over the next few seconds
## (Rules.GOLF_FU_BOT_SOLID_LOOK): a Riser down now may be up when the ball
## gets there.
static func _golf_solids_soon(course: GolfFu) -> Array:
	var out: Array = []
	for later: float in Rules.GOLF_FU_BOT_SOLID_LOOK:
		out.append_array(course.solids(course.clock + later))
	return out


## Whether a ball rolled straight from `from` to `to` would run into a solid
## (from GolfFu.solids(): one taller than a Riser's step, standing still; a
## Slider will have moved on by the time the ball gets there) with `room` m
## to spare past its radius. One the ball starts against does not count.
static func _golf_line_hits_solid(solids: Array, from: Vector2, to: Vector2, room: float) -> bool:
	for solid: Array in solids:
		if float(solid[GolfFuSolids.TOP]) <= Rules.GOLF_FU_RISER_STEP \
				or (solid[GolfFuSolids.VELOCITY] as Vector2).length_squared() > 0.0001:
			continue
		var p: Vector2 = solid[GolfFuSolids.A]
		var q: Vector2 = solid[GolfFuSolids.B]
		var reach := float(solid[GolfFuSolids.RADIUS]) + room
		var pts := Geometry2D.get_closest_points_between_segments(from, to, p, q)
		if (pts[0] as Vector2).distance_to(pts[1] as Vector2) >= reach:
			continue
		if Geometry2D.get_closest_point_to_segment(from, p, q).distance_to(from) < reach + 0.05:
			continue  # it starts against this one: the shot plays away from it
		return true
	return false


## This bot's level's Golf-Fu numbers (Rules.GOLF_FU_BOT_LEVELS).
func _golf_level() -> Dictionary:
	return Rules.GOLF_FU_BOT_LEVELS.get(level, Rules.GOLF_FU_BOT_LEVELS[Rules.BOT_DEFAULT_LEVEL])


## Golf-Fu's last resort (watchdog plan 2): always plays the ball. A Swing
## (as soft as the way allows) toward the centreline GOLF_FU_RESCUE_LEAD m on along the path (on the
## strip, the route's next goal), from straight behind if there is room, else
## from wherever the bot reaches the ball, aimed as near that line as the ball
## in its arc allows.
func _golf_rescue(me: Fighter, course: GolfFu, own_ball: GongBall, goal: Vector2, resting: bool, f: InputFrame) -> void:
	var ball := Vector2(own_ball.pos.x, own_ball.pos.z)
	var spec := course.layout()
	var at := Vector2(me.pos.x, me.pos.z)
	var target := goal
	if GolfFu.winds(spec):
		var cup: Vector2 = spec["cup"]
		var along := float(GolfFu.path_nearest(spec, ball)[1])
		target = cup
		if float(GolfFu.path_nearest(spec, cup)[1]) - along > GOLF_FU_RESCUE_LEAD:
			target = GolfFu.path_at(spec, along + GOLF_FU_RESCUE_LEAD)[0]
	var shot := ball.direction_to(target)
	var to_ball := ball - at
	var radius := me.stat("radius")
	var half_arc := deg_to_rad(Rules.SWING_ARC_DEG * me.mod("swing_arc") * 0.5)
	if to_ball.length() < me.stat("reach") + Rules.GONG_BALL_RADIUS - 0.12 and resting:
		var limit := half_arc - 0.15
		var cup: Vector2 = spec["cup"]
		var gentle := _golf_gentle(me, ball.distance_to(cup)) if target == cup else -1.0
		var aim := to_ball.normalized().rotated(clampf(to_ball.angle_to(shot), -limit, limit))
		if _golf_shot(me, course, ball, aim, _golf_power(me, course, own_ball, target, gentle), f, true):
			return
	var room := Rules.GOLF_FU_HALF - Vector2.ONE * (radius + 0.1)
	var stand := _golf_stand(course, ball, shot, radius, half_arc, room)
	var to := ball + stand * GOLF_FU_STAND if stand != Vector2.ZERO else ball
	if GolfFu.winds(spec):
		f.move = _golf_fu_walk(me, course, at, to)
	else:
		to = to.clamp(-room, room)
		f.move = _golf_round_solids(course, at, to, radius, at.direction_to(to))
	f.aim = shot
	_golf_unstick(me, course, f)


## Golf-Fu's no-progress watchdog, every tick: a new hole starts afresh; a
## ball come to rest nearer the cup (along the path) clears it; once it has
## rested GOLF_FU_STUCK_TIME s without (counted at the rate `idle`: 1 beside it,
## GOLF_FU_STUCK_FAR_RATE kept from it, 0 while it rolls), the bot moves on to its next plan
## (_golf_stuck: 1, then 2, then 1 again...), with a seeded turn of the line
## for plan 1, drawn again at each new rest spot.
func _golf_watch(course: GolfFu, ball: Vector2, idle: float, fresh: bool, new_hole: bool) -> void:
	if new_hole:
		_golf_hold = 0
		_golf_cool = 0
		_golf_defer = 0
		_golf_fight = 0
		_golf_fight_after = 0.0
		_golf_best = INF
		_golf_idle = 0.0
		_golf_stuck = 0
		_golf_turn = 0.0
		_golf_detour = -1
	if fresh:
		var left := course.to_cup(ball)
		if left < _golf_best - minf(GOLF_FU_STUCK_GAIN, _golf_best * 0.3):
			_golf_best = left
			_golf_idle = 0.0
			_golf_stuck = 0
			_golf_turn = 0.0
	_golf_idle += Rules.DT * idle
	if _golf_idle > GOLF_FU_STUCK_TIME:
		_golf_stuck = 2 if _golf_stuck == 1 else 1
		_golf_idle = 0.0
		_golf_detour = -1  # picked again, the other way round (_golf_round_solids)
		fresh = true
	if fresh and _golf_stuck == 1:
		_golf_turn = _rng.randf_range(-GOLF_FU_STUCK_TURN, GOLF_FU_STUCK_TURN)


## Which way from the ball a bot stands to play `shot` (a unit vector from
## the ball): straight behind it, or turned off the line within its Swing's
## arc, on the floor and clear of anything solid. ZERO if nowhere will do.
func _golf_stand(course: GolfFu, ball: Vector2, shot: Vector2, radius: float, half_arc: float, room: Vector2) -> Vector2:
	var solids := course.solids(course.clock)
	for turn: float in GOLF_FU_STAND_TURNS:
		if absf(turn) > half_arc - 0.15:
			continue
		var dir := (-shot).rotated(turn)
		if _golf_spot_free(course, ball + dir * GOLF_FU_STAND, radius, room, solids):
			return dir
	return Vector2.ZERO


## Whether a fighter of this radius can stand at `spot`: on the floor (the
## strip: within `room` of the middle) and clear of anything solid.
func _golf_spot_free(course: GolfFu, spot: Vector2, radius: float, room: Vector2, solids: Array = []) -> bool:
	if GolfFu.winds(course.layout()):
		if not course.on_floor(spot, 0.0, radius + 0.1):
			return false
	elif absf(spot.x) > room.x or absf(spot.y) > room.y:
		return false
	if solids.is_empty():
		solids = course.solids(course.clock)
	return not _golf_in_solid(solids, spot, radius + GOLF_FU_SOLID_ROOM + 0.05)


## Whether a fighter of this radius at `spot` would stand in something solid
## (a Bumper, a Slider or a raised Riser; from GolfFu.solids()).
static func _golf_in_solid(solids: Array, spot: Vector2, radius: float) -> bool:
	for solid: Array in solids:
		if float(solid[2]) <= Rules.GOLF_FU_RISER_STEP:
			continue
		var limit := float(solid[1]) + radius
		if spot.distance_squared_to(solid[0] as Vector2) < limit * limit:
			return true
	return false


## Which way to walk toward `to` on a winding hole: kept inside the rails,
## and along the path while the straight way would cross the void; round
## anything solid in the way. A spot on a floor piece (a ball resting on a
## Bridge) is reached along the piece, from its end on this side.
func _golf_fu_walk(me: Fighter, course: GolfFu, at: Vector2, to: Vector2) -> Vector2:
	var brake := _golf_brake(me, course, at)
	if brake != Vector2.ZERO:
		return brake
	var spec := course.layout()
	var room := me.stat("radius") + GOLF_FU_RAIL_ROOM
	var walk_room := me.stat("radius") + 0.2
	# The gimmick families' say: somewhere else to go, pieces to keep off.
	to = course.bot_goal(me.id, at, to)
	var skip := course.bot_keep_off(me.id, at, _golf_rivals)
	var k := GolfFuFloor.piece_under(course, spec, to)
	if k < 0 and GolfFuFloor.piece_under(course, spec, at) < 0 and GolfFuPath.edge_room(spec, to) < 0.0:
		k = _golf_fu_piece_near(spec, to)  # just off a piece's side: onto it, not the Leg beyond
	if skip.has(k):
		k = -1
	if k >= 0:
		var piece: Dictionary = spec["floors"][k]
		var axis := Geometry2D.get_closest_point_to_segment(to, piece["a"], piece["b"])
		var keep := maxf(0.0, float(piece["half"]) - room)
		if to.distance_to(axis) > keep:
			to = axis + axis.direction_to(to) * keep
		# Clear to it, on it already, or on its middle line at its mouth: straight there.
		if _golf_walkable(spec, at, to, walk_room, skip) or GolfFuFloor.piece_under(course, spec, at) == k \
				or GolfFuFloor.room_on(piece, at) >= keep:
			return _golf_round_solids(course, at, to, me.stat("radius"), at.direction_to(to))
		# Off it: to its end on this side first (on the band, by the path).
		var mine_s := course.progress_at(at)
		to = piece["a"] if absf(mine_s - float(piece["s_a"])) <= absf(mine_s - float(piece["s_b"])) else piece["b"]
	else:
		var nearest := GolfFu.path_nearest(spec, to)
		var near: Vector2 = nearest[0]
		var keep := GolfFu.width_at(spec, float(nearest[1])) - room
		if to.distance_to(near) > keep:
			to = near + near.direction_to(to) * keep
	if _golf_walkable(spec, at, to, walk_room, skip):
		return _golf_round_solids(course, at, to, me.stat("radius"), at.direction_to(to))
	var here := GolfFuFloor.piece_under(course, spec, at)
	if here >= 0:
		# On a piece, going somewhere else: along it to the end nearer there.
		var on: Dictionary = spec["floors"][here]
		var theirs_s := course.progress_at(to)
		var end: Vector2 = on["a"] if absf(theirs_s - float(on["s_a"])) <= absf(theirs_s - float(on["s_b"])) else on["b"]
		return at.direction_to(end)
	var mine := course.progress_at(at)
	var theirs := course.progress_at(to)
	var step := clampf(theirs - mine, -GOLF_FU_WALK_LEAD, GOLF_FU_WALK_LEAD)
	var ahead: Vector2 = GolfFu.path_at(spec, mine + step)[0]
	return _golf_round_solids(course, at, ahead, me.stat("radius"), at.direction_to(ahead))


## Whether a fighter walks straight from `from` to `to` on a winding hole's
## floor (the band or a floor piece) with `room` to spare. Unlike
## GolfFu.clear_line (a ball's line) it minds only the edge: a fighter may
## wade a lost-ball zone or pass an edge with no rail. Floor pieces in `skip`
## (a gimmick family's GolfFu.bot_keep_off) are not floor for it.
static func _golf_walkable(spec: Dictionary, from: Vector2, to: Vector2, room: float, skip: Array = []) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / GolfFu.LINE_STEP))
	var pieces: Array = spec.get("floors", [])
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		if skip.is_empty():
			if GolfFuFloor.room(null, spec, p) < room:
				return false
			continue
		var best := GolfFuPath.edge_room(spec, p)
		for i in pieces.size():
			if not skip.has(i):
				best = maxf(best, GolfFuFloor.room_on(pieces[i], p))
		if best < room:
			return false
	return true


## The way to walk from `at` toward `to`: `way` unless a solid (a Bumper, a
## Slider or a raised Riser) stands across it, then just past the side of the
## nearest such one that the way passes it on, kept while it is in the way
## (else, with the goal right behind it, the side would flip every tick).
func _golf_round_solids(course: GolfFu, at: Vector2, to: Vector2, radius: float, way: Vector2) -> Vector2:
	var reach := at.distance_to(to)
	var nearest := INF
	var pick := -1
	var solids := course.solids(course.clock)
	for i in solids.size():
		var solid: Array = solids[i]
		if float(solid[2]) <= Rules.GOLF_FU_RISER_STEP:
			continue
		var d := (solid[0] as Vector2) - at
		var along := d.dot(way)
		if along <= 0.0 or along > reach + float(solid[1]) or along >= nearest \
				or absf(way.cross(d)) >= float(solid[1]) + radius + GOLF_FU_SOLID_ROOM:
			continue
		nearest = along
		pick = i
	if pick < 0:
		_golf_detour = -1
		return way
	var d := (solids[pick][0] as Vector2) - at
	if pick != _golf_detour:
		_golf_detour = pick
		_golf_detour_turn = 1.0 if way.cross(d) <= 0.0 else -1.0  # the solid on the left: pass it on the right
		if _golf_stuck == 1:
			_golf_detour_turn = -_golf_detour_turn  # a fresh plan: the other way round
	var limit := float(solids[pick][1]) + radius + GOLF_FU_SOLID_ROOM
	var dist := d.length()
	if dist <= limit:
		return (d.normalized().rotated(_golf_detour_turn * PI * 0.5) - d.normalized() * 0.3).normalized()
	return d.normalized().rotated(_golf_detour_turn * asin(limit / dist))


## The charge a Golf-Fu Swing is let go at for about `power`: what its
## _golf_swing_ticks give.
func _golf_swing_charge(me: Fighter, power: float) -> float:
	return _golf_swing_ticks(me, power) * Rules.DT / me.stat("charge_time")


## The ticks a Golf-Fu bot holds Swing after its press for a Swing of about
## charge `power` (it lets go at that many ticks' charge): the nearest that is
## neither a tap (a Combo's first hit: let go within Rules.COMBO_TAP_TIME) nor
## at the halfway mark (Rules.projectile_ready: the projectile), nor a full
## charge (a spin) unless `power` is one.
func _golf_swing_ticks(me: Fighter, power: float) -> int:
	return Rules.golf_fu_bot_swing_ticks(power, me.stat("charge_time"), me.has_combo())


## The floor piece whose side this spot (off the floor) is nearest, within
## a ball's reach of it, or -1.
func _golf_fu_piece_near(spec: Dictionary, at: Vector2) -> int:
	var pieces: Array = spec.get("floors", [])
	var best := -1
	var best_room := -GOLF_FU_PIECE_REACH
	for i in pieces.size():
		var r := GolfFuFloor.room_on(pieces[i], at)
		if r > best_room:
			best = i
			best_room = r
	return best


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
			_think_classic(me, [{"pos": foe.pos, "state": foe.state}], sim.arena_radius, f, pitch)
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
	if _gong_trap(me, pitch, at, ball, f) or _gong_dribble(sim, me, pitch, at, ball, goal, f):
		return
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
		f.dribble = pitch.dribbling(me.id)  # shooting from the dribble: keep it at the feet through the charge
		return
	var behind := ball - shot * 1.65
	if to_ball.dot(shot) < 0.15 and to_ball.length() < 3.2:
		var across := Vector2(-shot.y, shot.x)
		behind += across * (1.7 if across.dot(at - ball) >= 0.0 else -1.7)
	f.move = at.direction_to(_on_pitch(behind, me))
	f.aim = to_ball.normalized()


## A ball coming in fast along the ground: press the dribble button just
## before it arrives (GONG_TRAP_LEAD), to trap it. Whether it pressed.
func _gong_trap(me: Fighter, pitch: GongGolf, at: Vector2, ball: Vector2, f: InputFrame) -> bool:
	if me.state != Fighter.State.NORMAL or me.trap_cooldown > 0.0 or me.trap_window > 0.0 \
			or pitch.ball.pos.y > Rules.GONG_TRAP_HEIGHT:
		return false
	var flat := Vector2(pitch.ball.vel.x, pitch.ball.vel.z)
	var to_me := at - ball
	var coming := flat.dot(to_me.normalized()) if to_me.length() > 0.01 else 0.0
	if coming < Rules.GONG_TRAP_MIN_CLOSING + 1.0:
		return false
	var gap := to_me.length() - me.stat("radius") - Rules.GONG_BALL_RADIUS - Rules.GONG_TRAP_REACH
	if gap > coming * GONG_TRAP_LEAD or _rng.randf() > GONG_TRAP_KEEN:
		return false
	f.dribble = not me.prev_dribble  # a fresh press, never a hold
	f.aim = -to_me.normalized()
	return f.dribble


## Gongball's held dribble, far from the gong it attacks with nobody near the
## ball: walk up behind the slow ball, hold the dribble button and walk it up
## the pitch toward the gong; let go to shoot once close or pressed, which
## falls through to the usual Swing (still held through the charge). Whether it
## handled this tick.
func _gong_dribble(sim: RoundSim, me: Fighter, pitch: GongGolf, at: Vector2, ball: Vector2, goal: Vector2,
		f: InputFrame) -> bool:
	if at.distance_to(goal) < GONG_DRIBBLE_FROM or pitch.ball.pos.y > Rules.PROP_CONTACT_HEIGHT:
		return false
	for o: Fighter in sim.fighters.values():
		if o != me and o.is_in() and not sim.is_ally(me, o) and Vector2(o.pos.x, o.pos.z).distance_to(ball) < GONG_DRIBBLE_CLEAR:
			return false
	if pitch.dribbling(me.id):
		f.dribble = true
		f.move = at.direction_to(_on_pitch(goal, me))
		f.aim = f.move
		return true
	var lined := (ball - at).normalized().dot(at.direction_to(goal)) > GONG_DRIBBLE_LINED
	var flat := Vector2(pitch.ball.vel.x, pitch.ball.vel.z)
	if pitch.holder != GongGolf.NOBODY or not lined or flat.length() > Rules.GONG_DRIBBLE_HOLD_CATCH \
			or me.state != Fighter.State.NORMAL:
		return false
	f.aim = (ball - at).normalized()
	f.move = f.aim  # walk up behind it, holding once it is at the feet
	f.dribble = at.distance_to(ball) < me.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.GONG_DRIBBLE_HOLD_REACH
	return true


## The spot, moved onto the pitch clear of the walls and the sidelines.
func _on_pitch(spot: Vector2, me: Fighter) -> Vector2:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * (me.stat("radius") + GONG_SIDELINE_MARGIN)
	return spot.clamp(-half, half)


## Vanished in its Hair Clone: slip round to the far side of the opponent
## nearest the decoy, and reappear (so the decoy spins) as soon as that
## opponent stands within the decoy's spin, or when it is in place behind them;
## or, with that opponent out of the spin but within the staff's reach,
## reappear by Swing with the staff strike.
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
	elif early and me2.distance_to(target) < me.sig_value("staff_range") * 0.8:
		f.swing = true  # out of the decoy's spin but in the staff's reach: reappear striking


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
## like a Parry). Pouch Punch: bounds in only when it would land in jabbing
## range of the opponent, and never toward an edge it would fall off.
func _medium_signature(me: Fighter, to: Vector2, target_state: int, arena_radius: float, f: InputFrame,
		hazard: Hazard = null) -> void:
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
			if me.state == Fighter.State.SIGNATURE or not me.can_signature():
				return
			var sensible := _bound_sensible(me, to, arena_radius, hazard, f)
			f.signature = sensible and (f.signature or _rng.randf() < SIG_CHANCE * (BOUND_KEEN - 1.0))
			if f.signature:
				f.swing = false


## Whether Pouch Punch is worth pressing now, aimed along f.aim: its bound
## (fixed `hop` m along the aim) lands within BOUND_LAND_REACH of the opponent
## (to: from me to it), and both the landing and the end of the flurry's step-in
## are at least BOUND_EDGE_MARGIN inside the floor. Without a bound: only up close.
func _bound_sensible(me: Fighter, to: Vector2, arena_radius: float, hazard: Hazard, f: InputFrame) -> bool:
	var s := me.signature()
	var hop := float(s.get("hop", 0.0))
	if hop <= 0.0:
		return to.length() <= FLURRY_RANGE
	var dir := f.aim.normalized() if f.aim.length_squared() > 0.0001 else to.normalized()
	if (to - dir * hop).length() > BOUND_LAND_REACH:
		return false
	var land := float(s.get("crouch", 0.0)) + float(s.get("hop_time", 0.0))
	var step := float(s.get("step", 0.0)) * maxf(0.0, float(s.get("plant", 0.0)) - land)
	var at := Vector2(me.pos.x, me.pos.z)
	for d: float in [hop, hop + step]:
		var p := at + dir * d
		var safe := hazard.on_floor(p, arena_radius, BOUND_EDGE_MARGIN) if hazard != null \
			else p.length() + BOUND_EDGE_MARGIN <= arena_radius
		if not safe:
			return false
	return true


## How far from half charge (in charge) a release must be to stay a Swing, not
## the projectile (Rules.projectile_ready), with a tick to spare.
func _projectile_margin(me: Fighter) -> float:
	var time := me.stat("charge_time")
	return (Rules.PROJECTILE_WINDOW + Rules.DT) / time if time > 0.0 else 0.1


## Golf-Fu, on a skid (a grip that follows the stick only so fast): the way
## to walk to stop before the floor's edge, if the bot's slide would carry it
## off (ZERO: no need).
func _golf_brake(me: Fighter, course: GolfFu, at: Vector2) -> Vector2:
	var g := course.grip(me.id, me.pos)
	var v := Vector2(me.vel.x, me.vel.z)
	if g <= 0.0 or v.length() < 0.5:
		return Vector2.ZERO
	var stop := at + v.normalized() * (v.length_squared() / (2.0 * g) + GOLF_FU_BRAKE_ROOM)
	return Vector2.ZERO if course.on_floor(stop, 0.0) else -v.normalized()
