class_name NianBossView
extends BossView
## How the Marionette Nian looks (client only, look only; docs/boss-nian.md).
## Draws the snapshot's "boss" array (NianBoss.to_snapshot): the puppet on the
## stage, its five green cables running from its limbs up into the night sky
## (a cut one drops away, and all fall slack when it collapses), its shadow on
## the paper screen at the back striking each pose a beat before the puppet
## does (the shadow Telegraph), the ground marks of what is coming (a swipe's
## arc, a stomp's reach and its Quake rings, the horn charge's lane, the
## dance's circle, a Cable lash's lane), and on its defeat a huge green eye
## opening in the clouds above the arena.
##
## Its model, assets/bosses/nian.glb (nodes leg_fl, leg_fr, leg_hl, leg_hr,
## head, each with a string attach point string_fl .. string_head; clips Idle,
## Swipe_L, Swipe_R, Stomp_L, Stomp_R, HornCharge, Dance, Flinch, Rage,
## Collapse; HornRun and Cower if it has them), is used when it loads, at game
## size with its origin on the floor under its middle and its front -Z; until
## then a code model with the same nodes stands in. A cut limb plays the
## model's LimbCut_<limb> then LimbLimp_<limb> over the main clip, or without
## them hangs limp (turned on its node after the clip). The paper screen is the arena view's node "PaperScreen" (see
## arena_views/puppet_stage.gd); without one it puts up its own. Its sounds
## are by event (Rules: the spec's sound table), an older sound standing in
## while one is missing.
##
## How it moves: the clips are sampled by hand (not played by the
## AnimationPlayer) on the sim's own clock, so each blow lands on the sim's
## strike tick: while the shadow tells a move the puppet slowly leans into the
## move's coil (COIL_AT) and shivers, its string drawing taut; on the Pose it is
## yanked into the full coil and held, trembling, then let go so the clip's
## blow (STRIKE_AT) lands as the sim strikes. Every change of clip cross-fades
## from the pose on screen. It turns on a spring, swings on its strings like a
## pendulum when it starts, stops or turns, squashes on its blows, glides out
## rollback corrections, and is reined back from the rim so its head stays on
## the stage. The ground marks are soft ink-and-paper shapes (INK_SHADER).

const GLB := "res://assets/bosses/nian.glb"
const LIMB_NODES: Array[String] = ["leg_fl", "leg_fr", "leg_hl", "leg_hr", "head"]
const ATTACH_NODES: Array[String] = ["string_fl", "string_fr", "string_hl", "string_hr", "string_head"]
## The clip for each NianBoss.Act ("" plays its move's clip).
const NIAN_CLIPS := ["Idle", "Idle", "", "", "", "", "", "Idle", "Flinch", "Rage", "Collapse"]
const NIAN_LOOPS := ["Idle", "Dance", "HornRun", "Cower"]
## The model's clip run while it is yanked along the lane (HornCharge, the
## wind-up, stands in), and the one it cowers in after its Flinch jump.
const RUN_CLIP := "HornRun"
const COWER_CLIP := "Cower"
## Per-limb overlays (keying only that limb's nodes): the one-shot flop as
## its string is cut, then the looping dangle; played over the main clip.
const CUT_CLIP := "LimbCut_%s"
const LIMP_CLIP := "LimbLimp_%s"
const CABLE_COL := Color("3dff8c")
const CABLE_TAUT := Color("c8ffe0")
## How high the cables run into the sky (m above the arena).
const SKY_Y := 26.0
const CABLE_RADIUS := 0.07
const LACQUER := Color("b3261e")
const GOLD := Color("d9a441")
const BRASS := Color("a8823a")
const LASH_COL := Color(0.24, 1.0, 0.55)
const SHADOW_COL := Color(0.08, 0.05, 0.04)
## The ground marks' inks on the pale boards: cinnabar washes, a hotter fill
## as the blow nears, and dark red-brown strokes for the blows and Quake rings.
const INK := Color(0.78, 0.12, 0.06)
const INK_HOT := Color(0.98, 0.34, 0.08)
const INK_DARK := Color(0.42, 0.08, 0.04)
## Where it puts its own paper screen if the arena has none.
const OWN_SCREEN_SIZE := Vector2(Rules.PUPPET_SCREEN_WIDTH, Rules.PUPPET_SCREEN_HEIGHT)
## Its shadow figure's unit (about a metre of the puppet) as a share of the
## paper's height: the figure stands about 0.6 of it tall, below the HUD's Boss bar.
const SHADOW_UNIT := 0.12
## The shadow-puppet silhouette (with the .glb): a second Nian posed in its own
## little world and drawn flat from its side (SHADOW_YAW off a pure profile, so
## its far legs peek out) by an orthographic camera SHADOW_VIEW m tall, its feet
## SHADOW_FLOOR m above the view's bottom, into a SHADOW_TEX texture laid on the
## paper as one quad from SHADOW_BOTTOM to SHADOW_TOP of the paper's height (the
## HUD's Boss bar covers the rest).
const SHADOW_TEX := Vector2i(640, 384)
const SHADOW_VIEW := 9.2
const SHADOW_FLOOR := 0.35
const SHADOW_YAW := 0.22
const SHADOW_BOTTOM := 0.0
const SHADOW_TOP := 0.6
## Its jerk into a told pose (s, ease-out-back of this strength), the pose
## pushed this much past the clip's coil so it reads, and the ease back to
## mirroring the puppet (s).
const SHADOW_JERK := 0.11
const SHADOW_JERK_BACK := 2.2
const SHADOW_EXAGGERATE := 1.45
const SHADOW_EASE := 0.16
## The flat card turning over when it changes the way it faces (s).
const SHADOW_FLIP := 0.14
## The shadow's band on the paper: its top just under the HUD's Boss bar
## (SHADOW_HUD_GAP px below it), kept between SHADOW_BAND_MIN and SHADOW_TOP of
## the paper's height, easing at SHADOW_BAND_EASE /s as the camera moves; and
## how far across the paper it travels (a share of the paper's width each side).
const SHADOW_HUD_GAP := 6.0
const SHADOW_BAND_MIN := 0.3
const SHADOW_BAND_EASE := 4.0
const SHADOW_ACROSS := 0.27
## A found-out lie's glitch green.
const SHADOW_LIE := Color(0.1, 0.75, 0.38)
## Lamp-black on the glowing paper, and the hot flush of its last beat.
const SHADOW_INK := Color(0.1, 0.055, 0.035)
const SHADOW_HOT := Color(0.42, 0.05, 0.02)
## Each told pose: the clip it holds, when in it (-1: played on, looping), and
## how far past it the pose is pushed (SHADOW_EXAGGERATE for the rest): a
## swipe's paw flung out low, a stomp's rear, the horn's head-down lunge.
const SHADOW_POSES := {"swipe_fl": ["Swipe_L", 0.76], "swipe_fr": ["Swipe_R", 0.76], "stomp_hl": ["Stomp_L", 0.77, 1.0],
	"stomp_hr": ["Stomp_R", 0.77, 1.0], "horn": ["HornCharge", 0.72], "dance": ["Dance", -1.0]}
## Drawn into the shadow texture: flat, its depth from the paper in red (0 at
## the near side, 1 at the far one) so far limbs fall paler and softer.
const SHADOW_FLAT_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 toward_cam = vec3(1.0, 0.0, 0.0);
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	ALBEDO = vec3(clamp(0.5 - dot(world, toward_cam) * 0.32, 0.0, 1.0), 0.0, 0.0);
}
"""
## The silhouette on the paper: a crisp core, a lamp's soft penumbra round it
## (wider as the flame flares), far parts paler and softer.
const SHADOW_PAPER_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec4 ink = vec4(0.01, 0.004, 0.002, 1.0);  // linear (set from GDScript)
uniform vec3 far_ink = vec3(0.16, 0.085, 0.045);  // linear
uniform float soft = 0.008;
uniform float aspect = 1.667;
void fragment() {
	vec4 c = texture(mask, UV);
	float pen = 0.0;
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 0.5236 + 0.26;
		vec2 o = vec2(cos(a), sin(a) * aspect) * soft;
		vec4 s1 = texture(mask, UV + o * 0.5);
		vec4 s2 = texture(mask, UV + o);
		pen += s1.a + s2.a;
	}
	pen /= 24.0;
	// The lamp's wide falloff: a faint dusk round the figure, which also keeps
	// the paper's bloom from washing the shadow out.
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		halo += texture(mask, UV + vec2(cos(a), sin(a) * aspect) * soft * 5.0).a;
	}
	halo /= 8.0;
	// The texture holds it sRGB-encoded: back to the depth written.
	float far = c.a > 0.01 ? pow(clamp(c.r / c.a, 0.0, 1.0), 2.2) : 0.0;
	float pale = smoothstep(0.58, 0.85, far);
	// Far parts: their own edge softened toward the penumbra, and lighter. The
	// paper behind glows far past white, so the core is drawn fully opaque.
	float core = mix(c.a, smoothstep(0.15, 0.85, pen), pale * 0.6);
	float a = max(max(core, pen * pen * 0.5), halo * 0.28);
	ALBEDO = mix(ink.rgb, far_ink, pale);
	ALPHA = clamp(a * ink.a, 0.0, 1.0);
}
"""
## A cable: solid green at the limb, fading out as it climbs into the sky.
const CABLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(0.24, 1.0, 0.55, 1.0);
// Its wear (0 whole .. 1 nearly cut): twisted strands showing, nicks of broken
// strand along it, flickering at nick_rate a second; flash: white when struck.
uniform float wear = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;
uniform float nick_rate = 7.0;
float h1(float x) {
	return fract(sin(x * 91.7 + seed * 13.1) * 43758.5453);
}
void fragment() {
	float strand = 0.7 + 0.3 * sin(UV.x * 6.2832 * 3.0 + UV.y * 260.0);
	float cell = floor(UV.y * 140.0);
	float nick = step(1.0 - wear * 0.5, h1(cell + floor(TIME * nick_rate) * 3.7));
	ALBEDO = mix(col.rgb * mix(1.0, strand, wear), vec3(1.0), clamp(flash, 0.0, 1.0));
	ALPHA = col.a * smoothstep(0.0, 0.75, UV.y) * (1.0 - nick * 0.85 * (1.0 - flash));
}
"""
## The green eye: where it opens (above the paper screen) and its size.
const EYE_AT := Vector3(0.0, 9.0, -5.0)
const EYE_SIZE := 4.0
## Its clips' own beats (s into the clip; art/blender/bosses/nian.py): where a
## move's coil is fully drawn (held through the Pose) and where its blow lands
## (the script's STRIKES), which the view puts on the sim's strike tick.
const COIL_AT := {"Swipe_L": 0.62, "Swipe_R": 0.62, "Stomp_L": 0.77, "Stomp_R": 0.77, "HornCharge": 0.47, "Dance": 0.0}
const STRIKE_AT := {"Swipe_L": 0.70, "Swipe_R": 0.70, "Stomp_L": 0.85, "Stomp_R": 0.85, "HornCharge": 0.78, "Dance": 0.0}
## How far into the coil it leans while only its shadow tells the move (0..1).
const TELL_COIL := 0.5
## Cross-fades between clips (s): a smooth one, and a string's yank, which
## overshoots a touch (ease-out-back of this strength).
const FADE := 0.22
const SNAP_FADE := 0.15
const SNAP_BACK := 1.4
## Turning: a spring (natural frequency rad/s, damping ratio) a little under
## damped, so a yank round overshoots and settles as on strings. A target turning
## faster than TURN_JUMP rad/s is a sudden re-aim, travelled, not followed.
const TURN_FREQ := 11.0
const TURN_DAMP := 0.68
const TURN_JUMP := 12.0
## Swinging on its strings: a damped pendulum hung PIVOT_Y above the floor
## (natural frequency rad/s, damping ratio), kicked SWING_KICK rad/s for every m/s
## its speed changes (and SWING_TURN for every rad/s its turning changes).
const PIVOT_Y := 6.0
const SWING_FREQ := 4.2
const SWING_DAMP := 0.3
const SWING_KICK := 0.022
const SWING_TURN := 0.012
const SWING_MAX := 0.2
## Squash and stretch on its blows (spring frequency, damping) and the kick of each.
const SQUASH_FREQ := 20.0
const SQUASH_DAMP := 0.35
const SQUASH_KICK := {"stomp": 3.2, "swipe": 1.4, "charge": -1.8, "pose": -1.4, "dance": 1.2}
## A jump in its spot further than it could move in a frame (MAX_SPEED m/s plus
## JUMP_SLACK m) is a rollback correction: it glides out at GLIDE_BACK /s.
const MAX_SPEED := 22.0
const JUMP_SLACK := 0.3
const GLIDE_BACK := 9.0
## The rim: its snout is kept RIM_KEEP m inside the floor's edge by reining the
## puppet back on its strings (at most PULL_MAX m) and lifting its head (at most
## LIFT_MAX rad); SNOUT is how far the head's meshes reach in front of the head
## node when the model has none to measure.
const RIM_KEEP := 0.35
const PULL_MAX := 1.1
const LIFT_MAX := 0.45
const SNOUT := 2.0
## The ground marks: soft ink washes with a brushed rim, and brush strokes, on
## the floor (cut at the floor's edge). UV.x runs -1..1 across a shape (1 at its
## outline), UV.y along it in metres (the brush's grain); UV2.x is a second
## outline coordinate (a fan's sides, a lane's ends) and UV2.y the rim's width as
## a share of the shape (1: the whole shape is one stroke).
const INK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float floor_r = 99.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return 0.5 * noise(p) + 0.3 * noise(p * 2.3 + 7.1) + 0.2 * noise(p * 5.1 + 3.3);
}
void fragment() {
	if (length(world.xz) > floor_r) {
		discard;
	}
	float n = fbm(world.xz * 1.6);
	float grain = noise(vec2(UV.y * 0.9, UV.x * 6.5));
	bool stroke = UV2.y > 0.999;
	float rw = stroke ? 0.35 : UV2.y;
	float e = max(abs(UV.x), abs(UV2.x));
	float ragged = e + (n - 0.5) * rw * 0.8 + (stroke ? (grain - 0.5) * 0.3 : 0.0);
	float body = 1.0 - smoothstep(1.0 - rw * 0.35, 1.0, ragged);
	float a;
	float hot = 0.0;
	if (stroke) {
		a = body * (0.72 + 0.28 * grain) * (0.85 + 0.3 * n);
	} else {
		float rim = smoothstep(1.0 - rw * 1.6, 1.0 - rw * 0.55, ragged) * body;
		float glow = mix(0.42, 0.8, e * e) * (0.8 + 0.4 * n);
		a = max(glow * body, rim * (0.8 + 0.2 * grain));
		hot = rim;
	}
	ALBEDO = mix(COLOR.rgb, COLOR.rgb * 0.45, hot * 0.75);  // the rim inked darker
	ALPHA = clamp(COLOR.a * a, 0.0, 1.0);
}
"""

var _ground: ImmediateMesh
var _glb := false
var _limbs: Array[Node3D] = []       ## leg_fl .. head (the .glb's or the code model's)
var _limb_rest: Array[Basis] = []
var _attach: Array[Node3D] = []      ## string_fl .. string_head
var _cables: Array[MeshInstance3D] = []
var _cable_mat: ShaderMaterial
var _taut_mat: ShaderMaterial
var _cut := PackedByteArray()        ## strings seen cut
var _falling: Array[Dictionary] = [] ## dropped cable pieces: {"node", "vel", "spin", "age"}
var _screen: Node3D = null
var _shadow_im: ImmediateMesh = null
var _shadow_node: MeshInstance3D = null
var _shadow_dir := 1.0               ## which way its shadow faces on the paper (+1: right)
var _shadow_seen := false
var _eye: Node3D = null
var _eye_open := 0.0
var _eye_on := false
var _eye_lid: Array[MeshInstance3D] = []
var _rattle := 0.0                   ## seconds of a flinch's rattle left
var _limp := PackedFloat32Array()    ## how limp each limb hangs now (0..1, eased)
var _code_body: Node3D = null
## Seconds since each limb's string was seen cut (the .glb's overlays), -1: on.
var _cut_age := PackedFloat32Array()
## The flinch clip has run through (Cower follows).
var _flinch_age := 0.0
var _ground_mat: ShaderMaterial
## Sampling the clips by hand: the nodes they key (with their rest), each
## clip's tracks as [node index, track type, track], the pose being built, a
## layer to blend in, and the pose a cross-fade starts from.
var _pose_nodes: Array[Node3D] = []
var _rest_p: Array[Vector3] = []
var _rest_r: Array[Quaternion] = []
var _rest_s: Array[Vector3] = []
var _tracks := {}
var _pp: Array[Vector3] = []
var _pr: Array[Quaternion] = []
var _ps: Array[Vector3] = []
var _lp: Array[Vector3] = []
var _lr: Array[Quaternion] = []
var _ls: Array[Vector3] = []
var _fp: Array[Vector3] = []
var _fr: Array[Quaternion] = []
var _fs: Array[Vector3] = []
var _fade := 1.0        ## how far through the cross-fade (1: done)
var _fade_len := FADE
var _fade_snap := false
var _idle_t := 0.0      ## the Idle clip runs on, never restarting
var _last_act := -1
var _yaw_v := 0.0
var _want_prev := 0.0
var _swing := Vector2.ZERO    ## pitch (about its x), roll (about its z), rad
var _swing_v := Vector2.ZERO
var _vel := Vector2.ZERO
var _prev_raw := Vector2.ZERO
var _has_prev := false
var _raw_at := Vector2.ZERO
var _pos_err := Vector2.ZERO  ## a rollback correction still gliding out
var _squash := 0.0
var _squash_v := 0.0
var _shiver := 0.0
var _pull := 0.0
var _lift := 0.0
var _snout := SNOUT
## How far its snout would reach past the floor's edge before it is reined in (m; for checks).
var snout_over := 0.0
## The tell's whole length (shadow and pose, s), for how near the strike is.
var _tell_total := 1.45
var _cable_mats: Array[ShaderMaterial] = []
var _tension := PackedFloat32Array()
## The shadow figure's pose, eased toward the pose it strikes: tilt, lift, head drop, then the four feet.
var _fig := PackedFloat32Array()
var _grow := 0.0  ## the shadow's shapes are drawn this much bigger (its soft edge)
## The silhouette shadow (with the .glb; see SHADOW_TEX): its little world and
## camera, its puppet (nodes matching _pose_nodes, its string points), the quad
## on the paper, which limb each posed node hangs from (-1: none), the told pose
## it holds ("" mirrors the puppet), the pose it eases from, and the card's turn.
var _sh_vp: SubViewport = null
var _sh_cam: Camera3D = null
var _sh_model: Node3D = null
var _sh_nodes: Array[Node3D] = []
var _sh_attach: Array[Node3D] = []
var _sh_quad: MeshInstance3D = null
var _sh_mat: ShaderMaterial = null
var _sh_limb_of := PackedInt32Array()
var _sh_key := "-"
var _sh_blend := 1.0
var _sh_snap := false
var _sh_from_p: Array[Vector3] = []
var _sh_from_r: Array[Quaternion] = []
var _sh_from_s: Array[Vector3] = []
var _sh_p: Array[Vector3] = []
var _sh_r: Array[Quaternion] = []
var _sh_s: Array[Vector3] = []
var _sh_face := 1.0     ## the card's turn: +1 facing right on the paper, -1 left, between while it turns
var _sh_jolt := 0.0     ## a kick of the whole card as it jerks into a pose (eases out)
var _sh_facing := Vector2(0, -1)  ## the puppet's facing on the stage (x, z)
## The band of paper clear of the HUD (paper y of its top, eased), where the
## shadow stands, and the shadow's spot across the paper (for the routine glyphs).
var _sh_band := 0.0
var _sh_cx := 0.0
var _sh_hud: Control = null


