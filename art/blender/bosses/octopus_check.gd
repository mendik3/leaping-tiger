extends SceneTree
## Checks assets/bosses/octopus.glb and assets/arenas/junk_deck/*.glb against the
## contract the game relies on, as Godot loads them (run after an import):
##   godot --headless --path . --script res://art/blender/bosses/octopus_check.gd
## Prints what it finds and FAIL lines; exits 1 on a failure.

const PATH := "res://assets/bosses/octopus.glb"
const CLIPS := ["Idle", "PracticeSwing", "Swing", "Clash", "Heave", "Ink", "Regrip", "Stunned", "Rage", "Defeated"]
var _fails := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL ", msg)


func _run() -> void:
	var ps := load(PATH) as PackedScene
	if ps == null:
		_fail("octopus.glb does not load")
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
			else:
				print("clip %-14s %.2f s, %d tracks" % [c, anim.get_animation(c).length, anim.get_animation(c).get_track_count()])
	# The tongue (v6): its own hidden mesh on the body's skeleton, three bones off the mouth, and
	# its clips keying only those bones (no other clip touches them).
	var tongue := root.find_child("tongue", true, false) as MeshInstance3D
	if tongue == null:
		_fail("no tongue mesh")
	else:
		if tongue.visible:
			_fail("the tongue is not hidden")
		var tsk := tongue.get_parent() as Skeleton3D
		for b: String in ["tongue_0", "tongue_1", "tongue_2"]:
			if tsk == null or tsk.find_bone(b) < 0:
				_fail("no tongue bone " + b)
		if tsk != null and tsk.find_bone("tongue_0") >= 0:
			print("tongue: %d triangles, tongue_0's parent %s" % [(tongue.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3,
				tsk.get_bone_name(tsk.get_bone_parent(tsk.find_bone("tongue_0")))])
	if anim != null:
		for c: String in ["TongueOut", "TongueLoll"]:
			if not anim.has_animation(c):
				_fail("no clip " + c)
				continue
			var a := anim.get_animation(c)
			for i in a.get_track_count():
				if not String(a.track_get_path(i)).contains(":tongue_"):
					_fail("clip %s keys %s" % [c, a.track_get_path(i)])
			print("clip %-14s %.2f s, %d tracks" % [c, a.length, a.get_track_count()])
		for c: String in CLIPS:
			var a := anim.get_animation(c)
			for i in a.get_track_count():
				if String(a.track_get_path(i)).contains(":tongue_"):
					_fail("clip %s keys the tongue" % c)
	var body := root.find_child("body", true, false) as Node3D
	if body == null:
		_fail("no body node")
	for name: String in ["head_top", "ink_muzzle", "spare_0", "spare_1", "spare_2"]:
		if root.find_child(name, true, false) == null:
			_fail("no " + name)
	for k in 4:
		var t := root.find_child("tentacle_%d" % k, true, false) as Node3D
		if t == null:
			_fail("no tentacle_%d" % k)
			continue
		# Its bones: the eight main ones and the lower stalk's four mid joints (round 4).
		var skel := t.find_child("Skeleton3D", true, false) as Skeleton3D
		var bones: Array[String] = []
		for i in 8:
			bones.append("t%d_%d" % [k, i])
		for i in 4:
			bones.append("t%d_%db" % [k, i])
		for b: String in bones:
			if skel == null or skel.find_bone(b) < 0:
				_fail("tentacle_%d has no bone %s" % [k, b])
		var club := t.find_child("club", true, false) as Node3D
		if club == null:
			_fail("tentacle_%d has no club" % k)
		var sk := t.find_child("*", true, false)
		print("tentacle_%d at %s yaw %.1f, club %s" % [k, t.position.snapped(Vector3.ONE * 0.01),
			rad_to_deg(t.rotation.y), club.get_path() if club != null else "-"])
		if anim != null:
			# No clip may move the tentacle node itself (the game places it).
			for c: String in CLIPS:
				var a := anim.get_animation(c)
				for i in a.get_track_count():
					var p := String(a.track_get_path(i))
					if p.ends_with("tentacle_%d" % k):
						_fail("clip %s moves tentacle_%d itself" % [c, k])
	var tris := 0
	var surfaces := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		surfaces += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
	print("octopus: %d triangles, %d surfaces (draw calls)" % [tris, surfaces])
	for piece: String in ["deck", "mast", "club_prop"]:
		var pp := load("res://assets/arenas/junk_deck/%s.glb" % piece) as PackedScene
		if pp == null:
			_fail("junk_deck/%s.glb does not load" % piece)
			continue
		var inst := pp.instantiate()
		var t2 := 0
		var s2 := 0
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			s2 += mi.mesh.get_surface_count()
			for s in mi.mesh.get_surface_count():
				t2 += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("junk_deck/%s: %d triangles, %d surfaces, %d meshes" % [piece, t2, s2,
			inst.find_children("*", "MeshInstance3D", true, false).size()])
		inst.free()
	print("FAILS: %d" % _fails)
	quit(1 if _fails else 0)
