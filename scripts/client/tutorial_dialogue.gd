class_name TutorialDialogue
extends Control
## Bao's compact teaching card lives at the lower left, clear of the arena's
## centre, the Balance gauges and the controls along the foot of the screen.

const PORTRAIT := preload("res://assets/icons/spirits/panda.svg")
const PORTRAIT_SIZE := 96.0

const BODY_SIZE := 18
const LINE_SPACING := 3
const LEFT := 14.0
## Half the room kept free in the middle of the screen's foot: the charge bar
## (320 px wide) and the longest hint above it, "Release, then press … to climb".
const CENTRE_CLEAR := 190.0

var _body_font: FontVariation
var _body: Label
var _heading: Label
var _progress: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_body_font = FontVariation.new()
	_body_font.base_font = load(UiStyle.BODY_FONT) as FontFile
	_body_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 650}
	_body_font.fallbacks = [UiStyle.glyph_font()]
	_body = Label.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_override("font", _body_font)
	_body.add_theme_font_size_override("font_size", BODY_SIZE)
	_body.add_theme_constant_override("line_spacing", LINE_SPACING)
	_body.add_theme_color_override("font_color", UiStyle.CREAM)
	add_child(_body)
	_heading = Label.new()
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading.text = "MASTER BAO"
	_heading.add_theme_font_override("font", UiStyle.display_font())
	_heading.add_theme_font_size_override("font_size", 16)
	_heading.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	add_child(_heading)
	_progress = Label.new()
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress.add_theme_font_override("font", UiStyle.body_font())
	_progress.add_theme_font_size_override("font_size", 13)
	_progress.add_theme_color_override("font_color", Color(UiStyle.CREAM, 0.72))
	add_child(_progress)
	get_viewport().size_changed.connect(_layout)
	_layout()


func show_lesson(message: String, step: int, total: int) -> void:
	var clean := message.trim_prefix("MASTER BAO  ·  ")
	if _body.text != clean:
		_body.text = clean
		_layout()
	_progress.text = "LESSON %d / %d" % [mini(step + 1, total), total] if step < total else "COMPLETE"


func _layout() -> void:
	if _body == null:
		return
	var viewport_width := get_viewport_rect().size.x
	var width := clampf(minf(viewport_width * 0.40, viewport_width * 0.5 - CENTRE_CLEAR - LEFT), 350.0, 510.0)
	# Reflow longer lessons instead of clipping the final line.
	_body.position = Vector2(112, 48)
	_body.size = Vector2(width - 130, 1)
	var text_size := _body_font.get_multiline_string_size(_body.text, HORIZONTAL_ALIGNMENT_LEFT, width - 130, BODY_SIZE)
	var lines := maxi(1, roundi(text_size.y / _body_font.get_height(BODY_SIZE)))
	var height := maxf(130.0, 64.0 + text_size.y + (lines - 1) * LINE_SPACING)
	offset_left = LEFT
	offset_right = LEFT + width
	offset_bottom = -48
	offset_top = -48 - height
	_heading.position = Vector2(112, 13)
	_heading.size = Vector2(width - 220, 25)
	_progress.position = Vector2(width - 126, 16)
	_progress.size = Vector2(108, 20)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.075, 0.06, 0.94)
	box.border_color = Color(UiStyle.GOLD, 0.75)
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 6
	draw_style_box(box, Rect2(0, 0, w, h))
	# A little speech tail points toward Bao's portrait.
	draw_colored_polygon(PackedVector2Array([Vector2(103, 53), Vector2(112, 47), Vector2(112, 60)]), UiStyle.GOLD)
	draw_line(Vector2(112, 39), Vector2(w - 18, 39), Color(UiStyle.GOLD, 0.35), 1.0, true)
	draw_circle(Vector2(55, 66), 47, Color("284b35"))
	draw_arc(Vector2(55, 66), 47, 0, TAU, 48, UiStyle.GOLD, 2.0, true)
	draw_texture_rect(PORTRAIT, Rect2(7, 18, PORTRAIT_SIZE, PORTRAIT_SIZE), false)
