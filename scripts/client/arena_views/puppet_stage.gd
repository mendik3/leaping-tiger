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
## Readable firecrackers: a lit bundle's fuse burns down with a spark, and
## where it will burst (PuppetStage.predict, synced as Firecracker.land and
## land_in) shows as a dotted arc down to a ring on the boards the size of
## its burst, with a glowing ring inside that tightens to the spot as its
## time runs out.
##
## The Crumbling rim cracks in stages: on "boss_floor" the boards about to go
## creak, shake and shed dust for its warning, then crack one after another
## from the side nearest the Boss, throwing splinters, and tumble away into
## the night.
##
## Sweeping curtains: a marked lane ("curtain_warn") shows as a pulsing strip
## with chevrons pointing the way it will sweep, while a red velvet curtain
## lowers from its gold rail at the lane's start edge; then it sweeps across
## (PuppetStage.curtain_line) and rises away.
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
## The Crumbling rim's warning: per sector, when it cracks (view time; INF:
## not due) and when its warning started.
var _sector_crack_at := PackedFloat32Array()  ## when its warning lapses (view time; INF: not warned)
var _sector_warned_at := PackedFloat32Array()
var _sector_outer := PackedFloat32Array()  ## its outer edge's radius
var _sector_depth := PackedFloat32Array()  ## how far (0..1 of its width) the rim gets into it before it cracks
var _sector_spin: Array[Vector3] = []
var _sector_out: Array[Vector3] = []  ## its outward push as it tumbles
var _sector_basis: Array[Basis] = []  ## its own turn and scale at home
var _last_r := 0.0
var _quad_centre := Vector3.ZERO  ## what _quad() takes off each vertex (a sector's middle)
var _dust_left := 0.0
## Loose bits (dust, splinters): {"node", "vel", "spin", "left", "life", "grav", "grow"}.
var _bits: Array[Dictionary] = []
var _dust_mat: StandardMaterial3D
var _splinter_mats: Array[StandardMaterial3D] = []
var _mark_mat: StandardMaterial3D
var _arc_mat: StandardMaterial3D
var _count_mat: StandardMaterial3D
var _dash_mesh: SphereMesh
## The sweeping curtain: its root (lane strip, chevrons, rail, drape), the
## drape's materials, its line as drawn, and how far it has risen after.
var _curtain: Node3D
var _curtain_lane: MeshInstance3D
var _curtain_lane_mat: StandardMaterial3D
var _curtain_chevrons: Array[MeshInstance3D] = []
var _curtain_drape: Node3D
var _curtain_rail: MeshInstance3D
var _curtain_shown := 0.0
var _curtain_drop := 0.0  ## 0 up out of sight .. 1 hanging on the boards
var _curtain_was := false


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
	_build_play_mats()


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
			var mid := Vector3.RIGHT.rotated(Vector3.UP, -(a0 + a1) * 0.5) * (r0 + r1) * 0.5
			sector.mesh = _sector_mesh(r0 + 0.02, r1, a0 + 0.004, a1 - 0.004, BOARD_THICK, mid)
			sector.position = mid  # its own middle, so it tumbles about itself
			sector.material_override = _mat(WOOD[(k + ring_i) % WOOD.size()].darkened(0.05 * ring_i), 0.15)
			add_child(sector)
			_add_sector(sector, r0, r1)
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


func _add_sector(n: Node3D, inner: float, outer: float) -> void:
	_sectors.append(n)
	_sector_inner.append(inner)
	_sector_outer.append(outer)
	# Each board gives way at its own depth, so they go one after another.
	_sector_depth.append(lerpf(RIM_CRACK_DEPTH.x, RIM_CRACK_DEPTH.y, fposmod(sin(float(_sectors.size()) * 12.9898) * 43758.5453, 1.0)))
	_sector_drop.append(-1.0)
	_sector_home.append(n.position)
	_sector_crack_at.append(INF)
	_sector_warned_at.append(INF)
	_sector_spin.append(Vector3.ZERO)
	_sector_out.append(Vector3.ZERO)
	_sector_basis.append(n.basis)


## stage.glb's rim sectors, rim_<ring>_<sector> (ring 1 or inner, 2 or outer): ring 1 from
## PUPPET_FLOOR's last step to the next, ring 2 from there to the rim.
func _find_rim(stage: Node3D) -> void:
	var floors := Rules.PUPPET_FLOOR
	for n: Node in stage.find_children("rim_*", "Node3D", true, false):
		var parts := String(n.name).split("_")
		if parts.size() < 3:
			continue
		# rim_1_xx / rim_inner_xx: ring 1; rim_2_xx / rim_outer_xx: ring 2.
		var ring := {"inner": 1, "outer": 2}.get(parts[1], int(parts[1]) if parts[1].is_valid_int() else 0) as int
		var from := floors.size() - ring
		if ring <= 0 or from < 1 or from >= floors.size():
			continue
		_add_sector(n as Node3D, floors[from], floors[from - 1])


## A flat annulus sector (top, bottom and its four sides) from radius r0 to
## r1 and angle a0 to a1, top at y = 0.
func _sector_mesh(r0: float, r1: float, a0: float, a1: float, thick: float, centre := Vector3.ZERO) -> ArrayMesh:
	_quad_centre = centre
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
	_quad_centre = Vector3.ZERO
	st.generate_normals()
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v - _quad_centre)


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
		_fuse_marks(b, d, shown, delta)
	for id: int in _bundles.keys():
		if seen.has(id):
			continue
		var d: Dictionary = _bundles[id]
		_bundles.erase(id)
		_free_marks(d)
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
	_step_rim(arena_radius, delta)
	# The lamp behind the paper flickers like a flame.
	var flicker := 1.0 + 0.06 * sin(_time * 7.3) + 0.04 * sin(_time * 13.1 + 1.0)
	_paper_mat.emission_energy_multiplier = 1.1 * flicker
	_screen_light.light_energy = 1.6 * flicker
	var stage := hazard as PuppetStage
	if stage != null:
		_sync_bundles(stage, delta)
		_sync_curtain(stage, arena_radius, delta)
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
	_step_bits(delta)


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"firecracker_burst":
			_burst_fx(Vector3(float(ev["x"]), float(ev.get("y", 0.0)), float(ev["z"])),
				float(ev.get("r", Rules.PUPPET_BURST_RADIUS)))
			_play("firecracker_burst")
			_shake_camera(0.28)
		"firecracker_hit":
			_play("firecracker_light")
		"boss_floor":
			_rim_warn(float(ev["r"]), float(ev.get("from", _r_now)), float(ev.get("w", Rules.BOSS_FLOOR_WARN)),
				Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0))))
		"curtain_warn":
			_play("curtain_warn")
		"curtain_sweep":
			_play("curtain_sweep")
			_shake_camera(0.12)
		"curtain_shove":
			_dust_puff(Vector3(float(ev["x"]), 0.1, float(ev["z"])), 6, 0.7)


