class_name TrailerCard
extends Control
## --trailer-card <animal | title> (dev tool for the trailer, tools/trailer/),
## recorded with Movie Maker.
##
## An animal: its "NEW CHALLENGER!" card. A white flash, an ink-dark ground
## with a red sun and gold rays, the fighter's own 3D model coming on with its
## select-screen entrance and holding its character pose (ShowcasePose), the
## banner, its name (Rules.title_of) slammed in like a seal and its quip
## (Rules.tagline_of) under it.
##
## "title": the closing title card. The main menu's ink-wash valley and the
## Leaping Tiger logo (MenuLogo, with its embers and glint) stamped in over an
## ink splash, then the trailer's two lines under it.
##
## Client only, look only. Time runs from the frames drawn (Movie Maker's
## fixed rate), so a recording is the same every time.

const LEN := 2.6  ## seconds a challenger card runs (the edit cuts it shorter)
const TITLE_LEN := 9.0
## The title card's claw marks: how many, the gap between them, how long each
## takes to rip across, and when the logo bursts through them.
const CLAWS := 4
const CLAW_GAP := 0.055
const CLAW_RIP := 0.12
const REVEAL := 0.32
const CAM_POS := Vector3(0, 1.3, -5.9)
const CAM_LOOK := Vector3(0, 0.95, 0)
const MODEL_HEIGHT := 1.92
const BASE_YAW := 0.42
## The trailer's closing lines, as the user wrote them.
const LINE_1 := "you're done for when i do my rolling panda smash attack dany"
const LINE_2 := "dont u dare steal my main"

var _what: String
var _make_model: Callable
var _t := 0.0
var _vp: SubViewport
var _view: TextureRect
var _pivot: Node3D
var _model: Node3D
var _landed := false
var _shake := 0.0
var _logo: MenuLogo
var _rng := RandomNumberGenerator.new()
var _rays: Array[Vector3] = []  ## angle, width, length share


func _init(what: String, make_model: Callable) -> void:
	_what = what
	_make_model = make_model
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	LookTime.start_movie()
	_rng.seed = 7
	for i in 26:
		_rays.append(Vector3(TAU * i / 26.0 + _rng.randf_range(-0.05, 0.05), _rng.randf_range(0.03, 0.08),
			_rng.randf_range(0.7, 1.0)))
	if _what == "title":
		_build_title()
	else:
		_build_card()


func _build_card() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(1920, 1080)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.7, 0.72)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_vp.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 180 - 38, 0)
	key.light_color = Color("fff0d8")
	key.light_energy = 1.2
	key.shadow_enabled = true
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 180 + 40, 0)
	fill.light_color = Color(0.78, 0.85, 1.0)
	fill.light_energy = 0.35
	_vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18, 20, 0)
	rim.light_color = Color("ffb070")
	rim.light_energy = 2.0
	_vp.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.h_offset = 1.3  # the fighter stands left of centre, the words on the right
	_vp.add_child(cam)
	cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_model = _make_model.call(_what, UiStyle.SLOT_COLORS[0])
	ShowcasePose.add_props(_model, _what)
	var s := clampf(MODEL_HEIGHT / maxf(0.5, float(_model.get_meta("head_top", 2.0))), 0.75, 1.45)
	_model.scale = Vector3.ONE * s
	_pivot.add_child(_model)
	_view = TextureRect.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture = _vp.get_texture()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	var fx := Control.new()  # the words, over the fighter
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.draw.connect(_draw_words.bind(fx))
	add_child(fx)


func _build_title() -> void:
	# The menu's ink-wash valley is already behind (client.gd shows it with the menu).
	_logo = MenuLogo.new(660.0)
	_logo.position = Vector2(640.0 - 330.0, 8.0)
	_logo.modulate.a = 0.0
	add_child(_logo)
	var fx := Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.draw.connect(_draw_title_words.bind(fx))
	add_child(fx)


func _process(delta: float) -> void:
	LookTime.advance(delta)
	_t += delta
	var end := TITLE_LEN if _what == "title" else LEN
	if _t >= end:
		get_tree().quit()
		return
	if _what == "title":
		_title_step()
	else:
		_card_step(delta)
	queue_redraw()
	for c in get_children():
		if c is Control:
			(c as Control).queue_redraw()


