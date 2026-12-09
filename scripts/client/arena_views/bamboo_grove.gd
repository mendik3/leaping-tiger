extends ArenaView
## Bamboo Grove look: dark green moss platform with fallen leaves, and clumps
## of tall segmented bamboo exactly where Rules.STALK_SPOTS makes them solid.
## A clump the crumbling edge has passed topples off the arena.
##
## Clumps can be chopped (BambooHazard.cuts, synced in snapshots): each cut
## cracks the stalks at a notch, leans them further from the blow, shakes the
## clump and sheds splinters and leaves; the last cut fells the stalks away
## from the blow, the leaves burst, the fallen stalks shrink away and a ring
## of cut stumps stays. All of it is read from the synced cuts, so a missed
## event or a late snapshot still ends in the right look, and the next
## Round's fresh hazard stands every clump up again.
##
## A clump felled by a dash (a "prop_wake" event) glows jade with its 斩 rune
## (AwakenMark) as it topples toward its target, and lands with a whack.

const BambooHazard := preload("res://scripts/shared/hazards/bamboo_grove.gd")

const STALKS_PER_CLUMP := 4
const STALK_THICKNESS := 0.12  ## radius of one stalk
const SEGMENT_LENGTH := 0.5
const LEAF_COUNT := 70
const TOPPLE_TIME := 1.0
const NOTCH_Y := 0.55  ## where a cut bites into each stalk, above its base
const LEAN_PER_CUT := deg_to_rad(7.0)  ## stalks lean this much further from the blow per cut
const SHAKE_TIME := 0.6
const FELL_TIME := 0.75  ## a chopped stalk falling to the ground
const LIE_TIME := 0.9    ## lying there before it shrinks away
const FADE_TIME := 0.6
const STUMP_HEIGHT := 0.32

var _clumps: Array[Node3D] = []
var _topple: Array[float] = []
## Per clump: its stalks and their resting bases, each stalk's notch and
## leaves, its stumps and moss, and how far chopping has gone.
var _stalks: Array[Array] = []
var _stalk_rest: Array[Array] = []
var _notches: Array[Array] = []
var _stalk_leaves: Array[Array] = []
var _stumps: Array[Node3D] = []
var _moss: Array[MeshInstance3D] = []
var _seen_cuts: Array[int] = []
var _hit_dir: Array[Vector2] = []  ## the latest blow's direction, from stalk_hit events
var _shake: Array[float] = []
var _felled: Array[float] = []  ## seconds since chopped down, -1 while standing
var _primed := false  ## false until the first update: a late joiner sees cuts without the fuss
## Splinters and leaves in the air: {"node", "vel", "spin", "age", "life", "leaf"}.
var _debris: Array[Dictionary] = []
var _splinter_mat: StandardMaterial3D
var _notch_mat: StandardMaterial3D
var _cut_mat: StandardMaterial3D
var _leaves: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()

var _stalk_mats: Array[StandardMaterial3D] = []
var _node_mat: StandardMaterial3D
var _leaf_mat: StandardMaterial3D
var _moss_mat: StandardMaterial3D
var _ground_leaf_mats: Array[StandardMaterial3D] = []
var _marks: Array[AwakenMark] = []
var _wake_t: Array[float] = []  ## seconds the clump keeps its jade glow
var _rings: ArenaDebris


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("2f5527")
	edge.albedo_color = Color("3b3a24")
	_rng.seed = 7041
	_stalk_mats = [_mat(Color("6f9a3a")), _mat(Color("5f8a30")), _mat(Color("7fa845"))]
	_node_mat = _mat(Color("3f5f1f"))
	_leaf_mat = _mat(Color("4f9a35"))
	_leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moss_mat = _mat(Color("22401c"))
	_splinter_mat = _mat(Color("e6d49a"))
	_notch_mat = _mat(Color("d8c486"))
	_cut_mat = _mat(Color("efe2b4"))
	_ground_leaf_mats = [_mat(Color("b5a446")), _mat(Color("8a8a3a")), _mat(Color("6f8f34")), _mat(Color("a07a38"))]
	for m in _ground_leaf_mats:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in Rules.STALK_SPOTS.size():
		_stalks.append([])
		_stalk_rest.append([])
		_notches.append([])
		_stalk_leaves.append([])
		var clump := _make_clump(i, Rules.STALK_RADII[i])
		var c: Vector2 = Rules.STALK_SPOTS[i]
		clump.position = Vector3(c.x, 0.0, c.y)
		add_child(clump)
		_clumps.append(clump)
		_topple.append(0.0)
		_seen_cuts.append(0)
		_hit_dir.append(-c.normalized() if c.length() > 0.01 else Vector2(1, 0))
		_shake.append(0.0)
		_felled.append(-1.0)
		# The rune lies on the clump's moss footprint, where it reads from
		# above; the stalks glow.
		var mark := AwakenMark.make("斩", Rules.STALK_RADII[i] * 2.2)
		add_child(mark)
		mark.attach(clump, Vector3.UP, Vector3(0, 0.07, 0))
		_marks.append(mark)
		_wake_t.append(0.0)
	_rings = ArenaDebris.new()
	add_child(_rings)
	_scatter_leaves()
	_bake_floor(top)


