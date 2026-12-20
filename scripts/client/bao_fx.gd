class_name BaoFx
extends Node3D
## The Hot Bao Twist's look and sound (docs/twist-hot-bao.md). Client only,
## look only: it reads the synced Twists state and the Twist's events and never
## feeds anything back.
##
## - The bun (assets/twists/hot_bao.glb) sits on its holder's head, turned to
##   the camera. Its "swell" shape key follows bao_progress(); the grumpy face
##   turns furious with a red tint in the panic (pulsing under 3 times a
##   second, steady with reduced flash) and deflated after the blast, when it
##   goes flat and falls off.
## - WARN: it falls from the sky with a steam trail while an ink blot (its
##   shadow) grows and darkens under the chosen Fighter.
## - FUSE: a steam column rises from it, thicker, faster and pinker as the fuse
##   burns; an orange ink-brush circle with three bun icons turns under the
##   holder and sends out a ring each beat (faster in the panic), so the holder
##   reads by shape and motion as well as colour.
## - Pass and hop: the bun leaps in an arc to the new holder, trailing steam,
##   and lands with a squash, a paper-cut flash and a small "TAG!".
## - Blast: a flour-cloud POMF, the word "POMF!", and a medium shake (no hit-stop:
##   a Stun is not a hit), returned to the client as juice; dizzy dumplings and paper stars
##   circle each Stunned Fighter, whose body sways.
## - Sounds: bao_drop, bao_hiss (its pitch and level following the fuse) with
##   bao_hiss_panic layered in the panic, bao_pass, bao_blast and bao_dizzy
##   looped while a Fighter is Stunned. Positional (panned, not attenuated).
##
## Rollback: everything that lasts (the bun, the ring, the shadow, the loops,
## the dizzy stars) is drawn from the synced state every frame, so a rewind
## that undoes a pass or a blast moves or drops it cleanly; the events only add
## short one-shots (an arc that no longer matches the holder is dropped). If
## the client stops calling update() (a menu), everything hides and the loops
## stop. Randomness is this node's own RandomNumberGenerator.
##
## Draw calls: the bun (3 while it shows), one MultiMesh for every steam puff,
## flash, star and dumpling, one floor quad for the ring, one for the shadow,
## and the two words when they show.

const BUN_GLB := "res://assets/twists/hot_bao.glb"
const BUN_SCALE := 1.35          ## the bun's size over the modeled one (~1.29 m across with its rim): big enough to read from the match camera
const BUN_TOP := 0.6053          ## hot_bao.json: the top of the bun at rest and fully swollen (model metres)
const BUN_TOP_SWELL := 0.8378
const HEAD_SINK := 0.0           ## m the bun sits down into the head_top (fur, ears and hats)
const FACE_PITCH := 0.45         ## how much the face tips up toward the high camera (0 level .. 1 straight at it)
const DROP_HEIGHT := 12.0        ## m above the head the bun starts its fall
const ARC_TIME := 0.26           ## s a pass's leap takes (the sim moves it at once; look only)
const HOP_TIME := 0.42           ## s a hop takes from a rung-out holder
const ARC_HEIGHT := 1.5          ## m the leap rises over the straight line
const DEFLATE_TIME := 0.22       ## s from the POMF to a flat bun
const FALL_TIME := 0.42          ## s the flat bun takes to drop off the head to the floor
const AFTER_FADE := 0.3          ## s at the end of the aftermath the flat bun shrinks away
const PANIC_PULSE_HZ := 2.5      ## the panic's red pulse and ring beat: under 3 flashes a second (WCAG 2.3.1)
const RING_BEAT_HZ := 0.9        ## the ring's beat before the panic
const RING_GAP := 0.5            ## m between the holder's body and the brush circle
const PANIC_TINT := Color(1.0, 0.62, 0.56)      ## the furious bun's dough (the modeler's value)
const PANIC_TINT_HOT := Color(1.0, 0.45, 0.40)  ## the top of the panic pulse
const WARM_TINT := Color(1.0, 0.93, 0.88)       ## the dough just before the panic
const STEAM_COL := Color(1.0, 1.0, 1.0, 0.8)
const STEAM_PANIC_COL := Color(1.0, 0.76, 0.80, 0.85)
const FLOUR_COL := Color(1.0, 0.97, 0.9, 0.85)
const RING_COL := Color("f39a2b")
const RING_PANIC_COL := Color("e5432c")
const PUFF_MAX := 240            ## live billboard puffs, flashes and stars at most
const STICKER_MAX := 24          ## per-frame billboards (dizzy dumplings and stars)
const DIZZY_ORBIT := 0.75        ## m round the head the dizzy ring turns
const DIZZY_SPIN := 4.2          ## radians a second it turns
const SWAY_ANGLE := 0.13         ## radians a Stunned Fighter's body sways
const STALE_AFTER := 0.25        ## s without update() before everything hides (the client left the Match)

enum Glyph { PUFF, STAR, DUMPLING, BURST }

