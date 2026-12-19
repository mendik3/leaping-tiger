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
## Each subject's rest state, taken after it is built: [node, transform, visible]
## for every node under it, and [material, emission, uv offset] for every lit
## material it hands back as a meta. Restored before each panel.
var _rest_nodes: Array = []
var _rest_mats: Array = []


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


## The match camera, zoomed in from where it stands (same angle) to show a danger state.
const ZOOM_FOV := 12.0
const Z := "match camera x2.7 zoom - DANGER: "


func _define() -> void:
	_add_subject("mook_jong", "1. Wooden dummy (mook_jong, sweep 2.4 m)", 1.6, func() -> Node3D: return GolfFuProps.mook_jong(2.4),
		[], [
			[Z + "arms mid-sweep", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV,
				func(n: Node3D) -> void: _arms(n, 35.0, 0.0)],
			["match camera x2.7 zoom - arms up (open, wraps lit)", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV,
				func(n: Node3D) -> void: _arms(n, 35.0, GolfFuProps.MOOK_ARM_UP)],
			["arms up, low", Vector3(3.5, 1.6, -5.0), Vector3(0, 1.0, 0), 40.0,
				func(n: Node3D) -> void: _arms(n, 35.0, GolfFuProps.MOOK_ARM_UP)],
			["ball and tiger inside the sweep", Vector3(-1.5, 1.4, -6.5), Vector3(0.3, 0.6, 0), 40.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(1.6, 0.65, -1.0))],
			["gauntlet pair (sweep 2.3, 4.5 m apart, 60 deg apart)", Vector3(2.2, 12.0, 6.0), Vector3(2.2, 0, 0), 40.0,
				func(n: Node3D) -> void: _gauntlet(n)],
		], 0.0)
	_add_subject("water_wheel", "2. Water wheel (3.8 m gate, 4 paddles) over a 2.6 m stream", 3.4,
		func() -> Node3D: return _wheel_scene(), [], [
			[Z + "paddle down in the gate", MATCH_EYE, Vector3(0, 0.5, 0.5), ZOOM_FOV * 1.4, Callable()],
			["match camera x2 zoom - gap down (gate open)", MATCH_EYE, Vector3(0, 0.5, 0.5), ZOOM_FOV * 1.4,
				func(n: Node3D) -> void: _wheel_turn(n, 45.0)],
			["gap down: ball and tiger pass under", Vector3(7.5, 1.5, 0.0), Vector3(0, 1.4, 0), 44.0,
				func(n: Node3D) -> void: _wheel_turn(n, 45.0); _extra_ball(n, Vector3(0.3, 0.65, 0.0))],
		], 0.0)
	_add_subject("taiko_drum", "3. Taiko drum (2.4 m skin, throws to -Z, no hole)", 1.6, func() -> Node3D: return GolfFuProps.taiko_drum(),
		[], [
			[Z + "BOOM: skin squashed, crest lit", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV,
				func(n: Node3D) -> void: _boom(n)],
			["skin squashed (scale y 0.3), crest lit", Vector3(2.8, 1.3, -2.8), Vector3(0, 0.0, 0), 38.0,
				func(n: Node3D) -> void: _boom(n)],
			["crest and throw chevrons", Vector3(0, 4.0, 0.6), Vector3.ZERO, 40.0, Callable()],
		], 0.0)
	_add_subject("dragon_head", "4a. Dragon mouth (turned to face the camera's side)", 2.8, func() -> Node3D: return GolfFuProps.dragon_head(),
		[], [
			["match camera x2.7 zoom - jaw open", MATCH_EYE, Vector3(0, 0.5, 0.5), ZOOM_FOV * 1.15, Callable()],
			[Z + "jaw shutting, eyes glow", MATCH_EYE, Vector3(0, 0.5, 0.5), ZOOM_FOV * 1.15,
				func(n: Node3D) -> void: _flare_eyes(n, 0.6)],
			["jaw shut, eyes glow", Vector3(4.6, 2.6, -5.4), Vector3(0, 1.0, -0.4), 38.0,
				func(n: Node3D) -> void: _flare_eyes(n, 1.0)],
			["mouth: ball rolling in", Vector3(0.9, 1.0, -6.5), Vector3(0, 0.8, -1.0), 34.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0, 0.71, -1.9))],
			["face close-up", Vector3(2.2, 3.6, -5.6), Vector3(0, 2.4, -1.4), 34.0, Callable()],
		], PI)
	_add_subject("dragon_tail", "4b. Dragon tail end (turned to face the camera's side)", 2.4, func() -> Node3D: return GolfFuProps.dragon_tail(),
		[], [
			["match camera x2.7 zoom - vent and its red tongue", MATCH_EYE, Vector3(0, 0.5, 0.5), ZOOM_FOV * 1.15, Callable()],
			["vent: ball coming out", Vector3(1.3, 1.0, -5.4), Vector3(0, 0.9, 0.0), 34.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0, 0.65, -0.6))],
		], PI)
	_add_subject("plank", "5. Plank (6 m over a gap; any length)", 3.2, func() -> Node3D: return GolfFuProps.plank(6.0),
		[["slot", Vector3.ZERO, Vector2(6.0, 4.6)]], [
			["2.6 m and 11 m pieces", Vector3(9.0, 11.0, -9.0), Vector3(10, 0, 0), 44.0, func(n: Node3D) -> void: _more_planks(n)],
			["rope lashing close-up", Vector3(2.4, 1.2, -2.6), Vector3(1.2, -0.1, -0.6), 34.0, Callable()],
		], 0.0)
	_add_subject("koi_pond", "6. Koi pond (no hole: r 3 m; oval 5 x 3 m; r 1.5 m)", 3.6, func() -> Node3D: return _ponds(),
		[], [
			["oval pond and a small one", Vector3(17, 13.0, 7.0), Vector3(17, 0, 0), 48.0, Callable()],
			["rim, pads and koi close-up", Vector3(2.2, 2.6, -4.6), Vector3(0.6, -0.2, -1.2), 36.0, Callable()],
		], 0.0)
	_add_subject("stream_channel", "7. Stream channel (one swept mesh; stone 2.2 m, bamboo 2.6 m)", 3.0,
		func() -> Node3D: return _streams(), [], [
			["bamboo style", Vector3(13.0, 3.4, -3.0), Vector3(9.5, 0, 0.5), 40.0, Callable()],
			["stone lip close-up", Vector3(2.4, 1.3, -3.4), Vector3(0, 0.0, -0.6), 38.0, Callable()],
			["both from above", Vector3(5, 26, 4.0), Vector3(5, 0, -2.0), 44.0, Callable()],
		], 0.0)
	_define_round4()


