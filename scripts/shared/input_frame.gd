class_name InputFrame
extends RefCounted
## What one player is doing during one tick. Buttons are "held" flags; presses
## and releases are worked out by the fighter, so a repeated or replayed frame
## never fires the same action twice.

var seq: int = 0
var move: Vector2 = Vector2.ZERO  ## x = world x, y = world z
var aim: Vector2 = Vector2.ZERO   ## direction on the ground; zero = keep facing
var swing: bool = false
var dodge: bool = false
var parry: bool = false
var signature: bool = false


func to_array() -> Array:
	var buttons := int(swing) | (int(dodge) << 1) | (int(parry) << 2) | (int(signature) << 3)
	return [seq, move.x, move.y, aim.x, aim.y, buttons]


static func from_array(a: Array) -> InputFrame:
	if a.size() < 6:
		return null
	var f := InputFrame.new()
	f.seq = int(a[0])
	f.move = Vector2(float(a[1]), float(a[2])).limit_length(1.0)
	var aim_raw := Vector2(float(a[3]), float(a[4]))
	f.aim = aim_raw.normalized() if aim_raw.length_squared() > 0.0001 else Vector2.ZERO
	var buttons := int(a[5])
	f.swing = buttons & 1 != 0
	f.dodge = buttons & 2 != 0
	f.parry = buttons & 4 != 0
	f.signature = buttons & 8 != 0
	return f
