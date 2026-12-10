class_name ChargeProjectileFx
extends Node3D
## Elemental silhouettes for the halfway-release projectiles. Local forward is -Z.

const STYLES := {
	"panda": ["Bamboo Gale", Color("9ce775"), Color("eaffbf"), 1.7],
	"bear": ["River Breaker", Color("329edc"), Color("d3faff"), -0.5],
	"rhino": ["Forge Bolt", Color("ed602a"), Color("ffcd77"), 4.0],
	"elephant": ["Rain Squall", Color("637fcb"), Color("c2dfff"), 0.0],
	"tiger": ["Ember Slash", Color("ff5b24"), Color("ffde78"), -0.8],
	"monkey": ["Golden Nimbus", Color("f5b432"), Color("fff3a7"), 2.8],
	"crane": ["Lotus Fan", Color("ee70aa"), Color("ffe6f4"), -2.0],
	"kangaroo": ["Red Dust Jab", Color("d13b39"), Color("ffc790"), 1.2],
	"rabbit": ["Neon Riff", Color("e447d1"), Color("73faff"), 0.6],
	"mouse": ["Saffron Spark", Color("ffbd28"), Color("ffffa6"), 5.2],
	"frog": ["Lily Skipper", Color("44bd94"), Color("bdf8dd"), 1.5],
	"duck": ["Paper Gale", Color("e54c45"), Color("fff3cf"), 5.8],
}

var _shots: Dictionary = {}
var _models: Dictionary = {}


static func title(animal: String) -> String:
	return STYLES.get(animal, STYLES["tiger"])[0]


func clear() -> void:
	for shot: Dictionary in _shots.values():
		(shot["root"] as Node3D).queue_free()
	_shots.clear()


## ground: the arena hazard, for the height of a Golf-Fu course under each shot.
func show_shots(shots: Array, delta: float, ground: Hazard = null) -> void:
	var seen := {}
	for data: Array in shots:
		var id := int(data[0])
		seen[id] = true
		var animal := String(data[1])
		var at := Vector3(float(data[2]), 0.85, float(data[3]))
		if ground != null:
			at.y += ground.ground_height(at)
		var dir := Vector2(float(data[4]), float(data[5]))
		if not _shots.has(id):
			if not _models.has(animal):
				var template := Node3D.new()
				add_child(template)
				_make(template, animal).name = "Art"
				template.hide()
				_models[animal] = template
			var root := (_models[animal] as Node3D).duplicate() as Node3D
			add_child(root)
			root.show()
			root.position = at
			_shots[id] = {"root": root, "art": root.get_node("Art"), "age": 0.0, "direction": dir}
			if animal == "bear":
				_shots[id]["tail"] = root.get_node("Art/Tail")
		var shot: Dictionary = _shots[id]
		var root: Node3D = shot["root"]
		var art: Node3D = shot["art"]
		var age := float(shot["age"]) + delta
		var boosts := int(data[6]) if data.size() > 6 else 0
		root.scale = Vector3.ONE * (1.0 + 0.075 * mini(boosts, 4))
		shot["age"] = age
		if shot["direction"] != dir:
			root.position = at
		shot["direction"] = dir
		root.position = root.position.lerp(at, 1.0 - exp(-38.0 * delta))
		root.rotation.y = atan2(-dir.x, -dir.y)
		var roll := float(STYLES.get(animal, STYLES["tiger"])[3])
		if animal in ["panda", "rhino", "duck"]:
			art.rotation.z = age * roll
		else:
			art.rotation.z = 0.18 * sin(age * (6.0 + absf(roll)))
		if animal == "bear":
			# Bank the fish to show the flank from the arena camera. The tail leads the stroke.
			art.rotation.z = 0.63 * dir.x + 0.14 * sin(age * 19.0)
			art.rotation.y = 0.10 * sin(age * 25.0)
			(shot["tail"] as Node3D).rotation.y = 0.49 * sin(age * 25.0 - 0.85)
		if animal in ["crane", "frog"]:
			art.rotation.y = age * roll
		art.position.y = sin(age * (27.0 if animal == "frog" else 13.0)) * (0.18 if animal == "frog" else 0.065)
	for id: int in _shots.keys():
		if not seen.has(id):
			(_shots[id]["root"] as Node3D).queue_free()
			_shots.erase(id)


