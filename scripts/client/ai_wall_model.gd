class_name AiWallModel
extends Node3D
## LAO-9000's body (client only, look only): its screen wall, a towering
## curved wall of monitors across the back of the Jade Server Shrine, in arena
## coordinates (the arena's centre at the origin; the wall's face the arc of
## Rules.AI_SCREENS_RADIUS, Rules.AI_SCREENS_HALF_ARC_DEG either side of -z),
## so what you see is what stops you. One AiScreen canvas is spread over all
## its screens, a cell each, so its face spans the middle ones.
##
## Built from assets/bosses/ai_wall.glb if that file is there (the modeler's
## conventions: a root AiWall; screens Screen_00, Screen_01, ... left to
## right, top row first, each with a child Face quad that takes the screen's
## picture; breakable parts Part_<id> (Part_screen_l, Part_fan_l, Part_fan_r,
## Part_screen_r, Part_antenna), each with its intact child and a Broken
## child; cable sockets as empties Socket_<n>), placed as it comes; else built
## here from primitives: stone plinth, lacquered frames and black bezels round
## each screen, two cooling fans in the bottom row, a tiled roof with a gold
## ridge, and its antenna mast past the right end.
##
## The view drives it through a small interface: set_mood(), set_prompt(),
## set_version(), set_progress(), set_heat(), set_parts(), set_countdown(),
## set_shutdown(), flash() and tick(); part_anchor() and socket() tell where
## its effects and cables go.

const GLB := "res://assets/bosses/ai_wall.glb"
const ROW_Y: Array[float] = [4.05, 1.65]  ## each row's middle height (top row first)
const ROW_H := 2.2
const FILL := 0.9  ## a screen's width, of its column's

var screen: AiScreen
var from_glb := false
var _viewport: SubViewport
var _screen_mats: Array[StandardMaterial3D] = []
var _glow_mats: Array[StandardMaterial3D] = []
var _fans: Dictionary = {}    ## "fan_l"/"fan_r" -> the spinning blades
var _parts: Dictionary = {}   ## part id -> [intact node, broken node]
var _sockets: Array[Vector3] = []
var _antenna_light: StandardMaterial3D
var _flash := 0.0
var _heat := 0.0
var _t := 0.0
var _part_hp := PackedFloat32Array()


func _init() -> void:
	name = "AiWall"
	_viewport = SubViewport.new()
	_viewport.size = AiScreen.SIZE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen = AiScreen.new()
	_viewport.add_child(screen)
	add_child(_viewport)
	if not _build_from_glb():
		_build()


# --- Geometry -------------------------------------------------------------------

## A point on the wall at angle u (AiBoss.wall_point), r from the centre, y up.
static func at(u: float, r: float, y: float) -> Vector3:
	var p := AiBoss.wall_point(u, r)
	return Vector3(p.x, y, p.y)


## Turns a node at angle u to face the arena's centre (its +Z to the middle).
static func facing_in(n: Node3D, u: float) -> void:
	n.rotation.y = -u


## A screen's picture: its cell of the canvas, for a wall of `cols` by
## `rows` screens (the code model's Rules.AI_SCREEN_COLS by AI_SCREEN_ROWS;
## a .glb may have its own grid, over which the one canvas is spread alike).
func _screen_mat(c: int, r: int, cols := Rules.AI_SCREEN_COLS, rows := Rules.AI_SCREEN_ROWS) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _viewport.get_texture()
	m.uv1_scale = Vector3(1.0 / float(cols), 1.0 / float(rows), 1.0)
	m.uv1_offset = Vector3(float(c) / float(cols), float(r) / float(rows), 0.0)
	_screen_mats.append(m)
	return m


# --- From the .glb -----------------------------------------------------------------

## The modeler's wall: an arc of GLB_RADIUS round its origin, which stands
## GLB_RADIUS behind the arena's centre, its screens GLB_COLS by GLB_ROWS.
## It is drawn in so its arc is the rules' (Rules.AI_SCREENS_RADIUS, its
## half-arc Rules.AI_SCREENS_HALF_ARC_DEG matching the model's): what you see
## is what stops you.
const GLB_RADIUS := 19.5
const GLB_COLS := 7
const GLB_ROWS := 3


