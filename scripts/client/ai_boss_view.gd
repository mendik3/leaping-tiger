class_name AiBossView
extends BossView
## How LAO-9000, the Giant AI, looks (client only, look only; ADR 0014, ADR 0015).
## Draws the snapshot's "boss" array (AiBoss.to_snapshot):
##
## - its code model (AiBossModel), the face on its screen following what it
##   does, a blue screen while it Overheats;
## - above it, its terminal: the command for the coming Pattern typed out
##   through the Telegraph, so every Pattern is named before it fires;
## - on the floor, every Telegraph: the fan's rays, the volley's lanes, lock
##   rings on every fighter it locks on to, and each sweep's start line with
##   its gaps and the safe corridor they will sweep along;
## - its shots (AiShotFx): glowing orbs at chest height with halos, trails
##   and their glyph, command or ">_" cursor riding above, over a ring on the
##   floor exactly their size in the rules (so where they hit reads from
##   above), jade-white once Parried back; muzzle flashes, hit sparks;
## - its sweeps: a scan line or loading bar as a laser with a white-hot core,
##   a soft bloom and a shimmering scanline curtain; the wall of output as
##   dark panels of glowing text with hot edges, gaps left open;
## - its Interludes: the phase Taunt typed on its screen and its terminal.
##
## Readability first: shots and lasers are hot, light colours with dark
## outlines over the shrine's dark slate floor; safe places are jade.

## The command each Pattern types on its terminal.
const COMMANDS := {
	AiBoss.Pattern.FAN: "ls --spread *",
	AiBoss.Pattern.SPIRAL: "while(true) spin();",
	AiBoss.Pattern.VOLLEY: "rm -rf ./you",
	AiBoss.Pattern.SCAN: "scan --sweep --all",
	AiBoss.Pattern.WALL: "cat /dev/everything",
	AiBoss.Pattern.LOAD: "install patience.exe",
	AiBoss.Pattern.LOCK: "sudo lock --all",
}
## What a shot shows, by kind.
const WALL_LINES := ["Segmentation fault (core dumped)", "npm WARN deprecated everything@1.0",
	"ERROR 418: I'm a teapot", "TODO: fix this later", "warning: unused variable 'joy'",
	"Traceback (most recent call last):", "404: day off not found", "rm: cannot remove 'you': Busy",
	"[OK] Started overtime.service", "undefined is not a function", "panic: too much work",
	"git push --force (again)"]
const GLYPH_COL := Color(1.0, 0.86, 0.28)
const COMMAND_COL := Color(1.0, 0.45, 0.22)
const LOCK_COL := Color(1.0, 0.18, 0.32)
const LASER := Color(2.6, 0.32, 0.8, 0.95)
const WALL_EDGE := Color(2.6, 0.85, 0.22, 0.95)
## A laser's core and glow (additive, scanlines rolling along it).
const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float soft = exp(-across * across * 4.5);
	float core = exp(-across * across * 70.0);
	float scan = 0.75 + 0.25 * sin(UV.x * 9.0 - TIME * 28.0);
	float shimmer = 0.9 + 0.1 * sin(TIME * 53.0 + UV.x * 2.3);
	ALBEDO = COLOR.rgb * soft * scan * shimmer + vec3(core * 2.4);
	ALPHA = clamp(COLOR.a * max(soft, core), 0.0, 1.0);
}
"""
## Standing curtains of light: scanlines rising through them, flickering.
const CURTAIN_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float lines = 0.55 + 0.45 * step(0.4, fract(UV.y * 12.0 - TIME * 2.5));
	float flick = 0.85 + 0.15 * sin(TIME * 41.0 + UV.x * 1.7);
	ALBEDO = COLOR.rgb * lines * flick;
	ALPHA = clamp(COLOR.a, 0.0, 1.0);
}
"""
const SAFE := Color(0.35, 1.0, 0.65)
const WARN := Color(1.0, 0.55, 0.3)

## Fighters' drawn positions this frame (id -> Vector3), for the lock rings;
## the client fills it in (set_fighters).
var fighters_at: Dictionary = {}
var _ai: AiBossModel
var _ground: ImmediateMesh
var _curtain: ImmediateMesh
var _beams: ImmediateMesh
var _drawing := {}            ## ImmediateMesh -> whether a surface is open
var _shots: AiShotFx
var _wall_labels: Array[Label3D] = []
var _lock_labels: Array[Label3D] = []
var _prompt: Label3D
var _hurt := 0.0
var _last_act := -1
var _radius := 18.0


