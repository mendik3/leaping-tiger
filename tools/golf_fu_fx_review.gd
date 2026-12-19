extends SceneTree
## Review sheets and live previews for the Golf-Fu piece effects
## (scripts/client/golf_fu_fx/), on a real Golf-Fu fairway with plain stand-in
## models (the real models come separately). Needs a window:
##
##   godot --path . --fixed-fps 60 --script res://tools/golf_fu_fx_review.gd -- <out dir> [name,name]
##       writes close.png (each effect's moments at their peak, close up),
##       match.png (the same moments through the Golf-Fu camera, cropped round
##       them at 1:1) and strip_<name>.png (frames across a moment, for the
##       cases that have one)
##   godot --path . --script res://tools/golf_fu_fx_review.gd -- --play <name>
##       loops one effect in a window, close up: the per-effect preview
##
## Names: mook_jong, water_wheel, stream_gutter, koi_pond, taiko_drum,
## dragon_mouth, plank_bridge, lost_ball, firecracker_strip.

const COURSE := "bamboo_bend"
const SPOT := Vector2(-16.5, 3.0)  ## where on the fairway each effect stands
const CLOSE := Vector2i(480, 360)
const MATCH := Vector2i(1280, 720)
const CROP := Vector2i(400, 250)
const STRIP := Vector2i(300, 225)
const DT := 1.0 / 60.0
const GOLF_CAM := Vector3(0, 27, 21)  ## client.gd GONG_CAMERA_POS
const GOLF_FOV := 32.5
const ORDER: Array[String] = ["mook_jong", "water_wheel", "stream_gutter", "koi_pond", "taiko_drum",
	"dragon_mouth", "plank_bridge", "lost_ball", "firecracker_strip"]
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