## A subject: id, title, its radius (turntable distance), builder, ground holes, extra panels.
func _add_subject(id: String, title: String, size: float, make: Callable, holes: Array, extra: Array, yaw := 0.0) -> void:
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
	_subjects.append({"id": id, "title": title, "size": size, "make": make, "holes": holes, "panels": panels, "yaw": yaw})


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
		var eye: Vector3 = panel[1]
		var look: Vector3 = panel[2]
		if not String(panel[0]).begins_with("match"):
			eye = eye.rotated(Vector3.UP, float(s["yaw"]))
			look = look.rotated(Vector3.UP, float(s["yaw"]))
		_cam.look_at_from_position(eye, look)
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
	prop.rotation.y = float(s["yaw"])
	_subject.add_child(prop)
	var size := float(s["size"])
	_stat(String(s["id"]), prop)
	_snapshot(prop)
	# Rails 16 m apart (the widest fairway), and the scale pair beside the prop.
	for x: float in [-8.0, 8.0]:
		ModelKit.part(_subject, ModelKit.box(Vector3(0.22, 0.36, 40)), ModelKit.mat(RAIL), Vector3(x, 0.18, 0))
	_fighter(_subject, "tiger", Vector3(-size - 1.0, 0, -0.6), PI + 0.5)
	_ball(_subject, Vector3(-size - 1.0, Rules.GONG_BALL_RADIUS, 1.0), 1)


func _reset_states() -> void:
	var prop := _subject.get_node("Prop")
	for c in _subject.get_children() + prop.get_children():
		if c.has_meta("extra"):
			c.free()
	for e: Array in _rest_nodes:
		var node := e[0] as Node3D
		node.transform = e[1]
		node.visible = e[2]
	for e: Array in _rest_mats:
		var mat := e[0] as StandardMaterial3D
		mat.emission_energy_multiplier = e[1]
		mat.uv1_offset = e[2]


func _snapshot(prop: Node3D) -> void:
	_rest_nodes.clear()
	_rest_mats.clear()
	var stack: Array[Node] = [prop]
	var mats: Array[StandardMaterial3D] = []
	while not stack.is_empty():
		var node := stack.pop_back() as Node
		if node is Node3D:
			_rest_nodes.append([node, (node as Node3D).transform, (node as Node3D).visible])
		for key in node.get_meta_list():
			var v: Variant = node.get_meta(key)
			if v is StandardMaterial3D:
				mats.append(v)
			elif v is Array:
				for x: Variant in v:
					if x is StandardMaterial3D:
						mats.append(x)
		stack.append_array(node.get_children())
	for mat in mats:
		_rest_mats.append([mat, mat.emission_energy_multiplier, mat.uv1_offset])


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


func _prop(n: Node3D) -> Node3D:
	return n.get_node("Prop") as Node3D


func _flare_eyes(n: Node3D, shut: float) -> void:
	var prop := _prop(n)
	(prop.find_child("jaw", true, false) as Node3D).rotation.x = GolfFuProps.DRAGON_JAW_SHUT * shut
	for em: Material in prop.get_meta("eye_mats"):
		(em as StandardMaterial3D).emission_energy_multiplier = 6.0


func _arms(n: Node3D, turn: float, lift: float) -> void:
	var prop := _prop(n)
	(prop.find_child("arms", true, false) as Node3D).rotation.y = deg_to_rad(turn)
	for i in 3:
		(prop.find_child("arm_%d" % i, true, false) as Node3D).rotation.x = lift
	if lift > 0.0:
		(prop.get_meta("glow_mat") as StandardMaterial3D).emission_energy_multiplier = 2.5


func _boom(n: Node3D) -> void:
	var prop := _prop(n)
	(prop.find_child("skin", true, false) as Node3D).scale.y = 0.3
	(prop.get_meta("crest_mat") as StandardMaterial3D).emission_energy_multiplier = 3.0


func _wheel_turn(n: Node3D, deg: float) -> void:
	(_prop(n).find_child("wheel", true, false) as Node3D).rotation.x = deg_to_rad(deg)


func _gauntlet(n: Node3D) -> void:
	var other := GolfFuProps.mook_jong(2.3)
	other.position = Vector3(4.5, 0, 0)
	other.set_meta("extra", true)
	(other.find_child("arms", true, false) as Node3D).rotation.y = deg_to_rad(60.0)
	n.add_child(other)


## A ball in the prop's own frame (so it turns with a turned prop).
func _extra_ball(n: Node3D, at: Vector3) -> void:
	_ball(_prop(n), at, 2).set_meta("extra", true)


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


