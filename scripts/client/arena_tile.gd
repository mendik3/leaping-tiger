class_name ArenaTile
extends PanelContainer
## One choice in the Arena picker's grid (glossary: Arena): its splash (from
## assets/art/arenas/, AI-made from the game's own render of it, ADR 0018) with
## its round logo and seal set over the splash's corner, or the logo alone where
## there is no splash (Random), its name in a pill that turns lacquer red when chosen, and
## one line about its Hazard. Styled like the fighter cards (FighterCard):
## warm on hover, glowing with a lacquer border when chosen. Client only.
## Emits `chosen` when clicked.

signal chosen(arena_id: String)

const LOGO := 96
const WIDTH := 172
const SPLASHES := "res://assets/art/arenas/%s.jpg"
const SPLASH := Vector2(156, 88)  ## the splash's size on the tile (16:9)
const SPLASH_LOGO := 50  ## the logo's size over a splash's lower left corner
const SPLASH_DROP := 12  ## how far that logo hangs below the splash

var arena_id: String = ""
var _emblem: ArenaEmblem
var _splash: Texture2D
var _header: Control
var _name_pill: PanelContainer
var _name_label: Label
var _selected: bool = false
var _hover: bool = false
var _glow: float = 0.0
var _lift: Tween


func setup(id: String) -> void:
	arena_id = id
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# One width for every tile, so the grid reads as a set.
	custom_minimum_size = Vector2(WIDTH, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_emblem = ArenaEmblem.new()
	_emblem.arena_id = id
	if ResourceLoader.exists(SPLASHES % id):
		_splash = load(SPLASHES % id) as Texture2D
	if _splash != null:
		# The splash on top, the logo (no seal: too small) over its lower left corner.
		_header = Control.new()
		_header.custom_minimum_size = Vector2(SPLASH.x, SPLASH.y + SPLASH_DROP)
		_header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_header.draw.connect(_draw_splash)
		box.add_child(_header)
		_emblem.seal = false
		_emblem.size = Vector2(SPLASH_LOGO, SPLASH_LOGO)
		_emblem.position = Vector2(-6, SPLASH.y + SPLASH_DROP - SPLASH_LOGO)
		_header.add_child(_emblem)
	else:
		_emblem.custom_minimum_size = Vector2(LOGO, LOGO)
		_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(_emblem)
	_name_pill = PanelContainer.new()
	_name_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_name_pill)
	_name_label = Label.new()
	_name_label.text = ArenaEmblem.title_of(id)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_override("font", UiStyle.display_font())
	_name_label.add_theme_font_size_override("font_size", 18)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_pill.add_child(_name_label)
	var blurb := Label.new()
	blurb.text = ArenaEmblem.line_of(id)
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(WIDTH - 24, 0)
	blurb.theme_type_variation = &"NoteLabel"
	blurb.add_theme_font_size_override("font_size", 14)
	blurb.add_theme_color_override("font_color", Color(UiStyle.INK, 0.72))
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(blurb)
	tooltip_text = "%s: %s" % [_name_label.text, blurb.text] if blurb.text != "" else _name_label.text
	MenuKit.tile_focus(self, func(on: bool) -> void:
		_hover = on
		_restyle(), func() -> void: chosen.emit(arena_id))
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	_restyle()


func set_selected(on: bool) -> void:
	_selected = on
	_restyle()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(arena_id)
		accept_event()


func _process(delta: float) -> void:
	var target := 1.0 if (_hover or _selected) else 0.0
	if not is_equal_approx(_glow, target):
		_glow = move_toward(_glow, target, delta * 5.0)
		_emblem.glow = _glow
		if _header != null:
			_header.queue_redraw()


## The splash, rounded, brightening a touch while hovered or chosen, with a thin
## paper edge (gold when lit).
func _draw_splash() -> void:
	var rect := Rect2(Vector2.ZERO, SPLASH)
	UiStyle.draw_texture_rounded(_header, _splash, rect, 14.0, Color(1, 1, 1).lerp(Color(1.1, 1.08, 1.04), _glow))
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.set_corner_radius_all(14)
	edge.corner_detail = 10
	edge.anti_aliasing = true
	edge.set_border_width_all(2)
	edge.border_color = Color(UiStyle.PAPER_EDGE, 0.8).lerp(UiStyle.GOLD, _glow)
	_header.draw_style_box(edge, rect)


func _restyle() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fbe3c0") if _selected else (Color("fcf1dc") if _hover else Color("f7ecd2"))
	box.border_color = UiStyle.LACQUER if _selected else (UiStyle.GOLD if _hover else Color(UiStyle.PAPER_EDGE, 0.55))
	box.set_border_width_all(4 if _selected else (3 if _hover else 2))
	box.set_corner_radius_all(24)
	box.corner_detail = 12
	box.anti_aliasing = true
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 10
	box.content_margin_bottom = 8
	if _selected:
		box.shadow_color = Color(UiStyle.LACQUER, 0.45)
		box.shadow_size = 10
	elif _hover:
		box.shadow_color = Color(UiStyle.GOLD, 0.55)
		box.shadow_size = 10
	else:
		box.shadow_color = Color(0, 0, 0, 0.12)
		box.shadow_size = 4
		box.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", box)
	var pill := StyleBoxFlat.new()
	pill.bg_color = UiStyle.LACQUER if _selected else Color(UiStyle.GOLD, 0.28 if _hover else 0.0)
	pill.set_corner_radius_all(14)
	pill.anti_aliasing = true
	pill.content_margin_left = 12
	pill.content_margin_right = 12
	pill.content_margin_top = 1
	pill.content_margin_bottom = 3
	_name_pill.add_theme_stylebox_override("panel", pill)
	_name_label.add_theme_color_override("font_color", UiStyle.CREAM if _selected else UiStyle.INK)
	var target := Vector2.ONE * (1.06 if _hover else (1.02 if _selected else 1.0))
	if is_inside_tree() and not scale.is_equal_approx(target):
		if _lift != null:
			_lift.kill()
		_lift = create_tween()
		_lift.tween_property(self, "scale", target, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif not is_inside_tree():
		scale = target
