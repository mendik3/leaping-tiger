class_name AiBossView
extends BossView
## How LAO-9000, the Giant AI, looks (client only, look only; ADR 0014, 0015,
## 0016). Draws the snapshot's "boss" array (AiBoss.to_snapshot), in arena
## coordinates (this node stays at the origin):
##
## - its screen wall (AiWallModel: the .glb if there is one, else the code
##   model), the face across its middle screens following what it does, a blue
##   screen while it Overheats, NO SIGNAL while its power is out, a blue-screen
##   countdown in its Desperation, its shutdown once Defeated;
## - its Parts: cracks as they are hurt, sparks and smoke once broken;
## - above it, its terminal: the command for the coming Pattern typed out
##   through the Telegraph, so every Pattern is named before it fires;
## - on the floor, every Telegraph: the fan's rays, the volley's lanes from its
##   side screens, lock rings on every fighter it locks on to, each sweep's
##   start line with its gaps and the safe corridor they sweep along, where its
##   ads will pop up, and each fighter's Ctrl+Z ghost;
## - its shots (AiShotFx) and sweeps, as before;
## - its power cables running across the floor to the plugs, glowing while
##   plugged in, a ring filling as a fighter pulls one, the plug lying beside
##   its socket, sparking, once pulled;
## - its pop-up ads: garish windows floating over the arena, hiding what is
##   under them, each with its [X] and a ring on the floor under it to strike.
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
	AiBoss.Pattern.ADS: "popup --spam --all",
	AiBoss.Pattern.UNDO: "Ctrl+Z",
}
## What a shot shows, by kind.
const WALL_LINES := ["Segmentation fault (core dumped)", "npm WARN deprecated everything@1.0",
	"ERROR 418: I'm a teapot", "TODO: fix this later", "warning: unused variable 'joy'",
	"Traceback (most recent call last):", "404: day off not found", "rm: cannot remove 'you': Busy",
	"[OK] Started overtime.service", "undefined is not a function", "panic: too much work",
	"git push --force (again)"]
## Its pop-up ads: [headline, small print, background, ink].
const ADS := [
	# The headline and small print are translated where shown (their lines are marked).
	["HOT SINGLE SERVERS\nIN YOUR AREA", "click to meet them",  # l10n
		Color("ff5fa2"), Color("2a0614")],
	["DOWNLOAD MORE RAM\nFREE!!!", "100% legit",  # l10n
		Color("ffd43a"), Color("2b1d00")],
	["YOU WON A FREE\nDUMPLING!", "claim within 0.5 s",  # l10n
		Color("6ef0ff"), Color("00222b")],
	["1 WEIRD TRICK\nTO PARRY", "masters hate it",  # l10n
		Color("b388ff"), Color("170033")],
	["CLOUD STORAGE\n99% OFF", "your floor not included",  # l10n
		Color("9dff6a"), Color("102b00")],
	["LAO PREMIUM\nNO MORE ADS*", "*more ads",  # l10n
		Color("ff9a3c"), Color("2b1100")],
]
const AD_Y := 3.3  ## how high its ads float (m), over the fighters' heads
const GLYPH_COL := Color(1.0, 0.86, 0.28)
const COMMAND_COL := Color(1.0, 0.45, 0.22)
const LOCK_COL := Color(1.0, 0.18, 0.32)
const LASER := Color(2.6, 0.32, 0.8, 0.95)
const WALL_EDGE := Color(2.6, 0.85, 0.22, 0.95)
const UNDO_COL := Color(0.55, 0.75, 1.0)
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
var _ai: AiWallModel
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
var _cables: Array[StandardMaterial3D] = []  ## each plug's cable, glowing while plugged in
var _plug_heads: Array[Node3D] = []
var _plug_was := PackedFloat32Array()
var _ads: Dictionary = {}        ## ad serial -> its window (Node3D)
var _ghosts: Array[MeshInstance3D] = []
var _ghost_mat: StandardMaterial3D
var _dark_seen := 0              ## screens gone dark so far in its shutdown
var _smoke_at := 0.0
var _parts_hp := PackedFloat32Array()


