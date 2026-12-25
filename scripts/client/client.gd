extends Node
## The game client: title, menus, room lobby and the 3D view of a round.
##
## Screens (_show): "title", "menu" (MainMenu), "credits", "lobby" (the Room),
## "match" and "rematch" (RematchPanel); the Settings and the match menu
## (PauseMenu) are overlays. Getting into and out of Rooms goes through
## MatchFlow, the one place that knows about servers.
##
## Netcode (ADR 0003): the client predicts only its own fighter by running the
## shared Fighter.step() on its inputs, and re-applies unacknowledged inputs on
## top of every server snapshot. Everyone else is drawn slightly in the past,
## interpolated between snapshots. Hits, knockback and ring-outs only ever come
## from the server.
##
## With --bot the client plays by itself (used by tests/smoke.sh).

## Remote fighters are drawn between the last two simulated ticks (rollback,
## ADR 0011: the simulation is already as current as it can be).
const INTERP_DELAY_TICKS := 1.0
## --anim-gallery sequences (see _start_gallery) and their default moments.
const GALLERY_SEQUENCES := {
	"walk": "0.80,0.87,0.94,1.01,1.08,1.15", "run": "0.80,0.86,0.92,0.98,1.04,1.10",
	"stop": "0.5,0.62,0.7,0.78,0.9,1.2", "turn": "0.45,0.52,0.58,0.65,0.75,0.9",
	"swing": "0.3,0.62,0.7,0.8,0.95,1.1", "hit": "0.22,0.3,0.45,0.7,0.88,1.0",
	"strafe": "0.80,0.88,0.96,1.04,1.12,1.20", "backpedal": "0.80,0.88,0.96,1.04,1.12,1.20",
	"stance": "1.0,1.6,2.2,2.6,3.0,3.4", "charge": "0.1,0.3,0.5,0.7,0.9,1.1"}
## Every animal in fighter select order; the secret one (Princess Sparkle) last, her card
## hidden until this game is unlocked (FighterSelect.secret_unlocked).
const ANIMAL_NAMES: Array[String] = ["panda", "bear", "rhino", "elephant", "tiger", "monkey", "crane", "kangaroo",
	"rabbit", "mouse", "frog", "duck", "unicorn"]
## Seconds the glint along Princess Sparkle's horn shows her reach on a Swing or
## a Combo poke (_horn_glint).
const HORN_GLINT_TIME := 0.18
## Seconds of rear-up the Horn Beam's charge cue (sfx/unicorn_beam_charge) is
## built for: it starts this minus her windup in, so it ends as the beam fires.
const BEAM_CHARGE_CUE := 0.55
const ROOM_RULE := "Share the code with friends: 2–4 players"  ## under the title of a Room on a dedicated server
const ROOM_RULE_JOINED := "2–4 players: pick your fighter"  ## and of one a player's game hosts (its code is no use)
const CAMERA_POS := Vector3(0, 17, 13)
const CAMERA_LOOK := Vector3(0, 0, 0.5)
const GONG_CAMERA_POS := Vector3(0, 27, 21)
const GONG_CAMERA_FOV := 32.5
## Golf-Fu's hole flyover in the countdown (s of it): from the own fighter
## along the path to the cup, a beat there, then a cut back to the fighter.
const FLY_START := 0.15
const FLY_AT_CUP := 2.0
const FLY_BACK := 2.35
const FLY_PULL := 1.3  ## how far back the camera stands in the flyover (x the usual)
## Golf-Fu's ball framing: the camera leans toward the own ball once it is
## FRAME_NEAR..FRAME_FULL m from the fighter, and lets it go from FRAME_FAR to
## FRAME_GONE m (the off-screen arrow's job then); it leans at most FRAME_SHIFT m
## and stands up to FRAME_PULL further back, so the fighter stays in view.
const FRAME_NEAR := 8.0
const FRAME_FULL := 18.0
const FRAME_FAR := 32.0
const FRAME_GONE := 42.0
const FRAME_SHIFT := 6.0
const FRAME_PULL := 0.22
## Boss Rush: the camera keeps the fighters, the Boss and its lane in view,
## between BOSS_CAMERA_NEAR and BOSS_CAMERA_FAR times the usual camera's
## distance, its centre at most BOSS_CAMERA_DRIFT of the arena's radius off
## the middle.
const BOSS_CAMERA_NEAR := 1.25
const BOSS_CAMERA_FAR := 1.85
const BOSS_CAMERA_DRIFT := 0.35
## On the Sea of Clouds (CloudSea) a fighter can ride a drifting cloud well
## past the main floor's rim: there the centre may drift this far (of the
## radius) and the camera pull back to this far, so riders stay in view.
const CLOUD_CAMERA_DRIFT := 1.0
const CLOUD_CAMERA_FAR := 2.6
## Seconds into the Giant AI's shutdown when the whole team starts to dance.
const AI_CHEER_AT := 2.8
## How far behind the Giant AI's face the boss camera also frames (m).
const AI_CAMERA_WALL_BIAS := 5.0
## The Shadow Puppet Stage: the boss camera also frames this far (m) behind the
## paper screen's foot (Rules.PUPPET_SCREEN_BACK), and may drift back to
## PUPPET_CAMERA_DRIFT of the radius and pull out to PUPPET_CAMERA_FAR, so the
## paper sits low enough on screen for the Boss's shadow Telegraph on it to
## show under the HUD's Boss bar.
const PUPPET_CAMERA_SCREEN_BIAS := 6.0
const PUPPET_CAMERA_DRIFT := 0.5
const PUPPET_CAMERA_FAR := 2.05
## How far behind the Giant Octopus's head the boss camera also frames (m),
## so its tall mantle and face stay below the top of the screen and its HUD.
const OCTOPUS_CAMERA_BIAS := 7.0
## The octopus fight's countdown banner sits this far down the screen (share of
## its height), off its rise from the sea at the top (RoundBanner.BAND_Y elsewhere).
const OCTOPUS_BANNER_Y := 0.6
## The Pearl Dragon lying across the void as a bridge: the camera frames this
## far (m) past her head, so the head out past the rim stays on screen.
const DRAGON_CAMERA_PAST_HEAD := 3.0
const BOSS_CAMERA_MARGIN := 3.5

## Gongball's broadcast camera: from GONG_CAMERA_POS's direction, as near as
## frames the ball and every fighter on the pitch (GONG_CAM_PAD m round them),
## between GONG_CAM_NEAR and GONG_CAM_FAR m away, easing at GONG_CAM_EASE.
## Padding (m) beyond the action: GONG_CAM_PAD across (room for name tags),
## GONG_CAM_PAD_FAR on the far side (under the HUD's portraits and plaque) and
## GONG_CAM_PAD_NEAR on the near side. With the ball within GONG_CAM_GONG_NEAR
## m of an end, that gong is framed too.
## GONG_CAM_ZOOM_OUT: how much further back than a tight fit it always sits.
## It comes nearer than GONG_CAM_NEAR, down to GONG_CAM_PACKED, only when the
## ball and every fighter are packed together: easing in as their spread (the
## longer side of the box round them, m) shrinks from GONG_CAM_LOOSE to
## GONG_CAM_TIGHT.
const GONG_CAM_NEAR := 40.0
const GONG_CAM_PACKED := 35.0
const GONG_CAM_LOOSE := 9.0
const GONG_CAM_TIGHT := 5.0
const GONG_CAM_FAR := 62.0
const GONG_CAM_ZOOM_OUT := 1.2
const GONG_CAM_PAD := 5.0
const GONG_CAM_PAD_FAR := 5.5
const GONG_CAM_PAD_NEAR := 1.5
const GONG_CAM_GONG_NEAR := 12.0
const GONG_CAM_EASE := 4.0

## The Giant AI's arena is wider and its shots fill it: the camera stays
## further out, between these (times the usual camera's distance), so the
## whole floor in front of it reads.
const AI_CAMERA_NEAR := 1.7
const AI_CAMERA_FAR := 2.05
## The victory camera: where it sits relative to the Round's winner, what it
## looks at, and how long it takes to ease in (and back out).
const VICTORY_CAM_OFFSET := Vector3(0, 5.4, 6.8)
const VICTORY_CAM_LOOK := Vector3(0, 2.3, 0)  ## above the winner, so it stands below the HUD message
const VICTORY_CAM_EASE := 0.9
const VICTORY_TURN := 0.45  ## the winner turns to face the camera this far off square, so its moves read in profile

var opts: Dictionary = {}
var is_bot: bool = false

var slot_colors: Array[Color] = UiStyle.SLOT_COLORS  ## the player slots' colours (UiStyle owns the palette)

# Connection and room
var my_id: int = 0
var room: Dictionary = {}
var in_match: bool = false
var _bot_started: bool = false

# Prediction of the own fighter
var me: Fighter = null
var _seq: int = 0
var _drawn_tick: int = -1  ## the session tick last turned into a snapshot

# Snapshots of everyone
var _snaps: Array[Dictionary] = []
var latest: Dictionary = {}
var _render_tick: float = 0.0
var _round: int = -1
var _shake: float = 0.0
var _hitstop: float = 0.0       ## seconds the other fighters freeze after a parry
var _flash: float = 0.0         ## screen flash strength (parry)
var _fov_kick: float = 0.0      ## camera punch-in strength (parry)
var _rumble: float = 0.0        ## low steady shake (an earthquake building)
var _twist_title: String = ""
var _twists := Twists.new()     ## synced from snapshots, for drawing
var _parry_miss_played: bool = false
var _sig_was_ready: bool = true
var _spin_at: Dictionary = {}  ## fighter id -> clock time (s) its spin started, for the pose
const LOTUS_SPIN_TIME := 0.7  ## seconds a fighter flung by the Lotus Dance spins round (look only)
var _last_state: Dictionary = {}  ## fighter id -> the state it was last drawn in (for the Dodge sound)
var _recovery_seen: Dictionary = {}  ## fighter id -> its recovery_time last drawn (a Recovery starting)
var _victory_id: int = -1  ## the Round's winner while its victory dance plays, else -1
var _victory_at: float = 0.0  ## clock time (s) the dance started
## Clock time (s) of the last Boss banner (its arena crumbling, the boar's
## Rage), shown a while: [title, glyph].
var _boss_floor_at: float = -99.0
var _boss_banner: Array = ["", ""]
const BOSS_FLOOR_BANNER := 2.5
var _victory_cue: int = 0  ## next FighterAnim.victory_cues entry to fire
var _cam_blend: float = 0.0  ## 0 the arena camera, 1 framing the winner
var _cam_focus: Vector3 = Vector3.ZERO
var _victory_shots: int = 0  ## --screenshot: frames saved of the current dance
var _gallery: Dictionary = {}  ## --anim-gallery: the debug still scene (see _start_gallery)
var _review: ModelReview = null  ## --model-review: the modeler's review stills (see ModelReview)
var _anim_dt: float = 0.0  ## seconds of animation the fighter being posed moves on this frame (0 in hit-stop)
var _anim_still: bool = false  ## pose without any smoothing (the gallery's stills)
var _gallery_jobs: Array = []  ## --anim-gallery: [kind, animal] sheets still to make after this one
var _gallery_near: float = 99.0  ## --anim-gallery: how far the pretend nearest opponent is (FighterMotion.near)
var _own_prev: Vector3 = Vector3.ZERO  ## the own fighter's predicted position before the last physics tick
var _own_err: Vector3 = Vector3.ZERO  ## a server correction of the own fighter, eased away rather than snapped
var _course_camera_x := INF
## A winding Golf-Fu hole: where the camera follows along the path (x, z), eased.
var _course_camera := Vector2.INF
## Winding Golf-Fu holes: each fighter's drawn ground height, eased where it
## jumps (flying across the void from one leg to another), else exact.
var _drawn_lift: Dictionary = {}
var _gong_cam_look := Vector3.INF  ## Gongball camera: where it looks, eased
var _gong_cam_distance := GONG_CAM_FAR
var _own_pos: Vector3 = Vector3.ZERO
var _match_time: float = 0.0
## The --screenshot clock (_match_time) counts at most this much of one frame (s).
const SHOT_CLOCK_MAX_DT := 0.1
var _shots_taken: int = 0
## --screenshot: frames saved of awakened props (leapingtiger_wake_N.png), and when the next is due.
var _wake_shots: int = 0
var _wake_shot_at: float = -1.0
## How far (m) the drawn stage lurches with each Earthquake jolt (look only).
const QUAKE_LURCH := 0.3
## And how far it trembles on top of that, every frame, while the ground shakes.
const QUAKE_TREMBLE := 0.06
## --screenshot: shots this many seconds into each Twist (its Telegraph, mid-run, the pops).
const TWIST_SHOT_TIMES: Array[float] = [0.6, 1.9, 3.4]
const BAO_SHOTS_MAX := 40
var _bao_shots_queued: int = 0
var _twist_shot_from: float = -1.0
var _twist_shots: int = 0
## Boss Rush screenshots (--screenshot): [match time due, file tag], taken a
## moment after the boar winds up, crashes, is defeated or wins.
var _boss_shots: Array = []
var _boss_shot_tags: Dictionary = {}
var _cut_shots: Array[float] = []  ## --screenshot: _match_time of each Flash Cut frame still to save
var _cut_shots_taken: int = 0
var _dribble_shots: Array[float] = []  ## --screenshot: _match_time of each held-dribble frame still to save
var _dribble_shots_taken: int = 0
var _burst_taken: int = 0  ## --shot-burst: frames saved so far
var _burst_next: float = -1.0  ## --shot-burst: _match_time of the next frame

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
## Boss Rush (ADR 0014): the Boss drawn from the snapshot's "boss", while there is one.
var _boss_view: BossView = null
var _boss_hud: BossHud
## The Giant AI's opening speech, a terminal on the HUD during its countdown.
var _ai_speech: AiSpeech
## Boss Rush's ladder: the between-rungs screen (ADR 0021).
var _ladder_screen: LadderScreen
var _ai_taunt: AiTaunt  ## the Giant AI's Taunts, typed on the HUD
var _octo_taunt: OctopusTaunt  ## the Giant Octopus's Taunts, written on a scorecard
var _nian_lao: NianLaoLines  ## LAO-9000's lines during the Marionette Nian's fight
var _octo_prompt: OctopusPrompt  ## its lesson swing's "CLASH IT!"
## Seconds of slow motion left (a Club clash), and how slow.
var _slowmo: float = 0.0
const CLASH_SLOWMO := 0.45
const CLASH_SLOWMO_SCALE := 0.35
## Boss Rush: the Boss picker in the Room, shown in Boss Rush: the ladder
## first, then each Boss of Rules.BOSS_ORDER alone, for practice.
var _boss_picker: OptionButton
## Boss Rush's ladder: the rung to start the run at, shown for the ladder.
var _rung_picker: OptionButton
## Golf-Fu: the full course or one hole alone (item 0: the course, then
## Rules.GOLF_FU_COURSES in order).
var _hole_picker: OptionButton
## Boss Rush: where the camera frames the fight (centre on the floor, and how
## far out, 1 = the usual arena camera), eased.
var _boss_cam_at := Vector3.ZERO
var _boss_cam_zoom := 1.4
var _views: Dictionary = {}  ## id -> Node3D
var _fx: Fx
var _bao_fx: BaoFx  ## the Hot Bao Twist's bun, steam, ring, POMF and dizzy stars, and its sounds
var _sig_fx: SigFx  ## each Signature's look: glyph, Shockwave, dust, ink, trails
var _cut_fx: FlashCutFx  ## the Flash Cut's look: afterimages, ink slash, sliced flashes
var _hair_clone := HairCloneFx.new()  ## the Monkey's Hair Clone: decoys, and hiding it from opponents
var _fishing_line: FishingLineFx  ## the Bear's Catch of the Day: its line and float
var _puddle_fx: PuddleFx  ## the Elephant's Monsoon Trumpet: rain puddles ("pd")
var _sfx: Sfx
var _music: MusicPlayer

# UI
var _flow: MatchFlow  ## hosting, joining, leaving and rematch votes
var _screen: String = ""
var _title: TitleScreen
var _main_menu: MainMenu
var _credits: CreditsScreen
var _rematch: RematchPanel
var _pause: PauseMenu
var _settings_menu: SettingsMenu
var _settings_from_pause := false  ## the Settings were opened from the match menu
var _sun: DirectionalLight3D
var _rematches_voted: int = 0  ## --bot-rematch N: rematches this bot has voted for
var _lobby: Control
var _lobby_title: Label
var _lobby_seal: Ornament  ## the seal before the Room's title
var _lobby_rule: Ornament  ## the line under it: share the code, or Training's own
var _host_address: HostAddress  ## in its place where this game hosts the Room: what friends type to join
var _lobby_players: Label
var _roster: RoomRoster  ## the clickable "In the room" list (team switching)
var _add_bot_button: Button
var _remove_bot_button: Button
var _dummy_button: Button  ## a training Room: what the dummy does (Rules.DUMMY_MODES), click to change
var _menu_page := "play"  ## the main menu's page to go back to on leaving the Room
var _mode_picker: OptionButton
var _stock_picker: OptionButton
var _fighter_select: FighterSelect
var _own_beam_frame := -10  ## last frame the local player's Horn Beam set the beam loop's level
var _arena_select: ArenaPicker
var _start_button: FitButton
var _leave_button: Button
var _help: RichTextLabel  ## the controls along the foot of the HUD (Training, the tutorial and the match menu only)
var _prompt_revision: int = -1  ## InputPrompts.revision the HUD's button names were last written for
var _prompt_gongball := false  ## and whether for Gongball (its dribble button)
var _stale_held: Dictionary = {}  ## action -> true: held since a menu was open, ignored until let go
var _start_pulse: Tween
var _tour_active := false
var _tour_index := 0
var _tour_time := 0.0
var _tour_start_sent := false
var _tour_label: Label
var _tutorial: TutorialGuide
var _tutorial_pending := false
var _tutorial_from := ""  ## --tutorial LESSON: the lesson it opens on ("": the first)
var _tutorial_dialogue: TutorialDialogue
var _hud: Control
var _hud_rows: HBoxContainer  ## one BalanceGauge per player
var _plaque: HudPlaque
var _banner: RoundBanner
var _text_shots: Dictionary = {}  ## --text-shots: the banners and Rounds already saved
var _charge_bar: ProgressBar
var _projectile_mark: ColorRect
var _projectile_fx: ChargeProjectileFx
var _course_score: Label
## Golf-Fu over the course: the off-screen ball arrow, the hole map, the "your
## ball went HERE" moment (BallMovedFx, in the hole's view) and what finds the
## moves (docs/golf-fu-course.md, Engine changes item 8).
var _ball_arrow: GolfFuBallArrow
var _hole_map: GolfFuHoleMap
var _ball_watch := GolfFuBallWatch.new()
var _ball_moved: BallMovedFx
## Golf-Fu's camera: how far back it stands (1: CAMERA_POS), eased toward
## framing the own ball or the flyover's wider view.
var _cam_pull := 1.0
var _sig_icon: SignatureCooldown
var _cut_hint: Label  ## "Space: Flash Cut" over the charge bar once the charge is full
var _flash_rect: ColorRect
var _edge_flash: EdgeFlash
var _parry_cue: ParryCue
var _hajime_cue: HajimeCue
var _twist_cue: TwistCue
var _mist: MistReveal  ## the Round-start mist torn off the Arena
var _ink_backdrop: InkBackdrop  ## the ink-wash valley behind the menu and Room
var _twists_check: WackoToggle  ## Wacko mode: Twists on or off
var _mayhem_button: Button  ## Mayhem mode (shown with Wacko mode on): every Twist in turn
var _balance_bars: Dictionary = {}  ## id -> BalanceGauge
var _director: TrailerDirector = null  ## --trailer-shot: a staged shot for the trailer, no server
var _cam_fov: float = 50.0  ## the camera's field of view before kicks (a trailer shot sets its own)


func _ready() -> void:
	is_bot = opts.has("bot")
	Net.debug = opts.has("net-debug")
	# --settings PATH: keep the settings there instead of user://settings.cfg (tests, screenshots).
	if opts.has("settings"):
		GameSettings.path_override = String(opts["settings"])
	GameSettings.keep_window = opts.has("window-size")
	_golf_hud_demo = opts.has("golf-hud-demo") and OS.is_debug_build()
	_golf_hud_test = opts.has("golf-hud-test") and OS.is_debug_build()
	MenuKit.ensure_actions()
	GameSettings.current().bindings.apply_to_input_map()  # the player's own match menu button
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	# --window-size WxH: a plain window of that size, for checking layouts (debugging).
	if opts.has("window-size"):
		var wh := String(opts["window-size"]).split("x")
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	_brain.cut_keen = float(opts.get("bot-cut-keen", "1"))  ## --bot-cut-keen N: how keen a --bot is on Flash Cuts (playtests)
	_rng.randomize()
	_build_world()
	_fx = Fx.new()
	_fx.name = "Fx"
	_world.add_child(_fx)
	_bao_fx = BaoFx.new()
	_bao_fx.name = "BaoFx"
	_world.add_child(_bao_fx)
	_sig_fx = SigFx.new()
	_sig_fx.name = "SigFx"
	_world.add_child(_sig_fx)
	_projectile_fx = ChargeProjectileFx.new()
	_world.add_child(_projectile_fx)
	_hair_clone.setup(_make_view, _pose)
	_fishing_line = FishingLineFx.new()
	_fishing_line.name = "FishingLineFx"
	_world.add_child(_fishing_line)
	_puddle_fx = PuddleFx.new()
	_puddle_fx.name = "PuddleFx"
	_world.add_child(_puddle_fx)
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
	_music = MusicPlayer.new()
	_music.name = "MusicPlayer"
	add_child(_music)
	# A method, not a lambda: a lambda kept in a static var outlives the scene and
	# aborts the process at quit (see MenuKit.sound).
	MenuKit.sound = _sfx.play
	var settings := GameSettings.current()
	settings.apply_all()
	settings.changed.connect(_on_setting_changed)
	_on_setting_changed("video/quality")
	# --perf-log PATH: frame times per screen, written on quit (debugging, tools/bench).
	if opts.has("perf-log"):
		var probe := PerfProbe.new()
		probe.path = String(opts["perf-log"])
		probe.quit_after = float(opts.get("perf-quit", -1.0))
		probe.screen_of = func() -> String: return _screen
		add_child(probe)
		if opts.has("perf-no-vsync"):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_flow = MatchFlow.new()
	_flow.name = "MatchFlow"
	add_child(_flow)
	if opts.has("port"):
		_flow.port_override = int(opts["port"])
	if opts.has("local-port"):
		_flow.local_port = int(opts["local-port"])  ## --local-port P: the port a quick match hosts on
	_build_ui()
	if WindowShortcut.wanted(is_bot):
		add_child(WindowShortcut.new())  # after the UI, so it hears a key first
	_flow.status_changed.connect(_main_menu.set_status)
	_flow.failed.connect(_on_flow_failed)
	_flow.disconnected.connect(_on_server_disconnected)
	Net.room_state_received.connect(_on_room_state)
	Net.error_received.connect(_on_error)
	if opts.has("trailer-shot") or opts.has("trailer-card"):
		_show("menu")
		_start_trailer()
		return
	if opts.has("model-review"):
		_review = ModelReview.new(self)
		_review.run()
		return
	if opts.has("anim-gallery"):
		_show("menu")
		_start_gallery()
		return
	if opts.has("select-gallery"):
		_show("menu")
		_select_gallery()
		return
	if opts.has("connect"):
		_flow.address = String(opts["connect"])
		_main_menu.set_address(_flow.address)
	var player_name := String(opts["name"]) if opts.has("name") else settings.player_name()
	_main_menu.set_player_name(player_name if player_name != "" else "Player%d" % _rng.randi_range(10, 99))
	_main_menu.set_bot_level(settings.bot_level())
	if is_bot:
		_show("menu")
		# --connect-delay S: stay on the menu a while first (debugging: to see or screenshot it).
		if opts.has("connect-delay"):
			await get_tree().create_timer(float(opts["connect-delay"])).timeout
		if opts.has("host"):
			_host_match(_main_menu.player_name(), "")
		elif opts.has("join-host"):
			_join_match(_main_menu.player_name(), _flow.address, "")
		elif opts.has("join"):
			_join_match(_main_menu.player_name(), _flow.address, String(opts["join"]))
		elif opts.has("training"):
			_training(_main_menu.player_name(), String(opts["training"]))
		else:
			_create_room(_main_menu.player_name(), _flow.address)  # --create: a new Room on a dedicated server
		return
	# --connect HOST: straight to the Play menu; --menu-screenshot: to the main menu.
	if opts.has("connect"):
		_show("menu")
		_main_menu.show_page("play")
	elif opts.has("menu-screenshot"):
		_show("menu")
	else:
		_show("title")
	# --menu-screenshot <dir>: save the main menu a few moments in (debugging).
	if opts.has("menu-screenshot"):
		for at: float in [0.4, 1.8, 5.0]:
			get_tree().create_timer(at).timeout.connect(_save_shot.bind("leapingtiger_menu_%dms" % int(at * 1000.0),
				String(opts["menu-screenshot"])))
	if opts.has("signature-tour"):
		_title.skip()
		_show("menu")
		_tour_active = true
		_tour_index = 0
		opts["animal"] = ANIMAL_NAMES[0]
		_training(_main_menu.player_name(), "still")
	# --quick-match N: straight into a quick match against N bots (debugging);
	# --bot-level L: at level L (Rules.BOT_LEVEL_NAMES; else the remembered one).
	if opts.has("quick-match"):
		_title.skip()
		_show("menu")
		_quick_match(_main_menu.player_name(), int(opts["quick-match"]), _opt_bot_level(), false)
	# --training MODE: straight into Training against a dummy doing MODE, started at once (debugging).
	if opts.has("training"):
		_title.skip()
		_show("menu")
		_training(_main_menu.player_name(), String(opts["training"]))
	# --tutorial [LESSON]: straight into the Tutorial, at LESSON (a TutorialGuide.Lesson
	# name, such as projectile) if given (debugging).
	if opts.has("tutorial"):
		_title.skip()
		_show("menu")
		_start_tutorial(_main_menu.player_name(), "" if opts["tutorial"] is bool else String(opts["tutorial"]))
	# --ui-tour <dir>: walk every menu screen and save each (debugging, docs).
	if opts.has("ui-tour"):
		_ui_tour(String(opts["ui-tour"]))


# --- Connection ------------------------------------------------------------

func _match_opts(player_name: String, address: String = "") -> Dictionary:
	_remember_name(player_name)
	return {"name": player_name, "animal": String(opts.get("animal", Rules.DEFAULT_ANIMAL)), "address": address}


## A name typed on the Play page becomes the default next time.
func _remember_name(player_name: String) -> void:
	if is_bot or player_name.strip_edges() == "":
		return
	var settings := GameSettings.current()
	if settings.player_name() != player_name.strip_edges():
		settings.set_value("gameplay/player_name", player_name)


## Hosts a Room in this game (the address the menu passes is not needed:
## friends join this machine's address).
func _host_match(player_name: String, _address: String) -> void:
	_menu_page = "play"
	_flow.host_match(_match_opts(player_name))


## A new Room on the dedicated server at address (--bot --create).
func _create_room(player_name: String, address: String) -> void:
	_flow.create_room(_match_opts(player_name, address))


func _join_match(player_name: String, address: String, code: String) -> void:
	_menu_page = "play"
	var err := _flow.join_match(code, _match_opts(player_name, address))
	if err != "":
		_main_menu.set_status(err)


## A quick match against `bots` bots at `level`; one picked on the menu
## becomes the default next time (remember), one from the command line does not.
func _quick_match(player_name: String, bots: int, level: String, remember := true) -> void:
	_menu_page = "play"
	var o := _match_opts(player_name)
	o["bots"] = bots
	o["level"] = level
	if remember and not is_bot and Rules.BOT_LEVEL_NAMES.has(level):
		GameSettings.current().set_value("gameplay/bot_level", level)
	_flow.quick_match(o)


## --bot-level L: the level for the bots of --quick-match and --add-bots; without
## it (or with an unknown one), the menu's.
func _opt_bot_level() -> String:
	var level := String(opts.get("bot-level", ""))
	return level if Rules.BOT_LEVEL_NAMES.has(level) else _main_menu.bot_level()


## Training (ADR 0012): a Room in this game with a dummy doing `dummy`.
func _training(player_name: String, dummy: String) -> void:
	_menu_page = "training"
	var o := _match_opts(player_name)
	o["dummy"] = dummy
	_flow.training(o)


func _start_tutorial(player_name: String, from_lesson := "") -> void:
	_menu_page = "tutorial"
	_tutorial_pending = true
	_tutorial_from = from_lesson
	var o := _match_opts(player_name)
	o["animal"] = Rules.TUTORIAL_ANIMAL
	o["dummy"] = "still"
	_flow.training(o)


func _on_flow_failed(text: String) -> void:
	_tutorial_pending = false
	_main_menu.set_status(text)
	_bot_exit(1, "connection failed")


func _on_server_disconnected() -> void:
	_leave_to_menu("Lost connection to the server.")
	_bot_exit(1, "server disconnected")


func _on_error(text: String) -> void:
	if room.is_empty():
		_flow.leave()
		_show("menu")
	_main_menu.set_status(text)
	print("[client] server says: %s" % text)


## Leaves the Room (and its server) and goes back to the Play page.
func _leave_to_menu(message: String) -> void:
	_flow.leave()
	_tutorial_pending = false
	_tour_active = false
	room = {}
	_exit_match()
	_pause.close()
	_settings_menu.close()
	_show("menu")
	_main_menu.show_page(_menu_page)
	_main_menu.set_status(message)


# --- Room ------------------------------------------------------------------

func _on_room_state(data: Dictionary) -> void:
	my_id = Net.my_id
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
		if bool(data.get("ended_early", false)):
			_show("lobby")  # someone took the Room back to fighter select (match menu)
		else:
			_rematch.reset()
			_show("rematch")
		# --bot-rematch N: a bot votes for up to N rematches (tests the vote).
		if is_bot and _rematches_voted < int(opts.get("bot-rematch", 0)):
			_rematches_voted += 1
			get_tree().create_timer(3.0).timeout.connect(func() -> void: _flow.vote_rematch(true))
		# --shot-rematch <dir>: save the Rematch screen a moment in (debugging).
		if opts.has("shot-rematch"):
			get_tree().create_timer(1.2).timeout.connect(_save_shot.bind("leapingtiger_rematch_%d" % _rematches_voted,
				String(opts["shot-rematch"])))
	if _screen != "rematch":
		_show("lobby")
	_refresh_lobby()
	if _screen == "rematch":
		_rematch.show_room(room, my_id, _chip_colors())
	if _tour_active and _training_on() and (room["players"] as Array).size() >= Rules.MIN_PLAYERS:
		var chosen := String(_player(my_id).get("animal", ""))
		if chosen != ANIMAL_NAMES[_tour_index]:
			Net.set_animal(ANIMAL_NAMES[_tour_index])
		elif not _tour_start_sent:
			_tour_start_sent = true
			Net.start_match()
	if _tutorial_pending and _training_on() and (room["players"] as Array).size() >= Rules.MIN_PLAYERS:
		_tutorial_pending = false
		_tutorial = TutorialGuide.new()
		_tutorial.dummy_mode_requested.connect(func(mode: String) -> void: Net.set_dummy(mode))
		if _tutorial_from != "":
			_tutorial.jump_to(_tutorial_from)
		Net.start_match()
	if opts.has("training") and _training_on() and not _bot_started and not opts.has("lobby-screenshot") \
			and (room["players"] as Array).size() >= Rules.MIN_PLAYERS:
		_bot_started = true
		Net.start_match()
	if is_bot and (opts.has("create") or opts.has("host")) and not _bot_started:
		if (room["players"] as Array).size() >= int(opts.get("wait", 2)):
			_bot_started = true
			if opts.has("arena"):
				Net.set_arena(String(opts["arena"]))
			# --start-delay S: linger in the Room first (debugging: to see or screenshot it).
			if opts.has("start-delay"):
				await get_tree().create_timer(float(opts["start-delay"])).timeout
			Net.start_match()


func _refresh_lobby() -> void:
	var training := _training_on()
	_lobby_title.text = "Training" if training else "Room  %s" % room["code"]
	_lobby_seal.glyph = "练" if training else "房"
	_lobby_rule.caption = "Pick your fighter, and what Master Bao should do" if training \
		else (ROOM_RULE_JOINED if not _player(1).is_empty() else ROOM_RULE)  # 1: the hosting player
	var hosting := Net.is_host() and not training
	_host_address.visible = hosting
	_lobby_rule.visible = not hosting
	if hosting:
		_host_address.set_addresses(HostAddress.addresses(IP.get_local_interfaces(), Net.hosted_port), Net.hosted_port)
	_lobby_seal.queue_redraw()
	_lobby_rule.queue_redraw()
	var lines: Array[String] = []
	for p in room["players"]:
		var you := "  (you)" if int(p["id"]) == my_id else ""
		lines.append("•  %s — %s%s" % [p["name"], Rules.title_of(String(p["animal"])), you])
	_lobby_players.text = "\n".join(lines)
	# The level pill only where bots play by it: not Training, Boss Rush, Golf-Fu or Gongball.
	var levels_count := not training and not String(room.get("mode", "")) in [Rules.MODE_BOSS_RUSH, Rules.MODE_GOLF_FU,
		Rules.MODE_GONG_GOLF]
	_roster.set_players(room["players"], my_id, _teams_on(), _chip_colors(), _may_set_bot_levels(), levels_count)
	_refresh_room_buttons()
	_arena_select.set_choice(String(room.get("arena", Rules.RANDOM_ARENA)))
	_twists_check.set_pressed_no_signal(bool(room.get("twists", Rules.TWISTS_DEFAULT_ON)))
	_mayhem_button.set_pressed_no_signal(bool(room.get("mayhem", false)))
	_mayhem_label(_mayhem_button.button_pressed)
	_mayhem_button.visible = _twists_check.visible and _twists_check.button_pressed
	var mine := _player(my_id)
	var picks := {}
	for p in room["players"]:
		var a := String(p["animal"])
		var list: Array = picks.get(a, [])
		list.append(_color_of(int(p["id"])))
		picks[a] = list
	_fighter_select.set_picks(String(mine.get("animal", "")), picks, _color_of(my_id))
	# --lobby-screenshot <dir>: save the Room screen once, 4 s in (debugging).
	if opts.has("lobby-screenshot") and not has_meta("lobby_shot"):
		set_meta("lobby_shot", true)
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			var path := "%s/leapingtiger_room.png" % String(opts["lobby-screenshot"])
			get_viewport().get_texture().get_image().save_png(path)
			print("[client] screenshot saved to %s" % path))
	var count := (room["players"] as Array).size()
	var course := String(room.get("mode", "")) in [Rules.MODE_GOLF_FU, Rules.MODE_BOSS_RUSH]  # one may play alone
	var ready := count >= (1 if course else Rules.MIN_PLAYERS) and _teams_ready()
	_start_button.disabled = not ready
	_start_button.words = start_words(training, ready, count)
	_set_start_pulse(ready)


## What the Room's Start button says (it is off until `ready`).
static func start_words(training: bool, ready: bool, count: int) -> String:
	if ready:
		return "Train ▶" if training else "Start match ▶"
	return "Both teams need a fighter" if count >= Rules.MIN_PLAYERS else "Waiting for players…"


## Whether this player may change the bots' levels (Room.set_bot_level): the
## player whose game hosts the Room, or anyone in a dedicated server's Room.
func _may_set_bot_levels() -> bool:
	var host := int(room.get("host", 0))
	return host == 0 or host == my_id


func _chip_colors() -> Dictionary:
	var chip_colors := {}
	for p in room.get("players", []):
		chip_colors[int(p["id"])] = _color_of(int(p["id"]))
	return chip_colors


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
	var totals: Dictionary = room.get("course_scores", {})
	for p in room.get("players", []):
		var id := int(p["id"])
		parts.append("%s %d%s" % [p["name"], totals.get(id, p["wins"]), " holes" if totals.has(id) else ""])
	return ", ".join(parts)


# --- Match -----------------------------------------------------------------

func _enter_match() -> void:
	in_match = true
	if _tour_active:
		_tour_time = float(opts.get("tour-seconds", 20.0))
	_match_time = 0.0
	_snaps.clear()
	latest = {}
	me = null
	_round = -1
	_end_victory()
	_cam_blend = 0.0
	_clear_views()
	_show("match")
	# --shot-pause <dir>: in the first match, open the match menu and save it (debugging).
	if opts.has("shot-pause") and not has_meta("pause_shot"):
		set_meta("pause_shot", true)
		_pause_tour(String(opts["shot-pause"]))


func _exit_match() -> void:
	_tutorial = null
	if _tutorial_dialogue != null:
		_tutorial_dialogue.visible = false
	if _tour_label != null:
		_tour_label.visible = false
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
		_projectile_fx.clear()
		_snaps.clear()
		me = null
		_ball_watch.reset()
		if is_instance_valid(_ball_moved):
			_ball_moved.stop()
		_end_victory()
		_render_tick = float(data["k"]) - INTERP_DELAY_TICKS
		# The countdown opens with a run through the bamboo, the mist torn away well before Hajime.
		if int(data["ph"]) == RoundSim.Phase.COUNTDOWN and not bool(data.get("golf", false)) and not data.has("fu"):
			_mist.play(float(data["pt"]), first_round)
			_music.duck(2.5, -5.0)  # under the run-in and the Round banner
	if int(data["ph"]) == RoundSim.Phase.COUNTDOWN and not bool(data.get("golf", false)) and not data.has("fu"):
		_mist.sync(float(data["pt"]))
	var arena_id := String(data.get("a", Rules.DEFAULT_ARENA))
	if arena_id != _arena_id:
		_set_arena(arena_id)
	# the Arena's track (the Giant AI's own per phase), crossfading to its Sudden
	# death loop if it has one; a Boss's Rage uses the same loop.
	var boss: Array = data.get("boss", [])
	var raging := boss.size() > 17 and String(boss[0]) in ["boar", "octopus", "dragon"] and bool(boss[17])
	if boss.size() > 12 and String(boss[0]) == "nian":
		raging = bool(boss[12])  # the Marionette Nian's Rage flag sits earlier in its array
	var track := String(Rules.boss_of_arena(arena_id).get("music", arena_id))
	if not _music.has_track(track):
		track = String(Rules.boss_of_arena(arena_id).get("music_fallback", track))  # its own track not made yet
	_music.arena(_music.track_for(track, data),
		bool(data.get("sd", false)) or raging)
	_hazard.apply_array(data.get("hz", []))
	_hazard.apply_puddles(data.get("pd", PackedFloat32Array()))  # rain puddles: the own prediction slides too
	_twists.apply_array(data.get("tw", []))
	_sync_boss_view(data)
	if _boss_view != null and _boss_view.has_method("set_round_clock"):
		_boss_view.call("set_round_clock", int(data["ph"]), float(data["pt"]))  # e.g. the octopus's arrival
	latest = data
	_snaps.append(data)
	while _snaps.size() > 30:
		_snaps.pop_front()
	_reconcile(data)
	for ev in data["ev"]:
		if _arena_view != null:
			_arena_view.on_event(ev)
		if _boss_view != null:
			_boss_view.on_event(ev)
		if _tutorial != null:
			_tutorial.event(ev, my_id)
		if _nian_lao != null:
			_nian_lao.on_event(ev, data)
		if _hazard is GolfFu:
			_ball_watch.on_event(ev)
		_on_event(ev, data)
		if opts.has("screenshot") and latest.has("boss"):
			_queue_boss_shot(String(ev["t"]))
			if String(ev["t"]) == "ai_shutdown":
				_queue_boss_shot("ai_shutdown_late")
			if String(ev["t"]) == "octopus_practice" and bool(ev.get("lesson", false)):
				# The lesson swing: its prompt and timing ring as the ring turns gold.
				_boss_shots.append([_match_time + float(ev.get("w", 1.0)) - 0.12, "octopus_lesson_%d" % _boss_shot_tags.get("octopus_lesson", 0)])
				_boss_shot_tags["octopus_lesson"] = int(_boss_shot_tags.get("octopus_lesson", 0)) + 1
			if String(ev["t"]) == "nian_string_cut":
				_queue_boss_shot("nian_cut_snap")  # the whip and sparks, a moment after the snap
			if String(ev["t"]) == "octopus_ink":
				_queue_boss_shot("octopus_ink_pool")
			if String(ev["t"]) == "octopus_stunned":
				_queue_boss_shot("octopus_tongue")
			if String(ev["t"]) == "boss_hit" and float(ev.get("dmg", 0.0)) >= 5.0:
				_queue_boss_shot("boss_hit_full" if bool(ev.get("stun", false)) else "boss_hit_hard")
			if String(ev["t"]) == "boss_floor" and _arena_id == "puppet_stage":
				_queue_boss_shot("puppet_rim_crack")  # the Puppet Stage's boards cracking away
			if String(ev["t"]) == "ai_telegraph" and int(ev.get("p", 0)) in [AiBoss.Pattern.UNDO, AiBoss.Pattern.ADS]:
				_queue_boss_shot("ai_big_%d" % int(ev["p"]))
			if String(ev["t"]) in ["ai_sweep", "ai_fire"] and int(ev.get("p", 0)) in [AiBoss.Pattern.WALL, AiBoss.Pattern.LOCK,
					AiBoss.Pattern.LOAD]:
				_queue_boss_shot("ai_big_%d" % int(ev["p"]))
		if String(ev["t"]) == "prop_wake" and opts.has("screenshot") and _wake_shot_at < 0.0 and _wake_shots < 6:
			_wake_shot_at = _match_time + 0.35  # a moment after an awakened prop starts its effect
	if _hazard is GolfFu:
		_golf_fu_moves(_hazard as GolfFu)


