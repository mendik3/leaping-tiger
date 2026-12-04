extends SceneTree
## Measures how well each Fighter's feet stay planted while it walks (no window):
## drives client.gd's _pose at 60 fps along a straight line, tracks each foot's
## sole in world space, and prints per animal how far a planted foot drifts.
##   godot --headless --path . --script res://tools/gait_probe.gd -- [kind] [speed] [animals]
##     kind: walk (facing the travel), strafe (facing across it), back (backpedal),
##           remote (walk, with velocity as an interpolated remote fighter sees it:
##           stepped at the snapshot rate and a little noisy)
##     stop (walk, then stop at 1.5 s: the trace shows the settling steps)
##     speed: a share of the archetype's speed (default 1.0)
##     animals: comma list (default: all twelve)
## Columns: slip (planted drift / ground covered while planted, 0 is perfect),
## drift (mean and worst cm a planted foot moves), lift (cm), out (share of the time
## a foot is outside the body's radius, so it shows from above), Hz (steps per second),
## far (the farthest a sole gets from the body's middle, times its radius), legs (the
## farthest a leg must reach from hip to sole, times its built length: past 1.45 it parts).

const ANIMALS: Array[String] = ["panda", "bear", "rhino", "elephant", "tiger", "monkey", "crane", "kangaroo",
	"rabbit", "mouse", "frog", "duck"]
const DT := 1.0 / 60.0
const SECONDS := 3.0
const WARM := 0.8

var _client: Node


func _init() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := args[0] if args.size() > 0 else "walk"
	var share := float(args[1]) if args.size() > 1 else 1.0
	var animals: Array[String] = ANIMALS.duplicate()
	if args.size() > 2 and args[2] != "all":
		animals.assign(args[2].split(","))
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	_client.set("_anim_dt", DT)
	print("%-9s %6s %7s %7s %6s %5s %5s %5s %5s   (%s at %.2f of top speed)" % ["animal", "slip", "drift", "worst", "lift", "out", "Hz", "far", "legs",
		kind, share])
	var all_slip := 0.0
	for a in animals:
		var res := _probe(a, kind, share)
		all_slip += float(res["slip"])
		print("%-9s %6.3f %6.1fcm %5.1fcm %4.1fcm %5.2f %5.2f %5.2f %5.2f" % [a, res["slip"], res["drift"] * 100.0, res["worst"] * 100.0,
			res["lift"] * 100.0, res["out"], res["hz"], res["far"], res["reach"]])
	print("mean slip %.3f" % (all_slip / animals.size()))
	_client.free()
	quit()


## The sole of each foot: the bottom middle of the meshes under its rig pivot, in the pivot's frame.
func _soles(view: Node3D) -> Array:
	var rig: Dictionary = view.get_meta("rig", {})
	var out: Array = []
	for pair: Array in [["leg_l", "foot_l"], ["leg_r", "foot_r"]]:
		var key := String(pair[0]) if rig.has(pair[0]) else String(pair[1])
		if not rig.has(key):
			key = "feet"  # a pair of feet on one pivot (Roo-Roo)
			if not rig.has(key) or not out.is_empty():
				continue
		var n := (rig[key] as Array)[0] as Node3D
		var box := AABB()
		var first := true
		for m in n.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var to := n.global_transform.affine_inverse() * mi.global_transform
			var b := to * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		out.append([n, Vector3(box.get_center().x, box.position.y, box.get_center().z)])
	return out


