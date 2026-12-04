class_name MenuVignette
extends Control
## A soft ink vignette over the backdrop, so the main menu's logo and card
## stand forward: the edges darken like the rim of an ink-wash scroll, and a
## faint warm wash pools behind the logo. Client only, look only.

## Where the warm pool sits, as a share of the screen.
var pool_at := Vector2(0.33, 0.45)

var _pool := GradientTexture2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.93, 0.78, 0.32), Color(1.0, 0.93, 0.78, 0.0)])
	_pool.gradient = g
	_pool.fill = GradientTexture2D.FILL_RADIAL
	_pool.fill_from = Vector2(0.5, 0.5)
	_pool.fill_to = Vector2(0.5, 0.0)
	_pool.width = 128
	_pool.height = 128
	resized.connect(queue_redraw)


func _draw() -> void:
	var sz := size
	var pool := Vector2(sz.y * 1.1, sz.y * 0.9)
	draw_texture_rect(_pool, Rect2(sz * pool_at - pool * 0.5, pool), false)
	# Darkened edges: bands that fade inward from each side.
	var ink := Color(0.06, 0.05, 0.04)
	var edge := Color(ink, 0.55)
	var clear := Color(ink, 0.0)
	var dx := sz.x * 0.16
	var dy := sz.y * 0.2
	_quad(Vector2(0, 0), Vector2(dx, 0), Vector2(dx, sz.y), Vector2(0, sz.y), edge, clear, clear, edge)
	_quad(Vector2(sz.x - dx, 0), Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(sz.x - dx, sz.y),
		clear, edge, edge, clear)
	_quad(Vector2(0, 0), Vector2(sz.x, 0), Vector2(sz.x, dy), Vector2(0, dy), edge, edge, clear, clear)
	_quad(Vector2(0, sz.y - dy), Vector2(sz.x, sz.y - dy), Vector2(sz.x, sz.y), Vector2(0, sz.y),
		clear, clear, edge, edge)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([ca, cb, cc, cd]))
