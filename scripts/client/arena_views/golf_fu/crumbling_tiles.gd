extends GolfFuGimmickView
## The dragon's back's look (GolfFuCrumblingTiles): GolfFuProps.dragon_back()
## over each piece's void span (its start at the a side, running along -Z to
## b), its tiles cracking, falling and rising back by CrumblingTilesFx from
## the sim's tile phases; crack, crumble and regrow sounds on its events. A
## swaying back (GolfFuSway) rolls up to SWAY_LOOK_DEG toward the side it
## pushes.

const SWAY_LOOK_DEG := 7.0

## Per piece: [its effect, its first tile in the family's state, its tiles,
## its prop, width, tile length, its resting basis, its sway].
var _backs: Array = []
## Whether the effects are attached (they read global transforms: only once
## the view is in the tree).
var _attached := false


func build() -> void:
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) != key:
			continue
		var a2 := (piece["a"] as Vector2).lerp(piece["b"], float(piece["t0"]))
		var b2 := (piece["a"] as Vector2).lerp(piece["b"], float(piece["t1"]))
		var a3 := Vector3(a2.x, float(piece["h0"]), a2.y)
		var b3 := Vector3(b2.x, float(piece["h1"]), b2.y)
		var tiles := int(piece["tiles"])
		var length := a3.distance_to(b3)
		var back := GolfFuProps.dragon_back(length, float(piece["half"]) * 2.0, length / tiles)
		back.position = a3
		back.basis = Basis.looking_at(b3 - a3, Vector3.UP)
		add_child(back)
		var fx := CrumblingTilesFx.new()
		add_child(fx)
		_backs.append([fx, int(piece["first"]), tiles, back, float(piece["half"]) * 2.0, length / tiles, back.basis,
			piece.get("sway", Vector4.ZERO)])


const _PHASES := {GolfFuCrumblingTiles.Phase.WHOLE: CrumblingTilesFx.WHOLE,
	GolfFuCrumblingTiles.Phase.CRUMBLING: CrumblingTilesFx.CRUMBLING,
	GolfFuCrumblingTiles.Phase.GONE: CrumblingTilesFx.GONE,
	GolfFuCrumblingTiles.Phase.RISING: CrumblingTilesFx.REGROWING}


func update(family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	var tiles := family as GolfFuCrumblingTiles
	if not _attached:
		if not is_inside_tree():
			return
		for entry: Array in _backs:
			(entry[0] as CrumblingTilesFx).attach(entry[3], float(entry[4]), float(entry[5]))
		_attached = true
	for entry: Array in _backs:
		var fx: CrumblingTilesFx = entry[0]
		var sway: Vector4 = entry[7]
		if sway.x > 0.0:
			# (Its -Z runs along the deck, +X is the side the sway pushes.)
			var roll := -GolfFuSway.lean(sway, fight_time) * deg_to_rad(SWAY_LOOK_DEG)
			(entry[3] as Node3D).basis = (entry[6] as Basis) * Basis(Vector3.BACK, roll)
		for k in int(entry[2]):
			var ph: Array = tiles.phase(int(entry[1]) + k, fight_time) if tiles != null else [0, 0.0]
			fx.tile(k, int(_PHASES[int(ph[0])]), float(ph[1]))


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"golf_fu_crumbling_tiles_crack":
			hole_view.call("_play", "golf_fu_tile_crack", -8.0, randf_range(0.92, 1.08))
		"golf_fu_crumbling_tiles_gone":
			hole_view.call("_play", "golf_fu_tile_crumble", -6.0, randf_range(0.92, 1.08))
		"golf_fu_crumbling_tiles_regrow":
			hole_view.call("_play", "golf_fu_tile_regrow", -12.0)