## The round pond at the middle, an oval one and a small one off to the side.
func _ponds() -> Node3D:
	var holder := GolfFuProps.koi_pond(3.0, 3.0)
	var oval := GolfFuProps.koi_pond(5.0, 3.0, 3)
	oval.position = Vector3(14, 0, 0)
	holder.add_child(oval)
	var small := GolfFuProps.koi_pond(1.5, 1.5, 5)
	small.position = Vector3(22, 0, 0)
	holder.add_child(small)
	return holder


## A wheel over a short flush stream running along Z.
func _wheel_scene() -> Node3D:
	var holder := GolfFuProps.water_wheel(3.8, 2.7)
	var path: Array[Vector3] = []
	for i in 33:
		path.append(Vector3(0, 0, 8.0 - i * 0.5))
	holder.add_child(GolfFuProps.stream_channel(path, 2.6, "bamboo"))
	return holder


## A stone stream winding by the prop's spot and a bamboo one beside it.
func _streams() -> Node3D:
	var holder := Node3D.new()
	for run: Array in [["stone", 0.0, 2.2], ["bamboo", 9.5, 2.6]]:
		var path: Array[Vector3] = []
		var at := Vector3(float(run[1]), 0, 7.0)
		var heading := 0.0
		for i in 60:
			path.append(at)
			var s := i * 0.4
			if s > 6.0 and s < 16.0:
				heading += deg_to_rad(70.0) * 0.4 / 10.0
			at += Vector3(-sin(heading), 0, -cos(heading)) * 0.4
		holder.add_child(GolfFuProps.stream_channel(path, float(run[2]), String(run[0])))
	return holder


func _stat(id: String, prop: Node3D) -> void:
	var before := _count(prop)
	var height := maxf(0.5, prop.get_meta("height", 2.0) as float)
	ModelKit.merge(prop, GolfFuProps.merge_key(id), height)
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


# === Round 4 ================================================================

const ZM := "match camera x2.7 zoom - "


