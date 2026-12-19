class_name MistReveal
extends Node3D
## The Round-start run-in and reveal (client only, look only). As a Round's
## countdown begins the camera is low inside a misty bamboo forest on its own
## side of the Arena, sprinting forward: stalks whip past close by, the lone
## ones on its path lean aside, leaves flutter, light falls in shafts through
## the mist and the Arena shows ahead only as a bank of mist. At the forest's
## edge a gust (the client shakes) splits the last curtain of stalks apart, the
## mist on the screen pours away from the centre into the corners, the bank
## over the Arena is flung off it in puffs, and the camera leaps up and tilts
## down into the normal match framing, which it reaches at SETTLE before LIFE;
## the last of the mist is gone by LIFE. Both are well inside Rules.COUNTDOWN,
## so no Fighter can act while the camera is away or anything hides them.
##
## The forest is bamboo on every Arena (bamboo is the game's motif), tinted
## from the Arena's Backdrop palette: frosted on the Frozen Pond, charred with
## embers on the Volcano Rim, dark under the Lantern Raft's night sky. The one
## exception is the Sea of Clouds, high in the sky: there the camera dives in
## from above through banks of cloud (CloudRunIn) that roll apart with the
## gust, on the same timing and into the same framing.
##
## Two lengths, so it never gets tiring: FULL (the first Round a client sees
## in a match: a long sprint from deep in the forest) and QUICK (every later
## Round: a short dash through its last stalks). The forest (BambooRunIn) is
## built when a run-in starts and freed when it ends.
##
## Parts:
## - the forest, BambooRunIn: MultiMeshes of stalks, leaf sprays, leaves and
##   shafts of light (and ripples where it stands in water), lit so it has depth;
## - the veil, a screen-filling canvas shader: mist streaming outward as the
##   camera runs, light shafts, and the hole that opens to the corners;
## - the puffs, billboarded mist clouds over the Arena (one MultiMesh), a bank
##   of mist until the gust flings them outward and up;
## - the camera: drive_camera() moves the client's camera along the run and
##   blends it into wherever the client just placed it (its match framing).
##
## Call setup() once, then play() as a Round's countdown starts, and
## drive_camera() each frame after the client places its camera.

signal gust  ## the moment the forest splits and the mist is torn away (the client shakes)
signal rush(sound: String)  ## the run-in's sound, from its start (the client plays it)

## The two lengths: seconds to the gust, to the camera in its match framing
## (settle) and to the last mist gone (life); where the run starts (z0) and
## ends (run_end, seconds); how long the white-out at the start and the pour of
## the mist into the corners last.
const FULL := {"life": 2.4, "settle": 2.2, "gust": 1.0, "run_end": 1.15, "z0": 46.0, "white": 0.35, "pour": 0.95,
	"sound": "intro_rush"}
const QUICK := {"life": 1.5, "settle": 1.36, "gust": 0.36, "run_end": 0.42, "z0": 27.0, "white": 0.16, "pour": 0.7,
	"sound": "intro_rush_short"}
const LIFE := 2.4        ## the longest (FULL) run-in, start to clear
const RUN_HEIGHT := 1.7  ## the camera's height as it runs (the Arena floor is y = 0)
const RUN_FOV := 12.0    ## degrees wider while running
const DIVE_HEIGHT := 9.0  ## on the Sea of Clouds the run starts this far above RUN_HEIGHT, diving in
const REVEAL_TIME := 1.05  ## seconds for the torn edge to cross the Arena
const REVEAL_MAX := 30.0   ## metres from the centre the torn edge reaches
const PUFFS := 64
const PUFF_LIFE := 0.5
const LAYER := 0  ## under the HUD's layer (1), over the 3D world
## A Round's first snapshot comes with the Arena and Fighters being built, so
## the run-in's first frames often stall, and the snapshot itself can arrive a
## little into the countdown. Rather than skip its opening, the run-in may fall
## up to MAX_LAG behind the countdown's clock (a stalled frame moves it at most
## MAX_STEP), catching up by playing up to CATCH_UP faster. It is still over
## MAX_LAG after its life at the latest, well before Hajime.
const MAX_LAG := 0.45
const MAX_STEP := 1.0 / 30.0
const CATCH_UP := 0.35

