class_name ClientLink
extends RefCounted
## A joined player's side of a rollback Match (ADR 0011), with no networking
## of its own: Net (or a test's lag simulator) hands it the host's packets and
## sends what it gives `send`. Each physics tick it records the player's
## input, steps its RollbackSession (one tick, or none or two to keep in time
## with the host), and sends the host its inputs and its checksums.

## How strongly one clock reading moves the estimate of the host's clock.
const SYNC_EASE := 0.1
## Ahead or behind the host by more than this (ticks): wait a tick or run two.
const SYNC_SLACK := 1.5
## The most ticks run in one physics tick while catching up (at the start).
const CATCH_UP_MAX := 4
## Inputs sent again in each packet, at most, until the host has them.
const SEND_MAX := 32

var session: RollbackSession
var my_id: int = 0
## Ticks between reading an input and simulating it: Rules.NET_INPUT_DELAY,
## raised toward NET_INPUT_DELAY_MAX on a long round trip (adapt_delay).
var input_delay: int = Rules.NET_INPUT_DELAY
var adapt_delay: bool = true
## send.call(kind, data) to the host: kind "inputs" (unreliable) or "checksum" (reliable).
var send: Callable = Callable()
## Ticks a packet takes there and back (smoothed); -1 until measured.
var rtt: float = -1.0
## How far this peer runs ahead of the host's clock (smoothed, ticks).
var skew: float = 0.0
var ticks_run: int = 0
var ticks_waited: int = 0

## Milliseconds of game time, for measuring the round trip (wall clock times
## Engine.time_scale; a test puts its lag simulator's clock here).
var clock: Callable = func() -> float: return Time.get_ticks_msec() * Engine.time_scale

var _input: int = InputFrame.NEUTRAL  ## the player's latest input, packed
var _latch: int = 0  ## buttons pressed on physics ticks that recorded no input
var _sent_at: Dictionary = {}  ## our tick -> clock() when a packet first went out with it
var _next_input: int = 0  ## the first tick without a recorded own input
var _own: Dictionary = {}  ## tick -> own packed input, until the host has it
var _checked: int = -1  ## the last tick whose checksum was sent
var _synced: bool = false
var _min_delay: int = Rules.NET_INPUT_DELAY
var _delay_votes: int = 0  ## ticks in a row the round trip asked for another delay


func _init(m: MatchSim, id: int, delay: int = Rules.NET_INPUT_DELAY) -> void:
	session = RollbackSession.new(m)
	my_id = id
	input_delay = delay
	_min_delay = delay
	_next_input = session.tick


## The player's input now (InputFrame).
func set_input(f: InputFrame) -> void:
	_input = f.pack()


## One physics tick.
func physics_tick() -> void:
	var n := _ticks_to_run()
	var ran := 0
	for i in n:
		_record_input(session.tick + input_delay)
		if not session.advance():
			break
		ran += 1
	if ran == 0:
		session.catch_up()
		ticks_waited += 1
	if n == 0:
		_latch |= _input & (0x0F | InputFrame.DRIBBLE_BIT)  # a press on a tick that is skipped still counts
	ticks_run += ran
	_adapt_delay()
	_send_inputs()
	_send_checksums()


func _ticks_to_run() -> int:
	if not _synced:
		return 1
	if skew < -SYNC_SLACK:
		var n := clampi(int(-skew), 2, CATCH_UP_MAX)
		skew += n - 1
		return n
	if skew > SYNC_SLACK:
		skew -= 1.0
		return 0
	return 1


## About half the round trip, less a tick, between _min_delay and
## Rules.NET_INPUT_DELAY_MAX; changed one tick at a time after a second of
## asking for it. Safe either way: inputs are recorded for every tick up to
## the furthest one reached, and a shorter delay just starts later.
func _adapt_delay() -> void:
	if not adapt_delay or rtt < 0.0:
		return
	var want := clampi(ceili(rtt * 0.5) - 1, _min_delay, maxi(_min_delay, Rules.NET_INPUT_DELAY_MAX))
	if want == input_delay:
		_delay_votes = 0
		return
	_delay_votes += 1
	if _delay_votes >= Rules.TICK_RATE:
		input_delay += signi(want - input_delay)
		_delay_votes = 0


func _record_input(upto: int) -> void:
	if not session.ids().has(my_id):
		return
	while _next_input <= upto:
		var v := _input | _latch
		_latch = 0
		_own[_next_input] = v
		session.add_local(my_id, _next_input, v)
		_next_input += 1


func _send_inputs() -> void:
	if not send.is_valid():
		return
	var have := session.known(my_id)
	for t: int in _own.keys():
		if t <= have:
			_own.erase(t)
	var from := maxi(have + 1, _next_input - SEND_MAX)
	var frames := PackedInt64Array()
	for t in range(from, _next_input):
		frames.append(int(_own.get(t, _input)))
	var acks := {}
	for id in session.ids():
		acks[id] = session.known(id)
	if not _sent_at.has(session.tick):
		_sent_at[session.tick] = float(clock.call())
	send.call("inputs", {"ct": session.tick, "s": from, "f": frames, "a": acks})


func _send_checksums() -> void:
	if not send.is_valid():
		return
	for t: int in session.checksums:
		if t > _checked:
			send.call("checksum", [t, int(session.checksums[t])])
			_checked = t


## The host's relay packet: {"ht": its tick, "e": our tick it last heard
## from us, "f": {fighter id: [first tick, PackedInt64Array]}}.
func receive_relay(data: Dictionary) -> void:
	var f: Variant = data.get("f", {})
	if f is Dictionary:
		for id: Variant in f:
			var entry: Variant = f[id]
			if typeof(id) != TYPE_INT or not (entry is Array) or (entry as Array).size() < 2:
				continue
			var from := int(entry[0])
			var vals: Variant = entry[1]
			if not (vals is PackedInt64Array):
				continue
			var list: PackedInt64Array = vals
			for i in list.size():
				session.add_canonical(int(id), from + i, list[i])
	var echo := int(data.get("e", -1))
	if _sent_at.has(echo):
		# Measured in time, not in our ticks (which stall and catch up).
		var sample := (float(clock.call()) - float(_sent_at[echo])) / (Rules.DT * 1000.0)
		rtt = sample if rtt < 0.0 else lerpf(rtt, sample, SYNC_EASE)
		for k: int in _sent_at.keys():
			if k < echo:
				_sent_at.erase(k)
	var host_now := float(int(data.get("ht", 0))) + maxf(rtt, 0.0) * 0.5
	var ahead := float(session.tick) - host_now
	if not _synced:
		_synced = true
		skew = ahead
	else:
		skew = lerpf(skew, ahead, SYNC_EASE)


## The host's state after we drifted out of step (Room._resync).
func receive_resync(data: Dictionary) -> void:
	var st := SimState.from_bytes(data["s"])
	if st.is_empty():
		return
	session.load_state({"t": int(data["t"]), "s": st, "in": data.get("in", {})})
	_checked = maxi(_checked, int(data["t"]) - 1)
	if _next_input < session.tick:
		_next_input = session.tick
