class_name TwistCue
extends Control
## The announcement when a Twist starts (glossary: Twist): its title slams in
## with its own look, instead of plain text. Client only, look only.
##   peach     gold sunrays, a halo and a glowing peach; gold lettering; 仙桃
##   coconuts  a wooden sign that shakes, coconuts bouncing round it; 椰子
##   firecrackers  a string of red crackers behind the title, a fuse spark racing
##             along it and popping them one by one; red-gold lettering; 鞭炮
##   quake     stone-grey letters that shudder, cracks running out; 地震
##   gong      a bronze gong with ripples behind red lettering; 怒
##   bao       a bamboo steamer rattles, its lid pops off and steam billows
##             out across the title as an angry bun peeks up; cream lettering
##             with a brown ink edge that puffs; 包子
## Call play(kind, title).

const LIFE := 2.2
const GLYPHS := {"peach": "仙桃", "coconuts": "椰子", "firecrackers": "鞭炮", "quake": "地震", "gong": "怒", "bao": "包子"}

var _t: float = LIFE
var _kind: String = ""
var _title: String = ""
var _rng := RandomNumberGenerator.new()
var _cracks: Array[PackedVector2Array] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func play(kind: String, title: String) -> void:
	_kind = kind
	_title = title
	_t = 0.0
	_rng.randomize()
	_cracks.clear()
	for i in 9:
		var line := PackedVector2Array([Vector2.ZERO])
		var ang := TAU * i / 9.0 + _rng.randf_range(-0.25, 0.25)
		var p := Vector2.ZERO
		for k in 5:
			ang += _rng.randf_range(-0.45, 0.45)
			p += Vector2(cos(ang), sin(ang) * 0.45) * _rng.randf_range(40.0, 90.0)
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
	# In the top band, not over the fight in the middle.
	var c := Vector2(size.x * 0.5, size.y * 0.22)
	var unit := minf(size.x, size.y) * 0.7
	var fade := 1.0 - clampf((_t - (LIFE - 0.45)) / 0.45, 0.0, 1.0)
	var st := clampf(_t / 0.28, 0.0, 1.0)
	var scale_in := UiStyle.slam(st)
	match _kind:
		"peach":
			_draw_peach(c, unit, fade)
		"coconuts":
			_draw_coconuts(c, unit, fade)
		"firecrackers":
			_draw_firecrackers(c, unit, fade)
		"quake":
			_draw_quake(c, unit, fade)
		"gong":
			_draw_gong(c, unit, fade)
		"bao":
			_draw_bao(c, unit, fade)
	_draw_title(c, unit, scale_in, fade)


func _draw_title(c: Vector2, unit: float, s: float, fade: float) -> void:
	var font := UiStyle.brush_font()
	var fs := int(unit * 0.085 * s)
	var jolt := Vector2.ZERO
	var fill := Color.WHITE
	var edge := Color.BLACK
	match _kind:
		"peach":
			fill = Color("ffe27a").lerp(Color("fff7d6"), 0.5 + 0.5 * sin(_t * 9.0))
			edge = Color("8a4b00")
		"coconuts":
			fill = Color("fff1d0")
			edge = Color("4a2a12")
			jolt = Vector2(sin(_t * 40.0), 0.0) * 4.0 * maxf(0.0, 1.0 - _t)
		"quake":
			fill = Color("d9d2c4")
			edge = Color("2b2620")
			var shake := maxf(0.0, 1.2 - _t)
			jolt = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 9.0 * shake
		"firecrackers":
			fill = Color("ffd24a").lerp(Color("fff3c4"), 0.5 + 0.5 * sin(_t * 14.0))
			edge = Color("7a0d0d")
			# A little kick each time a cracker behind it pops.
			var since := fmod(_t - FC_CUE_LIT, FC_CUE_POP_EVERY)
			if _t > FC_CUE_LIT and since < 0.08:
				jolt = Vector2(0.0, -5.0 * (1.0 - since / 0.08))
		"gong":
			fill = Color("ff5a3c").lerp(Color("ffd0a0"), 0.3 + 0.3 * sin(_t * 12.0))
			edge = Color("3a0b05")
		"bao":
			fill = Color("fffaf0").lerp(Color("ffd8cc"), 0.5 + 0.5 * sin(_t * 8.0))
			edge = Color("5a2e1e")
			# The letters puff up as the steam bursts out, then settle.
			if _t > BAO_CUE_LID_OFF:
				jolt = Vector2(0.0, -absf(sin((_t - BAO_CUE_LID_OFF) * 9.0)) * 6.0 * maxf(0.0, 1.0 - (_t - BAO_CUE_LID_OFF)))
	var size_t := font.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var at := c + jolt + Vector2(-size_t.x * 0.5, fs * 0.35)
	draw_string_outline(font, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, fs / 7), Color(edge, fade))
	draw_string(font, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(fill, fade))
	# The characters underneath, in a red seal that stretches to fit them.
	if GLYPHS.has(_kind):
		_seal(c + Vector2(0, fs * 0.35 + unit * 0.085), unit * 0.045, String(GLYPHS[_kind]), fade)


