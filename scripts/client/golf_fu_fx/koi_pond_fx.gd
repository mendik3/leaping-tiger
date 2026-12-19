class_name KoiPondFx
extends GolfFuFx
## The Koi pond (client only, look only). The prop (GolfFuProps.koi_pond) owns
## the rim, bed, pads and fish; this puts a painted, see-through water shader
## on its "water" sheet (soft wash, slow idle ripple lines, splash rings drawn
## in the shader), turns its "koi" shoal slowly (darting after a splash), and
## splashes when a ball or fighter falls in.
##
##   var fx := KoiPondFx.new(); view.add_child(fx)
##   fx.attach(pond, 3.0, 3.0)    # GolfFuProps.koi_pond(rx, rz)'s root and size
##   fx.splash(at)                # a ball falls in at `at`; splash(at, true) for a fighter
##
## Ripples are uniforms on the water's own material, so they cost no draw; the
## array is a member, pushed only while a ripple lives (and once as it ends).
## Budget: a splash at most 30 bits (fighter) or 18 (ball), 2 rings, 1 glow.

const RIPPLES := 6
const RIPPLE_LIFE := 3.0
const WATER_DEEP := Color("22585c")
const WATER_SHALLOW := Color("4f9488")
const SPRAY := Color("e9fbff")
const SPRAY_TEAL := Color("9fd8d4")
const SHOAL_TURN := 0.12  ## rad/s the koi circle at rest

