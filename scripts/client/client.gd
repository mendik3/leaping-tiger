extends Node
## The game client: menu, room lobby and the 3D view of a round.
##
## Netcode (ADR 0003): the client predicts only its own fighter by running the
## shared Fighter.step() on its inputs, and re-applies unacknowledged inputs on
## top of every server snapshot. Everyone else is drawn slightly in the past,
## interpolated between snapshots. Hits, knockback and ring-outs only ever come
## from the server.
##
## With --bot the client plays by itself (used by tests/smoke.sh).

const INTERP_DELAY_TICKS := 3.0
const SEND_REDUNDANCY := 4
const ARCHETYPE_NAMES: Array[String] = ["heavy", "medium", "light"]
const CAMERA_POS := Vector3(0, 17, 13)

var opts: Dictionary = {}
var is_bot: bool = false

var slot_colors: Array[Color] = [Color("e8574b"), Color("4b8fe8"), Color("f2c14e"), Color("5cc27a")]

# Connection and room
var my_id: int = 0
var room: Dictionary = {}
var in_match: bool = false
var _pending: String = ""  ## "create" or "join", sent once connected
var _bot_started: bool = false

# Prediction of the own fighter
var me: Fighter = null
var _seq: int = 0
var _history: Array[InputFrame] = []  ## inputs the server has not acknowledged yet

# Snapshots of everyone
var _snaps: Array[Dictionary] = []
var latest: Dictionary = {}
var _render_tick: float = 0.0
var _round: int = -1
var _shake: float = 0.0
var _own_pos: Vector3 = Vector3.ZERO
var _match_time: float = 0.0
var _shots_taken: int = 0

# Bot brain
var _bot_hold: float = 0.0
var _rng := RandomNumberGenerator.new()

# Scene
var _world: Node3D
var _camera: Camera3D
var _arena: Node3D
var _views: Dictionary = {}  ## id -> Node3D

# UI
var _menu: Control
var _name_edit: LineEdit
var _addr_edit: LineEdit
var _code_edit: LineEdit
var _status: Label
var _lobby: Control
var _lobby_title: Label
var _lobby_players: Label
var _arch_select: OptionButton
var _start_button: Button
var _hud: Control
var _hud_rows: VBoxContainer
var _hud_top: Label
var _hud_msg: Label
var _charge_bar: ProgressBar
var _balance_bars: Dictionary = {}  ## id -> ProgressBar


func _ready() -> void:
	is_bot = opts.has("bot")
	_rng.randomize()
	_build_world()
	_build_ui()
	Net.room_state_received.connect(_on_room_state)
	Net.snapshot_received.connect(_on_snapshot)
	Net.error_received.connect(_on_error)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_show("menu")
	if opts.has("connect"):
		_addr_edit.text = String(opts["connect"])
	if opts.has("name"):
		_name_edit.text = String(opts["name"])
	if is_bot:
		if opts.has("join"):
			_code_edit.text = String(opts["join"])
			_connect("join")
		else:
			_connect("create")


# --- Connection ------------------------------------------------------------

func _connect(action: String) -> void:
	if action == "join" and _code_edit.text.strip_edges().length() != 4:
		_status.text = "Enter the 4-letter room code."
		return
	var address := _addr_edit.text.strip_edges()
	var port := Rules.DEFAULT_PORT
	if address.contains(":"):
		port = int(address.get_slice(":", 1))
		address = address.get_slice(":", 0)
	if opts.has("port"):
		port = int(opts["port"])
	Net.leave()
	var err := Net.join(address, port)
	if err != OK:
		_status.text = "Could not connect: %s" % error_string(err)
		return
	_pending = action
	_status.text = "Connecting to %s:%d…" % [address, port]


func _on_connected() -> void:
	my_id = multiplayer.get_unique_id()
	var arch := String(opts.get("archetype", ARCHETYPE_NAMES[1]))
	if _pending == "create":
		Net.create_room.rpc_id(1, _name_edit.text, arch)
	else:
		Net.join_room.rpc_id(1, _code_edit.text, _name_edit.text, arch)
	_status.text = "Connected."


func _on_connection_failed() -> void:
	_status.text = "Could not reach the server."
	_bot_exit(1, "connection failed")


