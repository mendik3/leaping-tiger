class_name TitleVignette
extends Control
## The title screen's sparring figures: real fighter models drawn as ink
## silhouettes on the misty slopes below the logo. On the left a Tiger and a
## Panda spar (one lunges in every few seconds, the other rocks back), on the
## right a Crane keeps its own guard; all breathe and flourish with their
## showcase idles (ShowcasePose). Client only, look only.
##
## Its 3D lives in one SubViewport with its own world, made when the title
## shows (set_active(true)) and freed when it hides.

const CAM_FOV := 28.0
const CAM_POS := Vector3(0, 2.6, -20.0)
const CAM_LOOK := Vector3(0, 3.6, 0)
const MODEL_HEIGHT := 1.9
## Each figure: animal, where it stands, which way it faces (+1 right, -1 left).
const CAST := [
	["tiger", Vector3(7.4, 0, 1.0), -1.0],
	["panda", Vector3(5.5, 0, 1.0), 1.0],
	["crane", Vector3(-6.9, 0, 2.2), 1.0],
]
const SPAR_EVERY := 2.8  ## seconds between lunges
const LUNGE_TIME := 0.5

const SILHOUETTE := """
shader_type canvas_item;
uniform vec4 ink : source_color = vec4(0.11, 0.095, 0.085, 1.0);
uniform float strength = 0.9;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// Ink, with the faintest trace of the model's shading so a fold reads.
	float lum = dot(c.rgb, vec3(0.3, 0.55, 0.15));
	COLOR = vec4(ink.rgb + vec3(lum * 0.06), c.a * strength);
}
"""

var fade: float = 0.0  ## 0..1, set by the title screen as the figures come up through the mist

var _make_model: Callable
var _vp: SubViewport
var _rect := TextureRect.new()
var _figures: Array[Dictionary] = []  ## {model, pivot, animal, at, face}
var _t: float = 0.0
var _mat := ShaderMaterial.new()


func setup(make_model: Callable) -> void:
	_make_model = make_model


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = SILHOUETTE
	_mat.shader = shader
	_rect.material = _mat
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	set_process(false)


func set_active(on: bool) -> void:
	if on == (_vp != null):
		return
	set_process(on)
	if not on:
		_vp.queue_free()
		_vp = null
		_figures.clear()
		_rect.texture = null
		return
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(maxi(64, int(size.x)), maxi(64, int(size.y)))
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.8)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_vp.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 160, 0)
	_vp.add_child(key)
	var cam := Camera3D.new()
	cam.fov = CAM_FOV
	_vp.add_child(cam)
	cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_rect.texture = _vp.get_texture()
	for c: Array in CAST:
		var animal := String(c[0])
		var pivot := Node3D.new()
		_vp.add_child(pivot)
		var m: Node3D = _make_model.call(animal, UiStyle.INK)
		ShowcasePose.add_props(m, animal)
		var s := clampf(MODEL_HEIGHT / maxf(0.5, float(m.get_meta("head_top", 2.0))), 0.75, 1.45)
		m.scale = Vector3.ONE * s
		pivot.add_child(m)
		_figures.append({"model": m, "pivot": pivot, "animal": animal, "at": c[1], "face": float(c[2])})


func _process(delta: float) -> void:
	if _vp == null:
		return
	var want := Vector2i(clampi(int(size.x), 64, 2560), clampi(int(size.y), 64, 1440))
	if _vp.size != want:
		_vp.size = want
	_t += delta
	_mat.set_shader_parameter("strength", 0.8 * fade)
	# The sparring pair takes turns: one lunges in, the other is rocked back.
	var bout := int(_t / SPAR_EVERY)
	var k := fmod(_t, SPAR_EVERY)
	var lunge := 0.0
	if k < LUNGE_TIME:
		var f := k / LUNGE_TIME
		lunge = sin(PI * f) * (1.0 if f < 0.5 else 1.0 - (f - 0.5) * 0.6)
	for i in _figures.size():
		var fig := _figures[i]
		var at: Vector3 = fig["at"]
		var face := float(fig["face"])
		var yaw := -face * PI * 0.5  # the model's front is -Z: turn it to face along x
		var lean := 0.0
		if i < 2:
			var attacker := bout % 2 == i
			if attacker:
				at.x += face * 0.9 * lunge
				lean = 0.25 * lunge
			else:
				at.x -= face * 0.45 * maxf(0.0, lunge - 0.3)
				lean = -0.3 * maxf(0.0, lunge - 0.3)
		else:
			yaw += 0.35 * sin(_t * 0.4)  # the Crane turns slowly on its guard
		var pivot := fig["pivot"] as Node3D
		pivot.position = at
		pivot.rotation = Vector3(0, yaw, 0)
		pivot.rotate_object_local(Vector3.RIGHT, -lean)
		var model := fig["model"] as Node3D
		FighterAnim.reset(model)
		ShowcasePose.idle(model, String(fig["animal"]), _t + i * 1.7)