## Floor art: a big pale-green 竹 ("bamboo") brushed across the middle of
## the floor: dark forest earth with moss, roots snaking out from the clumps,
## fallen bamboo leaves and pebbles, darker in the shade of the clumps.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 4101
	art.worn(Color("223f1c"), 0.3, 2.2, 41)
	# Bare earth showing through the moss in worn patches.
	for i in 26:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 7.8 * sqrt(art.rng.randf())
		art.blob(p, art.rng.randf_range(0.4, 1.1), art.ink(Color("4a3a24"), art.rng.randf_range(0.18, 0.32)), 0.35,
			art.rng.randf_range(0.5, 1.0), art.rng.randf() * TAU)
	# Moss cushions.
	for i in 700:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 8.6 * sqrt(art.rng.randf())
		var c: Color = [Color("3c6a2c"), Color("2c5422"), Color("4f7c34")][art.rng.randi() % 3]
		art.blob(p, art.rng.randf_range(0.06, 0.18), art.ink(c, art.rng.randf_range(0.25, 0.45)), 0.3)
	# Roots snaking out from every clump, thinning as they go.
	var root := art.ink(Color("5a4428"), 0.42)
	for i in Rules.STALK_SPOTS.size():
		var c: Vector2 = Rules.STALK_SPOTS[i]
		for k in 6:
			var a := TAU * float(k) / 6.0 + art.rng.randf_range(-0.3, 0.3)
			var pts := PackedVector2Array()
			var p := c + Vector2.from_angle(a) * Rules.STALK_RADII[i] * 0.8
			var len := art.rng.randf_range(0.8, 1.8)
			for j in 10:
				pts.append(p)
				a += art.rng.randf_range(-0.35, 0.35)
				p += Vector2.from_angle(a) * len / 9.0
			art.stroke(pts, 0.07, 0.015, root)
	# Pebbles and fallen leaves, thickest round the clumps.
	for i in 70:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 8.4 * sqrt(art.rng.randf())
		art.stone(p, art.rng.randf_range(0.03, 0.08), art.ink(Color("8a8670"), 0.55), 0.8)
	var leaf_cols := [Color("b5a446"), Color("8a8a3a"), Color("6f8f34"), Color("a07a38"), Color("5c7a2c")]
	for i in 520:
		var p: Vector2
		if i % 2 == 0:
			var c: Vector2 = Rules.STALK_SPOTS[art.rng.randi() % Rules.STALK_SPOTS.size()]
			p = c + Vector2.from_angle(art.rng.randf() * TAU) * art.rng.randf_range(0.6, 2.2)
		else:
			p = Vector2.from_angle(art.rng.randf() * TAU) * 8.5 * sqrt(art.rng.randf())
		var col: Color = leaf_cols[art.rng.randi() % leaf_cols.size()]
		art.leaf(p, art.rng.randf_range(0.16, 0.3), art.rng.randf() * TAU, art.ink(col, art.rng.randf_range(0.35, 0.6)))
	art.glyph("竹", Vector2(0.0, 0.1), 4.4, art.ink(Color("9cc45a"), 0.4))
	art.worn(Color("4a7834"), 0.2, 0.9, 42)


