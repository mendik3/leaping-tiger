extends RefCounted
## Lady Lung's travel the sim doesn't show (client only, look only; the sim's
## positions stay authoritative and no hitbox moves):
## - glide(): where the sim moves her faster than any of her moves can (a
##   snap: a cancelled windup, a re-laid body, the Pearl into her claw), the
##   view keeps her where she was and lets the difference ease away in about
##   a tenth of a second, so nothing teleports. Ordinary flight, dives and
##   Streaks are under the limit and drawn exactly where the sim has them.
## - intro(): her entrance during the countdown (the sim has her waiting at
##   her start): she bursts up out of the Sea of Clouds past the far rim,
##   rears over it to roar, then swoops down into her start pose.
## - coil(): her defeat's pose, her body wound up in a rising spiral with
##   her head on top.

const JUMP_SPEED := 40.0   ## m/s: faster than any of her moves (the Streak is 26): a snap, glided
const PEARL_JUMP := 70.0   ## m/s: the same for the Pearl (a struck Pearl flies fast)
const JUMP_TURN := 9.0     ## rad/s her heading can turn before the rest is glided
const JUMP_RATE := 11.0    ## /s the glided difference eases away

## Her entrance, s into the countdown (Rules.COUNTDOWN is 3 s; the match
## camera settles by 2.2 s on the first Round and 1.36 s on later ones).
const INTRO_RISE := 0.35   ## she starts up out of the sea
const INTRO_TOP := 1.2     ## her head at the top of the rise
const INTRO_SWOOP := 1.95  ## the roar done, she swoops down to her start
const INTRO_END := 2.75    ## at her start pose, well before the fight starts
const INTRO_OUT := 20.5    ## m from the centre she rises, past the rim
const INTRO_DEEP := -40.0  ## where her head starts, down in the sea (its top is at -26)
const INTRO_PEAK := 12.5   ## m: her head's height at the top of the rise
const INTRO_BEND := 3.2    ## m: the radius she bends over the rim with
const INTRO_CUE := 0.62    ## the roar sound's start: its roar (0.6 to 1.4 s in) over her Intro clip's roar

var head := Vector3.ZERO
var face := Vector2.RIGHT
var pitch := 0.0          ## rad of chin-up the entrance adds to her head
var _raw_head := Vector3.INF
var _off_head := Vector3.ZERO
var _raw_pts: Array[Vector3] = []
var _off_pts: Array[Vector3] = []
var _raw_yaw := INF
var _off_yaw := 0.0
var _raw_pearl := Vector3.INF
var _off_pearl := Vector3.ZERO


## The difference a move faster than max_step makes, added to off (which
## first eases toward zero by k): off keeps the drawn place continuous.
static func _absorb(raw: Vector3, last: Vector3, off: Vector3, max_step: float, k: float) -> Vector3:
	off *= k
	if last.x != INF:
		var d := raw - last
		off -= d - d.limit_length(max_step)
	return off


## Her head, heading and body points (changed in place) with the sim's snaps
## glided over: the results in head and face.
func glide(h: Vector3, f: Vector2, pts: Array[Vector3], delta: float) -> void:
	if delta > 0.0:
		var k := exp(-JUMP_RATE * delta)
		var step := JUMP_SPEED * delta
		_off_head = _absorb(h, _raw_head, _off_head, step, k)
		_raw_head = h
		if _raw_pts.size() != pts.size():
			_raw_pts = pts.duplicate()
			_off_pts.resize(pts.size())
			_off_pts.fill(Vector3.ZERO)
		for i in pts.size():
			_off_pts[i] = _absorb(pts[i], _raw_pts[i], _off_pts[i], step, k)
			_raw_pts[i] = pts[i]
		var yaw := f.angle()
		_off_yaw *= k
		if _raw_yaw != INF:
			var dy := wrapf(yaw - _raw_yaw, -PI, PI)
			_off_yaw -= dy - clampf(dy, -JUMP_TURN * delta, JUMP_TURN * delta)
		_off_yaw = wrapf(_off_yaw, -PI, PI)
		_raw_yaw = yaw
	head = h + _off_head
	face = Vector2.from_angle(f.angle() + _off_yaw) if f.length_squared() > 0.0001 else f
	for i in mini(pts.size(), _off_pts.size()):
		pts[i] += _off_pts[i]


## The Pearl's drawn place, its snaps (into her claw, out of a hole) glided.
func glide_pearl(at: Vector3, delta: float) -> Vector3:
	if delta > 0.0:
		_off_pearl = _absorb(at, _raw_pearl, _off_pearl, PEARL_JUMP * delta, exp(-JUMP_RATE * delta))
		_raw_pearl = at
	return at + _off_pearl


## Forget the snaps (she is drawn by something else for a while).
func reset() -> void:
	_raw_head = Vector3.INF
	_raw_pts.clear()
	_raw_yaw = INF
	_off_head = Vector3.ZERO
	_off_yaw = 0.0


# --- Her entrance ------------------------------------------------------------------