func _build() -> void:
	_rng.seed = 9000
	_radius = float(Rules.boss("ai").get("radius", 18.0))
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_ai = AiWallModel.new()
	_model = _ai
	_body.add_child(_ai)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.32, 0.34, 0.36, 0.55)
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
	var top := AiBoss.wall_point(0.0, Rules.AI_SCREENS_RADIUS - 1.0)
	_prompt.position = Vector3(top.x, Rules.AI_SCREENS_HEIGHT + 2.6, top.y)
	add_child(_prompt)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(UNDO_COL, 0.35)
	_ghost_mat.no_depth_test = true
	_build_cables()


## Its power cables: from a socket at the foot of the wall, snaking over the
## floor to each plug; the plug a block in a jade-rimmed socket on the floor.
func _build_cables() -> void:
	var sock_mat := ModelKit.mat(Color("15181a"))
	var gold := ModelKit.metal(Color("d9a441"))
	for k in Rules.AI_PLUGS.size():
		var p: Vector2 = Rules.AI_PLUGS[k]
		var from := _ai.socket(k)
		var to := Vector3(p.x, 0.12, p.y)
		var pts: Array[Vector3] = []
		var n := 9
		var side := Vector3(-(to - from).z, 0, (to - from).x).normalized()
		for i in n:
			var f := float(i) / float(n - 1)
			var q := from.lerp(to, f) + side * sin(f * PI * 2.0 + float(k)) * 0.7 * sin(f * PI)
			q.y = lerpf(from.y, 0.14, minf(f * 4.0, 1.0))
			pts.append(q)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("101314")
		m.emission_enabled = true
		m.emission = Color(0.45, 0.65, 1.0)  # cool power blue: never jade, which only ever means safe
		m.emission_energy_multiplier = 0.2
		_cables.append(m)
		ModelKit.chain(self, m, pts, 0.16, 0.14)
		var plate := Node3D.new()
		plate.position = Vector3(p.x, 0.0, p.y)
		add_child(plate)
		ModelKit.part(plate, ModelKit.cyl(0.85, 0.95, 0.12), sock_mat, Vector3(0, 0.06, 0))
		ModelKit.part(plate, ModelKit.torus(0.78, 0.9), gold, Vector3(0, 0.12, 0))
		var head := Node3D.new()
		head.position = Vector3(p.x, 0.0, p.y)
		add_child(head)
		ModelKit.part(head, ModelKit.box(Vector3(0.7, 0.5, 0.5)), ModelKit.mat(Color("d9d2bf")), Vector3(0, 0.35, 0))
		ModelKit.part(head, ModelKit.box(Vector3(0.08, 0.3, 0.08)), gold, Vector3(-0.15, 0.1, 0))
		ModelKit.part(head, ModelKit.box(Vector3(0.08, 0.3, 0.08)), gold, Vector3(0.15, 0.1, 0))
		_plug_heads.append(head)
	_plug_was.resize(Rules.AI_PLUGS.size())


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


const SNAP_SIZE := 32  ## AiBoss.to_snapshot()'s length


func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < SNAP_SIZE:
		visible = false
		return
	visible = true
	if a.size() < SNAP_SIZE:
		a = b
	var src: Array = b if t > 0.5 else a
	var act := int(src[5])
	var act_time := float(src[6])
	var pattern := int(src[9])
	var telegraph := maxf(float(src[11]), 0.01)
	_hurt = maxf(0.0, _hurt - delta)
	_mood(act, act_time, pattern, telegraph, src)
	_ai.set_version(int(src[10]))
	_parts_hp = src[20]
	_ai.set_parts(_parts_hp)
	_ai.set_countdown(float(src[25]))
	_ai.tick(delta)
	_type_prompt(act, act_time, pattern, telegraph, src)
	_begin_frame()
	_draw_telegraph(src, act, act_time, pattern, telegraph)
	_draw_sweeps(a, b, t)
	_shots.draw(a[14], b[14], t, delta)
	_draw_plugs(src[21], float(src[29]), delta)
	_draw_ads(src[22], src[23], act, act_time, telegraph, delta)
	_draw_ghosts(src[24], act_time, telegraph)
	_end_frame()
	_update_dust(delta)
	_part_smoke(delta, act)
	if act != _last_act and act == AiBoss.Act.OVERHEAT:
		_puff(_top_of_wall(), 18, 2.5)
	if act == AiBoss.Act.OVERHEAT and _rng.randf() < delta * 6.0:
		_puff(_top_of_wall() + Vector3(_rng.randf_range(-4.0, 4.0), 0.0, 0.0), 1, 1.0)
	if act == AiBoss.Act.DEFEATED:
		_shutdown(act_time, src)
	_last_act = act


