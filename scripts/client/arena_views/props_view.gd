class_name PropsView
extends Node3D
## Draws a hazard's LooseProps (client only): one node per prop, eased toward
## its synced spot, tumbling or sliding as it moves, flashing and squashing
## when struck, and toppling off the edge when it falls. The owning arena view
## builds each prop's look (a maker Callable) and plays the sounds and debris.
## Everything is read from the synced state, so a late joiner or a missed
## event still ends up right, and a new Round puts every prop back.
##
## An awakened prop (LooseProps.is_awake, PropAwakening) glows jade with its
## rune burnt into its surface (AwakenMark, wake_glyph), trails cool motes, and
## a bucket worn on a head is drawn upside down on it.

const FALL_TIME := 1.1
const FLASH_TIME := 0.25
const SQUASH_TIME := 0.35

## How a moving prop turns: "roll" (a ball: rolls along its path), "tumble"
## (a bucket: rolls, then rights itself at rest), "slide" (a crate or a tile:
## skids with a wobble and a spin).
var motion := "roll"
var radius := 0.4
## Height of a prop's centre above the ground (its body is built around it).
var lift := 0.0

var _bodies: Array[Node3D] = []
var _shown: Array[Vector3] = []
var _spin: Array[Basis] = []
var _was_on: Array[bool] = []
var _fall: Array[float] = []      ## seconds since it went over the edge, -1 while on
var _fall_vel: Array[Vector3] = []
var _flash: Array[float] = []
var _squash: Array[float] = []
var _overlays: Array[StandardMaterial3D] = []
var _marks: Array[AwakenMark] = []
var _flip: Array[float] = []  ## 0..1: turned upside down (worn on a head)
var _time := 0.0
var _spark_time := 0.0
var _primed := false
## The rune an awakened prop shows (武 on the stone...).
var wake_glyph := "武"
## How the rune is laid on the prop (AwakenMark.attach): toward the match
## camera for round props, Vector3.UP for flat ones (tiles, crate lids).
var wake_axis := AwakenMark.TOWARD_CAMERA


## maker(i) returns prop i's look, built around its centre.
func setup(count: int, spots: Array[Vector2], maker: Callable) -> void:
	for i in count:
		var holder := Node3D.new()
		var body: Node3D = maker.call(i)
		holder.add_child(body)
		add_child(holder)
		var overlay := StandardMaterial3D.new()
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.albedo_color = Color(1, 1, 1, 0)
		_overlay(body, overlay)
		_bodies.append(holder)
		_overlays.append(overlay)
		var at := Vector3(spots[i].x, lift, spots[i].y)
		holder.position = at
		_shown.append(at)
		_spin.append(Basis.IDENTITY)
		_was_on.append(true)
		_fall.append(-1.0)
		_fall_vel.append(Vector3.ZERO)
		_flash.append(0.0)
		_squash.append(0.0)
		var mark := AwakenMark.make(wake_glyph, radius * 2.0)
		add_child(mark)
		mark.attach(holder, wake_axis)
		_marks.append(mark)
		_flip.append(0.0)


func _overlay(n: Node, mat: Material) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_overlay = mat
	for c in n.get_children():
		_overlay(c, mat)


## The prop's current drawn spot (for effects).
func shown(i: int) -> Vector3:
	return _shown[i]


func body(i: int) -> Node3D:
	return _bodies[i]


## Struck: a white flash and a squash.
func flash(i: int, amount := 1.0) -> void:
	if i < 0 or i >= _flash.size():
		return
	_flash[i] = maxf(_flash[i], amount)
	_squash[i] = maxf(_squash[i], amount)


