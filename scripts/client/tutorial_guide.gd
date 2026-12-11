class_name TutorialGuide
extends RefCounted
## Client-side lesson progress, driven by simulation snapshots and events.

signal dummy_mode_requested(mode: String)

enum Lesson { MOVE, COMBO, SWING, SPIN, FLASH_CUT, SIGNATURE, DODGE, PARRY, HIT, RECOVERY, DONE }

var step := Lesson.MOVE
var count := 0
var distance := 0.0
var previous := Vector3.ZERO
var have_previous := false
var was_dodging := false
var praise := 0.0


func update(delta: float, fighter: Fighter, fighting: bool) -> void:
	if not fighting or fighter == null:
		return
	if praise > 0.0:
		praise -= delta
		if praise <= 0.0:
			step += 1
			count = 0
			if step == Lesson.PARRY or step == Lesson.RECOVERY:
				dummy_mode_requested.emit("swings")
			elif step == Lesson.HIT or step == Lesson.DONE:
				dummy_mode_requested.emit("still")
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
		Lesson.HIT:
			if kind == "hit" and int(ev.get("by", -1)) == player_id:
				_complete()


func _complete() -> void:
	praise = Rules.TUTORIAL_PRAISE_TIME


## Who speaks, before each lesson's line (TutorialDialogue shows it as a
## heading instead). Not translated: the lines after it are.
const PREFIX := "MASTER BAO  ·  "


func message() -> String:
	return PREFIX + _line()


## The lesson's line in the player's language.
func _line() -> String:
	if praise > 0.0:
		return tr("Well done!")
	match step:
		Lesson.MOVE:
			return tr("Move with %s and aim with %s.  (%d / %d m)") % [InputPrompts.label("move"), InputPrompts.label("aim"), mini(int(distance), int(Rules.TUTORIAL_WALK)), int(Rules.TUTORIAL_WALK)]
		Lesson.COMBO:
			return tr("Tap %s three times in rhythm for a Combo. The last hit knocks foes back.") % InputPrompts.labels("swing")
		Lesson.SWING:
			return tr("Hold %s to charge a Swing, aim, then release. Longer charges hit harder.") % InputPrompts.labels("swing")
		Lesson.SPIN:
			return tr("Hold %s until fully charged, then release for a Spin that hits all around you.") % InputPrompts.labels("swing")
		Lesson.FLASH_CUT:
			return tr("Hold %s to full charge; keep holding and press %s to Flash Cut along your aim. Watch the edge!") % [InputPrompts.labels("swing"), InputPrompts.labels("dodge")]
		Lesson.SIGNATURE:
			return tr("Press %s for your Signature! Tig-Hu bounces towards where you're aiming. Each fighter has their own unique Signature; you can see its cooldown at the bottom of the screen.") % InputPrompts.labels("signature")
		Lesson.DODGE:
			return tr("Dodge with %s to avoid attacks.  (%d / %d)") % [InputPrompts.labels("dodge"), count, Rules.TUTORIAL_REPEATS]
		Lesson.PARRY:
			return tr("Come close and tap %s just before my Swing lands. A Parry knocks the attacker back and briefly stuns them.  (%d / %d)") % [InputPrompts.labels("parry"), count, Rules.TUTORIAL_REPEATS]
		Lesson.HIT:
			return tr("Hit me! Hits drain Balance and send fighters flying. Knock opponents off the Arena to win a Round.")
		Lesson.RECOVERY:
			return tr("Let me hit you, then press %s while airborne. Recovery sends you toward the centre of the arena. You get one per airtime; being hit at zero Balance prevents it.") % InputPrompts.labels("dodge")
		_:
			return tr("Lesson complete! At zero Balance the next hit is a Smash. First to 3 Rounds wins; practise here or open %s to leave.") % InputPrompts.label("pause")
