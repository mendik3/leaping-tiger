extends SceneTree
## Review sheets for the halfway-charge projectiles (ChargeProjectileFx), rendered
## by the game itself on real Arena floors next to real Fighters.
##   godot --path . --script res://tools/projectile_review.gd -- <out dir> [<before script>] [arena,arena]
## before script: an older copy of charge_projectile_fx.gd (without its class_name),
## shown beside the current one as "before"; leave out or pass "-" for after only.
## Writes, labelled:
##   match_<arena>.png  each shot in flight through the match camera at 1280x720,
##                      cropped 1:1 around it (real pixels), before above after
##   closeup.png        each shot close up from above and behind, before above after
##   boost.png          after: unboosted, just Parried (one boost), four boosts
##   sequence.png       after: cast, early flight, late flight, spent
##   crowd_<arena>.png  six shots among four fighters, whole match frame, before and after
##   index.png          all of the above on one contact sheet
## Needs a window (it renders); quits when done.

const ANIMALS: Array[String] = ["panda", "bear", "rhino", "elephant", "tiger", "monkey", "crane", "kangaroo",
	"rabbit", "mouse", "frog", "duck"]
const MATCH := Vector2i(1280, 720)
const CROP := Vector2i(400, 250)
const CLOSE := Vector2i(480, 360)
const DT := 1.0 / 60.0
const CAM_POS := Vector3(0, 17, 13)  ## the match camera (client.gd)
const CAM_LOOK := Vector3(0, 0, 0.5)

var _out := "user://"
var _before: GDScript = null
var _arenas: Array[String] = ["zen_garden", "volcano_rim"]
var _client: Node
var _world: Node3D
var _arena: Node3D
var _top_mat: StandardMaterial3D
var _edge_mat: StandardMaterial3D
var _env: Environment
var _backdrop: Backdrop
var _view: ArenaView
var _cam: Camera3D
var _label: Label
var _fx: Node3D
var _fighters: Array[Node3D] = []
var _jobs: Array = []  ## [setup callable returning the crop Rect2i, sheet, cell index, label, render size, wait frames]
var _sheets: Dictionary = {}  ## name -> [Image, columns, cell size]
var _order: Array[String] = []
var _frame := 0
var _job := -1
var _crop := Rect2i()


func _init() -> void:
	process_frame.connect(_start, CONNECT_ONE_SHOT)


func _start() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_out = a[0]
	if a.size() > 1 and a[1] != "-":
		_before = load(a[1]) as GDScript
	if a.size() > 2:
		_arenas.assign(a[2].split(","))
	DirAccess.make_dir_recursive_absolute(_out)
	_client = (load("res://scripts/client/client.gd") as GDScript).new()
	_setup_world()
	_plan()
	process_frame.connect(_tick)


func _setup_world() -> void:
	root.size = MATCH
	_world = Node3D.new()
	root.add_child(_world)
	_env = Environment.new()
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.65, 0.7, 0.8)
	_env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	_world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 50
	_world.add_child(_cam)
	_arena = Node3D.new()
	_world.add_child(_arena)
	var edge := MeshInstance3D.new()
	var edge_mesh := CylinderMesh.new()
	edge_mesh.top_radius = 1.0
	edge_mesh.bottom_radius = 0.8
	edge_mesh.height = 1.0
	edge_mesh.radial_segments = 64
	edge.mesh = edge_mesh
	edge.position.y = -0.5
	_arena.add_child(edge)
	var top := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0.95
	top_mesh.bottom_radius = 0.95
	top_mesh.height = 0.02
	top_mesh.radial_segments = 64
	top.mesh = top_mesh
	top.position.y = 0.005
	_arena.add_child(top)
	_arena.scale = Vector3(Rules.ARENA_RADIUS, 1.0, Rules.ARENA_RADIUS)
	_top_mat = StandardMaterial3D.new()
	_edge_mat = StandardMaterial3D.new()
	top_mesh.material = _top_mat
	edge_mesh.material = _edge_mat
	_backdrop = Backdrop.new()
	_world.add_child(_backdrop)
	_backdrop.setup(_env, _arena)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color("2a211a"))
	_label.add_theme_color_override("font_outline_color", Color("f4eee2"))
	layer.add_child(_label)


