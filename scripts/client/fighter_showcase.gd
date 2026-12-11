class_name FighterShowcase
extends PanelContainer
## The Room's fighter showcase, beside the fighter cards: the hovered (else the
## chosen) Fighter's real 3D model on a stone pedestal before a red sun, in the
## local player's colour, coming on with an entrance and then holding its
## character pose (ShowcasePose); under it its name, animal and Archetype, a few
## stat pips, its Trait and its Signature. Drag the model to turn it.
##
## Client only, look only. Its 3D lives in one SubViewport with its own world,
## made when the Room screen shows (set_active(true)) and freed when it hides.

signal landed(animal: String)  ## the fighter's feet hit the pedestal (its entrance's thud)

const STAGE := Vector2(300, 318)
const CAM_FOV := 30.0
const CAM_POS := Vector3(0, 1.55, -6.6)
const CAM_LOOK := Vector3(0, 1.0, 0)
const MODEL_HEIGHT := 1.92  ## every fighter is shown about this tall (m), so the small ones read too
const BASE_YAW := 0.42  ## a three-quarter view
const SWAY := 0.32  ## the slow turntable sway (rad)
const PUFF_TIME := 0.55
const STATS := [["Speed", "speed"], ["Weight", "weight"], ["Reach", "reach"]]
const _STAT_KEYS: Array[String] = ["Speed", "Weight", "Reach"]  # l10n
const ARCH_GLYPH := {"heavy": "重", "medium": "中", "light": "轻"}

var capture_px := Vector2i.ZERO  ## --select-gallery: render at this size, whatever the window
var _make_model: Callable  ## (animal, colour) -> Node3D, client.gd's build_fighter_model
var _animal := ""
var _color := UiStyle.GOLD
var _mine := false  ## the shown fighter is the local player's pick
var _t := 0.0  ## seconds since the shown fighter came on
var _landed := true
var _quiet := false  ## no landed signal for this entrance (a hover, not a pick)
var _active := false
var _drag_yaw := 0.0
var _dragging := false
var _puff_age := 99.0
var _shake := 0.0
var _prev_animal := ""  ## the fighter shown before, its element dissolving as the new one sweeps in
var _prev_t := 0.0  ## how long it had been on when it was replaced

var _stage: Control
var _view_rect: TextureRect
var _fx: Control
var _vp: SubViewport
var _cam: Camera3D
var _rim: DirectionalLight3D
var _pivot: Node3D
var _models: Dictionary = {}  ## animal -> model, built in _color while active
var _name: Label
var _tagline: Label  ## the fighter's boast (Rules.tagline_of)
var _sub: Label
var _stats: Control
var _sig_icon: SigIcon
var _sig_name: Label
var _sig_about: Label
var _trait: Label


func setup(make_model: Callable) -> void:
	_make_model = make_model
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fcf3e0")
	box.border_color = Color(UiStyle.GOLD, 0.75)
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	box.corner_detail = 14
	box.anti_aliasing = true
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.shadow_color = Color(0, 0, 0, 0.12)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)

	_stage = Control.new()
	_stage.custom_minimum_size = STAGE
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage.tooltip_text = ""
	_stage.draw.connect(_draw_stage)
	_stage.gui_input.connect(_on_stage_input)
	col.add_child(_stage)
	_view_rect = TextureRect.new()
	_view_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_view_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(_view_rect)
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.draw.connect(_draw_fx)
	_stage.add_child(_fx)

	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_override("font", UiStyle.display_font())
	_name.add_theme_color_override("font_color", UiStyle.LACQUER)
	_name.add_theme_constant_override("outline_size", 0)
	col.add_child(_name)
	# The fighter's boast, small and quoted, under the name.
	_tagline = Label.new()
	_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tagline.custom_minimum_size = Vector2(STAGE.x - 10, 0)
	_tagline.add_theme_font_override("font", UiStyle.body_font())
	_tagline.add_theme_font_size_override("font_size", 13)
	_tagline.add_theme_color_override("font_color", Color(UiStyle.INK, 0.8))
	col.add_child(_tagline)
	_sub = Label.new()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.theme_type_variation = &"NoteLabel"
	_sub.add_theme_font_size_override("font_size", 14)
	col.add_child(_sub)
	_stats = Control.new()
	_stats.custom_minimum_size = Vector2(STAGE.x, 34)
	_stats.draw.connect(_draw_stats)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_stats)

	var sig_row := HBoxContainer.new()
	sig_row.add_theme_constant_override("separation", 8)
	col.add_child(sig_row)
	_sig_icon = SigIcon.new()
	_sig_icon.custom_minimum_size = Vector2(46, 46)
	_sig_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sig_row.add_child(_sig_icon)
	var sig_text := VBoxContainer.new()
	sig_text.add_theme_constant_override("separation", 0)
	sig_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sig_row.add_child(sig_text)
	_sig_name = Label.new()
	_sig_name.add_theme_font_override("font", UiStyle.display_font())
	_sig_name.add_theme_font_size_override("font_size", 17)
	_sig_name.add_theme_color_override("font_color", UiStyle.INK)
	sig_text.add_child(_sig_name)
	_sig_about = Label.new()
	_sig_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sig_about.custom_minimum_size = Vector2(STAGE.x - 56, 0)
	_sig_about.max_lines_visible = 3
	_sig_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sig_about.add_theme_font_size_override("font_size", 13)
	_sig_about.add_theme_color_override("font_color", Color(UiStyle.INK, 0.8))
	sig_text.add_child(_sig_about)
	_trait = Label.new()
	_trait.theme_type_variation = &"NoteLabel"
	_trait.add_theme_font_size_override("font_size", 13)
	_trait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trait.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_trait.custom_minimum_size = Vector2(STAGE.x, 0)
	col.add_child(_trait)
	set_process(false)


