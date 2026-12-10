extends ArenaView
## The Bamboo Grove shrine, the Giant Boar's arena in Boss Rush (ADR 0013):
## a wide round courtyard of old mossy paving stones in a bamboo forest, a
## pale kerb round its rim and a worn ring trampled into it where the fights
## go round, a carved medallion at its heart. Cut-bamboo Stumps stand where
## Rules.STUMP_SPOTS makes them solid, each a bundle of thick culms cut on a
## slant (their pale cut tops read from the camera), bound with a straw rope
## and paper streamers; a dark moss footprint shows exactly how far each is
## solid. Beyond the rim: stone lanterns on rock ledges round the back, a red
## shrine gate behind the far edge, tall bamboo walls framing it all, warm
## shafts of light through the canopy, mist below and leaves drifting down.
##
## A stump the boar crashes into (GroveShrine.crashes, synced in snapshots)
## shakes and sheds splinters, leans and cracks further with each crash, and
## on the last splinters to jagged stubs and a scatter of shards. All of it is
## read from the synced crashes, so a late snapshot still ends in the right
## look, and the next Round's fresh hazard stands every stump up again.
##
## Readability first: the floor stays a mid, low-contrast grey-green so the
## fighters, the boar (and its shadow), its cinnabar lane and the stumps'
## pale tops stand out; nothing rises above the floor inside the rim, and
## the tall scenery stands only behind and beside the arena, never between
## the camera and it.

const ShrineHazard := preload("res://scripts/shared/hazards/grove_shrine.gd")

## The floor art covers this many metres (FloorArt.SPAN is sized for the
## usual arena); every painted coordinate is scaled by K to fit.
const ART_SPAN := 32.0
const K := FloorArt.SPAN / ART_SPAN
const CULMS := 7
const CULM_RADIUS := 0.2
const SHAKE_TIME := 0.5
const FALLING_LEAVES := 46
const LEAF_TOP := 9.0
## Stone lanterns on the rim's back half (angles in degrees, +z toward the camera).
const LANTERN_ANGLES: Array[float] = [196.0, 234.0, 270.0, 306.0, 344.0]
const LANTERN_RIM := 16.1

var _radius := 15.0
var _stumps: Array[Node3D] = []
var _culms: Array[Array] = []        ## per stump: its culm nodes
var _culm_h: Array[Array] = []       ## per stump: each culm's full height
var _ropes: Array[Node3D] = []
var _footprints: Array[MeshInstance3D] = []
var _seen: Array[int] = []           ## crashes each stump is drawn with
var _shake_t: Array[float] = []
var _lean_dir: Array[Vector2] = []
var _shards: Array[Node3D] = []      ## per stump: its splinter pile, shown as it breaks
var _primed := false
var _kerb: Node3D
var _falling: Array[Dictionary] = []  ## {"node", "speed", "sway", "phase", "spin"}
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _debris: Array[Dictionary] = []

var _culm_mats: Array[StandardMaterial3D] = []
var _node_mat: StandardMaterial3D
var _cut_mat: StandardMaterial3D
var _inner_mat: StandardMaterial3D
var _rope_mat: StandardMaterial3D
var _paper_mat: StandardMaterial3D
var _moss_mat: StandardMaterial3D
var _earth_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _stone_dark: StandardMaterial3D
var _splinter_mat: StandardMaterial3D
var _leaf_mats: Array[StandardMaterial3D] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_radius = float(Rules.boss_of_arena("grove_shrine").get("radius", 15.0))
	top.albedo_color = Color("5d6551")
	top.roughness = 0.95
	edge.albedo_color = Color("4b4a3d")
	edge.roughness = 0.9
	_rng.seed = 15031
	_culm_mats = [_mat(Color("6f8a3c")), _mat(Color("7c9446")), _mat(Color("8a8f45")), _mat(Color("5d7a36"))]
	_node_mat = _mat(Color("44572a"))
	_cut_mat = _mat(Color("f2e7bf"))
	_cut_mat.roughness = 0.7
	_inner_mat = _mat(Color("b59a5c"))
	_rope_mat = _mat(Color("d6bf7a"))
	_paper_mat = _mat(Color("fbf7ea"))
	_paper_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moss_mat = _mat(Color("2d4524"))
	_earth_mat = _mat(Color("4a3d2c"))
	_stone_mat = _mat(Color("a7a593"))
	_stone_dark = _mat(Color("6c6a5b"))
	_splinter_mat = _mat(Color("e6d49a"))
	for c: Color in [Color("9aa64a"), Color("c0a64c"), Color("7f9a3c"), Color("b98a3e")]:
		var m := _mat(c)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_leaf_mats.append(m)
	for i in Rules.STUMP_SPOTS.size():
		_make_stump(i)
	_make_kerb()
	_make_lanterns()
	_make_falling_leaves()
	_bake_floor(top)


