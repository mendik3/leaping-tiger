class_name MenuLogo
extends Control
## The main menu's hero: the Leaping Tiger logo (assets/icons/logo.svg, made
## by tools/icons/make_logo.py), alive while it waits. It settles in with a
## little stamp when the menu appears, then floats gently; a warm glow breathes
## behind its red sun, embers drift up off the sun, and every few seconds a
## gold glint sweeps across the brushwork. Client only, look only.
##
## On the title screen it inks in instead (ink_intro): broad brush strokes
## sweep up across it, painting the leaping tiger as a black ink silhouette,
## then the colour bleeds out from the sun like wet watercolour.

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
uniform float paint = 1.0;   // 0..1: the brush strokes painting the logo in
uniform float colour = 1.0;  // 0..1: the colour bleeding out from the sun
uniform vec2 sun = vec2(0.5, 0.406);
const vec3 INK = vec3(0.118, 0.102, 0.086);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec4 c = COLOR;
	// Four broad strokes rising left to right like the leap, one after another,
	// each with a dry-brush front: streaks along the stroke that lag behind.
	vec2 along = normalize(vec2(1.0, -0.3));
	vec2 across = vec2(-along.y, along.x);
	float s = dot(UV - vec2(0.0, 1.0), along);
	float t = dot(UV - vec2(0.0, 1.0), across);
	float shown = 0.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float centre = -0.8 + fi * 0.28;
		float half_w = 0.2 + 0.03 * noise(vec2(s * 4.0, fi * 7.0));
		float inside = 1.0 - smoothstep(half_w - 0.04, half_w, abs(t - centre));
		float front = paint * 3.25 - fi * 0.55;
		float streak = noise(vec2(t * 60.0, fi * 3.1)) * 0.16 + noise(vec2(t * 13.0, fi)) * 0.1;
		float reach = front - streak;
		shown = max(shown, inside * smoothstep(reach, reach - 0.03, s));
	}
	shown = max(shown, smoothstep(0.82, 1.0, paint));
	// Colour: a wet bleed from the sun outward with a ragged edge.
	float d = distance(UV * vec2(1.6667, 1.0), sun * vec2(1.6667, 1.0));
	float bleed = colour * 1.35 - d - (noise(UV * 18.0) - 0.5) * 0.1;
	float wet = smoothstep(0.0, 0.06, bleed);
	c.rgb = mix(INK, c.rgb, wet);
	c.a *= shown;
	// A soft diagonal band of warm light, only where the logo has ink.
	float g = (UV.x + UV.y * 0.55) - sweep;
	float band = exp(-g * g * 220.0);
	c.rgb += vec3(1.0, 0.86, 0.52) * band * 0.4 * c.a;
	COLOR = c;
}
"""

var _art := TextureRect.new()
var _clock: float = 0.0
var _embers: Array[Vector4] = []  ## x, y offset from the sun (in sun radii), age, speed
var _rng := RandomNumberGenerator.new()
var _glow := GradientTexture2D.new()
var _shine := ShaderMaterial.new()
var _warmth: float = 1.0  ## the glow and embers, which come up with the colour
var _inking := false  ## ink_intro is running: don't let showing the logo restamp it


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
		if is_visible_in_tree() and not _inking:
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
	_set_ink(1.0, 1.0)


## The title screen's entrance: brush strokes paint the logo in ink over
## `paint_time` seconds, then the colour bleeds out from the sun over
## `colour_time`. finish_intro() jumps to the end.
func ink_intro(paint_time: float = 2.2, colour_time: float = 1.4) -> Tween:
	_inking = true
	_art.modulate = Color.WHITE
	_art.scale = Vector2.ONE
	_set_ink(0.0, 0.0)
	_clock = -paint_time - colour_time  # the first glint once the colour is in
	var t := create_tween()
	t.tween_method(func(v: float) -> void: _set_ink(v, 0.0), 0.0, 1.0, paint_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(v: float) -> void: _set_ink(1.0, v), 0.0, 1.0, colour_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _inking = false)
	return t


func finish_intro() -> void:
	_inking = false
	_set_ink(1.0, 1.0)
	if _clock < 0.0:
		_clock = GLINT_EVERY - 0.6


func _set_ink(paint: float, colour: float) -> void:
	_shine.set_shader_parameter("paint", paint)
	_shine.set_shader_parameter("colour", colour)
	_warmth = colour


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
	var g := fmod(_clock, GLINT_EVERY) if _clock >= 0.0 else 99.0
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
	if _warmth <= 0.0:
		return
	draw_texture_rect(_glow, Rect2(sun - Vector2.ONE * glow_r, Vector2.ONE * glow_r * 2.0), false,
		Color(1, 1, 1, 0.55 * _warmth))
	# Embers rising off the sun, swaying, fading as they go.
	for e in _embers:
		var start := sun + Vector2(e.x, e.y) * r * 1.1
		var at := start + Vector2(sin(_clock * 1.7 + e.x * 9.0) * 10.0 * e.z, -e.z * r * 1.3)
		var fade := sin(PI * e.z)
		var s := lerpf(3.2, 1.2, e.z)
		draw_circle(at, s * 2.2, Color(1.0, 0.7, 0.3, 0.18 * fade * _warmth))
		draw_circle(at, s, Color(1.0, 0.86, 0.5, 0.9 * fade * _warmth))
