class_name Fx
extends Node3D
## Short-lived effects in the arena (client only, look only): shockwave rings,
## spark bursts, a Recovery's puff of air, Frog's tongue, and the running
## Twist's coconuts, peach and Firecracker String (its lane, the little Nian
## running along it, the crackers, the fuse spark and the pops).
## Positions are world units, ground at y = 0.

const COCONUT_DROP_HEIGHT := 9.0
## Firecracker String: the little Nian is the parked Nian Boss's model, scaled
## to stand about this tall (m); it keeps running this long (s) past the far
## edge, dropping away, before it is gone.
const NIAN_GLB := "res://assets/bosses/nian.glb"
const NIAN_HEIGHT := 1.6
const NIAN_FALL_TIME := 0.9
const NIAN_RUN_ANIM_SPEED := 1.5
const NIAN_TAIL_NODES: Array[String] = ["tail_3", "tail_2", "tail"]
const FC_MAX_CRACKERS := 24
const FC_CHEVRONS := 7
const FC_LANE_COL := Color(1.0, 0.32, 0.12)
const FC_CRACKER_COL := Color("d81c1c")

## Each running effect: {"node": Node3D, "age": float, "life": float, "kind": String, ...}
var _live: Array[Dictionary] = []
var _shadows: Array[MeshInstance3D] = []
var _coconuts: Array[MeshInstance3D] = []
var _peach: MeshInstance3D
var _clock: float = 0.0
# Firecracker String.
var _fc_lane: MeshInstance3D
var _fc_lane_mat: StandardMaterial3D
var _fc_edges: Array[MeshInstance3D] = []
var _fc_edge_mat: StandardMaterial3D
var _fc_chevrons: Array[Node3D] = []
var _fc_crackers: Array[MeshInstance3D] = []
var _fc_cord: MeshInstance3D
var _fc_spark: Node3D
var _fc_spark_light: OmniLight3D
var _nian: Node3D                   ## where the little Nian is; its model inside, scaled
var _nian_anim: AnimationPlayer
var _nian_tail: Node3D
var _nian_tried := false            ## loaded on the first Firecracker String
var _fc_time := 0.0                 ## the synced twist time last seen
## Earthquake: cracks in the floor, each a list of segment boxes, laid out
## afresh for every quake (look only, so the client's own randomness).
var arena_radius: float = Rules.ARENA_RADIUS  ## set by the client with each Round's arena
var _cracks: Array = []
var _crack_mat: StandardMaterial3D
var _crack_glow: StandardMaterial3D
var _quake_seen: float = INF
var _look_rng := RandomNumberGenerator.new()
const QUAKE_CRACKS := 9
const QUAKE_CRACK_SEGMENTS := 6
var _fc_seen_at := 0.0              ## _clock when it was seen, to draw between ticks


func _ready() -> void:
	for i in Rules.COCONUT_COUNT:
		var shadow := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = Rules.COCONUT_RADIUS
		disc.bottom_radius = Rules.COCONUT_RADIUS
		disc.height = 0.01
		shadow.mesh = disc
		shadow.material_override = _unshaded(Color(0.05, 0.03, 0.02, 0.45))
		shadow.visible = false
		add_child(shadow)
		_shadows.append(shadow)
		var nut := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.35
		ball.height = 0.62
		nut.mesh = ball
		var husk := StandardMaterial3D.new()
		husk.albedo_color = Color("6b4423")
		husk.roughness = 0.9
		nut.material_override = husk
		nut.visible = false
		add_child(nut)
		_coconuts.append(nut)
	_peach = MeshInstance3D.new()
	var peach_mesh := SphereMesh.new()
	peach_mesh.radius = 0.32
	peach_mesh.height = 0.6
	_peach.mesh = peach_mesh
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffb347")
	gold.emission_enabled = true
	gold.emission = Color("ffcf6b")
	gold.emission_energy_multiplier = 1.6
	_peach.material_override = gold
	_peach.visible = false
	add_child(_peach)
	_build_firecrackers()


## An expanding ring on the ground that fades out.
func ring(at: Vector3, color: Color, radius: float, life := 0.35, thickness := 0.12) -> void:
	var node := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.0 - thickness
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	node.mesh = torus
	var mat := _unshaded(color)
	node.material_override = mat
	node.position = at + Vector3(0, 0.12, 0)
	node.scale = Vector3.ONE * 0.1
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": life, "kind": "ring", "radius": radius, "mat": mat,
		"alpha": color.a})


