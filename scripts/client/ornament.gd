class_name Ornament
extends Control
## Menu decoration, client only, look only. With no `glyph` it is a gold
## divider: two tapering lines meeting a cloud-scroll knot, with an optional
## `caption` in the middle. With a `glyph` it is a red seal stamp with that
## character (UiStyle.draw_seal).

var glyph: String = ""
var caption: String = ""
var caption_size: int = 17


func _init(seal_glyph: String = "", text: String = "") -> void:
	glyph = seal_glyph
	caption = text
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(64, 64) if glyph != "" else Vector2(0, 26)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _draw() -> void:
	if glyph != "":
		UiStyle.draw_seal(self, size * 0.5, minf(size.x, size.y) * 0.42, glyph, -6.0, 1.0)
		return
	var mid := size * 0.5
	var half_gap := 18.0
	if caption != "":
		var font := UiStyle.body_font()
		var text_size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size)
		half_gap = text_size.x * 0.5 + 14.0
		draw_string(font, Vector2(mid.x - text_size.x * 0.5, mid.y + caption_size * 0.36), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size, Color(UiStyle.INK, 0.6))
	else:
		_cloud(mid, 9.0)
	var gold := Color(UiStyle.GOLD, 0.95)
	for side: float in [-1.0, 1.0]:
		var a := Vector2(mid.x + side * half_gap, mid.y)
		var b := Vector2(mid.x + side * (size.x * 0.5 - 4.0), mid.y)
		# A tapering stroke: thick at the centre, a hairline at the end.
		draw_colored_polygon(PackedVector2Array([a + Vector2(0, -1.6), b, a + Vector2(0, 1.6)]), gold)
		var dot := a + Vector2(side * 10.0, 0)
		draw_colored_polygon(PackedVector2Array([dot + Vector2(-4, 0), dot + Vector2(0, -4), dot + Vector2(4, 0),
			dot + Vector2(0, 4)]), gold)


## A small auspicious-cloud knot: a spiral with two curls either side.
func _cloud(at: Vector2, r: float) -> void:
	var gold := UiStyle.GOLD
	_spiral(at, r, 1.0, gold)
	_spiral(at + Vector2(-r * 1.3, r * 0.35), r * 0.55, -1.0, gold)
	_spiral(at + Vector2(r * 1.3, r * 0.35), r * 0.55, 1.0, gold)


func _spiral(at: Vector2, r: float, turn: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for k in 28:
		var f := float(k) / 27.0
		var ang := turn * f * TAU * 1.25 + PI
		pts.append(at + Vector2(cos(ang), sin(ang)) * r * (1.0 - 0.75 * f))
	draw_polyline(pts, colour, 2.0, true)
