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
## --anim-gallery sequences (see _start_gallery) and their default moments.
const GALLERY_SEQUENCES := {
	"walk": "0.80,0.87,0.94,1.01,1.08,1.15", "run": "0.80,0.86,0.92,0.98,1.04,1.10",
	"stop": "0.5,0.62,0.7,0.78,0.9,1.2", "turn": "0.45,0.52,0.58,0.65,0.75,0.9",
	"swing": "0.3,0.62,0.7,0.8,0.95,1.1", "hit": "0.22,0.3,0.45,0.7,0.88,1.0"}
const SEND_REDUNDANCY := 4
const ANIMAL_NAMES: Array[String] = ["panda", "bear", "rhino", "elephant", "tiger", "monkey", "crane", "kangaroo",
	"rabbit", "mouse", "frog", "duck"]
const CAMERA_POS := Vector3(0, 17, 13)
const CAMERA_LOOK := Vector3(0, 0, 0.5)
## The victory camera: where it sits relative to the Round's winner, what it
## looks at, and how long it takes to ease in (and back out).
const VICTORY_CAM_OFFSET := Vector3(0, 5.4, 6.8)
const VICTORY_CAM_LOOK := Vector3(0, 2.3, 0)  ## above the winner, so it stands below the HUD message
const VICTORY_CAM_EASE := 0.9
const VICTORY_TURN := 0.45  ## the winner turns to face the camera this far off square, so its moves read in profile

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
var _parry_banner: float = 0.0  ## seconds left to show "PARRY!"
var _hitstop: float = 0.0       ## seconds the other fighters freeze after a parry
var _flash: float = 0.0         ## screen flash strength (parry)
var _fov_kick: float = 0.0      ## camera punch-in strength (parry)
var _rumble: float = 0.0        ## low steady shake (an earthquake building)
var _twist_banner: float = 0.0  ## seconds left to show the twist's title
var _twist_title: String = ""
var _twists := Twists.new()     ## synced from snapshots, for drawing
var _parry_miss_played: bool = false
var _sig_was_ready: bool = true
var _spin_at: Dictionary = {}  ## fighter id -> clock time (s) its spin started, for the pose
var _last_state: Dictionary = {}  ## fighter id -> the state it was last drawn in (for the Dodge sound)
var _victory_id: int = -1  ## the Round's winner while its victory dance plays, else -1
var _victory_at: float = 0.0  ## clock time (s) the dance started
var _victory_cue: int = 0  ## next FighterAnim.victory_cues entry to fire
var _cam_blend: float = 0.0  ## 0 the arena camera, 1 framing the winner
var _cam_focus: Vector3 = Vector3.ZERO
var _victory_shots: int = 0  ## --screenshot: frames saved of the current dance
var _gallery: Dictionary = {}  ## --anim-gallery: the debug still scene (see _start_gallery)
var _anim_dt: float = 0.0  ## seconds of animation the fighter being posed moves on this frame (0 in hit-stop)
var _anim_still: bool = false  ## pose without any smoothing (the gallery's stills)
var _own_prev: Vector3 = Vector3.ZERO  ## the own fighter's predicted position before the last physics tick
var _own_err: Vector3 = Vector3.ZERO  ## a server correction of the own fighter, eased away rather than snapped
var _own_pos: Vector3 = Vector3.ZERO
var _match_time: float = 0.0
var _shots_taken: int = 0
## --screenshot: frames saved of awakened props (zoon_wake_N.png), and when the next is due.
var _wake_shots: int = 0
var _wake_shot_at: float = -1.0
var _cut_shots: Array[float] = []  ## --screenshot: _match_time of each Flash Cut frame still to save
var _cut_shots_taken: int = 0

# Bot brain
var _brain := BotBrain.new()  ## --bot: the same brain the server's bots use
var _rng := RandomNumberGenerator.new()

# Scene
var _world: Node3D
var _camera: Camera3D
var _arena: Node3D  ## the platform disc, scaled to the arena radius
var _arena_top_mesh: CylinderMesh
var _arena_edge_mesh: CylinderMesh
var _arena_view: ArenaView = null
var _backdrop: Backdrop  ## sky, fog and the misty bamboo valley around the arena
var _arena_id: String = ""
var _hazard: Hazard = Hazard.new()  ## synced from snapshots; used to predict the own fighter
var _views: Dictionary = {}  ## id -> Node3D
var _fx: Fx
var _sig_fx: SigFx  ## each Signature's look: glyph, Shockwave, dust, ink, trails
var _cut_fx: FlashCutFx  ## the Flash Cut's look: afterimages, ink slash, sliced flashes
var _sfx: Sfx
var _music: Music

# UI
var _menu: Control
var _name_edit: LineEdit
var _addr_edit: LineEdit
var _code_edit: LineEdit
var _status: Label
var _lobby: Control
var _lobby_title: Label
var _lobby_players: Label
var _roster: RoomRoster  ## the clickable "In the room" list (team switching)
var _add_bot_button: Button
var _remove_bot_button: Button
var _teams_button: Button  ## Free-for-all / Teams 2v2 (glossary: Team)
var _fighter_select: FighterSelect
var _arena_select: ArenaPicker
var _start_button: Button
var _start_pulse: Tween
var _hud: Control
var _hud_rows: HBoxContainer  ## one BalanceGauge per player
var _hud_top: Label
var _hud_msg: Label
var _charge_bar: ProgressBar
var _sig_label: Label
var _cut_hint: Label  ## "Space: Flash Cut" over the charge bar once the charge is full
var _flash_rect: ColorRect
var _parry_cue: ParryCue
var _hajime_cue: HajimeCue
var _twist_cue: TwistCue
var _mist: MistReveal  ## the Round-start mist torn off the Arena
var _ink_backdrop: InkBackdrop  ## the ink-wash valley behind the menu and Room
var _twists_check: WackoToggle  ## Wacko mode: Twists on or off
var _balance_bars: Dictionary = {}  ## id -> BalanceGauge


func _ready() -> void:
	is_bot = opts.has("bot")
	_brain.cut_keen = float(opts.get("bot-cut-keen", "1"))  ## --bot-cut-keen N: how keen a --bot is on Flash Cuts (playtests)
	_rng.randomize()
	_build_world()
	_fx = Fx.new()
	_fx.name = "Fx"
	_world.add_child(_fx)
	_sig_fx = SigFx.new()
	_sig_fx.name = "SigFx"
	_world.add_child(_sig_fx)
	_cut_fx = FlashCutFx.new()
	_cut_fx.name = "FlashCutFx"
	_world.add_child(_cut_fx)
	_mist = MistReveal.new()
	_mist.name = "MistReveal"
	_world.add_child(_mist)
	_mist.setup(_camera, _backdrop)
	_mist.gust.connect(_on_mist_gust)
	_mist.rush.connect(func(sound: String) -> void: _sfx.play(sound, -2.0))
	_sfx = Sfx.new()
	_sfx.name = "Sfx"
	add_child(_sfx)
	_music = Music.new()
	_music.name = "Music"
	add_child(_music)
	_build_ui()
	Net.room_state_received.connect(_on_room_state)
	Net.snapshot_received.connect(_on_snapshot)
	Net.error_received.connect(_on_error)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_show("menu")
	if opts.has("anim-gallery"):
		_start_gallery()
		return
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
	var animal := String(opts.get("animal", Rules.DEFAULT_ANIMAL))
	if _pending == "create":
		Net.create_room.rpc_id(1, _name_edit.text, animal)
	else:
		Net.join_room.rpc_id(1, _code_edit.text, _name_edit.text, animal)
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
		_apply_room_opts()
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
			if opts.has("arena"):
				Net.set_arena.rpc_id(1, String(opts["arena"]))
			Net.start_match.rpc_id(1)


func _refresh_lobby() -> void:
	_lobby_title.text = "Room  %s" % room["code"]
	var lines: Array[String] = []
	for p in room["players"]:
		var you := "  (you)" if int(p["id"]) == my_id else ""
		lines.append("•  %s — %s%s" % [p["name"], String(p["animal"]).capitalize(), you])
	_lobby_players.text = "\n".join(lines)
	var chip_colors := {}
	for p in room["players"]:
		chip_colors[int(p["id"])] = _color_of(int(p["id"]))
	_roster.set_players(room["players"], my_id, _teams_on(), chip_colors)
	_refresh_room_buttons()
	_arena_select.set_choice(String(room.get("arena", Rules.RANDOM_ARENA)))
	_twists_check.set_pressed_no_signal(bool(room.get("twists", Rules.TWISTS_DEFAULT_ON)))
	var mine := _player(my_id)
	var picks := {}
	for p in room["players"]:
		var a := String(p["animal"])
		var list: Array = picks.get(a, [])
		list.append(_color_of(int(p["id"])))
		picks[a] = list
	_fighter_select.set_picks(String(mine.get("animal", "")), picks)
	# --lobby-screenshot <dir>: save the Room screen once, 4 s in (debugging).
	if opts.has("lobby-screenshot") and not has_meta("lobby_shot"):
		set_meta("lobby_shot", true)
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			var path := "%s/zoon_room.png" % String(opts["lobby-screenshot"])
			get_viewport().get_texture().get_image().save_png(path)
			print("[client] screenshot saved to %s" % path))
	var count := (room["players"] as Array).size()
	var ready := count >= Rules.MIN_PLAYERS and _teams_ready()
	_start_button.disabled = not ready
	_start_button.text = "Start match  ▶" if ready else (
		"Both teams need a fighter" if count >= Rules.MIN_PLAYERS else "Waiting for players…")
	_set_start_pulse(ready)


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


func _animal_of(id: int) -> String:
	var p := _player(id)
	return Rules.clean_animal(String(p["animal"]) if not p.is_empty() else "")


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
	_end_victory()
	_cam_blend = 0.0
	_clear_views()
	_show("match")


func _exit_match() -> void:
	in_match = false
	_mist.stop()
	me = null
	_snaps.clear()
	latest = {}
	_clear_views()


func _on_snapshot(data: Dictionary) -> void:
	if not in_match:
		return
	if int(data["rn"]) != _round:
		# New round: everyone teleported to their spawn, so start fresh.
		var first_round := _round == -1  # the first this client sees in the match: the long run-in
		_round = int(data["rn"])
		_snaps.clear()
		me = null
		_end_victory()
		_render_tick = float(data["k"]) - INTERP_DELAY_TICKS
		# The countdown opens with a run through the bamboo, the mist torn away well before Hajime.
		if int(data["ph"]) == RoundSim.Phase.COUNTDOWN:
			_mist.play(float(data["pt"]), first_round)
	if int(data["ph"]) == RoundSim.Phase.COUNTDOWN:
		_mist.sync(float(data["pt"]))
	var arena_id := String(data.get("a", Rules.DEFAULT_ARENA))
	if arena_id != _arena_id:
		_set_arena(arena_id)
	_hazard.apply_array(data.get("hz", []))
	_twists.apply_array(data.get("tw", []))
	latest = data
	_snaps.append(data)
	while _snaps.size() > 30:
		_snaps.pop_front()
	_reconcile(data)
	for ev in data["ev"]:
		if _arena_view != null:
			_arena_view.on_event(ev)
		_on_event(ev, data)
		if String(ev["t"]) == "prop_wake" and opts.has("screenshot") and _wake_shot_at < 0.0 and _wake_shots < 6:
			_wake_shot_at = _match_time + 0.35  # a moment after an awakened prop starts its effect


## Effects and sounds for one event of the round (RoundSim.events).
func _on_event(ev: Dictionary, data: Dictionary) -> void:
	var mine := int(ev.get("id", ev.get("by", -1))) == my_id
	match String(ev["t"]):
		"fight":
			# The gong and the referee's "Hajime!" (begin).
			_sfx.play("round_hajime" if _sfx.has("round_hajime") else "round_start")
			_hajime_cue.play()
		"sudden_death":
			_sfx.play("sudden_death")
		"win":
			_sfx.play("match_win" if int(data["mw"]) != RoundSim.NO_WINNER else "round_win")
			_start_victory(int(ev["id"]))
		"draw":
			_sfx.play("draw")
		"ringout":
			_sfx.play("ring_out", -6.0)
			_sfx.play("%s_ring_out" % _animal_of(int(ev["id"])), -2.0)
			# Knocked off by a really strong hit: the splat gag, as for a Smash.
			if _launch_speed(int(ev["id"]), data) >= SplatCue.RINGOUT_SPEED:
				_splat_fx(int(ev["id"]), data)
		"swing":
			if bool(ev.get("spin", false)):
				_sfx.play("swing_release", 2.0, 0.8)
				if int(ev["id"]) != my_id:
					_start_spin(int(ev["id"]), Vector3(float(ev["x"]), 0.0, float(ev["z"])))
			else:
				_sfx.play("swing_release", linear_to_db(lerpf(0.5, 1.0, float(ev["c"]))), _rng.randf_range(0.95, 1.05))
		"hit":
			var c := float(ev["c"])
			_shake = maxf(_shake, 0.15 + 0.35 * c)
			if c >= Rules.FULL_CHARGE:
				_sfx.play("hit_full")
			else:
				_sfx.play("hit_%d" % _rng.randi_range(1, 3), 0.0, _rng.randf_range(0.95, 1.05))
			_sfx.play("knockback", -6.0)
			if bool(ev.get("cut", false)):
				_flash_cut_hit(ev)
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["to"]), data)
			# The tonal layer: the attacker's next note up the scale (not for a Twist's hits).
			if not bool(ev.get("twist", false)):
				_sfx.play_hit_note(int(ev["by"]), _round, int(data["k"]),
					c >= Rules.FULL_CHARGE or bool(ev.get("sig", false)))
		"parry":
			_parry_fx(Vector3(float(ev.get("x", 0.0)), 1.0, float(ev.get("z", 0.0))),
				int(ev.get("by", -1)) == my_id or int(ev.get("to", -1)) == my_id)
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["to"]), data)
		"sig":
			# Each animal's own call and move sound, else the generic cue.
			var own := "%s_signature" % _animal_of(int(ev["id"]))
			_sfx.play(own if _sfx.has(own) else "signature", 0.0 if mine else -5.0)
			_signature_start_fx(ev)
		"sig_fx":
			_signature_fx(ev)
		"shove":
			# A Shockwave shoved a fighter: dust at its feet and a soft thump.
			_juice(_sig_fx.shove(Vector3(float(ev["x"]), 0.0, float(ev["z"])), float(ev.get("k", 1.0))))
			_sfx.play("impact_thud", -12.0, _rng.randf_range(1.1, 1.3))
		"stalk_hit":
			# A club bit into Bamboo Grove's stalks (the view does the splinters):
			# a high woody tok, and a heavy crash with a rustle when it comes down.
			if int(ev["left"]) > 0:
				_sfx.play("impact_thud", -4.0, _rng.randf_range(1.75, 1.95))
			else:
				_sfx.play("impact_thud", -1.0, _rng.randf_range(1.35, 1.45))
				_sfx.play("impact_thud", -3.0, _rng.randf_range(0.75, 0.85))
				_sfx.play("edge_crumble", -9.0, 1.4)
				_shake = maxf(_shake, 0.15)
		"twist":
			var k := String(ev["k"])
			_twist_title = String(Rules.TWISTS.get(k, {}).get("title", k)).to_upper() + "!"
			_twist_cue.play(k, _twist_title)  # its own look replaces the plain banner
			_sfx.play("twist_" + k if _sfx.has("twist_" + k) else "twist")
		"twist_fx":
			_twist_fx(ev)


## The Round's winner starts its victory dance and its jingle (look and sound only).
func _start_victory(id: int) -> void:
	if id == _victory_id:
		return
	_victory_id = id
	_victory_at = Time.get_ticks_msec() / 1000.0
	_victory_cue = 0
	_victory_shots = 0
	var jingle := "victory_" + _animal_of(id)
	if _sfx.has(jingle):
		_sfx.play(jingle)


func _end_victory() -> void:
	_victory_id = -1
	_last_state.clear()


## Seconds into the winner's dance for fighter id, or -1 if it is not dancing.
func _victory_time(id: int) -> float:
	if id != _victory_id:
		return -1.0
	return Time.get_ticks_msec() / 1000.0 - _victory_at


## The winner faces the camera (turned a little), easing round from facing.
func _victory_facing(pos: Vector3, facing: Vector2, t: float) -> Vector2:
	var to_cam := Vector2(_camera.position.x - pos.x, _camera.position.z - pos.z)
	if to_cam.length_squared() < 0.0001:
		to_cam = Vector2(0, 1)
	var want := to_cam.normalized().rotated(VICTORY_TURN)
	var from := facing.normalized() if facing.length_squared() > 0.0001 else want
	return from.slerp(want, smoothstep(0.0, 0.35, t))


## Fires the victory dance's marked moments (dust, breath, sparkle) as they pass.
func _victory_cues(view: Node3D, animal: String, t: float) -> void:
	var cues := FighterAnim.victory_cues(animal)
	while _victory_cue < cues.size() and t >= float(cues[_victory_cue][0]):
		var kind := String(cues[_victory_cue][1])
		_victory_cue += 1
		var body := view.get_node("Body") as Node3D
		var at := view.to_global(body.position * Vector3(1, 0, 1))
		var head := view.to_global(body.transform * Vector3(0, float(view.get_meta("head_top")) * 0.85, -0.3))
		match kind:
			"thud":
				_fx.ring(at + Vector3(0, 0.05, 0), Color(0.9, 0.8, 0.6, 0.85), 1.8, 0.35, 0.12)
				_fx.sparks(at + Vector3(0, 0.2, 0), Color(0.75, 0.62, 0.45), 18, 5.0)
				_sfx.play("impact_thud", -8.0, _rng.randf_range(0.9, 1.05))
				_shake = maxf(_shake, 0.12)
			"puff":
				_fx.sparks(head, Color(0.95, 0.95, 0.95), 10, 3.0)
			"sparkle":
				_fx.sparks(head + Vector3(0, 0.3, 0), Color(1.0, 0.82, 0.35), 36, 6.0)
			"splash":
				_fx.sparks(head, Color(0.85, 0.3, 0.35), 14, 3.5)


