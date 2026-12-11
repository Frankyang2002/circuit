extends RefCounted
## Map preset: river_delta — radial tier cascade with gated rings.
## Centre green; middle-ring corners orange; outer sides orange / outer corners red.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")

const TIER_GREEN := 1
const TIER_BLUE := 2
const TIER_CYAN := 3
const TIER_ORANGE := 4
const TIER_RED := 5
const CENTER_MAX_DIST := 3
const INNER_CORE_MAX_DIST := 6
const MIDDLE_MAX_DIST := 8
const MIDDLE_CORNER_INNER := 5
const OUTER_CORNER_INNER := 9


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"river_delta"
	map.display_name = "Tier Cascade"
	map.grid_width = 23
	map.grid_height = 23
	var half: int = map.grid_width / 2
	var inner_gates: Array[Vector2i] = [
		Vector2i(0, 4), Vector2i(0, -4), Vector2i(4, 0), Vector2i(-4, 0),
		Vector2i(1, 4), Vector2i(1, -4), Vector2i(4, 1), Vector2i(-4, 1),
		Vector2i(-1, 4), Vector2i(-1, -4), Vector2i(4, -1), Vector2i(-4, -1),
		Vector2i(0, 3), Vector2i(0, -3), Vector2i(3, 0), Vector2i(-3, 0),
		Vector2i(1, 3), Vector2i(1, -3), Vector2i(3, 1), Vector2i(-3, 1),
		Vector2i(-1, 3), Vector2i(-1, -3), Vector2i(3, -1), Vector2i(-3, -1),

	]
	var outer_gates: Array[Vector2i] = [
		Vector2i(0, 8), Vector2i(0, -8), Vector2i(8, 0), Vector2i(-8, 0),
		Vector2i(1, 8), Vector2i(1, -8), Vector2i(8, 1), Vector2i(-8, 1),
		Vector2i(-1, 8), Vector2i(-1, -8), Vector2i(8, -1), Vector2i(-8, -1),
		Vector2i(2, 8), Vector2i(2, -8), Vector2i(8, 2), Vector2i(-8, 2),
		Vector2i(-2, 8), Vector2i(-2, -8), Vector2i(8, -2), Vector2i(-8, -2),
	]
	var river_cells: Array[Vector2i] = []
	river_cells.append_array(MapPresetHelpers.chebyshev_ring_rivers(4, inner_gates))
	river_cells.append_array(MapPresetHelpers.chebyshev_ring_rivers(3, inner_gates))
	river_cells.append_array(MapPresetHelpers.chebyshev_ring_rivers(8, outer_gates))
	map.river_cells = MapPresetHelpers.unique_cells(river_cells)
	var rivers := MapPresetHelpers.cell_lookup(map.river_cells)
	var inner := SinkSpawnZoneDefinition.new()
	inner.zone_id = &"inner_core"
	var middle := SinkSpawnZoneDefinition.new()
	middle.zone_id = &"middle_ring"
	var outer := SinkSpawnZoneDefinition.new()
	outer.zone_id = &"outer_ring"
	map.tier_zone_cells = []
	for x in range(-half, half + 1):
		for y in range(-half, half + 1):
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			var dist: int = maxi(absi(x), absi(y))
			var tier: int = _tier_for_cell(cell)
			if dist <= INNER_CORE_MAX_DIST:
				inner.cells.append(cell)
			elif dist <= MIDDLE_MAX_DIST:
				middle.cells.append(cell)
			else:
				outer.cells.append(cell)
			map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, tier))
	map.sink_spawn_zones = [inner, middle, outer]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 6))
	return map


## Centre stays green. Middle corners are orange; middle sides keep the prior ring colour.
## Outer sides are orange; outer corners are red.
static func _tier_for_cell(cell: Vector2i) -> int:
	var dist: int = maxi(absi(cell.x), absi(cell.y))
	if dist <= CENTER_MAX_DIST:
		return TIER_GREEN
	if dist <= INNER_CORE_MAX_DIST:
		if MapPresetHelpers.is_chebyshev_corner(cell, MIDDLE_CORNER_INNER):
			return TIER_ORANGE
		return TIER_BLUE
	if dist <= MIDDLE_MAX_DIST:
		if MapPresetHelpers.is_chebyshev_corner(cell, MIDDLE_CORNER_INNER):
			return TIER_ORANGE
		return TIER_CYAN
	if MapPresetHelpers.is_chebyshev_corner(cell, OUTER_CORNER_INNER):
		return TIER_RED
	return TIER_ORANGE
