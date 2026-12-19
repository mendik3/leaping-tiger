extends SceneTree
## Review sheets for the Golf-Fu course obstacles in GolfFuProps (client only;
## nothing is wired into a course). Each prop stands on a fairway between two
## rails 16 m apart, with the Tiger and a ball (Rules.GONG_BALL_RADIUS) beside
## it for scale. Each prop gets a turntable (front, 3/4, side, back, top), the
## match camera at its real distance (client.gd GONG_CAMERA_POS) with three
## fighters, and its moving part in another state. The still parts are baked
## with ModelKit.merge as the game would. Needs a window:
##   godot --path . --resolution 640x400 --script res://tools/golf_props_shot.gd -- <out dir> [id,id...]
## Writes <out>/<id>.png per prop, <out>/index.png and <out>/stats.txt.

const W := 640
const H := 400
const MATCH_EYE := Vector3(0, 27, 21)
const MATCH_FOV := 32.5
const FAIRWAY := Color("5f8f56")
const RAIL := Color("6e4a30")

var _out := "user://"
var _only: Array[String] = []
var _world: Node3D
var _cam: Camera3D
var _label: Label
var _ground: CSGBox3D
var _subject: Node3D
var _subjects: Array[Dictionary] = []
var _si := -1
var _pi := 0
var _wait := 0
var _shots: Array[Image] = []
var _sheets: Array[Image] = []
var _stats: Array[String] = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		for id in args[1].split(","):
			_only.append(id)
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(W, H)
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("cfd8d6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.8)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	_world.add_child(sun)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.make_current()
	var ravine := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ravine.mesh = plane
	ravine.material_override = ModelKit.mat(Color("2c5a52"))
	ravine.position = Vector3(0, -2.6, 0)
	_world.add_child(ravine)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	var ls := LabelSettings.new()
	ls.font_size = 34
	ls.outline_size = 10
	ls.outline_color = Color(0, 0, 0, 0.85)
	_label.label_settings = ls
	layer.add_child(_label)
	_define()


func _define() -> void:
	_add_subject("mook_jong", "1. Wooden training dummy (mook_jong)", 1.4, func() -> Node3D: return GolfFuProps.mook_jong(),
		[], [
			["arms turned 40 deg", Vector3(2.6, 1.9, -3.6), Vector3(0, 0.8, 0), 34.0,
				func(n: Node3D) -> void: (n.find_child("arms", true, false) as Node3D).rotation.y = deg_to_rad(40.0)],
			["ball inside the 1.2 m sweep", Vector3(-0.6, 1.0, -5.5), Vector3(0.3, 0.8, 0), 34.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0.85, 0.65, -0.85))],
		])
	_add_subject("water_wheel", "2. Bamboo water-wheel over a stream gutter", 2.2, func() -> Node3D: return GolfFuProps.water_wheel(),
		[["slot", Vector3(0, 0, 0), Vector2(GolfFuProps.GUTTER_WIDTH, GolfFuProps.GUTTER_TILE * 2.0)]], [
			["wheel turned 18 deg", Vector3(5.0, 2.2, -3.0), Vector3(0, 1.2, 0), 38.0,
				func(n: Node3D) -> void: (n.find_child("wheel", true, false) as Node3D).rotation.x = deg_to_rad(18.0)],
			["paddles dip in the stream", Vector3(2.4, 0.9, -1.6), Vector3(0, 0.0, 0), 40.0, Callable()],
		])
	_add_subject("taiko_drum", "3. Taiko drum trampoline (skin squashes)", 1.6, func() -> Node3D: return GolfFuProps.taiko_drum(),
		[["cyl", Vector3.ZERO, Vector2(GolfFuProps.TAIKO_RADIUS + 0.08, GolfFuProps.TAIKO_RADIUS + 0.08)]], [
			["skin squashed (scale y 0.15)", Vector3(2.8, 1.3, -2.8), Vector3(0, 0.0, 0), 38.0,
				func(n: Node3D) -> void: (n.find_child("skin", true, false) as Node3D).scale.y = 0.15],
			["crest close-up", Vector3(0, 4.0, 0.6), Vector3.ZERO, 40.0, Callable()],
		])
	_add_subject("dragon_head", "4a. Dragon mouth (jaw open / shut)", 2.6, func() -> Node3D: return GolfFuProps.dragon_head(),
		[], [
			["jaw shut", Vector3(4.6, 2.6, -5.4), Vector3(0, 1.0, -0.4), 38.0,
				func(n: Node3D) -> void: (n.find_child("jaw", true, false) as Node3D).rotation.x = GolfFuProps.DRAGON_JAW_SHUT],
			["mouth: ball rolling in", Vector3(0.9, 1.0, -6.5), Vector3(0, 0.8, -1.0), 34.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0, 0.65, -1.6))],
			["face close-up", Vector3(2.2, 3.6, -5.6), Vector3(0, 2.4, -1.4), 34.0, Callable()],
			["eyes flare (telegraph), jaw shut", Vector3(3.2, 3.4, -6.2), Vector3(0, 1.8, -1.0), 34.0,
				func(n: Node3D) -> void: _flare_eyes(n)],
		])
	_add_subject("dragon_tail", "4b. Dragon tail end (vent spits balls out)", 2.2, func() -> Node3D: return GolfFuProps.dragon_tail(),
		[], [
			["vent: ball coming out", Vector3(1.3, 1.0, -5.4), Vector3(0, 0.9, 0.0), 34.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0, 0.65, -0.6))],
			["head and tail together", Vector3(6.0, 9.0, -9.0), Vector3(0, 0.5, 0), 40.0,
				func(n: Node3D) -> void: _pair_head(n)],
		])
	_add_subject("plank", "5. Plank bridge (6 m over a gap; any length)", 3.2, func() -> Node3D: return GolfFuProps.plank(6.0),
		[["slot", Vector3.ZERO, Vector2(6.0, 4.6)]], [
			["2.6 m and 11 m pieces", Vector3(9.0, 11.0, -9.0), Vector3(10, 0, 0), 44.0, func(n: Node3D) -> void: _more_planks(n)],
			["rope lashing close-up", Vector3(2.4, 1.2, -2.6), Vector3(1.2, -0.1, -0.6), 34.0, Callable()],
		])
	_add_subject("koi_pond", "6. Koi pond edge (round r 3 m; oval 5 x 3 m)", 3.6, func() -> Node3D: return _ponds(),
		[["cyl", Vector3.ZERO, Vector2(2.87, 2.87)], ["cyl", Vector3(14, 0, 0), Vector2(4.87, 2.87)]], [
			["oval pond, seed 3", Vector3(14, 11.0, 6.0), Vector3(14, 0, 0), 44.0, Callable()],
			["rim, pads and koi close-up", Vector3(2.2, 2.6, -4.6), Vector3(0.6, -0.2, -1.2), 36.0, Callable()],
		])
	_add_subject("gutter", "7. Stream gutter tiles (stone; bamboo)", 2.4, func() -> Node3D: return _gutter_run("stone"),
		_gutter_holes(), [
			["bamboo style", Vector3(12.5, 3.2, -4.6), Vector3(10, -0.2, 0.0), 38.0, Callable()],
			["bent tiles (stone, bamboo)", Vector3(5, 20, 10.0), Vector3(5, 0, -4.0), 44.0, Callable()],
			["stone tile close-up", Vector3(1.9, 1.3, -2.4), Vector3(0, -0.2, 0.2), 38.0, Callable()],
		])


