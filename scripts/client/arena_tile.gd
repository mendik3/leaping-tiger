class_name ArenaTile
extends PanelContainer
## One choice in the Arena picker's grid (glossary: Arena): its round logo
## with the seal, its name in a pill that turns lacquer red when chosen, and
## one line about its Hazard. Styled like the fighter cards (FighterCard):
## warm on hover, glowing with a lacquer border when chosen. Client only.
## Emits `chosen` when clicked.

signal chosen(arena_id: String)

const LOGO := 96
const WIDTH := 172

var arena_id: String = ""
var _emblem: ArenaEmblem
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
	mouse_entered.connect(func() -> void:
		_hover = true
		_restyle())
	mouse_exited.connect(func() -> void:
		_hover = false
		_restyle())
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
