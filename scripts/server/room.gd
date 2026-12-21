class_name Room
extends RefCounted
## A private space joined with a short code (glossary: Room): its players, its
## settings and, during a Match, the host's side of rollback (ADR 0011). The
## Room is the Match's host: it decides every fighter's input (each player's
## own, its bots', or a stand-in for one that came too late), relays them to
## every player, keeps time and checks that everyone's simulation agrees. It
## runs in the dedicated server, or in-process in the game of the player who
## hosts (Net.host_match); every player, the host too, simulates the Match
## itself from the inputs (RollbackSession).

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ"
const NO_ONE := -1
## A peer that keeps differing from the host gets its state at most this often (s).
const RESYNC_GAP := 1.0
## The most inputs of one fighter sent in one relay packet.
const RELAY_MAX := 60

var code: String
var in_match: bool = false
var players: Dictionary = {}  ## fighter id -> {"name", "animal", "wins", "team", "bot"} (a bot also "level"), join order
var arena_choice: String = Rules.RANDOM_ARENA  ## an arena id, or Rules.RANDOM_ARENA
var twists: bool = Rules.TWISTS_DEFAULT_ON  ## random happenings mid-round (glossary: Twist)
var mayhem: bool = false  ## Mayhem mode: with Twists on, every Twist in turn, back to back
## Training mode (ADR 0012): one person and a dummy bot (Rules.DUMMY_MODES),
## a Match that never ends, no Twists or Teams. Set with set_training().
var training: bool = false
var dummy: String = Rules.DUMMY_MODES[0]  ## what the training dummy does
var teams: bool = false  ## Teams mode (glossary: Team): two teams, teammates cannot strike each other
var mode: String = Rules.MODE_FREE_FOR_ALL
## Boss Rush: the ladder (Rules.BOSS_LADDER, ADR 0021) or one Boss alone
## for practice (Rules.BOSSES); the Boss picker.
var boss_choice: String = Rules.BOSS_LADDER
## The ladder's starting rung (an index into Rules.BOSS_ORDER), so a long run
## can be split over a night.
var boss_rung: int = 0
## Golf-Fu: one hole (its id) or the full course (Rules.GOLF_FU_FULL_COURSE).
var hole_choice: String = Rules.GOLF_FU_FULL_COURSE
## The Boss the last Boss Rush ended on (for the Rematch screen's line).
var boss_reached: String = ""
var stock_count: int = Rules.DEFAULT_STOCKS
var team_wins: Array[int] = [0, 0]  ## rounds won by each team this match (teams mode)
var match_team: int = Rules.NO_TEAM  ## the team that won the match (teams mode)
var match_winner: int = NO_ONE
var course_scores: Dictionary = {}
var course_winners: Array[int] = []
var round_number: int = 0
## The host's own simulation of the running Match (null in the Room).
var session: RollbackSession = null
## The running Round of the host's simulation (null in the Room).
var sim: RoundSim:
	get:
		return session.match_sim.sim if session != null else null
## The fighter id of the player whose game hosts this Room (Net.host_match),
## or 0 on the dedicated server. Its input comes from set_local_input().
var local_id: int = 0
## How the Room talks to its players: send.call(peer, kind, data), kind one
## of "room_state", "error", "match_start", "relay", "resync". Defaults to
## the Net autoload; tests put a lag simulator here.
var send: Callable = Callable()
## Input delay in ticks for this Room's Matches (Rules.NET_INPUT_DELAY).
var input_delay: int = Rules.NET_INPUT_DELAY
## Inputs the host decided for a player whose own came too late, and resyncs
## sent, this Match (for logs and tests).
var stand_ins: int = 0
var resyncs_sent: int = 0
var matches_played: int = 0  ## matches finished in this Room (after one, its players see the Rematch screen)
var ended_early := false  ## the last match was stopped by a player (Room.end_match_early), not won
var rematch: Dictionary = {}  ## player id -> true: the players who voted for a rematch since the last match
var _rng := RandomNumberGenerator.new()
var _hits: Dictionary = {}  ## fighter id -> {"landed", "taken"} this round, for PlaytestLog
var _bots: Dictionary = {}  ## bot fighter id -> BotBrain, in the order they were added
var _next_bot_id: int = Rules.BOT_ID_BASE
var _local_input: int = InputFrame.NEUTRAL  ## the hosting player's latest input, packed
var _gone: Dictionary = {}  ## fighter id -> true: its player left mid-Match
var _acks: Dictionary = {}  ## peer -> {fighter id: last tick of its inputs the peer has}
var _echo: Dictionary = {}  ## peer -> the peer's tick in its latest input packet
var _checks: Dictionary = {}  ## peer -> {tick: checksum} waiting for the host's own
var _resync_at: Dictionary = {}  ## peer -> host tick of its last resync
## The host's clock in milliseconds of game time, for the stand-in deadline:
## Server sets it (wall clock times Engine.time_scale), a test may put its lag
## simulator's here. Unset, the deadline counts ticks only.
var clock: Callable = Callable()
var _ran_at: Dictionary = {}  ## tick -> clock() when the host first simulated it


