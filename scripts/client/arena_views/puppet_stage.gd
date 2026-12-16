extends ArenaView
## The Shadow Puppet Stage, the Marionette Nian's arena in Boss Rush: a round
## stage of warm wooden boards floating in the night sky, a red lacquer apron
## and a gold line round its rim, red lanterns hanging under it, and a huge
## back-lit paper screen standing along the back, glowing like a lantern.
##
## The stage is three parts, so the Crumbling rim shows: the heart (out to
## Rules.PUPPET_FLOOR's last radius) and two rings of boards outside it, each
## cut into sectors that drop away into the sky as the rim crumbles past them.
## The gold line follows the current radius every frame.
##
## The paper screen is the node "PaperScreen", a direct child of this view
## (the client names this view "ArenaView" under its world, so a BossView, also
## a child of the world, finds it as get_parent().get_node("ArenaView/PaperScreen")).
## Its local frame: origin at the middle of the paper's bottom edge, +x along
## the paper (to the camera's right), +y up the paper, +z out of the paper
## toward the stage and camera; the paper spans x in +-PUPPET_SCREEN_WIDTH / 2
## and y in 0..PUPPET_SCREEN_HEIGHT (its meta "size" says so too). A BossView
## draws the Boss's shadow as dark children of it, at local z 0.02..0.05.
## Without a Boss it shows only a few faint stage-prop shadows at its sides.
##
## Firecracker bundles are drawn from the synced PuppetStage.bundles: a lying
## bundle sits still; a lit one shakes and its fuse sparks. Bursts
## ("firecracker_burst") flash, throw red paper and sparks, ring out on the
## boards to the burst's reach and shake the camera a little.
##
## Modelled pieces load from assets/arenas/puppet_stage/ when present
## (stage.glb: the stage at full radius in metres, its rim sectors named
## rim_1_xx and rim_2_xx as the Drifting Junk's; screen.glb: the screen's
## frame, origin at the paper's bottom middle, built PUPPET_SCREEN_WIDTH wide;
## firecracker.glb: one bundle about 2 * PUPPET_FC_RADIUS across, origin on
## the ground) and replace their primitive stand-ins.

const PIECES := "res://assets/arenas/puppet_stage/%s.glb"
const BOARD_SECTORS := 16
const BOARD_THICK := 0.22
const WOOD: Array[Color] = [Color("9a6a3e"), Color("8c5f36"), Color("a5744a"), Color("93653b")]
const LACQUER := Color("8e1f1a")
const GOLD := Color("d9a441")
const PAPER := Color("ffe2a8")
const DROP_TIME := 1.4
const LANTERNS := 10
const SPARKS := 26

var _radius := 16.0
var _r_now := 16.0  ## the stage's radius this frame
var _time := 0.0
var _gold_line: MeshInstance3D
var _apron: MeshInstance3D
## The rings' sectors and the radius each starts at (it stands while the
## stage reaches past it), and how long each has been dropping (-1: not).
var _sectors: Array[Node3D] = []
var _sector_inner := PackedFloat32Array()
var _sector_drop := PackedFloat32Array()
var _sector_home: Array[Vector3] = []
var _screen: Node3D
var _paper_mat: StandardMaterial3D
var _screen_light: OmniLight3D
var _bundles: Dictionary = {}  ## bundle id -> {"node": Node3D, "spark": Node3D, "shown": Vector3}
var _falling: Array[Dictionary] = []  ## {"node", "vel", "left"}
var _bursts: Array[Dictionary] = []   ## {"root", "ring", "light", "bits", "left"}
var _bundle_scene: PackedScene = null
var _red_mat: StandardMaterial3D
var _red_dark_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _fuse_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _bit_mats: Array[StandardMaterial3D] = []
var _rng := RandomNumberGenerator.new()


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_radius = float(Rules.boss_of_arena("puppet_stage").get("radius", 16.0))
	_rng.seed = 40404
	# The client's platform disc is hidden: the stage is the floor.
	for m: StandardMaterial3D in [top, edge]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0, 0, 0, 0)
	_red_mat = _mat(Color("c8281e"), 0.4)
	_red_dark_mat = _mat(Color("7a1410"), 0.3)
	_gold_mat = _mat(GOLD, 0.5)
	_gold_mat.metallic = 0.6
	_fuse_mat = _mat(Color("3a2a1a"), 0.0)
	_spark_mat = _glow(Color("ffd36a"), 4.0)
	_ring_mat = _glow(Color("ffb347"), 2.0)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bit_mats = [_glow(Color("e8352a"), 0.6), _glow(Color("ffcf4a"), 1.5), _glow(Color("ff7a2a"), 1.0)]

	var stage := _piece("stage")
	if stage != null:
		add_child(stage)  # modelled at the full radius, in metres
		_find_rim(stage)
	else:
		_build_stage()
	_build_gold_line()
	_build_lanterns()
	_build_screen()
	if ResourceLoader.exists(PIECES % "firecracker"):
		_bundle_scene = load(PIECES % "firecracker") as PackedScene


