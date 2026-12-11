class_name OctopusBossView
extends BossView
## How Master Eight-Iron, the Giant Octopus looks (client only, look only;
## docs/boss-octopus.md). Draws the snapshot's "boss" array
## (OctopusBoss.to_snapshot) in world space: its head over the stern rail (or
## flopped onto the deck while Stunned), its four tentacles from their rail
## spots with a club in each armed one, and on the deck: each practice swing's
## arc (the Telegraph, filling as its club nears, its rim flashing white in
## the Club clash window), the rail it is about to heave, its Ink fairways,
## and the clubs knocked out of its tentacles.
##
## Its model, assets/bosses/octopus.glb (nodes tentacle_0..3, each with a
## `club` child; clips Idle, PracticeSwing, Swing, Clash, Heave, Ink, Regrip,
## Stunned, Rage, Defeated), is used when it loads; until then a code model
## stands in. Its sounds are "octopus_<what>" (skipped while missing, with an
## older sound in their place).

const GLB := "res://assets/bosses/octopus.glb"
## The clip for each OctopusBoss.Act.
const OCTO_CLIPS := ["Idle", "PracticeSwing", "Swing", "Heave", "Ink", "Ink", "Clash", "Stunned", "Idle", "Rage",
	"Defeated"]
const OCTO_LOOPS := ["Idle", "Stunned"]
const SKIN := Color("8a2a55")
const SKIN_DARK := Color("5a1838")
const SUCKER := Color("f2c9c9")
const ARC_COL := Color(1.0, 0.55, 0.2)
const CLASH_COL := Color(1.0, 1.0, 0.92)
const HEAVE_COL := Color(0.95, 0.25, 0.2)
const INK_COL := Color(0.06, 0.04, 0.12, 0.82)
const GLITCH_COL := Color("33ff88")
## How many capsules draw each tentacle of the code model.
const SEGMENTS := 6

var _ground: ImmediateMesh
var _head: Node3D            ## head, eyes, monocle and caddy bag
var _eye_l: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _tentacles: Array[Node3D] = []     ## the code model's, or the .glb's tentacle_k nodes
var _segments: Array = []              ## per tentacle: its capsules (code model)
var _clubs: Array[Node3D] = []         ## the club in each tentacle
var _loose: Array[Node3D] = []         ## knocked-away clubs on the deck
var _glb := false
var _glitch := 0.0                     ## seconds left of the green eye flicker
var _sink := 0.0                       ## how far it has slid back into the sea (Defeated)
var _rage_glow := 0.0
var _swing_seen := -1
var _club_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D


func _build() -> void:
	_rng.seed = 808
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.85, 0.92, 1.0, 0.55)  # sea spray
	_wood_mat = ModelKit.mat(Color("c9a46a"))
	_club_mat = ModelKit.metal(Color("d8d8e0"))
	_skin_mat = ModelKit.mat(SKIN)
	_ground = ImmediateMesh.new()
	var gm := MeshInstance3D.new()
	gm.mesh = _ground
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.vertex_color_use_as_albedo = true
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.no_depth_test = false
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
		_code_octopus()
	_set_overlay(_body)


## The .glb, with its tentacle nodes found; false if it is missing or wrong.
func _load_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var ps := load(GLB) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var found: Array[Node3D] = []
	for k in OctopusBoss.TENTACLES:
		var n := inst.find_child("tentacle_%d" % k, true, false) as Node3D
		if n == null:
			push_error("OctopusBossView: %s has no tentacle_%d; the code model stands in" % [GLB, k])
			inst.free()
			return false
		found.append(n)
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for clip: String in OCTO_LOOPS:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_head = Node3D.new()
	_body.add_child(_head)
	_head.add_child(inst)
	_model = inst
	for k in found.size():
		var n := found[k]
		# Placed in world space each frame at its rail spot.
		n.top_level = true
		_tentacles.append(n)
		_clubs.append(n.find_child("club", true, false) as Node3D)
		_segments.append([])
	_glb = true
	return true


