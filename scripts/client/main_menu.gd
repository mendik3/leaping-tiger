class_name MainMenu
extends Control
## The main menu: the logo as the hero on the left and, beside it, a paper
## card whose page changes as you go: the main list (Play, Training, Tutorial,
## Settings, Credits, Quit), Play (Host match, Join, Quick match vs bots),
## the join page (the host's address, and a Room code for a dedicated
## server), the quick match's bots and their level, Training's dummy, and the "coming soon" stubs.
## It only asks; client.gd answers through MatchFlow. Client only.
##
## Keys, mouse and (later) a gamepad: focus moves with ui_up/ui_down, ui_accept
## presses, ui_cancel goes back a page (from the main list, to the title).

signal host_requested(player_name: String, address: String)
signal join_requested(player_name: String, address: String, code: String)
signal quick_requested(player_name: String, bots: int, level: String)
signal training_requested(player_name: String, dummy: String)
signal tutorial_requested(player_name: String)
signal settings_requested
signal credits_requested
signal title_requested
signal quit_requested

const CARD_W := 400.0

var logo: MenuLogo
var version_label: Label  ## "v0.1.0" in the corner (MenuKit.version_text)
var _card: VBoxContainer
var _pages: Dictionary = {}  ## page name -> its Control
var _page := ""
var _back_to: Dictionary = {"play": "main", "join": "play", "quick": "play", "training": "main",
	"tutorial": "main"}
