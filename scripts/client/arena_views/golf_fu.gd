extends "res://scripts/client/arena_views/gong_golf.gd"
## The Golf-Fu holes. The tee, cup, bunkers, bumpers, Risers, Sliders and the
## terrain's shape match the simulation (GolfFu); everything else is dressing:
## a mown fairway along the bots' route, a green round the cup, rail posts,
## and each course's ravine below the edge. Flat courses are built from slabs;
## a course with terrain is one vertex-coloured height-field mesh, and every
## prop, ball and (in client.gd) fighter stands at its height. A winding hole
## (GolfFu.winds) is a ribbon mesh along its path with rock walls down to the
## water and a raised rail all round its outline.

## Per course: rough, fairway, sand, trim, glow (Riser seams, lights).
const PALETTES := {
	"bamboo_bend": [Color("365e3e"), Color("568152"), Color("cdb98a"), Color("58823e"), Color("c8f27a")],
	"lantern_banks": [Color("2f5249"), Color("4f7d6e"), Color("c4a573"), Color("a13d34"), Color("ffb44d")],
	"cloud_stair": [Color("44664f"), Color("6f9a6c"), Color("d9cfa8"), Color("7d7f86"), Color("a8e0ff")],
	"dragon_spine": [Color("3f5a3a"), Color("7a9a4c"), Color("e0c27a"), Color("a8302a"), Color("ffd24a")],
	"waterfall_run": [Color("35584a"), Color("5d8f6a"), Color("d4c08e"), Color("5b6b73"), Color("7fe6ff")],
	"bell_temple": [Color("3d4a45"), Color("6b7d62"), Color("cbb98f"), Color("8a3b2e"), Color("ffc46a")],
	"river_festival": [Color("33574a"), Color("5f9566"), Color("d6be88"), Color("b03a2e"), Color("ffcf5a")],
	# Moonlit winter palace: snowy blue rough, jade felt, rice-white, red lacquer, brazier glow.
	"jade_pavilion": [Color("3c5262"), Color("5f8f80"), Color("ebe6da"), Color("a8302a"), Color("ffc46a")],
	# Festival afternoon at the drum temple: warm olive, sunlit felt, orange haze.
	"thunder_drums": [Color("5b5a36"), Color("88a050"), Color("e2b878"), Color("b3352a"), Color("ff9a3c")],
}
## Which kit of props (bumpers, Risers, Sliders, rail posts) each course uses.
const STYLES := {
	"bamboo_bend": "bamboo", "lantern_banks": "lantern",
	"cloud_stair": "lantern", "dragon_spine": "ember", "waterfall_run": "bamboo", "bell_temple": "lantern",
	"river_festival": "bamboo",
	"jade_pavilion": "lantern", "thunder_drums": "lantern",
}
## The ravine under each course: water or lava, and how bright it glows.
const RAVINES := {
	"bamboo_bend": [Color("2c5a52"), 0.0],
	"lantern_banks": [Color("1b2f45"), 0.0],
	"cloud_stair": [Color("c9d6e2"), 0.25],
	"dragon_spine": [Color("2a2f4a"), 0.0],
	"waterfall_run": [Color("2b6a74"), 0.0],
	"bell_temple": [Color("3a3550"), 0.0],
	"river_festival": [Color("1f4c55"), 0.0],
	"jade_pavilion": [Color("1a2b42"), 0.0],
	"thunder_drums": [Color("5a3a2c"), 0.0],
}
const RAVINE_Y := -2.6
## A winding hole's fairway shader (_ribbon), and each hole's mown look to
## suit its mood (docs/golf-fu-course.md): pattern 0 bands across the path,
## 1 a chequer, 2 waved bands, 3 slanted bands; band: m per band; contrast:
## how much lighter and darker the bands are; grain: fine mottling; specks:
## the share of 0.33 m cells with a fleck of speck_colour (petals, frost, ash).
const FLOOR_SHADER := preload("res://scripts/client/arena_views/golf_fu_floor.gdshader")
const FLOOR_LOOKS := {
	# Misty jade dawn: soft broad bands, gold motes of light.
	"bamboo_bend": {"pattern": 0, "band": 2.4, "contrast": 0.05, "grain": 0.04, "specks": 0.03, "speck_colour": Color("e8d68a")},
	# Lantern-lit palace garden: a neat chequered lawn.
	"lantern_banks": {"pattern": 1, "band": 2.2, "contrast": 0.045, "grain": 0.035},
	# Moonlit winter palace: a wide chequer under frost.
	"jade_pavilion": {"pattern": 1, "band": 2.8, "contrast": 0.04, "grain": 0.03, "specks": 0.12, "speck_colour": Color("e6eef2")},
	# Drum-temple festival: bold bands, red paper confetti.
	"thunder_drums": {"pattern": 0, "band": 2.0, "contrast": 0.07, "grain": 0.045, "specks": 0.04, "speck_colour": Color("d0493a")},
	# Monastery at dusk: wide quiet bands, mossy mottling, cedar needles.
	"bell_temple": {"pattern": 0, "band": 3.0, "contrast": 0.04, "grain": 0.06, "specks": 0.05, "speck_colour": Color("5a4a36")},
	# The festival river: bands that ripple like water.
	"river_festival": {"pattern": 2, "band": 2.2, "contrast": 0.06, "grain": 0.04, "specks": 0.03, "speck_colour": Color("ffcf5a")},
	# Ember twilight: bands dusted with ash.
	"dragon_spine": {"pattern": 0, "band": 2.2, "contrast": 0.06, "grain": 0.05, "specks": 0.1, "speck_colour": Color("4a4040")},
	# Bright mill noon: slanted bands, crisp and fresh.
	"waterfall_run": {"pattern": 3, "band": 2.0, "contrast": 0.07, "grain": 0.035},
	# Golden sunset over the clouds: a soft chequer with blossom petals.
	"cloud_stair": {"pattern": 1, "band": 2.6, "contrast": 0.045, "grain": 0.03, "specks": 0.04, "speck_colour": Color("f2c4cf")},
}
const LOST_WATER := Color("2f6f86")  ## a lost-ball zone's water
const FAIRWAY_WIDTH := 6.4
const GREEN_RADIUS := 3.4
const POST_STEP := 4.0
const GRID := 0.4  ## terrain mesh spacing, metres
const ACROSS := 32  ## a winding hole's ribbon: vertices across, less one
const RIBBON_STEP := 0.25  ## m along the path between a winding hole's ribbon rows
const RAIL_HEIGHT := 0.36
const RAIL_THICK := 0.22
const SLAB := 1.4  ## m: how thick a winding hole's fairway slab is
const PILLAR_STEP := 9.0  ## m along the path between the pillars under it

var _flag: Node3D
## The fixed cup's hole and rim (a moving cup's view hides them with _flag).
var _cup_mark: Node3D
var _hole_skin: Color
var _course := ""
var _style := ""
var _spec: Dictionary = {}
var _hilly := false
var _winding := false
## A winding hole: its path's length, and how far along it the tee and cup are.
var _length := 0.0
var _s_tee := 0.0
var _s_cup := 0.0
## A winding hole: its outline all round (x, z), clockwise from the tee end's
## left, closed (the last point is the first).
var _outline: Array[Vector2] = []
## Per _outline point: whether a rail runs there (not an "open" stretch).
var _outline_railed: Array[bool] = []
var _palette: Array = []
var _gimmick_views: Array[GolfFuGimmickView] = []
var ball_targets: Dictionary = {}
## Per Riser: {"pillar": Node3D, "seam": StandardMaterial3D, "riser": Vector4, "up": bool}.
var _risers: Array[Dictionary] = []
## Per Slider: {"drum": Node3D, "slider": Array, "last": Vector2}.
var _sliders: Array[Dictionary] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	for material in [top, edge]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.0
	_course = String(get_meta("arena_id"))
	_spec = GolfFu.course(_course)
	_style = STYLES.get(_course, "bamboo")
	_winding = GolfFu.winds(_spec)
	_hilly = _winding or _spec.has("slopes") or _spec.has("mounds")
	var spec := _spec
	_palette = PALETTES.get(_course, PALETTES["river_festival"])
	_hole_skin = _palette[0]
	var half := Rules.GOLF_FU_HALF
	var rough := ModelKit.mat(_palette[0])
	var trim := ModelKit.mat(_palette[3])
	var dark := ModelKit.mat(Color("282323"))
	var line := ModelKit.mat(Color("e0d0a1"))
	if _winding:
		_length = GolfFu.path_length(_spec)
		_s_tee = float(GolfFu.path_nearest(_spec, _spec["tee"])[1])
		_s_cup = float(GolfFu.path_nearest(_spec, _spec["cup"])[1])
		_outline = _path_outline()
		_ribbon()
		_walls_and_rails()
		GolfFuFloorView.build_walls(self, _spec, _h)
	elif _hilly:
		_terrain_mesh()
		_terrain_rails(_palette[3])
	else:
		# The slab, with a stone face down into the ravine.
		ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0 + 1.3, 0.72, half.y * 2.0 + 1.3)),
			dark, Vector3(0, -0.39, 0))
		ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0 + 0.9, 2.6, half.y * 2.0 + 0.9)),
			ModelKit.mat(_palette[0].darkened(0.55)), Vector3(0, -2.0, 0))
		ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.14, half.y * 2.0)), rough, Vector3(0, -0.07, 0))
		_fairway(spec)
		for side: float in [-1.0, 1.0]:
			_mark(Vector2(0, side * (half.y - 0.12)), Vector2(half.x * 2.0, 0.058), line)
			_mark(Vector2(side * (half.x - 0.12), 0), Vector2(0.058, half.y * 2.0), line)
			ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.28, 0.17)), trim, Vector3(0, 0.11, side * (half.y + 0.085)))
			ModelKit.part(self, ModelKit.box(Vector3(0.17, 0.28, half.y * 2.0 + 0.34)), trim, Vector3(side * (half.x + 0.085), 0.11, 0))
		for sand: Rect2 in spec["sand"]:
			_bunker(sand, _palette[2])
	_rough_tufts()
	_rail_posts(trim)
	for obstacle: Vector3 in spec["bumpers"]:
		_bumper(obstacle, _style, dark, trim)
	for riser: Vector4 in spec["risers"]:
		_make_riser(riser, dark, trim)
	for slider: Array in spec["sliders"]:
		_make_slider(slider, dark, trim)
	_tee(spec["tee"], line, trim)
	_green(spec["cup"], line, trim, dark)
	_ravine()
	# Each gimmick family's own look (arena_views/golf_fu/<key>.gd).
	_gimmick_views = GolfFuGimmickView.make_all(self, _spec, Rules.golf_fu_hole(_course), trim, _lowest() + RAVINE_Y)