func on_event(ev: Dictionary) -> void:
	var what := String(ev["t"])
	if what == "prop_wake" and String(ev.get("k", "")) == "stalk":
		var w := int(ev["i"])
		if w >= 0 and w < _wake_t.size():
			_wake_t[w] = Rules.STALK_WAKE_DELAY + 0.7
			AwakenMark.ring(self, _rings, Vector3(float(ev["x"]), 0.0, float(ev["z"])), 1.6)
		return
	if what == "stalk_land":
		_play("impact_thud", -2.0, 0.8)
		_shake_camera(0.12)
		var at := Vector3(float(ev["x"]), 0.05, float(ev["z"])) + Vector3(float(ev["dx"]), 0.0, float(ev["dz"])) * 2.0
		_rings.burst(at + Vector3(0, 0.2, 0), Vector2.ZERO, 12, AwakenMark.spark_mat(self), Vector3(0.04, 0.04, 0.04),
			Vector2(1.0, 3.0), Vector2(1.0, 2.5), Vector2(0.3, 0.6), "sphere", 1.0, 3.0, true)
		return
	if what == "stalk_whack":
		_play("hit_full", -3.0, 0.8)
		return
	if what != "stalk_hit":
		return
	var i := int(ev["i"])
	if i >= 0 and i < _hit_dir.size():
		var d := Vector2(float(ev["dx"]), float(ev["dz"]))
		if d.length_squared() > 0.0001:
			_hit_dir[i] = d.normalized()
		if bool(ev.get("returned", false)):
			_felled[i] = 0.0
			_wake_t[i] = Rules.STALK_WAKE_DELAY + 0.7


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	var bamboo := hazard as BambooHazard
	for i in _marks.size():
		_wake_t[i] = maxf(_wake_t[i] - delta, 0.0)
		_marks[i].set_power(1.0 if _wake_t[i] > 0.0 else 0.0, delta)
	for i in _clumps.size():
		var clump := _clumps[i]
		var c: Vector2 = Rules.STALK_SPOTS[i]
		_update_cuts(i, bamboo.cuts[i] if bamboo != null else 0, delta)
		var fallen := bamboo != null and bamboo.fallen_mask & (1 << i) != 0
		# A stump the crumbling edge reaches goes over the edge like a clump.
		var gone := fallen or (_felled[i] >= 0.0 and c.length() > arena_radius - 0.2)
		if not gone:
			_topple[i] = 0.0
			clump.visible = true
			clump.basis = Basis.IDENTITY
			clump.position = Vector3(c.x, 0.0, c.y)
			continue
		_topple[i] += delta
		var k := clampf(_topple[i] / TOPPLE_TIME, 0.0, 1.0)
		var out := c.normalized() if c.length() > 0.01 else Vector2(1, 0)
		# Tip outward, off the edge, and drop.
		var axis := Vector3(-out.y, 0.0, out.x).normalized()
		clump.basis = Basis(axis, -k * k * PI * 0.45)
		clump.position = Vector3(c.x, -6.0 * k * k, c.y)
		clump.visible = k < 1.0
	_update_debris(delta)
	_primed = true
	for leaf in _leaves:
		leaf.visible = Vector2(leaf.position.x, leaf.position.z).length() < arena_radius - 0.1


func _make_clump(i: int, solid_radius: float) -> Node3D:
	var clump := Node3D.new()
	# A dark moss footprint showing exactly how far the clump is solid.
	var moss := MeshInstance3D.new()
	var moss_mesh := CylinderMesh.new()
	moss_mesh.top_radius = solid_radius
	moss_mesh.bottom_radius = solid_radius
	moss_mesh.height = 0.06
	moss_mesh.radial_segments = 24
	moss_mesh.material = _moss_mat
	moss.mesh = moss_mesh
	moss.position.y = 0.03
	clump.add_child(moss)
	_moss.append(moss)
	var stumps := Node3D.new()
	stumps.visible = false
	clump.add_child(stumps)
	_stumps.append(stumps)
	var count := STALKS_PER_CLUMP if solid_radius >= 0.7 else STALKS_PER_CLUMP - 1
	var spread := solid_radius - STALK_THICKNESS - 0.05
	for s in count:
		var ang := TAU * float(s) / float(count) + _rng.randf_range(-0.4, 0.4)
		var r := spread * _rng.randf_range(0.45, 1.0)
		var base := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var height := Rules.STALK_HEIGHT * _rng.randf_range(0.75, 1.1)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(0.02, 0.08)
		var stalk := _make_stalk(i, base, height, lean)
		clump.add_child(stalk)
		_stalks[i].append(stalk)
		_stalk_rest[i].append(stalk.basis)
		stumps.add_child(_make_stump(base, STALK_THICKNESS))
	return clump


