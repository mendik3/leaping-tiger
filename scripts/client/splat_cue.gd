class_name SplatCue
extends Control
## The Smash finisher (glossary: Smash), client only, look only: the smashed
## fighter itself, its own 3D model (palette, sash and club, built by
## client.gd's build_fighter_model), tumbles at the camera, slams flat against
## the "glass" with an ink splat and cracks, arms splayed and cheeks pressed,
## holds a beat, then slowly slides down the screen, smearing, and drops off
## the bottom. Call play(animal, colour, model).
##
## The model is rendered in its own little world (a SubViewport with a camera
## framing its head and shoulders) and that picture is what is squashed on the
## glass; the model is also flattened against the glass in 3D, so its face
## spreads out under the perspective.

const SPIRITS := "res://assets/icons/spirits/%s.svg"
const RUSH := 0.22     ## flying at the screen
const HOLD := 0.55     ## stuck, quivering
const SLIDE := 1.6     ## sliding down and off
const LIFE := RUSH + HOLD + SLIDE
const VIEW_PX := 640   ## the model's picture, square
const FOV := 32.0

var _t: float = LIFE
var _emblem: Texture2D  ## the spirit icon: only when no model was given
var _colour: Color = Color.WHITE
var _rng := RandomNumberGenerator.new()
var _drops: Array[Vector3] = []  ## splat drops: x, y offset (in face radii), size
var _cracks: Array[PackedVector2Array] = []
var _at: Vector2 = Vector2(0.5, 0.42)  ## where it hits, as a fraction of the screen
var _spin := Vector3.ZERO  ## the tumble it arrives with (rad), unwound by the impact

var _vp: SubViewport
var _press: Node3D  ## holds the model; flattened against the glass
var _cam: Camera3D
var _model: Node3D
var _face_layer: Control  ## draws the fighter, with a soft edge (MASK)
var _glass_layer: Control  ## draws the cracks and shine in front of it

## Softens the picture's edges, mostly at the bottom where the body is cut off by the frame.
const MASK := """
shader_type canvas_item;
uniform bool on = true;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	if (on) {
		float side = smoothstep(0.0, 0.07, UV.x) * smoothstep(1.0, 0.93, UV.x) * smoothstep(0.0, 0.05, UV.y);
		c.a *= side * smoothstep(1.0, 0.72, UV.y);
	}
	COLOR = c;
}
"""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = Vector2i(VIEW_PX, VIEW_PX)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.75
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_vp.add_child(world_env)
	# The arena's warm sun from above and to one side, and a cool fill from the glass.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, -25, 0)
	key.light_color = Color("fff0d8")
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 160, 0)
	fill.light_color = Color(0.75, 0.82, 1.0)
	fill.light_energy = 0.35
	_vp.add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_vp.add_child(_cam)
	_press = Node3D.new()
	_vp.add_child(_press)
	var shader := Shader.new()
	shader.code = MASK
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_face_layer = _layer(_draw_fighter)
	_face_layer.material = mat
	_glass_layer = _layer(_draw_glass)