## Camera-facing billboards: a lumpy ink-wash cloud with a soft grey brush rim
## (steam, flour), a paper star, a little dumpling and a paper-cut burst, each
## with an ink outline. INSTANCE_CUSTOM: seed, rotation, ink rim strength, glyph.
const BILLBOARD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 inst;
const vec3 INK = vec3(0.12, 0.095, 0.08);
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	inst = INSTANCE_CUSTOM;
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float sd_star5(vec2 p, float r, float rf) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float c = cos(inst.y);
	float s = sin(inst.y);
	p = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
	float seed = inst.x;
	int glyph = int(inst.w + 0.5);
	float a = 0.0;
	float rim = 0.0;
	vec3 col = COLOR.rgb;
	if (glyph == 0) {
		float r = length(p);
		vec2 dir = p / max(r, 0.0001);
		float edge = 0.58 + 0.34 * vnoise(dir * 1.7 + vec2(seed * 7.3, seed * 3.1));
		float d = r / edge;
		a = smoothstep(1.0, 0.84, d);
		rim = smoothstep(0.6, 0.92, d);
		a *= 0.78 + 0.22 * vnoise(p * 4.5 + vec2(seed * 11.0, 0.0));
		col *= 1.0 - 0.08 * smoothstep(-0.2, 0.9, -p.y);
	} else if (glyph == 1) {
		float d = sd_star5(p, 0.86, 0.48);
		a = smoothstep(0.035, -0.015, d);
		rim = smoothstep(-0.15, -0.09, d);
		col = mix(col, vec3(1.0), 0.45 * smoothstep(0.5, 0.0, length(p - vec2(-0.12, 0.18))));
	} else if (glyph == 2) {
		vec2 q = p + vec2(0.0, 0.18);
		float body = length(q * vec2(1.0, 1.3)) - 0.72;
		body = max(body, -q.y - 0.36);
		a = smoothstep(0.035, -0.015, body);
		rim = smoothstep(-0.14, -0.08, body);
		vec2 k = q - vec2(0.0, 0.5);
		float pleat = abs(sin(atan(k.x, -k.y) * 4.0));
		rim = max(rim, step(pleat, 0.16) * step(length(k), 0.42) * step(0.08, length(k)) * a);
	} else {
		float r = length(p);
		float ang = atan(p.y, p.x);
		float spike = abs(fract(ang / 6.2831853 * 11.0 + seed) - 0.5) * 2.0;
		float edge = mix(0.98, 0.5, spike) * (0.9 + 0.1 * hash(vec2(floor(ang / 6.2831853 * 11.0 + seed), seed)));
		float d = r - edge;
		a = smoothstep(0.03, -0.02, d);
		rim = smoothstep(-0.13, -0.06, d);
		col = mix(col, vec3(1.0), 0.6 * smoothstep(0.45, 0.0, r));
	}
	ALBEDO = mix(col, mix(col * 0.45, INK, 0.75), rim * inst.z);
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
"""

## Floor decals (a PlaneMesh 2 x 2): mode 0, the holder's ink-brush circle (an
## enso with a gap, dry-brush streaks and three bun icons riding it, and a ring
## sent out on each beat); mode 1, the falling bun's shadow, a ragged ink blot.
const FLOOR_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float mode = 0.0;
uniform vec4 tint : source_color = vec4(0.95, 0.6, 0.17, 1.0);
uniform float alpha = 1.0;
uniform float spin = 0.0;
uniform float ping = 0.0;
uniform float ping_alpha = 0.0;
const vec3 INK = vec3(0.12, 0.095, 0.08);
const float R = 0.7;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec4 over(vec4 dst, vec3 c, float a) { return vec4(mix(dst.rgb, c, a), a + dst.a * (1.0 - a)); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec4 o = vec4(0.0);
	if (mode < 0.5) {
		float ang = atan(p.y, p.x);
		float t = fract((ang + spin) / 6.2831853);
		float th = mix(0.035, 0.1, smoothstep(0.0, 0.18, t)) * mix(1.0, 0.35, smoothstep(0.72, 0.94, t));
		float d = abs(r - R);
		float dry = vnoise(vec2(t * 46.0, r * 24.0));
		float stroke = smoothstep(th + 0.03, th, d) * step(t, 0.95) * smoothstep(0.08, 0.32, dry + 0.25 - smoothstep(0.75, 0.95, t) * 0.35);
		o = over(o, INK, stroke * 0.85);
		o = over(o, tint.rgb, smoothstep(th - 0.005, th - 0.025, d) * stroke);
		float pr = mix(R, 1.0, ping);
		float pd = abs(r - pr);
		o = over(o, tint.rgb, smoothstep(0.035, 0.012, pd) * ping_alpha * (1.0 - ping));
		for (int i = 0; i < 3; i++) {
			float a = -spin * 1.0 + float(i) * 2.0943951;
			vec2 cc = vec2(cos(a), sin(a)) * R;
			vec2 q = (p - cc) / 0.15;
			q = vec2(q.x * cos(a) + q.y * sin(a), -q.x * sin(a) + q.y * cos(a));
			q = vec2(-q.y, q.x);
			float body = max(length(q * vec2(1.0, 1.25) + vec2(0.0, 0.15)) - 0.8, q.y - 0.45);
			float fill = smoothstep(0.08, 0.0, body);
			float line = smoothstep(0.16, 0.08, body) * (1.0 - fill);
			vec2 k = q - vec2(0.0, -0.45);
			float pleat = step(abs(sin(atan(k.x, k.y) * 4.0)), 0.2) * step(length(k), 0.5) * fill;
			o = over(o, INK, line * 0.95);
			o = over(o, mix(vec3(1.0, 0.98, 0.93), INK, pleat * 0.8), fill);
		}
	} else {
		vec2 dir = p / max(r, 0.0001);
		float edge = 0.8 + 0.2 * vnoise(dir * 2.3 + vec2(3.7, 1.9));
		float d = r / edge;
		float blot = smoothstep(1.0, 0.75, d);
		blot *= 0.85 + 0.15 * vnoise(p * 6.0);
		o = vec4(INK, blot);
	}
	ALBEDO = o.rgb;
	ALPHA = clamp(o.a * alpha, 0.0, 1.0);
}
"""

