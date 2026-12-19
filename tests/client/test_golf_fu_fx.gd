extends SceneTree
## Drives every Golf-Fu piece effect (scripts/client/golf_fu_fx/) on the real
## props (GolfFuProps) inside the running tree, frame by frame, checking they
## stay within their bit cap, follow the props and clean up, and that a speed
## trail whose ball is freed or put back ends cleanly. Client only, look only;
## not part of test_rules.gd. Run with (fails on any SCRIPT ERROR too):
##   godot --headless --fixed-fps 60 --path . --script res://tests/client/test_golf_fu_fx.gd

const DT := 1.0 / 60.0

var _fails := 0
var _frame := 0
var _world: Node3D
var _ball: Node3D
var _ball2: Node3D
var _o := Vector3(2, 0.0, -1)
var _mook: MookJongFx
var _mook_prop: Node3D
var _wheel: WaterWheelFx
var _wheel_prop: Node3D
var _stream: StreamChannelFx
var _pond: KoiPondFx
var _drum: TaikoDrumFx
var _drum_prop: Node3D
var _dragon: DragonMouthFx
var _dragon_head: Node3D
var _plank: PlankFx
var _splash: SplashFx
var _strip: FirecrackerStripFx
var _all: Array[GolfFuFx] = []
var _errors := ErrorCount.new()


## Counts every error and script error logged while the test runs (a freed
## ball cast in a speed trail, an empty mesh surface...), so they fail it.
class ErrorCount extends Logger:
	var count := 0
	var first := ""

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		if first == "":
			first = "%s %s" % [code, rationale]


func _build() -> void:
	OS.add_logger(_errors)
	_world = Node3D.new()
	root.add_child(_world)
	var cam := Camera3D.new()
	_world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 27, 21), Vector3.ZERO)
	_ball = Node3D.new()
	_world.add_child(_ball)
	_ball2 = Node3D.new()
	_world.add_child(_ball2)
	_mook_prop = _prop(GolfFuProps.mook_jong(2.4), _o)
	_mook = _fx(MookJongFx.new())
	_mook.setup(_mook_prop.get_node("arms"), 2.4)
	_wheel_prop = _prop(GolfFuProps.water_wheel(3.8, 2.7), _o + Vector3(10, 0, 0))
	_wheel = _fx(WaterWheelFx.new())
	_wheel.setup(_wheel_prop.get_node("wheel"), 3.8, 2.7)
	var path: Array[Vector3] = [Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(7, 0, 3), Vector3(7, 0, 8), Vector3(7, -0.6, 9.5), Vector3(7, -0.6, 14)]
	var stream_prop := _prop(GolfFuProps.stream_channel(path, 2.2), _o + Vector3(-10, 0, 0))
	_stream = _fx(StreamChannelFx.new())
	_stream.attach(stream_prop, path, 2.2, 4.5)
	_check(_stream._spots.size() >= 2, "the stream finds its bend and drop (%d spots)" % _stream._spots.size())
	var pond_prop := _prop(GolfFuProps.koi_pond(3.0, 3.0), _o + Vector3(0, 0, 10))
	_pond = _fx(KoiPondFx.new())
	_pond.attach(pond_prop, 3.0, 3.0)
	_check((pond_prop.get_node("water") as GeometryInstance3D).material_override is ShaderMaterial, "the pond's water is re-shaded")
	_drum_prop = _prop(GolfFuProps.taiko_drum(1.2), _o + Vector3(10, 0, 10))
	_drum = _fx(TaikoDrumFx.new())
	_drum.attach(_drum_prop, 1.2)
	_dragon_head = _prop(GolfFuProps.dragon_head(), _o + Vector3(-10, 0, 10))
	var tail := _prop(GolfFuProps.dragon_tail(), _o + Vector3(-20, 0, 10))
	_dragon = _fx(DragonMouthFx.new())
	_dragon.setup(_dragon_head, tail)
	_dragon.set_body(PackedVector3Array([_o + Vector3(-10, 1, 12), _o + Vector3(-15, 1, 14), _o + Vector3(-20, 1, 12)]))
	_plank = _fx(PlankFx.new())
	_splash = _fx(SplashFx.new())
	_strip = _fx(FirecrackerStripFx.new())
	_strip.build(_o, _o + Vector3(5, 0, 0))


func _prop(node: Node3D, at: Vector3) -> Node3D:
	node.position = at
	_world.add_child(node)
	return node


func _fx(fx: GolfFuFx) -> GolfFuFx:
	_world.add_child(fx)
	_all.append(fx)
	return fx


