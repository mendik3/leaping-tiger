class_name OctopusBoss
extends Boss
## Master Eight-Iron, the Giant Octopus: Boss Rush's second rung
## (docs/boss-octopus.md, Rules.OCTOPUS_*), fought on the Drifting Junk
## (JunkDeck). A snobbish golf pro: its head and mantle rise over the stern
## rail, and four tentacles grip the rail, each holding a golf club. It never
## walks: a tentacle moving to another grip spot lets go, sinks and slithers
## along the hull outside the rail (OCTOPUS_TENTACLE_TRAVEL_SPEED) and rises
## there; meanwhile it is under the rail, and the Telegraph waits for it.
##
## - IDLE: it rests, then picks a move (its seeded RNG; its first is a swing).
## - PRACTICE (the Telegraph): a tentacle moves to the rail spot nearest its
##   target and practice-swings, its arc marked on the deck; then SWING: the
##   club lands OCTOPUS_SWING_LAND in, hitting every fighter in the arc hard (a
##   Smash on a drained one). In its Rage two tentacles swing at once, after a
##   shorter Telegraph. The
##   fight's first swing (and again after OCTOPUS_LESSON_REPEAT swings with no
##   clash) is the lesson swing: a slower Telegraph and a prompt on the HUD.
## - Bare-tentacle lashes: a bare tentacle (no club) alternates a wide SWEEP
##   that knocks fighters toward the rail and a SLAM down a long strip whose
##   shockwave drains Balance nearby. They use the swing's acts (PRACTICE is
##   their Telegraph, SWING their landing), told apart by sw_kind (Lash).
## - Tentacle grab: GRAB_WINDUP (the Telegraph: a circle on the deck where a
##   fighter stood), then GRAB: the fighter caught in it is dragged toward its
##   beak and bitten, unless teammates strike the tentacle enough to free it.
## - Club clash: any Swing that reaches the swinging club within
##   OCTOPUS_CLASH_WINDOW of its landing knocks the club loose (a charged one
##   also Stuns it: CLASH; else it only reels: REEL), and so does the Parry
##   disarm: any Parry (no timing window) as the club lands, by a fighter it
##   would hit or in reach of the club (REEL). Two
##   clashers on one swing: a double stun. The club lands on the deck, where
##   a Swing can whack it overboard (cosmetic). The tentacle is bare: a Part
##   that strikes can sever, gone for the fight. Strikes on an armed tentacle
##   or its head outside an opening bounce off (an "octopus_tink": BLOCKED).
## - Caddy crabs: a while after a tentacle goes bare, a crab scuttles out of
##   its caddy bag with a spare club and runs along the rail to it; when it
##   arrives the tentacle re-grips. A Swing knocks a crab far (overboard, club
##   and all, more often than not); a running crab nips fighters in its path.
##   A fixed pool, as ADR 0015's shots.
## - HEAVE_WINDUP (the Telegraph: two tentacles tense on the rail nearest the
##   team), then the heave runs alongside its other moves: it pulls that rail
##   down through JunkDeck.heave(), weaker with every severed tentacle. While
##   the deck leans far enough, waves wash over the low side (each Telegraphed),
##   shoving the fighters there toward the sea.
## - INK_WINDUP (it rears; the Telegraph: a target circle where a fighter
##   stood), then an ink blob arcs through the air onto the circle: its splat
##   strikes everyone in it, and the round toxic puddle it leaves ("the
##   rough") spreads, slows and drains anyone standing in it, and shrinks as
##   it dries.
## - Alongside its moves, from the start, its head keeps playing golf:
##   "Fore!" tee shots every few seconds (the Telegraph: its lane marked, then
##   a barrel driven down the lane, striking fighters in its path; a Swing
##   golfs it back at its face, where an armed tentacle covering its path
##   keeps goal and swats it away (harmless); only past bare or severed ones
##   does it hit: damage, and STUNNED),
##   and chip shots putted at the fighter farthest away (a short aim line,
##   then a golf ball; a Swing or a Parry sends it back at its face). Fixed
##   pools too.
## - Below OCTOPUS_BACK_NINE_AT, the back nine: an INTERLUDE (it changes clubs,
##   the deck's cargo comes loose), and its tee shots come faster.
## - STUNNED when a returned shot reaches its face (a golfed-back barrel past
##   its goalies, or a chip shot sent back): its head flops onto the deck and
##   every strike does full damage. Nothing else Stuns it unseen.
## - RAGE below Rules.OCTOPUS_RAGE_AT: outraged a moment (one eye flickers
##   green), then shorter Telegraphs, two swings at once, more heaves, crabs
##   in pairs, fans of barrels, faster tee and chip shots.
## - The Crumbling rim at 2/3 and 1/3 of its health; DEFEATED when its health
##   is gone (it slides back into the sea).
## - Taunts: it says a line at its moments ("octopus_taunt"), picked by a
##   second seeded RNG so what it says never changes what it does.
##
## Deterministic like every Boss (ADR 0014): plain variables and packed
## arrays, its own seeded RNGs, fighters read in RoundSim's order.

## New acts go at the end (the client maps each to a clip by number).
enum Act { IDLE, PRACTICE, SWING, HEAVE_WINDUP, INK_WINDUP, INK, CLASH, STUNNED, RECOVER, RAGE, DEFEATED,
	REEL, TEE, DAZED, INTERLUDE, GRAB_WINDUP, GRAB }
## (TEE is no longer an act of its own: tee shots run alongside its moves.)
## What a swing is: a club swing, or a bare tentacle's sweep or slam.
enum Lash { CLUB, SWEEP, SLAM }
## A chip shot's slot: empty, aiming (its short aim line), rolling, putted back.
enum Chip { FREE, AIM, ROLL, BACK }
## A tentacle's grip: holding a club, bare, or severed for the fight.
enum Grip { ARMED, BARE, SEVERED }
## A caddy crab's slot: empty, running (to a tentacle, or home to the bag),
## knocked flying, or dazed where it landed.
enum Crab { FREE, RUN, FLY, DAZED }
## A barrel's slot: empty, on the tee, driven down its lane, golfed back,
## swatted away by a goalie tentacle (harmless, rolling overboard).
enum Barrel { FREE, TEED, DRIVEN, RETURNED, SWATTED }

const TENTACLES := 4
## Mixed into the Match's seed for its Taunts' own RNG.
const TAUNT_SALT := 0x0c70

var act: int = Act.IDLE
var act_time: float = 0.0
## How long the act lasts (its rest, Telegraph or stun).
var act_len: float = Rules.OCTOPUS_IDLE_TIME
## The deck's rim radius now (the Crumbling rim): its head and grips follow it.
var rim: float = 0.0
## How far its head has flopped onto the deck (0 up .. 1 down, Stunned).
var flop: float = 0.0
var raging: bool = false
## Its pace against a crowd: its rests and the gaps between its tee and chip
## shots are this share of their solo length (1 alone, shorter with more
## fighters: Rules.OCTOPUS_CROWD_PACE).
var pace: float = 1.0
## Annoyed tentacles: BLOCKED strikes on each armed one since it last turned on
## anyone, the tentacle that will turn on its attacker next (-1: none) and that
## fighter, whether the swing now is such a one, and seconds before another
## tentacle may be annoyed.
var annoy_hits := PackedInt32Array([0, 0, 0, 0])
var annoy_k: int = -1
var annoy_id: int = NO_TARGET
var annoyed_swing: bool = false
var annoy_cool: float = 0.0
var moves: int = 0
var last_target: int = NO_TARGET
## The Part a strike is reaching now (aim_from): a tentacle, or -1 its head.
var aimed_part: int = -1
## Per tentacle: its grip spot (JunkDeck rail spot) it holds or is heading
## to, where along the rail it is now (an angle, rad), Grip, health as a
## Part, and seconds before a crab sets out for a bare one.
var t_grip := PackedInt32Array()
var t_ang := PackedFloat32Array()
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
var sw_kind := PackedInt32Array()
var swing_no: int = 0
## Bare-tentacle lashes so far (even: the next is a sweep; odd: a slam).
var bare_no: int = 0
## The tentacle grab: its tentacle (-1: none), the fighter held (NO_TARGET
## while it rears), the circle's middle and what strikes must still deal to
## free the fighter.
var grab_k: int = -1
var grab_id: int = NO_TARGET
var grab_at: Vector2 = Vector2.ZERO
var grab_hp: float = 0.0
## Tee shots alongside its moves: seconds to the next, the teed barrels'
## Telegraph left and its length, and how many it has teed up.
var tee_wait: float = Rules.OCTOPUS_TEE_FIRST
var tee_left: float = 0.0
var tee_len: float = 0.0
var tee_no: int = 0
## Chip shots, a fixed pool of Rules.OCTOPUS_CHIP_MAX: Chip state, where, its
## direction (unit), seconds (of aim left, or rolling), the fighter aimed at,
## who sent it back, a serial; and seconds to the next.
var chip_state := PackedInt32Array()
var chip_pos := PackedVector2Array()
var chip_dir := PackedVector2Array()
var chip_t := PackedFloat32Array()
var chip_who := PackedInt32Array()
var chip_by := PackedInt32Array()
var chip_serial := PackedInt32Array()
var chip_wait: float = Rules.OCTOPUS_CHIP_FIRST
## Waves over the low rail: seconds of the coming wave's build-up left (0:
## none coming), seconds before another may build, and the low side it hits.
var wave_left: float = 0.0
var wave_wait: float = 0.0
var wave_dir: Vector2 = Vector2(0, 1)
var landed: bool = false
## Whether this swing is the lesson swing, and swings since the last clash.
var lesson: bool = false
var since_clash: int = 0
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
## The coming ink blob (INK_WINDUP): from its mouth to the target circle;
## then the blob in the air: from, to, and seconds of flight left (0: none).
var ink_from: Vector2 = Vector2.ZERO
var ink_to: Vector2 = Vector2.ZERO
var blob_from: Vector2 = Vector2.ZERO
var blob_to: Vector2 = Vector2.ZERO
var blob_left: float = 0.0
## Ink puddles on the deck: {"x", "z", "age", "left"} (seconds since it
## landed, and before it dries).
var ink: Array[Dictionary] = []
## Knocked-away clubs: {"x", "z", "fx", "fz", "tx", "tz", "fly" (s of flight
## left), "vx", "vz"}.
var clubs: Array[Dictionary] = []
## The back nine: begun, and its Interlude still to come.
var back_nine: bool = false
var interlude_due: bool = false
## Caddy crabs, a fixed pool of Rules.OCTOPUS_CRAB_MAX: Crab state, where,
## velocity (flying), the tentacle it carries a club to (-1: home to the
## bag), seconds (of flight or daze left), and a serial the client follows.
var crab_state := PackedInt32Array()
var crab_pos := PackedVector2Array()
var crab_vel := PackedVector2Array()
var crab_k := PackedInt32Array()
var crab_t := PackedFloat32Array()
var crab_serial := PackedInt32Array()
## Seconds before each crab may nip a fighter again.
var crab_nip := PackedFloat32Array()
## Barrels, a fixed pool of Rules.OCTOPUS_BARREL_MAX: Barrel state, where,
## velocity, seconds since driven, fighters it has struck (bits by their
## place in RoundSim.fighters), who golfed it back, and a serial.
var barrel_state := PackedInt32Array()
var barrel_pos := PackedVector2Array()
var barrel_vel := PackedVector2Array()
var barrel_t := PackedFloat32Array()
var barrel_mask := PackedInt32Array()
var barrel_by := PackedInt32Array()
var barrel_serial := PackedInt32Array()
## A golfed-back barrel's goalie (the tentacle reaching to swat it, -1: none)
## and where it will catch it.
var barrel_goalie := PackedInt32Array()
var barrel_catch := PackedVector2Array()
var serials: int = 0
## The tee shot coming (TEE): the tee and each lane's direction.
var tee_at: Vector2 = Vector2.ZERO
var tee_dirs := PackedVector2Array()
## Its Taunts: the latest [moment, line, how many so far], when it was said
## (RoundSim.fight_time), its last BLOCKED one, its opening and low-health
## lines said, and the line last said per moment (built in the order said).
var taunt: Array = ["", 0, 0]
var taunt_at: float = -99.0
var blocked_at: float = -99.0
var opened: bool = false
var low_said: bool = false
var _said: Dictionary = {}
var _taunt_rng := RandomNumberGenerator.new()


