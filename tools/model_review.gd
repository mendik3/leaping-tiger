extends SceneTree
## Review sheets for a Fighter's Blender model (art/blender), rendered by the game
## itself: the code model ("before") beside the Blender one ("after").
##   godot --path . --script res://tools/model_review.gd -- <out dir> <animal> [<variant>] [<other>,<other>]
## variant: the --model-variant value (default "blender"); others: the two fighters
## stood beside it in the match-camera view (default panda,tiger). Writes, labelled:
##   before_after.png  3/4 view and face, before and after
##   turntable.png     front, 3/4, side, back and top (after)
##   faces.png         each FighterFace expression the game uses, before and after
##   match.png         through the match camera at its real distance (1280x720), next to
##                     two others, before and after, and a 3.5x crop of each
##   poses.png         idle, charging, swing, victory moments, before and after
##   index.png         all of the above on one contact sheet
## Needs a window (it renders); kept small and quits when done.

const CELL := Vector2i(440, 440)
const EXPRESSIONS: Array[String] = ["neutral", "blink", "focused", "pained", "dizzy", "joy", "smug"]
const MATCH := Vector2i(1280, 720)

var _out := "user://"
var _animal := "rabbit"
var _variant := "blender"
var _others: Array[String] = ["panda", "tiger"]
var _client: Node
var _world: Node3D
var _floor: MeshInstance3D
var _cam: Camera3D
var _label: Label
var _jobs: Array = []  ## [callable that sets the scene up, sheet, cell index, label, size]
var _sheets: Dictionary = {}  ## name -> [Image, columns, cell size]
var _frame := 0
var _job := -1


func _init() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


func _start() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_out = a[0]
	if a.size() > 1:
		_animal = a[1]
	if a.size() > 2:
		_variant = a[2]
	if a.size() > 3:
		_others.assign(a[3].split(","))
	DirAccess.make_dir_recursive_absolute(_out)
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	_setup_world()
	_plan()
	process_frame.connect(_tick)
	_frame = -2


func _setup_world() -> void:
	root.size = CELL * 2
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("e4dccb")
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
	_floor = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 9.0
	disc.bottom_radius = 9.0
	disc.height = 0.1
	disc.radial_segments = 64
	_floor.mesh = disc
	_floor.position.y = -0.05
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("b89a6a")
	_floor.material_override = fm
	_world.add_child(_floor)
	_cam = Camera3D.new()
	_cam.fov = 30
	_world.add_child(_cam)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(14, 8)
	_label.add_theme_font_size_override("font_size", 40)
	_label.add_theme_color_override("font_color", Color("2a211a"))
	_label.add_theme_color_override("font_outline_color", Color("f4eee2"))
	_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_label)


func _sheet(name: String, cols: int, count: int, cell := CELL) -> void:
	var rows := ceili(count / float(cols))
	_sheets[name] = [Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGB8), cols, cell]


func _job_add(fn: Callable, sheet: String, i: int, label: String, size := CELL * 2) -> void:
	_jobs.append([fn, sheet, i, label, size])


