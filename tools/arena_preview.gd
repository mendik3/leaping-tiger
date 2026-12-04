extends SceneTree
## Renders every Arena through the match camera, to check floors and awakened
## Props by eye in one short window run (no server, no match). Per arena it
## saves one sheet, <out>/arena_<id>.png: the whole floor with two fighters on
## it, the floor shrunk by sudden death, and its first Prop awakened, close up,
## at a few moments of its awakening. Needs a window (not --headless):
##   godot --path . --window-size 960x540 --script res://tools/arena_preview.gd -- <out dir> [arena,arena...]

const CAMERA_POS := Vector3(0, 17, 13)  ## the match camera (client.gd)
const CAMERA_LOOK := Vector3(0, 0, 0.5)
const DT := 1.0 / 60.0
## Seconds after the awakening of each close-up frame.
const WAKE_TIMES: Array[float] = [0.08, 0.22, 0.45, 1.2]
const SHRUNK := 5.5  ## arena radius for the sudden-death frame

var _out := "user://"
var _ids: Array[String] = []
var _world: Node3D
var _arena: Node3D
var _top: CylinderMesh
var _edge: CylinderMesh
var _camera: Camera3D
var _backdrop: Backdrop
var _view: ArenaView
var _hazard: Hazard
var _fighters: Array[Node3D] = []
var _shots: Array[Image] = []
var _step := 0          ## which arena
var _phase := 0         ## what is being set up / shot for it
var _wait := 0          ## frames to let render before the next shot
var _wake_time := 0.0   ## seconds since the awakening
var _wake_i := 0        ## which WAKE_TIMES frame is next
var _radius := Rules.ARENA_RADIUS


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		for id in args[1].split(","):
			_ids.append(id)
	else:
		for id: String in Rules.ARENAS:
			_ids.append(id)
	DirAccess.make_dir_recursive_absolute(_out)
	_build_world()


func _build_world() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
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
	_camera = Camera3D.new()
	_camera.fov = 50
	_world.add_child(_camera)
	_camera.look_at_from_position(CAMERA_POS, CAMERA_LOOK)
	_arena = Node3D.new()
	_world.add_child(_arena)
	var edge := MeshInstance3D.new()
	_edge = CylinderMesh.new()
	_edge.top_radius = 1.0
	_edge.bottom_radius = 0.8
	_edge.height = 1.0
	_edge.radial_segments = 64
	edge.mesh = _edge
	edge.position.y = -0.5
	_arena.add_child(edge)
	var top := MeshInstance3D.new()
	_top = CylinderMesh.new()
	_top.top_radius = 0.95
	_top.bottom_radius = 0.95
	_top.height = 0.02
	_top.radial_segments = 64
	top.mesh = _top
	top.position.y = 0.005
	_arena.add_child(top)
	_backdrop = Backdrop.new()
	_world.add_child(_backdrop)
	_backdrop.setup(env, _arena)
	for k in 2:
		var f := _stand_in([Color("f2efe6"), Color("c98a4a")][k], [Color("d24a3a"), Color("3a7bd2")][k])
		_world.add_child(f)
		_fighters.append(f)


## A fighter-sized stand-in (client.gd's models need the Net autoload): a
## furry body and head with a coloured sash, for judging contrast.
func _stand_in(fur: Color, sash: Color) -> Node3D:
	var f := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = ModelKit.capsule(0.5, 1.3)
	body.material_override = ModelKit.mat(fur)
	body.position.y = 0.65
	f.add_child(body)
	var head := MeshInstance3D.new()
	head.mesh = ModelKit.sphere(0.36)
	head.material_override = ModelKit.mat(fur)
	head.position.y = 1.5
	f.add_child(head)
	var belt := MeshInstance3D.new()
	belt.mesh = ModelKit.torus(0.44, 0.56)
	belt.material_override = ModelKit.mat(sash)
	belt.position.y = 0.75
	f.add_child(belt)
	var club := MeshInstance3D.new()
	club.mesh = ModelKit.cyl(0.04, 0.04, 1.2)
	club.material_override = ModelKit.mat(Color("3a2a1a"))
	club.position = Vector3(0.55, 0.7, 0.2)
	club.rotation.z = 0.5
	f.add_child(club)
	return f


