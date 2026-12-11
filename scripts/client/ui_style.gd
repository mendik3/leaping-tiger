class_name UiStyle
extends RefCounted
## The game's look for text, menus and HUD, all in one place: rice paper, ink,
## cinnabar lacquer, imperial gold and jade, for an ink-and-bamboo kung fu mood.
## Client only.
##
## Fonts (assets/fonts/, SIL OFL, see its README):
## - display_font(): Shojumaru, a brushed Latin display face, for titles,
##   buttons, Round numbers, banners, countdown and the name tags;
## - glyph_font(): Ma Shan Zheng, a Chinese brush (kaishu) face, for the
##   characters on seals and the CJK fallback of the other two;
## - body_font(): Nunito ExtraBold, warm and rounded, for running text
##   (captions, help, descriptions) where readability comes first.
## Each falls back to Ma Shan Zheng, then to the system's kaishu/symbol fonts
## (traditional 壽 閃 飛 滾 衝 and arrows are not in the shipped faces).
##
## Text art (assets/text_art/, made by tools/text_art/gen_text_art.py): a worn
## seal, an ink brush stroke and an ink splash (white, tinted here) and a
## paper scroll, for the Round banners and name tags.

# Palette.
const PAPER := Color("f3e6c8")  ## rice paper
const PAPER_EDGE := Color("c9a66b")
const CREAM := Color("fff4dc")  ## text on ink or lacquer
const INK := Color("1e1a16")  ## ink black
const INK_WASH := Color(0.07, 0.055, 0.045, 0.78)  ## translucent ink behind HUD text
const LACQUER := Color("a3271f")  ## cinnabar red, seals and headings
const LACQUER_HOT := Color("c4372b")
const LACQUER_DARK := Color("6e1712")
const GOLD := Color("e0b04a")  ## imperial gold
const GOLD_LIGHT := Color("ffd97a")  ## gold text on ink
const JADE := Color("3f8f6b")
const JADE_LIGHT := Color("8fdcb4")  ## jade text on ink
## The four player slots' colours (name tags, sashes, Balance rings): cinnabar,
## lapis, gold and jade, bright enough to read on ink.
const SLOT_COLORS: Array[Color] = [Color("e8574b"), Color("4f8fe6"), Color("f2c14e"), Color("4fc287")]

# Font sizes.
const SIZE_TITLE := 46
const SIZE_HEADING := 30
const SIZE_BODY := 20
const SIZE_CAPTION := 15
const SIZE_HUD := 22

const DISPLAY_FONT := "res://assets/fonts/shojumaru/Shojumaru-Regular.ttf"
const GLYPH_FONT := "res://assets/fonts/mashanzheng/MaShanZheng-Regular.ttf"
const BODY_FONT := "res://assets/fonts/nunito/Nunito-Variable.ttf"
const BODY_WEIGHT := 800
const TEXT_ART := "res://assets/text_art/%s.svg"
## The system's fonts, last in every fallback chain: brush faces, then symbols.
const SYSTEM_FALLBACK: PackedStringArray = ["Kaiti TC", "Kaiti SC", "STKaiti", "KaiTi", "BiauKai", "AR PL UKai TW",
	"Noto Serif CJK TC", "Noto Sans CJK TC", "Songti TC", "Apple Symbols", "Noto Sans Symbols2", "DejaVu Sans",
	"sans-serif"]
const NUMERALS := ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

static var _display: Font = null
static var _glyph: Font = null
static var _body: Font = null
static var _art: Dictionary = {}


## The display face (Shojumaru), with brush CJK and system fallbacks.
static func display_font() -> Font:
	if _display == null:
		var f := FontVariation.new()
		f.base_font = load(DISPLAY_FONT) as FontFile
		f.fallbacks = [glyph_font()]
		_display = f
	return _display


## The Chinese brush face (Ma Shan Zheng) for seal characters.
static func glyph_font() -> Font:
	if _glyph == null:
		var f := FontVariation.new()
		f.base_font = load(GLYPH_FONT) as FontFile
		var sys := SystemFont.new()
		sys.font_names = SYSTEM_FALLBACK
		sys.font_weight = 600
		f.fallbacks = [sys]
		_glyph = f
	return _glyph


## The body face (Nunito, extra bold), with the same fallbacks.
static func body_font() -> Font:
	if _body == null:
		var f := FontVariation.new()
		f.base_font = load(BODY_FONT) as FontFile
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): BODY_WEIGHT}
		f.fallbacks = [glyph_font()]
		_body = f
	return _body


## The font most drawn text uses (kept for its many callers): the display face.
static func brush_font() -> Font:
	return display_font()


## One of the text-art textures by name: seal, brush, splash or scroll.
static func art(name: String) -> Texture2D:
	if not _art.has(name):
		_art[name] = load(TEXT_ART % name) as Texture2D
	return _art[name]


## n in Chinese numerals (一, 二 … 十, 十一 … 九十九), for Round seals.
static func numeral(n: int) -> String:
	if n <= 10:
		return NUMERALS[clampi(n, 0, 10)]
	if n < 20:
		return "十" + NUMERALS[n % 10]
	n = mini(n, 99)
	return NUMERALS[n / 10] + "十" + (NUMERALS[n % 10] if n % 10 != 0 else "")


## The largest size up to `size` (down to `smallest`) at which text fits `width`.
static func fit_size(font: Font, text: String, size: int, width: float, smallest: int = 10) -> int:
	while size > smallest and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	return size


