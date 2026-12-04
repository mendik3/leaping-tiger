extends SceneTree
## Close-up looks at the Fighter models (client.gd's build_fighter_model), to
## check them by eye, and their cost.
##   godot --headless --path . --script res://tools/fighter_preview.gd -- <out dir> perf
##       build time, nodes, draw calls (visible surfaces) and vertices per model
##   godot --path . --script res://tools/fighter_preview.gd -- <out dir> [sheets]
##       (needs a window) contact sheets: portraits.png and heads.png (each animal
##       three-quarter on), top.png (all twelve through the match camera),
##       faces.png (each FighterFace expression per animal, if there is one) and
##       victory_<animal>.png (the victory dance, framed on the face)

const ANIMALS: Array[String] = ["panda", "bear", "rhino", "elephant", "tiger", "monkey", "crane", "kangaroo",
	"rabbit", "mouse", "frog", "duck"]
const VICTORY_TIMES: Array[float] = [0.15, 0.5, 0.9, 1.3, 1.7, 2.1, 2.5, 2.9, 3.4]
const EXPRESSIONS: Array[String] = ["neutral", "blink", "focused", "pained", "dizzy", "joy"]
const CELL := Vector2i(400, 400)

var _out := "user://"
var _client: Node
var _world: Node3D
var _cam: Camera3D
var _jobs: Array = []  ## [callable that sets the scene up, sheet name, cell index]
var _sheets: Dictionary = {}  ## name -> [Image, columns]
var _frame := 0
var _job := -1
var _view: Node3D


func _init() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


## On the first frame, once the autoloads (Net, which client.gd names) are in.
func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	if args.size() > 1 and args[1] == "perf":
		_perf()
		quit()
		return
	_setup_world()
	_plan()
	process_frame.connect(_tick)
	_frame = -2


func _perf() -> void:
	var lines: Array[String] = ["animal     first_ms build_ms  nodes  meshes  draws  verts"]
	var total := [0.0, 0, 0, 0, 0, 0.0]
	for a in ANIMALS:
		var best := 1e9
		var first := 0.0
		var v: Node3D = null
		for i in 5:
			var t0 := Time.get_ticks_usec()
			var m: Node3D = _client.call("build_fighter_model", a, Color("e8574b"))
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			if i == 0:
				first = ms
			else:
				best = minf(best, ms)
			if v != null:
				v.free()
			v = m
		# Exercise the face through every state, expression and the victory dance.
		_client.set("_anim_dt", 1.0 / 60.0)
		for st: int in [Fighter.State.NORMAL, Fighter.State.CHARGING, Fighter.State.KNOCKBACK, Fighter.State.NORMAL,
				Fighter.State.SWING, Fighter.State.PARRY]:
			for f in 10:
				_client.call("_pose", v, Vector3.ZERO, Vector2(0, 1), st, f / 60.0, 0.8, 0.2, a, 0.0)
		for k in 40:
			_client.call("_pose", v, Vector3.ZERO, Vector2(0, 1), Fighter.State.NORMAL, 0.0, 0.0, 0.0, a, 0.0, false,
				Vector3.ZERO, k * 0.1)
		for e in EXPRESSIONS:
			(v.get_meta("face") as Object).call("preview", v, e)
		var s := _count(v, true)
		var nodes := _nodes(v)
		lines.append("%-10s %8.2f %8.2f %6d %7d %6d %6d" % [a, first, best, nodes, s[0], s[1], s[2]])
		total[5] += first
		total[0] += best
		total[1] += nodes
		total[2] += s[0]
		total[3] += s[1]
		total[4] += s[2]
		v.free()
	lines.append("%-10s %8.2f %8.2f %6d %7d %6d %6d" % ["TOTAL", total[5], total[0], total[1], total[2], total[3], total[4]])
	var text := "\n".join(lines)
	print(text)
	var f := FileAccess.open(_out + "/perf.txt", FileAccess.WRITE)
	f.store_string(text + "\n")