## A subject: id, title, its radius (turntable distance), builder, ground holes, extra panels.
func _add_subject(id: String, title: String, size: float, make: Callable, holes: Array, extra: Array) -> void:
	if not _only.is_empty() and not _only.has(id):
		return
	var c := Vector3(0, size * 0.3, 0)
	var panels: Array = [
		["front", Vector3(0, size * 0.9, -size * 3.0), c, 34.0, Callable()],
		["3/4", Vector3(size * 2.2, size * 1.5, -size * 2.2), c, 34.0, Callable()],
		["side", Vector3(size * 3.0, size * 0.9, 0), c, 34.0, Callable()],
		["back", Vector3(-size * 0.6, size * 1.1, size * 3.0), c, 34.0, Callable()],
		["top", Vector3(0, size * 4.2, 0.01), Vector3.ZERO, 34.0, Callable()],
		["match camera, with three fighters", MATCH_EYE, Vector3(0, 0, 0.5), MATCH_FOV,
			func(n: Node3D) -> void: _crowd(n, size)],
	]
	panels.append_array(extra)
	_subjects.append({"id": id, "title": title, "size": size, "make": make, "holes": holes, "panels": panels})


func _process(_delta: float) -> bool:
	if _si >= _subjects.size():
		return true
	if _si < 0 or _pi >= (_subjects[_si]["panels"] as Array).size():
		if _si >= 0:
			_save_sheet(_subjects[_si])
		_si += 1
		_pi = 0
		if _si >= _subjects.size():
			_save_index()
			return true
		_setup(_subjects[_si])
		_wait = 10
		return false
	var s: Dictionary = _subjects[_si]
	var panel: Array = (s["panels"] as Array)[_pi]
	if _wait == 3:
		_reset_states()
		var state: Callable = panel[4]
		if state.is_valid():
			state.call(_subject)
		_cam.fov = float(panel[3])
		_cam.look_at_from_position(panel[1], panel[2])
		_label.text = "%s  -  %s" % [String(s["title"]), String(panel[0])]
	if _wait > 0:
		_wait -= 1
		return false
	var shot := root.get_viewport().get_texture().get_image()
	if shot.get_size() != Vector2i(W, H):  # a HiDPI window renders at twice the size
		shot.resize(W, H, Image.INTERPOLATE_LANCZOS)
	_shots.append(shot)
	_pi += 1
	_wait = 4
	return false