## The ground's drawn height at a spot (0 on a flat course).
func _h(at: Vector2) -> float:
	return GolfFu.terrain_at(_spec, at)


func _lift(at: Vector3) -> Vector3:
	return at + Vector3.UP * _h(Vector2(at.x, at.z))


# --- Ground -----------------------------------------------------------------

## Darker tufts of long grass over the rough (one MultiMesh).
func _rough_tufts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_course)
	var half := Rules.GOLF_FU_HALF - Vector2(0.4, 0.4)
	var tuft := ModelKit.cyl(0.0, 0.16, 0.22)
	tuft.radial_segments = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft
	mm.instance_count = 240
	for i in mm.instance_count:
		var at := _lift(Vector3(rng.randf_range(-half.x, half.x), 0.08, rng.randf_range(-half.y, half.y)))
		if _winding:
			# In the rough strip along the rails.
			var s_at := rng.randf() * _length
			var along: Array = GolfFu.path_at(_spec, s_at)
			var d: Vector2 = along[1]
			var w := GolfFu.width_at(_spec, s_at)
			var side := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(w - 0.75, w - 0.2)
			var spot := (along[0] as Vector2) + Vector2(-d.y, d.x) * side
			at = _lift(Vector3(spot.x, 0.08, spot.y))
		var s := rng.randf_range(0.5, 0.9)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), at))
	var view := MultiMeshInstance3D.new()
	view.multimesh = mm
	view.material_override = ModelKit.mat((_palette[0] as Color).darkened(0.1))
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## The mown fairway from the tee along the bots' route to the green, in
## alternating mowing bands.
func _fairway(spec: Dictionary) -> void:
	var limit := Rules.GOLF_FU_HALF.y - FAIRWAY_WIDTH * 0.5 - 0.35
	var points: Array[Vector2] = [spec["tee"]]
	for waypoint: Vector2 in spec["route"]:
		points.append(Vector2(waypoint.x, clampf(waypoint.y, -limit, limit)))
	points.append(spec["cup"])
	var light := ModelKit.mat((_palette[1] as Color).lightened(0.05))
	var shade := ModelKit.mat((_palette[1] as Color).darkened(0.07))
	var joint := ModelKit.cyl(FAIRWAY_WIDTH * 0.5, FAIRWAY_WIDTH * 0.5, 0.03)
	joint.radial_segments = 40
	var band := 0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var steps := maxi(1, roundi(length / 2.2))
		var angle := -a.angle_to_point(b)
		for k in steps:
			var mid := a.lerp(b, (k + 0.5) / steps)
			ModelKit.part(self, ModelKit.box(Vector3(length / steps + 0.02, 0.03, FAIRWAY_WIDTH)),
				light if band % 2 == 0 else shade, Vector3(mid.x, 0.0, mid.y), Vector3(0, angle, 0))
			band += 1
		if i > 0:
			ModelKit.part(self, joint, shade, Vector3(a.x, -0.002, a.y))


func _tee(tee: Vector2, line: Material, trim: Material) -> void:
	# The widest tee line plus a margin, kept on the course (GolfFu.begin fits
	# the line the same way).
	var span := minf(Rules.GOLF_FU_TEE_SPACING * (Rules.MAX_PLAYERS - 1) + 2.4, 2.0 * Rules.GOLF_FU_HALF.y - 1.0)
	if not _winding:
		var edge := Rules.GOLF_FU_HALF.y - 0.5 - span * 0.5
		tee.y = clampf(tee.y, -edge, edge)
	var deck := ModelKit.mat((_palette[1] as Color).lightened(0.12))
	var lift := Vector3.UP * _h(tee)
	var owner: Node3D = self
	if _winding:
		# Across the path where it leaves the tee, between the rails.
		var ahead := GolfFu.path_at(_spec, _s_tee)[1] as Vector2
		owner = ModelKit.pivot(self, Vector3(tee.x, 0, tee.y) + lift, Vector3(0, -ahead.angle(), 0))
		span = 2.0 * (GolfFu.width_at(_spec, _s_tee) - 0.55)
		lift = Vector3.ZERO
		tee = Vector2.ZERO
	ModelKit.part(owner, ModelKit.box(Vector3(2.6, 0.06, span)), deck, Vector3(tee.x, 0.03, tee.y) + lift)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(owner, ModelKit.box(Vector3(0.06, 0.016, span)), line, Vector3(tee.x + side * 1.3, 0.066, tee.y) + lift)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(tee.x, 0.0, tee.y + side * (span * 0.5 + 0.3)) + lift
		if owner != self:
			ModelKit.part(owner, ModelKit.box(Vector3(0.34, 0.36, 0.34)), trim, at + Vector3.UP * 0.18, Vector3(0, PI / 4.0, 0))
			ModelKit.part(owner, ModelKit.sphere(0.17), line, at + Vector3.UP * 0.45)
			continue
		ModelKit.part(self, ModelKit.box(Vector3(0.34, 0.36, 0.34)), trim, at + Vector3.UP * 0.18, Vector3(0, PI / 4.0, 0))
		ModelKit.part(self, ModelKit.sphere(0.17), line, at + Vector3.UP * 0.45)


func _green(cup: Vector2, line: Material, trim: Material, dark: Material) -> void:
	var at := _lift(Vector3(cup.x, 0.0, cup.y))
	var hole := at + Vector3.UP * 0.02
	if _hilly:
		_green_flag(hole, line, trim, dark)
		return
	var fringe := ModelKit.cyl(GREEN_RADIUS + 0.45, GREEN_RADIUS + 0.45, 0.034)
	fringe.radial_segments = 48
	ModelKit.part(self, fringe, ModelKit.mat((_palette[1] as Color).darkened(0.04)), at + Vector3.UP * 0.004)
	var green := ModelKit.cyl(GREEN_RADIUS, GREEN_RADIUS, 0.04)
	green.radial_segments = 48
	ModelKit.part(self, green, ModelKit.mat((_palette[1] as Color).lightened(0.16)), at + Vector3.UP * 0.008)
	# Faint mowing rings, so the cup reads as the target from far off.
	var ring_mat := ModelKit.mat((_palette[1] as Color).lightened(0.24))
	for r: float in [1.3, 2.3]:
		_circle(r, ring_mat, at + Vector3.UP * 0.03)
	_green_flag(hole, line, trim, dark)


