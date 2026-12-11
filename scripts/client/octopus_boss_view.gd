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
## stands in. The model's origin is on the deck at the stern rail, its front
## (-Z) toward the deck's centre, built at game size: it is placed at the rail
## below its head, never centred or scaled. Each tentacle_k is put at its
## tentacle's grip spot every frame; the clips move all four tentacles alike,
## so the body plays them without the tentacles' tracks and each tentacle has
## its own AnimationPlayer with only its own. Everything sits on the tilted
## deck (Hazard.ground_height). Its sounds are "octopus_<what>" (skipped while
## missing, with an older sound in their place).

const GLB := "res://assets/bosses/octopus.glb"
const CLUB_PROP := "res://assets/arenas/junk_deck/club_prop.glb"
## The model's clips, as measured on it: the Swing clip's club meets the deck
## GLB_SWING_IMPACT s in, GLB_SWING_IMPACT_DEG round (toward the tentacle's
## +X) from straight ahead of its grip spot, sweeping toward +X; the Regrip
## clip has the club back in hand GLB_REGRIP_SHOW of the way through; the
## Stunned clip already lolls its head GLB_STUN_LEAN m toward the deck.
const GLB_SWING_IMPACT := 0.46
const GLB_SWING_IMPACT_DEG := 40.0
const GLB_REGRIP_SHOW := 0.55
const GLB_STUN_LEAN := 1.2
## How far the Swing clip's club reaches from the grip spot (m): a swinging
## tentacle is stretched across the deck so its club reaches the arc's edge.
const GLB_SWING_REACH := 4.8
## Seconds either side of the landing over which that stretch eases in and out.
const GLB_STRETCH_SPAN := 0.25
## How fast a tentacle turns to its swing's aim (1/s, eased).
const GLB_TURN_RATE := 10.0
## One eye's iris turns green this long in its Rage (LAO-9000's hand).
const GLITCH_TIME := 1.2
## club_prop.glb's club lies along its +X, its middle this far out.
const LOOSE_PROP_MID := 3.0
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
## The .glb's own parts: each tentacle's AnimationPlayer (only its tracks) and
## the clip it plays, the way each faces (eased), seconds into its Regrip clip
## (-1: not regripping), the tentacle just clashed, the spare clubs in its bag,
## and its left iris (turned green in its Rage).
var _tent_anims: Array[AnimationPlayer] = []
var _tent_clips: Array[String] = []
var _tent_face: Array[Vector2] = []
var _regrip_t := PackedFloat32Array()
var _clash_k := -1
var _spares: Array[Node3D] = []
var _iris: MeshInstance3D = null
var _iris_surface := -1
var _iris_green: StandardMaterial3D
var _club_prop: PackedScene = null
var _head_top: Node3D = null  ## the .glb's anchor on its crown, for the dizzy stars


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
	_body.add_child(inst)
	_model = inst
	_head = inst
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_split_clips(inst)
	for k in found.size():
		var n := found[k]
		# Placed in world space each frame at its grip spot.
		n.top_level = true
		_tentacles.append(n)
		_clubs.append(n.find_child("club", true, false) as Node3D)
		_segments.append([])
		_tent_clips.append("")
		_tent_face.append(Vector2.ZERO)
		_regrip_t.append(-1.0)
	for n in Rules.OCTOPUS_SPARE_CLUBS:
		var spare := inst.find_child("spare_%d" % n, true, false) as Node3D
		if spare != null:
			_spares.append(spare)
	for mi: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count() if m.mesh != null else 0:
			var sm := m.mesh.surface_get_material(i)
			if sm != null and sm.resource_name == "iris_l":
				_iris = m
				_iris_surface = i
	_iris_green = StandardMaterial3D.new()
	_iris_green.albedo_color = GLITCH_COL
	_iris_green.emission_enabled = true
	_iris_green.emission = GLITCH_COL
	_iris_green.emission_energy_multiplier = 2.0
	_head_top = inst.find_child("head_top", true, false) as Node3D
	if ResourceLoader.exists(CLUB_PROP):
		_club_prop = load(CLUB_PROP) as PackedScene
	_glb = true
	return true


