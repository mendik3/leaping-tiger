class_name CrumblingTilesFx
extends GolfFuFx
## The dragon's back, its Collapsing tiles (client only, look only): a tile
## starting to crumble cracks with ember-orange light spreading through it
## (and shakes, if its node is given) with grit trickling off; as it goes, a
## burst of dust, chips and embers falls away and a lava glow shows through
## the hole; regrowing, the tile's outline glows up from below and it rises
## lit, finishing with a chime of sparkles.
##
##   var fx := CrumblingTilesFx.new(); view.add_child(fx)
##   fx.setup(centres, along, Vector2(2.0, 2.6), tile_nodes)  # each tile's top centre, the
##                                         # bridge's direction, tile length and width, and
##                                         # optionally each tile's node (shaken, lifted)
##   fx.tile(i, CrumblingTilesFx.CRUMBLING, u)   # every frame per tile from the sim:
##                                         # its phase and how far through it (0..1)
##
## Budget: all the cracks and lava glows 1 draw (a MultiMesh, 2 per tile);
## crumbling 6 grit a second per tile; a tile going 16 bits, 1 ring; a regrow
## finishing 6 bits, 1 ring.

enum { WHOLE, CRUMBLING, GONE, REGROWING }

const EMBER := Color("ff8a2a")
const EMBER_HOT := Color("ffd24a")
const DUST := Color(0.72, 0.68, 0.62, 0.75)
const STONE: Array[Color] = [Color("8ea595"), Color("5d7568"), Color("34463d")]
const LAVA_DEPTH := 1.6  ## m under the tile top the lava glow lies
const SHAKE := 0.05  ## m at the end of crumbling
const SINK := 0.5  ## m a regrowing tile rises from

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

var centres := PackedVector3Array()
var along := Vector3.FORWARD
var size := Vector2(2.0, 2.6)
var _nodes: Array[Node3D] = []
var _rest: PackedVector3Array = PackedVector3Array()
var _phase := PackedInt32Array()
var _u := PackedFloat32Array()
var _grit_owed := 0.0
var _mm: MultiMesh
var _mm_node: MultiMeshInstance3D


func setup(tile_centres: PackedVector3Array, bridge_dir: Vector3, tile_size := Vector2(2.0, 2.6),
		tile_nodes: Array[Node3D] = []) -> void:
	centres = tile_centres
	var flat := Vector3(bridge_dir.x, 0, bridge_dir.z)
	along = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	size = tile_size
	_nodes = tile_nodes.duplicate()
	_rest.resize(_nodes.size())
	for i in _nodes.size():
		_rest[i] = _nodes[i].position if is_instance_valid(_nodes[i]) else Vector3.ZERO
	var n := centres.size()
	_phase.resize(n)
	_phase.fill(WHOLE)
	_u.resize(n)
	_u.fill(0.0)
	if _mm_node != null:
		_mm_node.queue_free()
	_ensure_shared()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _plane
	_mm.instance_count = n * 2
	var side := along.cross(Vector3.UP)
	for i in n:
		var b := Basis(side * size.y, Vector3.UP, along * size.x)
		_mm.set_instance_transform(i * 2, Transform3D(b, centres[i] + Vector3.UP * 0.03))
		_mm.set_instance_custom_data(i * 2, Color(0, 0, 0, 0))
		var lb := Basis(side * size.y * 1.4, Vector3.UP, along * size.x * 1.4)
		_mm.set_instance_transform(i * 2 + 1, Transform3D(lb, centres[i] - Vector3.UP * LAVA_DEPTH))
		_mm.set_instance_custom_data(i * 2 + 1, Color(0, 0, 0, 1))
	_mm_node = MultiMeshInstance3D.new()
	_mm_node.multimesh = _mm
	_mm_node.material_override = overlay_material(TILE)
	_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm_node)
	if n > 0:
		var mid := (centres[0] + centres[n - 1]) * 0.5
		place(mid, centres[0].distance_to(centres[n - 1]) * 0.5 + 6.0)


