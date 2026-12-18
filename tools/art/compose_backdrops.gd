extends SceneTree
## Step 2 of the painted Arena backdrops, after tools/art/make_images.py
## (its BACKDROPS jobs): from the cached panoramas in tools/art/images/ it
## writes the copies the game loads, with no network and no key:
##   assets/art/backdrops/<arena>/sky.webp     the sky, its ends blended so it wraps
##   assets/art/backdrops/<arena>/<layer>.webp a layer painted on white paper, the
##                                            paper keyed out to transparency (ink
##                                            thinning into mist), its ends blended
## Headless:
##   godot --headless --path . --script res://tools/art/compose_backdrops.gd

const IMAGES := "res://tools/art/images/"
const OUT := "res://assets/art/backdrops/%s/"
const WIDTH := 2048
const QUALITY := 0.86
## Share of the width blended across the wrap seam.
const SEAM := 0.08
## Paper this bright (its darkest channel) or brighter is fully transparent.
const PAPER := 0.95
## Each backdrop: [manifest name, arena, file, keyed off white paper?].
const LAYERS := [
	["backdrop_junk_deck_sky", "junk_deck", "sky", false],
	["backdrop_junk_deck_peaks", "junk_deck", "peaks", true],
	["backdrop_junk_deck_stacks", "junk_deck", "stacks", true],
]


func _init() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IMAGES + "manifest.json"))
	for l: Array in LAYERS:
		var name := String(l[0])
		if not manifest.has(name):
			push_error("%s is not in the manifest: run tools/art/make_images.py %s" % [name, name])
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(IMAGES + String((manifest[name] as Dictionary)["file"])))
		img.convert(Image.FORMAT_RGBA8)
		img = _wrap(img)
		img.resize(WIDTH, int(round(float(img.get_height()) * WIDTH / img.get_width())), Image.INTERPOLATE_LANCZOS)
		if bool(l[3]):
			_key_paper(img)
			img.fix_alpha_edges()
		var dir := OUT % String(l[1])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var path := ProjectSettings.globalize_path(dir + String(l[2]) + ".webp")
		img.save_webp(path, true, QUALITY)
		print("wrote ", path, " ", img.get_size())
	quit()


## Cuts the last SEAM of the width off and blends it into the first, so the
## right edge runs on into the left one.
func _wrap(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var n := int(w * SEAM)
	var out := Image.create(w - n, h, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, w - n, h), Vector2i.ZERO)
	for x in n:
		var t := float(x) / float(n)
		t = t * t * (3.0 - 2.0 * t)
		for y in h:
			out.set_pixel(x, y, img.get_pixel(w - n + x, y).lerp(img.get_pixel(x, y), t))
	return out


## White paper to transparency: what is left is the ink that would darken the
## paper, so a pale wash becomes a faint, transparent one.
func _key_paper(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var a := clampf((PAPER - minf(c.r, minf(c.g, c.b))) / PAPER, 0.0, 1.0)
			if a < 0.004:
				img.set_pixel(x, y, Color(0.5, 0.5, 0.5, 0.0))
				continue
			var ink := Color((c.r - (1.0 - a)) / a, (c.g - (1.0 - a)) / a, (c.b - (1.0 - a)) / a, a)
			img.set_pixel(x, y, Color(clampf(ink.r, 0.0, 1.0), clampf(ink.g, 0.0, 1.0), clampf(ink.b, 0.0, 1.0), a))