## Effects and sounds for one event of the round (RoundSim.events).
## The Boss in a snapshot ("" if none).
static func _boss_kind(data: Dictionary) -> String:
	var b: Array = data.get("boss", [])
	return String(b[0]) if b.size() > 0 else ""


func _on_event(ev: Dictionary, data: Dictionary) -> void:
	var mine := int(ev.get("id", ev.get("by", -1))) == my_id
	if not is_bot and _director == null:
		GamepadInput.rumble_event(ev, my_id)  # hits, Parries, Smashes and the own Ring-out
	match String(ev["t"]):
		"projectile_cast", "projectile_impact":
			_projectile_effect(ev, String(ev["t"]) == "projectile_cast")
		"projectile_parry":
			_parry_fx(Vector3(float(ev["x"]), 0.9, float(ev["z"])), mine)
		"note_start":
			_sig_fx.music_note_start(int(ev["id"]), Vector3(float(ev["x"]), 0.0, float(ev["z"])), Vector2(float(ev["fx"]), float(ev["fz"])))
		"note_stop":
			_sig_fx.music_note_stop(int(ev["id"]))
		"ai_taunt":
			_ai_taunt.say(String(ev["m"]), int(ev["n"]), String(ev.get("a", "")), int(ev.get("pool", 0)))
		"octopus_taunt":
			_octo_taunt.say(String(ev["m"]), int(ev["n"]), "", 0)
		"octopus_clash":
			# Clash juice: a beat of hit-stop, then slow motion, a white flash
			# and a hard shake (the monocle pops off in OctopusBossView).
			var big := bool(ev.get("big", true))
			_hitstop = maxf(_hitstop, 0.12 if big else 0.07)
			_slowmo = maxf(_slowmo, CLASH_SLOWMO if big else CLASH_SLOWMO * 0.5)
			_flash = maxf(_flash, 1.0 if big else 0.6)
			_shake = maxf(_shake, 0.5 if big else 0.3)
		"octopus_barrel_smash":
			_hitstop = maxf(_hitstop, 0.08)
			_flash = maxf(_flash, 0.5)
		"octopus_back_nine":
			_boss_floor_at = LookTime.now()
			_boss_banner = ["THE BACK NINE", "九"]
			_music.duck(3.0, -4.0)  # its stinger plays over the music (docs/audio.md)
		"fight":
			# The gong and the referee's "Hajime!" (begin).
			_sfx.play("round_hajime" if _sfx.has("round_hajime") else "round_start")
			_hajime_cue.play()
			_music.duck(1.2)
		"sudden_death":
			_sfx.play("sudden_death")
			_music.duck(2.5)
		"boss_floor":
			# A Boss's arena crumbles at the rim: warned, then it shrinks.
			var raged_just_now := String(_boss_banner[1]) == "怒" and LookTime.now() - _boss_floor_at < BOSS_FLOOR_BANNER
			if not raged_just_now:  # the Rage's banner stays up
				_boss_floor_at = LookTime.now()
				_boss_banner = ["rm -rf ./floor", "删"] if _boss_kind(data) == "ai" \
					else (["PLANKS BREAK AWAY", "崩"] if _boss_kind(data) == "octopus"
						else (["THE CLOUDS THIN AWAY", "崩"] if _boss_kind(data) == "dragon"
						else (["BOARDS DROP AWAY", "崩"] if _boss_kind(data) == "nian" else ["THE RIM CRUMBLES", "崩"])))
			_sfx.play("sudden_death")
			_shake = maxf(_shake, 0.35)
		"boar_rage":
			_boss_floor_at = LookTime.now()
			_boss_banner = ["OLD BRISTLE IS ENRAGED", "怒"]
		"octopus_rage":
			_boss_floor_at = LookTime.now()
			_boss_banner = ["MASTER EIGHT-IRON IS OUTRAGED", "怒"]
		"nian_rage":
			_boss_floor_at = LookTime.now()
			_boss_banner = ["ITS STRINGS ARE YANKED HARDER", "怒"]
		"nian_eye":
			# LAO-9000 looks down through the clouds and types its line.
			var line := int(ev.get("n", -1))
			if line >= 0 and line < Rules.NIAN_EYE_LINES.size():
				_ai_taunt.say_line(Rules.NIAN_EYE_LINES[line], "nian_eye_line_%d" % (line + 1))
		"dragon_rage":
			_boss_floor_at = LookTime.now()
			_boss_banner = ["LADY LUNG IS NOT AMUSED", "怒"]
		"boar_hit", "ai_shot_hit", "ai_sweep_hit", "boar_ring_hit", "boar_mud_hit", "octopus_hit", "dragon_hit", "nian_hit":
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["id"]), data)
		"win":
			_sfx.play("match_win" if int(data["mw"]) != RoundSim.NO_WINNER else "round_win")
			_start_victory(int(ev["id"]))
			if int(data["mw"]) != RoundSim.NO_WINNER:
				_music.victory()  # the fanfare, after the stinger and the winner's jingle
			else:
				_music.duck(3.0)
		"draw":
			_sfx.play("draw")
			_music.duck(1.5)
		"boss_win":
			# Boss Rush lost: the team's Stocks are spent.
			_sfx.play("draw")
			_music.duck(3.0)
		"front_runner":
			# Golf-Fu's Front-runner lantern lights (a festival drum BONG) or
			# blows out (a soft wind-chime).
			_sfx.play("golf_fu_front_runner_on" if bool(ev["on"]) else "golf_fu_front_runner_off", -4.0)
			if opts.has("screenshot") and bool(ev["on"]):
				_queue_boss_shot("front_runner")
		"ringout":
			_sfx.play("ring_out", -6.0)
			_sfx.play("%s_ring_out" % _animal_of(int(ev["id"])), -2.0)
			# Knocked off by a really strong hit: the splat gag, as for a Smash.
			if _launch_speed(int(ev["id"]), data) >= SplatCue.RINGOUT_SPEED:
				_splat_fx(int(ev["id"]), data)
		"swing":
			if bool(ev.get("spin", false)):
				_sfx.play("swing_release", 2.0, 0.8)
				_start_spin(int(ev["id"]), Vector3(float(ev["x"]), 0.0, float(ev["z"])))
			else:
				_sfx.play("swing_release", linear_to_db(lerpf(0.5, 1.0, float(ev["c"]))), _rng.randf_range(0.95, 1.05))
		"combo":
			_combo_fx(ev)
		"hit" when bool(ev.get("beam", false)):
			# A Horn Beam pulse (ten a second): a light touch, not a full hit each time;
			# the beam's own loop carries the sound. A Smash still gets its gag.
			_shake = maxf(_shake, 0.06)
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["to"]), data)
		"hit":
			var c := float(ev["c"])
			var combo_n := int(ev.get("combo", 0))
			if combo_n > 0:
				_combo_hit_fx(ev)  # a Combo hit: lighter body, its own sparks and the count
			else:
				_shake = maxf(_shake, 0.15 + 0.35 * c)
				if c >= Rules.FULL_CHARGE:
					_sfx.play("hit_full")
				else:
					_sfx.play("hit_%d" % _rng.randi_range(1, 3), 0.0, _rng.randf_range(0.95, 1.05))
			if bool(ev.get("armor", false)):
				pass  # it took the hit on its Armor: no knockback whoosh
			elif combo_n == 0 or bool(ev.get("fin", false)):
				_sfx.play("knockback", -6.0)
			if bool(ev.get("cut", false)):
				_flash_cut_hit(ev)
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["to"]), data)
			# The tonal layer: the attacker's next note up the scale (not for a Twist's hits).
			if bool(ev.get("sig", false)):
				var victim_view: Node3D = _views.get(int(ev["to"]))
				var attacker_view: Node3D = _views.get(int(ev["by"]))
				if victim_view != null:
					var facing := Vector2(0, -1)
					if attacker_view != null:
						var d := victim_view.position - attacker_view.position
						facing = Vector2(d.x, d.z).normalized()
					_sig_fx.contact(_animal_of(int(ev["by"])), victim_view.position, facing)
			if not bool(ev.get("twist", false)):
				_sfx.play_hit_note(int(ev["by"]), _round, int(data["k"]),
					c >= Rules.FULL_CHARGE or bool(ev.get("sig", false)) or bool(ev.get("fin", false)))
		"flash_cut_clash":
			var clash_at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
			_cut_fx.burst(clash_at)
			_fx.sparks(clash_at + Vector3.UP, UiStyle.GOLD_LIGHT, 30, 7.0)
			_sfx.play("parry", 0.0)
			_shake = maxf(_shake, 0.45)
			_hitstop = maxf(_hitstop, 0.06)
		"flash_cut_burst":
			_cut_fx.burst(Vector3(float(ev["x"]), 0.0, float(ev["z"])))
			_sfx.play("slice", -3.0, 0.8)
			_shake = maxf(_shake, 0.25)
		"parry":
			_parry_fx(Vector3(float(ev.get("x", 0.0)), 1.0, float(ev.get("z", 0.0))),
				int(ev.get("by", -1)) == my_id or int(ev.get("to", -1)) == my_id)
			if bool(ev.get("smash", false)):
				_smash_fx(int(ev["to"]), data)
		"prop_parry":
			_parry_fx(Vector3(float(ev["x"]), 1.0, float(ev["z"])), mine)
		"sig":
			# Each animal's own call and move sound, else the generic cue.
			var own := "%s_signature" % _animal_of(int(ev["id"]))
			_sfx.play(own if _sfx.has(own) else "signature", 0.0 if mine else -5.0)
			if String(ev.get("k", "")) == "beam":
				# Horn Beam: the horn charging as she rears (the cue is built for a longer
				# rear-up than her windup, so it starts a little way in and ends as the beam fires).
				var cue_len := float(Rules.signature(_animal_of(int(ev["id"]))).get("windup", 0.45))
				_sfx.play("unicorn_beam_charge", 0.0 if mine else -5.0, 1.0, maxf(0.0, BEAM_CHARGE_CUE - cue_len))
			_signature_start_fx(ev)
		"sig_fx":
			_signature_fx(ev)
		"clone_pop":
			# A Hair Clone's decoy popped in a puff of smoke.
			_hair_clone.pop(int(ev["id"]))
			_juice(_sig_fx.clone_puff(Vector3(float(ev["x"]), 0.0, float(ev["z"]))))
			_sfx.play("monkey_clone_pop" if _sfx.has("monkey_clone_pop") else "impact_thud", -3.0, _rng.randf_range(0.95, 1.05))
		"cheese", "cheese_stuck":
			_cheese_event(ev)
		"lotus":
			_lotus_fx(ev, data)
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
			_sfx.play("twist_" + k if _sfx.has("twist_" + k) else ("ground_quake" if k == "quake" else "twist"))
			if opts.has("screenshot") and _twist_shots == 0:
				_twist_shot_from = _match_time
		"twist_fx":
			_twist_fx(ev)
		"respawn":
			_juice(_sig_fx.shove(Vector3(float(ev["x"]), 0.0, float(ev["z"])), 1.0))
			_sfx.play("impact_thud", -8.0, 0.9)
		"gong_goal":
			_sfx.play("round_win")
			if int(data["mw"]) != RoundSim.NO_WINNER:
				_music.victory()
			else:
				_music.duck(Rules.GONG_CELEBRATE_TIME)
		"gong_trap":
			# A soft, low catch: not the Parry's ping.
			_sfx.play("impact_thud", -3.0, 0.7)
			_sfx.play("impact_thud", -12.0, 1.25)
			_juice(_sig_fx.shove(Vector3(float(ev["x"]), 0.0, float(ev["z"])), 0.5))
		"gong_dribble":
			_sfx.play("impact_thud", -14.0, 1.4)  # a light touch: the ball taken under control
			if opts.has("screenshot") and _dribble_shots_taken + _dribble_shots.size() < 4:
				_dribble_shots.append(_match_time + 0.6)  # --screenshot: the first few held dribbles
		"gong_header":
			_sfx.play("parry", -3.0, 1.35)
			_sfx.play("impact_thud", -9.0, 1.5)
			_juice(_sig_fx.shove(Vector3(float(ev["x"]), 0.0, float(ev["z"])), 0.6))
		"gong_kickoff":
			_sfx.play("round_hajime" if _sfx.has("round_hajime") else "round_start", -3.0)  # the referee restarts play


## The Round's winner starts its victory dance and its jingle (look and sound only).
func _start_victory(id: int) -> void:
	if id == _victory_id:
		return
	_victory_id = id
	_victory_at = LookTime.now()
	_victory_cue = 0
	_victory_shots = 0
	var jingle := "victory_" + _animal_of(id)
	if _sfx.has(jingle):
		_sfx.play(jingle)
	# The winner's own cry over it, for a Fighter that has one (voice/<animal>_win).
	var cry := _animal_of(id) + ("_win_laugh" if _rng.randf() < 0.5 and _sfx.has(_animal_of(id) + "_win_laugh") else "_win")
	_sfx.play(cry, -2.0)


func _end_victory() -> void:
	_victory_id = -1
	_last_state.clear()


## Seconds into the winner's dance for fighter id, or -1 if it is not dancing.
## As the Giant AI's shutdown ends, the whole team dances (look only).
func _victory_time(id: int) -> float:
	if id != _victory_id:
		var boss: Array = latest.get("boss", [])
		if boss.size() > 6 and String(boss[0]) == "ai" and int(boss[5]) == AiBoss.Act.DEFEATED \
				and float(boss[6]) >= AI_CHEER_AT:
			return float(boss[6]) - AI_CHEER_AT
		return -1.0
	return LookTime.now() - _victory_at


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


## A Recovery (glossary): as it starts, a whoosh and a puff of air with ink
## whoosh lines behind; then, over Rules.RECOVERY_POSE_TIME, the tucked push
## pose drawn over the Knockback's (rt: the fighter's recovery_time).
func _recovery_look(id: int, view: Node3D, state: int, rt: float, facing: Vector2) -> void:
	var last := float(_recovery_seen.get(id, -1.0))
	_recovery_seen[id] = rt
	if state != Fighter.State.KNOCKBACK or rt < 0.0 or rt >= Rules.RECOVERY_POSE_TIME:
		return
	if last < 0.0 or last >= Rules.RECOVERY_POSE_TIME or rt < last - 0.0001:
		_sfx.play("recovery", 0.0 if id == my_id else -5.0, _rng.randf_range(0.95, 1.06))
		var h := float(view.get_meta("h", 2.0))
		_fx.air_burst(view.position + Vector3(0, h * 0.45, 0), Vector3(facing.x, 0.0, facing.y))
	FighterAnim.recovery(view, rt / Rules.RECOVERY_POSE_TIME)


## A Combo hit (glossary: Combo) is thrown, landing or not (the "combo"
## event, on its strike tick): the animal's own sound for that hit, a little
## whoosh, and the finisher's flourish (the Rabbit's sound pulse, the Elephant's
## half-circle sweep, the Mouse's dust as he scurries through) and its
## element's accent (ElementFx).
func _combo_fx(ev: Dictionary) -> void:
	var id := int(ev["id"])
	var animal := _animal_of(id)
	var n := int(ev["n"])
	var fin := bool(ev.get("fin", false))
	var db := -2.0 if id == my_id else -5.0
	var own := "combo_%s_%d" % [animal, n]
	var pitch := _rng.randf_range(0.95, 1.05) if not fin else 1.0
	if not _sfx.has(own) and n == 2:
		own = "combo_%s_1" % animal
		pitch *= 1.12
	if animal == "rabbit" and fin:
		db -= 4.0  # the power strum is dense: keep it under the fight
	elif animal == "mouse" and not fin:
		db -= 3.0
	_sfx.play(own if _sfx.has(own) else "swing_release", db if _sfx.has(own) else db - 6.0, pitch)
	# A Fighter's own voice on its Combo, if it has one (Princess Sparkle's "hn!" on
	# each poke, a step up the second time, and her "hyaah!" on the dash).
	if fin:
		_sfx.play("%s_dash" % animal, db)
	else:
		_sfx.play("%s_poke" % animal, db, 1.0 if n == 1 else 1.06)
	# The animal's element on the hit (ElementFx), bigger on the finisher.
	ElementFx.combo(_sig_fx, animal, n, fin, Vector3(float(ev["x"]), 0.0, float(ev["z"])),
		Vector2(float(ev["fx"]), float(ev["fz"])), float(Rules.combo_hit(animal, n).get("range", 1.5)))
	if not fin:
		_sfx.play("swing_release", db - 9.0, _rng.randf_range(1.35, 1.5))
		return
	_sfx.play("swing_release", db - 4.0, 1.1)
	var at := Vector3(float(ev["x"]), 0.05, float(ev["z"]))
	var facing := Vector2(float(ev["fx"]), float(ev["fz"]))
	var h := Rules.combo_hit(animal, n)
	match animal:
		"rabbit":
			var pulse: Dictionary = h.get("pulse", {})
			_fx.ring(at + Vector3(facing.x, 0, facing.y) * 0.6, Color(0.55, 1.0, 0.75, 0.7), float(pulse.get("range", 2.5)), 0.3, 0.08)
		"elephant", "tiger":
			_fx.ring(at, Color(1.0, 0.95, 0.8, 0.55), float(h.get("range", 2.0)) + 0.4, 0.22, 0.06)
		"mouse":
			_fx.sparks(at + Vector3(0, 0.15, 0), Color(0.85, 0.75, 0.55), 14, 3.0)
		"rhino", "bear", "panda":
			_fx.ring(at + Vector3(facing.x, 0, facing.y) * 0.8, Color(0.9, 0.8, 0.6, 0.6), 1.3, 0.25, 0.08)


## A Combo hit lands (a "hit" event with "combo"): a light impact for hits 1
## and 2, a solid one for the finisher, sparks at the struck fighter and a small
## count above it ("2", then "3" with the Combo's name), never in the middle of
## the screen.
func _combo_hit_fx(ev: Dictionary) -> void:
	var n := int(ev["combo"])
	var fin := bool(ev.get("fin", false))
	var by := int(ev["by"])
	var to := int(ev["to"])
	var yours := by == my_id or to == my_id
	_shake = maxf(_shake, (0.28 if fin else 0.07) * (1.0 if yours else 0.6))
	if fin:
		_hitstop = maxf(_hitstop, 0.04)
		_sfx.play("hit_%d" % _rng.randi_range(1, 3), 0.0, _rng.randf_range(0.9, 0.95))
	else:
		_sfx.play("hit_%d" % _rng.randi_range(1, 3), -7.0, _rng.randf_range(1.15, 1.3))
	var view: Node3D = _views.get(to)
	if view == null:
		return
	var at := view.position + Vector3(0, float(view.get_meta("h", 1.8)) * 0.55, 0)
	var tint := _color_of(by).lerp(Color(1.0, 0.95, 0.8), 0.55)
	_fx.sparks(at, tint, 26 if fin else 9, 7.5 if fin else 4.0)
	ElementFx.combo_hit(_sig_fx, _animal_of(by), at, fin)
	if fin:
		_fx.ring(at - Vector3(0, 0.4, 0), Color(tint, 0.7), 1.2, 0.22, 0.07)
	if n >= 2:
		var text := "%d" % n if not fin else "%d  %s" % [n, String(Rules.combo(_animal_of(by)).get("name", ""))]
		_combo_count(view, text, tint, fin)


## The small Combo count floating up off the struck fighter's head (look only).
func _combo_count(view: Node3D, text: String, tint: Color, big: bool) -> void:
	if not GameSettings.current().combo_counter_on():
		return
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 44 if big else 36
	label.pixel_size = 0.007
	label.outline_size = 10
	label.modulate = Color(tint, 0.95)
	label.outline_modulate = Color(0.1, 0.07, 0.05, 0.85)
	var side := Vector3(0.35 if randf() < 0.5 else -0.35, 0, 0)
	label.position = view.position + side + Vector3(0, float(view.get_meta("head_top", 1.8)) + 0.35, 0)
	_world.add_child(label)
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y + 0.6, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.4)
	tw.chain().tween_callback(label.queue_free)


## A fully charged swing: the fighter spins, and a ring shows its reach.
func _start_spin(id: int, at: Vector3) -> void:
	_spin_at[id] = LookTime.now()
	var animal := _animal_of(id)
	var reach := float(Rules.archetype(Rules.archetype_of(animal))["reach"]) * Rules.trait_mod(animal, "reach")
	_fx.ring(at, Color(1.0, 0.95, 0.75, 0.75), reach * Rules.SPIN_REACH_MULT, 0.25, 0.08)


func _is_spinning(id: int) -> bool:
	return _spin_at.has(id) and LookTime.now() - float(_spin_at[id]) < Rules.SWING_RECOVERY + 0.05


## A successful parry: freeze, flash, punch in, ring out and ring the bell.
## yours: the local player parried or was parried (a bigger cue).
func _parry_fx(at: Vector3, yours: bool) -> void:
	_sfx.play("parry")
	_parry_cue.play(yours)
	_shake = maxf(_shake, 0.45 if yours else 0.25)
	_hitstop = maxf(_hitstop, 0.09 if yours else 0.06)
	_edge_flash.play((1.0 if yours else 0.4) * GameSettings.current().flash_scale())  # a gold rim, not a full-screen wash
	_fov_kick = maxf(_fov_kick, 1.0 if yours else 0.5)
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
			var tongue := facing * float(s.get("range", 5.0))
			if ev.has("tx"):
				tongue = Vector2(float(ev["tx"]) - at.x, float(ev["tz"]) - at.z)
			_fx.tongue(at, tongue.normalized(), tongue.length())
		"strike", "trample":
			_sfx.play("impact_thud", 0.0, _rng.randf_range(0.8, 0.95))
			if animal == "bear" and _sfx.has("bear_slap"):
				_sfx.play("bear_slap", 0.0, _rng.randf_range(0.97, 1.03))  # Catch of the Day's salmon slap
		"stomp":
			# Iron Wall Charge ends in a stomp.
			_sfx.play("rhino_stomp" if _sfx.has("rhino_stomp") else "impact_thud", 0.0, _rng.randf_range(0.95, 1.05))
		"fling":
			# Dumpling Avalanche bounces, flinging its riders.
			_sfx.play("panda_bounce" if _sfx.has("panda_bounce") else "impact_thud", 0.0, _rng.randf_range(0.95, 1.05))
		"scoop":
			_sfx.play("impact_thud", -6.0, _rng.randf_range(1.2, 1.35))
		"hook":
			_fishing_line.hook(int(ev["id"]), int(ev["to"]))
			_sfx.play("bear_hook" if _sfx.has("bear_hook") else "impact_thud", -2.0, _rng.randf_range(0.97, 1.03))
		"land":
			_sfx.play("impact_thud", -3.0, 1.05)
		"pop":
			_sfx.play("impact_thud", -4.0, 1.25)
		"spin":
			# A Hair Clone's decoy spins as its fighter reappears.
			_hair_clone.spin(int(ev["id"]))
			_sfx.play("monkey_clone_spin" if _sfx.has("monkey_clone_spin") else "swing_release", 0.0)
		"staff_ready":
			# It reappeared winding up its staff strike: SigFx draws the staff it
			# holds and shoots out, so the one in its hands hides until that is done.
			if bool(ev.get("decoy", false)):
				_hair_clone.ready_poke(int(ev["id"]), facing)
			else:
				var view: Node3D = _views.get(int(ev["id"]))
				if view != null:
					view.set_meta("staff_until", LookTime.now() + float(s.get("staff_windup", 0.2)) + SigFx.STAFF_LIFE)
				_sfx.play("swing_charge" if _sfx.has("swing_charge") else "impact_thud", -6.0, 1.4)
		"staff":
			if bool(ev.get("decoy", false)):
				_hair_clone.poke(int(ev["id"]))  # its staff is the one SigFx shoots out
			else:
				_sfx.play("monkey_staff" if _sfx.has("monkey_staff") else "swing_release", 0.0, _rng.randf_range(0.97, 1.03))
		"bounce":
			# Bounce Bounce Pounce: a springy boing on each landing, higher each time.
			_sfx.play("tiger_bounce" if _sfx.has("tiger_bounce") else "impact_thud", -2.0, 1.0 + 0.12 * float(ev.get("n", 0)))
		"pounce":
			_sfx.play("tiger_pounce" if _sfx.has("tiger_pounce") else "impact_thud", 0.0)
			_sfx.play("impact_thud", -2.0, _rng.randf_range(0.8, 0.9))
		"punch":
			# Pouch Punch: a glove's thwack per jab.
			_sfx.play("kangaroo_punch" if _sfx.has("kangaroo_punch") else "impact_thud", -1.0,
				float([1.0, 1.08, 0.94][clampi(int(ev.get("n", 0)), 0, 2)]) * _rng.randf_range(0.97, 1.03))
		"kick":
			_sfx.play("kangaroo_kick" if _sfx.has("kangaroo_kick") else "impact_thud", 0.0)
		"bound":
			# Pouch Punch springs off: a springy boing (Tig-Hu's bounce for now).
			_sfx.play("tiger_bounce" if _sfx.has("tiger_bounce") else "impact_thud", -3.0, 0.85)
		"bound_land":
			# and lands with a heavy thump before the jabs.
			_sfx.play("impact_thud", 0.0, _rng.randf_range(0.7, 0.78))
		"beam":
			# Horn Beam ignites on its first pulse; its loop then runs while it fires.
			if int(ev.get("n", 0)) == 0:
				_sfx.play("unicorn_beam_fire", 0.0 if int(ev["id"]) == my_id else -4.0)
	_light_sig_fx(ev, animal)


func _projectile_effect(ev: Dictionary, cast: bool) -> void:
	var animal := String(ev["animal"])
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	var facing := Vector2(float(ev["fx"]), float(ev["fz"]))
	if cast:
		ElementFx.combo(_sig_fx, animal, 1, false, at, facing, 1.1)
		_sfx.play("projectile_" + animal, -6.0)
	else:
		ElementFx.combo(_sig_fx, animal, 3, true, at, facing, 1.0)
		# A Fighter's own impact cue, if it has one: one of its takes at random.
		var hit := "projectile_%s_hit_%d" % [animal, _rng.randi_range(1, 2)]
		_sfx.play(hit if _sfx.has(hit) else "projectile_%s_hit_1" % animal, -6.0)


## The Light Signatures' sounds and moments (their look is SigFx's): Jade
## Rabbit's riff as she pops up, Lily-Za's paddle "pok", Auntie Yaya's scolding
## whack. Lily-Za's smack (or whiff) also marks the view's "sig_moment_at", so
## FighterAnim swings the paddle when the server says it hit.
func _light_sig_fx(ev: Dictionary, animal: String) -> void:
	var id := int(ev["id"])
	var db := 0.0 if id == my_id else -4.0
	match String(ev["k"]):
		"pop":
			if animal == "rabbit":
				_sfx.play("rabbit_riff", db)
		"smack", "whiff":
			var view: Node3D = _views.get(id)
			if view != null:
				view.set_meta("sig_moment_at", LookTime.now())
			if String(ev["k"]) == "smack":
				_sfx.play("pingpong_pok", db + 2.0)
				_sfx.play("frog_smash", db - 2.0)
			else:
				_sfx.play("swing_release", db - 4.0, 1.2)
		"whack":
			_sfx.play("umbrella_whack", db, _rng.randf_range(0.97, 1.03))
			_sfx.play("duck_scold", db - 1.0)


## Xiao Shu's cheese: a puddle lands ("cheese"), or an opponent steps in one
## and is stuck ("cheese_stuck").
func _cheese_event(ev: Dictionary) -> void:
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	if String(ev["t"]) == "cheese":
		_juice(_sig_fx.cheese_splat(at))
		_sfx.play("cheese_splat", -2.0, _rng.randf_range(0.95, 1.05))
	else:
		_juice(_sig_fx.cheese_stuck(at))
		_sfx.play("cheese_squelch", 0.0 if int(ev["id"]) == my_id else -4.0, _rng.randf_range(0.92, 1.08))


## The Lotus Dance turned a strike back (the "lotus" event): the striker is
## spun round as it is flung (its view turns, FighterAnim-free: see _pose),
## lotus petals burst round it, a chime rings, and a big hit if it was a Smash.
func _lotus_fx(ev: Dictionary, data: Dictionary) -> void:
	var to := int(ev["to"])
	var view: Node3D = _views.get(to)
	if view != null:
		view.set_meta("lotus_at", LookTime.now())
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	var from := Vector3(float(ev.get("lx", at.x)), 0.0, float(ev.get("lz", at.z)))
	_juice(_sig_fx.lotus_counter(from, at, int(ev["by"]) == my_id or to == my_id))
	_sfx.play("crane_lotus_counter" if _sfx.has("crane_lotus_counter") else "parry", 0.0)
	_sfx.play("knockback", -6.0)
	if bool(ev.get("smash", false)):
		_smash_fx(to, data)


## How far a view is turned by the Lotus Dance's fling (two quick turns, easing
## out), 0 when none is running.
func _lotus_spin(view: Node3D) -> float:
	if not view.has_meta("lotus_at"):
		return 0.0
	var a := (LookTime.now() - float(view.get_meta("lotus_at"))) / LOTUS_SPIN_TIME
	if a >= 1.0:
		view.remove_meta("lotus_at")
		return 0.0
	return TAU * 2.0 * ease(clampf(a, 0.0, 1.0), 0.4)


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
		"pop":
			# A cracker on the Firecracker String pops.
			var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
			_fx.cracker_pop(at)
			_sfx.play("firecracker_light", -3.0, _rng.randf_range(0.9, 1.2))
			_shake = maxf(_shake, 0.08)
		"jolt":
			# The Earthquake's ground lurches a new way: a thud, a kick of the
			# camera, dust thrown up under everyone standing on it.
			_sfx.play("impact_thud", -4.0, _rng.randf_range(0.55, 0.7))
			_shake = maxf(_shake, 0.45)
			_fx.crack_chips()
			for id in _views:
				var v := _views[id] as Node3D
				if v.visible and v.position.y < 0.3:
					_fx.dust(v.position, Vector2.from_angle(float(ev["a"])))
		"nian_bump":
			var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
			_fx.ring(at, Color(1.0, 0.35, 0.2, 0.85), 1.6, 0.3)
			_fx.sparks(at + Vector3(0, 0.6, 0), Color(1.0, 0.8, 0.3), 30, 7.0)
			_sfx.play("firecracker_burst", 0.0 if int(ev["id"]) == my_id else -4.0, _rng.randf_range(0.95, 1.05))
			_shake = maxf(_shake, 0.25)
		"peach":
			_fx.sparks(Vector3(float(ev["x"]), 0.6, float(ev["z"])), Color(1.0, 0.8, 0.4), 40, 7.0)
			_sfx.play("signature_ready", 0.0 if int(ev["id"]) == my_id else -6.0)
		"bao_drop", "bao_land", "bao_pass", "bao_hop", "bao_blast":
			_juice(_bao_fx.on_event(ev, _views))  # the Hot Bao (BaoFx)
			_bao_shots(String(ev["k"]))


## --screenshot: frames across the Hot Bao's moments (its fall, the fuse and
## the panic, the first passes and the blast), until BAO_SHOTS_MAX are taken.
func _bao_shots(k: String) -> void:
	if not opts.has("screenshot") or _bao_shots_queued >= BAO_SHOTS_MAX:
		return
	var plan: Dictionary = {"bao_drop": [0.3, 0.7], "bao_land": [0.06, 1.5, 4.0, 6.15, 7.0, 7.7],
		"bao_pass": [0.1, 0.22], "bao_hop": [0.2], "bao_blast": [0.04, 0.15, 0.4, 0.8, 1.3]}
	for at: float in plan.get(k, []):
		_bao_shots_queued += 1
		_boss_shots.append([_match_time + at, "bao_%02d_%s" % [_bao_shots_queued, k]])


## The own fighter as the local simulation has it this tick (ADR 0011: it
## already includes this player's own inputs, so there is nothing to replay).
func _reconcile(data: Dictionary) -> void:
	var mine := _fighter_array(data, my_id)
	if mine.is_empty():
		me = null
		return
	var fresh := me == null
	if fresh:
		me = Fighter.new()
		me.set_animal(_animal_of(my_id))
	var before := me.pos
	me.apply_array(mine)
	# A parry still held past its window caught nothing (a caught one would be
	# back to normal).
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
	if fresh:
		_own_pos = me.pos
		_own_prev = me.pos
		_own_err = Vector3.ZERO
	else:
		_own_prev = before  # drawn from here to the new position over the tick (see _process)


func _fighter_array(data: Dictionary, id: int) -> Array:
	for a in data["f"]:
		if int(a[0]) == id:
			return a
	return []


func _physics_process(_delta: float) -> void:
	if not in_match or Net.session == null or _director != null:
		return
	var f := InputFrame.new()
	f.seq = _seq
	_seq += 1
	if is_bot and opts.has("pad-bot"):
		_pad_bot_input(f)
	elif is_bot:
		if not opts.has("idle"):  # --idle: a training dummy that just stands there
			_bot_input(f)
	else:
		_human_input(f)
	Net.push_input(f)  # simulated Rules.NET_INPUT_DELAY ticks from now, on every peer


## The local simulation's newest tick as a snapshot, once per tick.
func _pull_snapshot() -> void:
	var s := Net.session
	if not in_match or s == null or s.tick == _drawn_tick:
		return
	_drawn_tick = s.tick
	_on_snapshot(s.snapshot(my_id))


## The player's own input for this tick, from the device used last
## (InputPrompts): the keyboard and mouse, or a gamepad (GamepadInput), each
## through the player's bindings. Either way it is one InputFrame.
func _human_input(f: InputFrame) -> void:
	if _pause.visible or _settings_menu.visible:
		# The match menu is open: the fighter stands (the match goes on), and what
		# is held when it closes (the button that closed it) waits to be let go.
		for action: String in ["swing", "dodge", "parry", "dribble", "signature", "sprint"]:
			_stale_held[action] = true
		return
	var settings := GameSettings.current()
	if InputPrompts.gamepad:
		GamepadInput.read(f, InputPrompts.pad_id, settings, Vector2(_own_pos.x, _own_pos.z), _aim_targets(),
			_in_gongball())
	else:
		_keyboard_input(f, settings.bindings)
	if not _stale_held.is_empty():
		for action: String in _stale_held.keys():
			if bool(f.get(action)):
				f.set(action, false)
			else:
				_stale_held.erase(action)


func _keyboard_input(f: InputFrame, b: InputBindings) -> void:
	var kb := InputBindings.Device.KEYBOARD
	var mv := Vector2.ZERO
	if b.held(kb, "move_up"):
		mv.y -= 1.0
	if b.held(kb, "move_down"):
		mv.y += 1.0
	if b.held(kb, "move_left"):
		mv.x -= 1.0
	if b.held(kb, "move_right"):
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
			f.aim_dist = aim.length()
	f.swing = b.held(kb, "swing")
	f.dodge = b.held(kb, "dodge")
	var split := b.held_split(kb, _in_gongball())  # right click: Parry, or Gongball's dribble button
	f.parry = bool(split["parry"])
	f.dribble = bool(split["dribble"])
	f.signature = b.held(kb, "signature")
	f.sprint = b.held(kb, "sprint")


## Visible targets for the gamepad's aim assist, including the Gongball's ball.
func _aim_targets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var target_ball: GongBall
	if _hazard is GolfFu:
		target_ball = (_hazard as GolfFu).ball_for(my_id)
	elif _hazard is GongGolf:
		target_ball = (_hazard as GongGolf).ball
	if target_ball != null:
		out.append(Vector2(target_ball.pos.x, target_ball.pos.z))
	for fa: Array in latest.get("f", []):
		var id := int(fa[0])
		var state := int(fa[9])
		if id == my_id or _is_teammate(id) or state == Fighter.State.FALLING or state == Fighter.State.OUT:
			continue
		if state == Fighter.State.SIGNATURE and String(Rules.signature(_animal_of(id)).get("kind", "")) == "clone":
			continue
		out.append(Vector2(float(fa[1]), float(fa[3])))
	return out


## Plays by itself with the shared BotBrain, chasing the nearest opponent
## (in Teams mode, only the other team), from the local simulation.
func _bot_input(f: InputFrame) -> void:
	if _golf_hud_test and _hazard is GolfFu:
		_golf_hud_test_input(f)
		return
	var b := _brain.think_in_sim(Net.session.match_sim.sim, my_id)
	f.move = b.move
	f.aim = b.aim
	f.swing = b.swing
	f.dodge = b.dodge
	f.parry = b.parry
	f.dribble = b.dribble
	f.signature = b.signature


## --pad-bot (with --bot; tests): the bot plays through a pretend gamepad. Its
## brain's frame is fed to Godot's Input as stick, trigger and button events
## of device PAD_BOT, then read back the way a player's gamepad is
## (_human_input), so a headless Match exercises the whole gamepad path.
const PAD_BOT := 7

