class_name InkBackdrop
extends Control
## The menu and Room backdrop: an ink-wash valley at dawn. A warm sky, a pale
## sun, layered misty peaks, bamboo stalks framing both sides and a few leaves
## drifting down. Drawn with 2D primitives only (client only, look only).

const LEAVES := 18

var _clock: float = 0.0
var _peaks: Array[PackedVector2Array] = []  ## unit-space ridgelines, far to near
var _leaves: Array[Vector3] = []            ## x, y (0..1) and spin phase
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 7
	# Karst peaks: tall, rounded and steep, each layer lower and nearer.
	for layer in 4:
		var pts := PackedVector2Array()
		var base := 0.55 + 0.1 * layer
		var x := -0.05
		pts.append(Vector2(-0.05, 1.0))
		while x < 1.1:
			var w := _rng.randf_range(0.06, 0.14)
			var h := _rng.randf_range(0.12, 0.3) * (1.0 - 0.15 * layer)
			for k in 7:
				var s := float(k) / 6.0
				pts.append(Vector2(x + w * s, base - h * sin(PI * s) * (0.8 + 0.2 * sin(PI * s))))
			x += w * _rng.randf_range(0.7, 1.0)
		pts.append(Vector2(1.1, 1.0))
		_peaks.append(pts)
	for i in LEAVES:
		_leaves.append(Vector3(_rng.randf(), _rng.randf(), _rng.randf() * TAU))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	for i in _leaves.size():
		var l := _leaves[i]
		l.y += delta * 0.04
		l.x += delta * 0.015 * sin(_clock * 0.8 + l.z)
		if l.y > 1.05:
			l = Vector3(_rng.randf(), -0.05, _rng.randf() * TAU)
		_leaves[i] = l
	queue_redraw()


func _draw() -> void:
	var sz := size
	# Sky: jade-teal overhead warming to peach at the horizon.
	var bands := 120
	for i in bands:
		var t := float(i) / float(bands - 1)
		var c := Color("2f5d57").lerp(Color("f2c28a"), pow(t, 1.4))
		draw_rect(Rect2(0, sz.y * 0.7 * float(i) / bands, sz.x, sz.y * 0.7 / bands + 1.0), c)
	draw_rect(Rect2(0, sz.y * 0.7, sz.x, sz.y * 0.3), Color("f2c28a"))
	# A pale sun behind the peaks.
	draw_circle(Vector2(sz.x * 0.68, sz.y * 0.42), sz.y * 0.09, Color(1.0, 0.93, 0.78, 0.85))
	draw_circle(Vector2(sz.x * 0.68, sz.y * 0.42), sz.y * 0.13, Color(1.0, 0.9, 0.7, 0.18))
	# Peaks fade from misty blue-green (far) to deep ink-green (near).
	var shades: Array[Color] = [Color("9fb7a8", 0.75), Color("6f9484", 0.85), Color("3f6b5b", 0.92), Color("1f3b33", 1.0)]
	for layer in _peaks.size():
		var poly := PackedVector2Array()
		var drift := sin(_clock * 0.05 + layer) * 0.004 * (layer + 1)
		for p in _peaks[layer]:
			poly.append(Vector2((p.x + drift) * sz.x, p.y * sz.y))
		draw_colored_polygon(poly, shades[layer])
		# Soft mist settling in front of the far layers.
		if layer < 2:
			var top := (0.6 + 0.1 * layer) * sz.y
			for m in 10:
				var h := sz.y * 0.012
				draw_rect(Rect2(0, top + h * m, sz.x, h + 1.0), Color(1, 0.97, 0.9, 0.05 * sin(PI * m / 9.0)))
	# Bamboo framing both edges.
	for side in 2:
		for k in 4:
			var x := sz.x * (0.02 + 0.035 * k) if side == 0 else sz.x * (0.98 - 0.035 * k)
			var sway := sin(_clock * 0.6 + k * 1.3 + side) * 4.0
			_bamboo(Vector2(x + sway, sz.y * 1.02), sz.y * (0.85 + 0.12 * ((k + side) % 3)), 9.0 + 3.0 * (k % 2),
				Color("17392c").lerp(Color("2c5a43"), float(k) / 4.0), side == 0)
	# Leaves drifting down.
	for l in _leaves:
		var at := Vector2(l.x * sz.x, l.y * sz.y)
		var ang := l.z + _clock * 1.5
		var dir := Vector2(cos(ang), sin(ang)) * 9.0
		var side := Vector2(-dir.y, dir.x) * 0.3
		draw_colored_polygon(PackedVector2Array([at - dir, at + side, at + dir, at - side]), Color("3d7a4f", 0.85))


## One stalk: segments with darker nodes, and a couple of leaf sprays.
func _bamboo(foot: Vector2, height: float, width: float, color: Color, lean_right: bool) -> void:
	var segs := 7
	var lean := 0.04 if lean_right else -0.04
	for s in segs:
		var y0 := foot.y - height * float(s) / segs
		var y1 := foot.y - height * float(s + 1) / segs
		var x0 := foot.x + lean * (foot.y - y0)
		var x1 := foot.x + lean * (foot.y - y1)
		draw_colored_polygon(PackedVector2Array([Vector2(x0 - width * 0.5, y0), Vector2(x0 + width * 0.5, y0),
			Vector2(x1 + width * 0.45, y1 + 3), Vector2(x1 - width * 0.45, y1 + 3)]), color)
		draw_line(Vector2(x1 - width * 0.6, y1 + 2), Vector2(x1 + width * 0.6, y1 + 2), color.darkened(0.4), 3.0)
		if s >= 3 and s % 2 == 1:
			var dirx := 1.0 if lean_right else -1.0
			for leaf in 3:
				var tip := Vector2(x1 + dirx * (40.0 + 14.0 * leaf), y1 + 18.0 + 12.0 * leaf)
				var mid := Vector2(x1, y1 + 4)
				var n := (tip - mid).normalized().orthogonal() * 5.0
				draw_colored_polygon(PackedVector2Array([mid, (mid + tip) * 0.5 + n, tip, (mid + tip) * 0.5 - n]), color.lightened(0.1))
