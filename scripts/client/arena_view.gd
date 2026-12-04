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


## Every frame during a match. hazard holds the latest synced hazard state.
func update_view(_hazard: Hazard, _fight_time: float, arena_radius: float, _delta: float) -> void:
	if _rim_line != null:
		_rim_line.scale = Vector3(arena_radius, 0.4, arena_radius)


## A snapshot event, including the hazard's own events from round_step().
func on_event(_ev: Dictionary) -> void:
	pass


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
