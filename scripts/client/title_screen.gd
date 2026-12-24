class_name TitleScreen
extends Control
## The title screen, over the ink-wash valley (InkBackdrop): the Leaping Tiger
## logo inks itself in with broad brush strokes and its colour bleeds out from
## the red sun, ink silhouettes of fighters spar on the slopes below
## (TitleVignette), mist drifts across, paper lanterns sway at the top and
## "Press any key" breathes at the foot. Any key, click or pad button goes on
## to the main menu; pressed during the entrance, it finishes the entrance
## first. Client only, look only.
##
## The first time it shows in a run, the entrance is the claw slash instead:
## out of the dark, four claw tears rip down across the screen (ClawSlash,
## with the "title_claw" rip and drum-and-gong), the screen jolts, and on the
## drum the logo bursts through in full colour; the marks fade to a faint scar
## behind it. Coming back to the title later, the logo inks itself in.

signal proceed

const PAINT_TIME := 2.3
const COLOUR_TIME := 1.5
const PROMPT_AT := 3.6  ## seconds until "Press any key" comes up (the ink entrance)
## The claw entrance: a moment of dark, the tears, then the drum and the logo.
const CLAW_START := 0.3  ## seconds of dark before the first tear
const CLAW_BOOM := CLAW_START + 0.32  ## the drum (title_claw's boom): the logo bursts through
const CLAW_PROMPT_AT := CLAW_BOOM + 1.5
const VEIL_FADE := 0.55  ## seconds the dark takes to lift after the drum
const MIST_PUFFS := 16
## Hanging lanterns: x (share of width), cord length (share of height), size.
const LANTERNS: Array[Vector3] = [Vector3(0.07, 0.15, 1.0), Vector3(0.15, 0.07, 0.75), Vector3(0.88, 0.11, 0.9),
	Vector3(0.95, 0.19, 0.7)]

var logo: MenuLogo
var vignette: TitleVignette
var accept_input := true  ## off for --ui-tour, so a stray key cannot cut the entrance short

var _t: float = 0.0
var _ready_to_go := false  ## the entrance is done (or skipped)
var _intro: Tween
var _puffs: Array[Vector4] = []  ## x, y (0..1), width share, speed
var _soft := GradientTexture2D.new()
var _glow := GradientTexture2D.new()
var _prompt: Control
var _fg: Control  ## mist and lanterns, drawn over the silhouettes
var _rng := RandomNumberGenerator.new()
var _claw: ClawSlash
var _veil: ColorRect  ## the dark the claws rip through
var _flash: ColorRect
var _clawing := false  ## this entrance is the claw slash
var _boomed := false
var _prompt_at := PROMPT_AT
static var _claw_done := false  ## the claw entrance plays once per run


func _init(make_model: Callable) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette = TitleVignette.new()
	vignette.setup(make_model)