# --- Readable firecrackers, the crumbling rim, the curtain: shared bits --------

func _build_play_mats() -> void:
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = Color(0.72, 0.6, 0.46, 0.55)
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splinter_mats = [_mat(WOOD[0], 0.15), _mat(WOOD[2].lightened(0.15), 0.15), _mat(Color("5a3a22"), 0.1)]
	_mark_mat = _glow(Color("ff6a2a"), 1.6)
	_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_mat.albedo_color.a = 0.55
	_mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_count_mat = _glow(Color("ffd45a"), 3.0)
	_count_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_count_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat = _glow(Color("ffe08a"), 2.5)
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dash_mesh = SphereMesh.new()
	_dash_mesh.radius = 0.09
	_dash_mesh.height = 0.18
	_dash_mesh.radial_segments = 6
	_dash_mesh.rings = 3


## A flat ring on the boards, radius 1 (scale it), for the landing marks.
func _flat_ring(thick: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.0 - thick
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	tm.material = mat
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## A loose bit flying off: dust grows and fades, splinters fall and spin.
func _add_bit(mesh: Mesh, mat: StandardMaterial3D, at: Vector3, vel: Vector3, life: float, grav: float,
		grow: float) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = at
	add_child(n)
	_bits.append({"node": n, "vel": vel, "left": life, "life": life, "grav": grav, "grow": grow,
		"spin": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9), _rng.randf_range(-9, 9))})


func _step_bits(delta: float) -> void:
	for i in range(_bits.size() - 1, -1, -1):
		var b: Dictionary = _bits[i]
		var n := b["node"] as Node3D
		b["left"] = float(b["left"]) - delta
		if float(b["left"]) <= 0.0:
			n.queue_free()
			_bits.remove_at(i)
			continue
		var v: Vector3 = b["vel"]
		v.y -= float(b["grav"]) * delta
		v *= 1.0 - 1.2 * delta
		b["vel"] = v
		n.position += v * delta
		var k := float(b["left"]) / float(b["life"])  # 1 .. 0
		if float(b["grow"]) > 0.0:
			n.scale = Vector3.ONE * (1.0 + float(b["grow"]) * (1.0 - k)) * clampf(k * 3.0, 0.0, 1.0)
		else:
			n.rotation += (b["spin"] as Vector3) * delta
			n.scale = Vector3.ONE * clampf(k * 4.0, 0.0, 1.0)


func _dust_puff(at: Vector3, count: int, size: float) -> void:
	var m := SphereMesh.new()
	m.radius = 0.35 * size
	m.height = 0.7 * size
	m.radial_segments = 8
	m.rings = 4
	for k in count:
		var dir := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized()
		_add_bit(m, _dust_mat, at + dir * _rng.randf_range(0.0, 0.6 * size),
			dir * _rng.randf_range(0.4, 1.6) + Vector3.UP * _rng.randf_range(0.5, 1.8),
			_rng.randf_range(0.7, 1.3), -0.6, 1.8)


# --- Readable firecrackers ----------------------------------------------------

## A lit bundle's fuse burns down; where it will burst shows as a dotted arc
## down to a ring the size of its burst, with a ring inside tightening to the
## spot as its time runs out.
func _fuse_marks(b: Firecracker, d: Dictionary, shown: Vector3, delta: float) -> void:
	var spark := d["spark"] as Node3D
	var r := Rules.PUPPET_FC_RADIUS
	if b.lit:
		var burning := clampf(b.fuse / Rules.PUPPET_FC_FUSE, 0.0, 1.0)
		spark.position.y = lerpf(r * 1.55, r * 2.3, burning)  # the spark runs down the fuse
	if not b.lit or b.land_in < 0.0:
		_free_marks(d)
		return
	if not d.has("mark"):
		_make_marks(d)
	# Seconds left: the synced one, counted down smoothly between ticks.
	var left := float(d.get("left", b.land_in))
	left = b.land_in if absf(left - b.land_in) > 0.15 else maxf(0.0, lerpf(left - delta, b.land_in, 0.2))
	d["left"] = left
	var mark := d["mark"] as Node3D
	mark.position = Vector3(b.land.x, 0.04, b.land.z)
	var hurry := 1.0 - clampf(left / Rules.PUPPET_FC_FUSE, 0.0, 1.0)
	var count := d["count"] as Node3D
	var shrink := clampf(left / maxf(float(d.get("from", left)), 0.01), 0.0, 1.0)
	if not d.has("from") or left > float(d["from"]):
		d["from"] = maxf(left, 0.3)
	count.scale = Vector3.ONE * maxf(Rules.PUPPET_BURST_RADIUS * shrink, 0.15)
	var beat := 0.5 + 0.5 * sin(_time * lerpf(8.0, 30.0, hurry)) * GameSettings.current().flash_scale()
	(d["count_mat"] as StandardMaterial3D).albedo_color.a = lerpf(0.5, 1.0, beat * hurry + (1.0 - hurry) * 0.5)
	(d["edge"] as Node3D).scale = Vector3.ONE * Rules.PUPPET_BURST_RADIUS * (1.0 + 0.03 * beat)
	# The dotted arc: the flight's own parabola from here down to the spot.
	var dashes: Array = d["dashes"]
	var y0 := shown.y
	var ly := b.land.y
	var t_all := maxf(left, 0.05)
	var vy := (ly - y0 + 0.5 * Rules.GRAVITY * t_all * t_all) / t_all
	var from := Vector2(shown.x, shown.z)
	var to := Vector2(b.land.x, b.land.z)
	var slide := fmod(_time * 2.0, 1.0)  # the dashes creep along the path
	for k in dashes.size():
		var u := (float(k) + slide) / float(dashes.size())
		var t := u * t_all
		var p := from.lerp(to, u)
		var dash := dashes[k] as Node3D
		dash.position = Vector3(p.x, maxf(y0 + vy * t - 0.5 * Rules.GRAVITY * t * t, 0.05) + 0.15, p.y)
		dash.visible = from.distance_to(to) > 0.6 or y0 > 0.5


