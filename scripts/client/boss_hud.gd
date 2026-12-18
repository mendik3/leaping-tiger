class_name BossHud
extends Control
## Boss Rush on the HUD (client only, look only; ADR 0014), top centre: an ink
## brush stroke carrying the Boss's name and its health bar (cinnabar, with a
## pale trail of the damage just dealt, and a jade "STUNNED · STRIKE NOW!"
## while its guard is down), and beneath it the team Stock pool as a row of
## gold seals, greyed as they are spent. The client calls set_state() every
## frame from the snapshot's "boss" and "pool", and fit_between() to keep it
## clear of the Balance gauges on the left and the plaque on the right.

const W_MAX := 560.0
const W_MIN := 360.0
const H := 104.0

var _w := W_MAX

var _title: String = ""
var _health := 1.0      ## 0..1, shown
var _trail := 1.0       ## the bar's pale trail, catching up with _health
var _stunned := false
var _defeated := false
var _pool := 0
var _pool_max := Rules.BOSS_TEAM_STOCKS
var _hit := 0.0         ## a jolt when struck in full
var _call := "STUNNED  ·  STRIKE NOW!"  ## the opening, called out
var _phase := 0         ## the Giant AI's phase (0: a Boss without phases)
## The Marionette Nian's strings, each one's health (0..1; empty for other
## Bosses), and a flash on each as it is struck (1 .. 0).
var _strings := PackedFloat32Array()
var _string_hit := PackedFloat32Array()
const STRING_NAMES: Array[String] = ["FRONT L", "FRONT R", "HIND L", "HIND R", "HEAD"]
## The order the pips stand in, left to right: the legs either side, the head in the middle.
const STRING_ORDER: Array[int] = [2, 0, 4, 1, 3]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = Vector2(W_MIN, H)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	fit_between(0.0, 1600.0)


## Centres it in the free span of the top edge between left and right (x in
## its parent's pixels), as wide as fits (W_MIN to W_MAX); centred on the
## screen when that fits.
func fit_between(left: float, right: float) -> void:
	var gap := 12.0
	var screen := get_parent_area_size().x if is_inside_tree() else 1600.0
	var w := clampf(right - left - gap * 2.0, W_MIN, W_MAX)
	var x := screen * 0.5 - w * 0.5
	if x < left + gap or x + w > right - gap:
		x = clampf((left + right) * 0.5 - w * 0.5, left + gap, maxf(left + gap, right - gap - w))
	if is_equal_approx(x, position.x) and is_equal_approx(w, _w):
		return
	_w = w
	position = Vector2(x, 6.0)
	size = Vector2(w, H)
	queue_redraw()


## boss: the snapshot's "boss" array (Boss.to_snapshot); pool: the team's
## spare Stocks left.
func set_state(boss: Array, pool: int) -> void:
	if boss.size() < 9:
		visible = false
		return
	visible = true
	var kind := String(boss[0])
	_title = String(Rules.boss(kind).get("title", kind)).to_upper()
	var h := clampf(float(boss[7]) / maxf(float(boss[8]), 0.001), 0.0, 1.0)
	if h < _health - 0.004 and _stunned:
		_hit = 1.0
	_health = h
	var act := int(boss[5])
	if kind == "ai":
		_stunned = act == AiBoss.Act.OVERHEAT or act == AiBoss.Act.POWER_OUT
		_defeated = act == AiBoss.Act.DEFEATED or h <= 0.0
		_call = "POWER OUT  ·  STRIKE NOW!" if act == AiBoss.Act.POWER_OUT else "OVERHEATED  ·  STRIKE NOW!"
		var panic := float(boss[25]) if boss.size() > 25 else 0.0
		if panic > 0.0 and not _stunned and not _defeated:
			# Its Desperation: a countdown to its backup, its guard cracked.
			_stunned = true
			_call = "PANIC  ·  %d s TO BACKUP  ·  FINISH IT!" % ceili(panic)
		_phase = int(boss[10]) if boss.size() > 10 else 0
		_title += "  ·  RAGE" if _phase >= Rules.AI_RAGE_PHASE else "  ·  PHASE %d" % _phase
	elif kind == "octopus":
		_stunned = act == OctopusBoss.Act.STUNNED or act == OctopusBoss.Act.CLASH or act == OctopusBoss.Act.DAZED
		_defeated = act == OctopusBoss.Act.DEFEATED or h <= 0.0
		_call = "CLUB CLASH  ·  STRIKE NOW!" if act == OctopusBoss.Act.CLASH \
			else "STUNNED  ·  STRIKE NOW!"
		_phase = 0
		if boss.size() > 17 and bool(boss[17]):
			_title += "  ·  RAGE"
		elif boss.size() > 27 and bool(boss[27]):
			_title += "  ·  BACK NINE"
	elif kind == "dragon":
		_stunned = act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
		_defeated = act == DragonBoss.Act.DEFEATED or h <= 0.0
		_call = "SHE RISES  ·  GET OFF HER!" if act == DragonBoss.Act.LIFTOFF_WARN else "CRASHED  ·  RUN UP AND HIT HER HEAD!"
		_phase = 0
		if boss.size() > 17 and bool(boss[17]):
			_title += "  ·  RAGE"
	elif kind == "nian":
		_stunned = act == NianBoss.Act.FLINCH
		_defeated = act == NianBoss.Act.DEFEATED or h <= 0.0
		_call = "IT FLINCHES  ·  STRIKE NOW!"
		_phase = 0
		var hp: PackedFloat32Array = boss[13] if boss.size() > 13 and boss[13] is PackedFloat32Array else PackedFloat32Array()
		var left := 0
		for v: float in hp:
			if v > 0.0:
				left += 1
		_title += "  ·  STRINGS %d/%d" % [left, hp.size()]
		_set_strings(hp)
		if boss.size() > 12 and bool(boss[12]):
			_title += "  ·  RAGE"
	else:
		_stunned = act == BoarBoss.Act.STUNNED or act == BoarBoss.Act.CRASH
		_defeated = act == BoarBoss.Act.DEFEATED or h <= 0.0
		_call = "STUNNED  ·  STRIKE NOW!"
		_phase = 0
		if boss.size() > 17 and bool(boss[17]):
			_title += "  ·  RAGE"
	if kind != "nian":
		_strings = PackedFloat32Array()
	_pool = maxi(pool, 0)
	_pool_max = maxi(_pool_max, _pool)


