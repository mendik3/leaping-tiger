extends SceneTree
## Renders the fighter select's icons (assets/icons/spirits/ and
## assets/icons/signatures/, written by tools/icons/make_spirits.py) on the
## card's paper colour, to check them by eye: one large PNG per animal, a sheet
## of all twelve large, a sheet at the size the cards show them, and the
## Signature badges at tray and card size. Works headless:
##   godot --headless --path . --script res://tools/spirit_preview.gd -- <out dir>

const ANIMALS: PackedStringArray = ["panda", "bear", "rhino", "elephant", "tiger", "monkey",
	"crane", "kangaroo", "rabbit", "mouse", "frog", "duck"]
const PAPER := Color("f7ecd2")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(out)
	var big_sheet := _sheet(4, 3, 512)
	var small_sheet := _sheet(6, 2, 116)
	var sig_sheet := _sheet(6, 2, 100)
	var sig_small := _sheet(6, 2, 50)
	for i in ANIMALS.size():
		var a := ANIMALS[i]
		var art := FileAccess.get_file_as_string("res://assets/icons/spirits/%s.svg" % a)
		var sig := FileAccess.get_file_as_string("res://assets/icons/signatures/%s.svg" % a)
		if art == "" or sig == "":
			push_error("missing icon: %s" % a)
			continue
		var big := _render(art, 2.0)
		big.save_png("%s/spirit_%s.png" % [out, a])
		_put(big_sheet, big, i, 4, 512, 0)
		_put(small_sheet, _render(art, 104.0 / 256.0), i, 6, 116, 6)
		_put(sig_sheet, _render(sig, 90.0 / 128.0), i, 6, 100, 5)
		_put(sig_small, _render(sig, 40.0 / 128.0), i, 6, 50, 5)
	big_sheet.save_png("%s/spirits_sheet.png" % out)
	small_sheet.save_png("%s/spirits_small.png" % out)
	sig_sheet.save_png("%s/signatures_tray.png" % out)
	sig_small.save_png("%s/signatures_card.png" % out)
	print("icons rendered to %s" % out)
	quit()


func _sheet(cols: int, rows: int, cell: int) -> Image:
	var img := Image.create_empty(cell * cols, cell * rows, false, Image.FORMAT_RGBA8)
	img.fill(PAPER)
	return img


func _put(sheet: Image, img: Image, i: int, cols: int, cell: int, pad: int) -> void:
	sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(cell * (i % cols) + pad, cell * (i / cols) + pad))


func _render(svg: String, scale: float) -> Image:
	var img := Image.new()
	if img.load_svg_from_string(svg, scale) != OK:
		push_error("svg failed to render")
	return img
