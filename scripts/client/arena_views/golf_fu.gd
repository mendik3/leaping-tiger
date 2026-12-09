extends "res://scripts/client/arena_views/gong_golf.gd"
## Three race holes. The tee, cup and bunker shapes match the simulation.

const PALETTES := {
	"bamboo_bend": [Color("365e3e"), Color("568152"), Color("b8a478"), Color("58823e")],
	"lantern_banks": [Color("35584f"), Color("528173"), Color("ba9b69"), Color("a13d34")],
	"ember_links": [Color("4e4143"), Color("70584c"), Color("bc8756"), Color("534249")],
}

var _flag: Node3D
var _hole_skin: Color
var ball_targets: Dictionary = {}


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	for material in [top, edge]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.0
	var course := String(get_meta("arena_id"))
	var spec: Dictionary = Rules.GOLF_FU_COURSES[course]
	var palette: Array = PALETTES[course]
	_hole_skin = palette[0]
	var half := Rules.GOLF_FU_HALF
	var rough := ModelKit.mat(palette[0])
	var fairway := ModelKit.mat(palette[1])
	var trim := ModelKit.mat(palette[3])
	var dark := ModelKit.mat(Color("282323"))
	var line := ModelKit.mat(Color("e0d0a1"))
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0 + 1.3, 0.72, half.y * 2.0 + 1.3)),
		dark, Vector3(0, -0.39, 0))
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.14, half.y * 2.0)), rough, Vector3(0, -0.07, 0))
	var stripe := half.x * 2.0 / 32.0
	for i in 32:
		var x := -half.x + stripe * (i + 0.5)
		var pattern := ModelKit.mat((palette[1] as Color).lerp(palette[0], 0.11 if i % 2 == 0 else 0.23))
		ModelKit.part(self, ModelKit.box(Vector3(stripe, 0.028, half.y * 1.65)), pattern, Vector3(x, -0.012, 0))
	for side: float in [-1.0, 1.0]:
		_mark(Vector2(0, side * (half.y - 0.12)), Vector2(half.x * 2.0, 0.058), line)
		_mark(Vector2(side * (half.x - 0.12), 0), Vector2(0.058, half.y * 2.0), line)
		ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.28, 0.17)), trim, Vector3(0, 0.11, side * (half.y + 0.085)))
		ModelKit.part(self, ModelKit.box(Vector3(0.17, 0.28, half.y * 2.0 + 0.34)), trim, Vector3(side * (half.x + 0.085), 0.11, 0))
	for sand: Rect2 in spec["sand"]:
		_bunker(sand, palette[2])
	for obstacle: Vector3 in spec["bumpers"]:
		_bumper(obstacle, course, dark, trim)
	var tee: Vector2 = spec["tee"]
	_circle(0.86, line, Vector3(tee.x, 0.026, tee.y))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(self, ModelKit.box(Vector3(0.27, 0.30, 0.27)), trim, Vector3(tee.x, 0.15, tee.y + side * 0.95),
			Vector3(0, PI / 4.0, 0))
	var cup: Vector2 = spec["cup"]
	var at := Vector3(cup.x, 0.02, cup.y)
	ModelKit.part(self, ModelKit.cyl(1.48, 1.48, 0.035), fairway, at)
	ModelKit.part(self, ModelKit.cyl(Rules.GOLF_FU_CUP_RADIUS, Rules.GOLF_FU_CUP_RADIUS, 0.043), dark, at + Vector3.UP * 0.015)
	_circle(Rules.GOLF_FU_CUP_RADIUS + 0.05, line, at + Vector3.UP * 0.036)
	_flag = ModelKit.pivot(self, at)
	ModelKit.part(_flag, ModelKit.cyl(0.031, 0.032, 2.65), line, Vector3(0, 1.31, 0))
	ModelKit.part(_flag, ModelKit.box(Vector3(0.81, 0.40, 0.055)), trim, Vector3(0.41, 2.38, 0))
	ModelKit.part(_flag, ModelKit.box(Vector3(0.25, 0.40, 0.065)), line, Vector3(0.65, 2.38, 0))


func _bunker(area: Rect2, color: Color) -> void:
	var sand := ModelKit.mat(color)
	var center := area.get_center()
	ModelKit.part(self, ModelKit.box(Vector3(area.size.x, 0.023, area.size.y)), sand, Vector3(center.x, 0.018, center.y))
	var rake := ModelKit.mat(color.darkened(0.13))
	for i in 9:
		var z := area.position.y + (i + 1) * area.size.y / 10.0
		ModelKit.part(self, ModelKit.box(Vector3(area.size.x * 0.84, 0.012, 0.035)), rake, Vector3(center.x, 0.034, z))


func _bumper(o: Vector3, course: String, dark: Material, trim: Material) -> void:
	var center := Vector3(o.x, 0.0, o.y)
	ModelKit.part(self, ModelKit.cyl(o.z * 0.99, o.z, 0.32), dark, center + Vector3.UP * 0.16)
	_circle(o.z - 0.02, trim, center + Vector3.UP * 0.28)
	var shade := ModelKit.mat(Color("eee0ab"))
	for i in 6:
		var angle := TAU * i / 6.0
		var point := center + Vector3(cos(angle), 0, sin(angle)) * (o.z * 0.64)
		match course:
			"bamboo_bend":
				var height := 1.5 + 0.34 * (i % 3)
				ModelKit.part(self, ModelKit.cyl(0.105, 0.14, height), trim, point + Vector3.UP * (height / 2.0 + 0.31),
					Vector3(cos(angle) * 0.1, 0, sin(angle) * -0.1))
				for mark in 2:
					ModelKit.part(self, ModelKit.cyl(0.14, 0.14, 0.065), shade, point + Vector3.UP * (0.75 + mark * 0.58))
			"lantern_banks":
				ModelKit.part(self, ModelKit.cyl(0.058, 0.085, 1.30), trim, point + Vector3.UP * 0.9)
				ModelKit.part(self, ModelKit.sphere(0.25), shade, point + Vector3.UP * 1.67, Vector3.ZERO, Vector3(1, 0.86, 1))
				ModelKit.part(self, ModelKit.cyl(0.21, 0.23, 0.14), trim, point + Vector3.UP * 1.87)
			_:
				var rock := ModelKit.cyl(0.19, 0.44, 1.2 + 0.15 * (i % 3))
				rock.radial_segments = 5
				ModelKit.part(self, rock, trim, point + Vector3.UP * 0.81, Vector3(0.16 * sin(angle), angle, -0.15))
				_circle(0.36, shade, point + Vector3.UP * 0.32)


func update_view(hazard: Hazard, fight_time: float, _arena_radius: float, delta: float) -> void:
	_flag.rotation.y = sin(fight_time * 2.7) * 0.19
	var course := hazard as GolfFu
	if course == null:
		return
	var present := {}
	for id: int in course.balls:
		var shot := course.ball_for(id)
		var center := shot.pos + Vector3.UP * Rules.GONG_BALL_RADIUS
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


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"golf_fu_cup":
			_play("round_start" if bool(ev["holed"]) else "impact_thud", -2.0)
		"golf_fu_lip":
			_play("impact_thud", -9.0, 1.65)
		"gong_ball_hit":
			_play("impact_thud", -9.0, 1.15)


func backdrop_palette() -> Dictionary:
	return {"near_hill": _hole_skin.darkened(0.1)}