func _make_marks(d: Dictionary) -> void:
	var mark := Node3D.new()
	add_child(mark)
	var edge := _flat_ring(0.06, _mark_mat)
	edge.scale = Vector3.ONE * Rules.PUPPET_BURST_RADIUS
	mark.add_child(edge)
	var cm := _count_mat.duplicate() as StandardMaterial3D
	var count := _flat_ring(0.12, cm)
	count.position.y = 0.02
	mark.add_child(count)
	var dot := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.28
	dm.bottom_radius = 0.28
	dm.height = 0.02
	dm.material = _mark_mat
	dot.mesh = dm
	mark.add_child(dot)
	var dashes: Array = []
	for k in 14:
		var dash := MeshInstance3D.new()
		dash.mesh = _dash_mesh
		dash.material_override = _arc_mat
		dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dash)
		dashes.append(dash)
	d["mark"] = mark
	d["edge"] = edge
	d["count"] = count
	d["count_mat"] = cm
	d["dashes"] = dashes


func _free_marks(d: Dictionary) -> void:
	if not d.has("mark"):
		return
	(d["mark"] as Node3D).queue_free()
	for dash: Node3D in d["dashes"]:
		dash.queue_free()
	for k: String in ["mark", "edge", "count", "count_mat", "dashes", "left", "from"]:
		d.erase(k)


# --- The Crumbling rim --------------------------------------------------------

const RIM_FALL_TIME := 2.6
## A board cracks once the true rim (arena_radius) is this far into it (a
## share of its width, each board its own between x and y), so the floor and
## the boards drawn never disagree by more than that.
const RIM_CRACK_DEPTH := Vector2(0.15, 0.4)
## A warning lapses this long after the rim should have reached its boards
## (a boss_floor that was rolled back): they stop shaking and stay.
const RIM_WARN_SLACK := 1.0

## "boss_floor": the boards from r out to from are going. They creak, shake
## and shed dust for its warning; each cracks once the real rim has eaten
## into it (_step_rim).
func _rim_warn(r: float, from: float, w: float, _boss: Vector2) -> void:
	var shrink := maxf(from - r, 0.0) / Rules.BOSS_FLOOR_SHRINK_SPEED
	_play("stage_creak")
	for i in _sectors.size():
		if _sector_inner[i] < r - 0.01 or _sector_inner[i] >= from - 0.01 or _sector_drop[i] >= 0.0:
			continue
		_sector_warned_at[i] = _time
		_sector_crack_at[i] = _time + w + shrink + RIM_WARN_SLACK


func _sector_centre(i: int) -> Vector3:
	var s := _sectors[i]
	return to_local(s.global_position) if s.is_inside_tree() else s.position


func _step_rim(arena_radius: float, delta: float) -> void:
	var grew := arena_radius > _last_r + 0.5  # a new Round: the whole stage again
	_last_r = arena_radius
	var shaking := false
	for i in _sectors.size():
		var s := _sectors[i]
		var gives := _sector_outer[i] - _sector_depth[i] * (_sector_outer[i] - _sector_inner[i])
		if grew or (_sector_drop[i] < 0.0 and _sector_crack_at[i] != INF and _time >= _sector_crack_at[i]
				and arena_radius > gives):
			_sector_crack_at[i] = INF  # a new Round, or a warning the rim never followed: it stays
			_sector_warned_at[i] = INF
		if grew or (arena_radius > gives and _sector_drop[i] < 0.0 and _sector_crack_at[i] == INF):
			_sector_drop[i] = -1.0
			s.transform = Transform3D(_sector_basis[i], _sector_home[i])
			s.visible = true
			continue
		if _sector_drop[i] < 0.0:
			var due := arena_radius <= gives + 0.001
			if not due:
				# Warned: it creaks and shakes, harder as the rim nears it.
				var near := clampf((_sector_outer[i] - arena_radius) / maxf(_sector_outer[i] - gives, 0.01), 0.0, 1.0)
				var k := maxf(clampf((_time - _sector_warned_at[i]) / 1.5, 0.0, 1.0) * 0.6, near)
				var amp := 0.02 + 0.07 * k * k
				var wobble := Basis.from_euler(Vector3(sin(_time * 31.0 + i), 0.0, cos(_time * 37.0 + i)) * amp * 0.5)
				s.transform = Transform3D(wobble * _sector_basis[i], _sector_home[i]
					+ Vector3(sin(_time * 53.0 + i), sin(_time * 71.0 + i * 2.0) * 0.6, cos(_time * 47.0 + i)) * amp)
				shaking = true
				continue
			_crack(i)
		if _sector_drop[i] > RIM_FALL_TIME:
			s.visible = false
			continue
		_sector_drop[i] += delta
		var t := _sector_drop[i]
		# It tips over its outer edge, then drops away spinning into the night.
		var tip := minf(t / 0.35, 1.0)
		var out := _sector_out[i]
		var hinge := Vector3.UP.cross(out).normalized() if out.length() > 0.01 else Vector3.RIGHT
		var turn := Basis.from_euler(_sector_spin[i] * maxf(t - 0.15, 0.0)) * Basis(hinge, 0.5 * tip)
		var fade := maxf(clampf((RIM_FALL_TIME - t) / 0.6, 0.0, 1.0), 0.01)
		s.transform = Transform3D(turn * _sector_basis[i].scaled(Vector3.ONE * fade),
			_sector_home[i] + out * t * 1.6 + Vector3.DOWN * (0.3 * tip + 9.0 * maxf(t - 0.2, 0.0) ** 2))
	if shaking:
		_dust_left -= delta
		if _dust_left <= 0.0:
			_dust_left = 0.12
			_rim_dust()