## The stand-in: a red-violet head with a smug face, a monocle and a golf
## visor, a caddy bag on its back, and four tentacles each holding a club.
func _code_octopus() -> void:
	_head = Node3D.new()
	_body.add_child(_head)
	_model = _head
	var dark := ModelKit.mat(SKIN_DARK)
	var white := ModelKit.flat(Color("fff8ec"))
	var black := ModelKit.flat(Color("140b10"))
	var r := Rules.OCTOPUS_HEAD_RADIUS
	ModelKit.part(_head, ModelKit.sphere(r), _skin_mat, Vector3(0, r * 0.75, 0), Vector3.ZERO, Vector3(1.0, 1.15, 0.9))
	ModelKit.part(_head, ModelKit.sphere(r * 0.6), dark, Vector3(0, r * 1.55, 0.35), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * r * 0.42, r * 0.95, -r * 0.78)
		var eye := ModelKit.part(_head, ModelKit.sphere(0.42), white, at)
		ModelKit.part(_head, ModelKit.sphere(0.2), black, at + Vector3(0, -0.06, -0.3))
		# Half-lidded: smug.
		ModelKit.part(_head, ModelKit.sphere(0.46), dark, at + Vector3(0, 0.2, 0.02), Vector3(0.3, 0, 0), Vector3(1.05, 0.5, 1.05))
		if side < 0.0:
			_eye_l = eye
			_eye_mat = white.duplicate() as StandardMaterial3D
			eye.material_override = _eye_mat
			ModelKit.facing(_head, ModelKit.torus(0.44, 0.52), ModelKit.metal(Color("e6c15a")), at + Vector3(0, 0, -0.32),
				Vector3(0, 0, -1), Vector3.ONE, 0.0, true)
	# A golf visor.
	ModelKit.part(_head, ModelKit.cyl(r * 0.78, r * 0.8, 0.25), ModelKit.mat(Color("f4f1e6")), Vector3(0, r * 1.35, 0))
	ModelKit.part(_head, ModelKit.box(Vector3(r * 1.2, 0.08, 1.1)), ModelKit.mat(Color("2a6a4a")),
		Vector3(0, r * 1.3, -r * 0.85), Vector3(-0.2, 0, 0))
	# The caddy bag on its back, spare clubs sticking out.
	var bag := ModelKit.pivot(_head, Vector3(r * 0.9, r * 0.9, r * 0.6), Vector3(0.2, 0, -0.35))
	ModelKit.part(bag, ModelKit.cyl(0.55, 0.5, 2.2), ModelKit.mat(Color("d9c39a")), Vector3.ZERO)
	ModelKit.part(bag, ModelKit.cyl(0.57, 0.57, 0.25), ModelKit.mat(Color("7a3b1e")), Vector3(0, 0.7, 0))
	for i in 3:
		ModelKit.part(bag, ModelKit.cyl(0.04, 0.04, 1.0), _club_mat, Vector3(-0.25 + 0.25 * i, 1.4, 0))
		ModelKit.part(bag, ModelKit.box(Vector3(0.3, 0.14, 0.12)), _club_mat, Vector3(-0.25 + 0.25 * i, 1.95, 0))
	var sucker := ModelKit.flat(SUCKER)
	for k in OctopusBoss.TENTACLES:
		var t := Node3D.new()
		t.top_level = true
		add_child(t)
		var segs: Array[MeshInstance3D] = []
		for i in SEGMENTS:
			var seg := ModelKit.part(t, ModelKit.capsule(1.0, 2.0), _skin_mat, Vector3.ZERO)
			segs.append(seg)
			var dot := ModelKit.part(seg, ModelKit.sphere(0.35), sucker, Vector3(0, 0, -0.85))
			dot.scale = Vector3(1, 0.5, 0.4)
		_tentacles.append(t)
		_segments.append(segs)
		var club := Node3D.new()
		t.add_child(club)
		ModelKit.part(club, ModelKit.cyl(0.05, 0.05, 2.2), _club_mat, Vector3(0, 0, -1.1), Vector3(PI / 2, 0, 0))
		ModelKit.part(club, ModelKit.box(Vector3(0.5, 0.22, 0.18)), _club_mat, Vector3(0.15, 0, -2.25))
		ModelKit.part(club, ModelKit.cyl(0.08, 0.08, 0.5), ModelKit.mat(Color("222222")), Vector3(0, 0, -0.1),
			Vector3(PI / 2, 0, 0))
		_clubs.append(club)