## Above the middle of its wall, for steam and smoke.
static func _top_of_wall() -> Vector3:
	return AiWallModel.at(0.0, Rules.AI_SCREENS_RADIUS - 0.5, Rules.AI_SCREENS_HEIGHT + 0.4)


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
		AiBoss.Act.POWER_OUT:
			mood = "power_out"
		AiBoss.Act.REBOOT:
			mood = "reboot"
			heat = 0.4
			_ai.set_progress(act_time / Rules.AI_REBOOT_TIME)
		AiBoss.Act.DEFEATED:
			mood = "dead"
		AiBoss.Act.INTERLUDE:
			mood = "smug" if act_time > 0.4 else "angry"
			heat = 0.5
	if float(s[25]) > 0.0 and act in [AiBoss.Act.IDLE, AiBoss.Act.TELEGRAPH, AiBoss.Act.FIRE]:
		mood = "angry"
		heat = 0.9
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
			col = AiScreen.ANGRY if AiBoss.is_big(pattern) else (UNDO_COL if pattern == AiBoss.Pattern.UNDO else AiScreen.PHOSPHOR)
			_ai.set_prompt(cmd, n)
		AiBoss.Act.FIRE:
			text = "> " + cmd
			col = AiScreen.ANGRY if AiBoss.is_big(pattern) else AiScreen.PHOSPHOR
			_ai.set_prompt(cmd, cmd.length())
		AiBoss.Act.OVERHEAT:
			text = tr("SYSTEM OVERHEATED: STRIKE NOW!")
			col = Color(1.0, 0.85, 0.3)
		AiBoss.Act.POWER_OUT:
			text = tr("POWER LOST: STRIKE NOW!")
			col = Color(1.0, 0.85, 0.3)
		AiBoss.Act.REBOOT:
			text = tr("rebooting...")
		AiBoss.Act.DEFEATED:
			text = "> shutdown -h now"
		AiBoss.Act.INTERLUDE:
			# Its phase Taunt, typed out on its screens and above it.
			var said: Array = s[19]
			var line := L10n.ai_taunt_text(String(said[0]), int(said[1]), String(said[2]), 0)
			var n := clampi(int(act_time * Rules.AI_TAUNT_CPS), 0, line.length())
			text = line.substr(0, n) + ("_" if n < line.length() or int(_time * 4.0) % 2 == 0 else " ")
			col = Color(1.0, 0.9, 0.45)
			_ai.set_prompt(line, n)
		_:
			_ai.set_prompt("", 0)
	if float(s[25]) > 0.0 and act != AiBoss.Act.POWER_OUT and act != AiBoss.Act.DEFEATED:
		text = tr("PANIC %02d  ·  %s") % [ceili(float(s[25])),
			text if act in [AiBoss.Act.TELEGRAPH, AiBoss.Act.FIRE] else tr("FINISH IT!")]
		col = Color(1.0, 0.85, 0.3) if int(_time * 4.0) % 2 == 0 else Color(0.6, 0.75, 1.0)
	_prompt.text = text
	_prompt.modulate = col
	_prompt.visible = act != AiBoss.Act.DEFEATED or act_time < 1.0


## Defeated: its shutdown on the screens (AiScreen), its last words, the
## screens going dark one by one with a click each, smoke from its roof.
func _shutdown(t: float, s: Array) -> void:
	var said: Array = s[19]
	var words := L10n.ai_taunt_text(String(said[0]), int(said[1]), String(said[2]), 0) if String(said[0]) == "defeat" else ""
	_ai.set_shutdown(t, words)
	var dark := 0
	for c in Rules.AI_SCREEN_COLS:
		for r in Rules.AI_SCREEN_ROWS:
			if t >= AiScreen.dark_at(c, r):
				dark += 1
	if dark > _dark_seen:
		_play("ui_click", -6.0, 0.6 + 0.04 * float(dark))
		_dark_seen = dark
	if _rng.randf() < 0.1:
		_puff(_top_of_wall() + Vector3(_rng.randf_range(-6.0, 6.0), 0.0, 0.0), 1, 0.8)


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