var _rng := RandomNumberGenerator.new()  ## look only, never the sim's
var _clock := 0.0
var _since_update := 0.0

# The bun.
var _bun_root: Node3D                     ## at the bun's bottom, turned to the camera
var _bun_pivot: Node3D                    ## squash and stretch, tumble
var _bun_meshes: Array[MeshInstance3D] = []
var _bun_swell: Array[int] = []           ## blend shape index of "swell" on each of _bun_meshes (-1 none)
var _bun_deflate: Array[int] = []
var _face_grumpy: Node3D
var _face_furious: Node3D
var _face_deflated: Node3D
var _bun_mat: BaseMaterial3D               ## its own copy of the dough material, for the tint
var _bun_ok := false
var _pop_t := 99.0                        ## s since the last squash (landing or pass)
var _pop_amp := 0.0
var _warn_t := -1.0                       ## local clock through the warning (smooth between ticks)
var _after_t := -1.0                      ## local clock through the aftermath
var _fall_from := Vector3.ZERO            ## where the flat bun left the head
var _fall_to := Vector3.ZERO
var _steam_acc := 0.0                     ## puffs owed to the steam column
var _trail_acc := 0.0
## The pass in flight: {"to": id, "from": Vector3, "t": s, "life": s} ({} none).
var _arc: Dictionary = {}

# Floor decals.
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _ring_show := 0.0                     ## eased in and out

# Billboards (one MultiMesh).
var _mm: MultiMesh
var _buf := PackedFloat32Array()
var _p_pos := PackedVector3Array()
var _p_vel := PackedVector3Array()
var _p_f := PackedFloat32Array()          ## per puff: age, life, size from, size to, drag, gravity, rotation, spin
var _p_col := PackedColorArray()
var _p_g := PackedFloat32Array()          ## per puff: seed, ink, glyph
var _n := 0
var _stickers: Array = []                 ## this frame's [pos, size, col, glyph, rot, ink]

# Words.
var _tag: Label3D
var _tag_t := 99.0
var _pomf: Label3D
var _pomf_t := 99.0

# Sound.
var _hiss: AudioStreamPlayer3D
var _hiss_panic: AudioStreamPlayer3D
var _one_shots: Dictionary = {}           ## name -> AudioStreamPlayer3D
var _dizzy: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	_rng.randomize()
	_build_bun()
	_build_floor()
	_build_billboards()
	_tag = _word("TAG!", 64, Color("ffe7a3"))
	_pomf = _word("POMF!", 100, Color("fffaf0"))
	_build_sound()


func _build_bun() -> void:
	_bun_root = Node3D.new()
	_bun_root.name = "Bun"
	_bun_root.visible = false
	add_child(_bun_root)
	_bun_pivot = Node3D.new()
	_bun_root.add_child(_bun_pivot)
	var scene := load(BUN_GLB) as PackedScene
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	model.scale = Vector3.ONE * BUN_SCALE
	_bun_pivot.add_child(model)
	_collect_meshes(model)
	_face_grumpy = model.find_child("face_grumpy", true, false) as Node3D
	_face_furious = model.find_child("face_furious", true, false) as Node3D
	_face_deflated = model.find_child("face_deflated", true, false) as Node3D
	for mi in _bun_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bun_swell.append(mi.find_blend_shape_by_name(&"swell"))
		_bun_deflate.append(mi.find_blend_shape_by_name(&"deflate"))
		if mi.name == "bun" and mi.mesh.get_surface_count() > 0:
			var m := mi.mesh.surface_get_material(0) as BaseMaterial3D
			if m != null:
				_bun_mat = m.duplicate() as BaseMaterial3D
				mi.set_surface_override_material(0, _bun_mat)
	_bun_ok = _face_grumpy != null and _bun_mat != null


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_bun_meshes.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c)


func _build_floor() -> void:
	var shader := Shader.new()
	shader.code = FLOOR_SHADER
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = shader
	_ring_mat.set_shader_parameter("mode", 0.0)
	_ring = _decal(plane, _ring_mat)
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = shader
	_shadow_mat.set_shader_parameter("mode", 1.0)
	_shadow = _decal(plane, _shadow_mat)


func _decal(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _build_billboards() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BILLBOARD_SHADER
	mat.render_priority = 1  # over the floor decals
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = PUFF_MAX + STICKER_MAX
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -60, -200), Vector3(400, 160, 400))
	add_child(mi)
	_buf.resize((PUFF_MAX + STICKER_MAX) * 20)
	_p_pos.resize(PUFF_MAX)
	_p_vel.resize(PUFF_MAX)
	_p_f.resize(PUFF_MAX * 8)
	_p_col.resize(PUFF_MAX)
	_p_g.resize(PUFF_MAX * 3)