func _define_cases() -> void:
	_cases["mook_jong"] = {
		"title": "Mook jong", "peaks": [[0.64, "arm hits a ball"], [1.12, "Parry reversal"]], "end": 1.5,
		"loop": 2.0, "cam": [Vector3(0, 3.4, 4.6), Vector3(0, 1.0, 0)], "aim": Vector3(0, 1, 0),
		"build": func() -> void:
			_part(ModelKit.cyl(0.24, 0.26, 1.9), Color("7a4a26"), _at + Vector3.UP * 0.95)
			var spin := _pivot(_at)
			for k in 3:
				var arm := Node3D.new()
				arm.rotation.y = TAU * k / 3.0
				spin.add_child(arm)
				_part(ModelKit.cyl(0.07, 0.07, 1.5), Color("9a6234"), Vector3(0.75, [0.75, 1.05, 1.35][k], 0),
					Vector3(0, 0, PI / 2.0), arm)
			_props["spin"] = spin
			_props["angle"] = 0.0
			_props["speed"] = 7.5
			_props["ball"] = _ball(_at + Vector3(1.3, Rules.GONG_BALL_RADIUS, 0.9))
			var fx := MookJongFx.new()
			_stage.add_child(fx)
			var hs: Array[float] = [0.75, 1.05, 1.35]
			fx.setup(_at, 1.5, hs)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as MookJongFx
			var speed := float(_props["speed"])
			if _hit(t, 1.0):
				speed = -7.5
				fx.reversal(_at + Vector3.UP * 1.05, -1.0)
			# A Parry stops it dead for a beat, then it winds up the other way.
			var shown := speed if t < 1.0 or t > 1.12 else lerpf(0.0, speed, (t - 1.0) / 0.12)
			_props["speed"] = speed
			_props["angle"] = float(_props["angle"]) + shown * DT
			(_props["spin"] as Node3D).rotation.y = float(_props["angle"])
			fx.spin(float(_props["angle"]), shown)
			var ball := _props["ball"] as Node3D
			if _hit(t, 0.6):
				fx.hit(_at + Vector3(1.1, 0.75, 0.75), Vector3(0.6, 0, 1.0))
			if t > 0.6:
				ball.position += Vector3(0.6, 0, 1.0).normalized() * 9.0 * DT,
	}
	_cases["water_wheel"] = {
		"title": "Water-wheel", "peaks": [[1.3, "lifting, dripping, dipping"], [1.86, "slap"]], "end": 2.2,
		"loop": 3.0, "cam": [Vector3(5.6, 3.0, -1.2), Vector3(0, 0.8, 0.3)], "aim": Vector3(0, 1, 0),
		"build": func() -> void:
			var water_y := _at.y + 0.15
			_part(ModelKit.box(Vector3(1.6, 0.1, 5.0)), Color("3d7f86"), Vector3(_at.x, water_y - 0.04, _at.z))
			var axle := _at + Vector3.UP * 1.35
			var wheel := _pivot(axle)
			for k in 8:
				var spoke := Node3D.new()
				spoke.rotation.x = TAU * k / 8.0
				wheel.add_child(spoke)
				_part(ModelKit.cyl(0.05, 0.05, 1.6), Color("b7a25a"), Vector3(0, 0.8, 0), Vector3.ZERO, spoke)
				_part(ModelKit.box(Vector3(0.8, 0.45, 0.05)), Color("c9b46a"), Vector3(0, 1.5, 0), Vector3.ZERO, spoke)
			_part(ModelKit.cyl(0.1, 0.1, 1.2), Color("7a5a2a"), axle, Vector3(0, 0, PI / 2.0))
			_props["wheel"] = wheel
			_props["ball"] = _ball(_at + Vector3(0, Rules.GONG_BALL_RADIUS + 0.15, 2.2))
			var fx := WaterWheelFx.new()
			_stage.add_child(fx)
			fx.setup(axle, Vector3.RIGHT, 1.7, 8, water_y, 0.8)
			_fx = fx,
		"run": func(t: float) -> void:
			var fx := _fx as WaterWheelFx
			# Turning so the near paddles rise out of the water towards the camera.
			var angle := -t * 1.7
			(_props["wheel"] as Node3D).rotation.x = angle
			fx.turn(angle)
			var ball := _props["ball"] as Node3D
			if _hit(t, 1.8):
				fx.slap(_at + Vector3(0, 0.6, 1.7), Vector3(0, 0.2, 1))
			if t > 1.8:
				ball.position += Vector3(0, 0, 1) * 8.0 * DT,
	}
	_cases["stream_gutter"] = {
		"title": "Stream gutter", "peaks": [[1.2, "flow, foam at the bend and drop"], [2.05, "ball drops in"]],
		"end": 2.4, "loop": 3.0, "cam": [Vector3(0.5, 4.4, 5.4), Vector3(0.3, 0.2, 0.2)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var pts := PackedVector3Array()
			for p: Vector3 in [Vector3(-4.5, 0.55, -1.4), Vector3(-1.6, 0.55, -1.3), Vector3(-0.4, 0.55, -0.6),
					Vector3(0.2, 0.55, 0.4), Vector3(0.55, 0.5, 0.9), Vector3(0.95, 0.05, 1.25),
					Vector3(4.5, 0.05, 1.5)]:
				pts.append(_at + p)
			# A plank trough under the water.
			for i in pts.size() - 1:
				var a := pts[i] - Vector3.UP * 0.14
				var b := pts[i + 1] - Vector3.UP * 0.14
				var mid := (a + b) * 0.5
				var seg := MeshInstance3D.new()
				seg.mesh = ModelKit.box(Vector3(1.35, 0.12, a.distance_to(b) + 0.2))
				seg.material_override = ModelKit.mat(Color("6a4a2c"))
				_stage.add_child(seg)
				seg.look_at_from_position(mid, b, Vector3.UP)
			var fx := StreamGutterFx.new()
			_stage.add_child(fx)
			fx.build(pts, 1.0, 2.2)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-2.5, 3.0, -1.35)),
		"run": func(t: float) -> void:
			var fx := _fx as StreamGutterFx
			var ball := _props["ball"] as Node3D
			var u := clampf((t - 1.7) / 0.3, 0.0, 1.0)
			ball.position = _at + Vector3(-2.5 + maxf(0.0, t - 2.0) * 2.2, 0.55 + 0.25 + 3.0 * (1.0 - u * u), -1.35)
			ball.scale = Vector3.ONE * 0.4
			if _hit(t, 2.0):
				fx.splash(_at + Vector3(-2.5, 0.57, -1.35)),
	}
	_cases["koi_pond"] = {
		"title": "Koi pond", "peaks": [[0.48, "ball falls in"], [2.2, "fighter falls in"]], "end": 2.4,
		"loop": 3.6, "strip": [0.25, 0.34, 0.42, 0.52, 0.66, 0.85, 1.2, 1.8],
		"cam": [Vector3(0, 4.6, 5.6), Vector3(0, 0, 0.2)], "aim": Vector3.ZERO,
		"build": func() -> void:
			_part(ModelKit.cyl(3.4, 3.4, 0.2), Color("6f6a5a"), _at + Vector3.UP * 0.02)
			var fx := KoiPondFx.new()
			_stage.add_child(fx)
			fx.build(_at + Vector3.UP * 0.14, 3.0)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(0.6, 3.0, 0.4)),
		"run": func(t: float) -> void:
			var fx := _fx as KoiPondFx
			var ball := _props["ball"] as Node3D
			var u := clampf(t / 0.3, 0.0, 1.0)
			ball.position = _at + Vector3(0.6, 0.14 + 3.0 * (1.0 - u * u), 0.4)
			ball.visible = t < 0.3
			if _hit(t, 0.3):
				fx.splash(_at + Vector3(0.6, 0.14, 0.4))
			if _hit(t, 2.0):
				fx.splash(_at + Vector3(-1.0, 0.14, -0.6), true),
	}
	_cases["taiko_drum"] = {
		"title": "Taiko drum", "peaks": [[0.56, "crest glow"], [0.66, "bounce"]], "end": 1.4, "loop": 2.2,
		"strip": [0.2, 0.42, 0.55, 0.6, 0.66, 0.75, 0.9, 1.2],
		"cam": [Vector3(0, 4.4, 4.4), Vector3(0, 0.7, 0)], "aim": Vector3(0, 0.8, 0),
		"build": func() -> void:
			var top := _at + Vector3.UP * 0.9
			_part(ModelKit.cyl(1.05, 0.95, 0.88), Color("8a2f22"), _at + Vector3.UP * 0.44)
			_part(ModelKit.torus(1.0, 1.1), Color("2a1d15"), _at + Vector3.UP * 0.84)
			var fx := TaikoDrumFx.new()
			_stage.add_child(fx)
			fx.setup(top, 1.0, _at.y)
			_fx = fx
			_props["ball"] = _ball(top + Vector3.UP * 3.0),
		"run": func(t: float) -> void:
			var fx := _fx as TaikoDrumFx
			var ball := _props["ball"] as Node3D
			var top := _at + Vector3.UP * 0.9
			if _hit(t, 0.15):
				fx.crest(0.45)
			# The ball drops onto the skin at 0.6 s and is thrown up again.
			var land := 0.6
			var h := 0.0
			if t < land:
				h = 3.0 * (1.0 - (t / land) * (t / land))
			else:
				var u := t - land
				h = maxf(0.0, 7.5 * u - 0.5 * 14.0 * u * u)
			ball.position = top + Vector3.UP * (Rules.GONG_BALL_RADIUS * 0.8 + h)
			if _hit(t, land):
				fx.bounce(top + Vector3.UP * 0.02, 1.0),
	}
	_cases["dragon_mouth"] = {
		"title": "Dragon mouth",
		"peaks": [[0.66, "jaw glow telegraph", [Vector3(-1.5, 3.4, 4.6), Vector3(-3.4, 0.5, 0)]],
			[1.5, "ball rides, vent smokes"], [2.07, "spit", [Vector3(2.5, 3.4, 4.6), Vector3(3.6, 0.6, 0)]]], "end": 2.5,
		"loop": 3.0, "cam": [Vector3(0, 4.8, 6.8), Vector3(0, 0.6, 0)], "aim": Vector3(0, 0.6, 0),
		"build": func() -> void:
			var body := PackedVector3Array()
			for i in 13:
				var u := i / 12.0
				var p := _at + Vector3(lerpf(-3.0, 3.0, u), 0.55 + 0.25 * sin(u * TAU * 1.5), 0.8 * sin(u * PI * 2.0))
				body.append(p + Vector3.UP * 0.35)
				_part(ModelKit.sphere(lerpf(0.55, 0.3, u)), Color("2f7a5a") if i % 2 else Color("3d8f68"), p)
			# The head at the mouth end, the vent at the tail.
			_part(ModelKit.sphere(0.75), Color("c23b2a"), body[0] + Vector3(-0.4, -0.25, 0))
			_part(ModelKit.cyl(0.25, 0.32, 0.4), Color("5a3a2a"), body[12] + Vector3(0.35, -0.1, 0), Vector3(0, 0, PI / 2.0))
			var fx := DragonMouthFx.new()
			_stage.add_child(fx)
			fx.set_body(body)
			_fx = fx
			_props["body"] = body
			_props["ball"] = _ball(_at + Vector3(-5.5, Rules.GONG_BALL_RADIUS, 0)),
		"run": func(t: float) -> void:
			var fx := _fx as DragonMouthFx
			var body: PackedVector3Array = _props["body"]
			var mouth := body[0] + Vector3(-1.1, -0.2, 0)
			var vent := body[12] + Vector3(0.6, -0.1, 0)
			var ball := _props["ball"] as Node3D
			if _hit(t, 0.05):
				fx.jaw_glow(mouth, 0.7, Vector3.LEFT)
			if t < 0.75:
				ball.position = _at + Vector3(lerpf(-5.5, -4.1, t / 0.75), Rules.GONG_BALL_RADIUS, 0)
			ball.visible = t < 0.75 or t > 2.0
			fx.ride(clampf((t - 0.8) / 1.2, 0.0, 1.0) if t > 0.8 and t < 2.0 else -1.0)
			if _hit(t, 1.2):
				fx.vent_smoke(vent, 0.8)
			if _hit(t, 2.0):
				fx.spit(vent, Vector3.RIGHT)
			if t > 2.0:
				ball.position = vent + Vector3.RIGHT * (t - 2.0) * 7.0,
	}
	_cases["plank_bridge"] = {
		"title": "Plank bridge", "peaks": [[1.12, "footsteps: motes, grit, sway"]], "end": 1.5, "loop": 2.6,
		"cam": [Vector3(1.5, 2.6, 4.2), Vector3(0, 0.4, 0)], "aim": Vector3(0, 0.5, 0),
		"build": func() -> void:
			var a := _at + Vector3(-3.0, 0.5, 0)
			var b := _at + Vector3(3.0, 0.5, 0)
			var deck := _pivot(Vector3.ZERO)
			for i in 15:
				var x := lerpf(-2.8, 2.8, i / 14.0)
				_part(ModelKit.box(Vector3(0.34, 0.08, 1.6)), Color("9a7148") if i % 2 else Color("85603a"),
					_at + Vector3(x, 0.5, 0), Vector3(0, 0.03 * sin(i * 3.1), 0), deck)
			for side: float in [-0.85, 0.85]:
				_part(ModelKit.cyl(0.03, 0.03, 6.0), Color("c7b58a"), _at + Vector3(0, 1.3, side), Vector3(0, 0, PI / 2.0),
					deck)
			var fx := PlankBridgeFx.new()
			_stage.add_child(fx)
			fx.setup(a, b, 1.6, deck)
			_fx = fx
			var walker := _part(ModelKit.capsule(0.32, 1.3), Color("e08a3a"), _at + Vector3(-2.5, 1.2, 0.2))
			_props["walker"] = walker,
		"run": func(t: float) -> void:
			var fx := _fx as PlankBridgeFx
			var walker := _props["walker"] as Node3D
			walker.position = _at + Vector3(-2.5 + t * 2.0, 1.2 + fx.sway_sag, 0.25)
			for k in 6:
				if _hit(t, 0.1 + k * 0.33):
					fx.step(_at + Vector3(-2.5 + (0.1 + k * 0.33) * 2.0, 0.55, 0.25 + (0.15 if k % 2 else -0.15)), 1.0),
	}
	_cases["lost_ball"] = {
		"title": "Lost ball", "peaks": [[0.38, "void poof"], [1.1, "pop-back sparkle"]], "end": 1.6, "loop": 2.2,
		"strip": [0.2, 0.3, 0.38, 0.46, 0.56, 1.04, 1.12, 1.3],
		"cam": [Vector3(1.2, 3.4, 4.8), Vector3(1.2, 0.5, 0)], "aim": Vector3(1.2, 0.5, 0),
		"build": func() -> void:
			var fx := LostBallFx.new()
			_stage.add_child(fx)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-1.5, Rules.GONG_BALL_RADIUS, 0), Color("e8d23a")),
		"run": func(t: float) -> void:
			var fx := _fx as LostBallFx
			var ball := _props["ball"] as Node3D
			if t < 0.3:
				ball.position = _at + Vector3(-1.5 + t * 4.0, Rules.GONG_BALL_RADIUS, 0)
			if _hit(t, 0.3):
				fx.poof(ball.position)
			# The ball shrinks into the poof, then is back by the pop.
			ball.scale = Vector3.ONE * (clampf(1.0 - (t - 0.3) / 0.2, 0.0, 1.0) if t < 1.0 else clampf((t - 1.0) / 0.1, 0.0, 1.0))
			if _hit(t, 1.0):
				ball.position = _at + Vector3(2.6, Rules.GONG_BALL_RADIUS, 0)
				fx.pop_back(ball.position, Color("e8d23a")),
	}
	_cases["firecracker_strip"] = {
		"title": "Firecracker strip", "peaks": [[0.62, "boost: pops, sparks, speed trail"]], "end": 1.2, "loop": 1.8,
		"strip": [0.45, 0.52, 0.58, 0.66, 0.76, 0.9],
		"cam": [Vector3(-0.8, 3.8, 5.4), Vector3(-0.8, 0.3, 0)], "aim": Vector3.ZERO,
		"build": func() -> void:
			var fx := FirecrackerStripFx.new()
			_stage.add_child(fx)
			fx.build(_at + Vector3(-2.5, 0.0, 0), _at + Vector3(2.5, 0.0, 0), 1.3)
			_fx = fx
			_props["ball"] = _ball(_at + Vector3(-5.0, Rules.GONG_BALL_RADIUS, 0), Color("4a8fd8")),
		"run": func(t: float) -> void:
			var fx := _fx as FirecrackerStripFx
			var ball := _props["ball"] as Node3D
			var x := -5.0 + t * 5.0 if t < 0.5 else -2.5 + (t - 0.5) * 10.0
			ball.position = _at + Vector3(x, Rules.GONG_BALL_RADIUS, 0)
			if _hit(t, 0.5):
				fx.boost(_at + Vector3(-2.5, 0.0, 0), Vector3.RIGHT)
				fx.speed_trail(ball, 0.6),
	}