var _t: float = LIFE
var _clock: float = LIFE  ## the countdown's clock as this client knows it (_t trails it by up to MAX_LAG)
var _p: Dictionary = FULL
var _frozen := false  ## seek(): hold a moment (the debug gallery)
var _gusted := true
var _camera: Camera3D = null
var _backdrop: Backdrop = null
var _forest: BambooRunIn = null
var _clouds: CloudRunIn = null  ## in place of the forest on the Sea of Clouds
var _hold_build := false  ## in play(): the Round's Arena is not swapped in yet
var _built_for := ""  ## the Arena the forest (or clouds) was built for
var _shaders := {}
var _layer: CanvasLayer
var _veil: ColorRect
var _veil_mat: ShaderMaterial
var _puffs: MultiMeshInstance3D
var _puff_mat: ShaderMaterial
var _puff_seed: Array[Vector4] = []  ## angle, radius, height, size
# --intro-frames <dir> (debugging): save frames while a run-in plays.
var _frames_dir := ""
var _plays := 0
var _next_frame := 0.0
var _frames: Array[Image] = []  ## held until the run-in ends, so saving does not stall it


func setup(camera: Camera3D, backdrop: Backdrop = null) -> void:
	_camera = camera
	_backdrop = backdrop
	var args := OS.get_cmdline_user_args()
	var at := args.find("--intro-frames")
	if at >= 0 and at + 1 < args.size():
		_frames_dir = args[at + 1]
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	add_child(_layer)
	_veil = ColorRect.new()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = _shader(VEIL_SHADER)
	_veil.material = _veil_mat
	_layer.add_child(_veil)
	_shaders = {"stalk": _shader(BambooRunIn.STALK_SHADER), "leaf": _shader(BambooRunIn.LEAF_SHADER),
		"shaft": _shader(BambooRunIn.SHAFT_SHADER), "ripple": _shader(BambooRunIn.RIPPLE_SHADER),
		"billow": _shader(CloudRunIn.BILLOW_SHADER), "billow_wall": _shader(CloudRunIn.wall_shader_code())}

	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for i in PUFFS:
		var r := sqrt(rng.randf()) * (Rules.ARENA_RADIUS + 3.0)
		_puff_seed.append(Vector4(rng.randf() * TAU, r, rng.randf_range(0.4, 2.4), rng.randf_range(2.2, 4.2)))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_puff_mat = ShaderMaterial.new()
	_puff_mat.shader = _shader(PUFF_SHADER)
	quad.material = _puff_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = PUFFS
	_puffs = MultiMeshInstance3D.new()
	_puffs.multimesh = mm
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 30, 120))
	add_child(_puffs)
	_apply()


static func _shader(code: String) -> Shader:
	var sh := Shader.new()
	sh.code = code % NOISE
	return sh


## Starts the run-in, already `at` seconds in (a snapshot can arrive late).
## full: the long version (a match's first Round), else the quick one.
func play(at := 0.0, full := true) -> void:
	_frozen = false
	_p = FULL if full else QUICK
	_clock = maxf(at, 0.0)
	_t = maxf(_clock - MAX_LAG, 0.0)
	_gusted = _t >= float(_p["gust"]) + 0.2  # too late for the gust's punch: just finish quietly
	_plays += 1
	_next_frame = 0.0
	_free_forest()
	if _t < 0.15:
		rush.emit(String(_p["sound"]))
	# play() comes just before the client swaps in a new Round's Arena: no
	# build yet (it would be for the old one); the next frame builds it.
	_hold_build = true
	_apply()
	_hold_build = false


## Keeps the run-in in step with the countdown's clock (a snapshot's phase
## time): a hitch or a slow frame must never let it run past Hajime, so it
## never trails the clock by more than MAX_LAG.
func sync(phase_time: float) -> void:
	if not _frozen and active():
		_clock = maxf(_clock, phase_time)
		_t = maxf(_t, _clock - MAX_LAG)


## Holds the run-in at moment t (debug gallery).
func seek(t: float, full := true) -> void:
	_frozen = true
	_p = FULL if full else QUICK
	_t = t
	_clock = t
	_gusted = true
	_apply()


func stop() -> void:
	_frozen = false
	_t = LIFE
	_clock = LIFE
	_free_forest()
	_apply()


func active() -> bool:
	return _t < float(_p["life"])