## Shows a fighter in the player's colour. mine: it is their pick (else a
## hovered preview). A different fighter than the one shown comes on with its
## entrance (replay: the same one too, as when it is picked); quiet: without
## the landed signal (a hover).
func show_fighter(animal: String, color: Color, mine: bool, quiet := false, replay := false) -> void:
	if animal == "" or not Rules.ANIMALS.has(animal):
		return
	_mine = mine
	if not color.is_equal_approx(_color):
		_color = color
		_clear_models()
		if _rim != null:
			_rim.light_color = _color.lightened(0.25)
	if animal != _animal or not _models.has(animal) or replay:
		if _animal != "":
			_prev_animal = _animal
			_prev_t = _t
		_animal = animal
		_t = 0.0
		_landed = false
		_quiet = quiet
		_drag_yaw = 0.0
		_fill_text()
		if _active:
			_show_model()
	_stage.queue_redraw()


## The Room screen shows (make the 3D) or hides (free it).
func set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	set_process(on)
	if on:
		_build_world()
		_show_model()
		_t = 0.0
		_prev_animal = ""
		_landed = false
		_quiet = true
	else:
		_clear_models()
		if _vp != null:
			_vp.queue_free()
		_vp = null
		_cam = null
		_rim = null
		_pivot = null
		_view_rect.texture = null


func shown() -> String:
	return _animal


func _build_world() -> void:
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(STAGE)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.7, 0.72)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_vp.add_child(world_env)
	# A warm key from the camera side, a cool fill and a rim in the player's colour from behind.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 180 - 38, 0)
	key.light_color = Color("fff0d8")
	key.light_energy = 1.15
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 12.0
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 180 + 40, 0)
	fill.light_color = Color(0.78, 0.85, 1.0)
	fill.light_energy = 0.35
	_vp.add_child(fill)
	_rim = DirectionalLight3D.new()
	_rim.rotation_degrees = Vector3(-18, 20, 0)
	_rim.light_color = _color.lightened(0.25)
	_rim.light_energy = 1.6
	_vp.add_child(_rim)
	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	_vp.add_child(_cam)
	_cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_vp.add_child(_pedestal())
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_view_rect.texture = _vp.get_texture()


## A round stone pedestal with a gold band, on a ring of lotus petals.
func _pedestal() -> Node3D:
	var root := Node3D.new()
	var stone := ModelKit.mat(Color("8d8a80"))
	stone.rim_enabled = false
	var dark := ModelKit.mat(Color("6a675f"))
	dark.rim_enabled = false
	ModelKit.part(root, ModelKit.cyl(0.98, 1.06, 0.26), stone, Vector3(0, -0.13, 0))
	ModelKit.part(root, ModelKit.cyl(1.18, 1.26, 0.14), dark, Vector3(0, -0.33, 0))
	ModelKit.part(root, ModelKit.torus(0.99, 1.07), ModelKit.metal(UiStyle.GOLD), Vector3(0, -0.04, 0))
	var petal := ModelKit.mat(Color("eaa0a8"))
	var petal_tip := ModelKit.mat(Color("f6d3cf"))
	for i in 14:
		var a := TAU * (i + 0.5) / 14.0
		var at := Vector3(cos(a), 0, sin(a)) * 1.22 + Vector3(0, -0.36, 0)
		var p := ModelKit.part(root, ModelKit.sphere(0.24), petal if i % 2 == 0 else petal_tip, at,
			Vector3(0, -a, 0), Vector3(1.0, 0.32, 0.55))
		p.rotation = Vector3(0, -a + PI / 2, -0.35)
	return root


