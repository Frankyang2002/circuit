extends RefCounted
## Map preset: two_banks

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"two_banks"
	map.display_name = "Two Banks"
	map.grid_width = 23
	map.grid_height = 19
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(0, y))
		river_cells.append(Vector2i(1, y))
		river_cells.append(Vector2i(-1, y))
	map.river_cells = river_cells
	var west := SinkSpawnZoneDefinition.new()
	west.zone_id = &"west"
	var east := SinkSpawnZoneDefinition.new()
	east.zone_id = &"east"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if cell.x < 0:
				west.cells.append(cell)
			elif cell.x > 0:
				east.cells.append(cell)
	map.sink_spawn_zones = [west, east]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 4))
	return map
