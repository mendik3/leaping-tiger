class_name FitButton
extends Button
## A button whose words always show in full in whatever width its row leaves
## it, without ever asking for more: the lettering shrinks to fit one line, and
## words too long for that go on two. For the Room's Start button. Client only,
## look only. Set `words`, not `text`.

const SMALLEST_ONE_LINE := 18  ## smaller than this, two lines read better
const SMALLEST := 14

## What the button says, on one line.
var words := "":
	set(v):
		if v == words:
			return
		words = v
		fit()

var _largest := 26


func _init(largest: int = 26) -> void:
	_largest = largest
	clip_text = true  # the words must not widen the row; fit() keeps them whole
	resized.connect(fit)


## Lays the words out again for the button's width.
func fit() -> void:
	var room := text_room()
	if room <= 0.0 or words == "":
		text = words
		return
	var font := get_theme_font("font")
	var px := UiStyle.fit_size(font, words, _largest, room, SMALLEST_ONE_LINE)
	var out := words
	if _width(font, words, px) > room:
		out = _two_lines(font)
		px = _largest
		while px > SMALLEST and (_width(font, out, px) > room or _height(font, out, px) > _height_room()):
			px -= 1
	add_theme_font_size_override("font_size", px)
	text = out


## The width the words may take: inside the side margins.
func text_room() -> float:
	return size.x - get_theme_stylebox("normal").get_minimum_size().x


## The height they may take: the button never grows past its set height.
func _height_room() -> float:
	return custom_minimum_size.y - get_theme_stylebox("normal").get_minimum_size().y


## Whether every word shows: no line is wider than the button's inside.
func fits() -> bool:
	return _width(get_theme_font("font"), text, get_theme_font_size("font_size")) <= text_room()


static func _width(font: Font, lines: String, px: int) -> float:
	var w := 0.0
	for line: String in lines.split("\n"):
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return w


## Shaped, not the font's own line height: the ▶ comes from a taller fallback font.
static func _height(font: Font, lines: String, px: int) -> float:
	return font.get_multiline_string_size(lines, HORIZONTAL_ALIGNMENT_LEFT, -1, px).y


## The words broken at the space that leaves the shortest longer line.
func _two_lines(font: Font) -> String:
	var best := words
	var best_w := INF
	for i in words.length():
		if words[i] != " ":
			continue
		var out := words.left(i).strip_edges() + "\n" + words.substr(i + 1).strip_edges()
		var w := _width(font, out, _largest)
		if w < best_w:
			best_w = w
			best = out
	return best