func _build_from_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var scene := load(GLB) as PackedScene
	if scene == null:
		return false
	var root := scene.instantiate() as Node3D
	if root == null:
		return false
	var wall := root if root.name == "AiWall" else root.get_node_or_null("AiWall") as Node3D
	if wall == null:
		wall = root.find_child("AiWall", true, false) as Node3D
	if wall == null:
		root.free()
		return false
	# Its arc drawn in to the rules' radius across the floor, but kept its full
	# height: a towering wall, not a small one.
	var k := Rules.AI_SCREENS_RADIUS / GLB_RADIUS
	root.scale = Vector3(k, 1.0, k)
	root.position = Vector3(0.0, 0.0, -Rules.AI_SCREENS_RADIUS)
	add_child(root)
	var found := 0
	var count := 0
	while wall.find_child("Screen_%02d" % count, true, false) != null:
		count += 1
	var cols := GLB_COLS
	var rows := maxi(1, count / cols) if count > 0 else GLB_ROWS
	for i in count:
		var n := wall.find_child("Screen_%02d" % i, true, false)
		var face := n.find_child("Face", true, false) as MeshInstance3D if n != null else null
		if face != null:
			face.material_override = _screen_mat(i % cols, i / cols, cols, rows)
			found += 1
	for part: String in Rules.AI_PARTS:
		var n := wall.find_child("Part_" + part, true, false) as Node3D
		if n == null:
			continue
		var broken := n.find_child("Broken", true, false) as Node3D
		var intact := n.find_child("Intact", true, false) as Node3D
		if intact == null:
			for ch in n.get_children():
				if ch != broken and ch is Node3D:
					intact = ch
		if broken != null:
			broken.visible = false
		_parts[part] = [intact, broken]
		if part.begins_with("fan") and intact != null:
			var blades := intact.find_child("Blades", true, false) as Node3D
			_fans[part] = blades if blades != null else intact
	var s := 0
	while true:
		var sock := wall.find_child("Socket_%d" % s, true, false) as Node3D
		if sock == null:
			break
		_sockets.append(_to_here(sock))
		s += 1
	from_glb = found > 0
	if not from_glb:
		root.queue_free()
		_parts.clear()
		_fans.clear()
		_sockets.clear()
		_screen_mats.clear()
	return from_glb


