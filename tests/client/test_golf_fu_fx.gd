extends SceneTree
## Drives every Golf-Fu piece effect (scripts/client/golf_fu_fx/) on the real
## props (GolfFuProps) inside the running tree, frame by frame, checking they
## stay within their bit cap, follow the props and clean up, and that a speed
## trail whose ball is freed or put back ends cleanly. Client only, look only;
## not part of test_rules.gd. Shaders are not compiled headless: only the
## review sheet (tools/golf_fu_fx_review.gd) checks them. Run with (fails on
## any SCRIPT ERROR too; it caps itself at 60 fps, --fixed-fps 60 is quicker):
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
var _dunk: DunkFx
var _strip: RocketStripFx
# Batch 2.
var _kicker: KickerFx
var _gong: GongWallFx
var _gong_node: Node3D
var _gate: GongGateFx
var _lanterns: TeleportLanternFx
var _lacquer: LacquerFx
var _rice: StickyRiceFx
var _magnet: MagnetJadeFx
var _cup: MovingCupFx
var _abacus: AbacusFx
var _bell: TempleBellFx
var _carry: CarryZoneFx
var _court: TurningCourtyardFx
var _tide: TideFx
var _boat: DragonBoatFx
var _pachinko: PachinkoFx
var _tiles: CrumblingTilesFx
var _tile_nodes: Array[Node3D] = []
var _seesaw: SeeSawFx
var _wind: WindDragonFx
var _runner: FrontRunnerFx
var _runner_a: Node3D
var _runner_b: Node3D
var _lantern_prop: Node3D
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
	# The checks count frames as 1/60 s (effects age by their real delta):
	# without --fixed-fps 60 a headless run races through frames with tiny
	# deltas and trails and shivers are still alive when checked, so cap it.
	Engine.max_fps = 60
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
	_dunk = _fx(DunkFx.new())
	_strip = _fx(RocketStripFx.new())
	_build_batch2()


