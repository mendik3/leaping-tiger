class_name TrailerDirector
extends Node
## --trailer-shot <name> (a dev tool for making the trailer, tools/trailer/):
## plays one staged gameplay shot of TrailerShots with no server. A Room and
## its MatchSim run right here in the client, every fighter's input comes from
## the shot's script (a Swing held so long, a Combo tapped out, a Parry, a
## Signature at someone, or the shared BotBrain), and each tick's snapshot is
## handed to the client as if it had come over the network, so the Arena, the
## fighters, their effects, sounds and the Smash splat gag are the game's own.
## The director also flies the camera, can slow time down, and lays the
## trailer's captions over the picture. Recorded with Godot's Movie Maker
## (--write-movie), which runs at a fixed frame rate, so a shot plays out the
## same every time.
##
## Client only, never part of a real match. The sim is the game's code
## (scripts/shared, scripts/server) run unchanged; the director steps the
## Room's MatchSim itself, one tick per physics frame, with no rollback (every
## input is known on time).

const SPECTATOR_ID := 1  ## the client watches as nobody's fighter
const FIRST_ID := 2

## A Room that hands its state straight to this client instead of sending
## it over the network.
class DirectedRoom extends Room:
	var director: TrailerDirector

	func _init(d: TrailerDirector) -> void:
		super("ZOOZ")
		director = d
		send = func(_peer: int, _kind: String, _data: Variant) -> void: pass  # nothing goes out

	func broadcast_state() -> void:
		var list: Array = []
		for id in players:
			var p: Dictionary = players[id]
			list.append({"id": id, "name": p["name"], "animal": p["animal"], "wins": p["wins"],
				"team": p["team"], "bot": false})
		director.client._on_room_state({"code": code, "phase": "match" if in_match else "lobby",
			"players": list, "arena": arena_choice, "twists": twists, "teams": teams,
			"team_wins": team_wins.duplicate()})
		director.client.my_id = SPECTATOR_ID  # _on_room_state takes Net's id (none here)

	## The shot's Match, stepped by the director.
	func match_sim() -> MatchSim:
		return session.match_sim

	## The current snapshot with this tick's events, as the client draws it.
	func send_snapshot() -> void:
		var m := match_sim()
		var snap := m.snapshot(SPECTATOR_ID)
		snap["ack"] = -1
		director.on_snapshot(snap)


var client: Node  ## client.gd
var spec: Dictionary
var room: DirectedRoom
var ids: Array[int] = []  ## fighter id of each of the shot's fighters, by index
var _t: float = 0.0  ## seconds of fight (sim time)
var _ticks: int = 0
var _seq: int = 0
var _frame: int = 0  ## frames drawn since the shot began (the movie's frame number)
var _brains: Dictionary = {}  ## index -> BotBrain
var _cam_now: Dictionary = {}  ## the camera's current (eased) settings
var _focus := Vector3.ZERO
var _focus_set := false
var _caption: TrailerCaption
var _done := false
var _log: FileAccess
var _finished: Dictionary = {}  ## act index -> true once a Combo's finisher is under way
var _seen: Dictionary = {}  ## "hit:<index>" (first struck) / "<event>:<index>" -> shot time it happened


func _init(c: Node, shot_name: String) -> void:
	client = c
	spec = TrailerShots.get_shot(shot_name)
	name = "TrailerDirector"


