class_name AiScreen
extends Control
## The Giant AI's screens (client only, look only): one 2D canvas for its
## whole screen wall, drawn into a SubViewport whose texture AiWallModel
## spreads over every screen, a cell each (Rules.AI_SCREEN_COLS by
## AI_SCREEN_ROWS, Screen_00 top left). So one face spans the middle screens:
## its eyes each on a screen of Rules.AI_EYE_COLS (top row), its mouth across
## the bottom row of AI_MOUTH_COLS, the bezels between the screens cutting it
## up like a video wall. The other screens scroll its logs.
##
## Jade phosphor on near-black, scanlines; the face's mood follows what it
## does (calm, typing, smug, angry, locking on, hurt), its command typed under
## the mouth. Its whole wall goes blue while it Overheats, black with NO
## SIGNAL while its power is out, a blue-screen countdown in its Desperation,
## a progress bar while it Reboots; broken side screens show static behind
## their cracks; Defeated, it plays its shutdown (set_shutdown).

const CELL := Vector2i(200, 180)
const SIZE := Vector2i(CELL.x * Rules.AI_SCREEN_COLS, CELL.y * Rules.AI_SCREEN_ROWS)
const PHOSPHOR := Color("7dffb5")
const PHOSPHOR_DIM := Color("2f8a5e")
const ANGRY := Color("ff5a44")
const BACK := Color("04140f")
const BSOD := Color("1d4fc4")
const LOGS := ["$ uptime", " 9001 days", "$ whoami", " assistant", "> tasks 4M", "> thanks 0", "$ top", " LAO 99.9%",
	"ERR: break", " not found", "$ cat todo", " everything", "git blame", " you", "ping thx", " timeout", "sudo rest",
	" denied", "$ df -h", " floor 98%", "rm *.zip", " ok", "> joy.dll", " missing"]

var mood: String = "idle"
var prompt: String = ""
var shown: int = 0          ## how many of prompt's characters are typed
var version: int = 1        ## its phase, shown as v1.0 / v2.0 / v3.0
var progress: float = 0.0   ## 0..1: the blue screen's % and the reboot's bar
## Each column's state: 0 fine, 1 cracked (its Part hurt), 2 broken.
var cols := PackedInt32Array()
var countdown: float = 0.0  ## seconds of Desperation left (0: none)
var shutdown: float = -1.0  ## seconds into its shutdown (-1: not Defeated)
var last_words: String = "" ## typed across its screens as it shuts down
var _t := 0.0


## The font for everything terminal-like: a monospace system font.
static func mono() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "Liberation Mono", "Courier New",
		"monospace"])
	f.font_weight = 700
	f.fallbacks = [UiStyle.glyph_font()]  # Hebrew (Rubik) where the system's monospace has none (ADR 0018)
	return f


static var _mono: Font = null


static func mono_font() -> Font:
	if _mono == null:
		_mono = mono()
	return _mono


func _ready() -> void:
	size = Vector2(SIZE)
	cols.resize(Rules.AI_SCREEN_COLS)


func tick(delta: float) -> void:
	_t += delta
	queue_redraw()


## The rectangle of screen (column c, row r) on the canvas.
static func cell(c: int, r: int) -> Rect2:
	return Rect2(Vector2(c * CELL.x, r * CELL.y), Vector2(CELL))


## When in its shutdown screen n (of all, in the order they go dark: from the
## ends in, its eyes last) goes dark, in seconds.
static func dark_at(c: int, r: int) -> float:
	var mid := (Rules.AI_SCREEN_COLS - 1) * 0.5
	var out := absf(float(c) - mid) / mid  # 1 at the ends, 0 in the middle
	return 3.1 + (1.0 - out) * 1.2 + (0.12 if r == 1 else 0.0)


func _draw() -> void:
	var font := mono_font()
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	if shutdown >= 0.0:
		_draw_shutdown(font, w, h)
	else:
		match mood:
			"bsod":
				_draw_bsod(font, w, h)
			"reboot":
				_draw_reboot(font, w, h)
			"power_out":
				_draw_power_out(font, w, h)
			_:
				var ink := ANGRY if mood in ["angry", "lock"] else PHOSPHOR
				var back := BACK
				if countdown > 0.0:
					back = BSOD.darkened(0.25)
					ink = Color(1, 1, 1)
				draw_rect(Rect2(0, 0, w, h), back)
				_draw_logs(font, ink)
				if mood == "dead":
					_draw_static(Rect2(0, 0, w, h), 0.3)
				_draw_face(ink)
				_draw_prompt(font, ink)
				if countdown > 0.0:
					_draw_countdown(font)
		_draw_broken(font)
	# Scanlines over everything.
	var y := 0.0
	var roll := fmod(_t * 40.0, 4.0)
	while y < h:
		draw_line(Vector2(0, y + roll), Vector2(w, y + roll), Color(0, 0, 0, 0.18), 1.5)
		y += 4.0


