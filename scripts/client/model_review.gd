class_name ModelReview
extends RefCounted
## --model-review <dir> (debugging, needs a window; keep it small: --window-size 320x180):
## the modeler's in-engine review stills of one fighter, rendered off-screen at
## full size whatever the window, in the dojo, then quits.
##   --model-review-animal <animal>          (default panda)
##   --model-review-variants ,blender,...    model variants to compare (FighterGlb;
##                                           empty: the code model). Default: ",blender"
##   --model-review-others bear,tiger        the two fighters next to it in the match view
## Writes <dir>/engine_<variant>_<shot>.png ("code" for the code model): a
## turntable (front, 34, side, back, top), face expressions (face_<expr>), key
## poses (pose_<name>) and the match camera view (match).

const TURN := [["front", 0.0, 8.0], ["34", 40.0, 15.0], ["side", 90.0, 8.0], ["back", 180.0, 12.0], ["top", 0.0, 62.0]]
const FACES := ["neutral", "joy", "smug", "focused", "pained", "dizzy", "blink"]

var client: Node
var dir: String
var animal: String
var vp: SubViewport
var cam: Camera3D


func _init(c: Node) -> void:
	client = c
	dir = String(c.opts["model-review"])
	animal = String(c.opts.get("model-review-animal", "panda"))


func _shot(name: String, size: Vector2i) -> void:
	vp.size = size
	# Drawn on demand: the main loop may idle while the small window sits behind others.
	for i in 2:
		await client.get_tree().process_frame  # lets moved nodes reach the renderer
	for i in 2:
		RenderingServer.force_draw(false)
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var path := "%s/%s.png" % [dir, name]
	img.save_png(path)
	print("[review] saved %s" % path)


func _look(from: Vector3, at: Vector3, fov := 30.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, at)


## Builds a model of a (variant v), in the world at pos facing facing (x, z).
func _model(a: String, v: String) -> Node3D:
	if v == "":
		client.opts.erase("model-variant")
	else:
		client.opts["model-variant"] = "%s:%s" % [a, v]
	var m: Node3D = client.build_fighter_model(a, UiStyle.SLOT_COLORS[0])
	client._world.add_child(m)
	return m


func run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	client._set_arena("dojo")
	client._arena.scale = Vector3(Rules.ARENA_RADIUS, 1.0, Rules.ARENA_RADIUS)
	client._arena_view.update_view(client._hazard, 0.0, Rules.ARENA_RADIUS, 0.0)
	client._show("match")
	client._hud.visible = false
	vp = SubViewport.new()
	vp.world_3d = client.get_viewport().world_3d
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	client.add_child(vp)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	var variants := String(client.opts.get("model-review-variants", ",blender")).split(",")
	var others := String(client.opts.get("model-review-others", "bear,tiger")).split(",")
	var saved: Variant = client.opts.get("model-variant")
	for v in variants:
		var tag := v if v != "" else "code"
		var m := _model(animal, v)
		var h := float(m.get_meta("h", 2.0))
		var face := FighterFace.of(m)
		# Turntable, at rest with its resting face.
		FighterAnim.reset(m)
		face.preview(m, "neutral")
		for t: Array in TURN:
			var yaw := deg_to_rad(float(t[1]))
			var pitch := deg_to_rad(float(t[2]))
			var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * h * 2.9
			_look(Vector3(0, h * 0.5, 0) + off, Vector3(0, h * 0.5, 0))
			await _shot("engine_%s_%s" % [tag, t[0]], Vector2i(560, 640))
		# Faces.
		var top := float(m.get_meta("head_top", h))
		# Framed on the eyes (a hat or a plume can put the head's top well above the face),
		# with the Club out of the way.
		var fc := Vector3(0, top - 0.55, 0)
		var eyes: Array = (m.get_meta("face_rig", {}) as Dictionary).get("eyes", [])
		if not eyes.is_empty():
			fc = Vector3.ZERO
			for e: Dictionary in eyes:
				fc += (e["pivot"] as Node3D).global_position
			fc = fc / eyes.size() - Vector3(0, 0.12, 0)
		var club := m.get_node_or_null("Club") as Node3D
		if club != null:
			club.visible = false
		for e: String in FACES:
			face.preview(m, e)
			_look(fc + Vector3(0.35, 0.2, -2.6), fc, 24.0)
			await _shot("engine_%s_face_%s" % [tag, e], Vector2i(420, 420))
		if club != null:
			club.visible = true
		# Key poses, posed as a match shows them (client.gd _gallery_pose / ShowcasePose).
		var poses := [["idle_select", "select", 1.3], ["select_flourish", "select", 2.15], ["swing", "swing", 0.7],
			["belly_bounce", "combo", 0.86], ["avalanche_roll", "signature", 0.45], ["victory_roll", "victory", 0.8],
			["victory_bun", "victory", 2.4]]
		for p: Array in poses:
			FighterAnim.reset(m)
			m.transform = Transform3D.IDENTITY
			var kind := String(p[1])
			var t := float(p[2])
			if kind == "select":
				ShowcasePose.idle(m, animal, t)
				face.hold(m, ShowcasePose.expression(face, animal, t), 0.0, true)
			else:
				client._gallery_pose(m, animal, Vector3.ZERO, kind, t)
			var fwd := -m.global_transform.basis.z
			var right := m.global_transform.basis.x
			var c := m.position + Vector3(0, h * 0.45, 0)
			_look(c + fwd * h * 2.4 + right * h * 1.2 + Vector3(0, h * 0.9, 0), c, 34.0)
			await _shot("engine_%s_pose_%s" % [tag, p[0]], Vector2i(560, 560))
		m.queue_free()
		# The match camera: next to two other fighters, at their real size and distance.
		var row: Array[Node3D] = []
		var spots := [Vector3(0, 0, 0.6), Vector3(-2.6, 0, 1.6), Vector3(2.6, 0, 1.4)]
		var who := [animal, others[0], others[1]]
		for i in 3:
			var f := _model(String(who[i]), v if i == 0 else "")
			client._pose(f, spots[i], Vector2(0.15 * (1 - i), 1).normalized(), Fighter.State.NORMAL, 0.0, 0.0, 0.0,
				String(who[i]), 0.0)
			row.append(f)
		client._cam_focus = Vector3.ZERO
		client._cam_blend = 0.0
		client._place_camera(Vector3.ZERO)
		cam.global_transform = client._camera.global_transform
		cam.fov = client._camera.fov
		await _shot("engine_%s_match" % tag, Vector2i(1280, 720))
		# And closer, as the top-down camera frames a fighter mid-match.
		_look(Vector3(0, 9.5, 7.5), Vector3(0, 0.6, 0.8), 32.0)
		await _shot("engine_%s_match_close" % tag, Vector2i(960, 720))
		for f in row:
			f.queue_free()
	if saved != null:
		client.opts["model-variant"] = saved
	client.get_tree().quit()
