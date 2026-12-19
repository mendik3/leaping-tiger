extends SceneTree
## Checks assets/bosses/dragon.glb, dragon_pearl.glb and assets/arenas/cloud_sea/*.glb against
## the contract the game relies on, as Godot loads them (run after an import):
##   godot --headless --path . --script res://art/blender/bosses/dragon_check.gd
## Prints what it finds and FAIL lines; exits 1 on a failure.

const PATH := "res://assets/bosses/dragon.glb"
const PEARL := "res://assets/bosses/dragon_pearl.glb"
const ARENA := "res://assets/arenas/cloud_sea/%s.glb"
const CLIPS := ["Idle", "Laugh", "DiveWindup", "Dive", "Crash", "Stunned", "Liftoff", "Sulk", "Bolt", "Rage", "Defeated", "Intro"]
const SEGMENTS := 16
var _fails := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL ", msg)


func _count(root: Node) -> Vector2i:
	var tris := 0
	var surfaces := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		surfaces += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return Vector2i(tris, surfaces)


## The colours live in the vertex colour: every surface must have one and multiply it into its
## albedo (the post-import scripts turn that on; without it the model is white in the game).
func _painted(root: Node, what: String) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as BaseMaterial3D
			if m == null or not m.vertex_color_use_as_albedo:
				_fail("%s: %s surface %d does not take its albedo from the vertex colour" % [what, mi.name, si])
			if mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_COLOR] == null:
				_fail("%s: %s surface %d has no vertex colour" % [what, mi.name, si])


func _run() -> void:
	var ps := load(PATH) as PackedScene
	if ps == null:
		_fail("dragon.glb does not load")
		quit(1)
		return
	var root := ps.instantiate() as Node3D
	get_root().add_child(root)
	var anim := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim == null:
		_fail("no AnimationPlayer")
	else:
		for c: String in CLIPS:
			if not anim.has_animation(c):
				_fail("no clip " + c)
				continue
			var a := anim.get_animation(c)
			print("clip %-11s %.2f s, %d tracks" % [c, a.length, a.get_track_count()])
			for i in a.get_track_count():
				var p := String(a.track_get_path(i))
				if p.contains("seg_") and not p.contains(":"):
					_fail("clip %s moves a segment node: %s" % [c, p])
				if p.get_file() == "head" and not p.contains(":"):
					_fail("clip %s moves the head node itself" % c)
	for name: String in ["head", "whisker_l", "whisker_r", "claw_pearl", "head_top", "mouth_tip", "fore_legs", "hind_legs"]:
		if root.find_child(name, true, false) == null:
			_fail("no " + name)
	for name: String in ["whisker_l", "whisker_r"]:
		var w := root.find_child(name, true, false)
		if w != null and not (w is MeshInstance3D):
			_fail(name + " is not a mesh (it must be hideable on its own)")
	var prev := Vector3.ZERO
	for i in SEGMENTS:
		var seg := root.find_child("seg_%02d" % i, true, false) as Node3D
		if seg == null:
			_fail("no seg_%02d" % i)
			continue
		if i > 0 and absf(seg.position.z - prev.z - 1.0) > 0.01:
			_fail("seg_%02d is not 1 m behind seg_%02d" % [i, i - 1])
		prev = seg.position
	var claw := root.find_child("claw_pearl", true, false) as Node3D
	if claw != null:
		print("claw_pearl at %s (in the rest pose)" % claw.global_position.snapped(Vector3.ONE * 0.01))
	_painted(root, "dragon")
	for i in SEGMENTS:
		var seg := root.find_child("seg_%02d" % i, true, false) as MeshInstance3D
		if seg != null and seg.mesh.get_surface_count() != 1:
			_fail("seg_%02d has %d surfaces (1 expected)" % [i, seg.mesh.get_surface_count()])
		if seg != null and float((seg.get_meta("extras", {}) as Dictionary).get("back_half_width", 0.0)) <= 0.0:
			_fail("seg_%02d has no back_half_width in its extras" % i)
	var c := _count(root)
	print("dragon: %d triangles, %d surfaces (draw calls)" % [c.x, c.y])
	var pp := load(PEARL) as PackedScene
	if pp == null:
		_fail("dragon_pearl.glb does not load")
	else:
		var pearl := pp.instantiate() as Node3D
		for name: String in ["pearl_body", "flames", "ground_glow", "glitch"]:
			if pearl.find_child(name, true, false) == null:
				_fail("pearl: no " + name)
		var g := pearl.find_child("glitch", true, false) as Node3D
		if g != null and g.visible:
			_fail("pearl: glitch is visible at import (dragon_pearl_import.gd)")
		_painted(pearl, "pearl")
		var pc := _count(pearl)
		print("dragon_pearl: %d triangles, %d surfaces" % [pc.x, pc.y])
		pearl.free()
	for piece: String in ["floor", "drift_0", "drift_1", "drift_2"]:
		var ap := load(ARENA % piece) as PackedScene
		if ap == null:
			_fail("cloud_sea/%s.glb does not load" % piece)
			continue
		var inst := ap.instantiate()
		if piece == "floor":
			for name: String in ["core"] + range(12).map(func(k: int) -> String: return "rim_1_%02d" % k) \
					+ range(12).map(func(k: int) -> String: return "rim_2_%02d" % k):
				if inst.find_child(name, true, false) == null:
					_fail("floor: no " + name)
		_painted(inst, piece)
		var ac := _count(inst)
		print("cloud_sea/%s: %d triangles, %d surfaces" % [piece, ac.x, ac.y])
		inst.free()
	print("FAILS: %d" % _fails)
	quit(1 if _fails else 0)