# --- The stage ----------------------------------------------------------------

func _build_stage() -> void:
	var floors := Rules.PUPPET_FLOOR
	var heart_r := floors[floors.size() - 1]
	# The heart: boards running across, cut to the circle.
	var heart := Node3D.new()
	heart.name = "Heart"
	add_child(heart)
	var plank_w := 0.9
	var n := int(ceil(heart_r * 2.0 / plank_w))
	for i in n:
		var x := -heart_r + plank_w * (i + 0.5)
		var len := 2.0 * sqrt(maxf(0.0, heart_r * heart_r - x * x))
		if len < 0.2:
			continue
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(plank_w * 0.96, BOARD_THICK, len)
		bm.material = _mat(WOOD[i % WOOD.size()], 0.15)
		plank.mesh = bm
		plank.position = Vector3(x, -BOARD_THICK * 0.5, 0.0)
		heart.add_child(plank)
	# A faded painted circle and a lacquer ring in the heart, where the
	# puppeteers mark the centre of the stage.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 3.4
	tm.outer_radius = 3.6
	tm.rings = 48
	tm.material = _mat(Color("b0402e"), 0.2)
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.05, 1.0)
	ring.position.y = 0.005
	heart.add_child(ring)
	# The underside: a dark drum below the boards.
	var under := MeshInstance3D.new()
	var um := CylinderMesh.new()
	um.top_radius = heart_r
	um.bottom_radius = heart_r * 0.82
	um.height = 1.4
	um.radial_segments = 48
	um.material = _mat(Color("3a2416"), 0.0)
	under.mesh = um
	under.position.y = -BOARD_THICK - 0.7
	heart.add_child(under)
	# The two crumbling rings of boards, out to the full radius.
	for ring_i in range(floors.size() - 1):
		var r0 := floors[floors.size() - 1 - ring_i]
		var r1 := floors[floors.size() - 2 - ring_i]
		for k in BOARD_SECTORS:
			var a0 := TAU * float(k) / BOARD_SECTORS
			var a1 := TAU * float(k + 1) / BOARD_SECTORS
			var sector := MeshInstance3D.new()
			sector.mesh = _sector_mesh(r0 + 0.02, r1, a0 + 0.004, a1 - 0.004, BOARD_THICK)
			sector.material_override = _mat(WOOD[(k + ring_i) % WOOD.size()].darkened(0.05 * ring_i), 0.15)
			add_child(sector)
			_add_sector(sector, r0)
	# The red lacquer apron hanging round the rim, scaled to the radius.
	_apron = MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 1.0
	am.bottom_radius = 0.985
	am.height = 0.6
	am.radial_segments = 64
	am.cap_top = false
	am.material = _mat(LACQUER, 0.4)
	_apron.mesh = am
	_apron.position.y = -BOARD_THICK - 0.3
	_apron.scale = Vector3(_radius, 1.0, _radius)
	add_child(_apron)


func _add_sector(n: Node3D, inner: float) -> void:
	_sectors.append(n)
	_sector_inner.append(inner)
	_sector_drop.append(-1.0)
	_sector_home.append(n.position)


