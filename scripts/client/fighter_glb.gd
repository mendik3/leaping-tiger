class_name FighterGlb
extends RefCounted
## Fighter models built in Blender (client only; see art/blender/README.md):
## assets/fighters/<animal>[_<variant>].glb with its .rig.json, and the Club
## (assets/fighters/parts/<animal>_club.glb, the detailed one, else
## <animal>_club.glb). client.gd's build_fighter_model builds every Fighter from
## them by default; the code model is the fallback when an animal has no Blender
## model or its .glb fails to load, and can be asked for with
## --model-variant <animal>:code ("all:code" for every animal). Other Blender
## variants: --model-variant <animal>:blender_<variant> (comma separated for several).
##
## The .glb carries the same parts the code model has where the animation looks
## for them: a "Body" whose pivots (arm_l, arm_r, leg_l, leg_r, wiggle_*) sit at
## the code model's places with no turn of their own, and a "Club" along -Z,
## exactly the archetype's reach long. Its materials are named; each becomes a
## ModelKit material of its colour, "sash" and "sash_dark" take the slot colour.
## The face (eyes, brows, mouth shapes) is built by FighterFace on the anchors in
## the .rig.json, so every expression works as on the code models.
##
## No held Club (Rules.horn_is_club: Princess Sparkle, on four legs): the Body
## has a "horn" pivot (listed in the .rig.json "rig", never turned) with an
## empty "horn_tip" at the point; trails, the Swing glint and the Horn Beam
## start there (build_fighter_model's "horn_tip" meta). Her head has no pivot
## of its own: thrusts and tosses turn the whole Body (FighterAnim.horn). Her
## forelegs are on "arm_l"/"arm_r", her hind legs on "leg_l"/"leg_r". Any
## <animal>_club.glb (hers is a bare Club with only grip and tip) is not built:
## the "Club" node stays empty.

const DIR := "res://assets/fighters/"
const PARTS_DIR := "res://assets/fighters/parts/"
const DEFAULT := "blender"  ## the variant every animal gets unless asked otherwise

static var _info: Dictionary = {}  ## .rig.json contents by base path
static var _scenes: Dictionary = {}  ## loaded .glb scenes by path (null: failed to load)
static var _merged: Dictionary = {}  ## merged meshes by "<path>/<pivot path>/<material>"


## The Blender variant this animal is built from ("blender", "blender_gi", ...), or
## "" for the code model: the one asked for with --model-variant, else DEFAULT. A
## variant whose files are missing or fail to load falls back to the code model.
static func variant_for(opts: Dictionary, animal: String) -> String:
	var want := DEFAULT
	for part in String(opts.get("model-variant", "")).split(",", false):
		var kv := part.split(":")
		if kv.size() == 2 and (kv[0] == animal or (kv[0] == "all" and want == DEFAULT)):
			want = kv[1]
	if not want.begins_with("blender"):
		return ""
	if not FileAccess.file_exists(_base(animal, want) + ".rig.json"):
		return ""
	if info(animal, want).is_empty():
		return ""
	if not _has_node(_base(animal, want) + ".glb", "Body"):
		return ""
	if Rules.horn_is_club(animal):
		# No held Club: the horn is the Club, the Body's "horn" pivot with its "horn_tip".
		return want if _has_node(_base(animal, want) + ".glb", "horn_tip") else ""
	if not _has_node(club_path(animal), "Club"):
		return ""
	return want


static var _nodes_ok: Dictionary = {}  ## "<path>#<node>" -> whether the .glb loads and has that node


## Whether the .glb at path loads and has a node named under, once per run.
static func _has_node(path: String, under: String) -> bool:
	var key := path + "#" + under
	if not _nodes_ok.has(key):
		var ok := false
		var ps := _scene(path)
		if ps != null:
			var inst := ps.instantiate()
			ok = inst.find_child(under, true, false) != null
			inst.free()
			if not ok:
				push_error("FighterGlb: no %s in %s; the code model stands in" % [under, path])
		_nodes_ok[key] = ok
	return _nodes_ok[key]