## The cup and its flag (the green itself is drawn by _green or the terrain).
func _green_flag(hole: Vector3, line: Material, trim: Material, dark: Material) -> void:
	_cup_mark = ModelKit.pivot(self, hole)
	ModelKit.part(_cup_mark, ModelKit.cyl(Rules.GOLF_FU_CUP_RADIUS, Rules.GOLF_FU_CUP_RADIUS, 0.043), dark, Vector3.UP * 0.015)
	_circle(Rules.GOLF_FU_CUP_RADIUS + 0.05, line, Vector3.UP * 0.036, _cup_mark)
	_flag = ModelKit.pivot(self, hole)
	ModelKit.part(_flag, ModelKit.cyl(0.031, 0.032, 2.65), line, Vector3(0, 1.31, 0))
	ModelKit.part(_flag, ModelKit.sphere(0.07), ModelKit.metal(Color("d9a441")), Vector3(0, 2.66, 0))
	ModelKit.part(_flag, ModelKit.box(Vector3(0.81, 0.40, 0.055)), trim, Vector3(0.41, 2.38, 0))
	ModelKit.part(_flag, ModelKit.box(Vector3(0.25, 0.40, 0.065)), line, Vector3(0.65, 2.38, 0))


## Posts along the rails, every POST_STEP metres, each course's own cap.
func _rail_posts(trim: Material) -> void:
	var half := Rules.GOLF_FU_HALF
	var spots: Array[Vector3] = []
	var count := int(half.x * 2.0 / POST_STEP)
	if _winding:
		# Along the rail all round, about every POST_STEP metres.
		var run := POST_STEP
		for k in range(1, _outline.size()):
			var a := _outline[k - 1]
			var b := _outline[k]
			run += a.distance_to(b)
			# (Not right beside where a floor piece leaves: its own rails are there.)
			if run >= POST_STEP and _outline_railed[k] and GolfFuFloor.piece_room(_spec, b) < -0.4:
				run = 0.0
				var out := GolfFu.path_nearest(_spec, b)[0] as Vector2
				var spot := b + out.direction_to(b) * RAIL_THICK * 0.5
				spots.append(Vector3(spot.x, 0.0, spot.y))
		count = -1
	for i in count + 1:
		var x := -half.x + i * half.x * 2.0 / count
		for side: float in [-1.0, 1.0]:
			spots.append(Vector3(x, 0.0, side * (half.y + 0.085)))
	for side: float in ([-1.0, 1.0] if not _winding else []):
		for z: float in [-half.y * 0.5, 0.0, half.y * 0.5]:
			spots.append(Vector3(side * (half.x + 0.085), 0.0, z))
	var glow := _glow_mat(_palette[4], 1.2)
	var cap := ModelKit.mat(Color("eee0ab"))
	for i in spots.size():
		var at := _lift(spots[i])
		match _style:
			"bamboo":
				ModelKit.part(self, ModelKit.cyl(0.1, 0.11, 0.62), trim, at + Vector3.UP * 0.31)
				ModelKit.part(self, ModelKit.cyl(0.12, 0.12, 0.05), cap, at + Vector3.UP * 0.5)
			"lantern":
				ModelKit.part(self, ModelKit.box(Vector3(0.18, 0.7, 0.18)), trim, at + Vector3.UP * 0.35)
				if i % 3 == 0:
					ModelKit.part(self, ModelKit.box(Vector3(0.28, 0.3, 0.28)), glow, at + Vector3.UP * 0.86)
					ModelKit.part(self, ModelKit.box(Vector3(0.36, 0.05, 0.36)), trim, at + Vector3.UP * 1.03)
			_:
				var stone := ModelKit.cyl(0.13, 0.19, 0.5)
				stone.radial_segments = 6
				ModelKit.part(self, stone, trim, at + Vector3.UP * 0.25, Vector3(0, i * 0.7, 0))
				if i % 2 == 0:
					ModelKit.part(self, ModelKit.sphere(0.08), glow, at + Vector3.UP * 0.53)


## What lies below the edge: water or lava, with the course's own dressing
## along the far side (the camera looks across from the near side).
func _ravine() -> void:
	var half := Rules.GOLF_FU_HALF
	var middle := Vector2.ZERO
	if _winding:
		var lo := Vector2(INF, INF)
		var hi := -lo
		for p: Vector2 in _outline:
			lo = lo.min(p)
			hi = hi.max(p)
		middle = (lo + hi) * 0.5
		half = (hi - lo) * 0.5
	var look: Array = RAVINES.get(_course, RAVINES["river_festival"])
	var surface: StandardMaterial3D
	if float(look[1]) > 0.0:
		surface = _glow_mat(look[0], float(look[1]))
	else:
		surface = ModelKit.mat(look[0])
		surface.roughness = 0.12
		surface.metallic = 0.25
	var water_y := _lowest() + RAVINE_Y
	if _winding:
		# The water itself is GolfFuScenery's endless surface (build_backdrop).
		_winding_dressing(middle, half, water_y, ModelKit.mat(_palette[3]), _glow_mat(_palette[4], 1.8))
		return
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0 + 16.0, 0.1, half.y * 2.0 + 14.0)), surface,
		Vector3(middle.x, water_y, middle.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_course) + 7
	var trim := ModelKit.mat(_palette[3])
	var glow := _glow_mat(_palette[4], 1.8)
	var x := -half.x - 3.0
	while x < half.x + 3.0:
		var at := Vector3(x + rng.randf_range(-1.0, 1.0), water_y, -half.y - rng.randf_range(2.4, 6.0))
		# Beside a high stretch of course the dressing stands higher too.
		var rise := _h(Vector2(clampf(at.x, -half.x, half.x), -half.y)) - _lowest()
		match _course:
			"bamboo_bend":
				_bamboo_clump(at, rng, trim)
			"lantern_banks":
				_floating_lantern(at + Vector3(0, 0, rng.randf_range(-1.0, 1.0)), glow, trim)
				if rng.randf() < 0.5:
					_floating_lantern(Vector3(at.x + 2.0, water_y, half.y + rng.randf_range(2.5, 5.0)), glow, trim)
			"cloud_stair":
				_pine(at + Vector3.UP * rise, rng)
				if rng.randf() < 0.6:
					_cloud(Vector3(at.x + rng.randf_range(-2, 2), water_y + 1.2, half.y + rng.randf_range(3.0, 6.0)), rng)
			"dragon_spine":
				_dragon_fin(at + Vector3(0, rise * 0.6, 0), x, trim, glow)
			"waterfall_run":
				_mossy_rock(at, rng, trim, rise)
			_:
				_basalt_spire(at, rng, trim, glow)
		x += rng.randf_range(4.0, 6.5)


func _bamboo_clump(at: Vector3, rng: RandomNumberGenerator, trim: Material) -> void:
	var ring := ModelKit.mat(Color("eee0ab"))
	for k in 4:
		var stalk := at + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.7, 0.7))
		var height := rng.randf_range(6.0, 9.5)
		var lean := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.12, 0.02))
		var pole := ModelKit.pivot(self, stalk, lean)
		ModelKit.part(pole, ModelKit.cyl(0.13, 0.17, height), trim, Vector3.UP * height * 0.5)
		for node in int(height / 1.6):
			ModelKit.part(pole, ModelKit.cyl(0.18, 0.18, 0.06), ring, Vector3.UP * (1.2 + node * 1.6))
		ModelKit.part(pole, ModelKit.sphere(0.7), ModelKit.mat(Color("6f9a48")), Vector3.UP * height,
			Vector3.ZERO, Vector3(1.0, 0.45, 1.0))


## The lowest the course's ground gets (0 on a flat course).
func _lowest() -> float:
	var low := INF
	if _winding:
		for p: Vector2 in _outline:
			low = minf(low, _h(p))
		return minf(low, _h(_spec["cup"]))
	var half := Rules.GOLF_FU_HALF
	var x := -half.x
	while x <= half.x:
		var z := -half.y
		while z <= half.y:
			low = minf(low, _h(Vector2(x, z)))
			z += 1.0
		x += 1.0
	return low


