extends SceneTree
## Renders each Golf-Fu course through the course camera, to check its look,
## Risers and Sliders by eye (no server, no match). Per course it saves
## <out>/golf_<id>.png: four views along the hole at different fight times,
## so Risers are caught sunk, warning, rising and up. Needs a window:
##   godot --path . --window-size 960x540 --script res://tools/golf_preview.gd -- <out dir> [course,course...]

const CAMERA_POS := Vector3(0, 27, 21)  ## client.gd GONG_CAMERA_POS
const CAMERA_LOOK := Vector3(0, 0, 0.5)
const CAMERA_FOV := 32.5
## [camera x, fight_time] for each frame of a sheet.
const FRAMES: Array[Vector2] = [Vector2(-21, 0.6), Vector2(-7, 2.4), Vector2(7, 4.4), Vector2(21, 3.1)]

var _out := "user://"
var _ids: Array[String] = []
var _world: Node3D
var _camera: Camera3D
var _backdrop: Backdrop
var _view: ArenaView
var _hazard: Hazard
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
	_camera.fov = CAMERA_FOV
	_world.add_child(_camera)
	_backdrop = Backdrop.new()
	_world.add_child(_backdrop)
	_backdrop.setup(env, null)


func _set_course(id: String) -> void:
	if _view != null:
		_view.queue_free()
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], id)
	_hazard = sim.hazard
	var course := _hazard as GolfFu
	# Spread the balls along the hole so they show in the frames.
	var spots: Array[Vector2] = [Vector2(-18, 1), Vector2(5, -2)]
	var slot := 0
	for fid: int in course.balls:
		var ball := course.ball_for(fid)
		ball.pos = Vector3(spots[slot].x, 0, spots[slot].y)
		slot += 1
	_view = ArenaView.make(id)
	_world.add_child(_view)
	_view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	_backdrop.apply(_view)


func _process(_delta: float) -> bool:
	if _step >= _ids.size():
		return true
	if _view == null:
		_set_course(_ids[_step])
		_wait = 8
	var f := FRAMES[_frame]
	_view.update_view(_hazard, f.y, 0.0, 1.0)
	var follow := Vector3(f.x, _hazard.ground_height(Vector3(f.x, 0, 0)), 0)
	_camera.look_at_from_position(CAMERA_POS + follow, CAMERA_LOOK + follow)
	if _wait > 0:
		_wait -= 1
		return false
	_shots.append(root.get_viewport().get_texture().get_image())
	_frame += 1
	_wait = 3
	if _frame < FRAMES.size():
		return false
	_save_sheet(_ids[_step])
	_shots.clear()
	_frame = 0
	_wait = 0
	_step += 1
	_view.queue_free()
	_view = null
	return false


func _save_sheet(id: String) -> void:
	var w := _shots[0].get_width()
	var h := _shots[0].get_height()
	var sheet := Image.create(w * 2, h * 2, false, _shots[0].get_format())
	for i in _shots.size():
		sheet.blit_rect(_shots[i], Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	var path := _out.path_join("golf_%s.png" % id)
	sheet.save_png(path)
	print("saved ", path)
