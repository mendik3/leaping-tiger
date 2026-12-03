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