func _make(root: Node3D, animal: String) -> Node3D:
	var art := Node3D.new()
	root.add_child(art)
	art.scale = Vector3.ONE * 1.15
	var style: Array = STYLES.get(animal, STYLES["tiger"])
	var color: Color = style[1]
	var light: Color = style[2]
	var outer := _body_mat(color)
	var inner := _body_mat(light, 0.34)
	var glow := _ink(light)
	match animal:
		"panda":
			for i in 3:
				_gust_vane(art, i * TAU / 3.0, inner if i == 0 else outer)
			for i in 5:
				var a := i * 2.4
				var leaf := ModelKit.pivot(art, Vector3(cos(a) * 0.59, sin(a) * 0.42, 0.17 * i), Vector3(0.2, a, a))
				_petal(leaf, 0.12, 0.46, 0.08, _body_mat(Color("4c932d")))
				_line(leaf, Vector3(0, 0.037, -0.18), Vector3(0, 0.037, 0.22), 0.012, inner)
		"bear":
			_salmon(art)
			# The bow wave splits along the flanks, exposing the salmon's outline.
			for side: float in [-1.0, 1.0]:
				var foam: Array[Vector3] = [Vector3(side * 0.19, -0.18, -0.49), Vector3(side * 0.40, -0.24, -0.15),
					Vector3(side * 0.50, -0.26, 0.24), Vector3(side * 0.56, -0.20, 0.64)]
				_tube(root, foam, [0.013, 0.045, 0.036, 0.006], inner)
				_oval(root, Vector3(side * 0.59, -0.17, 0.83), Vector3(0.033, 0.034, 0.083), outer)
		"rhino":
			var iron := _body_mat(Color("454047"), 0.31, 0.55)
			var tip := ModelKit.cyl(0.015, 0.44, 1.05)
			tip.radial_segments = 6
			_part(art, tip, iron, Vector3(0, 0, -0.24), Vector3(-PI / 2.0, 0, 0))
			for i in 3:
				var fin := ModelKit.pivot(art, Vector3.ZERO, Vector3(0, 0, TAU * i / 3.0))
				_badge(fin, PackedVector2Array([Vector2(0.18, -0.35), Vector2(0.53, 0.48),
					Vector2(0.48, 0.69), Vector2(0.21, 0.47)]), 0.085, outer)
			var collar := ModelKit.cyl(0.28, 0.41, 0.38)
			collar.radial_segments = 6
			_part(art, collar, iron, Vector3(0, 0, 0.47), Vector3(-PI / 2.0, 0, 0))
			var girdle := ModelKit.cyl(0.46, 0.46, 0.10)
			girdle.radial_segments = 6
			_part(art, girdle, outer, Vector3(0, 0, 0.25), Vector3(PI / 2.0, 0, 0))
			for i in 5:
				var a := TAU * i / 5.0
				_line(art, Vector3(cos(a) * 0.42, sin(a) * 0.42, 0.25), Vector3(cos(a) * 0.09, sin(a) * 0.09, -0.55), 0.025, glow)
			_oval(art, Vector3(0, 0, -0.75), Vector3(0.09, 0.09, 0.11), glow)
		"elephant":
			var slate := _body_mat(Color("44546e"))
			_oval(art, Vector3(0, 0.03, -0.07), Vector3(0.54, 0.2, 0.53), slate)
			for i in 6:
				var a := TAU * i / 6.0
				_oval(art, Vector3(cos(a) * 0.37, 0.16 + sin(a) * 0.17, sin(a) * 0.4),
					Vector3(0.28, 0.24, 0.32), outer if i % 2 == 0 else slate)
			var lightning := ModelKit.pivot(art, Vector3(-0.07, -0.28, -0.49), Vector3(0.94, 0.77, -0.18))
			_badge(lightning, PackedVector2Array([Vector2(-0.20, -0.30), Vector2(0.14, -0.30),
				Vector2(0.03, -0.02), Vector2(0.23, -0.06), Vector2(-0.13, 0.45), Vector2(-0.07, 0.12),
				Vector2(-0.24, 0.13)]), 0.07, _ink(Color("ffe598")))
			for i in 4:
				var x := (i - 1.5) * 0.23
				var rain := ModelKit.pivot(art, Vector3(x, -0.22, 0.10 + i * 0.09), Vector3(0.73, 0.12, -0.20))
				_petal(rain, 0.038, 0.42, 0.03, inner)
		"tiger":
			var slash := ModelKit.pivot(art, Vector3.ZERO, Vector3(0.12, -0.18, -0.42))
			for i in 3:
				var claw := ModelKit.pivot(slash, Vector3(-0.15 * i, 0.12 * i, 0.34 * i))
				claw.scale *= 1.0 - 0.17 * i
				_flame(claw, outer, glow)
				var ember := ModelKit.pivot(claw, Vector3(0.49 - 0.40 * i, 0.05, 0.57 + 0.17 * i), Vector3(-0.12, i * 0.13, 0))
				_petal(ember, 0.061, 0.29, 0.05, glow)
		"monkey":
			for i in 6:
				var a := i * 1.17
				_oval(art, Vector3(cos(a) * 0.38, sin(a) * 0.28, 0.13 * i - 0.26), Vector3(0.25, 0.22, 0.31),
					inner if i % 3 == 0 else outer)
			for side: float in [-1.0, 1.0]:
				var curl: Array[Vector3] = []
				var widths: Array[float] = []
				for j in 28:
					var t := j / 27.0
					var a := t * TAU * 1.15
					var r := 0.39 * (1.0 - 0.88 * t)
					curl.append(Vector3(side * 0.36, 0.12 + sin(a) * r, cos(a) * r - 0.14))
					widths.append(0.10 - 0.07 * t)
				_tube(art, curl, widths, inner)
			_petal(ModelKit.pivot(art, Vector3(0, 0.02, 0.18), Vector3(-0.28, 0, 0)), 0.24, 0.95, 0.18, outer)
			_crescent(art, 0.38, 0.065, -0.40, 0.65, _body_mat(Color("b47628"), 0.3, 0.3))
		"crane":
			_lotus(art, outer, inner, 1.0)
		"kangaroo":
			_glove(art)
			var dust := _body_mat(Color("ba7350"))
			for i in 4:
				var a := i * 2.3
				_oval(art, Vector3(cos(a) * 0.41, sin(a) * 0.30 - 0.10, 0.59 + i * 0.12),
					Vector3(0.09, 0.08, 0.12), dust, Vector3(a, a, a))
		"rabbit":
			var pick := ModelKit.pivot(art, Vector3.ZERO, Vector3(-0.17, 0, -0.24))
			var outline := PackedVector2Array([Vector2(0, -0.73), Vector2(0.35, -0.25), Vector2(0.46, 0.03),
				Vector2(0.40, 0.25), Vector2(0.20, 0.35), Vector2(-0.20, 0.35), Vector2(-0.40, 0.25),
				Vector2(-0.46, 0.03), Vector2(-0.35, -0.25)])
			_badge(pick, outline, 0.12, _body_mat(Color("f3bb70"), 0.35, 0.35))
			var enamel := ModelKit.pivot(pick, Vector3(0, 0.053, 0))
			enamel.scale = Vector3(0.89, 1, 0.89)
			_badge(enamel, outline, 0.057, _body_mat(Color("29775c"), 0.29))
			_part(pick, ModelKit.star_mesh(0.18, 0.035), inner, Vector3(0, 0.095, 0.04), Vector3(-PI / 2.0, 0, 0))
			for side: float in [-1.0, 1.0]:
				var note := ModelKit.pivot(art, Vector3(0.49 * side, 0, 0.27 * side), Vector3(0.25, 0.18, -0.30))
				_oval(note, Vector3.ZERO, Vector3(0.14, 0.085, 0.10), inner)
				_line(note, Vector3(0.09, 0, 0), Vector3(0.09, 0.40, 0), 0.032, inner)
				_line(note, Vector3(0.09, 0.40, 0), Vector3(0.23, 0.32, 0), 0.04, inner)
			for i in 2:
				var r := 0.64 - i * 0.12
				_part(art, ModelKit.torus(r - 0.055, r), glow if i == 1 else outer, Vector3(0, 0, i * 0.34 - 0.32),
					Vector3(PI / 2.0, 0, 0))
		"mouse":
			var bolt := PackedVector2Array([Vector2(-0.06, -0.88), Vector2(0.51, -0.14), Vector2(0.11, -0.13),
				Vector2(0.39, 0.51), Vector2(-0.47, 0.06), Vector2(-0.09, 0.02)])
			_badge(art, bolt, 0.17, _body_mat(Color("e6a51a"), 0.24, 0.38))
			for side: float in [-1.0, 1.0]:
				var spark := ModelKit.pivot(art, Vector3(0.42 * side, 0.10, 0.35), Vector3(0, side * 0.38, side * 0.25))
				spark.scale *= 0.37
				_badge(spark, bolt, 0.16, inner)
			var points := [Vector3(-0.06, 0.14, -0.74), Vector3(0.34, 0.14, -0.21), Vector3(-0.06, 0.14, -0.15),
				Vector3(0.21, 0.14, 0.35)]
			for i in range(1, points.size()):
				_line(art, points[i - 1], points[i], 0.027, glow)
		"frog":
			_lily(art, outer, inner)
			for i in 2:
				_part(art, ModelKit.torus(0.41 - 0.08 * i, 0.46 - 0.08 * i), inner,
					Vector3(0, -0.28, 0.36 + i * 0.26))
		"duck":
			_umbrella(art, outer, inner)
	_wake(root, color, light)
	return art


