extends RefCounted
## Map preset: concentric_moats — four-region widening crossflow.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"concentric_moats"
	map.display_name = "Crossflow"
	map.grid_width = 27
	map.grid_height = 27
	var half: int = map.grid_width / 2
	map.river_cells = MapPresetHelpers.widening_plus_rivers(half, half)
	var rivers := MapPresetHelpers.cell_lookup(map.river_cells)
	var nw := SinkSpawnZoneDefinition.new()
	nw.zone_id = &"north_west"
	var ne := SinkSpawnZoneDefinition.new()
	ne.zone_id = &"north_east"
	var sw := SinkSpawnZoneDefinition.new()
	sw.zone_id = &"south_west"
	var se := SinkSpawnZoneDefinition.new()
	se.zone_id = &"south_east"
	var outer := SinkSpawnZoneDefinition.new()
	outer.zone_id = &"outer_open"
	map.tier_zone_cells = []
	for x in range(-half, half + 1):
		for y in range(-half, half + 1):
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			if maxi(absi(x), absi(y)) >= 11:
				outer.cells.append(cell)
				continue
			if x < 0 and y < 0:
				nw.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 3))
			elif x > 0 and y < 0:
				ne.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 4))
			elif x < 0 and y > 0:
				sw.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 2))
			elif x > 0 and y > 0:
				se.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 1))
	map.sink_spawn_zones = [nw, ne, sw, se, outer]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(7, 7))
	return map
