extends BossView
## Lady Lung, the Pearl Dragon (client only, look only; ADR 0014). Draws the
## snapshot's "boss" array (DragonBoss.to_snapshot): its long body laid along
## the sim's path (flying, or lying across the void as a bridge with a flat,
## lit back that reads as walkable), its head with whiskers and mane, the
## Pearl (with LAO-9000's green glitch now and then), its Pearl bolts, and on
## the floor its Pearl holes (cups with pennants) and its Telegraphs: the
## dive's glowing landing lane, the tail's arc,
## the cloud it means to puff, the lift-off ripple running tail to head, and
## its Rage's fire clouds. Her Thunder imps ride the drifting clouds: little
## puffy cloud sprites made here from primitives (no model), jade, white and
## gold like her, two glowing eyes and a spark that swells in their Telegraph;
## their lightning orbs crackle across the floor.
##
## Its model is assets/bosses/dragon.glb (docs/boss-pearl-dragon.md): body
## nodes seg_00... laid on the sim's body points, a head node ("head", with
## whisker_l / whisker_r hidden as they break, and the claw_pearl socket), its
## clips played by act. Until that lands (or if it will not load) a code
## dragon of primitives stands in. assets/bosses/dragon_pearl.glb is the
## Pearl, a glowing sphere without it. Sounds play by event name
## (dragon_<what>.wav, a missing one skipped for an older stand-in).

const GLB := "res://assets/bosses/dragon.glb"
const PEARL_GLB := "res://assets/bosses/dragon_pearl.glb"
const BOLT_GLB := "res://assets/bosses/dragon_bolt.glb"
const ORB_GLB := "res://assets/bosses/dragon_imp_orb.glb"
const WAVE_GLB := "res://assets/bosses/dragon_cloud_wave.glb"
const FLAME_SWAY_HZ := 1.8     ## the flames' slow breathing (no frame swaps: they jittered)
const FLAME_SWAY := 0.07      ## how far they breathe, a fraction of their size
const FLAME_SPIN := 0.5       ## rad/s the Pearl's aura turns, so its tongues flow round
const PEARL_FLAME_H := 0.5    ## the Pearl aura's height, scaled so it hugs the Pearl
const BOLT_FLAME_LEN := 0.7   ## the bolt flame's tongues, shortened along its trail (+Z)
const WAVE_SEG := 2.0      ## m: one dragon_cloud_wave.glb segment's width
const WAVE_SEG_STEP := 1.6 ## m at most between segment centres, so their ends overlap
const BACK_TINT_A := 0.45  ## a returned shot's tint over its model
## The clip for each DragonBoss.Act, and the ones that loop.
const DRAGON_CLIPS := ["Idle", "DiveWindup", "Dive", "Idle", "Idle", "Bolt", "Idle", "Idle", "Laugh", "Crash",
	"Stunned", "Liftoff", "Sulk", "Laugh", "Rage", "Defeated", "DiveWindup", "DiveWindup", "Dive"]
const DRAGON_LOOPS := ["Idle", "Stunned"]
const JADE := Color("2f9e6e")
const JADE_DARK := Color("1d6b4a")
const GOLD := Color("e3b23c")
const BELLY := Color("f1d98a")
const MANE := Color("ff6a2b")
const PEARL_COL := Color("fff4f8")
const GLITCH_COL := Color("33ff88")
const LANE_COL := Color(0.95, 0.68, 0.12)
const CRASH_COL := Color(1.0, 0.45, 0.25)
const TAIL_COL := Color(0.95, 0.32, 0.1)
const FIRE_COL := Color(1.0, 0.35, 0.08, 0.75)
const BRIDGE_COL := Color(1.0, 0.93, 0.62, 0.55)
const WHIP_EASE := 0.45   ## s to ease from the tail sweep back to flight
const WHIP_LOW := 0.45    ## m: her tail's height as it sweeps the floor
const WHIP_UNWIND := 0.1  ## s: the sweep catching up from the windup's wind-back
const DRAGON_BLEND := 0.25  ## s: her head clips cross-fade a touch longer than a boar's
const WHIP_BEND := 3.0   ## m: the bend from her tail's arm onto the arc's edge
const PATH_SUBDIV := 6    ## curve samples between two of the sim's body points
const SHAPE_LAG := 0.12   ## s: how far the tail tip's shape lags the head's (follow-through)
const LIE_RATE := 7.0     ## /s: easing into and out of lying as a bridge, and of the sway
const GUST_COL := Color(0.97, 0.98, 1.0)  ## the tail sweep's wind and cloud
const GUST_OUT := 0.8    ## s the gust's wake lingers after the sweep, handing off to the wave
const PUFF_MAX := 90
const FLUTTER := preload("res://scripts/client/dragon_flutter.gd")
## Her poses (view only): springs toward each act's pose, so a release
## overshoots into follow-through instead of stopping dead.
const COIL_K := 90.0      ## the coil's stiffness (/s^2): 1 coiled back, below 0 stretched out
const COIL_C := 11.0      ## and its damping (/s): a little under critical, it overshoots
const REAR_K := 110.0     ## the rear-up before her bolts
const REAR_C := 10.0
const SNAKE_AMP := 0.42   ## m: the S-wave's sideways swing at her tail
const SNAKE_HZ := 0.38    ## its beats a second
const SNAKE_K := 0.5      ## rad a metre down her body: one S over her length
const BANK := 1.6         ## her lean into a turn per unit of curvature
const BANK_MAX := 0.65    ## and its most (the up vector's sideways part)
const CRASH_FOR := 1.3    ## s the crash's squash and bounce ring on
const LAUNCH_FOR := 1.1   ## s the lift-off's whip runs down her body
const BREATH_HZ := 0.42   ## her slow, limp breathing as a bridge
const WAVE_GROW := 0.3    ## s a wave segment takes to swell to full
const WAVE_UNFURL := 0.22 ## s the wave takes to unfurl along its front from her tail's side
const WAVE_WAKE := 3.0    ## m of churned wake behind the front
## Pearl holes, drawn only, in the Sea of Clouds' own look: a dark opening
## onto the night sky below, cloud curls (the floor's lavender scrolls)
## swirling round it into the dark, and a faint jade and gold glow at its lip;
## a jade ring where its lip draws a struck Pearl in. The one holding the
## Pearl glows pearl-pink, its curls spinning faster.
const HOLE_SKY := Color(0.07, 0.06, 0.2, 0.97)
const HOLE_DEEP := Color(0.01, 0.01, 0.06, 1.0)
const HOLE_STAR := Color(0.85, 0.85, 1.0, 0.8)
const HOLE_CURL := Color(0.56, 0.5, 0.78, 0.95)
const HOLE_CURL_DARK := Color(0.33, 0.28, 0.58, 0.95)
const HOLE_JADE := Color(0.2, 0.75, 0.5, 0.55)
const HOLE_GOLD := Color(0.95, 0.75, 0.3, 0.7)
const HOLE_PULL_COL := Color(0.2, 0.7, 0.48, 0.35)
const HOLE_SUNK_COL := Color(1.0, 0.6, 0.85, 0.9)
const HOLE_ARMS := 4       ## cloud curls swirling round each hole
const PUFF_COL := Color(0.75, 0.9, 1.0, 0.8)
## Placeholders for the modeler to redo, dark and saturated against the white
## cloud: the Cloud wave's wall (storm indigo, a violet crest), the Lock-on
## dash's mark and lanes (crimson), her Pearl bolts (deep magenta).
const WAVE_FOOT := Color(0.12, 0.14, 0.42, 0.9)
const WAVE_CREST := Color(0.45, 0.2, 0.85, 0.75)
const WAKE_COL := Color(0.5, 0.52, 0.92)  ## the churned wake behind a Cloud wave
const WAVE_HEIGHT := 1.1   ## m: the wave wall's height
const WAVE_STEPS := 40     ## segments along its arc
const DASH_COL := Color(0.78, 0.04, 0.22)
const BOLT_COL := Color(0.72, 0.05, 0.55)
const BOLT_BACK_COL := Color(0.0, 0.55, 0.4)
## Segment radii of the code dragon, head end to tail tip.
const SEG_R0 := 0.85
const SEG_R1 := 0.3

var _ground: ImmediateMesh
var _segs: Array[Node3D] = []        ## the code dragon's, or the .glb's seg_xx
var _head: Node3D
var _whiskers: Array[Node3D] = []
var _pearl: Node3D
var _pearl_mat: StandardMaterial3D
var _pearl_body: Node3D = null    ## dragon_pearl.glb's pearl and its glitch variant
var _pearl_glitch: Node3D = null
var _bolts: Array[Node3D] = []
var _bolt_flames: Array[Node3D] = []  ## per bolt: its .glb's flame_0 (null without the .glb)
var _pearl_flame: Node3D = null     ## dragon_pearl.glb's flames (flames_1, flames_2 stay hidden)
var _pearl_flame_at := Transform3D.IDENTITY
var _waves: Array[Node3D] = []      ## pooled dragon_cloud_wave.glb segments
var _wave_scene: PackedScene = null
var _back_tint: StandardMaterial3D = null
var _glb := false
var _glb_root: Node3D = null
var _laughing := 0.0
var _seen_act := -1
var _whip_out := 0.0                ## s left of the tail sweep's ease back to flight
var _whip_last := PackedFloat32Array()  ## the last sweep: pivot x, z, angle, reach, trail sign
var _laid: Array[Vector3] = []     ## each segment's eased centre, relative to the head
var _lie := 0.0                     ## 0 flying, 1 lying as a bridge, eased
var _sway := 1.0                    ## the flying sway's weight, eased
var _gust := PackedFloat32Array()  ## the last sweep's arc: centre x, z, from, span, reach
var _gust_out := 0.0                ## s left of its wake
var _puffs: Array[MeshInstance3D] = []  ## pooled cloud puffs thrown by the gust
var _puff_data := PackedFloat32Array()  ## per puff: age, life, velocity x y z, size
var _puff_rng := RandomNumberGenerator.new()  ## the view's own: puffs are drawn only
var _back_mat: StandardMaterial3D   ## her back's soft glow while she lies as a bridge
var _imps: Array[Node3D] = []        ## one per Thunder imp: [body, spark] under each
var _imp_eyes: Array[StandardMaterial3D] = []
var _imp_seen := PackedInt32Array()   ## the state each was last drawn in
var _imp_fall := PackedFloat32Array() ## s since knocked off (its tumble), or since back (its pop)
var _orbs: Array[Node3D] = []
var _wave_crests: Array[Node3D] = []  ## per pooled wave segment: its wave_crest (or null)
var _crest_at: Array[Transform3D] = []
var _wave_front := -1.0  ## m: the youngest rolling wave's radius this frame (-1: none)
var _coil := 0.0          ## spring: 1 coiled back before a dive or Streak, below 0 stretched
var _coil_v := 0.0
var _rear := 0.0          ## spring: 1 reared up before her bolts, below 0 the lunge after
var _rear_v := 0.0
var _limp := 0.0          ## 0 to 1, lying Stunned (eased)
var _blur := 0.0          ## 0 to 1, the Streak's speed blur (eased)
var _crash_t := 99.0      ## s since the crash landed
var _launch_t := 99.0     ## s since the lift-off launch
var _speed := 0.0         ## m/s her head moves (smoothed)
var _last_head := Vector3.INF
var _last_act := -1
var _bank: Array[Vector3] = []  ## per segment: its eased up vector, leaning into turns
var _flutter: Node = null
var fighters_at: Dictionary = {}  ## id -> where its view stands (the client's, for the dash's mark)