## The clips move all four tentacles alike: the body's player keeps every
## clip without the tentacles' tracks, and each tentacle gets a player of its
## own with only its tracks (driven by hand, from update_view), so one
## tentacle can swing while the others idle.
func _split_clips(inst: Node3D) -> void:
	var src := _anim.get_animation_library(&"")
	if src == null:
		return
	var body := AnimationLibrary.new()
	var per: Array[AnimationLibrary] = []
	for k in OctopusBoss.TENTACLES:
		per.append(AnimationLibrary.new())
	for clip: StringName in src.get_animation_list():
		var a := src.get_animation(clip)
		var loop := Animation.LOOP_LINEAR if String(clip) in OCTO_LOOPS else Animation.LOOP_NONE
		body.add_animation(clip, _only_tracks(a, "", loop))
		for k in OctopusBoss.TENTACLES:
			per[k].add_animation(clip, _only_tracks(a, "tentacle_%d/" % k, loop))
	_anim.remove_animation_library(&"")
	_anim.add_animation_library(&"", body)
	for k in OctopusBoss.TENTACLES:
		var p := AnimationPlayer.new()
		p.name = "TentacleAnim%d" % k
		inst.add_child(p)
		p.root_node = _anim.root_node
		p.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		p.add_animation_library(&"", per[k])
		_tent_anims.append(p)


## A copy of clip `a` keeping only the tracks under `tentacle` ("tentacle_k/"),
## or with "" every track but the tentacles'.
func _only_tracks(a: Animation, tentacle: String, loop: Animation.LoopMode) -> Animation:
	var c := a.duplicate() as Animation
	for i in range(c.get_track_count() - 1, -1, -1):
		var path := String(c.track_get_path(i))
		var keep := path.contains(tentacle) if tentacle != "" else not path.contains("tentacle_")
		if not keep:
			c.remove_track(i)
	c.loop_mode = loop
	return c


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
	var rim := float(s[12])
	if _glb:
		_place_glb(rim, flop, act, s)
	else:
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
		if _glb:
			_place_glb_tentacle(k, tents_a, tents_b, t, swings, act, act_time, float(s[11]), clock, delta)
		else:
			_place_tentacle(k, tents_a, tents_b, t, swings, act, act_time, clock)
	_draw_arcs(s, act, clock)
	_draw_heave(s, act)
	_draw_ink(s, act, act_time)
	_draw_loose(s[21] as PackedFloat32Array)
	_ground.surface_end()
	_update_stars_at(head, flop, act, delta)
	_update_dust(delta)


# --- Its body -------------------------------------------------------------------

## The tilted deck's height here (0 while level, or with no hazard yet).
func _deck_y(p: Vector2) -> float:
	return hazard.ground_height(Vector3(p.x, 0.0, p.y)) if hazard != null else 0.0


## The .glb: its origin at the stern rail below its head (Rules.OCTOPUS_HEAD_DEG,
## at the rim now), on the deck, facing the deck's centre. Stunned, it slumps
## inward as far as its head flops in the sim (less the Stunned clip's own
## loll). Its spare clubs show while its bag holds them; its left iris glows
## green a moment in its Rage.
func _place_glb(rim: float, flop: float, act: int, s: Array) -> void:
	var out := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG))
	var at := out * (rim - flop * maxf(0.0, Rules.OCTOPUS_HEAD_FLOP - GLB_STUN_LEAN))
	_model.global_transform = Transform3D(Basis.looking_at(Vector3(-out.x, 0.0, -out.y)),
		Vector3(at.x, _deck_y(at), at.y))
	if act == OctopusBoss.Act.HEAVE_WINDUP:
		_model.position.y += 0.06 * sin(_time * 40.0)
	var spares := int(s[13])
	for n in _spares.size():
		_spares[n].visible = n < spares
	if _iris != null:
		var green := _glitch > 0.0 and fmod(_time, 0.2) < 0.15
		_iris.set_surface_override_material(_iris_surface, _iris_green if green else null)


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


