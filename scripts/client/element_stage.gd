class_name ElementStage
extends RefCounted
## Each Fighter's element on the Room's fighter showcase (FighterShowcase),
## drawn in the stage's 2D behind the 3D model (draw(..., front = false)) and a
## little in front of it (front = true) for depth: Master Bao's bamboo and
## wind, Captain Salmon's river, Iron Horn's forge, Lao Heffalump's monsoon,
## Tig-Hu's flames, Xiao Wukong's golden clouds, Lady Lotus's petal spiral,
## Roo-Roo's desert sun, Jade Rabbit's stage lights, Xiao Shu's lightning,
## Lily-Za's pond and Auntie Yaya's wind and paper umbrellas.
##
## Brushy ink-wash shapes in a few colours each, not photoreal. Pure
## presentation (client only), and every frame is a pure function of t (seconds
## since the fighter came on), so the --select-gallery stills can seek it. It
## swells on the fighter's entrance landing and its ShowcasePose flourish (the
## roar, the laugh, the stomp...). A wipe (wipe_dir 1: shown left of the
## front, -1: right of it) sweeps a new element in over the old one.

## Per element: the paper wash over the stage, the sun's colour, strength and
## size (it blends with or gives way to the element), the faint corner
## character, and whether the stage turns dark (light text on it).
const STYLES := {
	"panda": {"wash": Color(0.62, 0.78, 0.55, 0.16), "sun": Color("c4372b"), "sun_a": 0.8, "sun_r": 0.92, "glyph": "竹"},
	"bear": {"wash": Color(0.55, 0.72, 0.82, 0.18), "sun": Color("d4512e"), "sun_a": 0.82, "sun_r": 0.95, "glyph": "水"},
	"rhino": {"wash": Color(0.2, 0.18, 0.18, 0.58), "sun": Color("ff8a2a"), "sun_a": 0.9, "sun_r": 0.86, "glyph": "鐵",
		"dark": true},
	"elephant": {"wash": Color(0.42, 0.48, 0.58, 0.3), "sun": Color("9aa3b5"), "sun_a": 0.4, "sun_r": 0.95, "glyph": "雨"},
	"tiger": {"wash": Color(0.95, 0.5, 0.22, 0.2), "sun": Color("c92a17"), "sun_a": 0.92, "sun_r": 1.0, "glyph": "火"},
	"monkey": {"wash": Color(1.0, 0.82, 0.4, 0.2), "sun": Color("eaa21f"), "sun_a": 0.85, "sun_r": 0.95, "glyph": "雲"},
	"crane": {"wash": Color(0.96, 0.72, 0.8, 0.18), "sun": Color("e06a7c"), "sun_a": 0.6, "sun_r": 0.9, "glyph": "蓮"},
	"kangaroo": {"wash": Color(0.96, 0.7, 0.38, 0.28), "sun": Color("ff8f1f"), "sun_a": 0.95, "sun_r": 1.08, "glyph": "沙"},
	"rabbit": {"wash": Color(0.09, 0.05, 0.15, 0.9), "sun": Color("d4359e"), "sun_a": 0.45, "sun_r": 0.9, "glyph": "光",
		"dark": true},
	"mouse": {"wash": Color(1.0, 0.93, 0.55, 0.2), "sun": Color("f2c230"), "sun_a": 0.75, "sun_r": 0.85, "glyph": "電"},
	"frog": {"wash": Color(0.5, 0.76, 0.66, 0.18), "sun": Color("c4372b"), "sun_a": 0.8, "sun_r": 0.88, "glyph": "池"},
	"duck": {"wash": Color(0.8, 0.88, 0.96, 0.16), "sun": Color("c4372b"), "sun_a": 0.85, "sun_r": 0.9, "glyph": "風"},
	"unicorn": {"wash": Color(1.0, 0.8, 0.92, 0.22), "sun": Color("ff9ec7"), "sun_a": 0.8, "sun_r": 0.95, "glyph": "虹"},
}
const SWEEP := 0.6  ## seconds the wipe takes, over the entrance

const BAMBOO := Color(0.2, 0.4, 0.22, 0.78)
const BAMBOO_PALE := Color(0.42, 0.6, 0.4, 0.35)
const LEAF_GREEN := Color(0.3, 0.58, 0.28, 0.9)
const LEAF_LIGHT := Color(0.55, 0.75, 0.35, 0.9)
const INK := Color(0.12, 0.1, 0.09)
const RIVER := Color(0.3, 0.55, 0.72)
const FOAM := Color(0.96, 0.98, 1.0)
const SALMON := Color(0.93, 0.5, 0.42)
const FLAME_OUT := Color(0.86, 0.24, 0.08)
const FLAME_MID := Color(1.0, 0.52, 0.12)
const FLAME_IN := Color(1.0, 0.86, 0.4)
const CLOUD := Color(1.0, 0.95, 0.78)
const CLOUD_GOLD := Color(0.86, 0.6, 0.14)
const PETAL := Color("f29abb")
const PETAL_PALE := Color("fde3ec")
const SAND := Color(0.84, 0.58, 0.3)
const RED_DUST := Color(0.75, 0.36, 0.2)
const UMBRELLA := Color(0.82, 0.18, 0.13)
const PAD := Color(0.28, 0.55, 0.28)
const ZAP := Color(1.0, 0.9, 0.2)

static var _c: CanvasItem
static var _sz := Vector2(300, 318)
static var _u := 1.0
static var _alpha := 1.0
static var _wipe := 0.0
static var _wipe_dir := 0


static func style(animal: String) -> Dictionary:
	return STYLES.get(animal, STYLES["panda"])


## The wipe's front (px across the stage), k from 0 to 1 over the sweep.
static func wipe_front(k: float, width: float) -> float:
	return lerpf(-width * 0.25, width * 1.25, ease(clampf(k, 0.0, 1.0), 0.6))