func _pad_bot_input(f: InputFrame) -> void:
	var want := InputFrame.new()
	_bot_input(want)
	# The sticks, then each action on its first gamepad binding (the player's
	# own, so a rebound pad is exercised too).
	var axes := {JOY_AXIS_LEFT_X: want.move.x, JOY_AXIS_LEFT_Y: want.move.y, JOY_AXIS_RIGHT_X: want.aim.x,
		JOY_AXIS_RIGHT_Y: want.aim.y}
	var buttons := {}
	var pad_bindings := GameSettings.current().bindings
	var gong := _in_gongball()
	for action: String in ["swing", "dodge", "parry", "dribble", "signature"]:
		var on := bool(want.get(action))
		var list := pad_bindings.bindings_of(InputBindings.Device.GAMEPAD, action)
		if action == "parry" and gong:
			# In Gongball the bindings Parry shares with the dribble button are the dribble button's.
			for shared in pad_bindings.bindings_of(InputBindings.Device.GAMEPAD, "dribble"):
				list.erase(shared)
		elif action == "dribble" and not gong:
			continue  # does nothing elsewhere; its binding is Parry's
		if list.is_empty():
			continue
		var code := InputBindings.code_of(list[0])
		if InputBindings.kind_of(list[0]) == "a":
			axes[code] = maxf(float(axes.get(code, 0.0)), 1.0 if on else 0.0)  # shared bindings: either one presses
		else:
			buttons[code] = bool(buttons.get(code, false)) or on
	for axis: int in axes:
		var m := InputEventJoypadMotion.new()
		m.device = PAD_BOT
		m.axis = axis as JoyAxis
		m.axis_value = float(axes[axis])
		Input.parse_input_event(m)
	for button: int in buttons:
		var e := InputEventJoypadButton.new()
		e.device = PAD_BOT
		e.button_index = button as JoyButton
		e.pressed = bool(buttons[button])
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	InputPrompts.use_gamepad(PAD_BOT)
	_human_input(f)
	if opts.has("pad-bot-log") and (f.swing != want.swing or f.dodge != want.dodge or f.parry != want.parry
			or f.dribble != want.dribble
			or f.signature != want.signature or (want.aim != Vector2.ZERO and f.aim.dot(want.aim) < 0.99)
			or f.move.distance_to(want.move) > 0.3):
		print("[client] pad-bot mismatch: wanted %s got %s" % [want.to_array(), f.to_array()])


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
	_pull_snapshot()
	if opts.has("recovery-demo") and in_match:
		_tour_label.visible = true
		_tour_label.text = "RECOVERY TEST  ·  %s: steer umbrella  ·  %s: umbrella  ·  %s: automatic Recovery" % [InputPrompts.label("move"), InputPrompts.label("signature"), InputPrompts.label("dodge")]
	if _tour_active and in_match and int(latest.get("ph", -1)) == RoundSim.Phase.FIGHT:
		if not _pause.visible and not _settings_menu.visible:
			_tour_time -= delta
		_tour_label.visible = true
		_tour_label.text = "%s  ·  %s  ·  %d s   (%d / %d)" % [Rules.title_of(ANIMAL_NAMES[_tour_index]),
			String(Rules.signature(ANIMAL_NAMES[_tour_index]).get("name", "")), maxi(0, ceili(_tour_time)),
			_tour_index + 1, ANIMAL_NAMES.size()]
		if _tour_time <= 0.0 and _tour_start_sent:
			_tour_start_sent = false
			_tour_index += 1
			if _tour_index >= ANIMAL_NAMES.size():
				_leave_to_menu("Signature tour complete!")
				return
			_flow.end_match()
	if _tutorial != null and in_match:
		_tutorial.update(delta, me, int(latest.get("ph", -1)) == RoundSim.Phase.FIGHT,
			_pause.visible or _settings_menu.visible)
		_tutorial_dialogue.show_lesson(_tutorial.message(), _tutorial.step, TutorialGuide.Lesson.DONE)
		_tutorial_dialogue.visible = true
	if not in_match or _snaps.is_empty():
		return
	_projectile_fx.show_shots(latest.get("shots", []), delta, _hazard)
	var newest := float(_snaps.back()["k"])
	var target := newest - INTERP_DELAY_TICKS
	# Hit-stop: after a parry everyone else freezes for a beat.
	var anim_delta := delta
	if not GameSettings.current().hitstop_on():
		_hitstop = 0.0
	if _hitstop > 0.0:
		_hitstop -= delta
		anim_delta = 0.0
	elif _slowmo > 0.0:
		_slowmo -= delta
		if GameSettings.current().hitstop_on():
			anim_delta *= CLASH_SLOWMO_SCALE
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
	_fx.arena_radius = radius
	if _arena_view != null:
		_arena_view.update_view(_hazard, lerpf(float(a["ft"]), float(b["ft"]), t), radius, delta)
		_shake = maxf(_shake, _arena_view.take_shake())
	if _boss_view != null and _boss_view.has_method("set_fighters"):
		var at := {}
		for id: int in _views:
			var v := _views[id] as Node3D
			if v.visible:
				at[id] = v.position
		_boss_view.call("set_fighters", at)
		if _boss_view.has_method("set_fighter_nodes"):
			_boss_view.call("set_fighter_nodes", _views)  # their drawn models (the octopus sizes its grab coil to them)
	if _boss_view != null:
		_boss_view.floor_radius = radius
		_boss_view.hazard = _hazard
		_boss_view.update_view(a.get("boss", []), b.get("boss", []), t, delta)
		_shake = maxf(_shake, _boss_view.take_shake())
		if _boss_view.has_method("take_hitstop"):  # a Boss's own big moments (the Nian's string cut)
			_hitstop = maxf(_hitstop, float(_boss_view.call("take_hitstop")))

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
			view.set_meta("dribbling", _dribbling(id))
			_pose(view, _own_pos + Vector3.UP * _ground_lift(id, _own_pos, delta), own_facing, me.state, me.state_time, me.charge, me.parry_window(),
				me.animal, me.sig_buff, _is_spinning(my_id), me.vel, own_vt, me.combo_hit, me.ledge_grab_cooldown,
				me.respawn_protection)
			_flash_cut_look(id, view, me.state)
			_recovery_look(id, view, me.state, me.recovery_time, own_facing)
			_hair_clone.look(id, view, me.state, me.animal, true)
			_fishing_line.look(id, view, me.state, me.state_time, me.animal, _views)
			_sig_fx.light_look(id, view, me.animal, me.sig_buff, me.slow_time, delta)
			_front_runner_look(view, me.front_runner or _golf_hud_demo_lantern(), delta)
			continue
		var pa := _fighter_array(a, id)
		var pb := _fighter_array(b, id)
		if pa.is_empty():
			pa = fa
		if pb.is_empty():
			pb = pa
		if int(pa[9]) >= Fighter.State.FALLING and int(pa[9]) <= Fighter.State.OUT \
				and int(pb[9]) == Fighter.State.NORMAL:
			pb = pa  # Hold the falling pose until the respawn tick.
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
		view.set_meta("dribbling", _dribbling(id))
		_pose(view, pos + Vector3.UP * _ground_lift(id, pos, delta), facing, int(src[9]), st, charge, window,
			_animal_of(id), float(src[18]) if src.size() > 18 else 0.0, _is_spinning(id), vel, vt,
			int(src[21]) if src.size() > 21 else 0, float(src[24]) if src.size() > 24 else 0.0,
			float(src[25]) if src.size() > 25 else 0.0)
		_flash_cut_look(id, view, int(src[9]))
		var rt := float(src[20]) if src.size() > 20 else -1.0
		if pa != pb and pa.size() > 20 and pb.size() > 20 and float(pa[20]) >= 0.0 and float(pb[20]) >= float(pa[20]):
			rt = lerpf(float(pa[20]), float(pb[20]), t)  # the pose glides between snapshots
		_recovery_look(id, view, int(src[9]), rt, facing)
		_hair_clone.look(id, view, int(src[9]), _animal_of(id), _is_teammate(id))
		_fishing_line.look(id, view, int(src[9]), st, _animal_of(id), _views)
		_sig_fx.light_look(id, view, _animal_of(id), float(src[18]) if src.size() > 18 else 0.0,
			float(src[19]) if src.size() > 19 else 0.0, delta)
		_front_runner_look(view, int(src[15]) & 64 != 0, delta)
	_hair_clone.update(latest.get("cl", []), _animal_of, delta)
	_fishing_line.finish()
	_puddle_fx.update(_hazard.puddles, lerpf(float(a["ft"]), float(b["ft"]), t), delta)
	_sig_fx.cheese(latest.get("ch", []), delta)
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

	# A long frame (saving a --screenshot frame stalls the game) mostly doesn't count, so
	# a shot timed "N s after" an event shows the fight about N s on, not an earlier moment.
	_match_time += minf(delta, SHOT_CLOCK_MAX_DT)
	_maybe_screenshot()
	_shake = maxf(0.0, _shake - delta)
	if _arena_view != null:
		_fx.floor_parent = _arena_view.floor_node()
	_fx.update_twist(_twists)
	var stunned: Array = []  # [view, Stun left] for each Stunned Fighter (Fighter.stun_left)
	for fa: Array in latest["f"]:
		if fa.size() > 26 and float(fa[26]) > 0.0 and _views.has(int(fa[0])):
			stunned.append([_views[int(fa[0])], float(fa[26])])
	_bao_fx.update(_twists, _views, stunned, anim_delta, delta)
	# An earthquake rumbles before it strikes, then the stage itself lurches
	# with each jolt (look only: the jolt's shove is in the simulation).
	_rumble = (0.25 if _twists.quake_shaking() else 0.12) if _twists.kind == "quake" else 0.0
	var lurch := Vector2.from_angle(_twists.quake_dir) * QUAKE_LURCH * _twists.quake_strength()
	if _twists.quake_shaking():
		lurch += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * QUAKE_TREMBLE
	_arena.position = Vector3(lurch.x, 0.0, lurch.y)
	if _arena_view != null:
		_arena_view.position = _arena.position
	var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * maxf(_shake, _rumble) * 0.6 \
		* GameSettings.current().shake()
	# The camera eases in to frame the Round's winner while it dances, and back out.
	var dancing := _victory_id != -1 and _views.has(_victory_id)
	if dancing:
		var winner_view: Node3D = _views[_victory_id]
		_cam_focus = Vector3(winner_view.position.x, _hazard.ground_height(winner_view.position), winner_view.position.z)
		_victory_cues(winner_view, _animal_of(_victory_id), _victory_time(_victory_id))
	_cam_blend = move_toward(_cam_blend, 1.0 if dancing else 0.0, delta / VICTORY_CAM_EASE)
	if _director != null:
		_cam_fov = _director.place_camera(_camera, jitter, delta)
	else:
		_place_camera(jitter)
	_golf_fu_hud(delta)
	if dancing:
		_maybe_victory_screenshot(_victory_time(_victory_id))
	_fov_kick = maxf(0.0, _fov_kick - delta * 4.0)
	var kick_fov := 1.0 if _hazard is GongGolf else 6.0
	_camera.fov = _cam_fov - kick_fov * ease(_fov_kick, 2.0) + _mist.fov_offset()
	_mist.drive_camera()
	_flash = maxf(0.0, _flash - delta * 6.0)
	_flash_rect.color.a = 0.35 * _flash * GameSettings.current().flash_scale()
	_update_hud()


## How high fighter id is drawn above the sim floor at pos: the ground there
## (Hazard.ground_height). On a winding Golf-Fu hole a fighter flying across
## the void between legs at different heights eases to the new leg's height
## instead of popping (the sim floor is flat, ADR 0003; this is looks only).
func _ground_lift(id: int, pos: Vector3, delta: float) -> float:
	var ground := _hazard.ground_height(pos)
	if not (_hazard is GolfFu and GolfFu.winds((_hazard as GolfFu).layout())):
		return ground
	var was := float(_drawn_lift.get(id, ground))
	var lift := ground if absf(ground - was) < 0.25 else lerpf(was, ground, 1.0 - exp(-8.0 * delta))
	_drawn_lift[id] = lift
	return lift


## The camera between its arena spot and framing the winner (_cam_blend), shaken by jitter.
func _place_camera(jitter: Vector3) -> void:
	var b := smoothstep(0.0, 1.0, _cam_blend)
	var golf := _hazard is GongGolf
	var home := GONG_CAMERA_POS if golf else CAMERA_POS
	_cam_fov = 50.0
	if golf:
		var aspect := maxf(0.1, get_viewport().get_visible_rect().size.aspect())
		var lens_scale := maxf(1.0, (16.0 / 9.0) / aspect)
		_cam_fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(GONG_CAMERA_FOV) * 0.5) * lens_scale))
	var follow := Vector3.ZERO
	var fly := _flyover_u() if _hazard is GolfFu else -1.0
	var pull := 1.0
	if _hazard is GolfFu and GolfFu.winds((_hazard as GolfFu).layout()):
		# Along the winding path with the own fighter (or its ball), kept over
		# the fairway (its nearest centreline point) and at that height.
		var spec := (_hazard as GolfFu).layout()
		var own_ball := (_hazard as GolfFu).ball_for(my_id)
		var focus: Vector2 = spec["tee"]
		if own_ball != null:
			focus = Vector2(own_ball.pos.x, own_ball.pos.z)
		if me != null and me.is_in():
			focus = Vector2(_own_pos.x, _own_pos.z)
			if fly < 0.0 and own_ball != null:
				var framed := _frame_ball(focus, own_ball)
				focus = framed[0]
				pull = float(framed[1])
		if fly >= 0.0:
			# The flyover: along the path from where the fighter stands to the cup.
			var from_s := float(GolfFu.path_nearest(spec, focus)[1])
			focus = GolfFu.path_point(spec, lerpf(from_s, GolfFuPath.path_length(spec), fly), 0.0)
			pull = lerpf(1.0, FLY_PULL, smoothstep(0.0, 0.3, fly))
		var nearest := GolfFu.path_nearest(spec, focus)
		var near: Vector2 = nearest[0]
		focus = near + (focus - near).limit_length(GolfFu.width_at(spec, float(nearest[1])))
		var rate := 14.0 if fly >= 0.0 else 5.0
		if fly < 0.0 and int(latest.get("ph", -1)) == RoundSim.Phase.COUNTDOWN:
			_course_camera = focus  # cut back from the flyover
		_course_camera = focus if is_inf(_course_camera.x) else _course_camera.lerp(focus, 1.0 - exp(-rate * _anim_dt))
		follow = Vector3(_course_camera.x, _hazard.ground_height(Vector3(near.x, 0, near.y)), _course_camera.y)
	elif _hazard is GolfFu:
		var own_ball := (_hazard as GolfFu).ball_for(my_id)
		var at_x := own_ball.pos.x if own_ball != null else 0.0
		if me != null and me.is_in():
			at_x = _own_pos.x
			if fly < 0.0 and own_ball != null:
				var framed := _frame_ball(Vector2(_own_pos.x, _own_pos.z), own_ball)
				at_x = (framed[0] as Vector2).x
				pull = float(framed[1])
		var limit := Rules.GOLF_FU_HALF.x - 15.0
		at_x = clampf(at_x, -limit, limit)
		if fly >= 0.0:
			var cup_x := clampf(((_hazard as GolfFu).layout()["cup"] as Vector2).x, -limit, limit)
			at_x = lerpf(at_x, cup_x, fly)
			pull = lerpf(1.0, FLY_PULL, smoothstep(0.0, 0.3, fly))
		if fly < 0.0 and int(latest.get("ph", -1)) == RoundSim.Phase.COUNTDOWN:
			_course_camera_x = at_x  # cut back from the flyover
		_course_camera_x = at_x if is_inf(_course_camera_x) else lerpf(_course_camera_x, at_x, 1.0 - exp(-7.0 * _anim_dt))
		follow.x = _course_camera_x
		# Up and down the course's slopes with the hole.
		follow.y = _hazard.ground_height(Vector3(_course_camera_x, 0, 0))
	if _hazard is GolfFu:
		# Stands back for the flyover and to frame the own ball (ball framing).
		_cam_pull = pull if fly >= 0.0 else lerpf(_cam_pull, pull, 1.0 - exp(-3.0 * _anim_dt))
		home *= _cam_pull
	var base_look := CAMERA_LOOK + follow
	if _boss_view != null:
		_frame_boss_fight()
		home = _boss_cam_at + CAMERA_POS * _boss_cam_zoom
		base_look = _boss_cam_at + CAMERA_LOOK
		follow = Vector3.ZERO
	elif golf and not _hazard is GolfFu:
		_frame_pitch()
		base_look = _gong_cam_look
		home = _gong_cam_look + GONG_CAMERA_POS.normalized() * _gong_cam_distance
	var at := (home + follow).lerp(_cam_focus + VICTORY_CAM_OFFSET, b)
	var look := base_look.lerp(_cam_focus + VICTORY_CAM_LOOK, b)
	_camera.look_at_from_position(at + jitter, look + jitter)


## Golf-Fu's flyover (docs/golf-fu-course.md, Engine changes item 8): during
## the countdown, 0 with the own fighter to 1 at the cup (eased), from the
## snapshot's phase clock; -1 when it is not flying (before FLY_START, after
## the cut back at FLY_BACK, in the fight, a trailer shot).
func _flyover_u() -> float:
	if _director != null or int(latest.get("ph", -1)) != RoundSim.Phase.COUNTDOWN or latest.has("boss"):
		return -1.0
	var pt := float(latest.get("pt", 0.0))
	if pt < FLY_START or pt >= FLY_BACK:
		return -1.0
	return smoothstep(FLY_START, FLY_AT_CUP, pt)


## Golf-Fu's ball framing: the focus leaned from the fighter toward its ball
## when the ball is far or flying (at most FRAME_SHIFT m), and how far back the
## camera should stand: [focus, pull].
func _frame_ball(fighter: Vector2, ball: GongBall) -> Array:
	var to := Vector2(ball.pos.x, ball.pos.z) - fighter
	var d := to.length()
	var w := smoothstep(FRAME_NEAR, FRAME_FULL, d) * (1.0 - smoothstep(FRAME_FAR, FRAME_GONE, d))
	if ball.pos.y > 0.6:
		w = maxf(w, 0.6 * (1.0 - smoothstep(FRAME_FAR, FRAME_GONE, d)))  # flying: take it in sooner
	return [fighter + (to * 0.4).limit_length(FRAME_SHIFT) * w, 1.0 + FRAME_PULL * w]


## Eases the Gongball camera toward framing the ball and every fighter on
## the pitch, as near as that allows.
func _frame_pitch() -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	var spots: Array[Vector3] = []
	var ball := _arena_view.get_node_or_null("GongBall") as Node3D if _arena_view != null else null
	var half := Rules.GONG_FIELD_HALF
	if ball != null:
		spots.append(ball.global_position)
		if half.x - absf(ball.global_position.x) < GONG_CAM_GONG_NEAR:
			spots.append(Vector3(signf(ball.global_position.x) * half.x, 0.0, 0.0))  # the gong it is near
	for id: int in _views:
		var view := _views[id] as Node3D
		if view.visible and view.global_position.y > -1.5:
			spots.append(view.global_position)
	for p: Vector3 in spots:
		var flat := Vector2(clampf(p.x, -half.x, half.x), clampf(p.z, -half.y, half.y))
		lo = lo.min(flat)
		hi = hi.max(flat)
	if spots.is_empty():
		lo = -half
		hi = half
	var spread := maxf(hi.x - lo.x, hi.y - lo.y)
	lo -= Vector2(GONG_CAM_PAD, GONG_CAM_PAD_FAR)
	hi += Vector2(GONG_CAM_PAD, GONG_CAM_PAD_NEAR)
	var aspect := maxf(0.1, get_viewport().get_visible_rect().size.aspect())
	var tan_v := tan(deg_to_rad(_cam_fov) * 0.5)
	var tilt := GONG_CAMERA_POS.normalized().y  # the ground's depth shows foreshortened by this
	var fit := maxf((hi.x - lo.x) * 0.5 / (tan_v * aspect), (hi.y - lo.y) * 0.5 * tilt / tan_v)
	var nearest := lerpf(GONG_CAM_PACKED, GONG_CAM_NEAR, smoothstep(GONG_CAM_TIGHT, GONG_CAM_LOOSE, spread))
	var distance := clampf(fit * GONG_CAM_ZOOM_OUT, nearest, GONG_CAM_FAR)
	var middle := (lo + hi) * 0.5
	var look := Vector3(middle.x, 0.0, middle.y)
	var blend := 1.0 - exp(-GONG_CAM_EASE * _anim_dt)
	if _gong_cam_look == Vector3.INF:
		_gong_cam_look = look
		_gong_cam_distance = distance
	_gong_cam_look = _gong_cam_look.lerp(look, blend)
	_gong_cam_distance = lerpf(_gong_cam_distance, distance, blend)


## Boss Rush: eases the camera to frame every fighter in the Round, the Boss
## and the far end of its charge lane, no closer than BOSS_CAMERA_NEAR (so
## fighters stay big enough to read) and no further than BOSS_CAMERA_FAR.
func _frame_boss_fight() -> void:
	var pts: Array[Vector2] = []
	for id in _views:
		var v := _views[id] as Node3D
		if v.visible:
			pts.append(Vector2(v.position.x, v.position.z))
	var boss: Array = latest.get("boss", [])
	if boss.size() >= 11 and String(boss[0]) == "octopus":
		pts.append(Vector2(float(boss[9]), float(boss[10])))  # its head (pos is only where it was last struck)
		pts.append(Vector2(float(boss[9]), float(boss[10])) + Vector2(0.0, -OCTOPUS_CAMERA_BIAS))  # and its tall mantle
	elif boss.size() >= 30 and String(boss[0]) == "dragon":
		# Its head only when it is down where the fight is; always its Pearl,
		# and the far end of a dive's lane (where it will crash).
		if float(boss[9]) < Rules.DRAGON_HOLD_ALT + 0.5:
			var head := Vector2(float(boss[1]), float(boss[2]))
			pts.append(head)
			if bool(boss[28]):
				# Lying across the void: its head is the target, out past the rim.
				pts.append(head + Vector2(float(boss[3]), float(boss[4])) * DRAGON_CAMERA_PAST_HEAD)
		if float(boss[14]) > -1.0:
			pts.append(Vector2(float(boss[13]), float(boss[15])))
		if int(boss[5]) in [DragonBoss.Act.DIVE_WINDUP, DragonBoss.Act.DIVE]:
			var lane: PackedFloat32Array = boss[19]
			pts.append(Vector2(lane[2], lane[3]))
	elif boss.size() >= 9:
		pts.append(Vector2(float(boss[1]), float(boss[2])))
	if boss.size() >= 9 and String(boss[0]) == "ai":
		# Its screen wall towers: frame a point behind its face too, so its eyes show.
		pts.append(Vector2(float(boss[1]), float(boss[2])) + Vector2(0.0, -AI_CAMERA_WALL_BIAS))
	if _hazard is PuppetStage:
		# The paper screen along the back shows the Boss's shadow Telegraph: keep it in frame.
		pts.append(Vector2(0.0, -Rules.PUPPET_SCREEN_BACK - PUPPET_CAMERA_SCREEN_BIAS))
	if boss.size() >= 13 and String(boss[0]) == "boar" and int(boss[5]) in [BoarBoss.Act.WINDUP, BoarBoss.Act.CHARGE]:
		pts.append(Vector2(float(boss[11]), float(boss[12])))
	if _boss_view.has_method("frame_points"):
		_boss_view.call("frame_points", pts)  # what its own view also wants in frame (the Pearl Dragon's head as a bridge)
	if pts.is_empty():
		return
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var radius := float(latest.get("r", Rules.ARENA_RADIUS))
	var centre := (lo + hi) * 0.5
	# The Sea of Clouds: fighters ride drifting clouds far past the main
	# floor's rim, and the Pearl Dragon lies across the void with her head
	# out there, so the camera may follow them out and back further.
	var clouds := _hazard is CloudSea
	var puppet := _hazard is PuppetStage
	centre = centre.limit_length(radius * (CLOUD_CAMERA_DRIFT if clouds else (PUPPET_CAMERA_DRIFT if puppet else BOSS_CAMERA_DRIFT)))
	# The usual camera frames about ARENA_RADIUS either side; the screen is wider than tall.
	var half := maxf((hi.x - lo.x) * 0.5 / 1.5, (hi.y - lo.y) * 0.5) + BOSS_CAMERA_MARGIN
	var zoom := clampf(half / Rules.ARENA_RADIUS, BOSS_CAMERA_NEAR,
		CLOUD_CAMERA_FAR if clouds else (PUPPET_CAMERA_FAR if puppet else BOSS_CAMERA_FAR))
	if boss.size() >= 9 and String(boss[0]) == "ai":
		zoom = clampf(half / Rules.ARENA_RADIUS, AI_CAMERA_NEAR, AI_CAMERA_FAR)
	var k := 1.0 - exp(-2.2 * _anim_dt)
	_boss_cam_at = _boss_cam_at.lerp(Vector3(centre.x, 0.0, centre.y), k)
	_boss_cam_zoom = lerpf(_boss_cam_zoom, zoom, k)


## Makes, keeps or drops the Boss's view for this snapshot ("boss").
func _sync_boss_view(data: Dictionary) -> void:
	var boss: Array = data.get("boss", [])
	if boss.is_empty():
		if _boss_view != null:
			_boss_view.queue_free()
			_boss_view = null
		return
	if _boss_view != null and _boss_view.kind == String(boss[0]):
		return
	if _boss_view != null:
		_boss_view.queue_free()
	_boss_view = BossView.make(String(boss[0]))
	_boss_view.sfx = _sfx
	_world.add_child(_boss_view)
	_boss_cam_at = Vector3.ZERO
	_boss_cam_zoom = BOSS_CAMERA_FAR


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
	var path := "%s/leapingtiger_victory_r%d_%d.png" % [String(opts["screenshot"]), _round, _victory_shots]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


## --anim-gallery <dir> (debugging, needs a window): a still scene of fighters
## playing one animation, saved as a PNG per moment, then quits.
##   --anim victory|signature|combo|combofx|dodge|recovery|cut|sigfx|mist   (default victory; combo: the
##                                    three Combo hits back to back, times as fractions of them all, with
##                                    their element accents (ElementFx); combofx: the same through the
##                                    arena camera; cut: the Flash Cut's dash
##                                    then recovery, times as fractions of both; mist: the Round-start
##                                    MistReveal on four fighters at their spawns, through the arena camera;
##                                    add --mist-quick for the later Rounds' short run-in)
##   --anim-animal <animal>           one fighter alone, through the victory camera
##                                    (sigfx: through the arena camera)
##   --anim-times 0.2,0.5,...         seconds into a victory; fractions of a signature or dodge;
##                                    sigfx: seconds after the signature's impact (SigFx.demo)
##   --anim walk|run|stop|turn|swing|hit|charge|strafe|backpedal|stance  short sequences played
##                                    through FighterMotion (its smoothing pre-rolled at 60 fps up to
##                                    each moment): t is seconds in; the fighter faces right (strafe,
##                                    backpedal: faces the camera; stance: an opponent steps close at
##                                    2 s) and moves on a treadmill
##   --anim and --anim-animal take comma lists (each: every animal alone; all: the roster at
##                                    once; --anim strafe=each+all,swing=panda gives a kind its own
##                                    animals), making a sheet for every pair in one run
##   --anim-speed <fraction>          walk: of the archetype's speed (default 0.45)
##   --anim smash|smash_corner        the splat gag (SplatCue), big or in a corner, through the
##                                    arena camera; t is seconds in. Without --anim-animal, each
##                                    animal in turn (a row of the sheet each, at 3 moments)
##   --arena <id>                     (default dojo)
## --model-variant <animal>:code|blender[_<variant>],... : build those fighters from their
## code models, or another Blender variant, instead of the default Blender models
## (FighterGlb, art/blender/), in every mode. "all:code" for every animal.
## --model-review <dir> (debugging): in-engine review stills of one fighter (ModelReview).
## --select-gallery <dir> (debugging): the Room screen offline, in a pretend
## Room, with every fighter in turn on the showcase. Prints the Room panel's
## size and scale; with a window it also saves the whole screen
## (leapingtiger_select.png) and sheets of each fighter's entrance, landing, pose and
## flourish with its element (leapingtiger_select_sheet_1.png, _2: six fighters a row
## each, five moments across; leapingtiger_select_<animal>.png: one row), then quits. --select-only <animals> limits the sheets.
## --trailer-shot <name> / --trailer-card <name> (dev tools for the trailer,
## see tools/trailer/): a staged gameplay shot (TrailerDirector) or a card
## (TrailerCard), meant to be recorded with --write-movie. The UI keeps the
## proportions it has in the usual 1280x720 window at any recording size.
func _start_trailer() -> void:
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	var music_bus := AudioServer.get_bus_index(MusicPlayer.BUS)
	if music_bus >= 0:
		AudioServer.set_bus_mute(music_bus, true)  # the trailer has its own music; the recording keeps the game's sounds
	if opts.has("trailer-shot"):
		_director = TrailerDirector.new(self, String(opts["trailer-shot"]))
		add_child(_director)
	else:
		_main_menu.visible = false
		var card := TrailerCard.new(String(opts["trailer-card"]), build_fighter_model)
		_ink_backdrop.get_parent().add_child(card)  # over the menu's ink-wash valley