var _first: Dictionary = {}  ## page name -> the control to focus when it opens
var _name_edit: LineEdit
var _addr_edit: LineEdit
var _code_edit: LineEdit
var _bots: int = 1
var _bot_buttons: Array[Button] = []
var _bot_level: String = Rules.BOT_DEFAULT_LEVEL  ## the quick match's bots' level (Rules.BOT_LEVEL_NAMES)
var _level_buttons: Array[Button] = []
var _dummy: String = Rules.DUMMY_MODES[0]
var _dummy_buttons: Array[Button] = []
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiStyle.panel_theme()
	add_child(MenuVignette.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var stage := HBoxContainer.new()
	stage.add_theme_constant_override("separation", 36)
	center.add_child(stage)
	var hero := VBoxContainer.new()
	hero.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_theme_constant_override("separation", 2)
	stage.add_child(hero)
	logo = MenuLogo.new(620)
	hero.add_child(logo)
	var tag_row := HBoxContainer.new()
	tag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_row.add_theme_constant_override("separation", 16)
	hero.add_child(tag_row)
	var tag_font := FontVariation.new()
	tag_font.base_font = UiStyle.display_font()
	tag_font.spacing_glyph = 2
	for side in 2:
		var rule := Ornament.new()
		rule.custom_minimum_size = Vector2(90, 26)
		tag_row.add_child(rule)
		if side == 0:
			var tagline := MenuKit.label(tag_row, "Prove your worth", 32, UiStyle.CREAM)
			tagline.add_theme_font_override("font", tag_font)
			tagline.add_theme_constant_override("outline_size", 10)
			tagline.add_theme_color_override("font_outline_color", Color(UiStyle.INK, 0.85))
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stage.add_child(panel)
	_card = VBoxContainer.new()
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	_card.add_theme_constant_override("separation", 6)
	panel.add_child(_card)
	_build_main()
	_build_play()
	_build_join()
	_build_quick()
	_build_training()
	_build_tutorial()
	_status = MenuKit.note(_card, "", 16, UiStyle.LACQUER)
	_status.visible = false
	# The version, small in the bottom right corner.
	version_label = MenuKit.label(self, MenuKit.version_text(), 15, Color(UiStyle.CREAM, 0.7))
	version_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	version_label.offset_right = -18
	version_label.offset_bottom = -12
	version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_page("main")


## Shows one page of the card and focuses its first entry.
func show_page(page: String) -> void:
	_page = page
	for p: String in _pages:
		(_pages[p] as Control).visible = p == page
	set_status("")
	focus_default()


func page() -> String:
	return _page


func focus_default() -> void:
	if not is_visible_in_tree():
		return
	var c := _first.get(_page) as Control
	if c == null:
		c = MenuKit.first_focus(_pages[_page])
	if c != null:
		c.grab_focus.call_deferred()


func set_status(text: String) -> void:
	if _status == null:
		return
	_status.text = text
	_status.visible = text != ""


func set_player_name(n: String) -> void:
	_name_edit.text = n


func player_name() -> String:
	return _name_edit.text.strip_edges()


## The quick match's bot level to show picked (client.gd passes the remembered one).
func set_bot_level(level: String) -> void:
	_bot_level = level if Rules.BOT_LEVEL_NAMES.has(level) else Rules.BOT_DEFAULT_LEVEL
	for i in _level_buttons.size():
		_level_buttons[i].set_pressed_no_signal(Rules.BOT_LEVEL_NAMES[i] == _bot_level)


func bot_level() -> String:
	return _bot_level


func set_address(a: String) -> void:
	_addr_edit.text = a


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	accept_event()
	MenuKit.click()
	if _back_to.has(_page):
		show_page(_back_to[_page])
	else:
		title_requested.emit()


func _page_box(page_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_card.add_child(box)
	_pages[page_name] = box
	return box


func _entry(parent: Node, text: String, on_press: Callable, note := "", font_size := 30) -> InkMenuButton:
	var b := InkMenuButton.new(text, font_size)
	b.note = note
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _back(parent: Node, to: String) -> Button:
	parent.add_child(_spacer(6))
	var b := _entry(parent, "Back", func() -> void: show_page(to), "", 22)
	return b


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _build_main() -> void:
	var box := _page_box("main")
	MenuKit.heading(box, "Leaping Tiger", "", 34)
	box.add_child(Ornament.new())
	var entries: Array = [
		_entry(box, "Play", func() -> void: show_page("play")),
		_entry(box, "Training", func() -> void: show_page("training")),
		_entry(box, "Tutorial", func() -> void: show_page("tutorial")),
		_entry(box, "Settings", func() -> void: settings_requested.emit()),
		_entry(box, "Credits", func() -> void: credits_requested.emit()),
		_entry(box, "Quit", func() -> void: quit_requested.emit()),
	]
	MenuKit.chain_vertical(entries)
	_first["main"] = entries[0]


func _build_play() -> void:
	var box := _page_box("play")
	MenuKit.heading(box, "Play", "战", 40)
	box.add_child(Ornament.new())
	_caption(box, "Your name")
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.max_length = 16
	box.add_child(_name_edit)
	box.add_child(_spacer(4))
	var host := _entry(box, "Host match", func() -> void:
		host_requested.emit(player_name(), ""), "your game hosts: friends join your address", 28)
	var join := _entry(box, "Join", func() -> void: show_page("join"), "a friend's match, by their address", 28)
	var quick := _entry(box, "Quick match", func() -> void: show_page("quick"), "you against bots, on this machine", 28)
	var back := _back(box, "main")
	MenuKit.chain_vertical([_name_edit, host, join, quick, back])
	_first["play"] = host


func _build_join() -> void:
	var box := _page_box("join")
	MenuKit.heading(box, "Join", "入", 36)
	box.add_child(Ornament.new("", "ask your host for their address"))
	_addr_edit = LineEdit.new()
	_addr_edit.placeholder_text = "Host's address"
	_addr_edit.text = "127.0.0.1"
	_addr_edit.text_submitted.connect(func(_t: String) -> void: _join())
	box.add_child(_addr_edit)
	_caption(box, "Room code (dedicated server only)")
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "CODE"
	_code_edit.max_length = 4
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.add_theme_font_override("font", UiStyle.display_font())
	_code_edit.add_theme_font_size_override("font_size", 40)
	_code_edit.text_changed.connect(func(t: String) -> void:
		_code_edit.text = t.to_upper()
		_code_edit.caret_column = t.length())
	_code_edit.text_submitted.connect(func(_t: String) -> void: _join())
	box.add_child(_code_edit)
	box.add_child(_spacer(6))
	var go := Button.new()
	go.text = "Join"
	UiStyle.style_hero_button(go, 28)
	MenuKit.focusable(go, 36)
	go.pressed.connect(_join)
	box.add_child(go)
	var back := _back(box, "play")
	MenuKit.chain_vertical([_addr_edit, _code_edit, go, back])
	_first["join"] = _addr_edit


func _join() -> void:
	join_requested.emit(player_name(), _addr_edit.text.strip_edges(), _code_edit.text)


func _build_quick() -> void:
	var box := _page_box("quick")
	MenuKit.heading(box, "Quick match", "斗", 36)
	box.add_child(Ornament.new("", "how many bots to fight?"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var group := ButtonGroup.new()
	for n in [1, 2, 3]:
		var b := Button.new()
		MenuKit.style_toggle(b, false)
		b.text = "%d bot%s" % [n, "" if n == 1 else "s"]
		b.button_group = group
		b.custom_minimum_size = Vector2(86, 48)
		b.button_pressed = n == _bots
		b.toggled.connect(func(on: bool) -> void:
			if on:
				_bots = n)
		row.add_child(b)
		_bot_buttons.append(b)
	box.add_child(Ornament.new("", "how hard should they fight?"))
	var level_row := HBoxContainer.new()
	level_row.alignment = BoxContainer.ALIGNMENT_CENTER
	level_row.add_theme_constant_override("separation", 12)
	box.add_child(level_row)
	var level_group := ButtonGroup.new()
	for level: String in Rules.BOT_LEVEL_NAMES:
		var b := Button.new()
		MenuKit.style_toggle(b, false)
		b.text = level.capitalize()
		b.button_group = level_group
		b.custom_minimum_size = Vector2(86, 48)
		b.button_pressed = level == _bot_level
		b.toggled.connect(func(on: bool) -> void:
			if on:
				_bot_level = level)
		level_row.add_child(b)
		_level_buttons.append(b)
	MenuKit.note(box, "Pick your fighter in the Room, then start.", 15)
	var go := Button.new()
	go.text = "Fight!"
	UiStyle.style_hero_button(go, 28)
	MenuKit.focusable(go, 36)
	go.pressed.connect(func() -> void: quick_requested.emit(player_name(), _bots, _bot_level))
	box.add_child(go)
	var back := _back(box, "play")
	# Up and down: back, bots, level, Fight!, back; left and right go along a row.
	_link_row(_bot_buttons, back, _level_buttons[0])
	_link_row(_level_buttons, _bot_buttons[0], go)
	go.focus_neighbor_top = go.get_path_to(_level_buttons[0])
	go.focus_neighbor_bottom = go.get_path_to(back)
	back.focus_neighbor_top = back.get_path_to(go)
	back.focus_neighbor_bottom = back.get_path_to(_bot_buttons[0])
	_first["quick"] = go


## Focus for a row of toggles: left and right wrap along it, up goes to `above`
## and down to `below`.
func _link_row(row: Array[Button], above: Control, below: Control) -> void:
	for i in row.size():
		var b := row[i]
		b.focus_neighbor_top = b.get_path_to(above)
		b.focus_neighbor_bottom = b.get_path_to(below)
		b.focus_neighbor_left = b.get_path_to(row[(i + row.size() - 1) % row.size()])
		b.focus_neighbor_right = b.get_path_to(row[(i + 1) % row.size()])


func _build_training() -> void:
	var box := _page_box("training")
	MenuKit.heading(box, "Training", "练", 40)
	box.add_child(Ornament.new("", "what should the dummy do?"))
	MenuKit.note(box, "A quiet courtyard to practise Swings, Parries and Combos. Nobody wins; "
		+ "whoever is rung out stands again.", 15)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	box.add_child(col)
	var group := ButtonGroup.new()
	for mode: String in Rules.DUMMY_MODES:
		var b := Button.new()
		MenuKit.style_toggle(b, false)
		b.text = String(Rules.DUMMY_MODE_TITLES[mode])
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 44)
		b.button_pressed = mode == _dummy
		b.toggled.connect(func(on: bool) -> void:
			if on:
				_dummy = mode)
		col.add_child(b)
		_dummy_buttons.append(b)
	MenuKit.note(box, "Pick your fighter in the Room, then start.", 15)
	var go := Button.new()
	go.text = "Train!"
	UiStyle.style_hero_button(go, 28)
	MenuKit.focusable(go, 36)
	go.pressed.connect(func() -> void: training_requested.emit(player_name(), _dummy))
	box.add_child(go)
	var back := _back(box, "main")
	var chain: Array = []
	chain.append_array(_dummy_buttons)
	chain.append_array([go, back])
	MenuKit.chain_vertical(chain)
	_first["training"] = go


func _build_tutorial() -> void:
	var box := _page_box("tutorial")
	MenuKit.heading(box, "Tutorial", "学", 40)
	box.add_child(Ornament.new())
	MenuKit.note(box, "Master Bao teaches movement, attacks, fireballs, defence and how to save yourself from a Ring-out.", 17)
	var go := Button.new()
	go.text = "Begin lesson"
	UiStyle.style_hero_button(go, 28)
	MenuKit.focusable(go, 36)
	go.pressed.connect(func() -> void: tutorial_requested.emit(player_name()))
	box.add_child(go)
	var back := _back(box, "main")
	MenuKit.chain_vertical([go, back])
	_first["tutorial"] = go


func _build_stub(page_name: String, title: String, glyph: String, about: String) -> void:
	var box := _page_box(page_name)
	MenuKit.heading(box, title, glyph, 40)
	box.add_child(Ornament.new())
	box.add_child(_spacer(10))
	var soon := MenuKit.label(box, "Coming soon", 30, UiStyle.LACQUER)
	soon.add_theme_font_override("font", UiStyle.display_font())
	box.add_child(_spacer(4))
	MenuKit.note(box, about, 17)
	box.add_child(_spacer(10))
	_back(box, "main")


func _caption(parent: Node, text: String) -> Label:
	var l := MenuKit.label(parent, text.to_upper(), UiStyle.SIZE_CAPTION)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.theme_type_variation = &"CaptionLabel"
	return l
