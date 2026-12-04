class_name InkBackdrop
extends Control
## The menu and Room backdrop: an ink-wash valley at dawn. A warm sky, a pale
## sun, layered misty peaks standing in a still lake that mirrors them, the sun
## and a few bamboo clumps, glinting ripples, mist drifting low over the water,
## bamboo stalks framing both sides and a few leaves drifting down. A pagoda
## stands on a far peak, paper sky lanterns rise slowly through the dawn, and
## now and then a few cranes fly across. Drawn with 2D primitives only (client
## only, look only).

const LEAVES := 18
## The lake's shoreline, as a share of the height from the top.
const WATER_Y := 0.84
const RIPPLES := 56
const MIST_PUFFS := 20
## Small bamboo clumps standing in the water: x (0..1), stalks, height share.
const SHORE_BAMBOO: Array[Vector3] = [Vector3(0.2, 3, 0.2), Vector3(0.355, 2, 0.15), Vector3(0.84, 3, 0.18)]
const SKY_LANTERNS := 7
const CRANES := 5
## Seconds between crane flocks, and how long one takes to cross.
const CRANE_GAP := Vector2(9.0, 18.0)
const CRANE_CROSS := 26.0
const SKY_HORIZON := Color("f2c28a")
const MIST := Color(1, 0.97, 0.9)

## Where the pale sun sits, as a share of the screen (the title tucks it
## behind the logo's red sun).
var sun_at := Vector2(0.68, 0.42):
	set(v):
		sun_at = v
		if _sky != null:
			_sky.queue_redraw()
var _clock: float = 0.0
var _peaks: Array[PackedVector2Array] = []  ## unit-space ridgelines, far to near
var _leaves: Array[Vector3] = []            ## x, y (0..1) and spin phase
var _ripples: Array[Vector3] = []           ## x, depth below the shore (0..1), phase
var _puffs: Array[Vector4] = []             ## x, y (0..1), width share, drift speed
var _lanterns: Array[Vector4] = []          ## x, y (0..1), rise speed, sway phase
var _pagoda := Vector2.ZERO                 ## its foot on the farthest layer of peaks (unit space)
var _cranes := -1.0                         ## how far the flock has crossed (0..1), < 0 when none
var _crane_wait := 2.0
var _crane_y := 0.2
var _crane_dir := 1.0
var _rng := RandomNumberGenerator.new()
var _soft := GradientTexture2D.new()        ## a soft round dot for the mist puffs
## The valley is drawn in layers, back to front, so the parts that never move
## (the sky and sun, the shore bamboo) are drawn once rather than every frame:
## _sky (still), _far (moving), _shore (still), _near (moving), the framing
## bamboo (each stalk drawn once and swayed by moving it) and _leaves_layer.
var _sky: Control
var _far: Control
var _shore: Control
var _near: Control
var _stalks: Array[Node2D] = []
var _leaves_layer: Control
var _ci: CanvasItem  ## the layer being drawn


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky = _layer(_draw_sky)
	_far = _layer(_draw_far)
	_shore = _layer(_draw_shore)
	_near = _layer(_draw_near)
	for side in 2:
		for k in 4:
			var stalk := Node2D.new()
			stalk.draw.connect(func() -> void:
				_ci = stalk
				_draw_stalk(size, side, k))
			add_child(stalk)
			_stalks.append(stalk)
	resized.connect(func() -> void:
		for stalk in _stalks:
			stalk.queue_redraw())
	_leaves_layer = _layer(_draw_leaves)
	_rng.seed = 7
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	_soft.gradient = g
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(0.5, 0.0)
	_soft.width = 64
	_soft.height = 64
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
	# The pagoda crowns the highest far peak between the logo and the menu.
	# Each peak is 7 points after the first; its summit is the middle one.
	_pagoda = Vector2(0.57, 1.0)
	var ridge := _peaks[0]
	for j in range(4, ridge.size() - 1, 7):
		if ridge[j].x > 0.45 and ridge[j].x < 0.58 and ridge[j].y < _pagoda.y:
			_pagoda = ridge[j]
	for i in SKY_LANTERNS:
		_lanterns.append(Vector4(_rng.randf_range(0.05, 0.95), _rng.randf_range(0.1, 0.8),
			_rng.randf_range(0.006, 0.012), _rng.randf() * TAU))
	for i in LEAVES:
		_leaves.append(Vector3(_rng.randf(), _rng.randf(), _rng.randf() * TAU))
	for i in RIPPLES:
		_ripples.append(Vector3(_rng.randf(), pow(_rng.randf(), 0.8), _rng.randf() * TAU))
	# Mist: most of it low over the water, some at the feet of the far peaks.
	for i in MIST_PUFFS:
		var y := _rng.randf_range(WATER_Y - 0.06, WATER_Y + 0.1) if i % 3 != 0 else _rng.randf_range(0.6, 0.72)
		_puffs.append(Vector4(_rng.randf(), y, _rng.randf_range(0.18, 0.4), _rng.randf_range(0.004, 0.012)))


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
	for i in _lanterns.size():
		var k := _lanterns[i]
		k.y -= delta * k.z
		if k.y < 0.05:
			k = Vector4(_rng.randf_range(0.05, 0.95), 0.8, _rng.randf_range(0.006, 0.012), _rng.randf() * TAU)
		_lanterns[i] = k
	if _cranes < 0.0:
		_crane_wait -= delta
		if _crane_wait <= 0.0:
			_cranes = 0.0
			_crane_y = _rng.randf_range(0.12, 0.32)
			_crane_dir = 1.0 if _rng.randf() < 0.5 else -1.0
	else:
		_cranes += delta / CRANE_CROSS
		if _cranes > 1.0:
			_cranes = -1.0
			_crane_wait = _rng.randf_range(CRANE_GAP.x, CRANE_GAP.y)
	_far.queue_redraw()
	_near.queue_redraw()
	_leaves_layer.queue_redraw()
	for i in _stalks.size():
		_stalks[i].position.x = _sway(int(i / 4.0), i % 4)