## A little dust from under one of the shaking boards.
func _rim_dust() -> void:
	var shaking: Array[int] = []
	for i in _sectors.size():
		if _sector_drop[i] < 0.0 and _sector_crack_at[i] != INF:
			shaking.append(i)
	if shaking.is_empty():
		return
	var i := shaking[_rng.randi() % shaking.size()]
	var c := _sector_centre(i)
	_dust_puff(Vector3(c.x, -0.15, c.z), 2, 0.6)
	if _rng.randf() < 0.25:
		_play("stage_creak", -6.0, _rng.randf_range(0.85, 1.15))


## A board cracks: splinters and dust fly, and it starts to tumble away.
func _crack(i: int) -> void:
	_sector_drop[i] = 0.0
	_sector_crack_at[i] = INF
	var c := _sector_centre(i)
	var out := Vector3(c.x, 0.0, c.z).normalized()
	_sector_out[i] = out
	_sector_spin[i] = Vector3(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-2.5, 2.5))
	_play("stage_crack", 0.0, _rng.randf_range(0.9, 1.1))
	_shake_camera(0.1)
	var splinter := BoxMesh.new()
	splinter.size = Vector3(0.08, 0.06, 0.55)
	for k in 10:
		var dir := (out * _rng.randf_range(0.3, 1.0) + Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(-0.8, 0.8))).normalized()
		_add_bit(splinter, _splinter_mats[k % _splinter_mats.size()],
			c + Vector3(_rng.randf_range(-0.6, 0.6), 0.1, _rng.randf_range(-0.6, 0.6)),
			dir * _rng.randf_range(2.0, 5.0) + Vector3.UP * _rng.randf_range(2.5, 6.0), _rng.randf_range(0.9, 1.5), 16.0, 0.0)
	_dust_puff(Vector3(c.x, 0.0, c.z), 5, 1.0)


# --- Sweeping curtains --------------------------------------------------------

const CURTAIN_HIGH := 2.6  ## the drape's height (low enough not to hide fighters for long)
const CURTAIN_RAIL := 3.4  ## the rail above the boards
const CURTAIN_FOLDS := 18

func _build_curtain() -> void:
	_curtain = Node3D.new()
	_curtain.name = "Curtain"
	add_child(_curtain)
	_curtain_lane_mat = StandardMaterial3D.new()
	_curtain_lane_mat.albedo_color = Color(0.75, 0.08, 0.06, 0.3)
	_curtain_lane_mat.emission_enabled = true
	_curtain_lane_mat.emission = Color("ff3a20")
	_curtain_lane_mat.emission_energy_multiplier = 0.6
	_curtain_lane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_curtain_lane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_curtain_lane_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_curtain_lane = MeshInstance3D.new()
	_curtain_lane.mesh = ImmediateMesh.new()
	_curtain_lane.material_override = _curtain_lane_mat
	_curtain_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_curtain.add_child(_curtain_lane)
	# Gold chevrons down the lane, pointing the way it will sweep.
	var chev := PrismMesh.new()
	chev.size = Vector3(1.1, 0.7, 0.02)
	chev.material = _count_mat
	for k in 5:
		var c := MeshInstance3D.new()
		c.mesh = chev
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_curtain.add_child(c)
		_curtain_chevrons.append(c)
	# The rail and the drape hang from it (local x along the lane).
	_curtain_rail = MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.09
	rm.bottom_radius = 0.09
	rm.height = 1.0
	rm.radial_segments = 8
	rm.material = _gold_mat
	_curtain_rail.mesh = rm
	_curtain_rail.rotation.z = PI * 0.5
	_curtain_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_curtain.add_child(_curtain_rail)
	_curtain_drape = Node3D.new()
	_curtain.add_child(_curtain_drape)
	var velvet := _mat(Color("a3121a"), 0.35)
	var velvet_dark := _mat(Color("6e0b12"), 0.3)
	var fold := CylinderMesh.new()
	fold.top_radius = 0.5
	fold.bottom_radius = 0.56
	fold.height = CURTAIN_HIGH
	fold.radial_segments = 10
	for k in CURTAIN_FOLDS:
		var f := MeshInstance3D.new()
		f.mesh = fold
		f.material_override = velvet if k % 2 == 0 else velvet_dark
		f.scale = Vector3(1.15 / CURTAIN_FOLDS, 1.0, 0.6)
		f.position = Vector3((float(k) + 0.5) / CURTAIN_FOLDS - 0.5, CURTAIN_HIGH * 0.5, 0.0)
		_curtain_drape.add_child(f)
	var fringe := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.0, 0.16, 0.42)
	fm.material = _gold_mat
	fringe.mesh = fm
	fringe.position.y = 0.1
	_curtain_drape.add_child(fringe)
	# A gold-trimmed valance along the top: what reads from the camera above.
	var valance := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(1.0, 0.45, 0.9)
	vm.material = _mat(Color("7a0d14"), 0.4)
	valance.mesh = vm
	valance.position.y = CURTAIN_HIGH + 0.15
	_curtain_drape.add_child(valance)
	var trim := MeshInstance3D.new()
	var trm := BoxMesh.new()
	trm.size = Vector3(1.0, 0.08, 0.5)
	trm.material = _gold_mat
	trim.mesh = trm
	trim.position.y = CURTAIN_HIGH + 0.4
	_curtain_drape.add_child(trim)
	_curtain.visible = false


## The lane's strip on the boards, cut to the stage's circle, in the
## curtain's frame (x along the lane, z = -offset along its normal).
func _lane_mesh(im: ImmediateMesh, o: float, w: float, radius: float) -> void:
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 32
	for k in steps:
		var xs: Array[float] = [lerpf(-radius, radius, float(k) / steps), lerpf(-radius, radius, float(k + 1) / steps)]
		var lo: Array[float] = []
		var hi: Array[float] = []
		for x: float in xs:
			var h := sqrt(maxf(radius * radius - x * x, 0.0))
			lo.append(maxf(o - w, -h))
			hi.append(minf(o + w, h))
		if lo[0] >= hi[0] and lo[1] >= hi[1]:
			continue
		var a := Vector3(xs[0], 0.03, -lo[0])
		var b := Vector3(xs[0], 0.03, -maxf(hi[0], lo[0]))
		var c := Vector3(xs[1], 0.03, -maxf(hi[1], lo[1]))
		var d := Vector3(xs[1], 0.03, -lo[1])
		for v: Vector3 in [a, c, b, a, d, c]:
			im.surface_add_vertex(v)
	im.surface_end()