## The .glb's tentacle k: its node at its grip spot on the (tilted) deck,
## facing in; while it swings, turned so its Swing clip's club meets the deck
## along the swing's aim, mirrored for a swing the other way round. Its own
## player picks its clip: the practice swing, then the Swing clip timed so its
## club lands with the sim's; Clash when it was clashed; Heave while it pulls;
## Regrip (the club back in hand GLB_REGRIP_SHOW in); Stunned, Rage, Defeated
## with the body; else Idle.
func _place_glb_tentacle(k: int, ta: PackedFloat32Array, tb: PackedFloat32Array, t: float, swings: PackedFloat32Array,
		act: int, act_time: float, act_len: float, clock: float, delta: float) -> void:
	var i := k * 7
	if tb.size() < i + 7:
		return
	var base := Vector2(lerpf(ta[i], tb[i], t), lerpf(ta[i + 1], tb[i + 1], t))
	var tip := Vector2(tb[i + 2], tb[i + 3])
	var grip := int(tb[i + 4])
	var busy := int(tb[i + 6])
	var node := _tentacles[k]
	node.visible = grip != OctopusBoss.Grip.SEVERED
	if _regrip_t[k] >= 0.0:
		_regrip_t[k] += delta
	if not node.visible:
		return
	var j := -1
	for n in range(0, swings.size() - 4, 5):
		if int(swings[n]) == k:
			j = n
	var swinging := j >= 0 and (act == OctopusBoss.Act.PRACTICE or act == OctopusBoss.Act.SWING)
	var inward := -base.normalized() if base.length() > 0.01 else Vector2.DOWN
	var face := inward
	var mirror := false
	var stretch := 1.0
	if swinging:
		# Stretched to the arc's reach around the club's landing only, so the
		# back and follow-through swings stay the model's own size.
		var near_land := 1.0 - clampf(absf(clock) / GLB_STRETCH_SPAN, 0.0, 1.0)
		stretch = lerpf(1.0, maxf(1.0, swings[j + 4] / GLB_SWING_REACH), near_land)
		var sweep_sign := signf(swings[j + 3]) if swings[j + 3] != 0.0 else 1.0
		face = Vector2(swings[j + 1], swings[j + 2]).rotated(-sweep_sign * deg_to_rad(GLB_SWING_IMPACT_DEG))
		mirror = sweep_sign < 0.0
	elif act == OctopusBoss.Act.CLASH and k == _clash_k and tip.distance_to(base) > 0.01:
		face = (tip - base).normalized()
	if _tent_face[k] == Vector2.ZERO:
		_tent_face[k] = face
	_tent_face[k] = _tent_face[k].slerp(face, 1.0 - exp(-GLB_TURN_RATE * delta)).normalized()
	var f := _tent_face[k]
	var st := stretch
	var basis := Basis.looking_at(Vector3(f.x, 0.0, f.y)) * Basis.from_scale(Vector3(-st if mirror else st, 1.0, st))
	node.global_transform = Transform3D(basis, Vector3(base.x, _deck_y(base), base.y))
	# Its clip, and where in it (-1: let it run).
	var clip := "Idle"
	var at := -1.0
	if act == OctopusBoss.Act.DEFEATED:
		clip = "Defeated"
	elif act == OctopusBoss.Act.RAGE:
		clip = "Rage"
	elif swinging and GLB_SWING_IMPACT + clock >= 0.0:
		clip = "Swing"
		at = GLB_SWING_IMPACT + clock
	elif swinging:
		clip = "PracticeSwing"
		var practice := maxf(act_len - (GLB_SWING_IMPACT - Rules.OCTOPUS_SWING_LAND), 0.05)
		at = clampf(act_time / practice, 0.0, 1.0)  # a fraction, scaled below
	elif act == OctopusBoss.Act.CLASH and k == _clash_k:
		clip = "Clash"
	elif busy == 2:
		clip = "Heave"
	elif _regrip_t[k] >= 0.0:
		clip = "Regrip"
	if clip != "Regrip":
		_regrip_t[k] = -1.0  # something else took the tentacle over: the club is in hand
	elif act == OctopusBoss.Act.STUNNED:
		clip = "Stunned"
	var p: AnimationPlayer = _tent_anims[k] if k < _tent_anims.size() else null
	var club := _clubs[k]
	var held := grip == OctopusBoss.Grip.ARMED
	if p != null:
		if not p.has_animation(clip):
			clip = "Idle"
			at = -1.0
		var length := p.get_animation(clip).length
		if clip == "Regrip":
			at = _regrip_t[k]
			held = held and at >= GLB_REGRIP_SHOW * length
			if at >= length:
				_regrip_t[k] = -1.0
		elif clip == "PracticeSwing":
			at *= length
		if clip != _tent_clips[k]:
			# A clip driven by seek never advances a blend, so it cuts in (the
			# practice swing and the Swing clip start from the Idle pose).
			p.play(clip, BLEND if at < 0.0 else 0.0)
			_tent_clips[k] = clip
		if at >= 0.0:
			p.seek(minf(at, length), true)
		else:
			p.advance(delta)
	if club != null:
		club.visible = held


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
	if _head_top != null:
		c = _head_top.global_position + Vector3.UP * 0.6
	for i in _stars.get_child_count():
		var a := _time * 3.0 + TAU * float(i) / float(_stars.get_child_count())
		var st := _stars.get_child(i) as Node3D
		st.position = c + Vector3(cos(a) * 1.2, 0.15 * sin(a * 2.0), sin(a) * 1.2)
		st.rotate_y(delta * 4.0)