func _set_arena(id: String) -> void:
	if _view != null:
		_view.free()
	_top_mat.albedo_color = Color("c9a46a")
	_edge_mat.albedo_color = Color("e9ddc3")
	_view = ArenaView.make(id)
	_world.add_child(_view)
	_view.build(_top_mat, _edge_mat)
	_backdrop.apply(_view)
	_view.update_view(Hazard.make(id), 0.0, Rules.ARENA_RADIUS, DT)


func _sheet(name: String, cols: int, count: int, cell: Vector2i) -> void:
	var rows := ceili(count / float(cols))
	_sheets[name] = [Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGB8), cols, cell]
	_order.append(name)


func _job_add(fn: Callable, sheet: String, i: int, label: String, size := MATCH, wait := 4) -> void:
	_jobs.append([fn, sheet, i, label, size, wait])


func _title(animal: String) -> String:
	return "%s (%s)" % [ChargeProjectileFx.title(animal), animal]


func _plan() -> void:
	var kinds: Array = [[true, "after"]]
	if _before != null:
		kinds.push_front([false, "before"])
	var rows := kinds.size()
	for arena in _arenas:
		var title := String(Rules.ARENAS.get(arena, {}).get("title", arena))
		_job_add(func() -> Rect2i: _set_arena(arena); return Rect2i(), "", 0, "", MATCH, 12)
		var sheet := "match_" + arena
		_sheet(sheet, 6, 12 * rows, CROP)
		for i in ANIMALS.size():
			for r in rows:
				var k: Array = kinds[r]
				var cell := (i / 6) * 6 * rows + r * 6 + i % 6
				_job_add(_match.bind(ANIMALS[i], bool(k[0]), 0, 0.26), sheet, cell,
					"%s  %s · %s" % [_title(ANIMALS[i]), k[1], title])
		var crowd := "crowd_" + arena
		_sheet(crowd, rows, rows, MATCH / 4 * 3)
		for r in rows:
			var k: Array = kinds[r]
			_job_add(_crowd.bind(bool(k[0])), crowd, r, "%s: six shots, match camera · %s" % [k[1], title])
	# The rest on the first arena's floor.
	_job_add(func() -> Rect2i: _set_arena(_arenas[0]); return Rect2i(), "", 0, "", MATCH, 12)
	_sheet("closeup", 6, 12 * rows, CLOSE)
	for i in ANIMALS.size():
		for r in rows:
			var k: Array = kinds[r]
			var cell := (i / 6) * 6 * rows + r * 6 + i % 6
			_job_add(_close.bind(ANIMALS[i], bool(k[0])), "closeup", cell, "%s  %s" % [_title(ANIMALS[i]), k[1]],
				CLOSE)
	_sheet("boost", 6, 36, CROP)
	var states := [["no boost", 0], ["just Parried", -1], ["4 boosts", 4]]
	for i in ANIMALS.size():
		for s in states.size():
			var st: Array = states[s]
			var cell := (i / 6) * 18 + s * 6 + i % 6
			var fn: Callable = _parried.bind(ANIMALS[i]) if int(st[1]) < 0 else _match.bind(ANIMALS[i], true,
				int(st[1]), 0.26)
			_job_add(fn, "boost", cell, "%s  %s" % [_title(ANIMALS[i]), st[0]])
	_sheet("sequence", 4, 48, Vector2i(320, 200))
	var times := [["cast 0.03 s", 0.03], ["0.15 s", 0.15], ["0.45 s", 0.45], ["spent +0.1 s", -0.1]]
	for i in ANIMALS.size():
		for t in times.size():
			var tm: Array = times[t]
			_job_add(_match.bind(ANIMALS[i], true, 0, float(tm[1]), Vector2i(320, 200)), "sequence", i * 4 + t,
				"%s  %s" % [ChargeProjectileFx.title(ANIMALS[i]), tm[0]])