func begin(fighters: int) -> void:
	var table := Rules.OCTOPUS_HEALTH_BY_TEAM
	var n := clampi(fighters, 1, table.size())
	max_health = table[n - 1] + Rules.OCTOPUS_HEALTH_PER_FIGHTER * float(maxi(fighters - table.size(), 0))
	pace = Rules.OCTOPUS_CROWD_PACE[clampi(fighters, 1, Rules.OCTOPUS_CROWD_PACE.size()) - 1]
	health = max_health
	rim = float(Rules.boss("octopus").get("radius", Rules.OCTOPUS_RIM_FALLBACK))
	t_hp_max = Rules.OCTOPUS_TENTACLE_HEALTH * (1.0 + Rules.OCTOPUS_TENTACLE_HEALTH_PER_FIGHTER * float(maxi(fighters - 1, 0)))
	for k in TENTACLES:
		t_grip.append(Rules.OCTOPUS_START_GRIPS[k])
		t_ang.append(JunkDeck.grip_dir(Rules.OCTOPUS_START_GRIPS[k]).angle())
		t_state.append(Grip.ARMED)
		t_hp.append(t_hp_max)
		t_regrip.append(0.0)
	for i in Rules.OCTOPUS_CRAB_MAX:
		crab_state.append(Crab.FREE)
		crab_pos.append(Vector2.ZERO)
		crab_vel.append(Vector2.ZERO)
		crab_k.append(-1)
		crab_t.append(0.0)
		crab_serial.append(0)
		crab_nip.append(0.0)
	for i in Rules.OCTOPUS_BARREL_MAX:
		barrel_state.append(Barrel.FREE)
		barrel_pos.append(Vector2.ZERO)
		barrel_vel.append(Vector2.ZERO)
		barrel_t.append(0.0)
		barrel_mask.append(0)
		barrel_by.append(NO_TARGET)
		barrel_serial.append(0)
		barrel_goalie.append(-1)
		barrel_catch.append(Vector2.ZERO)
	var h := head_point()
	pos = Vector3(h.x, 0.0, h.y)
	facing = -h.normalized()
	for i in Rules.OCTOPUS_CHIP_MAX:
		chip_state.append(Chip.FREE)
		chip_pos.append(Vector2.ZERO)
		chip_dir.append(Vector2.ZERO)
		chip_t.append(0.0)
		chip_who.append(NO_TARGET)
		chip_by.append(NO_TARGET)
		chip_serial.append(0)


func seed_with(value: int) -> void:
	super.seed_with(value)
	_taunt_rng.seed = value ^ TAUNT_SALT


func hit_radius() -> float:
	return Rules.OCTOPUS_STRIKE_RADIUS


func is_stunned() -> bool:
	return act == Act.CLASH or act == Act.STUNNED or act == Act.DAZED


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
	return (Rules.OCTOPUS_RAGE_IDLE_TIME if raging else Rules.OCTOPUS_IDLE_TIME) * pace


# --- Where it is ------------------------------------------------------------------

## Its head's centre: over the stern rail, or flopped onto the deck.
func head_point() -> Vector2:
	var out := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG))
	return out * (rim + Rules.OCTOPUS_HEAD_OUT - flop * Rules.OCTOPUS_HEAD_FLOP)


## Where tentacle k is on the rail now (sliding along the hull while it
## travels to its grip spot).
func base(k: int) -> Vector2:
	return Vector2.from_angle(t_ang[k]) * rim


## The grip spot tentacle k holds, or is heading to: where its swing comes from.
func home(k: int) -> Vector2:
	return JunkDeck.grip_spot(t_grip[k], rim)


## Whether tentacle k is under the rail, slithering to another grip spot.
func is_travelling(k: int) -> bool:
	return t_state[k] != Grip.SEVERED and absf(_travel_angle(k)) > 0.0005


## Seconds tentacle k still needs to reach its grip spot.
func travel_left(k: int) -> float:
	return absf(_travel_angle(k)) * maxf(rim, 1.0) / Rules.OCTOPUS_TENTACLE_TRAVEL_SPEED


func _travel_angle(k: int) -> float:
	return wrapf(JunkDeck.grip_dir(t_grip[k]).angle() - t_ang[k], -PI, PI)


func is_swinging(k: int) -> bool:
	return swings.has(k) and (act == Act.PRACTICE or act == Act.SWING)


## Where tentacle k's end lies: along its swing while it swings, else
## straight in over the rail (or at the rail while it travels).
func tip(k: int) -> Vector2:
	var b := base(k)
	if is_travelling(k):
		return b
	var j := swings.find(k)
	if j >= 0 and (act == Act.PRACTICE or act == Act.SWING):
		return b + sw_aim[j] * Rules.OCTOPUS_SWING_ARM
	if (act == Act.CLASH or act == Act.REEL) and k == clash_k:
		return b + clash_aim * Rules.OCTOPUS_SWING_ARM  # reeling where it was clashed
	if act == Act.GRAB and k == grab_k:
		return grab_at  # wrapped round the fighter it drags (grab_at follows it)
	var g := guarding(k)
	if g >= 0:
		return barrel_catch[g]  # a goalie, reaching to swat a barrel away
	return b - b.normalized() * Rules.OCTOPUS_TENTACLE_LEN


## The far end of what a strike can reach on tentacle k: a swinging armed
## one's club head at its full reach, else its tip.
func reach_end(k: int) -> Vector2:
	var j := swings.find(k)
	if j >= 0 and t_state[k] == Grip.ARMED and is_swinging(k) and not is_travelling(k):
		return base(k) + sw_aim[j] * Rules.OCTOPUS_SWING_REACH
	return tip(k)


## Strikes reach the nearest of its head and its tentacles above the rail.
func aim_from(from: Vector2) -> void:
	var h := head_point()
	var d := from - h
	var best := h + (d.normalized() if d.length() > 0.01 else -h.normalized()) * Rules.OCTOPUS_HEAD_RADIUS
	var part := -1
	for k in TENTACLES:
		if t_state[k] == Grip.SEVERED or is_travelling(k):
			continue
		var q := Geometry2D.get_closest_point_to_segment(from, base(k), reach_end(k))
		var e := from - q
		var on := q + e.normalized() * minf(Rules.OCTOPUS_TENTACLE_RADIUS, e.length()) if e.length() > 0.001 else q
		if from.distance_to(on) < from.distance_to(best):
			best = on
			part = k
	pos = Vector3(best.x, 0.0, best.y)
	aimed_part = part



## The tentacle (or Part) the last strike was aimed at, -1 for its head.
func struck_part() -> int:
	return aimed_part


# --- Damage ------------------------------------------------------------------------

## A strike reached aimed_part: a Club clash if it is a swinging tentacle and
## the timing is right; a bare tentacle takes it in full as a Part; anything
## else outside an opening bounces off (BLOCKED), barely scratching it. A
## teammate's strike on a tentacle dragging a fighter wears its grip down.
func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated():
		return -1.0
	var k := aimed_part
	var mult := damage_mult()
	var blocked := false
	var freeing := k >= 0 and k == grab_k and act == Act.GRAB and by != null and by.id != grab_id
	if freeing:
		grab_hp -= amount
		if grab_hp <= 0.0:
			_free_grab(sim, by)
	if k >= 0 and t_state[k] == Grip.BARE:
		if not is_stunned():
			mult = Rules.OCTOPUS_BARE_DAMAGE_MULT
		if _double_clash(k, by):
			_extend_clash(sim, k, by)
		_hurt_tentacle(sim, k, amount, by)
	elif k >= 0 and t_state[k] == Grip.ARMED and _clash_ok(k, by):
		_clash(sim, k, by, by.released_swing >= Rules.OCTOPUS_CLASH_CHARGE, false)
	elif not is_stunned() and not freeing:
		blocked = true
	var dealt := maxf(0.0, amount * mult)
	if blocked:
		sim.events.append({"t": "octopus_tink", "by": by.id if by != null else NO_TARGET, "k": k,
			"x": pos.x, "z": pos.z})
		var annoyed := k >= 0 and t_state[k] == Grip.ARMED and by != null and _annoy(sim, k, by)
		if not annoyed and sim.fight_time - blocked_at >= Rules.OCTOPUS_TAUNT_BLOCKED_GAP:
			blocked_at = sim.fight_time
			say(sim, "blocked", true)
	_hurt(sim, by, dealt)
	return dealt


## A BLOCKED strike on armed tentacle k by `by`: after OCTOPUS_ANNOY_HITS of
## them (and its cooldown), the tentacle is annoyed and turns on `by` with its
## next move: a club swing at that fighter (the usual Telegraph, so it can be
## clashed or Parried loose). True if it is annoyed now.
func _annoy(sim: RoundSim, k: int, by: Fighter) -> bool:
	annoy_hits[k] += 1
	if annoy_hits[k] < Rules.OCTOPUS_ANNOY_HITS or annoy_cool > 0.0 or annoy_k >= 0:
		return false
	annoy_hits[k] = 0
	annoy_k = k
	annoy_id = by.id
	var b := tip(k)
	sim.events.append({"t": "octopus_annoyed", "k": k, "by": by.id, "x": b.x, "z": b.y})
	blocked_at = sim.fight_time
	say(sim, "blocked", true)
	if act == Act.IDLE:
		act_len = minf(act_len, act_time + Rules.OCTOPUS_ANNOY_DELAY)  # it turns on them at once
	return true


## Takes `dealt` off its health: defeated at none; its back nine, Rage and
## low-health line as it falls past each.
func _hurt(sim: RoundSim, by: Fighter, dealt: float) -> void:
	health = maxf(0.0, health - dealt)
	if health <= 0.0:
		_defeat(sim, by)
		return
	if dealt <= 0.0:
		return
	if not back_nine and health < max_health * Rules.OCTOPUS_BACK_NINE_AT:
		back_nine = true
		interlude_due = true
	if not raging and health < max_health * Rules.OCTOPUS_RAGE_AT:
		_enter_rage(sim)
	if not low_said and health < max_health * Rules.OCTOPUS_LOW_HEALTH:
		low_said = true
		say(sim, "low", true)


## How far (s) a swinging tentacle's club is from landing: negative before.
func swing_clock() -> float:
	if act == Act.PRACTICE:
		return act_time - act_len - Rules.OCTOPUS_SWING_LAND
	if act == Act.SWING:
		return act_time - Rules.OCTOPUS_SWING_LAND
	return INF


## Whether a strike by `by` on armed tentacle k now is a Club clash: any
## strike of a fighter's (a Swing of any charge, a Combo hit...), in the
## window around its club landing.
func _clash_ok(k: int, by: Fighter) -> bool:
	return by != null and is_swinging(k) and absf(swing_clock()) <= Rules.OCTOPUS_CLASH_WINDOW + 0.0001


## A second fighter clashing the same swing, just after the first.
func _double_clash(k: int, by: Fighter) -> bool:
	return by != null and (act == Act.CLASH or act == Act.REEL) and k == clash_k and clash_by.size() == 1 \
		and not clash_by.has(by.id) \
		and act_time <= Rules.OCTOPUS_CLASH_DOUBLE_WINDOW + 0.0001


## CLANG: the club flies out of tentacle k onto the deck and it is bare. A
## big clash (a charged Swing) Stuns the octopus a moment, appalled; a small
## one (an uncharged Swing, or a Parry) only sets it reeling.
func _clash(sim: RoundSim, k: int, by: Fighter, big: bool, parry: bool) -> void:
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
	since_clash = 0
	if big:
		_set_act(Act.CLASH, Rules.OCTOPUS_CLASH_STUN)
	else:
		_set_act(Act.REEL, Rules.OCTOPUS_REEL_TIME)
	sim.events.append({"t": "octopus_clash", "k": k, "by": by.id, "x": at.x, "z": at.y, "double": false,
		"big": big, "parry": parry, "tx": land.x, "tz": land.y})
	say(sim, "clash", true)


## A second clasher: a big clash's Stun is doubled; a small one (no Stun)
## becomes a single big one only if this strike is charged, else it just reels.
func _extend_clash(sim: RoundSim, k: int, by: Fighter) -> void:
	clash_by.append(by.id)
	var t := act_time
	var charged := by.released_swing >= Rules.OCTOPUS_CLASH_CHARGE
	var big := act == Act.CLASH or charged
	if act == Act.CLASH:
		_set_act(Act.CLASH, Rules.OCTOPUS_CLASH_STUN * Rules.OCTOPUS_CLASH_DOUBLE)
		act_time = t
	elif charged:
		_set_act(Act.CLASH, Rules.OCTOPUS_CLASH_STUN)
		act_time = t
	var at := tip(k)
	sim.events.append({"t": "octopus_clash", "k": k, "by": by.id, "x": at.x, "z": at.y, "double": true, "big": big,
		"parry": false})


