class_name ModelKit
extends RefCounted
## The kit the Fighter models are built from (client only): primitive meshes
## with segment counts that suit their size, the soft rim-lit materials, helpers
## that place parts on curved faces, and merge(), which bakes a finished model's
## still parts into a few meshes so each model costs a handful of draw calls.
##
## Every helper is static; client.gd's _part, _mat, ... call these.

## Geometry baked by merge(), per model key and container: built once per animal,
## shared by every later model of it (each keeps its own materials).
static var _baked: Dictionary = {}
## Primitive mesh arrays read back once a run, by shape (mesh_arrays).
static var _arrays: Dictionary = {}


# --- Materials --------------------------------------------------------------

static func mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	return m


## A polished material: brass, bronze, gold, steel.
static func metal(color: Color) -> StandardMaterial3D:
	var m := mat(color)
	m.metallic = 0.6
	m.roughness = 0.32
	m.rim = 0.15
	return m


## A material merge() leaves unshaded by its bake (eyes, glints): crisp and even.
static func flat(color: Color) -> StandardMaterial3D:
	var m := mat(color)
	m.set_meta("flat", true)
	return m


# --- Meshes (segments scaled to the size, so small parts stay cheap) ----------

static func _segs(rad: float, lo: int, hi: int) -> int:
	return clampi(int(rad * 70.0) + lo, lo, hi)