func _on_server_disconnected() -> void:
	_leave_to_menu("Lost connection to the server.")
	_bot_exit(1, "server disconnected")


func _on_error(text: String) -> void:
	if room.is_empty():
		Net.leave()
		_show("menu")
	_status.text = text
	print("[client] server says: %s" % text)


func _leave_to_menu(message: String) -> void:
	Net.leave()
	room = {}
	_exit_match()
	_show("menu")
	_status.text = message


# --- Room ------------------------------------------------------------------

func _on_room_state(data: Dictionary) -> void:
	var first := room.is_empty()
	room = data
	if first:
		print("[client] joined room %s" % room["code"])
	if String(data["phase"]) == "match":
		if not in_match:
			_enter_match()
		_rebuild_hud_rows()
		return
	if in_match:
		_exit_match()
		print("[client] match finished: %s" % _scoreline())
		if is_bot and opts.has("quit-after-match"):
			_bot_exit(0, "done")
			return
	_show("lobby")
	_refresh_lobby()
	if is_bot and opts.has("create") and not _bot_started:
		if (room["players"] as Array).size() >= int(opts.get("wait", 2)):
			_bot_started = true
			Net.start_match.rpc_id(1)


func _refresh_lobby() -> void:
	_lobby_title.text = "Room  %s" % room["code"]
	var lines: Array[String] = []
	for p in room["players"]:
		var you := "  (you)" if int(p["id"]) == my_id else ""
		lines.append("•  %s — %s%s" % [p["name"], String(p["archetype"]).capitalize(), you])
	_lobby_players.text = "\n".join(lines)
	var mine := _player(my_id)
	if not mine.is_empty():
		_arch_select.select(ARCHETYPE_NAMES.find(String(mine["archetype"])))
	var count := (room["players"] as Array).size()
	_start_button.disabled = count < Rules.MIN_PLAYERS
	_start_button.text = "Start match" if count >= Rules.MIN_PLAYERS else "Waiting for players…"


func _player(id: int) -> Dictionary:
	for p in room.get("players", []):
		if int(p["id"]) == id:
			return p
	return {}


func _slot_of(id: int) -> int:
	var list: Array = room.get("players", [])
	for i in list.size():
		if int(list[i]["id"]) == id:
			return i
	return 0


func _name_of(id: int) -> String:
	var p := _player(id)
	return String(p["name"]) if not p.is_empty() else "?"


func _archetype_of(id: int) -> String:
	var p := _player(id)
	return String(p["archetype"]) if not p.is_empty() else "medium"


func _scoreline() -> String:
	var parts: Array[String] = []
	for p in room.get("players", []):
		parts.append("%s %d" % [p["name"], p["wins"]])
	return ", ".join(parts)


# --- Match -----------------------------------------------------------------

func _enter_match() -> void:
	in_match = true
	_match_time = 0.0
	_snaps.clear()
	latest = {}
	me = null
	_round = -1
	_clear_views()
	_show("match")


func _exit_match() -> void:
	in_match = false
	me = null
	_snaps.clear()
	latest = {}
	_clear_views()


func _on_snapshot(data: Dictionary) -> void:
	if not in_match:
		return
	if int(data["rn"]) != _round:
		# New round: everyone teleported to their spawn, so start fresh.
		_round = int(data["rn"])
		_snaps.clear()
		me = null
		_render_tick = float(data["k"]) - INTERP_DELAY_TICKS
	latest = data
	_snaps.append(data)
	while _snaps.size() > 30:
		_snaps.pop_front()
	_reconcile(data)
	for ev in data["ev"]:
		if String(ev["t"]) == "hit":
			_shake = maxf(_shake, 0.15 + 0.35 * float(ev["c"]))


## Take the server's word for the own fighter, then re-apply the inputs it has
## not seen yet.
func _reconcile(data: Dictionary) -> void:
	var mine := _fighter_array(data, my_id)
	if mine.is_empty():
		me = null
		return
	var fresh := me == null
	if fresh:
		me = Fighter.new()
		me.archetype = _archetype_of(my_id)
	me.apply_array(mine)
	var ack := int(data["ack"])
	while not _history.is_empty() and _history[0].seq <= ack:
		_history.pop_front()
	if int(data["ph"]) != RoundSim.Phase.COUNTDOWN:
		for f in _history:
			me.step(f, Rules.DT, float(data["r"]))
	if fresh:
		_own_pos = me.pos