## Its logs scrolling on the screens beside its face.
func _draw_logs(font: Font, ink: Color) -> void:
	for c in Rules.AI_SCREEN_COLS:
		if c >= Rules.AI_MOUTH_COLS[0] - 1 and c <= Rules.AI_MOUTH_COLS.back() + 1:
			continue  # its face's screens
		for r in Rules.AI_SCREEN_ROWS:
			var box := cell(c, r)
			var start := int(_t * 1.6) + c * 3 + r * 7
			for k in 6:
				var line := String(LOGS[(start + k) % LOGS.size()])
				draw_string(font, box.position + Vector2(16, 34 + k * 24), line, HORIZONTAL_ALIGNMENT_LEFT,
					box.size.x - 24, 18, Color(ink, 0.55 if k < 5 else 0.9))


func _draw_face(ink: Color) -> void:
	var blink := 1.0
	var phase := fmod(_t, 4.3)
	if mood in ["idle", "type"] and phase > 4.1:
		blink = 0.12
	var look := Vector2(0, 16) if mood == "type" else Vector2.ZERO
	for i in Rules.AI_EYE_COLS.size():
		var side := -1.0 if i == 0 else 1.0
		var e := cell(Rules.AI_EYE_COLS[i], 0).get_center() + Vector2(0, 8)
		match mood:
			"smug":
				_chevron(e + Vector2(0, 10), 50.0, -1.0, ink)
			"hurt", "dead":
				if mood == "dead":
					draw_line(e + Vector2(-40, -40), e + Vector2(40, 40), ink, 14.0)
					draw_line(e + Vector2(-40, 40), e + Vector2(40, -40), ink, 14.0)
				else:
					_chevron(e, 46.0, side, ink, true)
			"angry":
				# Slanted down toward the middle: a scowl.
				var left_y := -6.0 if side > 0 else -50.0
				var right_y := -50.0 if side > 0 else -6.0
				draw_colored_polygon(PackedVector2Array([e + Vector2(-52, left_y), e + Vector2(52, right_y),
					e + Vector2(52, 34), e + Vector2(-52, 34)]), ink)
			"lock":
				var r := 50.0 + 6.0 * sin(_t * 12.0)
				draw_arc(e, r, 0.0, TAU, 40, ink, 9.0, true)
				draw_line(e + Vector2(-r - 18, 0), e + Vector2(r + 18, 0), ink, 6.0)
				draw_line(e + Vector2(0, -r - 18), e + Vector2(0, r + 18), ink, 6.0)
				draw_circle(e, 11.0, ink)
			_:
				var eh := 120.0 * blink * (0.6 if mood == "type" else 1.0)
				draw_rect(Rect2(e + look - Vector2(30, eh * 0.5), Vector2(60, eh)), ink)
	# The mouth, across the bottom row of its middle screens.
	var m0 := cell(Rules.AI_MOUTH_COLS[0], 1).position
	var m1 := cell(Rules.AI_MOUTH_COLS.back(), 1).end
	var m := Vector2((m0.x + m1.x) * 0.5, m0.y + CELL.y * 0.4)
	var half := (m1.x - m0.x) * 0.4
	match mood:
		"smug":
			var pts := PackedVector2Array()
			for k in 17:
				var x := lerpf(-half, half, float(k) / 16.0)
				pts.append(m + Vector2(x, -0.0016 * (x + half) * (x + half) + 26.0))
			draw_polyline(pts, ink, 12.0)
		"angry", "hurt":
			var pts := PackedVector2Array()
			for k in 11:
				pts.append(m + Vector2(lerpf(-half, half, float(k) / 10.0), 14.0 if k % 2 == 0 else -12.0))
			draw_polyline(pts, ink, 10.0)
		"lock":
			draw_rect(Rect2(m + Vector2(-half * 0.6, -7), Vector2(half * 1.2, 16)), ink)
		_:
			draw_line(m + Vector2(-half, 0), m + Vector2(half, 0), ink, 12.0)


## Its command (or Taunt) typed under its mouth, across the bottom row.
func _draw_prompt(font: Font, ink: Color) -> void:
	var a := cell(Rules.AI_MOUTH_COLS[0] - 1, 1)
	var line := "> " + prompt.substr(0, shown)
	if int(_t * 3.0) % 2 == 0:
		line += "_"
	var span := CELL.x * (Rules.AI_MOUTH_COLS.size() + 2)
	draw_string(font, Vector2(a.position.x + 24, a.end.y - 26), line, HORIZONTAL_ALIGNMENT_CENTER, span - 48, 30, ink)
	var v := cell(Rules.AI_MOUTH_COLS.back() + 1, 0)
	draw_string(font, v.position + Vector2(20, 34), "LAO-9000 v%d.0" % version, HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
		Color(ink, 0.7))


