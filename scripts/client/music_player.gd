class_name MusicPlayer
extends Node
## The soundtrack (assets/audio/music/, cut from Lyria 3 Pro songs by
## tools/audio/make_music_lyria.py, ADR 0019; see docs/audio.md): the main theme
## on the menu, the character-select loop in the Room, one track per Arena during
## a Match crossfading to its Sudden death loop and back, and the victory fanfare
## when a Match is won. Client only.
##
## Plays on the "Music" audio bus (created here if the bus layout has none), so
## a settings slider only has to set that bus. Two decks crossfade between
## tracks; an Arena track and its Sudden death loop share one
## AudioStreamSynchronized and crossfade inside it (equal power), so Sudden
## death needs no second deck. Both loops run from the Arena's start and each
## loops on its own length; only one is heard outside the fade. ducking()
## dips the music briefly under banners and the splat gag.
##
## Boss Rush against LAO-9000, the Giant AI, has its own music (track_for()):
## a quiet bed under its opening speech, one loop per phase, an alarm loop in
## its desperation and a shutdown sting instead of the fanfare. Any of these
## files missing falls back to the Boss's Arena track and the fanfare.

const BUS := "Music"
const DIR := "res://assets/audio/music/%s.ogg"
const MENU_TRACK := "title"
const SELECT_TRACK := "select"
const VICTORY_TRACK := "victory"
const LAYER_SUFFIX := "_sd"

## The files are mastered to about -14 LUFS; this sits the music some 8 dB
## under the stingers and hits, so the sound effects stay clear.
const TRACK_DB := -8.0
const VICTORY_DB := -5.0      ## the fanfare is the moment's main sound, a little louder
const CROSSFADE := 1.6        ## seconds between two tracks
const LAYER_IN := 3.0         ## crossfade to the Sudden death loop (about 1-2 bars)
const LAYER_OUT := 1.5        ## and back to the track when the next Round starts
const DUCK_DB := -8.0         ## how far a duck dips the music
const DUCK_ATTACK := 0.12     ## seconds to dip
const DUCK_RELEASE := 0.9     ## seconds to come back
## The victory fanfare waits for the match_win stinger and the winner's own
## jingle (about 3 s) and plays over the end of the Match into the Room.
const VICTORY_DELAY := 3.0
const SILENT := 0.0001        ## linear gain treated as silence (-80 dB)

## The Giant AI's tracks (asked for at 160 BPM, D yu). A phase change starts
## the next loop at the same playback position if it is as long as the one
## playing, else at the same place within a 160 BPM bar.
const AI_BOSS := "ai"                   ## the Giant AI's Boss kind
const AI_PREFIX := "ai_"
const AI_SPEECH := "ai_speech"          ## under its opening speech (the countdown)
const AI_PHASE := "ai_phase%d"          ## phases 1-3
const AI_DESPERATION := "ai_desperation"
const AI_VICTORY := "ai_victory"        ## once, as it shuts down (the team won)
const AI_BAR := 1.5                     ## seconds per bar (4 beats at 160 BPM)
const AI_SWITCH_FADE := 1.5             ## a phase change crossfades over one bar
const AI_THEME_IN := 0.25               ## the main theme kicks in after the speech
const AI_VICTORY_DELAY := 0.2           ## the sting starts with the shutdown itself
## Indices in the Boss snapshot (Boss.to_snapshot, AiBoss.to_snapshot).
const SNAP_ACT := 5
const SNAP_HEALTH := 7
const SNAP_MAX_HEALTH := 8
const SNAP_AI_PHASE := 10
## The Giant AI's Desperation countdown (seconds left, 0 when not desperate).
const SNAP_DESPERATE := 25


## One playing track: its player, its fade and how far it has crossfaded to its
## Sudden death loop (`layer`, 0 = the track, 1 = the Sudden death loop).
class Deck:
	var player: AudioStreamPlayer
	var track := ""
	var gain := 0.0
	var target := 0.0
	var rate := 1.0           ## gain per second while fading
	var layer := 0.0
	var layer_target := 0.0
	var layer_rate := 1.0
	var layer_applied := -1.0


