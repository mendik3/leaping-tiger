class_name DragonMouthFx
extends GolfFuFx
## The dragon mouth (client only, look only): its throat glowing and embers
## drawn in before the jaws shut (the telegraph), smoke puffing from the tail
## vent before a ball comes out, a band of light running along the body while a
## ball rides inside, and a burst of embers and smoke when it spits one out.
##
##   var fx := DragonMouthFx.new(); view.add_child(fx)
##   fx.jaw_glow(mouth, 0.7, facing)   # throat glows over 0.7 s, then a flash as they shut
##   fx.vent_smoke(vent, 0.9)          # puffs build over 0.9 s, then a chuff
##   fx.set_body(body_points)          # once: the body's top line, mouth to tail
##   fx.ride(0.4)                      # every frame a ball rides: 0 mouth .. 1 tail; -1 off
##   fx.spit(at, dir)                  # the ball comes out at `at` along dir
##
## Budget: a telegraph at most 14 embers, 2 rings, 2 glows (throat, ground); the vent at most
## ~16 puffs over its lead plus 8 in the chuff; the ride band 1 draw call plus
## up to 8 sparkles a second; a spit at most 28 bits, 1 ring, 1 glow.

const EMBER: Array[Color] = [Color("ffd24a"), Color("ff8a2a"), Color("fff0b0")]
const SMOKE: Array[Color] = [Color(0.78, 0.74, 0.8, 0.8), Color(0.62, 0.6, 0.68, 0.75), Color(0.9, 0.86, 0.84, 0.7)]
const THROAT := Color("ff9a3a")
const BAND := Color("ffe08a")
const BAND_LEN := 1.4  ## m the light band spreads round the ball

var _jaw: MeshInstance3D
var _jaw_floor: MeshInstance3D  ## a lit patch on the ground before the mouth
var _ride_glow: MeshInstance3D
var _jaw_t := -1.0
var _jaw_lead := 0.7
var _jaw_at := Vector3.ZERO
var _jaw_dir := Vector3.FORWARD
var _jaw_owed := 0.0
var _vent_t := -1.0
var _vent_lead := 0.9
var _vent_at := Vector3.ZERO
var _vent_owed := 0.0
var _body := PackedVector3Array()
var _body_s: Array[float] = []
var _band: ImmediateMesh
var _ride := -1.0
var _ride_owed := 0.0


## The throat lights up over `lead` s, embers drawn in, rings closing on the
## mouth at `at` (facing: the way the mouth opens), then a flash as the jaws
## shut.
func jaw_glow(at: Vector3, lead := 0.7, facing_dir := Vector3.FORWARD) -> void:
	_jaw_at = at
	_jaw_lead = maxf(lead, 0.1)
	_jaw_dir = facing_dir.normalized() if facing_dir.length_squared() > 0.001 else Vector3.FORWARD
	_jaw_t = 0.0
	if _jaw == null:
		_jaw = _soft(self, true, Color(THROAT, 0.0))
		_jaw_floor = _soft(self, false, Color(THROAT, 0.0))
	_jaw.position = at
	_jaw_floor.position = Vector3(at.x, at.y - 0.45, at.z) + Vector3(_jaw_dir.x, 0, _jaw_dir.z) * 0.9
	var b := facing(_jaw_dir)
	ring(at, Color(THROAT, 0.9), 1.5, 0.3, _jaw_lead * 0.55, 0.3, b)
	ring(at, Color(EMBER[0], 0.9), 1.3, 0.25, _jaw_lead * 0.5, 0.3, b, _jaw_lead * 0.45)


## Smoke builds at the tail vent `at` over `lead` s, ending in a chuff as the
## ball comes out.
func vent_smoke(at: Vector3, lead := 0.9) -> void:
	_vent_at = at
	_vent_lead = maxf(lead, 0.1)
	_vent_t = 0.0


## The body's top line from mouth to tail (in the parent's space), for ride().
func set_body(points: PackedVector3Array) -> void:
	_body = points
	_body_s.clear()
	var s := 0.0
	for i in points.size():
		if i > 0:
			s += points[i].distance_to(points[i - 1])
		_body_s.append(s)
	if _band == null:
		_band = ribbon(self, Color.WHITE, 0.3)
		_ride_glow = _soft(self, true, Color(BAND, 0.0))


## A ball is this far along the body (0 at the mouth, 1 at the tail); below 0
## the band is off.
func ride(progress: float) -> void:
	_ride = progress


