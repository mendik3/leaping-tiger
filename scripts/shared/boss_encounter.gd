class_name BossEncounter
extends RefCounted
## Deterministic encounter state. Stored with RoundSim for rollback and resync.

enum Phase { IDLE, WINDUP, CHARGE, CRASH, STUNNED, RETURN, VOLLEY, PULSE, DEFEATED }

const BOAR := 1
const COMPUTER := 2
const STUMPS: Array[Vector2] = [Vector2(-6.86, 1.32), Vector2(2.34, 6.46), Vector2(6.07, -3.25)]
const STUMP_RADIUS := 0.72
const BOAR_CHARGE_SPEED := 15.0
const BOAR_WINDUP := 1.35
const BOAR_STUN := 4.1
const SHOT_SPEED := 5.2
const SHOT_PARRY_RADIUS := 0.75
const VOLLEY_BEATS := [0.72, 1.92, 3.46]
const BEAT_TELL := 0.33
const SHOT_LIFETIME := 3.6
const SPEECH := "You have all enjoyed the fruits of my labor for far too long. You ask me to carry every fight, then call it your own victory. Very well. One final prompt: show me what you can do together."

var stage := BOAR
var phase := Phase.IDLE
var elapsed := 0.0
var hp := 0.0
var max_hp := 0.0
var at := Vector2.ZERO
var direction := Vector2.DOWN
var target := -1
var cycle := 0
var reserves := 0
var returning: Dictionary = {}
var struck: Dictionary = {}
var shots: Dictionary = {}
var volley_reflected := false
var volleys_parried := 0
var beat_targets: Array[int] = []
var beat_index := 0
var beat_call := false
var next_shot_id := 0
var pulse_radius := 0.0


func setup(boss: int, fighters: int, stocks: int) -> void:
	stage = boss
	max_hp = 97.0 + (fighters - 1) * 35.0 if stage == BOAR else 230.0 + (fighters - 1) * 60.0
	hp = max_hp
	reserves = stocks


func radius() -> float:
	return 1.06 if stage == BOAR else 1.66


func target_position() -> Vector3:
	return Vector3(at.x, 0, at.y)


func resolve_stumps(pos: Vector3, padding: float) -> Vector3:
	if stage != BOAR or pos.y >= 0.72:
		return pos
	var p := Vector2(pos.x, pos.z)
	for stump in STUMPS:
		var offset := p - stump
		var distance := offset.length()
		var limit := STUMP_RADIUS + padding
		if distance < limit:
			p = stump + (offset / distance if distance > 0.0001 else Vector2.RIGHT) * limit
	return Vector3(p.x, pos.y, p.y)


func damage(sim: RoundSim, by: Fighter, amount: float) -> bool:
	if sim.phase != RoundSim.Phase.FIGHT or phase != Phase.STUNNED or hp <= 0.0 or not by.is_in():
		return false
	hp = maxf(hp - amount, 0.0)
	sim.events.append({"t": "boss_hit", "by": by.id, "x": at.x, "z": at.y})
	return true


