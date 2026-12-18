extends SceneTree
## Screenshots of Lady Lung's three small props (the Pearl, a Pearl bolt, a Thunder imp's orb) as
## GODOT draws them, posed the way dragon_boss_view.gd poses them (the Pearl's flames squashed to
## PEARL_FLAME_H, the bolt's flame_0 shortened to BOLT_FLAME_LEN, flicker frames hidden), on the
## Sea of Clouds floor beside two Fighters for scale. Needs a window:
##   godot --path . --script res://art/blender/bosses/dragon_props_shot.gd -- <out_dir>
## Writes match.png (the boss camera at its usual zoom), size.png (the same camera, zoomed in on
## the props), and close_pearl / close_bolt / close_orb / close_glitch.png (gameplay angle, tight),
## plus side_*.png (a low side view of each).

const PEARL_FLAME_H := 0.5
const BOLT_FLAME_LEN := 0.7
const CAMERA_POS := Vector3(0, 17, 13)
const ZOOM := 1.4

var _out := "user://"
var _cam: Camera3D
var _frame := 0
var _shot := 0
var _pearl: Node3D
var _bolt: Node3D
var _orb: Node3D
var _shots: Array = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("c9d3de")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = false
	get_root().add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	get_root().add_child(sun)
	_add("res://assets/arenas/cloud_sea/floor.glb", Vector3.ZERO)
	var tiger := _add("res://assets/fighters/tiger.glb", Vector3(-2.6, 0, 0.6))
	tiger.rotation.y = 0.5
	var rabbit := _add("res://assets/fighters/rabbit.glb", Vector3(2.8, 0, 0.4))
	rabbit.rotation.y = -0.4
	# The Pearl on the floor, as the view places it (centre GONG_BALL_RADIUS up).
	_pearl = _add("res://assets/bosses/dragon_pearl.glb", Vector3(0, 0.65, 0))
	var fl := _pearl.find_child("flames", true, false) as Node3D
	if fl != null:
		fl.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1, PEARL_FLAME_H, 1)), Vector3.ZERO) * fl.transform
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.9, 0.95)
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	_pearl.add_child(glow)
	# A bolt flying toward the camera's left (-X), centre 0.7 up.
	_bolt = _add("res://assets/bosses/dragon_bolt.glb", Vector3(1.2, 0.7, 2.4))
	_bolt.basis = Basis.looking_at(Vector3(-1, 0, 0.35).normalized(), Vector3.UP)
	var f0 := _bolt.find_child("flame_0", true, false) as Node3D
	if f0 != null:
		f0.scale = Vector3(1, 1, BOLT_FLAME_LEN)
	# An imp orb flying toward the camera's right (+X), centre 0.65 up, rolled a little.
	_orb = _add("res://assets/bosses/dragon_imp_orb.glb", Vector3(-1.3, 0.65, 2.5))
	_orb.basis = Basis.looking_at(Vector3(1, 0, 0.3).normalized(), Vector3.UP) * Basis(Vector3.BACK, 0.7)
	_cam = Camera3D.new()
	get_root().add_child(_cam)
	_cam.make_current()
	var eye := CAMERA_POS * ZOOM
	var dir := (Vector3(0, 0, 0.5) - eye).normalized()
	_shots = [
		["match", eye, Vector3(0, 0, 0.5), 50.0],
		["size", eye, Vector3(0, 0.4, 1.3), 16.0],
		["close_pearl", Vector3(0, 0.65, 0) - dir * 30.0, Vector3(0, 0.65, 0), 5.0],
		["close_bolt", Vector3(1.2, 0.7, 2.4) - dir * 30.0, Vector3(1.2, 0.7, 2.4), 3.6],
		["close_orb", Vector3(-1.3, 0.65, 2.5) - dir * 30.0, Vector3(-1.3, 0.65, 2.5), 3.6],
		["side_pearl", Vector3(0, 1.4, 6.0), Vector3(0, 0.65, 0), 20.0],
		["side_bolt", Vector3(1.2, 1.2, 7.4), Vector3(1.2, 0.7, 2.4), 13.0],
		["side_orb", Vector3(-1.3, 1.2, 7.5), Vector3(-1.3, 0.65, 2.5), 13.0],
		["close_glitch", Vector3(0, 0.65, 0) - dir * 30.0, Vector3(0, 0.65, 0), 5.0],
	]
	_aim()
	process_frame.connect(_tick)


func _add(path: String, pos: Vector3) -> Node3D:
	var ps := load(path) as PackedScene
	var n := ps.instantiate() as Node3D
	get_root().add_child(n)
	n.position = pos
	return n


func _aim() -> void:
	var s: Array = _shots[_shot]
	_cam.fov = float(s[3])
	_cam.look_at_from_position(s[1], s[2])
	if String(s[0]) == "close_glitch":
		var g := _pearl.find_child("glitch", true, false) as Node3D
		var b := _pearl.find_child("pearl_body", true, false) as Node3D
		if g != null and b != null:
			g.visible = true
			b.visible = false


func _tick() -> void:
	_frame += 1
	if _frame % 10 != 0:
		return
	var path := _out.path_join(String(_shots[_shot][0]) + ".png")
	get_root().get_texture().get_image().save_png(path)
	print("saved ", path)
	_shot += 1
	if _shot >= _shots.size():
		quit()
		return
	_aim()
