extends GolfFuGimmickView
## The look of Gong gate (GolfFuGongGates). SKELETON: a plain deck for now (builder B).


func build() -> void:
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) == key:
			GolfFuFloorView.build_deck(self, spec, piece, trim, water_y)
