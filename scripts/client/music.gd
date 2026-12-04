class_name Music
extends Node
## Plays the looping music in assets/audio/music/ (see docs/audio.md) on the
## "Music" audio bus, crossfading between tracks. Client only.
##
## The main theme plays on the main menu and in the Room and fades out when
## the Match starts, so the Round's own sounds take over. Volume and mute
## follow the "Music" bus (created here if the bus layout has none), so a
## settings slider only has to set that bus.

const BUS := "Music"
const DIR := "res://assets/audio/music/%s.wav"
const MENU_THEME := "menu_theme"
## The main theme's file is mastered to -1 dBFS peak (about -10 dB loudness);
## this sits it about 10 dB under the stingers and the menu clicks.
const MENU_THEME_DB := -10.0
const FADE_IN := 1.5   ## seconds
const FADE_OUT := 1.2  ## seconds
const SILENT_DB := -60.0

var _player: AudioStreamPlayer
var _current: String = ""
var _tween: Tween


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS)
		AudioServer.set_bus_send(idx, "Master")
	_player = AudioStreamPlayer.new()
	_player.bus = BUS
	add_child(_player)


## Music for a client screen: "menu" and "lobby" (the Room) play the main
## theme, anything else (the Match) fades the music out.
func follow_screen(screen: String) -> void:
	if screen == "menu" or screen == "lobby":
		play(MENU_THEME, MENU_THEME_DB)
	else:
		stop()


## Fades a looping track in (or keeps it going if it is already playing).
func play(track: String, volume_db: float) -> void:
	if _player == null or (track == _current and _player.playing):
		return
	var path := DIR % track
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	var wav := stream as AudioStreamWAV
	if wav != null and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		# Belt and braces: the .import already loops the whole file.
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	_current = track
	_player.stream = stream
	_player.volume_db = SILENT_DB
	_player.play()
	_fade_to(volume_db, FADE_IN, false)


## Fades the music out and stops it.
func stop() -> void:
	if _player == null or not _player.playing:
		_current = ""
		return
	_current = ""
	_fade_to(SILENT_DB, FADE_OUT, true)


func _fade_to(volume_db: float, seconds: float, then_stop: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_player, "volume_db", volume_db, seconds) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if not then_stop else Tween.EASE_IN)
	if then_stop:
		_tween.tween_callback(_player.stop)
