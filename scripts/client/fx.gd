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
## Earthquake: cracks in the floor drawn like ink-brush strokes, laid out
## afresh for every quake (look only, so the client's own randomness). Each is
## {"pts": PackedVector2Array, "w": width at its root, "from": how far into
## the rumble (0..1) it starts to run}. Branches fork off the main cracks.
var arena_radius: float = Rules.ARENA_RADIUS  ## set by the client with each Round's arena
var floor_parent: Node3D = null  ## ArenaView.floor_node(): the cracks ride on it, lurching and leaning with the floor
var _cracks: Array = []
var _crack_mesh: ImmediateMesh
var _crack_node: MeshInstance3D
var _quake_seen: float = INF
var _crack_fade: float = 0.0       ## 1 while the quake runs, falling to 0 after it
var _crack_grow: float = 0.0
var _crack_open: float = 0.0       ## how wide the jolts are pulling the cracks right now
var _look_rng := RandomNumberGenerator.new()
const QUAKE_CRACKS := 7
## Hot Bao, placeholder look until the bun's model and effects come: a white
## sphere over the holder's head that falls in during the warning, swells and
## reddens as the fuse burns, and shakes in the panic; little spheres circle a
## Stunned Fighter's head.
const BAO_DROP_HEIGHT := 9.0
var _bao: MeshInstance3D
var _bao_mat: StandardMaterial3D
var _dizzy: Array[MeshInstance3D] = []
const CRACK_INK := Color(0.09, 0.06, 0.05, 0.94)   ## the brush's ink
const CRACK_LIP := Color(0.97, 0.91, 0.79, 0.3)     ## the pale broken edge beside it
const CRACK_Y := 0.035   ## above the sand, ice and lava-crack layers of the Arena floors
const CRACK_CHIP := Color(0.55, 0.47, 0.38)         ## bits of floor thrown up by a jolt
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
	_bao = MeshInstance3D.new()
	var bun := SphereMesh.new()
	bun.radius = 0.32
	bun.height = 0.5
	_bao.mesh = bun
	_bao_mat = StandardMaterial3D.new()
	_bao_mat.albedo_color = Color("fbf6ea")
	_bao_mat.roughness = 0.35
	_bao.material_override = _bao_mat
	_bao.visible = false
	add_child(_bao)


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


## Hot Bao (placeholder): the bun over its holder's head (holder: the
## holder's view, or null), and dizzy spheres over each Stunned Fighter
## (stunned: views of the Fighters Stunned now).
func update_bao(tw: Twists, holder: Node3D, stunned: Array) -> void:
	var on := holder != null and tw.bao_holding(tw.bao_holder) and holder.visible
	_bao.visible = on
	if on:
		var head := float(holder.get_meta("head_top", 1.8)) + 0.3
		var fall := 0.0
		if tw.bao_phase == Twists.BaoPhase.WARN:
			var k := clampf(tw.bao_wait / Rules.BAO_WARN, 0.0, 1.0)
			fall = BAO_DROP_HEIGHT * k * k
		var burn := tw.bao_progress()
		var shake := Vector3.ZERO
		if tw.bao_panic():
			shake = Vector3(sin(_clock * 47.0), 0.0, cos(_clock * 53.0)) * 0.06
		_bao.global_position = holder.global_position + Vector3(0, head + fall + 0.05 * sin(_clock * 6.0), 0) + shake
		_bao.scale = Vector3.ONE * lerpf(1.0, 1.45, burn)
		_bao_mat.albedo_color = Color("fbf6ea").lerp(Color("ff5a4a"), burn * burn)
	while _dizzy.size() < stunned.size() * 3:
		var dot := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.08
		ball.height = 0.16
		dot.mesh = ball
		dot.material_override = _unshaded(Color("ffe08a"), true)
		add_child(dot)
		_dizzy.append(dot)
	for i in _dizzy.size():
		var v: Node3D = stunned[i / 3] if i / 3 < stunned.size() else null
		_dizzy[i].visible = v != null and v.visible
		if _dizzy[i].visible:
			var ang := _clock * 5.0 + TAU * float(i % 3) / 3.0
			_dizzy[i].global_position = v.global_position \
				+ Vector3(cos(ang) * 0.45, float(v.get_meta("head_top", 1.8)) + 0.25, sin(ang) * 0.45)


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


