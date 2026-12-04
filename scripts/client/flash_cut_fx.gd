class_name FlashCutFx
extends Node3D
## The look of a Flash Cut (glossary) in the arena, client only, look only:
## the 閃 ("flash") character as it starts, pale afterimages strung along the
## dash, an ink-brush slash across the floor and a crisp white cut line along
## the whole path when it ends, and a white flash and ink spatter on every
## fighter it slices.
##
## It follows each fighter's drawn state (track(), every frame after the pose),
## so the own fighter's predicted cut shows at once, not a snapshot later.

const GLYPH := "閃"
const GHOST_STEP := 0.028  ## at least this many seconds between afterimages...
const GHOST_GAP := 0.5     ## ...and this many metres travelled, so a blocked cut leaves no pile of them
const GHOST_MAX := 8       ## afterimages per cut at most
const GHOST_LIFE := 0.3
const GHOST_TINT := Color(0.88, 0.94, 1.0, 0.45)
const INK_LIFE := 1.8      ## the brush stroke on the floor
const SLASH_LIFE := 0.45   ## the white cut line along the path
const FLASH_TIME := 0.2    ## a sliced fighter's white flash
const DASH_GLOW := Color(0.55, 0.62, 0.75)  ## the cutter's own glow while untouchable
const FLOOR_Y := 0.07
const SLASH_Y := 0.85

## fighter id -> {"from", "last", "ghost_at": Vector3, "acc": float, "ghosts": int}: a cut being drawn.
var _cuts: Dictionary = {}
## fighter id -> seconds left of its white flash.
var _flash: Dictionary = {}
## Each running effect: {"node", "age", "life", "kind", "mat", "alpha", ...}
var _live: Array[Dictionary] = []
var _brush: ArrayMesh
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_brush = _brush_mesh()


## Call every frame for every fighter, after it is posed. Returns true on the
## frame its Flash Cut starts (for the sound).
func track(id: int, view: Node3D, state: int) -> bool:
	var pos := view.position
	var started := false
	if state == Fighter.State.FLASH_CUT:
		if not _cuts.has(id):
			_cuts[id] = {"from": pos, "last": pos, "ghost_at": pos, "acc": GHOST_STEP, "ghosts": 0}
			_start(view)
			started = true
		var c: Dictionary = _cuts[id]
		var last: Vector3 = c["last"]
		if pos.distance_to(last) > 0.05:
			_floor_stroke(last, pos, 0.42, Color(UiStyle.INK, 0.55), INK_LIFE * 0.6)
			c["last"] = pos
		c["acc"] = float(c["acc"]) + get_process_delta_time()
		if float(c["acc"]) >= GHOST_STEP and int(c["ghosts"]) < GHOST_MAX \
				and pos.distance_to(c["ghost_at"] as Vector3) >= GHOST_GAP:
			c["acc"] = 0.0
			c["ghost_at"] = pos
			c["ghosts"] = int(c["ghosts"]) + 1
			_ghost(view)
	elif _cuts.has(id):
		# Ends where it was last seen dashing (not where a parry's push-back or a
		# server correction has since carried it), never longer than a cut.
		var c: Dictionary = _cuts[id]
		var from: Vector3 = c["from"]
		var to: Vector3 = c["last"]
		var run := to - from
		if run.length() > Rules.FLASH_CUT_DISTANCE + 0.3:
			to = from + run.normalized() * (Rules.FLASH_CUT_DISTANCE + 0.3)
		_finish(from, to)
		_cuts.erase(id)
	# Glow: pale while untouchable in the dash, white when just sliced.
	var glow := Color.BLACK
	if state == Fighter.State.FLASH_CUT:
		glow = DASH_GLOW
	var fl := float(_flash.get(id, 0.0))
	if fl > 0.0:
		glow = Color.WHITE * (0.6 + 0.9 * fl / FLASH_TIME)
	if glow != Color.BLACK:
		for m in view.get_meta("fur", []) as Array:
			(m as StandardMaterial3D).emission = glow
	return started