func _ready() -> void:
	_rng.seed = 23
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	_soft.gradient = g
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(0.5, 0.0)
	_soft.width = 64
	_soft.height = 64
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 1.0])
	gg.colors = PackedColorArray([Color(1.0, 0.75, 0.4, 0.55), Color(1.0, 0.55, 0.25, 0.0)])
	_glow.gradient = gg
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(0.5, 0.0)
	_glow.width = 64
	_glow.height = 64
	for i in MIST_PUFFS:
		_puffs.append(Vector4(_rng.randf(), _rng.randf_range(0.66, 0.98), _rng.randf_range(0.18, 0.4),
			_rng.randf_range(0.004, 0.012) * (1.0 if i % 2 == 0 else -1.0)))
	var vignette_edges := MenuVignette.new()
	vignette_edges.pool_at = Vector2(0.5, 0.42)
	add_child(vignette_edges)
	add_child(vignette)
	_fg = Control.new()
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fg.draw.connect(_draw_fg)
	add_child(_fg)
	_veil = ColorRect.new()
	_veil.color = Color(UiStyle.INK, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	_claw = ClawSlash.new()
	add_child(_claw)
	logo = MenuLogo.new(760)
	logo.set_anchors_preset(Control.PRESET_CENTER)
	add_child(logo)
	_prompt = Control.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt.draw.connect(_draw_prompt)
	add_child(_prompt)
	_flash = ColorRect.new()
	_flash.color = Color(1, 0.95, 0.82, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	# The logo fills about two thirds of the height, a little above the middle.
	var w := minf(size.x * 0.62, size.y * 0.62 * 1100.0 / 660.0)
	logo.custom_minimum_size = Vector2(w, w * 660.0 / 1100.0)
	logo.size = logo.custom_minimum_size
	logo.position = Vector2((size.x - w) * 0.5, size.y * 0.41 - logo.size.y * 0.5)


## Starts the entrance from the beginning.
func play() -> void:
	_t = 0.0
	_ready_to_go = false
	vignette.fade = 0.0
	vignette.set_active(true)
	if _intro != null:
		_intro.kill()
	_clawing = not _claw_done
	_claw_done = true
	_boomed = false
	if _clawing:
		_prompt_at = CLAW_PROMPT_AT
		_veil.color.a = 0.93
		logo.modulate.a = 0.0
		logo.finish_intro()
		_intro = create_tween()
		_intro.tween_interval(CLAW_START)
		_intro.tween_callback(func() -> void:
			_claw.start()
			MenuKit.sound_named("title_claw", -2.0))
	else:
		_prompt_at = PROMPT_AT
		_veil.color.a = 0.0
		logo.modulate.a = 1.0
		_intro = logo.ink_intro(PAINT_TIME, COLOUR_TIME)
		MenuKit.sound_named("intro_rush_short", -14.0)


func stop() -> void:
	vignette.set_active(false)
	position = Vector2.ZERO


## Jumps to the end of the entrance.
func skip() -> void:
	if _intro != null:
		_intro.kill()
	logo.finish_intro()
	logo.modulate.a = 1.0
	_veil.color.a = 0.0
	_flash.color.a = 0.0
	position = Vector2.ZERO
	if _claw.started() or _clawing:
		_claw.finish()
	_boomed = true
	_t = maxf(_t, _prompt_at)
	_ready_to_go = true


## Seeks to `t` seconds in (screenshots of the entrance).
func seek(t: float) -> void:
	if _intro != null and _intro.is_valid():
		_intro.custom_step(maxf(0.0, t - _t))
	_t = t


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if _t >= _prompt_at:
		_ready_to_go = true
	if _clawing:
		_claw_step(delta)
		vignette.fade = smoothstep(CLAW_BOOM, CLAW_BOOM + 2.0, _t)
	else:
		vignette.fade = smoothstep(0.8, 3.2, _t)
	for i in _puffs.size():
		var p := _puffs[i]
		p.x = fposmod(p.x + p.w * delta, 1.4)
		_puffs[i] = p
	_fg.queue_redraw()
	_prompt.queue_redraw()


## The claw entrance after its tears start: jolts on each tear, the drum, the
## logo bursting through, the dark lifting.
func _claw_step(delta: float) -> void:
	var k := _t - CLAW_START
	var jolt := 0.0
	for at: float in ClawSlash.SLASH_AT:
		if k >= at and k < at + 0.12:
			jolt = maxf(jolt, 5.0 * (1.0 - (k - at) / 0.12))
	if not _boomed and _t >= CLAW_BOOM:
		_boomed = true
		logo.modulate.a = 1.0
		logo.intro()
		_claw.settle()
		_flash.color.a = 0.5 * GameSettings.current().flash_scale()
	if _boomed:
		var since := _t - CLAW_BOOM
		jolt = maxf(jolt, 14.0 * maxf(0.0, 1.0 - since / 0.35))
		_veil.color.a = 0.93 * (1.0 - smoothstep(0.0, VEIL_FADE, since))
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.5)
	jolt *= GameSettings.current().shake()
	position = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * jolt * size.y / 720.0


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not accept_input:
		return
	var go := false
	if event is InputEventKey:
		# Not Alt alone: it starts Alt+Enter (WindowShortcut).
		go = event.pressed and not event.echo and (event as InputEventKey).keycode != KEY_ALT
	elif event is InputEventMouseButton:
		go = event.pressed
	elif event is InputEventJoypadButton:
		go = event.pressed
	if not go:
		return
	accept_event()
	if not _ready_to_go:
		skip()
		return
	MenuKit.sound_named("twist_gong", -10.0)
	proceed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_unhandled_input(event)


func _draw_fg() -> void:
	var sz := size
	# Mist drifting low across the slopes, over the silhouettes' feet.
	var rise := smoothstep(0.0, 2.0, _t - (CLAW_BOOM if _clawing else 0.0))
	for p in _puffs:
		var w := sz.x * p.z
		var at := Vector2((p.x - 0.2) * sz.x, sz.y * p.y)
		var a := 0.32 * rise * (0.6 + 0.4 * sin(_t * 0.3 + p.x * 9.0))
		_fg.draw_texture_rect(_soft, Rect2(at - Vector2(w, w * 0.22) * 0.5, Vector2(w, w * 0.22)), false,
			Color(1, 0.97, 0.9, a))
	# A low bank of mist along the foot.
	var bank := PackedVector2Array([Vector2(0, sz.y * 0.86), Vector2(sz.x, sz.y * 0.86), Vector2(sz.x, sz.y),
		Vector2(0, sz.y)])
	_fg.draw_polygon(bank, PackedColorArray([Color(1, 0.97, 0.9, 0.0), Color(1, 0.97, 0.9, 0.0),
		Color(1, 0.97, 0.9, 0.5 * rise), Color(1, 0.97, 0.9, 0.5 * rise)]))
	for l in LANTERNS:
		_lantern(Vector2(sz.x * l.x, 0), sz.y * l.y, l.z * sz.y / 720.0)


## A red paper lantern hanging on a cord from `top`, swaying.
func _lantern(top: Vector2, cord: float, k: float) -> void:
	var drop := smoothstep(0.0, 1.4, _t - top.x * 0.0005 - (CLAW_BOOM if _clawing else 0.0))
	var swing := sin(_t * 0.9 + top.x * 0.01) * 0.06
	var dir := Vector2(sin(swing), cos(swing))
	var body := top + dir * cord * drop
	var w := 34.0 * k
	var h := 44.0 * k
	_fg.draw_line(top, body, Color(UiStyle.INK, 0.8), 1.5)
	var flicker := 0.85 + 0.15 * sin(_t * 7.0 + top.x) * sin(_t * 3.3)
	_fg.draw_texture_rect(_glow, Rect2(body + dir * h * 0.6 - Vector2.ONE * w * 2.2, Vector2.ONE * w * 4.4), false,
		Color(1, 1, 1, 0.8 * flicker))
	_fg.draw_set_transform(body + dir * h * 0.6, -swing, Vector2.ONE)
	# Gold caps, a round red body with darker ribs, a tassel.
	_fg.draw_rect(Rect2(-w * 0.32, -h * 0.62, w * 0.64, h * 0.14), UiStyle.GOLD)
	_fg.draw_rect(Rect2(-w * 0.32, h * 0.48, w * 0.64, h * 0.14), UiStyle.GOLD)
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a) * w * 0.5, sin(a) * h * 0.5))
	_fg.draw_colored_polygon(pts, UiStyle.LACQUER_HOT.lerp(Color("ff9a4a"), 0.25 * flicker))
	for r: float in [-0.3, 0.0, 0.3]:
		var rib := PackedVector2Array()
		for i in 13:
			var a := -PI * 0.5 + PI * i / 12.0
			rib.append(Vector2(sin(a) * 0.0 + r * w * cos(a) * 0.95, sin(a) * h * 0.5))
		_fg.draw_polyline(rib, Color(UiStyle.LACQUER_DARK, 0.7), 1.2, true)
	_fg.draw_line(Vector2(0, h * 0.62), Vector2(0, h * 0.95), UiStyle.GOLD, 2.0)
	_fg.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_prompt() -> void:
	if _t < _prompt_at - 0.4:
		return
	var a := smoothstep(_prompt_at - 0.4, _prompt_at + 0.4, _t) * (0.62 + 0.38 * sin((_t - _prompt_at) * 2.6))
	var font := UiStyle.display_font()
	var fs := int(clampf(size.y * 0.04, 20.0, 44.0))
	var at := Vector2(size.x * 0.5, size.y * 0.86)
	# A gamepad plugged in: it works too, so say "button".
	var text := "Press any button" if InputPrompts.gamepad or not Input.get_connected_joypads().is_empty() \
		else "Press any key"
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	UiStyle.draw_brush(_prompt, Rect2(at.x - w * 0.5 - fs * 1.4, at.y - fs * 0.85, w + fs * 2.8, fs * 1.7),
		Color(UiStyle.INK, 0.55 * a))
	UiStyle.draw_centred(_prompt, font, at, text, fs, Color(UiStyle.CREAM, a), Color(UiStyle.INK, 0.9 * a), 8)
	for side: float in [-1.0, 1.0]:
		var d := Vector2(at.x + side * (w * 0.5 + fs * 0.9), at.y)
		var r := fs * 0.18
		_prompt.draw_colored_polygon(PackedVector2Array([d + Vector2(-r, 0), d + Vector2(0, -r), d + Vector2(r, 0),
			d + Vector2(0, r)]), Color(UiStyle.GOLD, a))