func _build() -> void:
	_rng.seed = 1717
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.6)  # cloud puffs
	_wood_mat = ModelKit.mat(GOLD)
	_ground = ImmediateMesh.new()
	var gm := MeshInstance3D.new()
	gm.mesh = _ground
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.vertex_color_use_as_albedo = true
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gm.material_override = gmat
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gm)
	_stars = Node3D.new()
	_stars.visible = false
	add_child(_stars)
	var gold := ModelKit.flat(Color("ffd76a"))
	for i in 4:
		var star := MeshInstance3D.new()
		star.mesh = ModelKit.star_mesh(0.3, 0.08)
		star.material_override = gold
		_stars.add_child(star)
	if not _load_glb():
		_code_dragon()
	_build_pearl()
	_set_overlay(_body)
	_build_back_glow()


## Her back glows softly while she lies as a bridge, so the team sees it is
## floor to run on: an additive overlay on the body segments only (the head
## stays plain, it is the opening), chained to the hit flash so both show.
func _build_back_glow() -> void:
	_back_mat = StandardMaterial3D.new()
	_back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_back_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_back_mat.albedo_color = Color(BRIDGE_COL, 0.0)
	_back_mat.next_pass = _flash_mat
	for seg in _segs:
		_set_back_overlay(seg)


func _set_back_overlay(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = _back_mat
	for c in node.get_children():
		_set_back_overlay(c)


## The .glb, with its seg_xx and head nodes found; false if missing or wrong.
func _load_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var ps := load(GLB) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var segs: Array[Node3D] = []
	var k := 0
	while true:
		var n := inst.find_child("seg_%02d" % k, true, false) as Node3D
		if n == null:
			break
		segs.append(n)
		k += 1
	var head := inst.find_child("head", true, false) as Node3D
	if segs.size() < 2 or head == null:
		inst.free()
		return false
	_glb_root = inst
	_body.add_child(inst)
	inst.scale = Vector3.ONE * Rules.DRAGON_MODEL_SCALE
	_segs = segs
	_head = head
	for w: String in ["whisker_l", "whisker_r"]:
		_whiskers.append(inst.find_child(w, true, false) as Node3D)
	var skel := head.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		_flutter = FLUTTER.new()
		skel.add_child(_flutter)
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for clip: String in DRAGON_LOOPS:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_glb = true
	return true


## A cloud dragon of primitives: a jade chain of segments with a gold belly
## and a flame mane down its back, a long head with gold horns and whiskers.
func _code_dragon() -> void:
	var jade := ModelKit.mat(JADE)
	var belly := ModelKit.mat(BELLY)
	var mane := ModelKit.flat(MANE)
	for i in Rules.DRAGON_SEGMENTS:
		var seg := Node3D.new()
		_body.add_child(seg)
		seg.top_level = true
		var k := float(i) / float(Rules.DRAGON_SEGMENTS - 1)
		var r := lerpf(SEG_R0, SEG_R1, k)
		ModelKit.part(seg, ModelKit.sphere(r), jade, Vector3.ZERO)
		ModelKit.part(seg, ModelKit.sphere(r * 0.8), belly, Vector3(0, -r * 0.35, 0))
		ModelKit.part(seg, ModelKit.cyl(0.0, r * 0.35, r * 0.9), mane, Vector3(0, r * 1.05, 0))
		_segs.append(seg)
	_head = Node3D.new()
	_head.top_level = true
	_body.add_child(_head)
	# Front is -Z, as for the models.
	ModelKit.part(_head, ModelKit.capsule(0.75, 2.4), jade, Vector3(0, 0.1, -0.2), Vector3(PI * 0.5, 0, 0))
	ModelKit.part(_head, ModelKit.box(Vector3(1.0, 0.35, 1.0)), belly, Vector3(0, -0.35, -0.9))
	var gold := ModelKit.metal(GOLD)
	for sx: float in [-1.0, 1.0]:
		ModelKit.part(_head, ModelKit.cyl(0.02, 0.12, 1.1), gold, Vector3(0.35 * sx, 0.8, 0.5), Vector3(-0.6, 0, 0.3 * sx))
		ModelKit.part(_head, ModelKit.sphere(0.16), ModelKit.flat(Color("ffef9a")), Vector3(0.42 * sx, 0.45, -0.7))
		var w := Node3D.new()
		_head.add_child(w)
		w.position = Vector3(0.45 * sx, 0.0, -1.2)
		ModelKit.part(w, ModelKit.cyl(0.03, 0.05, 1.6), gold, Vector3(0.5 * sx, 0, -0.5), Vector3(PI * 0.5, 0, -0.8 * sx))
		_whiskers.append(w)
	ModelKit.part(_head, ModelKit.cyl(0.0, 0.45, 1.2), mane, Vector3(0, 0.75, 0.6), Vector3(-0.9, 0, 0))


func _build_pearl() -> void:
	_pearl = Node3D.new()
	_pearl.top_level = true
	add_child(_pearl)
	_pearl_mat = StandardMaterial3D.new()
	_pearl_mat.albedo_color = PEARL_COL
	_pearl_mat.emission_enabled = true
	_pearl_mat.emission = Color(1.0, 0.85, 0.95)
	_pearl_mat.emission_energy_multiplier = 1.2
	_pearl_mat.metallic = 0.3
	_pearl_mat.roughness = 0.15
	var loaded := false
	if ResourceLoader.exists(PEARL_GLB):
		var ps := load(PEARL_GLB) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				_pearl.add_child(inst)
				_pearl_body = inst.find_child("pearl_body", true, false) as Node3D
				_pearl_glitch = inst.find_child("glitch", true, false) as Node3D
				_pearl_flame = inst.find_child("flames", true, false) as Node3D
				if _pearl_flame != null:
					_pearl_flame_at = _pearl_flame.transform
				loaded = true
	if not loaded:
		ModelKit.part(_pearl, ModelKit.sphere(Rules.GONG_BALL_RADIUS), _pearl_mat, Vector3.ZERO)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.9, 0.95)
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	_pearl.add_child(glow)


# --- Each frame ---------------------------------------------------------------------

func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 30:
		visible = false
		return
	visible = true
	if a.size() < 30:
		a = b
	var s: Array = b if t > 0.5 else a
	var act := int(s[5])
	var act_time := float(s[6])
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color.a = 0.28 * _flash
	_laughing = maxf(0.0, _laughing - delta)
	var head := Vector3(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[9]), float(b[9]), t), lerpf(float(a[2]), float(b[2]), t))
	var face := Vector2(float(a[3]), float(a[4])).slerp(Vector2(float(b[3]), float(b[4])), t)
	var pts := _body_points(a[18] as PackedFloat32Array, b[18] as PackedFloat32Array, t)
	var whip := _whip(s, act, act_time, head, delta)
	if whip.w > 0.0:
		var pose := _whip_pose(head, whip)
		for i in mini(pts.size(), pose.size()):
			pts[i] = pts[i].lerp(pose[i], whip.w)
		face = face.slerp(-Vector2.from_angle(whip.z), whip.w)
	var fade := clampf(1.0 - (act_time - 1.0) / 2.5, 0.0, 1.0) if act == DragonBoss.Act.DEFEATED else 1.0
	_pose_springs(act, act_time, float(s[10]), head, delta)
	if _glb:
		_lay_glb(head, face, pts, act, act_time, fade, whip.w, delta)
	else:
		_place_body(head, face, pts, act, act_time, fade)
	_place_pearl(a, b, t, s)
	_place_bolts(s[23] as PackedFloat32Array)
	if s.size() >= 32:
		_place_imps(a, b, t, s, delta)
		_place_orbs(s[31] as PackedFloat32Array)
	_play_dragon(act)
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], Color(0, 0, 0, 0))  # never an empty surface
	_draw_holes(s)
	_draw_bridge(s, pts, head, act, act_time)
	_glow_back(s, act, act_time)
	_draw_lane(s, act, act_time)
	if s.size() >= 35:
		_draw_lock(int(s[33]), act, act_time, float(s[10]))
		_draw_waves(s[32] as PackedFloat32Array, delta)
	_draw_blur(head)
	_draw_tail(s, act, act_time, delta)
	_draw_fire(s[22] as PackedFloat32Array)
	_draw_puff(s, act)
	if s.size() >= 32:
		_draw_imp_warn(s[30] as PackedFloat32Array)
	_ground.surface_end()
	_stars.visible = act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.CRASH
	if _stars.visible:
		var n := _stars.get_child_count()
		for i in n:
			var star := _stars.get_child(i) as Node3D
			var ang := _time * 3.2 + TAU * float(i) / float(n)
			star.position = head + Vector3(cos(ang) * 0.9, 1.6 + 0.12 * sin(ang * 2.0), sin(ang) * 0.9)
			star.rotation = Vector3(0.4, _time * 5.0 + i, 0)
	_update_dust(delta)


## Its body's points (head end first), between two snapshots.
static func _body_points(ba: PackedFloat32Array, bb: PackedFloat32Array, t: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var use_a := ba.size() == bb.size()
	for i in range(0, bb.size() - 2, 3):
		var p := Vector3(bb[i], bb[i + 2], bb[i + 1])
		if use_a:
			p = Vector3(ba[i], ba[i + 2], ba[i + 1]).lerp(p, t)
		out.append(p)
	return out


func _place_body(head: Vector3, face: Vector2, pts: Array[Vector3], act: int, act_time: float, fade: float) -> void:
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	var lift := 0.45 if lying else 0.0  # lying, its back is the floor's height plus its own
	var fwd := Vector3(face.x, 0.0, face.y)
	_head.global_position = head + Vector3(0, lift + 0.5, 0)
	if fwd.length_squared() > 0.001:
		_head.global_basis = Basis.looking_at(fwd, Vector3.UP).scaled(Vector3.ONE * (Rules.DRAGON_MODEL_SCALE if _glb else 1.0))
	var n := _segs.size()
	for i in n:
		# The model's segments spread over the sim's points.
		var u := float(i) / maxf(1.0, float(n - 1)) * float(pts.size() - 1) if pts.size() > 1 else 0.0
		var j := mini(int(u), maxi(0, pts.size() - 2))
		var p := head
		var prev := head
		if pts.size() > 1:
			p = pts[j].lerp(pts[j + 1], u - float(j))
			prev = head if j == 0 and u < 0.5 else pts[maxi(0, j - 1)]
		if not lying and act != DragonBoss.Act.DEFEATED:
			# A gentle serpentine sway in flight.
			p.y += 0.35 * sin(_time * 3.0 - float(i) * 0.6)
		elif act == DragonBoss.Act.LIFTOFF_WARN:
			# The ripple runs tail to head.
			var k := act_time / Rules.DRAGON_LIFTOFF_WARN
			var wave := exp(-pow((1.0 - float(i) / float(n)) - k, 2.0) * 60.0)
			p.y += 0.35 * wave
		p.y += lift
		var seg := _segs[i]
		seg.global_position = p
		var dir := prev - p
		if dir.length_squared() > 0.0004:
			seg.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP).scaled(Vector3.ONE * (Rules.DRAGON_MODEL_SCALE if _glb else 1.0))
		seg.visible = fade > 0.02
		if act == DragonBoss.Act.DEFEATED:
			seg.scale = Vector3.ONE * maxf(0.02, fade)
	_head.visible = fade > 0.02