## stage.glb's rim sectors, rim_<ring>_<sector>: ring 1 from
## PUPPET_FLOOR's last step to the next, ring 2 from there to the rim.
func _find_rim(stage: Node3D) -> void:
	var floors := Rules.PUPPET_FLOOR
	for n: Node in stage.find_children("rim_*", "Node3D", true, false):
		var parts := String(n.name).split("_")
		if parts.size() < 3 or not parts[1].is_valid_int():
			continue
		var from := floors.size() - int(parts[1])
		if from < 0 or from >= floors.size():
			continue
		_add_sector(n as Node3D, floors[from])


## A flat annulus sector (top, bottom and its four sides) from radius r0 to
## r1 and angle a0 to a1, top at y = 0.
func _sector_mesh(r0: float, r1: float, a0: float, a1: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 6
	var y0 := 0.0
	var y1 := -thick
	for i in steps:
		var b0 := lerpf(a0, a1, float(i) / steps)
		var b1 := lerpf(a0, a1, float(i + 1) / steps)
		var p := [Vector3(cos(b0) * r0, 0, sin(b0) * r0), Vector3(cos(b0) * r1, 0, sin(b0) * r1),
			Vector3(cos(b1) * r1, 0, sin(b1) * r1), Vector3(cos(b1) * r0, 0, sin(b1) * r0)]
		_quad(st, p[0] + Vector3.UP * y0, p[3] + Vector3.UP * y0, p[2] + Vector3.UP * y0, p[1] + Vector3.UP * y0)
		_quad(st, p[0] + Vector3.UP * y1, p[1] + Vector3.UP * y1, p[2] + Vector3.UP * y1, p[3] + Vector3.UP * y1)
		_quad(st, p[1] + Vector3.UP * y0, p[2] + Vector3.UP * y0, p[2] + Vector3.UP * y1, p[1] + Vector3.UP * y1)
		_quad(st, p[3] + Vector3.UP * y0, p[0] + Vector3.UP * y0, p[0] + Vector3.UP * y1, p[3] + Vector3.UP * y1)
	for a: float in [a0, a1]:
		var q0 := Vector3(cos(a) * r0, 0, sin(a) * r0)
		var q1 := Vector3(cos(a) * r1, 0, sin(a) * r1)
		if a == a0:
			_quad(st, q0 + Vector3.UP * y0, q1 + Vector3.UP * y0, q1 + Vector3.UP * y1, q0 + Vector3.UP * y1)
		else:
			_quad(st, q1 + Vector3.UP * y0, q0 + Vector3.UP * y0, q0 + Vector3.UP * y1, q1 + Vector3.UP * y1)
	st.generate_normals()
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)


func _build_gold_line() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.985
	ring.outer_radius = 1.0
	ring.rings = 96
	ring.material = _gold_mat
	_gold_line = MeshInstance3D.new()
	_gold_line.mesh = ring
	_gold_line.position.y = 0.01
	_gold_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gold_line.scale = Vector3(_radius, 0.5, _radius)
	add_child(_gold_line)


## Red paper lanterns hanging below the rim, glowing (look only, below the
## boards so they never hide a fighter).
func _build_lanterns() -> void:
	var glow := _glow(Color("ff5a3a"), 1.6)
	for i in LANTERNS:
		var a := TAU * (float(i) + 0.5) / LANTERNS
		var lantern := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.45
		sm.height = 0.8
		sm.radial_segments = 12
		sm.rings = 6
		sm.material = glow
		lantern.mesh = sm
		var under := Rules.PUPPET_FLOOR[Rules.PUPPET_FLOOR.size() - 1] - 0.8  # under the heart, which never crumbles
		lantern.position = Vector3(cos(a), 0.0, sin(a)) * under + Vector3.UP * -2.1
		lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern.name = "Lantern%d" % i
		add_child(lantern)


# --- The paper screen ---------------------------------------------------------