func _build() -> void:
	_rng.seed = 404
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.9, 0.85, 0.75, 0.55)
	_wood_mat = ModelKit.mat(Color("7a4a2a"))
	_ground = ImmediateMesh.new()
	var gm := MeshInstance3D.new()
	gm.mesh = _ground
	var ink := Shader.new()
	ink.code = INK_SHADER
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = ink
	gm.material_override = _ground_mat
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gm.top_level = true
	add_child(gm)
	_stars = Node3D.new()
	_stars.visible = false
	add_child(_stars)
	if not _load_glb():
		_code_nian()
	_set_overlay(_body)
	var cable_shader := Shader.new()
	cable_shader.code = CABLE_SHADER
	_cable_mat = ShaderMaterial.new()
	_cable_mat.shader = cable_shader
	_cable_mat.set_shader_parameter("col", CABLE_COL)
	_taut_mat = ShaderMaterial.new()
	_taut_mat.shader = cable_shader
	_taut_mat.set_shader_parameter("col", CABLE_TAUT)
	for k in NianBoss.STRINGS:
		var c := MeshInstance3D.new()
		c.mesh = ModelKit.cyl(CABLE_RADIUS, CABLE_RADIUS, 1.0)
		var m := ShaderMaterial.new()  # its own, to draw taut by degrees
		m.shader = cable_shader
		m.set_shader_parameter("col", CABLE_COL)
		_cable_mats.append(m)
		_tension.append(0.0)
		c.material_override = m
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.top_level = true
		add_child(c)
		_cables.append(c)
		_cut.append(0)
		_limp.append(0.0)
		_cut_age.append(-1.0)


static func _vertex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


## The .glb with its limb and string nodes found; false if missing or wrong.
func _load_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var ps := load(GLB) as PackedScene
	if ps == null:
		push_error("NianBossView: %s does not load; the code model stands in" % GLB)
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var limbs: Array[Node3D] = []
	var attach: Array[Node3D] = []
	for k in NianBoss.STRINGS:
		limbs.append(inst.find_child(LIMB_NODES[k], true, false) as Node3D)
		attach.append(_attach_point(inst, ATTACH_NODES[k]))
	if anim == null or not anim.has_animation("Idle") or attach.has(null):
		push_error("NianBossView: %s lacks its clips or string points; the code model stands in" % GLB)
		inst.free()
		return false
	_anim = anim
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.stop()  # never played: _play_glb samples its clips
	for clip: String in NIAN_LOOPS:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_model = inst
	_body.add_child(inst)
	_limbs = limbs
	for n: Node3D in _limbs:
		_limb_rest.append(n.basis if n != null else Basis())
	_attach = attach
	_cache_clips()
	_snout = _measure_snout(limbs[NianBoss.HEAD])
	_glb = true
	return true


## Every clip's transform tracks, resolved once to the nodes they key.
func _cache_clips() -> void:
	var root := _anim.get_node_or_null(_anim.root_node)
	var index := {}
	for clip in _anim.get_animation_list():
		var anim := _anim.get_animation(clip)
		var list: Array = []
		for t in anim.get_track_count():
			var ty := anim.track_get_type(t)
			if ty != Animation.TYPE_POSITION_3D and ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_SCALE_3D:
				continue
			var node := root.get_node_or_null(NodePath(String(anim.track_get_path(t)).get_slice(":", 0))) as Node3D \
				if root != null else null
			if node == null:
				continue
			if not index.has(node):
				index[node] = _pose_nodes.size()
				_pose_nodes.append(node)
				_rest_p.append(node.position)
				_rest_r.append(node.quaternion)
				_rest_s.append(node.scale)
			list.append([int(index[node]), ty, t])
		_tracks[String(clip)] = list
	for arr: Array in [_pp, _lp, _fp]:
		arr.resize(_pose_nodes.size())
	for arr: Array in [_pr, _lr, _fr]:
		arr.resize(_pose_nodes.size())
	for arr: Array in [_ps, _ls, _fs]:
		arr.resize(_pose_nodes.size())
	for i in _pose_nodes.size():
		_fp[i] = _rest_p[i]
		_fr[i] = _rest_r[i]
		_fs[i] = _rest_s[i]


## How far the head's meshes reach in front of (-Z of) the head node, at rest.
static func _measure_snout(head: Node3D) -> float:
	if head == null:
		return SNOUT
	var reach := 0.0
	for n in head.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var x := Transform3D.IDENTITY  # the mesh in the head's space (not in the tree yet)
		var up: Node = mi
		while up != null and up != head:
			if up is Node3D:
				x = (up as Node3D).transform * x
			up = up.get_parent()
		reach = maxf(reach, -(x * mi.get_aabb()).position.z)
	return reach if reach > 0.1 else SNOUT


## A string attach point: a node of that name, or a bone (followed by a
## BoneAttachment3D).
static func _attach_point(inst: Node3D, point: String) -> Node3D:
	var n := inst.find_child(point, true, false) as Node3D
	if n != null:
		return n
	for s in inst.find_children("*", "Skeleton3D", true, false):
		var sk := s as Skeleton3D
		if sk.find_bone(point) >= 0:
			var ba := BoneAttachment3D.new()
			ba.bone_name = point
			sk.add_child(ba)
			return ba
	return null


## The stand-in: a lacquered marionette Nian of primitives, front -Z, with
## hinged legs (leg_fl .. leg_hr) and a head (lion-like, one horn, a big
## painted grin, a mane of red tassels), each with its string point.
func _code_nian() -> void:
	var root := Node3D.new()
	_body.add_child(root)
	_model = root
	var lacquer := ModelKit.mat(LACQUER)
	var gold := ModelKit.metal(GOLD)
	var brass := ModelKit.metal(BRASS)
	var dark := ModelKit.mat(Color("2a1410"))
	var cream := ModelKit.mat(Color("f2e4c4"))
	var hw := Rules.NIAN_HALF_WIDTH
	var hl := Rules.NIAN_HALF_LENGTH
	_code_body = ModelKit.pivot(root, Vector3(0, 2.4, 0))
	ModelKit.part(_code_body, ModelKit.box(Vector3(hw * 1.7, 1.5, hl * 1.8)), lacquer, Vector3.ZERO)
	ModelKit.part(_code_body, ModelKit.box(Vector3(hw * 1.75, 0.18, hl * 1.85)), gold, Vector3(0, 0.55, 0))
	ModelKit.part(_code_body, ModelKit.box(Vector3(hw * 1.2, 0.9, 0.08)), gold, Vector3(0, 0, -hl * 0.91))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(_code_body, ModelKit.box(Vector3(0.06, 0.9, hl * 1.4)), gold, Vector3(side * hw * 0.88, -0.05, 0))
	# The tail: a tassel on a brass hinge.
	ModelKit.part(_code_body, ModelKit.sphere(0.18), brass, Vector3(0, 0.4, hl * 0.92))
	ModelKit.part(_code_body, ModelKit.cyl(0.05, 0.35, 1.2), lacquer, Vector3(0, 0.0, hl * 1.05), Vector3(0.5, 0, 0))
	var limbs: Array[Node3D] = []
	var attach: Array[Node3D] = []
	for k in 4:
		var front := k < 2
		var leftside := k % 2 == 0
		var hip := Vector3((-1.0 if leftside else 1.0) * Rules.NIAN_LEG_SIDE, 2.0,
			(-1.0 if front else 1.0) * Rules.NIAN_LEG_FORWARD)
		var leg := ModelKit.pivot(root, hip)
		leg.name = LIMB_NODES[k]
		ModelKit.part(leg, ModelKit.sphere(0.32), brass, Vector3.ZERO)
		ModelKit.part(leg, ModelKit.cyl(0.26, 0.22, 1.0), lacquer, Vector3(0, -0.5, 0))
		ModelKit.part(leg, ModelKit.sphere(0.2), gold, Vector3(0, -1.0, 0))
		ModelKit.part(leg, ModelKit.cyl(0.22, 0.2, 0.8), lacquer, Vector3(0, -1.45, 0))
		ModelKit.part(leg, ModelKit.box(Vector3(0.55, 0.22, 0.7)), dark, Vector3(0, -1.9, -0.12))
		var at := ModelKit.pivot(leg, Vector3(0, -1.0, 0))
		at.name = ATTACH_NODES[k]
		limbs.append(leg)
		attach.append(at)
	var head := ModelKit.pivot(root, Vector3(0, 3.0, -Rules.NIAN_HEAD_FORWARD))
	head.name = LIMB_NODES[NianBoss.HEAD]
	var r := Rules.NIAN_HEAD_RADIUS
	ModelKit.part(head, ModelKit.sphere(r), lacquer, Vector3.ZERO, Vector3.ZERO, Vector3(1.1, 0.95, 1.0))
	ModelKit.part(head, ModelKit.box(Vector3(r * 1.5, r * 0.5, r * 0.9)), cream, Vector3(0, -r * 0.45, -r * 0.55))
	ModelKit.stroke(head, dark, Vector3.ZERO, r * 1.02, -0.7, 0.7, -0.3, 0.25, 0.05)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(head, ModelKit.sphere(r * 0.2), cream, ModelKit.on(Vector3.ZERO, r, side * 0.38, 0.3))
		ModelKit.part(head, ModelKit.sphere(r * 0.1), dark, ModelKit.on(Vector3.ZERO, r * 1.08, side * 0.38, 0.3))
	ModelKit.part(head, ModelKit.cyl(0.0, 0.22, 1.1), gold, Vector3(0, r * 1.15, -r * 0.2), Vector3(-0.35, 0, 0))
	for i in 10:
		var a := PI * (0.1 + 0.8 * float(i) / 9.0)
		ModelKit.part(head, ModelKit.cyl(0.08, 0.12, 0.9), ModelKit.mat(Color("d8352a")),
			Vector3(cos(a) * r * 1.05, sin(a) * r * 0.6 - 0.1, r * 0.55), Vector3(0.4, 0, (a - PI * 0.5) * 0.8))
	var top := ModelKit.pivot(head, Vector3(0, r * 0.9, 0))
	top.name = ATTACH_NODES[NianBoss.HEAD]
	limbs.append(head)
	attach.append(top)
	_limbs = limbs
	for n: Node3D in _limbs:
		_limb_rest.append(n.basis)
	_attach = attach
	_code_parts = {"root": root}


# --- Each frame ---------------------------------------------------------------------

func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 27:
		visible = false
		return
	visible = true
	if a.size() < 27:
		a = b
	var s: Array = b if t > 0.5 else a
	# Its act on a smooth clock: the act's time between the two snapshots.
	var act := int(s[5])
	var act_time := float(s[6])
	if int(a[5]) == int(b[5]) and float(b[6]) >= float(a[6]):
		act_time = lerpf(float(a[6]), float(b[6]), t)
	elif t > 0.5:
		act_time = maxf(0.0, float(b[6]) - (1.0 - t) * Rules.DT)
	else:
		act_time = float(a[6]) + t * Rules.DT
	var act_len := float(s[9])
	var raw := Vector2(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[2]), float(b[2]), t))
	var facing := Vector2(float(a[3]), float(a[4])).slerp(Vector2(float(b[3]), float(b[4])), t)
	var at := _glide(raw, delta)
	_turn(atan2(-facing.x, -facing.y), delta)
	position = Vector3(at.x, 0.0, at.y)
	_body.rotation.y = _yaw
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color = Color(LASH_COL if bool(s[12]) and _flash <= 0.05 else Color(1.0, 0.95, 0.85),
		0.28 * _flash if _flash > 0.05 else (0.1 + 0.06 * sin(_time * 7.0) if bool(s[12]) and act != NianBoss.Act.DEFEATED else 0.0))
	_rattle = maxf(0.0, _rattle - delta)
	var hp: PackedFloat32Array = s[13]
	for k in NianBoss.STRINGS:
		var gone := k < hp.size() and hp[k] <= 0.0
		_limp[k] = move_toward(_limp[k], 1.0 if gone or (act == NianBoss.Act.DEFEATED and not _glb) else 0.0, delta * 3.0)
		if gone and _cut[k] == 0:
			_drop_cable(k)
		elif not gone and _cut[k] == 1 and act != NianBoss.Act.DEFEATED and not _cut_is_fresh(k):
			_cut[k] = 0  # a predicted cut was rolled back: the cable is whole again
	var raging := bool(s[12])
	var pose_len := Rules.NIAN_RAGE_POSE_TIME if raging else Rules.NIAN_POSE_TIME
	if act == NianBoss.Act.TELL:
		_tell_total = act_len + pose_len
	# How near the strike is through the whole tell (0 as the shadow strikes its pose, 1 at the blow).
	var left := act_len - act_time + (pose_len if act == NianBoss.Act.TELL else 0.0)
	var near := clampf(1.0 - left / maxf(_tell_total, 0.05), 0.0, 1.0)
	if _glb:
		_play_glb(act, act_time, act_len, int(s[10]), int(s[11]), delta)
	else:
		_pose_nian(act, act_time, int(s[10]), int(s[11]), act_len)
	_apply_limp()
	_read_jerks(s)
	_jerk_limbs(_limbs)
	_react(s, act, delta)
	_move_puppet(act, act_time, act_len, near, raw, delta)
	_update_cables(s, act, near, delta)
	_update_falling(delta)
	_wear_cables(s, act, delta)
	_update_snap_fx(delta)
	_ground_mat.set_shader_parameter("floor_r", floor_radius)
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:  # never an empty surface
		_gv(Vector2.ZERO, 0.0, Color(0, 0, 0, 0), Vector2.ZERO, Vector2.ZERO)
	_draw_tells(a, b, t, s, act, act_time, near)
	_ground.surface_end()
	_update_shadow(s, act, act_time, at, facing, delta)
	_update_routine(s, delta)
	_update_eye(s, delta)
	_update_dust(delta)
	_last_act = act


# --- Travel ---------------------------------------------------------------------

## Its spot: the snapshots' (interpolated), with any jump further than it could
## move in a frame (a rollback correction) gliding out instead of popping.
func _glide(raw: Vector2, delta: float) -> Vector2:
	if not _placed:
		_raw_at = raw
	elif raw.distance_to(_raw_at) > MAX_SPEED * delta + JUMP_SLACK:
		_pos_err = (_pos_err + _raw_at - raw).limit_length(4.0)
	_raw_at = raw
	_pos_err *= exp(-GLIDE_BACK * delta)
	return raw + _pos_err


## It turns on a slightly bouncy spring toward its facing, following a steady
## spin (its dance) without lag and travelling a sudden re-aim.
func _turn(want: float, delta: float) -> void:
	if not _placed:
		_yaw = want
		_want_prev = want
		_placed = true
	var wv := angle_difference(_want_prev, want) / maxf(delta, 0.0001)
	if absf(wv) > TURN_JUMP:
		wv = 0.0
	_want_prev = want
	var before := _yaw_v
	var steps := maxi(1, ceili(delta * 120.0))
	var h := delta / float(steps)
	for i in steps:
		var acc := TURN_FREQ * TURN_FREQ * angle_difference(_yaw, want) + 2.0 * TURN_DAMP * TURN_FREQ * (wv - _yaw_v)
		_yaw_v += acc * h
		_yaw += _yaw_v * h
	_yaw = wrapf(_yaw, -PI, PI)
	_swing_v.y -= (_yaw_v - before) * SWING_TURN  # a yank round swings it out sideways