## A fighter was sliced: it flashes white, a cut mark crosses it and ink
## spatters off to the side it was knocked.
func slice(id: int, view: Node3D, across: Vector2) -> void:
	_flash[id] = FLASH_TIME
	var at := view.position + Vector3(0, float(view.get_meta("h", 1.6)) * 0.45, 0)
	var side := Vector3(across.x, 0, across.y).normalized() if across.length_squared() > 0.0001 else Vector3.RIGHT
	# A short diagonal white cut across the body.
	var mark := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(1.0, 0.05, 0.05)
	mark.mesh = bar
	var mat := _unshaded(Color(1, 1, 1, 1), true)
	mark.material_override = mat
	add_child(mark)
	var fwd := side.cross(Vector3.UP).normalized()
	var diag := (fwd + Vector3.UP * 0.7).normalized()  # rising across the body, square to the knock
	mark.global_transform = Transform3D(Basis(diag, side.cross(diag).normalized(), side), at)
	_live.append({"node": mark, "age": 0.0, "life": 0.22, "kind": "mark", "mat": mat, "alpha": 1.0, "len": 1.8})
	# Ink drops flung off sideways.
	for i in 9:
		var drop := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = _rng.randf_range(0.04, 0.09)
		ball.height = ball.radius * 2.0
		ball.radial_segments = 6
		ball.rings = 3
		drop.mesh = ball
		var dm := _unshaded(Color(UiStyle.INK, 0.9))
		drop.material_override = dm
		add_child(drop)
		drop.position = at
		var v := side * _rng.randf_range(3.0, 7.0) + fwd * _rng.randf_range(-2.0, 2.0) \
			+ Vector3(0, _rng.randf_range(1.0, 4.0), 0)
		_live.append({"node": drop, "age": 0.0, "life": 0.6, "kind": "drop", "mat": dm, "alpha": 0.9,
			"p0": at, "v": v})


## Removes every running effect (a new Round).
func clear() -> void:
	for e in _live:
		(e["node"] as Node3D).queue_free()
	_live.clear()
	_cuts.clear()
	_flash.clear()


func _process(delta: float) -> void:
	for id: int in _flash.keys():
		_flash[id] = float(_flash[id]) - delta
		if float(_flash[id]) <= 0.0:
			_flash.erase(id)
	var i := _live.size() - 1
	while i >= 0:
		var e: Dictionary = _live[i]
		e["age"] = float(e["age"]) + delta
		var p := clampf(float(e["age"]) / float(e["life"]), 0.0, 1.0)
		var node: Node3D = e["node"]
		var mat: StandardMaterial3D = e["mat"]
		var alpha := float(e["alpha"])
		match String(e["kind"]):
			"ghost":
				mat.albedo_color.a = alpha * (1.0 - p) * (1.0 - p)
			"stroke":
				mat.albedo_color.a = alpha * (1.0 - smoothstep(0.55, 1.0, p))
			"slash":
				# Flashes on at full length, then thins to a hairline and fades.
				var thin := 1.0 - ease(p, 0.6)
				node.scale = Vector3(1.0, maxf(0.02, thin), maxf(0.02, thin))
				mat.albedo_color.a = alpha * (1.0 - p)
			"mark":
				var grow := ease(clampf(p * 3.0, 0.0, 1.0), 0.3)
				node.scale = Vector3(maxf(0.01, float(e["len"]) * grow), 1.0 - 0.8 * p, 1.0 - 0.8 * p)
				mat.albedo_color.a = alpha * (1.0 - smoothstep(0.4, 1.0, p))
			"glyph":
				var label := node as Label3D
				label.scale = Vector3.ONE * lerpf(1.2, 1.0, ease(clampf(float(e["age"]) / 0.1, 0.0, 1.0), 0.4))
				label.modulate.a = alpha * (1.0 - smoothstep(0.4, 1.0, p))
				label.outline_modulate.a = label.modulate.a
			"drop":
				var t := float(e["age"])
				var pos := (e["p0"] as Vector3) + (e["v"] as Vector3) * t + Vector3(0, -12.0 * t * t, 0)
				node.position = Vector3(pos.x, maxf(0.05, pos.y), pos.z)
				mat.albedo_color.a = alpha * (1.0 - smoothstep(0.6, 1.0, p))
		if p >= 1.0:
			node.queue_free()
			_live.remove_at(i)
		i -= 1


