class_name TutorialGuide
extends RefCounted
## Client-side lesson progress, driven by simulation snapshots and events.

signal dummy_mode_requested(mode: String)

enum Lesson { MOVE, COMBO, SWING, PROJECTILE, SPIN, FLASH_CUT, SIGNATURE, DODGE, PARRY, SHOT_PARRY, HIT, RECOVERY,
	LEDGE, DONE }

## What the Dummy does from a lesson on (Rules.DUMMY_MODES), until the next one listed.
const DUMMY := {Lesson.PARRY: "swings", Lesson.SHOT_PARRY: "shoots", Lesson.HIT: "still", Lesson.RECOVERY: "swings",
	Lesson.LEDGE: "still", Lesson.DONE: "still"}
## Lessons that take timing: after Rules.TUTORIAL_PATIENCE seconds Bao moves on, so nobody is stuck.
const PATIENT: Array[Lesson] = [Lesson.PROJECTILE, Lesson.PARRY, Lesson.SHOT_PARRY, Lesson.RECOVERY, Lesson.LEDGE]

var step := Lesson.MOVE
var count := 0
var distance := 0.0
var previous := Vector3.ZERO
var have_previous := false
var was_dodging := false
var praise := 0.0
var waited := 0.0  ## seconds in this lesson
var gave_up := false  ## Bao moves on without the player having managed it: no "Well done!"
var over_edge := false  ## LEDGE: off the rim, not yet back or rung out
var hanging := false  ## LEDGE: caught the ledge on this trip


## Opens on a lesson by name, such as "projectile" (debugging: --tutorial LESSON).
func jump_to(lesson_name: String) -> void:
	var i := Lesson.keys().find(lesson_name.to_upper())
	if i < 0:
		push_warning("No Tutorial lesson \"%s\" (%s)" % [lesson_name, ", ".join(Lesson.keys())])
		return
	_begin(i)


func _begin(lesson: int) -> void:
	step = lesson as Lesson
	count = 0
	waited = 0.0
	gave_up = false
	over_edge = false
	hanging = false
	if DUMMY.has(step):
		dummy_mode_requested.emit(String(DUMMY[step]))


## With a menu open (menu_open) Bao's patience waits; the fight itself goes on.
func update(delta: float, fighter: Fighter, fighting: bool, menu_open := false) -> void:
	if not fighting or fighter == null:
		return
	if praise > 0.0:
		praise -= delta
		if praise <= 0.0:
			_begin(step + 1)
		return
	if not menu_open:
		waited += delta
	# Never in the middle of a trip off the edge: the climb still counts.
	if step in PATIENT and waited >= Rules.TUTORIAL_PATIENCE and fighter.state != Fighter.State.LEDGE and not over_edge:
		_move_on()
		return
	match step:
		Lesson.MOVE:
			if have_previous and fighter.is_in():
				var d := fighter.pos.distance_to(previous)
				if d < 1.0:
					distance += d
			previous = fighter.pos
			have_previous = true
			if distance >= Rules.TUTORIAL_WALK:
				_complete()
		Lesson.DODGE:
			var dodging := fighter.state == Fighter.State.DODGE
			if dodging and not was_dodging:
				count += 1
				if count >= Rules.TUTORIAL_REPEATS:
					_complete()
			was_dodging = dodging
		Lesson.RECOVERY:
			if fighter.state == Fighter.State.KNOCKBACK and fighter.recovery_time >= 0.0 \
					and fighter.recovery_time < Rules.RECOVERY_SPENT:
				_complete()
		Lesson.LEDGE:
			_ledge(fighter)


## One trip off the edge at a time: a climb passes the lesson; a few trips
## without one (straight back up, or a Ring-out) and Bao moves on.
func _ledge(fighter: Fighter) -> void:
	if fighter.state == Fighter.State.LEDGE:
		over_edge = true
		hanging = true
	elif fighter.state == Fighter.State.KNOCKBACK:
		over_edge = over_edge or fighter.pos.y < 0.0
	elif over_edge:
		if hanging and fighter.is_in():
			_complete()
		else:
			count += 1
			if count >= Rules.TUTORIAL_LEDGE_TRIES:
				_move_on()
		over_edge = false
		hanging = false