# --- The stumps -------------------------------------------------------------------

func _make_stump(i: int) -> void:
	var c: Vector2 = Rules.STUMP_SPOTS[i]
	var root := Node3D.new()
	root.position = Vector3(c.x, 0.0, c.y)
	add_child(root)
	_stumps.append(root)
	# The moss footprint: exactly as far as the stump is solid.
	var foot := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = Rules.STUMP_RADIUS
	disc.bottom_radius = Rules.STUMP_RADIUS + 0.05
	disc.height = 0.05
	disc.radial_segments = 28
	disc.rings = 1
	foot.mesh = disc
	foot.material_override = _moss_mat
	foot.position.y = 0.025
	root.add_child(foot)
	_footprints.append(foot)
	var body := Node3D.new()
	root.add_child(body)
	var culms: Array = []
	var heights: Array = []
	# Thick culms packed in a bundle: one in the middle, the rest round it.
	for k in CULMS:
		var at := Vector2.ZERO
		if k > 0:
			at = Vector2.from_angle(TAU * float(k - 1) / float(CULMS - 1) + _rng.randf_range(-0.2, 0.2)) \
				* (Rules.STUMP_RADIUS - CULM_RADIUS - 0.12)
		var h := Rules.STUMP_HEIGHT * (1.0 if k == 0 else _rng.randf_range(0.62, 0.92))
		var culm := _make_culm(at, h, CULM_RADIUS * _rng.randf_range(0.9, 1.1))
		body.add_child(culm)
		culms.append(culm)
		heights.append(h)
	_culms.append(culms)
	_culm_h.append(heights)
	# A straw rope round the bundle, with paper streamers: the stumps of a shrine.
	var rope := Node3D.new()
	rope.position.y = Rules.STUMP_HEIGHT * 0.42
	body.add_child(rope)
	var band := MeshInstance3D.new()
	band.mesh = ModelKit.torus(Rules.STUMP_RADIUS - 0.08, Rules.STUMP_RADIUS + 0.02)
	band.material_override = _rope_mat
	rope.add_child(band)
	for s in 3:
		var a := TAU * float(s) / 3.0 + 0.4
		var shide := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.13, 0.32)
		shide.mesh = q
		shide.material_override = _paper_mat
		var out := Vector3(cos(a), 0.0, sin(a))
		shide.position = out * (Rules.STUMP_RADIUS + 0.03) + Vector3(0, -0.17, 0)
		shide.basis = Basis.looking_at(out, Vector3.UP) * Basis(Vector3.FORWARD, 0.18)
		rope.add_child(shide)
	_ropes.append(rope)
	# The splinter pile it leaves once broken, hidden until it breaks.
	var shards := Node3D.new()
	shards.visible = false
	root.add_child(shards)
	for s in 9:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.3, Rules.STUMP_RADIUS + 0.6)
		var sh := MeshInstance3D.new()
		sh.mesh = ModelKit.box(Vector3(0.07, 0.05, _rng.randf_range(0.3, 0.7)))
		sh.material_override = _splinter_mat if s % 3 != 0 else _culm_mats[s % _culm_mats.size()]
		sh.position = Vector3(cos(a) * d, 0.04, sin(a) * d)
		sh.rotation = Vector3(0.0, _rng.randf() * TAU, _rng.randf_range(-0.2, 0.2))
		shards.add_child(sh)
	_shards.append(shards)
	_seen.append(0)
	_shake_t.append(0.0)
	_lean_dir.append(c.normalized())