func _init(room_code: String) -> void:
	code = room_code
	_rng.randomize()


## Returns an error message, or "" on success.
func add_player(peer: int, player_name: String, animal: String) -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if players.size() >= Rules.MAX_PLAYERS:
		return "Room %s is full" % code
	var clean := player_name.strip_edges().left(16)
	if clean.is_empty():
		clean = "Player %d" % (players.size() + 1)
	players[peer] = {"name": clean, "animal": Rules.clean_animal(animal), "wins": 0,
		"team": _smaller_team(), "bot": false}
	rematch.clear()  # a new face: everyone agrees again
	return ""


## A player leaves. Mid-Match their fighter is eliminated on every peer at the
## same tick: from the next tick the host decides their input as "quit".
func remove_player(peer: int) -> void:
	players.erase(peer)
	_bots.erase(peer)
	_acks.erase(peer)
	_echo.erase(peer)
	_checks.erase(peer)
	if in_match and session != null and session.ids().has(peer):
		_gone[peer] = true
	rematch.erase(peer)
	if not in_match and not rematch.is_empty() and rematch_ready() and can_start() == "":
		start_match()  # the one who left was all the others were waiting for


## Adds a server-run bot fighter: a random animal nobody has picked yet, a
## name after it, and a difficulty level (Rules.BOT_LEVEL_NAMES; an unknown
## one is the default). Returns an error message, or "" on success.
func add_bot(level: String = Rules.BOT_DEFAULT_LEVEL) -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if training:
		return "A training Room has just its dummy"
	if players.size() >= Rules.MAX_PLAYERS:
		return "Room %s is full" % code
	# Never the secret Fighter: she is only ever a player's own (unlocked) pick.
	var free: Array[String] = Rules.pickable_animals()
	for id in players:
		free.erase(String(players[id]["animal"]))
	if free.is_empty():
		free = Rules.pickable_animals()
	var animal := String(free[_rng.randi_range(0, free.size() - 1)])
	var id := _next_bot_id
	_next_bot_id -= 1
	var clean := level if Rules.BOT_LEVEL_NAMES.has(level) else Rules.BOT_DEFAULT_LEVEL
	players[id] = {"name": "%s (bot)" % Rules.title_of(animal), "animal": animal, "wins": 0,
		"team": _smaller_team(), "bot": true, "level": clean}
	var brain := BotBrain.new(_rng.randi() | 1)
	brain.level = clean
	_bots[id] = brain
	broadcast_state()
	return ""


## Player `by` changes bot `id`'s difficulty level (Rules.BOT_LEVEL_NAMES).
## Only the player whose game hosts the Room may (on a dedicated server, with
## no such player, anyone in it may, as with add_bot); not mid-Match, and not
## a training dummy. Returns an error message, or "" on success.
func set_bot_level(by: int, id: int, level: String) -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if local_id != 0 and by != local_id:
		return "Only the host can change a bot's level"
	if training:
		return "The training dummy has no level"
	if not _bots.has(id):
		return "There is no such bot"
	if not Rules.BOT_LEVEL_NAMES.has(level):
		return "Unknown bot level %s" % level
	players[id]["level"] = level
	(_bots[id] as BotBrain).level = level
	broadcast_state()
	return ""