func _define_round4() -> void:
	_add_subject("rocket_strip", "8. Rocket strip (1.8 x 4.5 m, boost to -Z)", 2.2, func() -> Node3D: return GolfFuProps.rocket_strip(),
		[], [
			[ZM + "ARMED: fuses lit, chevrons bright", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV, Callable()],
			[Z + "FIRING (flare, 1 frame)", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV,
				func(n: Node3D) -> void: _node(n, "flare").visible = true; _extra_ball(n, Vector3(0.3, 0.65, -3.4))],
			[ZM + "SPENT: re-arming 1.5 s", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV, func(n: Node3D) -> void: _spent(n)],
			["armed close-up", Vector3(2.0, 1.4, -2.6), Vector3(0, 0.1, -0.6), 36.0, Callable()],
			["spent close-up", Vector3(2.0, 1.4, -2.6), Vector3(0, 0.1, -0.6), 36.0, func(n: Node3D) -> void: _spent(n)],
		])
	_add_subject("gong_wall", "9. Gong wall (balustrade on a hairpin's outer rail, a gong every 5 m)", 4.0, func() -> Node3D:
			var path := _arc(Vector3(0, 0, 4.0), 6.5, 200.0, 340.0)
			return GolfFuProps.gong_wall(path, GolfFuProps.gong_spots(path, 5.0), 1.0),
		[], [
			[Z + "gong 1 rung: lit and shivering", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.4,
				func(n: Node3D) -> void: _ring_gong(n); _extra_ball(n, Vector3(0.2, 0.65, -1.2))],
			["gong close-up", Vector3(1.5, 1.6, 2.4), Vector3(0, 1.0, -2.4), 40.0, Callable()],
			["from the fairway side, low", Vector3(-1.0, 1.0, 5.5), Vector3(0, 0.8, -1.5), 44.0, Callable()],
		])
	_add_subject("walls", "10. Balustrade (frosted) and hedge (look only; the sim wall is full height)", 4.0, func() -> Node3D: return _walls(),
		[], [
			[ZM + "a ball just behind each wall stays visible", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(-3.0, 0.65, -4.4)); _extra_ball(n, Vector3(3.5, 0.65, -2.2))],
			["hedge close-up", Vector3(5.0, 1.6, 3.0), Vector3(3.2, 0.6, -1.0), 40.0, Callable()],
			["balustrade close-up (frost on the rail)", Vector3(-2.0, 1.6, 0.5), Vector3(-3.5, 0.6, -3.5), 40.0, Callable()],
		])
	_add_subject("gong_gate", "11. Gong gate (2.6 m bridge) and its gong", 4.6, func() -> Node3D: return _gate_scene(),
		[], [
			[ZM + "shut: portcullis down", MATCH_EYE, Vector3(1.0, 0.5, 0.5), ZOOM_FOV * 1.6, Callable()],
			[Z + "OPEN 4 s: gate up and glowing, gong rung", MATCH_EYE, Vector3(1.0, 0.5, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _gate_open(n, GolfFuProps.GATE_LIFT, true)],
			[ZM + "falling (0.5 s shudder over)", MATCH_EYE, Vector3(1.0, 0.5, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _gate_open(n, 1.2, false)],
			["open: the rabbit (tallest) walks under", Vector3(-3.5, 2.0, -5.5), Vector3(0, 2.0, 0), 44.0,
				func(n: Node3D) -> void: _gate_open(n, GolfFuProps.GATE_LIFT, true); _under_gate(n)],
			["the gong: ball-height face", Vector3(5.0, 1.4, -3.0), Vector3(3.6, 1.0, 1.6), 38.0, Callable()],
		])
	_add_subject("teleport_lantern", "12. Teleport lanterns (gold sun pair, blue wave pair; mouth to -Z)", 2.6,
		func() -> Node3D: return _lantern_scene(), [], [
			[Z + "ball going in: lit, whirl turning", MATCH_EYE, Vector3(1.5, 0.5, 0.5), ZOOM_FOV * 1.5, func(n: Node3D) -> void: _lantern_in(n)],
			["doorway: 1.4 m for a 1.3 m ball", Vector3(0.6, 1.1, -5.2), Vector3(0, 0.9, 0), 36.0,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(0, 0.65, -1.4))],
			["blue wave lantern", Vector3(5.5, 2.4, -0.4), Vector3(5.5, 1.3, -5.0), 36.0, Callable()],
		])
	_add_subject("trap_lanterns", "12b. One-way trap lanterns on rails (gold sun, blue wave; exit spots back up the hole, +Z)", 6.0,
		func() -> Node3D: return _trap_scene(), [], [
			[ZM + "traps riding their rails, exits back toward the tee", MATCH_EYE, Vector3(0, 0, 1.5), ZOOM_FOV * 2.6, Callable()],
			[Z + "gold trap swallows a ball: eyes flare, carriage at the end", MATCH_EYE, Vector3(0, 0, 1.5), ZOOM_FOV * 2.6,
				func(n: Node3D) -> void: _trap_bite(n)],
			["gold trap: fangs and eyes (doorway toward the camera)", Vector3(-1.0, 2.0, 5.0), Vector3(-1.5, 1.6, 0), 40.0, Callable()],
			["carriage on the wire", Vector3(2.0, 4.2, 3.4), Vector3(-1.5, 3.5, 0), 36.0, Callable()],
			["exit spots: calm pad, small lantern", Vector3(2.0, 3.6, 12.0), Vector3(1.0, 0.5, 7.0), 40.0, Callable()],
		])
	_add_subject("surfaces", "13. Lacquer floor (6 m hall) and sticky rice patches", 4.0, func() -> Node3D: return _surfaces(),
		[], [
			[ZM + "still lacquer (sheen is the effect's); ball stopped dead in rice", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.8,
				func(n: Node3D) -> void: _extra_ball(n, Vector3(5.0, 0.72, 0.6))],
			["rice, bowl and chopsticks", Vector3(7.4, 1.8, 3.6), Vector3(5.4, 0, -0.4), 40.0, Callable()],
			["lacquer border and inlay", Vector3(-2.0, 1.4, 4.0), Vector3(-3.0, 0, 0.0), 40.0, Callable()],
		])
	_add_subject("magnet_jade", "14. Magnet jade (0.7 m Bumper, 4.5 m pull)", 3.0, func() -> Node3D: return GolfFuProps.magnet_jade(),
		[], [
			[Z + "ball caught: pearl bright (flowing rings are the effect's)", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _magnet_on(n)],
			["charm close-up", Vector3(1.2, 2.2, 2.6), Vector3(0, 1.1, 0), 36.0, Callable()],
		])
	_add_subject("moving_cup", "15. Moving cup (3 m each way on its groove)", 2.6, func() -> Node3D: return GolfFuProps.moving_cup(),
		[], [
			[ZM + "cup at the far end of its swing", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.4,
				func(n: Node3D) -> void: _node(n, "cup").position.x = 3.0],
			["cup close-up", Vector3(1.6, 1.4, 2.4), Vector3(0, 0.3, 0), 40.0, Callable()],
		])
	_add_subject("giant_abacus", "16. Giant abacus (three rods 5 m apart, beads r 1 m, closed at the start)", 5.0,
		func() -> Node3D: return _abacus_scene(), [], [
			[ZM + "start: every gap under 0.9 m", MATCH_EYE, Vector3(0, 0, -2.0), ZOOM_FOV * 2.2, Callable()],
			[Z + "lane shoved open on rod 1: its gap lit", MATCH_EYE, Vector3(0, 0, -2.0), ZOOM_FOV * 2.2,
				func(n: Node3D) -> void: _abacus_open(n)],
			["bead and the tiger", Vector3(-1.0, 1.8, 5.5), Vector3(0, 1.0, 0), 40.0, Callable()],
		])
	_add_subject("temple_bell", "17. Temple bell", 2.8, func() -> Node3D: return GolfFuProps.temple_bell(),
		[], [
			[Z + "BOOM: bell swung, dust ring rolling out", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.4,
				func(n: Node3D) -> void: _boom_bell(n)],
			["bell close-up", Vector3(2.6, 2.2, 4.2), Vector3(0, 2.0, 0), 40.0, Callable()],
		])
	_add_subject("carry_zone", "18. Carry zone marks on the carry stair (21 m, 3.2 m up)", 6.0, func() -> Node3D: return _carry_scene(),
		[], [
			[ZM + "paw prints, edge dashes, end band", MATCH_EYE, Vector3(0, 0, 4.0), ZOOM_FOV * 1.8, Callable()],
			["the foot: glyph band and banners", Vector3(2.0, 2.6, 15.5), Vector3(0, 0.5, 9.0), 40.0, Callable()],
		])
	_add_subject("turning_courtyard", "19. Turning courtyard (r 11 m, 3 m doors; temple bell at centre)", 9.0,
		func() -> Node3D: return _court_scene(), [], [
			[ZM + "gold door at the entry gate (rest)", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.7, Callable()],
			[Z + "a crossing on (70 deg): plain door at the exit", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.7,
				func(n: Node3D) -> void: _node(n, "ring").rotation.y = deg_to_rad(-70.0)],
			[Z + "gold door turned to the exit (rotation.y -204 deg)", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.7,
				func(n: Node3D) -> void: _node(n, "ring").rotation.y = deg_to_rad(-204.0)],
			["gold door and the ratchet", Vector3(3.5, 3.0, 17.0), Vector3(0, 1.2, 10.0), 40.0, Callable()],
		])
	_add_subject("river", "20. Dragon boat (4.8 x 1.6 m), floating lanterns, tide post and shallows markers", 3.6,
		func() -> Node3D: return _river_scene(), [["slot", Vector3(0, 0, 0), Vector2(14, 16)]], [
			[ZM + "flooded: a ball and the rabbit aboard", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _aboard(n)],
			["bow and dragon head", Vector3(2.4, 1.6, -5.0), Vector3(0, 0.8, -1.6), 40.0, Callable()],
			["open stern, drum", Vector3(-1.4, 1.8, 4.6), Vector3(0, 0.3, 0.6), 40.0, Callable()],
			["lantern and tide post", Vector3(4.4, 1.2, 3.0), Vector3(4.4, 0.3, -1.0), 40.0, Callable()],
		])
	_add_subject("pachinko_board", "21. Pachinko board (15 m, 2.6 m drop, pegs 1.6 m apart, four slots)", 7.0,
		func() -> Node3D: return _pachinko_scene(), [["slot", Vector3(0, 0, -1.0), Vector2(10.2, 28)]], [
			[Z + "a ball drops through the centred lattice", MATCH_EYE, Vector3(0, -1.0, 0.5), ZOOM_FOV * 2.4,
				func(n: Node3D) -> void: _pegs(n)],
			["slot signs: fish, sand, firework, wave", Vector3(0, 5.5, -2.0), Vector3(0, -2.6, -9.5), 44.0, Callable()],
		])
	_add_subject("dragon_back", "22. Dragon's back (20 m of 2 m basalt tiles, 3 m wide, over the void)", 5.0,
		func() -> Node3D: return _back_scene(), [["slot", Vector3(0, 0, 0), Vector2(9, 20.2)]], [
			[Z + "tile states (cracks and lava are the effect's): shaking, gone, sinking", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.0,
				func(n: Node3D) -> void: _crumble(n)],
			["shaking, gone and sinking, close", Vector3(3.0, 2.6, 2.0), Vector3(0, -0.2, -1.0), 40.0, func(n: Node3D) -> void: _crumble(n)],
		])
	_add_subject("seesaw_bridge", "23. See-saw bridge (22 m, ends swing 1.2 m)", 6.0, func() -> Node3D: return GolfFuProps.seesaw_bridge(),
		[["slot", Vector3(0, 0, 0), Vector2(9, 22.4)]], [
			["match camera (real fov) - level", MATCH_EYE, Vector3(0, 0, 0.0), 32.5, Callable()],
			["match camera (real fov) - DANGER: near end down, bear on it", MATCH_EYE, Vector3(0, 0, 5.0), 32.5,
				func(n: Node3D) -> void: _tip(n, 1.0)],
			["match camera (real fov) - DANGER: far end down, bear on it", MATCH_EYE, Vector3(0, 0, 0.0), 32.5,
				func(n: Node3D) -> void: _tip(n, -1.0)],
			["far end down: board past the low band", Vector3(5.0, 1.0, -4.0), Vector3(0, -0.5, -10.5), 40.0,
				func(n: Node3D) -> void: _tip(n, -1.0)],
			["dial, far end down (gain 1)", Vector3(2.5, 3.0, 1.6), Vector3(2.85, 0, 0), 36.0, func(n: Node3D) -> void: _tip(n, -1.0)],
		])
	_add_subject("wind_dragon", "24. Jade wind dragon (blows to -Z across the windy Plank)", 3.0, func() -> Node3D: return _wind_scene(),
		[["slot", Vector3(-2.75, 0, 0), Vector2(10.5, 18)]], [
			[ZM + "INHALE (0.8 s Telegraph): cheeks puffed, wisps in", MATCH_EYE, Vector3(-2.5, 1.0, 0.5), ZOOM_FOV * 1.8,
				func(n: Node3D) -> void: _inhale(n)],
			[Z + "GUST 1.2 s across the Plank", MATCH_EYE, Vector3(-2.5, 1.0, 0.5), ZOOM_FOV * 1.8, func(n: Node3D) -> void: _gust(n)],
			["face close-up", Vector3(-3.4, 3.2, 1.6), Vector3(-1.0, 2.2, 0.0), 40.0, Callable()],
			["beside the stone tunnel dragon (scale and colour)", Vector3(2.0, 6.0, 13.0), Vector3(2.0, 1.8, 0), 44.0,
				func(n: Node3D) -> void: _beside_stone(n)],
		])
	_add_subject("kickers", "25. Kickers: plank ramp (dais), bamboo ski-jump, dragon tongue (lips to -Z)", 4.6,
		func() -> Node3D: return _kicker_scene(), [], [
			[ZM + "all three", MATCH_EYE, Vector3(0, 0, 0.5), ZOOM_FOV * 2.0, Callable()],
			["side profiles", Vector3(11.0, 1.2, -0.5), Vector3(0, 0.4, 0.8), 40.0, Callable()],
			["tongue beside the dragon tail's exit tongue", Vector3(6.5, 5.5, 6.5), Vector3(6.5, 0.4, -1.0), 44.0,
				func(n: Node3D) -> void: _beside_tail(n)],
		])
	_add_subject("front_runner_lantern", "26. Front-runner lantern (over the middle Tiger; Rabbit and Bear for scale)", 3.0,
		func() -> Node3D: return _front_runner_scene(), [], [
			[ZM + "Front-runner in a scramble", MATCH_EYE, Vector3(0, 1.0, 0.5), ZOOM_FOV * 1.6, func(n: Node3D) -> void: _crowd(n, 3.0)],
			[ZM + "blown out: smoke puff", MATCH_EYE, Vector3(0, 1.0, 0.5), ZOOM_FOV * 1.6,
				func(n: Node3D) -> void: _crowd(n, 3.0); _node(n, "lantern").visible = false; _node(n, "puff").visible = true],
			["lantern close-up", Vector3(1.4, 3.6, -2.6), Vector3(0, 3.0, 0), 34.0, Callable()],
		])


func _node(n: Node3D, name: String) -> Node3D:
	return _prop(n).find_child(name, true, false) as Node3D


func _lit(n: Node3D, meta: String, energy: float) -> void:
	var holder := _prop(n)
	var stack: Array[Node] = [holder]
	while not stack.is_empty():
		var node := stack.pop_back() as Node
		if node.has_meta(meta):
			var v: Variant = node.get_meta(meta)
			if v is StandardMaterial3D:
				(v as StandardMaterial3D).emission_energy_multiplier = energy
			elif v is Array:
				for x: Variant in v:
					(x as StandardMaterial3D).emission_energy_multiplier = energy
		stack.append_array(node.get_children())


## Points on an arc (degrees in the XZ plane, x = cos, z = sin) round c.
func _arc(c: Vector3, r: float, a0: float, a1: float, step := 0.5) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := maxi(2, int(absf(deg_to_rad(a1 - a0)) * r / step))
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		out.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	return out


func _line(a: Vector3, b: Vector3, step := 0.5) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := maxi(1, int(a.distance_to(b) / step))
	for i in n + 1:
		out.append(a.lerp(b, float(i) / n))
	return out


func _extra(n: Node3D, node: Node3D) -> void:
	node.set_meta("extra", true)
	_prop(n).add_child(node)


func _spent(n: Node3D) -> void:
	_node(n, "armed").visible = false
	_node(n, "spent").visible = true
	_lit(n, "arrow_mat", 0.0)


func _ring_gong(n: Node3D) -> void:
	_node(n, "gong_1").rotation.x = -0.28
	var mats: Array = _prop(n).get_meta("gong_mats")
	(mats[1] as StandardMaterial3D).emission_energy_multiplier = 0.9


func _walls() -> Node3D:
	var holder := Node3D.new()
	var b := GolfFuProps.balustrade(_line(Vector3(-7.0, 0, -3.5), Vector3(-0.8, 0, -3.5)), 0.85, 2.0, true)
	holder.add_child(b)
	var h := GolfFuProps.hedge(_arc(Vector3(4.2, 0, 6.0), 7.0, 235.0, 300.0))
	holder.add_child(h)
	return holder


func _gate_scene() -> Node3D:
	var holder := GolfFuProps.gong_gate(2.6)
	var bridge := GolfFuProps.plank(10.0)
	bridge.position = Vector3(0, 0, -5.4)
	holder.add_child(bridge)
	var gong := GolfFuProps.gate_gong()
	gong.position = Vector3(3.6, 0, 1.6)
	holder.add_child(gong)
	return holder


func _gate_open(n: Node3D, lift: float, lit: bool) -> void:
	_node(n, "portcullis").position.y = lift
	if lit:
		_lit(n, "glow_mat", 1.4)
		_lit(n, "gong_mat", 0.6)
		_node(n, "gong").rotation.x = 0.25


func _under_gate(n: Node3D) -> void:
	var holder := Node3D.new()
	_fighter(holder, "rabbit", Vector3(0.2, 0, 0.2), PI)
	_extra(n, holder)


func _lantern_scene() -> Node3D:
	var holder := GolfFuProps.teleport_lantern("gold", "sun")
	var blue := GolfFuProps.teleport_lantern("blue", "wave")
	blue.position = Vector3(5.5, 0, -5.0)
	holder.add_child(blue)
	return holder


func _trap_scene() -> Node3D:
	var holder := Node3D.new()
	var gold := GolfFuProps.lantern_rail(8.0, GolfFuProps.trap_lantern("gold", "sun"))
	(gold.get_node("carriage") as Node3D).position.x = -1.5
	holder.add_child(gold)
	var blue := GolfFuProps.lantern_rail(8.0, GolfFuProps.trap_lantern("blue", "wave"))
	blue.position = Vector3(0, 0, -7.0)
	(blue.get_node("carriage") as Node3D).position.x = 2.5
	holder.add_child(blue)
	var gold_out := GolfFuProps.lantern_exit("gold", "sun")
	gold_out.position = Vector3(-2.5, 0, 8.0)
	gold_out.rotation.y = PI
	holder.add_child(gold_out)
	var blue_out := GolfFuProps.lantern_exit("blue", "wave")
	blue_out.position = Vector3(3.5, 0, 6.0)
	blue_out.rotation.y = PI
	holder.add_child(blue_out)
	return holder


func _trap_bite(n: Node3D) -> void:
	var trap := _prop(n).get_child(0) as Node3D
	(trap.get_node("carriage") as Node3D).position.x = -4.0
	var lantern := trap.find_child("TrapLantern", true, false)
	(lantern.get_meta("eye_mat") as StandardMaterial3D).emission_energy_multiplier = 4.0
	(lantern.get_meta("glow_mat") as StandardMaterial3D).emission_energy_multiplier = 2.2
	(lantern.get_node("swirl") as Node3D).rotation.y = 1.2
	_extra_ball(n, Vector3(-4.0, 0.65, 1.1))
	var out := _prop(n).find_child("LanternExit", true, false)
	(out.get_meta("glow_mat") as StandardMaterial3D).emission_energy_multiplier = 2.0


func _lantern_in(n: Node3D) -> void:
	_lit(n, "glow_mat", 2.2)
	_node(n, "swirl").rotation.y = 1.2
	_extra_ball(n, Vector3(0, 0.65, -1.1))


func _surfaces() -> Node3D:
	var holder := Node3D.new()
	var path: Array[Vector3] = []
	for i in 41:
		var z := 9.0 - i * 0.5
		path.append(Vector3(-2.6 + sin(z * 0.18) * 0.8, 0, z))
	holder.add_child(GolfFuProps.lacquer_floor(path, 6.0))
	var rice := GolfFuProps.rice_patch(Vector2(3.4, 6.0), 4, true)
	rice.position = Vector3(4.6, 0, 0)
	holder.add_child(rice)
	var small := GolfFuProps.rice_patch(Vector2(2.0, 1.6), 9, false)
	small.position = Vector3(4.0, 0, -5.4)
	holder.add_child(small)
	return holder


func _magnet_on(n: Node3D) -> void:
	_lit(n, "pearl_mat", 4.0)
	_extra_ball(n, Vector3(2.0, 0.65, 1.6))


func _abacus_scene() -> Node3D:
	var holder := GolfFuProps.giant_abacus(4.5, [-2.7, 0.0, 2.8] as Array[float])
	var two := GolfFuProps.giant_abacus(4.5, [-2.9, -0.1, 2.7] as Array[float])
	two.position = Vector3(0, 0, -5.0)
	holder.add_child(two)
	var three := GolfFuProps.giant_abacus(4.5, [-2.7, 0.1, 2.7] as Array[float])
	three.position = Vector3(0, 0, -10.0)
	holder.add_child(three)
	return holder


func _abacus_open(n: Node3D) -> void:
	var prop := _prop(n)
	(prop.get_node("bead_1") as Node3D).position.x = 0.75
	(prop.get_node("bead_0") as Node3D).position.x = -3.25
	GolfFuProps.abacus_light_gaps(prop)
	_extra_ball(n, Vector3(-1.25, 0.65, 2.0))


func _boom_bell(n: Node3D) -> void:
	_node(n, "bell").rotation.z = 0.18
	_node(n, "striker").rotation.x = 0.0
	_node(n, "striker").rotation.z = -0.35
	var ring := _node(n, "boom_ring")
	ring.visible = true
	ring.scale = Vector3(6.0, 1, 6.0)
	_lit(n, "bell_mat", 0.8)


func _carry_scene() -> Node3D:
	var holder := Node3D.new()
	var length := 21.0
	var rise := 3.2
	var steps := 14
	var zone := GolfFuProps.carry_zone(length, 6.1, rise, steps)
	zone.position = Vector3(0, 0, -2.0)
	holder.add_child(zone)
	var stone := ModelKit.mat(Color("a59d8e"))
	var dark := ModelKit.mat(Color("8a8274"))
	for k in steps:
		var z0 := length * 0.5 - k * length / steps
		var y := GolfFuProps.carry_step_y(z0 - 0.01, length, rise, steps)
		var depth := length / steps
		if y <= 0.0:
			continue
		ModelKit.part(holder, ModelKit.box(Vector3(6.4, y, depth)), stone if k % 2 else dark, Vector3(0, y * 0.5, z0 - depth * 0.5 - 2.0))
	ModelKit.part(holder, ModelKit.box(Vector3(6.4, rise, 6.0)), stone, Vector3(0, rise * 0.5, -length * 0.5 - 3.0 - 2.0))
	_ball(holder, Vector3(0.8, GolfFuProps.carry_step_y(4.0, length, rise, steps) + 0.65, 2.0), 2)
	return holder


func _court_scene() -> Node3D:
	var holder := GolfFuProps.turning_courtyard()
	holder.add_child(GolfFuProps.temple_bell())
	return holder


func _river_scene() -> Node3D:
	var holder := Node3D.new()
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 16)
	water.mesh = plane
	var wm := ModelKit.mat(Color(0.2, 0.45, 0.55, 0.85))
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.15
	water.material_override = wm
	water.position = Vector3(0, -0.3, 0)
	holder.add_child(water)
	var bed := MeshInstance3D.new()
	var bp := PlaneMesh.new()
	bp.size = Vector2(14, 16)
	bed.mesh = bp
	bed.material_override = ModelKit.mat(Color("3d4a3a"))
	bed.position = Vector3(0, -0.9, 0)
	holder.add_child(bed)
	var boat := GolfFuProps.dragon_boat()
	boat.position = Vector3(0, -0.3, 0)
	holder.add_child(boat)
	for spot: Vector3 in [Vector3(4.2, -0.3, -1.0), Vector3(-3.6, -0.3, 3.4), Vector3(-4.6, -0.3, -4.0)]:
		var lantern := GolfFuProps.floating_lantern()
		lantern.position = spot
		holder.add_child(lantern)
	var post := GolfFuProps.tide_post()
	post.position = Vector3(5.6, -0.9, 1.5)
	holder.add_child(post)
	var markers := GolfFuProps.shallows_markers(_line(Vector3(6.6, 0, -7.0), Vector3(6.6, 0, 7.0)))
	holder.add_child(markers)
	return holder


