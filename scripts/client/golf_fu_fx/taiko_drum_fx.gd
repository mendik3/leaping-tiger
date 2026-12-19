class_name TaikoDrumFx
extends GolfFuFx
## The taiko drum's moments (client only, look only): its crest glowing just
## before it throws, and on a bounce the skin denting and wobbling, a shockwave
## ring rolling off the rim and dust kicked up round its foot.
##
##   var fx := TaikoDrumFx.new(); view.add_child(fx)
##   fx.setup(skin_centre, radius, ground_y)   # optional: draws the dentable skin
##   fx.crest(0.45)                            # glow builds over 0.45 s
##   fx.bounce(contact_point, 1.0)             # ring, dust, skin dent
##
## setup() draws the drum's skin as its own disc (cream hide, a red mitsudomoe
## crest, a ring of tacks) so it can dent; hide the model's top face, or pass
## the model's skin node as `skin_node` to have it squashed instead (draw_skin
## false). bounce() and crest() also work without setup().
## Budget: at most 22 bits a bounce (dust puffs 14, motes 8), 2 rings, 2 glows.

const DENT_DEPTH := 0.16  ## m the middle of the skin sinks at a full bounce
const WOBBLE := 0.55  ## s the skin keeps wobbling
const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")
const CREST := Color("b8322a")