func _fighter_array(data: Dictionary, id: int) -> Array:
	for a in data["f"]:
		if int(a[0]) == id:
			return a
	return []


func _physics_process(_delta: float) -> void:
	if not in_match or latest.is_empty():
		return
	var f := InputFrame.new()
	f.seq = _seq
	_seq += 1
	if is_bot:
		_bot_input(f)
	else:
		_human_input(f)
	_history.append(f)
	if _history.size() > 90:
		_history.pop_front()
	var payload: Array = []
	for i in range(maxi(0, _history.size() - SEND_REDUNDANCY), _history.size()):
		payload.append(_history[i].to_array())
	Net.send_inputs.rpc_id(1, payload)
	if me != null and int(latest["ph"]) != RoundSim.Phase.COUNTDOWN:
		me.step(f, Rules.DT, float(latest["r"]))


func _human_input(f: InputFrame) -> void:
	var mv := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x += 1.0
	f.move = mv.normalized()
	var mouse := get_viewport().get_mouse_position()
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
		_camera.project_ray_origin(mouse), _camera.project_ray_normal(mouse))
	if hit != null:
		var h: Vector3 = hit
		var aim := Vector2(h.x - _own_pos.x, h.z - _own_pos.z)
		if aim.length() > 0.1:
			f.aim = aim.normalized()
	f.swing = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	f.dodge = Input.is_key_pressed(KEY_SPACE)
	f.brace = Input.is_key_pressed(KEY_SHIFT)


## Walk at the nearest opponent, swing when in reach, stay off the edge.
func _bot_input(f: InputFrame) -> void:
	if me == null or not me.is_in():
		return
	var best := INF
	var target := Vector3.ZERO
	for a in latest["f"]:
		if int(a[0]) == my_id:
			continue
		var st := int(a[9])
		if st == Fighter.State.FALLING or st == Fighter.State.OUT:
			continue
		var p := Vector3(float(a[1]), float(a[2]), float(a[3]))
		var d := p.distance_to(me.pos)
		if d < best:
			best = d
			target = p
	if best == INF:
		return
	var to := Vector2(target.x - me.pos.x, target.z - me.pos.z)
	f.aim = to.normalized()
	var reach := me.stat("reach")
	if to.length() > reach * 0.8:
		f.move = to.normalized()
	var from_center := Vector2(me.pos.x, me.pos.z)
	if from_center.length() > float(latest["r"]) - 1.5:
		f.move = (f.move - from_center.normalized() * 1.5).normalized()
	if _bot_hold > 0.0:
		_bot_hold -= Rules.DT
		f.swing = _bot_hold > 0.0
	elif to.length() < reach + 0.5 and _rng.randf() < 0.15:
		_bot_hold = _rng.randf_range(0.1, 1.0)
		f.swing = true
	f.dodge = _rng.randf() < 0.01


func _bot_exit(code: int, why: String) -> void:
	if not is_bot:
		return
	print("[client] bot exiting: %s" % why)
	get_tree().quit(code)


# --- Drawing ---------------------------------------------------------------

