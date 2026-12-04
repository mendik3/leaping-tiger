class_name SigIcon
extends Control
## A round badge picturing one animal's Signature (glossary: Signature) in the
## animal-spirit style: a cream paper-cut glyph on a face in the animal's own
## colour, with a gold rim and cloud curls. The badges are SVGs in
## assets/icons/signatures/, written by tools/icons/make_spirits.py. Client
## only, look only. Set `animal`.

const BADGES := "res://assets/icons/signatures/%s.svg"

var animal: String = "":
	set(v):
		animal = v
		_badge = load(BADGES % v) as Texture2D if ResourceLoader.exists(BADGES % v) else null
		queue_redraw()

var _badge: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The badge is imported large and shown small: mipmaps keep it crisp.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side < 2.0:
		return
	var rect := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	if _badge != null:
		draw_texture_rect(_badge, rect, false)
	else:
		draw_circle(rect.get_center(), side * 0.5, UiStyle.GOLD)
		draw_circle(rect.get_center(), side * 0.44, UiStyle.LACQUER)
