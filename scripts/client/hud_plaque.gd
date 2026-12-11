class_name HudPlaque
extends Control
## The HUD's top-right corner: an ink brush stroke carrying a small cinnabar
## seal with the Round in Chinese numerals, "ROUND 2" in gold over the
## Arena's name, and the Round clock in big cream digits (cinnabar in sudden
## death). A running Twist and its seconds left sit beneath in jade. Client
## only, look only; the client calls set_info() every frame.

const W := 330.0
const H := 92.0

var _round: int = 0
var _arena: String = ""
var _secs: int = 0
var _sudden: bool = false
var _twist: String = ""
var _hole := false
var _key: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(W, H + 26.0)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -W - 14.0
	offset_right = -14.0
	offset_top = 8.0
	offset_bottom = 8.0 + H + 26.0


func set_info(round_number: int, arena_title: String, secs: int, sudden: bool, twist: String, hole := false) -> void:
	var key := "%d|%s|%d|%s|%s|%s" % [round_number, arena_title, secs, sudden, twist, hole]
	if key == _key:
		return
	_key = key
	_round = round_number
	_arena = tr(arena_title)  # a Rules title (already shown translated is fine too)
	_secs = secs
	_sudden = sudden
	_twist = tr(twist)
	_hole = hole
	queue_redraw()


func _draw() -> void:
	# The stroke runs out to the left; mirrored, its heavy landing sits at the right edge.
	draw_set_transform(Vector2(W, 0), 0.0, Vector2(-1, 1))
	UiStyle.draw_brush(self, Rect2(0, 6, W, H - 8), UiStyle.INK_WASH)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var seal_at := Vector2(W - 34.0, H * 0.5)
	UiStyle.draw_seal(self, seal_at, 24.0, UiStyle.numeral(_round), -6.0, 1.0)
	var display := UiStyle.display_font()
	var body := UiStyle.body_font()
	var clock := "%d:%02d" % [_secs / 60, _secs % 60]
	var clock_w := display.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var clock_at := Vector2(seal_at.x - 34.0 - clock_w, H * 0.5 + 12.0)
	draw_string_outline(display, clock_at, clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 7, UiStyle.INK)
	draw_string(display, clock_at, clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 34,
		UiStyle.LACQUER_HOT.lightened(0.15) if _sudden else UiStyle.CREAM)
	var right := clock_at.x - 14.0
	var left := 70.0
	var label := (tr("HOLE %d") if _hole else tr("ROUND %d")) % _round
	var ls := UiStyle.fit_size(display, label, 17, right - left, 11)
	var lw := display.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
	draw_string_outline(display, Vector2(right - lw, H * 0.5 - 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, 5,
		UiStyle.INK)
	draw_string(display, Vector2(right - lw, H * 0.5 - 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, UiStyle.GOLD_LIGHT)
	var as_ := UiStyle.fit_size(body, _arena, 15, right - left, 10)
	var aw := body.get_string_size(_arena, HORIZONTAL_ALIGNMENT_LEFT, -1, as_).x
	draw_string_outline(body, Vector2(right - aw, H * 0.5 + 16.0), _arena, HORIZONTAL_ALIGNMENT_LEFT, -1, as_, 5,
		UiStyle.INK)
	draw_string(body, Vector2(right - aw, H * 0.5 + 16.0), _arena, HORIZONTAL_ALIGNMENT_LEFT, -1, as_,
		Color(UiStyle.CREAM, 0.9))
	if _twist != "":
		var tw := body.get_string_size(_twist, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var at := Vector2(W - 20.0 - tw, H + 14.0)
		draw_string_outline(body, at, _twist, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, UiStyle.INK)
		draw_string(body, at, _twist, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiStyle.JADE_LIGHT)
