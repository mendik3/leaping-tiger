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
const NIAN_TELL_COL := Color(1.0, 0.42, 0.2)
const NIAN_RING_COL := Color(0.95, 0.85, 0.65, 0.85)
const LASH_COL := Color(0.24, 1.0, 0.55)
const SHADOW_COL := Color(0.08, 0.05, 0.04)
## Where it puts its own paper screen if the arena has none.
const OWN_SCREEN_SIZE := Vector2(Rules.PUPPET_SCREEN_WIDTH, Rules.PUPPET_SCREEN_HEIGHT)
## Its shadow figure's unit (about a metre of the puppet) as a share of the
## paper's height: the figure stands about 0.6 of it tall, below the HUD's Boss bar.
const SHADOW_UNIT := 0.12
## A cable: solid green at the limb, fading out as it climbs into the sky.
const CABLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(0.24, 1.0, 0.55, 1.0);
void fragment() {
	ALBEDO = col.rgb;
	ALPHA = col.a * smoothstep(0.0, 0.75, UV.y);
}
"""
## The green eye: where it opens (above the paper screen) and its size.
const EYE_AT := Vector3(0.0, 9.0, -5.0)
const EYE_SIZE := 4.0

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
	gm.material_override = _vertex_mat()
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
		c.material_override = _cable_mat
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
	for clip: String in NIAN_LOOPS:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_model = inst
	_body.add_child(inst)
	_limbs = limbs
	for n: Node3D in _limbs:
		_limb_rest.append(n.basis if n != null else Basis())
	_attach = attach
	_glb = true
	return true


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
	var act := int(s[5])
	var act_time := float(s[6])
	var at := Vector2(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[2]), float(b[2]), t))
	var facing := Vector2(float(a[3]), float(a[4])).slerp(Vector2(float(b[3]), float(b[4])), t)
	var want := atan2(-facing.x, -facing.y)
	if not _placed:
		_yaw = want
		_placed = true
	# A puppet snaps round: no easing but the shortest of blends.
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-30.0 * delta))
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
		elif not gone and _cut[k] == 1 and act != NianBoss.Act.DEFEATED:
			_cut[k] = 0  # a predicted cut was rolled back: the cable is whole again
	if _glb:
		_play_glb(act, int(s[10]), int(s[11]), delta)
	else:
		_pose_nian(act, act_time, int(s[10]), int(s[11]), float(s[9]))
	_apply_limp()
	_update_cables(s, act)
	_update_falling(delta)
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], Color(0, 0, 0, 0))  # never an empty surface
	_draw_tells(a, b, t, s, act, act_time)
	_ground.surface_end()
	_update_shadow(s, act, act_time, at, facing, delta)
	_update_eye(s, delta)
	_update_dust(delta)


# --- Its body ---------------------------------------------------------------------

func _play_glb(act: int, mv: int, k: int, delta: float) -> void:
	var clip: String = NIAN_CLIPS[clampi(act, 0, NIAN_CLIPS.size() - 1)]
	if clip == "":
		clip = _move_clip(mv, k)
	if act == NianBoss.Act.CHARGE and _anim.has_animation(RUN_CLIP):
		clip = RUN_CLIP
	if act == NianBoss.Act.FLINCH:
		_flinch_age += delta
		if _anim.has_animation(COWER_CLIP) and _anim.has_animation("Flinch") \
				and _flinch_age >= _anim.get_animation("Flinch").length:
			clip = COWER_CLIP
	else:
		_flinch_age = 0.0
	if not _anim.has_animation(clip):
		clip = "Idle"
	if clip != _clip:
		_anim.play(clip, BLEND)
		_clip = clip
	_anim.advance(delta)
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


# --- Cables ---------------------------------------------------------------------------

## Each string on runs from its limb up into the sky, taut and pale for the
## limb about to strike.
func _update_cables(s: Array, act: int) -> void:
	var yanked := int(s[11]) if act == NianBoss.Act.TELL or act == NianBoss.Act.POSE else -1
	for k in NianBoss.STRINGS:
		var c := _cables[k]
		c.visible = _cut[k] == 0 and act != NianBoss.Act.DEFEATED and _attach[k] != null and _attach[k].is_inside_tree()
		if not c.visible:
			continue
		var from := _attach[k].global_position
		var sway := Vector3(0.6 * sin(_time * 0.7 + float(k)), 0.0, 0.4 * cos(_time * 0.5 + float(k)))
		if k == yanked or (act == NianBoss.Act.DANCE and k < 4):
			sway = Vector3(0.15 * sin(_time * 40.0), 0.0, 0.0)  # yanked taut, thrumming
		_place_cable(c, from, from + Vector3(0.0, SKY_Y, 0.0) + sway * 4.0)
		c.material_override = _taut_mat if k == yanked else _cable_mat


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
	for piece in 2:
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


## A band from radius r0 to r1 round c (a ring, or a disc with r0 = 0).
func _band(c: Vector2, r0: float, r1: float, col: Color, y := 0.06, steps := 40) -> void:
	for i in steps:
		var a0 := TAU * float(i) / steps
		var a1 := TAU * float(i + 1) / steps
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		_quad(c + d0 * r0, c + d1 * r0, c + d1 * r1, c + d0 * r1, col, y)


## What is coming, on the floor (the shadow says it first): a swipe's arc, a
## stomp's reach, the horn charge's lane, the dance's circle; the Quake rings
## rolling, and a Cable lash's lane, marked green, then lit as it lands.
func _draw_tells(a: Array, b: Array, t: float, s: Array, act: int, act_time: float) -> void:
	var mv := int(s[10])
	var k := int(s[11])
	var telling := act == NianBoss.Act.TELL or act == NianBoss.Act.POSE
	var ticks := float(s[15])
	var total := maxf(ticks * Rules.DT + act_time, 0.05) if telling else 1.0
	var near := clampf(1.0 - ticks * Rules.DT / total, 0.0, 1.0) if telling else 1.0
	var limbs: PackedFloat32Array = s[24]
	var centre := Vector2(float(s[1]), float(s[2]))
	var col := NIAN_TELL_COL
	col.a = 0.16 + 0.32 * near if telling else 0.5
	if mv == NianBoss.Move.SWIPE and k >= 0 and (telling or act == NianBoss.Act.SWIPE):
		var base := Vector2(limbs[k * 2], limbs[k * 2 + 1])
		var aim := Vector2(float(s[16]), float(s[17]))
		var half := deg_to_rad(Rules.NIAN_SWIPE_HALF_ARC_DEG)
		var reach := Rules.NIAN_SWIPE_REACH
		var steps := 16
		for n in steps:
			var d0 := aim.rotated(-half + 2.0 * half * float(n) / steps)
			var d1 := aim.rotated(-half + 2.0 * half * float(n + 1) / steps)
			var r := reach * (0.35 + 0.65 * near)
			_tri([Vector3(base.x, 0.05, base.y), Vector3(base.x + d0.x * r, 0.05, base.y + d0.y * r),
				Vector3(base.x + d1.x * r, 0.05, base.y + d1.y * r)], col)
			var edge := Color(col, 0.85)
			_quad(base + d0 * (reach - 0.2), base + d1 * (reach - 0.2), base + d1 * reach, base + d0 * reach, edge, 0.07)
	if mv == NianBoss.Move.STOMP and k >= 0 and telling:
		var foot := Vector2(limbs[k * 2], limbs[k * 2 + 1])
		_band(foot, Rules.NIAN_RING_REACH - 0.25, Rules.NIAN_RING_REACH, Color(col, 0.4 + 0.5 * near), 0.07)
		_band(foot, 0.0, Rules.NIAN_LIMB_RADIUS + near * 1.2, Color(col, 0.6), 0.075, 20)
	if mv == NianBoss.Move.HORN and (telling or act == NianBoss.Act.CHARGE):
		var from := Vector2(float(s[18]), float(s[19]))
		var end := Vector2(float(s[20]), float(s[21]))
		var dir := (end - from).normalized() if end.distance_to(from) > 0.05 else Vector2(float(s[3]), float(s[4]))
		var p0 := (centre if act == NianBoss.Act.CHARGE else from) - dir * Rules.NIAN_HALF_LENGTH
		var p1 := end + dir * (Rules.NIAN_HEAD_FORWARD + Rules.NIAN_HEAD_RADIUS)
		_strip(p0, p1, Rules.NIAN_HALF_WIDTH + 0.15, col, 0.05)
		var fill := p0.lerp(p1, near)
		_strip(p0, fill, Rules.NIAN_HALF_WIDTH * 0.5, Color(1.0, 0.8, 0.45, col.a), 0.06)
	if mv == NianBoss.Move.DANCE and (telling or act == NianBoss.Act.DANCE):
		var r := Rules.NIAN_DANCE_REACH
		if telling:
			_band(centre, r - 0.3, r, Color(col, 0.45 + 0.45 * near), 0.07)
			_band(centre, 0.0, r * near, Color(col, 0.12), 0.05)
		else:
			_band(centre, r - 0.5, r, Color(1.0, 0.6, 0.3, 0.55 + 0.2 * sin(_time * 25.0)), 0.07)
	var rings: PackedFloat32Array = s[22]
	var ra: PackedFloat32Array = a[22]
	var rb: PackedFloat32Array = b[22]
	for i in range(0, rings.size() - 2, 3):
		var r := rings[i + 2]
		if ra.size() == rb.size() and ra.size() > i + 2:
			r = lerpf(ra[i + 2], rb[i + 2], t)
		_band(Vector2(rings[i], rings[i + 1]), maxf(0.0, r - Rules.NIAN_RING_HALF), r + Rules.NIAN_RING_HALF, NIAN_RING_COL, 0.08)
	var lash: PackedFloat32Array = s[23]
	if lash.size() >= 6 and (lash[4] > 0.0 or lash[5] > 0.0):
		var p0 := Vector2(lash[0], lash[1])
		var p1 := Vector2(lash[2], lash[3])
		if lash[4] > 0.0:
			var k2 := clampf(1.0 - lash[4] / Rules.NIAN_LASH_WARN, 0.0, 1.0)
			var length := p0.distance_to(p1)
			var d := (p1 - p0) / maxf(length, 0.01)
			var at := fmod(_time * 6.0, 1.4)
			while at < length:
				_strip(p0 + d * at, p0 + d * minf(at + 0.8, length), Rules.NIAN_LASH_HALF_WIDTH * (0.4 + 0.6 * k2),
					Color(LASH_COL, 0.25 + 0.45 * k2), 0.065)
				at += 1.4
		else:
			_strip(p0, p1, Rules.NIAN_LASH_HALF_WIDTH, Color(LASH_COL, 0.85), 0.07)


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
		_shadow_node.material_override = _vertex_mat()
		_shadow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow_node.position = Vector3(0, 0, 0.04)
		_screen.add_child(_shadow_node)
	return _screen


## Its shadow strikes the coming pose on the paper (shadow_pose) as soon as
## the move is picked, darkening as the strike nears and flushing red in the
## last beat; otherwise it mirrors the puppet. Profile figures, as shadow
## puppets are, facing the way it faces across the arena.
func _update_shadow(s: Array, act: int, act_time: float, at: Vector2, facing: Vector2, _delta: float) -> void:
	var screen := _find_screen()
	if screen == null or _shadow_im == null:
		return
	var size: Vector2 = screen.get_meta("size", OWN_SCREEN_SIZE)
	if absf(facing.x) > 0.3:
		_shadow_dir = signf(facing.x)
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
	_shadow_im.clear_surfaces()
	_shadow_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_draw_figure(pose, Vector2(ox, 0.1 * u), u, _shadow_dir, dark, s[13] as PackedFloat32Array, size)
	_shadow_im.surface_end()
	_shadow_seen = true


func _stri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	for v: Vector2 in [a, b, c]:
		_shadow_im.surface_set_color(col)
		_shadow_im.surface_add_vertex(Vector3(v.x, v.y, 0.0))


## A rotated rectangle: centre c, half size h, turned by ang.
func _srect(c: Vector2, h: Vector2, ang: float, col: Color) -> void:
	var x := Vector2.from_angle(ang) * h.x
	var y := Vector2.from_angle(ang + PI * 0.5) * h.y
	_stri(c - x - y, c + x - y, c + x + y, col)
	_stri(c - x - y, c + x + y, c - x + y, col)


func _sline(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var d := (b - a)
	_srect((a + b) * 0.5, Vector2(d.length() * 0.5 + w * 0.5, w * 0.5), d.angle(), col)


func _sdisc(c: Vector2, r: float, col: Color) -> void:
	for i in 14:
		_stri(c, c + Vector2.from_angle(TAU * i / 14.0) * r, c + Vector2.from_angle(TAU * (i + 1) / 14.0) * r, col)


## The Nian's profile in `pose`, standing at `base` (screen units), u metres
## to its unit, facing +x if dir > 0. Its strings run up to the top of the
## screen from the limbs whose strings are on.
func _draw_figure(pose: String, base: Vector2, u: float, dir: float, col: Color, hp: PackedFloat32Array, size: Vector2) -> void:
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
	var f := func(p: Vector2) -> Vector2:
		return base + Vector2(p.x * dir, p.y) * u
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
			_shake = maxf(_shake, 0.22)
		"nian_string_hit":
			_play("hit_2", -6.0, 1.5)
		"nian_string_cut":
			var k := int(ev.get("k", -1))
			if k >= 0 and k < _cut.size() and _cut[k] == 0:
				_drop_cable(k)
			_cue("nian_string_cut", "smash_whistle", -2.0, 1.4)
			_shake = maxf(_shake, 0.3)
			_flash = 1.0
		"nian_flinch":
			_rattle = 0.6
			_cue("nian_flinch", "tile_smash", -2.0, 1.3)
			_shake = maxf(_shake, 0.25)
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
		"nian_eye":
			if not _eye_on:
				_open_eye()
			_cue("nian_eye", "ai_reboot", -2.0, 0.8)