func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 26:
		visible = false
		return
	visible = true
	if a.size() < 26:
		a = b
	var s: Array = b if t > 0.5 else a
	var act := int(s[5])
	var act_time := float(s[6])
	var head := Vector2(lerpf(float(a[9]), float(b[9]), t), lerpf(float(a[10]), float(b[10]), t))
	var flop := lerpf(float(a[23]), float(b[23]), t)
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color.a = 0.28 * _flash
	_glitch = maxf(0.0, _glitch - delta)
	_sink = minf(1.0, _sink + delta * 0.5) if act == OctopusBoss.Act.DEFEATED else 0.0
	var raging := bool(s[17])
	_rage_glow = move_toward(_rage_glow, 1.0 if raging else 0.0, delta)
	_place_head(head, flop, act, act_time)
	_play_octo(act)
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], Color(0, 0, 0, 0))  # never an empty surface
	var tents: PackedFloat32Array = s[18]
	var tents_a: PackedFloat32Array = a[18]
	var tents_b: PackedFloat32Array = b[18]
	var swings: PackedFloat32Array = s[19]
	var clock := float(s[24])
	for k in OctopusBoss.TENTACLES:
		_place_tentacle(k, tents_a, tents_b, t, swings, act, act_time, clock)
	_draw_arcs(s, act, clock)
	_draw_heave(s, act)
	_draw_ink(s, act, act_time)
	_draw_loose(s[21] as PackedFloat32Array)
	_ground.surface_end()
	_update_stars_at(head, flop, act, delta)
	_update_dust(delta)


# --- Its body -------------------------------------------------------------------

func _place_head(head: Vector2, flop: float, act: int, act_time: float) -> void:
	var out := head.normalized()
	_head.position = Vector3(head.x, -0.9 - _sink * 5.0, head.y)
	_head.rotation = Vector3.ZERO
	_head.rotation.y = atan2(out.x, out.y)  # faces the deck (-Z inward)
	# Stunned its head lolls forward onto the planks; in a Heave it strains.
	_head.rotation.x = -0.5 * flop
	if act == OctopusBoss.Act.HEAVE_WINDUP:
		_head.position.y += 0.08 * sin(act_time * 40.0)
	if act == OctopusBoss.Act.RAGE or act == OctopusBoss.Act.CLASH:
		_head.rotation.z = 0.08 * sin(act_time * 30.0)
	if _eye_mat != null:
		var green := _glitch > 0.0 and fmod(_time, 0.12) < 0.07
		_eye_mat.albedo_color = GLITCH_COL if green else Color("fff8ec").lerp(Color("ffb3b3"), _rage_glow * 0.6)
	if _skin_mat != null:
		_skin_mat.albedo_color = SKIN.lerp(Color("c01f3a"), _rage_glow * (0.5 + 0.2 * sin(_time * 6.0)))


