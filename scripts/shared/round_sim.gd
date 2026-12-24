class_name RoundSim
extends RefCounted
## One round: countdown, fight, sudden death and the result. Runs only on the
## server; clients see it through snapshots.

enum Phase { COUNTDOWN, FIGHT, OVER }

const NO_WINNER := -1
const NO_FRONT_RUNNER := -1
## Collision response for two simultaneous Flash Cuts (m/s).
const FLASH_CUT_CLASH_SPEED := 7.0
const FLASH_CUT_CLASH_LIFT := 2.5

var fighters: Dictionary = {}  ## int id -> Fighter, in spawn order
var phase: int = Phase.COUNTDOWN
var phase_time: float = 0.0
var fight_time: float = 0.0
var arena_radius: float = Rules.ARENA_RADIUS
var sudden_death: bool = false
## Seconds into the fight that Sudden death starts: later with more Stocks
## (Rules.sudden_death_at, set in setup).
var sudden_death_at: float = Rules.SUDDEN_DEATH_AT
var ringout_times: Dictionary = {}  ## int id -> fight_time of the ring-out
var stocks: Dictionary = {}  ## fighter id -> Stocks left, including the current life
## Boss Rush (ADR 0014): the team Stock pool, spare Stocks every fighter
## shares (-1 outside Boss Rush). A Ring-out with none left of its own spends
## one from here, if there is one.
var team_stocks: int = -1
## Boss Rush: the Boss the team fights (null outside Boss Rush). Part of the
## simulation like the fighters, but not one of them.
var boss: Boss = null
var hazard: Hazard = Hazard.new()  ## this round's arena hazard; hazard.arena_id names the arena
var twists: Twists = Twists.new()  ## random happenings; off unless the Room turns them on
var winner: int = NO_WINNER
## Training (ADR 0012): the Round never ends and never reaches Sudden death,
## and a fighter rung out stands again on its spawn spot
## Rules.PRACTICE_RESPAWN_TIME after its Ring-out ("respawn" event).
var practice: bool = false
var _demo_recovery_next := 2.0
var gone: Dictionary = {}  ## fighter id -> true: taken out by eliminate(), never respawned
var is_draw: bool = false
## Teams mode (glossary: Team): int id -> team (0 or 1). Empty in free-for-all.
## Teammates never strike, shove or drain each other (is_ally).
var teams: Dictionary = {}
var winner_team: int = Rules.NO_TEAM  ## in teams mode, the team that won the round
## What happened this tick, for client effects: {"t": "hit"|"swing"|"ringout"|...}
var events: Array = []
## Every Flash Cut (glossary) running this tick: fighter id -> {"from": Vector3,
## "to": Vector3, "dir": Vector2}, the stretch of path its fighter dashed this
## tick (from == to on the tick it starts) and the dash's direction. Filled
## after the fighters step, before hazard.round_step(), so a hazard can see
## what was dashed through: see flash_cut_through(). Cleared every tick.
var flash_cuts: Dictionary = {}
## Hair Clone decoys (glossary: Hair Clone): owner fighter id -> {"pos": Vector3,
## "facing": Vector2, "up": bool}, one per vanished fighter, from the tick it
## vanishes until it reappears. "up" turns false when a strike pops the decoy;
## the entry stays so the owner's vanish spot is still known. In the snapshot
## as "cl" (clones_to_array).
var clones: Dictionary = {}
## Cheese puddles from Xiao Shu's Cheesy Scurry (Rules.CHEESE_*): each
## {"owner": fighter id, "pos": Vector3, "left": seconds}. An opponent of the
## owner touching one gets Fighter.slow_time. In the snapshot as "ch".
var cheese: Array[Dictionary] = []
## Music notes in flight: plain simulation data, included in rollback state.
var music_notes: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var _next_projectile := 0

## Boss Rush: the human players (not bots) who asked to skip the Boss's
## opening speech (Boss.intro_time): id -> true. Once every one has, the
## countdown jumps to its usual last Rules.COUNTDOWN.
var skip_votes: Dictionary = {}
## The human players seen with Swing and Parry up since the speech began (id
## -> true): only a press after that votes, so a button held into the
## countdown (from the ladder's between-rungs screen) never skips it.
var skip_ready: Dictionary = {}

var _confirm_time: float = -1.0
var _dash_struck: Dictionary = {}  ## dashing fighter id -> {struck id: true}, this dash
var _sig_shoved: Dictionary = {}  ## fighter id -> {shoved id: true}, its "roll"/"pass" shockwave this move
var _cut_struck: Dictionary = {}  ## cutting fighter id -> {sliced id: true}, this Flash Cut
## Dumpling Avalanche: rolling Panda id -> {rider id: {"ang": its angle round
## the ball from the facing, "st": its state_time when last placed}}, from the
## tick the roll starts until it ends.
var _carried: Dictionary = {}
## Catch of the Day: Bear id -> {"id": hooked fighter, "from": Vector3 where it
## was hooked, "t": the bear's state_time then, "st": its state_time when last
## placed}, while it is reeled in.
var _hooked: Dictionary = {}
var _cast_reach: Dictionary = {}  ## Bear id -> how far its line had flown out by last tick
var _lashed: Dictionary = {}  ## frog id -> id of the fighter its tongue caught, until the paddle smacks it
## Golf-Fu: the fighter ids in the order they line up on the tee (see
## tee_line()); the front row rotates each hole (MatchSim). Empty: fighter order.
var tee_order: Array[int] = []
## Golf-Fu's Front-runner (glossary): its fighter id, or NO_FRONT_RUNNER for none,
## and the fight tick it last changed (on or off): each change holds for
## Rules.GOLF_FU_CATCHUP_HOLD s. Mirrored in each Fighter.front_runner.
var front_runner: int = NO_FRONT_RUNNER
var front_runner_tick: int = -1000000


## entries: [{"id": int, "animal": String}, ...]
## boss_id: a Boss Rush Round against this Boss (Rules.BOSSES), on its own
## arena (arena_id is then ignored); every fighter is on one team, and
## stock_count is the team Stock pool.
## tee: Golf-Fu's tee order (fighter ids, see tee_order); empty: entry order.
func setup(entries: Array, arena_id: String = Rules.DEFAULT_ARENA, stock_count := 1, boss_id := "",
		tee: Array[int] = []) -> void:
	tee_order = tee.duplicate()
	if boss_id != "":
		arena_id = String(Rules.boss(boss_id).get("arena", arena_id))
	hazard = Hazard.make(arena_id)
	sudden_death_at = Rules.sudden_death_at(stock_count)
	if hazard is GongGolf:
		arena_radius = Rules.GONG_ARENA_RADIUS
	if boss_id != "":
		arena_radius = float(Rules.boss(boss_id).get("radius", Rules.ARENA_RADIUS))
		boss = Boss.make(boss_id, entries.size())
		team_stocks = maxi(0, stock_count)
	var n := entries.size()
	for i in n:
		var e: Dictionary = entries[i]
		var f := Fighter.new()
		f.id = int(e["id"])
		f.set_animal(String(e["animal"]))
		if boss != null:
			teams[f.id] = 0  # one team against the Boss: teammates never strike each other
		elif int(e.get("team", Rules.NO_TEAM)) != Rules.NO_TEAM:
			teams[f.id] = int(e["team"])
		f.pos = _spawn_position(i, n, f.id)
		f.facing = Vector2(-f.pos.x, -f.pos.z).normalized()
		if boss != null:
			f.facing = Vector2(boss.pos.x - f.pos.x, boss.pos.z - f.pos.z).normalized()
		fighters[f.id] = f
		if boss != null:
			stocks[f.id] = 1  # its own life; spare ones come from the team pool
		elif stock_count > 0 and not hazard is GongGolf:
			stocks[f.id] = stock_count
	if hazard is GolfFu:
		(hazard as GolfFu).begin(self)
	elif hazard is GongGolf:
		(hazard as GongGolf).begin(self)


## Golf-Fu: every fighter id in the order they line up on the tee: tee_order's
## first, then any it leaves out, in fighter order.
func tee_line() -> Array[int]:
	var out: Array[int] = []
	for id: int in tee_order:
		if fighters.has(id) and not out.has(id):
			out.append(id)
	for id: int in fighters:
		if not out.has(id):
			out.append(id)
	return out


func _spawn_position(i: int, count: int, id: int) -> Vector3:
	if hazard.arena_id == Rules.MODE_GONG_GOLF:
		var team := int(teams.get(id, 0))
		var lane := 0
		for other: int in fighters:
			if int(teams.get(other, Rules.NO_TEAM)) == team:
				lane += 1
		# Lanes either side of the middle, working outward: -1, 1, -3, 3 lane widths.
		var across := float(2 * (lane / 2) + 1) * (1.0 if lane % 2 == 1 else -1.0)
		return Vector3(Rules.GONG_SPAWN_X * (2 * team - 1), 0.0, Rules.GONG_SPAWN_LANE * across)
	if boss != null:
		# The team side by side, facing the Boss across the arena.
		return Vector3((float(i) - float(count - 1) * 0.5) * Rules.BOSS_SPAWN_SPACING, 0.0, Rules.BOSS_SPAWN_Z)
	var ang := TAU * float(i) / float(count)
	return Vector3(cos(ang), 0.0, sin(ang)) * minf(Rules.SPAWN_RADIUS, arena_radius - 1.0)


## inputs: int id -> InputFrame. A missing id stands still.
func step(inputs: Dictionary) -> void:
	events.clear()
	flash_cuts.clear()
	phase_time += Rules.DT
	if phase == Phase.COUNTDOWN:
		var intro := intro_time()
		if intro > 0.0 and phase_time < intro:
			_skip_votes(inputs, intro)
		if phase_time >= Rules.COUNTDOWN + intro - 0.0001:
			_set_phase(Phase.FIGHT)
			events.append({"t": "fight"})
		return
	if phase == Phase.FIGHT:
		fight_time += Rules.DT
		if practice and Rules.demo_recovery:
			_recovery_demo()
		_update_arena()
		_dry_puddles()
		if Rules.demo_smash:
			for id in fighters:
				(fighters[id] as Fighter).balance = 0.0
		if hazard.holds_play():
			hazard.round_step(self)  # Gongball's kickoff: everyone stands still
			return

	var idle := InputFrame.new()
	for id in fighters:
		var f: Fighter = fighters[id]
		var input: InputFrame = inputs.get(id, idle)
		f.dummy_parry = practice and id <= Rules.BOT_ID_BASE and input.dummy_parry
		f.step(input, Rules.DT, arena_radius, hazard)
	_flash_cut_clashes()
	_shove_apart()
	if boss != null:
		# The Boss moves (and charges into fighters) before their strikes land,
		# then its body pushes them aside, before the arena's solid parts do.
		if phase == Phase.FIGHT:
			boss.boss_step(self)
		boss.push_out(self)
	for id in fighters:
		var f: Fighter = fighters[id]
		# A Smashed fighter flies over Golf-Fu's walls (Hazard.smash_flies_through).
		if f.is_in() and not (f.smash_out and hazard.smash_flies_through()):
			f.pos = hazard.resolve_solid(f.pos, f.stat("radius"))
	if boss != null and phase == Phase.FIGHT:
		boss.before_strikes(self)
	for id in fighters:
		var f: Fighter = fighters[id]
		if f.released_swing >= 0.0:
			_swing(f)
		if f.released_projectile and f.state == Fighter.State.PROJECTILE:
			_spawn_projectile(f)
		if f.combo_strike > 0:
			_combo(f)
	for id in fighters:
		_flash_cut(fighters[id] as Fighter)
	for id in fighters:
		_signature(fighters[id] as Fighter)
	_music_notes_step()
	if phase == Phase.FIGHT:
		_step_projectiles()
	_cheese_step()

	if phase != Phase.FIGHT:
		return
	if hazard is PuppetStage:
		(hazard as PuppetStage).boss_raging = boss != null and boss.is_raging()
	hazard.round_step(self)
	if hazard is PuppetStage and boss != null:
		for at: Vector3 in (hazard as PuppetStage).bursts:
			boss.notice_burst(at)  # the Boss decides whether it flinches
	if phase != Phase.FIGHT:
		return  # the clock or a Golden gong ended Gongball
	twists.round_step(self)
	_record_ringouts()
	if hazard is GolfFu:
		_front_runner_step(hazard as GolfFu)
	_respawn_due()
	if not practice and not hazard is GongGolf:
		_check_end()
	if boss != null:
		boss.after_step(self)  # its say on this tick's Ring-outs and result