func _aboard(n: Node3D) -> void:
	_extra_ball(n, Vector3(0, -0.3 + GolfFuProps.BOAT_DECK_Y + 0.65, 1.3))
	var holder := Node3D.new()
	_fighter(holder, "rabbit", Vector3(0, -0.3 + GolfFuProps.BOAT_DECK_Y, -0.3), PI)
	_extra(n, holder)
	_node(n, "drum").position.y += 0.05


func _pachinko_scene() -> Node3D:
	var holder := Node3D.new()
	var board := GolfFuProps.pachinko_board(GolfFuProps.pachinko_pegs())
	board.position = Vector3(0, 0, 11.0)
	holder.add_child(board)
	var slope := ModelKit.mat(Color("6f9a5c"))
	var drop := 2.6
	var length := 15.0
	var tilt := atan(drop / length)
	var ramp := ModelKit.part(holder, ModelKit.box(Vector3(9.0, 0.4, sqrt(length * length + drop * drop))), slope,
		Vector3(0, -drop * 0.5 - 0.2, 11.0 - length * 0.5))
	ramp.rotation.x = -tilt
	ModelKit.part(holder, ModelKit.box(Vector3(9.0, 0.4, 7.0)), slope, Vector3(0, -drop - 0.2, 11.0 - length - 3.5))
	return holder