## Makes this a training Room (or changes what its dummy does): every bot
## leaves, then one dummy, Rules.TRAINING_DUMMY_ANIMAL, joins with the given
## mode; Twists and Teams go off and a random arena choice becomes the
## courtyard. Returns an error message, or "".
func set_training(mode: String) -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if not Rules.DUMMY_MODES.has(mode):
		mode = Rules.DUMMY_MODES[0]
	training = true
	dummy = mode
	twists = false
	if teams:
		set_teams(false)
	if arena_choice == Rules.RANDOM_ARENA:
		arena_choice = Rules.TRAINING_ARENA
	for id: int in _bots.keys():
		_bots.erase(id)
		players.erase(id)
	var id := _next_bot_id
	_next_bot_id -= 1
	players[id] = {"name": "%s (bot)" % Rules.title_of(Rules.TRAINING_DUMMY_ANIMAL),
		"animal": Rules.TRAINING_DUMMY_ANIMAL, "wins": 0, "team": _smaller_team(), "bot": true}
	var brain := BotBrain.new(_rng.randi() | 1)
	brain.mode = mode
	_bots[id] = brain
	broadcast_state()
	return ""


## A training Room's dummy changes what it does, even mid-Match (the
## Tutorial's lessons). Nothing in the simulation changes: only the inputs the
## host decides for it. No-op outside training.
func set_dummy(mode: String) -> void:
	if not training or not Rules.DUMMY_MODES.has(mode):
		return
	dummy = mode
	for id: int in _bots:
		(_bots[id] as BotBrain).mode = mode
	if not in_match:
		broadcast_state()  # mid-Match a new state would rebuild every client's HUD


## Removes the most recently added bot. Returns an error message, or "".
func remove_bot() -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if training:
		return "A training Room keeps its dummy"
	if _bots.is_empty():
		return "There is no bot to remove"
	var id: int = _bots.keys().back()
	_bots.erase(id)
	players.erase(id)
	broadcast_state()
	return ""


func is_bot(id: int) -> bool:
	return _bots.has(id)


## Players who are people, not bots. A Room with none left closes.
func human_count() -> int:
	return players.size() - _bots.size()


func set_animal(peer: int, animal: String) -> void:
	if in_match or not players.has(peer):
		return
	players[peer]["animal"] = Rules.clean_animal(animal)
	broadcast_state()


func set_arena(arena: String) -> void:
	if in_match:
		return
	# A Golf-Fu hole is kept as is: the course starts on it (MatchSim.first_hole).
	arena_choice = arena if Rules.is_golf_fu_hole(arena) else Rules.clean_arena_choice(arena)
	broadcast_state()


func set_twists(on: bool) -> void:
	if in_match or training:
		return
	twists = on
	broadcast_state()


func set_mayhem(on: bool) -> void:
	if in_match or training:
		return
	mayhem = on
	broadcast_state()


## Teams mode on or off. Turning it on deals everyone out to the two teams in
## join order, so the teams start as even as they can be.
func set_teams(on: bool) -> void:
	set_mode(Rules.MODE_TEAMS if on else Rules.MODE_FREE_FOR_ALL)


func set_mode(choice: String) -> void:
	if in_match or choice not in Rules.MATCH_MODES or (training and choice != Rules.MODE_FREE_FOR_ALL):
		return
	var was_teams := teams
	mode = choice
	teams = mode in [Rules.MODE_TEAMS, Rules.MODE_GONG_GOLF]
	if teams and not was_teams:
		var i := 0
		for id in players:
			players[id]["team"] = i % Rules.TEAM_COUNT
			i += 1
	broadcast_state()


## Boss Rush: the ladder (Rules.BOSS_LADDER) or one Boss (an id in Rules.BOSSES).
func set_boss(choice: String) -> void:
	if in_match or training:
		return
	boss_choice = Rules.clean_boss(choice)
	broadcast_state()