func _clear_models() -> void:
	for m: Node3D in _models.values():
		m.queue_free()
	_models.clear()


func _show_model() -> void:
	if _pivot == null or _animal == "":
		return
	if not _models.has(_animal):
		var m: Node3D = _make_model.call(_animal, _color)
		ShowcasePose.add_props(m, _animal)
		var s := clampf(MODEL_HEIGHT / maxf(0.5, float(m.get_meta("head_top", 2.0))), 0.75, 1.45)
		m.scale = Vector3.ONE * s
		_pivot.add_child(m)
		_models[_animal] = m
	for a: String in _models:
		(_models[a] as Node3D).visible = a == _animal


func _process(delta: float) -> void:
	if _vp == null:
		return
	# Render at the stage's size on screen, so it stays crisp at any window size.
	var px := _stage.size * _stage.get_global_transform_with_canvas().get_scale() \
		* get_viewport().get_final_transform().get_scale()
	var want := Vector2i(clampi(int(px.x), 64, 1400), clampi(int(px.y), 64, 1400))
	if capture_px != Vector2i.ZERO:
		want = capture_px
	if _vp.size != want:
		_vp.size = want
	_t += delta
	_puff_age += delta
	_shake = maxf(0.0, _shake - delta * 3.0)
	var model := _models.get(_animal) as Node3D
	if model == null:
		return
	var h := MODEL_HEIGHT
	var land := ShowcasePose.landing_at(_animal)
	if not _landed and _t >= land:
		_landed = true
		_puff_age = 0.0
		_shake = 1.0 if ShowcasePose.entrance_kind(_animal) == "slam" else 0.45
		if not _quiet:
			landed.emit(_animal)
	var ent := ShowcasePose.entrance(_animal, minf(_t, ShowcasePose.ENTRANCE), h)
	if not _dragging:
		_drag_yaw *= exp(-0.25 * delta)  # a turned fighter drifts slowly back to face you
	var yaw := BASE_YAW + SWAY * sin(_t * 0.45) * smoothstep(0.5, 2.0, _t) + _drag_yaw
	_pivot.transform = Transform3D(Basis(Vector3.UP, yaw) * ent.basis, ent.origin)
	FighterAnim.reset(model)
	ShowcasePose.idle(model, _animal, _t)
	var now := LookTime.now()
	for w: Dictionary in model.get_meta("wiggles", []) as Array:
		var ph := now * float(w["speed"]) + float(w["phase"])
		var k := sin(ph) if String(w["kind"]) == "sway" else pow(maxf(0.0, sin(ph)), 16.0)
		(w["node"] as Node3D).rotation = (w["rot"] as Vector3) + (w["axis"] as Vector3) * float(w["amp"]) * k
	var face := FighterFace.of(model)
	face.hold(model, ShowcasePose.expression(face, _animal, _t), delta)
	var jolt := Vector2(sin(_t * 70.0), cos(_t * 53.0)) * 5.0 * _shake * _shake
	_view_rect.position = jolt
	_fx.queue_redraw()
	_stage.queue_redraw()


## Seeks the showcase to t seconds after the fighter came on, at once (the
## --select-gallery stills).
func seek(t: float) -> void:
	_t = maxf(0.0, t - 1.0 / 60.0)
	_landed = _t >= ShowcasePose.landing_at(_animal)
	_puff_age = _t - ShowcasePose.landing_at(_animal) if _landed else 99.0
	_process(1.0 / 60.0)


## The 3D as it was last drawn (the --select-gallery sheets).
func capture() -> Image:
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


## The whole stage as it was last drawn on screen: the element, the 3D and
## what is over it (the --select-gallery sheets).
func capture_stage() -> Image:
	var shot := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform() * _stage.get_global_transform_with_canvas()
	var rect := Rect2i(Vector2i(xf.origin.round()), Vector2i((_stage.size * xf.get_scale()).round()))
	rect = rect.intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
	var img := shot.get_region(rect)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _on_stage_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		_drag_yaw += mm.relative.x * 0.012
		accept_event()


