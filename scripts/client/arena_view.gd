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
func build(_top: StandardMaterial3D, _edge: StandardMaterial3D) -> void:
	pass


## Every frame during a match. hazard holds the latest synced hazard state.
func update_view(_hazard: Hazard, _fight_time: float, _arena_radius: float, _delta: float) -> void:
	pass


## A snapshot event, including the hazard's own events from round_step().
func on_event(_ev: Dictionary) -> void:
	pass


## The backdrop's colours for this arena (see Backdrop.DEFAULT_PALETTE for the
## keys). Keys left out keep the default. The dojo's dusk blue is the default.
func backdrop_palette() -> Dictionary:
	return {}


## Themed distant props for this arena, built with bd's helpers into bd.layer,
## which the backdrop frees when the arena changes. Anything above the
## platform (y > 0) must stay Backdrop.CLEAR_RADIUS from the centre.
## The dojo's: two distant training halls on islands, with lit lanterns.
func build_backdrop(bd: Backdrop) -> void:
	var wall := bd.mat(Color("e9ddc3"))
	var wood := bd.mat(Color("6b3b26"))
	var roof := bd.mat(Color("3a3f4a"))
	var lamp := bd.mat(Color("ffcf7a"), Color("ffb347"), 2.5)
	for spot: Vector3 in [Vector3(-38, -15, -30), Vector3(42, -19, -14)]:
		var top := bd.island(spot, 4.2)
		bd.part(top, BoxMesh.new(), wall, Vector3(0, 0.9, 0)).scale = Vector3(4.0, 1.8, 3.0)
		bd.part(top, bd.cyl(0.0, 3.4, 1.6, 4), roof, Vector3(0, 2.6, 0), Vector3(0, PI / 4, 0)).scale = Vector3(1.0, 1.0, 0.8)
		for x: float in [-2.6, 2.6]:
			bd.part(top, bd.cyl(0.08, 0.08, 1.8, 6), wood, Vector3(x, 0.9, 2.2))
			bd.part(top, SphereMesh.new(), lamp, Vector3(x, 1.95, 2.2)).scale = Vector3.ONE * 0.4