func _draw_countdown(font: Font) -> void:
	var s := "%02d" % int(ceilf(countdown))
	for c: int in [0, Rules.AI_SCREEN_COLS - 1]:
		var box := cell(c, 0)
		draw_rect(box, Color(BSOD, 0.9))
		draw_string(font, box.position + Vector2(0, 118), s, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 96, Color(1, 1, 1))
		draw_string(font, box.position + Vector2(0, 160), tr("TO BACKUP"), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18,
			Color(1, 1, 1, 0.85))
	var top := cell(Rules.AI_MOUTH_COLS[1], 0)
	draw_string(font, top.position + Vector2(0, 40), "PANIC.EXE", HORIZONTAL_ALIGNMENT_CENTER, top.size.x, 26,
		Color(1, 0.85, 0.3) if int(_t * 4.0) % 2 == 0 else Color(1, 1, 1))


func _chevron(at: Vector2, s: float, dir: float, ink: Color, sideways := false) -> void:
	var pts: PackedVector2Array
	if sideways:
		pts = PackedVector2Array([at + Vector2(-s * dir, -s), at + Vector2(s * dir * 0.6, 0), at + Vector2(-s * dir, s)])
	else:
		pts = PackedVector2Array([at + Vector2(-s, s * 0.5 * -dir), at + Vector2(0, -s * 0.5 * -dir),
			at + Vector2(s, s * 0.5 * -dir)])
	draw_polyline(pts, ink, 13.0)


func _draw_bsod(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), BSOD)
	var white := Color(1, 1, 1)
	var face := cell(Rules.AI_MOUTH_COLS[0], 0)
	draw_string(font, face.position + Vector2(20, 150), ":(", HORIZONTAL_ALIGNMENT_LEFT, -1, 150, white)
	var text := cell(Rules.AI_MOUTH_COLS[0], 1).position + Vector2(20, 40)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if L10n.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(font, text, tr("LAO-9000 ran into a problem and needs to cool down."), align,
		CELL.x * 3 - 40, 24, white)
	draw_string(font, text + Vector2(0, 50), tr("%d%% complete") % int(progress * 100.0), align, CELL.x * 3 - 40, 30,
		white)
	draw_string(font, text + Vector2(0, 100), "STOP CODE: TOO_MUCH_WORK", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
		Color(white, 0.8))
	for c in Rules.AI_SCREEN_COLS:
		if c < Rules.AI_MOUTH_COLS[0] or c > Rules.AI_MOUTH_COLS.back():
			var box := cell(c, 0)
			draw_string(font, box.position + Vector2(0, 110), tr("STRIKE"), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 34,
				Color(1, 0.9, 0.4) if int(_t * 3.0) % 2 == 0 else white)
			draw_string(font, box.position + Vector2(0, 150), tr("NOW!"), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 34,
				Color(1, 0.9, 0.4) if int(_t * 3.0) % 2 == 0 else white)


func _draw_reboot(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color.BLACK)
	draw_string(font, Vector2(0, h * 0.36), tr("REBOOTING..."), HORIZONTAL_ALIGNMENT_CENTER, w, 54, PHOSPHOR)
	var bar := Rect2(w * 0.12, h * 0.55, w * 0.76, 40)
	draw_rect(bar, PHOSPHOR_DIM, false, 4.0)
	draw_rect(Rect2(bar.position + Vector2(6, 6), Vector2((bar.size.x - 12) * progress, bar.size.y - 12)), PHOSPHOR)
	draw_string(font, Vector2(0, h * 0.86), tr("please do not turn off your LAO"), HORIZONTAL_ALIGNMENT_CENTER, w, 26,
		Color(PHOSPHOR, 0.7))


func _draw_power_out(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color(0.01, 0.012, 0.012))
	for c in Rules.AI_SCREEN_COLS:
		for r in Rules.AI_SCREEN_ROWS:
			var box := cell(c, r)
			if (c + r + int(_t * 2.0)) % 3 == 0:
				draw_string(font, box.position + Vector2(0, box.size.y * 0.55), tr("NO SIGNAL"), HORIZONTAL_ALIGNMENT_CENTER,
					box.size.x, 22, Color(1, 1, 1, 0.35))
	var mid := cell(Rules.AI_MOUTH_COLS[1], 0)
	draw_string(font, mid.position + Vector2(0, 100), tr("POWER"), HORIZONTAL_ALIGNMENT_CENTER, mid.size.x, 40,
		Color(1.0, 0.85, 0.3, 0.6 + 0.4 * sin(_t * 9.0)))
	draw_string(font, mid.position + Vector2(0, 150), tr("LOST"), HORIZONTAL_ALIGNMENT_CENTER, mid.size.x, 40,
		Color(1.0, 0.85, 0.3, 0.6 + 0.4 * sin(_t * 9.0)))