## Degrees to add to the camera's field of view: wide as the camera runs, a
## punch in with the gust, nothing once it has settled.
func fov_offset() -> float:
	var settle := float(_p["settle"])
	if _t >= settle:
		return 0.0
	var g := _t - float(_p["gust"])
	var wide := RUN_FOV * (1.0 - smoothstep(float(_p["gust"]), settle, _t))
	var punch := -5.0 * exp(-g * 7.0) * smoothstep(0.0, 0.05, g) if g > 0.0 else 0.0
	return (wide + punch) * (1.0 - smoothstep(settle - 0.15, settle, _t))


## Moves the camera along the run, blended into where the client just placed
## it (its match framing, shake included), which it reaches at settle.
func drive_camera() -> void:
	if _camera == null or _t >= float(_p["settle"]):
		return
	_camera.global_transform = camera_at(_t, _camera.global_transform)


## The camera at moment t of the run-in, ending exactly on target.
func camera_at(t: float, target: Transform3D) -> Transform3D:
	var gust_t := float(_p["gust"])
	var run_end := float(_p["run_end"])
	var settle := float(_p["settle"])
	var z0 := float(_p["z0"])
	var z1 := target.origin.z + 3.0
	# Sprinting, faster and faster, then carried on by the leap's momentum.
	var z: float
	if t < run_end:
		z = lerpf(z0, z1, pow(maxf(t, 0.0) / run_end, 1.35))
	else:
		var speed := 1.35 * (z0 - z1) / run_end
		var over := z1 - target.origin.z
		z = target.origin.z + over * exp(-(t - run_end) * speed / over)
	var steps := t * 3.4
	var bob := 0.12 * absf(sin(PI * steps))
	var weave := 0.35 * sin(t * 2.3)
	# On the Sea of Clouds: no footsteps, a dive from high above that levels
	# out by the run's end, banking gently as it glides.
	var dive := 0.0
	var stride := 0.035 * sin(PI * steps)
	if _in_clouds():
		bob = 0.0
		dive = DIVE_HEIGHT * pow(1.0 - clampf(t / run_end, 0.0, 1.0), 2.0)
		stride = 0.06 * sin(t * 1.9 + 0.5)
	# The leap: up and over, the tilt down lagging a little behind the rise.
	var rise_from := gust_t - 0.05
	var v := clampf((t - rise_from) / (settle - rise_from), 0.0, 1.0)
	var s := lerpf(smoothstep(0.0, 1.0, v), 1.0 - pow(1.0 - v, 2.5), 0.6)
	var x := lerpf(weave, target.origin.x, s)
	var pos := Vector3(x, lerpf(RUN_HEIGHT + bob + dive, target.origin.y, s), lerpf(z, target.origin.z, s * s))
	var ahead := Vector3(weave * 0.4, 1.2 + bob * 0.3 + dive * 0.2, z - 30.0) - pos
	var run_q := Basis.looking_at(ahead).get_rotation_quaternion()
	var k := smoothstep(0.0, 1.0, clampf((t - rise_from - 0.06) / (settle - rise_from - 0.06), 0.0, 1.0))
	var q := run_q.slerp(target.basis.get_rotation_quaternion(), k)
	var roll := (stride - 0.05 * sin(t * 2.3)) * (1.0 - k) + 0.06 * sin(PI * v) * (1.0 - k)
	q = q * Quaternion(Vector3.BACK, roll)
	var xf := Transform3D(Basis(q), pos)
	return xf.interpolate_with(target, smoothstep(settle - 0.3, settle, t))


func _process(delta: float) -> void:
	if _veil == null or (_t >= float(_p["life"]) and not _veil.visible):
		return
	advance(delta)
	if not _gusted and _t >= float(_p["gust"]):
		_gusted = true
		gust.emit()
	_apply()
	_save_frame()


## Moves the run-in on by a frame of delta seconds, trailing the countdown's
## clock after a stall and catching up (see MAX_LAG).
func advance(delta: float) -> void:
	if _frozen:
		return
	_clock += delta
	var behind := clampf((_clock - _t) / MAX_LAG, 0.0, 1.0)
	_t = maxf(_t + minf(delta, MAX_STEP) * (1.0 + CATCH_UP * behind), _clock - MAX_LAG)