## Where node n (somewhere under this model) is, in this model's (the
## arena's) coordinates, before any of it is in the tree.
func _to_here(n: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != self:
		if at is Node3D:
			xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf.origin


# --- The code model ------------------------------------------------------------------

func _build() -> void:
	var stone := ModelKit.mat(Color("3a3f3c"))
	var stone_dark := ModelKit.mat(Color("262b29"))
	var lacquer := ModelKit.mat(Color("6e1c16"))
	var frame := ModelKit.mat(Color("d9d2bf"))  # old beige computer plastic, aged like bone
	frame.roughness = 0.6
	var bezel := ModelKit.mat(Color("121517"))
	var tile := ModelKit.mat(Color("23292c"))
	var gold := ModelKit.metal(Color("d9a441"))
	var jade := ModelKit.mat(Color("2c5a48"))
	var big := Rules.AI_SCREENS_RADIUS
	var half := AiBoss.half_arc()
	var cols := Rules.AI_SCREEN_COLS
	var step := 2.0 * half / float(cols)
	var col_w := 2.0 * big * sin(step * 0.5)
	# The plinth: a stone step all along the face, and the bulk behind it.
	for c in cols:
		var u := AiBoss.col_angle(c)
		var node := Node3D.new()
		node.position = at(u, big, 0.0)
		facing_in(node, u)
		add_child(node)
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.02, 0.5, 0.9)), stone, Vector3(0, 0.25, -0.3))
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.02, 0.06, 0.1)), gold, Vector3(0, 0.52, 0.12))
		# The column's frame and its depth behind the screens.
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.02, Rules.AI_SCREENS_HEIGHT - 0.5, 2.6)), frame,
			Vector3(0, 0.5 + (Rules.AI_SCREENS_HEIGHT - 0.5) * 0.5, -1.45))
		for r in Rules.AI_SCREEN_ROWS:
			var y := ROW_Y[r]
			var is_fan := r == 1 and (c == int(Rules.AI_PART_COL["fan_l"]) or c == int(Rules.AI_PART_COL["fan_r"]))
			ModelKit.part(node, ModelKit.box(Vector3(col_w * FILL + 0.12, ROW_H + 0.12, 0.12)), bezel, Vector3(0, y, -0.1))
			if is_fan:
				_fan(node, c == int(Rules.AI_PART_COL["fan_l"]), y, col_w, bezel, gold)
				continue
			var q := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(col_w * FILL, ROW_H)
			q.mesh = quad
			q.material_override = _screen_mat(c, r)
			q.position = Vector3(0, y, -0.03)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(q)
		# Lacquered posts between the columns.
		ModelKit.part(node, ModelKit.box(Vector3(0.16, Rules.AI_SCREENS_HEIGHT - 0.4, 0.2)), lacquer,
			Vector3(col_w * 0.5, 0.5 + (Rules.AI_SCREENS_HEIGHT - 0.5) * 0.5, -0.05))
		# The roof: dark tiles on a beam, a gold ridge, eaves curling up at the ends.
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.05, 0.3, 3.4)), lacquer,
			Vector3(0, Rules.AI_SCREENS_HEIGHT - 0.05, -1.2))
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.06, 0.24, 3.9)), tile,
			Vector3(0, Rules.AI_SCREENS_HEIGHT + 0.25, -1.1), Vector3(0.18, 0, 0))
		ModelKit.part(node, ModelKit.box(Vector3(col_w + 0.06, 0.1, 0.12)), gold,
			Vector3(0, Rules.AI_SCREENS_HEIGHT + 0.62, -2.1))
		# A strip of light under the screens, glowing with its heat.
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("6dffb0")
		_glow_mats.append(glow)
		ModelKit.part(node, ModelKit.box(Vector3(col_w * 0.85, 0.06, 0.04)), glow, Vector3(0, 0.38, 0.17))
	# The ends: stone pillars with jade caps and the left end's cable trunk.
	for side: float in [-1.0, 1.0]:
		var u := side * half
		var node := Node3D.new()
		node.position = at(u, big + 0.5, 0.0)
		facing_in(node, u)
		add_child(node)
		ModelKit.part(node, ModelKit.box(Vector3(0.9, Rules.AI_SCREENS_HEIGHT + 0.6, 3.6)), stone_dark,
			Vector3(0, (Rules.AI_SCREENS_HEIGHT + 0.6) * 0.5, -0.8))
		ModelKit.part(node, ModelKit.box(Vector3(1.1, 0.4, 3.8)), jade, Vector3(0, Rules.AI_SCREENS_HEIGHT + 0.8, -0.8))
	# The seal on its roof: 劳, labour.
	var seal := Label3D.new()
	seal.text = "劳"
	seal.font = UiStyle.glyph_font()
	seal.font_size = 160
	seal.pixel_size = 0.012
	seal.modulate = Color("ffd97a")
	seal.outline_modulate = Color("6e1712")
	seal.outline_size = 22
	# Off to one side of the roof, clear of its terminal above the middle.
	seal.position = at(AiBoss.col_angle(1), big - 0.1, Rules.AI_SCREENS_HEIGHT + 1.25)
	seal.rotation.y = -AiBoss.col_angle(1)
	add_child(seal)
	_antenna(gold, stone, lacquer)
	_side_screens()
	# Cable sockets at the foot of the wall, one per plug, toward it.
	for p: Vector2 in Rules.AI_PLUGS:
		var u := clampf(AiBoss.wall_angle(p), -half + 0.06, half - 0.06)
		_sockets.append(at(u, big - 0.05, 0.25))
		var sock := Node3D.new()
		sock.position = at(u, big, 0.0)
		facing_in(sock, u)
		add_child(sock)
		ModelKit.part(sock, ModelKit.box(Vector3(0.9, 0.7, 0.4)), bezel, Vector3(0, 0.35, 0.1))
		ModelKit.part(sock, ModelKit.box(Vector3(0.6, 0.1, 0.05)), gold, Vector3(0, 0.62, 0.32))


