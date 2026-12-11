extends RefCounted
## Map preset: medium_blocked

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"medium_blocked"
	map.display_name = "Medium Grid"
	map.grid_width = 13
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	map.default_obstacle_rules = MapPresetHelpers.mountain_rules()
	var obstacles: Array[MapObstacleCell] = []
	for x in range(1, 4):
		for y in range(-1, 2):
			obstacles.append(MapPresetHelpers.obstacle_cell(x, y, map.default_obstacle_rules))
	map.obstacle_cells = obstacles
	map.sink_spawn_zones = [MapPresetHelpers.full_playable_zone(&"all", 6, 4)]
	return map