## The model laid along the sim's path (docs: the model's NOTES): its head
## node's origin (the neck, on the back's top line) at the sim's head, and
## seg_i at arc length (i + 0.5) m behind it, -Z toward the head, the path at
## y = 0 when it lies as a bridge. The path is a Catmull-Rom curve through the
## sim's points, not their polyline, and each segment lies along the curve's
## chord across its own length, so the rigid segments bend as one body. The
## laid shape (relative to the head) eases toward the target, lagging more
## down the tail: turns, the whip and act changes flow instead of snapping.
## The lift-off ripple, the Defeated fade and a flying sway are the client's.
func _lay_glb(head: Vector3, face: Vector2, pts: Array[Vector3], act: int, act_time: float, fade: float, whip_w: float, delta: float) -> void:
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	_lie = _ease_to(_lie, 1.0 if lying else 0.0, LIE_RATE, delta)
	var flying := not lying and act != DragonBoss.Act.DEFEATED
	_sway = _ease_to(_sway, (1.0 - whip_w) if flying else 0.0, LIE_RATE, delta)
	var fwd := Vector3(face.x, 0.0, face.y)
	var fwd_n := fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var ctrl: Array[Vector3] = [head]
	ctrl.append_array(pts)
	for i in ctrl.size():
		ctrl[i].y = lerpf(ctrl[i].y, 0.0, _lie)
	# Her poses on the head end: coiled back and up before a dive or Streak
	# (pushed forward when stretched), reared high before bolts (and lunging
	# after), fading down the neck so the body bends into them.
	var coil_up := maxf(_coil, 0.0)
	var air := 1.0 - _lie
	var hoff := -fwd_n * (0.9 * _coil + 0.5 * _rear) * air + Vector3.UP * (0.5 * coil_up + 1.4 * _rear) * air
	for i in ctrl.size():
		var fall := exp(-float(i) * 0.75)
		ctrl[i] += Vector3(hoff.x * fall, hoff.y * exp(-float(i) * 0.45), hoff.z * fall)
		ctrl[i].y = maxf(ctrl[i].y, 0.0)
	var tail_dir := -fwd_n
	if ctrl.size() >= 2:
		tail_dir = (ctrl[-1] - ctrl[-2]).normalized() if ctrl[-1].distance_to(ctrl[-2]) > 0.001 else tail_dir
	var curve := _spline(ctrl, PATH_SUBDIV)
	var lens := PackedFloat32Array([0.0])
	for k in range(1, curve.size()):
		lens.append(lens[k - 1] + curve[k].distance_to(curve[k - 1]))
	var n := _segs.size()
	# Coiled, the segments bunch up; stretched (the Streak, the launch) they draw out.
	var spacing := clampf(1.0 - 0.16 * _coil * air, 0.82, 1.15)
	var unit := Rules.DRAGON_MODEL_SCALE * spacing
	var total := float(n) * unit
	var want: Array[Vector3] = []
	var lift_k := act_time / Rules.DRAGON_LIFTOFF_WARN if act == DragonBoss.Act.LIFTOFF_WARN else -9.0
	var shake := 0.24 * pow(clampf(lift_k, 0.0, 1.0), 1.5)
	var snake := SNAKE_AMP * _sway * clampf(1.0 + 1.3 * _coil, 0.15, 2.3)
	for i in n:
		var d := (float(i) + 0.5) * unit
		var p := _at_len(curve, lens, d, tail_dir)
		var tan := _at_len(curve, lens, maxf(d - 0.4, 0.0), tail_dir) - _at_len(curve, lens, d + 0.4, tail_dir)
		var side := Vector3(-tan.z, 0.0, tan.x).normalized() if Vector2(tan.x, tan.z).length() > 0.01 else Vector3.ZERO
		var dk := d / total
		# The sinuous S travelling down her body as she swims the air, a gentle rise and fall with it.
		p += side * snake * sin(_time * TAU * SNAKE_HZ - d * SNAKE_K) * smoothstep(0.4, 3.0, d) * (0.65 + 0.5 * dk)
		p.y += 0.22 * _sway * sin(_time * 3.0 - d * 0.6) * smoothstep(0.0, 2.0, d)
		# The lift-off: the ripple tail to head, and a growing shake to throw the riders off.
		p.y += 0.3 * exp(-pow((1.0 - dk) - lift_k, 2.0) * 60.0)
		p += side * shake * sin(_time * 31.0 + d * 1.2)
		# The launch: a whip of her body up and over, head first, the tail last.
		if _launch_t < LAUNCH_FOR:
			var u := clampf((_launch_t - d * 0.035) / 0.5, 0.0, 1.0)
			p.y += 0.9 * sin(PI * u) * (1.0 - 0.4 * dk)
		# The crash: her body bounces down its length as it slams in.
		p.y += _crash_bounce(d)
		want.append(p - head)
	if _laid.size() != n:
		_laid = want.duplicate()
	var tail_lag := SHAPE_LAG * (0.5 if act == DragonBoss.Act.TAIL else 1.0)
	for i in n:
		var tau := tail_lag * (float(i) + 1.0) / float(n)
		_laid[i] = _laid[i].lerp(want[i], 1.0 - exp(-delta / maxf(tau, 0.001)))
	while _bank.size() < n:
		_bank.append(Vector3.UP)
	var neck := ctrl[0] - head
	var breath := sin(_time * TAU * BREATH_HZ)
	var bank_gain := BANK * clampf(_speed / 8.0, 0.35, 1.5) * air
	for i in n:
		var p := head + _laid[i]
		# Along the body: from the next centre (or past the tail, straight on) to the last.
		var prev := neck if i == 0 else _laid[i - 1]
		var here := _laid[i]
		var next := _laid[i + 1] if i + 1 < n else here * 2.0 - prev
		var to_head := prev - next
		# Banking: up leans toward the inside of the turn (the change of direction along her).
		var t0 := (prev - here).normalized()
		var t1 := (here - next).normalized()
		var bend := (t0 - t1) / maxf(unit, 0.3) * bank_gain
		bend.y = 0.0
		bend = bend.limit_length(BANK_MAX)
		_bank[i] = _bank[i].lerp((Vector3.UP + bend).normalized(), 1.0 - exp(-10.0 * delta))
		var seg := _segs[i]
		seg.global_position = p
		var d := (float(i) + 0.5) * unit
		# Squash: bunched or drawn out along her, the crash's flattening, the limp breath.
		var sq := _crash_squash(d)
		var br := _limp * breath * (1.0 - 0.5 * float(i) / float(n))
		var sx := (1.0 / sqrt(spacing)) * (1.0 + 0.6 * sq) * (1.0 + 0.04 * br)
		var sy := (1.0 / sqrt(spacing)) * (1.0 - sq) * (1.0 + 0.07 * br)
		if to_head.length_squared() > 0.0001:
			var up := _bank[i] if absf(to_head.normalized().dot(_bank[i])) < 0.95 else Vector3.UP
			seg.global_basis = Basis.looking_at(to_head.normalized(), up) * Basis.from_scale(
				Vector3(sx, sy, spacing) * Rules.DRAGON_MODEL_SCALE * maxf(0.02, fade))
	# The head last, in case the model hangs it on a segment.
	var head_at := ctrl[0]
	head_at.y += _crash_bounce(0.0) + 0.04 * _limp * breath
	_head.global_position = head_at
	if fwd.length_squared() > 0.001:
		# Chin up rearing and launching, eyes down on the mark coiled, lolling limp.
		var launch := sin(PI * clampf(_launch_t / 0.6, 0.0, 1.0)) if _launch_t < LAUNCH_FOR else 0.0
		var pitch := 0.45 * _rear - 0.22 * coil_up * air + 0.4 * launch - 0.12 * _crash_squash(0.0) - 0.06 * _limp
		var roll := 0.12 * _limp * sin(_time * 0.9)
		var up := _bank[0] if n > 0 else Vector3.UP
		_head.global_basis = Basis.looking_at(fwd_n, up) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) \
			* Basis.from_scale(Vector3.ONE * Rules.DRAGON_MODEL_SCALE * maxf(0.02, fade))
	_glb_root.visible = fade > 0.02


## Her pose springs and timers, from the act: the coil before a dive or the
## Streak (stretched out in it), the rear-up before bolts, the crash, the
## limp bridge, the launch, the speed blur and how fast she is going.
func _pose_springs(act: int, act_time: float, act_len: float, head: Vector3, delta: float) -> void:
	var k := clampf(act_time / maxf(act_len, 0.01), 0.0, 1.0)
	var coil := 0.0
	match act:
		DragonBoss.Act.DIVE_WINDUP:
			coil = smoothstep(0.0, 0.6, k)
		DragonBoss.Act.DASH_LOCK:
			coil = 0.5 * smoothstep(0.0, 1.0, k)
		DragonBoss.Act.DASH_WINDUP:
			coil = lerpf(0.5, 1.0, smoothstep(0.0, 0.7, k))
		DragonBoss.Act.DIVE:
			coil = -0.35
		DragonBoss.Act.DASH:
			coil = -0.75
		DragonBoss.Act.LIFTOFF_WARN:
			coil = 0.7 * smoothstep(0.65, 1.0, k)  # gathering herself to spring
	var rear := smoothstep(0.0, 0.7, k) if act == DragonBoss.Act.BOLT_WINDUP else 0.0
	if act != _last_act:
		if act == DragonBoss.Act.CRASH:
			_crash_t = 0.0
		if _last_act == DragonBoss.Act.LIFTOFF_WARN and act != DragonBoss.Act.DEFEATED:
			_launch_t = 0.0
			_coil_v -= 14.0  # springs out of the crouch into a stretch
		if _last_act == DragonBoss.Act.BOLT_WINDUP:
			_rear_v -= 6.0   # the snap forward as the bolts fly
		_last_act = act
	var sc := _spring(_coil, _coil_v, coil, COIL_K, COIL_C, delta)
	_coil = sc.x
	_coil_v = sc.y
	var sr := _spring(_rear, _rear_v, rear, REAR_K, REAR_C, delta)
	_rear = sr.x
	_rear_v = sr.y
	_crash_t += delta
	_launch_t += delta
	_limp = _ease_to(_limp, 1.0 if act == DragonBoss.Act.STUNNED else 0.0, 3.0, delta)
	_blur = _ease_to(_blur, 1.0 if act == DragonBoss.Act.DASH else 0.0, 9.0 if act == DragonBoss.Act.DASH else 4.0, delta)
	if _last_head.x != INF and delta > 0.0:
		var v := Vector2(head.x - _last_head.x, head.z - _last_head.z).length() / delta
		_speed = _ease_to(_speed, minf(v, 40.0), 6.0, delta)
	_last_head = head
	if _flutter != null:
		_flutter.set("speed", _speed / 12.0 + 0.6 * _blur)
		_flutter.set("limp", _limp)
		_flutter.set("jaw", 0.3 * maxf(_rear, 0.0) + 0.18 * maxf(_coil, 0.0) + 0.3 * _blur)


