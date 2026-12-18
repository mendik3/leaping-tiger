class_name NianLaoLines
extends Node
## LAO-9000 showing itself during the Marionette Nian's fight (client only,
## look only): at a moment of the fight (its start, a string cut, its Rage, a
## flinch, a fighter the Nian knocks off) it types one short line of
## Rules.NIAN_LAO_LINES on its Taunt strip (AiTaunt.say_line, the strip low in
## the middle of the screen, clear of the Boss bar and the paper screen).
## Driven by the Nian's own events; it adds none to the simulation.
##
## Each moment's lines take turns (no line twice in a row), and after a line
## it keeps quiet Rules.NIAN_LAO_GAP s except at the moments in
## Rules.NIAN_LAO_URGENT. A line's voice clip "nian_lao_<moment>_<n>" (n from
## 1) plays on the Voice bus if it exists; while another voice line is still
## being spoken, the line is let go rather than talking over it.

var taunt: AiTaunt = null
var sfx: Sfx = null

var _said := {}  ## moment -> how many of its lines were picked (kept across fights)
var _last_at := -1000.0  ## LookTime of the last line
var _start_at := -1.0  ## LookTime the fight's line is due (-1: none)
var _hit_at := {}  ## fighter id -> LookTime the Nian last hit it
var _quiet := false  ## the Nian has collapsed: the green eye has the last word
var _held := ""  ## an urgent moment waiting for the line before it to be read
var _held_fill := {}
var _held_at := -1.0


## Forgets the fight (the match is over or left). The turn of each moment's
## lines is kept, so the next fight starts on fresh ones.
func reset() -> void:
	_start_at = -1.0
	_hit_at.clear()
	_quiet = false
	_last_at = -1000.0
	_held = ""


## One event of the snapshot `data` (every Boss's; only the Nian's count).
func on_event(ev: Dictionary, data: Dictionary) -> void:
	var boss: Array = data.get("boss", [])
	if boss.is_empty() or String(boss[0]) != "nian":
		return
	var now := LookTime.now()
	match String(ev["t"]):
		"fight":
			reset()
			_start_at = now + Rules.NIAN_LAO_START_DELAY
		"nian_string_cut":
			var k := int(ev.get("k", -1))
			var part := Rules.NIAN_STRINGS[k] if k >= 0 and k < Rules.NIAN_STRINGS.size() else "?"
			say("string_cut", now, {"part": part})
		"nian_rage":
			say("rage", now)
		"nian_flinch":
			say("flinch", now)
		"nian_hit":
			_hit_at[int(ev.get("id", -1))] = now
		"ringout":
			var id := int(ev.get("id", -1))
			if _hit_at.has(id) and now - float(_hit_at[id]) <= Rules.NIAN_LAO_KNOCK_WINDOW:
				_hit_at.erase(id)
				say("knockoff", now)
		"nian_collapse", "nian_eye", "boss_defeated", "win":
			_quiet = true
			_start_at = -1.0
			_held = ""


func _process(_delta: float) -> void:
	if _start_at >= 0.0 and LookTime.now() >= _start_at:
		_start_at = -1.0
		say("start", LookTime.now())
	if _held != "" and LookTime.now() >= _held_at:
		var m := _held
		_held = ""
		say(m, LookTime.now(), _held_fill)


## Types the next line of moment m (if not kept quiet); true if it did.
func say(m: String, now: float, fill := {}) -> bool:
	if _quiet or not Rules.NIAN_LAO_LINES.has(m):
		return false
	var urgent := m in Rules.NIAN_LAO_URGENT
	if now - _last_at < Rules.NIAN_LAO_GAP and not urgent:
		return false
	if urgent and now - _last_at < Rules.NIAN_LAO_URGENT_GAP:
		_held = m  # let the line before it be read first
		_held_fill = fill
		_held_at = _last_at + Rules.NIAN_LAO_URGENT_GAP
		return false
	var n := pick(m)
	var clip := clip_name(m, n)
	var spoken := sfx != null and sfx.has(clip)
	if spoken and not sfx.play_voice_line(clip):
		return false  # still speaking: this one is let go
	_said[m] = int(_said.get(m, 0)) + 1
	_last_at = now
	if taunt != null:
		taunt.say_line(line_text(m, n, fill), "", sfx.length(clip) if spoken else 0.0)
	return true


## Which of moment m's lines comes next (they take turns).
func pick(m: String) -> int:
	var lines: Array = Rules.NIAN_LAO_LINES.get(m, [])
	return int(_said.get(m, 0)) % maxi(1, lines.size())


## Line n of moment m, with {part} and the like filled in.
static func line_text(m: String, n: int, fill := {}) -> String:
	var lines: Array = Rules.NIAN_LAO_LINES.get(m, [])
	if n < 0 or n >= lines.size():
		return ""
	return String(lines[n]).format(fill)


## The voice clip of line n of moment m (n from 0; its file counts from 1).
static func clip_name(m: String, n: int) -> String:
	return "nian_lao_%s_%d" % [m, n + 1]
