class_name InkMenuButton
extends Button
## A menu entry on a paper card: brush lettering in ink that, when the entry
## has focus (keyboard, gamepad or the mouse over it), gets a cinnabar brush
## stroke painted in behind it and turns cream. Hovering focuses, so the mouse
## and the keys never light up two entries at once. Client only, look only.
##
## With `tab` set it is a settings tab: the chosen one keeps a gold stroke
## under it.

## The smallest gold diamond drawn (px from its middle to a point).
const MIN_DIAMOND := 0.5

var size_px: int = 30
var tab := false
var note: String = ""  ## a small line under the label (the stub screens' "coming soon")

var _paint: float = 0.0  ## how much of the focus stroke is painted, 0..1
var _focused := false


func _init(label: String = "", font_size: int = 30) -> void:
	text = label
	size_px = font_size
	focus_mode = Control.FOCUS_ALL
	flat = true
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	# The Button draws no text of its own (see _draw); keep its colours clear.
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	add_theme_font_override("font", UiStyle.display_font())
	add_theme_font_size_override("font_size", font_size)


func _ready() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, size_px * 1.75 + (24.0 if note != "" else 0.0))
	mouse_entered.connect(func() -> void:
		if not disabled:
			grab_focus())
	focus_entered.connect(func() -> void:
		_focused = true
		MenuKit.tick())
	focus_exited.connect(func() -> void: _focused = false)
	pressed.connect(MenuKit.click)


func _process(delta: float) -> void:
	var want := 1.0 if _focused and not disabled else 0.0
	if not is_equal_approx(_paint, want):
		_paint = move_toward(_paint, want, delta * (6.0 if want > _paint else 9.0))
		queue_redraw()


func _draw() -> void:
	var font := UiStyle.display_font()
	var fs := UiStyle.fit_size(font, text, size_px, size.x - 40.0, 12)
	var mid := Vector2(size.x * 0.5, size.y * 0.5 - (11.0 if note != "" else 0.0))
	if tab and button_pressed:
		# The chosen tab: a gold stroke under its name.
		var w := minf(size.x - 10.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 30.0)
		UiStyle.draw_brush(self, Rect2(mid.x - w * 0.5, size.y - 14.0, w, 12.0), Color(UiStyle.GOLD, 0.95))
	if _paint > 0.0:
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w := minf(size.x - 30.0, tw + fs * 2.4)
		var h := minf(size.y * 1.9, fs * (2.1 if note != "" else 2.7))
		_band(Rect2(mid.x - w * 0.5, mid.y - h * 0.5, w, h), Color(UiStyle.LACQUER, 1.0), _paint)
		# Gold diamonds either side, landing as the stroke finishes.
		var a := clampf((_paint - 0.6) / 0.4, 0.0, 1.0)
		for diamond in diamonds(mid, w, _paint):
			draw_colored_polygon(diamond, Color(UiStyle.GOLD, a))
	var ink := UiStyle.INK
	if disabled:
		ink = Color(UiStyle.INK, 0.35)
	var colour := ink.lerp(UiStyle.CREAM, clampf(_paint * 1.6, 0.0, 1.0))
	if is_pressed() and not tab:
		colour = UiStyle.GOLD_LIGHT
	UiStyle.draw_centred(self, font, mid, text, fs, colour)
	if note != "":
		var nf := UiStyle.body_font()
		var nc := Color(UiStyle.INK, 0.55).lerp(Color(UiStyle.LACQUER_DARK, 0.95), clampf(_paint * 1.6, 0.0, 1.0))
		UiStyle.draw_centred(self, nf, Vector2(mid.x, size.y - 9.0), note, 13, nc)


## A band of ink behind the label: the brush stroke painted left to right,
## then again right to left over it, so both ends are heavy and the middle
## is solid (the stroke alone tapers to a dry tail).
## The gold diamonds either side of a focus stroke w px wide round mid, with
## the stroke `paint` of the way painted. Before the stroke finishes they
## have no size, and a zero-area or sub-pixel polygon can fail to
## triangulate (a 0.005 px one does: "Invalid polygon data"): none smaller
## than MIN_DIAMOND px.
static func diamonds(mid: Vector2, w: float, paint: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var r := 5.0 * clampf((paint - 0.6) / 0.4, 0.0, 1.0)
	if r < MIN_DIAMOND:
		return out
	for side: float in [-1.0, 1.0]:
		var at := Vector2(mid.x + side * (w * 0.5 + 6.0), mid.y)
		out.append(PackedVector2Array([at + Vector2(-r, 0), at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r)]))
	return out


func _band(rect: Rect2, tint: Color, paint: float) -> void:
	var p := ease(clampf(paint, 0.0, 1.0), 0.5)
	UiStyle.draw_brush(self, rect, tint, clampf(p * 1.6, 0.0, 1.0))
	var back := clampf(p * 1.6 - 0.6, 0.0, 1.0)
	if back <= 0.0:
		return
	draw_set_transform(Vector2(rect.position.x * 2.0 + rect.size.x, 0.0), 0.0, Vector2(-1, 1))
	UiStyle.draw_brush(self, rect, tint, back)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