## A Flash Cut sliced a fighter: the slice rings out, the victim flashes white
## and a beat of hit-stop sells the cut.
func _flash_cut_hit(ev: Dictionary) -> void:
	_sfx.play("slice", 0.0 if int(ev["by"]) == my_id or int(ev["to"]) == my_id else -3.0, _rng.randf_range(0.96, 1.04))
	_hitstop = maxf(_hitstop, 0.05)
	_shake = maxf(_shake, 0.3)
	var victim: Node3D = _views.get(int(ev["to"]))
	var cutter: Node3D = _views.get(int(ev["by"]))
	if victim == null:
		return
	var across := Vector2(1, 0)
	if cutter != null:
		var d := Vector2(victim.position.x - cutter.position.x, victim.position.z - cutter.position.z)
		var fwd := Vector2(-sin(cutter.rotation.y), -cos(cutter.rotation.y))
		across = Vector2(-fwd.y, fwd.x)
		if across.dot(d) < 0.0:
			across = -across
	_cut_fx.slice(int(ev["to"]), victim, across)


## A fighter's Flash Cut look for this frame, after its pose: its afterimages
## and slash, its glow, and the cut's sound as it starts (from the drawn state,
## so the own predicted cut sounds at once).
func _flash_cut_look(id: int, view: Node3D, state: int) -> void:
	if _cut_fx.track(id, view, state):
		_sfx.play("flash_cut", 0.0 if id == my_id else -5.0, _rng.randf_range(0.97, 1.03))
		if id == my_id:
			_shake = maxf(_shake, 0.15)
		# --screenshot: also catch the first few Flash Cuts mid-dash, ending and after.
		if opts.has("screenshot") and _cut_shots_taken + _cut_shots.size() < 9:
			for after: float in [0.1, 0.3, 0.6]:
				_cut_shots.append(_match_time + after)


## A fully charged swing: the fighter spins, and a ring shows its reach.
func _start_spin(id: int, at: Vector3) -> void:
	_spin_at[id] = Time.get_ticks_msec() / 1000.0
	var animal := _animal_of(id)
	var reach := float(Rules.archetype(Rules.archetype_of(animal))["reach"]) * Rules.trait_mod(animal, "reach")
	_fx.ring(at, Color(1.0, 0.95, 0.75, 0.75), reach * Rules.SPIN_REACH_MULT, 0.25, 0.08)


func _is_spinning(id: int) -> bool:
	return _spin_at.has(id) and Time.get_ticks_msec() / 1000.0 - float(_spin_at[id]) < Rules.SWING_RECOVERY + 0.05


## A successful parry: freeze, flash, punch in, ring out and ring the bell.
## yours: the local player parried or was parried (a bigger cue).
func _parry_fx(at: Vector3, yours: bool) -> void:
	_sfx.play("parry")
	_parry_cue.play(yours)
	_shake = maxf(_shake, 0.45)
	_parry_banner = 0.8
	_hitstop = 0.09
	_flash = 1.0
	_fov_kick = 1.0
	_fx.ring(at - Vector3(0, 0.9, 0), Color(1.0, 0.85, 0.3, 0.9), 2.8, 0.35, 0.16)
	_fx.ring(at - Vector3(0, 0.9, 0), Color(1, 1, 1, 0.8), 1.6, 0.2, 0.1)
	_fx.sparks(at, Color(1.0, 0.82, 0.35), 48, 11.0)


## A signature's impact where the server applied it (the "sig_fx" event):
## SigFx draws it and its Shockwave; the thump and the screen juice are here.
func _signature_fx(ev: Dictionary) -> void:
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	var facing := Vector2(float(ev["fx"]), float(ev["fz"]))
	var animal := _animal_of(int(ev["id"]))
	var s := Rules.signature(animal)
	_juice(_sig_fx.impact(ev, animal))
	match String(ev["k"]):
		"pull":
			_fx.tongue(at, facing, float(s.get("range", 5.0)))
		"strike", "trample":
			_sfx.play("impact_thud", 0.0, _rng.randf_range(0.8, 0.95))
		"land":
			_sfx.play("impact_thud", -3.0, 1.05)
		"pop":
			_sfx.play("impact_thud", -4.0, 1.25)


## A signature starts (the "sig" event): its character flashes over the fighter.
func _signature_start_fx(ev: Dictionary) -> void:
	var id := int(ev["id"])
	var view: Node3D = _views.get(id)
	var at := Vector3(float(ev.get("x", 0.0)), 0.0, float(ev.get("z", 0.0)))
	var facing := Vector2(0, -1)
	var head_top := 1.6
	if view != null:
		at = view.position if not ev.has("x") else at
		facing = Vector2(-sin(view.rotation.y), -cos(view.rotation.y))
		head_top = float(view.get_meta("head_top", head_top))
	_juice(_sig_fx.start(_animal_of(id), at, facing, head_top))


## Screen juice a signature effect asks for: shake, hit-stop, a camera punch-in
## and a flash, each only ever raised.
func _juice(j: Dictionary) -> void:
	_shake = maxf(_shake, float(j.get("shake", 0.0)))
	_hitstop = maxf(_hitstop, float(j.get("hitstop", 0.0)))
	_fov_kick = maxf(_fov_kick, float(j.get("kick", 0.0)))
	_flash = maxf(_flash, float(j.get("flash", 0.0)))


func _twist_fx(ev: Dictionary) -> void:
	match String(ev["k"]):
		"coconut":
			var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
			_fx.ring(at, Color(0.9, 0.8, 0.6, 0.8), Rules.COCONUT_RADIUS * 1.3, 0.3)
			_fx.sparks(at + Vector3(0, 0.3, 0), Color(0.95, 0.95, 0.85), 24, 6.0)
			_sfx.play("impact_thud", -2.0, _rng.randf_range(0.95, 1.15))
			_shake = maxf(_shake, 0.2)
		"quake":
			_sfx.play("impact_thud", 0.0, 0.7)
			_shake = maxf(_shake, 0.7)
		"peach":
			_fx.sparks(Vector3(float(ev["x"]), 0.6, float(ev["z"])), Color(1.0, 0.8, 0.4), 40, 7.0)
			_sfx.play("signature_ready", 0.0 if int(ev["id"]) == my_id else -6.0)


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
		me.set_animal(_animal_of(my_id))
	var predicted := me.pos
	me.apply_array(mine)
	# The server's word on the own fighter: a parry still held past its window
	# caught nothing (a caught one would be back to normal).
	if me.state == Fighter.State.PARRY and me.state_time > me.parry_window():
		if not _parry_miss_played:
			_parry_miss_played = true
			_sfx.play("parry_miss", -8.0)
	elif me.state != Fighter.State.PARRY:
		_parry_miss_played = false
	var ready := me.sig_cooldown <= 0.0
	if ready and not _sig_was_ready and not fresh:
		_sfx.play("signature_ready", -12.0)
	_sig_was_ready = ready
	var ack := int(data["ack"])
	while not _history.is_empty() and _history[0].seq <= ack:
		_history.pop_front()
	if int(data["ph"]) != RoundSim.Phase.COUNTDOWN:
		for f in _history:
			me.step(f, Rules.DT, float(data["r"]), _hazard)
	if fresh:
		_own_pos = me.pos
		_own_prev = me.pos
		_own_err = Vector3.ZERO
	else:
		# A small correction is eased away on screen (see _process) instead of jumping.
		var fix := me.pos - predicted
		_own_prev += fix
		if fix.length() < 3.0:
			_own_err -= fix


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
	if me != null:
		_own_prev = me.pos  # drawn between this and the stepped position (see _process)
	if me != null and int(latest["ph"]) != RoundSim.Phase.COUNTDOWN:
		me.step(f, Rules.DT, float(latest["r"]), _hazard)
		if me.released_swing >= Rules.FULL_CHARGE:
			_start_spin(my_id, me.pos)  # the own spin shows at once, not a snapshot later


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
	f.parry = Input.is_key_pressed(KEY_SHIFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	f.signature = Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_Q) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)


## Plays by itself with the shared BotBrain, chasing the nearest opponent
## (in Teams mode, only the other team).
func _bot_input(f: InputFrame) -> void:
	var targets: Array = []
	for a in latest["f"]:
		var id := int(a[0])
		if id == my_id or _is_teammate(id):
			continue
		targets.append({"pos": Vector3(float(a[1]), float(a[2]), float(a[3])), "state": int(a[9])})
	_brain.think(me, targets, float(latest["r"]), f, _hazard)


func _bot_exit(code: int, why: String) -> void:
	if not is_bot:
		return
	print("[client] bot exiting: %s" % why)
	get_tree().quit(code)


# --- Drawing ---------------------------------------------------------------

func _process(delta: float) -> void:
	if not _gallery.is_empty():
		_gallery_step()
		return
	if not in_match or _snaps.is_empty():
		return
	var newest := float(_snaps.back()["k"])
	var target := newest - INTERP_DELAY_TICKS
	# Hit-stop: after a parry everyone else freezes for a beat.
	var anim_delta := delta
	if _hitstop > 0.0:
		_hitstop -= delta
		anim_delta = 0.0
	_render_tick += anim_delta * Rules.TICK_RATE
	if absf(_render_tick - target) > 10.0:
		_render_tick = target
	else:
		# Drift gently toward the target, the same at any frame rate, so remote fighters
		# glide at an even pace instead of surging with each snapshot's arrival.
		_render_tick += (target - _render_tick) * (1.0 - exp(-2.5 * delta))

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
	if _arena_view != null:
		_arena_view.update_view(_hazard, lerpf(float(a["ft"]), float(b["ft"]), t), radius, delta)
		_shake = maxf(_shake, _arena_view.take_shake())

	var seen := {}
	for fa in latest["f"]:
		var id := int(fa[0])
		seen[id] = true
		if not _views.has(id):
			_views[id] = _make_view(id)
		var view: Node3D = _views[id]
		if id == my_id and me != null:
			# Between the last two predicted ticks (physics runs at the tick rate, slower
			# than the screen), plus any server correction still being eased away.
			_own_err *= exp(-10.0 * delta)
			var own_at := _own_prev.lerp(me.pos, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)) + _own_err
			if _own_pos.distance_to(own_at) > 3.0:
				own_at = me.pos
				_own_err = Vector3.ZERO
			_own_pos = own_at
			_anim_dt = delta
			var own_vt := _victory_time(id)
			var own_facing := me.facing if own_vt < 0.0 else _victory_facing(_own_pos, me.facing, own_vt)
			_dodge_sound(id, me.state)
			_sig_fx.track(id, me.animal, _own_pos, me.state, me.sig_buff, delta)
			_pose(view, _own_pos, own_facing, me.state, me.state_time, me.charge, me.parry_window(),
				me.animal, me.sig_buff, _is_spinning(my_id), me.vel, own_vt)
			_flash_cut_look(id, view, me.state)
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
		# Within one state, its clock, charge and velocity glide between snapshots too
		# (taking them from the nearer snapshot made swings and walks step at its rate).
		var st := float(src[10])
		var charge := float(src[11])
		var vel := Vector3(float(src[4]), float(src[5]), float(src[6]))
		if pa != pb and int(pa[9]) == int(pb[9]) and float(pb[10]) >= float(pa[10]):
			st = lerpf(float(pa[10]), float(pb[10]), t)
			charge = lerpf(float(pa[11]), float(pb[11]), t)
			vel = Vector3(float(pa[4]), float(pa[5]), float(pa[6])).lerp(Vector3(float(pb[4]), float(pb[5]), float(pb[6])), t)
		_anim_dt = anim_delta
		var window := Rules.PARRY_WINDOW * Rules.trait_mod(_animal_of(id), "parry_window")
		var vt := _victory_time(id)
		if vt >= 0.0:
			facing = _victory_facing(pos, facing, vt)
		_dodge_sound(id, int(src[9]))
		_sig_fx.track(id, _animal_of(id), pos, int(src[9]), float(src[18]) if src.size() > 18 else 0.0, delta)
		_pose(view, pos, facing, int(src[9]), st, charge, window,
			_animal_of(id), float(src[18]) if src.size() > 18 else 0.0, _is_spinning(id), vel, vt)
		_flash_cut_look(id, view, int(src[9]))
	# Low Balance flushes the fur red (BalanceTint), over _pose's flashes.
	for fa in latest["f"]:
		var tv: Node3D = _views.get(int(fa[0]))
		BalanceTint.of(tv).update(tv, float(fa[12]), _round, delta)
	for id in _views.keys():
		if not seen.has(id):
			(_views[id] as Node3D).queue_free()
			_views.erase(id)
		elif SplatCue.hiding(get_tree(), id):
			(_views[id] as Node3D).visible = false  # away in the Smash gag

	_match_time += delta
	_maybe_screenshot()
	_shake = maxf(0.0, _shake - delta)
	_parry_banner = maxf(0.0, _parry_banner - delta)
	_twist_banner = maxf(0.0, _twist_banner - delta)
	_fx.update_twist(_twists)
	# An earthquake rumbles before it strikes.
	_rumble = 0.12 if _twists.kind == "quake" else 0.0
	var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * maxf(_shake, _rumble) * 0.6
	# The camera eases in to frame the Round's winner while it dances, and back out.
	var dancing := _victory_id != -1 and _views.has(_victory_id)
	if dancing:
		var winner_view: Node3D = _views[_victory_id]
		_cam_focus = Vector3(winner_view.position.x, 0.0, winner_view.position.z)
		_victory_cues(winner_view, _animal_of(_victory_id), _victory_time(_victory_id))
	_cam_blend = move_toward(_cam_blend, 1.0 if dancing else 0.0, delta / VICTORY_CAM_EASE)
	_place_camera(jitter)
	if dancing:
		_maybe_victory_screenshot(_victory_time(_victory_id))
	_fov_kick = maxf(0.0, _fov_kick - delta * 4.0)
	_camera.fov = 50.0 - 6.0 * ease(_fov_kick, 2.0) + _mist.fov_offset()
	_mist.drive_camera()
	_flash = maxf(0.0, _flash - delta * 6.0)
	_flash_rect.color.a = 0.35 * _flash
	_update_hud()


## The camera between its arena spot and framing the winner (_cam_blend), shaken by jitter.
func _place_camera(jitter: Vector3) -> void:
	var b := smoothstep(0.0, 1.0, _cam_blend)
	var at := CAMERA_POS.lerp(_cam_focus + VICTORY_CAM_OFFSET, b)
	var look := CAMERA_LOOK.lerp(_cam_focus + VICTORY_CAM_LOOK, b)
	_camera.look_at_from_position(at + jitter, look + jitter)


## The Round-start forest splits and the mist is torn away: a jolt (the
## gust's whoosh is in the run-in's own sound).
func _on_mist_gust() -> void:
	_shake = maxf(_shake, 0.35)


## The Dodge's whoosh, once as a fighter rolls; softer for other fighters.
func _dodge_sound(id: int, state: int) -> void:
	if state == Fighter.State.DODGE and int(_last_state.get(id, -1)) != Fighter.State.DODGE:
		_sfx.play("dodge", 0.0 if id == my_id else -6.0, _rng.randf_range(0.95, 1.08))
	_last_state[id] = state


## --screenshot <dir>: also save the winner's victory dance at a few moments.
func _maybe_victory_screenshot(t: float) -> void:
	var due: Array[float] = [0.4, 1.0, 1.6, 2.2, 2.8]
	if not opts.has("screenshot") or _victory_shots >= due.size() or t < due[_victory_shots]:
		return
	_victory_shots += 1
	var path := "%s/zoon_victory_r%d_%d.png" % [String(opts["screenshot"]), _round, _victory_shots]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


## --anim-gallery <dir> (debugging, needs a window): a still scene of fighters
## playing one animation, saved as a PNG per moment, then quits.
##   --anim victory|signature|dodge|cut|sigfx|mist   (default victory; cut: the Flash Cut's dash
##                                    then recovery, times as fractions of both; mist: the Round-start
##                                    MistReveal on four fighters at their spawns, through the arena camera;
##                                    add --mist-quick for the later Rounds' short run-in)
##   --anim-animal <animal>           one fighter alone, through the victory camera
##                                    (sigfx: through the arena camera)
##   --anim-times 0.2,0.5,...         seconds into a victory; fractions of a signature or dodge;
##                                    sigfx: seconds after the signature's impact (SigFx.demo)
##   --anim walk|run|stop|turn|swing|hit  short sequences played through FighterMotion (its
##                                    smoothing pre-rolled at 60 fps up to each moment): t is seconds
##                                    in; the fighter faces right and moves on a treadmill
##   --anim-speed <fraction>          walk: of the archetype's speed (default 0.45)
##   --anim smash|smash_corner        the splat gag (SplatCue), big or in a corner, through the
##                                    arena camera; t is seconds in. Without --anim-animal, each
##                                    animal in turn (a row of the sheet each, at 3 moments)
##   --arena <id>                     (default dojo)
func _start_gallery() -> void:
	var kind := String(opts.get("anim", "victory"))
	var only := String(opts.get("anim-animal", ""))
	var animals: Array[String] = []
	if only != "":
		animals.append(only)
	else:
		animals.assign(ANIMAL_NAMES)
	var default_times := "0.3,0.9,1.5,2.1,2.7,3.3" if kind == "victory" else "0.1,0.3,0.5,0.7,0.9"
	if kind == "sigfx":
		default_times = "0.0,0.08,0.2,0.35,0.55,0.8"
	elif kind == "mist":
		default_times = "0.1,0.5,0.9,1.05,1.3,1.6,1.9,2.2,2.4" if not opts.has("mist-quick") else "0.05,0.2,0.36,0.5,0.8,1.1,1.36,1.5"
		if only == "":
			animals.resize(4)  # a Round's worth, on their spawn points
	elif kind == "smash":
		default_times = "0.12,0.35,0.7,1.12,1.6,1.72,1.8,2.1,2.5,3.0,3.5,3.9" if only != "" else "1.85,2.2,3.3"
	elif kind == "smash_corner":
		default_times = "0.1,0.3,0.55,0.75,1.1,1.25,1.4,1.7,2.0" if only != "" else "0.3,1.3,1.75"
	elif GALLERY_SEQUENCES.has(kind):
		default_times = String(GALLERY_SEQUENCES[kind])
	_anim_still = not GALLERY_SEQUENCES.has(kind)
	var times: Array[float] = []
	for part in String(opts.get("anim-times", default_times)).split(","):
		times.append(float(part))
	var views: Array[Node3D] = []
	var spots: Array[Vector3] = []
	for i in animals.size():
		var v := build_fighter_model(animals[i], slot_colors[i % slot_colors.size()])
		var label := Label3D.new()
		label.text = animals[i]
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = float(v.get_meta("head_top")) + 0.5
		label.font_size = 56
		label.pixel_size = 0.012
		label.outline_size = 12
		v.add_child(label)
		_world.add_child(v)
		views.append(v)
		if kind == "mist":
			var ang := TAU * i / animals.size() + PI / 4.0
			spots.append(Vector3(cos(ang), 0.0, sin(ang)) * Rules.SPAWN_RADIUS)
		elif kind == "smash_corner":
			spots.append(Vector3(-4.0, 0.0, -3.0) if i % 2 == 0 else Vector3(4.0, 0.0, 3.0))
		elif animals.size() == 1 or kind == "smash":
			spots.append(Vector3.ZERO)
		else:
			spots.append(Vector3((i % 4 - 1.5) * 3.2, 0.0, (floorf(i / 4.0) - 1.0) * 4.4 + 0.6))
	_set_arena(String(opts.get("arena", "dojo")))
	_arena.scale = Vector3(Rules.ARENA_RADIUS, 1.0, Rules.ARENA_RADIUS)
	_arena_view.update_view(_hazard, 0.0, Rules.ARENA_RADIUS, 0.0)
	_show("match")
	var splat := kind.begins_with("smash")
	_hud.visible = splat
	for c in _hud.get_children():
		c.visible = false
	var per := times.size()
	if splat:
		# One animal after another, each through all the moments.
		var each := times.duplicate()
		for k in animals.size() - 1:
			times.append_array(each)
	_cam_focus = Vector3.ZERO
	_cam_blend = 1.0 if animals.size() == 1 and kind != "sigfx" and kind != "mist" and not splat else 0.0
	_gallery = {"kind": kind, "tag": only if only != "" else "all", "animals": animals, "views": views,
		"spots": spots, "times": times, "i": 0, "frame": 0, "dir": String(opts["anim-gallery"]), "per": per}


