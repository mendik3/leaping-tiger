class_name FighterCard
extends PanelContainer
## One fighter on the select screen: its emblem (a portrait of the real
## in-game model on a red lacquer disc), a badge for its Signature, dots in
## the colours of the players who picked it, its name and archetype. Client
## only. Emits `chosen` when clicked and `hovered` while the mouse is on it.

signal chosen(animal: String)
signal hovered(animal: String, inside: bool)

const PORTRAIT := 112

var animal: String = ""
var _viewport: SubViewport
var _model: Node3D
var _emblem: Control
var _picked_by: Array[Color] = []
var _selected: bool = false
var _hover: bool = false
var _spin: float = 0.0


## make_model: Callable(animal: String) -> Node3D, the fighter's model.
func setup(animal_name: String, make_model: Callable) -> void:
	animal = animal_name
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	_emblem = Control.new()
	_emblem.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emblem.draw.connect(_draw_emblem)
	box.add_child(_emblem)
	var portrait := TextureRect.new()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.add_child(portrait)
	var badge := SigIcon.new()
	badge.animal = animal
	badge.size = Vector2(38, 38)
	badge.position = Vector2(PORTRAIT - 38, PORTRAIT - 38)
	_emblem.add_child(badge)

	var name_label := Label.new()
	name_label.text = animal.capitalize()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 23)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)
	var arch := Label.new()
	arch.text = Rules.archetype_of(animal).capitalize()
	arch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arch.add_theme_font_size_override("font_size", 17)
	arch.add_theme_color_override("font_color", Color(UiStyle.INK, 0.75))
	arch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(arch)

	# The portrait: the fighter's own model, lit in its own little world.
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(PORTRAIT * 2, PORTRAIT * 2)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_model = make_model.call(animal) as Node3D
	_model.rotation.y = PI + 0.45  # three-quarter view of its front
	_viewport.add_child(_model)
	var head := float(_model.get_meta("head_top", 2.0))
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, head * 0.72, 4.6)
	_viewport.add_child(cam)
	cam.look_at(Vector3(0.0, head * 0.58, 0.0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.2
	_viewport.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1.0, 0.92, 0.8)
	env.environment.ambient_light_energy = 0.8
	_viewport.add_child(env)
	portrait.texture = _viewport.get_texture()

	mouse_entered.connect(func() -> void:
		_hover = true
		hovered.emit(animal, true)
		_restyle())
	mouse_exited.connect(func() -> void:
		_hover = false
		hovered.emit(animal, false)
		_restyle())
	_restyle()


func set_state(selected: bool, picked_by: Array[Color]) -> void:
	_selected = selected
	_picked_by = picked_by
	_restyle()
	_emblem.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(animal)
		accept_event()


func _process(delta: float) -> void:
	# The chosen or hovered fighter turns slowly on its emblem.
	if _model == null or not (_selected or _hover):
		return
	_spin += delta
	_model.rotation.y = PI + 0.45 + sin(_spin * 1.2) * 0.6


func _restyle() -> void:
	var live := _selected or _hover
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_ONCE
		if not live and _model != null:
			_spin = 0.0
			_model.rotation.y = PI + 0.45
	var box := StyleBoxFlat.new()
	box.bg_color = Color("f7ecd2") if not _selected else Color("fbe3c0")
	box.border_color = UiStyle.LACQUER if _selected else (UiStyle.GOLD if _hover else Color(UiStyle.PAPER_EDGE, 0.7))
	box.set_border_width_all(4 if _selected else 2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 8
	box.content_margin_bottom = 6
	if _selected:
		box.shadow_color = Color(UiStyle.LACQUER, 0.45)
		box.shadow_size = 8
	add_theme_stylebox_override("panel", box)


## The emblem behind the portrait: a lacquer disc with a gold rim, and one dot
## per player who picked this fighter, in their colour.
func _draw_emblem() -> void:
	var c := _emblem.size * 0.5
	var r := minf(_emblem.size.x, _emblem.size.y) * 0.5 - 2.0
	_emblem.draw_circle(c, r, UiStyle.GOLD)
	_emblem.draw_circle(c, r - 4.0, UiStyle.LACQUER_DARK if not _selected else UiStyle.LACQUER)
	_emblem.draw_arc(c, r - 10.0, 0.0, TAU, 48, Color(UiStyle.GOLD, 0.45), 1.5, true)
	for i in _picked_by.size():
		var at := Vector2(12.0 + 18.0 * i, 12.0)
		_emblem.draw_circle(at, 8.0, Color.WHITE)
		_emblem.draw_circle(at, 6.5, _picked_by[i])
