class_name BalanceGauge
extends Control
## One player's Balance on the HUD (glossary: Balance), shown as a percentage:
## the fighter's spirit emblem in a round frame, a ring in the player's colour
## that empties as balance drops (turning hot red when low), and the number
## big across the bottom. It shakes when the value drops and goes grey when
## the fighter is out. Client only, look only.

const SIZE := 96.0
const SPIRITS := "res://assets/icons/spirits/%s.svg"

var player_name: String = ""
var wins: int = 0
var colour: Color = Color.WHITE
var _emblem: Texture2D
var _value: float = 100.0  ## 0..100, shown
var _out: bool = false
var _stocks: int = -1
## Whether its Stocks show in a seal (Boss Rush shows the team pool instead).
var show_seal := true
var _respawn_seconds := 0
var _shake: float = 0.0
var _flash: float = 0.0


func setup(animal: String, slot_colour: Color, name_text: String, win_count: int) -> void:
	colour = slot_colour
	player_name = name_text
	wins = win_count
	if ResourceLoader.exists(SPIRITS % animal):
		_emblem = load(SPIRITS % animal) as Texture2D
	custom_minimum_size = Vector2(SIZE + 24.0, SIZE + 62.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## balance: 0..Rules.BALANCE_MAX. out: fallen or rung out this Round.
func set_value(balance: float, out: bool) -> void:
	var v := clampf(balance / Rules.BALANCE_MAX * 100.0, 0.0, 100.0)
	if v < _value - 0.5:
		_shake = 1.0
		_flash = 1.0
	_value = v
	_out = out
	queue_redraw()


func set_stocks(count: int, respawn_seconds := 0) -> void:
	if count == _stocks and respawn_seconds == _respawn_seconds:
		return
	_stocks = count
	_respawn_seconds = respawn_seconds
	queue_redraw()


func _process(delta: float) -> void:
	if _shake > 0.0 or _flash > 0.0 or (_value < 25.0 and not _out):
		_shake = maxf(0.0, _shake - delta * 3.5)
		_flash = maxf(0.0, _flash - delta * 4.0)
		queue_redraw()


func _draw() -> void:
	var t := LookTime.now()
	var jolt := Vector2(sin(t * 70.0), cos(t * 53.0)) * 6.0 * _shake * _shake
	var c := Vector2(size.x * 0.5, SIZE * 0.5 + 4.0) + jolt
	var r := SIZE * 0.5
	var low := 1.0 - _value / 100.0
	var hot := colour.lerp(Color("ff3b2f"), clampf((low - 0.4) / 0.5, 0.0, 1.0))
	var grey := Color(0.55, 0.55, 0.55)
	# Backing disc and the emblem.
	draw_circle(c, r, Color(0.06, 0.05, 0.04, 0.72))
	if _emblem != null:
		var e := r * 1.75
		draw_texture_rect(_emblem, Rect2(c - Vector2(e, e) * 0.5, Vector2(e, e)), false,
			Color(1, 1, 1, 0.35) if _out else Color.WHITE)
	# The ring: full = all the way round; it drains anticlockwise from the top.
	draw_arc(c, r - 3.0, 0.0, TAU, 64, Color(0, 0, 0, 0.55), 8.0, true)
	if not _out and _value > 0.0:
		var span := TAU * _value / 100.0
		draw_arc(c, r - 3.0, -PI * 0.5, -PI * 0.5 + span, 64, hot, 8.0, true)
	draw_arc(c, r + 1.5, 0.0, TAU, 64, Color(UiStyle.GOLD, 0.9), 2.0, true)
	if _flash > 0.0:
		draw_circle(c, r, Color(1, 1, 1, 0.35 * _flash))
	# The number, big and outlined, across the lower part of the disc.
	var font := UiStyle.brush_font()
	var text := tr("OUT") if _out else "%d%%" % roundi(_value)
	var fs := 30
	var pending := _out and _stocks > 0
	if pending:
		text = tr("BACK IN %d") % _respawn_seconds if _respawn_seconds > 0 else tr("RETURNING")
		fs = UiStyle.fit_size(font, text, 19, SIZE - 2.0, 12)
	var pulse := 1.0
	if _value < 25.0 and not _out:
		pulse = 1.0 + 0.08 * sin(t * 10.0)
	var fsz := int(fs * pulse * (1.0 + 0.25 * _shake))
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
	var at := Vector2(c.x - ts.x * 0.5, c.y + r * 0.62)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 8, Color(UiStyle.INK, 0.95))
	var text_color := grey if _out else Color.WHITE.lerp(hot, low * 0.6)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, UiStyle.GOLD_LIGHT if pending else text_color)
	if _stocks >= 0 and show_seal:
		var seal := c + Vector2(0.75, -0.65) * r
		var rim := UiStyle.GOLD_LIGHT if _stocks > 0 else grey
		draw_circle(seal, 17.0, UiStyle.INK, true, -1.0, true)
		draw_arc(seal, 16.0, 0.0, TAU, 40, Color(rim, 0.9), 1.8, true)
		UiStyle.draw_centred(self, UiStyle.display_font(), seal, str(_stocks), 25, rim, UiStyle.INK, 3)
	# Round wins beneath: a row of small seals, cinnabar once won, empty
	# outlines still to win; then the name on its own line, shrunk to fit.
	var pip := 7.0
	var gap := 6.0
	var row_w := Rules.WINS_TO_MATCH * pip * 2.0 + (Rules.WINS_TO_MATCH - 1) * gap
	for k in Rules.WINS_TO_MATCH:
		var pc := Vector2(size.x * 0.5 - row_w * 0.5 + pip + k * (pip * 2.0 + gap), SIZE + 20.0)
		if k < wins:
			UiStyle.draw_art(self, "seal", pc, Vector2.ONE * pip * 2.4, Color(UiStyle.INK, 0.6), 0.0)
			UiStyle.draw_art(self, "seal", pc, Vector2.ONE * pip * 2.0, UiStyle.LACQUER_HOT, -6.0 + 5.0 * k)
		else:
			var box := Rect2(pc - Vector2.ONE * pip * 0.8, Vector2.ONE * pip * 1.6)
			draw_rect(box, Color(UiStyle.INK, 0.55))
			draw_rect(box, Color(UiStyle.GOLD, 0.75), false, 1.5)
	var nf := UiStyle.body_font()
	var nfs := UiStyle.fit_size(nf, player_name, 17, size.x, 11)
	UiStyle.draw_centred(self, nf, Vector2(size.x * 0.5, SIZE + 44.0), player_name, nfs,
		Color(0.6, 0.6, 0.6) if _out else colour.lightened(0.25), Color(UiStyle.INK, 0.9), 6)
