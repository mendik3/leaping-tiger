class_name FighterGlb
extends RefCounted
## Fighter models built in Blender (client only; see art/blender/README.md):
## assets/fighters/<animal>[_<variant>].glb with its .rig.json, and the Club
## <animal>_club.glb. client.gd's build_fighter_model uses them in place of the
## code model when asked with --model-variant <animal>:blender[_<variant>]
## (comma separated for several; "all:blender" for every animal that has one).
## The code models stay the default.
##
## The .glb carries the same parts the code model has where the animation looks
## for them: a "Body" whose pivots (arm_l, arm_r, leg_l, leg_r, wiggle_*) sit at
## the code model's places with no turn of their own, and a "Club" along -Z,
## exactly the archetype's reach long. Its materials are named; each becomes a
## ModelKit material of its colour, "sash" and "sash_dark" take the slot colour.
## The face (eyes, brows, mouth shapes) is built by FighterFace on the anchors in
## the .rig.json, so every expression works as on the code models.

const DIR := "res://assets/fighters/"

static var _info: Dictionary = {}  ## .rig.json contents by base path


## The Blender variant asked for this animal ("blender", "blender_gi", ...), or ""
## for the code model. Unknown variants (no files) fall back to the code model.
static func variant_for(opts: Dictionary, animal: String) -> String:
	for part in String(opts.get("model-variant", "")).split(",", false):
		var kv := part.split(":")
		if kv.size() != 2 or not (kv[0] == animal or kv[0] == "all") or not kv[1].begins_with("blender"):
			continue
		if FileAccess.file_exists(_base(animal, kv[1]) + ".rig.json"):
			return kv[1]
	return ""


static func _base(animal: String, variant: String) -> String:
	var suffix := variant.trim_prefix("blender").trim_prefix("_")
	return DIR + animal + ("" if suffix == "" else "_" + suffix)


static func info(animal: String, variant: String) -> Dictionary:
	var base := _base(animal, variant)
	if not _info.has(base):
		_info[base] = JSON.parse_string(FileAccess.get_file_as_string(base + ".rig.json"))
	return _info[base]


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Moves the parts under the .glb's node named under into parent, keeping their
## places (both roots sit at the origin).
static func _graft(path: String, under: String, parent: Node3D) -> void:
	var inst := (load(path) as PackedScene).instantiate()
	var src := inst.find_child(under, true, false)
	if src == null:
		push_error("FighterGlb: no %s in %s" % [under, path])
		inst.free()
		return
	for n in src.find_children("*", "", true, false):
		n.owner = null  # they leave the imported scene
	for c in src.get_children():
		src.remove_child(c)
		parent.add_child(c)
	inst.free()


## Gives every imported mesh its toon material (one per material name, shared by
## the model's parts, so tinting it tints them all); keeps them out of ModelKit.merge
## (their own baked shading is in their vertex colours). Returns name -> material.
static func _dress(root: Node3D, color: Color, mats: Dictionary) -> Dictionary:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0 or mi.material_override != null:
			continue
		var src := mi.mesh.surface_get_material(0)
		var key := src.resource_name if src != null else "fur_white"
		if not mats.has(key):
			var m: StandardMaterial3D
			match key:
				"sash":
					m = ModelKit.mat(color)
				"sash_dark":
					m = ModelKit.mat(color.darkened(0.25))
				_:
					m = ModelKit.mat((src as BaseMaterial3D).albedo_color if src is BaseMaterial3D else Color.WHITE)
			m.vertex_color_use_as_albedo = true
			mats[key] = m
		mi.material_override = mats[key]
		mi.set_meta("keep", true)
	return mats


