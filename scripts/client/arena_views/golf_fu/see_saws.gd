extends GolfFuGimmickView
## The look of See-saw (GolfFuSeeSaws). SKELETON: a plain deck for now (builder C).


func build() -> void:
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) == key:
			GolfFuFloorView.build_deck(self, spec, piece, trim, water_y)
