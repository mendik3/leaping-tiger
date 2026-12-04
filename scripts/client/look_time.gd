class_name LookTime
extends RefCounted
## The clock for looks that run on wall time (a victory dance, a wiggle, a
## shimmer): seconds since start. Normally the real clock; while a trailer
## shot is recorded with Movie Maker (TrailerDirector, TrailerCard) it is the
## recording's own clock instead, advanced frame by frame, so those looks keep
## pace with everything else however fast or slow the frames are rendered.
## Client only, look only.

## Seconds of the recording, or -1 to use the real clock.
static var movie_clock: float = -1.0


static func now() -> float:
	return movie_clock if movie_clock >= 0.0 else Time.get_ticks_msec() * 0.001


## Movie Maker: from now on the clock moves only by advance().
static func start_movie() -> void:
	movie_clock = 0.0


static func advance(delta: float) -> void:
	if movie_clock >= 0.0:
		movie_clock += delta