func _ready() -> void:
	LookTime.start_movie()
	if client.opts.has("trailer-log"):
		_log = FileAccess.open(String(client.opts["trailer-log"]), FileAccess.WRITE)
	client.my_id = SPECTATOR_ID
	room = DirectedRoom.new(self)
	room.arena_choice = String(spec.get("arena", "dojo"))
	room.twists = false
	var fighters: Array = spec["fighters"]
	for i in fighters.size():
		var fd: Dictionary = fighters[i]
		var id := FIRST_ID + i
		ids.append(id)
		room.add_player(id, Rules.title_of(String(fd["animal"])), String(fd["animal"]))
		_brains[i] = BotBrain.new(1000 + i)
	room.start_match()
	var sim := room.sim
	for i in fighters.size():
		var fd: Dictionary = fighters[i]
		var f: Fighter = sim.fighters[ids[i]]
		var at: Vector2 = fd.get("at", Vector2(f.pos.x, f.pos.z))
		f.pos = Vector3(at.x, 0.0, at.y)
		var face: Vector2 = fd.get("face", Vector2.ZERO)
		if face == Vector2.ZERO:
			face = _to(i, _nearest_opponent(i))
		if face != Vector2.ZERO:
			f.facing = face.normalized()
		if fd.has("balance"):
			f.balance = float(fd["balance"])
	if not bool(spec.get("countdown", false)):
		sim.phase = RoundSim.Phase.FIGHT
		sim.phase_time = 0.0
	_cam_now = (spec.get("cam", {}) as Dictionary).duplicate()
	_caption = TrailerCaption.new()
	client._hud.add_child(_caption)
	_hide_hud()
	_note("start", {})
	room.send_snapshot()  # the opening picture, before the first tick


## The trailer shows the fight, not the controls: no gauges, plaque, charge
## bar or key help, and no name tags.
func _hide_hud() -> void:
	for n: Control in [client._hud_rows, client._plaque, client._charge_bar, client._sig_label, client._cut_hint]:
		n.visible = false
		n.modulate.a = 0.0
	for c in client._hud.get_children():
		if c is RichTextLabel:
			(c as Control).visible = false


func on_snapshot(snap: Dictionary) -> void:
	for ev: Dictionary in snap["ev"]:
		_note("ev", ev)
		var who := int(ev.get("to", ev.get("id", -1)))
		var key := "%s:%d" % [String(ev["t"]), ids.find(who)]
		if not _seen.has(key):
			_seen[key] = _t
	client._on_snapshot(snap)


func _physics_process(_delta: float) -> void:
	if _done or room == null or not room.in_match:
		return
	var sim := room.sim
	for a: Dictionary in spec.get("acts", []):
		var lt := _t - _start(a)
		if lt < 0.0 or lt > _dur(a) + 0.0001:
			continue
		match String(a["do"]):
			"zero":
				var z: Fighter = sim.fighters[ids[int(a["who"])]]
				z.balance = 0.0
				z.since_hit = 0.0  # no regaining Balance before the hit lands
			"balance":
				(sim.fighters[ids[int(a["who"])]] as Fighter).balance = float(a["value"])
	var inputs := {}
	for i in ids.size():
		var f := _input_for(i)
		f.seq = _seq
		inputs[ids[i]] = f
	_seq += 1
	var m := room.match_sim()
	m.step(inputs)
	if m.sim.phase == RoundSim.Phase.OVER:
		m.over_time = 0.0  # one Round per shot: the winner keeps dancing, no next Round's run-in
	room.send_snapshot()
	_t += Rules.DT
	_ticks += 1
	_time_scale()


func _process(delta: float) -> void:
	LookTime.advance(delta)
	_frame += 1
	if _done:
		return
	_caption.update_at(_t, spec.get("captions", []))
	if _t >= float(spec.get("len", 5.0)):
		_done = true
		_note("end", {})
		if _log != null:
			_log.close()
		get_tree().quit()


## Slow motion where the shot asks for it ("slow" acts): Movie Maker records
## at a fixed rate, so the fight really plays slower on the picture.
func _time_scale() -> void:
	var scale := 1.0
	for a: Dictionary in spec.get("acts", []):
		if String(a["do"]) != "slow":
			continue
		var lt := _t - _start(a)
		var d := float(a.get("dur", 0.5))
		if lt >= 0.0 and lt <= d:
			var s := float(a.get("scale", 0.3))
			var ramp := float(a.get("ramp", 0.12))
			var k := minf(smoothstep(0.0, ramp, lt), 1.0 - smoothstep(d - ramp, d, lt))
			scale = minf(scale, lerpf(1.0, s, k))
	Engine.time_scale = scale


