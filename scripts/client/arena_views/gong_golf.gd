extends ArenaView
## An enclosed jade pitch with brass gongs at opposite ends.

var _ball: MeshInstance3D
var _shadow: MeshInstance3D
var _gongs: Array[Node3D] = []
var _shown := Vector2.ZERO
var _shown_y := 0.0
var _ringing := -1
var _ring_time := 0.0
var _last_time := 0.0


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	for material in [top, edge]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.0
	var half := Rules.GONG_FIELD_HALF
	var base := ModelKit.mat(Color("172d2a"))
	var rock := ModelKit.mat(Color("2b2622"))
	var line := ModelKit.mat(Color("e5dfac"))
	# The pitch ends at its sidelines: a sheer drop beneath, so a Ring-out reads.
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.62, half.y * 2.0)), base, Vector3(0, -0.33, 0))
	ModelKit.part(self, ModelKit.cyl(half.y * 0.9, half.y * 0.35, 5.0), rock, Vector3(0, -3.1, 0),
		Vector3.ZERO, Vector3(half.x / half.y, 1, 1))
	var turf := [ModelKit.mat(Color("345f45")), ModelKit.mat(Color("3e6c4e"))]
	var strips := 14
	var strip := half.x * 2.0 / strips
	for i in strips:
		ModelKit.part(self, ModelKit.box(Vector3(strip, 0.06, half.y * 2.0)), turf[i % 2],
			Vector3(-half.x + strip * (i + 0.5), -0.03, 0))
	_mark(Vector2.ZERO, Vector2(0.055, half.y * 2.0), line)
	for side: float in [-1.0, 1.0]:
		_mark(Vector2(0, side * (half.y - 0.11)), Vector2(half.x * 2.0, 0.055), line)
		_mark(Vector2(side * (half.x - 0.11), 0), Vector2(0.055, half.y * 2.0), line)
		_make_rail(side)
	_circle(3.0, line, Vector3(0, 0.025, 0))
	ModelKit.part(self, ModelKit.cyl(0.12, 0.12, 0.025), line, Vector3(0, 0.018, 0))
	for team in Rules.TEAM_COUNT:
		_make_goal(team, line, base)
	_make_ball()


## The low bamboo rail along a sideline: the ball rebounds off it, fighters
## knocked back fly over it.
func _make_rail(side: float) -> void:
	var half := Rules.GONG_FIELD_HALF
	var bamboo := ModelKit.mat(Color("b8a05a"))
	var knot := ModelKit.mat(Color("7d6a34"))
	var z := side * (half.y + 0.08)
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.07, 0.07)), bamboo, Vector3(0, 0.36, z))
	ModelKit.part(self, ModelKit.box(Vector3(half.x * 2.0, 0.05, 0.05)), bamboo, Vector3(0, 0.16, z))
	var posts := 16
	for i in posts + 1:
		var x := -half.x + half.x * 2.0 * i / posts
		ModelKit.part(self, ModelKit.cyl(0.06, 0.07, 0.46), knot, Vector3(x, 0.23, z))


func _make_ball() -> void:
	var ivory := ModelKit.mat(Color("fff3ce"))
	_ball = ModelKit.part(self, ModelKit.sphere(Rules.GONG_BALL_RADIUS), ivory,
		Vector3(0, Rules.GONG_BALL_RADIUS, 0))
	_ball.name = "GongBall"
	var dark := ModelKit.flat(Color(0, 0, 0, 0.35))
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow = ModelKit.part(self, ModelKit.cyl(Rules.GONG_BALL_RADIUS, Rules.GONG_BALL_RADIUS, 0.01), dark,
		Vector3(0, 0.03, 0))
	var seam := ModelKit.mat(Color("ac8542"))
	_circle(Rules.GONG_BALL_RADIUS, seam, Vector3.ZERO, _ball, Vector3(PI / 2.0, 0, 0))
	_circle(Rules.GONG_BALL_RADIUS, seam, Vector3.ZERO, _ball, Vector3(0, 0, PI / 2.0))


func _mark(at: Vector2, dimensions: Vector2, material: Material) -> void:
	ModelKit.part(self, ModelKit.box(Vector3(dimensions.x, 0.016, dimensions.y)), material,
		Vector3(at.x, 0.014, at.y))


func _circle(radius: float, material: Material, at: Vector3, parent: Node3D = null,
		rotation := Vector3.ZERO) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.025
	ring.outer_radius = radius + 0.025
	ring.rings = 64
	ring.ring_segments = 8
	ModelKit.part(self if parent == null else parent, ring, material, at, rotation)


