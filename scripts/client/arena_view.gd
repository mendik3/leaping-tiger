class_name ArenaView
extends Node3D
## How one arena looks (client only). This base class is the plain dojo. Each
## arena with a hazard has a subclass in scripts/client/arena_views/<id>.gd,
## picked up by ArenaView.make().
##
## The platform disc itself belongs to the client, which scales it as sudden
## death crumbles the arena's edges inward. A view only tints its materials and adds its own
## nodes as children of itself, in world units (arena centre = origin, ground
## at y = 0, front of the camera = +z).

const DIR := "res://scripts/client/arena_views/%s.gd"

var _rim_line: MeshInstance3D  ## the dojo's gold rim, scaled with the arena
## The client's sound player, so a view can sound its own props (null in tests).
var sfx: Sfx = null
var _shake_request := 0.0
## Floor art being painted (see _bake_floor_art), until it is baked:
## {"vp": SubViewport, "done": Callable, "frames": int}.
var _bakes: Array[Dictionary] = []


static func make(id: String) -> ArenaView:
	var clean := Rules.clean_arena(id)
	var path := DIR % (Rules.MODE_GOLF_FU if Rules.GOLF_FU_COURSES.has(clean) else clean)
	var v: ArenaView = null
	if ResourceLoader.exists(path):
		v = (load(path) as GDScript).new() as ArenaView
	if v == null:
		v = ArenaView.new()
	v.set_meta("arena_id", clean)
	return v


## Called once after the view is added to the world. top and edge are the
## platform's materials, already reset to the dojo colours; tint them freely.
## The dojo's: a warm wooden floor with a dark lacquered edge and a gold line
## round its rim.
func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("a8805e")
	top.roughness = 0.8
	edge.albedo_color = Color("3a1d16")
	edge.roughness = 0.35
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("d9a441")
	gold.metallic = 0.7
	gold.roughness = 0.35
	var ring := TorusMesh.new()
	ring.inner_radius = 0.94  # the top disc ends at 0.95 of the radius
	ring.outer_radius = 0.965
	ring.rings = 64
	ring.material = gold
	_rim_line = MeshInstance3D.new()
	_rim_line.mesh = ring
	_rim_line.position.y = 0.012
	_rim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim_line.scale = Vector3(Rules.ARENA_RADIUS, 0.4, Rules.ARENA_RADIUS)
	add_child(_rim_line)
	_bake_floor(top)


## Every frame during a match. hazard holds the latest synced hazard state.
func update_view(_hazard: Hazard, _fight_time: float, arena_radius: float, _delta: float) -> void:
	if _rim_line != null:
		_rim_line.scale = Vector3(arena_radius, 0.4, arena_radius)


## A snapshot event, including the hazard's own events from round_step().
## The node the floor rides on, its origin the Arena's centre at floor level
## (a raft's leaning deck): marks laid on the floor, like an Earthquake's
## cracks, go under it so they move with it.
func floor_node() -> Node3D:
	return self


func on_event(_ev: Dictionary) -> void:
	pass


## How hard the camera should shake for this view's own effects since the
## last call (the client takes it every frame).
func take_shake() -> float:
	var s := _shake_request
	_shake_request = 0.0
	return s


func _shake_camera(amount: float) -> void:
	_shake_request = maxf(_shake_request, amount)


func _play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sfx != null:
		sfx.play(sound, volume_db, pitch)


