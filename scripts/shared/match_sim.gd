class_name MatchSim
extends RefCounted
## A whole Match as one deterministic simulation (ADR 0011): its Rounds one
## after another, the arena each is fought on, who has won how many and when
## the Match is over. Every peer runs it from the same seed and the same
## inputs (RollbackSession), so it must only depend on those: no wall clock,
## no unseeded randomness, nothing a single machine knows. SimState saves and
## restores all of it for rollback.

const NO_ONE := -1

## [{"id": int, "animal": String, "team": int}, ...] in join order (team is
## Rules.NO_TEAM outside Teams mode). Fixed for the Match.
var roster: Array = []
var arena_choice: String = Rules.RANDOM_ARENA
var twists_on: bool = Rules.TWISTS_DEFAULT_ON
var teams_on: bool = false
var stock_count: int = 1
var gong_golf: bool = false
var golf_fu: bool = false
var course_scores: Dictionary = {}
var course_winners: Array[int] = []
## Golf-Fu: the hole the course starts on (an index into
## Rules.GOLF_FU_COURSES; the Room's arena choice when that is a hole). The
## holes after it follow in order, round to the first, every hole once.
var first_hole: int = 0
## Golf-Fu: the one hole a Match of a single hole plays (the Room's hole
## choice), "" for the full course.
var one_hole: String = ""
## Boss Rush (ADR 0014): the Boss fought this Round (Rules.BOSSES), ""
## otherwise. Every fighter is on one team; a Round is won by defeating the
## Boss and lost when the team Stock pool runs out.
var boss_id: String = ""
## "won" or "lost" once a Boss Rush is over, "" before (and between rungs).
var boss_result: String = ""
## Boss Rush's ladder (ADR 0021): the Match climbs Rules.BOSS_ORDER from
## first_rung, one Round a rung. A won rung goes on to the next Boss, a lost
## one ends the Match, and beating the last Boss wins it. False for a single
## Boss (practice), whose Match is its one Round.
var ladder: bool = false
var first_rung: int = 0
## The rung being fought: boss_id's index in Rules.BOSS_ORDER.
var rung: int = 0
## The team Stock pool each rung's Round starts with: Rules.BOSS_TEAM_STOCKS
## for the first, then what the last rung left plus
## Rules.BOSS_LADDER_WIN_STOCKS.
var team_pool: int = Rules.BOSS_TEAM_STOCKS
## Between rungs: the human players who pressed Swing or Parry to go on (id
## -> true). Once every one has, the next rung starts.
var break_votes: Dictionary = {}
## Between rungs: the human players seen with Swing and Parry up since the
## screen came up (id -> true); only a press after that votes, so a Swing
## held from the fight never skips the screen (RoundSim.press_votes).
var break_ready: Dictionary = {}
## Training (ADR 0012): its one Round never ends (RoundSim.practice), so
## neither does the Match until its players leave; no Twists.
var practice: bool = false
var tick: int = 0  ## ticks stepped so far
var round_number: int = 0
var wins: Dictionary = {}  ## fighter id -> Rounds won (in Teams mode, the team's score)
var team_wins: Array = [0, 0]
var match_winner: int = NO_ONE
var match_team: int = Rules.NO_TEAM
var finished: bool = false  ## the Match is over and its last wait has passed
var over_time: float = 0.0  ## seconds the current Round has been over
var left: Dictionary = {}  ## fighter id -> the tick its player left the Match
## Debug (--demo-smash on the host): the host's setting, so every peer plays it.
var demo_smash: bool = false
## Debug (--twist ID on the host): every Twist is this one, the first early.
## Set with use_demo_twist().
var demo_twist: String = ""
## Mayhem mode (Room switch, with Twists on): every Twist in turn, one every
## MAYHEM_EVERY seconds. Set before the first round, like demo_twist.
var mayhem: bool = false
## The last Twist Mayhem mode ran, so the turns carry on from round to round.
var mayhem_last: String = ""
var sim: RoundSim = null
## This tick's events: the Round's own (RoundSim.events) plus the Match's
## ("round_over", "match_over", "left"). For effects, scoring and logs only.
var events: Array = []