func _pine(at: Vector3, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(5.0, 8.0)
	ModelKit.part(self, ModelKit.cyl(0.14, 0.22, height * 0.5), ModelKit.mat(Color("4a3a2c")), at + Vector3.UP * height * 0.25)
	var needles := ModelKit.mat(Color("2f5a46"))
	for tier in 3:
		var r := 1.5 - tier * 0.4
		var cone := ModelKit.cyl(0.05, r, height * 0.35)
		cone.radial_segments = 8
		ModelKit.part(self, cone, needles, at + Vector3.UP * (height * (0.4 + tier * 0.2)))


func _cloud(at: Vector3, rng: RandomNumberGenerator) -> void:
	var puff := _glow_mat(Color("eef3f8"), 0.25)
	for k in 4:
		ModelKit.part(self, ModelKit.sphere(rng.randf_range(0.9, 1.5)), puff,
			at + Vector3(k * 1.1 - 1.6, rng.randf_range(-0.2, 0.3), rng.randf_range(-0.4, 0.4)), Vector3.ZERO,
			Vector3(1.3, 0.55, 1.0))


## One of the dragon's spinal fins, rising out of the sea in a long wave.
func _dragon_fin(at: Vector3, x: float, trim: Material, glow: Material) -> void:
	var height := 4.0 + 2.0 * sin(x * 0.18)
	var fin := ModelKit.cyl(0.0, 1.3, height)
	fin.radial_segments = 3
	ModelKit.part(self, fin, trim, at + Vector3.UP * height * 0.5, Vector3(0, 0, -0.25), Vector3(1.0, 1.0, 0.35))
	ModelKit.part(self, ModelKit.sphere(0.22), glow, at + Vector3(height * 0.12, height * 0.97, 0))


## A mossy boulder with a little waterfall off its lip.
func _mossy_rock(at: Vector3, rng: RandomNumberGenerator, trim: Material, rise: float) -> void:
	var r := rng.randf_range(1.2, 2.0)
	var top := at + Vector3.UP * maxf(1.0, rise + rng.randf_range(-0.5, 0.8))
	var rock := ModelKit.cyl(r * 0.8, r * 1.2, top.y - at.y + 0.5)
	rock.radial_segments = 7
	ModelKit.part(self, rock, trim, (at + top) * 0.5, Vector3(0, rng.randf() * TAU, 0))
	ModelKit.part(self, ModelKit.sphere(r * 0.9), ModelKit.mat(Color("4f7a3e")), top + Vector3.UP * 0.2, Vector3.ZERO,
		Vector3(1.0, 0.35, 1.0))
	var water := _glow_mat(Color("bdf2ff"), 0.4)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color.a = 0.7
	var fall := top.y - at.y
	ModelKit.part(self, ModelKit.box(Vector3(0.7, fall, 0.08)), water, Vector3(top.x, at.y + fall * 0.5, top.z + r * 0.95))


func _floating_lantern(at: Vector3, glow: Material, trim: Material) -> void:
	var lantern := ModelKit.pivot(self, at + Vector3.UP * 0.1)
	ModelKit.part(lantern, ModelKit.cyl(0.42, 0.42, 0.08), trim, Vector3.ZERO)
	ModelKit.part(lantern, ModelKit.sphere(0.36), glow, Vector3.UP * 0.4, Vector3.ZERO, Vector3(1, 1.2, 1))
	ModelKit.part(lantern, ModelKit.cyl(0.16, 0.16, 0.07), trim, Vector3.UP * 0.82)


func _basalt_spire(at: Vector3, rng: RandomNumberGenerator, trim: Material, glow: Material) -> void:
	var height := rng.randf_range(4.0, 6.0)
	var spire := ModelKit.cyl(0.35, 1.1, height)
	spire.radial_segments = 6
	ModelKit.part(self, spire, trim, at + Vector3.UP * height * 0.5, Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, 0))
	ModelKit.part(self, ModelKit.sphere(0.9), glow, at + Vector3.UP * 0.1, Vector3.ZERO, Vector3(1.6, 0.25, 1.6))


# --- Terrain ----------------------------------------------------------------

## The whole course ground as one height-field mesh, coloured per vertex:
## rough, mown fairway bands, sand, the tee and the green, with a faint
## contour line every metre of height so the slopes read from above.
func _terrain_mesh() -> void:
	var half := Rules.GOLF_FU_HALF
	var nx := int(half.x * 2.0 / GRID) + 1
	var nz := int(half.y * 2.0 / GRID) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := _fairway_path()
	for i in nx:
		for j in nz:
			var at := Vector2(-half.x + half.x * 2.0 * i / (nx - 1), -half.y + half.y * 2.0 * j / (nz - 1))
			st.set_color(_ground_colour(at, path))
			st.add_vertex(Vector3(at.x, _h(at), at.y))
	for i in nx - 1:
		for j in nz - 1:
			var k := i * nz + j
			st.add_index(k)
			st.add_index(k + nz)
			st.add_index(k + 1)
			st.add_index(k + 1)
			st.add_index(k + nz)
			st.add_index(k + nz + 1)
	st.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	var m := ModelKit.mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	ground.material_override = m
	add_child(ground)
	# The cliff faces down to the ravine, all round.
	var low := _lowest() + RAVINE_Y - 0.5
	var face := SurfaceTool.new()
	face.begin(Mesh.PRIMITIVE_TRIANGLES)
	face.set_color((_palette[0] as Color).darkened(0.55))
	var corners: Array[Vector2] = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
		Vector2(-half.x, half.y), Vector2(-half.x, -half.y)]
	for c in 4:
		var a := corners[c]
		var b := corners[c + 1]
		var steps := ceili(a.distance_to(b) / GRID)
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			var q := a.lerp(b, float(k + 1) / steps)
			var p_top := Vector3(p.x, _h(p) - 0.02, p.y)
			var q_top := Vector3(q.x, _h(q) - 0.02, q.y)
			var p_low := Vector3(p.x, low, p.y)
			var q_low := Vector3(q.x, low, q.y)
			for v: Vector3 in [p_top, q_top, q_low, p_top, q_low, p_low]:
				face.add_vertex(v)
	face.generate_normals()
	var cliff := MeshInstance3D.new()
	cliff.mesh = face.commit()
	var cm := ModelKit.mat(Color.WHITE)
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cliff.material_override = cm
	add_child(cliff)


## The bots' route from tee to cup, kept a fairway's half-width off the rails.
func _fairway_path() -> Array[Vector2]:
	var limit := Rules.GOLF_FU_HALF.y - FAIRWAY_WIDTH * 0.5 - 0.35
	var points: Array[Vector2] = [_spec["tee"]]
	for waypoint: Vector2 in _spec["route"]:
		points.append(Vector2(waypoint.x, clampf(waypoint.y, -limit, limit)))
	points.append(_spec["cup"])
	return points


func _ground_colour(at: Vector2, path: Array[Vector2]) -> Color:
	var rough: Color = _palette[0]
	var mown: Color = _palette[1]
	# A little mottling, so the rough is not one flat colour.
	var c := rough.lightened(0.04 * sin(at.x * 1.7 + at.y * 2.3) * sin(at.x * 0.6 - at.y * 1.1))
	var near := INF
	for k in path.size() - 1:
		near = minf(near, Geometry2D.get_closest_point_to_segment(at, path[k], path[k + 1]).distance_to(at))
	if near < FAIRWAY_WIDTH * 0.5:
		c = mown.lightened(0.05) if int(floor((at.x + 100.0) / 2.2)) % 2 == 0 else mown.darkened(0.07)
	var cup: Vector2 = _spec["cup"]
	var d := at.distance_to(cup)
	if d < GREEN_RADIUS + 0.45:
		c = mown.darkened(0.04)
	if d < GREEN_RADIUS:
		c = mown.lightened(0.16)
		if absf(d - 1.3) < 0.12 or absf(d - 2.3) < 0.12:
			c = mown.lightened(0.24)
	var tee: Vector2 = _spec["tee"]
	if absf(at.x - tee.x) < 1.5 and absf(at.y - tee.y) < Rules.GOLF_FU_TEE_SPACING * 1.5 + 1.5:
		c = mown.lightened(0.08)
	for sand: Rect2 in _spec["sand"]:
		if sand.grow(0.15).has_point(at):
			c = (_palette[2] as Color).darkened(0.3)
		if sand.has_point(at):
			c = _palette[2]
			if int(floor((at.y + 100.0) / 0.5)) % 2 == 0:
				c = c.darkened(0.08)
	# Contours every metre of height.
	if (_spec.has("slopes") or _spec.has("mounds")) and fposmod(_h(at), 1.0) < 0.07:
		c = c.lightened(0.12)
	var half := Rules.GOLF_FU_HALF
	if absf(at.x) > half.x - 0.2 or absf(at.y) > half.y - 0.2:
		c = Color("e0d0a1")
	return c


## The low rails along the edges, following the ground.
func _terrain_rails(colour: Color) -> void:
	var half := Rules.GOLF_FU_HALF
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(colour)
	var corners: Array[Vector2] = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
		Vector2(-half.x, half.y), Vector2(-half.x, -half.y)]
	for c in 4:
		var a := corners[c]
		var b := corners[c + 1]
		var out := Vector2(-(b - a).normalized().y, (b - a).normalized().x) * -0.17
		var steps := ceili(a.distance_to(b) / GRID)
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			var q := a.lerp(b, float(k + 1) / steps)
			for side: Vector2 in [Vector2.ZERO, out]:
				var p0 := Vector3(p.x + side.x, _h(p) - 0.03, p.y + side.y)
				var q0 := Vector3(q.x + side.x, _h(q) - 0.03, q.y + side.y)
				var p1 := p0 + Vector3.UP * 0.31
				var q1 := q0 + Vector3.UP * 0.31
				for v: Vector3 in [p0, q0, q1, p0, q1, p1]:
					st.add_vertex(v)
			var pt := Vector3(p.x, _h(p) + 0.28, p.y)
			var qt := Vector3(q.x, _h(q) + 0.28, q.y)
			var po := pt + Vector3(out.x, 0, out.y)
			var qo := qt + Vector3(out.x, 0, out.y)
			for v: Vector3 in [pt, qt, qo, pt, qo, po]:
				st.add_vertex(v)
	st.generate_normals()
	var rails := MeshInstance3D.new()
	rails.mesh = st.commit()
	var m := ModelKit.mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	rails.material_override = m
	add_child(rails)


