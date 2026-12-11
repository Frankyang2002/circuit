extends RefCounted
## Map preset: growing_grid

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"growing_grid"
	map.display_name = "Growing Grid"
	map.grid_width = 21
	map.grid_height = 17
	map.sink_spawn_zones = [MapPresetHelpers.full_playable_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(5, 3))
	return map
