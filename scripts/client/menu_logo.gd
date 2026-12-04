class_name MenuLogo
extends Control
## The main menu's hero: the Leaping Tiger logo (assets/icons/logo.svg, made
## by tools/icons/make_logo.py), alive while it waits. It settles in with a
## little stamp when the menu appears, then floats gently; a warm glow breathes
## behind its red sun, embers drift up off the sun, and every few seconds a
## gold glint sweeps across the brushwork. Client only, look only.

const LOGO := preload("res://assets/icons/logo.svg")
## Where the sun sits on the logo, as a share of its width and height.
const SUN_AT := Vector2(0.5, 0.406)
## The sun's radius as a share of the logo's width.
const SUN_R := 0.165
const EMBERS := 22
const GLINT_EVERY := 7.0
const GLINT_TIME := 1.6

const SHINE := """
shader_type canvas_item;
uniform float sweep = -1.0;
void fragment() {
	// A soft diagonal band of warm light, only where the logo has ink.
	float d = (UV.x + UV.y * 0.55) - sweep;
	float band = exp(-d * d * 220.0);
	COLOR.rgb += vec3(1.0, 0.86, 0.52) * band * 0.4 * COLOR.a;
}
"""

var _art := TextureRect.new()
var _clock: float = 0.0
var _embers: Array[Vector4] = []  ## x, y offset from the sun (in sun radii), age, speed
var _rng := RandomNumberGenerator.new()
var _glow := GradientTexture2D.new()
var _shine := ShaderMaterial.new()


func _init(width: float = 640.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex_size := LOGO.get_size()
	custom_minimum_size = Vector2(width, width * tex_size.y / tex_size.x)


func _ready() -> void:
	_rng.seed = 11
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.82, 0.5, 0.9), Color(1.0, 0.6, 0.3, 0.35), Color(1.0, 0.5, 0.25, 0.0)])
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(0.5, 0.0)
	_glow.width = 128
	_glow.height = 128
	var shader := Shader.new()
	shader.code = SHINE
	_shine.shader = shader
	_art.texture = LOGO
	_art.material = _shine
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	for i in EMBERS:
		_embers.append(_new_ember(_rng.randf()))
	resized.connect(_fit)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			intro())
	_fit()
	intro()


## The stamp-in: the logo lands from a touch larger and fades up.
func intro() -> void:
	_art.modulate = Color(1, 1, 1, 0)
	_art.scale = Vector2.ONE * 1.12
	var t := _art.create_tween().set_parallel()
	t.tween_property(_art, "modulate:a", 1.0, 0.35)
	t.tween_property(_art, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_clock = GLINT_EVERY - 1.0  # a glint soon after it lands


func _fit() -> void:
	_art.size = size
	_art.pivot_offset = size * 0.5


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	# Float: a slow bob with a breath of tilt, out of step with each other.
	_art.position = Vector2(0, sin(_clock * 0.9) * size.y * 0.012)
	_art.rotation = deg_to_rad(sin(_clock * 0.55) * 0.7)
	var g := fmod(_clock, GLINT_EVERY)
	_shine.set_shader_parameter("sweep", lerpf(-0.4, 2.0, g / GLINT_TIME) if g < GLINT_TIME else -1.0)
	for i in _embers.size():
		var e := _embers[i]
		e.z += delta * e.w
		if e.z >= 1.0:
			e = _new_ember(0.0)
		_embers[i] = e
	queue_redraw()


## An ember starting somewhere along the sun's rim, `age` (0..1) into its rise.
func _new_ember(age: float) -> Vector4:
	var a := _rng.randf_range(PI * 0.9, PI * 2.1)  # mostly from the upper half
	return Vector4(cos(a), sin(a), age, _rng.randf_range(0.12, 0.26))


func _draw() -> void:
	var sun := size * SUN_AT + _art.position
	var r := size.x * SUN_R
	# A warm glow breathing behind the sun.
	var breath := 1.0 + 0.05 * sin(_clock * 1.3)
	var glow_r := r * 2.3 * breath
	draw_texture_rect(_glow, Rect2(sun - Vector2.ONE * glow_r, Vector2.ONE * glow_r * 2.0), false,
		Color(1, 1, 1, 0.55))
	# Embers rising off the sun, swaying, fading as they go.
	for e in _embers:
		var start := sun + Vector2(e.x, e.y) * r * 1.1
		var at := start + Vector2(sin(_clock * 1.7 + e.x * 9.0) * 10.0 * e.z, -e.z * r * 1.3)
		var fade := sin(PI * e.z)
		var s := lerpf(3.2, 1.2, e.z)
		draw_circle(at, s * 2.2, Color(1.0, 0.7, 0.3, 0.18 * fade))
		draw_circle(at, s, Color(1.0, 0.86, 0.5, 0.9 * fade))