func _process(delta: float) -> void:
	if not in_match or _snaps.is_empty():
		return
	var newest := float(_snaps.back()["k"])
	var target := newest - INTERP_DELAY_TICKS
	_render_tick += delta * Rules.TICK_RATE
	if absf(_render_tick - target) > 10.0:
		_render_tick = target
	else:
		_render_tick += (target - _render_tick) * 0.05

	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[0]
	for s in _snaps:
		b = s
		if float(s["k"]) > _render_tick:
			break
		a = s
	var t := 0.0
	if int(b["k"]) != int(a["k"]):
		t = clampf((_render_tick - float(a["k"])) / (float(b["k"]) - float(a["k"])), 0.0, 1.0)

	var radius := lerpf(float(a["r"]), float(b["r"]), t)
	_arena.scale = Vector3(radius, 1.0, radius)

	var seen := {}
	for fa in latest["f"]:
		var id := int(fa[0])
		seen[id] = true
		if not _views.has(id):
			_views[id] = _make_view(id)
		var view: Node3D = _views[id]
		if id == my_id and me != null:
			if _own_pos.distance_to(me.pos) > 3.0:
				_own_pos = me.pos
			else:
				_own_pos = _own_pos.lerp(me.pos, 1.0 - exp(-25.0 * delta))
			_pose(view, _own_pos, me.facing, me.state, me.state_time, me.charge)
			continue
		var pa := _fighter_array(a, id)
		var pb := _fighter_array(b, id)
		if pa.is_empty():
			pa = fa
		if pb.is_empty():
			pb = pa
		var pos := Vector3(float(pa[1]), float(pa[2]), float(pa[3])).lerp(
			Vector3(float(pb[1]), float(pb[2]), float(pb[3])), t)
		var facing := Vector2(float(pa[7]), float(pa[8])).slerp(Vector2(float(pb[7]), float(pb[8])), t)
		var src: Array = pb if t > 0.5 else pa
		_pose(view, pos, facing, int(src[9]), float(src[10]), float(src[11]))
	for id in _views.keys():
		if not seen.has(id):
			(_views[id] as Node3D).queue_free()
			_views.erase(id)

	_match_time += delta
	_maybe_screenshot()
	_shake = maxf(0.0, _shake - delta)
	var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * _shake * 0.6
	_camera.position = CAMERA_POS + jitter
	_update_hud()


## --screenshot <dir>: save a frame 2s, 6s and 12s into each match (debugging).
func _maybe_screenshot() -> void:
	if not opts.has("screenshot") or _shots_taken >= 3:
		return
	var due: Array[float] = [2.0, 6.0, 12.0]
	if _match_time < due[_shots_taken]:
		return
	_shots_taken += 1
	var path := "%s/zoon_%d.png" % [String(opts["screenshot"]), _shots_taken]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


func _pose(view: Node3D, pos: Vector3, facing: Vector2, state: int, state_time: float, charge: float) -> void:
	view.visible = state != Fighter.State.OUT
	view.position = pos
	if facing.length_squared() > 0.0001:
		view.rotation.y = atan2(-facing.x, -facing.y)
	var body: MeshInstance3D = view.get_node("Body")
	var cap := body.mesh as CapsuleMesh
	var squash := Vector3.ONE
	match state:
		Fighter.State.BRACE:
			squash = Vector3(1.25, 0.75, 1.25)
		Fighter.State.DODGE:
			squash = Vector3(0.85, 0.6, 0.85)
		Fighter.State.CHARGING:
			squash = Vector3(1.0 + 0.12 * charge, 1.0 - 0.12 * charge, 1.0 + 0.12 * charge)
	body.scale = squash
	body.position.y = cap.height * 0.5 * squash.y
	var base: Color = view.get_meta("color")
	var mat := cap.material as StandardMaterial3D
	mat.albedo_color = base.lerp(Color.WHITE, 0.55) if state == Fighter.State.KNOCKBACK else base

	# Club: rests forward-right, winds back while charging, sweeps across on a swing.
	var angle := -50.0
	if state == Fighter.State.CHARGING:
		angle = -50.0 - 100.0 * charge
	elif state == Fighter.State.SWING:
		var p := clampf(state_time / Rules.SWING_RECOVERY, 0.0, 1.0)
		angle = lerpf(-150.0, 90.0, ease(p, 0.4))
	var club: Node3D = view.get_node("Club")
	club.rotation = Vector3(-0.35, deg_to_rad(angle), 0.0)