func _setup(s: Dictionary) -> void:
	if _subject != null:
		_subject.free()
	if _ground != null:
		_ground.free()
	_shots.clear()
	_ground = CSGBox3D.new()
	_ground.size = Vector3(60, 0.5, 60)
	_ground.position = Vector3(5, -0.25, 0)
	_ground.material = ModelKit.mat(FAIRWAY)
	_world.add_child(_ground)
	for hole: Array in s["holes"]:
		_hole(hole)
	_subject = Node3D.new()
	_world.add_child(_subject)
	var prop := (s["make"] as Callable).call() as Node3D
	prop.name = "Prop"
	_subject.add_child(prop)
	var size := float(s["size"])
	_stat(String(s["id"]), prop)
	# Rails 16 m apart (the widest fairway), and the scale pair beside the prop.
	for x: float in [-8.0, 8.0]:
		ModelKit.part(_subject, ModelKit.box(Vector3(0.22, 0.36, 40)), ModelKit.mat(RAIL), Vector3(x, 0.18, 0))
	_fighter(_subject, "tiger", Vector3(-size - 1.0, 0, -0.6), PI + 0.5)
	_ball(_subject, Vector3(-size - 1.0, Rules.GONG_BALL_RADIUS, 1.0), 1)


func _reset_states() -> void:
	var prop := _subject.get_node("Prop")
	for n: String in ["arms", "wheel", "jaw"]:
		var p := prop.find_child(n, true, false) as Node3D
		if p != null:
			p.rotation = Vector3.ZERO
	var skin := prop.find_child("skin", true, false) as Node3D
	if skin != null:
		skin.scale = Vector3.ONE
	for c in _subject.get_children():
		if c.has_meta("extra"):
			c.free()