func _word(text: String, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiStyle.brush_font()
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_modulate = UiStyle.INK
	l.outline_size = maxi(12, size / 5)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 3
	l.outline_render_priority = 2
	l.double_sided = true
	l.visible = false
	add_child(l)
	return l


func _build_sound() -> void:
	_hiss = _player("bao_hiss")
	_hiss_panic = _player("bao_hiss_panic")
	for s: String in ["bao_drop", "bao_pass", "bao_blast"]:
		_one_shots[s] = _player(s)
	for i in 2:
		_dizzy.append(_player("bao_dizzy"))


## A positional player: panned by where it is on screen, never quieter with
## distance (the match camera is far above everything).
func _player(sound: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var path := "res://assets/audio/sfx/%s.wav" % sound
	if ResourceLoader.exists(path):
		p.stream = load(path) as AudioStream
	p.bus = &"SFX"
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.panning_strength = 0.6
	p.max_polyphony = 2
	add_child(p)
	return p


# --- Events -----------------------------------------------------------------------

## One of the Twist's events ({"t": "twist_fx", "k": "bao_..."}). views: fighter
## id -> view. Returns the screen juice it asks for (shake, hitstop), {} for none.
func on_event(ev: Dictionary, views: Dictionary) -> Dictionary:
	var id := int(ev.get("id", -1))
	var v := views.get(id) as Node3D
	match String(ev["k"]):
		"bao_drop":
			_warn_t = 0.0
			_one_shot("bao_drop", v.global_position if v != null else Vector3.ZERO, 0.0)
		"bao_land":
			_pop(0.38)
			var at := _bun_root.global_position
			for k in _count(7):
				var d := Vector2.from_angle(TAU * (float(k) + _rng.randf()) / 7.0)
				_puff(at + Vector3(d.x, 0.2, d.y) * 0.3, Vector3(d.x * 2.2, _rng.randf_range(0.3, 1.0), d.y * 2.2),
					0.35, 0.85, 0.5, STEAM_COL, 0.4)
			return {"shake": 0.15}
		"bao_pass", "bao_hop":
			var hop := String(ev["k"]) == "bao_hop"
			var from := _bun_root.global_position
			if not _bun_root.visible:
				var fv := views.get(int(ev.get("from", -1))) as Node3D
				from = _head(fv) if fv != null and fv.visible else Vector3(0, 6, 0)
			_arc = {"to": id, "from": from, "t": 0.0, "life": HOP_TIME if hop else ARC_TIME}
			_one_shot("bao_pass", v.global_position if v != null else from, 0.0, _rng.randf_range(0.95, 1.05))
		"bao_blast":
			var at := Vector3(float(ev.get("x", 0.0)), 0.0, float(ev.get("z", 0.0)))
			if v != null:
				at = _head(v) + Vector3(0, 0.3, 0)
			_pomf_fx(at)
			_one_shot("bao_blast", at, 0.0)
			_after_t = 0.0
			return {"shake": 0.4}  # medium shake, no hit-stop: a Stun is not a hit (spec)
	return {}


func _one_shot(sound: String, at: Vector3, db: float, pitch := 1.0) -> void:
	var p := _one_shots.get(sound) as AudioStreamPlayer3D
	if p == null or p.stream == null:
		return
	p.global_position = at
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## The POMF: a paper-cut burst, a round cloud of flour thrown out and up, a
## skirt of it rolling along the floor, and the word.
func _pomf_fx(at: Vector3) -> void:
	_puff(at, Vector3.ZERO, 1.2, 3.2, 0.18, Color(1, 1, 1, 0.95), 1.0, Glyph.BURST, 0.0, _rng.randf())
	var n := _count(28)
	for k in n:
		var d := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.35, 1.0), _rng.randf_range(-1, 1)).normalized()
		_puff(at + d * 0.3, d * _rng.randf_range(2.0, 4.5), _rng.randf_range(0.7, 1.0), _rng.randf_range(1.5, 2.3),
			_rng.randf_range(0.9, 1.3), FLOUR_COL, 0.75, Glyph.PUFF, 2.6, -0.5)  # gone well inside the Stun: it must not hide the free hit
	var floor_at := Vector3(at.x, maxf(0.0, at.y - 2.2) + 0.25, at.z)
	for k in _count(12):
		var d := Vector2.from_angle(TAU * (float(k) + _rng.randf_range(-0.3, 0.3)) / 12.0)
		_puff(floor_at, Vector3(d.x, 0.15, d.y) * _rng.randf_range(4.0, 5.5), 0.4, 1.1, 1.0, FLOUR_COL, 0.5,
			Glyph.PUFF, 3.5, 0.0)
	_pomf.global_position = at + Vector3(0, 2.1, 0)  # over the cloud, not on the Stunned Fighter
	_pomf_t = 0.0


## A share of a burst's puffs for the quality preset, at least one.
func _count(n: int) -> int:
	return maxi(1, int(round(float(n) * GameSettings.particle_density())))


func _pop(amp: float) -> void:
	_pop_t = 0.0
	_pop_amp = amp


# --- Every frame --------------------------------------------------------------------

## Draws the Hot Bao from the synced state. views: fighter id -> view;
## stunned: [view, stun seconds left] for each Stunned Fighter (any cause).
## delta: the client's animation step (0 in a hit-stop, so the POMF freezes too).
func update(tw: Twists, views: Dictionary, stunned: Array, delta: float, real_delta: float) -> void:
	_since_update = 0.0
	_clock += delta
	var cam := get_viewport().get_camera_3d()
	var cam_at := cam.global_position if cam != null else Vector3(0, 30, 30)
	var on := tw.kind == "bao"
	# -1 is nobody; bot Fighters have negative ids, so not "< 0".
	var holder := views.get(tw.bao_holder) as Node3D if on and tw.bao_holder != -1 else null
	if holder != null and not holder.visible:
		holder = null
	var flash := GameSettings.current().flash_scale()
	var panic := on and tw.bao_phase == Twists.BaoPhase.FUSE and tw.bao_panic()
	_stickers.clear()

	# Which way the bun is drawn this frame.
	if not on:
		_warn_t = -1.0
		_after_t = -1.0
		_arc = {}
	if on and tw.bao_phase == Twists.BaoPhase.AFTER:
		_draw_after(tw, views, delta, cam_at)
	elif holder != null and tw.bao_phase == Twists.BaoPhase.WARN:
		_draw_warn(tw, holder, delta, cam_at)
	elif holder != null and tw.bao_phase == Twists.BaoPhase.FUSE:
		_draw_fuse(tw, holder, delta, cam_at, panic, flash)
	else:
		_bun_root.visible = false
		_shadow.visible = false
	if tw.bao_phase != Twists.BaoPhase.WARN or not on:
		_shadow.visible = false
	if not on or tw.bao_phase != Twists.BaoPhase.AFTER:
		_after_t = -1.0

	_draw_ring(tw, holder, real_delta, panic, flash)
	_draw_dizzy(stunned)
	_draw_words(delta)
	_step_puffs(delta)
	_write_billboards()
	_sound(tw, on and holder != null and tw.bao_phase == Twists.BaoPhase.FUSE, panic, stunned)


