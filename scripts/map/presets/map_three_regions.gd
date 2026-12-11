extends RefCounted
## Map preset: three_regions

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"three_regions"
	map.display_name = "Three Regions"
	map.grid_width = 23
	map.grid_height = 19
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(-3, y))
		river_cells.append(Vector2i(3, y))
		river_cells.append(Vector2i(-2, y))
		river_cells.append(Vector2i(2, y))
	map.river_cells = river_cells
	var west_region := SinkSpawnZoneDefinition.new()
	west_region.zone_id = &"west_region"
	var middle_region := SinkSpawnZoneDefinition.new()
	middle_region.zone_id = &"middle_region"
	var east_region := SinkSpawnZoneDefinition.new()
	east_region.zone_id = &"east_region"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if cell.x <= -4:
				west_region.cells.append(cell)
			elif cell.x >= -2 and cell.x <= 2:
				middle_region.cells.append(cell)
			elif cell.x >= 4:
				east_region.cells.append(cell)
	map.sink_spawn_zones = [west_region, middle_region, east_region]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 4))
	return map