func _pegs(n: Node3D) -> void:
	_extra_ball(n, Vector3(0.9, -1.2 + 0.65, 3.6))


func _back_scene() -> Node3D:
	var holder := Node3D.new()
	var back := GolfFuProps.dragon_back(20.0, 3.0, 2.0)
	back.position = Vector3(0, 0, 10.0)
	holder.add_child(back)
	var glow := ModelKit.mat(Color("5a1d10"))
	ModelKit.part(holder, ModelKit.box(Vector3(9, 0.2, 20)), glow, Vector3(0, -2.5, 0))
	return holder


func _crumble(n: Node3D) -> void:
	_node(n, "tile_4").rotation = Vector3(0.03, 0, -0.04)
	for name: String in ["tile_5", "tile_6"]:
		_node(n, name).visible = false
	var t7 := _node(n, "tile_7")
	t7.position.y -= 0.35
	t7.rotation = Vector3(-0.06, 0, 0.05)


func _tip(n: Node3D, way := -1.0) -> void:
	# way -1: the far (-Z) end down (rotation.x falls); +1: the near end down.
	var deck := _node(n, "deck")
	deck.rotation.x = way * GolfFuProps.seesaw_tilt()
	var gain: float = _prop(n).get_meta("dial_gain")
	_node(n, "needle").rotation.y = deck.rotation.x * gain
	var holder := Node3D.new()
	var end := deck.global_transform * Vector3(0, 0.3, way * 9.0)
	_fighter(holder, "bear", end - _prop(n).global_position, PI)
	_extra(n, holder)