# --- Winding holes ----------------------------------------------------------

## The fairway's outline all round (GolfFu.winds): the left edge from tee
## end to cup end, round the cup end's half circle, back along the right
## edge and round the tee end. Closed: it ends where it starts.
func _path_outline() -> Array[Vector2]:
	var out: Array[Vector2] = []
	_outline_railed.clear()
	var rows := ceili(_length / GRID)
	for i in rows + 1:
		var s := _length * i / rows
		var along: Array = GolfFu.path_at(_spec, s)
		var d: Vector2 = along[1]
		out.append((along[0] as Vector2) + Vector2(-d.y, d.x) * GolfFu.width_at(_spec, s))
		_outline_railed.append(GolfFu.railed(_spec, s, 1.0) and GolfFuFloor.piece_room(_spec, out.back()) < 0.0)
	_cap(out, _length, -1.0)
	for i in range(rows, -1, -1):
		var s := _length * i / rows
		var along: Array = GolfFu.path_at(_spec, s)
		var d: Vector2 = along[1]
		out.append((along[0] as Vector2) - Vector2(-d.y, d.x) * GolfFu.width_at(_spec, s))
		_outline_railed.append(GolfFu.railed(_spec, s, -1.0) and GolfFuFloor.piece_room(_spec, out.back()) < 0.0)
	_cap(out, 0.0, -1.0)
	out.append(out[0])
	_outline_railed.append(_outline_railed[0])
	return out


## A half circle of the outline round the path's end at s, turning from the
## left edge (or the right, at the tee end) through the end itself.
func _cap(out: Array[Vector2], s: float, turn: float) -> void:
	var along: Array = GolfFu.path_at(_spec, s)
	var d: Vector2 = along[1]
	var from := Vector2(-d.y, d.x) if s > 0.0 else -Vector2(-d.y, d.x)
	var railed := GolfFu.railed(_spec, s, 1.0) and GolfFu.railed(_spec, s, -1.0)
	for k in range(1, 16):
		out.append((along[0] as Vector2) + from.rotated(turn * PI * k / 16.0) * GolfFu.width_at(_spec, s))
		_outline_railed.append(railed)


## The fairway itself: a ribbon along the path (rows along, ACROSS columns
## across) and a half disc at each end, at the ground's height, drawn by
## golf_fu_floor.gdshader per pixel (so its edges stay crisp at any distance)
## from what each vertex carries: UV (s along, across), UV2 (room inside
## the edge, slope), CUSTOM0 (bunker and lost-water distance, rail on each side).
func _ribbon() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var rows := ceili(_length / RIBBON_STEP)
	var base := 0
	for i in rows + 1:
		var s := _length * i / rows
		var along: Array = GolfFu.path_at(_spec, s)
		var d: Vector2 = along[1]
		var w := GolfFu.width_at(_spec, s)
		var left := (along[0] as Vector2) - Vector2(-d.y, d.x) * w
		var right := (along[0] as Vector2) + Vector2(-d.y, d.x) * w
		var rails := Vector2(_rail_drawn(s, -1.0, left), _rail_drawn(s, 1.0, right))
		var slope := _slope(along[0], d)
		for j in ACROSS + 1:
			var off := lerpf(-w, w, float(j) / ACROSS)
			var at := (along[0] as Vector2) + Vector2(-d.y, d.x) * off
			_floor_vertex(st, at, Vector2(s, off), w - absf(off), slope, rails)
	_grid_indices(st, base, rows + 1, ACROSS + 1)
	base += (rows + 1) * (ACROSS + 1)
	# The two round ends, as polar grids (rings out from the end, angle round).
	for s: float in [0.0, _length]:
		var along: Array = GolfFu.path_at(_spec, s)
		var d: Vector2 = along[1]
		var start := Vector2(-d.y, d.x).angle() + (PI if s > 0.0 else 0.0)
		var w := GolfFu.width_at(_spec, s)
		var railed := float(GolfFu.railed(_spec, s, 1.0) and GolfFu.railed(_spec, s, -1.0))
		var slope := _slope(along[0], d)
		var rings := 16
		var spokes := 40
		for i in rings + 1:
			var r := w * i / rings
			for j in spokes + 1:
				var at := (along[0] as Vector2) + Vector2.from_angle(start + PI * j / spokes) * r
				# s and across carry on past the end (the mown pattern
				# continues); the room inside the edge is round the end.
				var rel := at - (along[0] as Vector2)
				_floor_vertex(st, at, Vector2(s + rel.dot(d), rel.dot(Vector2(-d.y, d.x))), w - r, slope,
					Vector2(railed, railed))
		_grid_indices(st, base, rings + 1, spokes + 1)
		base += (rings + 1) * (spokes + 1)
	st.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = _floor_material()
	add_child(ground)


## One fairway vertex: where it is, (s, across), how far inside the edge,
## the slope along, and whether each side's rail is drawn (1) or not (0).
func _floor_vertex(st: SurfaceTool, at: Vector2, path: Vector2, room: float, slope: float, rails: Vector2) -> void:
	var pc := path if path.x >= 0.0 and path.x <= _length else GolfFu.path_coords(_spec, at)
	st.set_uv(path)
	st.set_uv2(Vector2(room, slope))
	st.set_custom(0, Color(_sand_room(at, pc), _lost_room(at, pc), rails.x, rails.y))
	st.add_vertex(Vector3(at.x, _h(at), at.y))


## Whether the rail along this side is drawn at s (not an "open" stretch, nor
## where a floor piece leaves the band): as _path_outline has it.
func _rail_drawn(s: float, side: float, edge: Vector2) -> float:
	return float(GolfFu.railed(_spec, s, side) and GolfFuFloor.piece_room(_spec, edge) < 0.0)


## How steeply the ground climbs along the path here (m per m).
func _slope(at: Vector2, d: Vector2) -> float:
	return absf(_h(at + d * 0.3) - _h(at - d * 0.3)) / 0.6


## How far inside a rectangle a point is (m; below 0 outside).
static func _rect_room(rect: Rect2, p: Vector2) -> float:
	return minf(minf(p.x - rect.position.x, rect.end.x - p.x), minf(p.y - rect.position.y, rect.end.y - p.y))


## How far inside a bunker this spot is (m; below 0 outside), as
## GolfFu.in_sand has them: plain rectangles and patches along the path (pc:
## the spot's (s, across)).
func _sand_room(at: Vector2, pc: Vector2) -> float:
	var best := -10.0
	for sand: Rect2 in _spec["sand"]:
		best = maxf(best, _rect_room(sand, at))
	for patch: Rect2 in _spec.get("path_sand", []):
		best = maxf(best, _rect_room(patch, pc))
	return best


## How far inside a lost-ball zone's rectangle this spot is (m; below 0
## outside). Its circles are the shader's (lost_circles), exact per pixel.
func _lost_room(at: Vector2, pc: Vector2) -> float:
	var best := -10.0
	for zone: Variant in _spec["lost"]:
		if zone is Rect2:
			best = maxf(best, _rect_room(zone as Rect2, at))
	for patch: Rect2 in _spec.get("path_lost", []):
		best = maxf(best, _rect_room(patch, pc))
	return best


## The fairway's material: this hole's palette and look (FLOOR_LOOKS).
func _floor_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLOOR_SHADER
	var look: Dictionary = FLOOR_LOOKS.get(_course, {})
	m.set_shader_parameter("rough_colour", _palette[0])
	m.set_shader_parameter("mown_colour", _palette[1])
	m.set_shader_parameter("sand_colour", _palette[2])
	m.set_shader_parameter("water_colour", LOST_WATER)
	m.set_shader_parameter("line_colour", Color("e0d0a1"))
	m.set_shader_parameter("speck_colour", look.get("speck_colour", Color.WHITE))
	m.set_shader_parameter("cup", _spec["cup"])
	m.set_shader_parameter("green_radius", GREEN_RADIUS)
	m.set_shader_parameter("tee_s", _s_tee)
	m.set_shader_parameter("pattern", int(look.get("pattern", 0)))
	m.set_shader_parameter("band", float(look.get("band", 2.2)))
	m.set_shader_parameter("contrast", float(look.get("contrast", 0.05)))
	m.set_shader_parameter("grain", float(look.get("grain", 0.04)))
	m.set_shader_parameter("specks", float(look.get("specks", 0.0)))
	var circles := PackedVector3Array()
	for zone: Variant in _spec["lost"]:
		if zone is Vector3 and circles.size() < 8:
			circles.append(zone as Vector3)
	m.set_shader_parameter("lost_count", circles.size())
	circles.resize(8)
	m.set_shader_parameter("lost_circles", circles)
	return m