func _process(delta: float) -> void:
	_since_update += delta
	if _since_update > STALE_AFTER and (_bun_root.visible or _hiss.playing or _n > 0 or _ring.visible):
		_hide_all()


func _hide_all() -> void:
	_bun_root.visible = false
	_ring.visible = false
	_shadow.visible = false
	_tag.visible = false
	_pomf.visible = false
	_n = 0
	_mm.visible_instance_count = 0
	_arc = {}
	_warn_t = -1.0
	_after_t = -1.0
	_hiss.stop()
	_hiss_panic.stop()
	for p in _dizzy:
		p.stop()


## The top of a view's head in the world, riding the body's bob and lean.
func _head(view: Node3D) -> Vector3:
	var body := view.get_node_or_null("Body") as Node3D
	var off := Vector3(0, float(view.get_meta("head_top", 1.8)) - HEAD_SINK, 0)
	if body != null:
		return view.to_global(body.transform * off)
	return view.to_global(off)


## Turns the bun to the camera (its face looks along -Z), tipped up a little.
func _face_camera(at: Vector3, cam_at: Vector3) -> void:
	var to := cam_at - at
	to.y *= FACE_PITCH
	if to.length_squared() < 0.0001:
		return
	_bun_root.global_transform = Transform3D(Basis.looking_at(to.normalized(), Vector3.UP), at)


func _set_face(which: Node3D) -> void:
	for f: Node3D in [_face_grumpy, _face_furious, _face_deflated]:
		if f != null:
			f.visible = f == which


func _set_shape(swell: float, deflate: float) -> void:
	for i in _bun_meshes.size():
		if _bun_swell[i] >= 0:
			_bun_meshes[i].set_blend_shape_value(_bun_swell[i], swell)
		if _bun_deflate[i] >= 0:
			_bun_meshes[i].set_blend_shape_value(_bun_deflate[i], deflate)


func _tint(col: Color) -> void:
	if _bun_mat != null:
		_bun_mat.albedo_color = col


## The squash after a landing or a pass: a damped spring back to round.
func _squash_scale(delta: float) -> Vector3:
	_pop_t += delta
	var k := _pop_amp * exp(-_pop_t * 8.0) * cos(_pop_t * 26.0)
	return Vector3(1.0 + k * 0.7, 1.0 - k, 1.0 + k * 0.7)


func _bun_top(swell: float) -> float:
	return lerpf(BUN_TOP, BUN_TOP_SWELL, swell) * BUN_SCALE


## WARN: the bun falls on the holder, a steam trail behind it, its shadow
## growing and darkening under them.
func _draw_warn(tw: Twists, holder: Node3D, delta: float, cam_at: Vector3) -> void:
	var state_t := Rules.BAO_WARN - tw.bao_wait
	if _warn_t < 0.0 or absf(_warn_t - state_t) > 0.15:
		_warn_t = state_t
	else:
		_warn_t = minf(_warn_t + delta, Rules.BAO_WARN)
	var k := clampf(1.0 - _warn_t / Rules.BAO_WARN, 0.0, 1.0)   # 1 high up .. 0 landed
	var head := _head(holder)
	var at := head + Vector3(0, DROP_HEIGHT * k * k, 0)
	_bun_root.visible = _bun_ok
	_face_camera(at, cam_at)
	_set_face(_face_grumpy)
	_set_shape(0.0, 0.0)
	_tint(Color.WHITE)
	_bun_pivot.scale = Vector3(0.9, 1.22, 0.9) if k > 0.05 else Vector3.ONE   # stretched as it falls
	_bun_pivot.rotation = Vector3(0.0, 0.0, sin(_clock * 9.0) * 0.25 * k)
	# A steam trail off the falling bun.
	_trail_acc += delta * 26.0 * GameSettings.particle_density() * (1.0 if k > 0.04 else 0.0)
	while _trail_acc >= 1.0:
		_trail_acc -= 1.0
		_puff(at + Vector3(_rng.randf_range(-0.15, 0.15), 0.6, _rng.randf_range(-0.15, 0.15)),
			Vector3(_rng.randf_range(-0.3, 0.3), 1.2, _rng.randf_range(-0.3, 0.3)), 0.3, 0.7, 0.55, STEAM_COL, 0.35)
	# The shadow on the floor under the holder.
	var feet := holder.global_position
	var r := float(holder.get_meta("r", 0.55))
	var near := 1.0 - k
	_shadow.visible = true
	_shadow.global_position = Vector3(feet.x, feet.y + 0.07, feet.z)
	_shadow.scale = Vector3.ONE * (r + 0.35) * lerpf(1.6, 0.9, near * near)
	_shadow_mat.set_shader_parameter("alpha", lerpf(0.12, 0.6, near))


