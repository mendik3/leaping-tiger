class_name AiScreen
extends Control
## The Giant AI's face (client only, look only): what its monitor shows,
## drawn in 2D into a SubViewport that AiBossModel puts on the screen. Jade
## phosphor on near-black, scanlines, a face whose mood follows what it does
## (calm, typing, smug, angry, locking on, hurt), its command typed at the
## bottom, a blue screen while it Overheats, a progress bar while it Reboots,
## static once Defeated.

const SIZE := Vector2i(512, 320)
const PHOSPHOR := Color("7dffb5")
const PHOSPHOR_DIM := Color("2f8a5e")
const ANGRY := Color("ff5a44")
const BACK := Color("04140f")
const BSOD := Color("1d4fc4")

var mood: String = "idle"
var prompt: String = ""
var shown: int = 0          ## how many of prompt's characters are typed
var version: int = 1        ## its phase, shown as v1.0 / v2.0 / v3.0
var progress: float = 0.0   ## 0..1: the blue screen's % and the reboot's bar
var _t := 0.0


## The font for everything terminal-like: a monospace system font.
static func mono() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "Liberation Mono", "Courier New",
		"monospace"])
	f.font_weight = 700
	return f


static var _mono: Font = null


static func mono_font() -> Font:
	if _mono == null:
		_mono = mono()
	return _mono


func _ready() -> void:
	size = Vector2(SIZE)