## Two triangles a cell over a grid of vertices from `base`, `rows` by
## `cols`, rows first (facing up when rows run along and columns to the left).
func _grid_indices(st: SurfaceTool, base: int, rows: int, cols: int) -> void:
	for i in rows - 1:
		for j in cols - 1:
			var k := base + i * cols + j
			for v: int in [k, k + cols, k + 1, k + 1, k + cols, k + cols + 1]:
				st.add_index(v)


## The fairway's slab: rock edges SLAB m thick all round, under them stone
## pillars down into the water every PILLAR_STEP m along the path (so the void
## between the legs stays open), and the raised rail along the edge on top.
func _walls_and_rails() -> void:
	var water := _lowest() + RAVINE_Y
	var top_rock := (_palette[0] as Color).darkened(0.35)
	var deep_rock := (_palette[0] as Color).darkened(0.7).lerp(Color("4a4440"), 0.5)
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail := SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face: Color = _palette[3]
	var cap := (_palette[3] as Color).lightened(0.35)
	for k in range(1, _outline.size()):
		var p := _outline[k - 1]
		var q := _outline[k]
		var po := (GolfFu.path_nearest(_spec, p)[0] as Vector2).direction_to(p) * RAIL_THICK
		var qo := (GolfFu.path_nearest(_spec, q)[0] as Vector2).direction_to(q) * RAIL_THICK
		var hp := _h(p)
		var hq := _h(q)
		# The wall, a little out under the rail, banded darker as it goes down.
		var pw := p + po
		var qw := q + qo
		var bands: Array = [[hp - 0.03, hq - 0.03, top_rock], [hp - SLAB * 0.45, hq - SLAB * 0.45, top_rock.lerp(deep_rock, 0.5)],
			[hp - SLAB, hq - SLAB, deep_rock]]
		for b in 2:
			var upper: Array = bands[b]
			var lower: Array = bands[b + 1]
			var a0 := Vector3(pw.x, float(upper[0]), pw.y)
			var b0 := Vector3(qw.x, float(upper[1]), qw.y)
			var a1 := Vector3(pw.x, float(lower[0]), pw.y)
			var b1 := Vector3(qw.x, float(lower[1]), qw.y)
			for v: Array in [[a0, upper[2]], [b0, upper[2]], [b1, lower[2]], [a0, upper[2]], [b1, lower[2]], [a1, lower[2]]]:
				walls.set_color(v[1])
				walls.add_vertex(v[0])
		# The rail: its inner face at the fairway's edge, its outer face, its top.
		var p_in := Vector3(p.x, hp - 0.04, p.y)
		var q_in := Vector3(q.x, hq - 0.04, q.y)
		var p_out := p_in + Vector3(po.x, 0, po.y)
		var q_out := q_in + Vector3(qo.x, 0, qo.y)
		var up := Vector3.UP * (RAIL_HEIGHT + 0.04)
		if not (_outline_railed[k - 1] and _outline_railed[k]):
			continue  # a rail-less stretch ("open"): the slab's edge alone
		for quad: Array in [[p_in, q_in, face], [q_out, p_out, face]]:
			var a: Vector3 = quad[0]
			var b: Vector3 = quad[1]
			for v: Vector3 in [a, b, b + up, a, b + up, a + up]:
				rail.set_color(quad[2])
				rail.add_vertex(v)
		for v: Vector3 in [p_in + up, q_in + up, q_out + up, p_in + up, q_out + up, p_out + up]:
			rail.set_color(cap)
			rail.add_vertex(v)
	# The slab's underside, a little in from its edges, for a camera low enough to see it.
	var under := SurfaceTool.new()
	under.begin(Mesh.PRIMITIVE_TRIANGLES)
	under.set_color(deep_rock.darkened(0.3))
	var rows := ceili(_length / GRID)
	for i in rows:
		var a: Array = GolfFu.path_at(_spec, _length * i / rows)
		var b: Array = GolfFu.path_at(_spec, _length * (i + 1) / rows)
		var w := maxf(GolfFu.width_at(_spec, _length * i / rows), GolfFu.width_at(_spec, _length * (i + 1) / rows)) * 0.98 + RAIL_THICK
		var na := Vector2(-(a[1] as Vector2).y, (a[1] as Vector2).x) * w
		var nb := Vector2(-(b[1] as Vector2).y, (b[1] as Vector2).x) * w
		var pa: Vector2 = a[0]
		var pb: Vector2 = b[0]
		var corners: Array[Vector3] = []
		for spot: Vector2 in [pa - na, pb - nb, pb + nb, pa + na]:
			corners.append(Vector3(spot.x, _h(spot) - SLAB, spot.y))
		for v: int in [0, 1, 2, 0, 2, 3]:
			under.add_vertex(corners[v])
	var pillar := ModelKit.mat((_palette[0] as Color).darkened(0.6).lerp(Color("4a4440"), 0.5))
	var s := PILLAR_STEP * 0.5
	while s < _length:
		var at: Vector2 = GolfFu.path_at(_spec, s)[0]
		var top := _h(at) - SLAB + 0.1
		var column := ModelKit.cyl(0.9, 1.25, top - water + 0.4)
		column.radial_segments = 8
		ModelKit.part(self, column, pillar, Vector3(at.x, (top + water - 0.4) * 0.5, at.y), Vector3(0, s, 0))
		s += PILLAR_STEP
	for st: SurfaceTool in [walls, rail, under]:
		st.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.mesh = st.commit()
		var m := ModelKit.mat(Color.WHITE)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material_override = m
		add_child(mesh)


## Scenery round a winding hole: each hole's own along the far side, and its
## centrepiece in the void its path winds round.
func _winding_dressing(middle: Vector2, half: Vector2, water_y: float, trim: Material, glow: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_course) + 7
	var x := middle.x - half.x - 3.0
	while x < middle.x + half.x + 3.0:
		var at := Vector3(x + rng.randf_range(-1.0, 1.0), water_y, middle.y - half.y - rng.randf_range(2.4, 6.0))
		match _course:
			"jade_pavilion":
				_pine(at + Vector3.UP * 0.6, rng)
				if rng.randf() < 0.5:
					_floating_lantern(Vector3(at.x + 2.0, water_y, middle.y + half.y + rng.randf_range(2.5, 5.0)), glow, trim)
			"thunder_drums":
				_floating_lantern(at, glow, trim)
				_floating_lantern(Vector3(at.x + 2.0, water_y, middle.y + half.y + rng.randf_range(2.5, 5.0)), glow, trim)
			# Each hole's own along its far side (GolfFuScenery's moods), not bamboo everywhere.
			"dragon_spine":
				_basalt_spire(at, rng, trim, glow)
			"cloud_stair":
				_cloud(at + Vector3.UP * 1.2, rng)
				if rng.randf() < 0.4:
					_pine(at + Vector3.UP * 0.6, rng)
			"waterfall_run":
				_mossy_rock(at, rng, trim, 0.0)
				if rng.randf() < 0.5:
					_pine(at + Vector3.UP * 0.6, rng)
			"bell_temple":
				_pine(at + Vector3.UP * 0.6, rng)
				if rng.randf() < 0.4:
					_floating_lantern(Vector3(at.x + 2.0, water_y, middle.y + half.y + rng.randf_range(2.5, 5.0)), glow, trim)
			_:
				_bamboo_clump(at, rng, trim)
				if rng.randf() < 0.6:
					_floating_lantern(Vector3(at.x + 2.0, water_y, middle.y + half.y + rng.randf_range(2.5, 5.0)), glow, trim)
		x += rng.randf_range(4.0, 6.5)
	# Lanterns afloat in the water between the legs, seen through the gaps.
	for k in 10:
		var spot := Vector2(rng.randf_range(middle.x - half.x, middle.x + half.x), rng.randf_range(middle.y - half.y, middle.y + half.y))
		if GolfFu.edge_room(_spec, spot) < -1.5:
			_floating_lantern(Vector3(spot.x, water_y, spot.y), glow, trim)


func _bunker(area: Rect2, color: Color) -> void:
	var sand := ModelKit.mat(color)
	var lip := ModelKit.mat(color.darkened(0.3))
	var center := area.get_center()
	var corner := minf(1.0, minf(area.size.x, area.size.y) * 0.45)
	var inner := area.size - Vector2.ONE * corner * 2.0
	for grow: float in [0.14, 0.0]:
		var m := lip if grow > 0.0 else sand
		var y := 0.012 if grow > 0.0 else 0.02
		var r := corner + grow
		ModelKit.part(self, ModelKit.box(Vector3(inner.x + r * 2.0, 0.023, inner.y)), m, Vector3(center.x, y, center.y))
		ModelKit.part(self, ModelKit.box(Vector3(inner.x, 0.023, inner.y + r * 2.0)), m, Vector3(center.x, y, center.y))
		var rounded := ModelKit.cyl(r, r, 0.023)
		rounded.radial_segments = 20
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				ModelKit.part(self, rounded, m, Vector3(center.x + sx * inner.x * 0.5, y, center.y + sz * inner.y * 0.5))
	var rake := ModelKit.mat(color.darkened(0.13))
	for i in 9:
		var z := area.position.y + (i + 1) * area.size.y / 10.0
		ModelKit.part(self, ModelKit.box(Vector3(area.size.x * 0.7, 0.012, 0.035)), rake, Vector3(center.x, 0.036, z))