var _rng := RandomNumberGenerator.new()
var _last_arena: String = ""


## entries: [{"id", "animal", "team"?}, ...]; seed: from the host.
## practice: a training Match (no Twists, a Round that never ends).
## boss: a Boss Rush against this Boss (Rules.BOSSES), or up the ladder from
## rung `start_rung` with Rules.BOSS_LADDER; stocks is then ignored for the
## team Stock pool, Rules.BOSS_TEAM_STOCKS.
func setup(entries: Array, choice: String, twists: bool, teams: bool, seed_value: int, practice_on := false,
		stocks := 1, gong := false, course := false, boss := "", start_rung := 0,
		hole := Rules.GOLF_FU_FULL_COURSE) -> void:
	practice = practice_on
	gong_golf = gong and not practice
	golf_fu = course and not practice
	ladder = boss == Rules.BOSS_LADDER and not practice and not gong_golf and not golf_fu
	first_rung = Rules.clean_rung(start_rung) if ladder else 0
	if ladder:
		boss = Rules.BOSS_ORDER[first_rung]
	boss_id = boss if Rules.BOSSES.has(boss) and not practice and not gong_golf and not golf_fu else ""
	rung = maxi(0, Rules.BOSS_ORDER.find(boss_id))
	team_pool = Rules.BOSS_TEAM_STOCKS
	teams_on = (teams or gong_golf) and boss_id == ""
	roster.clear()
	for e: Dictionary in entries:
		roster.append({"id": int(e["id"]), "animal": Rules.clean_animal(String(e["animal"])),
			"team": int(e.get("team", Rules.NO_TEAM)) if teams_on else Rules.NO_TEAM})
		wins[int(e["id"])] = 0
		if golf_fu:
			course_scores[int(e["id"])] = 0
	first_hole = maxi(0, Rules.GOLF_FU_COURSES.keys().find(choice)) if golf_fu else 0
	one_hole = Rules.clean_hole(hole) if golf_fu else ""
	if one_hole == Rules.GOLF_FU_FULL_COURSE:
		one_hole = ""
	arena_choice = Rules.clean_arena_choice(choice)
	twists_on = twists and not practice and not gong_golf and not golf_fu and boss_id == ""
	stock_count = clampi(stocks, Rules.MIN_STOCKS, Rules.MAX_STOCKS)
	_rng.seed = seed_value
	_start_round()


## The fighter ids of the Match, in roster order (bots included).
func ids() -> Array[int]:
	var out: Array[int] = []
	for e: Dictionary in roster:
		out.append(int(e["id"]))
	return out


## inputs: fighter id -> InputFrame for this tick. A frame with `quit` set
## means its player has left the Match: the fighter is eliminated.
func step(inputs: Dictionary) -> void:
	tick += 1
	events = []
	if finished:
		return
	var quitters: Array[int] = []
	for id: int in inputs:
		var f: InputFrame = inputs[id]
		if f.quit and not left.has(id) and wins.has(id):
			left[id] = tick
			quitters.append(id)
	var was_over := sim.phase == RoundSim.Phase.OVER
	Rules.demo_smash = demo_smash  # RoundSim reads it; one Match per process
	sim.step(inputs)
	if mayhem and sim.twists.kind != "":
		mayhem_last = sim.twists.kind
	events = sim.events.duplicate()
	if gong_golf:
		_mirror_gong_score()
	for id in quitters:
		events.append({"t": "left", "id": id})
		var before := sim.events.size()
		sim.eliminate(id)
		events.append_array(sim.events.slice(before))
	if not quitters.is_empty() and not _can_go_on():
		_end(true)
		return
	if sim.phase != RoundSim.Phase.OVER:
		return
	if not was_over:
		_on_round_over()
	over_time += Rules.DT
	if _between_rungs():
		_break_step(inputs)
		return
	var last_round := match_winner != NO_ONE or boss_id != ""  # a single Boss, or the ladder's end
	var wait := Rules.MATCH_OVER_TIME if last_round else Rules.ROUND_OVER_TIME
	if over_time >= wait - 0.0001:
		if last_round:
			_end(false)
		else:
			_start_round()