func _hurt_tentacle(sim: RoundSim, k: int, amount: float, by: Fighter) -> void:
	t_hp[k] = maxf(0.0, t_hp[k] - amount)
	if t_hp[k] > 0.0:
		return
	var at := tip(k)
	if k == grab_k and act == Act.GRAB:
		_free_grab(sim, by)
	elif k == grab_k and act == Act.GRAB_WINDUP:
		_drop_grab()
		_set_act(Act.IDLE, idle_time())
	t_state[k] = Grip.SEVERED
	var j := swings.find(k)
	if j >= 0:
		_drop_swing(j)
		if swings.is_empty() and act == Act.PRACTICE:
			_set_act(Act.IDLE, idle_time())
	sim.events.append({"t": "octopus_sever", "k": k, "by": by.id if by != null else NO_TARGET, "x": at.x, "z": at.y})
	say(sim, "sever", true)


func _enter_rage(sim: RoundSim) -> void:
	raging = true
	for k in TENTACLES:
		t_regrip[k] *= Rules.OCTOPUS_RAGE_REGRIP_MULT
	sim.events.append({"t": "octopus_rage", "glitch": true, "x": pos.x, "z": pos.z})
	say(sim, "rage", true)
	if act in [Act.IDLE, Act.PRACTICE, Act.HEAVE_WINDUP, Act.INK_WINDUP, Act.INK, Act.TEE, Act.REEL,
			Act.GRAB_WINDUP, Act.GRAB]:
		_interrupt()
		_set_act(Act.RAGE, Rules.OCTOPUS_RAGE_TIME)


## Whatever move it was winding up is called off (a fighter it held let go),
## and so are the tee and chip shots it was lining up.
func _interrupt() -> void:
	if act == Act.HEAVE_WINDUP:
		heave_k.clear()
	if act == Act.GRAB_WINDUP or act == Act.GRAB:
		_drop_grab()
	_clear_swings()
	_clear_tee()
	_clear_chip_aims()


func _defeat(sim: RoundSim, by: Fighter) -> void:
	_drop_grab()
	_clear_swings()
	_clear_tee()
	_end_heave(sim)
	ink.clear()
	blob_left = 0.0
	wave_left = 0.0
	for i in Rules.OCTOPUS_CHIP_MAX:
		chip_state[i] = Chip.FREE
	var h := head_point()
	sim.events.append({"t": "octopus_defeated", "x": h.x, "z": h.y})
	say(sim, "defeat", true)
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
	if not opened:
		opened = true
		say(sim, "start", true)
	shrink_floor(sim)
	rim = sim.arena_radius
	flop = move_toward(flop, 1.0 if act == Act.STUNNED else 0.0, Rules.OCTOPUS_FLOP_RATE * Rules.DT)
	heave_cool = maxf(0.0, heave_cool - Rules.DT)
	annoy_cool = maxf(0.0, annoy_cool - Rules.DT)
	_step_travel()
	_step_heave(sim)
	var done := act_time >= act_len - 0.0001
	match act:
		Act.IDLE:
			if done:
				_next_move(sim)
		Act.PRACTICE:
			if done:
				_set_act(Act.SWING, Rules.OCTOPUS_SWING_TIME)
				if sw_kind[0] == Lash.CLUB:
					var b := base(swings[0])
					sim.events.append({"t": "octopus_swing", "k": swings[0], "n": swings.size(), "x": b.x, "z": b.y})
		Act.SWING:
			if done:
				_clear_swings()
				_set_act(Act.IDLE, idle_time())
		Act.HEAVE_WINDUP:
			if done:
				_start_pulling(sim)
		Act.INK_WINDUP:
			if done:
				_spit(sim)
		Act.GRAB_WINDUP:
			if done:
				_grab(sim)
		Act.GRAB:
			_step_grab(sim)
		Act.TEE, Act.INK, Act.CLASH, Act.REEL, Act.RECOVER, Act.RAGE, Act.DAZED, Act.INTERLUDE:
			if done:
				_set_act(Act.IDLE, idle_time())
		Act.STUNNED:
			if done:
				_set_act(Act.RECOVER, Rules.OCTOPUS_RECOVER_TIME)
	_step_tee(sim)
	_step_wave(sim)
	_step_crabs(sim)
	_step_barrels(sim)
	_step_chips(sim)
	_step_clubs(sim)
	_step_ink(sim)


## After fighters are pushed into their places: its club lands, and Swings
## released this tick reach crabs, barrels, chip shots and loose clubs.
func before_strikes(sim: RoundSim) -> void:
	if is_defeated():
		return
	if act == Act.SWING and not landed and act_time >= Rules.OCTOPUS_SWING_LAND - 0.0001:
		_land(sim)
	_strike_crabs(sim)
	_strike_barrels(sim)
	_strike_chips(sim)
	_whack_clubs(sim)


## Whether its head is too busy (flopped, dazed, appalled, changing clubs) to
## tee up or putt: their clocks hold meanwhile.
func _head_busy() -> bool:
	return act in [Act.STUNNED, Act.RECOVER, Act.CLASH, Act.DAZED, Act.INTERLUDE, Act.RAGE]


## Tentacles slither along the hull toward their grip spots.
func _step_travel() -> void:
	var step := Rules.OCTOPUS_TENTACLE_TRAVEL_SPEED / maxf(rim, 1.0) * Rules.DT
	for k in TENTACLES:
		if t_state[k] == Grip.SEVERED:
			continue
		var d := _travel_angle(k)
		t_ang[k] = wrapf(t_ang[k] + clampf(d, -step, step), -PI, PI)


