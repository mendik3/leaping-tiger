class_name CrumblingTilesFx
extends GolfFuFx
## The dragon's back, its Collapsing tiles (client only, look only), on
## GolfFuProps.dragon_back(): a tile starting to crumble cracks with
## ember-orange light spreading through it, and shakes harder and harder with grit
## trickling off its edges; as it goes, its slab is hidden in a burst of
## dust, stone chips and embers and a lava glow shows through the hole below;
## regrowing, the slab rises back up with its outline glowing, finishing with a
## ring and a chime of sparkles.
##
##   var fx := CrumblingTilesFx.new(); view.add_child(fx)
##   fx.attach(back, 3.0, 2.0)            # dragon_back(length, width, tile)'s root, in the
##                                        # tree; its width and tile length
##   fx.tile(i, CrumblingTilesFx.CRUMBLING, u)   # every frame per tile from the sim:
##                                        # its phase and how far through it (0..1)
##
## The cracks and lava are this effect's (one MultiMesh, 2 instances a tile,
## zero-sized while not shown); it also owns each tile node's position and its
## "slab"'s visibility (and the prop's "cracks"/"lava"/"crack_mat", if any):
## the view must not set them. Crumbling to gone
## and regrowing to whole fire their moment once; any other jump (a late
## join, a reset) just shows the state. An unchanged tile costs nothing.
## Budget: crumbling 6 grit a second per tile; a tile going 18 bits, 1 ring;
## a regrow 1 glow, then 6 bits and 1 ring as it finishes.

enum { WHOLE, CRUMBLING, GONE, REGROWING }