## The puppet on its strings, on top of its clip: it swings like a pendulum
## when it starts, stops or turns, shivers as a blow is drawn, squashes on its
## blows, and is reined back from the rim.
func _move_puppet(act: int, act_time: float, act_len: float, near: float, raw: Vector2, delta: float) -> void:
	if delta <= 0.0:
		return
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	# The pendulum: kicked by each change of its speed (its feet lag, then swing through).
	var v := (raw - _prev_raw) / delta if _has_prev else Vector2.ZERO
	_prev_raw = raw
	_has_prev = true
	var dv := v - _vel
	_vel = v
	if dv.length() < 40.0:  # not a jump (a correction glides out by itself)
		_swing_v.x -= dv.dot(fwd) * SWING_KICK
		_swing_v.y -= dv.dot(right) * SWING_KICK
	var steps := maxi(1, ceili(delta * 120.0))
	var h := delta / float(steps)
	for i in steps:
		_swing_v += (-SWING_FREQ * SWING_FREQ * _swing - 2.0 * SWING_DAMP * SWING_FREQ * _swing_v) * h
		_swing += _swing_v * h
		_squash_v += (-SQUASH_FREQ * SQUASH_FREQ * _squash - 2.0 * SQUASH_DAMP * SQUASH_FREQ * _squash_v) * h
		_squash += _squash_v * h
	_swing = _swing.limit_length(SWING_MAX)
	_squash = clampf(_squash, -0.25, 0.25)
	# Squash and stretch as a blow lands (on the interpolated clock, so with the picture).
	if act != _last_act:
		match act:
			NianBoss.Act.POSE:
				_squash_v += SQUASH_KICK["pose"]
			NianBoss.Act.STOMP:
				_squash_v += SQUASH_KICK["stomp"]
			NianBoss.Act.SWIPE:
				_squash_v += SQUASH_KICK["swipe"]
			NianBoss.Act.CHARGE:
				_squash_v += SQUASH_KICK["charge"]
			NianBoss.Act.DANCE:
				_squash_v += SQUASH_KICK["dance"]
	# The shiver: building through the tell, strongest held in the pose.
	var want := 0.0
	if act == NianBoss.Act.TELL:
		want = 0.45 * smoothstep(0.35, 1.0, near)
	elif act == NianBoss.Act.POSE:
		want = 0.55 + 0.45 * clampf(act_time / maxf(act_len, 0.05), 0.0, 1.0)
	_shiver = move_toward(_shiver, want, delta * 4.0)
	var sh := _shiver * _shiver
	var jit_r := Vector3(sin(_time * 53.0) + 0.6 * sin(_time * 79.0 + 1.0), 0.0,
		sin(_time * 61.0 + 2.0) + 0.6 * sin(_time * 87.0)) * deg_to_rad(1.1) * sh
	var jit_p := Vector3(sin(_time * 67.0 + 0.5), 0.5 * absf(sin(_time * 43.0)), sin(_time * 59.0 + 1.5)) * 0.04 * sh
	# Reined back from the rim: where its snout would reach, from the head's spot in the model.
	var over := 0.0
	var head := _limbs[NianBoss.HEAD] if _limbs.size() > NianBoss.HEAD else null
	if head != null and head.is_inside_tree() and act != NianBoss.Act.DEFEATED:
		var hl := _model.transform.affine_inverse() * (_body.global_transform.affine_inverse() * head.global_position)
		var front := Vector2(hl.x, hl.z - _snout)  # in the body's space, front -z
		var world := raw + right * front.x - fwd * front.y
		over = world.length() - (floor_radius - RIM_KEEP)
		snout_over = over
		var out := world.normalized() if world.length() > 0.01 else fwd
		var along := maxf(out.dot(fwd), 0.35)
		var want_pull := clampf(over / along, 0.0, PULL_MAX)
		var want_lift := clampf((over - want_pull * along) / maxf(_snout, 0.5), 0.0, LIFT_MAX) if over > 0.0 else 0.0
		_pull = lerpf(_pull, want_pull, 1.0 - exp(-8.0 * delta))
		_lift = lerpf(_lift, want_lift, 1.0 - exp(-8.0 * delta))
	if head != null and _lift > 0.001:
		head.basis = head.basis * Basis(Vector3.RIGHT, _lift)  # chin up: the head string reins it in
		if _limb_rest.size() > NianBoss.HEAD:
			_limb_rest[NianBoss.HEAD] = head.basis
	# All of it onto the model's root: swung about the string point above it.
	var rot := Basis.from_euler(Vector3(_swing.x, 0.0, _swing.y) + jit_r)
	var sq := Basis.from_scale(Vector3(1.0 + 0.5 * _squash, 1.0 - _squash, 1.0 + 0.5 * _squash))
	var pivot := Vector3(0.0, PIVOT_Y, 0.0)
	_model.transform = Transform3D(rot * sq, pivot - rot * pivot + jit_p + Vector3(0.0, 0.0, _pull))


# --- Its body ---------------------------------------------------------------------

## Its clips sampled on the sim's clock (see the header): the clip and the time
## in it for this act, any coil leaned into on top, then a cross-fade from the
## pose on screen whenever the clip changes.
func _play_glb(act: int, act_time: float, act_len: float, mv: int, k: int, delta: float) -> void:
	_idle_t += delta
	var move := _move_clip(mv, k)
	var clip: String = NIAN_CLIPS[clampi(act, 0, NIAN_CLIPS.size() - 1)]
	var time := _idle_t
	var snap := false
	var coil := 0.0
	match act:
		NianBoss.Act.TELL:
			# Only the shadow strikes the pose: the puppet leans slowly into its coil.
			coil = TELL_COIL * smoothstep(0.0, 1.0, clampf(act_time / maxf(act_len, 0.05), 0.0, 1.0))
		NianBoss.Act.POSE:
			# Yanked into the full coil and held, then let go so the blow lands on the strike tick.
			clip = move
			snap = true
			time = maxf(float(COIL_AT.get(move, 0.0)), float(STRIKE_AT.get(move, 0.0)) - maxf(0.0, act_len - act_time))
		NianBoss.Act.SWIPE, NianBoss.Act.STOMP:
			clip = move
			var strike := float(STRIKE_AT.get(move, 0.0))
			var length := _anim.get_animation(move).length if _anim.has_animation(move) else 1.0
			# The follow-through fills the act, so the clip has settled as it hands back to Idle.
			time = strike + act_time * clampf((length - strike) / maxf(act_len, 0.05), 0.7, 1.6)
		NianBoss.Act.CHARGE:
			clip = RUN_CLIP if _anim.has_animation(RUN_CLIP) else "HornCharge"
			time = act_time if clip == RUN_CLIP else float(STRIKE_AT["HornCharge"]) + act_time
		NianBoss.Act.DANCE:
			clip = "Dance"
			time = act_time
		NianBoss.Act.FLINCH:
			clip = "Flinch"
			snap = true
			time = act_time
			if _anim.has_animation(COWER_CLIP) and _anim.has_animation("Flinch") \
					and act_time >= _anim.get_animation("Flinch").length:
				clip = COWER_CLIP
				time = act_time - _anim.get_animation("Flinch").length
		NianBoss.Act.RAGE:
			# Its thrashing ends on the slam as the Rage hands back.
			snap = true
			time = act_time * clampf(1.45 / maxf(act_len, 0.1), 0.8, 1.6)
		NianBoss.Act.DEFEATED:
			time = act_time
	_flinch_age = act_time if act == NianBoss.Act.FLINCH else 0.0
	if not _anim.has_animation(clip) or not _tracks.has(clip):
		clip = "Idle"
		time = _idle_t
	if clip != _clip:
		# Whatever is on screen now (a fade half done, a limb's flop) is where the new clip fades in from.
		for i in _pose_nodes.size():
			var n := _pose_nodes[i]
			_fp[i] = n.position
			_fr[i] = n.quaternion
			_fs[i] = n.scale
		_fade = 0.0 if _clip != "" else 1.0
		_fade_snap = snap and clip != COWER_CLIP
		_fade_len = SNAP_FADE if _fade_snap else FADE
		_clip = clip
	_sample(clip, time, _pp, _pr, _ps)
	if coil > 0.0 and _tracks.has(move):
		_sample(move, float(COIL_AT.get(move, 0.0)), _lp, _lr, _ls)
		for i in _pose_nodes.size():
			_pp[i] = _pp[i].lerp(_lp[i], coil)
			_pr[i] = _pr[i].slerp(_lr[i], coil)
			_ps[i] = _ps[i].lerp(_ls[i], coil)
	if _fade < 1.0:
		_fade = minf(1.0, _fade + delta / _fade_len)
		var w := _fade * _fade * (3.0 - 2.0 * _fade)
		if _fade_snap:  # ease-out-back: there at once, a little past, settling
			var x := _fade - 1.0
			w = 1.0 + (SNAP_BACK + 1.0) * x * x * x + SNAP_BACK * x * x
		for i in _pose_nodes.size():
			_pp[i] = _fp[i].lerp(_pp[i], w)
			_pr[i] = _fr[i].slerp(_pr[i], w)
			_ps[i] = _fs[i].lerp(_ps[i], w)
	for i in _pose_nodes.size():
		var n := _pose_nodes[i]
		n.position = _pp[i]
		n.quaternion = _pr[i].normalized()
		n.scale = _ps[i]
	for n in NianBoss.STRINGS:
		if _limbs[n] != null:
			_limb_rest[n] = _limbs[n].basis  # the clip's pose this frame, before it goes limp
	_overlay_limbs(act, delta)


## A cut limb plays its own overlay over the main clip (LimbCut_<limb>, then
## LimbLimp_<limb> looping), sampled straight onto its nodes; true for each
## limb it handled (the code flop is left for the others).
func _overlay_limbs(act: int, delta: float) -> void:
	var root := _anim.get_node_or_null(_anim.root_node)
	for k in NianBoss.STRINGS:
		if _cut[k] == 0 or act == NianBoss.Act.DEFEATED:
			continue
		_cut_age[k] = maxf(_cut_age[k], 0.0) + delta
		var part := String(Rules.NIAN_STRINGS[k])
		var cut := CUT_CLIP % part
		var limp := LIMP_CLIP % part
		var anim: Animation = null
		var time := _cut_age[k]
		if _anim.has_animation(cut) and time < _anim.get_animation(cut).length:
			anim = _anim.get_animation(cut)
		elif _anim.has_animation(limp):
			anim = _anim.get_animation(limp)
			if _anim.has_animation(cut):
				time -= _anim.get_animation(cut).length
			time = fposmod(time, maxf(anim.length, 0.01))
		if anim == null or root == null:
			continue
		_limp[k] = 0.0  # the clip flops it: no code flop on top
		for t in anim.get_track_count():
			var path := anim.track_get_path(t)
			var node := root.get_node_or_null(NodePath(String(path).get_slice(":", 0))) as Node3D
			if node == null:
				continue
			match anim.track_get_type(t):
				Animation.TYPE_POSITION_3D:
					node.position = anim.position_track_interpolate(t, time)
				Animation.TYPE_ROTATION_3D:
					node.quaternion = anim.rotation_track_interpolate(t, time)
				Animation.TYPE_SCALE_3D:
					node.scale = anim.scale_track_interpolate(t, time)
		if _limbs[k] != null:
			_limb_rest[k] = _limbs[k].basis


## Clip `clip` at `time` (looping clips wrap, the rest hold their ends) into the
## pose arrays; nodes it doesn't key stand at rest.
func _sample(clip: String, time: float, p: Array[Vector3], r: Array[Quaternion], s: Array[Vector3]) -> void:
	for i in _pose_nodes.size():
		p[i] = _rest_p[i]
		r[i] = _rest_r[i]
		s[i] = _rest_s[i]
	var anim := _anim.get_animation(clip)
	var length := maxf(anim.length, 0.001)
	var tt := fposmod(time, length) if anim.loop_mode != Animation.LOOP_NONE else clampf(time, 0.0, length)
	for e: Array in _tracks[clip]:
		var i := int(e[0])
		var tr := int(e[2])
		match int(e[1]):
			Animation.TYPE_POSITION_3D:
				p[i] = anim.position_track_interpolate(tr, tt)
			Animation.TYPE_ROTATION_3D:
				r[i] = anim.rotation_track_interpolate(tr, tt)
			Animation.TYPE_SCALE_3D:
				s[i] = anim.scale_track_interpolate(tr, tt)


static func _move_clip(mv: int, k: int) -> String:
	match mv:
		NianBoss.Move.SWIPE:
			return "Swipe_L" if k == NianBoss.FL else "Swipe_R"
		NianBoss.Move.STOMP:
			return "Stomp_L" if k == NianBoss.HL else "Stomp_R"
		NianBoss.Move.HORN:
			return "HornCharge"
		NianBoss.Move.DANCE:
			return "Dance"
	return "Idle"


