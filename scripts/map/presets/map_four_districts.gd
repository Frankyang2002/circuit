extends RefCounted
## Map preset: four_districts

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"four_districts"
	map.display_name = "Four Districts"
	# Geometry: + river cross; four colour districts.
	# Placement: one sink zone per district matching that district's colour.
	map.grid_width = 23
	map.grid_height = 19
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(0, y))
	for x in range(-half_w, half_w + 1):
		var cross_cell := Vector2i(x, 0)
		if cross_cell not in river_cells:
			river_cells.append(cross_cell)
	river_cells.append(Vector2i(1, 1))
	river_cells.append(Vector2i(1, -1))
	river_cells.append(Vector2i(-1, 1))
	river_cells.append(Vector2i(-1, -1))
	map.river_cells = river_cells
	var green_district := SinkSpawnZoneDefinition.new()
	green_district.zone_id = &"green_district"
	var blue_district := SinkSpawnZoneDefinition.new()
	blue_district.zone_id = &"blue_district"
	var cyan_district := SinkSpawnZoneDefinition.new()
	cyan_district.zone_id = &"cyan_district"
	var orange_district := SinkSpawnZoneDefinition.new()
	orange_district.zone_id = &"orange_district"
	map.tier_zone_cells = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if x < 0 and y < 0:
				green_district.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(cell.x, cell.y, 1))
			elif x > 0 and y < 0:
				orange_district.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(cell.x, cell.y, 4))
			elif x < 0 and y > 0:
				cyan_district.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(cell.x, cell.y, 3))
			elif x > 0 and y > 0:
				blue_district.cells.append(cell)
				map.tier_zone_cells.append(MapPresetHelpers.tier_cell(cell.x, cell.y, 2))
	map.sink_spawn_zones = [green_district, blue_district, cyan_district, orange_district]
	MapPresetHelpers.default_five_stage_expansion(map, Vector2i(6, 4))
	return map
