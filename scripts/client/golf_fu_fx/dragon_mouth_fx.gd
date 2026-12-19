class_name DragonMouthFx
extends GolfFuFx
## The dragon mouth (client only, look only): its eyes and throat glowing, a
## lit patch spreading on the fairway in front of the lip and embers drawn in
## while the jaws are about to shut (the telegraph), a flash as they shut;
## smoke puffing from the tail vent before a ball comes out, a chuff and a
## spit burst as it does; a band of light running along the body while a ball
## rides inside. Several balls can be in the dragon at once.
##
##   var fx := DragonMouthFx.new(); view.add_child(fx)
##   fx.setup(head, tail)            # GolfFuProps.dragon_head() and dragon_tail() roots
##   fx.set_body(points)             # optional: the body's top line, mouth to tail
##   # every frame, from the hole's clock (like GolfFu.riser_warning):
##   fx.jaws(warn)                   # 0 at rest .. 1 the jaws shut (flash once as it reaches 1)
##   fx.vent(ball_id, warn)          # 0 .. 1 that ball comes out (chuff once as it reaches 1)
##   fx.ride(ball_id, progress)      # 0 mouth .. 1 tail; a ride not refreshed for 0.2 s ends
##   fx.spit(at, dir)                # one-shot, the ball is out at `at` along dir
##
## The levels are what the simulation's clock says now, so rollback, a late
## join or a skipped frame simply shows the right glow.
## Budget: the telegraph at most ~10 embers live, 3 glows (throat, floor,
## crown) and the eyes; the
## vent about 12 puffs a second at the end and 8 in a chuff, per ball; each
## ride 1 draw plus 5 sparkles a second (4 rides at most); a spit 26 bits,
## 1 ring, 1 glow.

const EMBER: Array[Color] = [Color("ffd24a"), Color("ff8a2a"), Color("fff0b0")]
const SMOKE: Array[Color] = [Color(0.78, 0.74, 0.8, 0.8), Color(0.62, 0.6, 0.68, 0.75), Color(0.9, 0.86, 0.84, 0.7)]
const THROAT := Color("ff9a3a")
const BAND := Color("ffe08a")
const BAND_LEN := 1.4  ## m the light band spreads round the ball
const FLOOR_OUT := 2.7  ## m in front of the mouth marker the lit patch lies
const EYE_REST := GolfFuProps.DRAGON_EYE_GLOW
const EYE_HOT := 6.0
const RIDES := 4
const RIDE_TIMEOUT := 0.2

var head: Node3D
var tail: Node3D
var _mouth := Vector3.ZERO  ## this node's space
var _facing := Vector3.FORWARD
var _ground_y := 0.0
var _vent := Vector3.ZERO
var _vent_dir := Vector3.FORWARD
var _eyes: Array[StandardMaterial3D] = []
var _throat: MeshInstance3D
var _floor: MeshInstance3D
var _crown: MeshInstance3D  ## over the head, so the telegraph reads whichever way it faces
var _jaw := 0.0
var _jaw_owed := 0.0
var _vents: Dictionary = {}  ## ball id -> [warn, owed]
var _body := PackedVector3Array()
var _body_s: Array[float] = []
var _rides: Dictionary = {}  ## ball id -> Ride


class Ride:
	var node: MeshInstance3D
	var glow: MeshInstance3D
	var progress := 0.0
	var since := 0.0
	var owed := 0.0


## head_root / tail_root: GolfFuProps.dragon_head() / dragon_tail() (either may
## be null), already in the tree. Reads "mouth", "eye_mats" and "vent".
func setup(head_root: Node3D, tail_root: Node3D) -> void:
	head = head_root
	tail = tail_root
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	if head != null:
		var mouth := head.get_node("mouth") as Node3D
		_mouth = me * mouth.global_position
		var f := me.basis * -head.global_transform.basis.z
		_facing = Vector3(f.x, 0, f.z).normalized()
		_ground_y = (me * head.global_position).y
		_eyes.clear()
		for m: Material in head.get_meta("eye_mats", []):
			_eyes.append(m as StandardMaterial3D)
		_throat = _soft(self, true, Color(THROAT, 0.0))
		# In front of and over the lip, where the match camera sees it past the snout.
		_throat.position = _mouth + _facing * 0.9 + Vector3.UP * 0.5
		_floor = _soft(self, false, Color(THROAT, 0.0))
		_floor.position = Vector3(_mouth.x, _ground_y + 0.03, _mouth.z) + _facing * FLOOR_OUT
		_crown = _soft(self, true, Color(THROAT, 0.0))
		_crown.position = me * head.global_position + Vector3.UP * (float(head.get_meta("height", 3.6)) + 0.2)
		place(me * head.global_position, 10.0)
	if tail != null:
		var vent := tail.get_node("vent") as Node3D
		_vent_dir = (me.basis * -vent.global_transform.basis.z).normalized()
		_vent = me * vent.global_position


