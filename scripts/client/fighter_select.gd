class_name FighterSelect
extends VBoxContainer
## The Room's fighter select: a card per animal (FighterCard) and, under it,
## the details of the hovered or chosen one: archetype, club, trait and its
## Signature with its icon. Client only. Emits `chosen` when a card is clicked.

signal chosen(animal: String)

const COLUMNS := 6

var _cards: Dictionary = {}  ## animal -> FighterCard
var _mine: String = ""
var _hovered: String = ""
var _icon: SigIcon
var _title: Label
var _facts: Label
var _sig: Label


## animals: in display order. _make_model is unused: the cards show each
## animal's spirit emblem, not its 3D model.
func setup(animals: Array[String], _make_model: Callable = Callable()) -> void:
	add_theme_constant_override("separation", 10)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	add_child(grid)
	for a in animals:
		var card := FighterCard.new()
		grid.add_child(card)
		card.setup(a)
		card.chosen.connect(func(n: String) -> void: chosen.emit(n))
		card.hovered.connect(_on_hover)
		_cards[a] = card

	# The details sit on a soft rounded tray, the icon at its rounded end.
	var tray := PanelContainer.new()
	var tray_box := StyleBoxFlat.new()
	tray_box.bg_color = Color("fcf3e0")
	tray_box.border_color = Color(UiStyle.GOLD, 0.7)
	tray_box.set_border_width_all(2)
	tray_box.set_corner_radius_all(56)
	tray_box.corner_detail = 16
	tray_box.anti_aliasing = true
	tray_box.content_margin_left = 8
	tray_box.content_margin_right = 30
	tray_box.content_margin_top = 8
	tray_box.content_margin_bottom = 8
	tray_box.shadow_color = Color(0, 0, 0, 0.1)
	tray_box.shadow_size = 5
	tray_box.shadow_offset = Vector2(0, 2)
	tray.add_theme_stylebox_override("panel", tray_box)
	add_child(tray)
	var details := HBoxContainer.new()
	details.add_theme_constant_override("separation", 16)
	details.custom_minimum_size = Vector2(0, 96)
	tray.add_child(details)
	_icon = SigIcon.new()
	_icon.custom_minimum_size = Vector2(84, 84)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	details.add_child(_icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 2)
	details.add_child(text)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", UiStyle.LACQUER)
	text.add_child(_title)
	_facts = Label.new()
	_facts.add_theme_font_size_override("font_size", 19)
	text.add_child(_facts)
	_sig = Label.new()
	_sig.add_theme_font_size_override("font_size", 19)
	_sig.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sig.custom_minimum_size = Vector2(560, 0)
	text.add_child(_sig)
	_show(animals[0] if not animals.is_empty() else "")


## mine: the local player's animal. picks: animal -> Array[Color] of the
## players (their slot colours) who picked it.
func set_picks(mine: String, picks: Dictionary) -> void:
	_mine = mine
	for a: String in _cards:
		var colours: Array[Color] = []
		colours.assign(picks.get(a, []))
		(_cards[a] as FighterCard).set_state(a == mine, colours)
	if _hovered == "":
		_show(mine)


func _on_hover(animal: String, inside: bool) -> void:
	_hovered = animal if inside else ""
	_show(animal if inside else _mine)


func _show(animal: String) -> void:
	if animal == "" or not Rules.ANIMALS.has(animal):
		return
	var a := Rules.animal(animal)
	var s := Rules.signature(animal)
	_icon.animal = animal
	_title.text = "%s  ·  %s" % [Rules.title_of(animal), animal.capitalize()]
	_facts.text = "%s  ·  club: %s  ·  trait: %s" % [Rules.archetype_of(animal).capitalize(),
		String(a["club"]).capitalize().replace("_", " "), String(a["trait"])]
	_sig.text = "Signature — %s: %s" % [String(s.get("name", "")), String(s.get("about", ""))]