func event(ev: Dictionary, player_id: int) -> void:
	if praise > 0.0:
		return
	var kind := String(ev.get("t", ""))
	var mine := int(ev.get("id", -1)) == player_id
	match step:
		Lesson.COMBO:
			if kind == "combo" and mine and int(ev.get("n", 0)) >= 3:
				_complete()
		Lesson.SWING:
			if kind == "swing" and mine:
				_complete()
		Lesson.PROJECTILE:
			if kind == "projectile_cast" and mine:
				_complete()
		Lesson.SPIN:
			if kind == "swing" and mine and bool(ev.get("spin", false)):
				_complete()
		Lesson.FLASH_CUT:
			if kind == "flash_cut" and mine:
				_complete()
		Lesson.SIGNATURE:
			if kind == "sig" and mine:
				_complete()
		Lesson.PARRY:
			if kind == "parry" and int(ev.get("by", -1)) == player_id:
				count += 1
				if count >= Rules.TUTORIAL_REPEATS:
					_complete()
		Lesson.SHOT_PARRY:
			if kind == "projectile_parry" and int(ev.get("by", -1)) == player_id:
				_complete()
		Lesson.HIT:
			if kind == "hit" and int(ev.get("by", -1)) == player_id:
				_complete()


func _complete() -> void:
	praise = Rules.TUTORIAL_PRAISE_TIME
	# Bao holds his fire at once: a shot of his still flying when the next
	# lesson (HIT) opens would pass it as soon as it was parried.
	if step == Lesson.SHOT_PARRY:
		dummy_mode_requested.emit("still")


func _move_on() -> void:
	gave_up = true
	_complete()


func message() -> String:
	if praise > 0.0:
		return "MASTER BAO  ·  No matter. It comes with practice!" if gave_up else "MASTER BAO  ·  Well done!"
	match step:
		Lesson.MOVE:
			return "MASTER BAO  ·  Move with %s and aim with %s. Hold %s to sprint.  (%d\u00a0/\u00a0%d\u00a0m)" % [InputPrompts.label("move"), InputPrompts.label("aim"), InputPrompts.label("sprint"), mini(int(distance), int(Rules.TUTORIAL_WALK)), int(Rules.TUTORIAL_WALK)]
		Lesson.COMBO:
			return "MASTER BAO  ·  Tap %s three times in rhythm for a Combo. The last hit knocks foes back." % InputPrompts.labels("swing")
		Lesson.SWING:
			return "MASTER BAO  ·  Hold %s to charge a Swing, aim, then let go past the middle of the bar. Longer charges hit harder." % InputPrompts.labels("swing")
		Lesson.PROJECTILE:
			return "MASTER BAO  ·  Now a fireball, your %s! Hold %s and let go just as the mark in the middle of the charge bar lights up." % [ChargeProjectileFx.title(Rules.TUTORIAL_ANIMAL), InputPrompts.labels("swing")]
		Lesson.SPIN:
			return "MASTER BAO  ·  Hold %s until fully charged, then release for a Spin that hits all around you." % InputPrompts.labels("swing")
		Lesson.FLASH_CUT:
			return "MASTER BAO  ·  Hold %s to full charge; keep holding and press %s to Flash Cut along your aim. Watch the edge!" % [InputPrompts.labels("swing"), InputPrompts.labels("dodge")]
		Lesson.SIGNATURE:
			return "MASTER BAO  ·  Press %s for your Signature! Tig-Hu bounces where you aim. Every fighter has their own, with a cooldown shown at the bottom right." % InputPrompts.labels("signature")
		Lesson.DODGE:
			return "MASTER BAO  ·  Dodge with %s to avoid attacks.  (%d\u00a0/\u00a0%d)" % [InputPrompts.labels("dodge"), count, Rules.TUTORIAL_REPEATS]
		Lesson.PARRY:
			return "MASTER BAO  ·  Come close and tap %s just before my Swing lands. A Parry knocks the attacker back and briefly stuns them.  (%d\u00a0/\u00a0%d)" % [InputPrompts.labels("parry"), count, Rules.TUTORIAL_REPEATS]
		Lesson.SHOT_PARRY:
			return "MASTER BAO  ·  Now I fire my %s at you! Tap %s just before it reaches you to send it back, even faster." % [ChargeProjectileFx.title(Rules.TRAINING_DUMMY_ANIMAL), InputPrompts.labels("parry")]
		Lesson.HIT:
			return "MASTER BAO  ·  Hit me! Hits drain Balance, and the lower it is, the further a fighter flies. At zero, the next hit is a Smash, straight off the Arena."
		Lesson.RECOVERY:
			return "MASTER BAO  ·  Let me hit you, then press %s in the air. A Recovery carries you toward the middle of the Arena, once per flight. A Smash takes it away." % InputPrompts.labels("dodge")
		Lesson.LEDGE:
			return "MASTER BAO  ·  Step off the edge, drop a little, then press %s to catch the ledge. Press %s again to climb before your grip slips!" % [InputPrompts.labels("dodge"), InputPrompts.labels("dodge")]
		_:
			return "MASTER BAO  ·  Lesson complete! A Ring-out costs a Stock. The last fighter with Stocks wins the Round; first to %d Rounds wins the Match. Practise here, or press %s for the menu." % [Rules.WINS_TO_MATCH, InputPrompts.label("pause")]
