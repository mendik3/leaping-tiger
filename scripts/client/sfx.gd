class_name Sfx
extends Node
## Plays the sound effects in assets/audio/sfx/ and the voices in
## assets/audio/voice/ (see docs/audio.md) on a small pool of players, so
## sounds overlap instead of cutting each other off. Client only.
##
## Sound effects play on the "SFX" audio bus and voices on "Voice", so the
## settings' volume sliders reach them (GameSettings).
##
## Voice lines (the Giant AI's speech and Taunts) play one at a time on a
## player of their own (play_voice_line()): a line never cuts into the one
## still being spoken. While one plays, the SFX and Music buses duck under it
## (DUCK_DB), and the Voice bus is lifted VOICE_BOOST_DB over a limiter, so
## the words stay clear over a fight.

const DIRS: Array[String] = ["res://assets/audio/sfx/%s.wav", "res://assets/audio/voice/%s.wav"]
const DIR_BUSES: Array[StringName] = [&"SFX", &"Voice"]  ## the bus of each of DIRS
const VOICES := 16

## Hit notes: each Swing a Fighter lands plucks the next note up the key's
## pentatonic (hit_note_0 = D4 .. hit_note_10 = D6), so a run of hits climbs.
## Pure presentation, kept here in the client.
const HIT_NOTES := 11
const HIT_RUN_RESET := 2.0  ## seconds without landing a hit before the run starts again at the bottom
const HIT_NOTE_DB := -6.0   ## under the hit's impact body
const HIT_GLISS_DB := -5.0
const LOOP_FADE := 0.15  ## seconds a looping sound takes to fade out when its time is up
const VOICE_BOOST_DB := 6.0  ## the Voice bus lifted over the rest (a limiter keeps it from clipping)
const DUCK_DB := -9.0  ## the SFX and Music buses while a voice line plays
const DUCK_BUSES: Array[StringName] = [&"SFX", &"Music"]
const DUCK_SPEED := 30.0  ## dB a second the duck moves toward its target

var _streams: Dictionary = {}  ## name -> AudioStream, loaded on first use
var _buses: Dictionary = {}  ## name -> the bus it plays on
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _hit_runs: Dictionary = {}  ## attacker id -> {"n": note index, "k": tick of the last hit, "rn": round}
var _loops: Dictionary = {}  ## sound -> {"p": its own player, "left": seconds still to play, "db": its level}
var _line: AudioStreamPlayer  ## the voice line player: one line at a time
var _line_queue: Array[String] = []  ## lines waiting for the one being spoken to finish
var _ducks: Array[AudioEffectAmplify] = []  ## one on each of DUCK_BUSES
var _duck := 0.0  ## dB the ducks are at now


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_line = AudioStreamPlayer.new()
	_line.bus = &"Voice"
	add_child(_line)
	_setup_buses()


## Lifts the Voice bus (with a limiter so it can't clip) and puts a duck on
## the SFX and Music buses; each only once, however many Sfx nodes there are.
func _setup_buses() -> void:
	var voice := AudioServer.get_bus_index(&"Voice")
	if voice >= 0 and not _bus_has(voice, "VoiceBoost"):
		var boost := AudioEffectAmplify.new()
		boost.resource_name = "VoiceBoost"
		boost.volume_db = VOICE_BOOST_DB
		AudioServer.add_bus_effect(voice, boost)
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(voice, limiter)
	for bus: StringName in DUCK_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		var found: AudioEffectAmplify = null
		for e in AudioServer.get_bus_effect_count(idx):
			var fx := AudioServer.get_bus_effect(idx, e)
			if fx.resource_name == "VoiceDuck":
				found = fx as AudioEffectAmplify
		if found == null:
			found = AudioEffectAmplify.new()
			found.resource_name = "VoiceDuck"
			AudioServer.add_bus_effect(idx, found)
		found.volume_db = 0.0
		_ducks.append(found)


func _bus_has(idx: int, effect_name: String) -> bool:
	for e in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, e).resource_name == effect_name:
			return true
	return false


## Whether a voice line is being spoken or waiting its turn.
func voice_line_busy() -> bool:
	return (_line != null and _line.playing) or not _line_queue.is_empty()


