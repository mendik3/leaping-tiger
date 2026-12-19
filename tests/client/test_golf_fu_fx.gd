extends SceneTree
## Calls every Golf-Fu piece effect's functions (scripts/client/golf_fu_fx/)
## and steps them, checking they run, stay within their bit cap and clean up.
## Client only, look only; not part of test_rules.gd. Run with:
##   godot --headless --path . --script res://tests/client/test_golf_fu_fx.gd

const DT := 1.0 / 60.0

var _fails := 0


func _init() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ball := Node3D.new()
	world.add_child(ball)
	var deck := Node3D.new()
	world.add_child(deck)
	var o := Vector3(2, 0.5, -1)

	var mook := MookJongFx.new()
	var mook_heights: Array[float] = [0.75, 1.05, 1.35]
	mook.setup(o, 1.5, mook_heights)
	var wheel := WaterWheelFx.new()
	wheel.setup(o + Vector3.UP * 1.3, Vector3.RIGHT, 1.6, 8, o.y + 0.1)
	var gutter := StreamGutterFx.new()
	gutter.build(PackedVector3Array([o, o + Vector3(3, 0, 0), o + Vector3(3, -0.5, 2), o + Vector3(6, -0.5, 2)]))
	var pond := KoiPondFx.new()
	pond.build(o, 3.0)
	var drum := TaikoDrumFx.new()
	drum.setup(o + Vector3.UP * 0.9, 1.0, o.y)
	var dragon := DragonMouthFx.new()
	dragon.set_body(PackedVector3Array([o, o + Vector3(2, 0, 0), o + Vector3(4, 0, 1)]))
	var bridge := PlankBridgeFx.new()
	bridge.setup(o, o + Vector3(6, 0, 0), 1.6, deck)
	var lost := LostBallFx.new()
	var strip := FirecrackerStripFx.new()
	strip.build(o, o + Vector3(5, 0, 0))
	var all: Array[GolfFuFx] = [mook, wheel, gutter, pond, drum, dragon, bridge, lost, strip]
	for fx in all:
		world.add_child(fx)

	# Fire everything repeatedly, harder than play would, for three seconds.
	for f in 180:
		var t := f * DT
		mook.spin(t * 8.0, 8.0)
		wheel.turn(-t * 2.0)
		dragon.ride(fmod(t, 1.0))
		if f % 10 == 0:
			mook.hit(o, Vector3.FORWARD)
			wheel.slap(o, Vector3.BACK)
			gutter.splash(o + Vector3(1, 0, 0), f % 20 == 0)
			pond.splash(o, f % 20 == 0)
			drum.bounce(o + Vector3.UP, 1.0)
			dragon.spit(o, Vector3.RIGHT)
			bridge.step(o + Vector3(3, 0, 0.3))
			lost.poof(o + Vector3.UP * 0.65)
			lost.pop_back(o + Vector3.UP * 0.65, Color.RED)
			strip.boost(o, Vector3.RIGHT)
		if f == 0:
			mook.reversal(o + Vector3.UP, -1.0)
			drum.crest(0.4)
			dragon.jaw_glow(o, 0.5, Vector3.LEFT)
			dragon.vent_smoke(o, 0.5)
			strip.speed_trail(ball, 0.5)
		ball.position = o + Vector3(t * 6.0, 0.65, 0)
		for fx in all:
			fx._process(DT)
			for pool: GolfFuFx.Pool in fx._pools.values():
				_check(pool.bits.size() <= fx.bits_cap, "%s over its cap" % fx.get_script().get_global_name())
	_check(absf(bridge.sway_roll) <= PlankBridgeFx.ROLL_MAX + 0.0001, "bridge lean within its limit")
	_check(deck.transform != Transform3D(), "the bridge deck was swayed")
	# Then quiet: every bit and timed piece runs out.
	dragon.ride(-1.0)
	for f in 240:
		mook.spin(0.0, 0.0)
		for fx in all:
			fx._process(DT)
	for fx in all:
		var name: String = fx.get_script().get_global_name()
		if fx != gutter and fx != strip:  # their idle foam and fizz keep going
			_check(fx.live_bits() == 0, "%s bits all gone (%d left)" % [name, fx.live_bits()])
		_check(fx._live.is_empty(), "%s timed pieces all gone" % name)
	# clear() mid-moment stops the running moments too.
	dragon.jaw_glow(o, 0.5)
	dragon.vent_smoke(o, 0.5)
	dragon.ride(0.5)
	strip.speed_trail(ball, 0.5)
	drum.crest(0.4)
	for fx in all:
		fx.clear()
	_check(dragon._jaw_t < 0.0 and dragon._vent_t < 0.0 and dragon._ride < 0.0, "clear() stops the dragon's moments")
	_check(strip._trails.is_empty(), "clear() ends speed trails")
	_check(drum._crest_t < 0.0, "clear() ends the crest glow")
	# A long body with the ball far from every point draws no band (and no error).
	dragon.set_body(PackedVector3Array([o, o + Vector3(20, 0, 0)]))
	dragon.ride(0.5)
	dragon._process(DT)
	dragon.clear()
	for fx in all:
		_check(fx.live_bits() == 0 and fx._live.is_empty(), "clear() empties %s" % fx.get_script().get_global_name())
	print("golf_fu_fx: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: ", what)
