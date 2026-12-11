extends SceneTree
## The in-game reference renders the image model is given (tools/art/make_images.py):
## each Fighter's model as the game builds it (client.gd's build_fighter_model),
## standing three-quarter on, one PNG per animal, so a portrait keeps the game's own
## low-poly shapes and colours, cropped square round the model. Needs a window
## (not --headless):
##   godot --path . --script res://tools/art/reference_shots.gd -- tools/art/reference [animal,animal...]
## Each Arena's reference is the whole-floor frame (top left) of its
## tools/arena_preview.gd sheet, cropped out headless:
##   godot --path . --window-size 960x540 --script res://tools/arena_preview.gd -- /tmp/arenas
##   godot --headless --path . --script res://tools/art/reference_shots.gd -- tools/art/reference arenas /tmp/arenas

const CELL := Vector2i(768, 768)
const SIDE := 768  ## the saved references' size, square
const ARENA_SIZE := Vector2i(1024, 620)  ## an Arena reference (the sheet's frames are 16:9.7)
const COLOR := Color("e8574b")  ## the first slot's colour, as in the Room's fighter showcase

var _out := "res://tools/art/reference"
var _animals: Array[String] = []
var _client: Node
var _world: Node3D
var _cam: Camera3D
var _i := -1
var _frame := 0


func _init() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 2 and args[1] == "arenas":
		_crop_arenas(args[2])
		quit()
		return
	if args.size() > 1:
		for a: String in args[1].split(","):
			_animals.append(a)
	else:
		for a: String in Rules.ANIMALS:
			_animals.append(a)
	DirAccess.make_dir_recursive_absolute(_out)
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	root.size = CELL
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("e9dfc8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -25, 0)
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	_world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30
	_world.add_child(_cam)
	process_frame.connect(_tick)
	_next()


func _next() -> void:
	for n: Node in _world.get_children():
		if n.has_meta("model"):
			n.free()
	_i += 1
	_frame = 0
	if _i >= _animals.size():
		quit()
		return
	var a := _animals[_i]
	var v: Node3D = _client.call("build_fighter_model", a, COLOR)
	v.set_meta("model", true)
	_world.add_child(v)
	_client.set("_anim_still", true)
	_client.set("_anim_dt", 1.0 / 60.0)
	_client.call("_pose", v, Vector3.ZERO, Vector2(sin(0.5), cos(0.5)), Fighter.State.NORMAL, 0.0, 0.0, 0.0, a, 0.0)
	var top := float(v.get_meta("head_top", 2.0))
	var mid := Vector3(0, top * 0.52, 0)
	_cam.look_at_from_position(mid + Vector3(0, top * 0.3, top * 3.1 + 1.2), mid)


func _tick() -> void:
	_frame += 1
	if _i >= _animals.size() or _frame < 12:
		return
	var shot := _square(root.get_texture().get_image())
	var path := "%s/fighter_%s.jpg" % [_out, _animals[_i]]
	shot.save_jpg(path, 0.9)
	print("wrote ", path)
	_next()


## The shot cropped to a square round everything that is not the backdrop's
## colour, with a margin, at SIDE pixels.
func _square(shot: Image) -> Image:
	shot.convert(Image.FORMAT_RGB8)
	var bg := shot.get_pixel(2, 2)
	var lo := Vector2i(shot.get_width(), shot.get_height())
	var hi := Vector2i(-1, -1)
	for y in range(0, shot.get_height(), 2):
		for x in range(0, shot.get_width(), 2):
			var c := shot.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.06:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		return shot
	var centre := (lo + hi) / 2
	var half := int(maxi(hi.x - lo.x, hi.y - lo.y) * 0.62)
	var out := Image.create(half * 2, half * 2, false, Image.FORMAT_RGB8)
	out.fill(bg)
	var src := Rect2i(centre - Vector2i(half, half), Vector2i(half * 2, half * 2))
	var clipped := src.intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
	out.blit_rect(shot, clipped, clipped.position - src.position)
	out.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	return out


## Each arena_<id>.png sheet in dir: its first frame (the whole floor, a third
## of the sheet wide and half of it high) to <out>/arena_<id>.png.
func _crop_arenas(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for id: String in Rules.ARENAS:
		var sheet := Image.load_from_file("%s/arena_%s.png" % [dir, id])
		if sheet == null:
			push_error("no sheet for " + id)
			continue
		sheet.convert(Image.FORMAT_RGB8)
		var frame := sheet.get_region(Rect2i(0, 0, sheet.get_width() / 3, sheet.get_height() / 2))
		frame.resize(ARENA_SIZE.x, ARENA_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var path := "%s/arena_%s.jpg" % [_out, id]
		frame.save_jpg(path, 0.9)
		print("wrote ", path)
