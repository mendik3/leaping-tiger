class_name AiShotFx
extends Node3D
## How the Giant AI's shots look (client only, look only; ADR 0015): glowing
## projectiles drawn from a few MultiMeshes with shared shader materials, so
## a full pool of Rules.AI_SHOT_MAX shots costs a handful of draw calls and no
## material is made per shot or per frame.
##
## Each shot is an orb at chest height (a white-hot centre inside a rim-lit
## shell of its colour), a pulsing additive halo round it, a fading trail
## behind it, its glyph or command riding just above, and a thin ring on the
## floor exactly its size in the rules (where it hits reads from above).
## Colour by kind: glyphs amber, commands orange, Lock-on shots hot crimson,
## and a shot Parried back turns jade-white, bigger and brighter. On top:
## muzzle flashes as shots leave its screen, flashes and spark bursts where
## shots hit or are Parried. Every glow is far above the environment's glow
## threshold, so it blooms; the cores stay small so fighters, Telegraphs and
## safe lanes keep reading.

const HEIGHT := 0.8           ## an orb's height above the floor (m)
const ORB_SCALE := 1.2        ## an orb's radius against its hit radius in the rules
const HALO_SCALE := 5.0       ## a halo's width against the orb's radius
const TRAIL_TIME := 0.24      ## a trail is as long as this many seconds of flight
const TRAIL_WIDTH := 0.85     ## against the orb's diameter
const LABEL_RISE := 0.45      ## a glyph's height above its orb's top
const MAX_FX := 64            ## flashes alive at once
const MAX_SPARKS := 160       ## sparks alive at once
## Base colours by kind (sRGB), and how hot each burns.
const GLYPH := Color(1.0, 0.74, 0.2)
const COMMAND := Color(1.0, 0.4, 0.12)
const LOCK := Color(1.0, 0.12, 0.3)
const BACK := Color(0.4, 1.0, 0.78)
const ENERGY := {AiBoss.Shot.GLYPH: 1.0, AiBoss.Shot.COMMAND: 1.15, AiBoss.Shot.LOCK: 1.35}
const BACK_ENERGY := 1.8
const GLYPHS := ["{", "}", "#", "$", "%", ";", "0", "1", "<", "/", "*", "@", "=", "?", "&", "!"]

const ORB_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
varying vec4 tint;
varying vec4 extra;
void vertex() {
	tint = COLOR;
	extra = INSTANCE_CUSTOM;
}
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	float core = pow(facing, 9.0);
	// Lit from above: a darker underside, so it reads as a ball.
	float shade = 0.55 + 0.45 * clamp(dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz) * 0.5 + 0.5, 0.0, 1.0);
	float pulse = 0.88 + 0.12 * sin(TIME * 17.0 + extra.x * 6.2832);
	// A slow swirl over the shell, so it reads as a lit body, not a flat disc.
	float swirl = 0.85 + 0.15 * sin(dot(NORMAL, vec3(5.0, 3.0, 4.0)) + TIME * 9.0 + extra.x * 3.0);
	vec3 hot = mix(tint.rgb, vec3(1.0), 0.6);
	vec3 col = tint.rgb * 0.9 * swirl * shade + hot * core * 2.2 + tint.rgb * rim * 2.4;
	ALBEDO = col * pulse * extra.y;
}
"""
const HALO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;
varying vec4 extra;
void vertex() {
	tint = COLOR;
	extra = INSTANCE_CUSTOM;
	// Face the camera, keeping the instance's size.
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s,
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float pulse = 1.0 - extra.z * 0.25 + extra.z * 0.25 * sin(TIME * 11.0 + extra.x * 6.2832);
	float glow = exp(-r * r * 3.2) * pulse;
	// extra.w: a shock ring (flashes) instead of a soft glow.
	float ring = smoothstep(0.62, 0.8, r) * smoothstep(1.0, 0.82, r);
	float a = mix(glow, ring + glow * 0.4, extra.w) * smoothstep(1.0, 0.9, r);
	ALBEDO = tint.rgb * extra.y;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
"""
const STREAK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;
varying vec4 extra;
void vertex() {
	tint = COLOR;
	extra = INSTANCE_CUSTOM;
}
void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float along = UV.x;  // 0 at the tail, 1 at the head
	float core = exp(-across * across * 7.0);
	float hot = exp(-across * across * 40.0) * along;
	float fade = pow(along, 1.5);
	ALBEDO = (tint.rgb + vec3(hot * 1.2)) * extra.y;
	ALPHA = clamp(core * fade * tint.a, 0.0, 1.0);
}
"""
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.78, 0.9, r) * smoothstep(1.0, 0.92, r);
	float fill = (1.0 - smoothstep(0.0, 0.9, r)) * 0.22;
	ALBEDO = tint.rgb;
	ALPHA = clamp((ring + fill) * tint.a, 0.0, 1.0);
}
"""

