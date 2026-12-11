class_name WackoToggle
extends Control
## The Room's big "Wacko mode" switch, which turns Twists on or off (glossary:
## Twist). A dizzy panda face with two green spiral eyes: when on, the eyes
## spin, the face wobbles and the tile glows jade. Client only. Mirrors the bits
## of CheckBox the client uses: `toggled`, `button_pressed`, set_pressed_no_signal().

signal toggled(on: bool)

const FACE_R := 40.0

var button_pressed: bool = false:
	set(v):
		button_pressed = v
		queue_redraw()

var _hover: bool = false
var _t: float = 0.0
var _spin: float = 0.0
var _boing: float = 0.0  ## a squash on click, 1 -> 0


func _init() -> void:
	custom_minimum_size = Vector2(0, 108)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("Twists: random happenings mid-round (coconuts, quakes, peaches, the gong)")
	MenuKit.tile_focus(self, func(on: bool) -> void:
		_hover = on
		queue_redraw(), _flip)


func set_pressed_no_signal(on: bool) -> void:
	button_pressed = on


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_flip()
		accept_event()


func _flip() -> void:
	button_pressed = not button_pressed
	_boing = 1.0
	toggled.emit(button_pressed)


func _process(delta: float) -> void:
	_t += delta
	_spin += delta * (7.0 if button_pressed else (1.2 if _hover else 0.0))
	_boing = maxf(0.0, _boing - delta * 3.0)
	if button_pressed or _hover or _boing > 0.0:
		queue_redraw()