## The fighters in play, in RoundSim's order.
func _in_play(sim: RoundSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	return ids


func _next_move(sim: RoundSim) -> void:
	if interlude_due:
		_start_interlude(sim)
		return
	var ids := _in_play(sim)
	if ids.is_empty():
		return  # nobody to play for: it polishes its clubs
	moves += 1
	if annoy_k >= 0:
		var k := annoy_k
		var who := annoy_id
		annoy_k = -1
		annoy_cool = Rules.OCTOPUS_ANNOY_COOLDOWN
		if t_state[k] == Grip.ARMED and ids.has(who) and not heave_k.has(k):
			_start_swing(sim, ids, k, who)
			return
	var heave := Rules.OCTOPUS_RAGE_HEAVE_CHANCE if raging else Rules.OCTOPUS_HEAVE_CHANCE
	if moves > 1 and _can_heave(sim) and _rng.randf() < heave:
		_start_heave(sim, ids)
	elif not _tentacles_of(Grip.BARE).is_empty() and _rng.randf() < Rules.OCTOPUS_BARE_ATTACK_CHANCE:
		_start_lash(sim, ids)
	elif moves >= Rules.OCTOPUS_GRAB_FROM and not _grabbers().is_empty() and _rng.randf() < Rules.OCTOPUS_GRAB_CHANCE:
		_start_grab(sim, ids)
	elif _swingers().is_empty() or (moves > 1 and _rng.randf() < Rules.OCTOPUS_INK_CHANCE):
		if not _tentacles_of(Grip.BARE).is_empty() and _swingers().is_empty():
			_start_lash(sim, ids)  # no club left to swing: it lashes out bare
		else:
			_start_ink(sim, ids)
	else:
		_start_swing(sim, ids)


## Tentacles free to swing a club: armed, not heaving.
func _swingers() -> Array[int]:
	return _tentacles_of(Grip.ARMED)


## Tentacles of this Grip, not heaving, in order.
func _tentacles_of(grip: int) -> Array[int]:
	var out: Array[int] = []
	for k in TENTACLES:
		if t_state[k] == grip and not heave_k.has(k):
			out.append(k)
	return out


## Tentacles free to grab: not severed, not heaving.
func _grabbers() -> Array[int]:
	var out: Array[int] = _tentacles_of(Grip.ARMED)
	out.append_array(_tentacles_of(Grip.BARE))
	return out


func _pick(ids: Array[int]) -> int:
	var pick := ids[_rng.randi_range(0, ids.size() - 1)]
	if pick == last_target and ids.size() > 1:
		pick = ids[_rng.randi_range(0, ids.size() - 1)]
	last_target = pick
	return pick


## The free rail spot (no other tentacle on it or heading there) nearest `at`.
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
## It waits for a tentacle still slithering to its spot, so the Telegraph
## always shows in full once it is there.
## A club swing (two in its Rage) at fighters it picks; or, annoyed, tentacle
## `force_k` alone at fighter `force_at`.
func _start_swing(sim: RoundSim, ids: Array[int], force_k := -1, force_at := NO_TARGET) -> void:
	_clear_swings()
	annoyed_swing = force_k >= 0
	var first := force_at if annoyed_swing else _pick(ids)
	var picks: Array[int] = [first]
	if raging and not annoyed_swing:
		var rest := ids.duplicate()
		rest.erase(first)
		picks.append(rest[_rng.randi_range(0, rest.size() - 1)] if not rest.is_empty() else first)
	var travel := 0.0
	for target: int in picks:
		var f: Fighter = sim.fighters[target]
		var at := Vector2(f.pos.x, f.pos.z)
		var k := force_k if annoyed_swing else _nearest(_swingers(), at)
		if k < 0:
			break
		t_grip[k] = _free_grip_near(at, k)
		travel = maxf(travel, travel_left(k))
		swings.append(k)
		sw_aim.append(_aim_at(k, at))
		sw_sign.append(1.0 if _rng.randf() < 0.5 else -1.0)
		sw_target.append(target)
		sw_kind.append(Lash.CLUB)
	if swings.is_empty():
		_start_ink(sim, ids)
		return
	swing_no += 1
	since_clash += 1
	lesson = not raging and (swing_no == 1 or since_clash > Rules.OCTOPUS_LESSON_REPEAT)
	if lesson:
		since_clash = 1
	landed = false
	_set_act(Act.PRACTICE, practice_time() * (Rules.OCTOPUS_LESSON_SLOW if lesson else 1.0) + travel)
	var b0 := home(swings[0])
	sim.events.append({"t": "octopus_practice", "k": swings[0], "n": swings.size(), "to": sw_target[0],
		"w": act_len, "rage": raging, "lesson": lesson, "annoyed": annoyed_swing, "x": b0.x, "z": b0.y})
	if not lesson and _taunt_rng.randf() < Rules.OCTOPUS_TAUNT_PRACTICE_CHANCE:
		say(sim, "practice")


## Of tentacles `cands` (not already swinging), the one whose grip spot is
## nearest `at` (-1: none).
func _nearest(cands: Array[int], at: Vector2) -> int:
	var k := -1
	var best := INF
	for c: int in cands:
		if swings.has(c):
			continue
		var d := home(c).distance_to(at)
		if d < best:
			best = d
			k = c
	return k


## Tentacle k's aim from its grip spot at `at`: never more than
## OCTOPUS_SWING_AIM_MAX_DEG off straight inward.
func _aim_at(k: int, at: Vector2) -> Vector2:
	var b := home(k)
	var inward := -b.normalized()
	var want := (at - b).normalized() if at.distance_to(b) > 0.1 else inward
	var lim := deg_to_rad(Rules.OCTOPUS_SWING_AIM_MAX_DEG)
	return inward.rotated(clampf(inward.angle_to(want), -lim, lim))


## A bare tentacle lashes out at a fighter (it has no club): a wide sweep and
## a slam down a long strip, by turns. Its Telegraph is the practice act's,
## longer than a club's practice swing, its area marked on the deck.
func _start_lash(sim: RoundSim, ids: Array[int]) -> void:
	_clear_swings()
	var target := _pick(ids)
	var f: Fighter = sim.fighters[target]
	var at := Vector2(f.pos.x, f.pos.z)
	var k := _nearest(_tentacles_of(Grip.BARE), at)
	if k < 0:
		_start_ink(sim, ids)
		return
	t_grip[k] = _free_grip_near(at, k)
	var travel := travel_left(k)
	var kind := Lash.SWEEP if bare_no % 2 == 0 else Lash.SLAM
	bare_no += 1
	swings.append(k)
	sw_aim.append(_aim_at(k, at))
	sw_sign.append(1.0 if _rng.randf() < 0.5 else -1.0)
	sw_target.append(target)
	sw_kind.append(kind)
	swing_no += 1
	lesson = false
	landed = false
	var tele: float
	if kind == Lash.SWEEP:
		tele = Rules.OCTOPUS_RAGE_SWEEP_TELEGRAPH if raging else Rules.OCTOPUS_SWEEP_TELEGRAPH
	else:
		tele = Rules.OCTOPUS_RAGE_SLAM_TELEGRAPH if raging else Rules.OCTOPUS_SLAM_TELEGRAPH
	_set_act(Act.PRACTICE, tele + travel)
	var b := home(k)
	sim.events.append({"t": "octopus_sweep_windup" if kind == Lash.SWEEP else "octopus_slam_windup", "k": k,
		"to": target, "w": act_len, "rage": raging, "x": b.x, "z": b.y, "dx": sw_aim[0].x, "dz": sw_aim[0].y})
	say(sim, "sweep" if kind == Lash.SWEEP else "slam")


func _clear_swings() -> void:
	annoyed_swing = false
	swings.clear()
	sw_aim.clear()
	sw_sign.clear()
	sw_target.clear()
	sw_kind.clear()


func _drop_swing(j: int) -> void:
	swings.remove_at(j)
	sw_aim.remove_at(j)
	sw_sign.remove_at(j)
	sw_target.remove_at(j)
	sw_kind.remove_at(j)


## Its club lands, or a bare tentacle's sweep or slam. The Parry disarm: any
## fighter in its Parry (no timing window) as an armed club lands, whom it
## would hit or within reach of it, knocks the club loose (a small clash), and
## nobody is hit. A tentacle that a Swing released now will clash (RoundSim
## lands that Swing just after this) hits nobody either. Otherwise every
## fighter on the deck in the area is struck, once, unless dodging or
## untouchable.
func _land(sim: RoundSim) -> void:
	landed = true
	for j in swings.size():
		var k := swings[j]
		if t_state[k] != Grip.ARMED or sw_kind[j] != Lash.CLUB:
			continue
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if _parry_clash(f, j):
				f.parry_succeeded()
				_clash(sim, k, f, false, true)
				return
	var struck := {}
	for j in swings.size():
		var k := swings[j]
		if t_state[k] == Grip.SEVERED:
			continue
		if sw_kind[j] == Lash.SWEEP:
			_land_sweep(sim, j, struck)
			continue
		if sw_kind[j] == Lash.SLAM:
			_land_slam(sim, j, struck)
			continue
		if t_state[k] != Grip.ARMED or _clashed_now(sim, k):
			continue
		var b := base(k)
		var aim := sw_aim[j]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if struck.has(id) or not _hittable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if not Hazard.in_sweep(b, aim, p, f.stat("radius"), Rules.OCTOPUS_SWING_REACH, Rules.OCTOPUS_SWING_HALF_ARC_DEG, 0.0):
				continue
			struck[id] = true
			var d := p - b
			var away := d.normalized() if d.length() > 0.05 else aim
			var along := Vector2(-away.y, away.x) * sw_sign[j]
			var dir := (along + away * Rules.OCTOPUS_SWING_OUT).normalized()
			var moved := hit_fighter(sim, f, dir, Rules.OCTOPUS_SWING_KNOCK, Rules.OCTOPUS_SWING_DRAIN, Rules.OCTOPUS_SWING_LIFT)
			sim.events.append({"t": "octopus_hit", "id": id, "k": k, "kind": "club", "slap": false, "x": f.pos.x,
				"z": f.pos.z, "dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})


## Whether a fighter at p (radius r) is in swing j's sweep (a bare sweep), from
## the grip spot it swings from (where it is by the time it lands).
func in_sweep_area(j: int, p: Vector2, r: float) -> bool:
	return Hazard.in_sweep(home(swings[j]), sw_aim[j], p, r, Rules.OCTOPUS_SWEEP_REACH,
		Rules.OCTOPUS_SWEEP_HALF_ARC_DEG, 0.0)


## Swing j's slam strip: from its grip spot, OCTOPUS_SLAM_LENGTH in along its aim.
func slam_strip(j: int) -> PackedVector2Array:
	var b := home(swings[j])
	return PackedVector2Array([b, b + sw_aim[j] * Rules.OCTOPUS_SLAM_LENGTH])


## A bare sweep lands: everyone in its wide arc is knocked hard toward the
## nearest rail.
func _land_sweep(sim: RoundSim, j: int, struck: Dictionary) -> void:
	var k := swings[j]
	var b := base(k)
	var aim := sw_aim[j]
	sim.events.append({"t": "octopus_sweep", "k": k, "x": b.x, "z": b.y, "dx": aim.x, "dz": aim.y})
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if not in_sweep_area(j, p, f.stat("radius")):
			continue
		struck[id] = true
		var d := p - b
		var away := d.normalized() if d.length() > 0.05 else aim
		var along := Vector2(-away.y, away.x) * sw_sign[j]
		var out := p.normalized() if p.length() > 0.05 else aim
		var dir := (along * (1.0 - Rules.OCTOPUS_SWEEP_OUT) + out * Rules.OCTOPUS_SWEEP_OUT).normalized()
		var moved := hit_fighter(sim, f, dir, Rules.OCTOPUS_SWEEP_KNOCK, Rules.OCTOPUS_SWEEP_DRAIN, Rules.OCTOPUS_SWEEP_LIFT)
		sim.events.append({"t": "octopus_hit", "id": id, "k": k, "kind": "sweep", "slap": false, "x": f.pos.x,
			"z": f.pos.z, "dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})


## A slam lands down its strip: whoever it lands on is knocked aside and up;
## its shockwave knocks those a little further off Balance.
func _land_slam(sim: RoundSim, j: int, struck: Dictionary) -> void:
	var k := swings[j]
	var strip := slam_strip(j)
	sim.events.append({"t": "octopus_slam", "k": k, "x": strip[0].x, "z": strip[0].y, "tx": strip[1].x,
		"tz": strip[1].y})
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if struck.has(id) or not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var q := Geometry2D.get_closest_point_to_segment(p, strip[0], strip[1])
		var gap := p.distance_to(q) - f.stat("radius")
		if gap > Rules.OCTOPUS_SLAM_HALF_WIDTH + Rules.OCTOPUS_SLAM_WAVE:
			continue
		struck[id] = true
		var dir := (p - q).normalized() if p.distance_to(q) > 0.05 else Vector2(-sw_aim[j].y, sw_aim[j].x)
		var direct := gap <= Rules.OCTOPUS_SLAM_HALF_WIDTH
		var moved: bool
		if direct:
			moved = hit_fighter(sim, f, dir, Rules.OCTOPUS_SLAM_KNOCK, Rules.OCTOPUS_SLAM_DRAIN, Rules.OCTOPUS_SLAM_LIFT)
		else:
			moved = hit_fighter(sim, f, dir, Rules.OCTOPUS_SLAM_WAVE_KNOCK, Rules.OCTOPUS_SLAM_WAVE_DRAIN,
				Rules.OCTOPUS_SLAM_WAVE_LIFT)
		sim.events.append({"t": "octopus_hit", "id": id, "k": k, "kind": "slam" if direct else "shockwave",
			"slap": false, "x": f.pos.x, "z": f.pos.z, "dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})


## Whether fighter f is on the deck where a swing, ink or a barrel can reach it.
static func _hittable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.OCTOPUS_TOUCH_HEIGHT and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


## Whether f is Parrying at all (anywhere in its Parry, not only its timing
## window): what the Parry disarm and a chip shot ask.
static func parrying(f: Fighter) -> bool:
	return f.is_parrying() or f.state == Fighter.State.PARRY


## The Parry disarm: whether f is in its Parry as swing j's club lands, and
## the club would hit it or is within its reach.
func _parry_clash(f: Fighter, j: int) -> bool:
	if not f.is_in() or not parrying(f) or f.pos.y > Rules.OCTOPUS_TOUCH_HEIGHT:
		return false
	var b := base(swings[j])
	var aim := sw_aim[j]
	var p := Vector2(f.pos.x, f.pos.z)
	if Hazard.in_sweep(b, aim, p, f.stat("radius"), Rules.OCTOPUS_SWING_REACH, Rules.OCTOPUS_SWING_HALF_ARC_DEG, 0.0):
		return true
	var q := Geometry2D.get_closest_point_to_segment(p, b + aim * Rules.OCTOPUS_PARRY_CLASH_FROM,
		b + aim * Rules.OCTOPUS_SWING_REACH)
	return q.distance_to(p) <= f.stat("reach") + Rules.OCTOPUS_PARRY_CLASH_PAD


## Whether a fighter releasing a Swing this tick will clash tentacle k.
func _clashed_now(sim: RoundSim, k: int) -> bool:
	for id: int in sim.fighters:
		if _clashing(sim, sim.fighters[id] as Fighter, k):
			return true
	return false


## Whether f is releasing a Swing this tick that RoundSim._swing() will land
## on tentacle k: the same reach, arc, height and blocking test, on the Part
## aim_from() picks (it moves pos, the per-strike scratch point).
func _clashing(sim: RoundSim, f: Fighter, k: int) -> bool:
	if f.released_swing < 0.0 or not f.is_in():
		return false
	var p := Vector2(f.pos.x, f.pos.z)
	aim_from(p)
	if aimed_part != k:
		return false
	var spin := f.released_swing >= Rules.FULL_CHARGE
	var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
	var half_arc := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
	var d := Vector2(pos.x, pos.z) - p
	if d.length() > reach + hit_radius() or absf(pos.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF \
			or sim.hazard.blocks_swing(f.pos, pos):
		return false
	return d.length() <= 0.01 or absf(rad_to_deg(f.facing.angle_to(d))) <= half_arc


## Whether fighter f's Swing released this tick (or its Combo hit striking
## now) reaches a thing of `radius` at `at` on the deck (a crab, a barrel, a
## loose club).
static func swing_reaches(sim: RoundSim, f: Fighter, at: Vector2, radius: float) -> bool:
	if not f.is_in() or f.state == Fighter.State.KNOCKBACK \
			or f.pos.y > Rules.OCTOPUS_TOUCH_HEIGHT + Rules.SWING_MAX_HEIGHT_DIFF:
		return false
	var reach := 0.0
	var half := 0.0
	if f.released_swing >= 0.0:
		var spin := f.released_swing >= Rules.FULL_CHARGE
		reach = f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
		half = 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
	elif f.combo_strike > 0:
		var h := Rules.combo_hit(f.animal, f.combo_strike)
		if h.is_empty():
			return false
		reach = float(h["range"]) + f.stat("radius")
		half = minf(float(h["arc"]) * 0.5, 180.0)
	else:
		return false
	var fp := Vector2(f.pos.x, f.pos.z)
	if not Hazard.in_sweep(fp, f.facing, at, radius, reach, half, 0.0):
		return false
	return not sim.hazard.blocks_swing(f.pos, Vector3(at.x, 0.0, at.y))


# --- Caddy crabs ------------------------------------------------------------------------

func _crabs_out() -> int:
	var n := 0
	for i in Rules.OCTOPUS_CRAB_MAX:
		if crab_state[i] != Crab.FREE:
			n += 1
	return n


## The crab carrying a club to tentacle k (-1: none).
func crab_for(k: int) -> int:
	for i in Rules.OCTOPUS_CRAB_MAX:
		if crab_state[i] != Crab.FREE and crab_k[i] == k:
			return i
	return -1


## Where crabs come out of the caddy bag: the deck at its head's front.
func bag_point() -> Vector2:
	var h := head_point()
	return h - h.normalized() * (Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_BAG_OUT)


func _spawn_crab(sim: RoundSim, k: int) -> bool:
	for i in Rules.OCTOPUS_CRAB_MAX:
		if crab_state[i] != Crab.FREE:
			continue
		spare_clubs -= 1
		serials += 1
		crab_state[i] = Crab.RUN
		crab_pos[i] = bag_point()
		crab_vel[i] = Vector2.ZERO
		crab_k[i] = k
		crab_t[i] = 0.0
		crab_serial[i] = serials
		var at := crab_pos[i]
		sim.events.append({"t": "octopus_crab_out", "k": k, "s": serials, "left": spare_clubs, "x": at.x, "z": at.y})
		return true
	return false


## Crabs set out for bare tentacles (in pairs in its Rage), run along the
## rail, hand clubs over, fly when struck and go overboard past the rail.
func _step_crabs(sim: RoundSim) -> void:
	var cap := Rules.OCTOPUS_RAGE_CRAB_OUT if raging else Rules.OCTOPUS_CRAB_OUT
	var out := _crabs_out()
	for k in TENTACLES:
		if t_state[k] != Grip.BARE:
			continue
		t_regrip[k] = maxf(0.0, t_regrip[k] - Rules.DT)
		if t_regrip[k] > 0.0 or spare_clubs <= 0 or out >= cap or crab_for(k) >= 0 \
				or act == Act.STUNNED or act == Act.INTERLUDE:
			continue
		if _spawn_crab(sim, k):
			out += 1
		if raging and out < cap and spare_clubs > 0:
			# The second of the pair: to another bare tentacle, or the same one.
			var other := k
			for o in TENTACLES:
				if o != k and t_state[o] == Grip.BARE and crab_for(o) < 0 and t_regrip[o] <= 0.0:
					other = o
					break
			if _spawn_crab(sim, other):
				out += 1
	var run := Rules.OCTOPUS_CRAB_SPEED * Rules.DT
	for i in Rules.OCTOPUS_CRAB_MAX:
		crab_nip[i] = maxf(0.0, crab_nip[i] - Rules.DT)
		match crab_state[i]:
			Crab.RUN:
				_run_crab(sim, i, run)
				if crab_state[i] == Crab.RUN and crab_nip[i] <= 0.0:
					_nip(sim, i)
			Crab.FLY:
				crab_pos[i] += crab_vel[i] * Rules.DT
				crab_t[i] = maxf(0.0, crab_t[i] - Rules.DT)
				if crab_pos[i].length() > rim:
					_crab_overboard(sim, i)
				elif crab_t[i] <= 0.0:
					crab_state[i] = Crab.DAZED
					crab_t[i] = Rules.OCTOPUS_CRAB_DAZE
			Crab.DAZED:
				crab_t[i] = maxf(0.0, crab_t[i] - Rules.DT)
				if crab_t[i] <= 0.0:
					crab_state[i] = Crab.RUN


func _run_crab(sim: RoundSim, i: int, run: float) -> void:
	var k := crab_k[i]
	if k >= 0 and t_state[k] != Grip.BARE:
		# Its tentacle no longer needs it: another bare one, or home.
		k = -1
		for o in TENTACLES:
			if t_state[o] == Grip.BARE and crab_for(o) < 0:
				k = o
				break
		crab_k[i] = k
	var p := crab_pos[i]
	var goal := bag_point() if k < 0 else base(k)
	var lane := maxf(rim - Rules.OCTOPUS_CRAB_RAIL_INSET, 1.0)
	var ga := goal.angle()
	var diff := wrapf(ga - p.angle(), -PI, PI)
	var reach := Rules.OCTOPUS_CRAB_DELIVER if k >= 0 else Rules.OCTOPUS_CRAB_HOME
	var to := goal.normalized() * lane if k >= 0 else goal
	if absf(diff) * lane > Rules.OCTOPUS_CRAB_LEAD:
		to = Vector2.from_angle(p.angle() + signf(diff) * Rules.OCTOPUS_CRAB_LEAD / lane) * lane
	crab_pos[i] = p.move_toward(to, run)
	crab_vel[i] = (crab_pos[i] - p) / Rules.DT
	if crab_pos[i].distance_to(goal) > reach:
		return
	if k < 0:
		spare_clubs += 1  # back in the bag
		crab_state[i] = Crab.FREE
		return
	if swings.has(k) or act == Act.STUNNED or is_travelling(k):
		return  # it waits, club held up
	t_state[k] = Grip.ARMED
	crab_state[i] = Crab.FREE
	var b := base(k)
	sim.events.append({"t": "octopus_crab_delivered", "k": k, "s": crab_serial[i], "x": b.x, "z": b.y})
	sim.events.append({"t": "octopus_regrip", "k": k, "left": spare_clubs, "x": b.x, "z": b.y})
	say(sim, "crab_delivered")


## A running crab nips the first fighter it touches: a small knock away.
func _nip(sim: RoundSim, i: int) -> void:
	var at := crab_pos[i]
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if p.distance_to(at) > Rules.OCTOPUS_CRAB_RADIUS + f.stat("radius"):
			continue
		var dir := (p - at).normalized() if p.distance_to(at) > 0.05 else crab_vel[i].normalized()
		if dir == Vector2.ZERO:
			dir = -at.normalized()
		var moved := hit_fighter(sim, f, dir, Rules.OCTOPUS_CRAB_NIP_KNOCK, Rules.OCTOPUS_CRAB_NIP_DRAIN,
			Rules.OCTOPUS_CRAB_NIP_LIFT)
		crab_nip[i] = Rules.OCTOPUS_CRAB_NIP_COOL
		sim.events.append({"t": "octopus_crab_nip", "id": id, "s": crab_serial[i], "x": at.x, "z": at.y,
			"dx": dir.x, "dz": dir.y, "moved": moved, "smash": f.smashed})
		return


func _crab_overboard(sim: RoundSim, i: int) -> void:
	var at := crab_pos[i]
	crab_state[i] = Crab.FREE
	sim.events.append({"t": "octopus_crab_overboard", "s": crab_serial[i], "x": at.x, "z": at.y})
	say(sim, "crab_overboard")


## A Swing released this tick that reaches a crab sends it flying.
func _strike_crabs(sim: RoundSim) -> void:
	for i in Rules.OCTOPUS_CRAB_MAX:
		if crab_state[i] != Crab.RUN and crab_state[i] != Crab.DAZED:
			continue
		var at := crab_pos[i]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not swing_reaches(sim, f, at, Rules.OCTOPUS_CRAB_RADIUS):
				continue
			var fp := Vector2(f.pos.x, f.pos.z)
			var dir := (at - fp).normalized() if at.distance_to(fp) > 0.05 else f.facing
			crab_vel[i] = dir * Rules.OCTOPUS_CRAB_KNOCK * lerpf(Rules.OCTOPUS_CRAB_KNOCK_MIN, 1.0, clampf(f.released_swing, 0.0, 1.0))
			crab_state[i] = Crab.FLY
			crab_t[i] = Rules.OCTOPUS_CRAB_FLIGHT
			sim.events.append({"t": "octopus_crab_hit", "by": id, "s": crab_serial[i], "x": at.x, "z": at.y,
				"dx": dir.x, "dz": dir.y})
			break


# --- Tee shots and barrels -----------------------------------------------------------

func _barrels_free() -> int:
	var n := 0
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] == Barrel.FREE:
			n += 1
	return n


## It tees up a barrel (in its Rage, a fan of them) and waggles: the
## Telegraph, each lane marked across the deck.
func _start_tee(sim: RoundSim, ids: Array[int]) -> void:
	var f: Fighter = sim.fighters[_pick(ids)]
	var h := head_point()
	var inward := -h.normalized()
	tee_at = h + inward * (Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_TEE_OUT)
	var at := Vector2(f.pos.x, f.pos.z)
	var want := (at - tee_at).normalized() if at.distance_to(tee_at) > 0.1 else inward
	var lim := deg_to_rad(Rules.OCTOPUS_TEE_AIM_MAX_DEG)
	var aim := inward.rotated(clampf(inward.angle_to(want), -lim, lim))
	var n := _rng.randi_range(Rules.OCTOPUS_RAGE_TEE_MIN, Rules.OCTOPUS_RAGE_TEE_MAX) if raging else 1
	n = mini(n, _barrels_free())
	tee_dirs.clear()
	var side := Vector2(-aim.y, aim.x)
	for j in n:
		var off := (float(j) - float(n - 1) * 0.5)
		tee_dirs.append(aim.rotated(deg_to_rad(Rules.OCTOPUS_TEE_FAN_DEG) * off))
		for i in Rules.OCTOPUS_BARREL_MAX:
			if barrel_state[i] != Barrel.FREE:
				continue
			serials += 1
			barrel_state[i] = Barrel.TEED
			barrel_pos[i] = tee_at + side * off * Rules.OCTOPUS_TEE_SPACING
			barrel_vel[i] = Vector2.ZERO
			barrel_t[i] = 0.0
			barrel_mask[i] = 0
			barrel_by[i] = NO_TARGET
			barrel_serial[i] = serials
			break
	tee_len = Rules.OCTOPUS_RAGE_TEE_TIME if raging else Rules.OCTOPUS_TEE_TIME
	tee_left = tee_len
	tee_no += 1
	var lanes := PackedFloat32Array()
	for d in tee_dirs:
		lanes.append_array(PackedFloat32Array([d.x, d.y]))
	sim.events.append({"t": "octopus_tee_up", "n": n, "w": tee_len, "x": tee_at.x, "z": tee_at.y, "lanes": lanes})
	say(sim, "tee")


## Seconds between its tee shots now.
func tee_every() -> float:
	if raging:
		return Rules.OCTOPUS_RAGE_TEE_EVERY * pace
	return (Rules.OCTOPUS_BACK_TEE_EVERY if back_nine else Rules.OCTOPUS_TEE_EVERY) * pace


## Its tee shots run alongside its moves: it tees up every tee_every() s
## (its clock holding while its head is busy), and drives once the waggle,
## the Telegraph, is done.
func _step_tee(sim: RoundSim) -> void:
	if _head_busy():
		return
	if tee_left > 0.0:
		tee_left = maxf(0.0, tee_left - Rules.DT)
		if tee_left <= 0.0:
			_drive(sim)
		return
	tee_wait = maxf(0.0, tee_wait - Rules.DT)
	if tee_wait > 0.0 or _barrels_free() <= 0:
		return
	var ids := _in_play(sim)
	if not ids.is_empty():
		_start_tee(sim, ids)


## The teed barrels are driven down their lanes.
func _drive(sim: RoundSim) -> void:
	var j := 0
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] != Barrel.TEED:
			continue
		var d := tee_dirs[mini(j, tee_dirs.size() - 1)]
		barrel_state[i] = Barrel.DRIVEN
		barrel_vel[i] = d * Rules.OCTOPUS_BARREL_SPEED
		j += 1
	sim.events.append({"t": "octopus_fore", "n": j, "x": tee_at.x, "z": tee_at.y})
	tee_dirs.clear()
	tee_left = 0.0
	tee_wait = tee_every()


## Barrels still on the tee are put away (its tee shot called off).
func _clear_tee() -> void:
	if tee_left > 0.0:
		tee_wait = tee_every()
	tee_left = 0.0
	tee_dirs.clear()
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] == Barrel.TEED:
			barrel_state[i] = Barrel.FREE


## Barrels roll down their lanes (overboard past the rail); a golfed one
## flies at its face.
func _step_barrels(sim: RoundSim) -> void:
	var h := head_point()
	for i in Rules.OCTOPUS_BARREL_MAX:
		match barrel_state[i]:
			Barrel.DRIVEN:
				barrel_pos[i] += barrel_vel[i] * Rules.DT
				barrel_t[i] += Rules.DT
				if barrel_pos[i].length() > rim + Rules.OCTOPUS_BARREL_RADIUS:
					var at := barrel_pos[i]
					barrel_state[i] = Barrel.FREE
					sim.events.append({"t": "octopus_barrel_overboard", "s": barrel_serial[i], "x": at.x, "z": at.y})
			Barrel.RETURNED:
				var k := barrel_goalie[i]
				if k >= 0 and not can_keep_goal(k):
					barrel_goalie[i] = -1  # its goalie was disarmed (or called away) in time: through it goes
					k = -1
				barrel_t[i] += Rules.DT
				if k >= 0:
					var gap := barrel_catch[i] - barrel_pos[i]
					var step := Rules.OCTOPUS_GOALIE_RETURN_SPEED * Rules.DT
					if gap.length() <= step:
						barrel_pos[i] = barrel_catch[i]
						_swat(sim, i)
					else:
						barrel_vel[i] = gap.normalized() * Rules.OCTOPUS_GOALIE_RETURN_SPEED
						barrel_pos[i] += barrel_vel[i] * Rules.DT
					continue
				var to := h - barrel_pos[i]
				barrel_vel[i] = to.normalized() * Rules.OCTOPUS_BARREL_RETURN_SPEED if to.length() > 0.01 else barrel_vel[i]
				barrel_pos[i] += barrel_vel[i] * Rules.DT
				if barrel_pos[i].distance_to(h) <= Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_BARREL_RADIUS:
					_barrel_smash(sim, i)
			Barrel.SWATTED:
				barrel_pos[i] += barrel_vel[i] * Rules.DT
				barrel_t[i] += Rules.DT
				if barrel_pos[i].length() > rim + Rules.OCTOPUS_BARREL_RADIUS:
					var at := barrel_pos[i]
					barrel_state[i] = Barrel.FREE
					sim.events.append({"t": "octopus_barrel_overboard", "s": barrel_serial[i], "x": at.x, "z": at.y})


## Whether tentacle k can keep goal: holding its club at its grip spot, not
## swinging, heaving or grabbing.
func can_keep_goal(k: int) -> bool:
	if t_state[k] != Grip.ARMED or is_travelling(k) or is_swinging(k) or heave_k.has(k):
		return false
	return not ((act == Act.GRAB_WINDUP or act == Act.GRAB) and k == grab_k)


## The barrel tentacle k is reaching to swat (-1: none).
func guarding(k: int) -> int:
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] == Barrel.RETURNED and barrel_goalie[i] == k:
			return i
	return -1


## The goalie for a barrel golfed back from `from`: the armed tentacle that
## covers its path (seen from its head, its end within OCTOPUS_GOALIE_DEG of
## the barrel's line in; the nearest in angle, ties to the lower tentacle), or -1.
func goalie_for(from: Vector2) -> int:
	var h := head_point()
	var line := from - h
	if line.length() < 0.01:
		return -1
	var best := -1
	var best_a := deg_to_rad(Rules.OCTOPUS_GOALIE_DEG)
	for k in TENTACLES:
		if not can_keep_goal(k) or guarding(k) >= 0:
			continue  # one barrel at a time
		var end := base(k) - base(k).normalized() * Rules.OCTOPUS_TENTACLE_LEN
		var a := absf(line.angle_to(end - h))
		if a <= best_a + 0.00001 and (best < 0 or a < best_a - 0.00001):
			best = k
			best_a = a
	return best


## Where goalie k catches a barrel golfed back from `from`: the point on its
## path to the face nearest the tentacle's grip, at least
## OCTOPUS_GOALIE_MIN_CATCH along it.
func catch_point(k: int, from: Vector2) -> Vector2:
	var h := head_point()
	var to := h - (h - from).normalized() * (Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_BARREL_RADIUS)
	var q := Geometry2D.get_closest_point_to_segment(base(k), from, to)
	var along := (to - from).normalized() if to.distance_to(from) > 0.01 else Vector2.ZERO
	var least := minf(Rules.OCTOPUS_GOALIE_MIN_CATCH, from.distance_to(to))
	if from.distance_to(q) < least:
		q = from + along * least
	return q


## A goalie swats barrel i away: back toward the deck and away from the
## tentacle, harmless, rolling overboard.
func _swat(sim: RoundSim, i: int) -> void:
	var k := barrel_goalie[i]
	var at := barrel_pos[i]
	var back := -barrel_vel[i].normalized() if barrel_vel[i].length() > 0.01 else -head_point().normalized()
	var off := (at - base(k)).normalized() if at.distance_to(base(k)) > 0.01 else back
	var dir := (back * Rules.OCTOPUS_GOALIE_SWAT_BACK + off * (1.0 - Rules.OCTOPUS_GOALIE_SWAT_BACK)).normalized()
	barrel_state[i] = Barrel.SWATTED
	barrel_vel[i] = dir * Rules.OCTOPUS_GOALIE_SWAT_SPEED
	barrel_goalie[i] = -1
	sim.events.append({"t": "octopus_barrel_swat", "k": k, "by": barrel_by[i], "s": barrel_serial[i],
		"x": at.x, "z": at.y, "dx": dir.x, "dz": dir.y})
	say(sim, "blocked")


## A golfed-back barrel hits it in the face: damage, and a short daze.
func _barrel_smash(sim: RoundSim, i: int) -> void:
	var at := barrel_pos[i]
	barrel_state[i] = Barrel.FREE
	var by: Fighter = sim.fighters.get(barrel_by[i])
	var dmg := Rules.OCTOPUS_BARREL_DAMAGE
	sim.events.append({"t": "octopus_barrel_smash", "by": barrel_by[i], "s": barrel_serial[i], "dmg": dmg,
		"x": at.x, "z": at.y})
	sim.events.append({"t": "boss_hit", "by": barrel_by[i], "dmg": dmg, "stun": true, "sig": false, "shock": false,
		"x": at.x, "z": at.y, "hp": maxf(0.0, health - dmg), "part": -1})
	_hurt(sim, by, dmg)
	if is_defeated():
		return
	_stun(sim, Rules.OCTOPUS_RAGE_STUN_TIME if raging else Rules.OCTOPUS_STUN_TIME, "barrel")


## Driven barrels: a Swing released this tick that reaches one golfs it back;
## else it strikes each fighter in its path once.
func _strike_barrels(sim: RoundSim) -> void:
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] != Barrel.DRIVEN:
			continue
		var at := barrel_pos[i]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if swing_reaches(sim, f, at, Rules.OCTOPUS_BARREL_RADIUS + Rules.OCTOPUS_BARREL_GOLF_PAD):
				barrel_state[i] = Barrel.RETURNED
				barrel_by[i] = id
				var k := goalie_for(at)
				barrel_goalie[i] = k
				sim.events.append({"t": "octopus_barrel_returned", "by": id, "s": barrel_serial[i], "x": at.x, "z": at.y,
					"k": k})
				if k >= 0:
					barrel_catch[i] = catch_point(k, at)
					sim.events.append({"t": "octopus_goalie", "k": k, "s": barrel_serial[i], "x": barrel_catch[i].x,
						"z": barrel_catch[i].y, "w": at.distance_to(barrel_catch[i]) / Rules.OCTOPUS_GOALIE_RETURN_SPEED})
				else:
					say(sim, "returned")
				break
		if barrel_state[i] != Barrel.DRIVEN:
			continue
		var n := 0
		var dir := barrel_vel[i].normalized()
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			var bit := 1 << n
			n += 1
			if (barrel_mask[i] & bit) != 0 or not _hittable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(at) > Rules.OCTOPUS_BARREL_RADIUS + f.stat("radius"):
				continue
			barrel_mask[i] |= bit
			var side := Vector2(-dir.y, dir.x)
			if side.dot(p - at) < 0.0:
				side = -side
			var push := (dir + side * Rules.OCTOPUS_BARREL_SIDE).normalized()
			var moved := hit_fighter(sim, f, push, Rules.OCTOPUS_BARREL_KNOCK, Rules.OCTOPUS_BARREL_DRAIN, Rules.OCTOPUS_BARREL_LIFT)
			sim.events.append({"t": "octopus_barrel_hit", "id": id, "s": barrel_serial[i], "x": f.pos.x, "z": f.pos.z,
				"dx": push.x, "dz": push.y, "moved": moved, "smash": f.smashed})


# --- Chip shots ------------------------------------------------------------------------

## Seconds between its chip shots now.
func chip_every() -> float:
	return (Rules.OCTOPUS_RAGE_CHIP_EVERY if raging else Rules.OCTOPUS_CHIP_EVERY) * pace


## The fighter in play farthest from its head (the first such in RoundSim's
## order), or NO_TARGET.
func _farthest(sim: RoundSim) -> int:
	var h := head_point()
	var best := NO_TARGET
	var best_d := -1.0
	for id: int in _in_play(sim):
		var f: Fighter = sim.fighters[id]
		var d := Vector2(f.pos.x, f.pos.z).distance_to(h)
		if d > best_d:
			best_d = d
			best = id
	return best


## It lines up a putt at the fighter farthest away: a short aim line (the
## Telegraph), locked on where that fighter stands now.
func _start_chip(sim: RoundSim) -> void:
	chip_wait = chip_every()
	var who := _farthest(sim)
	if who == NO_TARGET:
		return
	for i in Rules.OCTOPUS_CHIP_MAX:
		if chip_state[i] != Chip.FREE:
			continue
		serials += 1
		var h := head_point()
		var inward := -h.normalized()
		var side := Vector2(-inward.y, inward.x) * (1.0 if serials % 2 == 0 else -1.0)
		var from := h + inward * (Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_CHIP_OUT) + side * Rules.OCTOPUS_CHIP_SIDE
		var f: Fighter = sim.fighters[who]
		var at := Vector2(f.pos.x, f.pos.z)
		chip_state[i] = Chip.AIM
		chip_pos[i] = from
		chip_dir[i] = (at - from).normalized() if at.distance_to(from) > 0.1 else inward
		chip_t[i] = Rules.OCTOPUS_CHIP_AIM
		chip_who[i] = who
		chip_by[i] = NO_TARGET
		chip_serial[i] = serials
		sim.events.append({"t": "octopus_chip_aim", "s": serials, "to": who, "w": chip_t[i], "x": from.x, "z": from.y,
			"dx": chip_dir[i].x, "dz": chip_dir[i].y})
		say(sim, "chip")
		return


## Putts still being lined up are called off.
func _clear_chip_aims() -> void:
	for i in Rules.OCTOPUS_CHIP_MAX:
		if chip_state[i] == Chip.AIM:
			chip_state[i] = Chip.FREE


## Its putts: lined up every chip_every() s (holding while its head is busy),
## putted once aimed, rolling until they hit a fighter (a Parrying one sends
## the ball back), the mast or the sea; a ball sent back flies at its face.
func _step_chips(sim: RoundSim) -> void:
	if not _head_busy():
		chip_wait = maxf(0.0, chip_wait - Rules.DT)
		if chip_wait <= 0.0:
			_start_chip(sim)
	var h := head_point()
	for i in Rules.OCTOPUS_CHIP_MAX:
		match chip_state[i]:
			Chip.AIM:
				chip_t[i] = maxf(0.0, chip_t[i] - Rules.DT)
				if chip_t[i] <= 0.0:
					chip_state[i] = Chip.ROLL
					sim.events.append({"t": "octopus_chip", "s": chip_serial[i], "to": chip_who[i],
						"x": chip_pos[i].x, "z": chip_pos[i].y, "dx": chip_dir[i].x, "dz": chip_dir[i].y})
			Chip.ROLL:
				_roll_chip(sim, i)
			Chip.BACK:
				var to := h - chip_pos[i]
				if to.length() > 0.01:
					chip_dir[i] = to.normalized()
				chip_pos[i] += chip_dir[i] * Rules.OCTOPUS_CHIP_RETURN_SPEED * Rules.DT
				chip_t[i] += Rules.DT
				if chip_pos[i].distance_to(h) <= Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_CHIP_RADIUS:
					_chip_smash(sim, i)


func _roll_chip(sim: RoundSim, i: int) -> void:
	var at := chip_pos[i]
	var to := at + chip_dir[i] * Rules.OCTOPUS_CHIP_SPEED * Rules.DT
	chip_t[i] += Rules.DT
	if to.length() > rim + Rules.OCTOPUS_CHIP_RADIUS or sim.hazard.blocks_swing(Vector3(at.x, 0.0, at.y), Vector3(to.x, 0.0, to.y)):
		chip_state[i] = Chip.FREE
		sim.events.append({"t": "octopus_chip_gone", "s": chip_serial[i], "mast": to.length() <= rim + Rules.OCTOPUS_CHIP_RADIUS,
			"x": to.x, "z": to.y})
		return
	chip_pos[i] = to
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, at, to)) > Rules.OCTOPUS_CHIP_RADIUS + f.stat("radius"):
			continue
		if parrying(f):
			f.parry_succeeded()
			_chip_back(sim, i, f)
			return
		chip_state[i] = Chip.FREE
		var moved := hit_fighter(sim, f, chip_dir[i], Rules.OCTOPUS_CHIP_KNOCK, Rules.OCTOPUS_CHIP_DRAIN, Rules.OCTOPUS_CHIP_LIFT)
		sim.events.append({"t": "octopus_chip_hit", "id": id, "s": chip_serial[i], "x": f.pos.x, "z": f.pos.z,
			"dx": chip_dir[i].x, "dz": chip_dir[i].y, "moved": moved, "smash": f.smashed})
		return


## A Swing released this tick that reaches a rolling ball putts it back.
func _strike_chips(sim: RoundSim) -> void:
	for i in Rules.OCTOPUS_CHIP_MAX:
		if chip_state[i] != Chip.ROLL:
			continue
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if swing_reaches(sim, f, chip_pos[i], Rules.OCTOPUS_CHIP_RADIUS + Rules.OCTOPUS_CHIP_GOLF_PAD):
				_chip_back(sim, i, f)
				break


func _chip_back(sim: RoundSim, i: int, f: Fighter) -> void:
	chip_state[i] = Chip.BACK
	chip_by[i] = f.id
	chip_t[i] = 0.0
	sim.events.append({"t": "octopus_chip_returned", "by": f.id, "s": chip_serial[i], "parry": parrying(f),
		"x": chip_pos[i].x, "z": chip_pos[i].y})


## A ball putted back hits it in the face: a little damage, no guard.
func _chip_smash(sim: RoundSim, i: int) -> void:
	var at := chip_pos[i]
	chip_state[i] = Chip.FREE
	var by: Fighter = sim.fighters.get(chip_by[i])
	var dmg := Rules.OCTOPUS_CHIP_DAMAGE
	sim.events.append({"t": "octopus_chip_smash", "by": chip_by[i], "s": chip_serial[i], "dmg": dmg, "x": at.x, "z": at.y})
	sim.events.append({"t": "boss_hit", "by": chip_by[i], "dmg": dmg, "stun": false, "sig": false, "shock": false,
		"x": at.x, "z": at.y, "hp": maxf(0.0, health - dmg), "part": -1})
	say(sim, "chip_returned")
	_hurt(sim, by, dmg)
	if not is_defeated():
		_stun(sim, Rules.OCTOPUS_CHIP_STUN_TIME, "chip")


# --- Tentacle grab ---------------------------------------------------------------------

## A free tentacle moves to the rail spot nearest a fighter and rears over a
## circle where it stands (no further than OCTOPUS_GRAB_REACH from its spot):
## the Telegraph, waiting for the tentacle to get there.
func _start_grab(sim: RoundSim, ids: Array[int]) -> void:
	_clear_swings()
	var target := _pick(ids)
	var f: Fighter = sim.fighters[target]
	var at := Vector2(f.pos.x, f.pos.z)
	var k := _nearest(_grabbers(), at)
	t_grip[k] = _free_grip_near(at, k)
	var travel := travel_left(k)
	var b := home(k)
	grab_k = k
	grab_id = NO_TARGET
	grab_at = b + (at - b).limit_length(Rules.OCTOPUS_GRAB_REACH)
	grab_hp = Rules.OCTOPUS_GRAB_FREE
	_set_act(Act.GRAB_WINDUP, (Rules.OCTOPUS_RAGE_GRAB_TELEGRAPH if raging else Rules.OCTOPUS_GRAB_TELEGRAPH) + travel)
	sim.events.append({"t": "octopus_grab_windup", "k": k, "to": target, "w": act_len, "r": Rules.OCTOPUS_GRAB_RADIUS,
		"x": grab_at.x, "z": grab_at.y})
	say(sim, "grab")


## The tentacle comes down on its circle: it grabs the fighter there nearest
## the middle (one it can move: not dodging, rooted or in Armor), or misses.
func _grab(sim: RoundSim) -> void:
	var best := NO_TARGET
	var best_d := INF
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f) or f.is_hidden() or f.is_rooted() or f.is_armored():
			continue
		var d := Vector2(f.pos.x, f.pos.z).distance_to(grab_at)
		if d <= Rules.OCTOPUS_GRAB_RADIUS + f.stat("radius") and d < best_d:
			best_d = d
			best = id
	if best == NO_TARGET:
		sim.events.append({"t": "octopus_grab_miss", "k": grab_k, "x": grab_at.x, "z": grab_at.y})
		_drop_grab()
		_set_act(Act.IDLE, idle_time())
		return
	grab_id = best
	var held: Fighter = sim.fighters[best]
	grab_at = Vector2(held.pos.x, held.pos.z)
	_set_act(Act.GRAB, Rules.OCTOPUS_GRAB_HOLD)
	sim.events.append({"t": "octopus_grab", "k": grab_k, "id": best, "x": grab_at.x, "z": grab_at.y})


