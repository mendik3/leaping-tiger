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
## The floor art being painted (see _bake_floor_art), until it is baked.
var _floor_vp: SubViewport = null
var _floor_done: Callable
var _floor_frames := 0


static func make(id: String) -> ArenaView:
	var path := DIR % Rules.clean_arena(id)
	var v: ArenaView = null
	if ResourceLoader.exists(path):
		v = (load(path) as GDScript).new() as ArenaView
	if v == null:
		v = ArenaView.new()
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
## The dojo's: worn boards with a big brushed 武 ("martial") in the middle and
## the eight trigrams round the edge band.
func paint_floor(art: FloorArt) -> void:
	# Boards running front to back, each a slightly different tone, with
	# staggered butt joints and fine grain.
	art.rng.seed = 1201
	var board := 0.6
	var seam := art.ink(Color("4a2c1a"), 0.35)
	var x := -FloorArt.SPAN * 0.5
	while x < FloorArt.SPAN * 0.5:
		var tone := art.ink(Color("8e6644") if art.rng.randf() < 0.5 else Color("bf9670"), art.rng.randf_range(0.15, 0.35))
		art.draw_rect(Rect2(art.px(Vector2(x, -FloorArt.SPAN * 0.5)), Vector2(art.m(board), FloorArt.SIZE)), tone)
		for g in 3:
			var gx := x + art.rng.randf_range(0.08, board - 0.08)
			art.draw_line(art.px(Vector2(gx, -9.0)), art.px(Vector2(gx + art.rng.randf_range(-0.05, 0.05), 9.0)),
				Color(seam, 0.12), 1.5)
		art.draw_line(art.px(Vector2(x, -9.0)), art.px(Vector2(x, 9.0)), seam, 2.0)
		var z := -9.0 + art.rng.randf_range(0.0, 3.0)
		while z < 9.0:
			art.draw_line(art.px(Vector2(x, z)), art.px(Vector2(x + board, z)), seam, 2.0)
			z += art.rng.randf_range(2.5, 4.0)
		x += board
	var ink := art.ink(Color("2a160e"), 0.3)
	art.glyph("武", Vector2(0.0, 0.1), 5.2, ink)
	art.trigram_ring(Vector2.ZERO, 7.35, 1.3, 0.13, art.ink(Color("3a1d16"), 0.32))
	art.ring(Vector2.ZERO, 6.75, 0.05, art.ink(Color("3a1d16"), 0.22))
	art.ring(Vector2.ZERO, 7.95, 0.05, art.ink(Color("3a1d16"), 0.22))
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


## Paints paint_floor() over base (transparent: the art alone) into a
## mipmapped texture a couple of frames from now, then calls done(texture).
## Skipped without a real renderer (headless runs, the view-build test).
func _bake_floor_art(base: Color, done: Callable) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_floor_vp = SubViewport.new()
	_floor_vp.size = Vector2i(FloorArt.SIZE, FloorArt.SIZE)
	_floor_vp.disable_3d = true
	_floor_vp.transparent_bg = base.a < 1.0
	_floor_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var art := FloorArt.new()
	art.base = base
	art.view = self
	_floor_vp.add_child(art)
	add_child(_floor_vp)
	_floor_done = done
	_floor_frames = 2
	RenderingServer.frame_post_draw.connect(_on_floor_drawn)


func _on_floor_drawn() -> void:
	_floor_frames -= 1
	if _floor_frames > 0:
		return
	RenderingServer.frame_post_draw.disconnect(_on_floor_drawn)
	var img := _floor_vp.get_texture().get_image()
	_floor_vp.queue_free()
	_floor_vp = null
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	_floor_done.call(ImageTexture.create_from_image(img))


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