## Paints this arena's floor art into art (FloorArt's helpers, in metres;
## art.base is already filled in). Keep it faint and to one focal motif plus at
## most a quiet border: fighters, shadows, hazards and the edge must read first.
## The dojo's: polished boards with grain, knots, pegs, worn and scuffed where
## feet go, a big brushed 武 ("martial") in the middle, the eight trigrams
## inlaid in a darker band, and a ring of tatami round the edge.
func paint_floor(art: FloorArt) -> void:
	# Boards running front to back, each a slightly different tone, with
	# staggered butt joints, grain that sways round knots, and pegs.
	art.rng.seed = 1201
	var board := 0.6
	var seam := art.ink(Color("4a2c1a"), 0.35)
	var grain := art.ink(Color("6a4228"), 0.2)
	var grain_lite := art.ink(Color("d8b48a"), 0.16)
	var x := -FloorArt.SPAN * 0.5
	while x < FloorArt.SPAN * 0.5:
		var tone := art.ink(Color("8e6644") if art.rng.randf() < 0.5 else Color("bf9670"), art.rng.randf_range(0.15, 0.35))
		art.draw_rect(Rect2(art.px(Vector2(x, -FloorArt.SPAN * 0.5)), Vector2(art.m(board), FloorArt.SIZE)), tone)
		for g in 7:
			var gx := x + 0.05 + (board - 0.1) * (float(g) + art.rng.randf_range(0.0, 0.8)) / 7.0
			art.wavy(Vector2(gx, -9.0), Vector2(gx, 9.0), art.rng.randf_range(0.008, 0.025), art.rng.randf_range(2.0, 6.0),
				0.012, grain if g % 2 == 0 else grain_lite, art.rng.randf() * TAU, 90)
		for k in art.rng.randi_range(0, 2):
			var kc := Vector2(x + art.rng.randf_range(0.15, board - 0.15), art.rng.randf_range(-8.0, 8.0))
			art.knot(kc, 0.05, 0.11, 0.012, art.ink(Color("5a3420"), 0.45))
		art.draw_line(art.px(Vector2(x, -9.0)), art.px(Vector2(x, 9.0)), seam, 2.0)
		var z := -9.0 + art.rng.randf_range(0.0, 3.0)
		while z < 9.0:
			art.draw_line(art.px(Vector2(x, z)), art.px(Vector2(x + board, z)), seam, 2.0)
			# Two dark wooden pegs either side of every butt joint.
			for side: float in [-0.07, 0.07]:
				for across: float in [0.18, 0.42]:
					art.draw_circle(art.px(Vector2(x + across * board / 0.6, z + side)), art.m(0.022), art.ink(Color("3a2012"), 0.5))
			z += art.rng.randf_range(2.5, 4.0)
		x += board
	# Polished where feet go most: the middle and the spawn ring, lighter and
	# smoother; scuffs and skid marks round them.
	art.soft_spot(Vector2.ZERO, 4.2, Color(Color("e8c9a0"), 0.18))
	for i in 8:
		var a := TAU * float(i) / 8.0 + PI / 8.0
		art.soft_spot(Vector2.from_angle(a) * Rules.SPAWN_RADIUS, 1.3, Color(Color("e8c9a0"), 0.14))
	art.rng.seed = 1207
	for i in 70:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 6.3 * sqrt(art.rng.randf())
		var a := art.rng.randf() * TAU
		var l := art.rng.randf_range(0.12, 0.45)
		art.wavy(p, p + Vector2.from_angle(a) * l, l * 0.12, 0.5, art.rng.randf_range(0.01, 0.025),
			Color(Color("3a2214"), art.rng.randf_range(0.05, 0.12)), 0.0, 8)
	var ink := art.ink(Color("2a160e"), 0.3)
	art.glyph("武", Vector2(0.0, 0.1), 5.2, ink)
	# The inlaid band: darker wood between two thin brass lines, with the
	# trigrams set in pale wood.
	art.ring(Vector2.ZERO, 7.35, 1.2, art.ink(Color("4a2a18"), 0.32))
	art.trigram_ring(Vector2.ZERO, 7.35, 1.3, 0.13, art.ink(Color("e8cfa2"), 0.42))
	art.ring(Vector2.ZERO, 6.75, 0.05, art.ink(Color("c99a4a"), 0.5))
	art.ring(Vector2.ZERO, 7.95, 0.05, art.ink(Color("c99a4a"), 0.5))
	# Tatami round the edge: woven straw mats bound in dark cloth (heri).
	var straw := art.ink(Color("b7ae78"), 0.6)
	art.ring(Vector2.ZERO, 8.6, 1.1, straw)
	var weave := art.ink(Color("8c8452"), 0.55)
	for i in 900:
		var a := TAU * float(i) / 900.0
		var d := Vector2.from_angle(a)
		art.draw_line(art.px(d * 8.12), art.px(d * 9.1), weave, 1.0)
	for i in 16:
		var a := TAU * float(i) / 16.0
		var d := Vector2.from_angle(a)
		art.draw_line(art.px(d * 8.05), art.px(d * 9.1), art.ink(Color("2b2a22"), 0.7), art.m(0.05))
	art.ring(Vector2.ZERO, 8.07, 0.09, art.ink(Color("2b2a22"), 0.7))
	art.worn(Color("6e4a30"), 0.16, 2.5, 11)
	art.worn(Color("d4b48c"), 0.12, 1.2, 12)


## Paints paint_floor() over the top material: the top's colour becomes the
## art's floor, laid in world space so the shrinking edge cuts into it.
func _bake_floor(top: StandardMaterial3D) -> void:
	_bake_floor_art(top.albedo_color, _apply_floor_art.bind(top))


func _apply_floor_art(tex: Texture2D, top: StandardMaterial3D) -> void:
	top.albedo_texture = tex
	top.albedo_color = Color.WHITE
	top.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	top.uv1_triplanar = true
	top.uv1_world_triplanar = true
	top.uv1_scale = Vector3.ONE / FloorArt.SPAN
	top.uv1_offset = Vector3(0.5, 0.5, 0.5)


## Paints paint_floor() (or painter(art), if given) over base (transparent:
## the art alone) into a mipmapped texture a couple of frames from now, then
## calls done(texture). Several bakes may run at once.
## Skipped without a real renderer (headless runs, the view-build test).
func _bake_floor_art(base: Color, done: Callable, painter := Callable()) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(FloorArt.SIZE, FloorArt.SIZE)
	vp.disable_3d = true
	vp.transparent_bg = base.a < 1.0
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var art := FloorArt.new()
	art.base = base
	art.view = self
	art.painter = painter
	vp.add_child(art)
	add_child(vp)
	_bakes.append({"vp": vp, "done": done, "frames": 2})
	if not RenderingServer.frame_post_draw.is_connected(_on_floor_drawn):
		RenderingServer.frame_post_draw.connect(_on_floor_drawn)


func _on_floor_drawn() -> void:
	for b: Dictionary in _bakes.duplicate():
		b["frames"] = int(b["frames"]) - 1
		if int(b["frames"]) > 0:
			continue
		_bakes.erase(b)
		var vp := b["vp"] as SubViewport
		var img := vp.get_texture().get_image()
		vp.queue_free()
		if img == null or img.is_empty():
			continue
		img.generate_mipmaps()
		(b["done"] as Callable).call(ImageTexture.create_from_image(img))
	if _bakes.is_empty():
		RenderingServer.frame_post_draw.disconnect(_on_floor_drawn)


func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_floor_drawn):
		RenderingServer.frame_post_draw.disconnect(_on_floor_drawn)


## The backdrop's colours for this arena (see Backdrop.DEFAULT_PALETTE for the
## keys). Keys left out keep the default: the bamboo valley at dawn.
func backdrop_palette() -> Dictionary:
	return {}


## Themed distant props for this arena, built with bd's helpers into bd.layer,
## which the backdrop frees when the arena changes. Anything above the
## platform (y > 0) must stay Backdrop.CLEAR_RADIUS from the centre.
## The dojo has the plain bamboo valley.
func build_backdrop(_bd: Backdrop) -> void:
	pass
