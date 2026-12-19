class_name OctopusTaunt
extends AiTaunt
## Master Eight-Iron's Taunts on the HUD (client only, look only): the Giant
## AI's Taunt strip (AiTaunt: the same plumbing, the simulation picks the
## line and the "octopus_taunt" event names it) dressed like the rest of the
## HUD instead of a terminal: an ink-wash brush stroke (as the round plaque
## above it), a club-green seal with 八 (Eight-Iron), his name in gold
## display letters and the line in cream, written out (no typing keys) and
## fading. Lines are Rules.OCTOPUS_TAUNTS,
## each spoken by its clip "octopus_taunt_<moment>_<n>" (n from 1;
## assets/audio/voice/, docs/audio.md) on the Voice bus, which ducks the
## music and effects under it (Sfx), with the card up until it ends. A small card in the top right corner, under the round
## plaque (HudPlaque) and over the sea, so it never covers the deck, the
## health bar, the team Stocks or the lesson prompt; a line wraps onto a
## second row.

const NAME := "MASTER EIGHT-IRON"
const SEAL_GLYPH := "八"
const SEAL_INK := Color("1f6b47")  ## club green
const NAME_SIZE := 14
const LINE_SIZE := 17
const CARD_W := 420.0
const CARD_H := 78.0
## Its gap to the right edge, and its top: under the plaque (8 + its 92 +
## its twist line's 26, plus a gap).
const RIGHT := 8.0
const TOP := 128.0
const SEAL_HALF := 20.0
const TEXT_LEFT := 62.0
const PAD := 18.0


func _line(m: String, n: int, _animal: String, _pool: int) -> String:
	return Rules.octopus_taunt_text(m, n)


func _voice(m: String, n: int) -> String:
	return "octopus_taunt_%s_%d" % [m, n + 1]


func _cps() -> float:
	return Rules.OCTOPUS_TAUNT_CPS


func _show() -> float:
	return Rules.OCTOPUS_TAUNT_SHOW


func _typing(_typed: int) -> void:
	pass  # a pen, not keys: written out in silence


func _place() -> void:
	var screen := get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)
	var w := minf(CARD_W, screen.x * 0.4)
	size = Vector2(w, CARD_H)
	position = Vector2(screen.x - w - RIGHT, TOP)


func _draw() -> void:
	# Its heavy landing under the seal and the words, running out dry to the right.
	# Two passes of the brush, one under each row of words.
	UiStyle.draw_brush(self, Rect2(-6.0, -14.0, size.x + 6.0, 70.0), UiStyle.INK_WASH)
	UiStyle.draw_brush(self, Rect2(10.0, 34.0, size.x * 0.94, 70.0), UiStyle.INK_WASH)
	UiStyle.draw_seal(self, Vector2(TEXT_LEFT * 0.5 + 4.0, size.y * 0.5), SEAL_HALF, SEAL_GLYPH, -6.0, 1.0, SEAL_INK)
	var display := UiStyle.display_font()
	var body := UiStyle.body_font()
	var width := size.x - TEXT_LEFT - PAD
	var ns := UiStyle.fit_size(display, NAME, NAME_SIZE, width, 10)
	var name_at := Vector2(TEXT_LEFT, 24.0)
	draw_string_outline(display, name_at, NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, 5, UiStyle.INK)
	draw_string(display, name_at, NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, UiStyle.GOLD_LIGHT)
	var line := "“" + _text.substr(0, _shown())
	if _shown() >= _text.length():
		line += "”"
	var line_at := Vector2(TEXT_LEFT, 46.0)
	draw_multiline_string_outline(body, line_at, line, HORIZONTAL_ALIGNMENT_LEFT, width, LINE_SIZE, 2, 5, UiStyle.INK)
	draw_multiline_string(body, line_at, line, HORIZONTAL_ALIGNMENT_LEFT, width, LINE_SIZE, 2, UiStyle.CREAM)