func _select_gallery() -> void:
	var dir := String(opts["select-gallery"])
	my_id = 1
	room = {"code": "TIGR", "phase": "lobby", "arena": Rules.RANDOM_ARENA, "twists": true, "teams": false,
		"players": [{"id": 1, "name": "You", "animal": "panda", "team": 0, "wins": 0},
			{"id": 2, "name": "Tig-Hu (bot)", "animal": "tiger", "bot": true, "team": 1, "wins": 0}]}
	_show("lobby")
	_refresh_lobby()
	var shot := func(name: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s" % [dir, name])
		print("[client] screenshot saved to %s/%s" % [dir, name])
	await get_tree().create_timer(1.4).timeout
	var panel := _lobby.get_child(0) as Control
	print("[client] room panel needs %s, scaled %.2f, window %s" % [panel.get_combined_minimum_size(),
		panel.scale.x, get_viewport().get_visible_rect().size])
	print("[client] select %s, showcase %s, side %s" % [_fighter_select.get_combined_minimum_size(),
		_fighter_select.showcase.get_combined_minimum_size(), (_fighter_select.get_parent().get_child(0) as Control).get_combined_minimum_size()])
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	await shot.call("leapingtiger_select.png")
	var sc := _fighter_select.showcase
	var moments: Array[float] = [0.16, 0.0, 1.3, 2.0, 2.4]
	var cell := Vector2i(400, 424)
	var animals: Array[String] = []
	animals.assign(ANIMAL_NAMES if not opts.has("select-only") else Array(String(opts["select-only"]).split(",")))
	var sheet: Image = null
	for i in animals.size():
		if i % 6 == 0:
			sheet = Image.create(cell.x * moments.size(), cell.y * mini(6, animals.size() - i), false, Image.FORMAT_RGBA8)
			sheet.fill(Color("f4e4c1"))
		var a := animals[i]
		(room["players"][0] as Dictionary)["animal"] = a
		_refresh_lobby()
		sc.show_fighter(a, _color_of(my_id), true, false, true)  # (even while a card keeps the focus, as a pad's does)
		for m in moments.size():
			var t := moments[m] if moments[m] > 0.0 else ShowcasePose.landing_at(a) + 0.07
			sc.seek(t)
			await RenderingServer.frame_post_draw
			sc.seek(t)
			await RenderingServer.frame_post_draw
			var img := sc.capture_stage()
			img.resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
			var at := Vector2i(m * cell.x, (i % 6) * cell.y)
			sheet.blend_rect(img, Rect2i(Vector2i.ZERO, cell), at)
		# Each fighter's row on its own too (leapingtiger_select_<animal>.png), to look at closely.
		sheet.get_region(Rect2i(0, (i % 6) * cell.y, cell.x * moments.size(), cell.y)).save_png("%s/leapingtiger_select_%s.png" % [dir, a])
		if i % 6 == 5 or i == animals.size() - 1:
			var path := "%s/leapingtiger_select_sheet_%d.png" % [dir, i / 6 + 1]
			sheet.save_png(path)
			print("[client] sheet saved to %s (%s)" % [path, ", ".join(animals.slice(i - i % 6, i + 1))])
	get_tree().quit()


func _start_gallery() -> void:
	if _gallery_jobs.is_empty():
		# --anim and --anim-animal may each list several (comma separated; "each" is every
		# animal alone, "all" the whole roster at once; kind=who gives one kind its own
		# animals): one window run makes a sheet for every pair, one after another.
		for k in String(opts.get("anim", "victory")).split(","):
			var who := String(opts.get("anim-animal", "")) if not k.contains("=") else k.get_slice("=", 1)
			for token in who.replace("+", ",").split(","):
				if token == "each":
					for a in ANIMAL_NAMES:
						_gallery_jobs.append([k.get_slice("=", 0), a])
				else:
					_gallery_jobs.append([k.get_slice("=", 0), "" if token == "all" else token])
	var job: Array = _gallery_jobs.pop_front()
	var kind := String(job[0])
	var only := String(job[1])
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
	_cam_blend = 1.0 if animals.size() == 1 and kind not in ["sigfx", "combofx", "mist"] and not splat else 0.0
	_gallery = {"kind": kind, "tag": only if only != "" else "all", "animals": animals, "views": views,
		"spots": spots, "times": times, "i": 0, "frame": 0, "dir": String(opts["anim-gallery"]), "per": per}


func _gallery_step() -> void:
	var times: Array = _gallery["times"]
	var i := int(_gallery["i"])
	if i >= times.size():
		_gallery_sheet()
		if not _gallery_jobs.is_empty():
			for v: Node3D in _gallery["views"]:
				v.queue_free()
			_start_gallery()
			return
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
	if String(_gallery["kind"]) in ["combo", "combofx"] and int(_gallery["frame"]) == 0:
		_gallery_combo_fx(animals, spots, t)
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
	var facing_cam := String(_gallery["kind"]) in ["strafe", "backpedal", "stance"]
	if (GALLERY_SEQUENCES.has(String(_gallery["kind"])) or String(_gallery["kind"]) == "combo") and animals.size() == 1:
		var h := float((views[0] as Node3D).get_meta("h", 2.0))
		if facing_cam:
			# From the front and a little above, so crossing feet and the stance read.
			_camera.look_at_from_position(Vector3(h * 0.35, h * 0.7, h * 2.0), Vector3(0, h * 0.3, 0))
		else:
			# Close and from the side, so steps and swings read in profile.
			_camera.look_at_from_position(Vector3(0.6, h * 0.9, h * 2.4), Vector3(0, h * 0.45, 0))
	elif GALLERY_SEQUENCES.has(String(_gallery["kind"])):
		# The whole roster, low from the front.
		_camera.look_at_from_position(Vector3(0, 7.5, 15.0), Vector3(0, 0.8, 0.6))
	if String(_gallery["kind"]) == "mist":
		_mist.seek(t, not opts.has("mist-quick"))
		_camera.fov = 50.0 + _mist.fov_offset()
		_mist.drive_camera()
	_gallery["frame"] = int(_gallery["frame"]) + 1
	if int(_gallery["frame"]) >= 4:  # let a few frames render first
		var shot := get_viewport().get_texture().get_image()
		if shot == null:  # headless: no pixels, but the posing still runs (and --anim-dump prints)
			shot = Image.create(8, 8, false, Image.FORMAT_RGB8)
		if opts.has("anim-dump"):
			_gallery_dump(t)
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


## The gallery's Combo stills: each fighter's element accents (ElementFx) as
## its hits would have thrown them up to fraction t of the whole Combo, aged
## to that moment.
func _gallery_combo_fx(animals: Array, spots: Array, t: float) -> void:
	_sig_fx.clear()
	_sig_fx.frozen = true
	var step := 1.0 / 30.0
	# Every fighter's strikes on one shared clock (advance() ages everything).
	var plans: Array[Dictionary] = []
	var until := 0.0
	for j in animals.size():
		var hits: Array = Rules.combo(String(animals[j])).get("hits", [])
		var strikes: Array[float] = []
		var total := 0.0
		for h: Dictionary in hits:
			strikes.append(total + float(h["startup"]))
			total += float(h["startup"]) + float(h["active"]) + float(h["recovery"])
		plans.append({"hits": hits, "strikes": strikes, "until": t * total, "fired": 0})
		until = maxf(until, t * total)
	var clock := 0.0
	while clock <= until + 0.0001:
		for j in animals.size():
			var plan := plans[j]
			var start := float(plan["until"]) - until  # each fighter's combo ends its moment together
			var hits: Array = plan["hits"]
			var strikes: Array[float] = plan["strikes"]
			var fired := int(plan["fired"])
			while fired < strikes.size() and strikes[fired] - start <= clock and strikes[fired] <= float(plan["until"]):
				var n := fired + 1
				var reach := float((hits[fired] as Dictionary)["range"])
				var spot := spots[j] as Vector3
				ElementFx.combo(_sig_fx, String(animals[j]), n, n == hits.size(), spot, Vector2(1, 0), reach)
				ElementFx.combo_hit(_sig_fx, String(animals[j]), spot + Vector3(reach + 0.3, 1.0, 0), n == hits.size())
				fired += 1
			plan["fired"] = fired
		_sig_fx.advance(step)
		clock += step


## --anim-dump: each gallery fighter's feet (in its own frame) and body, printed
## (to check stepping and stances without a window).
func _gallery_dump(t: float) -> void:
	for j in (_gallery["views"] as Array).size():
		var v := (_gallery["views"] as Array)[j] as Node3D
		var rig: Dictionary = v.get_meta("rig", {})
		var line := "[dump] %s %s t=%.2f" % [_gallery["kind"], (_gallery["animals"] as Array)[j], t]
		for part: String in ["leg_l", "leg_r", "foot_l", "foot_r"]:
			if rig.has(part):
				var n := (rig[part] as Array)[0] as Node3D
				var at := v.global_transform.affine_inverse() * n.global_transform * Vector3(0, -0.2, 0)
				line += " %s(%.2f,%.2f,%.2f)" % [part, at.x, at.y, at.z]
		var b := (v.get_node("Body") as Node3D).transform
		line += " body(%.2f,%.2f,%.2f)" % [b.origin.x, b.origin.y, b.origin.z]
		print(line)


## The gallery's moments side by side (a row of up to 3, wrapping), saved as one PNG.
func _gallery_sheet() -> void:
	var shots: Array = _gallery.get("shots", [])
	if shots.is_empty():
		return
	var first := shots[0] as Image
	var half := first.get_width() > 1000  # a small window's shots stay full size
	var w := first.get_width() / 2 if half else first.get_width()
	var h := first.get_height() / 2 if half else first.get_height()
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
			_gallery_near = float(m["near"])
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
		"recovery":
			# t: a fraction of the Recovery's pose, a metre up; its puff of air on the first moment.
			var at := spot + Vector3(0, 1.0, 0)
			_pose(view, at, side, Fighter.State.KNOCKBACK, Rules.RECOVERY_HITSTUN + t * Rules.RECOVERY_POSE_TIME,
				0.0, 0.0, animal, 0.0, false, Vector3(Rules.RECOVERY_SPEED, Rules.RECOVERY_LIFT, 0))
			FighterAnim.recovery(view, t)
			if t <= 0.0 and not view.has_meta("recovery_puffed"):
				view.set_meta("recovery_puffed", true)
				_fx.air_burst(at + Vector3(0, float(view.get_meta("h", 2.0)) * 0.45, 0), Vector3(side.x, 0, side.y))
		"combo", "combofx":
			# t: a fraction of the whole Combo, its three hits back to back.
			var hits: Array = Rules.combo(animal).get("hits", [])
			var total := 0.0
			for h: Dictionary in hits:
				total += float(h["startup"]) + float(h["active"]) + float(h["recovery"])
			var st := t * total
			var n := 1
			for h: Dictionary in hits:
				var len := float(h["startup"]) + float(h["active"]) + float(h["recovery"])
				if st < len or n == hits.size():
					break
				st -= len
				n += 1
			_pose(view, spot, side, Fighter.State.COMBO, st, 0.0, 0.0, animal, 0.0, false, Vector3.ZERO, -1.0, n)
		"sigfx":
			_pose(view, spot, side, Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		"smash", "smash_corner":
			_pose(view, spot, Vector2(0.4, 1).normalized(), Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		"mist":
			_pose(view, spot, Vector2(-spot.x, -spot.z).normalized(), Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, 0.0)
		_:
			var sig := Rules.signature(animal)
			var dur := float(sig.get("time", 0.5)) + float(sig.get("stomp_time", 0.0))
			var pos := spot
			match String(sig.get("kind", "")):
				"buff":
					_pose(view, spot, side, Fighter.State.NORMAL, 0.0, 0.0, 0.0, animal, dur * (1.0 - t))
					return
				"burrow":
					dur += float(sig.get("chord_time", 0.0))  # Power Chord: the burrow, then the chord
				"leap":
					var st := t * dur
					pos.y = Rules.GRAVITY * dur * 0.5 * st - Rules.GRAVITY * st * st * 0.5
				"bounce":
					pos.y = FighterAnim.bounce_height(animal, t * dur)
				"flurry":
					# Pouch Punch's bound (Fighter._flurry_step).
					var st := t * dur
					var c := float(sig.get("crouch", 0.0))
					var ht := float(sig.get("hop_time", 0.0))
					if ht > 0.0 and st > c and st < c + ht:
						pos.y = 0.5 * Rules.GRAVITY * (st - c) * (c + ht - st)
				"flap":
					dur = 2.0 * float(sig.get("lift", 8.0)) / Rules.GRAVITY
					var st := t * dur
					pos.y = maxf(0.0, float(sig.get("lift", 8.0)) * st - Rules.GRAVITY * st * st * 0.5)
			_pose(view, pos, side, Fighter.State.SIGNATURE, t * dur, 0.0, 0.0, animal, 0.0)


## A gallery sequence at time t: the state, clock, charge, velocity, facing and height a match would give.
func _gallery_moment(animal: String, kind: String, t: float) -> Dictionary:
	var top := float(Rules.archetype(Rules.archetype_of(animal))["speed"]) * Rules.trait_mod(animal, "speed")
	var m := {"state": Fighter.State.NORMAL, "st": t, "charge": 0.0, "vel": Vector3.ZERO, "facing": Vector2(1, 0), "y": 0.0,
		"near": 99.0}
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
		"strafe":
			# Facing the camera and sidestepping across it, as when circling an opponent.
			m["facing"] = Vector2(0, 1)
			m["vel"] = Vector3(top * float(opts.get("anim-speed", "0.45")) * smoothstep(0.0, 0.3, t), 0, 0)
		"backpedal":
			m["facing"] = Vector2(0, 1)
			m["vel"] = Vector3(0, 0, -top * float(opts.get("anim-speed", "0.45")) * smoothstep(0.0, 0.3, t))
		"stance":
			# Standing about calm (it fidgets), then an opponent steps in close at 2 s.
			m["facing"] = Vector2(0.5, 1).normalized()
			m["near"] = 9.0 if t < 2.0 else 1.5
		"charge":
			# A full wind-up, held.
			m["state"] = Fighter.State.CHARGING
			m["charge"] = minf(1.0, t / 0.9)
		"hit":
			if t >= 0.25 and t < 0.85:
				var k := (t - 0.25) / 0.6
				m["state"] = Fighter.State.KNOCKBACK
				m["st"] = t - 0.25
				m["vel"] = Vector3(-9.0 * (1.0 - k), 0, 0)
				m["y"] = 0.9 * sin(PI * k)
	return m


## --screenshot <dir>: save a frame 2s, 6s and 12s into each match (debugging).
## --shot-burst T[,N]: instead, N frames (default 8) a fifteenth of a second apart
## from T seconds in, once a fighter is on the move (fighters walking through the
## match camera), then quit.
## Boss Rush (--screenshot): a shot a moment after the boar's big beats, a few of each.
var _arrive_shot := 1.6  ## the countdown time of the next arrival screenshot
var _arrive_imgs: Array = []  ## [countdown time, Image] taken, saved once the fight is on


func _queue_boss_shot(kind: String) -> void:
	var plan := {"boar_windup": [1.0, 3], "boar_crash": [0.6, 3], "boss_defeated": [1.4, 1], "boss_win": [1.0, 1],
		"boar_hit": [0.15, 2], "ai_telegraph": [0.5, 8], "ai_fire": [0.9, 8], "ai_sweep": [0.9, 12], "ai_overheat": [1.0, 2],
		"ai_phase": [0.4, 2], "ai_parry": [0.05, 3], "speech_shot": [0.0, 2], "ai_interlude": [1.2, 2], "ai_taunt": [0.9, 6],
		"ai_shot_hit": [0.04, 4], "ai_big_%d" % AiBoss.Pattern.WALL: [1.2, 3], "ai_big_%d" % AiBoss.Pattern.LOCK: [0.45, 3],
		"ai_big_%d" % AiBoss.Pattern.LOAD: [1.0, 2], "ai_big_%d" % AiBoss.Pattern.UNDO: [1.2, 2],
		"ai_big_%d" % AiBoss.Pattern.ADS: [1.0, 2], "ai_part_break": [0.3, 3], "ai_power_out": [0.8, 2],
		"ai_ads": [0.6, 3], "ai_ctrl_z": [0.05, 2], "ai_desperation": [1.5, 2], "ai_tiles": [1.4, 2],
		"ai_tile_gone": [0.5, 2], "ai_firewall": [0.6, 2], "ai_unplug": [0.2, 3], "ai_channel": [0.8, 3],
		"ai_shutdown": [1.6, 1], "ai_shutdown_late": [3.6, 1], "ai_restore": [0.6, 1],
		"octopus_practice": [0.7, 4], "octopus_swing": [0.12, 3], "octopus_clash": [0.3, 3], "octopus_heave": [0.6, 2],
		"octopus_heave_pull": [1.5, 2], "octopus_ink": [0.4, 2], "octopus_stunned": [0.8, 2], "octopus_rage": [0.3, 1],
		"octopus_tink": [0.25, 2], "octopus_crab_out": [1.6, 3], "octopus_crab_hit": [0.2, 2], "octopus_tee_up": [0.8, 2],
		"octopus_fore": [0.35, 2], "octopus_barrel_returned": [0.25, 2], "octopus_back_nine": [1.0, 2],
		"octopus_taunt": [1.0, 4], "octopus_lesson": [0.0, 2], "octopus_ink_pool": [1.5, 2],
		"octopus_sweep_windup": [0.9, 2], "octopus_slam_windup": [0.8, 2], "octopus_grab_windup": [0.7, 2], "octopus_grab": [0.6, 2],
		"octopus_chip_aim": [0.4, 2], "octopus_wave_warn": [0.6, 2], "octopus_ink_spit": [0.5, 3], "octopus_goalie": [0.12, 2],
		"octopus_barrel_swat": [0.1, 2], "octopus_defeated": [0.35, 1], "boss_hit_hard": [0.07, 4], "boss_hit_full": [0.07, 3], "octopus_barrel_smash": [0.25, 2], "octopus_tongue": [1.6, 2],
		"dragon_dive_windup": [1.0, 3], "dragon_dive": [0.3, 2], "dragon_crash": [1.2, 3], "dragon_liftoff": [0.8, 2],
		"dragon_tail_windup": [0.8, 2], "dragon_tail_sweep": [0.3, 2], "dragon_bolt": [0.4, 2], "dragon_puff_windup": [1.0, 1], "dragon_rage": [0.3, 1],
		"dragon_whisker_break": [0.2, 1], "dragon_grab": [0.2, 1], "dragon_imp_windup": [0.8, 3], "dragon_imp_orb": [0.5, 3],
		"dragon_pearl_sunk": [0.3, 3], "dragon_wave": [0.7, 3], "dragon_lock": [0.6, 2], "dragon_dash_windup": [0.55, 3], "dragon_dash": [0.3, 3],
		"nian_shadow": [0.3, 4], "nian_pose": [0.1, 3], "nian_flinch": [0.5, 2], "nian_string_cut": [0.4, 3],
		"nian_cut_snap": [0.12, 3], "nian_string_hit": [0.04, 3], "ringout": [0.7, 2],
		"nian_rage": [0.6, 1], "nian_lash_warn": [0.6, 2], "nian_collapse": [0.8, 1], "nian_eye": [1.5, 1], "nian_routine": [0.5, 3], "nian_lie": [0.05, 2], "nian_jerk_warn": [0.3, 6],
		"firecracker_hit": [0.25, 2], "curtain_warn": [0.9, 2], "curtain_sweep": [0.4, 2],
		"puppet_rim_crack": [2.7, 2],
		"golf_fu_fly_1": [0.9, 2], "golf_fu_fly_2": [1.7, 2], "golf_fu_fly_3": [2.6, 2], "golf_fu_arrow": [0.15, 4],
		"golf_fu_here": [0.8, 3], "golf_fu_here_streak": [0.3, 2], "front_runner": [0.8, 2]}
	if not plan.has(kind):
		return
	var n := int(_boss_shot_tags.get(kind, 0))
	if n >= int(plan[kind][1]):
		return
	_boss_shot_tags[kind] = n + 1
	_boss_shots.append([_match_time + float(plan[kind][0]), "%s_%d" % [kind, n + 1]])


func _maybe_screenshot() -> void:
	# Boss Rush: the Boss's arrival through the first countdown, a frame every 0.12 s from the mist's tearing.
	# (Kept in memory and saved once the fight is on, so the countdown doesn't hitch.)
	if opts.has("screenshot") and _boss_view != null and _arrive_shot < 3.2:
		var ph := int(latest.get("ph", -1))
		if ph == RoundSim.Phase.COUNTDOWN and float(latest.get("pt", 0.0)) >= _arrive_shot:
			_arrive_imgs.append([float(latest["pt"]), get_viewport().get_texture().get_image()])
			_arrive_shot = float(latest["pt"]) + 0.06
		elif ph != RoundSim.Phase.COUNTDOWN and not _arrive_imgs.is_empty():
			for shot: Array in _arrive_imgs:
				(shot[1] as Image).save_png("%s/leapingtiger_arrive_%.2f.png" % [String(opts["screenshot"]), float(shot[0])])
			_arrive_imgs.clear()
			_arrive_shot = 99.0
	for i in range(_boss_shots.size() - 1, -1, -1):
		if _match_time >= float(_boss_shots[i][0]):
			var bp := "%s/leapingtiger_%s.png" % [String(opts["screenshot"]), String(_boss_shots[i][1])]
			get_viewport().get_texture().get_image().save_png(bp)
			print("[client] screenshot saved to %s" % bp)
			_boss_shots.remove_at(i)
	if opts.has("screenshot") and opts.has("shot-burst"):
		var spec := String(opts["shot-burst"]).split(",")
		if _burst_next < 0.0:
			_burst_next = float(spec[0])
		var walking := _burst_taken > 0
		for id: int in _views:
			walking = walking or FighterMotion.of(_views[id] as Node3D).speed > 2.0
		if _match_time >= _burst_next and walking:
			_burst_taken += 1
			_burst_next = _match_time + 1.0 / 15.0
			var bpath := "%s/leapingtiger_walk_%d.png" % [String(opts["screenshot"]), _burst_taken]
			get_viewport().get_texture().get_image().save_png(bpath)
			print("[client] screenshot saved to %s" % bpath)
			if _burst_taken >= (int(spec[1]) if spec.size() > 1 else 8):
				get_tree().quit()
		return
	if opts.has("screenshot") and _wake_shot_at >= 0.0 and _match_time >= _wake_shot_at:
		_wake_shot_at = -1.0
		_wake_shots += 1
		var wake_path := "%s/leapingtiger_wake_%d.png" % [String(opts["screenshot"]), _wake_shots]
		get_viewport().get_texture().get_image().save_png(wake_path)
		print("[client] screenshot saved to %s" % wake_path)
	if opts.has("screenshot") and _twist_shot_from >= 0.0 and _twist_shots < TWIST_SHOT_TIMES.size() \
			and _match_time >= _twist_shot_from + TWIST_SHOT_TIMES[_twist_shots]:
		_twist_shots += 1
		var twist_path := "%s/leapingtiger_twist_%d.png" % [String(opts["screenshot"]), _twist_shots]
		get_viewport().get_texture().get_image().save_png(twist_path)
		print("[client] screenshot saved to %s" % twist_path)
	if opts.has("screenshot") and not _cut_shots.is_empty() and _match_time >= _cut_shots[0]:
		_cut_shots.pop_front()
		_cut_shots_taken += 1
		var cut_path := "%s/leapingtiger_cut_%d.png" % [String(opts["screenshot"]), _cut_shots_taken]
		get_viewport().get_texture().get_image().save_png(cut_path)
		print("[client] screenshot saved to %s" % cut_path)
	if opts.has("screenshot") and not _dribble_shots.is_empty() and _match_time >= _dribble_shots[0]:
		_dribble_shots.pop_front()
		_dribble_shots_taken += 1
		var dribble_path := "%s/leapingtiger_dribble_%d.png" % [String(opts["screenshot"]), _dribble_shots_taken]
		get_viewport().get_texture().get_image().save_png(dribble_path)
		print("[client] screenshot saved to %s" % dribble_path)
	# --shot-times A,B,...: the plain shots at these match times instead (debugging).
	var due: Array[float] = [2.0, 6.0, 12.0]
	if opts.has("shot-times"):
		due.clear()
		for at: String in String(opts["shot-times"]).split(","):
			due.append(float(at))
	if not opts.has("screenshot") or _shots_taken >= due.size():
		return
	if _match_time < due[_shots_taken]:
		return
	_shots_taken += 1
	var path := "%s/leapingtiger_%d.png" % [String(opts["screenshot"]), _shots_taken]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


## Whether this Match is Gongball (its dribble button is live), from the synced hazard.
func _in_gongball() -> bool:
	return _hazard is GongGolf and not (_hazard is GolfFu)


## Whether this fighter is dribbling the Gongball with its dribble button held (look only).
func _dribbling(id: int) -> bool:
	return _hazard is GongGolf and not (_hazard is GolfFu) and (_hazard as GongGolf).dribbling(id)


## parry_window: how long this fighter's parry is live (its trait included).
## animal and sig_buff: for how its signature looks. vel: its velocity, for the
## Dodge roll's direction. victory_t: seconds into its victory dance, or < 0.
## Body animation beyond squash and the club is FighterAnim's (look only).
func _pose(view: Node3D, pos: Vector3, facing: Vector2, state: int, state_time: float, charge: float, parry_window: float,
		animal: String, sig_buff: float, spinning := false, vel := Vector3.ZERO, victory_t := -1.0, combo_hit := 0,
		ledge_cooldown := 0.0, respawn_protection := 0.0) -> void:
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
	elif state == Fighter.State.COMBO:
		pose_key += ":%d" % combo_hit  # each hit of a Combo its own pose
	elif scurrying:
		pose_key += ":scurry"
	var dribbling := bool(view.get_meta("dribbling", false)) and state == Fighter.State.NORMAL
	if dribbling:
		pose_key += ":dribble"
	var motion := FighterMotion.of(view)
	motion.near = _gallery_near if not _gallery.is_empty() else _nearest_opponent(view)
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
	var now := LookTime.now()
	if view.has_meta("sig_moment_at"):  # seconds since a server-timed Signature moment (Lily-Za's smack)
		view.set_meta("sig_moment", now - float(view.get_meta("sig_moment_at")))
	for w: Dictionary in view.get_meta("wiggles", []) as Array:
		var ph := now * float(w["speed"]) + float(w["phase"])
		var k := sin(ph) if String(w["kind"]) == "sway" else pow(maxf(0.0, sin(ph)), 16.0)
		(w["node"] as Node3D).rotation = (w["rot"] as Vector3) + (w["axis"] as Vector3) * float(w["amp"]) * k
	# Flash while knocked back.
	var flash := Color.BLACK
	if state == Fighter.State.KNOCKBACK:
		flash = Color(0.55, 0.55, 0.55)
	elif state == Fighter.State.LEDGE:
		flash = Color(0.1, 0.3, 0.2)  # steady jade glow shows ledge protection
	elif state == Fighter.State.PARRY and state_time <= parry_window:
		flash = Color(0.6, 0.5, 0.1)  # gold glow: the parry window is open
	elif state == Fighter.State.SIGNATURE and state_time < Rules.sig_iframes(animal):
		# Untouchable start-up: a quick pale-jade shimmer that fades into the signature's glow.
		var k := 1.0 - state_time / maxf(0.01, Rules.sig_iframes(animal))
		flash = Color(0.1, 0.35, 0.55).lerp(Color(0.55, 0.75, 0.65), k * (0.75 + 0.25 * sin(state_time * 90.0)))
	elif state == Fighter.State.SIGNATURE and state_time <= Rules.sig_armor_until(animal):
		flash = Color(0.2, 0.38, 0.55)  # Armor: the signature's blue glow, a touch brighter
	elif state == Fighter.State.SIGNATURE:
		flash = Color(0.1, 0.35, 0.55)  # blue glow: a signature
	elif sig_buff > 0.0:
		flash = Color(0.1, 0.3, 0.5) * (0.6 + 0.4 * sin(sig_buff * 20.0))
	if ledge_cooldown > 0.0:
		# A gentle white pulse signals that grabbing the ledge is unavailable.
		var pulse := (0.5 + 0.5 * sin(now * TAU * 1.2)) * 0.16 * GameSettings.current().flash_scale()
		flash += Color(pulse, pulse, pulse, 0.0)
	if respawn_protection > 0.0001:
		var white := 0.27 + 0.67 * GameSettings.current().flash_scale() * (0.5 + 0.5 * cos(respawn_protection * TAU * 3.0))
		flash = Color(white, white, white)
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
	elif dribbling:
		# Gongball's held dribble: the Club down at the ball, nudging it along.
		angle = -12.0 + 10.0 * sin(motion.clock * 10.0)
		tilt = -1.05
	var club: Node3D = view.get_node("Club")
	club.visible = not (state == Fighter.State.SWING and now < float(view.get_meta("staff_until", -1.0)))
	club.rotation = Vector3(tilt, deg_to_rad(angle), 0.0)
	club.position = Vector3(0, float(view.get_meta("club_y")) * squash.y, 0)

	# Whole-body moves: the victory dance, a Signature, a Combo hit, the Dodge roll, the Scurry.
	if victory_t >= 0.0:
		FighterAnim.victory(view, animal, victory_t)
	elif state == Fighter.State.SIGNATURE:
		FighterAnim.signature(view, animal, state_time)
	elif state == Fighter.State.PROJECTILE:
		FighterAnim.projectile(view, animal, state_time)
	elif state == Fighter.State.COMBO:
		FighterAnim.combo(view, animal, maxi(1, combo_hit), state_time)
	elif state == Fighter.State.FLASH_CUT or state == Fighter.State.FLASH_CUT_RECOVERY:
		FighterAnim.flash_cut(view, state == Fighter.State.FLASH_CUT, state_time)
	elif state == Fighter.State.LEDGE:
		# Reach up toward the rim; the model stays attached to the hanging fighter.
		FighterAnim.body(view, Vector3.ZERO, Vector3(-0.15, 0, 0))
		FighterAnim.arms(view, 2.2, 0.2, 2.2, 0.2)
		FighterAnim.wings(view, 1.0)
		club.visible = false
	elif state == Fighter.State.DODGE:
		var p := clampf(state_time / (Rules.DODGE_TIME * Rules.trait_mod(animal, "dodge_time")), 0.0, 1.0)
		FighterAnim.dodge(view, p, view.transform.basis.inverse() * Vector3(vel.x, 0.0, vel.z), animal)
	elif scurrying:
		FighterAnim.scurry(view, now)
	else:
		# Walk, run and breathe; lean into the swing, set for the parry, recoil from a hit.
		motion.body(view, state, vel, twist, squash)
		if Rules.horn_is_club(animal):
			# Her horn thrust on top of the walk, before finish() plants her hooves
			# and cross-fades the pose.
			_horn_swing_pose(view, state, state_time, charge, spinning, parry_window)
	motion.finish(view)
	if Rules.horn_is_club(animal):
		club.visible = false  # no Club in her hands: her horn is her Club
		_horn_glint(view, animal, state, state_time, combo_hit, spinning)
	view.rotation.y += _lotus_spin(view)
	FighterFace.of(view).update(view, animal, state, state_time, charge, victory_t, _anim_dt, _anim_still)
	if Rules.signature(animal).get("kind", "") == "beam":
		_horn_beam_look(view, animal, state, state_time)


## A Fighter whose horn is its Club, on top of its walk or stance: charging
## draws the head back (the Body rocks back), a Swing stabs the horn forward
## and tosses it up, a Parry raises it high.
func _horn_swing_pose(view: Node3D, state: int, state_time: float, charge: float, spinning: bool,
		parry_window: float) -> void:
	var dip := 0.0
	var thrust := 0.0
	if state == Fighter.State.CHARGING:
		dip = 0.3 * ease(charge, -1.6)
		thrust = 0.08 * charge
	elif state == Fighter.State.SWING and not spinning:
		var p := clampf(state_time / Rules.SWING_RECOVERY, 0.0, 1.0)
		var stab := sin(PI * minf(1.0, p * 1.8))
		dip = -0.5 * stab + 0.35 * smoothstep(0.5, 1.0, p) * (1.0 - smoothstep(0.85, 1.0, p))
		thrust = -0.25 * stab
	elif state == Fighter.State.PARRY:
		dip = 0.45 if state_time <= parry_window else -0.1
	else:
		return
	FighterAnim.horn(view, dip, 0.0, thrust)


## The glint along her horn as a Swing or a Combo poke lands (look only): a
## bright tapering streak from the horn's point straight out to her reach, so
## players see the 1.9 m her horn strikes at, though the horn itself is short.
## A spin shows its reach with its ring instead.
func _horn_glint(view: Node3D, animal: String, state: int, state_time: float, combo_hit: int, spinning: bool) -> void:
	var k := 0.0  # 0 hidden .. 1 full
	var reach := float(Rules.archetype(Rules.archetype_of(animal))["reach"]) * Rules.trait_mod(animal, "reach")
	if state == Fighter.State.SWING and not spinning:
		k = 1.0 - smoothstep(HORN_GLINT_TIME * 0.4, HORN_GLINT_TIME, state_time)
	elif state == Fighter.State.COMBO and combo_hit >= 1 and combo_hit < Rules.combo_hits(animal):
		var h := Rules.combo_hit(animal, combo_hit)
		var at := state_time - float(h["startup"])
		reach = float(h["range"])  # like a Swing's reach: to the target's edge
		k = smoothstep(-0.03, 0.0, at) * (1.0 - smoothstep(HORN_GLINT_TIME * 0.4, HORN_GLINT_TIME, at))
	var glint := view.get_node_or_null("HornGlint") as Node3D
	var tip := FighterAnim.horn_tip(view)
	if k <= 0.001 or tip == Vector3.INF:
		if glint != null:
			glint.visible = false
		return
	if glint == null:
		glint = Node3D.new()
		glint.name = "HornGlint"
		view.add_child(glint)
		for i in 2:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(1, 1, 1, 0.9) if i == 0 else Color(SigFx.RAINBOW[0], 0.55)
			# A unit-long cone along -Z from the origin, thin at the far end.
			var w := 0.05 if i == 0 else 0.12
			var cone := _part(glint, _cyl(w * 0.15, w, 1.0), m, Vector3(0, 0, -0.5), Vector3(-PI / 2, 0, 0))
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var star := _part(glint, _sphere(0.05), glint.get_child(0).get("material_override") as Material, Vector3.ZERO)
		star.name = "Star"
	glint.visible = true
	glint.position = tip
	var length := maxf(0.2, reach - absf(tip.z))
	var w := 0.6 + 0.4 * k
	glint.scale = Vector3(w, w, 1.0)
	for i in 2:
		var cone := glint.get_child(i) as Node3D
		cone.scale = Vector3(1, length, 1)  # (the cone's own Y is the glint's -Z)
		cone.position = Vector3(0, 0, -length * 0.5)
		((cone as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = (0.9 if i == 0 else 0.55) * k
	var star := glint.get_node("Star") as Node3D
	star.position = Vector3(0, 0, -length)
	star.scale = Vector3.ONE * (0.6 + 0.8 * k) / w


## Princess Sparkle's Horn Beam while it fires (look only, from her synced state,
## so it stops the moment a Parry or a strike ends it): six pastel bands and a
## white core from her horn along her facing, out to its reach, shimmering, with
## its sound looping under it ("unicorn_beam_loop").
func _horn_beam_look(view: Node3D, animal: String, state: int, state_time: float) -> void:
	var s := Rules.signature(animal)
	var into := state_time - float(s["windup"])
	var on := state == Fighter.State.SIGNATURE and into >= 0.0 and into < float(s["beam_time"])
	var beam := view.get_node_or_null("HornBeam") as Node3D
	if not on:
		if beam != null:
			beam.visible = false
		return
	var reach := float(s["range"])
	if beam == null:
		beam = Node3D.new()
		beam.name = "HornBeam"
		view.add_child(beam)
		var bands: Array[Color] = [Color.WHITE]
		bands.append_array(SigFx.RAINBOW)
		for i in bands.size():
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(bands[i], 0.95 if i == 0 else 0.7)
			var ring := 0.0 if i == 0 else TAU * float(i - 1) / float(bands.size() - 1)
			var off := Vector3(cos(ring), sin(ring), 0) * (0.0 if i == 0 else 0.11)
			var band := _part(beam, _cyl(0.06 if i == 0 else 0.07, 0.06 if i == 0 else 0.07, reach), m,
				off + Vector3(0, 0, -reach * 0.5), Vector3(PI / 2, 0, 0))
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.visible = true
	# From the point of her horn, level along her facing, out to the lane's end.
	var tip := FighterAnim.horn_tip(view)
	if tip == Vector3.INF:
		tip = Vector3(0, float(view.get_meta("head_top", 1.8)) * 0.86, -float(view.get_meta("r", 0.55)) * 0.9)
	beam.position = tip
	var grow := clampf(into / 0.08, 0.0, 1.0)
	var fade := 1.0 - smoothstep(float(s["beam_time"]) - 0.12, float(s["beam_time"]), into)
	var shimmer := 1.0 + 0.25 * sin(state_time * 55.0)
	beam.scale = Vector3(shimmer * fade, shimmer * fade, grow * maxf(0.1, reach + minf(tip.z, 0.0)) / reach)
	beam.rotation.z = state_time * 6.0  # the bands twist round the core
	# One loop for every beam: at her own player's level while hers fires, else quieter.
	var yours: bool = view == _views.get(my_id)
	var frame := Engine.get_process_frames()
	if yours:
		_own_beam_frame = frame
	if yours or frame - _own_beam_frame > 1:
		_sfx.play_loop("unicorn_beam_loop", 0.15, -6.0 if yours else -9.0)


## Metres from view to the nearest fighter on another side (its stance tightens
## as they close in; FighterMotion.near). Cheap: a handful of views, no allocation.
func _nearest_opponent(view: Node3D) -> float:
	var best := 99.0
	var side := int(view.get_meta("side", -1))
	for id: int in _views:
		var o := _views[id] as Node3D
		if o == view or not o.visible or int(o.get_meta("side", -2)) == side:
			continue
		best = minf(best, Vector2(o.position.x - view.position.x, o.position.z - view.position.z).length())
	return best


## Golf-Fu's HUD over the course, each frame after the camera is placed: the
## off-screen arrow for the own ball and the hole map with every ball and
## fighter, from what is drawn this frame (the client only reads the sim).
func _golf_fu_hud(delta: float) -> void:
	var course := _hazard as GolfFu
	var ph := int(latest.get("ph", -1))
	var shown: bool = course != null and in_match and _director == null and (latest.get("boss", []) as Array).is_empty()
	var own_ball := course.ball_for(my_id) if shown else null
	var holed := bool((latest.get("fu", {}) as Dictionary).get("holed", false))
	if me != null:
		_ball_arrow.set_look(_color_of(my_id), me.animal)
	var ball_at := _drawn_ball(course, own_ball) if own_ball != null else Vector3.ZERO
	var arrow_was := _ball_arrow.is_showing()
	_ball_arrow.track(_camera, ball_at, _own_pos,
		own_ball != null and me != null and ph == RoundSim.Phase.FIGHT and not holed
		and own_ball.pos.y > GolfFuBallWatch.HIDDEN_Y, delta)
	if opts.has("screenshot") and shown:
		if _ball_arrow.is_showing() and not arrow_was:
			_queue_boss_shot("golf_fu_arrow")
	if _golf_hud_test and _ball_arrow.is_showing() and not arrow_was:
		print("[golf-hud] arrow shown: own ball %d m away" % roundi(Vector2(ball_at.x - _own_pos.x, ball_at.z - _own_pos.z).length()))
		if ph == RoundSim.Phase.COUNTDOWN and float(latest.get("pt", 9.0)) < 0.3 and not _boss_shot_tags.has("fly_r%d" % _round):
			_boss_shot_tags["fly_r%d" % _round] = 1  # the flyover, once a Round
			for k in ["golf_fu_fly_1", "golf_fu_fly_2", "golf_fu_fly_3"]:
				_queue_boss_shot(k)
	if shown and _golf_hud_demo_lantern() and opts.has("screenshot") and not _boss_shot_tags.has("demo_lantern"):
		_boss_shot_tags["demo_lantern"] = 1
		_queue_boss_shot("front_runner")
	_hole_map.set_hole(_arena_id if shown else "", course.layout() if shown else {})
	_hole_map.visible = shown and _hole_map.has_map() and ph != RoundSim.Phase.OVER
	if not _hole_map.visible:
		return
	_hole_map.place(_hud.get_rect())
	var marks: Array = []
	for id: int in course.balls:
		var shot := course.ball_for(id)
		if shot.pos.y > -3.0:  # not sunk or fallen away (a Dunk)
			marks.append([GolfFuHoleMap.Mark.BALL, Vector2(shot.pos.x, shot.pos.z), _color_of(id), id == my_id, false])
	for fa: Array in latest["f"]:
		var id := int(fa[0])
		var state := int(fa[9])
		if state == Fighter.State.FALLING or state == Fighter.State.OUT or not _views.has(id):
			continue
		var at := _own_pos if id == my_id and me != null else (_views[id] as Node3D).position
		var leading := me.front_runner if id == my_id and me != null else int(fa[15]) & 64 != 0
		marks.append([GolfFuHoleMap.Mark.FIGHTER, Vector2(at.x, at.z), _color_of(id), id == my_id, leading])
	_hole_map.set_marks(marks)


## A Golf-Fu ball's centre as drawn (the hole's view eases it; else from the sim).
func _drawn_ball(course: GolfFu, shot: GongBall) -> Vector3:
	var targets: Dictionary = _arena_view.get("ball_targets") if _arena_view != null else {}
	var node := targets.get(shot.id) as Node3D
	if node != null and node.is_inside_tree():
		return node.global_position
	return Vector3(shot.pos.x, course.ground_height(shot.pos) + shot.pos.y + Rules.GONG_BALL_RADIUS, shot.pos.z)


## After each snapshot: the balls moved somewhere else (GolfFuBallWatch, from
## confirmed events only) get their "your ball went HERE" moment (BallMovedFx);
## the own ball's off-screen arrow pulses.
func _golf_fu_moves(course: GolfFu) -> void:
	var at := {}
	for id: int in course.balls:
		at[id] = course.ball_for(id).pos
	_ball_watch.watch(at)
	for m: Array in _ball_watch.take():
		_ball_went_here(course, int(m[0]), m[1], m[2])


## The "your ball went HERE" moment for one moved ball (from, to: on the floor).
func _ball_went_here(course: GolfFu, id: int, from: Vector2, to: Vector2) -> void:
	if _arena_view == null:
		return
	if not is_instance_valid(_ball_moved) or _ball_moved.get_parent() != _arena_view:
		_ball_moved = BallMovedFx.new()
		_arena_view.add_child(_ball_moved)
	_ball_moved.moved(Vector3(from.x, course.ground_height(Vector3(from.x, 0, from.y)), from.y),
		Vector3(to.x, course.ground_height(Vector3(to.x, 0, to.y)), to.y), _color_of(id), id == my_id)
	if id == my_id:
		_ball_arrow.pulse()
		_sfx.play("ui_click", -10.0, 1.4)  # a soft tick: quiet enough not to stack
		if _golf_hud_test:
			if _hud_test_step == 2:
				_hud_test_step = 3
			print("[golf-hud] HERE: own ball moved %.1f m to (%.1f, %.1f)" % [from.distance_to(to), to.x, to.y])
		if opts.has("screenshot"):
			_queue_boss_shot("golf_fu_here_streak")
			_queue_boss_shot("golf_fu_here")


## --golf-hud-demo (debug builds only, look only): in a Golf-Fu fight the own
## fighter wears the Front-runner's lantern from GOLF_HUD_DEMO_LANTERN s, to see
## it without waiting for a 15 m lead.
const GOLF_HUD_DEMO_LANTERN := 6.0


func _golf_hud_demo_lantern() -> bool:
	return _golf_hud_demo and _hazard is GolfFu and float(latest.get("ft", 0.0)) >= GOLF_HUD_DEMO_LANTERN


## --golf-hud-test (debug builds only, with --bot; tests/client/golf_fu_hud_live.sh):
## the own golfer plays a scripted Proving Ground instead of the bot brain, to
## drive the real HERE and arrow paths. Putts, at full charge unless said, from
## GOLF_HUD_TEST_STAND m behind the ball once it is at rest:
## 0. along the first Leg to beside its rail-less stretch, charged just to get there;
## 1. off that stretch into the gap between the Plank and the Bridge: a real
##    Dunk, put back by the sim's confirmed events (the HERE moment);
## 2. (waiting for it to come back) 3. back up the Leg toward the tee, full,
##    then standing still while it rolls off screen (the arrow).
const GOLF_HUD_TEST_AIMS: Array[Vector2] = [Vector2(30.0, -1.5), Vector2(-0.1, -12.0), Vector2.ZERO, Vector2(0.0, 2.5)]
const GOLF_HUD_TEST_GAP := 1  ## the putt whose aim is a world (x, z) spot, not path (s, across)
const GOLF_HUD_TEST_STAND := 1.3  ## m behind the ball to swing from
var _golf_hud_demo := false
var _golf_hud_test := false
var _hud_test_step := 0
var _hud_test_since := 0.0
var _hud_test_from := Vector2.INF  ## where the ball was when the last putt was let go


func _golf_hud_test_input(f: InputFrame) -> void:
	var course := _hazard as GolfFu
	if course == null or me == null or int(latest.get("ph", -1)) != RoundSim.Phase.FIGHT:
		return
	var shot := course.ball_for(my_id)
	if shot == null:
		return
	var ft := float(latest.get("ft", 0.0))
	if _hud_test_step == 2 and ft - _hud_test_since > 6.0:
		print("[golf-hud] no Dunk came of the putt into the gap (ball at %.1f, %.1f, %.1f)" % [shot.pos.x, shot.pos.y, shot.pos.z])
		_hud_test_step = 3
	if _hud_test_step == 2 or _hud_test_step >= GOLF_HUD_TEST_AIMS.size():
		return
	var spec := course.layout()
	var aim: Vector2 = GOLF_HUD_TEST_AIMS[_hud_test_step]
	var goal := aim if _hud_test_step == GOLF_HUD_TEST_GAP else GolfFu.path_point(spec, aim.x, aim.y)
	var ball := Vector2(shot.pos.x, shot.pos.z)
	var at := Vector2(me.pos.x, me.pos.z)
	var dir := ball.direction_to(goal)
	f.aim = dir
	if me.state == Fighter.State.CHARGING:
		if _hud_test_from.is_finite() and ft - _hud_test_since < 0.3:
			return  # just let go: still charging in the prediction for a tick or two
		# Let go at full charge, or (the first putt) at the charge that just gets there.
		var want := 0.98 if _hud_test_step != 0 else clampf(BotBrain._golf_gentle(me, ball.distance_to(goal)), 0.05, 0.98)
		f.swing = me.charge < want
		if not f.swing:
			print("[golf-hud] putt %d let go toward (%.1f, %.1f) from ball (%.1f, %.1f)" % [_hud_test_step,
				goal.x, goal.y, ball.x, ball.y])
			_hud_test_step += 1
			_hud_test_since = ft
			_hud_test_from = ball
		return
	if _hud_test_from.is_finite() and ball.distance_to(_hud_test_from) < 1.0 and ft - _hud_test_since < 4.0:
		return  # the last putt has not sent the ball off yet
	var stand := ball - dir * GOLF_HUD_TEST_STAND
	if at.distance_to(stand) > 0.3:
		f.move = at.direction_to(stand)
	elif me.state == Fighter.State.NORMAL and shot.vel.length() < 0.05 and ft - _hud_test_since > 0.5:
		f.swing = true


## Golf-Fu's Front-runner lantern over this fighter's head (FrontRunnerLantern).
func _front_runner_look(view: Node3D, on: bool, delta: float) -> void:
	var lantern := view.get_node_or_null("FrontRunnerLantern") as FrontRunnerLantern
	if lantern == null:
		return
	lantern.set_lit(on)
	lantern.update(view.global_position, delta, not view.visible or _director != null)


## A fighter is built from primitives: the animal's body, a sash in the
## player's slot colour, and the animal's club. Front is -Z.
func _make_view(id: int) -> Node3D:
	var color := _color_of(id)
	var root := build_fighter_model(_animal_of(id), color)
	root.set_meta("side", _team_of(id) if _teams_on() else id)
	if _teams_on():
		root.add_child(TeamStyle.make_ring(float(Rules.archetype(Rules.archetype_of(_animal_of(id)))["radius"]), _team_of(id)))
	var tag := NameTag.new()
	root.add_child(tag)
	tag.setup(_tag_name(id), Rules.title_of(_animal_of(id)), color, float(root.get_meta("head_top")), _slot_of(id))
	tag.visible = _director == null  # a trailer shot shows no name tags
	var lantern := FrontRunnerLantern.new()
	root.add_child(lantern)
	lantern.setup(float(root.get_meta("head_top")))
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
	# The Blender-built model (FighterGlb) unless asked for the code model
	# (--model-variant <animal>:code) or its .glb is missing or won't load.
	var glb := FighterGlb.variant_for(opts, animal)
	match animal if glb == "" else "":
		"":
			head_top = FighterGlb.build_body(body, animal, glb, color, fur)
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
		"unicorn":
			head_top = _build_unicorn(body, r, h, fur)
		_:
			head_top = _build_panda(body, r, h, fur)
	root.set_meta("fur", fur)
	for m in fur:
		(m as StandardMaterial3D).emission_enabled = true
		(m as StandardMaterial3D).emission = Color.BLACK

	# Kung fu sash in the player's colour: a belt knotted at the front-left, its two
	# ends hanging and swaying. A builder can move it (body meta "sash": y, r).
	# (A Blender model brings its own sash, in materials FighterGlb colours: body meta "sash_built".)
	var sash_at: Dictionary = body.get_meta("sash", {})
	if not bool(body.get_meta("sash_built", false)) and bool(sash_at.get("girth", false)):
		# A four-legged Fighter wears it as a girth round her barrel, knotted on top.
		var gy := float(sash_at["y"])
		var gr := float(sash_at["r"]) * 1.05
		var band := _mat(color)
		_part(body, _cyl(gr, gr, 0.16), band, Vector3(0, gy, 0), Vector3(PI / 2, 0, 0))
		_part(body, _torus(gr * 0.97, gr * 1.04), _mat(color.darkened(0.25)), Vector3(0, gy, 0.07), Vector3(PI / 2, 0, 0))
		_part(body, _sphere(0.1), band, Vector3(0, gy + gr, 0), Vector3.ZERO, Vector3(1.2, 0.8, 1.0))
	elif not bool(body.get_meta("sash_built", false)):
		var sash: Dictionary = sash_at
		var sy := float(sash.get("y", h * 0.32))
		var sr := float(sash.get("r", r * 1.04))
		var cloth := _mat(color)
		_part(body, _cyl(sr, sr, 0.15), cloth, Vector3(0, sy, 0))
		_part(body, _torus(sr * 0.97, sr * 1.03), _mat(color.darkened(0.25)), Vector3(0, sy - 0.07, 0))
		var knot := Vector3(-sr * 0.5, sy, -sr * 0.87)
		_part(body, _sphere(0.1), cloth, knot, Vector3.ZERO, Vector3(1.1, 0.95, 0.8))
		var ends := _wiggle(body, knot + Vector3(0, -0.04, -0.02), Vector3(0, 0, 1), 0.12, 1.7)
		for k: float in [-1.0, 1.0]:
			_part(ends, _box(Vector3(0.1, 0.32, 0.025)), cloth, Vector3(k * 0.05, -0.15, -0.02), Vector3(-0.12, 0, k * 0.25))

	var club := Node3D.new()
	club.name = "Club"
	root.set_meta("club_y", h * 0.45)
	club.position = Vector3(0, h * 0.45, 0)
	root.add_child(club)
	# A Fighter whose horn is its Club holds nothing: the "Club" node stays
	# empty (the animation may still pose it), and the horn is part of the Body.
	var held := "" if Rules.horn_is_club(animal) else String(Rules.animal(animal)["club"])
	var build := "none" if held == "" else (held if glb == "" else "")
	match build:
		"none":
			pass  # the horn, already on the Body
		"":
			FighterGlb.build_club(club, animal, glb, reach)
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
	if glb == "" and held != "":
		FighterDetail.club(club, held, reach)
	if animal == "duck" and not (body.get_meta("rig", {}) as Dictionary).has("canopy"):
		_umbrella_canopy(body, club, reach)  # (a Blender umbrella brings its own canopy)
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
	root.set_meta("quadruped", FighterAnim.QUADRUPEDS.has(animal))  # forelegs on the arm pivots (FighterAnim.arms)
	# Her horn's point at rest, in the Body's space (the glint and the Horn Beam start there).
	var tip := body.find_child("horn_tip", true, false) as Node3D
	if tip != null:
		var at := Vector3.ZERO
		var n: Node3D = tip
		while n != null and n != body:
			at = n.transform * at
			n = n.get_parent() as Node3D
		root.set_meta("horn_tip", at)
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
	# The face's moving parts (FighterFace), dizzy stars over the head, then the
	# still parts baked into a few meshes (ModelKit.merge).
	FighterFace.settle(body)
	root.set_meta("face_rig", body.get_meta("face_rig", {}))
	FighterFace.stars(root, head_top, r * 0.75)
	ModelKit.merge(root, animal if glb == "" else "%s:%s" % [animal, glb], h)  # each model its own bake cache
	return root


## Returns the height of the top of the head.
## Master Bao, the dumpling-loving monk: a round belly over a low belt, a saffron robe over
## one shoulder, a mala of beads, and a steamed bun he can't take his eyes off.
func _build_panda(body: Node3D, r: float, h: float, fur: Array) -> float:
	var white := _mat(Color("f7f4ec"))
	var black := _mat(Color("2b2a30"))
	var saffron := _mat(Color("e58a2a"))
	fur.append(white)
	fur.append(black)
	fur.append(saffron)
	var torso_h := h * 0.62
	_part(body, _capsule(r, torso_h), white, Vector3(0, torso_h * 0.5, 0))
	# The belly, round and proud above the belt; the belt sits low, sumo style.
	_part(body, _sphere(r * 0.8), white, Vector3(0, h * 0.37, -r * 0.3), Vector3.ZERO, Vector3(1.08, 1.0, 1.0))
	_part(body, _sphere(r * 0.07), _mat(Color("d9d2c4")), Vector3(0, h * 0.34, -r * 1.08))  # navel
	body.set_meta("sash", {"y": h * 0.17, "r": r * 1.04})
	# Black yoke over the shoulders and black arms and legs: the panda's mark from above.
	var yoke_c := Vector3(0, torso_h - r * 0.62, r * 0.04)
	var yoke_s := Vector3(1.1, 0.66, 1.06)
	_part(body, _sphere(r * 0.98), black, yoke_c, Vector3.ZERO, yoke_s)
	var arms := _arms(body, r, h, black, 0.36)
	_legs(body, _sphere(r * 0.38), black, Vector3(r * 0.5, r * 0.24, -r * 0.18), r * 0.6, Vector3.ZERO, Vector3(1, 0.8, 1.2))
	# A saffron robe slung over the left shoulder and round under the right arm.
	_part(body, _torus(r * 0.9, r * 1.04), saffron, Vector3(0, h * 0.43, -r * 0.04), Vector3(0.12, 0, 0.62), Vector3(1.04, 1.2, 1.1))
	# A mala of dark beads, draped over the yoke, with a jade bead at the front.
	_draped_beads(body, _mat(Color("6b3a1f")), _mat(Color("3f9a6c")), yoke_c, r * 0.98, yoke_s, 22, r * 0.065, 0.85, 1.12)
	# Head: big, round and soft.
	var hr := r * 0.86
	var c := Vector3(0, torso_h + hr * 0.4, 0)
	_part(body, _sphere(hr), white, c, Vector3.ZERO, Vector3(1.08, 0.96, 1.0))
	_pair(body, _sphere(hr * 0.3), black, Vector3(hr * 0.74, c.y + hr * 0.68, 0.04), Vector3.ZERO, Vector3(1, 1, 0.65))
	# Drooping eye patches, with big shining eyes looking down at the bun.
	for side: float in [-1.0, 1.0]:
		_facing(body, _sphere(hr * 0.25), black, _on(c, hr * 0.97, side * 0.37, 0.05), _dir(side * 0.37, 0.05),
			Vector3(1.0, 1.45, 0.45), side * 0.55)
	_face(body, c, hr, 0.37, 0.08, 0.13, {"look": Vector2(-0.55, -0.5), "out": 1.0, "skin": black, "brow": black,
		"brow_up": 1.7, "brow_w": 0.8, "tilt": Vector2(-0.2, -0.2)})
	_pair(body, _sphere(hr * 0.12), _mat(Color("f2a0a0")), _on(c, hr * 0.96, 0.6, -0.25), Vector3.ZERO, Vector3(1, 0.6, 0.5))
	var mc := _on(c, hr * 0.78, 0, -0.32)
	var mr := hr * 0.33
	_part(body, _sphere(mr), white, mc, Vector3.ZERO, Vector3(1.25, 0.85, 1.0))
	_facing(body, _sphere(hr * 0.11), black, _on(mc, mr, 0, 0.42), _dir(0, 0.42), Vector3(1.3, 0.85, 0.8))
	# A wide happy grin, mouth open (there's a bun coming).
	var tongue := _mat(Color("e9747f"))
	var mouth := FighterFace.mouth(body, _on(mc, mr, 0, -0.28), _dir(0, -0.28), mr * 0.95, white, tongue)
	_open_mouth(mouth, mc, mr * 1.0, -0.28, mr * 0.95, 0.55, white, tongue)
	# The bun, in the left paw.
	var axis := Basis.from_euler(Vector3(0, 0, -0.3)) * Vector3.UP
	var paw := -axis * (h * 0.36 + r * 0.18) + Vector3(0, r * 0.08, -r * 0.3)
	var bun := _mat(Color("fbf3e2"))
	_part(arms[0], _sphere(r * 0.27), bun, paw, Vector3.ZERO, Vector3(1, 0.78, 1))
	_part(arms[0], _cyl(0.0, r * 0.13, r * 0.14), bun, paw + Vector3(0, r * 0.22, 0))
	FighterDetail.panda(body, r, h, {"c": c, "hr": hr, "white": white, "black": black,
		"tassel": yoke_c + Vector3(0, 0, -r * 1.08)})
	return c.y + hr * 0.98


## Returns the height of the top of the cap.
## Captain Salmon, the gruff old fisherman: a captain's cap, a scowl and a scar, a wicker creel
## with a tail sticking out on his back, and rubber boots.
func _build_bear(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("6a4127"))
	var tan := _mat(Color("caa06e"))
	var dark := _mat(Color("1c1412"))
	fur.append(coat)
	fur.append(tan)
	var t := _trunk(body, r, h, coat, 0.7, 0.8)
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	# Grizzly shoulder hump and a pale belly.
	_part(body, _sphere(r * 0.62), coat, Vector3(0, h * 0.6, r * 0.38), Vector3.ZERO, Vector3(1.35, 0.8, 1.0))
	_part(body, _sphere(r * 0.62), tan, Vector3(0, h * 0.36, -r * 0.46), Vector3.ZERO, Vector3(1.0, 1.25, 0.85))
	_arms(body, r, h, coat, 0.38)
	# Rubber boots with a turned-down top.
	var boot := _mat(Color("37503a"))
	var hips := _legs(body, _cyl(r * 0.3, r * 0.32, r * 0.5), boot, Vector3(r * 0.48, r * 0.25, -r * 0.15), r * 0.6)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot := Vector3(side * r * 0.48, 0, -r * 0.15) - hips[i].position
		_part(hips[i], _sphere(r * 0.32), boot, foot + Vector3(0, r * 0.08, -r * 0.14), Vector3.ZERO, Vector3(1, 0.5, 1.35))
		_part(hips[i], _cyl(r * 0.35, r * 0.35, r * 0.1), _mat(Color("2a3c2c")), foot + Vector3(0, r * 0.5, 0))
	# A rope over the shoulder, holding the creel on his back.
	var rope := _mat(Color("c9b083"))
	_part(body, _torus(r * 0.9, r * 1.0), rope, Vector3(0, h * 0.47, 0), Vector3(0, 0, -0.65), Vector3(1.05, 1.0, 1.12))
	var wicker := _mat(Color("b88a4c"))
	var weave := _mat(Color("8a6232"))
	var creel := Vector3(0, h * 0.44, r * 1.02)
	_part(body, _box(Vector3(r * 0.95, r * 0.8, r * 0.5)), wicker, creel)
	for k: float in [-0.25, 0.05, 0.3]:
		_part(body, _box(Vector3(r * 0.98, r * 0.06, r * 0.53)), weave, creel + Vector3(0, k * r, 0))
	_part(body, _box(Vector3(r * 1.0, r * 0.08, r * 0.55)), weave, creel + Vector3(0, r * 0.42, 0))
	# A fish tail sticking out of the creel.
	var fish := _mat(Color("d7826a"))
	_part(body, _sphere(r * 0.16), fish, creel + Vector3(r * 0.15, r * 0.5, 0), Vector3.ZERO, Vector3(0.6, 1.4, 0.6))
	_pair(body, _box(Vector3(r * 0.05, r * 0.3, r * 0.2)), fish, creel + Vector3(r * 0.15, r * 0.78, 0), Vector3(0, 0, 0.5))
	# Head: a long tan muzzle with a big nose, small grumpy eyes under heavy brows.
	_pair(body, _sphere(hr * 0.28), coat, Vector3(hr * 0.78, c.y + hr * 0.55, 0.05))
	_pair(body, _sphere(hr * 0.15), tan, Vector3(hr * 0.8, c.y + hr * 0.56, -hr * 0.12))
	var mc := _on(c, hr * 0.62, 0, -0.32)
	var mr := hr * 0.46
	_part(body, _sphere(mr), tan, mc, Vector3.ZERO, Vector3(1.08, 0.82, 1.1))
	_facing(body, _sphere(hr * 0.19), dark, _on(mc, mr * 1.05, 0, 0.42), _dir(0, 0.42), Vector3(1.3, 0.8, 0.9))
	var mouth := FighterFace.mouth(body, _on(mc, mr * 1.04, 0, -0.42), _dir(0, -0.42), mr * 0.9, tan)
	_stroke(mouth, dark, mc, mr * 1.04, -0.42, 0.42, -0.42, -0.16, 0.022, 0.03)
	_face(body, c, hr, 0.36, 0.2, 0.11, {"brow": dark, "tilt": Vector2(0.55, 0.45), "brow_w": 1.6,
		"lid": 0.4, "lid_mat": coat, "lid_roll": 0.25})
	_scar(body, _mat(Color("e8c79d")), c, hr, Vector3(-0.4, 0.22, -0.88), hr * 0.75, 0.35)
	# The captain's cap: a white crown over a navy band, a black peak and a gold anchor badge.
	var navy := _mat(Color("1f2a44"))
	var cap := c + Vector3(0, hr * 0.62, hr * 0.02)
	_part(body, _cyl(hr * 0.8, hr * 0.8, hr * 0.32), navy, cap, Vector3(-0.12, 0, 0))
	_part(body, _cyl(hr * 0.98, hr * 0.84, hr * 0.26), _mat(Color("f2efe6")), cap + Vector3(0, hr * 0.27, -hr * 0.04),
		Vector3(-0.12, 0, 0), Vector3(1, 1, 1.05))
	_part(body, _sphere(hr * 0.62), _mat(Color("15151a")), cap + Vector3(0, -hr * 0.12, -hr * 0.72), Vector3(-0.3, 0, 0),
		Vector3(1.05, 0.12, 0.62))
	var gold := _metal(Color("e3b44a"))
	var badge := cap + Vector3(0, hr * 0.02, -hr * 0.82)
	_part(body, _box(Vector3(hr * 0.05, hr * 0.24, 0.03)), gold, badge)
	_part(body, _box(Vector3(hr * 0.2, hr * 0.05, 0.03)), gold, badge + Vector3(0, hr * 0.07, 0))
	_part(body, _torus(hr * 0.07, hr * 0.11), gold, badge + Vector3(0, -hr * 0.1, 0), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.5))
	FighterDetail.bear(body, r, h, {"c": c, "hr": hr, "coat": coat, "tan": tan})
	return cap.y + hr * 0.45


## Returns the height of the top of the plume.
## Iron Horn, the armoured temple guard: an iron-banded horn, a bronze helmet with a red plume, a polished
## heart-mirror on his chest, red lacquered pauldrons and skirt plates, a stern glare.
func _build_rhino(body: Node3D, r: float, h: float, fur: Array) -> float:
	var hide := _mat(Color("8f877c"))
	var fold := _mat(Color("78706a"))
	var horn := _mat(Color("efe6d2"))
	var dark := _mat(Color("1c1a18"))
	var bronze := _metal(Color("b98a45"))
	var lacquer := _mat(Color("a32c26"))
	var gold := _metal(Color("e0b84e"))
	fur.append(hide)
	fur.append(fold)
	fur.append(lacquer)
	var torso_h := h * 0.68
	_part(body, _capsule(r, torso_h), hide, Vector3(0, torso_h * 0.5, 0))
	_arms(body, r, h, hide, 0.36)
	_legs(body, _cyl(r * 0.3, r * 0.34, r * 0.5), fold, Vector3(r * 0.5, r * 0.25, -r * 0.2), r * 0.6)
	# The heart-mirror: a round polished bronze plate on the chest, rimmed in gold.
	var chest := Vector3(0, h * 0.47, -r * 0.92)
	_part(body, _cyl(r * 0.36, r * 0.36, 0.06), bronze, chest, Vector3(PI / 2 + 0.12, 0, 0))
	_part(body, _torus(r * 0.33, r * 0.4), gold, chest + Vector3(0, 0, -0.01), Vector3(PI / 2 + 0.12, 0, 0))
	_part(body, _sphere(r * 0.08), gold, chest + Vector3(0, 0, -0.04))
	# Red lacquered pauldrons studded with gold: wide shoulders from above.
	_pair(body, _sphere(r * 0.46), lacquer, Vector3(r * 0.82, h * 0.6, 0), Vector3(0, 0, -0.35), Vector3(1, 0.55, 1.15))
	_pair(body, _torus(r * 0.36, r * 0.44), gold, Vector3(r * 0.86, h * 0.6 - r * 0.02, 0), Vector3(0, 0, -0.35),
		Vector3(1.1, 1, 1.25))
	for dz: float in [-0.25, 0.0, 0.25]:
		_pair(body, _sphere(r * 0.065), gold, Vector3(r * 0.9, h * 0.6 + r * 0.22, dz * r))
	# Skirt plates hanging below the belt.
	for i in 5:
		var a := (float(i) - 2.0) * 0.55
		var n := Vector3(sin(a), 0, -cos(a))
		var at := n * r * 1.02 + Vector3(0, h * 0.2, 0)
		_part(body, _box(Vector3(r * 0.44, h * 0.15, 0.06)), lacquer, at, Vector3(-0.18, -a, 0))
		_part(body, _box(Vector3(r * 0.46, 0.03, 0.07)), gold, at - Vector3(0, h * 0.075, 0) + n * 0.012, Vector3(-0.18, -a, 0))
	# Low, long head pushed forward, a big front horn and a small one behind it.
	var hr := r * 0.62
	var c := Vector3(0, torso_h * 0.92, -r * 0.75)
	_part(body, _sphere(hr), hide, c, Vector3.ZERO, Vector3(0.95, 0.88, 1.45))
	var tip := _horn(body, horn, c + Vector3(0, hr * 0.38, -hr * 1.05), hr * 0.32, hr * 1.35, -0.45)
	var hd := Vector3(0, cos(-0.45), sin(-0.45))
	for k: float in [0.12, 0.3]:
		_part(body, _cyl(hr * 0.32 * (1.0 - k) + 0.012, hr * 0.32 * (1.0 - k) + 0.012, hr * 0.1), _metal(Color("5a5f68")),
			c + Vector3(0, hr * 0.38, -hr * 1.05) + hd * hr * 1.35 * k, Vector3(-0.45, 0, 0))
	_horn(body, horn, c + Vector3(0, hr * 0.68, -hr * 0.42), hr * 0.2, hr * 0.6, -0.2)
	_pair(body, _sphere(hr * 0.08), _mat(Color("4a4440")), c + Vector3(hr * 0.24, -hr * 0.12, -hr * 1.36), Vector3.ZERO,
		Vector3(1, 0.6, 0.6))
	# Helmet over the back of the head, ears poking out, a red plume on top.
	var helm := c + Vector3(0, hr * 0.32, hr * 0.45)
	_part(body, _sphere(hr * 0.98), bronze, helm, Vector3.ZERO, Vector3(1.04, 0.78, 1.05))
	_part(body, _torus(hr * 0.86, hr * 1.04), gold, helm + Vector3(0, -hr * 0.08, 0), Vector3(-0.15, 0, 0), Vector3(1.02, 1.4, 1.0))
	_pair(body, _cyl(0.0, hr * 0.22, hr * 0.5), hide, Vector3(hr * 0.85, c.y + hr * 0.55, c.z + hr * 0.45), Vector3(0, 0, -0.9))
	var plume := helm + Vector3(0, hr * 0.78, 0)
	_part(body, _cyl(hr * 0.06, hr * 0.12, hr * 0.3), gold, plume)
	var tassel := _wiggle(body, plume + Vector3(0, hr * 0.15, 0), Vector3(1, 0, 0), 0.12, 1.6)
	var red := _mat(Color("d8332b"))
	_part(tassel, _sphere(hr * 0.3), red, Vector3(0, hr * 0.12, hr * 0.06), Vector3(0.5, 0, 0), Vector3(1, 0.8, 1.4))
	_part(tassel, _sphere(hr * 0.22), red, Vector3(0, hr * 0.02, hr * 0.42), Vector3(0.9, 0, 0), Vector3(0.9, 0.7, 1.6))
	# Small eyes in a stern glare, and a grim set mouth.
	_face(body, c + Vector3(0, 0, -hr * 0.45), hr, 0.62, 0.12, 0.13, {"brow": dark, "tilt": Vector2(0.6, 0.6),
		"brow_w": 1.5, "lid": 0.35, "lid_mat": hide, "lid_roll": 0.3})
	var mouth := FighterFace.mouth(body, Vector3(0, c.y - hr * 0.5, c.z - hr * 1.27), Vector3(0, -0.35, -1).normalized(),
		hr * 0.62, hide)
	_pair(mouth, _box(Vector3(hr * 0.34, 0.03, 0.03)), dark, Vector3(hr * 0.24, c.y - hr * 0.48, c.z - hr * 1.25), Vector3(0, 0, 0.3))
	FighterDetail.rhino(body, r, h, {"c": c, "hr": hr, "hide": hide, "fold": fold, "helm": helm})
	return maxf(tip, plume.y + hr * 0.5)


## Returns the height of the top of the hat.
## Lao Heffalump, the wise old master: a straw hat, long drooping white brows over kind half-shut
## eyes, a wisp of beard, gold-ringed tusks and a plain ochre robe.
func _build_elephant(body: Node3D, r: float, h: float, fur: Array) -> float:
	var skin := _mat(Color("8f9aab"))
	var pink := _mat(Color("dca6a6"))
	var ivory := _mat(Color("f3eee0"))
	var gold := _metal(Color("d9ad45"))
	var robe := _mat(Color("b07a3c"))
	var snow := _mat(Color("f7f5ef"))
	fur.append(skin)
	fur.append(pink)
	fur.append(robe)
	var t := _trunk(body, r, h, skin, 0.7, 0.8)
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	_arms(body, r, h, skin, 0.36)
	_legs(body, _cyl(r * 0.3, r * 0.34, r * 0.5), skin, Vector3(r * 0.5, r * 0.25, -r * 0.2), r * 0.6)
	# The robe: a long flared skirt and a crossed collar.
	_part(body, _cyl(r * 1.02, r * 1.16, h * 0.36), robe, Vector3(0, h * 0.27, 0))
	_part(body, _torus(r * 0.6, r * 0.78), robe, Vector3(0, h * 0.62, -r * 0.05), Vector3(-0.35, 0, 0), Vector3(1, 1.4, 1))
	body.set_meta("sash", {"y": h * 0.38, "r": r * 1.07})
	# Huge flat ears fanned out to the sides, the elephant's mark from above; they flap slowly.
	var rad := hr * 0.98
	for side: float in [-1.0, 1.0]:
		var ear := _wiggle(body, Vector3(side * hr * 0.55, c.y + hr * 0.05, hr * 0.1), Vector3(0, side, 0), 0.16, 1.4)
		var rt := Vector3(PI / 2 - 0.4, -0.45 * side, 0)
		var n := Basis.from_euler(rt) * Vector3.UP
		var at := Vector3(side * hr * 0.6, 0, hr * 0.15)
		_part(ear, _cyl(rad, rad, 0.06), skin, at, rt, Vector3(1, 1, 1.1))
		_part(ear, _cyl(rad * 0.74, rad * 0.74, 0.02), pink, at - n * 0.035, rt, Vector3(1, 1, 1.1))
	# Trunk curling forward, and two tusks ringed with gold.
	var trunk_root := Vector3(0, c.y - hr * 0.1, -hr * 0.8)
	var trunk := Node3D.new()
	trunk.position = trunk_root
	body.add_child(trunk)
	_rig(body, "trunk", trunk)
	var trunk_pts: Array[Vector3] = [trunk_root, Vector3(0, c.y - hr * 0.75, -hr * 1.12),
		Vector3(0, c.y - hr * 1.3, -hr * 1.22), Vector3(0, c.y - hr * 1.55, -hr * 1.55)]
	_chain(trunk, skin, _shift(trunk_pts, -trunk_root), hr * 0.26, hr * 0.15)
	_part(trunk, _torus(hr * 0.1, hr * 0.17), _mat(Color("7d889a")), trunk_pts[3] - trunk_root, Vector3(-1.0, 0, 0))
	var tusk_rot := Vector3(-2.3, 0, 0)
	var tusk_at := Vector3(hr * 0.38, c.y - hr * 0.6, -hr * 1.0)
	_pair(body, _cyl(0.0, hr * 0.09, hr * 0.7), ivory, tusk_at, tusk_rot)
	var down := Basis.from_euler(tusk_rot) * Vector3.DOWN
	_pair(body, _torus(hr * 0.06, hr * 0.11), gold, tusk_at + down * hr * 0.18, tusk_rot)
	# Kind half-shut eyes under long white brows that droop past the face.
	_face(body, c, hr, 0.42, 0.18, 0.12, {"lid": 0.5, "lid_mat": skin, "lid_roll": -0.2, "look": Vector2(0, -0.3)})
	for side: float in [-1.0, 1.0]:
		var bp := FighterFace.brow_pivot(body, _on(c, hr, side * 0.4, 0.38), _dir(side * 0.4, 0.38), side, hr * 0.12)
		for k in 8:
			var u := k / 7.0
			var at := _on(c, hr * (1.0 + 0.03 * u), side * lerpf(0.2, 0.62, u), 0.44 - 0.28 * u * u) + Vector3(side * u * u * hr * 0.22, 0, 0)
			var tuft := _part(bp, _sphere(hr * lerpf(0.11, 0.06, u)), snow, Vector3.ZERO, Vector3(0, 0, side * 0.6 * u), Vector3(1.3, 0.8, 0.85))
			tuft.transform = bp.transform.affine_inverse() * Transform3D(tuft.basis, at)
	# A kindly mouth tucked under the trunk.
	FighterFace.mouth(body, Vector3(0, c.y - hr * 0.5, -hr * 0.9), Vector3(0, -0.4, -1).normalized(), hr * 0.62, skin,
		pink, 0.5)
	FighterFace.rest_mouth(body, "smile")
	# A wisp of white beard below the trunk.
	_part(body, _cyl(hr * 0.16, 0.0, hr * 0.6), snow, Vector3(0, c.y - hr * 0.95, -hr * 0.72), Vector3(-0.25, 0, 0))
	FighterDetail.elephant(body, r, h, {"c": c, "hr": hr, "skin": skin, "snow": snow, "trunk_pts": trunk_pts})
	return _straw_hat(body, Vector3(0, c.y + hr * 0.8, hr * 0.05), hr * 1.6, hr * 0.7)


## Returns the height of the top of the head (ears included).
## Tig-Hu, the bouncy, boastful champion: a headband with streaming tails, a gold medal on his puffed
## chest, a lopsided smirk with one fang out, one brow up.
func _build_tiger(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("ec8a2a"))
	var white := _mat(Color("f7f0e4"))
	var black := _mat(Color("221c1a"))
	var pink := _mat(Color("e98d98"))
	fur.append(coat)
	fur.append(white)
	var t := _trunk(body, r, h, coat, 0.64, 0.88)
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	# A puffed-out chest.
	_part(body, _sphere(r * 0.72), coat, Vector3(0, h * 0.48, -r * 0.2), Vector3.ZERO, Vector3(1.15, 0.9, 0.95))
	_part(body, _sphere(r * 0.6), white, Vector3(0, h * 0.4, -r * 0.48), Vector3.ZERO, Vector3(1.0, 1.25, 0.78))
	# Stripes wrapping round the back and sides (not the white front).
	for st: Vector2 in [Vector2(0.19, 0.95), Vector2(0.41, 1.0), Vector2(0.5, 0.9)]:
		_hoop(body, black, Vector3(0, st.x * h, 0), r * st.y, -1.75, 1.75, 0.045 * r, r * 0.07)
	_arms(body, r, h, coat, 0.36)
	_legs(body, _sphere(r * 0.36), coat, Vector3(r * 0.5, r * 0.2, -r * 0.25), r * 0.6, Vector3.ZERO, Vector3(1, 0.7, 1.3))
	# The champion's medal on a red ribbon.
	var ribbon := _mat(Color("c62e2e"))
	var medal := Vector3(0, h * 0.44, -r * 1.02)
	_limb(body, ribbon, medal + Vector3(-r * 0.05, r * 0.08, 0), Vector3(-r * 0.4, h * 0.6, -r * 0.62), r * 0.05)
	_limb(body, ribbon, medal + Vector3(r * 0.05, r * 0.08, 0), Vector3(r * 0.4, h * 0.6, -r * 0.62), r * 0.05)
	_part(body, _cyl(r * 0.17, r * 0.17, 0.04), _metal(Color("f0c34a")), medal, Vector3(PI / 2 - 0.25, 0, 0))
	_part(body, _sphere(r * 0.07), _metal(Color("c99a2a")), medal + Vector3(0, 0, -0.025))
	# Head: round ears, white cheek puffs, a pink nose, stripes on the cheeks and brow.
	_pair(body, _sphere(hr * 0.28), coat, Vector3(hr * 0.66, c.y + hr * 0.72, 0.05), Vector3.ZERO, Vector3(1, 1, 0.6))
	_pair(body, _sphere(hr * 0.16), white, Vector3(hr * 0.66, c.y + hr * 0.72, -0.03), Vector3.ZERO, Vector3(1, 1, 0.4))
	_pair(body, _sphere(hr * 0.27), white, _on(c, hr * 0.78, 0.25, -0.34) - c + Vector3(0, c.y, 0), Vector3.ZERO,
		Vector3(1.05, 0.85, 1))
	_part(body, _sphere(hr * 0.24), white, _on(c, hr * 0.8, 0, -0.5))
	_facing(body, _sphere(hr * 0.12), pink, _on(c, hr * 1.04, 0, -0.18), _dir(0, -0.18), Vector3(1.3, 0.85, 0.7))
	for side: float in [-1.0, 1.0]:
		for k: float in [0.0, 1.0]:
			_stroke(body, black, c, hr * 1.0, side * (0.68 + 0.06 * k), side * 0.86, 0.02 - 0.2 * k, 0.0, 0.016)
	for z: float in [0.0, 0.3, 0.55]:
		var pts: Array[Vector3] = []
		for i in 5:
			var x := lerpf(-0.4, 0.4, i / 4.0) * (1.0 - 0.5 * z)
			pts.append(c + Vector3(x, sqrt(maxf(0.0, 1.0 - x * x - z * z)), z) * hr * 1.0)
		_chain(body, black, pts, 0.025, 0.025)
	_face(body, c, hr, 0.38, 0.18, 0.13, {"brow": black, "tilt": Vector2(0.45, -0.35), "lid": 0.3, "lid_mat": coat,
		"look": Vector2(0.3, 0)})
	# The smirk: one corner up, one fang out.
	var mouth := FighterFace.mouth(body, _on(c, hr * 1.02, 0, -0.55), _dir(0, -0.55), hr * 0.55, white, pink)
	_stroke(mouth, black, c, hr * 1.02, -0.26, 0.28, -0.55, 0.08, 0.02, 0.09)
	_part(mouth, _cyl(hr * 0.05, 0.0, hr * 0.16), white, _on(c, hr * 0.97, 0.2, -0.58) + Vector3(0, -hr * 0.06, 0))
	_headband(body, _mat(Color("fbf8f0")), c, hr, 0.62, hr * 1.5)
	_part(body, _sphere(hr * 0.1), _mat(Color("d2312b")), _on(c, hr * 0.92, 0, 0.62), Vector3.ZERO, Vector3(1, 1, 0.4))
	# Long tail with stripes and a black tip, swaying.
	var root := Vector3(0, h * 0.25, r * 0.85)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.35, 1.8)
	var tail: Array[Vector3] = [Vector3(0, h * 0.25, r * 0.85), Vector3(0, h * 0.15, r * 1.6),
		Vector3(0, h * 0.28, r * 2.2), Vector3(0, h * 0.42, r * 2.4)]
	tail = _shift(tail, -root)
	_chain(sway, coat, tail, 0.1, 0.08)
	_part(sway, _sphere(0.11), black, tail[3])
	_part(sway, _torus(0.08, 0.12), black, tail[1].lerp(tail[2], 0.5), Vector3(0.8, 0, 0))
	FighterDetail.tiger(body, r, h, {"c": c, "hr": hr, "coat": coat, "white": white, "black": black})
	return c.y + hr * 1.0


## Returns the height of the top of the tuft.
## Xiao Wukong, the little would-be Monkey King and trickster: a golden circlet, a red vest with gold trim, a wide cheeky grin
## and sideways eyes, and a stolen peach curled in his tail.
func _build_monkey(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("6e4a33"))
	var face := _mat(Color("f0d0a8"))
	var dark := _mat(Color("2a1a10"))
	var vest := _mat(Color("b8322a"))
	var gold := _metal(Color("e3b44a"))
	fur.append(coat)
	fur.append(face)
	fur.append(vest)
	var t := _trunk(body, r, h, coat, 0.64, 0.86)
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	# The vest over the shoulders, open down the front where the pale chest shows.
	_part(body, _capsule(r * 1.04, h * 0.42), vest, Vector3(0, h * 0.48, r * 0.02))
	_part(body, _sphere(r * 0.6), face, Vector3(0, h * 0.42, -r * 0.6), Vector3.ZERO, Vector3(0.75, 1.25, 0.7))
	for side: float in [-1.0, 1.0]:
		_limb(body, gold, Vector3(side * r * 0.42, h * 0.33, -r * 0.92), Vector3(side * r * 0.3, h * 0.6, -r * 0.82), r * 0.05)
	_arms(body, r, h, coat, 0.46)
	_legs(body, _sphere(r * 0.32), coat, Vector3(r * 0.5, r * 0.2, -r * 0.2), r * 0.6, Vector3.ZERO, Vector3(1, 0.7, 1.3))
	# Pale heart-shaped face, side ears.
	_part(body, _sphere(hr * 0.74), face, c + Vector3(0, -hr * 0.05, -hr * 0.42), Vector3.ZERO, Vector3(1.08, 0.95, 0.78))
	var mc := c + Vector3(0, -hr * 0.36, -hr * 0.78)
	var mr := hr * 0.4
	_part(body, _sphere(mr), face, mc, Vector3.ZERO, Vector3(1.25, 0.85, 0.9))
	_pair(body, _sphere(hr * 0.36), coat, Vector3(hr * 0.98, c.y + hr * 0.1, 0), Vector3.ZERO, Vector3(0.45, 1, 1))
	_pair(body, _sphere(hr * 0.23), face, Vector3(hr * 1.06, c.y + hr * 0.1, -0.02), Vector3.ZERO, Vector3(0.4, 1, 1))
	_pair(body, _sphere(hr * 0.06), dark, _on(mc, mr * 0.85, 0.16, 0.35) - mc + Vector3(0, mc.y, mc.z))
	_face(body, c + Vector3(0, 0, -hr * 0.1), hr, 0.32, 0.14, 0.14, {"brow": dark, "tilt": Vector2(0.35, -0.55),
		"look": Vector2(0.55, 0.1), "out": 0.98, "skin": face})
	# The grin: wide open, teeth showing, pulled up on one side.
	var tongue := _mat(Color("d9666e"))
	var mouth := FighterFace.mouth(body, _on(mc, mr, 0, -0.22), _dir(0, -0.22), mr * 1.0, face, tongue)
	_open_mouth(mouth, mc, mr * 1.0, -0.22, mr * 1.05, 0.48, face, tongue, 0.15, true)
	# Sun Wukong's golden circlet, and a tuft of hair sticking up.
	_part(body, _torus(hr * 0.9, hr * 1.02), gold, c + Vector3(0, hr * 0.42, 0), Vector3(0.1, 0, 0), Vector3(1, 1.5, 1))
	_pair(body, _sphere(hr * 0.09), gold, _on(c, hr * 1.03, 0.15, 0.46) - c + Vector3(0, c.y, 0))
	for k: float in [-1.0, 0.0, 1.0]:
		_part(body, _cyl(0.0, hr * 0.13, hr * 0.42), coat, c + Vector3(k * hr * 0.14, hr * 1.05, hr * 0.05),
			Vector3(-0.2, 0, -0.35 * k))
	# A long curled tail with a stolen peach in its curl.
	var root := Vector3(0, h * 0.18, r * 0.9)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.25, 1.5)
	var tail: Array[Vector3] = [Vector3(0, h * 0.18, r * 0.9), Vector3(r * 0.15, h * 0.12, r * 1.6), Vector3(r * 0.6, h * 0.16, r * 2.15),
		Vector3(r * 1.2, h * 0.24, r * 2.1), Vector3(r * 1.4, h * 0.34, r * 1.6), Vector3(r * 1.05, h * 0.42, r * 1.38)]
	_chain(sway, coat, _shift(tail, -root), 0.08, 0.065)
	var peach := tail[5] - root + Vector3(-r * 0.05, r * 0.3, 0)
	_part(sway, _sphere(r * 0.24), _mat(Color("f7a582")), peach)
	_part(sway, _sphere(r * 0.15), _mat(Color("ee6f6c")), peach + Vector3(r * 0.12, 0, -r * 0.08))
	_part(sway, _box(Vector3(r * 0.2, 0.02, r * 0.1)), _mat(Color("5c9a3a")), peach + Vector3(-r * 0.08, r * 0.23, 0), Vector3(0, 0.5, 0.4))
	FighterDetail.monkey(body, r, h, {"c": c, "hr": hr, "coat": coat, "face": face})
	return c.y + hr * 1.4


## Returns the height of the top of the plumes.
## Lady Lotus, the graceful dancer-sage: serenely shut eyes with long lashes, white
## brow feathers, a lotus flower pinned by her crest, a silk scarf with a jade disc.
func _build_crane(body: Node3D, r: float, h: float, fur: Array) -> float:
	var white := _mat(Color("f4f4f0"))
	var black := _mat(Color("25252b"))
	var red := _mat(Color("d42a2a"))
	var beak := _mat(Color("d9b54c"))
	fur.append(white)
	fur.append(black)
	# Egg-shaped body on thin legs, wings folded at the sides, black bustle behind.
	var by := h * 0.36
	_part(body, _sphere(r), white, Vector3(0, by, 0), Vector3.ZERO, Vector3(1, 1.15, 1.05))
	# Legs and wings hang on pivots (rig "leg_l"/"leg_r" at the hip, "wing_l"/"wing_r" at the shoulder).
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * r * 0.35, by * 0.75, 0)
		body.add_child(hip)
		_part(hip, _capsule(r * 0.08, by), black, Vector3(0, by * 0.3 - hip.position.y, 0))
		_part(hip, _sphere(r * 0.12), black, Vector3(0, by * 0.42 - hip.position.y, 0))  # the knee
		_part(hip, _sphere(r * 0.2), black, Vector3(0, 0.03 - hip.position.y, -r * 0.2), Vector3.ZERO, Vector3(0.8, 0.3, 1.6))
		_rig(body, "leg_l" if side < 0.0 else "leg_r", hip)
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * r * 0.45, by + r * 0.75, r * 0.05)
		body.add_child(shoulder)
		_part(shoulder, _sphere(r * 0.62), white, Vector3(side * r * 0.68, by + r * 0.42, r * 0.15) - shoulder.position,
			Vector3(0.3, 0, 0), Vector3(0.4, 0.68, 1.5))
		# Black flight feathers at the wing's tip, which show when it spreads.
		for k in 3:
			_part(shoulder, _sphere(r * 0.3), black, Vector3(side * r * 0.7, by + r * (0.32 - 0.1 * k), r * (0.75 + 0.12 * k))
				- shoulder.position, Vector3(0.3 + 0.15 * k, 0, 0), Vector3(0.3, 0.5, 1.3))
		_rig(body, "wing_l" if side < 0.0 else "wing_r", shoulder)
	_part(body, _sphere(r * 0.44), black, Vector3(0, by + r * 0.35, r * 0.95), Vector3(-0.4, 0, 0), Vector3(1.2, 0.7, 1.35))
	# Long black neck reaching up and forward, small white head, red crown, long beak.
	var hr := r * 0.38
	var head := Vector3(0, h * 1.1, -r * 0.8)
	var neck_base := Vector3(0, by + r * 0.85, -r * 0.35)
	_chain(body, black, [neck_base, Vector3(0, h * 0.86, -r * 0.55), head + Vector3(0, -hr * 0.4, hr * 0.1)], 0.11, 0.08)
	_part(body, _sphere(hr), white, head, Vector3.ZERO, Vector3(1, 0.95, 1.05))
	_part(body, _sphere(hr * 0.55), red, head + Vector3(0, hr * 0.74, 0.02), Vector3.ZERO, Vector3(1.05, 0.5, 1.15))
	_part(body, _cyl(0.0, hr * 0.3, hr * 2.5), beak, head + Vector3(0, -hr * 0.18, -hr * 2.0), Vector3(-PI / 2 - 0.08, 0, 0))
	# Shut, serene eyes and long white brow feathers drooping back past the head.
	_face(body, head, hr, 0.55, 0.15, 0.2, {"shut": 1.0, "out": 0.98, "skin": white})
	var snow := _mat(Color("ffffff"))
	for side: float in [-1.0, 1.0]:
		var a := _on(head, hr * 1.02, side * 0.5, 0.42)
		_chain(body, snow, [a, head + Vector3(side * hr * 0.9, hr * 0.35, hr * 0.1), head + Vector3(side * hr * 0.95, hr * 0.05, hr * 0.85),
			head + Vector3(side * hr * 0.8, -hr * 0.45, hr * 1.4)], hr * 0.11, hr * 0.05)
	# Lashes on the shut eyes, and a pink lotus pinned beside the crown.
	for side: float in [-1.0, 1.0]:
		var e := _on(head, hr * 1.02, side * 0.75, 0.1)
		for k in 3:
			_limb(body, black, e, e + Vector3(side * hr * (0.18 + 0.05 * k), -hr * (0.12 - 0.1 * k), hr * 0.05), hr * 0.025)
	var lotus := head + Vector3(-hr * 0.7, hr * 0.6, hr * 0.15)
	var petal := _mat(Color("f29abb"))
	for k in 6:
		var a := TAU * k / 6.0
		_part(body, _sphere(hr * 0.2), petal, lotus + Vector3(cos(a), 0.35, sin(a)) * hr * 0.2, Vector3(sin(a) * 0.7, 0, -cos(a) * 0.7),
			Vector3(0.6, 1.3, 0.35))
	_part(body, _sphere(hr * 0.12), _mat(Color("f2d04a")), lotus + Vector3(0, hr * 0.08, 0))
	# Three long crest plumes swept back from the crown, swaying.
	var plumes := _wiggle(body, head + Vector3(0, hr * 0.45, hr * 0.5), Vector3(0, 1, 0), 0.2, 1.2)
	for p: Vector3 in [Vector3(0, 0.12, 0.55), Vector3(0.1, 0.04, 0.44), Vector3(-0.1, 0.04, 0.44)]:
		_limb(plumes, black, Vector3.ZERO, p, 0.02)
	# A pale silk scarf round the neck with a jade disc, one end trailing back.
	var silk := _mat(Color("a9c4dc"))
	var scarf := neck_base.lerp(Vector3(0, h * 0.86, -r * 0.55), 0.4)
	_ring(body, silk, scarf, 0.14, 0.08)
	_part(body, _cyl(r * 0.14, r * 0.14, 0.03), _mat(Color("4fa07a")), scarf + Vector3(0, -0.12, -0.15), Vector3(PI / 2 - 0.3, 0, 0))
	var trail := _wiggle(body, scarf + Vector3(0, 0, 0.13), Vector3(0, 1, 0), 0.3, 2.2)
	_part(trail, _box(Vector3(0.12, 0.025, 0.6)), silk, Vector3(0, -0.13, 0.26), Vector3(0.45, 0, 0))
	FighterDetail.crane(body, r, h, {"head": head, "hr": hr, "white": white, "black": black})
	return head.y + hr * 1.0