func _build() -> void:
	_rng.seed = 9000
	_radius = float(Rules.boss("ai").get("radius", 18.0))
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_ai = AiBossModel.new()
	_model = _ai
	_body.add_child(_ai)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.75, 0.78, 0.8, 0.5)
	_wood_mat = ModelKit.mat(Color("ffd76a"))
	_ground = ImmediateMesh.new()
	add_child(_layer(_ground, 0.0))
	_curtain = ImmediateMesh.new()
	add_child(_layer(_curtain, 0.0, CURTAIN_SHADER))
	_beams = ImmediateMesh.new()
	add_child(_layer(_beams, 0.0, BEAM_SHADER))
	_shots = AiShotFx.new()
	add_child(_shots)
	_prompt = Label3D.new()
	_prompt.font = AiScreen.mono_font()
	_prompt.font_size = 60
	_prompt.pixel_size = 0.011
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.modulate = AiScreen.PHOSPHOR
	_prompt.outline_modulate = Color(0.0, 0.06, 0.04)
	_prompt.outline_size = 22
	_prompt.no_depth_test = true
	_prompt.render_priority = 3
	_prompt.position = Vector3(0, 6.4, 0)
	add_child(_prompt)


## A drawing layer in world space: unshaded, see-through, vertex-coloured, or
## drawn with `shader` (additive glow layers).
func _layer(mesh: ImmediateMesh, y: float, shader := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if shader != "":
		var sh := Shader.new()
		sh.code = shader
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.render_priority = 1
		mi.material_override = sm
	else:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.disable_receive_shadows = true
		mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.position.y = y
	return mi


## The client's fighters, where they are drawn (id -> Vector3).
func set_fighters(at: Dictionary) -> void:
	fighters_at = at


func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 20:
		visible = false
		return
	visible = true
	if a.size() < 20:
		a = b
	var src: Array = b if t > 0.5 else a
	var act := int(src[5])
	var act_time := float(src[6])
	var pattern := int(src[9])
	var telegraph := maxf(float(src[11]), 0.01)
	position = Vector3(float(b[1]), 0.0, float(b[2]))
	var facing := Vector2(float(b[3]), float(b[4]))
	_body.rotation.y = atan2(-facing.x, -facing.y)
	_hurt = maxf(0.0, _hurt - delta)
	_mood(act, act_time, pattern, telegraph, src)
	_ai.set_version(int(src[10]))
	_ai.tick(delta)
	_type_prompt(act, act_time, pattern, telegraph, src)
	_begin_frame()
	_draw_telegraph(src, act, act_time, pattern, telegraph, facing)
	_draw_sweeps(a, b, t)
	_shots.draw(a[14], b[14], t, delta)
	_end_frame()
	_update_dust(delta)
	if act != _last_act and act == AiBoss.Act.OVERHEAT:
		_puff(position + Vector3(0, 5.0, 0.6), 18, 2.5)
	if act == AiBoss.Act.OVERHEAT and _rng.randf() < delta * 6.0:
		_puff(position + Vector3(_rng.randf_range(-2.0, 2.0), 5.2, _rng.randf_range(0.0, 1.5)), 1, 1.0)
	_last_act = act


func _mood(act: int, act_time: float, pattern: int, telegraph: float, s: Array) -> void:
	var mood := "idle"
	var heat := 0.0
	match act:
		AiBoss.Act.TELEGRAPH:
			mood = "type" if act_time < telegraph * 0.45 else _pattern_mood(pattern)
			heat = 0.3 if AiBoss.is_big(pattern) else 0.1
		AiBoss.Act.FIRE:
			mood = _pattern_mood(pattern)
			heat = 0.7 if AiBoss.is_big(pattern) else 0.3
		AiBoss.Act.OVERHEAT:
			mood = "bsod"
			heat = 1.0
			_ai.set_progress(act_time / maxf(float(s[16]), 0.1))
		AiBoss.Act.REBOOT:
			mood = "reboot"
			heat = 0.4
			_ai.set_progress(act_time / Rules.AI_REBOOT_TIME)
		AiBoss.Act.DEFEATED:
			mood = "dead"
		AiBoss.Act.INTERLUDE:
			mood = "smug" if act_time > 0.4 else "angry"
			heat = 0.5
	if _hurt > 0.0 and act in [AiBoss.Act.IDLE, AiBoss.Act.TELEGRAPH, AiBoss.Act.FIRE]:
		mood = "hurt"
	_ai.set_mood(mood)
	_ai.set_heat(heat)


static func _pattern_mood(pattern: int) -> String:
	match pattern:
		AiBoss.Pattern.LOCK:
			return "lock"
		AiBoss.Pattern.VOLLEY, AiBoss.Pattern.WALL:
			return "angry"
	return "smug"


## Its terminal above it: the command typed out over the first 70% of the
## Telegraph, then held while it fires.
func _type_prompt(act: int, act_time: float, pattern: int, telegraph: float, s: Array) -> void:
	var cmd := String(COMMANDS.get(pattern, ""))
	var text := "> _" if int(_time * 2.5) % 2 == 0 else ">  "
	var col := AiScreen.PHOSPHOR
	match act:
		AiBoss.Act.TELEGRAPH:
			var n := int(ceilf(float(cmd.length()) * clampf(act_time / (telegraph * 0.7), 0.0, 1.0)))
			text = "> " + cmd.substr(0, n) + ("_" if n < cmd.length() or int(_time * 4.0) % 2 == 0 else " ")
			col = AiScreen.ANGRY if AiBoss.is_big(pattern) else AiScreen.PHOSPHOR
			_ai.set_prompt(cmd, n)
		AiBoss.Act.FIRE:
			text = "> " + cmd
			col = AiScreen.ANGRY if AiBoss.is_big(pattern) else AiScreen.PHOSPHOR
			_ai.set_prompt(cmd, cmd.length())
		AiBoss.Act.OVERHEAT:
			text = "SYSTEM OVERHEATED: STRIKE NOW!"
			col = Color(1.0, 0.85, 0.3)
		AiBoss.Act.REBOOT:
			text = "rebooting..."
		AiBoss.Act.DEFEATED:
			text = "> shutdown -h now"
		AiBoss.Act.INTERLUDE:
			# Its phase Taunt, typed out on its screen and above it.
			var said: Array = s[19]
			var line := Rules.ai_taunt_text(String(said[0]), int(said[1]), String(said[2]), 0)
			var n := clampi(int(act_time * Rules.AI_TAUNT_CPS), 0, line.length())
			text = line.substr(0, n) + ("_" if n < line.length() or int(_time * 4.0) % 2 == 0 else " ")
			col = Color(1.0, 0.9, 0.45)
			_ai.set_prompt(line, n)
		_:
			_ai.set_prompt("", 0)
	_prompt.text = text
	_prompt.modulate = col
	_prompt.visible = true


# --- Drawing helpers ------------------------------------------------------------

func _begin_frame() -> void:
	_ground.clear_surfaces()
	_curtain.clear_surfaces()
	_beams.clear_surfaces()
	_drawing = {_ground: false, _curtain: false, _beams: false}


func _end_frame() -> void:
	for im: ImmediateMesh in [_ground, _curtain, _beams]:
		if bool(_drawing[im]):
			im.surface_end()


func _tri(im: ImmediateMesh, p: Array[Vector3], col: Color) -> void:
	if not bool(_drawing[im]):
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_drawing[im] = true
	for v: Vector3 in p:
		im.surface_set_color(col)
		im.surface_add_vertex(v)


func _quad(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(im, [a, b, c, a, c, d], col)


## A flat strip on the floor from p0 to p1, w wide.
func _strip(p0: Vector2, p1: Vector2, w: float, col: Color, y := 0.05) -> void:
	var d := p1 - p0
	if d.length() < 0.01:
		return
	var s := Vector2(-d.y, d.x).normalized() * w * 0.5
	_quad(_ground, Vector3(p0.x + s.x, y, p0.y + s.y), Vector3(p1.x + s.x, y, p1.y + s.y),
		Vector3(p1.x - s.x, y, p1.y - s.y), Vector3(p0.x - s.x, y, p0.y - s.y), col)


## A standing curtain of light from p0 to p1, h tall, fading upward, with
## scanlines rising through it.
func _wall(p0: Vector2, p1: Vector2, h: float, col: Color) -> void:
	var top := Color(col, 0.0)
	if not bool(_drawing[_curtain]):
		_curtain.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_drawing[_curtain] = true
	var span := p0.distance_to(p1)
	var v := [Vector3(p0.x, 0.02, p0.y), Vector3(p1.x, 0.02, p1.y), Vector3(p1.x, h, p1.y),
		Vector3(p0.x, 0.02, p0.y), Vector3(p1.x, h, p1.y), Vector3(p0.x, h, p0.y)]
	var uv := [Vector2(0, 0), Vector2(span, 0), Vector2(span, h), Vector2(0, 0), Vector2(span, h), Vector2(0, h)]
	var c := [col, col, top, col, top, top]
	for i in 6:
		_curtain.surface_set_color(c[i])
		_curtain.surface_set_uv(uv[i])
		_curtain.surface_add_vertex(v[i])


## A laser lying on the floor from p0 to p1, w wide: a white-hot core in a
## soft glow of col, scanlines running along it.
func _beam(p0: Vector2, p1: Vector2, w: float, col: Color, y := 0.07) -> void:
	var d := p1 - p0
	var span := d.length()
	if span < 0.01:
		return
	var s := Vector2(-d.y, d.x) / span * w * 0.5
	if not bool(_drawing[_beams]):
		_beams.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_drawing[_beams] = true
	var v := [Vector3(p0.x + s.x, y, p0.y + s.y), Vector3(p1.x + s.x, y, p1.y + s.y), Vector3(p1.x - s.x, y, p1.y - s.y),
		Vector3(p0.x + s.x, y, p0.y + s.y), Vector3(p1.x - s.x, y, p1.y - s.y), Vector3(p0.x - s.x, y, p0.y - s.y)]
	var uv := [Vector2(0, 0), Vector2(span, 0), Vector2(span, 1), Vector2(0, 0), Vector2(span, 1), Vector2(0, 1)]
	for i in 6:
		_beams.surface_set_color(col)
		_beams.surface_set_uv(uv[i])
		_beams.surface_add_vertex(v[i])


## A ring (or a stretch of one, angles a0 to a1) on the floor.
func _ring(c: Vector2, r: float, w: float, col: Color, a0 := 0.0, a1 := TAU, y := 0.06) -> void:
	var segs := maxi(8, int(absf(a1 - a0) * maxf(r, 0.5) * 3.0))
	for k in segs:
		var u0 := lerpf(a0, a1, float(k) / float(segs))
		var u1 := lerpf(a0, a1, float(k + 1) / float(segs))
		var d0 := Vector2.from_angle(u0)
		var d1 := Vector2.from_angle(u1)
		var i0 := c + d0 * (r - w * 0.5)
		var o0 := c + d0 * (r + w * 0.5)
		var i1 := c + d1 * (r - w * 0.5)
		var o1 := c + d1 * (r + w * 0.5)
		_quad(_ground, Vector3(i0.x, y, i0.y), Vector3(o0.x, y, o0.y), Vector3(o1.x, y, o1.y), Vector3(i1.x, y, i1.y), col)


func _dashes(p0: Vector2, p1: Vector2, w: float, col: Color, dash := 0.8) -> void:
	var total := p0.distance_to(p1)
	var d := (p1 - p0) / maxf(total, 0.001)
	var x := fmod(_time * 2.0, dash * 2.0) - dash * 2.0
	while x < total:
		_strip(p0 + d * maxf(x, 0.0), p0 + d * minf(x + dash, total), w, col)
		x += dash * 2.0


# --- Telegraphs ------------------------------------------------------------------

func _muzzle(facing: Vector2) -> Vector2:
	return Vector2(position.x, position.z) + facing * Rules.AI_MUZZLE


func _draw_telegraph(s: Array, act: int, act_time: float, pattern: int, telegraph: float, facing: Vector2) -> void:
	var targets: Array = s[12]
	var aims: PackedFloat32Array = s[13]
	var k := clampf(act_time / telegraph, 0.0, 1.0) if act == AiBoss.Act.TELEGRAPH else 1.0
	var showing := act == AiBoss.Act.TELEGRAPH
	var m := _muzzle(facing)
	var flicker := 0.75 + 0.25 * sin(_time * 30.0)
	match pattern:
		AiBoss.Pattern.FAN:
			if showing and aims.size() >= 2:
				var aim := Vector2(aims[0], aims[1])
				var n := Rules.AI_FAN_SHOTS
				for i in n:
					var a := deg_to_rad(Rules.AI_FAN_SPREAD_DEG) * (float(i) / float(n - 1) - 0.5)
					var d := aim.rotated(a)
					_strip(m, m + d * lerpf(4.0, 16.0, k), 0.14, Color(GLYPH_COL, 0.2 + 0.45 * k))
		AiBoss.Pattern.SPIRAL:
			if showing:
				_ring(m, lerpf(0.6, 2.4, k), 0.18, Color(GLYPH_COL, 0.3 + 0.5 * k))
				var arms: int = Rules.AI_SPIRAL_ARMS[clampi(int(s[10]) - 1, 0, Rules.AI_SPIRAL_ARMS.size() - 1)]
				for i in arms:
					var d := Vector2.from_angle(_time * 2.0 + TAU * float(i) / float(arms))
					if absf(facing.angle_to(d)) < deg_to_rad(Rules.AI_SPIRAL_ARC_DEG) * 0.5:
						_strip(m, m + d * lerpf(2.0, 6.0, k), 0.14, Color(GLYPH_COL, 0.25 + 0.4 * k))
		AiBoss.Pattern.VOLLEY:
			if showing:
				var locked := act_time >= telegraph - Rules.AI_VOLLEY_LOCK
				for i in range(0, aims.size() - 1, 2):
					var d := Vector2(aims[i], aims[i + 1])
					var col := Color(COMMAND_COL, (0.25 + 0.45 * k) * (flicker if locked else 1.0))
					_strip(m, m + d * 26.0, Rules.AI_COMMAND_RADIUS * 2.0 + 0.3, Color(COMMAND_COL, 0.12 + 0.12 * k))
					_dashes(m, m + d * 26.0, 0.12, col)
		AiBoss.Pattern.LOCK:
			for id: Variant in targets:
				if not fighters_at.has(int(id)):
					continue
				var p: Vector3 = fighters_at[int(id)]
				var at := Vector2(p.x, p.z)
				if showing:
					var r := lerpf(2.6, 0.95, k)
					_ring(at, r, 0.16, Color(LOCK_COL, 0.5 + 0.4 * k))
					for q in 4:
						var d := Vector2.from_angle(TAU * float(q) / 4.0 + _time * 1.5)
						_strip(at + d * (r - 0.35), at + d * (r + 0.35), 0.12, Color(LOCK_COL, 0.8))
	if act == AiBoss.Act.INTERLUDE and act_time < Rules.AI_INTERLUDE_WARN:
		var w := clampf(act_time / Rules.AI_INTERLUDE_WARN, 0.0, 1.0)
		_ring(m, lerpf(0.6, 2.2, w), 0.16, Color(GLYPH_COL, 0.3 + 0.5 * w))
		for i in Rules.AI_INTERLUDE_SHOTS:
			var d := facing.rotated(lerpf(-1.0, 1.0, (float(i) + 0.5) / float(Rules.AI_INTERLUDE_SHOTS))
				* deg_to_rad(Rules.AI_SPIRAL_ARC_DEG) * 0.5)
			_strip(m, m + d * lerpf(1.5, 4.5, w), 0.12, Color(GLYPH_COL, 0.2 + 0.4 * w))
	_lock_prompts(s, act)


## "PARRY!" over each fighter whose Lock-on shot is coming (the nearest one,
## with how many more follow it on the beat), with a ring on the floor closing
## in as it nears. While the Lock-on is Telegraphed: how many each will get.
func _lock_prompts(s: Array, act: int) -> void:
	var shots: PackedFloat32Array = s[14]
	# Each fighter's nearest Lock-on shot (fighter id -> [eta, shot x, shot z]) and how many are coming.
	var next := {}
	var coming := {}
	for i in range(0, shots.size() - 6, 7):
		if int(shots[i + 1]) != AiBoss.Shot.LOCK:
			continue
		var who := int(shots[i + 6])
		if not fighters_at.has(who):
			continue
		var p: Vector3 = fighters_at[who]
		var at := Vector2(p.x, p.z)
		var shot := Vector2(shots[i + 2], shots[i + 3])
		var eta := shot.distance_to(at) / maxf(Vector2(shots[i + 4], shots[i + 5]).length(), 0.1)
		coming[who] = int(coming.get(who, 0)) + 1
		if not next.has(who) or eta < float((next[who] as Array)[0]):
			next[who] = [eta, shot.x, shot.y]
	var each := int(s[20]) if s.size() > 20 else 1
	var fired := int(s[21]) if s.size() > 21 else int(s[17])
	var targets: Array = s[12]
	var firing := int(s[9]) == AiBoss.Pattern.LOCK and (act == AiBoss.Act.TELEGRAPH or act == AiBoss.Act.FIRE)
	var used := 0
	for k in (targets.size() if firing else 0):
		var who := int(targets[k])
		if not fighters_at.has(who):
			continue
		var p: Vector3 = fighters_at[who]
		var at := Vector2(p.x, p.z)
		var text := ""
		var col := LOCK_COL
		if next.has(who):
			var n: Array = next[who]
			var eta := float(n[0])
			_ring(at, 0.75 + clampf(eta, 0.0, 2.0) * 0.9, 0.14, Color(LOCK_COL, 0.85))
			_strip(Vector2(float(n[1]), float(n[2])), at, 0.08, Color(LOCK_COL, 0.35))
			# Still to come for this fighter: those in flight and those not yet fired.
			# Shot j goes to targets[j % size], so this fighter has had fired / size, plus one if k < fired % size.
			var had := fired / targets.size() + (1 if k < fired % targets.size() else 0)
			var left := int(coming[who]) + maxi(0, each - had)
			text = ("PARRY!" if eta < 1.1 else ">_") + (" x%d" % left if left > 1 else "")
			col = Color(1.0, 0.95, 0.4) if eta < 0.5 else LOCK_COL
		elif act == AiBoss.Act.TELEGRAPH and each > 1:
			text = "LOCK x%d" % each
		else:
			continue
		while _lock_labels.size() <= used:
			var l := _label(54, LOCK_COL)
			l.top_level = true
			l.no_depth_test = true
			l.render_priority = 4
			add_child(l)
			_lock_labels.append(l)
		var lbl := _lock_labels[used]
		lbl.visible = true
		lbl.text = text
		lbl.modulate = col
		lbl.position = Vector3(at.x, 3.3, at.y)
		used += 1
	for j in range(used, _lock_labels.size()):
		_lock_labels[j].visible = false


# --- Sweeps ----------------------------------------------------------------------

func _draw_sweeps(a: Array, b: Array, t: float) -> void:
	var sa: Array = a[15]
	var sb: Array = b[15]
	var labels := 0
	for i in sb.size():
		var s: Dictionary = (sb[i] as Dictionary).duplicate()
		if i < sa.size() and int((sa[i] as Dictionary)["no"]) == int(s["no"]) and int((sa[i] as Dictionary)["k"]) == int(s["k"]):
			var o: Dictionary = sa[i]
			if int(s["k"]) == AiBoss.Sweep.LINE:
				s["at"] = lerpf(float(o["at"]), float(s["at"]), t)
			else:
				s["ang"] = lerp_angle(float(o["ang"]), float(s["ang"]), t)
		if int(s["k"]) == AiBoss.Sweep.LINE:
			labels = _draw_line_sweep(s, labels)
		else:
			_draw_arc_sweep(s)
	for j in range(labels, _wall_labels.size()):
		_wall_labels[j].visible = false


## The pieces of [lo, hi] left open by gaps (flat [centre, half, ...]).
static func _solid_spans(lo: float, hi: float, gaps: PackedFloat32Array) -> Array[Vector2]:
	var spans: Array[Vector2] = [Vector2(lo, hi)]
	for g in range(0, gaps.size() - 1, 2):
		var g0 := gaps[g] - gaps[g + 1]
		var g1 := gaps[g] + gaps[g + 1]
		var next: Array[Vector2] = []
		for sp: Vector2 in spans:
			if g1 <= sp.x or g0 >= sp.y:
				next.append(sp)
				continue
			if g0 > sp.x:
				next.append(Vector2(sp.x, g0))
			if g1 < sp.y:
				next.append(Vector2(g1, sp.y))
		spans = next
	return spans


func _draw_line_sweep(s: Dictionary, labels: int) -> int:
	var n: Vector2 = s["n"]
	var side := Vector2(-n.y, n.x)
	var at := float(s["at"])
	var half := float(s["half"])
	var gaps: PackedFloat32Array = s["gaps"]
	var warn := float(s["warn"])
	var wall := int(s["p"]) == AiBoss.Pattern.WALL
	var reach := sqrt(maxf(_radius * _radius - at * at, 0.0)) + 0.6
	if warn > 0.0:
		# Where it starts, which way it rolls, and the corridors its gaps sweep along.
		var k := clampf(1.0 - warn / 2.0, 0.0, 1.0)
		for sp: Vector2 in _solid_spans(-reach, reach, gaps):
			_dashes(n * at + side * sp.x, n * at + side * sp.y, 0.16 if not wall else half * 2.0, Color(WARN if not wall else
				Color(0.1, 0.3, 0.2), 0.35 + 0.4 * k))
		for g in range(0, gaps.size() - 1, 2):
			var c := gaps[g]
			var gh := gaps[g + 1]
			var to := float(s["to"])
			var far := sqrt(maxf(_radius * _radius - c * c, 0.0))
			var from_at := at
			var p0 := n * from_at + side * c
			var p1 := n * minf(to, far) + side * c
			_strip(p0, p1, gh * 2.0, Color(SAFE, 0.1 + 0.12 * k), 0.035)
			_strip(p0 + side * gh, p1 + side * gh, 0.08, Color(SAFE, 0.5 + 0.3 * k), 0.04)
			_strip(p0 - side * gh, p1 - side * gh, 0.08, Color(SAFE, 0.5 + 0.3 * k), 0.04)
		# Chevrons showing which way it will roll.
		for q in 5:
			var base := n * (at + 1.0 + float(q) * 0.0) + side * lerpf(-reach * 0.7, reach * 0.7, float(q) / 4.0)
			var tip := base + n * 0.9
			_strip(base + side * 0.5, tip, 0.12, Color(WARN, 0.6 * k))
			_strip(base - side * 0.5, tip, 0.12, Color(WARN, 0.6 * k))
		return labels
	for sp: Vector2 in _solid_spans(-reach, reach, gaps):
		var p0 := n * at + side * sp.x
		var p1 := n * at + side * sp.y
		if wall:
			# Hot like every hazard (jade is only ever safe): dark panels of
			# glowing output with white-hot orange edges, the leading one
			# brightest.
			_strip(p0, p1, half * 2.0, Color(0.07, 0.025, 0.015, 0.92))
			var seams := int((sp.y - sp.x) / 2.2)
			for q in range(1, seams):
				var at_q := p0 + (p1 - p0) * float(q) / float(seams)
				_strip(at_q - n * half, at_q + n * half, 0.06, Color(WALL_EDGE, 0.25))
			_beam(p0 - n * half, p1 - n * half, 0.35, Color(WALL_EDGE, 0.6))
			_beam(p0 + n * half, p1 + n * half, 0.6, WALL_EDGE)
			_wall(p0 + n * half, p1 + n * half, 1.4, Color(WALL_EDGE, 0.42))
			_wall(p0 - n * half, p1 - n * half, 1.0, Color(WALL_EDGE, 0.22))
			# Lines of output scrolling past inside it, kept inside the span.
			var span_len := sp.y - sp.x
			var count := int(span_len / 5.5)
			for q in count:
				while _wall_labels.size() <= labels:
					var l := _label(30, Color(1.9, 1.45, 0.55), false)
					l.top_level = true
					l.no_depth_test = true
					l.render_priority = 2
					add_child(l)
					_wall_labels.append(l)
				var lbl := _wall_labels[labels]
				var x := sp.x + (float(q) + 0.5) * span_len / float(count)
				var c := n * at + side * x
				lbl.visible = true
				lbl.position = Vector3(c.x, 0.1, c.y)
				lbl.rotation = Vector3(-PI / 2, atan2(side.x, side.y) + PI / 2, 0)
				lbl.text = WALL_LINES[(q + labels + int(_time * 5.0)) % WALL_LINES.size()]
				lbl.text = lbl.text.substr(0, 22)
				labels += 1
		else:
			_beam(p0, p1, half * 2.0 + 0.9, LASER)
			_wall(p0, p1, 1.6, Color(LASER, 0.42))
	# Jade posts at each gap's edges, so the way through stands out.
	for g in range(0, gaps.size() - 1, 2):
		for e: float in [-1.0, 1.0]:
			var p := n * at + side * (gaps[g] + e * gaps[g + 1])
			_ring(p, 0.22, 0.14, Color(SAFE, 0.95))
	return labels


func _draw_arc_sweep(s: Dictionary) -> void:
	var c := Vector2(position.x, position.z)
	var ang := float(s["ang"])
	var half := float(s["half"])
	var gaps: PackedFloat32Array = s["gaps"]
	var warn := float(s["warn"])
	var turn := float(s["turn"])
	var far := _radius * 2.0
	var dir := Vector2.from_angle(ang)
	# How far the beam runs before it leaves the arena.
	var b := c.dot(dir)
	var rim := -b + sqrt(maxf(b * b - (c.length_squared() - _radius * _radius), 0.0))
	if warn > 0.0:
		var k := clampf(1.0 - warn / 2.0, 0.0, 1.0)
		var end := float(s["to"])
		for sp: Vector2 in _solid_spans(Rules.AI_BODY_RADIUS, far, gaps):
			_dashes(c + dir * sp.x, c + dir * minf(sp.y, rim), 0.16, Color(WARN, 0.4 + 0.4 * k))
		for g in range(0, gaps.size() - 1, 2):
			_ring(c, gaps[g], gaps[g + 1] * 2.0, Color(SAFE, 0.1 + 0.12 * k), minf(ang, end), maxf(ang, end), 0.035)
			_ring(c, gaps[g] - gaps[g + 1], 0.08, Color(SAFE, 0.6), minf(ang, end), maxf(ang, end), 0.04)
			_ring(c, gaps[g] + gaps[g + 1], 0.08, Color(SAFE, 0.6), minf(ang, end), maxf(ang, end), 0.04)
		# Chevrons showing which way it will turn.
		var side := Vector2(-dir.y, dir.x) * signf(turn)
		for q in 4:
			var base := c + dir * (5.0 + float(q) * 3.0)
			_strip(base + dir * 0.5, base + side * 0.9, 0.12, Color(WARN, 0.6 * k))
			_strip(base - dir * 0.5, base + side * 0.9, 0.12, Color(WARN, 0.6 * k))
		return
	for sp: Vector2 in _solid_spans(Rules.AI_BODY_RADIUS, minf(far, rim), gaps):
		var p0 := c + dir * sp.x
		var p1 := c + dir * sp.y
		_beam(p0, p1, half * 2.0 + 0.9, LASER)
		_wall(p0, p1, 1.6, Color(LASER, 0.42))
	for g in range(0, gaps.size() - 1, 2):
		_ring(c, gaps[g] - gaps[g + 1], 0.08, Color(SAFE, 0.5), ang - 0.6, ang + 0.6, 0.04)
		_ring(c, gaps[g] + gaps[g + 1], 0.08, Color(SAFE, 0.5), ang - 0.6, ang + 0.6, 0.04)
		# A loading bar's percentage, floating at its gap.
	var done := 0.0
	var span := deg_to_rad(Rules.AI_LOAD_ARC_DEG)
	done = clampf(1.0 - absf(angle_difference(ang, float(s["to"]))) / span, 0.0, 1.0)
	_prompt.text = "> patience.exe [%s%s] %d%%" % ["#".repeat(int(done * 10.0)),
		".".repeat(10 - int(done * 10.0)), int(done * 100.0)]


# --- Shots -----------------------------------------------------------------------

func _label(size: int, col: Color, billboard := true) -> Label3D:
	var l := Label3D.new()
	l.font = AiScreen.mono_font()
	l.font_size = size
	l.pixel_size = 0.012
	l.modulate = col
	l.outline_modulate = Color(0.04, 0.02, 0.02)
	l.outline_size = 16
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = true
	return l


# --- Events ----------------------------------------------------------------------

func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"boss_hit":
			var dmg := float(ev.get("dmg", 0.0))
			_ai.flash(1.0 if bool(ev.get("stun", false)) or bool(ev.get("back", false)) else 0.4)
			if bool(ev.get("back", false)):
				_play("hit_full", -2.0 if bool(ev.get("lock", false)) else -8.0, 1.3)
				_hurt = 0.5
				_shake = maxf(_shake, 0.3 if bool(ev.get("lock", false)) else 0.05)
				_splinters(position + Vector3(0, 3.0, -1.0), 10 if bool(ev.get("lock", false)) else 3)
			elif bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.8)
				_shake = maxf(_shake, clampf(dmg / 60.0, 0.06, 0.3))
			else:
				_play("brace", -6.0, 1.3)  # a dull clang off its casing
				_hurt = 0.25
		"ai_telegraph":
			_play("ui_click", -4.0, 1.6)
			if int(ev["p"]) == AiBoss.Pattern.LOCK:
				_play("swing_charge", -2.0, 1.5)
			elif AiBoss.is_big(int(ev["p"])):
				_play("swing_charge", -4.0, 0.7)
		"ai_fire":
			match int(ev["p"]):
				AiBoss.Pattern.FAN, AiBoss.Pattern.SPIRAL:
					_play("pingpong_pok", -6.0, 0.7)
				AiBoss.Pattern.VOLLEY:
					_play("slice", -3.0, 1.4)
				AiBoss.Pattern.LOCK:
					_play("signature", -2.0, 1.4)
					_shake = maxf(_shake, 0.12)
		"ai_sweep":
			_play("flash_cut", -4.0, 0.55)
			if int(ev["p"]) == AiBoss.Pattern.WALL:
				_play("twist_quake", -8.0, 1.3)
				_shake = maxf(_shake, 0.15)
		"ai_parry":
			_play("parry", 0.0, 1.2 if bool(ev.get("lock", false)) else 1.5)
		"ai_shot_hit":
			var k := int(ev.get("k", 0))
			_play("hit_2" if k == AiBoss.Shot.LOCK else "hit_1", -3.0, 1.2)
			_shots.hit(Vector3(float(ev["x"]), AiShotFx.HEIGHT, float(ev["z"])), Vector2(float(ev.get("dx", 0.0)),
				float(ev.get("dz", 0.0))), k)
			_shake = maxf(_shake, 0.25 if k == AiBoss.Shot.LOCK else (0.1 if k == AiBoss.Shot.COMMAND else 0.06))
		"ai_sweep_hit":
			_play("hit_1", -3.0, 0.8)
			_shake = maxf(_shake, 0.12)
		"ai_overheat":
			_play("smash_whistle", -2.0, 0.45)
			_play("impact_thud", 0.0, 0.5)
			_shake = maxf(_shake, 0.4)
		"ai_reboot":
			_play("ui_join", -2.0, 0.7)
		"ai_interlude":
			_play("ui_join", -4.0, 0.55)
			_shots.flash(position + Vector3(0, 4.0, 1.5), Color(1.0, 0.9, 0.45), 9.0, 0.5, true, 2.0)
		"ai_phase":
			_play("twist", 0.0, 0.8)
			_shake = maxf(_shake, 0.35)
			_puff(position + Vector3(0, 4.5, 0.0), 24, 3.5)
		"boss_defeated":
			_play("smash_whistle", -2.0, 0.6)
			_shake = maxf(_shake, 0.5)
			_puff(position + Vector3(0, 3.5, 0.0), 30, 4.0)