## The body's top line from mouth to tail, for ride().
func set_body(points: PackedVector3Array) -> void:
	_body = points
	_body_s.clear()
	var s := 0.0
	for i in points.size():
		if i > 0:
			s += points[i].distance_to(points[i - 1])
		_body_s.append(s)


## How near the jaws are to shutting now: 0 at rest, rising to 1 as they shut.
## Crossing 1 fires the snap flash once.
func jaws(warn: float) -> void:
	if warn >= 1.0 and _jaw < 1.0:
		_snap()
	_jaw = clampf(warn, 0.0, 1.0)


## How near ball_id is to coming out of the vent: 0 .. 1; crossing 1 fires the
## chuff once. A ball whose level drops back to 0 is forgotten.
func vent(ball_id: int, warn: float) -> void:
	var v: Array = _vents.get(ball_id, [0.0, 0.0])
	if warn >= 1.0 and float(v[0]) < 1.0:
		_chuff()
	v[0] = clampf(warn, 0.0, 1.0)
	if warn <= 0.0:
		_vents.erase(ball_id)
	else:
		_vents[ball_id] = v


## ball_id is this far along the body now (0 mouth .. 1 tail); call every
## frame while it rides.
func ride(ball_id: int, progress: float) -> void:
	if _body.size() < 2:
		return
	if not _rides.has(ball_id):
		if _rides.size() >= RIDES:
			return
		var r := Ride.new()
		r.node = ribbon(self, Color.WHITE, 0.3)
		r.glow = _soft(self, true, Color(BAND, 0.0))
		r.glow.scale = Vector3.ONE * 1.6
		_rides[ball_id] = r
	var ride_now: Ride = _rides[ball_id]
	ride_now.progress = progress
	ride_now.since = 0.0