## Returns the height of the top of the head (ears included).
## Roo-Roo, the bouncy kid boxer: wrapped fists up in guard, satin trunks a size
## too big, a towel round the neck, big eager eyes and a mouthguard grin.
func _build_kangaroo(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("b96a3c"))
	var cream := _mat(Color("eed5b2"))
	var dark := _mat(Color("1d1a1a"))
	var wrap := _mat(Color("f4efe4"))
	var satin := _mat(Color("4a3a9a"))
	fur.append(coat)
	fur.append(cream)
	fur.append(satin)
	var t := _trunk(body, r, h, coat, 0.62, 0.74, Vector3(0.95, 0.92, 1.12))
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	# Pouch, strong thighs in satin trunks, huge feet pointing forward and a thick tail behind.
	_part(body, _sphere(r * 0.55), cream, Vector3(0, h * 0.4, -r * 0.55), Vector3.ZERO, Vector3(1, 1.1, 0.7))
	_part(body, _sphere(r * 1.0), satin, Vector3(0, h * 0.22, 0), Vector3.ZERO, Vector3(1.12, 0.62, 1.05))
	_pair(body, _sphere(r * 0.46), satin, Vector3(r * 0.6, r * 0.62, 0.05), Vector3.ZERO, Vector3(0.85, 1.05, 1.15))
	_pair(body, _torus(r * 0.36, r * 0.44), wrap, Vector3(r * 0.62, r * 0.38, 0.05), Vector3.ZERO, Vector3(0.95, 1.4, 1.2))
	var feet := Node3D.new()  # rig "feet": both feet pivot at the heel, for kicks
	feet.position = Vector3(0, r * 0.16, r * 0.1)
	body.add_child(feet)
	_pair(feet, _capsule(r * 0.21, r * 2.0), coat, Vector3(r * 0.42, 0, -r * 0.78), Vector3(PI / 2, 0, 0))
	_rig(body, "feet", feet)
	# A white towel slung round the neck.
	_part(body, _torus(r * 0.5, r * 0.74), wrap, Vector3(0, h * 0.63, 0), Vector3(-0.2, 0, 0), Vector3(1, 1.6, 1))
	_pair(body, _box(Vector3(r * 0.24, r * 0.5, 0.05)), wrap, Vector3(r * 0.32, h * 0.53, -r * 0.7), Vector3(-0.25, 0, 0.1))
	# Forearms up in guard, the fists wrapped in cloth taped red at the wrist.
	var tape := _mat(Color("d23a32"))
	var arm_rot := Vector3(-0.7, 0, 0.2)
	var arm_at := Vector3(r * 0.6, h * 0.5, -r * 0.62)
	for side: float in [-1.0, 1.0]:
		# Each forearm on an elbow pivot (rig "arm_l"/"arm_r") so it can punch.
		var m := Vector3(side, 1, 1)
		var rot := Vector3(arm_rot.x, 0, arm_rot.z * side)
		var ax := Basis.from_euler(rot) * Vector3.UP
		var elbow := Node3D.new()
		elbow.position = arm_at * m - ax * h * 0.12
		body.add_child(elbow)
		_part(elbow, _capsule(r * 0.14, h * 0.24), coat, arm_at * m - elbow.position, rot)
		_part(elbow, _cyl(r * 0.16, r * 0.16, h * 0.07), wrap, arm_at * m + ax * h * 0.05 - elbow.position, rot)
		_part(elbow, _cyl(r * 0.17, r * 0.17, h * 0.02), tape, arm_at * m + ax * h * 0.02 - elbow.position, rot)
		_part(elbow, _sphere(r * 0.22), wrap, arm_at * m + ax * h * 0.14 - elbow.position, Vector3.ZERO, Vector3(1, 0.9, 1.1))
		_rig(body, "arm_l" if side < 0.0 else "arm_r", elbow)
		_boxing_glove(body, elbow, arm_at * m + ax * h * 0.14 - elbow.position, rot, ax, side, r,
			Vector3(0, h * 0.4, -r * 0.55) - (arm_at * m + ax * h * 0.14))
	_chain(body, coat, [Vector3(0, h * 0.3, r * 0.7), Vector3(0, h * 0.13, r * 1.7), Vector3(0, 0.08, r * 2.7)], 0.2, 0.08)
	# Long snout, tall pointed ears that twitch now and then.
	var mc := c + Vector3(0, -hr * 0.25, -hr * 0.98)
	var mr := hr * 0.44
	_part(body, _sphere(mr), cream, mc, Vector3.ZERO, Vector3(1, 0.82, 1.12))
	_facing(body, _sphere(hr * 0.15), dark, _on(mc, mr * 1.1, 0, 0.35), _dir(0, 0.35), Vector3(1.3, 0.85, 0.8))
	for side: float in [-1.0, 1.0]:
		var rot := Vector3(0.1, 0, -0.25 * side)
		var up := Basis.from_euler(rot) * Vector3.UP
		var mid := Vector3(side * hr * 0.5, c.y + hr * 1.2, hr * 0.15)
		var ear := _wiggle(body, mid - up * hr * 0.65, Vector3(1, 0, 0), 0.4, 0.9 + 0.3 * side, "twitch")
		_part(ear, _cyl(0.0, hr * 0.32, hr * 1.3), coat, up * hr * 0.65, rot, Vector3(1, 1, 0.5))
		_part(ear, _cyl(0.0, hr * 0.2, hr * 0.9), cream, up * hr * 0.55 + Vector3(0, 0, -hr * 0.06), rot, Vector3(1, 1, 0.3))
	_face(body, c, hr, 0.4, 0.2, 0.18, {"brow": dark, "tilt": Vector2(-0.25, -0.25), "look": Vector2(0, 0.2),
		"squash": Vector3(0.95, 0.92, 1.12), "skin": coat})
	# A grin round a blue mouthguard.
	var guard := _mat(Color("49a6e0"))
	var mouth := FighterFace.mouth(body, _on(mc, mr, 0, -0.42), _dir(0, -0.42), mr * 0.85, cream, guard)
	_open_mouth(mouth, mc, mr * 1.0, -0.42, mr * 0.85, 0.5, cream, guard, -0.12)
	FighterDetail.kangaroo(body, r, h, {"c": c, "hr": hr, "coat": coat, "cream": cream})
	return c.y + hr * 1.85