func update(props: LooseProps, delta: float) -> void:
	if props == null:
		return
	_time += delta
	_spark_time -= delta
	var sparks := _spark_time <= 0.0
	if sparks:
		_spark_time = 0.05
	for i in mini(props.count(), _bodies.size()):
		var holder := _bodies[i]
		var target := Vector3(props.pos[i].x, props.height[i] + lift, props.pos[i].y)
		var on := props.is_on(i)
		if on and (not _was_on[i] or _fall[i] >= 0.0 or not _primed):
			# Back on (a new Round) or first sight: no easing in from elsewhere.
			_fall[i] = -1.0
			_shown[i] = target
			_spin[i] = Basis.IDENTITY
			holder.visible = true
		_was_on[i] = on
		if on:
			var before := _shown[i]
			if before.distance_to(target) > 2.5:
				_shown[i] = target
			else:
				_shown[i] = before.lerp(target, 1.0 - exp(-22.0 * delta))
			_turn(i, _shown[i] - before, props, delta)
			holder.position = _shown[i]
		else:
			_drop(i, props, delta)
		_flash[i] = maxf(_flash[i] - delta / FLASH_TIME, 0.0)
		var awake := on and props.is_awake(i)
		_marks[i].set_power(1.0 if awake else 0.0, delta)
		var k := _marks[i].power()
		_overlays[i].albedo_color = Color(1, 1, 1, 0.75 * _flash[i] * _flash[i])
		if awake and k > 0.5 and sparks and debris != null and props.speed(i) > 1.0:
			# A faint trail of jade motes while it acts.
			debris.burst(_shown[i] + Vector3(0, radius * 0.3, 0), -props.vel[i], 1, AwakenMark.spark_mat(self),
				Vector3(0.03, 0.03, 0.03), Vector2(0.2, 0.8), Vector2(0.6, 1.6), Vector2(0.3, 0.55), "sphere", 1.5, 3.0, true)
		# Worn on a head: upside down (an upturned bucket).
		var worn := on and props.wake_hat[i] > 0.0
		_flip[i] = move_toward(_flip[i], 1.0 if worn else 0.0, delta / 0.15)
		_squash[i] = maxf(_squash[i] - delta / SQUASH_TIME, 0.0)
		var sq := sin(_squash[i] * PI) * _squash[i] * 0.3
		var turn := _spin[i]
		if _flip[i] > 0.0:
			turn = Basis(Vector3.FORWARD, PI * _flip[i]) * Basis(Vector3.UP, _spin[i].get_euler().y)
		holder.basis = turn.scaled(Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5))
	_primed = true


func _turn(i: int, moved: Vector3, props: LooseProps, delta: float) -> void:
	var flat := Vector3(moved.x, 0.0, moved.z)
	var dist := flat.length()
	match motion:
		"roll", "tumble":
			if dist > 0.0005:
				var axis := Vector3.UP.cross(flat / dist).normalized()
				_spin[i] = (Basis(axis, dist / radius) * _spin[i]).orthonormalized()
			elif motion == "tumble" and props.state[i] == LooseProps.REST:
				# Rights itself: settle back upright, keeping its turn.
				var up := _spin[i].y.normalized()
				var fix := up.cross(Vector3.UP)
				if fix.length() > 0.0005:
					var ang := minf(up.angle_to(Vector3.UP), 6.0 * delta)
					_spin[i] = (Basis(fix.normalized(), ang) * _spin[i]).orthonormalized()
		_:
			var speed := props.speed(i)
			if speed > 0.3 or props.height[i] > 0.0:
				var yaw := Basis(Vector3.UP, speed * 0.9 * delta)
				var wob := sin(Time.get_ticks_msec() * 0.03 + i) * minf(speed * 0.02, 0.2)
				_spin[i] = (yaw * _spin[i]).orthonormalized()
				_spin[i] = Basis(Vector3.FORWARD, wob * delta * 10.0) * _spin[i]
			else:
				# Settle flat again.
				var up := _spin[i].y.normalized()
				var fix := up.cross(Vector3.UP)
				if fix.length() > 0.0005:
					_spin[i] = (Basis(fix.normalized(), minf(up.angle_to(Vector3.UP), 4.0 * delta)) * _spin[i]).orthonormalized()


## Over the edge: carries on the way it went, drops and tumbles away.
func _drop(i: int, props: LooseProps, delta: float) -> void:
	var holder := _bodies[i]
	if not _primed:
		holder.visible = false
		_fall[i] = FALL_TIME
		return
	if _fall[i] < 0.0:
		_fall[i] = 0.0
		var v := props.vel[i]
		_fall_vel[i] = Vector3(v.x, 2.0, v.y) if v.length() > 0.5 else Vector3(_shown[i].x, 0.0, _shown[i].z).normalized() * 2.0
	if _fall[i] >= FALL_TIME:
		holder.visible = false
		return
	_fall[i] += delta
	_fall_vel[i].y -= 18.0 * delta
	_shown[i] += _fall_vel[i] * delta
	var axis := Vector3.UP.cross(Vector3(_fall_vel[i].x, 0.0, _fall_vel[i].z).normalized() + Vector3(0.001, 0, 0)).normalized()
	_spin[i] = (Basis(axis, 7.0 * delta) * _spin[i]).orthonormalized()
	holder.position = _shown[i]
	holder.visible = _fall[i] < FALL_TIME


