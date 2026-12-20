class_name RollbackSession
extends RefCounted
## Rollback netcode for one Match (ADR 0011), with no networking of its own:
## every peer (the host too) runs one, feeds it inputs as they arrive and
## steps it once per tick.
##
## Inputs are packed ints (InputFrame.pack) per fighter per tick. A fighter's
## input for a tick is "canonical" once the host has decided it (its player's
## real input, or the host's stand-in for one that came too late); until then
## the session predicts it: the peer's own input if it has it (add_local),
## else a repeat of that fighter's last canonical input. When a canonical
## input differs from what was simulated, the session restores the state
## saved at that tick and simulates forward again (rollback).
##
## Tick numbering: the input for tick t moves the state from "start of t" to
## "start of t + 1". `tick` is the next tick to simulate.
##
## Events: each tick's MatchSim.events are kept. take_ui_events() hands out
## the ones to show (sounds, effects, banners), each once even when rollback
## simulates its tick again; the decisive ones (CONFIRMED_ONLY: Ring-outs,
## Round and Match results) only once their tick is confirmed.
## take_confirmed_events() hands out every event of each confirmed tick, once,
## for scoring and logs on the host.

## Events shown only once their tick is confirmed: getting them wrong would
## show a Ring-out or a result that did not happen (a Gongball gong, or its
## Golden gong, included). Boss Rush's own results too: the Boss Defeated, the team beaten,
## the Giant AI's Taunts (they gloat over Ring-outs and results), and a Boss's
## Crumbling rim (a rolled-back phase would warn of a shrink that never comes).
const CONFIRMED_ONLY := ["ringout", "win", "draw", "round_over", "match_over", "left", "gong_goal", "sudden_death",
		"boss_defeated", "boss_win", "ai_taunt", "ai_shutdown", "boss_floor", "boar_rage",
		"octopus_rage", "octopus_defeated", "octopus_taunt", "octopus_back_nine",
		"nian_rage", "nian_collapse", "nian_eye", "golf_fu_dunk", "golf_fu_return", "golf_fu_skip",
		"golf_fu_traps_catch", "golf_fu_traps_drop", "golf_fu_mouths_swallow", "golf_fu_mouths_spit"]
## Whether an event is shown only once its tick is confirmed: those in
## CONFIRMED_ONLY, and any that moves a ball somewhere else ("reloc": true)
## or hides it ("hides": true), whichever gimmick family sends it.
static func confirmed_only(ev: Dictionary) -> bool:
	return String(ev.get("t", "")) in CONFIRMED_ONLY or bool(ev.get("reloc", false)) or bool(ev.get("hides", false))


## A re-simulated event this many ticks from one already shown is the same one.
const EVENT_SLACK := 3
## Ticks of canonical inputs kept behind the confirmed tick, for the host to
## send again to a peer that missed them.
const KEEP_INPUTS := 4 * Rules.TICK_RATE

var match_sim: MatchSim
var tick: int = 0
## How many ticks the session may run ahead of its confirmed tick before it
## waits (advance() returns false): the rollback window.
var max_prediction: int = Rules.NET_ROLLBACK_WINDOW
## Every Rules.NET_CHECKSUM_EVERY confirmed ticks, the checksum of the state
## after that tick: tick -> int (SimState.checksum).
var checksums: Dictionary = {}

# Counters, for tests and the measurements in ADR 0011.
var rollbacks: int = 0
var resim_ticks: int = 0
var max_depth: int = 0
var stalls: int = 0
var resyncs: int = 0

var _ids: Array[int] = []
var _index: Dictionary = {}  ## fighter id -> its place in _ids
var _canon: Dictionary = {}  ## id -> {tick: packed}
var _local: Dictionary = {}  ## id -> {tick: packed}: this peer's own inputs, before the host confirms them
var _known: Dictionary = {}  ## id -> the last tick up to which every canonical input is in
var _last: Dictionary = {}   ## id -> its canonical input at _known (what prediction repeats)
var _used: Dictionary = {}   ## tick -> PackedInt64Array: the inputs simulated, in _ids order
var _states: Dictionary = {}  ## tick -> SimState.capture() at the start of that tick
var _events: Dictionary = {}  ## tick -> MatchSim.events of the latest simulation of it
var _rollback_to: int = -1   ## the earliest tick simulated with a wrong input, or -1
var _confirmed: int = -1     ## every tick up to this one is simulated with canonical inputs, events handed out
var _floor: int = 0          ## inputs before this tick are no longer needed (after a resync)
var _ui: Array = []          ## events waiting for take_ui_events()
var _shown: Dictionary = {}  ## "key|tick" -> true: events already handed to the UI
var _shown_at: Dictionary = {}  ## tick -> [keys], to forget old ones
var _done: Array = []        ## [tick, event] waiting for take_confirmed_events()