## The cut begins: its character over the fighter and a white ring at its feet.
func _start(view: Node3D) -> void:
	var label := Label3D.new()
	label.text = GLYPH
	label.font = UiStyle.brush_font()
	label.font_size = 100
	label.pixel_size = 0.013
	label.outline_size = 12
	label.modulate = UiStyle.INK
	label.outline_modulate = Color(0.92, 0.97, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	add_child(label)
	label.position = view.position + Vector3(0, float(view.get_meta("head_top", 1.6)) + 0.9, 0)
	_live.append({"node": label, "age": 0.0, "life": 0.6, "kind": "glyph", "mat": StandardMaterial3D.new(), "alpha": 0.55})


## An afterimage: a pale, fading copy of the fighter's body and club as posed now.
func _ghost(view: Node3D) -> void:
	var g := Node3D.new()
	add_child(g)
	g.global_transform = view.global_transform
	var mat := _unshaded(GHOST_TINT)
	mat.no_depth_test = false
	for part: String in ["Body", "Club"]:
		var n := view.get_node_or_null(part) as Node3D
		if n == null or not n.visible:
			continue
		var copy := n.duplicate() as Node3D
		g.add_child(copy)
		copy.transform = n.transform
		_tint(copy, mat)
	_live.append({"node": g, "age": 0.0, "life": GHOST_LIFE, "kind": "ghost", "mat": mat, "alpha": GHOST_TINT.a})


func _tint(n: Node, mat: Material) -> void:
	if n is Label3D:
		(n as Label3D).visible = false
	elif n is GeometryInstance3D:
		(n as GeometryInstance3D).material_override = mat
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_tint(c, mat)


## The cut is over: one bold ink stroke along the whole path, a crisp white
## line above it that flashes and thins away, and ink flicked off its end.
func _finish(from: Vector3, to: Vector3) -> void:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	if d.length() < 0.3:
		return
	_floor_stroke(from, to, 0.85, Color(UiStyle.INK, 0.85), INK_LIFE)
	_floor_stroke(from + Vector3(0, 0.005, 0), to, 0.22, Color(UiStyle.CREAM, 0.7), INK_LIFE * 0.5)
	var line := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(1.0, 0.07, 0.07)
	line.mesh = bar
	var mat := _unshaded(Color(1, 1, 1, 1), true)
	line.material_override = mat
	add_child(line)
	var dir := d.normalized()
	var mid := (from + to) * 0.5
	line.global_transform = Transform3D(_axes(dir, d.length() + 1.0), Vector3(mid.x, SLASH_Y, mid.z))
	_live.append({"node": line, "age": 0.0, "life": SLASH_LIFE, "kind": "slash", "mat": mat, "alpha": 1.0})


## The burst where a Flash Cut ends: ink flicked out all round its end point,
## to Rules.FLASH_CUT_BURST_RADIUS, with a pale ring under it.
func burst(at: Vector3) -> void:
	var r := Rules.FLASH_CUT_BURST_RADIUS
	for i in 10:
		var a := TAU * (float(i) + 0.3 * sin(float(i) * 7.1)) / 10.0
		var d := Vector3(cos(a), 0, sin(a))
		_floor_stroke(at + d * r * 0.25, at + d * r * (0.85 + 0.2 * sin(float(i) * 3.7)), 0.35,
			Color(UiStyle.INK, 0.8), INK_LIFE * 0.7)
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		_floor_stroke(at + Vector3(cos(a0), 0, sin(a0)) * r, at + Vector3(cos(a1), 0, sin(a1)) * r, 0.18,
			Color(UiStyle.CREAM, 0.6), INK_LIFE * 0.4)


## A tapered brush stroke on the floor from a to b, width w.
func _floor_stroke(a: Vector3, b: Vector3, w: float, color: Color, life: float) -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := d.length()
	if length < 0.02:
		return
	var node := MeshInstance3D.new()
	node.mesh = _brush
	var mat := _unshaded(color)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var dir := d / length
	var start := Vector3(a.x, FLOOR_Y, a.z) - dir * w * 0.25
	node.global_transform = Transform3D(Basis(dir * (length + w * 0.5), Vector3.UP, dir.cross(Vector3.UP) * w), start)
	_live.append({"node": node, "age": 0.0, "life": life, "kind": "stroke", "mat": mat, "alpha": color.a})


## Scales a unit bar along dir to `length` (x), keeping it thin across.
func _axes(dir: Vector3, length: float) -> Basis:
	var x := dir.normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Basis(x * length, Vector3.UP, z)


## A brush stroke in xz from x = 0 to 1, width 1 at its widest: a blunt,
## heavy start that tapers to a dry, split tail.
func _brush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var w0 := _brush_width(u0)
		var w1 := _brush_width(u1)
		for v: Vector3 in [Vector3(u0, 0, -w0), Vector3(u0, 0, w0), Vector3(u1, 0, w1),
				Vector3(u0, 0, -w0), Vector3(u1, 0, w1), Vector3(u1, 0, -w1)]:
			st.add_vertex(v)
	return st.commit()


static func _brush_width(u: float) -> float:
	return 0.5 * sqrt(clampf(u / 0.06, 0.0, 1.0)) * (1.0 - 0.85 * pow(u, 1.6))


func _unshaded(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.5
	return m