## Speaks a voice line on its own player, never over another. If one is
## being spoken: with `wait` it is queued to follow it, otherwise it is not
## played. Returns whether it plays or waits (false for a missing file too).
func play_voice_line(sound: String, wait := false) -> bool:
	if _line == null or _stream(sound) == null:
		return false
	if voice_line_busy():
		if not wait:
			return false
		_line_queue.append(sound)
		return true
	_line.stream = _stream(sound)
	_line.play()
	return true


## Stops the voice line being spoken and forgets the waiting ones.
func stop_voice_lines() -> void:
	_line_queue.clear()
	if _line != null:
		_line.stop()


## Whether a sound of this name exists.
func has(sound: String) -> bool:
	return _stream(sound) != null


## How long a sound lasts, in seconds (0 for a missing file).
func length(sound: String) -> float:
	var stream := _stream(sound)
	return stream.get_length() if stream != null else 0.0


## Plays one sound, from `from` seconds into it. A name without a file is ignored.
func play(sound: String, volume_db := 0.0, pitch := 1.0, from := 0.0) -> void:
	if _players.is_empty():
		return
	var stream := _stream(sound)
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.bus = _buses.get(sound, &"SFX")
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play(from)


## Plays a looping sound (its file imported with loop_mode Forward) on a
## player of its own for `seconds`, then fades it out over LOOP_FADE. Calling
## it again while it plays sets its time left and level anew, so a caller can
## keep it going with short calls every frame. A name without a file is ignored.
func play_loop(sound: String, seconds: float, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _stream(sound)
	if stream == null:
		return
	var loop: Dictionary = _loops.get(sound, {})
	if loop.is_empty():
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = _buses.get(sound, &"SFX")
		add_child(p)
		loop = {"p": p}
		_loops[sound] = loop
	var player: AudioStreamPlayer = loop["p"]
	loop["left"] = seconds
	loop["db"] = volume_db
	player.volume_db = volume_db
	player.pitch_scale = pitch
	if not player.playing:
		player.play()


## Fades a looping sound out now (nothing if it is not playing).
func stop_loop(sound: String) -> void:
	if _loops.has(sound):
		_loops[sound]["left"] = minf(float(_loops[sound]["left"]), 0.0)


func _process(delta: float) -> void:
	if _line != null and not _line.playing and not _line_queue.is_empty():
		_line.stream = _stream(_line_queue.pop_front())
		_line.play()
	var want := DUCK_DB if voice_line_busy() else 0.0
	_duck = move_toward(_duck, want, DUCK_SPEED * delta)
	for duck in _ducks:
		duck.volume_db = _duck
	for sound: String in _loops:
		var loop: Dictionary = _loops[sound]
		var player: AudioStreamPlayer = loop["p"]
		if not player.playing:
			continue
		loop["left"] = float(loop["left"]) - delta
		if float(loop["left"]) <= -LOOP_FADE:
			player.stop()
		elif float(loop["left"]) < 0.0:
			player.volume_db = float(loop["db"]) + linear_to_db(1.0 + float(loop["left"]) / LOOP_FADE)


## The tonal layer of a landed hit: the attacker's next note up the scale, a
## guzheng pluck, or for a big hit (a spin or a Signature) a pipa strum and a
## guzheng glissando up to it. The run steps up once per hit and stays on the
## top note; it starts again at the bottom after HIT_RUN_RESET seconds without
## a hit or in a new Round. Several hits by one attacker on the same tick (a
## spin catching two Fighters) share one note.
func play_hit_note(attacker: int, round_no: int, tick: int, big: bool) -> void:
	var run: Dictionary = _hit_runs.get(attacker, {})
	var n := 0
	if not run.is_empty() and int(run["rn"]) == round_no \
			and float(tick - int(run["k"])) * Rules.DT <= HIT_RUN_RESET:
		if tick == int(run["k"]):
			return
		n = mini(int(run["n"]) + 1, HIT_NOTES - 1)
	_hit_runs[attacker] = {"n": n, "k": tick, "rn": round_no}
	if big:
		play("hit_gliss_%d" % n, HIT_GLISS_DB)
	else:
		play("hit_note_%d" % n, HIT_NOTE_DB)


func _exit_tree() -> void:
	for duck in _ducks:
		duck.volume_db = 0.0


func _stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var stream: AudioStream = null
	for i in DIRS.size():
		if ResourceLoader.exists(DIRS[i] % sound):
			stream = load(DIRS[i] % sound) as AudioStream
			_buses[sound] = DIR_BUSES[i]
			break
	_streams[sound] = stream  # a miss is remembered too
	return stream