## A burst of glowing sparks.
func sparks(at: Vector3, color: Color, count := 40, speed := 9.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, int(count * GameSettings.particle_density()))  # the graphics quality preset
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var dot := SphereMesh.new()
	dot.radius = 0.06
	dot.height = 0.12
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = _unshaded(color, true)
	p.mesh = dot
	p.position = at
	add_child(p)
	p.emitting = true
	_live.append({"node": p, "age": 0.0, "life": 1.0, "kind": "sparks"})


## A Recovery's push off thin air at `at`, dashing along dir: a cream ring of
## air blown out behind the fighter, a puff of little clouds, and a few ink
## brush whoosh lines trailing back along the dash.
func air_burst(at: Vector3, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length_squared() > 0.0001 else Vector3.FORWARD
	var side := d.cross(Vector3.UP).normalized()
	# The ring: stood up across the dash, blown backwards as it grows.
	var node := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	node.mesh = torus
	var mat := _unshaded(Color(UiStyle.CREAM, 0.85))
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D(Basis(side, d, Vector3.UP), at - d * 0.3)
	_live.append({"node": node, "age": 0.0, "life": 0.3, "kind": "air_ring", "radius": 0.9, "mat": mat,
		"alpha": 0.85, "from": at - d * 0.3, "dir": -d, "basis": node.global_transform.basis})
	# Puffs: little cream clouds blown out behind.
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 10
	p.lifetime = 0.4
	p.direction = -d
	p.spread = 55.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, 1.0, 0)
	p.damping_min = 6.0
	p.damping_max = 9.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var puff := SphereMesh.new()
	puff.radius = 0.13
	puff.height = 0.24
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = _unshaded(Color(UiStyle.CREAM, 0.8))
	p.mesh = puff
	p.position = at - d * 0.2
	add_child(p)
	p.emitting = true
	_live.append({"node": p, "age": 0.0, "life": 0.8, "kind": "sparks"})
	# Ink whoosh lines: thin dark strokes trailing back, tapering as they fade.
	for i in 3:
		var off := side * (0.32 * float(i - 1)) + Vector3(0, 0.25 * float(i % 2) - 0.1, 0)
		var line := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.05, 0.035, 1.0)
		line.mesh = bar
		var lm := _unshaded(Color(UiStyle.INK, 0.75))
		line.material_override = lm
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
		var length := 1.1 - 0.25 * absf(float(i - 1))
		var from := at + off - d * 0.25
		line.global_transform = Transform3D(Basis(side, Vector3.UP, -d), from)
		_live.append({"node": line, "age": 0.0, "life": 0.32, "kind": "whoosh", "mat": lm, "alpha": 0.75,
			"from": from, "dir": -d, "length": length})


## Frog's tongue: a pink lash shooting out along dir, then snapping back.
func tongue(from: Vector3, dir: Vector2, length: float) -> void:
	var node := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.08
	rod.bottom_radius = 0.12
	rod.height = 1.0
	node.mesh = rod
	node.material_override = _unshaded(Color("ff6f91"))
	var d := Vector3(dir.x, 0, dir.y).normalized()
	node.position = from + Vector3(0, 0.7, 0)
	node.basis = Basis(Quaternion(Vector3.UP, d))
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": 0.3, "kind": "tongue", "length": length,
		"from": node.position, "dir": d})


## Draws the running twist from the synced state.
func update_twist(tw: Twists) -> void:
	for i in _shadows.size():
		var show := tw.kind == "coconuts" and i < tw.drops.size()
		var t := float(tw.drops[i][2]) if show else -1.0
		show = show and t > 0.0
		_shadows[i].visible = show and t <= Rules.COCONUT_WARN
		_coconuts[i].visible = show and t <= 0.5
		if not show:
			continue
		var at := Vector3(float(tw.drops[i][0]), 0.02, float(tw.drops[i][1]))
		# The shadow darkens and tightens as the coconut comes down.
		var near := 1.0 - clampf(t / Rules.COCONUT_WARN, 0.0, 1.0)
		_shadows[i].position = at
		_shadows[i].scale = Vector3.ONE * lerpf(0.5, 1.0, near)
		(_shadows[i].material_override as StandardMaterial3D).albedo_color.a = lerpf(0.15, 0.6, near)
		_coconuts[i].position = at + Vector3(0, 0.35 + COCONUT_DROP_HEIGHT * (t / 0.5) * (t / 0.5), 0)
		_coconuts[i].rotation.x = t * 12.0
	_update_quake(tw)
	_peach.visible = tw.kind == "peach"
	if _peach.visible:
		_peach.position = Vector3(tw.peach.x, 0.6 + 0.15 * sin(_clock * 4.0), tw.peach.y)
		_peach.rotation.y = _clock * 2.0
	_update_firecrackers(tw)