## One thick culm h tall at (x, z) in the bundle: segments with darker node
## rings, cut on a slant with a pale ring of a top.
func _make_culm(at: Vector2, h: float, r: float) -> Node3D:
	var culm := Node3D.new()
	culm.position = Vector3(at.x, 0.0, at.y)
	culm.set_meta("h", h)
	var mat: StandardMaterial3D = _culm_mats[_rng.randi_range(0, _culm_mats.size() - 1)]
	var stem := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r * 0.97
	cyl.bottom_radius = r * 1.05
	cyl.height = 1.0
	cyl.radial_segments = 12
	cyl.rings = 1
	stem.mesh = cyl
	stem.material_override = mat
	stem.name = "Stem"
	stem.scale = Vector3(1.0, h, 1.0)
	stem.position.y = h * 0.5
	culm.add_child(stem)
	var node_y := 0.32
	while node_y < h - 0.08:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = r * 1.1
		rm.bottom_radius = r * 1.1
		rm.height = 0.045
		rm.radial_segments = 12
		rm.rings = 1
		ring.mesh = rm
		ring.material_override = _node_mat
		ring.position.y = node_y
		ring.name = "Node"
		culm.add_child(ring)
		node_y += _rng.randf_range(0.34, 0.42)
	# The cut: a pale face on a slant, with the hollow showing as a darker heart.
	var top := Node3D.new()
	top.name = "Top"
	top.position.y = h
	top.rotation = Vector3(_rng.randf_range(-0.42, 0.42), 0.0, _rng.randf_range(-0.42, 0.42))
	top.set_meta("tilt", top.rotation.x)
	culm.add_child(top)
	var face := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = r * 0.98
	fm.bottom_radius = r * 0.98
	fm.height = 0.03
	fm.radial_segments = 12
	fm.rings = 1
	face.mesh = fm
	face.material_override = _cut_mat
	top.add_child(face)
	var heart := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = r * 0.62
	hm.bottom_radius = r * 0.62
	hm.height = 0.035
	hm.radial_segments = 10
	hm.rings = 1
	heart.mesh = hm
	heart.material_override = _inner_mat
	heart.position.y = 0.004
	top.add_child(heart)
	return culm


## Brings stump i's look in line with its synced crashes: each new crash
## shakes it and sheds splinters; the more it has taken, the further it leans
## and the more of its culms are snapped short; splintered, only jagged stubs
## and a pile of shards remain.
func _update_stump(i: int, crashes: int, delta: float) -> void:
	if crashes != _seen[i]:
		if crashes > _seen[i] and _primed:
			_shake_t[i] = SHAKE_TIME
			_burst(i, 6 + 4 * crashes)
		_seen[i] = crashes
		_shape_stump(i, crashes)
	var body := _stumps[i].get_child(1) as Node3D
	var lean := _lean_amount(crashes)
	var wob := 0.0
	if _shake_t[i] > 0.0:
		_shake_t[i] = maxf(0.0, _shake_t[i] - delta)
		var k := _shake_t[i] / SHAKE_TIME
		wob = sin(k * 38.0) * 0.12 * k
	var d := _lean_dir[i]
	var axis := Vector3(d.y, 0.0, -d.x)
	body.basis = Basis(axis, lean + wob) if axis.length_squared() > 0.0001 else Basis.IDENTITY


