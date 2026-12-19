class_name GolfFuHiddenBalls
extends RefCounted
## Hides the balls riding inside a gimmick (a trap lantern, the dragon) in
## the hole's view, each view hiding only what it hid (client only).


## Shows or hides ball `target` (its GongBall id) in the hole view; `mine`
## holds the ones this view hid, so it shows only those again.
static func set_hidden(hole_view: Node3D, mine: Dictionary, target: int, hide: bool) -> void:
	var ball := (hole_view.get("ball_targets") as Dictionary).get(target) as Node3D
	if ball == null:
		return
	if hide:
		ball.visible = false
		mine[target] = true
	elif mine.has(target):
		ball.visible = true
		mine.erase(target)
