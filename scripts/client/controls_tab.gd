class_name ControlsTab
extends VBoxContainer
## The Settings' Controls tab: rebinding. Two pages, "Keyboard & mouse" and
## "Gamepad" (it opens on the device used last); each lists its actions with
## two bindings apiece. Choosing a slot listens for the next key or button:
## one already used by another action is a conflict, named in the status line,
## and pressing it again moves it here. The gamepad page also has the sticks'
## deadzones and response, the aim assist and rumble. Everything is saved at
## once (GameSettings and its InputBindings). Client only.
##
## While listening: Esc cancels (unless the slot is the Match menu's, where
## Esc can be bound), Backspace or Delete empties the slot, a mouse button is
## bound by clicking the slot with it (a click elsewhere just ends the
## listening), and it gives up by itself after LISTEN_SECONDS.

const LISTEN_SECONDS := 5.0
const DEVICE_TITLES: Array[String] = ["Keyboard & mouse", "Gamepad"]  # l10n
const SLOT_W := 150.0

var _settings: GameSettings
var _bindings: InputBindings
var _device: int = InputBindings.Device.KEYBOARD
var _device_buttons: Array[Button] = []
var _pages: Array[VBoxContainer] = []
var _scroll: ScrollContainer
var _status: Label
var _slots: Dictionary = {}  ## "device/action/slot" -> its Button
var _syncs: Array[Callable] = []
var _listening := false
var _listen_device := 0
var _listen_action := ""
var _listen_slot := 0
var _listen_left := 0.0
var _pending := ""  ## the conflicting binding pressed once: pressing it again takes it over
var _seen_revision := -1


func _ready() -> void:
	_settings = GameSettings.current()
	_bindings = _settings.bindings
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var devices := HBoxContainer.new()
	devices.alignment = BoxContainer.ALIGNMENT_CENTER
	devices.add_theme_constant_override("separation", 8)
	add_child(devices)
	var group := ButtonGroup.new()
	for d in DEVICE_TITLES.size():
		var b := Button.new()
		MenuKit.style_toggle(b, false)
		b.text = tr(DEVICE_TITLES[d])
		b.button_group = group
		b.custom_minimum_size = Vector2(200, 36)
		b.pressed.connect(func() -> void: _show_device(d))
		devices.add_child(b)
		_device_buttons.append(b)
	_status = MenuKit.note(self, "", 15, UiStyle.LACQUER)
	_status.custom_minimum_size = Vector2(80, 22)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(holder)
	for d in DEVICE_TITLES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 4)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(page)
		_pages.append(page)
		_build_page(page, d)
	visibility_changed.connect(_on_visibility_changed)
	_show_device(InputPrompts.device())


func _build_page(page: VBoxContainer, device: int) -> void:
	var pad := device == InputBindings.Device.GAMEPAD
	if pad:
		_fixed_row(page, tr("Move"), tr("Left stick"))
		_fixed_row(page, tr("Aim"), tr("Right stick"))
	for action in InputBindings.actions(device):
		_binding_row(page, device, action)
	if pad:
		page.add_child(_gap(4))
		_slider(page, tr("Move stick deadzone"), "controls/stick_deadzone", GameSettings.DEADZONE_MIN,
			GameSettings.DEADZONE_MAX)
		_slider(page, tr("Aim stick deadzone"), "controls/aim_deadzone", GameSettings.DEADZONE_MIN,
			GameSettings.DEADZONE_MAX)
		_slider(page, tr("Stick response (softer centre)"), "controls/stick_response", 0.0, 1.0)
		_toggle(page, tr("Aim assist (right stick idle)"), "controls/aim_assist")
		_toggle(page, tr("Rumble"), "controls/rumble")
	else:
		_fixed_row(page, tr("Aim"), tr("Mouse"))
	page.add_child(_gap(4))
	var reset := Button.new()
	reset.text = tr("Reset gamepad to defaults") if pad else tr("Reset keyboard & mouse to defaults")
	UiStyle.style_quiet_button(reset)
	reset.add_theme_font_size_override("font_size", 17)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reset.custom_minimum_size = Vector2(340, 38)
	MenuKit.focusable(reset, 22)
	reset.pressed.connect(func() -> void: _reset(device))
	page.add_child(reset)
	MenuKit.note(page, (tr("Menus: D-pad or left stick to move, %s to choose, %s to go back.")
		if pad else tr("Menus: arrow keys to move, %s to choose, %s to go back.")) % [
		InputPrompts.label_on(device, "accept"), InputPrompts.label_on(device, "back")], 14)