## The code model's jerky poses: dangling and swaying, snapping into each
## move's pose, rattling in a flinch, a heap when Defeated.
func _pose_nian(act: int, act_time: float, mv: int, k: int, act_len: float) -> void:
	var root: Node3D = _code_parts["root"]
	root.position = Vector3.ZERO
	root.rotation = Vector3.ZERO
	_code_body.rotation = Vector3.ZERO
	_code_body.position = Vector3(0, 2.4 + 0.12 * sin(_time * 2.3), 0)
	var swing := [0.0, 0.0, 0.0, 0.0, 0.0]
	var spread := [0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 4:
		swing[i] = 0.12 * sin(_time * 2.0 + float(i) * 1.3)
	swing[NianBoss.HEAD] = 0.08 * sin(_time * 1.6)
	var posed := act == NianBoss.Act.POSE or act in [NianBoss.Act.SWIPE, NianBoss.Act.STOMP, NianBoss.Act.CHARGE,
		NianBoss.Act.DANCE]
	if posed:
		match mv:
			NianBoss.Move.SWIPE:
				swing[k] = -1.6 if act == NianBoss.Act.POSE else -1.6 + clampf(act_time / 0.15, 0.0, 1.0) * 1.4
				spread[k] = (-0.6 if k == NianBoss.FL else 0.6) * (1.0 if act == NianBoss.Act.POSE else -0.5)
			NianBoss.Move.STOMP:
				var up := 1.0 if act == NianBoss.Act.POSE else maxf(0.0, 1.0 - act_time / 0.08)
				_code_body.rotation.x = 0.35 * up
				swing[k] = -0.9 * up
				swing[NianBoss.FL] = -0.5 * up
				swing[NianBoss.FR] = -0.5 * up
			NianBoss.Move.HORN:
				swing[NianBoss.HEAD] = 0.7
				_code_body.rotation.x = -0.12
				if act == NianBoss.Act.CHARGE:
					for i in 4:
						swing[i] = 0.5 * sin(_time * 22.0 + float(i) * PI * 0.5)
			NianBoss.Move.DANCE:
				for i in 4:
					spread[i] = (-1.0 if i % 2 == 0 else 1.0) * 1.0
					swing[i] = 0.5 * sin(_time * 14.0 + float(i))
				_code_body.position.y += 0.3 * absf(sin(_time * 9.0))
	match act:
		NianBoss.Act.FLINCH:
			for i in 4:
				spread[i] = (-1.0 if i % 2 == 0 else 1.0) * 0.7
			swing[NianBoss.HEAD] = -0.5
			_code_body.position.y += 0.5
			root.position = Vector3(_rng.randf_range(-0.08, 0.08), 0, _rng.randf_range(-0.08, 0.08))
		NianBoss.Act.RAGE:
			_code_body.rotation.z = 0.25 * sin(_time * 30.0)
			swing[NianBoss.HEAD] = -0.6
		NianBoss.Act.STEP:
			_code_body.rotation.z = 0.1 * sin(_time * 10.0)
		NianBoss.Act.DEFEATED:
			var k2 := clampf(act_time / 0.8, 0.0, 1.0)
			_code_body.position.y = lerpf(2.4, 0.9, k2)
			_code_body.rotation.z = 0.35 * k2
			for i in 4:
				spread[i] = (-1.0 if i % 2 == 0 else 1.0) * 1.3 * k2
			swing[NianBoss.HEAD] = 0.9 * k2
	for i in NianBoss.STRINGS:
		var limb := _limbs[i]
		var hip := limb.position
		if i < 4:
			limb.position = Vector3(hip.x, _code_body.position.y - 0.4, hip.z)
		else:
			limb.position = Vector3(0, _code_body.position.y + 0.6, -Rules.NIAN_HEAD_FORWARD)
		_limb_rest[i] = Basis.from_euler(Vector3(float(swing[i]), 0.0, float(spread[i])))


## A cut limb hangs limp, turned on top of its pose.
func _apply_limp() -> void:
	for k in NianBoss.STRINGS:
		var limb := _limbs[k]
		if limb == null:
			continue
		var l := _limp[k]
		var flop := Vector3(0.35 + 0.12 * sin(_time * 3.0 + float(k)), 0.0, (0.5 if k % 2 == 1 else -0.5) * (1.0 if k < 4 else 0.0))
		if k == NianBoss.HEAD:
			flop = Vector3(0.85, 0.0, 0.25 * sin(_time * 2.0))
		limb.basis = _limb_rest[k] * Basis.from_euler(flop * l)


## String jerk, from the snapshot: each limb's twitch (0..1 as its jerk
## nears), a jerk just landed (1..0), and where each strikes (its ring).
func _read_jerks(s: Array) -> void:
	var tell: PackedFloat32Array = s[30] if s.size() > 33 else PackedFloat32Array()
	var show: PackedFloat32Array = s[31] if s.size() > 33 else PackedFloat32Array()
	var spots: PackedFloat32Array = s[32] if s.size() > 33 else PackedFloat32Array()
	var lens: PackedFloat32Array = s[33] if s.size() > 33 else PackedFloat32Array()
	for k in NianBoss.STRINGS:
		var w := tell[k] if k < tell.size() else 0.0
		var full := lens[k] if k < lens.size() else Rules.NIAN_JERK_TELL_MAX
		_jerk_t[k] = clampf(1.0 - w / maxf(full, 0.01), 0.0, 1.0) if w > 0.0 else 0.0
		if k * 2 + 1 < spots.size():
			_jerk_at[k] = Vector2(spots[k * 2], spots[k * 2 + 1])
		_jerk_s[k] = clampf((show[k] if k < show.size() else 0.0) / maxf(Rules.NIAN_JERK_SHOW, 0.01), 0.0, 1.0)
		if w > 0.0 and _twang.size() > k:
			_twang[k] = maxf(_twang[k], 0.5 + 0.5 * _jerk_t[k])  # its cable thrums as it twitches


## A limb's String jerk as a turn: a twitch, sharper as the jerk nears, then
## a kick out as it lands.
func _jerk_turn(k: int) -> Quaternion:
	var e := _jerk_t[k]
	var shake := 0.0
	if e > 0.0:
		shake = (0.05 + 0.13 * e) * sin(_time * (38.0 + 20.0 * e) + float(k))
	var kick := 0.55 * _jerk_s[k] * _jerk_s[k]
	var side := -1.0 if k == NianBoss.FL or k == NianBoss.HL else 1.0
	return Quaternion.from_euler(Vector3(shake - kick, 0.0, (shake * 0.5 + kick * 0.6) * side))


## Each limb twitching or jerking (the puppet's own limbs, over its pose).
func _jerk_limbs(limbs: Array[Node3D]) -> void:
	for k in mini(limbs.size(), NianBoss.STRINGS):
		if limbs[k] != null and (_jerk_t[k] > 0.0 or _jerk_s[k] > 0.0):
			limbs[k].quaternion = (limbs[k].quaternion * _jerk_turn(k)).normalized()


# --- Cables ---------------------------------------------------------------------------

## Each string on runs from its limb up into the sky, drawing taut, pale and
## thrumming harder for the limb about to strike as the blow nears (the dance's
## four legs at once), easing slack again after.
func _update_cables(s: Array, act: int, near: float, delta: float) -> void:
	var yanked := int(s[11]) if act == NianBoss.Act.TELL or act == NianBoss.Act.POSE else -1
	var mv := int(s[10])
	for k in NianBoss.STRINGS:
		var c := _cables[k]
		var want := 0.0
		if k == yanked or (mv == NianBoss.Move.DANCE and k < 4 and act in [NianBoss.Act.TELL, NianBoss.Act.POSE]):
			want = 0.25 + 0.75 * near
		elif act == NianBoss.Act.DANCE and k < 4:
			want = 1.0
		elif act in [NianBoss.Act.SWIPE, NianBoss.Act.STOMP, NianBoss.Act.CHARGE] and k == int(s[11]):
			want = 0.6
		_tension[k] = move_toward(_tension[k], want, delta * (6.0 if want > _tension[k] else 2.5))
		c.visible = _cut[k] == 0 and act != NianBoss.Act.DEFEATED and _attach[k] != null and _attach[k].is_inside_tree()
		if not c.visible:
			continue
		var tt := _tension[k]
		var from := _attach[k].global_position
		var slack := Vector3(0.6 * sin(_time * 0.7 + float(k)), 0.0, 0.4 * cos(_time * 0.5 + float(k)))
		var thrum := Vector3(sin(_time * 38.0 + float(k)), 0.0, 0.5 * sin(_time * 45.0)) * (0.05 + 0.12 * tt)
		var sway := slack.lerp(thrum, smoothstep(0.0, 0.6, tt))
		_place_cable(c, from, from + Vector3(0.0, SKY_Y, 0.0) + sway * 4.0)
		var col := CABLE_COL.lerp(CABLE_TAUT, tt)
		_cable_mats[k].set_shader_parameter("col", col)


static func _place_cable(c: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	var length := maxf(d.length(), 0.01)
	c.basis = Basis(Quaternion(Vector3.UP, d / length)) * Basis.from_scale(Vector3(1.0, length, 1.0))
	c.position = (from + to) * 0.5  # top_level: world space


## String k is cut (or it collapses): its cable snaps and the lower piece
## drops away, the rest whipping up into the sky.
func _drop_cable(k: int) -> void:
	_cut[k] = 1
	if _attach[k] == null or not _attach[k].is_inside_tree():
		return
	var from := _attach[k].global_position
	for piece in (1 if _whip_owned(k) else 2):  # a cut's own whip (_cut_juice) replaces the upper piece
		var n := MeshInstance3D.new()
		n.mesh = _cables[k].mesh
		n.material_override = _cable_mat
		n.top_level = true
		add_child(n)
		var lo := from + Vector3(0, 0.3 + 9.0 * float(piece), 0)
		_place_cable(n, lo, lo + Vector3(0.4, 8.0, 0.2))
		_falling.append({"node": n, "vel": Vector3(_rng.randf_range(-1.5, 1.5), -2.0 if piece == 0 else 14.0,
			_rng.randf_range(-1.5, 1.5)), "spin": _rng.randf_range(-3.0, 3.0), "age": 0.0, "up": piece == 1})


func _update_falling(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		var n: MeshInstance3D = f["node"]
		f["age"] = float(f["age"]) + delta
		if float(f["age"]) > 1.6:
			n.queue_free()
			_falling.remove_at(i)
			continue
		var v: Vector3 = f["vel"]
		if not bool(f["up"]):
			v.y -= 14.0 * delta
		f["vel"] = v
		n.position += v * delta
		n.rotate_z(float(f["spin"]) * delta)
		if n.position.y < 0.3 and not bool(f["up"]):
			n.position.y = 0.3
			f["vel"] = Vector3.ZERO
		n.transparency = clampf(float(f["age"]) - 0.8, 0.0, 1.0)


# --- Ground marks -------------------------------------------------------------------

## One vertex of the ground marks (see INK_SHADER for uv and uv2).
func _gv(p: Vector2, y: float, col: Color, uv: Vector2, uv2: Vector2) -> void:
	_ground.surface_set_color(col)
	_ground.surface_set_uv(uv)
	_ground.surface_set_uv2(uv2)
	_ground.surface_add_vertex(Vector3(p.x, y, p.y))


## A quad: corners a, b, c, d with their uv and uv2.
func _gq(pts: Array[Vector2], uvs: Array[Vector2], uv2s: Array[Vector2], col: Color, y: float) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		_gv(pts[i], y, col, uvs[i], uv2s[i])


## The rim's width as a share of a shape `size` m across (its half width or radius).
static func _rim(size: float) -> float:
	return clampf(0.32 / maxf(size, 0.05), 0.04, 0.6)


## A brush stroke (stroke) or an inked wash along a path, `half` m either side
## of it (half_at, if given, per point), its ends tapered off if `caps`.
func _ink_path(pts: PackedVector2Array, half: float, col: Color, y: float, stroke: bool, caps := true,
		half_at := PackedFloat32Array()) -> void:
	var n := pts.size()
	if n < 2:
		return
	var total := 0.0
	for i in n - 1:
		total += pts[i].distance_to(pts[i + 1])
	var rim := 1.0 if stroke else _rim(half)
	var along := 0.0
	var sides: Array[Vector2] = []
	for i in n:
		var d := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		d = d.normalized() if d.length() > 0.0001 else Vector2.RIGHT
		sides.append(Vector2(-d.y, d.x))
	for i in n - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		var h0 := half_at[i] if half_at.size() == n else half
		var h1 := half_at[i + 1] if half_at.size() == n else half
		var u0 := (along / total) * 2.0 - 1.0 if caps and not stroke else 0.0
		var u1 := ((along + seg) / total) * 2.0 - 1.0 if caps and not stroke else 0.0
		if caps and stroke:  # a stroke tapers in its geometry instead
			h0 *= sqrt(clampf(sin(PI * along / total), 0.0, 1.0)) * 0.85 + 0.15
			h1 *= sqrt(clampf(sin(PI * (along + seg) / total), 0.0, 1.0)) * 0.85 + 0.15
		_gq([pts[i] + sides[i] * h0, pts[i + 1] + sides[i + 1] * h1, pts[i + 1] - sides[i + 1] * h1, pts[i] - sides[i] * h0],
			[Vector2(1.0, along), Vector2(1.0, along + seg), Vector2(-1.0, along + seg), Vector2(-1.0, along)],
			[Vector2(u0, rim), Vector2(u1, rim), Vector2(u1, rim), Vector2(u0, rim)], col, y)
		along += seg


## A straight lane from p0 to p1, `half` m either side.
func _ink_lane(p0: Vector2, p1: Vector2, half: float, col: Color, y: float, stroke := false) -> void:
	var length := p0.distance_to(p1)
	var steps := maxi(1, ceili(length / 0.8))
	var pts := PackedVector2Array()
	for i in steps + 1:
		pts.append(p0.lerp(p1, float(i) / steps))
	_ink_path(pts, half, col, y, stroke)


## A ring from radius r0 to r1 round c: a brush stroke (stroke) or a wash
## inked at both its edges; only from angle a0 to a1 if given (a stroke tapering
## off at its ends).
func _ink_ring(c: Vector2, r0: float, r1: float, col: Color, y: float, stroke := true, a0 := 0.0, a1 := TAU) -> void:
	var span := a1 - a0
	var full := absf(span - TAU) < 0.001
	var steps := maxi(8, ceili(absf(span) * maxf(r1, 1.0) / 0.6))
	var mid := (r0 + r1) * 0.5
	var half := (r1 - r0) * 0.5
	var rim := 1.0 if stroke else _rim(half)
	for i in steps:
		var f0 := float(i) / steps
		var f1 := float(i + 1) / steps
		var d0 := Vector2.from_angle(a0 + span * f0)
		var d1 := Vector2.from_angle(a0 + span * f1)
		var h0 := half
		var h1 := half
		if not full:
			h0 *= sqrt(sin(PI * f0)) * 0.85 + 0.15
			h1 *= sqrt(sin(PI * f1)) * 0.85 + 0.15
		var l0 := span * f0 * mid
		var l1 := span * f1 * mid
		_gq([c + d0 * (mid - h0), c + d1 * (mid - h1), c + d1 * (mid + h1), c + d0 * (mid + h0)],
			[Vector2(-1.0, l0), Vector2(-1.0, l1), Vector2(1.0, l1), Vector2(1.0, l0)],
			[Vector2(0.0, rim), Vector2(0.0, rim), Vector2(0.0, rim), Vector2(0.0, rim)], col, y)


## A wash disc of radius r round c, inked at its rim.
func _ink_disc(c: Vector2, r: float, col: Color, y: float) -> void:
	if r <= 0.01:
		return
	var steps := maxi(12, ceili(TAU * r / 0.6))
	var rim := _rim(r)
	for i in steps:
		var d0 := Vector2.from_angle(TAU * float(i) / steps)
		var d1 := Vector2.from_angle(TAU * float(i + 1) / steps)
		_gv(c, y, col, Vector2(0.0, 0.0), Vector2(0.0, rim))
		_gv(c + d0 * r, y, col, Vector2(1.0, TAU * r * float(i) / steps), Vector2(0.0, rim))
		_gv(c + d1 * r, y, col, Vector2(1.0, TAU * r * float(i + 1) / steps), Vector2(0.0, rim))


## A wash fan from `base`, `half` rad either side of `aim`, out to `reach`,
## inked along its arc and its two sides.
func _ink_fan(base: Vector2, aim: Vector2, half: float, reach: float, col: Color, y: float) -> void:
	var steps := maxi(10, ceili(2.0 * half * reach / 0.6))
	var rim := _rim(reach)
	var side_rim := _rim(half * reach * 0.5)
	for i in steps:
		var f0 := float(i) / steps
		var f1 := float(i + 1) / steps
		var d0 := aim.rotated(-half + 2.0 * half * f0)
		var d1 := aim.rotated(-half + 2.0 * half * f1)
		var mid := (f0 + f1) - 1.0
		_gv(base, y, col, Vector2(0.0, 0.0), Vector2(mid, minf(rim, side_rim)))
		_gv(base + d0 * reach, y, col, Vector2(1.0, f0 * reach * half * 2.0), Vector2(f0 * 2.0 - 1.0, minf(rim, side_rim)))
		_gv(base + d1 * reach, y, col, Vector2(1.0, f1 * reach * half * 2.0), Vector2(f1 * 2.0 - 1.0, minf(rim, side_rim)))


## What is coming, on the floor (the shadow says it first), in ink on paper
## light: a swipe's fan, a stomp's reach with a ring closing on the foot, the
## horn charge's lane filling, the dance's circle; then the blow's own marks
## (claw rakes, swirls); the Quake rings rolling; a Cable lash, a loose green
## cable snaking along its lane that pulls straight as it is about to whip down.
func _draw_tells(a: Array, b: Array, t: float, s: Array, act: int, act_time: float, near: float) -> void:
	var mv := int(s[10])
	var k := int(s[11])
	var telling := act == NianBoss.Act.TELL or act == NianBoss.Act.POSE
	var limbs: PackedFloat32Array = s[24]
	var centre := Vector2(float(s[1]), float(s[2]))
	var col := INK
	var ease_near := near * near * (3.0 - 2.0 * near)
	# Fades in as the shadow strikes its pose, fully lit for the last beat.
	var lit := clampf(act_time / 0.18, 0.0, 1.0) if act == NianBoss.Act.TELL else 1.0
	var pulse := 0.5 + 0.5 * sin(_time * lerpf(5.0, 16.0, near))
	if mv == NianBoss.Move.SWIPE and k >= 0 and (telling or act == NianBoss.Act.SWIPE):
		var base := Vector2(limbs[k * 2], limbs[k * 2 + 1])
		var aim := Vector2(float(s[16]), float(s[17]))
		var half := deg_to_rad(Rules.NIAN_SWIPE_HALF_ARC_DEG)
		var reach := Rules.NIAN_SWIPE_REACH
		if telling:
			_ink_fan(base, aim, half, reach, Color(col, (0.35 + 0.35 * ease_near) * lit), 0.05)
			_ink_fan(base, aim, half, reach * (0.12 + 0.88 * ease_near), Color(INK_HOT, (0.25 + 0.2 * pulse * near) * lit), 0.055)
		else:
			# The blow: three claw rakes swept across the arc, fading.
			var fade := clampf(1.0 - act_time / maxf(Rules.NIAN_SWIPE_TIME, 0.05), 0.0, 1.0)
			_ink_fan(base, aim, half, reach, Color(col, 0.3 * fade), 0.05)
			var sweep := clampf(act_time / 0.12, 0.0, 1.0)
			var ang := aim.angle()
			for i in 3:
				var r := reach * (0.55 + 0.17 * float(i))
				_ink_ring(base, r - 0.16, r + 0.16, Color(INK_DARK, 0.9 * fade), 0.06, true,
					ang - half * 0.9, ang - half * 0.9 + 2.0 * half * 0.9 * sweep)
	if mv == NianBoss.Move.STOMP and k >= 0 and telling:
		var foot := Vector2(limbs[k * 2], limbs[k * 2 + 1])
		var reach := Rules.NIAN_RING_REACH
		_ink_disc(foot, reach, Color(col, (0.14 + 0.16 * ease_near) * lit), 0.05)
		_ink_ring(foot, reach - 0.3, reach, Color(col, (0.55 + 0.4 * ease_near) * lit), 0.065)
		# A ring closing in on the foot: when it gets there, the foot comes down.
		var closing := lerpf(reach - 0.5, Rules.NIAN_LIMB_RADIUS + 0.2, ease_near)
		_ink_ring(foot, closing - 0.18, closing + 0.18, Color(INK_HOT, (0.4 + 0.45 * near) * lit), 0.07)
		_ink_disc(foot, Rules.NIAN_LIMB_RADIUS + near * 1.0, Color(INK_HOT, (0.4 + 0.3 * pulse) * lit), 0.075)
	if mv == NianBoss.Move.HORN and (telling or act == NianBoss.Act.CHARGE):
		var from := Vector2(float(s[18]), float(s[19]))
		var end := Vector2(float(s[20]), float(s[21]))
		var dir := (end - from).normalized() if end.distance_to(from) > 0.05 else Vector2(float(s[3]), float(s[4]))
		var p0 := (centre if act == NianBoss.Act.CHARGE else from) - dir * Rules.NIAN_HALF_LENGTH
		var p1 := end + dir * (Rules.NIAN_HEAD_FORWARD + Rules.NIAN_HEAD_RADIUS)
		_ink_lane(p0, p1, Rules.NIAN_HALF_WIDTH + 0.15, Color(col, (0.55 + 0.35 * ease_near) * lit), 0.05)
		if telling:
			var fill := p0.lerp(p1, ease_near)
			if fill.distance_to(p0) > 0.3:
				_ink_lane(p0, fill, Rules.NIAN_HALF_WIDTH * 0.45, Color(INK_HOT, (0.5 + 0.25 * pulse * near) * lit), 0.06, true)
	if mv == NianBoss.Move.DANCE and (telling or act == NianBoss.Act.DANCE):
		var r := Rules.NIAN_DANCE_REACH
		if telling:
			_ink_disc(centre, r * (0.15 + 0.85 * ease_near), Color(col, (0.2 + 0.15 * pulse * near) * lit), 0.05)
			_ink_ring(centre, r - 0.32, r, Color(col, (0.55 + 0.4 * ease_near) * lit), 0.065)
		else:
			_ink_ring(centre, r - 0.45, r, Color(INK_HOT, 0.65 + 0.25 * sin(_time * 25.0)), 0.065)
			# Swirls whirling round with it.
			var spin := atan2(float(s[4]), float(s[3]))
			for i in 3:
				var a0 := spin + TAU * float(i) / 3.0
				_ink_ring(centre, r * 0.62 - 0.14, r * 0.62 + 0.14, Color(INK_DARK, 0.6), 0.06, true, a0, a0 + 1.3)
	var rings: PackedFloat32Array = s[22]
	var ra: PackedFloat32Array = a[22]
	var rb: PackedFloat32Array = b[22]
	for i in range(0, rings.size() - 2, 3):
		var r := rings[i + 2]
		if ra.size() == rb.size() and ra.size() > i + 2:
			r = lerpf(ra[i + 2], rb[i + 2], t)
		var fade := 1.0 - 0.45 * clampf(r / Rules.NIAN_RING_REACH, 0.0, 1.0)
		_ink_ring(Vector2(rings[i], rings[i + 1]), maxf(0.0, r - Rules.NIAN_RING_HALF), r + Rules.NIAN_RING_HALF,
			Color(INK_DARK, 0.85 * fade), 0.08)
	# String jerk: a ring round where the limb stood as it was struck (where
	# the jerk will land, even if the Nian moves on), closing in as the jerk
	# nears; then a quick flick of ink as it lands. Its edge is the reach of a
	# fighter's centre.
	for jk in NianBoss.STRINGS:
		var lp := _jerk_at[jk]
		var reach := Rules.NIAN_JERK_REACH
		if _jerk_t[jk] > 0.0:
			var e := _jerk_t[jk]
			_ink_disc(lp, reach, Color(col, 0.18 + 0.17 * e), 0.05)
			_ink_ring(lp, reach - 0.3, reach, Color(INK_HOT, 0.55 + 0.4 * e), 0.065)
			var closing := lerpf(reach, Rules.NIAN_LIMB_RADIUS + 0.2, e)
			_ink_ring(lp, closing - 0.14, closing + 0.14, Color(INK_HOT, 0.35 + 0.5 * e), 0.07)
		elif _jerk_s[jk] > 0.0:
			_ink_ring(lp, reach * (1.0 - 0.3 * _jerk_s[jk]) - 0.3, reach * (1.0 - 0.3 * _jerk_s[jk]), Color(INK_DARK, 0.85 * _jerk_s[jk]), 0.07)
	var lash: PackedFloat32Array = s[23]
	if lash.size() >= 6 and (lash[4] > 0.0 or lash[5] > 0.0):
		var p0 := Vector2(lash[0], lash[1])
		var p1 := Vector2(lash[2], lash[3])
		var length := p0.distance_to(p1)
		var d := (p1 - p0) / maxf(length, 0.01)
		var side := Vector2(-d.y, d.x)
		if lash[4] > 0.0:
			var k2 := clampf(1.0 - lash[4] / Rules.NIAN_LASH_WARN, 0.0, 1.0)
			# The lane it will whip down, washed in, and the loose cable snaking along it, pulling straight.
			_ink_lane(p0, p1, Rules.NIAN_LASH_HALF_WIDTH, Color(LASH_COL, 0.1 + 0.3 * k2), 0.06)
			var amp := Rules.NIAN_LASH_HALF_WIDTH * 0.9 * pow(1.0 - k2, 1.5)
			var pts := PackedVector2Array()
			var steps := maxi(8, ceili(length / 0.45))
			for i in steps + 1:
				var u := float(i) / steps
				var wave := sin(u * length * 1.1 - _time * 9.0) * amp * sin(PI * u)
				pts.append(p0.lerp(p1, u) + side * wave)
			_ink_path(pts, 0.12 + 0.2 * k2, Color(LASH_COL, 0.45 + 0.5 * k2), 0.07, true)
		else:
			var fade := clampf(lash[5] / maxf(Rules.NIAN_LASH_SHOW, 0.05), 0.0, 1.0)
			_ink_lane(p0, p1, Rules.NIAN_LASH_HALF_WIDTH, Color(LASH_COL, 0.35 * fade), 0.06)
			_ink_lane(p0, p1, Rules.NIAN_LASH_HALF_WIDTH * 0.45, Color(0.85, 1.0, 0.9, 0.9 * fade), 0.07, true)


# --- The shadow on the paper screen ------------------------------------------------------

## Whether it has drawn its shadow on a paper screen yet (for tests).
func shadow_drawn() -> bool:
	return _shadow_seen


## Its paper screen: the arena view's "PaperScreen", or its own.
func _find_screen() -> Node3D:
	if _screen != null and is_instance_valid(_screen) and _shadow_im != null:
		return _screen
	_screen = null
	if get_parent() != null:
		_screen = get_parent().get_node_or_null("ArenaView/PaperScreen") as Node3D  # the arena view's
	if _screen == null:
		var top: Node = self
		while top.get_parent() != null:
			top = top.get_parent()
		_screen = top.find_child("PaperScreen", true, false) as Node3D
	if _screen == null:
		_screen = Node3D.new()
		_screen.name = "OwnPaperScreen"
		_screen.set_meta("size", OWN_SCREEN_SIZE)
		_screen.top_level = true
		add_child(_screen)
		_screen.position = Vector3(0.0, Rules.PUPPET_SCREEN_LIFT, -Rules.PUPPET_SCREEN_BACK)
		_screen.rotation.x = -deg_to_rad(Rules.PUPPET_SCREEN_LEAN_DEG)
		var paper := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = OWN_SCREEN_SIZE
		paper.mesh = q
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.albedo_color = Color("f3dfb0")
		paper.material_override = pm
		paper.position = Vector3(0, OWN_SCREEN_SIZE.y * 0.5, 0)
		_screen.add_child(paper)
	if _screen != null:
		_shadow_im = ImmediateMesh.new()
		if _shadow_node != null and is_instance_valid(_shadow_node):
			_shadow_node.queue_free()
		_shadow_node = MeshInstance3D.new()
		_shadow_node.name = "NianShadow"
		_shadow_node.mesh = _shadow_im
		var sm := _vertex_mat()
		sm.disable_fog = true  # lamp-black, not washed out by the night's distance fog
		sm.vertex_color_is_srgb = true  # the inks are sRGB colours
		# Drawn after the backdrop's painted veil (its pale haze over the top of the
		# screen, where the paper is), so the shadow stays lamp-black.
		sm.render_priority = Material.RENDER_PRIORITY_MAX
		_shadow_node.material_override = sm
		_shadow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow_node.position = Vector3(0, 0, 0.04)
		_screen.add_child(_shadow_node)
		if _glb:
			_build_silhouette()
	return _screen


## The silhouette shadow's pieces (see SHADOW_TEX): a second Nian in a little
## world of its own, its camera, and the quad on the paper showing it.
func _build_silhouette() -> void:
	if _sh_quad != null and is_instance_valid(_sh_quad):
		_sh_quad.queue_free()
	_sh_quad = null
	if _sh_vp == null:
		var inst := (load(GLB) as PackedScene).instantiate() as Node3D
		if inst == null:
			return
		var ap := inst.find_child("AnimationPlayer", true, false)
		if ap != null:
			ap.free()  # posed by hand from the puppet's clips
		_sh_vp = SubViewport.new()
		_sh_vp.name = "NianShadowStage"
		_sh_vp.size = SHADOW_TEX
		_sh_vp.own_world_3d = true
		_sh_vp.transparent_bg = true
		_sh_vp.msaa_3d = Viewport.MSAA_4X
		_sh_vp.positional_shadow_atlas_size = 0
		_sh_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_sh_vp)
		_sh_model = inst
		_sh_vp.add_child(inst)
		var toward := Vector3(cos(SHADOW_YAW), 0.0, -sin(SHADOW_YAW))
		var flat := ShaderMaterial.new()
		flat.shader = Shader.new()
		flat.shader.code = SHADOW_FLAT_SHADER
		flat.set_shader_parameter("toward_cam", toward)
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = flat
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Its nodes, matched by path to the puppet's posed nodes.
		_sh_nodes.clear()
		_sh_limb_of.clear()
		for n: Node3D in _pose_nodes:
			_sh_nodes.append(inst.get_node_or_null(_model.get_path_to(n)) as Node3D)
			var limb := -1
			var up: Node = n
			while up != null and up != _model and limb < 0:
				limb = LIMB_NODES.find(String(up.name))
				up = up.get_parent()
			_sh_limb_of.append(limb)
		_sh_attach.clear()
		for k in NianBoss.STRINGS:
			_sh_attach.append(_attach_point(inst, ATTACH_NODES[k]))
		for arr: Array in [_sh_p, _sh_from_p]:
			arr.resize(_pose_nodes.size())
		for arr: Array in [_sh_r, _sh_from_r]:
			arr.resize(_pose_nodes.size())
		for arr: Array in [_sh_s, _sh_from_s]:
			arr.resize(_pose_nodes.size())
		# Side on, a touch from the front, so it faces the texture's right (+x on the paper).
		_sh_cam = Camera3D.new()
		_sh_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_sh_cam.size = SHADOW_VIEW
		_sh_cam.near = 1.0
		_sh_cam.far = 60.0
		_sh_vp.add_child(_sh_cam)
		var aim := Vector3(0.0, SHADOW_VIEW * 0.5 - SHADOW_FLOOR, 0.0)
		_sh_cam.look_at_from_position(aim + toward * 30.0, aim)
		_sh_cam.current = true
	_sh_mat = ShaderMaterial.new()
	_sh_mat.shader = Shader.new()
	_sh_mat.shader.code = SHADOW_PAPER_SHADER
	_sh_mat.render_priority = Material.RENDER_PRIORITY_MAX  # after the backdrop's veil (see _find_screen)
	_sh_mat.set_shader_parameter("mask", _sh_vp.get_texture())
	_sh_mat.set_shader_parameter("aspect", float(SHADOW_TEX.x) / float(SHADOW_TEX.y))
	_sh_quad = MeshInstance3D.new()
	_sh_quad.name = "NianSilhouette"
	_sh_quad.mesh = QuadMesh.new()
	_sh_quad.material_override = _sh_mat
	_sh_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_node.add_child(_sh_quad)
	_sh_quad.position.z = -0.01


## Its shadow strikes the coming pose on the paper (shadow_pose) as soon as
## the move is picked, darkening as the strike nears and flushing red in the
## last beat; otherwise it mirrors the puppet. Profile figures, as shadow
## puppets are, facing the way it faces across the arena.
func _update_shadow(s: Array, act: int, act_time: float, at: Vector2, facing: Vector2, delta: float) -> void:
	var screen := _find_screen()
	if screen == null or _shadow_im == null:
		return
	var size: Vector2 = screen.get_meta("size", OWN_SCREEN_SIZE)
	if absf(facing.x) > 0.3:
		_shadow_dir = signf(facing.x)
	if facing.length() > 0.1:
		_sh_facing = facing.normalized()
	var pose := String(s[14])
	var ticks := int(s[15])
	if pose == "":
		match act:
			NianBoss.Act.FLINCH:
				pose = "flinch"
			NianBoss.Act.DEFEATED:
				pose = "heap"
			NianBoss.Act.RAGE:
				pose = "rage"
	var radius := Rules.PUPPET_FLOOR[0]
	var u := size.y * SHADOW_UNIT * lerpf(1.1, 0.9, clampf((at.y + radius) / (2.0 * radius), 0.0, 1.0))
	var ox := clampf(at.x / radius, -1.0, 1.0) * (size.x * 0.5 - 5.0 * u)
	var dark := SHADOW_COL
	dark.a = 0.82
	if ticks > 0:
		var beat := clampf(1.0 - float(ticks) * Rules.DT / 0.4, 0.0, 1.0)
		dark = dark.lerp(Color(0.45, 0.05, 0.03), beat * 0.8)
		dark.a = 0.88 + 0.1 * beat
	if act == NianBoss.Act.DEFEATED:
		dark.a *= clampf(1.0 - (act_time - 1.0) / 3.0, 0.0, 1.0)
	if _sh_quad != null and is_instance_valid(_sh_quad):
		_update_silhouette(s, act, act_time, at, delta, size)
		return
	_clear_band(size, delta)  # the band and centre the routine's row keeps to
	_sh_cx = ox
	_shadow_im.clear_surfaces()
	_shadow_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_draw_figure(pose, Vector2(ox, 0.1 * u), u, _shadow_dir, dark, s[13] as PackedFloat32Array, size, delta)
	_shadow_im.surface_end()
	_shadow_seen = true


## The silhouette shadow, each frame: its puppet jerks into the told pose as
## the shadow Telegraph starts (a beat before the puppet) and holds it,
## trembling and flushing hot in the last beat; otherwise it mirrors the
## puppet, cut limbs hanging limp as the puppet's do. Laid on the paper where
## the puppet stands across the stage, its card turning over to face the way
## it faces, under a flickering lamp; its strings run up the paper.
func _update_silhouette(s: Array, act: int, act_time: float, at: Vector2, delta: float, size: Vector2) -> void:
	var pose := String(s[14])
	var ticks := int(s[15])
	var hp: PackedFloat32Array = s[13]
	var key := pose if ticks > 0 and SHADOW_POSES.has(pose) else ""
	if key != _sh_key:
		for i in _sh_nodes.size():
			var n := _sh_nodes[i]
			if n != null:
				_sh_from_p[i] = n.position
				_sh_from_r[i] = n.quaternion
				_sh_from_s[i] = n.scale
		_sh_blend = 0.0 if _sh_key != "-" else 1.0
		_sh_snap = key != ""
		if key != "":
			_sh_jolt = 1.0
		_sh_key = key
	# The pose it wants: the told one (pushed past the clip's coil), or the puppet's own.
	if key != "":
		var spec: Array = SHADOW_POSES[key]
		var clip := String(spec[0])
		var when := float(spec[1])
		var push := float(spec[2]) if spec.size() > 2 else SHADOW_EXAGGERATE
		if _tracks.has(clip):
			_sample(clip, _time if when < 0.0 else when, _sh_p, _sh_r, _sh_s)
		if when >= 0.0:
			for i in _sh_p.size():
				_sh_p[i] = _rest_p[i] + (_sh_p[i] - _rest_p[i]) * push
				var d := (_rest_r[i].normalized().inverse() * _sh_r[i].normalized()).normalized()
				if d.w < 0.0:
					d = -d  # the short way round
				var ang := d.get_angle()
				if ang > 0.001 and ang < PI:
					_sh_r[i] = _rest_r[i] * Quaternion(d.get_axis().normalized(), minf(ang * push, PI * 0.9))
	for i in _pose_nodes.size():
		# The puppet's own pose (and always a cut limb's: it hangs limp in the shadow too).
		if key == "" or (_sh_limb_of[i] >= 0 and _sh_limb_of[i] < hp.size() and hp[_sh_limb_of[i]] <= 0.0):
			var n := _pose_nodes[i]
			_sh_p[i] = n.position
			_sh_r[i] = n.quaternion
			_sh_s[i] = n.scale
	_sh_blend = minf(1.0, _sh_blend + delta / (SHADOW_JERK if _sh_snap else SHADOW_EASE))
	var w := _sh_blend * _sh_blend * (3.0 - 2.0 * _sh_blend)
	if _sh_snap:  # ease-out-back: there at once, a little past, settling
		var x := _sh_blend - 1.0
		w = 1.0 + (SHADOW_JERK_BACK + 1.0) * x * x * x + SHADOW_JERK_BACK * x * x
	for i in _sh_nodes.size():
		var n := _sh_nodes[i]
		if n == null:
			continue
		n.position = _sh_from_p[i].lerp(_sh_p[i], w)
		n.quaternion = _sh_from_r[i].slerp(_sh_r[i], w).normalized()
		n.scale = _sh_from_s[i].lerp(_sh_s[i], w)
		var lk := _sh_limb_of[i] if i < _sh_limb_of.size() else -1
		if lk >= 0 and lk < NianBoss.STRINGS and (_jerk_t[lk] > 0.0 or _jerk_s[lk] > 0.0):
			n.quaternion = (n.quaternion * _jerk_turn(lk)).normalized()  # its shadow limb twitches and jerks too
	# Its root swings, squashes and shivers as the puppet's does.
	_sh_model.transform = Transform3D(_model.transform.basis, Vector3(0.0, _model.transform.origin.y, 0.0))
	_sh_jolt = maxf(0.0, _sh_jolt - delta / 0.25)
	# The lamp: a flame's slow flicker, the shadow's edge breathing with it.
	var flick := 0.5 + 0.25 * sin(_time * 7.3) + 0.15 * sin(_time * 13.1 + 1.0) + 0.1 * sin(_time * 23.7 + 2.0)
	var ink := SHADOW_INK
	if ticks > 0:
		var beat := clampf(1.0 - float(ticks) * Rules.DT / 0.4, 0.0, 1.0)
		ink = ink.lerp(SHADOW_HOT, beat * 0.85)
	if act == NianBoss.Act.DEFEATED:
		ink.a = clampf(1.0 - (act_time - 1.0) / 3.0, 0.0, 1.0)
	# A lie found out: the shadow glitches LAO-green in steps as it changes to the true pose.
	var lie := clampf(float(s[29]) / maxf(Rules.NIAN_LIE_FLICKER, 0.01), 0.0, 1.0) if s.size() > 29 else 0.0
	var glitch := 0.0
	var fs := GameSettings.current().flash_scale()
	if lie > 0.0:
		# Stepped at 14 Hz, or a steady, fainter tint with reduced flashing.
		var step := floorf(_time * 14.0)
		var stepped := 0.55 + 0.45 * fposmod(sin(step * 12.9898) * 43758.5453, 1.0) if fs >= 1.0 else 0.7
		glitch = lie * stepped * fs
		ink = ink.lerp(SHADOW_LIE, glitch)
	var lin := ink.srgb_to_linear()
	lin.a = ink.a
	_sh_mat.set_shader_parameter("ink", lin)
	_sh_mat.set_shader_parameter("soft", 0.006 + 0.006 * flick)
	# Where on the paper: across it as across the stage, a little bigger near the back.
	# Kept in the band of paper the HUD leaves clear (see _clear_band), across
	# its middle (under the Boss bar's span, clear of the portraits and plaque).
	var radius := Rules.PUPPET_FLOOR[0]
	var band := _clear_band(size, delta)
	var h := (band - SHADOW_BOTTOM * size.y) * lerpf(1.0, 0.92, clampf((at.y + radius) / (2.0 * radius), 0.0, 1.0))
	h *= 1.0 + 0.012 * (flick - 0.5)
	var wdt := h * float(SHADOW_TEX.x) / float(SHADOW_TEX.y)
	var cx := clampf(at.x / radius, -1.0, 1.0) * size.x * SHADOW_ACROSS
	_sh_cx = cx
	cx += (sin(_time * 57.0) + 0.5 * sin(_time * 83.0)) * 0.03 * h * _shiver
	if fs >= 1.0:
		cx += (fposmod(sin(floorf(_time * 14.0) * 78.233) * 43758.5453, 1.0) - 0.5) * 0.08 * h * glitch
	# The card turns over to face the other way (never mid-dance: it spins there);
	# a swipe's lunge faces the side its claws sweep, so left and right differ.
	var want_face := _shadow_dir
	if key.begins_with("swipe"):
		want_face = swipe_side(key, _sh_facing)
	if pose != "dance" and act != NianBoss.Act.DANCE:
		_sh_face = move_toward(_sh_face, want_face, delta * 2.0 / SHADOW_FLIP)
	var face := signf(_sh_face) * maxf(absf(_sh_face), 0.04)
	(_sh_quad.mesh as QuadMesh).size = Vector2(wdt, h)
	var bottom := SHADOW_BOTTOM * size.y
	_sh_quad.position = Vector3(cx, bottom + h * 0.5, -0.01)
	_sh_quad.rotation.z = -0.05 * _sh_jolt * sin(_sh_jolt * 9.0) * face
	_sh_quad.scale = Vector3(face, 1.0 + 0.04 * _sh_jolt * sin(_sh_jolt * 12.0), 1.0)
	_draw_shadow_strings(s, act, hp, Vector2(cx, bottom), Vector2(wdt, h), face, ink, size)
	_shadow_seen = true


## Which way (+1: right on the paper) a told swipe lunges: toward the side its
## claws sweep as the camera sees it (its left or right of its facing), or by
## the limb's own side when that sweep runs toward or away from the camera.
static func swipe_side(pose: String, facing: Vector2) -> float:
	var left := pose.ends_with("l")
	var side_x := facing.y if left else -facing.y  # its left on the floor is (facing.z, -facing.x)
	if absf(side_x) > 0.35:
		return signf(side_x)
	return -1.0 if left else 1.0


## The paper's height (paper y) up to which the HUD's Boss bar leaves it clear,
## at the paper's middle, as the camera frames it now; eased.
func _clear_band(size: Vector2, delta: float) -> float:
	var want := SHADOW_TOP * size.y
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if _sh_hud == null or not is_instance_valid(_sh_hud):
		_sh_hud = null
		if is_inside_tree():
			var found := get_tree().root.find_children("*", "BossHud", true, false)
			if not found.is_empty():
				_sh_hud = found[0] as Control
	if cam != null and _sh_hud != null and _sh_hud.is_visible_in_tree() and _screen != null:
		var hud_y := _sh_hud.get_global_rect().end.y + SHADOW_HUD_GAP
		var lo := 0.0
		var hi := size.y
		if cam.unproject_position(_screen.to_global(Vector3(0, hi, 0))).y >= hud_y:
			lo = hi  # the whole paper is clear
		else:
			for i in 12:  # the paper's y whose spot on screen is the HUD's bottom
				var mid := (lo + hi) * 0.5
				if cam.unproject_position(_screen.to_global(Vector3(0, mid, 0))).y >= hud_y:
					lo = mid
				else:
					hi = mid
		want = clampf(lo, SHADOW_BAND_MIN * size.y, SHADOW_TOP * size.y)
	if _sh_band <= 0.0 or delta <= 0.0:
		_sh_band = want
	else:
		_sh_band = lerpf(_sh_band, want, 1.0 - exp(-SHADOW_BAND_EASE * delta))
	return _sh_band


## A point of the shadow's puppet on the paper (screen local; see _update_silhouette).
func _sh_on_paper(p: Vector3, base: Vector2, quad: Vector2, face: float) -> Vector2:
	var aim := Vector3(0.0, SHADOW_VIEW * 0.5 - SHADOW_FLOOR, 0.0)
	var rel := p - aim
	var view_w := SHADOW_VIEW * float(SHADOW_TEX.x) / float(SHADOW_TEX.y)
	var u := rel.dot(_sh_cam.global_basis.x) / view_w
	var v := rel.dot(_sh_cam.global_basis.y) / SHADOW_VIEW + 0.5
	return Vector2(base.x + u * quad.x * face, base.y + v * quad.y)


## Its strings on the paper: thin and dark from each limb up the paper, fading
## as they climb under the HUD; the one about to strike drawn taut and
## thrumming; a cut one a slack end swinging from the limb, its upper part
## dangling from above.
func _draw_shadow_strings(s: Array, act: int, hp: PackedFloat32Array, base: Vector2, quad: Vector2, face: float,
		ink: Color, size: Vector2) -> void:
	_shadow_im.clear_surfaces()
	_shadow_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_stri(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0, 0, 0, 0))  # never an empty surface
	var top := size.y - 0.05
	var yanked := int(s[11]) if act == NianBoss.Act.TELL or act == NianBoss.Act.POSE else -1
	var slack := act == NianBoss.Act.DEFEATED
	for k in NianBoss.STRINGS:
		var a := _sh_attach[k] if k < _sh_attach.size() else null
		if a == null or not a.is_inside_tree():
			continue
		var p := _sh_on_paper(a.global_position, base, quad, face)
		var col := Color(ink, ink.a * 0.85)
		var cut := k < hp.size() and hp[k] <= 0.0
		if cut or slack:
			# A slack end swinging from the limb, and the upper part hanging from above.
			var sw := sin(_time * 2.6 + float(k) * 1.7)
			var end := p + Vector2(0.25 * sw, -0.9) * quad.y * 0.25
			_sline_fade(p, p.lerp(end, 0.5) + Vector2(0.08 * sw * quad.y * 0.25, 0.0), 0.035, col, col)
			_sline_fade(p.lerp(end, 0.5) + Vector2(0.08 * sw * quad.y * 0.25, 0.0), end, 0.03, col, col)
			var hang := Vector2(p.x + (float(k) - 2.0) * 0.15, top)
			var low := hang + Vector2(0.4 * sin(_time * 1.9 + float(k)), -1.6)
			_sline_fade(low, hang, 0.035, Color(col, col.a * 0.6), Color(col, 0.0))
			continue
		var x_top := p.x + (float(k) - 2.0) * 0.15
		var taut := k == yanked or (int(s[10]) == NianBoss.Move.DANCE and k < 4 and yanked >= 0)
		var w := 0.06 if taut else 0.035
		var segs := 6
		var prev := p
		for i in segs:
			var f := float(i + 1) / float(segs)
			var q := p.lerp(Vector2(x_top, top), f)
			if taut:
				q.x += sin(_time * 40.0 + float(k)) * 0.06 * sin(f * PI)
			var c0 := Color(col, col.a * lerpf(1.0, 0.15, float(i) / float(segs)))
			var c1 := Color(col, col.a * lerpf(1.0, 0.15, f))
			_sline_fade(prev, q, w, c0, c1)
			prev = q
	_shadow_im.surface_end()


## A line from a to b, w wide, its colour running from ca to cb.
func _sline_fade(a: Vector2, b: Vector2, w: float, ca: Color, cb: Color) -> void:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	for v: Array in [[a - n, ca], [b - n, cb], [b + n, cb], [a - n, ca], [b + n, cb], [a + n, ca]]:
		_shadow_im.surface_set_color(v[1] as Color)
		var pt: Vector2 = v[0]
		_shadow_im.surface_add_vertex(Vector3(pt.x, pt.y, 0.0))


func _stri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	for v: Vector2 in [a, b, c]:
		_shadow_im.surface_set_color(col)
		_shadow_im.surface_add_vertex(Vector3(v.x, v.y, 0.0))


## A rotated rectangle: centre c, half size h, turned by ang.
func _srect(c: Vector2, h: Vector2, ang: float, col: Color) -> void:
	var x := Vector2.from_angle(ang) * (h.x + _grow)
	var y := Vector2.from_angle(ang + PI * 0.5) * (h.y + _grow)
	_stri(c - x - y, c + x - y, c + x + y, col)
	_stri(c - x - y, c + x + y, c - x + y, col)


func _sline(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var d := (b - a)
	_srect((a + b) * 0.5, Vector2(d.length() * 0.5 + w * 0.5, w * 0.5), d.angle(), col)  # _srect adds _grow


func _sdisc(c: Vector2, r: float, col: Color) -> void:
	r += _grow
	for i in 14:
		_stri(c, c + Vector2.from_angle(TAU * i / 14.0) * r, c + Vector2.from_angle(TAU * (i + 1) / 14.0) * r, col)


## The Nian's profile in `pose`, standing at `base` (screen units), u metres
## to its unit, facing +x if dir > 0. Its strings run up to the top of the
## screen from the limbs whose strings are on. It eases into each pose (a
## quick swing, never a pop), trembles as the blow is drawn, and is drawn twice:
## a faint, bigger penumbra under the crisp figure, a lamp's soft edge.
func _draw_figure(pose: String, base: Vector2, u: float, dir: float, col: Color, hp: PackedFloat32Array, size: Vector2,
		delta := 0.0) -> void:
	var tilt := 0.0       ## body pitch (rad, + nose up)
	var lift := 0.0       ## body raised (units)
	var head_drop := 0.0  ## head lowered (units)
	var legs := [Vector2(0.15, -1.9), Vector2(-0.15, -1.9), Vector2(0.15, -1.9), Vector2(-0.15, -1.9)]  ## fl, fr, hl, hr feet from hips
	var sway := 0.12 * sin(_time * 2.2)
	for i in 4:
		legs[i] = Vector2(sway * (1.0 if i % 2 == 0 else -1.0), -1.9)
	match pose:
		"swipe_fl", "swipe_fr":
			var i := 0 if pose == "swipe_fl" else 1
			legs[i] = Vector2(1.6, 0.6)
			tilt = 0.12
		"stomp_hl", "stomp_hr":
			tilt = 0.45
			var i := 2 if pose == "stomp_hl" else 3
			legs[i] = Vector2(-0.6, -1.0)
			legs[0] = Vector2(0.7, -1.1)
			legs[1] = Vector2(0.5, -1.2)
		"horn":
			tilt = -0.15
			head_drop = 0.9
			legs[2] = Vector2(-0.7, -1.7)
			legs[3] = Vector2(-0.5, -1.8)
		"dance":
			lift = 0.5 + 0.2 * sin(_time * 12.0)
			legs = [Vector2(1.4, -0.6), Vector2(-1.4, 0.4), Vector2(1.2, 0.5), Vector2(-1.5, -0.7)]
			tilt = 0.2 * sin(_time * 9.0)
		"flinch", "rage":
			lift = 0.8
			legs = [Vector2(1.3, -1.0), Vector2(1.0, -0.8), Vector2(-1.3, -1.0), Vector2(-1.0, -0.8)]
			head_drop = -0.4
			base.x += _rng.randf_range(-0.06, 0.06) * u
		"heap":
			lift = -1.4
			tilt = -0.1
			head_drop = 1.0
			legs = [Vector2(1.5, -0.3), Vector2(1.2, -0.4), Vector2(-1.5, -0.3), Vector2(-1.2, -0.4)]
	# Eased toward the pose it strikes.
	var want := PackedFloat32Array([tilt, lift, head_drop])
	for i in 4:
		want.append_array(PackedFloat32Array([legs[i].x, legs[i].y]))
	if _fig.size() != want.size() or delta <= 0.0:
		_fig = want
	else:
		var k := 1.0 - exp(-16.0 * delta)
		for i in _fig.size():
			_fig[i] = lerpf(_fig[i], want[i], k)
	tilt = _fig[0]
	lift = _fig[1]
	head_drop = _fig[2]
	for i in 4:
		legs[i] = Vector2(_fig[3 + i * 2], _fig[4 + i * 2])
	base.x += (sin(_time * 57.0) + 0.5 * sin(_time * 83.0)) * 0.035 * u * _shiver
	var f := func(p: Vector2) -> Vector2:
		return base + Vector2(p.x * dir, p.y) * u
	var shade := Color(col, col.a * 0.3)
	for pass_i in 2:
		_grow = 0.12 * u if pass_i == 0 else 0.0
		_figure_body(f, tilt, lift, head_drop, legs, shade if pass_i == 0 else col, dir, u, hp, size, pass_i == 1)
	_grow = 0.0


## The figure's shapes (see _draw_figure); its strings only on the crisp pass.
func _figure_body(f: Callable, tilt: float, lift: float, head_drop: float, legs: Array, col: Color, dir: float, u: float,
		hp: PackedFloat32Array, size: Vector2, strings: bool) -> void:
	var body_c := Vector2(0.0, 2.3 + lift)
	var along := Vector2.from_angle(tilt)
	var up := Vector2(-along.y, along.x)
	var front_hip := body_c + along * 1.5 - up * 0.5
	var hind_hip := body_c - along * 1.5 - up * 0.5
	var head_c := body_c + along * 2.6 + up * (0.7 - head_drop)
	# Body, a tasselled tail, the head with its jaw, one horn and a mane.
	_srect(f.call(body_c), Vector2(2.1, 0.75) * u, tilt * dir if dir > 0.0 else PI - tilt, col)
	_sline(f.call(body_c - along * 2.1), f.call(body_c - along * 2.7 + up * 0.6), 0.25 * u, col)
	_sdisc(f.call(body_c - along * 2.8 + up * 0.7), 0.3 * u, col)
	_sdisc(f.call(head_c), 0.85 * u, col)
	_srect(f.call(head_c + along * 0.6 - up * 0.45), Vector2(0.55, 0.22) * u, (tilt - 0.2) * dir, col)
	_stri(f.call(head_c + up * 0.6 + along * 0.1), f.call(head_c + up * 0.5 + along * 0.6),
		f.call(head_c + up * (1.6 - head_drop * 0.5) + along * (0.7 + head_drop * 0.8)), col)
	for m in 5:
		_sline(f.call(head_c - along * 0.5 + up * (0.4 - 0.25 * m)), f.call(head_c - along * 1.2 + up * (0.2 - 0.3 * m)),
			0.14 * u, col)
	# Legs: the far ones a shade lighter, so the four read.
	var feet: Array[Vector2] = []
	for i in 4:
		var hip := front_hip if i < 2 else hind_hip
		var c := col if i % 2 == 0 else Color(col.lerp(Color(0.3, 0.25, 0.2), 0.25), col.a)
		var foot: Vector2 = hip + legs[i]
		var knee := hip.lerp(foot, 0.5) + Vector2(0.15 if i < 2 else -0.15, 0.0)
		_sline(f.call(hip), f.call(knee), 0.42 * u, c)
		_sline(f.call(knee), f.call(foot), 0.36 * u, c)
		_sdisc(f.call(foot), 0.26 * u, c)
		feet.append(knee)
	# The strings, up to the top of the paper.
	if not strings:
		return
	var top := size.y - 0.05
	var pts: Array[Vector2] = [f.call(feet[0]), f.call(feet[1]), f.call(feet[2]), f.call(feet[3]), f.call(head_c + up * 0.8)]
	for k in NianBoss.STRINGS:
		if k < hp.size() and hp[k] <= 0.0:
			continue
		var p: Vector2 = pts[k]
		_sline(p, Vector2(p.x + (float(k) - 2.0) * 0.15, top), 0.05, Color(col, col.a * 0.8))


# --- The green eye ---------------------------------------------------------------------

## A huge green eye opening in the clouds above the arena: LAO-9000.
func _update_eye(s: Array, delta: float) -> void:
	var line := int(s[25])
	if line >= 0 and not _eye_on:
		_open_eye()
	if _eye == null:
		return
	_eye_open = move_toward(_eye_open, 1.0, delta * 1.2)
	var blink := 1.0 if fmod(_time, 3.7) > 0.12 else 0.15
	_eye.scale = Vector3(1.0, maxf(0.02, smoothstep(0.0, 1.0, _eye_open) * blink), 1.0)
	var iris := _eye.get_node("Iris") as Node3D
	iris.position.x = 0.9 * sin(_time * 0.6)


func _open_eye() -> void:
	_eye_on = true
	_eye = Node3D.new()
	_eye.name = "GreenEye"
	_eye.top_level = true
	add_child(_eye)
	_eye.position = EYE_AT  # top_level: its position is in the world
	_eye.rotation.x = -0.9  # tipped to look down at the team and the camera
	var cloud := StandardMaterial3D.new()
	cloud.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud.albedo_color = Color(0.02, 0.08, 0.05, 0.75)
	ModelKit.part(_eye, ModelKit.sphere(1.0), cloud, Vector3(0, 0, -0.3), Vector3.ZERO, Vector3(EYE_SIZE * 1.5, EYE_SIZE * 0.8, 0.2))
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color("b8ffd8")
	ModelKit.part(_eye, ModelKit.sphere(1.0), white, Vector3.ZERO, Vector3.ZERO, Vector3(EYE_SIZE, EYE_SIZE * 0.5, 0.25))
	var iris := Node3D.new()
	iris.name = "Iris"
	_eye.add_child(iris)
	var green := StandardMaterial3D.new()
	green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green.albedo_color = Color("1dff6e")
	ModelKit.part(iris, ModelKit.sphere(1.0), green, Vector3(0, 0, 0.12), Vector3.ZERO, Vector3(EYE_SIZE * 0.36, EYE_SIZE * 0.36, 0.2))
	ModelKit.part(iris, ModelKit.sphere(1.0), ModelKit.flat(Color("021a0a")), Vector3(0, 0, 0.2), Vector3.ZERO,
		Vector3(EYE_SIZE * 0.08, EYE_SIZE * 0.3, 0.2))


# --- Events ------------------------------------------------------------------------------

## Its own sound if made yet, else an older one.
func _cue(sound: String, fallback: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sfx != null and sfx.has(sound):
		_play(sound)
	elif fallback != "":
		_play(fallback, volume_db, pitch)


func on_event(ev: Dictionary) -> void:
	var at := Vector3(float(ev.get("x", 0.0)), 0.3, float(ev.get("z", 0.0)))
	match String(ev["t"]):
		"boss_hit":
			_flash = 1.0 if bool(ev.get("stun", false)) else 0.35
			if bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.9)
				_shake = maxf(_shake, clampf(float(ev.get("dmg", 0.0)) / 60.0, 0.06, 0.3))
			else:
				_play("brace", -6.0, 1.2)  # a hollow clack off lacquered wood
		"nian_pose":
			_cue("nian_creak", "pingpong_pok", -6.0, 0.6)
		"nian_lie":
			# The Lying shadow is caught out: LAO-9000's lock-on glitch and a snap of the joints.
			_play("ai_lock_on", -4.0, 1.25)
			_cue("nian_creak", "pingpong_pok", -6.0, 1.3)
		"nian_swipe":
			_cue("nian_swipe", "intro_rush_short", -4.0, 1.2)
		"nian_stomp":
			_cue("nian_stomp", "impact_thud", 0.0, 0.7)
			_shake = maxf(_shake, 0.3)
			_puff(at, 10, 3.0)
		"nian_horn_charge":
			_cue("nian_horn_charge", "intro_rush_short", -3.0, 0.8)
			_shake = maxf(_shake, 0.12)
		"nian_dance":
			_cue("nian_dance", "swing_charge", -4.0, 1.6)
		"nian_hit":
			_play("hit_full", 0.0, 0.8)
			NianKnockoffs.note(ev)
			_shake = maxf(_shake, 0.22)
		"nian_string_hit":
			_play("hit_2", -6.0, 1.5)
			_string_struck(int(ev.get("k", -1)))
		"nian_string_cut":
			var k := int(ev.get("k", -1))
			_cut_juice(k)
			if k >= 0 and k < _cut.size() and _cut[k] == 0:
				_drop_cable(k)
			_cue("nian_string_cut", "smash_whistle", -2.0, 1.4)
			_shake = maxf(_shake, CUT_SHAKE)
			_flash = GameSettings.current().flash_scale()
		"nian_flinch":
			_rattle = 0.6
			_cue("nian_flinch", "tile_smash", -2.0, 1.3)
			_shake = maxf(_shake, 0.25)
		"nian_jerk_warn":
			# A struck string's limb twitches: a quick, high creak (its String jerk is coming).
			if sfx != null and sfx.has("nian_creak"):
				_play("nian_creak", -2.0, 1.6)
			else:
				_play("pingpong_pok", -4.0, 1.3)
			_string_struck(int(ev.get("k", -1)))
		"nian_string_jerk":
			if sfx != null and sfx.has("nian_swipe"):
				_play("nian_swipe", -5.0, 1.7)
			else:
				_play("slice", -4.0, 1.4)
			_shake = maxf(_shake, 0.12)
			_puff(at, 5, 2.0)
		"nian_jerk_parried":
			_play("parry", 0.0, 0.9)
			_string_struck(int(ev.get("k", -1)))
		"nian_lash_warn":
			_play("swing_charge", -8.0, 1.8)
		"nian_cable_lash":
			_cue("nian_cable_lash", "slice", -2.0, 0.7)
			_shake = maxf(_shake, 0.2)
		"nian_rage":
			_play("twist_gong", 0.0, 0.8)
			_shake = maxf(_shake, 0.45)
		"nian_collapse":
			for k in NianBoss.STRINGS:
				if _cut[k] == 0:
					_drop_cable(k)
			_cue("nian_collapse", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.5)
			_puff(at, 24, 4.0)
			_splinters(at + Vector3(0, 1.0, 0), 12)
		"ringout":
			_maybe_bow(int(ev.get("id", -1)))
		"firecracker_hit":
			_firecracker_lit(Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0))))
		"nian_eye":
			if not _eye_on:
				_open_eye()
			_cue("nian_eye", "ai_reboot", -2.0, 0.8)


