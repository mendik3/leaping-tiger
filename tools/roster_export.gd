extends "res://tools/review_export.gd"
## Headless roster review stills, step 1 of 2: every Fighter's code model ("before")
## and Blender model ("after") built and posed exactly as the game does, exported
## with a shots manifest that lays out its own sheets. No window.
##   godot --headless --path . --script res://tools/roster_export.gd -- <dir> [<animal>,...]
## Step 2 (renders and sheets, headless):
##   blender -b --python art/blender/review_render.py -- <dir>/manifest.json

const KEY_POSES := [["idle", Fighter.State.NORMAL, 0.0, 0.0, -1.0], ["swing", Fighter.State.SWING, 0.12, 0.8, -1.0],
	["victory", Fighter.State.NORMAL, 0.0, 0.0, 2.0]]
const MATCHES := [["panda", "tiger", "rabbit", "duck"], ["bear", "monkey", "mouse", "crane"],
	["rhino", "elephant", "kangaroo", "frog"]]


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	_dir = a[0]
	var animals: Array = Rules.ANIMALS.keys()
	if a.size() > 1:
		animals = Array(a[1].split(","))
	_variant = "blender"
	DirAccess.make_dir_recursive_absolute(_dir + "/glb")
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	for animal: String in animals:
		var title := Rules.title_of(animal)
		for after: bool in [false, true]:
			var tag := "Blender" if after else "code"
			var v := _build(animal, after, Vector3.ZERO)
			var top := float(v.get_meta("head_top", 2.0))
			var mid := Vector3(0, top * 0.5, 0)
			var d := top * 2.9 + 1.2
			var glb := _export([v], "%s_%s_rest" % [animal, tag])
			_shot(glb, "ba_" + animal, "%s: %s, 3/4" % [title, tag], _orbit(mid, d, 40.0, 14.0), mid, 30.0, Vector2i(640, 640))
			if after:
				_shot(glb, "ba_" + animal, "%s: %s, back" % [title, tag], _orbit(mid, d, 180.0, 12.0), mid, 30.0, Vector2i(640, 640))
				_shot(glb, "top", "%s: from above" % title, _orbit(mid, d, 0.0, 70.0), mid, 30.0, Vector2i(560, 560))
				var eye := _eye_point(v, top)
				var close := Vector3(0, top * 0.05, -(top * 0.55 + 0.6))
				_shot(glb, "faces", "%s: face" % title, eye + close, eye, 30.0, Vector2i(560, 560))
			else:
				_shot(glb, "ba_" + animal, "%s: %s, back" % [title, tag], _orbit(mid, d, 180.0, 12.0), mid, 30.0, Vector2i(640, 640))
			v.free()
		for p: Array in KEY_POSES:
			var pv := _build(animal, true, Vector3.ZERO, int(p[1]), float(p[2]), float(p[3]), float(p[4]))
			var top := float(pv.get_meta("head_top", 2.0))
			var pg := _export([pv], "%s_pose_%s" % [animal, p[0]])
			var pm := Vector3(0, top * 0.5, 0)
			var from := pm + Vector3(sin(0.6), 0.0, -cos(0.6)) * (top * 2.2 + 1.9) + Vector3(0, top * 0.35, 0)
			_shot(pg, "poses", "%s: %s" % [title, p[0]], from, pm, 32.0, Vector2i(480, 480))
			pv.free()
	for after: bool in [false, true]:
		for i in MATCHES.size():
			var line: Array = MATCHES[i]
			if not line.all(func(x: String) -> bool: return animals.has(x)):
				continue
			var views: Array = []
			for k in 4:
				var at := Vector3((k - 1.5) * 2.5, 0, 0.6 + (0.6 if k % 2 == 0 else -0.6))
				views.append(_build(String(line[k]), after, at, Fighter.State.NORMAL, 0.0, 0.0, -1.0,
					Vector2(0.3 * (1.5 - k), 1).normalized()))
			var tag := "Blender" if after else "code"
			var mg := _export(views, "match_%d_%s" % [i, tag])
			var names := ", ".join(line.map(func(x: String) -> String: return Rules.title_of(x)))
			_shot(mg, "match_" + tag, "%s: match camera (%s)" % [tag, names], Vector3(0, 17, 13), Vector3(0, 0, 0.5), 50.0,
				Vector2i(1280, 720))
			_shot(mg, "match_" + tag, "%s: 3x crop" % tag, Vector3(0, 17, 13), Vector3(0, 0, 0.5), 17.0, Vector2i(1280, 720))
			for w: Node in views:
				w.free()
	var sheets: Array = []
	for animal: String in animals:
		sheets.append({"name": "fighter_" + animal, "title": "%s (%s): before and after" % [Rules.title_of(animal), animal],
			"cols": 4, "cell": [420, 440], "from": ["ba_" + animal]})
	sheets.append({"name": "faces", "title": "Every Fighter's face (FighterFace on the Blender heads)", "cols": 6,
		"cell": [340, 360], "from": ["faces"]})
	sheets.append({"name": "from_above", "title": "Every Fighter from above (silhouettes for the match camera)", "cols": 6,
		"cell": [340, 360], "from": ["top"]})
	sheets.append({"name": "poses", "title": "Key poses: idle, swing, victory (the game's own animation)", "cols": 6,
		"cell": [320, 340], "from": ["poses"]})
	sheets.append({"name": "match_before", "title": "Four Fighters at the match camera: before (code models)", "cols": 2,
		"cell": [700, 400], "from": ["match_code"]})
	sheets.append({"name": "match_after", "title": "Four Fighters at the match camera: after (Blender models)", "cols": 2,
		"cell": [700, 400], "from": ["match_Blender"]})
	var f := FileAccess.open(_dir + "/manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"animal": "roster", "title": "Leaping Tiger roster: Blender Fighters", "dir": _dir,
		"shots": _shots, "sheets": sheets, "index": false}, " "))
	f.close()
	print("roster_export: %d scenes, %d shots -> %s/manifest.json" % [_n, _shots.size(), _dir])
	_client.free()
	quit()


func _orbit(mid: Vector3, d: float, yaw_deg: float, pitch_deg: float) -> Vector3:
	var yaw := deg_to_rad(yaw_deg)
	var pitch := deg_to_rad(pitch_deg)
	return mid + Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * d
