extends SceneTree
## Close-ups of a winding Golf-Fu hole's floor and of every floor piece's
## mouths (where a Bridge, Plank, gong gate, see-saw or the dragon's back
## meets the band), to check the floor's look and that the decks sit cleanly
## on it. Per hole: <out>/floor_<id>.png, a sheet of the course camera at the
## tee, a low close-up of the fairway, the green, and two frames per piece
## (both mouths, from beside it). Needs a window, and the project starts
## maximised, so it flashes a full-size window onto the screen before moving
## it off: helpers must NOT run it while the user is at the computer.
## Off-screen:
##   godot --path . --position 4000,4000 --resolution 960x540 \
##     --script res://tools/golf_floor_shot.gd -- <out dir> [hole,hole...]

const GONG_CAMERA_POS := Vector3(0, 27, 21)  ## client.gd
const GONG_CAMERA_FOV := 32.5
const COLS := 4

var _out := "user://"
var _ids: Array[String] = []
var _world: Node3D
var _port: SubViewport
var _camera: Camera3D
var _sun: DirectionalLight3D
var _backdrop: Backdrop
var _view: ArenaView
var _hazard: Hazard
## Per frame of the current hole: [camera position, look at, fov].
var _frames: Array = []
var _shots: Array[Image] = []
var _step := 0
var _frame := 0
var _wait := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		for id in args[1].split(","):
			_ids.append(id)
	else:
		for id: String in Rules.GOLF_FU_COURSES:
			_ids.append(id)
	DirAccess.make_dir_recursive_absolute(_out)
	# Render into a fixed-size SubViewport; keep the real window small and off-screen.
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(64, 64)
	root.position = Vector2i(5000, 5000)
	_port = SubViewport.new()
	_port.size = Vector2i(1280, 720)
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_port)
	_world = Node3D.new()
	_port.add_child(_world)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.8)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55, -30, 0)
	_sun.shadow_enabled = true
	_world.add_child(_sun)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_backdrop = Backdrop.new()
	_world.add_child(_backdrop)
	_backdrop.setup(env, null)


func _set_course(id: String) -> void:
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], id)
	_hazard = sim.hazard
	_view = ArenaView.make(id)
	_world.add_child(_view)
	_view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	_backdrop.apply(_view)
	_sun.light_color = _backdrop.palette.get("sun", Backdrop.SUN) as Color
	_sun.light_energy = float(_backdrop.palette.get("sun_energy", Backdrop.SUN_ENERGY))
	var spec := (_hazard as GolfFu).layout()
	_frames.clear()
	var tee: Vector2 = spec["tee"]
	_frames.append([_at(tee) + GONG_CAMERA_POS, _at(tee), GONG_CAMERA_FOV])
	var length := GolfFu.path_length(spec)
	var mid := GolfFu.path_point(spec, length * 0.35, 0.0)
	_frames.append([_at(mid) + Vector3(0, 4.5, 5.5), _at(mid), 50.0])
	var cup: Vector2 = spec["cup"]
	_frames.append([_at(cup) + Vector3(0, 6.0, 7.0), _at(cup), 50.0])
	for piece: Dictionary in spec.get("floors", []):
		if piece.has("disc"):
			# A round piece (the turning courtyard): from the course camera, and closer.
			var centre := _at(piece["a"])
			_frames.append([centre + GONG_CAMERA_POS, centre, GONG_CAMERA_FOV])
			_frames.append([centre + Vector3(0, 7.0, 12.0), centre, 55.0])
			continue
		var a: Vector2 = piece["a"]
		var b: Vector2 = piece["b"]
		var d: Vector2 = piece["dir"]
		var side := d.orthogonal()
		for t: float in [float(piece["t0"]), float(piece["t1"])]:
			var p := a.lerp(b, t)
			var look := _at(p)
			var from := look + Vector3(side.x, 0, side.y) * 4.5 - Vector3(d.x, 0, d.y) * 2.0 + Vector3.UP * 2.6
			_frames.append([from, look, 55.0])


func _at(p: Vector2) -> Vector3:
	return Vector3(p.x, _hazard.ground_height(Vector3(p.x, 0, p.y)), p.y)


func _process(delta: float) -> bool:
	if _step >= _ids.size():
		return true
	if _view == null:
		_set_course(_ids[_step])
		_wait = 10
	var f: Array = _frames[_frame]
	_view.update_view(_hazard, 1.0, 0.0, delta)
	_camera.fov = float(f[2])
	_camera.look_at_from_position(f[0], f[1])
	if _wait > 0:
		_wait -= 1
		return false
	_shots.append(_port.get_texture().get_image())
	_frame += 1
	_wait = 4
	if _frame < _frames.size():
		return false
	_save_sheet(_ids[_step])
	_shots.clear()
	_frame = 0
	_wait = 0
	_step += 1
	_view.free()
	_view = null
	return false


func _save_sheet(id: String) -> void:
	var w := _shots[0].get_width()
	var h := _shots[0].get_height()
	var rows := ceili(_shots.size() / float(COLS))
	var sheet := Image.create(w * COLS, h * rows, false, _shots[0].get_format())
	for i in _shots.size():
		sheet.blit_rect(_shots[i], Rect2i(0, 0, w, h), Vector2i((i % COLS) * w, (i / COLS) * h))
	var path := _out.path_join("floor_%s.png" % id)
	sheet.save_png(path)
	print("saved ", path)
