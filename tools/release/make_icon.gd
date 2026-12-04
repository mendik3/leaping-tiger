extends SceneTree
## Renders the app icon for the release builds (export_presets.cfg) from the
## logo emblem: the emblem on a rounded paper tile, 1024 px.
##   godot --headless --path . --script res://tools/release/make_icon.gd
## Writes assets/icons/app_icon.png. Run it again when the emblem changes.

const EMBLEM := "res://assets/icons/logo_emblem.svg"
const OUT := "res://assets/icons/app_icon.png"
const SIZE := 1024
const MARGIN := 100  ## macOS icons leave room round the tile
const RADIUS := 185.0
const PAPER_TOP := Color("f6ecd6")
const PAPER_BOTTOM := Color("e3d2ad")
const EDGE := Color("3a2a1e")
const EDGE_W := 10.0


func _init() -> void:
	var emblem := Image.new()
	var err := emblem.load_svg_from_buffer(FileAccess.get_file_as_bytes(EMBLEM), 2.0)  # 512 -> 1024
	if err != OK:
		printerr("make_icon: cannot read %s" % EMBLEM)
		quit(1)
		return
	var tile := SIZE - 2 * MARGIN
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			# Distance inside a rounded square (negative inside).
			var p := Vector2(x + 0.5 - SIZE / 2.0, y + 0.5 - SIZE / 2.0).abs() - Vector2(tile / 2.0 - RADIUS, tile / 2.0 - RADIUS)
			var d := Vector2(maxf(p.x, 0.0), maxf(p.y, 0.0)).length() + minf(maxf(p.x, p.y), 0.0) - RADIUS
			if d > 0.5:
				continue
			var c := PAPER_TOP.lerp(PAPER_BOTTOM, float(y - MARGIN) / tile)
			c = c.lerp(EDGE, clampf(d + EDGE_W + 0.5, 0.0, 1.0))
			c.a = clampf(0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, c)
	var inner := int(tile * 0.92)
	emblem.resize(inner, inner, Image.INTERPOLATE_LANCZOS)
	var at := Vector2i((SIZE - inner) / 2, (SIZE - inner) / 2)
	img.blend_rect(emblem, Rect2i(0, 0, inner, inner), at)
	img.save_png(OUT)
	print("make_icon: wrote %s" % OUT)
	quit(0)
