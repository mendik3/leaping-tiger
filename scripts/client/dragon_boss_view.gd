extends BossView
## Lady Lung, the Pearl Dragon (client only, look only; ADR 0014). Draws the
## snapshot's "boss" array (DragonBoss.to_snapshot): its long body laid along
## the sim's path (flying, or lying across the void as a bridge with a flat,
## lit back that reads as walkable), its head with whiskers and mane, the
## Pearl (with LAO-9000's green glitch now and then), its Pearl bolts, and on
## the floor its Telegraphs: the dive's glowing landing lane, the tail's arc,
## the cloud it means to puff, the lift-off ripple running tail to head, and
## its Rage's fire clouds.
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
## The clip for each DragonBoss.Act, and the ones that loop.
const DRAGON_CLIPS := ["Idle", "DiveWindup", "Dive", "Idle", "Idle", "Bolt", "Idle", "Idle", "Laugh", "Crash",
	"Stunned", "Liftoff", "Sulk", "Laugh", "Rage", "Defeated"]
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
const ZONE_COL := Color(1.0, 0.55, 0.15, 0.34)
const ZONE_LINE := Color(1.0, 0.42, 0.1, 0.9)
const ZONE_HOT := Color(1.0, 0.25, 0.15, 0.85)
const PUFF_COL := Color(0.75, 0.9, 1.0, 0.8)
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
var _bolts: Array[MeshInstance3D] = []
var _glb := false
var _glb_root: Node3D = null
var _laughing := 0.0
var _seen_act := -1
var _whip_out := 0.0                ## s left of the tail sweep's ease back to flight
var _whip_last := PackedFloat32Array()  ## the last sweep: pivot x, z, angle, reach, trail sign
var _back_mat: StandardMaterial3D   ## her back's soft glow while she lies as a bridge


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
	if _glb:
		_lay_glb(head, face, pts, act, act_time, fade)
	else:
		_place_body(head, face, pts, act, act_time, fade)
	_place_pearl(a, b, t, s)
	_place_bolts(s[23] as PackedFloat32Array)
	_play_dragon(act)
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], Color(0, 0, 0, 0))  # never an empty surface
	_draw_crash_zone(s)
	_draw_bridge(s, pts, head, act, act_time)
	_glow_back(s, act, act_time)
	_draw_lane(s, act, act_time)
	_draw_tail(s, act, act_time)
	_draw_fire(s[22] as PackedFloat32Array)
	_draw_puff(s, act)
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
## y = 0 when it lies as a bridge. The lift-off ripple, the Defeated fade and
## a gentle flying sway are the client's.
func _lay_glb(head: Vector3, face: Vector2, pts: Array[Vector3], act: int, act_time: float, fade: float) -> void:
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	var path: Array[Vector3] = [head]
	path.append_array(pts)
	if lying:
		for i in path.size():
			path[i].y = 0.0
	var fwd := Vector3(face.x, 0.0, face.y)
	var n := _segs.size()
	var j := 0
	var walked := 0.0
	for i in n:
		var want := (float(i) + 0.5) * Rules.DRAGON_MODEL_SCALE
		while j < path.size() - 2 and walked + path[j].distance_to(path[j + 1]) < want:
			walked += path[j].distance_to(path[j + 1])
			j += 1
		var a := path[mini(j, path.size() - 1)]
		var b := path[mini(j + 1, path.size() - 1)]
		var seg_len := a.distance_to(b)
		var along := (b - a) / seg_len if seg_len > 0.001 else -fwd.normalized()
		var p := a + along * (want - walked)  # past the path's end it carries straight on
		if not lying and act != DragonBoss.Act.DEFEATED:
			p.y += 0.3 * sin(_time * 3.0 - float(i) * 0.6)
		elif act == DragonBoss.Act.LIFTOFF_WARN:
			var k := act_time / Rules.DRAGON_LIFTOFF_WARN
			p.y += 0.3 * exp(-pow((1.0 - float(i) / float(n)) - k, 2.0) * 60.0)
		var seg := _segs[i]
		seg.global_position = p
		var to_head := -along
		if to_head.length_squared() > 0.0001:
			seg.global_basis = Basis.looking_at(to_head, Vector3.UP).scaled(Vector3.ONE * Rules.DRAGON_MODEL_SCALE * maxf(0.02, fade))
	# The head last, in case the model hangs it on a segment.
	_head.global_position = path[0]
	if fwd.length_squared() > 0.001:
		_head.global_basis = Basis.looking_at(fwd, Vector3.UP).scaled(Vector3.ONE * Rules.DRAGON_MODEL_SCALE * maxf(0.02, fade))
	_glb_root.visible = fade > 0.02


