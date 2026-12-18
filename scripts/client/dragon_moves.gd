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
const JUMP_TURN := 7.0     ## rad/s her heading turns at most
const TURN_RATE := 14.0    ## /s her heading eases onto the sim's
const SLAM_CATCH := 0.08  ## s after a slam starts that further snaps join it
const RETURN_SPEED := 32.0  ## m/s at most the glided difference closes at
const JUMP_RATE := 11.0    ## /s the glided difference eases away

## Her entrance, s into the countdown (Rules.COUNTDOWN is 3 s; on a first
## Round the match camera flies in through the mist and shows the floor from
## about 1.3 s, settling by 2.2 s). It plays where that camera looks: she
## bursts up out of the Sea of Clouds just past the rim on her tail's side
## (the far left), rears over the rim to roar at the fighters, then swoops
## away along her path onto her start (high over the far rim), arriving as
## the fight starts. Her Intro clip (dragon.py) is keyed to these times.
const INTRO_RISE := 1.0    ## she starts up out of the sea
const INTRO_TOP := 1.75    ## her head at the top of the rise
const INTRO_ROAR := 1.95   ## the roar (a breath drawn before it)
const INTRO_SWOOP := 2.45  ## the roar done, she swoops off onto her start
const INTRO_END := 3.0     ## at her start pose as the fight starts
const INTRO_OUT := 17.5    ## m from the centre she rises, just past the rim
const INTRO_TURN := -0.45   ## rad her rise spot is turned from her tail's side toward the far rim (less: toward the camera, clear of the HUD)
const INTRO_DEEP := -34.0  ## where her head starts, down in the sea (its top is at -26)
const INTRO_PEAK := 4.5    ## m: her head's height at the top of the rise
const INTRO_BEND := 2.6    ## m: the radius she bends over the rim with
const INTRO_CUE := 1.35    ## the roar sound's start: its roar (0.6 to 1.4 s in) over her Intro clip's roar

var head := Vector3.ZERO
var face := Vector2.RIGHT
var pitch := 0.0          ## rad of chin-up the entrance adds to her head
var _raw_head := Vector3.INF
var _off_head := Vector3.ZERO
var _raw_pts: Array[Vector3] = []
var _off_pts: Array[Vector3] = []
var _raw_yaw := INF
var _raw_pearl := Vector3.INF
var _off_pearl := Vector3.ZERO
## A slam (slam()): the snap the glide had absorbed, eased out on its own
## clock instead, the head first and the tail last.
var _slam_t := -1.0
var _slam_head := Vector3.ZERO
var _slam_pts: Array[Vector3] = []
var _slam_for := Vector2.ZERO   ## s the head's and the tail's share take


## The difference a move faster than max_step makes, added to off (which
## first eases toward zero by k): off keeps the drawn place continuous.
static func _absorb(raw: Vector3, last: Vector3, off: Vector3, max_step: float, k: float) -> Vector3:
	# (Eased away, but never faster than RETURN_SPEED: a big snap travels, it doesn't whip.)
	off -= (off * (1.0 - k)).limit_length(RETURN_SPEED * max_step / JUMP_SPEED)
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
		# Her heading follows the sim's eased (fast when far off, settling when
		# near) and never faster than JUMP_TURN: no snapped turns.
		var yaw := f.angle()
		if _raw_yaw == INF or f.length_squared() < 0.0001:
			_raw_yaw = yaw
		else:
			var dy := wrapf(yaw - _raw_yaw, -PI, PI)
			_raw_yaw = wrapf(_raw_yaw + clampf(dy * (1.0 - exp(-TURN_RATE * delta)), -JUMP_TURN * delta, JUMP_TURN * delta), -PI, PI)
	head = h + _off_head
	face = Vector2.from_angle(_raw_yaw) if f.length_squared() > 0.0001 and _raw_yaw != INF else f
	for i in mini(pts.size(), _off_pts.size()):
		pts[i] += _off_pts[i]
	if _slam_t >= 0.0:
		if _slam_t < SLAM_CATCH:
			# The rest of the snap still coming in (between two snapshots) joins the slam.
			_slam_head += _off_head
			_off_head = Vector3.ZERO
			for i in mini(_slam_pts.size(), _off_pts.size()):
				_slam_pts[i] += _off_pts[i]
				_off_pts[i] = Vector3.ZERO
		_slam_t += delta
		var n := maxi(1, _slam_pts.size())
		head += _slam_head * (1.0 - _ease_out(_slam_t / _slam_for.x))
		for i in mini(pts.size(), _slam_pts.size()):
			var dur := lerpf(_slam_for.x, _slam_for.y, float(i + 1) / float(n))
			pts[i] += _slam_pts[i] * (1.0 - _ease_out(_slam_t / dur))
		if _slam_t > _slam_for.y:
			_slam_t = -1.0


## Out of a snap the sim just made (the glide has absorbed it this frame):
## the head travels it in head_s, her length in up to tail_s, eased (a crash
## slamming her body down onto its bridge, head to tail, not a 0.1 s pop).
func slam(head_s: float, tail_s: float) -> void:
	_slam_head = _off_head
	_off_head = Vector3.ZERO
	_slam_pts = _off_pts.duplicate()
	_off_pts.fill(Vector3.ZERO)
	_slam_for = Vector2(head_s, tail_s)
	_slam_t = 0.0


static func _ease_out(u: float) -> float:
	var k := clampf(u, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)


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


# --- Her entrance ------------------------------------------------------------------

var rise_at := Vector3.ZERO   ## where her column breaks the floor's height
var rise_in := Vector2.ZERO   ## the way she faces over the rim (toward the floor)
var _itrack: Array = []       ## the entrance's path, head end first: [points, running lengths]
var _itrack_s := 0.0          ## arc length of the top of the rise along it
var _ideep_s := 0.0           ## arc length of her head's start, deep in the sea


