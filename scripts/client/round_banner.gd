class_name RoundBanner
extends Control
## The big words of a Match, as ink-wash graphics rather than plain text
## (client only, look only):
## - a Round's announcement through its countdown: an ink brush stroke sweeps
##   across, a cinnabar seal with the Round in Chinese numerals (一 二 三, 决
##   for the final Round) stamps down at its head and "ROUND 2" (or "FINAL
##   ROUND") is written over it, with a gold caption for a match point;
## - the countdown digits beneath it, each slammed onto an ink splash;
## - "SUDDEN DEATH" on a cinnabar stroke with a 崩 ("crumble") seal;
## - a Round's result on a paper scroll that unrolls: a seal (胜 "victory",
##   冠 "crown" for the Match, 平 "even" for a Draw), the winner's name in
##   their colour and the line under it; for the Match, in gold, with the
##   scoreline.
## The client calls these every frame with what should show; each restarts its
## animation only when what it shows changes.

const STAMP := 0.16  ## seconds a seal takes to slam down
const OUT := 0.22  ## seconds to fade away
const BAND_Y := 0.27  ## the top band, share of the height: clear of the fight in the middle

enum Mode { NONE, ROUND, SUDDEN, RESULT }

var _mode: int = Mode.NONE
var _key: String = ""
var _t: float = 0.0  ## seconds since the current banner started
var _gone: float = 1.0  ## 0..1 while fading out after clear()
# Round announcement
var _title: String = ""
var _glyph: String = ""
var _caption: String = ""
var _digit: int = 0
var _digit_t: float = 0.0
var _band_y: float = BAND_Y  ## where this announcement sits (show_round's `band_y`)
# Result
var _who: String = ""
var _who_colour: Color = Color.WHITE
var _line: String = ""
var _sub: String = ""
var _big: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## The countdown of Round n: title "ROUND n" or "FINAL ROUND", glyph for its
## seal, an optional caption and the digit counting down (3, 2, 1; 0 = none).
## `band_y` (share of the height) moves it off a Boss's entrance.
func show_round(title: String, glyph: String, caption: String, digit: int, band_y: float = BAND_Y) -> void:
	_band_y = band_y
	_start(Mode.ROUND, "r|%s|%s|%s" % [title, glyph, caption])
	_title = title
	_glyph = glyph
	_caption = caption
	if digit != _digit:
		_digit = digit
		_digit_t = 0.0


## Sudden death; Gongball's Golden gong shows `text` "GOLDEN GONG" and the
## gong glyph 锣 instead.
func show_sudden_death(text := "SUDDEN DEATH", glyph := "崩") -> void:
	_start(Mode.SUDDEN, "sd|" + text)
	_title = text
	_glyph = glyph


## A result: `who` in `colour` (may be ""), then `line`; glyph on the seal;
## big for the Match (gold, with `sub` beneath).
func show_result(who: String, colour: Color, line: String, glyph: String, big: bool, sub: String = "") -> void:
	_start(Mode.RESULT, "w|%s|%s|%s" % [who, line, glyph])
	_who = who
	_who_colour = colour
	_line = line
	_glyph = glyph
	_big = big
	_sub = sub


## What shows now ("" for nothing), and for how many seconds (debugging).
func key() -> String:
	return _key if _gone >= 1.0 else ""


func age() -> float:
	return _t


## Nothing to show: whatever is up fades away.
func clear() -> void:
	if _mode != Mode.NONE and _gone >= 1.0:
		_gone = 0.0


func _start(mode: int, key: String) -> void:
	if key == _key and _gone >= 1.0:
		return
	if key == _key and _mode == mode:
		_gone = 1.0  # shown again before it had faded: keep it
		return
	_mode = mode
	_key = key
	_t = 0.0
	_gone = 1.0
	_digit = 0


func _process(delta: float) -> void:
	if _mode == Mode.NONE:
		return
	_t += delta
	_digit_t += delta
	if _gone < 1.0:
		_gone += delta / OUT
		if _gone >= 1.0:
			_mode = Mode.NONE
			_key = ""
			_gone = 1.0
	queue_redraw()


func _draw() -> void:
	if _mode == Mode.NONE or size.x < 1.0:
		return
	var fade := 1.0 if _gone >= 1.0 else 1.0 - _gone
	var unit := minf(size.x, size.y * 1.6)
	match _mode:
		Mode.ROUND:
			_draw_round(unit, fade)
		Mode.SUDDEN:
			_draw_sudden(unit, fade * clampf((2.2 - _t) / 0.3, 0.0, 1.0))
		Mode.RESULT:
			_draw_result(unit, fade)