## Tile i is in `phase` (WHOLE, CRUMBLING, GONE, REGROWING), u of the way
## through it (0..1). Crumbling to gone and regrowing to whole fire their
## moment once; any other jump (a late join, a reset) just shows the state.
func tile(i: int, phase: int, u := 0.0) -> void:
	if i < 0 or i >= centres.size():
		return
	var was := _phase[i]
	if phase != was:
		if phase == GONE and was == CRUMBLING:
			_crumble(i)
		elif phase == WHOLE and was == REGROWING:
			_regrown(i)
	_phase[i] = phase
	_u[i] = clampf(u, 0.0, 1.0)
	var crack := 0.0
	var lava := 0.0
	var rise := 0.0
	var drop := 0.0
	match phase:
		CRUMBLING:
			crack = 0.25 + 0.75 * _u[i]
		GONE:
			lava = 1.0
		REGROWING:
			lava = 1.0 - _u[i]
			rise = 1.0 - _u[i] * 0.6
			drop = SINK * (1.0 - _u[i]) * (1.0 - _u[i])
	_mm.set_instance_custom_data(i * 2, Color(crack, 0, rise, 0) if phase != GONE else Color(0, 0, 0, 0))
	_mm.set_instance_custom_data(i * 2 + 1, Color(0, lava, 0, 1))
	var t := _mm.get_instance_transform(i * 2)
	t.origin = centres[i] + Vector3.UP * (0.03 - drop)
	_mm.set_instance_transform(i * 2, t)
	if i < _nodes.size() and is_instance_valid(_nodes[i]):
		var node := _nodes[i]
		node.visible = phase != GONE
		var shake := Vector3.ZERO
		if phase == CRUMBLING:
			var amp := SHAKE * _u[i]
			shake = Vector3(sin(_clock * 53.0 + i) * amp, 0, cos(_clock * 47.0 + i * 2.0) * amp)
		node.position = _rest[i] + shake - Vector3.UP * drop


func _crumble(i: int) -> void:
	var at := centres[i]
	ring(at + Vector3.UP * 0.05, Color(EMBER, 0.85), 0.5, size.y * 0.9, 0.35, 0.5)
	spray("puff", 7, at, Vector3.UP, 1.4, 0.8, 2.0, 0.7, 0.55, [DUST], -0.3, 2.5, 0.0, 1.8)
	var side := along.cross(Vector3.UP)
	for k in _count(6):
		var p := at + side * _rng.randf_range(-0.45, 0.45) * size.y + along * _rng.randf_range(-0.45, 0.45) * size.x
		bit("chip", p, Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.6, 0.6)),
			0.9, 0.22, STONE[k % 3], 12.0)
	spray("dot", 4, at, Vector3.UP, 1.0, 2.0, 4.0, 0.6, 0.12, [EMBER, EMBER_HOT], 4.0)


func _regrown(i: int) -> void:
	var at := centres[i] + Vector3.UP * 0.05
	ring(at, Color(EMBER_HOT, 0.8), size.y * 0.4, size.y * 0.9, 0.35, 0.4)
	spray("dot", 6, at + Vector3.UP * 0.2, Vector3.UP, 1.0, 1.0, 2.5, 0.5, 0.12, [EMBER_HOT, CREAM], 3.0)


func _reset() -> void:
	_phase.fill(WHOLE)
	for i in centres.size():
		tile(i, WHOLE, 0.0)


func _tick(delta: float) -> void:
	if _mm == null:
		return
	var crumbling := 0
	for i in _phase.size():
		if _phase[i] == CRUMBLING:
			crumbling += 1
	if crumbling == 0:
		return
	_grit_owed += delta * 6.0 * crumbling * GameSettings.particle_density()
	var side := along.cross(Vector3.UP)
	while _grit_owed >= 1.0:
		_grit_owed -= 1.0
		var k := _rng.randi() % _phase.size()
		for j in _phase.size():
			if _phase[(k + j) % _phase.size()] == CRUMBLING:
				k = (k + j) % _phase.size()
				break
		var edge := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := centres[k] + side * edge * size.y * 0.5 + along * _rng.randf_range(-0.5, 0.5) * size.x
		bit("puff", p, Vector3(0, -1.0, 0), 0.6, 0.25, DUST, 4.0, 1.0, 0.0, 1.4)