## The curtain from the synced stage: its lane marked while warned, the drape
## lowering at the start edge, then sweeping across to the far edge, then
## rising away.
func _sync_curtain(stage: PuppetStage, arena_radius: float, delta: float) -> void:
	var on := stage.curtain_warn > 0.0 or stage.curtain_sweep > 0.0
	if not on and not _curtain_was and (_curtain == null or not _curtain.visible):
		return
	if _curtain == null:
		_build_curtain()
	var n := stage.curtain_n
	var along := Vector2(-n.y, n.x)
	var w := Rules.PUPPET_CURTAIN_HALF_WIDTH
	if on and not _curtain_was:
		_curtain_shown = stage.curtain_o - stage.curtain_dir * w
		_curtain_drop = 0.0
	_curtain_was = on
	_curtain.visible = true
	# The drape: down during the mark, across in the sweep, up after.
	var target := stage.curtain_line() if stage.curtain_sweep > 0.0 else (
		stage.curtain_o - stage.curtain_dir * w if on else stage.curtain_o + stage.curtain_dir * w)
	_curtain_shown = lerpf(_curtain_shown, target, 1.0 - exp(-30.0 * delta))
	if on:
		_curtain_drop = minf(1.0, _curtain_drop + delta / (Rules.PUPPET_CURTAIN_WARN * 0.7))
	else:
		_curtain_drop = maxf(0.0, _curtain_drop - delta / 0.6)
		if _curtain_drop <= 0.0:
			_curtain.visible = false
			return
	var yaw := -along.angle()  # local +x along the lane
	_curtain.rotation = Vector3(0.0, yaw, 0.0)
	_curtain.position = Vector3.ZERO
	# Positions below are in the curtain's frame: x along the lane, z = -offset along n.
	var half_at := func(off: float) -> float: return sqrt(maxf(arena_radius * arena_radius - off * off, 1.0))
	var lane_half: float = half_at.call(absf(stage.curtain_o) + w * 0.5)
	_curtain_lane.visible = stage.curtain_warn > 0.0 or stage.curtain_sweep > 0.0
	if _curtain_lane.visible:
		_lane_mesh(_curtain_lane.mesh as ImmediateMesh, stage.curtain_o, w, arena_radius)
	var beat := 0.5 + 0.5 * sin(_time * 14.0) * GameSettings.current().flash_scale()
	_curtain_lane_mat.albedo_color.a = 0.18 + 0.2 * beat if stage.curtain_warn > 0.0 else 0.12
	for k in _curtain_chevrons.size():
		var c := _curtain_chevrons[k]
		c.visible = stage.curtain_warn > 0.0
		var x := lerpf(-lane_half * 0.7, lane_half * 0.7, float(k) / maxf(_curtain_chevrons.size() - 1, 1))
		var creep := fmod(_time * 1.5 + float(k) * 0.3, 1.0) - 0.5
		c.position = Vector3(x, 0.06, -(stage.curtain_o + stage.curtain_dir * w * creep))
		# Flat on the boards, its tip pointing along n * dir.
		c.rotation = Vector3(-PI * 0.5, 0.0, PI if stage.curtain_dir < 0.0 else 0.0)
	var drape_half: float = half_at.call(absf(_curtain_shown)) - 0.3
	var hang := CURTAIN_RAIL + 6.0 * (1.0 - _curtain_drop) * (1.0 - _curtain_drop)
	_curtain_rail.position = Vector3(0.0, hang, -_curtain_shown)
	_curtain_rail.scale = Vector3(1.0, drape_half * 2.0 + 0.6, 1.0)
	_curtain_drape.position = Vector3(0.0, hang - CURTAIN_RAIL + 0.05, -_curtain_shown)
	_curtain_drape.scale = Vector3(drape_half * 2.0, 1.0, 1.0)
	# The velvet ripples as it moves.
	var moving := stage.curtain_sweep > 0.0
	var k2 := 0
	for f: Node3D in _curtain_drape.get_children():
		if f is MeshInstance3D and (f as MeshInstance3D).mesh is CylinderMesh:
			f.rotation.z = sin(_time * (9.0 if moving else 2.0) + k2 * 0.9) * (0.12 if moving else 0.03) * -stage.curtain_dir
			k2 += 1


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


# --- The backdrop -------------------------------------------------------------
# The match camera looks steeply down, so what shows round the stage is what
# lies below and beside it: the theatre's red curtains and pillars falling away
# into a sea of night cloud, lit warm from beneath by a town keeping New Year
# far below (seen through the gaps), with giant lanterns hung from the sky on
# thin green cables, as if LAO-9000 works the whole theatre. The low victory
# camera also sees the moon and the stars. All of it is painted by shaders
# on a few big planes and cards (no image files), unshaded, and darker and
# softer than the stage, so the boards, the fighters, the Nian and the paper
# screen stay the brightest and sharpest things in view.

## The town far below: its height, and how far it reaches.
const TOWN_Y := -120.0
const TOWN_SIZE := 760.0
## Cloud sheets: [height, coverage, alpha, drift x, drift z, noise scale].
const CLOUDS: Array[Array] = [
	[-78.0, 0.40, 0.92, 0.35, 0.12, 0.012],
	[-52.0, 0.47, 0.85, -0.55, 0.2, 0.018],
	[-30.0, 0.58, 0.6, 0.8, -0.25, 0.026],
]
## Giant lanterns hung from the sky on green cables, round the sides and the
## back (x, y, z of the lantern's hook; never over the stage).
const HUNG_LANTERNS: Array[Vector3] = [Vector3(-40.0, -30.0, -2.0), Vector3(43.0, -34.0, 4.0),
	Vector3(-34.0, -42.0, 28.0), Vector3(36.0, -40.0, 30.0), Vector3(-52.0, -46.0, -24.0),
	Vector3(55.0, -48.0, -18.0)]
