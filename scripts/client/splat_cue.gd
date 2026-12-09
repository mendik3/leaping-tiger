class_name SplatCue
extends Control
## The splat gag, client only, look only: played for a Smash (glossary) and for
## any Ring-out launched off the Arena at RINGOUT_SPEED or more. Two sizes: if
## the launch ends the Round (the client checks no other side is left in), the
## big smoosh in the middle of the screen; otherwise a quicker, smaller one in
## the screen corner nearest where the fighter flew off, so the fight stays
## readable, and several can overlap. Either way, in two beats:
##
## 1. Into the sky: the smashed fighter (a fresh copy of its model from
##    client.gd's build_fighter_model, while the client hides the real one, see
##    hiding()) tumbles up and away from where it was hit, flailing and shrinking
##    into the distance, and vanishes with a twinkling star "ping".
## 2. Onto the screen: a beat later it comes rushing back at the camera from
##    that spot and smooshes face-first against the screen glass: the real lit
##    model, every part pushed through the glass plane flattened onto it and
##    spread out (the SMOOSH vertex shader), cheeks, snout and eyes squished,
##    arms and legs splayed; it wobbles, holds, then slowly slides down the
##    glass leaving a smear and peels off the bottom. An ink splat in the
##    fighter's colour behind it, cracks and a shine on the glass in front.
##
## The model lives in its own little 3D world (a transparent SubViewport the
## size of the screen, drawn over the game): while it flies off, that world's
## camera copies the game camera, so the copy sits exactly where the fighter was;
## for the smoosh its camera sits at the origin looking down -Z, the glass a
## plane in front of it. Make one per gag and call launch(); it frees itself
## (and the model) when the gag ends.

signal cue(sound: String)  ## a sound to play now: smash_whistle, smash_twinkle, smash_splat, smash_squeak


## Can this fighter's elimination decide a Stock Round?
static func ends_round(victim: int, data: Dictionary, team_by_id: Dictionary = {}) -> bool:
	if bool(data.get("pr", false)) or bool(data.get("golf", false)) or data.has("fu"):
		return false
	var stocks: Dictionary = data.get("stocks", {})
	var sides := {}
	for fighter: Array in data["f"]:
		var id := int(fighter[0])
		var state := int(fighter[9])
		var in_play := state != Fighter.State.FALLING and state != Fighter.State.OUT
		var left := int(stocks.get(id, 0))
		if id == victim:
			if left > int(in_play):
				return false  # a fighter in play still has its current Stock
		elif in_play or left > 0:
			sides[team_by_id.get(id, id)] = true
	return sides.size() <= 1

## The big gag's beats (s): flying off into the sky, when it comes rushing
## back, falling at the screen, stuck to the glass wobbling, sliding down and
## peeling off. The corner gag runs quicker (SMALL_BEATS).
const BIG_BEATS := {"fly": 1.05, "rush_at": 1.4, "rush": 0.3, "hold": 0.6, "slide": 1.7}
const SMALL_BEATS := {"fly": 0.7, "rush_at": 0.95, "rush": 0.22, "hold": 0.3, "slide": 0.95}
const TWINKLE := 0.5   ## the star where it vanished
## A Ring-out leaving the Arena at least this fast (m/s, across the ground) was a
## really strong hit, worth the gag even without a Smash.
const RINGOUT_SPEED := 14.0
## How much of the screen's height the head fills on the glass: big, corner.
const BIG_FILL := 1.15
const SMALL_FILL := 0.42
const GROUP := "splat_cue"
const FOV := 50.0      ## the smoosh camera's
const SKY_DIST := 75.0  ## how far off (m) it vanishes
const OFF := 1.0e6     ## the glass when there is none: nothing is ever past it