func _lean_amount(crashes: int) -> float:
	if crashes >= Rules.STUMP_CRASHES:
		return 0.0  # splintered: stubs stand straight
	return 0.075 * float(crashes)


func _shape_stump(i: int, crashes: int) -> void:
	var split := crashes >= Rules.STUMP_CRASHES
	var culms: Array = _culms[i]
	for k in culms.size():
		var culm := culms[k] as Node3D
		var full := float(_culm_h[i][k])
		var h := full
		if split:
			h = full * (0.18 + 0.14 * float((k * 7 + i) % 3))
		elif crashes >= 2 and k % 3 == 1:
			h = full * 0.55  # snapped short
		elif crashes >= 1 and k == 2:
			h = full * 0.75
		var stem := culm.get_node("Stem") as Node3D
		stem.scale = Vector3(1.0, h, 1.0)
		stem.position.y = h * 0.5
		var top := culm.get_node("Top") as Node3D
		top.position.y = h
		# Snapped culms show a jagged, splintered face rather than a clean cut.
		var tilt := float(top.get_meta("tilt", 0.0))
		top.rotation.x = (absf(tilt) + 0.35) if h < full * 0.9 else tilt
		for n in culm.get_children():
			if n.name.begins_with("Node"):
				(n as Node3D).visible = (n as Node3D).position.y < h - 0.05
	_ropes[i].visible = not split
	_shards[i].visible = crashes >= 1
	for s in _shards[i].get_child_count():
		(_shards[i].get_child(s) as Node3D).visible = split or s < 3 * crashes
	_footprints[i].material_override = _earth_mat if split else _moss_mat


func _burst(i: int, count: int) -> void:
	var c: Vector2 = Rules.STUMP_SPOTS[i]
	for k in count:
		var n := MeshInstance3D.new()
		n.mesh = ModelKit.box(Vector3(0.05, 0.05, _rng.randf_range(0.2, 0.45)))
		n.material_override = _splinter_mat if k % 2 == 0 else _leaf_mats[k % _leaf_mats.size()]
		add_child(n)
		n.position = Vector3(c.x, Rules.STUMP_HEIGHT * 0.8, c.y)
		n.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, 4.0)
		_debris.append({"node": n, "vel": Vector3(d.x, _rng.randf_range(3.0, 6.0), d.y), "age": 0.0,
			"life": _rng.randf_range(0.8, 1.3)})


func _update_debris(delta: float) -> void:
	for k in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[k]
		var n: MeshInstance3D = d["node"]
		d["age"] = float(d["age"]) + delta
		if float(d["age"]) >= float(d["life"]):
			n.queue_free()
			_debris.remove_at(k)
			continue
		var v: Vector3 = d["vel"]
		v.y -= 18.0 * delta
		d["vel"] = v
		n.position += v * delta
		if n.position.y < 0.03:
			n.position.y = 0.03
			d["vel"] = Vector3(v.x * 0.4, 0.0, v.z * 0.4)
		n.rotate_x(delta * 8.0)


# --- The rim --------------------------------------------------------------------

## A ring of pale kerbstones just inside the rim, so the edge reads at a glance.
func _make_kerb() -> void:
	_kerb = Node3D.new()
	add_child(_kerb)
	var count := 72
	var r := _radius * 0.95 - 0.28
	for k in count:
		var a := TAU * (float(k) + 0.5) / float(count)
		var stone := MeshInstance3D.new()
		var w := TAU * r / float(count) - 0.06
		stone.mesh = ModelKit.box(Vector3(w, 0.1, 0.5))
		stone.material_override = _stone_mat if k % 5 != 0 else _stone_dark
		stone.position = Vector3(cos(a) * r, 0.03, sin(a) * r)
		stone.rotation.y = -a + PI * 0.5
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kerb.add_child(stone)


