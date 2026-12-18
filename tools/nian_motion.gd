extends SceneTree
## Motion sheets for the animator: the Marionette Nian's real simulation (NianBoss
## in a RoundSim, three still pandas to pick on) drawn by its real view
## (NianBossView) at a fixed 60 fps from the match camera, as the client draws it
## (between the last two snapshots). For each move, from the moment its shadow
## Telegraph starts, a sheet of frames cropped round the Nian; and over the whole
## run a trace of how smoothly its head and facing travel (the largest
## frame-to-frame jolts, i.e. pops). Needs a window (not --headless):
##     godot --path . --script res://tools/nian_motion.gd -- <out_dir> [seconds] [seed] [every] [story]
## every: one cell per this many frames (default 6, 10 cells a second). story
## (any 5th word): it is also hurt on cue, to see the rest of its acts: a string
## cut at 6 s, a firecracker scare at 9 s, its Rage at 14 s, its collapse at 26 s;
## and for the client's juice: its front-right string struck at 2.5, 3.2 and 3.9 s
## (wear), a lit bundle flung past it at 13 s (it cowers), and at 10 s a fighter
## it hit knocked off (the view alone hears it: it bows).
## Add the word "paper" anywhere after out_dir for the shadow on the paper screen
## instead: the camera frames the screen as the boss camera does, and each cell
## is the paper's lower part (its shadow Telegraph) with the puppet below it.

const FPS := 60.0
const SIZE := Vector2i(1280, 720)
const CROP := Vector2i(640, 480)
const CELL := Vector2i(320, 240)
const COLS := 6
const SPOTS: Array[Vector3] = [Vector3(1.5, 0, 3.5), Vector3(-1.0, 0, -12.0), Vector3(9.5, 0, 8.5)]
const ACTS := ["IDLE", "TELL", "POSE", "SWIPE", "STOMP", "CHARGE", "DANCE", "STEP", "FLINCH", "RAGE", "DEFEATED"]

var _out := "build/nian_motion"
var _frames_left := 0
var _every := 6
var _sim: RoundSim
var _view: NianBossView
var _cam: Camera3D
var _vp: SubViewport
var _arena: ArenaView
var _pegs: Array[MeshInstance3D] = []
var _prev: Array = []
var _cur: Array = []
var _acc := 0.0
var _frame := 0
## Capture windows: {"name", "until" (frame), "cells": Array[Image], "labels"}.
var _windows: Array[Dictionary] = []
var _pending: Array = []   ## [window, label] grabbed at the next frame (the drawn one)
var _trace: Array[Dictionary] = []
var _moves := 0
var _story := false
var _ticks := 0
var _label: Label
var _over := -99.0  ## how far its snout reached past the rim at most (before it is reined in)
var _paper := false
const PAPER_CELL := Vector2i(640, 300)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var seconds := float(args[1]) if args.size() > 1 else 30.0
	var seed := int(args[2]) if args.size() > 2 else 2468
	if args.size() > 3:
		_every = maxi(1, int(args[3]))
	_paper = args.has("paper")
	_story = args.size() > 4 and args[4] != "paper"
	_frames_left = int(seconds * FPS)
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Drawn into a SubViewport of a fixed size, whatever the window does.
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
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	# The Shadow Puppet Stage's own view (its boards and paper screen), named as the client names it.
	_arena = ArenaView.make("puppet_stage")
	_arena.name = "ArenaView"
	world.add_child(_arena)
	_arena.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	var floor_m := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = Rules.PUPPET_FLOOR[0]
	disc.bottom_radius = Rules.PUPPET_FLOOR[0]
	disc.height = 0.4
	disc.radial_segments = 64
	floor_m.mesh = disc
	floor_m.material_override = ModelKit.mat(Color("8a5a36"))
	floor_m.position.y = -0.2
	floor_m.visible = false  # the stage's boards stand in
	world.add_child(floor_m)
	var rim := MeshInstance3D.new()
	rim.mesh = ModelKit.torus(Rules.PUPPET_FLOOR[0] - 0.12, Rules.PUPPET_FLOOR[0])
	rim.material_override = ModelKit.mat(Color("d9a441"))
	rim.position.y = 0.02
	rim.visible = false
	world.add_child(rim)
	_cam = Camera3D.new()
	world.add_child(_cam)
	_cam.fov = 50.0
	_cam.look_at_from_position(Vector3(0, 17, 13) * 1.4, Vector3(0, 0, 0.5))  # Client.CAMERA_POS at the Boss camera's usual zoom, CAMERA_LOOK
	if _paper:  # framing the paper screen too, as the boss camera does on this stage
		_cam.look_at_from_position(Vector3(0, 17, 13) * 1.75 + Vector3(0, 0, -6.5), Vector3(0, 0, -6.5))
	_cam.current = true
	var entries: Array = []
	for k in SPOTS.size():
		entries.append({"id": k + 1, "animal": "panda"})
	_sim = RoundSim.new()
	_sim.setup(entries, "", Rules.BOSS_TEAM_STOCKS, "nian")
	_sim.boss.seed_with(seed)
	(_sim.hazard as PuppetStage).seed_with(1357)
	(_sim.hazard as PuppetStage).next_at = 1.0e9
	_sim.phase = RoundSim.Phase.FIGHT
	_place_fighters()
	for k in SPOTS.size():
		var peg := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.5
		cap.height = 1.6
		peg.mesh = cap
		peg.material_override = ModelKit.mat([Color("f2f2f2"), Color("4fa3ff"), Color("ffd84f")][k])
		world.add_child(peg)
		_pegs.append(peg)
	_view = BossView.make("nian") as NianBossView
	world.add_child(_view)
	_cur = (_sim.boss as NianBoss).to_snapshot()
	_prev = _cur
	var layer := CanvasLayer.new()
	_vp.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(8, 4)
	_label.add_theme_font_size_override("font_size", 22)
	layer.add_child(_label)
	process_frame.connect(_tick)