## A lacquer seal sized to its characters, a little askew, clear of the title.
func _seal(centre: Vector2, glyph_size: float, glyph: String, alpha: float) -> void:
	var font := UiStyle.brush_font()
	var fs := maxi(1, int(glyph_size * 1.5))
	var ts := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := glyph_size * 0.45
	var box := Rect2(-ts.x * 0.5 - pad, -fs * 0.5 - pad, ts.x + pad * 2.0, fs + pad * 2.0)
	draw_set_transform(centre, deg_to_rad(-4.0), Vector2.ONE)
	draw_rect(box, Color(UiStyle.LACQUER, 0.95 * alpha))
	draw_rect(box.grow(-pad * 0.3), Color(UiStyle.CREAM, 0.9 * alpha), false, maxf(2.0, pad * 0.15))
	draw_string(font, Vector2(-ts.x * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.CREAM, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_peach(c: Vector2, unit: float, fade: float) -> void:
	var r := unit * 0.2
	var spin := _t * 0.6
	var grow := clampf(_t / 0.35, 0.0, 1.0)
	# Sunrays: alternating gold wedges, turning slowly.
	for i in 16:
		var a := spin + TAU * i / 16.0
		var w := 0.09
		var reach := r * (1.6 + 0.25 * sin(_t * 3.0 + i)) * grow
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a - w), sin(a - w)) * reach,
			c + Vector2(cos(a + w), sin(a + w)) * reach]), Color(1.0, 0.82, 0.3, (0.45 if i % 2 == 0 else 0.25) * fade))
	# Halo and glow.
	for k in 4:
		draw_circle(c, r * (1.0 - k * 0.18) * grow, Color(1.0, 0.9, 0.5, 0.12 * fade))
	draw_arc(c, r * 0.95 * grow, 0.0, TAU, 64, Color(1.0, 0.85, 0.35, 0.9 * fade), 4.0, true)
	# The peach itself, above the title: a blushing round fruit with a cleft and a leaf.
	var p := c + Vector2(0, -r * 0.78)
	var pr := r * 0.32 * grow * (1.0 + 0.05 * sin(_t * 8.0))
	draw_circle(p, pr, Color("ffb48a", fade))
	draw_circle(p + Vector2(pr * 0.25, pr * 0.2), pr * 0.75, Color("ff8a7a", 0.8 * fade))
	draw_circle(p + Vector2(-pr * 0.35, -pr * 0.35), pr * 0.28, Color(1, 1, 1, 0.55 * fade))
	draw_line(p + Vector2(0, -pr), p + Vector2(pr * 0.1, pr * 0.3), Color("c0584a", fade), 2.0, true)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -pr), p + Vector2(pr * 0.9, -pr * 1.45),
		p + Vector2(pr * 0.35, -pr * 0.8)]), Color("5aa84a", fade))
	# Sparkles twinkling round it.
	for i in 10:
		var a := TAU * i / 10.0 + _t * 0.8
		var d := r * (1.05 + 0.35 * sin(_t * 2.0 + i * 1.7))
		var tw := 0.5 + 0.5 * sin(_t * 9.0 + i * 2.3)
		_sparkle(c + Vector2(cos(a), sin(a) * 0.8) * d, unit * 0.012 * (0.6 + tw), Color(1.0, 0.95, 0.7, tw * fade))


