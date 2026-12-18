class_name OctopusTaunt
extends AiTaunt
## Master Eight-Iron's Taunts on the HUD (client only, look only): the Giant
## AI's Taunt strip (AiTaunt: the same plumbing, the simulation picks the
## line and the "octopus_taunt" event names it) dressed as a posh golf pro's
## card instead of a terminal: an ivory scorecard with a club-green border and
## a gold rule, his name in small capitals and the line in an italic serif,
## written out (no typing keys) and fading. Lines are Rules.OCTOPUS_TAUNTS,
## each spoken by its clip "octopus_taunt_<moment>_<n>" (n from 1;
## assets/audio/voice/, docs/audio.md) on the Voice bus, which ducks the
## music and effects under it (Sfx), with the card up until it ends. A small card in the top right corner, under the round
## plaque (HudPlaque) and over the sea, so it never covers the deck, the
## health bar, the team Stocks or the lesson prompt; a line wraps onto a
## second row.

const CARD := Color("f6f0dc")
const CARD_EDGE := Color("1f4d36")
const RULE := Color("c9a227")
const INK := Color("2a1a14")
const NAME := "MASTER EIGHT-IRON"
const NAME_SIZE := 10
const LINE_SIZE := 16
const CARD_W := 390.0
const CARD_H := 66.0
## Its gap to the right edge, and its top: under the plaque (8 + its 92 +
## its twist line's 26, plus a gap).
const RIGHT := 14.0
const TOP := 132.0
const PAD := 12.0

static var _serif: Font = null
static var _serif_italic: Font = null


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


static func serif(italic: bool) -> Font:
	if _serif == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"])
		_serif = f
		var fi := SystemFont.new()
		fi.font_names = f.font_names
		fi.font_italic = true
		_serif_italic = fi
	return _serif_italic if italic else _serif


func _place() -> void:
	var screen := get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)
	var w := minf(CARD_W, screen.x * 0.4)
	size = Vector2(w, CARD_H)
	position = Vector2(screen.x - w - RIGHT, TOP)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(2.0), Color(0, 0, 0, 0.25))
	draw_rect(r, Color(CARD, 0.96))
	draw_rect(r, CARD_EDGE, false, 3.0)
	draw_rect(r.grow(-5.0), Color(CARD_EDGE, 0.5), false, 1.0)
	var name_font := serif(false)
	draw_string(name_font, Vector2(PAD, 17), NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, CARD_EDGE)
	var nw := name_font.get_string_size(NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	draw_line(Vector2(PAD + 6 + nw, 13), Vector2(size.x - PAD, 13), RULE, 1.5)
	var line := "“" + _text.substr(0, _shown())
	if _shown() >= _text.length():
		line += "”"
	draw_multiline_string(serif(true), Vector2(PAD, 36), line, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2.0, LINE_SIZE,
		2, INK)