func _place_pearl(a: Array, b: Array, t: float, s: Array) -> void:
	var at := Vector3(lerpf(float(a[13]), float(b[13]), t), lerpf(float(a[14]), float(b[14]), t), lerpf(float(a[15]), float(b[15]), t))
	_pearl.global_position = at + Vector3(0, Rules.GONG_BALL_RADIUS, 0)
	_pearl.visible = at.y > -6.0 and int(s[5]) != DragonBoss.Act.DEFEATED
	var glitch := float(s[25]) > 0.0 and fmod(_time * 23.0, 1.0) < 0.6
	_pearl_mat.albedo_color = GLITCH_COL if glitch else PEARL_COL
	_pearl_mat.emission = GLITCH_COL if glitch else Color(1.0, 0.85, 0.95)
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
		var m := MeshInstance3D.new()
		m.mesh = ModelKit.sphere(Rules.DRAGON_BOLT_RADIUS)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.8, 0.95)
		m.material_override = mat
		m.top_level = true
		add_child(m)
		_bolts.append(m)
	for i in _bolts.size():
		_bolts[i].visible = i < n
		if i < n:
			var back := int(bf[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			_bolts[i].global_position = Vector3(bf[i * 6 + 2], 0.7, bf[i * 6 + 3])
			(_bolts[i].material_override as StandardMaterial3D).albedo_color = Color(0.6, 1.0, 0.85) if back else Color(1.0, 0.8, 0.95)


func _play_dragon(act: int) -> void:
	if not _glb or _anim == null:
		return
	var clip := String(DRAGON_CLIPS[act]) if act < DRAGON_CLIPS.size() else "Idle"
	if _laughing > 0.0 and (act == DragonBoss.Act.CIRCLE or act == DragonBoss.Act.HOLD):
		clip = "Laugh"
	if clip == _clip or not _anim.has_animation(clip):
		return
	_clip = clip
	_anim.play(clip, BLEND)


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
		var ang := from + span * clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0)
		_whip_last = PackedFloat32Array([head.x, head.z, ang, tl[4], -sgn])
		_whip_out = WHIP_EASE
		return Vector4(head.x, head.z, ang, 1.0)
	if _whip_out <= 0.0 or _whip_last.size() < 5:
		return Vector4.ZERO
	_whip_out = maxf(0.0, _whip_out - delta)
	return Vector4(_whip_last[0], _whip_last[1], _whip_last[2], smoothstep(0.0, WHIP_EASE, _whip_out))


## Body points for the sweep: straight out along the arm, dropping from the
## head's height to near the floor at the arc's edge, then trailing round the
## edge behind the sweep. One point every DRAGON_SEG_LEN, like the sim's.
func _whip_pose(head: Vector3, whip: Vector4) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var pivot := Vector2(whip.x, whip.y)
	var reach := _whip_last[3] if _whip_last.size() >= 5 else Rules.DRAGON_TAIL_REACH
	var trail := _whip_last[4] if _whip_last.size() >= 5 else 1.0
	for i in Rules.DRAGON_SEGMENTS:
		var d := Rules.DRAGON_SEG_LEN * float(i + 1)
		if d <= reach:
			var q := pivot + Vector2.from_angle(whip.z) * d
			out.append(Vector3(q.x, lerpf(head.y, WHIP_LOW, d / reach), q.y))
		else:
			var q := pivot + Vector2.from_angle(whip.z + trail * (d - reach) / reach) * reach
			out.append(Vector3(q.x, WHIP_LOW, q.y))
	return out


## The crash zone: while the Pearl is loose, a glowing band DRAGON_EDGE_NEAR
## wide inside every edge (the main floor's Crumbling rim and each drifting
## cloud's). A Pearl at rest in it makes her overshoot and crash; once the
## Pearl is in it, a red ring round it says so. Drawn only, from the
## snapshot and the client's hazard.
func _draw_crash_zone(s: Array) -> void:
	var p := Vector2(float(s[13]), float(s[15]))
	if bool(s[12]) or bool(s[28]) or float(s[14]) < -0.5 or int(s[5]) == DragonBoss.Act.DEFEATED:
		return
	var sea := hazard as CloudSea
	var near := Rules.DRAGON_EDGE_NEAR
	var pulse := 0.75 + 0.25 * sin(_time * 4.0)
	var col := Color(ZONE_COL, ZONE_COL.a * pulse)
	_edge_band(Vector2.ZERO, floor_radius, near, col, 72)
	var gap := floor_radius - p.length()
	if sea != null:
		for i in range(1, CloudSea.drifting_cloud_count() + 1):
			_edge_band(sea.cloud_center(i), sea.cloud_radius(i), near, col, 32)
		if gap < 0.0:
			var under := sea.cloud_under(p)
			gap = sea.cloud_radius(under) - p.distance_to(sea.cloud_center(under)) if under >= 1 else INF
	if gap < near:
		_ring(p, 1.1, 0.18, Color(ZONE_HOT, ZONE_HOT.a * pulse), 0.07, 20)


func _edge_band(c: Vector2, r: float, width: float, col: Color, steps: int) -> void:
	var w := minf(width, r)
	_ring(c, r - w * 0.5, w * 0.5, col, 0.05, steps)
	if w < r:  # a crisp line where the zone starts
		_ring(c, r - w, 0.07, Color(ZONE_LINE, ZONE_LINE.a * col.a / ZONE_COL.a), 0.055, steps)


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
	if act != DragonBoss.Act.DIVE_WINDUP and act != DragonBoss.Act.DIVE:
		return
	var l: PackedFloat32Array = s[19]
	var from := Vector2(l[0], l[1])
	var to := Vector2(l[2], l[3])
	var crash := l[5] > 0.5
	var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0) if act == DragonBoss.Act.DIVE_WINDUP else 1.0
	var col := CRASH_COL if crash else LANE_COL
	col.a = 0.3 + 0.4 * near
	_strip(from, to, l[4], col, 0.05)
	var edge := col
	edge.a = 0.85
	var d := (to - from).normalized()
	var n := Vector2(-d.y, d.x) * l[4]
	_strip(from + n, to + n, 0.08, edge, 0.06)
	_strip(from - n, to - n, 0.08, edge, 0.06)
	_strip(from, from.lerp(to, near), 0.15, Color(1, 1, 1, 0.6), 0.07)