func _process(_delta: float) -> bool:
	if _world == null:
		_build()
		return false
	var t := _frame * DT
	_frame += 1
	(_mook_prop.get_node("arms") as Node3D).rotation.y = t * TAU / 4.0
	if _frame <= 180:
		_hammer(t)
	elif _frame == 181:
		_dragon.jaws(0.0)
		_dragon.vent(1, 0.0)
		_dragon.vent(2, 0.0)
		_check(absf((_mook._smears[0].get_instance_shader_parameter("strength") as float)) > 0.5,
			"the dummy's smears show at 1.57 rad/s")
		# Arms up: the smears fade.
		for k in 3:
			(_mook_prop.get_node("arms/arm_%d" % k) as Node3D).rotation.x = GolfFuProps.MOOK_ARM_UP
	elif _frame == 185:
		_check((_mook._smears[0].get_instance_shader_parameter("strength") as float) < 0.01, "arms up hide the smears")
		# A trail whose ball is freed, and one whose ball is put back far away.
		_strip.speed_trail(_ball, 2.0)
		_strip.speed_trail(_ball2, 2.0)
	elif _frame > 185 and _frame < 195:
		_ball.position.x += 0.2
		_ball2.position.x += 0.2
	elif _frame == 195:
		_check(_strip._trails.size() == 2, "both trails run")
		_ball.free()
		_ball2.position += Vector3(40, 0, 0)
	elif _frame == 197:
		_check(_strip._trails.is_empty() or _all_ending(), "trails end when the ball is freed or put back")
	elif _frame == 230:
		_check(_strip._trails.is_empty(), "the ended trails are gone (%s)" % [_strip._trails.map(
			func(tr: Dictionary) -> String: return "%s %d %s %s" % [tr["life"], (tr["points"] as Array).size(), (tr["points"] as Array)[0], tr["age"]])])
		# Rides time out without a -1.
		_check(_dragon._rides.is_empty(), "a ride not refreshed ends itself")
	elif _frame == 460:
		for fx in _all:
			var name: String = fx.get_script().get_global_name()
			if fx != _stream and fx != _strip and fx != _wheel and fx != _mook:
				_check(fx.live_bits() == 0, "%s bits all gone (%d left)" % [name, fx.live_bits()])
			_check(fx._live.is_empty(), "%s timed pieces all gone" % name)
		_dragon.jaws(0.5)
		_dragon.vent(1, 0.5)
		_dragon.ride(1, 0.5)
		for fx in _all:
			fx.clear()
			_check(fx.live_bits() == 0 and fx._live.is_empty(), "clear() empties %s" % fx.get_script().get_global_name())
		_check(_dragon._vents.is_empty() and _dragon._rides.is_empty(), "clear() stops the dragon")
		_check(_errors.count == 0, "no errors logged (%d, first: %s)" % [_errors.count, _errors.first])
		OS.remove_logger(_errors)
		print("golf_fu_fx: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
		quit(1 if _fails > 0 else 0)
	return false


func _all_ending() -> bool:
	for tr: Dictionary in _strip._trails:
		if float(tr["life"]) > 0.0:
			return false
	return true


## Everything at once, harder than play, for three seconds; the dummy and the
## wheel turn at the spec's speeds.
func _hammer(t: float) -> void:
	(_wheel_prop.get_node("wheel") as Node3D).rotation.x = t * TAU / 5.6
	_dragon.jaws(fmod(t, 1.2) / 1.0)
	_dragon.vent(1, fmod(t, 1.0) * 1.2)
	_dragon.vent(2, fmod(t + 0.5, 1.0) * 1.2)
	_dragon.ride(1, fmod(t, 1.0))
	_dragon.ride(2, fmod(t + 0.3, 1.0))
	_strip.set_armed(1.0 if fmod(t, 2.0) < 1.0 else 0.0)
	if _frame % 10 == 0:
		_mook.hit(_o, Vector3.FORWARD)
		_wheel.slap(_o, Vector3.BACK)
		_stream.splash(_o, _frame % 20 == 0)
		_pond.splash(_o + Vector3(0, 0.06, 10), _frame % 20 == 0)
		_drum.bounce(_o + Vector3(10, 0.3, 10), 1.0)
		_dragon.spit(_o, Vector3.RIGHT)
		_plank.step(_o)
		_splash.poof(_o + Vector3.UP * 0.65, _frame % 20 == 0)
		_splash.pop_back(_o + Vector3.UP * 0.65, Color.RED)
		_strip.boost(_o, Vector3.RIGHT)
	if _frame == 30:
		_mook.reversal(_o + Vector3.UP, -1.0)
	for fx in _all:
		for pool: GolfFuFx.Pool in fx._pools.values():
			_check(pool.bits.size() <= fx.bits_cap, "%s over its cap" % fx.get_script().get_global_name())


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: ", what)