## A spatial shader for every part of the model: plain lit colour, and every
## vertex pushed past the glass (view-space z > glass_z) is flattened onto it
## and spread out from the press centre, the more the deeper it was pushed, its
## normal turned to face the glass, paler and glossier where it presses.
const SMOOSH := """
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.85;
uniform vec3 emission : source_color = vec3(0.0);
uniform float flash = 0.0;
uniform float glass_z = 1000000.0;
uniform vec2 centre = vec2(0.0);
uniform float spread = 1.0;
uniform float bulge = 0.15;
varying float pressed;

void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float d = v.z - glass_z;
	pressed = 0.0;
	if (d > -bulge) {
		// Just behind the glass the flesh bulges out a little; through it, it spreads.
		float near = smoothstep(-bulge, 0.0, d);
		float k = d > 0.0 ? min(d, 0.9) : 0.0;
		v.xy = centre + (v.xy - centre) * (1.0 + near * 0.12 * spread + spread * k);
		if (d > 0.0) {
			v.z = glass_z + d * 0.04;
			pressed = smoothstep(0.0, 0.035, d);
			n = normalize(mix(n, vec3(0.0, 0.0, 1.0), pressed));
		}
	}
	VERTEX = v;
	NORMAL = n;
}

void fragment() {
	// Paler where it presses, with a dark crease where it meets the glass.
	float crease = 1.0 - 0.45 * clamp(pressed * (1.0 - pressed) * 4.0, 0.0, 1.0);
	ALBEDO = mix(albedo.rgb, albedo.rgb * 1.12 + vec3(0.06), pressed) * crease;
	ROUGHNESS = mix(roughness, 0.3, pressed);
	EMISSION = emission + vec3(1.0, 0.95, 0.85) * 0.6 * flash;
}
"""

var victim: int = -1  ## the id of the fighter away in the gag, for hiding()
var big := true  ## the big centre-screen smoosh, else the quicker, smaller one in a corner
var _fly: float = BIG_BEATS["fly"]
var _rush_at: float = BIG_BEATS["rush_at"]
var _rush: float = BIG_BEATS["rush"]
var _hit_at: float = _rush_at + _rush
var _hold: float = BIG_BEATS["hold"]
var _slide: float = BIG_BEATS["slide"]
var _life: float = _hit_at + _hold + _slide
var _t: float = 0.0
var _started := false
var _corner := Vector2(1, 1)  ## the corner gag's: x -1 left / 1 right, y 1 top / -1 bottom
var _frozen := false  ## seek() drives the clock instead of the frame time
var _colour: Color = Color.WHITE  ## the fighter's (sash) colour, for the ink
var _fur: Color = Color.WHITE     ## its main fur colour, for the smear
var _animal := ""
var _rng := RandomNumberGenerator.new()
var _drops: Array[Vector3] = []  ## splat drops: x, y (in face radii), size
var _blob: PackedFloat32Array = []  ## the splat's ragged outline, radius per step
var _cracks: Array[PackedVector2Array] = []
var _trail: Array[Vector2] = []  ## where on screen it was, recently, flying off

var _vp: SubViewport
var _cam: Camera3D
var _model: Node3D
var _mats: Array[ShaderMaterial] = []
var _world_cam: Camera3D  ## the game's camera, copied while the fighter flies off
var _from: Transform3D    ## the fighter's place and facing when smashed
var _sky_at := Vector3.ZERO  ## where it vanishes (world)
var _sky_px := Vector2.ZERO  ## and on the screen
var _spin_axis := Vector3.RIGHT
var _side := 1.0  ## which way it drifts and leans
## Smoosh framing, in the model's frame turned by _turn to face the glass: the
## head's centre, its size, how far the tip of the face is in front of that
## centre, how deep the face presses through the glass; the glass's distance and
## where on it (fractions of the screen from the centre) the face lands.
var _turn := Basis.IDENTITY
var _head := Vector3.ZERO
var _head_size := 1.0
var _front := 0.4
var _press := 0.3
var _glass := 3.0
var _land := Vector2.ZERO
var _hit_px := Vector2.ZERO  ## the face's centre on screen where it hit
var _hit_r := 100.0          ## its radius there (px)
var _face_px := Vector2.ZERO  ## and now
var _model_layer: Control
var _glass_layer: Control
var _shader: Shader


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader = Shader.new()
	_shader.code = SMOOSH
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.72, 0.8)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_vp.add_child(world_env)
	# The arena's warm sun from above, a cool fill from the screen side and a rim from the sky behind.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, -30, 0)
	key.light_color = Color("fff0d8")
	key.light_energy = 1.1
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 20, 0)
	fill.light_color = Color(0.78, 0.85, 1.0)
	fill.light_energy = 0.35
	_vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 170, 0)
	rim.light_color = Color(1.0, 0.92, 0.8)
	rim.light_energy = 0.6
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.05
	_vp.add_child(_cam)
	_model_layer = _layer(_draw_model)
	_glass_layer = _layer(_draw_glass)


