extends SceneTree
## Headless review stills, step 1 of 2: builds a Fighter in the game (code model
## "before", a Blender variant "after"), poses it and sets its face exactly as the
## game does, and exports each scene as glTF with a shots manifest. No window.
##   godot --headless --path . --script res://tools/review_export.gd -- <dir> <animal> [<variant>] [<other>,<other>]
## Step 2 renders the manifest in Blender, headless, and lays out the sheets:
##   blender -b --python art/blender/review_render.py -- <dir>/manifest.json
## (variant default "blender"; others: the two fighters beside it in the match view,
## default panda,tiger.)

const EXPRESSIONS: Array[String] = ["neutral", "blink", "focused", "pained", "dizzy", "joy", "smug"]
const POSES := [["idle", Fighter.State.NORMAL, 0.0, 0.0, -1.0], ["charging", Fighter.State.CHARGING, 0.5, 0.9, -1.0],
	["swing", Fighter.State.SWING, 0.12, 0.8, -1.0], ["victory 0.9 s", Fighter.State.NORMAL, 0.0, 0.0, 0.9],
	["victory 2.0 s", Fighter.State.NORMAL, 0.0, 0.0, 2.0], ["victory 3.0 s", Fighter.State.NORMAL, 0.0, 0.0, 3.0]]

var _dir := ""
var _animal := "rabbit"
var _variant := "blender"
var _others: Array[String] = ["panda", "tiger"]
var _client: Node
var _shots: Array = []  ## {glb, png, from, at, fov, size, label, sheet}
var _n := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	_dir = a[0]
	if a.size() > 1:
		_animal = a[1]
	if a.size() > 2:
		_variant = a[2]
	if a.size() > 3:
		_others.assign(a[3].split(","))
	DirAccess.make_dir_recursive_absolute(_dir + "/glb")
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	var title := String(Rules.animal(_animal).get("title", _animal))
	for after: bool in [false, true]:
		var tag := "after" if after else "before"
		# Whole, three-quarter on (before/after sheet), and the turntable (after; front for before).
		var v := _build(_animal, after, Vector3.ZERO)
		var top := float(v.get_meta("head_top", 2.0))
		var mid := Vector3(0, top * 0.5, 0)
		var d := top * 2.9 + 1.2
		var glb := _export([v], "%s_rest" % tag)
		var turns := [["front", 0.0, 8.0], ["3/4", 40.0, 14.0], ["side", 90.0, 8.0], ["back", 180.0, 12.0], ["top", 0.0, 70.0]]
		for t: Array in turns:
			if not after and t[0] != "3/4":
				continue
			var yaw := deg_to_rad(float(t[1]))
			var pitch := deg_to_rad(float(t[2]))
			var from := mid + Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * d
			if after:
				_shot(glb, "turntable", "after: %s" % t[0], from, mid, 30.0)
			if t[0] == "3/4":
				_shot(glb, "before_after", "%s %s" % [title, tag], from, mid, 30.0)
		var eye := _eye_point(v, top)
		var close := Vector3(0, top * 0.05, -(top * 0.55 + 0.6))
		_shot(glb, "before_after", "%s: face" % tag, eye + close, eye, 30.0)
		v.free()
		# Each expression, framed on the face.
		for e: String in EXPRESSIONS:
			var fv := _build(_animal, after, Vector3.ZERO)
			(fv.get_meta("face") as Object).call("preview", fv, e)
			var eg := _export([fv], "%s_face_%s" % [tag, e])
			_shot(eg, "faces_" + tag, "%s: %s" % [tag, e], eye + close, eye, 30.0)
			fv.free()
		# Key poses, three-quarter on.
		for p: Array in POSES:
			var pv := _build(_animal, after, Vector3.ZERO, int(p[1]), float(p[2]), float(p[3]), float(p[4]))
			var pg := _export([pv], "%s_pose_%s" % [tag, String(p[0]).replace(" ", "_").replace(".", "")])
			var pm := Vector3(0, top * 0.5, 0)
			var from := pm + Vector3(sin(0.6), 0.0, -cos(0.6)) * (top * 2.2 + 1.9) + Vector3(0, top * 0.35, 0)
			_shot(pg, "poses_" + tag, "%s: %s" % [tag, p[0]], from, pm, 30.0)
			pv.free()
		# The match camera, at its real place, with two others beside.
		var line: Array[String] = [_others[0], _animal, _others[1]]
		var views: Array = []
		for i in 3:
			views.append(_build(line[i], after and line[i] == _animal, Vector3((i - 1) * 2.4, 0, 0.6),
				Fighter.State.NORMAL, 0.0, 0.0, -1.0, Vector2(0.35 * (1 - i), 1).normalized()))
		var mg := _export(views, "%s_match" % tag)
		_shot(mg, "match", "%s: match camera" % tag, Vector3(0, 17, 13), Vector3(0, 0, 0.5), 50.0, Vector2i(1280, 720))
		_shot(mg, "match", "%s: 3.5x crop" % tag, Vector3(0, 17, 13), Vector3(0, 0, 0.5), 14.0, Vector2i(1280, 720))
		for w: Node in views:
			w.free()
	var f := FileAccess.open(_dir + "/manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"animal": _animal, "title": title, "dir": _dir, "shots": _shots}, " "))
	f.close()
	print("review_export: %d scenes, %d shots -> %s/manifest.json" % [_n, _shots.size(), _dir])
	_client.free()
	quit()


## A posed fighter: facing (x, z) on the floor (default: its front toward -Z,
## the way the Blender renders' yaw 0 looks at it).
func _build(animal: String, after: bool, pos: Vector3, state := Fighter.State.NORMAL, st := 0.0, charge := 0.0,
		victory := -1.0, facing := Vector2(0, -1)) -> Node3D:
	_client.set("opts", {"model-variant": "%s:%s" % [animal, _variant if after else "code"]})
	var v: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	root.add_child(v)
	_client.set("_anim_still", true)
	_client.set("_anim_dt", 1.0 / 60.0)
	_client.call("_pose", v, pos, facing, state, st, charge, 0.2, animal, 0.0, false, Vector3.ZERO, victory)
	return v


func _eye_point(v: Node3D, top: float) -> Vector3:
	var eyes: Array = (v.get_meta("face_rig", {}) as Dictionary).get("eyes", [])
	if eyes.is_empty():
		return Vector3(0, top * 0.78, 0)
	var p := Vector3.ZERO
	for e: Dictionary in eyes:
		p += ((e["pivot"] as Node3D).global_transform.origin)
	return p / eyes.size() + Vector3(0, -0.05, 0)


## Writes what is shown of the views as one scene file for review_render.py and
## returns its path: every visible mesh surface in world space (vertices, normals,
## vertex colours, triangles) with its material's colour. (Not glTF: its nodes hold
## only translation, rotation and scale, so face parts scaled unevenly under a
## turned eye pivot come out warped, and Godot's glTF writer mixed up some of the
## face's merged meshes.)
func _export(views: Array, name: String) -> String:
	var meshes: Array = []
	var bin := FileAccess.open("%s/glb/%s.bin" % [_dir, name], FileAccess.WRITE)
	for v: Node3D in views:
		_dump(v, meshes, bin)
	bin.close()
	var path := "%s/glb/%s.json" % [_dir, name]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"bin": "%s.bin" % name, "meshes": meshes}))
	f.close()
	_n += 1
	return path