## Dust thrown up at a Fighter's feet as the Earthquake jolts it along dir.
func dust(at: Vector3, dir: Vector2) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(1, int(14 * GameSettings.particle_density()))
	p.lifetime = 0.6
	p.direction = Vector3(-dir.x, 0.8, -dir.y)  # kicked up behind it as it lurches
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -3, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.2
	var puff := SphereMesh.new()
	puff.radius = 0.12
	puff.height = 0.24
	puff.radial_segments = 6
	puff.rings = 3
	puff.material = _unshaded(Color(0.78, 0.7, 0.56, 0.6))
	p.mesh = puff
	p.position = Vector3(at.x, 0.1, at.z)
	add_child(p)
	p.emitting = true
	_live.append({"node": p, "age": 0.0, "life": 1.0, "kind": "sparks"})


## Earthquake: cracks race out across the floor during the rumble, glowing
## hot while the ground jolts, and go when it stops.
func _update_quake(tw: Twists) -> void:
	var on := tw.kind == "quake"
	if on and tw.quake_time < _quake_seen:
		_lay_cracks()
	_quake_seen = tw.quake_time if on else INF
	if _crack_mat == null:
		return
	var grow := clampf(tw.quake_time / Rules.QUAKE_WARN, 0.0, 1.0) if on else 0.0
	_crack_glow.albedo_color.a = 0.35 + 0.5 * tw.quake_strength()
	for crack: Array in _cracks:
		for k in crack.size():
			var seg := crack[k] as MeshInstance3D
			seg.visible = on and k < ceili(grow * crack.size())


func _lay_cracks() -> void:
	if _crack_mat == null:
		_crack_mat = _unshaded(Color(0.12, 0.08, 0.05, 0.9))
		_crack_glow = _unshaded(Color(1.0, 0.55, 0.2, 0.5), true)
		for i in QUAKE_CRACKS:
			var crack: Array = []
			for k in QUAKE_CRACK_SEGMENTS:
				var seg := _flat_box(_crack_mat)
				var glow := MeshInstance3D.new()
				var gbox := BoxMesh.new()
				gbox.size = Vector3(1.0, 0.01, 0.35)
				glow.mesh = gbox
				glow.material_override = _crack_glow
				glow.position.y = 0.004
				seg.add_child(glow)
				crack.append(seg)
			_cracks.append(crack)
	_look_rng.randomize()
	for crack: Array in _cracks:
		var ang := _look_rng.randf() * TAU
		var p := Vector2.from_angle(_look_rng.randf() * TAU) * sqrt(_look_rng.randf()) * arena_radius * 0.75
		for seg: MeshInstance3D in crack:
			ang += _look_rng.randf_range(-0.6, 0.6)
			var length := _look_rng.randf_range(0.5, 1.0)
			var q := p + Vector2.from_angle(ang) * length
			if q.length() > arena_radius - 0.2:
				q = p  # stays on the stage
			var mid := (p + q) * 0.5
			seg.position = Vector3(mid.x, 0.015, mid.y)
			seg.rotation = Vector3(0.0, -ang, 0.0)
			seg.scale = Vector3(maxf(0.05, p.distance_to(q)), 1.0, 0.1)
			p = q


## A cracker on the Firecracker String pops at `at` (on the ground).
func cracker_pop(at: Vector3) -> void:
	ring(at, Color(1.0, 0.75, 0.3, 0.85), Rules.FC_POP_RADIUS + 0.4, 0.25, 0.18)
	sparks(at + Vector3(0, 0.2, 0), Color(1.0, 0.85, 0.35), 22, 7.0)
	sparks(at + Vector3(0, 0.15, 0), FC_CRACKER_COL, 12, 4.0)