## FUSE: the bun rides the holder's head, swelling, steaming, and in the panic
## furious, red and shaking. A pass in flight draws it on its arc instead.
func _draw_fuse(tw: Twists, holder: Node3D, delta: float, cam_at: Vector3, panic: bool, flash: float) -> void:
	var burn := tw.bao_progress()
	var at := _head(holder) + Vector3(0, 0.03 * sin(_clock * 5.0), 0)
	var stretch := Vector3.ONE
	var arc_on := not _arc.is_empty() and int(_arc["to"]) == tw.bao_holder
	if not arc_on:
		_arc = {}
	else:
		_arc["t"] = float(_arc["t"]) + delta
		var u := clampf(float(_arc["t"]) / float(_arc["life"]), 0.0, 1.0)
		var from: Vector3 = _arc["from"]
		var lift := ARC_HEIGHT * 4.0 * u * (1.0 - u) * (1.6 if float(_arc["life"]) > ARC_TIME else 1.0)
		at = from.lerp(at, u) + Vector3(0, lift, 0)
		stretch = Vector3(0.88, 1.18, 0.88)
		if _rng.randf() < 0.7 * GameSettings.particle_density():
			_puff(at + Vector3(0, 0.3, 0), Vector3.ZERO, 0.25, 0.55, 0.4, STEAM_COL, 0.35)
		if u >= 1.0:
			_arc = {}
			_land_pass(at)
	if panic:
		at += Vector3(sin(_clock * 47.0), 0.0, cos(_clock * 53.0)) * 0.05
	_bun_root.visible = _bun_ok
	_face_camera(at, cam_at)
	_set_face(_face_furious if panic else _face_grumpy)
	_set_shape(burn, 0.0)
	if panic:
		var beat := 0.5 + 0.5 * sin(_clock * TAU * PANIC_PULSE_HZ)
		_tint(PANIC_TINT.lerp(PANIC_TINT_HOT, beat * flash))
	else:
		_tint(Color.WHITE.lerp(WARM_TINT, burn))
	var breathe := 1.0 + 0.03 * sin(_clock * (4.0 + 6.0 * burn))
	_bun_pivot.scale = _squash_scale(delta) * stretch * Vector3(1.0, breathe, 1.0)
	_bun_pivot.rotation = Vector3(0.0, 0.0, sin(_clock * 31.0) * 0.08 if panic else sin(_clock * 2.0) * 0.04)
	# The steam column: thicker, faster and pinker as the fuse burns.
	var top := at + Vector3(0, _bun_top(burn) * _bun_pivot.scale.y, 0)
	var rate := (7.0 + 16.0 * burn + (10.0 if panic else 0.0)) * GameSettings.particle_density()
	_steam_acc += delta * maxf(rate, 2.0)
	while _steam_acc >= 1.0:
		_steam_acc -= 1.0
		var col := STEAM_PANIC_COL if panic else STEAM_COL
		var rise := lerpf(1.6, 2.6, burn) + (0.8 if panic else 0.0)
		_puff(top + Vector3(_rng.randf_range(-0.12, 0.12), 0.0, _rng.randf_range(-0.12, 0.12)),
			Vector3(_rng.randf_range(-0.25, 0.25), rise, _rng.randf_range(-0.25, 0.25)),
			lerpf(0.26, 0.4, burn), lerpf(0.85, 1.3, burn), _rng.randf_range(1.1, 1.5), col, 0.65, Glyph.PUFF, 0.6, -0.15)


## The bun lands from a pass: a squash, a paper-cut flash, a few puffs, "TAG!".
func _land_pass(at: Vector3) -> void:
	_pop(0.3)
	_puff(at + Vector3(0, 0.35, 0), Vector3.ZERO, 0.4, 1.3, 0.16, Color("fff1b8"), 1.0, Glyph.BURST, 0.0, _rng.randf())
	for k in _count(5):
		var d := Vector2.from_angle(TAU * (float(k) + _rng.randf()) / 5.0)
		_puff(at + Vector3(0, 0.3, 0), Vector3(d.x * 1.8, 0.6, d.y * 1.8), 0.25, 0.6, 0.45, STEAM_COL, 0.4)
	_tag.global_position = at + Vector3(0, _bun_top(0.0) + 0.55, 0)
	_tag_t = 0.0


## AFTER: the deflated bun goes flat on the blasted Fighter's head, drops off
## onto the floor beside them, lies there and shrinks away at the end.
func _draw_after(tw: Twists, views: Dictionary, delta: float, cam_at: Vector3) -> void:
	var state_t := Rules.BAO_AFTER - tw.bao_wait
	if _after_t < 0.0 or absf(_after_t - state_t) > 0.2:
		_after_t = state_t
	else:
		_after_t += delta
	var v := views.get(tw.bao_from) as Node3D
	var head := _head(v) if v != null and v.visible else Vector3(tw.bao_at.x, 1.8, tw.bao_at.y)
	var feet_y := v.global_position.y if v != null and v.visible else 0.0
	var at := head
	var flat := clampf(_after_t / DEFLATE_TIME, 0.0, 1.0)
	var tumble := 0.0
	if _after_t < DEFLATE_TIME:
		_fall_from = head
		var side := Vector3(cam_at.x - head.x, 0.0, cam_at.z - head.z).normalized().rotated(Vector3.UP, 0.9)
		_fall_to = Vector3(head.x, feet_y + 0.04, head.z) + side * 0.9
	else:
		var u := clampf((_after_t - DEFLATE_TIME) / FALL_TIME, 0.0, 1.0)
		at = _fall_from.lerp(_fall_to, u) + Vector3(0, 0.6 * 4.0 * u * (1.0 - u), 0)
		if u >= 1.0:
			at.y += absf(sin(clampf((_after_t - DEFLATE_TIME - FALL_TIME) * 9.0, 0.0, PI))) * 0.12 \
				* exp(-(_after_t - DEFLATE_TIME - FALL_TIME) * 4.0)
		tumble = u
	_bun_root.visible = _bun_ok
	_face_camera(at, cam_at)
	_set_face(_face_deflated)
	_set_shape(1.0 - flat, ease(flat, 0.4))
	_tint(PANIC_TINT.lerp(Color.WHITE, flat))
	var shrink := clampf((Rules.BAO_AFTER - _after_t) / AFTER_FADE, 0.0, 1.0)
	var wob := 1.0 + 0.12 * sin(_after_t * 30.0) * exp(-_after_t * 6.0)
	_bun_pivot.scale = Vector3(wob, 1.0 / wob, wob) * shrink
	_bun_pivot.rotation = Vector3(-0.35 * tumble, 0.0, sin(_after_t * 14.0) * 0.3 * (1.0 - tumble) * flat)


