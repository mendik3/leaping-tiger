class_name GolfFuBallArrow
extends Control
## Golf-Fu's off-screen ball arrow (docs/golf-fu-course.md, Engine changes
## item 8): on each player's own screen, for their own ball only. When the ball
## has been outside the safe area (the screen inset by INSET) for SHOW_DELAY s,
## a chevron in the fighter's colour sits on that inset edge where the line from
## the screen centre to the ball crosses it, with the animal's spirit emblem in
## a dark-rimmed badge (so it never relies on colour alone) and the straight-line
## distance from the fighter to the ball under it ("23 m"). It hides once the
## ball has been back inside for SHOW_DELAY s, so it never flickers at the edge;
## a ball behind the camera is mirrored onto the bottom edge. pulse() makes it
## swell three times (after the ball was moved: a Dunk, a throw-back).
##
## Client only, look only: driven each frame by the ball's screen position
## (track()), not by events. Sizes are in the HUD's 1280x720 canvas (the
## project stretches canvas items), so 1.5x these at 1080p.

const INSET := 32.0  ## the safe area's inset from the screen edge (48 px at 1080p)
const SHOW_DELAY := 0.25  ## s outside before it shows, and inside before it hides
const LENGTH := 30.0  ## the chevron, tip to tail (44 px at 1080p)
const BADGE := 15.0  ## the emblem badge's radius
const TEXT_SIZE := 16  ## the distance's font size (24 px at 1080p)
const PULSE_TIME := 1.0  ## s of pulsing after a relocation
const PULSES := 3
const PULSE_SCALE := 1.3
const SPIRITS := "res://assets/icons/spirits/%s.svg"

var colour := Color.WHITE
var _emblem: Texture2D
var _animal := ""
var _shown := false
var _out_for := 0.0  ## s the ball has been outside the safe area
var _in_for := 0.0  ## s it has been back inside
var _tip := Vector2.ZERO  ## where the chevron's tip sits (on the inset edge)
var _dir := Vector2.RIGHT  ## from the screen centre toward the ball
var _metres := 0
var _pulse := -1.0  ## s into the pulse, or < 0: steady


func _init() -> void:
	name = "GolfFuBallArrow"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false


## The own fighter's colour and animal (its emblem in the badge).
func set_look(slot_colour: Color, animal: String) -> void:
	colour = slot_colour
	if animal != _animal:
		_animal = animal
		_emblem = load(SPIRITS % animal) as Texture2D if ResourceLoader.exists(SPIRITS % animal) else null


## Once a frame. ball: the own ball's centre in the world (drawn height
## included); fighter: the own fighter's. allowed: false hides it at once
## (no ball, the flyover, the ball in the cup, out of a Golf-Fu fight).
func track(camera: Camera3D, ball: Vector3, fighter: Vector3, allowed: bool, delta: float) -> void:
	if not allowed or camera == null:
		_shown = false
		_out_for = 0.0
		_in_for = 0.0
		_pulse = -1.0
		visible = false
		return
	var area := get_rect()
	var safe := area.grow(-INSET)
	var behind := camera.is_position_behind(ball)
	var at := camera.unproject_position(ball)
	var centre := area.get_center()
	if behind:
		# Mirrored through the centre, and onto the bottom edge.
		at = centre - (at - centre)
		at.y = maxf(at.y, area.end.y + 1.0)
	var outside := behind or not safe.has_point(at)
	if outside:
		_out_for += delta
		_in_for = 0.0
	else:
		_in_for += delta
		_out_for = 0.0
	if not _shown and _out_for >= SHOW_DELAY:
		_shown = true
	elif _shown and _in_for >= SHOW_DELAY:
		_shown = false
	if _pulse >= 0.0:
		_pulse += delta
		if _pulse >= PULSE_TIME:
			_pulse = -1.0
	visible = _shown
	if not _shown:
		return
	var d := at - centre
	if d.length() < 1.0:
		d = Vector2.DOWN
	_dir = d.normalized()
	_tip = edge_point(safe, centre, d) if outside else _nearest_edge(safe, at)
	_metres = roundi(Vector2(ball.x - fighter.x, ball.z - fighter.z).length())
	queue_redraw()


## Swells three times over PULSE_TIME, then stays steady (the ball was moved).
func pulse() -> void:
	_pulse = 0.0


func is_showing() -> bool:
	return _shown


## Where the ray from centre along d leaves the rect (centre inside it).
static func edge_point(rect: Rect2, centre: Vector2, d: Vector2) -> Vector2:
	var t := INF
	if absf(d.x) > 0.0001:
		t = minf(t, ((rect.end.x if d.x > 0.0 else rect.position.x) - centre.x) / d.x)
	if absf(d.y) > 0.0001:
		t = minf(t, ((rect.end.y if d.y > 0.0 else rect.position.y) - centre.y) / d.y)
	return centre + d * t


## Still showing while back inside (until SHOW_DELAY passes): stays on the
## edge nearest where the ball is.
static func _nearest_edge(rect: Rect2, at: Vector2) -> Vector2:
	var p := at.clamp(rect.position, rect.end)
	var to: Array[float] = [absf(p.x - rect.position.x), absf(rect.end.x - p.x), absf(p.y - rect.position.y), absf(rect.end.y - p.y)]
	var near := to.find(to.min())
	match near:
		0: p.x = rect.position.x
		1: p.x = rect.end.x
		2: p.y = rect.position.y
		_: p.y = rect.end.y
	return p


func _scale() -> float:
	if _pulse < 0.0:
		return 1.0
	var u := clampf(_pulse / PULSE_TIME, 0.0, 1.0)
	return 1.0 + (PULSE_SCALE - 1.0) * absf(sin(u * PI * PULSES)) * (1.0 - u * 0.3)


func _draw() -> void:
	var k := _scale()
	var ink := Color(0.09, 0.06, 0.05, 0.95)
	var side := _dir.orthogonal()
	# The chevron: its tip on the edge, pointing out toward the ball.
	var tip := _tip
	var back := tip - _dir * LENGTH * k
	var wing := LENGTH * 0.55 * k
	var notch := tip - _dir * LENGTH * 0.62 * k
	var chevron := PackedVector2Array([tip, back + side * wing, notch, back - side * wing])
	var rim := PackedVector2Array()
	for p: Vector2 in chevron:
		rim.append(p)
	rim.append(tip)
	draw_colored_polygon(chevron, colour)
	draw_polyline(rim, ink, 3.0, true)
	# The badge with the emblem, inward of the chevron.
	var r := BADGE * k
	var badge := back - _dir * (r - 2.0)
	draw_circle(badge, r + 2.5, ink)
	draw_circle(badge, r, colour.darkened(0.55))
	if _emblem != null:
		var box := Rect2(badge - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6)
		draw_texture_rect(_emblem, box, false)
	draw_arc(badge, r, 0.0, TAU, 32, colour, 2.0, true)
	# The distance, on the inward side of the badge (above it on the bottom edge).
	var font := get_theme_default_font()
	var text := "%d m" % _metres
	var below := badge + Vector2(0.0, r + 12.0)
	if _dir.y > 0.6:
		below = badge - Vector2(0.0, r + 12.0)
	UiStyle.draw_centred(self, font, below, text, TEXT_SIZE, Color.WHITE, ink, 5)
