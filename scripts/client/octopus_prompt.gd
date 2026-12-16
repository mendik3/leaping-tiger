class_name OctopusPrompt
extends Control
## The lesson swing's prompt on the HUD (client only, look only;
## docs/boss-octopus.md round 2): while the Giant Octopus's lesson swing is
## coming (the snapshot's lesson flag), a big "CLASH IT!" under the Boss's
## health bar, with "Swing as his club lands" beneath, flashing "NOW!" in gold
## inside the Club clash window. It lets the mouse through.

const TOP := 122.0
const BIG := 54
const SMALL := 22

var _on := false
var _now := false
var _fade := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)


## boss: the snapshot's "boss" array, or [] for none.
func set_state(boss: Array) -> void:
	_on = false
	_now = false
	if boss.size() < 32 or String(boss[0]) != "octopus":
		return
	var act := int(boss[5])
	if not bool(boss[26]) or (act != OctopusBoss.Act.PRACTICE and act != OctopusBoss.Act.SWING):
		return
	var clock := float(boss[24])
	if clock > Rules.OCTOPUS_CLASH_WINDOW:
		return
	_on = true
	_now = absf(clock) <= Rules.OCTOPUS_CLASH_WINDOW


func _process(delta: float) -> void:
	_fade = move_toward(_fade, 1.0 if _on else 0.0, delta * (6.0 if _on else 3.0))
	visible = _fade > 0.0
	if visible:
		var screen := get_parent_area_size()
		size = Vector2(screen.x, 110.0)
		position = Vector2(0.0, TOP)
		queue_redraw()


func _draw() -> void:
	var t := LookTime.now()
	var display := UiStyle.display_font()
	var body := UiStyle.body_font()
	var big := "NOW!" if _now else "CLASH IT!"
	var pulse := 1.0 + (0.12 if _now else 0.05) * sin(t * (18.0 if _now else 7.0))
	var bs := int(BIG * pulse)
	var bw := display.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x
	var at := Vector2((size.x - bw) * 0.5, 56.0)
	var col := UiStyle.GOLD_LIGHT if _now else Color(1.0, 0.97, 0.9)
	draw_string_outline(display, at, big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, 12, Color(UiStyle.INK, _fade))
	draw_string(display, at, big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, Color(col, _fade))
	var small := "Swing as his club lands"
	var sw := body.get_string_size(small, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	var sat := Vector2((size.x - sw) * 0.5, 90.0)
	draw_string_outline(body, sat, small, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, 7, Color(UiStyle.INK, _fade))
	draw_string(body, sat, small, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(UiStyle.CREAM, _fade))