## A damped spring from x (speed v) toward target, in small steps: (x, v).
static func _spring(x: float, v: float, target: float, stiff: float, damp: float, delta: float) -> Vector2:
	var steps := maxi(1, ceili(delta / 0.008))
	var h := delta / float(steps)
	for _i in steps:
		v += (-stiff * (x - target) - damp * v) * h
		x += v * h
	return Vector2(x, v)


## The crash's bounce at d m down her body: rebounds running head to tail, dying away.
func _crash_bounce(d: float) -> float:
	var t := _crash_t - d * 0.025
	if t <= 0.0 or t > CRASH_FOR:
		return 0.0
	return 0.45 * absf(sin(t * 9.0)) * exp(-t * 4.5)


## The crash's squash at d m down her body: flattened on impact, springing back.
func _crash_squash(d: float) -> float:
	var t := _crash_t - d * 0.025
	if t <= 0.0 or t > CRASH_FOR:
		return 0.0
	return 0.32 * exp(-t * 5.0) * cos(t * 16.0)


## v eased toward target at rate per second, frame-rate independent.
static func _ease_to(v: float, target: float, rate: float, delta: float) -> float:
	return lerpf(v, target, 1.0 - exp(-rate * delta))


## A centripetal-free (uniform) Catmull-Rom curve through pts, sub samples a span.
static func _spline(pts: Array[Vector3], sub: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var m := pts.size()
	if m < 3:
		return pts.duplicate()
	for k in m - 1:
		var p0 := pts[maxi(k - 1, 0)] if k > 0 else pts[0] * 2.0 - pts[1]
		var p1 := pts[k]
		var p2 := pts[k + 1]
		var p3 := pts[k + 2] if k + 2 < m else pts[m - 1] * 2.0 - pts[m - 2]
		for j in sub:
			var t := float(j) / float(sub)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(pts[m - 1])
	return out


## The point at arc length d along a sampled curve (lens its running lengths),
## carrying straight on along tail_dir past its end.
static func _at_len(curve: Array[Vector3], lens: PackedFloat32Array, d: float, tail_dir: Vector3) -> Vector3:
	var last := curve.size() - 1
	if d >= lens[last]:
		return curve[last] + tail_dir * (d - lens[last])
	var k := lens.bsearch(d, true)
	k = clampi(k, 1, last)
	var span := lens[k] - lens[k - 1]
	return curve[k - 1].lerp(curve[k], (d - lens[k - 1]) / span if span > 0.0001 else 0.0)


func _place_pearl(a: Array, b: Array, t: float, s: Array) -> void:
	var at := Vector3(lerpf(float(a[13]), float(b[13]), t), lerpf(float(a[14]), float(b[14]), t), lerpf(float(a[15]), float(b[15]), t))
	_pearl.global_position = at + Vector3(0, Rules.GONG_BALL_RADIUS, 0)
	_pearl.visible = at.y > -6.0 and int(s[5]) != DragonBoss.Act.DEFEATED
	var glitch := float(s[25]) > 0.0 and fmod(_time * 23.0, 1.0) < 0.6
	_pearl_mat.albedo_color = GLITCH_COL if glitch else PEARL_COL
	_pearl_mat.emission = GLITCH_COL if glitch else Color(1.0, 0.85, 0.95)
	if _pearl_flame != null:
		# A slow, flowing breath and turn, squashed low so the fire hugs the Pearl.
		var br := sin(_time * TAU * FLAME_SWAY_HZ)
		var br2 := sin(_time * TAU * FLAME_SWAY_HZ * 0.61 + 1.3)
		_pearl_flame.transform = Transform3D(Basis(Vector3.UP, _time * FLAME_SPIN).scaled(Vector3(
			1.0 + FLAME_SWAY * 0.5 * br2, PEARL_FLAME_H * (1.0 + FLAME_SWAY * br), 1.0 - FLAME_SWAY * 0.5 * br2)), Vector3.ZERO) * _pearl_flame_at
	if _pearl_glitch != null and _pearl_body != null:
		# The model's glitch variant: a terminal-green ball of glyphs.
		_pearl_glitch.visible = glitch
		_pearl_body.visible = not glitch
	# Whiskers hide as they break.
	var wh: PackedFloat32Array = s[20]
	for k in mini(2, _whiskers.size()):
		if _whiskers[k] != null:
			_whiskers[k].visible = wh[k] > 0.0


func _place_bolts(bf: PackedFloat32Array) -> void:
	var n := bf.size() / 6
	while _bolts.size() < n:
		var m := _shot_model(BOLT_GLB)
		if m == null:
			var mi := MeshInstance3D.new()
			mi.mesh = ModelKit.sphere(Rules.DRAGON_BOLT_RADIUS)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = BOLT_COL
			mi.material_override = mat
			m = mi
		m.top_level = true
		add_child(m)
		_bolts.append(m)
		_bolt_flames.append(m.find_child("flame_0", true, false) as Node3D)
	for i in _bolts.size():
		_bolts[i].visible = i < n
		if i < n:
			var back := int(bf[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			var at := Vector3(bf[i * 6 + 2], 0.7, bf[i * 6 + 3])
			_face_along(_bolts[i], at, Vector2(bf[i * 6 + 4], bf[i * 6 + 5]), 0.0)
			_tint_back(_bolts[i], back, BOLT_BACK_COL, BOLT_COL)
			var f := _bolt_flames[i]
			if f != null:
				# One flame, shortened, breathing slowly (flame_1 and flame_2 stay hidden).
				var br := sin(_time * TAU * FLAME_SWAY_HZ * 1.3 + float(i) * 2.0)
				f.scale = Vector3(1.0 + FLAME_SWAY * 0.5 * br, 1.0 + FLAME_SWAY * 0.5 * br, BOLT_FLAME_LEN * (1.0 + FLAME_SWAY * br))


## A shot's model from its .glb (pointing -Z along its flight, trail on +Z), or null.
func _shot_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


## Places a shot at `at`, -Z along its velocity (the trail behind), rolled `spin` about it.
static func _face_along(n: Node3D, at: Vector3, vel: Vector2, spin: float) -> void:
	n.global_position = at
	if vel.length_squared() > 0.0001:
		n.global_basis = Basis.looking_at(Vector3(vel.x, 0, vel.y).normalized(), Vector3.UP) * Basis(Vector3.BACK, spin)


## A shot sent back by a fighter: the .glb gets a jade overlay; the fallback sphere its colour.
func _tint_back(n: Node3D, back: bool, back_col: Color, col: Color) -> void:
	var mi := n as MeshInstance3D
	if mi != null and mi.material_override is StandardMaterial3D:
		(mi.material_override as StandardMaterial3D).albedo_color = back_col if back else col
		return
	if _back_tint == null:
		_back_tint = StandardMaterial3D.new()
		_back_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_back_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_back_tint.albedo_color = Color(BOLT_BACK_COL, BACK_TINT_A)
	_overlay(n, _back_tint if back else null)


static func _overlay(node: Node, mat: Material) -> void:
	var gi := node as GeometryInstance3D
	if gi != null and gi.material_overlay != mat:
		gi.material_overlay = mat
	for c in node.get_children():
		_overlay(c, mat)


func _play_dragon(act: int) -> void:
	if not _glb or _anim == null:
		return
	var clip := String(DRAGON_CLIPS[act]) if act < DRAGON_CLIPS.size() else "Idle"
	if _laughing > 0.0 and (act == DragonBoss.Act.CIRCLE or act == DragonBoss.Act.HOLD):
		clip = "Laugh"
	if clip == _clip or not _anim.has_animation(clip):
		return
	_clip = clip
	_anim.play(clip, DRAGON_BLEND)


# --- On the floor -------------------------------------------------------------------

func _tri(p: Array[Vector3], col: Color) -> void:
	for v in p:
		_ground.surface_set_color(col)
		_ground.surface_add_vertex(v)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, y := 0.06) -> void:
	var va := Vector3(a.x, y, a.y)
	var vb := Vector3(b.x, y, b.y)
	var vc := Vector3(c.x, y, c.y)
	var vd := Vector3(d.x, y, d.y)
	_tri([va, vb, vc], col)
	_tri([va, vc, vd], col)


func _strip(p0: Vector2, p1: Vector2, half: float, col: Color, y := 0.06) -> void:
	var d := (p1 - p0).normalized() if p1.distance_to(p0) > 0.001 else Vector2.RIGHT
	var n := Vector2(-d.y, d.x) * half
	_quad(p0 + n, p1 + n, p1 - n, p0 - n, col, y)


func _ring(c: Vector2, r: float, half: float, col: Color, y := 0.06, steps := 28) -> void:
	for k in steps:
		var a0 := TAU * k / steps
		var a1 := TAU * (k + 1) / steps
		_quad(c + Vector2.from_angle(a0) * (r - half), c + Vector2.from_angle(a1) * (r - half),
			c + Vector2.from_angle(a1) * (r + half), c + Vector2.from_angle(a0) * (r + half), col, y)


## The tail sweep, as she does it: the sim's sweep is an arm DRAGON_TAIL_REACH
## long turning about the spot it hovers over, so her body is laid along that
## arm (head at the pivot, looking out) and swings with it, its tail whipping
## round the arc's edge behind. Wound back and trembling in the windup, at the
## sim's own angle in the sweep (so the body is where the hit is), eased back
## to flight after. Returns (pivot x, pivot z, angle, weight); drawn only.
func _whip(s: Array, act: int, act_time: float, head: Vector3, delta: float) -> Vector4:
	var tl: PackedFloat32Array = s[21]
	var from := tl[2]
	var span := tl[3]
	var sgn := signf(span) if span != 0.0 else 1.0
	if act == DragonBoss.Act.TAIL_WINDUP:
		var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0)
		var ang := from - sgn * 0.35 * near + 0.06 * sin(_time * 40.0) * near
		_whip_last = PackedFloat32Array([head.x, head.z, ang, tl[4], -sgn])
		_whip_out = 0.0
		return Vector4(head.x, head.z, ang, smoothstep(0.0, 0.6, near))
	if act == DragonBoss.Act.TAIL:
		# The sim's angle, less the windup's wind-back unwinding over the first
		# WHIP_UNWIND s, so the body springs out of the windup instead of jumping.
		var unwind := 1.0 - smoothstep(0.0, WHIP_UNWIND, act_time)
		var ang := from + span * clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0) - sgn * 0.35 * unwind
		_whip_last = PackedFloat32Array([head.x, head.z, ang, tl[4], -sgn])
		_whip_out = WHIP_EASE
		return Vector4(head.x, head.z, ang, 1.0)
	if _whip_out <= 0.0 or _whip_last.size() < 5:
		return Vector4.ZERO
	_whip_out = maxf(0.0, _whip_out - delta)
	return Vector4(_whip_last[0], _whip_last[1], _whip_last[2], smoothstep(0.0, WHIP_EASE, _whip_out))