## Stone lanterns on rock ledges round the back of the rim (never in front,
## between the camera and the arena), their paper windows glowing warm.
func _make_lanterns() -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffd99a")
	glow.emission_enabled = true
	glow.emission = Color("ffb75e")
	glow.emission_energy_multiplier = 2.2
	for deg in LANTERN_ANGLES:
		var a := deg_to_rad(deg)
		var at := Vector3(cos(a), 0.0, sin(a)) * LANTERN_RIM
		var root := Node3D.new()
		root.position = at
		root.rotation.y = -a + PI * 0.5
		add_child(root)
		# The ledge: a mossy rock jutting from under the platform.
		ModelKit.part(root, ModelKit.cyl(0.95, 0.55, 1.6), _stone_dark, Vector3(0, -0.75, 0))
		ModelKit.part(root, ModelKit.cyl(0.98, 0.98, 0.08), _moss_mat, Vector3(0, 0.02, 0))
		# The lantern: base, post, firebox with glowing windows, roof cap and finial.
		ModelKit.part(root, ModelKit.cyl(0.38, 0.46, 0.22), _stone_mat, Vector3(0, 0.15, 0))
		ModelKit.part(root, ModelKit.cyl(0.14, 0.18, 0.85), _stone_mat, Vector3(0, 0.68, 0))
		ModelKit.part(root, ModelKit.cyl(0.36, 0.3, 0.12), _stone_mat, Vector3(0, 1.15, 0))
		ModelKit.part(root, ModelKit.box(Vector3(0.44, 0.4, 0.44)), glow, Vector3(0, 1.42, 0))
		for p in 4:
			var pa := TAU * float(p) / 4.0 + PI / 4.0
			ModelKit.part(root, ModelKit.box(Vector3(0.09, 0.42, 0.09)), _stone_mat,
				Vector3(cos(pa) * 0.27, 1.42, sin(pa) * 0.27))
		ModelKit.part(root, ModelKit.cyl(0.08, 0.6, 0.34), _stone_dark, Vector3(0, 1.8, 0))
		ModelKit.part(root, ModelKit.sphere(0.11), _stone_dark, Vector3(0, 2.02, 0))


## Bamboo leaves drifting down over the courtyard, swaying as they fall.
func _make_falling_leaves() -> void:
	for k in FALLING_LEAVES:
		var leaf := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.09, 0.32)
		leaf.mesh = q
		leaf.material_override = _leaf_mats[k % _leaf_mats.size()]
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(leaf)
		var p := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (_radius + 3.0)
		leaf.position = Vector3(p.x, _rng.randf() * LEAF_TOP, p.y)
		_falling.append({"node": leaf, "speed": _rng.randf_range(0.45, 0.9), "sway": _rng.randf_range(0.4, 0.9),
			"phase": _rng.randf() * TAU, "spin": _rng.randf_range(1.0, 2.5), "base": p})


func _update_falling(delta: float) -> void:
	for d: Dictionary in _falling:
		var leaf: MeshInstance3D = d["node"]
		var base: Vector2 = d["base"]
		var y := leaf.position.y - float(d["speed"]) * delta
		if y < 0.02:
			# Landed: it lies a moment, then a new leaf starts from the canopy.
			y = LEAF_TOP + _rng.randf_range(0.0, 2.0)
			base = Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (_radius + 3.0)
			d["base"] = base
		var ph := float(d["phase"]) + _time * float(d["sway"])
		leaf.position = Vector3(base.x + sin(ph) * 0.8, y, base.y + cos(ph * 0.7) * 0.5)
		leaf.rotation = Vector3(sin(ph * 1.3) * 0.9, _time * float(d["spin"]), cos(ph) * 0.6)


# --- Every frame ------------------------------------------------------------------