## Loose cables trailing down out of the sky into the clouds (x, z).
const LOOSE_CABLES: Array[Vector2] = [Vector2(-46.0, 12.0), Vector2(49.0, -6.0), Vector2(-28.0, 40.0)]
## Strings of little lanterns slung between the hung lanterns' cables (from, to).
const LANTERN_STRINGS: Array[Array] = [
	[Vector3(-40.0, -24.0, -2.0), Vector3(-34.0, -36.0, 28.0)],
	[Vector3(43.0, -27.0, 4.0), Vector3(36.0, -34.0, 30.0)],
	[Vector3(-52.0, -38.0, -24.0), Vector3(-40.0, -24.0, -2.0)],
	[Vector3(55.0, -40.0, -18.0), Vector3(43.0, -27.0, 4.0)],
]
## Where the cables hang from: high above, out of the match camera's sight.
const CABLE_TOP := 90.0
## The curtains each side of the paper screen: their inner and outer edge
## (x), how far back they hang (z), their top and hem (y), where they are tied
## back (y), and how many pleats.
const CURTAIN_INNER := 14.2
const CURTAIN_OUTER := 23.5
const CURTAIN_Z := -19.5
const CURTAIN_TOP := 30.0
const CURTAIN_HEM := -9.0
const CURTAIN_TIE := 0.5
const CURTAIN_PLEATS := 8

const TOWN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 ground_col : source_color;
uniform vec4 roof_col : source_color;
uniform vec4 window_col : source_color;
uniform vec4 lamp_col : source_color;
uniform vec4 glow_col : source_color;
uniform vec4 haze_col : source_color;
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	// Where the town is: quarters and villages, dark country between them.
	float town = smoothstep(0.47, 0.66, fbm(p * 0.008 + vec2(3.1, 7.7)));
	float dense = smoothstep(0.5, 0.78, fbm(p * 0.022 + vec2(9.2, 1.3)));
	vec3 col = ground_col.rgb * (0.75 + 0.5 * noise(p * 0.04));
	// Rooftops: soft, uneven dark patches along the wandering lanes, never a grid.
	vec2 w = p + (vec2(fbm(p * 0.015), fbm(p * 0.015 + 4.7)) - 0.5) * 40.0;
	float roofs = smoothstep(0.45, 0.65, noise(w * 0.18)) * smoothstep(0.3, 0.6, noise(w * 0.07 + 3.0));
	col = mix(col, roof_col.rgb, roofs * town * 0.6);
	// Faint lanes: a wandering, broken trace between the houses.
	vec2 edge = (0.5 - abs(fract(w / vec2(17.0, 13.0)) - 0.5)) * vec2(17.0, 13.0);
	float lane = (1.0 - smoothstep(0.15, 0.6, min(edge.x, edge.y))) * smoothstep(0.55, 0.72, noise(w * 0.07)) * town;
	col += lamp_col.rgb * lane * 0.12;
	// Window lights scattered through the quarters, thick where it is busy.
	vec2 wc = floor(p / 2.4);
	vec2 at = (vec2(hash(wc + 2.1), hash(wc + 7.7)) * 0.7 + 0.15) * 2.4;
	float d = length(p - wc * 2.4 - at);
	float on = step(1.0 - town * (0.08 + 0.5 * dense), hash(wc + 4.4));
	float flick = 0.8 + 0.2 * sin(TIME * (0.4 + 1.2 * hash(wc)) + hash(wc + 3.0) * 6.28);
	float win = on * ((1.0 - smoothstep(0.1, 0.24, d)) * 0.9 + exp(-d * 1.8) * 0.22) * flick;
	col += mix(window_col.rgb, lamp_col.rgb, step(0.72, hash(wc + 9.1))) * win;
	// Lantern-lit courts glowing softly here and there.
	vec2 gc = floor(p / 20.0);
	vec2 gp = (vec2(hash(gc + 0.5), hash(gc + 1.7)) * 0.3 + 0.35) * 20.0;
	float gd = length(p - gc * 20.0 - gp);  // under 7 m, so it never meets its cell's edge
	float glow = step(0.62, hash(gc + 3.3)) * town * (1.0 - smoothstep(0.0, 6.5, gd)) * (1.0 - smoothstep(0.0, 6.5, gd));
	col += glow_col.rgb * glow * 0.55;
	// Mist lying over the town, breaking it up, drifting very slowly.
	float mist = smoothstep(0.38, 0.72, fbm(p * 0.011 + vec2(TIME * 0.004, 2.0)));
	col = mix(col, haze_col.rgb, mist * 0.75);
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	col = mix(col, haze_col.rgb, 0.25 + 0.7 * smoothstep(130.0, 400.0, dist));
	ALBEDO = col;
}
""" % Backdrop.NOISE_LIB

## A sheet of night cloud, seen from above: moonlit where it heaps up toward
## the moon, dark in its body, and warm at its thin edges where the town's
## light comes up through it; fading into the haze far off.
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 top_col : source_color;
uniform vec4 shade_col : source_color;
uniform vec4 under_col : source_color;
uniform vec4 haze_col : source_color;
uniform float coverage = 0.5;
uniform float alpha_max = 0.85;
uniform float scale = 0.02;
uniform vec2 drift = vec2(0.3, 0.1);
uniform vec2 moon_dir = vec2(-0.55, -0.83);
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = (wpos.xz + drift * TIME) * scale;
	float n = fbm(p);
	float body = smoothstep(coverage - 0.1, coverage + 0.16, n);
	float thick = smoothstep(coverage, coverage + 0.3, n);
	float lit = clamp((n - fbm(p - moon_dir * 0.06)) * 7.0 + 0.45, 0.0, 1.0);
	vec3 col = mix(under_col.rgb, shade_col.rgb, smoothstep(0.0, 0.55, thick));
	col = mix(col, top_col.rgb, lit * thick * 0.85);
	col *= 0.88 + 0.12 * noise(p * vec2(11.0, 2.5));
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	col = mix(col, haze_col.rgb, smoothstep(100.0, 320.0, dist) * 0.85);
	ALBEDO = col;
	ALPHA = body * alpha_max * (1.0 - smoothstep(280.0, 370.0, length(wpos.xz)));
}
""" % Backdrop.NOISE_LIB

