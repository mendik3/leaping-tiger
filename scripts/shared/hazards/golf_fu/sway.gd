class_name GolfFuSway
extends RefCounted
## A railless deck that sways (the dragon's back as the stone dragon breathes;
## the see-saw rocked by the bell hung under its pivot): a pure function of
## the hole's clock, no state. Each cycle it lies calm for a while, then rolls
## once to one side, pushing fighters on its void span across it (Fighter.step,
## through the family's fighter_drift: client prediction replays it), the
## side alternating each cycle. A walker who steps on at the start of the
## calm, or steers against the push, crosses; one who walks on mid-roll is
## pushed off. Balls are not pushed.
## Data: Vector4(cycle s, calm s, top push m/s, phase s), Rules.GOLF_FU_*_SWAY.


## The push across the deck at time t (m/s; + to the deck's right, its
## direction turned a quarter clockwise seen from above): 0 in the calm, then
## top x sin over the roll.
static func push(sway: Vector4, t: float) -> float:
	if sway.x <= 0.0 or sway.z == 0.0:
		return 0.0
	var at := t + sway.w
	var u := fposmod(at, sway.x)
	if u < sway.y:
		return 0.0
	var side := 1.0 if posmod(floori(at / sway.x), 2) == 0 else -1.0
	return side * sway.z * sin(PI * (u - sway.y) / (sway.x - sway.y))


## Seconds of calm left at time t (0 while it rolls).
static func calm_left(sway: Vector4, t: float) -> float:
	if sway.x <= 0.0 or sway.z == 0.0:
		return INF
	var u := fposmod(t + sway.w, sway.x)
	return sway.y - u if u < sway.y else 0.0


## The deck's right (unit) for a piece running along `dir`.
static func right_of(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


## How far the deck leans at time t, -1..1 (for its look).
static func lean(sway: Vector4, t: float) -> float:
	return push(sway, t) / sway.z if sway.z != 0.0 else 0.0