func _hole(hole: Array) -> void:
	var at: Vector3 = hole[1]
	var size: Vector2 = hole[2]
	var cut: CSGShape3D
	if String(hole[0]) == "cyl":
		var cyl := CSGCylinder3D.new()
		cyl.radius = 1.0
		cyl.height = 1.0
		cyl.sides = 48
		cyl.scale = Vector3(size.x, 1, size.y)
		cut = cyl
	else:
		var b := CSGBox3D.new()
		b.size = Vector3(size.x, 1.0, size.y)
		if hole.size() > 3:
			b.rotation.y = float(hole[3])
		cut = b
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	cut.position = at - _ground.position
	_ground.add_child(cut)


func _fighter(parent: Node3D, animal: String, at: Vector3, yaw: float) -> void:
	var scene := load("res://assets/fighters/%s.glb" % animal) as PackedScene
	if scene == null:
		return
	var f := scene.instantiate() as Node3D
	f.position = at
	f.rotation.y = yaw
	parent.add_child(f)


func _ball(parent: Node3D, at: Vector3, slot: int) -> Node3D:
	var ball := ModelKit.part(parent, ModelKit.sphere(Rules.GONG_BALL_RADIUS), ModelKit.mat(UiStyle.SLOT_COLORS[slot]), at)
	var seam := ModelKit.mat(Color("fff3ce"))
	for rot: Vector3 in [Vector3(PI / 2.0, 0, 0), Vector3(0, 0, PI / 2.0)]:
		var ring := TorusMesh.new()
		ring.inner_radius = Rules.GONG_BALL_RADIUS - 0.025
		ring.outer_radius = Rules.GONG_BALL_RADIUS + 0.025
		ModelKit.part(ball, ring, seam, Vector3.ZERO, rot)
	return ball


## Two more fighters for the match camera's panel.
func _crowd(n: Node3D, size: float) -> void:
	var holder := Node3D.new()
	holder.set_meta("extra", true)
	n.add_child(holder)
	_fighter(holder, "rabbit", Vector3(size + 1.2, 0, 2.2), 2.6)
	_fighter(holder, "bear", Vector3(size + 1.4, 0, -2.4), -2.4)


func _flare_eyes(n: Node3D) -> void:
	(n.find_child("jaw", true, false) as Node3D).rotation.x = GolfFuProps.DRAGON_JAW_SHUT
	for e: String in ["eye_l", "eye_r"]:
		var eye := n.find_child(e, true, false) as MeshInstance3D
		(eye.material_override as StandardMaterial3D).emission_energy_multiplier = 6.0


func _extra_ball(n: Node3D, at: Vector3) -> void:
	_ball(n, at, 2).set_meta("extra", true)


func _pair_head(n: Node3D) -> void:
	var head := GolfFuProps.dragon_head()
	head.position = Vector3(-5.5, 0, 2.5)
	head.rotation.y = PI
	head.set_meta("extra", true)
	n.add_child(head)


func _more_planks(n: Node3D) -> void:
	var holder := Node3D.new()
	holder.set_meta("extra", true)
	n.add_child(holder)
	var short := GolfFuProps.plank(2.6)
	short.position = Vector3(7, 0.6, 0)
	holder.add_child(short)
	var long := GolfFuProps.plank(11.0)
	long.position = Vector3(12, 0.6, 0)
	holder.add_child(long)


## The round pond at the middle, and an oval one off to the side.
func _ponds() -> Node3D:
	var holder := GolfFuProps.koi_pond(3.0, 3.0)
	var oval := GolfFuProps.koi_pond(5.0, 3.0, 6, 9, 3)
	oval.position = Vector3(14, 0, 0)
	holder.add_child(oval)
	return holder


## Three straight stone tiles along Z at x = 0, three straight bamboo tiles at
## x = 10, and a bent run (one straight, two bent 30 deg) of each further on.
func _gutter_run(_style: String) -> Node3D:
	var holder := Node3D.new()
	for spec: Array in _gutter_layout():
		var g := GolfFuProps.gutter(GolfFuProps.GUTTER_TILE, String(spec[0]), float(spec[2]))
		g.transform = spec[1]
		holder.add_child(g)
	return holder