## Her path for the entrance, head end first: from her start head (h, facing
## f) back along a swoop to the top of her rise, round the bend over the rim
## and straight down the column into the sea.
func _build_track(h: Vector3, f: Vector2) -> void:
	var fn := f.normalized() if f.length_squared() > 0.0001 else Vector2.RIGHT
	var tail := -fn
	var far := Vector2(h.x, h.z).normalized() if Vector2(h.x, h.z).length() > 0.5 else Vector2(0, -1)
	# Her tail's side, turned a little toward the far rim she starts over.
	var turn := INTRO_TURN * signf(tail.cross(far)) if absf(tail.cross(far)) > 0.01 else INTRO_TURN
	var out := tail.rotated(turn)
	rise_in = -out
	rise_at = Vector3(out.x * INTRO_OUT, 0.0, out.y * INTRO_OUT)
	var inward := Vector3(rise_in.x, 0.0, rise_in.y)
	var top := rise_at + inward * (INTRO_BEND + 1.0) + Vector3(0, INTRO_PEAK, 0)
	var pts: Array[Vector3] = []
	# The swoop, from her start head back to the top (a cubic: leaving the top
	# the way she faces over the rim, up a little, arriving along her heading).
	var c0 := h
	var c1 := h - Vector3(fn.x, 0.0, fn.y) * 9.0
	var c2 := top + inward * 6.0 + Vector3(0, 2.5, 0)
	var c3 := top
	for k in 24:
		var u := float(k) / 24.0
		var v := 1.0 - u
		pts.append(c0 * v * v * v + c1 * 3.0 * v * v * u + c2 * 3.0 * v * u * u + c3 * u * u * u)
	pts.append(top)
	var top_k := pts.size() - 1
	# The bend: a quarter circle from heading inward (at the top) to heading up the column.
	var bend_c := rise_at + inward * INTRO_BEND + Vector3(0, INTRO_PEAK - INTRO_BEND, 0)
	pts.append(bend_c + Vector3(0, INTRO_BEND, 0))
	for k in range(1, 9):
		var a := PI * 0.5 * float(k) / 8.0
		pts.append(bend_c + Vector3(0, INTRO_BEND * cos(a), 0) - inward * INTRO_BEND * sin(a))
	pts.append(Vector3(rise_at.x, INTRO_DEEP - 30.0, rise_at.z))
	var lens := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		lens.append(lens[k - 1] + pts[k].distance_to(pts[k - 1]))
	_itrack = [pts, lens]
	_itrack_s = lens[top_k]
	_ideep_s = lens[top_k + 9] + (INTRO_PEAK - INTRO_BEND - INTRO_DEEP)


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
## pts, changed in place): the results in head, face and pitch. Nothing moves
## faster than a swoop and the last frame is the sim's pose.
func intro(e: float, h: Vector3, f: Vector2, pts: Array[Vector3], time: float) -> void:
	if _itrack.is_empty():
		_build_track(h, f)
	# The head along the track: hidden in the sea, then a burst up that slows to the top...
	var u := clampf((e - INTRO_RISE) / (INTRO_TOP - INTRO_RISE), 0.0, 1.0)
	var s_head := lerpf(_ideep_s, _itrack_s, 1.0 - pow(1.0 - u, 2.4))
	# ...a pull back as she draws breath, a lunge at the fighters with the roar...
	var br := clampf((e - INTRO_TOP) / (INTRO_ROAR - INTRO_TOP), 0.0, 1.0)
	var ro := clampf((e - INTRO_ROAR) / (INTRO_SWOOP - INTRO_ROAR), 0.0, 1.0)
	s_head += 0.8 * sin(PI * 0.5 * br) * (1.0 - smoothstep(0.0, 0.25, ro)) - 1.3 * sin(PI * smoothstep(0.0, 1.0, ro))
	# ...and the swoop: off along the track onto her start, easing in and out.
	var g := clampf((e - INTRO_SWOOP) / (INTRO_END - INTRO_SWOOP), 0.0, 1.0)
	var sw := g * g * (3.0 - 2.0 * g)
	s_head = lerpf(s_head, 0.0, sw)
	var side := Vector3(-rise_in.y, 0.0, rise_in.x)
	var gap := Rules.DRAGON_SEG_LEN
	head = _on_track(_itrack, s_head)
	# The last stretch of the swoop settles her length onto the sim's (her
	# body lies along the swoop's curve, near but not on it).
	var settle := smoothstep(0.55, 1.0, g)
	for i in pts.size():
		var d := float(i + 1) * gap
		var p := _on_track(_itrack, s_head + d)
		# A serpent's S down the rising column, gone by the time she swoops.
		var in_column := smoothstep(_itrack_s, _itrack_s + 3.0, s_head + d)
		p += side * 0.6 * sin(d * 0.5 - time * 5.0) * in_column * (1.0 - sw)
		pts[i] = p.lerp(pts[i], settle)
	var ahead := _on_track(_itrack, s_head - 0.6)
	var behind := _on_track(_itrack, s_head + 0.6)
	var tan := ahead - behind
	var fl := Vector2(tan.x, tan.z)
	if fl.length() < 0.05:
		fl = rise_in  # straight up the column: she faces over the rim
	var fwant := fl.normalized()
	face = fwant.slerp(f.normalized(), settle) if f.length_squared() > 0.0001 else fwant
	# Her chin up the column, level over the rim.
	pitch = atan2(tan.y, maxf(Vector2(tan.x, tan.z).length(), 0.001)) * (1.0 - settle)
	head = head.lerp(h, settle)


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
