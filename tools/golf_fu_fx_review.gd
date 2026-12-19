extends SceneTree
## Review sheets and live previews for the Golf-Fu piece effects
## (scripts/client/golf_fu_fx/), on a real Golf-Fu fairway with plain stand-in
## the real props (GolfFuProps), at the course spec's sizes and speeds. Needs a window:
##
##   godot --path . --fixed-fps 60 --script res://tools/golf_fu_fx_review.gd -- <out dir> [name,name]
##       writes close.png (each effect's moments at their peak, close up),
##       match.png (the same moments through the Golf-Fu camera, cropped round
##       them at 1:1) and strip_<name>.png (frames across a moment, for the
##       cases that have one)
##   godot --path . --script res://tools/golf_fu_fx_review.gd -- --play <name>
##       loops one effect in a window, close up: the per-effect preview
##
## Names: see ORDER (batch 1 from mook_jong to dunk; batch 2 from rocket_strip
## on). dragon_mouth faces the camera, dragon_mouth_away away from it.

const COURSE := "bamboo_bend"
const SPOT := Vector2(-16.5, 3.0)  ## where on the fairway each effect stands
const CLOSE := Vector2i(480, 360)
const MATCH := Vector2i(1280, 720)
const CROP := Vector2i(400, 250)
const STRIP := Vector2i(300, 225)
const DT := 1.0 / 60.0
const GOLF_CAM := Vector3(0, 27, 21)  ## client.gd GONG_CAMERA_POS
const GOLF_FOV := 32.5
const ORDER: Array[String] = ["mook_jong", "water_wheel", "stream_channel", "koi_pond", "taiko_drum",
	"dragon_mouth", "dragon_mouth_away", "plank", "dunk", "rocket_strip", "kicker", "gong_wall", "gong_gate",
	"teleport_lantern", "lacquer", "sticky_rice", "magnet_jade", "moving_cup", "abacus", "temple_bell", "carry_zone",
	"turning_courtyard", "tide", "dragon_boat", "pachinko", "crumbling_tiles", "see_saw", "wind_dragon", "front_runner"]
const BALL := Color("f4efe2")

var _out := "build/golf_fu_fx"
var _names: Array[String] = []
var _play := ""
var _world: Node3D
var _hazard: Hazard
var _view: ArenaView
var _stage: Node3D
var _close_vp: SubViewport
var _close_cam: Camera3D
var _close_label: Label
var _match_vp: SubViewport
var _match_cam: Camera3D
var _cases: Dictionary = {}
var _case: Dictionary = {}
var _case_name := ""
var _case_i := -1
var _t := 0.0
var _at := Vector3.ZERO
var _fx: Node = null  ## the effect under review
var _props: Dictionary = {}  ## stand-in parts and state the scripts move
var _close_shots: Array[Image] = []
var _match_shots: Array[Image] = []
var _strip: Array[Image] = []
var _strip_i := 0
var _peak_i := 0
var _wait := 0
var _sheets: Array[String] = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	var out_set := false
	while i < args.size():
		if args[i] == "--play" and i + 1 < args.size():
			_play = args[i + 1]
			i += 2
			continue
		if not out_set and not ORDER.has(args[i].split(",")[0]):
			_out = args[i]
			out_set = true
		else:
			_names.assign(args[i].split(","))
		i += 1
	if _names.is_empty():
		_names = ORDER.duplicate()
	if _play != "":
		_names = [_play]
	DirAccess.make_dir_recursive_absolute(_out)
	_define_cases()
	_setup_world()
	_wait = 6


func _setup_world() -> void:
	root.size = CLOSE if _play == "" else Vector2i(960, 720)
	_world = Node3D.new()
	root.add_child(_world)
	var env := Environment.new()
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
	var backdrop := Backdrop.new()
	_world.add_child(backdrop)
	backdrop.setup(env, null)
	var sim := RoundSim.new()
	sim.setup([{"id": 1, "animal": "tiger"}], COURSE)
	_hazard = sim.hazard
	_view = ArenaView.make(COURSE)
	_world.add_child(_view)
	_view.build(StandardMaterial3D.new(), StandardMaterial3D.new())
	backdrop.apply(_view)
	_view.update_view(_hazard, 0.0, 0.0, DT)
	# Hide the balls the course view drew: the cases place their own.
	for b: Node3D in (_view.get("ball_targets") as Dictionary).values():
		b.hide()
	_at = Vector3(SPOT.x, _hazard.ground_height(Vector3(SPOT.x, 0, SPOT.y)), SPOT.y)
	_close_cam = Camera3D.new()
	_close_cam.fov = 45
	if _play != "":
		_world.add_child(_close_cam)
		return
	_close_vp = _subviewport(CLOSE)
	_close_vp.add_child(_close_cam)
	_close_label = Label.new()
	_close_label.position = Vector2(8, 4)
	_close_label.add_theme_color_override("font_color", Color("2a211a"))
	_close_label.add_theme_color_override("font_outline_color", Color("f4eee2"))
	_close_label.add_theme_constant_override("outline_size", 6)
	_close_vp.add_child(_close_label)
	_match_vp = _subviewport(MATCH)
	_match_cam = Camera3D.new()
	_match_cam.fov = GOLF_FOV
	_match_vp.add_child(_match_cam)


func _subviewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	return vp


# --- Running ---------------------------------------------------------------------

func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	if _case.is_empty() or _done_case():
		if not _strip.is_empty():
			_save_strip(_case_name)
		_case_i += 1
		if _case_i >= _names.size():
			if _play == "":
				_save()
				return true
			_case_i = 0
		_start(_names[_case_i])
		return false
	_t += DT
	(_case["run"] as Callable).call(_t)
	var cam: Array = _case["cam"]
	var peaks_now: Array = _case["peaks"]
	if _play == "" and _peak_i < peaks_now.size() and (peaks_now[_peak_i] as Array).size() > 2:
		cam = (peaks_now[_peak_i] as Array)[2]
	_close_cam.look_at_from_position(_at + (cam[0] as Vector3), _at + (cam[1] as Vector3))
	if _play != "":
		return false
	_match_cam.look_at_from_position(_at + GOLF_CAM, _at + Vector3(0, 0, 0.5))
	# The image read now is the frame rendered after the previous step.
	var strip: Array = _case.get("strip", [])
	if _strip_i < strip.size() and _t >= float(strip[_strip_i]) + DT:
		_strip.append(_close_vp.get_texture().get_image())
		_strip_i += 1
	var peaks: Array = _case["peaks"]
	if _peak_i < peaks.size():
		var peak: Array = peaks[_peak_i]
		_close_label.text = "%s: %s" % [_case["title"], peak[1]]
		if _t >= float(peak[0]) + DT:
			_close_shots.append(_close_vp.get_texture().get_image())
			var full := _match_vp.get_texture().get_image()
			var c := _match_cam.unproject_position(_at + (_case.get("aim", Vector3.ZERO) as Vector3))
			var r := Rect2i(Vector2i(c) - CROP / 2, CROP)
			r.position = r.position.clamp(Vector2i.ZERO, MATCH - CROP)
			_match_shots.append(full.get_region(r))
			_peak_i += 1
	return false


