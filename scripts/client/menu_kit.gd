class_name MenuKit
extends RefCounted
## Small shared pieces for the menus (title, main menu, settings, pause,
## rematch, credits), on top of UiStyle's palette and fonts: the UI sounds,
## paper cards, headings, a focus ring for ordinary buttons, and the slider
## and on/off styling of the settings. Client only, look only.
##
## Navigation is by the built-in ui_* actions only (ui_up/ui_down/ui_left/
## ui_right move focus, ui_accept presses, ui_cancel goes back), so a gamepad
## works once its buttons are bound to those actions.

## Plays a UI sound: (name, volume_db). The client sets it to its Sfx.
## Must be a method Callable (`_sfx.play`), never a lambda: a static var is only
## let go when GDScript itself shuts down, and a lambda freed that late locks a
## mutex that is already gone, so the game aborts at quit ("recursive_mutex lock
## failed", exit 134; macOS shows "quit unexpectedly"). Same for any static var.
static var sound: Callable = Callable()


## The game's version as the menu shows it ("v0.1.0"): application/config/version
## in project.godot, which the release builds are named after (docs/release.md).
static func version_text() -> String:
	var v := String(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	return "v" + v if v != "" else L10n.t("dev build")


## Adds the menu actions the game needs beyond Godot's built-in ui_* ones:
## "pause" (Esc, or Start on a pad) opens the match menu. The player's own
## bindings then replace its events (InputBindings.apply_to_input_map).
static func ensure_actions() -> void:
	if InputMap.has_action("pause"):
		return
	InputMap.add_action("pause")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	InputMap.action_add_event("pause", key)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_START
	InputMap.action_add_event("pause", pad)


static func tick() -> void:
	if sound.is_valid():
		sound.call("ui_click", -16.0)


static func click() -> void:
	if sound.is_valid():
		sound.call("ui_click", -4.0)


static func sound_named(name: String, volume_db: float = 0.0) -> void:
	if sound.is_valid():
		sound.call(name, volume_db)


## A paper card (the theme's PanelContainer) holding a column.
static func card(parent: Node, width: float, separation: int = 10) -> VBoxContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", separation)
	panel.add_child(box)
	return box


## A heading: a small seal and the title in lacquer brush capitals.
static func heading(parent: Node, text: String, glyph: String, size: int = 40) -> Label:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	if glyph != "":
		var seal := Ornament.new(glyph)
		seal.custom_minimum_size = Vector2.ONE * (size * 0.72)
		row.add_child(seal)
	var l := label(row, text, size)
	l.theme_type_variation = &"TitleLabel"
	l.add_theme_font_size_override("font_size", size)
	return l


static func label(parent: Node, text: String, size: int, colour := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if colour.a > 0.0:
		l.add_theme_color_override("font_color", colour)
	parent.add_child(l)
	return l


## A body-text note, wrapped to the column.
static func note(parent: Node, text: String, size: int = 16, colour := Color(UiStyle.INK, 0.72)) -> Label:
	var l := label(parent, text, size, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(80, 0)
	return l


## Gives an ordinary themed button (lacquer, hero or quiet) a visible focus
## ring, makes hovering focus it and adds the UI sounds.
static func focusable(b: Button, radius: int = 24) -> Button:
	focus_ring(b, radius)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and b.is_visible_in_tree():
			b.grab_focus())
	b.focus_entered.connect(tick)
	b.pressed.connect(click)
	return b


## Only the gold focus ring, for a button that has its own sounds and hover
## (the Room's buttons): keys and a gamepad can see where they are.
static func focus_ring(b: Button, radius: int = 24) -> void:
	b.focus_mode = Control.FOCUS_ALL
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = UiStyle.GOLD
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(radius + 4)
	ring.expand_margin_left = 4
	ring.expand_margin_right = 4
	ring.expand_margin_top = 4
	ring.expand_margin_bottom = 4
	ring.anti_aliasing = true
	b.add_theme_stylebox_override("focus", ring)


## Makes a custom-drawn tile (a fighter card, an Arena tile, the Room's big
## switches) reachable by keys and a gamepad: it takes focus, the mouse over
## it focuses it and leaving lets go, so `lit` (focused: bool) is the one
## place it learns it is hovered or focused; ui_accept calls `press`.
static func tile_focus(c: Control, lit: Callable, press: Callable) -> void:
	c.focus_mode = Control.FOCUS_ALL
	c.mouse_entered.connect(func() -> void:
		if c.is_visible_in_tree() and not c.has_focus():
			c.grab_focus())
	c.mouse_exited.connect(func() -> void:
		if c.has_focus():
			c.release_focus())
	c.focus_entered.connect(func() -> void: lit.call(true))
	c.focus_exited.connect(func() -> void: lit.call(false))
	c.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept"):
			c.accept_event()
			press.call())


## A lacquer button from the panel theme, with the focus ring.
static func button(parent: Node, text: String, on_press: Callable, font_size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size = Vector2(0, font_size * 2.1)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	focusable(b, 20)
	return b


## The settings' sliders: a thin ink groove, a gold fill and a gold bead.
static func style_slider(s: HSlider) -> void:
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(UiStyle.INK, 0.18)
	groove.set_corner_radius_all(4)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiStyle.GOLD
	fill.border_color = Color(UiStyle.LACQUER, 0.6)
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	var fill_hot := fill.duplicate() as StyleBoxFlat
	fill_hot.bg_color = Color("f3cc6a")
	s.add_theme_stylebox_override("slider", groove)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hot)
	s.add_theme_icon_override("grabber", _bead(UiStyle.LACQUER, 22))
	s.add_theme_icon_override("grabber_highlight", _bead(UiStyle.LACQUER_HOT, 26))
	s.add_theme_icon_override("grabber_disabled", _bead(Color("8a7a66"), 22))
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = UiStyle.GOLD
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(12)
	ring.expand_margin_left = 8
	ring.expand_margin_right = 8
	ring.expand_margin_top = 6
	ring.expand_margin_bottom = 6
	s.add_theme_stylebox_override("focus", ring)
	s.focus_mode = Control.FOCUS_ALL
	s.mouse_entered.connect(func() -> void:
		if s.is_visible_in_tree():
			s.grab_focus())
	s.focus_entered.connect(tick)


## A round lacquer bead with a gold rim, for slider grabbers.
static func _bead(colour: Color, px: int) -> Texture2D:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var r := px * 0.5 - 1.0
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			var col := UiStyle.GOLD if d > r - 3.0 else colour
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


## Two tones for a toggle button: lacquer when on, paper when off. With
## `on_off` its text follows it ("On"/"Off").
static func style_toggle(b: Button, on_off := true) -> void:
	b.toggle_mode = true
	var on := UiStyle.box(UiStyle.LACQUER, UiStyle.GOLD, 2, 18)
	var on_hot := UiStyle.box(UiStyle.LACQUER_HOT, UiStyle.GOLD, 2, 18)
	var off := UiStyle.box(Color(UiStyle.PAPER_EDGE, 0.25), Color(UiStyle.PAPER_EDGE, 0.9), 2, 18)
	var off_hot := UiStyle.box(Color(UiStyle.PAPER_EDGE, 0.4), UiStyle.LACQUER, 2, 18)
	b.add_theme_stylebox_override("normal", off)
	b.add_theme_stylebox_override("hover", off_hot)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on_hot)
	b.add_theme_color_override("font_color", Color(UiStyle.INK, 0.7))
	b.add_theme_color_override("font_hover_color", UiStyle.LACQUER)
	b.add_theme_color_override("font_pressed_color", UiStyle.CREAM)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color(UiStyle.INK, 0.7))
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(120, 40)
	if on_off:
		var sync := func(on_now: bool) -> void: b.text = L10n.t("On") if on_now else L10n.t("Off")
		b.toggled.connect(sync)
		sync.call(b.button_pressed)
	focusable(b, 18)


## Keeps a toggle's On/Off text in step after set_pressed_no_signal.
static func sync_toggle(b: Button) -> void:
	b.text = L10n.t("On") if b.button_pressed else L10n.t("Off")


## Links a column of controls for up/down focus, wrapping round.
static func chain_vertical(controls: Array) -> void:
	var list: Array[Control] = []
	for c: Variant in controls:
		if c is Control and (c as Control).focus_mode != Control.FOCUS_NONE:
			list.append(c)
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].focus_neighbor_top = list[i].get_path_to(prev)
		list[i].focus_neighbor_bottom = list[i].get_path_to(next)
		list[i].focus_previous = list[i].get_path_to(prev)
		list[i].focus_next = list[i].get_path_to(next)


## The first visible, enabled focusable control under `root`.
static func first_focus(root: Node) -> Control:
	for c in root.get_children():
		if c is Control and (c as Control).is_visible_in_tree():
			var ctl := c as Control
			if ctl.focus_mode == Control.FOCUS_ALL and not (ctl is BaseButton and (ctl as BaseButton).disabled):
				return ctl
			var inner := first_focus(c)
			if inner != null:
				return inner
	return null