## The torn edge's radius g seconds after the gust: a violent burst, slowing.
static func reveal_radius(g: float) -> float:
	var u := clampf(g / REVEAL_TIME, 0.0, 1.0)
	return REVEAL_MAX * (1.0 - pow(1.0 - u, 2.4))


## When (seconds after the gust) the torn edge reaches radius r.
static func reveal_reaches(r: float) -> float:
	var f := clampf(r / REVEAL_MAX, 0.0, 0.999)
	return REVEAL_TIME * (1.0 - pow(1.0 - f, 1.0 / 2.4))


func _free_forest() -> void:
	if _forest != null:
		_forest.queue_free()
		_forest = null
	if _clouds != null:
		_clouds.queue_free()
		_clouds = null
	_built_for = ""


## The Sea of Clouds dives in through cloud rather than running through bamboo.
func _in_clouds() -> bool:
	return _backdrop != null and _backdrop.arena_id == "cloud_sea"


func _apply() -> void:
	if _veil == null:  # not set up (a test)
		return
	var life := float(_p["life"])
	var on := _t < life and _camera != null
	_veil.visible = on
	_puffs.visible = on
	if not on:
		_free_forest()
		return
	var gust_t := float(_p["gust"])
	var g := _t - gust_t
	var fade := 1.0 - smoothstep(life - 0.3, life, _t)
	if _backdrop != null and _built_for != _backdrop.arena_id:
		# The Arena changed while one is built: rebuild for the one showing.
		_free_forest()
	if _forest == null and _clouds == null and _backdrop != null and g < 0.6 and not _hold_build:
		# Built on the first frame it shows, so it takes the Round's Arena palette.
		_built_for = _backdrop.arena_id
		if _in_clouds():
			_clouds = CloudRunIn.new()
			_clouds.name = "CloudRunIn"
			add_child(_clouds)
			_clouds.build(_backdrop, float(_p["z0"]) + 6.0, _shaders, GameSettings.particle_density() < 1.0)
		else:
			_forest = BambooRunIn.new()
			_forest.name = "BambooRunIn"
			add_child(_forest)
			_forest.build(_backdrop, float(_p["z0"]) + 6.0, _backdrop.leaf_spray_mesh(), _shaders)
		_tint()
	var shafts := smoothstep(0.05, 0.4, _t) * (1.0 - smoothstep(gust_t, gust_t + 0.35, _t))
	if _forest != null:
		_forest.update(_camera.global_position, g, 1.0 - smoothstep(float(_p["settle"]) - 0.45, float(_p["settle"]), _t), _t,
			0.35 + 0.65 * shafts)
	if _clouds != null:
		_clouds.update(g, 1.0 - smoothstep(float(_p["settle"]) - 0.45, float(_p["settle"]), _t), _t, shafts)
	var vp := _veil.get_viewport_rect().size
	_veil_mat.set_shader_parameter("aspect", vp.x / maxf(vp.y, 1.0))
	_veil_mat.set_shader_parameter("t", _t)
	_veil_mat.set_shader_parameter("white", 1.0 - smoothstep(0.0, float(_p["white"]), _t))
	# Light while running (the forest fades into its own mist with depth), thickening for the gust.
	_veil_mat.set_shader_parameter("haze", 0.24 + 0.48 * smoothstep(gust_t - 0.45, gust_t, _t))
	# The mist streams outward as the camera runs, then pours off with the gust.
	var run_z := float(_p["z0"]) - _camera.global_position.z
	_veil_mat.set_shader_parameter("flow", run_z * 0.07 + (2.2 * g + 1.5 * g * g if g > 0.0 else 0.0))
	var pour := clampf(g / float(_p["pour"]), 0.0, 1.0)
	_veil_mat.set_shader_parameter("open", 0.05 + 2.1 * (1.0 - pow(1.0 - pour, 2.2)) if g > 0.0 else -1.0)
	_veil_mat.set_shader_parameter("shafts", 0.45 * shafts)  # the forest's own shafts do most of it
	_veil_mat.set_shader_parameter("flash", exp(-g * 12.0) * 0.3 if g > 0.0 else 0.0)
	_veil_mat.set_shader_parameter("fade", fade)
	_place_puffs(g, 0.35 * _t)