## Body points for the sweep: straight out along the arm, dropping from the
## head's height to near the floor at the arc's edge, then trailing round the
## edge behind the sweep. The turn from the arm onto the edge is a bend
## WHIP_BEND m long centred on the edge, not a corner. One point every
## DRAGON_SEG_LEN, like the sim's.
func _whip_pose(head: Vector3, whip: Vector4) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var reach := _whip_last[3] if _whip_last.size() >= 5 else Rules.DRAGON_TAIL_REACH
	var trail := _whip_last[4] if _whip_last.size() >= 5 else 1.0
	var b0 := reach - WHIP_BEND * 0.5
	var pos := Vector2(whip.x, whip.y)
	var heading := whip.z
	var d := 0.0
	var step := Rules.DRAGON_SEG_LEN / 6.0
	for i in Rules.DRAGON_SEGMENTS:
		for _k in 6:
			var mid := d + step * 0.5
			# Curvature: a sin^2 bump turning a right angle over the bend, then round the edge.
			var u := clampf((mid - b0) / WHIP_BEND, 0.0, 1.0)
			var kappa := (PI / WHIP_BEND) * sin(PI * u) * sin(PI * u) + smoothstep(0.0, 1.0, u) / reach
			heading += trail * kappa * step
			pos += Vector2.from_angle(heading) * step
			d += step
		out.append(Vector3(pos.x, lerpf(head.y, WHIP_LOW, minf(d / reach, 1.0)), pos.y))
	return out


## The Pearl holes (DragonBoss.hole_point on the sim's rim, s[11]), each a
## little cloud vortex: the sky-dark opening with a star or two, curls of
## cloud spiralling in round it, a jade and gold glow at its lip, and the
## ring where its lip draws a struck Pearl in (brighter while one is loose and
## struck). The hole holding the Pearl glows pearl-pink and spins faster.
func _draw_holes(s: Array) -> void:
	var rim := float(s[11])
	if rim <= 1.0 or int(s[5]) == DragonBoss.Act.DEFEATED:
		return
	var sunk := int(s[35]) if s.size() >= 36 else 0
	var armed := not bool(s[12]) and sunk == 0 and bool(s[29])
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var r := Rules.DRAGON_HOLE_RADIUS
	for k in range(1, DragonBoss.hole_count() + 1):
		var c := DragonBoss.hole_point(k, rim)
		var here := sunk == k
		if armed:
			_ring(c, Rules.DRAGON_HOLE_PULL_R, 0.07, Color(HOLE_PULL_COL, HOLE_PULL_COL.a * (0.6 + 0.4 * pulse)), 0.045, 36)
		# The glow at its lip, under the curls.
		_ring(c, r + 0.55, 0.3, Color(HOLE_JADE, HOLE_JADE.a * (0.7 + 0.3 * pulse)), 0.048, 28)
		_ring(c, r + 0.12, 0.08, HOLE_GOLD, 0.052, 28)
		# The opening onto the sky below.
		_disc(c, r, HOLE_SKY, 0.055, 28)
		_disc(c, r * 0.55, HOLE_DEEP, 0.058, 20)
		for i in 2:
			var a := _time * 0.3 + float(k) * 2.1 + PI * float(i)
			_disc(c + Vector2.from_angle(a) * r * (0.35 + 0.25 * float(i)), 0.04, HOLE_STAR, 0.06, 5)
		# Cloud curls spiralling in, turning slowly (fast round the Pearl).
		var spin := _time * (2.4 if here else 0.6) * (1.0 if k % 2 == 0 else -1.0)
		for arm in HOLE_ARMS:
			_hole_curl(c, r, spin + TAU * float(arm) / float(HOLE_ARMS) + float(k), k % 2 == 0)
		if here:
			var grow := fmod(_time * 1.3, 1.0)
			_ring(c, r + 0.2 + grow * 1.3, 0.09, Color(HOLE_SUNK_COL, HOLE_SUNK_COL.a * (1.0 - grow)), 0.07, 32)
			_ring(c, r + 0.12, 0.12, Color(HOLE_SUNK_COL, 0.6 + 0.4 * pulse), 0.07, 28)


## One cloud curl: a tapering band spiralling from outside the lip in over
## the edge of the opening, ending in a little curled-up tip like the floor's
## scrolls.
func _hole_curl(c: Vector2, r: float, start: float, ccw: bool) -> void:
	var turn := 1.0 if ccw else -1.0
	var steps := 9
	var prev := Vector2.ZERO
	for i in steps + 4:
		var u := float(i) / float(steps)
		var ang := start + turn * u * 2.2
		var rad := r * (1.75 - 0.95 * minf(u, 1.0))
		if i > steps:  # the curled tip
			var v := float(i - steps) / 3.0
			ang = start + turn * (2.2 + v * 2.6)
			rad = r * 0.8 + r * 0.22 * (1.0 - v)
		var p := c + Vector2.from_angle(ang) * rad
		if i > 0:
			var w := 0.17 * (1.0 - 0.6 * minf(float(i) / float(steps + 3), 1.0))
			_strip(prev, p, w + 0.04, HOLE_CURL_DARK, 0.06)
			_strip(prev, p, w, HOLE_CURL, 0.062)
		prev = p


## The bridge's colour: warm gold, flashing red as the lift-off nears.
func _bridge_col(act: int, act_time: float) -> Color:
	if act == DragonBoss.Act.LIFTOFF_WARN:
		var k := act_time / Rules.DRAGON_LIFTOFF_WARN
		return BRIDGE_COL.lerp(Color(1.0, 0.35, 0.2, 0.8), 0.5 + 0.5 * sin(_time * 18.0) * k)
	return BRIDGE_COL


## The back glow: a slow soft pulse while the bridge is up, off otherwise.
func _glow_back(s: Array, act: int, act_time: float) -> void:
	if not bool(s[28]):
		_back_mat.albedo_color.a = 0.0
		return
	var col := _bridge_col(act, act_time)
	_back_mat.albedo_color = Color(col, 0.22 + 0.1 * sin(_time * 3.0))


## Its body lying across the void: a flat, lit walkway the width of the
## bridge under it, glowing as the lift-off nears.
func _draw_bridge(s: Array, pts: Array[Vector3], head: Vector3, act: int, act_time: float) -> void:
	if not bool(s[28]) or pts.is_empty():
		return
	var col := _bridge_col(act, act_time)
	var prev := Vector2(head.x, head.z)
	for p in pts:
		var q := Vector2(p.x, p.z)
		_strip(prev, q, Rules.DRAGON_BRIDGE_WIDTH * 0.5, col, 0.4)
		prev = q


## The dive's landing lane: gold, filling as it nears (orange-red if it ends
## in a crash, so the team sees the opening coming).
func _draw_lane(s: Array, act: int, act_time: float) -> void:
	var dash := act == DragonBoss.Act.DASH_WINDUP or act == DragonBoss.Act.DASH
	if act != DragonBoss.Act.DIVE_WINDUP and act != DragonBoss.Act.DIVE and not dash:
		return
	var l: PackedFloat32Array = s[19]
	var from := Vector2(l[0], l[1])
	var to := Vector2(l[2], l[3])
	var crash := l[5] > 0.5
	var windup := act == DragonBoss.Act.DIVE_WINDUP or act == DragonBoss.Act.DASH_WINDUP
	var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0) if windup else 1.0
	var col := DASH_COL if dash else (CRASH_COL if crash else LANE_COL)
	col.a = (0.5 + 0.35 * near) if dash else (0.3 + 0.4 * near)
	_strip(from, to, l[4], col, 0.05)
	var edge := col
	edge.a = 0.85
	var d := (to - from).normalized()
	var n := Vector2(-d.y, d.x) * l[4]
	_strip(from + n, to + n, 0.08, edge, 0.06)
	_strip(from - n, to - n, 0.08, edge, 0.06)
	_strip(from, from.lerp(to, near), 0.15, Color(1, 1, 1, 0.6), 0.07)


