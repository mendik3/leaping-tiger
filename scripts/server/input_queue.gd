class_name InputQueue
extends RefCounted
## Orders one player's incoming input frames and hands the server one per tick.

const MAX_BUFFERED := 4

var buffer: Dictionary = {}  ## seq -> InputFrame
var next: int = -1
var last: InputFrame = InputFrame.new()
var ack: int = -1  ## highest seq the server has applied

func push(f: InputFrame) -> void:
	if next >= 0 and f.seq < next:
		return
	buffer[f.seq] = f
	if next < 0:
		next = f.seq

## The next frame, or a repeat of the last one if nothing new has arrived.
func pop() -> InputFrame:
	if buffer.is_empty():
		return last
	var keys: Array = buffer.keys()
	keys.sort()
	if keys.size() > MAX_BUFFERED:
		# The client got ahead (a burst of packets): skip to the newest frames.
		for k in keys.slice(0, keys.size() - 2):
			buffer.erase(k)
		keys = keys.slice(keys.size() - 2)
	if not buffer.has(next):
		next = int(keys[0])  # frames before it were lost
	last = buffer[next]
	buffer.erase(next)
	ack = next
	next += 1
	return last
