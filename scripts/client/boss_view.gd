class_name BossView
extends Node3D
## How the Boss looks (client only, look only; ADR 0014). Draws the
## snapshot's "boss" array (Boss.to_snapshot), between the last two snapshots
## like a fighter. For the Giant Boar: its model, assets/bosses/boar.glb with
## its clips (Idle, Windup, Charge, Crash, Stunned, Defeated), or a simple code
## model if that will not load; the charge lane painted on the ground while it
## winds up (cinnabar, filling in as the charge nears) with the stump it will
## hit ringed in jade; dust when it skids or crashes; stars while it is Stunned;
## a flash when it is struck.

const MODEL := "res://assets/bosses/%s.glb"
## The clip for each BoarBoss.Act, and whether it loops.
const CLIPS := ["Idle", "Windup", "Charge", "Charge", "Crash", "Stunned", "Idle", "Defeated"]
const LOOPS := ["Idle", "Charge", "Stunned"]
## Effect anchors on the model's bones (the "heavy brute" boar): dizzy stars
## this far from the Skull while Stunned.
const SKULL_BONE := "Skull"
const STARS_FROM_SKULL := Vector3(0.0, 0.75, -0.3)
const BLEND := 0.15
const LANE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.8, 0.14, 0.08, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.78, 0.35, 1.0);
uniform float power = 0.0;
uniform float fill = 0.0;
uniform float flow = 0.0;
uniform float length_m = 10.0;
void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float along = UV.y;
	float edge = smoothstep(1.0, 0.86, across);
	float rim = smoothstep(0.72, 0.92, across) * edge;
	float c = fract(along * length_m / 1.6 + flow - across * 0.35);
	float chevron = smoothstep(0.0, 0.08, c) * smoothstep(0.42, 0.3, c) * smoothstep(0.95, 0.6, across);
	float filled = step(1.0 - fill, 1.0 - along);
	vec3 col = mix(tint.rgb, hot.rgb, filled * 0.55 + chevron * 0.25);
	ALBEDO = col;
	ALPHA = power * clamp(0.2 * edge + 0.55 * rim + 0.5 * chevron * edge + 0.22 * filled * edge, 0.0, 0.92);
}
"""

var kind: String = ""
var sfx: Sfx = null
var _body: Node3D  ## turns with the facing; holds the model
var _model: Node3D
var _anim: AnimationPlayer = null
var _skull: BoneAttachment3D = null  ## follows the Skull bone, if the model has one
var _clip: String = ""
var _act: int = -1
var _code_parts: Dictionary = {}  ## the code model's moving parts, if it is the code model
var _lane: MeshInstance3D
var _lane_mat: ShaderMaterial
var _bait: MeshInstance3D  ## the jade ring on the stump the lane ends at
var _bait_mat: StandardMaterial3D
var _stars: Node3D
var _shadow: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _flash := 0.0
var _shake := 0.0
var _time := 0.0
var _yaw := 0.0
var _windup := 0.0  ## this wind-up's length, from the snapshot
var _placed := false
var _dust: Array[Dictionary] = []  ## {"node", "vel", "age", "life", "grow"}
var _dust_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


## A Boss with its own view script (the rest are drawn by this one).
const VIEWS := {"ai": "res://scripts/client/ai_boss_view.gd"}


static func make(boss_kind: String) -> BossView:
	var v: BossView = null
	if VIEWS.has(boss_kind):
		v = (load(String(VIEWS[boss_kind])) as GDScript).new() as BossView
	if v == null:
		v = BossView.new()
	v.kind = boss_kind
	v.name = "Boss"
	v._build()
	return v


func _build() -> void:
	_rng.seed = 909
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_model = _load_model()
	if _model == null:
		_model = _code_model()
	_body.add_child(_model)
	_set_overlay(_model)
	# A soft dark shadow under it, so it sits on the floor from far up.
	_shadow = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 32
	_shadow.mesh = disc
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.03, 0.04, 0.02, 0.38)
	_shadow.material_override = sm
	_shadow.scale = Vector3(Rules.BOAR_HALF_WIDTH * 1.25, 1.0, Rules.BOAR_HALF_LENGTH * 1.05)
	_shadow.position.y = 0.025
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_shadow)
	# The charge lane, flat on the ground in world space (not turned with the body).
	_lane = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_lane.mesh = plane
	var sh := Shader.new()
	sh.code = LANE_SHADER
	_lane_mat = ShaderMaterial.new()
	_lane_mat.shader = sh
	_lane.material_override = _lane_mat
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lane.visible = false
	add_child(_lane)
	_lane.top_level = true
	_bait = MeshInstance3D.new()
	_bait.mesh = ModelKit.torus(Rules.STUMP_RADIUS + 0.15, Rules.STUMP_RADIUS + 0.4)
	_bait_mat = StandardMaterial3D.new()
	_bait_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bait_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bait_mat.albedo_color = Color("8ff0c4")
	_bait.material_override = _bait_mat
	_bait.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bait.top_level = true
	_bait.visible = false
	add_child(_bait)
	# Stars round its head while Stunned.
	_stars = Node3D.new()
	_stars.visible = false
	add_child(_stars)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color("ffd76a")
	for i in 4:
		var star := MeshInstance3D.new()
		star.mesh = ModelKit.star_mesh(0.22, 0.06)
		star.material_override = gold
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stars.add_child(star)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.86, 0.8, 0.66, 0.55)
	_wood_mat = ModelKit.mat(Color("d9c48a"))


## The .glb model, centred on its footprint, with its clips set to loop where
## they should; null if it will not load (the code model stands in).
func _load_model() -> Node3D:
	var path := MODEL % kind
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("BossView: %s does not load; the code model stands in" % path)
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null or not _anim.has_animation("Idle"):
		push_error("BossView: %s has no clips; the code model stands in" % path)
		inst.free()
		_anim = null
		return null
	for clip: String in LOOPS:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	# Its footprint's middle on the Boss's centre (the sim's body is symmetric).
	var box := AABB()
	var first := true
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		box = mi.get_aabb() if first else box.merge(mi.get_aabb())
		first = false
	var holder := Node3D.new()
	holder.add_child(inst)
	holder.scale = Vector3.ONE * Rules.BOAR_MODEL_SCALE
	if not first:
		inst.position = Vector3(-box.get_center().x, 0.0, -box.get_center().z)
	var skeleton: Skeleton3D = null
	for n in inst.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
	if skeleton != null and skeleton.find_bone(SKULL_BONE) >= 0:
		_skull = BoneAttachment3D.new()
		_skull.bone_name = SKULL_BONE
		skeleton.add_child(_skull)
	return holder


## A plain boar of primitives: a bristly brown barrel of a body, a wedge of a
## head with ivory tusks, four stubby legs and a tuft of a tail. Nose along -Z.
func _code_model() -> Node3D:
	var root := Node3D.new()
	var hide := ModelKit.mat(Color("6b4232"))
	var dark := ModelKit.mat(Color("3e2a2a"))
	var snout := ModelKit.mat(Color("c58a72"))
	var ivory := ModelKit.mat(Color("f4e8c8"))
	var hl := Rules.BOAR_HALF_LENGTH
	var hw := Rules.BOAR_HALF_WIDTH
	var body := ModelKit.pivot(root, Vector3(0, 1.0, 0.1))
	ModelKit.part(body, ModelKit.sphere(1.0), hide, Vector3.ZERO, Vector3.ZERO, Vector3(hw * 0.95, 0.85, hl * 0.72))
	ModelKit.part(body, ModelKit.sphere(1.0), dark, Vector3(0, 0.55, -0.2), Vector3.ZERO, Vector3(0.35, 0.3, hl * 0.6))
	var head := ModelKit.pivot(root, Vector3(0, 0.95, -hl + 0.55))
	ModelKit.part(head, ModelKit.sphere(0.6), hide, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.95, 1.15))
	ModelKit.part(head, ModelKit.cyl(0.26, 0.32, 0.4), snout, Vector3(0, -0.12, -0.62), Vector3(PI / 2, 0, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(head, ModelKit.cyl(0.03, 0.08, 0.5), ivory, Vector3(side * 0.3, -0.05, -0.62),
			Vector3(-0.9, 0, side * 0.5))
		ModelKit.part(head, ModelKit.sphere(0.07), ModelKit.mat(Color("1b1414")), Vector3(side * 0.28, 0.22, -0.4))
		ModelKit.part(head, ModelKit.cyl(0.02, 0.16, 0.3), dark, Vector3(side * 0.35, 0.55, 0.0), Vector3(0, 0, side * 0.4))
		for end: float in [-1.0, 1.0]:
			ModelKit.part(root, ModelKit.cyl(0.16, 0.13, 0.75), dark, Vector3(side * hw * 0.55, 0.37, end * hl * 0.45))
	ModelKit.part(root, ModelKit.cyl(0.03, 0.06, 0.4), dark, Vector3(0, 1.2, hl - 0.15), Vector3(-0.6, 0, 0))
	_code_parts = {"body": body, "head": head}
	return root


func _set_overlay(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = _flash_mat
	for c in node.get_children():
		_set_overlay(c)


## Draws the Boss between snapshots a and b (their "boss" arrays) at t.
func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 9:
		visible = false
		return
	visible = true
	if a.size() < 9:
		a = b
	var src: Array = b if t > 0.5 else a
	var act := int(src[5])
	var at := Vector3(lerpf(float(a[1]), float(b[1]), t), 0.0, lerpf(float(a[2]), float(b[2]), t))
	var facing := Vector2(float(a[3]), float(a[4])).slerp(Vector2(float(b[3]), float(b[4])), t)
	var want := atan2(-facing.x, -facing.y)
	if not _placed:
		_yaw = want
		_placed = true
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-18.0 * delta))
	position = at
	_body.rotation.y = _yaw
	_windup = float(src[16]) if src.size() > 16 else 0.0
	_play_act(act)
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color.a = 0.28 * _flash
	_shadow.visible = act != BoarBoss.Act.DEFEATED
	_update_lane(src, act, delta)
	_update_stars(act, delta)
	_update_dust(delta)
	if not _code_parts.is_empty():
		_pose_code(act, float(src[6]))


func _play_act(act: int) -> void:
	if _anim == null:
		_act = act
		return
	var clip: String = CLIPS[clamp(act, 0, CLIPS.size() - 1)]
	if not _anim.has_animation(clip):
		clip = "Idle"
	# The Crash plays out in full before the dizzy loop, however long the clip is.
	if clip == "Stunned" and _clip == "Crash" and _anim.is_playing() \
			and _anim.current_animation_position < _anim.current_animation_length - 0.01:
		clip = "Crash"
	if clip != _clip:
		_anim.play(clip, BLEND)
		_clip = clip
	# A skid winds the gallop down; backing off plays the idle a little slow.
	_anim.speed_scale = 0.55 if act == BoarBoss.Act.SKID else (0.8 if act == BoarBoss.Act.BACKOFF else 1.0)
	if clip == "Windup" and _windup > 0.0:
		# One wind-up clip stretched over the wind-up, however long it is now.
		_anim.speed_scale = _anim.get_animation("Windup").length / _windup
	if act != _act and clip in ["Crash", "Defeated"]:
		_anim.seek(0.0, true)
	_act = act


## The code model's few moves: a crouch and paw while winding up, a bob at
## the gallop, a head toss when it crashes, a slump while Stunned, on its side
## when Defeated.
func _pose_code(act: int, act_time: float) -> void:
	var body: Node3D = _code_parts["body"]
	var head: Node3D = _code_parts["head"]
	body.rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO
	match act:
		BoarBoss.Act.WINDUP:
			body.rotation.x = -0.08
			head.rotation.x = 0.25 + 0.06 * sin(act_time * 18.0)
			_model.position.y = -0.06
		BoarBoss.Act.CHARGE, BoarBoss.Act.SKID:
			_model.position.y = absf(sin(act_time * 16.0)) * 0.18
			head.rotation.x = 0.3
		BoarBoss.Act.CRASH:
			head.rotation.x = -0.5
		BoarBoss.Act.STUNNED:
			head.rotation.x = 0.35
			head.rotation.z = 0.2 * sin(act_time * 3.0)
		BoarBoss.Act.DEFEATED:
			_model.rotation.z = minf(act_time * 3.0, 1.0) * PI * 0.5
			_model.position.y = 0.3


func _update_lane(s: Array, act: int, delta: float) -> void:
	var live := act == BoarBoss.Act.WINDUP or act == BoarBoss.Act.CHARGE or act == BoarBoss.Act.SKID
	if not live or s.size() < 17:
		_lane.visible = false
		_bait.visible = false
		return
	var from := Vector2(float(s[9]), float(s[10]))
	var end := Vector2(float(s[11]), float(s[12]))
	var dir := Vector2(float(s[3]), float(s[4])).normalized()
	var stump := int(s[13])
	var windup := maxf(float(s[16]), 0.01)
	# From its rump to where its nose will stop, as wide as it is.
	var a := from - dir * Rules.BOAR_HALF_LENGTH
	var b := end + dir * Rules.BOAR_HALF_LENGTH
	var length := maxf(a.distance_to(b), 0.1)
	var mid := (a + b) * 0.5
	var side := Vector2(-dir.y, dir.x)
	var width := Rules.BOAR_HALF_WIDTH * 2.0 + 0.3
	_lane.transform = Transform3D(Basis(Vector3(side.x, 0, side.y) * width, Vector3.UP,
		Vector3(dir.x, 0, dir.y) * length), Vector3(mid.x, 0.035, mid.y))
	var progress := clampf(float(s[6]) / windup, 0.0, 1.0) if act == BoarBoss.Act.WINDUP else 1.0
	var power := lerpf(0.45, 1.0, progress) if act == BoarBoss.Act.WINDUP else 0.75
	if act == BoarBoss.Act.WINDUP and float(s[6]) > windup - Rules.BOAR_LOCK_TIME:
		power *= 0.85 + 0.15 * sin(_time * 40.0)  # locked: it flickers
	_lane_mat.set_shader_parameter("power", power)
	_lane_mat.set_shader_parameter("fill", progress)
	_lane_mat.set_shader_parameter("length_m", length)
	_lane_mat.set_shader_parameter("flow", -_time * (1.5 if act == BoarBoss.Act.WINDUP else 4.0))
	_lane.visible = true
	_bait.visible = stump >= 0 and stump < Rules.STUMP_SPOTS.size()
	if _bait.visible:
		var c: Vector2 = Rules.STUMP_SPOTS[stump]
		var pulse := 1.0 + 0.08 * sin(_time * 9.0)
		_bait.transform = Transform3D(Basis().scaled(Vector3(pulse, 1.0, pulse)), Vector3(c.x, 0.06, c.y))
		_bait_mat.albedo_color.a = 0.5 + 0.35 * progress


func _update_stars(act: int, delta: float) -> void:
	var dizzy := act == BoarBoss.Act.STUNNED or act == BoarBoss.Act.CRASH
	_stars.visible = dizzy
	if not dizzy:
		return
	var head := Vector3(0, 2.35, 0) + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -Rules.BOAR_HALF_LENGTH * 0.55)
	if _skull != null and _skull.is_inside_tree():
		head = to_local(_skull.global_transform * (STARS_FROM_SKULL / Rules.BOAR_MODEL_SCALE))
	var n := _stars.get_child_count()
	for i in n:
		var star := _stars.get_child(i) as Node3D
		var ang := _time * 3.2 + TAU * float(i) / float(n)
		star.position = head + Vector3(cos(ang) * 0.75, 0.12 * sin(ang * 2.0), sin(ang) * 0.75)
		star.rotation = Vector3(0.4, _time * 5.0 + i, 0)


## A snapshot event of the Boss's (BoarBoss's, RoundSim._strike_boss's).
func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"boss_hit":
			var dmg := float(ev.get("dmg", 0.0))
			_flash = 1.0 if bool(ev.get("stun", false)) else 0.35
			if bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.7)
				_shake = maxf(_shake, clampf(dmg / 60.0, 0.06, 0.3))
			else:
				_play("brace", -6.0, 0.7)  # a dull thud off its hide
		"boar_windup":
			_play("swing_charge", -6.0, 0.45)
		"boar_charge":
			_play("intro_rush_short", -3.0, 0.8)
			_play("twist_gong", -9.0, 1.9)  # the bell on its harness rings as it sets off
			_shake = maxf(_shake, 0.08)
		"boar_skid":
			_play("knockback", -6.0, 0.6)
			_puff(Vector3(float(ev["x"]), 0.1, float(ev["z"])), 10, 2.5)
		"boar_crash":
			var at := Vector3(float(ev["x"]), 0.0, float(ev["z"])) \
				+ Vector3(float(ev["fx"]), 0.0, float(ev["fz"])) * Rules.BOAR_HALF_LENGTH
			_play("impact_thud", 2.0, 0.6)
			_play("tile_smash", -4.0, 0.7)
			_shake = maxf(_shake, 0.45 if bool(ev.get("split", false)) else 0.32)
			_puff(at + Vector3(0, 0.4, 0), 16, 4.0)
			_splinters(at + Vector3(0, 0.6, 0), 14 if bool(ev.get("split", false)) else 7)
		"boar_bump":
			# No run-up: a dull bump against the stump, nothing more.
			_play("impact_thud", -5.0, 0.9)
			_puff(Vector3(float(ev["x"]), 0.3, float(ev["z"]))
				+ Vector3(float(ev["fx"]), 0.0, float(ev["fz"])) * Rules.BOAR_HALF_LENGTH, 6, 2.0)
		"boar_stunned":
			_play("smash_twinkle", -6.0, 0.8)
		"boar_hit":
			_play("hit_full", 0.0, 0.6)
			_shake = maxf(_shake, 0.3)
		"boss_defeated":
			_play("smash_whistle", -2.0, 0.6)
			_shake = maxf(_shake, 0.5)


## Camera shake this view asks for since the last call.
func take_shake() -> float:
	var s := _shake
	_shake = 0.0
	return s


func _play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sfx != null:
		sfx.play(sound, volume_db, pitch)


func _puff(at: Vector3, count: int, speed: float) -> void:
	for i in count:
		var n := MeshInstance3D.new()
		n.mesh = ModelKit.sphere(0.25)
		n.material_override = _dust_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.top_level = true
		add_child(n)
		n.position = at
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.4, 1.0) * speed
		_dust.append({"node": n, "vel": Vector3(d.x, _rng.randf_range(0.5, 1.5), d.y), "age": 0.0,
			"life": _rng.randf_range(0.5, 0.9), "grow": 2.2, "drag": 3.0})


func _splinters(at: Vector3, count: int) -> void:
	for i in count:
		var n := MeshInstance3D.new()
		n.mesh = ModelKit.box(Vector3(0.06, 0.06, _rng.randf_range(0.25, 0.5)))
		n.material_override = _wood_mat
		n.top_level = true
		add_child(n)
		n.position = at
		n.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(2.0, 5.0)
		_dust.append({"node": n, "vel": Vector3(d.x, _rng.randf_range(3.0, 6.0), d.y), "age": 0.0,
			"life": _rng.randf_range(0.7, 1.1), "grow": 0.0, "drag": 0.0, "fall": true})


func _update_dust(delta: float) -> void:
	for i in range(_dust.size() - 1, -1, -1):
		var d: Dictionary = _dust[i]
		var n: MeshInstance3D = d["node"]
		d["age"] = float(d["age"]) + delta
		var k := float(d["age"]) / float(d["life"])
		if k >= 1.0:
			n.queue_free()
			_dust.remove_at(i)
			continue
		var v: Vector3 = d["vel"]
		if bool(d.get("fall", false)):
			v.y -= 18.0 * delta
			n.rotate_x(delta * 9.0)
		else:
			v = v * exp(-float(d["drag"]) * delta)
		d["vel"] = v
		n.position += v * delta
		if n.position.y < 0.03:
			n.position.y = 0.03
		var g := 1.0 + float(d["grow"]) * k
		n.scale = Vector3.ONE * g
		if not bool(d.get("fall", false)):
			n.transparency = k