## Whether a ladder rung was won with another to come: its result, then the
## between-rungs screen, then the next rung.
func _between_rungs() -> bool:
	return ladder and boss_result == "" and sim.phase == RoundSim.Phase.OVER


## Once a tick between rungs: the won rung's result shows for
## Rules.ROUND_OVER_TIME, then the between-rungs screen until every human
## player has pressed Swing or Parry (as for the Giant AI's speech), or for
## Rules.BOSS_LADDER_BREAK_TIME; then the next rung starts.
func _break_step(inputs: Dictionary) -> void:
	if over_time < Rules.ROUND_OVER_TIME - 0.0001:
		return
	for id: int in sim.press_votes(inputs, break_votes, break_ready):
		events.append({"t": "ladder_vote", "id": id})
	var n := sim.humans()
	var all_in := n > 0 and sim.votes_in(break_votes) >= n
	if all_in or over_time >= Rules.ROUND_OVER_TIME + Rules.BOSS_LADDER_BREAK_TIME - 0.0001:
		rung += 1
		boss_id = Rules.BOSS_ORDER[rung]
		break_votes.clear()
		break_ready.clear()
		_start_round()


## Seconds of the between-rungs screen so far (below 0 while the won rung's
## result still shows).
func break_time() -> float:
	return over_time - Rules.ROUND_OVER_TIME


## Whether enough players are left to play on (Room's old rule: at least
## MIN_PLAYERS, and in Teams mode someone on each team).
func _can_go_on() -> bool:
	var count := 0
	var sides := {}
	for e: Dictionary in roster:
		if not left.has(int(e["id"])):
			count += 1
			sides[int(e["team"])] = true
	if count < (1 if golf_fu or boss_id != "" else Rules.MIN_PLAYERS):
		return false
	return not teams_on or sides.size() >= Rules.TEAM_COUNT


func _end(abandoned: bool) -> void:
	finished = true
	if abandoned:
		match_winner = NO_ONE
		match_team = Rules.NO_TEAM
	var ev := {"t": "match_over", "w": match_winner, "team": match_team, "abandoned": abandoned}
	if boss_id != "":
		ev["boss"] = boss_result
	if ladder:
		ev["rung"] = rung
	events.append(ev)


func _start_round() -> void:
	round_number += 1
	over_time = 0.0
	var entries: Array = []
	for e: Dictionary in roster:
		if left.has(int(e["id"])):
			continue  # a player who left does not come back next Round
		var x := {"id": int(e["id"]), "animal": String(e["animal"])}
		if teams_on:
			x["team"] = int(e["team"])
		entries.append(x)
	if teams_on:
		# Teammates spawn side by side, facing the other team across the arena.
		# Sorted stably by team, keeping join order within a team.
		var by_team: Array = []
		for t in Rules.TEAM_COUNT:
			for x: Dictionary in entries:
				if int(x["team"]) == t:
					by_team.append(x)
		entries = by_team
	sim = RoundSim.new()
	if boss_id != "":
		sim.setup(entries, "", team_pool, boss_id)
	else:
		sim.setup(entries, _pick_arena(), stock_count if not practice and not gong_golf and not golf_fu else 0, "",
			_tee_order(entries))
	sim.practice = practice
	sim.twists.enabled = twists_on
	sim.twists.seed_with(_rng.randi())
	_demo_twist_round()
	if sim.boss != null:
		sim.boss.seed_with(_rng.randi())
	if sim.hazard is PuppetStage:
		(sim.hazard as PuppetStage).seed_with(_rng.randi())  # its firecrackers' spots and times
	var ev := {"t": "round_start", "rn": round_number, "a": sim.hazard.arena_id}
	if boss_id != "":
		ev["boss"] = boss_id
	if ladder:
		ev["rung"] = rung
	events.append(ev)


## Gongball's live score shows as the teams' wins.
func _mirror_gong_score() -> void:
	var pitch := sim.hazard as GongGolf
	if pitch == null:
		return
	for t: int in Rules.TEAM_COUNT:
		team_wins[t] = int(pitch.score[t])
	for e: Dictionary in roster:
		var t := int(e["team"])
		if t != Rules.NO_TEAM:
			wins[int(e["id"])] = int(team_wins[t])