func _draw() -> void:
	var on := button_pressed
	var r := Rect2(Vector2.ZERO, size)
	# The tile: jade and glowing when on, quiet paper when off.
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(40)
	box.corner_detail = 16
	box.anti_aliasing = true
	if on:
		var glow := 0.5 + 0.5 * sin(_t * 3.0)
		box.bg_color = Color("2f7d5a")
		box.border_color = Color("8ff0b5").lerp(UiStyle.GOLD, glow * 0.5)
		box.set_border_width_all(4)
		box.shadow_color = Color(Color("5fe39a"), 0.35 + 0.25 * glow)
		box.shadow_size = 16
	else:
		box.bg_color = Color("efe2c2") if _hover else Color("f6ebd2")
		box.border_color = UiStyle.GOLD if _hover else Color(UiStyle.PAPER_EDGE, 0.8)
		box.set_border_width_all(3)
		box.shadow_color = Color(0, 0, 0, 0.12)
		box.shadow_size = 4
	draw_style_box(box, r)

	var centre := Vector2(18.0 + FACE_R + 6.0, size.y * 0.5)
	_draw_panda(centre, on)

	var font := UiStyle.brush_font()
	var x := centre.x + FACE_R + 22.0
	var title := tr("WACKO MODE")
	# As big as fits the tile, up to 34.
	var room_w := size.x - x - 20.0
	var title_size := 28
	while title_size > 16 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > room_w:
		title_size -= 1
	var title_col := Color("fff6c8") if on else UiStyle.LACQUER
	var bob := sin(_t * 9.0) * 2.5 if on else 0.0
	# Each letter jiggles on its own when on: wacko. Right-to-left text (Hebrew)
	# is drawn whole: letter by letter it would come out backwards.
	var pen := x
	if L10n.is_rtl():
		draw_string_outline(font, Vector2(x, size.y * 0.5 - 6.0 + bob * 0.3), title, HORIZONTAL_ALIGNMENT_LEFT, -1,
			title_size, 6, Color(UiStyle.INK, 0.6) if on else Color(0, 0, 0, 0))
		draw_string(font, Vector2(x, size.y * 0.5 - 6.0 + bob * 0.3), title, HORIZONTAL_ALIGNMENT_LEFT, -1,
			title_size, title_col)
	for i in (0 if L10n.is_rtl() else title.length()):
		var ch := title[i]
		var dy := sin(_t * 10.0 + i * 0.9) * 3.0 if on else 0.0
		draw_string_outline(font, Vector2(pen, size.y * 0.5 - 6.0 + dy + bob * 0.3), ch, HORIZONTAL_ALIGNMENT_LEFT, -1,
			title_size, 6, Color(UiStyle.INK, 0.6) if on else Color(0, 0, 0, 0))
		draw_string(font, Vector2(pen, size.y * 0.5 - 6.0 + dy + bob * 0.3), ch, HORIZONTAL_ALIGNMENT_LEFT, -1,
			title_size, title_col)
		pen += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var sub := tr("ON · chaos!") if on else tr("OFF · tap for chaos")
	# Shrinks to fit the tile, like the title.
	var sub_size := 18
	font = UiStyle.body_font()
	while sub_size > 11 and font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size).x > room_w:
		sub_size -= 1
	draw_string(font, Vector2(x, size.y * 0.5 + 28.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size,
		Color("d8ffe6") if on else Color(UiStyle.INK, 0.6))


func _draw_panda(c: Vector2, on: bool) -> void:
	var wob := sin(_t * 6.0) * 0.12 if on else 0.0
	var squash := 1.0 + 0.18 * _boing * sin(_boing * 14.0)
	draw_set_transform(c, wob, Vector2(squash, 2.0 - squash))
	var r := FACE_R
	var black := Color("1c1a1a")
	# Ears, then the head.
	for s: float in [-1.0, 1.0]:
		draw_circle(Vector2(s * r * 0.72, -r * 0.72), r * 0.32, black)
	draw_circle(Vector2.ZERO, r, Color("fbfaf4"))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(black, 0.25), 2.0, true)
	# Eye patches, tilted like a panda's, with the green spirals in them.
	for s: float in [-1.0, 1.0]:
		var at := Vector2(s * r * 0.38, -r * 0.08)
		draw_set_transform(c + at.rotated(wob) * Vector2(squash, 2.0 - squash), wob + s * 0.5, Vector2(squash, 2.0 - squash))
		_ellipse(Vector2.ZERO, r * 0.3, r * 0.22, black)
		draw_set_transform(c + at.rotated(wob) * Vector2(squash, 2.0 - squash), wob, Vector2(squash, 2.0 - squash))
		_spiral_eye(r * 0.21, s, on)
	draw_set_transform(c, wob, Vector2(squash, 2.0 - squash))
	# Nose and a wobbly grin.
	_ellipse(Vector2(0, r * 0.22), r * 0.12, r * 0.08, black)
	var grin := PackedVector2Array()
	for k in 17:
		var f := float(k) / 16.0
		var gx := lerpf(-r * 0.32, r * 0.32, f)
		var gy := r * 0.42 + sin(f * PI) * r * 0.14 + (sin(f * TAU * 3.0 + _t * 12.0) * r * 0.035 if on else 0.0)
		grin.append(Vector2(gx, gy))
	draw_polyline(grin, black, 3.0, true)
	if on:
		# A tongue poking out of the dizzy grin.
		_ellipse(Vector2(r * 0.08, r * 0.6), r * 0.09, r * 0.11, Color("e86a7a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _spiral_eye(radius: float, turn: float, on: bool) -> void:
	var green := Color("4cff7a") if on else Color("3fbf5f")
	draw_circle(Vector2.ZERO, radius, Color("0f2a17"))
	var pts := PackedVector2Array()
	var n := 44
	for k in n:
		var f := float(k) / float(n - 1)
		var ang := turn * (f * TAU * 2.6 + _spin)
		pts.append(Vector2(cos(ang), sin(ang)) * radius * (0.08 + 0.9 * f))
	draw_polyline(pts, green, maxf(2.0, radius * 0.16), true)
	if on:
		draw_circle(Vector2.ZERO, radius * 1.15, Color(green, 0.18))


func _ellipse(at: Vector2, rx: float, ry: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * float(k) / 24.0
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, colour)