static func sphere(rad: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = rad
	m.height = rad * 2.0
	m.radial_segments = _segs(rad, 10, 36)
	m.rings = maxi(5, m.radial_segments / 2)
	return m


static func capsule(rad: float, length: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = rad
	m.height = maxf(length, rad * 2.0)
	m.radial_segments = _segs(rad, 8, 32)
	m.rings = clampi(int(rad * 20.0) + 2, 2, 8)
	return m


static func cyl(top: float, bottom: float, length: float, segments := 0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = length
	m.radial_segments = segments if segments > 0 else _segs(maxf(top, bottom), 8, 40)
	m.rings = 0
	return m


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = _segs(outer, 12, 40)
	m.ring_segments = clampi(int((outer - inner) * 90.0) + 6, 6, 14)
	return m


## A flat five-pointed star of radius rad, thick deep, facing +Z (and -Z).
static func star_mesh(rad: float, deep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for i in 10:
		var a := PI / 2.0 + TAU * i / 10.0
		var d := rad if i % 2 == 0 else rad * 0.45
		rim.append(Vector3(cos(a) * d, sin(a) * d, 0))
	for face: float in [1.0, -1.0]:
		var c := Vector3(0, 0, deep * 0.5 * face)
		for i in 10:
			var a := rim[i] + Vector3(0, 0, deep * 0.15 * face)
			var b := rim[(i + 1) % 10] + Vector3(0, 0, deep * 0.15 * face)
			st.set_normal((Vector3(0, 0, face) + (a + b).normalized() * 0.3).normalized())
			if face > 0.0:
				st.add_vertex(c)
				st.add_vertex(a)
				st.add_vertex(b)
			else:
				st.add_vertex(c)
				st.add_vertex(b)
				st.add_vertex(a)
	return st.commit()


# --- Placing parts ----------------------------------------------------------

static func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


## A bare pivot under parent at pos, turned by rot.
static func pivot(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	p.rotation = rot
	parent.add_child(p)
	return p


## The direction from a sphere's centre to a point on its front (-Z): x right
## and y up as fractions of its radius.
static func dir(x: float, y: float) -> Vector3:
	return Vector3(x, y, -sqrt(maxf(0.0, 1.0 - x * x - y * y)))


## A point on the front of a sphere of radius rad centred at c (see dir).
static func on(c: Vector3, rad: float, x: float, y: float) -> Vector3:
	return c + dir(x, y) * rad


## The basis whose -Z points along n (out of a face), rolled about n.
static func facing_basis(n: Vector3, roll := 0.0) -> Basis:
	var b := Basis.looking_at(n, Vector3.UP if absf(n.normalized().y) < 0.98 else Vector3.BACK)
	return b * Basis(Vector3.BACK, roll)


## A part turned so its local -Z points along n (flat things on a curved face:
## eyes, patches, lenses), then rolled about n. y_axis: the mesh's own axis is
## Y (a torus or a disc), which is turned to n instead.
static func facing(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, n: Vector3, scl := Vector3.ONE,
		roll := 0.0, y_axis := false) -> MeshInstance3D:
	var mi := part(parent, mesh, m, pos)
	var b := facing_basis(n, roll)
	if y_axis:
		b = b * Basis(Vector3.RIGHT, PI / 2)
	mi.basis = b * Basis.from_scale(scl)
	return mi


## A capsule from a to b.
static func limb(parent: Node3D, m: Material, a: Vector3, b: Vector3, rad: float) -> MeshInstance3D:
	var d := b - a
	var mi := part(parent, capsule(rad, d.length() + rad * 2.0), m, (a + b) * 0.5)
	if d.length_squared() > 0.000001:
		mi.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
	return mi


## Capsules joining the points in turn, tapering from r0 to r1: tails, trunks, necks.
static func chain(parent: Node3D, m: Material, pts: Array[Vector3], r0: float, r1: float) -> void:
	for i in pts.size() - 1:
		limb(parent, m, pts[i], pts[i + 1], lerpf(r0, r1, float(i) / maxf(1.0, pts.size() - 2.0)))


## A curved stroke drawn on the front of a sphere (c, rad), for mouths and marks:
## from x0 to x1 across at height y, bending by bend at the ends (positive curls
## them up into a smile, negative down into a frown) and rising by skew to the right.
static func stroke(parent: Node3D, m: Material, c: Vector3, rad: float, x0: float, x1: float, y: float, bend: float,
		thick: float, skew := 0.0, segs := 6) -> void:
	var pts: Array[Vector3] = []
	for i in segs + 1:
		var u := float(i) / segs
		var t := lerpf(-1.0, 1.0, u)
		pts.append(on(c, rad, lerpf(x0, x1, u), y + bend * t * t + skew * t))
	chain(parent, m, pts, thick, thick)


## An open grin on the front of a sphere (c, rad) at height y: a dark mouth w wide
## and k times as tall, its top hidden under a lip in lip_mat so it reads as a
## crescent; a tongue (or mouthguard) in inner_mat; skew tips it up to the right.
static func open_mouth(parent: Node3D, c: Vector3, rad: float, y: float, w: float, k: float, lip_mat: Material,
		inner_mat: Material, skew := 0.0, teeth := false) -> void:
	var n := dir(0.0, y)
	var p := c + n * rad
	var roll := -skew
	var up := (Basis(n, roll) * Vector3.UP).normalized()
	facing(parent, sphere(w * 0.5), mat(Color("3a1416")), p, n, Vector3(1.0, k, 0.4), roll)
	facing(parent, sphere(w * 0.3), inner_mat, p - up * w * 0.16 * k + n * w * 0.04, n, Vector3(1.0, 0.55, 0.35), roll)
	if teeth:
		facing(parent, box(Vector3(w * 0.5, w * 0.14, w * 0.06)), mat(Color("fdfaf2")), p + up * w * 0.12 * k + n * w * 0.12,
			n, Vector3.ONE, roll)
	facing(parent, sphere(w * 0.56), lip_mat, p + up * w * 0.36 * k + n * w * 0.05, n, Vector3(1.08, k * 0.62, 0.5), roll)


## count small parts round a ring (centre, radius rad, in the plane whose normal
## is axis), from angle a0 to a1: studs, stitches, beads, buttons.
static func ring_of(parent: Node3D, mesh: Mesh, m: Material, centre: Vector3, rad: float, axis: Vector3, count: int,
		a0 := 0.0, a1 := TAU, scl := Vector3.ONE) -> void:
	var b := Basis(Quaternion(Vector3.UP, axis.normalized()))
	var closed := is_equal_approx(a1 - a0, TAU)
	for i in count:
		var a := lerpf(a0, a1, float(i) / float(count if closed else maxi(1, count - 1)))
		var d := b * Vector3(sin(a), 0, cos(a))
		var mi := part(parent, mesh, m, centre + d * rad, Vector3.ZERO, scl)
		mi.basis = Basis(Quaternion(Vector3.UP, d)) * Basis.from_scale(scl)


# --- Merging ----------------------------------------------------------------

## Bakes the still parts of a finished model: under every node, the mesh parts
## with no children of their own become one mesh with a surface per material,
## so a fighter costs a few draw calls rather than a hundred. Pivots (rig, wiggles,
## face parts) stay as they are, with their own parts baked inside them. Each
## vertex gets a soft shade as it bakes (darker underneath and toward the feet,
## a cheap ambient occlusion) through its vertex colour, which the materials
## multiply in, so tinting a material (BalanceTint) still works.
## key: the same for models built the same way (an animal), to share the bake.
static func merge(root: Node3D, key: String, height: float) -> void:
	var counter := [0]
	_merge_node(root, key, Transform3D.IDENTITY, height, counter)


static func _merge_node(node: Node3D, key: String, to_root: Transform3D, height: float, counter: Array) -> void:
	var groups: Dictionary = {}  # material -> Array[MeshInstance3D]
	var order: Array = []
	for c in node.get_children():
		if c is MeshInstance3D and c.get_child_count() == 0 and (c as MeshInstance3D).material_override != null \
				and (c as MeshInstance3D).visible and not c.has_meta("keep"):
			var mi := c as MeshInstance3D
			if not groups.has(mi.material_override):
				groups[mi.material_override] = []
				order.append(mi.material_override)
			(groups[mi.material_override] as Array).append(mi)
	for c in node.get_children():
		if c is Node3D and not (c is MeshInstance3D and c.get_child_count() == 0):
			_merge_node(c as Node3D, key, to_root * (c as Node3D).transform, height, counter)
	var parts := 0
	for m: Material in order:
		parts += (groups[m] as Array).size()
	if parts < 2:
		return
	var id := "%s/%d" % [key, counter[0]]
	counter[0] += 1
	var mesh: ArrayMesh = _baked.get(id)
	if mesh == null or mesh.get_surface_count() != order.size():
		mesh = ArrayMesh.new()
		for m: Material in order:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
				_bake(groups[m] as Array, to_root, height, m.has_meta("flat")))
		_baked[id] = mesh
	var out := MeshInstance3D.new()
	out.name = "Baked"
	out.mesh = mesh
	for i in order.size():
		var m := order[i] as Material
		if m is BaseMaterial3D:
			(m as BaseMaterial3D).vertex_color_use_as_albedo = true
		out.set_surface_override_material(i, m)
	for m: Material in order:
		for mi: MeshInstance3D in groups[m]:
			node.remove_child(mi)
			mi.free()
	node.add_child(out)


## A mesh's [vertices, normals, indices], as surface_get_arrays(0) gives them.
## Reading a mesh back from the renderer waits for the GPU (about half a
## millisecond each, and a model has a couple of hundred parts), so each
## primitive shape is read once a run (_arrays), and a sphere, capsule or box is
## made from the one of size 1 with its segments: scaled, and a capsule's
## halves and middle moved into place, with the same float steps as Godot's
## own generator, so the result is the same to the bit.
static func mesh_arrays(mesh: Mesh) -> Array:
	var prim := mesh as PrimitiveMesh
	if prim == null or prim.flip_faces or prim.add_uv2:
		return _read_back(mesh)
	if mesh is SphereMesh:
		var s := mesh as SphereMesh
		if not s.is_hemisphere and s.height == s.radius * 2.0:
			var unit := _unit_arrays("s/%d/%d" % [s.radial_segments, s.rings], func() -> Mesh:
				var m := SphereMesh.new()
				m.radius = 1.0
				m.height = 2.0
				m.radial_segments = s.radial_segments
				m.rings = s.rings
				return m)
			var scale := Transform3D(Basis.from_scale(Vector3.ONE * s.radius), Vector3.ZERO)
			return [scale * (unit[0] as PackedVector3Array), unit[1], unit[2]]
	elif mesh is CapsuleMesh:
		return _capsule_arrays(mesh as CapsuleMesh)
	elif mesh is BoxMesh:
		var b := mesh as BoxMesh
		if b.subdivide_width == 0 and b.subdivide_height == 0 and b.subdivide_depth == 0:
			# Every corner of an undivided box is at +-size / 2.
			var unit := _unit_arrays("b", func() -> Mesh: return box(Vector3.ONE))
			var scale := Transform3D(Basis.from_scale(b.size), Vector3.ZERO)
			return [scale * (unit[0] as PackedVector3Array), unit[1], unit[2]]
	var key := _shape_key(mesh)
	if key == "":
		return _read_back(mesh)
	var got: Variant = _arrays.get(key)
	if got == null:
		got = _read_back(mesh)
		_arrays[key] = got
	return got


## Capsule: top half-sphere, middle, bottom half-sphere, each (rings + 2) rows
## of (radial_segments + 1) points (CapsuleMesh.create_mesh_array). The unit
## capsule (radius 1, height 2) has every point of a half at p and the middle at
## (x, 0, -z), so each part is that times the radius, moved up or down.
static func _capsule_arrays(c: CapsuleMesh) -> Array:
	var unit := _unit_arrays("c/%d/%d" % [c.radial_segments, c.rings], func() -> Mesh:
		var m := CapsuleMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = c.radial_segments
		m.rings = c.rings
		return m)
	var uv: PackedVector3Array = unit[0]
	var row := c.radial_segments + 1
	var n := (c.rings + 2) * row
	if uv.size() != 3 * n:
		return _read_back(c)
	var r := c.radius
	var h := c.height
	var basis := Basis.from_scale(Vector3.ONE * r)
	var out := Transform3D(basis, Vector3(0.0, 0.5 * h - r, 0.0)) * uv.slice(0, n)
	var mid := uv.slice(n, 2 * n)
	for j in c.rings + 2:
		# The generator's floats: v and the row's y are rounded to 32 bits (Vector3).
		var v := Vector3(float(j) / float(c.rings + 1), 0, 0).x
		var y := Vector3((h - 2.0 * r) * v, 0, 0).x
		y = (0.5 * h - r) - y
		out.append_array(Transform3D(basis, Vector3(0.0, y, 0.0)) * mid.slice(j * row, (j + 1) * row))
	out.append_array(Transform3D(basis, Vector3(0.0, -0.5 * h + r, 0.0)) * uv.slice(2 * n))
	return [out, unit[1], unit[2]]


static func _unit_arrays(key: String, make: Callable) -> Array:
	var got: Variant = _arrays.get(key)
	if got == null:
		got = _read_back(make.call() as Mesh)
		_arrays[key] = got
	return got


## The primitive's shape as a key (equal keys, equal arrays), or "" for a mesh
## that is not a plain primitive.
static func _shape_key(mesh: Mesh) -> String:
	if mesh is CylinderMesh:
		var y := mesh as CylinderMesh
		return "y/%s/%s/%s/%d/%d/%s/%s" % [var_to_str(y.top_radius), var_to_str(y.bottom_radius),
			var_to_str(y.height), y.radial_segments, y.rings, y.cap_top, y.cap_bottom]
	if mesh is BoxMesh:
		var b := mesh as BoxMesh
		return "b/%s/%d/%d/%d" % [var_to_str(b.size), b.subdivide_width, b.subdivide_height, b.subdivide_depth]
	if mesh is TorusMesh:
		var t := mesh as TorusMesh
		return "t/%s/%s/%d/%d" % [var_to_str(t.inner_radius), var_to_str(t.outer_radius), t.rings, t.ring_segments]
	return ""


static func _read_back(mesh: Mesh) -> Array:
	var arr := mesh.surface_get_arrays(0)
	return [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX]]


static func _bake(parts: Array, to_root: Transform3D, height: float, plain: bool) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for mi: MeshInstance3D in parts:
		var arr := mesh_arrays(mi.mesh)
		var v := arr[0] as PackedVector3Array
		var n := arr[1] as PackedVector3Array
		var ix := arr[2] as PackedInt32Array
		var xf := mi.transform
		var nb := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var tv := xf * v
		var tn := nb * n
		var off := verts.size()
		verts.append_array(tv)
		norms.append_array(tn)
		var rv := to_root * tv
		var rb := Transform3D(to_root.basis, Vector3.ZERO) * tn
		var c := PackedColorArray()
		c.resize(tv.size())
		for i in tv.size():
			if plain:
				c[i] = Color.WHITE
				continue
			var up := rb[i].normalized().y * 0.5 + 0.5
			var k := (0.8 + 0.2 * up) * (0.84 + 0.16 * clampf(rv[i].y / (height * 0.55), 0.0, 1.0))
			c[i] = Color(k, k * 0.985, k * 0.97)
		cols.append_array(c)
		if ix.is_empty():
			for i in tv.size():
				idx.append(off + i)
		else:
			var start := idx.size()
			idx.append_array(ix)
			if off > 0:
				for i in range(start, idx.size()):
					idx[i] += off
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays
