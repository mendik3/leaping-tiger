extends GolfFuGimmickView
## The Bridges' and Planks' look (GolfFuBridges): timber decks across the
## void, handrails on a railed bridge, rope lashings on a Plank, piers below.


func build() -> void:
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) == key:
			GolfFuFloorView.build_deck(self, spec, piece, trim, water_y)
