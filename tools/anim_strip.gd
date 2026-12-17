extends SceneTree
## Clip strips for the animator: a model's clips sampled along their length and
## laid side by side as one PNG per clip, as Godot imports and shades them.
## Needs a window (not --headless):
##     godot --path . --script res://tools/anim_strip.gd -- <out_dir> <glb> <preset> [clips,comma] [frames]
## Presets: "tentacle" (one of the octopus's tentacles alone, from the side and
## from above, with the rail and the sea drawn in), "octopus" (the whole boss,
## from the front and from the match camera's angle), "prop" (anything else:
## fitted to its size, from the side and from the match camera's angle).
## Each cell is labelled with its time in the clip. A plain stand-in sun, not
## the arena's light.

const CELL := Vector2i(360, 300)
const SEA_Y := -1.4

var _out := "build/anim_strip"
var _preset := "prop"
var _frames := 8
var _clips: PackedStringArray = []
var _inst: Node3D
var _anim: AnimationPlayer
var _cam: Camera3D
var _label: Label
var _views: Array = []      ## [position, target, fov or -size (orthogonal)]
var _jobs: Array = []       ## [clip, time, view index, column]
var _job := -1
var _wait := 0
var _sheet: Image = null
var _sheet_clip := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("usage: -- <out_dir> <glb> <preset> [clips] [frames]")
		quit(1)
		return
	_out = args[0]
	_preset = args[2]
	if args.size() > 4:
		_frames = int(args[4])
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().size = CELL
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var world := Node3D.new()
	get_root().add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("cfe3e6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff4e0")
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	var ps := load(args[1]) as PackedScene
	if ps == null:
		print("MISSING ", args[1])
		quit(1)
		return
	_inst = ps.instantiate() as Node3D
	world.add_child(_inst)
	_anim = _inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		print("no AnimationPlayer in ", args[1])
		quit(1)
		return
	if args.size() > 3 and args[3] != "" and args[3] != "all":
		_clips = args[3].split(",")
	else:
		_clips = _anim.get_animation_list()
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true
	_setup(world)
	var layer := CanvasLayer.new()
	get_root().add_child(layer)
	_label = Label.new()
	_label.position = Vector2(6, 2)
	_label.add_theme_color_override("font_color", Color.BLACK)
	_label.add_theme_font_size_override("font_size", 26)
	layer.add_child(_label)
	for clip in _clips:
		if not _anim.has_animation(clip):
			print("no clip ", clip)
			continue
		var length := _anim.get_animation(clip).length
		for v in _views.size():
			for c in _frames:
				_jobs.append([clip, length * float(c) / float(_frames - 1), v, c])
	process_frame.connect(_tick)


func _slab(world: Node3D, size: Vector3, at: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	m.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = mat
	m.position = at
	world.add_child(m)


func _setup(world: Node3D) -> void:
	if _preset == "tentacle":
		# Tentacle 1 alone at the origin, its -Z toward the deck's centre.
		var t := _inst.find_child("tentacle_1", true, false) as Node3D
		for n: Node in t.get_parent().get_children():
			if n is Node3D and n != t:
				(n as Node3D).visible = false
		t.top_level = true
		t.global_transform = Transform3D.IDENTITY
		_slab(world, Vector3(12, 0.1, 14), Vector3(0, -0.05, -7.2), Color("c9a46a"))     # the deck
		_slab(world, Vector3(12, 0.9, 0.3), Vector3(0, 0.45, 0), Color("7a4a2a"))          # the rail
		_slab(world, Vector3(12, 5.0, 0.2), Vector3(0, -2.5, 0.1), Color("6a4226"))        # the hull
		_slab(world, Vector3(12, 0.05, 9), Vector3(0, SEA_Y, 4.7), Color(0.2, 0.5, 0.6, 0.55))  # the sea
		_views = [[Vector3(15, 1.2, -1.0), Vector3(0, 0.6, -1.0), -11.5], [Vector3(0, 17, 9), Vector3(0, 0, -2.2), 36.0]]
	elif _preset == "octopus":
		_inst.rotation_degrees.y = 180.0
		_slab(world, Vector3(34, 0.1, 30), Vector3(0, -0.05, 15), Color("c9a46a"))
		_views = [[Vector3(0, 6, 20), Vector3(0, 3.6, 0), 30.0], [Vector3(0, 25.5, 31.5), Vector3(0, 1.5, 1.0), 24.0]]
	else:
		var box := AABB()
		var first := true
		for mi: Node in _inst.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var r := maxf(box.size.length() * 0.5, 0.3)
		var c := box.get_center()
		_slab(world, Vector3(r * 6, 0.02, r * 6), Vector3(0, -0.012, 0), Color("c9a46a"))
		_views = [[c + Vector3(r * 0.8, r * 0.35, r * 2.2), c, -r * 2.6], [c + Vector3(0, r * 3.4, r * 2.2), c, 40.0]]


func _tick() -> void:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_grab()
		return
	_job += 1
	if _job >= _jobs.size():
		_save()
		quit()
		return
	var j: Array = _jobs[_job]
	if String(j[0]) != _sheet_clip:
		_save()
		_sheet_clip = j[0]
		_sheet = Image.create(CELL.x * _frames, CELL.y * _views.size(), false, Image.FORMAT_RGBA8)
	_anim.play(j[0])
	_anim.seek(float(j[1]), true)
	_anim.pause()
	var v: Array = _views[int(j[2])]
	if float(v[2]) < 0.0:
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = -float(v[2])
	else:
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = float(v[2])
	_cam.look_at_from_position(v[0], v[1], Vector3.UP)
	_label.text = "%s  %.2f s" % [j[0], float(j[1])]
	_wait = 3


func _grab() -> void:
	var j: Array = _jobs[_job]
	var img := get_root().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_size() != CELL:
		img.resize(CELL.x, CELL.y)
	_sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * int(j[3]), CELL.y * int(j[2])))


func _save() -> void:
	if _sheet != null and _sheet_clip != "":
		_sheet.save_png("%s/%s.png" % [_out, _sheet_clip])
		print("strip ", _sheet_clip)
	_sheet = null