## Where a fighter it drags is bitten: its beak, at the front of its head.
func beak() -> Vector2:
	var h := head_point()
	return h - h.normalized() * Rules.OCTOPUS_HEAD_RADIUS


## It drags the fighter it holds toward its beak, squeezing; at the beak (or
## after OCTOPUS_GRAB_HOLD) it bites and flings it back across the deck.
func _step_grab(sim: RoundSim) -> void:
	var f: Fighter = sim.fighters.get(grab_id)
	if f == null or not f.is_in() or f.is_untouchable() or grab_k < 0 or t_state[grab_k] == Grip.SEVERED:
		_drop_grab()
		_set_act(Act.IDLE, idle_time())
		return
	var p := Vector2(f.pos.x, f.pos.z)
	grab_at = p
	var to := beak() - p
	if to.length() <= Rules.OCTOPUS_GRAB_BITE_AT + f.stat("radius") or act_time >= act_len - 0.0001:
		_bite(sim, f)
		return
	f.drain_balance(Rules.OCTOPUS_GRAB_SQUEEZE * Rules.DT)
	var v := to.normalized() * Rules.OCTOPUS_GRAB_DRAG_SPEED
	if not f.launch(Vector3(v.x, 0.0, v.y)):
		_drop_grab()
		_set_act(Act.IDLE, idle_time())


