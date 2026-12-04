class_name Sfx
extends Node
## Plays the sound effects in assets/audio/sfx/ and the voices in
## assets/audio/voice/ (see docs/audio.md) on a small pool of players, so
## sounds overlap instead of cutting each other off. Client only.
##
## Sound effects play on the "SFX" audio bus and voices on "Voice", so the
## settings' volume sliders reach them (GameSettings).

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

var _streams: Dictionary = {}  ## name -> AudioStream, loaded on first use
var _buses: Dictionary = {}  ## name -> the bus it plays on
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _hit_runs: Dictionary = {}  ## attacker id -> {"n": note index, "k": tick of the last hit, "rn": round}


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Whether a sound of this name exists.
func has(sound: String) -> bool:
	return _stream(sound) != null


## Plays one sound. A name without a file is ignored.
func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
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
	p.play()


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