func _place_fighters() -> void:
	for k in SPOTS.size():
		var f := _sim.fighters[k + 1] as Fighter
		f.pos = SPOTS[k]
		f.vel = Vector3.ZERO


## The story's cues (see the header), poked straight into the sim.
func _hurt_on_cue() -> void:
	var n := _sim.boss as NianBoss
	var sec := float(_ticks) * Rules.DT
	if is_equal_approx(sec, 2.5) or is_equal_approx(sec, 3.2) or is_equal_approx(sec, 3.9):
		n.aimed_part = NianBoss.FR
		n.take_damage(_sim, null, n.string_max * 0.27)
		n.aimed_part = -1
	elif is_equal_approx(sec, 13.0):
		# A lit bundle flung past its side (not at it: a near miss).
		var b := Firecracker.new()
		b.id = Rules.PUPPET_FC_ID_BASE
		var side := Vector2(-n.facing.y, n.facing.x)
		var from := n.centre + side * 10.0 - n.facing * 6.0
		b.pos = Vector3(from.x, 1.0, from.y)
		var v := (n.centre + side * 6.0 - from).normalized() * 9.0
		b.vel = Vector3(v.x, 6.0, v.y)
		b.lit = true
		b.fuse = 3.0
		(_sim.hazard as PuppetStage).bundles.append(b)
		_sim.events.append({"t": "firecracker_hit", "by": 1, "x": from.x, "z": from.y})
	elif is_equal_approx(sec, 10.0):
		_sim.events.append({"t": "nian_hit", "id": 2, "what": "swipe", "x": 0.0, "z": 0.0, "dx": 0.0, "dz": 1.0})
		_sim.events.append({"t": "ringout", "id": 2})
	elif is_equal_approx(sec, 6.0):
		n.aimed_part = NianBoss.FL
		n.take_damage(_sim, null, n.string_hp[NianBoss.FL] + 0.1)
		n.aimed_part = -1
	elif is_equal_approx(sec, 9.0):
		n.notice_burst(Vector3(n.centre.x + 1.0, 0.0, n.centre.y + 1.0))
	elif is_equal_approx(sec, 14.0):
		n.health = n.max_health * 0.25
		n.take_damage(_sim, null, 1.0)
	elif is_equal_approx(sec, 26.0):
		n.health = 1.0
		n.take_damage(_sim, null, 999.0)