func _set_arena(id: String) -> void:
	if _view != null:
		_view.queue_free()
	_hazard = Hazard.make(id)
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color("c9a46a")
	_top.material = top_mat
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color("e9ddc3")
	_edge.material = edge_mat
	_view = ArenaView.make(id)
	_world.add_child(_view)
	_view.build(top_mat, edge_mat)
	_backdrop.apply(_view)
	_set_radius(Rules.ARENA_RADIUS)
	_fighters[0].position = Vector3(-2.6, 0, 3.4)
	_fighters[1].position = Vector3(3.2, 0, -0.6)
	_fighters[0].rotation.y = 0.8
	_fighters[1].rotation.y = -2.2
	_camera.look_at_from_position(CAMERA_POS, CAMERA_LOOK)


func _set_radius(r: float) -> void:
	_radius = r
	_arena.scale = Vector3(r, 1.0, r)


## Where the arena's first Prop is, and wakes it (as a snapshot and its event would).
func _wake() -> Vector3:
	var id := _hazard.arena_id
	for field in ["stones", "buckets", "crates", "tiles"]:
		var props := _hazard.get(field) as LooseProps
		if props != null:
			props.wake_left[0] = 3.0
			props.wake_by[0] = 1
			_view.on_event({"t": "prop_wake", "k": props.kind, "i": 0, "by": 1, "to": 2,
				"x": props.pos[0].x, "z": props.pos[0].y})
			return Vector3(props.pos[0].x, 0.0, props.pos[0].y)
	match id:
		"frozen_pond":
			var c: Vector2 = Rules.ICE_THIN_SPOTS[0]
			(_hazard.get("run_left") as Array)[0] = 1.5
			(_hazard.get("run_pos") as Array)[0] = c
			_view.on_event({"t": "prop_wake", "k": "ice", "i": 0, "by": 1, "to": 2, "x": c.x, "z": c.y})
			return Vector3(c.x, 0.0, c.y)
		"volcano_rim":
			var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[0]
			_hazard.set("roll_mask", 1)
			(_hazard.get("fuse_at") as Array)[0] = 0.0
			_view.on_event({"t": "prop_wake", "k": "rock", "i": 0, "by": 1, "to": 2, "x": c.x, "z": c.y})
			return Vector3(c.x, 0.0, c.y)
		"bamboo_grove":
			var c: Vector2 = Rules.STALK_SPOTS[4]
			_view.on_event({"t": "prop_wake", "k": "stalk", "i": 4, "by": 1, "to": 2, "x": c.x, "z": c.y})
			return Vector3(c.x, 0.0, c.y)
	return Vector3.INF


func _process(_delta: float) -> bool:
	if _step >= _ids.size():
		return true
	var id := _ids[_step]
	if _view == null or _phase == 0:
		_set_arena(id)
		_phase = 1
		_wait = 8  # the floor art bakes over a couple of frames
		return false
	_view.update_view(_hazard, _wake_time, _radius, DT)
	if _wait > 0:
		_wait -= 1
		return false
	match _phase:
		1:  # the whole floor
			_shot()
			_set_radius(SHRUNK)
			_phase = 2
			_wait = 3
		2:  # sudden death
			_shot()
			_set_radius(Rules.ARENA_RADIUS)
			for f in _fighters:
				f.visible = false
			var at := _wake()
			if at == Vector3.INF:  # no Prop (the dojo)
				_sheet(id)
				for f in _fighters:
					f.visible = true
				_step += 1
				_phase = 0
				return false
			_camera.look_at_from_position(at + Vector3(0, 3.4, 2.6), at + Vector3(0, 0.4, 0))
			_wake_time = 0.0
			_wake_i = 0
			_phase = 3
		3:  # the awakening, close up
			_wake_time += DT
			if _wake_time >= WAKE_TIMES[_wake_i]:
				_shot()
				_wake_i += 1
				if _wake_i >= WAKE_TIMES.size():
					_sheet(id)
					for f in _fighters:
						f.visible = true
					_step += 1
					_phase = 0
	return false


func _shot() -> void:
	var img := root.get_texture().get_image()
	if img == null:
		img = Image.create(8, 8, false, Image.FORMAT_RGB8)
	img.convert(Image.FORMAT_RGB8)
	_shots.append(img)


func _sheet(id: String) -> void:
	var w := _shots[0].get_width()
	var h := _shots[0].get_height()
	var cols := 3
	var rows := ceili(_shots.size() / float(cols))
	var sheet := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for n in _shots.size():
		var img := _shots[n]
		img.resize(w, h)
		sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((n % cols) * w, (n / cols) * h))
	var path := "%s/arena_%s.png" % [_out, id]
	sheet.save_png(path)
	print("[arena_preview] saved %s" % path)
	_shots.clear()