## Earthquake: ink-brush cracks race out across the floor during the rumble,
## gape a little wider with every jolt, and fade once it stops.
func _update_quake(tw: Twists) -> void:
	var on := tw.kind == "quake"
	if on and tw.quake_time < _quake_seen:
		_lay_cracks()
	_quake_seen = tw.quake_time if on else INF
	if _crack_node != null and not is_instance_valid(_crack_node):
		_crack_node = null  # went with the last Round's Arena
	if _crack_node == null:
		return
	if on:
		_crack_fade = 1.0
		_crack_grow = clampf(tw.quake_time / Rules.QUAKE_WARN, 0.0, 1.0)
		_crack_open = tw.quake_strength()
	else:
		_crack_fade = maxf(0.0, _crack_fade - get_process_delta_time() / 0.6)
		_crack_open = 0.0
	_crack_node.visible = _crack_fade > 0.0
	if _crack_node.visible:
		_draw_cracks()


func _lay_cracks() -> void:
	if _crack_node != null and not is_instance_valid(_crack_node):
		_crack_node = null
	if _crack_node == null:
		_crack_mesh = ImmediateMesh.new()
		_crack_node = MeshInstance3D.new()
		_crack_node.mesh = _crack_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_crack_node.material_override = mat
		_crack_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host: Node3D = floor_parent if floor_parent != null and is_instance_valid(floor_parent) else self
	if _crack_node.get_parent() != host:
		if _crack_node.get_parent() != null:
			_crack_node.get_parent().remove_child(_crack_node)
		host.add_child(_crack_node)
	_look_rng.randomize()
	_cracks.clear()
	for i in QUAKE_CRACKS:
		# Spread round the Arena, rooted towards the middle, running outward.
		var root_ang := TAU * (i + _look_rng.randf_range(-0.3, 0.3)) / QUAKE_CRACKS
		var root := Vector2.from_angle(root_ang) * arena_radius * _look_rng.randf_range(0.1, 0.45)
		var heading := root_ang + _look_rng.randf_range(-0.7, 0.7)
		var main := _crack_line(root, heading, _look_rng.randi_range(6, 9), 0.55)
		_cracks.append({"pts": main, "w": _look_rng.randf_range(0.18, 0.26), "from": _look_rng.randf_range(0.0, 0.25)})
		# One or two forks off its middle, thinner, starting once the crack reaches them.
		for k in _look_rng.randi_range(1, 2):
			var at := _look_rng.randi_range(2, main.size() - 3)
			var u := float(at) / float(main.size() - 1)
			var dir := (main[at + 1] - main[at]).angle() + _look_rng.randf_range(0.5, 1.0) * (1.0 if k == 0 else -1.0)
			_cracks.append({"pts": _crack_line(main[at], dir, _look_rng.randi_range(3, 5), 0.4),
				"w": _look_rng.randf_range(0.08, 0.12), "from": 0.25 + 0.6 * u})


## A jagged line from p heading roughly `heading`, `count` points, each step
## about `step` m; kept on the Arena.
func _crack_line(p: Vector2, heading: float, count: int, step: float) -> PackedVector2Array:
	var pts := PackedVector2Array([p])
	for k in count - 1:
		# Mostly small wanders, now and then a sharp zig.
		heading += _look_rng.randf_range(-0.35, 0.35) + (_look_rng.randf_range(-0.9, 0.9) if _look_rng.randf() < 0.3 else 0.0)
		var q := pts[-1] + Vector2.from_angle(heading) * step * _look_rng.randf_range(0.6, 1.3)
		if q.length() > arena_radius - 0.3:
			break
		pts.append(q)
	if pts.size() < 2:
		pts.append(p + Vector2.from_angle(heading) * 0.2)
	return pts