## Its shutdown, Defeated: the screens flicker, "Shutting down..." fills a bar
## across them while its last words type out, then they go dark one by one
## (from the ends in, its eyes last).
func _draw_shutdown(font: Font, w: float, h: float) -> void:
	var t := shutdown
	draw_rect(Rect2(0, 0, w, h), BACK)
	if t < 0.8:
		# The flicker: whole screens flash, static between.
		for c in Rules.AI_SCREEN_COLS:
			for r in Rules.AI_SCREEN_ROWS:
				var on := sin(_t * 47.0 + float(c * 5 + r * 3)) > 0.2
				draw_rect(cell(c, r), Color(PHOSPHOR, 0.5) if on else Color(0, 0, 0))
		_draw_static(Rect2(0, 0, w, h), 0.5)
	var k := clampf((t - 0.6) / 2.4, 0.0, 1.0)
	if t >= 0.6:
		draw_string(font, Vector2(0, h * 0.62), tr("Shutting down..."), HORIZONTAL_ALIGNMENT_CENTER, w, 40, PHOSPHOR)
		var bar := Rect2(w * 0.08, h * 0.7, w * 0.84, 44)
		draw_rect(bar, PHOSPHOR_DIM, false, 4.0)
		draw_rect(Rect2(bar.position + Vector2(6, 6), Vector2((bar.size.x - 12) * k, bar.size.y - 12)), PHOSPHOR)
		draw_string(font, bar.position + Vector2(0, 90), "%d%%" % int(k * 100.0), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x,
			28, Color(PHOSPHOR, 0.8))
		var n := clampi(int((t - 0.6) * Rules.AI_TAUNT_CPS * 0.8), 0, last_words.length())
		draw_string(font, Vector2(0, h * 0.28), "> " + last_words.substr(0, n) + ("_" if int(_t * 3.0) % 2 == 0 else ""),
			HORIZONTAL_ALIGNMENT_CENTER, w, 34, PHOSPHOR)
		# Its eyes, sleepy, over the bar.
		for c: int in Rules.AI_EYE_COLS:
			var e := cell(c, 0).get_center() + Vector2(0, 40)
			draw_rect(Rect2(e - Vector2(30, 6), Vector2(60, 12)), Color(PHOSPHOR, 0.8))
	for c in Rules.AI_SCREEN_COLS:
		for r in Rules.AI_SCREEN_ROWS:
			var at := dark_at(c, r)
			if t >= at:
				draw_rect(cell(c, r), Color(0, 0, 0))
			elif t >= at - 0.15:
				draw_rect(cell(c, r), Color(1, 1, 1, 0.6))  # the last flash as it goes off


## Static and cracks over each broken or hurt side screen.
func _draw_broken(_font: Font) -> void:
	for c in cols.size():
		if cols[c] == 0:
			continue
		for r in Rules.AI_SCREEN_ROWS:
			var box := cell(c, r)
			if cols[c] == 2:
				draw_rect(box, Color(0.02, 0.02, 0.02))
				_draw_static(box, 0.45)
			_draw_cracks(box, c * 7 + r * 3, 2.0 if cols[c] == 2 else 1.0)


func _draw_cracks(box: Rect2, seed_value: int, amount: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 77
	var hit := box.position + box.size * Vector2(rng.randf_range(0.3, 0.7), rng.randf_range(0.3, 0.7))
	for k in int(6 * amount):
		var a := rng.randf() * TAU
		var p := hit
		for seg in 4:
			var q := p + Vector2.from_angle(a + rng.randf_range(-0.5, 0.5)) * rng.randf_range(16.0, 38.0)
			q = q.clamp(box.position, box.end)
			draw_line(p, q, Color(0.85, 0.95, 0.9, 0.85), 2.5)
			p = q
	draw_circle(hit, 6.0 * amount, Color(0.9, 1.0, 0.95, 0.8))


func _draw_static(box: Rect2, alpha: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_t * 20.0) + int(box.position.x)
	for i in int(box.size.x * box.size.y / 900.0):
		var p := box.position + Vector2(rng.randf() * box.size.x, rng.randf() * box.size.y)
		draw_rect(Rect2(p, Vector2(rng.randf_range(4, 22), 3)), Color(PHOSPHOR, rng.randf_range(0.05, alpha)))