func _build_screen() -> void:
	var w := Rules.PUPPET_SCREEN_WIDTH
	var h := Rules.PUPPET_SCREEN_HEIGHT
	_screen = Node3D.new()
	_screen.name = "PaperScreen"
	_screen.position = Vector3(0.0, Rules.PUPPET_SCREEN_LIFT, -Rules.PUPPET_SCREEN_BACK)
	_screen.rotation.x = -deg_to_rad(Rules.PUPPET_SCREEN_LEAN_DEG)  # its top leans back, away from the camera
	_screen.set_meta("size", Vector2(w, h))
	add_child(_screen)
	# The paper: lit from behind, so it glows warm by itself.
	_paper_mat = StandardMaterial3D.new()
	_paper_mat.albedo_color = PAPER
	_paper_mat.emission_enabled = true
	_paper_mat.emission = Color("ffc46a")
	_paper_mat.emission_energy_multiplier = 1.1
	_paper_mat.roughness = 1.0
	var paper := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	qm.material = _paper_mat
	paper.mesh = qm
	paper.position = Vector3(0.0, h * 0.5, 0.0)
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper.name = "Paper"
	_screen.add_child(paper)
	var frame := _piece("screen")
	_screen.add_child(frame if frame != null else _build_frame(w, h))
	_build_prop_shadows(w, h)
	# The lamp behind the paper spills warm light over the back of the stage.
	_screen_light = OmniLight3D.new()
	_screen_light.light_color = Color("ffb35a")
	_screen_light.light_energy = 1.6
	_screen_light.omni_range = 16.0
	_screen_light.position = Vector3(0.0, h * 0.4, 2.5)
	_screen_light.shadow_enabled = false
	_screen.add_child(_screen_light)


## A dark wooden frame with red lacquer posts and gold caps round the paper.
func _build_frame(w: float, h: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Frame"
	var wood := _mat(Color("2e1a10"), 0.2)
	var beam := 0.35
	for y: float in [0.0, h]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w + beam * 2.0, beam, 0.3)
		bm.material = wood
		bar.mesh = bm
		bar.position = Vector3(0.0, y, 0.0)
		root.add_child(bar)
	# Thin lattice bars across the paper, as in a real screen.
	for k in range(1, 4):
		var slat := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, h, 0.05)
		sm.material = wood
		slat.mesh = sm
		slat.position = Vector3(w * (float(k) / 4.0 - 0.5), h * 0.5, -0.06)
		root.add_child(slat)
	for x: float in [-w * 0.5 - beam * 0.5, w * 0.5 + beam * 0.5]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(beam * 1.4, h + Rules.PUPPET_SCREEN_LIFT + 1.2, beam * 1.4)
		pm.material = _mat(LACQUER, 0.4)
		post.mesh = pm
		post.position = Vector3(x, (h - Rules.PUPPET_SCREEN_LIFT + 1.2) * 0.5 - 0.6, 0.0)
		root.add_child(post)
		var cap := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = beam
		cm.height = beam * 2.0
		cm.material = _gold_mat
		cap.mesh = cm
		cap.position = Vector3(x, h + 0.75, 0.0)
		root.add_child(cap)
	# A curved little roof over the top beam.
	var roof := MeshInstance3D.new()
	var rm := PrismMesh.new()
	rm.size = Vector3(w + 1.6, 0.6, 0.9)
	rm.material = _mat(Color("1f2a2a"), 0.3)
	roof.mesh = rm
	roof.position = Vector3(0.0, h + 0.5, 0.0)
	root.add_child(roof)
	return root


## Faint shadows of puppet-theatre props at the screen's sides (a pagoda, a
## willow), so the empty screen reads as a shadow-play stage.
func _build_prop_shadows(w: float, h: float) -> void:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.12, 0.05, 0.03, 0.55)
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var root := Node3D.new()
	root.name = "PropShadows"
	_screen.add_child(root)
	var x := -w * 0.5 + 2.0
	for tier in 3:
		var roof := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(2.6 - tier * 0.6, 0.7, 0.01)
		pm.material = ink
		roof.mesh = pm
		roof.position = Vector3(x, 1.6 + tier * 1.3, 0.015)
		root.add_child(roof)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4 - tier * 0.3, 0.7, 0.01)
		bm.material = ink
		body.mesh = bm
		body.position = Vector3(x, 1.0 + tier * 1.3, 0.015)
		root.add_child(body)
	var trunk := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.35, h * 0.55, 0.01)
	tm.material = ink
	trunk.mesh = tm
	trunk.position = Vector3(w * 0.5 - 2.2, h * 0.27, 0.015)
	root.add_child(trunk)
	for k in 7:
		var frond := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.12, 2.2, 0.01)
		fm.material = ink
		frond.mesh = fm
		frond.position = Vector3(w * 0.5 - 2.2 + (k - 3) * 0.45, h * 0.5 - absf(k - 3) * 0.3, 0.015)
		frond.rotation.z = (k - 3) * 0.25
		root.add_child(frond)


