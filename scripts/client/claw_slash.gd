class_name ClawSlash
extends Control
## The claw-mark slash that opens the title on first launch: four parallel
## claw tears rip down across the screen from upper right to lower left, one
## after another (SLASH_AT, in step with the "title_claw" sound). Each tear
## is a tapered wound with ragged ink-brush edges and a white-hot leading
## tip, its core cooling from gold to cinnabar, and throws ink drops and
## paper flecks off its sides. Once the logo is through (settle()) the marks
## fade to a faint scar that stays behind the logo. Client only, look only.

const MARKS := 4
## Seconds after start() each tear begins (title_claw's CLAW_TIMES, in tools/audio/make_sfx.py).
const SLASH_AT: Array[float] = [0.0, 0.07, 0.14, 0.21]
const SLASH_TIME := 0.1  ## seconds a tear takes to rip across
const SCAR_ALPHA := 0.13
const SCAR_FADE := 1.6
const SEGMENTS := 28

var _t: float = -1.0  ## seconds since start(); < 0 before
var _settle_t: float = -1.0  ## seconds since settle(); < 0 before
var _paths: Array[PackedVector2Array] = []  ## each mark's centre line, unit space (0..1 of the screen)
var _widths: Array[float] = []
var _jag: Array[PackedFloat32Array] = []  ## each mark's edge raggedness per point, both sides
var _drops: Array[Dictionary] = []  ## spray: pos, vel, life, age, size, colour
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 41
	# Four slightly curved, slightly fanned lines through the middle of the screen.
	for i in MARKS:
		var off := (float(i) - (MARKS - 1) * 0.5) * 0.062
		var a := Vector2(0.78 + off, 0.06 + off * 0.3)
		var b := Vector2(0.24 + off * 1.25, 0.94 + off * 0.15)
		var bow := Vector2(-0.035, -0.02)
		var pts := PackedVector2Array()
		var jag := PackedFloat32Array()
		for k in SEGMENTS + 1:
			var s := float(k) / SEGMENTS
			pts.append(a.lerp(b, s) + bow * sin(PI * s))
			jag.append(_rng.randf_range(0.5, 1.5))
			jag.append(_rng.randf_range(0.5, 1.5))
		_paths.append(pts)
		_jag.append(jag)
		_widths.append(0.034 - absf(off) * 0.08 + _rng.randf_range(-0.003, 0.003))
	set_process(false)


func start() -> void:
	_t = 0.0
	_settle_t = -1.0
	_drops.clear()
	set_process(true)


## The logo is through: the marks fade to a scar.
func settle() -> void:
	if _settle_t < 0.0:
		_settle_t = 0.0


## Jumps straight to the scar (skipped).
func finish() -> void:
	_t = 10.0
	_settle_t = SCAR_FADE
	_drops.clear()
	set_process(false)
	queue_redraw()


## Whether the marks have started (the first launch's intro played or was skipped).
func started() -> bool:
	return _t >= 0.0


func _process(delta: float) -> void:
	_t += delta
	if _settle_t >= 0.0:
		_settle_t += delta
	var sz := size
	# Spray off each tear's tip while it rips.
	for i in MARKS:
		var p := _progress(i)
		if p <= 0.0 or p >= 1.0:
			continue
		var tip := _point(i, p) * sz
		var dir := (_point(i, minf(1.0, p + 0.05)) - _point(i, p)).normalized()
		for n in 5:
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var v := (Vector2(-dir.y, dir.x) * side * _rng.randf_range(80, 420) + dir * _rng.randf_range(60, 380)) \
				* sz.y / 720.0
			var ink := _rng.randf() < 0.7
			_drops.append({"pos": tip, "vel": v, "life": _rng.randf_range(0.35, 0.8), "age": 0.0,
				"size": _rng.randf_range(2.0, 7.0) * sz.y / 720.0,
				"colour": UiStyle.INK if ink else UiStyle.PAPER})
	for d in _drops:
		d["age"] = float(d["age"]) + delta
		d["vel"] = (d["vel"] as Vector2) * exp(-3.0 * delta) + Vector2(0, 900.0 * sz.y / 720.0) * delta
		d["pos"] = (d["pos"] as Vector2) + (d["vel"] as Vector2) * delta
	_drops = _drops.filter(func(d: Dictionary) -> bool: return float(d["age"]) < float(d["life"]))
	if _settle_t > SCAR_FADE and _drops.is_empty():
		set_process(false)
	queue_redraw()