## The page of one device (InputBindings.Device).
func _show_device(device: int) -> void:
	_stop_listening("")
	_device = device
	for d in _pages.size():
		_pages[d].visible = d == device
		_device_buttons[d].set_pressed_no_signal(d == device)
	_scroll.scroll_vertical = 0
	_refresh()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop_listening("")
		return
	# Opened afresh: the page of the device in hand, and the settings as they are now.
	if not _device_buttons.any(func(b: Button) -> bool: return b.has_focus()):
		_show_device(InputPrompts.device())
	for s in _syncs:
		s.call()


# --- Rows ------------------------------------------------------------------------

func _row(parent: Node, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := MenuKit.label(row, text, 17, UiStyle.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


## A row that cannot be rebound (the sticks, the mouse aim).
func _fixed_row(parent: Node, what: String, with: String) -> void:
	var row := _row(parent, what)
	var l := MenuKit.label(row, with, 16, Color(UiStyle.INK, 0.7))
	l.custom_minimum_size = Vector2(SLOT_W * 2 + 10, 30)


func _binding_row(parent: Node, device: int, action: String) -> void:
	var row := _row(parent, InputBindings.title(action))
	for slot in InputBindings.SLOTS:
		var b := Button.new()
		UiStyle.style_quiet_button(b)
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(SLOT_W, 34)
		b.clip_text = true
		b.tooltip_text = tr("Choose, then press the new key or button")
		MenuKit.focusable(b, 22)
		b.pressed.connect(func() -> void: _listen(device, action, slot))
		row.add_child(b)
		_slots[_slot_key(device, action, slot)] = b


func _slider(parent: Node, text: String, key: String, lo: float, hi: float) -> void:
	var row := _row(parent, text)
	var s := HSlider.new()
	s.min_value = lo * 100.0
	s.max_value = hi * 100.0
	s.step = 5
	s.custom_minimum_size = Vector2(SLOT_W * 2 - 46, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuKit.style_slider(s)
	row.add_child(s)
	var value := MenuKit.label(row, "", 16, Color(UiStyle.INK, 0.8))
	value.custom_minimum_size = Vector2(46, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sync := func() -> void:
		s.set_value_no_signal(float(_settings.get_value(key)) * 100.0)
		value.text = "%d%%" % roundi(s.value)
	sync.call()
	_syncs.append(sync)
	s.value_changed.connect(func(v: float) -> void:
		value.text = "%d%%" % roundi(v)
		_settings.set_value(key, v / 100.0))


func _toggle(parent: Node, text: String, key: String) -> void:
	var row := _row(parent, text)
	var b := Button.new()
	MenuKit.style_toggle(b)
	b.custom_minimum_size = Vector2(120, 34)
	var holder := HBoxContainer.new()
	holder.custom_minimum_size = Vector2(SLOT_W * 2 + 10, 0)
	holder.add_child(b)
	row.add_child(holder)
	var sync := func() -> void:
		b.set_pressed_no_signal(bool(_settings.get_value(key)))
		MenuKit.sync_toggle(b)
	sync.call()
	_syncs.append(sync)
	b.toggled.connect(func(on: bool) -> void:
		_settings.set_value(key, on)
		# Turning rumble on: feel it.
		if on and key == "controls/rumble" and InputPrompts.gamepad:
			Input.start_joy_vibration(InputPrompts.pad_id, 0.5, 0.5, 0.2))


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func _slot_key(device: int, action: String, slot: int) -> String:
	return "%d/%s/%d" % [device, action, slot]


## Every slot's text from the bindings (and the controller's button names).
func _refresh() -> void:
	_seen_revision = InputPrompts.revision
	for device: int in [InputBindings.Device.KEYBOARD, InputBindings.Device.GAMEPAD]:
		for action in InputBindings.actions(device):
			for slot in InputBindings.SLOTS:
				var b := _slots.get(_slot_key(device, action, slot)) as Button
				if b == null:
					continue
				if _listening and device == _listen_device and action == _listen_action and slot == _listen_slot:
					b.text = tr("Press…")
				else:
					b.text = InputBindings.label(_bindings.get_binding(device, action, slot), InputPrompts.pad_style)
				# Long names ("Right mouse", "D-pad down") in a smaller size, so they fit the slot.
				b.add_theme_font_size_override("font_size", 16 if b.text.length() <= 8 else 13)


# --- Listening for a new binding ---------------------------------------------------

## Whether the tab is waiting for a key or button.
func is_listening() -> bool:
	return _listening


func _listen(device: int, action: String, slot: int) -> void:
	_listening = true
	_listen_device = device
	_listen_action = action
	_listen_slot = slot
	_listen_left = LISTEN_SECONDS
	_pending = ""
	var text := ""
	if device == InputBindings.Device.GAMEPAD:
		text = tr("%s: press a button or trigger. Esc cancels, Backspace empties the slot.")
	elif action == "pause":
		text = tr("%s: press a key, or click the slot with a mouse button. Backspace empties the slot.")
	else:
		text = tr("%s: press a key, or click the slot with a mouse button. Esc cancels, Backspace empties the slot.")
	_status.text = text % InputBindings.title(action)
	_refresh()


func _stop_listening(status: String) -> void:
	_listening = false
	_pending = ""
	if _status != null:
		_status.text = status
	_refresh()


func _process(delta: float) -> void:
	if _seen_revision != InputPrompts.revision and is_visible_in_tree():
		_refresh()  # another controller in hand: its button names
	if not _listening:
		return
	_listen_left -= delta
	if _listen_left <= 0.0:
		_stop_listening("")


func _input(event: InputEvent) -> void:
	if _listening and is_visible_in_tree() and handle_event(event):
		get_viewport().set_input_as_handled()


## An input event while listening. Returns whether it was taken (it must go
## no further: no focus move, no menu closing).
func handle_event(event: InputEvent) -> bool:
	if not _listening:
		return false
	if not event.is_pressed() or event.is_echo() or event is InputEventMouseMotion:
		# Releases pass (the button that started this must come back up); a
		# trigger or stick still moving is taken so the focus stays put.
		return event is InputEventJoypadMotion
	var mb := event as InputEventMouseButton
	if mb != null:
		# A mouse button is bound by clicking the slot itself with it; a click
		# anywhere else is just a click, and ends the listening.
		var slot := _slots[_slot_key(_listen_device, _listen_action, _listen_slot)] as Button
		var on_slot := Rect2(Vector2.ZERO, slot.size).has_point(slot.get_local_mouse_position())
		if not on_slot or _listen_device != InputBindings.Device.KEYBOARD \
				or not InputBindings.MOUSE_BUTTONS.has(mb.button_index):
			if not on_slot:
				_stop_listening("")
			return false
	var k := event as InputEventKey
	if k != null:
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		var esc_binds := _listen_action == "pause" and _listen_device == InputBindings.Device.KEYBOARD
		if code == KEY_ESCAPE and not esc_binds:
			_stop_listening("")
			return true
		if code == KEY_BACKSPACE or code == KEY_DELETE:
			if _bindings.clear(_listen_device, _listen_action, _listen_slot):
				_changed("")
			else:
				_stop_listening(tr("The Match menu needs a button: bind another first."))
			return true
	var binding := InputBindings.from_event(_listen_device, event)
	if binding != InputBindings.NONE:
		take(binding)
	return true  # the other device, a stick click of the wrong kind: keep listening


## A key or button was pressed for the slot being bound.
func take(binding: String) -> void:
	var name := InputBindings.label(binding, InputPrompts.pad_style)
	var other := _bindings.assign(_listen_device, _listen_action, _listen_slot, binding, binding == _pending)
	if other == "":
		_changed(tr("%s is now %s.") % [InputBindings.title(_listen_action), name])
	elif binding == _pending:
		# Taking it would leave the match menu with nothing.
		_pending = ""
		_status.text = tr("%s is the only way to the Match menu: bind another to it first.") % name
		_listen_left = LISTEN_SECONDS
	else:
		_pending = binding
		_listen_left = LISTEN_SECONDS
		_status.text = tr("%s is already %s. Press it again to move it to %s, or press another.") % [name,
			InputBindings.title(other), InputBindings.title(_listen_action)]


func _reset(device: int) -> void:
	_bindings.reset(device)
	if device == InputBindings.Device.GAMEPAD:
		for key: String in ["controls/stick_deadzone", "controls/aim_deadzone", "controls/stick_response",
				"controls/aim_assist", "controls/rumble"]:
			_settings.set_value(key, GameSettings.DEFAULTS[key], false)
		for s in _syncs:
			s.call()
	_changed(tr("Gamepad controls are back to their defaults.") if device == InputBindings.Device.GAMEPAD
		else tr("Keyboard & mouse controls are back to their defaults."))


## The bindings changed: save, tell the game, and show them.
func _changed(status: String) -> void:
	_settings.save_bindings()
	_stop_listening(status)