## The Nian's strings' health; a pip flashes as its string loses some.
func _set_strings(hp: PackedFloat32Array) -> void:
	if _string_hit.size() != hp.size():
		_string_hit.resize(hp.size())
		_string_hit.fill(0.0)
	for k in hp.size():
		if k < _strings.size() and hp[k] < _strings[k] - 0.001:
			_string_hit[k] = 1.0
	_strings = hp.duplicate()


func _process(delta: float) -> void:
	if not visible:
		return
	_trail = move_toward(_trail, _health, delta * 0.35) if _trail > _health else _health
	_hit = maxf(0.0, _hit - delta * 4.0)
	for k in _string_hit.size():
		_string_hit[k] = maxf(0.0, _string_hit[k] - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var t := LookTime.now()
	UiStyle.draw_brush(self, Rect2(0, 0, _w, H - 30.0), UiStyle.INK_WASH)
	var display := UiStyle.display_font()
	var body := UiStyle.body_font()
	# The Boss's name, gold, over the bar.
	var ts := UiStyle.fit_size(display, _title, 20, _w - 80.0, 12)
	var tw := display.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	var title_at := Vector2((_w - tw) * 0.5, 30.0)
	draw_string_outline(display, title_at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, 6, UiStyle.INK)
	draw_string(display, title_at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, UiStyle.GOLD_LIGHT)
	# The bar.
	var jolt := Vector2(sin(t * 80.0), cos(t * 61.0)) * 4.0 * _hit
	var inset := clampf(_w * 0.1, 30.0, 60.0)
	var bar := Rect2(Vector2(inset, 40.0) + jolt, Vector2(_w - inset * 2.0, 18.0))
	draw_rect(bar.grow(3.0), Color(UiStyle.INK, 0.9))
	draw_rect(bar, Color(0.18, 0.08, 0.06, 0.95))
	var trail := bar
	trail.size.x *= _trail
	draw_rect(trail, Color(1.0, 0.92, 0.78, 0.85))
	var fill := bar
	fill.size.x *= _health
	var red := Color("c8361f")
	if _stunned:
		red = red.lerp(Color("ffd76a"), 0.35 + 0.25 * sin(t * 12.0))
	draw_rect(fill, red)
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, 5.0)), Color(1, 1, 1, 0.18))
	# Quarter ticks, so progress reads at a glance; a Boss with phases marks
	# where each begins instead (its number is in the title).
	if _phase > 0:
		for k in Rules.AI_PHASE_AT.size():
			var x := bar.position.x + bar.size.x * Rules.AI_PHASE_AT[k]
			draw_line(Vector2(x, bar.position.y - 4.0), Vector2(x, bar.end.y + 4.0), Color(UiStyle.INK, 0.9), 3.0)

	else:
		for k in range(1, 4):
			var x := bar.position.x + bar.size.x * float(k) / 4.0
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(UiStyle.INK, 0.55), 2.0)
	# The Nian's strings: a pip each under the bar, so the team can pick one.
	var below := 0.0
	if not _strings.is_empty():
		_draw_string_pips(bar, t)
		below = 13.0
	# Stunned: the opening, called out.
	if _stunned or _defeated:
		var call := "DEFEATED" if _defeated else _call
		var cs := 17
		var cw := body.get_string_size(call, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
		var at := Vector2((_w - cw) * 0.5, bar.end.y + 22.0 + below)
		var pulse := 1.0 if _defeated else 0.75 + 0.25 * sin(t * 10.0)
		draw_string_outline(body, at, call, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, 6, UiStyle.INK)
		draw_string(body, at, call, HORIZONTAL_ALIGNMENT_LEFT, -1, cs,
			Color(UiStyle.GOLD_LIGHT if _defeated else UiStyle.JADE_LIGHT, pulse))
		return
	# The team Stock pool: a seal per spare Stock.
	var label := "TEAM STOCKS"
	var ls := 14
	var lw := body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
	var r := 9.0
	var gap := 6.0
	var row := lw + 12.0 + float(_pool_max) * (r * 2.0 + gap) - gap
	var x0 := (_w - row) * 0.5
	var y := bar.end.y + 18.0 + below
	draw_string_outline(body, Vector2(x0, y + 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, 5, UiStyle.INK)
	draw_string(body, Vector2(x0, y + 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, Color(UiStyle.CREAM, 0.9))
	for i in _pool_max:
		var c := Vector2(x0 + lw + 12.0 + r + float(i) * (r * 2.0 + gap), y)
		var full := i < _pool
		draw_circle(c, r, UiStyle.INK, true, -1.0, true)
		if full:
			draw_circle(c, r - 2.5, UiStyle.GOLD_LIGHT, true, -1.0, true)
		draw_arc(c, r - 0.5, 0.0, TAU, 24, Color(UiStyle.GOLD_LIGHT if full else Color(0.55, 0.55, 0.55), 0.9), 1.6, true)
	if _pool == 0:
		var last := "LAST STAND"
		var at := Vector2(x0 + row + 12.0, y + 5.0)
		draw_string_outline(body, at, last, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, 5, UiStyle.INK)
		draw_string(body, at, last, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, UiStyle.LACQUER_HOT.lightened(0.2))


## A pip per string, legs either side and the head in the middle: a jade gauge
## of its health (amber, then red, as it wears thin) with its name on it,
## flashing and jolting when struck; a cut one dark, slashed through.
func _draw_string_pips(bar: Rect2, t: float) -> void:
	var font := UiStyle.body_font()
	var n := _strings.size()
	var gap := 6.0
	var w := (bar.size.x - gap * float(n - 1)) / float(n)
	var h := 11.0
	var y := bar.end.y + 5.0
	var flash := GameSettings.current().flash_scale()
	for slot in n:
		var k: int = STRING_ORDER[slot] if n == STRING_ORDER.size() else slot
		var hp := _strings[k]
		var hit := _string_hit[k] if k < _string_hit.size() else 0.0
		var jolt := Vector2(sin(t * 90.0 + float(k)), 0.0) * 2.0 * hit
		var r := Rect2(Vector2(bar.position.x + float(slot) * (w + gap), y) + jolt, Vector2(w, h))
		draw_rect(r.grow(2.0), Color(UiStyle.INK, 0.9))
		draw_rect(r, Color(0.06, 0.12, 0.08, 0.95))
		var label := STRING_NAMES[k] if k < STRING_NAMES.size() else str(k + 1)
		if hp <= 0.0:
			# Cut: a red slash through a dark pip.
			draw_line(r.position + Vector2(4.0, h - 2.0), r.end - Vector2(4.0, h - 2.0), Color(UiStyle.LACQUER_HOT, 0.9), 2.0)
			draw_string(font, r.position + Vector2(0.0, h - 1.5), label, HORIZONTAL_ALIGNMENT_CENTER, w, 10,
				Color(0.55, 0.55, 0.5, 0.8))
			continue
		var col := Color("3dff8c")
		if hp < 0.5:
			col = col.lerp(Color("ffb02e"), clampf((0.5 - hp) / 0.25, 0.0, 1.0))
		if hp < 0.25:
			col = col.lerp(Color("ff4a2a"), clampf((0.25 - hp) / 0.15, 0.0, 1.0))
		col = col.lerp(Color(1, 1, 1), hit * flash)
		var fill := r
		fill.size.x *= clampf(hp, 0.0, 1.0)
		draw_rect(fill, col)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 3.0)), Color(1, 1, 1, 0.25))
		var at := r.position + Vector2(0.0, h - 1.5)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, w, 10, 3, UiStyle.INK)
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, w, 10, UiStyle.CREAM)