func _gallery_step() -> void:
	var times: Array = _gallery["times"]
	var i := int(_gallery["i"])
	if i >= times.size():
		_gallery_sheet()
		get_tree().quit()
		return
	var t := float(times[i])
	var animals: Array = _gallery["animals"]
	var views: Array = _gallery["views"]
	var spots: Array = _gallery["spots"]
	for j in animals.size():
		_gallery_pose(views[j] as Node3D, String(animals[j]), spots[j] as Vector3, String(_gallery["kind"]), t)
	if String(_gallery["kind"]) == "sigfx" and int(_gallery["frame"]) == 0:
		_sig_fx.clear()
		for j in animals.size():
			var v := views[j] as Node3D
			_sig_fx.demo(String(animals[j]), spots[j] as Vector3, Vector2(1, 0), t, float(v.get_meta("head_top")))
	_place_camera(Vector3.ZERO)
	if String(_gallery["kind"]).begins_with("smash"):
		var k := i / int(_gallery["per"])
		var splat := _gallery.get("splat") as SplatCue
		if int(_gallery.get("splat_k", -1)) != k:
			if splat != null:
				splat.queue_free()
			splat = SplatCue.new()
			_hud.add_child(splat)
			splat.launch(k, String(animals[k]), slot_colors[k % slot_colors.size()],
				build_fighter_model(String(animals[k]), slot_colors[k % slot_colors.size()]),
				(views[k] as Node3D).global_transform, _camera, String(_gallery["kind"]) == "smash")
			_gallery["splat"] = splat
			_gallery["splat_k"] = k
		splat.seek(t)
		for j in views.size():
			(views[j] as Node3D).visible = j == k and not splat.hides(k)
	if GALLERY_SEQUENCES.has(String(_gallery["kind"])) and animals.size() == 1:
		# Close and from the side, so steps and swings read in profile.
		var h := float((views[0] as Node3D).get_meta("h", 2.0))
		_camera.look_at_from_position(Vector3(0.6, h * 0.9, h * 2.4), Vector3(0, h * 0.45, 0))
	if String(_gallery["kind"]) == "mist":
		_mist.seek(t, not opts.has("mist-quick"))
		_camera.fov = 50.0 + _mist.fov_offset()
		_mist.drive_camera()
	_gallery["frame"] = int(_gallery["frame"]) + 1
	if int(_gallery["frame"]) >= 4:  # let a few frames render first
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		if String(_gallery["kind"]) == "mist":
			var one := "%s/mist_%s_%dms.png" % [_gallery["dir"], _arena_id, int(t * 1000.0)]
			shot.save_png(one)
			print("[client] screenshot saved to %s" % one)
		var shots: Array = _gallery.get("shots", [])
		shots.append(shot)
		_gallery["shots"] = shots
		_gallery["i"] = i + 1
		_gallery["frame"] = 0


## The gallery's moments side by side (a row of up to 3, wrapping), saved as one PNG.
func _gallery_sheet() -> void:
	var shots: Array = _gallery.get("shots", [])
	if shots.is_empty():
		return
	var first := shots[0] as Image
	var w := first.get_width() / 2
	var h := first.get_height() / 2
	var cols := mini(3, shots.size())
	var rows := ceili(shots.size() / float(cols))
	var sheet := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for n in shots.size():
		var img := shots[n] as Image
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((n % cols) * w, (n / cols) * h))
	var path := "%s/%s_%s.png" % [_gallery["dir"], _gallery["kind"], _gallery["tag"] if _gallery["kind"] != "mist" else _arena_id]
	sheet.save_png(path)
	print("[client] screenshot saved to %s" % path)


## One gallery fighter at moment t, with the height the simulation would give a leap or flap.
func _gallery_pose(view: Node3D, animal: String, spot: Vector3, kind: String, t: float) -> void:
	var side := Vector2(1, 0)  # face right, so leaps and rolls show in profile
	if GALLERY_SEQUENCES.has(kind):
		# Replay the sequence from its start at 60 fps, so the smoothing is what a match shows.
		view.remove_meta("motion")
		_anim_dt = 1.0 / 60.0
		for i in int(round(t * 60.0)) + 1:
			var m := _gallery_moment(animal, kind, i / 60.0)
			_pose(view, spot + Vector3(0, float(m["y"]), 0), m["facing"] as Vector2, int(m["state"]), float(m["st"]),
				float(m["charge"]), Rules.PARRY_WINDOW, animal, 0.0, false, m["vel"] as Vector3)
		return
	match kind:
		"victory":
			_pose(view, spot, _victory_facing(spot, Vector2(0, 1), 1.0), Fighter.State.NORMAL, 0.0, 0.0, 0.0,
				animal, 0.0, false, Vector3.ZERO, t)
		"dodge":
			_pose(view, spot, Vector2(0, 1), Fighter.State.DODGE, t * Rules.DODGE_TIME, 0.0, 0.0, animal, 0.0, false,
				Vector3(Rules.DODGE_SPEED, 0, 0))
		"cut":
			# t: a fraction of the whole Flash Cut, the dash and then its recovery.
			var st := t * (Rules.FLASH_CUT_TIME + Rules.FLASH_CUT_RECOVERY)
			var dashing := st < Rules.FLASH_CUT_TIME
			_pose(view, spot, side, Fighter.State.FLASH_CUT if dashing else Fighter.State.FLASH_CUT_RECOVERY,
				st if dashing else st - Rules.FLASH_CUT_TIME, 0.0, 0.0, animal, 0.0, false,
				Vector3(Rules.FLASH_CUT_DISTANCE / Rules.FLASH_CUT_TIME, 0, 0) if dashing else Vector3.ZERO)
		"sigfx":
			_pose(view, spot, side, Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		"smash", "smash_corner":
			_pose(view, spot, Vector2(0.4, 1).normalized(), Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		"mist":
			_pose(view, spot, Vector2(-spot.x, -spot.z).normalized(), Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		_:
			var sig := Rules.signature(animal)
			var dur := float(sig.get("time", 0.5))
			var pos := spot
			match String(sig.get("kind", "")):
				"buff":
					_pose(view, spot, side, Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, dur * (1.0 - t))
					return
				"leap":
					var st := t * dur
					pos.y = Rules.GRAVITY * dur * 0.5 * st - Rules.GRAVITY * st * st * 0.5
				"flap":
					dur = 2.0 * float(sig.get("lift", 8.0)) / Rules.GRAVITY
					var st := t * dur
					pos.y = maxf(0.0, float(sig.get("lift", 8.0)) * st - Rules.GRAVITY * st * st * 0.5)
			_pose(view, pos, side, Fighter.State.SIGNATURE, t * dur, 0.0, 0.0, animal, 0.0)


## A gallery sequence at time t: the state, clock, charge, velocity, facing and height a match would give.
func _gallery_moment(animal: String, kind: String, t: float) -> Dictionary:
	var top := float(Rules.archetype(Rules.archetype_of(animal))["speed"]) * Rules.trait_mod(animal, "speed")
	var m := {"state": Fighter.State.NORMAL, "st": t, "charge": 0.0, "vel": Vector3.ZERO, "facing": Vector2(1, 0), "y": 0.0}
	match kind:
		"walk":
			m["vel"] = Vector3(top * float(opts.get("anim-speed", "0.45")) * smoothstep(0.0, 0.3, t), 0, 0)
		"run":
			m["vel"] = Vector3(top * smoothstep(0.0, 0.3, t), 0, 0)
		"stop":
			m["vel"] = Vector3(top * smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.55, 0.7, t)), 0, 0)
		"turn":
			var k := smoothstep(0.5, 0.75, t)
			m["facing"] = Vector2(1, 0) if t < 0.5 else Vector2(-1, 0)
			m["vel"] = Vector3(top * smoothstep(0.0, 0.3, t) * lerpf(1.0, -1.0, k), 0, 0)
		"swing":
			if t < 0.6:
				m["state"] = Fighter.State.CHARGING
				m["charge"] = 0.7 * t / 0.6
			elif t < 0.6 + Rules.SWING_RECOVERY:
				m["state"] = Fighter.State.SWING
				m["st"] = t - 0.6
			else:
				m["st"] = t - 0.6 - Rules.SWING_RECOVERY
		"hit":
			if t >= 0.25 and t < 0.85:
				var k := (t - 0.25) / 0.6
				m["state"] = Fighter.State.KNOCKBACK
				m["st"] = t - 0.25
				m["vel"] = Vector3(-9.0 * (1.0 - k), 0, 0)
				m["y"] = 0.9 * sin(PI * k)
	return m


## --screenshot <dir>: save a frame 2s, 6s and 12s into each match (debugging).
func _maybe_screenshot() -> void:
	if opts.has("screenshot") and _wake_shot_at >= 0.0 and _match_time >= _wake_shot_at:
		_wake_shot_at = -1.0
		_wake_shots += 1
		var wake_path := "%s/zoon_wake_%d.png" % [String(opts["screenshot"]), _wake_shots]
		get_viewport().get_texture().get_image().save_png(wake_path)
		print("[client] screenshot saved to %s" % wake_path)
	if opts.has("screenshot") and not _cut_shots.is_empty() and _match_time >= _cut_shots[0]:
		_cut_shots.pop_front()
		_cut_shots_taken += 1
		var cut_path := "%s/zoon_cut_%d.png" % [String(opts["screenshot"]), _cut_shots_taken]
		get_viewport().get_texture().get_image().save_png(cut_path)
		print("[client] screenshot saved to %s" % cut_path)
	if not opts.has("screenshot") or _shots_taken >= 3:
		return
	var due: Array[float] = [2.0, 6.0, 12.0]
	if _match_time < due[_shots_taken]:
		return
	_shots_taken += 1
	var path := "%s/zoon_%d.png" % [String(opts["screenshot"]), _shots_taken]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


## parry_window: how long this fighter's parry is live (its trait included).
## animal and sig_buff: for how its signature looks. vel: its velocity, for the
## Dodge roll's direction. victory_t: seconds into its victory dance, or < 0.
## Body animation beyond squash and the club is FighterAnim's (look only).
func _pose(view: Node3D, pos: Vector3, facing: Vector2, state: int, state_time: float, charge: float, parry_window: float,
		animal: String, sig_buff: float, spinning := false, vel := Vector3.ZERO, victory_t := -1.0) -> void:
	view.visible = state != Fighter.State.OUT
	view.position = pos
	# Smoothing (FighterMotion): the facing turns rather than snaps, the gait follows the
	# ground speed, and a change of pose kind (this key) cross-fades from what was shown.
	var scurrying := sig_buff > 0.0 and state == Fighter.State.NORMAL \
		and String(Rules.signature(animal).get("kind", "")) == "buff"
	var pose_key := str(state)
	if victory_t >= 0.0:
		pose_key = "victory"
	elif state == Fighter.State.PARRY:
		pose_key += ":open" if state_time <= parry_window else ":shut"
	elif state == Fighter.State.SWING and spinning:
		pose_key += ":spin"
	elif scurrying:
		pose_key += ":scurry"
	var motion := FighterMotion.of(view)
	motion.begin(view, animal, pos, facing, vel, state, pose_key, _anim_dt, _anim_still)
	var body: Node3D = view.get_node("Body")
	FighterAnim.reset(view)
	var squash := Vector3.ONE
	match state:
		Fighter.State.PARRY:
			squash = Vector3(1.1, 0.9, 1.1)
		Fighter.State.CHARGING:
			squash = Vector3(1.0 + 0.12 * charge, 1.0 - 0.12 * charge, 1.0 + 0.12 * charge)
	body.scale = squash
	# Idle personality (look only): tails sway, ears twitch, ribbons flutter.
	var now := Time.get_ticks_msec() * 0.001
	for w: Dictionary in view.get_meta("wiggles", []) as Array:
		var ph := now * float(w["speed"]) + float(w["phase"])
		var k := sin(ph) if String(w["kind"]) == "sway" else pow(maxf(0.0, sin(ph)), 16.0)
		(w["node"] as Node3D).rotation = (w["rot"] as Vector3) + (w["axis"] as Vector3) * float(w["amp"]) * k
	# Flash while knocked back.
	var flash := Color.BLACK
	if state == Fighter.State.KNOCKBACK:
		flash = Color(0.55, 0.55, 0.55)
	elif state == Fighter.State.PARRY and state_time <= parry_window:
		flash = Color(0.6, 0.5, 0.1)  # gold glow: the parry window is open
	elif state == Fighter.State.SIGNATURE:
		flash = Color(0.1, 0.35, 0.55)  # blue glow: a signature
	elif sig_buff > 0.0:
		flash = Color(0.1, 0.3, 0.5) * (0.6 + 0.4 * sin(sig_buff * 20.0))
	for m in view.get_meta("fur") as Array:
		(m as StandardMaterial3D).emission = flash

	# Club: rests forward-right, winds back while charging, sweeps across on a swing.
	var angle := -50.0
	var tilt := -0.35
	var twist := 0.0  ## the body turns with the club: back on the wind-up, through on the swing
	if state == Fighter.State.CHARGING:
		var full := smoothstep(0.9, 1.0, charge)
		angle = -50.0 - 100.0 * ease(charge, -1.6) + 2.0 * sin(motion.clock * 45.0) * full  # quivers when full
		twist = deg_to_rad(angle + 50.0) * 0.3
	elif state == Fighter.State.SWING:
		var p := clampf(state_time / Rules.SWING_RECOVERY, 0.0, 1.0)
		# Whips through, overshoots a little and settles (an ease-out-back).
		var q := p - 1.0
		angle = lerpf(-150.0, 90.0, 1.0 + 2.4 * q * q * q + 1.4 * q * q)
		tilt = -0.35 + 0.45 * smoothstep(0.35, 0.9, p)  # the follow-through rises
		twist = deg_to_rad(angle + 50.0) * 0.3
		if spinning:
			# A full turn with the club held straight out.
			angle = 60.0
			tilt = -0.35
			twist = 0.0
			view.rotation.y -= TAU * ease(p, 0.5)
	if state == Fighter.State.PARRY:
		# Club held up across the body while the window is open, then dropped.
		angle = 0.0
		tilt = 1.1 if state_time <= parry_window else -0.9
	var club: Node3D = view.get_node("Club")
	club.visible = true
	club.rotation = Vector3(tilt, deg_to_rad(angle), 0.0)
	club.position = Vector3(0, float(view.get_meta("club_y")) * squash.y, 0)

	# Whole-body moves: the victory dance, a Signature, the Dodge roll, the Scurry.
	if victory_t >= 0.0:
		FighterAnim.victory(view, animal, victory_t)
	elif state == Fighter.State.SIGNATURE:
		FighterAnim.signature(view, animal, state_time)
	elif state == Fighter.State.FLASH_CUT or state == Fighter.State.FLASH_CUT_RECOVERY:
		FighterAnim.flash_cut(view, state == Fighter.State.FLASH_CUT, state_time)
	elif state == Fighter.State.DODGE:
		var p := clampf(state_time / (Rules.DODGE_TIME * Rules.trait_mod(animal, "dodge_time")), 0.0, 1.0)
		FighterAnim.dodge(view, p, view.transform.basis.inverse() * Vector3(vel.x, 0.0, vel.z))
	elif scurrying:
		FighterAnim.scurry(view, now)
	else:
		# Walk, run and breathe; lean into the swing, set for the parry, recoil from a hit.
		motion.body(view, state, vel, twist, squash)
	motion.finish(view)


## A fighter is built from primitives: the animal's body, a sash in the
## player's slot colour, and the animal's club. Front is -Z.
func _make_view(id: int) -> Node3D:
	var color := _color_of(id)
	var root := build_fighter_model(_animal_of(id), color)
	if _teams_on():
		root.add_child(TeamStyle.make_ring(float(Rules.archetype(Rules.archetype_of(_animal_of(id)))["radius"]), _team_of(id)))
	var label := Label3D.new()
	label.text = _name_of(id)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = float(root.get_meta("head_top")) + 0.5
	label.font_size = 64
	label.pixel_size = 0.012
	label.outline_size = 12
	label.modulate = color.lightened(0.3)
	root.add_child(label)
	_world.add_child(root)
	return root


## A fighter's model: its animal's body, a sash in the given colour and its
## club; not yet in any world. Also drawn as the portraits on the fighter select.
func build_fighter_model(animal: String, color: Color) -> Node3D:
	var arch := Rules.archetype(Rules.archetype_of(animal))
	var r := float(arch["radius"])
	var reach := float(arch["reach"]) * Rules.trait_mod(animal, "reach")
	var h := 1.4 + r * 1.2
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	var head_top := 0.0
	var fur: Array = []
	match animal:
		"rabbit":
			head_top = _build_rabbit(body, r, h, fur)
		"bear":
			head_top = _build_bear(body, r, h, fur)
		"rhino":
			head_top = _build_rhino(body, r, h, fur)
		"elephant":
			head_top = _build_elephant(body, r, h, fur)
		"tiger":
			head_top = _build_tiger(body, r, h, fur)
		"monkey":
			head_top = _build_monkey(body, r, h, fur)
		"crane":
			head_top = _build_crane(body, r, h, fur)
		"kangaroo":
			head_top = _build_kangaroo(body, r, h, fur)
		"mouse":
			head_top = _build_mouse(body, r, h, fur)
		"frog":
			head_top = _build_frog(body, r, h, fur)
		"duck":
			head_top = _build_duck(body, r, h, fur)
		_:
			head_top = _build_panda(body, r, h, fur)
	root.set_meta("fur", fur)
	for m in fur:
		(m as StandardMaterial3D).emission_enabled = true
		(m as StandardMaterial3D).emission = Color.BLACK

	# Kung fu sash in the player's colour.
	var sash := CylinderMesh.new()
	sash.top_radius = r * 1.04
	sash.bottom_radius = r * 1.04
	sash.height = 0.14
	_part(body, sash, _mat(color), Vector3(0, h * 0.32, 0))
	var knot := SphereMesh.new()
	knot.radius = 0.1
	knot.height = 0.2
	_part(body, knot, _mat(color), Vector3(r * 0.5, h * 0.32, -r * 0.88))

	var club := Node3D.new()
	club.name = "Club"
	root.set_meta("club_y", h * 0.45)
	club.position = Vector3(0, h * 0.45, 0)
	root.add_child(club)
	match String(Rules.animal(animal)["club"]):
		"guitar":
			_build_guitar(club, reach)
		"salmon":
			_build_salmon(club, reach)
		"pillar":
			_build_pillar(club, reach)
		"frond":
			_build_frond(club, reach)
		"driver":
			_build_driver(club, reach)
		"staff":
			_build_staff(club, reach)
		"rod":
			_build_rod(club, reach)
		"cricket_bat":
			_build_cricket_bat(club, reach)
		"chopstick":
			_build_chopstick(club, reach)
		"paddle":
			_build_paddle(club, reach)
		"umbrella":
			_build_umbrella(club, reach)
		_:
			_build_bamboo(club, reach)
	if animal == "rabbit":
		# The Burrow's mound of earth: on the root, so it stays up while the body sinks.
		var mound := Node3D.new()
		root.add_child(mound)
		var earth := _mat(Color("7a5634"))
		_part(mound, _sphere(r * 1.6), earth, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.5, 1))
		for i in 5:
			var a := TAU * i / 5.0
			_part(mound, _sphere(r * 0.38), _mat(Color("5e4026")), Vector3(cos(a), 0.15, sin(a)) * r * 1.4)
		_rig(body, "mound", mound, true)
	root.set_meta("head_top", head_top)
	root.set_meta("h", h)
	root.set_meta("r", r)
	root.set_meta("wiggles", body.get_meta("wiggles", []))
	# Rig pivots with their rest pose: [node, rest transform, shown at rest].
	var rig := {}
	var named: Dictionary = body.get_meta("rig", {})
	for k: String in named:
		var n: Node3D = named[k]
		rig[k] = [n, n.transform, not n.has_meta("rig_hidden")]
	root.set_meta("rig", rig)
	return root