static func _base(animal: String, variant: String) -> String:
	var suffix := variant.trim_prefix("blender").trim_prefix("_")
	return DIR + animal + ("" if suffix == "" else "_" + suffix)


## The animal's Club model: the detailed one in parts/ if there is one.
static func club_path(animal: String) -> String:
	var detailed := PARTS_DIR + animal + "_club.glb"
	return detailed if ResourceLoader.exists(detailed) else DIR + animal + "_club.glb"


## The loaded scene at path, once per run; null (with an error) if it won't load.
static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		var ps: PackedScene = null
		if ResourceLoader.exists(path):
			ps = load(path) as PackedScene
		if ps == null:
			push_error("FighterGlb: can't load %s; the code model stands in" % path)
		_scenes[path] = ps
	return _scenes[path]


static func info(animal: String, variant: String) -> Dictionary:
	var base := _base(animal, variant)
	if not _info.has(base):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".rig.json"))
		if not parsed is Dictionary:
			push_error("FighterGlb: %s.rig.json is not a JSON object; the code model stands in" % base)
			parsed = {}
		_info[base] = parsed
	return _info[base]


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Moves the parts under the .glb's node named under into parent, keeping their
## places (both roots sit at the origin).
static func _graft(path: String, under: String, parent: Node3D) -> void:
	var inst := _scene(path).instantiate()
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


## Joins the still mesh pieces under each pivot that share a material into one
## mesh, so a fighter costs a draw call per material per moving part rather than
## per piece. Pieces the rig json names (pivots, extras, wiggles) are left alone,
## as are pieces with children or that cast no shadow differently from their
## neighbours. The joined meshes are made once per model and shared by its views.
static func _join(root: Node3D, key: String, keep_names: Dictionary) -> void:
	_join_under(root, key, root, keep_names)


static func _join_under(node: Node3D, key: String, root: Node3D, keep_names: Dictionary) -> void:
	var groups: Dictionary = {}  # [material name, casts shadow] -> Array[MeshInstance3D]
	var order: Array = []
	for c in node.get_children():
		if c is MeshInstance3D and c.get_child_count() == 0 and not keep_names.has(String(c.name)) \
				and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).mesh.get_surface_count() == 1:
			var mi := c as MeshInstance3D
			var src := mi.mesh.surface_get_material(0)
			var g := "%s|%d" % [src.resource_name if src != null else "", mi.cast_shadow]
			if not groups.has(g):
				groups[g] = []
				order.append(g)
			(groups[g] as Array).append(mi)
		elif c is Node3D:
			_join_under(c as Node3D, key, root, keep_names)
	for g: String in order:
		var parts: Array = groups[g]
		if parts.size() < 2:
			continue
		var id := "%s/%s/%s" % [key, root.get_path_to(node), g]
		var mesh: ArrayMesh = _merged.get(id)
		if mesh == null:
			mesh = _joined(parts)
			_merged[id] = mesh
		var first := parts[0] as MeshInstance3D
		var out := MeshInstance3D.new()
		out.name = String(first.name) + "_joined"
		out.mesh = mesh
		out.cast_shadow = first.cast_shadow
		node.add_child(out)
		for mi: MeshInstance3D in parts:
			node.remove_child(mi)
			mi.free()