const WATER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, fog_disabled;
uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 foam : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec2 half_size = vec2(3.0);
uniform vec4 ripples[6];
varying vec2 wp;
%s
void vertex() {
	wp = VERTEX.xz * half_size;
}
void fragment() {
	vec2 e = wp / half_size;
	float r = length(e);
	float t = TIME;
	float wash = noise(wp * 0.7 + vec2(t * 0.05, 0.0)) * 0.6 + noise(wp * 1.9 - vec2(0.0, t * 0.08)) * 0.4;
	float depth = smoothstep(1.0, 0.25, r) * (0.75 + 0.35 * wash);
	vec3 c = mix(shallow.rgb, deep.rgb, clamp(depth, 0.0, 1.0));
	float a = mix(0.62, 0.42, clamp(depth, 0.0, 1.0));
	float n = noise(wp * 1.3 + vec2(sin(t * 0.3), cos(t * 0.23)) * 1.5);
	float line = (1.0 - smoothstep(0.0, 0.035, abs(fract(n * 3.0) - 0.5) - 0.44)) * 0.2 * (0.4 + 0.6 * noise(wp * 0.5 + t * 0.1));
	c = mix(c, foam.rgb, line);
	a = max(a, line * 2.5);
	for (int i = 0; i < 6; i++) {
		vec4 rp = ripples[i];
		if (rp.w <= 0.0) continue;
		float d = length(wp - rp.xy);
		float fade = rp.w * exp(-rp.z * 1.4);
		for (int k = 0; k < 2; k++) {
			float front = (0.2 + rp.z * 1.7) * (k == 0 ? 1.0 : 0.62);
			float band = exp(-pow((d - front) / 0.07, 2.0));
			float broken = 0.6 + 0.4 * noise(vec2(atan(wp.y - rp.y, wp.x - rp.x) * 3.0, float(k) * 7.0 + rp.z));
			float w = clamp(band * fade * broken * (k == 0 ? 0.9 : 0.55), 0.0, 1.0);
			c = mix(c, foam.rgb, w);
			a = max(a, w);
		}
	}
	c = mix(c, foam.rgb * 0.9, smoothstep(0.9, 0.98, r) * 0.35);
	ALBEDO = c;
	ALPHA = a;
}
"""

static var _water_shader: Shader

var pond: Node3D
var half_size := Vector2(3.0, 3.0)
var _mat: ShaderMaterial
var _shoal: Node3D
var _ripples: Array[Vector4] = []  ## x, z (pond space), age, strength
var _packed := PackedVector4Array()
var _dirty := false
var _spook := 0.0


## pond_root: GolfFuProps.koi_pond(rx, rz)'s root; rx, rz: the same.
func attach(pond_root: Node3D, rx := 3.0, rz := 3.0) -> void:
	pond = pond_root
	half_size = Vector2(rx + 0.05, rz + 0.05)
	if _water_shader == null:
		_water_shader = Shader.new()
		_water_shader.code = WATER % LIN
	_mat = ShaderMaterial.new()
	_mat.shader = _water_shader
	_mat.set_shader_parameter("deep", WATER_DEEP)
	_mat.set_shader_parameter("shallow", WATER_SHALLOW)
	_mat.set_shader_parameter("half_size", half_size)
	_packed.resize(RIPPLES)
	_packed.fill(Vector4.ZERO)
	_mat.set_shader_parameter("ripples", _packed)
	var water := pond.get_node_or_null("water") as GeometryInstance3D
	if water != null:
		water.material_override = _mat
	_shoal = pond.get_node_or_null("koi") as Node3D
	if pond.is_inside_tree():
		place(pond.global_position, maxf(rx, rz) + 3.0)


## Something falls in at `at`: a crown of spray, ripple rings and a pale flash
## on the water; big (a fighter) throws more and wider.
func splash(at: Vector3, big := false) -> void:
	var k := 1.6 if big else 1.0
	var n := _count(18 if big else 11)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		bit("dot", at + out * 0.25 * k, (out * _rng.randf_range(1.6, 2.8) + Vector3.UP * _rng.randf_range(3.5, 5.5)) * sqrt(k),
			_rng.randf_range(0.55, 0.8), _rng.randf_range(0.15, 0.21) * k, SPRAY if i % 3 else SPRAY_TEAL, 13.0, 0.5,
			0.06)
	spray("dot", 5 if not big else 8, at, Vector3.UP, 0.25, 4.5 * sqrt(k), 7.0 * sqrt(k), 0.7, 0.16 * k,
		[SPRAY, Color.WHITE], 14.0, 0.3, 0.05)
	spray("puff", 2 if not big else 4, at + Vector3.UP * 0.1, Vector3.UP, 1.2, 0.8, 1.6, 0.5, 0.5 * k,
		[Color(SPRAY, 0.6)], -0.5, 2.5, 0.0, 1.8)
	ring(at + Vector3.UP * 0.02, Color(CREAM, 0.95), 0.3 * k, 1.5 * k, 0.55, 0.4)
	ring(at + Vector3.UP * 0.02, Color(SPRAY, 0.7), 0.2 * k, 2.3 * k, 0.9, 0.6, Basis(), 0.18)
	glow(at + Vector3.UP * 0.01, Color(SPRAY, 0.3), 0.8 * k, 2.2 * k, 0.35, false)
	if pond != null and is_instance_valid(pond):
		var local := (pond.global_transform.affine_inverse() * (global_transform * at)) if is_inside_tree() else at
		_ripples.append(Vector4(local.x, local.z, 0.0, 1.0 if big else 0.75))
		if _ripples.size() > RIPPLES:
			_ripples.remove_at(0)
		_dirty = true
	_spook = 1.0


func _reset() -> void:
	_ripples.clear()
	_dirty = true
	_spook = 0.0


func _tick(delta: float) -> void:
	_spook = maxf(0.0, _spook - delta * 0.6)
	if _shoal != null and is_instance_valid(_shoal):
		_shoal.rotation.y += delta * SHOAL_TURN * (1.0 + _spook * 6.0)
	if _mat == null:
		return
	if not _ripples.is_empty():
		for i in range(_ripples.size() - 1, -1, -1):
			var rp := _ripples[i]
			rp.z += delta
			_ripples[i] = rp
			if rp.z > RIPPLE_LIFE:
				_ripples.remove_at(i)
		_dirty = true
	if _dirty:
		for i in RIPPLES:
			_packed[i] = _ripples[i] if i < _ripples.size() else Vector4.ZERO
		_mat.set_shader_parameter("ripples", _packed)
		_dirty = not _ripples.is_empty()