## Pouch Punch's big red cartoon boxing glove over one fist (rig "glove_l" /
## "glove_r", hidden until FighterAnim pops it out of the pouch): a fat padded
## mitt with a thumb, a shine and a white cuff along the forearm. at: the fist's
## centre in the elbow's frame; from_pouch: from there to the pouch (meta
## "from", where FighterAnim starts it).
func _boxing_glove(body: Node3D, elbow: Node3D, at: Vector3, rot: Vector3, ax: Vector3, side: float, r: float,
		from_pouch: Vector3) -> void:
	var red := _mat(Color("e0242c"))
	var shine := _mat(Color("ff7a72"))
	var cuff := _mat(Color("f7f2e8"))
	var glove := Node3D.new()
	glove.position = at
	elbow.add_child(glove)
	_part(glove, _sphere(r * 0.62), red, Vector3(0, r * 0.04, -r * 0.08), Vector3.ZERO, Vector3(1.0, 0.92, 1.12))
	_part(glove, _sphere(r * 0.27), red, Vector3(-side * r * 0.5, r * 0.08, -r * 0.18), Vector3.ZERO, Vector3(0.8, 1.1, 1.0))
	_part(glove, _sphere(r * 0.17), shine, Vector3(side * r * 0.16, r * 0.42, -r * 0.4), Vector3.ZERO, Vector3(1.2, 0.6, 0.8))
	_part(glove, _cyl(r * 0.34, r * 0.38, r * 0.28), cuff, -ax * r * 0.56, rot)
	_part(glove, _cyl(r * 0.39, r * 0.39, r * 0.06), red, -ax * r * 0.68, rot)
	glove.set_meta("from", from_pouch)
	_rig(body, "glove_l" if side < 0.0 else "glove_r", glove, true)


## Returns the height of the top of the ear.
## Jade Rabbit, the rock star: star-struck shades, a swept-up quiff, a studded black vest and
## a shout of a grin; one ear up, one flopped over.
func _build_rabbit(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("dcc6a6"))
	var cream := _mat(Color("f7efe2"))
	var pink := _mat(Color("ea8f9b"))
	var dark := _mat(Color("1d1a1a"))
	var leather := _mat(Color("26232b"))
	var silver := _metal(Color("d4d6dc"))
	fur.append(coat)
	fur.append(cream)
	fur.append(leather)
	var torso_h := h * 0.6
	_part(body, _capsule(r, torso_h), coat, Vector3(0, torso_h * 0.5, 0))
	_part(body, _sphere(r * 0.7), cream, Vector3(0, torso_h * 0.42, -r * 0.42), Vector3.ZERO, Vector3(1.0, 1.0, 0.6))
	# The studded vest, open at the front.
	_part(body, _capsule(r * 1.05, torso_h * 0.6), leather, Vector3(0, torso_h * 0.62, r * 0.03))
	_part(body, _sphere(r * 0.5), cream, Vector3(0, torso_h * 0.55, -r * 0.68), Vector3.ZERO, Vector3(0.7, 1.2, 0.5))
	for side: float in [-1.0, 1.0]:
		for k in 3:
			_part(body, _sphere(r * 0.06), silver, Vector3(side * r * (0.55 + 0.12 * k), torso_h * 0.86 - k * r * 0.05,
				-r * (0.5 - 0.15 * k)))
	var arms := _arms(body, r, h, coat, 0.3)
	# A studded wristband on the left paw.
	var axis := Basis.from_euler(Vector3(0, 0, -0.3)) * Vector3.UP
	var cuff := -axis * h * 0.27
	_part(arms[0], _cyl(r * 0.27, r * 0.27, r * 0.22), leather, cuff, Vector3(0, 0, -0.3))
	for k in 4:
		var a := TAU * k / 4.0
		_part(arms[0], _sphere(r * 0.05), silver, cuff + Basis.from_euler(Vector3(0, 0, -0.3)) * Vector3(cos(a), 0, sin(a)) * r * 0.27)
	# Big feet pointing forward, and a puffy tail.
	var foot := CapsuleMesh.new()
	foot.radius = r * 0.23
	foot.height = r * 1.35
	_legs(body, foot, coat, Vector3(r * 0.45, r * 0.18, -r * 0.45), r * 0.55, Vector3(PI / 2, 0, 0))
	_part(body, _sphere(r * 0.34), cream, Vector3(0, torso_h * 0.3, r * 0.98))
	# Head.
	var hr := r * 0.9
	var c := Vector3(0, torso_h + hr * 0.55, 0)
	_part(body, _sphere(hr), coat, c, Vector3.ZERO, Vector3(1.04, 0.98, 1))
	# Ears: the left stands up and twitches, the right flops over halfway up.
	var ear_len := h * 0.42
	for side: float in [-1.0, 1.0]:
		var tilt := Vector3(-0.15, 0, side * -0.2)
		var base := Vector3(side * hr * 0.36, c.y + hr * 0.62, hr * 0.05)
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
			_part(bend, _torus(hr * 0.06, hr * 0.1), _metal(Color("3fae7a")), Vector3(hr * 0.2, seg * 0.3, 0), Vector3(0, 0, PI / 2))
	# The quiff: a swoop of fur swept up and forward over the brow.
	var quiff := _mat(Color("c7a67c"))
	_part(body, _sphere(hr * 0.42), quiff, c + Vector3(0, hr * 0.78, -hr * 0.35), Vector3(-0.6, 0, 0), Vector3(0.9, 0.7, 1.5))
	_part(body, _sphere(hr * 0.3), quiff, c + Vector3(0, hr * 0.85, -hr * 0.75), Vector3(-0.9, 0, 0), Vector3(0.8, 0.6, 1.3))
	# Star-shaped shades with brows cocked up over them.
	_face(body, c, hr, 0.36, 0.14, 0.16, {"brow": _mat(Color("8f7253")), "tilt": Vector2(-0.35, -0.35), "brow_up": 0.4,
		"skin": coat})
	var shades := Node3D.new()  # they slide down the nose to peek over (FighterFace)
	body.add_child(shades)
	FighterFace.extra(body, "shades", shades)
	var lens := _mat(Color("1b1622"))
	lens.metallic = 0.4
	lens.roughness = 0.2
	var rim := _mat(Color("e83a7a"))
	for side: float in [-1.0, 1.0]:
		var n := _dir(side * 0.36, 0.14)
		var at := c + n * hr * 1.06
		_star(shades, rim, at, n, hr * 0.3, hr * 0.07)
		_facing(shades, _sphere(hr * 0.21), lens, at + n * 0.01, n, Vector3(1, 1, 0.25))
	_limb(shades, rim, _on(c, hr * 1.1, -0.12, 0.16), _on(c, hr * 1.1, 0.12, 0.16), hr * 0.035)
	# A muzzle, pink nose, and a shout of a grin with buck teeth.
	var mc := _on(c, hr * 0.74, 0, -0.32)
	var mr := hr * 0.32
	_part(body, _sphere(mr), cream, mc, Vector3.ZERO, Vector3(1.25, 0.85, 0.9))
	_facing(body, _sphere(hr * 0.11), pink, _on(mc, mr * 1.02, 0, 0.5), _dir(0, 0.5), Vector3(1.3, 0.9, 0.8))
	var tongue := _mat(Color("e06f7c"))
	var mouth := FighterFace.mouth(body, _on(mc, mr, 0, -0.28), _dir(0, -0.28), mr * 0.85, cream, tongue)
	_open_mouth(mouth, mc, mr * 1.0, -0.28, mr * 0.8, 0.75, cream, tongue, 0.0, true)
	FighterDetail.rabbit(body, r, h, {"c": c, "hr": hr, "coat": coat, "cream": cream})
	return c.y + hr * 0.62 + ear_len * 0.9


## Returns the height of the top of the ears.
## Xiao Shu, the tiny, nervous ninja: a dark hood with only worried eyes showing, a red headband with
## long tails, a shuriken on his back; big pink ears poke out of the hood.
func _build_mouse(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("a8aab2"))
	var suit := _mat(Color("343c68"))
	var pink := _mat(Color("f2a3b2"))
	var dark := _mat(Color("15151a"))
	var band := _mat(Color("d4352c"))
	fur.append(suit)
	fur.append(coat)
	var t := _trunk(body, r, h, suit, 0.6, 0.92)
	var hr := t.y
	var c := Vector3(0, t.x, 0)
	_part(body, _sphere(r * 0.55), _mat(Color("3a4066")), Vector3(0, h * 0.4, -r * 0.5), Vector3.ZERO, Vector3(1, 1.2, 0.7))
	_arms(body, r, h, suit, 0.3)
	for side: float in [-1.0, 1.0]:
		var foot := Node3D.new()  # rig "foot_l"/"foot_r", at the heel: the Scurry's patter
		foot.position = Vector3(side * r * 0.42, r * 0.12, -r * 0.1)
		body.add_child(foot)
		_part(foot, _capsule(r * 0.17, r * 0.9), _mat(Color("1f2238")), Vector3(0, 0, -r * 0.4), Vector3(PI / 2, 0, 0))
		_rig(body, "foot_l" if side < 0.0 else "foot_r", foot)
	# Big round ears poking out of the hood.
	_disc_ears(body, coat, pink, Vector3(hr * 0.78, c.y + hr * 0.88, 0.02), hr * 0.74, Vector3(PI / 2 - 0.5, -0.3, -0.3))
	# The hood's eye slit shows a band of grey fur, with big determined eyes in it.
	_facing(body, _sphere(hr * 0.6), coat, _on(c, hr * 0.62, 0, 0.16), _dir(0, 0.16), Vector3(1.45, 0.62, 0.75))
	_face(body, c, hr, 0.34, 0.17, 0.17, {"brow": dark, "tilt": Vector2(-0.5, -0.5), "brow_up": -0.2,
		"look": Vector2(0.5, 0.1), "out": 1.06, "skin": coat})
	var drop := _mat(Color("9fd8f5"))
	drop.roughness = 0.15
	var sweat := Node3D.new()  # the nervous sweat drop: FighterFace shows it when he frets
	sweat.position = _on(c, hr * 1.02, -0.7, 0.2)
	body.add_child(sweat)
	FighterFace.extra(body, "sweat", sweat)
	_part(sweat, _sphere(hr * 0.09), drop, Vector3.ZERO)
	_part(sweat, _cyl(0.0, hr * 0.085, hr * 0.14), drop, Vector3(0, hr * 0.09, 0))
	# The masked snout, the pink nose peeking out, whiskers.
	var snout := _on(c, hr * 0.8, 0, -0.2)
	_part(body, _cyl(hr * 0.1, hr * 0.42, hr * 0.7), suit, snout + Vector3(0, 0, -hr * 0.1), Vector3(-PI / 2, 0, 0))
	_part(body, _sphere(hr * 0.14), pink, snout + Vector3(0, 0, -hr * 0.47))
	for side: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			_part(body, _box(Vector3(hr * 0.7, 0.012, 0.012)), dark, snout + Vector3(side * hr * 0.42, k * hr * 0.06, -hr * 0.2),
				Vector3(0, -0.2 * side, 0.12 * k * side))
	# The red headband, knotted behind with long tails that stream.
	_headband(body, band, c, hr, 0.5, hr * 1.9)
	# A shuriken on his back.
	var star := Vector3(0, h * 0.42, r * 1.0)
	var steel := _metal(Color("c9ccd4"))
	for k in 2:
		_part(body, _box(Vector3(r * 0.7, r * 0.12, 0.03)), steel, star, Vector3(0, 0, PI / 4 + k * PI / 2))
	_part(body, _cyl(r * 0.08, r * 0.08, 0.05), dark, star + Vector3(0, 0, 0.01), Vector3(PI / 2, 0, 0))
	var root := Vector3(0, h * 0.15, r * 0.9)
	var sway := _wiggle(body, root, Vector3(0, 1, 0), 0.4, 2.4)
	_rig(body, "tail", sway)
	var tail: Array[Vector3] = [Vector3(0, h * 0.15, r * 0.9), Vector3(0, 0.06, r * 1.7), Vector3(r * 0.5, 0.05, r * 2.4),
		Vector3(r * 1.1, 0.1, r * 2.7)]
	_chain(sway, pink, _shift(tail, -root), 0.045, 0.03)
	FighterDetail.mouse(body, r, h, {"c": c, "hr": hr})
	return c.y + hr * 1.55


## Returns the height of the top of the eyes.
## Lily-Za, the laid-back lily-pad ping-pong master: a lily pad on the back of his head, a sweatband, sleepy lidded eyes, a lazy grin
## with a stalk of grass in it, wristbands, and a gourd of cold tea on the hip.
func _build_frog(body: Node3D, r: float, h: float, fur: Array) -> float:
	var skin := _mat(Color("5fae3c"))
	var belly := _mat(Color("e2eaa6"))
	var white := _mat(Color("f7f7ec"))
	var dark := _mat(Color("161a14"))
	var terry := _mat(Color("f4f1e8"))
	fur.append(skin)
	fur.append(belly)
	# Squat body, wide flat head and big eyes on top: the frog is the low one.
	_part(body, _sphere(r), skin, Vector3(0, r * 1.1, 0), Vector3.ZERO, Vector3(1.05, 1.15, 1))
	_part(body, _sphere(r * 0.72), belly, Vector3(0, r * 0.95, -r * 0.4), Vector3.ZERO, Vector3(1, 1.1, 0.8))
	var hy := r * 2.35
	var hc := Vector3(0, hy, -r * 0.15)
	_part(body, _sphere(r), skin, hc, Vector3.ZERO, Vector3(1.45, 0.62, 1.18))
	_part(body, _sphere(r * 0.85), belly, hc + Vector3(0, -r * 0.2, -r * 0.18), Vector3.ZERO, Vector3(1.5, 0.45, 1.1))
	# A sweatband round the head, white with a red stripe.
	_part(body, _torus(r * 0.9, r * 1.0), terry, hc + Vector3(0, r * 0.08, 0), Vector3.ZERO, Vector3(1.45, 1.8, 1.18))
	_part(body, _torus(r * 0.96, r * 1.01), _mat(Color("d0362e")), hc + Vector3(0, r * 0.08, 0), Vector3.ZERO,
		Vector3(1.45, 0.7, 1.18))
	# A wide, lazy grin, rosy cheeks, and a stalk of grass hanging from one corner.
	var grin: Array[Vector3] = []
	for i in 9:
		var k := lerpf(-1.0, 1.0, i / 8.0)
		grin.append(hc + Vector3(k * r * 1.02, -r * 0.2 + r * 0.12 * k * k + 0.03 * k, -r * 1.13 * sqrt(1.0 - 0.55 * k * k)))
	var mouth := FighterFace.mouth(body, grin[4] + Vector3(0, -r * 0.04, 0), Vector3(0, -0.2, -1).normalized(), r * 0.6, skin,
		_mat(Color("e88a8a")), 0.4)
	_chain(mouth, dark, grin, 0.022, 0.022)
	_pair(body, _sphere(r * 0.17), _mat(Color("ec8f8a")), hc + Vector3(r * 0.95, -r * 0.08, -r * 0.82), Vector3(0, 0.6, 0),
		Vector3(1, 0.6, 0.4))
	var stalk := grin[7] + Vector3(0, 0.01, -0.02)
	var tip := stalk + Vector3(r * 0.55, r * 0.25, -r * 0.45)
	_limb(body, _mat(Color("8fae3a")), stalk, tip, 0.014)
	_part(body, _sphere(r * 0.09), _mat(Color("d9c25a")), tip, Vector3(0, 0, -0.9), Vector3(0.6, 1.6, 0.6))
	var pad := hc + Vector3(0, r * 0.55, r * 0.45)
	_part(body, _cyl(r * 0.75, r * 0.75, 0.03), _mat(Color("3f8f3a")), pad, Vector3(0.35, 0, 0.1))
	_part(body, _box(Vector3(r * 0.08, 0.035, r * 0.75)), _mat(Color("6fbf4a")), pad + Vector3(0, 0.005, r * 0.36), Vector3(0.35, 0, 0.1))
	var bloom := pad + Vector3(r * 0.35, r * 0.1, r * 0.05)
	for k in 5:
		var a := TAU * k / 5.0
		_part(body, _sphere(r * 0.12), _mat(Color("f7b6cf")), bloom + Vector3(cos(a), 0.4, sin(a)) * r * 0.1,
			Vector3(sin(a) * 0.6, 0, -cos(a) * 0.6), Vector3(0.6, 1.3, 0.4))
	_part(body, _sphere(r * 0.06), _mat(Color("f2d04a")), bloom + Vector3(0, r * 0.06, 0))
	var eye := Vector3(r * 0.6, hy + r * 0.45, -r * 0.4)
	for side: float in [-1.0, 1.0]:
		var e := Vector3(eye.x * side, eye.y, eye.z)
		_part(body, _sphere(r * 0.36), skin, e)
		_face(body, e, r * 0.36, 0.08 * side, 0.15, 0.68, {"lid": 0.55, "lid_mat": skin, "look": Vector2(0.25 * side, 0.3),
			"out": 0.72, "one": true})
	# Folded back legs at the sides and webbed feet.
	var hips := _legs(body, _sphere(r * 0.5), skin, Vector3(r * 0.95, r * 0.35, r * 0.1), r * 0.55, Vector3.ZERO,
		Vector3(0.6, 0.6, 1.4))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_part(hips[i], _sphere(r * 0.32), skin, Vector3(side * r * 0.8, 0.04, -r * 0.6) - hips[i].position,
			Vector3(0, -0.3 * side, 0), Vector3(1.3, 0.25, 1.2))
	# Little arms with sporty wristbands.
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * r * 0.85, r * 1.45, -r * 0.2)
		var b := Vector3(side * r * 1.05, r * 0.85, -r * 0.55)
		_limb(body, skin, a, b, r * 0.15)
		_part(body, _torus(r * 0.12, r * 0.2), terry, a.lerp(b, 0.75), Vector3(0.6, 0, 0.3 * side), Vector3(1, 2.2, 1))
	# A gourd of cold tea hanging from the belt on the left hip, swinging.
	var hang := _wiggle(body, Vector3(-r * 1.0, h * 0.32, -r * 0.25), Vector3(1, 0, 0.4), 0.18, 2.0)
	_rig(body, "gourd", hang)
	_gourd(hang, Vector3(-r * 0.08, -r * 0.6, 0), r * 0.26)
	FighterDetail.frog(body, r, h, {"hc": hc, "skin": skin})
	return eye.y + r * 0.36


## Returns the height of the top of the headscarf.
## Auntie Yaya, the fussy auntie: a polka-dot headscarf knotted under the bill, cat-eye glasses
## on a chain, a string of pearls, a handbag on one wing and a disapproving look.
func _build_duck(body: Node3D, r: float, h: float, fur: Array) -> float:
	var down := _mat(Color("f5d040"))
	var wing := _mat(Color("dc9c22"))
	var bill := _mat(Color("f28c26"))
	var dark := _mat(Color("1d1a1a"))
	var scarf := _mat(Color("8e3d86"))
	var dot := _mat(Color("f6e6f0"))
	fur.append(down)
	fur.append(wing)
	fur.append(scarf)
	# Round body with folded wings and a perky tail that wags.
	_part(body, _sphere(r), down, Vector3(0, r * 1.15, 0), Vector3.ZERO, Vector3(1.05, 1.12, 1.05))
	var shoulders: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()  # rig "wing_l"/"wing_r", for the flap
		shoulder.position = Vector3(side * r * 0.6, r * 1.6, r * 0.1)
		body.add_child(shoulder)
		_part(shoulder, _sphere(r * 0.55), wing, Vector3(side * r * 0.8, r * 1.2, r * 0.15) - shoulder.position,
			Vector3(0.3, 0, 0), Vector3(0.4, 0.75, 1.4))
		_rig(body, "wing_l" if side < 0.0 else "wing_r", shoulder)
		shoulders.append(shoulder)
	# Her handbag, hooked over the left wing.
	var bag_at := Vector3(-r * 1.15, r * 0.95, -r * 0.05) - shoulders[0].position
	var bag := _mat(Color("a23a3a"))
	_part(shoulders[0], _box(Vector3(r * 0.16, r * 0.42, r * 0.55)), bag, bag_at, Vector3(0, 0, 0.1))
	_part(shoulders[0], _torus(r * 0.15, r * 0.2), _metal(Color("e3b44a")), bag_at + Vector3(0, r * 0.3, 0),
		Vector3(PI / 2, PI / 2, 0))
	var wag := _wiggle(body, Vector3(0, r * 1.4, r * 0.85), Vector3(0, 1, 0), 0.3, 3.0)
	_part(wag, _cyl(0.0, r * 0.4, r * 0.9), wing, Vector3(0, r * 0.15, r * 0.2), Vector3(1.0, 0, 0), Vector3(1.5, 1, 0.6))
	_legs(body, _sphere(r * 0.3), bill, Vector3(r * 0.4, 0.03, -r * 0.45), r * 0.7, Vector3.ZERO, Vector3(1.1, 0.25, 1.5))
	# A string of pearls round the neck.
	var pearl := _mat(Color("fbf7ef"))
	pearl.roughness = 0.25
	for i in 16:
		var a := TAU * i / 16.0
		_part(body, _sphere(r * 0.065), pearl, Vector3(sin(a) * r * 0.64, r * 1.95 - cos(a) * r * 0.1, -cos(a) * r * 0.64))
	# Head with a short, pursed bill.
	var hr := r * 0.78
	var c := Vector3(0, r * 2.35 + hr * 0.5, -r * 0.15)
	_part(body, _sphere(hr), down, c)
	# The bill purses for a pout and its lower half drops open (FighterFace's "bill" and "jaw").
	var beak := _rig_node(body, c + Vector3(0, -hr * 0.32, -hr * 0.62))
	FighterFace.extra(body, "bill", beak)
	_part(beak, _sphere(0.5), bill, Vector3(0, hr * 0.04, -hr * 0.43), Vector3(0.12, 0, 0), Vector3(hr * 0.85, hr * 0.22, hr * 1.0))
	var jaw := _rig_node(beak, Vector3(0, -hr * 0.08, 0))
	FighterFace.extra(body, "jaw", jaw)
	_part(jaw, _sphere(0.5), _mat(Color("d9741a")), Vector3(0, -hr * 0.02, -hr * 0.33), Vector3(-0.1, 0, 0),
		Vector3(hr * 0.62, hr * 0.16, hr * 0.7))
	_part(jaw, _sphere(0.5), _mat(Color("5a1a1a")), Vector3(0, hr * 0.03, -hr * 0.3), Vector3(-0.1, 0, 0),
		Vector3(hr * 0.5, hr * 0.06, hr * 0.55))
	_pair(body, _sphere(hr * 0.15), _mat(Color("f3a0a0")), _on(c, hr * 0.96, 0.58, -0.12) - c + Vector3(0, c.y, c.z),
		Vector3.ZERO, Vector3(1, 0.6, 0.5))
	# Eyes narrowed in disapproval, brows raised high.
	_face(body, c, hr, 0.4, 0.2, 0.14, {"brow": dark, "tilt": Vector2(-0.45, -0.45), "brow_up": 0.05, "lid": 0.45,
		"lid_mat": down, "lid_roll": -0.25, "look": Vector2(0.4, 0)})
	# Cat-eye glasses: round rims with upswept corners, on a chain.
	var ink := _mat(Color("6a2a5e"))
	for side: float in [-1.0, 1.0]:
		var n := _dir(side * 0.4, 0.2)
		var at := c + n * hr * 1.08
		_facing(body, _torus(hr * 0.15, hr * 0.2), ink, at, n, Vector3.ONE, 0.0, true)
		_part(body, _cyl(0.0, hr * 0.06, hr * 0.2), ink, at + Vector3(side * hr * 0.18, hr * 0.12, 0), Vector3(0, 0, -side * 0.9))
		_chain(body, _metal(Color("e3b44a")), [at + Vector3(side * hr * 0.18, 0, hr * 0.05),
			Vector3(side * hr * 0.75, c.y - hr * 0.7, c.z + hr * 0.1), Vector3(side * r * 0.5, r * 1.95, -r * 0.2)], 0.008, 0.008)
	_limb(body, ink, _on(c, hr * 1.1, -0.1, 0.22), _on(c, hr * 1.1, 0.1, 0.22), hr * 0.03)
	# The headscarf: a dotted dome over the head, knotted under the bill.
	var cap := c + Vector3(0, hr * 0.28, hr * 0.26)
	_part(body, _sphere(hr * 1.02), scarf, cap, Vector3(0.25, 0, 0), Vector3(1.04, 0.92, 1.02))
	for i in 9:
		var a := TAU * i / 9.0 + 0.3
		var tilt := 0.5 if i % 2 == 0 else 1.0
		var n := Vector3(sin(a) * sin(tilt), cos(tilt), cos(a) * sin(tilt))
		if n.z < -0.55 and n.y < 0.75:
			continue
		_facing(body, _sphere(hr * 0.1), dot, cap + Basis.from_euler(Vector3(0.25, 0, 0)) * (n * hr * Vector3(1.04, 0.92, 1.02)),
			n, Vector3(1, 1, 0.3))
	_part(body, _sphere(hr * 0.09), dot, cap + Vector3(0, hr * 0.93, 0.0))
	for side: float in [-1.0, 1.0]:
		_limb(body, scarf, c + Vector3(side * hr * 0.92, -hr * 0.1, hr * 0.1), c + Vector3(side * hr * 0.32, -hr * 0.78, -hr * 0.45),
			hr * 0.1)
	_part(body, _sphere(hr * 0.15), scarf, c + Vector3(0, -hr * 0.82, -hr * 0.42))
	_pair(body, _box(Vector3(hr * 0.16, hr * 0.38, 0.03)), scarf, c + Vector3(hr * 0.12, -hr * 1.05, -hr * 0.45), Vector3(0.2, 0, 0.35))
	FighterDetail.duck(body, r, h, {"c": c, "hr": hr, "down": down, "wing": wing})
	return cap.y + hr * 0.95


## Princess Sparkle, the secret unicorn (a stand-in until her Blender model is
## in): on all four legs like a real unicorn (FighterAnim.QUADRUPEDS), a white
## horse body, a pastel rainbow mane and tail, pearl hooves and a spiral pearl
## horn on her forehead. Her forelegs hang on the "arm_l"/"arm_r" pivots (so
## the trot swings them with the diagonal hind legs, "leg_l"/"leg_r"). The horn
## is her Club: it sits on the rig "horn" pivot (FighterAnim.horn tosses it).
func _build_unicorn(body: Node3D, r: float, h: float, fur: Array) -> float:
	var coat := _mat(Color("fbf8ff"))
	var hoof := _mat(Color("d9cdf2"))
	fur.append(coat)
	# The barrel, level, from the chest at the front (-Z) to the rump behind.
	var back_y := h * 0.42
	var half := r * 1.25
	_part(body, _capsule(r * 0.62, half * 2.0), coat, Vector3(0, back_y, r * 0.15), Vector3(PI / 2, 0, 0))
	_part(body, _sphere(r * 0.66), coat, Vector3(0, back_y + r * 0.05, -r * 0.75), Vector3.ZERO, Vector3(1.0, 1.05, 0.95))
	_part(body, _sphere(r * 0.66), coat, Vector3(0, back_y + r * 0.02, r * 1.0), Vector3.ZERO, Vector3(1.05, 1.0, 1.0))
	# Four slim legs with pearl hooves: forelegs on the arm pivots, hind legs on the leg pivots.
	var hip_y := back_y - r * 0.2
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var front := i < 2
		var pivot := _rig_node(body, Vector3(side * r * 0.36, hip_y, -r * 0.8 if front else r * 1.0))
		_part(pivot, _cyl(r * 0.15, r * 0.19, hip_y), coat, Vector3(0, -hip_y * 0.5, 0))
		_part(pivot, _cyl(r * 0.2, r * 0.22, r * 0.18), hoof, Vector3(0, -hip_y + r * 0.09, 0))
		if front:
			_rig(body, "arm_l" if side < 0.0 else "arm_r", pivot)
		else:
			_rig(body, "leg_l" if side < 0.0 else "leg_r", pivot)
	# The neck, rising from the chest to the head.
	var hr0 := r * 0.62
	var head_c := Vector3(0, h * 0.78, -r * 1.45)
	_limb(body, coat, Vector3(0, back_y + r * 0.2, -r * 0.8), head_c + Vector3(0, -hr0 * 0.3, hr0 * 0.4), r * 0.36)
	# The rainbow mane down the top of the neck.
	var neck_a := Vector3(0, back_y + r * 0.55, -r * 0.55)
	var neck_b := head_c + Vector3(0, hr0 * 0.55, hr0 * 0.6)
	for i in SigFx.RAINBOW.size():
		var t := float(i) / float(SigFx.RAINBOW.size() - 1)
		_part(body, _sphere(r * 0.22), _mat(SigFx.RAINBOW[i]), neck_b.lerp(neck_a, t) + Vector3(0, 0, r * 0.08),
			Vector3.ZERO, Vector3(0.9, 1.0, 1.2))
	body.set_meta("sash", {"y": back_y, "r": r * 0.66, "girth": true})
	_unicorn_head(body, r, h, coat, head_c, hr0)
	# The tail: a swishing plume of rainbow locks off the rump.
	var tail := _wiggle(body, Vector3(0, back_y + r * 0.25, r * 1.6), Vector3(0, 1, 0), 0.25, 2.2)
	var tints := SigFx.RAINBOW
	for i in tints.size():
		var t := float(i) / float(tints.size() - 1)
		_part(tail, _sphere(r * (0.26 - 0.1 * t)), _mat(tints[i]), Vector3((t - 0.5) * 0.1, -t * h * 0.24, r * (0.1 + 0.35 * t)),
			Vector3.ZERO, Vector3(1, 1.2, 1))
	return float(body.get_meta("head_top_y"))