func _bite(sim: RoundSim, f: Fighter) -> void:
	var dir := -head_point().normalized()
	var moved := hit_fighter(sim, f, dir, Rules.OCTOPUS_GRAB_BITE_KNOCK, Rules.OCTOPUS_GRAB_BITE_DRAIN, Rules.OCTOPUS_GRAB_BITE_LIFT)
	sim.events.append({"t": "octopus_grab_bite", "id": f.id, "k": grab_k, "x": f.pos.x, "z": f.pos.z, "dx": dir.x,
		"dz": dir.y, "moved": moved, "smash": f.smashed})
	_drop_grab()
	_set_act(Act.IDLE, idle_time())


## A teammate's strikes (or a sever) free the fighter it held.
func _free_grab(sim: RoundSim, by: Fighter) -> void:
	sim.events.append({"t": "octopus_grab_free", "k": grab_k, "id": grab_id, "by": by.id if by != null else NO_TARGET,
		"x": grab_at.x, "z": grab_at.y})
	say(sim, "grab_free", true)
	_drop_grab()
	_set_act(Act.IDLE, idle_time())


func _drop_grab() -> void:
	grab_k = -1
	grab_id = NO_TARGET


# --- Waves over the low rail -------------------------------------------------------------

## While the deck leans far enough, a wave builds (the Telegraph) and washes
## over the low side; another follows OCTOPUS_WAVE_EVERY later while it leans.
func _step_wave(sim: RoundSim) -> void:
	var deck := sim.hazard as JunkDeck
	if deck == null:
		return
	wave_wait = maxf(0.0, wave_wait - Rules.DT)
	if wave_left > 0.0:
		wave_left = maxf(0.0, wave_left - Rules.DT)
		if wave_left <= 0.0:
			_wash(sim)
		return
	if wave_wait > 0.0 or deck.tilt_amount() < Rules.OCTOPUS_WAVE_MIN_TILT:
		return
	wave_dir = deck.low_side()
	wave_left = Rules.OCTOPUS_WAVE_WARN
	sim.events.append({"t": "octopus_wave_warn", "w": wave_left, "dx": wave_dir.x, "dz": wave_dir.y,
		"x": wave_dir.x * rim, "z": wave_dir.y * rim})
	say(sim, "wave")