func _tick() -> void:
	# The frame drawn since the last tick: grab it for the windows that wanted it.
	if not _pending.is_empty():
		var img := _vp.get_texture().get_image()
		for p: Array in _pending:
			_grab(img, p[0] as Dictionary, String(p[1]))
		_pending.clear()
	if _frames_left <= 0:
		_finish()
		return
	_frames_left -= 1
	_frame += 1
	var dt := 1.0 / FPS
	_acc += dt
	while _acc >= Rules.DT - 0.00001:
		_acc -= Rules.DT
		_place_fighters()
		_ticks += 1
		var cued: Array = []
		if _story:
			_sim.events.clear()
			_hurt_on_cue()
			cued = _sim.events.duplicate()
		_sim.step({})
		for ev: Dictionary in cued + _sim.events:
			_view.on_event(ev)
			var ty := String(ev["t"])
			if ty in ["nian_string_cut", "nian_flinch", "nian_rage", "nian_collapse", "ringout", "firecracker_hit"] \
					or (ty == "nian_string_hit" and _story):
				_moves += 1
				_windows.append({"name": "%02d_%s" % [_moves, ty], "until": _frame + int(2.6 * FPS), "cells": [],
					"labels": [], "start": _frame})
			if ty == "nian_shadow":
				_moves += 1
				var span := float(ev.get("w", 1.4)) + 1.0
				_windows.append({"name": "%02d_%s" % [_moves, String(ev.get("pose", "move"))],
					"until": _frame + int(span * FPS), "cells": [], "labels": [], "start": _frame})
		_prev = _cur
		_cur = (_sim.boss as NianBoss).to_snapshot()
	_view.floor_radius = _sim.arena_radius
	_view.hazard = _sim.hazard
	_arena.update_view(_sim.hazard, 0.0, _sim.arena_radius, dt)
	_view.update_view(_prev, _cur, clampf(_acc / Rules.DT, 0.0, 1.0), dt)
	for k in SPOTS.size():
		var f := _sim.fighters[k + 1] as Fighter
		_pegs[k].position = f.pos + Vector3(0, 0.8, 0)
	var head := _view._limbs[NianBoss.HEAD]
	var act := int(_cur[5])
	_trace.append({"f": _frame, "head": head.global_position if head != null else Vector3.ZERO,
		"yaw": _view._body.rotation.y, "act": act, "at": float(_cur[6]), "ticks": int(_cur[15]),
		"body": _view._model.global_position})
	if "snout_over" in _view:
		_over = maxf(_over, float(_view.get("snout_over")))
	_label.text = "%s  %.2fs  strike in %.2fs" % [ACTS[act], float(_cur[6]), float(_cur[15]) * Rules.DT]
	if _paper and _arena.get_node_or_null("PaperScreen") != null:
		_label.text += "  " + String(_cur[14])
		_label.position = _cam.unproject_position((_arena.get_node("PaperScreen") as Node3D).to_global(
			Vector3(-Rules.PUPPET_SCREEN_WIDTH * 0.5 + 0.3, Rules.PUPPET_SCREEN_HEIGHT * 0.72, 0.1)))
	for w: Dictionary in _windows:
		if _frame <= int(w["until"]) and (_frame - int(w["start"])) % _every == 0:
			_pending.append([w, "%s %.2f" % [ACTS[act], float(_cur[6])]])


func _grab(img: Image, w: Dictionary, label: String) -> void:
	if _paper:
		_grab_paper(img, w, label)
		return
	var at := _cam.unproject_position(_view.global_position + Vector3(0, 2.5, 0))
	var k := float(img.get_width()) / float(SIZE.x)
	var crop := Vector2i(Vector2(CROP) * k)
	var x := clampi(int(at.x * k) - crop.x / 2, 0, img.get_width() - crop.x)
	var y := clampi(int(at.y * k) - crop.y / 2, 0, img.get_height() - crop.y)
	var cell := img.get_region(Rect2i(x, y, crop.x, crop.y))
	cell.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	(w["cells"] as Array).append(cell)
	(w["labels"] as Array).append(label)