# --- Puppet routine and Lying shadow, on the paper screen ---------------------------------
# Kept apart from the shadow figure so it can be restyled on its own. Reads
# snapshot 27 (the routine's poses still to strike), 28 (ticks until each) and
# 29 (seconds left of a lie's green flicker).

## The paper this draws on (the shadow's) and its own mesh there.
var _routine_im: ImmediateMesh = null
var _routine_node: MeshInstance3D = null
var _routine_side := 0.0  ## which side of the paper's middle its row runs (+1 / -1)
var _routine_fade := 1.0  ## the row's opacity: it fades out, swaps sides, fades back in
## How fast (per second) the row fades out and back in as it swaps sides.
const ROUTINE_FADE_RATE := 8.0


## The routine's poses still to come as a row of shadow-ink glyphs in the
## shadow's band of paper (clear of the HUD), on the side away from the shadow,
## the next one first, biggest and flushing hot as it nears, each with an ink
## bar for how long until it strikes; and, as a lie is found out, a stepped
## LAO-green glitch round the shadow while it changes to the true pose.
func _update_routine(s: Array, delta: float) -> void:
	if s.size() < 30 or _screen == null or not is_instance_valid(_screen):
		return
	if _routine_node == null or not is_instance_valid(_routine_node) or _routine_node.get_parent() != _screen:
		_routine_im = ImmediateMesh.new()
		_routine_node = MeshInstance3D.new()
		_routine_node.name = "NianRoutine"
		_routine_node.mesh = _routine_im
		var m := _vertex_mat()
		m.disable_fog = true
		m.vertex_color_is_srgb = true  # the inks are sRGB colours
		m.render_priority = Material.RENDER_PRIORITY_MAX  # after the backdrop's veil, as the shadow
		_routine_node.material_override = m
		_routine_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_routine_node.position = Vector3(0, 0, 0.06)
		_screen.add_child(_routine_node)
	var size: Vector2 = _screen.get_meta("size", OWN_SCREEN_SIZE)
	var poses: PackedStringArray = s[27]
	var ticks: PackedInt32Array = s[28]
	var flick := float(s[29])
	var band := _sh_band if _sh_band > 0.0 else SHADOW_TOP * size.y
	_routine_im.clear_surfaces()
	_routine_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_rtri(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0, 0, 0, 0))  # never an empty surface
	# The row runs outward from the paper's middle, on the side the shadow is not.
	# When the shadow crosses the middle, the row fades out, then reappears on
	# the other side, never sliding through the shadow.
	var side := -1.0 if _sh_cx > 0.0 else 1.0
	if _routine_side == 0.0:
		_routine_side = side
	if side != _routine_side:
		_routine_fade = maxf(0.0, _routine_fade - ROUTINE_FADE_RATE * delta)
		if _routine_fade <= 0.0:
			_routine_side = side
	else:
		_routine_fade = minf(1.0, _routine_fade + ROUTINE_FADE_RATE * delta)
	var fs := GameSettings.current().flash_scale()
	var g := band * 0.22
	var y := band * 0.42
	var x := size.x * 0.12 * _routine_side
	for i in poses.size():
		var gi := g * (1.0 if i == 0 else 0.72)
		var c := Vector2(x + _routine_side * gi, y)
		x += _routine_side * gi * 2.5
		var left := float(ticks[i]) * Rules.DT if i < ticks.size() else 0.0
		var col := SHADOW_INK if i == 0 else SHADOW_INK.lerp(Color(0.32, 0.2, 0.12), 0.6)  # later ones paler, still opaque
		if i == 0:
			col = Color(col.lerp(SHADOW_HOT, clampf(1.0 - left / 0.6, 0.0, 1.0) * 0.85), col.a)
		var lie := clampf(flick / maxf(Rules.NIAN_LIE_FLICKER, 0.01), 0.0, 1.0)
		if lie > 0.0 and i == 0:
			var blink := 0.5 + 0.5 * signf(sin(_time * 18.0)) if fs >= 1.0 else 0.6
			col = Color(col.lerp(SHADOW_LIE, lie * blink * fs), col.a)
		col.a *= _routine_fade
		_rglyph(poses[i], c, gi, Color(col, col.a * 0.25), gi * 0.12)  # its lamp-soft edge
		_rglyph(poses[i], c, gi, col)
		var bar := gi * clampf(left / 2.0, 0.05, 1.0)
		_rrect(c + Vector2(0, -gi * 1.45), Vector2(bar, gi * 0.12), col)
	if flick > 0.0:
		# Round the shadow only (not the whole paper): stepped glitch bars, LAO-green.
		var lie := clampf(flick / maxf(Rules.NIAN_LIE_FLICKER, 0.01), 0.0, 1.0) * fs
		var step := floorf(_time * 14.0) if fs >= 1.0 else 0.0  # held still with reduced flashing
		for j in 4:
			var r := fposmod(sin((step + float(j) * 7.0) * 12.9898) * 43758.5453, 1.0)
			var r2 := fposmod(sin((step + float(j) * 3.0) * 78.233) * 12543.11, 1.0)
			var yy := band * (0.1 + 0.8 * r)
			var w := band * (0.5 + 0.9 * r2)
			_rrect(Vector2(_sh_cx + (r2 - 0.5) * band * 0.6, yy), Vector2(w, band * 0.025),
				Color(LASH_COL, 0.55 * lie))
		_rrect(Vector2(_sh_cx, band * 0.5), Vector2(band * 1.1, band * 0.5), Color(LASH_COL, 0.12 * lie))
	_routine_im.surface_end()