var _decks: Array[Deck] = []
var _front := 0
var _duck_db := 0.0
var _duck_target := 0.0
var _duck_until := 0.0
var _sting: AudioStreamPlayer
var _victory_lock := false    ## a Match was won: ignore the Arena until the next Match
var _victory_token := 0
var _after_victory := ""      ## the track to start once the fanfare ends
var _now := 0.0


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS)
		AudioServer.set_bus_send(idx, "Master")
	for i in 2:
		var d := Deck.new()
		d.player = AudioStreamPlayer.new()
		d.player.bus = BUS
		add_child(d.player)
		_decks.append(d)
	_sting = AudioStreamPlayer.new()
	_sting.bus = BUS
	_sting.volume_db = VICTORY_DB
	_sting.finished.connect(_on_victory_finished)
	add_child(_sting)


## Music for a client screen: "menu" plays the main theme, "lobby" (the Room)
## the character-select loop (after the fanfare, if one is playing), "match"
## waits for arena() to name the Arena.
func follow_screen(screen: String) -> void:
	match screen:
		"menu":
			_cancel_victory()
			play(MENU_TRACK)
		"lobby":
			if _sting.playing or _victory_lock:
				_after_victory = SELECT_TRACK
			else:
				play(SELECT_TRACK)
		"match":
			_cancel_victory()


## Stop every stream before the players go, so quitting mid-fanfare leaks no
## Ogg playback in the audio server.
func _exit_tree() -> void:
	_victory_token += 1
	_sting.stop()
	_sting.stream = null
	for d in _decks:
		d.player.stop()
		d.player.stream = null


## Called with every Match snapshot: plays the Arena's track (crossfading from
## whatever played before) and crossfades to its Sudden death loop and back.
func arena(arena_id: String, sudden_death: bool) -> void:
	if _victory_lock:
		return
	play(arena_id)
	var d := _decks[_front]
	if d.track != arena_id:
		return
	var want := 1.0 if sudden_death else 0.0
	if want != d.layer_target:
		d.layer_target = want
		d.layer_rate = 1.0 / (LAYER_IN if sudden_death else LAYER_OUT)


## The track to play for a Match snapshot: the Arena's (`base`), except in
## the Giant AI's Boss Rush: its speech bed during the countdown (the speech),
## then its phase's loop, and the desperation loop while its Desperation
## countdown runs. A missing file falls back to the next one down.
func track_for(base: String, data: Dictionary) -> String:
	var boss: Array = data.get("boss", [])
	if boss.size() <= SNAP_AI_PHASE or String(boss[0]) != AI_BOSS:
		return base
	if int(data.get("ph", RoundSim.Phase.FIGHT)) == RoundSim.Phase.COUNTDOWN:
		return AI_SPEECH if _has(AI_SPEECH) else base
	var playing := _decks[_front].track
	if int(boss[SNAP_ACT]) == AiBoss.Act.DEFEATED and playing.begins_with(AI_PREFIX):
		return playing  # shut down: keep what plays until victory() fades it
	var track := AI_PHASE % clampi(int(boss[SNAP_AI_PHASE]), 1, 3)
	if not _has(track):
		track = base
	var desperate := boss.size() > SNAP_DESPERATE and float(boss[SNAP_DESPERATE]) > 0.0
	if desperate and _has(AI_DESPERATION):
		track = AI_DESPERATION
	return track


## A Match was won: the Arena track fades out and, after the stinger and the
## winner's jingle, the victory fanfare plays. After the Giant AI's music its
## shutdown sting plays instead, straight away.
func victory() -> void:
	if _victory_lock:
		return
	var sting := VICTORY_TRACK
	var delay := VICTORY_DELAY
	if _decks[_front].track.begins_with(AI_PREFIX) and _has(AI_VICTORY):
		sting = AI_VICTORY
		delay = AI_VICTORY_DELAY
	_victory_lock = true
	_after_victory = ""
	_fade_out_all(0.6)
	_victory_token += 1
	var token := _victory_token
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if token == _victory_token and _victory_lock:
			var s := _load(sting, false)
			if s != null:
				_sting.stream = s
				_sting.play()
			else:
				_on_victory_finished())


## Dips the music for `seconds` (a Round banner, the splat gag), then lets it back.
func duck(seconds := 1.2, depth_db := DUCK_DB) -> void:
	_duck_target = minf(_duck_target, depth_db) if _now < _duck_until else depth_db
	_duck_until = maxf(_duck_until, _now + seconds)