func _layer(draw_fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(draw_fn)
	add_child(c)
	return c


## Plays the splat of animal in colour. model: the fighter's model from
## build_fighter_model (SplatCue takes it over and frees it afterwards);
## without one it falls back to the flat spirit icon.
func play(animal: String, colour: Color, model: Node3D = null) -> void:
	_colour = colour
	_t = 0.0
	_rng.randomize()
	_at = Vector2(_rng.randf_range(0.36, 0.64), _rng.randf_range(0.3, 0.45))
	_spin = Vector3(_rng.randf_range(1.5, 2.5), _rng.randf_range(-1.6, 1.6),
		_rng.randf_range(2.5, 4.5) * signf(_rng.randf() - 0.5))
	_drops.clear()
	for i in 22:
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(0.9, 1.9)
		_drops.append(Vector3(cos(ang) * d, sin(ang) * d, _rng.randf_range(0.05, 0.2)))
	_cracks.clear()
	for i in 7:
		var line := PackedVector2Array([Vector2.ZERO])
		var ang := TAU * i / 7.0 + _rng.randf_range(-0.3, 0.3)
		var p := Vector2.ZERO
		for k in 4:
			ang += _rng.randf_range(-0.5, 0.5)
			p += Vector2(cos(ang), sin(ang)) * _rng.randf_range(0.35, 0.6)
			line.append(p)
		_cracks.append(line)
	_set_model(model, animal)
	_emblem = null
	if _model == null and ResourceLoader.exists(SPIRITS % animal):
		_emblem = load(SPIRITS % animal) as Texture2D
	(_face_layer.material as ShaderMaterial).set_shader_parameter("on", _model != null)
	_pose_model()
	_redraw()


func _redraw() -> void:
	queue_redraw()
	_face_layer.queue_redraw()
	_glass_layer.queue_redraw()


func _set_model(model: Node3D, animal := "") -> void:
	if _model != null:
		_model.queue_free()
		_model = null
	if model == null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_model = model
	if _model.get_parent() != null:
		_model.get_parent().remove_child(_model)
	_press.add_child(_model)
	_model.rotation.y = PI  # its front (-Z) to the glass (+Z, where the camera is)
	# Frame the head and shoulders: the head is the top ~40% of the fighter.
	var top := float(_model.get_meta("head_top", 2.0))
	var r := float(_model.get_meta("r", 0.5))
	var half := top * 0.4
	var cy := top - half * 0.86
	if animal == "crane":
		# A long neck: frame just the head and neck, not the body below, and turn the
		# head a little so the long beak reads, squashed sideways against the glass.
		half = top * 0.24
		cy = top - half * 0.75
		_model.rotation.y += 0.7
	# The press pivot sits at the face, so flattening squashes it onto the glass.
	_press.position = Vector3(0, cy, 0)
	_model.position = Vector3(0, -cy, r * 0.6)
	_cam.position = Vector3(0, 0, half / tan(deg_to_rad(FOV * 0.5)) + r * 0.9) + _press.position
	_cam.look_at(_press.position)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _process(delta: float) -> void:
	if _t < LIFE:
		_t += delta
		_pose_model()
		_redraw()
		if _t >= LIFE:
			_set_model(null)


## Poses the model for the moment: arms flailing as it tumbles in, splayed flat
## like a starfish on impact, dragging up as it slides down.
func _pose_model() -> void:
	if _model == null:
		return
	FighterAnim.reset(_model)
	if _t < RUSH:
		var f := _t / RUSH
		var flail := sin(_t * 70.0)
		FighterAnim.body(_model, Vector3.ZERO, Vector3(0.3, 0, 0.2 * flail))
		FighterAnim.arms(_model, 2.4 + 0.5 * flail, 0.6, 2.4 - 0.5 * flail, 0.6)
		FighterAnim.wings(_model, 1.0 + 0.6 * absf(flail))
		FighterAnim.club(_model, 1.0 + 0.4 * flail, -1.4, 1.1)
		_press.rotation = _spin * (1.0 - f * f)
		_press.scale = Vector3.ONE.lerp(Vector3(0.9, 1.15, 1.0), f)  # stretched by the speed
		_flash(0.0)
		return
	var stuck := _t - RUSH
	var sf := clampf((stuck - HOLD) / SLIDE, 0.0, 1.0)
	# The impact: flattened hard, a jelly wobble that settles, then peeling slowly as it slides.
	var wob := exp(-stuck * 7.0) * cos(stuck * 38.0)
	var flat := 0.62 + 0.12 * wob - 0.2 * sf
	_press.scale = Vector3(1.0 + 0.32 * flat, 1.0 + 0.18 * flat - 0.1 * wob, maxf(0.15, 1.0 - flat))
	_press.rotation = Vector3(-0.25 * sf, 0, 0.06 * wob)
	# Splayed: arms flung out and up against the glass, then dragged upward by the slide.
	var drag := smoothstep(0.0, 0.6, sf)
	var arm := lerpf(2.5, 2.9, drag) + 0.1 * wob
	FighterAnim.body(_model, Vector3.ZERO, Vector3(0.35 + 0.1 * wob, 0, 0))
	FighterAnim.arms(_model, arm, 0.8 - 0.3 * drag, arm, 0.8 - 0.3 * drag)
	FighterAnim.wings(_model, 1.2)
	FighterAnim.rig(_model, "trunk", Vector3.ZERO, Vector3(1.4 - 0.6 * drag, 0, 0.3 * wob))
	FighterAnim.rig(_model, "leg_l", Vector3.ZERO, Vector3(0.6, 0, -0.5))
	FighterAnim.rig(_model, "leg_r", Vector3.ZERO, Vector3(0.6, 0, 0.5))
	FighterAnim.club(_model, 1.3, -1.5, 1.1, true, 0.4 * wob)
	_flash(exp(-stuck * 10.0))


## A white flash of the fur at the moment of impact.
func _flash(k: float) -> void:
	for m in _model.get_meta("fur", []) as Array:
		(m as StandardMaterial3D).emission = Color(1, 0.95, 0.85) * 0.7 * k


## Where the fighter is drawn now: its centre, face radius, stretch, turn and
## alpha, plus the slide's progress (sf) and drop, and where it hit (centre).
func _geom() -> Dictionary:
	var face_r := minf(size.x, size.y) * 0.22
	var centre := size * _at
	if _t < RUSH:
		# Rushing at the glass: small and tumbling, growing fast.
		var f := _t / RUSH
		var spin := 2.0 if _model != null else 9.0  # the model tumbles in 3D as well
		return {"face_r": face_r, "centre": centre, "rush": true, "sf": 0.0, "drop": 0.0,
			"at": centre + Vector2(0, (1.0 - f) * face_r * 0.8), "r": face_r * lerpf(0.08, 1.15, f * f),
			"stretch": Vector2.ONE, "turn": (1.0 - f) * spin, "alpha": 1.0}
	var stuck := _t - RUSH
	var sf := clampf(maxf(0.0, stuck - HOLD) / SLIDE, 0.0, 1.0)
	# Gravity-ish slide: slow to unstick, then faster; a slight tilt as it goes.
	var drop := size.y * 0.95 * sf * sf
	# Squashed flat on impact, wobbling, then sliding.
	var squash := 1.0
	if stuck < 0.3:
		squash = 1.0 + 0.35 * exp(-stuck * 9.0) * cos(stuck * 40.0)
	var quiver := sin(stuck * 30.0) * 0.04 * exp(-stuck * 3.0)
	return {"face_r": face_r, "centre": centre, "rush": false, "sf": sf, "drop": drop,
		"at": centre + Vector2(0, drop), "r": face_r * 1.15,
		"stretch": Vector2(squash * (1.0 + quiver), (2.0 - squash) * (1.0 - quiver) * (1.0 + sf * 0.25)),
		"turn": sin(sf * 2.2) * 0.25, "alpha": 1.0 - clampf((sf - 0.8) / 0.2, 0.0, 1.0)}


## Behind the fighter: the ink splat in its colour and the smear it leaves sliding down.
func _draw() -> void:
	if _t >= LIFE:
		return
	var g := _geom()
	if bool(g["rush"]):
		return
	var face_r := float(g["face_r"])
	var centre: Vector2 = g["centre"]
	var sf := float(g["sf"])
	var drop := float(g["drop"])
	var splat_a := 0.85 * (1.0 - sf * 0.7)
	for d in _drops:
		draw_circle(centre + Vector2(d.x, d.y) * face_r, d.z * face_r, Color(_colour, splat_a))
	draw_circle(centre, face_r * 1.05, Color(_colour, splat_a * 0.8))
	if drop > 0.0:
		# A soft, wobbly ink trail: overlapping blobs that thin out upward.
		var steps := int(drop / 10.0)
		for k in steps:
			var y := drop * float(k) / maxf(1.0, float(steps))
			var w := face_r * (0.45 + 0.2 * sin(k * 0.7)) * (0.6 + 0.4 * y / maxf(1.0, drop))
			draw_circle(centre + Vector2(sin(k * 0.45) * face_r * 0.08, y), w, Color(_colour, 0.18 * float(g["alpha"])))


## The fighter: its model's picture, or the spirit icon without one.
func _draw_fighter() -> void:
	if _t >= LIFE:
		return
	var g := _geom()
	var r := float(g["r"])
	var alpha := float(g["alpha"])
	var c := _face_layer
	c.draw_set_transform(g["at"] as Vector2, float(g["turn"]), g["stretch"] as Vector2)
	if _model != null:
		var side := r * 2.6  # the picture frames head and shoulders, wider than the face
		c.draw_texture_rect(_vp.get_texture(), Rect2(Vector2(-side, -side) * 0.5, Vector2(side, side)), false,
			Color(1, 1, 1, alpha))
	else:
		c.draw_circle(Vector2.ZERO, r * 0.98, Color(UiStyle.PAPER, alpha))
		if _emblem != null:
			c.draw_texture_rect(_emblem, Rect2(Vector2(-r, -r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, alpha))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## In front of the fighter: cracks in the glass from the point of impact and a streak of shine.
func _draw_glass() -> void:
	if _t >= LIFE:
		return
	var g := _geom()
	if bool(g["rush"]):
		return
	var face_r := float(g["face_r"])
	var centre: Vector2 = g["centre"]
	var k := 1.0 - float(g["sf"])
	var c := _glass_layer
	for line in _cracks:
		var pts := PackedVector2Array()
		for q in line:
			pts.append(centre + q * face_r * 1.6)
		c.draw_polyline(pts, Color(0.1, 0.1, 0.12, 0.35 * k), 4.5, true)
		c.draw_polyline(pts, Color(1, 1, 1, 0.8 * k), 2.0, true)
	var shine := Color(1, 1, 1, 0.22 * k)
	c.draw_arc(centre, face_r * 1.25, PI * 1.08, PI * 1.42, 18, shine, face_r * 0.09, true)
	c.draw_arc(centre, face_r * 1.25, PI * 1.5, PI * 1.56, 6, shine, face_r * 0.09, true)
