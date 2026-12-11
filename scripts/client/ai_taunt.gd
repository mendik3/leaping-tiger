class_name AiTaunt
extends Control
## The Giant AI's Taunts on the HUD (client only, look only): a one-line
## terminal strip low in the middle of the screen, in the look of its opening
## speech (AiSpeech), where each Taunt types itself out, stays a moment
## (Rules.AI_TAUNT_SHOW) and fades. Play goes on under it; it sits above the
## controls hint and below the fighters' name tags' usual height, and lets
## the mouse through.
##
## The voice hook: as a Taunt starts, the sound "ai_taunt_<moment or
## animal>_<n>" (n from 1) plays on the Voice bus if it exists
## (assets/audio/voice/), as AiSpeech does for "ai_speech_<n>", and its
## "_<lang>" take in another language when there is one (L10n). The line
## shows in the player's language (L10n.ai_taunt_text).

const W := 740.0
const H := 42.0
const FONT_SIZE := 18
const BACK := Color(0.015, 0.05, 0.04, 0.72)
const BOTTOM := 74.0  ## its gap above the bottom of the screen (the controls hint)
const FADE := 0.35

var sfx: Sfx = null
var _text := ""
var _age := 0.0
var _life := 0.0
var _typed := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Starts typing Taunt line n of moment m (Rules.ai_taunt_text), about a
## fighter of `animal`, with `pool` team Stocks left.
func say(m: String, n: int, animal: String, pool: int) -> void:
	var text := L10n.ai_taunt_text(m, n, animal, pool)
	if text == "":
		return
	_text = text
	_age = 0.0
	_typed = 0
	_life = float(text.length()) / Rules.AI_TAUNT_CPS + Rules.AI_TAUNT_SHOW
	visible = true
	var clip := "ai_taunt_%s_%d" % [m, n + 1]
	if sfx != null:
		clip = L10n.voice_clip(clip, sfx.has)
		if sfx.has(clip):
			sfx.play(clip)
	_place()
	queue_redraw()


## Hides it at once (the match is over or left).
func clear() -> void:
	_text = ""
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if _age >= _life:
		visible = false
		return
	var typed := _shown()
	if typed < _text.length():
		AiSfx.typing(sfx, "typing_taunt", typed / 3 > _typed / 3)
	_typed = typed
	modulate.a = clampf((_life - _age) / FADE, 0.0, 1.0) * clampf(_age / 0.12, 0.0, 1.0)
	_place()
	queue_redraw()


func _shown() -> int:
	return clampi(int(_age * Rules.AI_TAUNT_CPS), 0, _text.length())


func _place() -> void:
	var screen := get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)
	var w := minf(W, screen.x - 40.0)
	size = Vector2(w, H)
	position = Vector2((screen.x - w) * 0.5, screen.y - H - BOTTOM)


func _draw() -> void:
	var font := AiScreen.mono_font()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), Color(AiSpeech.EDGE, 0.6), false, 1.5)
	draw_rect(Rect2(size.x - 6.0 if L10n.is_rtl() else 0.0, 0, 6, size.y), AiSpeech.EDGE)
	var n := _shown()
	var shown := _text.substr(0, n)
	if n < _text.length() or int(_age * 3.0) % 2 == 0:
		shown += "_"
	var base := H * 0.5 + FONT_SIZE * 0.36
	if L10n.is_rtl():
		# Right to left: the prompt on the right, drawn apart from the line (BiDi).
		var lead_w := font.get_string_size("<LAO", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		draw_string(font, Vector2(size.x - 20.0 - lead_w, base), "<LAO", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE,
			AiScreen.PHOSPHOR)
		draw_string(font, Vector2(14.0, base), shown, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 44.0 - lead_w, FONT_SIZE,
			AiScreen.PHOSPHOR)
	else:
		draw_string(font, Vector2(20, base), "LAO> " + shown, HORIZONTAL_ALIGNMENT_LEFT, size.x - 30.0, FONT_SIZE,
			AiScreen.PHOSPHOR)
