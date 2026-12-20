extends GolfFuGimmickView
## The taiko drums' look (GolfFuTaikoDrums): GolfFuProps.taiko_drum set in the
## fairway, its gold chevrons (-Z) turned along the throw line, TaikoDrumFx on
## every pop, bounce and throw. A throw drum has a red bullseye ring painted
## round its middle (hit it square: a glancing hit drops short) and a gold
## disc on the ground at its target.

var _props: Array[Node3D] = []
var _fx: Array[TaikoDrumFx] = []


func build() -> void:
	for d: Dictionary in GolfFuTaikoDrums.drums(spec):
		var at: Vector2 = d["at"]
		var r := float(d["radius"])
		var prop := GolfFuProps.taiko_drum(r)
		prop.position = Vector3(at.x, height(at), at.y)
		var line: Vector2 = d["line"]
		prop.rotation.y = atan2(-line.x, -line.y)  # -Z along the throw line
		add_child(prop)
		_props.append(prop)
		var fx := TaikoDrumFx.new()
		add_child(fx)
		fx.attach(prop, r)
		_fx.append(fx)
		if bool(d["throws"]):
			_bullseye(prop, r)
			_target(d["to"] as Vector2)


## A red ring round the skin's middle: the square-hit zone (where a throw
## still lands on the target's Leg).
func _bullseye(prop: Node3D, r: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	var inner := r * 0.25
	torus.inner_radius = inner
	torus.outer_radius = inner + 0.08
	torus.rings = 24
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.1, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.2, 0.1)
	mat.emission_energy_multiplier = 0.6
	ring.material_override = mat
	ring.position = Vector3(0, GolfFuProps.TAIKO_RAISE + 0.02, 0)
	ring.scale = Vector3(1, 0.3, 1)
	prop.add_child(ring)


## A see-through gold disc on a throw drum's target, so the landing reads.
func _target(to: Vector2) -> void:
	var post := Node3D.new()
	post.position = Vector3(to.x, height(to), to.y)
	add_child(post)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.9
	cyl.height = 0.03
	disc.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.75, 0.2, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material_override = mat
	disc.position = Vector3(0, 0.03, 0)
	post.add_child(disc)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_taiko_drums_"):
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	var top := _props[i].position + Vector3.UP * GolfFuProps.TAIKO_RAISE
	var spot := top
	if ev.has("x"):
		var at := Vector2(float(ev["x"]), float(ev["z"]))
		spot = Vector3(at.x, top.y, at.y)
	match kind:
		"golf_fu_taiko_drums_pop":
			_fx[i].bounce(spot, clampf(float(ev["speed"]) / 12.0, 0.4, 1.3))
			hole_view.call("_play", "golf_fu_taiko_%d" % (randi() % 3 + 1), -3.0, randf_range(1.05, 1.15))
		"golf_fu_taiko_drums_bounce":
			_fx[i].bounce(spot, 0.6)
			hole_view.call("_play", "golf_fu_taiko_%d" % (randi() % 3 + 1), -6.0, 1.2)
		"golf_fu_taiko_drums_throw":
			_fx[i].bounce(spot, 1.0)
			hole_view.call("_play", "golf_fu_taiko_1", 0.0, 0.85)