var _orbs: MultiMesh
var _halos: MultiMesh
var _streaks: MultiMesh
var _rings: MultiMesh
var _labels: Array[Label3D] = []
var _born: Dictionary = {}       ## shot serial -> _time it was first drawn
var _kind_seen: Dictionary = {}  ## shot serial -> its kind when last drawn
var _fx: Array[Dictionary] = []      ## flashes: {"at", "col", "size", "age", "life", "ring"}
var _sparks: Array[Dictionary] = []  ## {"at", "vel", "col", "age", "life"}
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 9001
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 7
	_orbs = _multi(sphere, ORB_SHADER, Rules.AI_SHOT_MAX, 2)
	_halos = _multi(_quad(), HALO_SHADER, Rules.AI_SHOT_MAX + MAX_FX, 3)
	_streaks = _multi(_quad(), STREAK_SHADER, Rules.AI_SHOT_MAX + MAX_SPARKS, 1)
	_rings = _multi(_quad(), RING_SHADER, Rules.AI_SHOT_MAX, 0)


static func _quad() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	return q


func _multi(mesh: Mesh, code: String, count: int, priority: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = priority
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	# Shots fly all over the arena: never cull the batch by its first instances.
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	add_child(mi)
	return mm


## A shot kind's colour (linear, for the shaders) and energy.
static func colour_of(kind: int) -> Color:
	if kind >= AiBoss.RETURNING:
		return BACK
	match kind:
		AiBoss.Shot.COMMAND:
			return COMMAND
		AiBoss.Shot.LOCK:
			return LOCK
	return GLYPH


static func _lin(c: Color) -> Color:
	var l := c.srgb_to_linear()
	l.a = c.a
	return l


## Draws the shots between snapshots' flat shot lists a and b (AiBoss
## to_snapshot()[14]) at t (0..1), and every flash and spark.
func draw(a: PackedFloat32Array, b: PackedFloat32Array, t: float, delta: float) -> void:
	_time += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam != null else Vector3(0, 30, 20)
	var before := {}
	for i in range(0, a.size() - 6, 7):
		before[int(a[i])] = i
	var n := 0
	var seen := {}
	for i in range(0, b.size() - 6, 7):
		var serial := int(b[i])
		var kind := int(b[i + 1])
		var vel := Vector2(b[i + 4], b[i + 5])
		var at := Vector2(b[i + 2], b[i + 3])
		if before.has(serial):
			var j: int = before[serial]
			at = Vector2(a[j + 2], a[j + 3]).lerp(at, t)
		else:
			at -= vel * (1.0 - t) * Rules.DT  # new this tick: where it was at t, not a tick ahead
		seen[serial] = true
		if not _born.has(serial):
			_born[serial] = _time
			if kind < AiBoss.RETURNING:
				_muzzle_flash(at, kind, vel)
		elif int(_kind_seen.get(serial, kind)) < AiBoss.RETURNING and kind >= AiBoss.RETURNING:
			_parried(Vector3(at.x, HEIGHT, at.y))
		_kind_seen[serial] = kind
		_put_shot(n, serial, kind, at, vel, eye)
		n += 1
	for serial: int in _born.keys():
		if not seen.has(serial):
			_born.erase(serial)
			_kind_seen.erase(serial)
	_orbs.visible_instance_count = n
	_rings.visible_instance_count = n
	for j in range(n, _labels.size()):
		_labels[j].visible = false
	_draw_fx(n, delta, eye)


func _put_shot(n: int, serial: int, kind: int, at: Vector2, vel: Vector2, eye: Vector3) -> void:
	var back := kind >= AiBoss.RETURNING
	var base := kind - AiBoss.RETURNING if back else kind
	var r := AiBoss.shot_radius(base) * ORB_SCALE * (1.25 if back else 1.0)
	var col := _lin(colour_of(kind))
	var energy: float = BACK_ENERGY if back else float(ENERGY.get(base, 1.0))
	var wobble := float(serial % 97) / 97.0
	var bob := 0.06 * sin(_time * 7.0 + wobble * 20.0)
	var p := Vector3(at.x, HEIGHT + bob, at.y)
	_orbs.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * r), p))
	_orbs.set_instance_color(n, col)
	_orbs.set_instance_custom_data(n, Color(wobble, energy, 0.0, 0.0))
	# Its halo, pulsing.
	_halos.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * r * HALO_SCALE), p))
	_halos.set_instance_color(n, Color(col, 0.9 if back else 0.75))
	_halos.set_instance_custom_data(n, Color(wobble, energy * 1.8, 1.0, 0.0))
	# Its trail: as long as TRAIL_TIME of flight, shorter just after it leaves.
	var speed := vel.length()
	var dir := vel / speed if speed > 0.01 else Vector2.ZERO
	var flown := (_time - float(_born.get(serial, _time))) * speed
	var length := minf(speed * TRAIL_TIME * (1.6 if back else 1.0), flown + r)
	_streak(n, p - Vector3(dir.x, 0.0, dir.y) * length, p + Vector3(dir.x, 0.0, dir.y) * r * 0.5,
		r * 2.0 * TRAIL_WIDTH, Color(col, 0.85), energy * 1.8, eye)
	# The ring on the floor: its true size.
	var hit := AiBoss.shot_radius(base)
	_rings.set_instance_transform(n, Transform3D(Basis(Vector3(hit * 2.0, 0, 0), Vector3(0, 0, hit * 2.0),
		Vector3(0, 1, 0)), Vector3(at.x, 0.05, at.y)))
	_rings.set_instance_color(n, Color(col * 1.6, 0.9))
	_rings.set_instance_custom_data(n, Color(wobble, 1.0, 0.0, 0.0))
	_label_for(n, serial, base, back, p + Vector3(0, r + LABEL_RISE, 0))


