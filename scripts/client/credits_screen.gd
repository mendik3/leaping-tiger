class_name CreditsScreen
extends Control
## The credits: a paper card with who and what made the game, in two
## columns. ui_cancel (or Back) returns to the main menu. Client only.

signal closed

## Each section: its heading and its lines. Lines marked l10n are translated
## (L10n); the others (names, addresses) are shown as they are. A line holding
## "\n" shows on two lines, wherever the translation puts the break.
const SECTIONS: Array[Array] = [
	["Made by",  # l10n
		["The Leaping Tiger friends",  # l10n
		"with Claude (Anthropic) as a pair programmer"]],  # l10n
	["Engine",  # l10n
		["Godot Engine 4 (MIT licence)",  # l10n
		"godotengine.org"]],
	["Fonts (SIL Open Font License)",  # l10n
		["Shojumaru by Astigmatic",  # l10n
		"Ma Shan Zheng by Ma Shan Zheng",  # l10n
		"Nunito by Vernon Adams",  # l10n
		"Rubik by Hubert and Fischer"]],  # l10n
	["Music, sounds and voices",  # l10n
		["Synthesised in code (tools/audio)",  # l10n
		"The referee's and the Giant AI's\nvoices are AI-generated",  # l10n
		"(OpenAI gpt-audio, via OpenRouter)"]],  # l10n
	["Translations",  # l10n
		["Russian and Hebrew are\nAI-translated (Claude, via OpenRouter)"]],  # l10n
	["Art",  # l10n
		["Every fighter, Arena and logo\ndrawn in code: no bought assets"]],  # l10n
	["Thanks",  # l10n
		["Every friend who got knocked\noff the Arena while we tuned it"]],  # l10n
]

var _back: Button
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiStyle.panel_theme()
	add_child(MenuVignette.new())
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_panel = PanelContainer.new()
	holder.add_child(_panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(720, 0)
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	MenuKit.heading(col, tr("Credits"), "谢", 42)
	col.add_child(Ornament.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	for s in SECTIONS:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		grid.add_child(cell)
		var head := MenuKit.label(cell, tr(String(s[0])).to_upper(), UiStyle.SIZE_CAPTION)
		head.theme_type_variation = &"CaptionLabel"
		for line: String in s[1]:
			MenuKit.label(cell, tr(line), 18, UiStyle.INK)
	col.add_child(Ornament.new())
	_back = MenuKit.button(col, tr("Back"), func() -> void: closed.emit(), 22)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.custom_minimum_size = Vector2(200, 46)
	var fit := func() -> void:
		var need := _panel.get_combined_minimum_size()
		var k := minf(1.0, minf(holder.size.x * 0.95 / maxf(need.x, 1.0), holder.size.y * 0.95 / maxf(need.y, 1.0)))
		_panel.scale = Vector2(k, k)
		_panel.size = need
		_panel.position = ((holder.size - need * k) * 0.5).floor()
	holder.resized.connect(fit)
	_panel.resized.connect(fit)
	_panel.minimum_size_changed.connect(fit)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_back.grab_focus.call_deferred())


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		accept_event()
		MenuKit.click()
		closed.emit()