func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var shrine := hazard as ShrineHazard
	for i in _stumps.size():
		_update_stump(i, shrine.crashes[i] if shrine != null and i < shrine.crashes.size() else 0, delta)
		var c: Vector2 = Rules.STUMP_SPOTS[i]
		_stumps[i].visible = c.length() < arena_radius
	_kerb.scale = Vector3.ONE * clampf(arena_radius / _radius, 0.0, 1.0)
	_update_debris(delta)
	_update_falling(delta)
	_primed = true


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) == "stump_crash" and int(ev["left"]) == 0:
		_play("tile_smash", -1.0, 0.55)  # it splinters
		_shake_camera(0.2)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


# --- The floor ----------------------------------------------------------------------

## The art is painted for ART_SPAN metres, so it covers the whole courtyard.
func _apply_floor_art(tex: Texture2D, top: StandardMaterial3D) -> void:
	super._apply_floor_art(tex, top)
	top.uv1_scale = Vector3.ONE / ART_SPAN


## Floor art: old paving stones laid in rings round a carved medallion, joints
## green with moss, moss creeping in from the rim and round every stump, a
## lighter ring worn into the stones where the fight goes round, roots and
## fallen leaves about the stumps, scuffs from the boar's hooves. Faint and low
## in contrast: the fighters, the boar and its lane must read first.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 15041
	var joint := art.ink(Color("33442a"), 0.55)
	# Rings of paving stones, each stone its own tone, a gap of mossy joint.
	var r0 := 2.2
	var ring := 0
	while r0 < _radius:
		var w := 1.15 + art.rng.randf_range(-0.1, 0.15)
		var r1 := minf(r0 + w, _radius + 0.5)
		var n := maxi(6, int(TAU * (r0 + r1) * 0.5 / art.rng.randf_range(1.3, 1.7)))
		var off := art.rng.randf() * TAU
		for k in n:
			var a0 := off + TAU * float(k) / float(n)
			var a1 := off + TAU * float(k + 1) / float(n) - 0.05 / r1
			var tone: Color = [Color("6b7260"), Color("5f6754"), Color("737a66"), Color("666b59"), Color("58604e")][
				art.rng.randi() % 5]
			_stone_poly(art, r0 + 0.05, r1 - 0.05, a0 + 0.03 / r0, a1, art.ink(tone, art.rng.randf_range(0.35, 0.6)))
		art.draw_arc(art.px(Vector2.ZERO), art.m(r0 * K), 0.0, TAU, 256, joint, art.m(0.08 * K))
		r0 = r1
		ring += 1
	# The medallion: a carved stone disc with the eight trigrams round a brushed 林 (forest).
	art.draw_circle(art.px(Vector2.ZERO), art.m(2.15 * K), art.ink(Color("7a7f6b"), 0.55))
	art.ring(Vector2.ZERO, 1.95 * K, 0.06 * K, art.ink(Color("3e4836"), 0.6))
	art.trigram_ring(Vector2.ZERO, 1.6 * K, 0.42 * K, 0.06 * K, art.ink(Color("3e4836"), 0.5))
	art.glyph("林", Vector2(0.0, 0.05) * K, 1.9 * K, art.ink(Color("3a4530"), 0.55))
	# The worn ring, lighter and smoother where feet and hooves go round.
	for k in 3:
		art.ring(Vector2.ZERO, (8.6 + 0.6 * float(k - 1)) * K, 1.4 * K, Color(Color("b9b296"), 0.07))
	art.rng.seed = 15043
	for i in 140:
		var a := art.rng.randf() * TAU
		var p := Vector2.from_angle(a) * art.rng.randf_range(6.0, 11.5)
		var d := Vector2.from_angle(a + PI * 0.5 + art.rng.randf_range(-0.4, 0.4))
		var l := art.rng.randf_range(0.2, 0.7)
		art.wavy(p * K, (p + d * l) * K, l * 0.1 * K, 0.6, art.rng.randf_range(0.015, 0.03) * K,
			Color(Color("2c2a20"), art.rng.randf_range(0.06, 0.13)), 0.0, 8)
	# Moss creeping in from the rim and pooling round the stumps.
	for i in 900:
		var a := art.rng.randf() * TAU
		var r := _radius - absf(art.rng.randfn(0.0, 1.6))
		var p := Vector2.from_angle(a) * r
		var c: Color = [Color("40602f"), Color("33512a"), Color("4f6f36")][art.rng.randi() % 3]
		art.blob(p * K, art.rng.randf_range(0.08, 0.26) * K, art.ink(c, art.rng.randf_range(0.25, 0.45)), 0.3)
	var root_ink := art.ink(Color("54442c"), 0.4)
	for i in Rules.STUMP_SPOTS.size():
		var c: Vector2 = Rules.STUMP_SPOTS[i]
		art.soft_spot(c * K, (Rules.STUMP_RADIUS + 1.3) * K, Color(Color("2e4526"), 0.12))
		for k in 140:
			var p := c + Vector2.from_angle(art.rng.randf() * TAU) * art.rng.randf_range(Rules.STUMP_RADIUS, 2.4)
			art.blob(p * K, art.rng.randf_range(0.05, 0.16) * K, art.ink(Color("3c5c2c"), art.rng.randf_range(0.25, 0.45)), 0.3)
		for k in 7:
			var a := TAU * float(k) / 7.0 + art.rng.randf_range(-0.3, 0.3)
			var pts := PackedVector2Array()
			var p := c + Vector2.from_angle(a) * Rules.STUMP_RADIUS * 0.9
			var len := art.rng.randf_range(1.0, 2.2)
			for j in 10:
				pts.append(p * K)
				a += art.rng.randf_range(-0.35, 0.35)
				p += Vector2.from_angle(a) * len / 9.0
			art.stroke(pts, 0.08 * K, 0.015 * K, root_ink)
	# Fallen bamboo leaves and pebbles, thickest under the stumps and the rim.
	var leaf_cols := [Color("a59a48"), Color("8a8a3a"), Color("6f8f34"), Color("b0843e"), Color("5c7a2c")]
	for i in 700:
		var p: Vector2
		if i % 3 == 0:
			p = Rules.STUMP_SPOTS[art.rng.randi() % Rules.STUMP_SPOTS.size()] \
				+ Vector2.from_angle(art.rng.randf() * TAU) * art.rng.randf_range(0.9, 2.6)
		else:
			p = Vector2.from_angle(art.rng.randf() * TAU) * _radius * sqrt(art.rng.randf())
		var col: Color = leaf_cols[art.rng.randi() % leaf_cols.size()]
		art.leaf(p * K, art.rng.randf_range(0.18, 0.32) * K, art.rng.randf() * TAU,
			art.ink(col, art.rng.randf_range(0.3, 0.55)))
	for i in 110:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * _radius * sqrt(art.rng.randf())
		art.stone(p * K, art.rng.randf_range(0.03, 0.08) * K, art.ink(Color("9a9682"), 0.5), 0.8)
	art.worn(Color("3c4632"), 0.18, 2.4, 151)
	art.worn(Color("8a8a72"), 0.08, 0.8, 152)