## The wave washes over the low side: everyone out that way is shoved seaward.
func _wash(sim: RoundSim) -> void:
	wave_wait = Rules.OCTOPUS_WAVE_EVERY
	sim.events.append({"t": "octopus_wave", "dx": wave_dir.x, "dz": wave_dir.y, "x": wave_dir.x * rim,
		"z": wave_dir.y * rim})
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if p.dot(wave_dir) < rim * Rules.OCTOPUS_WAVE_FROM:
			continue
		var moved := hit_fighter(sim, f, wave_dir, Rules.OCTOPUS_WAVE_KNOCK, Rules.OCTOPUS_WAVE_DRAIN, Rules.OCTOPUS_WAVE_LIFT)
		sim.events.append({"t": "octopus_wave_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "dx": wave_dir.x,
			"dz": wave_dir.y, "moved": moved, "smash": f.smashed})


# --- The back nine ---------------------------------------------------------------

## The Interlude: a pause in which it changes clubs (its bag restocked),
## announces the back nine and the deck's cargo comes loose.
func _start_interlude(sim: RoundSim) -> void:
	interlude_due = false
	_interrupt()
	_end_heave(sim)
	spare_clubs = Rules.OCTOPUS_SPARE_CLUBS
	_set_act(Act.INTERLUDE, Rules.OCTOPUS_INTERLUDE_TIME)
	var deck := sim.hazard as JunkDeck
	if deck != null:
		deck.loose_crates()
	var h := head_point()
	sim.events.append({"t": "octopus_back_nine", "w": act_len, "x": h.x, "z": h.y})
	say(sim, "back_nine", true)


# --- Stunned ---------------------------------------------------------------------------

## A returned shot reaches its face: Stunned for `length` s (its head flops
## onto the deck, every strike does full damage), unless it is Stunned
## already, in its Interlude or its outrage (then only the damage).
func _stun(sim: RoundSim, length: float, cause: String) -> void:
	if act in [Act.STUNNED, Act.INTERLUDE, Act.RAGE, Act.DEFEATED]:
		return
	_interrupt()
	_end_heave(sim)
	_set_act(Act.STUNNED, length)
	var h := head_point()
	sim.events.append({"t": "octopus_stunned", "x": h.x, "z": h.y, "w": act_len, "by": cause})


# --- Heave ---------------------------------------------------------------------------

func _can_heave(sim: RoundSim) -> bool:
	if not sim.hazard is JunkDeck or heave_left > 0.0 or heave_cool > 0.0:
		return false
	for k in TENTACLES:
		if t_state[k] != Grip.SEVERED:
			return true
	return false


## Two tentacles move to the rail on the team's side and tense (the
## Telegraph, waiting for them to get there).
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
	var travel := 0.0
	for j in mini(Rules.OCTOPUS_HEAVE_TENTACLES, free.size()):
		var k: int = free[j]
		t_grip[k] = _free_grip_near(dir.rotated(spread if j % 2 == 0 else -spread) * rim, k)
		travel = maxf(travel, travel_left(k))
		heave_k.append(k)
	_clear_swings()
	_set_act(Act.HEAVE_WINDUP, (Rules.OCTOPUS_RAGE_HEAVE_WINDUP if raging else Rules.OCTOPUS_HEAVE_WINDUP) + travel)
	sim.events.append({"t": "octopus_heave", "w": act_len, "dx": dir.x, "dz": dir.y,
		"x": dir.x * rim, "z": dir.y * rim})
	say(sim, "heave")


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


# --- Ink blob ------------------------------------------------------------------------

## It rears (INK_WINDUP, the Telegraph: a target circle on the deck where a
## fighter stands, locked there), then spits.
func _start_ink(sim: RoundSim, ids: Array[int]) -> void:
	var f: Fighter = sim.fighters[_pick(ids)]
	var h := head_point()
	ink_from = h - h.normalized() * Rules.OCTOPUS_HEAD_RADIUS
	var at := Vector2(f.pos.x, f.pos.z)
	ink_to = at.limit_length(maxf(0.0, rim - Rules.OCTOPUS_INK_RIM_INSET))
	_set_act(Act.INK_WINDUP, Rules.OCTOPUS_INK_WINDUP)
	sim.events.append({"t": "octopus_ink_windup", "w": act_len + Rules.OCTOPUS_INK_FLIGHT, "x": ink_from.x,
		"z": ink_from.y, "tx": ink_to.x, "tz": ink_to.y})


## Whether an ink blob is in the air.
func blob_flying() -> bool:
	return blob_left > 0.0


## It spits: the blob arcs from its mouth to the target circle, landing
## OCTOPUS_INK_FLIGHT s later (its head is free meanwhile).
func _spit(sim: RoundSim) -> void:
	if blob_left > 0.0:
		_splat(sim)  # the last one lands first
	blob_from = ink_from
	blob_to = ink_to
	blob_left = Rules.OCTOPUS_INK_FLIGHT
	sim.events.append({"t": "octopus_ink_spit", "w": blob_left, "x": ink_from.x, "z": ink_from.y,
		"tx": ink_to.x, "tz": ink_to.y})
	say(sim, "ink")
	_set_act(Act.INK, Rules.OCTOPUS_INK_FLIGHT + Rules.OCTOPUS_INK_RECOVER)