func _make_view(id: int) -> Node3D:
	var arch := Rules.archetype(_archetype_of(id))
	var r := float(arch["radius"])
	var reach := float(arch["reach"])
	var color := slot_colors[_slot_of(id) % slot_colors.size()]
	var root := Node3D.new()
	root.set_meta("color", color)

	var body := MeshInstance3D.new()
	body.name = "Body"
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = 1.4 + r * 1.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	cap.material = mat
	body.mesh = cap
	root.add_child(body)

	var nose := MeshInstance3D.new()
	var nose_mesh := BoxMesh.new()
	nose_mesh.size = Vector3(r * 0.7, r * 0.35, r * 0.6)
	nose.mesh = nose_mesh
	nose.position = Vector3(0, cap.height * 0.72, -r * 0.95)
	root.add_child(nose)

	var club_mat := StandardMaterial3D.new()
	club_mat.albedo_color = Color("8a6a3a")
	var club := Node3D.new()
	club.name = "Club"
	club.position = Vector3(0, cap.height * 0.45, 0)
	root.add_child(club)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(0.08, 0.08, reach)
	shaft_mesh.material = club_mat
	shaft.mesh = shaft_mesh
	shaft.position = Vector3(0, 0, -reach * 0.5)
	club.add_child(shaft)
	var head := MeshInstance3D.new()
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.35, 0.18, 0.25)
	head_mesh.material = club_mat
	head.mesh = head_mesh
	head.position = Vector3(0.1, 0, -reach)
	club.add_child(head)

	var label := Label3D.new()
	label.text = _name_of(id)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = cap.height + 0.6
	label.font_size = 64
	label.pixel_size = 0.012
	label.outline_size = 12
	label.modulate = color.lightened(0.3)
	root.add_child(label)

	_world.add_child(root)
	return root


func _clear_views() -> void:
	for id in _views:
		(_views[id] as Node3D).queue_free()
	_views.clear()


func _build_world() -> void:
	_world = Node3D.new()
	add_child(_world)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1b2430")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.8)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_world.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.shadow_enabled = true
	_world.add_child(sun)

	_camera = Camera3D.new()
	_camera.fov = 50
	_world.add_child(_camera)
	_camera.position = CAMERA_POS
	_camera.look_at(Vector3(0, 0, 0.5))

	# The arena is a unit-radius disc scaled to the current radius each frame.
	_arena = Node3D.new()
	_world.add_child(_arena)
	var edge := MeshInstance3D.new()
	var edge_mesh := CylinderMesh.new()
	edge_mesh.top_radius = 1.0
	edge_mesh.bottom_radius = 0.8
	edge_mesh.height = 1.0
	edge_mesh.radial_segments = 64
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color("e9ddc3")
	edge_mesh.material = edge_mat
	edge.mesh = edge_mesh
	edge.position.y = -0.5
	_arena.add_child(edge)
	var top := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0.95
	top_mesh.bottom_radius = 0.95
	top_mesh.height = 0.02
	top_mesh.radial_segments = 64
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color("c9a46a")
	top_mesh.material = top_mat
	top.mesh = top_mesh
	top.position.y = 0.005
	_arena.add_child(top)
	_world.visible = false


# --- UI --------------------------------------------------------------------