## One layer of an animal's element: behind the model (front false) or over it.
## t: seconds since the fighter came on. alpha scales it all.
static func draw(c: CanvasItem, animal: String, sz: Vector2, t: float, front: bool, alpha := 1.0,
		wipe := 0.0, wipe_dir := 0) -> void:
	_c = c
	_sz = sz
	_u = sz.x / 300.0
	_alpha = alpha
	_wipe = wipe
	_wipe_dir = wipe_dir
	var f := ShowcasePose.flourish(t)
	var fb := sin(PI * f) if f > 0.0 else 0.0
	var lt := t - ShowcasePose.landing_at(animal)
	var land := exp(-lt * 3.5) if lt >= 0.0 else 0.0
	match animal:
		"panda": _bamboo(t, f, fb, land, front)
		"bear": _river(t, f, fb, land, front)
		"rhino": _forge(t, f, fb, land, front)
		"elephant": _monsoon(t, f, fb, land, front)
		"tiger": _flames(t, f, fb, land, front)
		"monkey": _clouds(t, f, fb, land, front)
		"crane": _lotus(t, f, fb, land, front)
		"kangaroo": _desert(t, f, fb, land, front)
		"rabbit": _neon(t, f, fb, land, front)
		"mouse": _lightning(t, f, fb, land, front)
		"frog": _pond(t, f, fb, land, front)
		"duck": _umbrellas(t, f, fb, land, front)
	if not front:
		var st := style(animal)
		var dark := bool(st.get("dark", false))
		var at := Vector2(16 * _u, sz.y - 14 * _u)
		var col := Color(1.0, 0.95, 0.85, 0.3) if dark else Color(INK, 0.2)
		col.a *= _vis(at)
		c.draw_string(UiStyle.brush_font(), at, String(st["glyph"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * _u), col)
	_c = null


## The number of flourishes so far, counting the current one smoothly (a phase
## that runs faster through each flourish and never jumps back).
static func flourishes(t: float) -> float:
	if t < 1.6:
		return 0.0
	var since := t - 1.6
	var n := floorf(since / ShowcasePose.FLOURISH_EVERY)
	var into := fmod(since, ShowcasePose.FLOURISH_EVERY)
	return n + (1.0 if into >= ShowcasePose.FLOURISH_TIME else smoothstep(0.0, 1.0, into / ShowcasePose.FLOURISH_TIME))


# --- Master Bao: bamboo and wind --------------------------------------------

static func _bamboo(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var gust := fb + land * 0.8
	if not front:
		# Pale far stalks, then the near ones, swaying and leaning in the gust.
		for i in 3:
			var x0: float = W * [0.3, 0.38, 0.66][i]
			_stalk(x0, H * 0.02, 6.0 * _u, BAMBOO_PALE, t, i + 7, gust * 0.5, false)
		for i in 4:
			var x0: float = W * [0.07, 0.19, 0.83, 0.95][i]
			_stalk(x0, H * (-0.04 + 0.05 * (i % 2)), (11.0 - 1.5 * (i % 2)) * _u, BAMBOO, t, i, gust, true)
		# Wind streaks curling across on the laugh.
		if gust > 0.02:
			for i in 3:
				var y := H * (0.22 + 0.16 * i)
				var sweep := fposmod(t * 0.9 + i * 0.37, 1.0)
				var pts := PackedVector2Array()
				for k in 9:
					var u := k / 8.0
					pts.append(Vector2(W * (-0.1 + 1.2 * u), y + sin(u * 5.0 + t * 3.0 + i) * 6.0 * _u - 10.0 * _u * u))
				_ribbon(pts, 0.5 * _u, 2.4 * _u, Color(BAMBOO, 0.35 * gust * (0.6 + 0.4 * sweep)))
	# Leaves whirling round the fighter: the back half here, the front half over.
	var n := 18
	var spin := t * 0.8 + flourishes(t) * 2.2 + land * 1.5
	for i in n:
		var a := spin * (0.8 + 0.4 * _h(i, 1)) + TAU * i / n
		var depth := sin(a)
		if (depth > 0.0) != front:
			continue
		var rise := fposmod(t * 0.05 + _h(i, 2), 1.0)
		var rx := W * (0.34 + 0.1 * _h(i, 3) + 0.08 * gust)
		var p := Vector2(W * 0.5 + cos(a) * rx, H * (0.86 - 0.7 * rise) + depth * H * 0.07)
		var size := (15.0 + 7.0 * _h(i, 4)) * _u * (1.0 + 0.25 * depth)
		var col := LEAF_GREEN if i % 3 != 0 else LEAF_LIGHT
		col.a *= smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.85, 1.0, rise)) * (0.85 if front else 0.75)
		if front and absf(p.x - W * 0.5) < W * 0.2:
			col.a *= 0.55  # never a screen of leaves over the fighter
		_leaf(p, a + PI * 0.5 + 0.6 * sin(t * 4.0 + i), size, size * 0.38, col)


## One bamboo stalk from the bottom of the stage up to top_y, segmented, its
## top swaying (more in the gust), with a few leaf sprays.
static func _stalk(x0: float, top_y: float, w: float, col: Color, t: float, seed: int, gust: float, leaves: bool) -> void:
	var H := _sz.y
	var sway := (5.0 * sin(t * 0.7 + seed * 1.7) + 16.0 * gust) * _u
	var pts := PackedVector2Array()
	var segs := 6
	for k in segs + 1:
		var u := k / float(segs)
		var y := lerpf(H + 4.0, top_y, u)
		pts.append(Vector2(x0 + sway * u * u, y))
	for k in segs:
		var a := pts[k]
		var b := pts[k + 1]
		var gap := (b - a) * 0.04
		_ribbon(PackedVector2Array([a + gap, (a + b) * 0.5, b - gap]), w * 1.02, w * 0.92, col)
		_line(b - Vector2(w * 0.7, 0), b + Vector2(w * 0.7, 0), Color(col.darkened(0.4), col.a), 1.6 * _u)
		if leaves and k >= 2 and (k + seed) % 2 == 0:
			var side := -1.0 if (k + seed) % 4 == 0 else 1.0
			for j in 3:
				var ang := (-0.4 + 0.35 * j) * side + (0.0 if side > 0.0 else PI) + 0.15 * sin(t * 2.0 + j + seed) + 0.3 * gust
				var len := (24.0 + 6.0 * j) * _u
				_leaf(b + Vector2(cos(ang), sin(ang)) * len * 0.5, ang, len, len * 0.24, Color(col, col.a * 0.95))


# --- Captain Salmon: the river ------------------------------------------------