## Draws text centred on `centre` (both ways), with an outline if `edge_w` > 0.
static func draw_centred(canvas: CanvasItem, font: Font, centre: Vector2, text: String, size: int, fill: Color,
		edge: Color = Color(0, 0, 0, 0), edge_w: int = 0) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(centre.x - w * 0.5, centre.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5)
	if edge_w > 0 and edge.a > 0.0:
		canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge_w, edge)
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fill)


## Draws one of the white text-art textures, tinted, centred and turned.
static func draw_art(canvas: CanvasItem, name: String, centre: Vector2, size: Vector2, tint: Color,
		turn_deg: float = 0.0) -> void:
	canvas.draw_set_transform(centre, deg_to_rad(turn_deg), Vector2.ONE)
	canvas.draw_texture_rect(art(name), Rect2(-size * 0.5, size), false, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws a texture filling rect, cut to a rounded rectangle with corner radius
## `radius` (half the shorter side: a circle or a pill). For the menu art
## (portraits, Arena splashes).
static func draw_texture_rounded(canvas: CanvasItem, tex: Texture2D, rect: Rect2, radius: float,
		tint: Color = Color.WHITE, steps: int = 10) -> void:
	radius = clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	if radius < 0.5:
		canvas.draw_texture_rect(tex, rect, false, tint)
		return
	var points := PackedVector2Array()
	var corners: Array[Vector2] = [rect.end - Vector2(radius, radius),
		Vector2(rect.position.x + radius, rect.end.y - radius), rect.position + Vector2(radius, radius),
		Vector2(rect.end.x - radius, rect.position.y + radius)]
	for c in 4:
		for i in steps:  # each arc stops a step short: where it ends, the next one starts
			var a := (float(c) + float(i) / steps) * PI * 0.5
			points.append(corners[c] + Vector2(cos(a), sin(a)) * radius)
	var uvs := PackedVector2Array()
	for p: Vector2 in points:
		uvs.append((p - rect.position) / rect.size)
	canvas.draw_polygon(points, PackedColorArray([tint]), uvs, tex)


## An ink brush stroke painted left to right: `paint` 0..1 shows that share of
## it, from the heavy landing to the dry tail.
static func draw_brush(canvas: CanvasItem, rect: Rect2, tint: Color, paint: float = 1.0) -> void:
	var tex := art("brush")
	var p := clampf(paint, 0.0, 1.0)
	if p <= 0.0:
		return
	var src := Rect2(0, 0, tex.get_width() * p, tex.get_height())
	canvas.draw_texture_rect_region(tex, Rect2(rect.position, Vector2(rect.size.x * p, rect.size.y)), src, tint)


## The theme for the menu and Room screens: paper panels, lacquer buttons.
static func panel_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = SIZE_BODY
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
	# Label variations: set a Label's theme_type_variation to one of these.
	_variation(t, "TitleLabel", "Label", display_font(), SIZE_TITLE, LACQUER)
	_variation(t, "HeadingLabel", "Label", display_font(), SIZE_HEADING, LACQUER)
	var caption := FontVariation.new()
	caption.base_font = body_font()
	caption.spacing_glyph = 1
	_variation(t, "CaptionLabel", "Label", caption, SIZE_CAPTION, Color(LACQUER, 0.85))
	_variation(t, "NoteLabel", "Label", body_font(), 14, Color(INK, 0.72))
	for kind: String in ["Button", "OptionButton"]:
		t.set_font("font", kind, display_font())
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


## The HUD theme: the display font, a size that reads over the Arena and an
## ink outline on every label; HUD labels set their own colours. "HudNote" is
## the body face for running text (the controls help).
static func hud_theme() -> Theme:
	var t := Theme.new()
	t.default_font = display_font()
	t.default_font_size = SIZE_HUD
	t.set_color("font_color", "Label", CREAM)
	t.set_constant("outline_size", "Label", 7)
	t.set_color("font_outline_color", "Label", Color(INK, 0.92))
	_variation(t, "HudNote", "Label", body_font(), 15, Color(CREAM, 0.88))
	t.set_font("normal_font", "RichTextLabel", body_font())
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_color("default_color", "RichTextLabel", Color(CREAM, 0.9))
	t.set_constant("outline_size", "RichTextLabel", 6)
	t.set_color("font_outline_color", "RichTextLabel", Color(INK, 0.9))
	return t


static func _variation(t: Theme, name: String, base: String, font: Font, size: int, colour: Color) -> void:
	t.set_type_variation(name, base)
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, colour)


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


## Draws a red seal stamp (the worn cinnabar seal with one cream character)
## of half-size `half` on a canvas item, turned by `turn_deg`.
static func draw_seal(canvas: CanvasItem, centre: Vector2, half: float, glyph: String, turn_deg: float,
		alpha: float, ink: Color = LACQUER, letter: Color = CREAM) -> void:
	canvas.draw_set_transform(centre, deg_to_rad(turn_deg), Vector2.ONE)
	canvas.draw_texture_rect(art("seal"), Rect2(-half, -half, half * 2.0, half * 2.0), false, Color(ink, 0.95 * alpha))
	var font := glyph_font()
	var chars := glyph.length()
	var fs := maxi(1, int(half * (1.45 if chars <= 1 else 1.9 / chars)))
	var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(-w * 0.5, (font.get_ascent(fs) - font.get_descent(fs)) * 0.5 - half * 0.04)
	canvas.draw_string(font, at, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(letter, alpha))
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


## A rounded box in the game's style: fill, border, border width, corner radius.
static func box(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	return _box(fill, border, width, radius)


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
