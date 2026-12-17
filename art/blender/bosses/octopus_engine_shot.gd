extends SceneTree
## In-engine look at the Giant Octopus fight's models, as Godot imports and shades them
## (the Blender review renders can't show a wrong import flag): the octopus, the deck and
## the props at the boss camera, and zooms. Needs a window (not --headless):
##     godot --path . --script res://art/blender/bosses/octopus_engine_shot.gd -- <out_dir>
## The light is a plain stand-in sun and sky, not the arena's own.

const BOSS := "res://assets/bosses/"
const DECK := "res://assets/arenas/junk_deck/"
## [file, position, yaw (degrees), clip, seconds into it, node to hide]
const LAYOUT := [
	[BOSS + "octopus_props/crab.glb", Vector3(-8.6, 0, -9.6), 120.0, "Carry", 0.1, ""],
	[BOSS + "octopus_props/crab.glb", Vector3(9.4, 0, -8.2), 230.0, "Carry", 0.4, ""],
	[BOSS + "octopus_props/crab.glb", Vector3(2.0, 0, -6.5), 20.0, "Scuttle", 0.1, "club"],
	[BOSS + "octopus_props/crab.glb", Vector3(3.2, 2.6, 0.5), 40.0, "Launched", 0.15, ""],
	[BOSS + "octopus_props/tee.glb", Vector3(0, 0, -10.8), 0.0, "", 0.0, ""],
	[BOSS + "octopus_props/barrel.glb", Vector3(0, 0.93, -10.8), 0.0, "", 0.0, ""],
	[BOSS + "octopus_props/barrel.glb", Vector3(-2.6, 0.49, -4.5), 15.0, "", 0.0, ""],
	[DECK + "crate.glb", Vector3(4.2, 0, 1.8), 8.0, "", 0.0, ""],
	[DECK + "crate.glb", Vector3(-4.6, 0, -0.8), 28.0, "", 0.0, "lashing"],
	[DECK + "crate.glb", Vector3(6.8, 0, 7.4), -12.0, "", 0.0, ""],
	[DECK + "sailor.glb", Vector3(-1.25, 0, 1.0), 200.0, "Cower", 0.3, ""],
	[DECK + "sailor.glb", Vector3(5.1, 0, 3.6), 170.0, "Cower", 0.6, ""],
	[DECK + "sailor.glb", Vector3(-7.5, 0, 8.6), 160.0, "Cheer", 0.33, ""],
	[DECK + "sailor.glb", Vector3(-3.6, 0, 5.2), 210.0, "Flee", 0.12, ""],
	[DECK + "gull.glb", Vector3(-6.0, 7.5, -3.0), 120.0, "Fly", 0.1, ""],
	[DECK + "gull.glb", Vector3(7.0, 8.0, -5.0), 230.0, "Scatter", 0.1, ""],
	[DECK + "lantern.glb", Vector3(0.75, 4.2, 0.0), 0.0, "", 0.0, ""],
	[DECK + "lantern.glb", Vector3(-0.75, 4.2, 0.0), 0.0, "", 0.0, ""],
]
const SHOTS := [
	["engine_boss_camera", Vector3(0, 25.5, 16.5), Vector3(0, 0, -3), 50.0],
	["engine_zoom_stern", Vector3(0, 25.5, 16.5), Vector3(0, 0.5, -9.5), 20.0],
	["engine_zoom_mast", Vector3(0, 25.5, 16.5), Vector3(1.5, 0.5, 2.0), 20.0],
	["engine_zoom_octopus", Vector3(0, 25.5, 16.5), Vector3(0, 3.0, -14.0), 13.0],
]

var _out := "build/octopus_engine"
var _cam: Camera3D
var _frame := 0
var _shot := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out) if _out.begins_with("res://") else _out)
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
		_place(world, DECK + piece + ".glb", Vector3.ZERO, 0.0, "", 0.0, "")
	_place(world, BOSS + "octopus.glb", Vector3(0, 0, -15), 180.0, "Idle", 0.5, "")
	for row: Array in LAYOUT:
		_place(world, row[0], row[1], row[2], row[3], row[4], row[5])
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.current = true
	_aim()
	process_frame.connect(_tick)


func _place(world: Node3D, path: String, at: Vector3, yaw: float, clip: String, t: float, hide: String) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		print("MISSING ", path)
		return
	var inst := ps.instantiate() as Node3D
	world.add_child(inst)
	inst.position = at
	inst.rotation_degrees.y = yaw
	if hide != "":
		var h := inst.find_child(hide, true, false) as Node3D
		if h != null:
			h.visible = false
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and clip != "" and ap.has_animation(clip):
		ap.play(clip)
		ap.seek(t, true)
		ap.pause()


func _aim() -> void:
	var s: Array = SHOTS[_shot]
	_cam.fov = s[3]
	_cam.look_at_from_position(s[1], s[2], Vector3.UP)


func _tick() -> void:
	_frame += 1
	if _frame < 6:
		return
	_frame = 0
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, SHOTS[_shot][0]])
	print("shot ", SHOTS[_shot][0])
	_shot += 1
	if _shot >= SHOTS.size():
		quit()
		return
	_aim()
