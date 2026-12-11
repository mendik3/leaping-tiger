class_name FighterCard
extends PanelContainer
## One fighter on the select screen: its emblem (the animal's spirit, a
## paper-cut over a splash of its own colour, from assets/icons/spirits/), a
## badge for its Signature, dots in the colours of the players who picked it,
## its name (its title, wrapped onto two lines and shrunk to fit, so every card
## keeps the same width) and, under it, the animal and its archetype. Client only. Emits `chosen` when clicked
## (or ui_accept on it) and `hovered` while the mouse is on it or it has the focus.

signal chosen(animal: String)
signal hovered(animal: String, inside: bool)

const PORTRAIT := 96
const WIDTH := 132  ## every card's width, whatever its name: twelve always fit the Room screen
const NAME_SIZE := 20  ## the name's font size, shrunk if its longest word would not fit
const SPIRITS := "res://assets/icons/spirits/%s.svg"
## The animals, archetypes and clubs as players read them: each id capitalised
## ("cricket_bat" -> "Cricket Bat"), a translation key (L10n).
const _WORD_KEYS: Array[String] = ["Panda", "Bear", "Rhino", "Elephant", "Tiger", "Monkey", "Crane",  # l10n
	"Kangaroo", "Rabbit", "Mouse", "Frog", "Duck", "Unicorn", "Heavy", "Medium", "Light",  # l10n
	"Bamboo", "Chopstick", "Cricket Bat", "Driver", "Frond", "Guitar", "Horn", "Paddle", "Pillar", "Rod",  # l10n
	"Salmon", "Staff", "Umbrella"]  # l10n


## The animal's kind ("Panda"), in the player's language.
static func species(animal: String) -> String:
	return L10n.t(animal.capitalize())


## The animal's archetype ("Heavy"), in the player's language.
static func archetype_title(animal: String) -> String:
	return L10n.t(Rules.archetype_of(animal).capitalize())


## The animal's Club ("Cricket Bat"), in the player's language.
static func club_title(animal: String) -> String:
	return L10n.t(String(Rules.animal(animal).get("club", "")).capitalize())

var animal: String = ""
var _spirit: Texture2D
var _emblem: Control
var _picked_by: Array[Color] = []
var _selected: bool = false
var _hover: bool = false
var _glow: float = 0.0  ## 0..1, eases in while hovered or chosen
var _time: float = 0.0
var _name_pill: PanelContainer
var _name_label: Label
var _lift: Tween


func setup(animal_name: String) -> void:
	animal = animal_name
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	_emblem = Control.new()
	custom_minimum_size = Vector2(WIDTH, 0)
	_emblem.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_emblem.draw.connect(_draw_emblem)
	box.add_child(_emblem)
	if ResourceLoader.exists(SPIRITS % animal):
		_spirit = load(SPIRITS % animal) as Texture2D
	var badge := SigIcon.new()
	badge.animal = animal
	badge.size = Vector2(40, 40)
	badge.position = Vector2(PORTRAIT - 36, PORTRAIT - 38)
	_emblem.add_child(badge)

	# The name sits in a rounded pill that turns lacquer red when chosen.
	_name_pill = PanelContainer.new()
	_name_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_pill.size_flags_horizontal = Control.SIZE_FILL
	box.add_child(_name_pill)
	_name_label = Label.new()
	_name_label.text = L10n.fighter_title(animal)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.max_lines_visible = 2
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var inner := WIDTH - 20 - 12
	_name_label.custom_minimum_size = Vector2(inner, 0)
	_name_label.add_theme_font_override("font", UiStyle.display_font())
	_name_label.add_theme_font_size_override("font_size", _fit_size(_name_label.text, inner))
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_pill.add_child(_name_label)
	var arch := Label.new()
	arch.text = "%s · %s" % [species(animal), archetype_title(animal)]
	arch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arch.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	arch.custom_minimum_size = Vector2(WIDTH - 20, 0)
	arch.theme_type_variation = &"NoteLabel"
	# Shrunk to fit rather than cut short ("Kangaroo · Medium" is the longest).
	arch.add_theme_font_size_override("font_size",
		UiStyle.fit_size(UiStyle.body_font(), arch.text, 13, WIDTH - 28, 9))
	arch.add_theme_color_override("font_color", Color(UiStyle.INK, 0.75))
	arch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(arch)

	# Hovered or focused (keys, gamepad) is one thing: lit.
	MenuKit.tile_focus(self, func(on: bool) -> void:
		_hover = on
		hovered.emit(animal, on)
		_restyle(), func() -> void: chosen.emit(animal))
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	_restyle()