func _rtri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	for v: Vector2 in [a, b, c]:
		_routine_im.surface_set_color(col)
		_routine_im.surface_add_vertex(Vector3(v.x, v.y, 0.0))


func _rrect(c: Vector2, h: Vector2, col: Color) -> void:
	_rtri(c - h, c + Vector2(h.x, -h.y), c + h, col)
	_rtri(c - h, c + h, c + Vector2(-h.x, h.y), col)


## A small sign for a pose: a claw fan (swipe), a foot and its ring (stomp),
## a horn, or a spinning star (dance); left or right for the limb's side.
func _rglyph(pose: String, c: Vector2, g: float, col: Color, grow := 0.0) -> void:
	var side := swipe_side(pose, _sh_facing) if pose.begins_with("swipe") else (-1.0 if pose.ends_with("l") else 1.0)
	g += grow
	if pose.begins_with("swipe"):
		for j in 4:
			var a0 := lerpf(-0.9, 0.9, float(j) / 4.0)
			var a1 := lerpf(-0.9, 0.9, float(j + 1) / 4.0)
			_rtri(c - Vector2(side * g * 0.5, 0), c + Vector2(side * cos(a0), sin(a0)) * g,
				c + Vector2(side * cos(a1), sin(a1)) * g, col)
	elif pose.begins_with("stomp"):
		var foot := c + Vector2(side * g * 0.35, 0)
		_rrect(foot + Vector2(0, g * 0.3), Vector2(g * 0.22, g * 0.6), col)
		for j in 10:
			var a0 := TAU * float(j) / 10.0
			var a1 := TAU * float(j + 1) / 10.0
			var r0 := g * 0.75
			var r1 := g * 0.95
			var p0 := Vector2(cos(a0), sin(a0) * 0.35)
			var p1 := Vector2(cos(a1), sin(a1) * 0.35)
			var o := foot - Vector2(0, g * 0.35)
			_rtri(o + p0 * r0, o + p0 * r1, o + p1 * r1, col)
			_rtri(o + p0 * r0, o + p1 * r1, o + p1 * r0, col)
	elif pose == "horn":
		_rtri(c + Vector2(-g * 0.55, -g * 0.8), c + Vector2(g * 0.55, -g * 0.8), c + Vector2(g * 0.15, g), col)
	else:
		for j in 3:
			var a := TAU * float(j) / 3.0
			_rtri(c, c + Vector2.from_angle(a) * g, c + Vector2.from_angle(a + 0.7) * g * 0.6, col)