func _show(screen: String) -> void:
	_menu.visible = screen == "menu"
	_lobby.visible = screen == "lobby"
	_hud.visible = screen == "match"
	_world.visible = screen == "match"


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var box := _centered_box(layer)
	_menu = box.get_parent().get_parent() as Control
	_label(box, "ZOON", 48)
	_label(box, "Knock your friends off the arena.", 16)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.text = "Player%d" % _rng.randi_range(10, 99)
	box.add_child(_name_edit)
	_addr_edit = LineEdit.new()
	_addr_edit.placeholder_text = "Server address"
	_addr_edit.text = "127.0.0.1"
	box.add_child(_addr_edit)
	var create := Button.new()
	create.text = "Create room"
	create.pressed.connect(func() -> void: _connect("create"))
	box.add_child(create)
	var join_row := HBoxContainer.new()
	box.add_child(join_row)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Code"
	_code_edit.max_length = 4
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.text_changed.connect(func(t: String) -> void:
		_code_edit.text = t.to_upper()
		_code_edit.caret_column = t.length())
	join_row.add_child(_code_edit)
	var join := Button.new()
	join.text = "Join room"
	join.pressed.connect(func() -> void: _connect("join"))
	join_row.add_child(join)
	_status = _label(box, "", 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD

	var lbox := _centered_box(layer)
	_lobby = lbox.get_parent().get_parent() as Control
	_lobby_title = _label(lbox, "Room", 36)
	_label(lbox, "Share the code with friends: 2–4 players.", 14)
	_lobby_players = _label(lbox, "", 18)
	_arch_select = OptionButton.new()
	for n in ARCHETYPE_NAMES:
		_arch_select.add_item("%s  (weight %.2f, reach %.1f)" % [n.capitalize(),
			float(Rules.archetype(n)["weight"]), float(Rules.archetype(n)["reach"])])
	_arch_select.item_selected.connect(func(i: int) -> void:
		Net.set_archetype.rpc_id(1, ARCHETYPE_NAMES[i]))
	lbox.add_child(_arch_select)
	_start_button = Button.new()
	_start_button.pressed.connect(func() -> void: Net.start_match.rpc_id(1))
	lbox.add_child(_start_button)
	var leave := Button.new()
	leave.text = "Leave room"
	leave.pressed.connect(func() -> void: _leave_to_menu(""))
	lbox.add_child(leave)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	_hud_rows = VBoxContainer.new()
	_hud_rows.position = Vector2(16, 16)
	_hud.add_child(_hud_rows)
	_hud_top = _label(_hud, "", 22)
	_hud_top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud_top.offset_top = 12
	_hud_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud_msg = _label(_hud, "", 54)
	_hud_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hud_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud_msg.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hud_msg.add_theme_constant_override("outline_size", 12)
	_hud_msg.add_theme_color_override("font_outline_color", Color.BLACK)
	_charge_bar = ProgressBar.new()
	_charge_bar.max_value = 1.0
	_charge_bar.show_percentage = false
	_charge_bar.custom_minimum_size = Vector2(240, 14)
	_charge_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_charge_bar.offset_top = -60
	_charge_bar.offset_bottom = -46
	_charge_bar.offset_left = -120
	_charge_bar.offset_right = 120
	_hud.add_child(_charge_bar)
	var help := _label(_hud, "WASD move  ·  hold left mouse: charge swing, release to hit  ·  Space dodge  ·  Shift brace", 13)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.offset_left = 16
	help.offset_top = -30
	help.modulate = Color(1, 1, 1, 0.7)


func _rebuild_hud_rows() -> void:
	for c in _hud_rows.get_children():
		c.queue_free()
	_balance_bars.clear()
	for p in room["players"]:
		var id := int(p["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var swatch := ColorRect.new()
		swatch.color = slot_colors[_slot_of(id) % slot_colors.size()]
		swatch.custom_minimum_size = Vector2(14, 14)
		row.add_child(swatch)
		var stars := "●".repeat(int(p["wins"])) + "○".repeat(maxi(0, Rules.WINS_TO_MATCH - int(p["wins"])))
		var name_label := Label.new()
		name_label.text = "%s  %s" % [stars, p["name"]]
		name_label.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_label)
		var bar := ProgressBar.new()
		bar.max_value = Rules.BALANCE_MAX
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(140, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = swatch.color
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		_balance_bars[id] = bar
		_hud_rows.add_child(row)


func _update_hud() -> void:
	for fa in latest["f"]:
		var id := int(fa[0])
		if _balance_bars.has(id):
			var bar: ProgressBar = _balance_bars[id]
			var out := int(fa[9]) == Fighter.State.FALLING or int(fa[9]) == Fighter.State.OUT
			bar.value = 0.0 if out else float(fa[12])
	var ph := int(latest["ph"])
	var pt := float(latest["pt"])
	var ft := float(latest["ft"])
	var secs := int(ft)
	_hud_top.text = "Round %d   %d:%02d" % [int(latest["rn"]), secs / 60, secs % 60]
	var msg := ""
	match ph:
		RoundSim.Phase.COUNTDOWN:
			msg = str(ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.FIGHT:
			if pt < 0.8:
				msg = "FIGHT!"
			elif bool(latest["sd"]) and ft - Rules.SUDDEN_DEATH_AT < 2.0:
				msg = "SUDDEN DEATH"
		RoundSim.Phase.OVER:
			if int(latest["mw"]) != RoundSim.NO_WINNER:
				msg = "%s wins the match!" % _name_of(int(latest["mw"]))
			elif bool(latest["d"]):
				msg = "Draw! Round replays"
			else:
				msg = "%s wins the round" % _name_of(int(latest["w"]))
	_hud_msg.text = msg
	_charge_bar.visible = me != null and me.state == Fighter.State.CHARGING
	if me != null:
		_charge_bar.value = me.charge


func _centered_box(parent: Node) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	return box


func _label(parent: Node, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l
