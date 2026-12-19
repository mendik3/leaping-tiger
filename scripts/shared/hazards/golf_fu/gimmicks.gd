class_name GolfFuGimmicks
extends RefCounted
## Finds a hole's gimmick families by file name, as Hazard.make finds a
## hazard (docs/golf-fu-engine.md): a hole with data key <key> (top level or
## in its "along") gets the family scripts/shared/hazards/golf_fu/gimmicks/
## <key>.gd, if there is one. No list to edit: adding a family is adding its
## file.

const DIR := "res://scripts/shared/hazards/golf_fu/gimmicks/%s.gd"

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


static func _script(k: String) -> GDScript:
	if not _scripts.has(k):
		var path := DIR % k
		_scripts[k] = load(path) as GDScript if ResourceLoader.exists(path) else null
	return _scripts[k]