## Golf-Fu: one hole alone (its id) or the full course; anything else is the full course.
func set_hole(hole: String) -> void:
	if in_match or training:
		return
	hole_choice = Rules.room_hole(hole)  # a test hole only on a --test-holes host
	broadcast_state()


## Boss Rush's ladder: the rung to start the run at (Rules.BOSS_ORDER index).
func set_rung(rung: int) -> void:
	if in_match or training:
		return
	boss_rung = Rules.clean_rung(rung)
	broadcast_state()


func set_stocks(count: int) -> void:
	if in_match or training or mode in [Rules.MODE_GONG_GOLF, Rules.MODE_GOLF_FU, Rules.MODE_BOSS_RUSH]:
		return
	stock_count = clampi(count, Rules.MIN_STOCKS, Rules.MAX_STOCKS)
	broadcast_state()


## Moves fighter id to the given team, if that team has room. A player may move
## themselves or a bot, not another player.
func set_team(by: int, id: int, team: int) -> void:
	if in_match or not teams or not players.has(id) or team < 0 or team >= Rules.TEAM_COUNT:
		return
	if id != by and not is_bot(id):
		return
	if int(players[id]["team"]) != team and _team_sizes()[team] >= Rules.TEAM_SIZE:
		return
	players[id]["team"] = team
	broadcast_state()


func _team_sizes() -> Array[int]:
	var sizes: Array[int] = []
	sizes.resize(Rules.TEAM_COUNT)
	for id in players:
		sizes[int(players[id]["team"])] += 1
	return sizes


## The team a newcomer joins: the smaller one (Red on a tie).
func _smaller_team() -> int:
	var sizes := _team_sizes()
	return 0 if sizes[0] <= sizes[1] else 1


## A player votes for (or takes back) a rematch with the same group and
## settings. Once every person in the Room has voted (bots always agree) and
## the Room can start, the match starts. Returns whether it started.
func vote_rematch(peer: int, on: bool) -> bool:
	if in_match or not players.has(peer) or is_bot(peer):
		return false
	if on:
		rematch[peer] = true
	else:
		rematch.erase(peer)
	if on and rematch_ready() and can_start() == "":
		start_match()
		return true
	broadcast_state()
	return false


## Whether every person in the Room has voted for a rematch.
func rematch_ready() -> bool:
	if human_count() <= 0:
		return false
	for id in players:
		if not is_bot(id) and not rematch.has(id):
			return false
	return true


## Why a match cannot start now, or "" if it can.
func can_start() -> String:
	if players.size() < (1 if mode in [Rules.MODE_GOLF_FU, Rules.MODE_BOSS_RUSH] else Rules.MIN_PLAYERS):
		return "Need at least %d players to start" % (1 if mode in [Rules.MODE_GOLF_FU, Rules.MODE_BOSS_RUSH]
			else Rules.MIN_PLAYERS)
	if teams and _team_sizes().has(0):
		return "Both teams need at least one fighter"
	return ""


## Returns an error message, or "" on success.
func start_match() -> String:
	if in_match:
		return ""
	var why := can_start()
	if why != "":
		return why
	rematch.clear()
	ended_early = false
	var entries: Array = []
	for id in players:
		players[id]["wins"] = 0
		entries.append({"id": id, "animal": players[id]["animal"], "team": int(players[id]["team"])})
	team_wins = [0, 0]
	course_scores.clear()
	course_winners.clear()
	boss_reached = ""
	in_match = true
	match_winner = NO_ONE
	match_team = Rules.NO_TEAM
	round_number = 0
	stand_ins = 0
	resyncs_sent = 0
	_gone.clear()
	_acks.clear()
	_echo.clear()
	_checks.clear()
	_resync_at.clear()
	_ran_at.clear()
	_hits.clear()
	var start := {"seed": _rng.randi(), "entries": entries, "arena": arena_choice, "twists": twists, "mayhem": mayhem,
		"teams": teams, "delay": input_delay, "demo_smash": Rules.demo_smash, "demo_twist": Rules.demo_twist, "practice": training,
		"mode": mode, "stocks": stock_count, "boss": boss_choice, "rung": boss_rung, "hole": hole_choice}
	session = RollbackSession.new(match_from(start))
	print("[room %s] match started with %d players" % [code, players.size()])
	for id in players:
		if not _bots.has(id):
			_send(id, "match_start", start)
	broadcast_state()
	_log_round_start()
	return ""