func _clear() -> void:
	for f in _fighters:
		f.free()
	_fighters.clear()
	if _fx != null:
		_fx.free()
		_fx = null


func _new_fx(after: bool) -> Node3D:
	_fx = ChargeProjectileFx.new() if after else _before.new() as Node3D
	_world.add_child(_fx)
	return _fx


func _fighter(animal: String, pos: Vector3, facing: Vector2, state := Fighter.State.NORMAL, st := 0.0) -> void:
	_client.set("opts", {})
	var v: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	_world.add_child(v)
	_client.set("_anim_still", true)
	_client.set("_anim_dt", DT)
	_client.call("_pose", v, pos, facing, state, st, 0.5, 0.2, animal, 0.0, false, Vector3.ZERO, -1.0)
	_fighters.append(v)


## Flies shots for t seconds (negative: until spent, then -t seconds more). Each
## shot: [animal, start (x, z), dir, boosts]. Returns where the first one is.
func _fly(fx: Node3D, shots: Array, t: float) -> Vector3:
	var range_t := Rules.PROJECTILE_RANGE / Rules.PROJECTILE_SPEED
	var total := t if t > 0.0 else range_t - t
	var steps := maxi(1, roundi(total / DT))
	var first := Vector3.ZERO
	for n in steps:
		var time := (n + 1) * DT
		var data := []
		for k in shots.size():
			var s: Array = shots[k]
			var d: Vector2 = s[2]
			var p: Vector2 = s[1] + d * Rules.PROJECTILE_SPEED * minf(time, range_t)
			if k == 0:
				first = Vector3(p.x, 0.85, p.y)
			if time <= range_t:
				data.append([k + 1, s[0], p.x, p.y, d.x, d.y, s[3]])
		fx.call("show_shots", data, DT)
	return first


func _crop_at(world: Vector3, size: Vector2i) -> Rect2i:
	var c := _cam.unproject_position(world)
	var r := Rect2i(Vector2i(c) - size / 2, size)
	r.position = r.position.clamp(Vector2i.ZERO, MATCH - size)
	return r


func _match_scene(shooter: String) -> void:
	_cam.fov = 50
	_cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_fighter(shooter, Vector3(-4.2, 0, 1.0), Vector2(0.94, 0.33), Fighter.State.SWING, 0.1)
	_fighter("panda" if shooter != "panda" else "bear", Vector3(5.6, 0, -1.2), Vector2(-0.9, 0.4))
	_fighter("tiger" if shooter != "tiger" else "rabbit", Vector3(1.0, 0, -2.6), Vector2(-0.3, 0.95))


func _match(animal: String, after: bool, boosts: int, t: float, size := CROP) -> Rect2i:
	_clear()
	_match_scene(animal)
	var fx := _new_fx(after)
	var dir := Vector2(0.94, 0.33)
	var at := _fly(fx, [[animal, Vector2(-3.3, 1.3), dir, boosts]], t)
	if t < 0.0:
		var spent := Rules.PROJECTILE_RANGE * dir + Vector2(-3.3, 1.3)
		at = Vector3(spent.x, 0.85, spent.y)
	return _crop_at(at, size)


## Flies right for 0.16 s, is Parried back (one boost) and flies 0.07 s more.
func _parried(animal: String) -> Rect2i:
	_clear()
	_match_scene(animal)
	var fx := _new_fx(true)
	var dir := Vector2(0.94, 0.33)
	var start := Vector2(-3.3, 1.3)
	var turn := _fly(fx, [[animal, start, dir, 0]], 0.16)
	var at := _fly(fx, [[animal, Vector2(turn.x, turn.z), -dir, 1]], 0.07)
	return _crop_at(at, CROP)


