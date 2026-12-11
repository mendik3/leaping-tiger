extends SceneTree
## The contact sheet of a concept set (tools/art/make_concepts.py, ADR 0018): every
## option in art/concepts/<slug>/ side by side, two to a row, each numbered in a red
## badge (digits drawn as segments, so no font is needed), saved as
## art/concepts/<slug>/contact_sheet.jpg. Headless, no network:
##   godot --headless --path . --script res://tools/art/concept_sheet.gd -- art/concepts/<slug>

const CELL_W := 960
const GAP := 16
const COLS := 2
const QUALITY := 0.88
const PAPER := Color("f6ebd2")
const BADGE := Color("c8322a")
const INK := Color("fffaf0")
const BADGE_SIDE := 84
## Which of a digit's seven segments are lit: top, top right, bottom right, bottom,
## bottom left, top left, middle.
const SEGMENTS := [
	[1, 1, 1, 1, 1, 1, 0], [0, 1, 1, 0, 0, 0, 0], [1, 1, 0, 1, 1, 0, 1], [1, 1, 1, 1, 0, 0, 1],
	[0, 1, 1, 0, 0, 1, 1], [1, 0, 1, 1, 0, 1, 1], [1, 0, 1, 1, 1, 1, 1], [1, 1, 1, 0, 0, 0, 0],
	[1, 1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 0, 1, 1],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- art/concepts/<slug>")
		quit(1)
		return
	var dir := "res://" + args[0].trim_suffix("/") + "/"
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "manifest.json"))
	if not manifest is Dictionary:
		push_error("no manifest.json in " + dir + ": run tools/art/make_concepts.py")
		quit(1)
		return
	var options: Dictionary = (manifest as Dictionary).get("options", {})
	var cells: Array[Image] = []
	var numbers: Array[int] = []
	for num: String in options:
		var img := Image.load_from_file(ProjectSettings.globalize_path(dir + String((options[num] as Dictionary)["file"])))
		if img == null:
			push_error("option %s is missing" % num)
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(CELL_W, int(img.get_height() * float(CELL_W) / img.get_width()), Image.INTERPOLATE_LANCZOS)
		cells.append(img)
		numbers.append(int(num))
	if cells.is_empty():
		quit(1)
		return
	var cell_h := 0
	for img: Image in cells:
		cell_h = maxi(cell_h, img.get_height())
	var rows := ceili(cells.size() / float(COLS))
	var cols := mini(COLS, cells.size())
	var sheet := Image.create(cols * (CELL_W + GAP) + GAP, rows * (cell_h + GAP) + GAP, false, Image.FORMAT_RGBA8)
	sheet.fill(PAPER)
	for i in cells.size():
		var at := Vector2i(GAP + (i % COLS) * (CELL_W + GAP), GAP + (i / COLS) * (cell_h + GAP))
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, cells[i].get_size()), at)
		_badge(sheet, at + Vector2i(GAP, GAP), numbers[i])
	var out := dir + "contact_sheet.jpg"
	var rgb := sheet.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	rgb.save_jpg(ProjectSettings.globalize_path(out), QUALITY)
	print("wrote ", out)
	quit()


## A red square with the option's number in it.
func _badge(onto: Image, at: Vector2i, number: int) -> void:
	var digits := str(number)
	var w := BADGE_SIDE + (digits.length() - 1) * BADGE_SIDE / 2
	onto.fill_rect(Rect2i(at, Vector2i(w, BADGE_SIDE)), BADGE)
	var dw := 30
	var dh := 54
	var x := at.x + (w - digits.length() * (dw + 10) + 10) / 2
	for c: String in digits:
		_digit(onto, Vector2i(x, at.y + (BADGE_SIDE - dh) / 2), int(c), dw, dh)
		x += dw + 10


func _digit(onto: Image, at: Vector2i, d: int, w: int, h: int) -> void:
	const T := 8
	var half := h / 2
	var bars := [
		Rect2i(at.x, at.y, w, T),
		Rect2i(at.x + w - T, at.y, T, half),
		Rect2i(at.x + w - T, at.y + half, T, h - half),
		Rect2i(at.x, at.y + h - T, w, T),
		Rect2i(at.x, at.y + half, T, h - half),
		Rect2i(at.x, at.y, T, half),
		Rect2i(at.x, at.y + half - T / 2, w, T),
	]
	var lit: Array = SEGMENTS[d]
	for s in 7:
		if int(lit[s]) == 1:
			onto.fill_rect(bars[s] as Rect2i, INK)