## Her head (on her neck at c, radius hr): the muzzle, ears, horn, mane and face.
func _unicorn_head(body: Node3D, r: float, h: float, coat: StandardMaterial3D, c: Vector3, hr: float) -> void:
	var blush := _mat(Color("ffc9dc"))
	var pearl := _metal(Color("fff3e0"))
	var gold := _metal(Color("f2cf63"))
	var rainbow: Array[StandardMaterial3D] = []
	for tint: Color in SigFx.RAINBOW:
		rainbow.append(_mat(tint))
	# The head: round, with a long soft muzzle forward, pink cheeks and nostrils.
	_part(body, _sphere(hr), coat, c, Vector3.ZERO, Vector3(0.95, 1.0, 1.0))
	var muzzle := c + Vector3(0, -hr * 0.3, -hr * 0.82)
	_part(body, _sphere(hr * 0.6), coat, muzzle, Vector3(0.25, 0, 0), Vector3(0.95, 0.8, 1.25))
	_part(body, _sphere(hr * 0.42), blush, muzzle + Vector3(0, -hr * 0.08, -hr * 0.42), Vector3.ZERO, Vector3(1.05, 0.7, 0.7))
	_pair(body, _sphere(hr * 0.06), _mat(Color("b07a92")), muzzle + Vector3(hr * 0.16, -hr * 0.02, -hr * 0.7))
	_pair(body, _sphere(hr * 0.2), blush, _on(c, hr * 0.92, 0.62, -0.3) - c + Vector3(0, c.y, c.z), Vector3.ZERO, Vector3(1, 0.7, 0.4))
	# Pointed ears with pink insides, a pearl horn spiralled in gold between them.
	for side: float in [-1.0, 1.0]:
		var ear := c + Vector3(side * hr * 0.55, hr * 0.78, hr * 0.12)
		_part(body, _cyl(0.0, hr * 0.2, hr * 0.5), coat, ear, Vector3(0, 0, -0.35 * side))
		_part(body, _cyl(0.0, hr * 0.12, hr * 0.36), blush, ear + Vector3(0, -hr * 0.02, -hr * 0.06), Vector3(0, 0, -0.35 * side))
	var horn := _rig_node(body, c + Vector3(0, hr * 0.72, -hr * 0.5))
	_rig(body, "horn", horn)
	var tilt := -0.7
	var dir := Vector3(0, cos(tilt), sin(tilt))
	var length := hr * 1.35
	_horn(horn, pearl, Vector3.ZERO, hr * 0.17, length, tilt)
	for k: float in [0.18, 0.38, 0.58, 0.76]:
		_part(horn, _torus(hr * 0.17 * (1.0 - k) - 0.008, hr * 0.17 * (1.0 - k) + 0.012), gold, dir * length * k,
			Vector3(tilt + 0.25, 0, 0.25))
	_part(horn, _sphere(hr * 0.05), _mat(Color("ffffff")), dir * length)
	var tip := _rig_node(horn, dir * length)
	tip.name = "horn_tip"  # as on her Blender model: the glint and the beam start here
	# The rainbow mane: a forelock over the brow and locks down the back of the neck.
	for i in rainbow.size():
		var a := lerpf(-0.35, 1.25, float(i) / float(rainbow.size() - 1))
		var at := c + Vector3(0, cos(a) * hr * 1.0, sin(a) * hr * 1.0)
		_part(body, _sphere(hr * 0.3), rainbow[i], at, Vector3(a, 0, 0), Vector3(1.05, 0.7, 1.0))
		_part(body, _sphere(hr * 0.2), rainbow[(i + 2) % rainbow.size()], at + Vector3(hr * 0.2, -hr * 0.12, hr * 0.05),
			Vector3.ZERO, Vector3(0.8, 1.0, 1.0))
	# A little gold tiara: she is a princess, after all.
	_part(body, _torus(hr * 0.42, hr * 0.5), gold, c + Vector3(0, hr * 0.82, hr * 0.05), Vector3(-0.2, 0, 0), Vector3(1, 1.6, 1))
	_part(body, _sphere(hr * 0.08), _mat(Color("ff7fb5")), c + Vector3(0, hr * 0.9, -hr * 0.38))
	_face(body, c, hr, 0.42, 0.12, 0.15, {"lid": 0.3, "lid_mat": coat, "brow": rainbow[5], "look": Vector2(0.15, 0.1),
		"tilt": Vector2(-0.2, 0.25)})
	FighterFace.mouth(body, muzzle + Vector3(0, -hr * 0.3, -hr * 0.5), _dir(0, -0.4), hr * 0.4, blush, _mat(Color("e9747f")))
	body.set_meta("head_top_y", c.y + hr * 0.72 + dir.y * length)


## Eyes, lids and brows that FighterFace can animate (see FighterFace.eyes for the options).
func _face(body: Node3D, c: Vector3, hr: float, spread: float, up: float, size: float, o := {}) -> void:
	FighterFace.eyes(body, c, hr, spread, up, size, o)


## The direction from a sphere's centre to a point on its front (-Z): x right
## and y up as fractions of its radius.
func _dir(x: float, y: float) -> Vector3:
	return ModelKit.dir(x, y)


## A point on the front of a sphere of radius rad centred at c (see _dir).
func _on(c: Vector3, rad: float, x: float, y: float) -> Vector3:
	return ModelKit.on(c, rad, x, y)


## A part turned so its local -Z points along n (flat things on a curved face:
## eyes, patches, lenses), then rolled about n. y_axis: the mesh's own axis is
## Y (a torus or a disc), which is turned to n instead.
func _facing(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, n: Vector3, scl := Vector3.ONE,
		roll := 0.0, y_axis := false) -> MeshInstance3D:
	return ModelKit.facing(parent, mesh, mat, pos, n, scl, roll, y_axis)


## A curved stroke drawn on the front of a sphere (c, rad), for mouths and marks:
## from x0 to x1 across at height y, bending by bend at the ends (positive curls
## them up into a smile, negative down into a frown) and rising by skew to the right.
func _stroke(body: Node3D, mat: Material, c: Vector3, rad: float, x0: float, x1: float, y: float, bend: float,
		thick: float, skew := 0.0, segs := 6) -> void:
	ModelKit.stroke(body, mat, c, rad, x0, x1, y, bend, thick, skew, segs)


## An open grin on the front of a sphere (c, rad) at height y: a dark mouth w wide
## and k times as tall, its top hidden under a lip in lip_mat so it reads as a
## crescent; a tongue (or mouthguard) in inner_mat; skew tips it up to the right.
func _open_mouth(body: Node3D, c: Vector3, rad: float, y: float, w: float, k: float, lip_mat: Material,
		inner_mat: Material, skew := 0.0, teeth := false) -> void:
	ModelKit.open_mouth(body, c, rad, y, w, k, lip_mat, inner_mat, skew, teeth)


## A stroke curving round a vertical axis at centre, radius rad: from angle a0
## to a1 (0 is straight behind, +Z; positive turns to +X), wavering up and down by
## wave. For stripes that wrap round the back and sides.
func _hoop(body: Node3D, mat: Material, centre: Vector3, rad: float, a0: float, a1: float, thick: float, wave: float) -> void:
	var pts: Array[Vector3] = []
	for i in 11:
		var a := lerpf(a0, a1, i / 10.0)
		pts.append(centre + Vector3(sin(a) * rad, wave * sin(a * 3.0), cos(a) * rad))
	_chain(body, mat, pts, thick, thick)


## A five-pointed star outline of radius rad, in the plane facing along n.
func _star(body: Node3D, mat: Material, at: Vector3, n: Vector3, rad: float, thick: float) -> void:
	var b := Basis.looking_at(n, Vector3.UP)
	var pts: Array[Vector3] = []
	for i in 11:
		var a := PI / 2.0 + TAU * i / 10.0
		var d := rad if i % 2 == 0 else rad * 0.5
		pts.append(at + b * Vector3(cos(a) * d, sin(a) * d, 0))
	_chain(body, mat, pts, thick, thick)


## A loop of beads draped over an ellipsoid (centre, radius rad, scale scl):
## th_back and th_front are how far down from its top (radians) it lies behind and
## in front, where a bigger bead in big_mat hangs.
func _draped_beads(body: Node3D, mat: Material, big_mat: Material, centre: Vector3, rad: float, scl: Vector3,
		count: int, bead: float, th_back: float, th_front: float) -> void:
	for i in count:
		var a := TAU * float(i) / float(count)
		var th := lerpf(th_back, th_front, (cos(a) + 1.0) * 0.5)
		var d := Vector3(sin(th) * sin(a), cos(th), -sin(th) * cos(a))
		_part(body, _sphere(bead), mat, centre + d * scl * (rad + bead * 0.6))
	var th := th_front + 0.16
	_part(body, _sphere(bead * 1.8), big_mat, centre + Vector3(0, cos(th), -sin(th)) * scl * (rad + bead))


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
	return ModelKit.torus(inner, outer)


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


## A green bamboo cane in segments with a cloth-wrapped grip and a sprig of
## leaves, the panda's club.
func _build_bamboo(club: Node3D, reach: float) -> void:
	var green := _mat(Color("86b543"))
	var node_mat := _mat(Color("5e8c2c"))
	var leaf_mat := _mat(Color("a3d45a"))
	var segments := 4
	var seg_len := reach / segments
	for i in segments:
		var rad := 0.085 - 0.006 * i
		_rod(club, green, -seg_len * i, -seg_len * (i + 1) + 0.02, rad, rad - 0.004)
		_rod(club, node_mat, -seg_len * (i + 1) + 0.03, -seg_len * (i + 1) - 0.03, rad + 0.015, rad + 0.015)
	_rod(club, _mat(Color("e9dcc0")), 0.06, -0.3, 0.095, 0.095)
	for z: float in [-0.04, -0.16, -0.28]:
		_rod(club, _mat(Color("b5442e")), z + 0.012, z - 0.012, 0.1, 0.1)
	for side: float in [-1.0, 1.0]:
		_part(club, _sphere(0.1), leaf_mat, Vector3(side * 0.15, 0.02, -seg_len * 2.9 + 0.1), Vector3(0, side * 0.7, 0),
			Vector3(0.45, 0.12, 2.0))
	_part(club, _sphere(0.08), leaf_mat, Vector3(0.12, 0.06, -seg_len * 2.0 + 0.05), Vector3(0.3, 0.9, 0), Vector3(0.45, 0.12, 1.8))


## Jade Rabbit's jade-green electric guitar held by the neck, the rabbit's club: the body does the hitting.
func _build_guitar(club: Node3D, reach: float) -> void:
	var paint := _mat(Color("2fa36b"))
	paint.roughness = 0.3
	var neck_mat := _mat(Color("6a4524"))
	var dark := _mat(Color("1d1514"))
	var guard := _mat(Color("f6efe2"))
	var chrome := _metal(Color("dadde2"))
	var lower := 0.3
	var upper := 0.23
	var lower_z := -(reach - lower)
	var upper_z := lower_z + lower + upper * 0.5
	var neck_len := -upper_z
	_part(club, _box(Vector3(0.09, 0.05, neck_len)), neck_mat, Vector3(0, 0, -neck_len * 0.5))
	for i in 5:
		_part(club, _box(Vector3(0.092, 0.052, 0.012)), chrome, Vector3(0, 0, -0.18 - i * (neck_len - 0.25) / 5.0))
	# Headstock with tuning pegs.
	_part(club, _box(Vector3(0.15, 0.04, 0.24)), dark, Vector3(0, 0, 0.1), Vector3(0, 0.12, 0))
	for k in 3:
		_pair(club, _cyl(0.02, 0.02, 0.06), chrome, Vector3(0.1, 0, 0.02 + k * 0.07), Vector3(0, 0, PI / 2))
	# The double-cutaway body, a white pickguard, two pickups, the bridge and knobs.
	_part(club, _cyl(lower, lower, 0.1), paint, Vector3(0, 0, lower_z))
	_part(club, _cyl(upper, upper, 0.1), paint, Vector3(0, 0, upper_z))
	for side: float in [-1.0, 1.0]:
		_part(club, _sphere(0.08), paint, Vector3(side * upper * 0.8, 0, upper_z - upper * 0.55), Vector3.ZERO, Vector3(1, 0.6, 1.6))
	_part(club, _cyl(lower * 0.62, lower * 0.62, 0.01), guard, Vector3(lower * 0.25, 0.052, lower_z + 0.04))
	for z: float in [lower_z + 0.15, lower_z + 0.02]:
		_part(club, _box(Vector3(0.14, 0.02, 0.05)), dark, Vector3(0, 0.06, z))
	_part(club, _box(Vector3(0.16, 0.02, 0.03)), chrome, Vector3(0, 0.06, lower_z - 0.12))
	for k in 2:
		_part(club, _cyl(0.025, 0.025, 0.03), chrome, Vector3(-0.17 + k * 0.07, 0.06, lower_z - 0.14 + k * 0.06))
	for x: float in [-0.03, -0.01, 0.01, 0.03]:
		_part(club, _box(Vector3(0.004, 0.004, neck_len + lower)), chrome, Vector3(x, 0.03, -(neck_len + lower) * 0.5 + 0.02))


## A frozen salmon held by the tail, the bear's club: the head is the far end.
func _build_salmon(club: Node3D, reach: float) -> void:
	var back := _mat(Color("d9806a"))
	var belly := _mat(Color("eef1ef"))
	var ice := _mat(Color("c8ecfa"))
	var dark := _mat(Color("1e2226"))
	var body_len := reach - 0.2
	var bz := -(reach - body_len * 0.5)
	_part(club, _sphere(0.5), back, Vector3(0, 0.03, bz), Vector3.ZERO, Vector3(0.32, 0.3, body_len))
	_part(club, _sphere(0.5), belly, Vector3(0, -0.03, bz), Vector3.ZERO, Vector3(0.28, 0.26, body_len * 0.97))
	# Dark speckles along its back.
	for i in 6:
		_pair(club, _sphere(0.022), _mat(Color("8a3f34")), Vector3(0.1, 0.1, bz - body_len * 0.3 + i * body_len * 0.1))
	# Forked tail fin at the grip, side fins, and a clear icy shell over the whole fish.
	_pair(club, _box(Vector3(0.14, 0.03, 0.3)), back, Vector3(0.1, 0, -0.04), Vector3(0, -0.7, 0))
	_pair(club, _box(Vector3(0.12, 0.02, 0.16)), back, Vector3(0.15, -0.05, -reach + 0.55), Vector3(0, -0.6, -0.3))
	var shell := _mat(Color(0.82, 0.94, 1.0, 0.3))
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.roughness = 0.1
	_part(club, _sphere(0.5), shell, Vector3(0, 0.0, bz), Vector3.ZERO, Vector3(0.4, 0.38, body_len * 1.0))
	_part(club, _box(Vector3(0.03, 0.1, 0.22)), back, Vector3(0, 0.17, bz + 0.1))
	# A round, surprised eye and a gaping mouth at the far end.
	_pair(club, _sphere(0.045), _mat(Color("fdfaf2")), Vector3(0.105, 0.05, -reach + 0.22))
	_pair(club, _sphere(0.025), dark, Vector3(0.13, 0.05, -reach + 0.23))
	_part(club, _sphere(0.06), _mat(Color("6a2a2a")), Vector3(0, -0.02, -reach + 0.06), Vector3.ZERO, Vector3(1, 0.6, 0.5))
	# Frost crystals stuck to its back.
	for i in 4:
		var z := -0.5 - i * (reach - 0.8) / 3.0
		_part(club, _box(Vector3(0.09, 0.05, 0.09)), ice, Vector3(0.05 * (i % 2 * 2 - 1), 0.17, z), Vector3(0.4, 0.8 * i, 0.3))


## A temple column with a bronze-banded grip and a carved capital at the far end, the rhino's club.
func _build_pillar(club: Node3D, reach: float) -> void:
	var stone := _mat(Color("cbc4b5"))
	var groove := _mat(Color("958d80"))
	var red := _mat(Color("a32c26"))
	var bronze := _metal(Color("b98a45"))
	var cap := 0.2
	_rod(club, stone, 0.05, -(reach - cap), 0.12, 0.13)
	for i in 6:
		var a := TAU * i / 6.0
		_rod(club, groove, -0.4, -(reach - cap - 0.1), 0.02, 0.02, Vector3(cos(a), sin(a), 0) * 0.118)
	_rod(club, bronze, 0.06, -0.34, 0.135, 0.135)
	_rod(club, red, -0.12, -0.2, 0.14, 0.14)
	_part(club, _box(Vector3(0.4, 0.4, cap)), stone, Vector3(0, 0, -(reach - cap * 0.5)))
	_part(club, _box(Vector3(0.44, 0.44, 0.05)), groove, Vector3(0, 0, -(reach - cap) + 0.02))
	_rod(club, red, -(reach - cap) + 0.08, -(reach - cap), 0.16, 0.16)
	for side: float in [-1.0, 1.0]:
		_part(club, _sphere(0.08), stone, Vector3(side * 0.2, 0, -(reach - cap * 0.5)), Vector3(0, 0, 0), Vector3(0.6, 1, 1))


## A palm frond, the elephant's club: leaflets fan out along a stem.
func _build_frond(club: Node3D, reach: float) -> void:
	var stem := _mat(Color("8a6a3a"))
	var leaves: Array[StandardMaterial3D] = [_mat(Color("4f9a3a")), _mat(Color("6bb84a"))]
	_rod(club, stem, 0.05, -reach, 0.05, 0.02)
	_rod(club, _mat(Color("c9a36a")), 0.06, -0.25, 0.06, 0.06)
	var n := 9
	for i in n:
		var t := float(i) / (n - 1)
		var z0 := -0.45 - t * (reach - 0.6)
		var len := minf(0.3 + 0.35 * sin(PI * t), (reach + z0) / 0.85)
		var dir := Vector3(sin(0.55), 0, -cos(0.55))
		for side: float in [-1.0, 1.0]:
			var d := Vector3(dir.x * side, 0, dir.z)
			_part(club, _sphere(0.5), leaves[i % 2], Vector3(0, -0.02 * sin(PI * t), z0) + d * len * 0.5,
				Vector3(0, -0.55 * side, 0), Vector3(0.09, 0.02, len))
	_part(club, _sphere(0.5), leaves[0], Vector3(0, 0, -reach + 0.15), Vector3.ZERO, Vector3(0.09, 0.02, 0.32))


## A champion's golf driver with a gold head, the tiger's club.
func _build_driver(club: Node3D, reach: float) -> void:
	var grip := _mat(Color("1f1f22"))
	var steel := _metal(Color("d4d7dd"))
	var gold := _metal(Color("f0c34a"))
	_rod(club, grip, 0.06, -0.3, 0.045, 0.036)
	for z: float in [-0.04, -0.14, -0.24]:
		_rod(club, _mat(Color("c62e2e")), z + 0.01, z - 0.01, 0.047, 0.046)
	_rod(club, steel, -0.3, -(reach - 0.12), 0.026, 0.016)
	_part(club, _sphere(0.5), gold, Vector3(0.07, -0.02, -(reach - 0.11)), Vector3.ZERO, Vector3(0.46, 0.18, 0.26))
	_part(club, _sphere(0.5), _metal(Color("2a2d33")), Vector3(0.07, 0.045, -(reach - 0.12)), Vector3.ZERO, Vector3(0.3, 0.05, 0.14))


## A red lacquered bo staff with gold bands, the monkey's club.
func _build_staff(club: Node3D, reach: float) -> void:
	var wood := _mat(Color("a42e22"))
	wood.roughness = 0.4
	var gold := _metal(Color("e3b44a"))
	_rod(club, wood, 0.1, -reach, 0.058, 0.058)
	for z: float in [0.06, -reach * 0.5 + 0.05, -reach * 0.5 - 0.05, -reach + 0.08]:
		_rod(club, gold, z + 0.04, z - 0.04, 0.072, 0.072)


## A fishing rod with a reel, line and bobber, the crane's club.
func _build_rod(club: Node3D, reach: float) -> void:
	var cork := _mat(Color("c8a070"))
	var blank := _mat(Color("23324a"))
	var metal := _metal(Color("c2c6ce"))
	var red := _mat(Color("d42a2a"))
	var white := _mat(Color("f3f3ef"))
	_rod(club, cork, 0.08, -0.3, 0.05, 0.042)
	_part(club, _cyl(0.08, 0.08, 0.06), metal, Vector3(0, -0.09, -0.2), Vector3(0, 0, PI / 2))
	_part(club, _cyl(0.02, 0.02, 0.1), metal, Vector3(0.07, -0.09, -0.2), Vector3(0, 0, PI / 2))
	_rod(club, blank, -0.3, -reach, 0.032, 0.013)
	for k in 3:
		_part(club, _torus(0.012, 0.022), metal, Vector3(0, -0.03, -0.6 - k * (reach - 0.8) / 3.0), Vector3(0, 0, 0))
	# Line hangs from the tip to a red and white bobber.
	_part(club, _cyl(0.005, 0.005, 0.35), white, Vector3(0, -0.175, -reach + 0.02))
	_part(club, _sphere(0.085), red, Vector3(0, -0.37, -reach + 0.02), Vector3.ZERO, Vector3(1, 0.7, 1))
	_part(club, _sphere(0.08), white, Vector3(0, -0.42, -reach + 0.02), Vector3.ZERO, Vector3(1, 0.7, 1))


## A willow cricket bat with a taped grip, the kangaroo's club.
func _build_cricket_bat(club: Node3D, reach: float) -> void:
	var grip := _mat(Color("2a2a2e"))
	var willow := _mat(Color("ead49c"))
	var sticker := _mat(Color("c0392b"))
	_rod(club, grip, 0.08, -0.5, 0.042, 0.042)
	for z: float in [-0.05, -0.2, -0.35]:
		_rod(club, _mat(Color("f4efe4")), z + 0.015, z - 0.015, 0.045, 0.045)
	var blade := reach - 0.48
	_part(club, _box(Vector3(0.24, 0.07, blade - 0.1)), willow, Vector3(0, 0, -(0.48 + (blade - 0.1) * 0.5)))
	_part(club, _cyl(0.12, 0.12, 0.07), willow, Vector3(0, 0, -(reach - 0.12)), Vector3.ZERO, Vector3(1, 1, 0.9))
	_part(club, _box(Vector3(0.12, 0.09, 0.4)), _mat(Color("d6bd82")), Vector3(0, -0.02, -0.7))
	_part(club, _box(Vector3(0.18, 0.01, 0.14)), sticker, Vector3(0, 0.04, -0.62))
	_part(club, _box(Vector3(0.18, 0.01, 0.05)), _mat(Color("f4efe4")), Vector3(0, 0.04, -0.72))


## A red lacquered chopstick with a gold band and a bare wood tip, the mouse's club.
func _build_chopstick(club: Node3D, reach: float) -> void:
	var lacquer := _mat(Color("b82a2a"))
	lacquer.roughness = 0.35
	var gold := _metal(Color("e3b44a"))
	var wood := _mat(Color("dcbc8e"))
	_rod(club, lacquer, 0.05, -reach * 0.8, 0.055, 0.034)
	_rod(club, gold, -0.12, -0.19, 0.06, 0.059)
	_rod(club, gold, 0.05, 0.0, 0.058, 0.058)
	_rod(club, wood, -reach * 0.8, -reach, 0.034, 0.014)


## A giant ping-pong paddle, the frog's club: the round blade does the hitting.
func _build_paddle(club: Node3D, reach: float) -> void:
	var wood := _mat(Color("c79a5b"))
	var red := _mat(Color("d02a2e"))
	var black := _mat(Color("1d1d20"))
	var br := (reach - 0.8) * 0.5
	var bz := -(reach - br)
	_part(club, _box(Vector3(0.1, 0.08, 0.9)), wood, Vector3(0, 0, -0.4))
	_part(club, _box(Vector3(0.11, 0.09, 0.1)), _mat(Color("8e6a3a")), Vector3(0, 0, -0.1))
	_part(club, _cyl(br, br, 0.035), wood, Vector3(0, 0, bz))
	_part(club, _cyl(br * 0.97, br * 0.97, 0.014), red, Vector3(0, 0.022, bz))
	_part(club, _cyl(br * 0.97, br * 0.97, 0.014), black, Vector3(0, -0.022, bz))
	_part(club, _cyl(br * 0.2, br * 0.2, 0.016), _mat(Color("f4efe4")), Vector3(br * 0.45, 0.026, bz - br * 0.3))


## The open canopy of the duck's umbrella, for her Umbrella Glide: a pink
## dome at the club's tip (its top along the club, -Z) with a frilled hem and
## gold rib tips. Hidden until FighterAnim opens it (rig "canopy").
func _umbrella_canopy(body: Node3D, club: Node3D, reach: float) -> void:
	var canopy := _rig_node(club, Vector3(0, 0, -(reach - 0.3)))
	var cloth := _mat(Color("d8588a"))
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := _mat(Color("fbe7ee"))
	trim.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dome := SphereMesh.new()
	dome.radius = 0.85
	dome.height = 0.85
	dome.is_hemisphere = true
	dome.radial_segments = 16
	dome.rings = 6
	_part(canopy, dome, cloth, Vector3(0, 0, 0.25), Vector3(-PI / 2, 0, 0), Vector3(1, 0.55, 1))
	var hem := TorusMesh.new()
	hem.inner_radius = 0.8
	hem.outer_radius = 0.88
	_part(canopy, hem, trim, Vector3(0, 0, 0.25), Vector3(PI / 2, 0, 0))
	for k in 8:
		var a := TAU * k / 8.0
		_part(canopy, _sphere(0.045), _metal(Color("e3b44a")), Vector3(cos(a) * 0.86, sin(a) * 0.86, 0.25))
	_part(canopy, _sphere(0.06), _metal(Color("e3b44a")), Vector3(0, 0, -0.24))
	_rig(body, "canopy", canopy, true)


## A closed floral umbrella held by its hooked handle, the duck's club.
func _build_umbrella(club: Node3D, reach: float) -> void:
	var canopy := _mat(Color("d8588a"))
	var trim := _mat(Color("fbe7ee"))
	var strap := _mat(Color("8e3d86"))
	var wood := _mat(Color("6b4a2e"))
	wood.roughness = 0.4
	var metal := _metal(Color("c9ccd2"))
	_chain(club, wood, [Vector3(0, 0, -0.15), Vector3(0, 0, 0.08), Vector3(0, -0.07, 0.17),
		Vector3(0, -0.16, 0.15), Vector3(0, -0.2, 0.08)], 0.038, 0.032)
	_rod(club, metal, -0.15, -0.45, 0.02, 0.02)
	_rod(club, canopy, -0.4, -(reach - 0.12), 0.15, 0.026)
	# Folded pleats, a frilly hem and a strap with a button.
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		_rod(club, trim, -0.42, -(reach - 0.2), 0.02, 0.006, Vector3(cos(a), sin(a), 0) * 0.08)
	_rod(club, trim, -0.38, -0.43, 0.16, 0.155)
	_rod(club, strap, -0.75, -0.82, 0.122, 0.118)
	_part(club, _sphere(0.03), _metal(Color("e3b44a")), Vector3(0, 0.125, -0.785))
	_rod(club, metal, -(reach - 0.12), -reach, 0.022, 0.006)


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	return ModelKit.part(parent, mesh, mat, pos, rot, scl)


func _mat(color: Color) -> StandardMaterial3D:
	return ModelKit.mat(color)


## A polished material: brass, bronze, gold, steel.
func _metal(color: Color) -> StandardMaterial3D:
	return ModelKit.metal(color)


func _sphere(rad: float) -> SphereMesh:
	return ModelKit.sphere(rad)


func _capsule(rad: float, length: float) -> CapsuleMesh:
	return ModelKit.capsule(rad, length)


func _cyl(top: float, bottom: float, length: float) -> CylinderMesh:
	return ModelKit.cyl(top, bottom, length)


func _box(size: Vector3) -> BoxMesh:
	return ModelKit.box(size)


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


## A bare pivot under parent at pos.
func _rig_node(parent: Node3D, pos: Vector3) -> Node3D:
	return ModelKit.pivot(parent, pos)


## Names a pivot for FighterAnim to move (victory dances, Signatures). Its
## built transform is its rest pose. hidden: shown only while animated.
func _rig(body: Node3D, rig_name: String, node: Node3D, hidden := false) -> void:
	var rig: Dictionary = body.get_meta("rig", {})
	rig[rig_name] = node
	body.set_meta("rig", rig)
	if hidden:
		node.visible = false
		node.set_meta("rig_hidden", true)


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
	ModelKit.limb(parent, mat, a, b, rad)


## Capsules joining the points in turn, tapering from r0 to r1: tails, trunks, necks.
func _chain(parent: Node3D, mat: Material, pts: Array[Vector3], r0: float, r1: float) -> void:
	ModelKit.chain(parent, mat, pts, r0, r1)


## A cylinder or cone lying along -Z from z_near to z_far, for club shafts.
func _rod(club: Node3D, mat: Material, z_near: float, z_far: float, r_near: float, r_far: float,
		offset := Vector3.ZERO) -> void:
	_part(club, _cyl(r_far, r_near, z_near - z_far), mat, offset + Vector3(0, 0, (z_near + z_far) * 0.5),
		Vector3(-PI / 2, 0, 0))


## Swap in the look and hazard of another arena (a new round can change it).
func _set_arena(id: String) -> void:
	_course_camera_x = INF
	_course_camera = Vector2.INF
	_drawn_lift.clear()
	_gong_cam_look = Vector3.INF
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
	if _fishing_line != null:
		_fishing_line.ball_target = _arena_view.get_node_or_null("GongBall") as Node3D
		_fishing_line.course_ball_targets = _arena_view.get("ball_targets") if _hazard is GolfFu else {}
	_backdrop.apply(_arena_view)
	if _sun != null:  # an arena at night dims and warms it (its backdrop palette)
		_sun.light_color = _backdrop.palette.get("sun", Backdrop.SUN) as Color
		_sun.light_energy = float(_backdrop.palette.get("sun_energy", Backdrop.SUN_ENERGY))


func _clear_views() -> void:
	for id in _views:
		(_views[id] as Node3D).queue_free()
	_views.clear()
	if _boss_view != null:
		_boss_view.queue_free()
		_boss_view = null
	if _ai_taunt != null:
		_ai_taunt.clear()
	if _octo_taunt != null:
		_octo_taunt.clear()
	if _nian_lao != null:
		_nian_lao.reset()
	if _sfx != null:
		_sfx.stop_voice_lines()
	if _projectile_fx != null:
		_projectile_fx.clear()
	_hair_clone.clear()
	if _fishing_line != null:
		_fishing_line.clear()
		_puddle_fx.clear()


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
	sun.shadow_enabled = true  # the graphics quality may turn it off (_on_setting_changed)
	_world.add_child(sun)
	_sun = sun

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
	var was := _screen
	_screen = screen
	_title.visible = screen == "title"
	_main_menu.visible = screen == "menu"
	_credits.visible = screen == "credits"
	_rematch.visible = screen == "rematch"
	_lobby.visible = screen == "lobby"
	_hud.visible = screen == "match"
	_world.visible = screen == "match"
	_ink_backdrop.visible = screen != "match"
	_ink_backdrop.sun_at = Vector2(0.5, 0.35) if screen == "title" else Vector2(0.68, 0.42)  # redraws its sky
	if screen != "match":
		_pause.close()
	if screen == "title" and was != "title":
		_title.play()  # the title's 3D silhouettes live only while it shows
	elif screen != "title":
		_title.stop()
	_fighter_select.set_active(screen == "lobby")  # the showcase's 3D lives only on the Room screen
	# Main theme on the title and menus, the select loop in the Room, the Arena's
	# track in the Match (MusicPlayer.arena); the rematch screen keeps the fanfare.
	if screen != "rematch":
		_music.follow_screen("match" if screen == "match" else ("lobby" if screen == "lobby" else "menu"))
	if screen == "menu":
		_main_menu.focus_default()
	elif screen == "lobby" and was != "lobby":
		_fighter_select.focus_default.call_deferred()


## A setting changed (GameSettings): the few that need more than a read.
func _on_setting_changed(key: String) -> void:
	if key == "controls/bindings":
		GameSettings.current().bindings.apply_to_input_map()
		InputPrompts.bindings_changed()
	if key == "video/quality" and _sun != null:
		_sun.shadow_enabled = GameSettings.current().shadows_on()


## A gamepad plugged in or out. Losing the one in hand mid-match opens the
## match menu (the fighter stands) and hands the game to the keyboard.
func _on_joy_connection_changed(device: int, connected: bool) -> void:
	var lost := not connected and InputPrompts.gamepad and device == InputPrompts.pad_id
	InputPrompts.joy_connection_changed(device, connected)
	if lost and _screen == "match" and not _pause.visible and not _settings_menu.visible and not is_bot:
		_pause.open(_flow.is_local())


## Every input event passes here first: it says which device is in hand
## (InputPrompts), and on the screens whose focus the mouse can take away
## (hovering off a card lets go of it) a menu key or pad button with nothing
## focused picks the focus back up rather than doing nothing.
func _input(event: InputEvent) -> void:
	InputPrompts.note_event(event)
	if _settings_menu == null or _settings_menu.visible or not _screen in ["lobby", "menu", "rematch"]:
		return
	if _screen == "lobby" and event.is_action_pressed("ui_cancel"):
		# Back in the Room: onto Leave, which still has to be pressed.
		get_viewport().set_input_as_handled()
		_leave_button.grab_focus()
		return
	if get_viewport().gui_get_focus_owner() != null:
		return
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			match _screen:
				"lobby":
					_fighter_select.focus_default()
				"menu":
					_main_menu.focus_default()
				"rematch":
					_rematch.reset_focus()
			return


func _unhandled_input(event: InputEvent) -> void:
	# Esc (or Start) in a match opens the match menu; it closes itself. Never for
	# a --bot (a stray key on its window would cover its --screenshot frames).
	if _screen == "match" and not _pause.visible and not _settings_menu.visible and not is_bot \
			and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		MenuKit.click()
		_pause.open(_flow.is_local())


func _open_settings(from_pause: bool) -> void:
	_settings_from_pause = from_pause
	if from_pause:
		_pause.close()
	_main_menu.visible = false  # the Settings card stands alone over the backdrop
	_settings_menu.open(from_pause)


func _on_settings_closed() -> void:
	if _settings_from_pause and _screen == "match":
		_pause.open(_flow.is_local())
	elif _screen == "menu":
		_main_menu.visible = true
		_main_menu.focus_default()
	elif _screen == "rematch":
		_rematch.reset_focus()


func _save_shot(file: String, dir: String) -> void:
	var path := "%s/%s.png" % [dir, file]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s" % path)


func _pause_tour(dir: String) -> void:
	var wait := func(t: float) -> void: await get_tree().create_timer(t).timeout
	await wait.call(7.0)
	_pause.open(_flow.is_local())
	await wait.call(0.5)
	_save_shot("pause", dir)
	_pause.call("_ask", true)
	await wait.call(0.4)
	_save_shot("pause_confirm", dir)
	_pause.call("_ask", false)
	_open_settings(true)
	await wait.call(0.1)
	_settings_menu.call("_select_tab", 2)
	await wait.call(0.5)
	_save_shot("pause_settings", dir)
	_settings_menu.close()
	await wait.call(0.3)
	_pause.close()