## Golf-Fu: the order the golfers line up on the tee (RoundSim.tee_order), so
## the front row rotates: on the full course the roster order shifted one place
## per hole, so everyone starts in front equally often; for one hole, an order
## drawn from the Match's seeded generator. Empty in any other mode.
func _tee_order(entries: Array) -> Array[int]:
	var order: Array[int] = []
	if not golf_fu:
		return order
	for x: Dictionary in entries:
		order.append(int(x["id"]))
	var n := order.size()
	if n < 2:
		return order
	if one_hole != "":
		for i in range(n - 1, 0, -1):  # Fisher-Yates on the Match's own generator
			var j := _rng.randi_range(0, i)
			var keep := order[i]
			order[i] = order[j]
			order[j] = keep
		return order
	var shifted: Array[int] = []
	for i in n:
		shifted.append(order[(i + round_number - 1) % n])
	return shifted


## How many holes this Golf-Fu Match plays: one, or every hole of the course.
func hole_count() -> int:
	return 1 if one_hole != "" else Rules.GOLF_FU_COURSES.size()


## The chosen arena, or with "random" any arena but the last one played.
func _pick_arena() -> String:
	if golf_fu and one_hole != "":
		return one_hole
	if golf_fu:
		var holes: Array = Rules.GOLF_FU_COURSES.keys()
		return String(holes[(first_hole + round_number - 1) % holes.size()])
	if gong_golf:
		return Rules.MODE_GONG_GOLF
	var arena := arena_choice
	if arena == Rules.RANDOM_ARENA:
		var pool: Array = Rules.ARENAS.keys()
		if pool.size() > 1:
			pool.erase(_last_arena)
		arena = String(pool[_rng.randi_range(0, pool.size() - 1)])
	_last_arena = arena
	return arena


func _on_round_over() -> void:
	var rung_result := ""
	if boss_id != "":
		# The whole team shares the result: the Boss Defeated, or the pool spent.
		rung_result = "won" if sim.boss.is_defeated() and sim.winner != RoundSim.NO_WINNER else "lost"
		if rung_result == "won":
			for id: int in wins:
				wins[id] = int(wins[id]) + 1  # on the ladder, the Bosses beaten this run
		if ladder and rung_result == "won" and rung < Rules.BOSS_ORDER.size() - 1:
			# On up the ladder: the pool carries over, plus a Stock for the win.
			team_pool = maxi(0, sim.team_stocks) + Rules.BOSS_LADDER_WIN_STOCKS
		else:
			boss_result = rung_result
			if boss_result == "won":
				match_winner = sim.winner
	elif golf_fu:
		if course_scores.has(sim.winner):
			course_scores[sim.winner] = int(course_scores[sim.winner]) + 1
		if round_number == hole_count():
			var most := -1
			for id: int in course_scores:
				if left.has(id):
					continue
				var total := int(course_scores[id])
				if total > most:
					course_winners.clear()
					most = total
				if total == most:
					course_winners.append(id)
			if not course_winners.is_empty():
				match_winner = course_winners[0]
	elif gong_golf:
		# One timed Round is the whole Match (Rules.GONG_MATCH_TIME).
		_mirror_gong_score()
		match_winner = sim.winner
		match_team = sim.winner_team
	elif sim.is_draw:
		pass
	elif teams_on and sim.winner_team != Rules.NO_TEAM:
		# A team's Round: every member's wins show the team's score.
		var t := sim.winner_team
		team_wins[t] = int(team_wins[t]) + 1
		for e: Dictionary in roster:
			if int(e["team"]) == t:
				wins[int(e["id"])] = int(team_wins[t])
		if int(team_wins[t]) >= Rules.WINS_TO_MATCH:
			match_winner = sim.winner
			match_team = t
	elif wins.has(sim.winner):
		wins[sim.winner] = int(wins[sim.winner]) + 1
		if int(wins[sim.winner]) >= Rules.WINS_TO_MATCH:
			match_winner = sim.winner
	var ev := {"t": "round_over", "rn": round_number, "w": sim.winner, "team": sim.winner_team,
		"d": sim.is_draw, "mw": match_winner}
	if boss_id != "":
		ev["boss"] = rung_result
	if ladder:
		ev["rung"] = rung
		ev["pool"] = team_pool
	events.append(ev)


