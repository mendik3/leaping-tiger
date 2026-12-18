extends RefCounted
## LAO-9000's lines during the Marionette Nian's fight (NianLaoLines, client
## only). Run by tests/test_rules.gd.

var t: RuleTests

const NIAN := {"boss": ["nian"]}


## A NianLaoLines on its own (no strip, no sounds) on a clock the test moves.
static func lines_at(clock: float) -> NianLaoLines:
	LookTime.movie_clock = clock
	NianKnockoffs.reset()
	return NianLaoLines.new()


## How many lines of each moment it has typed (moment -> count).
static func said(l: NianLaoLines) -> Dictionary:
	return l.get("_said")


func test_nian_lao_lines_are_short_and_named() -> void:
	for m: String in ["start", "string_cut", "rage", "flinch", "knockoff"]:
		var lines: Array = Rules.NIAN_LAO_LINES.get(m, [])
		t.check(lines.size() >= 3, "LAO-9000 has at least three Nian lines for %s" % m)
		for n in lines.size():
			var text := NianLaoLines.line_text(m, n, {"part": "head"})
			t.check(text.length() <= Rules.NIAN_LAO_MAX_CHARS and not text.contains("{"),
				"Nian line %s fits the strip: %s" % [NianLaoLines.clip_name(m, n), text])
	t.check(NianLaoLines.clip_name("string_cut", 0) == "nian_lao_string_cut_1", "its voice clips count from 1")
	t.check(NianLaoLines.line_text("string_cut", 0, {"part": "fl"}) == "string_fl.dll not found.",
		"a string cut names the string")
	t.done()


func test_nian_lao_lines_take_turns_and_keep_quiet() -> void:
	var l := lines_at(100.0)
	var first := l.pick("flinch")
	t.check(l.say("flinch", 100.0), "a flinch gets a line")
	t.check(l.pick("flinch") != first, "the next flinch line is another one")
	t.check(not l.say("flinch", 100.0 + Rules.NIAN_LAO_GAP * 0.5), "it keeps quiet a while after a line")
	t.check(l.say("flinch", 100.0 + Rules.NIAN_LAO_GAP + 0.1), "then speaks again")
	# Rage is urgent: it waits only for the line before it to be read.
	t.check(not l.say("rage", 100.0 + Rules.NIAN_LAO_GAP + 0.2), "Rage waits for the line just typed")
	LookTime.movie_clock = 100.0 + Rules.NIAN_LAO_GAP + 0.1 + Rules.NIAN_LAO_URGENT_GAP + 0.01
	l._process(0.0)
	t.check(int(said(l).get("rage", 0)) == 1, "then Rage gets its line, inside the quiet time")
	LookTime.movie_clock = -1.0
	l.free()
	t.done()


func test_nian_lao_lines_follow_the_nians_events() -> void:
	var l := lines_at(50.0)
	l.on_event({"t": "nian_flinch"}, {"boss": ["boar"]})
	t.check(said(l).is_empty(), "no Nian lines in another Boss's fight")
	l.on_event({"t": "fight"}, NIAN)
	l._process(0.0)
	t.check(said(l).is_empty(), "the fight's line waits a beat after Hajime")
	LookTime.movie_clock = 50.0 + Rules.NIAN_LAO_START_DELAY + 0.01
	l._process(0.0)
	t.check(int(said(l).get("start", 0)) == 1, "then the fight's line")
	# A Ring-out right after the Nian's hit is the Nian's.
	LookTime.movie_clock = 70.0
	l.on_event({"t": "ringout", "id": 2}, NIAN)
	t.check(not said(l).has("knockoff"), "a Ring-out on its own is not the Nian's")
	l.on_event({"t": "nian_hit", "id": 3}, NIAN)
	LookTime.movie_clock = 71.0
	l.on_event({"t": "ringout", "id": 3}, NIAN)
	t.check(int(said(l).get("knockoff", 0)) == 1, "a fighter the Nian knocks off gets a line")
	LookTime.movie_clock = 90.0
	l.on_event({"t": "nian_string_cut", "k": 4}, NIAN)
	t.check(int(said(l).get("string_cut", 0)) == 1, "a string cut gets a line")
	l.on_event({"t": "nian_collapse"}, NIAN)
	LookTime.movie_clock = 200.0
	l.on_event({"t": "nian_rage"}, NIAN)
	t.check(not said(l).has("rage"), "after the collapse the green eye has the last word")
	LookTime.movie_clock = -1.0
	l.free()
	t.done()


func test_one_hit_counts_for_one_knock_off() -> void:
	print("nian knock-offs: the bow and LAO-9000's line read one record; a hit counts for one Ring-out")
	LookTime.movie_clock = 100.0
	NianKnockoffs.reset()
	NianKnockoffs.note({"t": "nian_hit", "id": 2})
	LookTime.movie_clock = 101.0
	t.check(NianKnockoffs.by_nian(2) and NianKnockoffs.by_nian(2), "both readers of the Ring-out hear it is the Nian's")
	LookTime.movie_clock = 102.0
	t.check(not NianKnockoffs.by_nian(2), "a second Ring-out with no new hit is not")
	NianKnockoffs.note({"t": "nian_hit", "id": 3})
	LookTime.movie_clock = 102.0 + Rules.NIAN_KNOCKOFF_WINDOW + 0.5
	t.check(not NianKnockoffs.by_nian(3), "nor one past NIAN_KNOCKOFF_WINDOW")
	NianKnockoffs.reset()
	LookTime.movie_clock = -1.0
	t.done()
