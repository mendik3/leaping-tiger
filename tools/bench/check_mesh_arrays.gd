extends Node
## Needs a window (the renderer), and runs as a scene so the autoloads are up:
##   godot --path . res://tools/bench/check_mesh_arrays.tscn
## Checks that ModelKit.mesh_arrays gives the
## very arrays surface_get_arrays(0) does, for many spheres, capsules,
## cylinders, boxes and tori of the sizes ModelKit makes, and prints a hash of
## every animal's baked model geometry (compare it across a change).

const ClientScript := preload("res://scripts/client/client.gd")


func _ready() -> void:
	await get_tree().process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var checked := 0
	var bad := 0
	var t_new := 0
	var t_old := 0
	for i in 600:
		var rad := rng.randf_range(0.005, 1.6)
		var len := rng.randf_range(0.0, 3.0)
		var mesh: Mesh
		match i % 5:
			0: mesh = ModelKit.sphere(rad)
			1: mesh = ModelKit.capsule(rad, len)
			2: mesh = ModelKit.cyl(rad, rng.randf_range(0.005, 1.6), len + 0.01)
			3: mesh = ModelKit.box(Vector3(rad, len + 0.01, rng.randf_range(0.01, 2.0)))
			4: mesh = ModelKit.torus(rad, rad + rng.randf_range(0.01, 1.0))
		var a0 := Time.get_ticks_usec()
		var got := ModelKit.mesh_arrays(mesh)
		var a1 := Time.get_ticks_usec()
		var want := mesh.surface_get_arrays(0)
		t_new += a1 - a0
		t_old += Time.get_ticks_usec() - a1
		checked += 1
		if got[0] != want[Mesh.ARRAY_VERTEX] or got[1] != want[Mesh.ARRAY_NORMAL] or got[2] != want[Mesh.ARRAY_INDEX]:
			bad += 1
			if bad <= 5:
				var gv: PackedVector3Array = got[0]
				var wv: PackedVector3Array = want[Mesh.ARRAY_VERTEX]
				var worst := 0.0
				for k in mini(gv.size(), wv.size()):
					worst = maxf(worst, gv[k].distance_to(wv[k]))
				print("MISMATCH %s rad %f len %f: %d vs %d points, worst %g" % [mesh.get_class(), rad, len,
					gv.size(), wv.size(), worst])
	print("mesh_arrays: %d shapes, %d differ; %.1f ms vs %.1f ms reading every one back" % [checked, bad,
		t_new / 1000.0, t_old / 1000.0])
	var client: Node = ClientScript.new()
	var total := 0
	for animal: String in Rules.ANIMALS:
		var t0 := Time.get_ticks_usec()
		var m: Node3D = client.build_fighter_model(animal, Color("d04040"))
		var dt := Time.get_ticks_usec() - t0
		var h := 0
		for b: Node in m.find_children("Baked", "MeshInstance3D", true, false):
			var mesh := (b as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				h = hash([h, arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_COLOR], arr[Mesh.ARRAY_INDEX]])
		total = hash([total, h])
		print("%-10s built in %6.1f ms, geometry hash %d" % [animal, dt / 1000.0, h])
		m.free()
	print("ALL MODELS HASH ", total)
	client.free()
	get_tree().quit(1 if bad > 0 else 0)
