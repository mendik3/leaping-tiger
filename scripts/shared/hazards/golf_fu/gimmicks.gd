class_name GolfFuGimmicks
extends RefCounted
## Finds a hole's gimmick families by file name, as Hazard.make finds a
## hazard (docs/golf-fu-engine.md): a hole with data key <key> (top level or
## in its "along") gets the family scripts/shared/hazards/golf_fu/gimmicks/
## <key>.gd, if there is one. No list to edit: adding a family is adding its
## file. A family's own test holes are found the same way, by name
## ("test_<key>..." asks that family's test_holes()).

const DIR := "res://scripts/shared/hazards/golf_fu/gimmicks/%s.gd"
const TEST_PREFIX := "test_"

## Hole data keys the engine itself reads: no family may be named after one
## (it would attach to nearly every hole).
const RESERVED := ["along", "base", "bend", "bumpers", "cup", "floors", "heights", "id", "lost", "mounds",
	"open", "path", "rises", "risers", "route", "sand", "segments", "slopes", "sliders", "stations", "tee", "title",
	"void_edges", "walls", "width", "widths"]

## Data key -> its family's script, or null: none (looked up once).
static var _scripts: Dictionary = {}


## A fresh instance of each family this hole's raw Rules entry uses, in the
## order of their keys (sorted, so the same on every machine).
static func families(raw: Dictionary) -> Array:
	var keys: Array[String] = []
	for k: Variant in raw.keys():
		keys.append(String(k))
	for k: Variant in (raw.get("along", {}) as Dictionary).keys():
		if not keys.has(String(k)):
			keys.append(String(k))
	keys.sort()
	var out: Array = []
	for k in keys:
		var script := _script(k)
		if script != null:
			var family := script.new() as GolfFuGimmick
			family.key = k
			out.append(family)
	return out


## A family's test hole's raw entry by its id ("test_<key>" or
## "test_<key>_<more>": the longest <key> with a family file), or {}.
static func test_hole(id: String) -> Dictionary:
	if not id.begins_with(TEST_PREFIX):
		return {}
	var k := id.trim_prefix(TEST_PREFIX)
	if not k.is_valid_identifier():
		return {}  # (a Room's arena choice comes from anyone: no odd paths)
	while k != "":
		var script := _script(k)
		if script != null:
			var holes: Dictionary = script.call("test_holes")
			return holes.get(id, {})
		var cut := k.rfind("_")
		k = k.substr(0, cut) if cut > 0 else ""
	return {}


static func _script(k: String) -> GDScript:
	if not _scripts.has(k):
		var path := DIR % k
		_scripts[k] = load(path) as GDScript if not RESERVED.has(k) and ResourceLoader.exists(path) else null
	return _scripts[k]
