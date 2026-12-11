extends RefCounted
## Map preset: separate_supplies

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"separate_supplies"
	map.display_name = "Separate Supplies"
	map.grid_width = 23
	map.grid_height = 17
	map.sink_spawn_zones = [MapPresetHelpers.full_playable_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 3))
	return map
