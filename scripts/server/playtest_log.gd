class_name PlaytestLog
extends RefCounted
## One JSON line per finished round, written by the server, for balancing the
## roster and arenas after playtest evenings. Summarise a log with
##   python3 tools/balance_report.py <log file>
## The server option --playtest-log PATH changes the file; --playtest-log off
## turns logging off.

const DEFAULT_PATH := "user://playtest_log.jsonl"

static var path: String = DEFAULT_PATH


static func enabled() -> bool:
	return path != "" and path != "off"


## Appends one record. Never fails a round: a write error is only printed.
static func append(record: Dictionary) -> void:
	if not enabled():
		return
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	var f := FileAccess.open(path, mode)
	if f == null:
		printerr("[playtest] cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	f.seek_end()
	f.store_line(JSON.stringify(record))
	f.close()


## The record for a round that just ended. hits: fighter id -> {"landed", "taken"}.
static func round_record(room_code: String, round_number: int, sim: RoundSim, players: Dictionary,
		hits: Dictionary) -> Dictionary:
	var fighters: Array = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var h: Dictionary = hits.get(id, {})
		fighters.append({
			"animal": f.animal,
			"archetype": f.archetype,
			"name": String(players[id]["name"]) if players.has(id) else "",
			"won": not sim.is_draw and sim.winner == id,
			"ringout_at": snappedf(float(sim.ringout_times[id]), 0.01) if sim.ringout_times.has(id) else null,
			"landed": int(h.get("landed", 0)),
			"taken": int(h.get("taken", 0)),
		})
	return {
		"time": Time.get_datetime_string_from_system(true),
		"room": room_code,
		"round": round_number,
		"arena": sim.hazard.arena_id,
		"players": sim.fighters.size(),
		"length": snappedf(sim.fight_time, 0.01),
		"sudden_death": sim.sudden_death,
		"draw": sim.is_draw,
		"twists": Array(sim.twists.history),
		"twist_seed": sim.twists.seed_value,
		"fighters": fighters,
	}