## Backdrop: a deep indigo night, warm plum toward the horizon; the stage
## floats in it, so the valley is hidden. The theatre's lamps light the stage
## warm, the night's ambient is cool and violet.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("0a0c22"),
		"sky_horizon": Color("4a2a52"),
		"haze": Color("231d3c"),
		"deep": Color("17132c"),
		"mist": Color("575282"),
		"mist_shade": Color("231f40"),
		"karst": Color("2a2a44"),
		"karst_top": Color("1c2236"),
		"rock": Color("1e1a26"),
		"rock_top": Color("2a2436"),
		"lacquer": Color("6e1a1c"),
		"gold": Color("b8863a"),
		"tile": Color("1a1a2a"),
		"leaf": Color("d23a2a"),  # red firecracker paper drifting down
		"glow": Color(0.5, 0.3, 0.15),
		"depths": false,
		"lake": false,
		"fog_begin": 70.0,
		"fog_end": 320.0,
		"fog_density": 0.45,
		"ambient": Color(0.46, 0.45, 0.72),
		"ambient_energy": 0.75,
		"sun": Color("ffd9a8"),
		"sun_energy": 0.92,
	}


func build_backdrop(bd: Backdrop) -> void:
	var haze := bd.colour("haze")
	var full := GameSettings.particle_density() >= 1.0  # the graphics quality preset
	_build_town(bd, haze)
	for c: Array in CLOUDS if full else CLOUDS.slice(1):
		_cloud_sheet(bd, c, haze)
	_build_proscenium(bd, haze)
	_build_hung_lanterns(bd, full)
	_build_night_sky(bd)
	_sky_lanterns(bd, 14)


func _build_town(bd: Backdrop, haze: Color) -> void:
	var sh := Shader.new()
	sh.code = TOWN_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("ground_col", Color("0e0c1e"))
	m.set_shader_parameter("roof_col", Color("1c1832"))
	m.set_shader_parameter("window_col", Color("ffb45a"))
	m.set_shader_parameter("lamp_col", Color("ff6a3a"))
	m.set_shader_parameter("glow_col", Color("c8582e"))
	m.set_shader_parameter("haze_col", haze)
	var plane := PlaneMesh.new()
	plane.size = Vector2(TOWN_SIZE, TOWN_SIZE)
	var town := bd.part(bd.layer, plane, m, Vector3(0.0, TOWN_Y, 0.0))
	town.name = "Town"
	town.extra_cull_margin = 10.0


func _cloud_sheet(bd: Backdrop, c: Array, haze: Color) -> void:
	var sh := Shader.new()
	sh.code = CLOUD_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("top_col", Color("a3a0d0"))
	m.set_shader_parameter("shade_col", Color("3a3462"))
	m.set_shader_parameter("under_col", Color("8a4434"))
	m.set_shader_parameter("haze_col", haze)
	m.set_shader_parameter("coverage", float(c[1]))
	m.set_shader_parameter("alpha_max", float(c[2]))
	m.set_shader_parameter("drift", Vector2(float(c[3]), float(c[4])))
	m.set_shader_parameter("scale", float(c[5]))
	var plane := PlaneMesh.new()
	plane.size = Vector2(TOWN_SIZE, TOWN_SIZE)
	bd.part(bd.layer, plane, m, Vector3(0.0, float(c[0]), 0.0)).name = "Clouds"


## A velvet curtain each side of the paper screen, hanging from out of sight,
## tied back with a gold rope at the boards' height and flaring below to
## a gold hem: the theatre's proscenium. Real pleated meshes, lit by the scene
## and the lamp behind the paper, so the folds read from the steep camera.
func _build_proscenium(bd: Backdrop, _haze: Color) -> void:
	var velvet := StandardMaterial3D.new()
	velvet.vertex_color_use_as_albedo = true
	velvet.roughness = 0.85
	velvet.rim_enabled = true
	velvet.rim = 0.25
	velvet.rim_tint = 0.8
	velvet.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side: float in [-1.0, 1.0]:
		var curtain := bd.part(bd.layer, _curtain_mesh(side), velvet, Vector3(0.0, 0.0, CURTAIN_Z))
		curtain.name = "Curtain"


func _tie_v() -> float:
	return (CURTAIN_TOP - CURTAIN_TIE) / (CURTAIN_TOP - CURTAIN_HEM)


## How much of its full width the curtain spans at height v (0 top, 1 hem):
## gathered in at the tie, wider above and below.
func _curtain_width(v: float) -> float:
	var d := (v - _tie_v()) / (0.45 if v < _tie_v() else 0.22)
	return 1.0 - 0.62 * exp(-d * d)


## One curtain: a grid hung from the top, its pleats deeper where it is
## gathered, swept toward its outer edge (side: -1 left, 1 right). Vertex
## colours give the velvet its shading and the gold trim on the inner edge
## and the hem.
func _curtain_mesh(side: float) -> ArrayMesh:
	var cols := CURTAIN_PLEATS * 10
	var rows := 60
	var full := CURTAIN_OUTER - CURTAIN_INNER
	var velvet := Color("521220")
	var deep := Color("22060c")
	var trim := Color("9a7434")
	var pts: Array[PackedVector3Array] = []
	var tints: Array[PackedColorArray] = []
	for r in rows + 1:
		var v := float(r) / rows
		var w := _curtain_width(v)
		var amp := 0.35 + 0.9 * (1.0 - w)
		var row := PackedVector3Array()
		var tint := PackedColorArray()
		for c in cols + 1:
			var u := float(c) / cols  # 0 the inner edge, 1 the outer
			var fold := sin(u * CURTAIN_PLEATS * TAU)
			var from_outer := (1.0 - u) * w * full
			var y := lerpf(CURTAIN_TOP, CURTAIN_HEM, v)
			if v > _tie_v():  # below the tie the inner edge swings out and down
				y -= (1.0 - u) * 1.2 * (v - _tie_v()) / (1.0 - _tie_v())
			row.append(Vector3(side * (CURTAIN_OUTER - from_outer), y, amp * fold))
			var t := velvet.lerp(deep, 0.5 - 0.5 * fold)
			var rope := absi(r - roundi(_tie_v() * rows)) <= 1  # the gold tie-back rope round its waist
			if u < 0.015 or v > 0.975 or rope:
				t = trim.lerp(deep, 0.25 - 0.25 * fold)
			tint.append(t)
		pts.append(row)
		tints.append(tint)
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if side < 0.0:
		order = [0, 2, 1, 0, 3, 2]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		for c in cols:
			var quad: Array[Vector2i] = [Vector2i(c, r), Vector2i(c + 1, r), Vector2i(c + 1, r + 1), Vector2i(c, r + 1)]
			for k in order:
				var q := quad[k]
				st.set_color(tints[q.y][q.x])
				st.add_vertex(pts[q.y][q.x])
	st.generate_normals()
	return st.commit()