## --ui-tour <dir>: every menu screen in turn, saved as PNGs, then quits.
func _ui_tour(dir: String) -> void:
	var wait := func(t: float) -> void: await get_tree().create_timer(t).timeout
	_title.accept_input = false
	# The first launch's claw entrance, then (shown again) the ink entrance.
	for at: float in [0.2, 0.36, 0.44, 0.52, 0.6, 0.75, 1.1, 2.4]:
		await wait.call(at - _title._t)
		_save_shot("title_claw_%04dms" % int(at * 1000.0), dir)
	_show("menu")
	await wait.call(0.3)
	_show("title")
	for at: float in [0.5, 1.2, 1.9, 2.6, 3.4, 4.5]:
		await wait.call(at - _title._t)
		_save_shot("title_ink_%04dms" % int(at * 1000.0), dir)
	_show("menu")
	_main_menu.show_page("main")
	await wait.call(1.2)
	_save_shot("menu_main", dir)
	Input.warp_mouse(Vector2.ZERO)
	for page: String in ["play", "join", "quick", "training", "tutorial"]:
		_main_menu.show_page(page)
		await wait.call(0.6)
		_save_shot("menu_%s" % page, dir)
	_main_menu.show_page("main")
	_show("credits")
	await wait.call(0.6)
	_save_shot("credits", dir)
	_show("menu")
	_open_settings(false)
	await wait.call(0.1)
	for i in SettingsMenu.TABS.size():
		_settings_menu.call("_select_tab", i)
		await wait.call(0.5)
		_save_shot("settings_%s" % SettingsMenu.TABS[i].to_lower(), dir)
	# The Controls tab's other page, and a slot listening for a button.
	var controls := _settings_menu.get("_controls") as ControlsTab
	controls.call("_show_device", InputBindings.Device.GAMEPAD)
	controls.call("_listen", InputBindings.Device.GAMEPAD, "dodge", 0)
	await wait.call(0.5)
	_save_shot("settings_controls_gamepad", dir)
	_settings_menu.close()
	print("[client] ui tour done")
	get_tree().quit(0)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ink_backdrop = InkBackdrop.new()
	layer.add_child(_ink_backdrop)

	# The title, the main menu and the credits (each its own Control).
	_title = TitleScreen.new(func(a: String, c: Color) -> Node3D: return build_fighter_model(a, c))
	layer.add_child(_title)
	_title.proceed.connect(func() -> void:
		_show("menu")
		_main_menu.show_page("main"))
	_main_menu = MainMenu.new()
	layer.add_child(_main_menu)
	_main_menu.host_requested.connect(_host_match)
	_main_menu.join_requested.connect(_join_match)
	_main_menu.quick_requested.connect(_quick_match)
	_main_menu.training_requested.connect(_training)
	_main_menu.tutorial_requested.connect(_start_tutorial)
	_main_menu.settings_requested.connect(_open_settings.bind(false))
	_main_menu.credits_requested.connect(func() -> void: _show("credits"))
	_main_menu.title_requested.connect(func() -> void: _show("title"))
	_main_menu.quit_requested.connect(func() -> void:
		_flow.leave()
		get_tree().quit(0))
	_credits = CreditsScreen.new()
	layer.add_child(_credits)
	_credits.closed.connect(func() -> void:
		_show("menu")
		_main_menu.show_page("main"))

	var lbox := _centered_box(layer)
	_lobby = lbox.get_parent().get_parent() as Control
	_lobby.theme = UiStyle.panel_theme()
	_lobby_title = _title_row(lbox, "Room", 46, "房")
	_lobby_seal = _lobby_title.get_parent().get_child(0) as Ornament
	_lobby_rule = Ornament.new("", ROOM_RULE)
	lbox.add_child(_lobby_rule)
	_host_address = HostAddress.new()
	_host_address.visible = false
	lbox.add_child(_host_address)
	# Two columns: the room's players and settings, and the fighter select.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	lbox.add_child(columns)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(320, 0)
	side.add_theme_constant_override("separation", 10)
	columns.add_child(side)
	_fighter_select = FighterSelect.new()
	columns.add_child(_fighter_select)
	_fighter_select.setup(ANIMAL_NAMES, func(a: String, c: Color) -> Node3D: return build_fighter_model(a, c))
	_fighter_select.landed.connect(func(a: String) -> void:
		# The showcase's entrance lands: a soft thud, deeper for the heavies.
		var pitch := {"heavy": 0.8, "medium": 1.0, "light": 1.25}.get(Rules.archetype_of(a), 1.0) as float
		_sfx.play("impact_thud", -14.0, pitch))
	_fighter_select.chosen.connect(func(a: String) -> void:
		if _sfx.has("pick_" + a):
			_sfx.play("pick_" + a)  # the animal answers (docs/audio.md, pick calls)
		else:
			_sfx.play("ui_click", -3.0)
		Net.set_animal(a))
	_fighter_select.unlocked.connect(func(a: String) -> void:
		# The secret Fighter is unlocked: the sparkle fanfare and her own neigh over it,
		# together, so the neigh's two hoof stamps land as her card pops in
		# (FighterSelect.CARD_AT; docs/audio.md).
		_sfx.play("unlock_sparkle")
		_sfx.play("%s_unlock" % a))
	lbox = side
	_caption(lbox, "In the room")
	_lobby_players = _label(lbox, "", 21)
	_lobby_players.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lobby_players.visible = false  # replaced by the roster; kept for its text
	_build_room_extras(lbox)
	lbox.add_child(Ornament.new())
	_caption(lbox, "Settings")
	var format := HBoxContainer.new()
	format.add_theme_constant_override("separation", 6)
	format.add_child(_mode_picker)
	format.add_child(_boss_picker)
	format.add_child(_rung_picker)
	format.add_child(_hole_picker)
	format.add_child(_stock_picker)
	lbox.add_child(format)
	_arena_select = ArenaPicker.new()
	_arena_select.chosen.connect(func(id: String) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_arena(id))
	lbox.add_child(_arena_select)
	_twists_check = WackoToggle.new()
	_twists_check.button_pressed = Rules.TWISTS_DEFAULT_ON
	_twists_check.toggled.connect(func(on: bool) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_twists(on))
	lbox.add_child(_twists_check)
	_mayhem_button = MenuKit.button(lbox, "", Callable(), 18)
	_mayhem_button.toggle_mode = true
	_mayhem_button.tooltip_text = "Mayhem mode: every Twist in turn, a new one every %d seconds" % int(Rules.MAYHEM_EVERY)
	_mayhem_button.toggled.connect(func(on: bool) -> void:
		_sfx.play("ui_click", -3.0)
		_mayhem_label(on)
		Net.set_mayhem(on))
	_mayhem_label(false)
	# Start sits at the foot of the column, the one big gold thing on the screen.
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbox.add_child(push)
	# Leave sits small beside Start, so the column fits short windows.
	var foot := build_room_foot()
	lbox.add_child(foot)
	_leave_button = foot.get_child(0) as Button
	_leave_button.pressed.connect(func() -> void: _leave_to_menu(""))
	_juicy(_leave_button)
	_start_button = foot.get_child(1) as FitButton
	_start_button.pressed.connect(func() -> void: Net.start_match())
	_juicy(_start_button)

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UiStyle.hud_theme()
	layer.add_child(_hud)
	_hud_rows = HBoxContainer.new()
	_hud_rows.position = Vector2(12, 8)
	_hud_rows.add_theme_constant_override("separation", 14)
	_hud.add_child(_hud_rows)
	_course_score = _label(_hud, "", 23)
	_course_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_course_score.position = Vector2(18, 98)
	_course_score.add_theme_color_override("font_color", UiStyle.CREAM)
	_course_score.add_theme_color_override("font_outline_color", UiStyle.INK)
	_course_score.add_theme_constant_override("outline_size", 8)
	_course_score.visible = false
	_hole_map = GolfFuHoleMap.new()
	_hud.add_child(_hole_map)
	_ball_arrow = GolfFuBallArrow.new()
	_ball_arrow.z_index = 10  # over the plaque, gauges, charge bar and Signature icon
	_hud.add_child(_ball_arrow)
	# Top right, clear of the row of Balance gauges on the left: Round, Arena, clock.
	_plaque = HudPlaque.new()
	_hud.add_child(_plaque)
	_boss_hud = BossHud.new()
	_boss_hud.visible = false
	_hud.add_child(_boss_hud)
	_ai_speech = AiSpeech.new()
	_ai_speech.sfx = _sfx
	_hud.add_child(_ai_speech)
	_ladder_screen = LadderScreen.new()
	_hud.add_child(_ladder_screen)
	_ai_taunt = AiTaunt.new()
	_ai_taunt.sfx = _sfx
	_hud.add_child(_ai_taunt)
	_octo_taunt = OctopusTaunt.new()
	_octo_taunt.sfx = _sfx
	_hud.add_child(_octo_taunt)
	_nian_lao = NianLaoLines.new()
	_nian_lao.taunt = _ai_taunt
	_nian_lao.sfx = _sfx
	_hud.add_child(_nian_lao)
	_octo_prompt = OctopusPrompt.new()
	_hud.add_child(_octo_prompt)
	_banner = RoundBanner.new()
	_hud.add_child(_banner)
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
	_projectile_mark = ColorRect.new()
	_projectile_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_projectile_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_charge_bar.add_child(_projectile_mark)
	_sig_icon = SignatureCooldown.new()
	_hud.add_child(_sig_icon)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 0.92, 0.6, 0.0)
	_hud.add_child(_flash_rect)
	_edge_flash = EdgeFlash.new()
	_hud.add_child(_edge_flash)
	_parry_cue = ParryCue.new()
	_hud.add_child(_parry_cue)
	_hajime_cue = HajimeCue.new()
	_hud.add_child(_hajime_cue)
	_twist_cue = TwistCue.new()
	_hud.add_child(_twist_cue)
	_cut_hint = _label(_hud, "", 22)
	_cut_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_cut_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cut_hint.offset_top = -100
	_cut_hint.offset_bottom = -72
	_cut_hint.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	_cut_hint.add_theme_color_override("font_outline_color", UiStyle.LACQUER_DARK)
	_cut_hint.visible = false
	# The controls along the foot: keys in gold, what they do in cream (body face).
	var help := RichTextLabel.new()
	_help = help
	help.bbcode_enabled = true
	help.fit_content = true
	help.scroll_active = false
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -36
	help.offset_bottom = -8
	help.offset_left = 12
	help.offset_right = -12
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(help)
	_refresh_prompts()
	_tour_label = _label(_hud, "", 20)
	_tour_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tour_label.offset_left = -360
	_tour_label.offset_right = 360
	_tour_label.offset_top = 82
	_tour_label.offset_bottom = 116
	_tour_label.visible = false
	_tutorial_dialogue = TutorialDialogue.new()
	_tutorial_dialogue.visible = false
	_hud.add_child(_tutorial_dialogue)

	# After a match: Rematch, Change fighter, Leave.
	_rematch = RematchPanel.new()
	layer.add_child(_rematch)
	_rematch.rematch_toggled.connect(func(on: bool) -> void: _flow.vote_rematch(on))
	_rematch.change_fighter_requested.connect(func() -> void:
		_flow.vote_rematch(false)
		_show("lobby")
		_refresh_lobby())
	_rematch.leave_requested.connect(func() -> void: _leave_to_menu(""))
	# The overlays, over everything: the match menu and the Settings.
	_pause = PauseMenu.new()
	layer.add_child(_pause)
	_pause.resume_requested.connect(_pause.close)
	_pause.settings_requested.connect(_open_settings.bind(true))
	_pause.leave_confirmed.connect(func() -> void: _leave_to_menu(""))
	_pause.fighter_select_requested.connect(func() -> void:
		_pause.close()
		_flow.end_match())
	_settings_menu = SettingsMenu.new()
	layer.add_child(_settings_menu)
	_settings_menu.closed.connect(_on_settings_closed)


func _rebuild_hud_rows() -> void:
	for c in _hud_rows.get_children():
		c.queue_free()
	_balance_bars.clear()
	for p in room["players"]:
		var id := int(p["id"])
		var gauge := BalanceGauge.new()
		gauge.setup(String(p["animal"]), _color_of(id), _tag_name(id),
			int(p["wins"]))
		_hud_rows.add_child(gauge)
		_balance_bars[id] = gauge


func _update_hud() -> void:
	if _prompt_revision != InputPrompts.revision or _prompt_gongball != _in_gongball():
		_refresh_prompts()
	# The controls only where they teach (Training, the tutorial in it) or are
	# looked up (the match menu); a real fight keeps the foot of the screen clear.
	_help.visible = _training_on() or _pause.visible
	var ft := float(latest["ft"])
	var ringouts: Dictionary = latest.get("ringouts", {})
	var stock_counts: Dictionary = latest.get("stocks", {})
	for fa in latest["f"]:
		var id := int(fa[0])
		if _balance_bars.has(id):
			var gauge: BalanceGauge = _balance_bars[id]
			var out := int(fa[9]) == Fighter.State.FALLING or int(fa[9]) == Fighter.State.OUT
			var respawn_delay := Rules.STOCK_RESPAWN_TIME
			if _hazard is GolfFu:
				respawn_delay = Rules.GOLF_FU_RESPAWN_TIME
			elif _hazard is GongGolf:
				respawn_delay = Rules.GONG_RESPAWN_TIME
			var return_in := ceili(maxf(0.0, respawn_delay - (ft - float(ringouts[id])) - 0.0001)) if ringouts.has(id) else 0
			gauge.show_seal = not latest.has("boss")  # Boss Rush: the team pool shows instead
			gauge.set_stocks(int(stock_counts.get(id, -1)), return_in)
			gauge.set_value(float(fa[12]), out)
	var ph := int(latest["ph"])
	var pt := float(latest["pt"])
	var rn := int(latest["rn"])
	var golf := bool(latest.get("golf", false))
	var boss: Array = latest.get("boss", [])
	_boss_hud.set_state(boss, int(latest.get("pool", 0)))
	_octo_prompt.set_state(boss)
	if _boss_hud.visible:
		var gauges_end := 0.0
		for g: BalanceGauge in _balance_bars.values():
			gauges_end = maxf(gauges_end, g.get_global_rect().end.x)
		_boss_hud.fit_between(gauges_end, _plaque.get_global_rect().position.x)
	var course: Dictionary = latest.get("fu", {})
	var battle_golf := not course.is_empty()
	_course_score.visible = battle_golf
	var twist := ""
	if battle_golf:
		twist = "Race to the cup"
		var strokes: Dictionary = course["strokes"]
		_course_score.text = "%d shots" % int(strokes.get(my_id, 0))
		# Under the fighters' icons and Balance gauges, never over them.
		var rows := _hud_rows.get_global_rect()
		_course_score.position = Vector2(rows.position.x, rows.end.y + 6.0)
		if ringouts.has(my_id):
			var remaining := ceili(maxf(0.0, Rules.GOLF_FU_RESPAWN_TIME - (ft - float(ringouts[my_id]))))
			_course_score.text += "  ·  Back in %d" % remaining
	elif golf:
		var score: Array = latest.get("tws", [0, 0])
		twist = "Red %d   ·   Jade %d" % [int(score[0]), int(score[1])]
		if ringouts.has(my_id):
			var back := ceili(maxf(0.0, Rules.GONG_RESPAWN_TIME - (ft - float(ringouts[my_id]))))
			twist += "   ·   Back in %d" % back
	elif _twists.kind != "":
		twist = "%s  %ds" % [Rules.TWISTS[_twists.kind]["title"], ceili(_twists.time_left)]
	var arena_title := "Gongball" if golf else String(Rules.ARENAS.get(_arena_id, {"title": "Dojo"})["title"])
	if battle_golf:
		arena_title = String(Rules.golf_fu_hole(_arena_id)["title"])
	elif not boss.is_empty():
		arena_title = String(Rules.boss_of_arena(_arena_id).get("arena_title", arena_title))
	var pitch := _hazard as GongGolf if golf and not battle_golf else null
	var shown_secs := int(ft)
	if pitch != null:
		shown_secs = ceili(pitch.time_left() - 0.01)  # the match clock counts down, to 0:00
	_plaque.set_info(rn, arena_title, shown_secs,
		bool(latest["sd"]), twist, battle_golf)
	if ph != RoundSim.Phase.COUNTDOWN and _ai_speech.visible:
		_ai_speech.finish()
	# Boss Rush's ladder: [the rung fought, the run's first rung], and between rungs its screen.
	var lad: Array = latest.get("lad", [])
	var brk: Array = latest.get("brk", [])
	var boss_title := "BOSS RUSH"
	if lad.size() >= 2:
		boss_title = "BOSS %d OF %d" % [int(lad[0]) + 1, Rules.BOSS_ORDER.size()]
	if brk.size() >= 4 and float(brk[0]) >= 0.0:
		_ladder_screen.show_break(int(lad[0]), int(lad[1]), brk)
	else:
		_ladder_screen.visible = false
	match ph:
		RoundSim.Phase.COUNTDOWN when bool(latest.get("pr", false)):
			_banner.show_round("TRAINING", "练", "Nobody wins: whoever is rung out stands again", ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN when not boss.is_empty() and String(boss[0]) == "ai":
			# Its speech first (the countdown waits for it), then the usual banner.
			var cd := float(latest.get("cd", Rules.COUNTDOWN))
			if pt < cd - Rules.COUNTDOWN:
				var skip: Array = latest.get("skip", [0, 0])
				_ai_speech.show_at(pt, int(skip[0]), int(skip[1]))
				_banner.clear()
				if opts.has("screenshot") and pt > 7.0:
					_queue_boss_shot("speech_shot")
			else:
				_ai_speech.visible = false
				_banner.show_round(boss_title, "机", "Slip through its gaps, Parry the shot locked on you, strike when it overheats!",
					ceili(cd - pt))
		RoundSim.Phase.COUNTDOWN when not boss.is_empty() and String(boss[0]) == "nian":
			_banner.show_round(boss_title, "年", "Read its shadow on the screen, golf firecrackers at it, cut its strings!",
				ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN when not boss.is_empty() and String(boss[0]) == "octopus":
			# Low on the screen: it rises out of the sea behind the stern meanwhile.
			_banner.show_round(boss_title, "章", "Clash its club as it lands, golf its shots back, strike while it is stunned!",
				ceili(Rules.COUNTDOWN - pt), OCTOPUS_BANNER_Y)
		RoundSim.Phase.COUNTDOWN when not boss.is_empty() and String(boss[0]) == "dragon":
			_banner.show_round(boss_title, "龙", "Golf the Pearl into the glowing hole, then run up her back and strike her head!",
				ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN when not boss.is_empty():
			_banner.show_round(boss_title, "猪", "Bait its charge into a stump, then strike while it is stunned!",
				ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN when golf:
			_banner.show_round("GONGBALL", "锣", "Most gongs in %d minutes wins  ·  %s: trap, hold to dribble" \
				% [roundi(Rules.GONG_MATCH_TIME / 60.0), InputPrompts.labels("dribble")], ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN when battle_golf:
			_banner.show_round(arena_title.to_upper(), UiStyle.numeral(rn), "Race to the cup. Shove rivals off.", ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.COUNTDOWN:
			var point := _match_point()
			var final := point.size() >= 2
			_banner.show_round("FINAL ROUND" if final else "ROUND %d" % rn, "决" if final else UiStyle.numeral(rn),
				"Match point: %s" % point[0] if point.size() == 1 else "", ceili(Rules.COUNTDOWN - pt))
		RoundSim.Phase.FIGHT when pitch != null:
			if pitch.celebrate > 0.0 and pitch.kicker != Rules.NO_TEAM:
				var scorer := 1 - pitch.kicker
				_banner.show_result(TeamStyle.team_name(scorer), TeamStyle.color(scorer), "rings the gong!", "锣", false)
			elif pitch.kickoff > 0.0:
				_banner.show_round("KICKOFF", "锣", "Red %d  ·  Jade %d" % [int(pitch.score[0]), int(pitch.score[1])], 0)
			elif bool(latest["sd"]) and pitch.match_clock - Rules.GONG_MATCH_TIME < 2.0:
				_banner.show_sudden_death("GOLDEN GONG", "锣")
			else:
				_banner.clear()
		RoundSim.Phase.FIGHT when LookTime.now() - _boss_floor_at < BOSS_FLOOR_BANNER:
			_banner.show_sudden_death(String(_boss_banner[0]), String(_boss_banner[1]))
		RoundSim.Phase.FIGHT:
			if bool(latest["sd"]) and ft - float(latest.get("sda", Rules.SUDDEN_DEATH_AT)) < 2.0:
				_banner.show_sudden_death()
			else:
				_banner.clear()
		RoundSim.Phase.OVER when battle_golf:
			var winners: Array = course["winners"]
			var names := PackedStringArray()
			for id in winners:
				names.append(_tag_name(int(id)))
			var hole_winner := int(latest["w"])
			var result := "wins the hole" if bool(course["holed"]) else "wins by finishing closest"
			if names.size() == 1:
				result = "wins the course"
			elif names.size() > 1:
				result = "tie for first"
			_banner.show_result(" & ".join(names) if not names.is_empty() else _tag_name(hole_winner), UiStyle.GOLD_LIGHT,
				result, "胜", not winners.is_empty(), _course_totals(course))
		RoundSim.Phase.OVER when not boss.is_empty() and brk.size() >= 4 and float(brk[0]) >= 0.0:
			_banner.clear()  # the between-rungs screen says it all
		RoundSim.Phase.OVER when not boss.is_empty():
			var boss_name := String(Rules.boss(String(boss[0])).get("short", "Boss"))
			if brk.size() >= 4:
				_banner.show_result("The %s" % boss_name, UiStyle.GOLD_LIGHT, "is defeated!", "胜", false,
					"On up the ladder")
			elif int(latest["w"]) != RoundSim.NO_WINNER and lad.size() >= 2:
				_banner.show_result("The ladder", UiStyle.GOLD_LIGHT, "is climbed!", "冠", true,
					"Every Boss is defeated" if int(lad[1]) == 0 else "From rung %d to the top" % (int(lad[1]) + 1))
			elif int(latest["w"]) != RoundSim.NO_WINNER:
				_banner.show_result("The %s" % boss_name, UiStyle.GOLD_LIGHT, "is defeated!", "胜", true,
					"The whole team wins")
			else:
				_banner.show_result("The %s" % boss_name, UiStyle.LACQUER_HOT, "wins this time", "败", true,
					"The team's Stocks are spent")
		RoundSim.Phase.OVER:
			var mt := int(latest.get("mt", Rules.NO_TEAM))
			var wt := int(latest.get("wt", Rules.NO_TEAM))
			if mt != Rules.NO_TEAM:
				_banner.show_result(TeamStyle.team_name(mt), TeamStyle.color(mt), "wins the match!", "冠", true,
					_scoreline_pretty())
			elif int(latest["mw"]) != RoundSim.NO_WINNER:
				var mw := int(latest["mw"])
				_banner.show_result(_tag_name(mw), _color_of(mw), "wins the match!", "冠", true, _scoreline_pretty())
			elif bool(latest["d"]):
				_banner.show_result("", Color.WHITE, "Draw! The Round replays", "平", false)
			elif wt != Rules.NO_TEAM:
				_banner.show_result(TeamStyle.team_name(wt), TeamStyle.color(wt),
					"scores!" if golf else "wins the round", "胜", false)
			else:
				var w := int(latest["w"])
				_banner.show_result(_tag_name(w), _color_of(w), "wins the round", "胜", false)
	_update_name_tags()
	_maybe_text_shot(ph, ft, rn)
	_sig_icon.visible = me != null and not me.signature().is_empty() and _director == null
	if _sig_icon.visible:
		_sig_icon.set_signature(me.animal, me.sig_cooldown, float(me.signature().get("cooldown", 0.0)),
			me.can_signature(), InputPrompts.label("signature"))
	_charge_bar.visible = me != null and me.state == Fighter.State.CHARGING
	if me != null:
		_charge_bar.value = me.charge
	# Fully charged: Space now Flash Cuts instead of dodging (if the dodge is ready).
	_cut_hint.visible = _charge_bar.visible and me.charge >= Rules.FULL_CHARGE
	if _cut_hint.visible:
		var ready := me.dodge_cooldown <= 0.0
		_cut_hint.text = "%s  ·  FLASH CUT" % InputPrompts.label("dodge").to_upper() if ready \
			else "FLASH CUT  %.1fs" % me.dodge_cooldown
		_cut_hint.modulate = Color(1, 1, 1, 0.75 + 0.25 * sin(_match_time * 14.0)) if ready else Color(1, 1, 1, 0.5)
	elif _charge_bar.visible:
		var charge_time := me.stat("charge_time")
		var width := Rules.PROJECTILE_WINDOW / charge_time
		_projectile_mark.anchor_left = Rules.PROJECTILE_CHARGE - width
		_projectile_mark.anchor_right = Rules.PROJECTILE_CHARGE + width
		var sweet := Rules.projectile_ready(me.charge, charge_time)
		_projectile_mark.color = Color("c7ffe6") if sweet else Color("4bbb99")
		_cut_hint.visible = sweet
		_cut_hint.text = "Release  ·  %s" % ChargeProjectileFx.title(me.animal)
		_cut_hint.modulate = Color.WHITE
	if me != null and me.state == Fighter.State.LEDGE:
		_cut_hint.visible = true
		var prompt := "RELEASE, THEN PRESS" if me.prev_dodge else "PRESS"
		_cut_hint.text = "%s %s TO CLIMB  ·  %.1fs" % [prompt, InputPrompts.label("dodge").to_upper(),
			maxf(0.0, Rules.LEDGE_HANG_TIME - me.state_time)]
		_cut_hint.modulate = Color.WHITE


func _course_totals(course: Dictionary) -> String:
	var players := PackedStringArray()
	var totals: Dictionary = course["totals"]
	for id: int in totals:
		players.append("%s %d" % [_tag_name(id), int(totals[id])])
	return "  ·  ".join(players)


## --text-shots <dir> (debugging, needs a window): save each Round banner
## (announcement, sudden death, result) a moment in, and each Round 5 s into
## the fight, for checking the game's text by eye.
func _maybe_text_shot(ph: int, ft: float, rn: int) -> void:
	if not opts.has("text-shots"):
		return
	var key := ""
	if _banner.key() != "" and _banner.age() >= 0.95:
		key = _banner.key()
	elif ph == RoundSim.Phase.FIGHT and ft >= 5.0:
		key = "fight %d" % rn
	if key == "" or _text_shots.has(key):
		return
	_text_shots[key] = true
	var path := "%s/leapingtiger_text_%02d.png" % [String(opts["text-shots"]), _text_shots.size()]
	get_viewport().get_texture().get_image().save_png(path)
	print("[client] screenshot saved to %s (%s)" % [path, key])


## The name a fighter's tag and banners show: the player's name, without the
## " (bot)" a Bot's carries (its name is already its fighter's title).
func _tag_name(id: int) -> String:
	var n := _name_of(id)
	return n.trim_suffix(" (bot)") if bool(_player(id).get("bot", false)) else n


## The sides one Round win from the Match (names), from the Room's tally.
func _match_point() -> Array[String]:
	var out: Array[String] = []
	if _teams_on():
		var tw: Array = room.get("team_wins", [])
		for t in tw.size():
			if int(tw[t]) == Rules.WINS_TO_MATCH - 1:
				out.append(TeamStyle.team_name(t))
		return out
	for p in room.get("players", []):
		if int(p["wins"]) == Rules.WINS_TO_MATCH - 1:
			out.append(_tag_name(int(p["id"])))
	return out


## The Match's tally for its result: "Bao 3  ·  Lotus 1".
func _scoreline_pretty() -> String:
	var parts: PackedStringArray = []
	if _teams_on():
		var tw: Array = room.get("team_wins", [0, 0])
		for t in tw.size():
			parts.append("%s %d" % [TeamStyle.team_name(t), int(tw[t])])
	else:
		for p in room.get("players", []):
			parts.append("%s %d" % [_tag_name(int(p["id"])), int(p["wins"])])
	return "   ·   ".join(parts)


## Each name tag's state: dimmed once its fighter is out, a gold seal on the
## leader, hidden while a Round's result shows (the banner names the winner);
## then tags that would overlap on screen are stacked apart.
func _update_name_tags() -> void:
	var lead := -1
	var best := 0
	var tie := false
	for p in room.get("players", []):
		var w := int(p["wins"])
		if w > best:
			best = w
			lead = int(p["id"])
			tie = false
		elif w == best and w > 0:
			tie = true
	if tie or _teams_on():
		lead = -1
	var showing := int(latest["ph"]) != RoundSim.Phase.OVER
	var placed: Array = []  # [tag, screen position, half size px, world per px]
	for fa in latest["f"]:
		var id := int(fa[0])
		if not _views.has(id):
			continue
		var tag := (_views[id] as Node3D).get_node_or_null("NameTag") as NameTag
		if tag == null:
			continue
		var st := int(fa[9])
		tag.set_state(st == Fighter.State.FALLING or st == Fighter.State.OUT, id == lead)
		tag.visible = showing and _director == null  # a trailer shot shows no name tags
		var at := tag.anchor()
		if not showing or _camera.is_position_behind(at):
			tag.set_stack(0.0)
			continue
		var per_px := 2.0 * _camera.global_position.distance_to(at) * tan(deg_to_rad(_camera.fov) * 0.5) \
			/ maxf(1.0, get_viewport().get_visible_rect().size.y)
		placed.append([tag, _camera.unproject_position(at), tag.extent() * 0.5 / per_px, per_px])
	# Lowest on screen first (nearest the camera); each later tag rises above any it would cover.
	placed.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector2).y > (b[1] as Vector2).y)
	var done: Array = []
	for item: Array in placed:
		var pos: Vector2 = item[1]
		var half: Vector2 = item[2]
		var y := pos.y
		for other: Array in done:
			var o_pos: Vector2 = other[1]
			var o_half: Vector2 = other[2]
			if absf(pos.x - o_pos.x) < half.x + o_half.x and absf(y - o_pos.y) < half.y + o_half.y:
				y = minf(y, o_pos.y - (half.y + o_half.y))
		(item[0] as NameTag).set_stack((pos.y - y) * float(item[3]))
		done.append([item[0], Vector2(pos.x, y), half])


## The controls along the foot of the HUD, named for the device in hand and
## the player's bindings (InputPrompts).
func _refresh_prompts() -> void:
	_prompt_revision = InputPrompts.revision
	_prompt_gongball = _in_gongball()
	var entries := PackedStringArray([_key_help(InputPrompts.label("move"), "move")])
	if InputPrompts.gamepad:
		entries.append(_key_help(InputPrompts.label("aim"), "aim"))
	entries.append_array([
		_key_help("hold %s" % InputPrompts.labels("swing"), "charge a Swing, release to hit"),
		_key_help(InputPrompts.labels("dodge"), "Dodge"),
		_key_help(_parry_label(), "Parry")])
	if _in_gongball():
		entries.append(_key_help(InputPrompts.labels("dribble"), "trap, hold to dribble"))
	entries.append_array([
		_key_help(InputPrompts.labels("signature"), "Signature"),
		_key_help(InputPrompts.label("sprint"), "Sprint"),
		_key_help(InputPrompts.label("pause"), "menu")])
	_help.text = "[center]%s[/center]" % "   ·   ".join(entries)


## Parry's buttons for the controls help: in Gongball without the ones the
## dribble button takes over there (InputBindings.held_split).
func _parry_label() -> String:
	if not _in_gongball():
		return InputPrompts.labels("parry")
	var b := GameSettings.current().bindings
	var dev := InputPrompts.device()
	var taken := b.bindings_of(dev, "dribble")
	var out := PackedStringArray()
	for binding in b.bindings_of(dev, "parry"):
		if not taken.has(binding):
			out.append(InputBindings.label(binding, InputPrompts.pad_style))
	return " / ".join(out) if not out.is_empty() else "—"


## One entry of the controls help: the key in gold, what it does in cream.
func _key_help(key: String, does: String) -> String:
	return "[color=#%s]%s[/color] %s" % [UiStyle.GOLD_LIGHT.to_html(false), key, does]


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
	var model := build_fighter_model(animal, colour)
	FighterFace.of(model).preview(model, "pained")
	# Boss Rush never takes the big centre-screen smoosh, only the corner one: the Boss
	# fight goes on behind it.
	var big_gag := _ends_round(victim, data) and String(room.get("mode", "")) != Rules.MODE_BOSS_RUSH
	splat.launch(victim, animal, colour, model, from, _camera, big_gag)
	_music.duck(1.8, MusicPlayer.DUCK_DB if splat.big else MusicPlayer.DUCK_DB * 0.5)


## Whether losing this fighter leaves at most one side (a fighter, or a team) in the Round.
func _ends_round(victim: int, data: Dictionary) -> bool:
	var sides := {}
	if _teams_on():
		for p: Dictionary in room.get("players", []):
			sides[int(p["id"])] = int(p["team"])
	return SplatCue.ends_round(victim, data, sides)


## How fast a fighter is flying across the ground in this snapshot (m/s).
func _launch_speed(id: int, data: Dictionary) -> float:
	for fa in data["f"]:
		if int(fa[0]) == id:
			return Vector2(float(fa[4]), float(fa[6])).length()
	return 0.0


## A splat gag's sounds (the corner one quieter), and a jolt as the fighter hits the glass.
func _on_splat_cue(sound: String, splat: SplatCue) -> void:
	if _director != null:
		_director.note_cue(sound, splat.big)  # the trailer's music lands on the splat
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
	l.theme_type_variation = &"TitleLabel"
	return l


## A small caption over a field or section.
func _caption(parent: Node, text: String) -> Label:
	var l := _label(parent, text.to_upper(), UiStyle.SIZE_CAPTION)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.theme_type_variation = &"CaptionLabel"
	return l


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


## The foot of the Room's column: a slim Leave, and Start in all the width
## left, whose words always show in full (FitButton) and never widen the column.
static func build_room_foot() -> HBoxContainer:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var leave := Button.new()
	leave.text = "← Leave"
	leave.tooltip_text = "Leave the Room"
	leave.custom_minimum_size = Vector2(0, 78)
	leave.add_theme_font_size_override("font_size", 17)
	UiStyle.style_quiet_button(leave)
	_side_margins(leave, 11, -1)
	foot.add_child(leave)
	var start := FitButton.new(26)
	start.custom_minimum_size = Vector2(0, 78)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.style_hero_button(start, 26)
	start.add_theme_color_override("font_disabled_color", Color(UiStyle.INK, 0.72))
	_side_margins(start, 14, 5)
	foot.add_child(start)
	return foot


## Trims a styled button's side margins, and top and bottom unless `ends` is -1.
static func _side_margins(b: Button, sides: int, ends: int) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		if not b.has_theme_stylebox_override(state):
			continue
		var box := b.get_theme_stylebox(state)
		box.content_margin_left = sides
		box.content_margin_right = sides
		if ends >= 0:
			box.content_margin_top = ends
			box.content_margin_bottom = ends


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
	# Keys and a gamepad: a gold ring, and the same lift, on the focused button.
	MenuKit.focus_ring(b)
	b.focus_entered.connect(to.bind(1.04))
	b.focus_exited.connect(to.bind(1.0))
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
	# A plain full-screen Control, not a CenterContainer: that would grow past
	# the window to the panel's minimum size and so never shrink it.
	var center := Control.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	# Shrink the whole panel to fit a window too small for it (long fighter names,
	# a short or narrow window), and centre it, rather than let it run off screen.
	var fit := func() -> void:
		var need := panel.get_combined_minimum_size()
		if need.x <= 0.0 or need.y <= 0.0 or center.size.x <= 0.0:
			return
		panel.size = need
		var k := minf(1.0, minf(center.size.x * 0.97 / need.x, center.size.y * 0.97 / need.y))
		panel.pivot_offset = Vector2.ZERO
		panel.scale = Vector2(k, k)
		panel.position = ((center.size - need * k) * 0.5).floor()
	center.resized.connect(fit)
	panel.minimum_size_changed.connect(fit)
	panel.resized.connect(fit)
	return box


func _label(parent: Node, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


# --- Teams and bots (glossary: Team) -------------------------------------------

## Whether the Room is a training Room (ADR 0012).
func _training_on() -> bool:
	return bool(room.get("training", false))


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


## The Room list, bot controls and the match format selectors.
func _build_room_extras(parent: Control) -> void:
	_roster = RoomRoster.new()
	_roster.team_clicked.connect(func(id: int, team: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_team(id, team))
	_roster.level_clicked.connect(func(id: int, level: String) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_bot_level(id, level))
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
		Net.add_bot())
	_style_small_quiet(_add_bot_button)
	_juicy(_add_bot_button)
	row.add_child(_add_bot_button)
	_remove_bot_button = Button.new()
	_remove_bot_button.text = "− Remove bot"
	_remove_bot_button.tooltip_text = "The last bot added leaves"
	_remove_bot_button.pressed.connect(func() -> void:
		_sfx.play("ui_click", -3.0)
		Net.remove_bot())
	_style_small_quiet(_remove_bot_button)
	_juicy(_remove_bot_button)
	row.add_child(_remove_bot_button)
	_dummy_button = Button.new()
	_dummy_button.tooltip_text = "What the training dummy does: click to change"
	_dummy_button.pressed.connect(func() -> void:
		_sfx.play("ui_click", -3.0)
		var modes := Rules.DUMMY_MODES
		var i := modes.find(String(room.get("dummy", modes[0])))
		Net.set_training(modes[(i + 1) % modes.size()]))
	_style_small_quiet(_dummy_button)
	_juicy(_dummy_button)
	row.add_child(_dummy_button)
	_mode_picker = OptionButton.new()
	_mode_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_picker.tooltip_text = "Match mode"
	for title in ["Free-for-all", "Teams 2v2", "Gongball", "Golf-Fu", "Boss Rush"]:
		_mode_picker.add_item(title)
	_mode_picker.item_selected.connect(func(index: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_mode(Rules.MATCH_MODES[index]))
	_style_small_quiet(_mode_picker)
	_boss_picker = OptionButton.new()
	_boss_picker.tooltip_text = "The ladder of every Boss, or one Boss alone to practise"
	_boss_picker.add_item("Ladder")
	for b: String in Rules.BOSS_ORDER:
		_boss_picker.add_item(String(Rules.boss(b)["short"]))
	_boss_picker.item_selected.connect(func(index: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_boss(Rules.BOSS_LADDER if index == 0 else Rules.BOSS_ORDER[index - 1]))
	_style_small_quiet(_boss_picker)
	_rung_picker = OptionButton.new()
	_rung_picker.tooltip_text = "The Boss the ladder starts at"
	for i in Rules.BOSS_ORDER.size():
		_rung_picker.add_item("From %d: %s" % [i + 1, String(Rules.boss(Rules.BOSS_ORDER[i])["short"])])
	_rung_picker.item_selected.connect(func(index: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_rung(index))
	_style_small_quiet(_rung_picker)
	_hole_picker = OptionButton.new()
	_hole_picker.tooltip_text = "Play every hole of the course, or one hole alone"
	# Each item keeps its hole id (the full course, the holes, and on a
	# --test-holes run every test hole: GolfFuHolePicks).
	for h: String in GolfFuHolePicks.ids(Rules.test_holes):
		_hole_picker.add_item(GolfFuHolePicks.title(h))
		_hole_picker.set_item_metadata(_hole_picker.item_count - 1, h)
	_hole_picker.item_selected.connect(func(index: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_hole(String(_hole_picker.get_item_metadata(index))))
	_style_small_quiet(_hole_picker)
	_stock_picker = OptionButton.new()
	_stock_picker.tooltip_text = "Stocks each fighter starts with every Round"
	for count in range(Rules.MIN_STOCKS, Rules.MAX_STOCKS + 1):
		_stock_picker.add_item("%d %s" % [count, "Stock" if count == 1 else "Stocks"], count)
	_stock_picker.item_selected.connect(func(index: int) -> void:
		_sfx.play("ui_click", -3.0)
		Net.set_stocks(_stock_picker.get_item_id(index)))
	_style_small_quiet(_stock_picker)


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
	var training := _training_on()
	var mode := String(room.get("mode", Rules.MODE_TEAMS if _teams_on() else Rules.MODE_FREE_FOR_ALL))
	var golf := mode in [Rules.MODE_GONG_GOLF, Rules.MODE_GOLF_FU]
	var boss := mode == Rules.MODE_BOSS_RUSH  # its own arena, the team Stock pool, no Twists
	_add_bot_button.visible = not training
	_remove_bot_button.visible = not training
	_mode_picker.visible = not training
	_stock_picker.visible = not training and not golf and not boss
	_boss_picker.visible = not training and boss
	var boss_choice := Rules.clean_boss(String(room.get("boss", Rules.BOSS_LADDER)))
	_boss_picker.select(Rules.BOSS_ORDER.find(boss_choice) + 1)  # 0: the ladder
	_rung_picker.visible = _boss_picker.visible and boss_choice == Rules.BOSS_LADDER
	_rung_picker.select(Rules.clean_rung(int(room.get("rung", 0))))
	_hole_picker.visible = not training and mode == Rules.MODE_GOLF_FU
	var hole := String(room.get("hole", Rules.GOLF_FU_FULL_COURSE))
	var at := -1
	for i in _hole_picker.item_count:
		if String(_hole_picker.get_item_metadata(i)) == hole:
			at = i
	if at < 0 and Rules.is_golf_fu_test_hole(hole):
		# A test hole the host chose that this game doesn't list (it runs
		# without --test-holes): its own item at the end, kept.
		_hole_picker.add_item(GolfFuHolePicks.title(hole))
		_hole_picker.set_item_metadata(_hole_picker.item_count - 1, hole)
		at = _hole_picker.item_count - 1
	_hole_picker.select(maxi(0, at))
	_twists_check.visible = not training and not golf and not boss
	_mayhem_button.visible = _twists_check.visible and _twists_check.button_pressed
	_arena_select.visible = not golf and not boss
	_dummy_button.visible = training
	if training:
		_dummy_button.text = "Dummy:  %s" % String(Rules.DUMMY_MODE_TITLES.get(String(room.get("dummy", "")), "?"))
	var players: Array = room.get("players", [])
	var bots := players.filter(func(p: Dictionary) -> bool: return bool(p.get("bot", false))).size()
	_add_bot_button.disabled = players.size() >= Rules.MAX_PLAYERS
	_remove_bot_button.disabled = bots == 0
	_mode_picker.select(maxi(0, Rules.MATCH_MODES.find(mode)))
	var stock_count := int(room.get("stocks", Rules.DEFAULT_STOCKS))
	_stock_picker.select(_stock_picker.get_item_index(stock_count))


## Dev and playtest flags, sent once on entering a Room: --add-bots N adds N
## server bots (at --bot-level L), --teams turns Teams mode on.
func _apply_room_opts() -> void:
	# --mode M: the Room's match mode (Rules.MATCH_MODES), first so a bot's start sees it.
	if opts.has("mode"):
		Net.set_mode(String(opts["mode"]))
	# --boss B: Boss Rush's Boss (Rules.BOSSES).
	if opts.has("boss"):
		Net.set_boss(String(opts["boss"]))
	# --rung N: the ladder's starting rung (1 for the first Boss).
	if opts.has("rung"):
		Net.set_rung(int(opts["rung"]) - 1)
	# --hole ID: Golf-Fu plays this one hole (Rules.GOLF_FU_COURSES, or a test
	# hole (Rules.GOLF_FU_TEST_COURSES or a gimmick family's "test_<key>") if
	# the host runs with --test-holes);
	# --hole course: the full course.
	if opts.has("hole"):
		Net.set_hole(String(opts["hole"]))
	for i in int(opts.get("add-bots", 0)):
		Net.add_bot(_opt_bot_level())
	if opts.has("teams"):
		Net.set_teams(true)


## The Mayhem mode button's words for on or off.
func _mayhem_label(on: bool) -> void:
	_mayhem_button.text = "MAYHEM MODE: ON" if on else "Mayhem mode: off"