# --- Firecracker String -------------------------------------------------------

func _build_firecrackers() -> void:
	# The lane: a see-through strip with bright edges, and chevrons sliding the way the Nian will run.
	_fc_lane_mat = _unshaded(Color(FC_LANE_COL, 0.25))
	_fc_lane = _flat_box(_fc_lane_mat)
	_fc_edge_mat = _unshaded(Color(1.0, 0.75, 0.35, 0.9), true)
	for k in 2:
		_fc_edges.append(_flat_box(_fc_edge_mat))
	var chev_mat := _unshaded(Color(1.0, 0.85, 0.5, 0.85), true)
	for i in FC_CHEVRONS:
		var chev := Node3D.new()
		for side in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var bar := BoxMesh.new()
			bar.size = Vector3(0.14, 0.01, 0.75)
			arm.mesh = bar
			arm.material_override = chev_mat
			# Two bars meeting at the front (-Z): a chevron pointing along the run.
			arm.rotation.y = side * deg_to_rad(40.0)
			arm.position = Vector3(side * 0.23, 0, 0.0)
			chev.add_child(arm)
		chev.visible = false
		add_child(chev)
		_fc_chevrons.append(chev)
	# The crackers: red tubes lying across the string, a gold band round each.
	var red := StandardMaterial3D.new()
	red.albedo_color = FC_CRACKER_COL
	red.emission_enabled = true
	red.emission = Color("ff2a1a")
	red.emission_energy_multiplier = 0.5
	var band := _unshaded(Color("ffc83a"))
	for i in FC_MAX_CRACKERS:
		var c := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.13
		tube.bottom_radius = 0.13
		tube.height = 0.56
		tube.radial_segments = 10
		c.mesh = tube
		c.material_override = red
		var ring_mesh := MeshInstance3D.new()
		var r := CylinderMesh.new()
		r.top_radius = 0.135
		r.bottom_radius = 0.135
		r.height = 0.08
		r.radial_segments = 10
		ring_mesh.mesh = r
		ring_mesh.material_override = band
		c.add_child(ring_mesh)
		c.visible = false
		add_child(c)
		_fc_crackers.append(c)
	# The cord they hang on, from the fuse to the Nian's tail.
	_fc_cord = MeshInstance3D.new()
	var cord := BoxMesh.new()
	cord.size = Vector3(0.05, 0.05, 1.0)
	_fc_cord.mesh = cord
	var cord_mat := StandardMaterial3D.new()
	cord_mat.albedo_color = Color("5a1e0c")
	_fc_cord.material_override = cord_mat
	_fc_cord.visible = false
	add_child(_fc_cord)
	# The fuse spark: a white-hot point throwing sparks, lighting the floor round it.
	_fc_spark = Node3D.new()
	var core := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	core.mesh = ball
	core.material_override = _unshaded(Color(1.0, 0.95, 0.7), true)
	_fc_spark.add_child(core)
	var spray := CPUParticles3D.new()
	spray.amount = maxi(4, int(28 * GameSettings.particle_density()))
	spray.lifetime = 0.35
	spray.direction = Vector3.UP
	spray.spread = 70.0
	spray.initial_velocity_min = 2.0
	spray.initial_velocity_max = 4.5
	spray.gravity = Vector3(0, -9.0, 0)
	spray.scale_amount_min = 0.5
	spray.scale_amount_max = 1.0
	var dot := SphereMesh.new()
	dot.radius = 0.03
	dot.height = 0.06
	spray.mesh = dot
	spray.material_override = _unshaded(Color(1.0, 0.8, 0.3), true)
	_fc_spark.add_child(spray)
	_fc_spark_light = OmniLight3D.new()
	_fc_spark_light.light_color = Color(1.0, 0.7, 0.3)
	_fc_spark_light.omni_range = 2.5
	_fc_spark_light.light_energy = 2.0
	_fc_spark_light.position.y = 0.4
	_fc_spark.add_child(_fc_spark_light)
	_fc_spark.visible = false
	add_child(_fc_spark)


func _flat_box(mat: StandardMaterial3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.01, 1.0)
	m.mesh = box
	m.material_override = mat
	m.visible = false
	add_child(m)
	return m