## A cooling fan filling a bottom-row slot: a housing ring, a grille and five
## blades that spin (stopped and bent once it breaks).
func _fan(node: Node3D, left: bool, y: float, col_w: float, bezel: StandardMaterial3D, gold: StandardMaterial3D) -> void:
	var id := "fan_l" if left else "fan_r"
	var intact := Node3D.new()
	intact.position = Vector3(0, y, 0)
	node.add_child(intact)
	var r := minf(col_w * FILL, ROW_H) * 0.45
	ModelKit.part(intact, ModelKit.box(Vector3(col_w * FILL, ROW_H, 0.08)), ModelKit.mat(Color("1a1f1e")), Vector3(0, 0, -0.08))
	ModelKit.part(intact, ModelKit.torus(r, r + 0.12), gold, Vector3(0, 0, 0.02), Vector3(PI / 2, 0, 0))
	var blades := Node3D.new()
	intact.add_child(blades)
	var blade := ModelKit.mat(Color("8fa39a"))
	for k in 5:
		var arm := Node3D.new()
		arm.rotation.z = TAU * float(k) / 5.0
		blades.add_child(arm)
		ModelKit.part(arm, ModelKit.box(Vector3(0.3, r * 0.9, 0.04)), blade, Vector3(0.05, r * 0.5, 0), Vector3(0, 0.35, 0.2))
	ModelKit.part(intact, ModelKit.cyl(0.18, 0.18, 0.12), bezel, Vector3(0, 0, 0.04), Vector3(PI / 2, 0, 0))
	for k in 5:
		ModelKit.part(intact, ModelKit.box(Vector3(r * 2.0, 0.03, 0.03)), bezel, Vector3(0, -r + (float(k) + 0.5) * r * 0.4, 0.09))
	_fans[id] = blades
	var broken := Node3D.new()
	broken.position = Vector3(0, y, 0)
	broken.visible = false
	node.add_child(broken)
	ModelKit.part(broken, ModelKit.box(Vector3(col_w * FILL, ROW_H, 0.08)), ModelKit.mat(Color("0d0f0f")), Vector3(0, 0, -0.08))
	ModelKit.part(broken, ModelKit.torus(r, r + 0.12), ModelKit.mat(Color("3b2d1e")), Vector3(0.1, -0.15, 0.02),
		Vector3(PI / 2, 0.2, 0.3))
	for k in 3:
		ModelKit.part(broken, ModelKit.box(Vector3(0.3, r * 0.8, 0.04)), ModelKit.mat(Color("4a4f4c")),
			Vector3(-0.3 + k * 0.3, -r * 0.4, 0.1), Vector3(0.6, 0.3 * k, 1.1 + k * 0.6))
	_parts[id] = [intact, broken]


## The side screens as Parts: nothing of their own to swap (their screens
## crack and go to static on the canvas), but listed so set_parts() knows them.
func _side_screens() -> void:
	_parts["screen_l"] = [null, null]
	_parts["screen_r"] = [null, null]


## Its antenna: a lattice mast past the wall's right end with a dish and a
## blinking red light; broken, a snapped stub with its top lying on the floor.
func _antenna(gold: StandardMaterial3D, stone: StandardMaterial3D, lacquer: StandardMaterial3D) -> void:
	var a := AiBoss.antenna_point()
	var base := Node3D.new()
	base.position = Vector3(a.x, 0, a.y)
	add_child(base)
	ModelKit.part(base, ModelKit.cyl(Rules.AI_ANTENNA_RADIUS, Rules.AI_ANTENNA_RADIUS + 0.1, 0.6), stone, Vector3(0, 0.3, 0))
	var steel := ModelKit.metal(Color("9aa3a0"))
	var intact := Node3D.new()
	base.add_child(intact)
	var h := 10.5
	for k in 3:
		var ang := TAU * float(k) / 3.0
		var foot := Vector3(cos(ang), 0, sin(ang)) * 0.45
		ModelKit.limb(intact, steel, foot + Vector3(0, 0.6, 0), Vector3(0, h, 0) + foot * 0.15, 0.05)
	for q in 8:
		var y := 0.9 + float(q) * (h - 1.5) / 8.0
		var w := lerpf(0.45, 0.08, y / h)
		ModelKit.part(intact, ModelKit.torus(w, w + 0.04), steel, Vector3(0, y, 0))
	ModelKit.part(intact, ModelKit.cyl(0.0, 0.9, 0.5), gold, Vector3(0.3, h - 1.4, 0.3), Vector3(PI * 0.35, -0.6, 0))
	ModelKit.part(intact, ModelKit.box(Vector3(0.12, 1.6, 0.12)), lacquer, Vector3(0, h + 0.6, 0))
	_antenna_light = StandardMaterial3D.new()
	_antenna_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_antenna_light.albedo_color = Color(1.0, 0.2, 0.15)
	ModelKit.part(intact, ModelKit.sphere(0.2), _antenna_light, Vector3(0, h + 1.45, 0))
	var broken := Node3D.new()
	broken.visible = false
	base.add_child(broken)
	for k in 3:
		var ang := TAU * float(k) / 3.0
		var foot := Vector3(cos(ang), 0, sin(ang)) * 0.45
		ModelKit.limb(broken, steel, foot + Vector3(0, 0.6, 0), foot * 0.6 + Vector3(0, 3.2 + k * 0.4, 0), 0.05)
	var fallen := Node3D.new()
	fallen.position = Vector3(1.5, 0.2, 1.6)
	fallen.rotation = Vector3(0, 0.7, PI * 0.47)
	broken.add_child(fallen)
	for k in 3:
		var ang := TAU * float(k) / 3.0
		var foot := Vector3(cos(ang), 0, sin(ang)) * 0.3
		ModelKit.limb(fallen, steel, foot, Vector3(0, 6.0, 0) + foot * 0.2, 0.05)
	ModelKit.part(fallen, ModelKit.cyl(0.0, 0.9, 0.5), ModelKit.mat(Color("6b5530")), Vector3(0.3, 5.0, 0.3), Vector3(1.4, 0, 0.4))
	_parts["antenna"] = [intact, broken]