func _gutter_layout() -> Array:
	var out: Array = []
	for run: Array in [["stone", Vector3(0, 0, 3.0)], ["bamboo", Vector3(10, 0, 3.0)]]:
		var at := Transform3D(Basis.IDENTITY, run[1])
		for i in 3:
			out.append([run[0], at, 0.0])
			at = at * GolfFuProps.gutter_end()
	for run: Array in [["stone", Vector3(3, 0, -5.0)], ["bamboo", Vector3(8, 0, -5.0)]]:
		var at := Transform3D(Basis.IDENTITY, run[1])
		for bend: float in [0.0, deg_to_rad(30.0), deg_to_rad(30.0)]:
			out.append([run[0], at, bend])
			at = at * GolfFuProps.gutter_end(GolfFuProps.GUTTER_TILE, bend)
	return out


## Slots in the ground under every gutter tile, slice by slice.
func _gutter_holes() -> Array:
	var out: Array = []
	for spec: Array in _gutter_layout():
		var start: Transform3D = spec[1]
		var bend := float(spec[2])
		for k in 8:
			var s := GolfFuProps.GUTTER_TILE * (k + 0.5) / 8.0
			var xf := start * GolfFuProps._arc(GolfFuProps.GUTTER_TILE, bend, s)
			out.append(["slot", xf.origin, Vector2(GolfFuProps.GUTTER_WIDTH - 0.02, 0.3), xf.basis.get_euler().y])
	return out


func _stat(id: String, prop: Node3D) -> void:
	var before := _count(prop)
	var height := maxf(0.5, prop.get_meta("height", 2.0) as float)
	ModelKit.merge(prop, "golf_props/" + id, height)
	var after := _count(prop)
	var line := "%-12s  parts %4d -> draw calls %3d (merged)   triangles %6d" % [id, before.x, after.y, after.z]
	_stats.append(line)
	print(line)


## (mesh instances, surfaces, triangles) under node.
func _count(node: Node) -> Vector3i:
	var out := Vector3i.ZERO
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := (node as MeshInstance3D).mesh
		out.x += 1
		out.y += mesh.get_surface_count()
		out.z += mesh.get_faces().size() / 3
	for c in node.get_children():
		out += _count(c)
	return out


func _save_sheet(s: Dictionary) -> void:
	var cols := 4
	var rows := ceili(_shots.size() / float(cols))
	var sheet := Image.create(W * cols, H * rows, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("1e1a18"))
	for i in _shots.size():
		var img := _shots[i]
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i((i % cols) * W, (i / cols) * H))
	var path := _out.path_join("%s.png" % String(s["id"]))
	sheet.save_png(path)
	_sheets.append(sheet)
	print("saved ", path)


func _save_index() -> void:
	var f := FileAccess.open(_out.path_join("stats.txt"), FileAccess.WRITE)
	for line in _stats:
		f.store_line(line)
	f.close()
	if _sheets.is_empty():
		return
	var cols := 2
	var cw := 1280
	var cells: Array[Image] = []
	for sheet in _sheets:
		var img := sheet.duplicate() as Image
		img.resize(cw, int(sheet.get_height() * cw / float(sheet.get_width())), Image.INTERPOLATE_LANCZOS)
		cells.append(img)
	var tops: Array[int] = [0]
	for r in ceili(cells.size() / float(cols)):
		var tall := 0
		for c in cols:
			if r * cols + c < cells.size():
				tall = maxi(tall, cells[r * cols + c].get_height())
		tops.append(tops[-1] + tall)
	var index := Image.create(cw * cols, tops[-1], false, Image.FORMAT_RGBA8)
	index.fill(Color("1e1a18"))
	for i in cells.size():
		index.blit_rect(cells[i], Rect2i(0, 0, cw, cells[i].get_height()), Vector2i((i % cols) * cw, tops[i / cols]))
	index.save_png(_out.path_join("index.png"))
	print("saved index")