func _done_case() -> bool:
	var peaks: Array = _case["peaks"]
	var end := float(_case.get("end", float((peaks[peaks.size() - 1] as Array)[0]) + 0.1))
	if _play != "":
		return _t >= float(_case.get("loop", end + 0.6))
	var strip: Array = _case.get("strip", [])
	return _peak_i >= peaks.size() and _strip_i >= strip.size() and _t >= end


func _start(name: String) -> void:
	if _stage != null:
		_stage.free()
	_stage = Node3D.new()
	_world.add_child(_stage)
	_props.clear()
	_case = _cases[name]
	_case_name = name
	_t = 0.0
	_peak_i = 0
	_strip_i = 0
	(_case["build"] as Callable).call()
	var cam: Array = _case["cam"]
	_close_cam.look_at_from_position(_at + (cam[0] as Vector3), _at + (cam[1] as Vector3))
	_wait = 2


func _save() -> void:
	_grid("close.png", _close_shots, CLOSE, 4)
	_grid("match.png", _match_shots, CROP, 4)
	print("sheets: ", _sheets)


func _grid(file: String, shots: Array[Image], cell: Vector2i, cols: int) -> void:
	if shots.is_empty():
		return
	var rows := ceili(shots.size() / float(cols))
	var img := Image.create(cell.x * mini(cols, shots.size()), cell.y * rows, false, Image.FORMAT_RGBA8)
	img.fill(Color("f4eee2"))
	for i in shots.size():
		var s := shots[i]
		s.convert(Image.FORMAT_RGBA8)
		img.blit_rect(s, Rect2i(Vector2i.ZERO, cell), Vector2i((i % cols) * cell.x, (i / cols) * cell.y))
	img.save_png(_out.path_join(file))
	_sheets.append(file)


func _save_strip(name: String) -> void:
	var shots: Array[Image] = []
	for s in _strip:
		s.convert(Image.FORMAT_RGBA8)
		s.resize(STRIP.x, STRIP.y, Image.INTERPOLATE_LANCZOS)
		shots.append(s)
	_grid("strip_%s.png" % name, shots, STRIP, shots.size())
	_strip.clear()


## True once, on the step where t first passes `when`.
func _hit(t: float, when: float) -> bool:
	return t >= when and t - DT < when


# --- Stand-ins -------------------------------------------------------------------