func _layer(draw_fn: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(func() -> void:
		_ci = c
		draw_fn.call(size))
	add_child(c)
	return c


## Sky: jade-teal overhead warming to peach at the horizon, and a pale sun.
func _draw_sky(sz: Vector2) -> void:
	var bands := 120
	for i in bands:
		var t := float(i) / float(bands - 1)
		var c := Color("2f5d57").lerp(SKY_HORIZON, pow(t, 1.4))
		_ci.draw_rect(Rect2(0, sz.y * 0.7 * float(i) / bands, sz.x, sz.y * 0.7 / bands + 1.0), c)
	_ci.draw_rect(Rect2(0, sz.y * 0.7, sz.x, sz.y * 0.3), SKY_HORIZON)
	# A pale sun behind the peaks.
	_ci.draw_circle(_sun(sz), sz.y * 0.09, Color(1.0, 0.93, 0.78, 0.85))
	_ci.draw_circle(_sun(sz), sz.y * 0.13, Color(1.0, 0.9, 0.7, 0.18))


## Lanterns, cranes, the peaks and the lake with what it mirrors.
func _draw_far(sz: Vector2) -> void:
	_sky_lanterns(sz)
	_crane_flock(sz)
	# Peaks fade from misty blue-green (far) to deep ink-green (near).
	for layer in _peaks.size():
		_ci.draw_colored_polygon(_peak_poly(layer, sz, false), _shade(layer))
		if layer == 0:
			_draw_pagoda(sz)
		# Soft mist settling in front of the far layers.
		if layer < 2:
			var top := (0.6 + 0.1 * layer) * sz.y
			for m in 10:
				var h := sz.y * 0.012
				_ci.draw_rect(Rect2(0, top + h * m, sz.x, h + 1.0), Color(MIST, 0.05 * sin(PI * m / 9.0)))
	_lake(sz)


## Ripples and mist.
func _draw_near(sz: Vector2) -> void:
	_ripples_on(sz)
	_mist(sz)


## One of the bamboo stalks framing both edges, unswayed (its node sways it).
func _draw_stalk(sz: Vector2, side: int, k: int) -> void:
	var x := sz.x * (0.02 + 0.035 * k) if side == 0 else sz.x * (0.98 - 0.035 * k)
	_bamboo(Vector2(x, sz.y * 1.02), sz.y * (0.85 + 0.12 * ((k + side) % 3)), 9.0 + 3.0 * (k % 2),
		Color("17392c").lerp(Color("2c5a43"), float(k) / 4.0), side == 0)


func _sway(side: int, k: int) -> float:
	return sin(_clock * 0.6 + k * 1.3 + side) * 4.0


## Leaves drifting down.
func _draw_leaves(sz: Vector2) -> void:
	for l in _leaves:
		var at := Vector2(l.x * sz.x, l.y * sz.y)
		var ang := l.z + _clock * 1.5
		var dir := Vector2(cos(ang), sin(ang)) * 9.0
		var side := Vector2(-dir.y, dir.x) * 0.3
		_ci.draw_colored_polygon(PackedVector2Array([at - dir, at + side, at + dir, at - side]), Color("3d7a4f", 0.85))


## A pagoda in silhouette on its far peak, in the peak's own misty ink, with
## a warm window glow at each storey.
func _draw_pagoda(sz: Vector2) -> void:
	var drift := sin(_clock * 0.05) * 0.004
	var foot := Vector2((_pagoda.x + drift) * sz.x, _pagoda.y * sz.y + sz.y * 0.01)
	var u := sz.y * 0.009
	var ink := _shade(0).darkened(0.3)
	ink.a = 1.0
	var y := foot.y
	for t in 5:
		var w := u * (2.2 - 0.3 * t)
		_ci.draw_rect(Rect2(foot.x - w * 0.6, y - u * 1.2, w * 1.2, u * 1.2), ink)
		_ci.draw_circle(Vector2(foot.x, y - u * 0.6), u * 0.22, Color(1.0, 0.7, 0.4, 0.55))
		y -= u * 1.2
		# A roof whose eaves sweep up at the tips.
		_ci.draw_colored_polygon(PackedVector2Array([Vector2(foot.x - w * 1.25, y - u * 0.35), Vector2(foot.x - w * 0.7, y),
			Vector2(foot.x + w * 0.7, y), Vector2(foot.x + w * 1.25, y - u * 0.35), Vector2(foot.x + w * 0.5, y - u * 0.45),
			Vector2(foot.x - w * 0.5, y - u * 0.45)]), ink)
		y -= u * 0.45
	_ci.draw_line(Vector2(foot.x, y), Vector2(foot.x, y - u * 1.4), ink, 2.0)


## Sky lanterns rising slowly through the dawn, each a small warm paper
## lantern in a soft glow, fading in at the bottom and out near the top.
func _sky_lanterns(sz: Vector2) -> void:
	for k in _lanterns:
		var a := smoothstep(0.8, 0.65, k.y) * smoothstep(0.05, 0.25, k.y)
		var at := Vector2((k.x + sin(_clock * 0.3 + k.w) * 0.006) * sz.x, k.y * sz.y)
		var s := sz.y * 0.009 * (0.7 + k.z * 40.0)
		_ci.draw_texture_rect(_soft, Rect2(at - Vector2(s, s) * 2.5, Vector2(s, s) * 5.0), false, Color(1.0, 0.7, 0.35, 0.3 * a))
		_ci.draw_rect(Rect2(at - Vector2(s * 0.55, s * 0.75), Vector2(s * 1.1, s * 1.5)), Color(1.0, 0.62, 0.3, 0.85 * a))
		_ci.draw_rect(Rect2(at - Vector2(s * 0.55, s * 0.75), Vector2(s * 1.1, s * 0.3)), Color(0.75, 0.3, 0.15, 0.85 * a))


## A few cranes crossing the sky in a loose V on slow wingbeats.
func _crane_flock(sz: Vector2) -> void:
	if _cranes < 0.0:
		return
	var x0 := lerpf(-0.1, 1.1, _cranes)
	if _crane_dir < 0.0:
		x0 = 1.0 - x0
	var span := sz.y * 0.022
	for i in CRANES:
		var k := floorf((i + 1) / 2.0)
		var lr := 1.0 if i % 2 == 1 else -1.0
		var at := Vector2((x0 - _crane_dir * k * 0.025) * sz.x, (_crane_y + lr * k * 0.02) * sz.y)
		at.y += sin(_clock * 0.8 + i) * sz.y * 0.004
		var flap := sin(_clock * 2.4 + i * 0.9)
		var tip := Vector2(span, -span * 0.6 * flap)
		var ink := Color("2a3a36", 0.75)
		var body := Vector2(_crane_dir * span * 0.55, 0)
		_ci.draw_line(at - body, at + body, ink, 2.0)
		_ci.draw_polyline(PackedVector2Array([at + Vector2(-tip.x, tip.y), at + Vector2(-span * 0.4, -span * 0.15 * flap), at]), ink, 2.0)
		_ci.draw_polyline(PackedVector2Array([at + tip, at + Vector2(span * 0.4, -span * 0.15 * flap), at]), ink, 2.0)


func _sun(sz: Vector2) -> Vector2:
	return sz * sun_at


func _shade(layer: int) -> Color:
	var shades: Array[Color] = [Color("9fb7a8", 0.75), Color("6f9484", 0.85), Color("3f6b5b", 0.92), Color("1f3b33", 1.0)]
	return shades[layer]


## A layer of peaks in pixels; mirrored, it is turned upside down about the
## shoreline, squashed, and ripples sideways, ending at the shore.
func _peak_poly(layer: int, sz: Vector2, mirrored: bool) -> PackedVector2Array:
	var poly := PackedVector2Array()
	var drift := sin(_clock * 0.05 + layer) * 0.004 * (layer + 1)
	var shore := WATER_Y * sz.y
	for p in _peaks[layer]:
		var at := Vector2((p.x + drift) * sz.x, p.y * sz.y)
		if mirrored:
			var below := maxf(shore - at.y, 0.0) * 0.6
			at.y = shore + below
			at.x += sin(below * 0.08 + _clock * 1.2) * minf(below * 0.04, 3.0)
		poly.append(at)
	return poly


## The lake: pale where it mirrors the dawn sky at the shore, deepening to
## jade, with the peaks and the sun mirrored in it (the shore bamboo and the
## ripples are drawn in their own layers, _draw_shore and _ripples_on).
func _lake(sz: Vector2) -> void:
	var shore := WATER_Y * sz.y
	var depth := sz.y - shore
	_band(shore, shore + depth * 0.35, Color("d6cfae"), Color("8fa58f"), sz.x)
	_band(shore + depth * 0.35, sz.y, Color("8fa58f"), Color("4f7468"), sz.x)
	# Reflections of the two nearer layers of peaks.
	for layer: int in [2, 3]:
		var c := _shade(layer)
		_ci.draw_colored_polygon(_peak_poly(layer, sz, true), Color(c, 0.3 + 0.12 * (layer - 2)))
	# The sun's reflection: a column of broken bright dashes that shimmer.
	var sun := _sun(sz)
	for k in 14:
		var t := float(k) / 13.0
		var y := shore + depth * (0.04 + 0.7 * t)
		var w := sz.y * (0.05 - 0.025 * t) * (0.6 + 0.4 * sin(_clock * 2.1 + k * 1.7))
		var x := sun.x + sin(_clock * 0.9 + k) * 4.0
		_ci.draw_line(Vector2(x - w, y), Vector2(x + w, y), Color(1.0, 0.95, 0.8, 0.45 * (1.0 - t)), 2.0 + 2.0 * t)


## The bamboo standing in the shallows, their reflections and the bright line
## where the water meets the land: still, so drawn once.
func _draw_shore(sz: Vector2) -> void:
	var shore := WATER_Y * sz.y
	for b in SHORE_BAMBOO:
		var foot := Vector2(b.x * sz.x, shore + 2.0)
		for s in int(b.y):
			var at := foot + Vector2((s - b.y * 0.5) * 9.0, 0)
			var h := sz.y * b.z * (1.0 - 0.18 * s)
			var lean := s % 2 == 0
			var ink := Color("3f6b5b")
			_bamboo(at, h, 4.0, ink, lean, 0.45)
			# Mirrored about the shore and squashed, as the peaks are.
			_ci.draw_set_transform(Vector2(0, at.y * 1.6), 0.0, Vector2(1, -0.6))
			_bamboo(at, h, 4.0, Color(ink, 0.3), lean, 0.45)
			_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# A bright line where the water meets the land.
	_ci.draw_line(Vector2(0, shore), Vector2(sz.x, shore), Color(MIST, 0.35), 2.0)


## Ripples: short pale dashes, longer and further apart nearer the viewer,
## sliding slowly and glinting in turn.
func _ripples_on(sz: Vector2) -> void:
	var shore := WATER_Y * sz.y
	var depth := sz.y - shore
	for r in _ripples:
		var y := shore + depth * (0.06 + 0.9 * r.y)
		var x := fposmod(r.x + _clock * 0.003 * (0.5 + r.y), 1.0) * sz.x
		var w := lerpf(6.0, 34.0, r.y)
		var a := 0.3 * (0.5 + 0.5 * sin(_clock * 1.3 + r.z))
		_ci.draw_line(Vector2(x - w, y), Vector2(x + w, y), Color(MIST, a), 1.5 + r.y * 1.5)


## Mist: a soft band hugging the shore, and wide puffs drifting slowly past.
func _mist(sz: Vector2) -> void:
	var shore := WATER_Y * sz.y
	var h := sz.y * 0.06
	_band(shore - h, shore, Color(MIST, 0.0), Color(MIST, 0.22), sz.x)
	_band(shore, shore + h * 0.8, Color(MIST, 0.22), Color(MIST, 0.0), sz.x)
	for p in _puffs:
		var x := (fposmod(p.x + _clock * p.w, 1.4) - 0.2) * sz.x
		var dim := Vector2(p.z * sz.x, sz.y * 0.07)
		_ci.draw_texture_rect(_soft, Rect2(Vector2(x, p.y * sz.y) - dim * 0.5, dim), false, Color(MIST, 0.3))


## A full-width band from y0 to y1, shading smoothly from c0 to c1.
func _band(y0: float, y1: float, c0: Color, c1: Color, w: float) -> void:
	_ci.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]),
		PackedColorArray([c0, c0, c1, c1]))


