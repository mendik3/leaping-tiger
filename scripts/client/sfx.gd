class_name Sfx
extends Node
## Plays the sound effects in assets/audio/sfx/ and the voices in
## assets/audio/voice/ (see docs/audio.md) on a small pool of players, so
## sounds overlap instead of cutting each other off. Client only.

const DIRS: Array[String] = ["res://assets/audio/sfx/%s.wav", "res://assets/audio/voice/%s.wav"]
const VOICES := 16

var _streams: Dictionary = {}  ## name -> AudioStream, loaded on first use
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0


func _ready() -> void:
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
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var stream: AudioStream = null
	for dir in DIRS:
		if ResourceLoader.exists(dir % sound):
			stream = load(dir % sound) as AudioStream
			break
	_streams[sound] = stream  # a miss is remembered too
	return stream
