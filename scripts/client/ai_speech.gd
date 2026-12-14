class_name AiSpeech
extends Control
## The Giant AI's opening speech on the HUD (client only, look only): a
## terminal window low in the middle of the screen in which each line of
## Rules.AI_SPEECH types itself out on cue, older lines scrolling up, with a
## hint to skip it (every player pressing Swing or Parry; RoundSim counts the
## votes). The client calls show_at() every frame with the countdown's time;
## the simulation decides when each line is due, so a late joiner or a
## rollback still shows the right line.
##
## The voice hook: as line n (from 1) starts, the sound "ai_speech_<n>" plays
## on the Voice bus if it exists (assets/audio/voice/ai_speech_<n>.wav),
## after the line before it has been spoken in full (Sfx.play_voice_line()).

const W := 1000.0
const H := 236.0
const CPS := 40.0  ## characters typed a second
const FONT_SIZE := 19
const BACK := Color(0.015, 0.05, 0.04, 0.9)
const EDGE := Color(0.35, 1.0, 0.65, 0.85)

var sfx: Sfx = null
var _pt := 0.0
var _votes := 0
var _humans := 0
var _voiced := -1   ## the last line whose voice clip has played
var _typed := 0     ## characters typed so far (for the key clicks)
var _starts: Array[float] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var at := 0.0
	for line: Dictionary in Rules.AI_SPEECH:
		_starts.append(at)
		at += float(line["time"])
	visible = false


## Shows the speech as it is pt seconds into the countdown, with votes of
## humans asking to skip it.
func show_at(pt: float, votes: int, humans: int) -> void:
	if pt < _pt - 0.5:
		_voiced = -1  # a new speech (a rematch)
		if sfx != null:
			sfx.stop_voice_lines()
		_typed = 0
	_pt = pt
	_votes = votes
	_humans = humans
	visible = true
	var line := _line_at(pt)
	if line > _voiced and line >= 0:
		_voiced = line
		var clip := "ai_speech_%d" % (line + 1)
		if sfx != null:
			sfx.play_voice_line(clip, true)
	var typed := 0
	for i in range(0, line + 1):
		typed += _shown(i)
	if line >= 0 and _shown(line) < String(Rules.AI_SPEECH[line]["text"]).length():
		AiSfx.typing(sfx, "typing_speech", typed / 3 > _typed / 3)
	_typed = typed
	_place()
	queue_redraw()


## Hides it as the countdown ends; if the speech was skipped, its lines still
## waiting to be spoken are dropped too.
func finish() -> void:
	visible = false
	if sfx != null and _pt < Rules.ai_speech_time() - 0.25:
		sfx.stop_voice_lines()


func _line_at(pt: float) -> int:
	var line := -1
	for i in _starts.size():
		if pt >= _starts[i]:
			line = i
	return line


## How many characters of line i show now.
func _shown(i: int) -> int:
	var text := String(Rules.AI_SPEECH[i]["text"])
	return clampi(int((_pt - _starts[i]) * CPS), 0, text.length())


func _place() -> void:
	var screen := get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)
	var w := minf(W, screen.x - 40.0)
	size = Vector2(w, H)
	position = Vector2((screen.x - w) * 0.5, screen.y - H - 70.0)


func _draw() -> void:
	var font := AiScreen.mono_font()
	var w := size.x
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 2.0)
	# The title bar.
	draw_rect(Rect2(0, 0, w, 30), Color(EDGE, 0.25))
	draw_string(font, Vector2(14, 21), "LAO-9000  ::  /dev/speech", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, EDGE)
	for k in 3:
		draw_circle(Vector2(w - 20 - k * 22, 15), 6, [Color("ff5f56"), Color("ffbd2e"), Color("27c93f")][k])
	# The lines so far, the newest at the bottom.
	var line := _line_at(_pt)
	var y := H - 52.0
	var row := 30.0
	for i in range(line, maxi(-1, line - 5), -1):
		var text := String(Rules.AI_SPEECH[i]["text"])
		var n := _shown(i)
		var shown := text.substr(0, n)
		var col := AiScreen.PHOSPHOR if i == line else Color(AiScreen.PHOSPHOR, 0.5)
		if i == line and (n < text.length() or int(_pt * 3.0) % 2 == 0):
			shown += "_"
		var lead := "" if text.begins_with(">") else "LAO> "
		draw_string(font, Vector2(18, y), lead + shown, HORIZONTAL_ALIGNMENT_LEFT, w - 36, FONT_SIZE, col)
		y -= row
		if y < 44.0:
			break
	# How to skip it.
	var hint := "Press Swing or Parry to skip"
	if _humans > 1:
		hint += "  (%d / %d)" % [_votes, _humans]
	elif _humans == 0:
		hint = ""
	draw_string(font, Vector2(0, H - 14.0), hint, HORIZONTAL_ALIGNMENT_RIGHT, w - 16.0, 15, Color(UiStyle.CREAM, 0.75))