## Crossfades to a looping track (or keeps it if it already plays).
func play(track: String) -> void:
	var cur := _decks[_front]
	if cur.track == track and cur.target > 0.0:
		return
	var stream := _stream(track)
	if stream == null:
		return
	var fade_in := CROSSFADE
	var fade_out := CROSSFADE
	var from := 0.0
	if _on_ai_grid(cur.track) and _on_ai_grid(track) and cur.player.playing:
		fade_in = AI_SWITCH_FADE  # a phase change: carry on from the same beat
		fade_out = AI_SWITCH_FADE
		from = _ai_position(cur, stream)
	elif cur.track == AI_SPEECH and _on_ai_grid(track):
		fade_in = AI_THEME_IN  # the speech is over: the theme kicks in
	_fade_out_all(fade_out)
	_front = 1 - _front
	var d := _decks[_front]
	d.track = track
	d.player.stream = stream
	d.gain = SILENT
	d.target = 1.0
	d.rate = 1.0 / fade_in
	d.layer = 0.0
	d.layer_target = 0.0
	d.layer_applied = -1.0
	d.player.volume_db = linear_to_db(SILENT)
	d.player.play(from)


func stop() -> void:
	_fade_out_all(CROSSFADE)


func _process(delta: float) -> void:
	_now += delta
	# duck envelope (in dB): quick dip, hold, slower release
	if _now >= _duck_until:
		_duck_target = 0.0
	var speed := absf(DUCK_DB) / (DUCK_ATTACK if _duck_target < _duck_db else DUCK_RELEASE)
	_duck_db = move_toward(_duck_db, _duck_target, speed * delta)
	for d in _decks:
		if d.track == "":
			continue
		d.gain = move_toward(d.gain, d.target, d.rate * delta)
		d.layer = move_toward(d.layer, d.layer_target, d.layer_rate * delta)
		if d.gain <= SILENT and d.target == 0.0:
			d.player.stop()
			d.player.stream = null
			d.track = ""
			continue
		# equal-power curve: two decks crossing keep the loudness steady
		d.player.volume_db = TRACK_DB + linear_to_db(maxf(SILENT, sin(d.gain * PI / 2.0))) + _duck_db
		var sync := d.player.stream as AudioStreamSynchronized
		if sync != null and absf(d.layer - d.layer_applied) > 0.002:
			d.layer_applied = d.layer
			# equal power: the track gives way as the Sudden death loop comes in
			sync.set_sync_stream_volume(0, linear_to_db(maxf(SILENT, cos(d.layer * PI / 2.0))))
			sync.set_sync_stream_volume(1, linear_to_db(maxf(SILENT, sin(d.layer * PI / 2.0))))
	_sting.volume_db = VICTORY_DB + _duck_db


func _fade_out_all(seconds: float) -> void:
	for d in _decks:
		if d.track != "":
			d.target = 0.0
			d.rate = maxf(d.gain, SILENT) / seconds


func _cancel_victory() -> void:
	_victory_lock = false
	_victory_token += 1
	_after_victory = ""
	if _sting.playing:
		_sting.stop()


func _on_victory_finished() -> void:
	_victory_lock = false
	if _after_victory != "":
		var next := _after_victory
		_after_victory = ""
		play(next)


## A track's stream: its loop, plus its Sudden death loop (silent until
## arena() crossfades to it) if it has one.
func _stream(track: String) -> AudioStream:
	var base := _load(track, true)
	if base == null:
		return null
	var layer := _load(track + LAYER_SUFFIX, true)
	if layer == null:
		return base
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 2
	sync.set_sync_stream(0, base)
	sync.set_sync_stream(1, layer)
	sync.set_sync_stream_volume(0, 0.0)
	sync.set_sync_stream_volume(1, linear_to_db(SILENT))
	return sync


func _has(track: String) -> bool:
	return ResourceLoader.exists(DIR % track)


## Whether this track's file exists (a Boss's own may not be made yet).
func has_track(track: String) -> bool:
	return _has(track)


## One of the Giant AI's fight loops (its phases, its desperation).
func _on_ai_grid(track: String) -> bool:
	return track.begins_with(AI_PHASE.trim_suffix("%d")) or track == AI_DESPERATION


## Where the next AI loop starts so the beat carries on: the same position if
## it is as long as the one playing (the phases), else the same place in its
## first bar.
func _ai_position(cur: Deck, next: AudioStream) -> float:
	var pos := cur.player.get_playback_position()  # the mixer's cursor: the next mix carries on from here
	var length := next.get_length()
	if length <= 0.0:
		return 0.0
	if absf(length - cur.player.stream.get_length()) < 0.01:
		return fmod(pos, length)
	return fmod(pos, AI_BAR)


func _load(track: String, looping: bool) -> AudioStream:
	var path := DIR % track
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStreamOggVorbis
	if s != null and looping and not s.loop:
		s.loop = true  # belt and braces: the .import already loops the whole file
	return s
