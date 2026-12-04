class_name EdgeFlash
extends Control
## A brief gold glow around the screen's edges (a Parry): bright at the rim,
## fading to nothing a short way in, so the fight in the middle stays clear.
## Client only, look only. Call play(strength); it is gone in about 0.11 s.

const LIFE := 0.11
const DEPTH := 0.12  ## how far in it reaches, as a share of the screen's short side
const BANDS := 6

var _t: float = LIFE
var _strength: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## strength 0..1: 1 for the local player's own Parry, less for others'.
func play(strength: float) -> void:
	_t = 0.0
	_strength = clampf(strength, 0.0, 1.0)
	queue_redraw()


func _process(delta: float) -> void:
	if _t >= LIFE:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if _t >= LIFE:
		return
	var a := _strength * (1.0 - _t / LIFE)
	var depth := minf(size.x, size.y) * DEPTH
	# Nested bands, each a little dimmer: a cheap soft gradient from the rim inward.
	for k in BANDS:
		var f := float(k) / BANDS
		var w := depth * (1.0 - f) / BANDS * 1.0 + 1.0
		var inset := depth * f
		var c := Color(UiStyle.GOLD_LIGHT, 0.32 * a * pow(1.0 - f, 1.6))
		var r := Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
		draw_rect(Rect2(r.position, Vector2(r.size.x, w)), c)
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - w), Vector2(r.size.x, w)), c)
		draw_rect(Rect2(Vector2(r.position.x, r.position.y + w), Vector2(w, r.size.y - 2.0 * w)), c)
		draw_rect(Rect2(Vector2(r.end.x - w, r.position.y + w), Vector2(w, r.size.y - 2.0 * w)), c)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Color.WHITE, 0.5 * a), false, 3.0)
