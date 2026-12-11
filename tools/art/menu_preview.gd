extends SceneTree
## Screenshots of the menu art in place (ADR 0018): every FighterCard with its
## portrait as the Room's fighter select lays them out (one chosen, one hovered),
## and the Arena pick's grid (ArenaPicker opened, ArenaTile splashes). Needs a
## window (not --headless):
##   godot --path . --script res://tools/art/menu_preview.gd -- <out dir>

var _out := "user://"
var _frame := 0
var _picker: ArenaPicker
var _cards: Control


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	FighterSelect.secret_unlocked = true  # show Princess Sparkle's card too
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(InkBackdrop.new())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiStyle.panel_theme()
	layer.add_child(center)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	center.add_child(grid)
	_cards = center
	var i := 0
	for a: String in Rules.ANIMALS:
		var card := FighterCard.new()
		grid.add_child(card)
		card.setup(a)
		var picked: Array[Color] = []
		if i < 2:
			picked.append(UiStyle.SLOT_COLORS[i])
		card.set_state(i == 0, picked)
		i += 1
	_picker = ArenaPicker.new()
	_picker.visible = false
	layer.add_child(_picker)
	process_frame.connect(_tick)


func _tick() -> void:
	_frame += 1
	if _frame == 20:
		_shot("fighter_select")
		_cards.visible = false
		_picker.visible = true
		_picker.set_choice("lantern_raft")
		_picker.open()
	elif _frame == 60:
		_shot("arena_pick")
		quit()


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.85)
	print("wrote ", name)
