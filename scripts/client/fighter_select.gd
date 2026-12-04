class_name FighterSelect
extends HBoxContainer
## The Room's fighter select: a card per animal (FighterCard) in a grid and,
## beside it, the showcase (FighterShowcase): the hovered or chosen fighter's
## 3D model in its character pose, with its name, stats, Trait and Signature.
## Client only. Emits `chosen` when a card is clicked, `landed` when a chosen
## fighter's entrance lands on the showcase's pedestal.

signal chosen(animal: String)
signal landed(animal: String)

const COLUMNS := 4

var showcase: FighterShowcase
var _cards: Dictionary = {}  ## animal -> FighterCard
var _mine: String = ""
var _color: Color = UiStyle.GOLD
var _hovered: String = ""


## animals: in display order. make_model: (animal, colour) -> Node3D, the
## fighter's model (client.gd's build_fighter_model).
func setup(animals: Array[String], make_model: Callable) -> void:
	add_theme_constant_override("separation", 14)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(grid)
	for a in animals:
		var card := FighterCard.new()
		grid.add_child(card)
		card.setup(a)
		card.chosen.connect(func(n: String) -> void: chosen.emit(n))
		card.hovered.connect(_on_hover)
		_cards[a] = card
	showcase = FighterShowcase.new()
	showcase.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(showcase)
	showcase.setup(make_model)
	showcase.landed.connect(func(a: String) -> void: landed.emit(a))
	if not animals.is_empty():
		showcase.show_fighter(animals[0], _color, false, true)


## mine: the local player's animal. picks: animal -> Array[Color] of the
## players (their slot colours) who picked it. color: the local player's colour.
func set_picks(mine: String, picks: Dictionary, color: Color = UiStyle.GOLD) -> void:
	var changed := mine != _mine
	_mine = mine
	_color = color
	for a: String in _cards:
		var colours: Array[Color] = []
		colours.assign(picks.get(a, []))
		(_cards[a] as FighterCard).set_state(a == mine, colours)
	if _hovered == "" or _hovered == mine:
		showcase.show_fighter(mine, _color, true, false, changed)


## Puts the focus on the local player's fighter (keys and a gamepad start there).
func focus_default() -> void:
	var card := _cards.get(_mine) as FighterCard
	if card == null and not _cards.is_empty():
		card = _cards.values()[0]
	if card != null and card.is_visible_in_tree():
		card.grab_focus()


## The Room screen shows or hides: the showcase makes or frees its 3D.
func set_active(on: bool) -> void:
	if not on:
		_hovered = ""
		showcase.show_fighter(_mine, _color, true, true)
	showcase.set_active(on)


func _on_hover(animal: String, inside: bool) -> void:
	if inside:
		_hovered = animal
		showcase.show_fighter(animal, _color, animal == _mine, true)
	elif _hovered == animal:
		_hovered = ""
		showcase.show_fighter(_mine, _color, true, true)