func _card_step(delta: float) -> void:
	var land := ShowcasePose.landing_at(_what)
	if not _landed and _t >= land:
		_landed = true
		_shake = 1.0 if ShowcasePose.entrance_kind(_what) == "slam" else 0.6
	_shake = maxf(0.0, _shake - delta * 3.0)
	var ent := ShowcasePose.entrance(_what, minf(_t, ShowcasePose.ENTRANCE), MODEL_HEIGHT)
	var yaw := BASE_YAW + 0.18 * sin(_t * 0.9) * smoothstep(0.6, 1.6, _t)
	_pivot.transform = Transform3D(Basis(Vector3.UP, yaw) * ent.basis, ent.origin)
	FighterAnim.reset(_model)
	ShowcasePose.idle(_model, _what, _t + 1.6)  # straight into its flourish
	var now := LookTime.now()
	for w: Dictionary in _model.get_meta("wiggles", []) as Array:
		var ph := now * float(w["speed"]) + float(w["phase"])
		var k := sin(ph) if String(w["kind"]) == "sway" else pow(maxf(0.0, sin(ph)), 16.0)
		(w["node"] as Node3D).rotation = (w["rot"] as Vector3) + (w["axis"] as Vector3) * float(w["amp"]) * k
	var face := FighterFace.of(_model)
	face.hold(_model, ShowcasePose.expression(face, _what, _t + 1.6), delta)
	_view.position = Vector2(sin(_t * 70.0), cos(_t * 53.0)) * 9.0 * _shake * _shake


## The challenger card's ground: ink, rays and the red sun behind the fighter.
func _draw() -> void:
	if _what == "title":
		_draw_title_ground()
		return
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color("17120f"))
	var sun := Vector2(vs.x * 0.36, vs.y * 0.5)
	# Gold rays turning slowly round the sun.
	var spin := _t * 0.12
	var grow := ease(clampf(_t / 0.35, 0.0, 1.0), 0.4)
	for r in _rays:
		var a := r.x + spin
		var len := vs.x * 0.9 * r.z * grow
		var p0 := sun + Vector2(cos(a - r.y), sin(a - r.y)) * len
		var p1 := sun + Vector2(cos(a + r.y), sin(a + r.y)) * len
		draw_colored_polygon(PackedVector2Array([sun, p0, p1]), Color(UiStyle.GOLD, 0.11))
	# A lacquer band across, slanted, swept in from the left.
	var band := clampf(_t / 0.22, 0.0, 1.0)
	var bx := lerpf(-vs.x, 0.0, ease(band, 0.3))
	var y0 := vs.y * 0.66
	draw_colored_polygon(PackedVector2Array([Vector2(bx, y0 + 40), Vector2(bx + vs.x * 1.2, y0 - 120),
		Vector2(bx + vs.x * 1.2, y0 + 10), Vector2(bx, y0 + 170)]), Color(UiStyle.LACQUER, 0.85))
	# The red sun, stamped in.
	var st := clampf((_t - 0.04) / 0.3, 0.0, 1.0)
	var r_sun := vs.y * 0.36 * UiStyle.slam(st) if st > 0.0 else 0.0
	if r_sun > 0.0:
		draw_circle(sun, r_sun * 1.06, Color(UiStyle.INK, 0.9))
		draw_circle(sun, r_sun, Color("d63a22"))
		draw_circle(sun + Vector2(-r_sun * 0.18, -r_sun * 0.2), r_sun * 0.62, Color(1.0, 0.5, 0.25, 0.35))
	# Ink splatter round the sun.
	if st > 0.0:
		UiStyle.draw_art(self, "splash", sun + Vector2(-r_sun * 0.9, r_sun * 0.75), Vector2.ONE * r_sun * 0.9,
			Color(UiStyle.INK, 0.85 * st), -20.0)