## Giant red lanterns hung from the sky on thin green cables round the sides,
## swaying slowly, and a few loose cables trailing down into the clouds.
func _build_hung_lanterns(bd: Backdrop, full: bool) -> void:
	var cable := bd.mat(Color(0.3, 0.8, 0.5, 0.28), Color.BLACK, 0.0, true)
	var red := bd.glow_mat(Color("e0452a"), 1.35)
	var gold := bd.glow_mat(Color("e8a640"), 1.2)
	var n := HUNG_LANTERNS.size() if full else HUNG_LANTERNS.size() - 2
	for i in n:
		var at := HUNG_LANTERNS[i]
		# The whole thing hangs from the cable's top, so it sways from up there.
		var top := Node3D.new()
		top.position = Vector3(at.x, CABLE_TOP, at.z)
		bd.layer.add_child(top)
		var drop := CABLE_TOP - at.y
		var line := bd.part(top, BoxMesh.new(), cable, Vector3(0, -drop * 0.5, 0))
		line.scale = Vector3(0.06, drop, 0.06)
		BackdropScenery.lantern(bd, top, Vector3(0, -drop, 0), bd.rand(3.0, 4.2), red if i % 3 != 2 else gold)
		bd.sway(top, 0.004, bd.rand(0.25, 0.4))
	for i in LOOSE_CABLES.size() if full else 2:
		var at := LOOSE_CABLES[i]
		var bottom := bd.rand(-50.0, -36.0)
		var drop := CABLE_TOP - bottom
		var top := Node3D.new()
		top.position = Vector3(at.x, CABLE_TOP, at.y)
		bd.layer.add_child(top)
		bd.part(top, BoxMesh.new(), cable, Vector3(0, -drop * 0.5, 0)).scale = Vector3(0.05, drop, 0.05)
		bd.sway(top, 0.02, bd.rand(0.2, 0.35))
	# Festival strings of little lanterns slung between the hung lanterns' cables.
	var cord := bd.mat(Color("2a1a14"))
	for st: Array in LANTERN_STRINGS if full else LANTERN_STRINGS.slice(0, 2):
		_lantern_string(bd, st[0] as Vector3, st[1] as Vector3, 7, 3.5, cord, red, gold)


## A cord sagging from a to b with n little lanterns hanging off it, red and
## gold in turn: three draw calls (the cord, and each colour's lanterns).
func _lantern_string(bd: Backdrop, a: Vector3, b: Vector3, n: int, sag: float, cord: Material,
		red: Material, gold: Material) -> void:
	var at := func(t: float) -> Vector3: return a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 16
	var r := 0.06
	for i in segs:
		var p0: Vector3 = at.call(float(i) / segs)
		var p1: Vector3 = at.call(float(i + 1) / segs)
		var side := (p1 - p0).cross(Vector3.UP).normalized() * r
		var up := Vector3.UP * r
		for q: Array in [[side, up], [up, -side], [-side, -up], [-up, side]]:
			var o0 := q[0] as Vector3
			var o1 := q[1] as Vector3
			_quad(st, p0 + o0, p1 + o0, p1 + o1, p0 + o1)
	st.generate_normals()
	bd.part(bd.layer, st.commit(), cord, Vector3.ZERO)
	var body := SphereMesh.new()
	body.radial_segments = 10
	body.rings = 6
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = body
		mm.instance_count = (n + 1 - k) / 2
		for j in mm.instance_count:
			var i := j * 2 + k
			var p: Vector3 = at.call((float(i) + 0.5) / n)
			var size := bd.rand(1.0, 1.3)
			mm.set_instance_transform(j, Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.95, 0.85) * size),
				p + Vector3.DOWN * size * 0.7))
		var lanterns := MultiMeshInstance3D.new()
		lanterns.multimesh = mm
		lanterns.material_override = red if k == 0 else gold
		lanterns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bd.layer.add_child(lanterns)


## For the low victory camera: a big low moon with a soft halo, and stars
## (one draw call), mostly where it looks past the stage.
func _build_night_sky(bd: Backdrop) -> void:
	var moon_at := Vector3(-70.0, 34.0, -120.0)
	var moon := bd.part(bd.layer, SphereMesh.new(), bd.glow_mat(Color("fff1c8"), 2.0), moon_at)
	moon.scale = Vector3.ONE * 11.0
	var halo := QuadMesh.new()
	halo.size = Vector2(46.0, 46.0)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = bd.soft_dot()
	hm.albedo_color = Color(1.0, 0.85, 0.6, 0.35)
	hm.disable_fog = true
	bd.part(bd.layer, halo, hm, moon_at + Vector3(0, 0, 6.0))
	var dot := SphereMesh.new()
	dot.radius = 0.25
	dot.height = 0.5
	dot.radial_segments = 4
	dot.rings = 2
	dot.material = bd.mat(Color("e8ecff"), Color("e8ecff"), 2.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = 140
	for k in mm.instance_count:
		var a := bd.rand(0.0, TAU)
		var d := bd.rand(110.0, 170.0)
		var p := Vector3(cos(a) * d, bd.rand(10.0, 80.0), sin(a) * d)
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * bd.rand(0.6, 1.8)), p))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bd.layer.add_child(stars)


## Sky lanterns let go from the town, rising slowly through the clouds round
## the stage (never over it), warm and dim.
func _sky_lanterns(bd: Backdrop, count: int) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 70.0
	pm.emission_ring_inner_radius = 30.0
	pm.emission_ring_height = 8.0
	pm.direction = Vector3(0.1, 1, 0.05)
	pm.spread = 6.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0.03, 0, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	pm.color_ramp = bd.fade_ramp(Color(0.62, 0.3, 0.12), 0.25)
	bd.particles(Vector3(0, -60.0, 0), count, 40.0, pm, 1.5, Color.WHITE, true)
