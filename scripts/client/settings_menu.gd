class_name SettingsMenu
extends Control
## The Settings: a paper card with four tabs, Audio, Video, Gameplay and
## Controls. Every change applies at once and is saved (GameSettings).
## Opened from the main menu (centred) and from the match menu (docked to
## the left, so the Arena stays in sight). Client only.
##
## Gameplay starts with the language (ADR 0018); from the match menu it is
## shown but locked, since changing it rebuilds the menus.
##
## ui_cancel closes it; ui_left/ui_right on the tab row change tab; sliders
## step with ui_left/ui_right.

signal closed

const CARD_W := 620.0
const TABS: Array[String] = ["Audio", "Video", "Gameplay", "Controls"]  # l10n
const AUDIO: Array[Array] = [["Master volume", "audio/master"], ["Music", "audio/music"],
	["Sound effects", "audio/sfx"], ["Voices", "audio/voice"]]
## The Audio tab's rows, for the translation extractor (tools/l10n/extract.py).
const _AUDIO_TEXT: Array[String] = ["Master volume", "Music", "Sound effects", "Voices"]  # l10n

var dock_left := false:
	set(v):
		dock_left = v
		_layout()

var _settings: GameSettings
var _dim: ColorRect
var _panel: PanelContainer
var _tab_buttons: Array[InkMenuButton] = []
var _tab_pages: Array[Control] = []
var _tab := 0
var _back: Button
var _controls: Control  ## the Controls tab: a ControlsTab, replaceable whole
var _syncs: Array[Callable] = []  ## refresh each control from the settings (on open)
var _resolution: OptionButton
var _quality_note: Label
var _language: OptionButton
var _language_note: Label