func _init(m: MatchSim) -> void:
	match_sim = m
	tick = m.tick
	_ids = m.ids()
	for i in _ids.size():
		var id := _ids[i]
		_index[id] = i
		_canon[id] = {}
		_local[id] = {}
		_known[id] = tick - 1
		_last[id] = InputFrame.NEUTRAL
	_confirmed = tick - 1
	_floor = tick
	_queue_ui(tick - 1, m.events)  # the first Round's start


func ids() -> Array[int]:
	return _ids


## The last tick up to which every input is canonical (all fighters).
func confirmed_input_tick() -> int:
	var c := tick + 1000000
	for id in _ids:
		c = mini(c, int(_known[id]))
	return c if not _ids.is_empty() else tick - 1


## The last tick that is simulated with canonical inputs only.
func confirmed_tick() -> int:
	return _confirmed


## The last tick up to which fighter id's canonical inputs are all in.
func known(id: int) -> int:
	return int(_known.get(id, -1))


## Fighter id's canonical input at its known() tick: what prediction repeats.
func last_value(id: int) -> int:
	return int(_last.get(id, 0))


## Fighter id's canonical input for tick t, or -1 if there is none (yet).
func canonical(id: int, t: int) -> int:
	return int((_canon[id] as Dictionary).get(t, -1)) if _canon.has(id) else -1