## A cut stump: a short stalk with a pale, freshly cut top.
func _make_stump(base: Vector3, thick: float) -> Node3D:
	var stump := Node3D.new()
	stump.position = base
	var h := STUMP_HEIGHT * _rng.randf_range(0.8, 1.2)
	var body := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = thick * 0.95
	mesh.bottom_radius = thick
	mesh.height = h
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.material = _stalk_mats[0]
	body.mesh = mesh
	body.position.y = h * 0.5
	stump.add_child(body)
	var top := MeshInstance3D.new()
	var cap := CylinderMesh.new()
	cap.top_radius = thick * 0.9
	cap.bottom_radius = thick * 0.95
	cap.height = 0.03
	cap.radial_segments = 10
	cap.rings = 1
	cap.material = _cut_mat
	top.mesh = cap
	# Cut on a slant, the way a blade leaves it.
	top.position.y = h
	top.rotation = Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))
	stump.add_child(top)
	return stump


func _make_stalk(clump: int, base: Vector3, height: float, lean: Vector3) -> Node3D:
	var stalk := Node3D.new()
	stalk.position = base
	var up := (Vector3.UP + lean).normalized()
	stalk.basis = Basis(Vector3.UP.cross(up).normalized(), Vector3.UP.angle_to(up)) if lean.length() > 0.001 else Basis.IDENTITY
	var mat: StandardMaterial3D = _stalk_mats[_rng.randi_range(0, _stalk_mats.size() - 1)]
	var segments := maxi(2, roundi(height / SEGMENT_LENGTH))
	var seg_len := height / float(segments)
	for k in segments:
		var thick := STALK_THICKNESS * lerpf(1.0, 0.75, float(k) / float(segments))
		var seg := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = thick * 0.95
		mesh.bottom_radius = thick
		mesh.height = seg_len * 0.94
		mesh.radial_segments = 10
		mesh.rings = 1
		mesh.material = mat
		seg.mesh = mesh
		seg.position.y = seg_len * (float(k) + 0.5)
		stalk.add_child(seg)
		# The ring where two segments join.
		var node := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = thick * 1.15
		ring.bottom_radius = thick * 1.15
		ring.height = 0.05
		ring.radial_segments = 10
		ring.rings = 1
		ring.material = _node_mat
		node.mesh = ring
		node.position.y = seg_len * float(k + 1)
		stalk.add_child(node)
		# Leaf sprigs on the upper joints.
		if k >= segments - 3 and k < segments:
			for l in 2:
				var leaf := _make_leaf(seg_len * float(k + 1), _rng.randf() * TAU)
				stalk.add_child(leaf)
				_stalk_leaves[clump].append(leaf)
	# The notch a cut leaves: hidden until the first cut, deeper with each.
	var notch := MeshInstance3D.new()
	var band := CylinderMesh.new()
	band.top_radius = STALK_THICKNESS * 1.12
	band.bottom_radius = STALK_THICKNESS * 1.12
	band.height = 0.07
	band.radial_segments = 10
	band.rings = 1
	band.material = _notch_mat
	notch.mesh = band
	notch.position.y = NOTCH_Y
	notch.visible = false
	stalk.add_child(notch)
	_notches[clump].append(notch)
	return stalk


# --- chopping ---------------------------------------------------------------

