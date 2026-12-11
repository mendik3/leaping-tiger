class_name LadderScreen
extends Control
## Boss Rush's between-rungs screen (ADR 0017; client only, look only): a
## paper panel in the middle of the screen with the ladder's rungs in a row
## (Rules.BOSS_ORDER, the ones beaten this run sealed 胜, the next one lit),
## the Boss just beaten, the team Stocks carried over (with the one the win
## adds) and the next Boss and its arena, with a hint to go on (every player
## pressing Swing or Parry; MatchSim counts the votes) and the seconds left.
## The client calls show_break() every frame with the snapshot's "lad" and
## "brk", so a late joiner or a rollback still shows the right thing.

const W := 860.0
const H := 330.0
const RUNG_W := 150.0

var _rung := 0
var _first := 0
var _pool := 0
var _votes := 0
var _humans := 0
var _left := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Shows the screen between rung `rung` (just beaten) and the next: the run
## began at `first`; brk is the snapshot's [seconds so far, votes, humans,
## the pool the next rung starts with].
func show_break(rung: int, first: int, brk: Array) -> void:
	_rung = rung
	_first = first
	_left = maxf(0.0, Rules.BOSS_LADDER_BREAK_TIME - float(brk[0]))
	_votes = int(brk[1])
	_humans = int(brk[2])
	_pool = int(brk[3])
	visible = true
	_place()
	queue_redraw()


func _place() -> void:
	var screen := get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)
	var w := minf(W, screen.x - 40.0)
	size = Vector2(w, H)
	position = Vector2((screen.x - w) * 0.5, (screen.y - H) * 0.5)


func _draw() -> void:
	var w := size.x
	var body := UiStyle.body_font()
	var display := UiStyle.display_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.PAPER, 0.96))
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.PAPER_EDGE, false, 3.0)
	var beaten := Rules.boss(Rules.BOSS_ORDER[_rung])
	var next_id := Rules.BOSS_ORDER[mini(_rung + 1, Rules.BOSS_ORDER.size() - 1)]
	var next := Rules.boss(next_id)
	var title := "%s is defeated!" % String(beaten.get("title", "The Boss"))
	UiStyle.draw_centred(self, display, Vector2(w * 0.5, 44.0), title,
		UiStyle.fit_size(display, title, UiStyle.SIZE_HEADING, w - 60.0), UiStyle.LACQUER)
	# The rungs, left to right.
	var n := Rules.BOSS_ORDER.size()
	var step := minf(RUNG_W, (w - 40.0) / float(n))
	var x0 := (w - step * float(n)) * 0.5 + step * 0.5
	var y := 118.0
	for i in n:
		var c := Vector2(x0 + step * float(i), y)
		if i < n - 1:
			draw_line(c + Vector2(30.0, 0.0), c + Vector2(step - 30.0, 0.0), UiStyle.PAPER_EDGE, 3.0)
		var done := i >= _first and i <= _rung
		var up_next := i == _rung + 1
		var fill := UiStyle.LACQUER if done else (UiStyle.GOLD if up_next else Color(UiStyle.PAPER_EDGE, 0.5))
		if i < _first:
			fill = Color(UiStyle.INK, 0.15)  # skipped: this run started higher
		draw_circle(c, 24.0, fill)
		var glyph := "胜" if done else UiStyle.numeral(i + 1)
		UiStyle.draw_centred(self, UiStyle.glyph_font(), c + Vector2(0.0, 2.0), glyph, 26,
			UiStyle.CREAM if done or up_next else UiStyle.INK)
		var short := String(Rules.boss(Rules.BOSS_ORDER[i]).get("short", "?"))
		UiStyle.draw_centred(self, body, c + Vector2(0.0, 44.0), short,
			UiStyle.fit_size(body, short, UiStyle.SIZE_CAPTION, step - 8.0), UiStyle.INK)
	# The Stocks carried over, and who is next.
	var kept := maxi(0, _pool - Rules.BOSS_LADDER_WIN_STOCKS)
	var stocks := "Team Stocks: %d kept + %d for the win = %d" % [kept, Rules.BOSS_LADDER_WIN_STOCKS, _pool]
	UiStyle.draw_centred(self, body, Vector2(w * 0.5, 206.0), stocks, UiStyle.SIZE_BODY, UiStyle.INK)
	var up := "Next: %s, in the %s" % [String(next.get("title", "?")), String(next.get("arena_title", "?"))]
	UiStyle.draw_centred(self, body, Vector2(w * 0.5, 244.0), up,
		UiStyle.fit_size(body, up, UiStyle.SIZE_BODY, w - 40.0), UiStyle.LACQUER_DARK)
	# How to go on.
	var hint := "Press Swing or Parry to go on"
	if _humans > 1:
		hint += "  (%d / %d)" % [_votes, _humans]
	elif _humans == 0:
		hint = ""
	hint += ("  ·  " if hint != "" else "") + "%ds" % ceili(_left)
	UiStyle.draw_centred(self, body, Vector2(w * 0.5, H - 30.0), hint, UiStyle.SIZE_CAPTION, Color(UiStyle.INK, 0.7))