func _draw_round(unit: float, fade: float) -> void:
	var centre := Vector2(size.x * 0.5, size.y * _band_y)
	var w := unit * 0.5
	var h := unit * 0.11
	# 1. The brush sweeps across, left to right.
	var paint := ease(clampf(_t / 0.28, 0.0, 1.0), 0.4)
	var stroke := Rect2(centre - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	UiStyle.draw_brush(self, stroke, Color(UiStyle.INK, 0.86 * fade), paint)
	# 2. The seal stamps down at the stroke's head.
	var st := clampf((_t - 0.12) / STAMP, 0.0, 1.0)
	if st > 0.0:
		var half := h * 0.5 * UiStyle.slam(st)
		UiStyle.draw_seal(self, Vector2(stroke.position.x + h * 0.25, centre.y - h * 0.08), half, _glyph, -7.0,
			fade * clampf(st * 3.0, 0.0, 1.0))
	# 3. The title is written over the stroke, sliding in a touch.
	var tt := clampf((_t - 0.2) / 0.22, 0.0, 1.0)
	if tt > 0.0:
		var font := UiStyle.display_font()
		var fs := UiStyle.fit_size(font, _title, int(h * 0.5), w * 0.66, 12)
		var slide := (1.0 - ease(tt, 0.3)) * unit * 0.04
		var at := Vector2(centre.x + h * 0.32 + slide, centre.y - h * 0.02)
		UiStyle.draw_centred(self, font, at, _title, fs, Color(UiStyle.CREAM, fade * tt), Color(UiStyle.INK, fade * tt),
			maxi(4, fs / 8))
	if _caption != "" and _t > 0.35:
		var ct := clampf((_t - 0.35) / 0.25, 0.0, 1.0)
		var font := UiStyle.body_font()
		var fs := int(unit * 0.024)
		UiStyle.draw_centred(self, font, centre + Vector2(0, h * 0.78), _caption, fs,
			Color(UiStyle.GOLD_LIGHT, fade * ct), Color(UiStyle.INK, 0.9 * fade * ct), 6)
	# 4. The countdown digit slams onto an ink splash beneath.
	if _digit > 0:
		var dt := clampf(_digit_t / 0.14, 0.0, 1.0)
		# Just past the stroke's dry tail, so it all stays in the top band.
		var at := Vector2(stroke.end.x + h * 0.45, centre.y)
		var grow := UiStyle.slam(dt)
		var life := clampf(1.0 - (_digit_t - 0.7) / 0.3, 0.0, 1.0)
		var a := fade * clampf(dt * 3.0, 0.0, 1.0) * life
		var splash := h * 1.25 * (0.8 + 0.2 * ease(dt, 0.3))
		UiStyle.draw_art(self, "splash", at, Vector2.ONE * splash, Color(UiStyle.INK, 0.8 * a), float(_digit) * 47.0)
		var font := UiStyle.display_font()
		var fs := int(h * 0.62 * grow)
		UiStyle.draw_centred(self, font, at + Vector2(0, -unit * 0.004), str(_digit), fs, Color(UiStyle.CREAM, a),
			Color(UiStyle.LACQUER, a), maxi(4, fs / 9))
		UiStyle.draw_centred(self, UiStyle.glyph_font(), at + Vector2(splash * 0.36, splash * 0.3),
			UiStyle.numeral(_digit), int(h * 0.26), Color(UiStyle.GOLD, a))


func _draw_sudden(unit: float, fade: float) -> void:
	if fade <= 0.0:
		return
	var centre := Vector2(size.x * 0.5, size.y * BAND_Y)
	var w := unit * 0.55
	var h := unit * 0.11
	var paint := ease(clampf(_t / 0.22, 0.0, 1.0), 0.4)
	var jolt := Vector2(sin(_t * 47.0), cos(_t * 39.0)) * unit * 0.006 * maxf(0.0, 1.0 - _t * 1.5)
	var stroke := Rect2(centre - Vector2(w * 0.5, h * 0.5) + jolt, Vector2(w, h))
	UiStyle.draw_brush(self, stroke, Color(UiStyle.LACQUER_DARK, 0.92 * fade), paint)
	var st := clampf((_t - 0.1) / STAMP, 0.0, 1.0)
	if st > 0.0:
		UiStyle.draw_seal(self, Vector2(stroke.position.x + h * 0.25, centre.y - h * 0.08) + jolt,
			h * 0.5 * UiStyle.slam(st), _glyph, 6.0, fade * clampf(st * 3.0, 0.0, 1.0), UiStyle.INK, UiStyle.GOLD)
	var tt := clampf((_t - 0.16) / 0.2, 0.0, 1.0)
	if tt > 0.0:
		var font := UiStyle.display_font()
		var text := _title
		var fs := UiStyle.fit_size(font, text, int(h * 0.46), w * 0.7, 12)
		UiStyle.draw_centred(self, font, Vector2(centre.x + h * 0.32, centre.y - h * 0.02) + jolt, text, fs,
			Color(UiStyle.GOLD_LIGHT, fade * tt), Color(UiStyle.INK, fade * tt), maxi(4, fs / 8))


func _draw_result(unit: float, fade: float) -> void:
	var tex := UiStyle.art("scroll")
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	# A Round's result keeps to the top band; the Match's own is the one big
	# thing in the middle.
	var w := unit * (0.7 if _big else 0.46)
	var h := w * th / tw
	var centre := Vector2(size.x * 0.5, size.y * (0.34 if _big else BAND_Y))
	# The match winner's scroll sits on a slow gold glow.
	if _big:
		var glow := 0.5 + 0.5 * sin(_t * 3.0)
		for k in 4:
			draw_circle(centre, w * (0.3 + 0.06 * k), Color(UiStyle.GOLD, (0.08 - 0.015 * k) * fade * (0.7 + 0.3 * glow)))
	# The scroll unrolls from the middle: the rollers travel out, the paper between them shows.
	var open := ease(clampf(_t / 0.3, 0.0, 1.0), 0.35)
	var rod := 46.0  # texture pixels of each end (roller and a little paper)
	var rod_w := rod / tw * w
	var mid_w := (w - 2.0 * rod_w) * open
	var top := centre.y - h * 0.5
	var col := Color(1, 1, 1, fade)
	var mid_src := Rect2(tw * 0.5 - (tw * 0.5 - rod) * open, 0, (tw - 2.0 * rod) * open, th)
	draw_texture_rect_region(tex, Rect2(centre.x - mid_w * 0.5, top, mid_w, h), mid_src, col)
	draw_texture_rect_region(tex, Rect2(centre.x - mid_w * 0.5 - rod_w, top, rod_w, h), Rect2(0, 0, rod, th), col)
	draw_texture_rect_region(tex, Rect2(centre.x + mid_w * 0.5, top, rod_w, h), Rect2(tw - rod, 0, rod, th), col)
	if open < 0.98:
		return
	var after := _t - 0.3
	# The seal at the left end of the paper.
	var st := clampf((after - 0.05) / STAMP, 0.0, 1.0)
	var seal_at := Vector2(centre.x - w * 0.5 + w * 0.15, centre.y)
	if st > 0.0:
		UiStyle.draw_seal(self, seal_at, h * 0.3 * UiStyle.slam(st), _glyph, -8.0, fade * clampf(st * 3.0, 0.0, 1.0),
			UiStyle.LACQUER, UiStyle.GOLD_LIGHT if _big else UiStyle.CREAM)
	# The words, written in after the seal.
	var tt := clampf((after - 0.1) / 0.2, 0.0, 1.0)
	if tt <= 0.0:
		return
	var a := fade * tt
	var text_x := centre.x + w * 0.06
	var room_w := w * 0.6
	var font := UiStyle.display_font()
	if _who != "":
		var fs := UiStyle.fit_size(font, _who, int(h * 0.27), room_w, 12)
		var ink := _who_colour.darkened(0.25)
		UiStyle.draw_centred(self, font, Vector2(text_x, centre.y - h * 0.11), _who, fs, Color(ink, a),
			Color(UiStyle.CREAM, a), 4)
		var ls := UiStyle.fit_size(font, _line, int(h * 0.15), room_w, 10)
		UiStyle.draw_centred(self, font, Vector2(text_x, centre.y + h * 0.15), _line, ls, Color(UiStyle.INK, a))
	else:
		var fs := UiStyle.fit_size(font, _line, int(h * 0.24), room_w, 12)
		UiStyle.draw_centred(self, font, Vector2(text_x, centre.y), _line, fs, Color(UiStyle.INK, a))
	if _sub != "":
		var bf := UiStyle.body_font()
		var ss := UiStyle.fit_size(bf, _sub, int(unit * 0.022), w * 0.9, 10)
		UiStyle.draw_centred(self, bf, Vector2(centre.x, centre.y + h * 0.5 + unit * 0.025), _sub, ss,
			Color(UiStyle.GOLD_LIGHT, a), Color(UiStyle.INK, 0.9 * a), 6)
