class_name Sfx
extends Node
## Plays the sound effects in assets/audio/sfx/ (see docs/audio.md) on a small
## pool of players, so effects overlap instead of cutting each other off.
## Client only.

const DIR := "res://assets/audio/sfx/%s.wav"
const VOICES := 16

var _streams: Dictionary = {}  ## name -> AudioStream, loaded on first use
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Plays one effect. A name without a file is ignored.
func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _players.is_empty():
		return
	var stream: AudioStream = _streams.get(sound)
	if stream == null:
		var path := DIR % sound
		if not ResourceLoader.exists(path):
			return
		stream = load(path) as AudioStream
		_streams[sound] = stream
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