# --- Firecracker bundles ------------------------------------------------------

func _make_bundle() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var spark := Node3D.new()
	if _bundle_scene != null:
		root.add_child(_bundle_scene.instantiate())
	else:
		# Seven red crackers in a bundle, bound with a gold paper band.
		var r := Rules.PUPPET_FC_RADIUS
		var tube := CylinderMesh.new()
		tube.top_radius = r * 0.24
		tube.bottom_radius = r * 0.24
		tube.height = r * 1.5
		tube.radial_segments = 10
		var spots: Array[Vector2] = [Vector2.ZERO]
		for k in 6:
			spots.append(Vector2.from_angle(TAU * k / 6.0) * r * 0.5)
		for k in spots.size():
			var c := MeshInstance3D.new()
			c.mesh = tube
			c.material_override = _red_mat if k % 2 == 0 else _red_dark_mat
			c.position = Vector3(spots[k].x, r * 0.75, spots[k].y)
			root.add_child(c)
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = r * 0.8
		bm.bottom_radius = r * 0.8
		bm.height = r * 0.35
		bm.radial_segments = 14
		bm.material = _gold_mat
		band.mesh = bm
		band.position.y = r * 0.75
		root.add_child(band)
		var fuse := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = 0.025
		fm.bottom_radius = 0.035
		fm.height = r * 0.9
		fm.material = _fuse_mat
		fuse.mesh = fm
		fuse.position.y = r * 1.5 + r * 0.4
		fuse.rotation.z = 0.35
		root.add_child(fuse)
	# The fuse's spark, shown once lit.
	var dot := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.12
	dm.height = 0.24
	dm.material = _spark_mat
	dot.mesh = dm
	spark.add_child(dot)
	var light := OmniLight3D.new()
	light.light_color = Color("ffc35a")
	light.light_energy = 1.2
	light.omni_range = 2.5
	spark.add_child(light)
	spark.position.y = Rules.PUPPET_FC_RADIUS * 2.3
	spark.visible = false
	root.add_child(spark)
	return {"node": root, "spark": spark, "shown": Vector3.INF}


func _sync_bundles(stage: PuppetStage, delta: float) -> void:
	var seen: Dictionary = {}
	for b: Firecracker in stage.bundles:
		seen[b.id] = true
		if not _bundles.has(b.id):
			_bundles[b.id] = _make_bundle()
			(_bundles[b.id]["node"] as Node3D).scale = Vector3.ONE * 0.05
		var d: Dictionary = _bundles[b.id]
		var node := d["node"] as Node3D
		var shown: Vector3 = d["shown"]
		shown = b.pos if shown == Vector3.INF else shown.lerp(b.pos, 1.0 - exp(-25.0 * delta))
		d["shown"] = shown
		var jitter := Vector3.ZERO
		if b.lit:
			jitter = Vector3(sin(_time * 61.0), 0.0, cos(_time * 47.0)) * 0.04
			node.rotation.y += delta * 9.0 if b.pos.y > 0.05 else 0.0
		node.position = shown + jitter
		node.scale = node.scale.lerp(Vector3.ONE, 1.0 - exp(-12.0 * delta))
		var spark := d["spark"] as Node3D
		spark.visible = b.lit
		if b.lit:
			spark.scale = Vector3.ONE * (0.7 + 0.5 * absf(sin(_time * 37.0)))
	for id: int in _bundles.keys():
		if seen.has(id):
			continue
		var d: Dictionary = _bundles[id]
		_bundles.erase(id)
		var node := d["node"] as Node3D
		if Vector2(node.position.x, node.position.z).length() > _r_now - 0.3:
			_falling.append({"node": node, "vel": Vector3(node.position.x, 0.0, node.position.z).normalized() * 2.0,
				"left": 1.5})  # dropped past the rim: it tumbles into the sky
		else:
			node.queue_free()  # it burst (the burst draws itself)