func _draw_cracks() -> void:
	_crack_mesh.clear_surfaces()
	if _crack_grow <= 0.0:
		return  # nothing has run yet (an empty surface is an error)
	_crack_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# One invisible triangle, so the surface is never empty while the first
	# cracks are still to start.
	for k in 3:
		_crack_mesh.surface_set_color(Color(0, 0, 0, 0))
		_crack_mesh.surface_add_vertex(Vector3(0.0, -1.0, 0.001 * k))
	var lip := Color(CRACK_LIP, CRACK_LIP.a * _crack_fade)
	var ink := Color(CRACK_INK, CRACK_INK.a * _crack_fade)
	# The pale broken edge first, a little wider and set off towards the
	# camera, then the ink on top: it reads as a fissure, not a painted line.
	for c: Dictionary in _cracks:
		_stroke(c, 1.5, Vector2(0.0, 0.03), CRACK_Y, lip)
	for c: Dictionary in _cracks:
		_stroke(c, 1.0, Vector2.ZERO, CRACK_Y + 0.004, ink)
	_crack_mesh.surface_end()


## One crack as a brush stroke: widest at its root, tapering to a sharp tip,
## swelling and thinning a little along the way like a loaded brush; only as
## far as it has run so far.
func _stroke(c: Dictionary, wide: float, shift: Vector2, y: float, col: Color) -> void:
	var pts: PackedVector2Array = c["pts"]
	var from := float(c["from"])
	var run := clampf((_crack_grow - from) / maxf(0.001, 1.0 - from), 0.0, 1.0)
	if run <= 0.0:
		return
	var total := 0.0
	for k in pts.size() - 1:
		total += pts[k].distance_to(pts[k + 1])
	var reach := total * run
	var width := float(c["w"]) * wide * (1.0 + 0.45 * _crack_open)
	var along := 0.0
	var left: Array[Vector2] = []
	var right: Array[Vector2] = []
	for k in pts.size():
		var p := pts[k]
		if k > 0:
			var seg := pts[k - 1].distance_to(p)
			if along + seg > reach:
				p = pts[k - 1].lerp(p, (reach - along) / maxf(seg, 0.001))
				along = reach
			else:
				along += seg
		var dir := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var u := along / maxf(total, 0.001)
		var w := width * pow(1.0 - u, 0.7) * (0.8 + 0.2 * sin(float(k) * 2.3 + float(c["w"]) * 50.0))
		if along >= reach:
			w = 0.0  # the running tip comes to a point
		var side := Vector2(-dir.y, dir.x) * w * 0.5
		left.append(p + side + shift)
		right.append(p - side + shift)
		if along >= reach:
			break
	for k in left.size() - 1:
		var a := Vector3(left[k].x, y, left[k].y)
		var b := Vector3(right[k].x, y, right[k].y)
		var a2 := Vector3(left[k + 1].x, y, left[k + 1].y)
		var b2 := Vector3(right[k + 1].x, y, right[k + 1].y)
		for v: Vector3 in [a, b, a2, b, b2, a2]:
			_crack_mesh.surface_set_color(col)
			_crack_mesh.surface_add_vertex(v)


## A jolt throws up chips of floor along the cracks.
func crack_chips() -> void:
	if _cracks.is_empty() or _crack_node == null or not is_instance_valid(_crack_node) or not _crack_node.visible:
		return
	for i in 4:
		var c: Dictionary = _cracks[_look_rng.randi_range(0, _cracks.size() - 1)]
		var pts: PackedVector2Array = c["pts"]
		var at := pts[_look_rng.randi_range(0, pts.size() - 1)]
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = maxi(1, int(5 * GameSettings.particle_density()))
		p.lifetime = 0.5
		p.direction = Vector3.UP
		p.spread = 30.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 3.5
		p.gravity = Vector3(0, -14, 0)
		p.angular_velocity_min = -400.0
		p.angular_velocity_max = 400.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.3
		var chip := BoxMesh.new()
		chip.size = Vector3(0.09, 0.05, 0.07)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = CRACK_CHIP
		chip.material = mat
		p.mesh = chip
		p.position = _crack_node.global_transform * Vector3(at.x, 0.05, at.y)
		add_child(p)
		p.emitting = true
		_live.append({"node": p, "age": 0.0, "life": 1.0, "kind": "sparks"})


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
