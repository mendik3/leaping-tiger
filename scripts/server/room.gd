class_name Room
extends RefCounted
## A private space joined with a short code (glossary: Room). Holds the players,
## runs their matches and sends each of them snapshots.

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ"
const NO_ONE := -1


var code: String
var in_match: bool = false
var players: Dictionary = {}  ## fighter id -> {"name", "animal", "wins", "team", "bot"}, join order
var arena_choice: String = Rules.RANDOM_ARENA  ## an arena id, or Rules.RANDOM_ARENA
var twists: bool = Rules.TWISTS_DEFAULT_ON  ## random happenings mid-round (glossary: Twist)
var teams: bool = false  ## Teams mode (glossary: Team): two teams, teammates cannot strike each other
var team_wins: Array[int] = [0, 0]  ## rounds won by each team this match (teams mode)
var match_team: int = Rules.NO_TEAM  ## the team that won the match (teams mode)
var sim: RoundSim = null
var round_number: int = 0
var match_winner: int = NO_ONE
var matches_played: int = 0  ## matches finished in this Room (after one, its players see the Rematch screen)
var ended_early := false  ## the last match was stopped by a player (Room.end_match_early), not won
var rematch: Dictionary = {}  ## player id -> true: the players who voted for a rematch since the last match
var _tick: int = 0
var _over_time: float = 0.0
var _queues: Dictionary = {}  ## peer id -> InputQueue
var _rng := RandomNumberGenerator.new()
var _last_arena: String = ""
var _hits: Dictionary = {}  ## fighter id -> {"landed", "taken"} this round, for PlaytestLog
var _bots: Dictionary = {}  ## bot fighter id -> BotBrain, in the order they were added
var _next_bot_id: int = Rules.BOT_ID_BASE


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
	_queues[peer] = InputQueue.new()
	rematch.clear()  # a new face: everyone agrees again
	return ""


func remove_player(peer: int) -> void:
	players.erase(peer)
	_queues.erase(peer)
	_bots.erase(peer)
	rematch.erase(peer)
	if in_match:
		sim.eliminate(peer)
		if players.size() < Rules.MIN_PLAYERS or (teams and _team_sizes().has(0)):
			_end_match()
	elif not rematch.is_empty() and rematch_ready() and can_start() == "":
		start_match()  # the one who left was all the others were waiting for


## Adds a server-run bot fighter: a random animal nobody has picked yet and a
## name after it. Returns an error message, or "" on success.
func add_bot() -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
	if players.size() >= Rules.MAX_PLAYERS:
		return "Room %s is full" % code
	var free: Array = Rules.ANIMALS.keys()
	for id in players:
		free.erase(String(players[id]["animal"]))
	if free.is_empty():
		free = Rules.ANIMALS.keys()
	var animal := String(free[_rng.randi_range(0, free.size() - 1)])
	var id := _next_bot_id
	_next_bot_id -= 1
	players[id] = {"name": "%s (bot)" % Rules.title_of(animal), "animal": animal, "wins": 0,
		"team": _smaller_team(), "bot": true}
	_bots[id] = BotBrain.new(_rng.randi() | 1)
	broadcast_state()
	return ""


## Removes the most recently added bot. Returns an error message, or "".
func remove_bot() -> String:
	if in_match:
		return "Room %s is in the middle of a match" % code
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
	arena_choice = Rules.clean_arena_choice(arena)
	broadcast_state()


func set_twists(on: bool) -> void:
	if in_match:
		return
	twists = on
	broadcast_state()


## Teams mode on or off. Turning it on deals everyone out to the two teams in
## join order, so the teams start as even as they can be.
func set_teams(on: bool) -> void:
	if in_match:
		return
	teams = on
	if on:
		var i := 0
		for id in players:
			players[id]["team"] = i % Rules.TEAM_COUNT
			i += 1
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
	if players.size() < Rules.MIN_PLAYERS:
		return "Need at least %d players to start" % Rules.MIN_PLAYERS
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
	for id in players:
		players[id]["wins"] = 0
	team_wins = [0, 0]
	in_match = true
	match_winner = NO_ONE
	match_team = Rules.NO_TEAM
	round_number = 0
	print("[room %s] match started with %d players" % [code, players.size()])
	_start_round()
	broadcast_state()
	return ""


func receive_inputs(peer: int, frames: Array) -> void:
	if not _queues.has(peer):
		return
	var q: InputQueue = _queues[peer]
	for a in frames.slice(0, 8):
		if a is Array:
			var f := InputFrame.from_array(a)
			if f != null:
				q.push(f)


func tick() -> void:
	if not in_match:
		return
	_tick += 1
	var inputs := {}
	for id in players:
		if _bots.has(id):
			inputs[id] = (_bots[id] as BotBrain).think_in_sim(sim, id)
		else:
			inputs[id] = (_queues[id] as InputQueue).pop()
	var was_over := sim.phase == RoundSim.Phase.OVER
	sim.step(inputs)
	_count_hits()
	if sim.phase == RoundSim.Phase.OVER:
		if not was_over:
			_on_round_over()
		_over_time += Rules.DT
		var wait := Rules.MATCH_OVER_TIME if match_winner != NO_ONE else Rules.ROUND_OVER_TIME
		if _over_time >= wait:
			if match_winner != NO_ONE:
				_end_match()
				return
			_start_round()
	_send_snapshots()


func broadcast_state() -> void:
	var list: Array = []
	for id in players:
		var p: Dictionary = players[id]
		list.append({"id": id, "name": p["name"], "animal": p["animal"], "wins": p["wins"],
			"team": p["team"], "bot": p["bot"]})
	var data := {"code": code, "phase": "match" if in_match else "lobby", "players": list,
		"arena": arena_choice, "twists": twists, "teams": teams, "team_wins": team_wins.duplicate(),
		"played": matches_played, "match_winner": match_winner, "match_team": match_team,
		"rematch": rematch.keys(), "ended_early": ended_early}
	var net := _net()
	for id in players:
		if not _bots.has(id) and net != null:
			net.call("send_room_state", id, data)


