class_name HajimeCue
extends Control
## The on-screen cue when a Round begins, with the gong and the referee's
## "Hajime!" (begin): bamboo shoots up on both sides, an ink brush circle
## (ensō) is painted round the middle, gold gong ripples spread out, and a red
## seal with 始 ("begin") stamps down over a brushed "HAJIME!". Client only,
## look only. Call play().

const LIFE := 1.7
const SEAL_GLYPH := "始"
const STALKS := 4  ## per side

var _t: float = LIFE  ## seconds since the cue started; >= LIFE = hidden
var _stalks: Array[Vector4] = []  ## x share of width, height share, width px, sway phase


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for side in 2:
		for k in STALKS:
			var x := 0.03 + 0.045 * k + rng.randf_range(-0.01, 0.01)
			_stalks.append(Vector4(x if side == 0 else 1.0 - x, rng.randf_range(0.7, 1.0),
				rng.randf_range(10.0, 16.0), rng.randf() * TAU))


func play() -> void:
	_t = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _t >= LIFE:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if _t >= LIFE or size.x < 1.0 or size.y < 1.0:
		return
	var sz := size
	# In the top band, not over the fight in the middle.
	var unit := minf(sz.x, sz.y) * 0.62
	var centre := Vector2(sz.x * 0.5, sz.y * 0.2)
	var fade := 1.0 - clampf((_t - 1.2) / (LIFE - 1.2), 0.0, 1.0)

	# 1. Bamboo shoots up from the bottom on both sides, then sways.
	var grow := ease(clampf(_t / 0.35, 0.0, 1.0), 0.3)
	for i in _stalks.size():
		var s := _stalks[i]
		var left := s.x < 0.5
		var stagger := clampf(grow * 1.25 - 0.06 * float(i % STALKS), 0.0, 1.0)
		var sway := sin(_t * 3.0 + s.w) * 6.0 * stagger
		var colour := Color("1d4a36").lerp(Color("3b7a55"), float(i % STALKS) / STALKS)
		_bamboo(Vector2(s.x * sz.x + sway, sz.y + 4.0), sz.y * s.y * stagger, s.z, Color(colour, fade), left)

	# 2. Gold gong ripples spreading from the middle.
	for r in 3:
		var rt := clampf((_t - 0.12 * r) / 0.9, 0.0, 1.0)
		if rt <= 0.0 or rt >= 1.0:
			continue
		draw_arc(centre, unit * (0.05 + 0.42 * ease(rt, 0.4)), 0.0, TAU, 96,
			Color(UiStyle.GOLD, 0.7 * (1.0 - rt) * fade), maxf(1.0, unit * 0.012 * (1.0 - rt)), true)

	# 3. The ensō: one brush circle painted clockwise, thick then dry, with a gap.
	var paint := ease(clampf((_t - 0.05) / 0.4, 0.0, 1.0), 0.6)
	if paint > 0.0:
		var radius := unit * 0.17
		var start := deg_to_rad(-60.0)
		var sweep := deg_to_rad(330.0) * paint
		var steps := 64
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for k in steps + 1:
			var f := float(k) / steps
			var ang := start + sweep * f
			# Heavy where the brush lands, thinning to a dry tail.
			var w := unit * 0.022 * (1.0 - 0.75 * f) * (1.0 + 0.12 * sin(f * 41.0)) + 1.0
			var d := Vector2(cos(ang), sin(ang))
			outer.append(centre + d * (radius + w))
			inner.append(centre + d * (radius - w * 0.8))
		inner.reverse()
		var ring := outer.duplicate()
		ring.append_array(inner)
		if not Geometry2D.triangulate_polygon(ring).is_empty():
			draw_colored_polygon(ring, Color(UiStyle.INK, 0.9 * fade))

	# 4. The seal slams down inside the circle, and the call is written under it.
	if _t >= 0.18:
		var st := clampf((_t - 0.18) / 0.16, 0.0, 1.0)
		var alpha := fade * clampf(st * 3.0, 0.0, 1.0)
		UiStyle.draw_seal(self, centre, unit * 0.09 * UiStyle.slam(st), SEAL_GLYPH, -5.0, alpha)
		var font := UiStyle.brush_font()
		var fs := int(unit * 0.085)
		var text := "HAJIME!"
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var rise := (1.0 - ease(st, 0.3)) * unit * 0.04
		var at := centre + Vector2(-tw.x * 0.5, unit * 0.17 + fs * 1.05 + rise)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.16), Color(UiStyle.INK, alpha))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.CREAM, alpha))


## One stalk of the given height: segments with dark nodes and leaf sprays
## leaning toward the middle of the screen.
func _bamboo(foot: Vector2, height: float, width: float, colour: Color, left: bool) -> void:
	if height < 2.0:
		return
	var segs := 6
	var lean := 0.05 if left else -0.05
	var inward := 1.0 if left else -1.0
	for k in segs:
		var y0 := foot.y - height * float(k) / segs
		var y1 := foot.y - height * float(k + 1) / segs
		var x0 := foot.x + lean * (foot.y - y0)
		var x1 := foot.x + lean * (foot.y - y1)
		draw_colored_polygon(PackedVector2Array([Vector2(x0 - width * 0.5, y0), Vector2(x0 + width * 0.5, y0),
			Vector2(x1 + width * 0.45, y1 + 2.0), Vector2(x1 - width * 0.45, y1 + 2.0)]), colour)
		draw_line(Vector2(x1 - width * 0.6, y1 + 2.0), Vector2(x1 + width * 0.6, y1 + 2.0), colour.darkened(0.45), 3.0)
		if k >= 2 and k % 2 == 0:
			for leaf in 3:
				var tip := Vector2(x1 + inward * (38.0 + 14.0 * leaf), y1 + 14.0 + 11.0 * leaf)
				var mid := Vector2(x1, y1 + 3.0)
				var n := (tip - mid).normalized().orthogonal() * 5.0
				draw_colored_polygon(PackedVector2Array([mid, (mid + tip) * 0.5 + n, tip, (mid + tip) * 0.5 - n]),
					colour.lightened(0.12))
