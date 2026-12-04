class_name MusicPlayer
extends Node
## The soundtrack (assets/audio/music/, made by tools/audio/make_music.py; see
## docs/audio.md): the main theme on the menu, the character-select loop in the
## Room, one track per Arena during a Match with its Sudden death layer faded in
## on top, and the victory fanfare when a Match is won. Client only.
##
## Plays on the "Music" audio bus (created here if the bus layout has none), so
## a settings slider only has to set that bus. Two decks crossfade between
## tracks; an Arena track and its Sudden death layer share one
## AudioStreamSynchronized, so the layer stays locked to the bar. ducking()
## dips the music briefly under banners and the splat gag.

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
const LAYER_IN := 3.0         ## Sudden death layer fade-in (about 1-2 bars)
const LAYER_OUT := 1.5        ## and out again when the next Round starts
const DUCK_DB := -8.0         ## how far a duck dips the music
const DUCK_ATTACK := 0.12     ## seconds to dip
const DUCK_RELEASE := 0.9     ## seconds to come back
## The victory fanfare waits for the match_win stinger and the winner's own
## jingle (about 3 s) and plays over the end of the Match into the Room.
const VICTORY_DELAY := 3.0
const SILENT := 0.0001        ## linear gain treated as silence (-80 dB)


## One playing track: its player, its fade and its Sudden death layer's level.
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
## whatever played before) and fades its Sudden death layer in or out.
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


## A Match was won: the Arena track fades out and, after the stinger and the
## winner's jingle, the victory fanfare plays.
func victory() -> void:
	if _victory_lock:
		return
	_victory_lock = true
	_after_victory = ""
	_fade_out_all(0.6)
	_victory_token += 1
	var token := _victory_token
	get_tree().create_timer(VICTORY_DELAY).timeout.connect(func() -> void:
		if token == _victory_token and _victory_lock:
			var s := _load(VICTORY_TRACK, false)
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
	_fade_out_all(CROSSFADE)
	_front = 1 - _front
	var d := _decks[_front]
	d.track = track
	d.player.stream = stream
	d.gain = SILENT
	d.target = 1.0
	d.rate = 1.0 / CROSSFADE
	d.layer = 0.0
	d.layer_target = 0.0
	d.layer_applied = -1.0
	d.player.volume_db = linear_to_db(SILENT)
	d.player.play()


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
			sync.set_sync_stream_volume(1, linear_to_db(maxf(SILENT, d.layer)))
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


## A track's stream: its loop, plus its Sudden death layer in lockstep if it has one.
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


func _load(track: String, looping: bool) -> AudioStream:
	var path := DIR % track
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStreamOggVorbis
	if s != null and looping and not s.loop:
		s.loop = true  # belt and braces: the .import already loops the whole file
	return s