## Returns the height of the top of the head.
## The old master: calm half-shut eyes in the patches and a monk's mala.
func _build_panda(body: Node3D, r: float, h: float, fur: Array) -> float:
	var white := _mat(Color("f4f1ea"))
	var black := _mat(Color("26262a"))
	fur.append(white)
	fur.append(black)
	var torso_h := h * 0.72
	var torso := CapsuleMesh.new()
	torso.radius = r
	torso.height = torso_h
	_part(body, torso, white, Vector3(0, torso_h * 0.5, 0))
	# Black shoulders and arms.
	var band := CylinderMesh.new()
	band.top_radius = r * 0.92
	band.bottom_radius = r * 1.02
	band.height = h * 0.16
	_part(body, band, black, Vector3(0, h * 0.56, 0))
	_arms(body, r, h, black)
	# Black legs.
	var leg := SphereMesh.new()
	leg.radius = r * 0.36
	leg.height = r * 0.6
	_legs(body, leg, black, Vector3(r * 0.5, r * 0.22, -r * 0.2), r * 0.6)
	# Head.
	var hr := r * 0.78
	var hy := torso_h + hr * 0.55
	var head := SphereMesh.new()
	head.radius = hr
	head.height = hr * 1.9
	_part(body, head, white, Vector3(0, hy, 0))
	var ear := SphereMesh.new()
	ear.radius = hr * 0.32
	ear.height = hr * 0.5
	for side: float in [-1.0, 1.0]:
		_part(body, ear, black, Vector3(side * hr * 0.68, hy + hr * 0.7, 0), Vector3(PI / 2, 0, 0))
	# Drooping eye patches, the panda's mark, with calm half-shut eyes in them.
	var patch := SphereMesh.new()
	patch.radius = hr * 0.26
	patch.height = hr * 0.36
	for side: float in [-1.0, 1.0]:
		_part(body, patch, black, Vector3(side * hr * 0.36, hy + hr * 0.08, -hr * 0.84),
			Vector3(0, 0, side * -0.6), Vector3(1.0, 1.45, 0.7))
	_face(body, hy, hr, 0.36, 0.1, 0.11, 0.0, Vector2.ZERO, null, 0.5, black, 1.03)
	var snout := SphereMesh.new()
	snout.radius = hr * 0.3
	snout.height = hr * 0.45
	_part(body, snout, white, Vector3(0, hy - hr * 0.28, -hr * 0.86))
	var nose := SphereMesh.new()
	nose.radius = hr * 0.1
	nose.height = hr * 0.14
	_part(body, nose, black, Vector3(0, hy - hr * 0.16, -hr * 1.1))
	# A content little smile under the nose.
	_part(body, _box(Vector3(hr * 0.22, 0.018, 0.02)), black, Vector3(0, hy - hr * 0.42, -hr * 1.13))
	# A monk's mala of dark wooden beads with one big jade bead, draped below the black shoulders.
	_beads(body, _mat(Color("6b3a1f")), h * 0.45, r * 1.02, 22, r * 0.09, r * 0.12, _mat(Color("3f8f68")))
	return hy + hr


## Returns the height of the top of the head (ears included).
## The eager young disciple: one floppy ear, big shining eyes, a scarf.
func _build_rabbit(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("d8c3a5"))
	var cream := _mat(Color("f6eee0"))
	var pink := _mat(Color("e8909a"))
	var dark := _mat(Color("1d1a1a"))
	fur.append(coat)
	fur.append(cream)
	var torso_h := h * 0.62
	var torso := CapsuleMesh.new()
	torso.radius = r
	torso.height = torso_h
	_part(body, torso, coat, Vector3(0, torso_h * 0.5, 0))
	var belly := SphereMesh.new()
	belly.radius = r * 0.7
	belly.height = r * 1.6
	_part(body, belly, cream, Vector3(0, torso_h * 0.42, -r * 0.42), Vector3.ZERO, Vector3(1.0, 1.0, 0.6))
	# Big feet pointing forward, and a puffy tail.
	var foot := CapsuleMesh.new()
	foot.radius = r * 0.22
	foot.height = r * 1.3
	_legs(body, foot, coat, Vector3(r * 0.45, r * 0.18, -r * 0.45), r * 0.55, Vector3(PI / 2, 0, 0))
	var tail := SphereMesh.new()
	tail.radius = r * 0.32
	tail.height = r * 0.64
	_part(body, tail, cream, Vector3(0, torso_h * 0.3, r * 0.98))
	# Head.
	var hr := r * 0.82
	var hy := torso_h + hr * 0.6
	var head := SphereMesh.new()
	head.radius = hr
	head.height = hr * 1.9
	_part(body, head, coat, Vector3(0, hy, 0))
	# Ears: the left stands up and twitches, the right flops over halfway up.
	var ear_len := h * 0.45
	for side: float in [-1.0, 1.0]:
		var tilt := Vector3(-0.15, 0, side * -0.18)
		var base := Vector3(side * hr * 0.38, hy + hr * 0.6, 0)
		var piv := _wiggle(body, base, Vector3(1, 0, 0), 0.3 if side < 0.0 else 0.08,
			1.1 if side < 0.0 else 2.2, "twitch" if side < 0.0 else "sway", tilt)
		var seg := ear_len if side < 0.0 else ear_len * 0.5
		_part(piv, _capsule(hr * 0.24, seg), coat, Vector3(0, seg * 0.45, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.55))
		_part(piv, _capsule(hr * 0.13, seg * 0.8), pink, Vector3(0, seg * 0.47, -hr * 0.1), Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
		if side > 0.0:
			var bend := Node3D.new()
			bend.position = Vector3(0, seg * 0.85, 0)
			bend.rotation = Vector3(-0.3, 0, -2.1)
			piv.add_child(bend)
			_part(bend, _capsule(hr * 0.24, seg), coat, Vector3(0, seg * 0.45, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.55))
			_part(bend, _capsule(hr * 0.13, seg * 0.8), pink, Vector3(0, seg * 0.47, -hr * 0.1), Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
	_face(body, hy, hr, 0.42, 0.12, 0.17, 0.0, Vector2(-0.3, -0.3), _mat(Color("8f7253")))
	var muzzle := SphereMesh.new()
	muzzle.radius = hr * 0.3
	muzzle.height = hr * 0.45
	_part(body, muzzle, cream, Vector3(0, hy - hr * 0.3, -hr * 0.85))
	var nose := SphereMesh.new()
	nose.radius = hr * 0.11
	nose.height = hr * 0.16
	_part(body, nose, pink, Vector3(0, hy - hr * 0.12, -hr * 1.08))
	_part(body, _box(Vector3(hr * 0.16, hr * 0.14, 0.02)), cream, Vector3(0, hy - hr * 0.5, -hr * 1.05))  # buck teeth
	# A plum scarf with one end hanging down the front.
	var plum := _mat(Color("7a3b69"))
	var neck_y := torso_h - r * 0.1
	_ring(body, plum, Vector3(0, neck_y, 0), r * 0.74, r * 0.14)
	var end := _wiggle(body, Vector3(r * 0.35, neck_y, -r * 0.62), Vector3(0, 0, 1), 0.15, 2.0)
	_part(end, _box(Vector3(r * 0.26, r * 0.7, 0.03)), plum, Vector3(0, -r * 0.35, -0.02), Vector3(-0.2, 0, 0.15))
	return hy + hr * 0.6 + ear_len * 0.9


## Returns the height of the top of the head (ears included).
## The scarred mountain brawler: heavy scowl, an old scar, iron bracers.
func _build_bear(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("5e3a22"))
	var tan := _mat(Color("c69c6d"))
	var dark := _mat(Color("1c1412"))
	fur.append(coat)
	fur.append(tan)
	var t := _trunk(body, r, h, coat, 0.72, 0.74)
	var hy := t.x
	var hr := t.y
	# Grizzly shoulder hump, the bear's mark from above.
	_part(body, _sphere(r * 0.6), coat, Vector3(0, h * 0.62, r * 0.4), Vector3.ZERO, Vector3(1.3, 0.8, 1.0))
	_part(body, _sphere(r * 0.6), tan, Vector3(0, h * 0.34, -r * 0.5), Vector3.ZERO, Vector3(1.0, 1.3, 0.85))
	var arms := _arms(body, r, h, coat)
	# Iron bracers with a brass rim on the forearms, riding on the arm pivots.
	var iron := _mat(Color("3d4048"))
	var brass := _mat(Color("c9a640"))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var axis := Vector3(-sin(0.3) * side, cos(0.3), 0)
		var cuff := Vector3(side * r * 0.95, h * 0.45, -r * 0.1) - axis * h * 0.08 - arms[i].position
		_part(arms[i], _cyl(r * 0.28, r * 0.28, h * 0.12), iron, cuff, Vector3(0, 0, 0.3 * side))
		_part(arms[i], _cyl(r * 0.3, r * 0.3, h * 0.025), brass, cuff + axis * h * 0.05, Vector3(0, 0, 0.3 * side))
	_legs(body, _sphere(r * 0.36), coat, Vector3(r * 0.5, r * 0.22, -r * 0.2), r * 0.6, Vector3.ZERO, Vector3(1, 0.8, 1.2))
	# Round ears, the right one notched by an old fight, and a long snout.
	_pair(body, _sphere(hr * 0.3), coat, Vector3(hr * 0.62, hy + hr * 0.72, 0.05))
	_pair(body, _sphere(hr * 0.16), tan, Vector3(hr * 0.62, hy + hr * 0.74, -hr * 0.16))
	_part(body, _box(Vector3(hr * 0.18, hr * 0.18, hr * 0.5)), tan, Vector3(hr * 0.66, hy + hr * 0.98, 0.05), Vector3(0, 0, 0.8))
	_part(body, _sphere(hr * 0.42), tan, Vector3(0, hy - hr * 0.22, -hr * 0.86), Vector3.ZERO, Vector3(1, 0.8, 1.2))
	_part(body, _sphere(hr * 0.15), dark, Vector3(0, hy - hr * 0.08, -hr * 1.32))
	_face(body, hy, hr, 0.36, 0.2, 0.12, 0.0, Vector2(0.45, 0.45), _mat(Color("24140a")))
	_scar(body, _mat(Color("e2bf98")), Vector3(0, hy, 0), hr, Vector3(-0.38, 0.22, -0.9), hr * 0.8, 0.35)
	return hy + hr * 1.02


## Returns the height of the top of the horn.
## The grumpy old general: a scowl and brass-studded iron pauldrons.
func _build_rhino(body: Node3D, r: float, h: float, fur: Array) -> float:
	var hide := _mat(Color("8e8478"))
	var plate := _mat(Color("6f665c"))
	var horn := _mat(Color("efe6d2"))
	var dark := _mat(Color("1c1a18"))
	fur.append(hide)
	fur.append(plate)
	var torso_h := h * 0.68
	_part(body, _capsule(r, torso_h), hide, Vector3(0, torso_h * 0.5, 0))
	# Armour-plate folds across the shoulders.
	_part(body, _cyl(r * 0.95, r * 1.02, h * 0.1), plate, Vector3(0, h * 0.5, 0))
	_arms(body, r, h, hide)
	_legs(body, _cyl(r * 0.3, r * 0.34, r * 0.5), plate, Vector3(r * 0.5, r * 0.25, -r * 0.2), r * 0.6)
	# Iron pauldrons studded with brass, wide shoulders from above.
	var iron := _mat(Color("4a4f58"))
	var brass := _mat(Color("c9a640"))
	_pair(body, _sphere(r * 0.44), iron, Vector3(r * 0.8, h * 0.6, 0), Vector3(0, 0, -0.35), Vector3(1, 0.55, 1.15))
	for dz: float in [-0.25, 0.0, 0.25]:
		_pair(body, _sphere(r * 0.065), brass, Vector3(r * 0.86, h * 0.6 + r * 0.22, dz * r))
	# Low, long head pushed forward, a big front horn and a small one behind it.
	var hr := r * 0.6
	var hy := torso_h * 0.92
	var hz := -r * 0.75
	_part(body, _sphere(hr), hide, Vector3(0, hy, hz), Vector3.ZERO, Vector3(0.95, 0.88, 1.45))
	var tip := _horn(body, horn, Vector3(0, hy + hr * 0.4, hz - hr * 1.0), hr * 0.32, hr * 1.3, -0.45)
	_horn(body, horn, Vector3(0, hy + hr * 0.7, hz - hr * 0.35), hr * 0.2, hr * 0.6, -0.2)
	_pair(body, _cyl(0.0, hr * 0.22, hr * 0.5), hide, Vector3(hr * 0.5, hy + hr * 0.95, hz + hr * 0.75), Vector3(0, 0, -0.3))
	_face(body, hy, hr, 0.62, 0.12, 0.11, hz - hr * 0.45, Vector2(0.6, 0.6), _mat(Color("2c2824")), 0.3, hide)
	# A grim, turned-down mouth.
	_pair(body, _box(Vector3(hr * 0.3, 0.025, 0.025)), dark, Vector3(hr * 0.22, hy - hr * 0.5, hz - hr * 1.25), Vector3(0, 0, 0.35))
	return maxf(tip, hy + hr * 1.2)


## Returns the height of the top of the hat.
## The wandering sage: a straw hat, bushy white brows, gold-ringed tusks, flapping ears.
func _build_elephant(body: Node3D, r: float, h: float, fur: Array) -> float:
	var skin := _mat(Color("8d97a8"))
	var pink := _mat(Color("d9a3a3"))
	var ivory := _mat(Color("f3eee0"))
	var gold := _mat(Color("d4a73c"))
	fur.append(skin)
	fur.append(pink)
	var t := _trunk(body, r, h, skin, 0.7, 0.78)
	var hy := t.x
	var hr := t.y
	_arms(body, r, h, skin)
	_legs(body, _cyl(r * 0.3, r * 0.34, r * 0.5), skin, Vector3(r * 0.5, r * 0.25, -r * 0.2), r * 0.6)
	# Huge flat ears fanned out to the sides, the elephant's mark from above; they flap slowly.
	var rad := hr * 0.95
	for side: float in [-1.0, 1.0]:
		var ear := _wiggle(body, Vector3(side * hr * 0.55, hy + hr * 0.05, hr * 0.1), Vector3(0, side, 0), 0.16, 1.4)
		var rt := Vector3(PI / 2 - 0.4, -0.45 * side, 0)
		var n := Basis.from_euler(rt) * Vector3.UP
		var at := Vector3(side * hr * 0.6, 0, hr * 0.15)
		_part(ear, _cyl(rad, rad, 0.05), skin, at, rt)
		_part(ear, _cyl(rad * 0.72, rad * 0.72, 0.02), pink, at - n * 0.03, rt)
	# Trunk curling forward, and two tusks ringed with gold.
	var trunk_root := Vector3(0, hy - hr * 0.1, -hr * 0.8)
	var trunk := Node3D.new()
	trunk.position = trunk_root
	body.add_child(trunk)
	_rig(body, "trunk", trunk)
	var trunk_pts: Array[Vector3] = [trunk_root, Vector3(0, hy - hr * 0.75, -hr * 1.12),
		Vector3(0, hy - hr * 1.3, -hr * 1.22), Vector3(0, hy - hr * 1.55, -hr * 1.55)]
	_chain(trunk, skin, _shift(trunk_pts, -trunk_root), hr * 0.24, hr * 0.15)
	var tusk_rot := Vector3(-2.3, 0, 0)
	var tusk_at := Vector3(hr * 0.38, hy - hr * 0.6, -hr * 1.0)
	_pair(body, _cyl(0.0, hr * 0.09, hr * 0.7), ivory, tusk_at, tusk_rot)
	var down := Basis.from_euler(tusk_rot) * Vector3.DOWN
	_pair(body, _torus(hr * 0.06, hr * 0.11), gold, tusk_at + down * hr * 0.18, tusk_rot)
	_face(body, hy, hr, 0.45, 0.2, 0.11, 0.0, Vector2(-0.35, -0.35), _mat(Color("f4f1e8")), 0.45, skin)
	return _straw_hat(body, Vector3(0, hy + hr * 0.8, hr * 0.05), hr * 1.55, hr * 0.7)


## Returns the height of the top of the head (ears included).
## The fierce champion: a white headband with streaming tails, a snarl and fangs.
func _build_tiger(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("e5862a"))
	var white := _mat(Color("f5efe4"))
	var black := _mat(Color("1e1a18"))
	var pink := _mat(Color("e8909a"))
	fur.append(coat)
	fur.append(white)
	var torso_h := h * 0.66
	var t := _trunk(body, r, h, coat, 0.66, 0.8)
	var hy := t.x
	var hr := t.y
	_part(body, _sphere(r * 0.62), white, Vector3(0, h * 0.3, -r * 0.55), Vector3.ZERO, Vector3(1, 1.3, 0.8))
	# Stripes: thin rings round the torso (clear of the sash), bands over the head ear to ear.
	for f: float in [0.12, 0.22, 0.43, 0.49, 0.55, 0.61]:
		var y := f * h
		var cy := clampf(y, r, torso_h - r)
		_band(body, black, Vector3(0, y, 0), sqrt(maxf(0.0, r * r - (y - cy) * (y - cy))))
	for z: float in [-0.4, 0.15, 0.55]:
		_band(body, black, Vector3(0, hy, z * hr), hr * sqrt(1.0 - z * z), Vector3(PI / 2, 0, 0))
	_arms(body, r, h, coat)
	_legs(body, _sphere(r * 0.34), coat, Vector3(r * 0.5, r * 0.2, -r * 0.25), r * 0.6, Vector3.ZERO, Vector3(1, 0.7, 1.3))
	_pair(body, _sphere(hr * 0.26), coat, Vector3(hr * 0.66, hy + hr * 0.7, 0.05), Vector3.ZERO, Vector3(1, 1, 0.6))
	_pair(body, _sphere(hr * 0.24), white, Vector3(hr * 0.26, hy - hr * 0.32, -hr * 0.82))
	_part(body, _sphere(hr * 0.1), pink, Vector3(0, hy - hr * 0.12, -hr * 1.02))
	_pair(body, _cyl(hr * 0.06, 0.0, hr * 0.2), white, Vector3(hr * 0.14, hy - hr * 0.6, -hr * 0.98))  # fangs
	_face(body, hy, hr, 0.4, 0.16, 0.11, 0.0, Vector2(0.55, 0.55), black)
	_headband(body, _mat(Color("fbf8f0")), Vector3(0, hy, 0), hr, 0.5, hr * 1.5)
	# Long tail with a black tip, swaying.
	var root := Vector3(0, h * 0.25, r * 0.85)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.35, 1.8)
	var tail: Array[Vector3] = [Vector3(0, h * 0.25, r * 0.85), Vector3(0, h * 0.15, r * 1.6),
		Vector3(0, h * 0.28, r * 2.2), Vector3(0, h * 0.42, r * 2.4)]
	tail = _shift(tail, -root)
	_chain(sway, coat, tail, 0.09, 0.07)
	_part(sway, _sphere(0.1), black, tail[3])
	return hy + hr


## Returns the height of the top of the topknot.
## The trickster: a topknot tied with a ribbon, one brow cocked, a smirk.
func _build_monkey(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("6e4a33"))
	var face := _mat(Color("efcfa8"))
	var dark := _mat(Color("2a1a10"))
	fur.append(coat)
	fur.append(face)
	var t := _trunk(body, r, h, coat, 0.64, 0.8)
	var hy := t.x
	var hr := t.y
	_part(body, _sphere(r * 0.55), face, Vector3(0, h * 0.34, -r * 0.55), Vector3.ZERO, Vector3(1, 1.2, 0.8))
	_arms(body, r, h, coat, 0.46)
	_legs(body, _sphere(r * 0.32), coat, Vector3(r * 0.5, r * 0.2, -r * 0.2), r * 0.6, Vector3.ZERO, Vector3(1, 0.7, 1.3))
	# Pale face, side ears, and a long curled tail.
	_part(body, _sphere(hr * 0.72), face, Vector3(0, hy - hr * 0.05, -hr * 0.5), Vector3.ZERO, Vector3(1.05, 0.95, 0.75))
	_part(body, _sphere(hr * 0.36), face, Vector3(0, hy - hr * 0.35, -hr * 0.9), Vector3.ZERO, Vector3(1.2, 0.8, 0.9))
	_pair(body, _sphere(hr * 0.34), coat, Vector3(hr * 0.98, hy + hr * 0.1, 0), Vector3.ZERO, Vector3(0.45, 1, 1))
	_pair(body, _sphere(hr * 0.22), face, Vector3(hr * 1.06, hy + hr * 0.1, -0.02), Vector3.ZERO, Vector3(0.4, 1, 1))
	_pair(body, _sphere(hr * 0.07), dark, Vector3(hr * 0.12, hy - hr * 0.3, -hr * 1.2))
	_face(body, hy, hr, 0.32, 0.12, 0.12, -hr * 0.12, Vector2(0.35, -0.5), dark)
	_part(body, _box(Vector3(hr * 0.4, 0.025, 0.025)), dark, Vector3(hr * 0.06, hy - hr * 0.52, -hr * 1.17), Vector3(0, 0, 0.3))
	# Topknot tied with a purple ribbon whose ends flutter.
	var purple := _mat(Color("6b3a8c"))
	var knot := Vector3(0, hy + hr * 0.95, hr * 0.1)
	_part(body, _sphere(hr * 0.3), dark, knot + Vector3(0, hr * 0.12, 0))
	_ring(body, purple, knot - Vector3(0, hr * 0.06, 0), hr * 0.24, hr * 0.08)
	var ends := _wiggle(body, knot + Vector3(0, -hr * 0.04, hr * 0.22), Vector3(0, 1, 0), 0.3, 2.6)
	for side: float in [-1.0, 1.0]:
		_part(ends, _box(Vector3(hr * 0.14, 0.02, hr * 0.7)), purple, Vector3(side * hr * 0.07, -hr * 0.18, hr * 0.3),
			Vector3(0.55, side * 0.3, 0))
	var root := Vector3(0, h * 0.18, r * 0.9)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.25, 1.5)
	var tail: Array[Vector3] = [Vector3(0, h * 0.18, r * 0.9), Vector3(r * 0.15, h * 0.12, r * 1.6), Vector3(r * 0.6, h * 0.16, r * 2.15),
		Vector3(r * 1.2, h * 0.22, r * 2.1), Vector3(r * 1.4, h * 0.28, r * 1.6), Vector3(r * 1.05, h * 0.32, r * 1.35)]
	_chain(sway, coat, _shift(tail, -root), 0.08, 0.065)
	return knot.y + hr * 0.42