func _draw_telegraph(s: Array, act: int, act_time: float, pattern: int, telegraph: float) -> void:
	var facing := Vector2(0, 1)
	var targets: Array = s[12]
	var aims: PackedFloat32Array = s[13]
	var cols: PackedInt32Array = s[27]
	var k := clampf(act_time / telegraph, 0.0, 1.0) if act == AiBoss.Act.TELEGRAPH else 1.0
	var showing := act == AiBoss.Act.TELEGRAPH
	var m := AiBoss.muzzle_at(Rules.AI_SCREEN_COLS / 2)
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
					var from := AiBoss.muzzle_at(cols[i / 2]) if i / 2 < cols.size() else m
					var col := Color(COMMAND_COL, (0.25 + 0.45 * k) * (flicker if locked else 1.0))
					_strip(from, from + d * 30.0, Rules.AI_COMMAND_RADIUS * 2.0 + 0.3, Color(COMMAND_COL, 0.12 + 0.12 * k))
					_dashes(from, from + d * 30.0, 0.12, col)
					_ring(from, lerpf(0.4, 1.4, k), 0.14, Color(COMMAND_COL, 0.6))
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
	var each := int(s[30]) if s.size() > 30 else 1
	var fired := int(s[31]) if s.size() > 31 else int(s[17])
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
			text = (tr("PARRY!") if eta < 1.1 else ">_") + (" x%d" % left if left > 1 else "")
			col = Color(1.0, 0.95, 0.4) if eta < 0.5 else LOCK_COL
		elif act == AiBoss.Act.TELEGRAPH and each > 1:
			text = tr("LOCK x%d") % each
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
	var c := AiBoss.face_floor()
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
		for sp: Vector2 in _solid_spans(1.0, far, gaps):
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
	for sp: Vector2 in _solid_spans(1.0, minf(far, rim), gaps):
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


# --- Plugs, ads, ghosts, Parts ---------------------------------------------------

## Its plugs: the cable glows while plugged in; a ring fills on the floor as
## a fighter pulls one; pulled, the plug lies beside its socket, sparking, and
## a ring counts down to it going back in.
func _draw_plugs(plugs: PackedFloat32Array, locked: float, delta: float) -> void:
	for k in mini(Rules.AI_PLUGS.size(), plugs.size() / 3):
		var out := plugs[k * 3]
		var pull := plugs[k * 3 + 1]
		var p: Vector2 = Rules.AI_PLUGS[k]
		var head := _plug_heads[k]
		var m := _cables[k]
		if out > 0.0:
			head.position = Vector3(p.x + 1.0, 0.0, p.y + 0.6)
			head.rotation = Vector3(0, 0.8, PI * 0.5)
			m.emission_energy_multiplier = 0.0
			if _rng.randf() < delta * 5.0:
				_shots.flash(Vector3(p.x, 0.3, p.y), Color(0.6, 0.9, 1.0), 1.0, 0.18, false, 3.0)
			# How long until it goes back in.
			_ring(p, 1.05, 0.08, Color(0.6, 0.8, 1.0, 0.35), -PI * 0.5, -PI * 0.5 + TAU * out / Rules.AI_REPLUG_TIME)
		else:
			head.position = Vector3(p.x, 0.0, p.y) + Vector3(0, minf(pull / Rules.AI_UNPLUG_TIME, 1.0) * 0.35, 0)
			head.rotation = Vector3(0, 0, sin(_time * 40.0) * 0.08 * minf(pull, 1.0))
			m.emission_energy_multiplier = 0.12 + 0.18 * (0.5 + 0.5 * sin(_time * 4.0 + float(k)))
			if locked > 0.0:
				# Locked after a power out: a red ring winding down to when it can be pulled.
				_ring(p, Rules.AI_PLUG_RADIUS, 0.07, Color(1.0, 0.3, 0.25, 0.4), -PI * 0.5,
					-PI * 0.5 + TAU * locked / Rules.AI_PLUG_LOCK)
				continue
			# A jade ring marks it; it fills as a fighter pulls it.
			_ring(p, Rules.AI_PLUG_RADIUS, 0.09, Color(0.55, 0.75, 1.0, 0.45 + 0.2 * sin(_time * 3.0)))
			if pull > 0.0:
				var f := clampf(pull / Rules.AI_UNPLUG_TIME, 0.0, 1.0)
				_ring(p, Rules.AI_PLUG_RADIUS + 0.15, 0.22, Color(1.0, 0.9, 0.4, 0.9), -PI * 0.5, -PI * 0.5 + TAU * f)
		_plug_was[k] = out


