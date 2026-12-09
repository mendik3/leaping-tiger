class_name SignatureCooldown
extends Control
## The fighter's signature badge fills clockwise as its cooldown finishes.

var _animal := ""
var _badge: Texture2D
var _fraction := 1.0
var _usable := true
var _key := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -110
	offset_right = -22
	offset_top = -150
	offset_bottom = -50


func set_signature(animal: String, cooldown: float, duration: float, usable: bool, key: String) -> void:
	if _animal != animal:
		_animal = animal
		var path := SigIcon.BADGES % animal
		_badge = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_fraction = clampf(1.0 - cooldown / duration, 0.0, 1.0) if duration > 0.0 else 1.0
	_usable = usable
	_key = key
	queue_redraw()


func _draw() -> void:
	var center := Vector2(44, 43)
	var radius := 37.0
	draw_circle(center + Vector2(0, 2), radius + 5, Color(0, 0, 0, 0.55))
	if _badge != null:
		draw_texture_rect(_badge, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), false)
	else:
		draw_circle(center, radius, UiStyle.LACQUER)
	# Darken the part not yet recharged, leaving the artwork visible beneath it.
	if _fraction < 1.0:
		var points := PackedVector2Array([center])
		var start := -PI / 2.0 + TAU * _fraction
		var end := 3.0 * PI / 2.0
		var segments := maxi(2, ceili((1.0 - _fraction) * 64))
		for i in segments + 1:
			var angle := lerpf(start, end, float(i) / float(segments))
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, Color(0.035, 0.03, 0.025, 0.76))
	elif not _usable:
		draw_circle(center, radius, Color(0.035, 0.03, 0.025, 0.35))
	draw_arc(center, radius + 3, 0, TAU, 64, Color(UiStyle.INK, 0.9), 5, true)
	if _fraction > 0.0:
		draw_arc(center, radius + 3, -PI / 2.0, -PI / 2.0 + TAU * _fraction, 64,
			UiStyle.GOLD_LIGHT if _usable else UiStyle.GOLD, 3, true)
	# The binding stays legible at any stage of the cooldown.
	var font := UiStyle.body_font()
	var key_width := font.get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var pill_width := maxf(24, key_width + 12)
	var pill := StyleBoxFlat.new()
	pill.bg_color = UiStyle.INK
	pill.border_color = UiStyle.GOLD
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(4)
	draw_style_box(pill, Rect2(center.x - pill_width * 0.5, 76, pill_width, 22))
	draw_string(font, Vector2(center.x - key_width * 0.5, 92), _key,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiStyle.CREAM)