func _probe(animal: String, kind: String, share: float) -> Dictionary:
	var view: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	root.add_child(view)
	var r := float(view.get_meta("r"))
	var top := float(Rules.archetype(Rules.archetype_of(animal))["speed"]) * Rules.trait_mod(animal, "speed") * share
	var soles := _soles(view)
	var pos := Vector3.ZERO
	var travel_dir := Vector3(1, 0, 0)
	var facing := Vector2(1, 0)
	if kind == "strafe":
		facing = Vector2(0, 1)
	elif kind == "back":
		facing = Vector2(-1, 0)
	var track: Array = []  # per foot: [t, world sole, body pos]
	for i in soles.size():
		track.append([])
	var n := int(SECONDS / DT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var held := Vector3.ZERO
	var reach_max := 0.0  # the farthest a leg must reach, hip to sole, times its built length
	for f in n:
		var t := f * DT
		var v := travel_dir * top * smoothstep(0.0, 0.3, t)
		if kind == "stop":
			v *= 1.0 - smoothstep(1.5, 1.7, t)
		pos += v * DT
		var shown := v
		if kind == "remote":
			# Velocity as interpolated between 30 Hz snapshots, with a little noise.
			if f % 2 == 0:
				held = v + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))
			shown = held
		_client.call("_pose", view, pos, facing, Fighter.State.NORMAL, t, 0.0, Rules.PARRY_WINDOW, animal, 0.0, false, shown)
		if OS.has_environment("GAIT_TRACE") and f % 3 == 0:
			var mo := FighterMotion.of(view)
			var line := "t=%.2f u=%.2f spd=%.2f" % [t, mo.phase / TAU, mo.speed]
			for i in soles.size():
				var wv := (soles[i][0] as Node3D).global_transform * (soles[i][1] as Vector3) - pos
				line += "  f%d s=%.2f (%.2f,%.2f,%.2f)" % [i, mo._fs[i], wv.x, wv.y, wv.z]
			print(line)
		if t < WARM:
			continue
		var mo2 := FighterMotion.of(view)
		var bt := (view.get_node("Body") as Node3D).transform
		for i in mo2._fn.size():
			if mo2._flen[i] > 0.0:
				var hip := view.global_transform * (bt * mo2._fhip[i])
				var sole := (mo2._fn[i] as Node3D).global_transform * mo2._fsole[i]
				reach_max = maxf(reach_max, hip.distance_to(sole) / mo2._flen[i])
		for i in soles.size():
			var nd := soles[i][0] as Node3D
			var w := nd.global_transform * (soles[i][1] as Vector3)
			(track[i] as Array).append([t, w, pos])
	view.free()
	# Planted: within 2 cm of the foot's usual lowest height (its 10th percentile). Drift over each planted run.
	var drift_sum := 0.0
	var travel_sum := 0.0
	var worst := 0.0
	var runs := 0
	var lift := 0.0
	var out := 0
	var total := 0
	var steps := 0
	var far := 0.0
	for tr: Array in track:
		var ys: Array[float] = []
		for s: Array in tr:
			ys.append((s[1] as Vector3).y)
		ys.sort()
		var lo := ys[int(ys.size() * 0.1)]
		lift = maxf(lift, ys[ys.size() - 1] - lo)
		var start := -1
		for k in tr.size() + 1:
			var down := k < tr.size() and ((tr[k] as Array)[1] as Vector3).y < lo + 0.02
			if k < tr.size():
				var rel := ((tr[k] as Array)[1] as Vector3) - ((tr[k] as Array)[2] as Vector3)
				total += 1
				if Vector2(rel.x, rel.z).length() > r:
					out += 1
				far = maxf(far, Vector2(rel.x, rel.z).length() / r)
			if down and start < 0:
				start = k
			elif not down and start >= 0:
				if k - start >= 3:
					var a := (tr[start] as Array)
					var b := (tr[k - 1] as Array)
					var d := Vector2(((b[1] as Vector3) - (a[1] as Vector3)).x, ((b[1] as Vector3) - (a[1] as Vector3)).z).length()
					var mv := ((b[2] as Vector3) - (a[2] as Vector3)).length()
					drift_sum += d
					travel_sum += mv
					worst = maxf(worst, d)
					runs += 1
					steps += 1
				start = -1
	var secs := SECONDS - WARM
	return {"slip": drift_sum / maxf(0.001, travel_sum), "drift": drift_sum / maxf(1, runs), "worst": worst,
		"lift": lift, "out": float(out) / maxf(1, total), "hz": steps / secs, "far": far, "reach": reach_max}