## A team's end: a wall either side of its gong and a gate over it as tall as
## a goal counts (Rules.GONG_GOAL_HEIGHT plus the ball), the gong hanging in it.
func _make_goal(team: int, line: Material, base: Material) -> void:
	var half := Rules.GONG_FIELD_HALF
	var goal := Rules.GONG_GOAL_HALF_WIDTH
	var top := Rules.GONG_GOAL_HEIGHT + Rules.GONG_BALL_RADIUS * 2.0
	var inward := 1.0 if team == 0 else -1.0
	var x := -half.x * inward
	var lacquer := ModelKit.mat(TeamStyle.color(team))
	var brass := ModelKit.mat(Color("dca74e"))
	brass.metallic = 0.58
	brass.roughness = 0.32
	var inset := 3.4
	_mark(Vector2(x + inward * inset, 0), Vector2(0.055, (goal + 1.0) * 2.0), line)
	for side: float in [-1.0, 1.0]:
		var wall := half.y - goal
		ModelKit.part(self, ModelKit.box(Vector3(0.3, 1.1, wall)), lacquer,
			Vector3(x - inward * 0.15, 0.55, side * (goal + wall * 0.5)))
		ModelKit.part(self, ModelKit.box(Vector3(0.36, 0.08, wall)), brass,
			Vector3(x - inward * 0.15, 1.12, side * (goal + wall * 0.5)))
		_mark(Vector2(x + inward * inset * 0.5, side * (goal + 1.0)), Vector2(inset, 0.055), line)
		ModelKit.part(self, ModelKit.box(Vector3(0.4, top + 0.2, 0.4)), lacquer, Vector3(x, (top + 0.2) * 0.5, side * (goal + 0.2)))
		ModelKit.part(self, ModelKit.box(Vector3(0.7, 0.24, 0.7)), base, Vector3(x, 0.12, side * (goal + 0.2)))
		ModelKit.part(self, ModelKit.box(Vector3(0.12, 0.5, 0.09)), brass, Vector3(x, top - 0.45, side * 0.9))
	ModelKit.part(self, ModelKit.box(Vector3(0.46, 0.3, (goal + 0.7) * 2.0)), lacquer, Vector3(x, top + 0.2, 0))
	ModelKit.part(self, ModelKit.box(Vector3(0.3, 0.14, (goal + 0.4) * 2.0)), brass, Vector3(x, top + 0.42, 0))
	var radius := 1.75
	var gong := ModelKit.pivot(self, Vector3(x - inward * 0.1, top - 0.75 - radius, 0))
	_gongs.append(gong)
	var face := Vector3(0, 0, PI / 2.0)
	ModelKit.part(gong, ModelKit.cyl(radius, radius, 0.16), brass, Vector3.ZERO, face)
	ModelKit.part(gong, ModelKit.cyl(0.7, 0.7, 0.22), brass, Vector3.ZERO, face)
	_circle(1.3, ModelKit.mat(Color("8e5e2e")), Vector3(inward * 0.085, 0, 0), gong, face)


func update_view(hazard: Hazard, fight_time: float, _arena_radius: float, delta: float) -> void:
	var pitch := hazard as GongGolf
	if pitch == null:
		return
	var target := Vector2(pitch.ball.pos.x, pitch.ball.pos.z)
	if fight_time < _last_time or target.distance_to(_shown) > 6.0:
		_shown = target  # a new Round, or set back on the centre spot: no slide across
		_ball.basis = Basis.IDENTITY
	var next := _shown.lerp(target, 1.0 - exp(-22.0 * delta))
	var moved := next - _shown
	if moved.length_squared() > 0.000001:
		_ball.rotate(Vector3(moved.y, 0, -moved.x).normalized(), moved.length() / Rules.GONG_BALL_RADIUS)
	_shown = next
	_shown_y = lerpf(_shown_y, pitch.ball.pos.y, 1.0 - exp(-22.0 * delta))
	_ball.position = Vector3(next.x, Rules.GONG_BALL_RADIUS + _shown_y, next.y)
	# The shadow stays on the turf and shrinks as a lob climbs.
	_shadow.position = Vector3(next.x, 0.03, next.y)
	_shadow.scale = Vector3.ONE * clampf(1.0 - _shown_y * 0.12, 0.45, 1.0)
	_last_time = fight_time
	if _ringing >= 0:
		_ring_time += delta
		_gongs[_ringing].rotation.z = sin(_ring_time * 24.0) * exp(-_ring_time * 3.0) * 0.19
		if _ring_time > 2.0:
			_gongs[_ringing].rotation.z = 0.0
			_ringing = -1


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"gong_ball_hit":
			_play("impact_thud", -7.0, 1.25)
		"gong_goal":
			_ringing = 1 - int(ev["team"])
			_ring_time = 0.0
			_play("round_start", 0.0)
			_shake_camera(0.48)
