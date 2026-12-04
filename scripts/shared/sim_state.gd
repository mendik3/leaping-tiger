class_name SimState
extends RefCounted
## Save and restore of the whole Match simulation (MatchSim and everything it
## holds: RoundSim, Fighters, the Hazard and its props, Twists), for rollback
## (ADR 0011). Generic: every script variable of every object is copied, so a
## new field in Fighter, a Hazard or RoundSim is saved without touching this
## file.
##
## The saved form is plain data (Arrays, Dictionaries, numbers, vectors), so it
## also goes over the network as is (var_to_bytes) for a resync, and hashes
## into a checksum. An object is saved as [OBJ, script path, its variables in
## the order its script declares them...]. The object graph must be a tree (no
## object held in two places), which the simulation is.
##
## Rules for simulation state that make this work:
## - Keep all of it in script variables of objects reachable from MatchSim.
## - A RandomNumberGenerator is saved by seed and state; no other engine
##   object (Node, Resource, Callable) may live in simulation state.
## - Dictionaries keep their insertion order through a save and restore, so
##   iterating one stays deterministic.

const OBJ := &"@o"
const RNG := &"@rng"
## Simulation scripts live here; restore() refuses any other (resync data
## comes over the network).
const SIM_SCRIPTS := "res://scripts/shared/"

## script path -> Array[StringName] of its script variables, in order.
static var _props: Dictionary = {}
## script path -> Script, so restoring never goes back to the loader.
static var _scripts: Dictionary = {}


## The plain-data copy of obj and everything it holds.
static func capture(obj: Object) -> Array:
	return _enc_obj(obj)


## Builds a fresh object from capture()'d data.
static func restore(data: Array) -> Object:
	return _dec_obj(data, null)


## Restores capture()'d data into obj itself (same script), so references to
## obj stay valid. Objects it holds are rebuilt.
static func restore_into(obj: Object, data: Array) -> void:
	_dec_obj(data, obj)


## A 32-bit checksum of captured data: equal states give equal sums on the
## same build and platform (ADR 0011).
static func checksum(data: Array) -> int:
	return hash(var_to_bytes(data))


static func to_bytes(data: Array) -> PackedByteArray:
	return var_to_bytes(data).compress(FileAccess.COMPRESSION_GZIP)


static func from_bytes(bytes: PackedByteArray, size_hint: int = 1 << 22) -> Array:
	var raw := bytes.decompress_dynamic(size_hint, FileAccess.COMPRESSION_GZIP)
	var v: Variant = bytes_to_var(raw)
	return v if v is Array else []


# --- Encoding -----------------------------------------------------------------

static func _enc_obj(obj: Object) -> Array:
	if obj == null:
		return []
	if obj is RandomNumberGenerator:
		var rng := obj as RandomNumberGenerator
		return [RNG, rng.seed, rng.state]
	var script := obj.get_script() as Script
	assert(script != null, "SimState: only script objects (and RNGs) can be simulation state")
	var path := script.resource_path
	var names := _names_of(script)
	var out: Array = [OBJ, path]
	out.resize(2 + names.size())
	var i := 2
	for name: StringName in names:
		var v: Variant = obj.get(name)
		var t := typeof(v)
		if t == TYPE_OBJECT or t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
			v = _enc(v)
		out[i] = v
		i += 1
	return out


static func _enc(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			return _enc_obj(v)
		TYPE_ARRAY:
			var a: Array = v
			if a.is_typed() and a.get_typed_builtin() not in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
				return a.duplicate()  # numbers, strings or vectors: nothing to look into
			var out := a.duplicate()  # keeps the array's type
			for i in a.size():
				var e: Variant = a[i]
				var t := typeof(e)
				if t == TYPE_OBJECT or t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
					out[i] = _enc(e)
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var out := d.duplicate()
			for k: Variant in d:
				var e: Variant = d[k]
				var t := typeof(e)
				if t == TYPE_OBJECT or t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
					out[k] = _enc(e)
			return out
		_:
			if typeof(v) >= TYPE_PACKED_BYTE_ARRAY:
				return v.duplicate()  # packed arrays are shared by reference
			return v


# --- Decoding -----------------------------------------------------------------

static func _is_obj(v: Variant) -> bool:
	if typeof(v) != TYPE_ARRAY:
		return false
	var a: Array = v
	return a.size() >= 2 and typeof(a[0]) == TYPE_STRING_NAME and (a[0] == OBJ or a[0] == RNG)


static func _dec_obj(data: Array, into: Object) -> Object:
	if data.is_empty():
		return null
	if data[0] == RNG:
		var rng := into as RandomNumberGenerator
		if rng == null:
			rng = RandomNumberGenerator.new()
		rng.seed = int(data[1])
		rng.state = int(data[2])
		return rng
	var path := String(data[1])
	var script: Script = _scripts.get(path)
	if script == null and not path.begins_with(SIM_SCRIPTS):
		push_error("SimState: %s is not a simulation script" % path)  # a resync from a bad host
		return into
	if script == null:
		script = load(path) as Script
		_scripts[path] = script
	var obj := into
	if obj == null or obj.get_script() != script:
		obj = script.new()
	var names := _names_of(script)
	for i in names.size():
		var name: StringName = names[i]
		var v: Variant = data[2 + i]
		var t := typeof(v)
		if t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
			if _is_obj(v):
				var cur: Variant = obj.get(name)
				obj.set(name, _dec_obj(v, cur if cur is Object else null))
			else:
				obj.set(name, _dec(v))
		else:
			obj.set(name, v)  # numbers, strings, vectors: nothing to copy
	return obj


static func _dec(v: Variant) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var a: Array = v
			if _is_obj(a):
				return _dec_obj(a, null)
			if a.is_typed() and a.get_typed_builtin() not in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
				return a.duplicate()
			var out := a.duplicate()
			for i in a.size():
				var t := typeof(a[i])
				if t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
					out[i] = _dec(a[i])
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var out := d.duplicate()
			for k: Variant in d:
				var t := typeof(d[k])
				if t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY:
					out[k] = _dec(d[k])
			return out
		_:
			if typeof(v) >= TYPE_PACKED_BYTE_ARRAY:
				return v.duplicate()
			return v


static func _names_of(script: Script) -> Array[StringName]:
	var path := script.resource_path
	var names: Variant = _props.get(path)
	if names != null:
		return names
	var out: Array[StringName] = []
	for p: Dictionary in script.get_script_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(StringName(p["name"]))
	_props[path] = out
	_scripts[path] = script
	return out
