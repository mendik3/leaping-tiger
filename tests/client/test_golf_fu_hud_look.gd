extends SceneTree
## Drives Golf-Fu's course HUD and its "your ball went HERE" moment in the
## running tree, frame by frame (client only, look only; not part of
## test_rules.gd): the off-screen arrow shows only after the ball has been off
## screen for its delay, hides again, pulses; the hole map builds for every
## winding hole and test hole; BallMovedFx marks the own ball's landing, ends
## its mark and frees what it made. Run with (fails on any SCRIPT ERROR too):
##   godot --headless --fixed-fps 60 --path . --script res://tests/client/test_golf_fu_hud_look.gd

const DT := 1.0 / 60.0

var _fails := 0
var _frame := 0
var _world: Node3D
var _camera: Camera3D
var _arrow: GolfFuBallArrow
var _fx: BallMovedFx
var _ball := Vector3(0, 0, 0)


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_world = Node3D.new()
	root.add_child(_world)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, 27, 21), Vector3(0, 0, 0.5))
	_camera.current = true
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_arrow = GolfFuBallArrow.new()
	layer.add_child(_arrow)
	_arrow.set_look(UiStyle.SLOT_COLORS[0], "tiger")
	var map := GolfFuHoleMap.new()
	layer.add_child(map)
	for h: String in GolfFuHolePicks.ids(true):
		if h == Rules.GOLF_FU_FULL_COURSE:
			continue
		var spec := GolfFuPath.course(h)
		map.set_hole(h, spec)
		_check(map.has_map() == GolfFuPath.winds(spec), "%s: a map exactly when it winds" % h)
		if map.has_map():
			_check(map.size.x <= GolfFuHoleMap.MAX_SIZE.x + 0.5 and map.size.y <= GolfFuHoleMap.MAX_SIZE.y + 0.5,
				"%s: the map fits its box (%s)" % [h, map.size])
			var tee := map.to_map(spec["tee"])
			_check(Rect2(Vector2.ZERO, map.size).has_point(tee), "%s: the tee is on the map" % h)
	map.set_marks([[GolfFuHoleMap.Mark.BALL, Vector2(1, 1), Color.RED, true, false],
		[GolfFuHoleMap.Mark.FIGHTER, Vector2(2, 1), Color.RED, true, true]])
	map.visible = true
	_fx = BallMovedFx.new()
	_world.add_child(_fx)


func _process(_delta: float) -> bool:
	_frame += 1
	var f := _frame
	var me := Vector3(0, 0, 0)
	if f < 30:
		_ball = Vector3(2, 0, 0)  # on screen
	elif f < 120:
		_ball = Vector3(80, 0, 0)  # far off the right
	elif f < 200:
		_ball = Vector3(1, 0, 1)  # back
	_arrow.track(_camera, _ball, me, true, DT)
	if f == 29:
		_check(not _arrow.is_showing(), "on screen: no arrow")
	if f == 40:
		_check(not _arrow.is_showing(), "just off screen (under its delay): no arrow yet")
	if f == 60:
		_check(_arrow.is_showing(), "off screen for over 0.25 s: the arrow shows")
		_check(_arrow.get_rect().grow(-GolfFuBallArrow.INSET + 0.5).has_point(_arrow._tip), "on the safe area's edge")
		_arrow.pulse()
	if f == 125:
		_check(_arrow.is_showing(), "just back (under its delay): still showing, no flicker")
	if f == 160:
		_check(not _arrow.is_showing(), "back for over 0.25 s: hidden")
	if f == 170:
		_arrow.track(_camera, _ball, me, false, DT)
		_check(not _arrow.visible, "not allowed (the flyover, the cup): hidden at once")
	if f == 10:
		_fx.moved(Vector3(20, 0, 0), Vector3(-10, 0, 4), UiStyle.SLOT_COLORS[0], true)
		_fx.moved(Vector3(5, 0, 0), Vector3(-5, 0, 0), UiStyle.SLOT_COLORS[1], false)
	if f == 60:
		_check(_fx.marking(), "the own ball's landing is marked after the streak")
	if f == 10 + 36 + 95:
		_check(not _fx.marking(), "the mark ends after about 1.5 s")
	if f == 150:
		_fx.moved(Vector3(0, 0, 0), Vector3(30, 0, 0), UiStyle.SLOT_COLORS[0], true)
	if f == 190:
		_fx.stop()
		_check(not _fx.marking(), "stop() ends it at once (a move taken back)")
	if f == 300:
		_check(_fx.live_bits() <= GolfFuFx.BITS_CAP, "within its bit cap")
		_check(_fx._flights.is_empty() and _fx._column == null and _fx._arrow == null, "its streaks, column and arrow are gone")
		print("golf-fu hud: %s" % ("FAILED" if _fails > 0 else "passed"))
		quit(1 if _fails > 0 else 0)
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_fails += 1
		printerr("  FAIL ", msg)