## The colours of this Arena's mist and light, from the Backdrop palette.
func _tint() -> void:
	var mist := _backdrop.colour("mist")
	var shade := _backdrop.colour("mist_shade")
	var light := _backdrop.colour("sky_horizon").lerp(Color.WHITE, 0.55)
	_veil_mat.set_shader_parameter("mist_col", mist)
	_veil_mat.set_shader_parameter("shade_col", shade.lerp(mist, 0.25))
	_veil_mat.set_shader_parameter("ink_col", _backdrop.colour("deep").lerp(Color("15181a"), 0.5))
	_veil_mat.set_shader_parameter("light_col", light)
	_puff_mat.set_shader_parameter("light_col", mist.lerp(Color.WHITE, 0.3))
	_puff_mat.set_shader_parameter("shade_col", shade)


## The puffs sit swirling slowly over the floor, a bank of mist, until the
## torn edge reaches them after the gust, then fly outward and up, swelling
## and thinning.
func _place_puffs(g: float, swirl: float) -> void:
	var mm := _puffs.multimesh
	for i in PUFFS:
		var s := _puff_seed[i]
		var ang := s.x + swirl / (1.0 + s.y * 0.12)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var pos := dir * s.y + Vector3.UP * s.z
		var size := s.w
		var alpha := 0.7
		var since := g - reveal_reaches(s.y) - 0.02
		if since > 0.0:
			var k := since / PUFF_LIFE
			alpha = 0.0
			if k < 1.0:
				# Flung: fast at first, the drag of the air slowing it.
				pos += dir * (14.0 * (1.0 - exp(-since * 3.0)) / 3.0) + Vector3.UP * (5.0 * since)
				size *= 1.0 + 1.6 * k
				alpha = 0.7 * (1.0 - k) * (1.0 - k)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * 1.5, size, size)), pos))
		mm.set_instance_custom_data(i, Color(alpha, float(i) * 0.137, ang, 0.0))


## --intro-frames <dir>: a frame every 0.1 s of a run-in, saved once it ends.
func _save_frame() -> void:
	if _frames_dir == "" or _frozen:
		return
	if _t < float(_p["life"]) and _t >= _next_frame:
		_next_frame = _t + 0.1
		var img := get_viewport().get_texture().get_image()
		img.set_meta("t", _t)
		_frames.append(img)
	elif _t >= float(_p["life"]) and not _frames.is_empty():
		for img in _frames:
			var path := "%s/intro_p%d_%04dms.png" % [_frames_dir, _plays, int(float(img.get_meta("t")) * 1000.0)]
			img.save_png(path)
		print("[client] %d intro frames saved to %s" % [_frames.size(), _frames_dir])
		_frames.clear()


## Value noise and fBm shared by the run-in's shaders (BambooRunIn's too).
const NOISE := """
float mh(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float mn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(mh(i), mh(i + vec3(1, 0, 0)), f.x), mix(mh(i + vec3(0, 1, 0)), mh(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(mh(i + vec3(0, 0, 1)), mh(i + vec3(1, 0, 1)), f.x), mix(mh(i + vec3(0, 1, 1)), mh(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int k = 0; k < 5; k++) {
		s += a * mn(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.97;
}
"""


## The screen's mist. Before the gust: banks streaming outward from the
## centre as the camera runs (a tunnel of mist, thicker at the edges and pooled
## low), shafts of light slanting in from the upper left, and a white-out at
## the very start. After it: a hole opens from the centre and the mist, piled
## at its ragged ink-edged rim, pours off into the corners.
const VEIL_SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform float aspect = 1.777;
uniform float t = 0.0;
uniform float white = 0.0;
uniform float haze = 0.5;
uniform float flow = 0.0;
uniform float open = -1.0;
uniform float shafts = 0.0;
uniform float flash = 0.0;
uniform float fade = 1.0;
uniform vec4 mist_col : source_color = vec4(0.96, 0.89, 0.74, 1.0);
uniform vec4 shade_col : source_color = vec4(0.71, 0.67, 0.57, 1.0);
uniform vec4 ink_col : source_color = vec4(0.1, 0.11, 0.12, 1.0);
uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);

%s