func _wind_scene() -> Node3D:
	var holder := Node3D.new()
	var dragon := GolfFuProps.wind_dragon()
	dragon.position = Vector3(0.0, -1.0, 0.0)
	dragon.rotation.y = PI / 2.0
	holder.add_child(dragon)
	var plank := GolfFuProps.plank(16.0)
	plank.position = Vector3(-4.0, 0, 0)
	holder.add_child(plank)
	return holder


func _inhale(n: Node3D) -> void:
	_node(n, "cheeks").scale = Vector3.ONE * GolfFuProps.WIND_PUFF
	_node(n, "inhale").visible = true
	_node(n, "head").position.z += 0.25


func _gust(n: Node3D) -> void:
	_node(n, "jaw").rotation.x = GolfFuProps.WIND_JAW_OPEN
	_node(n, "breath").visible = true
	_lit(n, "breath_mat", 1.2)
	_extra_ball(n, Vector3(-4.6, 0.65, 0.8))


func _beside_stone(n: Node3D) -> void:
	var stone := GolfFuProps.dragon_head()
	stone.position = Vector3(6.5, 0, 3.5)
	_extra(n, stone)


func _kicker_scene() -> Node3D:
	var holder := Node3D.new()
	var ramp := GolfFuProps.kicker("ramp", 1.8, 2.0, 0.55)
	ramp.position = Vector3(-5.0, 0, 0)
	holder.add_child(ramp)
	var ski := GolfFuProps.kicker("ski_jump", 1.0, 2.6, 0.7)
	holder.add_child(ski)
	var tongue := GolfFuProps.kicker("tongue", 1.4, 2.2, 0.6)
	tongue.position = Vector3(5.0, 0, 0)
	holder.add_child(tongue)
	return holder


func _beside_tail(n: Node3D) -> void:
	var tail := GolfFuProps.dragon_tail()
	tail.position = Vector3(9.5, 0, 1.0)
	tail.rotation.y = PI
	_extra(n, tail)


func _front_runner_scene() -> Node3D:
	var holder := Node3D.new()
	var top := 2.2313
	var rig := FileAccess.get_file_as_string("res://assets/fighters/tiger.rig.json")
	var data: Variant = JSON.parse_string(rig)
	if data is Dictionary and (data as Dictionary).has("head_top"):
		top = float((data as Dictionary)["head_top"])
	# The fighters and ball go on the subject, not the prop, so the stats count the lantern only.
	_fighter(_subject, "tiger", Vector3(0, 0, 0), PI + 0.4)
	var lantern := GolfFuProps.front_runner_lantern()
	lantern.position = Vector3(0, top + 0.35, 0)
	holder.add_child(lantern)
	return holder