func _wake(root: Node3D, color: Color, light: Color) -> void:
	var mesh := ImmediateMesh.new()
	for lane in 3:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var tilt := 0.28 + lane * 1.05
		var axis := Vector3(cos(tilt), sin(tilt), 0.0)
		for i in 14:
			var t := float(i) / 13.0
			var z := 0.32 + t * (1.45 - lane * 0.18)
			var width := (1.0 - t) * (0.16 - lane * 0.024)
			var point := Vector3(0, 0, z) + axis * (0.15 * sin(t * PI * 0.9)) + Vector3.DOWN * t * 0.15
			mesh.surface_set_color(Color(light.lerp(color, t), (1.0 - t) * 0.54))
			mesh.surface_add_vertex(point - axis * width)
			mesh.surface_set_color(Color(color, (1.0 - t) * 0.10))
			mesh.surface_add_vertex(point + axis * width)
		mesh.surface_end()
	var material := _ink(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_part(root, mesh, material, Vector3.ZERO)


## Folded strips give wind, water, fire and petals a lit ridge and a sharp edge.
func _fold(parent: Node3D, rows: Array[PackedVector3Array], material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rows.size() - 1):
		for j in 2:
			var a := rows[i][j]
			var b := rows[i + 1][j]
			var c := rows[i][j + 1]
			var d := rows[i + 1][j + 1]
			for point in [a, c, b, b, c, d]:
				surface.add_vertex(point)
	surface.generate_normals()
	_part(parent, surface.commit(), material, Vector3.ZERO)


func _petal(parent: Node3D, width: float, length: float, lift: float, material: Material) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in 13:
		var t := i / 12.0
		var fullness := pow(maxf(0.0, sin(t * PI)), 0.78)
		var center := Vector3(0, lift * t * t, length * t)
		rows.append(PackedVector3Array([center + Vector3.LEFT * fullness * width,
			center + Vector3.UP * fullness * width * 0.47, center + Vector3.RIGHT * fullness * width]))
	_fold(parent, rows, material)


func _gust_vane(parent: Node3D, phase: float, material: Material) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in 30:
		var t := i / 29.0
		var a := phase + TAU * 0.84 * t
		var radial := Vector3(cos(a), sin(a), 0)
		var center := radial * (0.25 + 0.38 * sin(t * PI)) + Vector3.BACK * lerpf(-0.82, 0.97, t)
		var width := 0.24 * sin(t * PI)
		rows.append(PackedVector3Array([center - Vector3.BACK * width, center + radial * width * 0.50,
			center + Vector3.BACK * width]))
	_fold(parent, rows, material)


func _salmon(parent: Node3D) -> void:
	# Nose to tail stock. Each section gives Z, centre height, width and depth.
	var sections: Array[Vector4] = [Vector4(-0.96, 0.035, 0.022, 0.035), Vector4(-0.84, 0.045, 0.15, 0.14),
		Vector4(-0.62, 0.04, 0.235, 0.23), Vector4(-0.34, 0.055, 0.292, 0.325),
		Vector4(-0.04, 0.055, 0.285, 0.343), Vector4(0.23, 0.025, 0.228, 0.267),
		Vector4(0.47, 0.0, 0.145, 0.166), Vector4(0.65, -0.008, 0.075, 0.086),
		Vector4(0.73, 0, 0.045, 0.067)]
	var back := Color("455a60")
	var flank := Color("d9806a")
	var belly := Color("ffe6cc")
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(sections.size() - 1):
		for j in 16:
			for corner: Vector2i in [Vector2i(row, j), Vector2i(row, j + 1), Vector2i(row + 1, j),
					Vector2i(row, j + 1), Vector2i(row + 1, j + 1), Vector2i(row + 1, j)]:
				var ring := sections[corner.x]
				var a := TAU * corner.y / 16.0
				var h := sin(a)
				var color := belly.lerp(flank, smoothstep(-0.62, -0.04, h)).lerp(back, smoothstep(0.32, 0.86, h))
				skin.set_color(color)
				var prev := sections[maxi(corner.x - 1, 0)]
				var next := sections[mini(corner.x + 1, sections.size() - 1)]
				var slope := ((next.z - prev.z) * cos(a) * cos(a) + (next.w - prev.w) * h * h) / (next.x - prev.x)
				skin.set_normal(Vector3(cos(a), h * ring.z / ring.w, -slope).normalized())
				skin.add_vertex(Vector3(cos(a) * ring.z, ring.y + h * ring.w, ring.x))
	var scales := _body_mat(Color.WHITE, 0.36, 0.13)
	scales.vertex_color_use_as_albedo = true
	scales.vertex_color_is_srgb = true
	scales.emission_enabled = false
	_part(parent, skin.commit(), scales, Vector3.ZERO)

	var ink := _body_mat(Color("283b41"))
	var fin := _body_mat(Color("9d5954"))
	var ivory := _body_mat(Color("ffe9ba"))
	_oval(parent, Vector3(0, -0.021, -0.845), Vector3(0.116, 0.041, 0.118), ivory)
	for side: float in [-1.0, 1.0]:
		var mouth: Array[Vector3] = [Vector3(side * 0.040, 0.020, -0.946), Vector3(side * 0.148, 0.023, -0.838),
			Vector3(side * 0.175, 0.049, -0.775)]
		_tube(parent, mouth, [0.006, 0.014, 0.006], ink)
	# Extrude the fins in the vertical plane. The little adipose fin behind
	# the dorsal and the broad, shallow-forked tail give a salmon its profile.
	var upright := Vector3(0, 0, PI / 2.0)
	var dorsal := ModelKit.pivot(parent, Vector3(0, 0.29, -0.13), upright)
	_badge(dorsal, PackedVector2Array([Vector2(0, -0.15), Vector2(0.27, -0.08), Vector2(0.21, 0.08),
		Vector2(0.01, 0.33), Vector2(-0.04, 0.12)]), 0.055, ink)
	var adipose := ModelKit.pivot(parent, Vector3(0, 0.12, 0.48), upright)
	_badge(adipose, PackedVector2Array([Vector2(0, -0.08), Vector2(0.096, 0.02), Vector2(0.08, 0.08),
		Vector2(-0.04, 0.12)]), 0.035, fin)
	var tail := ModelKit.pivot(parent, Vector3(0, 0, 0.64))
	tail.name = "Tail"
	var fan := ModelKit.pivot(tail, Vector3.ZERO, upright)
	_badge(fan, PackedVector2Array([Vector2(0.065, -0.04), Vector2(0.28, 0.28), Vector2(0.32, 0.42),
		Vector2(0.19, 0.40), Vector2(0, 0.28), Vector2(-0.20, 0.40), Vector2(-0.30, 0.39),
		Vector2(-0.22, 0.20), Vector2(-0.07, -0.04)]), 0.07, fin)
	for side: float in [-1.0, 1.0]:
		var cheek := Vector3(side * 0.196, 0.105, -0.68)
		_oval(parent, cheek, Vector3(0.049, 0.088, 0.081), ivory)
		_oval(parent, cheek + Vector3(side * 0.039, 0.005, -0.012), Vector3(0.026, 0.058, 0.052), ink)
		var gill: Array[Vector3] = [Vector3(side * 0.21, 0.18, -0.49), Vector3(side * 0.264, 0.06, -0.44),
			Vector3(side * 0.226, -0.09, -0.47)]
		_tube(parent, gill, [0.008, 0.021, 0.008], fin)
		var flipper := ModelKit.pivot(parent, Vector3(side * 0.23, -0.09, -0.35), Vector3(0, 0, side * -0.25))
		_badge(flipper, PackedVector2Array([Vector2(0, -0.02), Vector2(0.13 * side, 0.055),
			Vector2(0.26 * side, 0.30), Vector2(0.05 * side, 0.23)]), 0.045, fin)
		for j in 4:
			var r := sections[3 + j]
			var a := 0.51 + 0.16 * (j % 2)
			_oval(parent, Vector3(side * cos(a) * r.z, r.y + sin(a) * r.w, r.x),
				Vector3(0.022, 0.029, 0.047), ink)


func _flame(parent: Node3D, red: Material, gold: Material) -> void:
	var rows: Array[PackedVector3Array] = []
	var hot: Array[PackedVector3Array] = []
	for i in 25:
		var t := i / 24.0
		var x := lerpf(-0.93, 0.93, t)
		var edge := Vector3(x, 0.13 * sin(t * PI), -0.59 + x * x * 0.89)
		var width := sin(t * PI) * (0.32 + 0.17 * pow(absf(sin(t * PI * 3.0)), 4.0))
		rows.append(PackedVector3Array([edge, edge + Vector3(0, width * 0.32, width * 0.36), edge + Vector3.BACK * width]))
		hot.append(PackedVector3Array([edge + Vector3.UP * 0.008, edge + Vector3(0, width * 0.23, width * 0.13),
			edge + Vector3(0, width * 0.32, width * 0.30)]))
	_fold(parent, rows, red)
	_fold(parent, hot, gold)


func _crescent(parent: Node3D, span: float, thickness: float, depth: float, tilt: float, material: Material) -> void:
	var blade := ModelKit.pivot(parent, Vector3.ZERO, Vector3(0, 0, tilt))
	var path: Array[Vector3] = []
	var sizes: Array[float] = []
	for i in 19:
		var t := float(i) / 18.0
		var a := lerpf(-1.35, 1.35, t)
		path.append(Vector3(sin(a) * span, cos(a) * span * 0.55 - 0.2, depth + (1.0 - cos(a)) * 0.68))
		sizes.append(maxf(0.008, sin(PI * t) * thickness))
	_tube(blade, path, sizes, material)


func _tube(parent: Node3D, path: Array[Vector3], radii: Array[float], material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(path.size() - 1):
		for side in 8:
			for corner: Vector2i in [Vector2i(row, side), Vector2i(row + 1, side), Vector2i(row, side + 1),
					Vector2i(row, side + 1), Vector2i(row + 1, side), Vector2i(row + 1, side + 1)]:
				var k := corner.x
				var d := path[maxi(k - 1, 0)].direction_to(path[mini(k + 1, path.size() - 1)])
				var right := d.cross(Vector3.UP).normalized()
				var up := right.cross(d)
				var a := TAU * corner.y / 8.0
				var normal := right * cos(a) + up * sin(a)
				surface.set_normal(normal)
				surface.add_vertex(path[k] + normal * radii[k])
	_part(parent, surface.commit(), material, Vector3.ZERO)


func _lily(parent: Node3D, outer: Material, inner: Material) -> void:
	var rim := PackedVector2Array([Vector2.ZERO])
	for i in 23:
		var a := 0.36 + (TAU - 0.72) * i / 22.0
		rim.append(Vector2(cos(a) * 0.62, sin(a) * 0.54))
	var pad := ModelKit.pivot(parent, Vector3.ZERO, Vector3(-0.15, -0.9, 0))
	_badge(pad, rim, 0.095, _body_mat(Color("398848")))
	for a in [0.65, 1.45, 2.45, 3.35, 4.35, 5.35]:
		_line(pad, Vector3(0, 0.055, 0), Vector3(cos(a) * 0.55, 0.055, sin(a) * 0.46), 0.014, outer)
	var flower := ModelKit.pivot(pad, Vector3(-0.12, 0.11, 0.08))
	_lotus(flower, _body_mat(Color("e18caf")), inner, 0.48)


func _lotus(parent: Node3D, outer: Material, inner: Material, scale_factor: float) -> void:
	var bloom := ModelKit.pivot(parent, Vector3.ZERO)
	bloom.scale = Vector3.ONE * scale_factor
	for layer in 2:
		var count := 8 if layer == 0 else 6
		for i in count:
			var a := TAU * (i + 0.28 * layer) / count
			var pivot := ModelKit.pivot(bloom, Vector3.ZERO, Vector3(0, a, 0))
			_petal(pivot, 0.18 - layer * 0.045, 0.67 - layer * 0.23, 0.20 + layer * 0.16,
				outer if layer == 0 else inner)

	_oval(bloom, Vector3(0, 0.2, 0), Vector3(0.10, 0.1, 0.10), _body_mat(Color("edba55"), 0.45))


func _glove(parent: Node3D) -> void:
	var leather := _body_mat(Color("bd2632"), 0.39)
	var seam := _body_mat(Color("f4816c"), 0.48)
	var cuff := _body_mat(Color("4a242c"))
	# Cross-sections flatten the striking face and pinch the palm above the cuff.
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector4(-0.77, 0.04, 0.09, 0.08), Vector4(-0.71, 0.06, 0.34, 0.29),
		Vector4(-0.57, 0.065, 0.47, 0.38), Vector4(-0.31, 0.06, 0.49, 0.41),
		Vector4(-0.13, 0.02, 0.43, 0.36), Vector4(0.05, 0.015, 0.35, 0.30),
		Vector4(0.21, 0.0, 0.27, 0.26)]
	for row in range(profile.size() - 1):
		for j in 20:
			for corner: Vector2i in [Vector2i(row, j), Vector2i(row + 1, j), Vector2i(row, j + 1),
					Vector2i(row, j + 1), Vector2i(row + 1, j), Vector2i(row + 1, j + 1)]:
				var ring: Vector4 = profile[corner.x]
				var a := TAU * corner.y / 20.0
				var x := signf(cos(a)) * pow(absf(cos(a)), 0.75)
				var y := signf(sin(a)) * pow(absf(sin(a)), 0.75)
				shell.add_vertex(Vector3(x * ring.z, ring.y + y * ring.w, ring.x))
	shell.generate_normals()
	_part(parent, shell.commit(), leather, Vector3.ZERO)
	_oval(parent, Vector3(0, 0.04, -0.77), Vector3(0.10, 0.085, 0.025), leather)
	_oval(parent, Vector3(-0.38, 0.01, -0.10), Vector3(0.22, 0.21, 0.35), leather, Vector3(0.15, 0.38, 0))
	_part(parent, ModelKit.cyl(0.28, 0.33, 0.34), cuff, Vector3(0, -0.025, 0.29), Vector3(PI / 2.0, 0, 0))
	_part(parent, ModelKit.torus(0.274, 0.333), seam, Vector3(0, -0.025, 0.47), Vector3(PI / 2.0, 0, 0))
	_part(parent, ModelKit.box(Vector3(0.21, 0.06, 0.15)), _body_mat(Color("f7dea5")), Vector3(0, 0.28, 0.3))
	for i in 3:
		var z := 0.17 + i * 0.08
		_line(parent, Vector3(-0.12, 0.27, z), Vector3(0.10, 0.285, z + 0.07), 0.022, seam)
		_line(parent, Vector3(0.12, 0.27, z), Vector3(-0.10, 0.285, z + 0.07), 0.022, seam)
	for i in 5:
		var a := lerpf(-0.7, 0.7, i / 4.0)
		var point := Vector3(sin(a) * 0.42, cos(a) * 0.38, -0.36)
		_line(parent, point, point + Vector3(0, -0.018, 0.06), 0.015, seam)


func _umbrella(parent: Node3D, paper: Material, trim: Material) -> void:
	for i in 10:
		var a := TAU * i / 10.0
		var panel := SurfaceTool.new()
		panel.begin(Mesh.PRIMITIVE_TRIANGLES)
		var b := a + TAU / 10.0
		var rib := Vector3(cos(a), sin(a), 0)
		var adjacent := Vector3(cos(b), sin(b), 0)
		for index in 5:
			var r0 := float(index) / 5.0
			var r1 := float(index + 1) / 5.0
			var z0 := -0.54 + 0.51 * r0 * r0
			var z1 := -0.54 + 0.51 * r1 * r1
			var p0 := rib * (r0 * 0.58) + Vector3(0, 0, z0)
			var p1 := adjacent * (r0 * 0.58) + Vector3(0, 0, z0)
			var p2 := rib * (r1 * 0.58) + Vector3(0, 0, z1)
			var p3 := adjacent * (r1 * 0.58) + Vector3(0, 0, z1)
			for p in [p0, p1, p2, p2, p1, p3]:
				panel.set_normal(Vector3(p.x, p.y, -0.8).normalized())
				panel.add_vertex(p)
		_part(parent, panel.commit(), paper if i % 2 == 0 else trim, Vector3.ZERO)
		var end := rib * 0.58 + Vector3(0, 0, -0.03)
		_oval(parent, end, Vector3(0.031, 0.031, 0.035), trim)
		var middle := rib * 0.31 + Vector3(0, 0, -0.40)
		_line(parent, Vector3(0, 0, -0.55), middle, 0.014, trim)
		_line(parent, middle, end, 0.014, trim)
	_part(parent, ModelKit.torus(0.54, 0.565), trim, Vector3(0, 0, -0.04), Vector3(PI / 2.0, 0, 0))
	var wood := _body_mat(Color("683522"))
	_line(parent, Vector3(0, 0, -0.61), Vector3(0, 0, 0.45), 0.035, wood)
	_line(parent, Vector3(0, 0, 0.45), Vector3(0.19, 0, 0.51), 0.032, wood)


## An extruded and beveled outline on the horizontal plane.
func _badge(parent: Node3D, outline: PackedVector2Array, height: float, material: Material) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for sign_y: float in [-1.0, 1.0]:
		for i in range(0, triangles.size(), 3):
			for j in (range(3) if sign_y > 0 else [2, 1, 0]):
				var v := outline[triangles[i + j]]
				mesh.set_normal(Vector3.UP * sign_y)
				mesh.add_vertex(Vector3(v.x * 0.96, height * 0.5 * sign_y, v.y * 0.96))
	var winding := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	for k in outline.size():
		var a := outline[k]
		var b := outline[(k + 1) % outline.size()]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized() * winding
		for sign_y: float in [-1.0, 1.0]:
			var p0 := Vector3(a.x, height * 0.31 * sign_y, a.y)
			var p1 := Vector3(b.x, height * 0.31 * sign_y, b.y)
			var p2 := Vector3(a.x * 0.96, height * 0.5 * sign_y, a.y * 0.96)
			var p3 := Vector3(b.x * 0.96, height * 0.5 * sign_y, b.y * 0.96)
			for p in [p0, p1, p2, p2, p1, p3]:
				mesh.set_normal(Vector3(n.x, 0.33 * sign_y, n.y).normalized())
				mesh.add_vertex(p)
		for p in [Vector3(a.x, -height * 0.31, a.y), Vector3(b.x, -height * 0.31, b.y),
				Vector3(a.x, height * 0.31, a.y), Vector3(a.x, height * 0.31, a.y),
				Vector3(b.x, -height * 0.31, b.y), Vector3(b.x, height * 0.31, b.y)]:
			mesh.set_normal(Vector3(n.x, 0, n.y))
			mesh.add_vertex(p)
	_part(parent, mesh.commit(), material, Vector3.ZERO)


func _oval(parent: Node3D, at: Vector3, size: Vector3, material: Material, turn := Vector3.ZERO) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 6
	_part(parent, mesh, material, at, turn, size * 2.0)


func _line(parent: Node3D, from: Vector3, to: Vector3, radius: float, material: Material) -> void:
	var mesh := ModelKit.cyl(radius, radius, from.distance_to(to))
	mesh.radial_segments = 6
	var part := _part(parent, mesh, material, from.lerp(to, 0.5))
	part.basis = Basis(Quaternion(Vector3.UP, from.direction_to(to)))


func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3,
		turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var node := ModelKit.part(parent, mesh, material, at, turn, size)
	if (material as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _ink(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material



func _body_mat(color: Color, roughness := 0.48, metallic := 0.0) -> StandardMaterial3D:
	var material := ModelKit.mat(color)
	material.roughness = roughness
	material.metallic = metallic
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.13
	return material