## Returns the height of the top of the head.
## The elegant swordmaster: swept-back crest plumes, keen eyes, a pale silk scarf.
func _build_crane(body: Node3D, r: float, h: float, fur: Array) -> float:
	var white := _mat(Color("f3f3ef"))
	var black := _mat(Color("222226"))
	var red := _mat(Color("d42a2a"))
	var beak := _mat(Color("d8b44a"))
	fur.append(white)
	fur.append(black)
	# Egg-shaped body on thin legs, wings folded at the sides, black bustle behind.
	var by := h * 0.36
	_part(body, _sphere(r), white, Vector3(0, by, 0), Vector3.ZERO, Vector3(1, 1.15, 1))
	# Legs and wings hang on pivots (rig "leg_l"/"leg_r" at the hip, "wing_l"/"wing_r" at the shoulder).
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * r * 0.35, by * 0.75, 0)
		body.add_child(hip)
		_part(hip, _capsule(r * 0.09, by), black, Vector3(0, by * 0.3 - hip.position.y, 0))
		_part(hip, _sphere(r * 0.2), black, Vector3(0, 0.03 - hip.position.y, -r * 0.2), Vector3.ZERO, Vector3(0.8, 0.3, 1.6))
		_rig(body, "leg_l" if side < 0.0 else "leg_r", hip)
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * r * 0.45, by + r * 0.75, r * 0.05)
		body.add_child(shoulder)
		_part(shoulder, _sphere(r * 0.6), white, Vector3(side * r * 0.66, by + r * 0.45, r * 0.15) - shoulder.position,
			Vector3(0.3, 0, 0), Vector3(0.4, 0.65, 1.45))
		# Black flight feathers at the wing's tip, which show when it spreads.
		_part(shoulder, _sphere(r * 0.4), black, Vector3(side * r * 0.68, by + r * 0.3, r * 0.85) - shoulder.position,
			Vector3(0.3, 0, 0), Vector3(0.3, 0.55, 1.2))
		_rig(body, "wing_l" if side < 0.0 else "wing_r", shoulder)
	_part(body, _sphere(r * 0.42), black, Vector3(0, by + r * 0.4, r * 0.95), Vector3(-0.4, 0, 0), Vector3(1.2, 0.7, 1.3))
	# Long black neck reaching up and forward, small white head, red crown, long beak.
	var hr := r * 0.34
	var head := Vector3(0, h * 1.12, -r * 0.85)
	var neck_base := Vector3(0, by + r * 0.85, -r * 0.35)
	_chain(body, black, [neck_base, Vector3(0, h * 0.86, -r * 0.55), head], 0.1, 0.075)
	_part(body, _sphere(hr), white, head)
	_part(body, _sphere(hr * 0.55), red, head + Vector3(0, hr * 0.72, 0.02), Vector3.ZERO, Vector3(1, 0.5, 1.1))
	_part(body, _cyl(0.0, hr * 0.32, hr * 2.6), beak, head + Vector3(0, -hr * 0.1, -hr * 2.1), Vector3(-PI / 2, 0, 0))
	_face(body, head.y, hr, 0.55, 0.15, 0.17, head.z, Vector2(0.5, 0.5), black, 0.35, white)
	# Three long crest plumes swept back from the crown, swaying.
	var plumes := _wiggle(body, head + Vector3(0, hr * 0.45, hr * 0.5), Vector3(0, 1, 0), 0.2, 1.2)
	for p: Vector3 in [Vector3(0, 0.1, 0.5), Vector3(0.09, 0.03, 0.4), Vector3(-0.09, 0.03, 0.4)]:
		_limb(plumes, black, Vector3.ZERO, p, 0.018)
	# An indigo scarf round the neck with a long end trailing back.
	var silk := _mat(Color("a9c4dc"))
	var scarf := neck_base.lerp(Vector3(0, h * 0.86, -r * 0.55), 0.45)
	_ring(body, silk, scarf, 0.13, 0.07)
	var trail := _wiggle(body, scarf + Vector3(0, 0, 0.13), Vector3(0, 1, 0), 0.3, 2.2)
	_part(trail, _box(Vector3(0.12, 0.025, 0.6)), silk, Vector3(0, -0.13, 0.26), Vector3(0.45, 0, 0))
	return head.y + hr


## Returns the height of the top of the head (ears included).
## The cocky boxer: wrapped fists up in guard, a smug cocked brow, twitching ears.
func _build_kangaroo(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("b5683c"))
	var cream := _mat(Color("ecd3b0"))
	var dark := _mat(Color("1d1a1a"))
	var wrap := _mat(Color("f3eee2"))
	fur.append(coat)
	fur.append(cream)
	var t := _trunk(body, r, h, coat, 0.64, 0.62, Vector3(0.9, 0.9, 1.25))
	var hy := t.x
	var hr := t.y
	# Pouch, strong thighs, huge feet pointing forward and a thick tail behind.
	_part(body, _sphere(r * 0.55), cream, Vector3(0, h * 0.26, -r * 0.6), Vector3.ZERO, Vector3(1, 1.1, 0.7))
	_pair(body, _sphere(r * 0.45), coat, Vector3(r * 0.62, r * 0.6, 0.05), Vector3.ZERO, Vector3(0.8, 1.1, 1.2))
	var feet := Node3D.new()  # rig "feet": both feet pivot at the heel, for kicks
	feet.position = Vector3(0, r * 0.16, r * 0.1)
	body.add_child(feet)
	_pair(feet, _capsule(r * 0.2, r * 1.9), coat, Vector3(r * 0.42, 0, -r * 0.75), Vector3(PI / 2, 0, 0))
	_rig(body, "feet", feet)
	# Forearms up in guard, the fists wrapped in cloth.
	var arm_rot := Vector3(-0.7, 0, 0.2)
	var arm_at := Vector3(r * 0.6, h * 0.48, -r * 0.6)
	for side: float in [-1.0, 1.0]:
		# Each forearm on an elbow pivot (rig "arm_l"/"arm_r") so it can punch.
		var m := Vector3(side, 1, 1)
		var rot := Vector3(arm_rot.x, 0, arm_rot.z * side)
		var ax := Basis.from_euler(rot) * Vector3.UP
		var elbow := Node3D.new()
		elbow.position = arm_at * m - ax * h * 0.12
		body.add_child(elbow)
		_part(elbow, _capsule(r * 0.13, h * 0.24), coat, arm_at * m - elbow.position, rot)
		_part(elbow, _cyl(r * 0.15, r * 0.15, h * 0.07), wrap, arm_at * m + ax * h * 0.06 - elbow.position, rot)
		_part(elbow, _sphere(r * 0.18), wrap, arm_at * m + ax * h * 0.13 - elbow.position)
		_rig(body, "arm_l" if side < 0.0 else "arm_r", elbow)
	_chain(body, coat, [Vector3(0, h * 0.3, r * 0.7), Vector3(0, h * 0.13, r * 1.7), Vector3(0, 0.08, r * 2.7)], 0.2, 0.08)
	# Long snout and tall pointed ears that twitch now and then.
	_part(body, _sphere(hr * 0.42), cream, Vector3(0, hy - hr * 0.25, -hr * 0.95), Vector3.ZERO, Vector3(1, 0.8, 1.1))
	_part(body, _sphere(hr * 0.14), dark, Vector3(0, hy - hr * 0.1, -hr * 1.38))
	for side: float in [-1.0, 1.0]:
		var rot := Vector3(0.1, 0, -0.25 * side)
		var up := Basis.from_euler(rot) * Vector3.UP
		var mid := Vector3(side * hr * 0.5, hy + hr * 1.2, hr * 0.15)
		var ear := _wiggle(body, mid - up * hr * 0.65, Vector3(1, 0, 0), 0.4, 0.9 + 0.3 * side, "twitch")
		_part(ear, _cyl(0.0, hr * 0.32, hr * 1.3), coat, up * hr * 0.65, rot, Vector3(1, 1, 0.5))
		_part(ear, _cyl(0.0, hr * 0.2, hr * 0.9), cream, up * hr * 0.55 + Vector3(0, 0, -hr * 0.06), rot, Vector3(1, 1, 0.3))
	_face(body, hy, hr, 0.42, 0.22, 0.13, -hr * 0.1, Vector2(0.3, -0.45), dark, 0.25, coat)
	_part(body, _box(Vector3(hr * 0.35, 0.025, 0.025)), dark, Vector3(-hr * 0.05, hy - hr * 0.55, -hr * 1.28), Vector3(0, 0, -0.25))
	return hy + hr * 1.85


## Returns the height of the top of the head (ears included).
## The sneaky thief: a black mask over sly eyes, its ends trailing, a swishing tail.
func _build_mouse(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("a3a5ad"))
	var cream := _mat(Color("ece8e2"))
	var pink := _mat(Color("f0a3b0"))
	var dark := _mat(Color("1d1a1a"))
	fur.append(coat)
	fur.append(cream)
	var t := _trunk(body, r, h, coat, 0.6, 0.85)
	var hy := t.x
	var hr := t.y
	_part(body, _sphere(r * 0.62), cream, Vector3(0, h * 0.3, -r * 0.5), Vector3.ZERO, Vector3(1, 1.2, 0.8))
	for side: float in [-1.0, 1.0]:
		var foot := Node3D.new()  # rig "foot_l"/"foot_r", at the heel: the Scurry's patter
		foot.position = Vector3(side * r * 0.42, r * 0.12, -r * 0.1)
		body.add_child(foot)
		_part(foot, _capsule(r * 0.16, r * 0.9), pink, Vector3(0, 0, -r * 0.4), Vector3(PI / 2, 0, 0))
		_rig(body, "foot_l" if side < 0.0 else "foot_r", foot)
	# Big round ears, a pointed snout with whiskers, and a long thin tail.
	_disc_ears(body, pink, pink, Vector3(hr * 0.8, hy + hr * 0.9, 0), hr * 0.78, Vector3(PI / 2 - 0.55, -0.3, -0.3))
	_part(body, _cyl(hr * 0.08, hr * 0.42, hr * 0.8), coat, Vector3(0, hy - hr * 0.2, -hr * 1.1), Vector3(-PI / 2, 0, 0))
	_part(body, _sphere(hr * 0.13), pink, Vector3(0, hy - hr * 0.2, -hr * 1.52))
	_pair(body, _box(Vector3(hr * 0.8, 0.012, 0.012)), dark, Vector3(hr * 0.4, hy - hr * 0.2, -hr * 1.3), Vector3(0, -0.2, 0))
	# The thief's mask: a black band round the eyes, knotted behind with two ends.
	var ink := _mat(Color("17171c"))
	var my := 0.2
	_part(body, _torus(hr * sqrt(1.0 - my * my) * 0.96, hr * sqrt(1.0 - my * my) * 1.1), ink,
		Vector3(0, hy + hr * my, 0), Vector3.ZERO, Vector3(1, 3.0, 1))
	var back := Vector3(0, hy + hr * my, hr * 1.02)
	_part(body, _sphere(hr * 0.13), ink, back)
	var ends := _wiggle(body, back, Vector3(0, 1, 0), 0.35, 3.2)
	for side: float in [-1.0, 1.0]:
		_part(ends, _box(Vector3(hr * 0.16, 0.02, hr * 0.9)), ink, Vector3(side * hr * 0.09, -hr * 0.2, hr * 0.4),
			Vector3(0.5, side * 0.3, 0))
	_face(body, hy, hr, 0.4, 0.2, 0.14, 0.0, Vector2(0.4, 0.4), ink, 0.35, ink, 1.0)
	var root := Vector3(0, h * 0.15, r * 0.9)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.4, 2.4)
	_rig(body, "tail", sway)
	var tail: Array[Vector3] = [Vector3(0, h * 0.15, r * 0.9), Vector3(0, 0.06, r * 1.7), Vector3(r * 0.5, 0.05, r * 2.4),
		Vector3(r * 1.1, 0.1, r * 2.7)]
	_chain(sway, pink, _shift(tail, -root), 0.045, 0.03)
	return hy + hr * 1.5


