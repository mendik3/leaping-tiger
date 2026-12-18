extends SceneTree
## A sheet of the Marionette Nian's shadow on the paper screen for the animator:
## its real view (NianBossView) on the Shadow Puppet Stage's own paper screen,
## fed snapshots with each told pose in turn (swipe left and right, stomp left
## and right, horn, dance), then its flinch and Rage poses, a cut string with
## the limb hanging limp, and its collapse. Each row: the pose 2 frames into
## its jerk, 6 frames in, a beat later, and in its last beat (flushing hot).
## Needs a window (not --headless):
##     godot --path . --script res://tools/nian_shadow_poses.gd -- <out_png> [facing_x]

const FPS := 60.0
const SIZE := Vector2i(1600, 900)
const CELL := Vector2i(480, 220)
## [label, shadow_pose, act, move, limb, ticks at the start, strings cut (by index)]
const ROWS := [
	["swipe_fl", "swipe_fl", NianBoss.Act.TELL, NianBoss.Move.SWIPE, NianBoss.FL, 40, []],
	["swipe_fr", "swipe_fr", NianBoss.Act.TELL, NianBoss.Move.SWIPE, NianBoss.FR, 40, []],
	["stomp_hl", "stomp_hl", NianBoss.Act.TELL, NianBoss.Move.STOMP, NianBoss.HL, 40, []],
	["stomp_hr", "stomp_hr", NianBoss.Act.TELL, NianBoss.Move.STOMP, NianBoss.HR, 40, []],
	["horn", "horn", NianBoss.Act.TELL, NianBoss.Move.HORN, NianBoss.HEAD, 40, []],
	["dance", "dance", NianBoss.Act.TELL, NianBoss.Move.DANCE, -1, 40, []],
	["idle, fl cut", "", NianBoss.Act.IDLE, -1, -1, 0, [NianBoss.FL]],
	["stomp_hr, fl+head cut", "stomp_hr", NianBoss.Act.TELL, NianBoss.Move.STOMP, NianBoss.HR, 40, [NianBoss.FL, NianBoss.HEAD]],
	["flinch", "", NianBoss.Act.FLINCH, -1, -1, 0, []],
	["rage", "", NianBoss.Act.RAGE, -1, -1, 0, []],
	["collapse", "", NianBoss.Act.DEFEATED, -1, -1, 0, []],
	["routine: 3 poses", "stomp_hl", NianBoss.Act.TELL, NianBoss.Move.STOMP, NianBoss.HL, 40, [], "routine"],
	["lie found out", "swipe_fr", NianBoss.Act.TELL, NianBoss.Move.SWIPE, NianBoss.FR, 40, [], "lie"],
]
const GRABS := [2, 6, 20, 36]

var _out := "build/nian_shadow_poses.png"
var _facing_x := 1.0
var _vp: SubViewport
var _cam: Camera3D
var _arena: ArenaView
var _view: NianBossView
var _base: Array
var _sim: RoundSim
var _row := 0
var _frame := 0
var _sheet: Image
var _pending := -1
var _label: Label


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_facing_x = float(args[1])
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_vp)
	var world := Node3D.new()
	_vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b2233")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff0d8")
	env.ambient_light_energy = 0.55
	env.glow_enabled = true  # as the game's backdrop has it (Backdrop): the paper blooms
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	_arena = ArenaView.make("puppet_stage")
	_arena.name = "ArenaView"
	world.add_child(_arena)
	_arena.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.fov = 50.0
	_cam.look_at_from_position(Vector3(0, 17, 13) * 1.75 + Vector3(0, 0, -6.5), Vector3(0, 0, -6.5))
	_cam.current = true
	_sim = RoundSim.new()
	var sim := _sim
	sim.setup([{"id": 1, "animal": "panda"}], "", Rules.BOSS_TEAM_STOCKS, "nian")
	_base = (sim.boss as NianBoss).to_snapshot()
	_base[1] = 3.0
	_base[2] = -2.0
	_base[3] = _facing_x
	_base[4] = 0.0
	_view = BossView.make("nian") as NianBossView
	world.add_child(_view)
	_sheet = Image.create(CELL.x * GRABS.size(), CELL.y * ROWS.size(), false, Image.FORMAT_RGBA8)
	var layer := CanvasLayer.new()
	_vp.add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", Color(0.1, 0.3, 0.9))
	layer.add_child(_label)
	process_frame.connect(_tick)


