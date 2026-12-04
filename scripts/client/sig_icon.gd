class_name SigIcon
extends Control
## A round badge with an ink-and-cream picture of one animal's Signature
## (glossary: Signature), drawn from 2D primitives so it scales cleanly. Client
## only, look only. Set `animal`.

var animal: String = "":
	set(v):
		animal = v
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	if r < 2.0:
		return
	var c := size * 0.5
	draw_circle(c, r, UiStyle.GOLD)
	draw_circle(c, r * 0.88, UiStyle.LACQUER)
	var ink := UiStyle.CREAM
	var w := maxf(1.5, r * 0.09)
	# Work in a unit square centred on c: p(x, y) with x, y in -1..1.
	var u := r * 0.6
	var p := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	match animal:
		"panda":  # Rolling Ball: a ball with a spiral, and motion lines
			draw_arc(p.call(0.25, 0.0), u * 0.6, 0.0, TAU, 32, ink, w, true)
			_spiral(p.call(0.25, 0.0), u * 0.45, ink, w * 0.7)
			for k in 3:
				var y := -0.35 + 0.35 * k
				draw_line(p.call(-1.0, y), p.call(-0.5, y), ink, w * 0.8, true)
		"bear":  # Salmon Slam: a fish diving into the ground, impact rays
			draw_colored_polygon(PackedVector2Array([p.call(0.0, 0.2), p.call(0.28, -0.35), p.call(0.0, -0.85),
				p.call(-0.28, -0.35)]), ink)
			draw_colored_polygon(PackedVector2Array([p.call(0.0, -0.8), p.call(0.25, -1.05), p.call(-0.25, -1.05)]), ink)
			draw_line(p.call(-0.9, 0.55), p.call(0.9, 0.55), ink, w, true)
			for k in 5:
				var a := PI + PI * (0.1 + 0.2 * k)
				var d := Vector2(cos(a), sin(a))
				draw_line(p.call(0, 0.55) + d * u * 0.35, p.call(0, 0.55) + d * u * 0.6, ink, w * 0.7, true)
		"rhino":  # Stampede: a horn charging, speed lines behind
			draw_colored_polygon(PackedVector2Array([p.call(0.1, 0.45), p.call(0.95, 0.45), p.call(0.55, -0.6)]), ink)
			for k in 3:
				var y := -0.15 + 0.3 * k
				draw_line(p.call(-0.95, y), p.call(-0.15, y), ink, w * 0.8, true)
		"elephant":  # Trumpet: a horn mouth and sound waves
			draw_colored_polygon(PackedVector2Array([p.call(-0.95, -0.12), p.call(-0.35, -0.4), p.call(-0.35, 0.4),
				p.call(-0.95, 0.12)]), ink)
			for k in 3:
				draw_arc(p.call(-0.35, 0.0), u * (0.35 + 0.3 * k), -0.7, 0.7, 12, ink, w * 0.8, true)
		"tiger":  # Pounce: three claw slashes
			for k in 3:
				var x := -0.5 + 0.5 * k
				draw_line(p.call(x - 0.25, -0.75), p.call(x + 0.2, 0.75), ink, w * (1.2 - 0.15 * absf(k - 1)), true)
		"monkey":  # Backflip: a looping arrow
			draw_arc(c, u * 0.7, deg_to_rad(-200.0), deg_to_rad(60.0), 24, ink, w, true)
			var tip := c + Vector2(cos(deg_to_rad(60.0)), sin(deg_to_rad(60.0))) * u * 0.7
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-u * 0.35, -u * 0.05), tip + Vector2(u * 0.1, -u * 0.35),
				tip + Vector2(u * 0.05, u * 0.2)]), ink)
		"crane":  # Rooted Stance: one leg standing, roots spreading
			draw_circle(p.call(0.0, -0.55), u * 0.28, ink)
			draw_line(p.call(0.0, -0.3), p.call(0.0, 0.55), ink, w, true)
			for k in 3:
				var x := -0.6 + 0.6 * k
				draw_line(p.call(0.0, 0.55), p.call(x, 0.95), ink, w * 0.7, true)
		"kangaroo":  # Tail Kick: a kick hitting a burst
			draw_line(p.call(-0.9, 0.6), p.call(0.15, -0.05), ink, w * 1.6, true)
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector2(cos(a), sin(a))
				draw_line(p.call(0.45, -0.25) + d * u * 0.15, p.call(0.45, -0.25) + d * u * (0.45 if k % 2 == 0 else 0.3),
					ink, w * 0.7, true)
		"rabbit":  # Burrow: a mound with flying dirt
			draw_colored_polygon(_dome(p.call(0.0, 0.55), u * 0.85, u * 0.6), ink)
			for d: Vector2 in [Vector2(-0.6, -0.4), Vector2(-0.15, -0.75), Vector2(0.4, -0.6), Vector2(0.75, -0.25)]:
				draw_circle(p.call(d.x, d.y), u * 0.09, ink)
		"mouse":  # Scurry: a quick dot with speed lines
			draw_circle(p.call(0.5, 0.0), u * 0.3, ink)
			for k in 4:
				var y := -0.45 + 0.3 * k
				draw_line(p.call(-0.95, y), p.call(0.05 - 0.15 * absf(k - 1.5), y), ink, w * 0.7, true)
		"frog":  # Tongue Lash: a tongue curling out and back
			draw_arc(p.call(-0.1, 0.0), u * 0.55, deg_to_rad(200.0), deg_to_rad(380.0), 20, ink, w * 1.2, true)
			draw_circle(p.call(0.45, 0.2), u * 0.2, ink)
			draw_circle(p.call(-0.65, -0.15), u * 0.16, ink)
		"duck":  # Flap: a wing and an upward arrow
			for k in 3:
				draw_arc(p.call(-0.2, 0.3), u * (0.35 + 0.25 * k), deg_to_rad(190.0), deg_to_rad(290.0), 12, ink, w * 0.8, true)
			draw_line(p.call(0.55, 0.7), p.call(0.55, -0.6), ink, w, true)
			draw_colored_polygon(PackedVector2Array([p.call(0.55, -0.95), p.call(0.85, -0.5), p.call(0.25, -0.5)]), ink)
		_:
			draw_circle(c, u * 0.3, ink)


func _spiral(at: Vector2, radius: float, colour: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for k in 40:
		var f := float(k) / 39.0
		var a := f * TAU * 1.6
		pts.append(at + Vector2(cos(a), sin(a)) * radius * f)
	draw_polyline(pts, colour, width, true)


func _dome(base: Vector2, half_width: float, height: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 17:
		var a := PI + PI * float(k) / 16.0
		pts.append(base + Vector2(cos(a) * half_width, sin(a) * height))
	return pts