const EMBER := Color("ff8a2a")
const EMBER_HOT := Color("ffd24a")
const DUST := Color(0.72, 0.68, 0.62, 0.75)
const STONE: Array[Color] = [Color("4a4440"), Color("2f2a28"), Color("6a6058")]
const SHAKE := 0.12  ## m at the end of crumbling
const SINK := 0.6  ## m a regrowing tile rises from
const LAVA_DEPTH := 2.0  ## m under the tile top the lava glow lies
const TILE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 ember : source_color = vec4(1.0, 0.54, 0.16, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.82, 0.29, 1.0);
varying vec4 data;
%s
void vertex() {
	data = INSTANCE_CUSTOM;
}
// Distance to the nearest crack: cell edges of a jittered grid.
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash(i + g), hash(i + g + 17.0));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float crack = data.r;
	float lava = data.g;
	float rise = data.b;
	if (data.a > 0.5) {
		// The lava glow under a gone tile.
		float r = length(p * vec2(1.0, 1.0));
		float body = 1.0 - smoothstep(0.3, 1.0, r + (noise(p * 3.0 + TIME * 0.6) - 0.5) * 0.3);
		ALBEDO = lin(mix(ember.rgb, hot.rgb, noise(p * 2.0 - TIME * 0.4)));
		ALPHA = clamp(body * lava * 0.85, 0.0, 1.0);
	} else {
		float c = cracks(UV * vec2(2.5, 3.0) + 3.1);
		// Cracks grow from thin to wide as it crumbles.
		float line = 1.0 - smoothstep(0.02, 0.02 + 0.12 * crack, c);
		float reach = step(length(p) * 0.9, crack * 1.4);
		float edge = max(abs(p.x), abs(p.y));
		float rim = smoothstep(0.75, 0.98, edge) * rise;
		ALBEDO = lin(mix(ember.rgb, hot.rgb, crack * 0.6 + rim));
		ALPHA = clamp(line * reach * crack + rim * 0.9 + rise * 0.15, 0.0, 1.0);
	}
}
"""

const CRACK_GLOW := Vector2(1.5, 7.0)  ## the crack material's energy from crumbling's start to its end

var width := 3.0
var length := 2.0
var _tiles: Array[Node3D] = []
var _rest := PackedVector3Array()
var _centres := PackedVector3Array()  ## this node's space
var _phase := PackedInt32Array()
var _u := PackedFloat32Array()
var _crumbling := 0
var _grit_owed := 0.0
var _side := Vector3.RIGHT
var _along := Vector3.FORWARD
var _mm: MultiMesh
var _mm_node: MultiMeshInstance3D


func attach(back: Node3D, back_width := 3.0, tile_length := 2.0) -> void:
	width = back_width
	length = tile_length
	_tiles.clear()
	_centres.clear()
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var i := 0
	while back.has_node("tile_%d" % i):
		var t := back.get_node("tile_%d" % i) as Node3D
		_tiles.append(t)
		_centres.append(me * t.global_position)
		i += 1
	_rest.resize(_tiles.size())
	for k in _tiles.size():
		_rest[k] = _tiles[k].position
	_phase.resize(_tiles.size())
	_phase.fill(WHOLE)
	_u.resize(_tiles.size())
	_u.fill(0.0)
	_crumbling = 0
	var b := me.basis * back.global_transform.basis
	_side = b.x.normalized()
	_along = -b.z.normalized()
	if _mm_node != null:
		_mm_node.queue_free()
	_ensure_shared()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _plane
	_mm.instance_count = _tiles.size() * 2
	for k in _tiles.size():
		_mm.set_instance_transform(k * 2, Transform3D(Basis().scaled(Vector3.ZERO), _centres[k]))
		_mm.set_instance_transform(k * 2 + 1, Transform3D(Basis().scaled(Vector3.ZERO), _centres[k]))
		_mm.set_instance_custom_data(k * 2 + 1, Color(0, 0, 0, 1))
	_mm_node = MultiMeshInstance3D.new()
	_mm_node.multimesh = _mm
	_mm_node.material_override = overlay_material(TILE)
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm_node)
	if _tiles.size() > 0:
		var box := AABB(_centres[0], Vector3.ZERO)
		for c in _centres:
			box = box.expand(c)
		place_box(box, width + 4.0)


func tile(i: int, phase: int, u := 0.0) -> void:
	if i < 0 or i >= _tiles.size():
		if _tiles.is_empty():
			_need_place()
		return
	var was := _phase[i]
	var now_u := clampf(u, 0.0, 1.0)
	if phase == was and phase != CRUMBLING and phase != REGROWING:
		return
	if phase != was:
		if phase == GONE and was == CRUMBLING:
			_crumble(i)
		elif phase == WHOLE and was == REGROWING:
			_regrown(i)
		elif phase == REGROWING:
			glow(_centres[i] + Vector3.UP * 0.05, Color(EMBER, 0.6), width * 0.9, width * 1.2, 0.5, false)
		_crumbling += (1 if phase == CRUMBLING else 0) - (1 if was == CRUMBLING else 0)
	_phase[i] = phase
	_u[i] = now_u
	_show(i)


func _show(i: int) -> void:
	var t := _tiles[i]
	if not is_instance_valid(t):
		return
	var phase := _phase[i]
	var u := _u[i]
	var slab := t.get_node_or_null("slab") as Node3D
	var cracks := t.get_node_or_null("cracks") as Node3D
	var lava := t.get_node_or_null("lava") as Node3D
	var crack_mat := t.get_meta("crack_mat", null) as StandardMaterial3D
	if slab != null:
		slab.visible = phase != GONE
	if cracks != null:
		cracks.visible = phase == CRUMBLING or phase == REGROWING
	if lava != null:
		lava.visible = phase == GONE or (phase == REGROWING and u < 0.8)
	if crack_mat != null:
		match phase:
			CRUMBLING:
				crack_mat.emission_energy_multiplier = lerpf(CRACK_GLOW.x, CRACK_GLOW.y, u)
			REGROWING:
				crack_mat.emission_energy_multiplier = lerpf(CRACK_GLOW.y, CRACK_GLOW.x, u)
			_:
				crack_mat.emission_energy_multiplier = CRACK_GLOW.x
	var offset := Vector3.ZERO
	if phase == CRUMBLING:
		var amp := SHAKE * u
		offset = Vector3(sin(_clock * 53.0 + i) * amp, 0, cos(_clock * 47.0 + i * 2.0) * amp * 0.5)
	elif phase == REGROWING:
		offset = Vector3.DOWN * SINK * (1.0 - u) * (1.0 - u)
	t.position = _rest[i] + offset
	# The overlay: cracks on the tile (moving with it), lava under its hole.
	var crack := 0.0
	var lava_a := 0.0
	var rise := 0.0
	match phase:
		CRUMBLING:
			crack = 0.25 + 0.75 * u
		GONE:
			lava_a = 1.0
		REGROWING:
			lava_a = 1.0 - u
			rise = 1.0 - u * 0.6
	var top := Basis(_side * width, Vector3.UP, _along * length)
	var none := Basis().scaled(Vector3.ZERO)
	var on_top := crack > 0.0 or rise > 0.0
	_mm.set_instance_transform(i * 2, Transform3D(top if on_top else none, _centres[i] + offset + Vector3.UP * 0.04))
	_mm.set_instance_custom_data(i * 2, Color(crack, 0, rise, 0))
	_mm.set_instance_transform(i * 2 + 1, Transform3D(Basis(_side * width * 1.3, Vector3.UP, _along * length * 1.3) if lava_a > 0.0 else none,
		_centres[i] - Vector3.UP * LAVA_DEPTH))
	_mm.set_instance_custom_data(i * 2 + 1, Color(0, lava_a, 0, 1))


func _crumble(i: int) -> void:
	var at := _centres[i]
	ring(at + Vector3.UP * 0.05, Color(EMBER, 0.9), 0.5, width * 0.9, 0.35, 0.5)
	spray("puff", 8, at, Vector3.UP, 1.4, 1.0, 2.4, 0.8, 0.65, [DUST], -0.3, 2.5, 0.0, 1.8)
	for k in _count(6):
		var p := at + _side * _rng.randf_range(-0.45, 0.45) * width + _along * _rng.randf_range(-0.45, 0.45) * length
		bit("chip", p, Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.6, 0.6)),
			0.9, 0.28, STONE[k % 3], 12.0)
	spray("dot", 4, at, Vector3.UP, 1.0, 2.0, 4.0, 0.6, 0.14, [EMBER, EMBER_HOT], 4.0)


func _regrown(i: int) -> void:
	var at := _centres[i] + Vector3.UP * 0.05
	ring(at, Color(EMBER_HOT, 0.85), width * 0.4, width * 0.95, 0.35, 0.4)
	spray("dot", 6, at + Vector3.UP * 0.2, Vector3.UP, 1.0, 1.0, 2.5, 0.5, 0.14, [EMBER_HOT, CREAM], 3.0)


func _reset() -> void:
	_phase.fill(WHOLE)
	_u.fill(0.0)
	_crumbling = 0
	for i in _tiles.size():
		_show(i)


func _tick(delta: float) -> void:
	if _crumbling <= 0:
		return
	for i in _phase.size():
		if _phase[i] == CRUMBLING:
			_show(i)
	_grit_owed += delta * 6.0 * _crumbling * GameSettings.particle_density()
	while _grit_owed >= 1.0:
		_grit_owed -= 1.0
		var k := _rng.randi() % _phase.size()
		for j in _phase.size():
			if _phase[(k + j) % _phase.size()] == CRUMBLING:
				k = (k + j) % _phase.size()
				break
		var edge := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := _centres[k] + _side * edge * width * 0.5 + _along * _rng.randf_range(-0.5, 0.5) * length
		bit("puff", p, Vector3(0, -1.0, 0), 0.7, 0.35, DUST, 4.0, 1.0, 0.0, 1.4)