## Seconds of the countdown before its usual Rules.COUNTDOWN: the Boss's
## opening speech, if it has one (Boss.intro_time).
func intro_time() -> float:
	return boss.intro_time() if boss != null else 0.0


## The whole countdown's length.
func countdown_time() -> float:
	return Rules.COUNTDOWN + intro_time()


## How many human players there are (bots never vote to skip the speech).
func humans() -> int:
	var n := 0
	for id: int in fighters:
		if id > 0 and not gone.has(id):
			n += 1
	return n


## During the Boss's speech: a human player pressing Swing or Parry votes to
## skip it; once all have, the countdown jumps past it.
func _skip_votes(inputs: Dictionary, intro: float) -> void:
	for id: int in press_votes(inputs, skip_votes, skip_ready):
		events.append({"t": "speech_vote", "id": id})
	var n := humans()
	if n > 0 and votes_in(skip_votes) >= n:
		phase_time = maxf(phase_time, intro)
		events.append({"t": "speech_skip"})


## A vote by button (the Boss's speech, the ladder's between-rungs screen):
## every human player still in who presses Swing or Parry now, having been
## seen with both up since the vote began (`ready`), joins `votes` (id ->
## true). A missing input counts as both up. Returns the new voters, in
## fighters order.
func press_votes(inputs: Dictionary, votes: Dictionary, ready: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for id: int in fighters:
		if id <= 0 or gone.has(id) or votes.has(id):
			continue
		var input: InputFrame = inputs.get(id)
		if input == null or not (input.swing or input.parry):
			ready[id] = true
		elif ready.has(id):
			votes[id] = true
			out.append(id)
	return out


## How many of `votes` are human players still in (a player who left takes
## their vote with them).
func votes_in(votes: Dictionary) -> int:
	var n := 0
	for id: int in fighters:
		if votes.has(id) and not gone.has(id):
			n += 1
	return n


## Debug-only practice: place the local player at the rim and launch outward.
func _recovery_demo() -> void:
	if fight_time < _demo_recovery_next:
		return
	for id in fighters:
		var f: Fighter = fighters[id]
		if id <= 0 or f.state != Fighter.State.NORMAL:
			continue
		f.pos = Vector3(arena_radius - 0.3, 0, 0)
		f.balance = Rules.BALANCE_MAX
		f.dodge_cooldown = 0.0
		f.sig_cooldown = 0.0
		f.apply_hit(Vector2.RIGHT, 0.65, 1.0)
		_demo_recovery_next = fight_time + 8.0
		return


## Removes a fighter from the round, e.g. when its player disconnects.
func eliminate(id: int) -> void:
	if not fighters.has(id):
		return
	var f: Fighter = fighters[id]
	f.eliminate()
	gone[id] = true
	if hazard is GolfFu:
		(hazard as GolfFu).leave(id)
		return
	if stocks.has(id):
		stocks[id] = 0
	if phase == Phase.FIGHT:
		_record_ringouts()
		if not practice and not hazard is GongGolf:
			_check_end()


func _update_arena() -> void:
	if practice or hazard is GongGolf or boss != null or fight_time < sudden_death_at:
		return
	if not sudden_death:
		sudden_death = true
		events.append({"t": "sudden_death"})
	var t := clampf((fight_time - sudden_death_at) / Rules.SUDDEN_DEATH_DURATION, 0.0, 1.0)
	arena_radius = lerpf(Rules.ARENA_RADIUS, Rules.SUDDEN_DEATH_MIN_RADIUS, t)


## The ball can be hit and held, but it never takes a player's slot.
func _combat_targets(attacker: Fighter) -> Array:
	var targets := fighters.values()
	var ball: GongBall
	if hazard is GolfFu:
		# A lost ball (a Dunk) cannot be struck until it is back.
		if not (hazard as GolfFu).is_lost(attacker.id):
			ball = (hazard as GolfFu).ball_for(attacker.id)
	elif hazard is GongGolf:
		ball = (hazard as GongGolf).live_ball(attacker.id)
	elif boss != null:
		ball = boss.ball()  # the Pearl Dragon's Pearl, while it lies free
	if ball != null:
		targets.append(ball)
	targets.append_array(hazard.strike_targets())  # the Puppet Stage's firecrackers
	if boss != null and boss.is_in():
		boss.aim_from(Vector2(attacker.pos.x, attacker.pos.z))
		targets.append(boss)
	return targets


func _combat_target(id: int) -> Fighter:
	if id == Rules.BOSS_ID and boss != null:
		return boss
	if hazard is GolfFu:
		var ball := (hazard as GolfFu).ball_by_target(id)
		if ball != null:
			return null if (hazard as GolfFu).is_lost((hazard as GolfFu).owner_of(ball)) else ball
	elif id == GongBall.TARGET_ID and hazard is GongGolf:
		return (hazard as GongGolf).live_ball()
	elif id == GongBall.TARGET_ID and boss != null and boss.ball() != null:
		return boss.ball()
	var prop := hazard.strike_target(id)
	if prop != null:
		return prop
	return fighters.get(id)


func _spawn_projectile(f: Fighter) -> void:
	var at := Vector2(f.pos.x, f.pos.z)
	projectiles.append({"id": _next_projectile, "owner": f.id, "animal": f.animal, "power": f.stat("power"),
		"pos": at, "dir": f.facing, "left": Rules.PROJECTILE_RANGE, "returns": 0})
	events.append({"t": "projectile_cast", "id": f.id, "animal": f.animal, "x": at.x, "z": at.y,
		"fx": f.facing.x, "fz": f.facing.y})
	_next_projectile += 1


func _step_projectiles() -> void:
	for index in range(projectiles.size() - 1, -1, -1):
		var shot: Dictionary = projectiles[index]
		var owner: Fighter = fighters.get(int(shot["owner"]))
		if owner == null or gone.has(owner.id):
			projectiles.remove_at(index)
			continue
		var at: Vector2 = shot["pos"]
		var dir: Vector2 = shot["dir"]
		var boosts := int(shot["returns"])
		var momentum := pow(Rules.PROJECTILE_PARRY_BOOST, boosts)
		var drain_boost := pow(Rules.PROJECTILE_PARRY_BOOST, mini(boosts, Rules.PROJECTILE_PARRY_MAX_DRAIN_BOOSTS))
		var travel := minf(Rules.PROJECTILE_SPEED * momentum * Rules.DT, float(shot["left"]))
		var target: Fighter = null
		var first := travel + 0.0001
		var reachable := _combat_targets(owner)
		if boss != null:
			boss.aim_from(at)  # the shot, not its owner, is what reaches the Boss
		for o: Fighter in reachable:
			if o == owner or is_ally(owner, o) or not o.is_in() or o.is_untouchable() or o.state == Fighter.State.DODGE \
					or absf(o.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			var offset := Vector2(o.pos.x, o.pos.z) - at
			var along := offset.dot(dir)
			var across := offset.cross(dir)
			var radius := o.stat("radius") + Rules.PROJECTILE_RADIUS
			var disc := radius * radius - across * across
			if disc < 0.0:
				continue
			var half := sqrt(disc)
			var entry := maxf(0.0, along - half)
			if along + half >= 0.0 and entry < first:
				first = entry
				target = o
		var end := at + dir * (first if target != null else travel)
		var blocked := hazard.blocks_swing(Vector3(at.x, 0, at.y), Vector3(end.x, 0, end.y))
		if not blocked and target != null:
			if target.is_parrying() or target.is_dancing():
				if target.is_parrying():
					target.parry_succeeded()
				shot["owner"] = target.id
				shot["dir"] = -dir
				shot["left"] = Rules.PROJECTILE_RANGE
				shot["returns"] = boosts + 1
				shot["pos"] = end
				events.append({"t": "projectile_parry", "by": target.id, "x": end.x, "z": end.y})
				continue
			_strike(owner, target, dir, Rules.PROJECTILE_HIT_CHARGE, float(shot["power"]),
				Rules.PROJECTILE_HIT_DRAIN * drain_boost, Rules.PROJECTILE_HIT_LIFT, false,
				Vector2.ZERO, 1.0, PARRY_TURNS, boosts == 0)
			blocked = true
		shot["left"] = float(shot["left"]) - travel
		shot["pos"] = at + dir * travel
		if blocked or float(shot["left"]) <= 0.0001:
			events.append({"t": "projectile_impact", "animal": shot["animal"], "x": end.x, "z": end.y,
				"fx": dir.x, "fz": dir.y})
			projectiles.remove_at(index)


func projectiles_to_array() -> Array:
	var out := []
	for shot: Dictionary in projectiles:
		var at: Vector2 = shot["pos"]
		var dir: Vector2 = shot["dir"]
		out.append([shot["id"], shot["animal"], at.x, at.y, dir.x, dir.y, shot["returns"]])
	return out


func _swing(f: Fighter) -> void:
	# A fully charged swing is a spin: all the way round, and further.
	var spin := f.released_swing >= Rules.FULL_CHARGE
	events.append({"t": "swing", "id": f.id, "c": f.released_swing, "spin": spin, "x": f.pos.x, "z": f.pos.z})
	var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
	var half_arc := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
	var drain_mult := f.mod("full_charge_drain") if f.released_swing >= Rules.FULL_CHARGE else 1.0
	for o: Fighter in _combat_targets(f):
		if o == f or not o.is_in() or is_ally(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if absf(o.pos.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		# A spin skips the arc test: straight behind measures a hair over 180°
		# in float32, which would let a fighter there slip the spin.
		if not spin and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > half_arc:
			continue
		if hazard.blocks_swing(f.pos, o.pos):
			continue
		var dir := d if dist > 0.01 and (spin or not o is GongBall) else f.facing
		# A parried swing is turned back on the attacker and stops there.
		if _strike(f, o, dir, f.released_swing, f.stat("power"), drain_mult, f.mod("knockback_lift"), false) == PARRIED:
			break
	_hit_clones(f, reach, half_arc * 2.0)
	# Then the club bites into whatever stood in its way (Bamboo Grove's stalks),
	# so a cluster chopped by this swing still shielded whoever was behind it.
	# A parried swing still bites: the club met the stalks before the parry.
	hazard.swept(self, f, reach, half_arc, 0.0, Rules.STALK_CUT_SPIN if spin else Rules.STALK_CUT_SWING)


const PARRIED := "parry"
const STRUCK := "hit"
const PARRY_TURNS := 0
const PARRY_BLOCKS := 1
const PARRY_NONE := 2


## A hit of f's Combo (glossary: Combo) strikes this tick (f.combo_strike):
## every opponent within its range and arc of f's facing (a `pass` hit: within
## `range` of the path f dashed along) is struck, away from f, or along facing
## (`ahead`) or -facing (`back`), with the hit's knock, drain and lift. Like a
## Swing: a Parry turns it back on f and ends the Combo, teammates are spared,
## decoys pop, and it sweeps the Arena's props and stalks. A `pulse` hit then
## sends its Shockwave on.
func _combo(f: Fighter) -> void:
	var n := f.combo_strike
	var h := Rules.combo_hit(f.animal, n)
	if h.is_empty() or not f.is_in() or f.state == Fighter.State.KNOCKBACK:
		return  # struck (or off the edge) this very tick: the blow never lands
	var finisher := n >= Rules.combo_hits(f.animal)
	var dash := bool(h.get("pass", false))
	var reach := float(h["range"])
	var arc := float(h["arc"])
	events.append({"t": "combo", "id": f.id, "n": n, "fin": finisher, "x": f.pos.x, "z": f.pos.z,
		"fx": f.facing.x, "fz": f.facing.y})
	# A Combo hit's knock is a launch speed like a Swing's: charge 0 scales it
	# from KNOCKBACK_MIN, and the drain from DRAIN_MIN.
	var power := float(h["knock"]) / Rules.KNOCKBACK_MIN * f.stat("power")
	var drain := float(h["drain"]) / Rules.DRAIN_MIN
	var lift := float(h["lift"]) * f.mod("knockback_lift")
	var a := Vector2(f.combo_from.x, f.combo_from.z)
	var b := Vector2(f.pos.x, f.pos.z)
	var hits: Array = []  # [distance, fighter], nearest first
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o):
			continue
		var p := Vector2(o.pos.x, o.pos.z)
		var d := p - b
		if dash:
			var near := Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(near) > f.stat("radius") + o.stat("radius") + reach:
				continue
			hits.append([(p - a).length(), o])
			continue
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if arc < 360.0 and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
			continue
		hits.append([dist, o])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var struck := {}
	var parried := false
	for e: Array in hits:
		var o: Fighter = e[1]
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dir := d if d.length() > 0.01 else f.facing
		if bool(h.get("ahead", false)):
			dir = f.facing
		elif bool(h.get("back", false)):
			dir = -f.facing
		struck[o.id] = true
		var res := _strike(f, o, dir, 0.0, power, drain, lift, false)
		if res == STRUCK:
			var ev: Dictionary = events.back()
			ev["combo"] = n
			ev["fin"] = finisher
		elif res == PARRIED:
			f.combo_end()
			parried = true
			break
	# The blow sweeps the ground like a light Swing (a finisher like a stronger
	# one): props, thin ice, boulders and stalks. A dash sweeps its lane.
	f.released_swing = Rules.COMBO_FINISH_PROP_CHARGE if finisher else Rules.COMBO_PROP_CHARGE
	var cut := {}
	if dash:
		var home := f.pos
		_hit_clones_on_path(f, a, b, f.stat("radius") + reach)
		f.pos = f.combo_from
		cut = hazard.swept(self, f, a.distance_to(b) + reach, 0.0, f.stat("radius") + reach, Rules.STALK_CUT_SWING)
		f.pos = home
	else:
		_hit_clones(f, reach, arc)
		cut = hazard.swept(self, f, reach, arc * 0.5, 0.0, Rules.STALK_CUT_SWING)
	f.released_swing = -1.0
	var pulse: Dictionary = h.get("pulse", {})
	if not pulse.is_empty() and not parried:
		_shockwave(f, pulse, struck, cut)


## Resolve opposing Flash Cuts together, before either can pass the other. The
## relative swept paths detect crossings between ticks without fighter-order bias.
func _flash_cut_clashes() -> void:
	var ids: Array = fighters.keys()
	for i in ids.size():
		var a: Fighter = fighters[ids[i]]
		if not a.cutting or not a.is_in() or a.state not in [Fighter.State.FLASH_CUT, Fighter.State.FLASH_CUT_RECOVERY]:
			continue
		for j in range(i + 1, ids.size()):
			var b: Fighter = fighters[ids[j]]
			if not b.cutting or not b.is_in() or b.state not in [Fighter.State.FLASH_CUT, Fighter.State.FLASH_CUT_RECOVERY] or is_ally(a, b):
				continue
			if absf(a.pos.y - b.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			var a0 := Vector2(a.cut_from.x, a.cut_from.z)
			var b0 := Vector2(b.cut_from.x, b.cut_from.z)
			var a1 := Vector2(a.pos.x, a.pos.z)
			var b1 := Vector2(b.pos.x, b.pos.z)
			var relative := a0 - b0
			var motion := (a1 - a0) - (b1 - b0)
			var radius := a.stat("radius") + b.stat("radius")
			var quadratic := motion.length_squared()
			if quadratic < 0.000001 or relative.dot(motion) >= 0.0:
				continue  # stationary, parallel or moving apart
			var linear := 2.0 * relative.dot(motion)
			var initial := relative.length_squared() - radius * radius
			var discriminant := linear * linear - 4.0 * quadratic * initial
			if discriminant < 0.0:
				continue
			var at := maxf(0.0, (-linear - sqrt(discriminant)) / (2.0 * quadratic))
			if at > 1.0:
				continue
			var a_hit := a0.lerp(a1, at)
			var b_hit := b0.lerp(b1, at)
			a.pos.x = a_hit.x
			a.pos.z = a_hit.y
			b.pos.x = b_hit.x
			b.pos.z = b_hit.y
			# Flash Cut is normally untouchable; end both together before launching.
			var a_dir := a.facing.normalized()
			var b_dir := b.facing.normalized()
			for fighter: Fighter in [a, b]:
				if fighter.cut_started:
					events.append({"t": "flash_cut", "id": fighter.id, "x": fighter.pos.x, "z": fighter.pos.z,
						"fx": fighter.facing.x, "fz": fighter.facing.y})
				fighter.flash_cut_caught()
				fighter.cutting = false
			a.launch(Vector3(-a_dir.x * FLASH_CUT_CLASH_SPEED, FLASH_CUT_CLASH_LIFT, -a_dir.y * FLASH_CUT_CLASH_SPEED))
			b.launch(Vector3(-b_dir.x * FLASH_CUT_CLASH_SPEED, FLASH_CUT_CLASH_LIFT, -b_dir.y * FLASH_CUT_CLASH_SPEED))
			var center := (a_hit + b_hit) * 0.5
			events.append({"t": "flash_cut_clash", "a": a.id, "b": b.id, "x": center.x, "z": center.y})
			break  # one clash per fighter in a tick


## Flash Cut (glossary): records f's path this tick in flash_cuts and slices
## every opponent it passed through, each once per cut, nearest first.
func _flash_cut(f: Fighter) -> void:
	if not f.cutting:
		return
	var dir := f.facing.normalized()
	if f.cut_started:
		_cut_struck[f.id] = {}
		events.append({"t": "flash_cut", "id": f.id, "x": f.pos.x, "z": f.pos.z, "fx": dir.x, "fz": dir.y})
	flash_cuts[f.id] = {"from": f.cut_from, "to": f.pos, "dir": dir}
	# A cutter that ran off the Arena this tick slices nobody.
	if not f.is_in():
		return
	var struck: Dictionary = _cut_struck.get(f.id, {})
	_cut_struck[f.id] = struck
	var a := Vector2(f.cut_from.x, f.cut_from.z)
	var b := Vector2(f.pos.x, f.pos.z)
	_hit_clones_on_path(f, a, b, f.stat("radius") + Rules.FLASH_CUT_PAD)
	var hits: Array = []  # [distance along the path, fighter]
	for o: Fighter in _combat_targets(f):
		if o == f or struck.has(o.id) or not o.is_in() or o.is_untouchable() or is_ally(f, o):
			continue
		if absf(o.pos.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		var p := Vector2(o.pos.x, o.pos.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) \
				> f.stat("radius") + o.stat("radius") + Rules.FLASH_CUT_PAD:
			continue
		hits.append([(p - a).dot(dir), o])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for h: Array in hits:
		var o: Fighter = h[1]
		# Sideways, off whichever side of the line it stood on (right if dead on it).
		var across := Vector2(-dir.y, dir.x)
		if across.dot(Vector2(o.pos.x - a.x, o.pos.z - a.y)) < 0.0:
			across = -across
		if o.is_parrying():
			f.flash_cut_caught()  # caught: the dash stops so the push-back lands
		var push_dir := dir if o is GongBall else across + dir * Rules.FLASH_CUT_FORWARD
		var res := _strike(f, o, push_dir, Rules.FLASH_CUT_CHARGE,
			f.stat("power") * Rules.FLASH_CUT_POWER, Rules.FLASH_CUT_DRAIN, Rules.FLASH_CUT_LIFT, false, -dir, Rules.PARRY_FLASH_CUT_MULT)
		if res != "":
			struck[o.id] = true  # a dodged fighter can still be sliced later in the dash
		if res == PARRIED:
			return
		if res == STRUCK:
			(events.back() as Dictionary)["cut"] = true
	# The dash ended this tick (run its length or stopped at a solid): it bursts.
	if f.state == Fighter.State.FLASH_CUT_RECOVERY:
		_flash_cut_burst(f, dir, struck)


## The burst at a Flash Cut's end: opponents near the end point that the slice
## missed are struck away from it (Rules.FLASH_CUT_BURST_*). A Parry catches it
## like any strike.
func _flash_cut_burst(f: Fighter, dir: Vector2, struck: Dictionary) -> void:
	var at := Vector2(f.pos.x, f.pos.z)
	events.append({"t": "flash_cut_burst", "id": f.id, "x": f.pos.x, "z": f.pos.z})
	for o: Fighter in _combat_targets(f):
		if o == f or struck.has(o.id) or not o.is_in() or o.is_untouchable() or is_ally(f, o):
			continue
		if absf(o.pos.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		var d := Vector2(o.pos.x, o.pos.z) - at
		if d.length() > Rules.FLASH_CUT_BURST_RADIUS + o.stat("radius"):
			continue
		var away := d.normalized() if d.length() > 0.01 else dir
		struck[o.id] = true
		if _strike(f, o, away, Rules.FLASH_CUT_BURST_CHARGE, f.stat("power"),
				Rules.FLASH_CUT_BURST_DRAIN, Rules.FLASH_CUT_BURST_LIFT, false, -away, Rules.PARRY_FLASH_CUT_MULT) == PARRIED:
			return


## The fighters whose Flash Cut passed within `radius` of `at` this tick (to
## their edge: the cutter's own radius counts), for hazards and loose props
## that react to being dashed through. Server only; call it from
## Hazard.round_step(), after the fighters have stepped.
func flash_cut_through(at: Vector3, radius: float) -> Array[Fighter]:
	var out: Array[Fighter] = []
	var p := Vector2(at.x, at.z)
	for id: int in flash_cuts:
		var c: Dictionary = flash_cuts[id]
		var from: Vector3 = c["from"]
		var to: Vector3 = c["to"]
		var f: Fighter = fighters[id]
		var near := Geometry2D.get_closest_point_to_segment(p, Vector2(from.x, from.z), Vector2(to.x, to.z))
		if p.distance_to(near) <= radius + f.stat("radius"):
			out.append(f)
	return out


## A swing or signature strike reaches o. A parry turns it back on f, away
## from o (back: that direction, if not simply -dir); else o takes the hit.
## `parry` says what a Parry does to it: PARRY_TURNS (the rule), PARRY_BLOCKS
## (it stops the strike, unhurt, but turns nothing back: the Hair Clone's
## decoy poke) or PARRY_NONE (it goes through: the decoy's spin). Only
## PARRY_TURNS is turned back by a Lotus Dance; the others glance off it.
## passes: whether a landed strike can pass the Hot Bao on (a projectile sent
## back by a Parry cannot: a Parry's turn-back never passes it).
## Returns PARRIED, STRUCK or "" (o could not be hit).
func _strike(f: Fighter, o: Fighter, dir: Vector2, c: float, power: float, drain: float, lift: float, sig: bool,
		back := Vector2.ZERO, parry_power_mult := 1.0, parry := PARRY_TURNS, passes := true) -> String:
	if is_ally(f, o):
		return ""  # a teammate's strike passes through: no hit, no parry
	if o is Boss:
		return _strike_boss(f, o as Boss, Boss.strike_damage(c, drain), sig)
	if o.is_dancing():
		return _lotus_counter(f, o) if parry == PARRY_TURNS else ""
	if o.is_parrying() and parry == PARRY_BLOCKS:
		o.parry_succeeded()
		events.append({"t": "parry", "by": o.id, "to": f.id, "x": o.pos.x, "z": o.pos.z, "smash": false, "block": true})
		return PARRIED
	if o.is_parrying() and parry == PARRY_TURNS:
		var push := back if back.length_squared() > 0.0 else -dir
		if f.apply_hit(push, maxf(c, Rules.PARRY_MIN_PUSH_CHARGE), Rules.PARRY_PUSH_POWER * parry_power_mult * twists.knock_mult(),
				1.0, 1.0, true, arena_radius):  # turned back: a Signature's Armor does not hold
			f.parry_stun_left = Rules.PARRY_STUN_TIME
		o.parry_succeeded()
		# A swinger already at zero balance is Smashed by their own swing turned back.
		events.append({"t": "parry", "by": o.id, "to": f.id, "x": o.pos.x, "z": o.pos.z, "smash": f.smashed})
		return PARRIED
	if hazard is GolfFu and not o is GongBall:
		# Golf-Fu: fighters hit each other much harder, so knocking a rival off
		# the course is worth the strokes it costs.
		power *= Rules.GOLF_FU_KNOCK_MULT
		drain *= Rules.GOLF_FU_DRAIN_MULT
	if o is GongBall:
		(o as GongBall).chip_next = f.released_swing >= 0.0 or f.combo_strike > 0  # a Swing's lob is a chip
	if o.apply_hit(dir, c, power * twists.knock_mult(), drain, lift, false, arena_radius):
		if o is GongBall:
			if hazard is GolfFu:
				(hazard as GolfFu).stroke(f.id)
			elif f.released_swing >= 0.0 or f.combo_strike > 0:  # the striker's own hit, not a shot landing
				(o as GongBall).bend(f.walk_vel, dir, f.stat("speed") * Rules.CHARGE_MOVE_MULT)
			events.append({"t": _ball_hit_name(o as GongBall), "by": f.id, "x": o.pos.x, "z": o.pos.z})
			return STRUCK
		events.append({"t": "hit", "by": f.id, "to": o.id, "c": c, "sig": sig, "smash": o.smashed})
		if o.is_armored():
			(events.back() as Dictionary)["armor"] = true  # it took the hit and carried on
		if passes:
			twists.strike_landed(self, f, o)  # the Hot Bao passes on a landed strike
		return STRUCK
	return ""


## A strike or Shockwave by f reached the Boss with `amount` of damage (before
## the Boss's own multiplier: full while Stunned, little otherwise). It is
## never knocked back and never turns a strike back.
func _strike_boss(f: Fighter, b: Boss, amount: float, sig: bool, shock := false) -> String:
	var dealt := b.take_damage(self, f, amount)
	if dealt < 0.0:
		return ""
	events.append({"t": "boss_hit", "by": f.id, "dmg": dealt, "stun": b.is_stunned(), "sig": sig, "shock": shock,
		"x": b.pos.x, "z": b.pos.z, "hp": b.health, "part": b.struck_part()})
	return STRUCK


## The event a strike on a ball makes: the Boss's own for its ball (the Pearl
## Dragon's "dragon_pearl_hit"), else the ball's (a Gong Golf ball's
## "gong_ball_hit", the Marionette Nian's firecrackers' "firecracker_hit").
func _ball_hit_name(o: GongBall) -> String:
	return boss.ball_hit_event() if boss != null and o == boss.ball() else o.hit_event


## Whether a and b are teammates (glossary: Team). Every path by which one
## fighter hits, shoves or drains another checks this first.
func is_ally(a: Fighter, b: Fighter) -> bool:
	return a != b and teams.has(a.id) and teams.has(b.id) and int(teams[a.id]) == int(teams[b.id])


## Whether o is a fair target for f's strike: in the round, touchable, at a
## similar height and not behind something solid.
func _can_reach(f: Fighter, o: Fighter) -> bool:
	return o != f and o.is_in() and not o.is_untouchable() and not is_ally(f, o) \
		and absf(o.pos.y - f.pos.y) <= Rules.SWING_MAX_HEIGHT_DIFF \
		and not hazard.blocks_swing(f.pos, o.pos)


## What a fighter's signature does to the others this tick (glossary: Signature).
func _signature(f: Fighter) -> void:
	var w := Rules.shockwave(f.animal)
	var at := String(w.get("at", ""))
	if f.sig_started:
		_dash_struck[f.id] = {}
		_sig_shoved[f.id] = {}
		events.append({"t": "sig", "id": f.id, "k": f.sig_kind(), "x": f.pos.x, "z": f.pos.z})
		if f.sig_kind() == "clone":
			clones[f.id] = {"pos": f.vanish_at, "facing": f.facing, "up": true}
		if bool(f.signature().get("carry", false)):
			_carried[f.id] = {}
		if bool(f.signature().get("cheese", false)) and f.is_in():
			_drop_cheese(f)
		if at == "start" and f.is_in():
			_sig_fx(f, "start", w)
			_shockwave(f, w, {})
	if f.bound_event == Fighter.BOUND_TAKEOFF and f.state == Fighter.State.SIGNATURE:
		_sig_fx(f, "bound")  # Pouch Punch springs off
	if f.staff_started:
		_staff_ready(f)
	_avalanche(f, w)
	_fishing_line(f)
	if f.state == Fighter.State.SIGNATURE and f.sig_kind() == "dash" and not bool(f.signature().get("carry", false)) \
			and not (f.is_stomping() and not f.sig_impact):
		_dash_contacts(f)
		if at == "roll" and f.state == Fighter.State.SIGNATURE:
			_brush_past(f, w, f.stat("radius") + Rules.SIGNATURE_STRIKE_PAD + float(w["range"]))
	if at == "pass" and f.is_ghost() and f.is_in():
		_brush_past(f, w, f.stat("radius"))
	# A decoy whose fighter is back without reappearing (it walked off the
	# Arena, say) just vanishes.
	if clones.has(f.id) and not f.is_hidden() and not f.staff_poke and not (f.sig_impact and f.is_in()):
		_end_clone(f.id)
	if _lashed.has(f.id):
		_paddle(f)
	if f.sig_pulse > 0 and f.is_in() and f.state == Fighter.State.SIGNATURE:
		_chord_pulse(f, f.sig_pulse)
	# A fighter that left the arena or was struck this very tick strikes nobody.
	if not f.sig_impact or not f.is_in() or f.state == Fighter.State.KNOCKBACK:
		return
	var s := f.signature()
	var c := float(s.get("charge", 0.0))
	var drain := float(s.get("drain", 1.0))
	var lift := float(s.get("lift", 1.0))
	var impact_wave: Dictionary = w if at == "impact" else {}
	var struck: Dictionary = {}
	var cut_reach := 0.0  # the ground the strike itself swept, for hazard.swept()
	var cut_arc := 0.0
	match f.sig_kind():
		"clone":
			_clone_spin(f, impact_wave)
			return
		"bounce":
			_bounce_landing(f, impact_wave)
			return
		"flurry":
			_flurry_strike(f, impact_wave)
			return
		"beam":
			_horn_beam(f)
			return
		"strike":
			_sig_fx(f, "pull" if bool(s.get("pull", false)) else "strike", impact_wave)
			if bool(s.get("pull", false)):
				struck = _pull(f, s, c, drain, lift)
			else:
				struck = _area(f, float(s["range"]), float(s["arc"]), c, drain, lift)
				cut_reach = float(s["range"])
				cut_arc = float(s["arc"])
		"leap":
			if not s.has("land_arc"):
				return
			_sig_fx(f, "land", impact_wave)
			struck = _area(f, float(s["land_range"]), float(s["land_arc"]), c, drain, lift)
			cut_reach = float(s["land_range"])
			cut_arc = float(s["land_arc"])
		"burrow":
			if s.has("chord_time"):
				impact_wave = {}  # her Shockwave is the chord's first pulse, below
			_sig_fx(f, "pop", impact_wave)
			struck = _area(f, float(s["range"]), 360.0, c, drain, lift)
			cut_reach = float(s["range"])
			cut_arc = 360.0
		"dash":
			if s.has("stomp_range"):
				_stomp(f, s, impact_wave)
			return
		"flap":
			if not bool(s.get("glide", false)):
				return
			struck = _umbrella_whack(f, impact_wave)
			cut_reach = Rules.UMBRELLA_WHACK_RANGE
			cut_arc = 360.0
		_:
			return
	if s.has("puddle_at") and f.state != Fighter.State.KNOCKBACK:
		_lay_puddle(f, s)
		_launch_music_note(f, s, struck)
	var cut: Dictionary = {}
	if cut_reach > 0.0:
		cut = hazard.swept(self, f, cut_reach, cut_arc * 0.5, 0.0, Rules.STALK_CUT_SIGNATURE)
	# A strike turned back by a parry sends no shockwave after it.
	if not impact_wave.is_empty() and f.state != Fighter.State.KNOCKBACK:
		_shockwave(f, impact_wave, struck, cut)
	if f.sig_kind() == "burrow" and s.has("chord_time") and f.state != Fighter.State.KNOCKBACK:
		_chord_pulse(f, 0, struck, cut)


## A client effect event for a signature's impact, where and which way. With a
## shockwave w, also its reach (wr) and arc (wa) or lane width (ww), so the
## client draws it where the server applied it.
func _sig_fx(f: Fighter, kind: String, w: Dictionary = {}) -> void:
	var ev := {"t": "sig_fx", "id": f.id, "k": kind, "x": f.pos.x, "z": f.pos.z,
		"fx": f.facing.x, "fz": f.facing.y}
	if not w.is_empty():
		ev["wr"] = float(w["range"])
		ev["wa"] = float(w.get("arc", 0.0))
		ev["ww"] = float(w.get("width", 0.0))
	events.append(ev)


## Strikes every fighter within reach and arc of f's facing, pushing them away.
## Returns the ids it reached ({id: true}), parried or not.
func _area(f: Fighter, reach: float, arc: float, c: float, drain: float, lift: float,
		parry := PARRY_TURNS) -> Dictionary:
	var reached := {}
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if arc < 360.0 and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
			continue
		var dir := d if dist > 0.01 else f.facing
		reached[o.id] = true
		if _strike(f, o, dir, c, f.stat("power"), drain, lift, true, Vector2.ZERO, 1.0, parry) == PARRIED:
			break
	_hit_clones(f, reach, arc)
	return reached


## Frog's Tongue Lash: the nearest fighter in a straight lane is pulled in.
## Returns {its id: true}, or {} if the lane was empty.
func _pull(f: Fighter, s: Dictionary, c: float, drain: float, lift: float) -> Dictionary:
	var effect: Dictionary = events.back()
	var best: Fighter = null
	var best_along := INF
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var along := d.dot(f.facing)
		var side := absf(f.facing.cross(d))
		if along <= 0.0 or along > float(s["range"]) + o.stat("radius"):
			continue
		if side > float(s["width"]) + o.stat("radius"):
			continue
		if along < best_along:
			best_along = along
			best = o
	_hit_clones(f, float(s["range"]), 0.0, float(s["width"]))
	if best == null:
		return {}
	var pull_dir := -f.facing
	if best is GongBall:
		effect["tx"] = best.pos.x
		effect["tz"] = best.pos.z
		pull_dir = Vector2(f.pos.x - best.pos.x, f.pos.z - best.pos.z).normalized()
	# Pulled in; a parry throws the frog back the way it faces from.
	if _strike(f, best, pull_dir, c, float(s["power"]), drain, lift, true, -f.facing) == STRUCK \
			and bool(s.get("smash", false)) and not best is Boss:
		_lashed[f.id] = best.id  # the paddle waits for it (_paddle); a Boss is never pulled in
		if _tongue_ball(best):
			best.vel.y = 0.0  # the tongue drags a ball along the ground, never lobs it over the paddle
	return {best.id: true}


## A dashing fighter strikes each fighter it runs into once per dash.
func _dash_contacts(f: Fighter) -> void:
	var s := f.signature()
	var struck: Dictionary = _dash_struck.get(f.id, {})
	_dash_struck[f.id] = struck
	_hit_clones(f, f.stat("radius") + Rules.SIGNATURE_STRIKE_PAD, 360.0)
	for o: Fighter in _combat_targets(f):
		if struck.has(o.id) or not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		if d.length() > f.stat("radius") + o.stat("radius") + Rules.SIGNATURE_STRIKE_PAD:
			continue
		var dir := f.facing
		if bool(s.get("side", false)):
			# Bowled aside: off to whichever side of the path they stood on.
			var across := Vector2(-f.facing.y, f.facing.x)
			if across.dot(d) < 0.0:
				across = -across
			dir = across + f.facing * float(s["side_forward"])
		var res := _strike(f, o, dir, float(s["charge"]), f.stat("power"), float(s["drain"]), float(s["lift"]), true, -f.facing)
		if res != "":
			struck[o.id] = true  # a dodged contact can still be struck later in the dash
		if res == PARRIED:
			return
		if res == STRUCK and bool(s.get("stop", false)):
			f.end_signature()
			var w := Rules.shockwave(f.animal)
			if String(w.get("at", "")) == "trample":
				_sig_fx(f, "trample", w)
				_shockwave(f, w, {o.id: true})
			return


## f's signature shockwave w (glossary: Shockwave) from where f stands: every
## other grounded fighter within its ring, cone or lane is shoved, weaker the
## further out. skip: ids its strike already reached. It also cuts what it
## sweeps over (hazard.swept), except the hazard parts in cut_skip, which the
## strike itself already cut.
func _shockwave(f: Fighter, w: Dictionary, skip: Dictionary, cut_skip: Dictionary = {}) -> void:
	var reach := float(w["range"])
	var width := float(w.get("width", 0.0))
	var arc := float(w.get("arc", 360.0))
	var pull := bool(w.get("pull", false))
	for o: Fighter in _combat_targets(f):
		if o == f or skip.has(o.id):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var r := o.stat("radius")
		var out := 0.0  # how far out: 0 at the centre, 1 at the edge of reach
		if width > 0.0:
			var along := d.dot(f.facing)
			if along <= 0.0 or along > reach + r or absf(f.facing.cross(d)) > width + r:
				continue
			out = along / (reach + r)
		else:
			var dist := d.length()
			if dist > reach + r:
				continue
			if arc < 360.0 and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
				continue
			out = dist / (reach + r)
		var dir := d if d.length() > 0.01 else f.facing
		if pull:
			dir = -f.facing
		_shove(f, o, dir, lerpf(1.0, Rules.SHOCK_FALLOFF_EDGE, clampf(out, 0.0, 1.0)), w)
	_hit_clones(f, reach, arc, width)
	# After the shoves, so a cluster it chops down still sheltered those behind it.
	hazard.swept(self, f, reach, arc * 0.5, width, Rules.STALK_CUT_SHOCKWAVE, cut_skip)


## A "roll" or "pass" shockwave: fighters within `contact` of f's centre (to
## their edge) are shoved aside off its path, each once per move, at full
## strength. A fighter the dash already struck is left alone.
func _brush_past(f: Fighter, w: Dictionary, contact: float) -> void:
	var shoved: Dictionary = _sig_shoved.get(f.id, {})
	_sig_shoved[f.id] = shoved
	var struck: Dictionary = _dash_struck.get(f.id, {})
	for o: Fighter in _combat_targets(f):
		if o == f or shoved.has(o.id) or struck.has(o.id):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		if d.length() > contact + o.stat("radius"):
			continue
		var across := Vector2(-f.facing.y, f.facing.x)
		if across.dot(d) < 0.0:
			across = -across
		if _shove(f, o, across + f.facing * Rules.SHOCK_ASIDE_FORWARD, 1.0, w):
			shoved[o.id] = true


## One fighter feels f's shockwave w at strength k (1 at the centre). Returns
## whether it felt it. Not a strike: no parry turn-back and never a Smash.
func _shove(f: Fighter, o: Fighter, dir: Vector2, k: float, w: Dictionary) -> bool:
	if is_ally(f, o):
		return false
	if o is Boss:
		if hazard.blocks_swing(f.pos, o.pos):
			return false  # like any target: nothing solid between
		return _strike_boss(f, o as Boss, float(w["drain"]) * k, true, true) == STRUCK
	if not o.is_in() or o.is_untouchable() or o.is_parrying() or o.pos.y > Rules.SHOCK_MAX_HEIGHT:
		return false
	if o.state == Fighter.State.DODGE or (o.state == Fighter.State.KNOCKBACK and not o is GongBall):
		return false
	if o is GongBall and (o as GongBall).pinned:
		return false
	if hazard.blocks_swing(f.pos, o.pos):
		return false
	# Knockback from the balance it had when the shockwave reached it, then the drain.
	var speed := float(w["speed"]) * k * o.wobble(Rules.SHOCK_LOW_BALANCE_BONUS) * twists.knock_mult() / o.stat("weight")
	if o.state == Fighter.State.CHARGING:
		speed *= o.mod("charging_knockback")
	speed = minf(speed, Rules.KNOCKBACK_SPEED_MAX)
	o.drain_balance(float(w["drain"]) * k * (Rules.SIG_ARMOR_DRAIN_MULT if o.is_armored() else 1.0))
	var n := dir.normalized()
	# A rooted Crane, or a Signature with Armor, only loses the balance: launch() will not move it.
	o.launch(Vector3(n.x * speed, speed * float(w["lift"]), n.y * speed))
	if o is GongBall:
		if hazard is GolfFu:
			(hazard as GolfFu).stroke(f.id)
		events.append({"t": _ball_hit_name(o as GongBall), "by": f.id, "x": o.pos.x, "z": o.pos.z})
		return true
	events.append({"t": "shove", "by": f.id, "to": o.id, "x": o.pos.x, "z": o.pos.z, "k": k})
	return true


# --- Dumpling Avalanche (Panda) -------------------------------------------------

## A rolling Panda's riders and pick-ups this tick; once the roll is over, its
## riders are flung (if it bounced) or just let go (if it was struck).
func _avalanche(f: Fighter, w: Dictionary) -> void:
	if not _carried.has(f.id):
		return
	var riders: Dictionary = _carried[f.id]
	if f.state == Fighter.State.SIGNATURE and f.is_in():
		_carry_riders(f, riders)
		_scoop(f, riders)
	if f.state != Fighter.State.SIGNATURE or not f.is_in():
		_carried.erase(f.id)
		if f.sig_impact and f.is_in():
			_fling(f, riders, w)


## Where the ball's riders stick, for each rider at its angle round the ball:
## just off the ball's edge, moving with it. A rider that was struck or
## launched by anything else since (its knockback clock started again), or
## that left the Arena, has come off.
func _carry_riders(f: Fighter, riders: Dictionary) -> void:
	var size := f.stat("radius") * f.roll_size()
	for id: int in riders.keys():
		var o := _combat_target(id)
		var r: Dictionary = riders[id]
		if o == null or not o.is_in() or o.state != Fighter.State.KNOCKBACK or o.state_time < float(r["st"]) - 0.0001:
			riders.erase(id)
			continue
		var dir := f.facing.rotated(float(r["ang"]))
		var at := Vector2(f.pos.x, f.pos.z) + dir * (size + o.stat("radius") + Rules.ROLL_RIDE_GAP)
		o.pos = Vector3(at.x, 0.0, at.y)
		o.vel = Vector3(f.vel.x, 0.0, f.vel.z)
		if o is GongBall:
			(o as GongBall).pinned = true
		r["st"] = o.state_time


## Every opponent the growing ball touches is struck lightly (a Parry turns it
## back and stops the ball) and, if that knocked it back without a Smash,
## sticks to the ball where it was touched.
func _scoop(f: Fighter, riders: Dictionary) -> void:
	var s := f.signature()
	var struck: Dictionary = _dash_struck.get(f.id, {})
	_dash_struck[f.id] = struck
	var contact := f.stat("radius") * f.roll_size() + Rules.SIGNATURE_STRIKE_PAD
	_hit_clones(f, contact, 360.0)
	for o: Fighter in _combat_targets(f):
		if struck.has(o.id) or riders.has(o.id) or not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		if d.length() > contact + o.stat("radius"):
			continue
		var res := _strike(f, o, f.facing, float(s["charge"]), f.stat("power"), float(s["drain"]), float(s["lift"]),
			true, -f.facing)
		if res != "":
			struck[o.id] = true  # a dodged one can still be scooped later in the roll
		if res == PARRIED:
			return
		if res == STRUCK and o.state == Fighter.State.KNOCKBACK and not o.smashed:
			var side := d if d.length() > 0.01 else f.facing
			riders[o.id] = {"ang": f.facing.angle_to(side), "st": o.state_time}
			events.append({"t": "sig_fx", "id": f.id, "k": "scoop", "to": o.id, "x": o.pos.x, "z": o.pos.z,
				"fx": f.facing.x, "fz": f.facing.y})
	_carry_riders(f, riders)


## The ball bounced: each rider is flung on the way the ball was rolling (and
## out from where it rode), a Signature strike; then the bounce's Shockwave.
func _fling(f: Fighter, riders: Dictionary, w: Dictionary) -> void:
	var s := f.signature()
	var bounce_w: Dictionary = w if String(w.get("at", "")) == "fling" else {}
	_sig_fx(f, "fling", bounce_w)
	var flung := {}
	for id: int in riders:
		var o := _combat_target(id)
		if o == null or not o.is_in():
			continue
		var out := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dir := f.facing + (out.normalized() * 0.5 if out.length() > 0.01 else Vector2.ZERO)
		flung[id] = true
		_strike(f, o, dir, float(s["fling_charge"]), f.stat("power"), float(s["fling_drain"]),
			float(s["fling_lift"]), true)
	if not bounce_w.is_empty():
		_shockwave(f, bounce_w, flung)


# --- Catch of the Day (Bear) ---------------------------------------------------

## A casting Bear's line: from `cast_at` it flies out along the facing until
## the slap; the first opponent on it is hooked (a light Signature strike that
## a Parry turns back) and reeled in to land in front of the bear on the slap's
## tick. The slap itself is the signature's ordinary strike at its windup.
func _fishing_line(f: Fighter) -> void:
	var s := f.signature()
	if not s.has("line_range"):
		return
	if f.sig_started:
		_hooked.erase(f.id)
		_cast_reach[f.id] = 0.0
	if f.state != Fighter.State.SIGNATURE or not f.is_in():
		_hooked.erase(f.id)
		_cast_reach.erase(f.id)
		return
	if _hooked.has(f.id):
		_reel(f, s)
		return
	var st := f.state_time
	var cast_at := float(s["cast_at"])
	var full := float(s["line_range"])
	if st < cast_at or st >= float(s["windup"]) or float(_cast_reach.get(f.id, 0.0)) >= full:
		return  # not cast yet, slapping, or fully out with nothing on it (reeled back empty)
	var reach := minf(full, (st - cast_at) * float(s["line_speed"]))
	_cast_reach[f.id] = reach
	var width := float(s["line_width"])
	_hit_clones(f, reach, 0.0, width)
	var best: Fighter = null
	var best_along := INF
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var along := d.dot(f.facing)
		if along <= 0.0 or along > reach + o.stat("radius") or absf(f.facing.cross(d)) > width + o.stat("radius"):
			continue
		if along < best_along:
			best_along = along
			best = o
	if best == null:
		return
	var res := _strike(f, best, -f.facing, float(s["hook_charge"]), f.stat("power"), float(s["hook_drain"]),
		float(s["hook_lift"]), true, -f.facing)
	if res == "":
		return  # dodged: the line flies on
	events.append({"t": "sig_fx", "id": f.id, "k": "hook", "to": best.id, "x": best.pos.x, "z": best.pos.z,
		"fx": f.facing.x, "fz": f.facing.y})
	_cast_reach[f.id] = full  # the line is spent, whatever happens next
	if res == STRUCK and best.state == Fighter.State.KNOCKBACK and not best.smashed:
		_hooked[f.id] = {"id": best.id, "from": best.pos, "t": st, "st": best.state_time}
		_reel(f, s)


## Reels the hooked fighter in along a low arc, to stand `reel_gap` in front of
## the bear on the slap's tick. Struck or launched by anything else on the way
## (its knockback clock started again), it comes off the hook.
func _reel(f: Fighter, s: Dictionary) -> void:
	var h: Dictionary = _hooked[f.id]
	var o := _combat_target(int(h["id"]))
	if o == null or not o.is_in() or o.state != Fighter.State.KNOCKBACK or o.state_time < float(h["st"]) - 0.0001:
		_hooked.erase(f.id)
		return
	var t0 := float(h["t"])
	var span := maxf(Rules.DT, float(s["windup"]) - t0)
	var k := clampf((f.state_time - t0) / span, 0.0, 1.0)
	var from: Vector3 = h["from"]
	var gap := f.stat("radius") + o.stat("radius") + float(s["reel_gap"])
	var to := Vector3(f.pos.x + f.facing.x * gap, 0.0, f.pos.z + f.facing.y * gap)
	var at := from.lerp(to, k)
	at.y = Rules.REEL_ARC * sin(PI * k)
	o.pos = at
	o.vel = Vector3((to.x - from.x) / span, Rules.REEL_ARC * PI / span * cos(PI * k), (to.z - from.z) / span)
	if o is GongBall and k < 1.0:
		(o as GongBall).pinned = true
	o.facing = -f.facing
	h["st"] = o.state_time
	if k >= 1.0:
		o.pos.y = 0.0
		_hooked.erase(f.id)  # landed in front of the bear, on the slap's tick


# --- Iron Wall Charge (Rhino) --------------------------------------------------

## The stomp that ends the charge: every opponent within `stomp_range` all
## round that the charge did not already plow is struck away from the rhino (a
## Parry turns it back), then the tremor's Shockwave rolls out past them.
func _stomp(f: Fighter, s: Dictionary, w: Dictionary) -> void:
	_sig_fx(f, "stomp", w)
	var plowed: Dictionary = _dash_struck.get(f.id, {})
	var reach := float(s["stomp_range"])
	var reached := {}
	for o: Fighter in _combat_targets(f):
		if plowed.has(o.id) or not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		if d.length() > reach + o.stat("radius"):
			continue
		reached[o.id] = true
		if _strike(f, o, d if d.length() > 0.01 else f.facing, float(s["stomp_charge"]), f.stat("power"),
				float(s["stomp_drain"]), float(s["stomp_lift"]), true) == PARRIED:
			break
	_hit_clones(f, reach, 360.0)
	var cut := hazard.swept(self, f, reach, 180.0, 0.0, Rules.STALK_CUT_SIGNATURE)
	if not w.is_empty() and f.state != Fighter.State.KNOCKBACK:
		reached.merge(plowed)
		_shockwave(f, w, reached, cut)


# --- Monsoon Trumpet (Elephant) ------------------------------------------------

## The blast's rain lands `puddle_at` ahead as a slippery puddle (Hazard.puddles),
## drying up after `puddle_time`; the oldest dries at once past PUDDLE_MAX.
func _lay_puddle(f: Fighter, s: Dictionary) -> void:
	var distances: Array = s.get("puddle_trail", [float(s["puddle_at"])])
	for distance in distances:
		var at := Vector2(f.pos.x, f.pos.z) + f.facing * float(distance)
		var p := PackedFloat32Array([at.x, at.y, float(s["puddle_radius"]), fight_time + float(s["puddle_time"])])
		hazard.puddles.append(Array(p))
	while hazard.puddles.size() > Rules.PUDDLE_MAX:
		hazard.puddles.pop_front()


## A straight projectile retains its launch direction even if the player turns.
func _launch_music_note(f: Fighter, s: Dictionary, struck: Dictionary) -> void:
	var origin := Vector2(f.pos.x, f.pos.z)
	music_notes.append({"owner": f.id, "pos": origin, "dir": f.facing,
		"left": float(s["note_range"]), "struck": struck.duplicate()})
	events.append({"t": "note_start", "id": f.id, "x": origin.x, "z": origin.y,
		"fx": f.facing.x, "fz": f.facing.y})


func _music_notes_step() -> void:
	for i in range(music_notes.size() - 1, -1, -1):
		var note: Dictionary = music_notes[i]
		var owner: Fighter = fighters.get(int(note["owner"]))
		var from: Vector2 = note["pos"]
		var direction: Vector2 = note["dir"]
		var distance := minf(float(Rules.signature("elephant")["note_speed"]) * Rules.DT, float(note["left"]))
		var to := from + direction * distance
		var finished := owner == null or hazard.blocks_swing(Vector3(from.x, 0, from.y), Vector3(to.x, 0, to.y))
		var nearest: Fighter = null
		var best := INF
		if not finished:
			for target: Fighter in _combat_targets(owner):
				if target == owner or not target.is_in() or target.is_untouchable() or is_ally(owner, target) or (note["struck"] as Dictionary).has(target.id):
					continue
				if absf(target.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
					continue
				var at := Vector2(target.pos.x, target.pos.z)
				var closest := Geometry2D.get_closest_point_to_segment(at, from, to)
				if at.distance_to(closest) <= target.stat("radius") + float(Rules.signature("elephant")["note_radius"]):
					var along := from.distance_to(closest)
					if along < best:
						best = along
						nearest = target
		if nearest != null:
			_strike(owner, nearest, direction, float(Rules.signature("elephant")["note_charge"]), owner.stat("power"), 1.0, 0.8, true)
			finished = true
		note["pos"] = to
		note["left"] = float(note["left"]) - distance
		if finished or float(note["left"]) <= 0.0:
			events.append({"t": "note_stop", "id": int(note["owner"])})
			music_notes.remove_at(i)


func _dry_puddles() -> void:
	if not hazard.puddles.is_empty():
		hazard.puddles = hazard.puddles.filter(func(p: Array) -> bool: return float(p[3]) > fight_time)


# --- The Light Signatures: Power Chord, Cheesy Scurry, Ping-Pong Smash, Umbrella Glide

## Jade Rabbit's Power Chord: pulse n of her chord rings out from where she
## stands playing (her pop-up spot). Pulse 0 goes off as she pops up (skip: the
## fighters her pop-up strike reached, cut_skip: what it cut), the later ones
## Rules.signature("rabbit").pulse_gap apart. Each is her Shockwave, reaching
## Rules.POWER_CHORD_RANGE_STEP further and shoving POWER_CHORD_SPEED_STEP
## harder than the one before and fading only to POWER_CHORD_FALLOFF_EDGE at
## its edge, so the same fighters are pushed further and further out.
func _chord_pulse(f: Fighter, n: int, skip: Dictionary = {}, cut_skip: Dictionary = {}) -> void:
	var w := Rules.shockwave(f.animal).duplicate()
	if w.is_empty():
		return
	var reach := float(w["range"]) + Rules.POWER_CHORD_RANGE_STEP * n
	w["range"] = reach
	w["speed"] = float(w["speed"]) + Rules.POWER_CHORD_SPEED_STEP * n
	_sig_fx(f, "pulse", w)
	(events.back() as Dictionary)["n"] = n
	for o: Fighter in _combat_targets(f):
		if o == f or skip.has(o.id):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var r := o.stat("radius")
		if d.length() > reach + r:
			continue
		var out := clampf(d.length() / (reach + r), 0.0, 1.0)
		_shove(f, o, d if d.length() > 0.01 else f.facing, lerpf(1.0, Rules.POWER_CHORD_FALLOFF_EDGE, out), w)
	_hit_clones(f, reach, 360.0)
	hazard.swept(self, f, reach, 180.0, 0.0, Rules.STALK_CUT_SHOCKWAVE, cut_skip)


## Xiao Shu's Cheesy Scurry: a puddle of cheese where f starts scurrying. A
## mouse already at Rules.CHEESE_MAX puddles loses its oldest.
func _drop_cheese(f: Fighter) -> void:
	var mine: Array[int] = []  # indexes of f's puddles, oldest first
	for i in cheese.size():
		if int(cheese[i]["owner"]) == f.id:
			mine.append(i)
	if mine.size() >= Rules.CHEESE_MAX:
		cheese.remove_at(mine[0])
	var at := Vector3(f.pos.x, 0.0, f.pos.z)
	cheese.append({"owner": f.id, "pos": at, "left": Rules.CHEESE_TIME})
	events.append({"t": "cheese", "id": f.id, "x": at.x, "z": at.z})


## The puddles dry up, and every opponent of a puddle's mouse standing in it
## (feet on the ground, not dodging or untouchable) is slowed for
## Rules.CHEESE_SLOW_TIME from now: Fighter.slow_time, which its own step()
## applies. Teammates (ADR 0006) and the mouse itself walk through unharmed.
func _cheese_step() -> void:
	for i in range(cheese.size() - 1, -1, -1):
		var c: Dictionary = cheese[i]
		c["left"] = float(c["left"]) - Rules.DT
		if float(c["left"]) <= 0.0:
			cheese.remove_at(i)
	for c: Dictionary in cheese:
		var owner: Fighter = fighters.get(int(c["owner"]))
		var at: Vector3 = c["pos"]
		for id in fighters:
			var o: Fighter = fighters[id]
			if o == owner or (owner != null and is_ally(owner, o)):
				continue
			if not o.is_in() or o.is_untouchable() or o.state == Fighter.State.DODGE or o.pos.y > Rules.SHOCK_MAX_HEIGHT:
				continue
			if Vector2(o.pos.x - at.x, o.pos.z - at.z).length() > Rules.CHEESE_RADIUS + o.stat("radius") * 0.5:
				continue
			if o.slow_time <= 0.0:
				events.append({"t": "cheese_stuck", "id": o.id, "by": int(c["owner"]), "x": o.pos.x, "z": o.pos.z})
			o.slow_time = Rules.CHEESE_SLOW_TIME


## The puddles for the snapshot ("ch"): [[owner id, x, z, seconds left], ...].
func cheese_to_array() -> Array:
	var out: Array = []
	for c: Dictionary in cheese:
		var at: Vector3 = c["pos"]
		out.append([int(c["owner"]), at.x, at.z, float(c["left"])])
	return out


## Lily-Za's Ping-Pong Smash: the fighter his tongue caught (_lashed) is
## smacked by the paddle back out along the lane, the way it came, as soon as
## it is close enough (Rules.PADDLE_*); a Parry turns the smack back on the
## frog. Until then the tongue reels it in (_tongue_reel). If the frog is struck or
## the move ends first, the paddle misses.
func _paddle(f: Fighter) -> void:
	var o := _combat_target(int(_lashed[f.id]))
	if f.state != Fighter.State.SIGNATURE or not f.is_in() or o == null or not o.is_in():
		_lashed.erase(f.id)
		return
	var edge := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z).length() - f.stat("radius") - o.stat("radius")
	var late := f.state_time >= Rules.PADDLE_LAST - 0.0001
	var reach := Rules.PADDLE_LATE_REACH if late else Rules.PADDLE_REACH
	if edge <= reach and _can_reach(f, o):
		_lashed.erase(f.id)
		_sig_fx(f, "smack")
		var ev: Dictionary = events.back()
		ev["tx"] = o.pos.x
		ev["tz"] = o.pos.z
		_strike(f, o, f.facing, Rules.PADDLE_CHARGE, f.stat("power") * Rules.PADDLE_POWER,
			Rules.PADDLE_DRAIN, Rules.PADDLE_LIFT, true, -f.facing)
	elif late:
		_lashed.erase(f.id)
		_sig_fx(f, "whiff")
	else:
		_tongue_reel(f, o, edge)


## The frog's tongue reels in o, edge metres from it: while o is still flying
## from the pull (knockback, not a Smash), it keeps coming at the frog at least
## fast enough to be within Rules.PADDLE_REEL_TO by Rules.PADDLE_REEL_BY into
## the move, in the late smack's reach. A flight already fast enough is left
## alone, and so is one that is no longer the tongue's: struck again since the
## pull or in its Recovery. A fighter's since_hit, or a ball's state_time (its
## Hazard counts it from each shot or touch), younger than the pull means a
## later hit. Of the balls, only Gongball's and Golf-Fu's are reeled (_tongue_ball).
func _tongue_reel(f: Fighter, o: Fighter, edge: float) -> void:
	if o.state != Fighter.State.KNOCKBACK or o.smash_out or edge <= Rules.PADDLE_REEL_TO \
			or o.recovery_time >= 0.0 or (o is GongBall and not _tongue_ball(o)):
		return
	var since_pull := f.state_time - float(f.signature().get("windup", 0.0))
	var since_shot := o.state_time if o is GongBall else o.since_hit
	if since_shot < since_pull - 1.5 * Rules.DT:
		return  # someone else's hit since: that flight is theirs
	var to := Vector2(f.pos.x - o.pos.x, f.pos.z - o.pos.z)
	if to.length() < 0.01:
		return
	to = to.normalized()
	var left := maxf(Rules.PADDLE_REEL_BY - f.state_time, Rules.DT)
	var need := clampf((edge - Rules.PADDLE_REEL_TO) / left, Rules.PADDLE_REEL_MIN_SPEED, Rules.PADDLE_REEL_MAX_SPEED)
	if Vector2(o.vel.x, o.vel.z).dot(to) >= need:
		return
	o.vel.x = to.x * need
	o.vel.z = to.y * need



## A ball Lily-Za's tongue drags along the ground and reels in: Gongball's or
## Golf-Fu's (not the Pearl or a Firecracker, which fly as they always did).
func _tongue_ball(o: Fighter) -> bool:
	return o is GongBall and not o is Firecracker and (hazard is GongGolf or hazard is GolfFu)


## Auntie Yaya lands from her Umbrella Glide: a scolding whack all round her
## landing spot, a Signature strike (each fighter there knocked away from her;
## a Parry turns it back). Returns the ids it reached.
func _umbrella_whack(f: Fighter, w: Dictionary) -> Dictionary:
	_sig_fx(f, "whack", w)
	return _area(f, Rules.UMBRELLA_WHACK_RANGE, 360.0, Rules.UMBRELLA_WHACK_CHARGE,
		Rules.UMBRELLA_WHACK_DRAIN, Rules.UMBRELLA_WHACK_LIFT)


# --- Bounce Bounce Pounce (Tiger) ---------------------------------------------

## A hop of f's Bounce Bounce Pounce landed (f.bounce_landed): every fighter
## within that hop's range all round is struck away from it, with that hop's
## charge, drain and lift (a Parry turns it back, which ends the chain). Only
## the last landing, the big one, brings the Shockwave w.
func _bounce_landing(f: Fighter, w: Dictionary) -> void:
	var hops: Array = f.signature().get("hops", [])
	var i := f.bounce_landed
	if i < 0 or i >= hops.size():
		return
	var h: Dictionary = hops[i]
	var last := i == hops.size() - 1
	var wave: Dictionary = w if last else {}
	_sig_fx(f, "pounce" if last else "bounce", wave)
	(events.back() as Dictionary)["n"] = i
	var reach := float(h["range"])
	var struck := _area(f, reach, 360.0, float(h["charge"]), float(h["drain"]), float(h["lift"]))
	var cut := hazard.swept(self, f, reach, 180.0, 0.0, Rules.STALK_CUT_SIGNATURE if last else Rules.STALK_CUT_SWING)
	if not wave.is_empty() and f.state != Fighter.State.KNOCKBACK:
		_shockwave(f, wave, struck, cut)


# --- Lotus Dance (Crane) ------------------------------------------------------

## f's strike reached o in its Lotus Dance (glossary): turned back like a
## Parry, but for the whole dance and without ending it. f is spun round and
## flung away from o, `swirl` degrees round in the turn of the dance, with the
## dance's own charge, power, drain and lift (a Smash at zero balance, like a
## parry's push-back); o loses nothing. Returns PARRIED.
func _lotus_counter(f: Fighter, o: Fighter) -> String:
	var s := o.signature()
	var away := Vector2(f.pos.x - o.pos.x, f.pos.z - o.pos.z)
	if away.length() < 0.01:
		away = -f.facing
	away = away.normalized().rotated(deg_to_rad(float(s.get("swirl", 0.0))))
	if f.is_flash_cutting():
		f.flash_cut_caught()  # caught mid-dash, so the fling can land
	f.apply_hit(away, float(s.get("charge", 0.5)), float(s.get("power", 1.0)) * twists.knock_mult(),
		float(s.get("drain", 1.0)), float(s.get("lift", 1.0)), true, arena_radius)
	events.append({"t": "lotus", "by": o.id, "to": f.id, "x": f.pos.x, "z": f.pos.z,
		"lx": o.pos.x, "lz": o.pos.z, "smash": f.smashed})
	return PARRIED


# --- Pouch Punch (Kangaroo) ---------------------------------------------------

## A blow of f's Pouch Punch lands (f.flurry_blow): every fighter within its
## range and arc of f's facing is struck away from f, with the blow's charge,
## fixed power, drain and lift. The jabs barely move anyone, so the next one
## still reaches; the last blow is the double kick, which launches and brings
## the Shockwave w. A Parry turns a blow back, which ends the flurry.
func _flurry_strike(f: Fighter, w: Dictionary) -> void:
	if f.bound_event == Fighter.BOUND_LANDED and f.state == Fighter.State.SIGNATURE:
		_sig_fx(f, "bound_land")  # the bound's thud: no strike of its own
	var blows: Array = f.signature().get("blows", [])
	var i := f.flurry_blow
	if i < 0 or i >= blows.size():
		return
	var b: Dictionary = blows[i]
	var kick := i == blows.size() - 1
	var wave: Dictionary = w if kick else {}
	_sig_fx(f, "kick" if kick else "punch", wave)
	(events.back() as Dictionary)["n"] = i
	var reach := float(b["range"])
	var arc := float(b["arc"])
	var struck := {}
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
			continue
		struck[o.id] = true
		if _strike(f, o, d if dist > 0.01 else f.facing, float(b["charge"]), float(b["power"]) * f.stat("power"),
				float(b["drain"]), float(b["lift"]), true) == PARRIED:
			break
	_hit_clones(f, reach, arc)
	var cut := hazard.swept(self, f, reach, arc * 0.5, 0.0, Rules.STALK_CUT_SIGNATURE if kick else Rules.STALK_CUT_SWING)
	if not wave.is_empty() and f.state != Fighter.State.KNOCKBACK:
		_shockwave(f, wave, struck, cut)


# --- Horn Beam (Princess Sparkle) ----------------------------------------------

## A pulse of f's Horn Beam (f.sig_impact while f.is_beaming()): every opponent
## in its lane, `range` m along f's facing and `width` m either side (to its
## edge; something solid shields it), nearest first, takes a light Signature
## strike straight along the beam, so the beam pushes them steadily away from
## her. Like any Signature strike: a Parry turns it back on her and ends the
## beam (the fighters behind the parrier are spared; decoys in the lane still
## pop, as with every area strike), a Dodge or an untouchable start-up lets it
## pass, Armor takes only the drain, a teammate is never touched, and a fighter
## at zero Balance is Smashed. Its first pulse cuts what the beam sweeps and is
## the only one that shoots a ball (a Golf-Fu stroke counts once).
func _horn_beam(f: Fighter) -> void:
	if not f.is_beaming():
		return
	var s := f.signature()
	var reach := float(s["range"])
	var width := float(s["width"])
	var first := f.beam_pulse() == 0
	_sig_fx(f, "beam")
	(events.back() as Dictionary)["n"] = f.beam_pulse()
	var hits: Array = []  # [distance along the beam, fighter], nearest first
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o) or (o is GongBall and not first):
			continue  # a ball is shot once a beam (one stroke in Golf-Fu), not every pulse
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var along := d.dot(f.facing)
		if along <= 0.0 or along > reach + o.stat("radius") or absf(f.facing.cross(d)) > width + o.stat("radius"):
			continue
		hits.append([along, o])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for e: Array in hits:
		var o: Fighter = e[1]
		var res := _strike(f, o, f.facing, float(s["charge"]), float(s["power"]) * f.stat("power"),
			float(s["drain"]), float(s["lift"]), true)
		if res == STRUCK and not events.is_empty() and String((events.back() as Dictionary).get("t", "")) == "hit":
			(events.back() as Dictionary)["beam"] = true
			(events.back() as Dictionary)["pulse"] = f.beam_pulse()
		elif res == PARRIED:
			break
	_hit_clones(f, reach, 0.0, width)
	if first:
		hazard.swept(self, f, reach, 0.0, width, Rules.STALK_CUT_SIGNATURE)


# --- Hair Clone (glossary: Hair Clone, ADR 0008) ------------------------------

## f reappears from its Hair Clone: a puff where it stands and, if its decoy is
## still up, the decoy's spin: a Signature strike all round from the decoy's
## spot (each fighter there struck once, knocked away from the decoy; a Parry
## cannot turn it back, as f is not there to take it), then its Shockwave,
## then the decoy is gone. Reappeared by Swing, this is instead the tick of
## the staff strike (its wind-up over): f's staff, then the decoy's poke the
## same way from its spot (a fighter in both lanes struck once).
func _clone_spin(f: Fighter, w: Dictionary) -> void:
	var c: Dictionary = clones.get(f.id, {})
	clones.erase(f.id)
	var up := not c.is_empty() and bool(c["up"])
	if f.staff_strike:
		var struck := _staff_strike(f, {}, PARRY_TURNS)
		if up:
			var home := f.pos
			var face := f.facing
			f.pos = c["pos"]
			f.facing = _decoy_aim(f, c)
			_staff_strike(f, struck, PARRY_BLOCKS)
			f.pos = Vector3(home.x, f.pos.y, home.z)
			f.facing = face
		return
	_sig_fx(f, "reappear")
	if up:
		_decoy_spin(f, c, w)


## f reappeared by Swing and winds up its staff strike: the reappearing puff,
## and the wind-up's glint on f and on its decoy (the Telegraph to Parry).
func _staff_ready(f: Fighter) -> void:
	_sig_fx(f, "reappear")
	_sig_fx(f, "staff_ready")
	var c: Dictionary = clones.get(f.id, {})
	if not c.is_empty() and bool(c["up"]):
		var at: Vector3 = c["pos"]
		var aim := _decoy_aim(f, c)
		events.append({"t": "sig_fx", "id": f.id, "k": "staff_ready", "x": at.x, "z": at.z,
			"fx": aim.x, "fz": aim.y, "decoy": true})


## Which way f's decoy c pokes: from its spot at f.staff_target (where the
## mouse pointed), or f's own way if that spot is right on the decoy.
func _decoy_aim(f: Fighter, c: Dictionary) -> Vector2:
	var at: Vector3 = c["pos"]
	var to := Vector2(f.staff_target.x - at.x, f.staff_target.z - at.z)
	return to.normalized() if to.length_squared() > 0.01 else f.facing


## The decoy c of f's Hair Clone spins: see _clone_spin.
func _decoy_spin(f: Fighter, c: Dictionary, w: Dictionary) -> void:
	var s := f.signature()
	# Strike as if f stood on the decoy's spot, facing the way the decoy faces:
	# every reach, height and cover check then runs from there. Only f's
	# position is borrowed, and only within this call (server only).
	var home := f.pos
	var face := f.facing
	f.pos = c["pos"]
	f.facing = c["facing"]
	_sig_fx(f, "spin", w)
	var reach := float(s["range"])
	var struck := _area(f, reach, 360.0, float(s["charge"]), float(s["drain"]), float(s["lift"]), PARRY_NONE)
	var cut := hazard.swept(self, f, reach, 180.0, 0.0, Rules.STALK_CUT_SIGNATURE)
	if not w.is_empty():
		_shockwave(f, w, struck, cut)
	f.pos = Vector3(home.x, f.pos.y, home.z)
	f.facing = face


## A Hair Clone staff strike from where f stands (or, borrowed, its decoy's
## spot): the staff shoots out to full length along f's facing. Every opponent
## in the lane, `staff_range` m long and `staff_width` m either side (to its
## edge; something solid shields it), nearest first, takes a Signature strike
## straight along the staff, unless it is in `skip`. A Parry does what `parry`
## says (see _strike) and stops the staff there; the decoys in the lane pop
## and it cuts what it sweeps. Returns `skip` plus the ids it reached.
func _staff_strike(f: Fighter, skip: Dictionary, parry: int) -> Dictionary:
	var s := f.signature()
	var reach := float(s["staff_range"])
	var width := float(s["staff_width"])
	_sig_fx(f, "staff")
	(events.back() as Dictionary)["r"] = reach
	if parry != PARRY_TURNS:
		(events.back() as Dictionary)["decoy"] = true
	var reached := skip.duplicate()
	var hits: Array = []  # [distance along the staff, fighter], nearest first
	for o: Fighter in _combat_targets(f):
		if not _can_reach(f, o) or skip.has(o.id):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var along := d.dot(f.facing)
		if along <= 0.0 or along > reach + o.stat("radius") or absf(f.facing.cross(d)) > width + o.stat("radius"):
			continue
		hits.append([along, o])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for e: Array in hits:
		var o: Fighter = e[1]
		reached[o.id] = true
		if _strike(f, o, f.facing, float(s["staff_charge"]), f.stat("power"),
				float(s["staff_drain"]), float(s["staff_lift"]), true, Vector2.ZERO, 1.0, parry) == PARRIED:
			break
	_hit_clones(f, reach, 0.0, width)
	hazard.swept(self, f, reach, 0.0, width, Rules.STALK_CUT_SIGNATURE)
	return reached


## The decoy of fighter `id` vanishes without spinning.
func _end_clone(id: int) -> void:
	var c: Dictionary = clones.get(id, {})
	clones.erase(id)
	if not c.is_empty() and bool(c["up"]):
		var at: Vector3 = c["pos"]
		events.append({"t": "clone_pop", "id": id, "by": -1, "x": at.x, "z": at.z})


## A strike, shove or sweep of f's reaches every opponent's decoy within reach
## (to the decoy's edge) and arc of f's facing, or within a lane `width` either
## side of it: each one it reaches pops in a puff of smoke, and its owner
## comes to no harm.
func _hit_clones(f: Fighter, reach: float, arc: float, width := 0.0) -> void:
	for id: int in _clones_open_to(f):
		var c: Dictionary = clones[id]
		var at: Vector3 = c["pos"]
		var d := Vector2(at.x - f.pos.x, at.z - f.pos.z)
		var r := (fighters[id] as Fighter).stat("radius")
		if width > 0.0:
			var along := d.dot(f.facing)
			if along <= 0.0 or along > reach + r or absf(f.facing.cross(d)) > width + r:
				continue
		else:
			var dist := d.length()
			if dist > reach + r:
				continue
			if arc < 360.0 and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
				continue
		_pop_clone(id, f.id)


## f's Flash Cut dashed from a to b: every opponent's decoy whose edge is
## within `pad` of the path pops.
func _hit_clones_on_path(f: Fighter, a: Vector2, b: Vector2, pad: float) -> void:
	for id: int in _clones_open_to(f):
		var at: Vector3 = clones[id]["pos"]
		var p := Vector2(at.x, at.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= pad + (fighters[id] as Fighter).stat("radius"):
			_pop_clone(id, f.id)


## The owners of the decoys still up that f can strike: not its own, not a
## teammate's, at a similar height and not behind something solid.
func _clones_open_to(f: Fighter) -> Array[int]:
	var out: Array[int] = []
	for id: int in clones:
		var c: Dictionary = clones[id]
		if id == f.id or not bool(c["up"]) or not fighters.has(id) or is_ally(f, fighters[id]):
			continue
		var at: Vector3 = c["pos"]
		if absf(at.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF or hazard.blocks_swing(f.pos, at):
			continue
		out.append(id)
	return out


func _pop_clone(id: int, by: int) -> void:
	var c: Dictionary = clones[id]
	c["up"] = false
	var at: Vector3 = c["pos"]
	events.append({"t": "clone_pop", "id": id, "by": by, "x": at.x, "z": at.z})


## The decoys still up, for the snapshot ("cl"): [[owner id, x, z, facing x,
## facing z], ...].
func clones_to_array() -> Array:
	var out: Array = []
	for id: int in clones:
		var c: Dictionary = clones[id]
		if bool(c["up"]):
			var at: Vector3 = c["pos"]
			var face: Vector2 = c["facing"]
			out.append([id, at.x, at.z, face.x, face.y])
	return out


## Every fighter's snapshot array as fighter `viewer` may see it (ADR 0008): a
## fighter vanished in a Hair Clone is shown to its opponents standing on its
## decoy's spot, still and facing the decoy's way, so their clients never learn
## where it really is. The viewer itself and its teammates get the truth.
func fighters_seen_by(viewer: int) -> Array:
	var me: Fighter = fighters.get(viewer)
	var out: Array = []
	for id in fighters:
		var f: Fighter = fighters[id]
		var a := f.to_array()
		if f.is_hidden() and id != viewer and (me == null or not is_ally(me, f)):
			var c: Dictionary = clones.get(id, {})
			var at: Vector3 = c.get("pos", f.vanish_at)
			var face: Vector2 = c.get("facing", f.facing)
			a[1] = at.x
			a[2] = at.y
			a[3] = at.z
			a[4] = 0.0
			a[5] = 0.0
			a[6] = 0.0
			a[7] = face.x
			a[8] = face.y
		out.append(a)
	return out


## Sumo shoving: overlapping fighters push each other apart, the heavier one
## moving less.
func _shove_apart() -> void:
	var ids: Array = fighters.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Fighter = fighters[ids[i]]
			var b: Fighter = fighters[ids[j]]
			if not a.is_in() or not b.is_in() or a.pos.y > 0.5 or b.pos.y > 0.5:
				continue
			if a.state == Fighter.State.LEDGE or b.state == Fighter.State.LEDGE:
				continue  # Hanging fighters stay attached; strikes can still hit them.
			if a.is_ghost() or b.is_ghost() or a.is_untouchable() or b.is_untouchable():
				continue
			var d := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z)
			var min_dist := a.stat("radius") + b.stat("radius")
			var dist := d.length()
			if dist >= min_dist:
				continue
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			var overlap := min_dist - dist
			var wa := a.shove_weight()
			var wb := b.shove_weight()
			var push_a := overlap * wb / (wa + wb)
			var push_b := overlap * wa / (wa + wb)
			# A rooted Crane does not budge: the other fighter takes the whole push.
			if a.is_rooted() != b.is_rooted():
				push_a = 0.0 if a.is_rooted() else overlap
				push_b = 0.0 if b.is_rooted() else overlap
			a.pos.x -= n.x * push_a
			a.pos.z -= n.y * push_a
			b.pos.x += n.x * push_b
			b.pos.z += n.y * push_b


## Return fighters with Stocks left, and all fighters in Training.
func _respawn_due() -> void:
	var due: Array[int] = []
	var course := hazard as GolfFu
	var pitch := hazard is GongGolf and course == null
	var delay := Rules.PRACTICE_RESPAWN_TIME if practice else Rules.STOCK_RESPAWN_TIME
	if course != null:
		delay = Rules.GOLF_FU_RESPAWN_TIME
	elif pitch:
		delay = Rules.GONG_RESPAWN_TIME
	for id: int in ringout_times:
		if (practice or pitch or int(stocks.get(id, 0)) > 0 or (course != null and course.ball_for(id) != null)) and not gone.has(id) \
				and fight_time - float(ringout_times[id]) >= delay - 0.0001:
			due.append(id)
	for id in due:
		var f: Fighter = fighters[id]
		var spot := Vector3.INF
		if course != null:
			spot = course.return_spot(id, f.stat("radius"))  # where it went off
		elif pitch:
			spot = GongGolf.respawn_spot(int(teams.get(id, 0)))
		respawn(id, spot)


## Puts fighter id back in the Round as it started it: a fresh Fighter of the
## same animal on its spawn spot, facing the middle, at full Balance, with
## every hold another fighter's move had on it let go. announce: send the
## "respawn" event (not for Gongball's kickoff line-up).
func respawn(id: int, spawn_override := Vector3.INF, announce := true) -> void:
	var old: Fighter = fighters.get(id)
	if old == null:
		return
	var f := Fighter.new()
	f.id = id
	f.set_animal(old.animal)
	var i := fighters.keys().find(id)
	f.pos = _spawn_position(i, fighters.size(), id) if spawn_override == Vector3.INF else spawn_override
	f.facing = Vector2(-f.pos.x, -f.pos.z).normalized()
	if not practice and (stocks.has(id) or hazard is GolfFu or hazard is GongGolf):
		f.respawn_protection = Rules.STOCK_RESPAWN_PROTECTION
	fighters[id] = f  # same key, same place in the order
	ringout_times.erase(id)
	for d: Dictionary in [_dash_struck, _sig_shoved, _cut_struck]:
		d.erase(id)
		for k: int in d:
			(d[k] as Dictionary).erase(id)
	_carried.erase(id)
	for k: int in _carried:
		(_carried[k] as Dictionary).erase(id)
	_hooked.erase(id)
	for k: int in _hooked.keys():
		if int((_hooked[k] as Dictionary)["id"]) == id:
			_hooked.erase(k)
	_cast_reach.erase(id)
	_lashed.erase(id)
	for k: int in _lashed.keys():
		if int(_lashed[k]) == id:
			_lashed.erase(k)
	clones.erase(id)
	if announce:
		events.append({"t": "respawn", "id": id, "x": f.pos.x, "z": f.pos.z})


func _record_ringouts() -> void:
	for id in fighters:
		var f: Fighter = fighters[id]
		if f.just_fell and not ringout_times.has(id):
			ringout_times[id] = fight_time
			var ev := {"t": "ringout", "id": id}
			if stocks.has(id):
				stocks[id] = maxi(0, int(stocks[id]) - 1)
				# Boss Rush: the team pool pays for the way back, while it lasts.
				if team_stocks > 0 and int(stocks[id]) == 0 and not gone.has(id):
					team_stocks -= 1
					stocks[id] = 1
				if team_stocks >= 0:
					ev["pool"] = team_stocks
			events.append(ev)


## The last fighter standing wins, but only once DRAW_WINDOW has passed: if they
## also ring out inside that window the round is a draw.
## In teams mode the last team standing wins the same way; winner is then one
## of its fighters still in (for the victory dance) and winner_team the team.
func _check_end() -> void:
	if boss != null:
		_check_boss_end()
		return
	var alive: Array = []
	var sides := {}  # the teams (or, without teams, the fighters) still in
	for id in fighters:
		var in_play := (fighters[id] as Fighter).is_in()
		if in_play:
			alive.append(id)
		if in_play or int(stocks.get(id, 0)) > 0:
			sides[teams.get(id, "f%d" % id)] = true
	if sides.is_empty():
		is_draw = true
		_set_phase(Phase.OVER)
		events.append({"t": "draw"})
	elif sides.size() == 1 and not alive.is_empty():
		_confirm_time = 0.0 if _confirm_time < 0.0 else _confirm_time + Rules.DT
		if _confirm_time >= Rules.DRAW_WINDOW - 0.0001:
			winner = int(alive[0])
			winner_team = int(teams.get(winner, Rules.NO_TEAM))
			_set_phase(Phase.OVER)
			events.append({"t": "win", "id": winner, "team": winner_team})
	else:
		_confirm_time = -1.0


## Boss Rush: the team wins once the Boss is Defeated (winner: a fighter still
## in, for the victory dance) and loses once nobody is in and
## nobody is coming back (the team Stock pool is spent): winner stays
## NO_WINNER, with a "boss_win" event.
func _check_boss_end() -> void:
	if boss.is_defeated():
		if not boss.is_finished():
			return  # its Defeat plays out first (the Giant AI's shutdown)
		# The dancer: the first fighter still in, else one coming back, else anyone left.
		var pick := NO_WINNER
		var best := -1
		for id: int in fighters:
			if gone.has(id):
				continue
			var f: Fighter = fighters[id]
			var rank := 2 if f.is_in() else (1 if int(stocks.get(id, 0)) > 0 else 0)
			if rank > best:
				best = rank
				pick = id
		winner = pick
		winner_team = Rules.NO_TEAM  # the one team has no name or colour to show
		_set_phase(Phase.OVER)
		events.append({"t": "win", "id": winner, "team": winner_team, "boss": boss.kind})
		return
	for id: int in fighters:
		if (fighters[id] as Fighter).is_in() or (int(stocks.get(id, 0)) > 0 and not gone.has(id)):
			return
	winner = NO_WINNER
	winner_team = Rules.NO_TEAM
	_set_phase(Phase.OVER)
	events.append({"t": "boss_win", "boss": boss.kind})


## Gongball is won: by the team ahead when the clock runs out, or by a
## Golden gong goal.
func win_gong(team: int) -> void:
	if phase != Phase.FIGHT or not hazard is GongGolf:
		return
	for id: int in fighters:
		if int(teams.get(id, Rules.NO_TEAM)) == team and not gone.has(id):
			winner = id
			winner_team = team
			_set_phase(Phase.OVER)
			return


## Golf-Fu's Front-runner (glossary), once a tick after Ring-outs are
## recorded. The golfer whose path progress (GolfFu.progress) leads the next
## one's by Rules.GOLF_FU_CATCHUP_LEAD m becomes it, and stops being it when
## its lead drops below Rules.GOLF_FU_CATCHUP_RELEASE m; neither change comes
## within Rules.GOLF_FU_CATCHUP_HOLD s of the last one. A Ring-out (or leaving)
## loses it at once. Only golfers still playing a ball count; one waiting to
## come back counts with its return spot but can't take it.
func _front_runner_step(course: GolfFu) -> void:
	var now := roundi(fight_time * Rules.TICK_RATE)
	if front_runner != NO_FRONT_RUNNER:
		var f: Fighter = fighters.get(front_runner)
		if f == null or gone.has(front_runner) or ringout_times.has(front_runner) or not f.is_in() \
				or course.ball_for(front_runner) == null:
			_set_front_runner(NO_FRONT_RUNNER, now)
	if now - front_runner_tick >= roundi(Rules.GOLF_FU_CATCHUP_HOLD * Rules.TICK_RATE):
		var leader := NO_FRONT_RUNNER
		var best := -INF
		var next := -INF
		var racing := 0
		for id: int in fighters:
			if gone.has(id) or course.ball_for(id) == null:
				continue
			racing += 1
			var p := course.progress(id)
			if p > best:
				next = best
				best = p
				leader = id
			elif p > next:
				next = p
		if front_runner == NO_FRONT_RUNNER:
			if racing >= 2 and best - next >= Rules.GOLF_FU_CATCHUP_LEAD and not ringout_times.has(leader) \
					and (fighters[leader] as Fighter).is_in():
				_set_front_runner(leader, now)
		else:
			# Its lead over the best of the rest (negative once overtaken).
			var mine := course.progress(front_runner)
			var rest := -INF
			for id: int in fighters:
				if id != front_runner and not gone.has(id) and course.ball_for(id) != null:
					rest = maxf(rest, course.progress(id))
			if racing < 2 or mine - rest < Rules.GOLF_FU_CATCHUP_RELEASE:
				_set_front_runner(NO_FRONT_RUNNER, now)
	for id: int in fighters:
		(fighters[id] as Fighter).front_runner = id == front_runner


func _set_front_runner(id: int, now: int) -> void:
	if id == front_runner:
		return
	if front_runner != NO_FRONT_RUNNER:
		events.append({"t": "front_runner", "id": front_runner, "on": false})
	front_runner = id
	front_runner_tick = now
	if id != NO_FRONT_RUNNER:
		events.append({"t": "front_runner", "id": id, "on": true})


func finish_hole(id: int) -> void:
	if phase == Phase.FIGHT and hazard is GolfFu:
		winner = id
		_set_front_runner(NO_FRONT_RUNNER, roundi(fight_time * Rules.TICK_RATE))  # its lantern goes out
		for f_id: int in fighters:
			(fighters[f_id] as Fighter).front_runner = false
		_set_phase(Phase.OVER)


func _set_phase(p: int) -> void:
	phase = p
	phase_time = 0.0
