extends SceneTree
## Screenshots of the dragon, the Pearl and the Sea of Clouds as GODOT draws them (the review
## sheets are Blender renders of the same files): a check that the colours baked into the vertex
## colour, the Pearl's glow and the cloud's edge arrive in the engine. Needs a window:
##   godot --path . --script res://art/blender/bosses/dragon_godot_shot.gd -- <out_dir> [dragon.glb path]
## Writes godot_match.png (the boss camera), godot_pearl.png and godot_bridge.png.

const SEG_LEN := 1.0
const SEGMENTS := 16
var _out := "user://"
var _dragon_path := "res://assets/bosses/dragon.glb"
var _dragon: Node3D
var _pearl: Node3D
var _cam: Camera3D
var _frame := 0
var _shot := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_dragon_path = args[1]
	get_root().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9bfd6")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.55
	get_root().add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.0
	get_root().add_child(sun)
	_add("res://assets/arenas/cloud_sea/floor.glb", Vector3.ZERO)
	_add("res://assets/arenas/cloud_sea/drift_0.glb", Vector3(0, 0, -27))
	_add("res://assets/arenas/cloud_sea/drift_1.glb", Vector3(24, 0, -6))
	_add("res://assets/arenas/cloud_sea/drift_2.glb", Vector3(-21, 0, 11))
	_pearl = _add("res://assets/bosses/dragon_pearl.glb", Vector3(0, 0.65, 3))
	_dragon = _add(_dragon_path, Vector3.ZERO)
	var anim := _dragon.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		anim.play("Idle")
	_cam = Camera3D.new()
	_cam.fov = 50
	get_root().add_child(_cam)
	_cam.make_current()
	_fly()
	process_frame.connect(_tick)


func _add(path: String, pos: Vector3) -> Node3D:
	var n := (load(path) as PackedScene).instantiate() as Node3D
	get_root().add_child(n)
	n.position = pos
	return n


## The body along a polyline from the head backward: seg_i at arc length (i + 0.5) m, -Z to the head.
func _lay(points: PackedVector3Array) -> void:
	var names: Array[String] = ["head"]
	var at: Array[float] = [0.0]
	for i in SEGMENTS:
		names.append("seg_%02d" % i)
		at.append((i + 0.5) * SEG_LEN)
	for k in names.size():
		var node := _dragon.find_child(names[k], true, false) as Node3D
		var p := _sample(points, at[k])
		var back := (_sample(points, at[k] + 0.25) - _sample(points, maxf(0.0, at[k] - 0.25))).normalized()
		var x := Vector3.UP.cross(back).normalized()
		node.global_transform = Transform3D(Basis(x, back.cross(x), back), p)


func _sample(points: PackedVector3Array, s: float) -> Vector3:
	var run := 0.0
	for i in points.size() - 1:
		var d := points[i].distance_to(points[i + 1])
		if run + d >= s:
			return points[i].lerp(points[i + 1], (s - run) / d)
		run += d
	return points[points.size() - 1] + (points[points.size() - 1] - points[points.size() - 2]).normalized() * (s - run)


func _fly() -> void:
	var pts := PackedVector3Array()
	for k in 60:
		var z := k * 0.35
		var u := minf(1.0, k / 12.0)
		pts.append(Vector3(9.0 - z * 0.25 + 2.3 * sin(k / 54.0 * TAU) * u, 6.0 + 1.1 * sin(k / 54.0 * PI * 1.5) * u, -6.0 + z * 0.9))
	_lay(pts)
	_cam.look_at_from_position(Vector3(0, 17, 13) * 1.6, Vector3(0, 0, -2))


func _tick() -> void:
	_frame += 1
	if _frame % 12 != 0:
		return
	var names := ["godot_match", "godot_pearl", "godot_bridge"]
	get_root().get_texture().get_image().save_png(_out.path_join(names[_shot] + ".png"))
	print("saved ", _out.path_join(names[_shot] + ".png"))
	_shot += 1
	if _shot == 1:
		_cam.fov = 13
		_cam.look_at_from_position(Vector3(0, 17, 13) * 1.6, Vector3(0, 0.3, 2.6))
	elif _shot == 2:
		var pts := PackedVector3Array([Vector3(0, 0, -24.5), Vector3(0, 0, -6)])
		_lay(pts)
		var anim := _dragon.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim != null:
			anim.play("Stunned")
		_pearl.position = Vector3(-6, 0.65, -13)
		_cam.fov = 50
		_cam.look_at_from_position(Vector3(5, 9, -5), Vector3(0, 0, -16))
	else:
		quit()