func _bumper(o: Vector3, course: String, dark: Material, trim: Material) -> void:
	var center := _lift(Vector3(o.x, 0.0, o.y))
	ModelKit.part(self, ModelKit.cyl(o.z * 0.99, o.z, 0.32), dark, center + Vector3.UP * 0.16)
	if _hilly:  # down into the slope, so no edge hangs in the air
		ModelKit.part(self, ModelKit.cyl(o.z, o.z, 2.0), dark, center + Vector3.DOWN * 1.0)
	_circle(o.z - 0.02, trim, center + Vector3.UP * 0.28)
	var shade := ModelKit.mat(Color("eee0ab"))
	for i in 6:
		var angle := TAU * i / 6.0
		var point := center + Vector3(cos(angle), 0, sin(angle)) * (o.z * 0.64)
		match course:
			"bamboo":
				var height := 1.5 + 0.34 * (i % 3)
				ModelKit.part(self, ModelKit.cyl(0.105, 0.14, height), trim, point + Vector3.UP * (height / 2.0 + 0.31),
					Vector3(cos(angle) * 0.1, 0, sin(angle) * -0.1))
				for mark in 2:
					ModelKit.part(self, ModelKit.cyl(0.14, 0.14, 0.065), shade, point + Vector3.UP * (0.75 + mark * 0.58))
			"lantern":
				ModelKit.part(self, ModelKit.cyl(0.058, 0.085, 1.30), trim, point + Vector3.UP * 0.9)
				ModelKit.part(self, ModelKit.sphere(0.25), shade, point + Vector3.UP * 1.67, Vector3.ZERO, Vector3(1, 0.86, 1))
				ModelKit.part(self, ModelKit.cyl(0.21, 0.23, 0.14), trim, point + Vector3.UP * 1.87)
			_:
				var rock := ModelKit.cyl(0.19, 0.44, 1.2 + 0.15 * (i % 3))
				rock.radial_segments = 5
				ModelKit.part(self, rock, trim, point + Vector3.UP * 0.81, Vector3(0.16 * sin(angle), angle, -0.15))
				_circle(0.36, shade, point + Vector3.UP * 0.32)


# --- Moving obstacles -------------------------------------------------------

## A Riser: a socket ring in the fairway that glows before it rises, and the
## pillar itself, built with its top at y = 0 and lifted by update_view.
func _make_riser(riser: Vector4, _dark: Material, trim: Material) -> void:
	var at := _lift(Vector3(riser.x, 0.0, riser.y))
	var r := riser.z
	var seam := _glow_mat(_palette[4], 0.0)
	var socket := ModelKit.cyl(r + 0.08, r + 0.08, 0.03)
	socket.radial_segments = 32
	ModelKit.part(self, socket, ModelKit.mat(Color("8d8a80")), at + Vector3.UP * 0.012)
	_circle(r + 0.05, seam, at + Vector3.UP * 0.03)
	var pillar := ModelKit.pivot(self, at)
	var height := Rules.GOLF_FU_RISER_HEIGHT
	var cap := ModelKit.mat(Color("eee0ab"))
	match _style:
		"bamboo":
			# A tied bundle of thick bamboo, cut on a slant.
			for k in 7:
				var spot := Vector3.ZERO if k == 0 else Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0)) * (r * 0.62)
				var stalk_h := height + 0.08 * (k % 3)
				ModelKit.part(pillar, ModelKit.cyl(r * 0.33, r * 0.36, stalk_h), trim, spot + Vector3.DOWN * (height - stalk_h * 0.5))
				ModelKit.part(pillar, ModelKit.cyl(r * 0.3, r * 0.3, 0.04), cap, spot + Vector3.UP * (stalk_h - height + 0.005))
			for y: float in [-0.45, -1.15]:
				ModelKit.part(pillar, ModelKit.cyl(r + 0.05, r + 0.05, 0.12), ModelKit.mat(Color("8b5a2b")), Vector3.UP * y)
		"lantern":
			# A stone lantern post: a square shaft, a lit box and a little roof.
			var stone := ModelKit.mat(Color("8d8a80"))
			ModelKit.part(pillar, ModelKit.cyl(r * 0.95, r, height - 0.6), stone, Vector3.DOWN * (0.6 + (height - 0.6) * 0.5))
			ModelKit.part(pillar, ModelKit.box(Vector3(r * 1.1, 0.42, r * 1.1)), _glow_mat(_palette[4], 1.6), Vector3.DOWN * 0.35)
			var roof := ModelKit.cyl(0.08, r * 1.05, 0.22)
			roof.radial_segments = 4
			ModelKit.part(pillar, roof, trim, Vector3.DOWN * 0.08, Vector3(0, PI / 4.0, 0))
		_:
			# A basalt column with glowing cracks.
			var basalt := ModelKit.cyl(r * 0.92, r, height)
			basalt.radial_segments = 6
			ModelKit.part(pillar, basalt, trim, Vector3.DOWN * height * 0.5)
			var crack := _glow_mat(_palette[4], 2.0)
			for k in 3:
				var angle := TAU * k / 3.0 + 0.4
				ModelKit.part(pillar, ModelKit.box(Vector3(0.06, height * 0.7, 0.06)), crack,
					Vector3(cos(angle) * r * 0.9, -height * 0.5, sin(angle) * r * 0.9), Vector3(0.15, -angle, 0.1))
			ModelKit.part(pillar, ModelKit.cyl(r * 0.6, r * 0.6, 0.03), crack, Vector3.UP * 0.005)
	_risers.append({"pillar": pillar, "seam": seam, "riser": riser, "up": false, "base": at.y})


## A Slider: a groove with end stops, and the drum that rolls along it.
func _make_slider(slider: Array, dark: Material, trim: Material) -> void:
	var a: Vector2 = slider[0]
	var b: Vector2 = slider[1]
	var r := float(slider[2])
	var mid := (a + b) * 0.5
	var angle := -a.angle_to_point(b)
	var track := a.distance_to(b) + r * 2.0
	var pieces := maxi(1, ceili(track / 1.0))
	var start := a - (b - a).normalized() * r
	var stop := b + (b - a).normalized() * r
	for k in pieces:
		var piece := start.lerp(stop, (k + 0.5) / pieces)
		ModelKit.part(self, ModelKit.box(Vector3(track / pieces + 0.02, 0.025, r * 0.9)), dark,
			_lift(Vector3(piece.x, 0.01, piece.y)), Vector3(0, angle, 0))
	for end: Vector2 in [a, b]:
		var out := (end - mid).normalized() * (r + 0.2)
		ModelKit.part(self, ModelKit.box(Vector3(0.22, 0.26, r * 1.1)), trim,
			_lift(Vector3(end.x + out.x, 0.13, end.y + out.y)), Vector3(0, angle, 0))
	var drum := ModelKit.pivot(self, Vector3(a.x, 0, a.y))
	var height := Rules.GOLF_FU_SLIDER_HEIGHT
	var band := ModelKit.metal(Color("c79a4a"))
	match _style:
		"bamboo":
			# A war drum of bamboo staves.
			var body := ModelKit.cyl(r, r, height)
			body.radial_segments = 14
			ModelKit.part(drum, body, ModelKit.mat(Color("a2864d")), Vector3.UP * height * 0.5)
			for k in 7:
				var s := TAU * k / 7.0
				ModelKit.part(drum, ModelKit.box(Vector3(0.06, height * 0.98, 0.06)), trim,
					Vector3(cos(s) * r, height * 0.5, sin(s) * r))
			ModelKit.part(drum, ModelKit.cyl(r * 0.93, r * 0.93, 0.04), ModelKit.mat(Color("eee0ab")), Vector3.UP * height)
		"lantern":
			# A big paper lantern on a lacquered base.
			ModelKit.part(drum, ModelKit.cyl(r, r, 0.3), trim, Vector3.UP * 0.15)
			ModelKit.part(drum, ModelKit.sphere(r), _glow_mat(_palette[4], 1.1), Vector3.UP * (0.3 + r * 0.55),
				Vector3.ZERO, Vector3(1.0, (height - 0.3) / (r * 2.0) * 1.15, 1.0))
			ModelKit.part(drum, ModelKit.cyl(r * 0.45, r * 0.5, 0.14), trim, Vector3.UP * height)
		_:
			# A rolling millstone.
			var stone := ModelKit.cyl(r, r, height)
			stone.radial_segments = 10
			ModelKit.part(drum, stone, trim, Vector3.UP * height * 0.5)
			ModelKit.part(drum, ModelKit.cyl(r * 0.35, r * 0.35, height + 0.04), _glow_mat(_palette[4], 1.8),
				Vector3.UP * height * 0.5)
	for y: float in [0.22, height - 0.22]:
		var hoop := TorusMesh.new()
		hoop.inner_radius = r - 0.01
		hoop.outer_radius = r + 0.06
		ModelKit.part(drum, hoop, band, Vector3.UP * y)
	_sliders.append({"drum": drum, "slider": slider, "last": a})