func _draw_words(c: Control) -> void:
	var vs := c.get_viewport_rect().size
	var col_x := vs.x * 0.7  # centre of the words' column
	# "NEW CHALLENGER!" across the top, on an ink brush stroke.
	var b := clampf((_t - 0.02) / 0.2, 0.0, 1.0)
	var bf := UiStyle.display_font()
	var banner := "NEW CHALLENGER!"
	var bs := UiStyle.fit_size(bf, banner, 58, vs.x * 0.46)
	var bw := bf.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x
	var by := 118.0
	var jitter := Vector2(sin(_t * 90.0), cos(_t * 71.0)) * 3.0 * maxf(0.0, 1.0 - _t * 3.0)
	UiStyle.draw_brush(c, Rect2(Vector2(col_x - bw * 0.5 - 60.0, by - 62.0), Vector2(bw + 120.0, 124.0)),
		Color(UiStyle.LACQUER, 0.95), ease(b, 0.4))
	var slide := (1.0 - ease(b, 0.3)) * 400.0
	var at := Vector2(col_x - bw * 0.5 + slide, by + 20.0) + jitter
	c.draw_string_outline(bf, at, banner, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, 10, Color(UiStyle.LACQUER_DARK, b))
	c.draw_string(bf, at, banner, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, Color(UiStyle.GOLD_LIGHT, b))
	# The name, slammed in like a seal.
	var name_t := clampf((_t - 0.22) / 0.22, 0.0, 1.0)
	if name_t > 0.0:
		var title := Rules.title_of(_what).to_upper()
		var ns := UiStyle.fit_size(bf, title, 86, vs.x * 0.5)
		var k := UiStyle.slam(name_t)
		c.draw_set_transform(Vector2(col_x, 290.0), deg_to_rad(-3.0), Vector2.ONE * k)
		var nw := bf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
		var np := Vector2(-nw * 0.5, ns * 0.35)
		c.draw_string_outline(bf, np + Vector2(5, 6), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, 14, Color(UiStyle.INK, 0.7 * name_t))
		c.draw_string_outline(bf, np, title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, 12, Color(UiStyle.LACQUER_DARK, name_t))
		c.draw_string(bf, np, title, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, Color(UiStyle.CREAM, name_t))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# The animal and its Archetype in small gold letters, a seal beside.
		var sub := "%s  ·  %s" % [_what.to_upper(), Rules.archetype_of(_what).to_upper()]
		var sf := UiStyle.body_font()
		var sw := sf.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var sa := clampf((_t - 0.36) / 0.2, 0.0, 1.0)
		c.draw_string(sf, Vector2(col_x - sw * 0.5, 360.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UiStyle.GOLD_LIGHT, sa))
		var glyph := String(FighterShowcase.ARCH_GLYPH.get(Rules.archetype_of(_what), "中"))
		UiStyle.draw_seal(c, Vector2(col_x - sw * 0.5 - 30.0, 352.0), 17.0 * UiStyle.slam(sa), glyph, -6.0, sa)
	# The quip, in quotes, wiping in word by word.
	var q_t := _t - 0.42
	if q_t > 0.0:
		var quip := "“%s”" % Rules.tagline_of(_what)
		var qf := UiStyle.body_font()
		var qs := 34
		var lines := _wrap(qf, quip, qs, vs.x * 0.42)
		var words_total := quip.split(" ").size()
		var shown := int(clampf(q_t / 0.5, 0.0, 1.0) * words_total + 0.999)
		var y := 430.0
		var used := 0
		for line in lines:
			var words := line.split(" ")
			var part := " ".join(words.slice(0, clampi(shown - used, 0, words.size())))
			used += words.size()
			var lw := qf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, qs).x
			var lp := Vector2(col_x - lw * 0.5, y)
			c.draw_string_outline(qf, lp, part, HORIZONTAL_ALIGNMENT_LEFT, -1, qs, 8, UiStyle.INK)
			c.draw_string(qf, lp, part, HORIZONTAL_ALIGNMENT_LEFT, -1, qs, UiStyle.CREAM)
			y += qs * 1.35
	# The white flash it opens on.
	var flash := 1.0 - clampf(_t / 0.16, 0.0, 1.0)
	if flash > 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, flash))


