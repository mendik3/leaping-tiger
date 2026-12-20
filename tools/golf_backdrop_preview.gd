extends SceneTree
## Renders each winding Golf-Fu hole's scenery (Backdrop + the hole's view)
## through the course camera at spots along the path, one flyover (pulled
## back) frame and one low victory-camera frame that sees the horizon, as a
## 3x2 sheet per hole plus a contact sheet of every hole's middle frames.
## Needs a window; keep it off-screen:
##   godot --path . --position 4000,4000 --resolution 640x360 \
##     --script res://tools/golf_backdrop_preview.gd -- <out dir> [hole,hole...]

const GONG_CAMERA_POS := Vector3(0, 27, 21)  ## client.gd
const CAMERA_LOOK := Vector3(0, 0, 0.5)
const GONG_CAMERA_FOV := 32.5
const VICTORY_CAM_OFFSET := Vector3(0, 5.4, 6.8)
const VICTORY_CAM_LOOK := Vector3(0, 2.3, 0)
## [path fraction, camera pull, victory cam (1) or not (0)] per frame.
const FRAMES: Array[Vector3] = [Vector3(0.0, 1.0, 0), Vector3(0.3, 1.0, 0), Vector3(0.6, 1.22, 0),
	Vector3(1.0, 1.0, 0), Vector3(0.5, 1.3, 0), Vector3(0.75, 1.0, 1)]

var _out := "user://"
var _ids: Array[String] = []
var _world: Node3D
var _camera: Camera3D
var _sun: DirectionalLight3D
var _backdrop: Backdrop
var _view: ArenaView
var _hazard: Hazard
var _shots: Array[Image] = []
var _contact: Array[Image] = []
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
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55, -30, 0)
	_sun.light_color = Color("fff0d8")
	_sun.shadow_enabled = true
	_world.add_child(_sun)
	_camera = Camera3D.new()
	_camera.fov = GONG_CAMERA_FOV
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


func _process(delta: float) -> bool:
	if _step >= _ids.size():
		_save_contact()
		return true
	if _view == null:
		_set_course(_ids[_step])
		_wait = 10
	var f := FRAMES[_frame]
	var spec := (_hazard as GolfFu).layout()
	var at: Vector2 = GolfFu.path_point(spec, GolfFu.path_length(spec) * f.x, 0.0)
	if f.x == 0.0:
		at = spec["tee"]
	elif f.x == 1.0:
		at = spec["cup"]
	var follow := Vector3(at.x, _hazard.ground_height(Vector3(at.x, 0, at.y)), at.y)
	_view.update_view(_hazard, 1.0, 0.0, delta)
	if f.z > 0.5:
		_camera.fov = 50.0
		_camera.look_at_from_position(follow + VICTORY_CAM_OFFSET, follow + VICTORY_CAM_LOOK)
	else:
		_camera.fov = GONG_CAMERA_FOV
		_camera.look_at_from_position(GONG_CAMERA_POS * f.y + follow, CAMERA_LOOK + follow)
	if _wait > 0:
		_wait -= 1
		return false
	_shots.append(root.get_viewport().get_texture().get_image())
	_frame += 1
	_wait = 4
	if _frame < FRAMES.size():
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
	var sheet := Image.create(w * 3, h * 2, false, _shots[0].get_format())
	for i in _shots.size():
		sheet.blit_rect(_shots[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
	var path := _out.path_join("backdrop_%s.png" % id)
	sheet.save_png(path)
	print("saved ", path)
	# The contact sheet keeps the mid-hole and the victory frames, half size.
	for k: int in [1, 5]:
		var small := _shots[k].duplicate() as Image
		small.resize(w / 2, h / 2)
		_contact.append(small)


func _save_contact() -> void:
	if _contact.is_empty():
		return
	var w := _contact[0].get_width()
	var h := _contact[0].get_height()
	var rows := int(ceil(_contact.size() / 6.0))
	var sheet := Image.create(w * 6, h * rows, false, _contact[0].get_format())
	for i in _contact.size():
		sheet.blit_rect(_contact[i], Rect2i(0, 0, w, h), Vector2i((i % 6) * w, (i / 6) * h))
	var path := _out.path_join("contact.png")
	sheet.save_png(path)
	print("saved ", path)