func _ready() -> void:
	_settings = GameSettings.current()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiStyle.panel_theme()
	_dim = ColorRect.new()
	_dim.color = Color(UiStyle.INK, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_panel = PanelContainer.new()
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(CARD_W, 0)
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	MenuKit.heading(box, tr("Settings"), "设", 38)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 4)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := InkMenuButton.new(tr(TABS[i]), 22)
		b.tab = true
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(140, 46)
		b.focus_entered.connect(func() -> void: _select_tab(i))
		b.pressed.connect(func() -> void: _select_tab(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	box.add_child(Ornament.new())
	var pages := Control.new()
	pages.custom_minimum_size = Vector2(CARD_W, 350)
	box.add_child(pages)
	for i in TABS.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.add_child(page)
		_tab_pages.append(page)
	_build_audio(_tab_pages[0])
	_build_video(_tab_pages[1])
	_build_gameplay(_tab_pages[2])
	_controls = ControlsTab.new()
	_tab_pages[3].add_child(_controls)
	_back = MenuKit.button(box, tr("Back"), close, 22)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.custom_minimum_size = Vector2(200, 46)
	resized.connect(_layout)
	_panel.resized.connect(_layout)
	_panel.minimum_size_changed.connect(_layout)
	_select_tab(0)
	visible = false


## Opens on the first tab, docked left (from the match menu) or centred.
func open(left := false) -> void:
	dock_left = left
	_dim.color = Color(UiStyle.INK, 0.25 if left else 0.45)
	for s in _syncs:
		s.call()
	if _language != null:
		_language.disabled = left  # mid-Match: the menus rebuild only from the main menu
		_language_note.visible = left
	visible = true
	_select_tab(_tab)
	_tab_buttons[_tab].grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		# An open drop-down list closes first.
		var focus := get_viewport().gui_get_focus_owner()
		if focus is OptionButton and (focus as OptionButton).get_popup().visible:
			return
		accept_event()
		MenuKit.click()
		close()


func _layout() -> void:
	if _panel == null:
		return
	var need := _panel.get_combined_minimum_size()
	var k := minf(1.0, minf(size.x * 0.96 / maxf(need.x, 1.0), size.y * 0.96 / maxf(need.y, 1.0)))
	_panel.scale = Vector2(k, k)
	_panel.size = need
	var w := need * k
	if dock_left:
		_panel.position = Vector2(maxf(16.0, size.x * 0.03), (size.y - w.y) * 0.5).floor()
	else:
		_panel.position = ((size - w) * 0.5).floor()


func _select_tab(i: int) -> void:
	_tab = i
	# Keys on the tab row: the focus follows the chosen tab.
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus is InkMenuButton and _tab_buttons.has(focus) and focus != _tab_buttons[i]:
		_tab_buttons[i].grab_focus()
	for j in _tab_pages.size():
		_tab_pages[j].visible = j == i
		_tab_buttons[j].set_pressed_no_signal(j == i)
		_tab_buttons[j].queue_redraw()
	# Down from the tab row goes into this tab; up from its first control comes back.
	var first := MenuKit.first_focus(_tab_pages[i])
	for b in _tab_buttons:
		b.focus_neighbor_bottom = b.get_path_to(first if first != null else _back)
	_back.focus_neighbor_bottom = _back.get_path_to(_tab_buttons[i])
	_back.focus_neighbor_top = NodePath()


# --- Rows ------------------------------------------------------------------------

func _row(parent: Node, text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var l := MenuKit.label(row, text, 19, UiStyle.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 300)
	row.add_child(control)
	return row


## A 0..1 setting as a percentage slider.
func _slider(parent: Node, text: String, key: String, lo := 0.0, hi := 1.0) -> HSlider:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 10)
	var s := HSlider.new()
	s.min_value = lo * 100.0
	s.max_value = hi * 100.0
	s.step = 5
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(220, 28)
	MenuKit.style_slider(s)
	holder.add_child(s)
	var value := MenuKit.label(holder, "", 17, Color(UiStyle.INK, 0.8))
	value.custom_minimum_size = Vector2(56, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sync := func() -> void:
		s.set_value_no_signal(float(_settings.get_value(key)) * 100.0)
		value.text = "%d%%" % roundi(s.value)
	sync.call()
	_syncs.append(sync)
	s.value_changed.connect(func(v: float) -> void:
		value.text = "%d%%" % roundi(v)
		_settings.set_value(key, v / 100.0)
		if key.begins_with("audio/") and key != "audio/music":
			MenuKit.tick())  # hear the new level
	_row(parent, text, holder)
	return s


func _toggle(parent: Node, text: String, key: String) -> Button:
	var b := Button.new()
	MenuKit.style_toggle(b)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	var holder := HBoxContainer.new()
	holder.alignment = BoxContainer.ALIGNMENT_BEGIN
	holder.add_child(b)
	var sync := func() -> void:
		b.set_pressed_no_signal(bool(_settings.get_value(key)))
		MenuKit.sync_toggle(b)
	sync.call()
	_syncs.append(sync)
	b.toggled.connect(func(on: bool) -> void: _settings.set_value(key, on))
	_row(parent, text, holder)
	return b


func _choice(parent: Node, text: String, key: String, items: Array) -> OptionButton:
	var o := OptionButton.new()
	for it: Variant in items:
		o.add_item(tr(String(it)))
	o.add_theme_font_size_override("font_size", 18)
	o.custom_minimum_size = Vector2(300, 44)
	MenuKit.focusable(o, 20)
	var sync := func() -> void: o.select(int(_settings.get_value(key)))
	sync.call()
	_syncs.append(sync)
	o.item_selected.connect(func(i: int) -> void:
		_settings.set_value(key, i)
		_after_video_change())
	_row(parent, text, o)
	return o


func _build_audio(page: VBoxContainer) -> void:
	for a in AUDIO:
		_slider(page, tr(String(a[0])), String(a[1]))
	page.add_child(_gap(8))
	MenuKit.note(page, tr("Music, sound effects and the fighters' and referee's voices each have their own level."), 15)


func _build_video(page: VBoxContainer) -> void:
	_choice(page, tr("Window"), "video/window_mode", GameSettings.WINDOW_MODES)
	var sizes: Array[String] = []
	for r in GameSettings.RESOLUTIONS:
		sizes.append("%d × %d" % [r.x, r.y])
	_resolution = _choice(page, tr("Window size"), "video/resolution", sizes)
	_toggle(page, tr("Vertical sync"), "video/vsync")
	_choice(page, tr("Graphics quality"), "video/quality", GameSettings.QUALITY_TEXT)
	_slider(page, tr("Interface size"), "video/ui_scale", GameSettings.UI_SCALE_MIN, GameSettings.UI_SCALE_MAX)
	_quality_note = MenuKit.note(page, "", 15)
	_syncs.append(_after_video_change)
	_after_video_change()


func _after_video_change() -> void:
	if _resolution != null:
		_resolution.disabled = int(_settings.get_value("video/window_mode")) != 0
	if _quality_note != null:
		var q := _settings.quality()
		_quality_note.text = tr("%s: shadows %s, smoothing %s, %d%% particles. Window size applies in windowed mode.") % [
			tr(GameSettings.QUALITY_TEXT[int(_settings.get_value("video/quality"))]),
			tr("on") if bool(q["shadows"]) else tr("off"),
			tr("on") if int(q["msaa"]) != Viewport.MSAA_DISABLED else tr("off"), roundi(float(q["particles"]) * 100.0)]


func _build_gameplay(page: VBoxContainer) -> void:
	_build_language(page)
	_slider(page, tr("Camera shake"), "gameplay/shake")
	_toggle(page, tr("Reduced flashing"), "gameplay/reduced_flash")
	_toggle(page, tr("Hit-stop (freeze on big hits)"), "gameplay/hitstop")
	_toggle(page, tr("Combo counter"), "gameplay/combo_counter")
	var name_edit := LineEdit.new()
	name_edit.max_length = 16
	name_edit.placeholder_text = tr("Your name")
	name_edit.custom_minimum_size = Vector2(300, 42)
	var sync := func() -> void: name_edit.text = _settings.player_name()
	sync.call()
	_syncs.append(sync)
	name_edit.text_changed.connect(func(t: String) -> void: _settings.set_value("gameplay/player_name", t))
	_row(page, tr("Player name"), name_edit)
	_language_note = MenuKit.note(page, tr("Change the language from the main menu."), 15)
	_language_note.visible = false


## The language (ADR 0018): the system's, or one of L10n.LANGUAGES, each by
## its own name. Choosing one rebuilds the menus in it (Client).
func _build_language(page: VBoxContainer) -> void:
	var o := OptionButton.new()
	o.add_item(tr("System language"))
	for code: String in L10n.LANGUAGES:
		o.add_item(String(L10n.NATIVE_NAMES[code]))
	for i in o.item_count:
		o.set_item_auto_translate_mode(i, Node.AUTO_TRANSLATE_MODE_DISABLED)
	o.add_theme_font_size_override("font_size", 18)
	o.custom_minimum_size = Vector2(300, 44)
	MenuKit.focusable(o, 20)
	var sync := func() -> void: o.select(L10n.LANGUAGES.find(_settings.language()) + 1)
	sync.call()
	_syncs.append(sync)
	o.item_selected.connect(func(i: int) -> void:
		_settings.set_value("gameplay/language", "" if i == 0 else L10n.LANGUAGES[i - 1]))
	_language = o
	_row(page, tr("Language"), o)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