# --- Juice: string cuts, string wear, its reactions --------------------------------------
# Kept to their own functions (and the state below) so they merge apart from the
# rest: a cut string snaps (a hit-stop, the cable whipping up into the sky, sparks
# and rivets off the joint, a camera jolt); each cable shows its own string's wear
# (glowing less steadily, nicked and frayed, flashing when struck); and overlays on
# the model, only while it is idle or stepping so they never hide a coming
# attack's pose: it cowers behind a foreleg from a lit bundle flying near, and
# bows, mocking, after knocking a fighter off.

## A cut: the client's hit-stop (s, its setting applies) and camera jolt (its
## shake setting applies).
const CUT_HITSTOP := 0.09


## How long the cut's whip and sparks hang before flying: the cut's hit-stop,
## or none with hit-stop switched off in the settings.
static func _cut_hold() -> float:
	return CUT_HITSTOP if GameSettings.current().hitstop_on() else 0.0
const CUT_SHAKE := 0.5
## The cut cable's whip: segments, how long it lasts (s), how hard its free end
## is flung out sideways (m) and how much it writhes (m).
const WHIP_SEGS := 16
const WHIP_TIME := 1.15
const WHIP_FLING := 3.2
const WHIP_WAVE := 1.5
const WHIP_RECOIL := 3.0
const SPARK_COL := Color(1.0, 0.93, 0.6)
const SPARKS := 18
const RIVETS := 6
## A worn string's fray: how far up the cable from its eyelet (m), and its strands.
const FRAY_UP := 1.3
const FRAY_STRANDS := 7
## Cowering: a lit bundle this near its middle (m, where it will be FEAR_LEAD s on).
const COWER_NEAR := 7.5
const FEAR_LEAD := 0.25
## Bowing: after a Ring-out that is its doing (NianKnockoffs), as soon as it
## is idle (waiting at most BOW_WAIT s); the bow lasts BOW_LEN s.
const BOW_WAIT := 4.0
const BOW_LEN := 1.5
## The bow's beats, jerked into one after another (time s; body: pitch, yaw, roll
## added in degrees, then a drop in m; the rest: each node's pose in degrees, "lead"
## the flourishing foreleg, "lead_shin" its knee, "other" the other foreleg; a lead
## pose's roll is outward-positive).
const BOW_KEYS := [
	[0.00, {"body": [6.0, 0.0, 0.0, 0.0], "head": Vector3(18, 0, -8), "lead": Vector3(30, 0, 45), "lead_shin": Vector3(-20, 0, 0)}],
	[0.24, {"body": [-10.0, 0.0, 0.0, 0.08], "head": Vector3(-15, 0, 0), "lead": Vector3(80, 0, 15), "lead_shin": Vector3(-30, 0, 0)}],
	[0.40, {"body": [-20.0, 0.0, 0.0, 0.16], "head": Vector3(-35, 0, 0), "lead": Vector3(55, 0, -35), "lead_shin": Vector3(-65, 0, 0)}],
	[0.56, {"body": [-28.0, 0.0, 0.0, 0.25], "head": Vector3(-50, 0, 10), "lead": Vector3(45, 0, -45), "lead_shin": Vector3(-85, 0, 0)}],
	[0.95, {"body": [-27.0, 0.0, 0.0, 0.25], "head": Vector3(-44, 0, -16), "lead": Vector3(45, 0, -45), "lead_shin": Vector3(-85, 0, 0)}],
	[1.15, {"body": [4.0, 0.0, 0.0, 0.0], "head": Vector3(12, 0, 0), "lead": Vector3(10, 0, 10), "lead_shin": Vector3(-10, 0, 0)}],
]

var _hitstop_req := 0.0
var _juiced := PackedFloat32Array()   ## _time each string's cut was juiced (-1: never)
var _whips: Array[Dictionary] = []    ## {"segs", "mat", "from", "side", "age"}
var _bits: Array[Dictionary] = []     ## sparks, rivets and pops: {"node", "vel", "age", "life", "kind", "spin"}
var _spark_mat: StandardMaterial3D
var _zap_mat: StandardMaterial3D      ## the AI's green sparks, among the gold ones
var _rivet_mat: StandardMaterial3D
var _pop_mat: StandardMaterial3D
var _fray_mat: StandardMaterial3D
var _struck := PackedFloat32Array()   ## each string's strike flash (1 .. 0)
var _twang := PackedFloat32Array()    ## each string's twang as it is struck (1 .. 0)
var _frays: Array[Node3D] = []
var _rx := {}                         ## the nodes the overlays pose, by name
var _calm := 0.0                      ## 1 while it is idle or stepping (eased)
var _fear := 0.0
var _fear_side := 1.0                 ## the scare is on its right (+1) or left (-1)
var _scare_t := 0.0                   ## a bundle just lit near it: scared this long at least
var _scare_at := Vector2.ZERO
var _centre_seen := Vector2.ZERO
var _fc_track := {}                   ## bundle id: [last x, z seen, _time then, velocity (Vector2)] (the snapshots carry no velocity)
var _bow_pending := -1.0
## String jerk (snapshot 30 and 31): each limb's twitch, 0..1 as it nears its
## jerk (0: none), and its jerk just landed, 1..0 as it shows.
var _jerk_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _jerk_s := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _jerk_at := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _bow_t := -1.0


func _juice_init() -> void:
	if _struck.size() == NianBoss.STRINGS:
		return
	for k in NianBoss.STRINGS:
		_juiced.append(-1.0)
		_struck.append(0.0)
		_twang.append(0.0)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.albedo_color = SPARK_COL
	_zap_mat = _spark_mat.duplicate() as StandardMaterial3D
	_zap_mat.albedo_color = CABLE_TAUT
	_rivet_mat = ModelKit.metal(GOLD)
	_rivet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pop_mat = StandardMaterial3D.new()
	_pop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pop_mat.albedo_color = Color(0.9, 1.0, 0.92, 0.9)
	_fray_mat = StandardMaterial3D.new()
	_fray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fray_mat.albedo_color = Color(CABLE_COL, 0.9)
	var strand := ModelKit.cyl(0.0, 0.035, 0.8)
	for k in NianBoss.STRINGS:
		var f := Node3D.new()
		f.top_level = true
		f.visible = false
		add_child(f)
		for i in FRAY_STRANDS:
			var pivot := Node3D.new()
			f.add_child(pivot)
			var a := TAU * (float(i) + 0.3 * float(k)) / FRAY_STRANDS
			pivot.rotation = Vector3(0.0, a, 0.55 + 0.5 * fposmod(float(i) * 0.618 + float(k) * 0.3, 1.0))
			var m := MeshInstance3D.new()
			m.mesh = strand
			m.material_override = _fray_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = Vector3(0.0, 0.4, 0.0)
			pivot.add_child(m)
		_frays.append(f)


## The client's hit-stop asked for since the last call (s).
func take_hitstop() -> float:
	var h := _hitstop_req
	_hitstop_req = 0.0
	return h


## This string's cut was juiced a moment ago (its cable stays cut while the
## snapshots, drawn a little behind, catch up).
func _cut_is_fresh(k: int) -> bool:
	return k >= 0 and k < _juiced.size() and _juiced[k] >= 0.0 and _time - _juiced[k] < 1.0


## Its cut's whip stands in for _drop_cable's upper piece.
func _whip_owned(k: int) -> bool:
	return _cut_is_fresh(k)


## String k is cut: the hit-stop, its cable whipping away into the sky, and
## sparks and rivets off the joint.
func _cut_juice(k: int) -> void:
	_juice_init()
	if k < 0 or k >= NianBoss.STRINGS or k >= _cut.size() or _cut[k] == 1 or _cut_is_fresh(k):
		return
	if _attach.size() <= k or _attach[k] == null or not _attach[k].is_inside_tree():
		return
	_juiced[k] = _time
	_hitstop_req = maxf(_hitstop_req, CUT_HITSTOP)
	var joint := _attach[k].global_position
	_start_whip(joint)
	_joint_burst(joint)
	_puff(joint, 6, 2.5)


func _start_whip(joint: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 1)
	var mesh := ModelKit.cyl(CABLE_RADIUS * 1.25, CABLE_RADIUS * 1.25, 1.0)
	var segs: Array[MeshInstance3D] = []
	for i in WHIP_SEGS:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.top_level = true
		add_child(n)
		segs.append(n)
	# Flung out away from its middle, with a little chance in it.
	var out := joint - global_position
	out.y = 0.0
	var side := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	if out.length() > 0.2:
		side = out.normalized() + side * 0.5
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	_whips.append({"segs": segs, "mat": mat, "from": joint, "side": side, "age": 0.0})
	_update_whip(_whips.back() as Dictionary, 0.0)


## A whip's cable this frame: held taut and white through the hit-stop, then its
## free end snaps up toward the sky, flung out sideways and back, writhing.
func _update_whip(w: Dictionary, delta: float) -> bool:
	w["age"] = float(w["age"]) + delta
	var age := float(w["age"])
	var segs: Array = w["segs"]
	var mat: StandardMaterial3D = w["mat"]
	if age > WHIP_TIME + _cut_hold():
		for n: MeshInstance3D in segs:
			n.queue_free()
		return false
	var from: Vector3 = w["from"]
	var side: Vector3 = w["side"]
	var perp := side.cross(Vector3.UP)
	var t := age - _cut_hold()
	var top := from + Vector3(0.0, SKY_Y, 0.0)
	var end := from + Vector3(0.0, 0.45, 0.0)
	var amp := 0.0
	var tremble := Vector3.ZERO
	if t < 0.0:
		tremble = perp * 0.05 * sin(age * 90.0)
	else:
		# A recoil of a few metres at once, lashing about by the puppet, then yanked away up into the sky.
		var rise := WHIP_RECOIL * (1.0 - exp(-t / 0.05)) + (SKY_Y * 0.85 - WHIP_RECOIL) * pow(smoothstep(0.25, WHIP_TIME, t), 1.6)
		var fling := WHIP_FLING * sin(clampf(t / 0.6, 0.0, 1.0) * PI) * exp(-t * 0.6)
		end += Vector3(0.0, rise, 0.0) + side * fling
		amp = WHIP_WAVE * exp(-t * 1.6) * minf(1.0, t / 0.05)
	var prev := end + tremble
	for i in WHIP_SEGS:
		var u := float(i + 1) / WHIP_SEGS
		var p := end.lerp(top, u)
		var free := pow(1.0 - u, 1.4)
		var ph := u * 15.0 - maxf(t, 0.0) * 28.0
		p += (side * sin(ph) + perp * 0.6 * cos(ph * 0.8 + 1.0)) * amp * free + tremble * (1.0 - u)
		_place_cable(segs[i] as MeshInstance3D, prev, p)
		(segs[i] as MeshInstance3D).visible = u < 0.85 or t < 0.0  # fading into the sky as the cable does
		prev = p
	var hot := 1.0 if t < 0.0 else clampf(1.0 - t / 0.25, 0.0, 1.0)
	hot *= GameSettings.current().flash_scale()
	var col := CABLE_COL.lerp(Color(1, 1, 1), hot)
	col.a = clampf(1.0 - (t - 0.55) / (WHIP_TIME - 0.55), 0.0, 1.0)
	mat.albedo_color = col
	return true


