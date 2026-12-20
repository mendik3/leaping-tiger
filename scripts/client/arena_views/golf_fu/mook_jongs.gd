extends GolfFuGimmickView
## The wooden dummies' look (GolfFuMookJongs): GolfFuProps.mook_jong on each
## spot, turned where the simulation has it (GolfFuMookJongs.angle: arm 0
## along (cos a, sin a) in x, z is rotation.y = -a - PI / 2), arms lifted in a
## gauntlet's open stretch (raised just before, lowered just before it shuts,
## so the look never promises a gap that is not there), MookJongFx warning
## glow, hits and reversals, and the gauntlet's clack, clack, clack, DONG. A
## gauntlet's pace mark (GOLF_FU_GAUNTLET_MARK m before its first dummy)
## lights up GOLF_FU_GAUNTLET_RELEASE s before the DONG (0: on it), a ball's cue, with
## a soft tick; walkers go in on the DONG. Every sound comes from its dummy
## (the rhythm from a gauntlet's dummies or its pace mark) and plays only
## while that is on screen (GolfFuGimmickView.play_at).

## Seconds the arms take to lift or drop (the drop is the warning).
const LIFT_TIME := 0.35
## Seconds the pace mark's light takes to fade.
const MARK_FADE := 0.5

var _props: Array[Node3D] = []
var _fx: Array[MookJongFx] = []
## The family's data as it starts (a fresh instance: the client has no
## snapshot yet), so the dummies turn from the first frame.
var _fresh := GolfFuMookJongs.new()
var _last_beat := -1.0
var _marks: Array[StandardMaterial3D] = []
var _last_cue := -999999
## Where the rhythm is heard from: every grouped dummy and pace mark.
var _beat_spots: Array[Vector3] = []


func build() -> void:
	var list := GolfFuMookJongs.dummies(spec)
	for d: Dictionary in list:
		var at: Vector2 = d["at"]
		var prop := GolfFuProps.mook_jong(float(d["sweep"]))
		prop.position = Vector3(at.x, height(at), at.y)
		add_child(prop)
		_props.append(prop)
		if int(d["group"]) >= 0:
			_beat_spots.append(prop.position + Vector3.UP)
		var fx := MookJongFx.new()
		add_child(fx)
		fx.setup(prop.get_node("arms") as Node3D, float(d["sweep"]))
		_fx.append(fx)
	# Each gauntlet's pace mark: a lacquered bar across the lane (only for a
	# group on the gauntlet's DONG rhythm: the cue is timed to it).
	var firsts := {}
	for d: Dictionary in list:
		var g := int(d["group"])
		if g >= 0 and not is_equal_approx(float(d["lift"]), Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0):
			continue
		if g >= 0 and (not firsts.has(g) or float(d["s"]) < float(firsts[g])):
			firsts[g] = float(d["s"])
	for g: int in firsts:
		var s_mark := float(firsts[g]) - Rules.GOLF_FU_GAUNTLET_MARK
		var at := GolfFuPath.path_point(spec, s_mark, 0.0)
		var ahead := GolfFuPath.path_point(spec, s_mark + 0.5, 0.0) - GolfFuPath.path_point(spec, s_mark - 0.5, 0.0)
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.35, 0.04, GolfFuPath.width_at(spec, s_mark) * 2.0 - 0.4)
		bar.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.75, 0.18, 0.12)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.75, 0.3)
		mat.emission_energy_multiplier = 0.0
		bar.material_override = mat
		bar.position = Vector3(at.x, height(at) + 0.03, at.y)
		bar.rotation.y = -ahead.angle()
		bar.name = "pace_mark_%d" % g
		add_child(bar)
		_marks.append(mat)
		_beat_spots.append(bar.position)


## The prop of dummy i (tests check it stands where the simulation has it).
func prop(i: int) -> Node3D:
	return _props[i]


