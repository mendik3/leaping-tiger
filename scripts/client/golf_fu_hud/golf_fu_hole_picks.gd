class_name GolfFuHolePicks
extends RefCounted
## What the Room's Golf-Fu hole picker offers ("one hole or the full course",
## docs/golf-fu-course.md): the full course, then every hole of
## Rules.GOLF_FU_COURSES in course order, then, on a run with --test-holes
## (Rules.test_holes), every test hole: Rules.GOLF_FU_TEST_COURSES and each
## gimmick family's own (found by file name, as GolfFuGimmicks finds them).
## Client only; reads Rules and the families' test_holes().

const FULL_TITLE := "Full course"


## The hole ids the picker lists, in order (the first is the full course).
static func ids(with_tests: bool) -> Array[String]:
	var out: Array[String] = [Rules.GOLF_FU_FULL_COURSE]
	for h: String in Rules.GOLF_FU_COURSES:
		out.append(h)
	if with_tests:
		out.append_array(test_ids())
	return out


## Every test hole id: the engine's test holes, then each family's (by file).
static func test_ids() -> Array[String]:
	var out: Array[String] = []
	for h: String in Rules.GOLF_FU_TEST_COURSES:
		out.append(h)
	var dir := GolfFuGimmicks.DIR.get_base_dir()
	var keys: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		var name := file.trim_suffix(".remap")  # an exported build's scripts
		if name.ends_with(".gd"):
			keys.append(name.trim_suffix(".gd"))
	keys.sort()
	for k in keys:
		var script := load(GolfFuGimmicks.DIR % k) as GDScript
		if script == null:
			continue
		var holes: Dictionary = script.call("test_holes")
		var mine: Array[String] = []
		for h: Variant in holes:
			if Rules.is_golf_fu_test_hole(String(h)):
				mine.append(String(h))
		mine.sort()
		out.append_array(mine)
	return out


## What the picker shows for a hole id: its title, and "(test)" after a test
## hole's if its title doesn't say so.
static func title(id: String) -> String:
	if id == Rules.GOLF_FU_FULL_COURSE:
		return FULL_TITLE
	var shown := String(Rules.golf_fu_hole(id).get("title", id))
	if Rules.is_golf_fu_test_hole(id) and not shown.to_lower().contains("test"):
		shown += " (test)"
	return shown