func _draw_tail(s: Array, act: int, act_time: float, delta: float) -> void:
	_tick_puffs(delta)
	if act != DragonBoss.Act.TAIL_WINDUP and act != DragonBoss.Act.TAIL:
		# The gust's hand-off to the Cloud wave: the cone's wash and its bank of
		# cloud linger, fading, only ahead of the wave's front, so the wave rolls
		# out through them and gathers them up, and the gust's streaks blow on.
		if _gust_out > 0.0 and _gust.size() == 5:
			_gust_out = maxf(0.0, _gust_out - delta)
			var k := _gust_out / GUST_OUT
			var gc := Vector2(_gust[0], _gust[1])
			var front := maxf(_wave_front, 0.0)
			var steps := 18
			if front < _gust[4]:
				for q in steps:
					var d0 := Vector2.from_angle(_gust[2] + _gust[3] * float(q) / steps)
					var d1 := Vector2.from_angle(_gust[2] + _gust[3] * float(q + 1) / steps)
					_quad(gc + d0 * front, gc + d1 * front, gc + d1 * _gust[4], gc + d0 * _gust[4], Color(TAIL_COL, 0.3 * k * k), 0.05)
			var bumps := maxi(8, int(absf(_gust[3]) * _gust[4] / 0.55))
			var rr := _gust[4] - 0.15
			var taken := clampf((rr - front) / 1.2, 0.0, 1.0) if _wave_front > 0.0 else 1.0
			if taken > 0.0:
				for q in bumps:
					var at := gc + Vector2.from_angle(_gust[2] + _gust[3] * (float(q) + 0.5) / float(bumps)) * rr
					var rb := 0.42 + 0.1 * sin(_time * 5.0 + float(q) * 1.7) + 0.25 * (1.0 - k)
					_disc(at, rb, Color(GUST_COL, 0.8 * k * taken), 0.07)
			for m in 6:
				var r := _gust[4] * (0.3 + 0.12 * float(m))
				var a0 := _gust[2] + _gust[3] * (0.45 + 0.08 * float(m % 3) + 0.35 * (1.0 - k))
				_streak(gc, r, a0, a0 + _gust[3] * 0.4, 0.16 * k, Color(GUST_COL, 0.75 * k), 0.08)
		return
	var tl: PackedFloat32Array = s[21]
	var c := Vector2(tl[0], tl[1])
	var from := tl[2]
	var span := tl[3]
	var reach := tl[4]
	var sgn := signf(span) if span != 0.0 else 1.0
	var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0) if act == DragonBoss.Act.TAIL_WINDUP else 1.0
	var done := clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0) if act == DragonBoss.Act.TAIL else 0.0
	_gust = PackedFloat32Array([c.x, c.y, from, span, reach])
	_gust_out = GUST_OUT
	# The hit's area: a warm wash, stronger where the gust has already passed.
	var steps := 24
	for k in steps:
		var a0 := from + span * float(k) / steps
		var a1 := from + span * float(k + 1) / steps
		var col := TAIL_COL
		col.a = 0.24 + 0.3 * near if float(k + 1) / steps > done else 0.5
		_tri([Vector3(c.x, 0.05, c.y), Vector3(c.x + cos(a0) * reach, 0.05, c.y + sin(a0) * reach),
			Vector3(c.x + cos(a1) * reach, 0.05, c.y + sin(a1) * reach)], col)
	if act == DragonBoss.Act.TAIL_WINDUP:
		# Wind winding up inside it: curling streaks that race faster as the hit nears.
		for m in 6:
			var r := reach * (0.25 + 0.13 * float(m))
			var ph := fmod(_time * (0.5 + 1.8 * near) * (1.0 + 0.15 * float(m)) + 0.37 * float(m), 1.0)
			var t0 := clampf(ph * 1.3 - 0.3, 0.0, 1.0)
			var t1 := clampf(ph * 1.3, 0.0, 1.0)
			_streak(c, r, from + span * t0, from + span * t1, 0.22, Color(GUST_COL, 0.4 + 0.5 * near), 0.07)
		if _puff_rng.randf() < delta * 16.0 * near:
			var at := c + Vector2.from_angle(from + span * _puff_rng.randf()) * reach
			_spawn_puff(Vector3(at.x, 0.2, at.y), Vector3(0.0, 0.8, 0.0), 0.75, 0.9)
	else:
		# The gust front: streaks trailing the tail, and cloud thrown off it.
		var ang := from + span * done
		for m in 7:
			var r := reach * (0.2 + 0.12 * float(m))
			var behind := (0.3 + 0.25 * float((m * 5) % 3)) * sgn
			_streak(c, r, ang - behind, ang, 0.2, Color(GUST_COL, 0.85), 0.08)
		for _q in 2:
			var at := c + Vector2.from_angle(ang) * reach * _puff_rng.randf_range(0.55, 1.0)
			var v := Vector2.from_angle(ang + sgn * PI * 0.5) * _puff_rng.randf_range(3.0, 6.0) + Vector2.from_angle(ang) * 1.5
			_spawn_puff(Vector3(at.x, 0.4, at.y), Vector3(v.x, 1.2, v.y), _puff_rng.randf_range(0.9, 1.4), 0.6)
	# Its edge: a bank of billowing cloud, haloed in the warning's colour.
	var bumps := maxi(8, int(absf(span) * reach / 0.55))
	for row in 2:
		var rr := reach - 0.15 - 0.5 * float(row)
		for k in bumps:
			var at := c + Vector2.from_angle(from + span * (float(k) + 0.5 * float(row + 1)) / float(bumps)) * rr
			var rb := (0.42 - 0.12 * float(row)) + 0.1 * sin(_time * 5.0 + float(k) * 1.7 + float(row))
			if row == 0:
				_disc(at, rb + 0.12, Color(TAIL_COL, 0.95), 0.06)
			_disc(at, rb, Color(GUST_COL, 0.7 + 0.25 * near), 0.07 + 0.005 * float(row))
	_strip(c, c + Vector2.from_angle(from) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)
	_strip(c, c + Vector2.from_angle(from + span) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)


## A wind streak along the arc of radius r round c from angle a0 to a1,
## tapered at both ends.
func _streak(c: Vector2, r: float, a0: float, a1: float, half: float, col: Color, y: float) -> void:
	var n := 8
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var h0 := half * sin(PI * t0)
		var h1 := half * sin(PI * t1)
		var d0 := Vector2.from_angle(lerpf(a0, a1, t0))
		var d1 := Vector2.from_angle(lerpf(a0, a1, t1))
		_quad(c + d0 * (r - h0), c + d1 * (r - h1), c + d1 * (r + h1), c + d0 * (r + h0), col, y)


## A flat filled disc.
func _disc(c: Vector2, r: float, col: Color, y: float, steps := 10) -> void:
	for k in steps:
		var a0 := TAU * float(k) / steps
		var a1 := TAU * float(k + 1) / steps
		_tri([Vector3(c.x, y, c.y), Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r),
			Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r)], col)