func _part(mesh: Mesh, color: Color, pos: Vector3, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	return ModelKit.part(parent if parent != null else _stage, mesh, ModelKit.mat(color), pos, rot)


func _ball(pos: Vector3, color := BALL) -> MeshInstance3D:
	return _part(ModelKit.sphere(Rules.GONG_BALL_RADIUS), color, pos)


func _pivot(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	_stage.add_child(n)
	return n


# --- The cases ---------------------------------------------------------------------

func _prop(node: Node3D, at: Vector3, turn := 0.0) -> Node3D:
	node.position = at
	node.rotation.y = turn
	_stage.add_child(node)
	return node


func _fighter(at: Vector3, color: Color) -> Node3D:
	return _part(ModelKit.capsule(0.4, 1.5), color, at + Vector3.UP * 0.75)


func _define_cases() -> void:
	# Wooden dummy: 2.4 m sweep, one turn per 4 s; a ball struck, then arms up,
	# then a Parry reverses it.
	_cases["mook_jong"] = {
		"title": "Wooden dummy", "end": 3.2, "loop": 3.6,
		"peaks": [[0.62, "spinning, arm hits a ball"], [1.6, "arms up"], [2.5, "Parry reversal"]],
		"cam": [Vector3(0, 4.6, 6.0), Vector3(0, 0.6, 0)], "aim": Vector3(0, 0.6, 0),
		"build": func() -> void:
			var prop := _prop(GolfFuProps.mook_jong(2.4), _at)
			_props["prop"] = prop
			_props["angle"] = 0.0
			_props["ball"] = _ball(_at + Vector3(1.6, Rules.GONG_BALL_RADIUS, 1.6))
			_fighter(_at + Vector3(-2.6, 0, -1.2), Color("e08a3a"))
			var fx := MookJongFx.new()
			_stage.add_child(fx)
			fx.setup(prop.get_node("arms"), 2.4)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as MookJongFx
			var prop := _props["prop"] as Node3D
			var speed := TAU / 4.0 * (1.0 if t < 2.4 else -1.0)
			if t > 2.4 and t < 2.55:
				speed *= (t - 2.4) / 0.15
			_props["angle"] = float(_props["angle"]) + speed * DT
			(prop.get_node("arms") as Node3D).rotation.y = float(_props["angle"])
			var up := clampf((t - 1.2) / 0.25, 0.0, 1.0) * clampf((2.2 - t) / 0.25, 0.0, 1.0)
			for k in 3:
				(prop.get_node("arms/arm_%d" % k) as Node3D).rotation.x = up * GolfFuProps.MOOK_ARM_UP
			if _hit(t, 0.55):
				fx.hit(_at + Vector3(1.25, 0.55, 1.25), Vector3(1, 0, 1))
			if t > 0.55:
				(_props["ball"] as Node3D).position += Vector3(1, 0, 1).normalized() * 6.0 * DT
			if _hit(t, 2.4):
				fx.reversal(_at + Vector3.UP * 0.6, -1.0),
	}
	# Water wheel: 3.8 m gate, radius 2.7, a turn per 5.6 s.
	_cases["water_wheel"] = {
		"title": "Water wheel", "end": 3.0, "loop": 5.6,
		"peaks": [[1.5, "paddle sheeting as it comes down"], [2.0, "paddle meets the lane"], [2.62, "slap"]],
		"cam": [Vector3(5.5, 4.5, 5.0), Vector3(0, 1.2, 0)], "aim": Vector3(0, 1.0, 0),
		"build": func() -> void:
			var prop := _prop(GolfFuProps.water_wheel(3.8, 2.7), _at)
			_props["prop"] = prop
			_props["ball"] = _ball(_at + Vector3(0.6, Rules.GONG_BALL_RADIUS, 1.2))
			var fx := WaterWheelFx.new()
			_stage.add_child(fx)
			fx.setup(prop.get_node("wheel"), 3.8, 2.7)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as WaterWheelFx
			# Paddle 1 reaches the bottom at about 2.0 s.
			(_props["prop"] as Node3D).get_node("wheel").rotation.x = (t - 2.0) * TAU / 5.6 - TAU / 4.0
			if _hit(t, 2.55):
				fx.slap(_at + Vector3(0.6, 0.8, -0.3), Vector3(0, 0.2, -1))
			if t > 2.55:
				(_props["ball"] as Node3D).position += Vector3(0, 0, -1) * 7.0 * DT,
	}
	_cases["stream_channel"] = {
		"title": "Stream channel", "end": 2.4, "loop": 3.0,
		"peaks": [[1.2, "flow, foam at the bend and drop"], [2.08, "ball drops in"]],
		"cam": [Vector3(0.5, 6.5, 7.5), Vector3(0.5, 0.0, 0.0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var path: Array[Vector3] = [Vector3(-6, 0, -2), Vector3(-2, 0, -2), Vector3(0.5, 0, -0.5),
				Vector3(1.2, 0, 1.0), Vector3(1.6, -0.5, 2.4), Vector3(6, -0.5, 3.0)]
			var prop := _prop(GolfFuProps.stream_channel(path, 2.2), _at)
			var fx := StreamChannelFx.new()
			_stage.add_child(fx)
			fx.attach(prop, path, 2.2, 4.5)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-3.5, 3.0, -2.0)),
		"run": func(t: float) -> void:
			var fx := _fx as StreamChannelFx
			var ball := _props["ball"] as Node3D
			var u := clampf((t - 1.7) / 0.3, 0.0, 1.0)
			ball.position = _at + Vector3(-3.5 + maxf(0.0, t - 2.0) * 4.5, 0.4 + 3.0 * (1.0 - u * u), -2.0)
			if _hit(t, 2.0):
				fx.splash(_at + Vector3(-3.5, 0.06, -2.0)),
	}
	_cases["koi_pond"] = {
		"title": "Koi pond", "end": 2.6, "loop": 3.6,
		"peaks": [[0.48, "ball falls in"], [2.2, "fighter falls in"]],
		"strip": [0.25, 0.34, 0.42, 0.52, 0.66, 0.85, 1.2, 1.8],
		"cam": [Vector3(0, 5.6, 6.4), Vector3(0, 0, 0.2)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var prop := _prop(GolfFuProps.koi_pond(3.0, 3.0), _at)
			var fx := KoiPondFx.new()
			_stage.add_child(fx)
			fx.attach(prop, 3.0, 3.0)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(0.6, 3.0, 0.4)),
		"run": func(t: float) -> void:
			var fx := _fx as KoiPondFx
			var ball := _props["ball"] as Node3D
			var u := clampf(t / 0.3, 0.0, 1.0)
			ball.position = _at + Vector3(0.6, 0.06 + 3.0 * (1.0 - u * u), 0.4)
			ball.visible = t < 0.3
			if _hit(t, 0.3):
				fx.splash(_at + Vector3(0.6, 0.06, 0.4))
			if _hit(t, 2.0):
				fx.splash(_at + Vector3(-1.0, 0.06, -0.6), true),
	}
	_cases["taiko_drum"] = {
		"title": "Taiko drum", "end": 1.4, "loop": 2.2,
		"peaks": [[0.64, "BOOM"]], "strip": [0.4, 0.58, 0.62, 0.66, 0.72, 0.8, 0.95, 1.2],
		"cam": [Vector3(0, 4.6, 5.2), Vector3(0, 0.3, 0)], "aim": Vector3(0, 0.3, 0),
		"build": func() -> void:
			var prop := _prop(GolfFuProps.taiko_drum(1.2), _at)
			var fx := TaikoDrumFx.new()
			_stage.add_child(fx)
			fx.attach(prop, 1.2)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(0.6, 3.0, 0.2)),
		"run": func(t: float) -> void:
			var fx := _fx as TaikoDrumFx
			var ball := _props["ball"] as Node3D
			var top := _at + Vector3(0.6, GolfFuProps.TAIKO_RAISE + 0.12, 0.2)
			var land := 0.6
			var h := 3.0 * (1.0 - (t / land) * (t / land)) if t < land else maxf(0.0, 7.5 * (t - land) - 7.0 * (t - land) * (t - land))
			ball.position = top + Vector3.UP * (Rules.GONG_BALL_RADIUS + h) + (Vector3(0, 0, -1) * (t - land) * 4.0 if t > land else Vector3.ZERO)
			if _hit(t, land):
				fx.bounce(top, 1.0),
	}
	for away: bool in [false, true]:
		_cases["dragon_mouth_away" if away else "dragon_mouth"] = {
			"title": "Dragon mouth (facing away)" if away else "Dragon mouth (facing the camera)",
			"end": 2.6, "loop": 3.0,
			"peaks": [[0.9, "jaws about to shut"], [1.62, "balls ride, vent smokes"], [2.06, "spit"]],
			"cam": [Vector3(0, 7.0, 9.0), Vector3(0, 0.8, 0)], "aim": Vector3(-1.0, 1.6, -0.6),
			"build": func() -> void:
				# The head on the left, the tail on the right; the mouth faces +Z
				# (towards the camera) or -Z (away).
				var turn := 0.0 if away else PI
				var head := _prop(GolfFuProps.dragon_head(), _at + Vector3(-3.5, 0, 0), turn)
				var tail := _prop(GolfFuProps.dragon_tail(), _at + Vector3(3.5, 0, 0), turn)
				var fx := DragonMouthFx.new()
				_stage.add_child(fx)
				fx.setup(head, tail)
				var body := PackedVector3Array()
				for i in 9:
					var u := i / 8.0
					body.append(_at + Vector3(lerpf(-3.0, 3.0, u), 1.2 + 0.3 * sin(u * TAU), -1.6 if away else 1.6))
				fx.set_body(body)
				_fx = fx
				_props["head"] = head
				_props["tail"] = tail
				_props["ball"] = _ball(_at + Vector3(-3.5, Rules.GONG_BALL_RADIUS, 4.0 * (-1.0 if away else 1.0))),
			"run": func(t: float) -> void:
				var fx := _fx as DragonMouthFx
				var head := _props["head"] as Node3D
				fx.jaws(clampf((t - 0.2) / 0.8, 0.0, 1.0) if t < 1.3 else 0.0)
				var shut := clampf((t - 1.0) / 0.15, 0.0, 1.0) * clampf((1.5 - t) / 0.2, 0.0, 1.0)
				(head.get_node("jaw") as Node3D).rotation.x = shut * GolfFuProps.DRAGON_JAW_SHUT
				fx.vent(1, clampf((t - 1.2) / 0.8, 0.0, 1.0) if t < 2.1 else 0.0)
				if t > 1.1 and t < 2.0:
					fx.ride(1, (t - 1.1) / 0.9)
					fx.ride(2, (t - 1.1) / 0.9 * 0.5)
				var vent := (_props["tail"] as Node3D).get_node("vent") as Node3D
				var out := -vent.global_transform.basis.z
				if _hit(t, 2.0):
					fx.spit(vent.global_position + out * 0.6, out)
				var ball := _props["ball"] as Node3D
				ball.visible = t < 0.95 or t > 2.0
				if t < 0.95:
					var mouth := (head.get_node("mouth") as Node3D).global_position
					ball.position = ball.position.lerp(mouth, 1.0 - exp(-2.0 * DT))
				elif t > 2.0:
					ball.position = vent.global_position + out * (t - 2.0) * 6.0,
		}
	_cases["plank"] = {
		"title": "Plank", "end": 1.4, "loop": 2.2, "peaks": [[0.86, "a fighter lands"]],
		"cam": [Vector3(1.5, 3.4, 4.6), Vector3(0, 0.2, 0)], "aim": Vector3(0, 0.3, 0),
		"build": func() -> void:
			_prop(GolfFuProps.plank(8.0), _at, PI / 2.0)
			var fx := PlankFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["f"] = _fighter(_at + Vector3(-1.0, 3.0, 0.1), Color("e08a3a")),
		"run": func(t: float) -> void:
			var fx := _fx as PlankFx
			var u := clampf(t / 0.8, 0.0, 1.0)
			(_props["f"] as Node3D).position = _at + Vector3(-1.0, 0.75 + GolfFuProps.PLANK_LIFT + 3.0 * (1.0 - u * u), 0.1)
			if _hit(t, 0.8):
				fx.step(_at + Vector3(-1.0, GolfFuProps.PLANK_LIFT + 0.02, 0.1), 1.0),
	}
	_cases["dunk"] = {
		"title": "Dunk", "end": 1.6, "loop": 2.2, "peaks": [[0.38, "void poof"], [1.1, "pop-back sparkle"]],
		"strip": [0.3, 0.34, 0.4, 0.46, 0.56, 1.04, 1.12, 1.3],
		"cam": [Vector3(1.2, 3.4, 4.8), Vector3(1.2, 0.5, 0)], "aim": Vector3(1.2, 0.5, 0),
		"build": func() -> void:
			var fx := DunkFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-1.5, Rules.GONG_BALL_RADIUS, 0), Color("e8d23a")),
		"run": func(t: float) -> void:
			var fx := _fx as DunkFx
			var ball := _props["ball"] as Node3D
			if t < 0.3:
				ball.position = _at + Vector3(-1.5 + t * 4.0, Rules.GONG_BALL_RADIUS, 0)
			if _hit(t, 0.3):
				fx.poof(ball.position, true)
			ball.scale = Vector3.ONE * (clampf(1.0 - (t - 0.3) / 0.2, 0.0, 1.0) if t < 1.0 else clampf((t - 1.0) / 0.1, 0.0, 1.0))
			if _hit(t, 1.0):
				ball.position = _at + Vector3(2.6, Rules.GONG_BALL_RADIUS, 0)
				fx.pop_back(ball.position, Color("e8d23a")),
	}
	_define_cases2()