## The holder's brush circle and its beat; eased in and out.
func _draw_ring(tw: Twists, holder: Node3D, real_delta: float, panic: bool, flash: float) -> void:
	var want := 1.0 if holder != null and tw.bao_phase != Twists.BaoPhase.AFTER else 0.0
	if tw.bao_phase == Twists.BaoPhase.WARN and holder != null:
		want = clampf((Rules.BAO_WARN - tw.bao_wait) / Rules.BAO_WARN, 0.0, 1.0)
	_ring_show = move_toward(_ring_show, want, real_delta * 6.0)
	_ring.visible = _ring_show > 0.01 and holder != null
	if not _ring.visible:
		return
	var hz := PANIC_PULSE_HZ if panic else RING_BEAT_HZ
	var beat := fmod(_clock * hz, 1.0)
	var r := float(holder.get_meta("r", 0.55)) + RING_GAP
	var feet := holder.global_position
	_ring.global_position = Vector3(feet.x, feet.y + 0.08, feet.z)
	var thump := 1.0 + 0.07 * exp(-beat * 6.0)
	_ring.scale = Vector3.ONE * (r / 0.7) * 1.35 * thump
	_ring_mat.set_shader_parameter("tint", RING_PANIC_COL if panic else RING_COL)
	_ring_mat.set_shader_parameter("spin", _clock * (2.2 if panic else 0.9))
	_ring_mat.set_shader_parameter("ping", beat)
	_ring_mat.set_shader_parameter("ping_alpha", 0.9 * lerpf(0.45, 1.0, flash))
	_ring_mat.set_shader_parameter("alpha", _ring_show * (1.0 - 0.25 * flash * (1.0 - exp(-beat * 5.0)) if panic else _ring_show))


## Dizzy dumplings and paper stars circling each Stunned Fighter's head, and
## its body swaying (after the client posed it this frame, so nothing builds up).
func _draw_dizzy(stunned: Array) -> void:
	for e: Array in stunned:
		var v := e[0] as Node3D
		var left := float(e[1])
		if v == null or not v.visible:
			continue
		var grow := clampf((Rules.BAO_STUN - left) / 0.15, 0.0, 1.0) * clampf(left / 0.2, 0.0, 1.0)
		var phase := float(v.get_instance_id() % 97)
		var sway_x := sin(_clock * 3.1 + phase) * SWAY_ANGLE * grow
		var sway_z := sin(_clock * 2.3 + phase) * SWAY_ANGLE * grow
		var body := v.get_node_or_null("Body") as Node3D
		if body != null:
			body.transform = Transform3D(Basis.from_euler(Vector3(sway_x, 0.0, sway_z)), Vector3.ZERO) * body.transform
		var head := _head(v) + Vector3(0, 0.35, 0)
		for i in 5:
			var ang := _clock * DIZZY_SPIN + TAU * float(i) / 5.0
			var p := head + Vector3(cos(ang) * DIZZY_ORBIT, 0.12 * sin(ang * 2.0 + 0.5), sin(ang) * DIZZY_ORBIT * 0.7)
			var dumpling := i % 2 == 0
			_stickers.append([p, (0.55 if dumpling else 0.5) * grow,
				Color(1.0, 0.98, 0.93) if dumpling else Color("ffd24a"),
				Glyph.DUMPLING if dumpling else Glyph.STAR, sin(_clock * 4.0 + float(i)) * 0.3, 1.0])


func _draw_words(delta: float) -> void:
	_tag_t += delta
	_pomf_t += delta
	_tag.visible = _tag_t < 0.55
	if _tag.visible:
		var s := _pop_in(_tag_t, 0.12)
		_tag.scale = Vector3.ONE * s
		_tag.position.y += delta * 0.8
		_tag.modulate.a = clampf((0.55 - _tag_t) / 0.2, 0.0, 1.0)
		_tag.outline_modulate.a = _tag.modulate.a
	_pomf.visible = _pomf_t < 0.8
	if _pomf.visible:
		_pomf.scale = Vector3.ONE * _pop_in(_pomf_t, 0.14)
		_pomf.position.y += delta * 0.5
		_pomf.modulate.a = clampf((0.8 - _pomf_t) / 0.25, 0.0, 1.0)
		_pomf.outline_modulate.a = _pomf.modulate.a


## 0 -> overshoot -> 1 over `time` s (a back ease), then 1.
func _pop_in(t: float, time: float) -> float:
	var u := clampf(t / time, 0.0, 1.0)
	var c := 1.9
	return 1.0 + (c + 1.0) * pow(u - 1.0, 3.0) + c * pow(u - 1.0, 2.0)


# --- Billboards -------------------------------------------------------------------