func _fill_text() -> void:
	var a := Rules.animal(_animal)
	var s := Rules.signature(_animal)
	_name.text = L10n.fighter_title(_animal)
	_name.add_theme_font_size_override("font_size", UiStyle.fit_size(UiStyle.display_font(), _name.text, 30, STAGE.x - 10, 18))
	_tagline.text = "“%s”" % tr(Rules.tagline_of(_animal))
	_sub.text = "%s  ·  %s  ·  %s" % [FighterCard.species(_animal), FighterCard.archetype_title(_animal),
		FighterCard.club_title(_animal)]
	_sig_icon.animal = _animal
	_sig_name.text = tr(String(s.get("name", "")))
	var about := tr(String(s.get("about", "")))
	_sig_about.text = about.left(1).to_upper() + about.substr(1) + "."
	_trait.text = tr("Trait: %s") % tr(String(a["trait"]))
	_stats.queue_redraw()


## A stat of an animal: its archetype's, times its trait's modifier.
static func stat(animal: String, key: String) -> float:
	return float(Rules.archetype(Rules.archetype_of(animal))[key]) * Rules.trait_mod(animal, key)


## 1..5 pips for a stat, against the whole roster's range.
static func pips(animal: String, key: String) -> int:
	var lo := INF
	var hi := -INF
	for a: String in Rules.ANIMALS:
		lo = minf(lo, stat(a, key))
		hi = maxf(hi, stat(a, key))
	if hi - lo < 0.0001:
		return 3
	return 1 + roundi(4.0 * (stat(animal, key) - lo) / (hi - lo))


# --- Drawing ------------------------------------------------------------------

## The stage behind the model: warm paper, a red sun with mist drifting over its
## foot, far ink hills, a glow of the player's colour under the pedestal, and a
## small seal with the Archetype's character.
func _draw_stage() -> void:
	var sz := _stage.size
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("f4e4c1")
	bg.set_corner_radius_all(20)
	bg.corner_detail = 12
	bg.anti_aliasing = true
	_stage.draw_style_box(bg, Rect2(Vector2.ZERO, sz))
	# The element's wash over the paper, and the sun in its colours: the old
	# fighter's blending into the new one's over the entrance.
	var k := _sweep()
	var st := ElementStage.style(_animal) if _animal != "" else {}
	var was := ElementStage.style(_prev_animal) if _prev_animal != "" and k < 1.0 else st
	var sun_col := UiStyle.LACQUER_HOT
	var sun_a := 0.88
	var sun_r := 1.0
	if not st.is_empty():
		var wash := (was["wash"] as Color).lerp(st["wash"] as Color, k)
		var wbox := bg.duplicate() as StyleBoxFlat
		wbox.bg_color = wash
		_stage.draw_style_box(wbox, Rect2(Vector2.ZERO, sz))
		sun_col = (was["sun"] as Color).lerp(st["sun"] as Color, k)
		sun_a = lerpf(float(was["sun_a"]), float(st["sun_a"]), k)
		sun_r = lerpf(float(was["sun_r"]), float(st["sun_r"]), k)
	var sun := Vector2(sz.x * 0.5, sz.y * 0.4)
	var rad := sz.x * 0.36 * sun_r
	for i in 6:
		_stage.draw_circle(sun, rad * (1.0 + 0.09 * (i + 1)), Color(sun_col, 0.045 * sun_a / 0.88))
	_stage.draw_circle(sun, rad, Color(sun_col, sun_a))
	_stage.draw_circle(sun + Vector2(-rad * 0.18, -rad * 0.2), rad * 0.62, Color(1.0, 0.55, 0.35, 0.12 * sun_a / 0.88))
	# Far hills in two washes of ink.
	for layer in 2:
		var pts := PackedVector2Array()
		var base := sz.y * (0.7 + 0.06 * layer)
		pts.append(Vector2(0, sz.y))
		for i in 13:
			var x := sz.x * i / 12.0
			var y := base - sz.y * (0.07 + 0.05 * layer) * absf(sin(i * (1.3 + layer * 0.7) + layer)) \
				- sz.y * 0.03 * sin(i * 0.6)
			pts.append(Vector2(x, y))
		pts.append(Vector2(sz.x, sz.y))
		_stage.draw_colored_polygon(pts, Color(UiStyle.INK, 0.1 + 0.08 * layer))
	# Mist bands across the sun's foot.
	for i in 3:
		var y := sun.y + rad * (0.25 + 0.28 * i)
		var w := sz.x * (0.75 - 0.12 * i)
		var x := sz.x * 0.5 - w * 0.5 + 18.0 * sin(_t * 0.3 + i * 2.0)
		var band := StyleBoxFlat.new()
		band.bg_color = Color("f4e4c1", 0.75 - 0.15 * i)
		band.set_corner_radius_all(6)
		_stage.draw_style_box(band, Rect2(x, y, w, 7.0 - i))
	# The fighter's element behind the model (ElementStage).
	_draw_element(_stage, false)
	# The player's colour, glowing on the ground under the pedestal.
	var foot := Vector2(sz.x * 0.5, sz.y * 0.86)
	for i in 5:
		var g := 1.0 - i * 0.18
		_stage.draw_set_transform(foot, 0.0, Vector2(1.0, 0.28))
		_stage.draw_circle(Vector2.ZERO, sz.x * 0.42 * g, Color(_color, 0.07))
	_stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _animal != "":
		UiStyle.draw_seal(_stage, Vector2(sz.x - 24, 24), 14.0, ARCH_GLYPH.get(Rules.archetype_of(_animal), "中"),
			-6.0, 0.85)
		if _mine:
			var dark := bool(ElementStage.style(_animal).get("dark", false)) and k > 0.5
			_stage.draw_string(UiStyle.body_font(), Vector2(14, 26), tr("YOUR FIGHTER"), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 12, Color(UiStyle.CREAM, 0.8) if dark else Color(UiStyle.INK, 0.55))