func _layer(draw_fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(draw_fn)
	add_child(c)
	return c


## Starts the gag for fighter id (an animal in colour). model: a fresh model
## from build_fighter_model, which SplatCue takes over and frees; from: the
## fighter's place and facing when launched; world_cam: the game's camera.
## big_gag: the big smoosh in the middle of the screen (for a Round ender),
## else the quicker, smaller one in the corner nearest where it flew off.
## Each gag is its own SplatCue; it frees itself when done, so several can overlap.
func launch(id: int, animal: String, colour: Color, model: Node3D, from: Transform3D, world_cam: Camera3D,
		big_gag := true) -> void:
	_set_model(null)
	add_to_group(GROUP)
	_started = true
	victim = id
	big = big_gag
	var beats: Dictionary = BIG_BEATS if big else SMALL_BEATS
	_fly = beats["fly"]
	_rush_at = beats["rush_at"]
	_rush = beats["rush"]
	_hit_at = _rush_at + _rush
	_hold = beats["hold"]
	_slide = beats["slide"]
	_life = _hit_at + _hold + _slide
	_animal = animal
	_colour = colour
	_world_cam = world_cam
	_from = from
	_t = 0.0
	_frozen = false
	_rng.randomize()
	_side = -1.0 if _rng.randf() < 0.5 else 1.0
	_spin_axis = Vector3(_rng.randf_range(0.6, 1.0), _rng.randf_range(-0.3, 0.3), _side * _rng.randf_range(0.5, 1.0)).normalized()
	_trail.clear()
	# Where it vanishes: high on the screen, drifting off to one side, far away.
	# The corner gag comes back in the corner nearest where it was launched.
	var start := Vector2(0.5, 0.5)
	if is_instance_valid(_world_cam):
		var screen := _world_cam.get_viewport().get_visible_rect().size
		start = _world_cam.unproject_position(from.origin) / screen
		if not big:
			_side = -1.0 if start.x < 0.5 else 1.0
		var sx := clampf(start.x + _side * _rng.randf_range(0.08, 0.2), 0.3, 0.8)  # clear of the gauges top left
		_sky_at = _world_cam.project_position(Vector2(sx, _rng.randf_range(0.17, 0.23)) * screen, SKY_DIST)
	_corner = Vector2(_side, 1.0 if start.y < 0.55 else -1.0)
	_land = Vector2(_rng.randf_range(-0.1, 0.1), _rng.randf_range(-0.02, 0.06))
	_make_splat()
	_fit_viewport()
	_set_model(model)
	_advance(0.0)
	cue.emit("smash_whistle")


## Whether the fighter with this id is away in the gag (the client hides its own model of it).
func hides(id: int) -> bool:
	return _started and id == victim and _t < _life


## Whether any running gag has the fighter with this id away.
static func hiding(tree: SceneTree, id: int) -> bool:
	for n in tree.get_nodes_in_group(GROUP):
		if (n as SplatCue).hides(id):
			return true
	return false


## Freezes the gag at t seconds in (for screenshots).
func seek(t: float) -> void:
	_frozen = true
	_advance(t)


func _process(delta: float) -> void:
	if _started and _t < _life and not _frozen:
		_advance(_t + delta)


func _advance(t: float) -> void:
	var was := _t
	_t = t
	for c: Array in [[_fly, "smash_twinkle"], [_hit_at, "smash_splat"], [_hit_at + _hold, "smash_squeak"]]:
		if was < float(c[0]) and t >= float(c[0]):
			cue.emit(String(c[1]))
	if _t >= _life:
		_set_model(null)
		victim = -1
		if not _frozen:
			queue_free()
	else:
		_update()
	queue_redraw()
	_model_layer.queue_redraw()
	_glass_layer.queue_redraw()


func _make_splat() -> void:
	_drops.clear()
	for i in 26:
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(1.0, 2.1)
		_drops.append(Vector3(cos(ang) * d, sin(ang) * d, _rng.randf_range(0.04, 0.17)))
	_blob.clear()
	for i in 40:
		_blob.append(_rng.randf_range(0.85, 1.2) if i % 3 != 0 else _rng.randf_range(1.15, 1.45))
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


## The overlay renders at the screen's real pixel size (capped).
func _fit_viewport() -> void:
	var px := size * get_viewport().get_final_transform().get_scale()
	var s := Vector2i(maxi(64, int(px.x)), maxi(64, int(px.y)))
	var cap := 2560 if big else 1600  # the corner gag is small: a cheaper picture is enough
	if s.x > cap:
		s = Vector2i(cap, int(float(cap) * s.y / s.x))
	_vp.size = s


func _set_model(model: Node3D) -> void:
	if _model != null:
		_model.queue_free()
		_model = null
	_mats.clear()
	if model == null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_model = model
	if _model.get_parent() != null:
		_model.get_parent().remove_child(_model)
	_vp.add_child(_model)
	# Every part gets the smoosh shader in its own colour (one material per colour).
	var by_src := {}
	var fur := (_model.get_meta("fur", []) as Array)
	_fur = (fur[0] as StandardMaterial3D).albedo_color if not fur.is_empty() else _colour
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var src := mi.material_override as StandardMaterial3D
		if src == null:
			continue
		if not by_src.has(src):
			var m := ShaderMaterial.new()
			m.shader = _shader
			m.set_shader_parameter("albedo", src.albedo_color)
			m.set_shader_parameter("roughness", src.roughness)
			if src.emission_enabled and src != null and not fur.has(src):
				m.set_shader_parameter("emission", src.emission * src.emission_energy_multiplier)
			by_src[src] = m
			_mats.append(m)
		mi.material_override = by_src[src]
	_turn = Basis(Vector3.UP, PI)  # its front (-Z) to the glass (+Z, where the camera is)
	if _animal == "crane":
		_turn = Basis(Vector3.UP, 0.55 * _side) * _turn  # the beak squashed sideways, not end on
	_frame_smoosh()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Measures the head in the smoosh pose, to frame the face on the glass. The
## head is the highest big ball on the body (not on a limb's pivot); its parts
## are everything around it (eyes, snout, cheeks, horn, hat); the face is those
## nearest the glass.
func _frame_smoosh() -> void:
	_pose_smoosh(0.0, 0.0)
	var h := float(_model.get_meta("h", 2.0))
	var turn := Transform3D(_turn, Vector3.ZERO)
	var limbs := {}
	var rig: Dictionary = _model.get_meta("rig", {})
	for k: String in rig:
		limbs[(rig[k] as Array)[0]] = true
	var parts: Array[AABB] = []  # posed and turned to the glass
	var rests: Array[AABB] = []  # upright, to find the head
	var head_i := -1
	var balls: Array[int] = []
	var top := float(_model.get_meta("head_top", h))
	for n in _model.get_node("Body").find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var rest := Transform3D.IDENTITY  # without the lean
		var keep := true
		var p: Node = mi
		while p != _model:
			keep = keep and (p as Node3D).visible and not limbs.has(p)
			xf = (p as Node3D).transform * xf
			if p.name != "Body":
				rest = (p as Node3D).transform * rest
			p = p.get_parent()
		if not keep:
			continue
		var r := rest * mi.get_aabb()
		parts.append(turn * xf * mi.get_aabb())
		rests.append(r)
		if mi.mesh is SphereMesh and r.get_center().y > top * 0.45:
			balls.append(rests.size() - 1)
	# The highest of the big balls (not the belly below it, nor an eye on top).
	var biggest := 0.0
	for i in balls:
		biggest = maxf(biggest, rests[i].size.x)
	for i in balls:
		if rests[i].size.x >= biggest * 0.45 and (head_i < 0 or rests[i].get_center().y > rests[head_i].get_center().y):
			head_i = i
	var head_rest := rests[head_i] if head_i >= 0 else AABB(Vector3(-0.4, h * 0.7, -0.4), Vector3(0.8, 0.8, 0.8))
	var hr := (head_rest.size.x + head_rest.size.y) * 0.25  # the Frog's is wide and flat
	var box := parts[head_i] if head_i >= 0 else turn * head_rest
	for i in parts.size():
		if rests[i].get_center().distance_to(head_rest.get_center()) < hr * 1.5:
			box = box.merge(parts[i])
	var face := AABB()
	var first := true
	for i in parts.size():
		if rests[i].get_center().distance_to(head_rest.get_center()) < hr * 1.5 and parts[i].end.z >= box.end.z - 0.3:
			face = parts[i] if first else face.merge(parts[i])
			first = false
	var ball := parts[head_i] if head_i >= 0 else box
	_head = Vector3(lerpf(ball.get_center().x, face.get_center().x, 0.5),
		lerpf(ball.get_center().y, face.get_center().y, 0.5), ball.get_center().z)
	_head_size = hr * 2.0 * 1.25
	if _animal == "crane":
		_head_size = h * 0.55  # its small head, the beak running out to the side and the long neck below
	_front = box.end.z - _head.z
	_press = clampf(_front * 0.65, 0.2, 0.55)
	if _animal in ["crane", "rhino", "elephant"]:
		_press = clampf(_front * 0.4, 0.15, 0.4)  # beak, horn and trunk would spread too far
	# The head (before it spreads) fills over half the screen's height.
	_glass = _head_size / ((BIG_FILL if big else SMALL_FILL) * tan(deg_to_rad(FOV * 0.5)))
	FighterAnim.reset(_model)


func _update() -> void:
	if _model == null:
		return
	if _t < _fly:
		_fly_off(_t / _fly)
	elif _t < _rush_at:
		_model.visible = false
		_set_glass(OFF, Vector2.ZERO, 0.0)
	else:
		_model.visible = true
		_smoosh()


## Flying off: up from where it was hit and away into the distance, tumbling and flailing.
func _fly_off(f: float) -> void:
	if is_instance_valid(_world_cam):
		_cam.global_transform = _world_cam.global_transform
		_cam.fov = _world_cam.fov
		_cam.near = _world_cam.near
		_cam.far = _world_cam.far
	_set_glass(OFF, Vector2.ZERO, 0.0)
	_model.visible = true
	# A curve: shooting up toward the camera first (it grows), then arcing away into the distance.
	var e := 1.0 - pow(1.0 - f, 1.5)
	var up := _from.origin + Vector3(0, 13.0, 3.0)
	var pos := _from.origin.lerp(up, e).lerp(up.lerp(_sky_at, e), e)
	var h := float(_model.get_meta("h", 2.0))
	var spin := Basis(_spin_axis, f * TAU * 3.2)
	var shrink := lerpf(1.0, 1.7, smoothstep(0.0, 0.12, f)) * lerpf(1.0, 0.3, e)  # a cartoon pop bigger, then away
	_model.transform = Transform3D(_from.basis.orthonormalized().scaled(Vector3.ONE * shrink), pos)
	FighterAnim.reset(_model)
	var flail := sin(_t * 46.0)
	FighterAnim.body_basis(_model, Vector3.ZERO, spin, Vector3(0.9, 1.15, 0.9), h * 0.45)
	FighterAnim.arms(_model, 2.6 + 0.5 * flail, 0.9, 2.6 - 0.5 * flail, 0.9)
	FighterAnim.wings(_model, 1.0 + 0.7 * absf(flail))
	FighterAnim.rig(_model, "leg_l", Vector3.ZERO, Vector3(0.5 * flail, 0, -0.5))
	FighterAnim.rig(_model, "leg_r", Vector3.ZERO, Vector3(-0.5 * flail, 0, 0.5))
	FighterAnim.rig(_model, "trunk", Vector3.ZERO, Vector3(1.2 + 0.4 * flail, 0, 0))
	FighterAnim.club(_model, 1.2 + 0.5 * flail, -1.4, 1.0)
	_flash(maxf(0.0, 1.0 - f * 6.0))
	var at := _cam.unproject_position(_model.global_transform * Vector3(0, h * 0.45, 0)) * _px_scale()
	if _trail.is_empty() or _trail.back().distance_to(at) > 2.0:
		_trail.append(at)
		if _trail.size() > 10:
			_trail.pop_front()
	_sky_px = _cam.unproject_position(_sky_at) * _px_scale()


## Overlay pixels to this control's units.
func _px_scale() -> Vector2:
	return size / Vector2(_vp.size)


## The smoosh pose: splayed like a starfish against the glass, wob the jelly
## wobble, drag (0..1) the arms pulled up as it slides down.
func _pose_smoosh(wob: float, drag: float) -> void:
	FighterAnim.reset(_model)
	# Upright to the glass (see _lean), so the face meets it first.
	FighterAnim.body(_model, Vector3.ZERO, Vector3(_lean() - 0.05 * wob, 0, 0.05 * wob))
	var arm := lerpf(1.9, 2.5, drag) + 0.12 * wob
	FighterAnim.arms(_model, arm, 1.25 - 0.3 * drag, arm, 1.25 - 0.3 * drag)
	FighterAnim.wings(_model, 1.0)
	FighterAnim.rig(_model, "trunk", Vector3.ZERO, Vector3(1.5 - 0.5 * drag, 0, 0.3 * wob))
	FighterAnim.rig(_model, "leg_l", Vector3.ZERO, Vector3(-0.9, 0, -0.75 - 0.1 * wob))
	FighterAnim.rig(_model, "leg_r", Vector3.ZERO, Vector3(-0.9, 0, 0.75 + 0.1 * wob))
	FighterAnim.club(_model, 0.5, -2.3, 1.0, true, 0.3 * wob)  # flung out behind a shoulder


## How far the body leans back (+) or into the glass (-) while smooshed, so the
## face, not the top of the head, meets it: the Rhino tips its horn up the
## glass, the Crane and Elephant lift beak and trunk, the Frog its wide mouth.
func _lean() -> float:
	match _animal:
		"rhino":
			return 0.3
		"frog":
			return 0.1
		"crane":
			return 0.3
		"elephant":
			return 0.15
	return -0.1


## Places the model so its head's centre is at head_at, turned by tilt (and squished) after _turn.
func _place(head_at: Vector3, tilt: Basis) -> void:
	_model.transform = Transform3D(tilt, head_at) * Transform3D(Basis.IDENTITY, -_head) * Transform3D(_turn, Vector3.ZERO)


## Rushing at the screen, then smooshed on the glass, then sliding off.
func _smoosh() -> void:
	_cam.transform = Transform3D.IDENTITY
	_cam.fov = FOV
	_cam.near = 0.05
	_cam.far = 400.0
	var half := _glass * tan(deg_to_rad(FOV * 0.5))
	# Where the head's centre sits when the face is pressed in by _press.
	var land := Vector3(_land.x * half * 2.0, _land.y * half * 2.0, -_glass + _press - _front)
	if not big:
		# Tucked into a corner, clear of the middle of the play area (and below the gauges at the top).
		var half_w := half * size.x / maxf(1.0, size.y)
		land.x = _corner.x * (half_w - _head_size * 0.9)
		land.y = _corner.y * (half - _head_size * (1.7 if _corner.y > 0.0 else 1.4))
	var hit_r := _head_size * 0.5 * size.y / (2.0 * half)
	_hit_px = _cam.unproject_position(Vector3(land.x, land.y, -_glass)) * _px_scale()
	_hit_r = hit_r
	if _t < _hit_at:
		# Falling back from where it vanished, tumbling, growing fast.
		var f := (_t - _rush_at) / _rush
		var far := _cam.project_position(_sky_px / _px_scale(), 60.0)
		var head_at := far.lerp(land - Vector3(0, 0, _press + 0.02), f * f * f)
		_pose_smoosh(sin(_t * 50.0), 0.0)
		var flail := sin(_t * 60.0)
		FighterAnim.arms(_model, 2.8 + 0.4 * flail, 1.0, 2.8 - 0.4 * flail, 1.0)
		_place(head_at, Basis(_spin_axis, (1.0 - f) * (1.0 - f) * TAU * 1.3))
		_set_glass(OFF, Vector2.ZERO, 0.0)
		_flash(0.0)
		_face_px = _cam.unproject_position(head_at) * _px_scale()
		return
	var stuck := _t - _hit_at
	var sf := clampf((stuck - _hold) / _slide, 0.0, 1.0)
	var wob := exp(-stuck * 6.0) * cos(stuck * 34.0)
	var drag := smoothstep(0.0, 0.5, sf)
	_pose_smoosh(wob, drag)
	# Pressed in, jiggling, easing off as it peels away at the bottom.
	var peel := smoothstep(0.65, 1.0, sf)
	var depth := _press * (1.0 + 0.3 * wob) * (1.0 - 0.15 * drag) - peel * (_press + 0.6)
	var drop := (half * 2.0 + _head_size) * (0.55 * sf * sf + 0.45 * sf * sf * sf * sf)
	var head_at := Vector3(land.x + sin(sf * 3.0) * 0.04 * _side * half, land.y - drop, -_glass + depth - _front)
	var tilt := Basis(Vector3.RIGHT, -1.1 * peel) * Basis(Vector3.BACK, 0.04 * wob + 0.12 * _side * sf)
	tilt = tilt.scaled(Vector3(1.0 + 0.05 * wob, 1.0 - 0.05 * wob, 1.0))
	_place(head_at, tilt)
	_set_glass(-_glass, Vector2(head_at.x, head_at.y), 2.4 + 0.6 * wob)
	_flash(0.45 * exp(-stuck * 9.0))
	_face_px = _cam.unproject_position(Vector3(head_at.x, head_at.y, -_glass)) * _px_scale()


func _set_glass(z: float, centre: Vector2, spread: float) -> void:
	for m in _mats:
		m.set_shader_parameter("glass_z", z)
		m.set_shader_parameter("centre", centre)
		m.set_shader_parameter("spread", spread)


## A white flash of the whole fighter: as it is launched, and on impact.
func _flash(k: float) -> void:
	for m in _mats:
		m.set_shader_parameter("flash", k)


## Behind the fighter: its whoosh trail flying off, then the ink splat and the smear it leaves sliding down.
func _draw() -> void:
	if _t >= _life:
		return
	if _t < _fly:
		for i in range(1, _trail.size()):
			var k := float(i) / _trail.size()
			draw_line(_trail[i - 1], _trail[i], Color(1, 1, 1, 0.55 * k), 2.0 + 12.0 * k * (1.0 - _t / _fly), true)
		return
	if _t < _hit_at:
		return
	var stuck := _t - _hit_at
	var sf := clampf((stuck - _hold) / _slide, 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.75, 1.0, sf)
	var r := _hit_r
	var c := _hit_px
	var splat := Color(_colour, 0.85 * fade)
	var grow := minf(1.0, stuck / 0.08)
	var pts := PackedVector2Array()
	for i in _blob.size():
		var ang := TAU * i / _blob.size()
		pts.append(c + Vector2(cos(ang), sin(ang)) * r * 0.95 * _blob[i] * grow)
	draw_colored_polygon(pts, splat)
	for d in _drops:
		draw_circle(c + Vector2(d.x, d.y) * r * (0.5 + 0.35 * grow), d.z * r * 0.8, splat)
	# The smear: a band in the fur's colour from where it hit down to where its face is, streaked.
	var down := _face_px.y - c.y
	if down > 4.0:
		# Greasy streaks, thick and thin, fading out toward the top.
		var w := r * 0.85
		for k in 11:
			var x := -w + w * 2.0 * (k + 0.5) / 11.0 + sin(k * 2.3) * w * 0.06
			var thick := r * (0.05 + 0.1 * absf(sin(k * 4.1)))
			var col := _fur.lerp(_colour, 0.3).darkened(0.15 * float(k % 2))
			var steps := 6
			for q in steps:
				var a := c.lerp(_face_px, float(q) / steps) + Vector2(x, 0)
				var b := c.lerp(_face_px, float(q + 1) / steps) + Vector2(x, 0)
				draw_line(a, b, Color(col, (0.08 + 0.3 * float(q + 1) / steps) * fade), thick * (0.5 + 0.5 * float(q + 1) / steps), true)


## The fighter: the overlay world, over the whole screen.
func _draw_model() -> void:
	if _t >= _life or _model == null:
		return
	_model_layer.draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)