## The little Nian, loaded from the Boss model the first time it runs; a red
## box stands in if the model is missing.
func _load_nian() -> void:
	_nian_tried = true
	_nian = Node3D.new()
	add_child(_nian)
	var ps := load(NIAN_GLB) as PackedScene if ResourceLoader.exists(NIAN_GLB) else null
	var inst := ps.instantiate() as Node3D if ps != null else null
	if inst == null:
		var stand_in := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 1.0, 1.6)
		stand_in.mesh = box
		stand_in.material_override = _unshaded(FC_CRACKER_COL)
		stand_in.position.y = 0.5
		_nian.add_child(stand_in)
		return
	var bounds := _bounds(inst)
	var k := NIAN_HEIGHT / maxf(0.01, bounds.size.y)
	inst.scale = Vector3.ONE * k
	inst.position = Vector3(0, -bounds.position.y * k, -(bounds.position.z + bounds.size.z * 0.5) * k)
	_nian.add_child(inst)
	for tail_name in NIAN_TAIL_NODES:
		_nian_tail = inst.find_child(tail_name, true, false) as Node3D
		if _nian_tail != null:
			break
	_nian_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _nian_anim != null:
		for clip: String in ["HornRun", "Cower"]:
			if _nian_anim.has_animation(clip):
				_nian_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


## A model's meshes' bounds in its own space (it need not be in the tree).
static func _bounds(inst: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var x := Transform3D.IDENTITY
		var p: Node = mi
		while p != inst and p != null:
			if p is Node3D:
				x = (p as Node3D).transform * x
			p = p.get_parent()
		var b := x * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _nian_play(clip: String, speed: float) -> void:
	if _nian_anim == null or not _nian_anim.has_animation(clip):
		return
	if _nian_anim.current_animation != clip:
		_nian_anim.play(clip, 0.15)
	_nian_anim.speed_scale = speed


func _update_firecrackers(tw: Twists) -> void:
	var on := tw.kind == "firecrackers"
	_fc_lane.visible = false
	for e in _fc_edges:
		e.visible = false
	for c in _fc_chevrons:
		c.visible = false
	for c in _fc_crackers:
		c.visible = false
	_fc_cord.visible = false
	_fc_spark.visible = false
	if _nian != null:
		_nian.visible = false
	if not on:
		return
	if not _nian_tried:
		_load_nian()
	# Drawn between ticks: the synced time, run on by the time since it came in.
	if not is_equal_approx(tw.fc_time, _fc_time):
		_fc_time = tw.fc_time
		_fc_seen_at = _clock
	var t := _fc_time + minf(_clock - _fc_seen_at, 1.5 * Rules.DT)
	var from := Vector3(tw.lane_from.x, 0.0, tw.lane_from.y)
	var length := tw.lane_length()
	var dir2 := tw.lane_dir()
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	var side := Vector3(-dir.z, 0.0, dir.x)
	var look := Basis.looking_at(dir, Vector3.UP)
	var nian_s := Twists.nian_s_at(t)
	var fuse_s := Twists.fuse_s_at(t)
	var warning := t < Rules.FC_TELEGRAPH
	# The lane, ahead of the Nian: pulsing while it waits, then fading as it runs.
	var lane_w := 2.0 * Rules.FC_BUMP_RADIUS + 1.0
	var ahead := length - minf(nian_s, length)
	if ahead > 0.05:
		var mid := from + dir * (minf(nian_s, length) + ahead * 0.5) + Vector3(0, 0.03, 0)
		var a := 0.22 + 0.12 * sin(t * 14.0) if warning else 0.14
		_fc_lane_mat.albedo_color.a = a
		_fc_edge_mat.albedo_color.a = 0.95 if warning else 0.5
		_fc_lane.visible = true
		_fc_lane.global_transform = Transform3D(look.scaled_local(Vector3(lane_w, 1.0, ahead)), mid)
		for k in 2:
			var e := _fc_edges[k]
			e.visible = true
			e.global_transform = Transform3D(look.scaled_local(Vector3(0.1, 1.0, ahead)),
				mid + side * (lane_w * 0.5) * (1.0 if k == 0 else -1.0) + Vector3(0, 0.005, 0))
	if warning:
		for i in FC_CHEVRONS:
			var cs := fmod(float(i) / FC_CHEVRONS * length + t * 6.0, length)
			var chev := _fc_chevrons[i]
			chev.visible = true
			chev.global_transform = Transform3D(look, from + dir * cs + Vector3(0, 0.05, 0))
	# The little Nian: cowering at the edge while the lane shows, then off at a panicked run.
	var over := maxf(0.0, nian_s - length) / Rules.FC_RUN_SPEED
	var nian_at := from + dir * nian_s + Vector3(0, -4.9 * over * over, 0)
	if over < NIAN_FALL_TIME:
		_nian.visible = true
		_nian.global_transform = Transform3D(look, nian_at)
		if warning:
			_nian_play("Cower", 1.0)
		else:
			_nian_play("HornRun", NIAN_RUN_ANIM_SPEED)
	var tail := _nian_tail.global_position if _nian_tail != null and _nian.visible else nian_at - dir * 0.8
	tail.y = maxf(tail.y, 0.06) if over <= 0.0 else tail.y
	# The crackers it has laid that the spark has not reached yet.
	var count := mini(tw.cracker_count(), FC_MAX_CRACKERS)
	for i in count:
		var s := tw.cracker_s(i)
		if i < tw.popped or s > nian_s or s <= fuse_s:
			continue
		var c := _fc_crackers[i]
		c.visible = true
		# Lying across the string, every other one turned the other way, as on a hanging string.
		var turn := deg_to_rad(65.0 if i % 2 == 0 else 115.0)
		var b := look * Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI * 0.5)
		c.global_transform = Transform3D(b, from + dir * s + Vector3(0, 0.14, 0))
	# The cord, from the spark (or the entry edge) to the Nian's tail.
	var start := from + dir * clampf(fuse_s, 0.0, length) + Vector3(0, 0.1, 0)
	var span := tail - start
	if span.length() > 0.1 and absf(span.normalized().y) < 0.98 and fuse_s < tw.cracker_s(count - 1):
		_fc_cord.visible = true
		_fc_cord.global_transform = Transform3D(Basis.looking_at(span, Vector3.UP).scaled_local(Vector3(1, 1, span.length())),
			start + span * 0.5)
	# The fuse spark, chasing along the string.
	if fuse_s >= 0.0 and fuse_s <= tw.cracker_s(count - 1) + 0.2:
		_fc_spark.visible = true
		_fc_spark.global_position = from + dir * fuse_s + Vector3(0, 0.15, 0)
		_fc_spark_light.light_energy = 1.6 + 0.8 * sin(_clock * 50.0)


