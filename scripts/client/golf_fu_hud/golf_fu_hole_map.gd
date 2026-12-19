class_name GolfFuHoleMap
extends Control
## Golf-Fu's hole map (docs/golf-fu-course.md, Engine changes item 8): a small
## top-down map of the winding hole in a HUD corner, turned like the match
## camera (x right, the far end of the course up). It shows the fairway, its
## Bridges and Planks, ponds and lost-ball water, the tee and the flag, and on
## it every ball (a white dot rimmed in its golfer's colour) and every fighter
## (a dot in its colour; the own one larger and ringed in white, with a faint
## line to its ball). The Front-runner's dot gets its red lantern, as its name
## tag does.
##
## Client only, look only: set_hole() once per hole (the fixed shape, from
## GolfFuPath and the resolved hole, mapped once and drawn only then),
## set_marks() each frame from what the client already draws (only the small
## marks layer, a child, redraws). Sizes are in the HUD's 1280x720 canvas.

const MAX_SIZE := Vector2(250, 190)  ## the map's box at most (the hole fitted in it, its shape kept)
const PAD := 10.0  ## inside the frame
const MARGIN := 14.0  ## from the screen corner
const STEP := 1.5  ## m between the fairway's samples
const FAIRWAY := Color("7fae5a")
const FAIRWAY_EDGE := Color("3e5f2a")
const BRIDGE := Color("b0412f")
const WATER := Color("3f86a8")
const FRAME := Color(0.07, 0.055, 0.045, 0.72)
const LANTERN := Color(0.86, 0.06, 0.05)
const LANTERN_GOLD := Color(0.95, 0.72, 0.25)

## Mark kinds for set_marks().
enum Mark { BALL, FIGHTER }

var _quads: Array[PackedVector2Array] = []  ## the fairway, world (x, z), one quad per step
var _bridges: Array[PackedVector2Array] = []
var _ponds: Array[Vector3] = []  ## (x, z, radius)
var _pond_rects: Array[Rect2] = []
var _tee := Vector2.ZERO
var _cup := Vector2.ZERO
var _bounds := Rect2()
var _scale := 1.0
var _offset := Vector2.ZERO
## [kind, (x, z), colour, own, front-runner]: drawn in order (balls first).
var _marks: Array = []
var _hole := ""
## The fixed shape in map pixels, worked out once per hole.
var _edge_px: Array[PackedVector2Array] = []
var _fair_px: Array[PackedVector2Array] = []
var _bridge_px: Array[PackedVector2Array] = []
var _frame: StyleBoxFlat
var _marks_layer: Control


func _init() -> void:
	name = "GolfFuHoleMap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_frame = StyleBoxFlat.new()
	_frame.bg_color = FRAME
	_frame.set_corner_radius_all(8)
	_frame.border_color = Color(UiStyle.GOLD, 0.55)
	_frame.set_border_width_all(1)
	_marks_layer = Control.new()
	_marks_layer.name = "Marks"
	_marks_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_marks_layer)
	_marks_layer.draw.connect(_draw_marks)


## The hole to draw (its resolved spec, GolfFu.layout()); only winding holes
## have a map (an old straight hole is all on screen).
func set_hole(id: String, spec: Dictionary) -> void:
	if id == _hole:
		return
	_hole = id
	_quads.clear()
	_bridges.clear()
	_ponds.clear()
	_pond_rects.clear()
	if spec.is_empty() or not GolfFuPath.winds(spec):
		return
	var length := GolfFuPath.path_length(spec)
	var lo := Vector2(INF, INF)
	var hi := -lo
	var steps := maxi(2, ceili(length / STEP))
	var prev_l := Vector2.ZERO
	var prev_r := Vector2.ZERO
	for i in steps + 1:
		var s := length * float(i) / float(steps)
		var half := GolfFuPath.width_at(spec, s)
		var left := GolfFuPath.path_point(spec, s, -half)
		var right := GolfFuPath.path_point(spec, s, half)
		lo = lo.min(left).min(right)
		hi = hi.max(left).max(right)
		if i > 0:
			_quads.append(PackedVector2Array([prev_l, left, right, prev_r]))
		prev_l = left
		prev_r = right
	for piece: Dictionary in spec.get("floors", []):
		var a: Vector2 = piece["a"]
		var b: Vector2 = piece["b"]
		var across := (b - a).normalized().orthogonal() * float(piece["half"])
		_bridges.append(PackedVector2Array([a - across, b - across, b + across, a + across]))
		lo = lo.min(a).min(b)
		hi = hi.max(a).max(b)
	for zone: Variant in spec.get("lost", []):
		if zone is Rect2:
			_pond_rects.append(zone)
		elif zone is Vector3:
			_ponds.append(zone)
	_tee = spec["tee"]
	_cup = spec["cup"]
	_bounds = Rect2(lo, hi - lo)
	var room := MAX_SIZE - Vector2(PAD, PAD) * 2.0
	_scale = minf(room.x / maxf(1.0, _bounds.size.x), room.y / maxf(1.0, _bounds.size.y))
	size = _bounds.size * _scale + Vector2(PAD, PAD) * 2.0
	_offset = Vector2(PAD, PAD) - _bounds.position * _scale
	_edge_px.clear()
	_fair_px.clear()
	_bridge_px.clear()
	for q: PackedVector2Array in _quads:
		_edge_px.append(_to_map_all(_grow(q, 0.9)))
		_fair_px.append(_to_map_all(q))
	for b: PackedVector2Array in _bridges:
		_bridge_px.append(_to_map_all(b))
	queue_redraw()