## Tentacle k: from below the rail, up over it, and down onto the deck to its
## end; while it swings, its club sweeps the arc.
func _place_tentacle(k: int, ta: PackedFloat32Array, tb: PackedFloat32Array, t: float, swings: PackedFloat32Array,
		act: int, act_time: float, clock: float) -> void:
	var i := k * 7
	if tb.size() < i + 7:
		return
	var base := Vector2(lerpf(ta[i], tb[i], t), lerpf(ta[i + 1], tb[i + 1], t))
	var tip := Vector2(lerpf(ta[i + 2], tb[i + 2], t), lerpf(ta[i + 3], tb[i + 3], t))
	var grip := int(tb[i + 4])
	var node := _tentacles[k]
	node.visible = grip != OctopusBoss.Grip.SEVERED and _sink < 0.99
	if not node.visible:
		return
	var club := _clubs[k]
	if club != null:
		club.visible = grip == OctopusBoss.Grip.ARMED
	# The swing: its club end waggles (practice) or sweeps the arc (the swing).
	var j := -1
	for n in range(0, swings.size() - 4, 5):
		if int(swings[n]) == k:
			j = n
	var reach_dir := (tip - base).normalized() if tip.distance_to(base) > 0.01 else -base.normalized()
	if j >= 0:
		var aim := Vector2(swings[j + 1], swings[j + 2])
		var sweep := deg_to_rad(Rules.OCTOPUS_SWING_HALF_ARC_DEG) * swings[j + 3]
		var ang := 0.0
		if act == OctopusBoss.Act.PRACTICE:
			ang = -sweep * (0.6 + 0.4 * sin(act_time * 9.0))  # fussy little practice swings, wound back
		elif act == OctopusBoss.Act.SWING:
			ang = lerpf(-sweep, sweep, clampf((act_time) / (Rules.OCTOPUS_SWING_LAND * 2.0), 0.0, 1.0))
		reach_dir = aim.rotated(ang)
		tip = base + reach_dir * base.distance_to(tip)
	var sink := Vector3(0, -_sink * 4.0, 0)
	var p0 := Vector3(base.x * 1.08, -1.2, base.y * 1.08) + sink
	var p1 := Vector3(base.x, 1.0, base.y) + sink
	var p2 := Vector3(tip.x, 0.45, tip.y) + sink
	var mid := (p1 + p2) * 0.5 + Vector3(0, 0.7, 0)
	if act == OctopusBoss.Act.HEAVE_WINDUP or (act == OctopusBoss.Act.STUNNED):
		mid.y -= 0.4
	if _glb:
		node.global_position = p1
		var look := Vector3(p2.x, p1.y, p2.z) - p1
		if look.length() > 0.01:
			node.global_basis = ModelKit.facing_basis(look.normalized())
		return
	var pts: Array[Vector3] = []
	for n in SEGMENTS + 1:
		var u := float(n) / float(SEGMENTS)
		if u < 0.35:
			pts.append(p0.lerp(p1, u / 0.35))
		else:
			var v := (u - 0.35) / 0.65
			pts.append(p1.lerp(mid, v).lerp(mid.lerp(p2, v), v))
	var segs: Array = _segments[k]
	for n in SEGMENTS:
		var seg: MeshInstance3D = segs[n]
		var a := pts[n]
		var c := pts[n + 1]
		var rad := lerpf(Rules.OCTOPUS_TENTACLE_RADIUS * 1.15, Rules.OCTOPUS_TENTACLE_RADIUS * 0.45, float(n) / SEGMENTS)
		var d := c - a
		seg.position = (a + c) * 0.5
		var up := d.normalized() if d.length() > 0.001 else Vector3.UP
		seg.basis = Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(Vector3(rad, (d.length() + rad * 2.0) * 0.5, rad))
	if club != null:
		club.position = p2
		club.basis = ModelKit.facing_basis(Vector3(reach_dir.x, -0.15, reach_dir.y).normalized())


func _play_octo(act: int) -> void:
	if _anim == null:
		return
	var clip: String = OCTO_CLIPS[clampi(act, 0, OCTO_CLIPS.size() - 1)]
	if not _anim.has_animation(clip):
		clip = "Idle"
	if clip != _clip and _anim.has_animation(clip):
		_anim.play(clip, BLEND)
		_clip = clip


func _update_stars_at(head: Vector2, flop: float, act: int, delta: float) -> void:
	var on := act == OctopusBoss.Act.STUNNED or act == OctopusBoss.Act.CLASH
	_stars.visible = on
	if not on:
		return
	var c := Vector3(head.x, Rules.OCTOPUS_HEAD_RADIUS * (2.2 - flop * 0.8), head.y)
	for i in _stars.get_child_count():
		var a := _time * 3.0 + TAU * float(i) / float(_stars.get_child_count())
		var st := _stars.get_child(i) as Node3D
		st.position = c + Vector3(cos(a) * 1.2, 0.15 * sin(a * 2.0), sin(a) * 1.2)
		st.rotate_y(delta * 4.0)


# --- On the deck ---------------------------------------------------------------------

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