## Appends a block of the binary file; returns [offset, bytes].
func _put(bin: FileAccess, data: PackedByteArray) -> Array:
	var at := bin.get_position()
	bin.store_buffer(data)
	return [at, data.size()]


func _dump(n: Node, out: Array, bin: FileAccess) -> void:
	if n is Node3D and not (n as Node3D).visible:
		return  # the face's other shapes, unopened canopies, dizzy stars
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var xf := mi.global_transform
		var nxf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var flip := xf.basis.determinant() < 0.0
		for i in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(i)
			var vs: PackedVector3Array = xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var e := {"name": String(mi.name), "count": vs.size(), "v": _put(bin, vs.to_byte_array())}
			if arr[Mesh.ARRAY_NORMAL] != null:
				e["n"] = _put(bin, (nxf * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)).to_byte_array())
			if arr[Mesh.ARRAY_COLOR] != null:
				e["ao"] = _put(bin, (arr[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array())
			var ix := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				ix = arr[Mesh.ARRAY_INDEX]
			else:
				ix.resize(vs.size())
				for k in vs.size():
					ix[k] = k
			e["i"] = _put(bin, ix.to_byte_array())
			e["flip"] = flip
			var m: Material = mi.material_override
			if m == null:
				m = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			var col := Color(0.8, 0.8, 0.8)
			if m is BaseMaterial3D:
				var bm := m as BaseMaterial3D
				col = bm.albedo_color
				e["vc"] = bm.vertex_color_use_as_albedo
				e["unshaded"] = bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			e["color"] = [col.r, col.g, col.b, col.a]
			out.append(e)
	for c in n.get_children():
		_dump(c, out, bin)


func _shot(glb: String, sheet: String, label: String, from: Vector3, at: Vector3, fov: float,
		size := Vector2i(880, 880)) -> void:
	_shots.append({"glb": glb, "sheet": sheet, "label": label, "from": [from.x, from.y, from.z],
		"at": [at.x, at.y, at.z], "fov": fov, "size": [size.x, size.y],
		"png": "%s/shots/%03d.png" % [_dir, _shots.size()]})