## The paper's lower part and the stage's back below it, the cell's label drawn in by the caller's Label.
func _grab_paper(img: Image, w: Dictionary, label: String) -> void:
	var screen := _arena.get_node_or_null("PaperScreen") as Node3D
	if screen == null:
		return
	var k := float(img.get_width()) / float(SIZE.x)
	var a := _cam.unproject_position(screen.to_global(Vector3(-Rules.PUPPET_SCREEN_WIDTH * 0.5, Rules.PUPPET_SCREEN_HEIGHT * 0.75, 0)))
	var b := _cam.unproject_position(screen.to_global(Vector3(Rules.PUPPET_SCREEN_WIDTH * 0.5, -1.5, 0)))
	var r := Rect2i(Vector2i(a * k), Vector2i((b - a) * k))
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var cell := img.get_region(r)
	cell.resize(PAPER_CELL.x, PAPER_CELL.y, Image.INTERPOLATE_BILINEAR)
	(w["cells"] as Array).append(cell)
	(w["labels"] as Array).append(label)


func _finish() -> void:
	if _paper and _view._sh_vp != null:  # the silhouette texture as it stands at the end
		_view._sh_vp.get_texture().get_image().save_png("%s/silhouette_texture.png" % _out)
	var cell_size := PAPER_CELL if _paper else CELL
	var cols := 3 if _paper else COLS
	for w: Dictionary in _windows:
		var cells: Array = w["cells"]
		if cells.is_empty():
			continue
		var rows := ceili(float(cells.size()) / cols)
		var sheet := Image.create(cell_size.x * cols, cell_size.y * rows, false, Image.FORMAT_RGBA8)
		sheet.fill(Color.BLACK)
		for i in cells.size():
			var c: Image = cells[i]
			c.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(c, Rect2i(Vector2i.ZERO, cell_size), Vector2i((i % cols) * cell_size.x, (i / cols) * cell_size.y))
		var path := "%s/%s.png" % [_out, String(w["name"])]
		sheet.save_png(path)
		print("[nian_motion] %s (%d cells: %s .. %s)" % [path, cells.size(), w["labels"][0], w["labels"][-1]])
	_report()
	quit(0)


## The jolts: the head's acceleration frame to frame (m/frame^2) and the facing's
## turn per frame, worst first.
func _report() -> void:
	var jolts: Array = []
	var turns: Array = []
	var sum := 0.0
	for i in range(2, _trace.size()):
		var p0: Vector3 = _trace[i - 2]["head"]
		var p1: Vector3 = _trace[i - 1]["head"]
		var p2: Vector3 = _trace[i]["head"]
		var acc := (p2 - 2.0 * p1 + p0).length()
		sum += acc
		jolts.append([acc, i])
		turns.append([absf(angle_difference(float(_trace[i - 1]["yaw"]), float(_trace[i]["yaw"]))), i])
	jolts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	turns.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[nian_motion] head jolt mean %.4f m/frame^2 over %d frames" % [sum / maxf(1.0, jolts.size()), jolts.size()])
	var over := 0
	for j: Array in jolts:
		if float(j[0]) > 0.08:
			over += 1
	print("[nian_motion] frames with a head jolt over 0.08: %d" % over)
	print("[nian_motion] snout past the rim at most (before reining in): %.2f m" % _over)
	for j: Array in jolts.slice(0, 8):
		var tr: Dictionary = _trace[int(j[1])]
		print("  jolt %.3f at frame %d  %s %.2fs" % [j[0], tr["f"], ACTS[int(tr["act"])], tr["at"]])
	for j: Array in turns.slice(0, 5):
		var tr: Dictionary = _trace[int(j[1])]
		print("  turn %.1f deg/frame at frame %d  %s %.2fs" % [rad_to_deg(float(j[0])), tr["f"], ACTS[int(tr["act"])], tr["at"]])