## The ball comes out at `at` along dir: embers and smoke blown along it, a
## ring and a flash.
func spit(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	spray("dot", 16, at, d, 0.7, 4.0, 9.0, 0.5, 0.09, EMBER, 3.0, 2.0, 0.07)
	spray("puff", 8, at, d, 0.9, 1.5, 3.5, 0.7, 0.55, SMOKE, -0.8, 3.0, 0.0, 2.2)
	spray("dot", 4, at, d, 0.2, 10.0, 13.0, 0.18, 0.08, [Color.WHITE], 0.0, 1.0, 0.14)
	ring(at, Color(EMBER[0], 0.95), 0.3, 1.5, 0.3, 0.35, facing(d))
	glow(at, Color(EMBER[2], 0.9), 0.6, 2.2, 0.2)


func _reset() -> void:
	_jaw_t = -1.0
	_vent_t = -1.0
	_ride = -1.0
	if _jaw != null:
		_jaw.set_instance_shader_parameter("tint", Color(THROAT, 0.0))
		_jaw_floor.set_instance_shader_parameter("tint", Color(THROAT, 0.0))
	if _band != null:
		_band.clear_surfaces()
		_ride_glow.set_instance_shader_parameter("tint", Color(BAND, 0.0))


func _tick(delta: float) -> void:
	_tick_jaw(delta)
	_tick_vent(delta)
	_tick_band(delta)


func _tick_jaw(delta: float) -> void:
	if _jaw_t < 0.0:
		return
	_jaw_t += delta
	var u := _jaw_t / _jaw_lead
	if u >= 1.0:
		# The jaws shut: a flash and the glow snuffed.
		_jaw.set_instance_shader_parameter("tint", Color(THROAT, 0.0))
		_jaw_floor.set_instance_shader_parameter("tint", Color(THROAT, 0.0))
		glow(_jaw_at, Color(EMBER[2], 0.95), 1.0, 2.6, 0.2)
		spray("dot", 6, _jaw_at, _jaw_dir, 0.8, 2.0, 4.0, 0.3, 0.07, EMBER, 2.0, 2.0)
		_jaw_t = -1.0
		return
	var pulse := 0.8 + 0.2 * sin(_jaw_t * lerpf(10.0, 34.0, u))
	_jaw.set_instance_shader_parameter("tint", Color(THROAT.lerp(EMBER[2], u * 0.6), 0.85 * smoothstep(0.0, 0.6, u) * pulse))
	_jaw.scale = Vector3.ONE * lerpf(1.0, 2.4, u)
	_jaw_floor.set_instance_shader_parameter("tint", Color(THROAT, 0.55 * smoothstep(0.0, 0.5, u) * pulse))
	_jaw_floor.scale = Vector3.ONE * lerpf(1.6, 2.6, u)
	# Embers drawn into the mouth.
	_jaw_owed += delta * 14.0 / _jaw_lead * GameSettings.particle_density()
	while _jaw_owed >= 1.0:
		_jaw_owed -= 1.0
		var from := _jaw_at + _cone(_jaw_dir, 1.0) * _rng.randf_range(1.0, 1.5)
		var life := _rng.randf_range(0.25, 0.35)
		bit("dot", from, (_jaw_at - from) / life, life, 0.07, EMBER[_rng.randi() % 3], 0.0, 0.0, 0.06)


func _tick_vent(delta: float) -> void:
	if _vent_t < 0.0:
		return
	_vent_t += delta
	var u := _vent_t / _vent_lead
	if u >= 1.0:
		spray("puff", 8, _vent_at, Vector3.UP, 1.3, 1.5, 3.0, 0.8, 0.6, SMOKE, -0.6, 2.5, 0.0, 2.3)
		ring(_vent_at, Color(SMOKE[2], 0.85), 0.3, 1.4, 0.4, 0.5)
		_vent_t = -1.0
		return
	# Puffs come quicker and bigger as the ball nears.
	_vent_owed += delta * lerpf(5.0, 24.0, u * u) * GameSettings.particle_density()
	while _vent_owed >= 1.0:
		_vent_owed -= 1.0
		bit("puff", _vent_at + _cone(Vector3.ZERO, PI) * 0.12, _cone(Vector3.UP, 0.5) * _rng.randf_range(0.8, 1.6),
			_rng.randf_range(0.6, 0.9), lerpf(0.25, 0.45, u), SMOKE[_rng.randi() % 3], -1.2, 1.5, 0.0, 2.2)


func _tick_band(delta: float) -> void:
	if _band == null:
		return
	_band.clear_surfaces()
	if _ride < 0.0 or _body.size() < 2:
		_ride_glow.set_instance_shader_parameter("tint", Color(BAND, 0.0))
		return
	var total: float = _body_s[_body_s.size() - 1]
	var at_s := clampf(_ride, 0.0, 1.0) * total
	var drew := false
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	var glint := 0.75 + 0.25 * sin(_clock * 18.0)
	for i in _body.size() - 1:
		var a := _body[i]
		var b := _body[i + 1]
		var sa := _body_s[i]
		var sb := _body_s[i + 1]
		var wa := exp(-pow((sa - at_s) / BAND_LEN, 2.0)) * glint
		var wb := exp(-pow((sb - at_s) / BAND_LEN, 2.0)) * glint
		if wa < 0.02 and wb < 0.02:
			continue
		if not drew:
			_band.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			drew = true
		var along := (b - a).normalized()
		var view := (cam.global_position - (a + b) * 0.5).normalized() if cam != null else Vector3.UP
		var side := along.cross(view).normalized() * 0.45
		var quad := [[a - side, Vector2(0.1, 0), wa], [a + side, Vector2(0.1, 1), wa], [b + side, Vector2(0.1, 1), wb],
			[b - side, Vector2(0.1, 0), wb]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var v: Array = quad[k]
			_band.surface_set_color(Color(BAND, float(v[2])))
			_band.surface_set_uv(v[1])
			_band.surface_add_vertex(v[0])
	if drew:
		_band.surface_end()
	_ride_glow.position = _point_at(at_s) + Vector3.UP * 0.15
	_ride_glow.scale = Vector3.ONE * 1.6
	_ride_glow.set_instance_shader_parameter("tint", Color(BAND, 0.6 * glint))
	# Sparkles shed where the light is.
	_ride_owed += delta * 8.0 * GameSettings.particle_density()
	while _ride_owed >= 1.0:
		_ride_owed -= 1.0
		var p := _point_at(at_s + _rng.randf_range(-0.5, 0.5))
		bit("dot", p + Vector3.UP * 0.1, Vector3.UP * _rng.randf_range(0.5, 1.2), 0.5, 0.06, EMBER[_rng.randi() % 3], -0.5,
			1.0)


func _point_at(s: float) -> Vector3:
	for i in _body.size() - 1:
		if s <= _body_s[i + 1] or i == _body.size() - 2:
			var span := maxf(_body_s[i + 1] - _body_s[i], 0.001)
			return _body[i].lerp(_body[i + 1], clampf((s - _body_s[i]) / span, 0.0, 1.0))
	return _body[0]