## How far the new fighter's element has swept in (0..1).
func _sweep() -> float:
	return clampf(_t / ElementStage.SWEEP, 0.0, 1.0)


## The element layer behind (front false) or over the model: the new fighter's
## sweeping in behind a brushy front, the old one's dissolving ahead of it.
func _draw_element(on: CanvasItem, front: bool) -> void:
	if _animal == "":
		return
	var sz := _stage.size
	var k := _sweep()
	if k >= 1.0:
		ElementStage.draw(on, _animal, sz, _t, front)
		return
	var edge := ElementStage.wipe_front(k, sz.x)
	if _prev_animal != "":
		ElementStage.draw(on, _prev_animal, sz, _prev_t + _t, front, 1.0 - 0.5 * k, edge, -1)
	ElementStage.draw(on, _animal, sz, _t, front, 1.0, edge, 1)


## Over the model: the element's nearer bits, and the entrance's dust puff on the pedestal.
func _draw_fx() -> void:
	_draw_element(_fx, true)
	if _puff_age >= PUFF_TIME or _cam == null:
		return
	var k := _puff_age / PUFF_TIME
	var sz := _fx.size
	var foot3 := Vector3(0, 0.02, 0)
	var vp_px := _cam.unproject_position(foot3)
	var at := vp_px / Vector2(_vp.size) * sz
	var heavy := ShowcasePose.entrance_kind(_animal) == "slam"
	var spread := sz.x * (0.36 if heavy else 0.26) * ease(k, 0.4)
	var a := (1.0 - k) * 0.8
	for i in 9:
		var side := -1.0 if i % 2 == 0 else 1.0
		var j := floorf(i / 2.0) / 4.0
		var p := at + Vector2(side * spread * (0.35 + 0.65 * j), -sz.y * 0.05 * k * (1.0 - j) - 4.0 * j)
		var r := sz.x * (0.035 + 0.03 * (1.0 - j)) * (0.6 + 0.8 * k)
		_fx.draw_circle(p, r, Color(0.93, 0.88, 0.78, a))
		_fx.draw_circle(p + Vector2(0, r * 0.3), r * 0.7, Color(0.72, 0.66, 0.58, a * 0.5))
	if heavy:
		_fx.draw_set_transform(at, 0.0, Vector2(1.0, 0.26))
		_fx.draw_arc(Vector2.ZERO, spread * 1.3, 0.0, TAU, 48, Color(UiStyle.INK, 0.35 * (1.0 - k)), 3.0, true)
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The stat pips: three little gauges side by side, filled in lacquer.
func _draw_stats() -> void:
	if _animal == "":
		return
	var sz := _stats.size
	var col_w := sz.x / STATS.size()
	var font := UiStyle.body_font()
	for i in STATS.size():
		var cx := col_w * (i + 0.5)
		UiStyle.draw_centred(_stats, font, Vector2(cx, 8), tr(String(STATS[i][0])).to_upper(), 11, Color(UiStyle.INK, 0.6))
		var n := pips(_animal, String(STATS[i][1]))
		for p in 5:
			var at := Vector2(cx + (p - 2) * 15.0, 24)
			if p < n:
				_stats.draw_circle(at, 5.5, UiStyle.LACQUER)
			else:
				_stats.draw_circle(at, 5.5, Color(UiStyle.PAPER_EDGE, 0.4))
				_stats.draw_circle(at, 3.5, Color("fcf3e0"))
