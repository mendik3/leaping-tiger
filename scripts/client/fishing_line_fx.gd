class_name FishingLineFx
extends Node3D
## Bear's Catch of the Day (client only, look only): the fishing line from the
## salmon's mouth (the bear's club tip) out along its aim, the way the server
## casts it (Rules.SIGNATURES["bear"]: cast_at, line_speed, line_range), with a
## red-and-white float on the end. Once the server reports a hook (the
## "sig_fx" "hook" event) the line runs taut to the hooked fighter instead,
## until the slap. A line that caught nothing is reeled back in empty.

const LINE := Color(0.97, 0.95, 0.88, 0.95)
const WIDTH := 0.05
const SEGMENTS := 14

## bear id -> {"mesh": MeshInstance3D, "float": Node3D, "hooked": int (-1 none)}
var _lines: Dictionary = {}
var _seen: Dictionary = {}
var ball_target: Node3D
var course_ball_targets: Dictionary = {}


## A hook event: bear `id` has fighter `to` on its line.
func hook(id: int, to: int) -> void:
	if _lines.has(id):
		(_lines[id] as Dictionary)["hooked"] = to
	else:
		_lines[id] = _make(to)


## Every frame, for every fighter: draws its line while it is casting.
## views: id -> Node3D, to find a hooked fighter.
func look(id: int, view: Node3D, state: int, state_time: float, animal: String, views: Dictionary) -> void:
	var s := Rules.signature(animal)
	if not s.has("line_range") or state != Fighter.State.SIGNATURE or state_time >= float(s["windup"]) \
			or state_time < float(s["cast_at"]) or view == null:
		_drop(id)
		return
	_seen[id] = true
	if not _lines.has(id):
		_lines[id] = _make(-1)
	var e: Dictionary = _lines[id]
	var club := view.get_node("Club") as Node3D
	var reach := float(Rules.archetype(Rules.archetype_of(animal))["reach"]) * Rules.trait_mod(animal, "reach")
	var from := club.global_transform * Vector3(0, 0, -reach) if club.visible else view.position + Vector3(0, 1.4, 0)
	var facing := Vector3(-sin(view.rotation.y), 0.0, -cos(view.rotation.y))
	var to: Vector3
	var sag := 0.0
	var hooked := int(e["hooked"])
	var ball: Node3D = ball_target if hooked == GongBall.TARGET_ID else course_ball_targets.get(hooked)
	var target: Node3D = ball if ball != null else views.get(hooked)
	if hooked != -1 and target != null:
		to = target.global_position if ball != null else target.global_position + Vector3(0, 0.8, 0)
		sag = 0.05
	else:
		# Out at the line's speed, then (nothing on it) reeled back by the slap.
		var full := float(s["line_range"])
		var out_t := float(s["cast_at"]) + full / float(s["line_speed"])
		var dist := minf(full, (state_time - float(s["cast_at"])) * float(s["line_speed"]))
		if state_time > out_t:
			dist = full * (1.0 - smoothstep(out_t, float(s["windup"]), state_time))
		to = view.position + facing * maxf(0.3, dist) + Vector3(0, 0.15, 0)
		sag = 0.6 * clampf(dist / full, 0.0, 1.0)
	_draw(e, from, to, sag)


## Lines of fighters no longer casting go away.
func finish() -> void:
	for id: int in _lines.keys():
		if not _seen.has(id):
			_drop(id)
	_seen.clear()


func clear() -> void:
	for id: int in _lines.keys():
		_drop(id)


func _make(hooked: int) -> Dictionary:
	var mesh := MeshInstance3D.new()
	mesh.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = LINE
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	add_child(mesh)
	var bob := Node3D.new()
	for half in 2:
		var part := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.12
		sphere.height = 0.12
		sphere.is_hemisphere = true
		part.mesh = sphere
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.1, 0.12) if half == 0 else Color(0.97, 0.95, 0.9)
		part.material_override = m
		part.rotation.x = 0.0 if half == 0 else PI
		bob.add_child(part)
	add_child(bob)
	return {"mesh": mesh, "float": bob, "hooked": hooked}


func _draw(e: Dictionary, from: Vector3, to: Vector3, sag: float) -> void:
	var im := (e["mesh"] as MeshInstance3D).mesh as ImmediateMesh
	im.clear_surfaces()
	var along := to - from
	var side := Vector3(-along.z, 0.0, along.x).normalized() * WIDTH * 0.5
	if side.length_squared() < 1e-6:
		side = Vector3(WIDTH * 0.5, 0, 0)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var p := from.lerp(to, u) - Vector3(0, sag * 4.0 * u * (1.0 - u), 0)
		im.surface_add_vertex(p - side)
		im.surface_add_vertex(p + side)
	im.surface_end()
	(e["float"] as Node3D).position = to
	(e["float"] as Node3D).visible = int(e["hooked"]) == -1


func _drop(id: int) -> void:
	if not _lines.has(id):
		return
	var e: Dictionary = _lines[id]
	(e["mesh"] as Node3D).queue_free()
	(e["float"] as Node3D).queue_free()
	_lines.erase(id)