## Fighter id's canonical inputs for ticks from..to (all known), for sending.
func canonical_range(id: int, from: int, to: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	var c: Dictionary = _canon[id]
	for t in range(from, to + 1):
		out.append(int(c.get(t, InputFrame.NEUTRAL)))
	return out


## The oldest tick whose canonical inputs are still kept.
func oldest_input() -> int:
	return maxi(_floor, _confirmed - KEEP_INPUTS)


## The host's (or a peer's own) decided input of fighter id for tick t.
## Returns whether it was new. A tick already simulated with a different
## input is rolled back to on the next advance().
func add_canonical(id: int, t: int, v: int) -> bool:
	if t < _floor or not _canon.has(id):
		return false
	var c: Dictionary = _canon[id]
	if c.has(t) or t <= int(_known[id]):
		return false
	c[t] = v
	if t == int(_known[id]) + 1:
		var k := t
		while c.has(k + 1):
			k += 1
		_known[id] = k
		_last[id] = int(c[k])
	if t < tick:
		var used: PackedInt64Array = _used.get(t, PackedInt64Array())
		if used.is_empty() or used[int(_index[id])] != v:
			_rollback_to = t if _rollback_to < 0 else mini(_rollback_to, t)
	return true


## This peer's own input for fighter id at tick t (a tick still to come),
## simulated until the host's canonical one arrives.
func add_local(id: int, t: int, v: int) -> void:
	if _local.has(id) and t >= tick:
		(_local[id] as Dictionary)[t] = v


## The input fighter id is simulated with at tick t: canonical, else this
## peer's own, else a repeat of its last canonical one.
func input_value(id: int, t: int) -> int:
	var c: Dictionary = _canon[id]
	if c.has(t):
		return int(c[t])
	var l: Dictionary = _local[id]
	if l.has(t):
		return int(l[t])
	return int(_last[id])


## Simulates one more tick, first rolling back if a wrong prediction came to
## light. Returns false if it waited instead: it is max_prediction ticks past
## the confirmed tick (a peer's inputs are late).
func advance() -> bool:
	_roll_back()
	if tick - confirmed_input_tick() > max_prediction:
		stalls += 1
		return false
	_step()
	_confirm()
	return true


## Rolls back now if needed (advance() does this too). For a peer that waits
## but wants corrections shown.
func catch_up() -> void:
	_roll_back()
	_confirm()


func _roll_back() -> void:
	if _rollback_to < 0:
		return
	var from := _rollback_to
	_rollback_to = -1
	if from >= tick:
		return
	var st: Variant = _states.get(from)
	if st == null:
		push_warning("rollback: no saved state at tick %d (now %d)" % [from, tick])
		return
	var to := tick
	SimState.restore_into(match_sim, st)
	tick = from
	rollbacks += 1
	resim_ticks += to - from
	max_depth = maxi(max_depth, to - from)
	while tick < to:
		_step()


func _step() -> void:
	var t := tick
	if t > _confirmed:
		_states[t] = SimState.capture(match_sim)  # a tick that may be rolled back to
	var used := PackedInt64Array()
	used.resize(_ids.size())
	var frames := {}
	for i in _ids.size():
		var id := _ids[i]
		var v := input_value(id, t)
		used[i] = v
		frames[id] = InputFrame.unpack(v)
	_used[t] = used
	match_sim.step(frames)
	_events[t] = match_sim.events
	_queue_ui(t, match_sim.events)
	tick = t + 1


## Hands out the events of newly confirmed ticks, takes their checksums and
## forgets what is no longer needed.
func _confirm() -> void:
	if _rollback_to >= 0 and _rollback_to < tick:
		return  # a wrong prediction is still in the simulation
	var upto := mini(confirmed_input_tick(), tick - 1)
	while _confirmed < upto:
		var t := _confirmed + 1
		var seen := {}
		for ev: Dictionary in _events.get(t, []):
			_done.append([t, ev])
			var key := _key(ev, seen)
			if confirmed_only(ev):
				_show(t, ev, key)
		if t % Rules.NET_CHECKSUM_EVERY == 0:
			var st: Variant = _states.get(t + 1) if t + 1 < tick else SimState.capture(match_sim)
			if st != null:
				checksums[t] = SimState.checksum(st)
		_confirmed = t
	_forget()


func _forget() -> void:
	for t: int in _states.keys():
		if t <= _confirmed:
			_states.erase(t)
	for t: int in _used.keys():
		if t <= _confirmed:
			_used.erase(t)
			_events.erase(t)
	var old := _confirmed - KEEP_INPUTS
	for id in _ids:
		var c: Dictionary = _canon[id]
		if c.size() > KEEP_INPUTS * 2:
			for t: int in c.keys():
				if t < old:
					c.erase(t)
		var l: Dictionary = _local[id]
		for t: int in l.keys():
			if t <= _confirmed:
				l.erase(t)
	for t: int in _shown_at.keys():
		if t < _confirmed - 4 * EVENT_SLACK:
			for k: String in _shown_at[t]:
				_shown.erase(k)
			_shown_at.erase(t)
	while checksums.size() > 64:
		checksums.erase(checksums.keys().min())


# --- Events -------------------------------------------------------------------

func _queue_ui(t: int, events: Array) -> void:
	var seen := {}
	for ev: Dictionary in events:
		var key := _key(ev, seen)
		if not confirmed_only(ev):
			_show(t, ev, key)


## Who did what to whom, and which of its kind it is in its tick (two coconuts
## hitting the same fighter in one tick are two events).
func _key(ev: Dictionary, seen: Dictionary) -> String:
	var key := "%s|%s|%s|%s|%s|%s" % [ev.get("t", ""), ev.get("id", ""), ev.get("by", ""), ev.get("to", ""),
		ev.get("k", ""), ev.get("n", "")]
	var n := int(seen.get(key, 0))
	seen[key] = n + 1
	return "%s#%d" % [key, n]


func _show(t: int, ev: Dictionary, key: String) -> void:
	for dt in range(-EVENT_SLACK, EVENT_SLACK + 1):
		if _shown.has("%s|%d" % [key, t + dt]):
			return
	var k := "%s|%d" % [key, t]
	_shown[k] = true
	var list: Array = _shown_at.get(t, [])
	list.append(k)
	_shown_at[t] = list
	_ui.append(ev)


## The events to show now (each once), oldest first.
func take_ui_events() -> Array:
	var out := _ui
	_ui = []
	return out


## [[tick, event], ...] of every newly confirmed tick, each once.
func take_confirmed_events() -> Array:
	var out := _done
	_done = []
	return out


## The snapshot the client draws (MatchSim.snapshot) of the current, predicted
## state, with the events to show since the last one.
func snapshot(viewer: int) -> Dictionary:
	return match_sim.snapshot(viewer, take_ui_events())


# --- Resync -------------------------------------------------------------------

## The host's word for a peer that drifted out of step: the state at the start
## of the tick after the confirmed one, and every fighter's canonical input at
## the confirmed tick (what prediction repeats from there).
func confirmed_state() -> Dictionary:
	var t := _confirmed + 1
	var st: Variant = _states.get(t) if t < tick else SimState.capture(match_sim)
	if st == null:
		st = SimState.capture(match_sim)
		t = tick
	var last := {}
	for id in _ids:
		last[id] = int((_canon[id] as Dictionary).get(t - 1, _last[id]))
	return {"t": t, "s": st, "in": last}


## Takes confirmed_state() from the host: the simulation continues from it,
## re-simulating up to the current tick with the inputs known.
func load_state(data: Dictionary) -> void:
	var t := int(data["t"])
	var st: Array = data["s"]
	var last: Dictionary = data.get("in", {})
	resyncs += 1
	_floor = t
	for id in _ids:
		if int(_known[id]) < t - 1:
			_known[id] = t - 1
			_last[id] = int(last.get(id, _last[id]))
			var c: Dictionary = _canon[id]
			var k := t - 1
			while c.has(k + 1):
				k += 1
			_known[id] = k
			if k >= t:
				_last[id] = int(c[k])
	_confirmed = maxi(_confirmed, t - 1)
	checksums.clear()
	_states.clear()
	_states[t] = st
	if t >= tick:
		SimState.restore_into(match_sim, st)
		tick = t
		_rollback_to = -1
	else:
		_rollback_to = t
	_roll_back()
	_confirm()
