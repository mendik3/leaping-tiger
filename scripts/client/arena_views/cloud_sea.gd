extends ArenaView
## The Sea of Clouds, Lady Lung the Pearl Dragon's arena (look only).
##
## STAND-IN on branch boss-dragon, only so the dragon's fight can be seen: the
## main floor tinted cloud white and each drifting cloud (CloudSea) a flat
## white disc where the sim has it. The arena-builder's real view, on branch
## arena-cloud_sea, replaces this file.

var _clouds: Array[MeshInstance3D] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("eef2f7")
	top.roughness = 1.0
	edge.albedo_color = Color("c9d4e3")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f4f7fb")
	mat.roughness = 1.0
	for k in Rules.CLOUD_SEA_CLOUDS.size():
		var disc := CylinderMesh.new()
		var r: float = Rules.CLOUD_SEA_CLOUDS[k].x
		disc.top_radius = r
		disc.bottom_radius = r * 0.85
		disc.height = 0.6
		disc.radial_segments = 40
		var n := MeshInstance3D.new()
		n.mesh = disc
		n.material_override = mat
		n.position.y = -0.3
		add_child(n)
		_clouds.append(n)


func update_view(hazard: Hazard, _fight_time: float, _arena_radius: float, _delta: float) -> void:
	var sea := hazard as CloudSea
	if sea == null:
		return
	for k in _clouds.size():
		var c := sea.cloud_center(k + 1)
		_clouds[k].position = Vector3(c.x, -0.3, c.y)
