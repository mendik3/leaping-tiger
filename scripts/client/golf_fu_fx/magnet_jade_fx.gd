class_name MagnetJadeFx
extends GolfFuFx
## Magnet jade's pull field (client only, look only): jade rings flow inward
## across the floor to the charm, stronger near it, over the whole radius it
## pulls in; a ball inside the radius trails jade motes drawn towards the
## charm; a ball bumping the charm flashes it.
##
##   var fx := MagnetJadeFx.new(); view.add_child(fx)
##   fx.attach(magnet, 4.5)              # GolfFuProps.magnet_jade(radius)'s root, in the
##                                       # tree: the field round it, and its pearl glows
##                                       # while a ball is pulled
##   fx.setup(charm, floor_y, 4.5)       # or: the charm's centre, floor height, radius
##   fx.pull(ball_id, at)                # every frame a ball is inside the radius (its
##                                       # centre); not refreshed for 0.2 s, it stops
##   fx.bump(at)                         # one-shot: a ball hit the charm at `at`
##
## Budget: the field 1 draw; each pulled ball 6 motes a second (4 at most);
## a bump 6 bits, 1 ring, 1 glow.

const JADE := Color("5fd0a0")
const JADE_DEEP := Color("2f8a6a")
const JADE_PALE := Color("c8f5e0")
const PULLS := 4
const TIMEOUT := 0.2

const FIELD := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.37, 0.82, 0.63, 1.0);
uniform vec4 pale : source_color = vec4(0.78, 0.96, 0.88, 1.0);
uniform float flash = 0.0;
uniform float caught = 0.0;
%s
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rag = (noise(vec2(ang * 3.0, r * 4.0 + TIME * 0.5)) - 0.5) * 0.08;
	// Rings flowing inward: 4 across the radius, moving to the middle.
	float w = fract((r + rag) * 4.0 + TIME * (0.9 + 0.6 * caught));
	float band = smoothstep(0.0, 0.12, w) * (1.0 - smoothstep(0.22, 0.4, w));
	float brush = smoothstep(0.25, 0.6, noise(vec2(ang * 5.0, r * 2.0 - TIME)));
	float inside = 1.0 - smoothstep(0.88, 1.0, r);
	float near = 1.0 - r;
	float a = band * (0.18 + 0.4 * near) * mix(0.6, 1.0, brush) * inside;
	a += (1.0 - smoothstep(0.0, 0.3, r)) * (0.25 + flash * 0.6);
	a += (1.0 - smoothstep(0.93, 1.0, r)) * smoothstep(0.86, 0.93, r) * 0.25 * brush;
	ALBEDO = lin(mix(tint.rgb, pale.rgb, near * 0.5 + flash * 0.4));
	ALPHA = clamp(a, 0.0, 1.0);
}
"""


class Pull:
	var at := Vector3.ZERO
	var since := 0.0
	var owed := 0.0


var charm := Vector3.ZERO
var radius := 4.5
var floor_y := 0.0
var _field: MeshInstance3D
var _mat: ShaderMaterial
var _flash := 0.0
var _pulls: Dictionary = {}  ## ball id -> Pull (ids 0 or more)
var _pearl_mat: StandardMaterial3D
var _pearl_rest := 0.0
var _caught := 0.0


func attach(magnet: Node3D, pull_radius := 4.5) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * magnet.global_transform
	setup(t * Vector3(0, 0.9, 0), t.origin.y, pull_radius)
	_pearl_mat = magnet.get_meta("pearl_mat", null) as StandardMaterial3D
	_pearl_rest = _pearl_mat.emission_energy_multiplier if _pearl_mat != null else 0.0
	place(charm, radius + 4.0)


func setup(charm_at: Vector3, ground_y: float, pull_radius := 4.5) -> void:
	charm = charm_at
	floor_y = ground_y
	radius = pull_radius
	if _field != null:
		_field.queue_free()
	_mat = overlay_material(FIELD)
	_field = disc(Vector3(charm.x, floor_y + 0.04, charm.z), radius, _mat)
	place(charm, radius + 4.0)


func pull(ball_id: int, at: Vector3) -> void:
	if not _pulls.has(ball_id):
		if _pulls.size() >= PULLS:
			return
		_pulls[ball_id] = Pull.new()
	var p: Pull = _pulls[ball_id]
	p.at = at
	p.since = 0.0


func bump(at: Vector3) -> void:
	_need_place()
	_flash = 1.0
	var out := Vector3(at.x - charm.x, 0, at.z - charm.z).normalized()
	ring(Vector3(charm.x, floor_y + 0.06, charm.z), Color(JADE_PALE, 0.9), 0.5, 1.8, 0.3, 0.35)
	glow(at, Color(JADE_PALE, 0.85), 0.8, 1.6, 0.18)
	spray("dot", 6, at, out + Vector3.UP * 0.5, 1.0, 2.0, 3.5, 0.4, 0.13, [JADE, JADE_PALE], 5.0, 1.0)


func _reset() -> void:
	_pulls.clear()
	_flash = 0.0


func _tick(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 3.0)
	if _mat != null:
		_mat.set_shader_parameter("flash", _flash)
	_caught = move_toward(_caught, 0.0 if _pulls.is_empty() else 1.0, delta * 4.0)
	if _mat != null:
		_mat.set_shader_parameter("caught", _caught)
	if _pearl_mat != null:
		_pearl_mat.emission_energy_multiplier = _pearl_rest + 2.0 * _caught + 3.0 * _flash
	if _pulls.is_empty():
		return
	var gone := -1
	for id: int in _pulls:
		var p: Pull = _pulls[id]
		p.since += delta
		if p.since > TIMEOUT:
			gone = id
			continue
		var to := charm - p.at
		var near := clampf(1.0 - Vector2(to.x, to.z).length() / radius, 0.0, 1.0)
		p.owed += delta * (3.0 + 6.0 * near) * GameSettings.particle_density()
		while p.owed >= 1.0:
			p.owed -= 1.0
			var from := p.at + _cone(Vector3.ZERO, PI) * 0.45
			bit("dot", from, (charm - from).normalized() * _rng.randf_range(1.5, 3.0), 0.5, 0.12,
				JADE if _rng.randf() < 0.6 else JADE_PALE, 0.0, 1.0, 0.12)
	if gone >= 0:
		_pulls.erase(gone)