## The blob in the air: it lands, a strike on everyone in its splat (knocked
## outward), and a round puddle spreads where it fell.
func _step_blob(sim: RoundSim) -> void:
	if blob_left <= 0.0:
		return
	blob_left = maxf(0.0, blob_left - Rules.DT)
	if blob_left <= 0.0:
		_splat(sim)


func _splat(sim: RoundSim) -> void:
	blob_left = 0.0
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not _hittable(f):
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		if p.distance_to(blob_to) > Rules.OCTOPUS_INK_SPLAT_RADIUS + f.stat("radius"):
			continue
		var dir := (p - blob_to).normalized() if p.distance_to(blob_to) > 0.05 else (blob_to - blob_from).normalized()
		var moved := hit_fighter(sim, f, dir, Rules.OCTOPUS_INK_KNOCK, Rules.OCTOPUS_INK_DRAIN, Rules.OCTOPUS_INK_LIFT)
		sim.events.append({"t": "octopus_ink_hit", "id": id, "x": f.pos.x, "z": f.pos.z, "dx": dir.x, "dz": dir.y,
			"moved": moved, "smash": f.smashed})
	ink.append({"x": blob_to.x, "z": blob_to.y, "age": 0.0, "left": Rules.OCTOPUS_INK_TIME})
	if ink.size() > Rules.OCTOPUS_INK_MAX:
		ink.remove_at(0)
	sim.events.append({"t": "octopus_ink", "x": blob_to.x, "z": blob_to.y})


## A puddle's radius now: it spreads out over OCTOPUS_INK_SPREAD s, then
## shrinks as it dries (its last OCTOPUS_INK_DRY s).
static func puddle_radius(age: float, left: float) -> float:
	var grow := clampf(age / Rules.OCTOPUS_INK_SPREAD, 0.0, 1.0)
	var spread := 1.0 - (1.0 - grow) * (1.0 - grow)  # eased out
	var dry := clampf(left / Rules.OCTOPUS_INK_DRY, Rules.OCTOPUS_INK_DRY_MIN, 1.0)
	return Rules.OCTOPUS_INK_PUDDLE_RADIUS * maxf(spread, Rules.OCTOPUS_INK_SPREAD_FROM) * dry


## Whether a spot is in an ink puddle (r: the fighter's foot).
func in_ink(p: Vector2, r: float) -> bool:
	for g: Dictionary in ink:
		if p.distance_to(Vector2(float(g["x"]), float(g["z"]))) <= puddle_radius(float(g["age"]), float(g["left"])) + r:
			return true
	return false


## The puddles spread and dry; whoever stands in one is slowed and drained.
func _step_ink(sim: RoundSim) -> void:
	_step_blob(sim)
	for i in range(ink.size() - 1, -1, -1):
		var g: Dictionary = ink[i]
		g["left"] = float(g["left"]) - Rules.DT
		g["age"] = float(g["age"]) + Rules.DT
		if float(g["left"]) <= 0.0:
			ink.remove_at(i)
	if ink.is_empty():
		return
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.OCTOPUS_TOUCH_HEIGHT or f.state == Fighter.State.LEDGE:
			continue
		if in_ink(Vector2(f.pos.x, f.pos.z), f.stat("radius") * Rules.OCTOPUS_INK_FOOT):
			f.slow_time = maxf(f.slow_time, Rules.OCTOPUS_INK_SLOW_TIME)
			f.drain_balance(Rules.OCTOPUS_INK_PUDDLE_DRAIN * Rules.DT)


# --- Loose clubs (cosmetic, but on every peer) ------------------------------------------

## Flying clubs land; a club whacked across the deck slides, and sinks past the rail.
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
		var vel := Vector2(float(c["vx"]), float(c["vz"]))
		if vel.length_squared() <= 0.0:
			continue
		var at := Vector2(float(c["x"]), float(c["z"])) + vel * Rules.DT
		vel = vel.move_toward(Vector2.ZERO, Rules.OCTOPUS_CLUB_FRICTION * Rules.DT)
		c["x"] = at.x
		c["z"] = at.y
		c["vx"] = vel.x
		c["vz"] = vel.y
		if at.length() > rim:
			clubs.remove_at(i)
			sim.events.append({"t": "octopus_club_splash", "x": at.x, "z": at.y})


## A Swing released this tick whacks a club lying on the deck away.
func _whack_clubs(sim: RoundSim) -> void:
	for c: Dictionary in clubs:
		if float(c["fly"]) > 0.0:
			continue
		var at := Vector2(float(c["x"]), float(c["z"]))
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not swing_reaches(sim, f, at, Rules.OCTOPUS_CLUB_RADIUS):
				continue
			var fp := Vector2(f.pos.x, f.pos.z)
			var dir := (at - fp).normalized() if at.distance_to(fp) > 0.05 else f.facing
			var v := dir * Rules.OCTOPUS_CLUB_WHACK * lerpf(Rules.OCTOPUS_CLUB_WHACK_MIN, 1.0, clampf(f.released_swing, 0.0, 1.0))
			c["vx"] = v.x
			c["vz"] = v.y
			sim.events.append({"t": "octopus_club_whack", "by": id, "x": at.x, "z": at.y})
			break


# --- Taunts ---------------------------------------------------------------------------

## Says a Taunt for `moment` (a key of Rules.OCTOPUS_TAUNTS). Unless `force`,
## it keeps quiet within Rules.OCTOPUS_TAUNT_GAP of its last one.
func say(sim: RoundSim, moment: String, force := false) -> void:
	if not force and sim.fight_time - taunt_at < Rules.OCTOPUS_TAUNT_GAP:
		return
	var lines: Array = Rules.OCTOPUS_TAUNTS.get(moment, [])
	if lines.is_empty():
		return
	var n := _taunt_rng.randi_range(0, lines.size() - 1)
	var last := int(_said.get(moment, -1))
	if n == last and lines.size() > 1:
		n = (n + 1 + _taunt_rng.randi_range(0, lines.size() - 2)) % lines.size()
	_said[moment] = n
	taunt = [moment, n, int(taunt[2]) + 1]
	taunt_at = sim.fight_time
	var h := head_point()
	sim.events.append({"t": "octopus_taunt", "m": moment, "n": n, "x": h.x, "z": h.y})


## Its say on this tick's Ring-outs (the team's last Stock among them) and
## the team's defeat.
func after_step(sim: RoundSim) -> void:
	if is_defeated():
		return
	for ev: Dictionary in sim.events:
		match String(ev["t"]):
			"ringout":
				if int(ev.get("pool", -1)) == 0 and int(sim.stocks.get(int(ev["id"]), 0)) > 0:
					say(sim, "pool_out", true)  # the team just spent its last one
				else:
					say(sim, "ringout")
			"boss_win":
				say(sim, "wiped", true)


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
## share, busy: 0 / 1 swinging / 2 heaving / 3 travelling under the rail),
## 19 swings (flat: tentacle, aim x, z, sign, reach, grip spot x, z), 20 ink
## puddles (flat: x, z, radius now, seconds left, seconds since it landed), 21 clubs (flat: x, z, seconds of
## flight left), 22 swing number, 23 flop, 24 swing clock (s from its club
## landing), 25 ink blob (its Telegraph's from x, z, target x,
## z, then the blob in the air: from x, z, to x, z, seconds of flight left), 26 lesson swing, 27 back
## nine, 28 crabs (flat: serial, Crab, x, z, tentacle, seconds), 29 barrels
## (flat: serial, Barrel, x, z, vx, vz, seconds, goalie tentacle or -1, its
## catch x, z), 30 tee (x, z, then each
## lane's dir x, z), 31 its latest Taunt [moment, line, count], 32 each
## tentacle's seconds of travel left (0 gripping), for its Rise to land on time,
## 33 chip shots (flat: serial, Chip, x, z, dir x, z, seconds), 34 the grab
## (tentacle or -1, fighter held or NO_TARGET, circle x, z), 35 the wave
## (seconds of build-up left, low side x, z), 36 each swing's Lash, 37 the
## tee shot's waggle (seconds left, its length)]. A grabbing tentacle is busy
## 4, a goalie reaching to swat a barrel 5.
func to_snapshot() -> Array:
	var h := head_point()
	var tf := PackedFloat32Array()
	for k in TENTACLES:
		var b := base(k)
		var e := tip(k)
		var busy := 3.0 if is_travelling(k) else (1.0 if is_swinging(k) else (2.0 if heave_k.has(k) else 0.0))
		if k == grab_k and (act == Act.GRAB_WINDUP or act == Act.GRAB) and busy != 3.0:
			busy = 4.0
		if guarding(k) >= 0:
			busy = 5.0
		tf.append_array(PackedFloat32Array([b.x, b.y, e.x, e.y, t_state[k], t_hp[k] / maxf(t_hp_max, 0.001), busy]))
	var sf := PackedFloat32Array()
	var kinds := PackedFloat32Array()
	for j in swings.size():
		var reach := Rules.OCTOPUS_SWING_REACH
		if sw_kind[j] == Lash.SWEEP:
			reach = Rules.OCTOPUS_SWEEP_REACH
		elif sw_kind[j] == Lash.SLAM:
			reach = Rules.OCTOPUS_SLAM_LENGTH
		var g := home(swings[j])
		sf.append_array(PackedFloat32Array([swings[j], sw_aim[j].x, sw_aim[j].y, sw_sign[j], reach, g.x, g.y]))
		kinds.append(sw_kind[j])
	var inf := PackedFloat32Array()
	for g: Dictionary in ink:
		inf.append_array(PackedFloat32Array([g["x"], g["z"], puddle_radius(float(g["age"]), float(g["left"])),
			g["left"], g["age"]]))
	var cf := PackedFloat32Array()
	for c: Dictionary in clubs:
		cf.append_array(PackedFloat32Array([c["x"], c["z"], c["fly"]]))
	var crabs := PackedFloat32Array()
	for i in Rules.OCTOPUS_CRAB_MAX:
		if crab_state[i] != Crab.FREE:
			crabs.append_array(PackedFloat32Array([crab_serial[i], crab_state[i], crab_pos[i].x, crab_pos[i].y,
				crab_k[i], crab_t[i]]))
	var barrels := PackedFloat32Array()
	for i in Rules.OCTOPUS_BARREL_MAX:
		if barrel_state[i] != Barrel.FREE:
			barrels.append_array(PackedFloat32Array([barrel_serial[i], barrel_state[i], barrel_pos[i].x, barrel_pos[i].y,
				barrel_vel[i].x, barrel_vel[i].y, barrel_t[i], barrel_goalie[i], barrel_catch[i].x, barrel_catch[i].y]))
	var tee := PackedFloat32Array([tee_at.x, tee_at.y])
	for d in tee_dirs:
		tee.append_array(PackedFloat32Array([d.x, d.y]))
	var clock := swing_clock()
	var travel := PackedFloat32Array()
	for k in TENTACLES:
		travel.append(travel_left(k) if is_travelling(k) else 0.0)
	var chips := PackedFloat32Array()
	for i in Rules.OCTOPUS_CHIP_MAX:
		if chip_state[i] != Chip.FREE:
			chips.append_array(PackedFloat32Array([chip_serial[i], chip_state[i], chip_pos[i].x, chip_pos[i].y,
				chip_dir[i].x, chip_dir[i].y, chip_t[i]]))
	var grabbing := act == Act.GRAB_WINDUP or act == Act.GRAB
	return [kind, pos.x, pos.z, -h.normalized().x, -h.normalized().y, act, act_time, health, max_health,
		h.x, h.y, act_len, rim, spare_clubs, heave_left, heave_dir.x, heave_dir.y, raging,
		tf, sf, inf, cf, swing_no, flop, clock if clock != INF else 99.0,
		PackedFloat32Array([ink_from.x, ink_from.y, ink_to.x, ink_to.y, blob_from.x, blob_from.y, blob_to.x, blob_to.y,
			blob_left]), lesson, back_nine,
		crabs, barrels, tee, taunt.duplicate(), travel, chips,
		PackedFloat32Array([grab_k if grabbing else -1, grab_id if grabbing else NO_TARGET, grab_at.x, grab_at.y]),
		PackedFloat32Array([wave_left, wave_dir.x, wave_dir.y]), kinds, PackedFloat32Array([tee_left, tee_len])]
