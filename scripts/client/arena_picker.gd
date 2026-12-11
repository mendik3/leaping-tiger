class_name ArenaPicker
extends Control
## The Room's Arena choice (glossary: Arena): a tile in the Settings column
## showing the chosen Arena's logo and name ("Random" when the Room picks a
## new Arena every round), styled like the Wacko mode tile. Clicking it opens
## a grid of every Arena over the Room, each a tile with its logo, name and
## Hazard line (ArenaTile); picking one closes the grid. Click outside or
## press Esc to close it unchanged. Client only.
##
## Emits `chosen` with an Arena id or Rules.RANDOM_ARENA; the client sends it
## to the server and calls set_choice() when the Room's state comes back.

signal chosen(arena_id: String)

const LOGO := 72.0

var choice: String = Rules.RANDOM_ARENA

var _emblem: ArenaEmblem
var _hover: bool = false
var _t: float = 0.0
var _layer: CanvasLayer = null
var _overlay: Control = null
var _sheet: PanelContainer = null
var _tiles: Array[ArenaTile] = []


func _init() -> void:
	custom_minimum_size = Vector2(0, 96)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("Choose the Arena")
	_emblem = ArenaEmblem.new()
	_emblem.arena_id = choice
	_emblem.size = Vector2(LOGO, LOGO)
	add_child(_emblem)
	MenuKit.tile_focus(self, func(on: bool) -> void:
		_hover = on
		queue_redraw(), open)
	resized.connect(func() -> void: _emblem.position = Vector2(14.0, (size.y - LOGO) * 0.5))


## The Room's choice changed (or the client is told it on joining).
func set_choice(id: String) -> void:
	id = Rules.clean_arena_choice(id)
	if id == choice:
		return
	choice = id
	_emblem.arena_id = id
	# A little turn of the medallion as the new choice lands.
	_emblem.spin = -0.5
	create_tween().tween_property(_emblem, "spin", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for tile in _tiles:
		tile.set_selected(tile.arena_id == choice)
	queue_redraw()


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func open() -> void:
	if _overlay == null:
		_build_overlay()
	for tile in _tiles:
		tile.set_selected(tile.arena_id == choice)
	_overlay.visible = true
	_overlay.modulate.a = 0.0
	_sheet.pivot_offset = _sheet.size * 0.5
	_sheet.scale = Vector2.ONE * 0.92
	var tw := create_tween().set_parallel()
	tw.tween_property(_overlay, "modulate:a", 1.0, 0.14)
	tw.tween_property(_sheet, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Keys and a gamepad start on the Room's current choice.
	for tile in _tiles:
		if tile.arena_id == choice:
			tile.grab_focus.call_deferred()


func close() -> void:
	if _overlay != null and _overlay.visible:
		_overlay.visible = false
		if is_visible_in_tree():
			grab_focus.call_deferred()  # back on the Arena tile it was opened from


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		open()
		accept_event()


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# The grid closes by itself if the Room goes away under it (a match starts).
	if is_open() and not is_visible_in_tree():
		close()
	if _hover:
		_t += delta
		queue_redraw()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(40)
	box.corner_detail = 16
	box.anti_aliasing = true
	box.bg_color = Color("efe2c2") if _hover else Color("f6ebd2")
	box.border_color = UiStyle.GOLD if _hover else Color(UiStyle.PAPER_EDGE, 0.8)
	box.set_border_width_all(3)
	box.shadow_color = Color(UiStyle.GOLD, 0.45) if _hover else Color(0, 0, 0, 0.12)
	box.shadow_size = 10 if _hover else 4
	draw_style_box(box, Rect2(Vector2.ZERO, size))

	var font := UiStyle.brush_font()
	var x := 14.0 + LOGO + 14.0
	var chevron_w := 26.0
	var room_w := size.x - x - chevron_w - 12.0
	draw_string(UiStyle.body_font(), Vector2(x, size.y * 0.5 - 14.0), tr("ARENA"), HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_CAPTION, Color(UiStyle.LACQUER, 0.85))
	var title := ArenaEmblem.title_of(choice)
	var title_size := 24
	while title_size > 15 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > room_w:
		title_size -= 1
	draw_string(font, Vector2(x, size.y * 0.5 + 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, room_w, title_size,
		UiStyle.INK)
	# A gold chevron that nudges right while hovered: there is more inside.
	var cx := size.x - chevron_w - 2.0 + (sin(_t * 6.0) * 2.5 if _hover else 0.0)
	var cy := size.y * 0.5
	var col := UiStyle.LACQUER if _hover else Color(UiStyle.PAPER_EDGE, 1.0)
	draw_polyline(PackedVector2Array([Vector2(cx, cy - 9.0), Vector2(cx + 8.0, cy), Vector2(cx, cy + 9.0)]),
		col, 3.5, true)


# --- The grid --------------------------------------------------------------

func _build_overlay() -> void:
	# Its own canvas layer, so it covers the whole Room whatever the parents.
	_layer = CanvasLayer.new()
	_layer.layer = 20
	add_child(_layer)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.theme = UiStyle.panel_theme()
	_layer.add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(UiStyle.INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed:
			close())
	_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	_sheet = PanelContainer.new()
	center.add_child(_sheet)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_sheet.add_child(box)

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	box.add_child(head)
	var seal := Ornament.new("场")
	seal.custom_minimum_size = Vector2(34, 34)
	head.add_child(seal)
	var title := Label.new()
	title.text = tr("Choose the Arena")
	title.theme_type_variation = &"TitleLabel"
	title.add_theme_font_size_override("font_size", 38)
	head.add_child(title)
	box.add_child(Ornament.new("", tr("every Arena has its own Hazard")))

	# Random first, then every Arena in Rules order, in two centred rows.
	var ids: Array[String] = [Rules.RANDOM_ARENA]
	for id: String in Rules.ARENAS:
		ids.append(id)
	var per_row := ceili(ids.size() / 2.0)
	var row: HBoxContainer = null
	for i in ids.size():
		if i % per_row == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 12)
			box.add_child(row)
		var tile := ArenaTile.new()
		tile.setup(ids[i])
		tile.chosen.connect(_on_tile_chosen)
		row.add_child(tile)
		_tiles.append(tile)

	var back := Button.new()
	back.text = tr("Back to the Room")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiStyle.style_quiet_button(back)
	MenuKit.focus_ring(back)
	back.pressed.connect(close)
	box.add_child(back)


func _on_tile_chosen(id: String) -> void:
	set_choice(id)
	chosen.emit(id)
	# Close a beat later, so the chosen tile is seen to light up.
	get_tree().create_timer(0.18).timeout.connect(close)