## Whether a map is drawn for the hole set.
func has_map() -> bool:
	return not _quads.is_empty()


## The bottom-left corner of the screen (rect: the HUD's; the bottom right
## holds the Signature's cooldown), above `lift` px.
func place(rect: Rect2, lift := 0.0) -> void:
	position = Vector2(rect.position.x + MARGIN, rect.end.y - size.y - MARGIN - lift)


## Each frame: marks is [[Mark, (x, z), colour, own, front-runner], ...].
func set_marks(marks: Array) -> void:
	_marks = marks
	_marks_layer.queue_redraw()


func to_map(at: Vector2) -> Vector2:
	return at * _scale + _offset


## The fixed hole: drawn once per hole (set_hole), not each frame.
func _draw() -> void:
	if _quads.is_empty():
		return
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	# The fairway: a darker edge under it, then the felt.
	for q: PackedVector2Array in _edge_px:
		draw_colored_polygon(q, FAIRWAY_EDGE)
	for q: PackedVector2Array in _fair_px:
		draw_colored_polygon(q, FAIRWAY)
	for r: Rect2 in _pond_rects:
		draw_rect(Rect2(to_map(r.position), r.size * _scale), WATER)
	for p: Vector3 in _ponds:
		draw_circle(to_map(Vector2(p.x, p.y)), maxf(1.5, p.z * _scale), WATER)
	for b: PackedVector2Array in _bridge_px:
		draw_colored_polygon(b, BRIDGE)
	# The tee: a pale dot; the cup: a flag.
	draw_circle(to_map(_tee), 3.0, Color(1, 1, 1, 0.75))
	var cup := to_map(_cup)
	draw_circle(cup, 3.0, UiStyle.INK)
	draw_line(cup, cup + Vector2(0, -13), UiStyle.INK, 1.5)
	draw_colored_polygon(PackedVector2Array([cup + Vector2(0, -13), cup + Vector2(8, -10), cup + Vector2(0, -7)]),
		UiStyle.LACQUER_HOT)


## The balls and fighters, on the marks layer (each frame).
func _draw_marks() -> void:
	if _quads.is_empty():
		return
	var layer := _marks_layer
	var ink := Color(0.09, 0.06, 0.05)
	# The own fighter's line to its ball.
	var own_ball := Vector2.INF
	var own_fighter := Vector2.INF
	for m: Array in _marks:
		if bool(m[3]):
			if int(m[0]) == Mark.BALL:
				own_ball = to_map(m[1])
			else:
				own_fighter = to_map(m[1])
	if own_ball.is_finite() and own_fighter.is_finite():
		layer.draw_dashed_line(own_fighter, own_ball, Color(1, 1, 1, 0.55), 1.2, 3.0)
	for m: Array in _marks:
		var at := to_map(m[1])
		var c: Color = m[2]
		if int(m[0]) == Mark.BALL:
			layer.draw_circle(at, 3.6 if bool(m[3]) else 3.0, c)
			layer.draw_circle(at, 2.0, Color.WHITE)
		else:
			var r := 5.5 if bool(m[3]) else 4.5
			layer.draw_circle(at, r + 1.5, Color.WHITE if bool(m[3]) else ink)
			layer.draw_circle(at, r, c)
			if bool(m[4]):
				_lantern(layer, at + Vector2(0, -r - 8.0))


## The Front-runner's red paper lantern over its dot.
static func _lantern(layer: CanvasItem, at: Vector2) -> void:
	var body := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		body.append(at + Vector2(cos(a) * 4.5, sin(a) * 6.0))
	layer.draw_colored_polygon(body, LANTERN)
	layer.draw_polyline(body + PackedVector2Array([body[0]]), Color(0.09, 0.06, 0.05), 1.2, true)
	layer.draw_line(at + Vector2(-2.5, -6.5), at + Vector2(2.5, -6.5), LANTERN_GOLD, 2.0)
	layer.draw_line(at + Vector2(-2.5, 6.5), at + Vector2(2.5, 6.5), LANTERN_GOLD, 2.0)


func _to_map_all(q: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in q:
		out.append(to_map(p))
	return out


## A quad grown outward from its middle by m metres (the fairway's dark edge).
static func _grow(q: PackedVector2Array, m: float) -> PackedVector2Array:
	var mid := Vector2.ZERO
	for p: Vector2 in q:
		mid += p
	mid /= float(q.size())
	var out := PackedVector2Array()
	for p: Vector2 in q:
		out.append(p + (p - mid).normalized() * m)
	return out