func _process(delta: float) -> void:
	_clock += delta
	var i := _live.size() - 1
	while i >= 0:
		var e: Dictionary = _live[i]
		e["age"] = float(e["age"]) + delta
		var p := clampf(float(e["age"]) / float(e["life"]), 0.0, 1.0)
		var node: Node3D = e["node"]
		match String(e["kind"]):
			"ring":
				node.scale = Vector3.ONE * maxf(0.05, float(e["radius"]) * ease(p, 0.35))
				(e["mat"] as StandardMaterial3D).albedo_color.a = float(e["alpha"]) * (1.0 - p)
			"air_ring":
				var r := maxf(0.05, float(e["radius"]) * ease(p, 0.4))
				node.global_transform = Transform3D((e["basis"] as Basis).scaled_local(Vector3(r, 1.0, r)),
					(e["from"] as Vector3) + (e["dir"] as Vector3) * 0.6 * p)
				(e["mat"] as StandardMaterial3D).albedo_color.a = float(e["alpha"]) * (1.0 - p)
			"whoosh":
				# The stroke draws out back along the dash, then its head thins away.
				var reach := float(e["length"]) * ease(minf(1.0, p * 2.5), 0.4)
				var back: Vector3 = e["dir"]
				node.scale = Vector3(1.0 - 0.7 * p, 1.0, maxf(0.01, reach))
				node.global_position = (e["from"] as Vector3) + back * (reach * 0.5 + 0.8 * p)
				(e["mat"] as StandardMaterial3D).albedo_color.a = float(e["alpha"]) * (1.0 - p * p)
			"tongue":
				var reach := float(e["length"]) * (1.0 - absf(1.0 - 2.0 * p))
				var d: Vector3 = e["dir"]
				node.scale = Vector3(1, maxf(0.01, reach), 1)
				node.position = (e["from"] as Vector3) + d * reach * 0.5
		if p >= 1.0:
			node.queue_free()
			_live.remove_at(i)
		i -= 1


func _unshaded(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
	return m