## When an act starts: at its "t", or with "after" ("hit", "parry"…) that long
## ("delay") after the first such event on its fighter (INF until then).
func _start(a: Dictionary) -> float:
	if not a.has("after"):
		return float(a.get("t", 0.0))
	var key := "%s:%d" % [String(a["after"]), int(a.get("on", a.get("who", -1)))]
	return float(_seen[key]) + float(a.get("delay", 0.0)) if _seen.has(key) else INF


## How long an act lasts once it starts.
func _dur(a: Dictionary) -> float:
	match String(a["do"]):
		"swing":
			return float(a.get("hold", 0.5)) + 0.1
		"combo":
			return float(a.get("dur", 1.6))
		"cut":
			return float(a.get("hold", _charge_time(int(a["who"])) + 0.25)) + 0.3
		"parry":
			return 0.12
		"sig":
			return maxf(0.1, float(a.get("steer", 0.1)))
		"dodge":
			return float(a.get("dur", 0.1))
	return float(a.get("dur", 0.0))


func _charge_time(i: int) -> float:
	return (room.sim.fighters[ids[i]] as Fighter).stat("charge_time")


## Fighter i's input this tick: the shot's acts for it, else it stands and faces its nearest opponent.
func _input_for(i: int) -> InputFrame:
	var sim := room.sim
	var me: Fighter = sim.fighters[ids[i]]
	var f := InputFrame.new()
	var opp := _nearest_opponent(i)
	f.aim = _to(i, opp)
	var acts: Array = spec.get("acts", [])
	for n in acts.size():
		var a: Dictionary = acts[n]
		if not a.has("who") or int(a["who"]) != i:
			continue
		var lt := _t - _start(a)
		if lt < -0.0001 or lt > _dur(a) + 0.0001:
			continue
		if a.has("at"):
			f.aim = _aim_at(i, a["at"])
		var k := int(round(lt / Rules.DT))
		match String(a["do"]):
			"move":
				var d := _aim_at(i, a.get("to", a.get("at", opp)))
				f.move = d * float(a.get("speed", 1.0))
				if not a.has("at"):
					f.aim = d
				var goal: Variant = a.get("to", null)
				if goal is Vector2 and Vector2(me.pos.x, me.pos.z).distance_to(goal) < 0.25:
					f.move = Vector2.ZERO
			"swing":
				f.swing = lt < float(a.get("hold", 0.5))
			"combo":
				if me.state == Fighter.State.COMBO and me.combo_hit >= Rules.combo_hits(me.animal):
					_finished[n] = true
				f.swing = k % 4 < 2 and not _finished.has(n)
			"cut":
				var hold := float(a.get("hold", _charge_time(i) + 0.25))
				f.swing = true
				f.dodge = lt >= hold and lt < hold + 0.1
			"parry":
				f.parry = true
			"sig":
				f.signature = k < 2
				if a.has("to"):
					f.move = _aim_at(i, a["to"])
			"dodge":
				f.dodge = k < 2
				if a.has("dir"):
					f.move = (a["dir"] as Vector2).normalized()
				elif a.has("to"):
					f.move = _aim_at(i, a["to"])
			"bot":
				var targets: Array = []
				for j in ids.size():
					if j == i:
						continue
					var o: Fighter = sim.fighters[ids[j]]
					targets.append({"pos": o.pos, "state": o.state})
				(_brains[i] as BotBrain).think(me, targets, sim.arena_radius, f, sim.hazard)
		if a.has("to") and String(a["do"]) in ["swing", "combo", "cut", "parry"]:
			f.move = _aim_at(i, a["to"])  # walking in while it winds up
	return f