## In front of the fighter: the twinkle where it vanished, then cracks in the glass and a streak of shine.
func _draw_glass() -> void:
	if _t >= _life:
		return
	var g := _glass_layer
	var tw := (_t - _fly) / TWINKLE
	if tw >= 0.0 and tw < 1.0:
		var pop := smoothstep(0.0, 0.15, tw) * (1.0 - smoothstep(0.3, 1.0, tw))
		var s := (46.0 if big else 34.0) * pop
		_star(g, _sky_px, s, _t * 5.0, Color(1, 0.95, 0.6, pop))
		_star(g, _sky_px, s * 0.55, -_t * 7.0 + 0.4, Color(1, 1, 1, pop))
		g.draw_circle(_sky_px, s * 0.2, Color(1, 1, 1, pop))
	if _t < _hit_at:
		return
	var stuck := _t - _hit_at
	var k := 1.0 - smoothstep(0.75, 1.0, clampf((stuck - _hold) / _slide, 0.0, 1.0))
	var r := _hit_r
	for line in _cracks:
		var pts := PackedVector2Array()
		for q in line:
			pts.append(_hit_px + q * r * 1.7)
		g.draw_polyline(pts, Color(0.1, 0.1, 0.12, 0.35 * k), 4.5, true)
		g.draw_polyline(pts, Color(1, 1, 1, 0.8 * k), 2.0, true)
	var shine := Color(1, 1, 1, 0.2 * k)
	g.draw_arc(_hit_px, r * 1.35, PI * 1.08, PI * 1.42, 18, shine, r * 0.08, true)
	g.draw_arc(_hit_px, r * 1.35, PI * 1.5, PI * 1.56, 6, shine, r * 0.08, true)


## A four-pointed twinkle star.
func _star(c: CanvasItem, at: Vector2, s: float, turn: float, col: Color) -> void:
	if s < 0.5:
		return
	var pts := PackedVector2Array()
	for i in 8:
		var ang := turn + TAU * i / 8.0
		var rad := s if i % 2 == 0 else s * 0.22
		pts.append(at + Vector2(cos(ang), sin(ang)) * rad)
	c.draw_colored_polygon(pts, col)