## The MatchSim a "match_start" message describes, as every peer builds it.
static func match_from(start: Dictionary) -> MatchSim:
	var m := MatchSim.new()
	m.setup(start["entries"], String(start["arena"]), bool(start["twists"]), bool(start["teams"]), int(start["seed"]),
		bool(start.get("practice", false)), int(start.get("stocks", 1)),
		String(start.get("mode", "")) == Rules.MODE_GONG_GOLF, String(start.get("mode", "")) == Rules.MODE_GOLF_FU,
		Rules.boss_of_mode(String(start.get("mode", "")), String(start.get("boss", ""))), int(start.get("rung", 0)),
		String(start.get("hole", Rules.GOLF_FU_FULL_COURSE)))
	m.demo_smash = bool(start.get("demo_smash", false))
	m.mayhem = bool(start.get("mayhem", false))
	m.use_demo_twist(String(start.get("demo_twist", "")))
	return m


## The hosting player's input this tick (Net.push_input on the host).
func set_local_input(f: InputFrame) -> void:
	_local_input = f.pack()


## A player's input packet: {"ct": their tick, "s": the tick of the first
## input, "f": PackedInt64Array of packed inputs, "a": {fighter id: the last
## tick of its inputs they have}}. Inputs for ticks the host has already
## decided are ignored (too late: the host's stand-in stays).
func receive_inputs(peer: int, data: Dictionary) -> void:
	if not in_match or session == null or not players.has(peer) or _gone.has(peer) or _bots.has(peer):
		return
	_echo[peer] = int(data.get("ct", 0))
	var acks: Dictionary = _acks.get(peer, {})
	var a: Variant = data.get("a", {})
	if a is Dictionary:
		for id: Variant in a:
			if typeof(id) == TYPE_INT and session.ids().has(int(id)):
				acks[int(id)] = maxi(int(acks.get(int(id), -1)), int(a[id]))
	_acks[peer] = acks
	var f: Variant = data.get("f")
	if not (f is PackedInt64Array):
		return
	var frames: PackedInt64Array = f
	var s := int(data.get("s", 0))
	var newest := session.tick + Rules.NET_MAX_AHEAD
	for i in mini(frames.size(), RELAY_MAX):
		var t := s + i
		if t > newest:
			break
		session.add_canonical(peer, t, frames[i] & ~(InputFrame.QUIT_BIT | InputFrame.DUMMY_PARRY_BIT))


## A player's checksum of their confirmed state after tick t (Rules.NET_CHECKSUM_EVERY).
func receive_checksum(peer: int, t: int, h: int) -> void:
	if not in_match or session == null or not players.has(peer):
		return
	var c: Dictionary = _checks.get(peer, {})
	if c.size() < 64:
		c[t] = h
	_checks[peer] = c


func tick() -> void:
	if not in_match or session == null:
		return
	var at := session.tick + input_delay  # the inputs read now are simulated at this tick
	if local_id != 0 and players.has(local_id) and session.ids().has(local_id):
		_decide(local_id, at, _local_input)
	for id: int in _bots:
		if session.ids().has(id):
			_decide(id, at, (_bots[id] as BotBrain).think_in_sim(sim, id).pack())
	var quit := InputFrame.new()
	quit.quit = true
	for id: int in _gone:
		_decide(id, at, quit.pack())
	_stand_ins()
	if session.advance() and clock.is_valid():
		_ran_at[session.tick - 1] = float(clock.call())
	_relay()  # first: the inputs that confirm a Match's end reach everyone too
	_on_confirmed(session.take_confirmed_events())
	if not in_match:
		return
	_compare_checksums()


