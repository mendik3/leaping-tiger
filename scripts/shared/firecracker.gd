class_name Firecracker
extends GongBall
## A bundle of firecrackers on the Shadow Puppet Stage (PuppetStage): a
## strike target like the Gong Golf ball, so a Swing, projectile, Signature
## strike or Shockwave golfs it through the same code (GongBall.apply_hit and
## launch), and RoundSim announces each hit as "firecracker_hit". Its Hazard
## owns its flight and its burst.

## Golfed: its fuse is burning and it bursts where it comes down.
var lit := false
## Seconds of fuse left once lit (Rules.PUPPET_FC_FUSE).
var fuse := 0.0
## It has left the boards since it was lit, so landing bursts it.
var flew := false
## Once lit, where it will burst (on the boards, or in the air if its fuse
## runs out first) and in how many seconds; land_in < 0: it will drop past
## the rim unburst. PuppetStage.predict() works it out at the end of every
## round_step from its flight so far, for the view's landing marker.
var land := Vector3.ZERO
var land_in := 0.0
## Its velocity next tick as the prediction foresaw it: a lit bundle is only
## predicted again once its flight differs (struck again, held, a puddle).
var land_vel := Vector3.ZERO


func _init() -> void:
	lofts = true
	lob_lift = Rules.PROP_LOB_LIFT
	chip_keep = Rules.PROP_LOB_FLAT_KEEP
	hit_event = "firecracker_hit"


func stat(key: String) -> float:
	if key == "radius":
		return Rules.PUPPET_FC_RADIUS
	return super.stat(key)


## As the Gong Golf ball, but every golf hop leaves the boards
## (Rules.PUPPET_FC_MIN_LIFT): a bundle flies and bursts where it lands.
func apply_hit(dir: Vector2, swing_charge: float, power: float, drain_mult := 1.0, lift_mult := 1.0,
		turned_back := false, arena_radius := Rules.ARENA_RADIUS) -> bool:
	var hit := super.apply_hit(dir, swing_charge, power, drain_mult, lift_mult, turned_back, arena_radius)
	if hit:
		vel.y = maxf(vel.y, Rules.PUPPET_FC_MIN_LIFT)
	return hit