## What a player sees of this tick, in the snapshot format the client draws
## (the dedicated server's old snapshot, see ADR 0011): ev holds `events`.
## viewer: the fighter it is for; a Monkey hidden in its Hair Clone is shown to
## the viewer's opponents on its decoy's spot (ADR 0008).
func snapshot(viewer: int, ev: Array = events) -> Dictionary:
	var fighters: Array = []
	var hidden := false
	for id in sim.fighters:
		if (sim.fighters[id] as Fighter).is_hidden():
			hidden = true
	if hidden:
		fighters = sim.fighters_seen_by(viewer)
	else:
		for id in sim.fighters:
			fighters.append((sim.fighters[id] as Fighter).to_array())
	var snap := {
		"k": tick, "rn": round_number, "ph": sim.phase, "pt": sim.phase_time,
		"ft": sim.fight_time, "r": sim.arena_radius, "sd": sim.sudden_death, "sda": sim.sudden_death_at,
		"w": sim.winner, "d": sim.is_draw, "mw": match_winner,
		"f": fighters, "ev": ev,
		"a": sim.hazard.arena_id, "hz": sim.hazard.to_array(), "tw": sim.twists.to_array(),
		"wt": sim.winner_team, "mt": match_team, "cl": sim.clones_to_array(),
		"ch": sim.cheese_to_array(), "wins": wins.duplicate(), "tws": team_wins.duplicate(),
		"pr": practice,
		"stocks": sim.stocks.duplicate(), "golf": gong_golf,
	}
	if sim.boss != null:
		snap["boss"] = sim.boss.to_snapshot()
		snap["pool"] = sim.team_stocks
		if sim.intro_time() > 0.0 and sim.phase == RoundSim.Phase.COUNTDOWN:
			snap["cd"] = sim.countdown_time()  # the countdown waits for the Boss's speech
			snap["skip"] = [sim.votes_in(sim.skip_votes), sim.humans()]
		if boss_result != "":
			snap["br"] = boss_result
	if ladder:
		# The ladder: [the rung fought, the first rung of this run].
		snap["lad"] = [rung, first_rung]
		if _between_rungs():
			# Between rungs: [seconds of the screen so far (below 0 while the
			# result shows), votes to go on, human players, the pool the next
			# rung starts with].
			snap["brk"] = [break_time(), sim.votes_in(break_votes), sim.humans(), team_pool]
	if not sim.hazard.puddles.is_empty():
		snap["pd"] = sim.hazard.puddles_to_packed()
	if (golf_fu or gong_golf or not sim.stocks.is_empty()) and not sim.ringout_times.is_empty():
		snap["ringouts"] = sim.ringout_times.duplicate()
	if golf_fu:
		var course := sim.hazard as GolfFu
		snap["fu"] = {"strokes": course.strokes.duplicate(), "holed": course.holed,
			"totals": course_scores.duplicate(), "winners": course_winners.duplicate()}
	if sim.phase == RoundSim.Phase.FIGHT and not sim.projectiles.is_empty():
		snap["shots"] = sim.projectiles_to_array()
	return snap


## Debug (--twist ID on the host): every Twist from now on is this one, the
## next early (the Round already built too).
func use_demo_twist(id: String) -> void:
	demo_twist = id
	_demo_twist_round()


func _demo_twist_round() -> void:
	if sim != null and demo_twist != "" and (Rules.TWISTS.has(demo_twist) or demo_twist == "all"):
		sim.twists.only = demo_twist
		sim.twists.next_at = Rules.DEMO_TWIST_FIRST
	elif sim != null and mayhem:
		sim.twists.only = "all"
		sim.twists.next_at = Rules.MAYHEM_FIRST
		sim.twists.set_last(mayhem_last)