func _snap(row: Array, f: int) -> Array:
	var s := _base.duplicate(true)
	var ticks := maxi(0, int(row[5]) - f)
	s[5] = int(row[2])
	s[6] = float(f) / FPS
	s[9] = 2.0
	s[10] = int(row[3])
	s[11] = int(row[4])
	s[14] = String(row[1]) if ticks > 0 or String(row[1]) == "" else ""
	s[15] = ticks
	var hp := PackedFloat32Array([1, 1, 1, 1, 1])
	for k: int in row[6]:
		hp[k] = 0.0
	s[13] = hp
	var extra := String(row[7]) if row.size() > 7 else ""
	if s.size() > 29:
		if extra == "routine":
			s[27] = PackedStringArray(["stomp_hl", "swipe_fr", "horn"])
			s[28] = PackedInt32Array([ticks, ticks + 30, ticks + 60])
		if extra == "lie":
			s[29] = Rules.NIAN_LIE_FLICKER * clampf(1.0 - float(f) / 30.0, 0.0, 1.0)
	return s


func _tick() -> void:
	if _pending >= 0:
		_grab(_pending)
		_pending = -1
	if _row >= ROWS.size():
		_sheet.save_png(_out)
		# Also in two halves (told poses; the rest), easier to look at.
		var half := 6 * CELL.y  # told poses; then the rest (cuts, flinch, Rage, collapse, routine, lie)
		_sheet.get_region(Rect2i(0, 0, _sheet.get_width(), half)).save_png(_out.get_basename() + "_told.png")
		_sheet.get_region(Rect2i(0, half, _sheet.get_width(), _sheet.get_height() - half)).save_png(
			_out.get_basename() + "_rest.png")
		print("[nian_shadow_poses] %s" % _out)
		quit(0)
		return
	var row: Array = ROWS[_row]
	var s := _snap(row, _frame)
	_view.floor_radius = Rules.PUPPET_FLOOR[0]
	_view.update_view(s, s, 1.0, 1.0 / FPS)
	_arena.update_view(_sim.hazard, 0.0, Rules.PUPPET_FLOOR[0], 1.0 / FPS)
	_label.text = "%s  f%d  ticks %d" % [row[0], _frame, int(s[15])]
	var screen := _arena.get_node("PaperScreen") as Node3D
	_label.position = _cam.unproject_position(screen.to_global(Vector3(-Rules.PUPPET_SCREEN_WIDTH * 0.5 + 0.3,
		Rules.PUPPET_SCREEN_HEIGHT * 0.72, 0.1)))
	var g := GRABS.find(_frame)
	if g >= 0:
		_pending = g
	_frame += 1
	if _frame > int(GRABS[-1]) + 1:
		_frame = 0
		_row += 1


func _grab(col: int) -> void:
	var img := _vp.get_texture().get_image()
	var screen := _arena.get_node("PaperScreen") as Node3D
	var a := _cam.unproject_position(screen.to_global(Vector3(-Rules.PUPPET_SCREEN_WIDTH * 0.5, Rules.PUPPET_SCREEN_HEIGHT * 0.75, 0)))
	var b := _cam.unproject_position(screen.to_global(Vector3(Rules.PUPPET_SCREEN_WIDTH * 0.5, -0.8, 0)))
	var k := float(img.get_width()) / float(SIZE.x)
	var r := Rect2i(Vector2i(a * k), Vector2i((b - a) * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var cell := img.get_region(r)
	cell.convert(Image.FORMAT_RGBA8)
	cell.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	_sheet.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, (_row if _frame > 0 else _row - 1) * CELL.y))
