class_name OctopusProps
extends Node3D
## The Giant Octopus's things on the deck (client only, look only;
## docs/boss-octopus.md, round 2), owned by OctopusBossView: its caddy crabs
## and the barrels it drives (followed by serial from the snapshot), the golf
## tee, pop-up words over the deck ("BLOCKED", "FORE!", "CLANG!"), the toxic
## ink puddles' bubbles and fumes and the fizz on fighters standing in it, the wake
## of a tentacle slithering along the hull, and the monocle popping off.
##
## Models: assets/bosses/octopus_props/crab.glb (clips Scuttle, Carry,
## Launched, Deliver), barrel.glb and tee.glb, each used when it loads, with a
## code model standing in until then. They are built at game size, origin at
## the foot, front -Z. The crab walks sideways, so its +X is turned along its
## path; it carries its club up (Carry) and, once it has handed the club over,
## plays Deliver (the club leaves its claws CRAB_HANDOFF s in), tips its cap
## and scuttles home to the bag empty-clawed (Scuttle, its `club` hidden). The
## barrel lies along its X and rolls about it; the tee's `seat` is where a
## teed barrel's centre sits. Its sounds go through the view's Sfx by
## name, skipped while missing (octopus_ink_bubble loops while ink lies about).

const PROPS := "res://assets/bosses/octopus_props/%s.glb"
const CRAB_COL := Color("e0582a")
const CRAB_DARK := Color("8c2a12")
## The code crab's size, so it reads from the top-down match camera.
const CRAB_SCALE := 1.5
## crab.glb's Deliver clip hands the club over this far in (s).
const CRAB_HANDOFF := 0.58
## crab.glb's looping clips (Godot imports glTF clips as one-shots).
const CRAB_LOOPS := ["Scuttle", "Carry", "Launched"]
## A crab that has delivered its club gives up scuttling home after this long (s).
const CRAB_HOME_MAX := 6.0
## barrel.glb's radius (its centre's height lying on the deck), and the code
## tee's seat: a teed barrel's centre this high over the deck.
const BARREL_MODEL_R := 0.49
const CODE_TEE_SEAT := 0.5 + Rules.OCTOPUS_BARREL_RADIUS
const BARREL_COL := Color("8a5a2b")
const HOOP_COL := Color("3a2a1e")
const INK_BUBBLE := Color(0.16, 0.05, 0.22)
const FUME := Color(0.55, 0.85, 0.35, 0.22)
const FIZZ := Color(0.75, 0.4, 1.0, 0.8)
## Seconds a pop-up word rises and fades over, how high over its spot it
## starts (m), how high "BLOCKED" starts (clear above a fighter's name tag,
## which tops out about 3 m up and stacks higher), and its outline (font pixels).
const POP_LIFE := 0.9
const POP_LIFT := 1.4
const POP_LIFT_HIGH := 5.5
const POP_OUTLINE := 26
## A pop-up within POP_STACK_NEAR m (across the deck) of one younger than
## POP_STACK_AGE s goes POP_STACK_GAP m (at font size 64) above it instead.
const POP_STACK_NEAR := 3.0
const POP_STACK_AGE := 0.6
const POP_STACK_GAP := 1.1
## Ink bubbles a second per metre of puddle, and the most at once.
const BUBBLE_RATE := 1.6
const BUBBLES_MAX := 60
## The ink's bubbling loop (dB, docs/audio.md), and the least gap between one
## fighter's acid fizzes (s).
const INK_LOOP_DB := -12.0
const SIZZLE_GAP := 0.4

var sfx: Sfx = null
var hazard: Hazard = null
var _crabs := {}     ## serial -> {"node", "anim", "club", "seen", "at", "home" (delivered: seconds since)}
var _barrels := {}   ## serial -> {"node", "roll", "seen"}
var _tee: Node3D
var _pops: Array[Dictionary] = []      ## {"node": Label3D, "age"}
var _bubbles: Array[Dictionary] = []   ## {"node", "age", "life", "size"}
var _fx: Array[Dictionary] = []        ## flying bits: {"node", "vel", "age", "life", "spin"}
var _wakes: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _bubble_mat: StandardMaterial3D
var _fume_mat: StandardMaterial3D
var _fizz_mat: StandardMaterial3D
var _foam_mat: StandardMaterial3D
var _wake_mat: StandardMaterial3D
var _gold: StandardMaterial3D
var _crab_scene: PackedScene = null
var _barrel_scene: PackedScene = null
var _bubble_carry := 0.0
var _tee_seat := CODE_TEE_SEAT
var _bag := Vector2.ZERO  ## where its crabs go home to (OctopusBoss.bag_point)
var _fighters: Array[Vector3] = []
var _sizzle_wait := PackedFloat32Array()  ## per fighter: seconds until its next fizz may sound


