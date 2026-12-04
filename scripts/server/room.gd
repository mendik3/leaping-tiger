class_name Room
extends RefCounted
## A private space joined with a short code (glossary: Room). Holds the players,
## runs their matches and sends each of them snapshots.

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ"
const NO_ONE := -1


var code: String
var in_match: bool = false
var players: Dictionary = {}  ## peer id -> {"name", "animal", "wins"}, join order
var arena_choice: String = Rules.RANDOM_ARENA  ## an arena id, or Rules.RANDOM_ARENA
var twists: bool = Rules.TWISTS_DEFAULT_ON  ## random happenings mid-round (glossary: Twist)
var sim: RoundSim = null
var round_number: int = 0
var match_winner: int = NO_ONE
var _tick: int = 0
var _over_time: float = 0.0
var _queues: Dictionary = {}  ## peer id -> InputQueue
var _rng := RandomNumberGenerator.new()
var _last_arena: String = ""
var _hits: Dictionary = {}  ## fighter id -> {"landed", "taken"} this round, for PlaytestLog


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
	players[peer] = {"name": clean, "animal": Rules.clean_animal(animal), "wins": 0}
	_queues[peer] = InputQueue.new()
	return ""


func remove_player(peer: int) -> void:
	players.erase(peer)
	_queues.erase(peer)
	if in_match:
		sim.eliminate(peer)
		if players.size() < Rules.MIN_PLAYERS:
			_end_match()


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


## Returns an error message, or "" on success.
func start_match() -> String:
	if in_match:
		return ""
	if players.size() < Rules.MIN_PLAYERS:
		return "Need at least %d players to start" % Rules.MIN_PLAYERS
	for id in players:
		players[id]["wins"] = 0
	in_match = true
	match_winner = NO_ONE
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
		list.append({"id": id, "name": p["name"], "animal": p["animal"], "wins": p["wins"]})
	var data := {"code": code, "phase": "match" if in_match else "lobby", "players": list,
		"arena": arena_choice, "twists": twists}
	for id in players:
		Net.send_room_state(id, data)


func _start_round() -> void:
	round_number += 1
	_over_time = 0.0
	var entries: Array = []
	for id in players:
		entries.append({"id": id, "animal": players[id]["animal"]})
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
	elif players.has(sim.winner):
		var p: Dictionary = players[sim.winner]
		p["wins"] = int(p["wins"]) + 1
		print("[room %s] round %d won by %s (%d wins)" % [code, round_number, p["name"], p["wins"]])
		if int(p["wins"]) >= Rules.WINS_TO_MATCH:
			match_winner = sim.winner
	broadcast_state()


func _end_match() -> void:
	var winner_name := "nobody"
	if players.has(match_winner):
		winner_name = String(players[match_winner]["name"])
	print("[room %s] match over, winner: %s" % [code, winner_name])
	in_match = false
	sim = null
	broadcast_state()


func _send_snapshots() -> void:
	var fighters: Array = []
	for id in sim.fighters:
		fighters.append((sim.fighters[id] as Fighter).to_array())
	var base := {
		"k": _tick, "rn": round_number, "ph": sim.phase, "pt": sim.phase_time,
		"ft": sim.fight_time, "r": sim.arena_radius, "sd": sim.sudden_death,
		"w": sim.winner, "d": sim.is_draw, "mw": match_winner,
		"f": fighters, "ev": sim.events.duplicate(true),
		"a": sim.hazard.arena_id, "hz": sim.hazard.to_array(), "tw": sim.twists.to_array(),
	}
	for id in players:
		var snap := base.duplicate()
		snap["ack"] = (_queues[id] as InputQueue).ack
		Net.send_snapshot(id, snap)
