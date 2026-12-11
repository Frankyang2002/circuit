extends RefCounted
## Map preset: small_open

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"small_open"
	map.display_name = "Small Open"
	# Geometry: open 21x17 land. No rivers or blocked cells.
	# Placement: one sink zone covering the playable grid.
	# Expansion: five rectangular stages from 11x7 (half 5,3).
	map.grid_width = 21
	map.grid_height = 17
	map.sink_spawn_zones = [MapPresetHelpers.full_playable_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(5, 3))
	return map
