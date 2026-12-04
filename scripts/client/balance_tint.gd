class_name BalanceTint
extends RefCounted
## The flush of a shaken Fighter, pure presentation (client only): as their
## Balance falls their fur turns progressively redder, so anyone can see who is
## close to a Smash. Barely there while steady, clearly flushed around 30%,
## deep red with a slow throb near zero. One lives on each view (meta "tint").
##
## Only the fur materials (the view's meta "fur", already its own per view) are
## touched: their albedo is multiplied toward a warm red and a little red
## emission is added, so pale fur goes pink-red, dark fur picks up a dark red
## glow, green or blue fur swings partly toward a red of its own brightness,
## and the sash, eyes and club keep their colours.
##
## Per frame, after client.gd's _pose has set the fur's emission (its own flashes),
## update() eases the shown flush toward the Balance, adds a quick bright flush
## when a hit drains it, and adds its glow on top of that emission.

const START := 0.75          ## Balance fraction above which there is no flush at all
const CURVE := 1.3           ## how the flush builds below START (above 1: slow at first)
const FLUSH := Color(1.0, 0.42, 0.36)  ## the albedo multiplier at full flush
const FLUSH_MIX := 0.7       ## how far toward FLUSH the albedo goes at full flush
const HUE_MIX := 0.35        ## how far the fur's hue swings to a red of its own brightness at full flush (reddens green, blue fur)
const GLOW := Color(0.4, 0.04, 0.02)  ## red emission added at full flush (reddens dark fur)
const EASE_DOWN := 5.0       ## 1/s: the flush deepens after a hit (behind the hit flare)
const EASE_UP := 2.0         ## 1/s: and fades as Balance recovers
const HIT_FLARE := 0.18      ## seconds the bright flush of a hit takes to fade
const HIT_GLOW := Color(0.7, 0.12, 0.06)  ## its emission at the start
const THROB_BELOW := 0.2     ## Balance fraction under which the flush throbs
const THROB_RATE := 2.6      ## rad/s of the throb (about one beat every 2.4s)
const THROB_DEPTH := 0.35    ## how much of the glow the throb swings

var shown := 0.0             ## the flush on screen, 0..1
var balance := -1.0          ## the last Balance seen (< 0: none yet)
var flare := 0.0             ## seconds left of a hit's flare
var round_no := -1
var base: Array[Color] = []  ## each fur material's own albedo


static func of(view: Node3D) -> BalanceTint:
	if not view.has_meta("tint"):
		var t := BalanceTint.new()
		for m in view.get_meta("fur", []) as Array:
			t.base.append((m as StandardMaterial3D).albedo_color)
		view.set_meta("tint", t)
	return view.get_meta("tint")


## How flushed a fighter at this Balance (0..Rules.BALANCE_MAX) should look, 0..1.
static func flush_for(bal: float) -> float:
	var f := clampf(bal / Rules.BALANCE_MAX, 0.0, 1.0)
	return pow(clampf((START - f) / START, 0.0, 1.0), CURVE)


## bal: the fighter's Balance from the latest snapshot. rn: the Round number.
func update(view: Node3D, bal: float, rn: int, dt: float) -> void:
	var target := flush_for(bal)
	# A new Round (or anything that restores Balance at a stroke): start clean.
	if rn != round_no or balance < 0.0 or bal > balance + 20.0:
		round_no = rn
		shown = target
		flare = 0.0
	elif bal < balance - 0.5:
		flare = HIT_FLARE
	balance = bal
	shown += (target - shown) * (1.0 - exp(-(EASE_DOWN if target > shown else EASE_UP) * dt))
	flare = maxf(0.0, flare - dt)
	var now := Time.get_ticks_msec() * 0.001
	var throb := 1.0
	var f := clampf(bal / Rules.BALANCE_MAX, 0.0, 1.0)
	if f < THROB_BELOW:
		throb += THROB_DEPTH * (1.0 - f / THROB_BELOW) * sin(now * THROB_RATE)
	var mul := Color.WHITE.lerp(FLUSH, FLUSH_MIX * shown)
	var glow := GLOW * (shown * throb) + HIT_GLOW * pow(flare / HIT_FLARE, 2.0)
	var fur: Array = view.get_meta("fur", [])
	for i in mini(fur.size(), base.size()):
		var m := fur[i] as StandardMaterial3D
		var c := base[i]
		var l := c.get_luminance()
		var red := Color(minf(1.0, 0.15 + l * 1.5), l * 0.42, l * 0.36, c.a)
		m.albedo_color = Color(c.r * mul.r, c.g * mul.g, c.b * mul.b, c.a).lerp(red, HUE_MIX * shown)
		m.emission = m.emission + glow
