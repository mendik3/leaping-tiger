class_name FloorArt
extends Node2D
## The painted art on an arena's floor (client only, look only): a brush
## character, a ring of trigrams, cloud scrolls, blossoms and the floor's own
## wear. An ArenaView paints it once into a texture (see ArenaView.paint_floor
## and _bake_floor_art); the texture is laid over the platform in world space,
## so the crumbling sudden-death edge eats into the art instead of shrinking it.
##
## Every helper takes metres in arena space: (x, z) with the arena centre at
## (0, 0) and +z toward the camera, so a glyph drawn upright reads upright.
##
## Strokes are drawn opaque in colours already mixed toward the floor (see
## ink()), so overlapping brush marks never darken where they cross; worn()
## then lays the floor's mottling over everything, art included, like old paint.

## Texture size in pixels and the span of floor it covers, in metres.
const SIZE := 2048
const SPAN := 18.0

## Brush (kaishu) faces for the painted characters; see UiStyle.BRUSH_FONTS.
var font: Font = UiStyle.brush_font()
## The floor colour under the art; fully transparent paints only the art.
var base := Color(0, 0, 0, 0)
var view: ArenaView = null
## Paints instead of view.paint_floor when set: painter(art) (a second layer,
## such as a glow map; see ArenaView._bake_floor_art).
var painter := Callable()
var rng := RandomNumberGenerator.new()
## Textures drawn this pass, held until the canvas has rendered them.
var _keep: Array[Texture2D] = []


func _draw() -> void:
	if base.a > 0.0:
		draw_rect(Rect2(0, 0, SIZE, SIZE), base)
	if painter.is_valid():
		painter.call(self)
	elif view != null:
		view.paint_floor(self)


## Arena metres to texture pixels.
func px(p: Vector2) -> Vector2:
	return (p / SPAN + Vector2(0.5, 0.5)) * float(SIZE)


## A length in metres, in texture pixels.
func m(metres: float) -> float:
	return metres * float(SIZE) / SPAN


## c mixed toward the floor colour, as faint paint of strength a would look.
func ink(c: Color, a: float) -> Color:
	if base.a <= 0.0:
		return c
	return Color(base.lerp(c, a), 1.0)