# --- Driving it -----------------------------------------------------------------

func set_mood(mood: String) -> void:
	screen.mood = mood


func set_prompt(text: String, shown_chars: int) -> void:
	screen.prompt = text
	screen.shown = shown_chars


func set_version(v: int) -> void:
	screen.version = v


func set_progress(k: float) -> void:
	screen.progress = clampf(k, 0.0, 1.0)


func set_countdown(seconds: float) -> void:
	screen.countdown = seconds


## Defeated: seconds into its shutdown and its last words (-1: not Defeated).
func set_shutdown(seconds: float, words: String) -> void:
	screen.shutdown = seconds
	screen.last_words = words


## 0 calm .. 1 red hot (its light strips).
func set_heat(k: float) -> void:
	_heat = clampf(k, 0.0, 1.0)


## Its Parts' health (0..1, Rules.AI_PARTS order): cracks as they are hurt,
## the broken model once at 0.
func set_parts(hp: PackedFloat32Array) -> void:
	_part_hp = hp
	if screen.cols.size() != Rules.AI_SCREEN_COLS:
		screen.cols.resize(Rules.AI_SCREEN_COLS)
	for i in mini(hp.size(), Rules.AI_PARTS.size()):
		var part := Rules.AI_PARTS[i]
		var state := 0 if hp[i] > 0.66 else (1 if hp[i] > 0.0 else 2)
		if Rules.AI_PART_COL.has(part) and part.begins_with("screen"):
			screen.cols[int(Rules.AI_PART_COL[part])] = state
		var nodes: Array = _parts.get(part, [null, null])
		if nodes[0] != null:
			(nodes[0] as Node3D).visible = state < 2
		if nodes[1] != null:
			(nodes[1] as Node3D).visible = state == 2


## How hurt a Part is (0 whole .. 1 broken).
func part_damage(part: String) -> float:
	var i := Rules.AI_PARTS.find(part)
	return 1.0 - _part_hp[i] if i >= 0 and i < _part_hp.size() else 0.0


## Where a Part's effects (sparks, smoke) come from, in world space.
static func part_anchor(part: String) -> Vector3:
	if part == "antenna":
		var a := AiBoss.antenna_point()
		return Vector3(a.x, 3.5, a.y)
	var c := int(Rules.AI_PART_COL.get(part, Rules.AI_SCREEN_COLS / 2))
	var y := ROW_Y[1] if part.begins_with("fan") else ROW_Y[0] * 0.5 + ROW_Y[1] * 0.5
	return at(AiBoss.col_angle(c), Rules.AI_SCREENS_RADIUS - 0.3, y)


## Where plug k's cable leaves the wall.
func socket(k: int) -> Vector3:
	if k < _sockets.size():
		return _sockets[k]
	var p: Vector2 = Rules.AI_PLUGS[k]
	var half := AiBoss.half_arc()
	return at(clampf(AiBoss.wall_angle(p), -half + 0.06, half - 0.06), Rules.AI_SCREENS_RADIUS - 0.05, 0.25)


## A flash of the screens and lights when struck.
func flash(k := 1.0) -> void:
	_flash = maxf(_flash, k)


func tick(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	screen.tick(delta)
	var calm := Color("6dffb0")
	var hot := Color("ff4a2a")
	var c := calm.lerp(hot, _heat)
	var dark := screen.mood == "power_out" or screen.shutdown >= 0.0
	for i in _glow_mats.size():
		var on := fmod(_t * 1.3 + float(i) * 0.21, 1.0) < 0.85
		_glow_mats[i].albedo_color = Color(0.05, 0.05, 0.05) if dark else (c if on else c.darkened(0.5)).lerp(Color.WHITE, _flash * 0.6)
	var bright := Color.WHITE.lerp(Color(1.6, 1.6, 1.6), _flash)
	for m in _screen_mats:
		m.albedo_color = bright
	for id: String in _fans:
		var blades := _fans[id] as Node3D
		var dmg := part_damage(id)
		var spin := 0.0 if dark else lerpf(14.0, 4.0, dmg) * (1.0 + _heat)
		if dmg > 0.5 and fmod(_t * 3.0, 1.0) < 0.2:
			spin *= 0.2  # stuttering
		blades.rotation.z += spin * delta
	if _antenna_light != null:
		_antenna_light.albedo_color = Color(1.0, 0.2, 0.15) if fmod(_t, 1.2) < 0.25 and not dark else Color(0.25, 0.05, 0.04)
