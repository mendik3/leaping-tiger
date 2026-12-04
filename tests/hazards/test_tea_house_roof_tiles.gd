extends RefCounted
## Tea House Roof: loose tiles (LooseProps) knocked skidding down the roof.

const ID := "tea_house_roof"

var t: RuleTests


func _tiles(sim: RoundSim) -> LooseProps:
	return sim.hazard.get("tiles") as LooseProps


func _spot(i: int) -> Vector2:
	return Rules.ROOF_TILE_SPOTS[i]


func _watch(sim: RoundSim, n: int, kind: String) -> Array:
	var seen: Array = []
	for k in n:
		sim.step({})
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == kind:
				seen.append(ev)
	return seen


func test_walking_over_a_tile_leaves_it() -> void:
	print("tea house roof tiles: fighters walk over a tile without moving it")
	var c := _spot(0)
	var sim := t.fight_on(ID, Vector3(c.x, 0, c.y - 1.5), Vector3(-6, 0, 0))
	for k in 20:
		sim.step({1: t.frame(Vector2(0, 1))})
	var tiles := _tiles(sim)
	t.check(tiles.pos[0] == c and tiles.state[0] == LooseProps.REST, "the tile stays put")
	t.done()


func test_swing_knocks_a_tile_off_the_eave() -> void:
	print("tea house roof tiles: a swing knocks a tile loose; it skids down and off the eave")
	var c := _spot(0)
	var sim := t.fight_on(ID, Vector3(c.x, 0, c.y - 1.2), Vector3(-6, 0, 0))
	t.swing_at(sim, 6, Vector2(0, 1))
	var tiles := _tiles(sim)
	t.check(tiles.state[0] == LooseProps.MOVING, "loose")
	var vx0 := tiles.vel[0].x
	var falls := _watch(sim, 120, "prop_fall")
	t.check(falls.size() == 1 and not tiles.is_on(0), "gone over the edge")
	var vx1 := float(falls[0]["vx"]) if falls.size() > 0 else vx0
	t.check(vx1 > vx0 + 2.0, "the slope pulled it downhill, toward +x (%.1f -> %.1f m/s)" % [vx0, vx1])
	t.done()


func test_loose_tile_bonks_and_shatters() -> void:
	print("tea house roof tiles: a loose tile skidding downhill bonks a fighter and breaks")
	var c := _spot(4)  # (3.4, 0): the fighter stands downhill of it
	var sim := t.fight_on(ID, Vector3(c.x - 1.2, 0, c.y), Vector3(c.x + 2.2, 0, c.y))
	var f2: Fighter = sim.fighters[2]
	t.swing_at(sim, 6, Vector2(1, 0))
	var hits := []
	var knocked := false
	for k in 30:
		hits.append_array(_watch(sim, 1, "prop_hit"))
		if hits.size() == 1 and not knocked:
			knocked = f2.state == Fighter.State.KNOCKBACK
	t.check(hits.size() == 1 and bool(hits[0]["break"]), "one bonk, and the tile breaks")
	t.check(knocked, "fighter 2 is knocked toward the eave")
	t.check(not _tiles(sim).is_on(4), "the tile is gone")
	t.done()


func test_knockback_skid_knocks_a_tile_loose() -> void:
	print("tea house roof tiles: a fighter skidding across a tile in knockback knocks it loose")
	var c := _spot(1)
	var sim := t.fight_on(ID, Vector3(c.x + 1.5, 0, c.y), Vector3(6, 0, -3))
	var f1: Fighter = sim.fighters[1]
	f1.launch(Vector3(-9.0, 0.0, 0.0))
	var bumps := _watch(sim, 10, "prop_bump")
	t.check(bumps.size() == 1 and int(bumps[0]["i"]) == 1, "the tile is knocked loose")
	t.check(_tiles(sim).state[1] == LooseProps.MOVING or not _tiles(sim).is_on(1), "and slides off")
	t.done()


func test_tiles_back_next_round() -> void:
	print("tea house roof tiles: every tile is back next Round")
	var c := _spot(0)
	var sim := t.fight_on(ID, Vector3(c.x, 0, c.y - 1.2), Vector3(-6, 0, 0))
	t.swing_at(sim, 6, Vector2(0, 1))
	_watch(sim, 120, "prop_fall")
	var client := Hazard.make(ID)
	client.apply_array(sim.hazard.to_array())
	t.check(not (client.get("tiles") as LooseProps).is_on(0), "the client learns it is gone")
	var next := t.fight_on(ID, Vector3(c.x, 0, c.y - 1.2), Vector3(-6, 0, 0))
	t.check(_tiles(next).is_on(0) and _tiles(next).pos[0] == c, "and it is back next Round")
	t.done()