static func _river(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	if not front:
		# Three bands of river, darker toward you, with racing ink and foam strokes.
		for b in 3:
			var top := H * (0.6 + 0.09 * b)
			var pts := PackedVector2Array()
			for k in 13:
				var x := W * k / 12.0
				pts.append(Vector2(x, top + 4.0 * _u * sin(k * 1.1 + t * (1.5 + b) + b)))
			pts.append(Vector2(W, H))
			pts.append(Vector2(0, H))
			_poly(pts, Color(RIVER.darkened(0.12 * b), 0.3 + 0.1 * b))
		for r in 5:
			for k in 5:
				var speed := (38.0 + 14.0 * r) * _u * (1.0 + 0.6 * fb)
				var x := fposmod(k * W / 4.0 + t * speed + _h(r * 7 + k, 1) * 40.0 * _u, W * 1.3) - W * 0.15
				var y := H * (0.63 + 0.075 * r)
				var len := (26.0 + 14.0 * _h(r, k)) * _u
				var pts := PackedVector2Array()
				for q in 5:
					var u := q / 4.0
					pts.append(Vector2(x + len * u, y - 3.5 * _u * sin(u * PI)))
				_ribbon(pts, 2.6 * _u, 0.4 * _u, Color(FOAM, 0.75) if (r + k) % 2 == 0 else Color(RIVER.darkened(0.45), 0.5))
	# Salmon leaping, left and right in turn (and one more on the flourish's shake).
	for s in 2:
		var period := 2.6
		var ph := fposmod(t + s * period * 0.5 + 0.3, period) / 1.1
		var left := s == 0
		var x0 := W * (0.03 if left else 0.97)
		var x1 := W * (0.36 if left else 0.64)
		_salmon_leap(ph, x0, x1, H * 0.66, H * 0.26, front, 1.0)
	if f > 0.0:
		_salmon_leap(f * 1.05, W * 0.78, W * 0.22, H * 0.64, H * 0.08, front, 1.15)
	if front:
		# Foam curling at the bottom corners, swelling on the landing.
		for side in 2:
			var cx := W * (0.06 if side == 0 else 0.94)
			var sgn := 1.0 if side == 0 else -1.0
			for k in 3:
				var r := (14.0 + 7.0 * k) * _u * (1.0 + 0.4 * land + 0.2 * fb)
				var c := Vector2(cx + sgn * 10.0 * k * _u, H * 0.97 - 4.0 * k * _u + 3.0 * _u * sin(t * 2.0 + k))
				var pts := PackedVector2Array()
				for q in 10:
					var a := PI + sgn * (q / 9.0) * PI * 1.2
					var rr := r * (1.0 - 0.45 * q / 9.0)
					pts.append(c + Vector2(cos(a) * rr * sgn * -1.0, sin(a) * rr * 0.6))
				_ribbon(pts, 4.0 * _u, 0.8 * _u, Color(FOAM, 0.85))
				_ribbon(pts, 1.4 * _u, 0.4 * _u, Color(RIVER.darkened(0.3), 0.6))


## One salmon's leap at phase ph (0..1 in the air; below 0 or above 1 under
## water): out of a splash at x0, an arc up to apex_y, into a splash at x1.
static func _salmon_leap(ph: float, x0: float, x1: float, water_y: float, apex_y: float, front: bool, size: float) -> void:
	# Splashes where it leaves and where it lands: the back half behind, the spray over.
	for e in 2:
		var age := ph if e == 0 else ph - 1.0
		if age >= 0.0 and age < 0.45:
			_splash(Vector2(x0 if e == 0 else x1, water_y), age / 0.45, size, front)
	if ph < 0.0 or ph > 1.0 or front:
		return
	var x := lerpf(x0, x1, ph)
	var y := lerpf(water_y, apex_y, 4.0 * ph * (1.0 - ph))
	var vy := (water_y - apex_y) * (4.0 - 8.0 * ph)
	var dir := Vector2(x1 - x0, -vy * 0.9).normalized()
	_fish(Vector2(x, y), dir, 34.0 * _u * size, ph)


static func _fish(p: Vector2, dir: Vector2, len: float, ph: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var flick := sin(ph * 30.0) * 0.35
	var body := PackedVector2Array()
	for k in 14:
		var a := TAU * k / 14.0
		var bulge := 1.0 if cos(a) > 0.0 else 0.75
		body.append(p + dir * cos(a) * len * 0.5 + side * sin(a) * len * 0.17 * bulge)
	_poly(body, Color(SALMON, 0.92))
	# A darker back, a pale belly stroke, the tail and an eye.
	_ribbon(PackedVector2Array([p - dir * len * 0.35 - side * len * 0.05, p - side * len * 0.1, p + dir * len * 0.38 - side * len * 0.03]),
		len * 0.06, len * 0.02, Color(0.45, 0.35, 0.4, 0.8))
	var tail := p - dir * len * 0.48
	var td := dir.rotated(flick)
	var ts := Vector2(-td.y, td.x)
	_poly(PackedVector2Array([tail, tail - td * len * 0.3 + ts * len * 0.2, tail - td * len * 0.22, tail - td * len * 0.3 - ts * len * 0.2]),
		Color(SALMON.darkened(0.25), 0.92))
	_circle(p + dir * len * 0.33 - side * len * 0.04, len * 0.035, Color(INK, 0.9))


static func _splash(at: Vector2, k: float, size: float, front: bool) -> void:
	var a := 1.0 - k
	for i in 9:
		var ang := -PI * (0.12 + 0.76 * i / 8.0)
		var sp := (36.0 + 24.0 * _h(i, 9)) * _u * size
		var p := at + Vector2(cos(ang) * sp * k * 1.3, sin(ang) * sp * k * 1.6 + 60.0 * _u * k * k)
		if (i % 2 == 0) != front:
			continue
		_blob(p, (3.8 + 2.4 * _h(i, 3)) * _u * size * (1.0 - 0.4 * k), Color(FOAM, 0.9 * a), i, 0.2)
	if not front:
		_ellipse(at, 24.0 * _u * size * (0.4 + k), 6.0 * _u * size * (0.4 + k), Color(FOAM, 0.8 * a), 2.0 * _u)


# --- Iron Horn: the forge --------------------------------------------------------

static func _forge(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var core := Vector2(W * 0.5, H * 0.4)
	var stomp := clampf((f - 0.48) * ShowcasePose.FLOURISH_TIME, 0.0, 9.0) if f > 0.48 else -1.0
	if not front:
		# The forge glow: a hot core breathing inside the sun, and the iron sheen
		# raking slowly across in pale diagonal bands.
		var pulse := 0.5 + 0.5 * sin(t * 2.6) + 0.6 * land + (0.8 * exp(-stomp * 4.0) if stomp >= 0.0 else 0.0)
		for i in 4:
			_circle(core, W * (0.26 - 0.05 * i), Color(1.0, 0.75 + 0.06 * i, 0.3 + 0.1 * i, 0.12 + 0.05 * pulse))
		for i in 3:
			var x := fposmod(t * 22.0 * _u + i * W * 0.45, W * 1.6) - W * 0.3
			var band := PackedVector2Array([Vector2(x, 0), Vector2(x + 18.0 * _u, 0), Vector2(x - H * 0.5 + 18.0 * _u, H),
				Vector2(x - H * 0.5, H)])
			_poly(band, Color(1, 1, 1, 0.07))
		# Iron plates riveted at the stage's foot, like an anvil's face.
		var plate := PackedVector2Array([Vector2(0, H * 0.78), Vector2(W, H * 0.8), Vector2(W, H), Vector2(0, H)])
		_poly(plate, Color(0.22, 0.21, 0.22, 0.55))
		_line(Vector2(0, H * 0.78), Vector2(W, H * 0.8), Color(1.0, 0.7, 0.35, 0.5), 2.0 * _u)
		for i in 7:
			_circle(Vector2(W * (0.07 + 0.143 * i), H * 0.82), 2.2 * _u, Color(0.6, 0.58, 0.55, 0.7))
	# Sparks showering out of the forge (behind), and bursts off the stomp and
	# the landing at the fighter's feet (half of them in front).
	if not front:
		for i in 64:
			var period := 1.0 + 0.7 * _h(i, 1)
			var tau := fposmod(t + _h(i, 2) * period, period)
			var ang := -PI * 0.5 + (_h(i, 3) - 0.5) * 2.6
			var sp := (90.0 + 130.0 * _h(i, 4)) * _u
			_spark(core + Vector2((_h(i, 5) - 0.5) * 30.0 * _u, 0), Vector2(cos(ang), sin(ang)) * sp, tau, period * 0.85)
	var foot := Vector2(W * 0.5, H * 0.85)
	for burst in 2:
		var age := stomp if burst == 0 else (t - ShowcasePose.landing_at("rhino"))
		if age < 0.0 or age > 1.0:
			continue
		for i in 34:
			if (i % 2 == 0) != front:
				continue
			var ang := -PI * (0.05 + 0.9 * _h(i, 11 + burst))
			var sp := (120.0 + 170.0 * _h(i, 12)) * _u
			_spark(foot + Vector2((_h(i, 13) - 0.5) * W * 0.3, 0), Vector2(cos(ang) * 1.3, sin(ang)) * sp, age, 0.85)


## A spark tau seconds into a life of `life`: flying, falling, cooling from
## white-yellow to red and drawn as a short streak along its motion.
static func _spark(p0: Vector2, v: Vector2, tau: float, life: float) -> void:
	if tau > life:
		return
	var g := 320.0 * _u
	var k := tau / life
	var p := p0 + v * tau + Vector2(0, 0.5 * g * tau * tau)
	var vel := v + Vector2(0, g * tau)
	var col := Color(1.0, 0.95, 0.6).lerp(Color(1.0, 0.4, 0.1), k)
	col.a = (1.0 - k * k) * 0.95
	_line(p, p - vel * 0.05, Color(1.0, 0.5, 0.1, col.a * 0.3), 6.0 * _u)
	_line(p, p - vel * 0.045, col, 2.6 * _u)


# --- Lao Heffalump: the monsoon --------------------------------------------------

static func _monsoon(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var heavy := 1.0 + 0.8 * fb + 0.5 * land
	if not front:
		# Rain clouds rolling over the sun, in two inks.
		for i in 9:
			var x := fposmod(W * i / 8.0 + t * 6.0 * _u * (1.0 + 0.3 * (i % 3)), W * 1.25) - W * 0.12
			var y := H * (0.07 + 0.06 * (i % 3)) + 3.0 * _u * sin(t * 0.7 + i)
			var r := (30.0 + 14.0 * _h(i, 1)) * _u
			_blob(Vector2(x, y), r, Color(0.36, 0.4, 0.48, 0.55), i, 0.12, 1.4, 0.8)
			_blob(Vector2(x - r * 0.2, y - r * 0.25), r * 0.6, Color(0.62, 0.66, 0.74, 0.45), i + 30, 0.12, 1.3, 0.75)
	# Falling rain: the back sheet everywhere, a few nearer drops at the sides over.
	var n := int(70 * heavy) if not front else int(14 * heavy)
	for i in n:
		var speed := (300.0 + 120.0 * _h(i, 2)) * _u
		var y := fposmod(_h(i, 3) * H * 1.2 + t * speed, H * 1.15) - H * 0.08
		var x := fposmod(_h(i, 4) * W * 1.2 + y * 0.18, W * 1.2) - W * 0.1
		if front and absf(x - W * 0.5) < W * 0.28:
			continue
		var len := (15.0 + 8.0 * _h(i, 5)) * _u * (1.4 if front else 1.0)
		_line(Vector2(x, y), Vector2(x - len * 0.18, y - len), Color(0.28, 0.42, 0.64, 0.62 if not front else 0.45),
			(1.6 if not front else 2.0) * _u)
	# Puddle ripples on the ground.
	for i in 7:
		if (i % 3 == 0) != front:
			continue
		var period := 1.3 + 0.5 * _h(i, 6)
		var k := fposmod(t + _h(i, 7) * period, period) / period
		var c := Vector2(W * (0.06 + 0.88 * _h(i + int(t / period) * 13, 8)), H * (0.88 + 0.09 * _h(i, 9)))
		if not front and absf(c.x - W * 0.5) < W * 0.2:
			c.x += W * 0.3 * signf(c.x - W * 0.5 + 0.01)
		_ellipse(c, 34.0 * _u * k, 8.0 * _u * k, Color(0.28, 0.42, 0.64, 0.75 * (1.0 - k)), 2.0 * _u)
	if front:
		return
	# Music notes riding down with the rain, and out on the toot.
	for i in 6:
		var y := fposmod(_h(i, 10) * H + t * 40.0 * _u, H * 1.1) - H * 0.05
		var x := W * (0.08 + 0.84 * _h(i, 11)) + 10.0 * _u * sin(t * 2.0 + i)
		if absf(x - W * 0.5) < W * 0.18:
			x += W * 0.22 * signf(x - W * 0.5 + 0.01)
		_note(Vector2(x, y), 9.0 * _u, [Color(INK, 0.75), Color(0.85, 0.65, 0.2, 0.85), Color(0.3, 0.45, 0.66, 0.8)][i % 3], i % 2 == 0)
	if f > 0.0:
		for i in 5:
			var k := clampf(f * 1.2 - i * 0.08, 0.0, 1.0)
			if k <= 0.0:
				continue
			var side := -1.0 if i % 2 == 0 else 1.0
			var p := Vector2(W * 0.5 + side * (W * 0.12 + W * 0.3 * k), H * (0.3 - 0.12 * k) + 6.0 * _u * sin(k * 9.0 + i))
			_note(p, 10.0 * _u * (0.6 + 0.4 * k), Color(0.85, 0.65, 0.2, 0.95 * (1.0 - k * k)), i % 2 == 1)


## A music note (♪, or ♫ when double): an ink head, its stem and a flag or beam.
static func _note(p: Vector2, s: float, col: Color, double: bool) -> void:
	var heads: Array[Vector2] = [p]
	if double:
		heads.append(p + Vector2(s * 1.1, -s * 0.15))
	for hp in heads:
		_blob(hp, s * 0.34, col, 3, 0.0, 1.3, 0.9, -0.4, 10)
		_line(hp + Vector2(s * 0.38, 0), hp + Vector2(s * 0.38, -s * 1.5), col, maxf(1.0, s * 0.13))
	if double:
		_line(p + Vector2(s * 0.38, -s * 1.5), heads[1] + Vector2(s * 0.38, -s * 1.5), col, maxf(1.5, s * 0.25))
	else:
		_ribbon(PackedVector2Array([p + Vector2(s * 0.38, -s * 1.5), p + Vector2(s * 0.8, -s * 1.1), p + Vector2(s * 0.75, -s * 0.7)]),
			s * 0.22, s * 0.06, col)


# --- Tig-Hu: roaring flames --------------------------------------------------------

static func _flames(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var roar := fb + 0.6 * land
	if not front:
		# A wall of flame tongues behind him, three colours deep, flaring on the roar.
		for i in 9:
			var x := W * (0.02 + 0.96 * i / 8.0)
			var mid := 1.0 - absf(i / 8.0 - 0.5) * 2.0
			var h := H * (0.42 + 0.22 * _h(i, 1) + 0.12 * mid) * (1.0 + 0.45 * roar) * (0.92 + 0.08 * sin(t * 5.0 + i * 2.0))
			var w := W * 0.2
			var lean := (i / 8.0 - 0.5) * 0.6 * roar
			_flame(Vector2(x, H * 1.02), w, h, t, i * 1.7, lean, Color(FLAME_OUT, 0.62))
			_flame(Vector2(x, H * 1.02), w * 0.68, h * 0.72, t * 1.2, i * 1.7 + 0.5, lean, Color(FLAME_MID, 0.62))
			_flame(Vector2(x, H * 1.02), w * 0.36, h * 0.42, t * 1.4, i * 1.7 + 1.0, lean, Color(FLAME_IN, 0.7))
		# The tiger in the fire: faint ink stripes riding up through the flames.
		for i in 12:
			var x := W * (0.06 + 0.88 * _h(i, 2))
			var rise := fposmod(t * 0.35 + _h(i, 3), 1.0)
			var y := H * (0.95 - 0.55 * rise)
			var len := (28.0 + 18.0 * _h(i, 4)) * _u
			var tilt := 0.5 * (_h(i, 5) - 0.5)
			var a := Color(0.25, 0.06, 0.02, 0.42 * sin(PI * rise) * (1.0 + 0.4 * roar))
			_ribbon(PackedVector2Array([Vector2(x - len * 0.5, y + len * tilt), Vector2(x, y - len * 0.18), Vector2(x + len * 0.5, y - len * tilt)]),
				1.0 * _u, 8.0 * _u, a)
	else:
		# Low flames licking up at the bottom corners, in front of the pedestal's edge.
		for side in 2:
			for k in 2:
				var x := W * (0.04 + 0.1 * k) if side == 0 else W * (0.96 - 0.1 * k)
				var h := H * (0.16 + 0.06 * k) * (1.0 + 0.6 * roar)
				_flame(Vector2(x, H * 1.02), W * 0.13, h, t * 1.3, side * 4.0 + k, 0.0, Color(FLAME_OUT, 0.7))
				_flame(Vector2(x, H * 1.02), W * 0.07, h * 0.6, t * 1.5, side * 4.0 + k + 0.4, 0.0, Color(FLAME_IN, 0.75))
	# Embers rising, swaying, cooling.
	var n := 30 if not front else 10
	for i in n:
		var period := 1.6 + 1.2 * _h(i, 6 + int(front))
		var k := fposmod(t * (1.0 + 0.5 * roar) + _h(i, 7) * period, period) / period
		var x := W * (0.04 + 0.92 * _h(i, 8 + int(front))) + 12.0 * _u * sin(t * 3.0 + i)
		if front and absf(x - W * 0.5) < W * 0.25:
			continue
		var y := H * (1.0 - 0.95 * k)
		_circle(Vector2(x, y), (1.4 + 1.2 * _h(i, 9)) * _u, Color(1.0, 0.7 - 0.4 * k, 0.2, 0.9 * (1.0 - k)))


## One flame tongue from base, w wide and h tall, flickering (seed sets its
## rhythm), leaning by lean (fraction of h, sideways at the tip).
static func _flame(base: Vector2, w: float, h: float, t: float, seed: float, lean: float, col: Color) -> void:
	var n := 8
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for k in n:
		var u := k / float(n)
		var half := w * 0.5 * pow(1.0 - u, 0.85) * (1.0 + 0.35 * sin(u * PI))
		var sway := (sin(t * 6.0 + seed + u * 3.5) * 0.22 * u + sin(t * 2.3 + seed * 1.3) * 0.18 * u * u) * w + lean * h * u * u
		var y := base.y - h * u
		left.append(Vector2(base.x + sway - half, y))
		right.append(Vector2(base.x + sway + half * (0.85 + 0.15 * sin(t * 7.0 + seed + u * 5.0)), y))
	var tip_sway := (sin(t * 6.0 + seed + 3.5) * 0.22 + sin(t * 2.3 + seed * 1.3) * 0.18) * w + lean * h
	var pts := left
	pts.append(Vector2(base.x + tip_sway, base.y - h * (1.0 + 0.08 * sin(t * 9.0 + seed))))
	for k in range(n - 1, -1, -1):
		pts.append(right[k])
	_poly(pts, col)


# --- Xiao Wukong: golden somersault clouds ---------------------------------------

static func _clouds(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	if not front:
		# Auspicious clouds drifting by on both sides.
		for i in 5:
			var x := fposmod(W * (0.1 + 0.25 * i) + t * (8.0 + 4.0 * i) * _u, W * 1.4) - W * 0.2
			var y := H * (0.18 + 0.14 * (i % 3)) + 4.0 * _u * sin(t * 0.9 + i)
			_cloud(Vector2(x, y), (0.8 + 0.3 * _h(i, 1)) * _u, i % 2 == 0, 0.85)
		# The somersault cloud: one loop round behind him every few seconds, a
		# tail of puffs behind it, quicker on his hop.
		var ph := fposmod(t * 0.32 + flourishes(t) * 0.5, 1.0)
		for k in 9:
			var q := ph - k * 0.018
			var a := q * TAU * 1.0 - PI * 0.5
			var p := Vector2(W * 0.5 + cos(a) * W * 0.4, H * 0.42 + sin(a) * H * 0.3)
			var s := (1.0 - k / 9.0)
			_blob(p, 10.0 * _u * s, Color(CLOUD, 0.85 * s), k + 40, 0.15)
			if k == 0:
				_cloud(p, 0.55 * _u, true, 0.95)
	else:
		# A bank of cloud at the pedestal's foot, rolling, puffing up on the hop and landing.
		var puff := fb + land
		for side in 2:
			for k in 3:
				var x := W * (0.05 + 0.11 * k) if side == 0 else W * (0.95 - 0.11 * k)
				var y := H * (0.96 - 0.02 * k) + 3.0 * _u * sin(t * 1.3 + k + side)
				_cloud(Vector2(x, y), (0.75 + 0.15 * (2 - k) + 0.3 * puff) * _u, side == 0, 0.92)


## A golden auspicious cloud: soft puffs, a gold outline and a curl at the end.
static func _cloud(c: Vector2, s: float, flip: bool, a: float) -> void:
	var sgn := -1.0 if flip else 1.0
	var parts: Array[Vector3] = [Vector3(0, 0, 16), Vector3(14, 3, 12), Vector3(-14, 4, 11), Vector3(4, -9, 10), Vector3(25, 6, 8)]
	for p in parts:
		var at := c + Vector2(p.x * sgn, p.y) * s
		_circle(at, (p.z + 1.6) * s, Color(CLOUD_GOLD, 0.8 * a))
	for p in parts:
		_circle(c + Vector2(p.x * sgn, p.y) * s, p.z * s, Color(CLOUD, a))
	# The curl: a spiral brushed in gold.
	var curl := PackedVector2Array()
	for k in 14:
		var u := k / 13.0
		var ang := u * TAU * 1.1
		var r := 8.0 * s * (1.0 - 0.75 * u)
		curl.append(c + Vector2(-20.0 * sgn, 7.0) * s + Vector2(cos(ang) * r * sgn, sin(ang) * r))
	_ribbon(curl, 2.4 * s, 0.6 * s, Color(CLOUD_GOLD, 0.9 * a))


# --- Lady Lotus: petals on a wind spiral -----------------------------------------

static func _lotus(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var beat := fb + 0.6 * land
	var turn := t * 1.1 + flourishes(t) * 2.5
	if not front:
		# Lotus flowers on their pads at the stage's foot, and the spiral's wind
		# brushed faintly round the back.
		for side in 2:
			var x := W * (0.12 if side == 0 else 0.88)
			_lily_pad(Vector2(x, H * 0.9), 36.0 * _u, side * 2.0 + 0.4 * sin(t * 0.6), Color(PAD, 0.75))
			_lotus_flower(Vector2(x + (8.0 if side == 0 else -8.0) * _u, H * 0.85), 20.0 * _u, t)
		var wind := PackedVector2Array()
		for k in 40:
			var s := k / 39.0
			var a := s * TAU * 2.2 + turn
			if sin(a) > 0.1:
				if wind.size() > 1:
					_ribbon(wind, 0.6 * _u, 3.0 * _u, Color(PETAL.darkened(0.2), 0.5))
				wind = PackedVector2Array()
				continue
			wind.append(Vector2(W * 0.5 + cos(a) * W * (0.18 + 0.24 * s) * (1.0 + 0.2 * beat), H * (0.92 - 0.8 * s) + sin(a) * H * 0.05))
		if wind.size() > 1:
			_ribbon(wind, 0.6 * _u, 3.0 * _u, Color(PETAL.darkened(0.2), 0.5))
	# The petals riding up the spiral.
	var n := 30
	for i in n:
		var s := fposmod(i / float(n) + t * 0.07, 1.0)
		var a := s * TAU * 2.2 + turn + 0.3 * _h(i, 1)
		var depth := sin(a)
		if (depth > 0.0) != front:
			continue
		var r := W * (0.18 + 0.24 * s) * (1.0 + 0.2 * beat)
		var p := Vector2(W * 0.5 + cos(a) * r, H * (0.92 - 0.8 * s) + depth * H * 0.05)
		var size := (15.0 + 6.0 * _h(i, 2)) * _u * (1.0 + 0.2 * depth)
		var col := PETAL if i % 3 != 0 else PETAL_PALE
		col.a = 0.9 * smoothstep(0.0, 0.08, s) * (1.0 - smoothstep(0.88, 1.0, s))
		if front and absf(p.x - W * 0.5) < W * 0.18:
			col.a *= 0.55
		_petal(p, a + PI * 0.5 + 0.8 * sin(t * 3.0 + i), size, col)


static func _petal(p: Vector2, ang: float, len: float, col: Color) -> void:
	var d := Vector2(cos(ang), sin(ang))
	var s := Vector2(-d.y, d.x)
	var pts := PackedVector2Array()
	for k in 12:
		var a := TAU * k / 12.0
		var w := 0.32 * (1.0 + 0.5 * cos(a))  # round at the base, pointed at the tip
		pts.append(p + d * cos(a) * len * 0.5 + s * sin(a) * len * w * 0.7)
	_poly(pts, col)
	_line(p - d * len * 0.25, p + d * len * 0.3, Color(1, 1, 1, col.a * 0.5), 1.0 * _u)


static func _lotus_flower(c: Vector2, s: float, t: float) -> void:
	for i in 5:
		var a := -PI * 0.5 + (i - 2) * 0.42 + 0.04 * sin(t * 1.5 + i)
		_petal(c + Vector2(cos(a), sin(a)) * s * 0.45, a, s * (1.0 if i != 2 else 1.15), Color(PETAL if i % 2 == 0 else PETAL_PALE, 0.92))
	_circle(c, s * 0.16, Color(0.98, 0.8, 0.3, 0.9))


# --- Roo-Roo: desert dust and the blazing sun -------------------------------------

static func _desert(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var sun := Vector2(W * 0.5, H * 0.4)
	var rad := W * 0.36 * 1.08
	if not front:
		# The sun's rays, turning slowly, and a white-hot heart.
		for i in 16:
			var a := TAU * i / 16.0 + t * 0.12
			var len := rad * (0.32 + 0.12 * sin(t * 2.0 + i * 1.7) + (0.12 if i % 2 == 0 else 0.0))
			var d := Vector2(cos(a), sin(a))
			var s := Vector2(-d.y, d.x)
			_poly(PackedVector2Array([sun + d * rad * 0.98 + s * rad * 0.09, sun + d * (rad + len), sun + d * rad * 0.98 - s * rad * 0.09]),
				Color(1.0, 0.65, 0.15, 0.5))
		_circle(sun, rad * 0.55, Color(1.0, 0.85, 0.45, 0.35))
		# Dunes, and the heat shimmering over them.
		for b in 3:
			var top := H * (0.66 + 0.1 * b)
			var pts := PackedVector2Array()
			for k in 13:
				var x := W * k / 12.0
				pts.append(Vector2(x, top - H * 0.05 * sin(k * 0.55 + b * 1.9) - H * 0.02 * sin(k * 1.3 + b)))
			pts.append(Vector2(W, H))
			pts.append(Vector2(0, H))
			_poly(pts, Color(SAND.darkened(0.1 * b), 0.45 + 0.12 * b))
		for i in 5:
			var y := H * (0.6 + 0.045 * i)
			var pts := PackedVector2Array()
			for k in 16:
				var x := W * (0.05 + 0.9 * k / 15.0)
				pts.append(Vector2(x, y + 2.2 * _u * sin(x * 0.09 / _u + t * (5.0 + i) + i)))
			_ribbon(pts, 0.6 * _u, 1.4 * _u, Color(1.0, 0.96, 0.85, 0.42 * (0.6 + 0.4 * sin(t * 3.0 + i))))
	# Red dust drifting across, and puffs off the jabs and the landing.
	var n := 10 if not front else 5
	for i in n:
		var speed := (22.0 + 14.0 * _h(i, 1)) * _u
		var x := fposmod(_h(i, 2 + int(front)) * W * 1.4 + t * speed, W * 1.4) - W * 0.2
		var y := H * ((0.7 + 0.2 * _h(i, 3)) if not front else (0.93 + 0.05 * _h(i, 4)))
		if front and absf(x - W * 0.5) < W * 0.25:
			continue
		_blob(Vector2(x, y), (12.0 + 9.0 * _h(i, 5)) * _u, Color(RED_DUST, 0.34), i, 0.25, 1.8, 0.7)
	if front:
		for e in 3:
			var age := -1.0
			if e < 2:
				var at := 0.2 if e == 0 else 0.55
				age = (f - at) * ShowcasePose.FLOURISH_TIME if f > at else -1.0
			else:
				age = t - ShowcasePose.landing_at("kangaroo")
			if age < 0.0 or age > 0.7:
				continue
			var k := age / 0.7
			for i in 7:
				var side := -1.0 if i % 2 == 0 else 1.0
				var p := Vector2(W * 0.5 + side * (W * 0.16 + W * 0.18 * k * (0.5 + 0.5 * _h(i, e))), H * (0.9 - 0.06 * k * _h(i, 7)))
				_blob(p, (6.0 + 10.0 * k) * _u, Color(RED_DUST.lightened(0.2), 0.5 * (1.0 - k)), i + e * 10, 0.3)


# --- Jade Rabbit: neon stage lights -------------------------------------------------

static func _neon(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var mill := smoothstep(0.0, 0.5, f) * (1.0 - smoothstep(0.55, 0.8, f)) if f > 0.0 else 0.0
	var hype := maxf(mill, land)
	var cols: Array[Color] = [Color(1.0, 0.25, 0.75), Color(0.25, 0.85, 1.0), Color(0.35, 1.0, 0.6)]
	if not front:
		# Spotlights from the rig above, swinging over the stage, pooling on the floor.
		for i in 3:
			var src := Vector2(W * (0.12 + 0.38 * i), -H * 0.04)
			var aim := W * (0.5 + 0.22 * sin(t * (0.7 + 0.2 * i) + i * 2.1 + hype * 3.0))
			var tgt := Vector2(aim, H * 0.9)
			var spread := W * 0.17
			for layer in 2:
				var w := spread * (1.0 - 0.5 * layer)
				_poly(PackedVector2Array([src - Vector2(3.0 * _u, 0), src + Vector2(3.0 * _u, 0), tgt + Vector2(w, 0), tgt - Vector2(w, 0)]),
					Color(cols[i], 0.13 + 0.06 * layer + 0.08 * hype))
			_blob(tgt, spread * 0.9, Color(cols[i], 0.18 + 0.1 * hype), i, 0.05, 1.0, 0.22)
			_circle(src + Vector2(0, 4.0 * _u), 5.0 * _u, Color(cols[i].lightened(0.5), 0.9))
		# Lasers from the stage's corners, sweeping; fanning wildly on the windmill.
		var beams := 6 + int(4 * hype)
		for i in beams:
			var from := Vector2(0.0 if i % 2 == 0 else W, H * 0.98)
			var sweep := sin(t * (0.9 + 0.15 * i) + i * 1.3) * 0.5 + hype * sin(t * 9.0 + i) * 0.6
			var base := -PI * 0.25 if i % 2 == 0 else -PI * 0.75
			var a := base + sweep * 0.5 + (i / 2) * 0.12 * (1.0 if i % 2 == 0 else -1.0)
			var to := from + Vector2(cos(a), sin(a)) * W * 1.5
			var c := cols[i % 3]
			_line(from, to, Color(c, 0.18 + 0.15 * hype), 5.0 * _u)
			_line(from, to, Color(c.lightened(0.6), 0.75), 1.3 * _u)
	# Twinkling haze sparkles (a few over the stage, at the edges).
	var n := 22 if not front else 8
	for i in n:
		var p := Vector2(W * _h(i, 4 + int(front)), H * (0.05 + 0.85 * _h(i, 6)))
		if front and absf(p.x - W * 0.5) < W * 0.3:
			continue
		var tw := maxf(0.0, sin(t * (2.0 + 2.0 * _h(i, 7)) + i * 2.3))
		var c := cols[i % 3].lightened(0.5)
		var s := (2.0 + 2.0 * tw) * _u
		_line(p - Vector2(s, 0), p + Vector2(s, 0), Color(c, tw * 0.9), 1.0 * _u)
		_line(p - Vector2(0, s), p + Vector2(0, s), Color(c, tw * 0.9), 1.0 * _u)


# --- Xiao Shu: lightning speed --------------------------------------------------------

static func _lightning(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	if not front:
		# Speed lines racing past behind him.
		for i in 16:
			var speed := (260.0 + 200.0 * _h(i, 1)) * _u
			var len := (40.0 + 50.0 * _h(i, 2)) * _u
			var x := W * 1.2 - fposmod(_h(i, 3) * W * 1.6 + t * speed, W * 1.6)
			var y := H * (0.08 + 0.84 * _h(i, 4))
			var col := Color(INK, 0.32) if i % 3 != 0 else Color(ZAP.darkened(0.05), 0.75)
			_ribbon(PackedVector2Array([Vector2(x, y), Vector2(x + len * 0.5, y), Vector2(x + len, y)]), 3.6 * _u, 0.4 * _u, col)
		# Bolts flickering down at the sides, a new shape each strike.
		for i in 3:
			var rate := 2.2 + 0.7 * i
			var epoch := floorf(t * rate + i * 0.37)
			var k := t * rate + i * 0.37 - epoch
			if k > 0.35:
				continue
			var x: float = W * ([0.12, 0.88, 0.3][i] + 0.06 * (_h(int(epoch), i) - 0.5))
			_bolt(Vector2(x, -4.0), Vector2(x + W * 0.08 * (_h(int(epoch), i + 5) - 0.5), H * 0.75), int(epoch) * 3 + i,
				1.0 - k / 0.35)
	# The nibble (and the landing): a bolt cracks down right beside him, and a crackle at his feet.
	var strike := fb if f > 0.0 else 0.0
	strike = maxf(strike, land)
	if strike > 0.05 and not front:
		var x := W * 0.5 + W * 0.3 * (1.0 if int(flourishes(t)) % 2 == 0 else -1.0)
		_bolt(Vector2(x, -4.0), Vector2(W * 0.5 + (x - W * 0.5) * 0.4, H * 0.85), 99 + int(t * 12.0), strike)
	if front:
		for i in 4:
			var side := -1.0 if i % 2 == 0 else 1.0
			var k := fposmod(t * 3.0 + i * 0.25, 1.0)
			var p := Vector2(W * 0.5 + side * W * (0.2 + 0.06 * i), H * 0.9)
			if k < 0.4:
				_bolt(p + Vector2(0, -12.0 * _u), p + Vector2(side * 10.0 * _u, 4.0 * _u), int(t * 3.0) * 7 + i, 1.0 - k / 0.4, 0.5)
			# Little speed lines skidding off his feet.
			var x := p.x + side * k * 40.0 * _u
			_line(Vector2(x, p.y + 6.0 * _u), Vector2(x + side * 16.0 * _u, p.y + 6.0 * _u), Color(INK, 0.4 * (1.0 - k)), 1.6 * _u)


## A zigzag lightning bolt from a to b: a soft yellow glow, an ink edge and a
## bright core. a: its strength (fades it), s scales its width.
static func _bolt(a: Vector2, b: Vector2, seed: int, k: float, s := 1.0) -> void:
	var pts := PackedVector2Array()
	var n := 7
	var d := b - a
	var side := Vector2(-d.y, d.x).normalized()
	for i in n + 1:
		var u := i / float(n)
		var jag := (_h(seed, i) - 0.5) * d.length() * 0.22 if i > 0 and i < n else 0.0
		pts.append(a + d * u + side * jag)
	var v := k * _vis(pts[n / 2])
	_c.draw_polyline(pts, Color(ZAP, 0.3 * v), 16.0 * _u * s, true)
	_c.draw_polyline(pts, Color(INK, 0.65 * v), 5.5 * _u * s, true)
	_c.draw_polyline(pts, Color(1.0, 0.84, 0.05, v), 3.6 * _u * s, true)
	_c.draw_polyline(pts, Color(1.0, 1.0, 0.85, v), 1.2 * _u * s, true)


# --- Lily-Za: the pond, lily pads and a ping-pong ball -------------------------------

const PADS := [Vector2(0.1, 0.76), Vector2(0.28, 0.69), Vector2(0.5, 0.65), Vector2(0.72, 0.69), Vector2(0.9, 0.76)]

static func _pond(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	if not front:
		# The pond, with the red sun's broken reflection and slow ripple lines.
		var pts := PackedVector2Array()
		for k in 13:
			pts.append(Vector2(W * k / 12.0, H * 0.62 + 2.5 * _u * sin(k * 1.3 + t * 1.2)))
		pts.append(Vector2(W, H))
		pts.append(Vector2(0, H))
		_poly(pts, Color(0.32, 0.58, 0.55, 0.42))
		for i in 5:
			var w := W * (0.2 - 0.03 * i) * (1.0 + 0.15 * sin(t * 1.5 + i))
			var y := H * (0.66 + 0.035 * i)
			_ribbon(PackedVector2Array([Vector2(W * 0.5 - w, y), Vector2(W * 0.5, y + 1.0 * _u), Vector2(W * 0.5 + w, y)]), 1.0 * _u,
				3.5 * _u, Color(0.85, 0.25, 0.18, 0.35))
		for i in 6:
			var x := fposmod(_h(i, 1) * W + t * 6.0 * _u, W)
			var y := H * (0.72 + 0.04 * i)
			_ribbon(PackedVector2Array([Vector2(x, y), Vector2(x + 14.0 * _u, y - 1.5 * _u), Vector2(x + 28.0 * _u, y)]), 0.4 * _u, 1.4 * _u,
				Color(0.95, 1.0, 0.95, 0.5))
		for i in PADS.size():
			var p: Vector2 = PADS[i]
			var bob := 1.5 * _u * sin(t * 1.6 + i)
			_lily_pad(Vector2(W * p.x, H * p.y + bob), (25.0 + 5.0 * (i % 2)) * _u, i * 1.3, Color(PAD, 0.9))
		_lotus_flower(Vector2(W * 0.9 + 6.0 * _u, H * 0.72), 13.0 * _u, t)
		# The ball hopping pad to pad (once more on each forehand), a ripple on each bounce.
		var hops := t / 0.55 + flourishes(t) * 1.5
		var i0 := int(floorf(hops))
		var u := hops - i0
		var a := _pad_at(i0)
		var b := _pad_at(i0 + 1)
		var bob0 := 1.5 * _u * sin(t * 1.6)
		var pa := Vector2(W * a.x, H * a.y - 6.0 * _u + bob0)
		var pb := Vector2(W * b.x, H * b.y - 6.0 * _u + bob0)
		var ball := pa.lerp(pb, u) - Vector2(0, H * 0.2 * 4.0 * u * (1.0 - u))
		var ripple := u / 0.6
		if ripple < 1.0:
			_ellipse(pa + Vector2(0, 6.0 * _u), 18.0 * _u * (0.5 + ripple), 4.0 * _u * (0.5 + ripple), Color(1, 1, 1, 0.7 * (1.0 - ripple)), 1.4 * _u)
		_ellipse(Vector2(ball.x, lerpf(pa.y, pb.y, u) + 6.0 * _u), 6.0 * _u, 2.0 * _u, Color(INK, 0.25), 2.0 * _u)
		_circle(ball, 7.5 * _u, Color(INK, 0.75))
		_circle(ball, 6.0 * _u, Color(1.0, 0.97, 0.9))
		_circle(ball + Vector2(-2.0, -2.0) * _u, 2.0 * _u, Color(1, 1, 1))
	else:
		# A near lily pad at a bottom corner, and ripples in front.
		_lily_pad(Vector2(W * 0.08, H * 0.97), 34.0 * _u, 0.6, Color(PAD.lightened(0.05), 0.85))
		for i in 2:
			var k := fposmod(t * 0.5 + i * 0.5, 1.0)
			_ellipse(Vector2(W * (0.9 - 0.06 * i), H * 0.95), 26.0 * _u * k, 6.0 * _u * k, Color(1, 1, 1, 0.6 * (1.0 - k)), 1.4 * _u)


## The pad the ball is on at hop n: back and forth along the row.
static func _pad_at(n: int) -> Vector2:
	var m := PADS.size() - 1
	var k := posmod(n, m * 2)
	return PADS[k if k <= m else m * 2 - k]


static func _lily_pad(c: Vector2, r: float, turn: float, col: Color) -> void:
	var pts := PackedVector2Array([c])
	var notch := 0.35
	for k in 17:
		var a := turn + notch * 0.5 + (TAU - notch) * k / 16.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.42))
	_poly(pts, col)
	for k in 5:
		var a := turn + notch + (TAU - notch * 2.0) * (k + 0.5) / 5.0
		_line(c, c + Vector2(cos(a) * r * 0.85, sin(a) * r * 0.36), Color(col.darkened(0.35), col.a * 0.6), 1.0 * _u)


# --- Auntie Yaya: wind and red paper umbrellas ------------------------------------

static func _umbrellas(t: float, f: float, fb: float, land: float, front: bool) -> void:
	var W := _sz.x
	var H := _sz.y
	var gust := fb + 0.7 * land
	var blow := t + flourishes(t) * 0.9
	if not front:
		# Wind swirls racing right to left, curling up at their ends.
		for i in 6:
			var speed := (70.0 + 40.0 * _h(i, 1)) * _u
			var x := W * 1.3 - fposmod(_h(i, 2) * W * 1.6 + blow * speed, W * 1.6)
			var y := H * (0.12 + 0.13 * i)
			var pts := PackedVector2Array()
			var len := (60.0 + 30.0 * _h(i, 3)) * _u
			# A curl at the leading (left) end, wound inward, then the long tail.
			var r := 8.0 * _u
			for k in range(8, 0, -1):
				var a := PI * 0.5 + k / 8.0 * PI * 1.6
				var rr := r * (1.0 - 0.45 * k / 8.0)
				pts.append(Vector2(x, y - r) + Vector2(cos(a), sin(a)) * rr)
			for k in 10:
				var u := k / 9.0
				pts.append(Vector2(x + len * u, y + 4.0 * _u * sin(u * 4.0 + i) * u))
			_ribbon(pts, 0.6 * _u, 3.4 * _u, Color(INK, 0.3 + 0.25 * gust))
	# Red paper umbrellas tumbling past on the wind: big ones behind, small ones
	# skimming the stage's top and foot in front.
	var n := 7 if not front else 2
	for i in n:
		var speed := (45.0 + 30.0 * _h(i, 4 + int(front))) * _u * (1.3 if front else 1.0)
		var x := W * 1.2 - fposmod(_h(i, 5) * W * 1.5 + blow * speed, W * 1.5)
		var y: float
		if front:
			y = H * (0.93 + 0.03 * i) + 8.0 * _u * sin(blow * 2.0 + i)
		else:
			y = H * (0.12 + 0.68 * _h(i, 6)) + 14.0 * _u * sin(blow * 1.3 + i * 1.7)
		var spin := blow * (1.5 + 1.5 * _h(i, 7)) * (1.0 if i % 2 == 0 else -1.0) + i
		var s := (20.0 + 10.0 * _h(i, 8)) * _u * (0.75 if front else 1.0)
		_umbrella(Vector2(x, y), s, spin, 0.95)


## A red oil-paper umbrella, open: a scalloped canopy with ribs and a dark band,
## a knob on top and a bamboo handle, turned by `ang`.
static func _umbrella(c: Vector2, r: float, ang: float, a: float) -> void:
	var up := Vector2(sin(ang), -cos(ang))
	var side := Vector2(-up.y, up.x)
	var pts := PackedVector2Array()
	for k in 13:
		var u := k / 12.0
		var th := PI * u
		var scallop := 1.0 - 0.1 * absf(sin(u * PI * 6.0))
		pts.append(c + side * cos(th) * r * scallop + up * sin(th) * r * 0.62)
	pts.append(c - side * r * 0.98 - up * r * 0.04)
	pts.append(c + side * r * 0.98 - up * r * 0.04)
	_poly(pts, Color(UMBRELLA, a))
	for k in 5:
		var th := PI * (k + 1) / 6.0
		_line(c - up * r * 0.02, c + side * cos(th) * r * 0.95 + up * sin(th) * r * 0.58, Color(UMBRELLA.darkened(0.45), a * 0.7), 1.0 * _u)
	_ribbon(PackedVector2Array([c + side * r * 0.9 + up * r * 0.22, c + up * r * 0.5, c - side * r * 0.9 + up * r * 0.22]), 1.6 * _u,
		1.6 * _u, Color(0.95, 0.8, 0.35, a * 0.8))
	_circle(c + up * r * 0.66, 1.8 * _u, Color(INK, a))
	_line(c + up * r * 0.6, c - up * r * 0.95, Color(0.55, 0.4, 0.22, a), 1.6 * _u)
	_line(c - up * r * 0.95, c - up * r * 0.95 + side * r * 0.18, Color(0.55, 0.4, 0.22, a), 1.6 * _u)


# --- Brush helpers -----------------------------------------------------------------

## 0..1, a fixed pseudo-random number for (i, k).
static func _h(i: int, k: int = 0) -> float:
	return fposmod(sin(i * 12.9898 + k * 78.233) * 43758.5453, 1.0)


## How visible a point is: the layer's alpha, cut by the wipe's brushy front.
static func _vis(p: Vector2) -> float:
	if _wipe_dir == 0:
		return _alpha
	var edge := _wipe + _sz.x * 0.05 * sin(p.y * 0.045 / _u + 1.3) + _sz.x * 0.025 * sin(p.y * 0.13 / _u)
	var soft := _sz.x * 0.12
	var k := clampf((edge - p.x) / soft + 0.5, 0.0, 1.0)
	return _alpha * (k if _wipe_dir > 0 else 1.0 - k)


static func _poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 3:
		return
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= pts.size()
	var a := col.a * _vis(cen)
	if a < 0.004:
		return
	_c.draw_colored_polygon(pts, Color(col, a))


## A brush stroke along pts, w0 wide at its start and w1 at its end.
static func _ribbon(pts: PackedVector2Array, w0: float, w1: float, col: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	var nrm := PackedVector2Array()
	for i in n:
		var d := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		nrm.append(Vector2(-d.y, d.x).normalized() if d.length_squared() > 0.0001 else Vector2.UP)
	for i in n - 1:
		var wa := lerpf(w0, w1, i / float(n - 1)) * 0.5
		var wb := lerpf(w0, w1, (i + 1) / float(n - 1)) * 0.5
		var a := col.a * _vis((pts[i] + pts[i + 1]) * 0.5)
		if a < 0.004:
			continue
		var c := Color(col, a)
		_c.draw_primitive(PackedVector2Array([pts[i] + nrm[i] * wa, pts[i + 1] + nrm[i + 1] * wb, pts[i + 1] - nrm[i + 1] * wb,
			pts[i] - nrm[i] * wa]), PackedColorArray([c, c, c, c]), PackedVector2Array())


## An ink dab: a wobbly round shape (seed sets the wobble), sx/sy stretch it.
static func _blob(c: Vector2, r: float, col: Color, seed: int, wob := 0.15, sx := 1.0, sy := 1.0, rot := 0.0, n := 14) -> void:
	if r <= 0.1:
		return
	var pts := PackedVector2Array()
	for k in n:
		var a := TAU * k / n
		var rr := r * (1.0 + wob * (_h(seed, k) - 0.5) * 2.0)
		pts.append(c + Vector2(cos(a) * rr * sx, sin(a) * rr * sy).rotated(rot))
	_poly(pts, col)


static func _leaf(c: Vector2, ang: float, len: float, wid: float, col: Color) -> void:
	var d := Vector2(cos(ang), sin(ang))
	var s := Vector2(-d.y, d.x)
	var pts := PackedVector2Array()
	for k in 12:
		var a := TAU * k / 12.0
		var w := pow(absf(sin(a)), 0.8) * signf(sin(a))
		pts.append(c + d * cos(a) * len * 0.5 + s * w * wid * 0.5 * (1.0 - 0.3 * cos(a)))
	_poly(pts, col)
	_line(c - d * len * 0.45, c + d * len * 0.4, Color(col.darkened(0.4), col.a * 0.6), 0.9 * _u)


static func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var al := col.a * _vis((a + b) * 0.5)
	if al < 0.004:
		return
	_c.draw_line(a, b, Color(col, al), w, true)


static func _circle(c: Vector2, r: float, col: Color) -> void:
	var al := col.a * _vis(c)
	if al < 0.004 or r <= 0.0:
		return
	_c.draw_circle(c, r, Color(col, al))


static func _ellipse(c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var al := col.a * _vis(c)
	if al < 0.004 or rx < 0.5:
		return
	var pts := PackedVector2Array()
	for k in 25:
		var a := TAU * k / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	_c.draw_polyline(pts, Color(col, al), w, true)
