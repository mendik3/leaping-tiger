extends SceneTree
## Headless review stills, part 1 (no window): builds a Fighter the way the game does
## (code model or a Blender variant, with FighterFace, FighterAnim, ShowcasePose), poses it
## and writes each pose as a .glb, plus shots.json saying how to frame it. Part 2,
## art/blender/render_engine.py, renders them in Blender as engine_<tag>_<shot>.png,
## the names art/blender/make_review.py lays out.
##   godot --headless --path . -s res://tools/model_export.gd -- <dir> <animal> <variants> [others]
## variants: comma list, "" (or "code") the code model, e.g. ",blender". others: the two
## fighters beside it in the match view (default panda,rabbit).

const FACES := ["neutral", "joy", "smug", "focused", "pained", "dizzy", "blink"]
const POSES := [["idle_select", "idle", 1.2], ["select_flourish", "idle", 2.1], ["charge", "charge", 0.0],
	["swing", "swing", 0.12], ["parry", "parry", 0.05], ["victory_a", "victory", 0.6], ["victory_b", "victory", 1.6],
	["victory_c", "victory", 3.0]]

var _client: Node
var _dir: String
var _animal: String
var _shots: Array = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_dir = a[0]
	_animal = a[1]
	var variants := a[2].split(",") if a.size() > 2 else PackedStringArray(["", "blender"])
	var others := (a[3] if a.size() > 3 else "panda,rabbit").split(",")
	DirAccess.make_dir_recursive_absolute(_dir)
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	_client.set("_anim_still", true)
	_client.set("_anim_dt", 1.0 / 60.0)
	for v in variants:
		var variant := "" if v == "code" else v
		var tag := "code" if variant == "" else variant
		_rest(variant, tag)
		for e: String in FACES:
			_face(variant, tag, e)
		for p: Array in POSES:
			_pose(variant, tag, String(p[0]), String(p[1]), float(p[2]))
		_match(variant, tag, others)
	var f := FileAccess.open(_dir + "/shots.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_shots, " "))
	f.close()
	print("model_export: %d shots in %s" % [_shots.size(), _dir])
	quit()


func _model(variant: String, animal := "") -> Node3D:
	var a := _animal if animal == "" else animal
	_client.set("opts", {"model-variant": "%s:%s" % [a, variant if variant != "" else "code"]})
	var v: Node3D = _client.call("build_fighter_model", a, Color("e8574b"))
	root.add_child(v)
	return v


func _stand(v: Node3D, animal := "", pos := Vector3.ZERO, t := -1.0) -> void:
	_client.call("_pose", v, pos, Vector2(0, -1), Fighter.State.NORMAL, 0.0, 0.0, 0.0,
		_animal if animal == "" else animal, 0.0, false, Vector3.ZERO, t)


func _eyes(v: Node3D) -> Vector3:
	var eyes: Array = (v.get_meta("face_rig", {}) as Dictionary).get("eyes", [])
	if eyes.is_empty():
		return Vector3(0, float(v.get_meta("head_top", 2.0)) * 0.8, 0)
	var p := Vector3.ZERO
	for e: Dictionary in eyes:
		p += _world(e["pivot"] as Node3D, v).origin
	return p / eyes.size()


## n's transform in v's parent frame (walked by hand: global_* needs the node inside a tree).
func _world(n: Node3D, v: Node3D) -> Transform3D:
	var t := n.transform
	var at := n.get_parent()
	while at != null and at != v.get_parent():
		t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


## Writes the model (visible parts only) as <tag>_<shot>.glb with the cameras to render it from.
func _save(v: Node3D, tag: String, name: String, cams: Array) -> void:
	_prune(v)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(v, state)
	var file := "%s_%s.glb" % [tag, name]
	doc.write_to_filesystem(state, _dir + "/" + file)
	_shots.append({"glb": file, "cams": cams})
	v.free()


func _prune(n: Node) -> void:
	for c in n.get_children():
		if c is Node3D and not (c as Node3D).visible:
			c.free()
		else:
			_prune(c)


func _cam(png: String, target: Vector3, yaw: float, pitch: float, dist: float, lens := 60.0) -> Dictionary:
	return {"png": png, "target": [target.x, target.y, target.z], "yaw": yaw, "pitch": pitch, "dist": dist, "lens": lens}


func _rest(variant: String, tag: String) -> void:
	var v := _model(variant)
	_stand(v)
	var top := float(v.get_meta("head_top", 2.0))
	var mid := Vector3(0, top * 0.5, 0)
	var d := top * 2.3 + 1.0
	var cams := []
	for s: Array in [["front", 0.0, 8.0], ["34", 40.0, 15.0], ["side", 90.0, 8.0], ["back", 180.0, 12.0], ["top", 0.0, 62.0]]:
		cams.append(_cam("engine_%s_%s" % [tag, s[0]], mid, s[1], s[2], d))
	_save(v, tag, "rest", cams)


func _face(variant: String, tag: String, expr: String) -> void:
	var v := _model(variant)
	_stand(v)
	(v.get_meta("face") as Object).call("preview", v, expr)
	var at := _eyes(v) + Vector3(0, -0.12, 0)
	_save(v, tag, "face_" + expr, [_cam("engine_%s_face_%s" % [tag, expr], at, 12.0, 6.0, 2.6, 60.0)])


func _pose(variant: String, tag: String, name: String, kind: String, t: float) -> void:
	var v := _model(variant)
	var facing := Vector2(0, -1)
	match kind:
		"idle":
			FighterAnim.reset(v)
			ShowcasePose.idle(v, _animal, t)
			var face := FighterFace.of(v)
			if face != null:
				face.hold(v, ShowcasePose.expression(face, _animal, t), 1.0, true)
		"charge":
			_client.call("_pose", v, Vector3.ZERO, facing, Fighter.State.CHARGING, 0.6, 0.8, 0.0, _animal, 0.0)
		"swing":
			_client.call("_pose", v, Vector3.ZERO, facing, Fighter.State.SWING, t, 0.0, 0.0, _animal, 0.0)
		"parry":
			_client.call("_pose", v, Vector3.ZERO, facing, Fighter.State.PARRY, t, 0.0, 0.2, _animal, 0.0)
		"victory":
			_stand(v, "", Vector3.ZERO, t)
	var top := float(v.get_meta("head_top", 2.0))
	_save(v, tag, "pose_" + name, [_cam("engine_%s_pose_%s" % [tag, name], Vector3(0, top * 0.5, 0), 35.0, 14.0,
		top * 2.5 + 1.6)])


func _match(variant: String, tag: String, others: PackedStringArray) -> void:
	var group := Node3D.new()
	root.add_child(group)
	var who := [others[0], _animal, others[1]]
	for i in 3:
		var v := _model(variant if who[i] == _animal else "", who[i])
		root.remove_child(v)
		group.add_child(v)
		# Facing the camera a little, as fighters mostly are in play.
		_client.call("_pose", v, Vector3((i - 1) * 2.1, 0.0, 0.0), Vector2(0.3 * (1 - i), 1).normalized(),
			Fighter.State.NORMAL, 0.0, 0.0, 0.0, who[i], 0.0)
	# The match camera: client.gd CAMERA_POS (0, 17, 13) looking at (0, 0, 0.5); from the fighters'
	# front (+Z here, so yaw 180), pitch about 53 degrees.
	var pitch := rad_to_deg(atan2(17.0, 12.5))
	var at := Vector3(0, 0.9, 0)
	_save(group, tag, "match", [_cam("engine_%s_match" % tag, at, 180.0, pitch, 21.0, 38.0),
		_cam("engine_%s_match_close" % tag, at, 180.0, pitch, 9.0, 38.0)])
