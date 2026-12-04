extends SceneTree
## Saves screenshots of the menu look and the parry cue, to check them by eye.
## Needs a window (not --headless):
##   godot --path . --script res://tools/ui_preview.gd -- <out dir>

var _out: String = "user://"
var _frames: int = 0
var _cue: ParryCue
var _hajime: HajimeCue
var _shots: Array = [[20, "menu"], [24, "cue_0.05"], [28, "cue_0.12"], [36, "cue_0.25"], [60, "cue_0.65"],
	[150, "hajime_0.15"], [160, "hajime_0.3"], [178, "hajime_0.6"], [218, "hajime_1.3"]]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.size = Vector2i(1280, 720)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(InkBackdrop.new())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiStyle.panel_theme()
	layer.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Leaping Tiger"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", UiStyle.LACQUER)
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", UiStyle.GOLD)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Knock your friends off the arena."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var edit := LineEdit.new()
	edit.placeholder_text = "Your name"
	box.add_child(edit)
	var b := Button.new()
	b.text = "Create room"
	box.add_child(b)
	var check := CheckBox.new()
	check.text = "Twists: random happenings mid-round"
	check.button_pressed = true
	box.add_child(check)
	_cue = ParryCue.new()
	layer.add_child(_cue)
	_hajime = HajimeCue.new()
	layer.add_child(_hajime)
	process_frame.connect(_tick)


func _tick() -> void:
	_frames += 1
	if _frames == 21:
		_cue.play(true)
	if _frames == 141:
		_hajime.play()
	for s: Array in _shots:
		if int(s[0]) == _frames:
			var path := "%s/ui_%s.png" % [_out, String(s[1])]
			root.get_texture().get_image().save_png(path)
			print("saved ", path)
	if _frames > 220:
		quit(0)
