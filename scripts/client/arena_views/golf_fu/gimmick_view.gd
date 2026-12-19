class_name GolfFuGimmickView
extends Node3D
## The look of one gimmick family on a Golf-Fu hole (client only; docs/
## golf-fu-engine.md). Found by file name, as the families are: the family
## with data key <key> is drawn by scripts/client/arena_views/golf_fu/
## <key>.gd, extending this, if there is one. The hole's view
## (arena_views/golf_fu.gd) makes one per family on its hole, adds it as a
## child (at the origin: positions are the course's x, z, with heights from
## height()), and calls build() once, update() every frame and on_event()
## for every event. No list to edit: adding a family's look is adding its file.
##
## Look only: nothing here reads or writes the simulation's state except
## through the family instance update() is handed (the client's own copy,
## from the snapshot: GolfFuGimmick.apply_array), and the hole's fixed data.
## The kits for it: ModelKit, GolfFuProps (arena_views/golf_fu_props.gd), the
## *Fx effects in scripts/client/golf_fu_fx/, GolfFuFloorView.build_deck().

const DIR := "res://scripts/client/arena_views/golf_fu/%s.gd"

## The family's data key.
var key := ""
## The hole's resolved data (GolfFu.course: read-only).
var spec: Dictionary = {}
## The hole's view, for its sounds (hole_view.call("_play", name, db, pitch)).
var hole_view: Node3D
## The trim material of the hole's palette, and how low the ravine's water is.
var trim: Material
var water_y := 0.0


## A view for each family on this hole that has one, built and added under
## hole_view, in the families' order.
static func make_all(hole_view_node: Node3D, hole_spec: Dictionary, raw: Dictionary, trim_mat: Material,
		water: float) -> Array[GolfFuGimmickView]:
	var out: Array[GolfFuGimmickView] = []
	for family: GolfFuGimmick in GolfFuGimmicks.families(raw):
		var path := DIR % family.key
		if not ResourceLoader.exists(path):
			continue
		var view := (load(path) as GDScript).new() as GolfFuGimmickView
		view.key = family.key
		view.spec = hole_spec
		view.hole_view = hole_view_node
		view.trim = trim_mat
		view.water_y = water
		view.name = "Gimmick_%s" % family.key
		hole_view_node.add_child(view)
		view.build()
		out.append(view)
	return out


## The floor's height at a spot (x, z), as drawn (the fixed shape).
func height(at: Vector2) -> float:
	return GolfFuFloor.height(null, spec, at)


## Builds the family's look from the hole's data (once).
func build() -> void:
	pass


## Every frame: family is the client's copy of the family's state (null
## before the first snapshot), course the hole's hazard.
func update(_family: GolfFuGimmick, _course: GolfFu, _fight_time: float, _delta: float) -> void:
	pass


## An event from the simulation (sim.events): react to this family's own
## ("golf_fu_<key>_...").
func on_event(_ev: Dictionary) -> void:
	pass
