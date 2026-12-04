class_name ParryCue
extends Control
## The on-screen cue for a successful Parry, instead of a plain word: a burst
## of gold rays, a black ink brush slash torn across the screen, and a red seal
## stamp (the character 格, "to parry") that slams down, with a small
## brushed caption under it. Client only, look only. Call play().

const LIFE := 0.95
const SEAL_GLYPH := "格"

var _t: float = LIFE   ## seconds since the cue started; >= LIFE = hidden
var _yours: bool = false
var _splat: Array[Vector3] = []  ## splatter dots: offset along the slash, side offset, radius
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()


## yours: the local player made the parry (a bigger, longer cue).
func play(yours: bool) -> void:
	_t = 0.0
	_yours = yours
	_splat.clear()
	for i in 14:
		_splat.append(Vector3(_rng.randf(), _rng.randf_range(-1, 1), _rng.randf_range(2.0, 9.0)))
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
	var scale_all := 1.0 if _yours else 0.75
	var centre := Vector2(sz.x * 0.5, sz.y * 0.38)
	var unit := minf(sz.x, sz.y) * scale_all
	var fade := 1.0 - clampf((_t - 0.6) / (LIFE - 0.6), 0.0, 1.0)

	# 1. Gold rays bursting outward (first 0.35 s).
	var burst := clampf(_t / 0.35, 0.0, 1.0)
	if burst < 1.0:
		var rays := 18
		for i in rays:
			var ang := TAU * float(i) / rays + 0.17
			var d := Vector2(cos(ang), sin(ang))
			var r0 := unit * (0.08 + 0.25 * ease(burst, 0.4))
			var r1 := r0 + unit * 0.22 * (1.0 - burst)
			var side := d.orthogonal() * unit * 0.012 * (1.0 - burst)
			draw_colored_polygon(PackedVector2Array([centre + d * r0 - side, centre + d * r1, centre + d * r0 + side]),
				Color(1.0, 0.82, 0.32, 0.9 * (1.0 - burst)))

	# 2. The ink slash: drawn in over 0.09 s, a tapered stroke with splatter.
	var draw_in := clampf(_t / 0.09, 0.0, 1.0)
	var a := centre + Vector2(-unit * 0.55, unit * 0.16)
	var b := centre + Vector2(unit * 0.55, -unit * 0.14)
	var along := (b - a)
	var n := along.normalized().orthogonal()
	var steps := 20
	var thick := unit * 0.045
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in steps + 1:
		var s := float(i) / steps * draw_in
		# Thick in the middle, a sharp start and a dry, ragged tail.
		var w := maxf(1.0, thick * sin(PI * clampf(s * 1.05, 0.0, 0.97)) * (1.0 + 0.15 * sin(s * 37.0)))
		var p := a + along * s
		upper.append(p + n * w)
		lower.append(p - n * w * 0.7)
	# Skip a frame whose stroke is still too thin to be a polygon.
	var stroke := upper.duplicate()
	lower.reverse()
	stroke.append_array(lower)
	if not Geometry2D.triangulate_polygon(stroke).is_empty():
		draw_colored_polygon(stroke, Color(UiStyle.INK, 0.92 * fade))
	for d in _splat:
		if d.x > draw_in:
			continue
		var at := a + along * d.x + n * d.y * thick * 2.2
		draw_circle(at, d.z * scale_all, Color(UiStyle.INK, 0.85 * fade))

	# 3. The red seal slams down at 0.06 s with an overshoot, slightly turned.
	var st := clampf((_t - 0.06) / 0.14, 0.0, 1.0)
	if _t >= 0.06:
		var slam := 1.0 + 1.3 * pow(1.0 - st, 3.0) - 0.12 * sin(st * PI) * (1.0 - st)
		var half := unit * 0.085 * slam
		var seal_centre := centre + Vector2(unit * 0.02, -unit * 0.01)
		draw_set_transform(seal_centre, deg_to_rad(-7.0), Vector2.ONE)
		var alpha := fade * clampf(st * 3.0, 0.0, 1.0)
		var seal := Rect2(-half, -half, half * 2.0, half * 2.0)
		draw_rect(seal, Color(UiStyle.LACQUER, 0.95 * alpha))
		draw_rect(seal.grow(-half * 0.1), Color(UiStyle.CREAM, 0.9 * alpha), false, maxf(2.0, half * 0.06))
		var font := UiStyle.brush_font()
		var fs := int(half * 1.35)
		var glyph := font.get_string_size(SEAL_GLYPH, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(-glyph.x * 0.5, fs * 0.36), SEAL_GLYPH, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(UiStyle.CREAM, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# A small brushed caption under the seal.
		var cap := "PARRY"
		var cs := int(unit * 0.038)
		var cap_size := font.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs)
		var cap_at := seal_centre + Vector2(-cap_size.x * 0.5, half * 1.3 + cs * 1.1)
		draw_string_outline(font, cap_at, cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, 6, Color(UiStyle.CREAM, alpha))
		draw_string(font, cap_at, cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(UiStyle.INK, alpha))