func _ready() -> void:
	_ensure()


## Builds its materials and pieces once (from _ready, or the first call).
func _ensure() -> void:
	if _tee != null:
		return
	_rng.seed = 818
	_bubble_mat = StandardMaterial3D.new()
	_bubble_mat.albedo_color = INK_BUBBLE
	_bubble_mat.metallic = 0.3
	_bubble_mat.roughness = 0.08
	_bubble_mat.rim_enabled = true
	_bubble_mat.rim = 0.6
	_bubble_mat.emission_enabled = true
	_bubble_mat.emission = Color(0.35, 0.1, 0.45)
	_bubble_mat.emission_energy_multiplier = 0.4
	_fume_mat = _alpha_mat(FUME)
	_fizz_mat = _alpha_mat(FIZZ)
	_foam_mat = _alpha_mat(Color(0.92, 0.97, 1.0, 0.7))
	_wake_mat = ModelKit.mat(Color("5a1838"))
	_gold = ModelKit.metal(Color("e6c15a"))
	_crab_scene = _scene("crab")
	_barrel_scene = _scene("barrel")
	_tee = _make_tee()
	_tee.visible = false
	add_child(_tee)
	for k in OctopusBoss.TENTACLES:
		var w := MeshInstance3D.new()
		w.mesh = ModelKit.sphere(1.0)
		w.material_override = _wake_mat
		w.scale = Vector3(0.9, 0.35, 1.6)
		w.top_level = true
		w.visible = false
		add_child(w)
		_wakes.append(w)


static func _scene(name: String) -> PackedScene:
	var path := PROPS % name
	return load(path) as PackedScene if ResourceLoader.exists(path) else null