## Its pop-up ads: each a garish window floating over the arena, with its [X]
## and a ring on the floor under the [X], where a strike closes it. Where the
## next ones will pop up flickers on the floor through their Telegraph.
func _draw_ads(ads: PackedFloat32Array, plan: PackedFloat32Array, act: int, act_time: float, telegraph: float,
		delta: float) -> void:
	var seen := {}
	for i in range(0, ads.size() - 4, 5):
		var serial := int(ads[i])
		var c := Vector2(ads[i + 1], ads[i + 2])
		var left := ads[i + 3]
		seen[serial] = true
		var win: Node3D = _ads.get(serial)
		if win == null:
			win = _make_ad(int(ads[i + 4]))
			win.position = Vector3(c.x, AD_Y, c.y)
			win.scale = Vector3.ONE * 0.15
			_ads[serial] = win
		var grow := minf(1.0, win.scale.x + delta * 6.0)
		win.scale = Vector3.ONE * grow
		win.visible = true
		var x := AiBoss.ad_x(c)
		var hot := 0.6 + 0.4 * sin(_time * 8.0)
		_ring(x, Rules.AI_AD_X_RADIUS, 0.12, Color(1.0, 0.25, 0.2, 0.9 * hot))
		_strip(x + Vector2(-0.35, -0.35), x + Vector2(0.35, 0.35), 0.1, Color(1.0, 0.3, 0.25, 0.9))
		_strip(x + Vector2(-0.35, 0.35), x + Vector2(0.35, -0.35), 0.1, Color(1.0, 0.3, 0.25, 0.9))
		# Its shadow on the floor, so where it hangs reads from any angle.
		var hs := Rules.AI_AD_SIZE * 0.5
		_strip(c - Vector2(hs.x, 0), c + Vector2(hs.x, 0), hs.y * 2.0, Color(0.0, 0.0, 0.0, 0.25), 0.03)
		if left < 0.6:
			win.scale = Vector3.ONE * maxf(0.05, left / 0.6)
	for serial: int in _ads.keys():
		if not seen.has(serial):
			var w: Node3D = _ads[serial]
			_shots.flash(w.position, Color(1.0, 0.95, 0.8), 2.5, 0.25, true, 2.0)
			w.queue_free()
			_ads.erase(serial)
	if act == AiBoss.Act.TELEGRAPH:
		var k := clampf(act_time / telegraph, 0.0, 1.0)
		var on := 0.5 + 0.5 * sin(_time * 22.0)
		for i in range(0, plan.size() - 1, 2):
			var c := Vector2(plan[i], plan[i + 1])
			var hs := Rules.AI_AD_SIZE * 0.5
			var col := Color(1.0, 0.45, 0.8, (0.25 + 0.5 * k) * on)
			_strip(c + Vector2(-hs.x, -hs.y), c + Vector2(hs.x, -hs.y), 0.12, col)
			_strip(c + Vector2(-hs.x, hs.y), c + Vector2(hs.x, hs.y), 0.12, col)
			_strip(c + Vector2(-hs.x, -hs.y), c + Vector2(-hs.x, hs.y), 0.12, col)
			_strip(c + Vector2(hs.x, -hs.y), c + Vector2(hs.x, hs.y), 0.12, col)


