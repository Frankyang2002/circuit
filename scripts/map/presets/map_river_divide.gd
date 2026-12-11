extends RefCounted
## Map preset: river_divide

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"river_divide"
	map.display_name = "River Divide"
	map.grid_width = 15
	map.grid_height = 7
	map.sync_playable_bounds_from_grid()
	var river_cells: Array[Vector2i] = []
	for y in range(-3, 4):
		river_cells.append(Vector2i(0, y))
	map.river_cells = river_cells
	var west := SinkSpawnZoneDefinition.new()
	west.zone_id = &"west"
	for x in range(-7, 0):
		for y in range(-3, 4):
			west.cells.append(Vector2i(x, y))
	var east := SinkSpawnZoneDefinition.new()
	east.zone_id = &"east"
	for x in range(1, 8):
		for y in range(-3, 4):
			east.cells.append(Vector2i(x, y))
	map.sink_spawn_zones = [west, east]
	return map