## Returns the height of the top of the eyes.
## The drunken master: sleepy lidded eyes, rosy cheeks, a wine gourd on the hip.
func _build_frog(body: Node3D, r: float, h: float, fur: Array) -> float:
	var skin := _mat(Color("5aa83a"))
	var belly := _mat(Color("dfe8a2"))
	var white := _mat(Color("f5f5ea"))
	var dark := _mat(Color("161a14"))
	fur.append(skin)
	fur.append(belly)
	# Squat body, wide flat head and big eyes on top: the frog is the low one.
	_part(body, _sphere(r), skin, Vector3(0, r * 1.1, 0), Vector3.ZERO, Vector3(1, 1.15, 1))
	_part(body, _sphere(r * 0.7), belly, Vector3(0, r * 0.95, -r * 0.4), Vector3.ZERO, Vector3(1, 1.1, 0.8))
	var hy := r * 2.35
	_part(body, _sphere(r), skin, Vector3(0, hy, -r * 0.15), Vector3.ZERO, Vector3(1.4, 0.6, 1.15))
	# A wide lazy grin, and rosy cheeks.
	_part(body, _box(Vector3(r * 1.3, 0.03, 0.03)), dark, Vector3(0, hy - r * 0.18, -r * 1.25))
	_pair(body, _box(Vector3(r * 0.2, 0.03, 0.03)), dark, Vector3(r * 0.7, hy - r * 0.12, -r * 1.1), Vector3(0, 0.5, 0.5))
	_pair(body, _sphere(r * 0.16), _mat(Color("e98a8a")), Vector3(r * 0.85, hy - r * 0.02, -r * 1.02), Vector3(0, 0.4, 0),
		Vector3(1, 0.6, 0.4))
	var eye := Vector3(r * 0.6, hy + r * 0.45, -r * 0.4)
	_pair(body, _sphere(r * 0.34), skin, eye)
	_pair(body, _sphere(r * 0.24), white, eye + Vector3(0.02, r * 0.1, -r * 0.14))
	_pair(body, _sphere(r * 0.13), dark, eye + Vector3(0.03, r * 0.16, -r * 0.3))
	# Heavy sleepy lids over the top half of each eye.
	_pair(body, _sphere(r * 0.29), skin, eye + Vector3(0.02, r * 0.2, -r * 0.13), Vector3(-0.3, 0, 0), Vector3(1.05, 0.62, 1.08))
	# Folded back legs at the sides and webbed feet.
	var hips := _legs(body, _sphere(r * 0.5), skin, Vector3(r * 0.95, r * 0.35, r * 0.1), r * 0.55, Vector3.ZERO,
		Vector3(0.6, 0.6, 1.4))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_part(hips[i], _sphere(r * 0.32), skin, Vector3(side * r * 0.8, 0.04, -r * 0.6) - hips[i].position,
			Vector3(0, -0.3 * side, 0), Vector3(1.3, 0.25, 1.2))
	# A wine gourd hanging from the sash on the left hip, swinging.
	var hang := _wiggle(body, Vector3(-r * 1.0, h * 0.32, -r * 0.25), Vector3(1, 0, 0.4), 0.18, 2.0)
	_rig(body, "gourd", hang)
	_gourd(hang, Vector3(-r * 0.08, -r * 0.6, 0), r * 0.26)
	return eye.y + r * 0.34


## Returns the height of the top of the cap.
## The pompous scholar: a black scholar's cap with stiff side wings, round spectacles.
func _build_duck(body: Node3D, r: float, h: float, fur: Array) -> float:
	var down := _mat(Color("f4cf3c"))
	var wing := _mat(Color("d99a1e"))
	var bill := _mat(Color("f08a24"))
	var dark := _mat(Color("1d1a1a"))
	fur.append(down)
	fur.append(wing)
	# Round body with folded wings and a perky tail that wags.
	_part(body, _sphere(r), down, Vector3(0, r * 1.15, 0), Vector3.ZERO, Vector3(1, 1.1, 1))
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()  # rig "wing_l"/"wing_r", for the flap
		shoulder.position = Vector3(side * r * 0.6, r * 1.6, r * 0.1)
		body.add_child(shoulder)
		_part(shoulder, _sphere(r * 0.55), wing, Vector3(side * r * 0.78, r * 1.2, r * 0.15) - shoulder.position,
			Vector3(0.3, 0, 0), Vector3(0.4, 0.75, 1.4))
		_rig(body, "wing_l" if side < 0.0 else "wing_r", shoulder)
	var wag := _wiggle(body, Vector3(0, r * 1.4, r * 0.85), Vector3(0, 1, 0), 0.3, 3.0)
	_part(wag, _cyl(0.0, r * 0.4, r * 0.9), wing, Vector3(0, r * 0.15, r * 0.2), Vector3(1.0, 0, 0), Vector3(1.5, 1, 0.6))
	_legs(body, _sphere(r * 0.3), bill, Vector3(r * 0.4, 0.03, -r * 0.45), r * 0.7, Vector3.ZERO, Vector3(1.1, 0.25, 1.5))
	# Head with the wide flat bill sticking out in front.
	var hr := r * 0.72
	var hy := r * 2.35 + hr * 0.5
	var hz := -r * 0.15
	_part(body, _sphere(hr), down, Vector3(0, hy, hz))
	_part(body, _sphere(0.5), bill, Vector3(0, hy - hr * 0.25, hz - hr * 1.15), Vector3.ZERO,
		Vector3(hr * 0.95, hr * 0.28, hr * 1.25))
	var ink := _mat(Color("15151a"))
	_face(body, hy, hr, 0.45, 0.25, 0.12, hz, Vector2(-0.25, -0.25), dark, 0.3, down)
	# Round wire spectacles.
	var z := sqrt(1.0 - 0.45 * 0.45 - 0.25 * 0.25)
	var s := hr * 0.12
	for side: float in [-1.0, 1.0]:
		var n := Vector3(0.45 * side, 0.25, -z)
		_part(body, _torus(s * 1.35, s * 1.6), ink, Vector3(0, hy, hz) + n * (hr + s * 0.7),
			Vector3(PI / 2, -side * 0.45, 0))
	_part(body, _box(Vector3(hr * 0.3, 0.015, 0.015)), ink, Vector3(0, hy + hr * 0.28, hz - hr * 1.0))
	# A black scholar's cap with two stiff wings sticking out behind.
	var cap := Vector3(0, hy + hr * 0.78, hz + hr * 0.05)
	_part(body, _cyl(hr * 0.5, hr * 0.62, hr * 0.5), ink, cap + Vector3(0, hr * 0.2, 0))
	_part(body, _sphere(hr * 0.36), ink, cap + Vector3(0, hr * 0.42, hr * 0.18), Vector3.ZERO, Vector3(1, 0.8, 1))
	_pair(body, _box(Vector3(hr * 0.95, 0.03, hr * 0.2)), ink, cap + Vector3(hr * 0.85, hr * 0.3, hr * 0.45),
		Vector3(0, 0, 0.12))
	return cap.y + hr * 0.75


## Expressive eyes on a head of radius hr centred at (0, hy, hz): whites, pupils,
## a glint, and brows if brow_mat is given. spread and up place them as fractions
## of hr, size is the eye's radius as one. brows: the tilt of the right and left
## brow (positive frowns, inner end low; negative worries). lid: 0 open to 1 shut,
## drawn in lid_mat. out: how far out from the centre the eyes sit, in hr.
func _face(body: Node3D, hy: float, hr: float, spread: float, up: float, size: float, hz := 0.0,
		brows := Vector2.ZERO, brow_mat: Material = null, lid := 0.0, lid_mat: Material = null, out := 0.9) -> void:
	var white := _mat(Color("fbf8ef"))
	var ink := _mat(Color("15120f"))
	var z := sqrt(maxf(0.0, 1.0 - spread * spread - up * up))
	var s := hr * size
	for side: float in [1.0, -1.0]:
		var n := Vector3(spread * side, up, -z)
		var p := Vector3(0, hy, hz) + n * hr * out
		_part(body, _sphere(s), white, p, Vector3.ZERO, Vector3(1, 1.1, 0.8))
		_part(body, _sphere(s * 0.58), ink, p + n * s * 0.5)
		_part(body, _sphere(s * 0.2), white, p + n * s * 1.0 + Vector3(side * s * 0.15, s * 0.25, 0))
		if lid > 0.0 and lid_mat != null:
			_part(body, _sphere(s * 1.12), lid_mat, p + Vector3(0, s * (1.15 - lid * 1.1), 0) + n * s * 0.12,
				Vector3.ZERO, Vector3(1.05, 0.75, 0.95))
		if brow_mat != null:
			var tilt := brows.x if side > 0.0 else brows.y
			_part(body, _box(Vector3(s * 2.1, s * 0.42, s * 0.55)), brow_mat,
				p + Vector3(0, s * 1.55, 0) + n * s * 0.35, Vector3(0, -side * spread, side * tilt))