const SKIN := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float dent = 0.0;
uniform float ripple = 10.0;
uniform float depth = 0.16;
uniform float radius = 1.0;
uniform float glow = 0.0;
uniform vec4 hide : source_color = vec4(0.94, 0.88, 0.74, 1.0);
uniform vec4 crest : source_color = vec4(0.72, 0.2, 0.16, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.85, 0.35, 1.0);
varying float sink;
%s
float comma(vec2 p, float a) {
	// One tomoe: a round head and a tail sweeping round and thinning.
	float r = length(p);
	float th = atan(p.y, p.x);
	vec2 h = vec2(cos(a), sin(a)) * 0.36;
	float head = 1.0 - smoothstep(0.17, 0.19, length(p - h));
	float phi = mod(a - th, 6.2831853);
	float along = clamp(phi / 2.1, 0.0, 1.0);
	float centre = 0.36 + 0.14 * along;
	float w = 0.18 * (1.0 - along);
	float tail = (1.0 - smoothstep(w - 0.02, w, abs(r - centre))) * step(phi, 2.1);
	return max(head, tail);
}
void vertex() {
	float r = clamp(length(VERTEX.xz), 0.0, 1.0);
	float bowl = 1.0 - r * r;
	float wave = sin(r * 16.0 - ripple * 34.0) * exp(-ripple * 6.0) * (1.0 - r) * 0.35;
	sink = dent * bowl + wave * dent;
	VERTEX.y -= sink * depth;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = 0.0;
	for (int k = 0; k < 3; k++) {
		t = max(t, comma(p, float(k) * 2.0943951 + 1.2));
	}
	float grain = noise(p * 9.0) * 0.06;
	vec3 skin = hide.rgb * (0.96 + grain) * (1.0 - 0.22 * sink);
	skin *= 1.0 - 0.18 * smoothstep(0.8, 0.98, r);
	// Tacks round the rim.
	float a = atan(p.y, p.x);
	float tack = 1.0 - smoothstep(0.025, 0.04, length(vec2(r - 0.93, (fract(a * 24.0 / 6.2831853) - 0.5) * 0.24)));
	vec3 c = mix(skin, lin(vec3(0.16, 0.12, 0.1)), tack);
	vec3 ink = mix(crest.rgb, hot.rgb * (1.0 + glow), glow);
	c = mix(c, ink, t * (0.92 + 0.08 * grain));
	// The glow bleeds round the crest.
	c += hot.rgb * glow * glow * 0.35 * (1.0 - smoothstep(0.0, 0.75, r));
	ALBEDO = c;
}
"""

static var _skin_shader: Shader
static var _skin_mesh: ArrayMesh

var centre := Vector3.ZERO
var radius := 1.0
var ground_y := 0.0
var skin_node: Node3D  ## the model's skin, squashed on a bounce (if no own skin)
var _skin: MeshInstance3D
var _skin_mat: ShaderMaterial
var _skin_rest := Vector3.ONE
var _halo: MeshInstance3D
var _dent := 0.0
var _since := 10.0  ## s since the last bounce
var _power := 1.0
var _crest_lead := 0.0
var _crest_t := -1.0  ## s into the crest build, or -1


func setup(skin_centre: Vector3, drum_radius: float, floor_y: float, skin: Node3D = null,
		draw_skin := true) -> void:
	centre = skin_centre
	radius = drum_radius
	ground_y = floor_y
	skin_node = skin
	if skin_node != null:
		_skin_rest = skin_node.scale
	if draw_skin:
		_build_skin()
	_halo = _soft(self, true, Color(GOLD, 0.0))
	_halo.position = centre + Vector3.UP * 0.25
	_halo.scale = Vector3.ONE * radius * 2.2


## The crest lights up over `lead` seconds, then blazes until bounce() (or
## fades if no bounce comes within 0.4 s).
func crest(lead := 0.45) -> void:
	_crest_lead = maxf(lead, 0.05)
	_crest_t = 0.0


## The drum throws whatever landed on it: the skin dents (power 0..1+), a
## shockwave ring rolls off the rim, dust kicks up round the foot, and motes
## jump off the skin at `at` (the contact point).
func bounce(at: Vector3, power := 1.0) -> void:
	_power = clampf(power, 0.3, 1.5)
	_dent = 1.0
	_since = 0.0
	_crest_t = -1.0
	var top := centre if _skin != null or skin_node != null else at
	var r := radius if _skin != null or skin_node != null else 0.9
	# Shockwave: a cream ensō off the rim and a dimmer one along the ground.
	ring(top + Vector3.UP * 0.06, Color(CREAM, 0.95), r * 0.9, r * (2.6 + _power), 0.42, 0.35)
	ring(Vector3(top.x, (ground_y if _skin != null else at.y) + 0.05, top.z), Color(DUST, 0.75), r * 1.05,
		r * (3.4 + _power), 0.6, 0.55)
	glow(top + Vector3.UP * 0.3, Color(GOLD, 0.7), r * 1.6, r * 3.2, 0.22)
	# Dust round the foot, blown outward and rising a little.
	var foot := Vector3(top.x, (ground_y if _skin != null else at.y) + 0.12, top.z)
	var n := _count(int(14 * _power))
	for i in n:
		var a := TAU * (float(i) + _rng.randf() * 0.6) / n
		var out := Vector3(cos(a), 0, sin(a))
		bit("puff", foot + out * r * 1.05, out * _rng.randf_range(2.2, 3.6) + Vector3.UP * _rng.randf_range(0.4, 1.2),
			_rng.randf_range(0.6, 0.9), _rng.randf_range(0.45, 0.65), Color(DUST if i % 3 else DUST_DARK, 0.7), -0.4,
			3.2, 0.0, 2.0)
	# Motes jumping off the skin where it was hit.
	spray("dot", 8, at + Vector3.UP * 0.05, Vector3.UP, 0.7, 2.5, 5.0, 0.45, 0.07, [CREAM, GOLD], 9.0, 1.0, 0.08)


func _reset() -> void:
	_crest_t = -1.0
	_since = 10.0


func _build_skin() -> void:
	if _skin_shader == null:
		_skin_shader = Shader.new()
		_skin_shader.code = SKIN % LIN
		# A disc of unit radius in rings, so it can dent smoothly; UV over it.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings := 10
		var segs := 40
		for i in rings:
			for j in segs:
				var r0 := float(i) / rings
				var r1 := float(i + 1) / rings
				var a0 := TAU * j / segs
				var a1 := TAU * (j + 1) / segs
				var quad: Array[Vector3] = [Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a0) * r1, 0, sin(a0) * r1),
					Vector3(cos(a1) * r1, 0, sin(a1) * r1), Vector3(cos(a1) * r0, 0, sin(a1) * r0)]
				for k: int in [0, 2, 1, 0, 3, 2]:
					var v := quad[k]
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(v.x, v.z) * 0.5 + Vector2(0.5, 0.5))
					st.add_vertex(v)
		_skin_mesh = st.commit()
	_skin_mat = ShaderMaterial.new()
	_skin_mat.shader = _skin_shader
	_skin_mat.set_shader_parameter("depth", DENT_DEPTH)
	_skin = MeshInstance3D.new()
	_skin.mesh = _skin_mesh
	_skin.material_override = _skin_mat
	_skin.position = centre + Vector3.UP * 0.005
	_skin.scale = Vector3(radius, 1.0, radius)
	add_child(_skin)


func _tick(delta: float) -> void:
	_since += delta
	# The dent springs back with a damped wobble.
	var dent := 0.0
	if _since < WOBBLE:
		var u := _since / WOBBLE
		dent = _power * cos(_since * 26.0) * pow(1.0 - u, 2.2)
	var glow_amount := 0.0
	if _crest_t >= 0.0:
		_crest_t += delta
		var u := _crest_t / _crest_lead
		glow_amount = smoothstep(0.0, 1.0, u) * (0.85 + 0.15 * sin(_crest_t * 40.0))
		if u > 1.0:
			glow_amount *= clampf(1.0 - (_crest_t - _crest_lead) / 0.4, 0.0, 1.0)
			if _crest_t > _crest_lead + 0.4:
				_crest_t = -1.0
	elif _since < 0.25:
		glow_amount = 1.0 - _since / 0.25  # the crest's flash dies with the boom
	if _skin_mat != null:
		_skin_mat.set_shader_parameter("dent", dent)
		_skin_mat.set_shader_parameter("ripple", _since)
		_skin_mat.set_shader_parameter("glow", glow_amount)
	if skin_node != null:
		skin_node.scale = _skin_rest * Vector3(1.0 + dent * 0.08, 1.0 - dent * 0.35, 1.0 + dent * 0.08)
	if _halo != null:
		_halo.set_instance_shader_parameter("tint", Color(GOLD, 0.3 * glow_amount))