## One paving stone: the ring segment between radii r0 and r1, angles a0
## to a1, its corners nudged so the courtyard looks laid by hand.
func _stone_poly(art: FloorArt, r0: float, r1: float, a0: float, a1: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var steps := maxi(2, int((a1 - a0) * r1 / 0.4))
	for s in steps + 1:
		var a := lerpf(a0, a1, float(s) / float(steps))
		pts.append(art.px(Vector2.from_angle(a) * (r1 + art.rng.randf_range(-0.03, 0.03)) * K))
	for s in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(s) / float(steps))
		pts.append(art.px(Vector2.from_angle(a) * (r0 + art.rng.randf_range(-0.03, 0.03)) * K))
	art.draw_colored_polygon(pts, color)


# --- Beyond the edge ----------------------------------------------------------------

## Backdrop: a warm, hazy late afternoon in a deep bamboo forest.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("5f8f72"),
		"sky_horizon": Color("f4cf8e"),
		"haze": Color("a7a578"),
		"deep": Color("1d2f20"),
		"mist": Color("f1ead0"),
		"mist_shade": Color("a3a88a"),
		"canopy": Color("3f7a3a"),
		"bamboo": Color("7aa048"),
		"rock_top": Color("4a6e38"),
		"leaf": Color("b5b85a"),
	}


