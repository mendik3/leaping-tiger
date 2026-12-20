extends GolfFuGimmickView
## Bamboo spikes' look (GolfFuBambooSpikes): a dark slotted frame across the
## stair for each row, with sharpened bamboo standing in it. In the tell the
## tips peek out and tremble and the frame's slots glow red; up, they shoot
## out to full height; then they sink back. Sounds: a wooden rattle for the
## tell, a clack as they shoot up, a hard knock on a strike.

const SPIKE_HEIGHT := 0.95  ## m a spike stands out of the floor, up
const SPIKE_STEP := 0.42  ## m between spikes across and along the row
const SHOOT := 0.08  ## s the spikes take to shoot up
const SINK := 0.2  ## s they take to sink back

var _beds: Array[Node3D] = []
var _frames: Array[StandardMaterial3D] = []


func build() -> void:
	for r: Dictionary in GolfFuBambooSpikes.rows(spec):
		var mid: Vector2 = r["mid"]
		var head: Vector2 = r["head"]
		var half := float(r["half"])
		var root := Node3D.new()
		root.position = Vector3(mid.x, height(mid), mid.y)
		root.rotation.y = atan2(head.x, head.y)  # local +Z up the path, X across
		add_child(root)
		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color("2c2420")
		frame_mat.emission_enabled = true
		frame_mat.emission = Color(0.9, 0.15, 0.08)
		frame_mat.emission_energy_multiplier = 0.0
		var frame := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(half * 2.0, 0.04, Rules.GOLF_FU_SPIKE_DEPTH)
		frame.mesh = box
		frame.material_override = frame_mat
		frame.position = Vector3(0, 0.02, 0)
		root.add_child(frame)
		_frames.append(frame_mat)
		var bed := Node3D.new()
		root.add_child(bed)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.07
		cone.height = SPIKE_HEIGHT
		cone.radial_segments = 6
		cone.rings = 1
		var spike_mat := StandardMaterial3D.new()
		spike_mat.albedo_color = GolfFuProps.BAMBOO
		cone.material = spike_mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cone
		var across := maxi(1, floori(half * 2.0 / SPIKE_STEP))
		var deep := maxi(1, floori(Rules.GOLF_FU_SPIKE_DEPTH / SPIKE_STEP))
		mm.instance_count = across * deep
		var k := 0
		for a in across:
			for d in deep:
				var x := -half + (a + 0.5) * half * 2.0 / across
				var z := -Rules.GOLF_FU_SPIKE_DEPTH * 0.5 + (d + 0.5) * Rules.GOLF_FU_SPIKE_DEPTH / deep
				var lean := Basis(Vector3.RIGHT, 0.06 * (float((a + d) % 3) - 1.0))
				mm.set_instance_transform(k, Transform3D(lean, Vector3(x + 0.08 * (d % 2), SPIKE_HEIGHT * 0.5, z)))
				k += 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		bed.add_child(mmi)
		bed.position.y = -SPIKE_HEIGHT  # down: under the floor
		_beds.append(bed)


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	var list := GolfFuBambooSpikes.rows(spec)
	for i in mini(list.size(), _beds.size()):
		var r: Dictionary = list[i]
		var u := GolfFuBambooSpikes.cycle_at(r, fight_time) * Rules.GOLF_FU_SPIKE_CYCLE
		var up_from := Rules.GOLF_FU_SPIKE_CYCLE - Rules.GOLF_FU_SPIKE_UP
		var tell_from := up_from - Rules.GOLF_FU_SPIKE_TELL
		var out := 0.0
		var glow := 0.0
		if u >= up_from:
			out = minf(1.0, (u - up_from) / SHOOT)
			out = minf(out, (Rules.GOLF_FU_SPIKE_CYCLE - u) / SINK + 0.0001) if u > Rules.GOLF_FU_SPIKE_CYCLE - SINK else out
			glow = 0.6
		elif u >= tell_from:
			var peek := minf(1.0, (u - tell_from) / 0.15)
			out = Rules.GOLF_FU_SPIKE_PEEK * peek + 0.03 * sin(u * 60.0)  # trembling tips
			glow = 1.4 * (0.5 + 0.5 * sin(u * 25.0))
		_beds[i].position.y = -SPIKE_HEIGHT * (1.0 - clampf(out, 0.0, 1.0))
		_frames[i].emission_energy_multiplier = glow


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_bamboo_spikes_"):
		return
	match kind:
		"golf_fu_bamboo_spikes_tell":
			hole_view.call("_play", "golf_fu_jong_clack_%d" % (randi() % 3 + 1), -14.0, randf_range(1.2, 1.35))
		"golf_fu_bamboo_spikes_up":
			hole_view.call("_play", "golf_fu_jong_clack_%d" % (randi() % 3 + 1), -10.0, 0.8)
		"golf_fu_bamboo_spikes_strike":
			hole_view.call("_play", "golf_fu_wheel_strike", -2.0, randf_range(1.05, 1.15))
			hole_view.call("_shake_camera", 0.25)