## A camera-facing ribbon from tail to head (UV.x 0 at the tail) in _streaks
## slot i.
func _streak(i: int, tail: Vector3, head: Vector3, width: float, col: Color, energy: float, eye: Vector3) -> void:
	var along := head - tail
	if along.length() < 0.01:
		along = Vector3(0.01, 0, 0)
	var mid := (tail + head) * 0.5
	var side := along.cross(eye - mid).normalized() * width
	if side.length() < 0.001:
		side = Vector3(0, width, 0)
	var normal := along.cross(side).normalized()
	_streaks.set_instance_transform(i, Transform3D(Basis(along, side, normal), mid))
	_streaks.set_instance_color(i, col)
	_streaks.set_instance_custom_data(i, Color(0.0, energy, 0.0, 0.0))


func _label_for(n: int, serial: int, base: int, back: bool, at: Vector3) -> void:
	while _labels.size() <= n:
		var l := Label3D.new()
		l.font = AiScreen.mono_font()
		l.pixel_size = 0.01
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 5
		l.outline_size = 14
		l.top_level = true
		add_child(l)
		_labels.append(l)
	var lbl := _labels[n]
	lbl.visible = true
	var text := String(GLYPHS[serial % GLYPHS.size()])
	var size := 72
	match base:
		AiBoss.Shot.COMMAND:
			text = "rm -rf"
			size = 46
		AiBoss.Shot.LOCK:
			text = ">_"
			size = 84
	var col := colour_of(base + (AiBoss.RETURNING if back else 0))
	lbl.text = text
	lbl.font_size = size
	# Hot text on a dark outline: it reads over the floor and over the glow.
	lbl.modulate = col.lerp(Color.WHITE, 0.45)
	lbl.outline_modulate = Color(col.r * 0.18, col.g * 0.1, col.b * 0.08)
	lbl.position = at
	lbl.rotation.z = sin(_time * 5.0 + float(serial)) * 0.2 if base == AiBoss.Shot.GLYPH else 0.0


# --- Flashes and sparks -------------------------------------------------------

## A flash at `at`: a soft burst (or with ring, an expanding shock ring) of
## colour col (sRGB), `size` m across, fading over life seconds.
func flash(at: Vector3, col: Color, size: float, life: float, ring := false, energy := 3.0) -> void:
	if _fx.size() >= MAX_FX:
		_fx.pop_front()
	_fx.append({"at": at, "col": _lin(col), "size": size, "age": 0.0, "life": life, "ring": ring, "energy": energy})