## A direction on the ground from fighter i to `at`: another fighter's index, or a point.
func _aim_at(i: int, at: Variant) -> Vector2:
	if at is Vector2:
		var me: Fighter = room.sim.fighters[ids[i]]
		var d: Vector2 = (at as Vector2) - Vector2(me.pos.x, me.pos.z)
		return d.normalized() if d.length() > 0.01 else Vector2.ZERO
	return _to(i, int(at))


func _to(i: int, j: int) -> Vector2:
	if j < 0 or j == i:
		return Vector2.ZERO
	var a: Fighter = room.sim.fighters[ids[i]]
	var b: Fighter = room.sim.fighters[ids[j]]
	var d := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z)
	return d.normalized() if d.length() > 0.01 else Vector2.ZERO


func _nearest_opponent(i: int) -> int:
	var me: Fighter = room.sim.fighters[ids[i]]
	var best := -1
	var dist := INF
	for j in ids.size():
		var o: Fighter = room.sim.fighters[ids[j]]
		if j == i or not o.is_in():
			continue
		var d := o.pos.distance_to(me.pos)
		if d < dist:
			dist = d
			best = j
	return best


## The shot's camera: it frames the fighters it is told to follow (all still
## standing by default) from a distance, height and angle that can change over
## the shot ("cams": [[t, {...}], ...]), easing between them.
func place_camera(cam: Camera3D, jitter: Vector3, delta: float) -> float:
	var want: Dictionary = (spec.get("cam", {}) as Dictionary).duplicate()
	for step: Array in spec.get("cams", []):
		if _t >= float(step[0]):
			want.merge(step[1] as Dictionary, true)
	var rate := float(want.get("ease", 3.0))
	var k := 1.0 - exp(-rate * delta)
	for key in ["dist", "pitch", "yaw", "fov", "lift"]:
		var target := float(want.get(key, _cam_default(key)))
		var now := float(_cam_now.get(key, target))
		_cam_now[key] = lerpf(now, target, k)
	var focus := _focus_point(want)
	if not _focus_set:
		_focus = focus
		_focus_set = true
	_focus = _focus.lerp(focus, 1.0 - exp(-float(want.get("follow_rate", 4.0)) * delta))
	var pitch := deg_to_rad(float(_cam_now["pitch"]))
	var yaw := deg_to_rad(float(_cam_now["yaw"]))
	var dist := float(_cam_now["dist"])
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	var look := _focus + Vector3(0, float(_cam_now["lift"]), 0)
	cam.look_at_from_position(look + off + jitter, look + jitter)
	return float(_cam_now["fov"])


func _cam_default(key: String) -> float:
	return {"dist": 12.0, "pitch": 42.0, "yaw": 0.0, "fov": 45.0, "lift": 0.6}[key]


func _focus_point(want: Dictionary) -> Vector3:
	if want.has("point"):
		var p: Vector2 = want["point"]
		return Vector3(p.x, 0.0, p.y)
	var who: Array = want.get("focus", range(ids.size()))
	var sum := Vector3.ZERO
	var n := 0
	for i: int in who:
		var view: Node3D = client._views.get(ids[i])
		var f: Fighter = room.sim.fighters[ids[i]]
		if view == null or not f.is_in():
			continue
		sum += Vector3(view.position.x, clampf(view.position.y, 0.0, 2.0) * 0.4, view.position.z)
		n += 1
	if n == 0:
		return _focus
	return sum / float(n)


## A Smash splat gag's sound cue (client.gd), logged with its frame.
func note_cue(sound: String, big: bool) -> void:
	_note("cue", {"t": sound, "big": big})


func _note(kind: String, ev: Dictionary) -> void:
	var line := "frame=%d t=%.3f %s %s" % [_frame, _t, kind, JSON.stringify(ev)]
	print("[trailer] " + line)
	if _log != null:
		_log.store_line(line)