func _nodes(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _nodes(k)
	return c


## [mesh instances, visible surfaces (draw calls), visible vertices]
func _count(n: Node, shown: bool) -> Array:
	var out := [0, 0, 0]
	var vis := shown and (not (n is Node3D) or (n as Node3D).visible)
	if n is MeshInstance3D:
		out[0] += 1
		var mesh := (n as MeshInstance3D).mesh
		if vis and mesh != null:
			out[1] += mesh.get_surface_count()
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				out[2] += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in n.get_children():
		var sub := _count(k, vis)
		for i in 3:
			out[i] += sub[i]
	return out


func _setup_world() -> void:
	root.size = CELL * 2
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("d9cfb8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.8)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	_world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 9.0
	disc.bottom_radius = 9.0
	disc.height = 0.1
	floor_mesh.mesh = disc
	floor_mesh.position.y = -0.05
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("b89a6a")
	floor_mesh.material_override = fm
	_world.add_child(floor_mesh)
	_cam = Camera3D.new()
	_cam.fov = 30
	_world.add_child(_cam)


func _sheet(name: String, cols: int, count: int) -> void:
	var rows := ceili(count / float(cols))
	_sheets[name] = [Image.create(CELL.x * cols, CELL.y * rows, false, Image.FORMAT_RGB8), cols]


func _plan() -> void:
	var face_script: Script = null
	if ResourceLoader.exists("res://scripts/client/fighter_face.gd"):
		face_script = load("res://scripts/client/fighter_face.gd")
	_sheet("portraits", 4, ANIMALS.size())
	_sheet("heads", 4, ANIMALS.size())
	_sheet("top", 1, 1)
	for i in ANIMALS.size():
		var a := ANIMALS[i]
		_jobs.append([func() -> void: _show(a, -1.0, "", false), "portraits", i])
		_jobs.append([func() -> void: _show(a, -1.0, "", true), "heads", i])
	_jobs.append([func() -> void: _show_all(), "top", 0])
	if face_script != null:
		_sheet("faces", EXPRESSIONS.size(), ANIMALS.size() * EXPRESSIONS.size())
		for i in ANIMALS.size():
			for k in EXPRESSIONS.size():
				var a := ANIMALS[i]
				var e := EXPRESSIONS[k]
				_jobs.append([func() -> void: _show(a, -1.0, e, true), "faces", i * EXPRESSIONS.size() + k])
	for i in ANIMALS.size():
		var a := ANIMALS[i]
		_sheet("victory_" + a, 3, VICTORY_TIMES.size())
		for k in VICTORY_TIMES.size():
			var t := VICTORY_TIMES[k]
			_jobs.append([func() -> void: _show(a, t, "", true), "victory_" + a, k])


func _clear() -> void:
	for n in _world.get_children():
		if n.has_meta("model"):
			n.free()
	_view = null


## One animal, three-quarter on; t >= 0: its victory dance t seconds in.
## expr: a FighterFace expression to force. close: framed on the head.
func _show(animal: String, t: float, expr: String, close: bool) -> void:
	_clear()
	var v: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	v.set_meta("model", true)
	_world.add_child(v)
	_view = v
	var turn := 0.5 if expr == "" and t < 0.0 else (0.2 if expr != "" else 0.45)
	var facing := Vector2(sin(turn), cos(turn))
	_client.set("_anim_still", true)
	_client.set("_anim_dt", 1.0 / 60.0)
	_client.call("_pose", v, Vector3.ZERO, facing, Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0, false,
		Vector3.ZERO, t)
	if v.has_meta("face"):
		var face: Object = v.get_meta("face")
		if expr != "":
			face.call("preview", v, expr)
	var top := float(v.get_meta("head_top", 2.0))
	var h := float(v.get_meta("h", 2.0))
	if close:
		var head := Vector3(0, top * 0.78, 0)
		if t >= 0.0:
			# Follow the face through the dance: the eyes' pivot, wherever the body has gone.
			var eyes: Array = (v.get_meta("face_rig", {}) as Dictionary).get("eyes", [])
			if not eyes.is_empty():
				var body := v.get_node("Body") as Node3D
				head = v.transform * body.transform * ((eyes[0] as Dictionary)["pivot"] as Node3D).position
		var d := maxf(1.6, top * 0.95)
		_cam.look_at_from_position(head + Vector3(0, top * 0.08, d * 2.4), head)
	else:
		var mid := Vector3(0, top * 0.5, 0)
		_cam.look_at_from_position(mid + Vector3(0, top * 0.25, top * 3.4 + h), mid)


## All twelve on a grid, seen from the match camera's angle and distance.
func _show_all() -> void:
	_clear()
	for i in ANIMALS.size():
		var v: Node3D = _client.call("build_fighter_model", ANIMALS[i], Color("e8574b"))
		v.set_meta("model", true)
		_world.add_child(v)
		_client.call("_pose", v, Vector3((i % 4 - 1.5) * 2.2, 0.0, (floorf(i / 4.0) - 1.0) * 2.4), Vector2(0, 1),
			Fighter.State.NORMAL, 0.0, 0.0, 0.0, ANIMALS[i], 0.0)
	_cam.fov = 50
	_cam.look_at_from_position(Vector3(0, 17, 13) * 0.62, Vector3(0, 0, 0.5))


func _tick() -> void:
	_frame += 1
	if _frame < (3 if _job > 0 else 12):
		return
	if _job >= 0:
		var j: Array = _jobs[_job]
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var s: Array = _sheets[String(j[1])]
		var img := s[0] as Image
		var cols := int(s[1])
		var n := int(j[2])
		if String(j[1]) == "top":
			img.copy_from(shot)
		else:
			shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i((n % cols) * CELL.x, (n / cols) * CELL.y))
		_cam.fov = 30
	_job += 1
	if _job >= _jobs.size():
		for k: String in _sheets:
			var path := "%s/%s.png" % [_out, k]
			(_sheets[k][0] as Image).save_png(path)
		print("sheets saved to ", _out)
		quit()
		return
	(_jobs[_job][0] as Callable).call()
	_frame = 0
