class_name UiStyle
extends RefCounted
## The game's look for menus and HUD: rice paper, red lacquer, gold trim and a
## brush-style font, for an ink-and-bamboo kung fu mood. Client only. Fonts are
## the system's own (no font files ship with the game), tried in order.

const PAPER := Color("f3e6c8")
const PAPER_EDGE := Color("c9a66b")
const INK := Color("1e1a16")
const LACQUER := Color("a3271f")
const LACQUER_HOT := Color("c4372b")
const LACQUER_DARK := Color("6e1712")
const GOLD := Color("e0b04a")
const JADE := Color("3f8f6b")
const CREAM := Color("fff4dc")

## Brush (kaishu) faces first, then any CJK serif, then the default serif.
const BRUSH_FONTS: PackedStringArray = ["Kaiti SC", "STKaiti", "KaiTi", "BiauKai", "AR PL UKai CN",
	"AR PL UKai TW", "Noto Serif CJK SC", "Songti SC", "SimSun", "serif"]

static var _font: SystemFont = null


## The brush font, made once.
static func brush_font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = BRUSH_FONTS
		_font.font_weight = 600
		_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return _font


## The theme for the menu and Room screens: paper panels, lacquer buttons.
static func panel_theme() -> Theme:
	var t := Theme.new()
	t.default_font = brush_font()
	t.default_font_size = 21
	var panel := _box(PAPER, PAPER_EDGE, 3, 30)
	panel.corner_detail = 16
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 22
	panel.content_margin_bottom = 22
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 14
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_color("font_color", "Label", INK)
	for kind: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, _box(LACQUER, GOLD, 2, 20))
		t.set_stylebox("hover", kind, _box(LACQUER_HOT, GOLD, 2, 20))
		t.set_stylebox("pressed", kind, _box(LACQUER_DARK, GOLD, 2, 20))
		t.set_stylebox("focus", kind, _box(Color(0, 0, 0, 0), CREAM, 2, 20))
		t.set_stylebox("disabled", kind, _box(Color("8a7a66"), Color("b8a88c"), 2, 20))
		t.set_color("font_color", kind, CREAM)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_focus_color", kind, CREAM)
		t.set_color("font_disabled_color", kind, Color("e8dcc4"))
	t.set_stylebox("normal", "LineEdit", _box(Color("fffaf0"), PAPER_EDGE, 2, 16))
	t.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0), LACQUER, 2, 16))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.45))
	t.set_color("caret_color", "LineEdit", LACQUER)
	var clear := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(state, "CheckBox", clear)
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_hover_color", "CheckBox", LACQUER)
	t.set_color("font_pressed_color", "CheckBox", INK)
	t.set_color("font_hover_pressed_color", "CheckBox", LACQUER)
	t.set_stylebox("panel", "PopupMenu", _box(PAPER, PAPER_EDGE, 2, 14))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", LACQUER)
	t.set_stylebox("hover", "PopupMenu", _box(Color(LACQUER, 0.15), Color(0, 0, 0, 0), 0, 3))
	return t


## The HUD theme: the brush font, a size that reads over the Arena and a dark
## outline on labels; HUD labels set their own colours.
static func hud_theme() -> Theme:
	var t := Theme.new()
	t.default_font = brush_font()
	t.default_font_size = 22
	t.set_constant("outline_size", "Label", 6)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	return t


## A gold-and-lacquer fill for bars (the charge bar).
static func bar_fill(color: Color) -> StyleBoxFlat:
	var b := _box(color, GOLD, 1, 4)
	return b


static func bar_back() -> StyleBoxFlat:
	return _box(Color(0.08, 0.06, 0.05, 0.6), Color(GOLD, 0.6), 1, 4)


## A seal stamp's scale as it slams down: big, then a little overshoot.
## st runs 0..1 over the slam.
static func slam(st: float) -> float:
	return 1.0 + 1.3 * pow(1.0 - st, 3.0) - 0.12 * sin(st * PI) * (1.0 - st)


## Draws a red seal stamp (a square with a cream border and one character)
## of half-size `half` on a canvas item, turned by `turn_deg`.
static func draw_seal(canvas: CanvasItem, centre: Vector2, half: float, glyph: String, turn_deg: float,
		alpha: float) -> void:
	canvas.draw_set_transform(centre, deg_to_rad(turn_deg), Vector2.ONE)
	var seal := Rect2(-half, -half, half * 2.0, half * 2.0)
	canvas.draw_rect(seal, Color(LACQUER, 0.95 * alpha))
	canvas.draw_rect(seal.grow(-half * 0.1), Color(CREAM, 0.9 * alpha), false, maxf(2.0, half * 0.06))
	var font := brush_font()
	var fs := maxi(1, int(half * 1.35))
	var size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	canvas.draw_string(font, Vector2(-size.x * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(CREAM, alpha))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The one button a screen is about (Create room, Start match): a big gold
## pill with lacquer lettering and a warm glow. Disabled, it goes flat paper.
static func style_hero_button(b: Button, font_size: int = 30) -> void:
	var normal := _box(GOLD, LACQUER, 3, 36)
	normal.shadow_color = Color(GOLD, 0.55)
	normal.shadow_size = 14
	var hover := _box(Color("f3cc6a"), LACQUER_HOT, 3, 36)
	hover.shadow_color = Color(Color("ffd877"), 0.8)
	hover.shadow_size = 22
	var pressed := _box(Color("c9962f"), LACQUER_DARK, 3, 36)
	pressed.shadow_color = Color(GOLD, 0.4)
	pressed.shadow_size = 6
	var disabled := _box(Color(PAPER_EDGE, 0.35), Color(PAPER_EDGE, 0.8), 2, 36)
	for box: StyleBoxFlat in [normal, hover, pressed, disabled]:
		box.content_margin_top = 12
		box.content_margin_bottom = 14
		box.corner_detail = 16
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 36))
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_color", LACQUER_DARK)
	b.add_theme_color_override("font_hover_color", LACQUER)
	b.add_theme_color_override("font_pressed_color", LACQUER_DARK)
	b.add_theme_color_override("font_focus_color", LACQUER_DARK)
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.5))
	b.add_theme_font_size_override("font_size", font_size)


## A secondary button (Join, Leave room): a lacquer outline on the paper.
static func style_quiet_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(Color(LACQUER, 0.04), Color(LACQUER, 0.7), 2, 24))
	b.add_theme_stylebox_override("hover", _box(Color(LACQUER, 0.12), LACQUER, 2, 24))
	b.add_theme_stylebox_override("pressed", _box(Color(LACQUER, 0.2), LACQUER_DARK, 2, 24))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 24))
	b.add_theme_color_override("font_color", LACQUER)
	b.add_theme_color_override("font_hover_color", LACQUER_HOT)
	b.add_theme_color_override("font_pressed_color", LACQUER_DARK)
	b.add_theme_color_override("font_focus_color", LACQUER)


static func _box(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(radius)
	b.content_margin_left = 12 + radius / 3
	b.content_margin_right = 12 + radius / 3
	b.content_margin_top = 6
	b.content_margin_bottom = 6
	b.anti_aliasing = true
	return b