## One mesh of the pieces (one surface each, all the same material), in their
## parent's space: positions, normals, vertex colours (the baked occlusion), indices.
static func _joined(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var mat: Material = null
	for mi: MeshInstance3D in parts:
		var arr := mi.mesh.surface_get_arrays(0)
		mat = mi.mesh.surface_get_material(0)
		var v := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var xf := mi.transform
		var nb := xf.basis.inverse().transposed()
		var off := verts.size()
		verts.append_array(xf * v)
		var n: Variant = arr[Mesh.ARRAY_NORMAL]
		if n != null and (n as PackedVector3Array).size() == v.size():
			for nn: Vector3 in (n as PackedVector3Array):
				norms.append((nb * nn).normalized())
		else:
			for i in v.size():
				norms.append(Vector3.UP)
		var c: Variant = arr[Mesh.ARRAY_COLOR]
		if c != null and (c as PackedColorArray).size() == v.size():
			cols.append_array(c as PackedColorArray)
		else:
			for i in v.size():
				cols.append(Color.WHITE)
		var ix: Variant = arr[Mesh.ARRAY_INDEX]
		var flip := xf.basis.determinant() < 0.0
		if ix == null:
			for i in range(0, v.size(), 3):
				idx.append_array([off + i, off + i + (2 if flip else 1), off + i + (1 if flip else 2)])
		else:
			var pi := ix as PackedInt32Array
			for i in range(0, pi.size(), 3):
				idx.append_array([off + pi[i], off + pi[i + (2 if flip else 1)], off + pi[i + (1 if flip else 2)]])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, mat)
	return mesh


## Every node name the rig json refers to: these stay their own nodes.
static func _named(inf: Dictionary) -> Dictionary:
	var out := {}
	for k: String in ["rig", "rig_hidden", "face_extras"]:
		for n: Variant in inf.get(k, []):
			out[String(n)] = true
	for k: String in ["wiggles", "rig_meta"]:
		for n: String in (inf.get(k, {}) as Dictionary):
			out[n] = true
	for n: Variant in (inf.get("extras", {}) as Dictionary).values():
		out[String(n)] = true
	return out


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
	# (no_shadow first, so a part that casts none isn't joined with its neighbours that do)
	for pre: String in inf.get("no_shadow", []):
		for n in body.find_children(pre + "*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_join(body, _base(animal, variant), _named(inf))
	var mats := _dress(body, color, {})
	for k: String in inf.get("fur", []):
		if mats.has(k):
			fur.append(mats[k])
	body.set_meta("sash_built", bool(inf.get("sash_built", false)))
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


## Builds the animal's Club into club, stretched along -Z if reach differs from the
## model's. A Club with a "canopy" (Auntie Yaya's umbrella, open) gives the body's rig
## that pivot, hidden until her Umbrella Glide opens it.
static func build_club(club: Node3D, animal: String, variant: String, reach: float) -> void:
	var path := club_path(animal)
	_graft(path, "Club", club)
	_join(club, path, {"canopy": true, "furled": true, "grip": true, "tip": true})
	_dress(club, Color.WHITE, {})
	var built := _club_reach(animal, variant, path, reach)
	if absf(built - reach) > 0.001:
		var k := Transform3D(Basis.from_scale(Vector3(1, 1, reach / built)), Vector3.ZERO)
		for c in club.get_children():
			(c as Node3D).transform = k * (c as Node3D).transform
	var canopy := club.find_child("canopy", false, false) as Node3D
	var body := club.get_parent().get_node_or_null("Body") as Node3D if club.get_parent() != null else null
	if canopy != null and body != null:
		var rig: Dictionary = body.get_meta("rig", {})
		rig["canopy"] = canopy
		canopy.visible = false
		canopy.set_meta("rig_hidden", true)
		body.set_meta("rig", rig)


## The length the Club was built at: from the detailer's json beside a parts/ Club
## (<animal>_club.json "reach", or <animal>_parts.json / _acc.json "club"), else the
## rig json's "club" "reach", else reach (no stretch).
static func _club_reach(animal: String, variant: String, path: String, reach: float) -> float:
	if path.begins_with(PARTS_DIR):
		for f: String in [animal + "_club.json", animal + "_parts.json", animal + "_acc.json"]:
			var p := PARTS_DIR + f
			if not FileAccess.file_exists(p):
				continue
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				if (d as Dictionary).has("reach"):
					return float(d["reach"])
				if (d as Dictionary).get("club") is Dictionary and (d["club"] as Dictionary).has("reach"):
					return float(d["club"]["reach"])
	return float((info(animal, variant).get("club", {}) as Dictionary).get("reach", reach))