## A player whose input for a tick is still missing NET_HOST_WAIT ticks after
## the host simulated it, both by the tick count and by the clock, gets a
## stand-in: a repeat of their last input, so the Match never waits long for
## one connection. The clock matters after a hitch on the host (a slow frame
## followed by several ticks at once): inputs still on their way are not
## replaced, the host waits for them instead.
func _stand_ins() -> void:
	var now := float(clock.call()) if clock.is_valid() else INF
	var wait_ms := Rules.NET_HOST_WAIT * Rules.DT * 1000.0
	for id in session.ids():
		while session.known(id) < session.tick - Rules.NET_HOST_WAIT:
			var t := session.known(id) + 1
			if now - float(_ran_at.get(t, -INF)) < wait_ms:
				break
			session.add_canonical(id, t, session.last_value(id))
			stand_ins += 1
	for t: int in _ran_at.keys():
		if t < session.confirmed_tick() - 1:
			_ran_at.erase(t)


## Decides fighter id's input up to tick `at` (every tick since its last).
func _decide(id: int, at: int, v: int) -> void:
	for t in range(session.known(id) + 1, at + 1):
		session.add_canonical(id, t, v)


## Sends every player the inputs they do not have yet, with the host's tick
## (for their clock) and their own latest tick back (for their round trip).
func _relay() -> void:
	var oldest := session.oldest_input()
	for peer in players:
		if _bots.has(peer) or peer == local_id:
			continue
		var acks: Dictionary = _acks.get(peer, {})
		var out := {}
		var lost := false
		for id in session.ids():
			var from := int(acks.get(id, -1)) + 1
			var to := session.known(id)
			if from < oldest and to >= oldest:
				lost = true
				from = oldest
			if to >= from:
				out[id] = [from, session.canonical_range(id, from, mini(to, from + RELAY_MAX - 1))]
		_send(peer, "relay", {"ht": session.tick, "e": int(_echo.get(peer, -1)), "f": out})
		if lost:
			_resync(peer)


## Compares players' checksums with the host's own; one that differs gets the
## host's confirmed state.
func _compare_checksums() -> void:
	for peer: int in _checks.keys():
		var c: Dictionary = _checks[peer]
		for t: int in c.keys():
			if session.checksums.has(t):
				if int(session.checksums[t]) != int(c[t]):
					print("[room %s] peer %d out of step at tick %d: resync" % [code, peer, t])
					_resync(peer)
				c.erase(t)
			elif t < session.confirmed_tick() - 64 * Rules.NET_CHECKSUM_EVERY:
				c.erase(t)


func _resync(peer: int) -> void:
	var last := float(_resync_at.get(peer, -1000000))
	if session.tick - last < RESYNC_GAP * Rules.TICK_RATE:
		return
	_resync_at[peer] = session.tick
	_checks.erase(peer)  # its older sums are from before the resync
	resyncs_sent += 1
	var st := session.confirmed_state()
	_send(peer, "resync", {"t": st["t"], "in": st["in"], "s": SimState.to_bytes(st["s"])})


## Scoring, logs and the end of the Match, from confirmed ticks only.
func _on_confirmed(list: Array) -> void:
	for item: Array in list:
		var ev: Dictionary = item[1]
		match String(ev.get("t", "")):
			"hit":
				# A coconut is nobody's hit; a Horn Beam counts once, not once a pulse.
				if not bool(ev.get("twist", false)) and int(ev.get("pulse", 0)) == 0:
					_add_hit(int(ev["by"]), "landed")
					_add_hit(int(ev["to"]), "taken")
			"round_start":
				round_number = int(ev["rn"])
				_hits.clear()
				_log_round_start()
			"round_over":
				_on_round_over(ev)
			"match_over":
				_end_match()
				return


func _log_round_start() -> void:
	print("[room %s] round %d on %s" % [code, session.match_sim.round_number, sim.hazard.arena_id])


func _add_hit(id: int, key: String) -> void:
	var h: Dictionary = _hits.get(id, {})
	h[key] = int(h.get(key, 0)) + 1
	_hits[id] = h


