extends RefCounted
## Map preset: twin_rivers

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"twin_rivers"
	map.display_name = "Rivers Transformed"
	# Geometry: two north-south rivers plus an east-west visual channel that continues past playable width.
	# Placement: west_outer / corridor / east_outer sink zones.
	map.grid_width = 21
	map.grid_height = 15
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for x in range(-2*half_h, -2):
		river_cells.append(Vector2i(x, 0))
	for x in range(2, 2*half_h):
		river_cells.append(Vector2i(x, 0))
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(-2, y))
		river_cells.append(Vector2i(2, y))
	for hub_y in [-4, 0, 4]:
		for x in range(-1, 2):
			var cell := Vector2i(x, hub_y)
			if cell in river_cells:
				river_cells.erase(cell)
	map.river_cells = MapPresetHelpers.unique_cells(river_cells)
	map.tier_zone_cells = []
	MapPresetHelpers.fill_tier_rect(map.tier_zone_cells, 1, -half_w, -half_h, -3, half_h, map.river_cells)
	MapPresetHelpers.fill_tier_rect(map.tier_zone_cells, 2, -half_w, -half_h, -3, -1, map.river_cells)
	MapPresetHelpers.fill_tier_rect(map.tier_zone_cells, 3, -1, -half_h, 1, half_h, map.river_cells)
	MapPresetHelpers.fill_tier_rect(map.tier_zone_cells, 4, 3, -half_h, half_w, -1, map.river_cells)
	MapPresetHelpers.fill_tier_rect(map.tier_zone_cells, 5, 3, 0, half_w, half_h, map.river_cells)
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(5, 4))
	var west_outer := SinkSpawnZoneDefinition.new()
	west_outer.zone_id = &"west_outer"
	var corridor := SinkSpawnZoneDefinition.new()
	corridor.zone_id = &"corridor"
	var east_outer := SinkSpawnZoneDefinition.new()
	east_outer.zone_id = &"east_outer"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in map.river_cells:
				continue
			if cell.x < -1:
				west_outer.cells.append(cell)
			elif cell.x > 1:
				east_outer.cells.append(cell)
			else:
				corridor.cells.append(cell)
	map.sink_spawn_zones = [west_outer, corridor, east_outer]
	return map