## A cloud puff thrown by the gust: it grows, drifts, slows and fades.
func _spawn_puff(at: Vector3, vel: Vector3, size: float, life: float) -> void:
	var i := -1
	for k in _puffs.size():
		if not _puffs[k].visible:
			i = k
			break
	if i < 0:
		if _puffs.size() >= PUFF_MAX:
			return
		var m := MeshInstance3D.new()
		m.mesh = ModelKit.sphere(1.0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material_override = mat
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_puffs.append(m)
		_puff_data.append_array(PackedFloat32Array([0, 0, 0, 0, 0, 0]))
		i = _puffs.size() - 1
	_puffs[i].visible = true
	_puffs[i].global_position = at
	var o := i * 6
	_puff_data[o] = 0.0
	_puff_data[o + 1] = life
	_puff_data[o + 2] = vel.x
	_puff_data[o + 3] = vel.y
	_puff_data[o + 4] = vel.z
	_puff_data[o + 5] = size


func _tick_puffs(delta: float) -> void:
	for i in _puffs.size():
		var m := _puffs[i]
		if not m.visible:
			continue
		var o := i * 6
		_puff_data[o] += delta
		var k := _puff_data[o] / maxf(_puff_data[o + 1], 0.01)
		if k >= 1.0:
			m.visible = false
			continue
		var v := Vector3(_puff_data[o + 2], _puff_data[o + 3], _puff_data[o + 4])
		m.global_position += v * delta
		v *= exp(-3.0 * delta)
		_puff_data[o + 2] = v.x
		_puff_data[o + 3] = v.y
		_puff_data[o + 4] = v.z
		m.scale = Vector3(1.2, 0.8, 1.2) * _puff_data[o + 5] * (0.35 + 0.9 * sqrt(k))
		(m.material_override as StandardMaterial3D).albedo_color = Color(GUST_COL, 0.85 * pow(1.0 - k, 1.5))


func _draw_fire(ff: PackedFloat32Array) -> void:
	for i in range(0, ff.size() - 2, 3):
		var col := FIRE_COL
		col.a *= clampf(ff[i + 2] / 0.5, 0.0, 1.0)
		_ring(Vector2(ff[i], ff[i + 1]), Rules.DRAGON_FIRE_RADIUS * 0.55, Rules.DRAGON_FIRE_RADIUS * 0.5, col, 0.08)


## The cloud it is about to puff, ringed.
func _draw_puff(s: Array, act: int) -> void:
	var k := int(s[27])
	var sea := hazard as CloudSea
	if act != DragonBoss.Act.PUFF_WINDUP or k <= 0 or sea == null:
		return
	_ring(sea.cloud_center(k), sea.cloud_radius(k), 0.2 + 0.1 * sin(_time * 10.0), PUFF_COL, 0.08)


## The Streak's mark: a crimson ring closing in round the fighter she
## marked, with four ticks, while she locks on and between her passes.
func _draw_lock(mark: int, act: int, act_time: float, act_len: float) -> void:
	if mark < 0 or not fighters_at.has(mark):
		return
	var at := fighters_at[mark] as Vector3
	var c := Vector2(at.x, at.z)
	var k := clampf(act_time / maxf(act_len, 0.01), 0.0, 1.0) if act == DragonBoss.Act.DASH_LOCK else 1.0
	var r := lerpf(2.6, 1.1, k)
	var col := DASH_COL
	col.a = 0.55 + 0.35 * absf(sin(_time * 12.0))
	_ring(c, r, 0.09, col, 0.12, 32)
	for j in 4:
		var d := Vector2.from_angle(_time * 2.0 + TAU * j / 4.0)
		_strip(c + d * (r + 0.1), c + d * (r + 0.6), 0.07, col, 0.12)


## The Cloud waves: each a line of dragon_cloud_wave.glb segments (2 m, front
## -Z) along its arc front, only over the main floor where it strikes, spaced
## at most WAVE_SEG_STEP so their ends overlap, with a dark shadow band on the
## floor ahead and a churned wake behind. Born small, each segment swells to
## full over WAVE_GROW s, unfurling along the front from her tail's side of the
## sweep (WAVE_UNFURL); rolling, it bobs, rocks and curls its crest, throwing
## foam off the top. Without the .glb, a low wall in the ground ImmediateMesh.
func _draw_waves(wf: PackedFloat32Array, delta: float) -> void:
	if _wave_scene == null and ResourceLoader.exists(WAVE_GLB):
		_wave_scene = load(WAVE_GLB) as PackedScene
	var used := 0
	_wave_front = -1.0
	# Where her tail tip finished the sweep: the wave starts from that side.
	var tip := _gust[2] + _gust[3] if _gust.size() == 5 else INF
	for i in range(0, wf.size() - 5, 6):
		var r := wf[i + 4]
		if r < Rules.DRAGON_WAVE_START:
			continue
		var age := (r - Rules.DRAGON_WAVE_START) / Rules.DRAGON_WAVE_SPEED
		if _wave_front < 0.0 or r < _wave_front:
			_wave_front = r
		var c := Vector2(wf[i], wf[i + 1])
		var mid := Vector2(wf[i + 2], wf[i + 3]).angle()
		var span := 2.0 * Rules.DRAGON_WAVE_HALF_ARC
		var tip_a := tip if tip != INF else mid
		var n := maxi(2, ceili(span * r / WAVE_SEG_STEP))
		var h := 0.85 + 0.15 * sin(_time * 9.0 + float(i))
		_wave_wake(c, mid, r, smoothstep(0.0, WAVE_GROW + WAVE_UNFURL, age), float(i))
		for k in n:
			var a0 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * k / n
			var a1 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * (k + 1) / n
			var p0 := c + Vector2.from_angle(a0) * r
			var p1 := c + Vector2.from_angle(a1) * r
			if p0.length() > floor_radius + 0.3 or p1.length() > floor_radius + 0.3:
				continue
			var am := (a0 + a1) * 0.5
			var g := clampf((age - absf(angle_difference(tip_a, am)) / span * WAVE_UNFURL) / WAVE_GROW, 0.0, 1.0)
			# its shadow band on the floor ahead, darkening as it swells
			_quad(p0, p1, c + Vector2.from_angle(a1) * (r + 0.7), c + Vector2.from_angle(a0) * (r + 0.7),
				Color(WAVE_FOOT, 0.12 + 0.23 * g), 0.04)
			if g <= 0.0:
				continue
			var pop := _back_out(g)
			var roll := float(k) * 0.9 + float(i) * 2.3
			var hk := h * lerpf(0.12, 1.0, pop) * (1.0 + 0.14 * sin(_time * 4.5 - float(k) * 0.8 + float(i)))
			if _wave_scene == null:
				_wave_wall(p0, p1, hk, k)
				continue
			if used >= _waves.size():
				var seg := _wave_scene.instantiate() as Node3D
				seg.top_level = true
				add_child(seg)
				_waves.append(seg)
				var crest := seg.find_child("wave_crest", true, false) as Node3D
				_wave_crests.append(crest)
				_crest_at.append(crest.transform if crest != null else Transform3D.IDENTITY)
			var w := _waves[used]
			used += 1
			w.visible = true
			var out := Vector2.from_angle(am)
			var at := c + out * r
			var wide := maxf(1.0, (p1 - p0).length() * 1.25 / WAVE_SEG) * lerpf(0.4, 1.0, pop)
			var out3 := Vector3(out.x, 0, out.y)
			# Rolling: a bob and a rock forward and back, each segment a beat off its neighbour.
			var bob := 0.12 * sin(_time * 5.2 + roll) * pop
			var rock := 0.16 * sin(_time * 6.4 + roll * 1.3)
			w.global_position = Vector3(at.x, maxf(0.0, bob), at.y) - out3 * 0.15 * (1.0 - pop)
			w.global_basis = Basis.looking_at(out3, Vector3.UP) * Basis(Vector3.RIGHT, rock) * Basis.from_scale(
				Vector3(wide, hk, lerpf(0.55, 1.0, pop)))
			var crest := _wave_crests[used - 1]
			if crest != null:
				# The crest curls over and back, churning ahead of the body.
				var curl := sin(_time * 7.5 + roll)
				crest.transform = Transform3D(Basis(Vector3.RIGHT, -0.28 * curl), Vector3(0, 0.06 * curl, -0.14 * curl)) \
					* _crest_at[used - 1]
			# Foam thrown off the crest, left behind as it rolls on.
			if _puff_rng.randf() < delta * 2.2 * pop:
				var top := Vector3(at.x, 0.9 * hk, at.y) + out3 * 0.2
				var side := Vector3(-out.y, 0, out.x) * _puff_rng.randf_range(-0.8, 0.8)
				_spawn_puff(top + side, out3 * _puff_rng.randf_range(3.0, 6.0) + Vector3(0, _puff_rng.randf_range(1.0, 2.2), 0),
					_puff_rng.randf_range(0.28, 0.45), 0.5)
	for j in range(used, _waves.size()):
		_waves[j].visible = false


## A wave's churned wake on the floor: a band WAVE_WAKE m deep behind its
## front, fading from the front back, with broken foam lines drifting in it.
func _wave_wake(c: Vector2, mid: float, r: float, grow: float, seed_k: float) -> void:
	var r0 := maxf(Rules.DRAGON_WAVE_START * 0.6, r - WAVE_WAKE * lerpf(0.4, 1.0, grow))
	if r - r0 < 0.2:
		return
	var span := 2.0 * Rules.DRAGON_WAVE_HALF_ARC
	var n := maxi(4, ceili(span * r / 0.9))
	var front := Color(WAKE_COL, 0.32 * grow)
	var back := Color(WAKE_COL, 0.0)
	for k in n:
		var a0 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * k / n
		var a1 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * (k + 1) / n
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		if (c + d0 * r).length() > floor_radius + 0.3 or (c + d1 * r).length() > floor_radius + 0.3:
			continue
		var y := 0.045
		var vb0 := Vector3(c.x + d0.x * r0, y, c.y + d0.y * r0)
		var vb1 := Vector3(c.x + d1.x * r0, y, c.y + d1.y * r0)
		var vf0 := Vector3(c.x + d0.x * r, y, c.y + d0.y * r)
		var vf1 := Vector3(c.x + d1.x * r, y, c.y + d1.y * r)
		for v: Array in [[vb0, back], [vb1, back], [vf1, front], [vb0, back], [vf1, front], [vf0, front]]:
			_ground.surface_set_color(v[1])
			_ground.surface_add_vertex(v[0])
		# Broken foam lines, drifting along the front as they fall behind.
		for row in 2:
			var rr := r - (0.7 + 1.1 * float(row)) * lerpf(0.4, 1.0, grow)
			if rr <= r0:
				continue
			var gap := fmod(float(k) * 0.37 + _time * (0.6 + 0.3 * float(row)) + seed_k * 0.11, 1.0)
			if gap < 0.45:
				continue
			var fa := lerpf(a0, a1, 0.15)
			var fb := lerpf(a0, a1, 0.85)
			_streak(c, rr, fa, fb, 0.07 + 0.03 * float(row), Color(GUST_COL, (0.5 - 0.18 * float(row)) * grow), 0.05)


## 0 to 1 with a little overshoot: a swell that bulges past full and settles.
static func _back_out(x: float) -> float:
	var s := 1.6
	var u := x - 1.0
	return 1.0 + u * u * ((s + 1.0) * u + s)


## The Streak's speed blur: tapered crimson-white streaks along and behind
## her body, the length of her speed, and a soft wake down the lane.
func _draw_blur(head: Vector3) -> void:
	if _blur < 0.02 or _segs.is_empty():
		return
	var tail := _segs[-1].global_position
	var along := Vector2(head.x - tail.x, head.z - tail.z)
	if along.length() < 0.5:
		return
	var dir := along.normalized()
	var side := Vector2(-dir.y, dir.x)
	var h := maxf(0.12, head.y * 0.5)
	var t2 := Vector2(tail.x, tail.z)
	# The wake: a soft jade afterimage of her body trailing her tail down the lane.
	var wake_len := 8.0 * _blur
	for j in 6:
		var u0 := float(j) / 6.0
		var u1 := float(j + 1) / 6.0
		_strip(t2 - dir * wake_len * u0, t2 - dir * wake_len * u1, 0.75 * (1.0 - 0.6 * u0),
			Color(JADE, 0.4 * _blur * (1.0 - u0)), 0.08)
	# Speed lines: from beside her along her length to well past her tail.
	for m in 8:
		var o := (float(m) - 3.5) / 3.5
		var start := Vector2(head.x, head.z) - dir * (1.5 + 2.5 * absf(o) + 1.2 * float(m % 3)) + side * o * 1.9
		var length := (along.length() + 6.0 - 3.0 * absf(o)) * _blur
		var col := Color(1.0, 0.97, 0.9) if m % 2 == 0 else DASH_COL
		for j in 6:
			var u0 := float(j) / 6.0
			var u1 := float(j + 1) / 6.0
			_strip(start - dir * length * u0, start - dir * length * u1, 0.13 * (1.0 - 0.75 * u0),
				Color(col, 0.85 * _blur * (1.0 - u0 * u0)), h + 0.05 * float(m % 2))


## The Cloud wave's release: a gust of spray where it is born, and a stream
## of it flung from her tail tip into the new front.
func _wave_spray(c: Vector2, dir: Vector2) -> void:
	var start := c + dir.normalized() * Rules.DRAGON_WAVE_START
	for _j in 12:
		var a := dir.angle() + _puff_rng.randf_range(-Rules.DRAGON_WAVE_HALF_ARC, Rules.DRAGON_WAVE_HALF_ARC)
		var p := c + Vector2.from_angle(a) * Rules.DRAGON_WAVE_START * _puff_rng.randf_range(0.8, 1.3)
		var v := Vector2.from_angle(a) * _puff_rng.randf_range(4.0, 8.0)
		_spawn_puff(Vector3(p.x, 0.4, p.y), Vector3(v.x, _puff_rng.randf_range(1.5, 3.0), v.y), _puff_rng.randf_range(0.6, 1.0), 0.7)
	if _segs.is_empty():
		return
	var tip := _segs[-1].global_position
	var to := Vector3(start.x, 0.5, start.y)
	for j in 8:
		var v := (to - tip).normalized() * _puff_rng.randf_range(3.0, 6.0) + Vector3(0, 1.0, 0)
		_spawn_puff(tip.lerp(to, float(j) / 7.0), v, _puff_rng.randf_range(0.45, 0.75), 0.55)


## The fallback wave: one wall quad, dark foot to a violet crest.
func _wave_wall(p0: Vector2, p1: Vector2, hs: float, k: int) -> void:
	var h := WAVE_HEIGHT * hs
	var lip := 0.18 * sin(_time * 14.0 + float(k) * 0.9)
	var q0 := Vector3(p0.x, 0.05, p0.y)
	var q1 := Vector3(p1.x, 0.05, p1.y)
	var t0 := q0 + Vector3(0, h + lip, 0)
	var t1 := q1 + Vector3(0, h - lip, 0)
	for v in [[q0, WAVE_FOOT], [q1, WAVE_FOOT], [t1, WAVE_CREST], [q0, WAVE_FOOT], [t1, WAVE_CREST], [t0, WAVE_CREST]]:
		_ground.surface_set_color(v[1])
		_ground.surface_add_vertex(v[0])


func set_fighters(at: Dictionary) -> void:
	fighters_at = at


# --- Events ------------------------------------------------------------------------

## Its own sound if made yet, else an older one.
func _cue(sound: String, fallback: String, volume_db := 0.0, pitch := 1.0, from := 0.0) -> void:
	if sfx != null and sfx.has(sound):
		sfx.play(sound, 0.0, pitch, from)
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
				_play("brace", -6.0, 1.1)
		"dragon_pearl_hit":
			# One file, a little random pitch so a rally never sounds the same.
			_cue("dragon_pearl_hit", "pingpong_pok", -2.0, _rng.randf_range(0.96, 1.04))
		"dragon_dive_windup":
			# Its bloom lands as the dive starts: a shorter Telegraph starts it part-way in.
			var w := float(ev.get("w", Rules.DRAGON_DIVE_WARN))
			_cue("dragon_dive_windup", "swing_charge", -6.0, 0.5, maxf(0.0, 1.5 - w))
		"dragon_dive":
			_cue("dragon_dive", "intro_rush_short", -3.0, 1.0)
			_shake = maxf(_shake, 0.1)
		"dragon_pearl_sunk":
			_cue("dragon_pearl_sunk", "pingpong_pok", -1.0, 0.55)
			_puff(at, 6, 1.5)
		"dragon_crash":
			_cue("dragon_crash", "impact_thud", 2.0, 0.6)
			_shake = maxf(_shake, 0.45)
			_puff(at, 22, 4.5)
		"dragon_liftoff":
			_cue("dragon_liftoff", "twist_gong", -6.0, 1.4)
		"dragon_rise":
			_puff(at, 12, 3.0)
			# She shakes the cloud off her whole length as she launches.
			for seg in _segs:
				for _q in 2:
					var v := Vector3(_puff_rng.randf_range(-3.0, 3.0), _puff_rng.randf_range(2.0, 4.0), _puff_rng.randf_range(-3.0, 3.0))
					_spawn_puff(seg.global_position + Vector3(0, 0.3, 0), v, _puff_rng.randf_range(0.5, 0.85), 0.75)
		"dragon_whisker_break":
			_cue("dragon_whisker_break", "smash_whistle", -2.0, 1.4)
			_shake = maxf(_shake, 0.25)
			_splinters(at + Vector3(0, 0.6, 0), 5)
		"dragon_bolt":
			_cue("dragon_bolt", "pingpong_pok", -4.0, _rng.randf_range(0.97, 1.03))
		"dragon_bolt_back":
			_play("parry", -2.0, 1.2)
		"dragon_tail_sweep":
			_cue("dragon_tail_sweep", "intro_rush_short", -3.0, 0.7)
		"dragon_tail_windup":
			_play("swing_charge", -10.0, 0.6)
		"dragon_wave":
			_cue("dragon_wave", "intro_rush_short", -4.0, 0.55)
			_shake = maxf(_shake, 0.15)
			_wave_spray(Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0))),
				Vector2(float(ev.get("dx", 0.0)), float(ev.get("dz", 1.0))))
		"dragon_lock":
			_cue("dragon_lock", "swing_charge", -6.0, 1.6)
		"dragon_dash_windup":
			_cue("dragon_dash_windup", "swing_charge", -8.0, 1.1)
		"dragon_dash":
			_cue("dragon_dash", "intro_rush_short", -2.0, 1.25)
			_shake = maxf(_shake, 0.12)
		"dragon_hit":
			if String(ev.get("w", "")) == "imp_orb":
				_play("hit_full", -5.0, 1.3)
				_shake = maxf(_shake, 0.12)
			else:
				_play("hit_full", 0.0, 0.8)
				_shake = maxf(_shake, 0.25)
		"dragon_imp_windup":
			_cue("dragon_imp_windup", "swing_charge", -12.0, 1.8)
		"dragon_imp_orb":
			_cue("dragon_imp_orb", "pingpong_pok", -6.0, _rng.randf_range(1.35, 1.5))
		"dragon_imp_orb_back":
			_play("parry", -4.0, 1.4)
		"dragon_imp_knocked":
			_cue("dragon_imp_knocked", "smash_twinkle", -4.0, 1.6)
			_puff(at + Vector3(0, 0.5, 0), 8, 2.5)
		"dragon_imp_return":
			_cue("dragon_imp_return", "smash_twinkle", -10.0, 2.0)
			_puff(at + Vector3(0, 0.5, 0), 6, 1.5)
		"dragon_laugh":
			_laughing = 1.0
			_cue("dragon_laugh", "smash_twinkle", -6.0, 1.3)
		"dragon_pearl_glitch":
			_cue("dragon_pearl_glitch", "", 0.0, 1.0)
		"dragon_grab":
			_cue("dragon_pearl_hit", "pingpong_pok", -4.0, 0.8)
		"dragon_puff_windup":
			_play("swing_charge", -8.0, 1.3)
		"dragon_puff":
			_play("intro_rush_short", -4.0, 1.4)
			_puff(at, 16, 5.0)
		"dragon_rage":
			_play("twist_gong", 0.0, 0.8)
			_shake = maxf(_shake, 0.5)
		"dragon_defeated":
			_cue("dragon_defeated", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.4)
			_puff(at, 30, 3.5)


