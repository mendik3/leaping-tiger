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


# --- Sounds from a prop --------------------------------------------------------

## Sound family name -> Time.get_ticks_msec() it last played from a prop (all
## families share it, so two dummies' clacks in one frame are one clack).
static var _played_at: Dictionary = {}


## Plays a prop's sound as heard from the camera (Rules.GOLF_FU_PROP_SOUND_*):
## from the loudest of `spots` (world positions) on screen, softer toward the
## screen's edge, silent off it, and (gap) never stacked on the same sound
## just played. A one-off sound from an event (a strike, a bat, a Parry)
## passes gap false, so a rhythm clack never swallows it. Returns whether it
## played. With no camera (a headless view build) it plays as before.
func play_at(spots: Array, sound: String, volume_db := 0.0, pitch := 1.0, gap := true) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var gain := 0.0
	if cam != null:
		var size := get_viewport().get_visible_rect().size
		gain = heard_gain(cam.global_transform, cam.fov, size.x / maxf(1.0, size.y), spots)
	if gain == -INF:
		return false
	var family := sound_family(sound)
	var now := Time.get_ticks_msec()
	if gap and _played_at.has(family) and now - int(_played_at[family]) < int(Rules.GOLF_FU_PROP_SOUND_GAP * 1000.0):
		return false
	_played_at[family] = now
	hole_view.call("_play", sound, volume_db + gain, pitch)
	return true


## The gain (dB) of the loudest of `spots` seen by a camera at `eye` with a
## vertical field of view fov_deg and width / height `aspect`: screen_gain
## of where it lands on screen, -INF behind the camera or off screen.
static func heard_gain(eye: Transform3D, fov_deg: float, aspect: float, spots: Array) -> float:
	var gain := -INF
	var half := tan(deg_to_rad(fov_deg) * 0.5)
	for spot: Vector3 in spots:
		var local := eye.affine_inverse() * spot
		if local.z > -0.1:
			continue  # behind the camera
		var depth := -local.z * half
		gain = maxf(gain, screen_gain(Vector2(local.x / (depth * aspect), local.y / depth)))
	return gain


## A prop sound's gain (dB) at a spot on screen, uv its offset from the
## screen's middle in half-sizes (the edges at +-1): 0 in the middle,
## GOLF_FU_PROP_SOUND_EDGE_DB at the edge, twice that at the margin, -INF
## (silent) past it.
static func screen_gain(uv: Vector2) -> float:
	var off := maxf(absf(uv.x), absf(uv.y))
	if off > 1.0 + Rules.GOLF_FU_PROP_SOUND_MARGIN:
		return -INF
	if off <= 1.0:
		return Rules.GOLF_FU_PROP_SOUND_EDGE_DB * off * off
	return Rules.GOLF_FU_PROP_SOUND_EDGE_DB * (1.0 + (off - 1.0) / Rules.GOLF_FU_PROP_SOUND_MARGIN)


## The family a sound belongs to for stacking: its name without a trailing
## _<number> (golf_fu_jong_clack_2 -> golf_fu_jong_clack).
static func sound_family(sound: String) -> String:
	var cut := sound.rfind("_")
	if cut > 0 and sound.substr(cut + 1).is_valid_int():
		return sound.substr(0, cut)
	return sound