func _build_batch2() -> void:
	var b := _o + Vector3(0, 0, -30)
	_strip.attach(_prop(GolfFuProps.rocket_strip(), _o + Vector3(0, 0, 4)))
	_kicker = _fx(KickerFx.new())
	_kicker.setup(b)
	var wall_path: Array[Vector3] = [b + Vector3(-6, 0, -3), b + Vector3(6, 0, -3)]
	var wall := _prop(GolfFuProps.gong_wall(wall_path, GolfFuProps.gong_spots(wall_path)), Vector3.ZERO)
	_gong_node = wall.find_child("gong_0", true, false) as Node3D
	_gong = _fx(GongWallFx.new())
	_gong.setup(b, 20.0)
	_gate = _fx(GongGateFx.new())
	_gate.attach(_prop(GolfFuProps.gong_gate(), b + Vector3(0, 0, 4)), _prop(GolfFuProps.gate_gong(), b + Vector3(-4, 0, 0)))
	_lanterns = _fx(TeleportLanternFx.new())
	_lanterns.attach(_prop(GolfFuProps.teleport_lantern(), b), _prop(GolfFuProps.teleport_lantern("blue", "wave"),
		b + Vector3(10, 0, 0)), "blue")
	var zone := GolfFuFx.straight(b, b + Vector3(0, 0, 8), 4.0, 4)
	_lacquer = _fx(LacquerFx.new())
	_lacquer.build(zone[0], zone[1])
	_lacquer.build(zone[0], zone[1])  # a second build replaces the first
	_rice = _fx(StickyRiceFx.new())
	_rice.setup(b)
	_magnet = _fx(MagnetJadeFx.new())
	_magnet.attach(_prop(GolfFuProps.magnet_jade(), b))
	_cup = _fx(MovingCupFx.new())
	_cup.attach(_prop(GolfFuProps.moving_cup(), b))
	_abacus = _fx(AbacusFx.new())
	_abacus.setup(b)
	_bell = _fx(TempleBellFx.new())
	_bell.attach(_prop(GolfFuProps.temple_bell(), b))
	_carry = _fx(CarryZoneFx.new())
	_carry.setup(b)
	_court = _fx(TurningCourtyardFx.new())
	_court.attach(_prop(GolfFuProps.turning_courtyard(), b))
	_tide = _fx(TideFx.new())
	_tide.build(zone[0], zone[1], 0.35)
	_boat = _fx(DragonBoatFx.new())
	_boat.setup(b, 30.0)
	_pachinko = _fx(PachinkoFx.new())
	_pachinko.attach(_prop(GolfFuProps.pachinko_board(GolfFuProps.pachinko_pegs()), b))
	var back := _prop(GolfFuProps.dragon_back(12.0), b)
	for i in 6:
		_tile_nodes.append(back.get_node("tile_%d" % i) as Node3D)
	_tiles = _fx(CrumblingTilesFx.new())
	_tiles.attach(back, 3.0, 2.0)
	_seesaw = _fx(SeeSawFx.new())
	_seesaw.attach(_prop(GolfFuProps.seesaw_bridge(), b))
	_wind = _fx(WindDragonFx.new())
	var wz := GolfFuFx.straight(b + Vector3(-6.5, 0, 0), b + Vector3(6.5, 0, 0), 4.0, 6)
	_wind.setup(wz[0], wz[1], Vector3.FORWARD, b + Vector3(0, 2.8, 4))
	_wind.attach(_prop(GolfFuProps.wind_dragon(), b + Vector3(0, 0, 5)))
	_runner = _fx(FrontRunnerFx.new())
	_runner_a = Node3D.new()
	_world.add_child(_runner_a)
	_runner_b = Node3D.new()
	_world.add_child(_runner_b)
	_lantern_prop = _prop(GolfFuProps.front_runner_lantern(), b)
	# An effect used before its setup() logs one error (counted, then forgiven).
	var bare := _fx(PachinkoFx.new())
	var before := _errors.count
	bare.peg(b)
	bare.peg(b)
	_check(_errors.count == before + 1, "a one-shot before setup() logs exactly one error")
	_errors.count = before
	_errors.first = ""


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
	if _frame > 600:
		printerr("FAIL: the test ran past its last frame")
		quit(1)
		return true
	(_mook_prop.get_node("arms") as Node3D).rotation.y = t * TAU / 4.0
	if _frame <= 180:
		_hammer(t)
	elif _frame == 181:
		_rest2()
		# The Front-runner's fighter is freed: the lantern goes with no error.
		_runner.runner(_runner_a, _lantern_prop)
		_dragon.jaws(0.0)
		_dragon.vent(1, 0.0)
		_dragon.vent(2, 0.0)
		# Arms up, then (at 185) half down: the wraps glow as they drop.
		for k in 3:
			(_mook_prop.get_node("arms/arm_%d" % k) as Node3D).rotation.x = GolfFuProps.MOOK_ARM_UP
	elif _frame == 183:
		_runner_a.free()
	elif _frame == 185:
		_check(_runner._target == null, "a freed Front-runner ends its lantern")
		_check(not _lantern_prop.visible, "the lantern prop is hidden when its runner goes")
		_runner.runner(null)
		for k in 3:
			(_mook_prop.get_node("arms/arm_%d" % k) as Node3D).rotation.x = GolfFuProps.MOOK_ARM_UP * 0.5
		# A trail whose ball is freed, and one whose ball is put back far away.
		_strip.speed_trail(_ball, 2.0)
		_strip.speed_trail(_ball2, 2.0)
	elif _frame > 185 and _frame < 195:
		if _frame == 186:
			_check(_mook._flare > 0.95 and _mook.wrap_glow() > 1.5, "arms coming down light the wraps")
		_ball.position.x += 0.2
		_ball2.position.x += 0.2
	elif _frame == 195:
		_check(_strip._trails.size() == 2, "both trails run")
		_ball.free()
		_ball2.position += Vector3(40, 0, 0)
	elif _frame == 197:
		_check(_strip._trails.is_empty() or _all_ending(), "trails end when the ball is freed or put back")
	elif _frame == 230:
		_check(_strip._trails.is_empty(), "the ended trails are gone (%d left)" % _strip._trails.size())
		# Rides time out without a -1.
		_check(_dragon._rides.is_empty(), "a ride not refreshed ends itself")
		_check(_boat._boats.is_empty() and _magnet._pulls.is_empty() and _carry._carries.is_empty(),
			"wakes, pulls and carries not refreshed end themselves")
		# (MultiMesh instance data is not kept headless, so the overlay is checked by the sheet.)
		_check(_tiles._crumbling == 0, "no tile left crumbling")
		_check(not _gate._clocks[0].visible and not _gate._line.visible, "a shut gate hides its clocks and line")
		_check(not _wind._zone.visible, "the wind's zone is hidden between gusts")
		_check(_gong_node.basis.is_equal_approx(Basis()), "the gong is back at rest after its shiver")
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
		_check(_mook.wrap_glow() == 0.0, "clear() puts the dummy's wraps out")
		_check(_dragon._vents.is_empty() and _dragon._rides.is_empty(), "clear() stops the dragon")
		_check(_errors.count == 0, "no errors logged (%d, first: %s)" % [_errors.count, _errors.first])
		OS.remove_logger(_errors)
		print("golf_fu_fx: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
		quit(1 if _fails > 0 else 0)
	return false


func _all_ending() -> bool:
	for tr: GolfFuFx.Trail in _strip._trails:
		if tr.life > 0.0:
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
	_hammer2(t)
	if _frame % 10 == 0:
		_mook.hit(_o, Vector3.FORWARD)
		_wheel.slap(_o, Vector3.BACK)
		_stream.splash(_o, _frame % 20 == 0)
		_pond.splash(_o + Vector3(0, 0.06, 10), _frame % 20 == 0)
		_drum.bounce(_o + Vector3(10, 0.3, 10), 1.0)
		_dragon.spit(_o, Vector3.RIGHT)
		_plank.step(_o)
		_dunk.poof(_o + Vector3.UP * 0.65, _frame % 20 == 0)
		_dunk.pop_back(_o + Vector3.UP * 0.65, Color.RED)
		_strip.launch(_o, Vector3.RIGHT)
	if _frame == 30:
		_mook.reversal(_o + Vector3.UP, -1.0)
	for fx in _all:
		for pool: GolfFuFx.Pool in fx._pools.values():
			_check(pool.bits.size() <= fx.bits_cap, "%s over its cap" % fx.get_script().get_global_name())


## Batch 2 under the same hammering: levels driven up and down and past
## their edges, one-shots every 10 frames.
func _hammer2(t: float) -> void:
	var b := _o + Vector3(0, 0, -30)
	_gate.open(maxf(0.0, 4.0 - fmod(t, 2.5) * 2.0), 4.0)
	_cup.cup(0.5 + 0.5 * sin(t * 4.0))
	_court.turn(t * 3.0)
	_tide.tide(fmod(t, 1.5))
	_tide.lantern(0, b + Vector3(t, 0.3, 2))
	_tide.lantern(1, b + Vector3(-t, 0.3, 5))
	_boat.wake(1, b + Vector3(t * 4.0, 0, 0), Vector3.RIGHT, 4.0)
	_boat.wake(2, b + Vector3(0, 0, t * 4.0), Vector3.BACK, 4.0)
	_boat.wake(3, b, Vector3.BACK, 4.0)  # over the cap: ignored
	_magnet.pull(1, b + Vector3(2, 0.65, 0))
	_magnet.pull(2, b + Vector3(-1, 0.65, 3))
	_carry.carry(1, b + Vector3(0, 1.2, 2))
	_seesaw.tilt(sin(t * 6.0) * 1.2)
	var phase := int(t * 4.0) % 4
	for i in 6:
		_tiles.tile(i, (phase + i) % 4, fmod(t * 4.0, 1.0))
	var w := fmod(t, 1.5)
	_wind.breath(clampf(w / 0.5, 0.0, 1.0) if w < 0.5 else 0.0, 1.0 if w >= 0.5 and w < 1.3 else 0.0)
	_runner.runner(_runner_a if fmod(t, 1.0) < 0.5 else _runner_b, _lantern_prop)
	if _frame % 10 == 0:
		_kicker.launch(b, Vector3(1, 0.5, 0), _runner_b)
		_kicker.roll_back(b)
		_gong.hit(b + Vector3(0, 1, 0), Vector3.BACK, _gong_node, fmod(t, 1.0))
		_gate.strike()
		_lanterns.swirl_in(0)
		_lanterns.swirl_out(1)
		_lacquer.skid(b, Vector3(3, 0, 1))
		_rice.squish(b, 1.0)
		_magnet.bump(b + Vector3(0.5, 0.65, 0))
		_abacus.shove(b, Vector3.RIGHT, 1.0)
		_abacus.clack(b, Vector3.RIGHT)
		_bell.boom()
		_bell.jolt(b + Vector3(4, 0.65, 3))
		_tide.bump(b)
		_boat.fell_in(b)
		_pachinko.peg(b, 1.0)
		_seesaw.puff(b, 1.0)


## Everything that runs on its own comes to rest (before the bits-gone check).
func _rest2() -> void:
	_strip.set_armed(0.0)
	_gate.open(0.0)
	_seesaw.tilt(0.0)
	for i in 6:
		_tiles.tile(i, CrumblingTilesFx.WHOLE)
	_wind.breath(0.0, 0.0)
	_tide.tide(0.0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: ", what)
