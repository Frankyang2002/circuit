extends RefCounted

const TerritoryStateScript = preload("territory_state.gd")
const MapTerrainColoursScript = preload("res://autoloader/MapTerrainColours.gd")

static func next_expansion_darken() -> float:
	return MapTerrainColoursScript.NEXT_EXPANSION_DARKEN


static func locked_darken() -> float:
	return MapTerrainColoursScript.LOCKED_DARKEN


static func apply(base: Color, state: int) -> Color:
	match state:
		TerritoryStateScript.State.PLAYABLE:
			return base
		TerritoryStateScript.State.NEXT_EXPANSION:
			return base.darkened(next_expansion_darken())
		TerritoryStateScript.State.LOCKED:
			return base.darkened(locked_darken())
		_:
			return base
