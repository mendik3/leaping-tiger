class_name SplatCue
extends Control
## The Smash finisher (glossary: Smash), client only, look only: the smashed
## fighter's face rushes at the camera, slams flat against the "glass" with an
## ink splat and cracks, holds a beat, then slowly slides down the screen,
## smearing, and drops off the bottom. Call play(animal, colour).

const SPIRITS := "res://assets/icons/spirits/%s.svg"
const RUSH := 0.22     ## flying at the screen
const HOLD := 0.55     ## stuck, quivering
const SLIDE := 1.6     ## sliding down and off
const LIFE := RUSH + HOLD + SLIDE

var _t: float = LIFE
var _emblem: Texture2D
var _colour: Color = Color.WHITE
var _rng := RandomNumberGenerator.new()
var _drops: Array[Vector3] = []  ## splat drops: x, y offset (in face radii), size
var _cracks: Array[PackedVector2Array] = []
var _at: Vector2 = Vector2(0.5, 0.42)  ## where it hits, as a fraction of the screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func play(animal: String, colour: Color) -> void:
	_emblem = load(SPIRITS % animal) as Texture2D if ResourceLoader.exists(SPIRITS % animal) else null
	_colour = colour
	_t = 0.0
	_rng.randomize()
	_at = Vector2(_rng.randf_range(0.36, 0.64), _rng.randf_range(0.3, 0.45))
	_drops.clear()
	for i in 22:
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(0.9, 1.9)
		_drops.append(Vector3(cos(ang) * d, sin(ang) * d, _rng.randf_range(0.05, 0.2)))
	_cracks.clear()
	for i in 7:
		var line := PackedVector2Array([Vector2.ZERO])
		var ang := TAU * i / 7.0 + _rng.randf_range(-0.3, 0.3)
		var p := Vector2.ZERO
		for k in 4:
			ang += _rng.randf_range(-0.5, 0.5)
			p += Vector2(cos(ang), sin(ang)) * _rng.randf_range(0.35, 0.6)
			line.append(p)
		_cracks.append(line)
	queue_redraw()


func _process(delta: float) -> void:
	if _t < LIFE:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if _t >= LIFE:
		return
	var face_r := minf(size.x, size.y) * 0.22
	var centre := size * _at
	if _t < RUSH:
		# Rushing at the glass: small and spinning, growing fast.
		var f := _t / RUSH
		var r := face_r * lerpf(0.08, 1.15, f * f)
		_face(centre + Vector2(0, (1.0 - f) * face_r * 0.8), r, Vector2.ONE, (1.0 - f) * 9.0, 1.0)
		return
	var stuck := _t - RUSH
	var slide := maxf(0.0, stuck - HOLD)
	var sf := clampf(slide / SLIDE, 0.0, 1.0)
	# Gravity-ish slide: slow to unstick, then faster; a slight tilt as it goes.
	var drop := size.y * 0.95 * sf * sf
	var tilt := sin(sf * 2.2) * 0.25
	var fade := 1.0 - clampf((sf - 0.8) / 0.2, 0.0, 1.0)
	# The splat: an ink blot in the fighter's colour and cracks in the glass.
	var splat_a := 0.85 * (1.0 - sf * 0.7)
	for d in _drops:
		draw_circle(centre + Vector2(d.x, d.y) * face_r, d.z * face_r, Color(_colour, splat_a))
	draw_circle(centre, face_r * 1.05, Color(_colour, splat_a * 0.8))
	for line in _cracks:
		var pts := PackedVector2Array()
		for q in line:
			pts.append(centre + q * face_r * 1.6)
		draw_polyline(pts, Color(1, 1, 1, 0.75 * (1.0 - sf)), 2.5, true)
	# The smear left behind as it slides.
	if slide > 0.0:
		# A soft, wobbly ink trail: overlapping blobs that thin out upward.
		var steps := int(drop / 10.0)
		for k in steps:
			var y := drop * float(k) / maxf(1.0, float(steps))
			var w := face_r * (0.45 + 0.2 * sin(k * 0.7)) * (0.6 + 0.4 * y / maxf(1.0, drop))
			draw_circle(centre + Vector2(sin(k * 0.45) * face_r * 0.08, y), w, Color(_colour, 0.18 * fade))
	# The face itself: squashed flat on impact, wobbling, then sliding.
	var squash := 1.0
	if stuck < 0.3:
		squash = 1.0 + 0.35 * exp(-stuck * 9.0) * cos(stuck * 40.0)
	var quiver := sin(stuck * 30.0) * 0.04 * exp(-stuck * 3.0)
	var stretch := Vector2(squash * (1.0 + quiver), (2.0 - squash) * (1.0 - quiver) * (1.0 + sf * 0.25))
	_face(centre + Vector2(0, drop), face_r * 1.15, stretch, tilt, fade)


func _face(at: Vector2, r: float, stretch: Vector2, turn: float, alpha: float) -> void:
	draw_set_transform(at, turn, stretch)
	draw_circle(Vector2.ZERO, r * 0.98, Color(UiStyle.PAPER, alpha))
	if _emblem != null:
		draw_texture_rect(_emblem, Rect2(Vector2(-r, -r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