## One ad window: a coloured panel tilted toward the camera, a blue title bar
## with its red [X] in the far right corner, its headline and small print.
func _make_ad(art: int) -> Node3D:
	var a: Array = ADS[art % ADS.size()]
	var win := Node3D.new()
	win.top_level = true
	add_child(win)
	var size := Rules.AI_AD_SIZE
	var tilt := Node3D.new()
	tilt.rotation.x = -0.35  # leaning toward the match camera
	win.add_child(tilt)
	var back := StandardMaterial3D.new()
	back.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back.albedo_color = a[2]
	ModelKit.part(tilt, ModelKit.box(Vector3(size.x, 0.08, size.y)), back, Vector3.ZERO)
	var bar := StandardMaterial3D.new()
	bar.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar.albedo_color = Color("1d4fc4")
	ModelKit.part(tilt, ModelKit.box(Vector3(size.x, 0.1, 0.6)), bar, Vector3(0, 0.02, -size.y * 0.5 + 0.3))
	var x_mat := StandardMaterial3D.new()
	x_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	x_mat.albedo_color = Color("e8332a")
	var corner := Vector3(size.x * 0.5 - Rules.AI_AD_X_INSET, 0.06, -size.y * 0.5 + 0.3)
	ModelKit.part(tilt, ModelKit.box(Vector3(0.62, 0.12, 0.5)), x_mat, corner)
	var lx := _flat_label("X", 64, Color.WHITE)
	lx.position = corner + Vector3(0, 0.08, 0)
	tilt.add_child(lx)
	var title := _flat_label(tr("Advertisement"), 22, Color.WHITE)
	title.position = Vector3(-size.x * 0.5 + 1.2, 0.09, -size.y * 0.5 + 0.3)
	tilt.add_child(title)
	var head := _flat_label(tr(String(a[0])), 40, a[3])
	head.position = Vector3(0, 0.06, 0.1)
	tilt.add_child(head)
	var small := _flat_label(tr(String(a[1])), 24, Color(a[3], 0.8))
	small.position = Vector3(0, 0.06, size.y * 0.5 - 0.45)
	tilt.add_child(small)
	# A thin line from its [X] down to the ring on the floor.
	var stalk := MeshInstance3D.new()
	stalk.mesh = ModelKit.cyl(0.025, 0.025, AD_Y)
	stalk.material_override = x_mat
	stalk.position = Vector3(size.x * 0.5 - Rules.AI_AD_X_INSET, -AD_Y * 0.5, -size.y * 0.5 + Rules.AI_AD_X_INSET)
	win.add_child(stalk)
	return win


func _flat_label(text: String, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font = AiScreen.mono_font()
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 0
	l.text = text
	l.rotation.x = -PI / 2
	l.double_sided = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Ctrl+Z's Telegraph: each fighter's ghost where it will snap back to, and
## a dashed line from it to the fighter.
func _draw_ghosts(ghosts: PackedFloat32Array, act_time: float, telegraph: float) -> void:
	var n := ghosts.size() / 3
	while _ghosts.size() < n:
		var g := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.5
		cap.height = 1.7
		g.mesh = cap
		g.material_override = _ghost_mat
		g.top_level = true
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		_ghosts.append(g)
	var k := clampf(act_time / maxf(telegraph, 0.01), 0.0, 1.0)
	for i in _ghosts.size():
		_ghosts[i].visible = i < n
		if i >= n:
			continue
		var id := int(ghosts[i * 3])
		var at := Vector2(ghosts[i * 3 + 1], ghosts[i * 3 + 2])
		_ghosts[i].position = Vector3(at.x, 0.85, at.y)
		_ghost_mat.albedo_color = Color(UNDO_COL, 0.25 + 0.25 * k + 0.1 * sin(_time * 18.0))
		_ring(at, 0.7, 0.1, Color(UNDO_COL, 0.5 + 0.4 * k))
		if fighters_at.has(id):
			var p: Vector3 = fighters_at[id]
			_dashes(Vector2(p.x, p.z), at, 0.08, Color(UNDO_COL, 0.4 + 0.4 * k), 0.4)


## Smoke rising from its broken Parts, sparks now and then from the hurt ones.
func _part_smoke(delta: float, act: int) -> void:
	_smoke_at -= delta
	if _smoke_at > 0.0:
		return
	_smoke_at = 0.12
	for i in mini(_parts_hp.size(), Rules.AI_PARTS.size()):
		var hp := _parts_hp[i]
		if hp >= 0.66:
			continue
		var at := AiWallModel.part_anchor(Rules.AI_PARTS[i])
		if hp <= 0.0:
			_puff(at + Vector3(_rng.randf_range(-0.6, 0.6), 0.4, _rng.randf_range(-0.3, 0.3)), 1, 0.6)
		if _rng.randf() < (0.35 if hp <= 0.0 else 0.15) and act != AiBoss.Act.POWER_OUT:
			_shots.flash(at + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.6, 0.6), 0.3), Color(1.0, 0.8, 0.4),
				0.8, 0.15, false, 4.0)