## Sparks, rivets popping out and a flash off a joint as its string is cut;
## they hang there through the hit-stop, then fly.
func _joint_burst(joint: Vector3) -> void:
	var density := clampf(GameSettings.particle_density(), 0.3, 1.0)
	var spark := ModelKit.box(Vector3(0.09, 0.09, 0.55))
	for i in int(SPARKS * density):
		var d := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.2, 1.3), _rng.randf_range(-1.0, 1.0)).normalized()
		_add_bit(spark, _spark_mat if i % 3 != 0 else _zap_mat, joint, d * _rng.randf_range(5.0, 11.0),
			_rng.randf_range(0.28, 0.5), "spark")
	var rivet := ModelKit.cyl(0.17, 0.17, 0.12)
	for i in RIVETS:
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(2.0, 4.5)
		_add_bit(rivet, _rivet_mat, joint, Vector3(d.x, _rng.randf_range(5.0, 8.0), d.y), _rng.randf_range(1.2, 1.6), "rivet")
	var pop := _add_bit(ModelKit.sphere(0.5), _pop_mat, joint, Vector3.ZERO, 0.16, "pop")
	pop["node"].scale = Vector3.ONE * 0.4


## A few sparks off a struck string's frayed spot.
func _string_sparks(at: Vector3, count: int) -> void:
	var spark := ModelKit.box(Vector3(0.04, 0.04, 0.28))
	for i in count:
		var d := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.3, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var b := _add_bit(spark, _spark_mat, at, d * _rng.randf_range(3.0, 6.0), _rng.randf_range(0.2, 0.35), "spark")
		b["age"] = 0.0  # no hit-stop to hang through


func _add_bit(mesh: Mesh, mat: Material, at: Vector3, vel: Vector3, life: float, kind: String) -> Dictionary:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat if kind != "pop" else (mat.duplicate() as Material)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true
	add_child(n)
	n.position = at
	n.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)
	var b := {"node": n, "vel": vel, "age": -_cut_hold(), "life": life, "kind": kind,
		"spin": Vector3(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-14.0, 14.0), 0.0)}
	_bits.append(b)
	return b


func _update_snap_fx(delta: float) -> void:
	for i in range(_whips.size() - 1, -1, -1):
		if not _update_whip(_whips[i], delta):
			_whips.remove_at(i)
	for i in range(_bits.size() - 1, -1, -1):
		var b: Dictionary = _bits[i]
		var n: MeshInstance3D = b["node"]
		b["age"] = float(b["age"]) + delta
		var age := float(b["age"])
		var k := age / float(b["life"])
		if k >= 1.0:
			n.queue_free()
			_bits.remove_at(i)
			continue
		if age < 0.0:
			continue  # held through the hit-stop
		var v: Vector3 = b["vel"]
		match String(b["kind"]):
			"spark":
				v.y -= 16.0 * delta
				n.position += v * delta
				if v.length() > 0.1:
					n.basis = Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.95 else Vector3.RIGHT) \
						* Basis.from_scale(Vector3(1.0, 1.0, 0.6 + v.length() * 0.12))
				n.transparency = k * k
			"rivet":
				v.y -= 20.0 * delta
				var p := n.position + v * delta
				var ground := 0.06
				if p.y < ground and v.y < 0.0:
					p.y = ground
					v = Vector3(v.x * 0.55, -v.y * 0.4, v.z * 0.55)
					b["spin"] = (b["spin"] as Vector3) * 0.5
				n.position = p
				var spin: Vector3 = b["spin"]
				n.rotate_x(spin.x * delta)
				n.rotate_y(spin.y * delta)
				n.transparency = clampf((k - 0.75) / 0.25, 0.0, 1.0)
			"pop":
				n.scale = Vector3.ONE * lerpf(0.4, 2.6, sqrt(k))
				var m := n.material_override as StandardMaterial3D
				m.albedo_color.a = 0.85 * (1.0 - k) * GameSettings.current().flash_scale()
		b["vel"] = v


## A string struck (not cut): its cable flashes and twangs, sparks fly off its fray.
func _string_struck(k: int) -> void:
	_juice_init()
	if k < 0 or k >= NianBoss.STRINGS:
		return
	_struck[k] = 1.0
	_twang[k] = 1.0
	if k < _frays.size() and _cables[k].visible:
		_string_sparks(_frays[k].global_position, 5)


## Each cable shows its own string's health: it thins, its strands show, it
## glows less steadily, flickers and is nicked as it wears, frays at its eyelet,
## and flashes and twangs when struck. A cable drawn taut for a Telegraph holds
## steady.
func _wear_cables(s: Array, act: int, delta: float) -> void:
	_juice_init()
	var hp: PackedFloat32Array = s[13]
	var fs := GameSettings.current().flash_scale()
	var reduced := fs < 0.99
	for k in NianBoss.STRINGS:
		_struck[k] = maxf(0.0, _struck[k] - delta * 5.0)
		_twang[k] = maxf(0.0, _twang[k] - delta * 2.2)
		var c := _cables[k]
		var fray := _frays[k]
		if not c.visible:
			fray.visible = false
			continue
		var wear := clampf(1.0 - (hp[k] if k < hp.size() else 1.0), 0.0, 1.0)
		var steady := 1.0 - smoothstep(0.1, 0.6, _tension[k])  # a Telegraph's taut string holds steady
		# Glowing less steadily: a slow waver, then dropouts as it wears thin.
		var waver := 0.5 + 0.3 * sin(_time * (8.0 + float(k)) + float(k) * 2.0) + 0.2 * sin(_time * 23.0 + float(k) * 5.0)
		var dim := wear * (0.15 + 0.35 * waver)
		if not reduced and wear > 0.4:
			var beat := floorf(_time * 9.0 + float(k) * 13.0)
			if fposmod(sin(beat * 12.9898 + float(k)) * 43758.5453, 1.0) < (wear - 0.4) * 0.6:
				dim = 0.7
		dim *= steady
		var m := _cable_mats[k]
		var col: Color = m.get_shader_parameter("col")
		col = col.lerp(Color(0.1, 0.45, 0.25), dim * 0.5)
		col.a = 1.0 - dim * 0.7
		m.set_shader_parameter("col", col)
		m.set_shader_parameter("wear", wear * lerpf(0.4, 1.0, steady))
		m.set_shader_parameter("flash", _struck[k] * fs)
		m.set_shader_parameter("seed", float(k))
		m.set_shader_parameter("nick_rate", 0.0 if reduced else 7.0)
		# Thinner as it wears, and twanging when struck (swung about its eyelet).
		var bottom := _attach[k].global_position
		var th := 1.0 - 0.35 * wear
		c.basis = c.basis * Basis.from_scale(Vector3(th, 1.0, th))
		if _twang[k] > 0.0:
			var axis := Vector3(cos(float(k) * 1.3), 0.0, sin(float(k) * 1.3))
			var r := Basis(axis, 0.07 * _twang[k] * _twang[k] * sin(_time * 48.0))
			c.position = bottom + r * (c.position - bottom)
			c.basis = r * c.basis
		# The fray: strands splaying out a little above the eyelet, more as it wears.
		var grow := smoothstep(0.1, 0.85, wear)
		fray.visible = grow > 0.01
		if fray.visible:
			var up := c.basis.y.normalized()
			fray.position = bottom + up * FRAY_UP
			var twitch := 0.25 * sin(_time * (17.0 + float(k) * 3.0)) * wear
			fray.basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _time * 0.7 + twitch) \
				* Basis.from_scale(Vector3.ONE * (0.25 + 0.85 * grow) * (1.0 + 0.3 * _twang[k]))
			# Sputtering now and then, worn thin.
			if not reduced and wear > 0.6 and _rng.randf() < delta * (wear - 0.5) * 3.0 * steady:
				_string_sparks(fray.position, 2)
	_fray_mat.albedo_color = Color(CABLE_COL, 0.85)


# --- Its reactions (overlays on the model) -----------------------------------------------

## The nodes the overlays pose: the .glb's pivots, or the code model's.
func _find_rx_nodes() -> void:
	if _model == null:
		return
	for nm: String in ["body", "head", "leg_fl", "leg_fr", "shin_fl", "shin_fr", "paw_fl", "paw_fr", "ear_l", "ear_r", "jaw"]:
		var n := _model.find_child(nm, true, false) as Node3D
		if n != null:
			_rx[nm] = n
	if not _rx.has("body") and _code_body != null:
		_rx["body"] = _code_body
	_rx["_found"] = null


## A lit bundle golfed at `at`: if near, it is scared before the snapshots show it flying.
func _firecracker_lit(at: Vector2) -> void:
	if at.distance_to(_centre_seen) < COWER_NEAR + 2.0:
		_scare_t = 0.45
		_scare_at = at


## A fighter it hit lately was knocked off: it will bow.
func _maybe_bow(id: int) -> void:
	if NianKnockoffs.by_nian(id):
		_bow_pending = _time


## The nearest lit bundle where it will be in FEAR_LEAD s (x, z) and its distance
## from `centre` (z: INF if none). Its velocity is judged from where it was seen.
func _nearest_lit(centre: Vector2) -> Vector3:
	var best := Vector3(0.0, 0.0, INF)
	var stage := hazard as PuppetStage
	if stage == null:
		return best
	var seen := {}
	for b: Firecracker in stage.lit_bundles():
		var at := Vector2(b.pos.x, b.pos.z)
		var tr: Array = _fc_track.get(b.id, [at, _time, Vector2.ZERO])
		if at.distance_to(tr[0] as Vector2) > 0.001:
			var v := (at - (tr[0] as Vector2)) / maxf(_time - float(tr[1]), 1.0 / 60.0)
			tr = [at, _time, (tr[2] as Vector2).lerp(v.limit_length(40.0), 0.6)]
		_fc_track[b.id] = tr
		seen[b.id] = true
		var p := at + (tr[2] as Vector2) * FEAR_LEAD
		var d := minf(p.distance_to(centre), at.distance_to(centre))
		if d < best.z:
			best = Vector3(p.x, p.y, d)
	for id: int in _fc_track.keys():
		if not seen.has(id):
			_fc_track.erase(id)
	return best


## Its reactions, over the clip's pose, only while it is idle or stepping and its
## shadow tells nothing (eased out within a tenth of a second when a move starts,
## so no Telegraph is hidden).
func _react(s: Array, act: int, delta: float) -> void:
	_juice_init()
	if not _rx.has("_found"):
		_find_rx_nodes()
	# Idle or stepping, and its shadow not yet telling a move.
	var calm := (act == NianBoss.Act.IDLE or act == NianBoss.Act.STEP) and String(s[14]) == "" and int(s[15]) <= 0
	_calm = move_toward(_calm, 1.0 if calm else 0.0, delta * (4.0 if calm else 10.0))
	var centre := Vector2(float(s[1]), float(s[2]))
	_centre_seen = centre
	var right := Vector2(cos(_yaw), -sin(_yaw))
	# Fear: a lit bundle flying near.
	_scare_t = maxf(0.0, _scare_t - delta)
	var near := _nearest_lit(centre)
	var want := 0.0
	if near.z < COWER_NEAR:
		want = 1.0
		_fear_side = 1.0 if (Vector2(near.x, near.y) - centre).dot(right) >= 0.0 else -1.0
	elif _scare_t > 0.0:
		want = 1.0
		_fear_side = 1.0 if (_scare_at - centre).dot(right) >= 0.0 else -1.0
	_fear = move_toward(_fear, want, delta * (9.0 if want > _fear else 2.2))
	# The bow, once it is free to.
	if _bow_pending >= 0.0:
		if _bow_t < 0.0 and calm and act != NianBoss.Act.DEFEATED:
			_bow_t = 0.0
			_bow_pending = -1.0
		elif _time - _bow_pending > BOW_WAIT:
			_bow_pending = -1.0
	var bow_w := 0.0
	if _bow_t >= 0.0:
		_bow_t += delta
		if _bow_t > BOW_LEN or (_calm <= 0.0 and not calm):
			_bow_t = -1.0
		else:
			bow_w = _snap_ease(_bow_t) * (1.0 - smoothstep(1.15, BOW_LEN, _bow_t))
	var wf := _fear * _calm
	var wb := bow_w * _calm * (1.0 - _fear)
	if wf > 0.001:
		_cower_pose(wf)
	if wb > 0.001:
		_bow_pose(wb)


## A string's yank (as the clips' own, art/blender/bosses/nian.py): there in about
## 0.06 s, overshooting a touch, settled in about 0.3 s.
static func _snap_ease(t: float) -> float:
	if t <= 0.0:
		return 0.0
	return 1.0 - exp(-t / 0.06) * cos(TAU * t / 0.24)


## A node turned toward `deg` (its whole pose, degrees) by w.
func _rx_toward(nm: String, deg: Vector3, w: float) -> void:
	var n := _rx.get(nm) as Node3D
	if n != null:
		n.quaternion = n.quaternion.slerp(Quaternion.from_euler(deg * (PI / 180.0)), clampf(w, 0.0, 1.0)).normalized()


## A node turned by `deg` on top of its pose, and dropped `drop` m.
func _rx_add(nm: String, deg: Vector3, w: float, drop := 0.0) -> void:
	var n := _rx.get(nm) as Node3D
	if n != null:
		n.quaternion = (n.quaternion * Quaternion.from_euler(deg * (PI / 180.0) * w)).normalized()
		n.position.y -= drop * w


## Its head's string is on (a cut head hangs limp in its own overlay: left alone).
func _head_on() -> bool:
	return _cut.size() > NianBoss.HEAD and _cut[NianBoss.HEAD] == 0


## Which of its sides faces the camera (+1 right), so the covering foreleg shows.
func _camera_side() -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var fl := _rx.get("leg_fl") as Node3D
	var fr := _rx.get("leg_fr") as Node3D
	if cam == null or fl == null or fr == null or not fl.is_inside_tree():
		return _fear_side
	var at := cam.global_position
	return 1.0 if fr.global_position.distance_to(at) < fl.global_position.distance_to(at) else -1.0


## Which foreleg it uses for `side` (+1 right), or "" if both strings are cut.
func _foreleg(side: float) -> String:
	var first := NianBoss.FR if side > 0.0 else NianBoss.FL
	var second := NianBoss.FL if side > 0.0 else NianBoss.FR
	for k: int in [first, second]:
		if k < _cut.size() and _cut[k] == 0:
			return "fr" if k == NianBoss.FR else "fl"
	return ""


## Cowering from the bundle: it shies away, head dipped and turned from the bundle,
## ears flat, trembling, and covers its face with the foreleg nearer the camera
## (so it shows from the match camera).
func _cower_pose(w: float) -> void:
	var sd := _fear_side
	var tremble := Vector3(sin(_time * 47.0), 0.0, sin(_time * 39.0 + 1.0)) * 1.8
	_rx_add("body", Vector3(9.0, 4.0 * sd, -3.0 * sd) + tremble, w, -0.12)
	if _head_on():
		_rx_toward("head", Vector3(-34.0, 10.0 * sd, 10.0 * sd), w)
		_rx_toward("jaw", Vector3.ZERO, w)
		_rx_toward("ear_l", Vector3(-40, 0, 30), w)
		_rx_toward("ear_r", Vector3(-40, 0, -30), w)
	var leg := _foreleg(_camera_side())
	if leg != "":
		var inward := 1.0 if leg == "fl" else -1.0
		_rx_toward("leg_" + leg, Vector3(140.0, 0.0, 24.0 * inward), w)
		_rx_toward("shin_" + leg, Vector3(-65.0, 0.0, 0.0), w)
		_rx_toward("paw_" + leg, Vector3(-25.0, 0.0, 0.0), w)


## A mocking little bow, jerked through BOW_KEYS: chin up, a flourish of a
## foreleg, three jerks down into a deep bow with a cheeky head tilt, then
## snapped back up.
func _bow_pose(w: float) -> void:
	var leg := _foreleg(1.0)
	var out := -1.0 if leg == "fl" else 1.0  # a leg's outward roll: fl rolls out negative
	var t := _bow_t
	var i := 0
	while i + 1 < BOW_KEYS.size() and t >= float(BOW_KEYS[i + 1][0]):
		i += 1
	var cur: Dictionary = BOW_KEYS[i][1]
	var prev: Dictionary = BOW_KEYS[maxi(i - 1, 0)][1]
	var k := _snap_ease(t - float(BOW_KEYS[i][0])) if i > 0 else 1.0
	var pb: Array = prev["body"]
	var cb: Array = cur["body"]
	var body := Vector3(lerpf(pb[0], cb[0], k), lerpf(pb[1], cb[1], k), lerpf(pb[2], cb[2], k))
	_rx_add("body", body, w, lerpf(pb[3], cb[3], k))
	if _head_on():
		_rx_toward("head", (prev["head"] as Vector3).lerp(cur["head"] as Vector3, k), w)
	if leg != "":
		var pl: Vector3 = prev["lead"]
		var cl: Vector3 = cur["lead"]
		var lead := pl.lerp(cl, k)
		_rx_toward("leg_" + leg, Vector3(lead.x, lead.y, lead.z * out), w)
		_rx_toward("shin_" + leg, (prev["lead_shin"] as Vector3).lerp(cur["lead_shin"] as Vector3, k), w)