func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := ModelKit.mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


# --- Each frame ---------------------------------------------------------------

func update_view(hazard: Hazard, fight_time: float, _arena_radius: float, delta: float) -> void:
	_flag.rotation.y = sin(fight_time * 2.7) * 0.19
	_update_obstacles(fight_time)
	var course := hazard as GolfFu
	if course == null:
		return
	for v in _gimmick_views:
		v.update(course.family(v.key), course, fight_time, delta)
	var present := {}
	for id: int in course.balls:
		var shot := course.ball_for(id)
		var center := _lift(shot.pos) + Vector3.UP * Rules.GONG_BALL_RADIUS
		present[shot.id] = true
		if not ball_targets.has(shot.id):
			var color := UiStyle.SLOT_COLORS[int(course.slots[id])]
			var mesh := ModelKit.part(self, ModelKit.sphere(Rules.GONG_BALL_RADIUS), ModelKit.mat(color), center)
			var seam := ModelKit.mat(Color("fff3ce"))
			_circle(Rules.GONG_BALL_RADIUS, seam, Vector3.ZERO, mesh, Vector3(PI / 2.0, 0, 0))
			_circle(Rules.GONG_BALL_RADIUS, seam, Vector3.ZERO, mesh, Vector3(0, 0, PI / 2.0))
			ball_targets[shot.id] = mesh
		var view: Node3D = ball_targets[shot.id]
		var step := center - view.position
		if step.length_squared() > 16.0:
			view.position = center
		else:
			var move := step * (1.0 - exp(-22.0 * delta))
			view.position += move
			var ground := Vector3(move.x, 0, move.z)
			if not ground.is_zero_approx():
				view.rotate(Vector3.UP.cross(ground).normalized(), ground.length() / Rules.GONG_BALL_RADIUS)
	for target: int in ball_targets.keys():
		if not present.has(target):
			(ball_targets[target] as Node3D).queue_free()
			ball_targets.erase(target)


## Risers and Sliders where the simulation has them at fight_time.
func _update_obstacles(fight_time: float) -> void:
	for entry: Dictionary in _risers:
		var riser: Vector4 = entry["riser"]
		var height := GolfFu.riser_height(riser, fight_time)
		var pillar: Node3D = entry["pillar"]
		# Sunk, its top shows flush in the fairway (the rest is hidden in the slab).
		pillar.position.y = float(entry["base"]) + maxf(height, 0.03)
		var warn := GolfFu.riser_warning(riser, fight_time)
		# The seam flickers faster as the Riser is about to come up.
		var pulse := 0.5 + 0.5 * sin(fight_time * lerpf(6.0, 26.0, warn))
		(entry["seam"] as StandardMaterial3D).emission_energy_multiplier = warn * (1.2 + 2.2 * pulse) + (0.6 if height > 0.0 else 0.0)
		var up := height > 0.0
		if up and not bool(entry["up"]) and fight_time > 0.0:
			_play("edge_crumble", -14.0, 1.4)
		entry["up"] = up
	for entry: Dictionary in _sliders:
		var at := GolfFu.slider_at(entry["slider"], fight_time)
		var drum: Node3D = entry["drum"]
		drum.position = Vector3(at.x, _h(at), at.y)
		drum.rotate_y(at.distance_to(entry["last"]) / float((entry["slider"] as Array)[2]))
		entry["last"] = at


func on_event(ev: Dictionary) -> void:
	for v in _gimmick_views:
		v.on_event(ev)
	match String(ev["t"]):
		"golf_fu_cup":
			_play("round_start" if bool(ev["holed"]) else "impact_thud", -2.0)
		"golf_fu_lip":
			_play("impact_thud", -9.0, 1.65)
		"golf_fu_bump":
			_play("impact_thud", -12.0, 1.4)
		"golf_fu_lift":
			_play("pingpong_pok", -6.0, 0.7)
		"golf_fu_dunk":  # a lost ball: into the water, or away into the void
			var void_dunk := bool(ev.get("void", false))
			_play("golf_fu_dunk_void" if void_dunk else "golf_fu_dunk_ball", -4.0)
			var at := Vector3(float(ev["x"]), float(ev.get("y", 0.0)), float(ev["z"]))
			_dunk_ring(at)
			if void_dunk:
				_dunk_fx().poof(at + Vector3.UP * Rules.GONG_BALL_RADIUS)
		"golf_fu_skip":
			# Came down on another Leg: rung out in a puff of smoke where it lands
			# (the "ringout" event follows; both only once their tick is confirmed).
			_play("dragon_puff", -4.0, 0.9)
			_skip_puff(_lift(Vector3(float(ev["x"]), 0.0, float(ev["z"]))))
		"golf_fu_return":
			_play("golf_fu_dunk_return", -6.0)
			var back := _lift(Vector3(float(ev["x"]), 0.0, float(ev["z"])))
			_dunk_ring(back)
			_dunk_fx().pop_back(back + Vector3.UP * Rules.GONG_BALL_RADIUS)
		"gong_ball_hit":
			_play("impact_thud", -9.0, 1.15)


## The Dunk effects (DunkFx), made the first time a ball is lost.
func _dunk_fx() -> DunkFx:
	var fx := get_node_or_null("DunkFx") as DunkFx
	if fx == null:
		fx = DunkFx.new()
		fx.name = "DunkFx"
		add_child(fx)
	return fx


## A fighter rung out for landing on another Leg vanishes in a puff of grey
## smoke: a ring of billows that swell, rise and fade, round a red flash.
func _skip_puff(at: Vector3) -> void:
	var m := ModelKit.mat(Color(0.86, 0.84, 0.82, 0.9))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var root := Node3D.new()
	root.position = at + Vector3.UP * 0.6
	add_child(root)
	var time := 0.7
	var tw := root.create_tween().set_parallel(true)
	for i in 8:
		var puff := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.35
		ball.height = 0.7
		puff.mesh = ball
		puff.material_override = m
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var out := Vector3(cos(TAU * float(i) / 8.0), 0.0, sin(TAU * float(i) / 8.0))
		puff.position = out * 0.3
		puff.scale = Vector3.ONE * 0.5
		root.add_child(puff)
		tw.tween_property(puff, "position", out * 1.3 + Vector3.UP * (0.5 + 0.15 * float(i % 3)), time).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3.ONE * 1.6, time).set_ease(Tween.EASE_OUT)
	var flash := MeshInstance3D.new()
	var core := SphereMesh.new()
	core.radius = 0.5
	core.height = 1.0
	flash.mesh = core
	var fm := ModelKit.mat(Color(1.0, 0.25, 0.15, 0.8))
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.material_override = fm
	root.add_child(flash)
	tw.tween_property(flash, "scale", Vector3.ONE * 2.0, time * 0.4)
	tw.tween_property(fm, "albedo_color:a", 0.0, time * 0.4)
	tw.tween_property(m, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)


## A ring that spreads and fades where a ball Dunks or comes back.
func _dunk_ring(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.3
	mesh.outer_radius = 0.42
	ring.mesh = mesh
	var m := ModelKit.mat(Color(0.9, 0.97, 1.0, 0.85))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = m
	ring.position = at + Vector3.UP * 0.05
	add_child(ring)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(4.0, 1.0, 4.0), Rules.GOLF_FU_DUNK_TIME).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, Rules.GOLF_FU_DUNK_TIME)
	tw.chain().tween_callback(ring.queue_free)


func backdrop_palette() -> Dictionary:
	if _winding:
		var p := GolfFuScenery.palette(_course)
		p["near_hill"] = _hole_skin.darkened(0.1)
		return p
	return {"near_hill": _hole_skin.darkened(0.1)}


## A winding hole's own sky, surface, set pieces and horizon, along all of it
## (the Backdrop's valley and props stand round the origin, so it hides them).
func build_backdrop(bd: Backdrop) -> void:
	if not _winding:
		return
	var scenery := GolfFuScenery.new()
	bd.layer.add_child(scenery)
	scenery.build(_course, _spec, _outline, _lowest() + RAVINE_Y)