# --- Events ----------------------------------------------------------------------

## Every new Giant AI sound goes through here, by its cue name (part_break,
## unplug, power_out, ad_pop, ad_close, ctrl_z, tile_delete, firewall,
## shutdown; desperation is a loop, started and stopped with _cue_loop): the
## file "ai_<name>" if there is one yet, else the older sound `fallback`.
func _cue(name: String, fallback: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _has_cue(name):
		AiSfx.play(sfx, name)
	else:
		_play(fallback, volume_db, pitch)


## A looping cue for `seconds` (its Desperation), or stopped with seconds 0.
## Without its file it plays its fallback once at the start.
func _cue_loop(name: String, seconds: float, fallback: String) -> void:
	if seconds <= 0.0:
		AiSfx.stop(sfx, name)
	elif _has_cue(name):
		AiSfx.loop(sfx, name, seconds)
	elif fallback != "":
		_play(fallback, 0.0, 1.0)


## Whether AiSfx has this cue and its sound file is loaded.
func _has_cue(name: String) -> bool:
	return sfx != null and AiSfx.CUES.has(name) and sfx.has(String(AiSfx.CUES[name]["f"]))


func on_event(ev: Dictionary) -> void:
	var face := AiWallModel.at(0.0, Rules.AI_SCREENS_RADIUS - 0.8, 2.6)
	match String(ev["t"]):
		"boss_hit":
			var dmg := float(ev.get("dmg", 0.0))
			_ai.flash(1.0 if bool(ev.get("stun", false)) or bool(ev.get("back", false)) else 0.4)
			var at := Vector3(float(ev.get("x", face.x)), 1.4, float(ev.get("z", face.z)))
			if bool(ev.get("back", false)):
				var lock := bool(ev.get("lock", false))
				AiSfx.play(sfx, "return_hit_lock" if lock else "return_hit")
				_hurt = 0.5
				_shake = maxf(_shake, 0.3 if lock else 0.05)
				_splinters(face, 10 if lock else 3)
			elif bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.8)
				_shake = maxf(_shake, clampf(dmg / 60.0, 0.06, 0.3))
				_shots.flash(at, Color(1.0, 0.9, 0.5), 2.0, 0.2, true, 3.0)
			else:
				_play("brace", -6.0, 1.3)  # a dull clang off its casing
				_hurt = 0.25
				_shots.flash(at, Color(0.8, 0.95, 1.0), 1.0, 0.12, false, 2.0)
		"ai_telegraph":
			AiSfx.telegraph(sfx, int(ev["p"]))
		"ai_fire":
			AiSfx.fire(sfx, int(ev["p"]))
			if int(ev["p"]) == AiBoss.Pattern.LOCK:
				_shake = maxf(_shake, 0.12)
		"ai_sweep":
			AiSfx.sweep(sfx, int(ev["p"]))
			if int(ev["p"]) == AiBoss.Pattern.WALL:
				_shake = maxf(_shake, 0.15)
		"ai_parry":
			AiSfx.play(sfx, "parry_lock" if bool(ev.get("lock", false)) else "parry")
		"ai_bat":
			_play("hit_1", -2.0, 1.5)
			_shots.flash(Vector3(float(ev["x"]), AiShotFx.HEIGHT, float(ev["z"])), Color(0.7, 1.0, 0.85), 1.4, 0.2, true, 3.0)
		"ai_shot_hit":
			var k := int(ev.get("k", 0))
			AiSfx.play(sfx, "lock_hit" if k == AiBoss.Shot.LOCK else "shot_hit")
			_shots.hit(Vector3(float(ev["x"]), AiShotFx.HEIGHT, float(ev["z"])), Vector2(float(ev.get("dx", 0.0)),
				float(ev.get("dz", 0.0))), k)
			_shake = maxf(_shake, 0.25 if k == AiBoss.Shot.LOCK else (0.1 if k == AiBoss.Shot.COMMAND else 0.06))
		"ai_sweep_hit":
			AiSfx.play(sfx, "sweep_hit")
			_shake = maxf(_shake, 0.12)
		"ai_overheat":
			AiSfx.overheat(sfx, float(ev.get("w", Rules.AI_OVERHEAT_TIME)))
			_shake = maxf(_shake, 0.4)
		"ai_reboot":
			AiSfx.reboot(sfx)
		"ai_interlude":
			_play("ui_join", -4.0, 0.55)
			_shots.flash(face + Vector3(0, 1.5, 1.5), Color(1.0, 0.9, 0.45), 9.0, 0.5, true, 2.0)
		"ai_phase":
			_play("twist", 0.0, 0.8)
			_shake = maxf(_shake, 0.35)
			_puff(_top_of_wall(), 24, 3.5)
		"ai_part_hit":
			var at := Vector3(float(ev["x"]), 1.6, float(ev["z"]))
			_shots.flash(at, Color(1.0, 0.85, 0.4), 1.6, 0.18, false, 4.0)
			_play("impact_thud", -6.0, 1.6)
		"ai_part_break":
			var at := AiWallModel.part_anchor(String(ev["part"]))
			_cue("part_break", "impact_thud", 0.0, 0.7)
			_play("smash_whistle", -8.0, 1.6)
			_splinters(at, 14)
			_puff(at, 16, 3.0)
			for q in 6:
				_shots.flash(at + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0.3), Color(1.0, 0.8, 0.35),
					1.8, 0.3, q == 0, 4.0)
			_shake = maxf(_shake, 0.35)
		"ai_channel":
			_play("swing_charge", -10.0, 1.8)
		"ai_unplug":
			var at := Vector3(float(ev["x"]), 0.4, float(ev["z"]))
			_cue("unplug", "slice", -1.0, 0.6)
			_shots.flash(at, Color(0.6, 0.9, 1.0), 3.0, 0.35, true, 4.0)
			_shake = maxf(_shake, 0.15)
		"ai_replug":
			_play("ui_click", -6.0, 0.8)
		"ai_power_out":
			_cue("power_out", "smash_whistle", 0.0, 0.35)
			_play("impact_thud", -2.0, 0.4)
			_shake = maxf(_shake, 0.45)
			_puff(_top_of_wall(), 20, 2.0)
		"ai_power_on":
			_play("ui_join", -3.0, 0.6)
		"ai_ads":
			_cue("ad_pop", "ui_join", -2.0, 1.6)
		"ai_ad_close":
			_cue("ad_close", "ui_click", 0.0, 0.9)
			_shots.flash(Vector3(float(ev["x"]), 1.0, float(ev["z"])), Color(1.0, 0.4, 0.35), 2.0, 0.25, true, 3.0)
		"ai_ctrl_z":
			_cue("ctrl_z", "flash_cut", 0.0, 0.5)
			_shake = maxf(_shake, 0.2)
			for mv: Array in ev.get("moved", []):
				_shots.flash(Vector3(float(mv[1]), 1.0, float(mv[2])), UNDO_COL, 1.8, 0.3, true, 3.0)
				_shots.flash(Vector3(float(mv[3]), 1.0, float(mv[4])), UNDO_COL, 2.4, 0.4, true, 3.0)
		"ai_desperation":
			_cue_loop("desperation", float(ev.get("w", Rules.AI_DESPERATION_TIME)), "sudden_death")
			_shake = maxf(_shake, 0.4)
		"ai_restore":
			_play("ui_join", 0.0, 0.5)
			_shots.flash(face + Vector3(0, 2.0, 1.0), Color(0.5, 0.75, 1.0), 10.0, 0.6, true, 3.0)
		"ai_desperation_end":
			_cue_loop("desperation", 0.0, "")
		"ai_tiles":
			_play("edge_crumble", -8.0, 1.3)
		"ai_tile_gone":
			_cue("tile_delete", "edge_crumble", -2.0, 0.8)
			_shake = maxf(_shake, 0.15)
		"ai_firewall_rise":
			_play("swing_charge", -8.0, 0.5)
		"ai_firewall":
			_cue("firewall", "twist_quake", -4.0, 1.2)
		"ai_shutdown":
			# Its shutdown cutscene starts (Defeated): the one sound for it.
			_cue_loop("desperation", 0.0, "")
			_cue("shutdown", "smash_whistle", -2.0, 0.6)
		"boss_defeated":
			AiSfx.stop(sfx, "overheat_loop")
			_shake = maxf(_shake, 0.5)
			_puff(_top_of_wall(), 30, 4.0)
			_dark_seen = 0
