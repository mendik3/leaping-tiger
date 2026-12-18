class_name AiSfx
extends RefCounted
## The Giant AI's sound cues (client only, look only; docs/audio.md, "LAO-9000"):
## which file each moment of its fight plays and how loud, in one table, so the
## views only name the moment.
##
## Each cue also lists the borrowed sounds it played before it had its own
## ("old"): when a cue's file is missing those play instead, and a cue with
## neither stays silent.

## cue -> {"f": file (or its stem, with "n" variants f_1..f_n picked at random),
## "db": volume, "pitch": pitch_scale (default 1), "jit": random pitch +- this,
## "old": [[file, db, pitch], ...] the fallback, "loop": true for a looping
## file, which only plays through loop() or typing(), never play()}. The files are matched by
## loudness (make_sfx.py, AI_LOUDNESS_DB), so "db" sets each one's role.
const CUES := {
	# Shots fired (ai_fire).
	"fire_glyph": {"f": "ai_glyph", "n": 4, "db": -6.0, "jit": 0.02, "old": [["pingpong_pok", -6.0, 0.7]]},
	"fire_command": {"f": "ai_rm_rf", "db": -3.0, "old": [["slice", -3.0, 1.4]]},
	"fire_lock": {"f": "ai_lock_fire", "db": -2.0, "old": [["signature", -2.0, 1.4]]},
	# Telegraphs (ai_telegraph): a chime per Pattern, more for the big ones.
	"tell_fan": {"f": "ai_tell_fan", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"tell_spiral": {"f": "ai_tell_spiral", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"tell_volley": {"f": "ai_tell_volley", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"tell_scan": {"f": "ai_tell_scan", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"tell_wall": {"f": "ai_tell_wall", "db": -4.0, "old": [["ui_click", -4.0, 1.6], ["swing_charge", -4.0, 0.7]]},
	"tell_load": {"f": "ai_tell_load", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"tell_lock": {"f": "ai_tell_lock", "db": -5.0, "old": [["ui_click", -4.0, 1.6]]},
	"lock_on": {"f": "ai_lock_on", "db": -3.0, "old": [["swing_charge", -2.0, 1.5]]},
	"scan_charge": {"f": "ai_scan_charge", "db": -5.0},
	# Sweeps starting (ai_sweep).
	"sweep_scan": {"f": "ai_scan", "db": -4.0, "old": [["flash_cut", -4.0, 0.55]]},
	"sweep_load": {"f": "ai_load_sweep", "db": -5.0, "old": [["flash_cut", -4.0, 0.55]]},
	"sweep_wall": {"f": "ai_wall", "db": -3.0, "old": [["flash_cut", -4.0, 0.55], ["ground_quake", -8.0, 1.3]]},
	# Hits on fighters (ai_shot_hit, ai_sweep_hit). The sweep's ding is a
	# fifth lower (A6 -> D6), so it stays in the key.
	"shot_hit": {"f": "ai_shot_hit", "db": -3.0, "old": [["hit_1", -3.0, 1.2]]},
	"lock_hit": {"f": "ai_lock_hit", "db": 0.0, "old": [["hit_2", -3.0, 1.2]]},
	"sweep_hit": {"f": "ai_shot_hit", "db": -4.0, "pitch": 0.6674, "old": [["hit_1", -3.0, 0.8]]},
	# Parries (ai_parry) and Parried shots hitting it (boss_hit with "back").
	# A Lock-on's are a whole tone lower (D7 -> C7) and louder.
	"parry": {"f": "ai_parry", "db": -1.0, "old": [["parry", 0.0, 1.5]]},
	"parry_lock": {"f": "ai_parry", "db": 0.0, "pitch": 0.8909, "old": [["parry", 0.0, 1.2]]},
	"return_hit": {"f": "ai_return_hit", "db": -5.0, "old": [["hit_full", -8.0, 1.3]]},
	"return_hit_lock": {"f": "ai_return_hit", "db": 0.0, "pitch": 0.8909, "old": [["hit_full", -2.0, 1.3]]},
	# States.
	"overheat": {"f": "ai_overheat", "db": -2.0, "old": [["smash_whistle", -2.0, 0.45], ["impact_thud", 0.0, 0.5]]},
	"bluescreen": {"f": "ai_bluescreen", "db": -9.0},
	"overheat_loop": {"f": "ai_overheat_loop", "db": -12.0, "loop": true},
	"reboot": {"f": "ai_reboot", "db": -3.0, "old": [["ui_join", -2.0, 0.7]]},
	# Typing (AiTaunt, AiSpeech): a loop while a line types; the old key
	# click every third character is its fallback.
	"typing_taunt": {"f": "ai_typing", "db": -18.0, "loop": true, "old": [["ui_click", -22.0, 2.0]]},
	"typing_speech": {"f": "ai_typing", "db": -16.0, "loop": true, "old": [["ui_click", -20.0, 1.9]]},
	# For the gameplay pass's events (suggested levels).
	"part_break": {"f": "ai_part_break", "db": -1.0},
	"unplug": {"f": "ai_unplug", "db": 0.0},
	"power_out": {"f": "ai_power_out", "db": -2.0},
	"ad_pop": {"f": "ai_ad_pop", "db": -5.0, "jit": 0.02},
	"ad_close": {"f": "ai_ad_close", "db": -5.0, "jit": 0.03},
	"ctrl_z": {"f": "ai_ctrl_z", "db": -2.0},
	"desperation": {"f": "ai_desperation", "db": -10.0, "loop": true},
	"shutdown": {"f": "ai_shutdown", "db": 0.0},
	"tile_delete": {"f": "ai_tile_delete", "db": -4.0, "jit": 0.04},
	"firewall": {"f": "ai_firewall", "db": -3.0},
}
## Each Pattern's Telegraph chime.
const TELLS := {
	AiBoss.Pattern.FAN: "tell_fan", AiBoss.Pattern.SPIRAL: "tell_spiral", AiBoss.Pattern.VOLLEY: "tell_volley",
	AiBoss.Pattern.SCAN: "tell_scan", AiBoss.Pattern.WALL: "tell_wall", AiBoss.Pattern.LOAD: "tell_load",
	AiBoss.Pattern.LOCK: "tell_lock",
}
## Each sweep's sound as it starts rolling.
const SWEEPS := {AiBoss.Pattern.SCAN: "sweep_scan", AiBoss.Pattern.LOAD: "sweep_load", AiBoss.Pattern.WALL: "sweep_wall"}
## A typing loop keeps going this long after the last call, so it stops on its
## own once a line is typed, skipped or hidden.
const TYPING_HOLD := 0.1


## Plays a cue (or its fallback); `gain_db` is added to its level. A looping
## cue is refused (on a pooled player it would never stop): use loop().
static func play(sfx: Sfx, cue: String, gain_db := 0.0) -> void:
	if sfx == null or not CUES.has(cue):
		return
	if bool(CUES[cue].get("loop", false)):
		push_warning("AiSfx.play: '%s' is a loop, use AiSfx.loop()" % cue)
		return
	var c: Dictionary = CUES[cue]
	var file := String(c["f"])
	if c.has("n"):
		file += "_%d" % randi_range(1, int(c["n"]))
	if sfx.has(file):
		var jit := float(c.get("jit", 0.0))
		sfx.play(file, float(c["db"]) + gain_db, float(c.get("pitch", 1.0)) * randf_range(1.0 - jit, 1.0 + jit))
		return
	for old: Array in c.get("old", []):
		sfx.play(String(old[0]), float(old[1]) + gain_db, float(old[2]))


## Plays a looping cue for `seconds` (again while it plays: from now). Without
## its file it plays nothing.
static func loop(sfx: Sfx, cue: String, seconds: float) -> void:
	if sfx == null or not CUES.has(cue):
		return
	sfx.play_loop(String(CUES[cue]["f"]), seconds, float(CUES[cue]["db"]))


## Fades a looping cue out now.
static func stop(sfx: Sfx, cue: String) -> void:
	if sfx != null and CUES.has(cue):
		sfx.stop_loop(String(CUES[cue]["f"]))


## A Pattern's Telegraph: its chime, and the Lock-on's targeting beeps or the
## scan line's charge.
static func telegraph(sfx: Sfx, pattern: int) -> void:
	play(sfx, String(TELLS.get(pattern, "tell_fan")))
	if pattern == AiBoss.Pattern.LOCK:
		play(sfx, "lock_on")
	elif pattern == AiBoss.Pattern.SCAN:
		play(sfx, "scan_charge")


## A Pattern firing its shots.
static func fire(sfx: Sfx, pattern: int) -> void:
	match pattern:
		AiBoss.Pattern.FAN, AiBoss.Pattern.SPIRAL:
			play(sfx, "fire_glyph")
		AiBoss.Pattern.VOLLEY:
			play(sfx, "fire_command")
		AiBoss.Pattern.LOCK:
			play(sfx, "fire_lock")


## A sweep starting to roll.
static func sweep(sfx: Sfx, pattern: int) -> void:
	if SWEEPS.has(pattern):
		play(sfx, String(SWEEPS[pattern]))


## Overheating for `seconds`: the fans spinning up with a steam hiss, the
## blue screen's tone and the fan drone until it reboots.
static func overheat(sfx: Sfx, seconds: float) -> void:
	play(sfx, "overheat")
	play(sfx, "bluescreen")
	loop(sfx, "overheat_loop", seconds)


## Rebooting: the fans stop and the start-up jingle plays.
static func reboot(sfx: Sfx) -> void:
	stop(sfx, "overheat_loop")
	play(sfx, "reboot")


## Call every frame while a line is typing: keeps the typing loop going, or
## without its file plays the old key click when `click_due`.
static func typing(sfx: Sfx, cue: String, click_due: bool) -> void:
	if sfx == null or not CUES.has(cue):
		return
	var c: Dictionary = CUES[cue]
	if sfx.has(String(c["f"])):
		sfx.play_loop(String(c["f"]), TYPING_HOLD, float(c["db"]))
	elif click_due:
		for old: Array in c.get("old", []):
			sfx.play(String(old[0]), float(old[1]), float(old[2]))