func update(family: GolfFuGimmick, course: GolfFu, fight_time: float, _delta: float) -> void:
	var own := family as GolfFuMookJongs
	if own == null:
		own = _fresh
	var list := GolfFuMookJongs.dummies(spec)
	var grouped := false
	for i in mini(list.size(), _props.size()):
		var d: Dictionary = list[i]
		var arms := _props[i].get_node("arms") as Node3D
		arms.rotation.y = -own.angle(spec, i, fight_time) - PI / 2.0
		var lift := _lift(d, fight_time)
		for k in GolfFuMookJongs.ARMS:
			(arms.get_node("arm_%d" % k) as Node3D).rotation.x = GolfFuProps.MOOK_ARM_UP * lift
		grouped = grouped or int(d["group"]) >= 0
	if grouped and course != null:
		_beats(fight_time)
	var cue := Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0 - Rules.GOLF_FU_GAUNTLET_RELEASE
	var since := fposmod(fight_time - cue, Rules.GOLF_FU_GAUNTLET_CYCLE)
	for mat: StandardMaterial3D in _marks:
		mat.emission_energy_multiplier = 2.5 * clampf(1.0 - since / MARK_FADE, 0.0, 1.0)
	var round_no := floori((fight_time - cue) / Rules.GOLF_FU_GAUNTLET_CYCLE)
	if not _marks.is_empty() and course != null and round_no != _last_cue:
		if _last_cue != -999999:
			play_at(_beat_spots, "golf_fu_jong_clack_1", -9.0, 1.6)  # the cue's tick
		_last_cue = round_no


## How far up dummy d's arms are drawn at time t (0 down, 1 up): up for its
## open stretch, eased in over LIFT_TIME before it and out over LIFT_TIME
## before it ends.
static func _lift(d: Dictionary, t: float) -> float:
	if int(d["group"]) < 0:
		return 0.0
	var from := float(d["lift"]) + int(d["k"]) * float(d["lag"]) - LIFT_TIME
	var u := fposmod(t - from, Rules.GOLF_FU_GAUNTLET_CYCLE)
	var up := clampf(u / LIFT_TIME, 0.0, 1.0)
	var down := clampf((float(d["open"]) - u) / LIFT_TIME, 0.0, 1.0)
	return smoothstep(0.0, 1.0, minf(up, down))


## The gauntlet's rhythm: a clack on each of the cycle's first beats, the
## DONG at its last (as the first dummy lifts its arms).
func _beats(t: float) -> void:
	var beat := floorf(GolfFuMookJongs.beat_time(t))
	if beat == _last_beat:
		return
	var first := _last_beat < 0.0
	_last_beat = beat
	if first:
		return
	if beat >= Rules.GOLF_FU_GAUNTLET_CYCLE - 1.0:
		play_at(_beat_spots, "golf_fu_jong_dong", -3.0, 1.0)
	else:
		play_at(_beat_spots, "golf_fu_jong_clack_%d" % (int(beat) % 3 + 1), -6.0, 1.0)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_mook_jongs_"):
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var spot := Vector3(at.x, height(at) + 0.55, at.y)
	match kind:
		"golf_fu_mook_jongs_strike":
			_fx[i].hit(spot, Vector3(float(ev["dx"]), 0.0, float(ev["dz"])))
			play_at([spot], "golf_fu_jong_strike", -2.0, randf_range(0.95, 1.05), false)
		"golf_fu_mook_jongs_bat":
			var centre: Vector2 = (GolfFuMookJongs.dummies(spec)[i] as Dictionary)["at"]
			var out := centre.direction_to(at)
			_fx[i].hit(Vector3(at.x, height(at) + 0.4, at.y), Vector3(out.x, 0.0, out.y))
			play_at([spot], "golf_fu_jong_clack_%d" % (randi() % 3 + 1), -5.0, randf_range(1.05, 1.2), false)
		"golf_fu_mook_jongs_parry":
			if bool(ev["turned"]):
				_fx[i].reversal(spot, -float(ev["way"]))  # rotation.y turns against the angle
				play_at([spot], "golf_fu_jong_reversal", -2.0, 1.0, false)
			else:
				_fx[i].hit(spot, Vector3.UP)
				play_at([spot], "golf_fu_jong_clack_2", -3.0, 0.85, false)
