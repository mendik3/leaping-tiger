class_name TrailerCaption
extends Control
## The trailer's lower-third caption over a gameplay shot (TrailerDirector):
## an ink brush stroke sweeps in from the left with a red seal, a small gold
## kicker ("SIGNATURE", "3-HIT COMBO") and the move's name in the display face.
## Client only, look only; dev tool for the trailer.

const IN_TIME := 0.28
const OUT_TIME := 0.22

var _cap: Array = []  ## [t, dur, kicker, name, glyph]
var _age := -1.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows whichever of `captions` ([t, dur, kicker, name, glyph?]) is on at shot time t.
func update_at(t: float, captions: Array) -> void:
	_cap = []
	for c: Array in captions:
		if t >= float(c[0]) and t < float(c[0]) + float(c[1]):
			_cap = c
			_age = t - float(c[0])
	queue_redraw()


func _draw() -> void:
	if _cap.is_empty():
		return
	var dur := float(_cap[1])
	var a_in := clampf(_age / IN_TIME, 0.0, 1.0)
	var a_out := clampf((dur - _age) / OUT_TIME, 0.0, 1.0)
	var alpha := a_out
	var vs := get_viewport_rect().size
	var base := Vector2(48.0, vs.y - 92.0)
	var kicker := String(_cap[2])
	var title := String(_cap[3])
	var glyph := String(_cap[4]) if _cap.size() > 4 else "技"
	var font := UiStyle.display_font()
	var size := 40
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var ease_in := 1.0 - pow(1.0 - a_in, 3.0)
	# The stroke: a heavy ink sweep under the name.
	var stroke := Rect2(base + Vector2(-40.0, -52.0), Vector2(w + 200.0, 112.0))
	UiStyle.draw_brush(self, stroke, Color(UiStyle.INK, 0.88 * alpha), ease_in)
	# The seal slams down.
	var st := clampf((_age - 0.05) / 0.22, 0.0, 1.0)
	if st > 0.0:
		var half := 30.0 * UiStyle.slam(st)
		UiStyle.draw_seal(self, base + Vector2(30.0, 4.0), half, glyph, -8.0, alpha)
	# Kicker and name slide in after the stroke.
	var slide := (1.0 - ease_in) * -60.0
	var at := base + Vector2(80.0 + slide, 0.0)
	var kf := UiStyle.body_font()
	draw_string_outline(kf, at + Vector2(2, -24), kicker, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 6,
		Color(UiStyle.INK, alpha * ease_in))
	draw_string(kf, at + Vector2(2, -24), kicker, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(UiStyle.GOLD_LIGHT, alpha * ease_in))
	draw_string_outline(font, at + Vector2(0, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8,
		Color(UiStyle.LACQUER_DARK, alpha * ease_in))
	draw_string(font, at + Vector2(0, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(UiStyle.CREAM, alpha * ease_in))