## Words of `text` broken into lines no wider than `width`.
func _wrap(font: Font, text: String, size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for w in text.split(" "):
		var next := w if line == "" else line + " " + w
		if line != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			out.append(line)
			line = w
		else:
			line = next
	if line != "":
		out.append(line)
	return out


# --- The title card ---------------------------------------------------------

func _title_step() -> void:
	# The logo stamps in through the claw tears, bigger than on the menu.
	var lt := _t - REVEAL
	if lt >= 0.0 and _logo.modulate.a == 0.0:
		_logo.modulate.a = 1.0
	var k := clampf(lt / 0.45, 0.0, 1.0)
	_logo.pivot_offset = _logo.size * 0.5
	_logo.scale = Vector2.ONE * (UiStyle.slam(k) if lt >= 0.0 else 2.0)
	_logo.modulate.a = clampf(lt / 0.12, 0.0, 1.0)


func _draw_title_ground() -> void:
	var vs := get_viewport_rect().size
	# A dark ink veil over the valley so the logo and lines stand out: near black
	# while the claws rip, lifting as the valley shows through the tears.
	var lift := clampf((_t - REVEAL) / 0.35, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.04, 0.03, 0.02, lerpf(0.94, 0.42, lift)))
	_draw_claws(vs)
	# The ink splash the logo lands in, spreading as it lands.
	var sp := clampf((_t - REVEAL - 0.1) / 0.35, 0.0, 1.0)
	if sp > 0.0:
		var size := Vector2(980.0, 640.0) * (0.6 + 0.4 * ease(sp, 0.3))
		UiStyle.draw_art(self, "splash", Vector2(vs.x * 0.5, 230.0), size, Color(UiStyle.INK, 0.55 * sp), 8.0)


func _draw_title_words(c: Control) -> void:
	var vs := c.get_viewport_rect().size
	var bf := UiStyle.display_font()
	# Line 1: brushed on under the logo in the brush face, its stroke painting left to right.
	var t1 := _t - 1.55
	if t1 > 0.0:
		var gf := UiStyle.glyph_font()
		var s1 := UiStyle.fit_size(gf, LINE_1, 52, vs.x * 0.86)
		var w1 := gf.get_string_size(LINE_1, HORIZONTAL_ALIGNMENT_LEFT, -1, s1).x
		var y1 := 538.0
		var paint := ease(clampf(t1 / 0.45, 0.0, 1.0), 0.4)
		UiStyle.draw_brush(c, Rect2(Vector2(vs.x * 0.5 - w1 * 0.5 - 70.0, y1 - 70.0), Vector2(w1 + 140.0, 130.0)),
			Color(UiStyle.LACQUER_DARK, 0.92), paint)
		var a1 := clampf((t1 - 0.12) / 0.3, 0.0, 1.0)
		var k := 1.0 + 0.25 * pow(1.0 - a1, 3.0)
		c.draw_set_transform(Vector2(vs.x * 0.5, y1), 0.0, Vector2.ONE * k)
		var p1 := Vector2(-w1 * 0.5, s1 * 0.33)
		c.draw_string_outline(gf, p1, LINE_1, HORIZONTAL_ALIGNMENT_LEFT, -1, s1, 10, Color(UiStyle.INK, a1))
		c.draw_string(gf, p1, LINE_1, HORIZONTAL_ALIGNMENT_LEFT, -1, s1, Color(UiStyle.CREAM, a1))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Line 2, smaller, a beat later, with a little seal.
	var t2 := _t - 2.8
	if t2 > 0.0:
		var bodyf := UiStyle.body_font()
		var s2 := 27
		var w2 := bodyf.get_string_size(LINE_2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x
		var a2 := clampf(t2 / 0.3, 0.0, 1.0)
		var y2 := 628.0 + (1.0 - ease(a2, 0.3)) * 14.0
		var p2 := Vector2(vs.x * 0.5 - w2 * 0.5 + 22.0, y2)
		c.draw_string_outline(bodyf, p2, LINE_2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2, 7, Color(UiStyle.INK, a2))
		c.draw_string(bodyf, p2, LINE_2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2, Color(UiStyle.GOLD_LIGHT, a2))
		UiStyle.draw_seal(c, Vector2(p2.x - 26.0, y2 - 9.0), 15.0 * UiStyle.slam(a2), "主", -8.0, a2)
	# The white flash as the tears burst open on the logo.
	var flash := 1.0 - clampf((_t - REVEAL) / 0.3, 0.0, 1.0)
	if _t >= REVEAL and flash > 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 0.97, 0.9, flash))