## The track she rises along, top first: from her head's place at the top of
## the rise (bent over the rim, facing in), round the bend and straight down
## the column into the sea. Its points and their running lengths.
static func _track(out: Vector2) -> Array:
	var c := Vector3(out.x * INTRO_OUT, 0.0, out.y * INTRO_OUT)
	var inward := Vector3(-out.x, 0.0, -out.y)
	var pts: Array[Vector3] = []
	# The bend: a quarter circle from heading in (at the top) to heading up the column.
	var bend_c := c + inward * INTRO_BEND + Vector3(0, INTRO_PEAK - INTRO_BEND, 0)
	pts.append(bend_c + Vector3(0, INTRO_BEND, 0) + inward * 1.2)
	for k in 9:
		var a := PI * 0.5 * float(k) / 8.0
		pts.append(bend_c + Vector3(0, INTRO_BEND * cos(a), 0) - inward * INTRO_BEND * sin(a))
	pts.append(Vector3(c.x, INTRO_DEEP - 30.0, c.z))
	var lens := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		lens.append(lens[k - 1] + pts[k].distance_to(pts[k - 1]))
	return [pts, lens]


static func _on_track(tr: Array, s: float) -> Vector3:
	var pts: Array[Vector3] = tr[0]
	var lens: PackedFloat32Array = tr[1]
	var last := pts.size() - 1
	if s <= 0.0:
		return pts[0] + (pts[0] - pts[1]).normalized() * -s
	if s >= lens[last]:
		return pts[last] + (pts[last] - pts[last - 1]).normalized() * (s - lens[last])
	var k := clampi(lens.bsearch(s, true), 1, last)
	return pts[k - 1].lerp(pts[k], (s - lens[k - 1]) / maxf(lens[k] - lens[k - 1], 0.0001))


## Her entrance at e s into the countdown, over the sim's start pose (h, f,
## pts, changed in place): the results in head, face and pitch. 0 at its end.
func intro(e: float, h: Vector3, f: Vector2, pts: Array[Vector3], time: float) -> void:
	var out := Vector2(h.x, h.z).normalized() if Vector2(h.x, h.z).length() > 0.5 else Vector2(0, -1)
	var tr := _track(out)
	var lens: PackedFloat32Array = tr[1]
	var top_s := 0.0
	var deep_s := lens[lens.size() - 2] + (INTRO_PEAK - INTRO_BEND - INTRO_DEEP)
	# The head along the track: hidden in the sea, then a burst up that slows to the top.
	var u := clampf((e - INTRO_RISE) / (INTRO_TOP - INTRO_RISE), 0.0, 1.0)
	var s_head := lerpf(deep_s, top_s, 1.0 - pow(1.0 - u, 2.6))
	# At the top: a pull back as she draws breath, a lunge forward with the roar.
	var roar := clampf((e - INTRO_TOP) / (INTRO_SWOOP - INTRO_TOP), 0.0, 1.0)
	s_head += 0.9 * sin(PI * clampf(roar / 0.3, 0.0, 1.0)) - 1.2 * sin(PI * clampf((roar - 0.25) / 0.75, 0.0, 1.0))
	var inward := Vector2(-out.x, -out.y)
	var side := Vector3(-inward.y, 0.0, inward.x)
	var ih := _on_track(tr, s_head)
	var ipts: Array[Vector3] = []
	var gap := Rules.DRAGON_SEG_LEN
	for i in pts.size():
		var d := float(i + 1) * gap
		var p := _on_track(tr, s_head + d)
		# A serpent's S down the rising column.
		p += side * 0.7 * sin(d * 0.45 - time * 5.0) * smoothstep(0.0, 4.0, d)
		ipts.append(p)
	# Her chin: up the column as she rises, level over the rim, a little up for the roar.
	var tan := _on_track(tr, s_head - 0.5) - _on_track(tr, s_head + 0.5)
	var rise_pitch := atan2(tan.y, maxf(Vector2(tan.x, tan.z).length(), 0.001))
	# The swoop down to her start: the head first, her length following.
	var g := clampf((e - INTRO_SWOOP) / (INTRO_END - INTRO_SWOOP), 0.0, 1.0)
	var w0 := smoothstep(0.0, 0.6, g)
	head = ih.lerp(h, w0)
	face = inward.slerp(f.normalized(), w0) if f.length_squared() > 0.0001 else inward
	pitch = rise_pitch * (1.0 - w0)
	for i in pts.size():
		var lag := 0.4 * float(i + 1) / float(pts.size())
		var wi := smoothstep(lag, lag + 0.6, g)
		pts[i] = ipts[i].lerp(pts[i], wi)


## Whether the entrance is under way at e s into the countdown.
static func intro_on(e: float) -> bool:
	return e < INTRO_END


# --- Her defeat ----------------------------------------------------------------------

## Her body wound into a rising spiral round c (her head on top at c.y +
## height): the head's place, its heading in face, the points in pts.
func coil(c: Vector3, n: int, height: float, turn0: float, time: float, pts: Array[Vector3]) -> void:
	var r := 1.7
	var gap := Rules.DRAGON_SEG_LEN
	var length := float(n + 1) * gap
	var spin := 0.6 * time  # the coil turns slowly as it tightens
	var ang := turn0 + spin
	head = c + Vector3(cos(ang) * r * 0.6, height + 0.6, sin(ang) * r * 0.6)
	face = Vector2.from_angle(ang + PI * 0.5)
	pts.clear()
	for i in n:
		var d := float(i + 1) * gap
		var a := ang - d / r
		var rr := r * (1.0 + 0.25 * d / length)
		pts.append(c + Vector3(cos(a) * rr, height * (1.0 - d / length), sin(a) * rr))