func _alpha_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Where fighters stand now (for the ink's fizz on them).
func set_fighters(points: Array[Vector3]) -> void:
	_fighters = points


func _deck_y(p: Vector2) -> float:
	return hazard.ground_height(Vector3(p.x, 0.0, p.y)) if hazard != null else 0.0


func _cue(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sfx != null and sfx.has(sound):
		sfx.play(sound, volume_db, pitch)


# --- Each frame ---------------------------------------------------------------------

## s: the snapshot the view draws (OctopusBoss.to_snapshot), a / b the two it
## blends between at t.
func update(a: Array, b: Array, t: float, s: Array, delta: float) -> void:
	_ensure()
	_time += delta
	if b.size() < 32:
		return
	var h := Vector2(float(s[9]), float(s[10]))
	_bag = h - h.normalized() * (Rules.OCTOPUS_HEAD_RADIUS + Rules.OCTOPUS_BAG_OUT)
	_update_crabs(a[28] if a.size() >= 32 else b[28], b[28], t, delta)
	_update_barrels(a[29] if a.size() >= 32 else b[29], b[29], t, delta)
	_update_tee(s)
	_update_ink(s[20] as PackedFloat32Array, delta)
	_update_list(_pops, delta)
	_update_fx(delta)


func _find(flat: PackedFloat32Array, stride: int, serial: int) -> int:
	for i in range(0, flat.size() - stride + 1, stride):
		if int(flat[i]) == serial:
			return i
	return -1


# --- Caddy crabs -------------------------------------------------------------------

func _update_crabs(fa: PackedFloat32Array, fb: PackedFloat32Array, t: float, delta: float) -> void:
	for c: Dictionary in _crabs.values():
		c["seen"] = false
	for i in range(0, fb.size() - 5, 6):
		var serial := int(fb[i])
		var j := _find(fa, 6, serial)
		var pb := Vector2(fb[i + 2], fb[i + 3])
		var p := pb if j < 0 else Vector2(fa[j + 2], fa[j + 3]).lerp(pb, t)
		var st := int(fb[i + 1])
		if not _crabs.has(serial):
			_crabs[serial] = _make_crab()
		var c: Dictionary = _crabs[serial]
		if c.has("home"):
			continue  # delivered (a late snapshot): it is off home
		c["seen"] = true
		var n: Node3D = c["node"]
		var last: Vector2 = c.get("at", p)
		var moving := p.distance_to(last) > 0.002
		if moving:
			_turn_crab(c, p - last, delta)
		c["at"] = p
		var y := _deck_y(p)
		if st == OctopusBoss.Crab.FLY:
			var k := 1.0 - clampf(fb[i + 5] / Rules.OCTOPUS_CRAB_FLIGHT, 0.0, 1.0)
			y += 4.0 * k * (1.0 - k) * 3.5
			if c.get("anim") == null:
				n.rotate_x(delta * 14.0)  # the code crab tumbles; the model's Launched clip spins it
		else:
			n.rotation.x = 0.0
		n.position = Vector3(p.x, y, p.y)
		_crab_pose(c, st, moving, delta)
	for serial: int in _crabs.keys():
		var c: Dictionary = _crabs[serial]
		if c.has("home"):
			if _crab_home(c, delta):
				(c["node"] as Node3D).queue_free()
				_crabs.erase(serial)
		elif not bool(c["seen"]):
			(c["node"] as Node3D).queue_free()
			_crabs.erase(serial)


## Turns crab c to run along d: the model's +X (it walks sideways), the code
## crab's front (-Z).
func _turn_crab(c: Dictionary, d: Vector2, delta: float) -> void:
	if d.length() < 0.0001:
		return
	var n: Node3D = c["node"]
	var want := atan2(-d.y, d.x) if c.get("anim") != null else atan2(-d.x, -d.y)
	n.rotation.y = lerp_angle(n.rotation.y, want, 1.0 - exp(-12.0 * delta))


## Crab `serial` has handed its club to the tentacle at `to` (the
## octopus_crab_delivered event): it faces it and plays Deliver, then goes home.
func crab_delivered(serial: int, to: Vector2) -> void:
	if not _crabs.has(serial):
		return
	var c: Dictionary = _crabs[serial]
	if c.has("home"):
		return
	c["home"] = 0.0
	var n: Node3D = c["node"]
	var at: Vector2 = c.get("at", to)
	var d := to - at
	if d.length() > 0.01:
		n.rotation.y = atan2(-d.x, -d.y)  # its front (-Z) to the tentacle
	n.rotation.x = 0.0
	var anim: AnimationPlayer = c.get("anim")
	if anim != null and anim.has_animation("Deliver"):
		anim.speed_scale = 1.0
		anim.play("Deliver", 0.08)
	else:
		c["home"] = CRAB_HANDOFF  # no clip: it lets go at once
		_crab_club(c, false)


## A delivered crab: Deliver (the club gone at the hand-off), then Scuttle
## home to the bag; true once it is there (or gave up).
func _crab_home(c: Dictionary, delta: float) -> bool:
	var was := float(c["home"])
	var now := was + delta
	c["home"] = now
	if was < CRAB_HANDOFF and now >= CRAB_HANDOFF:
		_crab_club(c, false)
	var anim: AnimationPlayer = c.get("anim")
	var deliver := anim.get_animation("Deliver").length if anim != null and anim.has_animation("Deliver") else CRAB_HANDOFF
	if now < deliver:
		return false
	var at: Vector2 = c.get("at", _bag)
	var to := _bag - at
	if to.length() < 0.4 or now > CRAB_HOME_MAX:
		return true
	if anim != null and anim.current_animation != "Scuttle" and anim.has_animation("Scuttle"):
		anim.play("Scuttle", 0.12)
	_turn_crab(c, to, delta)
	at += to.normalized() * minf(to.length(), Rules.OCTOPUS_CRAB_SPEED * delta)
	c["at"] = at
	(c["node"] as Node3D).position = Vector3(at.x, _deck_y(at), at.y)
	if anim == null:
		_crab_pose(c, OctopusBoss.Crab.RUN, true, delta)
	return false


func _crab_club(c: Dictionary, on: bool) -> void:
	var club: Node3D = c.get("club")
	if club != null:
		club.visible = on


func _crab_pose(c: Dictionary, st: int, moving: bool, delta: float) -> void:
	var anim: AnimationPlayer = c.get("anim")
	if anim != null:
		# It carries its club up while it runs, waits with it, or is dazed.
		var clip := "Launched" if st == OctopusBoss.Crab.FLY else "Carry"
		if anim.has_animation(clip) and anim.current_animation != clip:
			anim.play(clip, 0.12)
		anim.speed_scale = 0.35 if st == OctopusBoss.Crab.DAZED else (1.0 if moving or st == OctopusBoss.Crab.FLY else 0.5)
		_crab_club(c, true)
		return
	# The code crab: legs scuttle while it runs, claws wave, dizzy when dazed.
	var legs: Array = c["legs"]
	for i in legs.size():
		var leg: Node3D = legs[i]
		leg.rotation.x = (0.5 * sin(_time * 22.0 + float(i) * 1.7)) if moving else 0.0
	var body: Node3D = c["body"]
	body.position.y = 0.32 + (0.04 * absf(sin(_time * 22.0)) if moving else 0.0)
	body.rotation.z = 0.25 * sin(_time * 9.0) if st == OctopusBoss.Crab.DAZED else 0.0


func _make_crab() -> Dictionary:
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	root.scale = Vector3.ONE * CRAB_SCALE
	if _crab_scene != null:
		root.scale = Vector3.ONE
		var inst := _crab_scene.instantiate() as Node3D
		root.add_child(inst)
		var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim != null:
			for clip: String in CRAB_LOOPS:
				if anim.has_animation(clip):
					anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		return {"node": root, "anim": anim, "club": inst.find_child("club", true, false) as Node3D, "seen": true}
	var body := Node3D.new()
	root.add_child(body)
	body.position.y = 0.32
	var shell := ModelKit.mat(CRAB_COL)
	var dark := ModelKit.mat(CRAB_DARK)
	ModelKit.part(body, ModelKit.sphere(0.42), shell, Vector3.ZERO, Vector3.ZERO, Vector3(1.25, 0.55, 1.0))
	var white := ModelKit.flat(Color("fff8ec"))
	var black := ModelKit.flat(Color("140b10"))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(body, ModelKit.cyl(0.03, 0.03, 0.25), dark, Vector3(side * 0.14, 0.24, -0.25))
		ModelKit.part(body, ModelKit.sphere(0.08), white, Vector3(side * 0.14, 0.38, -0.27))
		ModelKit.part(body, ModelKit.sphere(0.04), black, Vector3(side * 0.14, 0.39, -0.34))
		# A claw, held up.
		var claw := ModelKit.pivot(body, Vector3(side * 0.5, 0.05, -0.32), Vector3(0, 0, side * 0.4))
		ModelKit.part(claw, ModelKit.sphere(0.17), shell, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(1.0, 0.7, 1.3))
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var leg := ModelKit.pivot(body, Vector3(side * 0.42, -0.05, -0.15 + 0.17 * i), Vector3.ZERO)
			ModelKit.part(leg, ModelKit.box(Vector3(0.32, 0.05, 0.05)), dark, Vector3(side * 0.16, -0.1, 0),
				Vector3(0, 0, side * 0.6))
			legs.append(leg)
	# The spare club it carries, across its back.
	var club := ModelKit.pivot(body, Vector3(0, 0.25, 0.05), Vector3(0, 0.4, 0.35))
	ModelKit.part(club, ModelKit.cyl(0.035, 0.035, 1.5), ModelKit.metal(Color("d8d8e0")), Vector3.ZERO, Vector3(0, 0, PI / 2))
	ModelKit.part(club, ModelKit.box(Vector3(0.14, 0.18, 0.3)), ModelKit.metal(Color("d8d8e0")), Vector3(0.75, 0, 0.08))
	return {"node": root, "body": body, "legs": legs, "club": club, "seen": true}


# --- The tee and barrels -------------------------------------------------------------

func _make_tee() -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	var scene := _scene("tee")
	if scene != null:
		var tee := scene.instantiate() as Node3D
		root.add_child(tee)
		var seat := tee.find_child("seat", true, false) as Node3D
		if seat != null:
			_tee_seat = seat.position.y
		return root
	var white := ModelKit.mat(Color("f4f1e6"))
	ModelKit.part(root, ModelKit.cyl(0.05, 0.12, 0.45), white, Vector3(0, 0.22, 0))
	ModelKit.part(root, ModelKit.cyl(0.3, 0.18, 0.08), white, Vector3(0, 0.47, 0))
	return root


func _update_tee(s: Array) -> void:
	var tee: PackedFloat32Array = s[30]
	_tee.visible = s.size() >= 38 and (s[37] as PackedFloat32Array)[0] > 0.0 and tee.size() >= 2  # teed up (alongside its moves)
	if _tee.visible:
		var at := Vector2(tee[0], tee[1])
		_tee.position = Vector3(at.x, _deck_y(at), at.y)


func _update_barrels(fa: PackedFloat32Array, fb: PackedFloat32Array, t: float, delta: float) -> void:
	for c: Dictionary in _barrels.values():
		c["seen"] = false
	for i in range(0, fb.size() - 9, 10):
		var serial := int(fb[i])
		var j := _find(fa, 10, serial)
		var pb := Vector2(fb[i + 2], fb[i + 3])
		var p := pb if j < 0 else Vector2(fa[j + 2], fa[j + 3]).lerp(pb, t)
		var v := Vector2(fb[i + 4], fb[i + 5])
		var st := int(fb[i + 1])
		if not _barrels.has(serial):
			_barrels[serial] = {"node": _make_barrel(), "roll": 0.0}
		var c: Dictionary = _barrels[serial]
		c["seen"] = true
		var n: Node3D = c["node"]
		var lie := BARREL_MODEL_R if _barrel_scene != null else Rules.OCTOPUS_BARREL_RADIUS
		var y := _deck_y(p) + lie
		if st == OctopusBoss.Barrel.TEED:
			y = _deck_y(p) + _tee_seat  # on the tee
		elif st == OctopusBoss.Barrel.RETURNED or st == OctopusBoss.Barrel.SWATTED:
			y += 1.2 + 0.6 * sin(float(fb[i + 6]) * 8.0)  # golfed (or swatted): in the air
		elif float(fb[i + 6]) < 0.35:
			var k := float(fb[i + 6]) / 0.35
			y += 2.0 * k * (1.0 - k) * 2.0  # the drive's first hop
		n.position = Vector3(p.x, y, p.y)
		if v.length() > 0.1:
			n.rotation.y = atan2(v.x, v.y)
			c["roll"] = float(c["roll"]) + v.length() * delta / lie
		var inner: Node3D = n.get_child(0)
		inner.rotation.x = float(c["roll"])
	for serial: int in _barrels.keys():
		var c: Dictionary = _barrels[serial]
		if not bool(c["seen"]):
			(c["node"] as Node3D).queue_free()
			_barrels.erase(serial)


## A barrel lying on its side (its axis, X, across its roll), in a pivot
## spinning about X.
func _make_barrel() -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	var spin := Node3D.new()
	root.add_child(spin)
	if _barrel_scene != null:
		spin.add_child(_barrel_scene.instantiate())
		return root
	var r := Rules.OCTOPUS_BARREL_RADIUS
	ModelKit.part(spin, ModelKit.cyl(r * 0.92, r * 0.92, r * 2.2), ModelKit.mat(BARREL_COL), Vector3.ZERO, Vector3(0, 0, PI / 2))
	ModelKit.part(spin, ModelKit.cyl(r, r, r * 0.9), ModelKit.mat(BARREL_COL.lightened(0.08)), Vector3.ZERO, Vector3(0, 0, PI / 2))
	for x: float in [-0.8, -0.3, 0.3, 0.8]:
		ModelKit.part(spin, ModelKit.cyl(r * 0.97, r * 0.97, 0.07), ModelKit.mat(HOOP_COL), Vector3(x * r, 0, 0),
			Vector3(0, 0, PI / 2))
	# A painted stripe so its roll shows.
	ModelKit.part(spin, ModelKit.box(Vector3(r * 2.0, 0.1, 0.12)), ModelKit.mat(Color("d9c39a")), Vector3(0, r * 0.97, 0))
	return root


# --- Words over the deck ---------------------------------------------------------------

## A word that pops up `lift` m over `at` and rises as it fades: the bold
## display face in a thick dark outline, drawn over the fighters' name tags.
func pop(text: String, at: Vector3, col: Color, size := 64, lift := POP_LIFT) -> void:
	_ensure()
	var l := Label3D.new()
	l.text = text
	l.font = UiStyle.display_font()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.012
	l.font_size = size
	l.outline_size = POP_OUTLINE
	l.modulate = col
	l.outline_modulate = Color(0.05, 0.03, 0.04, 1.0)
	l.render_priority = 20
	l.outline_render_priority = 19
	l.top_level = true
	add_child(l)
	l.position = at + Vector3(0, lift, 0)
	# Stacked above any fresh pop-up close by, never drawn over it.
	for p: Dictionary in _pops:
		var other := p["node"] as Label3D
		var flat := Vector2(other.position.x - l.position.x, other.position.z - l.position.z)
		if float(p["age"]) < POP_STACK_AGE and flat.length() < POP_STACK_NEAR \
				and absf(other.position.y - l.position.y) < POP_STACK_GAP * float(size) / 64.0:
			l.position.y = other.position.y + POP_STACK_GAP * float(size + other.font_size) / 128.0
	_pops.append({"node": l, "age": 0.0})


func _update_list(list: Array[Dictionary], delta: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var p: Dictionary = list[i]
		p["age"] = float(p["age"]) + delta
		var k := float(p["age"]) / POP_LIFE
		var l: Label3D = p["node"]
		if k >= 1.0:
			l.queue_free()
			list.remove_at(i)
			continue
		l.position.y += delta * 1.6
		var pop_in := clampf(float(p["age"]) / 0.08, 0.0, 1.0)
		l.scale = Vector3.ONE * lerpf(1.6, 1.0, pop_in)
		l.modulate.a = 1.0 - maxf(0.0, (k - 0.55) / 0.45)
		l.outline_modulate.a = l.modulate.a


# --- Toxic ink ---------------------------------------------------------------------------

## Bubbles rise and pop on every puddle (faster as it dries, fizzing away),
## with faint sickly fumes; fighters standing in it fizz; its loop plays.
func _update_ink(ink: PackedFloat32Array, delta: float) -> void:
	var total := 0.0
	var fizzing := false
	var in_ink: Array[bool] = []
	in_ink.resize(_fighters.size())
	in_ink.fill(false)
	for i in range(0, ink.size() - 4, 5):
		var c := Vector2(ink[i], ink[i + 1])
		var r := ink[i + 2]
		var left := ink[i + 3]
		var drying := 1.0 + 2.0 * (1.0 - clampf(left / 2.0, 0.0, 1.0))
		_bubble_carry += r * 1.5 * BUBBLE_RATE * drying * delta
		total += r
		while _bubble_carry >= 1.0 and _bubbles.size() < BUBBLES_MAX:
			_bubble_carry -= 1.0
			var p := c + Vector2.from_angle(_rng.randf() * TAU) * r * 0.85 * sqrt(_rng.randf())
			_bubble(Vector3(p.x, _deck_y(p) + 0.05, p.y), _rng.randf_range(0.12, 0.32), _bubble_mat)
		for n in _fighters.size():
			var f := _fighters[n]
			if c.distance_to(Vector2(f.x, f.z)) <= r + 0.3:
				fizzing = true
				in_ink[n] = true
				if _rng.randf() < delta * 14.0:
					var o := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.1, 0.5)
					_fling(Vector3(f.x + o.x, f.y + 0.2, f.z + o.y), Vector3(o.x, _rng.randf_range(1.5, 3.0), o.y),
						ModelKit.sphere(0.07), _fizz_mat, 0.5)
	_bubble_carry = minf(_bubble_carry, 1.0)
	if sfx != null and total > 0.0:
		sfx.play_loop("octopus_ink_bubble", 0.3, INK_LOOP_DB + (2.0 if fizzing else 0.0))
	# The acid fizz on each fighter it is eating at, at most every SIZZLE_GAP s.
	_sizzle_wait.resize(_fighters.size())
	for n in _fighters.size():
		_sizzle_wait[n] = maxf(0.0, _sizzle_wait[n] - delta)
		if in_ink[n] and _sizzle_wait[n] <= 0.0:
			_sizzle_wait[n] = SIZZLE_GAP
			_cue("octopus_ink_sizzle", -3.0, _rng.randf_range(0.92, 1.08))
	for i in range(_bubbles.size() - 1, -1, -1):
		var bub: Dictionary = _bubbles[i]
		bub["age"] = float(bub["age"]) + delta
		var k := float(bub["age"]) / float(bub["life"])
		var n: MeshInstance3D = bub["node"]
		if k >= 1.0:
			# Pop: a wisp of fumes.
			if _rng.randf() < 0.5:
				_fling(n.position + Vector3(0, 0.1, 0), Vector3(_rng.randf_range(-0.2, 0.2), 0.7, _rng.randf_range(-0.2, 0.2)),
					ModelKit.sphere(0.25), _fume_mat, 1.1, 1.8)
			n.queue_free()
			_bubbles.remove_at(i)
			continue
		n.scale = Vector3.ONE * float(bub["size"]) * (0.3 + 0.9 * k) * Vector3(1.0, 0.7, 1.0)


## The ink blob splats: glossy black gobbets thrown out all round, falling
## back onto the planks.
func ink_splat(at: Vector3) -> void:
	_ensure()
	for i in 14:
		var d := Vector2.from_angle(TAU * float(i) / 14.0 + _rng.randf_range(-0.2, 0.2)) * _rng.randf_range(2.5, 5.5)
		_fling(at + Vector3(0, 0.2, 0), Vector3(d.x, _rng.randf_range(2.5, 5.0), d.y), ModelKit.sphere(_rng.randf_range(0.12, 0.24)),
			_bubble_mat, 0.45, -0.4, true)


func _bubble(at: Vector3, size: float, mat: Material) -> void:
	var n := MeshInstance3D.new()
	n.mesh = ModelKit.sphere(1.0)
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true
	add_child(n)
	n.position = at
	n.scale = Vector3.ONE * size * 0.3
	_bubbles.append({"node": n, "age": 0.0, "life": _rng.randf_range(0.45, 1.1), "size": size})


# --- Flying bits ---------------------------------------------------------------------------

func _fling(at: Vector3, vel: Vector3, mesh: Mesh, mat: Material, life: float, grow := 0.0, fall := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true
	add_child(n)
	n.position = at
	_fx.append({"node": n, "vel": vel, "age": 0.0, "life": life, "grow": grow, "fall": fall})
	return n


func _update_fx(delta: float) -> void:
	for i in range(_fx.size() - 1, -1, -1):
		var d: Dictionary = _fx[i]
		var n: MeshInstance3D = d["node"]
		d["age"] = float(d["age"]) + delta
		var k := float(d["age"]) / float(d["life"])
		if k >= 1.0:
			n.queue_free()
			_fx.remove_at(i)
			continue
		var v: Vector3 = d["vel"]
		if bool(d["fall"]):
			v.y -= 16.0 * delta
			n.rotate_x(delta * 11.0)
			n.rotate_z(delta * 7.0)
		d["vel"] = v
		n.position += v * delta
		n.scale = Vector3.ONE * (1.0 + float(d["grow"]) * k)
		n.transparency = k if not bool(d["fall"]) else maxf(0.0, (k - 0.7) / 0.3)


## The monocle pops off its face (a big clash), spinning away.
func fling_monocle(from: Vector3) -> void:
	_ensure()
	var v := Vector3(_rng.randf_range(-2.5, 2.5), 8.0, _rng.randf_range(2.0, 4.0))
	var n := _fling(from, v, ModelKit.torus(0.3, 0.38), _gold, 1.6, 0.0, true)
	n.rotation = Vector3(PI / 2, 0, 0)


## Sea foam and spray where a tentacle breaks the water.
func splash(at: Vector3, count: int) -> void:
	_ensure()
	for i in count:
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.5, 2.0)
		_fling(at, Vector3(d.x, _rng.randf_range(3.0, 6.0), d.y), ModelKit.sphere(0.18), _foam_mat, 0.6, 1.2, true)


## The bulge of tentacle k slithering along the hull just outside the rail
## (hidden when `on` is false), throwing a little foam as it goes.
func wake(k: int, at: Vector2, on: bool, delta: float) -> void:
	_ensure()
	if k >= _wakes.size():
		return
	var w := _wakes[k]
	w.visible = on
	if not on:
		return
	var out := at.normalized() if at.length() > 0.01 else Vector2.DOWN
	var p := at + out * 0.9
	w.position = Vector3(p.x, -0.55 + 0.12 * sin(_time * 10.0 + float(k)), p.y)
	w.rotation.y = atan2(out.x, out.y)
	if _rng.randf() < delta * 18.0:
		splash(Vector3(p.x, -0.2, p.y), 1)