# --- feedback ---------------------------------------------------------------

## The view that owns this (for sounds and camera shake) and its debris.
var view: ArenaView = null
var debris: ArenaDebris = null
## Event "k" this set answers to (LooseProps.kind).
var kind := "prop"
## Chips knocked off when struck.
var chip_mat: Material = null
var chip_size := Vector3(0.07, 0.07, 0.07)
var chip_shape := "box"
## Sounds as [name, volume_db, pitch]; an empty name is silent.
var kick_sound: Array = ["hit_2", -4.0, 0.8]
var hit_sound: Array = ["impact_thud", -2.0, 1.3]
var land_sound: Array = ["impact_thud", -6.0, 1.1]
var fall_sound: Array = ["", 0.0, 1.0]


## The generic look and sound of a prop event; the view adds its own on top.
func react(ev: Dictionary) -> void:
	if str(ev.get("k", "")) != kind:
		return
	var i := int(ev.get("i", -1))
	if i < 0 or i >= _bodies.size():
		return
	var at := _shown[i] + Vector3(0, radius * 0.6, 0)
	var dir := Vector2(float(ev.get("dx", 0.0)), float(ev.get("dz", 0.0)))
	match String(ev["t"]):
		"prop_kick":
			flash(i, 1.0)
			_chips(at, dir, 9, Vector2(2.0, 5.0))
			_sound(kick_sound, float(ev.get("s", 8.0)) / 12.0)
			if debris != null:
				debris.ring(Vector3(_shown[i].x, 0.04, _shown[i].z), Color(1, 1, 1, 0.5), radius, radius * 2.6, 0.3)
		"prop_bump":
			flash(i, 0.6)
			_chips(at, dir, 5, Vector2(1.5, 3.5))
			_sound(kick_sound, 0.6)
		"prop_hit":
			flash(i, 1.0)
			_chips(at, Vector2.ZERO, 14, Vector2(2.0, 5.5))
			_sound(hit_sound, 1.0)
			if bool(ev.get("wake", false)):
				_sound(["hit_full", -3.0, 0.9], 1.0)
				if debris != null:
					debris.burst(at, Vector2.ZERO, 14, AwakenMark.spark_mat(self), Vector3(0.05, 0.05, 0.05),
						Vector2(1.5, 4.0), Vector2(1.5, 3.5), Vector2(0.35, 0.7), "sphere", 1.0, 3.0, true)
			if bool(ev.get("head", false)):
				_sound(["hit_full", -6.0, 1.5], 1.0)
			if view != null:
				view._shake_camera(0.2 if bool(ev.get("head", false)) else 0.12)
		"prop_parry":
			flash(i, 1.0)
		"prop_pop":
			flash(i, 0.8)
			_sound(kick_sound, 0.8)
		"prop_land":
			_chips(Vector3(_shown[i].x, 0.05, _shown[i].z), Vector2.ZERO, 6, Vector2(1.0, 2.5))
			_sound(land_sound, 1.0)
		"prop_fall":
			_sound(fall_sound, 1.0)
		"prop_wake":
			flash(i, 1.0)
			AwakenMark.ring(view, debris, _shown[i], radius * 2.0)
		"prop_hat":
			flash(i, 1.0)
			_sound(["impact_thud", -2.0, 1.4], 1.0)
			_sound(["splash", -4.0, 1.3], 1.0)
			if view != null:
				view._shake_camera(0.15)


func _chips(at: Vector3, dir: Vector2, count: int, speed: Vector2) -> void:
	if debris == null or chip_mat == null:
		return
	debris.burst(at, dir, count, chip_mat, chip_size, speed, Vector2(1.5, 4.0), Vector2(0.5, 0.9), chip_shape, 1.0)


## Plays [name, db, pitch], a little louder for a harder blow (k 0..1+).
func _sound(s: Array, k: float) -> void:
	if view == null or s.is_empty() or String(s[0]) == "":
		return
	view._play(String(s[0]), float(s[1]) + linear_to_db(clampf(0.5 + 0.5 * k, 0.4, 1.2)),
		float(s[2]) * randf_range(0.95, 1.05))