## Brings clump i's look in line with its synced cuts: a new cut shakes and
## splinters it, the last one fells it, and a fresh Round (cuts back to 0)
## stands it up again.
func _update_cuts(i: int, cuts: int, delta: float) -> void:
	var seen := _seen_cuts[i]
	_seen_cuts[i] = cuts
	if cuts < seen:
		_stand_up(i)
	elif cuts > seen and _primed:
		_shake[i] = 1.0
		_splinter(i, 10 + 6 * (cuts - seen))
		_shed_leaves(i, mini(cuts, Rules.STALK_HITS - 1))
		if cuts >= Rules.STALK_HITS:
			_felled[i] = 0.0
			_shed_leaves(i, Rules.STALK_HITS)
			_splinter(i, 18)
			_stumps[i].visible = true
			_moss[i].visible = false
	elif cuts > seen:
		# Joined late: no fuss, just the state.
		_shed_leaves(i, mini(cuts, Rules.STALK_HITS), false)
		if cuts >= Rules.STALK_HITS:
			_felled[i] = FELL_TIME + LIE_TIME + FADE_TIME
			_stumps[i].visible = true
			_moss[i].visible = false
	_shake[i] = maxf(_shake[i] - delta / SHAKE_TIME, 0.0)
	var stage := mini(cuts, Rules.STALK_HITS - 1)
	for n: MeshInstance3D in _notches[i]:
		n.visible = stage > 0
		n.scale = Vector3(1.0, 1.0 + 1.4 * float(maxi(stage - 1, 0)), 1.0)
	var d := _hit_dir[i]
	var axis := Vector3.UP.cross(Vector3(d.x, 0.0, d.y)).normalized()
	var stalks: Array = _stalks[i]
	var rest: Array = _stalk_rest[i]
	if _felled[i] < 0.0:
		var wobble := sin(_shake[i] * 26.0) * 0.12 * _shake[i]
		var lean := LEAN_PER_CUT * float(stage) + wobble
		for s in stalks.size():
			var stalk: Node3D = stalks[s]
			stalk.basis = Basis(axis, lean * (1.0 + 0.15 * float(s % 3))) * (rest[s] as Basis)
		return
	# Felled: over they go, away from the blow, then they lie and shrink away.
	_felled[i] += delta
	var t := _felled[i]
	for s in stalks.size():
		var stalk: Node3D = stalks[s]
		# Each stalk falls a beat after the last, and a little off the line.
		var k := clampf((t - 0.05 * float(s)) / FELL_TIME, 0.0, 1.0)
		var fan := Basis(Vector3.UP, (float(s) - float(stalks.size() - 1) * 0.5) * 0.35)
		var ang := LEAN_PER_CUT * 2.0 + (deg_to_rad(86.0) - LEAN_PER_CUT * 2.0) * k * k
		# A small bounce as it lands.
		if k >= 1.0:
			ang -= 0.06 * maxf(0.0, sin((t - FELL_TIME) * 14.0)) * exp(-(t - FELL_TIME) * 6.0)
		stalk.basis = Basis(fan * axis, ang) * (rest[s] as Basis)
		var fade := clampf((t - FELL_TIME - LIE_TIME) / FADE_TIME, 0.0, 1.0)
		stalk.scale = Vector3.ONE * maxf(1.0 - fade * fade, 0.001)
		stalk.visible = fade < 1.0


## Back to an uncut clump (a new Round).
func _stand_up(i: int) -> void:
	_felled[i] = -1.0
	_shake[i] = 0.0
	_stumps[i].visible = false
	_moss[i].visible = true
	var rest: Array = _stalk_rest[i]
	for s in _stalks[i].size():
		var stalk: Node3D = _stalks[i][s]
		stalk.visible = true
		stalk.scale = Vector3.ONE
		stalk.basis = rest[s] as Basis
	for leaf: MeshInstance3D in _stalk_leaves[i]:
		leaf.visible = true


## Drops the leaves a clump with this many cuts has lost: a third more per
## cut, all of them once it is chopped. With fly, they flutter down.
func _shed_leaves(i: int, cuts: int, fly := true) -> void:
	var leaves: Array = _stalk_leaves[i]
	for j in leaves.size():
		var leaf: MeshInstance3D = leaves[j]
		if not leaf.visible or j % Rules.STALK_HITS >= cuts:
			continue
		leaf.visible = false
		if fly:
			var p := to_local(leaf.global_position)
			var drift := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.5, 2.0), _rng.randf_range(-1.0, 1.0))
			_spawn(_leaf_mat, Vector3(0.12, 0.5, 0.01), p, drift, true, _rng.randf_range(1.4, 2.2))


## Pale splinters bursting from the notches, mostly the way the blow went.
func _splinter(i: int, count: int) -> void:
	var c: Vector2 = Rules.STALK_SPOTS[i]
	var d := _hit_dir[i]
	var stalks: Array = _stalks[i]
	for k in count:
		var stalk: Node3D = stalks[k % stalks.size()]
		var at := Vector3(c.x, 0.0, c.y) + stalk.position + Vector3(0.0, NOTCH_Y, 0.0)
		var side := Vector2(-d.y, d.x) * _rng.randf_range(-1.2, 1.2)
		var v := Vector3(d.x + side.x, 0.0, d.y + side.y) * _rng.randf_range(2.0, 4.5)
		v.y = _rng.randf_range(1.5, 4.0)
		var size := Vector3(0.03, _rng.randf_range(0.12, 0.28), 0.03)
		_spawn(_splinter_mat, size, at, v, false, _rng.randf_range(0.7, 1.1))