## A brush character, height metres tall, centred on centre, turned clockwise
## by turn radians. Nothing is drawn if the system has no font for it.
func glyph(ch: String, centre: Vector2, height: float, color: Color, turn := 0.0) -> void:
	if not font.has_char(ch.unicode_at(0)):
		return
	var fs := maxi(8, int(m(height)))
	var size := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_set_transform(px(centre), turn, Vector2.ONE)
	draw_string(font, Vector2(-size.x * 0.5, fs * 0.36), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A brush stroke through pts (metres), its width easing from w0 to w1.
func stroke(pts: PackedVector2Array, w0: float, w1: float, color: Color) -> void:
	var n := pts.size()
	for i in n:
		var w := m(lerpf(w0, w1, float(i) / maxf(1.0, float(n - 1))))
		draw_circle(px(pts[i]), w * 0.5, color)
		if i > 0:
			draw_line(px(pts[i - 1]), px(pts[i]), color, w)


## An open brush circle (enso): thick where the brush lands at start, thinning
## and breaking up as it runs dry over sweep radians.
func enso(centre: Vector2, r: float, w: float, color: Color, start := -2.2, sweep := 5.6) -> void:
	var pts := PackedVector2Array()
	var steps := 140
	for i in steps + 1:
		var k := float(i) / steps
		var a := start + sweep * k
		var rr := r * (1.0 + 0.025 * sin(k * 9.0) - 0.03 * k)
		pts.append(centre + Vector2(cos(a), sin(a)) * rr)
	var n := pts.size()
	for i in range(1, n):
		var k := float(i) / (n - 1)
		var wk := w * lerpf(1.15, 0.35, k * k) * (1.0 + 0.12 * sin(k * 31.0))
		# Dry brush: the tail skips in places.
		if k > 0.75 and fmod(k * 57.0, 1.0) < (k - 0.75) * 2.2:
			continue
		draw_circle(px(pts[i]), m(wk) * 0.5, color)
		draw_line(px(pts[i - 1]), px(pts[i]), color, m(wk))


## A thin painted circle.
func ring(centre: Vector2, r: float, w: float, color: Color) -> void:
	draw_arc(px(centre), m(r), 0.0, TAU, 256, color, m(w), true)


## The eight trigrams (bagua) round a circle of radius r, in the Earlier
## Heaven order, Qian (heaven) at the far side. Each trigram's first line is
## the one nearest the centre.
func trigram_ring(centre: Vector2, r: float, bar_len: float, bar_w: float, color: Color) -> void:
	# Lines inner to outer, 1 = solid (yang), 0 = broken (yin); clockwise from the far side.
	const ORDER := [[1, 1, 1], [0, 1, 1], [1, 0, 1], [0, 0, 1], [0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0]]
	for t in 8:
		var a := -PI / 2.0 + TAU * float(t) / 8.0
		var out := Vector2(cos(a), sin(a))
		var side := Vector2(-out.y, out.x)
		for line in 3:
			var c := centre + out * (r + (float(line) - 1.0) * bar_w * 2.0)
			var half := side * bar_len * 0.5
			if int(ORDER[t][line]) == 1:
				draw_line(px(c - half), px(c + half), color, m(bar_w))
			else:
				var gap := side * bar_len * 0.09
				draw_line(px(c - half), px(c - gap), color, m(bar_w))
				draw_line(px(c + gap), px(c + half), color, m(bar_w))


## A cloud scroll (xiangyun): a curl that winds in, with a smaller curl
## budding off its tail; size is its width in metres, mirror flips it.
func cloud(centre: Vector2, size: float, w: float, color: Color, turn := 0.0, mirror := false) -> void:
	var flip := -1.0 if mirror else 1.0
	var big := _spiral(size * 0.32, 1.7)
	var small := _spiral(size * 0.2, 1.4)
	var pts := PackedVector2Array()
	# The tail sweeps in from the side, then the big curl winds inward.
	for i in 12:
		var k := float(i) / 11.0
		pts.append(Vector2(lerpf(-size * 0.75, -size * 0.32, k), size * 0.32 * (1.0 - k) * 0.3 + size * 0.0))
	for p in big:
		pts.append(p)
	var tail := PackedVector2Array()
	for p in small:
		tail.append(Vector2(-p.x, p.y) + Vector2(-size * 0.55, -size * 0.05))
	var rot := Transform2D(turn, Vector2.ZERO)
	for curve: PackedVector2Array in [pts, tail]:
		var out := PackedVector2Array()
		for p in curve:
			out.append(centre + rot * Vector2(p.x * flip, p.y))
		stroke(out, w, w * 0.4, color)


## A spiral of outer radius r winding turns times inward, starting at its
## left edge and turning over the top.
func _spiral(r: float, turns: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := int(48 * turns)
	for i in steps + 1:
		var k := float(i) / steps
		var a := PI + TAU * turns * k
		var rr := r * (1.0 - 0.8 * k)
		pts.append(Vector2(cos(a), sin(a)) * rr + Vector2(r, 0))
	return pts


## A five-petalled blossom (plum, peach) r metres across the petals.
func blossom(centre: Vector2, r: float, petal: Color, heart: Color, turn := 0.0) -> void:
	for i in 5:
		var a := turn + TAU * float(i) / 5.0
		draw_circle(px(centre + Vector2(cos(a), sin(a)) * r * 0.5), m(r * 0.48), petal)
	draw_circle(px(centre), m(r * 0.22), heart)


## An almond-shaped petal from root to tip, w metres wide at its middle.
func petal(root: Vector2, tip: Vector2, w: float, color: Color) -> void:
	var d := tip - root
	var side := Vector2(-d.y, d.x).normalized()
	var pts := PackedVector2Array()
	for i in 17:
		var k := float(i) / 16.0
		pts.append(px(root + d * k + side * sin(k * PI) * w * 0.5 * (1.0 - 0.25 * k)))
	for i in range(15, 0, -1):
		var k := float(i) / 16.0
		pts.append(px(root + d * k - side * sin(k * PI) * w * 0.5 * (1.0 - 0.25 * k)))
	draw_colored_polygon(pts, color)


## A square seal stamp with a character, half metres from centre to side.
func seal(centre: Vector2, half: float, ch: String, red: Color, paper: Color, turn := 0.0) -> void:
	draw_set_transform(px(centre), turn, Vector2.ONE)
	var h := m(half)
	draw_rect(Rect2(-h, -h, h * 2.0, h * 2.0), red)
	draw_rect(Rect2(-h, -h, h * 2.0, h * 2.0).grow(-h * 0.12), paper, false, maxf(1.0, h * 0.08))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	glyph(ch, centre, half * 1.35, paper, turn)


## Soft blotches of c over the whole floor, up to strength a: the floor's
## wear and colour drift. feature is the blotch size in metres; stretch > 1
## draws them out along x (grain, drifts).
func worn(c: Color, a: float, feature: float, seed: int, stretch := 1.0) -> void:
	const N := 256
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	noise.frequency = SPAN / (feature * N)
	var data := PackedByteArray()
	data.resize(N * N * 2)
	for y in N:
		for x in N:
			var v := noise.get_noise_2d(float(x) / stretch, float(y))
			var i := (y * N + x) * 2
			data[i] = 255
			data[i + 1] = int(smoothstep(-0.45, 0.55, v) * 255.0)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_LA8, data)
	var tex := ImageTexture.create_from_image(img)
	_keep.append(tex)
	draw_texture_rect(tex, Rect2(0, 0, SIZE, SIZE), false, Color(c, a))


# --- ground detail ------------------------------------------------------------
# Helpers for the small things that make a floor read as a material: grain,
# knots, cracks, stones, leaves, puddles. All in metres, like the rest.

## A wavy line from a to b (wood grain, rake lines, ropy lava): it sways
## sideways by amp metres, waves times along its length, starting at phase.
func wavy(a: Vector2, b: Vector2, amp: float, waves: float, w: float, color: Color, phase := 0.0, steps := 24) -> void:
	var d := b - a
	var side := Vector2(-d.y, d.x).normalized()
	var pts := PackedVector2Array()
	for i in steps + 1:
		var k := float(i) / steps
		pts.append(px(a + d * k + side * amp * sin(phase + k * waves * TAU)))
	draw_polyline(pts, color, maxf(1.0, m(w)), true)


## A knot in wood: nested rings, squashed along the grain (x is across it).
func knot(centre: Vector2, rx: float, rz: float, w: float, color: Color, rings := 3) -> void:
	for k in rings:
		var f := 1.0 - float(k) / float(rings)
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * float(i) / 24.0
			pts.append(px(centre + Vector2(cos(a) * rx * f, sin(a) * rz * f)))
		draw_polyline(pts, color, maxf(1.0, m(w)), true)
	draw_circle(px(centre), m(rx * 0.25), color)


## An irregular rounded blob (a puddle, a moss clump, a stain, a stone):
## radius r, its outline wobbling by up to wobble of r.
func blob(centre: Vector2, r: float, color: Color, wobble := 0.25, squash := 1.0, turn := 0.0) -> void:
	var pts := PackedVector2Array()
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var rot := Transform2D(turn, Vector2.ZERO)
	for i in 28:
		var a := TAU * float(i) / 28.0
		var rr := r * (1.0 + wobble * (0.6 * sin(a * 2.0 + p1) + 0.4 * sin(a * 3.0 + p2)))
		pts.append(px(centre + rot * Vector2(cos(a) * rr, sin(a) * rr * squash)))
	draw_colored_polygon(pts, color)


## A soft round spot fading out from its middle (wear, a stain, a glow).
func soft_spot(centre: Vector2, r: float, color: Color, layers := 8) -> void:
	for k in layers:
		var f := 1.0 - float(k) / float(layers)
		draw_circle(px(centre), m(r * f), Color(color, color.a / float(layers) * 1.6))


## A pebble or a stepping stone: a blob with a shadow under it, a darker
## rim and a lighter top, lit from the top left.
func stone(centre: Vector2, r: float, color: Color, squash := 0.8, turn := 0.0) -> void:
	var s := rng.randi()
	rng.seed = s
	blob(centre + Vector2(r * 0.12, r * 0.16), r * 1.04, Color(0, 0, 0, 0.18), 0.18, squash, turn)
	rng.seed = s
	blob(centre, r, color.darkened(0.18), 0.18, squash, turn)
	rng.seed = s
	blob(centre - Vector2(r * 0.08, r * 0.1), r * 0.78, color, 0.18, squash, turn)
	draw_circle(px(centre - Vector2(r * 0.3, r * 0.3)), m(r * 0.18), Color(color.lightened(0.25), 0.6))


## A jagged crack from start heading along angle for length metres, w wide
## at the root and thinning, forking up to depth more times.
func crack(start: Vector2, angle: float, length: float, w: float, color: Color, depth := 2) -> void:
	var p := start
	var a := angle
	var left := length
	var pts := PackedVector2Array([px(p)])
	var widths: Array[float] = []
	while left > 0.0:
		var step := minf(left, rng.randf_range(0.12, 0.3))
		a += rng.randf_range(-0.5, 0.5)
		var q := p + Vector2.from_angle(a) * step
		left -= step
		var ww := w * (0.35 + 0.65 * left / length)
		draw_line(px(p), px(q), color, maxf(1.0, m(ww)), true)
		if depth > 0 and rng.randf() < 0.18:
			crack(q, a + rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0),
				left * rng.randf_range(0.3, 0.6), ww * 0.7, color, depth - 1)
		p = q


## A fallen leaf: an almond with a midrib, length metres long.
func leaf(centre: Vector2, length: float, turn: float, color: Color) -> void:
	var d := Vector2.from_angle(turn) * length * 0.5
	petal(centre - d, centre + d, length * 0.38, color)
	draw_line(px(centre - d * 1.15), px(centre + d * 0.8), color.darkened(0.25), maxf(1.0, m(length * 0.05)), true)


## Speckle: count dots of r metres (give or take half) over the disc of
## radius `within` round centre, in colours picked from colors.
func speckle(centre: Vector2, within: float, count: int, r: float, colors: Array) -> void:
	for i in count:
		var p := centre + Vector2.from_angle(rng.randf() * TAU) * within * sqrt(rng.randf())
		draw_circle(px(p), maxf(0.6, m(r * rng.randf_range(0.5, 1.5))), colors[rng.randi() % colors.size()])