## Batch 2: the rest of the course's gimmicks, on plain stand-ins (no props
## exist for them yet), at the spec's sizes.
func _define_cases2() -> void:
	_cases["rocket_strip"] = {
		"title": "Rocket strip", "end": 2.0, "loop": 2.6,
		"peaks": [[0.3, "armed: glow, fuses fizz"], [0.62, "launch: pops, sparks, speed trail"], [1.5, "spent"]],
		"strip": [0.45, 0.52, 0.58, 0.66, 0.76, 0.9],
		"cam": [Vector3(-0.8, 3.8, 5.4), Vector3(-0.8, 0.3, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			# Stand-in rockets: red tubes laid side by side across the lane.
			for i in 9:
				_part(ModelKit.cyl(0.09, 0.09, 1.1), Color("c8281e"), _at + Vector3(-2.2 + i * 0.55, 0.1, 0), Vector3(90, 0, 0))
			var fx := RocketStripFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-2.5, 0.0, 0), _at + Vector3(2.5, 0.0, 0), 1.3)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-5.0, Rules.GONG_BALL_RADIUS, 0), Color("4a8fd8")),
		"run": func(t: float) -> void:
			var fx := _fx as RocketStripFx
			var ball := _props["ball"] as Node3D
			var x := -5.0 + t * 5.0 if t < 0.5 else -2.5 + (t - 0.5) * 10.0
			ball.position = _at + Vector3(x, Rules.GONG_BALL_RADIUS, 0)
			fx.set_armed(1.0 if t < 0.5 else clampf((t - 2.0) / 0.1, 0.0, 1.0))
			if _hit(t, 0.5):
				fx.launch(_at + Vector3(-2.5, 0.0, 0), Vector3.RIGHT)
				fx.speed_trail(ball, 0.6),
	}
	_cases["kicker"] = {
		"title": "Kicker", "end": 1.2, "loop": 1.8, "peaks": [[0.58, "launch puff"]],
		"cam": [Vector3(-1.0, 3.6, 5.6), Vector3(0.5, 0.6, 0)], "aim": Vector3(0.5, 0.6, 0),
		"build": func() -> void:
			_part(ModelKit.box(Vector3(2.4, 0.6, 2.2)), Color("b98b55"), _at + Vector3(-0.6, 0.15, 0), Vector3(0, 0, 14))
			var fx := KickerFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-4.0, Rules.GONG_BALL_RADIUS, 0)),
		"run": func(t: float) -> void:
			var ball := _props["ball"] as Node3D
			var lip := _at + Vector3(0.6, 0.45, 0)
			if t < 0.5:
				ball.position = _at + Vector3(-4.0 + t * 9.2, Rules.GONG_BALL_RADIUS + maxf(0.0, (t - 0.25) * 2.0), 0)
			else:
				var u := t - 0.5
				ball.position = lip + Vector3(u * 9.0, Rules.GONG_BALL_RADIUS + u * 6.0 - 4.9 * u * u, 0)
			if _hit(t, 0.5):
				(_fx as KickerFx).launch(lip, Vector3(1, 0.6, 0), ball),
	}
	_cases["gong_wall"] = {
		"title": "Gong wall", "end": 1.2, "loop": 1.6, "peaks": [[0.42, "a ball rings a gong"]],
		"cam": [Vector3(0, 3.0, 5.0), Vector3(0, 1.0, -1.5)], "aim": Vector3(0, 1.0, -1.5),
		"build": func() -> void:
			var gongs: Array[Node3D] = []
			for i in 3:
				var g := _pivot(_at + Vector3(-5.0 + i * 5.0, 1.1, -1.8))
				_part(ModelKit.cyl(0.85, 0.85, 0.08), Color("d89a3a"), Vector3.ZERO, Vector3(90, 0, 0), g)
				_part(ModelKit.box(Vector3(0.12, 2.2, 0.12)), Color("5a3a22"), _at + Vector3(-5.9 + i * 5.0, 1.1, -1.9))
				_part(ModelKit.box(Vector3(0.12, 2.2, 0.12)), Color("5a3a22"), _at + Vector3(-4.1 + i * 5.0, 1.1, -1.9))
				gongs.append(g)
			_props["gong"] = gongs[1]
			var fx := GongWallFx.new()
			_stage.add_child(fx)
			fx.setup(_at, 12.0)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-3.0, Rules.GONG_BALL_RADIUS, 3.0)),
		"run": func(t: float) -> void:
			var ball := _props["ball"] as Node3D
			var hit := _at + Vector3(0, Rules.GONG_BALL_RADIUS, -1.1)
			var from := _at + Vector3(-3.0, Rules.GONG_BALL_RADIUS, 3.0)
			ball.position = from.lerp(hit, t / 0.4) if t < 0.4 else hit + Vector3(2.2, 0, 3.0) * (t - 0.4) * 2.0
			if _hit(t, 0.4):
				(_fx as GongWallFx).hit(_at + Vector3(0, 1.1, -1.75), Vector3.BACK, _props["gong"] as Node3D, 0.5),
	}
	_cases["gong_gate"] = {
		"title": "Gong gate", "end": 4.4, "loop": 5.0,
		"peaks": [[0.12, "strike"], [1.2, "open, 3 s left"], [3.75, "last half second: shudder"], [4.08, "slams shut"]],
		"cam": [Vector3(0, 4.5, 8.0), Vector3(0, 1.2, 0)], "aim": Vector3(0, 1.4, 0),
		"build": func() -> void:
			_part(ModelKit.cyl(0.9, 0.9, 0.1), Color("d89a3a"), _at + Vector3(-3.2, 1.6, -0.5), Vector3(90, 0, 0))
			for x: float in [-1.6, 1.6]:
				_part(ModelKit.box(Vector3(0.3, 3.2, 0.3)), Color("8e1712"), _at + Vector3(x, 1.6, 0))
			var port := _part(ModelKit.box(Vector3(3.0, 2.8, 0.12)), Color("3b3532"), _at + Vector3(0, 1.4, 0))
			_props["port"] = port
			var fx := GongGateFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-3.2, 1.6, -0.44), Vector3.BACK, _at + Vector3(-1.5, 0, 0), _at + Vector3(1.5, 0, 0), 3.2)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as GongGateFx
			if _hit(t, 0.08):
				fx.strike(_at + Vector3(-3.2, 1.6, -0.44))
			var left := clampf(4.08 - t, 0.0, 4.0) if t > 0.08 else 0.0
			fx.open(left, 4.0)
			var port := _props["port"] as Node3D
			var up := 2.6 if left > 0.0 else 0.0
			if t > 0.08 and t < 0.5:
				up = 2.6 * (t - 0.08) / 0.42
			port.position = _at + Vector3(0, 1.4 + up, 0) + (Vector3(sin(t * 70.0) * 0.04, 0, 0) if left > 0.0 and left < 0.5 else Vector3.ZERO),
	}
	_cases["teleport_lantern"] = {
		"title": "Teleport lanterns", "end": 1.4, "loop": 2.0,
		"peaks": [[0.42, "in: swirl"], [0.82, "out of the twin"]],
		"strip": [0.28, 0.34, 0.42, 0.72, 0.78, 0.9],
		"cam": [Vector3(0, 4.6, 7.0), Vector3(0, 0.8, 0)], "aim": Vector3(0, 0.8, 0),
		"build": func() -> void:
			for x: float in [-2.6, 2.6]:
				_part(ModelKit.cyl(0.8, 0.8, 1.8), Color("f4e6c0"), _at + Vector3(x, 0.9, -0.4))
				_part(ModelKit.cyl(0.85, 0.85, 0.15), Color("8e1712"), _at + Vector3(x, 1.85, -0.4))
			var fx := TeleportLanternFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-2.6, 0.65, 0.4), Vector3.BACK, _at + Vector3(2.6, 0.65, 0.4), Vector3.BACK,
				TeleportLanternFx.GOLD_PAIR)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-2.6, Rules.GONG_BALL_RADIUS, 3.5), Color("4a8fd8")),
		"run": func(t: float) -> void:
			var fx := _fx as TeleportLanternFx
			var ball := _props["ball"] as Node3D
			if t < 0.3:
				ball.position = _at + Vector3(-2.6, Rules.GONG_BALL_RADIUS, 3.5 - t * 10.0)
			ball.visible = t < 0.3 or t > 0.7
			if t > 0.7:
				ball.position = _at + Vector3(2.6, Rules.GONG_BALL_RADIUS, 0.4 + (t - 0.7) * 6.0)
			if _hit(t, 0.3):
				fx.swirl_in(0)
			if _hit(t, 0.7):
				fx.swirl_out(1),
	}
	_cases["lacquer"] = {
		"title": "Lacquer", "end": 1.6, "loop": 3.0, "peaks": [[0.7, "shine"], [1.3, "a skid"]],
		"cam": [Vector3(0, 5.0, 6.5), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			_part(ModelKit.box(Vector3(5.0, 0.04, 7.0)), Color("a8261e"), _at + Vector3(0, 0.0, 0))
			var fx := LacquerFx.new()
			_stage.add_child(fx)
			var e := GolfFuFx.straight(_at + Vector3(0, 0, 3.5), _at + Vector3(0, 0, -3.5), 5.0, 6)
			fx.build(e[0], e[1])
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-1.5, Rules.GONG_BALL_RADIUS, 2.0)),
		"run": func(t: float) -> void:
			var ball := _props["ball"] as Node3D
			ball.position = _at + Vector3(-1.5 + t * 1.5, Rules.GONG_BALL_RADIUS, 2.0 - t * 2.0)
			if _hit(t, 1.2):
				(_fx as LacquerFx).skid(_at + Vector3(0.3, 0.02, -0.4), Vector3(1.5, 0, -2.0)),
	}
	_cases["sticky_rice"] = {
		"title": "Sticky rice", "end": 1.0, "loop": 1.6, "peaks": [[0.48, "a ball sinks in: squish"]],
		"strip": [0.38, 0.44, 0.5, 0.6, 0.8],
		"cam": [Vector3(0, 3.6, 4.6), Vector3(0, 0.2, 0)], "aim": Vector3(0, 0.2, 0),
		"build": func() -> void:
			_part(ModelKit.box(Vector3(5.0, 0.06, 4.0)), Color("f2eee2"), _at)
			var fx := StickyRiceFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-3.5, Rules.GONG_BALL_RADIUS, 0)),
		"run": func(t: float) -> void:
			var ball := _props["ball"] as Node3D
			var x := -3.5 + minf(t, 0.4) * 8.0 + maxf(0.0, minf(t - 0.4, 0.15)) * 2.0
			ball.position = _at + Vector3(x, Rules.GONG_BALL_RADIUS - (0.12 if t > 0.4 else 0.0), 0)
			if _hit(t, 0.4):
				(_fx as StickyRiceFx).squish(_at + Vector3(-0.3, 0.03, 0), 1.0),
	}
	_cases["magnet_jade"] = {
		"title": "Magnet jade", "end": 1.4, "loop": 2.4, "peaks": [[0.9, "pull field, a ball drawn in"], [1.25, "bump"]],
		"cam": [Vector3(0, 6.5, 8.0), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			_part(ModelKit.sphere(0.35), Color("4f9a7a"), _at + Vector3(0, 0.4, 0))
			var fx := MagnetJadeFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(0, 0.4, 0), _at.y, 4.5)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-4.5, Rules.GONG_BALL_RADIUS, 2.5)),
		"run": func(t: float) -> void:
			var fx := _fx as MagnetJadeFx
			var ball := _props["ball"] as Node3D
			var u := clampf(t / 1.2, 0.0, 1.0)
			var p := _at + Vector3(lerpf(-4.5, -0.9, u), Rules.GONG_BALL_RADIUS, lerpf(2.5, 0.6, u * u))
			ball.position = p
			if Vector2(p.x - _at.x, p.z - _at.z).length() < 4.5:
				fx.pull(1, p)
			if _hit(t, 1.2):
				fx.bump(p + Vector3(0.4, 0, -0.3)),
	}
	_cases["moving_cup"] = {
		"title": "Moving cup", "end": 2.0, "loop": 6.0, "peaks": [[0.6, "track glow, the cup sliding"], [1.55, "turn-around"]],
		"cam": [Vector3(0, 5.0, 6.5), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var cup := _part(ModelKit.cyl(0.75, 0.75, 0.04), Color("1a0d0e"), _at)
			_part(ModelKit.cyl(0.03, 0.03, 2.2), Color("f4efe2"), Vector3(0, 1.1, 0), Vector3.ZERO, cup)
			_part(ModelKit.box(Vector3(0.7, 0.45, 0.02)), Color("e0352a"), Vector3(0.36, 1.95, 0), Vector3.ZERO, cup)
			_props["cup"] = cup
			var fx := MovingCupFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-3, 0, 0), _at + Vector3(3, 0, 0), 1.0)
			_fx = fx,
		"run": func(t: float) -> void:
			# across = 3 m sin(2 pi t / 6 s), started near the right turn-around.
			var tt := t + 0.9
			var across := 3.0 * sin(TAU * tt / 6.0)
			(_props["cup"] as Node3D).position = _at + Vector3(across, 0.02, 0)
			(_fx as MovingCupFx).cup((across + 3.0) / 6.0),
	}
	_cases["abacus"] = {
		"title": "Giant abacus", "end": 1.2, "loop": 1.6, "peaks": [[0.45, "a strike shoves a bead"], [0.82, "beads clack"]],
		"cam": [Vector3(0, 4.0, 6.0), Vector3(0, 0.9, 0)], "aim": Vector3(0, 0.9, 0),
		"build": func() -> void:
			_part(ModelKit.cyl(0.08, 0.08, 9.0), Color("5a3a22"), _at + Vector3(0, 1.0, 0), Vector3(0, 0, 90))
			var beads: Array[Node3D] = []
			for x: float in [-2.9, -0.9, 1.1, 3.1]:
				beads.append(_part(ModelKit.sphere(1.0), Color("b98b55"), _at + Vector3(x, 1.0, 0)))
			_props["beads"] = beads
			var fx := AbacusFx.new()
			_stage.add_child(fx)
			_fx = fx
			_fighter(_at + Vector3(-1.9, 0, 1.4), Color("e08a3a")),
		"run": func(t: float) -> void:
			var fx := _fx as AbacusFx
			var beads: Array = _props["beads"]
			var b := beads[1] as Node3D
			if t > 0.4:
				b.position.x = minf(_at.x - 0.9 + (t - 0.4) * 6.0, _at.x + 0.1 + 0.0)
			if _hit(t, 0.4):
				fx.shove(_at + Vector3(-1.75, 1.0, 0.5), Vector3.RIGHT, 0.8)
			if _hit(t, 0.75):
				fx.clack(_at + Vector3(0.1 + 1.0, 1.0, 0), Vector3.RIGHT),
	}
	_cases["temple_bell"] = {
		"title": "Temple bell", "end": 1.2, "loop": 2.2,
		"peaks": [[0.18, "boom"], [0.45, "the ring rolls out, balls jolt"]],
		"strip": [0.08, 0.18, 0.3, 0.45, 0.6, 0.85],
		"cam": [Vector3(0, 12.0, 14.0), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var bell := _pivot(_at + Vector3(0, 3.4, 0))
			_part(ModelKit.cyl(0.6, 1.1, 2.0), Color("5e7a5a"), Vector3(0, -1.0, 0), Vector3.ZERO, bell)
			_props["bell"] = bell
			var balls: Array[Node3D] = []
			for p: Vector3 in [Vector3(4, 0, 3), Vector3(-6, 0, 1), Vector3(2.5, 0, -6)]:
				balls.append(_ball(_at + p + Vector3.UP * Rules.GONG_BALL_RADIUS, Color("e8d23a")))
			_props["balls"] = balls
			var fx := TempleBellFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(0, 1.4, 0), _at.y, 10.0)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as TempleBellFx
			(_props["bell"] as Node3D).rotation.z = 0.25 * sin(t * 7.0) * exp(-t * 1.5) if t > 0.05 else 0.0
			if _hit(t, 0.05):
				fx.boom()
				for b: Node3D in _props["balls"]:
					fx.jolt(b.position)
			for b: Node3D in _props["balls"]:
				var d := Vector2(b.position.x - _at.x, b.position.z - _at.z).length()
				var u := t - 0.05 - d / TempleBellFx.SPEED
				b.position.y = _at.y + Rules.GONG_BALL_RADIUS + (maxf(0.0, 4.0 * u - 4.9 * u * u * 2.0) if u > 0.0 else 0.0),
	}
	_cases["carry_zone"] = {
		"title": "Carry zone", "end": 1.0, "loop": 2.0, "peaks": [[0.6, "marker, a carried ball"]],
		"cam": [Vector3(0, 6.0, 7.5), Vector3(0, 0, -0.5)], "aim": Vector3(0, 0, -0.5),
		"build": func() -> void:
			var fx := CarryZoneFx.new()
			_stage.add_child(fx)
			var e := GolfFuFx.straight(_at + Vector3(0, 0, 4.0), _at + Vector3(0, 0, -5.0), 5.0, 6)
			fx.build(e[0], e[1])
			_fx = fx
			_props["f"] = _fighter(_at + Vector3(0.4, 0, 0.5), Color("e08a3a"))
			_props["ball"] = _ball(_at + Vector3(0.4, 1.2, 0.95)),
		"run": func(t: float) -> void:
			(_fx as CarryZoneFx).carry(1, (_props["ball"] as Node3D).position),
	}
	_cases["turning_courtyard"] = {
		"title": "Turning courtyard", "end": 1.6, "loop": 4.0,
		"peaks": [[0.3, "a door nears the gate"], [1.4, "gold door lined up"]],
		"cam": [Vector3(0, 13.0, 13.0), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var ring_node := _pivot(_at)
			for i in 20:
				var a := TAU * (i + 0.5) / 20.0
				# Doors at 0 and PI + 0.9 (2 segments each are left out).
				if absf(angle_difference(a, 0.0)) < 0.2 or absf(angle_difference(a, PI + 0.9)) < 0.2:
					continue
				_part(ModelKit.box(Vector3(0.4, 1.6, 2.4)), Color("9a948a"), Vector3(cos(a) * 6.0, 0.8, -sin(a) * 6.0),
					Vector3(0, rad_to_deg(a), 0), ring_node)
			_props["ring"] = ring_node
			var fx := TurningCourtyardFx.new()
			_stage.add_child(fx)
			fx.setup(_at, 6.0, [PI * 0.5, -PI * 0.5] as Array[float], [0.0, PI + 0.9] as Array[float], [true, false] as Array[bool])
			_fx = fx,
		"run": func(t: float) -> void:
			# One turn per 20 s; the gold door reaches the far gate (PI/2) at about 1.4 s.
			var angle := PI * 0.5 - (1.4 - t) * TAU / 20.0
			(_props["ring"] as Node3D).rotation.y = angle
			(_fx as TurningCourtyardFx).turn(angle),
	}
	_cases["tide"] = {
		"title": "Tide shallows", "end": 3.0, "loop": 4.0,
		"peaks": [[0.8, "water creeps in"], [2.6, "flooded, lanterns afloat"]],
		"cam": [Vector3(0, 7.0, 8.5), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var fx := TideFx.new()
			_stage.add_child(fx)
			var e := GolfFuFx.straight(_at + Vector3(-6.0, 0, 0), _at + Vector3(6.0, 0, 0), 7.0, 8)
			fx.build(e[0], e[1], 0.35)
			_fx = fx
			var ls: Array[Node3D] = []
			for i in 3:
				var l := _pivot(_at)
				_part(ModelKit.sphere(0.36), Color("ffb44d"), Vector3.UP * 0.35, Vector3.ZERO, l)
				_part(ModelKit.cyl(0.42, 0.42, 0.08), Color("8e1712"), Vector3.ZERO, Vector3.ZERO, l)
				ls.append(l)
			_props["lanterns"] = ls,
		"run": func(t: float) -> void:
			var fx := _fx as TideFx
			var level := clampf(t / 2.2, 0.0, 1.0)
			fx.tide(level)
			var pts := PackedVector3Array()
			var ls: Array = _props["lanterns"]
			for i in ls.size():
				var p := _at + Vector3(-3.5 + i * 3.2 + t * 0.6, lerpf(-0.04, 0.35, level) + 0.05 + 0.04 * sin(t * 3.0 + i), -1.6 + i * 1.4)
				(ls[i] as Node3D).position = p
				(ls[i] as Node3D).visible = level > 0.7
				if level > 0.7:
					pts.append(p)
			fx.lanterns(pts),
	}
	_cases["dragon_boat"] = {
		"title": "Dragon boat", "end": 2.0, "loop": 3.0, "peaks": [[1.8, "wake"]],
		"cam": [Vector3(0, 6.0, 7.5), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var e := GolfFuFx.straight(_at + Vector3(-10.0, 0, 0), _at + Vector3(10.0, 0, 0), 9.0, 8)
			var water := TideFx.new()
			_stage.add_child(water)
			water.build(e[0], e[1], 0.3)
			water.tide(1.0)
			var boat := _pivot(_at)
			_part(ModelKit.box(Vector3(4.8, 0.4, 1.6)), Color("a8261e"), Vector3(-2.4, 0.2, 0), Vector3.ZERO, boat)
			_part(ModelKit.box(Vector3(0.6, 0.8, 0.5)), Color("e3ab3c"), Vector3(0.1, 0.6, 0), Vector3.ZERO, boat)
			_props["boat"] = boat
			var fx := DragonBoatFx.new()
			_stage.add_child(fx)
			fx.setup(_at, 20.0)
			_fx = fx,
		"run": func(t: float) -> void:
			var bow := _at + Vector3(-5.0 + t * 4.0, 0.3, 0)
			(_props["boat"] as Node3D).position = bow + Vector3(0, -0.1, 0)
			(_fx as DragonBoatFx).wake(1, bow, Vector3.RIGHT, 4.0),
	}
	_cases["pachinko"] = {
		"title": "Pachinko board", "end": 1.3, "loop": 2.0, "peaks": [[0.7, "peg flashes down a ball's way"]],
		"cam": [Vector3(0, 7.0, 6.0), Vector3(0, 0, -1.0)], "aim": Vector3(0, 0, -1.0),
		"build": func() -> void:
			var pegs: Array[Vector3] = []
			for r in 5:
				for c in 5:
					var p := _at + Vector3(-3.0 + c * 1.5 + (0.75 if r % 2 else 0.0), 0.35, -4.0 + r * 1.6)
					_part(ModelKit.cyl(0.18, 0.18, 0.7), Color("e3ab3c"), p)
					pegs.append(p + Vector3.UP * 0.35)
			_props["pegs"] = pegs
			var fx := PachinkoFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-0.5, Rules.GONG_BALL_RADIUS, -4.8)),
		"run": func(t: float) -> void:
			var ball := _props["ball"] as Node3D
			var pegs: Array = _props["pegs"]
			ball.position = _at + Vector3(-0.5 + sin(t * 9.0) * 0.6, Rules.GONG_BALL_RADIUS, -4.8 + t * 6.0)
			for k: int in [2, 7, 12, 17, 22]:
				if _hit(t, 0.12 + (k / 5) * 0.16):
					(_fx as PachinkoFx).peg(pegs[k] as Vector3, 1.0),
	}
	_cases["crumbling_tiles"] = {
		"title": "Dragon's back tiles", "end": 2.0, "loop": 3.0,
		"peaks": [[0.5, "cracking"], [0.75, "gone: dust, lava below"], [1.75, "regrowing"]],
		"cam": [Vector3(0, 5.0, 6.5), Vector3(0, 0, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var centres := PackedVector3Array()
			var nodes: Array[Node3D] = []
			for i in 5:
				var c := _at + Vector3(-4.2 + i * 2.1, 0.2, 0)
				centres.append(c)
				nodes.append(_part(ModelKit.box(Vector3(2.0, 0.4, 2.6)), Color("5d7568"), c - Vector3.UP * 0.2))
			_part(ModelKit.box(Vector3(14, 0.1, 8)), Color("1a0d0e"), _at + Vector3(0, -1.9, 0))
			var fx := CrumblingTilesFx.new()
			_stage.add_child(fx)
			fx.setup(centres, Vector3.RIGHT, Vector2(2.0, 2.6), nodes)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as CrumblingTilesFx
			# Tile 1 crumbles 0.1..0.7, then gone; tile 3 regrows 1.3..1.8; tile 2 gone throughout.
			if t > 0.1:
				fx.tile(1, CrumblingTilesFx.CRUMBLING if t < 0.7 else CrumblingTilesFx.GONE, clampf((t - 0.1) / 0.6, 0.0, 1.0))
			fx.tile(2, CrumblingTilesFx.GONE)
			if t < 1.3:
				fx.tile(3, CrumblingTilesFx.GONE)
			elif t < 1.8:
				fx.tile(3, CrumblingTilesFx.REGROWING, (t - 1.3) / 0.5)
			else:
				fx.tile(3, CrumblingTilesFx.WHOLE),
	}
	_cases["see_saw"] = {
		"title": "See-saw bridge", "end": 1.2, "loop": 2.4, "peaks": [[0.72, "an end touches down"]],
		"cam": [Vector3(0, 4.5, 7.0), Vector3(0, 0.5, 0)], "aim": Vector3(2.5, 0.2, 0),
		"build": func() -> void:
			var deck := _pivot(_at + Vector3(0, 1.2, 0))
			_part(ModelKit.box(Vector3(10.0, 0.18, 2.4)), Color("b98b55"), Vector3.ZERO, Vector3.ZERO, deck)
			_part(ModelKit.cyl(0.3, 0.6, 1.2), Color("5a3a22"), _at + Vector3(0, 0.6, 0))
			_props["deck"] = deck
			var fx := SeeSawFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-5.0, 0.0, 0), _at + Vector3(5.0, 0.0, 0), _at + Vector3(0, 1.2, 0))
			_fx = fx,
		"run": func(t: float) -> void:
			var tilt := clampf(-0.6 + t * 2.4, -1.0, 1.0)
			(_props["deck"] as Node3D).rotation.z = -asin(clampf(1.2 * tilt / 5.0, -1.0, 1.0))
			(_fx as SeeSawFx).tilt(tilt),
	}
	_cases["wind_dragon"] = {
		"title": "Wind dragon", "end": 2.4, "loop": 5.0,
		"peaks": [[0.7, "inhale: leaves sucked in"], [1.4, "gust"]],
		"cam": [Vector3(5.0, 9.0, 11.0), Vector3(5.0, 0.5, 0)], "aim": Vector3(5.0, 0.5, 0),
		"build": func() -> void:
			_part(ModelKit.sphere(1.2), Color("bfe8d4"), _at + Vector3(-1.2, 2.0, 0))
			_part(ModelKit.box(Vector3(14.0, 0.14, 2.6)), Color("b98b55"), _at + Vector3(6.0, 0.0, 0))
			var fx := WindDragonFx.new()
			_stage.add_child(fx)
			fx.setup(_at + Vector3(-0.2, 0, 0), Vector3.RIGHT, 14.0, 8.0)
			_fx = fx
			_fighter(_at + Vector3(5.0, 0, 0.3), Color("e08a3a")),
		"run": func(t: float) -> void:
			# Warn 0.8 s from 0.2, then a 1.2 s gust.
			var inhale := clampf((t - 0.2) / 0.8, 0.0, 1.0) if t < 1.0 else 0.0
			var gust := (1.0 if t < 2.0 else clampf((2.2 - t) / 0.2, 0.0, 1.0)) if t >= 1.0 else 0.0
			(_fx as WindDragonFx).breath(inhale, gust),
	}
	_cases["front_runner"] = {
		"title": "Front-runner", "end": 2.2, "loop": 3.0,
		"peaks": [[0.2, "lantern pops up"], [1.0, "carried"], [1.62, "blown out"]],
		"cam": [Vector3(0, 3.6, 6.0), Vector3(0, 1.6, 0)], "aim": Vector3(0, 1.8, 0),
		"build": func() -> void:
			var f := _pivot(_at)
			_part(ModelKit.capsule(0.4, 1.5), Color("e08a3a"), Vector3.UP * 0.75, Vector3.ZERO, f)
			_props["f"] = f
			var lantern := _pivot(_at)
			_part(ModelKit.sphere(0.3), Color("e0352a"), Vector3.ZERO, Vector3.ZERO, lantern).scale = Vector3(1, 1.25, 1)
			_part(ModelKit.cyl(0.14, 0.14, 0.08), Color("e3ab3c"), Vector3(0, 0.38, 0), Vector3.ZERO, lantern)
			_part(ModelKit.cyl(0.14, 0.14, 0.08), Color("e3ab3c"), Vector3(0, -0.38, 0), Vector3.ZERO, lantern)
			lantern.visible = false
			_props["lantern"] = lantern
			var fx := FrontRunnerFx.new()
			_stage.add_child(fx)
			_fx = fx,
		"run": func(t: float) -> void:
			var f := _props["f"] as Node3D
			f.position = _at + Vector3(-0.6 + t * 0.6, 0.0, 0)
			(_fx as FrontRunnerFx).runner(f if t > 0.05 and t < 1.6 else null, _props["lantern"] as Node3D),
	}
