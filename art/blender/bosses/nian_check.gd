extends SceneTree
## Checks assets/bosses/nian.glb and assets/arenas/puppet_stage/*.glb against the contract
## the game relies on, as Godot loads them (run after an import):
##   godot --headless --path . --script res://art/blender/bosses/nian_check.gd
## Prints the nodes, clips, string attach points, tris and surfaces, and FAIL lines; exits 1 on a failure.

const NIAN := "res://assets/bosses/nian.glb"
const STAGE := "res://assets/arenas/puppet_stage/%s.glb"
const NODES := ["body", "hips", "head", "jaw", "leg_fl", "leg_fr", "leg_hl", "leg_hr",
	"string_fl", "string_fr", "string_hl", "string_hr", "string_head"]
const CLIPS := ["Idle", "Swipe_L", "Swipe_R", "Stomp_L", "Stomp_R", "HornCharge", "Dance", "Flinch",
	"LimbLimp_fl", "LimbLimp_fr", "LimbLimp_hl", "LimbLimp_hr", "LimbLimp_head", "Rage", "Collapse"]
var _fails := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL ", msg)


func _load(path: String) -> Node3D:
	var ps := load(path) as PackedScene
	if ps == null:
		_fail("%s does not load" % path)
		return null
	var root := ps.instantiate() as Node3D
	get_root().add_child(root)
	return root


func _stats(root: Node) -> String:
	var tris := 0
	var surfaces := 0
	var box := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for k in mi.mesh.get_surface_count():
			surfaces += 1
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
	return "tris %d  surfaces %d  bounds %s" % [tris, surfaces, box]


func _strings(root: Node3D) -> String:
	var parts := []
	for n: String in ["string_fl", "string_fr", "string_hl", "string_hr", "string_head"]:
		var s := root.find_child(n, true, false) as Node3D
		parts.append("%s %s" % [n.trim_prefix("string_"), s.global_position.snapped(Vector3.ONE * 0.01)])
	return "  ".join(parts)


func _run() -> void:
	var nian := _load(NIAN)
	if nian != null:
		for n: String in NODES:
			if not nian.find_child(n, true, false) is Node3D:
				_fail("node %s missing" % n)
		var anim := nian.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim == null:
			_fail("no AnimationPlayer")
		else:
			for c: String in CLIPS:
				if not anim.has_animation(c):
					_fail("clip %s missing" % c)
			var names := []
			for c in anim.get_animation_list():
				names.append("%s %.2fs" % [c, anim.get_animation(c).length])
			print("clips: ", ", ".join(names))
			print("rest:          ", _strings(nian))
			for probe: Array in [["Idle", 0.7], ["Swipe_L", 0.7], ["Stomp_R", 0.6], ["HornCharge", 1.0],
					["Dance", 1.05], ["Collapse", 2.4]]:
				anim.play(probe[0])
				anim.seek(probe[1], true)
				print("%-14s %s" % ["%s@%.2f" % probe, _strings(nian)])
			# The limp overlay keys only its limb.
			var limp := anim.get_animation("LimbLimp_fl")
			for t in limp.get_track_count():
				var path := String(limp.track_get_path(t))
				if not (path.contains("leg_fl") or path.contains("shin_fl") or path.contains("paw_fl")):
					_fail("LimbLimp_fl keys %s" % path)
		print("nian: ", _stats(nian))
	for piece: String in ["stage", "screen_frame", "firecracker", "green_eye"]:
		var r := _load(STAGE % piece)
		if r == null:
			continue
		print("%s: %s" % [piece, _stats(r)])
		match piece:
			"stage":
				var outer := r.find_child("rim_outer", true, false)
				var inner := r.find_child("rim_inner", true, false)
				if outer == null or inner == null or r.find_child("stage_core", true, false) == null:
					_fail("stage: stage_core / rim_outer / rim_inner missing")
				else:
					print("  rim_outer sectors %d, first at %s; rim_inner sectors %d" % [outer.get_child_count(),
						(outer.get_child(0) as Node3D).global_position.snapped(Vector3.ONE * 0.01), inner.get_child_count()])
			"screen_frame":
				var paper := r.find_child("Paper", true, false) as MeshInstance3D
				if paper == null:
					_fail("screen_frame: no Paper")
				else:
					var arrays := paper.mesh.surface_get_arrays(0)
					var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					for i in verts.size():
						if verts[i].x < 0 and verts[i].y > 5.0 and uv[i] != Vector2.ZERO:
							_fail("Paper top-left UV %s" % uv[i])
					var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
					print("  Paper normal %s, size %s" % [nrm[0].snapped(Vector3.ONE * 0.01), paper.mesh.get_aabb().size])
			"firecracker":
				if r.find_child("fuse_tip", true, false) == null:
					_fail("firecracker: no fuse_tip")
			"green_eye":
				var a := r.find_child("AnimationPlayer", true, false) as AnimationPlayer
				for c: String in ["Closed", "Open", "Blink", "Look"]:
					if a == null or not a.has_animation(c):
						_fail("green_eye: clip %s missing" % c)
				for n: String in ["iris", "lid_top", "lid_bottom"]:
					if r.find_child(n, true, false) == null:
						_fail("green_eye: %s missing" % n)
	print("ALL CHECKS PASSED" if _fails == 0 else "%d FAILURES" % _fails)
	quit(0 if _fails == 0 else 1)
