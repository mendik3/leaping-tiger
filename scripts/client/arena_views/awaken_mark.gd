class_name AwakenMark
extends Node3D
## The look every awakened prop shares (client only, look only; see
## PropAwakening): a golden glow and light, and a red seal character painted
## on the prop, facing the camera. Add one to a prop's node and drive it with
## set_power() each frame; play the gong with ring() when the prop wakes.

const GOLD := Color(1.0, 0.78, 0.22)
const SEAL_RED := Color("c8231d")
## Seconds to fade in when it wakes, and out when it sleeps.
const FADE_IN := 0.15
const FADE_OUT := 0.5

var _glyph: Label3D
var _halo: Label3D
var _light: OmniLight3D
var _power := 0.0
var _time := 0.0
var _size := 1.0


## A mark for a prop about `size` metres across, with seal character ch.
static func make(ch: String, size: float) -> AwakenMark:
	var m := AwakenMark.new()
	m._size = size
	m._build(ch)
	return m


func _build(ch: String) -> void:
	# A soft golden disc behind the character, like a glow on the prop's face.
	_halo = Label3D.new()
	_halo.text = "●"
	_halo.font = UiStyle.brush_font()
	_halo.font_size = 256
	_halo.pixel_size = _size * 0.0062
	_halo.modulate = Color(GOLD, 0.0)
	_halo.outline_size = 0
	_halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_halo.no_depth_test = true
	_halo.shaded = false
	_halo.render_priority = 6
	add_child(_halo)
	_glyph = Label3D.new()
	_glyph.text = ch
	_glyph.font = UiStyle.brush_font()
	_glyph.font_size = 160
	_glyph.pixel_size = _size * 0.0052
	_glyph.modulate = Color(SEAL_RED, 0.0)
	_glyph.outline_size = 22
	_glyph.outline_modulate = Color(GOLD.lightened(0.3), 0.0)
	_glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_glyph.no_depth_test = true
	_glyph.shaded = false
	_glyph.render_priority = 8
	_glyph.outline_render_priority = 7
	add_child(_glyph)
	_light = OmniLight3D.new()
	_light.light_color = GOLD
	_light.omni_range = 1.5 + _size * 1.5
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)
	visible = false


## How awake it looks, 0..1: eases toward k (fast in, slower out).
func set_power(k: float, delta: float) -> void:
	_time += delta
	var rate := 1.0 / (FADE_IN if k > _power else FADE_OUT)
	_power = move_toward(_power, clampf(k, 0.0, 1.0), rate * delta)
	visible = _power > 0.005
	if not visible:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 9.0)
	var p := _power
	_halo.modulate = Color(GOLD, (0.32 + 0.12 * pulse) * p)
	_halo.scale = Vector3.ONE * (1.0 + 0.08 * pulse)
	_glyph.modulate = Color(SEAL_RED, p)
	_glyph.outline_modulate = Color(GOLD.lightened(0.3), p)
	_glyph.scale = Vector3.ONE * lerpf(1.6, 1.0, minf(p * 1.3, 1.0))  # stamps down as it wakes
	_light.light_energy = (1.6 + 0.6 * pulse) * p


func power() -> float:
	return _power


## The colour a golden overlay should be at awake-ness k (0..1).
static func overlay(k: float, time: float) -> Color:
	var pulse := 0.5 + 0.5 * sin(time * 9.0)
	return Color(GOLD.r, GOLD.g, GOLD.b, (0.38 + 0.14 * pulse) * k)


## The waking gong and a ring of gold on the ground (debris may be null).
static func ring(view: ArenaView, debris: ArenaDebris, at: Vector3, size: float) -> void:
	if view != null:
		view._play("prop_awaken", -2.0, randf_range(0.97, 1.03))
		view._shake_camera(0.08)
	if debris != null:
		debris.ring(Vector3(at.x, 0.05, at.z), Color(GOLD, 0.9), size * 0.5, size * 2.8, 0.5, true)
		debris.ring(Vector3(at.x, 0.06, at.z), Color(SEAL_RED, 0.6), size * 0.4, size * 1.8, 0.35)