# --- Thunder imps -------------------------------------------------------------------

const IMP_CLOUD := Color(0.97, 0.98, 1.0)
const IMP_EYE := Color(1.0, 0.86, 0.35)
const IMP_SPARK := Color(1.0, 0.9, 0.45)
const IMP_WARN_COL := Color(1.0, 0.85, 0.3, 0.55)
const ORB_COL := Color(0.32, 0.12, 0.85)
const ORB_BACK_COL := Color(0.0, 0.55, 0.4)
const IMP_SCALE := 1.6  ## the code imp's size (its parts are laid out at 1)


## A Thunder imp from primitives: a puffy white cloud body with a jade tuft,
## two glowing gold eyes and a gold spark above. Its children: 0 the body, 1
## the spark.
func _make_imp() -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	root.scale = Vector3.ONE * IMP_SCALE
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var cloud := ModelKit.mat(IMP_CLOUD)
	cloud.emission_enabled = true
	cloud.emission = Color(0.55, 0.6, 0.7)
	var jade := ModelKit.mat(JADE)
	ModelKit.part(body, ModelKit.sphere(0.42), cloud, Vector3(0, 0.55, 0))
	ModelKit.part(body, ModelKit.sphere(0.28), cloud, Vector3(0.34, 0.47, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.28), cloud, Vector3(-0.34, 0.47, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.3), cloud, Vector3(0, 0.6, -0.24))
	ModelKit.part(body, ModelKit.sphere(0.24), cloud, Vector3(0.12, 0.86, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.2), cloud, Vector3(-0.15, 0.82, -0.05))
	ModelKit.part(body, ModelKit.sphere(0.16), jade, Vector3(0, 0.45, -0.45))
	ModelKit.part(body, ModelKit.sphere(0.1), jade, Vector3(0, 0.38, -0.6))
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = IMP_EYE
	_imp_eyes.append(eye)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(body, ModelKit.sphere(0.09), eye, Vector3(0.15 * side, 0.62, 0.36), Vector3.ZERO,
			Vector3(1.0, 1.5, 0.6))
	var spark := Node3D.new()
	spark.position = Vector3(0, 1.3, 0)
	root.add_child(spark)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = IMP_SPARK
	ModelKit.part(spark, ModelKit.star_mesh(0.22, 0.08), gold, Vector3.ZERO)
	ModelKit.part(spark, ModelKit.box(Vector3(0.05, 0.3, 0.05)), gold, Vector3(0.04, -0.2, 0), Vector3(0, 0, 0.5))
	return root


## Each imp on its cloud: bobbing when perched, trembling and lit up with its
## spark swelling in its Telegraph, tumbling off when knocked, popping back.
func _place_imps(a: Array, b: Array, t: float, s: Array, delta: float) -> void:
	var pb: PackedFloat32Array = b[30]
	var pa: PackedFloat32Array = a[30] if a.size() >= 32 and (a[30] as PackedFloat32Array).size() == pb.size() else pb
	var n := pb.size() / 4
	var cur: PackedFloat32Array = s[30]
	while _imps.size() < n:
		_imps.append(_make_imp())
		_imp_seen.append(DragonBoss.Imp.PERCHED)
		_imp_fall.append(1.0)
	for k in n:
		var st := int(cur[k * 4]) if cur.size() == pb.size() else int(pb[k * 4])
		var at := Vector3(lerpf(pa[k * 4 + 1], pb[k * 4 + 1], t), 0.0, lerpf(pa[k * 4 + 2], pb[k * 4 + 2], t))
		if st != _imp_seen[k]:
			if st == DragonBoss.Imp.OFF or _imp_seen[k] == DragonBoss.Imp.OFF:
				_imp_fall[k] = 0.0
			_imp_seen[k] = st
		_imp_fall[k] += delta
		var imp := _imps[k]
		var body := imp.get_child(0) as Node3D
		var spark := imp.get_child(1) as Node3D
		var out := Vector2(at.x, at.z)
		# Mostly toward the camera (+z), so its eyes read, turned a little inward.
		var face := (Vector2(0, 1) - out.normalized() * 0.5).normalized() if out.length() > 0.5 else Vector2(0, 1)
		imp.rotation = Vector3(0, atan2(face.x, face.y), 0)
		var f := _imp_fall[k]
		if st == DragonBoss.Imp.OFF:
			# Knocked off: tumbles out and down past the cloud.
			imp.visible = f < 1.4
			var away := Vector3(out.normalized().x, 0, out.normalized().y) if out.length() > 0.5 else Vector3.RIGHT
			imp.position = at + away * f * 2.5 + Vector3(0, 1.2 * f - 5.0 * f * f, 0)
			body.rotation = Vector3(f * 9.0, 0, f * 5.0)
			spark.visible = false
			continue
		imp.visible = true
		var pop := clampf(f / 0.35, 0.0, 1.0)
		var bob := 0.12 * sin(_time * 2.6 + float(k) * 1.9)
		var warn := st == DragonBoss.Imp.WINDUP
		var shake := Vector3(sin(_time * 53.0 + k) * 0.05, 0, cos(_time * 47.0 + k) * 0.05) if warn else Vector3.ZERO
		imp.position = at + Vector3(0, bob + (0.25 if warn else 0.0), 0) + shake
		var squash := 1.0 + 0.06 * sin(_time * 5.2 + float(k))
		body.rotation = Vector3.ZERO
		body.scale = Vector3(squash, 2.0 - squash, squash) * (0.2 + 0.8 * pop)
		spark.visible = true
		var swell := 1.0
		if warn:
			var left := cur[k * 4 + 3] if cur.size() == pb.size() else pb[k * 4 + 3]
			swell = 1.0 + 1.6 * clampf(1.0 - left / Rules.DRAGON_IMP_WARN, 0.0, 1.0)
		spark.scale = Vector3.ONE * swell * (0.85 + 0.15 * sin(_time * 21.0 + k)) * pop
		spark.rotation = Vector3(0, _time * 4.0, 0)
		_imp_eyes[k].albedo_color = IMP_EYE.lerp(Color.WHITE, 0.7) if warn and fmod(_time * 10.0, 1.0) < 0.5 else IMP_EYE


## A Thunder imp's Telegraph on its cloud: a pulsing gold ring under it.
func _draw_imp_warn(imf: PackedFloat32Array) -> void:
	for k in imf.size() / 4:
		if int(imf[k * 4]) != DragonBoss.Imp.WINDUP:
			continue
		var c := Vector2(imf[k * 4 + 1], imf[k * 4 + 2])
		var col := IMP_WARN_COL
		col.a *= 0.6 + 0.4 * sin(_time * 18.0)
		_ring(c, 1.3, 0.16, col, 0.22, 20)


## Its orbs: dragon_imp_orb.glb's violet balls of lightning, trail behind and
## spinning a little about their flight (jade-tinted when sent back).
func _place_orbs(of: PackedFloat32Array) -> void:
	var n := of.size() / 6
	while _orbs.size() < n:
		var m := _shot_model(ORB_GLB)
		if m == null:
			var mi := MeshInstance3D.new()
			mi.mesh = ModelKit.sphere(Rules.DRAGON_IMP_ORB_RADIUS)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = ORB_COL
			mi.material_override = mat
			m = mi
		m.top_level = true
		add_child(m)
		_orbs.append(m)
	for i in _orbs.size():
		_orbs[i].visible = i < n
		if i < n:
			var back := int(of[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			var at := Vector3(of[i * 6 + 2], 0.65 + 0.06 * sin(_time * 30.0 + i), of[i * 6 + 3])
			_face_along(_orbs[i], at, Vector2(of[i * 6 + 4], of[i * 6 + 5]), _time * 6.0 + float(i) * 1.3)
			_orbs[i].scale = Vector3.ONE * (0.9 + 0.15 * absf(sin(_time * 37.0 + float(i) * 2.1)))
			_tint_back(_orbs[i], back, ORB_BACK_COL, ORB_COL)