# --- Bursts -------------------------------------------------------------------

func _burst_fx(at: Vector3, r: float) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 48
	var rm := _ring_mat.duplicate() as StandardMaterial3D
	tm.material = rm
	ring.mesh = tm
	ring.position.y = 0.05 - at.y
	ring.scale = Vector3(0.3, 0.3, 0.3)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var light := OmniLight3D.new()
	light.light_color = Color("ffcf7a")
	light.light_energy = 6.0
	light.omni_range = r * 2.5
	light.position.y = 1.0
	root.add_child(light)
	var bits: Array[Dictionary] = []
	var paper := BoxMesh.new()
	paper.size = Vector3(0.18, 0.02, 0.12)
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 6
	dot.rings = 3
	for k in SPARKS:
		var bit := MeshInstance3D.new()
		bit.mesh = paper if k % 3 != 0 else dot
		bit.material_override = _bit_mats[k % _bit_mats.size()]
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bit.position = Vector3(0, 0.4, 0)
		root.add_child(bit)
		var dir := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized()
		var speed := _rng.randf_range(3.0, 7.0) * r / 3.0
		bits.append({"node": bit, "vel": dir * speed + Vector3.UP * _rng.randf_range(3.0, 8.0),
			"spin": Vector3(_rng.randf_range(-12, 12), _rng.randf_range(-12, 12), _rng.randf_range(-12, 12))})
	_bursts.append({"root": root, "ring": ring, "mat": rm, "light": light, "bits": bits, "left": 1.0, "r": r})


func _step_bursts(delta: float) -> void:
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		b["left"] = float(b["left"]) - delta
		var left := float(b["left"])
		if left <= 0.0:
			(b["root"] as Node3D).queue_free()
			_bursts.remove_at(i)
			continue
		var k := 1.0 - left  # 0..1 over the burst
		var r := float(b["r"])
		var grow := r * (1.0 - pow(1.0 - minf(k * 3.0, 1.0), 3.0))
		(b["ring"] as Node3D).scale = Vector3(grow, 0.3, grow)
		(b["mat"] as StandardMaterial3D).albedo_color.a = clampf(1.0 - k * 1.4, 0.0, 1.0)
		(b["light"] as OmniLight3D).light_energy = 6.0 * maxf(0.0, 1.0 - k * 4.0)
		for bit: Dictionary in b["bits"]:
			var n := bit["node"] as Node3D
			var v: Vector3 = bit["vel"]
			v.y -= 14.0 * delta
			v *= 1.0 - 1.5 * delta
			bit["vel"] = v
			n.position += v * delta
			n.rotation += (bit["spin"] as Vector3) * delta
			n.scale = Vector3.ONE * clampf(left * 2.0, 0.0, 1.0)


# --- Every frame --------------------------------------------------------------