## count sparks from `at`, flung mostly along dir (ZERO: every way).
func sparks(at: Vector3, dir: Vector2, col: Color, count: int, speed: float, life := 0.35) -> void:
	for k in count:
		if _sparks.size() >= MAX_SPARKS:
			_sparks.pop_front()
		var a := _rng.randf() * TAU
		var v := Vector3(cos(a), _rng.randf_range(0.2, 1.1), sin(a)) * speed * _rng.randf_range(0.4, 1.0)
		if dir != Vector2.ZERO:
			var d := Vector3(dir.x, 0.25, dir.y) * speed * _rng.randf_range(0.5, 1.2)
			v = v * 0.6 + d
		_sparks.append({"at": at, "vel": v, "col": _lin(col), "age": 0.0, "life": life * _rng.randf_range(0.6, 1.2)})


## A shot hitting a fighter at `at` from direction dir: spark burst and flash.
func hit(at: Vector3, dir: Vector2, kind: int) -> void:
	var col := colour_of(kind)
	var big := kind == AiBoss.Shot.LOCK
	flash(at, col.lerp(Color.WHITE, 0.4), 2.6 if big else 1.6, 0.22 if big else 0.15, false, 4.0)
	flash(at, col, 3.6 if big else 2.2, 0.3, true, 2.5)
	sparks(at, dir, col.lerp(Color.WHITE, 0.3), 22 if big else 12, 9.0 if big else 6.5)


func _muzzle_flash(at: Vector2, kind: int, vel: Vector2) -> void:
	var p := Vector3(at.x, HEIGHT, at.y)
	var col := colour_of(kind)
	flash(p, col.lerp(Color.WHITE, 0.5), 1.5 if kind == AiBoss.Shot.LOCK else 1.0, 0.12, false, 4.0)
	if kind != AiBoss.Shot.GLYPH or _rng.randf() < 0.4:
		sparks(p, vel.normalized() if vel.length() > 0.01 else Vector2.ZERO, col, 3, 4.0, 0.18)


## A shot Parried back here: a white flash, a jade shock ring and sparks.
func _parried(at: Vector3) -> void:
	flash(at, BACK.lerp(Color.WHITE, 0.6), 1.7, 0.16, false, 3.0)
	flash(at, BACK, 4.0, 0.35, true, 3.0)
	sparks(at, Vector2.ZERO, BACK.lerp(Color.WHITE, 0.4), 18, 8.0)


func _draw_fx(first: int, delta: float, eye: Vector3) -> void:
	var h := first
	for i in range(_fx.size() - 1, -1, -1):
		var f: Dictionary = _fx[i]
		f["age"] = float(f["age"]) + delta
		if float(f["age"]) >= float(f["life"]):
			_fx.remove_at(i)
	for f: Dictionary in _fx:
		var k := float(f["age"]) / float(f["life"])
		var ring := bool(f["ring"])
		var size := float(f["size"]) * (lerpf(0.3, 1.0, sqrt(k)) if ring else lerpf(1.0, 0.6, k))
		_halos.set_instance_transform(h, Transform3D(Basis.from_scale(Vector3.ONE * size), f["at"] as Vector3))
		_halos.set_instance_color(h, Color(f["col"] as Color, 1.0 - k))
		_halos.set_instance_custom_data(h, Color(0.0, float(f["energy"]), 0.0, 1.0 if ring else 0.0))
		h += 1
	_halos.visible_instance_count = h
	var s := first
	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["age"] = float(sp["age"]) + delta
		if float(sp["age"]) >= float(sp["life"]):
			_sparks.remove_at(i)
			continue
		var v: Vector3 = sp["vel"]
		v.y -= 14.0 * delta
		v *= 1.0 - 3.0 * delta
		sp["vel"] = v
		sp["at"] = (sp["at"] as Vector3) + v * delta
	for sp: Dictionary in _sparks:
		var k := float(sp["age"]) / float(sp["life"])
		var p: Vector3 = sp["at"]
		var v: Vector3 = sp["vel"]
		_streak(s, p - v * 0.045, p, 0.09, Color(sp["col"] as Color, 1.0 - k), 3.0, eye)
		s += 1
	_streaks.visible_instance_count = s


## Forgets every shot and effect (a new Round).
func clear() -> void:
	_born.clear()
	_kind_seen.clear()
	_fx.clear()
	_sparks.clear()
	_orbs.visible_instance_count = 0
	_rings.visible_instance_count = 0
	_halos.visible_instance_count = 0
	_streaks.visible_instance_count = 0
	for l: Label3D in _labels:
		l.visible = false