func _spawn(mat: Material, size: Vector3, at: Vector3, vel: Vector3, leaf: bool, life: float) -> void:
	var m := MeshInstance3D.new()
	if leaf:
		var prism := PrismMesh.new()
		prism.size = size
		prism.material = mat
		m.mesh = prism
	else:
		var box := BoxMesh.new()
		box.size = size
		box.material = mat
		m.mesh = box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	m.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
	add_child(m)
	var spin := Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9))
	_debris.append({"node": m, "vel": vel, "spin": spin * (0.4 if leaf else 1.0), "age": 0.0, "life": life, "leaf": leaf})


## Splinters arc and land; leaves flutter down slowly, swaying.
func _update_debris(delta: float) -> void:
	for k in range(_debris.size() - 1, -1, -1):
		var e: Dictionary = _debris[k]
		var m: MeshInstance3D = e["node"]
		e["age"] = float(e["age"]) + delta
		var age := float(e["age"])
		var life := float(e["life"])
		if age >= life:
			m.queue_free()
			_debris.remove_at(k)
			continue
		var v: Vector3 = e["vel"]
		if bool(e["leaf"]):
			v.y = maxf(v.y - 4.0 * delta, -0.9)
			v.x = lerpf(v.x, sin(age * 5.0 + float(k)) * 0.8, delta * 2.0)
			v.z = lerpf(v.z, cos(age * 4.0 + float(k)) * 0.8, delta * 2.0)
		else:
			v.y -= 14.0 * delta
		var p := m.position + v * delta
		if p.y < 0.02:
			p.y = 0.02
			v = Vector3.ZERO
			e["spin"] = Vector3.ZERO
		e["vel"] = v
		m.position = p
		m.rotation += (e["spin"] as Vector3) * delta
		var fade := clampf((age - life * 0.7) / (life * 0.3), 0.0, 1.0)
		m.scale = Vector3.ONE * maxf(1.0 - fade, 0.001)


func _make_leaf(y: float, yaw: float) -> MeshInstance3D:
	var leaf := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.14, 0.62, 0.01)
	mesh.material = _leaf_mat
	leaf.mesh = mesh
	# Hang the long thin blade outward and slightly down from the joint.
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(_rng.randf_range(100.0, 130.0)))
	leaf.basis = b
	leaf.position = Vector3(0.0, y, 0.0) + b * Vector3(0.0, 0.31, 0.0)
	return leaf


func _scatter_leaves() -> void:
	var placed := 0
	var tries := 0
	while placed < LEAF_COUNT and tries < LEAF_COUNT * 10:
		tries += 1
		var r := sqrt(_rng.randf()) * (Rules.ARENA_RADIUS - 0.4)
		var ang := _rng.randf() * TAU
		var p := Vector2(cos(ang), sin(ang)) * r
		var on_moss := false
		for i in Rules.STALK_SPOTS.size():
			if p.distance_to(Rules.STALK_SPOTS[i]) < Rules.STALK_RADII[i]:
				on_moss = true
		if on_moss:
			continue
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(_rng.randf_range(0.12, 0.2), 0.01, _rng.randf_range(0.35, 0.55))
		mesh.material = _ground_leaf_mats[_rng.randi_range(0, _ground_leaf_mats.size() - 1)]
		leaf.mesh = mesh
		leaf.position = Vector3(p.x, 0.02, p.y)
		leaf.rotation.y = _rng.randf() * TAU
		add_child(leaf)
		_leaves.append(leaf)
		placed += 1


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


## Backdrop: the deepest green of the valley, thick with mist.
func backdrop_palette() -> Dictionary:
	return {
		"haze": Color("7f8f70"),
		"deep": Color("17261b"),
		"mist": Color("e2e9d4"),
		"mist_shade": Color("8e9e82"),
		"canopy": Color("3f7a3a"),
		"bamboo": Color("6f9a3e"),
		"rock_top": Color("3f6a33"),
	}


## Backdrop props: crags crowded with tall bamboo, close below the arena.
func build_backdrop(bd: Backdrop) -> void:
	var spots: Array[Vector4] = [Vector4(-30, -16, -34, 3.6), Vector4(34, -18, -32, 4.0),
		Vector4(-48, -22, 2, 3.2), Vector4(46, -21, -4, 3.0)]
	for spot in spots:
		var top := bd.crag(Vector3(spot.x, spot.y, spot.z), spot.w)
		bd.bamboo(top, Vector3.ZERO, 12, 7.0, spot.w * 0.75)