func _plan() -> void:
	var a := _animal
	var who := String(Rules.animal(a).get("title", a))
	_sheet("before_after", 4, 4)
	_job_add(func() -> void: _show(false, 0.5, -1.0, "", false), "before_after", 0, "%s  before (code)" % who)
	_job_add(func() -> void: _show(true, 0.5, -1.0, "", false), "before_after", 1, "%s  after (%s)" % [who, _variant])
	_job_add(func() -> void: _show(false, 0.2, -1.0, "neutral", true), "before_after", 2, "before: face")
	_job_add(func() -> void: _show(true, 0.2, -1.0, "neutral", true), "before_after", 3, "after: face")
	var turns := [["front", 0.0, 8.0], ["3/4", 0.75, 14.0], ["side", PI / 2, 8.0], ["back", PI, 12.0], ["top", 0.0, 70.0]]
	_sheet("turntable", 5, 5)
	for i in turns.size():
		var tn: Array = turns[i]
		_job_add(func() -> void: _turn(float(tn[1]), float(tn[2])), "turntable", i, "after: %s" % tn[0])
	_sheet("faces", EXPRESSIONS.size(), EXPRESSIONS.size() * 2)
	for row in 2:
		for k in EXPRESSIONS.size():
			var e := EXPRESSIONS[k]
			var after := row == 1
			_job_add(func() -> void: _show(after, 0.2, -1.0, e, true), "faces", row * EXPRESSIONS.size() + k,
				"%s: %s" % ["after" if after else "before", e])
	_sheet("match", 2, 4, MATCH / 2)
	_job_add(func() -> void: _match(false), "match", 0, "before: match camera", MATCH)
	_job_add(func() -> void: _match(true), "match", 1, "after: match camera", MATCH)
	_job_add(func() -> void: _match(false, true), "match", 2, "before: 3.5x crop", MATCH)
	_job_add(func() -> void: _match(true, true), "match", 3, "after: 3.5x crop", MATCH)
	var poses := [["idle", Fighter.State.NORMAL, 0.0, 0.0, -1.0], ["charging", Fighter.State.CHARGING, 0.5, 0.9, -1.0],
		["swing", Fighter.State.SWING, 0.12, 0.8, -1.0], ["victory 0.9 s", Fighter.State.NORMAL, 0.0, 0.0, 0.9],
		["victory 2.0 s", Fighter.State.NORMAL, 0.0, 0.0, 2.0], ["victory 3.0 s", Fighter.State.NORMAL, 0.0, 0.0, 3.0]]
	_sheet("poses", poses.size(), poses.size() * 2)
	for row in 2:
		for k in poses.size():
			var p: Array = poses[k]
			var after := row == 1
			_job_add(func() -> void: _posed(after, int(p[1]), float(p[2]), float(p[3]), float(p[4])), "poses",
				row * poses.size() + k, "%s: %s" % ["after" if after else "before", p[0]])


func _clear() -> void:
	for n in _world.get_children():
		if n.has_meta("model"):
			n.free()


func _build(animal: String, after: bool) -> Node3D:
	_client.set("opts", {"model-variant": "%s:%s" % [animal, _variant if after else "code"]})
	var v: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	v.set_meta("model", true)
	_world.add_child(v)
	return v


func _pose_still(v: Node3D, animal: String, pos: Vector3, facing: Vector2, state := Fighter.State.NORMAL, st := 0.0,
		charge := 0.0, victory := -1.0) -> void:
	_client.set("_anim_still", true)
	_client.set("_anim_dt", 1.0 / 60.0)
	_client.call("_pose", v, pos, facing, state, st, charge, 0.2, animal, 0.0, false, Vector3.ZERO, victory)


## One fighter turned by turn (0: facing the camera), framed whole or on the head.
func _show(after: bool, turn: float, victory: float, expr: String, close: bool) -> void:
	_clear()
	_floor.visible = true
	var v := _build(_animal, after)
	_pose_still(v, _animal, Vector3.ZERO, Vector2(sin(turn), cos(turn)), Fighter.State.NORMAL, 0.0, 0.0, victory)
	if expr != "" and v.has_meta("face"):
		(v.get_meta("face") as Object).call("preview", v, expr)
	var top := float(v.get_meta("head_top", 2.0))
	var h := float(v.get_meta("h", 2.0))
	_cam.fov = 30
	if close:
		var head := _eye_point(v, top)
		var d := top * 0.55 + 0.6
		_cam.look_at_from_position(head + Vector3(0, top * 0.05, d), head)
	else:
		var mid := Vector3(0, top * 0.5, 0)
		_cam.look_at_from_position(mid + Vector3(0, top * 0.25, top * 3.2 + h), mid)


