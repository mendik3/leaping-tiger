extends SceneTree
## Shots of the Wooden dummies' (mook jongs') swept trails on a real hole
## (new_bamboo_bend: a lone dummy and the three-dummy gauntlet), through the
## Golf-Fu camera and a low camera, each rendered in its own SubViewport while
## the hole runs at 60 fps. Writes <out>/sheet.png (2 x 2) and, given a second
## sheet, <out>/compare.png (that one above this one). Needs a window; keep it
## off the screen:
##
##   godot --path . --fixed-fps 60 --position 4000,4000 --resolution 640x360 \
##       --script res://tools/dummy_fx_shot.gd -- build/dummy_fx/after [build/dummy_fx/before/sheet.png]

const COURSE := "new_bamboo_bend"
const SIZE := Vector2i(640, 360)
const DT := 1.0 / 60.0
const GOLF_CAM := Vector3(0, 27, 21)  ## client.gd GONG_CAMERA_POS
const GOLF_FOV := 32.5
## [title, dummy index to look at, fight time of the shot, camera: "golf" (the
## game's own), "near" (the same, closer), "low" (beside it) or "lane" (down
## the lane from before it)]
const SHOTS: Array[Array] = [
	["Golf-Fu camera, gauntlet, arms down", 2, 2.4, "golf"],
	["closer, first dummy's arms just dropped", 2, 4.75, "near"],
	["low camera, lone dummy", 0, 6.0, "low"],
	["down the lane, gauntlet", 1, 10.4, "lane"],
]
const RUN_IN := 1.5  ## s the hole runs before each shot

var _out := "build/dummy_fx"
var _before := ""
var _world: Node3D
var _hazard: Hazard
var _view: ArenaView
var _vp: SubViewport
var _cam: Camera3D
var _shot := 0
var _t := 0.0
var _wait := 0
var _images: Array[Image] = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_before = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fc3d8")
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
	_cam = Camera3D.new()
	_cam.fov = GOLF_FOV
	_world.add_child(_cam)
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}], COURSE)
	_hazard = sim.hazard
	_view = ArenaView.make(COURSE)
	_world.add_child(_view)
	_view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	_start_shot()


func _start_shot() -> void:
	_t = float(SHOTS[_shot][2]) - RUN_IN
	_wait = 0


func _process(_delta: float) -> bool:
	if _shot >= SHOTS.size():
		return true
	var shot: Array = SHOTS[_shot]
	_view.update_view(_hazard, _t, 0.0, DT)
	var spec := (_hazard as GolfFu).layout()
	var d: Dictionary = GolfFuMookJongs.dummies(spec)[int(shot[1])]
	var at: Vector2 = d["at"]
	var y := _hazard.ground_height(Vector3(at.x, 0, at.y))
	var focus := Vector3(at.x, y, at.y)
	match String(shot[3]):
		"golf":
			_cam.fov = GOLF_FOV
			_cam.look_at_from_position(focus + GOLF_CAM, focus)
		"near":
			_cam.fov = GOLF_FOV
			_cam.look_at_from_position(focus + GOLF_CAM * 0.5, focus)
		"low":
			_cam.fov = 50.0
			_cam.look_at_from_position(focus + Vector3(-4.5, 1.3, 5.5), focus + Vector3(0, 0.6, 0))
		"lane":
			_cam.fov = 50.0
			var s0 := float(d["s"])
			var from := GolfFuPath.path_point(spec, s0 - 6.0, 0.8)
			var to := GolfFuPath.path_point(spec, s0 + 2.0, 0.0)
			_cam.look_at_from_position(Vector3(from.x, y + 1.5, from.y), Vector3(to.x, y + 0.4, to.y))
	if _t < float(shot[2]):
		_t += DT
		return false
	if _wait < 2:  # let the frame reach the texture
		_wait += 1
		return false
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_images.append(img)
	print("shot ", _shot, ": ", shot[0])
	_shot += 1
	if _shot < SHOTS.size():
		_start_shot()
		return false
	_save()
	return true


func _save() -> void:
	var sheet := Image.create(SIZE.x * 2, SIZE.y * 2, false, Image.FORMAT_RGB8)
	for i in _images.size():
		sheet.blit_rect(_images[i], Rect2i(Vector2i.ZERO, SIZE), Vector2i((i % 2) * SIZE.x, (i / 2) * SIZE.y))
	sheet.save_png(_out.path_join("sheet.png"))
	print("saved ", _out.path_join("sheet.png"))
	if _before == "":
		return
	var before := Image.load_from_file(_before)
	if before == null:
		return
	before.convert(Image.FORMAT_RGB8)
	var both := Image.create(sheet.get_width(), sheet.get_height() * 2 + 8, false, Image.FORMAT_RGB8)
	both.fill(Color.BLACK)
	both.blit_rect(before, Rect2i(Vector2i.ZERO, before.get_size()), Vector2i.ZERO)
	both.blit_rect(sheet, Rect2i(Vector2i.ZERO, sheet.get_size()), Vector2i(0, sheet.get_height() + 8))
	var path := _out.get_base_dir().path_join("compare.png")
	both.save_png(path)
	print("saved ", path)