## Backdrop props: tall bamboo walls rising behind and beside the arena (on
## rock ledges just past the rim, never in front of it), a red shrine gate
## behind the far edge, warm shafts of light slanting through the canopy, and
## mist drifting under the rim.
func build_backdrop(bd: Backdrop) -> void:
	var r := float(Rules.boss_of_arena("grove_shrine").get("radius", 15.0))
	# The gate, on a ledge behind the far edge.
	var ledge := Node3D.new()
	ledge.position = Vector3(0, 0, -(r + 2.6))
	bd.layer.add_child(ledge)
	bd.part(ledge, bd.cyl(3.4, 2.2, 3.0, 12), bd.mat(Color("4e4a3e")), Vector3(0, -1.5, 0))
	bd.part(ledge, bd.cyl(3.45, 3.45, 0.12, 12), bd.mat(Color("3b5a2e")), Vector3(0, 0.02, 0))
	BackdropScenery.gate(bd, ledge, Vector3.ZERO, 7.5, 6.5, 0.0)
	# Bamboo walls: clumps on rock ledges round the back and sides.
	var rng := RandomNumberGenerator.new()
	rng.seed = 15061
	var a := deg_to_rad(165.0)
	while a < deg_to_rad(375.0):
		var at := Vector2.from_angle(a)
		var far := r + rng.randf_range(2.2, 5.5)
		# Skip the gate's opening at the back, so it shows through.
		if absf(rad_to_deg(a) - 270.0) > 11.0:
			var base := Vector3(at.x * far, -0.4, at.y * far)
			var rock := Node3D.new()
			rock.position = base
			bd.layer.add_child(rock)
			bd.part(rock, bd.cyl(1.5, 0.6, 2.4, 9), bd.mat(Color("4a463a")), Vector3(0, -1.2, 0))
			# Shorter at the sides, toward the camera, so they frame without crowding.
			var side := clampf(1.0 - absf(at.y + 1.0) * 0.45, 0.45, 1.0)
			bd.bamboo(rock, Vector3.ZERO, rng.randi_range(5, 8), rng.randf_range(11.0, 16.0) * side, 1.3)
		a += deg_to_rad(rng.randf_range(9.0, 14.0))
	# Warm light through the canopy: long, faint shafts slanting down behind the arena.
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shaft_mat.albedo_color = Color(1.0, 0.86, 0.55, 0.07)
	shaft_mat.disable_receive_shadows = true
	for k in 6:
		var x := lerpf(-r * 0.9, r * 0.9, float(k) / 5.0) + rng.randf_range(-1.5, 1.5)
		var q := QuadMesh.new()
		q.size = Vector2(rng.randf_range(1.2, 2.6), 26.0)
		var shaft := bd.part(bd.layer, q, shaft_mat, Vector3(x, 8.0, -(r + rng.randf_range(1.0, 4.0))),
			Vector3(0.0, 0.0, deg_to_rad(rng.randf_range(18.0, 26.0))))
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Mist drifting under the rim, and in the forest beyond.
	bd.noise_sheet(Vector3(0, -2.6, 0), r * 3.4, bd.colour("mist"), bd.colour("mist_shade"), 0.5, 0.55, Vector2(0.01, 0.004))
	bd.noise_sheet(Vector3(0, -7.0, -10), r * 6.0, bd.colour("mist"), bd.colour("mist_shade"), 0.45, 0.45,
		Vector2(-0.006, 0.003))