## The name's font size: NAME_SIZE, or smaller until its longest word fits in width.
func _fit_size(text: String, width: float) -> int:
	var font := UiStyle.display_font()
	var fs := NAME_SIZE
	while fs > 12:
		var widest := 0.0
		for word in text.split(" "):
			widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if widest <= width:
			break
		fs -= 1
	return fs


func set_state(selected: bool, picked_by: Array[Color]) -> void:
	_selected = selected
	_picked_by = picked_by
	_restyle()
	_emblem.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(animal)
		accept_event()


func _process(delta: float) -> void:
	# The spirit glows up while hovered or chosen, and breathes gently.
	var target := 1.0 if (_hover or _selected) else 0.0
	if is_equal_approx(_glow, target) and target == 0.0:
		return
	_glow = move_toward(_glow, target, delta * 8.0)
	_time += delta
	_emblem.queue_redraw()


func _restyle() -> void:
	# A soft, rounded tile: warm when hovered, glowing when chosen.
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fbe3c0") if _selected else (Color("fcf1dc") if _hover else Color("f7ecd2"))
	box.border_color = UiStyle.LACQUER if _selected else (UiStyle.GOLD if _hover else Color(UiStyle.PAPER_EDGE, 0.55))
	box.set_border_width_all(4 if _selected else (3 if _hover else 2))
	box.set_corner_radius_all(28)
	box.corner_detail = 14
	box.anti_aliasing = true
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	if _selected:
		box.shadow_color = Color(UiStyle.LACQUER, 0.5)
		box.shadow_size = 12
	elif _hover:
		box.shadow_color = Color(UiStyle.GOLD, 0.55)
		box.shadow_size = 10
	else:
		box.shadow_color = Color(0, 0, 0, 0.12)
		box.shadow_size = 4
		box.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", box)
	if _name_pill != null:
		var pill := StyleBoxFlat.new()
		pill.bg_color = UiStyle.LACQUER if _selected else Color(UiStyle.GOLD, 0.28 if _hover else 0.0)
		pill.set_corner_radius_all(16)
		pill.anti_aliasing = true
		pill.content_margin_left = 6
		pill.content_margin_right = 6
		pill.content_margin_top = 1
		pill.content_margin_bottom = 3
		_name_pill.add_theme_stylebox_override("panel", pill)
		_name_label.add_theme_color_override("font_color", UiStyle.CREAM if _selected else UiStyle.INK)
	# Lift: hovered cards grow a little, with a soft overshoot.
	var target := Vector2.ONE * (1.06 if _hover else (1.03 if _selected else 1.0))
	if is_inside_tree() and not scale.is_equal_approx(target):
		if _lift != null:
			_lift.kill()
		_lift = create_tween()
		_lift.tween_property(self, "scale", target, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif not is_inside_tree():
		scale = target


## The emblem: the animal's spirit over its splash of colour, and one dot per
## player who picked this fighter, in their colour. Hovered or chosen, a warm
## halo breathes behind it and the spirit swells a touch; chosen, a lacquer
## ring closes round it.
func _draw_emblem() -> void:
	var c := _emblem.size * 0.5
	var r := minf(_emblem.size.x, _emblem.size.y) * 0.5
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	if _glow > 0.0:
		_emblem.draw_circle(c, r * (0.94 + 0.06 * pulse), Color(UiStyle.GOLD, 0.22 * _glow))
	if _selected:
		_emblem.draw_arc(c, r - 1.5, 0.0, TAU, 64, UiStyle.LACQUER, 3.0, true)
	if _spirit != null:
		var side := 2.0 * r * (1.0 + 0.05 * _glow * (0.5 + 0.5 * pulse))
		var rect := Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
		_emblem.draw_texture_rect(_spirit, rect, false, Color(1, 1, 1).lerp(Color(1.08, 1.06, 1.02), _glow))
	for i in _picked_by.size():
		var at := Vector2(12.0 + 18.0 * i, 12.0)
		_emblem.draw_circle(at, 8.0, Color.WHITE)
		_emblem.draw_circle(at, 6.5, _picked_by[i])