func _draw_coconuts(c: Vector2, unit: float, fade: float) -> void:
	# A wooden sign behind the title.
	var w := unit * 0.84  # wide enough for "COCONUT STORM!"
	var h := unit * 0.16
	var tilt := sin(_t * 18.0) * 0.04 * maxf(0.0, 1.0 - _t)
	draw_set_transform(c, tilt, Vector2.ONE)
	var plank := StyleBoxFlat.new()
	plank.bg_color = Color("8a5a2b", 0.92 * fade)
	plank.border_color = Color("4a2a12", fade)
	plank.set_border_width_all(5)
	plank.set_corner_radius_all(14)
	draw_style_box(plank, Rect2(-w * 0.5, -h * 0.55, w, h * 1.1))
	for k in 3:
		var y := -h * 0.25 + k * h * 0.25
		draw_line(Vector2(-w * 0.45, y), Vector2(w * 0.45, y), Color("6e4420", 0.6 * fade), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Coconuts falling and bouncing round the sign.
	for i in 5:
		var x := c.x + (i - 2) * w * 0.27
		var t0 := i * 0.12
		var tt := maxf(0.0, _t - t0)
		var floor_y := c.y + h * 0.9
		var y := c.y - unit * 0.4 + 900.0 * tt * tt
		if y > floor_y:
			# A damped bounce on the sign's top edge.
			var after := tt - sqrt((floor_y - (c.y - unit * 0.4)) / 900.0)
			y = floor_y - absf(sin(after * 9.0)) * unit * 0.08 * exp(-after * 3.0)
		var cr := unit * 0.03
		var at := Vector2(x, y - h * 1.3)
		draw_circle(at, cr, Color("5a3418", fade))
		draw_circle(at + Vector2(-cr * 0.3, -cr * 0.3), cr * 0.35, Color("7d4d26", fade))
		for e in 3:
			draw_circle(at + Vector2(cos(e * 2.1) * cr * 0.35, sin(e * 2.1) * cr * 0.35 + cr * 0.2), cr * 0.09,
				Color("2a160a", fade))


func _draw_quake(c: Vector2, unit: float, fade: float) -> void:
	var grow := clampf(_t / 0.4, 0.0, 1.0)
	for line in _cracks:
		var pts := PackedVector2Array()
		var n := maxi(2, int(line.size() * grow))
		for k in n:
			pts.append(c + line[k] * (unit / 720.0))
		draw_polyline(pts, Color("1a1612", 0.85 * fade), 5.0, true)
		draw_polyline(pts, Color("c9bba3", 0.5 * fade), 1.5, true)
	# Dust puffs kicked up along the bottom.
	for i in 8:
		var x := c.x + (i - 3.5) * unit * 0.09
		var rise := _t * unit * 0.05
		draw_circle(Vector2(x, c.y + unit * 0.11 - rise), unit * (0.025 + 0.02 * _t), Color(0.75, 0.7, 0.6, 0.35 * fade))


## The cue's own firecracker string: when its spark is lit (s), and the time
## between pops as it runs along the crackers.
const FC_CUE_LIT := 0.3
const FC_CUE_POP_EVERY := 0.11
const FC_CUE_CRACKERS := 12


func _draw_firecrackers(c: Vector2, unit: float, fade: float) -> void:
	var w := unit * 0.9
	var sag := unit * 0.05
	var left := c + Vector2(-w * 0.5, -unit * 0.075)
	# The string: a cord sagging behind the title, the crackers hanging from it.
	var cord := PackedVector2Array()
	for k in 25:
		var u := k / 24.0
		cord.append(left + Vector2(w * u, sag * 4.0 * u * (1.0 - u)))
	draw_polyline(cord, Color("3a1a0a", 0.8 * fade), 3.0, true)
	var popped := int(floor((_t - FC_CUE_LIT) / FC_CUE_POP_EVERY)) if _t > FC_CUE_LIT else -1
	for i in FC_CUE_CRACKERS:
		var u := (i + 0.5) / float(FC_CUE_CRACKERS)
		var at := left + Vector2(w * u, sag * 4.0 * u * (1.0 - u))
		var cw := unit * 0.022
		var ch := unit * 0.06
		var swing := 0.12 * sin(_t * 7.0 + i * 1.3)
		if i > popped:
			# Still whole: a red tube with a gold band, hanging and swaying.
			draw_set_transform(at, swing, Vector2.ONE)
			draw_rect(Rect2(-cw * 0.5, 0.0, cw, ch), Color("d01818", fade))
			draw_rect(Rect2(-cw * 0.5, ch * 0.42, cw, ch * 0.16), Color("ffc83a", fade))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			# Popped: a starburst fading out, red paper scraps falling.
			var age := (_t - FC_CUE_LIT) - i * FC_CUE_POP_EVERY
			var k := clampf(age / 0.35, 0.0, 1.0)
			var mid := at + Vector2(0, ch * 0.5)
			for r in 8:
				var a := TAU * r / 8.0 + i
				var d := unit * (0.02 + 0.06 * ease(k, 0.4))
				draw_line(mid + Vector2(cos(a), sin(a)) * d * 0.4, mid + Vector2(cos(a), sin(a)) * d,
					Color(1.0, 0.85, 0.4, (1.0 - k) * fade), 3.0, true)
			for r in 3:
				var drop := Vector2((r - 1) * unit * 0.02, unit * 0.12 * age * age * 6.0)
				draw_rect(Rect2(mid + drop, Vector2(cw * 0.5, cw * 0.35)), Color("c41a1a", maxf(0.0, 1.0 - age) * fade))
	# The fuse spark, racing along to the next cracker.
	if popped < FC_CUE_CRACKERS - 1:
		var u := clampf((_t - FC_CUE_LIT) / (FC_CUE_POP_EVERY * FC_CUE_CRACKERS), 0.0, 1.0)
		u = (maxf(0.0, u * FC_CUE_CRACKERS - 0.5) + 0.5) / float(FC_CUE_CRACKERS) if _t > FC_CUE_LIT else 0.0
		var sp := left + Vector2(w * u, sag * 4.0 * u * (1.0 - u))
		var flick := 0.6 + 0.4 * sin(_t * 60.0)
		draw_circle(sp, unit * 0.014 * (1.0 + flick), Color(1.0, 0.7, 0.2, 0.5 * fade))
		_sparkle(sp, unit * 0.008 * (0.8 + flick), Color(1.0, 0.97, 0.75, fade))


func _draw_gong(c: Vector2, unit: float, fade: float) -> void:
	var r := unit * 0.2
	var grow := UiStyle.slam(clampf(_t / 0.3, 0.0, 1.0))
	# Ripples expanding out from the strike.
	for k in 4:
		var age := fmod(_t * 1.6 + k * 0.25, 1.0)
		draw_arc(c, r * (1.0 + age * 1.6), 0.0, TAU, 64, Color(1.0, 0.55, 0.25, (1.0 - age) * 0.6 * fade), 4.0, true)
	# The gong: a bronze disc with a raised boss and concentric hammer rings.
	var gr := r * grow
	var wob := Vector2(sin(_t * 30.0), 0) * 4.0 * maxf(0.0, 1.0 - _t)
	# Behind the title, so a little see-through: the lettering must read over it.
	draw_circle(c + wob, gr, Color("6e3a12", 0.7 * fade))
	draw_circle(c + wob, gr * 0.92, Color("b8741f", 0.6 * fade))
	for k in 3:
		draw_arc(c + wob, gr * (0.35 + k * 0.18), 0.0, TAU, 48, Color("8a4e15", 0.6 * fade), 2.0, true)
	draw_circle(c + wob, gr * 0.28, Color("d99a3a", 0.7 * fade))


## The Hot Bao cue: when the steamer's lid pops off (s), and its steam puffs.
const BAO_CUE_LID_OFF := 0.32
const BAO_CUE_PUFFS := 16


func _draw_bao(c: Vector2, unit: float, fade: float) -> void:
	var grow := UiStyle.slam(clampf(_t / 0.3, 0.0, 1.0))
	var bw := unit * 0.11 * grow          # the basket's half width
	var eh := bw * 0.28                   # the half height of its round rim, seen a little from above
	var bh := unit * 0.075 * grow         # the basket's side
	var ink := Color(UiStyle.INK, fade)
	var line := maxf(2.5, unit * 0.006)
	var since := _t - BAO_CUE_LID_OFF
	var rattle := Vector2(sin(_t * 75.0) * 3.0, 0.0) if since < 0.0 else Vector2.ZERO
	var rim := c + Vector2(0, -unit * 0.185) + rattle   # the middle of the basket's rim
	# Steam: puffs billowing up out of the basket and rolling out to both sides behind the title.
	if since > 0.0:
		for i in BAO_CUE_PUFFS:
			var age := since - float(i) * 0.05
			if age < 0.0:
				continue
			age = fmod(age, 1.0)
			var side := 1.0 if i % 2 == 0 else -1.0
			var spread := (0.25 + 0.75 * float(i % 5) / 4.0) * side
			var at := rim + Vector2(spread * unit * 0.4 * ease(age, 0.6), -unit * 0.07 * sin(age * PI) + unit * 0.09 * age)
			var pr := unit * (0.018 + 0.045 * ease(age, 0.6))
			var a := (1.0 - age) * 0.85 * fade
			draw_circle(at, pr, Color(1.0, 0.99, 0.96, a))
			draw_arc(at, pr, 0.0, TAU, 24, Color(UiStyle.INK, a * 0.3), maxf(1.5, unit * 0.004), true)
	# The opening: the dark inside of the basket.
	_ellipse(rim, bw * 0.94, eh * 0.9, Color("5a3d1c", fade))
	# An angry bun peeking up out of it once the lid is off.
	if since > 0.0:
		var peek := UiStyle.slam(clampf(since / 0.3, 0.0, 1.0))
		var bob := sin(_t * 10.0) * unit * 0.004
		var br := bw * 0.62
		var bc := rim + Vector2(0, br * 0.55 - peek * br * 0.75 + bob)
		draw_circle(bc, br, Color(1.0, 0.98, 0.93, fade))
		draw_arc(bc, br, PI, TAU, 24, ink, line, true)
		for k in 3:  # pleats to the knot
			var a := PI * (1.3 + 0.2 * k)
			draw_line(bc + Vector2(cos(a), sin(a)) * br * 0.95, bc + Vector2(0, -br * 0.75), Color(UiStyle.INK, 0.6 * fade), 2.0, true)
		var eye := br * 0.32
		for sx: float in [-1.0, 1.0]:
			draw_line(bc + Vector2(sx * eye * 1.5, -br * 0.22), bc + Vector2(sx * eye * 0.4, -br * 0.05), ink, line, true)
			draw_circle(bc + Vector2(sx * eye, br * 0.1), br * 0.08, ink)
	# The basket's front: woven bamboo, rounded at the bottom, two lashed bands, an ink outline.
	var front := PackedVector2Array()
	for k in 13:
		var a := PI * float(k) / 12.0
		front.append(rim + Vector2(cos(a) * bw, sin(a) * eh))
	for k in 13:
		var a := PI - PI * float(k) / 12.0
		front.append(rim + Vector2(cos(a) * bw, sin(a) * eh + bh))
	draw_colored_polygon(front, Color("d9b56a", fade))
	for band in 2:
		var y := bh * (0.3 + 0.45 * band)
		var pts := PackedVector2Array()
		for k in 13:
			var a := PI * float(k) / 12.0
			pts.append(rim + Vector2(cos(a) * bw, sin(a) * eh + y))
		draw_polyline(pts, Color("9c7434", fade), maxf(3.0, bh * 0.16), true)
	for k in 9:  # the weave's slats
		var a := PI * (float(k) + 0.5) / 9.0
		var x := cos(a) * bw
		var y0 := sin(a) * eh
		draw_line(rim + Vector2(x, y0 + bh * 0.05), rim + Vector2(x, y0 + bh * 0.2), Color("b48d48", 0.8 * fade), 1.5)
		draw_line(rim + Vector2(x, y0 + bh * 0.85), rim + Vector2(x, y0 + bh * 0.95), Color("b48d48", 0.8 * fade), 1.5)
	front.append(front[0])
	draw_polyline(front, ink, line, true)
	var ring := PackedVector2Array()
	for k in 33:
		var a := TAU * float(k) / 32.0
		ring.append(rim + Vector2(cos(a) * bw, sin(a) * eh))
	draw_polyline(ring, ink, line, true)
	# The lid: on and rattling, then popped off, tipping up and away.
	var lc := rim
	var spin := 0.0
	var la := 1.0
	if since > 0.0:
		lc += Vector2(unit * 0.16 * since, -unit * 0.22 * since + unit * 0.3 * since * since)
		spin = minf(since * 2.2, 0.8)
		la = clampf(1.0 - (since - 0.3) / 0.25, 0.0, 1.0)
	if la > 0.0:
		draw_set_transform(lc, spin, Vector2.ONE)
		var dome := PackedVector2Array()
		for k in 17:
			var a := PI + PI * float(k) / 16.0
			dome.append(Vector2(cos(a) * bw * 1.05, sin(a) * bw * 0.55))
		for k in 9:
			var a := PI * float(k) / 8.0
			dome.append(Vector2(cos(a) * bw * 1.05, sin(a) * eh * 0.9))
		draw_colored_polygon(dome, Color("e0bf78", la * fade))
		for k in 5:
			var x := (float(k) / 4.0 - 0.5) * bw * 1.4
			draw_line(Vector2(x, eh * 0.4), Vector2(x * 0.3, -bw * 0.5), Color("a17a38", la * fade), 1.5, true)
		draw_circle(Vector2(0, -bw * 0.55), bw * 0.08, Color("9c7434", la * fade))
		dome.append(dome[0])
		draw_polyline(dome, Color(UiStyle.INK, la * fade), line, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ellipse(at: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 32:
		var a := TAU * float(k) / 32.0
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _sparkle(at: Vector2, s: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s * 2.2), at + Vector2(s * 0.4, -s * 0.4),
		at + Vector2(s * 2.2, 0), at + Vector2(s * 0.4, s * 0.4), at + Vector2(0, s * 2.2),
		at + Vector2(-s * 0.4, s * 0.4), at + Vector2(-s * 2.2, 0), at + Vector2(-s * 0.4, -s * 0.4)]), col)