func _on_round_over(ev: Dictionary) -> void:
	var m := session.match_sim
	boss_reached = m.boss_id
	PlaytestLog.append(PlaytestLog.round_record(code, int(ev["rn"]), m.sim, players, _hits))
	if m.golf_fu:
		course_scores = m.course_scores.duplicate()
		course_winners = m.course_winners.duplicate()
	for id in players:
		players[id]["wins"] = int(m.wins.get(id, 0))
	for t in Rules.TEAM_COUNT:
		team_wins[t] = int(m.team_wins[t])
	var w := int(ev["w"])
	if bool(ev["d"]):
		print("[room %s] round %d: draw, replayed" % [code, int(ev["rn"])])
	elif m.teams_on and int(ev["team"]) != Rules.NO_TEAM:
		var t := int(ev["team"])
		print("[room %s] round %d won by Team %s (%d wins)" % [code, int(ev["rn"]), Rules.TEAM_NAMES[t], team_wins[t]])
	elif players.has(w):
		print("[room %s] round %d won by %s (%d wins)" % [code, int(ev["rn"]), players[w]["name"], players[w]["wins"]])
	match_winner = int(ev["mw"])
	if match_winner != NO_ONE and m.teams_on:
		match_team = int(ev["team"])
	broadcast_state()


## A player went back to fighter select (Esc): a host decision, not part of
## the simulation. The Match stops for everyone, no winner; every player drops
## their session on the lobby room_state that follows.
func end_match_early() -> void:
	if not in_match:
		return
	ended_early = true
	rematch.clear()
	match_winner = NO_ONE
	match_team = Rules.NO_TEAM
	in_match = false
	session = null
	_gone.clear()
	broadcast_state()


func _end_match() -> void:
	var winner_name := "nobody"
	if match_team != Rules.NO_TEAM:
		winner_name = "Team %s" % Rules.TEAM_NAMES[match_team]
	elif players.has(match_winner):
		winner_name = String(players[match_winner]["name"])
	var s := session
	print("[room %s] match over, winner: %s (rollbacks %d, deepest %d, stand-ins %d, resyncs %d)" % [
		code, winner_name, s.rollbacks, s.max_depth, stand_ins, resyncs_sent])
	in_match = false
	matches_played += 1
	rematch.clear()
	session = null
	_gone.clear()
	broadcast_state()


func broadcast_state() -> void:
	var list: Array = []
	for id in players:
		var p: Dictionary = players[id]
		var entry := {"id": id, "name": p["name"], "animal": p["animal"], "wins": p["wins"],
			"team": p["team"], "bot": p["bot"]}
		if p.has("level"):
			entry["level"] = p["level"]
		list.append(entry)
	var data := {"code": code, "phase": "match" if in_match else "lobby", "players": list,
		"arena": arena_choice, "twists": twists, "mayhem": mayhem, "teams": teams, "team_wins": team_wins.duplicate(),
		"mode": mode, "stocks": stock_count, "boss": boss_choice, "rung": boss_rung, "boss_reached": boss_reached,
		"hole": hole_choice,
		"played": matches_played, "match_winner": match_winner, "match_team": match_team,
		"rematch": rematch.keys(), "ended_early": ended_early, "host": local_id,
		"training": training, "dummy": dummy}
	if mode == Rules.MODE_GOLF_FU:
		data["course_scores"] = course_scores.duplicate()
		data["course_winners"] = course_winners.duplicate()
	for id in players:
		if not _bots.has(id):
			_send(id, "room_state", data)


func send_error(peer: int, text: String) -> void:
	_send(peer, "error", text)


func _send(peer: int, kind: String, data: Variant) -> void:
	if send.is_valid():
		send.call(peer, kind, data)
		return
	var net := _net()
	if net != null:
		net.call("send_to", peer, kind, data)


## The Net autoload, looked up at run time so a Room also runs without it
## (the rule tests drive a Room under --script, where autoloads are absent).
static func _net() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Net") if tree != null else null


## Player `id`'s snapshot of the host's current simulation (MatchSim.snapshot),
## without its events.
func snapshot_for(id: int) -> Dictionary:
	return session.match_sim.snapshot(id, [])