func _start_round() -> void:
	round_number += 1
	_over_time = 0.0
	var entries: Array = []
	for id in players:
		var e := {"id": id, "animal": players[id]["animal"]}
		if teams:
			e["team"] = int(players[id]["team"])
		entries.append(e)
	if teams:
		# Teammates spawn side by side, facing the other team across the arena.
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["team"]) < int(b["team"]))
	sim = RoundSim.new()
	sim.setup(entries, _pick_arena())
	sim.twists.enabled = twists
	sim.twists.seed_with(_rng.randi())
	_hits.clear()
	print("[room %s] round %d on %s" % [code, round_number, sim.hazard.arena_id])


## The chosen arena, or with "random" any arena but the last one played.
func _pick_arena() -> String:
	var arena := arena_choice
	if arena == Rules.RANDOM_ARENA:
		var pool: Array = Rules.ARENAS.keys()
		if pool.size() > 1:
			pool.erase(_last_arena)
		arena = String(pool[_rng.randi_range(0, pool.size() - 1)])
	_last_arena = arena
	return arena


func _count_hits() -> void:
	for ev: Dictionary in sim.events:
		if String(ev.get("t", "")) != "hit" or bool(ev.get("twist", false)):
			continue  # a coconut is nobody's hit
		_add_hit(int(ev["by"]), "landed")
		_add_hit(int(ev["to"]), "taken")


func _add_hit(id: int, key: String) -> void:
	var h: Dictionary = _hits.get(id, {})
	h[key] = int(h.get(key, 0)) + 1
	_hits[id] = h


func _on_round_over() -> void:
	PlaytestLog.append(PlaytestLog.round_record(code, round_number, sim, players, _hits))
	if sim.is_draw:
		print("[room %s] round %d: draw, replayed" % [code, round_number])
	elif teams and sim.winner_team != Rules.NO_TEAM:
		# A team's round: every member's "wins" shows the team's score.
		var t := sim.winner_team
		team_wins[t] += 1
		for id in players:
			if int(players[id]["team"]) == t:
				players[id]["wins"] = team_wins[t]
		print("[room %s] round %d won by Team %s (%d wins)" % [code, round_number, Rules.TEAM_NAMES[t], team_wins[t]])
		if team_wins[t] >= Rules.WINS_TO_MATCH:
			match_winner = sim.winner
			match_team = t
	elif players.has(sim.winner):
		var p: Dictionary = players[sim.winner]
		p["wins"] = int(p["wins"]) + 1
		print("[room %s] round %d won by %s (%d wins)" % [code, round_number, p["name"], p["wins"]])
		if int(p["wins"]) >= Rules.WINS_TO_MATCH:
			match_winner = sim.winner
	broadcast_state()


## A player went back to fighter select: the match stops, no winner.
func end_match_early() -> void:
	ended_early = true
	rematch.clear()
	match_winner = NO_ONE
	match_team = Rules.NO_TEAM
	in_match = false
	sim = null
	broadcast_state()


func _end_match() -> void:
	var winner_name := "nobody"
	if match_team != Rules.NO_TEAM:
		winner_name = "Team %s" % Rules.TEAM_NAMES[match_team]
	elif players.has(match_winner):
		winner_name = String(players[match_winner]["name"])
	print("[room %s] match over, winner: %s" % [code, winner_name])
	in_match = false
	matches_played += 1
	rematch.clear()
	sim = null
	broadcast_state()


## The Net autoload, looked up at run time so a Room also runs without it
## (the rule tests drive a Room under --script, where autoloads are absent).
static func _net() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Net") if tree != null else null


func _send_snapshots() -> void:
	var base := _snapshot_base()
	var net := _net()
	for id in players:
		if _bots.has(id):
			continue
		var snap := snapshot_for(id, base)
		snap["ack"] = (_queues[id] as InputQueue).ack
		if net != null:
			net.call("send_snapshot", id, snap)


## What every player's snapshot of this tick shares.
func _snapshot_base() -> Dictionary:
	var fighters: Array = []
	for id in sim.fighters:
		fighters.append((sim.fighters[id] as Fighter).to_array())
	var base := {
		"k": _tick, "rn": round_number, "ph": sim.phase, "pt": sim.phase_time,
		"ft": sim.fight_time, "r": sim.arena_radius, "sd": sim.sudden_death,
		"w": sim.winner, "d": sim.is_draw, "mw": match_winner,
		"f": fighters, "ev": sim.events.duplicate(true),
		"a": sim.hazard.arena_id, "hz": sim.hazard.to_array(), "tw": sim.twists.to_array(),
		"wt": sim.winner_team, "mt": match_team, "cl": sim.clones_to_array(),
		"ch": sim.cheese_to_array(),
	}
	if not sim.hazard.puddles.is_empty():
		base["pd"] = sim.hazard.puddles_to_packed()  # Monsoon Trumpet's rain puddles, for prediction
	return base


## Player `id`'s snapshot (without its ack). A Monkey vanished in its Hair
## Clone is not shown where it is to its opponents (ADR 0008), so while one is
## hidden each player gets its own fighter list.
func snapshot_for(id: int, base: Dictionary = {}) -> Dictionary:
	var snap := (base if not base.is_empty() else _snapshot_base()).duplicate()
	for fid in sim.fighters:
		if (sim.fighters[fid] as Fighter).is_hidden():
			snap["f"] = sim.fighters_seen_by(id)
			break
	return snap
