extends SceneTree
## Step 2 of the AI art (ADR 0018), after tools/art/make_images.py: from the cached
## images in tools/art/images/ it writes, with no network and no key:
##   assets/art/portraits/<animal>.jpg  each Fighter's portrait for the fighter select
##   assets/art/arenas/<id>.jpg         each Arena's splash for the Arena pick
##   tools/art/promo/                   the itch.io cover, the capsule and the key art,
##                                      with the game's logo (assets/icons/logo.svg) put on
##                                      here, since the model is asked for no text
##   tools/art/review/contact_sheet.jpg every portrait and splash beside its reference
## Headless:
##   godot --headless --path . --script res://tools/art/compose.gd

const IMAGES := "res://tools/art/images/"
const REFS := "res://tools/art/reference/"
const PORTRAITS := "res://assets/art/portraits/"
const SPLASHES := "res://assets/art/arenas/"
const PROMO := "res://tools/art/promo/"
const LOGO := "res://assets/icons/logo.svg"
const PORTRAIT_SIDE := 256
const SPLASH_SIZE := Vector2i(480, 270)
const QUALITY := 0.88
## Each promo image: [source, output, size, logo width as a share of the image's,
## logo centre as a share of the image (x, y)]; a logo width of 0 means no logo.
const PROMOS := [
	["promo_key_art", "key_art_clean.jpg", Vector2i(1920, 1080), 0.0, Vector2.ZERO],
	["promo_key_art", "key_art.jpg", Vector2i(1920, 1080), 0.27, Vector2(0.165, 0.19)],
	["promo_cover", "itch_cover.jpg", Vector2i(630, 500), 0.56, Vector2(0.5, 0.2)],
	["promo_capsule", "capsule.jpg", Vector2i(616, 353), 0.44, Vector2(0.25, 0.42)],
	["promo_capsule", "capsule_clean.jpg", Vector2i(1920, 1080), 0.0, Vector2.ZERO],
]


func _init() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IMAGES + "manifest.json"))
	for dir: String in [PORTRAITS, SPLASHES, PROMO]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var pairs: Array = []  ## [reference, image] for the contact sheet
	for animal: String in Rules.ANIMALS:
		var img := _source(manifest, "portrait_" + animal)
		if img == null:
			continue
		var ref := _load(REFS + "fighter_%s.jpg" % animal)
		if ref != null:
			pairs.append([ref, img.duplicate()])
		img.resize(PORTRAIT_SIDE, PORTRAIT_SIDE, Image.INTERPOLATE_LANCZOS)
		_save(img, PORTRAITS + animal + ".jpg")
	for id: String in Rules.ARENAS:
		var img := _source(manifest, "arena_" + id)
		if img == null:
			continue
		var ref := _load(REFS + "arena_%s.jpg" % id)
		if ref != null:
			pairs.append([ref, img.duplicate()])
		_save(_cover(img, SPLASH_SIZE), SPLASHES + id + ".jpg")
	var logo := _logo()
	for p: Array in PROMOS:
		var img := _source(manifest, String(p[0]))
		if img == null:
			continue
		var out := _cover(img, p[2] as Vector2i)
		if float(p[3]) > 0.0 and logo != null:
			_stamp(out, logo, float(p[3]), p[4] as Vector2)
		_save(out, PROMO + String(p[1]))
	_save(_sheet(pairs), "res://tools/art/review/contact_sheet.jpg")
	quit()


## The cached image for a manifest entry, or null (with an error) if it is missing.
func _source(manifest: Dictionary, name: String) -> Image:
	if not manifest.has(name):
		push_error("%s is not in the manifest: run tools/art/make_images.py" % name)
		return null
	return _load(IMAGES + String((manifest[name] as Dictionary)["file"]))


func _load(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, path: String) -> void:
	var rgb := img.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	rgb.save_jpg(ProjectSettings.globalize_path(path), QUALITY)
	print("wrote ", path)


## The image scaled to fill size, cut to its centre.
func _cover(img: Image, size: Vector2i) -> Image:
	var k := maxf(float(size.x) / img.get_width(), float(size.y) / img.get_height())
	var scaled := img.duplicate() as Image
	scaled.resize(ceili(img.get_width() * k), ceili(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	var at := (Vector2i(scaled.get_width(), scaled.get_height()) - size) / 2
	return scaled.get_region(Rect2i(at, size))


## The logo, rasterised large from its SVG (it draws its title as brush strokes,
## so no font is needed).
func _logo() -> Image:
	var img := Image.new()
	if img.load_svg_from_string(FileAccess.get_file_as_string(LOGO), 2.0) != OK:
		push_error("could not load " + LOGO)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _stamp(onto: Image, logo: Image, width_share: float, centre: Vector2) -> void:
	var w := int(onto.get_width() * width_share)
	var h := int(logo.get_height() * float(w) / logo.get_width())
	var l := logo.duplicate() as Image
	l.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var at := Vector2i(int(onto.get_width() * centre.x) - w / 2, int(onto.get_height() * centre.y) - h / 2)
	onto.blend_rect(l, Rect2i(Vector2i.ZERO, l.get_size()), at)


## Rows of [reference | image] pairs, each cell 320 high.
func _sheet(pairs: Array) -> Image:
	const H := 320
	const GAP := 12
	const COLS := 2
	var cell_w := 0
	for pair: Array in pairs:
		var w := 0
		for img: Image in pair:
			w += int(img.get_width() * float(H) / img.get_height()) + GAP
		cell_w = maxi(cell_w, w)
	var rows := ceili(pairs.size() / float(COLS))
	var sheet := Image.create(cell_w * COLS + GAP, rows * (H + GAP) + GAP, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("f6ebd2"))
	for i in pairs.size():
		var x := GAP + (i % COLS) * cell_w
		var y := GAP + (i / COLS) * (H + GAP)
		for img: Image in pairs[i]:
			var s := img.duplicate() as Image
			s.resize(int(img.get_width() * float(H) / img.get_height()), H, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(s, Rect2i(Vector2i.ZERO, s.get_size()), Vector2i(x, y))
			x += s.get_width() + GAP
	return sheet