## One billboard puff: from `at` at `vel` (slowing by `drag`, rising by -grav),
## growing from s0 to s1 m over `life` s and fading.
func _puff(at: Vector3, vel: Vector3, s0: float, s1: float, life: float, col: Color, ink: float,
		glyph: int = Glyph.PUFF, drag := 1.5, grav := 0.0) -> void:
	var i := _n
	if _n >= PUFF_MAX:
		i = _rng.randi_range(0, PUFF_MAX - 1)  # full: overwrite one
	else:
		_n += 1
	_p_pos[i] = at
	_p_vel[i] = vel
	var o := i * 8
	_p_f[o] = 0.0
	_p_f[o + 1] = life
	_p_f[o + 2] = s0
	_p_f[o + 3] = s1
	_p_f[o + 4] = drag
	_p_f[o + 5] = grav
	_p_f[o + 6] = _rng.randf() * TAU
	_p_f[o + 7] = _rng.randf_range(-0.8, 0.8)
	_p_col[i] = col
	_p_g[i * 3] = _rng.randf() * 10.0
	_p_g[i * 3 + 1] = ink
	_p_g[i * 3 + 2] = float(glyph)


func _step_puffs(delta: float) -> void:
	var i := 0
	while i < _n:
		var o := i * 8
		_p_f[o] += delta
		if _p_f[o] >= _p_f[o + 1]:
			_n -= 1
			if i != _n:
				_p_pos[i] = _p_pos[_n]
				_p_vel[i] = _p_vel[_n]
				for k in 8:
					_p_f[o + k] = _p_f[_n * 8 + k]
				_p_col[i] = _p_col[_n]
				for k in 3:
					_p_g[i * 3 + k] = _p_g[_n * 3 + k]
			continue
		_p_vel[i] *= exp(-_p_f[o + 4] * delta)
		_p_vel[i].y -= _p_f[o + 5] * delta
		_p_pos[i] += _p_vel[i] * delta
		_p_f[o + 6] += _p_f[o + 7] * delta
		i += 1


func _write_billboards() -> void:
	var count := 0
	for i in _n:
		var o := i * 8
		var k := _p_f[o] / _p_f[o + 1]
		var glyph := int(_p_g[i * 3 + 2])
		var size: float
		var alpha: float
		if glyph == Glyph.BURST:
			size = lerpf(_p_f[o + 2], _p_f[o + 3], ease(k, 0.3))
			alpha = 1.0 - k * k
		else:
			size = lerpf(_p_f[o + 2], _p_f[o + 3], 1.0 - (1.0 - k) * (1.0 - k))
			alpha = clampf(k / 0.08, 0.0, 1.0) * (1.0 - k)
		var col := _p_col[i]
		_put(count, _p_pos[i], size, Color(col, col.a * alpha), _p_g[i * 3], _p_f[o + 6], _p_g[i * 3 + 1], glyph)
		count += 1
	for s: Array in _stickers:
		if count >= PUFF_MAX + STICKER_MAX:
			break
		_put(count, s[0] as Vector3, float(s[1]), s[2] as Color, float(count), float(s[4]), float(s[5]), int(s[3]))
		count += 1
	if count > 0:
		_mm.buffer = _buf
	_mm.visible_instance_count = count


func _put(i: int, at: Vector3, size: float, col: Color, seed: float, rot: float, ink: float, glyph: int) -> void:
	var o := i * 20
	var b := _buf
	b[o] = size
	b[o + 1] = 0.0
	b[o + 2] = 0.0
	b[o + 3] = at.x
	b[o + 4] = 0.0
	b[o + 5] = size
	b[o + 6] = 0.0
	b[o + 7] = at.y
	b[o + 8] = 0.0
	b[o + 9] = 0.0
	b[o + 10] = size
	b[o + 11] = at.z
	b[o + 12] = col.r
	b[o + 13] = col.g
	b[o + 14] = col.b
	b[o + 15] = col.a
	b[o + 16] = seed
	b[o + 17] = rot
	b[o + 18] = ink
	b[o + 19] = float(glyph)


# --- Sound ------------------------------------------------------------------------

## The fuse's hiss follows the bun, its pitch and level rising with the fuse
## (D6 up to A6, docs/audio.md), the panic layer fading in over BAO_PANIC; the
## dizzy loop plays on each Stunned Fighter while the Stun lasts.
func _sound(tw: Twists, fuse_on: bool, panic: bool, stunned: Array) -> void:
	if fuse_on and _hiss.stream != null:
		var burn := tw.bao_progress()
		_hiss.global_position = _bun_root.global_position
		_hiss.pitch_scale = lerpf(1.0, 1.498, burn)
		_hiss.volume_db = lerpf(-8.0, 0.0, burn)
		if not _hiss.playing:
			_hiss.play()
	elif _hiss.playing:
		_hiss.stop()
	if fuse_on and panic and _hiss_panic.stream != null:
		var k := clampf(1.0 - tw.bao_fuse / Rules.BAO_PANIC, 0.0, 1.0)
		_hiss_panic.global_position = _bun_root.global_position
		_hiss_panic.volume_db = lerpf(-18.0, 0.0, k)
		if not _hiss_panic.playing:
			_hiss_panic.play()
	elif _hiss_panic.playing:
		_hiss_panic.stop()
	for i in _dizzy.size():
		var p := _dizzy[i]
		var v: Node3D = (stunned[i] as Array)[0] as Node3D if i < stunned.size() else null
		if v != null and p.stream != null:
			p.global_position = v.global_position + Vector3(0, 1.5, 0)
			p.volume_db = -8.0
			if not p.playing:
				p.play()
		elif p.playing:
			p.stop()