func tick(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var font := mono_font()
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	match mood:
		"bsod":
			_draw_bsod(font, w, h)
		"reboot":
			_draw_reboot(font, w, h)
		_:
			var ink := ANGRY if mood in ["angry", "lock"] else PHOSPHOR
			draw_rect(Rect2(0, 0, w, h), BACK)
			if mood == "dead":
				_draw_static(w, h)
			_draw_face(ink, w, h)
			# The prompt it is typing.
			var line := "> " + prompt.substr(0, shown)
			if int(_t * 3.0) % 2 == 0:
				line += "_"
			draw_string(font, Vector2(22, h - 26), line, HORIZONTAL_ALIGNMENT_LEFT, w - 44, 28, ink)
			draw_string(font, Vector2(w - 86, 34), "v%d.0" % version, HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
				Color(ink, 0.6))
	# Scanlines over everything.
	var y := 0.0
	var roll := fmod(_t * 40.0, 4.0)
	while y < h:
		draw_line(Vector2(0, y + roll), Vector2(w, y + roll), Color(0, 0, 0, 0.18), 1.5)
		y += 4.0


func _draw_face(ink: Color, w: float, h: float) -> void:
	var c := Vector2(w * 0.5, h * 0.42)
	var eye_dx := 92.0
	var blink := 1.0
	var phase := fmod(_t, 4.3)
	if mood in ["idle", "type"] and phase > 4.1:
		blink = 0.12
	for side: float in [-1.0, 1.0]:
		var e := c + Vector2(side * eye_dx, 0)
		match mood:
			"smug":
				_chevron(e + Vector2(0, 6), 34.0, -1.0, ink)
			"hurt", "dead":
				if mood == "dead":
					draw_line(e + Vector2(-26, -26), e + Vector2(26, 26), ink, 9.0)
					draw_line(e + Vector2(-26, 26), e + Vector2(26, -26), ink, 9.0)
				else:
					_chevron(e, 30.0, side, ink, true)
			"angry":
				# Slanted down toward the middle: a scowl.
				var left_y := -4.0 if side > 0 else -32.0
				var right_y := -32.0 if side > 0 else -4.0
				draw_colored_polygon(PackedVector2Array([e + Vector2(-34, left_y), e + Vector2(34, right_y),
					e + Vector2(34, 22), e + Vector2(-34, 22)]), ink)
			"lock":
				var r := 34.0 + 4.0 * sin(_t * 12.0)
				draw_arc(e, r, 0.0, TAU, 32, ink, 6.0, true)
				draw_line(e + Vector2(-r - 12, 0), e + Vector2(r + 12, 0), ink, 4.0)
				draw_line(e + Vector2(0, -r - 12), e + Vector2(0, r + 12), ink, 4.0)
				draw_circle(e, 7.0, ink)
			_:
				var look := Vector2(0, 14) if mood == "type" else Vector2.ZERO
				var eh := 74.0 * blink * (0.6 if mood == "type" else 1.0)
				draw_rect(Rect2(e + look - Vector2(20, eh * 0.5), Vector2(40, eh)), ink)
	# The mouth.
	var m := c + Vector2(0, 96)
	match mood:
		"smug":
			var pts := PackedVector2Array()
			for k in 13:
				var x := lerpf(-70.0, 70.0, float(k) / 12.0)
				pts.append(m + Vector2(x, -0.004 * (x + 70.0) * (x + 70.0) * 0.5 + 10.0))
			draw_polyline(pts, ink, 7.0)
		"angry", "hurt":
			var pts := PackedVector2Array()
			for k in 9:
				pts.append(m + Vector2(lerpf(-70.0, 70.0, float(k) / 8.0), 10.0 if k % 2 == 0 else -6.0))
			draw_polyline(pts, ink, 6.0)
		"lock":
			draw_rect(Rect2(m + Vector2(-50, -4), Vector2(100, 10)), ink)
		_:
			draw_line(m + Vector2(-60, 0), m + Vector2(60, 0), ink, 7.0)


func _chevron(at: Vector2, s: float, dir: float, ink: Color, sideways := false) -> void:
	var pts: PackedVector2Array
	if sideways:
		pts = PackedVector2Array([at + Vector2(-s * dir, -s), at + Vector2(s * dir * 0.6, 0), at + Vector2(-s * dir, s)])
	else:
		pts = PackedVector2Array([at + Vector2(-s, s * 0.5 * -dir), at + Vector2(0, -s * 0.5 * -dir),
			at + Vector2(s, s * 0.5 * -dir)])
	draw_polyline(pts, ink, 9.0)


func _draw_bsod(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), BSOD)
	var white := Color(1, 1, 1)
	draw_string(font, Vector2(26, 118), ":(", HORIZONTAL_ALIGNMENT_LEFT, -1, 110, white)
	draw_string(font, Vector2(26, 170), "LAO-9000 ran into a problem", HORIZONTAL_ALIGNMENT_LEFT, w - 40, 26, white)
	draw_string(font, Vector2(26, 200), "and needs to cool down.", HORIZONTAL_ALIGNMENT_LEFT, w - 40, 26, white)
	draw_string(font, Vector2(26, 250), "%d%% complete" % int(progress * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, white)
	draw_string(font, Vector2(26, 292), "STOP CODE: TOO_MUCH_WORK", HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
		Color(white, 0.8))


func _draw_reboot(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color.BLACK)
	draw_string(font, Vector2(0, h * 0.42), "REBOOTING...", HORIZONTAL_ALIGNMENT_CENTER, w, 34, PHOSPHOR)
	var bar := Rect2(w * 0.15, h * 0.55, w * 0.7, 26)
	draw_rect(bar, PHOSPHOR_DIM, false, 3.0)
	draw_rect(Rect2(bar.position + Vector2(4, 4), Vector2((bar.size.x - 8) * progress, bar.size.y - 8)), PHOSPHOR)
	draw_string(font, Vector2(0, h * 0.78), "please do not turn off your LAO", HORIZONTAL_ALIGNMENT_CENTER, w, 18,
		Color(PHOSPHOR, 0.7))


func _draw_static(w: float, h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_t * 20.0)
	for i in 260:
		var p := Vector2(rng.randf() * w, rng.randf() * h)
		draw_rect(Rect2(p, Vector2(rng.randf_range(4, 22), 3)), Color(PHOSPHOR, rng.randf_range(0.05, 0.3)))