## The ball comes out at `at` along dir: embers and smoke blown along it, a
## ring and a flash.
func spit(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	spray("dot", 12, at, d, 0.7, 4.0, 9.0, 0.5, 0.14, EMBER, 3.0, 2.0, 0.06)
	spray("puff", 8, at, d, 0.9, 1.5, 3.5, 0.7, 0.6, SMOKE, -0.8, 3.0, 0.0, 2.2)
	spray("dot", 3, at, d, 0.2, 10.0, 13.0, 0.18, 0.12, [Color.WHITE], 0.0, 1.0, 0.12)
	ring(at, Color(EMBER[0], 0.95), 0.3, 1.6, 0.3, 0.35, facing(d))
	glow(at, Color(EMBER[2], 0.9), 0.7, 2.4, 0.2)


func _snap() -> void:
	glow(_throat.position if _throat != null else _mouth, Color(EMBER[2], 0.95), 1.2, 3.0, 0.22)
	spray("dot", 6, _mouth + _facing * 0.6, _facing + Vector3.UP * 0.5, 0.8, 2.0, 4.0, 0.35, 0.13, EMBER, 2.0, 2.0)


func _chuff() -> void:
	var out := _vent + _vent_dir * 0.6 + Vector3.UP * 0.5
	spray("puff", 8, out, (_vent_dir + Vector3.UP).normalized(), 1.0, 1.5, 3.0, 0.8, 0.65, SMOKE, -0.6, 2.5, 0.0, 2.3)
	ring(out, Color(SMOKE[2], 0.85), 0.3, 1.5, 0.4, 0.5, facing(_vent_dir))


func _reset() -> void:
	_jaw = 0.0
	_jaw_owed = 0.0
	_vents.clear()
	for r: Ride in _rides.values():
		r.node.queue_free()
		r.glow.queue_free()
	_rides.clear()
	_show_jaw(0.0)


func _tick(delta: float) -> void:
	_show_jaw(delta)
	for id: int in _vents.keys():
		_tick_vent(_vents[id] as Array, delta)
	for id: int in _rides.keys():
		var r: Ride = _rides[id]
		r.since += delta
		if r.since > RIDE_TIMEOUT:
			r.node.queue_free()
			r.glow.queue_free()
			_rides.erase(id)
		else:
			_draw_ride(r, delta)


func _show_jaw(delta: float) -> void:
	var u := _jaw
	var pulse := 0.8 + 0.2 * sin(_clock * lerpf(10.0, 34.0, u))
	for eye in _eyes:
		eye.emission_energy_multiplier = lerpf(EYE_REST, EYE_HOT, smoothstep(0.0, 0.6, u)) * (pulse if u > 0.0 else 1.0)
	if _throat == null:
		return
	var on := smoothstep(0.0, 0.6, u) * (1.0 if u < 1.0 else 0.0)
	_throat.set_instance_shader_parameter("tint", Color(THROAT.lerp(EMBER[2], u * 0.6), 0.85 * on * pulse))
	_throat.scale = Vector3.ONE * lerpf(1.2, 2.6, u)
	_floor.set_instance_shader_parameter("tint", Color(THROAT, 0.6 * on * pulse))
	_floor.scale = Vector3.ONE * lerpf(2.0, 3.4, u)
	_crown.set_instance_shader_parameter("tint", Color(THROAT.lerp(EMBER[0], u), 0.9 * on * pulse))
	_crown.scale = Vector3.ONE * lerpf(2.0, 3.6, u)
	if on <= 0.0 or delta <= 0.0:
		return
	# Embers drawn into the mouth.
	_jaw_owed += delta * 14.0 * on * GameSettings.particle_density()
	while _jaw_owed >= 1.0:
		_jaw_owed -= 1.0
		var to := _mouth + _facing * 0.4
		var from := to + _cone(_facing + Vector3.UP * 0.4, 1.0) * _rng.randf_range(1.4, 2.2)
		var life := _rng.randf_range(0.3, 0.4)
		bit("dot", from, (to - from) / life, life, 0.13, EMBER[_rng.randi() % 3], 0.0, 0.0, 0.05)


func _tick_vent(v: Array, delta: float) -> void:
	var u := float(v[0])
	if u <= 0.0 or u >= 1.0:
		return
	v[1] = float(v[1]) + delta * lerpf(3.0, 12.0, u * u) * GameSettings.particle_density()
	var out := _vent + _vent_dir * 0.6 + Vector3.UP * 0.5
	while float(v[1]) >= 1.0:
		v[1] = float(v[1]) - 1.0
		bit("puff", out + _cone(Vector3.ZERO, PI) * 0.15, (_cone(Vector3.UP, 0.5) + _vent_dir * 0.4) * _rng.randf_range(0.8, 1.6),
			_rng.randf_range(0.6, 0.9), lerpf(0.35, 0.6, u), SMOKE[_rng.randi() % 3], -1.2, 1.5, 0.0, 2.2)


func _draw_ride(r: Ride, delta: float) -> void:
	var im := r.node.mesh as ImmediateMesh
	im.clear_surfaces()
	var total: float = _body_s[_body_s.size() - 1]
	var at_s := clampf(r.progress, 0.0, 1.0) * total
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var glint := 0.75 + 0.25 * sin(_clock * 18.0)
	var drew := false
	for i in _body.size() - 1:
		var a := _body[i]
		var b := _body[i + 1]
		var wa := exp(-pow((_body_s[i] - at_s) / BAND_LEN, 2.0)) * glint
		var wb := exp(-pow((_body_s[i + 1] - at_s) / BAND_LEN, 2.0)) * glint
		if wa < 0.02 and wb < 0.02:
			continue
		if not drew:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			drew = true
		var view := (cam.global_position - (a + b) * 0.5).normalized() if cam != null else Vector3.UP
		var side := (b - a).normalized().cross(view).normalized() * 0.45
		quad(im, a - side, a + side, b - side, b + side, 0.1, 0.1, Color(BAND, wa), Color(BAND, wb))
	if drew:
		im.surface_end()
	var p := _point_at(at_s)
	r.glow.position = p + Vector3.UP * 0.15
	r.glow.set_instance_shader_parameter("tint", Color(BAND, 0.6 * glint))
	r.owed += delta * 5.0 * GameSettings.particle_density()
	while r.owed >= 1.0:
		r.owed -= 1.0
		bit("dot", _point_at(at_s + _rng.randf_range(-0.5, 0.5)) + Vector3.UP * 0.1,
			Vector3.UP * _rng.randf_range(0.5, 1.2), 0.5, 0.12, EMBER[_rng.randi() % 3], -0.5, 1.0)


func _point_at(s: float) -> Vector3:
	for i in _body.size() - 1:
		if s <= _body_s[i + 1] or i == _body.size() - 2:
			var span := maxf(_body_s[i + 1] - _body_s[i], 0.001)
			return _body[i].lerp(_body[i + 1], clampf((s - _body_s[i]) / span, 0.0, 1.0))
	return _body[0]