## Builds the animal's body into body (build_fighter_model's "Body"): the parts,
## rig pivots, wiggles, fur materials and face. Returns the height of the head's top.
static func build_body(body: Node3D, animal: String, variant: String, color: Color, fur: Array) -> float:
	var inf := info(animal, variant)
	_graft(_base(animal, variant) + ".glb", "Body", body)
	var mats := _dress(body, color, {})
	for k: String in inf.get("fur", []):
		if mats.has(k):
			fur.append(mats[k])
	body.set_meta("sash_built", bool(inf.get("sash_built", false)))
	# Parts named in "no_shadow" (name prefixes) cast no shadow: a rhino's horn over his own face.
	for pre: String in inf.get("no_shadow", []):
		for n in body.find_children(pre + "*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rig: Dictionary = body.get_meta("rig", {})
	for k: String in inf.get("rig", []):
		var n := body.find_child(k, true, false) as Node3D
		if n != null:
			rig[k] = n
	# Pivots shown only while animated (Roo-Roo's gloves), and metas the animation reads off
	# a pivot (a glove's "from": where it starts, in the pouch).
	for k: String in inf.get("rig_hidden", []):
		var n := body.find_child(k, true, false) as Node3D
		if n != null:
			rig[k] = n
			n.visible = false
			n.set_meta("rig_hidden", true)
	var rm: Dictionary = inf.get("rig_meta", {})
	for k: String in rm:
		var n := body.find_child(k, true, false) as Node3D
		if n == null:
			continue
		for mk: String in rm[k]:
			var v: Variant = rm[k][mk]
			n.set_meta(mk, _v3(v) if v is Array and (v as Array).size() == 3 else v)
	body.set_meta("rig", rig)
	var wig: Array = body.get_meta("wiggles", [])
	var wd: Dictionary = inf.get("wiggles", {})
	for k: String in wd:
		var n := body.find_child(k, true, false) as Node3D
		if n == null:
			continue
		var w: Dictionary = wd[k]
		wig.append({"node": n, "axis": _v3(w["axis"]), "amp": float(w["amp"]), "speed": float(w["speed"]),
			"kind": String(w.get("kind", "sway")), "rot": n.rotation, "phase": randf() * TAU})
	body.set_meta("wiggles", wig)
	_face(body, inf, mats)
	# Face extras FighterFace shows on cue (Lady Lotus's blush): hidden at rest.
	for k: String in inf.get("face_extras", []):
		var n := body.find_child(k, true, false) as Node3D
		if n != null:
			n.visible = false
			FighterFace.extra(body, k, n)
	# Face extras FighterFace moves or shows ("shades", "sweat", "bill", "jaw", "blush"):
	# .rig.json "extras" maps each to the name of its node in the .glb.
	var ex: Dictionary = inf.get("extras", {})
	for k: String in ex:
		var n := body.find_child(String(ex[k]), true, false) as Node3D
		if n == null:
			continue
		if k == "sweat" or k == "blush":
			n.visible = false
		FighterFace.extra(body, k, n)
	return float(inf["head_top"])


static func _face(body: Node3D, inf: Dictionary, mats: Dictionary) -> void:
	var f: Dictionary = inf.get("face", {})
	if f.is_empty():
		return
	# "each": one eye per entry (eyes on stalks or bulges, FighterFace's "one"), each
	# entry's keys over the face's own; otherwise a pair round the head centre.
	var each: Array = f.get("each", [{}])
	for one: Dictionary in each:
		var g := f.duplicate()
		g.merge(one, true)
		var o := {"out": float(g.get("out", 0.93))}
		if g.has("look"):
			o["look"] = Vector2(float(g["look"][0]), float(g["look"][1]))
		if g.has("tilt"):
			o["tilt"] = Vector2(float(g["tilt"][0]), float(g["tilt"][1]))
		for k: String in ["brow_up", "brow_w", "lid", "lid_roll"]:
			if g.has(k):
				o[k] = float(g[k])
		if g.has("shut"):
			o["shut"] = float(g["shut"])
		if f.has("each"):
			o["one"] = true
		for k: String in ["skin", "brow", "lid_mat"]:
			if g.has(k) and mats.has(String(g[k])):
				o[k] = mats[String(g[k])]
		FighterFace.eyes(body, _v3(g["c"]), float(g["hr"]), float(g["spread"]), float(g["up"]), float(g["size"]), o)
	# The top lids cast no shadow: under a low sun a lid's shadow streaks down a long muzzle.
	for e: Dictionary in (body.get_meta("face_rig") as Dictionary)["eyes"]:
		if e.has("lid"):
			for mi in (e["lid"] as Node3D).find_children("*", "GeometryInstance3D", true, false):
				(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if f.has("aim"):
		# Both eyes turned to look at one point ahead, rather than each straight out of
		# the curve of the face (which reads wall-eyed on a round head).
		var aim := _v3(f["aim"])
		for e: Dictionary in (body.get_meta("face_rig") as Dictionary)["eyes"]:
			var piv := e["pivot"] as Node3D
			piv.basis = ModelKit.facing_basis((aim - piv.position).normalized())
			e["rest"] = piv.transform
	if f.has("round") or f.has("glint"):
		# Rounder eye whites ("round" scales their height) and bigger catchlights ("glint").
		var rnd := float(f.get("round", 1.0))
		var gl := float(f.get("glint", 1.0))
		for e: Dictionary in (body.get_meta("face_rig") as Dictionary)["eyes"]:
			var white := (e["open"] as Node3D).get_child(0) as Node3D
			white.scale.y *= rnd
			var pupil := e["pupil"] as Node3D
			for i in [1, 2]:
				var g := pupil.get_child(i) as Node3D
				g.scale *= gl
				g.position *= Vector3(1.0 + (gl - 1.0) * 0.3, 1.0 + (gl - 1.0) * 0.3, 1.0)
	if f.has("iris"):
		# A coloured iris round a smaller pupil (the eye's pupil pivot carries it as it looks about).
		var iris := ModelKit.flat(Color(String(f["iris"])))
		for e: Dictionary in (body.get_meta("face_rig") as Dictionary)["eyes"]:
			var s := float(e["s"])
			var pupil := e["pupil"] as Node3D
			var ink := pupil.get_child(0) as Node3D
			ink.scale *= Vector3(0.62, 0.62, 1.0)
			ink.position.z -= s * 0.06
			ModelKit.part(pupil, ModelKit.sphere(s * 0.66), iris, Vector3(0, 0, s * 0.02), Vector3.ZERO,
				Vector3(1.0, 1.12, 0.45))
	var m: Dictionary = inf.get("mouth", {})
	if not m.is_empty():
		var lip: Material = mats.get(String(m.get("lip", "")), ModelKit.mat(Color.WHITE))
		var tongue := ModelKit.mat(Color(String(m.get("tongue", "e9747f"))))
		FighterFace.mouth(body, _v3(m["p"]), _v3(m["n"]).normalized(), float(m["w"]), lip, tongue)
		FighterFace.rest_mouth(body, String(m.get("rest", "smile")))


## Builds the animal's Club into club, stretched along -Z if reach differs from the model's.
static func build_club(club: Node3D, animal: String, variant: String, reach: float) -> void:
	var path := DIR + animal + "_club.glb"
	_graft(path, "Club", club)
	_dress(club, Color.WHITE, {})
	var built := float((info(animal, variant).get("club", {}) as Dictionary).get("reach", reach))
	if absf(built - reach) > 0.001:
		var k := Transform3D(Basis.from_scale(Vector3(1, 1, reach / built)), Vector3.ZERO)
		for c in club.get_children():
			(c as Node3D).transform = k * (c as Node3D).transform