void fragment() {
	vec2 c = (SCREEN_UV - 0.5) * vec2(aspect, 1.0);
	float r = length(c) / (0.5 * length(vec2(aspect, 1.0)));  // 0 centre, 1 corner
	vec2 rd = c / max(length(c), 0.0001);
	float lr = log(r + 0.05);
	// The tunnel: banks and long streaks streaming outward.
	float bank = fbm(vec3(rd * 2.2, lr * 1.6 - flow));
	float st = fbm(vec3(rd * 6.5 + 3.0, lr * 0.7 - flow * 0.9));
	float wisp = smoothstep(0.5, 0.8, fbm(vec3(rd * 4.0 + 7.0, lr * 2.4 - flow * 1.5 + t * 0.3)));
	float run = haze * (0.2 + 0.8 * smoothstep(0.3, 0.75, bank)) * mix(0.35, 1.0, smoothstep(0.15, 0.95, r));
	run += haze * 0.45 * smoothstep(0.6, 1.0, SCREEN_UV.y);
	run = max(run, wisp * 0.4 * haze);

	// The hole, opening from the centre out past the corners.
	float poured = 0.0;
	float alpha = run;
	float rim = 0.0;
	if (open > -0.5) {
		float edge = open + (bank - 0.5) * 0.45 + (st - 0.5) * 0.35;
		float soft = 0.06 + 0.1 * clamp(open, 0.0, 1.0);
		float outside = smoothstep(edge - soft, edge + soft, r);
		rim = exp(-pow((r - edge - soft) / 0.07, 2.0)) * smoothstep(0.1, 0.35, open);
		// What is left is piled thick and streaked toward the corners.
		poured = outside * mix(0.7, 1.0, smoothstep(0.35, 0.7, st));
		alpha = max(run, poured * 0.92) * outside + rim * 0.5;
	}
	vec3 col = mix(mist_col.rgb, shade_col.rgb, smoothstep(0.35, 0.8, bank) * 0.75);
	col = mix(col, mix(shade_col.rgb, ink_col.rgb, 0.3), smoothstep(0.6, 0.78, st) * 0.5 * smoothstep(0.0, 0.3, poured));
	col = mix(col, mist_col.rgb * 1.05, wisp * 0.4);
	// The rim: a dry-brush ink edge.
	col = mix(col, ink_col.rgb, rim * smoothstep(0.5, 0.72, st) * 0.3);
	// Ink-wash vignette while running.
	float vig = smoothstep(0.7, 1.05, r) * (open > -0.5 ? 0.0 : 1.0);
	col = mix(col, shade_col.rgb * 0.7, vig * 0.5);
	alpha = max(alpha, vig * 0.55 * haze);

	// Light shafts slanting in from above the upper left.
	vec2 v = SCREEN_UV * vec2(aspect, 1.0) - vec2(0.3 * aspect, -0.45);
	float a = atan(v.x, v.y);
	float beams = smoothstep(0.45, 0.75, fbm(vec3(a * 7.0, t * 0.12, 2.0)));
	beams *= smoothstep(1.9, 0.5, length(v)) * (0.6 + 0.4 * fbm(vec3(v * 2.0, t * 0.4)));
	float shaft = shafts * beams;
	col = mix(col, light_col.rgb, clamp(shaft * 1.4 / max(alpha + shaft, 0.001), 0.0, 1.0));
	alpha = max(alpha, shaft * 0.6);

	col = mix(col, mist_col.rgb * 1.04, white);
	alpha = max(alpha, white);
	col = mix(col, vec3(1.0), flash * (1.0 - poured));
	alpha = max(alpha, flash * 0.35);
	COLOR = vec4(col, clamp(alpha * fade, 0.0, 1.0));
}
"""

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 light_col : source_color = vec4(0.95, 0.94, 0.91, 1.0);
uniform vec4 shade_col : source_color = vec4(0.62, 0.65, 0.69, 1.0);

varying vec4 cd;

%s

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	cd = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 c = UV - 0.5;
	float n = fbm(vec3(UV * 3.0, cd.y * 7.0));
	float blob = smoothstep(0.5, 0.15, length(c) + (n - 0.5) * 0.45);
	float shade = smoothstep(0.3, 0.8, n);
	ALBEDO = mix(light_col.rgb, shade_col.rgb, clamp(shade * 0.7 + c.y * 0.3, 0.0, 1.0));
	ALPHA = clamp(cd.x * blob * (0.6 + 0.4 * n), 0.0, 1.0);
}
"""