## Each swing's arc: a fan from its rail spot, filling toward the rim as its
## club nears; its edge flashes white while a Club clash would win.
func _draw_arcs(s: Array, act: int, clock: float) -> void:
	if act != OctopusBoss.Act.PRACTICE and act != OctopusBoss.Act.SWING:
		return
	var tents: PackedFloat32Array = s[18]
	var sw: PackedFloat32Array = s[19]
	var length := maxf(float(s[11]), 0.01)
	var near := clampf(1.0 + clock / length, 0.0, 1.0)
	var window := absf(clock) <= Rules.OCTOPUS_CLASH_WINDOW
	for j in range(0, sw.size() - 4, 5):
		var k := int(sw[j])
		var base := Vector2(tents[k * 7], tents[k * 7 + 1])
		var aim := Vector2(sw[j + 1], sw[j + 2])
		var reach := sw[j + 4]
		var half := deg_to_rad(Rules.OCTOPUS_SWING_HALF_ARC_DEG)
		var steps := 14
		var fill := ARC_COL
		fill.a = 0.12 + 0.3 * near if act == OctopusBoss.Act.PRACTICE else 0.55
		var edge := CLASH_COL if window else ARC_COL
		edge.a = 0.95 if window else 0.5 + 0.4 * near
		for n in steps:
			var a0 := -half + 2.0 * half * float(n) / steps
			var a1 := -half + 2.0 * half * float(n + 1) / steps
			var d0 := aim.rotated(a0)
			var d1 := aim.rotated(a1)
			var r := reach * (0.3 + 0.7 * near)
			_tri([Vector3(base.x, 0.05, base.y), Vector3(base.x + d0.x * r, 0.05, base.y + d0.y * r),
				Vector3(base.x + d1.x * r, 0.05, base.y + d1.y * r)], fill)
			_quad(base + d0 * (reach - 0.25), base + d1 * (reach - 0.25), base + d1 * reach, base + d0 * reach, edge, 0.07)
		_strip(base, base + aim.rotated(-half) * reach, 0.08, edge, 0.07)
		_strip(base, base + aim.rotated(half) * reach, 0.08, edge, 0.07)


## The rail it is about to pull down (Telegraph), and the low side while it heaves.
func _draw_heave(s: Array, act: int) -> void:
	var left := float(s[14])
	if act != OctopusBoss.Act.HEAVE_WINDUP and left <= 0.0:
		return
	var dir := Vector2(float(s[15]), float(s[16]))
	var rim := float(s[12])
	var col := HEAVE_COL
	col.a = 0.35 + 0.3 * absf(sin(_time * 8.0)) if act == OctopusBoss.Act.HEAVE_WINDUP else 0.28
	var span := deg_to_rad(40.0)
	var steps := 10
	for n in steps:
		var a0 := dir.angle() - span + 2.0 * span * float(n) / steps
		var a1 := dir.angle() - span + 2.0 * span * float(n + 1) / steps
		_quad(Vector2.from_angle(a0) * (rim - 1.6), Vector2.from_angle(a1) * (rim - 1.6),
			Vector2.from_angle(a1) * rim, Vector2.from_angle(a0) * rim, col, 0.08)


func _draw_ink(s: Array, act: int, act_time: float) -> void:
	var ink: PackedFloat32Array = s[20]
	for i in range(0, ink.size() - 4, 5):
		var col := INK_COL
		col.a *= clampf(ink[i + 4] / 1.5, 0.0, 1.0)
		_strip(Vector2(ink[i], ink[i + 1]), Vector2(ink[i + 2], ink[i + 3]), Rules.OCTOPUS_INK_HALF_WIDTH, col, 0.055)
	if act == OctopusBoss.Act.INK_WINDUP:
		var sq: PackedFloat32Array = s[25]
		var from := Vector2(sq[0], sq[1])
		var to := Vector2(sq[2], sq[3])
		var k := clampf(act_time / Rules.OCTOPUS_INK_WINDUP, 0.0, 1.0)
		var col := Color(0.35, 0.2, 0.5, 0.25 + 0.35 * k)
		# Dashes along the lane it will squirt: "the rough".
		var length := from.distance_to(to)
		var d := (to - from) / maxf(length, 0.01)
		var at := 0.0
		while at < length:
			_strip(from + d * at, from + d * minf(at + 0.7, length), Rules.OCTOPUS_INK_HALF_WIDTH * 0.5, col, 0.06)
			at += 1.4