func _crowd(after: bool) -> Rect2i:
	_clear()
	_cam.fov = 50
	_cam.look_at_from_position(CAM_POS, CAM_LOOK)
	_fighter("tiger", Vector3(-5, 0, -2), Vector2(0.8, 0.6))
	_fighter("bear", Vector3(5, 0, -2.5), Vector2(-0.7, 0.7))
	_fighter("rabbit", Vector3(-4, 0, 4.5), Vector2(0.9, -0.4))
	_fighter("frog", Vector3(4.5, 0, 4), Vector2(-0.8, -0.6))
	var fx := _new_fx(after)
	var shots: Array = [["tiger", Vector2(-6.5, -3), Vector2(0.8, 0.6), 0],
		["bear", Vector2(7, -5), Vector2(-0.7, 0.7), 1],
		["rabbit", Vector2(-8, 5.5), Vector2(0.9, -0.4), 0],
		["frog", Vector2(8, 6), Vector2(-0.8, -0.6), 3],
		["duck", Vector2(0, -6.5), Vector2(0, 1), 0],
		["monkey", Vector2(-1, 8), Vector2(0.1, -1).normalized(), 2]]
	_fly(fx, shots, 0.3)
	return Rect2i(Vector2i.ZERO, MATCH)


## From above and behind the shot, after 0.2 s of flight.
func _close(animal: String, after: bool) -> Rect2i:
	_clear()
	var fx := _new_fx(after)
	var dir := Vector2(0.94, 0.33)
	var at := _fly(fx, [[animal, Vector2(-3.3, 1.3), dir, 0]], 0.2)
	var back := Vector3(-dir.x, 0, -dir.y)
	var side := Vector3(-dir.y, 0, dir.x)
	_cam.fov = 34
	_cam.look_at_from_position(at + back * 2.0 + side * 2.6 + Vector3(0, 3.2, 0), at + Vector3(0, -0.1, 0) - back * 0.15)
	return Rect2i(Vector2i.ZERO, CLOSE)


func _tick() -> void:
	_frame += 1
	if _job >= 0 and _frame < int(_jobs[_job][5]):
		return
	if _job >= 0 and String(_jobs[_job][1]) != "":
		var j: Array = _jobs[_job]
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var s: Array = _sheets[String(j[1])]
		var img := s[0] as Image
		var cols := int(s[1])
		var cell := s[2] as Vector2i
		var n := int(j[2])
		var part := shot.get_region(_crop) if _crop.size != Vector2i.ZERO else shot
		if part.get_size() != cell:
			part.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		img.blit_rect(part, Rect2i(Vector2i.ZERO, cell), Vector2i((n % cols) * cell.x, (n / cols) * cell.y))
	_job += 1
	if _job >= _jobs.size():
		_finish()
		return
	var job: Array = _jobs[_job]
	root.size = job[4] as Vector2i
	_crop = (job[0] as Callable).call()
	if _crop.size == root.size:
		_crop = Rect2i()
	var big := _crop.size == Vector2i.ZERO and root.size == MATCH
	_label.add_theme_font_size_override("font_size", 30 if big else (40 if root.size == CLOSE else 17))
	_label.add_theme_constant_override("outline_size", 8 if big else 6)
	_label.text = String(job[3])
	_label.position = Vector2(_crop.position) + Vector2(8, 4)
	_frame = 0


func _finish() -> void:
	var w := 2400
	var parts: Array[Image] = []
	var total := 0
	for k in _order:
		var img := _sheets[k][0] as Image
		img.save_png("%s/%s.png" % [_out, k])
		var c := img.duplicate() as Image
		c.resize(w, int(img.get_height() * w / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
		parts.append(c)
		total += c.get_height() + 12
	var index := Image.create(w, total, false, Image.FORMAT_RGB8)
	index.fill(Color("1c1815"))
	var y := 0
	for c in parts:
		index.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(0, y))
		y += c.get_height() + 12
	index.save_png(_out + "/index.png")
	print("projectile_review: sheets saved to ", _out)
	quit()