## Where to aim a face close-up: between the eyes, wherever the body has gone.
func _eye_point(v: Node3D, top: float) -> Vector3:
	var eyes: Array = (v.get_meta("face_rig", {}) as Dictionary).get("eyes", [])
	if eyes.is_empty():
		return Vector3(0, top * 0.78, 0)
	var body := v.get_node("Body") as Node3D
	var p := Vector3.ZERO
	for e: Dictionary in eyes:
		p += v.transform * body.transform * (e["pivot"] as Node3D).position
	return p / eyes.size() + Vector3(0, -0.05, 0)


## The after model seen from yaw (0: in front) and pitch (degrees above the horizon).
func _turn(yaw: float, pitch: float) -> void:
	_clear()
	_floor.visible = pitch < 60.0
	var v := _build(_animal, true)
	_pose_still(v, _animal, Vector3.ZERO, Vector2(0, 1))
	var top := float(v.get_meta("head_top", 2.0))
	var mid := Vector3(0, top * 0.5, 0)
	var d := top * 2.9 + 1.2
	var pr := deg_to_rad(pitch)
	# The model faces +Z after _pose with facing (0, 1); the camera circles it from there.
	var off := Vector3(sin(yaw) * cos(pr), sin(pr), cos(yaw) * cos(pr)) * d
	_cam.fov = 30
	_cam.look_at_from_position(mid + off, mid, Vector3.UP if pitch < 80.0 else Vector3(0, 0, -1))


## Three fighters through the match camera: the others either side.
func _match(after: bool, crop := false) -> void:
	_clear()
	_floor.visible = true
	var line: Array[String] = [_others[0], _animal, _others[1] if _others.size() > 1 else "tiger"]
	for i in 3:
		var a := line[i]
		var v := _build(a, after and a == _animal)
		var face := Vector2(0.35 * (1 - i), 1).normalized()
		_pose_still(v, a, Vector3((i - 1) * 2.4, 0, 0.6), face)
	_cam.fov = 50 if not crop else 14.0
	_cam.look_at_from_position(Vector3(0, 17, 13), Vector3(0, 0, 0.5))


func _posed(after: bool, state: int, st: float, charge: float, victory: float) -> void:
	_clear()
	_floor.visible = true
	var v := _build(_animal, after)
	_pose_still(v, _animal, Vector3.ZERO, Vector2(sin(0.6), cos(0.6)), state, st, charge, victory)
	var top := float(v.get_meta("head_top", 2.0))
	var h := float(v.get_meta("h", 2.0))
	var mid := Vector3(0, top * 0.5, 0)
	_cam.fov = 30
	_cam.look_at_from_position(mid + Vector3(0, top * 0.35, top * 2.2 + h * 0.9), mid)


func _tick() -> void:
	_frame += 1
	if _frame < (6 if _job > 0 else 12):
		return
	if _job >= 0:
		var j: Array = _jobs[_job]
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var s: Array = _sheets[String(j[1])]
		var img := s[0] as Image
		var cols := int(s[1])
		var cell := s[2] as Vector2i
		var n := int(j[2])
		shot.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		img.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i((n % cols) * cell.x, (n / cols) * cell.y))
	_job += 1
	if _job >= _jobs.size():
		_finish()
		return
	var job: Array = _jobs[_job]
	root.size = job[4] as Vector2i
	_label.text = String(job[3])
	(job[0] as Callable).call()
	_frame = 0


func _finish() -> void:
	var order: Array[String] = ["before_after", "turntable", "faces", "match", "poses"]
	var w := 2200
	var parts: Array[Image] = []
	var total := 0
	for k in order:
		var img := _sheets[k][0] as Image
		img.save_png("%s/%s.png" % [_out, k])
		var c := img.duplicate() as Image
		c.resize(w, int(img.get_height() * w / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
		parts.append(c)
		total += c.get_height()
	var index := Image.create(w, total, false, Image.FORMAT_RGB8)
	var y := 0
	for c in parts:
		index.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(0, y))
		y += c.get_height()
	index.save_png(_out + "/index.png")
	print("model_review: sheets saved to ", _out)
	quit()
