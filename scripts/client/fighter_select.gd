class_name FighterSelect
extends HBoxContainer
## The Room's fighter select: a card per animal (FighterCard) in a grid and,
## beside it, the showcase (FighterShowcase): the hovered or chosen fighter's
## 3D model in its character pose, with its name, stats, Trait and Signature.
## Client only. Emits `chosen` when a card is clicked, `landed` when a chosen
## fighter's entrance lands on the showcase's pedestal.
##
## The secret Fighter (Rules.is_secret: Princess Sparkle) has no card until
## this game is unlocked: typing Rules.SECRET_CODE on the keyboard, or the d-pad
## sequence Rules.SECRET_PAD_CODE on a gamepad, while the select is on screen.
## The unlock lasts until the game quits (nothing is saved). It plays a rainbow
## flash over the select, then her card pops in; `unlocked` lets the client
## play its sounds.

signal chosen(animal: String)
signal landed(animal: String)
signal unlocked(animal: String)

const COLUMNS := 4
## The rainbow flash of the unlock: seconds it takes, and its colours in turn.
const FLASH_TIME := 1.2
## Seconds into the unlock her card pops in: on the hoof stamps of her unlock
## neigh (voice/unicorn_unlock, 1.32 s), which starts with the fanfare.
const CARD_AT := 1.32
const FLASH_COLOURS: Array[Color] = [Color("ff9ec7"), Color("ffc48a"), Color("fff08a"), Color("a8f0b4"),
	Color("9ad8ff"), Color("c7a8ff")]

## Unlocked this session: the secret Fighters' cards show. Per run of the game only.
static var secret_unlocked := false

var showcase: FighterShowcase
var _cards: Dictionary = {}  ## animal -> FighterCard
var _mine: String = ""
var _color: Color = UiStyle.GOLD
var _hovered: String = ""
var _typed: String = ""  ## the last letters typed, for Rules.SECRET_CODE
var _pad: Array[String] = []  ## the last d-pad presses, for Rules.SECRET_PAD_CODE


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
		card.visible = secret_unlocked or not Rules.is_secret(a)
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
	if card == null or not card.visible:
		card = null
		for c: FighterCard in _cards.values():
			if c.visible:
				card = c
				break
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


# --- The secret unlock -----------------------------------------------------------

## Listens for the secret codes while the select is on screen (it does not eat
## the keys or buttons: they still do what they always do).
func _input(event: InputEvent) -> void:
	if secret_unlocked or not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.unicode > 0:
		_typed = (_typed + char(key.unicode).to_lower()).right(Rules.SECRET_CODE.length())
		if _typed == Rules.SECRET_CODE:
			unlock()
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		var dir := ""
		match pad.button_index:
			JOY_BUTTON_DPAD_UP:
				dir = "up"
			JOY_BUTTON_DPAD_DOWN:
				dir = "down"
			JOY_BUTTON_DPAD_LEFT:
				dir = "left"
			JOY_BUTTON_DPAD_RIGHT:
				dir = "right"
		if dir == "":
			_pad.clear()  # any other button breaks the sequence
			return
		_pad.append(dir)
		while _pad.size() > Rules.SECRET_PAD_CODE.size():
			_pad.pop_front()
		if _pad == Rules.SECRET_PAD_CODE:
			unlock()


## Unlocks the secret Fighters for this session: the fanfare (a rainbow flash
## over the select, then each card pops in), and `unlocked` for each, so the
## client can play the sparkle and her neigh.
func unlock() -> void:
	if secret_unlocked:
		return
	secret_unlocked = true
	_typed = ""
	_pad.clear()
	_rainbow_flash()
	for a: String in _cards:
		if not Rules.is_secret(a):
			continue
		var card := _cards[a] as FighterCard
		card.visible = true
		card.modulate.a = 0.0
		card.scale = Vector2(0.3, 0.3)
		var tw := card.create_tween().set_parallel(true)
		tw.tween_property(card, "modulate:a", 1.0, 0.12).set_delay(CARD_AT)
		tw.tween_property(card, "scale", Vector2.ONE, 0.4).set_delay(CARD_AT) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		unlocked.emit(a)
		_on_hover.call_deferred(a, true)  # her model steps onto the showcase


## A wash of rainbow colours over the whole select, fading in and out.
func _rainbow_flash() -> void:
	var wash := ColorRect.new()
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.top_level = true
	wash.global_position = global_position - Vector2(24, 24)
	wash.size = size + Vector2(48, 48)
	wash.color = Color(FLASH_COLOURS[0], 0.0)
	add_child(wash)
	var tw := wash.create_tween()
	var step := FLASH_TIME / float(FLASH_COLOURS.size())
	for i in FLASH_COLOURS.size():
		var fade := 0.55 * sin(PI * float(i + 1) / float(FLASH_COLOURS.size() + 1))
		tw.tween_property(wash, "color", Color(FLASH_COLOURS[i], fade), step)
	tw.tween_property(wash, "color:a", 0.0, 0.25)
	tw.tween_callback(wash.queue_free)