func _draw_tail(s: Array, act: int, act_time: float) -> void:
	if act != DragonBoss.Act.TAIL_WINDUP and act != DragonBoss.Act.TAIL:
		return
	var tl: PackedFloat32Array = s[21]
	var c := Vector2(tl[0], tl[1])
	var from := tl[2]
	var span := tl[3]
	var reach := tl[4]
	var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0) if act == DragonBoss.Act.TAIL_WINDUP else 1.0
	var done := clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0) if act == DragonBoss.Act.TAIL else 0.0
	var steps := 18
	for k in steps:
		var a0 := from + span * float(k) / steps
		var a1 := from + span * float(k + 1) / steps
		var col := TAIL_COL
		col.a = 0.25 + 0.35 * near if float(k + 1) / steps > done else 0.7
		_tri([Vector3(c.x, 0.05, c.y), Vector3(c.x + cos(a0) * reach, 0.05, c.y + sin(a0) * reach),
			Vector3(c.x + cos(a1) * reach, 0.05, c.y + sin(a1) * reach)], col)
		var edge := TAIL_COL
		edge.a = 0.9
		_quad(c + Vector2.from_angle(a0) * (reach - 0.25), c + Vector2.from_angle(a1) * (reach - 0.25),
			c + Vector2.from_angle(a1) * reach, c + Vector2.from_angle(a0) * reach, edge, 0.06)
	_strip(c, c + Vector2.from_angle(from) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)
	_strip(c, c + Vector2.from_angle(from + span) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)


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
		"dragon_crash":
			_cue("dragon_crash", "impact_thud", 2.0, 0.6)
			_shake = maxf(_shake, 0.45)
			_puff(at, 22, 4.5)
		"dragon_liftoff":
			_cue("dragon_liftoff", "twist_gong", -6.0, 1.4)
		"dragon_rise":
			_puff(at, 12, 3.0)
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
		"dragon_hit":
			_play("hit_full", 0.0, 0.8)
			_shake = maxf(_shake, 0.25)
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