## One stalk: segments with darker nodes, and a couple of leaf sprays; leaf
## scales the sprays for small, distant stalks.
func _bamboo(foot: Vector2, height: float, width: float, color: Color, lean_right: bool, leaf := 1.0) -> void:
	var segs := 7
	var lean := 0.04 if lean_right else -0.04
	for s in segs:
		var y0 := foot.y - height * float(s) / segs
		var y1 := foot.y - height * float(s + 1) / segs
		var x0 := foot.x + lean * (foot.y - y0)
		var x1 := foot.x + lean * (foot.y - y1)
		_ci.draw_colored_polygon(PackedVector2Array([Vector2(x0 - width * 0.5, y0), Vector2(x0 + width * 0.5, y0),
			Vector2(x1 + width * 0.45, y1 + 3), Vector2(x1 - width * 0.45, y1 + 3)]), color)
		_ci.draw_line(Vector2(x1 - width * 0.6, y1 + 2), Vector2(x1 + width * 0.6, y1 + 2), color.darkened(0.4), 3.0 * leaf)
		if s >= 3 and s % 2 == 1:
			var dirx := 1.0 if lean_right else -1.0
			for i in 3:
				var tip := Vector2(x1 + dirx * (40.0 + 14.0 * i) * leaf, y1 + (18.0 + 12.0 * i) * leaf)
				var mid := Vector2(x1, y1 + 4 * leaf)
				var n := (tip - mid).normalized().orthogonal() * 5.0 * leaf
				_ci.draw_colored_polygon(PackedVector2Array([mid, (mid + tip) * 0.5 + n, tip, (mid + tip) * 0.5 - n]), color.lightened(0.1))
