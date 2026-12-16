class_name CreditsScreen
extends Control
## The credits: a paper card with who and what made the game, in two
## columns. ui_cancel (or Back) returns to the main menu. Client only.

signal closed

const SECTIONS: Array[Array] = [
	["Made by", ["The Leaping Tiger friends", "with Claude (Anthropic) as a pair programmer"]],
	["Engine", ["Godot Engine 4 (MIT licence)", "godotengine.org"]],
	["Fonts (SIL Open Font License)", ["Shojumaru by Astigmatic", "Ma Shan Zheng by Ma Shan Zheng", "Nunito by Vernon Adams"]],
	["Music, sounds and voices", ["The music is AI-generated", "(Google Lyria 3, via OpenRouter)", "Sound effects synthesised in code",
		"The referee's and the Giant AI's", "voices are AI-generated", "(OpenAI gpt-audio, via OpenRouter)"]],
	["Art", ["Every fighter, Arena and logo", "drawn in code: no bought assets", "The menu portraits and Arena splashes",
		"are AI-generated from our own renders", "(Google Nano Banana 3, via OpenRouter)"]],
	["Thanks", ["Every friend who got knocked", "off the Arena while we tuned it"]],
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
	MenuKit.heading(col, "Credits", "谢", 42)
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
		var head := MenuKit.label(cell, String(s[0]).to_upper(), UiStyle.SIZE_CAPTION)
		head.theme_type_variation = &"CaptionLabel"
		for line: String in s[1]:
			MenuKit.label(cell, line, 18, UiStyle.INK)
	col.add_child(Ornament.new())
	_back = MenuKit.button(col, "Back", func() -> void: closed.emit(), 22)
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