## Knocked-away clubs: arcing through the air, then lying on the planks.
func _draw_loose(cl: PackedFloat32Array) -> void:
	var n := int(cl.size() / 3.0)
	while _loose.size() < n:
		var c := Node3D.new()
		c.top_level = true
		add_child(c)
		ModelKit.part(c, ModelKit.cyl(0.05, 0.05, 2.0), _club_mat, Vector3(0, 0.06, 0), Vector3(0, 0, PI / 2))
		ModelKit.part(c, ModelKit.box(Vector3(0.18, 0.22, 0.5)), _club_mat, Vector3(1.0, 0.1, 0.15))
		_loose.append(c)
	for i in _loose.size():
		var c := _loose[i]
		c.visible = i < n
		if i >= n:
			continue
		var fly := cl[i * 3 + 2]
		var k := 1.0 - fly / Rules.OCTOPUS_CLUB_FLIGHT
		c.position = Vector3(cl[i * 3], 4.0 * k * (1.0 - k) * 3.0 if fly > 0.0 else 0.0, cl[i * 3 + 1])
		c.rotation = Vector3(0, float(i) * 1.7 + (_time * 12.0 if fly > 0.0 else 0.0), 0)


# --- Events ------------------------------------------------------------------------

## Its own sound if made yet ("octopus_<what>"), else an older one.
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
				_play("hit_full", -4.0, 0.8)
				_shake = maxf(_shake, clampf(float(ev.get("dmg", 0.0)) / 60.0, 0.06, 0.3))
			else:
				_play("brace", -6.0, 0.9)  # a rubbery thud
		"octopus_practice":
			_cue("octopus_practice", "swing_charge", -6.0, 0.8)
		"octopus_swing":
			_cue("octopus_swing", "intro_rush_short", -3.0, 0.9)
		"octopus_hit":
			_play("hit_full", 0.0, 0.7 if not bool(ev.get("slap", false)) else 1.1)
			_shake = maxf(_shake, 0.12 if bool(ev.get("slap", false)) else 0.3)
		"octopus_clash":
			_cue("octopus_clash", "twist_gong", 0.0, 1.6)
			_shake = maxf(_shake, 0.45 if bool(ev.get("double", false)) else 0.35)
			_flash = 1.0
			_splinters(at + Vector3(0, 0.6, 0), 6)
		"octopus_club_land":
			_cue("octopus_club_land", "tile_smash", -6.0, 1.4)
		"octopus_club_whack":
			_play("hit_1", -2.0, 1.3)
		"octopus_club_splash":
			_play("splash" if sfx != null and sfx.has("splash") else "knockback", -4.0, 1.0)
			_puff(at, 10, 2.5)
		"octopus_sever":
			_cue("octopus_sever", "smash_whistle", -2.0, 1.2)
			_shake = maxf(_shake, 0.3)
			_puff(at, 14, 3.0)
		"octopus_heave":
			_cue("octopus_heave", "twist_quake", -4.0, 0.7)
		"octopus_heave_pull":
			_shake = maxf(_shake, 0.25)
			_puff(Vector3(float(ev["x"]), 0.2, float(ev["z"])), 16, 3.5)
		"octopus_ink_windup":
			_play("swing_charge", -10.0, 1.4)
		"octopus_ink":
			_cue("octopus_ink", "cheese_splat", -2.0, 0.8)
		"octopus_regrip":
			_cue("octopus_regrip", "pingpong_pok", -6.0, 0.8)
		"octopus_stunned":
			_cue("octopus_stunned", "smash_twinkle", -4.0, 0.8)
			_shake = maxf(_shake, 0.35)
			_puff(at, 18, 3.0)
		"octopus_rage":
			_glitch = 0.45  # one eye flickers green, a moment (LAO-9000's hand)
			_play("twist_gong", 0.0, 0.7)
			_shake = maxf(_shake, 0.5)
		"octopus_defeated":
			_cue("octopus_defeated", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.5)
			_puff(at, 24, 4.0)
