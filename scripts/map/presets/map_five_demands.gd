extends RefCounted
## Map preset: five_demands — transformer spine between west generation and east demand.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")

const WEST_X := -5
const EAST_X := 5
const CORRIDOR_HALF_Y := 2


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"five_demands"
	map.display_name = "Transformer Spine"
	map.grid_width = 27
	map.grid_height = 19
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	map.river_cells = MapPresetHelpers.east_west_corridor_rivers(
		half_w,
		half_h,
		WEST_X,
		EAST_X,
		CORRIDOR_HALF_Y,
	)
	var rivers := MapPresetHelpers.cell_lookup(map.river_cells)
	var west := SinkSpawnZoneDefinition.new()
	west.zone_id = &"west_bank"
	var corridor := SinkSpawnZoneDefinition.new()
	corridor.zone_id = &"spine"
	var east := SinkSpawnZoneDefinition.new()
	east.zone_id = &"east_bank"
	map.tier_zone_cells = []
	var gfz: Array[Vector2i] = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			if x <= WEST_X:
				west.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, 1 if y >= 0 else 2))
			elif x >= EAST_X:
				east.cells.append(cell)
				gfz.append(cell)
				var east_tier: int = 3
				if x >= 12:
					east_tier = 5
				elif x >= 9:
					east_tier = 4
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(x, y, east_tier))
			else:
				corridor.cells.append(cell)
	map.sink_spawn_zones = [west, corridor, east]
	map.generator_free_zone_cells = gfz
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(8, 5))
	return map