## A pivot for a part that moves on its own while the fighter stands about (look
## only): "sway" swings it to and fro, "twitch" flicks it now and then. Build the
## part inside it, relative to pos. _pose drives the pivots listed in "wiggles".
func _wiggle(body: Node3D, pos: Vector3, axis: Vector3, amp: float, speed: float, kind := "sway",
		rot := Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	p.rotation = rot
	body.add_child(p)
	var list: Array = body.get_meta("wiggles", [])
	list.append({"node": p, "axis": axis, "amp": amp, "speed": speed, "kind": kind, "rot": rot,
		"phase": randf() * TAU})
	body.set_meta("wiggles", list)
	return p


func _shift(pts: Array[Vector3], by: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in pts:
		out.append(p + by)
	return out


func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	return m


## A level ring of cloth or rope of radius rad (to the middle of the tube).
func _ring(body: Node3D, mat: Material, pos: Vector3, rad: float, thick: float) -> void:
	_part(body, _torus(rad - thick * 0.5, rad + thick * 0.5), mat, pos)


## A cloth band round a head of radius hr centred at c, at height y (a fraction
## of hr), knotted behind with two tails of tail_len that flutter.
func _headband(body: Node3D, mat: Material, c: Vector3, hr: float, y: float, tail_len: float) -> void:
	var rad := hr * sqrt(maxf(0.0, 1.0 - y * y))
	_part(body, _torus(rad * 0.97, rad * 1.08 + 0.02), mat, c + Vector3(0, hr * y, 0), Vector3.ZERO, Vector3(1, 1.6, 1))
	var back := c + Vector3(0, hr * y, rad * 1.04)
	_part(body, _sphere(hr * 0.12), mat, back)
	var tails := _wiggle(body, back, Vector3(0, 1, 0), 0.35, 3.0)
	for side: float in [-1.0, 1.0]:
		_part(tails, _box(Vector3(hr * 0.16, 0.02, tail_len)), mat, Vector3(side * hr * 0.08, -tail_len * 0.25, tail_len * 0.45),
			Vector3(0.5, side * 0.3, 0))


## A loop of beads round the neck at height y: it dips by drop at the front, where
## a bigger bead in big_mat hangs.
func _beads(body: Node3D, mat: Material, y: float, rad: float, count: int, bead: float, drop: float,
		big_mat: Material) -> void:
	for i in count:
		var a := TAU * float(i) / float(count)
		_part(body, _sphere(bead), mat, Vector3(sin(a) * rad, y - cos(a) * drop, -cos(a) * rad))
	_part(body, _sphere(bead * 1.7), big_mat, Vector3(0, y - drop - bead * 2.2, -rad * 1.02))


## A pale scar slashed across a head of radius hr centred at c, where dir points.
func _scar(body: Node3D, mat: Material, c: Vector3, hr: float, dir: Vector3, length: float, tilt: float) -> void:
	var n := dir.normalized()
	var rot := Vector3(0, atan2(-n.x, -n.z), tilt)
	_part(body, _box(Vector3(0.04, length, 0.03)), mat, c + n * hr * 1.01, rot)
	for k: float in [-0.25, 0.0, 0.25]:
		var along := Basis.from_euler(rot) * Vector3.UP
		_part(body, _box(Vector3(length * 0.22, 0.025, 0.03)), mat, c + n * hr * 1.02 + along * length * k, rot)


## A conical straw hat whose brim sits at c. Returns the height of its tip.
func _straw_hat(body: Node3D, c: Vector3, rad: float, height: float) -> float:
	var straw := _mat(Color("d8b46a"))
	var dark := _mat(Color("8e6a2e"))
	_part(body, _cyl(rad * 0.04, rad, height), straw, c + Vector3(0, height * 0.5, 0))
	_part(body, _cyl(rad * 0.38, rad * 0.47, height * 0.1), dark, c + Vector3(0, height * 0.62, 0))
	_part(body, _torus(rad * 0.96, rad * 1.03), dark, c)
	_part(body, _sphere(rad * 0.07), dark, c + Vector3(0, height, 0))
	return c.y + height + rad * 0.05


## A bottle gourd for wine, tied at the waist with red cord, centred at pos.
func _gourd(parent: Node3D, pos: Vector3, size: float) -> void:
	var shell := _mat(Color("c98b3a"))
	_part(parent, _sphere(size), shell, pos)
	_part(parent, _sphere(size * 0.66), shell, pos + Vector3(0, size * 1.3, 0))
	_part(parent, _cyl(size * 0.32, size * 0.36, size * 0.2), _mat(Color("8b1e1e")), pos + Vector3(0, size * 0.85, 0))
	_part(parent, _cyl(size * 0.14, size * 0.18, size * 0.4), _mat(Color("6b4a2a")), pos + Vector3(0, size * 2.0, 0))


## A green bamboo cane in segments, the panda's club.
func _build_bamboo(club: Node3D, reach: float) -> void:
	var green := _mat(Color("7fae3e"))
	var node_mat := _mat(Color("5c8a2a"))
	var leaf_mat := _mat(Color("9ccc52"))
	var segments := 4
	var seg_len := reach / segments
	var seg := CylinderMesh.new()
	seg.top_radius = 0.075
	seg.bottom_radius = 0.075
	seg.height = seg_len * 0.96
	var ring := CylinderMesh.new()
	ring.top_radius = 0.095
	ring.bottom_radius = 0.095
	ring.height = 0.05
	for i in segments:
		_part(club, seg, green, Vector3(0, 0, -seg_len * (i + 0.5)), Vector3(PI / 2, 0, 0))
		_part(club, ring, node_mat, Vector3(0, 0, -seg_len * (i + 1)), Vector3(PI / 2, 0, 0))
	var leaf := BoxMesh.new()
	leaf.size = Vector3(0.09, 0.015, 0.36)
	for side: float in [-1.0, 1.0]:
		_part(club, leaf, leaf_mat, Vector3(side * 0.14, 0, -seg_len * 3.0 + 0.12), Vector3(0, side * 0.7, 0))


## An acoustic guitar held by the neck, the rabbit's club: the body does the hitting.
func _build_guitar(club: Node3D, reach: float) -> void:
	var wood := _mat(Color("c2452d"))
	var neck_mat := _mat(Color("5a3a20"))
	var dark := _mat(Color("221510"))
	var lower := 0.3
	var upper := 0.22
	var lower_z := -(reach - lower)
	var upper_z := lower_z + lower + upper * 0.55
	var neck_len := -upper_z
	var neck := BoxMesh.new()
	neck.size = Vector3(0.09, 0.05, neck_len)
	_part(club, neck, neck_mat, Vector3(0, 0, -neck_len * 0.5))
	var headstock := BoxMesh.new()
	headstock.size = Vector3(0.14, 0.05, 0.2)
	_part(club, headstock, dark, Vector3(0, 0, 0.08))
	var bout := CylinderMesh.new()
	bout.top_radius = lower
	bout.bottom_radius = lower
	bout.height = 0.12
	_part(club, bout, wood, Vector3(0, 0, lower_z))
	var bout2 := CylinderMesh.new()
	bout2.top_radius = upper
	bout2.bottom_radius = upper
	bout2.height = 0.12
	_part(club, bout2, wood, Vector3(0, 0, upper_z))
	var hole := CylinderMesh.new()
	hole.top_radius = 0.08
	hole.bottom_radius = 0.08
	hole.height = 0.01
	_part(club, hole, dark, Vector3(0, 0.062, (lower_z + upper_z) * 0.5 + 0.03))
	var bridge := BoxMesh.new()
	bridge.size = Vector3(0.18, 0.02, 0.04)
	_part(club, bridge, dark, Vector3(0, 0.065, lower_z + 0.08))


## A frozen salmon held by the tail, the bear's club: the head is the far end.
func _build_salmon(club: Node3D, reach: float) -> void:
	var back := _mat(Color("d7826a"))
	var belly := _mat(Color("e4ecef"))
	var ice := _mat(Color("bfe6f7"))
	var dark := _mat(Color("1e2226"))
	var body_len := reach - 0.2
	var bz := -(reach - body_len * 0.5)
	_part(club, _sphere(0.5), back, Vector3(0, 0.03, bz), Vector3.ZERO, Vector3(0.32, 0.3, body_len))
	_part(club, _sphere(0.5), belly, Vector3(0, -0.03, bz), Vector3.ZERO, Vector3(0.28, 0.26, body_len * 0.97))
	# Forked tail fin at the grip, and a clear icy shell over the whole fish.
	_pair(club, _box(Vector3(0.14, 0.03, 0.3)), back, Vector3(0.1, 0, -0.04), Vector3(0, -0.7, 0))
	var shell := _mat(Color(0.8, 0.93, 1.0, 0.35))
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_part(club, _sphere(0.5), shell, Vector3(0, 0.0, bz), Vector3.ZERO, Vector3(0.4, 0.38, body_len * 1.0))
	_part(club, _box(Vector3(0.03, 0.1, 0.22)), back, Vector3(0, 0.17, bz + 0.1))
	_pair(club, _sphere(0.035), dark, Vector3(0.11, 0.04, -reach + 0.2))
	# Frost crystals stuck to its back.
	for i in 4:
		var z := -0.5 - i * (reach - 0.8) / 3.0
		_part(club, _box(Vector3(0.09, 0.05, 0.09)), ice, Vector3(0.05 * (i % 2 * 2 - 1), 0.17, z), Vector3(0.4, 0.8 * i, 0.3))


## A stone column with a square capital at the far end, the rhino's club.
func _build_pillar(club: Node3D, reach: float) -> void:
	var stone := _mat(Color("c3bcae"))
	var groove := _mat(Color("8f887b"))
	var cap := 0.18
	_rod(club, stone, 0.05, -(reach - cap), 0.12, 0.12)
	for i in 6:
		var a := TAU * i / 6.0
		_rod(club, groove, -0.35, -(reach - cap - 0.1), 0.02, 0.02, Vector3(cos(a), sin(a), 0) * 0.112)
	_part(club, _box(Vector3(0.38, 0.38, cap)), stone, Vector3(0, 0, -(reach - cap * 0.5)))
	_rod(club, groove, -(reach - cap), -(reach - cap - 0.06), 0.17, 0.17)
	_part(club, _box(Vector3(0.3, 0.3, 0.1)), stone, Vector3(0, 0, -0.28))


## A palm frond, the elephant's club: leaflets fan out along a stem.
func _build_frond(club: Node3D, reach: float) -> void:
	var stem := _mat(Color("8a6a3a"))
	var leaves: Array[StandardMaterial3D] = [_mat(Color("4f9a3a")), _mat(Color("6bb84a"))]
	_rod(club, stem, 0.05, -reach, 0.05, 0.02)
	var n := 9
	for i in n:
		var t := float(i) / (n - 1)
		var z0 := -0.45 - t * (reach - 0.6)
		var len := minf(0.3 + 0.35 * sin(PI * t), (reach + z0) / 0.85)
		var dir := Vector3(sin(0.55), 0, -cos(0.55))
		for side: float in [-1.0, 1.0]:
			var d := Vector3(dir.x * side, 0, dir.z)
			_part(club, _box(Vector3(0.07, 0.012, len)), leaves[i % 2], Vector3(0, 0, z0) + d * len * 0.5,
				Vector3(0, -0.55 * side, 0))
	_part(club, _box(Vector3(0.07, 0.012, 0.3)), leaves[0], Vector3(0, 0, -reach + 0.15))


## A classic golf driver, the tiger's club.
func _build_driver(club: Node3D, reach: float) -> void:
	var grip := _mat(Color("1f1f22"))
	var steel := _mat(Color("c9ccd2"))
	var head := _mat(Color("23262c"))
	_rod(club, grip, 0.06, -0.26, 0.04, 0.035)
	_rod(club, steel, -0.26, -(reach - 0.12), 0.026, 0.016)
	_part(club, _sphere(0.5), head, Vector3(0.06, -0.02, -(reach - 0.11)), Vector3.ZERO, Vector3(0.4, 0.15, 0.22))
	_part(club, _sphere(0.5), steel, Vector3(0.06, 0.035, -(reach - 0.12)), Vector3.ZERO, Vector3(0.24, 0.04, 0.1))


## A red lacquered bo staff with gold bands, the monkey's club.
func _build_staff(club: Node3D, reach: float) -> void:
	var wood := _mat(Color("9b2c22"))
	var gold := _mat(Color("d4a537"))
	_rod(club, wood, 0.1, -reach, 0.055, 0.055)
	for z: float in [0.04, -reach * 0.5 + 0.05, -reach * 0.5 - 0.05, -reach + 0.06]:
		_rod(club, gold, z + 0.03, z - 0.03, 0.068, 0.068)


## A fishing rod with a reel, line and bobber, the crane's club.
func _build_rod(club: Node3D, reach: float) -> void:
	var cork := _mat(Color("c8a070"))
	var blank := _mat(Color("23324a"))
	var metal := _mat(Color("b8bcc4"))
	var red := _mat(Color("d42a2a"))
	var white := _mat(Color("f3f3ef"))
	_rod(club, cork, 0.08, -0.28, 0.045, 0.04)
	_part(club, _cyl(0.07, 0.07, 0.05), metal, Vector3(0, -0.08, -0.2), Vector3(0, 0, PI / 2))
	_rod(club, blank, -0.28, -reach, 0.03, 0.013)
	# Line hangs from the tip to a red and white bobber.
	_part(club, _cyl(0.005, 0.005, 0.35), white, Vector3(0, -0.175, -reach + 0.02))
	_part(club, _sphere(0.07), red, Vector3(0, -0.36, -reach + 0.07), Vector3.ZERO, Vector3(1, 0.6, 1))
	_part(club, _sphere(0.065), white, Vector3(0, -0.4, -reach + 0.07), Vector3.ZERO, Vector3(1, 0.6, 1))


## A willow cricket bat with a rubber grip, the kangaroo's club.
func _build_cricket_bat(club: Node3D, reach: float) -> void:
	var grip := _mat(Color("2a2a2e"))
	var willow := _mat(Color("e6cf96"))
	var sticker := _mat(Color("c0392b"))
	_rod(club, grip, 0.08, -0.5, 0.038, 0.038)
	var blade := reach - 0.48
	_part(club, _box(Vector3(0.22, 0.07, blade)), willow, Vector3(0, 0, -(0.48 + blade * 0.5)))
	_part(club, _box(Vector3(0.16, 0.01, 0.12)), sticker, Vector3(0, 0.04, -0.62))


## A red lacquered chopstick with a bare wood tip, the mouse's club.
func _build_chopstick(club: Node3D, reach: float) -> void:
	var lacquer := _mat(Color("b02a2a"))
	var gold := _mat(Color("d8b04a"))
	var wood := _mat(Color("d9b88a"))
	_rod(club, lacquer, 0.05, -reach * 0.8, 0.05, 0.032)
	_rod(club, gold, -0.12, -0.18, 0.055, 0.054)
	_rod(club, wood, -reach * 0.8, -reach, 0.032, 0.014)


## A giant ping-pong paddle, the frog's club: the round blade does the hitting.
func _build_paddle(club: Node3D, reach: float) -> void:
	var wood := _mat(Color("c79a5b"))
	var red := _mat(Color("c8282c"))
	var black := _mat(Color("1d1d20"))
	var br := (reach - 0.8) * 0.5
	var bz := -(reach - br)
	_part(club, _box(Vector3(0.09, 0.07, 0.9)), wood, Vector3(0, 0, -0.4))
	_part(club, _cyl(br, br, 0.03), wood, Vector3(0, 0, bz))
	_part(club, _cyl(br * 0.97, br * 0.97, 0.012), red, Vector3(0, 0.02, bz))
	_part(club, _cyl(br * 0.97, br * 0.97, 0.012), black, Vector3(0, -0.02, bz))


## A closed umbrella held by its hooked handle, the duck's club.
func _build_umbrella(club: Node3D, reach: float) -> void:
	var canopy := _mat(Color("2c4a9a"))
	var strap := _mat(Color("e9e2d0"))
	var wood := _mat(Color("6b4a2e"))
	var metal := _mat(Color("c9ccd2"))
	_chain(club, wood, [Vector3(0, 0, -0.15), Vector3(0, 0, 0.08), Vector3(0, -0.07, 0.17),
		Vector3(0, -0.16, 0.15), Vector3(0, -0.2, 0.08)], 0.035, 0.03)
	_rod(club, metal, -0.15, -0.45, 0.02, 0.02)
	_rod(club, canopy, -0.4, -(reach - 0.12), 0.14, 0.025)
	_rod(club, strap, -0.75, -0.8, 0.118, 0.115)
	_rod(club, metal, -(reach - 0.12), -reach, 0.022, 0.006)


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	m.scale = scl
	parent.add_child(m)
	return m


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _sphere(rad: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = rad
	m.height = rad * 2.0
	return m


func _capsule(rad: float, length: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = rad
	m.height = maxf(length, rad * 2.0)
	return m


func _cyl(top: float, bottom: float, length: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = length
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


## Places a part on the right (+X) and its mirror image on the left.
func _pair(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	for side: float in [-1.0, 1.0]:
		_part(parent, mesh, mat, Vector3(pos.x * side, pos.y, pos.z), Vector3(rot.x, rot.y * side, rot.z * side), scl)


## Like _pair, but each side hangs on a hip pivot hip_y up (rig "leg_l" and
## "leg_r", which FighterMotion swings to walk). Returns [left pivot, right pivot].
func _legs(body: Node3D, mesh: Mesh, mat: Material, pos: Vector3, hip_y: float,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(pos.x * side, hip_y, pos.z)
		body.add_child(hip)
		_part(hip, mesh, mat, Vector3(pos.x * side, pos.y, pos.z) - hip.position, Vector3(rot.x, rot.y * side, rot.z * side), scl)
		_rig(body, "leg_l" if side < 0.0 else "leg_r", hip)
		out.append(hip)
	return out


## A capsule torso with a round head on top, the base most bodies share.
## Returns Vector2(head centre height, head radius).
func _trunk(body: Node3D, r: float, h: float, coat: Material, torso_frac: float,
		head_frac: float, head_scale := Vector3.ONE) -> Vector2:
	var torso_h := h * torso_frac
	_part(body, _capsule(r, torso_h), coat, Vector3(0, torso_h * 0.5, 0))
	var hr := r * head_frac
	var hy := torso_h + hr * 0.55
	_part(body, _sphere(hr), coat, Vector3(0, hy, 0), Vector3.ZERO, head_scale)
	return Vector2(hy, hr)


## Panda-style arms hanging at the sides, each on a shoulder pivot (rig "arm_l"
## and "arm_r", for FighterAnim). Returns [left pivot, right pivot].
func _arms(body: Node3D, r: float, h: float, mat: Material, length := 0.34) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var half := h * length * 0.5
	for side: float in [-1.0, 1.0]:
		var rot := Vector3(0, 0, 0.3 * side)
		var axis := Basis.from_euler(rot) * Vector3.UP
		var centre := Vector3(side * r * 0.95, h * (0.62 - length * 0.5), -r * 0.1)
		var pivot := Node3D.new()
		pivot.position = centre + axis * half
		body.add_child(pivot)
		_part(pivot, _capsule(r * 0.24, h * length), mat, -axis * half, rot)
		_rig(body, "arm_l" if side < 0.0 else "arm_r", pivot)
		out.append(pivot)
	return out


## Names a pivot for FighterAnim to move (victory dances, Signatures). Its
## built transform is its rest pose. hidden: shown only while animated.
func _rig(body: Node3D, rig_name: String, node: Node3D, hidden := false) -> void:
	var rig: Dictionary = body.get_meta("rig", {})
	rig[rig_name] = node
	body.set_meta("rig", rig)
	if hidden:
		node.visible = false
		node.set_meta("rig_hidden", true)


## Two round eyes on the front of a head of radius hr centred at (0, hy, hz);
## spread and up are fractions of hr.
func _eyes(body: Node3D, mat: Material, hy: float, hr: float, spread: float, up: float,
		size: float, hz := 0.0) -> void:
	var z := sqrt(maxf(0.0, 1.0 - spread * spread - up * up))
	_pair(body, _sphere(hr * size), mat, Vector3(hr * spread, hy + hr * up, hz - hr * z * 0.96))


## Two flat round ears with a coloured inner face toward the front. pos and rot
## are for the right ear; the left one is mirrored.
func _disc_ears(body: Node3D, outer: Material, inner: Material, pos: Vector3, rad: float, rot: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var p := Vector3(pos.x * side, pos.y, pos.z)
		var rt := Vector3(rot.x, rot.y * side, rot.z * side)
		var n := Basis.from_euler(rt) * Vector3.UP
		_part(body, _cyl(rad, rad, 0.05), outer, p, rt)
		_part(body, _cyl(rad * 0.72, rad * 0.72, 0.02), inner, p - n * 0.03, rt)


## A cone from base, leaning forward by tilt (negative leans toward -Z).
## Returns the height of its tip.
func _horn(body: Node3D, mat: Material, base: Vector3, rad: float, length: float, tilt: float) -> float:
	var dir := Vector3(0, cos(tilt), sin(tilt))
	_part(body, _cyl(0.0, rad, length), mat, base + dir * length * 0.5, Vector3(tilt, 0, 0))
	return base.y + dir.y * length


## A thin ring hugging a round part of radius rad, for stripes: only its rim shows.
func _band(body: Node3D, mat: Material, pos: Vector3, rad: float, rot := Vector3.ZERO) -> void:
	_part(body, _cyl(rad * 1.04, rad * 1.04, 0.07), mat, pos, rot)


## A capsule from a to b.
func _limb(parent: Node3D, mat: Material, a: Vector3, b: Vector3, rad: float) -> void:
	var d := b - a
	var m := _part(parent, _capsule(rad, d.length() + rad * 2.0), mat, (a + b) * 0.5)
	m.basis = Basis(Quaternion(Vector3.UP, d.normalized()))


## Capsules joining the points in turn, tapering from r0 to r1: tails, trunks, necks.
func _chain(parent: Node3D, mat: Material, pts: Array[Vector3], r0: float, r1: float) -> void:
	for i in pts.size() - 1:
		_limb(parent, mat, pts[i], pts[i + 1], lerpf(r0, r1, float(i) / maxf(1.0, pts.size() - 2.0)))


## A cylinder or cone lying along -Z from z_near to z_far, for club shafts.
func _rod(club: Node3D, mat: Material, z_near: float, z_far: float, r_near: float, r_far: float,
		offset := Vector3.ZERO) -> void:
	_part(club, _cyl(r_far, r_near, z_near - z_far), mat, offset + Vector3(0, 0, (z_near + z_far) * 0.5),
		Vector3(-PI / 2, 0, 0))


## Swap in the look and hazard of another arena (a new round can change it).
func _set_arena(id: String) -> void:
	_arena_id = Rules.clean_arena(id)
	_hazard = Hazard.make(_arena_id)
	if _arena_view != null:
		_arena_view.queue_free()
	# Fresh materials each time, so nothing a view set carries over.
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color("c9a46a")
	_arena_top_mesh.material = top_mat
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color("e9ddc3")
	_arena_edge_mesh.material = edge_mat
	_arena_view = ArenaView.make(_arena_id)
	_arena_view.name = "ArenaView"
	_arena_view.sfx = _sfx
	_world.add_child(_arena_view)
	_arena_view.build(top_mat, edge_mat)
	_backdrop.apply(_arena_view)


func _clear_views() -> void:
	for id in _views:
		(_views[id] as Node3D).queue_free()
	_views.clear()


func _build_world() -> void:
	_world = Node3D.new()
	add_child(_world)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.7, 0.8)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_world.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = Color("fff0d8")  # a soft, warm dawn sun
	sun.shadow_enabled = true
	_world.add_child(sun)

	_camera = Camera3D.new()
	_camera.fov = 50
	_world.add_child(_camera)
	_camera.position = CAMERA_POS
	_camera.look_at(CAMERA_LOOK)

	# The arena is a unit-radius disc scaled to the current radius each frame.
	_arena = Node3D.new()
	_world.add_child(_arena)
	var edge := MeshInstance3D.new()
	var edge_mesh := CylinderMesh.new()
	edge_mesh.top_radius = 1.0
	edge_mesh.bottom_radius = 0.8
	edge_mesh.height = 1.0
	edge_mesh.radial_segments = 64
	_arena_edge_mesh = edge_mesh
	edge.mesh = edge_mesh
	edge.position.y = -0.5
	_arena.add_child(edge)
	var top := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 0.95
	top_mesh.bottom_radius = 0.95
	top_mesh.height = 0.02
	top_mesh.radial_segments = 64
	_arena_top_mesh = top_mesh
	top.mesh = top_mesh
	top.position.y = 0.005
	_arena.add_child(top)
	_backdrop = Backdrop.new()
	_backdrop.name = "Backdrop"
	_world.add_child(_backdrop)
	_backdrop.setup(env, _arena)
	_set_arena(Rules.DEFAULT_ARENA)
	_world.visible = false


# --- UI --------------------------------------------------------------------

func _show(screen: String) -> void:
	_menu.visible = screen == "menu"
	_lobby.visible = screen == "lobby"
	_hud.visible = screen == "match"
	_world.visible = screen == "match"
	_ink_backdrop.visible = screen != "match"
	_music.follow_screen(screen)  # main theme on the menu and in the Room, fades out for the Match


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ink_backdrop = InkBackdrop.new()
	layer.add_child(_ink_backdrop)

	# The main menu: the logo is the hero, with the tagline under it, and
	# beside it a paper card to make or join a Room.
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.theme = UiStyle.panel_theme()
	layer.add_child(_menu)
	_menu.add_child(MenuVignette.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	var stage := HBoxContainer.new()
	stage.add_theme_constant_override("separation", 30)
	center.add_child(stage)
	var hero := VBoxContainer.new()
	hero.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_theme_constant_override("separation", 2)
	stage.add_child(hero)
	hero.add_child(MenuLogo.new(680))
	var tag_row := HBoxContainer.new()
	tag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_row.add_theme_constant_override("separation", 16)
	hero.add_child(tag_row)
	var tag_font := FontVariation.new()
	tag_font.base_font = UiStyle.brush_font()
	tag_font.spacing_glyph = 3
	for side in 2:
		var rule := Ornament.new()
		rule.custom_minimum_size = Vector2(96, 26)
		tag_row.add_child(rule)
		if side == 0:
			var tagline := _label(tag_row, "Prove your worth", 34)
			tagline.add_theme_font_override("font", tag_font)
			tagline.add_theme_color_override("font_color", UiStyle.CREAM)
			tagline.add_theme_constant_override("outline_size", 10)
			tagline.add_theme_color_override("font_outline_color", Color(UiStyle.INK, 0.85))
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stage.add_child(card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	_title_row(box, "Play with friends", 32, "战")
	box.add_child(Ornament.new())
	_caption(box, "Your name")
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.text = "Player%d" % _rng.randi_range(10, 99)
	box.add_child(_name_edit)
	_caption(box, "Server")
	_addr_edit = LineEdit.new()
	_addr_edit.placeholder_text = "Server address"
	_addr_edit.text = "127.0.0.1"
	box.add_child(_addr_edit)
	box.add_child(_gap(6))
	var create := Button.new()
	create.text = "Create room"
	create.pressed.connect(func() -> void: _connect("create"))
	UiStyle.style_hero_button(create, 30)
	_juicy(create)
	box.add_child(create)
	box.add_child(Ornament.new("", "or join a friend"))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 10)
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
	UiStyle.style_quiet_button(join)
	_juicy(join)
	join_row.add_child(join)
	_status = _label(box, "", 18)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	# --menu-screenshot <dir>: save the main menu a few moments in (debugging).
	if opts.has("menu-screenshot"):
		for at: float in [0.4, 1.8, 5.0]:
			get_tree().create_timer(at).timeout.connect(func() -> void:
				var path := "%s/zoon_menu_%dms.png" % [String(opts["menu-screenshot"]), int(at * 1000.0)]
				get_viewport().get_texture().get_image().save_png(path)
				print("[client] screenshot saved to %s" % path))

	var lbox := _centered_box(layer)
	_lobby = lbox.get_parent().get_parent() as Control
	_lobby.theme = UiStyle.panel_theme()
	_lobby_title = _title_row(lbox, "Room", 46, "房")
	lbox.add_child(Ornament.new("", "Share the code with friends: 2–4 players"))
	# Two columns: the room's players and settings, and the fighter select.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	lbox.add_child(columns)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(260, 0)
	side.add_theme_constant_override("separation", 10)
	columns.add_child(side)
	_fighter_select = FighterSelect.new()
	columns.add_child(_fighter_select)
	_fighter_select.setup(ANIMAL_NAMES, func(a: String) -> Node3D: return build_fighter_model(a, UiStyle.GOLD))
	_fighter_select.chosen.connect(func(a: String) -> void:
		if _sfx.has("pick_" + a):
			_sfx.play("pick_" + a)  # the animal answers (docs/audio.md, pick calls)
		else:
			_sfx.play("ui_click", -3.0)
		Net.set_animal.rpc_id(1, a))
	lbox = side
	_caption(lbox, "In the room")
	_lobby_players = _label(lbox, "", 21)
	_lobby_players.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lobby_players.visible = false  # replaced by the roster; kept for its text
	_build_room_extras(lbox)
	lbox.add_child(Ornament.new())
	_caption(lbox, "Settings")
	_arena_select = ArenaPicker.new()
	_arena_select.chosen.connect(func(id: String) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_arena.rpc_id(1, id))
	lbox.add_child(_arena_select)
	_twists_check = WackoToggle.new()
	_twists_check.button_pressed = Rules.TWISTS_DEFAULT_ON
	_twists_check.toggled.connect(func(on: bool) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_twists.rpc_id(1, on))
	lbox.add_child(_twists_check)
	lbox.add_child(_teams_button)
	# Start sits at the foot of the column, the one big gold thing on the screen.
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbox.add_child(push)
	# Leave sits small beside Start, so the column fits short windows.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	lbox.add_child(foot)
	var leave := Button.new()
	leave.text = "← Leave"
	leave.tooltip_text = "Leave the Room"
	leave.custom_minimum_size = Vector2(0, 78)
	leave.pressed.connect(func() -> void: _leave_to_menu(""))
	UiStyle.style_quiet_button(leave)
	_juicy(leave)
	foot.add_child(leave)
	_start_button = Button.new()
	_start_button.custom_minimum_size = Vector2(0, 78)
	_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_button.pressed.connect(func() -> void: Net.start_match.rpc_id(1))
	UiStyle.style_hero_button(_start_button, 32)
	_juicy(_start_button)
	foot.add_child(_start_button)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UiStyle.hud_theme()
	layer.add_child(_hud)
	_hud_rows = HBoxContainer.new()
	_hud_rows.position = Vector2(12, 8)
	_hud_rows.add_theme_constant_override("separation", 14)
	_hud.add_child(_hud_rows)
	_hud_top = _label(_hud, "", 30)
	# Top right, clear of the row of Balance gauges on the left.
	_hud_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_hud_top.offset_top = 12
	_hud_top.offset_right = -20
	_hud_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_top.add_theme_constant_override("outline_size", 8)
	_hud_top.add_theme_color_override("font_outline_color", UiStyle.INK)
	_hud_top.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud_msg = _label(_hud, "", 64)
	_hud_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hud_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud_msg.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hud_msg.add_theme_constant_override("outline_size", 12)
	_hud_msg.add_theme_color_override("font_outline_color", Color.BLACK)
	_charge_bar = ProgressBar.new()
	_charge_bar.max_value = 1.0
	_charge_bar.show_percentage = false
	_charge_bar.add_theme_stylebox_override("fill", UiStyle.bar_fill(UiStyle.GOLD))
	_charge_bar.add_theme_stylebox_override("background", UiStyle.bar_back())
	_charge_bar.custom_minimum_size = Vector2(320, 18)
	_charge_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_charge_bar.offset_top = -70
	_charge_bar.offset_bottom = -52
	_charge_bar.offset_left = -160
	_charge_bar.offset_right = 160
	_hud.add_child(_charge_bar)
	_sig_label = _label(_hud, "", 23)
	_sig_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sig_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sig_label.offset_top = -112
	_sig_label.offset_bottom = -78
	_sig_label.add_theme_constant_override("outline_size", 6)
	_sig_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 0.92, 0.6, 0.0)
	_hud.add_child(_flash_rect)
	_parry_cue = ParryCue.new()
	_hud.add_child(_parry_cue)
	_hajime_cue = HajimeCue.new()
	_hud.add_child(_hajime_cue)
	_twist_cue = TwistCue.new()
	_hud.add_child(_twist_cue)
	_cut_hint = _label(_hud, "SPACE  —  FLASH CUT", 21)
	_cut_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_cut_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cut_hint.offset_top = -100
	_cut_hint.offset_bottom = -72
	_cut_hint.add_theme_constant_override("outline_size", 6)
	_cut_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_cut_hint.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	_cut_hint.visible = false
	var help := _label(_hud, "WASD move  ·  hold left mouse: charge swing, release to hit  ·  Space dodge (at full charge: Flash Cut, a slicing dash)  ·  Shift / right mouse: parry (tap just before a swing lands)  ·  E / Q / middle mouse: signature", 17)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -36
	help.offset_bottom = -10
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.modulate = Color(1, 1, 1, 0.85)


func _rebuild_hud_rows() -> void:
	for c in _hud_rows.get_children():
		c.queue_free()
	_balance_bars.clear()
	for p in room["players"]:
		var id := int(p["id"])
		var gauge := BalanceGauge.new()
		gauge.setup(String(p["animal"]), _color_of(id), String(p["name"]),
			int(p["wins"]))
		_hud_rows.add_child(gauge)
		_balance_bars[id] = gauge


func _update_hud() -> void:
	for fa in latest["f"]:
		var id := int(fa[0])
		if _balance_bars.has(id):
			var gauge: BalanceGauge = _balance_bars[id]
			var out := int(fa[9]) == Fighter.State.FALLING or int(fa[9]) == Fighter.State.OUT
			gauge.set_value(float(fa[12]), out)
	var ph := int(latest["ph"])
	var pt := float(latest["pt"])
	var ft := float(latest["ft"])
	var secs := int(ft)
	_hud_top.text = "Round %d  ·  %s   %d:%02d" % [int(latest["rn"]),
		Rules.ARENAS[Rules.clean_arena(_arena_id)]["title"], secs / 60, secs % 60]
	if _twists.kind != "":
		_hud_top.text += "   ·   %s %ds" % [Rules.TWISTS[_twists.kind]["title"], ceili(_twists.time_left)]
	var msg := ""
	match ph:
		RoundSim.Phase.COUNTDOWN:
			msg = str(ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.FIGHT:
			if bool(latest["sd"]) and ft - Rules.SUDDEN_DEATH_AT < 2.0:
				msg = "SUDDEN DEATH"
		RoundSim.Phase.OVER:
			if int(latest.get("mt", Rules.NO_TEAM)) != Rules.NO_TEAM:
				msg = "%s wins the match!" % TeamStyle.team_name(int(latest["mt"]))
			elif int(latest["mw"]) != RoundSim.NO_WINNER:
				msg = "%s wins the match!" % _name_of(int(latest["mw"]))
			elif bool(latest["d"]):
				msg = "Draw! Round replays"
			elif int(latest.get("wt", Rules.NO_TEAM)) != Rules.NO_TEAM:
				msg = "%s wins the round" % TeamStyle.team_name(int(latest["wt"]))
			else:
				msg = "%s wins the round" % _name_of(int(latest["w"]))
	# A parry has its own cue (ParryCue); keep the middle clear while it plays.
	if msg == "" and _twist_banner > 0.0 and _parry_banner <= 0.0:
		msg = _twist_title
	_hud_msg.text = msg
	if me != null and not me.signature().is_empty():
		var sig_name := String(me.signature()["name"])
		_sig_label.text = "E  %s  —  ready" % sig_name if me.can_signature() \
			else "E  %s  —  %.1fs" % [sig_name, me.sig_cooldown]
		_sig_label.modulate = Color(0.6, 0.9, 1.0) if me.can_signature() else Color(1, 1, 1, 0.55)
	else:
		_sig_label.text = ""
	_charge_bar.visible = me != null and me.state == Fighter.State.CHARGING
	if me != null:
		_charge_bar.value = me.charge
	# Fully charged: Space now Flash Cuts instead of dodging (if the dodge is ready).
	_cut_hint.visible = _charge_bar.visible and me.charge >= Rules.FULL_CHARGE
	if _cut_hint.visible:
		var ready := me.dodge_cooldown <= 0.0
		_cut_hint.text = "SPACE  —  FLASH CUT" if ready else "FLASH CUT  %.1fs" % me.dodge_cooldown
		_cut_hint.modulate = Color(1, 1, 1, 0.75 + 0.25 * sin(_match_time * 14.0)) if ready else Color(1, 1, 1, 0.5)
		_sig_label.text = ""  # the hint sits where the Signature line does


## A Smash: a huge jolt now, then the splat gag.
func _smash_fx(victim: int, data: Dictionary) -> void:
	_shake = maxf(_shake, 1.0)
	_sfx.play("hit_full", 3.0)
	_splat_fx(victim, data)


## The splat gag (SplatCue), for a Smash or a Ring-out launched at
## SplatCue.RINGOUT_SPEED or more: the fighter flies off into the sky and comes
## back to smoosh against the screen. Big in the middle if it ends the Round
## (no other side is left in), else smaller in a corner, so the fight stays
## readable. Once per fighter at a time (a Smash's Ring-out does not replay it).
func _splat_fx(victim: int, data: Dictionary) -> void:
	if SplatCue.hiding(get_tree(), victim):
		return
	var animal := _animal_of(victim)
	var colour := _color_of(victim)
	var from := (_views[victim] as Node3D).global_transform if _views.has(victim) else Transform3D.IDENTITY
	var splat := SplatCue.new()
	_hud.add_child(splat)
	splat.cue.connect(_on_splat_cue.bind(splat))
	splat.launch(victim, animal, colour, build_fighter_model(animal, colour), from, _camera, _ends_round(victim, data))


## Whether losing this fighter leaves at most one side (a fighter, or a team) in the Round.
func _ends_round(victim: int, data: Dictionary) -> bool:
	var sides := {}
	for fa in data["f"]:
		var id := int(fa[0])
		var state := int(fa[9])
		if id != victim and state != Fighter.State.FALLING and state != Fighter.State.OUT:
			sides[_team_of(id) if _teams_on() else id] = true
	return sides.size() <= 1


## How fast a fighter is flying across the ground in this snapshot (m/s).
func _launch_speed(id: int, data: Dictionary) -> float:
	for fa in data["f"]:
		if int(fa[0]) == id:
			return Vector2(float(fa[4]), float(fa[6])).length()
	return 0.0


## A splat gag's sounds (the corner one quieter), and a jolt as the fighter hits the glass.
func _on_splat_cue(sound: String, splat: SplatCue) -> void:
	var db := 0.0 if splat.big else -5.0
	_sfx.play(sound, db - (3.0 if sound == "smash_squeak" else 0.0))
	if sound == "smash_splat":
		_shake = maxf(_shake, 0.45 if splat.big else 0.15)
		_sfx.play("impact_thud", db - 2.0)
		var cry := _animal_of(splat.victim) + "_ring_out"
		if splat.big and _sfx.has(cry):
			_sfx.play(cry)


## A screen title: a red seal with `glyph` beside the title text. Returns the label.
func _title_row(parent: Node, text: String, size: int, glyph: String) -> Label:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var seal := Ornament.new(glyph)
	seal.custom_minimum_size = Vector2.ONE * (size * 0.8)
	row.add_child(seal)
	var l := _label(row, text, size)
	l.add_theme_color_override("font_color", UiStyle.LACQUER)
	return l


## A small caption over a field or section.
func _caption(parent: Node, text: String) -> Label:
	var l := _label(parent, text, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_color_override("font_color", Color(UiStyle.LACQUER, 0.85))
	return l


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


## Buttons lift a little under the mouse and dip when pressed.
func _juicy(b: Button) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	var to := func(target: float) -> void:
		if b.disabled:
			return
		var t := b.create_tween()
		t.tween_property(b, "scale", Vector2.ONE * target, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.mouse_entered.connect(to.bind(1.04))
	b.mouse_exited.connect(to.bind(1.0))
	b.button_down.connect(to.bind(0.97))
	b.button_up.connect(to.bind(1.04))


## While a match can start, the Start button breathes with a warm glow.
func _set_start_pulse(on: bool) -> void:
	if on == (_start_pulse != null):
		return
	if _start_pulse != null:
		_start_pulse.kill()
		_start_pulse = null
		_start_button.self_modulate = Color.WHITE
		return
	_start_pulse = _start_button.create_tween().set_loops()
	_start_pulse.tween_property(_start_button, "self_modulate", Color(1.18, 1.1, 0.95), 0.7).set_trans(Tween.TRANS_SINE)
	_start_pulse.tween_property(_start_button, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)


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


# --- Teams and bots (glossary: Team) -------------------------------------------

func _teams_on() -> bool:
	return bool(room.get("teams", false))


func _team_of(id: int) -> int:
	return int(_player(id).get("team", Rules.NO_TEAM))


func _is_teammate(id: int) -> bool:
	return _teams_on() and id != my_id and _team_of(id) == _team_of(my_id)


## A fighter's colour on its sash, name tag, gauge and splat: its team's in
## Teams mode, else its slot's.
func _color_of(id: int) -> Color:
	if _teams_on() and _team_of(id) != Rules.NO_TEAM:
		return TeamStyle.color(_team_of(id))
	return slot_colors[_slot_of(id) % slot_colors.size()]


## Whether Start may be pressed as far as teams go: each team has a fighter.
func _teams_ready() -> bool:
	if not _teams_on():
		return true
	var seen := {}
	for p in room.get("players", []):
		seen[int(p.get("team", 0))] = true
	return seen.size() >= Rules.TEAM_COUNT


## The Room list (with team switching), Add bot / Remove bot and the Teams
## mode switch, which _build_ui places beside Wacko mode.
func _build_room_extras(parent: Control) -> void:
	_roster = RoomRoster.new()
	_roster.team_clicked.connect(func(id: int, team: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_team.rpc_id(1, id, team))
	parent.add_child(_roster)
	# Add bot / Remove bot sit on the "In the room" caption's line, to save height.
	var caption := parent.get_child(_lobby_players.get_index() - 1) as Control
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	parent.move_child(row, caption.get_index())
	caption.reparent(row)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_bot_button = Button.new()
	_add_bot_button.text = "+ Add bot"
	_add_bot_button.tooltip_text = "A computer fighter joins the Room"
	_add_bot_button.pressed.connect(func() -> void:
		_sfx.play("ui_click", -3.0)
		Net.add_bot.rpc_id(1))
	_style_small_quiet(_add_bot_button)
	_juicy(_add_bot_button)
	row.add_child(_add_bot_button)
	_remove_bot_button = Button.new()
	_remove_bot_button.text = "− Remove bot"
	_remove_bot_button.tooltip_text = "The last bot added leaves"
	_remove_bot_button.pressed.connect(func() -> void:
		_sfx.play("ui_click", -3.0)
		Net.remove_bot.rpc_id(1))
	_style_small_quiet(_remove_bot_button)
	_juicy(_remove_bot_button)
	row.add_child(_remove_bot_button)
	_teams_button = Button.new()
	_teams_button.toggle_mode = true
	_teams_button.tooltip_text = "Teams 2v2: Red against Jade, teammates cannot hit each other"
	_teams_button.toggled.connect(func(on: bool) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_teams.rpc_id(1, on))
	_style_small_quiet(_teams_button)
	_juicy(_teams_button)


## UiStyle's quiet button, a little smaller, faded out when disabled.
func _style_small_quiet(b: Button) -> void:
	UiStyle.style_quiet_button(b)
	for state: String in ["normal", "hover", "pressed"]:
		var box := (b.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.content_margin_left = 12
		box.content_margin_right = 12
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, box)
	var off := StyleBoxFlat.new()
	off.bg_color = Color(UiStyle.PAPER_EDGE, 0.12)
	off.border_color = Color(UiStyle.PAPER_EDGE, 0.6)
	off.set_border_width_all(2)
	off.set_corner_radius_all(24)
	off.content_margin_left = 12
	off.content_margin_right = 12
	off.content_margin_top = 2
	off.content_margin_bottom = 2
	off.anti_aliasing = true
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_color_override("font_disabled_color", Color(UiStyle.INK, 0.35))
	b.add_theme_font_size_override("font_size", 16)


func _refresh_room_buttons() -> void:
	var players: Array = room.get("players", [])
	var bots := players.filter(func(p: Dictionary) -> bool: return bool(p.get("bot", false))).size()
	_add_bot_button.disabled = players.size() >= Rules.MAX_PLAYERS
	_remove_bot_button.disabled = bots == 0
	_teams_button.set_pressed_no_signal(_teams_on())
	_teams_button.text = "Mode:  Teams 2v2  (Red vs Jade)" if _teams_on() else "Mode:  Free-for-all"


## Dev and playtest flags, sent once on entering a Room: --add-bots N adds N
## server bots, --teams turns Teams mode on.
func _apply_room_opts() -> void:
	for i in int(opts.get("add-bots", 0)):
		Net.add_bot.rpc_id(1)
	if opts.has("teams"):
		Net.set_teams.rpc_id(1, true)

