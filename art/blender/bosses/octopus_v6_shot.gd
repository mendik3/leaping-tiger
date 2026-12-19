extends SceneTree
## Round 6 review shots in Godot (needs a window, not --headless): an octopus .glb loaded at run time
## (so the old and new files are shot the same way, with octopus_import.gd's fixes redone here) on
## the junk deck at the boss camera, with three Fighters for scale, plus zooms on the suckers and
## clubs and on the Stunned face with the tongue out (when the file has one):
##     godot --path . --script res://art/blender/bosses/octopus_v6_shot.gd -- <glb> <out_dir> <prefix>
## The light is a plain stand-in sun and sky, not the arena's own; the game's own Stunned flop
## (OctopusBossView) adds more head roll than the clip alone shows here.

const DECK := "res://assets/arenas/junk_deck/"
const FIGHTERS := [["tiger", Vector3(-3.2, 0, 3.0), 160.0], ["panda", Vector3(2.6, 0, 1.2), 200.0],
	["rabbit", Vector3(6.5, 0, -6.5), 230.0]]
## [name, clip, seconds, tongue clip ("" none), its seconds, camera from, camera at, fov]
const SHOTS := [
	["boss_camera", "Idle", 0.5, "", 0.0, Vector3(0, 25.5, 16.5), Vector3(0, 0, -3), 50.0],
	["zoom_octopus", "Idle", 0.5, "", 0.0, Vector3(0, 25.5, 16.5), Vector3(0, 3.0, -14.0), 13.0],
	["zoom_club", "Idle", 0.5, "", 0.0, Vector3(0, 25.5, 16.5), Vector3(6.5, 2.0, -12.0), 7.0],
	["stunned_camera", "Stunned", 0.4, "TongueLoll", 0.0, Vector3(0, 25.5, 16.5), Vector3(0, 0, -3), 50.0],
	["stunned_face", "Stunned", 0.4, "TongueLoll", 0.0, Vector3(0, 25.5, 16.5), Vector3(0, 1.5, -12.5), 9.0],
	["stunned_face_b", "Stunned", 0.9, "TongueLoll", 1.1, Vector3(0, 25.5, 16.5), Vector3(0, 1.5, -12.5), 9.0],
	["tongue_half", "Stunned", 0.4, "TongueOut", 0.25, Vector3(0, 25.5, 16.5), Vector3(0, 1.5, -12.5), 9.0],
	["tongue_side", "Stunned", 0.4, "TongueLoll", 0.0, Vector3(-15, 5, -6), Vector3(0, 1.0, -12.0), 24.0],
]

var _out := ""
var _prefix := ""
var _cam: Camera3D
var _boss: Node3D
var _anim: AnimationPlayer
var _tongue_anim: AnimationPlayer
var _tongue: Node3D
var _frame := 0
var _shot := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var glb: String = args[0]
	_out = args[1]
	_prefix = args[2]
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().size = Vector2i(1280, 720)
	var world := Node3D.new()
	get_root().add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("86bfc6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff4e0")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	for piece: String in ["deck", "mast"]:
		world.add_child((load(DECK + piece + ".glb") as PackedScene).instantiate())
	for f: Array in FIGHTERS:
		var ps := load("res://assets/fighters/%s.glb" % f[0]) as PackedScene
		if ps != null:
			var n := ps.instantiate() as Node3D
			world.add_child(n)
			n.position = f[1]
			n.rotation_degrees.y = f[2]
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(glb, state) != OK:
		print("cannot load ", glb)
		quit(1)
		return
	_boss = doc.generate_scene(state) as Node3D
	world.add_child(_boss)
	_boss.position = Vector3(0, 0, -15)
	_boss.rotation_degrees.y = 180.0
	_fix(_boss)
	_anim = _boss.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_tongue = _boss.find_child("tongue", true, false) as Node3D
	if _tongue != null:
		# As octopus_import.gd: the tongue's tracks only in its clips, which play on a second player.
		var lib := AnimationLibrary.new()
		for clip: StringName in _anim.get_animation_list():
			var a := _anim.get_animation(clip)
			var mine := String(clip).begins_with("Tongue")
			for i in range(a.get_track_count() - 1, -1, -1):
				if String(a.track_get_path(i)).contains(":tongue_") != mine:
					a.remove_track(i)
			if mine:
				lib.add_animation(clip, a)
		_tongue_anim = AnimationPlayer.new()
		_anim.get_parent().add_child(_tongue_anim)
		_tongue_anim.root_node = _tongue_anim.get_path_to(_anim.get_node(_anim.root_node))
		_tongue_anim.add_animation_library("", lib)
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true
	_setup()
	process_frame.connect(_tick)


func _fix(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null:
				mat.vertex_color_use_as_albedo = true
	for c in node.get_children():
		_fix(c)


func _setup() -> void:
	var s: Array = SHOTS[_shot]
	_anim.play(s[1])
	_anim.seek(s[2], true)
	_anim.pause()
	if _tongue != null:
		_tongue.visible = s[3] != ""
		if s[3] != "":
			_tongue_anim.play(s[3])
			_tongue_anim.seek(s[4], true)
			_tongue_anim.pause()
	_cam.fov = s[7]
	_cam.look_at_from_position(s[5], s[6], Vector3.UP)


func _tick() -> void:
	_frame += 1
	if _frame < 6:
		return
	_frame = 0
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [_out, _prefix, SHOTS[_shot][0]])
	print("shot ", SHOTS[_shot][0])
	_shot += 1
	if _shot >= SHOTS.size():
		quit()
		return
	_setup()
