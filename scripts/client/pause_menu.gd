class_name PauseMenu
extends Control
## The match menu (Esc, or Start on a pad): a paper card docked at the left
## edge, clear of the Arena in the middle, with Resume, Settings and Leave
## match (which asks first), plus Fighter select, which ends the match for
## the whole Room and takes everyone back to the Room's fighter select. It does not pause anything: the match is online
## and keeps running, and while the menu is open your fighter just stands
## (client.gd sends it no input). Client only.

signal resume_requested
signal settings_requested
signal leave_confirmed
signal fighter_select_requested  ## end the match for the whole Room, back to fighter select

var _shade: Control
var _panel: PanelContainer
var _main: VBoxContainer
var _confirm: VBoxContainer
var _resume: Button
var _stay: Button
var _note: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiStyle.panel_theme()
	_shade = Control.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.draw.connect(_draw_shade)
	add_child(_shade)
	_panel = PanelContainer.new()
	add_child(_panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(330, 0)
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	MenuKit.heading(col, tr("Match menu"), "停", 30)
	col.add_child(Ornament.new())
	_note = MenuKit.note(col, "", 15, UiStyle.LACQUER)
	_note.custom_minimum_size = Vector2(320, 0)

	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 2)
	col.add_child(_main)
	_resume = InkMenuButton.new(tr("Resume"), 28)
	_resume.pressed.connect(func() -> void: resume_requested.emit())
	_main.add_child(_resume)
	var settings := InkMenuButton.new(tr("Settings"), 28)
	settings.pressed.connect(func() -> void: settings_requested.emit())
	_main.add_child(settings)
	var select := InkMenuButton.new(tr("Fighter select"), 28)
	select.note = tr("ends this match for everyone")
	select.pressed.connect(func() -> void: fighter_select_requested.emit())
	_main.add_child(select)
	var leave := InkMenuButton.new(tr("Leave match"), 28)
	leave.pressed.connect(func() -> void: _ask(true))
	_main.add_child(leave)
	MenuKit.chain_vertical([_resume, settings, select, leave])

	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 8)
	col.add_child(_confirm)
	MenuKit.label(_confirm, tr("Leave the match?"), 26, UiStyle.LACQUER).add_theme_font_override(
		"font", UiStyle.display_font())
	MenuKit.note(_confirm, tr("Your fighter drops out and you go back to the main menu. The others play on."), 15) \
		.custom_minimum_size = Vector2(320, 0)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_confirm.add_child(row)
	var yes := MenuKit.button(row, tr("Leave"), func() -> void: leave_confirmed.emit(), 22)
	yes.custom_minimum_size = Vector2(130, 48)
	_stay = Button.new()
	_stay.text = tr("Stay")
	UiStyle.style_quiet_button(_stay)
	_stay.add_theme_font_size_override("font_size", 22)
	_stay.custom_minimum_size = Vector2(130, 48)
	MenuKit.focusable(_stay)
	_stay.pressed.connect(func() -> void: _ask(false))
	row.add_child(_stay)
	resized.connect(_layout)
	_panel.resized.connect(_layout)
	_panel.minimum_size_changed.connect(_layout)
	visible = false


## Opens the menu. `local`: a quick match on this machine (same wording,
## but no friends to keep waiting).
func open(local := false) -> void:
	_note.text = (tr("The match keeps running while this menu is open — your fighter stands still.") if not local
		else tr("The bots keep fighting while this menu is open — your fighter stands still."))
	visible = true
	_ask(false)


func close() -> void:
	visible = false


func _ask(leaving: bool) -> void:
	_main.visible = not leaving
	_confirm.visible = leaving
	(_stay if leaving else _resume).grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		accept_event()
		MenuKit.click()
		if _confirm.visible:
			_ask(false)
		else:
			resume_requested.emit()


func _layout() -> void:
	var need := _panel.get_combined_minimum_size()
	var k := minf(1.0, size.y * 0.92 / maxf(need.y, 1.0))
	_panel.scale = Vector2(k, k)
	_panel.size = need
	_panel.position = Vector2(maxf(16.0, size.x * 0.03), (size.y - need.y * k) * 0.5).floor()
	_shade.queue_redraw()


## An ink wash fading in from the left edge behind the card; the middle of
## the screen stays clear.
func _draw_shade() -> void:
	var sz := _shade.size
	var w := minf(sz.x * 0.55, _panel.position.x + _panel.size.x * _panel.scale.x + 160.0)
	var ink := Color(UiStyle.INK, 0.62)
	var clear := Color(UiStyle.INK, 0.0)
	_shade.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, sz.y), Vector2(0, sz.y)]),
		PackedColorArray([ink, clear, clear, ink]))