## How far tear i has ripped, 0..1.
func _progress(i: int) -> float:
	return clampf((_t - SLASH_AT[i]) / SLASH_TIME, 0.0, 1.0)


func _point(i: int, s: float) -> Vector2:
	var pts := _paths[i]
	var f := s * SEGMENTS
	var k := mini(int(f), SEGMENTS - 1)
	return pts[k].lerp(pts[k + 1], f - k)


func _draw() -> void:
	if _t < 0.0:
		return
	var sz := size
	var fade := 1.0
	if _settle_t >= 0.0:
		fade = lerpf(1.0, SCAR_ALPHA, smoothstep(0.0, SCAR_FADE, _settle_t))
	for i in MARKS:
		var p := _progress(i)
		if p <= 0.0:
			continue
		var age := _t - SLASH_AT[i] - SLASH_TIME  # seconds since it finished ripping
		var w := _widths[i] * sz.y
		# Ragged ink edges, then the cooling core.
		_wound(i, p, w * 1.3, 1.0, Color(UiStyle.INK, 0.95 * fade))
		var hot := clampf(1.0 - age / 0.35, 0.0, 1.0)
		var core := UiStyle.LACQUER.lerp(UiStyle.GOLD_LIGHT, hot)
		if _settle_t >= 0.0:
			core = core.lerp(UiStyle.LACQUER_DARK, smoothstep(0.0, SCAR_FADE, _settle_t))
		_wound(i, p, w * 0.55, 0.3, Color(core, fade))
		_wound(i, p, w * 0.16, 0.0, Color(UiStyle.CREAM, hot * fade))
		# The white-hot tip while it rips.
		if p < 1.0:
			var tip := _point(i, p) * sz
			draw_circle(tip, w * 0.9, Color(UiStyle.GOLD_LIGHT, 0.35))
			draw_circle(tip, w * 0.4, Color(1, 1, 0.92, 0.95))
	for d in _drops:
		var a := 1.0 - float(d["age"]) / float(d["life"])
		draw_circle(d["pos"], float(d["size"]), Color(d["colour"] as Color, a * fade))


## One layer of tear i, ripped to `p`: a polygon tapering to points at both
## ends, its sides roughened by `ragged` (0 smooth .. 1 very ragged).
func _wound(i: int, p: float, w: float, ragged: float, colour: Color) -> void:
	if colour.a <= 0.01 or w < 0.5:
		return
	var sz := size
	var n := maxi(2, int(ceil(p * SEGMENTS)) + 1)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var jag := _jag[i]
	for k in n:
		var s := minf(p, float(k) / SEGMENTS)
		var at := _point(i, s) * sz
		var ahead := _point(i, minf(1.0, s + 0.02)) * sz
		var behind := _point(i, maxf(0.0, s - 0.02)) * sz
		var dir := (ahead - behind).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var shape := pow(sin(PI * clampf(s, 0.0, 1.0)), 0.55)
		var kk := mini(k, SEGMENTS)
		var jl := lerpf(1.0, jag[kk * 2], ragged)
		var jr := lerpf(1.0, jag[kk * 2 + 1], ragged)
		left.append(at + nrm * w * shape * jl)
		right.append(at - nrm * w * shape * jr)
	right.reverse()
	var poly := left + right
	if poly.size() >= 3:
		draw_colored_polygon(poly, colour)