## The claw marks that open the title card: CLAWS parallel tears rip diagonally
## down across the screen one after another, a bright edge leading each, ink
## spraying off them; once the logo is in they cool to faint lacquer scars.
func _draw_claws(vs: Vector2) -> void:
	var dir := Vector2(-0.62, 1.0).normalized()  # Top right to bottom left.
	var side := Vector2(dir.y, -dir.x)
	var centre := vs * 0.5 + Vector2(40.0, -20.0)
	var length := vs.length() * 0.78
	var cool := clampf((_t - REVEAL) / 0.6, 0.0, 1.0)
	var fade := lerpf(1.0, 0.32, clampf((_t - REVEAL - 0.4) / 1.2, 0.0, 1.0))
	for i in CLAWS:
		var p := clampf((_t - CLAW_GAP * i) / CLAW_RIP, 0.0, 1.0)
		if p <= 0.0:
			continue
		var off := (float(i) - (CLAWS - 1) * 0.5) * 118.0
		var a := centre + side * off - dir * length * 0.5 + side * float(i) * 10.0
		var b := a + dir * length
		var n := 26
		var tip := ease(p, 0.35)
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var lefts: Array[Vector2] = []
		var rights: Array[Vector2] = []
		for k in n + 1:
			var u := float(k) / n * tip
			# Slightly curved, widest a third of the way down, a jag on each edge.
			var at := a.lerp(b, u) + side * sin(u * PI) * 26.0
			var w := 32.0 * pow(sin(clampf(u, 0.0, 1.0) * PI), 0.7) * (0.85 + 0.3 * float(i % 2))
			var jag := 6.0 * sin(u * 97.0 + i * 3.1)
			lefts.append(at + side * (w + jag))
			rights.append(at - side * (w - jag))
		for v in lefts:
			outer.append(v + side * 11.0)
		for k in range(n, -1, -1):
			outer.append(rights[k] - side * 11.0)
		for k in n + 1:
			inner.append(lefts[k].lerp(rights[k], 0.22))
		for k in range(n, -1, -1):
			inner.append(rights[k].lerp(lefts[k], 0.22))
		# The torn ink edge, then the glowing wound inside it.
		draw_colored_polygon(outer, Color(UiStyle.INK, 0.95 * fade))
		var hot := Color(1.0, 0.97, 0.86).lerp(UiStyle.LACQUER, cool)
		draw_colored_polygon(inner, Color(hot, fade))
		# The bright leading edge racing ahead of the tear.
		if p < 1.0:
			var head := a.lerp(b, tip) + side * sin(tip * PI) * 26.0
			draw_circle(head, 16.0, Color(1, 1, 0.92, 0.55))
			draw_circle(head, 8.0, Color(1, 1, 1, 0.95))
			draw_line(head, head - dir * 180.0, Color(1, 0.95, 0.8, 0.6), 6.0)
		# Ink and paper spray flung off the tear, drifting out as it settles.
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 + i
		var age := clampf(_t - CLAW_GAP * i, 0.0, 1.2)
		for d in 16:
			var u2 := rng.randf() * tip
			var root := a.lerp(b, u2)
			var fling := side * rng.randf_range(-1.0, 1.0) * (40.0 + 160.0 * age) + dir * rng.randf_range(-20.0, 60.0) * age
			var r := rng.randf_range(2.0, 7.0) * (1.0 - 0.5 * age)
			var paper := d % 4 == 0
			var col := Color(UiStyle.CREAM, 0.8) if paper else Color(UiStyle.INK, 0.9)
			col.a *= clampf(1.0 - age / 1.2, 0.0, 1.0)
			if col.a > 0.0:
				draw_circle(root + fling, r, col)