func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	_r_now = arena_radius
	if _gold_line != null:
		_gold_line.scale = Vector3(arena_radius, 0.5, arena_radius)
	if _apron != null:
		_apron.scale = Vector3(arena_radius, 1.0, arena_radius)
	for i in _sectors.size():
		var s := _sectors[i]
		var stands := arena_radius > _sector_inner[i] + 0.01
		if stands:
			if _sector_drop[i] >= 0.0:  # a new Round: back in place
				_sector_drop[i] = -1.0
				s.position = _sector_home[i]
				s.rotation = Vector3.ZERO
			s.visible = true
			continue
		if _sector_drop[i] < 0.0:
			_sector_drop[i] = 0.0
		if _sector_drop[i] > DROP_TIME:
			s.visible = false
			continue
		_sector_drop[i] += delta
		var t := _sector_drop[i]
		s.position = _sector_home[i] + Vector3.DOWN * 7.0 * t * t
		s.rotation = Vector3(t * 0.6 * sin(float(i)), 0.0, t * 0.6 * cos(float(i)))
	# The lamp behind the paper flickers like a flame.
	var flicker := 1.0 + 0.06 * sin(_time * 7.3) + 0.04 * sin(_time * 13.1 + 1.0)
	_paper_mat.emission_energy_multiplier = 1.1 * flicker
	_screen_light.light_energy = 1.6 * flicker
	var stage := hazard as PuppetStage
	if stage != null:
		_sync_bundles(stage, delta)
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		var n := f["node"] as Node3D
		var v: Vector3 = f["vel"]
		v.y -= 20.0 * delta
		f["vel"] = v
		n.position += v * delta
		n.rotation.x += delta * 5.0
		f["left"] = float(f["left"]) - delta
		if float(f["left"]) <= 0.0:
			n.queue_free()
			_falling.remove_at(i)
	_step_bursts(delta)


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"firecracker_burst":
			_burst_fx(Vector3(float(ev["x"]), float(ev.get("y", 0.0)), float(ev["z"])),
				float(ev.get("r", Rules.PUPPET_BURST_RADIUS)))
			_play("firecracker_burst")
			_shake_camera(0.28)
		"firecracker_hit":
			_play("firecracker_light")


func _piece(id: String) -> Node3D:
	var path := PIECES % id
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


func _mat(c: Color, rough_less: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0 - rough_less
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## Backdrop: the night sky, deep indigo over a violet horizon; the stage
## floats in it, so the valley is hidden.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("0b0d24"),
		"sky_horizon": Color("3b2a55"),
		"haze": Color("1d1a36"),
		"deep": Color("06061a"),
		"mist": Color("4a4470"),
		"mist_shade": Color("231f40"),
		"karst": Color("2a2a44"),
		"karst_top": Color("1c2236"),
		"rock": Color("1e1a26"),
		"rock_top": Color("2a2436"),
		"leaf": Color("c0463a"),
		"glow": Color(0.5, 0.3, 0.15),
		"depths": false,
		"lake": false,
	}


## Backdrop props: a big full moon, stars, slow clouds below, and sky
## lanterns drifting up far off.
func build_backdrop(bd: Backdrop) -> void:
	var moon := bd.part(bd.layer, SphereMesh.new(), bd.glow_mat(Color("fff1c8"), 2.2), Vector3(-48, 26, -70))
	moon.scale = Vector3.ONE * 9.0
	var star := bd.glow_mat(Color("e8ecff"), 3.0)
	var dot := SphereMesh.new()
	dot.radius = 0.25
	dot.height = 0.5
	dot.radial_segments = 4
	dot.rings = 2
	for k in 110:
		var a := bd.rand(0.0, TAU)
		var d := bd.rand(60.0, 120.0)
		var p := Vector3(cos(a) * d, bd.rand(4.0, 50.0), sin(a) * d)
		if p.z > 10.0:
			p.y -= 30.0  # behind the camera, they would only show low
		var s := bd.part(bd.layer, dot, star, p)
		s.scale = Vector3.ONE * bd.rand(0.6, 1.6)
	var drift := Node3D.new()
	bd.layer.add_child(drift)
	bd.orbit(drift, 0.008)
	var lantern := bd.glow_mat(Color("ff7a3a"), 2.5)
	for k in 14:
		var a := bd.rand(0.0, TAU)
		var d := bd.rand(30.0, 70.0)
		var l := bd.part(drift, bd.cyl(0.5, 0.4, 0.9, 8), lantern, Vector3(cos(a) * d, bd.rand(-12.0, 6.0), sin(a) * d))
		bd.bob(l, 0.6, bd.rand(0.2, 0.4))
	bd.noise_sheet(Vector3(0, -14.0, 0), 160.0, Color("3a3660"), bd.colour("mist_shade"),
		0.45, 0.4, Vector2(0.3, 0.1))