# --- On the deck ---------------------------------------------------------------------

## A triangle on the deck: each corner lifted onto the tilted deck.
func _tri(p: Array[Vector3], col: Color) -> void:
	for v in p:
		_ground.surface_set_color(col)
		_ground.surface_add_vertex(v + Vector3.UP * _deck_y(Vector2(v.x, v.z)))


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
		if _club_prop != null:
			# The modelled club lies along its +X, its middle LOOSE_PROP_MID in.
			var prop := _club_prop.instantiate() as Node3D
			prop.position = Vector3(-LOOSE_PROP_MID, 0.0, 0.0)
			c.add_child(prop)
		else:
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
		var on := Vector2(cl[i * 3], cl[i * 3 + 1])
		c.position = Vector3(on.x, _deck_y(on) + (4.0 * k * (1.0 - k) * 3.0 if fly > 0.0 else 0.0), on.y)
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
			_clash_k = int(ev.get("k", -1))
			if _glb and _clash_k >= 0 and _clash_k < _clubs.size() and _clubs[_clash_k] != null:
				_clubs[_clash_k].visible = false  # knocked away: it flies on as a loose club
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
			var rk := int(ev.get("k", -1))
			if _glb and rk >= 0 and rk < _regrip_t.size():
				_regrip_t[rk] = 0.0
			_cue("octopus_regrip", "pingpong_pok", -6.0, 0.8)
		"octopus_stunned":
			_cue("octopus_stunned", "smash_twinkle", -4.0, 0.8)
			_shake = maxf(_shake, 0.35)
			_puff(at, 18, 3.0)
		"octopus_rage":
			_glitch = GLITCH_TIME  # one eye flickers green, a moment (LAO-9000's hand)
			_play("twist_gong", 0.0, 0.7)
			_shake = maxf(_shake, 0.5)
		"octopus_defeated":
			_cue("octopus_defeated", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.5)
			_puff(at, 24, 4.0)