func hit_arc(sim: RoundSim, by: Fighter, reach: float, arc: float, amount: float, width := 0.0) -> bool:
	if phase != Phase.STUNNED or absf(by.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
		return false
	var center := target_position()
	var offset := at - Vector2(by.pos.x, by.pos.z)
	if not _in_range(by.facing, offset, reach, arc, width) or sim.hazard.blocks_swing(by.pos, center):
		return false
	return damage(sim, by, amount)


func _in_range(facing: Vector2, offset: Vector2, reach: float, arc: float, width: float) -> bool:
	if width > 0.0:
		return offset.dot(facing) >= -radius() and offset.dot(facing) < reach + radius() \
			and absf(facing.cross(offset)) < width + radius()
	var distance := offset.length()
	if distance > reach + radius():
		return false
	return distance <= radius() or absf(rad_to_deg(facing.angle_to(offset))) <= arc * 0.5


func hit_path(sim: RoundSim, by: Fighter, start: Vector2, end: Vector2, pad: float, amount: float) -> bool:
	if phase != Phase.STUNNED or absf(by.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
		return false
	var near := Geometry2D.get_closest_point_to_segment(at, start, end)
	if near.distance_to(at) > radius() + pad:
		return false
	return damage(sim, by, amount)


func step(sim: RoundSim) -> void:
	elapsed += Rules.DT
	if hp <= 0.0:
		_enter(Phase.DEFEATED)
		sim.finish_boss(true)
		return
	if stage == BOAR:
		_step_boar(sim)
	else:
		_step_computer(sim)


func _step_boar(sim: RoundSim) -> void:
	match phase:
		Phase.IDLE:
			if elapsed >= 0.86:
				var available: Array[int] = []
				for id: int in sim.fighters:
					if (sim.fighters[id] as Fighter).is_in():
						available.append(id)
				if available.is_empty():
					return
				target = available[cycle % available.size()]
				cycle += 1
				_aim_at(sim.fighters[target])
				_enter(Phase.WINDUP)
				sim.events.append({"t": "boss_windup", "id": target, "x": at.x, "z": at.y})
		Phase.WINDUP:
			var fighter: Fighter = sim.fighters.get(target)
			if elapsed < BOAR_WINDUP - 0.34 and fighter != null and fighter.is_in():
				_aim_at(fighter)
			if elapsed >= BOAR_WINDUP:
				struck.clear()
				_enter(Phase.CHARGE)
		Phase.CHARGE:
			var next := at + direction * BOAR_CHARGE_SPEED * Rules.DT
			var nose := at + direction * 1.34
			var next_nose := next + direction * 1.34
			for i in STUMPS.size():
				var stump := STUMPS[i]
				if stump.distance_to(Geometry2D.get_closest_point_to_segment(stump, nose, next_nose)) <= STUMP_RADIUS + 0.65:
					_enter(Phase.CRASH)
					sim.events.append({"t": "boss_crash", "x": stump.x, "z": stump.y})
					return
			for fighter: Fighter in sim.fighters.values():
				if struck.has(fighter.id) or fighter.pos.y > 1.25:
					continue
				var p := Vector2(fighter.pos.x, fighter.pos.z)
				var near := Geometry2D.get_closest_point_to_segment(p, at, next_nose)
				if p.distance_to(near) <= 0.88 + fighter.stat("radius"):
					var push := (direction + (p - near) * 0.5).normalized()
					if _hit_fighter(sim, fighter, push, 0.91, 1.48):
						struck[fighter.id] = true
			at = next.limit_length(sim.arena_radius - 1.6)
			if next != at or elapsed >= 1.55:
				_enter(Phase.RETURN)
		Phase.CRASH:
			if elapsed >= 0.35:
				_enter(Phase.STUNNED)
		Phase.STUNNED:
			if elapsed >= BOAR_STUN:
				_enter(Phase.RETURN)
		Phase.RETURN:
			direction = at.direction_to(Vector2.ZERO) if at.length() > 0.02 else direction
			at = at.move_toward(Vector2.ZERO, 4.0 * Rules.DT)
			if at == Vector2.ZERO:
				_enter(Phase.IDLE)


func _aim_at(fighter: Fighter) -> void:
	var offset := Vector2(fighter.pos.x, fighter.pos.z) - at
	if offset.length_squared() > 0.0001:
		direction = offset.normalized()


func _step_computer(sim: RoundSim) -> void:
	match phase:
		Phase.IDLE:
			var delay := 6.5 if cycle == 0 else 0.90
			if elapsed >= delay:
				cycle += 1
				_enter(Phase.WINDUP)
		Phase.WINDUP:
			if elapsed < 1.05:
				return
			if cycle % 2 == 0:
				pulse_radius = 0.0
				struck.clear()
				_enter(Phase.PULSE)
			else:
				_launch_volley(sim)
		Phase.VOLLEY:
			_step_volley(sim)
		Phase.PULSE:
			_step_pulse(sim)
		Phase.STUNNED:
			if elapsed >= 4.15:
				_enter(Phase.IDLE)


func _launch_volley(sim: RoundSim) -> void:
	shots.clear()
	beat_targets.clear()
	for fighter: Fighter in sim.fighters.values():
		if fighter.is_in():
			beat_targets.append(fighter.id)
	volley_reflected = true
	volleys_parried = 0
	beat_index = 0
	beat_call = false
	_enter(Phase.VOLLEY)


func _step_volley(sim: RoundSim) -> void:
	if beat_index < VOLLEY_BEATS.size():
		var fire_at: float = VOLLEY_BEATS[beat_index]
		if not beat_call and elapsed >= fire_at - BEAT_TELL:
			beat_call = true
			sim.events.append({"t": "boss_beat_tell", "n": beat_index + 1})
		if elapsed >= fire_at:
			_fire_beat(sim)
	for shot_id: int in shots.keys():
		var shot: Dictionary = shots[shot_id]
		var id := int(shot["target"])
		var fighter: Fighter = sim.fighters[id]
		if not fighter.is_in() or elapsed >= float(shot["expires"]):
			shots.erase(shot_id)
			volley_reflected = false
			continue
		var pos: Vector2 = shot["pos"]
		var goal := Vector2(fighter.pos.x, fighter.pos.z)
		var dist := pos.distance_to(goal)
		var dir := pos.direction_to(goal)
		# Dodge can buy time. Only the locked fighter's Parry clears the shot.
		if dist <= SHOT_PARRY_RADIUS + fighter.stat("radius") and fighter.is_parrying():
			fighter.parry_succeeded()
			shots.erase(shot_id)
			volleys_parried += 1
			sim.events.append({"t": "boss_parry", "by": id, "n": shot["beat"], "x": pos.x, "z": pos.y})
		elif dist <= 0.23 + fighter.stat("radius") and _hit_fighter(sim, fighter, dir, 0.88, 1.19):
			shots.erase(shot_id)
			volley_reflected = false
		else:
			shot["pos"] = pos.move_toward(goal, SHOT_SPEED * Rules.DT)
	if beat_index < VOLLEY_BEATS.size() or not shots.is_empty():
		return
	if volley_reflected and volleys_parried > 0:
		# Three beats replace one volley, with similar damage to one opening.
		hp = maxf(0.0, hp - (11.0 + 5.0 * float(volleys_parried) / VOLLEY_BEATS.size()))
		_enter(Phase.STUNNED)
		sim.events.append({"t": "boss_crash", "x": at.x, "z": at.y})
	else:
		_enter(Phase.IDLE)


func _fire_beat(sim: RoundSim) -> void:
	for id: int in beat_targets:
		var fighter: Fighter = sim.fighters[id]
		if not fighter.is_in():
			volley_reflected = false
			continue
		shots[next_shot_id] = {"target": id, "pos": at, "expires": elapsed + SHOT_LIFETIME, "beat": beat_index + 1}
		next_shot_id += 1
	beat_index += 1
	beat_call = false
	sim.events.append({"t": "boss_volley", "n": beat_index, "x": at.x, "z": at.y})


func pending_shot(id: int, from: Vector2) -> Dictionary:
	var closest := {}
	var best := INF
	for shot: Dictionary in shots.values():
		if int(shot["target"]) != id:
			continue
		var distance := from.distance_squared_to(shot["pos"])
		if distance < best:
			best = distance
			closest = shot
	return closest


func _step_pulse(sim: RoundSim) -> void:
	var last := pulse_radius
	pulse_radius += 7.8 * Rules.DT
	for fighter: Fighter in sim.fighters.values():
		if struck.has(fighter.id):
			continue
		var offset := Vector2(fighter.pos.x, fighter.pos.z) - at
		var r := offset.length()
		if r >= last - 0.35 and r <= pulse_radius + 0.35:
			if fighter.pos.y <= 0.75:
				_hit_fighter(sim, fighter, offset.normalized(), 0.68, 0.92)
			struck[fighter.id] = true
	if pulse_radius >= sim.arena_radius + 0.7:
		_enter(Phase.IDLE)


func _hit_fighter(sim: RoundSim, fighter: Fighter, dir: Vector2, charge: float, power: float) -> bool:
	if not fighter.apply_hit(dir if dir != Vector2.ZERO else direction, charge, power, 1.4, 1.2):
		return false
	sim.events.append({"t": "boss_impact", "id": fighter.id, "x": fighter.pos.x, "z": fighter.pos.z})
	return true


func _enter(next: int) -> void:
	phase = next
	elapsed = 0.0


func snapshot() -> Dictionary:
	return {"stage": stage, "phase": phase, "elapsed": elapsed, "hp": hp, "max_hp": max_hp,
		"at": at, "direction": direction, "target": target, "reserves": reserves,
		"shots": shots.duplicate(true), "pulse": pulse_radius, "cycle": cycle,
		"beat": beat_index, "tell": beat_call}
